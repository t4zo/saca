using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Entities;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Repositories.Interfaces;

namespace SACA.Repositories
{
    public class ImageRepository : IImageRepository
    {
        private readonly ApplicationDbContext _context;

        public ImageRepository(ApplicationDbContext context)
        {
            _context = context;
        }

        public async Task<Image?> GetAsync(int imageId)
        {
            return await _context.Images.FirstOrDefaultAsync(i => i.Id == imageId);
        }

        public async Task<Image?> GetAsync(int userId, int imageId)
        {
            return await _context.Images.FirstOrDefaultAsync(i => i.UserId == userId && i.Id == imageId);
        }

        public Task<PagedList<ImageResponse>> GetUserImagesAsync(int userId, PageRequest? page = null)
        {
            return _context.Images
                .Where(i => i.UserId == userId)
                .OrderBy(i => i.Id)
                .Select(i => new ImageResponse(i.Id, i.CategoryId, i.UserId, i.Name, i.StorageKey))
                .ToPagedListAsync(page);
        }

        public async Task<ImageResponse?> GetUserImageAsync(int userId, int imageId)
        {
            return await _context.Images
                .Where(i => i.UserId == userId && i.Id == imageId)
                .Select(i => new ImageResponse(i.Id, i.CategoryId, i.UserId, i.Name, i.StorageKey))
                .FirstOrDefaultAsync();
        }

        public async Task AddAsync(Image image)
        {
            await _context.Images.AddAsync(image);
        }

        public void Remove(Image image)
        {
            _context.Images.Remove(image);
        }
    }
}
