using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.EntityFrameworkCore;

namespace Chess.Tests;

public sealed class GameRoomColorTests
{
    private static ChessDbContext CreateInMemoryDb()
    {
        var options = new DbContextOptionsBuilder<ChessDbContext>()
            .UseInMemoryDatabase($"chess_rooms_{Guid.NewGuid()}")
            .Options;
        return new ChessDbContext(options);
    }

    [Fact]
    public async Task Test1_PlayerASelectsWhite_PlayerBRequestsWhite_PlayerBGetsBlack()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var playerA = Guid.NewGuid();
        var playerB = Guid.NewGuid();

        var joinA = await service.CreateOrJoinRoomAsync("ROOM1", playerA, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM1", playerB, "white");

        Assert.Equal("w", joinA.AssignedColor);
        Assert.Equal("b", joinB.AssignedColor);
        Assert.Equal("InProgress", joinB.State!.GameStatus);
    }

    [Fact]
    public async Task Test2_PlayerASelectsBlack_PlayerBRequestsBlack_PlayerBGetsWhite()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var playerA = Guid.NewGuid();
        var playerB = Guid.NewGuid();

        var joinA = await service.CreateOrJoinRoomAsync("ROOM2", playerA, "black");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM2", playerB, "black");

        Assert.Equal("b", joinA.AssignedColor);
        Assert.Equal("w", joinB.AssignedColor);
    }

    [Fact]
    public async Task Test3_PlayerASelectsWhite_PlayerBSelectsBlack_AssignedCorrectly()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var playerA = Guid.NewGuid();
        var playerB = Guid.NewGuid();

        var joinA = await service.CreateOrJoinRoomAsync("ROOM3", playerA, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM3", playerB, "black");

        Assert.Equal("w", joinA.AssignedColor);
        Assert.Equal("b", joinB.AssignedColor);
    }

    [Fact]
    public async Task Test4_PlayerASelectsBlack_PlayerBSelectsWhite_AssignedCorrectly()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var playerA = Guid.NewGuid();
        var playerB = Guid.NewGuid();

        var joinA = await service.CreateOrJoinRoomAsync("ROOM4", playerA, "black");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM4", playerB, "white");

        Assert.Equal("b", joinA.AssignedColor);
        Assert.Equal("w", joinB.AssignedColor);
    }

    [Fact]
    public async Task Test5_WhiteAttemptsToMoveBlackPiece_Rejected()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM5", white, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM5", black, "black");

        var move = await service.SubmitMoveAsync("ROOM5", white, "b", "new-fen", "e7e5", joinB.State!.Version);
        Assert.False(move.Succeeded);
    }

    [Fact]
    public async Task Test6_BlackAttemptsToMoveWhitePiece_Rejected()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM6", white, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM6", black, "black");

        var move = await service.SubmitMoveAsync("ROOM6", black, "w", "new-fen", "e2e4", joinB.State!.Version);
        Assert.False(move.Succeeded);
    }

    [Fact]
    public async Task Test7_BlackAttemptsToMoveBeforeWhite_Rejected()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM7", white, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM7", black, "black");

        var move = await service.SubmitMoveAsync("ROOM7", black, "b", "new-fen", "e7e5", joinB.State!.Version);
        Assert.False(move.Succeeded);
    }

    [Fact]
    public async Task Test8_SimultaneousMoveWithStaleVersion_Rejected()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM8", white, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM8", black, "black");
        var initialVersion = joinB.State!.Version;

        var first = await service.SubmitMoveAsync("ROOM8", white, "w", "fen-after-e4", "e4", initialVersion);
        var stale = await service.SubmitMoveAsync("ROOM8", black, "b", "fen-stale", "e5", initialVersion);

        Assert.True(first.Succeeded);
        Assert.False(stale.Succeeded);
    }

    [Fact]
    public async Task Test9_BothClientsReceiveIdenticalBoardPosition()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM9", white, "white");
        var joinB = await service.CreateOrJoinRoomAsync("ROOM9", black, "black");
        await service.SubmitMoveAsync("ROOM9", white, "w", "fen-after-e4", "e4", joinB.State!.Version);

        var viewA = await service.GetRoomAsync("ROOM9");
        var viewB = await service.GetRoomAsync("ROOM9");

        Assert.NotNull(viewA);
        Assert.Equal(viewA, viewB);
        Assert.Equal("fen-after-e4", viewA!.BoardFen);
        Assert.Equal("b", viewA.CurrentTurn);
        Assert.Equal("e4", viewA.MoveHistory);
    }

    [Fact]
    public async Task Test10_ReconnectingPlayersRetainOriginalAssignedColors()
    {
        await using var db = CreateInMemoryDb();
        var service = new GameRoomService(db);
        var white = Guid.NewGuid();
        var black = Guid.NewGuid();

        await service.CreateOrJoinRoomAsync("ROOM10", white, "white");
        await service.CreateOrJoinRoomAsync("ROOM10", black, "black");

        var reconnectWhite = await service.CreateOrJoinRoomAsync("ROOM10", white, "black");
        var reconnectBlack = await service.CreateOrJoinRoomAsync("ROOM10", black, "white");

        Assert.Equal("w", reconnectWhite.AssignedColor);
        Assert.Equal("b", reconnectBlack.AssignedColor);
    }
}
