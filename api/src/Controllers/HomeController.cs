using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace SACA.Controllers
{
    [ApiController]
    public class HomeController : ControllerBase
    {
        // Versão da imagem em execução (commit), no lugar do "v0.3.0" fixo. O
        // antigo /env expunha o nome do ambiente sem autenticação e foi removido
        [AllowAnonymous]
        [HttpGet("/")]
        public ActionResult<string> Index()
        {
            return $"SACA {Environment.GetEnvironmentVariable("APP_VERSION") ?? "dev"}";
        }
    }
}
