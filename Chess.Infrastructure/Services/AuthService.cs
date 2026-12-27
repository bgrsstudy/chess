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

        var normalizedEmail = email.Trim().ToUpperInvariant();
        var exists = await _dbContext.Users.AnyAsync(u => u.NormalizedEmail == normalizedEmail, ct);
        if (exists)
            return new AuthResult(false, "An account with this email already exists.", null, null);

        var isOwner = !string.IsNullOrWhiteSpace(_ownerOptions.Email) &&
                      string.Equals(normalizedEmail, _ownerOptions.Email.Trim().ToUpperInvariant(), StringComparison.Ordinal);

        var user = new User
        {
            Email = email.Trim(),
            NormalizedEmail = normalizedEmail,
            DisplayName = string.IsNullOrWhiteSpace(displayName) ? email.Trim() : displayName.Trim(),
            PasswordHash = HashPassword(password),
            Role = isOwner ? UserRole.Owner : UserRole.Player,
            IsEmailVerified = isOwner,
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
        var user = await _dbContext.Users.FirstOrDefaultAsync(
            u => u.NormalizedEmail == normalizedEmail && u.IsActive, ct);

        if (user is null || !VerifyPassword(password, user.PasswordHash))
            return new AuthResult(false, "Invalid email or password.", null, null);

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

        if (actor is null || actor.Role != UserRole.Owner)
            return (false, "Only OWNER can change user roles.");

        var target = await _dbContext.Users.FirstOrDefaultAsync(u => u.Id == targetUserId, ct);
        if (target is null)
            return (false, "Target user not found.");

        target.Role = newRole;
        target.UpdatedAtUtc = DateTimeOffset.UtcNow;
        await _dbContext.SaveChangesAsync(ct);
        return (true, null);
    }

    private string GenerateJwtToken(User user)
    {
        var signingKey = string.IsNullOrWhiteSpace(_jwtOptions.SigningKey)
            ? "development-only-placeholder-key-change-in-production-32bytes"
            : _jwtOptions.SigningKey;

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
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, 100_000, HashAlgorithmName.SHA256, 32);
        return $"{Convert.ToBase64String(salt)}.{Convert.ToBase64String(hash)}";
    }

    private static bool VerifyPassword(string password, string storedHash)
    {
        var parts = storedHash.Split('.', 2);
        if (parts.Length != 2) return false;
        var salt = Convert.FromBase64String(parts[0]);
        var expected = Convert.FromBase64String(parts[1]);
        var actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, 100_000, HashAlgorithmName.SHA256, 32);
        return CryptographicOperations.FixedTimeEquals(actual, expected);
    }

    private AuthenticatedUser ToDto(User user)
        => new(user.Id, user.Email, user.DisplayName, user.Role, user.IsEmailVerified,
            AiPermissionService.IsAssistantOwner(user, _ownerOptions));
}
