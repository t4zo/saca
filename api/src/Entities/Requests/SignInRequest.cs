namespace SACA.Entities.Requests
{
    public record SignInRequest
    {
        public string Email { get; init; } = string.Empty;
        public string Password { get; init; } = string.Empty;
        public bool Remember { get; init; }
    }
}
