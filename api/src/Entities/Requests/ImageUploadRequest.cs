namespace SACA.Entities.Requests
{
    /// <summary>
    /// Upload de imagem (multipart). ResizeWidth/ResizeHeight limitam o tamanho
    /// (0 = sem limite; nunca amplia) e Compress reduz a qualidade de JPEG/WebP.
    /// Name é opcional: sem ele, o nome vem do nome do arquivo. Na atualização,
    /// File e CategoryId também são opcionais: sem File, só o nome e a categoria
    /// mudam; sem CategoryId (0), a imagem continua na categoria atual.
    /// </summary>
    public record ImageUploadRequest(IFormFile? File, int CategoryId, int ResizeWidth, int ResizeHeight, bool Compress, string? Name = null);
}
