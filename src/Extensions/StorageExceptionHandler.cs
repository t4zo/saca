using Amazon.Runtime;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Mvc;

namespace SACA.Extensions
{
    /// <summary>
    /// Falha ao gravar no S3 vira 502, sem salvar a imagem no banco. Antes o erro
    /// era engolido e a imagem ficava salva com URL vazia, respondendo 200.
    /// </summary>
    public class StorageExceptionHandler : Microsoft.AspNetCore.Diagnostics.IExceptionHandler
    {
        private readonly IProblemDetailsService _problemDetailsService;
        private readonly ILogger<StorageExceptionHandler> _logger;

        public StorageExceptionHandler(IProblemDetailsService problemDetailsService, ILogger<StorageExceptionHandler> logger)
        {
            _problemDetailsService = problemDetailsService;
            _logger = logger;
        }

        public async ValueTask<bool> TryHandleAsync(HttpContext httpContext, Exception exception, CancellationToken cancellationToken)
        {
            if (exception is not (AmazonServiceException or AmazonClientException or HttpRequestException))
            {
                return false;
            }

            _logger.LogError(exception, "Falha ao acessar o armazenamento de arquivos");

            httpContext.Response.StatusCode = StatusCodes.Status502BadGateway;
            return await _problemDetailsService.TryWriteAsync(new ProblemDetailsContext
            {
                HttpContext = httpContext,
                Exception = exception,
                ProblemDetails = new ProblemDetails
                {
                    Status = StatusCodes.Status502BadGateway,
                    Title = "Falha no armazenamento de arquivos",
                    Detail = "Não foi possível salvar o arquivo. Tente novamente em instantes.",
                },
            });
        }
    }
}
