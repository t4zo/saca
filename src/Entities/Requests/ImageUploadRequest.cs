namespace SACA.Entities.Requests
{
    /// <summary>
    /// Upload de imagem (multipart). ResizeWidth/ResizeHeight limitam o tamanho
    /// (0 = sem limite; nunca amplia) e Compress reduz a qualidade de JPEG/WebP.
    /// </summary>
    public record ImageUploadRequest(IFormFile? File, int CategoryId, int ResizeWidth, int ResizeHeight, bool Compress);
}
