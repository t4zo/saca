using Microsoft.AspNetCore.Identity;
using SACA.Entities.Identity;

namespace SACA.Services
{
    /// <summary>
    /// Regras de uma senha nova além do tamanho mínimo, que o Identity confere.
    /// Seguem o NIST SP 800-63B: sem exigir tipos de caractere, com recusa das
    /// senhas fáceis. As senhas já criadas continuam valendo no login.
    /// </summary>
    public class AccountPasswordValidator : IPasswordValidator<ApplicationUser>
    {
        public const int MinLength = 8;
        public const int MaxLength = 128;

        public Task<IdentityResult> ValidateAsync(UserManager<ApplicationUser> manager, ApplicationUser user, string? password)
        {
            return Task.FromResult(GetError(password ?? string.Empty) is { } error ? IdentityResult.Failed(error) : IdentityResult.Success);
        }

        private static IdentityError? GetError(string password)
        {
            if (password.Length > MaxLength)
            {
                return new IdentityError { Code = "PasswordTooLong", Description = $"A senha pode ter no máximo {MaxLength} caracteres." };
            }

            if (EasyPasswords.HasOnlyNumbers(password))
            {
                return new IdentityError { Code = "PasswordOnlyNumbers", Description = "A senha não pode ter só números. Tente uma frase curta, com três ou quatro palavras." };
            }

            return EasyPasswords.IsEasy(password)
                ? new IdentityError { Code = "PasswordTooEasy", Description = "Essa senha é fácil de adivinhar. Tente uma frase curta, com três ou quatro palavras." }
                : null;
        }
    }
}
