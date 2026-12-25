using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Chess.Application.Common.Interfaces;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;

namespace Chess.Infrastructure.Services;

/// <summary>
/// AI analysis service integrating with NVIDIA Nemotron (via OpenAI-compatible API)
/// when NVIDIA_API_KEY / Ai:NvidiaApiKey is configured server-side.
/// </summary>
public sealed class AiAnalysisService : IAiAnalysisService
{
    private const string NvidiaEndpoint = "https://integrate.api.nvidia.com/v1/chat/completions";
    private const string DefaultNemotronModel = "nvidia/llama-3.1-nemotron-70b-instruct";

    private readonly IConfiguration? _configuration;
    private readonly ILogger<AiAnalysisService>? _logger;
    private readonly HttpClient _httpClient;

    public AiAnalysisService(
        IConfiguration? configuration = null,
        ILogger<AiAnalysisService>? logger = null,
        HttpClient? httpClient = null)
    {
        _configuration = configuration;
        _logger = logger;
        _httpClient = httpClient ?? new HttpClient();
    }

    public Task<StockfishAnalysisResult> AnalyzePositionAsync(string fen, CancellationToken ct = default)
    {
        var result = new StockfishAnalysisResult(
            Fen: fen,
            BestMove: "e2e4",
            AlternativeMoves: ["d2d4", "g1f3", "c2c4"],
            Evaluation: "+0.25",
            TacticalSummary: "Balanced opening position; central control and piece development are prioritized.");

        return Task.FromResult(result);
    }

    public async Task<NemotronExplanationResult> ExplainPositionAsync(
        string fen,
        string? question,
        CancellationToken ct = default)
    {
        var apiKey = _configuration?["Ai:NvidiaApiKey"]
                     ?? Environment.GetEnvironmentVariable("NVIDIA_API_KEY");

        var promptContext = string.IsNullOrWhiteSpace(question)
            ? "Explain this chess position, key plans, and tactical ideas."
            : question.Trim();

        if (string.IsNullOrWhiteSpace(apiKey))
        {
            return new NemotronExplanationResult(
                Fen: fen,
                Explanation: $"Analysis for ({promptContext}): Focus on controlling the center, developing minor pieces, and ensuring king safety.");
        }

        var model = _configuration?["Ai:NvidiaModel"]
                    ?? Environment.GetEnvironmentVariable("NVIDIA_MODEL")
                    ?? DefaultNemotronModel;

        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, NvidiaEndpoint);
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
            request.Content = JsonContent.Create(new
            {
                model,
                messages = new[]
                {
                    new
                    {
                        role = "system",
                        content = "You are a concise chess coach. Analyze the given FEN position and answer clearly."
                    },
                    new
                    {
                        role = "user",
                        content = $"Position FEN: {fen}\nQuestion: {promptContext}"
                    }
                },
                temperature = 0.6,
                top_p = 0.95,
                max_tokens = 1024,
                stream = false
            });

            using var response = await _httpClient.SendAsync(request, ct);
            if (!response.IsSuccessStatusCode)
            {
                var errorBody = await response.Content.ReadAsStringAsync(ct);
                _logger?.LogWarning("NVIDIA Nemotron API returned HTTP {StatusCode} for model {Model}: {Body}", (int)response.StatusCode, model, errorBody);
                return new NemotronExplanationResult(fen, $"Nemotron API error ({(int)response.StatusCode}) for model '{model}'.");
            }

            var json = await response.Content.ReadFromJsonAsync<JsonElement>(cancellationToken: ct);
            var content = json
                .GetProperty("choices")[0]
                .GetProperty("message")
                .GetProperty("content")
                .GetString() ?? "No explanation returned.";

            return new NemotronExplanationResult(fen, content.Trim());
        }
        catch (Exception ex)
        {
            _logger?.LogError(ex, "Failed to call NVIDIA Nemotron API.");
            return new NemotronExplanationResult(fen, "Unable to reach Nemotron API right now.");
        }
    }
}
