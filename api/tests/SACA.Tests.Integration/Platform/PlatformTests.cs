using FluentAssertions;
using SACA.Entities.Requests;
using System.Net;
using System.Net.Http;
using System.Net.Http.Json;
using System.Text.Json;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.Platform;

/// <summary>Comportamentos que mudaram com a atualização para .NET 10.</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class PlatformTests
{
    private readonly HttpClient _client;

    public PlatformTests(IntegrationTestFactory integrationTestFactory)
    {
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    // O deploy procura o commit da imagem na description do check "version"
    [Fact]
    public async Task Health_ShouldReportDatabaseStorageAndVersion()
    {
        var response = await _client.GetAsync("/health");
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var entries = json.RootElement.GetProperty("entries");

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        json.RootElement.GetProperty("status").GetString().Should().Be("Healthy");
        entries.GetProperty("database").GetProperty("status").GetString().Should().Be("Healthy");
        entries.GetProperty("storage").GetProperty("status").GetString().Should().Be("Healthy");
        entries.GetProperty("version").GetProperty("description").GetString().Should().NotBeNullOrEmpty();
    }

    [Fact]
    public async Task HealthLive_ShouldBeHealthyWithoutChecks()
    {
        var response = await _client.GetAsync("/health/live");

        response.StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task SignUp_ShouldReturnValidationProblem_WhenRequestIsInvalid()
    {
        var response = await _client.PostAsJsonAsync("v0/Auth/signup", new SignUpRequest
        {
            UserName = "x",
            Email = "não-é-email",
            Password = "123qwe",
            ConfirmPassword = "outra1",
        });
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var errors = json.RootElement.GetProperty("errors");

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        errors.TryGetProperty("Email", out _).Should().BeTrue();
        errors.TryGetProperty("ConfirmPassword", out _).Should().BeTrue();
    }
}
