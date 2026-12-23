namespace SACA.Options
{
    public class S3Options
    {
        public string? BucketRegion { get; set; }
        public string BucketName { get; set; } = string.Empty;

        /// <summary>
        /// Endpoint de um serviço compatível com S3 (ex.: MinIO em desenvolvimento e
        /// nos testes). Vazio usa a AWS na região de <see cref="BucketRegion"/>.
        /// </summary>
        public string? ServiceUrl { get; set; }

        /// <summary>
        /// Endereço público dos arquivos, quando difere do endpoint usado pela API
        /// (ex.: no docker compose a API fala com http://s3:9090, o navegador com
        /// localhost). Vazio: derivado de <see cref="ServiceUrl"/> ou da AWS.
        /// </summary>
        public string? PublicUrl { get; set; }

        /// <summary>
        /// Maior que zero: as imagens saem como URLs pré-assinadas, válidas por
        /// esse número de minutos (máximo 7 dias), e o bucket pode ser privado.
        /// Nesse modo o endereço é o do S3, e <see cref="PublicUrl"/> não é usado.
        /// Zero (padrão): URLs públicas.
        /// </summary>
        public int PresignedUrlMinutes { get; set; }
    }
}
