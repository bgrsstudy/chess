using Chess.Application.Common.Interfaces;
using Chess.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;

namespace Chess.Infrastructure.Services;

public sealed class DatabaseHealthService : IDatabaseHealthService
{
    private const string ProviderName = "PostgreSQL";
    private readonly ChessDbContext _dbContext;
    private readonly IConfiguration _configuration;
    private readonly ILogger<DatabaseHealthService> _logger;

    public DatabaseHealthService(
        ChessDbContext dbContext,
        IConfiguration configuration,
        ILogger<DatabaseHealthService> logger)
    {
        _dbContext = dbContext;
        _configuration = configuration;
        _logger = logger;
    }

    public async Task<DatabaseHealthResult> CheckHealthAsync(CancellationToken cancellationToken = default)
    {
        var connectionString = _configuration.GetConnectionString("DefaultConnection");
        if (string.IsNullOrWhiteSpace(connectionString))
        {
            return new DatabaseHealthResult(
                IsHealthy: false,
                Provider: ProviderName,
                Message: "Database connection string is not configured.");
        }

        try
        {
            var canConnect = await _dbContext.Database.CanConnectAsync(cancellationToken);
            return canConnect
                ? new DatabaseHealthResult(true, ProviderName, "Connected.")
                : new DatabaseHealthResult(false, ProviderName, "Unable to connect to PostgreSQL.");
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "PostgreSQL connectivity check failed.");
            return new DatabaseHealthResult(false, ProviderName, "Database connection failed.");
        }
    }
}
