import { Arena, Clocks, type Times } from './components/Arena';
import { PlayerPanel } from './components/PlayerPanel';
import { api } from './lib/api';
import { useEffect, useRef, useState } from 'react';
import { Link, Route, Routes, useNavigate } from 'react-router-dom';
import * as signalR from '@microsoft/signalr';
import { CameraAnalyzer } from './components/CameraAnalyzer';
import { ChessBoard } from './components/ChessBoard';
import { DeveloperAiPanel } from './components/DeveloperAiPanel';
import { UpdateManagementPanel } from './components/UpdateManagementPanel';
import { getStoredToken, formatRole, isOwnerRole } from './lib/api';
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
                <details className="relative">
                  <summary className="cursor-pointer list-none rounded border border-[#3A3A3A] px-3 py-1.5 text-xs hover:border-[#D4AF37]/60 hover:text-[#D4AF37]">
                    Settings
                  </summary>
                  <div className="absolute right-0 z-50 mt-2 w-40 rounded border border-[#3A3A3A] bg-[#181818] p-2 shadow-xl">
                    <button
                      type="button"
                      onClick={logout}
                      className="w-full rounded border border-red-500/40 px-3 py-1.5 text-left text-xs text-red-300 hover:bg-red-950/40"
                    >
                      Logout
                    </button>
                  </div>
                </details>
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
            <a
              href="https://chess-w6ys.onrender.com/chess-80ea29f402.apk"
              download="Chess-Android.apk"
              className="inline-flex min-h-11 items-center gap-2 rounded-lg bg-[#D4AF37] px-3 font-semibold text-[#121212] transition-colors hover:bg-[#E8C85C] focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[#D4AF37]"
            >
              <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4" />
              </svg>
              Download Android APK (test build)
            </a>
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

function SocialAuthButtons({ onSelect }: { onSelect: (provider: string) => void }) {
  return (
    <div className="mt-5 space-y-2.5">
      <div className="flex items-center gap-3 text-[10px] font-semibold uppercase tracking-widest text-[#707078]">
        <span className="h-px flex-1 bg-[#2E2E32]" />
        <span>Or continue with</span>
        <span className="h-px flex-1 bg-[#2E2E32]" />
      </div>
      <button
        type="button"
        onClick={() => onSelect('Google')}
        className="flex w-full items-center justify-center gap-2.5 rounded-lg border border-[#3A3A40] bg-[#1F1F23] py-2.5 text-sm font-medium text-[#F5F5F0] transition hover:border-[#D4AF37]/60"
      >
        <span className="inline-flex h-5 w-5 items-center justify-center rounded bg-white text-xs font-black text-[#EA4335]">G</span>
        Continue with Google
      </button>
      <button
        type="button"
        onClick={() => onSelect('Facebook')}
        className="flex w-full items-center justify-center gap-2.5 rounded-lg border border-[#3A3A40] bg-[#1F1F23] py-2.5 text-sm font-medium text-[#F5F5F0] transition hover:border-[#D4AF37]/60"
      >
        <span className="inline-flex h-5 w-5 items-center justify-center rounded bg-[#1877F2] text-xs font-black text-white">f</span>
        Continue with Facebook
      </button>
    </div>
  );
}

function LoginPage() {
  const { login } = useAuth();
  const navigate = useNavigate();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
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
    <section className="mx-auto max-w-md rounded-2xl border border-[#D4AF37]/30 bg-[#18181B] p-8 shadow-2xl">
      <div className="text-center">
        <p className="text-4xl text-[#D4AF37]" aria-hidden="true">♔</p>
        <h1 className="mt-2 text-2xl font-bold tracking-wider text-[#D4AF37]">CHESS ACADEMY</h1>
        <p className="mt-1 text-xs text-[#A8A8A0]">Welcome back! Sign in to continue.</p>
      </div>
      <div className="mt-5 grid grid-cols-2 rounded-lg border border-[#2D2D32] bg-[#101012] p-1 text-xs font-semibold">
        <span className="rounded-md bg-[#D4AF37] py-2 text-center text-[#121212]">Sign In</span>
        <Link to="/register" className="rounded-md py-2 text-center text-[#C8C8C0] hover:text-[#D4AF37]">Sign Up</Link>
      </div>
      <form onSubmit={handleSubmit} className="mt-5 space-y-4">
        <input
          type="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="Email Address"
          className="w-full rounded-lg border border-[#323236] bg-[#101012] px-3 py-2.5 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <div className="relative">
          <input
            type={showPassword ? 'text' : 'password'}
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="Password"
            className="w-full rounded-lg border border-[#323236] bg-[#101012] px-3 py-2.5 pr-14 text-sm focus:border-[#D4AF37] focus:outline-none"
          />
          <button
            type="button"
            onClick={() => setShowPassword((v) => !v)}
            className="absolute right-3 top-1/2 -translate-y-1/2 text-xs text-[#D4AF37]"
          >
            {showPassword ? 'Hide' : 'Show'}
          </button>
        </div>
        {error && <p className="rounded-lg border border-red-500/40 bg-red-950/50 px-3 py-2 text-center text-xs text-red-300">{error}</p>}
        <button
          type="submit"
          disabled={submitting}
          className="w-full rounded-lg bg-[#D4AF37] py-2.5 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          {submitting ? 'Signing in...' : 'Sign In'}
        </button>
      </form>
      <SocialAuthButtons onSelect={(p) => setError(`${p} sign-in requires OAuth setup. Please use Email & Password for now.`)} />
    </section>
  );
}

