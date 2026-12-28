FROM node:22-bookworm-slim AS web
WORKDIR /web
COPY frontend/chess-web/package*.json ./
RUN npm ci
COPY frontend/chess-web/index.html frontend/chess-web/tsconfig.json frontend/chess-web/vite.config.ts ./
COPY frontend/chess-web/src/ src/
COPY frontend/chess-web/public/ public/
RUN VITE_API_BASE_URL="" npm run build
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

COPY Directory.Build.props global.json Chess.slnx ./
COPY Chess.Domain/Chess.Domain.csproj Chess.Domain/
COPY Chess.Application/Chess.Application.csproj Chess.Application/
COPY Chess.Infrastructure/Chess.Infrastructure.csproj Chess.Infrastructure/
COPY Chess.API/Chess.API.csproj Chess.API/

RUN dotnet restore Chess.API/Chess.API.csproj

COPY Chess.Domain/ Chess.Domain/
COPY Chess.Application/ Chess.Application/
COPY Chess.Infrastructure/ Chess.Infrastructure/
COPY Chess.API/ Chess.API/

RUN dotnet publish Chess.API/Chess.API.csproj -c Release -o /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app

# Install real Stockfish UCI binary for server-side OWNER-only analysis
RUN apt-get update && apt-get install -y --no-install-recommends stockfish && rm -rf /var/lib/apt/lists/*

COPY --from=build /app/publish .
COPY --from=web /web/dist/ ./wwwroot/
COPY android-downloads/*.apk ./wwwroot/

ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080

ENTRYPOINT ["dotnet", "Chess.API.dll"]
