import { HubConnectionBuilder } from '@microsoft/signalr';
import { spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import process from 'node:process';

const url = process.argv[2];
const register = async name => {
  const response = await fetch(url + '/api/auth/register', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: name + '@example.test', password: 'local game integration test', displayName: name }),
  });
  assert.equal(response.status, 200);
  return (await response.json()).token;
};
const token = await register('web');
const account = (path, method = 'GET', payload) => fetch(url + '/api/' + path, {
  method, headers: {Authorization: 'Bearer ' + token, 'Content-Type': 'application/json'},
  body: JSON.stringify(payload),
});
assert.equal((await fetch(url + '/api/player/games')).status, 401);
assert.equal((await (await account('auth/me')).json()).canUseAssistant, false);
for (const action of ['analyze', 'explain']) {
  const result = await account('games/practice/ai/' + action, 'POST', { mode: 2, fen: 'startpos' });
  assert.equal(result.status, 403);
}
const before = await (await account('profile')).json();
for (let i = 0; i < 2; i++) {
  const reward = await account('rewards/claim', 'POST', {coins: 9000});
  assert.equal((await reward.json()).coins, before.coins + 200);
}
assert.equal((await account('profile/avatar', 'PUT', {avatarKey: 'bn'})).status, 200);
const practice = {id: crypto.randomUUID(), difficulty: 'unbeatable', moves: ['f3', 'e5', 'g4']};
assert.equal((await account('player/games/practice', 'POST', practice)).status, 400);
practice.moves.push('Qh4#');
assert.equal((await account('player/games/practice', 'POST', practice)).status, 200);
assert.equal((await account('player/games/practice', 'POST', practice)).status, 409);
const catalog = await (await account('club')).json();
assert.deepEqual(catalog.prices, [100, 200, 520]);
const exchange = {action: 'exchange', tier: 100, request: '5ca42516-e4b3-481e-b18a-aa4a6dbbc51f'};
for (let i = 0; i < 2; i++) assert.equal((await account('club', 'POST', exchange)).status, 200);
assert.equal((await account('club', 'POST', {action: 'chest', tier: 0})).status, 200);
const inventory = await (await account('club')).json();
assert.deepEqual(inventory.owned, ['0']);
assert.equal(inventory.coins, catalog.coins - 1000);
assert.equal(inventory.gems, catalog.gems);
const profile = await (await account('profile')).json();
assert.equal(profile.dailyClaimed, true);
assert.equal(profile.avatarKey, 'bn');
assert.equal(profile.computerGamesPlayed, 1);
assert.equal(profile.gamesPlayed, 0);
const web = new HubConnectionBuilder().withUrl(url + '/hubs/game', {accessTokenFactory: () => token}).build();
const timeout = setTimeout(() => { throw new Error('Timed out waiting for game events'); }, 35000);
const match = new Promise(resolve => web.on('MatchFound', resolve));
const opening = new Promise(resolve => web.on("GameState", s => { if(s.version===2) resolve(s); }));
const reply = new Promise(resolve => web.on('GameState', s => { if (s.version === 3) resolve(s); }));
await web.start();
const stranger = await register('observer');
const outsider = new HubConnectionBuilder().withUrl(url+'/hubs/game', { accessTokenFactory: () => stranger }).build();
let leaked = false;
outsider.on('GameState',()=>{ leaked=true; });
await outsider.start();
await assert.rejects(outsider.invoke('RequestDeveloperAnalysis', 'practice', 2, 'startpos'), /Forbidden/);
await assert.rejects(outsider.invoke('RequestNemotronExplanation', 'practice', 2, 'startpos', 'Why?'), /Forbidden/);
await assert.rejects(outsider.invoke('JoinRoom', 'CAM1'), /restricted/);
await assert.rejects(outsider.invoke('Search',5000,5,40,''));
await outsider.invoke('Search',200,5,40,'');
await assert.rejects(outsider.invoke('Search',200,5,40,''));
assert.equal(await outsider.invoke('CancelSearch'),null);
await web.invoke('Search',100,5,35,'');
assert.equal((await (await account('arena')).json()).coins,profile.coins-100);
// Keep the reservation alive during a cold Flutter build, as the real client does.
const heartbeat = setInterval(() => web.invoke('Sync').catch(() => {}), 6000);
const windows = process.platform === 'win32';
const mobile = spawn(windows ? 'cmd.exe' : 'flutter', windows ? ['/d', '/c', 'flutter test --no-pub --reporter expanded tool/online.dart'] : ['test', '--no-pub', '--reporter', 'expanded', 'tool/online.dart'], {
  cwd: '../../mobile/chess_app', stdio: ['ignore', 'pipe', 'inherit'],
  env: { ...process.env, TEST_API: url, TEST_TOKEN: await register('mobile') },
});
const ready = new Promise(resolve => {
  let log = '';
  mobile.stdout.on('data', chunk => {
    process.stdout.write(chunk);
    log += chunk;
    if (log.includes('MOBILE_READY')) resolve();
  });
});
mobile.on('exit', code => { if (code) process.exit(1); });
mobile.on('error', e => { throw e; });
const done = new Promise(resolve => mobile.on('exit', resolve));
try {
  const room = await match;
  clearInterval(heartbeat);
  async function timedMove(side, san, version) {
    const started = performance.now();
    const result = await web.invoke('Play', room, side, san, version);
    console.log('First accepted move round trip (ms):', Math.round(performance.now() - started));
    assert.equal(result.moveDurationMs, 150);
    return result;
  }
  await assert.rejects(outsider.invoke('EnterGame',room,'w'));
  await assert.rejects(outsider.invoke('Play',room,'w','e4',1));
  const joined = await web.invoke('EnterGame', room, 'b');
  const color=joined.assignedColor;
  assert.ok(['w','b'].includes(color));
  await ready;
  await new Promise(resolve=>setTimeout(resolve,3200));
  let state;
  if (color === 'w') {
    await assert.rejects(web.invoke('Play', room, 'w', 'e5', 1));
    const first = await timedMove('w', 'e4', 1);
    assert.equal(first.currentTurn, 'b');
    state = await reply;
  } else {
    const first = await opening;
    assert.equal(first.currentTurn, 'b');
    state = await timedMove('b', 'e5', 2);
  }
  assert.equal(state.moveHistory, 'e4,e5');
  await web.stop();
  await web.start();
  assert.equal(await web.invoke("Sync"), room);
  const resumed = await web.invoke('EnterGame', room, 'b');
  assert.equal(resumed.assignedColor, color);
  assert.equal(resumed.state.boardFen, state.boardFen);
  assert.equal((await web.invoke('Play', room, color, 'resign', 3)).gameStatus, color==='w'?'Black wins':'White wins');
  await web.invoke('Play',room,color,'resign',3);
  assert.equal((await (await account('arena')).json()).coins,profile.coins-100);
  assert.equal(leaked,false);
  assert.equal(await done, 0);
  const games = await (await account('player/games')).json();
  assert.equal(games.length, 2);
  assert.equal(games.find(g => g.online).code, room);
  assert.equal(games.find(g => !g.online).gameStatus, 'Black wins');
} finally {
  await web.stop();
  await outsider.stop();
  clearTimeout(timeout);
  clearInterval(heartbeat);
  mobile.kill();
}
