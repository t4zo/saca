using Amazon.Runtime;
using Amazon.S3;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using SACA.Data;
using SACA.Data.Seed.Models;
using SACA.Entities;
using SACA.Entities.Responses;
using SACA.Interfaces;
using SACA.Options;
using SACA.Services;
using SACA.Validators;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Json;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.CategoriesController;

/// <summary>
/// A prancha compartilhada: as palavras que todos veem, numa instalação nova e
/// num banco que já tinha a prancha antiga.
/// </summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class SharedBoardTests : IAsyncLifetime
{
    private const int UserId = 2;

    private static readonly HttpClient Storage = new();

    private readonly IntegrationTestFactory _integrationTestFactory;
    private readonly HttpClient _client;

    public SharedBoardTests(IntegrationTestFactory integrationTestFactory)
    {
        _integrationTestFactory = integrationTestFactory;
        _client = integrationTestFactory.HttpClient;
        _client.DefaultRequestHeaders.Authorization = default;
    }

    [Fact]
    public async Task Visitor_SeesEssentialWords_InTheirCategories()
    {
        var board = await BoardAsync();

        board["Pessoas"].Should().Equal("Eu", "Você", "Nós");
        board["Verbo"].Should().Equal("Beber", "Comer", "Quero", "Parar");
        board["Substantivos"].Should().Equal("Bolo", "Fruta", "Leite", "Sorvete", "Suco de Laranja", "Suco de Maçã", "Água", "Banheiro", "Dor");
        board["Adjetivos"].Should().Equal("Frio", "Gostoso", "Quente", "Mais");
        board["Social"].Should().Equal("Oi", "Obrigado", "Pode ajudar?", "Sim", "Não");
    }

    // O app mostra até 220 pontos de largura, com até 3 pixels por ponto
    [Fact]
    public async Task SharedImages_AreSharpEnoughForTheLargeSize()
    {
        foreach (var image in await SharedImagesAsync())
        {
            using var bitmap = SKBitmap.Decode(await Storage.GetByteArrayAsync(image.Url));

            bitmap.Width.Should().Be(600, image.Name);
            bitmap.Height.Should().Be(600, image.Name);
        }
    }

    // As versões do app até a 0.4.2 só guardam as imagens que aparecem na tela: com um
    // endereço novo, quem já tinha a prancha inteira no aparelho ficaria sem ela offline
    [Fact]
    public async Task ExistingDatabase_GetsNewWords_KeepingCurrentAndPersonalImages()
    {
        await ReplaceBoardWithOldOneAsync();

        await LoadSeedAsync();

        var shared = await SharedImagesAsync();
        shared.Should().HaveCount(25);
        shared.Select(image => image.Name).Should().OnlyHaveUniqueItems();
        shared.Single(image => image.Id == 4).Should().Match<ImageResponse>(image => image.Name == "Beber" && image.Url.EndsWith("/shared/beber.png"));
        shared.Single(image => image.Id == 18).Should().Match<ImageResponse>(image => image.Name == "Pode ajudar?" && image.Url.EndsWith("/shared/podes-ajudar.png"));
        shared.Single(image => image.Name == "Sim").Url.Should().EndWith("/shared/prancha-1/sim.png");

        var personal = await InDatabaseAsync(context => context.Images.SingleAsync(image => image.UserId == UserId));
        personal.Name.Should().Be("Água");
        personal.StorageKey.Should().Be("dev/users/2/agua.png");
    }

    [Fact]
    public async Task BoardAlreadyUpdated_KeepsWhatTheSuperuserChanged()
    {
        await InDatabaseAsync(context => context.Images.Where(image => image.Name == "Bolo").ExecuteDeleteAsync());

        await LoadSeedAsync();

        (await SharedImagesAsync()).Select(image => image.Name).Should().HaveCount(24).And.NotContain("Bolo");
    }

    // Sem o S3, a API sobe com a prancha que já tinha e tenta de novo na próxima subida
    [Fact]
    public async Task StorageUnavailable_KeepsTheOldBoard()
    {
        await ReplaceBoardWithOldOneAsync();

        await LoadSeedAsync(new UnavailableS3Service());

        (await SharedImagesAsync()).Select(image => image.Name).Should().Equal("Beber", "Podes Ajudar");
    }

    // O cliente real do S3, falando com um servidor que corta a conexão no meio da
    // resposta ou que nunca responde: a API não pode deixar de subir por isso
    [Theory]
    [InlineData("HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\n")]
    [InlineData(null)]
    public async Task BrokenStorageConnection_KeepsTheOldBoard(string partialResponse)
    {
        await ReplaceBoardWithOldOneAsync();
        using var storage = new BrokenStorage(partialResponse);

        await LoadSeedAsync(StorageAt(storage.Url), TimeSpan.FromSeconds(3)).WaitAsync(TimeSpan.FromSeconds(15));

        (await SharedImagesAsync()).Select(image => image.Name).Should().Equal("Beber", "Podes Ajudar");
    }

    private S3Service StorageAt(string url)
    {
        var services = _integrationTestFactory.Services;
        var client = new AmazonS3Client(new BasicAWSCredentials("test", "test"),
            new AmazonS3Config { ServiceURL = url, AuthenticationRegion = "us-east-1", ForcePathStyle = true });
        return new S3Service(NullLogger<S3Service>.Instance, client, services.GetRequiredService<IImageUrlResolver>(), services.GetRequiredService<IOptions<AWSOptions>>());
    }

    private async Task<Dictionary<string, List<string>>> BoardAsync() =>
        (await _client.GetFromJsonAsync<List<CategoryResponse>>("v0/categories"))
            .ToDictionary(category => category.Name, category => category.Images.Select(image => image.Name).ToList());

    private async Task<List<ImageResponse>> SharedImagesAsync() =>
        (await _client.GetFromJsonAsync<List<CategoryResponse>>("v0/categories")).SelectMany(category => category.Images).ToList();

    /// <summary>Parte da prancha antiga, com a URL absoluta que o banco guardava, e uma imagem pessoal.</summary>
    private Task ReplaceBoardWithOldOneAsync() => InDatabaseAsync(async context =>
    {
        await context.Images.ExecuteDeleteAsync();
        context.Images.AddRange(
            new Image { Id = 4, Name = "Beber", CategoryId = 3, StorageKey = $"https://{IntegrationTestFactory.S3Bucket}.s3.amazonaws.com/shared/beber.png" },
            new Image { Id = 18, Name = "Podes Ajudar", CategoryId = 6, StorageKey = "shared/podes-ajudar.png" },
            new Image { Name = "Água", CategoryId = 1, UserId = UserId, StorageKey = "dev/users/2/agua.png" });
        return await context.SaveChangesAsync();
    });

    private Task LoadSeedAsync(IS3Service s3Service = null, TimeSpan? uploadLimit = null) => InScopeAsync(async services =>
    {
        await new ImagesSeed(services.GetRequiredService<ApplicationDbContext>(), s3Service ?? services.GetRequiredService<IS3Service>(), uploadLimit: uploadLimit).LoadAsync();
        return true;
    });

    private Task<T> InDatabaseAsync<T>(Func<ApplicationDbContext, Task<T>> action) =>
        InScopeAsync(services => action(services.GetRequiredService<ApplicationDbContext>()));

    private async Task<T> InScopeAsync<T>(Func<IServiceProvider, Task<T>> action)
    {
        await using var scope = _integrationTestFactory.Services.CreateAsyncScope();
        return await action(scope.ServiceProvider);
    }

    public Task InitializeAsync() => Task.CompletedTask;

    public async Task DisposeAsync() => await _integrationTestFactory.ResetDatabaseAsync();

    private sealed class UnavailableS3Service : IS3Service
    {
        private static Task<string> Fail() => throw new AmazonS3Exception("S3 indisponível (simulado)");

        public Task<string> UploadCommonFileAsync(byte[] content, DetectedImageFormat format, string originalName) => Fail();
        public Task<string> UploadUserFileAsync(byte[] content, string userId, DetectedImageFormat format, string originalName) => Fail();
        public Task<string> UploadCommonSeedFileAsync(byte[] png, string path, CancellationToken cancellationToken = default) => Fail();
        public Task RemoveFileAsync(string storedValue) => Task.CompletedTask;
        public Task RemoveFolderAsync(string userId) => Task.CompletedTask;
    }
    /// <summary>Aceita as conexões, manda <paramref name="partialResponse"/> e corta; com null, nunca responde.</summary>
    private sealed class BrokenStorage : IDisposable
    {
        private readonly TcpListener _listener = new(IPAddress.Loopback, 0);
        private readonly List<TcpClient> _clients = [];

        public BrokenStorage(string partialResponse)
        {
            _listener.Start();
            _ = AcceptAsync(partialResponse);
        }

        public string Url => $"http://{_listener.LocalEndpoint}";

        private async Task AcceptAsync(string partialResponse)
        {
            while (true)
            {
                TcpClient client;
                try
                {
                    client = await _listener.AcceptTcpClientAsync();
                }
                catch (Exception e) when (e is SocketException or ObjectDisposedException)
                {
                    return; // O teste terminou
                }

                _clients.Add(client);
                if (partialResponse is null)
                {
                    continue;
                }

                await client.GetStream().ReadAtLeastAsync(new byte[1024], minimumBytes: 1);
                await client.GetStream().WriteAsync(Encoding.ASCII.GetBytes(partialResponse));
                client.Dispose();
            }
        }

        public void Dispose()
        {
            _listener.Dispose();
            _clients.ForEach(client => client.Dispose());
        }
    }
}
