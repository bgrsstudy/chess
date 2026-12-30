using Chess.Application.Common.Interfaces;
using Chess.Domain.Entities;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Chess.Infrastructure.Services;

public sealed class GameRoomService : IGameRoomService
{
    private readonly ChessDbContext _dbContext;

    public GameRoomService(ChessDbContext dbContext)
    {
        _dbContext = dbContext;
    }

    public async Task<RoomJoinResult> CreateOrJoinRoomAsync(
        string roomCode,
        Guid playerId,
        string? preferredColor,
        CancellationToken ct = default)
    {
        var code = NormalizeCode(roomCode);
        var pref = NormalizeColor(preferredColor);

        var room = await _dbContext.GameRooms.FirstOrDefaultAsync(r => r.Code == code, ct);
        if (room is null)
        {
            room = new GameRoom
            {
                Code = code,
                CurrentTurn = "w",
                CurrentFen = GameRoom.InitialFen,
                GameStatus = "Waiting",
                MoveHistory = string.Empty,
                Version = 0
            };

            if (pref == "b")
                room.BlackPlayerId = playerId;
            else
                room.WhitePlayerId = playerId;

            _dbContext.GameRooms.Add(room);
            await _dbContext.SaveChangesAsync(ct);

            var assigned = room.WhitePlayerId == playerId ? "w" : "b";
            return new RoomJoinResult(true, null, code, assigned, ToSnapshot(room));
        }

        if (room.Mode != Domain.Enums.GameMode.HumanVsHuman)
            return new RoomJoinResult(false, "Not a multiplayer room.", code, "", null);

        // Reconnecting player retains original assigned color.
        if (room.WhitePlayerId == playerId)
            return new RoomJoinResult(true, null, code, "w", ToSnapshot(room));
        if (room.BlackPlayerId == playerId)
            return new RoomJoinResult(true, null, code, "b", ToSnapshot(room));

        // Room already full.
        if (room.WhitePlayerId is not null && room.BlackPlayerId is not null)
            return new RoomJoinResult(false, "Room is already full.", code, "", ToSnapshot(room));

        // Assign the remaining open color (never allow two players to control the same color).
        string assignedColor;
        if (room.WhitePlayerId is null)
        {
            room.WhitePlayerId = playerId;
            assignedColor = "w";
        }
        else
        {
            room.BlackPlayerId = playerId;
            assignedColor = "b";
        }

        room.GameStatus = "InProgress";
        room.UpdatedAtUtc = DateTimeOffset.UtcNow;
        room.Version++;
        await _dbContext.SaveChangesAsync(ct);

        return new RoomJoinResult(true, null, code, assignedColor, ToSnapshot(room));
    }

