# SACA

App Flutter de Comunicação Alternativa e Aumentativa: uma prancha de imagens que fala o nome de cada imagem ao toque.

## Como rodar

1. Crie os arquivos de ambiente a partir do exemplo (eles não vão para o git):

   ```bash
   cp .env.example .env.development
   cp .env.example .env.production
   ```

   e preencha `API_URL` em cada um. Os valores ficam dentro do app compilado: **não coloque segredos** nesses arquivos.

2. Rode passando o arquivo de ambiente:

   ```bash
   flutter run --dart-define-from-file=.env.development
   ```

   No VS Code, as configurações de `.vscode/launch.json` já passam esse argumento.

3. Para gerar a versão das lojas:

   ```bash
   flutter build appbundle --dart-define-from-file=.env.production
   flutter build ipa --dart-define-from-file=.env.production
   ```

Sem `API_URL`, o app para logo na abertura com uma mensagem explicando o que falta.

## Testes

```bash
flutter test
```

## Plano de melhorias

Veja [docs/PLANO_DE_MELHORIAS.md](docs/PLANO_DE_MELHORIAS.md).
