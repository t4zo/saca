using Microsoft.AspNetCore.Identity;
using SACA.Data;
using SACA.Entities.Identity;
using SACA.i18n;
using SACA.Services;

namespace SACA.Extensions
{
    public static class IdentityExtensions
    {
        public static IServiceCollection AddIdentityCoreConfiguration(this IServiceCollection services)
        {
            // AddIdentityCore: só o necessário para uma API JWT. O AddDefaultIdentity
            // trazia autenticação por cookie e as telas Razor do Identity.UI
            var identityBuilder = services.AddIdentityCore<ApplicationUser>(options =>
            {
                // Sem exigir tipos de caractere: o AccountPasswordValidator recusa as
                // senhas fáceis, e uma frase só de letras é uma boa senha
                options.Password.RequireDigit = false;
                options.Password.RequireLowercase = false;
                options.Password.RequireNonAlphanumeric = false;
                options.Password.RequireUppercase = false;
                options.Password.RequiredLength = AccountPasswordValidator.MinLength;
                options.Password.RequiredUniqueChars = 1;

                options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(5);
                options.Lockout.MaxFailedAccessAttempts = 10;
                options.Lockout.AllowedForNewUsers = true;

                // Sem restrição: o UserName é o e-mail, que já foi validado e pode ter
                // outros sinais (a/b@exemplo.com). O nome da pessoa segue o PersonName
                options.User.AllowedUserNameCharacters = string.Empty;
                options.User.RequireUniqueEmail = true;

                options.Tokens.PasswordResetTokenProvider = PasswordResetCodeProvider.ProviderName;
            });

            identityBuilder
                .AddSignInManager()
                .AddRoles<ApplicationRole>()
                .AddPasswordValidator<AccountPasswordValidator>()
                .AddErrorDescriber<PortugueseIdentityErrorDescriber>()
                .AddEntityFrameworkStores<ApplicationDbContext>()
                .AddDefaultTokenProviders()
                .AddTokenProvider<PasswordResetCodeProvider>(PasswordResetCodeProvider.ProviderName);

            // Recomendação da OWASP para PBKDF2-HMAC-SHA512 (o padrão do Identity é 100
            // mil). As senhas antigas são regravadas no próximo login de cada conta
            services.Configure<PasswordHasherOptions>(options => options.IterationCount = 220_000);

            return services;
        }
    }
}
