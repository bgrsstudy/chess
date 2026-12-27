using Chess.API.Hubs;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;

namespace Chess.Tests;

public sealed class ArenaTests : IAsyncLifetime
{
    private sealed class Clock : TimeProvider
    {
        public DateTimeOffset Now = DateTimeOffset.UtcNow;
        public override DateTimeOffset GetUtcNow() => Now;
    }

    private readonly ChessDbContext db = new(new DbContextOptionsBuilder<ChessDbContext>()
        .UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
    private readonly Clock clock = new();
    private readonly Guid a = Guid.NewGuid(), b = Guid.NewGuid();
    private Guid white, black;
    private string code = "";
    private Arena Service => new(db, new GameRoomService(db), clock, new ConfigurationBuilder().Build());

    public async Task InitializeAsync()
    {
        await db.Database.EnsureCreatedAsync();
        db.Users.AddRange(new User { Id = a, Role = UserRole.Owner, Email = "owner@chess.local", IsEmailVerified = true }, new User { Id = b });
        await db.SaveChangesAsync();
        db.ChangeTracker.Clear();
    }
    public Task DisposeAsync() => db.DisposeAsync().AsTask();

    private Task<bool> Queue(Guid player, int stake = 100, string? prior = null) =>
        Service.Queue(player, player.ToString(), stake, 1, 25, prior);

    private async Task Start(string? prior = null)
    {
        await Task.WhenAll(Task.Run(()=>Queue(a,100,prior)),Task.Run(()=>Queue(b,100,prior)));
        var r = Assert.Single(await Service.Sweep());
        code = r.RoomCode;
        white = r.WhitePlayerId!.Value;
        black = r.BlackPlayerId!.Value;
        Assert.NotEqual(white, black);
        Assert.Equal("w",(await Service.Enter(white,white.ToString(),code,"b",true)).AssignedColor);
        Assert.Equal("b",(await Service.Enter(black,black.ToString(),code,"w",true)).AssignedColor);
        await Assert.ThrowsAsync<HubException>(()=>Move(white,"e4",1));
        clock.Now = clock.Now.AddSeconds(3);
    }
    private Task<Chess.Application.Common.Interfaces.GameRoomSnapshot> Move(Guid id,string san,int version) =>
        Service.Play(id,id.ToString(),true,code,id==white?"w":"b",san,version);

    [Fact]
    public async Task DuplicateAndInsufficientFundsCannotReserveTwice()
    {
        await Assert.ThrowsAsync<HubException>(()=>Queue(a,5000));
        await Queue(a);
        await Assert.ThrowsAsync<HubException>(()=>Queue(a));
        Assert.Empty(await Service.Sweep());
        Assert.Equal(1400,(await db.Users.AsNoTracking().SingleAsync(u=>u.Id==a)).Coins);
        await Service.Sync(a,a.ToString(),true);
        await Service.Sync(a,a.ToString(),true);
        Assert.Equal(1500,(await db.Users.AsNoTracking().SingleAsync(u=>u.Id==a)).Coins);
        Assert.Equal(2,await db.Set<Journal>().CountAsync());
    }

    [Fact]
    public async Task PrivateGameEnforcesLegalMovesAndOwnerOnlyAssistance()
    {
        await Start();
        await Assert.ThrowsAsync<HubException>(()=>Service.Enter(Guid.NewGuid(),"x",code,"w",true));
        await Assert.ThrowsAsync<HubException>(()=>Move(Guid.NewGuid(),"e4",1));
        await Assert.ThrowsAsync<HubException>(()=>Move(black,"e5",1));
        await Assert.ThrowsAsync<HubException>(()=>Move(white,"e5",1));
        await Assert.ThrowsAsync<HubException>(()=>Service.Play(white,white.ToString(),true,code,"b","e4",1));
        var permissions = AiPermissionTests.Permissions(db);
        Assert.True((await permissions.CanAnalyzeInGameAsync(a, GameMode.HumanVsHuman)).Allowed);
        Assert.True((await permissions.CanExplainWithNemotronAsync(a, GameMode.HumanVsHuman)).Allowed);
        Assert.True((await permissions.CanConfigureAiAsync(a)).Allowed);
        Assert.False((await permissions.CanAnalyzeInGameAsync(b, GameMode.HumanVsHuman)).Allowed);
        Assert.False((await permissions.CanExplainWithNemotronAsync(b, GameMode.Practice)).Allowed);
        var move = await Move(white,"e4",1);
        Assert.Equal(move.Version,(await Move(white,"e4",1)).Version);
        await Assert.ThrowsAsync<HubException>(()=>Move(white,"d4",1));
        await Service.Disconnect(white.ToString());
        await Assert.ThrowsAsync<HubException>(()=>Queue(white));
        Assert.Equal(code,await Service.Sync(white,"new"));
        var resumed=await Service.Enter(white,"new",code,"b",true);
        Assert.Equal("w",resumed.AssignedColor);
        Assert.Equal(move.BoardFen,resumed.State!.BoardFen);
        Assert.Equal(move.Tick,resumed.State.Tick);
    }

    [Theory]
    [InlineData("f3 e5 g4 Qh4#", "Black wins")]
    [InlineData("Nf3 Nf6 Ng1 Ng8 Nf3 Nf6 Ng1 Ng8", "Draw")]
    [InlineData("e4 e5 Nf3 Nc6 Bc4 Bc5 O-O", "InProgress")]
    [InlineData("a4 h5 a5 h4 a6 h3 axb7 hxg2 bxa8=Q", "InProgress")]
    [InlineData("e4 a6 e5 d5 exd6", "InProgress")]
    public async Task RulesSurviveSynchronization(string sequence, string outcome)
    {
        await Start();
        int version=1;
        foreach(var san in sequence.Split(' '))
        {
            var state=await Move(version%2==1?white:black,san,version++);
            Assert.Contains(san,state.Pgn);
        }
        Assert.Equal(outcome,(await db.GameRooms.AsNoTracking().SingleAsync()).GameStatus);
        if(outcome=="Draw") Assert.All(await db.Users.ToListAsync(),u=>Assert.Equal(1500,u.Coins));
    }

    [Fact]
    public async Task RematchAndSettlementAreIdempotent()
    {
        await Start();
        var first=white;
        await Move(white,"resign",1);
        await Move(white,"resign",1);
        Assert.Equal(1600,(await db.Users.AsNoTracking().SingleAsync(u=>u.Id==black)).Coins);
        Assert.Equal(2,await db.Set<Journal>().CountAsync(j=>j.Key.StartsWith("settle:")));
        var old=code;
        await Start(old);
        Assert.NotEqual(old,code);
        Assert.NotEqual(first,white);
    }

    [Fact]
    public async Task ClockExpiresOnce()
    {
        await Start();
        clock.Now=clock.Now.AddSeconds(61);
        var end=Assert.Single(await Service.Sweep());
        Assert.Equal("Black wins",end.GameStatus);
        Assert.Equal(0,end.WhiteMs);
        Assert.Empty(await Service.Sweep());
    }
}