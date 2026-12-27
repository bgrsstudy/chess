using Microsoft.AspNetCore.SignalR;
using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using System.Text;
using Chess.API.Hubs;
using Chess.API.Middleware;
using Chess.Application;
using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Domain.Enums;
using Chess.Infrastructure;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;

var builder = WebApplication.CreateBuilder(args);

// Configuration validation
builder.Services
    .AddOptions<CorsOptions>()
    .Bind(builder.Configuration.GetSection(CorsOptions.SectionName))
    .ValidateDataAnnotations()
    .ValidateOnStart();

builder.Services.Configure<JwtOptions>(builder.Configuration.GetSection(JwtOptions.SectionName));
builder.Services.Configure<OwnerSetupOptions>(builder.Configuration.GetSection(OwnerSetupOptions.SectionName));

var corsOptions = builder.Configuration
    .GetSection(CorsOptions.SectionName)
    .Get<CorsOptions>() ?? new CorsOptions();

builder.Services.AddCors(options =>
{
    options.AddPolicy("FrontendPolicy", policy =>
    {
        if (corsOptions.AllowedOrigins.Length > 0)
        {
            policy.WithOrigins(corsOptions.AllowedOrigins)
                .AllowAnyHeader()
                .AllowAnyMethod()
                .AllowCredentials();
        }
    });
});

// JWT Authentication
var jwtOptions = builder.Configuration.GetSection(JwtOptions.SectionName).Get<JwtOptions>() ?? new JwtOptions();
if (builder.Environment.IsProduction() && Encoding.UTF8.GetByteCount(jwtOptions.SigningKey ?? "") < 32)
    throw new InvalidOperationException("Configure Jwt__SigningKey with at least 32 bytes before starting production.");

var signingKey = string.IsNullOrWhiteSpace(jwtOptions.SigningKey)
    ? "development-only-placeholder-key-change-in-production-32bytes"
    : jwtOptions.SigningKey;

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.Events = new JwtBearerEvents
        {
            OnMessageReceived = context =>
            {
                if (context.Request.Path.StartsWithSegments("/hubs/game") &&
                    context.Request.Query.TryGetValue("access_token", out var token))
                    context.Token = token;
                return Task.CompletedTask;
            }
        };
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = jwtOptions.Issuer,
            ValidAudience = jwtOptions.Audience,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(signingKey))
        };
    });

builder.Services.AddAuthorization();

// Clean Architecture DI
builder.Services.AddApplication();
builder.Services.AddInfrastructure(builder.Configuration);

// SignalR
builder.Services.AddSignalR(options => options.AddFilter(new GameRateFilter()));
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<Arena>();
builder.Services.AddHostedService<ArenaWorker>();

// OpenAPI / Swagger
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var app = builder.Build();

app.UseMiddleware<GlobalExceptionMiddleware>();

// Structured request logging
app.Use(async (context, next) =>
{
    var logger = context.RequestServices.GetRequiredService<ILogger<Program>>();
    var start = DateTimeOffset.UtcNow;
    await next();
    var elapsedMs = (DateTimeOffset.UtcNow - start).TotalMilliseconds;
    logger.LogInformation(
        "HTTP {Method} {Path} responded {StatusCode} in {ElapsedMs:0.0} ms",
        context.Request.Method,
        context.Request.Path,
        context.Response.StatusCode,
        elapsedMs);
});

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseCors("FrontendPolicy");
app.UseAuthentication();
app.UseAuthorization();

static Guid? GetUserId(ClaimsPrincipal user)
{
    var raw = user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub");
    return Guid.TryParse(raw, out var id) ? id : null;
}

// Health endpoint distinguishing application health from database health
app.MapGet("/health", async (IDatabaseHealthService dbHealth, CancellationToken ct) =>
{
    var dbResult = await dbHealth.CheckHealthAsync(ct);
    var payload = new
    {
        status = dbResult.IsHealthy ? "healthy" : "degraded",
        application = new { status = "healthy" },
        database = new
        {
            status = dbResult.IsHealthy ? "healthy" : "unhealthy",
            provider = dbResult.Provider,
            message = dbResult.Message
        },
        timestamp = DateTimeOffset.UtcNow
    };

    return dbResult.IsHealthy
        ? Results.Ok(payload)
        : Results.Json(payload, statusCode: StatusCodes.Status503ServiceUnavailable);
})
.WithName("GetHealth");

