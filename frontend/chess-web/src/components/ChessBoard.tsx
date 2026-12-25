import { useState } from 'react';

const INITIAL_BOARD: (string | null)[][] = [
  ['r', 'n', 'b', 'q', 'k', 'b', 'n', 'r'],
  ['p', 'p', 'p', 'p', 'p', 'p', 'p', 'p'],
  [null, null, null, null, null, null, null, null],
  [null, null, null, null, null, null, null, null],
  [null, null, null, null, null, null, null, null],
  [null, null, null, null, null, null, null, null],
  ['P', 'P', 'P', 'P', 'P', 'P', 'P', 'P'],
  ['R', 'N', 'B', 'Q', 'K', 'B', 'N', 'R'],
];

const PIECE_UNICODE: Record<string, string> = {
  K: '♔', Q: '♕', R: '♖', B: '♗', N: '♘', P: '♙',
  k: '♚', q: '♛', r: '♜', b: '♝', n: '♞', p: '♟',
};

const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];

function boardToFen(board: (string | null)[][], turn: 'w' | 'b'): string {
  const rows = board.map((row) => {
    let empty = 0;
    let out = '';
    for (const cell of row) {
      if (!cell) empty++;
      else {
        if (empty > 0) {
          out += String(empty);
          empty = 0;
        }
        out += cell;
      }
    }
    if (empty > 0) out += String(empty);
    return out;
  });
  return `${rows.join('/')} ${turn} KQkq - 0 1`;
}

interface ChessBoardProps {
  onFenChange?: (fen: string) => void;
}

export function ChessBoard({ onFenChange }: ChessBoardProps) {
  const [board, setBoard] = useState<(string | null)[][]>(() => INITIAL_BOARD.map((r) => [...r]));
  const [selected, setSelected] = useState<[number, number] | null>(null);
  const [turn, setTurn] = useState<'w' | 'b'>('w');
  const [moves, setMoves] = useState<string[]>([]);

  function handleSquareClick(r: number, c: number) {
    const piece = board[r][c];
    if (!selected) {
      if (!piece) return;
      const isWhite = piece === piece.toUpperCase();
      if ((turn === 'w' && !isWhite) || (turn === 'b' && isWhite)) return;
      setSelected([r, c]);
      return;
    }

    const [sr, sc] = selected;
    if (sr === r && sc === c) {
      setSelected(null);
      return;
    }

    const moving = board[sr][sc];
    if (!moving) {
      setSelected(null);
      return;
    }

    const next = board.map((row) => [...row]);
    next[r][c] = moving;
    next[sr][sc] = null;

    const notation = `${FILES[sc]}${8 - sr}-${FILES[c]}${8 - r}`;
    const nextTurn = turn === 'w' ? 'b' : 'w';

    setBoard(next);
    setTurn(nextTurn);
    setSelected(null);
    setMoves((prev) => [...prev, notation]);
    onFenChange?.(boardToFen(next, nextTurn));
  }

  function handleReset() {
    const fresh = INITIAL_BOARD.map((r) => [...r]);
    setBoard(fresh);
    setSelected(null);
    setTurn('w');
    setMoves([]);
    onFenChange?.(boardToFen(fresh, 'w'));
  }

  return (
    <div className="rounded-lg border border-[#2A2A2A] bg-[#181818] p-6">
      <div className="mb-4 flex items-center justify-between">
        <h2 className="text-lg font-semibold text-[#D4AF37]">
          Chess Board — {turn === 'w' ? 'White' : 'Black'} to move
        </h2>
        <button
          type="button"
          onClick={handleReset}
          className="rounded border border-[#3A3A3A] px-3 py-1 text-xs text-[#C8C8C0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37]"
        >
          Reset
        </button>
      </div>

      <div className="grid aspect-square max-w-md grid-cols-8 overflow-hidden rounded border border-[#3A3A3A]">
        {board.map((row, r) =>
          row.map((cell, c) => {
            const isLight = (r + c) % 2 === 0;
            const isSelected = selected?.[0] === r && selected?.[1] === c;
            return (
              <button
                key={`${r}-${c}`}
                type="button"
                onClick={() => handleSquareClick(r, c)}
                aria-label={`${FILES[c]}${8 - r}`}
                className={`flex aspect-square items-center justify-center text-2xl transition-colors sm:text-3xl ${
                  isSelected
                    ? 'bg-[#D4AF37]/60'
                    : isLight
                      ? 'bg-[#2E2E2B] hover:bg-[#3A3A35]'
                      : 'bg-[#1A1A18] hover:bg-[#252522]'
                }`}
              >
                {cell ? PIECE_UNICODE[cell] : ''}
              </button>
            );
          }),
        )}
      </div>

      {moves.length > 0 && (
        <p className="mt-4 text-xs text-[#A8A8A0]">
          Moves: {moves.join(', ')}
        </p>
      )}
    </div>
  );
}
