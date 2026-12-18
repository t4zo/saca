using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using SACA.Data;
using SACA.Options;

namespace SACA.Extensions
{
    public static class JwtSecurityExtensions
    {
        public static IServiceCollection AddJwtSecurity(this IServiceCollection services)
        {
            services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();

            // Configurado na resolução das opções, e não com BuildServiceProvider()
            // no registro (que criava um segundo container e congelava a configuração)
            services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
                .Configure<IOptions<AppOptions>, IOptions<IdentityOptions>>((options, appOptions, identityOptions) =>
                {
                    var token = appOptions.Value.Token;
                    var securityStampClaimType = identityOptions.Value.ClaimsIdentity.SecurityStampClaimType;

                    options.MapInboundClaims = true;
                    options.TokenValidationParameters = new TokenValidationParameters
                    {
                        ValidateIssuerSigningKey = true,
                        IssuerSigningKey = token.Key,

                        ValidateIssuer = true,
                        ValidIssuer = token.Issuer,

                        ValidateAudience = true,
                        ValidAudience = token.Audience,

                        ValidateLifetime = true
                    };

                    options.Events = new JwtBearerEvents
                    {
                        OnTokenValidated = context => ValidateUserAsync(context, securityStampClaimType)
                    };
                });

            return services;
        }

        // Um JWT válido não basta: o usuário precisa existir e o security stamp do
        // token precisa ser o atual. Assim o token de um usuário removido, ou
        // emitido antes de uma troca de senha, para de funcionar na hora.
        // Tokens emitidos antes desta versão não têm o stamp: só a existência do
        // usuário é conferida, e eles expiram no prazo normal
        private static async Task ValidateUserAsync(TokenValidatedContext context, string securityStampClaimType)
        {
            var principal = context.Principal;
            var userId = principal?.GetId();
            if (principal is null || userId is null)
            {
                context.Fail("Token sem identificação do usuário");
                return;
            }

            var dbContext = context.HttpContext.RequestServices.GetRequiredService<ApplicationDbContext>();
            var user = await dbContext.Users
                .AsNoTracking()
                .Where(user => user.Id == userId)
                .Select(user => new { user.SecurityStamp })
                .SingleOrDefaultAsync(context.HttpContext.RequestAborted);

            if (user is null)
            {
                context.Fail("Usuário não existe mais");
                return;
            }

            var tokenStamp = principal.FindFirst(securityStampClaimType)?.Value;
            if (tokenStamp is not null && tokenStamp != user.SecurityStamp)
            {
                context.Fail("Token revogado");
            }
        }
    }
}
