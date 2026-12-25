using FluentAssertions;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using System;
using System.Collections.Generic;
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
    private const string Password = "senha-1";

    private readonly HttpClient _client;
    private readonly List<UserResponse> _created = new();

    public UserNameAuthControllerTests(IntegrationTestFactory integrationTestFactory)
    {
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
    public async Task SignUp_RefusesATakenName_IgnoringCase()
    {
        await ReadUserAsync(await SignUpAsync("Célia Matos"));

        var response = await SignUpAsync("CÉLIA MATOS");

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("detail").GetString().Should().Contain("já está sendo utilizado");
    }

    private Task<HttpResponseMessage> SignUpAsync(string name) => _client.PostAsJsonAsync("v0/auth/signup", new SignUpRequest
    {
        UserName = name,
        Email = $"nome-{Guid.NewGuid():N}@saca.test",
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
        foreach (var user in _created)
        {
            using var request = new HttpRequestMessage(HttpMethod.Delete, "v0/auth/user");
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", user.Token);
            (await _client.SendAsync(request)).StatusCode.Should().Be(HttpStatusCode.OK);
        }
    }
}
