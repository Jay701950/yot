import assert from 'node:assert/strict';
import test from 'node:test';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { WebSocket } from 'ws';
import { CATEGORIES, scoreCategory, totalScore } from './yacht_rules.mjs';

async function startServer() {
  const child = spawn(process.execPath, ['authoritative_server.mjs'], {
    cwd: import.meta.dirname,
    env: { ...process.env, HOST: '127.0.0.1', PORT: '0', STATIC_ROOT: import.meta.dirname },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let errors = '';
  child.stderr.on('data', chunk => { errors += chunk; });
  const ready = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`startup timeout: ${errors}`)), 8000);
    child.once('exit', code => { clearTimeout(timer); reject(new Error(`server exited ${code}: ${errors}`)); });
    let output = '';
    child.stdout.on('data', chunk => {
      output += chunk;
      const line = output.split('\n')[0];
      if (!line) return;
      try { clearTimeout(timer); resolve(JSON.parse(line)); } catch {}
    });
  }).catch(error => { child.kill(); throw error; });
  return { child, url: `ws://127.0.0.1:${ready.port}/ws`, port: ready.port };
}

async function connect(url, room, maxPlayers = null) {
	const params = new URLSearchParams({ room });
	if (maxPlayers !== null) params.set('max_players', String(maxPlayers));
	const ws = new WebSocket(`${url}?${params}`);
  const messages = [];
  const waiters = new Set();
  ws.on('error', () => {});
  ws.on('message', bytes => {
    const packet = JSON.parse(bytes.toString());
    messages.push(packet);
    if (messages.length > 100) messages.shift();
    for (const waiter of waiters) if (waiter.predicate(packet)) {
      waiters.delete(waiter); clearTimeout(waiter.timer); waiter.resolve(packet);
    }
  });
  const wait = predicate => {
    const existing = messages.find(predicate);
    if (existing) return Promise.resolve(existing);
    return new Promise((resolve, reject) => {
      const waiter = { predicate, resolve, timer: setTimeout(() => { waiters.delete(waiter); reject(new Error('packet timeout')); }, 5000) };
      waiters.add(waiter);
    });
  };
  await wait(packet => packet.type === 'welcome');
  return { ws, messages, wait, send: packet => ws.send(JSON.stringify(packet)) };
}

function closeAll(child, clients) {
  for (const client of clients) client.ws.terminate();
  child.kill('SIGTERM');
}

test('scorecard covers standard Yacht Dice categories and totals', () => {
  assert.deepEqual(CATEGORIES, ['ones', 'twos', 'threes', 'fours', 'fives', 'sixes', 'three_kind', 'four_kind', 'full_house', 'small_straight', 'large_straight', 'yacht', 'chance']);
  assert.equal(scoreCategory([1, 1, 3, 5, 6], 'ones'), 2);
  assert.equal(scoreCategory([2, 2, 2, 5, 6], 'three_kind'), 17);
  assert.equal(scoreCategory([2, 2, 2, 5, 6], 'four_kind'), 0);
  assert.equal(scoreCategory([2, 2, 5, 5, 5], 'full_house'), 25);
  assert.equal(scoreCategory([1, 2, 3, 4, 6], 'small_straight'), 30);
  assert.equal(scoreCategory([2, 3, 4, 5, 6], 'large_straight'), 40);
  assert.equal(scoreCategory([4, 4, 4, 4, 4], 'yacht'), 50);
  assert.equal(scoreCategory([4, 4, 4, 4, 4], 'chance'), 20);
  assert.equal(scoreCategory([1, 2, 3], 'chance'), null);
  assert.equal(totalScore({ ones: 2, yacht: 50 }), 52);
  assert.equal(totalScore({ ones: 1, twos: 4, threes: 9, fours: 16, fives: 14, sixes: 18 }), 62);
  assert.equal(totalScore({ ones: 1, twos: 4, threes: 9, fours: 16, fives: 15, sixes: 18 }), 98);
});

