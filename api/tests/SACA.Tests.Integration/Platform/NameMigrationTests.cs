using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Microsoft.Extensions.DependencyInjection;
using Npgsql;
using SACA.Data;
using System;
using System.Linq;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.Platform;

/// <summary>A migração que separa o nome do UserName, num banco à parte com contas criadas antes dela.</summary>
[Collection(IntegrationTestCollectionConstants.CollectionDefinitionName)]
public class NameMigrationTests(IntegrationTestFactory factory)
{
    [Fact]
    public async Task ExistingAccounts_KeepTheirName_AndTheRestOfTheRow()
    {
        await MigrateAsync([("maria.silva", "maria@saca.test"), ("ana@saca.test", "ana@saca.test")], async context =>
        {
            var users = await context.Users.OrderBy(u => u.Id).ToListAsync();

            users.Select(u => (u.Name, u.UserName, u.NormalizedUserName, u.Email, u.PasswordHash)).Should().Equal(
                ("maria.silva", "maria.silva", "MARIA.SILVA", "maria@saca.test", "hash"),
                ("ana@saca.test", "ana@saca.test", "ANA@SACA.TEST", "ana@saca.test", "hash"));
        });
    }

    // O cadastro novo usa o e-mail como UserName: uma conta com o e-mail de outra
    // pessoa como nome a impediria de se cadastrar. Aqui, duas com os e-mails trocados
    // e uma com o e-mail de quem ainda não tem conta
    [Fact]
    public async Task AccountsNamedAfterSomeoneElsesEmail_ReleaseThatEmail()
    {
        await MigrateAsync([("bia@saca.test", "ana@saca.test"), ("Ana@saca.test", "bia@saca.test"), ("carla@saca.test", "carla@saca.tset")], async context =>
        {
            var users = await context.Users.OrderBy(u => u.Id).ToListAsync();

            users.Select(u => (u.Name, u.Email)).Should().Equal(
                ("bia@saca.test", "ana@saca.test"), ("Ana@saca.test", "bia@saca.test"), ("carla@saca.test", "carla@saca.tset"));
            users.Should().OnlyContain(u => u.UserName == $"conta#{u.Id}" && u.NormalizedUserName == $"CONTA#{u.Id}");
        });
    }

    /// <summary>Cria as contas como a versão anterior da API gravava, roda a migração e confere o resultado.</summary>
    private async Task MigrateAsync((string Name, string Email)[] accounts, Func<ApplicationDbContext, Task> assertAsync)
    {
        using var scope = factory.Services.CreateScope();
        var connection = new NpgsqlConnectionStringBuilder(scope.ServiceProvider.GetRequiredService<ApplicationDbContext>().Database.GetConnectionString())
        {
            Database = $"migracao_{Guid.NewGuid():N}",
        };
        await using var context = new ApplicationDbContext(new DbContextOptionsBuilder<ApplicationDbContext>()
            .UseNpgsql(connection.ConnectionString)
            .UseSnakeCaseNamingConvention()
            .Options);

        try
        {
            await context.GetService<IMigrator>().MigrateAsync("AddRefreshTokens");
            foreach (var (name, email) in accounts)
            {
                await context.Database.ExecuteSqlAsync($"""
                    INSERT INTO "AspNetUsers" (user_name, normalized_user_name, email, normalized_email, password_hash,
                        email_confirmed, phone_number_confirmed, two_factor_enabled, lockout_enabled, access_failed_count)
                    VALUES ({name}, {name.ToUpperInvariant()}, {email}, {email.ToUpperInvariant()}, 'hash', FALSE, FALSE, FALSE, TRUE, 0)
                    """);
            }

            await context.Database.MigrateAsync();

            await assertAsync(context);
        }
        finally
        {
            await context.Database.EnsureDeletedAsync();
        }
    }
}
