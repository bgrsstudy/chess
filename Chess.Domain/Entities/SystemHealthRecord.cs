using Chess.Domain.Common;

namespace Chess.Domain.Entities;

public sealed class SystemHealthRecord : BaseEntity
{
    public string Component { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTimeOffset CheckedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}
