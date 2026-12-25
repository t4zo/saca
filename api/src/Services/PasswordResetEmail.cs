using SACA.Interfaces;
using System.Net;

namespace SACA.Services
{
    public static class PasswordResetEmail
    {
        public static EmailMessage Create(string to, string? userName, string code)
        {
            var minutes = (int)PasswordResetCodeProvider.Lifetime.TotalMinutes;
            var text = $"""
                Olá, {userName}!

                Você pediu para criar uma nova senha no SACA. Digite este código no app:

                {code}

                Ele vale por {minutes} minutos. Se não foi você que pediu, ignore este e-mail: sua senha continua a mesma.
                """;
            var html = $"""
                <p>Olá, {WebUtility.HtmlEncode(userName)}!</p>
                <p>Você pediu para criar uma nova senha no SACA. Digite este código no app:</p>
                <p style="font-size:28px;font-weight:bold;letter-spacing:2px">{code}</p>
                <p>Ele vale por {minutes} minutos. Se não foi você que pediu, ignore este e-mail: sua senha continua a mesma.</p>
                """;

            return new EmailMessage(Guid.NewGuid(), to, "Código para criar uma nova senha no SACA", text, html);
        }
    }
}
