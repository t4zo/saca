using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using SACA.Entities.Responses;
using SACA.Options;
using SACA.Tests.Integration.AuthController;
using SACA.Tests.Integration.UsersController;
using System;
using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.CategoriesController;

[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class GetCategoriesControllerTests : IAsyncLifetime
{
    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public GetCategoriesControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Fact]
    public async Task Should_ReturnCategories_WhenUserIsNotAuthenticated()
    {
        // Arrange
        _client.DefaultRequestHeaders.Authorization = default;
        
        // Act
        var response = await _client.GetAsync("v0/Categories");
        
        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);
    }
    
    [Fact]
    public async Task Should_ReturnUnauthorized_WhenTokenIsInvalid()
    {
        // Arrange
        var request = new HttpRequestMessage(HttpMethod.Get, "v0/Categories")
        {
            Headers = { Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, "token-invalido") },
        };

        // Act
        var response = await _client.SendAsync(request);

        // Assert: não cai no modo visitante, para o cliente renovar a sessão
        response.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
        response.Headers.WwwAuthenticate.ToString().Should().Contain("invalid_token");
    }

    [Fact]
    public async Task Should_ReturnUnauthorized_WhenTokenIsExpired()
    {
        // Arrange: token correto (mesma chave, emissor e público), mas vencido
        var tokenOptions = _integrationTestFactory.Services.GetRequiredService<IOptions<AppOptions>>().Value.Token;
        var expiredAt = DateTime.UtcNow.AddHours(-1);
        var tokenHandler = new JwtSecurityTokenHandler();
        var expiredToken = tokenHandler.WriteToken(tokenHandler.CreateToken(new SecurityTokenDescriptor
        {
            Subject = new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, "1")]),
            Issuer = tokenOptions.Issuer,
            Audience = tokenOptions.Audience,
            IssuedAt = expiredAt.AddHours(-1),
            NotBefore = expiredAt.AddHours(-1),
            Expires = expiredAt,
            SigningCredentials = tokenOptions.SigningCredentials,
        }));

        var request = new HttpRequestMessage(HttpMethod.Get, "v0/Categories")
        {
            Headers = { Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, expiredToken) },
        };

        // Act
        var response = await _client.SendAsync(request);

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
    }

    [Theory]
    [InlineData(1)]
    public async Task Should_ReturnCategories_WhenUserIsAuthenticated(int userId)
    {
        // Arrange
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);
        
        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(userId);
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);

        var response = await _client.GetAsync("v0/Categories");

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);
    }
    
    [Theory]
    [InlineData(1)]
    public async Task Should_ReturnCategory_WhenCategoryExist(int id)
    {
        // Arrange
        var createUserAuthControllerTests = new SignUpAuthControllerTests(_integrationTestFactory);
        var deleteUserAuthControllerTests = new DeleteUserAuthControllerTests(_integrationTestFactory);

        // Act
        var user = await createUserAuthControllerTests.Should_SignUpUser_WhenUserDoesNotExist();
        var requestMessage = new HttpRequestMessage
        {
            Method = HttpMethod.Get,
            RequestUri = new Uri($"v0/Categories/{id}", UriKind.Relative),
            Headers =
            {
                Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token),
            },
        };

        var response = await _client.SendAsync(requestMessage);
        var categoryResponse = await response.Content.ReadFromJsonAsync<CategoryResponse>();
        
        await deleteUserAuthControllerTests.Should_DeleteUser_WhenUserExist(user);

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        categoryResponse.Id.Should().Be(id);
    }
    
    public Task InitializeAsync() => Task.CompletedTask;
    
    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}
