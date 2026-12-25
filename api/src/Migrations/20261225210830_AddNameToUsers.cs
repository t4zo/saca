using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SACA.Migrations
{
    /// <summary>
    /// Separa o nome da pessoa do UserName, que é único. O user_name das contas
    /// existentes fica como está: a versão anterior da API ainda o usa como nome.
    /// A exceção é quem usou o e-mail de outra pessoa como nome: como o UserName
    /// passa a ser o e-mail, isso impediria a dona do e-mail de se cadastrar.
    /// </summary>
    public partial class AddNameToUsers : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "name",
                table: "AspNetUsers",
                type: "character varying(256)",
                maxLength: 256,
                nullable: true);

            migrationBuilder.Sql(@"UPDATE ""AspNetUsers"" SET name = user_name;");

            // O "#" não era aceito em nomes, então não há como repetir um user_name existente
            migrationBuilder.Sql(@"UPDATE ""AspNetUsers"" SET user_name = 'conta#' || id, normalized_user_name = 'CONTA#' || id
                WHERE user_name LIKE '%@%' AND normalized_user_name IS DISTINCT FROM normalized_email;");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "name",
                table: "AspNetUsers");
        }
    }
}
