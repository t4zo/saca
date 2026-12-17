using SACA.Entities.Responses;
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

        public const string TotalCountHeader = "X-Total-Count";

        /// <summary>
        /// O corpo continua sendo a lista (o formato de antes); o total vai no
        /// cabeçalho X-Total-Count, exposto ao front-end pelo CORS. Nas actions, o
        /// PageRequest não pode se chamar "page": com ?page= na URL o model
        /// binding o tomaria como prefixo e a paginação viria vazia.
        /// </summary>
        protected List<T> WithTotalCount<T>(PagedList<T> page)
        {
            Response.Headers[TotalCountHeader] = page.TotalCount.ToString(System.Globalization.CultureInfo.InvariantCulture);
            return page.Items;
        }
    }
}
