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

        if (mode == GameMode.HumanVsHuman)
        {
            return user.Role == UserRole.Owner
                ? new AiPermissionDecision(true, "Owner developer access granted.")
                : new AiPermissionDecision(false, "Developer AI panel is restricted to OWNER in Human vs Human mode.");
        }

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

        if (mode is GameMode.HumanVsAi or GameMode.Practice)
            return new AiPermissionDecision(true, "AI assistance is permitted in practice and Human vs AI modes.");

        return user.Role == UserRole.Owner
            ? new AiPermissionDecision(true, "Owner developer analysis permitted in Human vs Human mode.")
            : new AiPermissionDecision(false, "AI analysis is forbidden for players during Human vs Human games.");
    }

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
