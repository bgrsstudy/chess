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
}
