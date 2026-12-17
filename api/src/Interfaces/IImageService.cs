using SACA.Entities.Requests;
using SACA.Entities.Responses;

namespace SACA.Interfaces
{
    public interface IImageService
    {
        Task<PagedList<ImageResponse>> GetUserImagesAsync(int userId, PageRequest? page = null);
        Task<ImageResponse> GetUserImageAsync(int userId, int imageId);
        Task<ImageResponse> CreateUserImageAsync(int userId, ImageUploadRequest upload);
        Task<ImageResponse> CreateSharedImageAsync(ImageUploadRequest upload);
        Task<ImageResponse> UpdateUserImageAsync(int userId, int imageId, ImageUploadRequest upload);
        Task<ImageResponse> RemoveUserImageAsync(int userId, int imageId);
        Task<ImageResponse> RemoveImageAsync(int imageId);
    }
}
