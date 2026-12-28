import { Chess } from 'chess.js';

export type Point = { x: number; y: number };

// Compare the middle of each square in two aligned 320 x 240 frames.
export function detectMove(
  fen: string,
  before: Uint8ClampedArray,
  after: Uint8ClampedArray,
  [a, b]: Point[],
  flipped: boolean,
) {
  const changes = Array.from({ length: 64 }, (_, i) => {
    let diff = 0;
    for (let u = 1; u < 10; u++)
      for (let v = 1; v < 10; v++) {
        const x = Math.floor(a.x + (((i % 8) + u / 10) * (b.x - a.x)) / 8);
        const y = Math.floor(a.y + ((Math.floor(i / 8) + v / 10) * (b.y - a.y)) / 8);
        const offset = (320 * y + x) * 4;
        for (let c = 0; c < 3; c++) diff += Math.abs(before[offset + c] - after[offset + c]);
      }
    const n = flipped ? 63 - i : i;
    return { square: 'abcdefgh'[n % 8] + (8 - Math.floor(n / 8)), diff: diff / 243 };
  }).sort((x, y) => y.diff - x.diff);
  if (changes[1].diff < 6 || changes[1].diff < changes[2].diff * 1.4) return '';
  const squares = changes.slice(0, 2).map((x) => x.square);
  const moves = new Chess(fen)
    .moves({ verbose: true })
    .filter((m) => squares.includes(m.from) && squares.includes(m.to));
  return moves.length === 1 ? moves[0].san : '';
}
