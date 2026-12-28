using System.Diagnostics;
using Chess.Infrastructure.Persistence;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace Chess.Tests;

public class OnlinePlayTests
{
    // Opt in when both client toolchains and their dependencies are installed.
    private sealed class ClientFactAttribute : FactAttribute
    {
        public ClientFactAttribute()
        {
            if (Environment.GetEnvironmentVariable("CHESS_CLIENT_TEST") != "1")
                Skip = "Set CHESS_CLIENT_TEST=1 with Node and Flutter installed.";
        }
    }

    [ClientFact]
    public async Task WebAndDartExchangeMoves()
    {
        var dbName = Guid.NewGuid().ToString();
        await using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.ConfigureKestrel(options => options.Listen(System.Net.IPAddress.Loopback, 0)).ConfigureServices(services =>
            {
                if (Environment.GetEnvironmentVariable("CHESS_ISOLATED_PG") == "1" &&
                    Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection")?.StartsWith("Host=127.0.0.1;") == true) return;
                services.RemoveAll<IDbContextOptionsConfiguration<ChessDbContext>>();
                services.AddDbContext<ChessDbContext>(options => options.UseInMemoryDatabase(dbName));
            }));
        factory.UseKestrel(0);
        using var client = factory.CreateClient();
        using (var scope = factory.Services.CreateScope())
            await scope.ServiceProvider.GetRequiredService<ChessDbContext>().Database.EnsureCreatedAsync();
        var root = Path.GetFullPath("../../../../", AppContext.BaseDirectory);
        using var process = Process.Start(new ProcessStartInfo("node")
        {
            WorkingDirectory = Path.Combine(root, "frontend", "chess-web"),
            ArgumentList = { "test-online.mjs", client.BaseAddress!.GetLeftPart(UriPartial.Authority) },
            RedirectStandardError = true,
            RedirectStandardOutput = true,
            UseShellExecute = false
        })!;
        var error = process.StandardError.ReadToEndAsync();
        var output = process.StandardOutput.ReadToEndAsync();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(80));
        try { await process.WaitForExitAsync(timeout.Token); }
        finally { if (!process.HasExited) process.Kill(true); }
        Assert.True(process.ExitCode == 0, await error + await output);
        foreach (var line in (await output).Split('\n').Where(s => s.StartsWith("First accepted move")))
            Console.WriteLine(line);
    }
}
