using SACA.Entities.Responses;

namespace SACA.Interfaces
{
    public interface ICategoryService
    {
        /// <summary>Com usuário: as categorias dele. Sem usuário: as comuns, só com imagens compartilhadas.</summary>
        Task<List<CategoryResponse>> GetCategoriesAsync(int? userId);

        Task<CategoryResponse> GetUserCategoryAsync(int userId, int categoryId);
    }
}
