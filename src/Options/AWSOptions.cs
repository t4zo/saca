namespace SACA.Options
{
    public class AWSOptions
    {
        public string AwsAccessKeyId { get; set; } = string.Empty;
        public string AwsSecretAccessKey { get; set; } = string.Empty;
        public S3Options S3 { get; set; } = new();
    }
}
