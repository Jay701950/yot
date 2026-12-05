#!/usr/bin/env node
import { createServer } from 'node:http';
import { randomBytes, randomInt } from 'node:crypto';
import { stat, realpath } from 'node:fs/promises';
import { createReadStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';
import { dirname, extname, join, normalize, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer, WebSocket } from 'ws';
import { CATEGORIES, scoreCategory, totalScore } from './yacht_rules.mjs';

const BUILD = 'yacht-dice-online-v1';
const HOST = process.env.HOST || '0.0.0.0';
const PORT = Number(process.env.PORT || 8787);
const STATIC_ROOT = resolve(process.env.STATIC_ROOT || join(dirname(fileURLToPath(import.meta.url)), '../site'));
const RECONNECT_GRACE_MS = 60_000;
const ROOM_IDLE_MS = 10 * 60_000;
const MAX_ROOMS = 128;
const MAX_CLIENTS = 256;
const MAX_SPECTATORS = 8;
const MAX_BUFFERED_BYTES = 64 * 1024;
const MAX_PACKET_BYTES = 16 * 1024;
const allowedOrigins = new Set((process.env.ALLOWED_ORIGINS || '').split(',').map(value => value.trim()).filter(Boolean));
if (!Number.isInteger(PORT) || PORT < 0 || PORT > 65535) throw new Error('Invalid PORT');

const MIME = new Map([
  ['.html', 'text/html; charset=utf-8'], ['.js', 'text/javascript; charset=utf-8'], ['.wasm', 'application/wasm'],
  ['.pck', 'application/octet-stream'], ['.png', 'image/png'], ['.svg', 'image/svg+xml'], ['.json', 'application/json; charset=utf-8'],
  ['.css', 'text/css; charset=utf-8'], ['.ico', 'image/x-icon'], ['.woff2', 'font/woff2'], ['.ogg', 'audio/ogg'], ['.wav', 'audio/wav'],
]);
const rooms = new Map();

function token() { return randomBytes(24).toString('base64url'); }
function cleanRoomCode(value) { const code = String(value || '').toUpperCase(); return /^[A-Z0-9]{4,8}$/.test(code) ? code : ''; }
function cleanName(value, fallback) {
  const name = String(value || '').replace(/[\u0000-\u001f\u007f]/g, '').trim().slice(0, 16);
  return name || fallback;
}
function send(ws, payload) {
  if (ws.bufferedAmount > MAX_BUFFERED_BYTES) { ws.terminate(); return; }
  if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(payload));
}

class Room {
  constructor(code, maxPlayers = 4) {
    this.code = code;
    this.maxPlayers = maxPlayers;
    this.createdAt = Date.now();
    this.lastActivity = Date.now();
    this.seq = 0;
    this.phase = 'waiting';
    this.players = [];
    this.spectators = new Set();
    this.turnIndex = 0;
    this.dice = [0, 0, 0, 0, 0];
    this.held = [false, false, false, false, false];
    this.rollsUsed = 0;
    this.lastActionAt = Date.now();
  }

  connected(player) { return player.socket?.readyState === WebSocket.OPEN; }
  allScoresComplete() { return this.players.length > 0 && this.players.every(player => CATEGORIES.every(category => Object.hasOwn(player.scores, category))); }
  currentPlayer() { return this.players[this.turnIndex] || null; }

  claim(ws, resumeToken) {
    this.lastActivity = Date.now();
    let player = resumeToken ? this.players.find(item => item.token === resumeToken && (!item.disconnectedAt || Date.now() - item.disconnectedAt <= RECONNECT_GRACE_MS)) : null;
    if (player) {
      if (player.socket && player.socket !== ws && player.socket.readyState === WebSocket.OPEN) player.socket.close(4001, 'seat resumed elsewhere');
      player.socket = ws;
      player.disconnectedAt = 0;
    } else if (this.phase === 'waiting' && this.players.length < this.maxPlayers) {
      const seat = this.players.length;
      player = { id: `p${seat + 1}`, name: `플레이어 ${seat + 1}`, token: token(), socket: ws, disconnectedAt: 0, scores: {} };
      this.players.push(player);
    }
    let role = player?.id || 'spectator';
    if (role === 'spectator') {
      if (this.spectators.size >= MAX_SPECTATORS) { ws.close(1013, 'room full'); return; }
      this.spectators.add(ws);
    }
    ws.room = this;
    ws.role = role;
    send(ws, { type: 'welcome', build: BUILD, room: this.code, role, resume_token: player?.token || '' });
    this.broadcast();
  }

  release(ws) {
    this.lastActivity = Date.now();
    const player = this.players.find(item => item.socket === ws);
    if (player) { player.socket = null; player.disconnectedAt = Date.now(); }
    this.spectators.delete(ws);
    this.broadcast();
  }

