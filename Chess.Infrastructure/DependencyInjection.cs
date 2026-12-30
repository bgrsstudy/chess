using Chess.Application.Common.Interfaces;
using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Chess.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        var connectionString = configuration.GetConnectionString("DefaultConnection");

        services.AddDbContext<ChessDbContext>(options =>
        {
            if (!string.IsNullOrWhiteSpace(connectionString))
            {
                options.UseNpgsql(connectionString, npgsql =>
                {
                    npgsql.MigrationsAssembly(typeof(ChessDbContext).Assembly.FullName);
                });
            }
            else
            {
                options.UseNpgsql(npgsql =>
                {
                    npgsql.MigrationsAssembly(typeof(ChessDbContext).Assembly.FullName);
                });
            }
        });

        services.AddScoped<IChessDbContext>(provider => provider.GetRequiredService<ChessDbContext>());
        services.AddScoped<IDatabaseHealthService, DatabaseHealthService>();
        services.AddScoped<IAiPermissionService, AiPermissionService>();
        services.AddScoped<IAiAnalysisService, AiAnalysisService>();
        services.AddScoped<IAuthService, AuthService>();
        services.AddScoped<IGameRoomService, GameRoomService>();
        services.AddScoped<IAutoUpdateService, AutoUpdateService>();

        return services;
    }
}
