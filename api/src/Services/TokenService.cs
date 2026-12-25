using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using SACA.Entities;
using SACA.Entities.Identity;
using SACA.Interfaces;
using SACA.Options;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;

namespace SACA.Services
{
    public class TokenService : ITokenService
    {
        private readonly SACA.Options.TokenOptions _tokenOptions;
        private readonly string _securityStampClaimType;
        private readonly TimeProvider _timeProvider;

        public TokenService(IOptionsSnapshot<AppOptions> appOptions, IOptions<IdentityOptions> identityOptions, TimeProvider timeProvider)
        {
            _tokenOptions = appOptions.Value.Token;
            _securityStampClaimType = identityOptions.Value.ClaimsIdentity.SecurityStampClaimType;
            _timeProvider = timeProvider;
        }

        public AccessToken CreateAccessToken(ApplicationUser user, IEnumerable<string> roles, string? securityStamp)
        {
            var now = _timeProvider.GetUtcNow();
            var expiresAt = now.AddHours(_tokenOptions.Expiration);

            var claims = new List<Claim>
            {
                new(ClaimTypes.Name, user.DisplayName ?? string.Empty),
                new(ClaimTypes.NameIdentifier, user.Id.ToString()),
            };
            claims.AddRange(roles.Select(role => new Claim(ClaimTypes.Role, role)));

            // Conferido a cada requisição: muda quando a senha muda e o usuário
            // removido não tem mais stamp, o que invalida os tokens já emitidos
            if (securityStamp is not null)
            {
                claims.Add(new Claim(_securityStampClaimType, securityStamp));
            }

            var tokenHandler = new JwtSecurityTokenHandler();
            var securityToken = tokenHandler.CreateToken(new SecurityTokenDescriptor
            {
                Subject = new ClaimsIdentity(claims),
                Issuer = _tokenOptions.Issuer,
                Audience = _tokenOptions.Audience,
                IssuedAt = now.UtcDateTime,
                NotBefore = now.UtcDateTime,
                Expires = expiresAt.UtcDateTime,
                SigningCredentials = _tokenOptions.SigningCredentials,
            });

            return new AccessToken(tokenHandler.WriteToken(securityToken), expiresAt);
        }

        public IssuedRefreshToken CreateRefreshToken(int userId, bool remember, Guid? familyId = null)
        {
            var now = _timeProvider.GetUtcNow();
            var value = Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(32));

            var entity = new RefreshToken
            {
                UserId = userId,
                TokenHash = HashRefreshToken(value),
                FamilyId = familyId ?? Guid.NewGuid(),
                Remember = remember,
                CreatedAt = now,
                ExpiresAt = remember
                    ? now.AddDays(_tokenOptions.RefreshExpirationDays)
                    : now.AddHours(_tokenOptions.SessionRefreshExpirationHours),
            };

            return new IssuedRefreshToken(value, entity);
        }

        public string HashRefreshToken(string value)
        {
            return Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(value)));
        }
    }
}
