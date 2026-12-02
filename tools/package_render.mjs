#!/usr/bin/env node
import assert from 'node:assert/strict';
import { cp, mkdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const sourceSite = resolve(root, 'site');
const releaseDir = resolve(root, 'dist/.release');
const target = resolve(root, 'render-site');

for (const name of ['index.wasm', 'index.pck']) {
  const file = resolve(releaseDir, name);
  const info = await stat(file).catch(() => null);
  assert.ok(info?.isFile() && info.size > 0, `Missing verified release artifact: dist/.release/${name}`);
}
await stat(resolve(sourceSite, 'index.html'));
await rm(target, { recursive: true, force: true });
await mkdir(target, { recursive: true });
await cp(sourceSite, target, { recursive: true });
for (const name of ['index.wasm', 'index.pck']) {
  await cp(resolve(releaseDir, name), resolve(target, name));
}

const htmlPath = resolve(target, 'index.html');
let html = await readFile(htmlPath, 'utf8');
for (const name of ['index.wasm', 'index.pck']) {
  const pattern = new RegExp(`("${name}":")[^"]+(" )?`);
  const exactPattern = new RegExp(`("${name}":")[^"]+(" )?`);
  assert.match(html, exactPattern, `The prepared HTML must map ${name}`);
  const mapEntry = new RegExp(`("${name}":")[^"]+(?=")`);
  html = html.replace(mapEntry, `$1/${name}`);
}
assert.ok(!html.includes('/manus-storage/public/game/sha256/'), 'Manus-specific game asset URLs remain in Render HTML');
await writeFile(htmlPath, html);
console.log(`[render-package] ready: render-site/ contains ${((await stat(resolve(target, 'index.wasm'))).size / 1048576).toFixed(1)} MiB WASM and local PCK`);
