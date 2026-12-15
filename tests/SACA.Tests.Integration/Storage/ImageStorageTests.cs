using Amazon.S3;
using Amazon.S3.Model;
using FluentAssertions;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using SACA.Data;
using SACA.Entities;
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

namespace SACA.Tests.Integration.Storage;

/// <summary>
/// O banco guarda a chave do objeto e a URL é montada na leitura; imagens
/// antigas, com a URL absoluta da AWS gravada, continuam funcionando.
/// </summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class ImageStorageTests : IAsyncLifetime
{
    private const int UserId = 2;
    private const int CategoryId = 2;

    private static readonly HttpClient Storage = new();

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public ImageStorageTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    private string BucketUrl => $"{_integrationTestFactory.S3ServiceUrl}/{IntegrationTestFactory.S3Bucket}";

    [Fact]
    public async Task Upload_ShouldStoreKeyInDatabase_AndReturnUrl()
    {
        var token = await TokenAsync();

        var image = await UploadAsync(_client, token);

        var stored = await StoredValueAsync(image.Id);
        stored.Should().MatchRegex($@"^dev/users/{UserId}/[0-9a-f-]{{36}}\.jpg$");
        image.Url.Should().Be($"{BucketUrl}/{stored}");
        (await Storage.GetAsync(image.Url)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task LegacyAbsoluteUrl_ShouldPointToCurrentAddress_AndBeRemovable()
    {
        // Imagem gravada antes desta versão, com a URL completa da AWS no banco
        const string key = "dev/users/2/legado.png";
        await PutObjectAsync(key);
        var id = await InsertImageAsync($"https://{IntegrationTestFactory.S3Bucket}.s3.amazonaws.com/{key}");
        var token = await TokenAsync();

        var image = await GetImageAsync(token, id);
        image.Url.Should().Be($"{BucketUrl}/{key}");

        (await SendAsync(_client, HttpMethod.Delete, $"v0/Images/{id}", token)).StatusCode.Should().Be(HttpStatusCode.OK);
        (await Storage.GetAsync($"{BucketUrl}/{key}")).StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task ExternalUrl_ShouldBeReturnedUnchanged()
    {
        const string url = "https://images.example.com/gato.png";
        var id = await InsertImageAsync(url);

        (await GetImageAsync(await TokenAsync(), id)).Url.Should().Be(url);
    }

    [Fact]
    public async Task PublicUrl_ShouldServeAllImagesFromCdn()
    {
        await using var factory = WithSettings(("AWSOptions:S3:PublicUrl", "https://cdn.saca.test/"));
        var client = factory.CreateClient();
        var token = await TokenAsync();
        await UploadAsync(client, token);

        var categories = await (await SendAsync(client, HttpMethod.Get, "v0/Categories", token)).Content.ReadFromJsonAsync<List<CategoryResponse>>();

        // Inclusive as imagens semeadas e as compartilhadas
        var urls = categories.SelectMany(c => c.Images).Select(i => i.Url).ToList();
        urls.Should().NotBeEmpty().And.OnlyContain(url => url.StartsWith("https://cdn.saca.test/dev/"));
    }

    [Fact]
    public async Task PresignedUrls_ShouldBeSigned_AndDownloadable()
    {
        await using var factory = WithSettings(("AWSOptions:S3:PresignedUrlMinutes", "5"));
        var client = factory.CreateClient();

        var image = await UploadAsync(client, await TokenAsync());

        image.Url.Should().StartWith(BucketUrl).And.Contain("X-Amz-Signature=");
        // O SDK compensa a diferença de relógio com o servidor: 300 s, com folga
        ExpiresSeconds(image.Url).Should().BeInRange(290, 310);
        (await Storage.GetAsync(image.Url)).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    private static int ExpiresSeconds(string url) => int.Parse(System.Web.HttpUtility.ParseQueryString(new Uri(url).Query)["X-Amz-Expires"]!);

    private WebApplicationFactory<Program> WithSettings(params (string Key, string Value)[] settings)
    {
        return _integrationTestFactory.WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(settings.Select(setting =>
                new KeyValuePair<string, string>(setting.Key, setting.Value)))));
    }

    private async Task<string> TokenAsync() =>
        (await new SignInAuthControllerTests(_integrationTestFactory).Should_SignInUser_WhenUserExist(UserId)).Token;

    private async Task<ImageResponse> UploadAsync(HttpClient client, string token)
    {
        var form = new MultipartFormDataContent
        {
            { new ByteArrayContent(await File.ReadAllBytesAsync(Path.Combine(AppContext.BaseDirectory, "Assets", "gato.jpg"))), "file", "gato.jpg" },
            { new StringContent(CategoryId.ToString()), "categoryId" },
        };
        var response = await SendAsync(client, HttpMethod.Post, "v0/Images", token, form);
        response.StatusCode.Should().Be(HttpStatusCode.OK, await response.Content.ReadAsStringAsync());
        return await response.Content.ReadFromJsonAsync<ImageResponse>();
    }

    private async Task<ImageResponse> GetImageAsync(string token, int id)
    {
        var response = await SendAsync(_client, HttpMethod.Get, $"v0/Images/{id}", token);
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        return await response.Content.ReadFromJsonAsync<ImageResponse>();
    }

    private async Task<string> StoredValueAsync(int imageId)
    {
        using var scope = _integrationTestFactory.Services.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
        return await context.Images.Where(i => i.Id == imageId).Select(i => i.StorageKey).SingleAsync();
    }

    private async Task<int> InsertImageAsync(string storedValue)
    {
        using var scope = _integrationTestFactory.Services.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
        var image = new Image { UserId = UserId, CategoryId = CategoryId, Name = "legado", StorageKey = storedValue };
        context.Images.Add(image);
        await context.SaveChangesAsync();
        return image.Id;
    }

    private async Task PutObjectAsync(string key)
    {
        var s3 = _integrationTestFactory.Services.GetRequiredService<IAmazonS3>();
        await s3.PutObjectAsync(new PutObjectRequest
        {
            BucketName = IntegrationTestFactory.S3Bucket,
            Key = key,
            ContentBody = "imagem antiga",
        });
    }

    private static async Task<HttpResponseMessage> SendAsync(HttpClient client, HttpMethod method, string uri, string token, HttpContent content = null)
    {
        using var request = new HttpRequestMessage(method, uri) { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue(JwtBearerDefaults.AuthenticationScheme, token);
        return await client.SendAsync(request);
    }

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();
}
