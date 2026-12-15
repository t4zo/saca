using SACA.Validators;

namespace SACA.Interfaces
{
    public interface IS3Service
    {
        /// <summary>Envia uma imagem compartilhada. Falhas do S3 propagam como exceção.</summary>
        Task<string> UploadCommonFileAsync(byte[] content, DetectedImageFormat format, string originalName);

        /// <summary>Envia uma imagem do usuário. Falhas do S3 propagam como exceção.</summary>
        Task<string> UploadUserFileAsync(byte[] content, string userId, DetectedImageFormat format, string originalName);

        Task<string> UploadCommonSeedFileAsync(string base64Png, string keyName);

        /// <summary>Remove o arquivo da URL. Limpeza: falhas são registradas e não propagam.</summary>
        Task RemoveFileAsync(string url);

        /// <summary>Remove todos os arquivos do usuário. Limpeza: falhas são registradas e não propagam.</summary>
        Task RemoveFolderAsync(string userId);
    }
}
