using SACA.Entities;
using SACA.Entities.Responses;

namespace SACA.Repositories.Interfaces
{
    public interface ICategoryRepository
    {
        /// <summary>Todas as categorias, com as imagens compartilhadas e as do usuário.</summary>
        Task<List<CategoryResponse>> GetUserCategoriesAsync(int userId);

        Task<CategoryResponse?> GetUserCategoryAsync(int userId, int categoryId);

        /// <summary>Categorias comuns (exceto a 1), só com as imagens compartilhadas.</summary>
        Task<List<CategoryResponse>> GetCommonCategoriesWithSharedImagesAsync();

        /// <summary>Categorias comuns, rastreadas, para vincular a um novo usuário.</summary>
        Task<List<Category>> GetCommonCategoriesAsync();

        Task<Category?> GetCategoryAsync(int categoryId);
    }
}
