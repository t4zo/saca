namespace SACA.Options
{
    public class UserOptions
    {
        public string Email { get; set; } = string.Empty;
        public string UserName { get; set; } = string.Empty;
        public string Password { get; set; } = string.Empty;
        public ICollection<string> Roles { get; set; } = new List<string>();
    }
}