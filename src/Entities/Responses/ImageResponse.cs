using SACA.Entities;

namespace SACA.Entities.Responses
{
    /// <summary>Imagem como sai na API. UserId é nulo nas imagens compartilhadas.</summary>
    public record ImageResponse(int Id, int CategoryId, int? UserId, string Name, string Url)
    {
        public static ImageResponse From(Image image) => new(image.Id, image.CategoryId, image.UserId, image.Name, image.Url);
    }
}
