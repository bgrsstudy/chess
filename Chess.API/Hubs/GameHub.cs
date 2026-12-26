using System.Collections.Concurrent;
using System.Security.Claims;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace Chess.API.Hubs;

public sealed class GameHub : Hub
{
    private static readonly ConcurrentDictionary<string, string> RoomHostColors = new(StringComparer.OrdinalIgnoreCase);
    private static readonly ConcurrentQueue<string> MatchmakingQueue = new();

    private readonly IAiPermissionService _aiPermissions;
    private readonly IAiAnalysisService _aiAnalysis;

    public GameHub(IAiPermissionService aiPermissions, IAiAnalysisService aiAnalysis)
    {
        _aiPermissions = aiPermissions;
        _aiAnalysis = aiAnalysis;
    }

    public async Task<string> FindRandomMatch()
    {
        var callerId = Context.ConnectionId;
        while (MatchmakingQueue.TryDequeue(out var opponentId))
        {
            if (opponentId == callerId) continue;

            var matchCode = $"MATCH-{Guid.NewGuid().ToString("N")[..6].ToUpperInvariant()}";
            RoomHostColors[matchCode] = "w";

            await Groups.AddToGroupAsync(opponentId, matchCode, Context.ConnectionAborted);
            await Groups.AddToGroupAsync(callerId, matchCode, Context.ConnectionAborted);

            await Clients.Client(opponentId).SendAsync("MatchFound", matchCode, "w", Context.ConnectionAborted);
            await Clients.Client(callerId).SendAsync("MatchFound", matchCode, "b", Context.ConnectionAborted);
            return matchCode;
        }

        MatchmakingQueue.Enqueue(callerId);
        return "WAITING";
    }

    public async Task JoinRoom(string roomCode)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, roomCode);
    }

    public async Task<string> JoinRoomWithColor(string roomCode, string preferredColor, bool isCreator)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, roomCode);
        var normalized = string.Equals(preferredColor, "b", StringComparison.OrdinalIgnoreCase) ? "b" : "w";

        string assigned;
        if (isCreator || !RoomHostColors.ContainsKey(roomCode))
        {
            RoomHostColors[roomCode] = normalized;
            assigned = normalized;
        }
        else
        {
            assigned = RoomHostColors[roomCode] == "w" ? "b" : "w";
        }

        await Clients.Caller.SendAsync("ColorAssigned", assigned, Context.ConnectionAborted);
        return assigned;
    }

    public async Task BroadcastMove(string roomCode, string fen)
    {
        // Only broadcast the board FEN — never any private developer AI analysis.
        await Clients.OthersInGroup(roomCode).SendAsync("MoveReceived", fen, Context.ConnectionAborted);
    }

    [Authorize]
    public async Task SendCameraFrame(string roomCode, string dataUrl)
    {
        var userId = GetAuthenticatedUserId();
        var decision = await _aiPermissions.CanConfigureAiAsync(userId, Context.ConnectionAborted);
        if (!decision.Allowed)
            throw new HubException($"Forbidden: {decision.Reason}");

        await Clients.OthersInGroup(roomCode).SendAsync("CameraFrameReceived", dataUrl, Context.ConnectionAborted);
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
