using Chess.Application.Common.Interfaces;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;

namespace Chess.API.Hubs;

public sealed class Arena(ChessDbContext db, IGameRoomService rooms, TimeProvider clock, IConfiguration config)
{
    private DateTimeOffset Now => clock.GetUtcNow();
    public int Grace => Math.Clamp(config.GetValue("Arena:GraceSeconds", 60), 10, 600);
    private DbSet<Seat> Seats => db.Set<Seat>();
    private DbSet<Journal> Log => db.Set<Journal>();
    private static readonly SemaphoreSlim Gate = new(1);

    // Serialize membership changes across API processes. Save game and ledger together.
    public Task<T> Atomic<T>(Func<Task<T>> operation) => Transact(null, operation);

    private async Task<T> Transact<T>(string? moveRoom, Func<Task<T>> operation)
    {
        var local = !db.Database.IsRelational();
        if (local) await Gate.WaitAsync();
        try
        {
            await using var tx = db.Database.IsRelational() ? await db.Database.BeginTransactionAsync() : null;
            // Membership and settlement sweeps exclude moves. Independent rooms
            // share that barrier but serialize their own moves across API instances.
            if (tx != null && moveRoom == null)
                await db.Database.ExecuteSqlRawAsync("SELECT pg_advisory_xact_lock(771431)");
            else if (tx != null)
                await db.Database.ExecuteSqlInterpolatedAsync(
                    $"SELECT pg_advisory_xact_lock_shared(771431); SELECT pg_advisory_xact_lock(771432, hashtext({moveRoom}))");
            var result = await operation();
            await db.SaveChangesAsync();
            if (tx != null) await tx.CommitAsync();
            return result;
        }
        finally { db.ChangeTracker.Clear(); if (local) Gate.Release(); }
    }

    private static int Rating(User u) => 1200 + (int)(400L * (2L*u.GamesWon-u.GamesPlayed)/(20L+u.GamesPlayed));

    private void Record(Guid player, string key, string detail, int delta = 0) =>
        Log.Add(new Journal { Player = player, Key = key, Detail = detail, Delta = delta, At = Now });

    private void Pay(User u, Seat s, string kind, int amount)
    {
        var balance = checked(u.Coins + amount);
        if (balance < 0) throw new HubException("Insufficient coins.");
        u.Coins = balance;
        Record(u.Id, $"{kind}:{s.Ticket}", s.Room ?? $"{s.Stake}/{s.Minutes}", amount);
    }

    private async Task<User> Account(Guid id) =>
        await db.Users.SingleOrDefaultAsync(u => u.Id == id && u.IsActive) ?? throw new HubException("Active account required.");

    public Task<bool> Queue(Guid id, string connection, int stake, int minutes, int ping, string? rematch = null) => Atomic(async () =>
    {
        var u = await Account(id);
        if (minutes is not (1 or 5 or 10 or 15 or 30) || ping is < 0 or > 800) throw new HubException("Unsupported clock or high latency.");
        // Untimed friend rooms have no arena seat and can be resumed separately.
        if (await Seats.AnyAsync(s => s.Player == id) || await db.GameRooms.AnyAsync(r =>
            r.Stake != null && r.GameStatus == "InProgress" && (r.WhitePlayerId == id || r.BlackPlayerId == id)))
            throw new HubException("Already playing or queued.");
        var cutoff = Now.AddMinutes(-1);
        if (await Log.CountAsync(j => j.Player == id && j.At > cutoff && j.Key.StartsWith("reserve:")) >= 10)
            throw new HubException("Please wait before searching again.");
        var category = await db.Set<Category>().SingleOrDefaultAsync(c => c.Enabled && c.Stake == stake)
            ?? throw new HubException("Category unavailable.");
        if (stake is < 0 or > 1_000_000 || category.Prize < 0 || category.Prize > 2 * stake)
            throw new HubException("Category unavailable.");
        if (u.Coins < stake) throw new HubException("Insufficient coins.");
        if (rematch != null && !await db.GameRooms.AnyAsync(r => r.Code == rematch && r.Stake == stake && r.Minutes == minutes &&
            (r.WhitePlayerId == id || r.BlackPlayerId == id) && r.GameStatus != "InProgress" && r.GameStatus != "Ready"))
            throw new HubException("Invalid rematch.");
        var seat = new Seat { Player = id, Connection = connection, Stake = stake, Minutes = minutes,
            Joined = Now, Seen = Now, Prize = category.Prize, Rating = Rating(u), Ping = ping, Rematch = rematch };
        Seats.Add(seat);
        Pay(u, seat, "reserve", -stake);
        return true;
    });

