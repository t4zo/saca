namespace SACA.Options
{
    /// <summary>Envio de e-mails pelo Resend. Sem chave e remetente, fica desligado.</summary>
    public class EmailOptions
    {
        public string ResendApiKey { get; set; } = string.Empty;

        /// <summary>Remetente num domínio verificado no Resend, ex.: SACA &lt;nao-responda@exemplo.com&gt;.</summary>
        public string From { get; set; } = string.Empty;

        public bool IsConfigured => !string.IsNullOrWhiteSpace(ResendApiKey) && !string.IsNullOrWhiteSpace(From);
    }
}
