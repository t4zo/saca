using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using System.Security.Cryptography;
using System.Text;

namespace SACA.Controllers
{
    /// <summary>
    /// Política de privacidade do app, em HTML. É o endereço cadastrado nas lojas e
    /// mostrado nos Ajustes do app: não mude a rota. A seção #excluir-conta é o link
    /// de exclusão de conta que a Google Play exige.
    /// </summary>
    [ApiController]
    [ApiExplorerSettings(IgnoreApi = true)]
    public class PrivacyController : ControllerBase
    {
        private const string ResourceName = "SACA.Pages.privacidade.html";

        private static readonly Lazy<(string Html, string ContentSecurityPolicy)> Page = new(Load);

        [AllowAnonymous]
        [HttpGet("/privacidade")]
        [HttpHead("/privacidade")]
        [ResponseCache(Duration = 3600)]
        public ContentResult Index()
        {
            Response.Headers.ContentSecurityPolicy = Page.Value.ContentSecurityPolicy;
            return Content(Page.Value.Html, "text/html", Encoding.UTF8);
        }

        // A CSP da API não libera nada; aqui entra só o <style> da própria página, pelo hash
        private static (string, string) Load()
        {
            using var stream = typeof(PrivacyController).Assembly.GetManifestResourceStream(ResourceName)
                ?? throw new InvalidOperationException($"Recurso {ResourceName} não encontrado");
            using var reader = new StreamReader(stream, Encoding.UTF8);
            var html = reader.ReadToEnd().ReplaceLineEndings("\n");

            var start = html.IndexOf("<style>", StringComparison.Ordinal) + "<style>".Length;
            var style = html[start..html.IndexOf("</style>", StringComparison.Ordinal)];
            var hash = Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(style)));

            return (html, $"default-src 'none'; style-src 'sha256-{hash}'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'");
        }
    }
}
