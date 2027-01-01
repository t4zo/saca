using Amazon.S3;
using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Interfaces;
using SACA.Tests.Integration.AuthController;
using SACA.Validators;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration.Robustness;

/// <summary>Um teste por bug corrigido na Fase 2 (imagens, S3 e códigos HTTP).</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class RobustnessTests : IAsyncLifetime
{
    private const int UserId = 2;
    private const int CategoryId = 2;

    private static readonly HttpClient Storage = new();

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public RobustnessTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Fact]
    public async Task Upload_ShouldStoreFileInS3_WithDetectedContentType()
    {
        var user = await SignInAsync(UserId);

        var image = await UploadAsync(user.Token, "gato.jpg");

        image.Url.Should().StartWith(_integrationTestFactory.S3ServiceUrl);
        var stored = await Storage.GetAsync(image.Url);
        stored.StatusCode.Should().Be(HttpStatusCode.OK);
        stored.Content.Headers.ContentType!.MediaType.Should().Be("image/jpeg");
    }

    [Fact]
    public async Task Upload_ShouldStripExif_AndApplyOrientation()
    {
        var user = await SignInAsync(UserId);

        // 40x20 com EXIF "girar 90° horário" e coordenadas GPS; metade esquerda vermelha
        var image = await UploadAsync(user.Token, "gps-orientacao.jpg");
        var bytes = await Storage.GetByteArrayAsync(image.Url);

        Encoding.ASCII.GetString(bytes).Should().NotContain("Exif", "os metadados (inclusive GPS) devem ser descartados");

        using var bitmap = SKBitmap.Decode(bytes);
        bitmap.Width.Should().Be(20);
        bitmap.Height.Should().Be(40);
        // Girada no sentido horário, a metade vermelha (esquerda) vai para cima
        bitmap.GetPixel(10, 5).Red.Should().BeGreaterThan(150);
        bitmap.GetPixel(10, 35).Blue.Should().BeGreaterThan(150);
    }

    [Fact]
    public async Task Upload_ShouldResizeWithinBounds_KeepingAspectRatio()
    {
        var user = await SignInAsync(UserId);
        using var original = SKBitmap.Decode(Asset("gato.jpg"));

        var image = await UploadAsync(user.Token, "gato.jpg", resizeWidth: original.Width / 2);
        using var stored = SKBitmap.Decode(await Storage.GetByteArrayAsync(image.Url));

        stored.Width.Should().Be(original.Width / 2);
        stored.Height.Should().BeCloseTo(original.Height / 2, 1);
    }

    [Fact]
    public async Task Upload_ShouldNeverEnlarge()
    {
        var user = await SignInAsync(UserId);
        using var original = SKBitmap.Decode(Asset("gato.jpg"));

        var image = await UploadAsync(user.Token, "gato.jpg", resizeWidth: original.Width * 4, resizeHeight: original.Height * 4);
        using var stored = SKBitmap.Decode(await Storage.GetByteArrayAsync(image.Url));

        stored.Width.Should().Be(original.Width);
        stored.Height.Should().Be(original.Height);
    }

    [Fact]
    public async Task Upload_ShouldReturnBadRequest_WhenImageIsCorrupted()
    {
        var user = await SignInAsync(UserId);
        // Assinatura de PNG válida, conteúdo ilegível
        var corrupted = new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }.Concat(new byte[64]).ToArray();

        var response = await PostImageAsync(user.Token, corrupted, "quebrada.png");

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Upload_WhenStorageFails_ShouldReturnBadGateway_AndNotSaveImage()
    {
        var user = await SignInAsync(UserId);
        var before = await GetImagesAsync(user.Token);

        await using var failingFactory = _integrationTestFactory.WithWebHostBuilder(builder =>
            builder.ConfigureTestServices(services => services.AddScoped<IS3Service, FailingS3Service>()));
        var failingClient = failingFactory.CreateClient();

        var form = ImageForm(Asset("gato.jpg"), "gato.jpg");
        form.Add(new StringContent(CategoryId.ToString()), "categoryId");
        using var request = new HttpRequestMessage(HttpMethod.Post, "v0/Images") { Content = form };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);
        var response = await failingClient.SendAsync(request);

        response.StatusCode.Should().Be(HttpStatusCode.BadGateway);
        (await GetImagesAsync(user.Token)).Should().HaveCount(before.Count);
    }

    [Fact]
    public async Task Update_ShouldStoreNewFile_AndRemoveOldOne()
    {
        var user = await SignInAsync(UserId);
        var image = await UploadAsync(user.Token, "gato.jpg");

        using var request = new HttpRequestMessage(HttpMethod.Put, $"v0/Images/{image.Id}") { Content = ImageForm(Asset("gato.jpg"), "gato-novo.jpg") };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, user.Token);
        var response = await _client.SendAsync(request);
        var updated = await response.Content.ReadFromJsonAsync<ImageResponse>();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        updated.Url.Should().NotBe(image.Url);
        (await Storage.GetAsync(updated.Url)).StatusCode.Should().Be(HttpStatusCode.OK);
        (await Storage.GetAsync(image.Url)).StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task Remove_ShouldDeleteFileFromS3()
    {
        var user = await SignInAsync(UserId);
        var image = await UploadAsync(user.Token, "gato.jpg");

        var response = await SendAsync(HttpMethod.Delete, $"v0/Images/{image.Id}", user.Token);

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        (await Storage.GetAsync(image.Url)).StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task RemoveUser_ShouldDeleteAllUserFilesFromS3()
    {
        var user = await SignUpAsync();
        var first = await UploadAsync(user.Token, "gato.jpg");
        var second = await UploadAsync(user.Token, "gps-orientacao.jpg");

        var response = await SendAsync(HttpMethod.Delete, "v0/Auth/user", user.Token);

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        (await Storage.GetAsync(first.Url)).StatusCode.Should().Be(HttpStatusCode.NotFound);
        (await Storage.GetAsync(second.Url)).StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task GetImages_ShouldReturnAllUserImages()
    {
        var user = await SignUpAsync();
        await UploadAsync(user.Token, "gato.jpg");
        await UploadAsync(user.Token, "gps-orientacao.jpg");

        var images = await GetImagesAsync(user.Token);

        images.Should().HaveCount(2).And.OnlyContain(i => i.UserId == user.Id);
    }

    [Fact]
    public async Task GetCategory_ShouldReturnNotFound_WhenCategoryDoesNotExist()
    {
        var user = await SignInAsync(UserId);

        var response = await SendAsync(HttpMethod.Get, "v0/Categories/999999", user.Token);

        response.StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task HealthReady_ShouldReportDatabase()
    {
        var response = await _client.GetAsync("/health/ready");
        var body = await response.Content.ReadAsStringAsync();

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        body.Should().Contain("database").And.NotContain("version");
    }

    private Task<UserResponse> SignInAsync(int id) =>
        new SignInAuthControllerTests(_integrationTestFactory).Should_SignInUser_WhenUserExist(id);

    private async Task<UserResponse> SignUpAsync()
    {
        var email = $"{Guid.NewGuid():N}@saca.test";
        var response = await _client.PostAsJsonAsync("v0/Auth/signup",
            new SignUpRequest { UserName = email, Email = email, Password = "caderno-azul-1", ConfirmPassword = "caderno-azul-1" });
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        return await response.Content.ReadFromJsonAsync<UserResponse>();
    }

    private async Task<ImageResponse> UploadAsync(string token, string asset, int resizeWidth = 0, int resizeHeight = 0)
    {
        var response = await PostImageAsync(token, Asset(asset), asset, resizeWidth, resizeHeight);
        response.StatusCode.Should().Be(HttpStatusCode.OK, await response.Content.ReadAsStringAsync());
        return await response.Content.ReadFromJsonAsync<ImageResponse>();
    }

    private Task<HttpResponseMessage> PostImageAsync(string token, byte[] content, string fileName, int resizeWidth = 0, int resizeHeight = 0)
    {
        var form = ImageForm(content, fileName);
        form.Add(new StringContent(CategoryId.ToString()), "categoryId");
        form.Add(new StringContent(resizeWidth.ToString()), "resizeWidth");
        form.Add(new StringContent(resizeHeight.ToString()), "resizeHeight");
        return SendAsync(HttpMethod.Post, "v0/Images", token, form);
    }

    private static MultipartFormDataContent ImageForm(byte[] content, string fileName) =>
        new() { { new ByteArrayContent(content), "file", fileName } };

    private async Task<List<ImageResponse>> GetImagesAsync(string token)
    {
        var response = await SendAsync(HttpMethod.Get, "v0/Images", token);
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        return await response.Content.ReadFromJsonAsync<List<ImageResponse>>();
    }

    private static byte[] Asset(string name) =>
        File.ReadAllBytes(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", name));

    // Cabeçalho por requisição: o HttpClient é compartilhado entre os testes
    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string uri, string token, HttpContent content = null)
    {
        using var request = new HttpRequestMessage(method, uri) { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, token);
        return await _client.SendAsync(request);
    }

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();

    private sealed class FailingS3Service : IS3Service
    {
        private static Task<string> Fail() => throw new AmazonS3Exception("S3 indisponível (simulado)");

        public Task<string> UploadCommonFileAsync(byte[] content, DetectedImageFormat format, string originalName) => Fail();
        public Task<string> UploadUserFileAsync(byte[] content, string userId, DetectedImageFormat format, string originalName) => Fail();
        public Task<string> UploadCommonSeedFileAsync(byte[] png, string path, CancellationToken cancellationToken = default) => Fail();
        public Task RemoveFileAsync(string url) => Task.CompletedTask;
        public Task RemoveFolderAsync(string userId) => Task.CompletedTask;
    }
}
