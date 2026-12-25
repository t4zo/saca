using Amazon.S3;
using Amazon.S3.Model;
using FluentAssertions;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Logging.Abstractions;
using NSubstitute;
using NSubstitute.ExceptionExtensions;
using SACA.HealthChecks;
using SACA.Options;

namespace SACA.Tests.Unit.HealthChecks;

public class StorageHealthCheckTests
{
    private readonly IAmazonS3 _s3 = Substitute.For<IAmazonS3>();
    private readonly ManualTimeProvider _time = new();
    private readonly StorageHealthCheck _check;

    public StorageHealthCheckTests()
    {
        _s3.ListObjectsV2Async(Arg.Any<ListObjectsV2Request>(), Arg.Any<CancellationToken>()).Returns(new ListObjectsV2Response());

        var options = new AWSOptions { S3 = new S3Options { BucketName = "saca-tests" } };
        _check = new StorageHealthCheck(_s3, Microsoft.Extensions.Options.Options.Create(options), _time, NullLogger<StorageHealthCheck>.Instance);
    }

    private Task<HealthCheckResult> CheckAsync() => _check.CheckHealthAsync(new HealthCheckContext());

    private void FailWith(Exception exception) =>
        _s3.ListObjectsV2Async(Arg.Any<ListObjectsV2Request>(), Arg.Any<CancellationToken>()).ThrowsAsync(exception);

    private Task CallsToS3(int count) =>
        _s3.Received(count).ListObjectsV2Async(Arg.Is<ListObjectsV2Request>(r => r.BucketName == "saca-tests" && r.MaxKeys == 1), Arg.Any<CancellationToken>());

    [Fact]
    public async Task IsHealthy_AndReusesTheResultForFiveMinutes()
    {
        (await CheckAsync()).Status.Should().Be(HealthStatus.Healthy);
        _time.Advance(StorageHealthCheck.HealthyCacheDuration - TimeSpan.FromSeconds(1));
        await CheckAsync();
        await CallsToS3(1);

        _time.Advance(TimeSpan.FromSeconds(1));
        await CheckAsync();
        await CallsToS3(2);
    }

    // Degraded responde 200: um problema no S3 não pode derrubar o deploy
    [Fact]
    public async Task WithoutAccess_IsDegraded_AndDoesNotExposeTheReason()
    {
        FailWith(new AmazonS3Exception("The AWS Access Key Id you provided does not exist") { ErrorCode = "InvalidAccessKeyId" });

        var result = await CheckAsync();

        result.Status.Should().Be(HealthStatus.Degraded);
        result.Description.Should().Be("Sem acesso ao armazenamento de imagens");
        result.Exception.Should().BeNull();
    }

    [Fact]
    public async Task AfterAFailure_ChecksAgainIn30Seconds_AndRecovers()
    {
        FailWith(new AmazonS3Exception("falhou"));
        (await CheckAsync()).Status.Should().Be(HealthStatus.Degraded);

        _s3.ListObjectsV2Async(Arg.Any<ListObjectsV2Request>(), Arg.Any<CancellationToken>()).Returns(new ListObjectsV2Response());
        _time.Advance(StorageHealthCheck.FailureCacheDuration);

        (await CheckAsync()).Status.Should().Be(HealthStatus.Healthy);
    }

    [Fact]
    public async Task WhenS3DoesNotAnswer_GivesUpBeforeTheDeployTimeout()
    {
        _s3.ListObjectsV2Async(Arg.Any<ListObjectsV2Request>(), Arg.Any<CancellationToken>())
            .Returns(async call =>
            {
                await Task.Delay(Timeout.Infinite, call.Arg<CancellationToken>());
                return new ListObjectsV2Response();
            });

        var result = await CheckAsync().WaitAsync(TimeSpan.FromSeconds(5));

        result.Status.Should().Be(HealthStatus.Degraded);
    }

    private sealed class ManualTimeProvider : TimeProvider
    {
        private DateTimeOffset _now = new(2026, 12, 25, 12, 0, 0, TimeSpan.Zero);

        public override DateTimeOffset GetUtcNow() => _now;

        public void Advance(TimeSpan duration) => _now += duration;
    }
}
