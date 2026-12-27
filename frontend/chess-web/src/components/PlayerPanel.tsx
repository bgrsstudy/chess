import { useCallback, useEffect, useState } from 'react';
import { api } from '../lib/api';

export function PlayerPanel({ resume, revision }: { resume: (code: string) => void; revision: string }) {
  const [data, setData] = useState<Awaited<ReturnType<typeof api.player>>>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const refresh = useCallback(async () => {
    setBusy(true);
    try {
      setData(await api.player());
      setError('');
    } catch {
      setError('Unable to refresh your account.');
    } finally {
      setBusy(false);
    }
  }, []);
  useEffect(() => { void refresh(); }, [revision, refresh]);

  async function claim() {
    setBusy(true);
    try {
      await api.claim();
      await refresh();
    } catch {
      setError('Reward unavailable. Try again.');
      setBusy(false);
    }
  }

  return <aside className="space-y-5 rounded-2xl border border-white/10 bg-[#181818] p-5 text-sm text-stone-200">
    <header className="flex items-center justify-between">
      <h2 className="text-lg font-bold">{data?.profile.displayName ?? 'My account'}</h2>
      <button className="text-amber-300" disabled={busy} onClick={refresh}>{busy ? 'Updating...' : 'Refresh'}</button>
    </header>
    {error && <p role="alert">{error}</p>}
    {data && <>
      <p>{data.profile.rank} ? World #{data.profile.worldRank} ? {data.profile.coins} coins</p>
      <div className="grid grid-cols-3 gap-2">
        {Object.entries({'Games': data.profile.gamesPlayed, 'Wins': data.profile.gamesWon, 'AI wins': data.profile.computerGamesWon}).map(([label, count]) =>
          <div key={label} className="rounded-lg bg-black/30 p-3 text-stone-400">
            <strong className="block text-xl text-white">{count}</strong>{label}
          </div>)}
      </div>
      <button className="w-full rounded-lg bg-amber-300 py-2 font-semibold text-black disabled:bg-stone-400"
        disabled={busy || data.profile.dailyClaimed} onClick={claim}>
        {data.profile.dailyClaimed ? 'Daily bonus collected' : 'Collect 200 daily coins'}
      </button>
      <h3 className="font-semibold">Recent games</h3>
      <div className="max-h-64 overflow-auto">
        {!data.games.length && <p>Finish a practice game or create a room to get started.</p>}
        {data.games.map(g => {
          const active = g.online && ['Waiting', 'InProgress'].includes(g.gameStatus);
          return <div key={g.code} className="flex items-center justify-between border-t border-white/10 py-3">
            <div>{g.online ? g.code : 'AI ? ' + g.code.split('-')[1]}
              <p className="text-xs text-stone-400">{g.color} ? {g.gameStatus === 'InProgress' ? g.turn + ' to move' : g.gameStatus}</p>
              {!active && <details><summary className="cursor-pointer text-amber-300">Moves</summary>{g.moveHistory.split(',').join(' ') || 'No moves'}</details>}
            </div>
            {active && <button className="rounded border border-amber-300/40 px-3 py-1 text-amber-300" onClick={() => resume(g.code)}>Resume</button>}
          </div>;
        })}
      </div>
      <details><summary className="cursor-pointer font-semibold">World leaderboard</summary>
        {data.leaders.map((p, i) => <p key={p.id} className="mt-2">{i+1}. {p.displayName} ? {p.gamesWon} wins</p>)}
      </details>
    </>}
  </aside>;
}
