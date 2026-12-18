using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SACA.Constants;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Interfaces;

namespace SACA.Controllers
{
    public class AuthController : BaseApiController
    {
        private readonly IUserService _userService;

        public AuthController(IUserService userService)
        {
            _userService = userService;
        }

        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
        [HttpPost("signin")]
        public async Task<ActionResult<UserResponse>> SignIn(SignInRequest signInRequest)
        {
            return await _userService.LogInAsync(signInRequest.Email, signInRequest.Password, signInRequest.Remember);
        }

        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
        [HttpPost("signup")]
        public async Task<ActionResult<UserResponse>> Create(SignUpRequest signUpRequest)
        {
            return await _userService.SignUpAsync(signUpRequest);
        }

        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.RefreshPolicy)]
        [HttpPost("refresh")]
        public async Task<ActionResult<UserResponse>> Refresh(RefreshTokenRequest request)
        {
            return await _userService.RefreshAsync(request.RefreshToken);
        }

        // Anônimo: encerra a sessão mesmo com o token de acesso já vencido
        [AllowAnonymous]
        [EnableRateLimiting(RateLimitingExtensions.RefreshPolicy)]
        [HttpPost("signout")]
        public async Task<IActionResult> EndSession(RefreshTokenRequest request)
        {
            await _userService.SignOutAsync(request.RefreshToken);
            return NoContent();
        }

        [HttpDelete("user")]
        public async Task<ActionResult<UserResponse>> Remove()
        {
            return await _userService.RemoveAsync(CurrentUserId);
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpDelete("user/{id}")]
        public async Task<ActionResult<UserResponse>> Remove(int id)
        {
            return await _userService.RemoveAsync(id);
        }
    }
}
