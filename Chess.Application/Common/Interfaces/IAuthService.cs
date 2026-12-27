using Chess.Domain.Enums;

namespace Chess.Application.Common.Interfaces;

public sealed record AuthenticatedUser(
    Guid Id,
    string Email,
    string DisplayName,
    UserRole Role,
    bool IsEmailVerified,
    bool CanUseAssistant);

public sealed record AuthResult(
    bool Succeeded,
    string? Error,
    string? AccessToken,
    AuthenticatedUser? User);

public interface IAuthService
{
    Task<AuthResult> RegisterAsync(string email, string password, string displayName, CancellationToken ct = default);
    Task<AuthResult> LoginAsync(string email, string password, CancellationToken ct = default);
    Task<AuthenticatedUser?> GetUserByIdAsync(Guid userId, CancellationToken ct = default);
    Task<(bool Succeeded, string? Error)> ChangeRoleAsync(Guid actorUserId, Guid targetUserId, UserRole newRole, CancellationToken ct = default);
}
