using SACA.Entities.Identity;
using SACA.Interfaces;
using System.Text.Json.Serialization;

namespace SACA.Entities
{
    public class Category : IEntity
    {
        public int Id { get; set; }

        public string Name { get; set; } = string.Empty;

        [JsonIgnore]
        public ICollection<ApplicationUser> ApplicationUsers { get; set; } = new List<ApplicationUser>();
        public ICollection<Image> Images { get; set; } = new List<Image>();
    }
}