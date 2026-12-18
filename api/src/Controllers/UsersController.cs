using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Constants;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Interfaces;

namespace SACA.Controllers
{
    public class UsersController : BaseApiController
    {
        private readonly IUserService _userService;

        public UsersController(IUserService userService)
        {
            _userService = userService;
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpGet]
        public async Task<ActionResult<List<UserResponse>>> GetAll([FromQuery] PageRequest paging)
        {
            return WithTotalCount(await _userService.GetUsersAsync(paging));
        }

        // Só o próprio usuário ou um Superuser (era anônimo e expunha e-mail e roles)
        [HttpGet("{id}")]
        public async Task<ActionResult<UserResponse>> Get(int id)
        {
            if (CurrentUserId != id && !User.IsInRole(AuthorizationConstants.Roles.Superuser))
            {
                return Forbid();
            }

            return await _userService.GetUserAsync(id);
        }
    }
}
