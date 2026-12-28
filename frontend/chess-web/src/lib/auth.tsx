import { createContext, useContext, useEffect, useState } from 'react';
import { api, type AuthUser, getStoredToken, setStoredToken } from './api';

const USER_KEY = 'chess_auth_user';

function getStoredUser(): AuthUser | null {
  try {
    if (typeof localStorage === 'undefined' || typeof localStorage.getItem !== 'function') return null;
    const raw = localStorage.getItem(USER_KEY);
    return raw ? { ...JSON.parse(raw), canUseAssistant: false } : null;
  } catch {
    return null;
  }
}

function setStoredUser(user: AuthUser | null): void {
  try {
    if (typeof localStorage === 'undefined' || typeof localStorage.setItem !== 'function') return;
    if (user) localStorage.setItem(USER_KEY, JSON.stringify(user));
    else localStorage.removeItem(USER_KEY);
  } catch {
    // ignore storage errors
  }
}

interface AuthContextValue {
  user: AuthUser | null;
  loading: boolean;
  login: (email: string, password: string) => Promise<void>;
  register: (email: string, password: string, displayName: string) => Promise<void>;
  logout: () => void;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<AuthUser | null>(() => getStoredUser());
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const token = getStoredToken();
    if (!token) {
      setStoredUser(null);
      setUser(null);
      setLoading(false);
      return;
    }
    api
      .me()
      .then((freshUser) => {
        setStoredUser(freshUser);
        setUser(freshUser);
      })
      .catch((err) => {
        // Only log out on explicit 401; keep session alive across temporary network / cold-start errors.
        const msg = err instanceof Error ? err.message : '';
        if (msg.includes('401')) {
          setStoredToken(null);
          setStoredUser(null);
          setUser(null);
        }
      })
      .finally(() => setLoading(false));
  }, []);

  async function login(email: string, password: string) {
    const res = await api.login(email, password);
    setStoredToken(res.token);
    setStoredUser(res.user);
    setUser(res.user);
  }

  async function register(email: string, password: string, displayName: string) {
    const res = await api.register(email, password, displayName);
    setStoredToken(res.token);
    setStoredUser(res.user);
    setUser(res.user);
  }

  function logout() {
    setStoredToken(null);
    setStoredUser(null);
    setUser(null);
  }

  return (
    <AuthContext.Provider value={{ user, loading, login, register, logout }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider');
  return ctx;
}
