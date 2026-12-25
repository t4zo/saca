using FluentAssertions;
using SACA.Entities.Identity;
using SACA.Services;

namespace SACA.Tests.Unit.Passwords;

public class AccountPasswordValidatorTests
{
    private static readonly ApplicationUser User = new() { Name = "Célia de Souza Matos", UserName = "celia.matos@saca.test", Email = "celia.matos@saca.test" };

    [Theory]
    [InlineData("12345678")]
    [InlineData("12345678910")]
    [InlineData("11223344")]
    [InlineData("10203040")]
    [InlineData("147258369")]
    [InlineData("73910486")]
    [InlineData("10051985")]
    [InlineData("10/05/1985")]
    [InlineData("123.456.789-09")]
    [InlineData("(11) 98765-4321")]
    public async Task RefusesOnlyNumbers(string password) => (await ErrorAsync(password)).Should().Contain("só números");

    [Theory]
    // Sequências e repetições, também com números ou letras em volta
    [InlineData("12345678a")]
    [InlineData("a12345678910")]
    [InlineData("aaaaaaaa")]
    [InlineData("aaaaaaa1")]
    [InlineData("abcabcabc")]
    [InlineData("asdasd123")]
    [InlineData("abcdefgh")]
    [InlineData("abcdefgh1")]
    [InlineData("qwertyuiop")]
    [InlineData("qwertyuiop1")]
    [InlineData("zxcvbnm123")]
    [InlineData("asd123456")]
    [InlineData("1q2w3e4r")]
    [InlineData("zaq12wsx")]
    [InlineData("1qaz@wsx")]
    [InlineData("qweasd123")]
    [InlineData("abcd1234")]
    [InlineData("a1b2c3d4")]
    [InlineData("!@#$%^&*")]
    // Palavras comuns, com números e com letras trocadas, também nas pontas
    [InlineData("senha123")]
    [InlineData("Senha@2026")]
    [InlineData("s3nha123")]
    [InlineData("Senh@123")]
    [InlineData("$enh@123")]
    [InlineData("@dmin123")]
    [InlineData("Flameng0123")]
    [InlineData("Jesu$123")]
    [InlineData("P@ssw0rd")]
    [InlineData("123mudar")]
    [InlineData("senha123senha")]
    [InlineData("Flamengo10")]
    [InlineData("coração1")]
    [InlineData("trabalho")]
    [InlineData("Namorado")]
    [InlineData("casamento")]
    [InlineData("borboletas")]
    [InlineData("liverpool")]
    [InlineData("eu te amo")]
    // Nomes comuns, sozinhos ou juntos
    [InlineData("Gabriel 2015")]
    [InlineData("maria10051985")]
    [InlineData("mariajose")]
    [InlineData("Paulo Henrique")]
    [InlineData("joaosilva1")]
    [InlineData("jo@o1234")]
    [InlineData("jo40!123")]
    public async Task RefusesEasyPasswords(string password) => (await ErrorAsync(password)).Should().Contain("fácil de adivinhar");

    // Os dados da pessoa não são conferidos: só vale a lista de nomes comuns, igual para todos
    [Theory]
    [InlineData("juremazinhatabosa")]
    [InlineData("tabosa.juremazinha")]
    [InlineData("Juremazinha de Tabosa")]
    [InlineData("juremazinha.tabosa@saca.test")]
    public async Task AcceptsTheNameAndTheEmail(string password)
    {
        var user = new ApplicationUser { Name = "Juremazinha de Tabosa", UserName = "juremazinha.tabosa@saca.test", Email = "juremazinha.tabosa@saca.test" };

        (await ErrorAsync(password, user)).Should().BeNull();
    }

    [Theory]
    [InlineData("meu gato dorme cedo")]
    [InlineData("celia gosta de bolo")]
    [InlineData("caderno-azul-1")]
    [InlineData("três maçãs verdes")]
    [InlineData("k9#vTq2m")]
    [InlineData("#47$xa#!")]
    [InlineData("casa-7391-0486")]
    [InlineData("🐱🐶🐭🐹")]
    public async Task AcceptsOtherPasswords(string password) => (await ErrorAsync(password)).Should().BeNull();

    [Theory]
    [InlineData("Words")]
    [InlineData("Names")]
    public void Lists_AreSimplified_OrTheyWouldNeverMatch(string list)
    {
        using var stream = typeof(EasyPasswords).Assembly.GetManifestResourceStream($"SACA.Data.EasyPasswords.{list}.txt")!;
        var words = new StreamReader(stream).ReadToEnd().Split('\n').Where(line => !line.StartsWith('#'))
            .SelectMany(line => line.Split(' ', StringSplitOptions.RemoveEmptyEntries)).ToList();

        words.Should().HaveCountGreaterThan(500).And.OnlyHaveUniqueItems();
        words.Should().OnlyContain(word => word.Length >= 3 && word.All(char.IsAsciiLetterLower));
    }

    [Fact]
    public async Task LimitsTheLength()
    {
        var phrase = string.Join(' ', Enumerable.Range(1000, 40).Select(i => $"n{i}"));

        (await ErrorAsync(phrase[..128])).Should().BeNull();
        (await ErrorAsync(phrase[..129])).Should().Be("A senha pode ter no máximo 128 caracteres.");
    }

    private static async Task<string?> ErrorAsync(string password, ApplicationUser? user = null)
    {
        var result = await new AccountPasswordValidator().ValidateAsync(null!, user ?? User, password);
        return result.Errors.SingleOrDefault()?.Description;
    }
}