  act(ws, message) {
    const player = this.players.find(item => item.id === ws.role && item.socket === ws);
    if (!player) return this.error(ws, 'not_a_player');
    if (message.type === 'name') {
      player.name = cleanName(message.name, player.name);
      this.broadcast();
      return;
    }
    if (message.type === 'start') {
      if (this.phase !== 'waiting' || player !== this.players[0] || this.players.length < 2 || this.players.some(item => !this.connected(item))) return this.error(ws, 'cannot_start');
      this.phase = 'playing';
      this.turnIndex = 0;
      this.resetTurn();
      this.lastActionAt = Date.now();
      return this.broadcast();
    }
    if (this.phase !== 'playing' || player !== this.currentPlayer()) return this.error(ws, 'not_your_turn');
    if (message.type === 'hold') {
      if (this.rollsUsed < 1 || !Number.isInteger(message.index) || message.index < 0 || message.index > 4) return this.error(ws, 'invalid_hold');
      this.held[message.index] = !this.held[message.index];
      this.lastActionAt = Date.now();
      return this.broadcast();
    }
    if (message.type === 'roll') {
      if (this.rollsUsed >= 3) return this.error(ws, 'no_rolls_left');
      for (let i = 0; i < 5; i += 1) if (!this.held[i]) this.dice[i] = randomInt(1, 7);
      this.rollsUsed += 1;
      this.lastActionAt = Date.now();
      return this.broadcast();
    }
    if (message.type === 'score') {
      const category = message.category;
      if (this.rollsUsed < 1 || !CATEGORIES.includes(category) || Object.hasOwn(player.scores, category)) return this.error(ws, 'invalid_score');
      const result = scoreCategory(this.dice, category);
      if (result === null) return this.error(ws, 'invalid_score');
      player.scores[category] = result;
      this.lastActionAt = Date.now();
      if (this.allScoresComplete()) this.phase = 'finished';
      else {
        this.turnIndex = (this.turnIndex + 1) % this.players.length;
        this.resetTurn();
      }
      return this.broadcast();
    }
    this.error(ws, 'unknown_action');
  }

  resetTurn() { this.dice = [0, 0, 0, 0, 0]; this.held = [false, false, false, false, false]; this.rollsUsed = 0; }
  error(ws, code) { send(ws, { type: 'error', build: BUILD, room: this.code, code }); }

  snapshot() {
    this.seq += 1;
    const totals = Object.fromEntries(this.players.map(player => [player.id, totalScore(player.scores)]));
    const winner = this.phase === 'finished' ? this.players.reduce((best, item) => totals[item.id] > totals[best.id] ? item : best, this.players[0]).id : '';
    return {
      type: 'state', build: BUILD, room: this.code, seq: this.seq, phase: this.phase,
      players: this.players.map(player => ({ id: player.id, name: player.name, connected: this.connected(player), total: totals[player.id], scores: player.scores })),
      current_turn: this.currentPlayer()?.id || '', dice: [...this.dice], held: [...this.held], rolls_used: this.rollsUsed,
      winner, last_action_at: this.lastActionAt,
    };
  }

  broadcast() {
    const payload = JSON.stringify(this.snapshot());
    for (const player of this.players) if (player.socket?.readyState === WebSocket.OPEN) send(player.socket, JSON.parse(payload));
    for (const ws of this.spectators) if (ws.readyState === WebSocket.OPEN) send(ws, JSON.parse(payload));
  }
}

function roomFor(code, maxPlayers = 4) {
  if (!rooms.has(code)) rooms.set(code, new Room(code, maxPlayers));
  return rooms.get(code);
}

function bootstrap(request) {
  if (process.env.PUBLIC_WS_URL) return process.env.PUBLIC_WS_URL;
  const forwardedProto = String(request.headers['x-forwarded-proto'] || 'http').split(',')[0].trim();
  const forwardedHost = String(request.headers['x-forwarded-host'] || request.headers.host || '').split(',')[0].trim();
  if (!/^[A-Za-z0-9.\-\[\]:]+$/.test(forwardedHost) || !['http', 'https'].includes(forwardedProto)) return '';
  return `${forwardedProto === 'https' ? 'wss' : 'ws'}://${forwardedHost}/ws`;
}

