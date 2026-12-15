using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Entities.Responses;
using SACA.Exceptions;
using SACA.Extensions;
using SACA.Repositories.Interfaces;

namespace SACA.Controllers
{
    public class CategoriesController : BaseApiController
    {
        private readonly ICategoryRepository _categoryRepository;

        public CategoriesController(ICategoryRepository categoryRepository)
        {
            _categoryRepository = categoryRepository;
        }

        // Visitantes veem só as categorias comuns com as imagens compartilhadas
        [AllowAnonymous]
        [HttpGet]
        public async Task<ActionResult<List<CategoryResponse>>> GetAll()
        {
            var userId = User.GetId();

            return userId.HasValue
                ? await _categoryRepository.GetUserCategoriesAsync(userId.Value)
                : await _categoryRepository.GetCommonCategoriesWithSharedImagesAsync();
        }

        [HttpGet("{id}")]
        public async Task<ActionResult<CategoryResponse>> Get(int id)
        {
            return await _categoryRepository.GetUserCategoryAsync(CurrentUserId, id) ?? throw new NotFoundException("Categoria não encontrada");
        }
    }
}
