import { UNSAFE_DataRouterContext, useBlocker } from 'react-router-dom';
import { useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Chess, type Square } from 'chess.js';
import { ChessPiece3D } from './ChessPiece3D';

const PIECE_UNICODE: Record<string, string> = {
  wp: '♙', wn: '♘', wb: '♗', wr: '♖', wq: '♕', wk: '♔',
  bp: '♟', bn: '♞', bb: '♝', br: '♜', bq: '♛', bk: '♚',
};

const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'] as const;
const RANKS = ['8', '7', '6', '5', '4', '3', '2', '1'] as const;

interface ChessBoardProps {
  roomId?: string;
  externalFen?: string | null;
  moveDurationMs?: number;
  onlineHistory?: string;
  onlineStatus?: string;
  onOnlineReset?: () => void;
  onOnlineUndo?: () => void;
  onSubmit?: (san: string) => void;
  onPracticeEnd?: (moves: string[]) => void;
  onFenChange?: (fen: string) => void;
  onPositionChange?: (fen: string) => void;
  showAutoControls?: boolean;
  difficulty?: 'easy' | 'medium' | 'hard' | 'insane' | 'unbeatable';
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

function playMoveSound(color: 'w' | 'b', isCapture: boolean, isMate: boolean) {
  try {
    if (isMate || isCapture) {
      const effect = new Audio(isMate ? '/sounds/checkmate.wav' : '/sounds/capture.wav');
      effect.play().catch(() => {});
      return;
    }
    const audio = new Audio('/sounds/move.mp3');
    audio.volume = 0.85;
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
    osc.onended = () => { void ctx.close(); };
    osc.start();
    osc.stop(ctx.currentTime + 0.17);
  } catch {
    // ignore Web Audio restrictions
  }
}

function GameNavigationGuard({ prompt }: { prompt: (open: boolean) => void }) {
  const blocker = useBlocker(true);
  useEffect(() => {
    if (blocker.state === 'blocked') {
      blocker.reset();
      prompt(true);
    }
  }, [blocker, prompt]);

  useEffect(() => {
    const warn = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = true;
    };
    window.addEventListener('beforeunload', warn);
    return () => window.removeEventListener('beforeunload', warn);
  }, []);
  return null;
}

