using Microsoft.AspNetCore.Identity;

namespace SACA.Entities.Identity
{
    public class ApplicationUser : IdentityUser<int>
    {
        public ICollection<Category> Categories { get; set; } = new List<Category>();
        public ICollection<Image> Images { get; set; } = new List<Image>();
    }
}