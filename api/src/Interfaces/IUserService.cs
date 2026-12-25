using SACA.Entities.Requests;
using SACA.Entities.Responses;

namespace SACA.Interfaces
{
    public interface IUserService
    {
        Task<UserResponse> LogInAsync(string usernameOrEmail, string password, bool remember = false);
        Task<UserResponse> RefreshAsync(string refreshToken);
        Task SignOutAsync(string refreshToken);
        Task<UserResponse> SignUpAsync(SignUpRequest signUpRequest);
        Task<UserResponse> ChangePasswordAsync(int userId, ChangePasswordRequest request);
        Task RequestPasswordResetAsync(string email);
        Task<UserResponse> ResetPasswordAsync(ResetPasswordRequest request);
        Task<UserResponse> GetUserAsync(int userId);
        Task<PagedList<UserResponse>> GetUsersAsync(PageRequest? page = null);
        Task<UserResponse> RemoveAsync(int userId);
    }
}
