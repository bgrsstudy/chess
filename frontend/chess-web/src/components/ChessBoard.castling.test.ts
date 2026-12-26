import { Chess } from 'chess.js';
import { describe, expect, it } from 'vitest';

describe('Castling audit (FIDE rules via chess.js)', () => {
  it('allows White Kingside (O-O) and moves both King and Rook atomically', () => {
    const game = new Chess('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    const legal = game.moves({ square: 'e1', verbose: true });
    const castle = legal.find((m) => m.flags.includes('k'));
    expect(castle?.to).toBe('g1');

    const move = game.move({ from: 'e1', to: 'g1' });
    expect(move.san).toBe('O-O');
    expect(game.get('g1')?.type).toBe('k');
    expect(game.get('f1')?.type).toBe('r');
  });

  it('allows White Queenside (O-O-O) and moves both King and Rook atomically', () => {
    const game = new Chess('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    const legal = game.moves({ square: 'e1', verbose: true });
    const castle = legal.find((m) => m.flags.includes('q'));
    expect(castle?.to).toBe('c1');

    const move = game.move({ from: 'e1', to: 'c1' });
    expect(move.san).toBe('O-O-O');
    expect(game.get('c1')?.type).toBe('k');
    expect(game.get('d1')?.type).toBe('r');
  });

  it('allows Black Kingside (O-O) and Queenside (O-O-O)', () => {
    const g1 = new Chess('r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1');
    expect(g1.move({ from: 'e8', to: 'g8' }).san).toBe('O-O');
    expect(g1.get('g8')?.type).toBe('k');
    expect(g1.get('f8')?.type).toBe('r');

    const g2 = new Chess('r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1');
    expect(g2.move({ from: 'e8', to: 'c8' }).san).toBe('O-O-O');
    expect(g2.get('c8')?.type).toBe('k');
    expect(g2.get('d8')?.type).toBe('r');
  });

  it('blocks castling when blocked, in check, crossing attack, or rights lost', () => {
    // Blocked by bishop on f1
    const blocked = new Chess('r3k2r/8/8/8/8/8/8/R3KB1R w KQkq - 0 1');
    expect(blocked.moves({ square: 'e1', verbose: true }).some((m) => m.flags.includes('k'))).toBe(false);

    // King currently in check by rook on e8
    const inCheck = new Chess('k3r2r/8/8/8/8/8/8/R3K2R w KQ - 0 1');
    expect(inCheck.moves({ square: 'e1', verbose: true }).some((m) => m.flags.includes('k') || m.flags.includes('q'))).toBe(false);

    // King crossing attacked square f1
    const crossing = new Chess('k4r2/8/8/8/8/8/8/R3K2R w KQ - 0 1');
    expect(crossing.moves({ square: 'e1', verbose: true }).some((m) => m.flags.includes('k'))).toBe(false);

    // Rights lost after King moved and returned
    const movedKing = new Chess('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    movedKing.move({ from: 'e1', to: 'e2' });
    movedKing.move({ from: 'e8', to: 'e7' });
    movedKing.move({ from: 'e2', to: 'e1' });
    movedKing.move({ from: 'e7', to: 'e8' });
    expect(movedKing.moves({ square: 'e1', verbose: true }).some((m) => m.flags.includes('k') || m.flags.includes('q'))).toBe(false);
  });
});
