namespace SACA.Entities.Responses
{
    /// <summary>
    /// Usuário como sai na API: nunca a entidade do Identity, que tem hash de senha.
    /// Os campos de token só vêm no login, no cadastro e no refresh.
    /// </summary>
    public record UserResponse(
        int Id,
        string? Username,
        string? Email,
        IReadOnlyList<string> Roles,
        string? Token = null,
        DateTimeOffset? TokenExpiresAt = null,
        string? RefreshToken = null,
        DateTimeOffset? RefreshTokenExpiresAt = null);
}
