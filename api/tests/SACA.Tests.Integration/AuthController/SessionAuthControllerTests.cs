using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using SACA.Entities.Identity;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Interfaces;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.AuthController;

/// <summary>
/// Sessão com access token curto + refresh token rotativo, e revogação dos
/// tokens quando o usuário deixa de existir ou o security stamp muda.
/// </summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class SessionAuthControllerTests : IAsyncLifetime
{
    private const int UserId = 2;

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public SessionAuthControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Theory]
    [InlineData(false, 12)]
    [InlineData(true, 30 * 24)]
    public async Task SignIn_ReturnsAccessAndRefreshTokens(bool remember, int refreshHours)
    {
        var session = await SignInAsync(_client, remember);

        session.Token.Should().NotBeNullOrEmpty();
        session.TokenExpiresAt.Should().BeAfter(DateTimeOffset.UtcNow);
        session.RefreshToken.Should().NotBeNullOrEmpty();
        session.RefreshTokenExpiresAt.Should().BeCloseTo(DateTimeOffset.UtcNow.AddHours(refreshHours), TimeSpan.FromMinutes(1));
    }

    // Quem acabou de criar a conta não vê o "lembrar de mim": com a sessão curta, o
    // app abria deslogado no dia seguinte, sem as fotos pessoais
    [Fact]
    public async Task SignUp_StartsLongSession()
    {
        var response = await _client.PostAsJsonAsync("v0/auth/signup", new SignUpRequest
        {
            UserName = "Conta Nova",
            Email = $"{Guid.NewGuid():N}@saca.test",
            Password = "sessao-longa-73",
            ConfirmPassword = "sessao-longa-73",
        });
        var session = await response.Content.ReadFromJsonAsync<UserResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        session.RefreshTokenExpiresAt.Should().BeCloseTo(DateTimeOffset.UtcNow.AddDays(30), TimeSpan.FromMinutes(1));
    }

    [Fact]
    public async Task Refresh_RotatesTokens_AndNewAccessTokenWorks()
    {
        var session = await SignInAsync(_client, remember: true);

        var response = await RefreshAsync(_client, session.RefreshToken);
        var refreshed = await response.Content.ReadFromJsonAsync<UserResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        refreshed.Id.Should().Be(UserId);
        refreshed.Roles.Should().Equal("User");
        refreshed.RefreshToken.Should().NotBe(session.RefreshToken);
        // A sessão mantém o "lembrar de mim" do login
        refreshed.RefreshTokenExpiresAt.Should().BeCloseTo(DateTimeOffset.UtcNow.AddDays(30), TimeSpan.FromMinutes(1));
        (await GetOwnUserAsync(refreshed.Token)).Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Refresh_WithTokenJustRotated_IsRefused_ButSessionSurvives()
    {
        // Duas abas renovando ao mesmo tempo: a segunda é recusada sem derrubar a primeira
        var session = await SignInAsync(_client);
        var rotated = await (await RefreshAsync(_client, session.RefreshToken)).Content.ReadFromJsonAsync<UserResponse>();

        (await RefreshAsync(_client, session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
        (await RefreshAsync(_client, rotated.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Refresh_WithReusedToken_RevokesWholeSession()
    {
        await using var factory = WithSettings(("AppOptions:Token:RefreshReuseGraceSeconds", "0"));
        var client = factory.CreateClient();

        var session = await SignInAsync(client);
        var rotated = await (await RefreshAsync(client, session.RefreshToken)).Content.ReadFromJsonAsync<UserResponse>();

        // O token antigo reaparece depois da tolerância: tratado como vazado
        var reuse = await RefreshAsync(client, session.RefreshToken);
        reuse.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
        (await reuse.Content.ReadAsStringAsync()).Should().Contain("Sessão inválida ou expirada");

        // E o token legítimo, da mesma sessão, cai junto
        (await RefreshAsync(client, rotated.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);

        // Outras sessões do mesmo usuário não são afetadas
        var otherSession = await SignInAsync(client);
        (await RefreshAsync(client, otherSession.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Refresh_WithExpiredToken_ReturnsUnauthorized()
    {
        await using var factory = WithSettings(("AppOptions:Token:SessionRefreshExpirationHours", "0"));
        var client = factory.CreateClient();

        var session = await SignInAsync(client);

        (await RefreshAsync(client, session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task Refresh_WhenIssuingTheNewSessionFails_KeepsTheOldTokenValid()
    {
        var session = await SignInAsync(_client);

        // Validade 0: o access token não pode ser criado e a renovação falha no meio
        await using var failing = WithSettings(("AppOptions:Token:Expiration", "0"));
        (await RefreshAsync(failing.CreateClient(), session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.InternalServerError);

        // A revogação do token antigo foi desfeita: o cliente tenta de novo e a sessão segue
        (await RefreshAsync(_client, session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Theory]
    [InlineData("nao-existe", HttpStatusCode.Unauthorized)]
    [InlineData("", HttpStatusCode.BadRequest)]
    public async Task Refresh_WithInvalidToken_IsRefused(string refreshToken, HttpStatusCode expected)
    {
        (await RefreshAsync(_client, refreshToken)).StatusCode.Should().Be(expected);
    }

    [Fact]
    public async Task SignOut_RevokesRefreshToken()
    {
        var session = await SignInAsync(_client);

        var response = await _client.PostAsJsonAsync("v0/auth/signout", new RefreshTokenRequest { RefreshToken = session.RefreshToken });

        response.StatusCode.Should().Be(HttpStatusCode.NoContent);
        (await RefreshAsync(_client, session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task SignOut_WithUnknownToken_ReturnsNoContent()
    {
        var response = await _client.PostAsJsonAsync("v0/auth/signout", new RefreshTokenRequest { RefreshToken = "nao-existe" });

        response.StatusCode.Should().Be(HttpStatusCode.NoContent);
    }

    [Fact]
    public async Task RemovedUser_TokensStopWorkingImmediately()
    {
        var email = $"removido-{Guid.NewGuid():N}@saca.test";
        var signUp = await _client.PostAsJsonAsync("v0/auth/signup", new SignUpRequest
        {
            UserName = email,
            Email = email,
            Password = "caderno-azul-1",
            ConfirmPassword = "caderno-azul-1",
        });
        signUp.StatusCode.Should().Be(HttpStatusCode.OK);
        var session = await signUp.Content.ReadFromJsonAsync<UserResponse>();

        using var remove = new HttpRequestMessage(HttpMethod.Delete, "v0/auth/user");
        remove.Headers.Authorization = Bearer(session.Token);
        (await _client.SendAsync(remove)).StatusCode.Should().Be(HttpStatusCode.OK);

        // O JWT continua bem assinado e dentro da validade, mas o usuário não existe mais
        (await GetOwnUserAsync(session.Token, session.Id)).Should().Be(HttpStatusCode.Unauthorized);
        (await RefreshAsync(_client, session.RefreshToken)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task AccessToken_WithStaleSecurityStamp_ReturnsUnauthorized()
    {
        // Mesmo efeito de uma troca de senha: o stamp do token deixa de ser o atual
        var token = await CreateAccessTokenAsync(securityStamp: "stamp-antigo");

        (await GetOwnUserAsync(token)).Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task AccessToken_WithoutSecurityStamp_StillWorks()
    {
        // Tokens emitidos antes desta versão não têm o stamp e seguem válidos até expirar
        var token = await CreateAccessTokenAsync(securityStamp: null);

        (await GetOwnUserAsync(token)).Should().Be(HttpStatusCode.OK);
    }

    private WebApplicationFactory<Program> WithSettings(params (string Key, string Value)[] settings)
    {
        return _integrationTestFactory.WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(settings.Select(setting =>
                new KeyValuePair<string, string>(setting.Key, setting.Value)))));
    }

    private async Task<string> CreateAccessTokenAsync(string securityStamp)
    {
        using var scope = _integrationTestFactory.Services.CreateScope();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var tokenService = scope.ServiceProvider.GetRequiredService<ITokenService>();

        var user = await userManager.FindByIdAsync(UserId.ToString());
        return tokenService.CreateAccessToken(user, await userManager.GetRolesAsync(user), securityStamp).Value;
    }

    private static async Task<UserResponse> SignInAsync(HttpClient client, bool remember = false)
    {
        var response = await client.PostAsJsonAsync("v0/auth/signin", new SignInRequest
        {
            Email = TestUsers.EmailOf(UserId),
            Password = TestUsers.Password,
            Remember = remember,
        });

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        return await response.Content.ReadFromJsonAsync<UserResponse>();
    }

    private static Task<HttpResponseMessage> RefreshAsync(HttpClient client, string refreshToken)
    {
        return client.PostAsJsonAsync("v0/auth/refresh", new RefreshTokenRequest { RefreshToken = refreshToken });
    }

    private async Task<HttpStatusCode> GetOwnUserAsync(string token, int id = UserId)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, $"v0/users/{id}");
        request.Headers.Authorization = Bearer(token);
        return (await _client.SendAsync(request)).StatusCode;
    }

    private static AuthenticationHeaderValue Bearer(string token) => new(JwtBearerDefaults.AuthenticationScheme, token);

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}
