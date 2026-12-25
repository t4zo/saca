using System.Buffers;

namespace SACA.Services
{
    /// <summary>
    /// Nome da pessoa, como o app pede no cadastro. Só aparece na tela: quem
    /// identifica a conta é o e-mail, então duas pessoas podem ter o mesmo nome.
    /// </summary>
    public static class PersonName
    {
        public const int MaxLength = 256;

        // Espaço, apóstrofo (D'Ávila; o iPhone digita ’) e as letras acentuadas do
        // alfabeto latino, até U+017F. Uma lista fechada, e não "qualquer caractere",
        // deixa de fora quebras de linha e < >
        private static readonly SearchValues<char> AllowedCharacters = SearchValues.Create(
            string.Concat(Enumerable.Range(0, 0x180).Select(code => (char)code).Where(char.IsLetter)) + "0123456789-._@+ '’");

        /// <summary>Sem espaços nas pontas, e com "é" digitado como "e" + acento separado virando uma letra só.</summary>
        public static string Normalize(string name) => name.Trim().Normalize();

        /// <summary>Mensagem para o app quando o nome não pode ser usado; <c>null</c> quando pode.</summary>
        public static string? GetError(string name)
        {
            if (name.Length > MaxLength)
            {
                return $"O nome pode ter no máximo {MaxLength} caracteres.";
            }

            return name.AsSpan().ContainsAnyExcept(AllowedCharacters)
                ? $"Nome '{name}' é inválido. Use letras, números, espaços e os sinais - . _ @ + '."
                : null;
        }
    }
}