    public Task<string?> Sync(Guid id, string connection, bool cancel = false) => Atomic(async () =>
    {
        var s = await Seats.FindAsync(id);
        if (s == null) return null;
        if (cancel && s.Room == null)
        {
            if (s.Connection != connection) throw new HubException("Stale connection.");
            Pay((await db.Users.FindAsync(id))!, s, "refund", s.Stake);
            Seats.Remove(s);
            return null;
        }
        if (s.Offline != null && Now >= s.Offline.Value.AddSeconds(Grace)) throw new HubException("Reconnect expired.");
        s.Connection = connection;
        s.Seen = Now;
        s.Offline = null;
        return s.Room ?? "";
    });

    public Task<bool> Disconnect(string connection) => Atomic(async () =>
    {
        var s = await Seats.SingleOrDefaultAsync(x => x.Connection == connection);
        if (s != null) s.Offline ??= Now;
        return true;
    });

    public Task<RoomJoinResult> Enter(Guid id, string connection, string code, string preference, bool authenticated) => Atomic(async () =>
    {
        var seat = await Seats.FindAsync(id);
        var room = await db.GameRooms.SingleOrDefaultAsync(r => r.Code == code);
        if (seat != null && seat.Room != code) throw new HubException("Already queued or playing.");
        if (room?.Stake == null)
        {
            if (room?.GameStatus == "Waiting" && await Seats.AnyAsync(s => s.Player == room.WhitePlayerId || s.Player == room.BlackPlayerId))
                throw new HubException("Opponent busy.");
            return await rooms.CreateOrJoinRoomAsync(code, id, preference);
        }
        if (!authenticated || (room.WhitePlayerId != id && room.BlackPlayerId != id)) throw new HubException("Private room.");
        await Account(id);
        var white = room.WhitePlayerId == id;
        var opponent = (await db.Users.FindAsync(white ? room.BlackPlayerId : room.WhitePlayerId))!;
        if (seat != null)
        {
            if (seat.Connection != connection || seat.Offline != null) throw new HubException("Restore session first.");
            seat.Ready = true;
            if (room.GameStatus == "Ready" && await Seats.AnyAsync(s => s.Room == code && s.Player != id && s.Ready && s.Offline == null))
            {
                room.GameStatus = "InProgress";
                room.Tick = Now.AddSeconds(3);
                room.Version++;
            }
        }
        return new RoomJoinResult(true, null, code, white ? "w" : "b", Snapshot(room))
        { Opponent = new { opponent.DisplayName, opponent.AvatarKey, opponent.Stars, rating = Rating(opponent) } };
    });

    public GameRoomSnapshot Snapshot(GameRoom r) => new(r.Code, r.WhitePlayerId, r.BlackPlayerId, r.CurrentTurn,
        r.CurrentFen, r.GameStatus, r.MoveHistory, r.Version)
        { Tick = r.Tick, ServerTime = Now, WhiteMs = r.WhiteMs, BlackMs = r.BlackMs, Stake = r.Stake, Minutes = r.Minutes };

    private static void Charge(GameRoom r, DateTimeOffset now)
    {
        var elapsed = (long)(now - r.Tick!.Value).TotalMilliseconds;
        if (elapsed < 0) throw new HubException("Countdown in progress.");
        if (r.CurrentTurn == "w") r.WhiteMs = Math.Max(0, r.WhiteMs - elapsed);
        else r.BlackMs = Math.Max(0, r.BlackMs - elapsed);
        r.Tick = now;
        if (elapsed < 250) r.FastMoves++;
    }