// API info endpoint
app.MapGet("/api/info", (IHostEnvironment env) => Results.Ok(new
{
    name = "Chess.API",
    version = "0.1.0",
    phase = 1,
    environment = env.EnvironmentName,
    timestamp = DateTimeOffset.UtcNow
}))
.WithName("GetApiInfo");

// Phase 1 Authentication endpoints
app.MapPost("/api/auth/register", async (RegisterRequest request, IAuthService auth, CancellationToken ct) =>
{
    var result = await auth.RegisterAsync(request.Email, request.Password, request.DisplayName, ct);
    return result.Succeeded
        ? Results.Ok(new { token = result.AccessToken, user = result.User })
        : Results.BadRequest(new { error = result.Error });
});

app.MapPost("/api/auth/login", async (LoginRequest request, IAuthService auth, CancellationToken ct) =>
{
    var result = await auth.LoginAsync(request.Email, request.Password, ct);
    return result.Succeeded
        ? Results.Ok(new { token = result.AccessToken, user = result.User })
        : Results.Unauthorized();
});

app.MapGet("/api/auth/me", async (ClaimsPrincipal user, IAuthService auth, CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();
    var profile = await auth.GetUserByIdAsync(userId.Value, ct);
    return profile is null ? Results.Unauthorized() : Results.Ok(profile);
}).RequireAuthorization();

app.MapGet("/api/profile", async (ClaimsPrincipal user, Chess.Infrastructure.Persistence.ChessDbContext db, CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();
    var entity = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .FirstOrDefaultAsync(db.Users, u => u.Id == userId.Value && u.IsActive, ct);
    if (entity is null) return Results.NotFound();

    var winRate = entity.GamesPlayed > 0 ? Math.Round(entity.GamesWon * 100.0 / entity.GamesPlayed, 1) : 0.0;
    var rank = entity.GamesWon >= 50 ? "Grandmaster"
        : entity.GamesWon >= 20 ? "Master"
        : entity.GamesWon >= 10 ? "Intermediate"
        : entity.GamesWon >= 3 ? "Amateur"
        : "Beginner";

    return Results.Ok(new
    {
        entity.Id,
        entity.Email,
        entity.DisplayName,
        role = entity.Role.ToString(),
        entity.GamesPlayed,
        entity.GamesWon,
        winRate,
        entity.CurrentWinStreak,
        entity.BestWinStreak,
        entity.ComputerGamesPlayed,
        entity.ComputerGamesWon,
        entity.Coins,
        entity.Gems,
        entity.Stars,
        entity.AvatarKey,
        hasCustomAvatar = entity.AvatarImageCompressed != null && entity.AvatarImageCompressed.Length > 0,
        rank,
        dailyClaimed = entity.LastRewardDay == DateOnly.FromDateTime(DateTime.UtcNow),
        worldRank = 1 + await db.Users.CountAsync(u => u.IsActive &&
            (u.GamesWon > entity.GamesWon ||
             (u.GamesWon == entity.GamesWon && u.BestWinStreak > entity.BestWinStreak) ||
             (u.GamesWon == entity.GamesWon && u.BestWinStreak == entity.BestWinStreak &&
              u.CurrentWinStreak > entity.CurrentWinStreak)), ct),
        countryRank = "-"
    });
}).RequireAuthorization();

app.MapPut("/api/profile/name", async (
    UpdateNameRequest request,
    ClaimsPrincipal user,
    Chess.Infrastructure.Persistence.ChessDbContext db,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();
    var cleanName = request.DisplayName?.Trim() ?? string.Empty;
    if (cleanName.Length is < 2 or > 40)
        return Results.BadRequest(new { error = "Display name must be between 2 and 40 characters." });

    var entity = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .FirstOrDefaultAsync(db.Users, u => u.Id == userId.Value && u.IsActive, ct);
    if (entity is null) return Results.NotFound();

    var lowerName = cleanName.ToLowerInvariant();
    var taken = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .AnyAsync(db.Users, u => u.Id != userId.Value && u.DisplayName.ToLower() == lowerName, ct);
    if (taken)
        return Results.Conflict(new { error = "That display name is already taken. Please choose another." });

    entity.DisplayName = cleanName;
    entity.UpdatedAtUtc = DateTimeOffset.UtcNow;
    await db.SaveChangesAsync(ct);

    return Results.Ok(new { entity.DisplayName });
}).RequireAuthorization();

var allowedAvatars = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
{
    "wk", "wq", "wn", "wb", "wr", "bk", "bq", "bn", "bb", "br",
    "gm_king", "gm_queen", "gm_knight", "gm_bishop", "gm_rook", "gm_pawn",
    "magnus_style", "hikaru_style", "vishy_style", "polgar_style"
};

