namespace SACA.Interfaces
{
    /// <param name="Id">Repetido nas novas tentativas, para o provedor não enviar duas vezes.</param>
    public record EmailMessage(Guid Id, string To, string Subject, string Text, string Html);

    public interface IEmailSender
    {
        Task SendAsync(EmailMessage message, CancellationToken cancellationToken);
    }

    public interface IEmailQueue
    {
        /// <summary>Falso quando o envio de e-mails não está configurado.</summary>
        bool IsEnabled { get; }

        /// <summary>Envia em segundo plano: a resposta da API não espera nem revela o resultado.</summary>
        void Enqueue(EmailMessage message);
    }
}
