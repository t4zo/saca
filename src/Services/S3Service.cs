using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Options;
using SACA.Extensions;
using SACA.Interfaces;
using SACA.Options;
using SACA.Validators;

namespace SACA.Services
{
    public class S3Service : IS3Service
    {
        private const string LegacyUrlMarker = ".s3.amazonaws.com/";

        private readonly ILogger<S3Service> _logger;
        private readonly IAmazonS3 _s3;
        private readonly S3Options _options;
        private readonly string _prefix;

        public S3Service(ILogger<S3Service> logger, IAmazonS3 s3, IOptions<AWSOptions> awsOptions)
        {
            _logger = logger;
            _s3 = s3;
            _options = awsOptions.Value.S3;
            // Fora de produção tudo fica em dev/, inclusive o que é listado e apagado.
            // Mesma regra de antes (variável definida como "Production"), para que os
            // arquivos já gravados continuem sob o mesmo prefixo
            _prefix = Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT") == "Production" ? string.Empty : "dev/";
        }

        public Task<string> UploadCommonFileAsync(byte[] content, DetectedImageFormat format, string originalName)
        {
            return UploadAsync($"{_prefix}shared/{Guid.NewGuid()}.{format.Extension}", content, format, originalName);
        }

        public Task<string> UploadUserFileAsync(byte[] content, string userId, DetectedImageFormat format, string originalName)
        {
            return UploadAsync($"{_prefix}users/{userId}/{Guid.NewGuid()}.{format.Extension}", content, format, originalName);
        }

        public Task<string> UploadCommonSeedFileAsync(string base64Png, string keyName)
        {
            var name = keyName.Replace(" ", "-").ToLowerInvariant().RemoveAccent();
            return UploadAsync($"{_prefix}shared/{name}.png", Convert.FromBase64String(base64Png),
                new DetectedImageFormat("image/png", "png"), keyName);
        }

        public async Task RemoveFileAsync(string url)
        {
            var key = KeyFromUrl(url);
            if (key is null)
            {
                _logger.LogWarning("URL {Url} não pertence ao bucket; nada a remover", url);
                return;
            }

            try
            {
                await _s3.DeleteObjectAsync(_options.BucketName, key);
            }
            catch (Exception e) when (e is AmazonS3Exception or HttpRequestException)
            {
                _logger.LogWarning(e, "Não foi possível remover {Key} do S3; o arquivo ficou órfão", key);
            }
        }

        public async Task RemoveFolderAsync(string userId)
        {
            var request = new ListObjectsV2Request { BucketName = _options.BucketName, Prefix = $"{_prefix}users/{userId}/" };

            try
            {
                // Paginado: cada página traz no máximo 1000 objetos, apagados num só pedido
                ListObjectsV2Response page;
                do
                {
                    page = await _s3.ListObjectsV2Async(request);

                    // AWS SDK v4: listas vazias vêm como null
                    var keys = page.S3Objects?.Select(o => new KeyVersion { Key = o.Key }).ToList();
                    if (keys is { Count: > 0 })
                    {
                        var result = await _s3.DeleteObjectsAsync(new DeleteObjectsRequest { BucketName = _options.BucketName, Objects = keys });
                        foreach (var error in result.DeleteErrors ?? new List<DeleteError>())
                        {
                            _logger.LogWarning("Não foi possível remover {Key} do S3: {Code}", error.Key, error.Code);
                        }
                    }

                    request.ContinuationToken = page.NextContinuationToken;
                } while (page.IsTruncated == true);
            }
            catch (Exception e) when (e is AmazonS3Exception or HttpRequestException)
            {
                _logger.LogWarning(e, "Não foi possível remover os arquivos do usuário {UserId} do S3", userId);
            }
        }

        private async Task<string> UploadAsync(string key, byte[] content, DetectedImageFormat format, string originalName)
        {
            using var stream = new MemoryStream(content, writable: false);
            var request = new PutObjectRequest
            {
                BucketName = _options.BucketName,
                Key = key,
                ContentType = format.ContentType,
                InputStream = stream,
            };
            // Metadados viram cabeçalhos HTTP: nomes com acento ou espaço quebrariam o envio
            request.Metadata["originalname"] = Uri.EscapeDataString(originalName ?? string.Empty);
            request.Metadata["extension"] = format.Extension;

            await _s3.PutObjectAsync(request);

            return $"{PublicBaseUrl}/{key}";
        }

        private string PublicBaseUrl =>
            !string.IsNullOrWhiteSpace(_options.PublicUrl) ? _options.PublicUrl.TrimEnd('/')
            : !string.IsNullOrWhiteSpace(_options.ServiceUrl) ? $"{_options.ServiceUrl.TrimEnd('/')}/{_options.BucketName}"
            : $"https://{_options.BucketName}.s3.amazonaws.com";

        private string? KeyFromUrl(string? url)
        {
            if (string.IsNullOrEmpty(url))
            {
                return null;
            }

            if (url.StartsWith(PublicBaseUrl + "/", StringComparison.Ordinal))
            {
                return url[(PublicBaseUrl.Length + 1)..];
            }

            // URLs gravadas antes, sempre no formato virtual-hosted da AWS
            var index = url.IndexOf(LegacyUrlMarker, StringComparison.Ordinal);
            return index >= 0 ? url[(index + LegacyUrlMarker.Length)..] : null;
        }
    }
}
