using System.Text.RegularExpressions;
using System.Security.Claims;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace Chess.API.Hubs;

public sealed class GameHub : Hub
{
    private static readonly Dictionary<Guid, string> Waiting = new();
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
        lock (Waiting)
            if (GetAuthenticatedUserId() is Guid id && Waiting.GetValueOrDefault(id) == Context.ConnectionId)
                Waiting.Remove(id);
        return base.OnDisconnectedAsync(exception);
    }

    [Authorize]
    public async Task FindRandomMatch()
    {
        var player = Player;
        KeyValuePair<Guid, string> other;
        lock (Waiting)
        {
            Waiting.Remove(player);
            if (Waiting.Count == 0)
            {
                Waiting[player] = Context.ConnectionId;
                return;
            }
            other = Waiting.First();
            Waiting.Remove(other.Key);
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
