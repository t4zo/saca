using Microsoft.AspNetCore.Mvc;
using SACA.Exceptions;
using SACA.Extensions;

namespace SACA.Controllers
{
    [Route("v0/[controller]")]
    [ApiController]
    public class BaseApiController : ControllerBase
    {
        /// <summary>Id do usuário do token; sem ele, 401.</summary>
        protected int CurrentUserId => User.GetId() ?? throw new UnauthorizedException();
    }
}