const httpServer = createServer(async (request, response) => {
  try {
    const url = new URL(request.url || '/', `http://${request.headers.host || 'localhost'}`);
    if (url.pathname === '/healthz') {
      response.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' });
      response.end(JSON.stringify({ ok: true, build: BUILD, rooms: rooms.size, uptime: process.uptime() }));
      return;
    }
    if (url.pathname === '/multiplayer/bootstrap.json') {
      const signalingUrl = bootstrap(request);
      if (!signalingUrl) { response.writeHead(503, { 'cache-control': 'no-store' }); response.end('{}'); return; }
      response.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
      response.end(JSON.stringify({ version: 1, build: BUILD, signalingUrl }));
      return;
    }
    let pathname = decodeURIComponent(url.pathname);
    if (pathname === '/') pathname = '/index.html';
    const relative = normalize(pathname).replace(/^([/\\])+/, '');
    const filePath = resolve(STATIC_ROOT, relative);
    if (!filePath.startsWith(STATIC_ROOT + '/') && filePath !== STATIC_ROOT) throw new Error('invalid path');
    const info = await stat(filePath);
    if (!info.isFile()) throw new Error('not a file');
    const physicalRoot = await realpath(STATIC_ROOT);
    const physicalFile = await realpath(filePath);
    if (!physicalFile.startsWith(physicalRoot + '/') || relative.split('/').some(part => part.startsWith('.'))) throw new Error('invalid path');
    if (!['GET', 'HEAD'].includes(request.method)) { response.writeHead(405); response.end(); return; }
    response.writeHead(200, { 'content-type': MIME.get(extname(filePath).toLowerCase()) || 'application/octet-stream', 'cache-control': filePath.endsWith('index.html') ? 'no-store' : 'public, max-age=3600', 'x-content-type-options': 'nosniff', 'content-length': info.size });
    if (request.method === 'HEAD') response.end(); else await pipeline(createReadStream(physicalFile), response);
  } catch {
    if (response.headersSent) { response.destroy(); return; }
    response.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' });
    response.end('Not found');
  }
});

const websocketServer = new WebSocketServer({ noServer: true, maxPayload: MAX_PACKET_BYTES });
httpServer.on('upgrade', (request, socket, head) => {
  let url;
  try { url = new URL(request.url || '/', `http://${request.headers.host || 'localhost'}`); } catch { socket.destroy(); return; }
  const origin = request.headers.origin;
  let sameOrigin = false;
  try { const parsed = new URL(origin); sameOrigin = ['http:', 'https:'].includes(parsed.protocol) && parsed.host === request.headers.host; } catch {}
  if (websocketServer.clients.size >= MAX_CLIENTS || (origin && !sameOrigin && !allowedOrigins.has(origin)) || url.pathname !== '/ws') { socket.destroy(); return; }
  const code = cleanRoomCode(url.searchParams.get('room'));
  if (!code || (!rooms.has(code) && rooms.size >= MAX_ROOMS)) { socket.destroy(); return; }
  const requestedCapacity = Number(url.searchParams.get('max_players'));
  const maxPlayers = Number.isInteger(requestedCapacity) && requestedCapacity >= 2 && requestedCapacity <= 15 ? requestedCapacity : 4;
  websocketServer.handleUpgrade(request, socket, head, ws => websocketServer.emit('connection', ws, code, url.searchParams.get('resume') || '', maxPlayers));
});

websocketServer.on('connection', (ws, code, resumeToken, maxPlayers) => {
  const room = roomFor(code, maxPlayers);
  ws.alive = true;
  ws.on('pong', () => { ws.alive = true; });
  let windowStarted = Date.now(); let messages = 0;
  room.claim(ws, resumeToken);
  ws.on('message', data => {
    if (data.length > MAX_PACKET_BYTES) { ws.close(1009, 'packet too large'); return; }
    if (Date.now() - windowStarted >= 1000) { windowStarted = Date.now(); messages = 0; }
    if (++messages > 20) { ws.close(1008, 'rate exceeded'); return; }
    try {
      const message = JSON.parse(data.toString());
      if (!message || typeof message !== 'object' || Array.isArray(message) || typeof message.type !== 'string') return room.error(ws, 'invalid_message');
      room.act(ws, message);
    } catch { room.error(ws, 'invalid_message'); }
  });
  ws.on('close', () => room.release(ws));
  ws.on('error', () => room.release(ws));
});

setInterval(() => {
  for (const ws of websocketServer.clients) { if (!ws.alive) { ws.terminate(); continue; } ws.alive = false; ws.ping(); }
}, 15_000).unref();
setInterval(() => {
  const now = Date.now();
  for (const [code, room] of rooms) {
    for (const player of room.players) if (player.disconnectedAt && now - player.disconnectedAt > RECONNECT_GRACE_MS) player.token = '';
    const hasSockets = room.players.some(player => room.connected(player)) || room.spectators.size > 0;
    if (!hasSockets && now - room.lastActivity > ROOM_IDLE_MS) rooms.delete(code);
  }
}, 10_000).unref();

httpServer.listen(PORT, HOST, () => console.log(JSON.stringify({ build: BUILD, status: 'listening', host: HOST, port: httpServer.address().port, staticRoot: STATIC_ROOT })));
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => {
  for (const room of rooms.values()) {
    for (const player of room.players) player.socket?.close(1012, 'server restart');
    for (const observer of room.spectators) observer.close(1012, 'server restart');
  }
  httpServer.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 3000).unref();
});
