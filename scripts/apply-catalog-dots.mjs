// Default: validate the local package. --apply adds missing rows to production.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile} from 'node:fs/promises';

const base = 'https://wemo-assistant-backend.bidipeppercrap.workers.dev';
const args = process.argv.slice(2);
const apply = args.length === 1 && args[0] === '--apply';
const validateFile = args.length === 2 && args[0] === '--validate';
assert(!args.length || apply || validateFile, 'Usage: node scripts/apply-catalog-dots.mjs [--validate FILE | --apply]');
const file = validateFile ? args[1] : new URL('../catalog/dot-repair/diagram-dots.json', import.meta.url);
const plan = JSON.parse(await readFile(file));
const checked = new Set();
let count = 0;
for (const entry of plan) {
  assert(!checked.has(entry.assemblyId) && /^[\w-]+$/.test(entry.assemblyId));
  checked.add(entry.assemblyId);
  assert.match(entry.imageSha256, /^[0-9a-f]{64}$/);
  const points = new Set();
  for (const dot of entry.dots) {
    assert(dot.ref && (Boolean(dot.assemblyItemId) !== Boolean(dot.sourceItem)));
    if (dot.sourceItem) assert(dot.sourceItem.number && dot.sourceItem.description);
    assert([dot.x, dot.y].every(n => Number.isFinite(n) && n > 0 && n < 1));
    const point = [dot.ref, dot.x, dot.y].join('/');
    assert(!points.has(point));
    points.add(point);
    count++;
  }
}
console.log(`Validated ${count} local dots on ${plan.length} diagrams.`);
if (!apply) process.exit(0);
const token = process.env.ADMIN_TOKEN || (await readFile(new URL('../.env.production-admin-token', import.meta.url), 'utf8')).trim();
assert(token, 'A production ADMIN_TOKEN is required.');

const hash = data => createHash('sha256').update(data).digest('hex');
const idFor = (...fields) => 'catalog-dot-' + hash(JSON.stringify(fields)).slice(0, 32);
const numberCache = new Map();
async function request(path, options = {}, allowMissing = false) {
  const res = await fetch(base + path, {redirect: 'error', signal: AbortSignal.timeout(90000), ...options});
  if (res.status === 404 && allowMissing) return null;
  if (!res.ok) throw new Error(`${path} returned HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
  return res;
}
async function saveRows(tables) {
  const counts = Object.entries(tables).filter(([, rows]) => rows.size);
  if (!counts.length) return;
  const now = Date.now();
  const rows = Object.fromEntries(counts.map(([name, values]) => [name,
    Array.from(values.values(), row => ({...row, createdAt: now, updatedAt: now})),
  ]));
  const res = await request('/admin/restore', {
    method: 'POST', headers: {Authorization: 'Bearer ' + token, 'Content-Type': 'application/json'},
    body: JSON.stringify({version: 1, tables: rows, images: []}),
  });
  const result = await res.json();
  assert(result.ok);
  for (const [name, values] of counts) assert.equal(result.counts[name], values.size);
}
async function resolveSource(source, tables) {
  const number = source.number;
  if (numberCache.has(number)) {
    const id = numberCache.get(number);
    assert(!source.partId || source.partId === id, 'Catalog part number changed: ' + number);
    return id;
  }
  const response = await request('/parts?number=' + encodeURIComponent(number), {}, true);
  let partId;
  if (response) {
    const part = await response.json();
    assert(part && !part.deletedAt && part.numbers.some(n => n.value === number && !n.deletedAt));
    assert(!source.partId || part.id === source.partId, 'Catalog part number changed: ' + number);
    partId = part.id;
  } else {
    assert(!source.partId, 'Catalog part number disappeared: ' + number);
    partId = idFor('part', number);
    tables.parts.set(partId, {id: partId, nameRaw: source.description});
    const id = idFor('number', number);
    tables.partNumbers.set(id, {id, partId, value: number, kind: 'oem', isPrimary: true});
  }
  numberCache.set(number, partId);
  return partId;
}
let verified = 0, skipped = 0;
for (const entry of plan) {
  const path = '/assemblies/' + entry.assemblyId;
  const full = await (await request(path + '/full')).json();
  assert.equal(full.assembly.code, entry.code);
  assert.equal(full.assembly.deletedAt, null);
  assert.equal(hash(Buffer.from(await (await request(path + '/image')).arrayBuffer())), entry.imageSha256, 'Image has changed: ' + path);
  const tables = {parts: new Map(), partNumbers: new Map(), assemblyItems: new Map(), dots: new Map()};
  const expected = new Map();
  for (const dot of entry.dots) {
    const items = full.items.filter(i => i.refNo === dot.ref);
    assert(items.length <= 1, 'Ambiguous reference: ' + path + '/' + dot.ref);
    const item = items[0];
    const itemId = dot.assemblyItemId ?? idFor('item', entry.assemblyId, dot.ref);
    if (item && item.id !== itemId) { skipped++; continue; }
    if (!item) {
      assert(dot.sourceItem, 'Previously known item disappeared: ' + itemId);
      const basePartId = await resolveSource(dot.sourceItem, tables);
      tables.assemblyItems.set(itemId, {id: itemId, assemblyId: entry.assemblyId, refNo: dot.ref, basePartId,
        note: 'Diagram reference. Check the source catalog for variant-specific fitment.'});
    }
    const id = idFor('dot', itemId, dot.x, dot.y);
    if (item?.dots.some(d => d.id !== idFor('dot', itemId, d.x, d.y))) { skipped++; continue; }
    if (!item?.dots.some(d => d.id === id)) tables.dots.set(id, {id, assemblyItemId: itemId, x: dot.x, y: dot.y});
    expected.set(id, {itemId, x: dot.x, y: dot.y});
  }
  await saveRows(tables);
  const after = tables.dots.size ? await (await request(path + '/full')).json() : full;
  for (const item of after.items) for (const d of item.dots) {
    const target = expected.get(d.id);
    if (!target) continue;
    assert(target.itemId === item.id && target.x === d.x && target.y === d.y);
    expected.delete(d.id);
    verified++;
  }
  assert.equal(expected.size, 0, 'Missing dots after upload: ' + path);
}
console.log(`Verified ${verified} live dots. Skipped ${skipped} positions with intervening edits.`);
