import { fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router-dom';
import { expect, it, vi } from 'vitest';
import { ChessBoard } from './ChessBoard';
import { Chess } from 'chess.js';

it('lets Black request a fresh room after c4 without submitting a move', async () => {
  const game = new Chess();
  game.move('c4');
  const reset = vi.fn();
  const submit = vi.fn();
  const router = createMemoryRouter([{ path: '/', element:
    <ChessBoard roomId="test-black" flipped lockedColor="b" externalFen={game.fen()}
      onlineHistory="c4" onlineStatus="InProgress" onSubmit={submit} onOnlineReset={reset} />
  }]);
  const view = render(<RouterProvider router={router} />);
  expect(await screen.findByText(/Black.*Your turn/)).toBeVisible();
  fireEvent.click(screen.getByRole('button', { name: 'Reset' }));
  expect(reset).toHaveBeenCalledOnce();
  expect(submit).not.toHaveBeenCalled();
  view.unmount();
});

it('asks on Back and submits an online resignation only on Yes', async () => {
  const submit = vi.fn();
  const router = createMemoryRouter([
    { path: '/', element: <p>Lobby</p> },
    { path: '/game', element: <ChessBoard onSubmit={submit} onlineStatus="InProgress" /> },
  ], { initialEntries: ['/', '/game'] });
  render(<RouterProvider router={router} />);
  await router.navigate(-1);
  fireEvent.click(await screen.findByText('No'));
  expect(submit).not.toHaveBeenCalled();
  expect(router.state.location.pathname).toBe('/game');
  await router.navigate(-1);
  fireEvent.click(await screen.findByText('Yes'));
  expect(submit).toHaveBeenCalledTimes(1);
  expect(submit).toHaveBeenCalledWith('resign');
});
