# SACA (monorepo)

- `api/`: API .NET 10 (ASP.NET Core, EF Core, PostgreSQL e S3). A partir de `api/`: `dotnet build SACA.sln` e `dotnet test SACA.sln` (os testes de integração usam Docker, via Testcontainers).
- `app/`: app Flutter 3.50 para Android e iOS. A partir de `app/`: `flutter pub get`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze` e `flutter test`.
- Publicação do app: a tag `app-vX.Y.Z` dispara `.github/workflows/app-release.yml`, que usa o fastlane de `app/android/fastlane` e `app/ios/fastlane` e envia para o teste interno da Google Play e para o TestFlight. A versão vem do `app/pubspec.yaml`. O TestFlight só roda com a variável de repositório `IOS_RELEASE_ENABLED=true` (hoje desligado).

## Contrato entre a API e o app

- Versões antigas do app continuam instaladas nos aparelhos. A API precisa continuar compatível com elas: campos e rotas novos são aditivos, e nada é removido enquanto uma versão publicada depender disso.
- Uma mudança que envolve os dois lados vai num PR só, com os testes dos dois.
- A API vai ao ar no merge (deploy automático). O app só depois, quando a versão nova for publicada nas lojas.
