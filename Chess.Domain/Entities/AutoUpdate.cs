using Chess.Domain.Common;

namespace Chess.Domain.Entities;

public sealed class AppRelease : BaseEntity
{
    public string Version { get; set; } = "1.0.0";
    public int BuildNumber { get; set; } = 1;
    public int PatchNumber { get; set; }
    public string Platform { get; set; } = "android"; // android | ios | web | all
    public string Channel { get; set; } = "stable";   // stable | beta | developer
    public string ReleaseType { get; set; } = "patch"; // release | patch
    public bool Mandatory { get; set; }
    public string MinSupportedVersion { get; set; } = "1.0.0";
    public int RolloutPercent { get; set; } = 100;
    public string Status { get; set; } = "active";    // draft | active | paused | rolled_back
    public string ReleaseNotes { get; set; } = string.Empty;
    public string? ArtifactUrl { get; set; }
    public string Sha256Checksum { get; set; } = string.Empty;
    public string Signature { get; set; } = string.Empty;
    public string? ShorebirdPatchId { get; set; }
    public Guid PublishedBy { get; set; }
    public DateTimeOffset PublishedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class RemoteConfigVersion : BaseEntity
{
    public int Version { get; set; }
    public string Channel { get; set; } = "stable"; // stable | beta | developer
    public string ConfigJson { get; set; } = "{}";
    public string Sha256Checksum { get; set; } = string.Empty;
    public string Signature { get; set; } = string.Empty;
    public string Status { get; set; } = "active"; // draft | active | rolled_back
    public string Notes { get; set; } = string.Empty;
    public Guid PublishedBy { get; set; }
    public DateTimeOffset PublishedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class UpdateTelemetryEvent : BaseEntity
{
    public Guid? UserId { get; set; }
    public string DeviceId { get; set; } = string.Empty;
    public string Platform { get; set; } = "android";
    public string Channel { get; set; } = "stable";
    public string CurrentVersion { get; set; } = "1.0.0";
    public string? TargetVersion { get; set; }
    public int? PatchNumber { get; set; }
    public string EventType { get; set; } = "check"; // check | download_start | download_ok | apply_ok | apply_fail | rollback | config_ok | config_fail
    public string? ErrorCode { get; set; }
}

public sealed class UpdateAuditLog : BaseEntity
{
    public Guid ActorId { get; set; }
    public string Action { get; set; } = string.Empty;
    public string TargetType { get; set; } = string.Empty;
    public string TargetId { get; set; } = string.Empty;
    public string DetailJson { get; set; } = "{}";
}