function RegisterPage() {
  const { register } = useAuth();
  const navigate = useNavigate();
  const [displayName, setDisplayName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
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
    <section className="mx-auto max-w-md rounded-2xl border border-[#D4AF37]/30 bg-[#18181B] p-8 shadow-2xl">
      <div className="text-center">
        <p className="text-4xl text-[#D4AF37]" aria-hidden="true">♔</p>
        <h1 className="mt-2 text-2xl font-bold tracking-wider text-[#D4AF37]">CHESS ACADEMY</h1>
        <p className="mt-1 text-xs text-[#A8A8A0]">Create your account and start playing.</p>
      </div>
      <div className="mt-5 grid grid-cols-2 rounded-lg border border-[#2D2D32] bg-[#101012] p-1 text-xs font-semibold">
        <Link to="/login" className="rounded-md py-2 text-center text-[#C8C8C0] hover:text-[#D4AF37]">Sign In</Link>
        <span className="rounded-md bg-[#D4AF37] py-2 text-center text-[#121212]">Sign Up</span>
      </div>
      <form onSubmit={handleSubmit} className="mt-5 space-y-4">
        <input
          type="text"
          required
          value={displayName}
          onChange={(e) => setDisplayName(e.target.value)}
          placeholder="Display Name"
          className="w-full rounded-lg border border-[#323236] bg-[#101012] px-3 py-2.5 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <input
          type="email"
          required
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="Email Address"
          className="w-full rounded-lg border border-[#323236] bg-[#101012] px-3 py-2.5 text-sm focus:border-[#D4AF37] focus:outline-none"
        />
        <div className="relative">
          <input
            type={showPassword ? 'text' : 'password'}
            minLength={15}
            maxLength={256}
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="Password (15 to 256 characters)"
            className="w-full rounded-lg border border-[#323236] bg-[#101012] px-3 py-2.5 pr-14 text-sm focus:border-[#D4AF37] focus:outline-none"
          />
          <button
            type="button"
            onClick={() => setShowPassword((v) => !v)}
            className="absolute right-3 top-1/2 -translate-y-1/2 text-xs text-[#D4AF37]"
          >
            {showPassword ? 'Hide' : 'Show'}
          </button>
        </div>
        {error && <p className="rounded-lg border border-red-500/40 bg-red-950/50 px-3 py-2 text-center text-xs text-red-300">{error}</p>}
        <button
          type="submit"
          disabled={submitting}
          className="w-full rounded-lg bg-[#D4AF37] py-2.5 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] disabled:opacity-50"
        >
          {submitting ? 'Creating account...' : 'Create Account'}
        </button>
      </form>
      <SocialAuthButtons onSelect={(p) => setError(`${p} sign-in requires OAuth setup. Please use Email & Password for now.`)} />
    </section>
  );
}

interface RoomState extends Times {
  stake?:number; minutes:number; pgn:string;
  moveDurationMs?: number;
  roomCode: string;
  boardFen: string;
  gameStatus: string;
  version: number;
  moveHistory: string;
}

function DashboardPage() {
  const { user, loading } = useAuth();
  if (loading) return <p>Loading dashboard…</p>;
  return <PlayerDashboard key={user?.id ?? 'guest'} />;
}

