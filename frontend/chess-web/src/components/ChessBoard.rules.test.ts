import { Chess } from 'chess.js';
import { describe, expect, it } from 'vitest';

describe('Comprehensive chess rules verification', () => {
  it('supports all four pawn promotions (Q, R, B, N)', () => {
    for (const promo of ['q', 'r', 'b', 'n'] as const) {
      const game = new Chess('4k3/P7/8/8/8/8/8/4K3 w - - 0 1');
      const move = game.move({ from: 'a7', to: 'a8', promotion: promo });
      expect(move.promotion).toBe(promo);
      expect(game.get('a8')?.type).toBe(promo);
    }
  });

  it('supports en passant capture accurately', () => {
    const game = new Chess();
    game.move('e4');
    game.move('a6');
    game.move('e5');
    game.move('d5');
    const ep = game.move({ from: 'e5', to: 'd6' });
    expect(ep.flags).toContain('e');
    expect(game.get('d5')).toBeUndefined();
    expect(game.get('d6')?.color).toBe('w');
  });

  it('detects stalemate accurately', () => {
    const game = new Chess('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
    expect(game.isStalemate()).toBe(true);
    expect(game.isDraw()).toBe(true);
  });

  it('detects insufficient material draw accurately', () => {
    const game = new Chess('4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    expect(game.isInsufficientMaterial()).toBe(true);
    expect(game.isDraw()).toBe(true);
  });

  it('detects checkmate accurately (Fool’s Mate)', () => {
    const game = new Chess();
    game.move('f3');
    game.move('e5');
    game.move('g4');
    game.move('Qh4#');
    expect(game.isCheckmate()).toBe(true);
    expect(game.isGameOver()).toBe(true);
  });
});
