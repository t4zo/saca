using Microsoft.AspNetCore.Identity;
using SACA.Constants;
using SACA.Entities.Identity;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Exceptions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;
using System.Security.Claims;

namespace SACA.Services
{
    public class UserService : IUserService
    {
        private const string InvalidCredentials = "Usuário e/ou senha inválido(s)";

        private readonly SignInManager<ApplicationUser> _signInManager;
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly ITokenService _tokenService;
        private readonly IUserRepository _userRepository;
        private readonly ICategoryRepository _categoryRepository;
        private readonly IS3Service _s3Service;
        private readonly IUnitOfWork _uow;

        public UserService(UserManager<ApplicationUser> userManager, SignInManager<ApplicationUser> signInManager, ITokenService tokenService,
            IUserRepository userRepository, ICategoryRepository categoryRepository, IS3Service s3Service, IUnitOfWork uow)
        {
            _userManager = userManager;
            _signInManager = signInManager;
            _tokenService = tokenService;
            _userRepository = userRepository;
            _categoryRepository = categoryRepository;
            _s3Service = s3Service;
            _uow = uow;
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

            var roles = (await _userManager.GetRolesAsync(user)).ToList();

            var claimsIdentity = new ClaimsIdentity(new[]
            {
                new Claim(ClaimTypes.Name, user.UserName ?? string.Empty),
                new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
                new Claim(AuthorizationConstants.Remember, remember.ToString().ToLowerInvariant()),
            });
            claimsIdentity.AddClaims(roles.Select(role => new Claim(ClaimTypes.Role, role)));

            return new UserResponse(user.Id, user.UserName, user.Email, roles, _tokenService.GenerateJWTToken(claimsIdentity));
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

        public Task<List<UserResponse>> GetUsersAsync()
        {
            return _userRepository.GetUsersAsync();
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
