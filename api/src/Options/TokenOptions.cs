using Microsoft.IdentityModel.Tokens;
using System.Text;

namespace SACA.Options
{
    public class TokenOptions
    {
        public string Issuer { get; set; } = string.Empty;
        public string Audience { get; set; } = string.Empty;
        public string SecurityKey { get; set; } = string.Empty;
        /// <summary>Validade do access token (JWT), em horas.</summary>
        public int Expiration { get; set; }

        /// <summary>Validade do refresh token com "lembrar de mim", em dias.</summary>
        public int RefreshExpirationDays { get; set; } = 30;

        /// <summary>Validade do refresh token sem "lembrar de mim", em horas.</summary>
        public int SessionRefreshExpirationHours { get; set; } = 12;

        /// <summary>
        /// Por quantos segundos um refresh token recém-trocado ainda é recusado sem
        /// derrubar a sessão: abas ou requisições simultâneas que renovam ao mesmo
        /// tempo não deslogam o usuário. Depois disso, reapresentá-lo é tratado
        /// como vazamento e revoga a sessão inteira.
        /// </summary>
        public int RefreshReuseGraceSeconds { get; set; } = 30;

        public SymmetricSecurityKey Key => new(Encoding.ASCII.GetBytes(SecurityKey));
        public SigningCredentials SigningCredentials => new(Key, SecurityAlgorithms.HmacSha256Signature);
    }
}