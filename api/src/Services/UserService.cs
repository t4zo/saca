using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Npgsql;
using SACA.Constants;
using SACA.Entities.Identity;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Exceptions;
using SACA.Interfaces;
using SACA.Options;
using SACA.Repositories.Interfaces;

namespace SACA.Services
{
    public class UserService : IUserService
    {
        private const string InvalidCredentials = "Usuário e/ou senha inválido(s)";
        private const string InvalidSession = "Sessão inválida ou expirada";
        private const string InvalidResetCode = "Código inválido ou vencido. Peça um novo código.";
        private const string LockedOut = "Conta bloqueada temporariamente por excesso de tentativas. Tente novamente mais tarde.";

        private readonly SignInManager<ApplicationUser> _signInManager;
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly ITokenService _tokenService;
        private readonly IUserRepository _userRepository;
        private readonly ICategoryRepository _categoryRepository;
        private readonly IRefreshTokenRepository _refreshTokenRepository;
        private readonly IS3Service _s3Service;
        private readonly IUnitOfWork _uow;
        private readonly TimeProvider _timeProvider;
        private readonly TimeSpan _reuseGracePeriod;
        private readonly PasswordResetCodeProvider _resetCodes;
        private readonly IEmailQueue _emailQueue;

        public UserService(UserManager<ApplicationUser> userManager, SignInManager<ApplicationUser> signInManager, ITokenService tokenService,
            IUserRepository userRepository, ICategoryRepository categoryRepository, IRefreshTokenRepository refreshTokenRepository,
            IS3Service s3Service, IUnitOfWork uow, TimeProvider timeProvider, IOptionsSnapshot<AppOptions> appOptions,
            PasswordResetCodeProvider resetCodes, IEmailQueue emailQueue)
        {
            _userManager = userManager;
            _signInManager = signInManager;
            _tokenService = tokenService;
            _userRepository = userRepository;
            _categoryRepository = categoryRepository;
            _refreshTokenRepository = refreshTokenRepository;
            _s3Service = s3Service;
            _uow = uow;
            _timeProvider = timeProvider;
            _reuseGracePeriod = TimeSpan.FromSeconds(appOptions.Value.Token.RefreshReuseGraceSeconds);
            _resetCodes = resetCodes;
            _emailQueue = emailQueue;
        }

        public async Task<UserResponse> LogInAsync(string email, string password, bool remember = false)
        {
            // Só pelo e-mail: o nome é texto livre, e procurar por ele deixava uma
            // conta com o e-mail de outra pessoa como nome tomar o login dela
            var user = await _userManager.FindByEmailAsync(email) ?? throw new BadRequestException(InvalidCredentials);

            var result = await CheckPasswordAsync(user, password);
            if (result.IsLockedOut)
            {
                throw new BadRequestException(LockedOut);
            }

            if (!result.Succeeded)
            {
                throw new BadRequestException(InvalidCredentials);
            }

            return await IssueSessionAsync(user, remember);
        }

        // Rotação: cada refresh token vale uma vez só. Reapresentar um token já
        // trocado indica que ele vazou, e então a sessão inteira (a família) cai.
        // Logo depois da troca há uma tolerância (RefreshReuseGraceSeconds): a
        // requisição recusada não ganha token nenhum, mas a sessão continua, para
        // que renovações simultâneas do mesmo cliente não o desloguem
        public async Task<UserResponse> RefreshAsync(string refreshToken)
        {
            var now = _timeProvider.GetUtcNow();
            var stored = await _refreshTokenRepository.GetByHashAsync(_tokenService.HashRefreshToken(refreshToken))
                ?? throw new UnauthorizedException(InvalidSession);

            if (stored.RevokedAt is { } revokedAt)
            {
                if (now - revokedAt > _reuseGracePeriod)
                {
                    await _refreshTokenRepository.RevokeFamilyAsync(stored.FamilyId, now);
                }

                throw new UnauthorizedException(InvalidSession);
            }

            if (stored.ExpiresAt <= now)
            {
                throw new UnauthorizedException(InvalidSession);
            }

            // Revogar o token antigo e gravar o novo numa transação só: se a emissão
            // falhar no meio, o token antigo continua valendo e o cliente pode tentar
            // de novo (antes a sessão caía). O UPDATE trava a linha até o commit, então
            // uma renovação simultânea com o mesmo token espera e depois é recusada
            await using var transaction = await _uow.BeginTransactionAsync();

            // Outra requisição trocou este token agora mesmo: dentro da tolerância
            if (!await _refreshTokenRepository.TryRevokeAsync(stored.Id, now))
            {
                throw new UnauthorizedException(InvalidSession);
            }

            var user = await _userManager.FindByIdAsync(stored.UserId.ToString())
                ?? throw new UnauthorizedException(InvalidSession);

            var session = await IssueSessionAsync(user, stored.Remember, stored.FamilyId);
            await transaction.CommitAsync();
            return session;
        }

