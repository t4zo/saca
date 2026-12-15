namespace SACA.Entities.Responses
{
    /// <summary>Usuário como sai na API: nunca a entidade do Identity, que tem hash de senha.</summary>
    public record UserResponse(int Id, string? Username, string? Email, IReadOnlyList<string> Roles, string? Token = null);
}
