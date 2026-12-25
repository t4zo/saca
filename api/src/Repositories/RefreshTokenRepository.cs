using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Entities;
using SACA.Repositories.Interfaces;

namespace SACA.Repositories
{
    public class RefreshTokenRepository : IRefreshTokenRepository
    {
        private readonly ApplicationDbContext _context;

        public RefreshTokenRepository(ApplicationDbContext context)
        {
            _context = context;
        }

        public Task<RefreshToken?> GetByHashAsync(string tokenHash)
        {
            return _context.RefreshTokens.AsNoTracking().SingleOrDefaultAsync(token => token.TokenHash == tokenHash);
        }

        public void Add(RefreshToken refreshToken)
        {
            _context.RefreshTokens.Add(refreshToken);
        }

        public async Task<bool> TryRevokeAsync(int id, DateTimeOffset now)
        {
            var updated = await _context.RefreshTokens
                .Where(token => token.Id == id && token.RevokedAt == null)
                .ExecuteUpdateAsync(setters => setters.SetProperty(token => token.RevokedAt, now));

            return updated == 1;
        }

        public Task RevokeFamilyAsync(Guid familyId, DateTimeOffset now)
        {
            return _context.RefreshTokens
                .Where(token => token.FamilyId == familyId && token.RevokedAt == null)
                .ExecuteUpdateAsync(setters => setters.SetProperty(token => token.RevokedAt, now));
        }

        public Task RevokeAllAsync(int userId, DateTimeOffset now)
        {
            return _context.RefreshTokens
                .Where(token => token.UserId == userId && token.RevokedAt == null)
                .ExecuteUpdateAsync(setters => setters.SetProperty(token => token.RevokedAt, now));
        }

        public Task RemoveExpiredAsync(int userId, DateTimeOffset now)
        {
            return _context.RefreshTokens
                .Where(token => token.UserId == userId && token.ExpiresAt <= now)
                .ExecuteDeleteAsync();
        }
    }
}
