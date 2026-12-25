# Database & Migrations

PostgreSQL is the only application database. The preferred host is a Supabase-hosted PostgreSQL instance.

## Configuration

Set the connection string via environment variable (never commit credentials or expose them to the frontend):

```powershell
$env:ConnectionStrings__DefaultConnection = "Host=<host>;Port=5432;Database=postgres;Username=<user>;Password=<password>;SSL Mode=Require;Trust Server Certificate=true"
```

See `.env.example` for placeholder values.

## Schema Conventions

- UUID primary keys (`Guid`)
- UTC timestamps (`DateTimeOffset` / `timestamp with time zone`)
- Explicit indexes, foreign keys, and constraints via EF Core Fluent API

## EF Core Migrations

Generate a new migration:

```powershell
dotnet ef migrations add <MigrationName> --project Chess.Infrastructure --startup-project Chess.API
```

Apply migrations to the configured PostgreSQL database:

```powershell
dotnet ef database update --project Chess.Infrastructure --startup-project Chess.API
```

## Connectivity Check

`GET /health` checks PostgreSQL connectivity via `IDatabaseHealthService` (`CanConnectAsync`). When credentials are missing or the database is unreachable, `database.status` reports `unhealthy` while `application.status` reports `healthy`.
