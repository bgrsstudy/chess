using System.Security.Claims;
using System.Security.Cryptography;
using Chess.Domain.Entities;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Chess.API.Hubs;

public sealed record ClubAction(string Action, int Tier = 0, Guid Peer = default, Guid Request = default);

public static class Club
{
    private static readonly int[] Prices = [100, 200, 520];
    private static readonly int[] Packs = [10, 25, 50, 100, 200, 520];
    private static readonly System.Collections.Concurrent.ConcurrentDictionary<Guid, DateTimeOffset> LastSeen = new();
    private static readonly TimeSpan PresenceTimeout = TimeSpan.FromSeconds(60);

    internal static void MarkOnline(Guid playerId) => LastSeen[playerId] = DateTimeOffset.UtcNow;

    internal static bool IsOnline(Guid playerId) =>
        GameHub.IsOnline(playerId) ||
        (LastSeen.TryGetValue(playerId, out var seen) && DateTimeOffset.UtcNow - seen <= PresenceTimeout);

    private static Guid Player(ClaimsPrincipal principal) =>
        Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!);

    private static string? TryGetPeer(string key)
    {
        var parts = key.Split(':');
        return parts.Length >= 3 ? parts[2] : null;
    }

    // Automatically expire unapproved sent/pending friend requests after 24 hours.
    private static readonly TimeSpan FriendRequestExpiry = TimeSpan.FromHours(24);

    private static bool IsActiveLink(Journal row, DateTimeOffset now)
    {
        if (row.Detail == "removed") return false;
        if (row.Detail is "sent" or "pending" && now - row.At >= FriendRequestExpiry)
            return false;
        return true;
    }

    // Journal is append-only in PostgreSQL (journal_guard rejects UPDATE/DELETE).
    // Store every friend state change as a new immutable event row and read the latest per peer.
    private static async Task<Dictionary<Guid, string>> LoadLinkStatesAsync(
        DbSet<Journal> log,
        Guid playerId,
        CancellationToken ct = default)
    {
        var now = DateTimeOffset.UtcNow;
        var rows = await log.AsNoTracking()
            .Where(j => j.Player == playerId && (j.Key.StartsWith("link:") || j.Key.StartsWith("linkevt:")))
            .ToListAsync(ct);

        var states = new Dictionary<Guid, string>();
        foreach (var group in rows
                     .Select(r => (Row: r, PeerRaw: TryGetPeer(r.Key)))
                     .Where(x => Guid.TryParse(x.PeerRaw, out _))
                     .GroupBy(x => Guid.Parse(x.PeerRaw!)))
        {
            var latest = group
                .OrderByDescending(x => x.Row.At)
                .ThenByDescending(x => x.Row.Key, StringComparer.Ordinal)
                .First()
                .Row;
            if (IsActiveLink(latest, now))
                states[group.Key] = latest.Detail;
        }
        return states;
    }

    private static async Task<string?> GetLatestLinkStateAsync(
        DbSet<Journal> log,
        Guid playerId,
        Guid peerId,
        CancellationToken ct = default)
    {
        var prefixOld = $"link:{playerId}:{peerId}";
        var prefixNew = $"linkevt:{playerId}:{peerId}:";
        var latest = await log.AsNoTracking()
            .Where(j => j.Player == playerId && (j.Key == prefixOld || j.Key.StartsWith(prefixNew)))
            .OrderByDescending(j => j.At)
            .ThenByDescending(j => j.Key)
            .FirstOrDefaultAsync(ct);
        return latest is null || !IsActiveLink(latest, DateTimeOffset.UtcNow) ? null : latest.Detail;
    }

    public static void MapClub(this WebApplication app)
    {
        var club = app.MapGroup("/api/club").RequireAuthorization();
        club.MapGet("", async (ClaimsPrincipal principal, ChessDbContext db, CancellationToken ct) =>
        {
            var id = Player(principal);
            MarkOnline(id);
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == id && u.IsActive, ct);
            var rows = db.Set<Journal>().AsNoTracking().Where(j => j.Player == id);
            var owned = await rows.Where(j => j.Key.StartsWith("chest:")).Select(j => j.Detail).ToListAsync(ct);
            var states = await LoadLinkStatesAsync(db.Set<Journal>(), id, ct);
            var ids = states.Keys.ToArray();
            var names = await db.Users.Where(u => ids.Contains(u.Id) && u.IsActive)
                .ToDictionaryAsync(u => u.Id, u => u.DisplayName, ct);
            var contacts = states
                .Where(kv => names.ContainsKey(kv.Key))
                .Select(kv => new
                {
                    peer = kv.Key,
                    name = names[kv.Key],
                    status = kv.Value,
                    online = IsOnline(kv.Key)
                });
            var inbox = await rows.Where(j => j.Key.StartsWith("received:"))
                .OrderByDescending(j => j.At).Take(20).Select(j => new { j.Detail, j.At, j.Delta }).ToListAsync(ct);
            var wins = await rows.CountAsync(j => j.Key.StartsWith("clubwin:"), ct);
            return Results.Ok(new
            {
                id,
                user.Coins,
                user.Gems,
                user.Stars,
                wins,
                owned,
                contacts,
                inbox,
                prices = Prices,
                packs = Packs,
                coinsPerGem = 10
            });
        });
        club.MapPost("", async (ClaimsPrincipal principal, ChessDbContext db, Arena arena, ClubAction input) =>
        {
            var id = Player(principal);
            MarkOnline(id);
            return await arena.Atomic(() => Apply(db, id, input));
        });
    }

    public static async Task<IResult> Apply(ChessDbContext db, Guid id, ClubAction input)
    {
        var me = await db.Users.SingleOrDefaultAsync(u => u.Id == id && u.IsActive);
        if (me == null) return Results.Forbid();
        var log = db.Set<Journal>();
        var now = DateTimeOffset.UtcNow;
        var stamp = now.UtcTicks.ToString("D19", System.Globalization.CultureInfo.InvariantCulture);
        var day = now.ToString("yyyyMMdd", System.Globalization.CultureInfo.InvariantCulture);
        IResult Fail(string error) => Results.BadRequest(new { error });
        void Add(Guid player, string key, string detail, int delta = 0) =>
            log.Add(new Journal { Player = player, Key = key, Detail = detail, At = now, Delta = delta });
        void AddLinkEvent(Guid player, Guid otherId, string detail) =>
            Add(player, $"linkevt:{player}:{otherId}:{stamp}:{Guid.NewGuid():N}", detail);

        if (input.Action == "chest")
        {
            if ((uint)input.Tier >= Prices.Length) return Fail("Unknown chest.");
            var key = $"chest:{id}:{input.Tier}";
            if (await log.AnyAsync(j => j.Key == key)) return Results.Ok();
            if (me.Gems < Prices[input.Tier]) return Fail("You need more gems.");
            me.Gems -= Prices[input.Tier];
            Add(id, key, input.Tier.ToString());
            return Results.Ok();
        }
        if (input.Action == "exchange")
        {
            if (!Packs.Contains(input.Tier) || input.Request == Guid.Empty) return Fail("Unknown pack.");
            var key = $"exchange:{id}:{input.Request}";
            if (await log.AnyAsync(j => j.Key == key)) return Results.Ok();
            var cost = input.Tier * 10;
            if (me.Coins < cost) return Fail("You need more coins.");
            me.Coins -= cost;
            me.Gems = checked(me.Gems + input.Tier);
            Add(id, key, $"{input.Tier} gems", -cost);
            return Results.Ok();
        }

        var other = input.Peer;
        if (other == id || other == Guid.Empty) return Fail("Enter another player's code.");
        var peer = await db.Users.SingleOrDefaultAsync(u => u.Id == other && u.IsActive);
        if (peer == null) return Fail("Player unavailable.");

        var myState = await GetLatestLinkStateAsync(log, id, other);
        var theirState = await GetLatestLinkStateAsync(log, other, id);

        if (input.Action == "request")
        {
            if (myState != null || theirState != null)
                return Fail(myState?.StartsWith("friend") == true ? "Already friends." : "Friend request already pending.");
            var myFriends = await LoadLinkStatesAsync(log, id);
            var theirFriends = await LoadLinkStatesAsync(log, other);
            if (myFriends.Count >= 200 || theirFriends.Count >= 200)
                return Fail("Friend list full.");
            AddLinkEvent(id, other, "sent");
            AddLinkEvent(other, id, "pending");
            return Results.Ok();
        }
        if (myState == null || theirState == null)
        {
            if (input.Action == "remove") return Results.Ok();
            return Fail("Refresh your friend list.");
        }
        if (input.Action == "remove")
        {
            AddLinkEvent(id, other, "removed");
            AddLinkEvent(other, id, "removed");
            return Results.Ok();
        }
        if (input.Action == "accept" && myState == "pending" && theirState == "sent")
        {
            AddLinkEvent(id, other, "friend");
            AddLinkEvent(other, id, "friend");
            return Results.Ok();
        }
        if (!myState.StartsWith("friend") || !theirState.StartsWith("friend"))
            return Fail("Check your friend requests.");
        if (input.Action == "close" && myState == theirState)
        {
            AddLinkEvent(id, other, "friend");
            AddLinkEvent(other, id, "friend");
            return Results.Ok();
        }
        if (input.Action == "challenge" && myState == "friend")
        {
            var code = Convert.ToHexString(RandomNumberGenerator.GetBytes(10));
            AddLinkEvent(id, other, "friend:" + code);
            AddLinkEvent(other, id, "friend:" + code);
            return Results.Ok(new { code });
        }
        if (input.Action == "gift")
        {
            var key = $"gift:{id}:{day}";
            if (await log.AnyAsync(j => j.Key == key)) return Fail("One gift per day. Try again tomorrow.");
            if (me.Coins < 10) return Fail("You need 10 coins.");
            me.Coins -= 10;
            peer.Coins = checked(peer.Coins + 10);
            Add(id, key, other.ToString(), -10);
            Add(other, $"received:{id}:{day}", me.DisplayName, 10);
            return Results.Ok();
        }
        return Fail("Unknown action.");
    }
}
