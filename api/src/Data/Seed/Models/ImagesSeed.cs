using Amazon.Runtime;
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
    /// banco que já tem uma prancha anterior, inclui as palavras que faltam, uma vez
    /// por versão, e mantém as imagens atuais.
    /// </summary>
    public class ImagesSeed : EntitySeed<Image>
    {
        /// <summary>
        /// Pasta da prancha no S3. Ao incluir palavras, suba o número: a prancha é
        /// aplicada de novo. O app usa o nome da pasta para reconhecer as imagens que
        /// ele já tem (bundled_board.dart).
        /// </summary>
        private const string BoardFolder = "prancha-1";

        // O container é reiniciado se a API não responder em cerca de 70 s
        private static readonly TimeSpan DefaultUploadLimit = TimeSpan.FromSeconds(20);

        private readonly IS3Service _s3Service;
        private readonly ILogger _logger;
        private readonly TimeSpan _uploadLimit;

        /// <param name="uploadLimit">Tempo total dos envios num banco que já tem uma prancha.</param>
        public ImagesSeed(ApplicationDbContext context, IS3Service s3Service, ILogger<ImagesSeed>? logger = null, TimeSpan? uploadLimit = null)
            : base(context, "SACA.Data.Seed.Json.01Images.json")
        {
            _s3Service = s3Service;
            _logger = logger ?? NullLogger<ImagesSeed>.Instance;
            _uploadLimit = uploadLimit ?? DefaultUploadLimit;
        }

        public override async Task LoadAsync()
        {
            var images = _context.Set<Image>();

            // Já aplicada: o que o Superuser mudou depois disso fica como está
            if (await images.AnyAsync(image => image.StorageKey.Contains($"shared/{BoardFolder}/")))
            {
                return;
            }

            // Sem prancha nenhuma não há o que manter: a falha impede a API de subir
            if (!await images.AnyAsync())
            {
                await ApplyAsync(isNewDatabase: true, CancellationToken.None);
                return;
            }

            using var limit = new CancellationTokenSource(_uploadLimit);
            try
            {
                await ApplyAsync(isNewDatabase: false, limit.Token);
            }
            catch (Exception e) when (IsStorageFailure(e))
            {
                // A prancha anterior continua valendo; a próxima subida tenta de novo
                _context.ChangeTracker.Clear();
                _logger.LogError(e, "Não foi possível atualizar a prancha compartilhada: falha no S3");
            }
        }

        // Conexão cortada no meio chega como IOException, e o limite de tempo como
        // OperationCanceledException. Erro do banco não entra aqui: a API não sobe
        private static bool IsStorageFailure(Exception e) =>
            e is AmazonServiceException or AmazonClientException or HttpRequestException or IOException or TimeoutException or OperationCanceledException;

        private async Task ApplyAsync(bool isNewDatabase, CancellationToken cancellationToken)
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

                // A mesma palavra mantém o id e a imagem. O app até a 0.4.2 só guarda as
                // imagens que aparecem na tela: um endereço novo tiraria a prancha offline
                // de quem já a tinha inteira. Da 0.4.3 em diante o app mostra a imagem nova
                // no lugar da antiga (docs/SIMBOLOS.md)
                var current = shared.FirstOrDefault(image => image.Name == item.Name || image.Name == item.FormerName);
                if (current is not null)
                {
                    current.Name = item.Name;
                    continue;
                }

                await images.AddAsync(new Image
                {
                    // Com o id ocupado, o banco escolhe outro
                    Id = usedIds.Contains(item.Id) ? 0 : item.Id,
                    Name = item.Name,
                    CategoryId = item.CategoryId,
                    UserId = item.UserId,
                    StorageKey = await _s3Service.UploadCommonSeedFileAsync(await ReadFileAsync(item.File), $"{BoardFolder}/{item.File}", cancellationToken),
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
