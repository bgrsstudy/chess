import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess, type Square } from 'chess.js';

const PIECE_UNICODE: Record<string, string> = {
  wp: '♙', wn: '♘', wb: '♗', wr: '♖', wq: '♕', wk: '♔',
  bp: '♟', bn: '♞', bb: '♝', br: '♜', bq: '♛', bk: '♚',
};

const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'] as const;
const RANKS = ['8', '7', '6', '5', '4', '3', '2', '1'] as const;

const PIECE_VALUES: Record<string, number> = {
  p: 100,
  n: 320,
  b: 330,
  r: 500,
  q: 900,
  k: 20000,
};

function evaluateBoard(game: Chess): number {
  if (game.isCheckmate()) {
    return game.turn() === 'w' ? -99999 : 99999;
  }
  if (game.isDraw() || game.isStalemate()) return 0;

  let score = 0;
  const board = game.board();
  for (let r = 0; r < 8; r++) {
    for (let c = 0; c < 8; c++) {
      const piece = board[r][c];
      if (!piece) continue;
      let val = PIECE_VALUES[piece.type] ?? 0;

      // Center control bonus
      const centerDist = Math.abs(3.5 - r) + Math.abs(3.5 - c);
      if (piece.type === 'p' || piece.type === 'n' || piece.type === 'b') {
        val += Math.round((4 - centerDist) * 8);
      }

      // Slight king safety preference (keep king back in opening)
      if (piece.type === 'k') {
        const homeRank = piece.color === 'w' ? 7 : 0;
        if (r !== homeRank) val -= 25;
      }

      score += piece.color === 'w' ? val : -val;
    }
  }
  return score;
}

function minimax(
  game: Chess,
  depth: number,
  alpha: number,
  beta: number,
  maximizing: boolean,
): number {
  if (depth === 0 || game.isGameOver()) {
    return evaluateBoard(game);
  }

  const moves = game.moves({ verbose: true });
  // Order captures first for better alpha-beta pruning
  moves.sort((a, b) => {
    const aScore = a.captured ? PIECE_VALUES[a.captured] ?? 0 : 0;
    const bScore = b.captured ? PIECE_VALUES[b.captured] ?? 0 : 0;
    return bScore - aScore;
  });

  if (maximizing) {
    let maxEval = -Infinity;
    for (const move of moves) {
      game.move(move);
      const evalScore = minimax(game, depth - 1, alpha, beta, false);
      game.undo();
      if (evalScore > maxEval) maxEval = evalScore;
      if (evalScore > alpha) alpha = evalScore;
      if (beta <= alpha) break;
    }
    return maxEval;
  } else {
    let minEval = Infinity;
    for (const move of moves) {
      game.move(move);
      const evalScore = minimax(game, depth - 1, alpha, beta, true);
      game.undo();
      if (evalScore < minEval) minEval = evalScore;
      if (evalScore < beta) beta = evalScore;
      if (beta <= alpha) break;
    }
    return minEval;
  }
}

function chooseAutoMove(game: Chess, depth = 3) {
  const legal = game.moves({ verbose: true });
  if (legal.length === 0) return null;

  const isMaximizing = game.turn() === 'w';
  let bestMove = legal[0];
  let bestScore = isMaximizing ? -Infinity : Infinity;

  // Order captures first for faster search
  legal.sort((a, b) => {
    const aScore = a.captured ? PIECE_VALUES[a.captured] ?? 0 : 0;
    const bScore = b.captured ? PIECE_VALUES[b.captured] ?? 0 : 0;
    return bScore - aScore;
  });

  for (const move of legal) {
    game.move(move);
    const score = minimax(game, depth - 1, -Infinity, Infinity, !isMaximizing);
    game.undo();

    if (isMaximizing ? score > bestScore : score < bestScore) {
      bestScore = score;
      bestMove = move;
    }
  }
  return bestMove;
}

