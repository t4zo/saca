using Amazon.Runtime;
using Amazon.S3;
using FluentAssertions;
using SACA.Options;
using SACA.Services;
using MsOptions = Microsoft.Extensions.Options.Options;

namespace SACA.Tests.Unit.Storage;

public class ImageUrlResolverTests
{
    private const string Bucket = "saca-bucket";

    [Theory]
    // Gravado a partir desta versão: só a chave
    [InlineData("dev/users/7/a.jpg", "dev/users/7/a.jpg")]
    // Gravado antes: URL absoluta da AWS, com ou sem a região no host
    [InlineData("https://saca-bucket.s3.amazonaws.com/users/7/a.jpg", "users/7/a.jpg")]
    [InlineData("https://saca-bucket.s3.sa-east-1.amazonaws.com/shared/b.png", "shared/b.png")]
    [InlineData("https://saca-bucket.s3-sa-east-1.amazonaws.com/shared/b.png", "shared/b.png")]
    // De fora do bucket: sem chave
    [InlineData("https://outro-bucket.s3.amazonaws.com/shared/b.png", null)]
    [InlineData("https://saca-bucket-2.s3.amazonaws.com/shared/b.png", null)]
    [InlineData("https://placekitten.com/200/300", null)]
    [InlineData("", null)]
    public void ToKey_ShouldUnderstandKeysAndLegacyUrls(string storedValue, string? expectedKey)
    {
        Resolver().ToKey(storedValue).Should().Be(expectedKey);
    }

    [Fact]
    public void ToKey_ShouldUnderstandUrlsOfTheConfiguredEndpoint()
    {
        var resolver = Resolver(new S3Options { BucketName = Bucket, ServiceUrl = "http://s3:9090", PublicUrl = "https://cdn.saca.test/" });

        resolver.ToKey("https://cdn.saca.test/dev/shared/a.png").Should().Be("dev/shared/a.png");
        resolver.ToKey("http://s3:9090/saca-bucket/dev/shared/a.png").Should().Be("dev/shared/a.png");
    }

    [Theory]
    [InlineData(null, null, "https://saca-bucket.s3.amazonaws.com/dev/users/7/a.jpg")]
    [InlineData("http://s3:9090/", null, "http://s3:9090/saca-bucket/dev/users/7/a.jpg")]
    [InlineData("http://s3:9090", "https://cdn.saca.test/", "https://cdn.saca.test/dev/users/7/a.jpg")]
    public void ToUrl_ShouldBuildPublicUrlFromKey(string? serviceUrl, string? publicUrl, string expected)
    {
        var resolver = Resolver(new S3Options { BucketName = Bucket, ServiceUrl = serviceUrl, PublicUrl = publicUrl });

        resolver.ToUrl("dev/users/7/a.jpg").Should().Be(expected);
    }

    [Fact]
    public void ToUrl_ShouldMoveLegacyUrlsToTheCurrentAddress()
    {
        // Pôr uma CDN na frente vale também para as imagens antigas, sem migrar dados
        var resolver = Resolver(new S3Options { BucketName = Bucket, PublicUrl = "https://cdn.saca.test" });

        resolver.ToUrl("https://saca-bucket.s3.amazonaws.com/shared/b.png").Should().Be("https://cdn.saca.test/shared/b.png");
    }

    [Fact]
    public void ToUrl_ShouldKeepExternalUrls()
    {
        Resolver().ToUrl("https://placekitten.com/200/300").Should().Be("https://placekitten.com/200/300");
    }

    [Fact]
    public void ToUrl_WithPresignedUrls_ShouldSignWithExpiration()
    {
        var options = new S3Options { BucketName = Bucket, BucketRegion = "us-east-1", PresignedUrlMinutes = 15, PublicUrl = "https://cdn.saca.test" };
        var s3 = new AmazonS3Client(new BasicAWSCredentials("chave", "segredo"), new AmazonS3Config { RegionEndpoint = Amazon.RegionEndpoint.USEast1 });

        var url = new Uri(Resolver(options, s3).ToUrl("https://saca-bucket.s3.amazonaws.com/users/7/a.jpg"));

        url.Host.Should().StartWith(Bucket).And.EndWith("amazonaws.com");
        url.AbsolutePath.Should().Be("/users/7/a.jpg");
        url.Query.Should().Contain("X-Amz-Signature=");
        int.Parse(System.Web.HttpUtility.ParseQueryString(url.Query)["X-Amz-Expires"]!).Should().BeInRange(890, 910);
    }

    private static ImageUrlResolver Resolver(S3Options? options = null, IAmazonS3? s3 = null)
    {
        return new ImageUrlResolver(
            s3 ?? new AmazonS3Client(new BasicAWSCredentials("chave", "segredo"), new AmazonS3Config { RegionEndpoint = Amazon.RegionEndpoint.USEast1 }),
            MsOptions.Create(new AWSOptions { S3 = options ?? new S3Options { BucketName = Bucket } }),
            TimeProvider.System);
    }
}
