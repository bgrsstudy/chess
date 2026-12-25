using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Chess.API.Middleware;
using Chess.Application.Common.Interfaces;
using Chess.Application.Common.Options;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;

namespace Chess.Tests;

public sealed class ApiFoundationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public ApiFoundationTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory.WithWebHostBuilder(builder =>
        {
            builder.UseEnvironment("Development");
        });
    }

    [Fact]
    public async Task Api_StartsSuccessfully_AndResponds()
    {
        using var client = _factory.CreateClient();
        var response = await client.GetAsync("/api/info");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task HealthEndpoint_ReturnsApplicationHealthy_AndDatabaseUnhealthyWhenUnconfigured()
    {
        using var client = _factory.CreateClient();
        var response = await client.GetAsync("/health");

        // No live DB configured in test environment -> 503 Service Unavailable
        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);

        var json = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("degraded", json.GetProperty("status").GetString());
        Assert.Equal("healthy", json.GetProperty("application").GetProperty("status").GetString());
        Assert.Equal("unhealthy", json.GetProperty("database").GetProperty("status").GetString());
        Assert.Equal("PostgreSQL", json.GetProperty("database").GetProperty("provider").GetString());
    }

    [Fact]
    public async Task ApiInfoEndpoint_ReturnsExpectedMetadata()
    {
        using var client = _factory.CreateClient();
        var response = await client.GetAsync("/api/info");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);

        var json = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("Chess.API", json.GetProperty("name").GetString());
        Assert.Equal(1, json.GetProperty("phase").GetInt32());
        Assert.Equal("Development", json.GetProperty("environment").GetString());
    }

    [Fact]
    public void ConfigurationValidation_FailsWhenCorsAllowedOriginsEmpty()
    {
        var config = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>())
            .Build();

        var services = new ServiceCollection();
        services.AddOptions<CorsOptions>()
            .Bind(config.GetSection(CorsOptions.SectionName))
            .ValidateDataAnnotations()
            .ValidateOnStart();

        using var provider = services.BuildServiceProvider();
        Assert.Throws<OptionsValidationException>(() =>
            provider.GetRequiredService<IOptions<CorsOptions>>().Value);
    }

    [Fact]
    public async Task DatabaseHealthService_ReportsUnhealthy_WhenConnectionStringMissing()
    {
        using var scope = _factory.Services.CreateScope();
        var service = scope.ServiceProvider.GetRequiredService<IDatabaseHealthService>();

        var result = await service.CheckHealthAsync();
        Assert.False(result.IsHealthy);
        Assert.Equal("PostgreSQL", result.Provider);
        Assert.NotEmpty(result.Message);
    }

    [Fact]
    public async Task GlobalExceptionMiddleware_ReturnsSafe500Json()
    {
        var context = new DefaultHttpContext();
        context.Response.Body = new MemoryStream();

        var middleware = new GlobalExceptionMiddleware(
            next: _ => throw new InvalidOperationException("Sensitive internal details"),
            logger: NullLogger<GlobalExceptionMiddleware>.Instance);

        await middleware.InvokeAsync(context);

        Assert.Equal(StatusCodes.Status500InternalServerError, context.Response.StatusCode);
        Assert.Equal("application/json", context.Response.ContentType);

        context.Response.Body.Seek(0, SeekOrigin.Begin);
        using var reader = new StreamReader(context.Response.Body);
        var body = await reader.ReadToEndAsync();

        Assert.DoesNotContain("Sensitive internal details", body);
        var json = JsonSerializer.Deserialize<JsonElement>(body);
        Assert.Equal("An unexpected error occurred.", json.GetProperty("error").GetString());
        Assert.True(json.TryGetProperty("traceId", out _));
    }

    [Fact]
    public async Task Cors_AcceptsConfiguredDevelopmentOrigin()
    {
        using var client = _factory.CreateClient();
        var request = new HttpRequestMessage(HttpMethod.Options, "/api/info");
        request.Headers.Add("Origin", "http://localhost:5173");
        request.Headers.Add("Access-Control-Request-Method", "GET");

        var response = await client.SendAsync(request);
        Assert.True(response.Headers.TryGetValues("Access-Control-Allow-Origin", out var origins));
        Assert.Contains("http://localhost:5173", origins);
    }

    [Fact]
    public void DependencyInjection_ResolvesApplicationAndInfrastructureServices()
    {
        using var scope = _factory.Services.CreateScope();
        var dbContext = scope.ServiceProvider.GetService<IChessDbContext>();
        var dbHealth = scope.ServiceProvider.GetService<IDatabaseHealthService>();

        Assert.NotNull(dbContext);
        Assert.NotNull(dbHealth);
    }
}
