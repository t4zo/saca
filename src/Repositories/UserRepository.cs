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
        public async Task<List<UserResponse>> GetUsersAsync()
        {
            var users = await _context.Users
                .OrderBy(u => u.Id)
                .Select(u => new { u.Id, u.UserName, u.Email })
                .ToListAsync();

            var roles = await (
                    from userRole in _context.UserRoles
                    join role in _context.Roles on userRole.RoleId equals role.Id
                    select new { userRole.UserId, role.Name })
                .ToListAsync();

            var rolesByUser = roles.ToLookup(r => r.UserId, r => r.Name!);

            return users
                .Select(u => new UserResponse(u.Id, u.UserName, u.Email, rolesByUser[u.Id].Order().ToList()))
                .ToList();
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
    }
}
