using Chess.Domain.Enums;

namespace Chess.Application.Common.Interfaces;

public sealed record AiPermissionDecision(bool Allowed, string Reason);

public interface IAiPermissionService
{
    Task<AiPermissionDecision> CanAccessDeveloperPanelAsync(Guid? userId, GameMode mode, CancellationToken ct = default);
    Task<AiPermissionDecision> CanAnalyzeInGameAsync(Guid? userId, GameMode mode, CancellationToken ct = default);
    Task<AiPermissionDecision> CanExplainWithNemotronAsync(Guid? userId, GameMode mode, CancellationToken ct = default);
    Task<AiPermissionDecision> CanConfigureAiAsync(Guid? userId, CancellationToken ct = default);
}
