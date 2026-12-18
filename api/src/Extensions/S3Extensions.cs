using Amazon;
using Amazon.Runtime;
using Amazon.S3;
using Microsoft.Extensions.Options;
using SACA.Interfaces;
using SACA.Options;
using SACA.Services;

namespace SACA.Extensions
{
    public static class S3Extensions
    {
        public static IServiceCollection AddS3(this IServiceCollection services)
        {
            // Um único cliente para a aplicação inteira, como a AWS recomenda
            services.AddSingleton<IAmazonS3>(serviceProvider =>
            {
                var options = serviceProvider.GetRequiredService<IOptions<AWSOptions>>().Value;
                var region = string.IsNullOrWhiteSpace(options.S3.BucketRegion) ? "us-east-1" : options.S3.BucketRegion;

                var config = new AmazonS3Config();
                if (string.IsNullOrWhiteSpace(options.S3.ServiceUrl))
                {
                    // Antes só us-east-1 era reconhecida; qualquer outra região virava null
                    config.RegionEndpoint = RegionEndpoint.GetBySystemName(region);
                }
                else
                {
                    config.ServiceURL = options.S3.ServiceUrl;
                    config.AuthenticationRegion = region;
                    config.ForcePathStyle = true;
                }

                return new AmazonS3Client(new BasicAWSCredentials(options.AwsAccessKeyId, options.AwsSecretAccessKey), config);
            });

            services.AddSingleton<IImageUrlResolver, ImageUrlResolver>();

            return services;
        }
    }
}
