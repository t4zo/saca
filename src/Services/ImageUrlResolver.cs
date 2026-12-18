using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Options;
using SACA.Interfaces;
using SACA.Options;

namespace SACA.Services
{
    /// <summary>
    /// O banco guarda a chave do objeto, e a URL é montada na leitura: trocar de
    /// domínio, pôr uma CDN na frente (PublicUrl) ou passar a usar URLs
    /// pré-assinadas com o bucket privado (PresignedUrlMinutes) não exige migrar
    /// dados. Imagens gravadas antes guardam a URL absoluta da AWS; as que são
    /// deste bucket passam a sair pelo endereço atual.
    /// </summary>
    public class ImageUrlResolver : IImageUrlResolver
    {
        private readonly IAmazonS3 _s3;
        private readonly TimeProvider _timeProvider;
        private readonly S3Options _options;
        private readonly string _publicBaseUrl;
        private readonly bool _usesPlainHttp;

        public ImageUrlResolver(IAmazonS3 s3, IOptions<AWSOptions> awsOptions, TimeProvider timeProvider)
        {
            _s3 = s3;
            _timeProvider = timeProvider;
            _options = awsOptions.Value.S3;
            _publicBaseUrl = PublicBaseUrl(_options);
            _usesPlainHttp = _options.ServiceUrl?.StartsWith("http://", StringComparison.OrdinalIgnoreCase) == true;
        }

        public string? ToKey(string? storedValue)
        {
            if (string.IsNullOrWhiteSpace(storedValue))
            {
                return null;
            }

            if (!Uri.TryCreate(storedValue, UriKind.Absolute, out var uri) || (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps))
            {
                return storedValue.TrimStart('/');
            }

            if (storedValue.StartsWith(_publicBaseUrl + "/", StringComparison.Ordinal))
            {
                return storedValue[(_publicBaseUrl.Length + 1)..];
            }

            if (!string.IsNullOrWhiteSpace(_options.ServiceUrl))
            {
                var pathStyleBase = $"{_options.ServiceUrl.TrimEnd('/')}/{_options.BucketName}/";
                if (storedValue.StartsWith(pathStyleBase, StringComparison.Ordinal))
                {
                    return storedValue[pathStyleBase.Length..];
                }
            }

            // Formato gravado antes: https://{bucket}.s3.amazonaws.com/{chave}, ou
            // com a região no host. Só deste bucket: URL de outro bucket é externa.
            // A chave sai como está, sem decodificar: as URLs eram montadas por
            // concatenação, e assim a URL antiga e a nova apontam para o mesmo objeto
            if (!IsLegacyAwsHostOfBucket(uri.Host))
            {
                return null;
            }

            var pathStart = storedValue.IndexOf('/', storedValue.IndexOf("//", StringComparison.Ordinal) + 2);
            return pathStart < 0 ? null : storedValue[(pathStart + 1)..];
        }

        public string ToUrl(string storedValue)
        {
            var key = ToKey(storedValue);
            if (key is null)
            {
                return storedValue;
            }

            if (_options.PresignedUrlMinutes > 0)
            {
                return _s3.GetPreSignedURL(new GetPreSignedUrlRequest
                {
                    BucketName = _options.BucketName,
                    Key = key,
                    Verb = HttpVerb.GET,
                    Expires = _timeProvider.GetUtcNow().AddMinutes(_options.PresignedUrlMinutes).UtcDateTime,
                    // O SDK assina com https por padrão, mesmo num endpoint http (MinIO, s3mock)
                    Protocol = _usesPlainHttp ? Protocol.HTTP : Protocol.HTTPS,
                });
            }

            return $"{_publicBaseUrl}/{key}";
        }

        private bool IsLegacyAwsHostOfBucket(string host)
        {
            var prefix = $"{_options.BucketName}.s3";
            return host.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)
                && host.EndsWith(".amazonaws.com", StringComparison.OrdinalIgnoreCase)
                && host.Length > prefix.Length
                && host[prefix.Length] is '.' or '-';
        }

        private static string PublicBaseUrl(S3Options options)
        {
            return !string.IsNullOrWhiteSpace(options.PublicUrl) ? options.PublicUrl.TrimEnd('/')
                : !string.IsNullOrWhiteSpace(options.ServiceUrl) ? $"{options.ServiceUrl.TrimEnd('/')}/{options.BucketName}"
                : $"https://{options.BucketName}.s3.amazonaws.com";
        }
    }
}
