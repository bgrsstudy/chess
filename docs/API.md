# API Reference (Phase 0)

In `Development`, interactive Swagger UI is available at `/swagger`.

## Endpoints

### `GET /health`

Reports application health separately from database health.

- Returns `200 OK` when both application and PostgreSQL are healthy.
- Returns `503 Service Unavailable` when PostgreSQL is unavailable or unconfigured.

Example response:

```json
{
  "status": "degraded",
  "application": {
    "status": "healthy"
  },
  "database": {
    "status": "unhealthy",
    "provider": "PostgreSQL",
    "message": "Database connection string is not configured."
  },
  "timestamp": "2026-12-25T05:45:00Z"
}
```

### `GET /api/info`

Returns non-sensitive API metadata:

```json
{
  "name": "Chess.API",
  "version": "0.1.0",
  "phase": 0,
  "environment": "Development",
  "timestamp": "2026-12-25T05:45:00Z"
}
```

## Future SignalR Integration Point

SignalR services are registered in DI for future multiplayer rooms. Hub methods will be added in a later phase.
