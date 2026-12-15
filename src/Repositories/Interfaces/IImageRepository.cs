using SACA.Entities;
using SACA.Entities.Responses;

namespace SACA.Repositories.Interfaces
{
    public interface IImageRepository
    {
        Task<Image> GetAsync(int imageId);
        Task<Image> GetAsync(int userId, int imageId);
        Task AddAsync(Image image);
        void Remove(Image image);
        Task<List<ImageResponse>> GetUserImagesAsync(int userId);
        Task<ImageResponse> GetUserImageAsync(int userId, int imageId);
    }
}
