namespace Chess.Application.Common.Interfaces;

public sealed record RoomJoinResult(
    bool Succeeded,
    string? Error,
    string RoomCode,
    string AssignedColor,
    GameRoomSnapshot? State);

public sealed record MoveResult(
    bool Succeeded,
    string? Error,
    GameRoomSnapshot? State);

public sealed record GameRoomSnapshot(
    string RoomCode,
    Guid? WhitePlayerId,
    Guid? BlackPlayerId,
    string CurrentTurn,
    string BoardFen,
    string GameStatus,
    string MoveHistory,
    int Version)
{
    // Both players animate the same snapshot without delaying move delivery.
    public int MoveDurationMs => 1000;
}

public interface IGameRoomService
{
    Task<RoomJoinResult> CreateOrJoinRoomAsync(
        string roomCode,
        Guid playerId,
        string? preferredColor,
        CancellationToken ct = default);

    Task<MoveResult> SubmitMoveAsync(
        string roomCode,
        Guid playerId,
        string pieceColor,
        string moveNotation,
        int expectedVersion,
        CancellationToken ct = default);

    Task<GameRoomSnapshot?> GetRoomAsync(string roomCode, CancellationToken ct = default);
}
