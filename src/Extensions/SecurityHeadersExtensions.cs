using Microsoft.AspNetCore.HttpOverrides;
using System.Net;
using IPNetwork = Microsoft.AspNetCore.HttpOverrides.IPNetwork;

namespace SACA.Extensions
{
    public static class SecurityHeadersExtensions
    {
        // Rede overlay do Dokploy (dokploy-network), onde roda o Traefik que
        // termina o TLS. Só requisições vindas dela (ou do loopback, que já é
        // confiável por padrão) podem definir X-Forwarded-For/-Proto.
        private static readonly IPNetwork DokployNetwork = new(IPAddress.Parse("10.0.1.0"), 24);

        public static IServiceCollection AddSecurityHeaders(this IServiceCollection services)
        {
            services.Configure<ForwardedHeadersOptions>(options =>
            {
                options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
                options.KnownNetworks.Add(DokployNetwork);
            });

            services.AddHsts(options =>
            {
                options.MaxAge = TimeSpan.FromDays(730);
                options.IncludeSubDomains = true;
            });

            return services;
        }

        /// <summary>
        /// Acrescenta os cabeçalhos de segurança em todas as respostas. CSP e
        /// X-Frame-Options só quando <paramref name="strict"/> (fora de
        /// Development), porque em Development o app serve o Swagger UI e a
        /// página de exceção, que são HTML com scripts e estilos.
        /// </summary>
        public static IApplicationBuilder UseSecurityHeaders(this IApplicationBuilder app, bool strict)
        {
            return app.Use(async (context, next) =>
            {
                // OnStarting para valer também nas respostas de erro, em que
                // o ProblemDetails limpa os cabeçalhos já definidos
                context.Response.OnStarting(() =>
                {
                    var headers = context.Response.Headers;
                    headers["X-Content-Type-Options"] = "nosniff";
                    headers["Referrer-Policy"] = "strict-origin-when-cross-origin";

                    if (strict)
                    {
                        headers["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'";
                        headers["X-Frame-Options"] = "DENY";
                    }

                    return Task.CompletedTask;
                });

                await next(context);
            });
        }
    }
}
