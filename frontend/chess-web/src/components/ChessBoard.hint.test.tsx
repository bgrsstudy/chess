import { render, screen } from '@testing-library/react';
import { expect, it } from 'vitest';
import { ChessBoard } from './ChessBoard';

it('points from source to destination on either orientation and rejects an illegal hint', () => {
  const { rerender } = render(<ChessBoard suggestedMove="e2e4" />);
  const arrow = () => screen.getByRole('img', { name: 'Suggested move from e2 to e4' });
  expect(arrow().querySelector('g[transform]')).toHaveAttribute('transform', 'translate(450 650) rotate(-90)');
  rerender(<ChessBoard suggestedMove="e2e4" flipped />);
  expect(arrow().querySelector('g[transform]')).toHaveAttribute('transform', 'translate(350 150) rotate(90)');
  rerender(<ChessBoard suggestedMove="e7e5" />);
  expect(screen.queryByRole('img', { name: /Suggested move/ })).toBeNull();
});