    public async Task<MoveResult> SubmitMoveAsync(
        string roomCode,
        Guid playerId,
        string pieceColor,
        string moveNotation,
        int expectedVersion,
        CancellationToken ct = default)
    {
        var code = NormalizeCode(roomCode);
        var color = NormalizeColor(pieceColor);

        // Arena already loaded the room under the transaction's move lock.
        var tracked = _dbContext.Database.CurrentTransaction == null ? null :
            _dbContext.GameRooms.Local.FirstOrDefault(r => r.Code == code);
        var room = tracked ?? await _dbContext.GameRooms.FirstOrDefaultAsync(r => r.Code == code, ct);
        if (room is null)
            return new MoveResult(false, "Room not found.", null);

        if (room.Version != expectedVersion)
            return new MoveResult(false, "Conflict: room state has already advanced.", ToSnapshot(room));

        // Determine player's assigned color.
        string? assignedColor = room.WhitePlayerId == playerId
            ? "w"
            : room.BlackPlayerId == playerId
                ? "b"
                : null;

        if (assignedColor is null)
            return new MoveResult(false, "Player is not assigned to this room.", ToSnapshot(room));

        if (color != assignedColor)
            return new MoveResult(false, "You can only move your own pieces.", ToSnapshot(room));

        if (moveNotation == "restart")
        {
            if (room.Stake != null || room.Mode != Domain.Enums.GameMode.HumanVsHuman)
                return new MoveResult(false, "Play Again is only available in friendly matches here.", ToSnapshot(room));

            room.CurrentFen = GameRoom.InitialFen;
            room.CurrentTurn = "w";
            room.MoveHistory = string.Empty;
            room.GameStatus = room.WhitePlayerId is not null && room.BlackPlayerId is not null
                ? "InProgress"
                : "Waiting";
            room.Version++;
            room.UpdatedAtUtc = DateTimeOffset.UtcNow;
            await _dbContext.SaveChangesAsync(ct);
            return new MoveResult(true, null, ToSnapshot(room));
        }

        if (room.GameStatus != "InProgress" || string.IsNullOrWhiteSpace(moveNotation))
            return new MoveResult(false, "Game is not active.", ToSnapshot(room));

        if (moveNotation == "resign")
        {
            room.GameStatus = color == "w" ? "Black wins" : "White wins";
        }
        else if (moveNotation == "undo")
        {
            if (room.Stake != null || room.Mode != Domain.Enums.GameMode.HumanVsHuman)
                return new MoveResult(false, "Undo is only available in friendly matches.", ToSnapshot(room));

            var moves = room.MoveHistory.Split(',', StringSplitOptions.RemoveEmptyEntries);
            if (moves.Length == 0)
                return new MoveResult(false, "No moves to undo.", ToSnapshot(room));

            var remaining = moves[..^1];
            var board = new ChessBoard { AutoEndgameRules = AutoEndgameRules.All };
            foreach (var san in remaining)
                board.Move(san);

            room.CurrentFen = board.ToFen();
            room.CurrentTurn = remaining.Length % 2 == 0 ? "w" : "b";
            room.MoveHistory = string.Join(",", remaining);
        }
        else
        {
            if (room.CurrentTurn != assignedColor)
                return new MoveResult(false, "Wait for your turn.", ToSnapshot(room));

            // Replay the validated history so repetition and fifty-move draws survive reconnects.
            var board = new ChessBoard { AutoEndgameRules = AutoEndgameRules.All };
            foreach (var san in room.MoveHistory.Split(',', StringSplitOptions.RemoveEmptyEntries))
                board.Move(san);

            if (moveNotation.Length > 12 || !board.TryParseFromSan(moveNotation, out var move, true) ||
                !board.Move(move))
                return new MoveResult(false, "Illegal move.", ToSnapshot(room));

            room.CurrentFen = board.ToFen();
            room.CurrentTurn = color == "w" ? "b" : "w";
            room.MoveHistory = string.IsNullOrEmpty(room.MoveHistory)
                ? move.San! : $"{room.MoveHistory},{move.San}";
            if (board.IsEndGame)
                room.GameStatus = move.IsMate ? (color == "w" ? "White wins" : "Black wins") : "Draw";
        }

        if (room.GameStatus != "InProgress")
        {
            // Two rooms can finish for the same account. Lock in stable order
            // before reading counters so simultaneous results cannot overwrite them.
            var players = _dbContext.Database.IsNpgsql() && _dbContext.Database.CurrentTransaction != null
                ? await _dbContext.Users.FromSqlInterpolated(
                    $"SELECT * FROM users WHERE id IN ({room.WhitePlayerId}, {room.BlackPlayerId}) ORDER BY id FOR UPDATE").ToListAsync(ct)
                : await _dbContext.Users.Where(u => u.Id == room.WhitePlayerId ||
                    u.Id == room.BlackPlayerId).ToListAsync(ct);
            foreach (var player in players)
            {
                player.GamesPlayed++;
                var won = room.GameStatus == (player.Id == room.WhitePlayerId ? "White wins" : "Black wins");
                if (won) player.GamesWon++;
                player.CurrentWinStreak = won ? player.CurrentWinStreak + 1 : 0;
                player.BestWinStreak = Math.Max(player.BestWinStreak, player.CurrentWinStreak);
            }
        }
        room.Version++;
        room.UpdatedAtUtc = DateTimeOffset.UtcNow;

        try
        {
            await _dbContext.SaveChangesAsync(ct);
            return new MoveResult(true, null, ToSnapshot(room));
        }
        catch (DbUpdateConcurrencyException)
        {
            return new MoveResult(false, "Concurrent move conflict detected.", null);
        }
    }

    public async Task<GameRoomSnapshot?> GetRoomAsync(string roomCode, CancellationToken ct = default)
    {
        var code = NormalizeCode(roomCode);
        var room = await _dbContext.GameRooms.AsNoTracking().FirstOrDefaultAsync(r => r.Code == code, ct);
        return room is null ? null : ToSnapshot(room);
    }

    private static string NormalizeCode(string code) => code.Trim().ToUpperInvariant();

    private static string NormalizeColor(string? color)
        => string.Equals(color, "b", StringComparison.OrdinalIgnoreCase)
           || string.Equals(color, "black", StringComparison.OrdinalIgnoreCase)
            ? "b"
            : "w";

    private static GameRoomSnapshot ToSnapshot(GameRoom room)
        => new(
            room.Code,
            room.WhitePlayerId,
            room.BlackPlayerId,
            room.CurrentTurn,
            room.CurrentFen,
            room.GameStatus,
            room.MoveHistory,
            room.Version);
}