static bool IsPng(byte[] bytes) =>
    bytes.Length >= 45 && bytes.AsSpan().StartsWith(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 }) &&
    bytes.AsSpan(12, 4).SequenceEqual("IHDR"u8) &&
    System.Buffers.Binary.BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(16)) is > 0 and <= 4096 &&
    System.Buffers.Binary.BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(20)) is > 0 and <= 4096 &&
    bytes.AsSpan(bytes.Length - 8, 4).SequenceEqual("IEND"u8);

static bool IsJpeg(byte[] bytes) =>
    bytes.Length >= 16 && bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255 &&
    bytes[^2] == 255 && bytes[^1] == 217;

app.MapPut("/api/profile/avatar", async (
    UpdateAvatarRequest request,
    ClaimsPrincipal user,
    Chess.Infrastructure.Persistence.ChessDbContext db,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();
    var entity = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .FirstOrDefaultAsync(db.Users, u => u.Id == userId.Value && u.IsActive, ct);
    if (entity is null) return Results.NotFound();

    if (!string.IsNullOrWhiteSpace(request.AvatarKey))
    {
        var key = request.AvatarKey.Trim().ToLowerInvariant();
        if (!allowedAvatars.Contains(key))
            return Results.BadRequest(new { error = "Unknown chess player avatar key." });
        entity.AvatarKey = key;
        entity.AvatarImageCompressed = null;
    }
    else if (!string.IsNullOrWhiteSpace(request.ImageBase64))
    {
        byte[] rawBytes;
        try
        {
            var base64 = request.ImageBase64.Contains(',')
                ? request.ImageBase64[(request.ImageBase64.IndexOf(',') + 1)..]
                : request.ImageBase64;
            rawBytes = Convert.FromBase64String(base64);
        }
        catch
        {
            return Results.BadRequest(new { error = "Invalid base64 image data." });
        }

        if (rawBytes.Length == 0 || rawBytes.Length > 512 * 1024)
            return Results.BadRequest(new { error = "Image must be between 1 byte and 512 KB." });

        if (!IsPng(rawBytes) && !IsJpeg(rawBytes))
            return Results.BadRequest(new { error = "Use a PNG or JPEG avatar." });

        using var ms = new MemoryStream();
        using (var gzip = new System.IO.Compression.GZipStream(ms, System.IO.Compression.CompressionLevel.Optimal, leaveOpen: true))
        {
            gzip.Write(rawBytes, 0, rawBytes.Length);
        }
        entity.AvatarImageCompressed = ms.ToArray();
        entity.AvatarKey = null;
    }
    else
    {
        return Results.BadRequest(new { error = "Provide either avatarKey or imageBase64." });
    }

    entity.UpdatedAtUtc = DateTimeOffset.UtcNow;
    await db.SaveChangesAsync(ct);

    return Results.Ok(new
    {
        entity.AvatarKey,
        hasCustomAvatar = entity.AvatarImageCompressed != null && entity.AvatarImageCompressed.Length > 0,
        compressedBytes = entity.AvatarImageCompressed?.Length ?? 0
    });
}).RequireAuthorization();

app.MapGet("/api/profile/avatar", async (
    ClaimsPrincipal user,
    Chess.Infrastructure.Persistence.ChessDbContext db,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();
    var entity = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .FirstOrDefaultAsync(db.Users, u => u.Id == userId.Value && u.IsActive, ct);
    if (entity?.AvatarImageCompressed is null || entity.AvatarImageCompressed.Length == 0)
        return Results.NotFound();

    using var input = new MemoryStream(entity.AvatarImageCompressed);
    using var gzip = new System.IO.Compression.GZipStream(input, System.IO.Compression.CompressionMode.Decompress);
    using var output = new MemoryStream();
    await gzip.CopyToAsync(output, ct);

    var bytes = output.ToArray();
    return Results.File(bytes, IsPng(bytes) ? "image/png" : IsJpeg(bytes) ? "image/jpeg" : "application/octet-stream");
}).RequireAuthorization();

