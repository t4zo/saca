using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using SACA.Entities;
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
using System.Text;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.Security;

/// <summary>Um teste por falha de segurança corrigida na Fase 0.</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class SecurityRegressionTests : IAsyncLifetime
{
    private const int SuperuserId = 1;
    private const int UserId = 2;
    private const int SuperuserImageId = 19;

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public SecurityRegressionTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Fact]
    public async Task SignUp_ShouldIgnoreRequestedRoles_AndGrantOnlyUser()
    {
        var email = $"{Guid.NewGuid():N}@saca.test";

        // O campo roles não existe mais no contrato: enviado em JSON cru, deve ser ignorado
        var json = "{\"userName\":\"" + email + "\",\"email\":\"" + email
            + "\",\"password\":\"caderno-azul-1\",\"confirmPassword\":\"caderno-azul-1\",\"roles\":[\"Superuser\"]}";
        var response = await _client.PostAsync("v0/Auth/signup", new StringContent(json, Encoding.UTF8, "application/json"));
        var user = await response.Content.ReadFromJsonAsync<UserResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        user.Roles.Should().BeEquivalentTo("User");

        var usersResponse = await SendAsync(HttpMethod.Get, "v0/Users", user.Token);
        usersResponse.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task UpdateImage_ShouldReturnNotFound_WhenImageBelongsToAnotherUser()
    {
        var user = await SignInAsync(UserId);

        using var formData = new MultipartFormDataContent { { ImageContent(), "file", "gato.jpg" } };
        var response = await SendAsync(HttpMethod.Put, $"v0/Images/{SuperuserImageId}", user.Token, formData);

        response.StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task GetCategories_WhenAnonymous_ShouldNotExposeUserImages()
    {
        // Imagem particular do usuário numa categoria comum (a 1 nunca é listada)
        var user = await SignInAsync(UserId);
        using var formData = new MultipartFormDataContent
        {
            { ImageContent(), "file", "gato.jpg" },
            { new StringContent("2"), "categoryId" },
        };
        var created = await SendAsync(HttpMethod.Post, "v0/Images", user.Token, formData);
        created.StatusCode.Should().Be(HttpStatusCode.OK);

        var categories = await _client.GetFromJsonAsync<List<Category>>("v0/Categories");

        categories.Should().NotBeEmpty();
        categories.SelectMany(c => c.Images).Should().OnlyContain(i => i.UserId == null);
    }

    [Fact]
    public async Task GetUser_WhenAnonymous_ShouldReturnUnauthorized()
    {
        var response = await _client.GetAsync($"v0/Users/{SuperuserId}");

        response.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task GetUser_WhenAnotherUser_ShouldReturnForbidden()
    {
        var user = await SignInAsync(UserId);

        var response = await SendAsync(HttpMethod.Get, $"v0/Users/{SuperuserId}", user.Token);

        response.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task SignIn_ShouldLockAccount_AfterRepeatedWrongPasswords()
    {
        var signUp = new SignUpAuthControllerTests(_integrationTestFactory);
        var user = await signUp.Should_SignUpUser_WhenUserDoesNotExist();

        for (var i = 0; i < 10; i++)
        {
            await _client.PostAsJsonAsync("v0/Auth/signin", new SignInRequest { Email = user.Email, Password = "senhaerrada1" });
        }

        // Mesmo com a senha certa, a conta fica bloqueada por um tempo
        var response = await _client.PostAsJsonAsync("v0/Auth/signin", new SignInRequest { Email = user.Email, Password = "caderno-azul-1" });

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await response.Content.ReadAsStringAsync()).Should().Contain("bloqueada");
    }

    [Fact]
    public async Task CreateImage_ShouldRejectFilesThatAreNotImages()
    {
        var user = await SignInAsync(UserId);
        using var formData = new MultipartFormDataContent
        {
            { new ByteArrayContent(Encoding.UTF8.GetBytes("<html><script>alert(1)</script></html>")), "file", "gato.jpg" },
            { new StringContent("2"), "categoryId" },
        };

        var response = await SendAsync(HttpMethod.Post, "v0/Images", user.Token, formData);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task CreateImage_ShouldReturnBadRequest_WhenCategoryDoesNotExist()
    {
        var user = await SignInAsync(UserId);
        using var formData = new MultipartFormDataContent
        {
            { ImageContent(), "file", "gato.jpg" },
            { new StringContent("99999"), "categoryId" },
        };

        var response = await SendAsync(HttpMethod.Post, "v0/Images", user.Token, formData);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    private Task<UserResponse> SignInAsync(int id) =>
        new SignInAuthControllerTests(_integrationTestFactory).Should_SignInUser_WhenUserExist(id);

    private static ByteArrayContent ImageContent() =>
        new(File.ReadAllBytes(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", "gato.jpg")));

    // Cabeçalho por requisição: o HttpClient é compartilhado entre os testes
    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string uri, string token, HttpContent content = null)
    {
        using var request = new HttpRequestMessage(method, uri) { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, token);
        return await _client.SendAsync(request);
    }

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}
