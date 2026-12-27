using System.Text.RegularExpressions;
using System.Security.Claims;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace Chess.API.Hubs;

public sealed class GameHub : Hub
{
    private static readonly HashSet<int> AllowedStakes =
    [
        0, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000
    ];

    private static readonly Dictionary<int, Dictionary<Guid, string>> WaitingByStake = new();
    private static readonly Dictionary<Guid, int> WaitingStakeByPlayer = new();
    private readonly IGameRoomService _rooms;
    private Guid Player
    {
        get
        {
            if (GetAuthenticatedUserId() is Guid id) return id;
            var guestRaw = Context.GetHttpContext()?.Request.Query["guestId"].ToString();
            if (Guid.TryParse(guestRaw, out var guestId)) return guestId;
            return CreateDeterministicGuid(Context.ConnectionId);
        }
    }

    private static Guid CreateDeterministicGuid(string value)
    {
        var bytes = System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(value));
        return new Guid(bytes.AsSpan(0, 16));
    }
    private readonly IAiPermissionService _aiPermissions;
    private readonly IAiAnalysisService _aiAnalysis;

    public GameHub(IGameRoomService rooms, IAiPermissionService aiPermissions, IAiAnalysisService aiAnalysis)
    {
        _rooms = rooms;
        _aiPermissions = aiPermissions;
        _aiAnalysis = aiAnalysis;
    }

    public override Task OnDisconnectedAsync(Exception? exception)
    {
        lock (WaitingByStake)
        {
            if (GetAuthenticatedUserId() is Guid id && WaitingStakeByPlayer.TryGetValue(id, out var stake))
            {
                if (WaitingByStake.TryGetValue(stake, out var queue) && queue.GetValueOrDefault(id) == Context.ConnectionId)
                {
                    queue.Remove(id);
                    WaitingStakeByPlayer.Remove(id);
                    if (queue.Count == 0) WaitingByStake.Remove(stake);
                }
            }
        }
        return base.OnDisconnectedAsync(exception);
    }

    [Authorize]
    public async Task FindRandomMatch(int stake = 0)
    {
        if (!AllowedStakes.Contains(stake))
            throw new HubException($"Invalid stake amount: {stake}.");

        var player = Player;
        KeyValuePair<Guid, string> other;
        lock (WaitingByStake)
        {
            // Remove player from any previous stake queue before queuing for the new stake.
            if (WaitingStakeByPlayer.TryGetValue(player, out var previousStake))
            {
                if (WaitingByStake.TryGetValue(previousStake, out var prevQueue))
                {
                    prevQueue.Remove(player);
                    if (prevQueue.Count == 0) WaitingByStake.Remove(previousStake);
                }
                WaitingStakeByPlayer.Remove(player);
            }

            if (!WaitingByStake.TryGetValue(stake, out var queue))
            {
                queue = new Dictionary<Guid, string>();
                WaitingByStake[stake] = queue;
            }

            if (queue.Count == 0)
            {
                queue[player] = Context.ConnectionId;
                WaitingStakeByPlayer[player] = stake;
                return;
            }

            other = queue.First();
            queue.Remove(other.Key);
            WaitingStakeByPlayer.Remove(other.Key);
            if (queue.Count == 0) WaitingByStake.Remove(stake);
        }

        var code = Guid.NewGuid().ToString("N")[..12].ToUpperInvariant();
        try
        {
            await _rooms.CreateOrJoinRoomAsync(code, other.Key, "w");
            await _rooms.CreateOrJoinRoomAsync(code, player, "b");
            await Clients.Clients(other.Value, Context.ConnectionId).SendAsync("MatchFound", code);
        }
        catch
        {
            await Clients.Client(other.Value).SendAsync("MatchFailed");
            throw;
        }
    }

    // Camera groups are separate from authenticated game rooms.
    public Task JoinRoom(string roomCode) =>
        Groups.AddToGroupAsync(Context.ConnectionId, "camera:" + roomCode);

    public async Task<RoomJoinResult> EnterGame(string code, string preference)
    {
        code = code.Trim().ToUpperInvariant();
        if (!Regex.IsMatch(code, "^[A-Z0-9-]{4,32}$")) throw new HubException("Invalid room code.");
        var joined = await _rooms.CreateOrJoinRoomAsync(code, Player, preference);
        if (!joined.Succeeded) throw new HubException("Room is full.");
        await Groups.AddToGroupAsync(Context.ConnectionId, "game:" + code);
        var state = await _rooms.GetRoomAsync(code);
        await Clients.OthersInGroup("game:" + code).SendAsync("GameState", state);
        return joined with { State = state };
    }

    public async Task<GameRoomSnapshot> Play(string code, string color, string san, int version)
    {
        var result = await _rooms.SubmitMoveAsync(code, Player, color, san, version);
        if (!result.Succeeded || result.State is null)
            throw new HubException(result.Error ?? "Move rejected.");
        await Clients.OthersInGroup("game:" + result.State.RoomCode).SendAsync("GameState", result.State);
        return result.State;
    }

    [Authorize]
    public async Task SendCameraFrame(string roomCode, string dataUrl)
    {
        var userId = GetAuthenticatedUserId();
        var decision = await _aiPermissions.CanConfigureAiAsync(userId, Context.ConnectionAborted);
        if (!decision.Allowed)
            throw new HubException($"Forbidden: {decision.Reason}");

        await Clients.OthersInGroup("camera:" + roomCode).SendAsync("CameraFrameReceived", dataUrl, Context.ConnectionAborted);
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
