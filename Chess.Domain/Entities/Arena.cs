namespace Chess.Domain.Entities;

public sealed class Category
{
    public int Stake { get; set; }
    public int Prize { get; set; }
    public bool Enabled { get; set; } = true;
}

public sealed class Seat
{
    public Guid Player { get; set; }
    public Guid Ticket { get; set; } = Guid.NewGuid();
    public string Connection { get; set; } = "";
    public string? Rematch { get; set; }
    public string? Room { get; set; }
    public bool Ready { get; set; }
    public int Stake { get; set; }
    public int Prize { get; set; }
    public int Minutes { get; set; }
    public int Ping { get; set; }
    public int Rating { get; set; }
    public DateTimeOffset Joined { get; set; }
    public DateTimeOffset Seen { get; set; }
    public DateTimeOffset? Offline { get; set; }
}

public sealed class Journal
{
    public string Key { get; set; } = "";
    public Guid Player { get; set; }
    public int Delta { get; set; }
    public string Detail { get; set; } = "";
    public DateTimeOffset At { get; set; } = DateTimeOffset.UtcNow;
}