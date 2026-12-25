using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Tests.Integration.AuthController;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.Platform;

[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class PaginationAndCorsTests : IAsyncLifetime
{
    private const string TotalCount = "X-Total-Count";

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public PaginationAndCorsTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Fact]
    public async Task Images_WithoutPaging_ReturnsEverything_WithTotalCount()
    {
        var token = await SignUpWithImagesAsync(3);

        var response = await SendAsync(HttpMethod.Get, "v0/Images", token);

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        (await response.Content.ReadFromJsonAsync<List<ImageResponse>>()).Should().HaveCount(3);
        response.Headers.GetValues(TotalCount).Should().Equal("3");
    }

    [Fact]
    public async Task Images_WithPaging_ReturnsPagesInOrder()
    {
        var token = await SignUpWithImagesAsync(3);

        var first = await SendAsync(HttpMethod.Get, "v0/Images?page=1&pageSize=2", token);
        var second = await SendAsync(HttpMethod.Get, "v0/Images?page=2&pageSize=2", token);
        var firstItems = await first.Content.ReadFromJsonAsync<List<ImageResponse>>();
        var secondItems = await second.Content.ReadFromJsonAsync<List<ImageResponse>>();

        firstItems.Should().HaveCount(2);
        secondItems.Should().ContainSingle();
        firstItems.Concat(secondItems).Select(i => i.Id).Should().BeInAscendingOrder().And.OnlyHaveUniqueItems();
        first.Headers.GetValues(TotalCount).Should().Equal("3");
        second.Headers.GetValues(TotalCount).Should().Equal("3");
    }

    [Theory]
    [InlineData("page=0")]
    [InlineData("pageSize=0")]
    [InlineData("pageSize=101")]
    [InlineData("page=abc")]
    public async Task Images_WithInvalidPaging_ReturnsBadRequest(string query)
    {
        var token = await SignUpWithImagesAsync(0);

        (await SendAsync(HttpMethod.Get, $"v0/Images?{query}", token)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Users_WithPaging_ReturnsPageWithRoles()
    {
        var superuser = await new SignInAuthControllerTests(_integrationTestFactory).Should_SignInUser_WhenUserExist(1);

        var response = await SendAsync(HttpMethod.Get, "v0/Users?pageSize=1", superuser.Token);
        var users = await response.Content.ReadFromJsonAsync<List<UserResponse>>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        users.Should().ContainSingle().Which.Roles.Should().Equal("Superuser");
        int.Parse(response.Headers.GetValues(TotalCount).Single()).Should().BeGreaterThanOrEqualTo(TestUsers.All.Length);
    }

    [Fact]
    public async Task Cors_AllowsJsonBodies_AndExposesTotalCount()
    {
        const string origin = "https://front.saca.test";
        await using var factory = _integrationTestFactory.WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(new Dictionary<string, string> { ["AllowedOrigins:0"] = origin })));
        var client = factory.CreateClient();

        using var preflight = new HttpRequestMessage(HttpMethod.Options, "v0/auth/refresh");
        preflight.Headers.Add("Origin", origin);
        preflight.Headers.Add("Access-Control-Request-Method", "POST");
        preflight.Headers.Add("Access-Control-Request-Headers", "content-type,authorization");
        var preflightResponse = await client.SendAsync(preflight);

        preflightResponse.Headers.GetValues("Access-Control-Allow-Origin").Should().Equal(origin);
        string.Join(",", preflightResponse.Headers.GetValues("Access-Control-Allow-Headers")).ToLowerInvariant()
            .Should().Contain("content-type").And.Contain("authorization");

        using var request = new HttpRequestMessage(HttpMethod.Get, "v0/Categories");
        request.Headers.Add("Origin", origin);
        var response = await client.SendAsync(request);

        response.Headers.GetValues("Access-Control-Expose-Headers").Should().Contain(TotalCount);
    }

    private async Task<string> SignUpWithImagesAsync(int imageCount)
    {
        var email = $"{Guid.NewGuid():N}@saca.test";
        var signUp = await _client.PostAsJsonAsync("v0/Auth/signup",
            new SignUpRequest { UserName = email, Email = email, Password = "caderno-azul-1", ConfirmPassword = "caderno-azul-1" });
        signUp.StatusCode.Should().Be(HttpStatusCode.OK);
        var token = (await signUp.Content.ReadFromJsonAsync<UserResponse>()).Token;

        var asset = await File.ReadAllBytesAsync(Path.Combine(AppContext.BaseDirectory, "Assets", "gato.jpg"));
        for (var i = 0; i < imageCount; i++)
        {
            var form = new MultipartFormDataContent
            {
                { new ByteArrayContent(asset), "file", $"gato-{i}.jpg" },
                { new StringContent("2"), "categoryId" },
            };
            (await SendAsync(HttpMethod.Post, "v0/Images", token, form)).StatusCode.Should().Be(HttpStatusCode.OK);
        }

        return token;
    }

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string uri, string token, HttpContent content = null)
    {
        using var request = new HttpRequestMessage(method, uri) { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, token);
        return await _client.SendAsync(request);
    }

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}
