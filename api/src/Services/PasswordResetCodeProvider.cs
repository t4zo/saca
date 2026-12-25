using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Options;
using SACA.Entities.Identity;
using SACA.Options;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SACA.Services
{
    /// <summary>
    /// Código de recuperação de senha, curto o bastante para copiar do e-mail para o
    /// app. O padrão do Identity gera um texto longo, feito para links, que deixaria
    /// de valer a cada deploy. Vale por 30 minutos e aceita 5 erros; pedir outro
    /// código anula o anterior. Só o HMAC fica no banco (AspNetUserTokens).
    /// </summary>
    public class PasswordResetCodeProvider : IUserTwoFactorTokenProvider<ApplicationUser>
    {
        public const string ProviderName = "SacaPasswordResetCode";

        public static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(30);

        /// <summary>Intervalo mínimo entre dois e-mails para a mesma conta.</summary>
        public static readonly TimeSpan ResendInterval = TimeSpan.FromMinutes(2);

        private const string TokenName = "PasswordReset";
        private const int MaxFailures = 5;

        // Sem 0/O, 1/I/L e U, fáceis de confundir ao digitar
        private const string Alphabet = "23456789ABCDEFGHJKMNPQRSTVWXYZ";
        private const int CodeLength = 8;

        private readonly byte[] _key;
        private readonly TimeProvider _timeProvider;

        public PasswordResetCodeProvider(IOptions<AppOptions> appOptions, TimeProvider timeProvider)
        {
            _key = Encoding.UTF8.GetBytes(appOptions.Value.Token.SecurityKey);
            _timeProvider = timeProvider;
        }

        public Task<bool> CanGenerateTwoFactorTokenAsync(UserManager<ApplicationUser> manager, ApplicationUser user) => Task.FromResult(false);

        public async Task<bool> WasIssuedRecentlyAsync(UserManager<ApplicationUser> manager, ApplicationUser user)
        {
            return await ReadAsync(manager, user) is { } stored && _timeProvider.GetUtcNow() < stored.CreatedAt + ResendInterval;
        }

        public async Task<string> GenerateAsync(string purpose, UserManager<ApplicationUser> manager, ApplicationUser user)
        {
            var code = RandomNumberGenerator.GetString(Alphabet, CodeLength);
            await WriteAsync(manager, user, new StoredCode(Hash(user, code), _timeProvider.GetUtcNow(), Failures: 0));

            return $"{code[..4]}-{code[4..]}";
        }

        // Não apaga o código usado: quem redefine a senha apaga, só depois que a senha
        // nova for aceita
        public async Task<bool> ValidateAsync(string purpose, string token, UserManager<ApplicationUser> manager, ApplicationUser user)
        {
            if (await ReadAsync(manager, user) is not { } stored
                || stored.Failures >= MaxFailures
                || _timeProvider.GetUtcNow() >= stored.CreatedAt + Lifetime)
            {
                return false;
            }

            if (CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(Hash(user, Normalize(token))), Encoding.ASCII.GetBytes(stored.Hash)))
            {
                return true;
            }

            await WriteAsync(manager, user, stored with { Failures = stored.Failures + 1 });
            return false;
        }

        public Task RemoveAsync(UserManager<ApplicationUser> manager, ApplicationUser user) =>
            manager.RemoveAuthenticationTokenAsync(user, ProviderName, TokenName);

        // Aceita minúsculas, espaços e com ou sem o hífen
        private static string Normalize(string code) => string.Concat(code.Where(char.IsAsciiLetterOrDigit)).ToUpperInvariant();

        private string Hash(ApplicationUser user, string code) =>
            Convert.ToHexStringLower(HMACSHA256.HashData(_key, Encoding.UTF8.GetBytes($"{TokenName}:{user.Id}:{code}")));

        private static async Task<StoredCode?> ReadAsync(UserManager<ApplicationUser> manager, ApplicationUser user)
        {
            var json = await manager.GetAuthenticationTokenAsync(user, ProviderName, TokenName);
            return json is null ? null : JsonSerializer.Deserialize<StoredCode>(json);
        }

        private static async Task WriteAsync(UserManager<ApplicationUser> manager, ApplicationUser user, StoredCode stored)
        {
            var result = await manager.SetAuthenticationTokenAsync(user, ProviderName, TokenName, JsonSerializer.Serialize(stored));
            if (!result.Succeeded)
            {
                throw new InvalidOperationException($"Código de recuperação não gravado: {result.Errors.FirstOrDefault()?.Code}");
            }
        }

        private sealed record StoredCode(string Hash, DateTimeOffset CreatedAt, int Failures);
    }
}
