using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Data.Seed;
using SACA.Data.Seed.Models;
using SACA.Interfaces;

namespace SACA.Extensions
{

    public static class SeedExtensions
    {
        // Sem try/catch: se a migration ou o seed falhar, a aplicação não sobe. Antes
        // o erro era só registrado e o app atendia com o banco quebrado
        public static async Task<IApplicationBuilder> SeedDatabaseAsync(this IApplicationBuilder app)
        {
            await using var scope = app.ApplicationServices.CreateAsyncScope();

            var context = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            await context.Database.MigrateAsync();

            await scope.ServiceProvider.CreateRolesAsync();
            await scope.ServiceProvider.CreateUsersAsync();

            var s3Service = scope.ServiceProvider.GetRequiredService<IS3Service>();

            await new CategoriesSeed(context).LoadAsync();
            await new ImagesSeed(context, s3Service, scope.ServiceProvider.GetRequiredService<ILogger<ImagesSeed>>()).LoadAsync();

            return app;
        }
    }
}
