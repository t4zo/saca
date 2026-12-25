using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Respawn;
using Respawn.Graph;
using SACA.Data;
using SACA.Data.Seed;
using SACA.Data.Seed.Models;
using SACA.Extensions;
using SACA.Interfaces;
using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;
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

    // S3 local (adobe/s3mock): os uploads são gravados de verdade, em vez de irem
    // para a AWS com credenciais falsas e o erro ser engolido
    public const string S3Bucket = "saca-tests";
    public const string TestSigningKey = "integration-tests-only-dummy-signing-key-0123456789";

    private readonly IContainer _s3Container = new ContainerBuilder("adobe/s3mock:5.2.3")
        .WithPortBinding(9090, true)
        .WithEnvironment("COM_ADOBE_TESTING_S3MOCK_STORE_INITIAL_BUCKETS", S3Bucket)
        .WithWaitStrategy(Wait.ForUnixContainer().UntilHttpRequestIsSucceeded(request => request.ForPort(9090).ForPath("/")))
        .Build();

    public string S3ServiceUrl => $"http://{_s3Container.Hostname}:{_s3Container.GetMappedPublicPort(9090)}";
    
    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.ConfigureAppConfiguration((_, configuration) => configuration
            .AddInMemoryCollection(TestUsers.AsConfiguration())
            // Os testes fazem login muitas vezes por minuto, do mesmo IP
            .AddInMemoryCollection(new Dictionary<string, string>
            {
                ["RateLimiting:Auth:PermitLimit"] = "10000",
                ["RateLimiting:Refresh:PermitLimit"] = "10000",
                ["RateLimiting:PasswordReset:PermitLimit"] = "10000",
                // O banco de teste é preparado aqui mesmo, em ConfigureTestServices
                ["Database:SeedOnStartup"] = "false",
                // Chave fictícia: os testes não dependem de user secrets nem de variáveis de ambiente
                ["AppOptions:Token:SecurityKey"] = TestSigningKey,
                ["AWSOptions:AwsAccessKeyId"] = "test",
                ["AWSOptions:AwsSecretAccessKey"] = "test",
                ["AWSOptions:S3:BucketRegion"] = "us-east-1",
                ["AWSOptions:S3:BucketName"] = S3Bucket,
                ["AWSOptions:S3:ServiceUrl"] = S3ServiceUrl,
            }));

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

            // Fábricas derivadas (WithWebHostBuilder) reaproveitam o banco já preparado
            if (ServiceProvider is not null)
            {
                return;
            }
    
            ServiceProvider = services.BuildServiceProvider();
            Context = ServiceProvider.GetRequiredService<ApplicationDbContext>();

            // Sem try/catch: se o banco ou o S3 de teste falharem, os testes param aqui
            Context.Database.Migrate();
            ServiceProvider.CreateRolesAsync().GetAwaiter().GetResult();
            ServiceProvider.CreateUsersAsync().GetAwaiter().GetResult();

            ReseedTestDatabase();
        });
    }

    private void ReseedTestDatabase()
    {
        Context.ChangeTracker.Clear();

        var s3Service = ServiceProvider.GetRequiredService<IS3Service>();
        
        new CategoriesSeed(Context).LoadAsync().GetAwaiter().GetResult();
        new ImagesSeed(Context, s3Service).LoadAsync().GetAwaiter().GetResult();
    }

    public async Task InitializeAsync()
    {
        await Task.WhenAll(_dbContainer.StartAsync(), _s3Container.StartAsync());
        HttpClient = CreateClient();
        await InitializeRespawner();
    }
    
    public new async Task DisposeAsync()
    {
        await Task.WhenAll(_dbContainer.StopAsync(), _s3Container.StopAsync());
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