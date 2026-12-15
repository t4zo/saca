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
    }
}
