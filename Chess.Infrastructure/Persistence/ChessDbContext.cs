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
    }
}