function PlayerDashboard() {
  const { user } = useAuth();
  const sessionKey = user ? 'chess_active_session:' + user.id : null;
  const isOwner = isOwnerRole(user?.role) && user?.canUseAssistant === true;
  const [fen, setFen] = useState('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
  const [externalFen, setExternalFen] = useState<string | null>(null);
  const [roomId, setRoomId] = useState('demo-room');
  const [joinCode, setJoinCode] = useState('');
  const [gameMode, setGameMode] = useState<'ai' | 'friend' | 'random'>('friend');
  const [aiDifficulty, setAiDifficulty] = useState<'easy' | 'medium' | 'hard' | 'insane' | 'unbeatable'>('easy');
  const [playerColor, setPlayerColor] = useState<'w' | 'b'>('w');
  const [strategyLog, setStrategyLog] = useState<{ moveNo: number; mode: string; difficulty: string; fen: string }[]>([]);
  const [suggestedMove, setSuggestedMove] = useState<string | null>(null);
  const [suggestedEval, setSuggestedEval] = useState<string | null>(null);
  const [session, setSession] = useState<{ code: string; preference: string; stake?:number; minutes?:number; rematch?:string; resumeOnly?:boolean } | null>(() => {
    try {
      if (!sessionKey || !getStoredToken()) return null;
      const raw = localStorage.getItem(sessionKey);
      if (!raw) {
        // Only Sync can recover an old matchmaking session for this account.
        const prior = JSON.parse(localStorage.getItem('chess_active_session') ?? 'null');
        return prior?.code === '' ? { code: '', preference: 'w', resumeOnly: true } : null;
      }
      const saved = JSON.parse(raw);
      if (typeof saved?.code !== 'string' || !['w', 'b'].includes(saved.preference)) return null;
      return { ...saved, resumeOnly: true };
    } catch {
      return null;
    }
  });
  const [roomStatus, setRoomStatus] = useState<'connecting' | 'connected' | 'offline'>(() =>
    session ? 'connecting' : 'offline',
  );
  const [state, setState] = useState<RoomState | null>(null);
  const [notice, setNotice] = useState('');
  const send = useRef<(san: string) => void>(() => {});
  const online = session !== null;
  const [pendingMove, setPendingMove] = useState<string | null>(null);
  const [ply,seek]=useState<number>();
  const [lobby,showLobby]=useState(false);
  const [opponent,setOpponent]=useState<{displayName:string;rating:number;avatarKey?:string}>();
  const hub=useRef<signalR.HubConnection|null>(null);
  function queue(stake:number,minutes:number,rematch=""){
    startGame("random","");
    setSession({code:"",preference:"w",stake,minutes,rematch});
    showLobby(false);
  }
  const [saved, setSaved] = useState(0);
  useEffect(() => {
    try {
      // Old entries had no player identity and could belong to another account.
      localStorage.removeItem('chess_join_code');
      localStorage.removeItem('chess_active_session');
      if (!sessionKey) return;
      if (!session) localStorage.removeItem(sessionKey);
      else if (!session.code || roomStatus === 'connected') {
        localStorage.setItem(sessionKey, JSON.stringify(session));
      }
    } catch {
      // Storage is optional. Room membership remains server-controlled.
    }
  }, [session, sessionKey, roomStatus]);

  useEffect(() => {
    if (!session) return;
    let active = true;
    let busy = false;
    let code = session.code;
    let color = session.preference;
    let version = -1;
    let lastPosition = '';
    let finished=false;
    const token = getStoredToken();
    const guestId = (() => {
      try {
        const existing = localStorage.getItem('chess_guest_id');
        if (existing) return existing;
        const created = crypto.randomUUID();
        localStorage.setItem('chess_guest_id', created);
        return created;
      } catch {
        return crypto.randomUUID();
      }
    })();
    const hubUrl = token
      ? API_BASE + '/hubs/game'
      : `${API_BASE}/hubs/game?guestId=${encodeURIComponent(guestId)}`;
    const connection = new signalR.HubConnectionBuilder()
      .withUrl(hubUrl, token ? { accessTokenFactory: () => token } : {})
      .withAutomaticReconnect([0, 1000, 2000, 5000, 10000])
      .configureLogging(signalR.LogLevel.Warning)
      .build();
    hub.current=connection;
    connection.serverTimeoutInMilliseconds = 60000;
    connection.keepAliveIntervalInMilliseconds = 15000;

    function update(snapshot: RoomState) {
      if (!active || snapshot.roomCode !== code || snapshot.version < version) return;
      if (snapshot.version > version || snapshot.gameStatus !== 'InProgress') setPendingMove(null);
      version = snapshot.version;
      finished=!["Ready","InProgress","Waiting"].includes(snapshot.gameStatus);
      setState(snapshot);
      if (snapshot.boardFen !== lastPosition) setSuggestedMove(null);
      lastPosition = snapshot.boardFen;
      setExternalFen(snapshot.boardFen);
      setNotice(snapshot.gameStatus === 'Waiting' ? 'Waiting for opponent' :
        snapshot.gameStatus === 'InProgress' ? '' : snapshot.gameStatus);
    }

    function failed(err?: unknown) {
      if (!active) return;
      const msg = err instanceof Error ? err.message : '';
      if (/\broom is full\b/i.test(msg)) {
        active = false;
        setSession(null);
        setRoomStatus('offline');
        setState(null);
        setExternalFen(null);
        setRoomId('demo-room');
        setJoinCode('');
        setNotice('Room ' + code + ' already has two players. Enter another code or choose New Room.');
        return;
      }
      console.error('Online game error:', err);
      setRoomStatus('offline');
      setNotice(msg ? `Could not enter game: ${msg}` : 'Could not enter game. Check your login and room code, then retry.');
    }

    async function enter() {
      if (!active) return;
      if (code && session?.resumeOnly && version === -1) {
        setRoomId(code);
        setJoinCode(code);
      }
      if (!code) {
        setNotice('Finding an opponent...');
        const t=performance.now();
        const existing=await connection.invoke<string|null>("Sync");
        if(!active) return;
        if(existing){code=existing;return enter()}
        if (existing === null && session?.resumeOnly) {
          setSession(null);
          setNotice('No active match. Choose an entry to search again.');
          showLobby(true);
          return;
        }
        if(existing===null) await connection.invoke("Search",session?.stake??0,session?.minutes??5,Math.round(performance.now()-t),session?.rematch??"");
        return;
      }
      const result = await connection.invoke<{ assignedColor: 'w' | 'b'; state: RoomState; opponent?:typeof opponent }>('EnterGame', code, color);
      if (!active) return;
      setOpponent(result.opponent);
      color = result.assignedColor;
      setPlayerColor(result.assignedColor);
      setRoomId(code);
      setJoinCode(code);
      update(result.state);
      setRoomStatus('connected');
      setNotice(
        result.state.gameStatus === 'Waiting'
          ? 'You are connected! Waiting for opponent...'
          : 'You are connected!',
      );
    }

    send.current = async (san) => {
      if (busy || !active || connection.state !== signalR.HubConnectionState.Connected) {
        if (san === 'resign') setNotice('Resignation not confirmed. Please try again.');
        return;
      }
      busy = true;
      if (san !== 'resign' && san !== 'undo' && san !== 'restart') setPendingMove(san);
      try {
        update(await connection.invoke<RoomState>('Play', code, color, san, version));
      } catch {
        if (active) setPendingMove(null);
        await enter().catch(failed);
        if (san === 'resign' && !finished) setNotice('Resignation not confirmed. Please try again.');
      } finally {
        if (active) setPendingMove(null);
        busy = false;
      }
    };
    connection.on('GameState', update);
    connection.on('MatchFound', (match: string) => {
      if(code || session?.code) return;
      code = match;
      enter().catch(failed);
    });
    connection.on('MatchFailed', failed);
    connection.on('UpdateAvailable', (payload: { version?: string; patchNumber?: number; kind?: string; mandatory?: boolean }) => {
      if (!active) return;
      const label = payload.version
        ? `Update ${payload.version}${payload.patchNumber ? ` (p${payload.patchNumber})` : ''} available`
        : 'New app configuration available';
      setNotice((prev) => prev || `${label}${payload.mandatory ? ' (required after match)' : ''}`);
    });
    connection.on('ConfigUpdated', () => {
      if (!active) return;
      setNotice((prev) => prev || 'Remote configuration updated.');
    });
    connection.onreconnecting(() => { if (active) setRoomStatus('connecting'); });
    const restore=async()=>{
      if(!session?.code){
        const current=await connection.invoke<string|null>("Sync");
        if (current) code = current;
        if(!code && current===null){setNotice("Search ended");setSession(null);return}
        if(!code) return;
      }
      await enter();
    };
    const heartbeat=setInterval(()=>{
      if(!finished && !session?.code && connection.state===signalR.HubConnectionState.Connected)
        connection.invoke<string|null>("Sync").then(current=>{
          if(!active)return;
          if(current && !code){code=current;void enter().catch(failed)}
          if(current===null && code && !finished)void enter().catch(failed);
          if(current===null && !code){setSession(null);setNotice("Search ended")}
        }).catch(failed)
    },7000);
    connection.onreconnected(() => restore().catch(failed));
    connection.onclose(failed);
    connection.start().then(enter).catch(failed);
    return () => {
      clearInterval(heartbeat);
      active = false;
      send.current = () => {};
      void connection.stop();
    };
  }, [session]);

  function startGame(mode: typeof gameMode, code?: string) {
    if (mode === 'random' && !getStoredToken()) {
      setNotice('Sign in to play random match.');
      return;
    }
    seek(undefined);
    setPendingMove(null);
    setGameMode(mode);
    setState(null);
    setNotice('');
    setExternalFen(null);
    setSuggestedMove(null);
    setRoomId(code ?? (mode === 'ai' ? 'computer' : 'demo-room'));
    setRoomStatus(code === undefined ? 'offline' : 'connecting');
    setSession(code === undefined ? null : { code, preference: playerColor });
    if (mode === 'ai') setPlayerColor('w');
  }

  function handleJoinRoom(e: React.FormEvent) {
    e.preventDefault();
    const code = joinCode.trim().toUpperCase();
    if (code) startGame('friend', code);
  }

  function handleCreateRoom() {
    const bytes = crypto.getRandomValues(new Uint8Array(5));
    startGame('friend', Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('').toUpperCase());
  }

  function handleJoinRandom() {
    if(!getStoredToken()){setNotice('Sign in to play random match.');return}
    showLobby(true);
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
          onClick={() => startGame('ai')}
          className={`rounded px-3 py-1.5 text-xs font-semibold ${gameMode === 'ai' ? 'bg-[#D4AF37] text-[#121212]' : 'border border-[#3A3A3A] text-[#C8C8C0] hover:border-[#D4AF37]/60'}`}
        >
          Human vs AI
        </button>
        <button
          type="button"
          onClick={() => {
            if (gameMode === 'friend' && online) return;
            startGame('friend');
          }}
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
          <fieldset className="flex flex-wrap gap-2">
            <legend className="sr-only">AI difficulty</legend>
            {(['easy', 'medium', 'hard', 'insane', 'unbeatable'] as const).map(level => (
              <button key={level} type="button" aria-pressed={aiDifficulty === level}
                onClick={() => setAiDifficulty(level)}
                className="rounded-full border border-[#D4AF37]/50 px-3 py-1.5 text-xs font-semibold capitalize text-[#D4AF37] aria-pressed:bg-[#D4AF37] aria-pressed:text-[#121212]">
                {level === 'hard' ? 'High' : level}
              </button>
            ))}
          </fieldset>
        )}
        {isOwner && !online && (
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
            {online && roomId && <>Room: <strong className="text-[#D4AF37]">{roomId}</strong> </>}
            <span role="status">{notice}</span>
          </span>
          <span
            hidden={!online}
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
            aria-label="Choose your color" disabled={online || gameMode === "ai"}
            value={playerColor}
            onChange={(e) => setPlayerColor(e.target.value as 'w' | 'b')}
            className="rounded border border-[#2A2A2A] bg-[#121212] px-2 py-1.5 text-xs text-[#F5F5F0] focus:border-[#D4AF37] focus:outline-none"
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

      {lobby && <Arena base={API_BASE} join={queue}/>}
      {session?.code==="" && !state && <div className="my-4 flex justify-between rounded-xl bg-zinc-800 p-4">
        <span className="animate-pulse">♞ {notice || "Connecting…"}</span>
        <button onClick={async()=>{
          try{
            const code=await hub.current?.invoke<string|null>("CancelSearch");
            if(!code)setSession(null);
          } catch {setNotice("Reconnect to cancel safely.")}
        }}>Cancel</button>
      </div>}
      {state && state.stake!=null && <section className="my-4 rounded-xl bg-zinc-800 p-4">
        <p className="animate-pulse">{opponent?.avatarKey||"♞"} {opponent?.displayName} · {opponent?.rating} · You play {playerColor==="w"?"White":"Black"}</p>
        <Clocks game={state}/>
        <button onClick={()=>hub.current?.invoke("Report",state.roomCode).then(()=>setNotice("Reported")).catch(()=>setNotice("Report failed"))}>Report player</button>
        {state.gameStatus==="InProgress" ? <button className="ml-4" onClick={()=>{if(window.confirm("Do you want to resign? Your opponent will win.")) send.current("resign")}}>Resign</button> :
          state.gameStatus!=="Ready" && <div className="flex gap-4">
          <strong className="animate-bounce">{state.gameStatus}</strong>
          <button onClick={()=>queue(state.stake!,state.minutes,state.roomCode)}>Rematch</button>
          <button onClick={()=>{setSession(null);setState(null);seek(undefined);showLobby(true)}}>Home</button>
          <label>Replay <input type="range" min={0} max={state.moveHistory.split(",").filter(Boolean).length}
            value={ply??state.moveHistory.split(",").filter(Boolean).length} onChange={e=>seek(Number(e.target.value))}/></label>
          <a download="game.pgn" href={"data:text/plain;charset=utf-8,"+encodeURIComponent(state.pgn)}>Replay PGN</a></div>}
      </section>}
      <div className="grid gap-6 lg:grid-cols-2">
        <ChessBoard
          key={roomId}
          roomId={roomId}
          onlineStatus={state?.gameStatus}
          onOnlineReset={() => {
            if (!state) {
              window.alert('Wait for the room to connect or cancel your search first.');
              return;
            }
            if (state.stake != null) {
              if (state.gameStatus === 'InProgress' || state.gameStatus === 'Ready') {
                window.alert('Finish the arena game or resign before starting another match.');
              } else {
                queue(state.stake, state.minutes, state.roomCode);
              }
              return;
            }
            setStrategyLog([]);
            setSuggestedEval(null);
            send.current('restart');
          }}
          externalFen={externalFen}
          flipped={playerColor === 'b'}
          lockedColor={online ? playerColor : null}

          onlineHistory={online ? [state?.moveHistory, pendingMove].filter(Boolean).join(',').split(',').slice(0,ply).join(',') : undefined}
          onSubmit={online ? (san) => {
            if (roomStatus === 'connected' && state?.gameStatus === 'InProgress') send.current(san);
          } : undefined}
          onOnlineUndo={online && state?.stake == null && state?.gameStatus === 'InProgress' ? () => {
            if (roomStatus === 'connected') send.current('undo');
          } : undefined}
          whiteName={playerColor === 'w' ? (user?.displayName ?? 'White') : 'White'}
          blackName={gameMode === 'ai' ? 'Computer' : playerColor === 'b' ? (user?.displayName ?? 'Black') : 'Black'}
          onPracticeEnd={user ? (moves) => {
            api.practice(moves, aiDifficulty).then(() => setSaved(n => n + 1))
              .catch(() => setNotice('Practice result could not be saved.'));
          } : undefined}
          onPositionChange={setFen}
          onFenChange={(nextFen) => {
            setFen(nextFen);
            setSuggestedMove(null);
            setStrategyLog((prev) => [
              ...prev,
              { moveNo: prev.length + 1, mode: gameMode, difficulty: aiDifficulty, fen: nextFen },
            ]);

          }}
          showAutoControls={isOwner && !online}
          difficulty={aiDifficulty}
          playVsAi={gameMode === 'ai'}
          suggestedMove={isOwner && !online ? suggestedMove : null}
          suggestedEval={isOwner && !online ? suggestedEval : null}
        />
        {user && <PlayerPanel key={user.id}
          revision={[saved, state?.roomCode, state?.gameStatus].join(':')}
          resume={code => startGame('friend', code)} />}
        {isOwner && !online && (
          <DeveloperAiPanel
            key={roomId}
            mode={online ? 0 : gameMode === 'ai' ? 1 : 2}
            roomId={roomId}
            fen={fen}
            onBestMoveSuggested={(move, ev) => {
              setSuggestedMove(move);
              setSuggestedEval(ev ?? null);
            }}
          />
        )}
      </div>
      {isOwnerRole(user?.role) && user?.isEmailVerified && (
        <UpdateManagementPanel apiBase={API_BASE} />
      )}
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
    if (!isOwnerRole(user?.role) || !user?.canUseAssistant) return;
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
  }, [roomCode, user?.role, user?.canUseAssistant]);

  if (!isOwnerRole(user?.role) || !user?.canUseAssistant) {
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
