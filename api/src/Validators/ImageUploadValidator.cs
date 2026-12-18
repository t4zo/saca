namespace SACA.Validators;

/// <summary>Formato real de uma imagem enviada, detectado pelos primeiros bytes.</summary>
public record DetectedImageFormat(string ContentType, string Extension);

/// <summary>
/// Valida uploads de imagem pelo conteúdo (assinatura dos primeiros bytes), não
/// pelo nome do arquivo nem pelo Content-Type informados pelo cliente. O tipo
/// detectado é o que vai para o S3, para que um arquivo não seja servido como
/// outra coisa (ex.: HTML).
/// </summary>
public static class ImageUploadValidator
{
    public const long MaxFileSizeBytes = 10 * 1024 * 1024;

    public static async Task<(DetectedImageFormat? Format, string? Error)> ValidateAsync(IFormFile? file)
    {
        if (file is null || file.Length == 0)
        {
            return (null, "Arquivo de imagem não informado");
        }

        if (file.Length > MaxFileSizeBytes)
        {
            return (null, $"Imagem maior que o limite de {MaxFileSizeBytes / (1024 * 1024)} MB");
        }

        var header = new byte[12];
        await using var stream = file.OpenReadStream();
        var read = 0;
        int count;
        while (read < header.Length && (count = await stream.ReadAsync(header.AsMemory(read))) > 0)
        {
            read += count;
        }

        var format = Detect(header.AsSpan(0, read));
        return format is null
            ? (null, "Formato de imagem não suportado (use JPEG, PNG, GIF ou WebP)")
            : (format, null);
    }

    private static readonly byte[] Gif87a = System.Text.Encoding.ASCII.GetBytes("GIF87a");
    private static readonly byte[] Gif89a = System.Text.Encoding.ASCII.GetBytes("GIF89a");
    private static readonly byte[] Riff = System.Text.Encoding.ASCII.GetBytes("RIFF");
    private static readonly byte[] Webp = System.Text.Encoding.ASCII.GetBytes("WEBP");

    private static DetectedImageFormat? Detect(ReadOnlySpan<byte> header)
    {
        if (header.StartsWith(new byte[] { 0xFF, 0xD8, 0xFF }))
        {
            return new DetectedImageFormat("image/jpeg", "jpg");
        }

        if (header.StartsWith(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }))
        {
            return new DetectedImageFormat("image/png", "png");
        }

        if (header.StartsWith(Gif87a) || header.StartsWith(Gif89a))
        {
            return new DetectedImageFormat("image/gif", "gif");
        }

        if (header.Length >= 12 && header[..4].SequenceEqual(Riff) && header[8..12].SequenceEqual(Webp))
        {
            return new DetectedImageFormat("image/webp", "webp");
        }

        return null;
    }
}
