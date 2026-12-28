import { useEffect, useState } from 'react';
import { getStoredToken } from '../lib/api';

type Category = { stake:number; prize:number; enabled:boolean; waiting:number; playing:number };
type Lobby = { coins:number; grace:number; categories:Category[]; monitor?: {
  online:number; active:number; completed:number; disconnected:number; successPercent:number; latencyMs:number;
  events:{key:string; detail:string; delta:number; at:string; player:string}[]
} };

export function Arena({base,join}:{base:string;join:(stake:number,minutes:number)=>void}) {
  const [data,set] = useState<Lobby>();
  const [minutes,choose] = useState(5);
  const [error,warn] = useState('');
  const url = base+'/api/arena';
  useEffect(()=>{
    let live=true;
    async function refresh(){
      try {
        const r=await fetch(url,{headers:{Authorization:'Bearer '+getStoredToken()}});
        if(!r.ok) throw Error();
        const next=await r.json();
        if(live) set(next);
      } catch { if(live) warn('Lobby unavailable. Check your login.'); }
    }
    void refresh();
    const timer=setInterval(refresh,5000);
    return ()=>{live=false;clearInterval(timer)};
  },[url]);
  const monitor=data?.monitor;
  return <section className="my-4 rounded-2xl border border-amber-300/20 bg-gradient-to-br from-zinc-800 to-black p-4 text-sm text-stone-100">
    <div className="flex justify-between"><strong>Live chess</strong><span className="text-amber-300">{data?.coins} coins</span></div>
    <div className="my-3 flex flex-wrap gap-2">{[1,5,15,30].map((m,i)=>
      <button key={m} className={'rounded-full px-3 py-2 '+(minutes===m?'bg-amber-300 text-black':'bg-white/10')} onClick={()=>choose(m)}>
        {['Bullet','Blitz','Rapid','Classical'][i]} · {m}m
      </button>)}</div>
    <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">{data?.categories.filter(c=>c.enabled).map(c=>
      <button key={c.stake} disabled={c.stake>data.coins} onClick={()=>join(c.stake,minutes)}
        className="rounded-xl border border-white/10 bg-white/5 p-3 text-left transition hover:border-amber-300 disabled:opacity-40">
        <strong className="block text-lg text-amber-200">{c.stake||'FREE'}</strong>
        Prize {c.prize} · {c.waiting} waiting · {c.playing} playing
      </button>)}</div>
    <p className="mt-3 text-xs text-stone-400">Entry reserved on search. Draws and cancellations refund entry. Clocks run through disconnects. After {data?.grace}s offline you forfeit.</p>
    {error}
    {monitor && <details className="mt-3"><summary>Owner · Live operations</summary>
      <p>{monitor.online} online · {monitor.active} active · {monitor.completed} completed · {monitor.disconnected} offline · {monitor.latencyMs} ms · {monitor.successPercent.toFixed(1)}% matched</p>
      <form className="my-2 flex flex-wrap gap-2" onSubmit={async e=>{
        e.preventDefault(); const f=new FormData(e.currentTarget);
        const r=await fetch(url,{method:'PUT',headers:{Authorization:'Bearer '+getStoredToken(),'Content-Type':'application/json'},
          body:JSON.stringify({stake:Number(f.get('stake')),prize:Number(f.get('prize')),enabled:f.has('enabled')})}).catch(()=>null);
        warn(r?.ok?'Saved':'Save failed. Prize must be within the pot.');
      }}>
        <input required type="number" min="0" placeholder="Entry" name="stake" className="w-24 bg-black"/>
        <input required type="number" min="0" placeholder="Prize" name="prize" className="w-24 bg-black"/>
        <label><input type="checkbox" name="enabled" defaultChecked/> Enabled</label><button>Save category</button>
      </form>
      Disabled entries {data?.categories.filter(c=>!c.enabled).map(c=>c.stake).join(', ')}
      <div className="max-h-52 overflow-auto break-all text-xs">{monitor.events.map(e=><p key={e.key}>{e.at} · {e.player} · {e.key} · {e.delta} · {e.detail}</p>)}</div>
    </details>}
  </section>
}

export type Times = { tick?:string;serverTime:string;whiteMs:number;blackMs:number;currentTurn:string;gameStatus:string;moveHistory:string };
export function Clocks({game}:{game:Times}){
  const [elapsed,set]=useState(0);
  useEffect(()=>{
    const start=performance.now();
    const t=setInterval(()=>set(performance.now()-start),100);
    return ()=>clearInterval(t);
  },[game]);
  const delta=game.tick?Date.parse(game.serverTime)-Date.parse(game.tick)+elapsed:0;
  function time(ms:number,color:string){
    const s=Math.ceil(Math.max(0,ms-(game.gameStatus==='InProgress'&&color===game.currentTurn?Math.max(0,delta):0))/1000);
    return Math.floor(s/60)+':'+String(s%60).padStart(2,'0');
  }
  const last=game.moveHistory.split(',').at(-1)||'';
  const event=last.includes('#')?'Checkmate':last.includes('=')?'Promotion':last.includes('+')?'Check':last.includes('x')?'Capture':'';
  return <div className="flex justify-between font-mono text-lg"><span>♔ {time(game.whiteMs,'w')}</span>
    <strong key={last} className="animate-pulse text-amber-300">{delta<0?Math.ceil(-delta/1000):event}</strong>
    <span>♚ {time(game.blackMs,'b')}</span></div>
}