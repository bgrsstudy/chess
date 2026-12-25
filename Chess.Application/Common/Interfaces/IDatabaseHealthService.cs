namespace Chess.Application.Common.Interfaces;

public sealed record DatabaseHealthResult(
    bool IsHealthy,
    string Provider,
    string Message);

public interface IDatabaseHealthService
{
    Task<DatabaseHealthResult> CheckHealthAsync(CancellationToken cancellationToken = default);
}
