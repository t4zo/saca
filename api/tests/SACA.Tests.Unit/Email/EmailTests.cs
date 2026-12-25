using FluentAssertions;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using NSubstitute;
using NSubstitute.ExceptionExtensions;
using SACA.Interfaces;
using SACA.Options;
using SACA.Services;
using System.Net;
using System.Text.Json;
using MsOptions = Microsoft.Extensions.Options.Options;

namespace SACA.Tests.Unit.Email;

public class EmailTests
{
    private static readonly EmailOptions Configured = new() { ResendApiKey = "re_teste", From = "SACA <nao-responda@saca.test>" };
    private static readonly EmailMessage Message = PasswordResetEmail.Create("maria@saca.test", "maria", "ABCD-2345");

    [Fact]
    public async Task Resend_ReceivesTheMessage_WithTheRequiredHeaders()
    {
        var handler = new RecordingHandler(HttpStatusCode.OK, """{"id":"1"}""");

        await Sender(handler).SendAsync(Message, CancellationToken.None);

        var request = handler.Request!;
        request.RequestUri.Should().Be("https://api.resend.com/emails");
        request.Headers.Authorization!.ToString().Should().Be("Bearer re_teste");
        request.Headers.UserAgent.ToString().Should().NotBeEmpty();
        request.Headers.GetValues("Idempotency-Key").Single().Should().Be(Message.Id.ToString());

        using var body = JsonDocument.Parse(handler.Body!);
        body.RootElement.GetProperty("from").GetString().Should().Be(Configured.From);
        body.RootElement.GetProperty("to")[0].GetString().Should().Be("maria@saca.test");
        body.RootElement.GetProperty("text").GetString().Should().Contain("ABCD-2345");
        body.RootElement.GetProperty("html").GetString().Should().Contain("ABCD-2345");
    }

    // O erro vai para o log, que não pode guardar o e-mail de ninguém
    [Fact]
    public async Task Resend_WhenRefused_ThrowsWithoutTheRecipient()
    {
        var handler = new RecordingHandler(HttpStatusCode.Forbidden, """{"name":"validation_error","message":"falhou para maria@saca.test"}""");

        var send = () => Sender(handler).SendAsync(Message, CancellationToken.None);

        (await send.Should().ThrowAsync<HttpRequestException>()).Which.Message
            .Should().Be("Resend respondeu 403 (validation_error)");
    }

    [Theory]
    [InlineData("", "SACA <a@b.c>", false)]
    [InlineData("re_teste", "", false)]
    [InlineData("re_teste", "SACA <a@b.c>", true)]
    public void Email_IsEnabled_OnlyWithKeyAndSender(string key, string from, bool expected)
    {
        new EmailOptions { ResendApiKey = key, From = from }.IsConfigured.Should().Be(expected);
    }

    [Fact]
    public async Task Queue_TriesAgain_WhenSendingFails()
    {
        var sent = new TaskCompletionSource<EmailMessage>();
        var sender = Substitute.For<IEmailSender>();
        sender.SendAsync(Arg.Any<EmailMessage>(), Arg.Any<CancellationToken>()).ThrowsAsync(new HttpRequestException("fora do ar"));
        sender.When(s => s.SendAsync(Arg.Any<EmailMessage>(), Arg.Any<CancellationToken>()))
            .Do(Callback.First(_ => { }).Then(call =>
            {
                sender.SendAsync(Arg.Any<EmailMessage>(), Arg.Any<CancellationToken>()).Returns(Task.CompletedTask);
                sent.TrySetResult(call.Arg<EmailMessage>());
            }));
        await using var services = new ServiceCollection().AddSingleton(sender).BuildServiceProvider();
        using var queue = new EmailQueue(services.GetRequiredService<IServiceScopeFactory>(), MsOptions.Create(Configured), NullLogger<EmailQueue>.Instance);

        await queue.StartAsync(CancellationToken.None);
        queue.Enqueue(Message);

        (await sent.Task.WaitAsync(TimeSpan.FromSeconds(10))).Should().Be(Message);
        await queue.StopAsync(CancellationToken.None);
    }

    [Fact]
    public void PasswordResetEmail_EscapesTheUserNameInHtml()
    {
        PasswordResetEmail.Create("a@saca.test", "<b>x</b>", "ABCD-2345").Html.Should().Contain("&lt;b&gt;x&lt;/b&gt;").And.NotContain("<b>x</b>");
    }

    private static ResendEmailSender Sender(HttpMessageHandler handler) => new(new HttpClient(handler), MsOptions.Create(Configured));

    private sealed class RecordingHandler(HttpStatusCode status, string response) : HttpMessageHandler
    {
        public HttpRequestMessage? Request { get; private set; }
        public string? Body { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Request = request;
            Body = await request.Content!.ReadAsStringAsync(cancellationToken);
            return new HttpResponseMessage(status) { Content = new StringContent(response) };
        }
    }
}