        // Sem erro para token desconhecido: sair duas vezes não é falha, e a
        // resposta não revela se o token existia
        public async Task SignOutAsync(string refreshToken)
        {
            var stored = await _refreshTokenRepository.GetByHashAsync(_tokenService.HashRefreshToken(refreshToken));
            if (stored is not null)
            {
                await _refreshTokenRepository.RevokeFamilyAsync(stored.FamilyId, _timeProvider.GetUtcNow());
            }
        }

        public async Task<UserResponse> SignUpAsync(SignUpRequest signUpRequest)
        {
            var name = PersonName.Normalize(signUpRequest.UserName);
            if (PersonName.GetError(name) is { } nameError)
            {
                throw new BadRequestException(nameError);
            }

            // Uma transação só: uma falha no meio não deixa o usuário criado sem a
            // role ou sem as categorias. Todo cadastro recebe só a role User (roles
            // vindas da requisição permitiam virar Superuser)
            await using (var transaction = await _uow.BeginTransactionAsync())
            {
                var user = new ApplicationUser { Name = name, UserName = signUpRequest.Email, Email = signUpRequest.Email };

                try
                {
                    EnsureSucceeded(await _userManager.CreateAsync(user, signUpRequest.Password));
                }
                // Dois cadastros simultâneos com o mesmo e-mail passam juntos pela
                // conferência do Identity; o índice único do UserName deixa entrar só um
                catch (DbUpdateException exception) when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
                {
                    throw new BadRequestException(_userManager.ErrorDescriber.DuplicateEmail(signUpRequest.Email).Description);
                }

                EnsureSucceeded(await _userManager.AddToRoleAsync(user, AuthorizationConstants.Roles.User));

                user.Categories = await _categoryRepository.GetCommonCategoriesAsync();
                await _uow.SaveChangesAsync();

                await transaction.CommitAsync();
            }

            // Sessão longa: o cadastro não pergunta o "lembrar de mim", e com a curta
            // (12 h) o app abria deslogado no dia seguinte, sem as fotos pessoais
            return await LogInAsync(signUpRequest.Email, signUpRequest.Password, remember: true);
        }

        // A troca muda o security stamp (os tokens de acesso já emitidos deixam de
        // valer) e encerra as sessões em todos os aparelhos. A resposta traz uma
        // sessão nova, para quem trocou a senha continuar no app
        public async Task<UserResponse> ChangePasswordAsync(int userId, ChangePasswordRequest request)
        {
            var user = await _userManager.FindByIdAsync(userId.ToString()) ?? throw new UnauthorizedException();

            // Conta as falhas para o bloqueio, como no login: um token vazado não
            // pode servir para descobrir a senha por tentativa
            var check = await CheckPasswordAsync(user, request.CurrentPassword);
            if (check.IsLockedOut)
            {
                throw new BadRequestException(LockedOut);
            }

            if (!check.Succeeded)
            {
                throw new BadRequestException("Senha atual incorreta");
            }

            var remember = await RemembersAsync(userId, request.RefreshToken);

            await using var transaction = await _uow.BeginTransactionAsync();
            EnsureSucceeded(await _userManager.ChangePasswordAsync(user, request.CurrentPassword, request.NewPassword));
            var session = await RestartSessionsAsync(user, remember);
            await transaction.CommitAsync();
            return session;
        }

        // Responde igual exista a conta ou não, para não revelar quem tem cadastro
        public async Task RequestPasswordResetAsync(string email)
        {
            if (!_emailQueue.IsEnabled)
            {
                throw new ServiceUnavailableException("A recuperação de senha por e-mail ainda não está disponível.");
            }

            var user = await _userManager.FindByEmailAsync(email);
            if (user?.Email is null || await _resetCodes.WasIssuedRecentlyAsync(_userManager, user))
            {
                return;
            }

            var code = await _userManager.GeneratePasswordResetTokenAsync(user);
            _emailQueue.Enqueue(PasswordResetEmail.Create(user.Email, code));
        }

