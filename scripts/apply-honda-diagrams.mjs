// Dry run: node scripts/apply-honda-diagrams.mjs
// Apply: set ADMIN_TOKEN for the production backend, then add --apply.
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';

const directory = new URL('../catalog/honda-diagram-repair/', import.meta.url);
const base = 'https://wemo-assistant-backend.bidipeppercrap.workers.dev';
const placeholderHash = '54343be1384ea71e44c394001a947a05b2132665227eaa32a512ab9443d431f4';
const args = process.argv.slice(2);
if (args.some(arg => arg !== '--apply')) throw new Error('Expected only --apply or no arguments.');
const apply = args.includes('--apply');
if (apply && !process.env.ADMIN_TOKEN) throw new Error('Set ADMIN_TOKEN for the production backend.');

async function request(path, body) {
  const response = await fetch(base + path, body === undefined ? {} : {
    method: 'POST',
    redirect: 'error',
    headers: { Authorization: 'Bearer ' + process.env.ADMIN_TOKEN, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(path + ' returned HTTP ' + response.status);
  return response;
}

const entries = JSON.parse(await readFile(new URL('manifest.json', directory)));
const assemblies = await (await request('/assemblies')).json();
let pending = 0;
for (const entry of entries) {
  const { machineId, code, name, pageNo } = entry;
  const bytes = await readFile(new URL(entry.image, directory));
  const groupType = code.startsWith('E-') ? 'engine' : 'frame';
  const matches = assemblies.filter(a => a.machineId === machineId && a.code === code);
  if (matches.length > 1) throw new Error('Ambiguous match for ' + entry.image);
  let assembly = matches[0];
  if (entry.assemblyId && (assembly?.id !== entry.assemblyId || assembly?.imageCode !== entry.imageCode)) {
    throw new Error('Replacement target changed for ' + entry.image);
  }
  if (assembly) {
    const response = await fetch(base + '/assemblies/' + assembly.id + '/image');
    if (response.ok) {
      const existing = Buffer.from(await response.arrayBuffer());
      if (bytes.equals(existing)) continue;
      if (!entry.assemblyId || createHash('sha256').update(existing).digest('hex') !== placeholderHash) {
        throw new Error('Existing diagram differs for ' + entry.image);
      }
    } else if (response.status !== 404) {
      throw new Error('Cannot check ' + entry.image + ' (HTTP ' + response.status + ')');
    }
  }
  pending++;
  if (!apply) continue;
  if (!assembly) {
    assembly = await (await request('/assemblies', { machineId, groupType, code, name, pageNo })).json();
  }
  const path = '/assemblies/' + assembly.id + '/image';
  await request(path, {
    imageBase64: bytes.toString('base64'), mediaType: 'image/png',
    width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20),
  });
  const saved = Buffer.from(await (await request(path)).arrayBuffer());
  if (!bytes.equals(saved)) throw new Error('Upload verification failed for ' + entry.image);
  console.log('Verified', entry.model, code);
}
console.log(apply ? 'Uploaded and verified:' : 'Pending images:', pending);
