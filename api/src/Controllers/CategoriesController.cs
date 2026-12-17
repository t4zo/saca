using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Filters;
using SACA.Interfaces;

namespace SACA.Controllers
{
    public class CategoriesController : BaseApiController
    {
        private readonly ICategoryService _categoryService;

        public CategoriesController(ICategoryService categoryService)
        {
            _categoryService = categoryService;
        }

        // Visitantes veem só as categorias comuns com as imagens compartilhadas
        // (com um token que não vale, 401: o cliente precisa renovar a sessão)
        [AllowAnonymous]
        [RejectInvalidToken]
        [HttpGet]
        public async Task<ActionResult<List<CategoryResponse>>> GetAll()
        {
            return await _categoryService.GetCategoriesAsync(User.GetId());
        }

        [HttpGet("{id}")]
        public async Task<ActionResult<CategoryResponse>> Get(int id)
        {
            return await _categoryService.GetUserCategoryAsync(CurrentUserId, id);
        }
    }
}
