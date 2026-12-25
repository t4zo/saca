using FluentAssertions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using SACA.Data;
using SACA.Entities.Identity;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Interfaces;
using SACA.Services;
using System;
using System.Buffers.Binary;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Channels;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.AuthController;

/// <summary>Troca de senha (logado) e recuperação por código enviado por e-mail.</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class PasswordAuthControllerTests : IAsyncLifetime
{
    private const string OldPassword = "caderno-azul-1";
    private const string NewPassword = "caderno-verde-2";

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly WebApplicationFactory<Program> _factory;
    private readonly HttpClient _client;
    private readonly FakeEmailSender _emails = new();
    private readonly List<int> _createdUsers = new();

    public PasswordAuthControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _factory = WithEmail(integrationTestFactory);
        _client = _factory.CreateClient();
    }

    [Fact]
    public async Task ChangePassword_EndsEverySession_AndReturnsANewOne()
    {
        var user = await SignUpAsync();
        var thisDevice = await SignInAsync(user.Email, OldPassword, remember: true);
        var otherDevice = await SignInAsync(user.Email, OldPassword);

        var response = await ChangeAsync(thisDevice.Token, OldPassword, NewPassword, thisDevice.RefreshToken);
        var renewed = await response.Content.ReadFromJsonAsync<UserResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        renewed.Id.Should().Be(user.Id);
        // Mantém o "lembrar de mim" da sessão que trocou a senha
        renewed.RefreshTokenExpiresAt.Should().BeCloseTo(DateTimeOffset.UtcNow.AddDays(30), TimeSpan.FromMinutes(1));
        (await GetUserAsync(renewed)).Should().Be(HttpStatusCode.OK);
        (await RefreshAsync(renewed)).Should().Be(HttpStatusCode.OK);

        foreach (var old in new[] { thisDevice, otherDevice })
        {
            (await GetUserAsync(old)).Should().Be(HttpStatusCode.Unauthorized);
            (await RefreshAsync(old)).Should().Be(HttpStatusCode.Unauthorized);
        }

        (await TrySignInAsync(user.Email, OldPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await TrySignInAsync(user.Email, NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Theory]
    [InlineData("errada-9", NewPassword, "Senha atual incorreta")]
    [InlineData(OldPassword, "curta-7", "ao menos 8 caracteres")]
    [InlineData(OldPassword, "Flameng0@2026", "de adivinhar")]
    [InlineData(OldPassword, "11987654321", "só números")]
    [InlineData(OldPassword, OldPassword, "diferente da atual")]
    public async Task ChangePassword_WhenRefused_KeepsTheSession(string current, string next, string message)
    {
        var user = await SignUpAsync();

        var response = await ChangeAsync(user.Token, current, next);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await response.Content.ReadAsStringAsync()).Should().Contain(message);
        (await GetUserAsync(user)).Should().Be(HttpStatusCode.OK);
        (await RefreshAsync(user)).Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task ChangePassword_AcceptsAPhraseWithoutNumbers()
    {
        var user = await SignUpAsync();

        (await ChangeAsync(user.Token, OldPassword, "meu gato dorme cedo")).StatusCode.Should().Be(HttpStatusCode.OK);
        (await TrySignInAsync(user.Email, "meu gato dorme cedo")).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    // Senha criada antes das regras de hoje: entra, e o hash fraco é regravado
    [Fact]
    public async Task SignIn_WithAnOldPassword_Works_AndStrengthensTheHash()
    {
        const string oldRulesPassword = "abc123";
        var user = await SignUpAsync();
        using var scope = _factory.Services.CreateScope();
        var users = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>().Users.Where(u => u.Id == user.Id);
        await SetOldHashAsync(users, oldRulesPassword);

        var signedIn = await SignInAsync(user.Email, oldRulesPassword);

        IterationsOf(await users.Select(u => u.PasswordHash).SingleAsync()).Should().Be(220_000);
        (await GetUserAsync(signedIn)).Should().Be(HttpStatusCode.OK);
        // O outro aparelho só renova o token de acesso: a sessão dele continua
        (await RefreshAsync(user)).Should().Be(HttpStatusCode.OK);

        (await SignInAsync(user.Email, oldRulesPassword)).Id.Should().Be(user.Id);
        (await GetUserAsync(signedIn)).Should().Be(HttpStatusCode.OK, "o hash só é regravado uma vez");
    }

    // Antes, quem perdia a disputa para regravar o hash recebia 500
    [Fact]
    public async Task SignIn_Simultaneous_WithAnOldHash_WorksForEveryone()
    {
        var user = await SignUpAsync();
        using var scope = _factory.Services.CreateScope();
        await SetOldHashAsync(scope.ServiceProvider.GetRequiredService<ApplicationDbContext>().Users.Where(u => u.Id == user.Id), OldPassword);

        var responses = await Task.WhenAll(Enumerable.Range(0, 4).Select(_ => TrySignInAsync(user.Email, OldPassword)));

        responses.Select(r => r.StatusCode).Should().OnlyContain(status => status == HttpStatusCode.OK);
        foreach (var response in responses)
        {
            (await GetUserAsync(await response.Content.ReadFromJsonAsync<UserResponse>())).Should().Be(HttpStatusCode.OK);
        }
    }

    // Duas trocas ao mesmo tempo: nenhuma responde 500, e a senha antiga deixa de valer
    [Fact]
    public async Task ChangePassword_Simultaneous_WithAnOldHash_ChangesOnce()
    {
        var user = await SignUpAsync();
        using var scope = _factory.Services.CreateScope();
        await SetOldHashAsync(scope.ServiceProvider.GetRequiredService<ApplicationDbContext>().Users.Where(u => u.Id == user.Id), OldPassword);

        var responses = await Task.WhenAll(ChangeAsync(user.Token, OldPassword, NewPassword), ChangeAsync(user.Token, OldPassword, "caderno-roxo-3"));

        responses.Should().NotContain(r => (int)r.StatusCode >= 500);
        responses.Should().Contain(r => r.StatusCode == HttpStatusCode.OK);
        (await TrySignInAsync(user.Email, OldPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    // Como as contas criadas antes de o número de repetições aumentar
    private static async Task SetOldHashAsync(IQueryable<ApplicationUser> users, string password)
    {
        var hasher = new PasswordHasher<ApplicationUser>(Microsoft.Extensions.Options.Options.Create(new PasswordHasherOptions { IterationCount = 100_000 }));
        var hash = hasher.HashPassword(new ApplicationUser(), password);
        await users.ExecuteUpdateAsync(set => set.SetProperty(u => u.PasswordHash, hash));
    }

    // Formato do Identity V3: marcador (1 byte), algoritmo (4) e número de repetições (4)
    private static uint IterationsOf(string hash) => BinaryPrimitives.ReadUInt32BigEndian(Convert.FromBase64String(hash).AsSpan(5));

    [Fact]
    public async Task ChangePassword_RequiresSignIn()
    {
        (await ChangeAsync(token: null, OldPassword, NewPassword)).StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task ForgotPassword_SendsACode_ThatCreatesANewPassword_Once()
    {
        var user = await SignUpAsync();

        (await ForgotAsync(user.Email)).StatusCode.Should().Be(HttpStatusCode.Accepted);
        var email = await _emails.NextAsync();
        var code = CodeIn(email);
        email.To.Should().Be(user.Email);
        email.Html.Should().Contain(code);

        // Como alguém digitaria: minúsculas e sem o hífen
        var response = await ResetAsync(user.Email, code.Replace("-", " ").ToLowerInvariant(), NewPassword);
        var session = await response.Content.ReadFromJsonAsync<UserResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        (await GetUserAsync(session)).Should().Be(HttpStatusCode.OK);
        (await GetUserAsync(user)).Should().Be(HttpStatusCode.Unauthorized);
        (await RefreshAsync(user)).Should().Be(HttpStatusCode.Unauthorized);
        (await TrySignInAsync(user.Email, NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);

        (await ResetAsync(user.Email, code, "outra-senha-3")).StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    // A resposta não pode revelar quem tem cadastro
    [Fact]
    public async Task ForgotPassword_ForUnknownEmail_AnswersTheSame_WithoutSending()
    {
        var user = await SignUpAsync();

        var unknown = await ForgotAsync("ninguem@saca.test");
        var known = await ForgotAsync(user.Email);

        unknown.StatusCode.Should().Be(known.StatusCode);
        (await unknown.Content.ReadAsStringAsync()).Should().Be(await known.Content.ReadAsStringAsync());
        // O primeiro e único e-mail é o da conta que existe
        (await _emails.NextAsync()).To.Should().Be(user.Email);
        _emails.Pending.Should().Be(0);
    }

    [Fact]
    public async Task ForgotPassword_TwiceInARow_SendsOnlyOneEmail_AndTheCodeStillWorks()
    {
        var user = await SignUpAsync();

        await ForgotAsync(user.Email);
        var code = CodeIn(await _emails.NextAsync());
        (await ForgotAsync(user.Email)).StatusCode.Should().Be(HttpStatusCode.Accepted);

        (await ResetAsync(user.Email, code, NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);
        _emails.Pending.Should().Be(0);
    }

    [Fact]
    public async Task ResetPassword_StopsAcceptingTheCode_AfterFiveMistakes()
    {
        var user = await SignUpAsync();
        await ForgotAsync(user.Email);
        var code = CodeIn(await _emails.NextAsync());

        for (var i = 0; i < 5; i++)
        {
            (await ResetAsync(user.Email, "ZZZZ-ZZZZ", NewPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
        }

        var response = await ResetAsync(user.Email, code, NewPassword);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await response.Content.ReadAsStringAsync()).Should().Contain("Peça um novo código");
        (await TrySignInAsync(user.Email, OldPassword)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task ResetPassword_WithExpiredCode_IsRefused()
    {
        var user = await SignUpAsync();
        await ForgotAsync(user.Email);
        var code = CodeIn(await _emails.NextAsync());

        await AgeCodeAsync(user.Id, PasswordResetCodeProvider.Lifetime);

        (await ResetAsync(user.Email, code, NewPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task ResetPassword_WithWeakPassword_DoesNotSpendTheCode()
    {
        var user = await SignUpAsync();
        await ForgotAsync(user.Email);
        var code = CodeIn(await _emails.NextAsync());

        (await ResetAsync(user.Email, code, "flamengo10")).StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await ResetAsync(user.Email, code, NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task ResetPassword_UnlocksTheAccount()
    {
        var user = await SignUpAsync();
        for (var i = 0; i < 10; i++)
        {
            await TrySignInAsync(user.Email, "errada-9");
        }
        (await (await TrySignInAsync(user.Email, OldPassword)).Content.ReadAsStringAsync()).Should().Contain("bloqueada");

        await ForgotAsync(user.Email);
        (await ResetAsync(user.Email, CodeIn(await _emails.NextAsync()), NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);

        (await TrySignInAsync(user.Email, NewPassword)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    // Um código não serve para a conta de outra pessoa
    [Fact]
    public async Task ResetPassword_WithSomeoneElsesCode_IsRefused()
    {
        var user = await SignUpAsync();
        var other = await SignUpAsync();
        await ForgotAsync(user.Email);
        var code = CodeIn(await _emails.NextAsync());
        await ForgotAsync(other.Email);
        await _emails.NextAsync();

        (await ResetAsync(other.Email, code, NewPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await ResetAsync("ninguem@saca.test", code, NewPassword)).StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task ForgotPassword_WithoutEmailConfigured_Returns503()
    {
        var response = await _integrationTestFactory.HttpClient.PostAsJsonAsync("v0/auth/password/forgot",
            new ForgotPasswordRequest { Email = "ninguem@saca.test" });

        response.StatusCode.Should().Be(HttpStatusCode.ServiceUnavailable);
        (await response.Content.ReadAsStringAsync()).Should().Contain("ainda não está disponível");
    }

    [Fact]
    public async Task ForgotPassword_IsRateLimitedPerIp()
    {
        await using var limited = _factory.WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(new Dictionary<string, string> { ["RateLimiting:PasswordReset:PermitLimit"] = "2" })));
        var client = limited.CreateClient();
        var request = new ForgotPasswordRequest { Email = "ninguem@saca.test" };

        (await client.PostAsJsonAsync("v0/auth/password/forgot", request)).StatusCode.Should().Be(HttpStatusCode.Accepted);
        (await client.PostAsJsonAsync("v0/auth/password/forgot", request)).StatusCode.Should().Be(HttpStatusCode.Accepted);
        (await client.PostAsJsonAsync("v0/auth/password/forgot", request)).StatusCode.Should().Be(HttpStatusCode.TooManyRequests);
    }

    private WebApplicationFactory<Program> WithEmail(IntegrationTestFactory factory) => factory.WithWebHostBuilder(builder => builder
        .UseSetting("EmailOptions:ResendApiKey", "re_teste")
        .UseSetting("EmailOptions:From", "SACA <nao-responda@saca.test>")
        .ConfigureTestServices(services => services.AddSingleton<IEmailSender>(_emails)));

    private async Task<UserResponse> SignUpAsync()
    {
        var email = $"senha-{Guid.NewGuid():N}@saca.test";
        var response = await _client.PostAsJsonAsync("v0/auth/signup",
            new SignUpRequest { UserName = email, Email = email, Password = OldPassword, ConfirmPassword = OldPassword });
        response.StatusCode.Should().Be(HttpStatusCode.OK);

        var user = await response.Content.ReadFromJsonAsync<UserResponse>();
        _createdUsers.Add(user.Id);
        return user;
    }

    private Task<HttpResponseMessage> TrySignInAsync(string email, string password, bool remember = false) =>
        _client.PostAsJsonAsync("v0/auth/signin", new SignInRequest { Email = email, Password = password, Remember = remember });

    private async Task<UserResponse> SignInAsync(string email, string password, bool remember = false)
    {
        var response = await TrySignInAsync(email, password, remember);
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        return await response.Content.ReadFromJsonAsync<UserResponse>();
    }

    private Task<HttpResponseMessage> ForgotAsync(string email) =>
        _client.PostAsJsonAsync("v0/auth/password/forgot", new ForgotPasswordRequest { Email = email });

    private Task<HttpResponseMessage> ResetAsync(string email, string code, string newPassword) =>
        _client.PostAsJsonAsync("v0/auth/password/reset", new ResetPasswordRequest { Email = email, Code = code, NewPassword = newPassword });

    private Task<HttpResponseMessage> ChangeAsync(string token, string current, string next, string refreshToken = null)
    {
        var request = new HttpRequestMessage(HttpMethod.Put, "v0/auth/password")
        {
            Content = JsonContent.Create(new ChangePasswordRequest { CurrentPassword = current, NewPassword = next, RefreshToken = refreshToken }),
        };
        if (token is not null)
        {
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        }

        return _client.SendAsync(request);
    }

    private async Task<HttpStatusCode> GetUserAsync(UserResponse session)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, $"v0/users/{session.Id}");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", session.Token);
        return (await _client.SendAsync(request)).StatusCode;
    }

    private async Task<HttpStatusCode> RefreshAsync(UserResponse session) =>
        (await _client.PostAsJsonAsync("v0/auth/refresh", new RefreshTokenRequest { RefreshToken = session.RefreshToken })).StatusCode;

    private static string CodeIn(EmailMessage email) => Regex.Match(email.Text, "[2-9A-Z]{4}-[2-9A-Z]{4}").Value;

    private async Task AgeCodeAsync(int userId, TimeSpan age)
    {
        using var scope = _factory.Services.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
        var stored = await context.UserTokens.SingleAsync(token => token.UserId == userId);
        stored.Value = Regex.Replace(stored.Value!, "\"CreatedAt\":\"[^\"]+\"", $"\"CreatedAt\":\"{DateTimeOffset.UtcNow - age:O}\"");
        await context.SaveChangesAsync();
    }

    public Task InitializeAsync() => Task.CompletedTask;

    // Os usuários ficam fora do reset do banco: saem aqui, para não afetar outros testes
    public async Task DisposeAsync()
    {
        using (var scope = _factory.Services.CreateScope())
        {
            var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            foreach (var id in _createdUsers)
            {
                await userManager.DeleteAsync(await userManager.FindByIdAsync(id.ToString()));
            }
        }

        await _factory.DisposeAsync();
        await _integrationTestFactory.ResetDatabaseAsync();
    }

    private sealed class FakeEmailSender : IEmailSender
    {
        private readonly Channel<EmailMessage> _sent = Channel.CreateUnbounded<EmailMessage>();

        public int Pending => _sent.Reader.Count;

        public Task SendAsync(EmailMessage message, CancellationToken cancellationToken) =>
            _sent.Writer.WriteAsync(message, cancellationToken).AsTask();

        public async Task<EmailMessage> NextAsync() => await _sent.Reader.ReadAsync().AsTask().WaitAsync(TimeSpan.FromSeconds(10));
    }
}
