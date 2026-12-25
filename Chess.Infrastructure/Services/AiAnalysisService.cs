using Chess.Application.Common.Interfaces;

namespace Chess.Infrastructure.Services;

/// <summary>
/// Placeholder AI analysis service providing structured Stockfish and Nemotron responses.
/// Replace internals with live Stockfish UCI / Nemotron API clients when configured.
/// </summary>
public sealed class AiAnalysisService : IAiAnalysisService
{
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

    public Task<NemotronExplanationResult> ExplainPositionAsync(string fen, string? question, CancellationToken ct = default)
    {
        var promptContext = string.IsNullOrWhiteSpace(question)
            ? "general position evaluation"
            : question.Trim();

        var result = new NemotronExplanationResult(
            Fen: fen,
            Explanation: $"Analysis for ({promptContext}): Focus on controlling the center, developing minor pieces, and ensuring king safety.");

        return Task.FromResult(result);
    }
}
