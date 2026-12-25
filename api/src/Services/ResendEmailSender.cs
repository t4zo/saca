using Microsoft.Extensions.Options;
using SACA.Interfaces;
using SACA.Options;
using System.Net.Http.Headers;
using System.Text.Json;

namespace SACA.Services
{
    /// <summary>API HTTP do Resend (https://resend.com/docs/api-reference/emails/send-email).</summary>
    public class ResendEmailSender : IEmailSender
    {
        private readonly HttpClient _httpClient;
        private readonly EmailOptions _options;

        public ResendEmailSender(HttpClient httpClient, IOptions<EmailOptions> options)
        {
            _httpClient = httpClient;
            _options = options.Value;
        }

        public async Task SendAsync(EmailMessage message, CancellationToken cancellationToken)
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, "https://api.resend.com/emails")
            {
                Content = JsonContent.Create(new
                {
                    from = _options.From,
                    to = new[] { message.To },
                    subject = message.Subject,
                    text = message.Text,
                    html = message.Html,
                }),
            };
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _options.ResendApiKey);
            // Sem User-Agent o Resend responde 403
            request.Headers.UserAgent.ParseAdd("saca-api");
            request.Headers.Add("Idempotency-Key", message.Id.ToString());

            using var response = await _httpClient.SendAsync(request, cancellationToken);
            if (!response.IsSuccessStatusCode)
            {
                throw new HttpRequestException($"Resend respondeu {(int)response.StatusCode} ({await ErrorNameAsync(response, cancellationToken)})",
                    inner: null, response.StatusCode);
            }
        }

        // Só o nome do erro (ex.: validation_error): a mensagem pode trazer o e-mail do destinatário
        private static async Task<string> ErrorNameAsync(HttpResponseMessage response, CancellationToken cancellationToken)
        {
            try
            {
                using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync(cancellationToken));
                return json.RootElement.TryGetProperty("name", out var name) ? name.ToString() : "sem detalhe";
            }
            catch (JsonException)
            {
                return "sem detalhe";
            }
        }
    }
}
