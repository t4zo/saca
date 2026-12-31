using Amazon.S3;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using SACA.Data;
using SACA.Data.Seed.Models;
using SACA.Entities;
using SACA.Entities.Responses;
using SACA.Interfaces;
using SACA.Validators;
using SkiaSharp;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Json;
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

    [Fact]
    public async Task ExistingDatabase_GetsNewImagesAndWords_KeepingIdsAndPersonalImages()
    {
        await ReplaceBoardWithOldOneAsync();

        await LoadSeedAsync();

        var shared = await SharedImagesAsync();
        shared.Should().HaveCount(25);
        shared.Select(image => image.Name).Should().OnlyHaveUniqueItems();
        shared.Single(image => image.Name == "Beber").Id.Should().Be(4);
        shared.Single(image => image.Name == "Pode ajudar?").Id.Should().Be(18);
        // Endereço novo: o app guarda cada imagem pela URL, e com a mesma mostraria a antiga
        shared.Select(image => image.Url).Should().NotContain(url => url.EndsWith("/shared/beber.png") || url.EndsWith("/shared/podes-ajudar.png"));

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

    private Task LoadSeedAsync(IS3Service s3Service = null) => InScopeAsync(async services =>
    {
        await new ImagesSeed(services.GetRequiredService<ApplicationDbContext>(), s3Service ?? services.GetRequiredService<IS3Service>()).LoadAsync();
        return true;
    });

    private Task<T> InDatabaseAsync<T>(System.Func<ApplicationDbContext, Task<T>> action) =>
        InScopeAsync(services => action(services.GetRequiredService<ApplicationDbContext>()));

    private async Task<T> InScopeAsync<T>(System.Func<System.IServiceProvider, Task<T>> action)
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
        public Task<string> UploadCommonSeedFileAsync(byte[] png, string path) => Fail();
        public Task RemoveFileAsync(string storedValue) => Task.CompletedTask;
        public Task RemoveFolderAsync(string userId) => Task.CompletedTask;
    }
}
