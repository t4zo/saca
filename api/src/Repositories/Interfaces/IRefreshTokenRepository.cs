using SACA.Entities;

namespace SACA.Repositories.Interfaces
{
    public interface IRefreshTokenRepository
    {
        Task<RefreshToken?> GetByHashAsync(string tokenHash);
        void Add(RefreshToken refreshToken);

        /// <summary>
        /// Revoga o token só se ainda estiver ativo. Falso quando outra requisição
        /// já o usou: é o que detecta o reuso, mesmo em requisições simultâneas.
        /// </summary>
        Task<bool> TryRevokeAsync(int id, DateTimeOffset now);

        Task RevokeFamilyAsync(Guid familyId, DateTimeOffset now);

        /// <summary>Encerra todas as sessões do usuário (troca de senha).</summary>
        Task RevokeAllAsync(int userId, DateTimeOffset now);

        Task RemoveExpiredAsync(int userId, DateTimeOffset now);
    }
}
