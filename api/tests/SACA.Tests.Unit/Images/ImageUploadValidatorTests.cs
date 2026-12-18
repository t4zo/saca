using FluentAssertions;
using Microsoft.AspNetCore.Http;
using SACA.Validators;
using System.Text;

namespace SACA.Tests.Unit.Images;

public class ImageUploadValidatorTests
{
    public static TheoryData<byte[], string, string> SupportedImages => new()
    {
        { new byte[] { 0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0 }, "image/jpeg", "jpg" },
        { new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0 }, "image/png", "png" },
        { Encoding.ASCII.GetBytes("GIF89a......"), "image/gif", "gif" },
        { Encoding.ASCII.GetBytes("GIF87a......"), "image/gif", "gif" },
        { Encoding.ASCII.GetBytes("RIFF\0\0\0\0WEBPVP8 "), "image/webp", "webp" },
    };

    [Theory]
    [MemberData(nameof(SupportedImages))]
    public async Task ValidateAsync_ShouldDetectFormat_ByContent(byte[] content, string contentType, string extension)
    {
        // Nome e extensão enganosos: vale o conteúdo
        var (format, error) = await ImageUploadValidator.ValidateAsync(File(content, "arquivo.txt"));

        error.Should().BeNull();
        format.Should().Be(new DetectedImageFormat(contentType, extension));
    }

    [Fact]
    public async Task ValidateAsync_ShouldReject_HtmlDisguisedAsImage()
    {
        var (format, error) = await ImageUploadValidator.ValidateAsync(File(Encoding.UTF8.GetBytes("<html><script></script></html>"), "foto.jpg"));

        format.Should().BeNull();
        error.Should().Contain("não suportado");
    }

    [Fact]
    public async Task ValidateAsync_ShouldReject_MissingOrEmptyFile()
    {
        (await ImageUploadValidator.ValidateAsync(null)).Format.Should().BeNull();
        (await ImageUploadValidator.ValidateAsync(File([], "vazio.jpg"))).Format.Should().BeNull();
    }

    [Fact]
    public async Task ValidateAsync_ShouldReject_FilesOverTheLimit()
    {
        // O tamanho é conferido antes de ler: o conteúdo não precisa existir
        var file = new FormFile(Stream.Null, 0, ImageUploadValidator.MaxFileSizeBytes + 1, "file", "grande.jpg");

        var (format, error) = await ImageUploadValidator.ValidateAsync(file);

        format.Should().BeNull();
        error.Should().Contain("10 MB");
    }

    private static FormFile File(byte[] content, string fileName) =>
        new(new MemoryStream(content), 0, content.Length, "file", fileName);
}
