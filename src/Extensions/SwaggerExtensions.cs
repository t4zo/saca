using Microsoft.OpenApi;

namespace SACA.Extensions
{
    public static class SwaggerExtensions
    {
        private const string BearerScheme = "bearer";

        public static IServiceCollection AddSwagger(this IServiceCollection services)
        {
            services.AddSwaggerGen(options =>
            {
                options.SwaggerDoc("v0", new OpenApiInfo
                {
                    Version = "v0",
                    Title = "SACA API",
                    Description = "Endpoints da API do SACA"
                });

                options.AddSecurityDefinition(BearerScheme, new OpenApiSecurityScheme
                {
                    Type = SecuritySchemeType.Http,
                    Scheme = BearerScheme,
                    BearerFormat = "JWT",
                    Description = "Token JWT obtido em /v0/auth/signin"
                });

                options.AddSecurityRequirement(document => new OpenApiSecurityRequirement
                {
                    [new OpenApiSecuritySchemeReference(BearerScheme, document)] = []
                });
            });

            return services;
        }

        public static IApplicationBuilder UseCustomSwagger(this IApplicationBuilder app)
        {
            app.UseSwagger();
            app.UseSwaggerUI(options =>
            {
                options.SwaggerEndpoint("/swagger/v0/swagger.json", "SACA API v0");
                options.RoutePrefix = "swagger";
            });

            return app;
        }
    }
}
