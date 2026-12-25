using Chess.API.Hubs;
using Chess.API.Middleware;
using Chess.Application;
using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

// Configuration validation
builder.Services
    .AddOptions<CorsOptions>()
    .Bind(builder.Configuration.GetSection(CorsOptions.SectionName))
    .ValidateDataAnnotations()
    .ValidateOnStart();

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

// Clean Architecture DI
builder.Services.AddApplication();
builder.Services.AddInfrastructure(builder.Configuration);

// SignalR placeholder for future multiplayer features
builder.Services.AddSignalR();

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
    phase = 0,
    environment = env.EnvironmentName,
    timestamp = DateTimeOffset.UtcNow
}))
.WithName("GetApiInfo");

// Future SignalR endpoint placeholder
app.MapHub<GameHub>("/hubs/game");

app.Run();

public partial class Program;