interface ChessBoardProps {
  roomId?: string;
  externalFen?: string | null;
  onFenChange?: (fen: string) => void;
  showAutoControls?: boolean;
  suggestedMove?: string | null;
  suggestedEval?: string | null;
  flipped?: boolean;
  whiteName?: string;
  blackName?: string;
}

function loadSavedFen(roomId: string): string | null {
  try {
    if (typeof localStorage === 'undefined' || typeof localStorage.getItem !== 'function') return null;
    return localStorage.getItem(`chess_room_fen_${roomId}`);
  } catch {
    return null;
  }
}

function saveFen(roomId: string, fen: string): void {
  try {
    if (typeof localStorage === 'undefined' || typeof localStorage.setItem !== 'function') return;
    localStorage.setItem(`chess_room_fen_${roomId}`, fen);
  } catch {
    // ignore storage errors
  }
}

export function ChessBoard({
  roomId = 'demo-room',
  externalFen = null,
  onFenChange,
  showAutoControls = false,
  suggestedMove = null,
  suggestedEval = null,
  flipped = false,
  whiteName = 'White',
  blackName = 'Black',
}: ChessBoardProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const [isFullscreen, setIsFullscreen] = useState(false);

  useEffect(() => {
    const onChange = () => setIsFullscreen(Boolean(document.fullscreenElement));
    document.addEventListener('fullscreenchange', onChange);
    return () => document.removeEventListener('fullscreenchange', onChange);
  }, []);

  async function toggleFullscreen() {
    try {
      if (!document.fullscreenElement && containerRef.current) {
        await containerRef.current.requestFullscreen();
      } else if (document.fullscreenElement) {
        await document.exitFullscreen();
      }
    } catch {
      // ignore if fullscreen is blocked by browser
    }
  }
  const gameRef = useRef(
    (() => {
      const saved = loadSavedFen(roomId);
      if (saved) {
        try {
          return new Chess(saved);
        } catch {
          // ignore invalid saved FEN
        }
      }
      return new Chess();
    })(),
  );
  const [fen, setFen] = useState(() => gameRef.current.fen());
  const [fenHistory, setFenHistory] = useState<string[]>([]);
  const [selected, setSelected] = useState<Square | null>(null);
  const [lastMove, setLastMove] = useState<{ from: Square; to: Square } | null>(null);
  const [capturedWhite, setCapturedWhite] = useState<string[]>([]);
  const [capturedBlack, setCapturedBlack] = useState<string[]>([]);
  const [capturePopup, setCapturePopup] = useState<string | null>(null);
  const [autoWhite, setAutoWhite] = useState(false);
  const [autoBlack, setAutoBlack] = useState(false);
  const [lastError, setLastError] = useState<string | null>(null);
  const [is3D, setIs3D] = useState(true);

  useEffect(() => {
    if (!externalFen || externalFen === gameRef.current.fen()) return;
    try {
      const prev = new Chess(gameRef.current.fen());
      const next = new Chess(externalFen);
      const legal = prev.moves({ verbose: true });
      const matched = legal.find((m) => {
        const test = new Chess(prev.fen());
        test.move(m);
        return test.fen() === next.fen();
      });
      if (matched) setLastMove({ from: matched.from, to: matched.to });

      gameRef.current = next;
      saveFen(roomId, externalFen);
      setFen(externalFen);
      setSelected(null);
      setLastError(null);
    } catch {
      // ignore invalid remote FEN
    }
  }, [externalFen, roomId]);

  const game = useMemo(() => new Chess(fen), [fen]);
  const board = game.board();
  const legalTargets = useMemo(() => {
    if (!selected) return new Set<Square>();
    return new Set(game.moves({ square: selected, verbose: true }).map((m) => m.to));
  }, [game, selected]);

  const castlingTargets = useMemo(() => {
    if (!selected) return new Map<Square, string>();
    const map = new Map<Square, string>();
    for (const m of game.moves({ square: selected, verbose: true })) {
      if (m.flags.includes('k')) map.set(m.to, 'O-O');
      else if (m.flags.includes('q')) map.set(m.to, 'O-O-O');
    }
    return map;
  }, [game, selected]);

  const turn = game.turn();
  const isOver = game.isGameOver();

  function commitMove(from: Square, to: Square): boolean {
    const prevFen = gameRef.current.fen();
    const next = new Chess(prevFen);
    const move = next.move({ from, to, promotion: 'q' });
    if (!move) return false;
    if (move.captured) {
      const symbol = PIECE_UNICODE[`${move.color === 'w' ? 'b' : 'w'}${move.captured}`];
      if (move.color === 'w') setCapturedBlack((prev) => [...prev, symbol]);
      else setCapturedWhite((prev) => [...prev, symbol]);
      setCapturePopup(`Captured ${symbol}!`);
      window.setTimeout(() => setCapturePopup(null), 1600);
    }
    gameRef.current = next;
    const nextFen = next.fen();
    setFenHistory((prev) => [...prev, prevFen]);
    saveFen(roomId, nextFen);
    setFen(nextFen);
    setLastMove({ from, to });
    setSelected(null);
    setLastError(null);
    onFenChange?.(nextFen);
    return true;
  }

  useEffect(() => {
    if (isOver || !showAutoControls) return;
    const shouldAutoMove = (turn === 'w' && autoWhite) || (turn === 'b' && autoBlack);
    if (!shouldAutoMove) return;

    const timer = window.setTimeout(() => {
      const choice = chooseAutoMove(gameRef.current);
      if (choice) {
        commitMove(choice.from, choice.to);
      }
    }, 450);

    return () => window.clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, turn, autoWhite, autoBlack, isOver, showAutoControls]);

  function handleSquareClick(square: Square) {
    if (isOver) return;

    const piece = game.get(square);

    if (!selected) {
      if (!piece) return;
      if (piece.color !== turn) {
        setLastError(`It is ${turn === 'w' ? 'White' : 'Black'}'s turn.`);
        return;
      }
      setLastError(null);
      setSelected(square);
      return;
    }

    if (selected === square) {
      setSelected(null);
      setLastError(null);
      return;
    }

    // Re-select another friendly piece
    if (piece && piece.color === turn) {
      setSelected(square);
      setLastError(null);
      return;
    }

    if (!commitMove(selected, square)) {
      setLastError('Illegal move according to chess rules.');
    }
  }

  function handleUndo() {
    if (fenHistory.length === 0) return;
    const prevFen = fenHistory[fenHistory.length - 1];
    setFenHistory((prev) => prev.slice(0, -1));
    gameRef.current = new Chess(prevFen);
    saveFen(roomId, prevFen);
    setFen(prevFen);
    setLastMove(null);
    setSelected(null);
    setLastError(null);
    onFenChange?.(prevFen);
  }

  function handleReset() {
    gameRef.current = new Chess();
    const freshFen = gameRef.current.fen();
    setFenHistory([]);
    setCapturedWhite([]);
    setCapturedBlack([]);
    setCapturePopup(null);
    saveFen(roomId, freshFen);
    setFen(freshFen);
    setLastMove(null);
    setSelected(null);
    setLastError(null);
    onFenChange?.(freshFen);
  }

  const winnerSide = game.isCheckmate() ? (turn === 'w' ? 'b' : 'w') : null;
  const winnerLabel = winnerSide === 'w' ? whiteName : winnerSide === 'b' ? blackName : null;

  let statusText = turn === 'w' ? `${whiteName} (White) — Your turn` : `${blackName} (Black) — Opponent, it is your turn!`;
  if (game.isCheckmate()) statusText = `Checkmate — ${winnerLabel} wins!`;
  else if (game.isStalemate()) statusText = 'Stalemate — Draw';
  else if (game.isDraw()) statusText = 'Draw';
  else if (game.isCheck()) statusText = `${turn === 'w' ? whiteName : blackName} is in CHECK`;

  const history = game.history();

  const renderRanks = flipped ? [...RANKS].reverse() : [...RANKS];
  const renderFiles = flipped ? [...FILES].reverse() : [...FILES];

  const arrowCoords = useMemo(() => {
    if (!showAutoControls || !suggestedMove || suggestedMove.length < 4) return null;
    const fFile = suggestedMove[0] as (typeof FILES)[number];
    const fRank = suggestedMove[1] as (typeof RANKS)[number];
    const tFile = suggestedMove[2] as (typeof FILES)[number];
    const tRank = suggestedMove[3] as (typeof RANKS)[number];
    const fx = renderFiles.indexOf(fFile);
    const fy = renderRanks.indexOf(fRank);
    const tx = renderFiles.indexOf(tFile);
    const ty = renderRanks.indexOf(tRank);
    if (fx < 0 || fy < 0 || tx < 0 || ty < 0) return null;
    return {
      x1: (fx + 0.5) * 12.5,
      y1: (fy + 0.5) * 12.5,
      x2: (tx + 0.5) * 12.5,
      y2: (ty + 0.5) * 12.5,
    };
  }, [showAutoControls, suggestedMove, renderFiles, renderRanks]);

  return (
    <div
      ref={containerRef}
      className={`rounded-lg border border-[#2A2A2A] bg-[#181818] p-3 sm:p-6 ${isFullscreen ? 'flex h-screen w-screen flex-col justify-center overflow-auto' : ''}`}
    >
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-base font-semibold text-[#D4AF37] sm:text-lg">Chess Board — {statusText}</h2>
        <div className="flex flex-wrap items-center gap-1.5 sm:gap-2">
          <button
            type="button"
            onClick={toggleFullscreen}
            className="rounded border border-[#D4AF37]/50 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
          >
            {isFullscreen ? 'Exit Full Screen' : 'Full Screen'}
          </button>
          <button
            type="button"
            onClick={() => setIs3D((v) => !v)}
            className="rounded border border-[#D4AF37]/50 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
          >
            {is3D ? '2D View' : '3D View'}
          </button>
          <button
            type="button"
            onClick={handleUndo}
            disabled={fenHistory.length === 0}
            className="rounded border border-[#D4AF37]/50 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10 disabled:opacity-40"
          >
            Undo
          </button>
          <button
            type="button"
            onClick={handleReset}
            className="rounded border border-[#3A3A3A] px-3 py-1 text-xs text-[#C8C8C0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37]"
          >
            Reset
          </button>
        </div>
      </div>

      {showAutoControls && (
        <div className="mb-4 flex flex-wrap items-center gap-4 text-xs text-[#C8C8C0]">
          <label className="flex cursor-pointer items-center gap-2">
            <input
              type="checkbox"
              checked={autoWhite}
              onChange={(e) => setAutoWhite(e.target.checked)}
              className="accent-[#D4AF37]"
            />
            Auto-move White (OWNER)
          </label>
          <label className="flex cursor-pointer items-center gap-2">
            <input
              type="checkbox"
              checked={autoBlack}
              onChange={(e) => setAutoBlack(e.target.checked)}
              className="accent-[#D4AF37]"
            />
            Auto-move Black (OWNER)
          </label>
        </div>
      )}

      <div className="mb-2 flex h-7 items-center justify-center">
        {game.isCheck() && !game.isCheckmate() ? (
          <div className="animate-pulse rounded border border-amber-400/70 bg-amber-900/50 px-3 py-0.5 text-center text-xs font-bold uppercase tracking-wider text-amber-200 shadow-[0_0_12px_rgba(251,191,36,0.45)]">
            CHECK! {turn === 'w' ? whiteName : blackName}
          </div>
        ) : capturePopup ? (
          <div className="animate-bounce rounded border border-red-400/60 bg-red-900/40 px-3 py-0.5 text-center text-xs font-semibold text-red-200 shadow-[0_0_10px_rgba(248,113,113,0.4)]">
            {capturePopup}
          </div>
        ) : null}
      </div>

      {game.isCheckmate() && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm transition-opacity duration-300">
          <div className="w-full max-w-sm scale-100 rounded-xl border-2 border-[#D4AF37] bg-[#181818] p-8 text-center shadow-[0_24px_64px_rgba(0,0,0,0.85)] transition-transform duration-300">
            <p className="animate-bounce text-5xl" aria-hidden="true">♔</p>
            <p className="mt-2 text-xs font-semibold uppercase tracking-[0.25em] text-[#D4AF37]">
              Checkmate
            </p>
            <h3 className="mt-2 text-2xl font-bold text-[#F5F5F0]">
              {winnerLabel} Wins!
            </h3>
            <button
              type="button"
              onClick={handleReset}
              className="mt-6 rounded bg-[#D4AF37] px-6 py-2 text-sm font-semibold text-[#121212] transition-transform duration-150 hover:scale-105 hover:bg-[#E0BE52] active:scale-95"
            >
              Play Again
            </button>
          </div>
        </div>
      )}

      <div className="mb-2 flex min-h-[28px] flex-wrap items-center gap-1 rounded border border-[#2A2A2A] bg-[#121212] px-2.5 py-1 text-xs text-[#C8C8C0]">
        <span className="mr-1 text-[10px] uppercase tracking-wider text-[#D4AF37]">
          Black Lost ({capturedBlack.length}):
        </span>
        {capturedBlack.map((p, i) => (
          <span key={i} className="text-base leading-none">{p}</span>
        ))}
      </div>

      <div className="flex justify-center py-2" style={{ perspective: '900px' }}>
        <div
          className="w-full max-w-[440px] rounded-xl border border-[#3A3A3A] bg-[#161618] p-2 shadow-[0_20px_45px_rgba(0,0,0,0.6)] transition-transform duration-300"
          style={
            is3D
              ? { transform: 'rotateX(14deg)', transformStyle: 'preserve-3d' }
              : { transform: 'none' }
          }
        >
          <div className="relative grid aspect-square grid-cols-8 overflow-hidden rounded-lg border border-[#2C2C30]">
            {arrowCoords && (
              <svg
                viewBox="0 0 100 100"
                className="pointer-events-none absolute inset-0 z-20 h-full w-full"
              >
                <defs>
                  <marker
                    id="best-move-arrow"
                    markerWidth="4"
                    markerHeight="4"
                    refX="2.8"
                    refY="2"
                    orient="auto"
                  >
                    <polygon points="0 0, 4 2, 0 4" fill="#38BDF8" />
                  </marker>
                </defs>
                <line
                  x1={arrowCoords.x1}
                  y1={arrowCoords.y1}
                  x2={arrowCoords.x2}
                  y2={arrowCoords.y2}
                  stroke="#38BDF8"
                  strokeWidth="1.6"
                  strokeLinecap="round"
                  opacity="0.92"
                  markerEnd="url(#best-move-arrow)"
                />
                {suggestedEval && (
                  <g
                    transform={`translate(${(arrowCoords.x1 + arrowCoords.x2) / 2}, ${(arrowCoords.y1 + arrowCoords.y2) / 2})`}
                  >
                    <rect
                      x="-6.5"
                      y="-2.6"
                      width="13"
                      height="5.2"
                      rx="1.5"
                      fill="#0F172A"
                      stroke="#38BDF8"
                      strokeWidth="0.4"
                    />
                    <text
                      x="0"
                      y="0.9"
                      textAnchor="middle"
                      fontSize="2.7"
                      fontWeight="bold"
                      fill="#E0F2FE"
                    >
                      {suggestedEval}
                    </text>
                  </g>
                )}
              </svg>
            )}
            {renderRanks.map((rank) =>
              renderFiles.map((file) => {
                const square = `${file}${rank}` as Square;
                const rIdx = RANKS.indexOf(rank);
                const cIdx = FILES.indexOf(file);
                const cell = board[rIdx][cIdx];
                const isLight = (rIdx + cIdx) % 2 === 0;
                const isSelected = selected === square;
                const isLegal = legalTargets.has(square);
                const castleLabel = castlingTargets.get(square);
                const isCapture = isLegal && Boolean(cell);
                const suggestedFrom = suggestedMove && suggestedMove.length >= 4 ? suggestedMove.slice(0, 2) : null;
                const suggestedTo = suggestedMove && suggestedMove.length >= 4 ? suggestedMove.slice(2, 4) : null;
                const isSuggested = showAutoControls && (square === suggestedFrom || square === suggestedTo);
                const isLastMove = lastMove?.from === square || lastMove?.to === square;

                return (
                  <button
                    key={square}
                    type="button"
                    onClick={() => handleSquareClick(square)}
                    aria-label={square}
                    className={`group relative flex aspect-square items-center justify-center text-2xl transition-all duration-150 sm:text-3xl md:text-4xl ${
                      isSelected
                        ? 'bg-[#D4AF37]/50 ring-2 ring-inset ring-[#D4AF37]'
                        : isSuggested
                          ? 'animate-pulse bg-emerald-500/45 ring-2 ring-inset ring-emerald-300'
                          : isCapture
                            ? 'bg-red-500/40 ring-2 ring-inset ring-red-400'
                            : isLastMove
                              ? 'bg-amber-400/50 ring-2 ring-inset ring-amber-300'
                              : isLight
                                ? 'bg-[#D5D7DA] hover:bg-[#E1E3E6]'
                                : 'bg-[#5A5D62] hover:bg-[#676A70]'
                    }`}
                  >
                    {file === (flipped ? 'h' : 'a') && (
                      <span className={`pointer-events-none absolute left-1 top-0.5 text-[9px] font-semibold leading-none ${isLight ? 'text-[#4B515C]' : 'text-[#9BA1AE]'}`}>
                        {rank}
                      </span>
                    )}
                    {rank === (flipped ? '8' : '1') && (
                      <span className={`pointer-events-none absolute bottom-0.5 right-1 text-[9px] font-semibold leading-none ${isLight ? 'text-[#4B515C]' : 'text-[#9BA1AE]'}`}>
                        {file}
                      </span>
                    )}
                    {cell ? (
                      <span
                        className={`select-none transition-transform duration-150 group-hover:-translate-y-0.5 group-hover:scale-110 ${
                          cell.color === 'w'
                            ? 'text-[#FFFDF5] drop-shadow-[0_2px_2px_rgba(0,0,0,0.95)]'
                            : 'text-[#0B0D10] [text-shadow:0_0_2px_rgba(255,230,150,0.95),0_1px_2px_rgba(255,255,255,0.85)]'
                        }`}
                      >
                        {PIECE_UNICODE[`${cell.color}${cell.type}`]}
                      </span>
                    ) : null}
                    {isLegal && !cell && (
                      castleLabel ? (
                        <span className="absolute rounded bg-sky-500/90 px-1 py-0.5 text-[9px] font-bold leading-none text-white shadow">
                          {castleLabel}
                        </span>
                      ) : (
                        <span className="absolute h-2.5 w-2.5 rounded-full bg-[#D4AF37]/80 shadow-[0_0_6px_rgba(212,175,55,0.6)]" />
                      )
                    )}
                  </button>
                );
              }),
            )}
          </div>
        </div>
      </div>

      {lastError && <p className="mt-3 text-xs text-red-400">{lastError}</p>}

      <div className="mt-2 flex min-h-[28px] flex-wrap items-center gap-1 rounded border border-[#2A2A2A] bg-[#121212] px-2.5 py-1 text-xs text-[#C8C8C0]">
        <span className="mr-1 text-[10px] uppercase tracking-wider text-[#A8A8A0]">
          White Lost ({capturedWhite.length}):
        </span>
        {capturedWhite.map((p, i) => (
          <span key={i} className="text-base leading-none">{p}</span>
        ))}
      </div>

      {history.length > 0 && (
        <p className="mt-4 max-h-20 overflow-y-auto text-xs text-[#A8A8A0]">
          Moves: {history.join(', ')}
        </p>
      )}
    </div>
  );
}