app.MapPost("/api/rewards/claim", async (
    ClaimsPrincipal user,
    Chess.Infrastructure.Persistence.ChessDbContext db,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    if (userId is null) return Results.Unauthorized();

    var entity = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions
        .FirstOrDefaultAsync(db.Users, u => u.Id == userId.Value && u.IsActive, ct);
    if (entity is null) return Results.NotFound();

    var today = DateOnly.FromDateTime(DateTime.UtcNow);
    if (entity.LastRewardDay is null || entity.LastRewardDay < today)
    {
        entity.LastRewardDay = today;
        entity.Coins = checked(entity.Coins + 200);
        db.Set<Chess.Domain.Entities.Journal>().Add(new() { Key = $"daily:{entity.Id}:{today:yyyyMMdd}", Player = entity.Id, Delta = 200 });
    }
    entity.UpdatedAtUtc = DateTimeOffset.UtcNow;
    try { await db.SaveChangesAsync(ct); }
    catch (Microsoft.EntityFrameworkCore.DbUpdateConcurrencyException) { return Results.Conflict(); }

    return Results.Ok(new { entity.Coins, entity.Gems, entity.Stars });
}).RequireAuthorization();

app.MapGet("/api/leaderboard", async (Chess.Infrastructure.Persistence.ChessDbContext db, CancellationToken ct) =>
{
    var players = await Microsoft.EntityFrameworkCore.EntityFrameworkQueryableExtensions.ToListAsync(
        db.Users
            .Where(u => u.IsActive)
            .OrderByDescending(u => u.GamesWon)
            .ThenByDescending(u => u.BestWinStreak)
            .ThenByDescending(u => u.CurrentWinStreak)
            .Take(50)
            .Select(u => new
            {
                u.Id,
                u.DisplayName,
                u.Stars,
                u.GamesPlayed,
                u.GamesWon,
                u.CurrentWinStreak,
                u.BestWinStreak,
                u.Coins,
                u.Gems,
                rankTier = u.GamesWon >= 50 ? "Grandmaster"
                    : u.GamesWon >= 20 ? "Master"
                    : u.GamesWon >= 10 ? "Intermediate"
                    : u.GamesWon >= 3 ? "Amateur"
                    : "Beginner"
            }),
        ct);

    return Results.Ok(players);
});

app.MapPost("/api/users/{id:guid}/role", async (
    Guid id,
    ChangeRoleRequest request,
    ClaimsPrincipal user,
    IAuthService auth,
    CancellationToken ct) =>
{
    var actorId = GetUserId(user);
    if (actorId is null) return Results.Unauthorized();
    var (succeeded, error) = await auth.ChangeRoleAsync(actorId.Value, id, request.Role, ct);
    return succeeded ? Results.Ok(new { updated = true }) : Results.Json(new { error }, statusCode: StatusCodes.Status403Forbidden);
}).RequireAuthorization();

// Permission-enforced AI analysis endpoints
app.MapPost("/api/games/{roomId}/ai/analyze", async (
    string roomId,
    AnalyzeRequest request,
    ClaimsPrincipal user,
    IAiPermissionService permissions,
    IAiAnalysisService ai,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    var decision = await permissions.CanAnalyzeInGameAsync(userId, request.Mode, ct);
    if (!decision.Allowed)
        return Results.Json(new { error = decision.Reason }, statusCode: StatusCodes.Status403Forbidden);

    var analysis = await ai.AnalyzePositionAsync(request.Fen, ct);
    return Results.Ok(analysis);
}).RequireAuthorization();

app.MapPost("/api/games/{roomId}/ai/explain", async (
    string roomId,
    ExplainRequest request,
    ClaimsPrincipal user,
    IAiPermissionService permissions,
    IAiAnalysisService ai,
    CancellationToken ct) =>
{
    var userId = GetUserId(user);
    var decision = await permissions.CanExplainWithNemotronAsync(userId, request.Mode, ct);
    if (!decision.Allowed)
        return Results.Json(new { error = decision.Reason }, statusCode: StatusCodes.Status403Forbidden);

    var explanation = await ai.ExplainPositionAsync(request.Fen, request.Question, ct);
    return Results.Ok(explanation);
}).RequireAuthorization();

// SignalR hub
app.MapArena();
app.MapPlayerGames();
app.MapHub<GameHub>("/hubs/game", options => options.CloseOnAuthenticationExpiration = true);

app.Run();

public sealed record RegisterRequest(string Email, string Password, string DisplayName);
public sealed record LoginRequest(string Email, string Password);
public sealed record UpdateNameRequest(string DisplayName);
public sealed record UpdateAvatarRequest(string? AvatarKey, string? ImageBase64);
public sealed record ChangeRoleRequest(UserRole Role);
public sealed record AnalyzeRequest(GameMode Mode, string Fen);
public sealed record ExplainRequest(GameMode Mode, string Fen, string? Question);

public partial class Program;
