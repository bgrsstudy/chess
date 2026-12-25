# Chess — Online Multiplayer Chess (Phase 0 Foundation)

Phase 0 establishes the clean architecture .NET 10 backend, PostgreSQL/Supabase EF Core foundation, React + TypeScript + Vite frontend shell, automated tests, and documentation.

## Tech Stack

- **Backend:** ASP.NET Core Web API (.NET 10 / `net10.0`), EF Core 10, Npgsql 10, Swashbuckle (OpenAPI/Swagger), SignalR placeholder
- **Database:** PostgreSQL (Supabase-hosted preferred)
- **Frontend:** React, TypeScript, Vite, Tailwind CSS, React Router, ESLint, Prettier
- **Testing:** xUnit + `WebApplicationFactory` (backend), Vitest + React Testing Library (frontend)

## Project Structure

```text
D:\CHESS
├── Chess.sln
├── global.json                  # Pins .NET 10 SDK
├── Directory.Build.props        # Enforces net10.0, nullable, implicit usings
├── Chess.Domain/                # Entities & domain abstractions
├── Chess.Application/           # Application services, interfaces & options
├── Chess.Infrastructure/        # EF Core ChessDbContext, PostgreSQL & migrations
├── Chess.API/                   # ASP.NET Core Web API, middleware, endpoints
├── Chess.Tests/                 # xUnit automated tests
├── frontend/chess-web/          # React + TypeScript + Vite + Tailwind app
└── docs/                        # Architecture, database, API, development guides
```

## Quick Start

1. Configure `ConnectionStrings__DefaultConnection` (see [docs/DATABASE.md](docs/DATABASE.md)).
2. Start backend:
   ```powershell
   dotnet run --project Chess.API
   ```
3. Start frontend:
   ```powershell
   cd frontend/chess-web
   npm install
   npm run dev
   ```

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Database & Migrations](docs/DATABASE.md)
- [API Reference](docs/API.md)
- [Development Guide](docs/DEVELOPMENT.md)
