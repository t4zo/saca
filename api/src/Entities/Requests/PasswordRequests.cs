namespace SACA.Entities.Requests
{
    public record ChangePasswordRequest
    {
        public string CurrentPassword { get; init; } = string.Empty;
        public string NewPassword { get; init; } = string.Empty;

        /// <summary>Opcional: refresh token da sessão atual, para a sessão nova manter o "lembrar de mim".</summary>
        public string? RefreshToken { get; init; }
    }

    public record ForgotPasswordRequest
    {
        public string Email { get; init; } = string.Empty;
    }

    public record ResetPasswordRequest
    {
        public string Email { get; init; } = string.Empty;

        /// <summary>Código recebido por e-mail. Aceita minúsculas, espaços e com ou sem o hífen.</summary>
        public string Code { get; init; } = string.Empty;

        public string NewPassword { get; init; } = string.Empty;
        public bool Remember { get; init; }
    }
}
