using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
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

        public UserService(UserManager<ApplicationUser> userManager, SignInManager<ApplicationUser> signInManager, ITokenService tokenService,
            IUserRepository userRepository, ICategoryRepository categoryRepository, IRefreshTokenRepository refreshTokenRepository,
            IS3Service s3Service, IUnitOfWork uow, TimeProvider timeProvider, IOptionsSnapshot<AppOptions> appOptions)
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
        }

        public async Task<UserResponse> LogInAsync(string usernameOrEmail, string password, bool remember = false)
        {
            var user = await _userManager.FindByNameAsync(usernameOrEmail) ?? await _userManager.FindByEmailAsync(usernameOrEmail)
                ?? throw new BadRequestException(InvalidCredentials);

            // CheckPasswordSignInAsync: confere a senha e conta as falhas para o
            // bloqueio (lockout), sem emitir o cookie do Identity, inútil numa API JWT
            var result = await _signInManager.CheckPasswordSignInAsync(user, password, lockoutOnFailure: true);
            if (result.IsLockedOut)
            {
                throw new BadRequestException("Conta bloqueada temporariamente por excesso de tentativas. Tente novamente mais tarde.");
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
            // Uma transação só: uma falha no meio não deixa o usuário criado sem a
            // role ou sem as categorias. Todo cadastro recebe só a role User (roles
            // vindas da requisição permitiam virar Superuser)
            await using (var transaction = await _uow.BeginTransactionAsync())
            {
                var user = new ApplicationUser { UserName = signUpRequest.UserName, Email = signUpRequest.Email };

                EnsureSucceeded(await _userManager.CreateAsync(user, signUpRequest.Password));
                EnsureSucceeded(await _userManager.AddToRoleAsync(user, AuthorizationConstants.Roles.User));

                user.Categories = await _categoryRepository.GetCommonCategoriesAsync();
                await _uow.SaveChangesAsync();

                await transaction.CommitAsync();
            }

            return await LogInAsync(signUpRequest.Email, signUpRequest.Password);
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

        private async Task<UserResponse> IssueSessionAsync(ApplicationUser user, bool remember, Guid? familyId = null)
        {
            var roles = (await _userManager.GetRolesAsync(user)).ToList();
            var securityStamp = await _userManager.GetSecurityStampAsync(user);

            var accessToken = _tokenService.CreateAccessToken(user, roles, securityStamp);
            var refreshToken = _tokenService.CreateRefreshToken(user.Id, remember, familyId);

            await _refreshTokenRepository.RemoveExpiredAsync(user.Id, _timeProvider.GetUtcNow());
            _refreshTokenRepository.Add(refreshToken.Entity);
            await _uow.SaveChangesAsync();

            return new UserResponse(user.Id, user.UserName, user.Email, roles,
                accessToken.Value, accessToken.ExpiresAt, refreshToken.Value, refreshToken.Entity.ExpiresAt);
        }

        private async Task<UserResponse> ToResponseAsync(ApplicationUser user)
        {
            return new UserResponse(user.Id, user.UserName, user.Email, (await _userManager.GetRolesAsync(user)).ToList());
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
