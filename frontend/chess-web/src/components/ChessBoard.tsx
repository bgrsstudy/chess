import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess, type Square } from 'chess.js';
import { ChessPiece3D } from './ChessPiece3D';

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
  playVsAi?: boolean;
  suggestedMove?: string | null;
  suggestedEval?: string | null;
  flipped?: boolean;
  lockedColor?: 'w' | 'b' | null;
  whiteName?: string;
  blackName?: string;
}

// Copy a game WITH its move history (a FEN-only copy loses it)
function cloneGame(source: Chess): Chess {
  const copy = new Chess();
  copy.loadPgn(source.pgn());
  return copy;
}

function loadSavedGame(roomId: string): Chess {
  try {
    const pgn = localStorage.getItem(`chess_room_pgn_${roomId}`);
    const fen = localStorage.getItem(`chess_room_fen_${roomId}`);
    if (pgn) {
      const game = new Chess();
      game.loadPgn(pgn);
      if (!fen || game.fen() === fen) return game;
    }
    if (fen) return new Chess(fen);
  } catch {
    // ignore missing or invalid storage
  }
  return new Chess();
}

function saveGame(roomId: string, game: Chess): void {
  try {
    localStorage.setItem(`chess_room_fen_${roomId}`, game.fen());
    localStorage.setItem(`chess_room_pgn_${roomId}`, game.pgn());
  } catch {
    // ignore storage errors
  }
}

function playMoveSound(color: 'w' | 'b', isCapture: boolean) {
  try {
    const audio = new Audio('/sounds/move.mp3');
    audio.volume = isCapture ? 1.0 : 0.85;
    audio.preservesPitch = false;
    audio.playbackRate = color === 'w' ? 1.45 : 0.72;
    audio.play().catch(() => {
      // ignore if browser blocks autoplay audio
    });
  } catch {
    // ignore if browser blocks autoplay audio
  }

  // Add a subtle distinct Web Audio tone so White and Black sound clearly different
  try {
    const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioCtx) return;
    const ctx = new AudioCtx();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = color === 'w' ? 'triangle' : 'sine';
    const baseFreq = color === 'w' ? (isCapture ? 680 : 540) : (isCapture ? 260 : 210);
    osc.frequency.setValueAtTime(baseFreq, ctx.currentTime);
    osc.frequency.exponentialRampToValueAtTime(color === 'w' ? baseFreq * 1.12 : baseFreq * 0.78, ctx.currentTime + 0.12);
    gain.gain.setValueAtTime(isCapture ? 0.18 : 0.12, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.16);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + 0.17);
  } catch {
    // ignore Web Audio restrictions
  }
}

