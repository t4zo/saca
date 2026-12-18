using SACA.Entities;
using SACA.Entities.Identity;

namespace SACA.Interfaces
{
    public record AccessToken(string Value, DateTimeOffset ExpiresAt);

    /// <summary>Refresh token emitido: o valor só existe aqui; o banco guarda o hash.</summary>
    public record IssuedRefreshToken(string Value, RefreshToken Entity);

    public interface ITokenService
    {
        AccessToken CreateAccessToken(ApplicationUser user, IEnumerable<string> roles, string? securityStamp);

        /// <summary>Cria o refresh token (sem gravar). Sem família, inicia uma sessão nova.</summary>
        IssuedRefreshToken CreateRefreshToken(int userId, bool remember, Guid? familyId = null);

        string HashRefreshToken(string value);
    }
}
