using Chess.Application.Common.Interfaces;
using Chess.Domain.Entities;
using Microsoft.EntityFrameworkCore;

namespace Chess.Infrastructure.Persistence;

public sealed class ChessDbContext : DbContext, IChessDbContext
{
    public ChessDbContext(DbContextOptions<ChessDbContext> options) : base(options)
    {
    }

    public DbSet<SystemHealthRecord> SystemHealthRecords => Set<SystemHealthRecord>();
    public DbSet<User> Users => Set<User>();
    public DbSet<GameRoom> GameRooms => Set<GameRoom>();
    public DbSet<AppRelease> AppReleases => Set<AppRelease>();
    public DbSet<RemoteConfigVersion> RemoteConfigVersions => Set<RemoteConfigVersion>();
    public DbSet<UpdateTelemetryEvent> UpdateTelemetryEvents => Set<UpdateTelemetryEvent>();
    public DbSet<UpdateAuditLog> UpdateAuditLogs => Set<UpdateAuditLog>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);
        modelBuilder.Entity<Category>().HasKey(c => c.Stake);
        modelBuilder.Entity<Category>().Property(c => c.Stake).ValueGeneratedNever();
        modelBuilder.Entity<Category>().HasData(new[] {0,100,200,500,1000,5000}
            .Select(s => new Category { Stake = s, Prize = 2*s }));
        modelBuilder.Entity<Seat>().HasKey(s => s.Player);
        modelBuilder.Entity<Seat>().HasIndex(s => s.Room);
        modelBuilder.Entity<Journal>().HasKey(j => j.Key);
        modelBuilder.Entity<Journal>().HasIndex(j => new { j.Player, j.At });
        modelBuilder.Entity<User>().Property(u => u.LastRewardDay).IsConcurrencyToken();

        modelBuilder.Entity<SystemHealthRecord>(entity =>
        {
            entity.ToTable("system_health_records");
            entity.HasKey(e => e.Id);

            entity.Property(e => e.Id)
                .HasColumnName("id")
                .ValueGeneratedNever();

            entity.Property(e => e.Component)
                .HasColumnName("component")
                .HasMaxLength(100)
                .IsRequired();

            entity.Property(e => e.Status)
                .HasColumnName("status")
                .HasMaxLength(32)
                .IsRequired();

            entity.Property(e => e.CheckedAtUtc)
                .HasColumnName("checked_at_utc")
                .IsRequired();

            entity.Property(e => e.CreatedAtUtc)
                .HasColumnName("created_at_utc")
                .IsRequired();

            entity.Property(e => e.UpdatedAtUtc)
                .HasColumnName("updated_at_utc")
                .IsRequired();

            entity.HasIndex(e => e.Component)
                .HasDatabaseName("ix_system_health_records_component");

            entity.HasIndex(e => e.CheckedAtUtc)
                .HasDatabaseName("ix_system_health_records_checked_at_utc");
        });

        modelBuilder.Entity<User>(entity =>
        {
            entity.ToTable("users", t => t.HasCheckConstraint("coins_positive", "coins >= 0"));
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.Email).HasColumnName("email").HasMaxLength(256).IsRequired();
            entity.Property(e => e.NormalizedEmail).HasColumnName("normalized_email").HasMaxLength(256).IsRequired();
            entity.Property(e => e.DisplayName).HasColumnName("display_name").HasMaxLength(100).IsRequired();
            entity.Property(e => e.PasswordHash).HasColumnName("password_hash").IsRequired();
            entity.Property(e => e.Role).HasColumnName("role").HasConversion<string>().HasMaxLength(32).IsRequired();
            entity.Property(e => e.IsEmailVerified).HasColumnName("is_email_verified").IsRequired();
            entity.Property(e => e.IsActive).HasColumnName("is_active").IsRequired();
            entity.Property(e => e.GamesPlayed).HasColumnName("games_played").HasDefaultValue(0);
            entity.Property(e => e.GamesWon).HasColumnName("games_won").HasDefaultValue(0);
            entity.Property(e => e.CurrentWinStreak).HasColumnName("current_win_streak").HasDefaultValue(0);
            entity.Property(e => e.BestWinStreak).HasColumnName("best_win_streak").HasDefaultValue(0);
            entity.Property(e => e.ComputerGamesPlayed).HasColumnName("computer_games_played").HasDefaultValue(0);
            entity.Property(e => e.ComputerGamesWon).HasColumnName("computer_games_won").HasDefaultValue(0);
            entity.Property(e => e.LastRewardDay).HasColumnName("last_reward_day").IsConcurrencyToken();
            entity.Property(e => e.Coins).HasColumnName("coins").HasDefaultValue(1500).ValueGeneratedNever().IsConcurrencyToken();
            entity.Property(e => e.Gems).HasColumnName("gems").HasDefaultValue(10).IsConcurrencyToken();
            entity.Property(e => e.Stars).HasColumnName("stars").HasDefaultValue(1);
            entity.Property(e => e.AvatarKey).HasColumnName("avatar_key").HasMaxLength(64);
            entity.Property(e => e.AvatarImageCompressed).HasColumnName("avatar_image_compressed");
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => e.NormalizedEmail).IsUnique().HasDatabaseName("ix_users_normalized_email");
        });

        modelBuilder.Entity<GameRoom>(entity =>
        {
            entity.ToTable("game_rooms");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.Code).HasColumnName("code").HasMaxLength(32).IsRequired();
            entity.Property(e => e.Mode).HasColumnName("mode").HasConversion<string>().HasMaxLength(32).IsRequired();
            entity.Property(e => e.WhitePlayerId).HasColumnName("white_player_id");
            entity.Property(e => e.BlackPlayerId).HasColumnName("black_player_id");
            entity.Property(e => e.CurrentTurn).HasColumnName("current_turn").HasMaxLength(1).IsRequired();
            entity.Property(e => e.CurrentFen).HasColumnName("current_fen").HasMaxLength(200).IsRequired();
            entity.Property(e => e.GameStatus).HasColumnName("game_status").HasMaxLength(32).IsRequired();
            entity.Property(e => e.MoveHistory).HasColumnName("move_history").IsRequired();
            entity.Property(e => e.Version).HasColumnName("version").IsConcurrencyToken().IsRequired();
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => e.Code).IsUnique().HasDatabaseName("ix_game_rooms_code");
        });

        modelBuilder.Entity<AppRelease>(entity =>
        {
            entity.ToTable("app_releases");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.Version).HasColumnName("version").HasMaxLength(32).IsRequired();
            entity.Property(e => e.BuildNumber).HasColumnName("build_number").IsRequired();
            entity.Property(e => e.PatchNumber).HasColumnName("patch_number").IsRequired();
            entity.Property(e => e.Platform).HasColumnName("platform").HasMaxLength(16).IsRequired();
            entity.Property(e => e.Channel).HasColumnName("channel").HasMaxLength(16).IsRequired();
            entity.Property(e => e.ReleaseType).HasColumnName("release_type").HasMaxLength(16).IsRequired();
            entity.Property(e => e.Mandatory).HasColumnName("mandatory").IsRequired();
            entity.Property(e => e.MinSupportedVersion).HasColumnName("min_supported_version").HasMaxLength(32).IsRequired();
            entity.Property(e => e.RolloutPercent).HasColumnName("rollout_percent").IsRequired();
            entity.Property(e => e.Status).HasColumnName("status").HasMaxLength(24).IsRequired();
            entity.Property(e => e.ReleaseNotes).HasColumnName("release_notes").IsRequired();
            entity.Property(e => e.ArtifactUrl).HasColumnName("artifact_url");
            entity.Property(e => e.Sha256Checksum).HasColumnName("sha256_checksum").HasMaxLength(64).IsRequired();
            entity.Property(e => e.Signature).HasColumnName("signature").HasMaxLength(128).IsRequired();
            entity.Property(e => e.ShorebirdPatchId).HasColumnName("shorebird_patch_id").HasMaxLength(128);
            entity.Property(e => e.PublishedBy).HasColumnName("published_by").IsRequired();
            entity.Property(e => e.PublishedAtUtc).HasColumnName("published_at_utc").IsRequired();
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => new { e.Channel, e.Platform, e.Status, e.PublishedAtUtc })
                .HasDatabaseName("ix_app_releases_channel_platform_status");
        });

        modelBuilder.Entity<RemoteConfigVersion>(entity =>
        {
            entity.ToTable("remote_config_versions");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.Version).HasColumnName("version").IsRequired();
            entity.Property(e => e.Channel).HasColumnName("channel").HasMaxLength(16).IsRequired();
            entity.Property(e => e.ConfigJson).HasColumnName("config_json").IsRequired();
            entity.Property(e => e.Sha256Checksum).HasColumnName("sha256_checksum").HasMaxLength(64).IsRequired();
            entity.Property(e => e.Signature).HasColumnName("signature").HasMaxLength(128).IsRequired();
            entity.Property(e => e.Status).HasColumnName("status").HasMaxLength(24).IsRequired();
            entity.Property(e => e.Notes).HasColumnName("notes").IsRequired();
            entity.Property(e => e.PublishedBy).HasColumnName("published_by").IsRequired();
            entity.Property(e => e.PublishedAtUtc).HasColumnName("published_at_utc").IsRequired();
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => new { e.Channel, e.Version }).IsUnique();
            entity.HasIndex(e => new { e.Channel, e.Status, e.Version })
                .HasDatabaseName("ix_remote_config_versions_channel_status");
        });

        modelBuilder.Entity<UpdateTelemetryEvent>(entity =>
        {
            entity.ToTable("update_telemetry_events");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.UserId).HasColumnName("user_id");
            entity.Property(e => e.DeviceId).HasColumnName("device_id").HasMaxLength(128).IsRequired();
            entity.Property(e => e.Platform).HasColumnName("platform").HasMaxLength(16).IsRequired();
            entity.Property(e => e.Channel).HasColumnName("channel").HasMaxLength(16).IsRequired();
            entity.Property(e => e.CurrentVersion).HasColumnName("current_version").HasMaxLength(32).IsRequired();
            entity.Property(e => e.TargetVersion).HasColumnName("target_version").HasMaxLength(32);
            entity.Property(e => e.PatchNumber).HasColumnName("patch_number");
            entity.Property(e => e.EventType).HasColumnName("event_type").HasMaxLength(32).IsRequired();
            entity.Property(e => e.ErrorCode).HasColumnName("error_code").HasMaxLength(64);
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => e.CreatedAtUtc).HasDatabaseName("ix_update_telemetry_events_created");
            entity.HasIndex(e => new { e.Channel, e.EventType }).HasDatabaseName("ix_update_telemetry_events_channel_event");
        });

        modelBuilder.Entity<UpdateAuditLog>(entity =>
        {
            entity.ToTable("update_audit_logs");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasColumnName("id").ValueGeneratedNever();
            entity.Property(e => e.ActorId).HasColumnName("actor_id").IsRequired();
            entity.Property(e => e.Action).HasColumnName("action").HasMaxLength(64).IsRequired();
            entity.Property(e => e.TargetType).HasColumnName("target_type").HasMaxLength(32).IsRequired();
            entity.Property(e => e.TargetId).HasColumnName("target_id").HasMaxLength(64).IsRequired();
            entity.Property(e => e.DetailJson).HasColumnName("detail_json").IsRequired();
            entity.Property(e => e.CreatedAtUtc).HasColumnName("created_at_utc").IsRequired();
            entity.Property(e => e.UpdatedAtUtc).HasColumnName("updated_at_utc").IsRequired();
            entity.HasIndex(e => e.CreatedAtUtc).HasDatabaseName("ix_update_audit_logs_created");
        });
    }
}
