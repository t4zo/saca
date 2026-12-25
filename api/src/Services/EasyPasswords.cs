using System.Collections.Frozen;
using System.Globalization;
using System.Text;

namespace SACA.Services
{
    /// <summary>
    /// Reconhece senhas fáceis de adivinhar: palavras e nomes comuns com ou sem números
    /// ("Senha@2026"), só números, sequências ("qwertyuiop"), repetições e datas. Em vez
    /// de exigir número ou símbolo, que as pessoas põem no fim da palavra. As listas
    /// ficam em Data/EasyPasswords.
    /// </summary>
    public static class EasyPasswords
    {
        // Cabe uma data em volta da palavra ("maria10051985"). Com mais que isso, a
        // senha já não é fácil
        private const int MaxPadding = 8;

        // "Senh@", "@dmin", "jo@0"
        private const int MaxMaskedLetters = 2;

        // "mariajosesilva". Com mais que isso, já é uma frase
        private const int MaxCommonNames = 3;

        // O que separa os números de um telefone, de um CPF ou de uma data
        private const string NumberSeparators = " .,-/()+_:";

        private static readonly FrozenSet<string> CommonWords = Load("Words");
        private static readonly FrozenSet<string> CommonNames = Load("Names");

        private static readonly string[] Sequences = WithReverse(
            "01234567890123456789", "1234567891011121314151617181920", "112233445566778899", "102030405060708090", "147258369", "789456123", "123654789",
            "abcdefghijklmnopqrstuvwxyz", "qwertyuiop", "asdfghjkl", "zxcvbnm", "qwertyuiopasdfghjklzxcvbnm",
            "1q2w3e4r5t6y7u8i9o0p", "q1w2e3r4t5y6u7i8o9p0", "1qaz2wsx3edc4rfv5tgb6yhn7ujm", "1qazxsw23edcvfr4", "zaq12wsxcde34rfv", "1qazwsx", "qazwsxedcrfvtgbyhnujmikolp",
            "123qweasdzxc", "qweasdzxc", "qwerasdfzxcv", "a1b2c3d4e5f6g7h8i9", "1a2b3c4d5e6f7g8h9i", "!@#$%^&*()", "!@#$%¨&*()");

        /// <summary>Só números, com ou sem separadores: telefone, documento, data ou uma conta simples.</summary>
        public static bool HasOnlyNumbers(string password)
        {
            return password.Any(char.IsDigit) && password.All(c => char.IsDigit(c) || NumberSeparators.Contains(c));
        }

        public static bool IsEasy(string password)
        {
            var text = Simplify(password);
            if (WordsOf(text).Any(word => word.Length >= 3 && text.Length - word.Length <= MaxPadding && IsEasyWord(word)))
            {
                return true;
            }

            // "12345678a": um número fácil não melhora com uma ou duas letras em volta
            var characters = string.Concat(text.Where(char.IsLetterOrDigit));
            var digits = string.Concat(characters.Where(char.IsAsciiDigit));
            return IsPattern(text) || IsPattern(characters) || (text.Count(char.IsLetter) <= 2 && IsPattern(digits));
        }

        private static bool IsEasyWord(string word)
        {
            return CommonWords.Contains(word)
                || (word.EndsWith('s') && CommonWords.Contains(word[..^1]))
                || IsMadeOfNames(word, MaxCommonNames)
                || IsPattern(word);
        }

        // "mariajose" é "maria" mais "jose"
        private static bool IsMadeOfNames(string word, int maxNames)
        {
            return word.Length == 0
                || (maxNames > 0 && CommonNames.Any(name => word.StartsWith(name, StringComparison.Ordinal) && IsMadeOfNames(word[name.Length..], maxNames - 1)));
        }

        // Um ou dois caracteres não formam padrão: "47" aparece em alguma sequência
        private static bool IsPattern(string text)
        {
            return text.Length >= 3 && (IsRepetition(text) || Sequences.Any(s => s.Contains(text, StringComparison.Ordinal)) || IsDate(text));
        }

        // "abcabcabc" aparece dentro de si mesma repetida antes do fim
        private static bool IsRepetition(string text) => (text + text).IndexOf(text, 1, StringComparison.Ordinal) < text.Length;

        private static bool IsDate(string text)
        {
            return DateOnly.TryParseExact(text, ["ddMMyyyy", "yyyyMMdd"], CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
                && date.Year is >= 1900 and < 2100;
        }

        private static string Simplify(string text)
        {
            return string.Concat(text.Normalize(NormalizationForm.FormD)
                .Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)).ToLowerInvariant();
        }

        // As palavras que a senha pode esconder: tira o que está em volta ("senha@2026") e
        // desfaz trocas no meio ("p@ssw0rd"). O que encosta na palavra tanto pode ser
        // enfeite ("senha@123") como uma letra trocada ("senh@123")
        private static IEnumerable<string> WordsOf(string text)
        {
            var first = text.TakeWhile(c => !char.IsLetter(c)).Count();
            if (first == text.Length)
            {
                yield break;
            }

            var last = text.Length - 1 - text.Reverse().TakeWhile(c => !char.IsLetter(c)).Count();
            for (var start = first; start >= Math.Max(0, first - MaxMaskedLetters) && (start == first || IsMask(text[start])); start--)
            {
                for (var end = last; end <= Math.Min(text.Length - 1, last + MaxMaskedLetters) && (end == last || IsMask(text[end])); end++)
                {
                    yield return string.Concat(text[start..(end + 1)].Select(Unmask).Where(char.IsLetter));
                }
            }

            // "senha123senha"
            yield return string.Concat(text.Where(char.IsLetter));
        }

        private static bool IsMask(char c) => Unmask(c) != c;

        private static char Unmask(char c) => c switch
        {
            '0' => 'o',
            '1' or '!' => 'i',
            '3' => 'e',
            '4' or '@' => 'a',
            '5' or '$' => 's',
            '7' => 't',
            _ => c,
        };

        private static string[] WithReverse(params string[] sequences)
        {
            return sequences.Concat(sequences.Select(s => string.Concat(s.Reverse()))).ToArray();
        }

        private static FrozenSet<string> Load(string list)
        {
            var name = $"SACA.Data.EasyPasswords.{list}.txt";
            using var stream = typeof(EasyPasswords).Assembly.GetManifestResourceStream(name)
                ?? throw new InvalidOperationException($"Recurso {name} não encontrado");
            using var reader = new StreamReader(stream, Encoding.UTF8);
            return reader.ReadToEnd().Split('\n')
                .Where(line => !line.StartsWith('#'))
                .SelectMany(line => line.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
                .ToFrozenSet();
        }
    }
}
