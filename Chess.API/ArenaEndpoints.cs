using System.Security.Claims;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Chess.API.Hubs;

public static class ArenaEndpoints
{
    public static void MapArena(this WebApplication app)
    {
        var api = app.MapGroup("/api/arena").RequireAuthorization();
        api.MapGet("", async (ClaimsPrincipal principal, ChessDbContext db, Arena arena) =>
        {
            var start = System.Diagnostics.Stopwatch.StartNew();
            if (!Guid.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier), out var id)) return Results.Unauthorized();
            var user = await db.Users.SingleOrDefaultAsync(u => u.Id == id && u.IsActive);
            if (user == null) return Results.Forbid();
            var owner = user.IsEmailVerified && user.Role == UserRole.Owner;
            var categories = await db.Set<Category>().Where(c => owner || c.Enabled).OrderBy(c => c.Stake)
                .Select(c => new { c.Stake, c.Enabled, c.Prize,
                    waiting = db.Set<Seat>().Count(s => s.Stake == c.Stake && s.Room == null && s.Offline == null),
                    playing = db.Set<Seat>().Count(s => s.Stake == c.Stake && s.Room != null) }).ToListAsync();
            object? monitor = null;
            if (owner)
            {
                var log = db.Set<Journal>();
                var searches = await log.CountAsync(j => j.Key.StartsWith("reserve:"));
                monitor = new {
                    online = GameHub.Online,
                    disconnected = await db.Set<Seat>().CountAsync(s => s.Offline != null),
                    active = await db.GameRooms.CountAsync(r => r.Stake != null && (r.GameStatus == "Ready" || r.GameStatus == "InProgress")),
                    completed = await db.GameRooms.CountAsync(r => r.Stake != null && (r.GameStatus == "Draw" || r.GameStatus.EndsWith("wins"))),
                    successPercent = searches == 0 ? 0 : 100.0 * await log.CountAsync(j => j.Key.StartsWith("match:")) / searches,
                    events = await log.Where(j => !j.Key.StartsWith("move:")).OrderByDescending(j => j.At).Take(40).ToListAsync(),
                    latencyMs = start.ElapsedMilliseconds
                };
            }
            return Results.Ok(new { user.Coins, categories, monitor, arena.Grace });
        });
        api.MapPut("", async (Category input, ClaimsPrincipal principal, ChessDbContext db, Arena arena) =>
        {
            if (!Guid.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ||
                !await db.Users.AnyAsync(u => u.Id == id && u.Role == UserRole.Owner && u.IsActive && u.IsEmailVerified)) return Results.Forbid();
            if (input.Stake is < 0 or > 1000000 || input.Prize < 0 || input.Prize > 2 * input.Stake) return Results.BadRequest();
            await arena.Atomic(async () =>
            {
                var old = await db.Set<Category>().FindAsync(input.Stake);
                if (old == null) db.Add(input);
                else db.Entry(old).CurrentValues.SetValues(input);
                db.Add(new Journal { Player = id, Key = "category:" + Guid.NewGuid(), Detail = System.Text.Json.JsonSerializer.Serialize(input) });
                return true;
            });
            return Results.Ok();
        });
    }
}