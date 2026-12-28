import { useEffect, useState } from 'react';
import { Chess } from 'chess.js';
import { api } from '../lib/api';
import { detectMove, type Point } from './cameraMoves';

function pixels(url: string) {
  return new Promise<Uint8ClampedArray>((resolve, reject) => {
    const img = new Image();
    img.onerror = reject;
    img.onload = () => {
      const canvas = document.createElement('canvas');
      canvas.width = 320;
      canvas.height = 240;
      const ctx = canvas.getContext('2d');
      if (!ctx) return reject();
      ctx.drawImage(img, 0, 0, 320, 240);
      resolve(ctx.getImageData(0, 0, 320, 240).data);
    };
    img.src = url;
  });
}

const button = 'rounded bg-[#D4AF37] px-3 py-2 font-semibold text-black disabled:opacity-40';
const field = 'min-w-0 rounded border border-zinc-600 bg-zinc-900 px-2 py-2';

export function CameraCoach({ frame, side }: { frame: string; side: 'w' | 'b' }) {
  const [corners, setCorners] = useState<Point[]>([]);
  const [initial, setInitial] = useState('');
  const [position, setPosition] = useState<{ fen: string; image: string }>();
  const [detected, setDetected] = useState('');
  const [manual, setManual] = useState<string>();
  const move = manual ?? detected;
  const [error, setError] = useState('');
  const [hint, setHint] = useState('');
  const [retry, setRetry] = useState(0);
  const fen = position?.fen;
  const changed = !!position && position.image !== frame;

  useEffect(() => {
    setDetected('');
    if (!position || position.image === frame) {
      setManual(undefined);
      return;
    }
    let live = true;
    setError('');
    Promise.all([pixels(position.image), pixels(frame)])
      .then(([before, after]) => {
        if (live) setDetected(detectMove(position.fen, before, after, corners, side === 'b'));
      })
      .catch(() => {
        if (live) setError('Could not compare frames. Enter the move below.');
      });
    return () => {
      live = false;
    };
  }, [position, frame, corners, side]);

  useEffect(() => {
    if (!fen) return;
    const game = new Chess(fen);
    if (game.isGameOver()) {
      setHint(game.isCheckmate() ? 'Checkmate' : 'Draw');
      return;
    }
    if (game.turn() !== side) {
      setHint(
        'Waiting for ' +
          (side === 'w' ? 'Black' : 'White') +
          ' to move. Capture the board after the move.',
      );
      return;
    }
    let live = true;
    setHint('Analyzing position…');
    api
      .analyze('camera', 2, fen)
      .then((result) => {
        if (!live) return;
        if (result.fen !== fen || /binary not found/i.test(result.tacticalSummary))
          throw new Error();
        const best = game.moves({ verbose: true }).find((m) => m.lan === result.bestMove);
        if (!best) throw new Error();
        setHint('Suggested move: ' + best.san + ' · ' + best.from + ' → ' + best.to);
      })
      .catch(() => {
        if (live) setHint('Analysis unavailable. Check your connection and owner access.');
      });
    return () => {
      live = false;
    };
  }, [fen, side, retry]);

  function start() {
    try {
      const game = initial.trim() ? new Chess(initial.trim()) : new Chess();
      setPosition({ fen: game.fen(), image: frame });
      setError('');
    } catch {
      setError('Invalid position. Enter a valid FEN or leave blank for a new game.');
    }
  }

  function confirm() {
    if (!position) return;
    try {
      const game = new Chess(position.fen);
      game.move(move.trim());
      setPosition({ fen: game.fen(), image: frame });
      setManual(undefined);
      setError('');
    } catch {
      setError('Illegal move. Check the side to move and enter a move such as e4 or e2e4.');
    }
  }

  return (
    <section className="my-4 space-y-3 rounded-xl border border-[#D4AF37]/40 bg-zinc-950 p-4 text-sm">
      <h2 className="font-semibold text-[#D4AF37]">Camera move coach</h2>
      {!position ? (
        <>
          <p>
            Keep the camera fixed directly overhead with your side at the bottom. Tap the top-left
            and bottom-right corners of the playing squares.
          </p>
          <div className="relative mx-auto max-w-sm">
            <img
              src={frame}
              alt="Captured board for alignment"
              className="w-full cursor-crosshair"
              onClick={(event) => {
                const rect = event.currentTarget.getBoundingClientRect();
                const point = {
                  x: (320 * (event.clientX - rect.left)) / rect.width,
                  y: (240 * (event.clientY - rect.top)) / rect.height,
                };
                setError('');
                if (
                  corners.length === 1 &&
                  (point.x - corners[0].x < 64 || point.y - corners[0].y < 64)
                ) {
                  setError('Tap the bottom-right corner or restart alignment.');
                  return;
                }
                setCorners(corners.length === 1 ? [corners[0], point] : [point]);
              }}
            />
            {corners.map((p, i) => (
              <span
                key={i}
                className="pointer-events-none absolute h-3 w-3 -translate-x-1/2 -translate-y-1/2 rounded-full border border-black bg-yellow-300"
                style={{ left: p.x / 3.2 + '%', top: p.y / 2.4 + '%' }}
              />
            ))}
          </div>
          <p>
            Start with all pieces in their original positions, or enter the current FEN. The camera
            tracks changes between photos.
          </p>
          <input
            className={field + ' w-full'}
            aria-label="Starting FEN"
            placeholder="Starting position (optional FEN)"
            value={initial}
            onChange={(e) => setInitial(e.target.value)}
          />
          <div className="flex flex-wrap gap-3">
            <button
              type="button"
              className={button}
              disabled={corners.length !== 2}
              onClick={start}
            >
              Analyze position
            </button>
            <button
              type="button"
              onClick={() =>
                setCorners([
                  { x: 0, y: 0 },
                  { x: 320, y: 240 },
                ])
              }
            >
              Use full frame
            </button>
            <button type="button" onClick={() => setCorners([])}>
              Restart alignment
            </button>
          </div>
        </>
      ) : (
        <>
          <p role="status" className="text-lg font-semibold text-[#D4AF37]">
            {changed ? 'Last confirmed position · ' + hint : hint}
          </p>
          {changed ? (
            <div className="space-y-2">
              <p>
                Confirm one move by {new Chess(position.fen).turn() === 'w' ? 'White' : 'Black'}.
                Correct or enter it if needed.
              </p>
              <div className="flex flex-wrap gap-2">
                <input
                  className={field}
                  aria-label="Last move"
                  placeholder="e4 or e2e4"
                  value={move}
                  onChange={(e) => setManual(e.target.value)}
                />
                <button type="button" className={button} disabled={!move.trim()} onClick={confirm}>
                  Confirm move
                </button>
                <button type="button" onClick={() => setPosition({ ...position, image: frame })}>
                  No move
                </button>
              </div>
            </div>
          ) : (
            <p>After each move, take your hand away and capture the board again.</p>
          )}
          {!changed && hint.startsWith('Analysis unavailable') && (
            <button type="button" className={button} onClick={() => setRetry((n) => n + 1)}>
              Retry analysis
            </button>
          )}
          <button
            type="button"
            className="underline"
            onClick={() => {
              setPosition(undefined);
              setCorners([]);
              setHint('');
              setManual(undefined);
              setError('');
            }}
          >
            Reset position
          </button>
        </>
      )}
      {error && (
        <p role="alert" className="text-red-300">
          {error}
        </p>
      )}
    </section>
  );
}
