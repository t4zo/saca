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
        protected override void ConfigureWebHost(IWebHostBuilder builder) => builder.UseEnvironment("Production");
    }

    private const string PublicHost = "saca.taciosc.com";

    private readonly ProductionFactory _factory;

    public SecurityHeadersTests(ProductionFactory factory)
    {
        _factory = factory;
    }

    private Task<HttpContext> GetRootAsync(IPAddress remoteIp, string forwardedProto = null)
    {
        return _factory.Server.SendAsync(context =>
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
}
