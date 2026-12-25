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

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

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
    }
}
