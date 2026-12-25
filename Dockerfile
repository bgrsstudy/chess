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

ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080

ENTRYPOINT ["dotnet", "Chess.API.dll"]
