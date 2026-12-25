using FluentValidation;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using SACA;
using SACA.Data;
using SACA.Exceptions;
using SACA.Extensions;
using SACA.HealthChecks;
using SACA.Interfaces;
using SACA.Options;
using SACA.Repositories;
using SACA.Repositories.Interfaces;
using SACA.Services;
using SACA.Validators;
using System.Reflection;

var builder = WebApplication.CreateBuilder(args);

// Não anunciar o servidor (Server: Kestrel)
builder.WebHost.ConfigureKestrel(options => options.AddServerHeader = false);

var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");

builder.Services.AddDbContext<ApplicationDbContext>(options => options
    .UseNpgsql(connectionString)
    .UseSnakeCaseNamingConvention());

builder.Services.AddScoped<ICategoryRepository, CategoryRepository>();
builder.Services.AddScoped<IImageRepository, ImageRepository>();
builder.Services.AddScoped<IUserRepository, UserRepository>();
builder.Services.AddScoped<IRefreshTokenRepository, RefreshTokenRepository>();
builder.Services.AddScoped<IUnitOfWork, UnitOfWork>();

builder.Services.AddScoped<IUserService, UserService>();
builder.Services.AddScoped<IImageService, ImageService>();
builder.Services.AddScoped<ICategoryService, CategoryService>();
builder.Services.AddScoped<ITokenService, TokenService>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddS3();
builder.Services.AddScoped<IS3Service, S3Service>();

// A fila é uma só: quem enfileira e quem envia precisam ser a mesma instância
builder.Services.AddSingleton<EmailQueue>();
builder.Services.AddSingleton<IEmailQueue>(services => services.GetRequiredService<EmailQueue>());
builder.Services.AddHostedService(services => services.GetRequiredService<EmailQueue>());
builder.Services.AddHttpClient<IEmailSender, ResendEmailSender>(client => client.Timeout = TimeSpan.FromSeconds(15));

builder.Services.AddIdentityCoreConfiguration();
builder.Services.AddDataProtection();

builder.Services.AddCustomCors();

// Chave HS256 com menos de 256 bits é recusada pelo Microsoft.IdentityModel atual:
// falha já na inicialização, em vez de quebrar o login depois do deploy
builder.Services.AddOptions<AppOptions>().Bind(builder.Configuration.GetSection(nameof(AppOptions)))
    .Validate(options => options.Token.SecurityKey is { Length: >= 32 },
        "AppOptions:Token:SecurityKey precisa ter ao menos 32 caracteres (256 bits) para assinar tokens HS256")
    .ValidateOnStart();
// Assinatura SigV4: uma URL pré-assinada vale no máximo 7 dias
builder.Services.AddOptions<AWSOptions>().Bind(builder.Configuration.GetSection(nameof(AWSOptions)))
    .Validate(options => options.S3.PresignedUrlMinutes is >= 0 and <= 7 * 24 * 60,
        "AWSOptions:S3:PresignedUrlMinutes precisa estar entre 0 e 10080 (7 dias)")
    .ValidateOnStart();

builder.Services.AddOptions<EmailOptions>().Bind(builder.Configuration.GetSection(nameof(EmailOptions)));

builder.Services.AddJwtSecurity();

// ProblemDetails nativo: erros inesperados viram 500 genérico, sem o detalhe da
// exceção; erros de regra de negócio viram 400/401/404 com a mensagem
// (AppExceptionHandler) e falhas do S3 viram 502 (StorageExceptionHandler)
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<AppExceptionHandler>();
builder.Services.AddExceptionHandler<StorageExceptionHandler>();

// Singleton: guarda o último resultado entre as consultas
builder.Services.AddSingleton<StorageHealthCheck>();
builder.Services.AddHealthChecks()
    .AddDbContextCheck<ApplicationDbContext>("database", tags: ["ready"])
    .AddCheck<StorageHealthCheck>("storage")
    .AddCheck("version", () => HealthCheckResult.Healthy(Environment.GetEnvironmentVariable("APP_VERSION") ?? "dev"));

builder.Services.AddAuthRateLimiting();

builder.Services.AddSwagger();

builder.Services.AddRouting(options => options.LowercaseUrls = true);

ValidatorOptions.Global.LanguageManager.Enabled = true;
builder.Services.AddValidatorsFromAssembly(Assembly.GetExecutingAssembly());

// Validação dos corpos de requisição com FluentValidation, no lugar da
// auto-validação do FluentValidation.AspNetCore (descontinuada pelo autor)
builder.Services.AddControllers(options => options.Filters.Add<FluentValidationFilter>());

builder.Services.AddSecurityHeaders();

builder.AddObservability();

var app = builder.Build();

// Primeiro middleware: o Traefik termina o TLS e fala HTTP com o Kestrel, então
// o esquema/IP originais vêm em X-Forwarded-Proto/-For (só de proxies confiáveis)
app.UseForwardedHeaders();

// Em todos os ambientes, para que os handlers de exceção valham também em
// desenvolvimento e nos testes
app.UseExceptionHandler();
if (!app.Environment.IsDevelopment())
{
    app.UseHsts();
}

app.UseStatusCodePages();

app.UseSecurityHeaders(strict: !app.Environment.IsDevelopment());

// Migrations e dados iniciais; se falharem, a aplicação não sobe. Os testes
// desligam (Database:SeedOnStartup=false) e preparam o banco por conta própria
if (app.Configuration.GetValue("Database:SeedOnStartup", true))
{
    await app.SeedDatabaseAsync();
}

if (app.Environment.IsDevelopment())
{
    app.UseCustomSwagger();
}

app.UseCors();

app.UseAuthentication();
app.UseAuthorization();

app.UseRateLimiter();

// /health: banco, S3 e versão da imagem (o deploy confere o commit aqui);
// /health/live: só o processo, para o HEALTHCHECK do container não derrubá-lo
// quando o banco oscila; /health/ready: pronto para atender (banco acessível)
app.MapHealthChecks("/health", new HealthCheckOptions { ResponseWriter = HealthCheckResponseWriter.WriteAsync });
app.MapHealthChecks("/health/live", new HealthCheckOptions { Predicate = _ => false });
app.MapHealthChecks("/health/ready", new HealthCheckOptions
{
    Predicate = check => check.Tags.Contains("ready"),
    ResponseWriter = HealthCheckResponseWriter.WriteAsync,
});

app.MapControllers().RequireAuthorization();

app.Run();

public partial class Program { }
