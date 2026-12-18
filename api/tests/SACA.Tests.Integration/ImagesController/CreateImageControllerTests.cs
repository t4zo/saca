using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using SACA.Entities.Responses;
using SACA.Tests.Integration.AuthController;
using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.ImagesController;

[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class CreateImageControllerTests : IAsyncLifetime
{
    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public CreateImageControllerTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Theory]
    [InlineData(1)]
    public async Task Should_CreateAndDeleteUserImage_WhenUserExists(int userId)
    {
        // Arrange
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);
        var deleteImageControllerTests = new DeleteImageControllerTests(_integrationTestFactory);

        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(userId);
        var createdImageResponse = await Should_CreateUserImage_WhenUserExists(userId);
        var deletedImageResponse = await deleteImageControllerTests.Should_DeleteUserImage_WhenUserExists(user.Id, createdImageResponse.Id);

        // Assert
        deletedImageResponse.Id.Should().Be(createdImageResponse.Id);
    }

    public async Task<ImageResponse> Should_CreateUserImage_WhenUserExists(int userId)
    {
        // Arrange
        using var formData = ImageForm(categoryId: 1);
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);

        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(userId);
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);

        var response = await _client.PostAsync("v0/Images", formData);
        var imageResponse = await response.Content.ReadFromJsonAsync<ImageResponse>();

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);

        return imageResponse;
    }

    [Theory]
    [InlineData(1)]
    public async Task Should_CreateAndDeleteImage_WhenUserIsSuperuser(int id)
    {
        // Arrange
        using var formData = ImageForm(categoryId: 2);
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);

        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(id);
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);

        var createImage = await _client.PostAsync("v0/Images/superuser", formData);
        var createImageResponse = await createImage.Content.ReadFromJsonAsync<ImageResponse>();

        var deleteImage = await _client.DeleteAsync($"v0/Images/superuser/{createImageResponse.Id}");
        var deleteImageResponse = await deleteImage.Content.ReadFromJsonAsync<ImageResponse>();

        // Assert
        createImage.StatusCode.Should().Be(HttpStatusCode.OK);
        deleteImage.StatusCode.Should().Be(HttpStatusCode.OK);

        createImageResponse.Id.Should().Be(deleteImageResponse.Id);
    }

    [Theory]
    [InlineData(2)]
    public async Task Should_ReturnForbidden_WhenUserIsNotSuperuser(int id)
    {
        // Arrange
        using var formData = ImageForm(categoryId: 1);
        var signInUserAuthControllerTests = new SignInAuthControllerTests(_integrationTestFactory);

        // Act
        var user = await signInUserAuthControllerTests.Should_SignInUser_WhenUserExist(id);
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);

        var response = await _client.PostAsync("v0/Images/superuser", formData);

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    private static MultipartFormDataContent ImageForm(int categoryId) => new()
    {
        { new ByteArrayContent(File.ReadAllBytes(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", "gato.jpg"))), "file", "gato.jpg" },
        { new StringContent(categoryId.ToString()), "categoryId" },
    };

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}