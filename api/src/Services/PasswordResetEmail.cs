using SACA.Interfaces;

namespace SACA.Services
{
    /// <summary>
    /// Sem o nome da conta: ele é texto livre, e o cadastro não confirma o e-mail.
    /// Alguém poderia cadastrar o e-mail de outra pessoa e usar o nome para mandar
    /// uma mensagem falsa em nome do SACA.
    /// </summary>
    public static class PasswordResetEmail
    {
        public static EmailMessage Create(string to, string code)
        {
            var minutes = (int)PasswordResetCodeProvider.Lifetime.TotalMinutes;
            var text = $"""
                Olá!

                Você pediu para criar uma nova senha no SACA. Digite este código no app:

                {code}

                Ele vale por {minutes} minutos. Se não foi você que pediu, ignore este e-mail: sua senha continua a mesma.
                """;
            var html = $"""
                <p>Olá!</p>
                <p>Você pediu para criar uma nova senha no SACA. Digite este código no app:</p>
                <p style="font-size:28px;font-weight:bold;letter-spacing:2px">{code}</p>
                <p>Ele vale por {minutes} minutos. Se não foi você que pediu, ignore este e-mail: sua senha continua a mesma.</p>
                """;

            return new EmailMessage(Guid.NewGuid(), to, "Código para criar uma nova senha no SACA", text, html);
        }
    }
}
