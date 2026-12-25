import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess, type Square } from 'chess.js';

const PIECE_UNICODE: Record<string, string> = {
  wp: '♙', wn: '♘', wb: '♗', wr: '♖', wq: '♕', wk: '♔',
  bp: '♟', bn: '♞', bb: '♝', br: '♜', bq: '♛', bk: '♚',
};

const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'] as const;
const RANKS = ['8', '7', '6', '5', '4', '3', '2', '1'] as const;

function chooseAutoMove(game: Chess) {
  const legal = game.moves({ verbose: true });
  if (legal.length === 0) return null;

  // Prefer captures or checks, otherwise pick a random legal move.
  const captures = legal.filter((m) => Boolean(m.captured));
  const pool = captures.length > 0 ? captures : legal;
  return pool[Math.floor(Math.random() * pool.length)];
}

interface ChessBoardProps {
  onFenChange?: (fen: string) => void;
  showAutoControls?: boolean;
  suggestedMove?: string | null;
}

export function ChessBoard({
  onFenChange,
  showAutoControls = false,
  suggestedMove = null,
}: ChessBoardProps) {
  const gameRef = useRef(new Chess());
  const [fen, setFen] = useState(() => gameRef.current.fen());
  const [selected, setSelected] = useState<Square | null>(null);
  const [autoWhite, setAutoWhite] = useState(false);
  const [autoBlack, setAutoBlack] = useState(false);
  const [lastError, setLastError] = useState<string | null>(null);

  const game = useMemo(() => new Chess(fen), [fen]);
  const board = game.board();
  const legalTargets = useMemo(() => {
    if (!selected) return new Set<Square>();
    return new Set(game.moves({ square: selected, verbose: true }).map((m) => m.to));
  }, [game, selected]);

  const turn = game.turn();
  const isOver = game.isGameOver();

  function commitMove(from: Square, to: Square): boolean {
    const next = new Chess(gameRef.current.fen());
    const move = next.move({ from, to, promotion: 'q' });
    if (!move) return false;
    gameRef.current = next;
    const nextFen = next.fen();
    setFen(nextFen);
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

  function handleReset() {
    gameRef.current = new Chess();
    const freshFen = gameRef.current.fen();
    setFen(freshFen);
    setSelected(null);
    setLastError(null);
    onFenChange?.(freshFen);
  }

  let statusText = `${turn === 'w' ? 'White' : 'Black'} to move`;
  if (game.isCheckmate()) statusText = `Checkmate — ${turn === 'w' ? 'Black' : 'White'} wins!`;
  else if (game.isStalemate()) statusText = 'Stalemate — Draw';
  else if (game.isDraw()) statusText = 'Draw';
  else if (game.isCheck()) statusText = `${turn === 'w' ? 'White' : 'Black'} is in CHECK`;

  const history = game.history();

  return (
    <div className="rounded-lg border border-[#2A2A2A] bg-[#181818] p-6">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-lg font-semibold text-[#D4AF37]">Chess Board — {statusText}</h2>
        <button
          type="button"
          onClick={handleReset}
          className="rounded border border-[#3A3A3A] px-3 py-1 text-xs text-[#C8C8C0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37]"
        >
          Reset
        </button>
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

      <div className="grid aspect-square max-w-md grid-cols-8 overflow-hidden rounded border border-[#3A3A3A]">
        {RANKS.map((rank, r) =>
          FILES.map((file, c) => {
            const square = `${file}${rank}` as Square;
            const cell = board[r][c];
            const isLight = (r + c) % 2 === 0;
            const isSelected = selected === square;
            const isLegal = legalTargets.has(square);
            const isCapture = isLegal && Boolean(cell);
            const suggestedFrom = suggestedMove && suggestedMove.length >= 4 ? suggestedMove.slice(0, 2) : null;
            const suggestedTo = suggestedMove && suggestedMove.length >= 4 ? suggestedMove.slice(2, 4) : null;
            const isSuggested = showAutoControls && (square === suggestedFrom || square === suggestedTo);

            return (
              <button
                key={square}
                type="button"
                onClick={() => handleSquareClick(square)}
                aria-label={square}
                className={`relative flex aspect-square items-center justify-center text-2xl transition-colors sm:text-3xl ${
                  isSelected
                    ? 'bg-[#D4AF37]/60'
                    : isSuggested
                      ? 'bg-emerald-700/55 ring-2 ring-inset ring-emerald-400'
                      : isCapture
                        ? 'bg-red-900/60 hover:bg-red-800/70'
                        : isLight
                          ? 'bg-[#353530] hover:bg-[#42423B]'
                          : 'bg-[#1D1D1A] hover:bg-[#272723]'
                }`}
              >
                {cell ? (
                  <span
                    className={
                      cell.color === 'w'
                        ? 'text-[#F5F5F0] drop-shadow-[0_1px_2px_rgba(0,0,0,0.9)]'
                        : 'text-[#0E0E0E] drop-shadow-[0_0_2px_rgba(212,175,55,0.7)]'
                    }
                  >
                    {PIECE_UNICODE[`${cell.color}${cell.type}`]}
                  </span>
                ) : null}
                {isLegal && !cell && (
                  <span className="absolute h-2.5 w-2.5 rounded-full bg-[#D4AF37]/75" />
                )}
              </button>
            );
          }),
        )}
      </div>

      {lastError && <p className="mt-3 text-xs text-red-400">{lastError}</p>}

      {history.length > 0 && (
        <p className="mt-4 max-h-20 overflow-y-auto text-xs text-[#A8A8A0]">
          Moves: {history.join(', ')}
        </p>
      )}
    </div>
  );
}
