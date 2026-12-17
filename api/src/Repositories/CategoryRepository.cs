using Microsoft.EntityFrameworkCore;
using SACA.Data;
using SACA.Entities;
using SACA.Entities.Responses;
using SACA.Repositories.Interfaces;

namespace SACA.Repositories
{
    public class CategoryRepository : ICategoryRepository
    {
        // A categoria 1 não é oferecida a visitantes nem vinculada a novos usuários
        private const int ReservedCategoryId = 1;

        private readonly ApplicationDbContext _context;

        public CategoryRepository(ApplicationDbContext context)
        {
            _context = context;
        }

        public async Task<List<CategoryResponse>> GetUserCategoriesAsync(int userId)
        {
            return await ProjectForUser(_context.Categories, userId).ToListAsync();
        }

        public async Task<CategoryResponse?> GetUserCategoryAsync(int userId, int categoryId)
        {
            return await ProjectForUser(_context.Categories.Where(c => c.Id == categoryId), userId).FirstOrDefaultAsync();
        }

        // Para visitantes anônimos: só as imagens compartilhadas (UserId nulo)
        public async Task<List<CategoryResponse>> GetCommonCategoriesWithSharedImagesAsync()
        {
            return await _context.Categories
                .Where(c => c.Id != ReservedCategoryId)
                .OrderBy(c => c.Id)
                .Select(c => new CategoryResponse(c.Id, c.Name, c.Images
                    .Where(i => i.UserId == null)
                    .OrderBy(i => i.Id)
                    .Select(i => new ImageResponse(i.Id, i.CategoryId, i.UserId, i.Name, i.StorageKey))
                    .ToList()))
                .ToListAsync();
        }

        public async Task<List<Category>> GetCommonCategoriesAsync()
        {
            return await _context.Categories
                .Where(x => x.Id != ReservedCategoryId)
                .ToListAsync();
        }

        public async Task<Category?> GetCategoryAsync(int categoryId)
        {
            return await _context.Categories
                .Include(x => x.ApplicationUsers)
                .FirstOrDefaultAsync(x => x.Id == categoryId);
        }

        private static IQueryable<CategoryResponse> ProjectForUser(IQueryable<Category> categories, int userId)
        {
            return categories
                .OrderBy(c => c.Id)
                .Select(c => new CategoryResponse(c.Id, c.Name, c.Images
                    .Where(i => i.UserId == null || i.UserId == userId)
                    .OrderBy(i => i.Id)
                    .Select(i => new ImageResponse(i.Id, i.CategoryId, i.UserId, i.Name, i.StorageKey))
                    .ToList()));
        }
    }
}
