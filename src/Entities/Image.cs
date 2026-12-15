using SACA.Entities.Identity;
using SACA.Interfaces;
using System.Text.Json.Serialization;

namespace SACA.Entities
{
    public class Image : IEntity
    {
        public int Id { get; set; }

        public int CategoryId { get; set; }

        [JsonIgnore]
        public Category? Category { get; set; }

        public int? UserId { get; set; }

        // Nunca serializar: o usuário do Identity carrega hash de senha e e-mail
        [JsonIgnore]
        public ApplicationUser? User { get; set; }

        public string Name { get; set; } = string.Empty;
        public string Url { get; set; } = string.Empty;
    }
}