using OpenTelemetry;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;

namespace SACA.Extensions
{
    public static class ObservabilityExtensions
    {
        /// <summary>
        /// OpenTelemetry (traces, métricas e logs via OTLP), no lugar do Sentry
        /// removido. Só liga com OTEL_EXPORTER_OTLP_ENDPOINT definido; sem ele
        /// nada é instalado. Demais ajustes pelas variáveis padrão do OpenTelemetry
        /// (OTEL_SERVICE_NAME, OTEL_EXPORTER_OTLP_PROTOCOL, OTEL_EXPORTER_OTLP_HEADERS...).
        /// Os logs continuam saindo também no console.
        /// </summary>
        public static WebApplicationBuilder AddObservability(this WebApplicationBuilder builder)
        {
            if (string.IsNullOrWhiteSpace(builder.Configuration["OTEL_EXPORTER_OTLP_ENDPOINT"]))
            {
                return builder;
            }

            builder.Services.AddOpenTelemetry()
                .ConfigureResource(resource => resource.AddService(
                    serviceName: builder.Configuration["OTEL_SERVICE_NAME"] ?? "saca",
                    serviceVersion: Environment.GetEnvironmentVariable("APP_VERSION") ?? "dev"))
                .WithTracing(tracing => tracing
                    // O healthcheck do Docker bate a cada 30 s: fora dos traces
                    .AddAspNetCoreInstrumentation(options => options.Filter = context => !context.Request.Path.StartsWithSegments("/health"))
                    // Inclui as chamadas ao S3, que o AWS SDK faz com HttpClient
                    .AddHttpClientInstrumentation()
                    // O Npgsql emite os próprios traces e métricas
                    .AddSource("Npgsql"))
                .WithMetrics(metrics => metrics
                    .AddAspNetCoreInstrumentation()
                    .AddHttpClientInstrumentation()
                    // Métricas de runtime embutidas no .NET 9+ (GC, threads, exceções)
                    .AddMeter("System.Runtime")
                    .AddMeter("Npgsql"))
                .WithLogging()
                .UseOtlpExporter();

            return builder;
        }
    }
}
