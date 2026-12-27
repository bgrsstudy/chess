using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Chess.Infrastructure.Services;

public sealed class AiPermissionService(ChessDbContext db, IOptions<OwnerSetupOptions> owner)
    : IAiPermissionService
{
    internal static bool IsAssistantOwner(User user, OwnerSetupOptions options) =>
        user.IsActive && user.IsEmailVerified && user.Role == UserRole.Owner &&
        !string.IsNullOrWhiteSpace(options.Email) &&
        string.Equals(user.Email.Trim(), options.Email.Trim(), StringComparison.OrdinalIgnoreCase);

    public Task<AiPermissionDecision> CanAccessDeveloperPanelAsync(
        Guid? userId, GameMode mode, CancellationToken ct = default)
        => CanAnalyzeInGameAsync(userId, mode, ct);

    public Task<AiPermissionDecision> CanExplainWithNemotronAsync(
        Guid? userId, GameMode mode, CancellationToken ct = default)
        => CanAnalyzeInGameAsync(userId, mode, ct);

    public Task<AiPermissionDecision> CanConfigureAiAsync(
        Guid? userId, CancellationToken ct = default)
        => CanAnalyzeInGameAsync(userId, GameMode.Practice, ct);

    public async Task<AiPermissionDecision> CanAnalyzeInGameAsync(
        Guid? userId, GameMode mode, CancellationToken ct = default)
    {
        if (userId is not Guid id) return new(false, "Authentication required.");
        if (mode is not (GameMode.Practice or GameMode.HumanVsAi))
            return new(false, "No assistance during human games.");

        // Recheck the current account even for a long-lived SignalR connection.
        var user = await db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.Id == id, ct);
        if (user == null || !IsAssistantOwner(user, owner.Value))
            return new(false, "Assistant access is restricted to the verified owner.");

        if (await db.Set<Seat>().AnyAsync(s => s.Player == id, ct) ||
            await db.GameRooms.AnyAsync(r => r.Mode == GameMode.HumanVsHuman &&
                r.GameStatus == "InProgress" && (r.WhitePlayerId == id || r.BlackPlayerId == id), ct))
            return new(false, "No assistance while queued or playing a human opponent.");

        return new(true, "Owner training access granted.");
    }
}
