using ImageMagick;
using SACA.Interfaces;

namespace SACA.Services
{
    public class ImageService : IImageService
    {
        public async Task Resize(IFormFile file)
        {
            await using var input = file.OpenReadStream();
            using var image = new MagickImage(input);

            image.Resize(110, 150);
        }
        
        public async Task Resize(IFormFile file, int width, int height)
        {
            await using var input = file.OpenReadStream();
            using var image = new MagickImage(input);

            image.Resize(ToDimension(width, nameof(width)), ToDimension(height, nameof(height)));
        }

        public MagickImage Resize(MagickImage image)
        {
            // image.Resize(110, 150);
            image.Resize(new MagickGeometry(110, 150)
            {
                IgnoreAspectRatio = false,
            });

            return image;
        }

        public MagickImage Resize(MagickImage image, int width = 110, int height = 150)
        {
            // image.Resize(width, height);
            image.Resize(new MagickGeometry(ToDimension(width, nameof(width)), ToDimension(height, nameof(height)))
            {
                IgnoreAspectRatio = false,
            });

            return image;
        }

        // Magick.NET 14 usa uint nas dimensões; a API do serviço segue com int.
        // 0 mantém o comportamento da v13 (dimensão calculada pela proporção)
        private static uint ToDimension(int value, string paramName) =>
            value >= 0 ? (uint)value : throw new ArgumentOutOfRangeException(paramName, value, "A dimensão não pode ser negativa (0 = automático).");

        public async Task Compress(IFormFile file)
        {
            await using var input = file.OpenReadStream();
            
            var optimizer = new ImageOptimizer
            {
                IgnoreUnsupportedFormats = true,
            };

            optimizer.Compress(input);
        }
    }
}