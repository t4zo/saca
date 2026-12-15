using Amazon.S3;
using Amazon.S3.Model;
using FluentAssertions;
using Microsoft.Extensions.Logging.Abstractions;
using NSubstitute;
using SACA.Options;
using SACA.Services;
using SACA.Validators;
using MsOptions = Microsoft.Extensions.Options.Options;

namespace SACA.Tests.Unit.Storage;

// Fora de produção (ASPNETCORE_ENVIRONMENT diferente de "Production") as
// chaves ficam sob dev/, como nos testes
public class S3ServiceTests
{
    private const string Bucket = "saca-bucket";

    private readonly IAmazonS3 _s3 = Substitute.For<IAmazonS3>();

    [Fact]
    public async Task UploadUserFileAsync_ShouldStoreUnderUserFolder_AndReturnAwsUrl()
    {
        PutObjectRequest? sent = null;
        _s3.PutObjectAsync(Arg.Do<PutObjectRequest>(r => sent = r), Arg.Any<CancellationToken>()).Returns(new PutObjectResponse());

        var url = await Service().UploadUserFileAsync([1, 2, 3], "7", new DetectedImageFormat("image/png", "png"), "Foto de São Paulo.png");

        sent!.Key.Should().MatchRegex(@"^dev/users/7/[0-9a-f-]{36}\.png$");
        sent.ContentType.Should().Be("image/png");
        // Metadados viram cabeçalhos HTTP: acentos e espaços vão escapados
        sent.Metadata["originalname"].Should().Be("Foto%20de%20S%C3%A3o%20Paulo.png");
        url.Should().Be($"https://{Bucket}.s3.amazonaws.com/{sent.Key}");
    }

    [Fact]
    public async Task UploadCommonFileAsync_WithServiceUrl_ShouldReturnPathStyleUrl()
    {
        PutObjectRequest? sent = null;
        _s3.PutObjectAsync(Arg.Do<PutObjectRequest>(r => sent = r), Arg.Any<CancellationToken>()).Returns(new PutObjectResponse());

        var url = await Service(serviceUrl: "http://s3:9090/").UploadCommonFileAsync([1], new DetectedImageFormat("image/jpeg", "jpg"), "a.jpg");

        sent!.Key.Should().StartWith("dev/shared/");
        url.Should().Be($"http://s3:9090/{Bucket}/{sent.Key}");
    }

    [Fact]
    public async Task UploadAsync_ShouldPropagateStorageErrors()
    {
        _s3.PutObjectAsync(Arg.Any<PutObjectRequest>(), Arg.Any<CancellationToken>()).Returns<PutObjectResponse>(_ => throw new AmazonS3Exception("fora do ar"));

        var act = () => Service().UploadUserFileAsync([1], "7", new DetectedImageFormat("image/png", "png"), "a.png");

        await act.Should().ThrowAsync<AmazonS3Exception>();
    }

    [Theory]
    [InlineData(null, "https://saca-bucket.s3.amazonaws.com/users/7/a.jpg", "users/7/a.jpg")]
    [InlineData(null, "https://outro-bucket.s3.amazonaws.com/dev/shared/b.png", "dev/shared/b.png")]
    [InlineData("http://s3:9090", "http://s3:9090/saca-bucket/dev/users/7/c.jpg", "dev/users/7/c.jpg")]
    public async Task RemoveFileAsync_ShouldDeleteKeyFromUrl(string? serviceUrl, string url, string expectedKey)
    {
        await Service(serviceUrl).RemoveFileAsync(url);

        await _s3.Received(1).DeleteObjectAsync(Bucket, expectedKey, Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task RemoveFileAsync_ShouldIgnoreUrlsOutsideTheBucket()
    {
        await Service().RemoveFileAsync("https://placekitten.com/200/300");

        await _s3.DidNotReceiveWithAnyArgs().DeleteObjectAsync(default!, default!, default);
    }

    [Fact]
    public async Task RemoveFileAsync_ShouldSwallowStorageErrors()
    {
        _s3.DeleteObjectAsync(Arg.Any<string>(), Arg.Any<string>(), Arg.Any<CancellationToken>())
            .Returns<DeleteObjectResponse>(_ => throw new AmazonS3Exception("fora do ar"));

        var act = () => Service().RemoveFileAsync($"https://{Bucket}.s3.amazonaws.com/users/7/a.jpg");

        await act.Should().NotThrowAsync();
    }

    [Fact]
    public async Task RemoveFolderAsync_ShouldPageThroughObjects_AndDeleteInBatches()
    {
        var prefixes = new List<string>();
        _s3.ListObjectsV2Async(Arg.Do<ListObjectsV2Request>(r => prefixes.Add(r.Prefix)), Arg.Any<CancellationToken>())
            .Returns(
                new ListObjectsV2Response { S3Objects = [new S3Object { Key = "dev/users/7/a.jpg" }, new S3Object { Key = "dev/users/7/b.jpg" }], IsTruncated = true, NextContinuationToken = "pagina-2" },
                new ListObjectsV2Response { S3Objects = [new S3Object { Key = "dev/users/7/c.jpg" }], IsTruncated = false });
        var batches = new List<List<string>>();
        _s3.DeleteObjectsAsync(Arg.Do<DeleteObjectsRequest>(r => batches.Add(r.Objects.Select(o => o.Key).ToList())), Arg.Any<CancellationToken>())
            .Returns(new DeleteObjectsResponse());

        await Service().RemoveFolderAsync("7");

        prefixes.Should().AllBe("dev/users/7/");
        batches.Should().BeEquivalentTo(new[]
        {
            new List<string> { "dev/users/7/a.jpg", "dev/users/7/b.jpg" },
            new List<string> { "dev/users/7/c.jpg" },
        }, options => options.WithStrictOrdering());
    }

    [Fact]
    public async Task RemoveFolderAsync_ShouldHandleEmptyFolder()
    {
        // AWS SDK v4: lista vazia vem como null
        _s3.ListObjectsV2Async(Arg.Any<ListObjectsV2Request>(), Arg.Any<CancellationToken>())
            .Returns(new ListObjectsV2Response { S3Objects = null, IsTruncated = false });

        await Service().RemoveFolderAsync("7");

        await _s3.DidNotReceiveWithAnyArgs().DeleteObjectsAsync(default!, default);
    }

    private S3Service Service(string? serviceUrl = null) => new(
        NullLogger<S3Service>.Instance,
        _s3,
        MsOptions.Create(new AWSOptions { S3 = new S3Options { BucketName = Bucket, ServiceUrl = serviceUrl } }));
}
