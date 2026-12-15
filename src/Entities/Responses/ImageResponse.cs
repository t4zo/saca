using SACA.Entities;

namespace SACA.Entities.Responses
{
    /// <summary>
    /// Imagem como sai na API. UserId é nulo nas imagens compartilhadas. Vinda do
    /// banco, Url ainda é o valor gravado: a URL final sai de
    /// <see cref="Interfaces.ImageUrlResolverExtensions.WithResolvedUrl"/>.
    /// </summary>
    public record ImageResponse(int Id, int CategoryId, int? UserId, string Name, string Url)
    {
        public static ImageResponse From(Image image) => new(image.Id, image.CategoryId, image.UserId, image.Name, image.StorageKey);
    }
}
