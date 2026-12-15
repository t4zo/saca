using Microsoft.AspNetCore.RateLimiting;
using System.Threading.RateLimiting;

namespace SACA.Extensions;

public static class RateLimitingExtensions
{
    public const string AuthPolicy = "auth";

    /// <summary>
    /// Limita login e cadastro por IP (janela fixa), contra força bruta e criação
    /// em massa de contas. Configurável em RateLimiting:Auth:PermitLimit e
    /// RateLimiting:Auth:WindowSeconds. O IP vem do X-Forwarded-For do Traefik
    /// (UseForwardedHeaders), não do proxy.
    /// </summary>
    public static IServiceCollection AddAuthRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(_ => { });

        // Lido na resolução das opções, para valer também a configuração dos testes
        services.AddOptions<RateLimiterOptions>().Configure<IConfiguration>((options, configuration) =>
        {
            var permitLimit = configuration.GetValue("RateLimiting:Auth:PermitLimit", 10);
            var window = TimeSpan.FromSeconds(configuration.GetValue("RateLimiting:Auth:WindowSeconds", 60));

            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            options.AddPolicy(AuthPolicy, context => RateLimitPartition.GetFixedWindowLimiter(
                context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = permitLimit, Window = window, QueueLimit = 0 }));
        });

        return services;
    }
}
