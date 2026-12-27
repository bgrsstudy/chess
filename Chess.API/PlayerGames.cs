using System.Security.Claims;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Chess.API.Hubs;

public static class PlayerGames
{
    public sealed record PracticeResult(Guid Id, string[] Moves, string Difficulty);

    public static void MapPlayerGames(this WebApplication app)
    {
        var games = app.MapGroup("/api/player/games").RequireAuthorization();
        games.MapGet("", Recent);
        games.MapPost("/practice", SavePractice);
    }

    private static Guid? Player(ClaimsPrincipal user) =>
        Guid.TryParse(user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub"),
            out var id) ? id : null;

    private static async Task<IResult> Recent(ClaimsPrincipal user, ChessDbContext db, CancellationToken ct)
    {
        if (Player(user) is not Guid id) return Results.Unauthorized();
        var games = await db.GameRooms.AsNoTracking()
            .Where(r => r.WhitePlayerId == id || r.BlackPlayerId == id)
            .OrderByDescending(r => r.UpdatedAtUtc).Take(30)
            .Select(r => new {
                r.Code, r.GameStatus, r.UpdatedAtUtc, r.MoveHistory,
                color = r.WhitePlayerId == id ? "White" : "Black",
                turn = r.CurrentTurn == "w" ? "White" : "Black",
                online = r.Mode == GameMode.HumanVsHuman
            }).ToListAsync(ct);
        return Results.Ok(games);
    }

    // Local AI scores are practice only. Never grant currency or competitive wins.
    private static async Task<IResult> SavePractice(PracticeResult input, ClaimsPrincipal user,
        ChessDbContext db, CancellationToken ct)
    {
        if (Player(user) is not Guid id) return Results.Unauthorized();
        if (input.Id == Guid.Empty || input.Moves is not { Length: > 0 and <= 600 } ||
            input.Difficulty is not ("easy" or "medium" or "hard" or "insane" or "unbeatable"))
            return Results.BadRequest();
        var player = await db.Users.SingleOrDefaultAsync(u => u.Id == id && u.IsActive, ct);
        if (player is null) return Results.Unauthorized();
        if (await db.GameRooms.AnyAsync(r => r.Id == input.Id, ct)) return Results.Conflict();

        var board = new ChessBoard { AutoEndgameRules = AutoEndgameRules.All };
        var moves = new List<string>();
        var result = "Draw";
        foreach (var san in input.Moves)
        {
            ct.ThrowIfCancellationRequested();
            if (board.IsEndGame || string.IsNullOrWhiteSpace(san) || san.Length > 12 ||
                !board.TryParseFromSan(san, out var move, true) || !board.Move(move))
                return Results.BadRequest();
            moves.Add(move.San!);
            if (move.IsMate) result = moves.Count % 2 == 1 ? "White wins" : "Black wins";
        }
        if (!board.IsEndGame) return Results.BadRequest();
        db.GameRooms.Add(new GameRoom {
            Id = input.Id, Code = $"AI-{input.Difficulty}-{Guid.NewGuid():N}"[..30],
            WhitePlayerId = id, Mode = GameMode.HumanVsAi, CurrentFen = board.ToFen(),
            CurrentTurn = moves.Count % 2 == 0 ? "w" : "b", GameStatus = result,
            MoveHistory = string.Join(",", moves), Version = moves.Count
        });
        player.ComputerGamesPlayed++;
        if (result == "White wins") player.ComputerGamesWon++;
        await db.SaveChangesAsync(ct);
        return Results.Ok(new { result });
    }
}
