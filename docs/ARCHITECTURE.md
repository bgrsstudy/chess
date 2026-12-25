# Architecture

The solution follows Clean Architecture with strict inward dependency direction:

- **Chess.Domain**: Core entities, value objects, and base types (`BaseEntity` with UUID primary key and UTC timestamps). No framework or infrastructure dependencies.
- **Chess.Application**: Interfaces (`IDatabaseHealthService`, `IChessDbContext`), configuration options (`CorsOptions`), and DI registration (`AddApplication`). References `Chess.Domain`.
- **Chess.Infrastructure**: EF Core 10 `ChessDbContext`, Npgsql provider, database health check implementation, migrations, and DI registration (`AddInfrastructure`). References `Chess.Application` and `Chess.Domain`.
- **Chess.API**: ASP.NET Core Web API host, middleware (global exception handler, request logging), endpoints (`GET /health`, `GET /api/info`), Swagger/OpenAPI (development only), CORS, and future SignalR integration point (`/hubs/game` placeholder). References `Chess.Application` and `Chess.Infrastructure`.
- **Chess.Tests**: xUnit integration and unit tests covering API startup, health/info endpoints, config validation, database health reporting, exception handling, CORS, and DI resolution.

## Future Phases

- **Phase 1**: Authentication, JWT, PostgreSQL user/role storage, and `OWNER` authorization.
- **Multiplayer**: SignalR hub methods for Human vs Human rooms.
- **AI**: Server-side permission-gated Stockfish and Nemotron integration.
