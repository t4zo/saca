using FluentAssertions;
using SACA.Services;
using SACA.Validators;
using SkiaSharp;
using System.Buffers.Binary;
using System.Text;

namespace SACA.Tests.Unit.Images;

public class ImageProcessorTests
{
    private static readonly DetectedImageFormat Jpeg = new("image/jpeg", "jpg");
    private static readonly DetectedImageFormat Png = new("image/png", "png");
    private static readonly DetectedImageFormat Gif = new("image/gif", "gif");

    // Imagem gravada 40x20 com um quadrante de cada cor
    private const int Width = 40;
    private const int Height = 20;
    private static readonly SKColor TopLeft = SKColors.Red;
    private static readonly SKColor TopRight = SKColors.Lime;
    private static readonly SKColor BottomLeft = SKColors.Blue;
    private static readonly SKColor BottomRight = SKColors.Yellow;

    public static TheoryData<int> Orientations => new() { 1, 2, 3, 4, 5, 6, 7, 8 };

    /// <summary>
    /// Para cada valor do EXIF, a imagem gravada deve sair na orientação de
    /// exibição: confere a cor do centro de cada quadrante contra a transformação
    /// definida na especificação EXIF.
    /// </summary>
    [Theory]
    [MemberData(nameof(Orientations))]
    public void Process_ShouldApplyExifOrientation(int orientation)
    {
        var jpeg = WithExifOrientation(EncodeQuadrants(), orientation);

        var result = ImageProcessor.Process(jpeg, Jpeg, 0, 0, compress: false);
        using var bitmap = SKBitmap.Decode(result.Content);

        var swapsAxes = orientation >= 5;
        bitmap.Width.Should().Be(swapsAxes ? Height : Width);
        bitmap.Height.Should().Be(swapsAxes ? Width : Height);

        foreach (var (x, y) in QuadrantCenters(bitmap.Width, bitmap.Height))
        {
            var (sourceX, sourceY) = SourcePixel(orientation, x, y);
            ShouldBeClose(bitmap.GetPixel(x, y), ColorAt(sourceX, sourceY), $"orientação {orientation}, pixel ({x},{y})");
        }
    }

    [Fact]
    public void Process_ShouldDropMetadata()
    {
        var jpeg = WithExifOrientation(EncodeQuadrants(), 1);
        Encoding.ASCII.GetString(jpeg).Should().Contain("Exif");

        var result = ImageProcessor.Process(jpeg, Jpeg, 0, 0, compress: false);

        Encoding.ASCII.GetString(result.Content).Should().NotContain("Exif");
    }

    [Fact]
    public void Process_ShouldKeepGifUntouched()
    {
        var gif = Encoding.ASCII.GetBytes("GIF89a qualquer conteúdo");

        var result = ImageProcessor.Process(gif, Gif, 10, 10, compress: true);

        result.Content.Should().BeSameAs(gif);
        result.Format.Should().Be(Gif);
    }

    [Fact]
    public void Process_ShouldResizeKeepingAspectRatio()
    {
        var result = ImageProcessor.Process(EncodeQuadrants(), Jpeg, 10, 0, compress: false);
        using var bitmap = SKBitmap.Decode(result.Content);

        bitmap.Width.Should().Be(10);
        bitmap.Height.Should().Be(5);
    }

    [Fact]
    public void Process_WithCompress_ShouldProduceSmallerJpeg()
    {
        var noisy = EncodeNoise(128, 128);

        var normal = ImageProcessor.Process(noisy, Jpeg, 0, 0, compress: false);
        var compressed = ImageProcessor.Process(noisy, Jpeg, 0, 0, compress: true);

        compressed.Content.Length.Should().BeLessThan(normal.Content.Length);
    }

    [Fact]
    public void Process_ShouldReject_WhenImageIsCorrupted()
    {
        var corrupted = new byte[] { 0xFF, 0xD8, 0xFF, 0xE0 }.Concat(new byte[64]).ToArray();

        var act = () => ImageProcessor.Process(corrupted, Jpeg, 0, 0, compress: false);

        act.Should().Throw<ImageProcessingException>();
    }

    [Fact]
    public void Process_ShouldReject_WhenImageHasTooManyPixels()
    {
        // Só o cabeçalho: 10000 x 10000 = 100 MP, recusada antes de decodificar
        var act = () => ImageProcessor.Process(PngHeader(10_000, 10_000), Png, 0, 0, compress: false);

        act.Should().Throw<ImageProcessingException>().WithMessage("*megapixels*");
    }

    [Theory]
    [InlineData(40, 20, 0, 0, 40, 20)]
    [InlineData(40, 20, 20, 0, 20, 10)]
    [InlineData(40, 20, 0, 5, 10, 5)]
    [InlineData(40, 20, 10, 10, 10, 5)]
    [InlineData(40, 20, 400, 400, 40, 20)]
    [InlineData(40, 20, -5, -5, 40, 20)]
    [InlineData(1000, 1, 10, 0, 10, 1)]
    public void FitWithin_ShouldKeepAspectRatio_AndNeverEnlarge(int width, int height, int maxWidth, int maxHeight, int expectedWidth, int expectedHeight)
    {
        var size = ImageProcessor.FitWithin(width, height, maxWidth, maxHeight);

        size.Width.Should().Be(expectedWidth);
        size.Height.Should().Be(expectedHeight);
    }

