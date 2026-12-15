using SACA.Entities.Identity;

namespace SACA.Entities
{
    /// <summary>
    /// Refresh token de uma sessão. Só o hash (SHA-256) é gravado: quem lê o banco
    /// não consegue usar os tokens. Cada uso gera um token novo da mesma família
    /// (rotação); reusar um token já trocado revoga a família inteira, porque
    /// indica que ele vazou.
    /// </summary>
    public class RefreshToken
    {
        public int Id { get; set; }

        public int UserId { get; set; }
        public ApplicationUser? User { get; set; }

        public string TokenHash { get; set; } = string.Empty;
        public Guid FamilyId { get; set; }

        /// <summary>"Lembrar de mim": define a duração do token e passa para os próximos da família.</summary>
        public bool Remember { get; set; }

        public DateTimeOffset CreatedAt { get; set; }
        public DateTimeOffset ExpiresAt { get; set; }
        public DateTimeOffset? RevokedAt { get; set; }
    }
}
