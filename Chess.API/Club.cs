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
    private static Guid Player(ClaimsPrincipal principal) =>
        Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public static void MapClub(this WebApplication app)
    {
        var club = app.MapGroup("/api/club").RequireAuthorization();
        club.MapGet("", async (ClaimsPrincipal principal, ChessDbContext db, CancellationToken ct) =>
        {
            var id = Player(principal);
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == id && u.IsActive, ct);
            var rows = db.Set<Journal>().AsNoTracking().Where(j => j.Player == id);
            var owned = await rows.Where(j => j.Key.StartsWith("chest:")).Select(j => j.Detail).ToListAsync(ct);
            var links = await rows.Where(j => j.Key.StartsWith("link:")).ToListAsync(ct);
            var ids = links.Select(l => Guid.Parse(l.Key.Split(':')[2])).ToArray();
            var names = await db.Users.Where(u => ids.Contains(u.Id) && u.IsActive)
                .ToDictionaryAsync(u => u.Id, u => u.DisplayName, ct);
            var contacts = links.Select(l => new { peer = Guid.Parse(l.Key.Split(':')[2]), l.Detail })
                .Where(l => names.ContainsKey(l.peer))
                .Select(l => new { l.peer, name = names[l.peer], status = l.Detail, online = GameHub.IsOnline(l.peer) });
            var inbox = await rows.Where(j => j.Key.StartsWith("received:"))
                .OrderByDescending(j => j.At).Take(20).Select(j => new { j.Detail, j.At, j.Delta }).ToListAsync(ct);
            var wins = await rows.CountAsync(j => j.Key.StartsWith("clubwin:"), ct);
            return Results.Ok(new { id, user.Coins, user.Gems, user.Stars, wins, owned, contacts, inbox,
                prices = Prices, packs = Packs, coinsPerGem = 10 });
        });
        club.MapPost("", async (ClaimsPrincipal principal, ChessDbContext db, Arena arena, ClubAction input) =>
            await arena.Atomic(() => Apply(db, Player(principal), input)));
    }

    public static async Task<IResult> Apply(ChessDbContext db, Guid id, ClubAction input)
    {
        var me = await db.Users.SingleOrDefaultAsync(u => u.Id == id && u.IsActive);
        if (me == null) return Results.Forbid();
        var log = db.Set<Journal>();
        var now = DateTimeOffset.UtcNow;
        var day = now.ToString("yyyyMMdd", System.Globalization.CultureInfo.InvariantCulture);
        IResult Fail(string error) => Results.BadRequest(new { error });
        void Add(Guid player, string key, string detail, int delta = 0) =>
            log.Add(new Journal { Player = player, Key = key, Detail = detail, At = now, Delta = delta });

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
        var mine = $"link:{id}:{other}";
        var theirs = $"link:{other}:{id}";
        var a = await log.FindAsync(mine);
        var b = await log.FindAsync(theirs);
        if (input.Action == "request" && a == null && b == null)
        {
            if (await log.CountAsync(j => (j.Player == id || j.Player == other) && j.Key.StartsWith("link:")) >= 200)
                return Fail("Friend list full.");
            Add(id, mine, "sent");
            Add(other, theirs, "pending");
            return Results.Ok();
        }
        if (a == null || b == null) return Fail("Refresh your friend list.");
        if (input.Action == "remove")
        {
            log.RemoveRange(a, b);
            return Results.Ok();
        }
        if (input.Action == "accept" && a.Detail == "pending" && b.Detail == "sent")
        {
            a.Detail = b.Detail = "friend";
            return Results.Ok();
        }
        if (!a.Detail.StartsWith("friend") || !b.Detail.StartsWith("friend")) return Fail("Check your friend requests.");
        if (input.Action == "close" && a.Detail == b.Detail) { a.Detail = b.Detail = "friend"; return Results.Ok(); }
        if (input.Action == "challenge" && a.Detail == "friend")
        {
            var code = Convert.ToHexString(RandomNumberGenerator.GetBytes(10));
            a.Detail = b.Detail = "friend:" + code;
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