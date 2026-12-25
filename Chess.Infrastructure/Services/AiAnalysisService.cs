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
    private const string DefaultNemotronModel = "moonshotai/kimi-k3.1-pro";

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

    public async Task<StockfishAnalysisResult> AnalyzePositionAsync(string fen, CancellationToken ct = default)
    {
        var stockfishPath = _configuration?["Ai:StockfishPath"]
                            ?? Environment.GetEnvironmentVariable("STOCKFISH_PATH")
                            ?? (File.Exists("/usr/games/stockfish") ? "/usr/games/stockfish" : null);

        var depth = int.TryParse(
            _configuration?["Ai:StockfishDepth"] ?? Environment.GetEnvironmentVariable("STOCKFISH_DEPTH"),
            out var parsedDepth) && parsedDepth is >= 1 and <= 24
            ? parsedDepth
            : 16;

        if (stockfishPath is not null && File.Exists(stockfishPath))
        {
            try
            {
                return await RunStockfishUciAsync(stockfishPath, fen, depth, ct);
            }
            catch (Exception ex)
            {
                _logger?.LogWarning(ex, "Stockfish UCI execution failed; falling back to default summary.");
            }
        }

        return new StockfishAnalysisResult(
            Fen: fen,
            BestMove: "e2e4",
            AlternativeMoves: ["d2d4", "g1f3", "c2c4"],
            Evaluation: "+0.25",
            TacticalSummary: "Stockfish binary not found on host; configure STOCKFISH_PATH or deploy via Docker.");
    }

    private static async Task<StockfishAnalysisResult> RunStockfishUciAsync(
        string stockfishPath,
        string fen,
        int depth,
        CancellationToken ct)
    {
        using var process = new System.Diagnostics.Process
        {
            StartInfo = new System.Diagnostics.ProcessStartInfo
            {
                FileName = stockfishPath,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            }
        };

        process.Start();
        await process.StandardInput.WriteLineAsync("uci");
        await process.StandardInput.WriteLineAsync($"position fen {fen}");
        await process.StandardInput.WriteLineAsync($"go depth {depth}");
        await process.StandardInput.FlushAsync(ct);

        string bestMove = "e2e4";
        string eval = "0.00";
        List<string> pvMoves = [];

        while (!ct.IsCancellationRequested)
        {
            var line = await process.StandardOutput.ReadLineAsync(ct);
            if (line is null) break;

            if (line.StartsWith("info ", StringComparison.Ordinal))
            {
                var cpIdx = line.IndexOf("score cp ", StringComparison.Ordinal);
                if (cpIdx >= 0)
                {
                    var cpPart = line[(cpIdx + 9)..].Split(' ', 2)[0];
                    if (int.TryParse(cpPart, out var cp))
                        eval = $"{(cp >= 0 ? "+" : "")}{cp / 100.0:0.00}";
                }
                else
                {
                    var mateIdx = line.IndexOf("score mate ", StringComparison.Ordinal);
                    if (mateIdx >= 0)
                    {
                        var matePart = line[(mateIdx + 11)..].Split(' ', 2)[0];
                        eval = $"M{matePart}";
                    }
                }

                var pvIdx = line.IndexOf(" pv ", StringComparison.Ordinal);
                if (pvIdx >= 0)
                {
                    pvMoves = line[(pvIdx + 4)..].Split(' ', StringSplitOptions.RemoveEmptyEntries).Take(4).ToList();
                }
            }
            else if (line.StartsWith("bestmove ", StringComparison.Ordinal))
            {
                bestMove = line.Split(' ', StringSplitOptions.RemoveEmptyEntries).ElementAtOrDefault(1) ?? bestMove;
                break;
            }
        }

        await process.StandardInput.WriteLineAsync("quit");
        process.Kill(entireProcessTree: true);

        var alternatives = pvMoves.Skip(1).Take(3).ToArray();
        return new StockfishAnalysisResult(
            Fen: fen,
            BestMove: bestMove,
            AlternativeMoves: alternatives.Length > 0 ? alternatives : [],
            Evaluation: eval,
            TacticalSummary: $"Stockfish depth {depth} evaluation: {eval}. Principal line: {string.Join(" ", pvMoves)}.");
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
