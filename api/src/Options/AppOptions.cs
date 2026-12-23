namespace SACA.Options
{
    public class AppOptions
    {
        public TokenOptions Token { get; set; } = new();
        public ICollection<string> Roles { get; set; } = new List<string>();
        public ICollection<UserOptions> Users { get; set; } = new List<UserOptions>();
    }
}