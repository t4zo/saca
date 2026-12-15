using Microsoft.AspNetCore.Cors.Infrastructure;
using Microsoft.Extensions.Options;
using Microsoft.Net.Http.Headers;
using SACA.Constants;

namespace SACA.Extensions
{
    public static class CorsExtensions
    {
        public static IServiceCollection AddCustomCors(this IServiceCollection services)
        {
            services.AddCors();

            // Lido na resolução das opções, sem BuildServiceProvider() no registro
            services.AddOptions<CorsOptions>().Configure<IConfiguration>((options, configuration) =>
            {
                var allowedOrigins = configuration.GetSection(AuthorizationConstants.AllowedOrigins).Get<string[]>() ?? Array.Empty<string>();

                options.AddDefaultPolicy(policy => policy
                    .WithOrigins(allowedOrigins)
                    .WithHeaders(HeaderNames.Authorization)
                    .WithMethods(HttpMethods.Get, HttpMethods.Post, HttpMethods.Put, HttpMethods.Delete));
            });

            return services;
        }
    }
}
