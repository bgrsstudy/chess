using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Chess.Tests;

public sealed class AutoUpdateTests
{
    private static (AutoUpdateService Service, ChessDbContext Db) CreateService()
    {
        var dbOptions = new DbContextOptionsBuilder<ChessDbContext>()
            .UseInMemoryDatabase($"chess_autoupdate_{Guid.NewGuid()}")
            .Options;
        var db = new ChessDbContext(dbOptions);
        var updateOpts = Options.Create(new AutoUpdateOptions
        {
            SigningKey = "test-signing-key-with-more-than-32-bytes-length!!",
            MaxConfigBytes = 32768
        });
        var jwtOpts = Options.Create(new JwtOptions { SigningKey = "jwt-fallback-key-with-32-plus-bytes!!" });
        return (new AutoUpdateService(db, updateOpts, jwtOpts, TimeProvider.System), db);
    }

    [Fact]
    public void ValidateRemoteConfig_AcceptsDefault_RejectsUnsafePayloads()
    {
        var (svc, _) = CreateService();

        var ok = svc.ValidateRemoteConfig(AutoUpdateService.DefaultConfigJson);
        Assert.Null(ok.Error);
        Assert.NotNull(ok.NormalizedJson);

        Assert.NotNull(svc.ValidateRemoteConfig("{bad json").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":2}""").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":1,"theme":{"backgroundImageUrl":"http://insecure.example/bg.png"}}""").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":1,"theme":{"pieceGlideMs":50}}""").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":1,"features":{"onlineArena":"yes"}}""").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":1,"rewards":{"dailyCoins":999999}}""").Error);
        Assert.NotNull(svc.ValidateRemoteConfig("""{"schemaVersion":1,"stockfish":{"maxDepth":40}}""").Error);
    }

    [Fact]
    public void SigningAndRolloutBucket_AreDeterministicAndTamperEvident()
    {
        var (svc, _) = CreateService();
        var sig = svc.SignPayload("stable:1:abc");
        Assert.True(svc.VerifySignature("stable:1:abc", sig));
        Assert.False(svc.VerifySignature("stable:1:abd", sig));
        Assert.False(svc.VerifySignature("stable:1:abc", "not-a-hex-sig"));

        var bucketA = AutoUpdateService.ComputeRolloutBucket("user-123:release-1");
        var bucketB = AutoUpdateService.ComputeRolloutBucket("user-123:release-1");
        Assert.Equal(bucketA, bucketB);
        Assert.InRange(bucketA, 1, 100);
    }

    [Fact]
    public async Task PublishCheckAndRollbackRelease_WorksEndToEnd()
    {
        var (svc, db) = CreateService();
        var ownerId = Guid.NewGuid();

        var (release, note, err) = await svc.PublishReleaseAsync(ownerId, new PublishReleaseRequest(
            Version: "1.1.0",
            BuildNumber: 2,
            PatchNumber: 1,
            Platform: "android",
            Channel: "stable",
            ReleaseType: "patch",
            Mandatory: false,
            MinSupportedVersion: "1.0.5",
            RolloutPercent: 100,
            ReleaseNotes: "Smooth 900ms glide patch",
            ArtifactUrl: "https://chess-w6ys.onrender.com/chess-test.apk",
            Sha256Checksum: null,
            ShorebirdPatchId: "patch-001"));

        Assert.Null(err);
        Assert.NotNull(release);
        Assert.NotNull(note);
        Assert.Equal("patch", note!.Kind);

        // Client on 1.0.0 is below minSupportedVersion 1.0.5 => force upgrade + mandatory.
        var check = await svc.CheckForUpdateAsync(
            new UpdateCheckRequest("1.0.0", BuildNumber: 1, CurrentPatch: 0, Platform: "android", Channel: "stable", DeviceId: "dev-1", Nonce: "n1"),
            Guid.NewGuid());
        Assert.True(check.UpdateAvailable);
        Assert.True(check.ForceUpgrade);
        Assert.True(check.Mandatory);
        Assert.Equal("n1", check.Nonce);
        Assert.Equal("patch-001", check.ShorebirdPatchId);

        // Rollback removes active availability.
        var (rolled, rbNote, rbErr) = await svc.RollbackReleaseAsync(ownerId, release!.Id);
        Assert.Null(rbErr);
        Assert.Equal("rolled_back", rolled!.Status);
        Assert.Equal("rollback", rbNote!.Kind);

        var afterRollback = await svc.CheckForUpdateAsync(
            new UpdateCheckRequest("1.0.0", BuildNumber: 1, CurrentPatch: 0, Platform: "android", Channel: "stable"),
            Guid.NewGuid());
        Assert.False(afterRollback.UpdateAvailable);
        Assert.Equal(2, await db.UpdateAuditLogs.CountAsync());
    }

    [Fact]
    public async Task ConfigPublishRollbackAndEmergencyToggle_MaintainMonotonicVersions()
    {
        var (svc, _) = CreateService();
        var ownerId = Guid.NewGuid();

        var (v1, _, err1) = await svc.PublishConfigAsync(ownerId, new PublishConfigRequest(
            "stable", AutoUpdateService.DefaultConfigJson, "Initial config"));
        Assert.Null(err1);
        Assert.Equal(1, v1!.Version);

        var notMod = await svc.GetSignedConfigAsync("stable", sinceVersion: 1, nonce: "n2");
        Assert.True(notMod.NotModified);
        Assert.Empty(notMod.ConfigJson);

        var (v2, toggleNote, err2) = await svc.EmergencyToggleFeatureAsync(ownerId, new EmergencyFeatureRequest(
            "stable", "stockfishCoach", false, "Maintenance"));
        Assert.Null(err2);
        Assert.Equal(2, v2!.Version);
        Assert.Equal("feature_toggle", toggleNote!.Kind);
        Assert.Contains("\"stockfishCoach\":false", v2.ConfigJson);

        var (v3, _, err3) = await svc.RollbackConfigAsync(ownerId, 1, "stable");
        Assert.Null(err3);
        Assert.Equal(3, v3!.Version);
        Assert.Contains("\"stockfishCoach\":true", v3.ConfigJson);
    }

    [Fact]
    public async Task RecordTelemetry_ComputesSuccessRateAndActiveVersions()
    {
        var (svc, _) = CreateService();
        var ownerId = Guid.NewGuid();

        await svc.RecordTelemetryAsync(new UpdateTelemetryRequest("d1", "android", "stable", "1.0.0", "1.0.1", 1, "check"), null);
        await svc.RecordTelemetryAsync(new UpdateTelemetryRequest("d1", "android", "stable", "1.0.0", "1.0.1", 1, "apply_ok"), null);
        await svc.RecordTelemetryAsync(new UpdateTelemetryRequest("d2", "android", "stable", "1.0.1", "1.0.2", 1, "apply_fail", "E_NET"), null);

        var dashboard = await svc.GetAdminDashboardAsync("stable");
        Assert.Equal(1, dashboard.Analytics.TotalChecks);
        Assert.Equal(1, dashboard.Analytics.AppliesSucceeded);
        Assert.Equal(1, dashboard.Analytics.AppliesFailed);
        Assert.Equal(50.0, dashboard.Analytics.SuccessRatePercent);
        Assert.Equal(2, dashboard.Analytics.ActiveClientVersions.Count);
        Assert.Empty(dashboard.AuditLogs);
        _ = ownerId;
    }
}
