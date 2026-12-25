using Microsoft.Extensions.Options;
using SACA.Interfaces;
using SACA.Options;
using System.Threading.Channels;

namespace SACA.Services
{
    /// <summary>
    /// Envia os e-mails em segundo plano. Assim "esqueci a senha" responde no mesmo
    /// tempo exista a conta ou não. A fila fica em memória: um e-mail pendente se
    /// perde se a API reiniciar, e a pessoa pede outro código.
    /// </summary>
    public class EmailQueue : BackgroundService, IEmailQueue
    {
        private const int Capacity = 100;
        private static readonly TimeSpan[] RetryDelays = [TimeSpan.FromSeconds(2), TimeSpan.FromSeconds(10)];

        private readonly Channel<EmailMessage> _channel = Channel.CreateBounded<EmailMessage>(Capacity);
        private readonly IServiceScopeFactory _scopeFactory;
        private readonly IOptions<EmailOptions> _options;
        private readonly ILogger<EmailQueue> _logger;

        public EmailQueue(IServiceScopeFactory scopeFactory, IOptions<EmailOptions> options, ILogger<EmailQueue> logger)
        {
            _scopeFactory = scopeFactory;
            _options = options;
            _logger = logger;
        }

        public bool IsEnabled => _options.Value.IsConfigured;

        public void Enqueue(EmailMessage message)
        {
            if (!_channel.Writer.TryWrite(message))
            {
                _logger.LogError("Fila de e-mails cheia; e-mail {EmailId} descartado", message.Id);
            }
        }

        protected override async Task ExecuteAsync(CancellationToken stoppingToken)
        {
            await foreach (var message in _channel.Reader.ReadAllAsync(stoppingToken))
            {
                await SendAsync(message, stoppingToken);
            }
        }

        private async Task SendAsync(EmailMessage message, CancellationToken stoppingToken)
        {
            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    using var scope = _scopeFactory.CreateScope();
                    await scope.ServiceProvider.GetRequiredService<IEmailSender>().SendAsync(message, stoppingToken);
                    return;
                }
                catch (Exception exception) when (!stoppingToken.IsCancellationRequested)
                {
                    if (attempt == RetryDelays.Length)
                    {
                        _logger.LogError(exception, "Não foi possível enviar o e-mail {EmailId}", message.Id);
                        return;
                    }

                    _logger.LogWarning(exception, "Falha ao enviar o e-mail {EmailId}; nova tentativa em {Delay}", message.Id, RetryDelays[attempt]);
                    await Task.Delay(RetryDelays[attempt], stoppingToken);
                }
            }
        }
    }
}
