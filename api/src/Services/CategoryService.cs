using SACA.Entities.Responses;
using SACA.Exceptions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;

namespace SACA.Services
{
    public class CategoryService : ICategoryService
    {
        private readonly ICategoryRepository _categoryRepository;
        private readonly IImageUrlResolver _urlResolver;

        public CategoryService(ICategoryRepository categoryRepository, IImageUrlResolver urlResolver)
        {
            _categoryRepository = categoryRepository;
            _urlResolver = urlResolver;
        }

        public async Task<List<CategoryResponse>> GetCategoriesAsync(int? userId)
        {
            var categories = userId.HasValue
                ? await _categoryRepository.GetUserCategoriesAsync(userId.Value)
                : await _categoryRepository.GetCommonCategoriesWithSharedImagesAsync();

            return categories.Select(category => category.WithResolvedUrls(_urlResolver)).ToList();
        }

        public async Task<CategoryResponse> GetUserCategoryAsync(int userId, int categoryId)
        {
            var category = await _categoryRepository.GetUserCategoryAsync(userId, categoryId) ?? throw new NotFoundException("Categoria não encontrada");
            return category.WithResolvedUrls(_urlResolver);
        }
    }
}
