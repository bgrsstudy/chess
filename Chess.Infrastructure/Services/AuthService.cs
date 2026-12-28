using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Chess.Domain.Entities;
using Chess.Domain.Enums;
using Chess.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace Chess.Infrastructure.Services;

public sealed class AuthService : IAuthService
{
    private readonly ChessDbContext _dbContext;
    private readonly JwtOptions _jwtOptions;
    private readonly OwnerSetupOptions _ownerOptions;

    public AuthService(
        ChessDbContext dbContext,
        IOptions<JwtOptions> jwtOptions,
        IOptions<OwnerSetupOptions> ownerOptions)
    {
        _dbContext = dbContext;
        _jwtOptions = jwtOptions.Value;
        _ownerOptions = ownerOptions.Value;
    }

    public async Task<AuthResult> RegisterAsync(
        string email,
        string password,
        string displayName,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(password))
            return new AuthResult(false, "Email and password are required.", null, null);

        if (email.Length > 256 || !System.Net.Mail.MailAddress.TryCreate(email.Trim(), out var address)
            || address.Address != email.Trim() || displayName?.Trim().Length > 100)
            return new AuthResult(false, "Enter a valid email and display name.", null, null);
        if (password.Length is < 15 or > 256)
            return new AuthResult(false, "Use a password of 15 to 256 characters.", null, null);

        var normalizedEmail = email.Trim().ToUpperInvariant();
        var exists = await _dbContext.Users.AnyAsync(u => u.NormalizedEmail == normalizedEmail, ct);
        if (exists || normalizedEmail == _ownerOptions.Email?.Trim().ToUpperInvariant())
            return new AuthResult(false, "An account with this email already exists.", null, null);

        var user = new User
        {
            Email = email.Trim(),
            NormalizedEmail = normalizedEmail,
            DisplayName = string.IsNullOrWhiteSpace(displayName) ? email.Trim() : displayName.Trim(),
            PasswordHash = HashPassword(password),
            Role = UserRole.Player,
            IsEmailVerified = false,
            IsActive = true
        };

        _dbContext.Users.Add(user);
        await _dbContext.SaveChangesAsync(ct);

        var token = GenerateJwtToken(user);
        return new AuthResult(true, null, token, ToDto(user));
    }

    public async Task<AuthResult> LoginAsync(string email, string password, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(password))
            return new AuthResult(false, "Email and password are required.", null, null);

        var normalizedEmail = email.Trim().ToUpperInvariant();
        if (email.Length > 256 || password.Length > 1024)
            return new AuthResult(false, "Invalid email or password.", null, null);
        var user = await _dbContext.Users.FirstOrDefaultAsync(
            u => u.NormalizedEmail == normalizedEmail && u.IsActive, ct);

        if (user is null || !VerifyPassword(password, user.PasswordHash))
            return new AuthResult(false, "Invalid email or password.", null, null);

        if (!user.PasswordHash.StartsWith("v2.", StringComparison.Ordinal))
        {
            user.PasswordHash = HashPassword(password);
            await _dbContext.SaveChangesAsync(ct);
        }

        var token = GenerateJwtToken(user);
        return new AuthResult(true, null, token, ToDto(user));
    }

    public async Task<AuthenticatedUser?> GetUserByIdAsync(Guid userId, CancellationToken ct = default)
    {
        var user = await _dbContext.Users
            .AsNoTracking()
            .FirstOrDefaultAsync(u => u.Id == userId && u.IsActive, ct);

        return user is null ? null : ToDto(user);
    }

    public async Task<(bool Succeeded, string? Error)> ChangeRoleAsync(
        Guid actorUserId,
        Guid targetUserId,
        UserRole newRole,
        CancellationToken ct = default)
    {
        var actor = await _dbContext.Users
            .AsNoTracking()
            .FirstOrDefaultAsync(u => u.Id == actorUserId && u.IsActive, ct);

        if (actor is null || !actor.IsEmailVerified || actor.Role != UserRole.Owner)
            return (false, "Only OWNER can change user roles.");

        var target = await _dbContext.Users.FirstOrDefaultAsync(u => u.Id == targetUserId, ct);
        if (target is null)
            return (false, "Target user not found.");

        if (!Enum.IsDefined(newRole) || newRole == UserRole.Owner || target.Role == UserRole.Owner)
            return (false, "Owner access requires offline administration.");
        target.Role = newRole;
        target.UpdatedAtUtc = DateTimeOffset.UtcNow;
        await _dbContext.SaveChangesAsync(ct);
        return (true, null);
    }

    private string GenerateJwtToken(User user)
    {
        var signingKey = _jwtOptions.SigningKey;

        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(signingKey));
        var credentials = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.Email, user.Email),
            new Claim(ClaimTypes.Role, user.Role.ToString())
        };

        var token = new JwtSecurityToken(
            issuer: _jwtOptions.Issuer,
            audience: _jwtOptions.Audience,
            claims: claims,
            expires: DateTime.UtcNow.AddMinutes(_jwtOptions.ExpirationMinutes),
            signingCredentials: credentials);

        return new JwtSecurityTokenHandler().WriteToken(token);
    }

    private static string HashPassword(string password)
    {
        var salt = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, 600_000, HashAlgorithmName.SHA256, 32);
        return $"v2.{Convert.ToBase64String(salt)}.{Convert.ToBase64String(hash)}";
    }

    private static bool VerifyPassword(string password, string storedHash)
    {
        var current = storedHash.StartsWith("v2.", StringComparison.Ordinal);
        var parts = (current ? storedHash[3..] : storedHash).Split('.', 2);
        if (parts.Length != 2) return false;
        var salt = Convert.FromBase64String(parts[0]);
        var expected = Convert.FromBase64String(parts[1]);
        var actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, current ? 600_000 : 100_000, HashAlgorithmName.SHA256, 32);
        return CryptographicOperations.FixedTimeEquals(actual, expected);
    }

    private AuthenticatedUser ToDto(User user)
        => new(user.Id, user.Email, user.DisplayName, user.Role, user.IsEmailVerified,
            AiPermissionService.IsAssistantOwner(user, _ownerOptions));
}
