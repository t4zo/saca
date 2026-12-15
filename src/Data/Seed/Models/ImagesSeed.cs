using SACA.Entities;
using SACA.Interfaces;
using System.Reflection;
using System.Text;
using System.Text.Json;

namespace SACA.Data.Seed.Models
{
    public class ImagesSeed : EntitySeed<Image>
    {
        private readonly IS3Service _s3Service;
        private readonly MapperlyMapper _mapper;

        public ImagesSeed(ApplicationDbContext context, IS3Service s3Service, MapperlyMapper mapper) : base(context,
            "SACA.Data.Seed.Json.01Images.json")
        {
            _s3Service = s3Service;
            _mapper = mapper;
        }

        public override async Task LoadAsync(LoadAsyncOptions loadAsyncOptions = null)
        {
            var dbSet = _context.Set<Image>();

            if (!dbSet.Any())
            {
                var assembly = Assembly.GetExecutingAssembly();

                await using var stream = assembly.GetManifestResourceStream(RessourceName);
                using var reader = new StreamReader(stream, Encoding.UTF8);

                var json = await reader.ReadToEndAsync();
                var images = JsonSerializer.Deserialize<List<Image>>(json);

                foreach (var image in images)
                {
                    var imageDto = _mapper.MapToImageRequest(image);
                    imageDto.Base64 = image.Url;

                    if (loadAsyncOptions is not null && loadAsyncOptions.UploadImage)
                    {
                        image.Url = await _s3Service.UploadCommonSeedFileAsync(imageDto.Base64, imageDto.Name, "png");
                    }
                    else
                    {
                        image.Url = "https://placekitten.com/200/300";
                    }

                    await dbSet.AddAsync(image);
                }

                await _context.SaveChangesAsync();
            }
        }
    }
}