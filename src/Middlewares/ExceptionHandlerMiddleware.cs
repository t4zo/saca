using SACA.Exceptions;
using System.Net;

namespace SACA.Middlewares
{
    public class ExceptionHandlerMiddleware : IMiddleware
    {
        public async Task InvokeAsync(HttpContext context, RequestDelegate next)
        {
            try
            {
                await next(context);
            }
            catch (ImageNotFoundException e)
            {
                context.Response.StatusCode = (int)HttpStatusCode.NotFound;
                await context.Response.WriteAsync(e.Message);
            }
            // Demais exceções seguem para o ProblemDetails: 500 genérico em
            // produção, em vez de 400 com a mensagem interna da exceção
        }
    }
}