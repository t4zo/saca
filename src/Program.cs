using FluentValidation;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using SACA;
using SACA.Authorization;
using SACA.Data;
using SACA.Extensions;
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

builder.Services.AddSingleton<MapperlyMapper>();

builder.Services.AddScoped<ICategoryRepository, CategoryRepository>();
builder.Services.AddScoped<IImageRepository, ImageRepository>();
builder.Services.AddScoped<IUserRepository, UserRepository>();
builder.Services.AddScoped<IUnityOfWork, UnityOfWork>();

builder.Services.AddScoped<IUserService, UserService>();
builder.Services.AddScoped<ITokenService, TokenService>();
builder.Services.AddScoped<IS3Service, S3Service>();

builder.Services.AddIdentityCoreConfiguration();
builder.Services.AddDataProtection();

builder.Services.AddSingleton<IAuthorizationPolicyProvider, PermissionPolicyProvider>();
builder.Services.AddScoped<IAuthorizationHandler, PermissionAuthorizationHandler>();

builder.Services.AddCustomCors();

// Chave HS256 com menos de 256 bits é recusada pelo Microsoft.IdentityModel atual:
// falha já na inicialização, em vez de quebrar o login depois do deploy
builder.Services.AddOptions<AppOptions>().Bind(builder.Configuration.GetSection(nameof(AppOptions)))
    .Validate(options => options.Token?.SecurityKey is { Length: >= 32 },
        "AppOptions:Token:SecurityKey precisa ter ao menos 32 caracteres (256 bits) para assinar tokens HS256")
    .ValidateOnStart();
builder.Services.AddOptions<AWSOptions>().Bind(builder.Configuration.GetSection(nameof(AWSOptions)));
builder.Services.AddOptions<CloudinaryOptions>().Bind(builder.Configuration.GetSection(nameof(CloudinaryOptions)));

builder.Services.AddJwtSecurity();

// ProblemDetails nativo: erros inesperados viram 500 genérico; o detalhe da
// exceção só aparece na página de desenvolvedor, em Development
builder.Services.AddProblemDetails();

builder.Services.AddHealthChecks()
    .AddDbContextCheck<ApplicationDbContext>("database")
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

var app = builder.Build();

// Primeiro middleware: o Traefik termina o TLS e fala HTTP com o Kestrel, então
// o esquema/IP originais vêm em X-Forwarded-Proto/-For (só de proxies confiáveis)
app.UseForwardedHeaders();

if (app.Environment.IsDevelopment())
{
    app.UseDeveloperExceptionPage();
}
else
{
    app.UseExceptionHandler();
    app.UseHsts();
}

app.UseStatusCodePages();

app.UseSecurityHeaders(strict: !app.Environment.IsDevelopment());

#if !DEBUG
await app.SeedDatabaseAsync();
#endif

if (app.Environment.IsDevelopment())
{
    app.UseCustomSwagger();
}

app.UseCors();

app.UseAuthentication();
app.UseAuthorization();

app.UseRateLimiter();

// /health: banco + versão da imagem (o deploy confere o commit aqui);
// /health/live: só o processo, para o HEALTHCHECK do container não derrubá-lo
// quando o banco oscila
app.MapHealthChecks("/health", new HealthCheckOptions { ResponseWriter = HealthCheckResponseWriter.WriteAsync });
app.MapHealthChecks("/health/live", new HealthCheckOptions { Predicate = _ => false });

app.MapControllers().RequireAuthorization();

app.Run();

public partial class Program { }
