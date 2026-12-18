using SACA.Entities.Responses;

namespace SACA.Interfaces
{
    /// <summary>
    /// Converte o que está gravado na imagem (a chave do objeto no S3, ou a URL
    /// absoluta das imagens gravadas antes) na URL entregue ao cliente.
    /// </summary>
    public interface IImageUrlResolver
    {
        /// <summary>Chave do objeto no bucket; nula se o valor apontar para fora dele.</summary>
        string? ToKey(string? storedValue);

        /// <summary>URL pública (ou pré-assinada) do objeto; URLs externas saem como estão.</summary>
        string ToUrl(string storedValue);
    }

    public static class ImageUrlResolverExtensions
    {
        public static ImageResponse WithResolvedUrl(this ImageResponse image, IImageUrlResolver resolver)
        {
            return image with { Url = resolver.ToUrl(image.Url) };
        }

        public static CategoryResponse WithResolvedUrls(this CategoryResponse category, IImageUrlResolver resolver)
        {
            return category with { Images = category.Images.Select(image => image.WithResolvedUrl(resolver)).ToList() };
        }
    }
}
