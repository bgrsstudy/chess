using Chess.Application.Common.Options;
using Microsoft.Extensions.Options;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.EntityFrameworkCore;

namespace Chess.Tests;

public sealed class AiPermissionTests
{
    internal static AiPermissionService Permissions(ChessDbContext db, string email = "Owner@chess.local")
        => new(db, Options.Create(new OwnerSetupOptions { Email = email }));

    private static ChessDbContext CreateInMemoryDb()
    {
        var options = new DbContextOptionsBuilder<ChessDbContext>()
            .UseInMemoryDatabase($"chess_ai_perms_{Guid.NewGuid()}")
            .Options;
        return new ChessDbContext(options);
    }

    private static async Task<(User Owner, User Player)> SeedUsersAsync(ChessDbContext db)
    {
        var owner = new User
        {
            Email = "owner@chess.local",
            NormalizedEmail = "OWNER@CHESS.LOCAL",
            DisplayName = "Owner",
            PasswordHash = "hashed",
            Role = UserRole.Owner,
            IsEmailVerified = true,
            IsActive = true
        };

        var player = new User
        {
            Email = "player@chess.local",
            NormalizedEmail = "PLAYER@CHESS.LOCAL",
            DisplayName = "Player",
            PasswordHash = "hashed",
            Role = UserRole.Player,
            IsEmailVerified = true,
            IsActive = true
        };

        db.Users.AddRange(owner, player);
        await db.SaveChangesAsync();
        return (owner, player);
    }

    [Fact]
    public async Task Test1_VerifiedOwnerHasAssistantInHumanGames()
    {
        await using var db = CreateInMemoryDb();
        var (owner, _) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var decision = await permissions.CanAccessDeveloperPanelAsync(owner.Id, GameMode.HumanVsHuman);
        Assert.True(decision.Allowed);
        Assert.True((await permissions.CanExplainWithNemotronAsync(owner.Id, GameMode.HumanVsHuman)).Allowed);
        Assert.False((await permissions.CanAnalyzeInGameAsync(owner.Id, (GameMode)99)).Allowed);
    }

    [Fact]
    public async Task Test2_PlayerJoinsHumanVsHuman_DeveloperPanelUnavailable()
    {
        await using var db = CreateInMemoryDb();
        var (_, player) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var decision = await permissions.CanAccessDeveloperPanelAsync(player.Id, GameMode.HumanVsHuman);
        Assert.False(decision.Allowed);
    }

    [Fact]
    public async Task Test3_PlayerCallsAiAnalysisInHumanVsHuman_Denied()
    {
        await using var db = CreateInMemoryDb();
        var (_, player) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var decision = await permissions.CanAnalyzeInGameAsync(player.Id, GameMode.HumanVsHuman);
        Assert.False(decision.Allowed);
    }

    [Fact]
    public async Task Test4_PlayerAttemptsDeveloperSignalRAnalysis_Denied()
    {
        await using var db = CreateInMemoryDb();
        var (_, player) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var analysisDecision = await permissions.CanAnalyzeInGameAsync(player.Id, GameMode.HumanVsHuman);
        var explainDecision = await permissions.CanExplainWithNemotronAsync(player.Id, GameMode.HumanVsHuman);
        Assert.False(analysisDecision.Allowed);
        Assert.False(explainDecision.Allowed);
    }

    [Fact]
    public async Task Test5_OwnerRequestsStockfishAnalysis_ReturnsAnalysis()
    {
        await using var db = CreateInMemoryDb();
        var (owner, _) = await SeedUsersAsync(db);
        var permissions = Permissions(db);
        var ai = new AiAnalysisService();

        var decision = await permissions.CanAnalyzeInGameAsync(owner.Id, GameMode.Practice);
        Assert.True(decision.Allowed);

        var result = await ai.AnalyzePositionAsync("startpos");
        Assert.NotEmpty(result.BestMove);
        Assert.NotEmpty(result.AlternativeMoves);
        Assert.NotEmpty(result.Evaluation);
    }

    [Fact]
    public async Task Test6_OwnerRequestsNemotronExplanation_ReturnsExplanation()
    {
        await using var db = CreateInMemoryDb();
        var (owner, _) = await SeedUsersAsync(db);
        var permissions = Permissions(db);
        var ai = new AiAnalysisService();

        var decision = await permissions.CanExplainWithNemotronAsync(owner.Id, GameMode.Practice);
        Assert.True(decision.Allowed);

        var result = await ai.ExplainPositionAsync("startpos", "Why is e4 strong?");
        Assert.Contains("e4", result.Explanation);
    }

    [Fact]
    public async Task Test7_OwnerLogsOut_UnauthenticatedAccessRevoked()
    {
        await using var db = CreateInMemoryDb();
        await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var panelDecision = await permissions.CanAccessDeveloperPanelAsync(null, GameMode.HumanVsHuman);
        var analysisDecision = await permissions.CanAnalyzeInGameAsync(null, GameMode.HumanVsHuman);
        Assert.False(panelDecision.Allowed);
        Assert.False(analysisDecision.Allowed);
    }

    [Fact]
    public async Task Test8_PlayerCannotChangeAiConfigurationOrEscalateRole()
    {
        await using var db = CreateInMemoryDb();
        var (_, player) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var configDecision = await permissions.CanConfigureAiAsync(player.Id);
        Assert.False(configDecision.Allowed);
    }

    [Fact]
    public async Task PlayerCannotUseAssistantEvenInPracticeOrComputerModes()
    {
        await using var db = CreateInMemoryDb();
        var (_, player) = await SeedUsersAsync(db);
        var permissions = Permissions(db);

        var practice = await permissions.CanAnalyzeInGameAsync(player.Id, GameMode.Practice);
        var vsAi = await permissions.CanAnalyzeInGameAsync(player.Id, GameMode.HumanVsAi);
        var nemotronPractice = await permissions.CanExplainWithNemotronAsync(player.Id, GameMode.Practice);

        Assert.False(practice.Allowed);
        Assert.False(vsAi.Allowed);
        Assert.False(nemotronPractice.Allowed);
    }

    [Fact]
    public async Task OnlyConfiguredVerifiedActiveOwnerGetsAccess()
    {
        await using var db = CreateInMemoryDb();
        var (owner, player) = await SeedUsersAsync(db);
        var service = Permissions(db);
        Assert.True((await service.CanConfigureAiAsync(owner.Id)).Allowed);
        Assert.True((await service.CanAccessDeveloperPanelAsync(owner.Id, GameMode.HumanVsAi)).Allowed);
        Assert.False((await Permissions(db, "").CanConfigureAiAsync(owner.Id)).Allowed);
        player.Role = UserRole.Owner;
        owner.IsEmailVerified = false;
        await db.SaveChangesAsync();
        foreach (var id in new[] { player.Id, owner.Id })
        {
            Assert.False((await service.CanAnalyzeInGameAsync(id, GameMode.Practice)).Allowed);
            Assert.False((await service.CanExplainWithNemotronAsync(id, GameMode.HumanVsAi)).Allowed);
            Assert.False((await service.CanConfigureAiAsync(id)).Allowed);
        }
        owner.IsEmailVerified = true;
        owner.IsActive = false;
        await db.SaveChangesAsync();
        Assert.False((await service.CanConfigureAiAsync(owner.Id)).Allowed);
        owner.IsActive = true;
        owner.Role = UserRole.Player;
        await db.SaveChangesAsync();
        Assert.False((await service.CanConfigureAiAsync(owner.Id)).Allowed);
    }
}
