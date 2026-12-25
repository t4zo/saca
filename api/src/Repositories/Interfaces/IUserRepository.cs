using SACA.Entities.Identity;
using SACA.Entities.Requests;
using SACA.Entities.Responses;

namespace SACA.Repositories.Interfaces
{
    public interface IUserRepository
    {
        Task<PagedList<UserResponse>> GetUsersAsync(PageRequest? page = null);
        Task<ApplicationUser?> GetUserAsync(int id);
        Task<ApplicationUser?> GetUserWithCategoriesAsync(int userId);

        /// <summary>
        /// Relê o usuário do banco se uma alteração dele não foi gravada, porque outra
        /// requisição o alterou antes. Devolve se foi preciso reler.
        /// </summary>
        Task<bool> ReloadIfUnsavedAsync(ApplicationUser user);
    }
}
