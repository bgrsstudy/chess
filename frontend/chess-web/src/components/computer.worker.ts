import { Chess } from 'chess.js';
let deadline = Infinity;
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
  extensions: number,
): number {
  if (performance.now() >= deadline) throw new Error("timeout");
  if (depth === 0 && extensions > 0 && game.isCheck()) {
    depth++;
    extensions--;
  }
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
      const evalScore = minimax(game, depth - 1, alpha, beta, false, extensions);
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
      const evalScore = minimax(game, depth - 1, alpha, beta, true, extensions);
      game.undo();
      if (evalScore < minEval) minEval = evalScore;
      if (evalScore < beta) beta = evalScore;
      if (beta <= alpha) break;
    }
    return minEval;
  }
}

function chooseAutoMove(game: Chess, depth: number, extensions: number) {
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
    const score = minimax(game, depth - 1, isMaximizing ? bestScore : -Infinity,
      isMaximizing ? Infinity : bestScore, !isMaximizing, extensions);
    game.undo();

    if (isMaximizing ? score > bestScore : score < bestScore) {
      bestScore = score;
      bestMove = move;
    }
  }
  return bestMove;
}


self.onmessage = ({ data: { fen, difficulty } }: MessageEvent<{
  fen: string; difficulty: 'easy' | 'medium' | 'hard' | 'insane' | 'unbeatable';
}>) => {
  const game = new Chess(fen);
  const moves = game.moves({ verbose: true });
  let best = moves[Math.floor(Math.random() * moves.length)];
  if (difficulty === 'easy' && (game.moveNumber() <= 10 || Math.random() < 0.75)) {
    const quiet = moves.filter(m => !m.captured && !m.promotion && m.piece !== 'q' && !/[+#]/.test(m.san));
    if (quiet.length) best = quiet[Math.floor(Math.random() * quiet.length)];
  }
  deadline = performance.now() + { easy: 0, medium: 420, hard: 950, insane: 1800, unbeatable: 4000 }[difficulty];
  for (let depth = 1; depth <= { easy: 0, medium: 1, hard: 3, insane: 5, unbeatable: 7 }[difficulty] && performance.now() < deadline; depth++) {
    try {
      best = chooseAutoMove(game, depth, difficulty === 'unbeatable' ? 2 : 0) ?? best;
      if (best?.san.endsWith('#')) break;
    } catch (error) {
      if (!(error instanceof Error && error.message === 'timeout')) throw error;
      break;
    }
  }
  self.postMessage(best ? { from: best.from, to: best.to } : null);
};
