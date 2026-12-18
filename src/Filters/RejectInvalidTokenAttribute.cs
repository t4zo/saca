using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using System.Net.Http.Headers;

namespace SACA.Filters
{
    /// <summary>
    /// Para rotas que aceitam visitantes (<c>[AllowAnonymous]</c>) mas respondem
    /// conforme o usuário: se a requisição traz um token que não vale (vencido,
    /// revogado ou assinado com outra chave), responde 401 em vez de tratá-la como
    /// de um visitante. Sem isso o cliente recebia a versão de visitante sem saber
    /// que precisava renovar a sessão (no app, a prancha perdia as imagens
    /// pessoais, inclusive na cópia offline).
    /// </summary>
    [AttributeUsage(AttributeTargets.Class | AttributeTargets.Method)]
    public sealed class RejectInvalidTokenAttribute : Attribute, IAuthorizationFilter
    {
        public void OnAuthorization(AuthorizationFilterContext context)
        {
            var httpContext = context.HttpContext;
            if (httpContext.User.Identity?.IsAuthenticated == true)
            {
                return;
            }

            var sentBearerToken = AuthenticationHeaderValue.TryParse(httpContext.Request.Headers.Authorization, out var header)
                && string.Equals(header.Scheme, JwtBearerDefaults.AuthenticationScheme, StringComparison.OrdinalIgnoreCase);

            if (sentBearerToken)
            {
                // O desafio do JwtBearer responde 401 com WWW-Authenticate: Bearer error="invalid_token"
                context.Result = new ChallengeResult(JwtBearerDefaults.AuthenticationScheme);
            }
        }
    }
}
