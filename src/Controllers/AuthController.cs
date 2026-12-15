using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SACA.Constants;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;

namespace SACA.Controllers
{
    public class AuthController : BaseApiController
    {
        private readonly IS3Service _s3Service;
        private readonly MapperlyMapper _mapper;
        private readonly ICategoryRepository _categoryRepository;
        private readonly IUserRepository _userRepository;
        private readonly IUnityOfWork _uow;
        private readonly IUserService _userService;

        public AuthController(
            IUserService userService,
            IS3Service s3Service,
            MapperlyMapper mapper,
            ICategoryRepository categoryRepository,
            IUserRepository userRepository,
            IUnityOfWork unityOfWork
        )
        {
            _userService = userService;
            _s3Service = s3Service;
            _mapper = mapper;
            _categoryRepository = categoryRepository;
            _userRepository = userRepository;
            _uow = unityOfWork;
        }

        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
        [HttpPost("signin")]
        public async Task<ActionResult<UserResponse>> SignIn(SignInRequest signInRequest)
        {
            try
            {
                return await _userService.LogInAsync(signInRequest.Email, signInRequest.Password, signInRequest.Remember);
            }
            catch (ArgumentException argumentException)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = argumentException.Message });
            }
        }

        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
        [HttpPost("signup")]
        public async Task<ActionResult<UserResponse>> Create(SignUpRequest signUpRequest)
        {
            try
            {
                // Uma transação só: antes, uma falha no meio deixava o usuário criado
                // sem role ou sem categorias
                await using (var transaction = await _uow.BeginTransactionAsync())
                {
                    var applicationUser = await _userService.SignUpAsync(signUpRequest);
                    await _userService.AssignDefaultRoleAsync(applicationUser);

                    applicationUser.Categories = await _categoryRepository.GetCommonCategoriesAsync();
                    await _uow.SaveChangesAsync();

                    await transaction.CommitAsync();
                }

                return await _userService.LogInAsync(signUpRequest.Email, signUpRequest.Password);
            }
            catch (ArgumentException argumentException)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = argumentException.Message });
            }
        }

        [HttpDelete("user")]
        public async Task<ActionResult<UserResponse>> Remove()
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return Unauthorized();
            }

            return await RemoveUserAsync(userId.Value);
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpDelete("user/{id}")]
        public async Task<ActionResult<UserResponse>> Remove(int id)
        {
            return await RemoveUserAsync(id);
        }

        // Banco primeiro (as imagens saem em cascata), arquivos do S3 depois: se o
        // S3 falhar sobram arquivos órfãos, nunca um usuário sem as imagens dele
        private async Task<ActionResult<UserResponse>> RemoveUserAsync(int id)
        {
            var user = await _userRepository.GetUserAsync(id);
            if (user is null)
            {
                return NotFound();
            }

            var result = await _userService.DeleteAsync(user);
            if (!result.Succeeded)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = result.Errors.First().Description });
            }

            await _s3Service.RemoveFolderAsync(user.Id.ToString());

            return _mapper.MapToUserResponse(user);
        }
    }
}
