namespace Chess.Application.Common.Interfaces;

public interface IChessDbContext
{
    Task<int> SaveChangesAsync(CancellationToken cancellationToken = default);
}
