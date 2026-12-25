using SACA.Extensions;
using SACA.Entities.Requests;
using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Entities.Identity;
using SACA.Entities.Responses;
using SACA.Repositories.Interfaces;

namespace SACA.Repositories
{
    public class UserRepository : IUserRepository
    {
        private readonly ApplicationDbContext _context;

        public UserRepository(ApplicationDbContext context)
        {
            _context = context;
        }

        // Duas consultas no total; antes era uma consulta de roles por usuário
        public async Task<PagedList<UserResponse>> GetUsersAsync(PageRequest? page = null)
        {
            var users = await _context.Users
                .OrderBy(u => u.Id)
                .Select(u => new { u.Id, Name = u.Name ?? u.UserName, u.Email })
                .ToPagedListAsync(page);

            var userIds = users.Items.Select(u => u.Id).ToList();
            var roles = await (
                    from userRole in _context.UserRoles
                    join role in _context.Roles on userRole.RoleId equals role.Id
                    where userIds.Contains(userRole.UserId)
                    select new { userRole.UserId, role.Name })
                .ToListAsync();

            var rolesByUser = roles.ToLookup(r => r.UserId, r => r.Name!);

            return users.Map(u => new UserResponse(u.Id, u.Name, u.Email, rolesByUser[u.Id].Order().ToList()));
        }

        public async Task<ApplicationUser?> GetUserWithCategoriesAsync(int userId)
        {
            return await _context.Users
                .Include(x => x.Categories)
                .FirstOrDefaultAsync(x => x.Id == userId);
        }

        public async Task<ApplicationUser?> GetUserAsync(int id)
        {
            return await _context.Users.FindAsync(id);
        }

        public async Task<bool> ReloadIfUnsavedAsync(ApplicationUser user)
        {
            var entry = _context.Entry(user);
            if (entry.State is not EntityState.Modified)
            {
                return false;
            }

            await entry.ReloadAsync();
            return true;
        }
    }
}
