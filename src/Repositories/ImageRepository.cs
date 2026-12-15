using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Entities;
using SACA.Entities.Responses;
using SACA.Repositories.Interfaces;

namespace SACA.Repositories
{
    public class ImageRepository : IImageRepository
    {
        private readonly ApplicationDbContext _context;
        private readonly MapperlyMapper _mapper;

        public ImageRepository(ApplicationDbContext context, MapperlyMapper mapper)
        {
            _context = context;
            _mapper = mapper;
        }

        public async Task<Image> GetAsync(int imageId)
        {
            return await _context.Images.FirstOrDefaultAsync(i => i.Id == imageId);
        }
        
        // Rastreada: usada para atualizar e remover a imagem do próprio usuário
        public async Task<Image> GetAsync(int userId, int imageId)
        {
            return await _context.Images
                .Where(x => x.UserId == userId && x.Id == imageId)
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

        public async Task<List<ImageResponse>> GetUserImagesAsync(int userId)
        {
            var images = await _context.Images
                .AsNoTracking()
                .Where(x => x.UserId == userId)
                .OrderBy(x => x.Id)
                .ToListAsync();

            return images.Select(_mapper.MapToImageResponse).ToList();
        }

        public async Task<ImageResponse> GetUserImageAsync(int userId, int imageId)
        {
            var image = await _context.Images
                .AsNoTracking()
                .Where(x => x.UserId == userId && x.Id == imageId)
                .FirstOrDefaultAsync();

            return _mapper.MapToImageResponse(image);
        }
    }
}
