# syntax=docker/dockerfile:1

# ---- build ----
FROM mcr.microsoft.com/dotnet/sdk:10.0-noble AS build
WORKDIR /src

# Restore em camada própria (só refeito quando o .csproj ou as versões mudam);
# só linux-x64 para não levar as libs nativas das outras plataformas
COPY global.json Directory.Build.props Directory.Packages.props ./
COPY src/SACA.csproj src/
RUN dotnet restore src/SACA.csproj -r linux-x64

COPY src/ src/
RUN dotnet publish src/SACA.csproj -c Release -r linux-x64 --self-contained false -o /app --no-restore -p:UseAppHost=false

# ---- runtime ----
FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble AS final
LABEL maintainer="Tacio de Souza Campos"

# curl apenas para o HEALTHCHECK
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app ./

# Porta > 1024 porque o processo não roda como root
ENV ASPNETCORE_URLS=http://+:8080 \
    DOTNET_PRINT_TELEMETRY_MESSAGE=false
EXPOSE 8080

# Usuário sem privilégios que já vem na imagem (app, UID 1654)
USER $APP_UID

# /health/live só confere o processo: uma oscilação do Postgres não derruba o
# container. O /health completo (banco + versão) é o que o deploy confere.
# start-period cobre as migrations do startup
HEALTHCHECK --interval=10s --timeout=5s --start-period=40s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/health/live > /dev/null || exit 1

# Commit da imagem, exposto no /health (por último para não invalidar o cache)
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION

ENTRYPOINT ["dotnet", "SACA.dll"]
