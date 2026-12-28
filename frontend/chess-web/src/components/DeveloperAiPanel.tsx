import { useEffect, useRef, useState } from 'react';
import { api, type StockfishAnalysis } from '../lib/api';
import { CameraAnalyzer } from './CameraAnalyzer';

interface ChatMessage {
  role: 'user' | 'ai';
  text: string;
}

interface DeveloperAiPanelProps {
  mode: 0 | 1 | 2;
  roomId: string;
  fen: string;
  onBestMoveSuggested?: (bestMove: string | null, evaluation?: string | null) => void;
}

export function DeveloperAiPanel({ roomId, mode, fen, onBestMoveSuggested }: DeveloperAiPanelProps) {
  const [analysis, setAnalysis] = useState<StockfishAnalysis | null>(null);
  const [question, setQuestion] = useState('');
  const [chatHistory, setChatHistory] = useState<ChatMessage[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [autoAnalyze, setAutoAnalyze] = useState(true);
  const positionVersion = useRef(0);

  useEffect(() => {
    setAnalysis(null);
    setError(null);
    onBestMoveSuggested?.(null);
    return () => { positionVersion.current++; };
    // The parent callback changes identity on every dashboard render.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, roomId, mode]);

  useEffect(() => {
    if (!autoAnalyze) {
      setLoading(false);
      return;
    }
    let cancelled = false;
    setLoading(true);
    setError(null);
    api
      .analyze(roomId, mode, fen)
      .then((result) => {
        if (cancelled) return;
        setAnalysis(result);
        onBestMoveSuggested?.(result.bestMove ?? null, result.evaluation ?? null);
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
  }, [fen, roomId, mode, autoAnalyze]);

  async function handleAnalyze() {
    const version = positionVersion.current;
    setError(null);
    setLoading(true);
    try {
      const result = await api.analyze(roomId, mode, fen);
      if (positionVersion.current !== version || result.fen !== fen) return;
      setAnalysis(result);
      onBestMoveSuggested?.(result.bestMove ?? null, result.evaluation ?? null);
    } catch (err) {
      if (positionVersion.current === version) setError(err instanceof Error ? err.message : 'Analysis failed');
    } finally {
      if (positionVersion.current === version) setLoading(false);
    }
  }

  async function handleExplain(e?: React.FormEvent) {
    e?.preventDefault();
    const prompt = question.trim() || 'Explain this chess position and best plan.';
    setError(null);
    setLoading(true);
    setChatHistory((prev) => [...prev, { role: 'user', text: prompt }]);
    setQuestion('');
    try {
      const result = await api.explain(roomId, mode, fen, prompt);
      setChatHistory((prev) => [...prev, { role: 'ai', text: result.explanation }]);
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

      <form onSubmit={handleExplain} className="mt-4 flex gap-2">
        <input
          type="text"
          value={question}
          onChange={(e) => setQuestion(e.target.value)}
          placeholder="Chat with your AI coach about this position..."
          className="flex-1 rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm text-[#F5F5F0] placeholder-[#6A6A60] focus:border-[#D4AF37] focus:outline-none"
        />
        <button
          type="submit"
          disabled={loading}
          className="rounded bg-[#D4AF37] px-4 py-2 text-sm font-medium text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          Send
        </button>
      </form>

      {error && <p className="mt-3 text-sm text-red-400">{error}</p>}

      {analysis && (
        <div className="mt-4 space-y-2 rounded border border-[#2A2A2A] bg-[#121212] p-4 text-sm">
          <p><span className="text-[#A8A8A0]">Best Move:</span> <strong className="text-[#D4AF37]">{analysis.bestMove}</strong></p>
          <p><span className="text-[#A8A8A0]">Evaluation:</span> {analysis.evaluation}</p>
          <p><span className="text-[#A8A8A0]">Alternative Moves:</span> {analysis.alternativeMoves.join(', ')}</p>
          <p><span className="text-[#A8A8A0]">Tactical Analysis:</span> {analysis.tacticalSummary}</p>
        </div>
      )}

      {chatHistory.length > 0 && (
        <div className="mt-4 max-h-64 space-y-2 overflow-y-auto rounded border border-[#2A2A2A] bg-[#121212] p-4 text-sm">
          <p className="text-xs uppercase tracking-wider text-[#D4AF37]">Owner AI Chat</p>
          {chatHistory.map((msg, i) => (
            <div
              key={i}
              className={`rounded p-2 ${
                msg.role === 'user'
                  ? 'ml-6 bg-[#2A2A2A] text-[#F5F5F0]'
                  : 'mr-6 border border-[#D4AF37]/30 bg-[#181818] text-[#D8D8D0]'
              }`}
            >
              <span className="mb-0.5 block text-[10px] uppercase tracking-wider text-[#A8A8A0]">
                {msg.role === 'user' ? 'You (Owner)' : 'AI Coach'}
              </span>
              <p className="whitespace-pre-wrap">{msg.text}</p>
            </div>
          ))}
        </div>
      )}

      <CameraAnalyzer />
    </aside>
  );
}
