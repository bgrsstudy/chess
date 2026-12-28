const API_BASE = import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:5000';

export type UserRole = 'Player' | 'Owner' | 0 | 1;

export function formatRole(role: UserRole): 'Player' | 'Owner' {
  return role === 'Owner' || role === 1 ? 'Owner' : 'Player';
}

export function isOwnerRole(role?: UserRole): boolean {
  return role === 'Owner' || role === 1;
}

export interface AuthUser {
  id: string;
  email: string;
  displayName: string;
  role: UserRole;
  isEmailVerified: boolean;
  canUseAssistant?: boolean;
}

export interface AuthResponse {
  token: string;
  user: AuthUser;
}

export interface StockfishAnalysis {
  fen: string;
  bestMove: string;
  alternativeMoves: string[];
  evaluation: string;
  tacticalSummary: string;
}

export interface NemotronExplanation {
  fen: string;
  explanation: string;
}

const TOKEN_KEY = 'chess_access_token';

export function getStoredToken(): string | null {
  try {
    return typeof localStorage !== 'undefined' && typeof localStorage.getItem === 'function'
      ? localStorage.getItem(TOKEN_KEY)
      : null;
  } catch {
    return null;
  }
}

export function setStoredToken(token: string | null): void {
  try {
    if (typeof localStorage === 'undefined' || typeof localStorage.setItem !== 'function') return;
    if (token) localStorage.setItem(TOKEN_KEY, token);
    else localStorage.removeItem(TOKEN_KEY);
  } catch {
    // ignore storage errors in restricted environments
  }
}

async function request<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token = getStoredToken();
  const headers = new Headers(options.headers);
  headers.set('Content-Type', 'application/json');
  if (token) headers.set('Authorization', `Bearer ${token}`);

  const response = await fetch(`${API_BASE}${path}`, { ...options, headers });
  if (!response.ok) {
    const body = await response.json().catch(() => ({}));
    throw new Error(body.error ?? `Request failed (${response.status})`);
  }
  return response.json() as Promise<T>;
}

export const api = {
  async player() {
    const [profile, games, leaders] = await Promise.all([
      request<{ displayName: string; rank: string; worldRank: number; gamesPlayed: number; gamesWon: number; computerGamesWon: number; coins: number; dailyClaimed: boolean }>('/api/profile'),
      request<{ code: string; color: string; gameStatus: string; turn: string; online: boolean; moveHistory: string }[]>('/api/player/games'),
      request<{ id: string; displayName: string; gamesWon: number }[]>('/api/leaderboard'),
    ]);
    return {profile, games, leaders};
  },
  claim() {
    return request('/api/rewards/claim', {method: 'POST'});
  },
  practice(moves: string[], difficulty: string) {
    return request('/api/player/games/practice', {
      method: 'POST', body: JSON.stringify({id: crypto.randomUUID(), moves, difficulty}),
    });
  },
  register(email: string, password: string, displayName: string) {
    return request<AuthResponse>('/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({ email, password, displayName }),
    });
  },
  login(email: string, password: string) {
    return request<AuthResponse>('/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email, password }),
    });
  },
  me() {
    return request<AuthUser>('/api/auth/me');
  },
  analyze(roomId: string, mode: number, fen: string) {
    return request<StockfishAnalysis>(`/api/games/${roomId}/ai/analyze`, {
      method: 'POST',
      body: JSON.stringify({ mode, fen }),
    });
  },
  explain(roomId: string, mode: number, fen: string, question?: string) {
    return request<NemotronExplanation>(`/api/games/${roomId}/ai/explain`, {
      method: 'POST',
      body: JSON.stringify({ mode, fen, question }),
    });
  },
};
