import { useEffect, useRef, useState } from 'react';
import { Link, Route, Routes, useNavigate } from 'react-router-dom';
import * as signalR from '@microsoft/signalr';
import { CameraAnalyzer } from './components/CameraAnalyzer';
import { ChessBoard } from './components/ChessBoard';
import { DeveloperAiPanel } from './components/DeveloperAiPanel';
import { formatRole, isOwnerRole } from './lib/api';
import { useAuth } from './lib/auth';

const API_BASE = import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:5000';

function Layout({ children }: { children: React.ReactNode }) {
  const { user, logout } = useAuth();
  return (
    <div className="min-h-screen flex flex-col bg-[#121212] text-[#F5F5F0]">
      <header className="border-b border-[#2A2A2A] bg-[#181818]/90 backdrop-blur">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 px-3 py-3 sm:px-6 sm:py-4">
          <Link to="/" className="flex items-center gap-2 text-lg font-semibold tracking-wider text-[#D4AF37]">
            <span aria-hidden="true">♔</span>
            <span>CHESS</span>
          </Link>
          <nav className="flex flex-wrap items-center gap-3 text-xs text-[#C8C8C0] sm:gap-4 sm:text-sm">
            <Link to="/" className="hover:text-[#D4AF37] transition-colors">Home</Link>
            <Link to="/dashboard" className="hover:text-[#D4AF37] transition-colors">Dashboard</Link>
            {user ? (
              <>
                <span className="text-xs text-[#D4AF37]">{user.displayName} ({formatRole(user.role)})</span>
                <button
                  type="button"
                  onClick={logout}
                  className="rounded border border-[#3A3A3A] px-3 py-1.5 text-xs hover:border-[#D4AF37]/60 hover:text-[#D4AF37]"
                >
                  Logout
                </button>
              </>
            ) : (
              <>
                <Link to="/login" className="hover:text-[#D4AF37] transition-colors">Login</Link>
                <Link
                  to="/register"
                  className="rounded border border-[#D4AF37]/60 px-3 py-1.5 text-[#D4AF37] hover:bg-[#D4AF37]/10 transition-colors"
                >
                  Register
                </Link>
              </>
            )}
          </nav>
        </div>
      </header>
      <main className="mx-auto w-full max-w-6xl flex-1 px-3 py-6 sm:px-6 sm:py-12">{children}</main>
      <footer className="border-t border-[#2A2A2A] py-6 text-center text-xs text-[#8A8A80]">
        CHESS — Online Multiplayer Chess
      </footer>
    </div>
  );
}

function HomePage() {
  const { user } = useAuth();
  return (
    <section className="mx-auto max-w-3xl text-center py-10">
      <p className="mb-3 text-xs font-medium uppercase tracking-[0.25em] text-[#D4AF37]">
        Online Multiplayer Chess
      </p>
      <h1 className="text-4xl font-bold tracking-tight sm:text-5xl">
        Classic strategy, built for modern play.
      </h1>
      <p className="mt-5 text-base text-[#A8A8A0] sm:text-lg">
        Real-time Human vs Human matches with strict server-side AI access controls and
        private developer-only analysis.
      </p>
      <div className="mt-8 flex flex-wrap justify-center gap-4">
        {user ? (
          <Link
            to="/dashboard"
            className="rounded bg-[#D4AF37] px-6 py-2.5 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] transition-colors"
          >
            Go to Dashboard
          </Link>
        ) : (
          <>
            <Link
              to="/register"
              className="rounded bg-[#D4AF37] px-6 py-2.5 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] transition-colors"
            >
              Get Started
            </Link>
            <Link
              to="/login"
              className="rounded border border-[#3A3A3A] px-6 py-2.5 text-sm font-semibold text-[#F5F5F0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37] transition-colors"
            >
              Sign In
            </Link>
          </>
        )}
      </div>
    </section>
  );
}

