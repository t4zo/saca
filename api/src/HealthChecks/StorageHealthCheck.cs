using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;
using SACA.Options;

namespace SACA.HealthChecks;

/// <summary>
/// Confere se a API ainda acessa o bucket (chave trocada, vencida ou sem
/// permissão, S3 fora do ar). Sem o S3 a prancha continua funcionando e só o envio
/// de fotos falha: por isso o resultado é Degraded, que responde 200 e não derruba
/// o deploy, e não Unhealthy. O workflow saude.yml avisa quando isso acontece.
/// </summary>
public class StorageHealthCheck : IHealthCheck
{
    // O /health é público: o resultado é guardado para que consultas seguidas não
    // virem uma chamada (paga) ao S3 cada uma
    public static readonly TimeSpan HealthyCacheDuration = TimeSpan.FromMinutes(5);
    public static readonly TimeSpan FailureCacheDuration = TimeSpan.FromSeconds(30);

    // Menor que os 5 s que o deploy espera pelo /health
    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(3);

    private readonly IAmazonS3 _s3;
    private readonly string _bucketName;
    private readonly TimeProvider _timeProvider;
    private readonly ILogger<StorageHealthCheck> _logger;
    private readonly SemaphoreSlim _lock = new(1, 1);

    private HealthCheckResult _lastResult;
    private DateTimeOffset _validUntil = DateTimeOffset.MinValue;

    public StorageHealthCheck(IAmazonS3 s3, IOptions<AWSOptions> options, TimeProvider timeProvider, ILogger<StorageHealthCheck> logger)
    {
        _s3 = s3;
        _bucketName = options.Value.S3.BucketName;
        _timeProvider = timeProvider;
        _logger = logger;
    }

    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        await _lock.WaitAsync(cancellationToken);
        try
        {
            if (_timeProvider.GetUtcNow() < _validUntil)
            {
                return _lastResult;
            }

            _lastResult = await QueryAsync(cancellationToken);
            _validUntil = _timeProvider.GetUtcNow()
                + (_lastResult.Status == HealthStatus.Healthy ? HealthyCacheDuration : FailureCacheDuration);
            return _lastResult;
        }
        finally
        {
            _lock.Release();
        }
    }

    private async Task<HealthCheckResult> QueryAsync(CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(Timeout);

        try
        {
            await _s3.ListObjectsV2Async(new ListObjectsV2Request { BucketName = _bucketName, MaxKeys = 1 }, timeout.Token);
            return HealthCheckResult.Healthy();
        }
        catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
        {
            // O motivo (ex.: InvalidAccessKeyId) vai só para o log, não para a resposta pública
            _logger.LogError(exception, "Sem acesso ao bucket {Bucket}: o envio de fotos vai falhar", _bucketName);
            return HealthCheckResult.Degraded("Sem acesso ao armazenamento de imagens");
        }
    }
}
