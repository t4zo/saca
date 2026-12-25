using FluentAssertions;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.OpenApi;
using SACA.Tests.Integration.SecurityHeaders;
using Swashbuckle.AspNetCore.Swagger;
using System;
using System.IO;
using System.Runtime.CompilerServices;
using System.Threading.Tasks;

namespace SACA.Tests.Integration.Platform;

/// <summary>
/// O contrato da API fica gravado em api/openapi.json. Versões antigas do app
/// continuam instaladas: qualquer mudança de rota ou campo precisa aparecer no diff
/// do PR, e nada que uma versão publicada use pode sair. Não usa o banco.
/// </summary>
public class OpenApiContractTests : IClassFixture<SecurityHeadersTests.ProductionFactory>
{
    private const string UpdateVariable = "UPDATE_OPENAPI";

    private readonly SecurityHeadersTests.ProductionFactory _factory;

    public OpenApiContractTests(SecurityHeadersTests.ProductionFactory factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Contract_ShouldMatchTheCommittedFile()
    {
        using var scope = _factory.Services.CreateScope();
        var document = scope.ServiceProvider.GetRequiredService<ISwaggerProvider>().GetSwagger("v0");
        var current = Normalize(await document.SerializeAsJsonAsync(OpenApiSpecVersion.OpenApi3_0));
        var path = ContractPath();

        if (Environment.GetEnvironmentVariable(UpdateVariable) == "1")
        {
            await File.WriteAllTextAsync(path, current);
            return;
        }

        var committed = Normalize(await File.ReadAllTextAsync(path));
        // Comparação simples, sem o diff da asserção: o arquivo inteiro não cabe na mensagem
        (current == committed).Should().BeTrue(
            "o contrato da API mudou em relação a api/openapi.json. Se foi de propósito, rode, a partir de api/, " +
            $"\"{UpdateVariable}=1 dotnet test tests/SACA.Tests.Integration --filter OpenApiContractTests\" e confira no diff " +
            "se nada que uma versão publicada do app usa foi removido ou mudou de tipo");
    }

    private static string Normalize(string json) => json.ReplaceLineEndings("\n").TrimEnd() + "\n";

    // tests/SACA.Tests.Integration/Platform/<este arquivo> → api/openapi.json
    private static string ContractPath([CallerFilePath] string thisFile = "") =>
        Path.GetFullPath(Path.Combine(Path.GetDirectoryName(thisFile)!, "..", "..", "..", "openapi.json"));
}
