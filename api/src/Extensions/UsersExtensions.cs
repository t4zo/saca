using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using SACA.Data;
using SACA.Entities.Identity;
using SACA.Options;
using System.Security.Claims;

namespace SACA.Extensions
{
    public static class UsersExtensions
    {
        public static int? GetId(this ClaimsPrincipal claimsPrincipal)
        {
            var userId = claimsPrincipal.FindFirstValue(ClaimTypes.NameIdentifier);
            if (userId is null)
            {
                return null;
            }

            return int.Parse(userId);
        }

        public static async Task<IServiceProvider> CreateUsersAsync(this IServiceProvider serviceProvider)
        {
            var context = serviceProvider.GetRequiredService<ApplicationDbContext>();
            var userManager = serviceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var appOptions = serviceProvider.GetRequiredService<IOptionsSnapshot<AppOptions>>().Value;

            // Usuários iniciais vêm da configuração do ambiente (ex.:
            // AppOptions__Users__0__Email), nunca de senhas versionadas no repositório
            if (appOptions.Users is { Count: > 0 } && !await context.Users.AnyAsync())
            {
                foreach (var userOptions in appOptions.Users)
                {
                    var user = new ApplicationUser { Name = userOptions.UserName, Email = userOptions.Email, UserName = userOptions.Email };
                    var result = await userManager.CreateAsync(user, userOptions.Password);

                    // Configuração inválida (ex.: senha fora das regras) para a
                    // inicialização; antes o usuário simplesmente não era criado
                    if (!result.Succeeded)
                    {
                        throw new InvalidOperationException(
                            $"Não foi possível criar o usuário inicial {userOptions.Email}: {string.Join("; ", result.Errors.Select(e => e.Description))}");
                    }

                    // Seeding M2M Table
                    user.Categories = await context.Categories.ToListAsync();

                    foreach (var role in userOptions.Roles)
                    {
                        await userManager.AddToRoleAsync(user, role);
                    }

                    await context.SaveChangesAsync();
                }
            }

            return serviceProvider;
        }
    }
}