test('2–4 player room synchronizes turns, keeps held dice, checks score authority and isolates rooms', { timeout: 20000 }, async () => {
  const { child, url, port } = await startServer();
  const clients = [];
  const open = async room => { const client = await connect(url, room); clients.push(client); return client; };
  try {
    const p1 = await open('TABLE1');
    const p2 = await open('TABLE1');
    const p3 = await open('TABLE1');
    const p4 = await open('TABLE1');
    const spectator = await open('TABLE1');
    const other = await open('OTHER1');
    assert.deepEqual([p1.messages[0].role, p2.messages[0].role, p3.messages[0].role, p4.messages[0].role, spectator.messages[0].role], ['p1', 'p2', 'p3', 'p4', 'spectator']);
    const idle = await p4.wait(packet => packet.type === 'state' && packet.players.length === 4 && packet.phase === 'waiting');
    assert.equal((await other.wait(packet => packet.type === 'state')).players.length, 1);
    p1.send({ type: 'start' });
    const started = await p2.wait(packet => packet.type === 'state' && packet.phase === 'playing');
    assert.equal(started.current_turn, 'p1');
    p1.send({ type: 'roll' });
    const firstRoll = await p2.wait(packet => packet.type === 'state' && packet.seq > started.seq && packet.rolls_used === 1);
    assert.ok(firstRoll.dice.every(face => face >= 1 && face <= 6));
    p1.send({ type: 'hold', index: 0 });
    const heldState = await p2.wait(packet => packet.type === 'state' && packet.seq > firstRoll.seq && packet.held[0]);
    const heldFace = heldState.dice[0];
    p1.send({ type: 'roll' });
    const secondRoll = await p4.wait(packet => packet.type === 'state' && packet.seq > heldState.seq && packet.rolls_used === 2);
    assert.equal(secondRoll.dice[0], heldFace, 'the server keeps a held die unchanged');
    p2.send({ type: 'roll' });
    assert.equal((await p2.wait(packet => packet.type === 'error' && packet.code === 'not_your_turn')).code, 'not_your_turn');
    p1.send({ type: 'score', category: 'ones' });
    const advanced = await p3.wait(packet => packet.type === 'state' && packet.seq > secondRoll.seq && packet.current_turn === 'p2');
    assert.ok(Object.hasOwn(advanced.players[0].scores, 'ones'));
    assert.equal(advanced.rolls_used, 0);
    assert.equal(advanced.held.some(Boolean), false);
    const health = await fetch(`http://127.0.0.1:${port}/healthz`);
    assert.equal(health.status, 200);
    assert.equal((await health.json()).build, 'yacht-dice-online-v1');
    const bootstrap = await fetch(`http://127.0.0.1:${port}/multiplayer/bootstrap.json`);
    assert.equal(bootstrap.status, 200);
    assert.equal((await bootstrap.json()).build, 'yacht-dice-online-v1');
    assert.ok(idle.seq > 0);
  } finally { closeAll(child, clients); await once(child, 'exit'); }
});

test('room capacity can be configured through 15 seats and overflow joins as spectator', { timeout: 20000 }, async () => {
	const { child, url } = await startServer();
	const clients = [];
	const open = async (room, maxPlayers = null) => { const client = await connect(url, room, maxPlayers); clients.push(client); return client; };
	try {
		const players = [];
		for (let seat = 1; seat <= 15; seat += 1) {
			players.push(await open('FIFTEEN', 15));
			assert.equal(players.at(-1).messages[0].role, `p${seat}`);
		}
		const full = await players[14].wait(packet => packet.type === 'state' && packet.players.length === 15 && packet.players.every(player => player.connected));
		assert.equal(full.players.length, 15);
		const overflow = await open('FIFTEEN', 15);
		assert.equal(overflow.messages[0].role, 'spectator');
		const afterOverflow = await overflow.wait(packet => packet.type === 'state' && packet.players.length === 15);
		assert.equal(afterOverflow.players.length, 15);
	} finally { closeAll(child, clients); await once(child, 'exit'); }
});
