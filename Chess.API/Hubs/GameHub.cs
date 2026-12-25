using System.Security.Claims;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace Chess.API.Hubs;

public sealed class GameHub : Hub
{
    private readonly IAiPermissionService _aiPermissions;
    private readonly IAiAnalysisService _aiAnalysis;

    public GameHub(IAiPermissionService aiPermissions, IAiAnalysisService aiAnalysis)
    {
        _aiPermissions = aiPermissions;
        _aiAnalysis = aiAnalysis;
    }

    public async Task JoinRoom(string roomCode)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, roomCode);
    }

    public async Task BroadcastMove(string roomCode, string fen)
    {
        // Only broadcast the board FEN — never any private developer AI analysis.
        await Clients.OthersInGroup(roomCode).SendAsync("MoveReceived", fen, Context.ConnectionAborted);
    }

    [Authorize]
    public async Task<StockfishAnalysisResult> RequestDeveloperAnalysis(string roomCode, GameMode mode, string fen)
    {
        var userId = GetAuthenticatedUserId();
        var decision = await _aiPermissions.CanAnalyzeInGameAsync(userId, mode, Context.ConnectionAborted);
        if (!decision.Allowed)
            throw new HubException($"Forbidden: {decision.Reason}");

        var analysis = await _aiAnalysis.AnalyzePositionAsync(fen, Context.ConnectionAborted);

        // Strictly caller-only — never broadcast developer analysis to opponents or the room group.
        await Clients.Caller.SendAsync("DeveloperAnalysisReceived", analysis, Context.ConnectionAborted);
        return analysis;
    }

    [Authorize]
    public async Task<NemotronExplanationResult> RequestNemotronExplanation(
        string roomCode,
        GameMode mode,
        string fen,
        string? question)
    {
        var userId = GetAuthenticatedUserId();
        var decision = await _aiPermissions.CanExplainWithNemotronAsync(userId, mode, Context.ConnectionAborted);
        if (!decision.Allowed)
            throw new HubException($"Forbidden: {decision.Reason}");

        var explanation = await _aiAnalysis.ExplainPositionAsync(fen, question, Context.ConnectionAborted);

        // Strictly caller-only.
        await Clients.Caller.SendAsync("DeveloperExplanationReceived", explanation, Context.ConnectionAborted);
        return explanation;
    }

    private Guid? GetAuthenticatedUserId()
    {
        var raw = Context.User?.FindFirstValue(ClaimTypes.NameIdentifier)
                  ?? Context.User?.FindFirstValue("sub");
        return Guid.TryParse(raw, out var id) ? id : null;
    }
}
