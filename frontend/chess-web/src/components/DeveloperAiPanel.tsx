import { useEffect, useState } from 'react';
import { api, type NemotronExplanation, type StockfishAnalysis } from '../lib/api';

interface DeveloperAiPanelProps {
  roomId: string;
  fen: string;
  onBestMoveSuggested?: (bestMove: string | null) => void;
}

export function DeveloperAiPanel({ roomId, fen, onBestMoveSuggested }: DeveloperAiPanelProps) {
  const [analysis, setAnalysis] = useState<StockfishAnalysis | null>(null);
  const [explanation, setExplanation] = useState<NemotronExplanation | null>(null);
  const [question, setQuestion] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [autoAnalyze, setAutoAnalyze] = useState(true);

  useEffect(() => {
    if (!autoAnalyze) return;
    let cancelled = false;
    setLoading(true);
    setError(null);
    api
      .analyze(roomId, 0, fen)
      .then((result) => {
        if (cancelled) return;
        setAnalysis(result);
        onBestMoveSuggested?.(result.bestMove ?? null);
      })
      .catch((err) => {
        if (cancelled) return;
        setError(err instanceof Error ? err.message : 'Analysis failed');
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, roomId, autoAnalyze]);

  async function handleAnalyze() {
    setError(null);
    setLoading(true);
    try {
      const result = await api.analyze(roomId, 0, fen);
      setAnalysis(result);
      onBestMoveSuggested?.(result.bestMove ?? null);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Analysis failed');
    } finally {
      setLoading(false);
    }
  }

  async function handleExplain() {
    setError(null);
    setLoading(true);
    try {
      const result = await api.explain(roomId, 0, fen, question);
      setExplanation(result);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Explanation failed');
    } finally {
      setLoading(false);
    }
  }

  return (
    <aside className="rounded-lg border border-[#D4AF37]/40 bg-[#181818] p-6">
      <div className="mb-4 flex items-center justify-between">
        <h2 className="text-lg font-semibold text-[#D4AF37]">Developer AI Panel (OWNER Only)</h2>
        <span className="rounded border border-[#D4AF37]/40 px-2 py-0.5 text-xs text-[#D4AF37]">
          Private
        </span>
      </div>

      <div className="flex flex-wrap gap-3">
        <button
          type="button"
          onClick={handleAnalyze}
          disabled={loading}
          className="rounded bg-[#D4AF37] px-4 py-2 text-sm font-medium text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          Analyze Position
        </button>
        <button
          type="button"
          onClick={handleExplain}
          disabled={loading}
          className="rounded border border-[#D4AF37]/60 px-4 py-2 text-sm font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 disabled:opacity-50"
        >
          Ask Nemotron
        </button>
        <label className="flex cursor-pointer items-center gap-2 text-xs text-[#C8C8C0]">
          <input
            type="checkbox"
            checked={autoAnalyze}
            onChange={(e) => setAutoAnalyze(e.target.checked)}
            className="accent-[#D4AF37]"
          />
          Auto-analyze after every move
        </label>
      </div>

      <input
        type="text"
        value={question}
        onChange={(e) => setQuestion(e.target.value)}
        placeholder="Ask Nemotron about this position..."
        className="mt-4 w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm text-[#F5F5F0] placeholder-[#6A6A60] focus:border-[#D4AF37] focus:outline-none"
      />

      {error && <p className="mt-3 text-sm text-red-400">{error}</p>}

      {analysis && (
        <div className="mt-4 space-y-2 rounded border border-[#2A2A2A] bg-[#121212] p-4 text-sm">
          <p><span className="text-[#A8A8A0]">Best Move:</span> <strong className="text-[#D4AF37]">{analysis.bestMove}</strong></p>
          <p><span className="text-[#A8A8A0]">Evaluation:</span> {analysis.evaluation}</p>
          <p><span className="text-[#A8A8A0]">Alternative Moves:</span> {analysis.alternativeMoves.join(', ')}</p>
          <p><span className="text-[#A8A8A0]">Tactical Analysis:</span> {analysis.tacticalSummary}</p>
        </div>
      )}

      {explanation && (
        <div className="mt-4 rounded border border-[#2A2A2A] bg-[#121212] p-4 text-sm">
          <p className="mb-1 text-xs uppercase tracking-wider text-[#D4AF37]">Nemotron Explanation</p>
          <p className="text-[#D8D8D0]">{explanation.explanation}</p>
        </div>
      )}
    </aside>
  );
}
