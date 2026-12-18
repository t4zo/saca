using Bogus;
using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using SACA.Constants;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Tests.Integration.AuthController;
using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.ImagesController;

[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class UpdateImageControllerTests : IAsyncLifetime
{
    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public UpdateImageControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Theory]
    [InlineData(1, 19)]
    public async Task Should_UpdateUserImage_WhenUserExists(int userId, int imageId)
    {
        // Arrange
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);
        var getImagesControllerTests = new GetImagesControllerTests(_integrationTestFactory);
        
        
        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(userId);
        var image = await getImagesControllerTests.ReturnUserImageAsync(userId, imageId);

        var filePath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", "gato.jpg");
        using var stream = new MemoryStream();
        var bytes = await File.ReadAllBytesAsync(filePath);
        stream.Write(bytes);
        using var content1 = new ByteArrayContent(bytes);
        
        using var formData = new MultipartFormDataContent
        {
            {content1, "file", image.Name},
        };
        
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);
        _client.DefaultRequestHeaders.TryAddWithoutValidation("categoryId", "1");
        
        var response = await _client.PutAsync($"v0/Images/{imageId}", formData);
        var updatedImageResponse = await response.Content.ReadFromJsonAsync<ImageResponse>();

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        updatedImageResponse.Id.Should().Be(imageId);
    }

    [Theory]
    [InlineData(1, 19)]
    public async Task Should_RenameUserImage_WithoutReuploadingTheFile(int userId, int imageId)
    {
        var image = await SignInAndGetImageAsync(userId, imageId);

        using var formData = new MultipartFormDataContent
        {
            { new StringContent("Gato renomeado"), "name" },
        };

        var response = await _client.PutAsync($"v0/Images/{imageId}", formData);
        var renamed = await response.Content.ReadFromJsonAsync<ImageResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        renamed.Id.Should().Be(imageId);
        renamed.Name.Should().Be("Gato renomeado");
        // O arquivo não foi reenviado: a mesma chave no S3
        renamed.Url.Should().Be(image.Url);

        var stored = await new GetImagesControllerTests(_integrationTestFactory).ReturnUserImageAsync(userId, imageId);
        stored.Name.Should().Be("Gato renomeado");
    }

    [Theory]
    [InlineData(1, 19)]
    public async Task Should_ReturnBadRequest_WhenUpdateHasNeitherFileNorName(int userId, int imageId)
    {
        var image = await SignInAndGetImageAsync(userId, imageId);

        using var formData = new MultipartFormDataContent
        {
            { new StringContent("  "), "name" },
        };

        var response = await _client.PutAsync($"v0/Images/{imageId}", formData);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        var stored = await new GetImagesControllerTests(_integrationTestFactory).ReturnUserImageAsync(userId, imageId);
        stored.Name.Should().Be(image.Name);
        stored.Url.Should().Be(image.Url);
    }

    [Theory]
    [InlineData(1, 19)]
    public async Task Should_UseNameField_WhenUpdatingWithFile(int userId, int imageId)
    {
        await SignInAndGetImageAsync(userId, imageId);

        var bytes = await File.ReadAllBytesAsync(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", "gato.jpg"));
        using var formData = new MultipartFormDataContent
        {
            { new ByteArrayContent(bytes), "file", "arquivo-qualquer.jpg" },
            { new StringContent("Maçã é ótima"), "name" },
        };

        var response = await _client.PutAsync($"v0/Images/{imageId}", formData);
        var updated = await response.Content.ReadFromJsonAsync<ImageResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        updated.Name.Should().Be("Maçã é ótima");
    }

    private async Task<ImageResponse> SignInAndGetImageAsync(int userId, int imageId)
    {
        var user = await new SignInAuthControllerTests(_integrationTestFactory).Should_SignInUser_WhenUserExist(userId);
        var image = await new GetImagesControllerTests(_integrationTestFactory).ReturnUserImageAsync(userId, imageId);
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);
        return image;
    }

    public Task InitializeAsync() => Task.CompletedTask;
    
    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}