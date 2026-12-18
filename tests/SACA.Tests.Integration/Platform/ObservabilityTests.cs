using FluentAssertions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.DependencyInjection;
using OpenTelemetry.Trace;
using System.Net;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.Platform;

[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class ObservabilityTests
{
    private readonly IntegrationTestFactory _integrationTestFactory;

    public ObservabilityTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
    }

    [Fact]
    public void WithoutOtlpEndpoint_OpenTelemetryIsNotInstalled()
    {
        _integrationTestFactory.Services.GetService<TracerProvider>().Should().BeNull();
    }

    [Fact]
    public async Task WithOtlpEndpoint_OpenTelemetryIsInstalled_AndAppKeepsWorking()
    {
        // Coletor inexistente: a exportação falha em segundo plano, sem afetar as requisições
        await using var factory = _integrationTestFactory.WithWebHostBuilder(builder =>
            builder.UseSetting("OTEL_EXPORTER_OTLP_ENDPOINT", "http://127.0.0.1:1"));
        var client = factory.CreateClient();

        factory.Services.GetService<TracerProvider>().Should().NotBeNull();
        (await client.GetAsync("v0/Categories")).StatusCode.Should().Be(HttpStatusCode.OK);
    }
}
