using SACA.Validators;

namespace SACA.Interfaces
{
    public interface IS3Service
    {
        // Os uploads devolvem a chave do objeto, que é o que vai para o banco; a
        // URL é montada na leitura (IImageUrlResolver)

        /// <summary>Envia uma imagem compartilhada. Falhas do S3 propagam como exceção.</summary>
        Task<string> UploadCommonFileAsync(byte[] content, DetectedImageFormat format, string originalName);

        /// <summary>Envia uma imagem do usuário. Falhas do S3 propagam como exceção.</summary>
        Task<string> UploadUserFileAsync(byte[] content, string userId, DetectedImageFormat format, string originalName);

        /// <summary>Envia uma imagem da prancha inicial, com endereço fixo dentro de shared/.</summary>
        Task<string> UploadCommonSeedFileAsync(byte[] png, string path, CancellationToken cancellationToken = default);

        /// <summary>
        /// Remove o arquivo pela chave (ou pela URL antiga, se for deste bucket).
        /// Limpeza: falhas são registradas e não propagam.
        /// </summary>
        Task RemoveFileAsync(string storedValue);

        /// <summary>Remove todos os arquivos do usuário. Limpeza: falhas são registradas e não propagam.</summary>
        Task RemoveFolderAsync(string userId);
    }
}
