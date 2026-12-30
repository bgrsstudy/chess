namespace Chess.Application.Common.Interfaces;

public static class UpdateChannels
{
    public static readonly string[] All = ["stable", "beta", "developer"];
    public static bool IsValid(string? channel) =>
        channel is not null && All.Contains(channel.Trim().ToLowerInvariant());
    public static string Normalize(string? channel) =>
        IsValid(channel) ? channel!.Trim().ToLowerInvariant() : "stable";
}

public static class UpdatePlatforms
{
    public static readonly string[] All = ["android", "ios", "web", "all"];
    public static bool IsValid(string? platform) =>
        platform is not null && All.Contains(platform.Trim().ToLowerInvariant());
    public static string Normalize(string? platform) =>
        IsValid(platform) ? platform!.Trim().ToLowerInvariant() : "android";
}

public sealed record UpdateCheckRequest(
    string CurrentVersion,
    int BuildNumber = 1,
    int CurrentPatch = 0,
    string Platform = "android",
    string Channel = "stable",
    string? DeviceId = null,
    string? Nonce = null);

public sealed record UpdateCheckResponse(
    bool UpdateAvailable,
    bool Mandatory,
    bool ForceUpgrade,
    string Channel,
    string Platform,
    string CurrentVersion,
    string LatestVersion,
    string MinSupportedVersion,
    int LatestBuildNumber,
    int LatestPatchNumber,
    string? ReleaseType,
    string? ReleaseNotes,
    string? ArtifactUrl,
    string? Sha256Checksum,
    string? Signature,
    int ConfigVersion,
    string? ShorebirdPatchId,
    string? Nonce,
    DateTimeOffset ServerTimeUtc,
    string? SupabaseUrl = null,
    string? SupabaseAnonKey = null);

public sealed record SignedConfigResponse(
    int Version,
    string Channel,
    string ConfigJson,
    string Sha256Checksum,
    string Signature,
    string? Nonce,
    DateTimeOffset PublishedAtUtc,
    DateTimeOffset ServerTimeUtc,
    bool NotModified = false);

public sealed record UpdateTelemetryRequest(
    string DeviceId,
    string Platform,
    string Channel,
    string CurrentVersion,
    string? TargetVersion,
    int? PatchNumber,
    string EventType,
    string? ErrorCode = null);

public sealed record PublishReleaseRequest(
    string Version,
    int BuildNumber,
    int PatchNumber,
    string Platform,
    string Channel,
    string ReleaseType,
    bool Mandatory,
    string MinSupportedVersion,
    int RolloutPercent,
    string ReleaseNotes,
    string? ArtifactUrl,
    string? Sha256Checksum,
    string? ShorebirdPatchId);

public sealed record UpdateRolloutRequest(
    int RolloutPercent,
    string? Status = null,
    bool? Mandatory = null,
    string? MinSupportedVersion = null);

public sealed record PublishConfigRequest(
    string Channel,
    string ConfigJson,
    string Notes);

public sealed record EmergencyFeatureRequest(
    string Channel,
    string FeatureKey,
    bool Enabled,
    string Reason);

public sealed record UpdateNotificationPayload(
    string Kind, // release | patch | config | rollback | feature_toggle
    string Channel,
    string? Version,
    int? PatchNumber,
    int? ConfigVersion,
    bool Mandatory,
    string? Summary,
    DateTimeOffset PublishedAtUtc);

public sealed record UpdateAnalyticsSummary(
    int TotalChecks,
    int DownloadsSucceeded,
    int AppliesSucceeded,
    int AppliesFailed,
    int Rollbacks,
    double SuccessRatePercent,
    Dictionary<string, int> ActiveClientVersions,
    Dictionary<string, int> EventsByChannel);

public sealed record AdminUpdateDashboard(
    string Channel,
    string? LatestVersion,
    int LatestPatchNumber,
    string MinSupportedVersion,
    int ActiveConfigVersion,
    string ActiveConfigJson,
    IReadOnlyList<AppReleaseDto> Releases,
    IReadOnlyList<RemoteConfigDto> ConfigHistory,
    IReadOnlyList<AuditLogDto> AuditLogs,
    UpdateAnalyticsSummary Analytics);

public sealed record AppReleaseDto(
    Guid Id,
    string Version,
    int BuildNumber,
    int PatchNumber,
    string Platform,
    string Channel,
    string ReleaseType,
    bool Mandatory,
    string MinSupportedVersion,
    int RolloutPercent,
    string Status,
    string ReleaseNotes,
    string? ArtifactUrl,
    string Sha256Checksum,
    string Signature,
    string? ShorebirdPatchId,
    DateTimeOffset PublishedAtUtc);

public sealed record RemoteConfigDto(
    Guid Id,
    int Version,
    string Channel,
    string ConfigJson,
    string Sha256Checksum,
    string Signature,
    string Status,
    string Notes,
    DateTimeOffset PublishedAtUtc);

public sealed record AuditLogDto(
    Guid Id,
    Guid ActorId,
    string Action,
    string TargetType,
    string TargetId,
    string DetailJson,
    DateTimeOffset CreatedAtUtc);

public interface IAutoUpdateService
{
    Task<UpdateCheckResponse> CheckForUpdateAsync(UpdateCheckRequest request, Guid? userId, CancellationToken ct = default);
    Task<SignedConfigResponse> GetSignedConfigAsync(string channel, int? sinceVersion, string? nonce, CancellationToken ct = default);
    Task RecordTelemetryAsync(UpdateTelemetryRequest request, Guid? userId, CancellationToken ct = default);

    Task<AdminUpdateDashboard> GetAdminDashboardAsync(string channel, CancellationToken ct = default);
    Task<(AppReleaseDto? Release, UpdateNotificationPayload? Notification, string? Error)> PublishReleaseAsync(
        Guid actorId, PublishReleaseRequest request, CancellationToken ct = default);
    Task<(AppReleaseDto? Release, UpdateNotificationPayload? Notification, string? Error)> RollbackReleaseAsync(
        Guid actorId, Guid releaseId, CancellationToken ct = default);
    Task<(AppReleaseDto? Release, string? Error)> UpdateRolloutAsync(
        Guid actorId, Guid releaseId, UpdateRolloutRequest request, CancellationToken ct = default);
    Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> PublishConfigAsync(
        Guid actorId, PublishConfigRequest request, CancellationToken ct = default);
    Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> RollbackConfigAsync(
        Guid actorId, int targetVersion, string channel, CancellationToken ct = default);
    Task<(RemoteConfigDto? Config, UpdateNotificationPayload? Notification, string? Error)> EmergencyToggleFeatureAsync(
        Guid actorId, EmergencyFeatureRequest request, CancellationToken ct = default);
}