function LoginPage() {
  const { login } = useAuth();
  const navigate = useNavigate();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await login(email, password);
      navigate('/dashboard');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Login failed');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <section className="mx-auto max-w-md rounded-lg border border-[#2A2A2A] bg-[#181818] p-8">
      <h1 className="text-2xl font-semibold text-[#D4AF37]">Login</h1>
      <form onSubmit={handleSubmit} className="mt-6 space-y-4">
        <input
          type="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="Email"
          className="w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <input
          type="password"
          required
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          placeholder="Password"
          className="w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        {error && <p className="text-sm text-red-400">{error}</p>}
        <button
          type="submit"
          disabled={submitting}
          className="w-full rounded bg-[#D4AF37] py-2 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          {submitting ? 'Signing in...' : 'Sign In'}
        </button>
      </form>
    </section>
  );
}

function RegisterPage() {
  const { register } = useAuth();
  const navigate = useNavigate();
  const [displayName, setDisplayName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await register(email, password, displayName);
      navigate('/dashboard');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Registration failed');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <section className="mx-auto max-w-md rounded-lg border border-[#2A2A2A] bg-[#181818] p-8">
      <h1 className="text-2xl font-semibold text-[#D4AF37]">Register</h1>
      <form onSubmit={handleSubmit} className="mt-6 space-y-4">
        <input
          type="text"
          required
          value={displayName}
          onChange={(e) => setDisplayName(e.target.value)}
          placeholder="Display Name"
          className="w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <input
          type="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="Email"
          className="w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <input
          type="password"
          required
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          placeholder="Password"
          className="w-full rounded border border-[#2A2A2A] bg-[#121212] px-3 py-2 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        {error && <p className="text-sm text-red-400">{error}</p>}
        <button
          type="submit"
          disabled={submitting}
          className="w-full rounded bg-[#D4AF37] py-2 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          {submitting ? 'Creating account...' : 'Create Account'}
        </button>
      </form>
    </section>
  );
}

