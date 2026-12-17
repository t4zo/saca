using SACA.Entities;
using Microsoft.EntityFrameworkCore;
using SACA.Interfaces;
using System.Reflection;
using System.Text;
using System.Text.Json;

namespace SACA.Data.Seed.Models
{
    public class ImagesSeed : EntitySeed<Image>
    {
        private readonly IS3Service _s3Service;

        public ImagesSeed(ApplicationDbContext context, IS3Service s3Service) : base(context, "SACA.Data.Seed.Json.01Images.json")
        {
            _s3Service = s3Service;
        }

        public override async Task LoadAsync()
        {
            var dbSet = _context.Set<Image>();

            if (!dbSet.Any())
            {
                var assembly = Assembly.GetExecutingAssembly();

                await using var stream = assembly.GetManifestResourceStream(RessourceName)
                    ?? throw new InvalidOperationException($"Recurso {RessourceName} não encontrado");
                using var reader = new StreamReader(stream, Encoding.UTF8);

                var json = await reader.ReadToEndAsync();
                var images = JsonSerializer.Deserialize<List<SeedImage>>(json) ?? new List<SeedImage>();

                var userIds = (await _context.Users.Select(u => u.Id).ToListAsync()).ToHashSet();

                foreach (var image in images)
                {
                    // Imagens de exemplo de um usuário só entram se ele existir (numa
                    // instalação nova os usuários iniciais vêm da configuração)
                    if (image.UserId.HasValue && !userIds.Contains(image.UserId.Value))
                    {
                        continue;
                    }

                    // O JSON traz cada imagem em base64 (PNG) no campo Url; o placekitten,
                    // usado antes como alternativa, saiu do ar
                    await dbSet.AddAsync(new Image
                    {
                        Id = image.Id,
                        Name = image.Name,
                        CategoryId = image.CategoryId,
                        UserId = image.UserId,
                        StorageKey = await _s3Service.UploadCommonSeedFileAsync(image.Url, image.Name),
                    });
                }

                await _context.SaveChangesAsync();
            }
        }

        private sealed record SeedImage(int Id, string Name, int CategoryId, int? UserId, string Url);
    }
}
