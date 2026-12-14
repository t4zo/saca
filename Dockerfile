# syntax=docker/dockerfile:1

# ---- build ----
FROM mcr.microsoft.com/dotnet/sdk:6.0-jammy AS build
WORKDIR /src

# Restore em camada própria (só refeito quando o .csproj muda); só linux-x64
# para não levar as libs nativas das outras plataformas
COPY src/SACA.csproj ./
RUN dotnet restore -r linux-x64

COPY src/ ./
RUN dotnet publish -c Release -r linux-x64 --self-contained false -o /app --no-restore -p:UseAppHost=false

# ---- runtime ----
FROM mcr.microsoft.com/dotnet/aspnet:6.0-jammy AS final
LABEL maintainer="Tacio de Souza Campos"

# curl apenas para o HEALTHCHECK; usuário sem privilégios para rodar o app
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 app \
    && useradd --system --uid 10001 --gid app --create-home app

WORKDIR /app
COPY --from=build /app ./

# Porta > 1024 porque o processo não roda como root
ENV ASPNETCORE_URLS=http://+:8080 \
    DOTNET_PRINT_TELEMETRY_MESSAGE=false
EXPOSE 8080
USER 10001

# /health verifica o Postgres; start-period cobre as migrations do startup
HEALTHCHECK --interval=10s --timeout=5s --start-period=40s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/health > /dev/null || exit 1

# Commit da imagem, exposto no /health (por último para não invalidar o cache)
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION

ENTRYPOINT ["dotnet", "SACA.dll"]
