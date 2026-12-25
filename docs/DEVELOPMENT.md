# Development Guide

## Required Software

- .NET 10 SDK (`10.0.x`, pinned in `global.json`)
- Node.js 20+ and npm
- Git
- PostgreSQL or Supabase project (for live DB connectivity)

## Running the Backend

```powershell
dotnet restore Chess.sln
dotnet build Chess.sln
dotnet run --project Chess.API
```

## Running the Frontend

```powershell
cd frontend/chess-web
npm install
npm run dev
```

Copy `frontend/chess-web/.env.example` to `.env.local` if you need to override the local API base URL.

## Running Tests

Backend:
```powershell
dotnet test Chess.sln
```

Frontend:
```powershell
cd frontend/chess-web
npm test -- --run
```

## Git Workflow

- Never commit `.env`, `.env.local`, credentials, or database passwords.
- Use conventional commit messages (e.g., `chore: ...`, `feat: ...`, `fix: ...`).
- Keep `.idea` user-specific files untracked.
