using SACA.Validators;
using SkiaSharp;

namespace SACA.Services
{
    public class ImageProcessingException : Exception
    {
        public ImageProcessingException(string message) : base(message)
        {
        }
    }

    public record ProcessedImage(byte[] Content, DetectedImageFormat Format);

    /// <summary>
    /// Reprocessa toda imagem enviada: aplica a orientação EXIF, redimensiona (sem
    /// ampliar) e recodifica. A recodificação descarta os metadados, como a
    /// localização GPS que fotos de celular carregam. GIFs passam intactos, para
    /// não perder a animação (o formato não carrega EXIF).
    /// </summary>
    public static class ImageProcessor
    {
        /// <summary>Limite de pixels decodificados, contra "bombas" de descompressão.</summary>
        public const long MaxPixels = 40_000_000;

        private const int Quality = 90;
        private const int CompressedQuality = 75;

        public static ProcessedImage Process(byte[] content, DetectedImageFormat format, int maxWidth, int maxHeight, bool compress)
        {
            if (format.Extension == "gif")
            {
                return new ProcessedImage(content, format);
            }

            using var data = SKData.CreateCopy(content);
            using var codec = SKCodec.Create(data) ?? throw new ImageProcessingException("Imagem corrompida ou ilegível");

            var info = codec.Info;
            if ((long)info.Width * info.Height > MaxPixels)
            {
                throw new ImageProcessingException($"Imagem com mais de {MaxPixels / 1_000_000} megapixels");
            }

            using var decoded = SKBitmap.Decode(codec) ?? throw new ImageProcessingException("Imagem corrompida ou ilegível");
            using var oriented = ApplyOrigin(decoded, codec.EncodedOrigin);
            var source = oriented ?? decoded;

            var size = FitWithin(source.Width, source.Height, maxWidth, maxHeight);
            using var resized = size.Width == source.Width && size.Height == source.Height
                ? null
                : source.Resize(new SKImageInfo(size.Width, size.Height, source.ColorType, source.AlphaType),
                    new SKSamplingOptions(SKCubicResampler.Mitchell));
            var output = resized ?? source;

            var encodedFormat = format.Extension switch
            {
                "jpg" => SKEncodedImageFormat.Jpeg,
                "png" => SKEncodedImageFormat.Png,
                "webp" => SKEncodedImageFormat.Webp,
                _ => throw new ImageProcessingException("Formato de imagem não suportado"),
            };

            using var encoded = output.Encode(encodedFormat, compress ? CompressedQuality : Quality)
                ?? throw new ImageProcessingException("Não foi possível processar a imagem");

            return new ProcessedImage(encoded.ToArray(), format);
        }

        /// <summary>Maior tamanho que cabe em maxWidth x maxHeight mantendo a proporção; 0 ou negativo = sem limite.</summary>
        public static SKSizeI FitWithin(int width, int height, int maxWidth, int maxHeight)
        {
            var scale = 1.0;
            if (maxWidth > 0)
            {
                scale = Math.Min(scale, (double)maxWidth / width);
            }

            if (maxHeight > 0)
            {
                scale = Math.Min(scale, (double)maxHeight / height);
            }

            return scale >= 1.0
                ? new SKSizeI(width, height)
                : new SKSizeI(Math.Max(1, (int)Math.Round(width * scale)), Math.Max(1, (int)Math.Round(height * scale)));
        }

        // Desenha os pixels na orientação de exibição; null quando já estão nela
        private static SKBitmap? ApplyOrigin(SKBitmap source, SKEncodedOrigin origin)
        {
            if (origin == SKEncodedOrigin.TopLeft)
            {
                return null;
            }

            var w = source.Width;
            var h = source.Height;
            var swap = origin is SKEncodedOrigin.LeftTop or SKEncodedOrigin.RightTop or SKEncodedOrigin.RightBottom or SKEncodedOrigin.LeftBottom;

            var target = new SKBitmap(new SKImageInfo(swap ? h : w, swap ? w : h, source.ColorType, source.AlphaType));
            using var canvas = new SKCanvas(target);

            switch (origin)
            {
                case SKEncodedOrigin.TopRight: // espelhada na horizontal
                    canvas.Translate(w, 0);
                    canvas.Scale(-1, 1);
                    break;
                case SKEncodedOrigin.BottomRight: // girada 180°
                    canvas.Translate(w, h);
                    canvas.RotateDegrees(180);
                    break;
                case SKEncodedOrigin.BottomLeft: // espelhada na vertical
                    canvas.Translate(0, h);
                    canvas.Scale(1, -1);
                    break;
                case SKEncodedOrigin.LeftTop: // transposta
                    canvas.Scale(-1, 1);
                    canvas.RotateDegrees(90);
                    break;
                case SKEncodedOrigin.RightTop: // girar 90° no sentido horário
                    canvas.Translate(h, 0);
                    canvas.RotateDegrees(90);
                    break;
                case SKEncodedOrigin.RightBottom: // transversa
                    canvas.Translate(h, w);
                    canvas.Scale(1, -1);
                    canvas.RotateDegrees(90);
                    break;
                case SKEncodedOrigin.LeftBottom: // girar 90° no sentido anti-horário
                    canvas.Translate(0, w);
                    canvas.RotateDegrees(-90);
                    break;
            }

            canvas.DrawBitmap(source, 0, 0, new SKSamplingOptions(SKFilterMode.Nearest));
            canvas.Flush();
            return target;
        }
    }
}
