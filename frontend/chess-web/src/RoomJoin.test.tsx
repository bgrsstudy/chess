import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import App from './App';

const { invoke, stop } = vi.hoisted(() => ({ invoke: vi.fn(), stop: vi.fn() }));
vi.mock('./lib/auth', () => ({
  useAuth: () => ({ user: { id: 'player1', email: 'player@example.test', role: 'Player' }, loading: false }),
}));
vi.mock('./components/PlayerPanel', () => ({ PlayerPanel: () => null }));
vi.mock('./components/ChessBoard', () => ({ ChessBoard: () => null }));
vi.mock('@microsoft/signalr', () => ({
  LogLevel: { Warning: 1 },
  HubConnectionBuilder: class {
    withUrl() { return this; }
    withAutomaticReconnect() { return this; }
    configureLogging() { return this; }
    build() {
      return { start: async () => {}, stop, invoke, on: vi.fn(), onclose: vi.fn(),
        onreconnecting: vi.fn(), onreconnected: vi.fn() };
    }
  },
}));

function dashboard() {
  return render(<MemoryRouter initialEntries={['/dashboard']}><App /></MemoryRouter>);
}

const key = 'chess_active_session:player1';
const room = JSON.stringify({ code: 'C4A0ECA8D2', preference: 'w' });
beforeEach(() => {
  const store = new Map([['chess_access_token', 'test']]);
  vi.stubGlobal('localStorage', {
    getItem: (k: string) => store.get(k) ?? null,
    setItem: (k: string, v: string) => store.set(k, v),
    removeItem: (k: string) => store.delete(k),
  });
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); vi.clearAllMocks(); });

it('does not autojoin another account’s room or a legacy shared room', () => {
  localStorage.setItem('chess_active_session', room);
  localStorage.setItem('chess_join_code', 'C4A0ECA8D2');
  localStorage.setItem('chess_active_session:player2', room);
  dashboard();
  expect(screen.getByPlaceholderText('Enter room code')).toHaveValue('');
  expect(screen.getByLabelText('Choose your color')).toBeEnabled();
  expect(localStorage.getItem('chess_active_session:player2')).toBe(room);
  expect(localStorage.getItem('chess_active_session')).toBeNull();
  expect(invoke).not.toHaveBeenCalled();
});

it('clears rejected sessions and allows a new room with the chosen color', async () => {
  const user = userEvent.setup();
  localStorage.setItem(key, room);
  invoke.mockRejectedValueOnce(new Error("Error invoking 'EnterGame'. HubException: Room is full."));
  dashboard();
  expect(await screen.findByText(/already has two players/)).toBeVisible();
  expect(screen.queryByText(/HubException/)).toBeNull();
  expect(screen.getByText('offline')).not.toBeVisible();
  expect(screen.getByPlaceholderText('Enter room code')).toHaveValue('');
  await waitFor(() => expect(localStorage.getItem(key)).toBeNull());
  expect(stop).toHaveBeenCalledOnce();
  await user.selectOptions(screen.getByLabelText('Choose your color'), 'b');
  invoke.mockImplementationOnce(async (_, code) => ({
    assignedColor: 'b', state: { roomCode: code, version: 0, gameStatus: 'Waiting', moveHistory: '' },
  }));
  await user.click(screen.getByRole('button', { name: 'New Room' }));
  await waitFor(() => expect(screen.getByText('connected')).toBeVisible());
  const saved = JSON.parse(localStorage.getItem(key)!);
  expect(saved.code).not.toBe('C4A0ECA8D2');
  expect(invoke).toHaveBeenLastCalledWith('EnterGame', saved.code, 'b');
});
