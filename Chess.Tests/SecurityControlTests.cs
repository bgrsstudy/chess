using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using Chess.Application.Common.Options;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Chess.Infrastructure.Services;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Chess.Tests;

public sealed class SecurityControlTests
{
    private static ChessDbContext Database() => new(new DbContextOptionsBuilder<ChessDbContext>()
        .UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);

    private static AuthService Auth(ChessDbContext db) => new(db,
        Options.Create(new JwtOptions { SigningKey = Convert.ToBase64String(RandomNumberGenerator.GetBytes(48)) }),
        Options.Create(new OwnerSetupOptions { Email = "owner@example.test" }));

    [Fact]
    public async Task RegistrationOnlyCreatesUnverifiedPlayers()
    {
        await using var db = Database();
        var auth = Auth(db);
        const string pass = "blue sky and stars";
        Assert.False((await auth.RegisterAsync(" OWNER@example.test ", pass, "Owner")).Succeeded);
        Assert.False((await auth.RegisterAsync("new@example.test", "short", "Test")).Succeeded);
        Assert.Empty(db.Users);
        var result = await auth.RegisterAsync("new@example.test", pass, "Test");
        Assert.True(result.Succeeded);
        Assert.Equal(UserRole.Player, result.User!.Role);
        Assert.False(result.User.IsEmailVerified);
        Assert.True((await auth.LoginAsync("new@example.test", pass)).Succeeded);
        Assert.False((await auth.ChangeRoleAsync(result.User.Id, result.User.Id, UserRole.Owner)).Succeeded);
    }

    [Fact]
    public async Task LegacyPasswordUpgradesOnlyOnSuccessfulLogin()
    {
        await using var db = Database();
        var auth = Auth(db);
        var salt = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2("old password", salt, 100_000, HashAlgorithmName.SHA256, 32);
        var legacy = $"{Convert.ToBase64String(salt)}.{Convert.ToBase64String(hash)}";
        var user = new User { Email = "player@example.test", NormalizedEmail = "PLAYER@EXAMPLE.TEST",
            PasswordHash = legacy, IsActive = true };
        db.Users.Add(user);
        await db.SaveChangesAsync();
        Assert.False((await auth.LoginAsync(user.Email, "wrong")).Succeeded);
        Assert.Equal(legacy, user.PasswordHash);
        Assert.True((await auth.LoginAsync(user.Email, "old password")).Succeeded);
        Assert.StartsWith("v2.", user.PasswordHash);
    }

    [Fact]
    public async Task RegistrationHasSeparateTrafficAndBodyLimits()
    {
        await using var factory = new WebApplicationFactory<Program>();
        using var client = factory.CreateClient();
        using var large = new StringContent(new string('x', 9000));
        Assert.Equal(HttpStatusCode.RequestEntityTooLarge,
            (await client.PostAsync("/api/auth/register", large)).StatusCode);
        var invalid = new { email = "", password = "", displayName = "" };
        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.BadRequest,
                (await client.PostAsJsonAsync("/api/auth/register", invalid)).StatusCode);
        var blocked = await client.PostAsJsonAsync("/api/auth/register", invalid);
        Assert.Equal(HttpStatusCode.TooManyRequests, blocked.StatusCode);
        Assert.NotNull(blocked.Headers.RetryAfter);
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/info")).StatusCode);
    }
}
