using FluentAssertions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using System;
using System.Net;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.SecurityHeaders;

// Não usa o banco: "/" não toca no Postgres, então não precisa do Testcontainers
public class SecurityHeadersTests : IClassFixture<SecurityHeadersTests.ProductionFactory>
{
    public class ProductionFactory : WebApplicationFactory<Program>
    {
        // Sem banco: estes testes só olham os cabeçalhos
        protected override void ConfigureWebHost(IWebHostBuilder builder) => builder
            .UseEnvironment("Production")
            .UseSetting("Database:SeedOnStartup", "false")
            // Em Production não há user secrets: sem esta chave a API não sobe
            .UseSetting("AppOptions:Token:SecurityKey", IntegrationTestFactory.TestSigningKey);
    }

    // Simula ForwardedHeaders__KnownNetworks=192.168.50.0/24 no ambiente
    public class CustomNetworkFactory : ProductionFactory
    {
        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            base.ConfigureWebHost(builder);
            builder.UseSetting(SACA.Extensions.SecurityHeadersExtensions.KnownNetworksKey, "192.168.50.0/24");
        }
    }

    // Domínio público vindo da variável de ambiente APP_URL (definida no
    // ci-cd.yml). Sem ela (ex.: rodando local), usa um domínio reservado:
    // o teste só precisa de um host que não seja localhost, para o qual o
    // ASP.NET Core nunca envia HSTS.
    private static readonly string PublicHost =
        Uri.TryCreate(Environment.GetEnvironmentVariable("APP_URL"), UriKind.Absolute, out var appUrl)
            ? appUrl.Host
            : "example.com";

    private readonly ProductionFactory _factory;

    public SecurityHeadersTests(ProductionFactory factory)
    {
        _factory = factory;
    }

    private Task<HttpContext> GetRootAsync(IPAddress remoteIp, string forwardedProto = null) =>
        GetRootAsync(_factory, remoteIp, forwardedProto);

    private static Task<HttpContext> GetRootAsync(WebApplicationFactory<Program> factory, IPAddress remoteIp, string forwardedProto = null)
    {
        return factory.Server.SendAsync(context =>
        {
            context.Request.Method = HttpMethods.Get;
            context.Request.Path = "/";
            context.Request.Host = new HostString(PublicHost);
            context.Connection.RemoteIpAddress = remoteIp;
            if (forwardedProto is not null)
            {
                context.Request.Headers["X-Forwarded-Proto"] = forwardedProto;
            }
        });
    }

    [Fact]
    public async Task Should_SendSecurityHeaders_OnEveryResponse()
    {
        var context = await GetRootAsync(IPAddress.Loopback);
        var headers = context.Response.Headers;

        context.Response.StatusCode.Should().Be(StatusCodes.Status200OK);
        headers["X-Content-Type-Options"].ToString().Should().Be("nosniff");
        headers["Referrer-Policy"].ToString().Should().Be("strict-origin-when-cross-origin");
        headers["Content-Security-Policy"].ToString().Should().Be("default-src 'none'; frame-ancestors 'none'");
        headers["X-Frame-Options"].ToString().Should().Be("DENY");
        headers.ContainsKey("Server").Should().BeFalse();
    }

    [Fact]
    public async Task Should_SendHsts_WhenTrustedProxyForwardsHttps()
    {
        var context = await GetRootAsync(IPAddress.Parse("10.0.1.7"), forwardedProto: "https");

        context.Request.Scheme.Should().Be("https");
        context.Response.Headers["Strict-Transport-Security"].ToString()
            .Should().Be($"max-age={(int)TimeSpan.FromDays(730).TotalSeconds}; includeSubDomains");
    }

    [Fact]
    public async Task Should_NotSendHsts_WhenRequestIsPlainHttp()
    {
        var context = await GetRootAsync(IPAddress.Parse("10.0.1.7"));

        context.Request.Scheme.Should().Be("http");
        context.Response.Headers.ContainsKey("Strict-Transport-Security").Should().BeFalse();
    }

    [Fact]
    public async Task Should_IgnoreForwardedProto_FromUntrustedSource()
    {
        var context = await GetRootAsync(IPAddress.Parse("203.0.113.10"), forwardedProto: "https");

        context.Request.Scheme.Should().Be("http");
        context.Response.Headers.ContainsKey("Strict-Transport-Security").Should().BeFalse();
    }

    [Fact]
    public async Task Should_TrustNetwork_FromConfiguration()
    {
        using var factory = new CustomNetworkFactory();

        var fromConfigured = await GetRootAsync(factory, IPAddress.Parse("192.168.50.20"), forwardedProto: "https");
        var fromDefault = await GetRootAsync(factory, IPAddress.Parse("10.0.1.7"), forwardedProto: "https");

        fromConfigured.Response.Headers.ContainsKey("Strict-Transport-Security").Should().BeTrue();
        fromDefault.Response.Headers.ContainsKey("Strict-Transport-Security").Should().BeFalse();
    }
}
