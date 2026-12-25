namespace Chess.Application.Common.Interfaces;

public sealed record StockfishAnalysisResult(
    string Fen,
    string BestMove,
    string[] AlternativeMoves,
    string Evaluation,
    string TacticalSummary);

public sealed record NemotronExplanationResult(
    string Fen,
    string Explanation);

public interface IAiAnalysisService
{
    Task<StockfishAnalysisResult> AnalyzePositionAsync(string fen, CancellationToken ct = default);
    Task<NemotronExplanationResult> ExplainPositionAsync(string fen, string? question, CancellationToken ct = default);
}
