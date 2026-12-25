using Microsoft.AspNetCore.Identity;
using SACA.Data;
using SACA.Entities.Identity;
using SACA.i18n;
using SACA.Services;

namespace SACA.Extensions
{
    public static class IdentityExtensions
    {
        // O app pede o "Nome" da pessoa: aceita espaço, apóstrofo (D'Ávila; o iPhone
        // digita ’) e as letras acentuadas do alfabeto latino, até U+017F. Uma lista
        // fechada, e não "qualquer caractere", deixa de fora quebras de linha e < >
        private static readonly string AllowedUserNameCharacters =
            string.Concat(Enumerable.Range(0, 0x180).Select(code => (char)code).Where(char.IsLetter)) + "0123456789-._@+ '’";

        public static IServiceCollection AddIdentityCoreConfiguration(this IServiceCollection services)
        {
            // AddIdentityCore: só o necessário para uma API JWT. O AddDefaultIdentity
            // trazia autenticação por cookie e as telas Razor do Identity.UI
            var identityBuilder = services.AddIdentityCore<ApplicationUser>(options =>
            {
                options.Password.RequireDigit = true;
                options.Password.RequireLowercase = true;
                options.Password.RequireNonAlphanumeric = false;
                options.Password.RequireUppercase = false;
                options.Password.RequiredLength = 6;
                options.Password.RequiredUniqueChars = 1;

                options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(5);
                options.Lockout.MaxFailedAccessAttempts = 10;
                options.Lockout.AllowedForNewUsers = true;

                options.User.AllowedUserNameCharacters = AllowedUserNameCharacters;
                options.User.RequireUniqueEmail = true;

                options.Tokens.PasswordResetTokenProvider = PasswordResetCodeProvider.ProviderName;
            });

            identityBuilder
                .AddSignInManager()
                .AddRoles<ApplicationRole>()
                .AddErrorDescriber<PortugueseIdentityErrorDescriber>()
                .AddEntityFrameworkStores<ApplicationDbContext>()
                .AddDefaultTokenProviders()
                .AddTokenProvider<PasswordResetCodeProvider>(PasswordResetCodeProvider.ProviderName);

            return services;
        }
    }
}