export function ChessBoard({
  roomId = 'demo-room',
  externalFen = null,
  onFenChange,
  showAutoControls = false,
  playVsAi = false,
  suggestedMove = null,
  flipped = false,
  lockedColor = null,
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

  const [initialGame] = useState(() => loadSavedGame(roomId));
  const gameRef = useRef(initialGame);
  const [fen, setFen] = useState(() => gameRef.current.fen());
  const [selected, setSelected] = useState<Square | null>(null);
  const [lastMove, setLastMove] = useState<{ from: Square; to: Square } | null>(null);
  const [capturePopup, setCapturePopup] = useState<string | null>(null);
  const [pendingPromotion, setPendingPromotion] = useState<{ from: Square; to: Square; color: 'w' | 'b' } | null>(null);
  const [resignedBy, setResignedBy] = useState<'w' | 'b' | null>(null);
  const [confirmResign, setConfirmResign] = useState(false);
  const [drawAgreed, setDrawAgreed] = useState(false);
  const [soundEnabled, setSoundEnabled] = useState(true);
  const [autoWhite, setAutoWhite] = useState(false);
  const [autoBlack, setAutoBlack] = useState(false);
  const [lastError, setLastError] = useState<string | null>(null);
  const [is3D, setIs3D] = useState(true);

  useEffect(() => {
    const current = gameRef.current;
    if (!externalFen || externalFen === current.fen()) return;
    try {
      const move = current.moves({ verbose: true }).find((m) => m.after === externalFen);
      let next: Chess;
      if (move) {
        next = cloneGame(current);
        next.move(move.san);
        if (soundEnabled) {
          playMoveSound(move.color, Boolean(move.captured));
        }
      } else {
        const undone = cloneGame(current);
        next = undone.undo() && undone.fen() === externalFen ? undone : new Chess(externalFen);
      }
      gameRef.current = next;
      saveGame(roomId, next);
      setFen(next.fen());
      setLastMove(move ? { from: move.from, to: move.to } : null);
      setSelected(null);
      setLastError(null);
    } catch {
      // ignore invalid remote FEN
    }
  }, [externalFen, roomId, soundEnabled]);

  const game = useMemo(() => cloneGame(gameRef.current), [fen]);
  const board = game.board();

  const moveLog = game.history({ verbose: true });
  const lostBy = (color: 'w' | 'b') =>
    moveLog
      .filter((m) => m.captured && m.color !== color)
      .map((m) => PIECE_UNICODE[`${color}${m.captured}`]);
  const capturedWhite = lostBy('w');
  const capturedBlack = lostBy('b');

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
  const isOver = game.isGameOver() || resignedBy !== null || drawAgreed;

  const checkedKingSquare = useMemo(() => {
    if (!game.isCheck()) return null;
    const b = game.board();
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const p = b[r][c];
        if (p && p.type === 'k' && p.color === turn) {
          return `${FILES[c]}${RANKS[r]}` as Square;
        }
      }
    }
    return null;
  }, [game, turn]);

  function commitMove(from: Square, to: Square, promotion: 'q' | 'r' | 'b' | 'n' = 'q'): boolean {
    const next = cloneGame(gameRef.current);
    let move;
    try {
      move = next.move({ from, to, promotion }); // throws on an illegal move
    } catch {
      return false;
    }
    if (soundEnabled) playMoveSound(move.color, Boolean(move.captured));
    if (move.captured) {
      const symbol = PIECE_UNICODE[`${move.color === 'w' ? 'b' : 'w'}${move.captured}`];
      setCapturePopup(`Captured ${symbol}!`);
      window.setTimeout(() => setCapturePopup(null), 1600);
    }
    gameRef.current = next;
    saveGame(roomId, next);
    setFen(next.fen());
    setLastMove({ from, to });
    setSelected(null);
    setLastError(null);
    onFenChange?.(next.fen());
    return true;
  }

  useEffect(() => {
    if (isOver) return;
    const isAiTurn = playVsAi && turn === 'b';
    const shouldAutoMove = isAiTurn || (showAutoControls && ((turn === 'w' && autoWhite) || (turn === 'b' && autoBlack)));
    if (!shouldAutoMove) return;

    const timer = window.setTimeout(() => {
      const choice = chooseAutoMove(gameRef.current);
      if (choice) {
        commitMove(choice.from, choice.to);
      }
    }, 450);

    return () => window.clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, turn, autoWhite, autoBlack, isOver, showAutoControls, playVsAi]);

  function handleSquareClick(square: Square) {
    if (isOver || (playVsAi && turn === 'b')) return;

    const piece = game.get(square);

    if (!selected) {
      if (!piece) return;
      if (lockedColor && piece.color !== lockedColor) {
        setLastError(`You are playing ${lockedColor === 'w' ? 'White' : 'Black'} — you cannot move opponent pieces.`);
        return;
      }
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

    // Castling by clicking the King, then the Rook
    const mover = game.get(selected);
    if (mover?.type === 'k' && piece?.type === 'r' && piece.color === mover.color) {
      const target = `${square[0] > selected[0] ? 'g' : 'c'}${selected[1]}` as Square;
      if (castlingTargets.has(target)) {
        commitMove(selected, target);
        return;
      }
    }

    // Re-select another friendly piece
    if (piece && piece.color === turn) {
      setSelected(square);
      setLastError(null);
      return;
    }

    // Check if this move is a pawn promotion
    const movingPiece = game.get(selected);
    const isPromotion =
      movingPiece?.type === 'p' &&
      ((movingPiece.color === 'w' && square[1] === '8') ||
        (movingPiece.color === 'b' && square[1] === '1')) &&
      legalTargets.has(square);

    if (isPromotion && movingPiece) {
      setPendingPromotion({ from: selected, to: square, color: movingPiece.color });
      return;
    }

    if (!commitMove(selected, square)) {
      setLastError('Illegal move according to chess rules.');
    }
  }

  function handleUndo() {
    const next = cloneGame(gameRef.current);
    let undone = next.undo();
    if (!undone) return;
    // Against the AI, take back its reply and your move together
    if (playVsAi && next.turn() === 'b') undone = next.undo() ?? undone;
    gameRef.current = next;
    saveGame(roomId, next);
    setFen(next.fen());
    setLastMove({ from: undone.to, to: undone.from });
    setSelected(null);
    setLastError(null);
    onFenChange?.(next.fen());
  }

  function handleReset() {
    gameRef.current = new Chess();
    const freshFen = gameRef.current.fen();
    setCapturePopup(null);
    setPendingPromotion(null);
    setResignedBy(null);
    setConfirmResign(false);
    setDrawAgreed(false);
    saveGame(roomId, gameRef.current);
    setFen(freshFen);
    setLastMove(null);
    setSelected(null);
    setLastError(null);
    onFenChange?.(freshFen);
  }

  const winnerSide = resignedBy
    ? (resignedBy === 'w' ? 'b' : 'w')
    : game.isCheckmate()
      ? (turn === 'w' ? 'b' : 'w')
      : null;
  const winnerLabel = winnerSide === 'w' ? whiteName : winnerSide === 'b' ? blackName : null;

  let drawReason: string | null = null;
  if (drawAgreed) drawReason = 'Draw by agreement';
  else if (game.isStalemate()) drawReason = 'Stalemate';
  else if (game.isThreefoldRepetition()) drawReason = 'Threefold repetition';
  else if (game.isInsufficientMaterial()) drawReason = 'Insufficient material';
  else if (game.isDraw()) drawReason = 'Fifty-move rule / Draw';

  let statusText = turn === 'w' ? `${whiteName} (White) — Your turn` : `${blackName} (Black) — Opponent, it is your turn!`;
  if (resignedBy) statusText = `${winnerLabel} wins by resignation!`;
  else if (game.isCheckmate()) statusText = `Checkmate — ${winnerLabel} wins!`;
  else if (drawReason) statusText = `Draw — ${drawReason}`;
  else if (game.isCheck()) statusText = `${turn === 'w' ? whiteName : blackName} is in CHECK`;

  const history = game.history();

  const lastMovePath = useMemo(() => {
    const set = new Set<string>();
    if (!lastMove) return set;
    set.add(lastMove.from);
    set.add(lastMove.to);
    const fc = FILES.indexOf(lastMove.from[0] as (typeof FILES)[number]);
    const fr = RANKS.indexOf(lastMove.from[1] as (typeof RANKS)[number]);
    const tc = FILES.indexOf(lastMove.to[0] as (typeof FILES)[number]);
    const tr = RANKS.indexOf(lastMove.to[1] as (typeof RANKS)[number]);
    if (fc < 0 || fr < 0 || tc < 0 || tr < 0) return set;

    const dc = tc - fc;
    const dr = tr - fr;
    const isStraight = dc === 0 || dr === 0;
    const isDiagonal = Math.abs(dc) === Math.abs(dr);
    if (isStraight || isDiagonal) {
      const stepC = dc === 0 ? 0 : dc > 0 ? 1 : -1;
      const stepR = dr === 0 ? 0 : dr > 0 ? 1 : -1;
      let cc = fc + stepC;
      let cr = fr + stepR;
      while (cc !== tc || cr !== tr) {
        set.add(`${FILES[cc]}${RANKS[cr]}`);
        cc += stepC;
        cr += stepR;
      }
    }
    return set;
  }, [lastMove]);

  const renderRanks = flipped ? [...RANKS].reverse() : [...RANKS];
  const renderFiles = flipped ? [...FILES].reverse() : [...FILES];

  return (
    <div
      ref={containerRef}
      className={`rounded-lg border border-[#2A2A2A] bg-[#181818] p-3 sm:p-6 ${isFullscreen ? 'flex h-screen w-screen flex-col justify-center overflow-auto' : ''}`}
    >
      <div className="mb-3 flex flex-col gap-2.5 sm:flex-row sm:items-center sm:justify-between">
        <h2 className="text-center text-sm font-semibold text-[#D4AF37] sm:text-left sm:text-lg">
          {statusText}
        </h2>
        <div className="grid grid-cols-3 gap-1.5 sm:flex sm:flex-wrap sm:items-center sm:gap-2">
          <button
            type="button"
            onClick={() => setSoundEnabled((v) => !v)}
            className="rounded border border-[#D4AF37]/50 px-2 py-1.5 text-[11px] font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 sm:px-3 sm:py-1 sm:text-xs"
          >
            {soundEnabled ? 'Sound On' : 'Muted'}
          </button>
          <button
            type="button"
            onClick={() => setDrawAgreed(true)}
            disabled={isOver}
            className="rounded border border-slate-400/50 px-2 py-1.5 text-[11px] font-medium text-slate-200 hover:bg-slate-700/40 disabled:opacity-40 sm:px-3 sm:py-1 sm:text-xs"
          >
            Draw
          </button>
          <button
            type="button"
            onClick={() => setConfirmResign(true)}
            disabled={isOver}
            className="rounded border border-red-500/60 px-2 py-1.5 text-[11px] font-medium text-red-300 hover:bg-red-900/30 disabled:opacity-40 sm:px-3 sm:py-1 sm:text-xs"
          >
            Resign
          </button>
          <button
            type="button"
            onClick={toggleFullscreen}
            className="rounded border border-[#D4AF37]/50 px-2 py-1.5 text-[11px] font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 sm:px-3 sm:py-1 sm:text-xs"
          >
            {isFullscreen ? 'Exit Full' : 'Full Screen'}
          </button>
          <button
            type="button"
            onClick={() => setIs3D((v) => !v)}
            className="rounded border border-[#D4AF37]/50 px-2 py-1.5 text-[11px] font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 sm:px-3 sm:py-1 sm:text-xs"
          >
            {is3D ? '2D View' : '3D View'}
          </button>
          <button
            type="button"
            onClick={handleUndo}
            disabled={history.length === 0}
            className="rounded border border-[#D4AF37]/50 px-2 py-1.5 text-[11px] font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 disabled:opacity-40 sm:px-3 sm:py-1 sm:text-xs"
          >
            Undo
          </button>
          <button
            type="button"
            onClick={handleReset}
            className="col-span-3 rounded border border-[#3A3A3A] px-2 py-1.5 text-[11px] font-medium text-[#C8C8C0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37] sm:col-span-1 sm:px-3 sm:py-1 sm:text-xs"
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
          <button
            type="button"
            disabled={isOver}
            onClick={() => {
              const choice = chooseAutoMove(gameRef.current);
              if (choice) commitMove(choice.from, choice.to);
            }}
            className="rounded border border-[#D4AF37]/70 bg-[#D4AF37]/15 px-3 py-1 font-semibold text-[#D4AF37] hover:bg-[#D4AF37]/25 disabled:opacity-40"
          >
            Auto Move Now
          </button>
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

      {pendingPromotion && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm">
          <div className="w-full max-w-xs rounded-xl border-2 border-[#D4AF37] bg-[#181818] p-6 text-center shadow-2xl">
            <h3 className="text-lg font-bold text-[#D4AF37]">Choose Promotion</h3>
            <div className="mt-4 grid grid-cols-4 gap-2">
              {(['q', 'r', 'b', 'n'] as const).map((p) => (
                <button
                  key={p}
                  type="button"
                  aria-label={`Promote to ${p}`}
                  onClick={() => {
                    commitMove(pendingPromotion.from, pendingPromotion.to, p);
                    setPendingPromotion(null);
                  }}
                  className="flex aspect-square items-center justify-center rounded-lg border border-[#3A3A3A] bg-[#252528] p-1 hover:border-[#D4AF37] hover:bg-[#D4AF37]/20"
                >
                  <ChessPiece3D color={pendingPromotion.color} type={p} />
                </button>
              ))}
            </div>
            <button
              type="button"
              onClick={() => setPendingPromotion(null)}
              className="mt-4 text-xs text-[#A8A8A0] hover:text-white"
            >
              Cancel
            </button>
          </div>
        </div>
      )}

      {confirmResign && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm">
          <div className="w-full max-w-xs rounded-xl border-2 border-red-500/70 bg-[#181818] p-6 text-center shadow-2xl">
            <h3 className="text-lg font-bold text-red-300">Resign Game?</h3>
            <p className="mt-2 text-xs text-[#A8A8A0]">
              This will end the match and award the win to your opponent.
            </p>
            <div className="mt-5 flex justify-center gap-3">
              <button
                type="button"
                onClick={() => setConfirmResign(false)}
                className="rounded border border-[#3A3A3A] px-4 py-1.5 text-xs text-[#C8C8C0]"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  setResignedBy(lockedColor ?? (playVsAi ? 'w' : turn));
                  setConfirmResign(false);
                }}
                className="rounded bg-red-600 px-4 py-1.5 text-xs font-semibold text-white hover:bg-red-500"
              >
                Confirm Resign
              </button>
            </div>
          </div>
        </div>
      )}

      {isOver && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm transition-opacity duration-300">
          <div className="w-full max-w-sm scale-100 rounded-xl border-2 border-[#D4AF37] bg-[#181818] p-8 text-center shadow-[0_24px_64px_rgba(0,0,0,0.85)] transition-transform duration-300">
            <p className="animate-bounce text-5xl" aria-hidden="true">♔</p>
            <p className="mt-2 text-xs font-semibold uppercase tracking-[0.25em] text-[#D4AF37]">
              {drawReason ? 'Draw' : resignedBy ? 'Resignation' : 'Checkmate'}
            </p>
            <h3 className="mt-2 text-2xl font-bold text-[#F5F5F0]">
              {drawReason ? drawReason : `${winnerLabel} Wins!`}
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

      <div className="mb-2 flex min-h-[42px] flex-wrap items-center gap-2 rounded-lg border-2 border-[#D4AF37]/60 bg-[#1A1812] px-3 py-2 text-sm text-[#F5F5F0] shadow-[0_0_12px_rgba(212,175,55,0.18)]">
        <span className="mr-1 text-xs font-bold uppercase tracking-wider text-[#D4AF37]">
          Black Lost ({capturedBlack.length}):
        </span>
        {capturedBlack.map((p, i) => (
          <span key={i} className="text-2xl leading-none">{p}</span>
        ))}
      </div>

      <div className="flex justify-center py-2" style={{ perspective: '900px' }}>
        <div
          className={`w-full rounded-xl border border-[#3A3A3A] bg-[#161618] p-2 shadow-[0_20px_45px_rgba(0,0,0,0.6)] transition-transform duration-300 ${
            isFullscreen ? 'max-w-[min(78vh,92vw)]' : 'max-w-[440px]'
          }`}
          style={
            is3D
              ? { transform: 'rotateX(14deg)', transformStyle: 'preserve-3d' }
              : { transform: 'none' }
          }
        >
          <div className="relative grid aspect-square grid-cols-8 overflow-hidden rounded-lg border border-[#2C2C30]">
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
                const isPathSquare = !isLastMove && lastMovePath.has(square);
                const isCheckedKing = checkedKingSquare === square;

                return (
                  <button
                    key={square}
                    type="button"
                    onClick={() => handleSquareClick(square)}
                    aria-label={square}
                    className={`group relative flex aspect-square items-center justify-center text-2xl transition-all duration-150 sm:text-3xl md:text-4xl ${
                      isCheckedKing
                        ? 'animate-pulse bg-red-600/80 ring-2 ring-inset ring-red-200'
                        : isSelected
                          ? 'bg-[#D4AF37]/50 ring-2 ring-inset ring-[#D4AF37]'
                        : isSuggested
                          ? 'animate-pulse bg-emerald-500/45 ring-2 ring-inset ring-emerald-300'
                          : isCapture
                            ? 'bg-red-500/40 ring-2 ring-inset ring-red-400'
                            : isLastMove
                              ? 'bg-amber-400/50 ring-2 ring-inset ring-amber-300'
                              : isPathSquare
                                ? 'bg-amber-300/30 ring-1 ring-inset ring-amber-200/60'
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
                    {cell ? (() => {
                      let slideFrom: string | null = null;
                      if (lastMove && lastMove.to === square) {
                        slideFrom = lastMove.from;
                      } else if (lastMove && cell.type === 'r') {
                        if (lastMove.from === 'e1' && lastMove.to === 'g1' && square === 'f1') slideFrom = 'h1';
                        else if (lastMove.from === 'e1' && lastMove.to === 'c1' && square === 'd1') slideFrom = 'a1';
                        else if (lastMove.from === 'e8' && lastMove.to === 'g8' && square === 'f8') slideFrom = 'h8';
                        else if (lastMove.from === 'e8' && lastMove.to === 'c8' && square === 'd8') slideFrom = 'a8';
                      }

                      let slideStyle: React.CSSProperties | undefined;
                      let slideClass = 'flex h-full w-full items-center justify-center';
                      if (slideFrom) {
                        const fromCol = renderFiles.indexOf(slideFrom[0] as (typeof FILES)[number]);
                        const fromRow = renderRanks.indexOf(slideFrom[1] as (typeof RANKS)[number]);
                        const toCol = renderFiles.indexOf(file);
                        const toRow = renderRanks.indexOf(rank);
                        if (fromCol >= 0 && fromRow >= 0 && toCol >= 0 && toRow >= 0) {
                          slideClass += ' animate-chess-slide';
                          slideStyle = {
                            '--slide-x': `${(fromCol - toCol) * 100}%`,
                            '--slide-y': `${(fromRow - toRow) * 100}%`,
                          } as React.CSSProperties;
                        }
                      }
                      return (
                        <div key={`${square}-${lastMove?.from ?? ''}-${lastMove?.to ?? ''}`} className={slideClass} style={slideStyle}>
                          <ChessPiece3D color={cell.color} type={cell.type} />
                        </div>
                      );
                    })() : null}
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

      <div className="mt-2 flex min-h-[42px] flex-wrap items-center gap-2 rounded-lg border-2 border-slate-400/50 bg-[#14171D] px-3 py-2 text-sm text-[#F5F5F0] shadow-[0_0_12px_rgba(148,163,184,0.15)]">
        <span className="mr-1 text-xs font-bold uppercase tracking-wider text-slate-200">
          White Lost ({capturedWhite.length}):
        </span>
        {capturedWhite.map((p, i) => (
          <span key={i} className="text-2xl leading-none">{p}</span>
        ))}
      </div>

      {history.length > 0 && (
        <p className="mt-4 max-h-20 overflow-y-auto text-xs text-[#A8A8A0]">
          Moves: {history.join(', ')}
        </p>
      )}

      <p className="mt-3 text-[11px] text-[#9A9A90]">
        Castling: Click your <strong className="text-[#D4AF37]">King</strong>, then the highlighted square or your Rook —{' '}
        <strong>O-O</strong> (e1→g1 / e8→g8, rook h→f) or <strong>O-O-O</strong> (e1→c1 / e8→c8, rook a→d).
      </p>
    </div>
  );
}