export function ChessBoard({
  roomId = 'demo-room',
  externalFen = null,
  onPracticeEnd, onFenChange, onPositionChange, onlineHistory, onlineStatus, onSubmit, onOnlineReset, onOnlineUndo,
  moveDurationMs = 900,
  showAutoControls = false,
  difficulty = 'medium',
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
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setIsFullscreen(false);
    };
    document.addEventListener('fullscreenchange', onChange);
    document.addEventListener('keydown', onKeyDown);
    return () => {
      document.removeEventListener('fullscreenchange', onChange);
      document.removeEventListener('keydown', onKeyDown);
    };
  }, []);

  async function toggleFullscreen() {
    if (isFullscreen) {
      try {
        if (document.fullscreenElement) await document.exitFullscreen();
      } catch {
        // fall back to state toggle
      }
      setIsFullscreen(false);
      return;
    }

    try {
      const el = containerRef.current;
      if (el && typeof el.requestFullscreen === 'function') {
        await el.requestFullscreen();
        setIsFullscreen(true);
        return;
      }
    } catch {
      // fall back to CSS fullscreen for iOS Safari / blocked fullscreen
    }
    setIsFullscreen(true);
  }

  const [initialGame] = useState(() => onSubmit ? new Chess() : loadSavedGame(roomId));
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
  const [singleMove, setSingleMove] = useState(false);
  const [autoWhite, setAutoWhite] = useState(false);
  const [autoBlack, setAutoBlack] = useState(false);
  const [lastError, setLastError] = useState<string | null>(null);
  const [is3D, setIs3D] = useState(true);

  useEffect(() => {
    if (onlineHistory !== undefined) {
      const next = new Chess();
      try {
        for (const san of onlineHistory.split(',').filter(Boolean)) next.move(san);
      } catch {
        if (externalFen) next.load(externalFen);
      }
      const last = next.history({ verbose: true }).at(-1);
      if (next.fen() !== gameRef.current.fen() && last && soundEnabled) {
        playMoveSound(last.color, Boolean(last.captured), next.isCheckmate());
        if (last.captured || next.isCheck()) navigator.vibrate?.(35);
      }
      gameRef.current = next;
      setFen(next.fen());
      setLastMove(last ? { from: last.from, to: last.to } : null);
      setSelected(null);
      setPendingPromotion(null);
      setLastError(null);
      return;
    }
    const current = gameRef.current;
    if (!externalFen || externalFen === current.fen()) return;
    try {
      const move = current.moves({ verbose: true }).find((m) => m.after === externalFen);
      let next: Chess;
      if (move) {
        next = cloneGame(current);
        next.move(move.san);
        if (soundEnabled) {
          playMoveSound(move.color, Boolean(move.captured), next.isCheckmate());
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
  }, [externalFen, roomId, soundEnabled, onlineHistory]);

  const game = useMemo(() => {
    void fen;
    return cloneGame(gameRef.current);
  }, [fen]);
  // Include restored positions and replay steps, not just moves made here.
  useEffect(() => { onPositionChange?.(fen); }, [fen, onPositionChange]);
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
  const router = useContext(UNSAFE_DataRouterContext);
  const onlineEnded = !!onSubmit && !!onlineStatus && !['Waiting', 'Ready', 'InProgress'].includes(onlineStatus);
  const isOver = onlineEnded || game.isGameOver() || resignedBy !== null || drawAgreed;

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
    if (onSubmit) {
      if (move.color !== lockedColor) return false;
      onSubmit(move.san);
      setSelected(null);
      return true;
    }
    if (soundEnabled) playMoveSound(move.color, Boolean(move.captured), next.isCheckmate());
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
    if (playVsAi && next.isGameOver()) onPracticeEnd?.(next.history());
    return true;
  }

  useEffect(() => {
    if (isOver) return;
    const isAiTurn = playVsAi && turn === 'b';
    const shouldAutoMove = isAiTurn || (showAutoControls && ((turn === 'w' && autoWhite) || (turn === 'b' && autoBlack)));
    if (!shouldAutoMove && !singleMove) return;

    const worker = new Worker(new URL('./computer.worker.ts', import.meta.url), { type: 'module' });
    worker.onmessage = ({ data }) => {
      setSingleMove(false);
      if (data && gameRef.current.fen() === fen) commitMove(data.from, data.to);
    };
    worker.onerror = () => {
      setSingleMove(false);
      const move = gameRef.current.moves({ verbose: true })[0];
      if (move && gameRef.current.fen() === fen) commitMove(move.from, move.to);
    };
    const timer = window.setTimeout(() => worker.postMessage({ fen, difficulty }), moveDurationMs + 500);
    return () => {
      window.clearTimeout(timer);
      worker.terminate();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, turn, autoWhite, autoBlack, isOver, showAutoControls, playVsAi, singleMove, difficulty, moveDurationMs]);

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
    if (onSubmit) {
      onOnlineUndo?.();
      return;
    }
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
    if (onSubmit) {
      onOnlineReset?.();
      return;
    }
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

  const waiting = lockedColor ? turn !== lockedColor : playVsAi && turn === 'b';
  const side = turn === 'w'
    ? (whiteName === 'White' ? 'White' : `${whiteName} (White)`)
    : (blackName === 'Black' ? 'Black' : `${blackName} (Black)`);
  let statusText = `${side} — ${waiting ? 'Opponent’s turn' : 'Your turn'}`;
  if (onlineEnded) statusText = onlineStatus!;
  else if (resignedBy) statusText = `${winnerLabel} wins by resignation!`;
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
  const hint = useMemo(() => {
    const uci = suggestedMove?.trim().toLowerCase();
    if (!uci || !/^[a-h][1-8][a-h][1-8][qrbn]?$/.test(uci)) return null;
    const move = game.moves({ verbose: true }).find(m => m.from + m.to + (m.promotion ?? '') === uci);
    if (!move) return null;
    const center = (sq: Square) => {
      const file = sq.charCodeAt(0) - 97;
      const rank = Number(sq[1]) - 1;
      return [(flipped ? 7 - file : file) * 100 + 50, (flipped ? rank : 7 - rank) * 100 + 50];
    };
    const [x, y] = center(move.from);
    const [tx, ty] = center(move.to);
    const distance = Math.hypot(tx - x, ty - y);
    const angle = Math.atan2(ty - y, tx - x) * 180 / Math.PI;
    return { move, x, y, tx, ty, distance, angle };
  }, [game, flipped, suggestedMove]);

  return (
    <div
      ref={containerRef}
      className={`rounded-lg border border-[#2A2A2A] bg-[#181818] p-3 sm:p-6 ${isFullscreen ? 'fixed inset-0 z-50 flex h-dvh w-screen flex-col justify-center overflow-auto rounded-none border-0 p-2 sm:p-4' : ''}`}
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
            disabled={!!onSubmit || isOver}
            className="rounded border border-slate-400/50 px-2 py-1.5 text-[11px] font-medium text-slate-200 hover:bg-slate-700/40 disabled:opacity-40 sm:px-3 sm:py-1 sm:text-xs"
          >
            Draw
          </button>
          <button
            type="button"
            onClick={() => setConfirmResign(true)}
            disabled={isOver || (!!onSubmit && onlineStatus !== 'InProgress')}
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
            disabled={(onSubmit ? !onOnlineUndo : !!resignedBy) || history.length === 0}
            className="rounded border border-[#D4AF37]/50 px-2 py-1.5 text-[11px] font-medium text-[#D4AF37] hover:bg-[#D4AF37]/10 disabled:opacity-40 sm:px-3 sm:py-1 sm:text-xs"
          >
            Undo
          </button>
          <button
            type="button"
            disabled={!!onSubmit && !onOnlineReset} onClick={handleReset}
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
            onClick={() => setSingleMove(true)}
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
                  <ChessPiece3D flat={!is3D} color={pendingPromotion.color} type={p} />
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

      {router && !isOver && (onSubmit ? onlineStatus === 'InProgress' : playVsAi || history.length > 0) && (
        <GameNavigationGuard prompt={setConfirmResign} />
      )}
      {confirmResign && !isOver && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm">
          <div className="w-full max-w-xs rounded-xl border-2 border-red-500/70 bg-[#181818] p-6 text-center shadow-2xl">
            <h3 className="text-lg font-bold text-red-300">Do you want to resign?</h3>
            <p className="mt-2 text-xs text-[#A8A8A0]">
              This will end the match and award the win to your opponent.
            </p>
            <div className="mt-5 flex justify-center gap-3">
              <button
                type="button"
                onClick={() => setConfirmResign(false)}
                className="rounded border border-[#3A3A3A] px-4 py-1.5 text-xs text-[#C8C8C0]"
              >
                No
              </button>
              <button
                type="button"
                onClick={() => {
                  if (onSubmit) onSubmit('resign');
                  else {
                    setResignedBy(lockedColor ?? (playVsAi ? 'w' : turn));
                    saveGame(roomId, new Chess());
                  }
                  setConfirmResign(false);
                }}
                className="rounded bg-red-600 px-4 py-1.5 text-xs font-semibold text-white hover:bg-red-500"
              >
                Yes
              </button>
            </div>
          </div>
        </div>
      )}

      {isOver && !onSubmit && (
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
            isFullscreen ? 'max-w-[min(86dvh,96vw)]' : 'max-w-[440px]'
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
                        : hint?.move.from === square
                          ? 'bg-sky-700'
                          : hint?.move.to === square
                            ? 'bg-emerald-700'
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
                          slideClass += ' animate-chess-slide motion-reduce:animate-none';
                          slideStyle = {
                            animationDuration: `${moveDurationMs}ms`,
                            '--slide-x': `${(fromCol - toCol) * 100}%`,
                            '--slide-y': `${(fromRow - toRow) * 100}%`,
                          } as React.CSSProperties;
                        }
                      }
                      return (
                        <div key={`${square}-${lastMove?.from ?? ''}-${lastMove?.to ?? ''}`} className={slideClass} style={slideStyle}>
                          <ChessPiece3D flat={!is3D} color={cell.color} type={cell.type} />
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
            {hint && (
              <svg viewBox="0 0 800 800" role="img"
                aria-label={`Suggested move from ${hint.move.from} to ${hint.move.to}`}
                className="pointer-events-none absolute inset-0 z-20 h-full w-full">
                <g fill="none" strokeWidth="7">
                  <rect x={hint.x-46} y={hint.y-46} width="92" height="92" rx="9" stroke="#63d9ff"/>
                  <rect x={hint.tx-46} y={hint.ty-46} width="92" height="92" rx="9" stroke="#66ffac"/>
                </g>
                <g transform={`translate(${hint.x} ${hint.y}) rotate(${hint.angle})`}>
                  <path d={`M 25 -7 H ${hint.distance-46} V -21 L ${hint.distance-12} 0 L ${hint.distance-46} 21 V 7 H 25 Z`}
                    fill="#66ffac" stroke="#073829" strokeWidth="3" strokeLinejoin="round"/>
                </g>
              </svg>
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
