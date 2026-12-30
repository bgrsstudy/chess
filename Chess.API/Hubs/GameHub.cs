using System.Threading.RateLimiting;
using System.Text.RegularExpressions;
using System.Security.Claims;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace Chess.API.Hubs;

public sealed class GameRateFilter : IHubFilter, IDisposable
{
    private readonly PartitionedRateLimiter<HubInvocationContext> _limits =
        PartitionedRateLimiter.Create<HubInvocationContext, string>(call =>
        {
            var player = call.Context.UserIdentifier ??
                call.Context.GetHttpContext()?.Connection.RemoteIpAddress?.ToString() ?? "guest";
            var heavy = call.HubMethodName is "Search" or "FindRandomMatch" or "EnterGame" or "Report";
            return RateLimitPartition.GetFixedWindowLimiter((heavy ? "queue:" : "play:") + player,
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = heavy ? 30 : 600,
                    Window = TimeSpan.FromMinutes(1),
                    QueueLimit = 0
                });
        });

    public void Dispose() => _limits.Dispose();

    private sealed class Window
    {
        public long Start = Environment.TickCount64;
        public int Count;
    }

    public ValueTask<object?> InvokeMethodAsync(HubInvocationContext call,
        Func<HubInvocationContext, ValueTask<object?>> next)
    {
        var items = call.Context.Items;
        if (!items.TryGetValue(this, out var existing)) items[this] = existing = new Window();
        var window = (Window)existing!;
        var now = Environment.TickCount64;
        if (now - window.Start >= 1000)
        {
            window.Start = now;
            window.Count = 0;
        }
        if (++window.Count > 25) throw new HubException("Too many requests.");
        using var lease = _limits.AttemptAcquire(call);
        if (!lease.IsAcquired) throw new HubException("Too many requests.");
        return next(call);
    }
}

public sealed class GameHub : Hub
{
    private Guid Player
    {
        get
        {
            if (GetAuthenticatedUserId() is Guid id) return id;
            var guestRaw = Context.GetHttpContext()?.Request.Query["guestId"].ToString();
            if (Guid.TryParse(guestRaw, out var guestId)) return CreateDeterministicGuid("guest:" + guestId);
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

    private readonly ILogger<GameHub>? _logger;

    public GameHub(Arena arena, IAiPermissionService aiPermissions, IAiAnalysisService aiAnalysis, ILogger<GameHub>? logger = null)
    {
        _logger = logger;
        _arena = arena;
        _aiPermissions = aiPermissions;
        _aiAnalysis = aiAnalysis;
    }

    private readonly Arena _arena;
    private Guid Identity => GetAuthenticatedUserId() ?? throw new HubException("Sign in.");

    private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, Guid> Connections = new();
    internal static int Online => Connections.Values.Distinct().Count();
    internal static bool IsOnline(Guid userId) => Connections.Values.Contains(userId);

    public override Task OnConnectedAsync()
    {
        if (GetAuthenticatedUserId() is Guid id) Connections[Context.ConnectionId] = id;
        return base.OnConnectedAsync();
    }

    public override async Task OnDisconnectedAsync(Exception? exception)
    {
        Connections.TryRemove(Context.ConnectionId, out _);
        if (GetAuthenticatedUserId() != null) await _arena.Disconnect(Context.ConnectionId);
        await base.OnDisconnectedAsync(exception);
    }

    [Authorize]
    public Task<bool> FindRandomMatch() => _arena.Queue(Identity, Context.ConnectionId, 0, 5, 0);

    [Authorize]
    public Task<bool> Search(int stake, int minutes, int ping, string rematch) =>
        _arena.Queue(Identity, Context.ConnectionId, stake, minutes, ping, rematch == "" ? null : rematch);

    [Authorize]
    public Task<string?> Sync() => _arena.Sync(Identity, Context.ConnectionId);

    [Authorize]
    public Task<string?> CancelSearch() => _arena.Sync(Identity, Context.ConnectionId, true);

    [Authorize]
    public Task<bool> Report(string code) => _arena.Report(Identity, code);

    [Authorize]
    public async Task JoinRoom(string roomCode)
    {
        var decision = await _aiPermissions.CanConfigureAiAsync(Identity, Context.ConnectionAborted);
        if (!decision.Allowed) throw new HubException(decision.Reason);
        await Groups.AddToGroupAsync(Context.ConnectionId, "camera:" + roomCode);
    }

    public async Task<RoomJoinResult> EnterGame(string code, string preference)
    {
        code = code.Trim().ToUpperInvariant();
        if (!Regex.IsMatch(code, "^[A-Z0-9-]{4,32}$")) throw new HubException("Invalid room code.");
        var joined = await _arena.Enter(Player, Context.ConnectionId, code, preference, GetAuthenticatedUserId() != null);
        if (!joined.Succeeded) throw new HubException("Room is full.");
        await Groups.AddToGroupAsync(Context.ConnectionId, "game:" + code);
        await Clients.OthersInGroup("game:" + code).SendAsync("GameState", joined.State);
        return joined;
    }

    public async Task<GameRoomSnapshot> Play(string code, string color, string san, int version)
    {
        var timer = System.Diagnostics.Stopwatch.StartNew();
        var state = await _arena.Play(Player, Context.ConnectionId, GetAuthenticatedUserId() != null,
            code.Trim().ToUpperInvariant(), color, san, version);
        var validationMs = timer.ElapsedMilliseconds;
        await Clients.OthersInGroup("game:" + state.RoomCode).SendAsync("GameState", state);
        if (timer.ElapsedMilliseconds >= 200)
            _logger?.LogWarning("Slow move: validation and storage {ValidationMs} ms, total including broadcast {TotalMs} ms",
                validationMs, timer.ElapsedMilliseconds);
        return state;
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
