using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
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
                .Configure<IOptions<AppOptions>>((options, appOptions) =>
                {
                    var token = appOptions.Value.Token;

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
                });

            return services;
        }
    }
}
