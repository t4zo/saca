using FluentAssertions;
using SACA.Tests.Integration.SecurityHeaders;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.Platform;

/// <summary>
/// Endereço cadastrado nas lojas e mostrado no app. Não usa o banco. Em Production,
/// como no ar, para valer a CSP restrita da API.
/// </summary>
public class PrivacyPageTests : IClassFixture<SecurityHeadersTests.ProductionFactory>
{
    private readonly HttpClient _client;

    public PrivacyPageTests(SecurityHeadersTests.ProductionFactory factory)
    {
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task IsPublicHtml_WithTheAccountDeletionSection()
    {
        var response = await _client.GetAsync("/privacidade");
        var html = await response.Content.ReadAsStringAsync();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        response.Content.Headers.ContentType!.ToString().Should().Be("text/html; charset=utf-8");
        html.Should().Contain("Política de Privacidade do SACA");
        // Link de exclusão de conta cadastrado na Play Console: /privacidade#excluir-conta
        html.Should().Contain("id=\"excluir-conta\"");
    }

    // Sem a CSP própria, a da API ('none') deixaria a página sem estilo
    [Fact]
    public async Task HasItsOwnCsp_AllowingOnlyItsStyle()
    {
        var response = await _client.GetAsync("/privacidade");

        var policy = response.Headers.GetValues("Content-Security-Policy").Single();
        policy.Should().StartWith("default-src 'none'; style-src 'sha256-");
        policy.Should().NotContain("unsafe");
        response.Headers.GetValues("X-Frame-Options").Single().Should().Be("DENY");
    }

    // Verificadores de link usam HEAD
    [Fact]
    public async Task AnswersHead()
    {
        var response = await _client.SendAsync(new HttpRequestMessage(HttpMethod.Head, "/privacidade"));

        response.StatusCode.Should().Be(HttpStatusCode.OK);
    }
}
