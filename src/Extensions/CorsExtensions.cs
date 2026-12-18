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
                    // Content-Type: corpos JSON (login, refresh) exigem preflight com ele
                    .WithHeaders(HeaderNames.Authorization, HeaderNames.ContentType)
                    .WithMethods(HttpMethods.Get, HttpMethods.Post, HttpMethods.Put, HttpMethods.Delete)
                    // Total das listas paginadas, que o navegador só deixa ler se exposto
                    .WithExposedHeaders(Controllers.BaseApiController.TotalCountHeader));
            });

            return services;
        }
    }
}
