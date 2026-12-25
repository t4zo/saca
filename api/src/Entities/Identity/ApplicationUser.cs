using Microsoft.AspNetCore.Identity;

namespace SACA.Entities.Identity
{
    public class ApplicationUser : IdentityUser<int>
    {
        /// <summary>
        /// Nome da pessoa, que pode se repetir. O <c>UserName</c> do Identity é único
        /// e guarda o e-mail (nas contas antigas, o nome do cadastro). Nulo só numa
        /// conta criada pela versão anterior da API durante o deploy desta.
        /// </summary>
        public string? Name { get; set; }

        public string? DisplayName => Name ?? UserName;

        public ICollection<Category> Categories { get; set; } = new List<Category>();
        public ICollection<Image> Images { get; set; } = new List<Image>();
    }
}