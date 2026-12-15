using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SACA.Constants;
using SACA.Entities;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Extensions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;
using SACA.Services;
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
        public async Task<ActionResult<List<ImageResponse>>> Get()
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return Unauthorized();
            }

            // Antes devolvia só a primeira imagem do usuário
            return await _imageRepository.GetUserImagesAsync(userId.Value);
        }

        [HttpGet("{id}")]
        public async Task<ActionResult<ImageResponse>> Get(int id)
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return Unauthorized();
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
                return Unauthorized();
            }

            // Categoria conferida antes do upload, para não deixar arquivo órfão no S3
            var category = await _categoryRepository.GetCategoryAsync(categoryId);
            if (category is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = "Categoria não encontrada" });
            }

            var (processed, error) = await PrepareAsync(file, resizeWidth, resizeHeight, compress);
            if (processed is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            var applicationUser = await _userRepository.GetUserCategoryAsync(userId.Value);

            var image = new Image
            {
                UserId = userId.Value,
                CategoryId = categoryId,
                Name = ImageName(file),
                Url = await _s3Service.UploadUserFileAsync(processed.Content, applicationUser.Id.ToString(), processed.Format, file.FileName)
            };

            if (applicationUser.Categories.All(x => x.Id != category.Id))
            {
                category.ApplicationUsers.Add(applicationUser);
            }

            await _imageRepository.AddAsync(image);
            await SaveOrDiscardUploadAsync(image.Url);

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
                return Unauthorized();
            }

            // Busca pelo dono: antes, qualquer usuário logado substituía (e apagava
            // do S3) a imagem de outro usuário ou uma imagem compartilhada
            var image = await _imageRepository.GetAsync(userId.Value, id);
            if (image is null)
            {
                return NotFound("Image was not found");
            }

            var (processed, error) = await PrepareAsync(file, resizeWidth, resizeHeight, compress);
            if (processed is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            // Novo arquivo primeiro, banco depois e só então o arquivo antigo sai:
            // uma falha no meio nunca deixa a imagem apontando para um arquivo apagado
            var oldUrl = image.Url;
            image.Name = ImageName(file);
            image.Url = await _s3Service.UploadUserFileAsync(processed.Content, userId.Value.ToString(), processed.Format, file.FileName);

            await SaveOrDiscardUploadAsync(image.Url);
            await _s3Service.RemoveFileAsync(oldUrl);

            return Ok(_mapper.MapToImageResponse(image));
        }

        [HttpDelete("{id}")]
        public async Task<ActionResult<ImageResponse>> Remove(int id)
        {
            var userId = User.GetId();
            if (!userId.HasValue)
            {
                return Unauthorized();
            }

            var image = await _imageRepository.GetAsync(userId.Value, id);
            if (image is null)
            {
                return NotFound();
            }

            // Banco primeiro: se o S3 falhar sobra só um arquivo órfão, nunca uma
            // imagem no banco apontando para um arquivo que não existe
            _imageRepository.Remove(image);
            await _uow.SaveChangesAsync();
            await _s3Service.RemoveFileAsync(image.Url);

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
            if (await _categoryRepository.GetCategoryAsync(categoryId) is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = "Categoria não encontrada" });
            }

            var (processed, error) = await PrepareAsync(file, resizeWidth, resizeHeight, compress);
            if (processed is null)
            {
                return BadRequest(new ProblemDetails { Title = nameof(BadRequest), Detail = error });
            }

            var image = new Image
            {
                CategoryId = categoryId,
                Name = ImageName(file),
                Url = await _s3Service.UploadCommonFileAsync(processed.Content, processed.Format, file.FileName)
            };

            await _imageRepository.AddAsync(image);
            await SaveOrDiscardUploadAsync(image.Url);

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

            _imageRepository.Remove(image);
            await _uow.SaveChangesAsync();
            await _s3Service.RemoveFileAsync(image.Url);

            return Ok(_mapper.MapToImageResponse(image));
        }

        // Valida pelo conteúdo e reprocessa: orientação, resize (resizeWidth/
        // resizeHeight, 0 = sem limite, nunca amplia), compressão e remoção do EXIF
        private static async Task<(ProcessedImage Image, string Error)> PrepareAsync(IFormFile file, int maxWidth, int maxHeight, bool compress)
        {
            var (format, error) = await ImageUploadValidator.ValidateAsync(file);
            if (format is null)
            {
                return (null, error);
            }

            using var buffer = new MemoryStream((int)file.Length);
            await file.CopyToAsync(buffer);

            try
            {
                return (ImageProcessor.Process(buffer.ToArray(), format, maxWidth, maxHeight, compress), null);
            }
            catch (ImageProcessingException e)
            {
                return (null, e.Message);
            }
        }

        // Se o banco falhar depois do upload, o arquivo recém-enviado é apagado
        private async Task SaveOrDiscardUploadAsync(string uploadedUrl)
        {
            try
            {
                await _uow.SaveChangesAsync();
            }
            catch
            {
                await _s3Service.RemoveFileAsync(uploadedUrl);
                throw;
            }
        }

        private static string ImageName(IFormFile file)
        {
            var name = Path.GetFileNameWithoutExtension(file.FileName);
            return name.Length > 50 ? name[..50] : name;
        }
    }
}