        public async Task<UserResponse> ResetPasswordAsync(ResetPasswordRequest request)
        {
            var user = await _userManager.FindByEmailAsync(request.Email) ?? throw new BadRequestException(InvalidResetCode);

            // Fora da transação: o erro precisa ficar contado mesmo com a requisição recusada
            if (!await _userManager.VerifyUserTokenAsync(user, PasswordResetCodeProvider.ProviderName,
                    UserManager<ApplicationUser>.ResetPasswordTokenPurpose, request.Code))
            {
                throw new BadRequestException(InvalidResetCode);
            }

            await using var transaction = await _uow.BeginTransactionAsync();
            EnsureSucceeded(await _userManager.ResetPasswordAsync(user, request.Code, request.NewPassword));
            await _resetCodes.RemoveAsync(_userManager, user);

            // Quem provou ser dono do e-mail não fica preso no bloqueio por tentativas
            await _userManager.ResetAccessFailedCountAsync(user);
            await _userManager.SetLockoutEndDateAsync(user, null);

            var session = await RestartSessionsAsync(user, request.Remember);
            await transaction.CommitAsync();
            return session;
        }

        public async Task<UserResponse> GetUserAsync(int userId)
        {
            var user = await _userRepository.GetUserAsync(userId) ?? throw UserNotFound();
            return await ToResponseAsync(user);
        }

        public Task<PagedList<UserResponse>> GetUsersAsync(PageRequest? page = null)
        {
            return _userRepository.GetUsersAsync(page);
        }

        // Banco primeiro (as imagens saem em cascata), arquivos do S3 depois: se o
        // S3 falhar sobram arquivos órfãos, nunca um usuário sem as imagens dele
        public async Task<UserResponse> RemoveAsync(int userId)
        {
            var user = await _userRepository.GetUserAsync(userId) ?? throw UserNotFound();
            var response = await ToResponseAsync(user);

            EnsureSucceeded(await _userManager.DeleteAsync(user));
            await _s3Service.RemoveFolderAsync(user.Id.ToString());

            return response;
        }

        // CheckPasswordSignInAsync: confere a senha e conta as falhas para o bloqueio
        // (lockout), sem emitir o cookie do Identity, inútil numa API JWT
        private async Task<SignInResult> CheckPasswordAsync(ApplicationUser user, string password)
        {
            var result = await _signInManager.CheckPasswordSignInAsync(user, password, lockoutOnFailure: true);

            // Conferir a senha também grava: regrava um hash antigo e conta ou zera as
            // falhas. Se outra requisição gravou antes, o Identity descarta a gravação sem
            // avisar, e o próximo SaveChanges responderia 500. Relê a conta e confere de
            // novo, porque a senha pode ter mudado
            return await _userRepository.ReloadIfUnsavedAsync(user)
                ? await _signInManager.CheckPasswordSignInAsync(user, password, lockoutOnFailure: true)
                : result;
        }

        private async Task<UserResponse> RestartSessionsAsync(ApplicationUser user, bool remember)
        {
            await _refreshTokenRepository.RevokeAllAsync(user.Id, _timeProvider.GetUtcNow());
            return await IssueSessionAsync(user, remember);
        }

        private async Task<bool> RemembersAsync(int userId, string? refreshToken)
        {
            if (string.IsNullOrEmpty(refreshToken))
            {
                return false;
            }

            var stored = await _refreshTokenRepository.GetByHashAsync(_tokenService.HashRefreshToken(refreshToken));
            return stored is { Remember: true } && stored.UserId == userId;
        }

        private async Task<UserResponse> IssueSessionAsync(ApplicationUser user, bool remember, Guid? familyId = null)
        {
            var roles = (await _userManager.GetRolesAsync(user)).ToList();
            var securityStamp = await _userManager.GetSecurityStampAsync(user);

            var accessToken = _tokenService.CreateAccessToken(user, roles, securityStamp);
            var refreshToken = _tokenService.CreateRefreshToken(user.Id, remember, familyId);

            await _refreshTokenRepository.RemoveExpiredAsync(user.Id, _timeProvider.GetUtcNow());
            _refreshTokenRepository.Add(refreshToken.Entity);
            await _uow.SaveChangesAsync();

            return new UserResponse(user.Id, user.DisplayName, user.Email, roles,
                accessToken.Value, accessToken.ExpiresAt, refreshToken.Value, refreshToken.Entity.ExpiresAt);
        }

        private async Task<UserResponse> ToResponseAsync(ApplicationUser user)
        {
            return new UserResponse(user.Id, user.DisplayName, user.Email, (await _userManager.GetRolesAsync(user)).ToList());
        }

        private static void EnsureSucceeded(IdentityResult result)
        {
            if (!result.Succeeded)
            {
                throw new BadRequestException(result.Errors.First().Description);
            }
        }

        private static NotFoundException UserNotFound() => new("Usuário não encontrado");
    }
}