    // Pixel da imagem gravada exibido em (x, y), conforme a especificação EXIF
    private static (int X, int Y) SourcePixel(int orientation, int x, int y) => orientation switch
    {
        1 => (x, y),
        2 => (Width - 1 - x, y),
        3 => (Width - 1 - x, Height - 1 - y),
        4 => (x, Height - 1 - y),
        5 => (y, x),
        6 => (y, Height - 1 - x),
        7 => (Width - 1 - y, Height - 1 - x),
        8 => (Width - 1 - y, x),
        _ => throw new ArgumentOutOfRangeException(nameof(orientation)),
    };

    private static SKColor ColorAt(int x, int y) => (x < Width / 2, y < Height / 2) switch
    {
        (true, true) => TopLeft,
        (false, true) => TopRight,
        (true, false) => BottomLeft,
        (false, false) => BottomRight,
    };

    private static IEnumerable<(int X, int Y)> QuadrantCenters(int width, int height)
    {
        foreach (var x in new[] { width / 4, width * 3 / 4 })
        {
            foreach (var y in new[] { height / 4, height * 3 / 4 })
            {
                yield return (x, y);
            }
        }
    }

    private static void ShouldBeClose(SKColor actual, SKColor expected, string because)
    {
        // JPEG é com perdas: tolerância folgada, ainda assim distingue as quatro cores
        Math.Abs(actual.Red - expected.Red).Should().BeLessThan(60, because);
        Math.Abs(actual.Green - expected.Green).Should().BeLessThan(60, because);
        Math.Abs(actual.Blue - expected.Blue).Should().BeLessThan(60, because);
    }

    private static byte[] EncodeQuadrants()
    {
        using var bitmap = new SKBitmap(Width, Height);
        using (var canvas = new SKCanvas(bitmap))
        {
            using var paint = new SKPaint();
            foreach (var (color, rect) in new[]
                     {
                         (TopLeft, new SKRect(0, 0, Width / 2, Height / 2)),
                         (TopRight, new SKRect(Width / 2, 0, Width, Height / 2)),
                         (BottomLeft, new SKRect(0, Height / 2, Width / 2, Height)),
                         (BottomRight, new SKRect(Width / 2, Height / 2, Width, Height)),
                     })
            {
                paint.Color = color;
                canvas.DrawRect(rect, paint);
            }
        }

        using var data = bitmap.Encode(SKEncodedImageFormat.Jpeg, 100);
        return data.ToArray();
    }

    private static byte[] EncodeNoise(int width, int height)
    {
        var random = new Random(42);
        using var bitmap = new SKBitmap(width, height);
        for (var x = 0; x < width; x++)
        {
            for (var y = 0; y < height; y++)
            {
                bitmap.SetPixel(x, y, new SKColor((byte)random.Next(256), (byte)random.Next(256), (byte)random.Next(256)));
            }
        }

        using var data = bitmap.Encode(SKEncodedImageFormat.Jpeg, 100);
        return data.ToArray();
    }

    // Insere logo após o SOI um segmento APP1 (Exif) só com a tag Orientation
    private static byte[] WithExifOrientation(byte[] jpeg, int orientation)
    {
        byte[] tiff =
        [
            0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // big-endian, IFD0 no offset 8
            0x00, 0x01,                                     // 1 entrada
            0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, SHORT, 1 valor
            0x00, (byte)orientation, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,                         // sem próximo IFD
        ];
        var payload = Encoding.ASCII.GetBytes("Exif\0\0").Concat(tiff).ToArray();
        var length = (ushort)(payload.Length + 2);

        return jpeg[..2]
            .Concat(new byte[] { 0xFF, 0xE1, (byte)(length >> 8), (byte)length })
            .Concat(payload)
            .Concat(jpeg[2..])
            .ToArray();
    }

    // PNG mínimo: IHDR com as dimensões pedidas e um IDAT vazio (os pixels
    // nunca chegam a ser decodificados)
    private static byte[] PngHeader(int width, int height)
    {
        var ihdr = new byte[13];
        BinaryPrimitives.WriteInt32BigEndian(ihdr.AsSpan(0), width);
        BinaryPrimitives.WriteInt32BigEndian(ihdr.AsSpan(4), height);
        ihdr[8] = 8; // bits por canal
        ihdr[9] = 2; // RGB

        byte[] emptyDeflate = [0x78, 0x9C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01];

        return new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }
            .Concat(Chunk("IHDR", ihdr))
            .Concat(Chunk("IDAT", emptyDeflate))
            .Concat(Chunk("IEND", []))
            .ToArray();
    }

    private static byte[] Chunk(string type, byte[] data)
    {
        var typeAndData = Encoding.ASCII.GetBytes(type).Concat(data).ToArray();
        var chunk = new byte[4 + typeAndData.Length + 4];
        BinaryPrimitives.WriteInt32BigEndian(chunk, data.Length);
        typeAndData.CopyTo(chunk, 4);
        BinaryPrimitives.WriteUInt32BigEndian(chunk.AsSpan(4 + typeAndData.Length), Crc32(typeAndData));
        return chunk;
    }

    private static uint Crc32(byte[] data)
    {
        var crc = 0xFFFFFFFFu;
        foreach (var b in data)
        {
            crc ^= b;
            for (var i = 0; i < 8; i++)
            {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320u : crc >> 1;
            }
        }

        return ~crc;
    }
}
