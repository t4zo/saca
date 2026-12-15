using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Constants;
using SACA.Entities;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;
using SACA.Validators;

namespace SACA.Controllers
{
    public class ImagesController : BaseApiController
    {
        private readonly IS3Service _s3Service;
        private readonly MapperlyMapper _mapper;
        private readonly ICategoryRepository _categoryRepository;
        private readonly IImageRepository _imageRepository;
        private readonly IUserRepository _userRepository;
        private readonly IUnityOfWork _uow;

        public ImagesController(IS3Service s3Service, MapperlyMapper mapper, ICategoryRepository categoryRepository, IImageRepository imageRepository,
            IUserRepository userRepository, IUnityOfWork uow)
        {
            _s3Service = s3Service;
            _mapper = mapper;
            _categoryRepository = categoryRepository;
            _imageRepository = imageRepository;
            _userRepository = userRepository;
            _uow = uow;
        }

        [HttpGet]
        public async Task<ActionResult<ImageResponse>> Get()
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return NoContent();
            }

            var imageResponse = await _imageRepository.GetUserImageAsync(userId.Value);
            if (imageResponse is null)
            {
                return NotFound();
            }

            return Ok(imageResponse);
        }

        [HttpGet("{id}")]
        public async Task<ActionResult<ImageResponse>> Get(int id)
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return NoContent();
            }

            var imageResponse = await _imageRepository.GetUserImageAsync(userId.Value, id);
            if (imageResponse is null)
            {
                return NotFound();
            }

            return Ok(imageResponse);
        }

        [HttpPost]
        public async Task<ActionResult<ImageResponse>> Create(
            [FromForm] IFormFile file,
            [FromForm] int categoryId,
            [FromForm] int resizeWidth,
            [FromForm] int resizeHeight,
            [FromForm] bool compress
        )
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return NoContent();
            }

            var (format, error) = await ImageUploadValidator.ValidateAsync(file);
            if (format is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            // Categoria conferida antes do upload, para não deixar arquivo órfão no S3
            var category = await _categoryRepository.GetCategoryAsync(categoryId);
            if (category is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = "Categoria não encontrada" });
            }

            var applicationUser = await _userRepository.GetUserCategoryAsync(userId.Value);

            var image = new Image
            {
                UserId = userId.Value,
                CategoryId = categoryId,
                Name = ImageName(file),
                Url = await _s3Service.UploadUserFileAsync(file, applicationUser.Id.ToString(), format)
            };

            if (applicationUser.Categories.All(x => x.Id != category.Id))
            {
                category.ApplicationUsers.Add(applicationUser);
            }

            await _imageRepository.AddAsync(image);
            await _uow.SaveChangesAsync();

            return Ok(_mapper.MapToImageResponse(image));
        }

        [HttpPut("{id}")]
        public async Task<ActionResult<ImageResponse>> Update(
            int id,
            [FromForm] IFormFile file,
            [FromForm] int resizeWidth,
            [FromForm] int resizeHeight,
            [FromForm] bool compress
        )
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return NoContent();
            }

            // Busca pelo dono: antes, qualquer usuário logado substituía (e apagava
            // do S3) a imagem de outro usuário ou uma imagem compartilhada
            var image = await _imageRepository.GetAsync(userId.Value, id);
            if (image is null)
            {
                return NotFound("Image was not found");
            }

            var (format, error) = await ImageUploadValidator.ValidateAsync(file);
            if (format is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            image.Name = ImageName(file);

            await _s3Service.RemoveFileAsync(image.Url);
            image.Url = await _s3Service.UploadUserFileAsync(file, userId.Value.ToString(), format);

            await _uow.SaveChangesAsync();

            return Ok(_mapper.MapToImageResponse(image));
        }

        [HttpDelete("{id}")]
        public async Task<ActionResult<ImageResponse>> Remove(int id)
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return NoContent();
            }

            var image = await _imageRepository.GetAsync(userId.Value, id);
            if (image is null)
            {
                return NotFound();
            }

            await _s3Service.RemoveFileAsync(image.Url);

            _imageRepository.Remove(image);
            await _uow.SaveChangesAsync();

            return Ok(_mapper.MapToImageResponse(image));
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpPost("superuser")]
        public async Task<ActionResult<ImageResponse>> SuperuserCreateImage(
            [FromForm] IFormFile file,
            [FromForm] int categoryId,
            [FromForm] int resizeWidth,
            [FromForm] int resizeHeight,
            [FromForm] bool compress
        )
        {
            var (format, error) = await ImageUploadValidator.ValidateAsync(file);
            if (format is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            if (await _categoryRepository.GetCategoryAsync(categoryId) is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = "Categoria não encontrada" });
            }

            var image = new Image
            {
                CategoryId = categoryId,
                Name = ImageName(file),
                Url = await _s3Service.UploadCommonFileAsync(file, format)
            };

            await _imageRepository.AddAsync(image);
            await _uow.SaveChangesAsync();

            return Ok(_mapper.MapToImageResponse(image));
        }

        [Authorize(Roles = AuthorizationConstants.Roles.Superuser)]
        [HttpDelete("superuser/{id}")]
        public async Task<ActionResult<ImageResponse>> SuperuserRemoveImage(int id)
        {
            var image = await _imageRepository.GetAsync(id);
            if (image is null)
            {
                return NotFound();
            }

            await _s3Service.RemoveFileAsync(image.Url);

            _imageRepository.Remove(image);
            await _uow.SaveChangesAsync();

            return Ok(_mapper.MapToImageResponse(image));
        }

        // resizeWidth, resizeHeight e compress continuam aceitos por compatibilidade
        // com os clientes, mas são ignorados: o resize nunca teve efeito (o resultado
        // era descartado) e expunha o ImageMagick a uploads arbitrários. Será
        // reimplementado na atualização de dependências.
        private static string ImageName(IFormFile file)
        {
            var name = Path.GetFileNameWithoutExtension(file.FileName);
            return name.Length > 50 ? name[..50] : name;
        }
    }
}