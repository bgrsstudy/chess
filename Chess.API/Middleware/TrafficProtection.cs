using System.Globalization;
using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Http.Features;

namespace Chess.API.Middleware;

public static class TrafficProtection
{
    private static string Address(HttpContext context) =>
        context.Connection.RemoteIpAddress?.MapToIPv6().ToString() ?? "unknown";

    private static RateLimitPartition<string> Window(string key, int permits) =>
        RateLimitPartition.GetFixedWindowLimiter(key, _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = permits,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        });

    private static RateLimitPartition<string> Concurrent(string key, int permits) =>
        RateLimitPartition.GetConcurrencyLimiter(key, _ => new ConcurrencyLimiterOptions
        {
            PermitLimit = permits, QueueLimit = 0
        });

    public static void AddTrafficProtection(this WebApplicationBuilder builder)
    {
        builder.WebHost.ConfigureKestrel(server =>
        {
            server.Limits.MaxRequestBodySize = 1024 * 1024;
            server.Limits.RequestHeadersTimeout = TimeSpan.FromSeconds(15);
            server.AddServerHeader = false;
        });
        builder.Services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            options.OnRejected = async (rejection, ct) =>
            {
                var response = rejection.HttpContext.Response;
                if (rejection.Lease.TryGetMetadata(MetadataName.RetryAfter, out var delay))
                    response.Headers.RetryAfter = Math.Ceiling(delay.TotalSeconds).ToString(CultureInfo.InvariantCulture);
                await response.WriteAsJsonAsync(new { error = "Too many requests. Please try again later." }, ct);
            };
            options.GlobalLimiter = PartitionedRateLimiter.CreateChained(
                PartitionedRateLimiter.Create<HttpContext, string>(ctx => Window(Address(ctx), 600)),
                PartitionedRateLimiter.Create<HttpContext, string>(ctx =>
                {
                    var path = ctx.Request.Path;
                    var ip = Address(ctx);
                    if (path.StartsWithSegments("/api/auth/login")) return Window("login:" + ip, 12);
                    if (path.StartsWithSegments("/api/auth/register")) return Window("register:" + ip, 5);
                    var player = ctx.User.FindFirstValue(ClaimTypes.NameIdentifier) ?? ip;
                    if (path.StartsWithSegments("/api/games")) return Window("analysis:" + player, 30);
                    if (path.StartsWithSegments("/api/player/games/practice")) return Window("practice:" + player, 10);
                    if (path.StartsWithSegments("/api/club") && HttpMethods.IsPost(ctx.Request.Method))
                        return Window("club:" + player, 20);
                    if (path.StartsWithSegments("/api/rewards")) return Window("reward:" + player, 6);
                    if (path.StartsWithSegments("/api/updates/report")) return Window("update-report:" + player, 30);
                    if (path.StartsWithSegments("/api/updates")) return Window("updates:" + player, 60);
                    if (path.StartsWithSegments("/hubs/game")) return Window("hub:" + player, 120);
                    return Window("api:" + player, 180);
                }),
                PartitionedRateLimiter.Create<HttpContext, string>(ctx =>
                {
                    var path = ctx.Request.Path;
                    if (path.StartsWithSegments("/hubs/game")) return Concurrent("hub", 2000);
                    if (path.StartsWithSegments("/api/auth")) return Concurrent("auth", 8);
                    if (path.StartsWithSegments("/api/games")) return Concurrent("analysis", 4);
                    return Concurrent("http", 100);
                }));
        });
    }

    public static async Task ProtectRequests(HttpContext context, RequestDelegate next)
    {
        var response = context.Response;
        response.Headers.XContentTypeOptions = "nosniff";
        response.Headers["Referrer-Policy"] = "no-referrer";
        response.Headers.CacheControl = "no-store";
        var path = context.Request.Path;
        var limit = path.StartsWithSegments("/api/profile/avatar") ? 1024 * 1024 :
            path.StartsWithSegments("/api/auth") ? 8192 : 65536;
        if (context.Request.ContentLength > limit)
        {
            response.StatusCode = StatusCodes.Status413PayloadTooLarge;
            return;
        }
        var feature = context.Features.Get<IHttpMaxRequestBodySizeFeature>();
        if (feature is { IsReadOnly: false }) feature.MaxRequestBodySize = limit;
        await next(context);
    }
}
