using Microsoft.AspNetCore.HttpOverrides;
using System.Net;

namespace SACA.Extensions
{
    public static class SecurityHeadersExtensions
    {
        // Redes (CIDR, separadas por vírgula) dos proxies que terminam o TLS,
        // ex.: a dokploy-network onde roda o Traefik. Só requisições vindas
        // delas (ou do loopback, já confiável por padrão) podem definir
        // X-Forwarded-For/-Proto. Variável de ambiente:
        // ForwardedHeaders__KnownNetworks (padrão no appsettings.json).
        public const string KnownNetworksKey = "ForwardedHeaders:KnownNetworks";

        public static IServiceCollection AddSecurityHeaders(this IServiceCollection services)
        {
            // Lido na resolução das opções (não no registro) para enxergar
            // também a configuração sobrescrita nos testes
            // ValidateOnStart: valor inválido derruba o app já na inicialização
            services.AddOptions<ForwardedHeadersOptions>().ValidateOnStart().Configure<IConfiguration>((options, configuration) =>
            {
                options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;

                var networks = configuration[KnownNetworksKey] ?? string.Empty;
                foreach (var cidr in networks.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
                {
                    options.KnownIPNetworks.Add(ParseNetwork(cidr));
                }
            });

            services.AddHsts(options =>
            {
                options.MaxAge = TimeSpan.FromDays(730);
                options.IncludeSubDomains = true;
            });

            return services;
        }

        private static System.Net.IPNetwork ParseNetwork(string cidr)
        {
            var parts = cidr.Split('/');
            if (parts.Length == 2
                && IPAddress.TryParse(parts[0], out var prefix)
                && int.TryParse(parts[1], out var length)
                && length >= 0
                && length <= (prefix.AddressFamily == System.Net.Sockets.AddressFamily.InterNetworkV6 ? 128 : 32))
            {
                return new System.Net.IPNetwork(prefix, length);
            }

            throw new InvalidOperationException($"{KnownNetworksKey}: rede inválida '{cidr}' (use CIDR, ex.: 10.0.1.0/24)");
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
                        // A página da política de privacidade define a própria CSP
                        headers.TryAdd("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'");
                        headers["X-Frame-Options"] = "DENY";
                    }

                    return Task.CompletedTask;
                });

                await next(context);
            });
        }
    }
}
