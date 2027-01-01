using SACA.Entities;
using SACA.Entities.Requests;
using SACA.Entities.Responses;
using SACA.Exceptions;
using SACA.Interfaces;
using SACA.Repositories.Interfaces;
using SACA.Validators;

namespace SACA.Services
{
    /// <summary>
    /// Regras das imagens. Ordem entre banco e S3: o arquivo novo sobe antes de
    /// gravar no banco e o antigo só sai depois; exclusões apagam no banco antes
    /// do S3. Assim uma falha no meio deixa no máximo um arquivo órfão no S3,
    /// nunca uma imagem apontando para um arquivo que não existe.
    /// </summary>
    public class ImageService : IImageService
    {
        private readonly IS3Service _s3Service;
        private readonly ICategoryRepository _categoryRepository;
        private readonly IImageRepository _imageRepository;
        private readonly IUserRepository _userRepository;
        private readonly IUnitOfWork _uow;
        private readonly IImageUrlResolver _urlResolver;

        public ImageService(IS3Service s3Service, ICategoryRepository categoryRepository, IImageRepository imageRepository,
            IUserRepository userRepository, IUnitOfWork uow, IImageUrlResolver urlResolver)
        {
            _s3Service = s3Service;
            _categoryRepository = categoryRepository;
            _imageRepository = imageRepository;
            _userRepository = userRepository;
            _uow = uow;
            _urlResolver = urlResolver;
        }

        public async Task<PagedList<ImageResponse>> GetUserImagesAsync(int userId, PageRequest? page = null)
        {
            var images = await _imageRepository.GetUserImagesAsync(userId, page);
            return images.Map(image => image.WithResolvedUrl(_urlResolver));
        }

        public async Task<ImageResponse> GetUserImageAsync(int userId, int imageId)
        {
            var image = await _imageRepository.GetUserImageAsync(userId, imageId) ?? throw ImageNotFound();
            return image.WithResolvedUrl(_urlResolver);
        }

        public async Task<ImageResponse> CreateUserImageAsync(int userId, ImageUploadRequest upload)
        {
            // Categoria conferida antes do upload, para não deixar arquivo órfão no S3
            var category = await GetCategoryAsync(upload.CategoryId);
            var (file, processed) = await PrepareAsync(upload);
            var user = await _userRepository.GetUserWithCategoriesAsync(userId) ?? throw new UnauthorizedException();

            var image = new Image
            {
                UserId = userId,
                CategoryId = category.Id,
                Name = ImageName(upload, file),
                StorageKey = await _s3Service.UploadUserFileAsync(processed.Content, userId.ToString(), processed.Format, file.FileName),
            };

            if (user.Categories.All(x => x.Id != category.Id))
            {
                category.ApplicationUsers.Add(user);
            }

            await _imageRepository.AddAsync(image);
            await SaveOrDiscardUploadAsync(image.StorageKey);

            return ImageResponse.From(image).WithResolvedUrl(_urlResolver);
        }

        public async Task<ImageResponse> CreateSharedImageAsync(ImageUploadRequest upload)
        {
            var category = await GetCategoryAsync(upload.CategoryId);
            var (file, processed) = await PrepareAsync(upload);

            var image = new Image
            {
                CategoryId = category.Id,
                Name = ImageName(upload, file),
                StorageKey = await _s3Service.UploadCommonFileAsync(processed.Content, processed.Format, file.FileName),
            };

            await _imageRepository.AddAsync(image);
            await SaveOrDiscardUploadAsync(image.StorageKey);

            return ImageResponse.From(image).WithResolvedUrl(_urlResolver);
        }

