using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Respawn;
using Respawn.Graph;
using SACA.Data;
using SACA.Data.Seed;
using SACA.Data.Seed.Models;
using SACA.Extensions;
using SACA.Interfaces;
using Testcontainers.PostgreSql;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;
using Xunit;

namespace SACA.Tests.Integration;

public class IntegrationTestFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    public HttpClient HttpClient { get; private set; }
    private Respawner Respawner { get; set; }
    
    private IServiceProvider ServiceProvider { get; set; }
    private ApplicationDbContext Context { get; set; }
    
    // Mesma versão principal do PostgreSQL de produção; porta do host aleatória
    private readonly PostgreSqlContainer _dbContainer = new PostgreSqlBuilder("postgres:18-alpine")
        .WithDatabase("saca")
        .Build();
    
    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.ConfigureAppConfiguration((_, configuration) => configuration
            .AddInMemoryCollection(TestUsers.AsConfiguration())
            // Os testes fazem login muitas vezes por minuto, do mesmo IP
            .AddInMemoryCollection(new Dictionary<string, string> { ["RateLimiting:Auth:PermitLimit"] = "10000" }));

        builder.ConfigureTestServices(services =>
        {
            // Remove current DbContext
            var descriptor = services.SingleOrDefault(d => d.ServiceType == typeof(DbContextOptions<ApplicationDbContext>));
            if (descriptor is not null)
            {
                services.Remove(descriptor);
            }

            // Add DbContext pointing to test container
            services.AddDbContext<ApplicationDbContext>(options =>
                options
                    .UseNpgsql(_dbContainer.GetConnectionString())
                    .UseSnakeCaseNamingConvention()
            );
    
            ServiceProvider = services.BuildServiceProvider();
            Context = ServiceProvider.GetRequiredService<ApplicationDbContext>();

            try
            {
                // Migrate and populate database
                Context.Database.Migrate();
                ServiceProvider.CreateRolesAsync().GetAwaiter().GetResult();
                ServiceProvider.CreateUsersAsync().GetAwaiter().GetResult();
                
                ReseedTestDatabase();
            }
            catch (Exception ex)
            {
                var logger = ServiceProvider.GetRequiredService<ILogger<Program>>();
                logger.LogError(ex, "An error occurred while migrating or initializing the database");
            }
        });
    }

    private void ReseedTestDatabase()
    {
        Context.ChangeTracker.Clear();

        var s3Service = ServiceProvider.GetRequiredService<IS3Service>();
        
        new CategoriesSeed(Context).LoadAsync().GetAwaiter().GetResult();
        new ImagesSeed(Context, s3Service, new MapperlyMapper()).LoadAsync(new LoadAsyncOptions { UploadImage = false }).GetAwaiter().GetResult();
    }

    public async Task InitializeAsync()
    {
        await _dbContainer.StartAsync();
        HttpClient = CreateClient();
        await InitializeRespawner();
    }
    
    public new async Task DisposeAsync()
    {
        await _dbContainer.StopAsync();
    }

    private async Task InitializeRespawner()
    {
        var dbConnection = Context.Database.GetDbConnection();
        await dbConnection.OpenAsync();
        Respawner = await Respawner.CreateAsync(dbConnection,
            new RespawnerOptions
            {
                DbAdapter = DbAdapter.Postgres,
                SchemasToInclude = new[] { "public" },
                TablesToIgnore = new Table[] { "__EFMigrationsHistory", "AspNetUsers", "AspNetRoles", "AspNetUserRoles" }
            });
    }
    
    public async Task ResetDatabaseAsync()
    {
        await Respawner.ResetAsync(Context.Database.GetDbConnection());
        ReseedTestDatabase();
    }
}