    private async Task Finish(GameRoom r, string? outcome = null)
    {
        if (outcome != null)
        {
            r.GameStatus = outcome;
            r.Version++;
            r.UpdatedAtUtc = Now;
        }
        foreach (var seat in await Seats.Where(s => s.Room == r.Code).ToListAsync())
        {
            var user = (await db.Users.FindAsync(seat.Player))!;
            var win = r.GameStatus == (seat.Player == r.WhitePlayerId ? "White wins" : "Black wins");
            if (outcome != null && outcome != "Cancelled")
            {
                user.GamesPlayed++;
                if (win) user.GamesWon++;
                user.CurrentWinStreak = win ? user.CurrentWinStreak + 1 : 0;
                user.BestWinStreak = Math.Max(user.BestWinStreak, user.CurrentWinStreak);
            }
            if (win && r.MoveHistory.Split(',', StringSplitOptions.RemoveEmptyEntries).Length >= 10)
            {
                var wins = await Log.CountAsync(j => j.Player == user.Id && j.Key.StartsWith("clubwin:")) + 1;
                Record(user.Id, "clubwin:" + r.Id, wins.ToString());
                if (wins % 3 == 0)
                {
                    user.Stars = checked(user.Stars + 1);
                    user.Gems = checked(user.Gems + 5);
                    Record(user.Id, "level:" + r.Id, "5 gems");
                }
            }
            Pay(user, seat, "settle", win ? seat.Prize : r.GameStatus is "Draw" or "Cancelled" ? seat.Stake : 0);
            Seats.Remove(seat);
        }
    }

    public Task<GameRoomSnapshot> Play(Guid id, string connection, bool authenticated, string code, string color, string san, int version) => Transact(code, async () =>
    {
        var room = await db.GameRooms.SingleOrDefaultAsync(r => r.Code == code) ?? throw new HubException("Unknown game.");
        if (room.WhitePlayerId != id && room.BlackPlayerId != id) throw new HubException("Private game.");
        var key = $"move:{room.Id}:{id}:{version}";
        if (room.Stake != null)
        {
            if (!authenticated) throw new HubException("Sign in.");
            var access = await db.Users.Where(u => u.Id == id && u.IsActive)
                .Select(u => new {
                    Duplicate = Log.Any(j => j.Key == key && j.Detail == color + san),
                    Seated = Seats.Any(s => s.Player == u.Id && s.Connection == connection && s.Room == code)
                }).SingleOrDefaultAsync() ?? throw new HubException("Active account required.");
            if (access.Duplicate) return Snapshot(room);
            if (room.GameStatus != "InProgress" || !access.Seated)
                throw new HubException("Inactive session.");
            if (san != "resign" || Now >= room.Tick) Charge(room, Now);
            if (room.WhiteMs == 0 || room.BlackMs == 0)
            {
                await Finish(room, room.WhiteMs == 0 ? "Black wins" : "White wins");
                return Snapshot(room);
            }
            Record(id, key, color + san);
            if (room.FastMoves == 12) Record(id, "flag:" + room.Id, "Repeated sub-250ms moves " + code);
        }
        var result = await rooms.SubmitMoveAsync(code, id, color, san, version);
        if (!result.Succeeded) throw new HubException(result.Error ?? "Rejected.");
        if (room.Stake != null && room.GameStatus != "InProgress") await Finish(room);
        return Snapshot(room);
    });


