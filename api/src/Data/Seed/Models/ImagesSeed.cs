using Amazon.S3;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using SACA.Entities;
using SACA.Interfaces;
using System.Reflection;
using System.Text.Json;

namespace SACA.Data.Seed.Models
{
    /// <summary>
    /// A prancha compartilhada (01Images.json e as imagens de Data/Seed/Images). Num
    /// banco que já tem uma prancha anterior, troca as imagens e inclui as palavras
    /// que faltam, uma vez por versão.
    /// </summary>
    public class ImagesSeed : EntitySeed<Image>
    {
        /// <summary>
        /// Pasta da prancha no S3. Ao mudar uma imagem ou incluir palavras, suba o
        /// número: a prancha é aplicada de novo, e o endereço novo faz os apps, que
        /// guardam cada imagem pela URL, baixarem a imagem nova.
        /// </summary>
        private const string BoardFolder = "prancha-1";

        private readonly IS3Service _s3Service;
        private readonly ILogger _logger;

        public ImagesSeed(ApplicationDbContext context, IS3Service s3Service, ILogger<ImagesSeed>? logger = null) : base(context, "SACA.Data.Seed.Json.01Images.json")
        {
            _s3Service = s3Service;
            _logger = logger ?? NullLogger<ImagesSeed>.Instance;
        }

        public override async Task LoadAsync()
        {
            var images = _context.Set<Image>();

            // Já aplicada: o que o Superuser mudou depois disso fica como está
            if (await images.AnyAsync(image => image.StorageKey.Contains($"shared/{BoardFolder}/")))
            {
                return;
            }

            var isNewDatabase = !await images.AnyAsync();

            try
            {
                await ApplyAsync(isNewDatabase);
            }
            catch (Exception e) when (!isNewDatabase && e is AmazonS3Exception or HttpRequestException)
            {
                // A prancha anterior continua valendo; a próxima subida tenta de novo
                _context.ChangeTracker.Clear();
                _logger.LogError(e, "Não foi possível atualizar a prancha compartilhada: falha no S3");
            }
        }

        private async Task ApplyAsync(bool isNewDatabase)
        {
            var images = _context.Set<Image>();
            var usedIds = (await images.Select(image => image.Id).ToListAsync()).ToHashSet();
            var shared = await images.Where(image => image.UserId == null).ToListAsync();
            var userIds = (await _context.Users.Select(user => user.Id).ToListAsync()).ToHashSet();

            foreach (var item in await ReadBoardAsync())
            {
                // A imagem pessoal de exemplo só entra numa instalação nova, se o
                // usuário existir (os iniciais vêm da configuração)
                if (item.UserId is { } userId && (!isNewDatabase || !userIds.Contains(userId)))
                {
                    continue;
                }

                var storageKey = await _s3Service.UploadCommonSeedFileAsync(await ReadFileAsync(item.File), $"{BoardFolder}/{item.File}");

                // A mesma palavra mantém o id. A imagem antiga fica no S3: um app com a
                // prancha salva no aparelho ainda pode pedir o endereço dela
                var current = shared.FirstOrDefault(image => image.Name == item.Name || image.Name == item.FormerName);
                if (current is not null)
                {
                    current.Name = item.Name;
                    current.StorageKey = storageKey;
                    continue;
                }

                await images.AddAsync(new Image
                {
                    // Com o id ocupado, o banco escolhe outro
                    Id = usedIds.Contains(item.Id) ? 0 : item.Id,
                    Name = item.Name,
                    CategoryId = item.CategoryId,
                    UserId = item.UserId,
                    StorageKey = storageKey,
                });
            }

            // Uma gravação só: ou entra a prancha inteira, ou nada
            await _context.SaveChangesAsync();
        }

        private async Task<List<BoardImage>> ReadBoardAsync()
        {
            await using var stream = OpenResource(RessourceName);
            return await JsonSerializer.DeserializeAsync<List<BoardImage>>(stream) ?? [];
        }

        private static async Task<byte[]> ReadFileAsync(string file)
        {
            await using var stream = OpenResource($"SACA.Data.Seed.Images.{file}");
            using var content = new MemoryStream();
            await stream.CopyToAsync(content);
            return content.ToArray();
        }

        private static Stream OpenResource(string name) =>
            Assembly.GetExecutingAssembly().GetManifestResourceStream(name) ?? throw new InvalidOperationException($"Recurso {name} não encontrado");

        /// <param name="FormerName">Nome da mesma palavra na prancha anterior.</param>
        private sealed record BoardImage(int Id, string Name, int CategoryId, string File, int? UserId = null, string? FormerName = null);
    }
}
