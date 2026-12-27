import { HubConnectionBuilder } from '@microsoft/signalr';
import { spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import process from 'node:process';

const url = process.argv[2];
const register = async name => {
  const response = await fetch(url + '/api/auth/register', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: name + '@example.test', password: 'Test-only123!', displayName: name }),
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
const profile = await (await account('profile')).json();
assert.equal(profile.dailyClaimed, true);
assert.equal(profile.avatarKey, 'bn');
assert.equal(profile.computerGamesPlayed, 1);
assert.equal(profile.gamesPlayed, 0);
const web = new HubConnectionBuilder().withUrl(url + '/hubs/game', {accessTokenFactory: () => token}).build();
const timeout = setTimeout(() => { throw new Error('Timed out waiting for game events'); }, 35000);
const match = new Promise(resolve => web.on('MatchFound', resolve));
const reply = new Promise(resolve => web.on('GameState', s => { if (s.version === 3) resolve(s); }));
await web.start();
await web.invoke('FindRandomMatch');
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
  const joined = await web.invoke('EnterGame', room, 'b');
  assert.equal(joined.assignedColor, 'w');
  await ready;
  await assert.rejects(web.invoke('Play', room, 'w', 'e5', 1));
  const first = await web.invoke('Play', room, 'w', 'e4', 1);
  assert.equal(first.currentTurn, 'b');
  const state = await reply;
  assert.equal(state.moveHistory, 'e4,e5');
  await web.stop();
  await web.start();
  const resumed = await web.invoke('EnterGame', room, 'b');
  assert.equal(resumed.assignedColor, 'w');
  assert.equal(resumed.state.boardFen, state.boardFen);
  assert.equal((await web.invoke('Play', room, 'w', 'resign', 3)).gameStatus, 'Black wins');
  assert.equal(await done, 0);
  const games = await (await account('player/games')).json();
  assert.equal(games.length, 2);
  assert.equal(games.find(g => g.online).code, room);
  assert.equal(games.find(g => !g.online).gameStatus, 'Black wins');
} finally {
  await web.stop();
  clearTimeout(timeout);
  mobile.kill();
}
