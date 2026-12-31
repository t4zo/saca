# SACA

Prancha de Comunicação Alternativa e Aumentativa (CAA): o app mostra uma grade de imagens e fala o nome de cada uma.

| Pasta | O que é | Tecnologia | Como rodar |
|---|---|---|---|
| `api/` | API REST | .NET 10, PostgreSQL e S3 | [api/README.md](api/README.md) |
| `app/` | App Android e iOS | Flutter 3.50 | [app/README.md](app/README.md) |

O CI tem um workflow por pasta: `.github/workflows/api.yml` (testes, imagem e deploy) e `.github/workflows/app.yml` (análise, testes e builds). Cada um só roda com mudanças na própria pasta. O envio do app para os testes das lojas é o `.github/workflows/app-release.yml`, disparado por uma tag `app-vX.Y.Z` (veja [app/README.md](app/README.md#publicar-nas-lojas)).

## Licença

[Apache-2.0](LICENSE). A licença não autoriza o uso do nome "SACA" nem do logo. A fonte Quicksand é distribuída sob a [SIL Open Font License 1.1](app/assets/fonts/OFL.txt). Os símbolos da prancha vêm do Mulberry Symbols e do OpenMoji e seguem a CC BY-SA 4.0 (veja [docs/SIMBOLOS.md](docs/SIMBOLOS.md)).
