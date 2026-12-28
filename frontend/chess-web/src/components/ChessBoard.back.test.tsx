import { fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router-dom';
import { expect, it, vi } from 'vitest';
import { ChessBoard } from './ChessBoard';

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
