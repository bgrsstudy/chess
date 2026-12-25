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
        string nextFen,
        string moveNotation,
        int expectedVersion,
        CancellationToken ct = default)
    {
        var code = NormalizeCode(roomCode);
        var color = NormalizeColor(pieceColor);

        var room = await _dbContext.GameRooms.FirstOrDefaultAsync(r => r.Code == code, ct);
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

        if (room.CurrentTurn != assignedColor)
            return new MoveResult(false, $"It is {(room.CurrentTurn == "w" ? "White" : "Black")}'s turn.", ToSnapshot(room));

        room.CurrentFen = nextFen;
        room.CurrentTurn = room.CurrentTurn == "w" ? "b" : "w";
        room.GameStatus = "InProgress";
        room.MoveHistory = string.IsNullOrEmpty(room.MoveHistory)
            ? moveNotation
            : $"{room.MoveHistory},{moveNotation}";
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
