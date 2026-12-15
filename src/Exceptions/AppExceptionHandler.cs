using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.WebUtilities;

namespace SACA.Exceptions
{
    public class AppExceptionHandler : Microsoft.AspNetCore.Diagnostics.IExceptionHandler
    {
        private readonly IProblemDetailsService _problemDetailsService;

        public AppExceptionHandler(IProblemDetailsService problemDetailsService)
        {
            _problemDetailsService = problemDetailsService;
        }

        public async ValueTask<bool> TryHandleAsync(HttpContext httpContext, Exception exception, CancellationToken cancellationToken)
        {
            if (exception is not AppException appException)
            {
                return false;
            }

            httpContext.Response.StatusCode = appException.StatusCode;
            return await _problemDetailsService.TryWriteAsync(new ProblemDetailsContext
            {
                HttpContext = httpContext,
                Exception = exception,
                ProblemDetails = new ProblemDetails
                {
                    Status = appException.StatusCode,
                    Title = ReasonPhrases.GetReasonPhrase(appException.StatusCode),
                    Detail = appException.Message,
                },
            });
        }
    }
}
