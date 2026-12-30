namespace Chess.Application.Common.Options;

public sealed class AutoUpdateOptions
{
    public const string SectionName = "AutoUpdate";

    /// <summary>
    /// HMAC-SHA256 signing key for remote configurations and update manifests (keep server-side only).
    /// Must be at least 32 bytes in production.
    /// </summary>
    public string SigningKey { get; set; } = string.Empty;

    /// <summary>
    /// Optional Supabase project URL exposed to clients for Realtime config notifications.
    /// </summary>
    public string SupabaseUrl { get; set; } = string.Empty;

    /// <summary>
    /// Optional Supabase public anon key (never place service_role key here).
    /// </summary>
    public string SupabaseAnonKey { get; set; } = string.Empty;

    /// <summary>
    /// Optional Shorebird app identifier for Flutter code-push patch tracking.
    /// </summary>
    public string ShorebirdAppId { get; set; } = string.Empty;

    public int MaxConfigBytes { get; set; } = 32768;
}
