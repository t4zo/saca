using System.Collections.Generic;

namespace SACA.Tests.Integration;

/// <summary>
/// Usuários semeados só nos testes, pela configuração da factory: o
/// appsettings.json não traz mais usuários nem senhas. Os ids seguem a ordem
/// da lista (o banco começa vazio).
/// </summary>
public static class TestUsers
{
    public const string Password = "prancha-azul-7";

    public static readonly (int Id, string Email, string Role)[] All =
    {
        (1, "superuser@saca.test", "Superuser"),
        (2, "user@saca.test", "User"),
        (3, "user2@saca.test", "User"),
    };

    public static string EmailOf(int id) => All[id - 1].Email;

    public static Dictionary<string, string> AsConfiguration()
    {
        var configuration = new Dictionary<string, string>();
        for (var i = 0; i < All.Length; i++)
        {
            configuration[$"AppOptions:Users:{i}:Email"] = All[i].Email;
            configuration[$"AppOptions:Users:{i}:UserName"] = All[i].Email;
            configuration[$"AppOptions:Users:{i}:Password"] = Password;
            configuration[$"AppOptions:Users:{i}:Roles:0"] = All[i].Role;
        }

        return configuration;
    }
}