    public Task<List<GameRoomSnapshot>> Sweep() => Atomic(async () =>
    {
        var changes = new List<GameRoomSnapshot>();
        var seats = await Seats.OrderBy(s => s.Joined).ToListAsync();
        var now = Now;
        foreach (var s in seats)
            if (now > s.Seen.AddSeconds(20)) s.Offline ??= s.Seen.AddSeconds(20);
        bool Expired(Seat s) => s.Offline?.AddSeconds(Grace) <= now;
        foreach (var group in seats.Where(s => s.Room != null).GroupBy(s => s.Room))
        {
            var r = await db.GameRooms.SingleAsync(r => r.Code == group.Key);
            var absent = group.Where(Expired).OrderBy(s => s.Offline).FirstOrDefault();
            var deadline = r.Tick?.AddMilliseconds(r.CurrentTurn == "w" ? r.WhiteMs : r.BlackMs);
            if (r.GameStatus == "Ready" && (absent != null || now >= r.CreatedAtUtc.AddSeconds(Grace)))
                await Finish(r, "Cancelled");
            else if (deadline <= now && (absent == null || deadline <= absent.Offline?.AddSeconds(Grace)))
            {
                Charge(r, now);
                await Finish(r, r.CurrentTurn == "w" ? "Black wins" : "White wins");
            }
            else if (absent != null)
            {
                Charge(r, now);
                await Finish(r, absent.Player == r.WhitePlayerId ? "Black wins" : "White wins");
            }
            else continue;
            changes.Add(Snapshot(r));
        }

        var pool = new List<Seat>();
        foreach (var s in seats.Where(s => s.Room == null))
        {
            var user = (await db.Users.FindAsync(s.Player))!;
            if (!user.IsActive || s.Offline != null || now >= s.Joined.AddMinutes(5) ||
                !await db.Set<Category>().AnyAsync(c => c.Enabled && c.Stake == s.Stake && c.Prize == s.Prize))
            {
                Pay(user, s, "refund", s.Stake);
                Seats.Remove(s);
            }
            else pool.Add(s);
        }
        foreach (var a in pool.Where(s => s.Room == null))
        {
            var b = pool.Where(s => s != a && s.Room == null && s.Stake == a.Stake && s.Minutes == a.Minutes &&
                s.Rematch == a.Rematch && (a.Rematch != null || Math.Abs(a.Rating-s.Rating) <= 75 + 8*(now-a.Joined).TotalSeconds))
                .OrderBy(s => Math.Abs(a.Rating-s.Rating) + Math.Abs(a.Ping-s.Ping)/4 + s.Ping/5).FirstOrDefault();
            if (b == null) continue;
            async Task<int> Balance(Guid player) => await db.GameRooms.Where(r => r.Stake != null &&
                (r.WhitePlayerId == player || r.BlackPlayerId == player)).SumAsync(r => r.WhitePlayerId == player ? 1 : -1);
            var diff = await Balance(a.Player) - await Balance(b.Player);
            var white = diff < 0 || diff == 0 && RandomNumberGenerator.GetInt32(2) == 0;
            var room = new GameRoom { Code = Guid.NewGuid().ToString("N").ToUpperInvariant(), CreatedAtUtc = now,
                WhitePlayerId = white ? a.Player : b.Player, BlackPlayerId = white ? b.Player : a.Player,
                Stake = a.Stake, Minutes = a.Minutes, WhiteMs = a.Minutes*60000, BlackMs = a.Minutes*60000, GameStatus = "Ready" };
            a.Room = b.Room = room.Code;
            var since = now.AddHours(-1);
            if (await db.GameRooms.CountAsync(r => r.CreatedAtUtc > since &&
                (r.WhitePlayerId == a.Player && r.BlackPlayerId == b.Player || r.WhitePlayerId == b.Player && r.BlackPlayerId == a.Player)) >= 3)
                Record(a.Player, "flag:pair:" + room.Code, "Repeated pairing with " + b.Player);
            foreach (var s in new[] { a, b }) Record(s.Player, "match:" + s.Ticket, room.Code);
            db.GameRooms.Add(room);
            changes.Add(Snapshot(room));
        }
        return changes;
    });

    public Task<bool> Report(Guid player, string code) => Atomic(async () =>
    {
        if (!await db.GameRooms.AnyAsync(r => r.Code == code && (r.WhitePlayerId == player || r.BlackPlayerId == player)))
            throw new HubException("Unknown game.");
        var key = $"report:{player}:{code}";
        if (!await Log.AnyAsync(j => j.Key == key)) Record(player, key, code);
        return true;
    });
}

public sealed class ArenaWorker(IServiceScopeFactory scopes, IHubContext<GameHub> hub, ILogger<ArenaWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(1));
        while (await timer.WaitForNextTickAsync(ct))
        {
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                var arena = scope.ServiceProvider.GetRequiredService<Arena>();
                foreach (var r in await arena.Sweep())
                {
                    if (r.GameStatus == "Ready")
                        await hub.Clients.Users(r.WhitePlayerId.ToString()!, r.BlackPlayerId.ToString()!).SendAsync("MatchFound", r.RoomCode, ct);
                    else await hub.Clients.Group("game:" + r.RoomCode).SendAsync("GameState", r, ct);
                }
            }
            catch (Exception ex) when (!ct.IsCancellationRequested)
            {
                logger.LogError(ex, "Arena sweep failed");
                await Task.Delay(5000, ct);
            }
        }
    }
}
