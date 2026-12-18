using Microsoft.AspNetCore.RateLimiting;
using System.Threading.RateLimiting;

namespace SACA.Extensions;

public static class RateLimitingExtensions
{
    public const string AuthPolicy = "auth";
    public const string RefreshPolicy = "refresh";

    /// <summary>
    /// Limita login e cadastro por IP (janela fixa), contra força bruta e criação
    /// em massa de contas. Configurável em RateLimiting:Auth:PermitLimit e
    /// RateLimiting:Auth:WindowSeconds. O IP vem do X-Forwarded-For do Traefik
    /// (UseForwardedHeaders), não do proxy. Refresh e logout têm cota própria
    /// (RateLimiting:Refresh:*), maior, para não disputar com o login.
    /// </summary>
    public static IServiceCollection AddAuthRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(_ => { });

        // Lido na resolução das opções, para valer também a configuração dos testes
        services.AddOptions<RateLimiterOptions>().Configure<IConfiguration>((options, configuration) =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            AddPerIpPolicy(options, configuration, AuthPolicy, "RateLimiting:Auth", defaultPermitLimit: 10);
            AddPerIpPolicy(options, configuration, RefreshPolicy, "RateLimiting:Refresh", defaultPermitLimit: 30);
        });

        return services;
    }

    private static void AddPerIpPolicy(RateLimiterOptions options, IConfiguration configuration, string policyName,
        string section, int defaultPermitLimit)
    {
        var permitLimit = configuration.GetValue($"{section}:PermitLimit", defaultPermitLimit);
        var window = TimeSpan.FromSeconds(configuration.GetValue($"{section}:WindowSeconds", 60));

        options.AddPolicy(policyName, context => RateLimitPartition.GetFixedWindowLimiter(
            context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = permitLimit, Window = window, QueueLimit = 0 }));
    }
}
