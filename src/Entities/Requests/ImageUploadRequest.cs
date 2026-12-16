namespace SACA.Entities.Requests
{
    /// <summary>
    /// Upload de imagem (multipart). ResizeWidth/ResizeHeight limitam o tamanho
    /// (0 = sem limite; nunca amplia) e Compress reduz a qualidade de JPEG/WebP.
    /// Name é opcional: sem ele, o nome vem do nome do arquivo. Na atualização,
    /// File também é opcional: só com Name, a imagem é apenas renomeada.
    /// </summary>
    public record ImageUploadRequest(IFormFile? File, int CategoryId, int ResizeWidth, int ResizeHeight, bool Compress, string? Name = null);
}
