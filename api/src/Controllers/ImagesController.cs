using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Constants;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Interfaces;

namespace SACA.Controllers
{
    public class ImagesController : BaseApiController
    {
        private readonly IImageService _imageService;

        public ImagesController(IImageService imageService)
        {
            _imageService = imageService;
        }

        [HttpGet]
        public async Task<ActionResult<List<ImageResponse>>> Get([FromQuery] PageRequest paging)
        {
            return WithTotalCount(await _imageService.GetUserImagesAsync(CurrentUserId, paging));
        }

        [HttpGet("{id}")]
        public async Task<ActionResult<ImageResponse>> Get(int id)
        {
            return await _imageService.GetUserImageAsync(CurrentUserId, id);
        }

        [HttpPost]
        public async Task<ActionResult<ImageResponse>> Create([FromForm] ImageUploadRequest upload)
        {
            return await _imageService.CreateUserImageAsync(CurrentUserId, upload);
        }

        [HttpPut("{id}")]
        public async Task<ActionResult<ImageResponse>> Update(int id, [FromForm] ImageUploadRequest upload)
        {
            return await _imageService.UpdateUserImageAsync(CurrentUserId, id, upload);
        }

        [HttpDelete("{id}")]
        public async Task<ActionResult<ImageResponse>> Remove(int id)
        {
            return await _imageService.RemoveUserImageAsync(CurrentUserId, id);
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpPost("superuser")]
        public async Task<ActionResult<ImageResponse>> SuperuserCreateImage([FromForm] ImageUploadRequest upload)
        {
            return await _imageService.CreateSharedImageAsync(upload);
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpDelete("superuser/{id}")]
        public async Task<ActionResult<ImageResponse>> SuperuserRemoveImage(int id)
        {
            return await _imageService.RemoveImageAsync(id);
        }
    }
}