        public async Task<ImageResponse> UpdateUserImageAsync(int userId, int imageId, ImageUploadRequest upload)
        {
            // Busca pelo dono: uma imagem de outro usuário ou compartilhada é 404
            var image = await _imageRepository.GetAsync(userId, imageId) ?? throw ImageNotFound();

            // Opcional: o app até a 0.4.3 não envia a categoria, e a imagem fica na atual.
            // Conferida antes do upload, para não deixar arquivo órfão no S3
            if (upload.CategoryId != 0)
            {
                image.CategoryId = (await GetCategoryAsync(upload.CategoryId)).Id;
            }

            // Só o nome ou a categoria: não reenvia nem recomprime o arquivo
            if (upload.File is null)
            {
                var name = RequestedName(upload);
                if (name is null && upload.CategoryId == 0)
                {
                    throw new BadRequestException("Envie um arquivo de imagem, um novo nome ou uma categoria");
                }

                image.Name = name ?? image.Name;
                await _uow.SaveChangesAsync();
                return ImageResponse.From(image).WithResolvedUrl(_urlResolver);
            }

            var (file, processed) = await PrepareAsync(upload);

            var oldStorageKey = image.StorageKey;
            image.Name = ImageName(upload, file);
            image.StorageKey = await _s3Service.UploadUserFileAsync(processed.Content, userId.ToString(), processed.Format, file.FileName);

            await SaveOrDiscardUploadAsync(image.StorageKey);
            await _s3Service.RemoveFileAsync(oldStorageKey);

            return ImageResponse.From(image).WithResolvedUrl(_urlResolver);
        }

        public async Task<ImageResponse> RemoveUserImageAsync(int userId, int imageId)
        {
            return await RemoveAsync(await _imageRepository.GetAsync(userId, imageId) ?? throw ImageNotFound());
        }

        public async Task<ImageResponse> RemoveImageAsync(int imageId)
        {
            return await RemoveAsync(await _imageRepository.GetAsync(imageId) ?? throw ImageNotFound());
        }

        private async Task<ImageResponse> RemoveAsync(Image image)
        {
            _imageRepository.Remove(image);
            await _uow.SaveChangesAsync();
            await _s3Service.RemoveFileAsync(image.StorageKey);

            return ImageResponse.From(image).WithResolvedUrl(_urlResolver);
        }

        private async Task<Category> GetCategoryAsync(int categoryId)
        {
            return await _categoryRepository.GetCategoryAsync(categoryId) ?? throw new BadRequestException("Categoria não encontrada");
        }

        // Valida pelo conteúdo e reprocessa: orientação, resize, compressão e remoção do EXIF
        private static async Task<(IFormFile File, ProcessedImage Image)> PrepareAsync(ImageUploadRequest upload)
        {
            var (format, error) = await ImageUploadValidator.ValidateAsync(upload.File);
            if (format is null || upload.File is null)
            {
                throw new BadRequestException(error ?? "Arquivo de imagem não informado");
            }

            using var buffer = new MemoryStream((int)upload.File.Length);
            await upload.File.CopyToAsync(buffer);

            try
            {
                return (upload.File, ImageProcessor.Process(buffer.ToArray(), format, upload.ResizeWidth, upload.ResizeHeight, upload.Compress));
            }
            catch (ImageProcessingException e)
            {
                throw new BadRequestException(e.Message);
            }
        }

        // Se o banco falhar depois do upload, o arquivo recém-enviado é apagado
        private async Task SaveOrDiscardUploadAsync(string uploadedKey)
        {
            try
            {
                await _uow.SaveChangesAsync();
            }
            catch
            {
                await _s3Service.RemoveFileAsync(uploadedKey);
                throw;
            }
        }

        // O campo "name" tem preferência; sem ele, vale o nome do arquivo
        private static string ImageName(ImageUploadRequest upload, IFormFile file)
        {
            return RequestedName(upload) ?? LimitName(Path.GetFileNameWithoutExtension(file.FileName));
        }

        private static string? RequestedName(ImageUploadRequest upload)
        {
            return string.IsNullOrWhiteSpace(upload.Name) ? null : LimitName(upload.Name.Trim());
        }

        // Mesmo limite da coluna no banco
        private static string LimitName(string name) => name.Length > 50 ? name[..50] : name;

        private static NotFoundException ImageNotFound() => new("Imagem não encontrada");
    }
}
