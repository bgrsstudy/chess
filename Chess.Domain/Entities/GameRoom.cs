using Chess.Domain.Common;
using Chess.Domain.Enums;

namespace Chess.Domain.Entities;

public sealed class GameRoom : BaseEntity
{
    public string Code { get; set; } = string.Empty;
    public GameMode Mode { get; set; } = GameMode.HumanVsHuman;
    public Guid? WhitePlayerId { get; set; }
    public Guid? BlackPlayerId { get; set; }
    public string CurrentFen { get; set; } = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";
}
