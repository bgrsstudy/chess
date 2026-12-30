using System.Security.Claims;
using Chess.API.Hubs;
using Chess.Application.Common.Interfaces;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace Chess.API.Hubs;

public static class AutoUpdateEndpoints
{
    public static void MapAutoUpdates(this WebApplication app)
    {
        var client = app.MapGroup("/api/updates");

        // Backward-compatible update check (anonymous allowed for pre-login startup checks,
        // authenticated users get deterministic per-user rollout bucketing).
        client.MapPost("/check", async (
            UpdateCheckRequest request,
            ClaimsPrincipal principal,
            IAutoUpdateService updates,
            CancellationToken ct) =>
        {
            var userId = TryGetUserId(principal);
            var response = await updates.CheckForUpdateAsync(request, userId, ct);
            return Results.Ok(response);
        });

        // Signed Server-Driven UI & dynamic feature configuration.
        client.MapGet("/config", async (
            string? channel,
            int? sinceVersion,
            string? nonce,
            IAutoUpdateService updates,
            CancellationToken ct) =>
        {
            var response = await updates.GetSignedConfigAsync(channel ?? "stable", sinceVersion, nonce, ct);
            return Results.Ok(response);
        });

        // Client update telemetry (success, failure, rollback, active version stats).
        client.MapPost("/report", async (
            UpdateTelemetryRequest request,
            ClaimsPrincipal principal,
            IAutoUpdateService updates,
            CancellationToken ct) =>
        {
            try
            {
                await updates.RecordTelemetryAsync(request, TryGetUserId(principal), ct);
                return Results.Ok(new { recorded = true });
            }
            catch (ArgumentException ex)
            {
                return Results.BadRequest(new { error = ex.Message });
            }
        });

        // Owner/Admin-only Update Management APIs.
        var admin = app.MapGroup("/api/admin/updates").RequireAuthorization();

        admin.MapGet("/dashboard", async (
            string? channel,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();
            return Results.Ok(await updates.GetAdminDashboardAsync(channel ?? "stable", ct));
        });

        admin.MapPost("/releases", async (
            PublishReleaseRequest request,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            IHubContext<GameHub> hub,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (release, notification, error) = await updates.PublishReleaseAsync(actorId.Value, request, ct);
            if (error is not null) return Results.BadRequest(new { error });

            if (notification is not null)
                await hub.Clients.All.SendAsync("UpdateAvailable", notification, ct);

            return Results.Ok(release);
        });

        admin.MapPut("/releases/{id:guid}/rollout", async (
            Guid id,
            UpdateRolloutRequest request,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (release, error) = await updates.UpdateRolloutAsync(actorId.Value, id, request, ct);
            return error is not null ? Results.BadRequest(new { error }) : Results.Ok(release);
        });

        admin.MapPost("/releases/{id:guid}/rollback", async (
            Guid id,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            IHubContext<GameHub> hub,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (release, notification, error) = await updates.RollbackReleaseAsync(actorId.Value, id, ct);
            if (error is not null) return Results.BadRequest(new { error });

            if (notification is not null)
                await hub.Clients.All.SendAsync("UpdateAvailable", notification, ct);

            return Results.Ok(release);
        });

        admin.MapPost("/config", async (
            PublishConfigRequest request,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            IHubContext<GameHub> hub,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (config, notification, error) = await updates.PublishConfigAsync(actorId.Value, request, ct);
            if (error is not null) return Results.BadRequest(new { error });

            if (notification is not null)
            {
                await hub.Clients.All.SendAsync("ConfigUpdated", notification, ct);
                await hub.Clients.All.SendAsync("UpdateAvailable", notification, ct);
            }

            return Results.Ok(config);
        });

        admin.MapPost("/config/rollback", async (
            RollbackConfigRequest request,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            IHubContext<GameHub> hub,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (config, notification, error) = await updates.RollbackConfigAsync(
                actorId.Value, request.TargetVersion, request.Channel, ct);
            if (error is not null) return Results.BadRequest(new { error });

            if (notification is not null)
            {
                await hub.Clients.All.SendAsync("ConfigUpdated", notification, ct);
                await hub.Clients.All.SendAsync("UpdateAvailable", notification, ct);
            }

            return Results.Ok(config);
        });

        admin.MapPost("/features/toggle", async (
            EmergencyFeatureRequest request,
            ClaimsPrincipal principal,
            ChessDbContext db,
            IAutoUpdateService updates,
            IHubContext<GameHub> hub,
            CancellationToken ct) =>
        {
            var actorId = await RequireVerifiedOwnerAsync(principal, db, ct);
            if (actorId is null) return Results.Forbid();

            var (config, notification, error) = await updates.EmergencyToggleFeatureAsync(actorId.Value, request, ct);
            if (error is not null) return Results.BadRequest(new { error });

            if (notification is not null)
                await hub.Clients.All.SendAsync("ConfigUpdated", notification, ct);

            return Results.Ok(config);
        });
    }

    private static Guid? TryGetUserId(ClaimsPrincipal principal)
    {
        var raw = principal.FindFirstValue(ClaimTypes.NameIdentifier) ?? principal.FindFirstValue("sub");
        return Guid.TryParse(raw, out var id) ? id : null;
    }

    private static async Task<Guid?> RequireVerifiedOwnerAsync(
        ClaimsPrincipal principal,
        ChessDbContext db,
        CancellationToken ct)
    {
        var id = TryGetUserId(principal);
        if (id is null) return null;
        var allowed = await db.Users.AsNoTracking()
            .AnyAsync(u => u.Id == id.Value && u.Role == UserRole.Owner && u.IsActive && u.IsEmailVerified, ct);
        return allowed ? id : null;
    }
}

public sealed record RollbackConfigRequest(string Channel, int TargetVersion);
