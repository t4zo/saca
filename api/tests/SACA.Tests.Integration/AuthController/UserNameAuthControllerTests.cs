using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using SACA.Data;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.AuthController;

/// <summary>O app pede o "Nome" no cadastro: precisa aceitar o nome de uma pessoa.</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class UserNameAuthControllerTests : IAsyncLifetime
{
    private const string Password = "caderno-azul-1";

    private readonly IntegrationTestFactory _factory;
    private readonly HttpClient _client;
    private readonly List<UserResponse> _created = new();

    public UserNameAuthControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _factory = integrationTestFactory;
        _client = integrationTestFactory.CreateClient();
    }

    [Theory]
    [InlineData("Celia Matos")]
    [InlineData("Célia Conceição Araújo")]
    [InlineData("João D'Ávila")]
    [InlineData("João D’Ávila")]
    [InlineData("Zoë Müller-Peña")]
    [InlineData("maria.silva_1+teste@saca")]
    public async Task SignUp_AcceptsAPersonsName(string name)
    {
        var response = await SignUpAsync(name);
        var user = await ReadUserAsync(response);

        user.Username.Should().Be(name);
        var signIn = await _client.PostAsJsonAsync("v0/auth/signin", new SignInRequest { Email = user.Email, Password = Password });
        signIn.StatusCode.Should().Be(HttpStatusCode.OK);
        (await signIn.Content.ReadFromJsonAsync<UserResponse>()).Username.Should().Be(name);
    }

    [Fact]
    public async Task SignUp_TrimsAndNormalizesTheName()
    {
        var user = await ReadUserAsync(await SignUpAsync("  " + "Célia Matos".Normalize(NormalizationForm.FormD) + " "));

        user.Username.Should().Be("Célia Matos");
    }

    [Theory]
    [InlineData("Celia\nMatos")]
    [InlineData("<b>Celia</b>")]
    [InlineData("https://exemplo.com")]
    public async Task SignUp_RefusesOtherCharacters_WithAMessageForTheApp(string name)
    {
        var response = await SignUpAsync(name);
        using var problem = JsonDocument.Parse(await response.Content.ReadAsStringAsync());

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        // O app mostra o "detail"
        problem.RootElement.GetProperty("detail").GetString().Should().Contain("Use letras, números, espaços");
    }

    [Fact]
    public async Task SignUp_RefusesATooLongName_WithAMessageForTheApp()
    {
        (await ReadUserAsync(await SignUpAsync(new string('a', 256)))).Username.Should().HaveLength(256);

        await ShouldBeRefusedAsync(await SignUpAsync(new string('a', 257)), "O nome pode ter no máximo 256 caracteres.");
    }

    [Fact]
    public async Task SignUp_AcceptsARepeatedName_KeepingTheAccountsApart()
    {
        var first = await ReadUserAsync(await SignUpAsync("Maria Silva"));
        var second = await ReadUserAsync(await SignUpAsync("Maria Silva"));

        second.Id.Should().NotBe(first.Id);

        await DeleteAsync(first);
        (await SignInAsync(first.Email)).StatusCode.Should().Be(HttpStatusCode.BadRequest);

        var signedIn = await (await SignInAsync(second.Email)).Content.ReadFromJsonAsync<UserResponse>();
        signedIn.Id.Should().Be(second.Id);
        signedIn.Username.Should().Be("Maria Silva");
    }

    [Fact]
    public async Task SignUp_RefusesATakenEmail_IgnoringCase()
    {
        var user = await ReadUserAsync(await SignUpAsync("Maria Silva"));

        var response = await SignUpAsync("Outra Pessoa", user.Email.ToUpperInvariant());

        await ShouldBeRefusedAsync(response, $"Email '{user.Email.ToUpperInvariant()}' já está sendo utilizado.");
    }

    // O UserName do Identity é o e-mail: a lista de caracteres dele não pode recusar um e-mail válido
    [Fact]
    public async Task SignUp_AcceptsAnEmailWithOtherSigns()
    {
        var email = $"a/b!{Guid.NewGuid():N}@saca.test";

        (await ReadUserAsync(await SignUpAsync("Maria Silva", email))).Email.Should().Be(email);
    }

    // Antes, o login procurava primeiro pelo nome: a dona do e-mail caía na conta de quem o usou como nome
    [Fact]
    public async Task SignIn_IgnoresAnAccountThatUsesTheEmailAsItsName()
    {
        var owner = await ReadUserAsync(await SignUpAsync("Maria Silva"));
        await ReadUserAsync(await SignUpAsync(owner.Email));

        var signedIn = await (await SignInAsync(owner.Email)).Content.ReadFromJsonAsync<UserResponse>();

        signedIn.Id.Should().Be(owner.Id);
    }

    // Antes, criavam contas com o mesmo e-mail, e o login passava a responder 500
    [Fact]
    public async Task SignUp_SimultaneousWithTheSameEmail_CreatesOneAccount()
    {
        var email = $"nome-{Guid.NewGuid():N}@saca.test";

        var responses = await Task.WhenAll(Enumerable.Range(1, 8).Select(i => SignUpAsync($"Pessoa {i}", email)));

        await ReadUserAsync(responses.Should().ContainSingle(r => r.IsSuccessStatusCode).Subject);
        foreach (var refused in responses.Where(r => !r.IsSuccessStatusCode))
        {
            await ShouldBeRefusedAsync(refused, $"Email '{email}' já está sendo utilizado.");
        }

        (await SignInAsync(email)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    // Como fica uma conta criada pela versão anterior da API durante o deploy desta
    [Fact]
    public async Task AccountWithoutName_ShowsTheOldUserName()
    {
        var user = await ReadUserAsync(await SignUpAsync("Maria Silva"));
        var oldName = $"maria-{Guid.NewGuid():N}";
        using (var scope = _factory.Services.CreateScope())
        {
            var context = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            await context.Users.Where(u => u.Id == user.Id).ExecuteUpdateAsync(set => set
                .SetProperty(u => u.Name, (string)null)
                .SetProperty(u => u.UserName, oldName)
                .SetProperty(u => u.NormalizedUserName, oldName.ToUpperInvariant()));
        }

        var signedIn = await (await SignInAsync(user.Email)).Content.ReadFromJsonAsync<UserResponse>();
        var superuser = await (await SignInAsync(TestUsers.EmailOf(1), TestUsers.Password)).Content.ReadFromJsonAsync<UserResponse>();
        using var request = new HttpRequestMessage(HttpMethod.Get, "v0/users");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", superuser.Token);
        var listed = await (await _client.SendAsync(request)).Content.ReadFromJsonAsync<List<UserResponse>>();

        signedIn.Username.Should().Be(oldName);
        listed.Should().ContainSingle(u => u.Id == user.Id).Which.Username.Should().Be(oldName);
    }

    private Task<HttpResponseMessage> SignInAsync(string email, string password = Password) =>
        _client.PostAsJsonAsync("v0/auth/signin", new SignInRequest { Email = email, Password = password });

    // O app mostra o "detail"
    private static async Task ShouldBeRefusedAsync(HttpResponseMessage response, string detail)
    {
        var body = await response.Content.ReadAsStringAsync();
        response.StatusCode.Should().Be(HttpStatusCode.BadRequest, body);
        using var problem = JsonDocument.Parse(body);
        problem.RootElement.GetProperty("detail").GetString().Should().Be(detail);
    }

    private Task<HttpResponseMessage> SignUpAsync(string name, string email = null) => _client.PostAsJsonAsync("v0/auth/signup", new SignUpRequest
    {
        UserName = name,
        Email = email ?? $"nome-{Guid.NewGuid():N}@saca.test",
        Password = Password,
        ConfirmPassword = Password,
    });

    private async Task<UserResponse> ReadUserAsync(HttpResponseMessage response)
    {
        response.StatusCode.Should().Be(HttpStatusCode.OK, await response.Content.ReadAsStringAsync());
        var user = await response.Content.ReadFromJsonAsync<UserResponse>();
        _created.Add(user);
        return user;
    }

    public Task InitializeAsync() => Task.CompletedTask;

    // Os usuários ficam fora do reset do banco: cada um remove a própria conta
    public async Task DisposeAsync()
    {
        foreach (var user in _created.ToList())
        {
            await DeleteAsync(user);
        }
    }

    private async Task DeleteAsync(UserResponse user)
    {
        using var request = new HttpRequestMessage(HttpMethod.Delete, "v0/auth/user");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", user.Token);
        (await _client.SendAsync(request)).StatusCode.Should().Be(HttpStatusCode.OK);
        _created.Remove(user);
    }
}
