using Chess.Domain.Common;
using Chess.Domain.Enums;

namespace Chess.Domain.Entities;

public sealed class User : BaseEntity
{
    public string Email { get; set; } = string.Empty;
    public string NormalizedEmail { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public UserRole Role { get; set; } = UserRole.Player;
    public bool IsEmailVerified { get; set; }
    public bool IsActive { get; set; } = true;

    // Main PvP ranking stats (never polluted by computer games)
    public int GamesPlayed { get; set; }
    public int GamesWon { get; set; }
    public int CurrentWinStreak { get; set; }
    public int BestWinStreak { get; set; }

    // Separate Computer winning records
    public int ComputerGamesPlayed { get; set; }
    public int ComputerGamesWon { get; set; }

    // Rewards & progression
    public DateOnly? LastRewardDay { get; set; }
    public int Coins { get; set; } = 1500;
    public int Gems { get; set; } = 10;
    public int Stars { get; set; } = 1;

    // Profile avatar & compressed custom image
    public string? AvatarKey { get; set; }
    public byte[]? AvatarImageCompressed { get; set; }
}
