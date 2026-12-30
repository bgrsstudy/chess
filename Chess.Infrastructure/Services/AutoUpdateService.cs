using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Domain.Entities;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Chess.Infrastructure.Services;

public sealed partial class AutoUpdateService(
    ChessDbContext db,
    IOptions<AutoUpdateOptions> options,
    IOptions<JwtOptions> jwtOptions,
    TimeProvider time) : IAutoUpdateService
{
    private static readonly string[] AllowedTelemetryEvents =
        ["check", "download_start", "download_ok", "apply_ok", "apply_fail", "rollback", "config_ok", "config_fail"];

    private static readonly string[] AllowedReleaseStatuses = ["draft", "active", "paused", "rolled_back"];

    public const string DefaultConfigJson = """
        {
          "schemaVersion": 1,
          "maintenance": { "enabled": false, "message": "" },
          "announcement": { "enabled": false, "title": "", "body": "", "level": "info" },
          "features": {
            "onlineArena": true,
            "friendlyMatches": true,
            "chessAcademy": true,
            "stockfishCoach": true,
            "dailyRewards": true,
            "leaderboards": true,
            "cameraAnalysis": true,
            "autoUpdateBanner": true
          },
          "home": {
            "layout": "default",
            "sections": ["arena", "friend", "ai", "academy", "leaderboard", "rewards"]
          },
          "theme": {
            "defaultBoardStyle": 0,
            "defaultPieceStyle": 0,
            "pieceGlideMs": 900,
            "backgroundImageUrl": null,
            "animationsEnabled": true
          },
          "matchmaking": {
            "enabled": true,
            "maxPingMs": 450,
            "graceSeconds": 45,
            "categories": [0, 100, 200, 500, 1000, 5000]
          },
          "rewards": {
            "dailyCoins": 200,
            "enabled": true
          },
          "academy": {
            "enabled": true,
            "defaultLessonId": "opening-center"
          },
          "stockfish": {
            "enabled": true,
            "defaultDifficulty": "easy",
            "maxDepth": 16
          }
        }
        """;

    [GeneratedRegex(@"^\d+\.\d+\.\d+$")]
    private static partial Regex SemVerRegex();

    [GeneratedRegex(@"^[a-fA-F0-9]{64}$")]
    private static partial Regex Sha256Regex();

    [GeneratedRegex(@"^[a-zA-Z0-9_.-]{1,64}$")]
    private static partial Regex FeatureKeyRegex();

    private byte[] GetSigningKeyBytes()
    {
        var configured = options.Value.SigningKey;
        if (!string.IsNullOrWhiteSpace(configured))
            return Encoding.UTF8.GetBytes(configured);

        // Fallback to domain-separated key derived from JWT signing key when AutoUpdate:SigningKey is unset.
        return SHA256.HashData(Encoding.UTF8.GetBytes("auto-update:" + jwtOptions.Value.SigningKey));
    }

    public static string ComputeSha256Hex(string content) =>
        Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(content)));

    public string SignPayload(string canonicalPayload)
    {
        using var hmac = new HMACSHA256(GetSigningKeyBytes());
        return Convert.ToHexStringLower(hmac.ComputeHash(Encoding.UTF8.GetBytes(canonicalPayload)));
    }

    public bool VerifySignature(string canonicalPayload, string signatureHex)
    {
        if (string.IsNullOrWhiteSpace(signatureHex) || !Sha256Regex().IsMatch(signatureHex))
            return false;
        var expected = Encoding.UTF8.GetBytes(SignPayload(canonicalPayload));
        var actual = Encoding.UTF8.GetBytes(signatureHex.ToLowerInvariant());
        return CryptographicOperations.FixedTimeEquals(expected, actual);
    }

    public static int CompareSemVer(string a, string b)
    {
        var pa = ParseSemVer(a);
        var pb = ParseSemVer(b);
        if (pa.Major != pb.Major) return pa.Major.CompareTo(pb.Major);
        if (pa.Minor != pb.Minor) return pa.Minor.CompareTo(pb.Minor);
        return pa.Patch.CompareTo(pb.Patch);
    }

    private static (int Major, int Minor, int Patch) ParseSemVer(string v)
    {
        var clean = v.Trim().TrimStart('v', 'V').Split('-', '+')[0];
        var parts = clean.Split('.');
        int.TryParse(parts.ElementAtOrDefault(0), out var maj);
        int.TryParse(parts.ElementAtOrDefault(1), out var min);
        int.TryParse(parts.ElementAtOrDefault(2), out var pat);
        return (maj, min, pat);
    }

    public static int ComputeRolloutBucket(string seed)
    {
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(seed));
        var value = BitConverter.ToUInt32(hash, 0);
        return (int)(value % 100) + 1; // 1..100
    }

    public (string? NormalizedJson, string? Error) ValidateRemoteConfig(string rawJson)
    {
        if (string.IsNullOrWhiteSpace(rawJson))
            return (null, "Configuration JSON cannot be empty.");

        var maxBytes = options.Value.MaxConfigBytes > 0 ? options.Value.MaxConfigBytes : 32768;
        if (Encoding.UTF8.GetByteCount(rawJson) > maxBytes)
            return (null, $"Configuration exceeds maximum allowed size ({maxBytes} bytes).");

        JsonNode? node;
        try
        {
            node = JsonNode.Parse(rawJson);
        }
        catch (JsonException)
        {
            return (null, "Invalid JSON syntax.");
        }

        if (node is not JsonObject root)
            return (null, "Configuration root must be a JSON object.");

        if (root["schemaVersion"] is not JsonValue sv || !sv.TryGetValue<int>(out var schemaVersion) || schemaVersion != 1)
            return (null, "schemaVersion must be integer 1.");

        // Validate optional background URL is HTTPS only (no javascript:, data:, or plain HTTP).
        if (root["theme"] is JsonObject theme)
        {
            var bg = theme["backgroundImageUrl"]?.GetValue<string?>();
            if (!string.IsNullOrEmpty(bg) &&
                (!Uri.TryCreate(bg, UriKind.Absolute, out var bgUri) || bgUri.Scheme != Uri.UriSchemeHttps))
                return (null, "theme.backgroundImageUrl must be a valid HTTPS URL.");

            if (theme["pieceGlideMs"] is JsonValue glideVal &&
                glideVal.TryGetValue<int>(out var glideMs) && (glideMs < 100 || glideMs > 2500))
                return (null, "theme.pieceGlideMs must be between 100 and 2500.");
        }

        if (root["rewards"] is JsonObject rewards &&
            rewards["dailyCoins"] is JsonValue coinsVal &&
            coinsVal.TryGetValue<int>(out var coins) && (coins < 0 || coins > 10000))
            return (null, "rewards.dailyCoins must be between 0 and 10000.");

        if (root["stockfish"] is JsonObject sf &&
            sf["maxDepth"] is JsonValue depthVal &&
            depthVal.TryGetValue<int>(out var depth) && (depth < 1 || depth > 24))
            return (null, "stockfish.maxDepth must be between 1 and 24.");

        if (root["features"] is JsonObject features)
        {
            foreach (var kv in features)
            {
                if (!FeatureKeyRegex().IsMatch(kv.Key))
                    return (null, $"Invalid feature key: {kv.Key}.");
                if (kv.Value is not JsonValue fv || !fv.TryGetValue<bool>(out _))
                    return (null, $"Feature '{kv.Key}' must be a boolean.");
            }
        }

        if (root["maintenance"] is JsonObject maint &&
            maint["enabled"] is JsonValue me && !me.TryGetValue<bool>(out _))
            return (null, "maintenance.enabled must be a boolean.");

        return (root.ToJsonString(new JsonSerializerOptions { WriteIndented = false }), null);
    }

    public async Task<UpdateCheckResponse> CheckForUpdateAsync(
        UpdateCheckRequest request,
        Guid? userId,
        CancellationToken ct = default)
    {
        var channel = UpdateChannels.Normalize(request.Channel);
        var platform = UpdatePlatforms.Normalize(request.Platform);
        var currentVer = SemVerRegex().IsMatch(request.CurrentVersion?.Trim() ?? "")
            ? request.CurrentVersion!.Trim()
            : "1.0.0";
        var now = time.GetUtcNow();

        var configVersion = await db.RemoteConfigVersions.AsNoTracking()
            .Where(c => c.Channel == channel && c.Status == "active")
            .OrderByDescending(c => c.Version)
            .Select(c => c.Version)
            .FirstOrDefaultAsync(ct);

        var candidates = await db.AppReleases.AsNoTracking()
            .Where(r => r.Channel == channel && r.Status == "active" &&
                        (r.Platform == platform || r.Platform == "all"))
            .OrderByDescending(r => r.PublishedAtUtc)
            .Take(25)
            .ToListAsync(ct);

        var latest = candidates
            .OrderByDescending(r => ParseSemVer(r.Version))
            .ThenByDescending(r => r.BuildNumber)
            .ThenByDescending(r => r.PatchNumber)
            .FirstOrDefault();

        var seed = $"{userId?.ToString() ?? request.DeviceId ?? "anon"}:{latest?.Id}";
        var bucket = ComputeRolloutBucket(seed);

        if (latest is null)
        {
            return new UpdateCheckResponse(
                UpdateAvailable: false,
                Mandatory: false,
                ForceUpgrade: false,
                Channel: channel,
                Platform: platform,
                CurrentVersion: currentVer,
                LatestVersion: currentVer,
                MinSupportedVersion: "1.0.0",
                LatestBuildNumber: request.BuildNumber,
                LatestPatchNumber: request.CurrentPatch,
                ReleaseType: null,
                ReleaseNotes: null,
                ArtifactUrl: null,
                Sha256Checksum: null,
                Signature: null,
                ConfigVersion: configVersion,
                ShorebirdPatchId: null,
                Nonce: request.Nonce,
                ServerTimeUtc: now,
                SupabaseUrl: NullIfEmpty(options.Value.SupabaseUrl),
                SupabaseAnonKey: NullIfEmpty(options.Value.SupabaseAnonKey));
        }

        var cmp = CompareSemVer(latest.Version, currentVer);
        var newerBuild = cmp > 0 || (cmp == 0 && latest.BuildNumber > request.BuildNumber);
        var newerPatch = cmp == 0 && latest.BuildNumber == request.BuildNumber && latest.PatchNumber > request.CurrentPatch;
        var inRollout = bucket <= latest.RolloutPercent;
        var forceUpgrade = CompareSemVer(currentVer, latest.MinSupportedVersion) < 0;
        var updateAvailable = (newerBuild || newerPatch) && (inRollout || forceUpgrade || latest.Mandatory);

        return new UpdateCheckResponse(
            UpdateAvailable: updateAvailable,
            Mandatory: updateAvailable && (latest.Mandatory || forceUpgrade),
            ForceUpgrade: forceUpgrade,
            Channel: channel,
            Platform: platform,
            CurrentVersion: currentVer,
            LatestVersion: latest.Version,
            MinSupportedVersion: latest.MinSupportedVersion,
            LatestBuildNumber: latest.BuildNumber,
            LatestPatchNumber: latest.PatchNumber,
            ReleaseType: latest.ReleaseType,
            ReleaseNotes: latest.ReleaseNotes,
            ArtifactUrl: updateAvailable ? latest.ArtifactUrl : null,
            Sha256Checksum: updateAvailable ? latest.Sha256Checksum : null,
            Signature: updateAvailable ? latest.Signature : null,
            ConfigVersion: configVersion,
            ShorebirdPatchId: updateAvailable ? latest.ShorebirdPatchId : null,
            Nonce: request.Nonce,
            ServerTimeUtc: now,
            SupabaseUrl: NullIfEmpty(options.Value.SupabaseUrl),
            SupabaseAnonKey: NullIfEmpty(options.Value.SupabaseAnonKey));
    }

    public async Task<SignedConfigResponse> GetSignedConfigAsync(
        string channel,
        int? sinceVersion,
        string? nonce,
        CancellationToken ct = default)
    {
        var normChannel = UpdateChannels.Normalize(channel);
        var now = time.GetUtcNow();

        var active = await db.RemoteConfigVersions.AsNoTracking()
            .Where(c => c.Channel == normChannel && c.Status == "active")
            .OrderByDescending(c => c.Version)
            .FirstOrDefaultAsync(ct);

        if (active is null)
        {
            var normalizedDefault = ValidateRemoteConfig(DefaultConfigJson).NormalizedJson!;
            var checksum = ComputeSha256Hex(normalizedDefault);
            var sig = SignPayload($"{normChannel}:0:{checksum}");
            return new SignedConfigResponse(
                Version: 0,
                Channel: normChannel,
                ConfigJson: normalizedDefault,
                Sha256Checksum: checksum,
                Signature: sig,
                Nonce: nonce,
                PublishedAtUtc: now,
                ServerTimeUtc: now,
                NotModified: sinceVersion is 0);
        }

        if (sinceVersion.HasValue && sinceVersion.Value == active.Version)
        {
            return new SignedConfigResponse(
                Version: active.Version,
                Channel: normChannel,
                ConfigJson: string.Empty,
                Sha256Checksum: active.Sha256Checksum,
                Signature: active.Signature,
                Nonce: nonce,
                PublishedAtUtc: active.PublishedAtUtc,
                ServerTimeUtc: now,
                NotModified: true);
        }

        return new SignedConfigResponse(
            Version: active.Version,
            Channel: normChannel,
            ConfigJson: active.ConfigJson,
            Sha256Checksum: active.Sha256Checksum,
            Signature: active.Signature,
            Nonce: nonce,
            PublishedAtUtc: active.PublishedAtUtc,
            ServerTimeUtc: now,
            NotModified: false);
    }

    public async Task RecordTelemetryAsync(
        UpdateTelemetryRequest request,
        Guid? userId,
        CancellationToken ct = default)
    {
        var evtType = request.EventType?.Trim().ToLowerInvariant() ?? "";
        if (!AllowedTelemetryEvents.Contains(evtType))
            throw new ArgumentException("Unsupported telemetry event type.");

        var deviceHash = ComputeSha256Hex(string.IsNullOrWhiteSpace(request.DeviceId) ? "unknown" : request.DeviceId)[..32];
        var evt = new UpdateTelemetryEvent
        {
            UserId = userId,
            DeviceId = deviceHash,
            Platform = UpdatePlatforms.Normalize(request.Platform),
            Channel = UpdateChannels.Normalize(request.Channel),
            CurrentVersion = SafeSlice(request.CurrentVersion, 32, "1.0.0"),
            TargetVersion = request.TargetVersion is null ? null : SafeSlice(request.TargetVersion, 32, ""),
            PatchNumber = request.PatchNumber,
            EventType = evtType,
            ErrorCode = request.ErrorCode is null ? null : SafeSlice(request.ErrorCode, 64, ""),
            CreatedAtUtc = time.GetUtcNow(),
            UpdatedAtUtc = time.GetUtcNow()
        };
        db.UpdateTelemetryEvents.Add(evt);
        await db.SaveChangesAsync(ct);
    }

    public async Task<AdminUpdateDashboard> GetAdminDashboardAsync(string channel, CancellationToken ct = default)
    {
        var normChannel = UpdateChannels.Normalize(channel);
        var releases = await db.AppReleases.AsNoTracking()
            .Where(r => r.Channel == normChannel)
            .OrderByDescending(r => r.PublishedAtUtc)
            .Take(50)
            .ToListAsync(ct);

        var configs = await db.RemoteConfigVersions.AsNoTracking()
            .Where(c => c.Channel == normChannel)
            .OrderByDescending(c => c.Version)
            .Take(30)
            .ToListAsync(ct);

        var audit = await db.UpdateAuditLogs.AsNoTracking()
            .OrderByDescending(a => a.CreatedAtUtc)
            .Take(50)
            .ToListAsync(ct);

        var since = time.GetUtcNow().AddDays(-30);
        var events = await db.UpdateTelemetryEvents.AsNoTracking()
            .Where(e => e.CreatedAtUtc >= since)
            .ToListAsync(ct);

        var activeRelease = releases
            .Where(r => r.Status == "active")
            .OrderByDescending(r => ParseSemVer(r.Version))
            .ThenByDescending(r => r.BuildNumber)
            .ThenByDescending(r => r.PatchNumber)
            .FirstOrDefault();

        var activeConfig = configs.FirstOrDefault(c => c.Status == "active");
        var appliesOk = events.Count(e => e.EventType == "apply_ok");
        var appliesFail = events.Count(e => e.EventType == "apply_fail");
        var totalApplies = appliesOk + appliesFail;

        var analytics = new UpdateAnalyticsSummary(
            TotalChecks: events.Count(e => e.EventType == "check"),
            DownloadsSucceeded: events.Count(e => e.EventType == "download_ok"),
            AppliesSucceeded: appliesOk,
            AppliesFailed: appliesFail,
            Rollbacks: events.Count(e => e.EventType == "rollback"),
            SuccessRatePercent: totalApplies == 0 ? 100.0 : Math.Round(100.0 * appliesOk / totalApplies, 1),
            ActiveClientVersions: events
                .GroupBy(e => e.CurrentVersion)
                .ToDictionary(g => g.Key, g => g.Select(x => x.DeviceId).Distinct().Count()),
            EventsByChannel: events
                .GroupBy(e => e.Channel)
                .ToDictionary(g => g.Key, g => g.Count()));

        return new AdminUpdateDashboard(
            Channel: normChannel,
            LatestVersion: activeRelease?.Version,
            LatestPatchNumber: activeRelease?.PatchNumber ?? 0,
            MinSupportedVersion: activeRelease?.MinSupportedVersion ?? "1.0.0",
            ActiveConfigVersion: activeConfig?.Version ?? 0,
            ActiveConfigJson: activeConfig?.ConfigJson ?? ValidateRemoteConfig(DefaultConfigJson).NormalizedJson!,
            Releases: releases.Select(ToReleaseDto).ToList(),
            ConfigHistory: configs.Select(ToConfigDto).ToList(),
            AuditLogs: audit.Select(a => new AuditLogDto(a.Id, a.ActorId, a.Action, a.TargetType, a.TargetId, a.DetailJson, a.CreatedAtUtc)).ToList(),
            Analytics: analytics);
    }

    public async Task<(AppReleaseDto? Release, UpdateNotificationPayload? Notification, string? Error)> PublishReleaseAsync(
        Guid actorId, PublishReleaseRequest request, CancellationToken ct = default)
    {
        if (!SemVerRegex().IsMatch(request.Version?.Trim() ?? ""))
            return (null, null, "Version must follow semantic versioning (e.g. 1.0.0).");
        if (!SemVerRegex().IsMatch(request.MinSupportedVersion?.Trim() ?? ""))
            return (null, null, "MinSupportedVersion must follow semantic versioning.");
        if (!UpdateChannels.IsValid(request.Channel))
            return (null, null, "Channel must be stable, beta, or developer.");
        if (!UpdatePlatforms.IsValid(request.Platform))
            return (null, null, "Platform must be android, ios, web, or all.");
        if (request.ReleaseType is not ("release" or "patch"))
            return (null, null, "ReleaseType must be release or patch.");
        if (request.RolloutPercent is < 1 or > 100)
            return (null, null, "RolloutPercent must be between 1 and 100.");
        if (request.BuildNumber < 1 || request.PatchNumber < 0)
            return (null, null, "Invalid build or patch number.");

        if (!string.IsNullOrWhiteSpace(request.ArtifactUrl) &&
            (!Uri.TryCreate(request.ArtifactUrl, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps))
            return (null, null, "ArtifactUrl must use HTTPS.");

        if (!string.IsNullOrWhiteSpace(request.Sha256Checksum) && !Sha256Regex().IsMatch(request.Sha256Checksum))
            return (null, null, "Sha256Checksum must be a 64-character hex string.");

        var now = time.GetUtcNow();
        var channel = UpdateChannels.Normalize(request.Channel);
        var platform = UpdatePlatforms.Normalize(request.Platform);
        var version = request.Version!.Trim();
        var checksum = string.IsNullOrWhiteSpace(request.Sha256Checksum)
            ? ComputeSha256Hex($"{channel}:{platform}:{version}:{request.BuildNumber}:{request.PatchNumber}:{request.ArtifactUrl}")
            : request.Sha256Checksum.ToLowerInvariant();
        var signature = SignPayload($"{channel}:{platform}:{version}:{request.BuildNumber}:{request.PatchNumber}:{checksum}");

        var release = new AppRelease
        {
            Version = version,
            BuildNumber = request.BuildNumber,
            PatchNumber = request.PatchNumber,
            Platform = platform,
            Channel = channel,
            ReleaseType = request.ReleaseType,
            Mandatory = request.Mandatory,
            MinSupportedVersion = request.MinSupportedVersion!.Trim(),
            RolloutPercent = request.RolloutPercent,
            Status = "active",
            ReleaseNotes = SafeSlice(request.ReleaseNotes, 2000, ""),
            ArtifactUrl = NullIfEmpty(request.ArtifactUrl),
            Sha256Checksum = checksum,
            Signature = signature,
            ShorebirdPatchId = NullIfEmpty(request.ShorebirdPatchId),
            PublishedBy = actorId,
            PublishedAtUtc = now,
            CreatedAtUtc = now,
            UpdatedAtUtc = now
        };

        db.AppReleases.Add(release);
        AddAudit(actorId, "publish_release", "AppRelease", release.Id.ToString(), new
        {
            release.Version,
            release.BuildNumber,
            release.PatchNumber,
            release.Channel,
            release.Platform,
            release.RolloutPercent,
            release.Mandatory
        });
        await db.SaveChangesAsync(ct);

        var note = new UpdateNotificationPayload(
            Kind: release.ReleaseType,
            Channel: release.Channel,
            Version: release.Version,
            PatchNumber: release.PatchNumber,
            ConfigVersion: null,
            Mandatory: release.Mandatory,
            Summary: release.ReleaseNotes,
            PublishedAtUtc: now);

        return (ToReleaseDto(release), note, null);
    }

    public async Task<(AppReleaseDto? Release, UpdateNotificationPayload? Notification, string? Error)> RollbackReleaseAsync(
        Guid actorId, Guid releaseId, CancellationToken ct = default)
    {
        var release = await db.AppReleases.SingleOrDefaultAsync(r => r.Id == releaseId, ct);
        if (release is null) return (null, null, "Release not found.");

        release.Status = "rolled_back";
        release.UpdatedAtUtc = time.GetUtcNow();
        AddAudit(actorId, "rollback_release", "AppRelease", release.Id.ToString(), new
        {
            release.Version,
            release.PatchNumber,
            release.Channel,
            release.Platform
        });
        await db.SaveChangesAsync(ct);

        var note = new UpdateNotificationPayload(
            Kind: "rollback",
            Channel: release.Channel,
            Version: release.Version,
            PatchNumber: release.PatchNumber,
            ConfigVersion: null,
            Mandatory: false,
            Summary: $"Rolled back {release.Version} (patch {release.PatchNumber})",
            PublishedAtUtc: release.UpdatedAtUtc);

        return (ToReleaseDto(release), note, null);
    }

    public async Task<(AppReleaseDto? Release, string? Error)> UpdateRolloutAsync(
        Guid actorId, Guid releaseId, UpdateRolloutRequest request, CancellationToken ct = default)
    {
        if (request.RolloutPercent is < 1 or > 100)
            return (null, "RolloutPercent must be between 1 and 100.");
        if (request.Status is not null && !AllowedReleaseStatuses.Contains(request.Status))
            return (null, "Invalid release status.");
        if (request.MinSupportedVersion is not null && !SemVerRegex().IsMatch(request.MinSupportedVersion.Trim()))
            return (null, "MinSupportedVersion must follow semantic versioning.");

        var release = await db.AppReleases.SingleOrDefaultAsync(r => r.Id == releaseId, ct);
        if (release is null) return (null, "Release not found.");

        release.RolloutPercent = request.RolloutPercent;
        if (request.Status is not null) release.Status = request.Status;
        if (request.Mandatory.HasValue) release.Mandatory = request.Mandatory.Value;
        if (request.MinSupportedVersion is not null) release.MinSupportedVersion = request.MinSupportedVersion.Trim();
        release.UpdatedAtUtc = time.GetUtcNow();

        AddAudit(actorId, "update_rollout", "AppRelease", release.Id.ToString(), new
        {
            release.RolloutPercent,
            release.Status,
            release.Mandatory,
            release.MinSupportedVersion
        });
        await db.SaveChangesAsync(ct);

        return (ToReleaseDto(release), null);
    }

    public async Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> PublishConfigAsync(
        Guid actorId, PublishConfigRequest request, CancellationToken ct = default)
    {
        if (!UpdateChannels.IsValid(request.Channel))
            return (null, null, "Channel must be stable, beta, or developer.");

        var (normalized, err) = ValidateRemoteConfig(request.ConfigJson);
        if (err is not null || normalized is null)
            return (null, null, err);

        var channel = UpdateChannels.Normalize(request.Channel);
        var now = time.GetUtcNow();
        var nextVersion = (await db.RemoteConfigVersions
            .Where(c => c.Channel == channel)
            .Select(c => (int?)c.Version)
            .MaxAsync(ct) ?? 0) + 1;

        var checksum = ComputeSha256Hex(normalized);
        var signature = SignPayload($"{channel}:{nextVersion}:{checksum}");

        var cfg = new RemoteConfigVersion
        {
            Version = nextVersion,
            Channel = channel,
            ConfigJson = normalized,
            Sha256Checksum = checksum,
            Signature = signature,
            Status = "active",
            Notes = SafeSlice(request.Notes, 500, ""),
            PublishedBy = actorId,
            PublishedAtUtc = now,
            CreatedAtUtc = now,
            UpdatedAtUtc = now
        };

        db.RemoteConfigVersions.Add(cfg);
        AddAudit(actorId, "publish_config", "RemoteConfigVersion", cfg.Version.ToString(), new
        {
            cfg.Channel,
            cfg.Version,
            cfg.Sha256Checksum,
            cfg.Notes
        });
        await db.SaveChangesAsync(ct);

        var note = new UpdateNotificationPayload(
            Kind: "config",
            Channel: channel,
            Version: null,
            PatchNumber: null,
            ConfigVersion: cfg.Version,
            Mandatory: false,
            Summary: cfg.Notes,
            PublishedAtUtc: now);

        return (ToConfigDto(cfg), note, null);
    }

    public async Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> RollbackConfigAsync(
        Guid actorId, int targetVersion, string channel, CancellationToken ct = default)
    {
        var normChannel = UpdateChannels.Normalize(channel);
        var target = await db.RemoteConfigVersions.AsNoTracking()
            .SingleOrDefaultAsync(c => c.Channel == normChannel && c.Version == targetVersion, ct);
        if (target is null) return (null, null, $"Config version {targetVersion} not found on {normChannel}.");

        // Publish a new monotonic version carrying the target snapshot so clients always move forward cleanly.
        var (dto, note, err) = await PublishConfigAsync(
            actorId,
            new PublishConfigRequest(normChannel, target.ConfigJson, $"Rollback to config v{targetVersion}"),
            ct);

        if (dto is not null)
        {
            AddAudit(actorId, "rollback_config", "RemoteConfigVersion", dto.Version.ToString(), new
            {
                Channel = normChannel,
                RolledBackToVersion = targetVersion,
                NewVersion = dto.Version
            });
            await db.SaveChangesAsync(ct);
        }

        return (dto, note, err);
    }

    public async Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> EmergencyToggleFeatureAsync(
        Guid actorId, EmergencyFeatureRequest request, CancellationToken ct = default)
    {
        if (!UpdateChannels.IsValid(request.Channel))
            return (null, null, "Channel must be stable, beta, or developer.");
        if (!FeatureKeyRegex().IsMatch(request.FeatureKey ?? ""))
            return (null, null, "Invalid feature key.");

        var channel = UpdateChannels.Normalize(request.Channel);
        var current = await db.RemoteConfigVersions.AsNoTracking()
            .Where(c => c.Channel == channel && c.Status == "active")
            .OrderByDescending(c => c.Version)
            .FirstOrDefaultAsync(ct);

        var root = JsonNode.Parse(current?.ConfigJson ?? DefaultConfigJson)!.AsObject();
        if (root["features"] is not JsonObject features)
        {
            features = new JsonObject();
            root["features"] = features;
        }
        features[request.FeatureKey!] = request.Enabled;

        var (dto, note, err) = await PublishConfigAsync(
            actorId,
            new PublishConfigRequest(
                channel,
                root.ToJsonString(),
                $"Emergency toggle: {request.FeatureKey}={(request.Enabled ? "ON" : "OFF")} ({SafeSlice(request.Reason, 120, "")})"),
            ct);

        if (dto is not null)
        {
            AddAudit(actorId, "emergency_disable", "FeatureFlag", request.FeatureKey!, new
            {
                Channel = channel,
                request.Enabled,
                Reason = SafeSlice(request.Reason, 200, ""),
                ConfigVersion = dto.Version
            });
            await db.SaveChangesAsync(ct);
            note = note! with { Kind = "feature_toggle" };
        }

        return (dto, note, err);
    }

    private void AddAudit(Guid actorId, string action, string targetType, string targetId, object detail)
    {
        db.UpdateAuditLogs.Add(new UpdateAuditLog
        {
            ActorId = actorId,
            Action = action,
            TargetType = targetType,
            TargetId = targetId,
            DetailJson = JsonSerializer.Serialize(detail),
            CreatedAtUtc = time.GetUtcNow(),
            UpdatedAtUtc = time.GetUtcNow()
        });
    }

    private static AppReleaseDto ToReleaseDto(AppRelease r) => new(
        r.Id, r.Version, r.BuildNumber, r.PatchNumber, r.Platform, r.Channel, r.ReleaseType,
        r.Mandatory, r.MinSupportedVersion, r.RolloutPercent, r.Status, r.ReleaseNotes,
        r.ArtifactUrl, r.Sha256Checksum, r.Signature, r.ShorebirdPatchId, r.PublishedAtUtc);

    private static RemoteConfigDto ToConfigDto(RemoteConfigVersion c) => new(
        c.Id, c.Version, c.Channel, c.ConfigJson, c.Sha256Checksum, c.Signature, c.Status, c.Notes, c.PublishedAtUtc);

    private static string SafeSlice(string? value, int maxLen, string fallback)
    {
        if (string.IsNullOrWhiteSpace(value)) return fallback;
        var trimmed = value.Trim();
        return trimmed.Length <= maxLen ? trimmed : trimmed[..maxLen];
    }

    private static string? NullIfEmpty(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();
}
