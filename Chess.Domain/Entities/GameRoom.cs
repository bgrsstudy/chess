using Chess.Domain.Common;
using Chess.Domain.Enums;

namespace Chess.Domain.Entities;

public sealed class GameRoom : BaseEntity
{
    public const string InitialFen = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";

    public string Code { get; set; } = string.Empty;
    public GameMode Mode { get; set; } = GameMode.HumanVsHuman;
    public Guid? WhitePlayerId { get; set; }
    public Guid? BlackPlayerId { get; set; }
    public string CurrentTurn { get; set; } = "w";
    public string CurrentFen { get; set; } = InitialFen;
    public string GameStatus { get; set; } = "Waiting";
    public string MoveHistory { get; set; } = string.Empty;
    public int Version { get; set; }
}
