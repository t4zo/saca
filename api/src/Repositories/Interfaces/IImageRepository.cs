using SACA.Entities;
using SACA.Entities.Requests;
using SACA.Entities.Responses;

namespace SACA.Repositories.Interfaces
{
    public interface IImageRepository
    {
        /// <summary>Rastreada, para alterar ou remover.</summary>
        Task<Image?> GetAsync(int imageId);

        /// <summary>Rastreada e só se for do usuário, para alterar ou remover.</summary>
        Task<Image?> GetAsync(int userId, int imageId);

        Task<PagedList<ImageResponse>> GetUserImagesAsync(int userId, PageRequest? page = null);
        Task<ImageResponse?> GetUserImageAsync(int userId, int imageId);
        Task AddAsync(Image image);
        void Remove(Image image);
    }
}
