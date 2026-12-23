using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SACA.Migrations
{
    /// <summary>
    /// Liga o bloqueio por tentativas de senha erradas (lockout) nas contas já
    /// existentes: elas foram criadas com Lockout.AllowedForNewUsers = false, e a
    /// opção só vale para contas novas. Só dados; o esquema não muda.
    /// </summary>
    public partial class EnableLockoutForExistingUsers : Migration
    {
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql(@"UPDATE ""AspNetUsers"" SET lockout_enabled = TRUE WHERE lockout_enabled = FALSE;");
        }

        protected override void Down(MigrationBuilder migrationBuilder)
        {
            // Sem volta: reverter desligaria a proteção contra força bruta
        }
    }
}
