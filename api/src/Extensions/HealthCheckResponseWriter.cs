using Microsoft.Extensions.Diagnostics.HealthChecks;
using System.Text.Json;

namespace SACA.Extensions;

/// <summary>
/// Resposta JSON do /health no mesmo formato do writer do HealthChecks.UI usado
/// antes (status, totalDuration, entries com status e description): o deploy
/// procura o commit da imagem na description do check "version".
/// </summary>
public static class HealthCheckResponseWriter
{
    private static readonly JsonSerializerOptions JsonOptions = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    public static Task WriteAsync(HttpContext context, HealthReport report)
    {
        context.Response.ContentType = "application/json";

        var response = new
        {
            Status = report.Status.ToString(),
            TotalDuration = report.TotalDuration.ToString(),
            Entries = report.Entries.ToDictionary(
                entry => entry.Key,
                entry => new
                {
                    Status = entry.Value.Status.ToString(),
                    entry.Value.Description,
                    Duration = entry.Value.Duration.ToString(),
                }),
        };

        return context.Response.WriteAsync(JsonSerializer.Serialize(response, JsonOptions));
    }
}
