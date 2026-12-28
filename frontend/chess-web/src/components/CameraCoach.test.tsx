import { fireEvent, render, screen, cleanup } from '@testing-library/react';
import { Chess } from 'chess.js';
import { afterEach, expect, it, vi } from 'vitest';
import { CameraCoach } from './CameraCoach';
import { detectMove } from './cameraMoves';
import { api } from '../lib/api';

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

it('detects a pawn move from either orientation and rejects a covered board', () => {
  const before = new Uint8ClampedArray(320 * 240 * 4);
  const corners = [
    { x: 0, y: 0 },
    { x: 320, y: 240 },
  ];
  for (const flipped of [true, false]) {
    const after = before.slice();
    for (const square of [52, 36]) {
      const n = flipped ? 63 - square : square;
      for (let y = 0; y < 30; y++) {
        const start = ((Math.floor(n / 8) * 30 + y) * 320 + (n % 8) * 40) * 4;
        after.fill(180, start, start + 160);
      }
    }
    expect(detectMove(new Chess().fen(), before, after, corners, flipped)).toBe('e4');
    expect(detectMove(new Chess().fen(), before, after.fill(120), corners, flipped)).toBe('');
  }
});

it('analyzes only after alignment and shows a legal engine move', async () => {
  const fen = new Chess().fen();
  const analyze = vi
    .spyOn(api, 'analyze')
    .mockResolvedValue({
      fen,
      bestMove: 'e2e4',
      evaluation: '',
      tacticalSummary: 'Stockfish',
      alternativeMoves: [],
    });
  render(<CameraCoach frame="test.jpg" side="w" />);
  expect(screen.getByText('Analyze position')).toBeDisabled();
  fireEvent.click(screen.getByText('Use full frame'));
  fireEvent.click(screen.getByText('Analyze position'));
  expect(await screen.findByText(/e2 → e4/)).toBeVisible();
  expect(analyze).toHaveBeenCalledWith('camera', 2, fen);
});

it('waits for White then analyzes the confirmed move for Black', async () => {
  const game = new Chess();
  game.move('e4');
  const analyze = vi
    .spyOn(api, 'analyze')
    .mockResolvedValue({
      fen: game.fen(),
      bestMove: 'e7e5',
      evaluation: '',
      tacticalSummary: 'Stockfish',
      alternativeMoves: [],
    });
  const view = render(<CameraCoach frame="first.jpg" side="b" />);
  fireEvent.click(screen.getByText('Use full frame'));
  fireEvent.click(screen.getByText('Analyze position'));
  expect(analyze).not.toHaveBeenCalled();
  view.rerender(<CameraCoach frame="second.jpg" side="b" />);
  fireEvent.change(screen.getByLabelText('Last move'), { target: { value: 'e4' } });
  fireEvent.click(screen.getByText('Confirm move'));
  expect(await screen.findByText(/e7 → e5/)).toBeVisible();
  expect(analyze).toHaveBeenCalledWith('camera', 2, game.fen());
});
