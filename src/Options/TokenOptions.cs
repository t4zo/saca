using Microsoft.IdentityModel.Tokens;
using System.Text;

namespace SACA.Options
{
    public class TokenOptions
    {
        public string Issuer { get; set; } = string.Empty;
        public string Audience { get; set; } = string.Empty;
        public string SecurityKey { get; set; } = string.Empty;
        public int Expiration { get; set; }
        public SymmetricSecurityKey Key => new(Encoding.ASCII.GetBytes(SecurityKey));
        public SigningCredentials SigningCredentials => new(Key, SecurityAlgorithms.HmacSha256Signature);
    }
}