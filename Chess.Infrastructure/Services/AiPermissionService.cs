using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Chess.Infrastructure.Services;

/// <summary>
/// Server-side AI permission service. Always verifies the authenticated user's
/// account ID and role from the database; never trusts client-supplied emails or flags.
/// </summary>
public sealed class AiPermissionService : IAiPermissionService
{
    private readonly ChessDbContext _dbContext;

    public AiPermissionService(ChessDbContext dbContext)
    {
        _dbContext = dbContext;
    }

    public async Task<AiPermissionDecision> CanAccessDeveloperPanelAsync(
        Guid? userId,
        GameMode mode,
        CancellationToken ct = default)
    {
        if (userId is null)
            return new AiPermissionDecision(false, "Authentication required.");

        var user = await _dbContext.Users
            .AsNoTracking()
            .Where(u => u.Id == userId.Value && u.IsActive)
            .Select(u => new { u.Role })
            .FirstOrDefaultAsync(ct);

        if (user is null)
            return new AiPermissionDecision(false, "User not found.");

        if (mode == GameMode.HumanVsHuman || await Busy(userId.Value, ct))
            return new(false, "No assistance during human games.");

        return new AiPermissionDecision(user.Role == UserRole.Owner, user.Role == UserRole.Owner
            ? "Owner access granted."
            : "Developer panel is restricted to OWNER.");
    }

    public async Task<AiPermissionDecision> CanAnalyzeInGameAsync(
        Guid? userId,
        GameMode mode,
        CancellationToken ct = default)
    {
        if (userId is null)
            return new AiPermissionDecision(false, "Authentication required.");

        var user = await _dbContext.Users
            .AsNoTracking()
            .Where(u => u.Id == userId.Value && u.IsActive)
            .Select(u => new { u.Role })
            .FirstOrDefaultAsync(ct);

        if (user is null)
            return new AiPermissionDecision(false, "User not found.");

        if (mode == GameMode.HumanVsHuman || await Busy(userId.Value, ct))
            return new(false, "No assistance during human games.");
        return new(mode is GameMode.Practice or GameMode.HumanVsAi, "Training only.");
    }

    private async Task<bool> Busy(Guid id, CancellationToken ct) =>
        await _dbContext.Set<Chess.Domain.Entities.Seat>().AnyAsync(s => s.Player == id, ct) ||
        await _dbContext.GameRooms.AnyAsync(r => r.Mode == GameMode.HumanVsHuman && r.GameStatus == "InProgress" &&
            (r.WhitePlayerId == id || r.BlackPlayerId == id), ct);

    public Task<AiPermissionDecision> CanExplainWithNemotronAsync(
        Guid? userId,
        GameMode mode,
        CancellationToken ct = default)
        => CanAnalyzeInGameAsync(userId, mode, ct);

    public async Task<AiPermissionDecision> CanConfigureAiAsync(
        Guid? userId,
        CancellationToken ct = default)
    {
        if (userId is null)
            return new AiPermissionDecision(false, "Authentication required.");

        var role = await _dbContext.Users
            .AsNoTracking()
            .Where(u => u.Id == userId.Value && u.IsActive)
            .Select(u => (UserRole?)u.Role)
            .FirstOrDefaultAsync(ct);

        return role == UserRole.Owner
            ? new AiPermissionDecision(true, "Owner AI configuration access granted.")
            : new AiPermissionDecision(false, "Only OWNER can modify AI configuration.");
    }
}
