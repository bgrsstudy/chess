namespace Chess.Application.Common.Interfaces;

public sealed record RoomJoinResult(
    bool Succeeded,
    string? Error,
    string RoomCode,
    string AssignedColor,
    GameRoomSnapshot? State)
{
    public object? Opponent { get; init; }
}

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
    public DateTimeOffset? Tick { get; init; }
    public DateTimeOffset ServerTime { get; init; }
    public long WhiteMs { get; init; }
    public long BlackMs { get; init; }
    public int? Stake { get; init; }
    public int Minutes { get; init; }
    public string Pgn
    {
        get
        {
            var moves = MoveHistory.Split(',', StringSplitOptions.RemoveEmptyEntries);
            var result = GameStatus switch { "White wins" => "1-0", "Black wins" => "0-1", "Draw" => "1/2-1/2", _ => "*" };
            return string.Join(" ", moves.Select((m,i) => i%2 == 0 ? $"{i/2+1}. {m}" : m).Append(result));
        }
    }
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
