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
    }
}