function DashboardPage() {
  const { user } = useAuth();
  const isOwner = isOwnerRole(user?.role);
  const [fen, setFen] = useState('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
  const [externalFen, setExternalFen] = useState<string | null>(null);
  const [roomId, setRoomId] = useState('demo-room');
  const [joinCode, setJoinCode] = useState('');
  const [gameMode, setGameMode] = useState<'ai' | 'friend' | 'random'>('friend');
  const [aiDifficulty, setAiDifficulty] = useState<'easy' | 'medium' | 'high' | 'insane'>('medium');
  const [playerColor, setPlayerColor] = useState<'w' | 'b'>('w');
  const [isCreator, setIsCreator] = useState(false);
  const [strategyLog, setStrategyLog] = useState<{ moveNo: number; mode: string; difficulty: string; fen: string }[]>([]);
  const [suggestedMove, setSuggestedMove] = useState<string | null>(null);
  const [suggestedEval, setSuggestedEval] = useState<string | null>(null);
  const [roomStatus, setRoomStatus] = useState<'connecting' | 'connected' | 'offline'>('connecting');
  const connectionRef = useRef<signalR.HubConnection | null>(null);

  useEffect(() => {
    const connection = new signalR.HubConnectionBuilder()
      .withUrl(`${API_BASE}/hubs/game`)
      .withAutomaticReconnect()
      .build();

    connection.on('MoveReceived', (remoteFen: string) => {
      setExternalFen(remoteFen);
      setFen(remoteFen);
      setSuggestedMove(null);
    });

    connection.on('ColorAssigned', (assigned: string) => {
      if (assigned === 'w' || assigned === 'b') {
        setPlayerColor(assigned);
      }
    });

    connection.on('MatchFound', (matchCode: string, assigned: string) => {
      setGameMode('random');
      setRoomId(matchCode);
      setJoinCode(matchCode);
      setExternalFen(null);
      setSuggestedMove(null);
      if (assigned === 'w' || assigned === 'b') {
        setPlayerColor(assigned);
      }
      setRoomStatus('connected');
    });

    connectionRef.current = connection;
    setRoomStatus('connecting');

    connection
      .start()
      .then(() => connection.invoke<string>('JoinRoomWithColor', roomId, playerColor, isCreator))
      .then((assigned) => {
        if (assigned === 'w' || assigned === 'b') {
          setPlayerColor(assigned);
        }
        setRoomStatus('connected');
      })
      .catch(() => setRoomStatus('offline'));

    return () => {
      connection.stop().catch(() => {});
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [roomId]);

  function handleJoinRoom(e: React.FormEvent) {
    e.preventDefault();
    const cleaned = joinCode.trim().toUpperCase();
    if (!cleaned) return;
    setIsCreator(false);
    setExternalFen(null);
    setRoomId(cleaned);
    setSuggestedMove(null);
  }

  function handleCreateRoom() {
    const code = Math.random().toString(36).slice(2, 8).toUpperCase();
    setIsCreator(true);
    setExternalFen(null);
    setRoomId(code);
    setJoinCode(code);
    setSuggestedMove(null);
  }

  function handleJoinRandom() {
    setGameMode('random');
    setIsCreator(false);
    setExternalFen(null);
    setSuggestedMove(null);
    if (connectionRef.current?.state === signalR.HubConnectionState.Connected) {
      connectionRef.current
        .invoke<string>('FindRandomMatch')
        .then((res) => {
          if (res === 'WAITING') {
            setJoinCode('WAITING...');
          }
        })
        .catch(() => setRoomStatus('offline'));
    } else {
      const code = `WAIT-${Math.random().toString(36).slice(2, 6).toUpperCase()}`;
      setRoomId(code);
      setJoinCode('CONNECTING...');
    }
  }

  function handleExportCsv() {
    const header = 'MoveNo,Mode,Difficulty,FEN\n';
    const rows = strategyLog
      .map((r) => `${r.moveNo},${r.mode},${r.difficulty},"${r.fen}"`)
      .join('\n');
    const blob = new Blob([header + rows], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `chess-strategies-${roomId}.csv`;
    link.click();
    URL.revokeObjectURL(url);
  }

  return (
    <section className="space-y-6">
      <div className="flex flex-wrap items-center gap-2 rounded-lg border border-[#2A2A2A] bg-[#181818] p-4">
        <button
          type="button"
          onClick={() => setGameMode('ai')}
          className={`rounded px-3 py-1.5 text-xs font-semibold ${gameMode === 'ai' ? 'bg-[#D4AF37] text-[#121212]' : 'border border-[#3A3A3A] text-[#C8C8C0] hover:border-[#D4AF37]/60'}`}
        >
          Human vs AI
        </button>
        <button
          type="button"
          onClick={() => setGameMode('friend')}
          className={`rounded px-3 py-1.5 text-xs font-semibold ${gameMode === 'friend' ? 'bg-[#D4AF37] text-[#121212]' : 'border border-[#3A3A3A] text-[#C8C8C0] hover:border-[#D4AF37]/60'}`}
        >
          Human vs Friend
        </button>
        <button
          type="button"
          onClick={handleJoinRandom}
          className={`rounded px-3 py-1.5 text-xs font-semibold ${gameMode === 'random' ? 'bg-[#D4AF37] text-[#121212]' : 'border border-[#3A3A3A] text-[#C8C8C0] hover:border-[#D4AF37]/60'}`}
        >
          Human vs Random
        </button>
        {gameMode === 'ai' && (
          <select
            aria-label="AI Difficulty"
            value={aiDifficulty}
            onChange={(e) => setAiDifficulty(e.target.value as 'easy' | 'medium' | 'high' | 'insane')}
            className="rounded border border-[#D4AF37]/60 bg-[#121212] px-2.5 py-1.5 text-xs text-[#D4AF37] focus:outline-none"
          >
            <option value="easy">Easy (~30% win)</option>
            <option value="medium">Medium (~55% win)</option>
            <option value="high">High (~80% win)</option>
            <option value="insane">Insane (~95%+ win)</option>
          </select>
        )}
        {isOwner && (
          <button
            type="button"
            onClick={handleExportCsv}
            className="ml-auto rounded border border-[#D4AF37]/50 px-3 py-1.5 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
          >
            Export Strategies (CSV)
          </button>
        )}
      </div>

      <div className="flex flex-wrap items-center justify-between gap-4 rounded-lg border border-[#2A2A2A] bg-[#181818] p-6">
        <div>
          <h1 className="text-2xl font-semibold text-[#D4AF37]">Dashboard</h1>
          {user ? (
            <p className="mt-1 text-sm text-[#A8A8A0]">
              Signed in as <span className="text-[#F5F5F0]">{user.email}</span> — Role:{' '}
              <span className="text-[#D4AF37]">{formatRole(user.role)}</span>
            </p>
          ) : (
            <p className="mt-1 text-sm text-[#A8A8A0]">
              Sign in to view your matches, ratings, and practice modes.
            </p>
          )}
        </div>

        <form onSubmit={handleJoinRoom} className="flex flex-wrap items-center gap-2">
          <span className="text-xs text-[#A8A8A0]">
            Room: <strong className="text-[#D4AF37]">{roomId}</strong>
          </span>
          <span
            className={`rounded px-2 py-0.5 text-[10px] uppercase tracking-wider ${
              roomStatus === 'connected'
                ? 'bg-emerald-900/50 text-emerald-300'
                : roomStatus === 'connecting'
                  ? 'bg-yellow-900/50 text-yellow-300'
                  : 'bg-red-900/50 text-red-300'
            }`}
          >
            {roomStatus}
          </span>
          <select
            aria-label="Choose your color"
            value={playerColor}
            disabled={!isCreator && roomStatus === 'connected'}
            onChange={(e) => setPlayerColor(e.target.value as 'w' | 'b')}
            className="rounded border border-[#2A2A2A] bg-[#121212] px-2 py-1.5 text-xs text-[#F5F5F0] focus:border-[#D4AF37] focus:outline-none disabled:opacity-50"
          >
            <option value="w">White</option>
            <option value="b">Black</option>
          </select>
          <input
            type="text"
            value={joinCode}
            onChange={(e) => setJoinCode(e.target.value)}
            placeholder="Enter room code"
            className="w-36 rounded border border-[#2A2A2A] bg-[#121212] px-2.5 py-1.5 text-xs focus:border-[#D4AF37] focus:outline-none"
          />
          <button
            type="submit"
            className="rounded border border-[#D4AF37]/60 px-3 py-1.5 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
          >
            Join Room
          </button>
          <button
            type="button"
            onClick={handleCreateRoom}
            className="rounded bg-[#D4AF37] px-3 py-1.5 text-xs font-medium text-[#121212] hover:bg-[#E0BE52]"
          >
            New Room
          </button>
        </form>
      </div>

      <div className="grid gap-6 lg:grid-cols-2">
        <ChessBoard
          key={roomId}
          roomId={roomId}
          externalFen={externalFen}
          flipped={playerColor === 'b'}
          lockedColor={roomStatus === 'connected' ? playerColor : null}
          whiteName={playerColor === 'w' ? (user?.displayName ?? 'White') : 'White'}
          blackName={playerColor === 'b' ? (user?.displayName ?? 'Black') : 'Black'}
          onFenChange={(nextFen) => {
            setFen(nextFen);
            setSuggestedMove(null);
            setStrategyLog((prev) => [
              ...prev,
              { moveNo: prev.length + 1, mode: gameMode, difficulty: aiDifficulty, fen: nextFen },
            ]);
            if (connectionRef.current?.state === signalR.HubConnectionState.Connected) {
              connectionRef.current.invoke('BroadcastMove', roomId, nextFen).catch(() => {});
            }
          }}
          showAutoControls={isOwner}
          playVsAi={gameMode === 'ai'}
          suggestedMove={isOwner ? suggestedMove : null}
          suggestedEval={isOwner ? suggestedEval : null}
        />
        {isOwner && (
          <DeveloperAiPanel
            roomId={roomId}
            fen={fen}
            onBestMoveSuggested={(move, ev) => {
              setSuggestedMove(move);
              setSuggestedEval(ev ?? null);
            }}
          />
        )}
      </div>
    </section>
  );
}

function CameraPage() {
  const { user } = useAuth();
  const [roomCode, setRoomCode] = useState('CAM1');
  const [remoteFrame, setRemoteFrame] = useState<string | null>(null);
  const [status, setStatus] = useState<'connecting' | 'connected' | 'offline'>('connecting');
  const connRef = useRef<signalR.HubConnection | null>(null);

  useEffect(() => {
    if (!isOwnerRole(user?.role)) return;
    const token = localStorage.getItem('chess_access_token') ?? '';
    const connection = new signalR.HubConnectionBuilder()
      .withUrl(`${API_BASE}/hubs/game`, { accessTokenFactory: () => token })
      .withAutomaticReconnect()
      .build();

    connection.on('CameraFrameReceived', (dataUrl: string) => {
      setRemoteFrame(dataUrl);
    });

    connRef.current = connection;
    setStatus('connecting');
    connection
      .start()
      .then(() => connection.invoke('JoinRoom', roomCode))
      .then(() => setStatus('connected'))
      .catch(() => setStatus('offline'));

    return () => {
      connection.stop().catch(() => {});
    };
  }, [roomCode, user?.role]);

  if (!isOwnerRole(user?.role)) {
    return (
      <section className="mx-auto max-w-md rounded-lg border border-[#2A2A2A] bg-[#181818] p-8 text-center">
        <h1 className="text-xl font-semibold text-[#D4AF37]">OWNER Only</h1>
        <p className="mt-2 text-sm text-[#A8A8A0]">
          Camera board analysis is restricted to the authenticated Owner account.
        </p>
        <Link to="/dashboard" className="mt-4 inline-block text-sm text-[#D4AF37] underline">
          Back to Dashboard
        </Link>
      </section>
    );
  }

  return (
    <section className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-2xl font-semibold text-[#D4AF37]">Offline Camera Analyzer</h1>
        <div className="flex items-center gap-2">
          <input
            type="text"
            value={roomCode}
            onChange={(e) => setRoomCode(e.target.value.toUpperCase())}
            placeholder="Pair code"
            className="w-28 rounded border border-[#2A2A2A] bg-[#121212] px-2.5 py-1 text-xs focus:border-[#D4AF37] focus:outline-none"
          />
          <span
            className={`rounded px-2 py-0.5 text-[10px] uppercase ${
              status === 'connected'
                ? 'bg-emerald-900/50 text-emerald-300'
                : status === 'connecting'
                  ? 'bg-yellow-900/50 text-yellow-300'
                  : 'bg-red-900/50 text-red-300'
            }`}
          >
            {status}
          </span>
          <Link
            to="/dashboard"
            className="rounded border border-[#3A3A3A] px-3 py-1.5 text-xs text-[#C8C8C0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37]"
          >
            ← Back
          </Link>
        </div>
      </div>
      <CameraAnalyzer
        fullPage
        remoteFrame={remoteFrame}
        onSnapshot={(dataUrl) => {
          if (connRef.current?.state === signalR.HubConnectionState.Connected) {
            connRef.current.invoke('SendCameraFrame', roomCode, dataUrl).catch(() => {});
          }
        }}
      />
    </section>
  );
}

function NotFoundPage() {
  return (
    <section className="mx-auto max-w-md py-16 text-center">
      <p className="text-sm font-medium uppercase tracking-[0.2em] text-[#D4AF37]">404</p>
      <h1 className="mt-2 text-3xl font-bold">Page Not Found</h1>
      <p className="mt-3 text-sm text-[#A8A8A0]">
        The requested square does not exist on this board.
      </p>
      <Link
        to="/"
        className="mt-6 inline-block rounded border border-[#D4AF37]/60 px-5 py-2 text-sm text-[#D4AF37] hover:bg-[#D4AF37]/10 transition-colors"
      >
        Return Home
      </Link>
    </section>
  );
}

export default function App() {
  return (
    <Layout>
      <Routes>
        <Route path="/" element={<HomePage />} />
        <Route path="/login" element={<LoginPage />} />
        <Route path="/register" element={<RegisterPage />} />
        <Route path="/dashboard" element={<DashboardPage />} />
        <Route path="/camera" element={<CameraPage />} />
        <Route path="*" element={<NotFoundPage />} />
      </Routes>
    </Layout>
  );
}
