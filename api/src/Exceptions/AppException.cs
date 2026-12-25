namespace SACA.Exceptions
{
    /// <summary>
    /// Erro esperado de regra de negócio. Vira ProblemDetails com o status e a
    /// mensagem (em português, para o usuário) em <see cref="AppExceptionHandler"/>.
    /// </summary>
    public abstract class AppException : Exception
    {
        protected AppException(string message) : base(message)
        {
        }

        public abstract int StatusCode { get; }
    }

    public sealed class BadRequestException : AppException
    {
        public BadRequestException(string message) : base(message)
        {
        }

        public override int StatusCode => StatusCodes.Status400BadRequest;
    }

    public sealed class UnauthorizedException : AppException
    {
        public UnauthorizedException(string message = "Usuário não identificado") : base(message)
        {
        }

        public override int StatusCode => StatusCodes.Status401Unauthorized;
    }

    /// <summary>Recurso que depende de uma configuração ausente neste servidor.</summary>
    public sealed class ServiceUnavailableException : AppException
    {
        public ServiceUnavailableException(string message) : base(message)
        {
        }

        public override int StatusCode => StatusCodes.Status503ServiceUnavailable;
    }

    public sealed class NotFoundException : AppException
    {
        public NotFoundException(string message) : base(message)
        {
        }

        public override int StatusCode => StatusCodes.Status404NotFound;
    }
}
