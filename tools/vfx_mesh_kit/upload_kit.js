'use strict';

// Upload the VFX mesh kit FBX files (world/art/VfxMeshKit/meshes/<Name>.fbx) as Model assets
// to the project's asset creator, the same Open Cloud path and key as tools/lib/roblox_cloud.js.
//   node tools/vfx_mesh_kit/upload_kit.js            upload every new or changed FBX
//   node tools/vfx_mesh_kit/upload_kit.js Name ...   only those
//   node tools/vfx_mesh_kit/upload_kit.js --ids      print the name -> model id JSON for read_kit_meshes.luau
// Receipts: world/art/VfxMeshKit/upload-receipts.json, keyed by name. Unchanged bytes reuse their asset.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { setTimeout: delay } = require('node:timers/promises');
const cloud = require('../lib/roblox_cloud.js');

const KIT = path.join(cloud.ROOT, 'world/art/VfxMeshKit');
const MESHES = path.join(KIT, 'meshes');
const RECEIPTS = path.join(KIT, 'upload-receipts.json');
const API = 'https://apis.roblox.com/assets/v1/';

function load() { return fs.existsSync(RECEIPTS) ? JSON.parse(fs.readFileSync(RECEIPTS, 'utf8')) : {}; }
function save(records) {
  const sorted = Object.fromEntries(Object.keys(records).sort().map(k => [k, records[k]]));
  fs.writeFileSync(RECEIPTS, JSON.stringify(sorted, null, 1) + '\n');
}

function readAsset(name) {
  if (!/^[A-Za-z][A-Za-z0-9]{0,60}$/.test(name)) throw Error('Invalid kit mesh name ' + name);
  const file = path.join(MESHES, name + '.fbx');
  const bytes = fs.readFileSync(file);
  if (bytes.toString('ascii', 0, 20) !== 'Kaydara FBX Binary  ') throw Error('Expected a binary Blender FBX: ' + name);
  if (bytes.length > 20_000_000) throw Error(name + ' exceeds the supported file size');
  return { name, bytes, hash: crypto.createHash('sha256').update(bytes).digest('hex') };
}

async function create(asset, { apiKey, groupId }) {
  for (let attempt = 0; attempt < 6; attempt++) {
    const form = new FormData();
    form.set('request', JSON.stringify({
      assetType: 'Model',
      displayName: 'Superhero Pets VFX - ' + asset.name,
      description: 'Original VFX mesh kit shape with its outline shell, for Steal a Superhero Pet abilities.',
      creationContext: { creator: { groupId }, assetPrivacy: 'Restricted', expectedPrice: 0 },
    }));
    form.set('fileContent', new Blob([asset.bytes], { type: 'model/fbx' }), asset.name + '.fbx');
    const response = await fetch(API + 'assets', {
      method: 'POST', headers: { 'x-api-key': apiKey }, body: form,
      signal: AbortSignal.timeout(60000), redirect: 'error',
    });
    if (response.status === 429 || response.status >= 500) {
      const wait = Math.min(60, Math.max(3, Number(response.headers.get('retry-after')) || 5 * (attempt + 1)));
      console.log(asset.name, 'HTTP', response.status, '- retrying in', wait, 's');
      await delay(wait * 1000);
      continue;
    }
    if (!response.ok) {
      const body = await response.json().catch(() => ({}));
      throw Error('Roblox create HTTP ' + response.status + ' for ' + asset.name + ': '
        + String(body.message || body.errors?.[0]?.message || '').slice(0, 300));
    }
    const receipt = await response.json();
    if (!/^operations\/[A-Za-z0-9_-]+$/.test(receipt.path)) throw Error('Unexpected operation path');
    return receipt.path;
  }
  throw Error('Rate limited too long for ' + asset.name);
}

async function main() {
  const args = process.argv.slice(2);
  const records = load();
  if (args[0] === '--ids') {
    const ids = {};
    for (const [name, row] of Object.entries(records)) if (row.modelId) ids[name] = row.modelId;
    console.log(JSON.stringify(ids));
    return;
  }
  const names = args.length ? args : fs.readdirSync(MESHES).filter(f => f.endsWith('.fbx')).map(f => f.slice(0, -4)).sort();
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const pending = [];
  for (const name of names) {
    const asset = readAsset(name);
    let row = records[name];
    if (row && row.sha256 === asset.hash && (row.modelId || row.operation)) {
      if (!row.modelId) pending.push(name);
      continue;
    }
    const previous = row && row.modelId ? { sha256: row.sha256, modelId: row.modelId, at: row.at } : undefined;
    const operation = await create(asset, config);
    records[name] = { sha256: asset.hash, operation, at: new Date().toISOString(), creatorGroupId: config.groupId,
      ...(previous ? { previous } : {}) };
    save(records);
    pending.push(name);
    console.log('created', name, operation);
    await delay(400);
  }
  for (const name of pending) {
    const row = records[name];
    const op = await cloud.pollOperation(row.operation, config);
    if (!op.response?.assetId) throw Error(name + ': ' + JSON.stringify(op.error || op).slice(0, 300));
    row.modelId = String(op.response.assetId);
    save(records);
    console.log(name, row.modelId);
  }
  console.log('done', Object.values(records).filter(r => r.modelId).length, 'models with ids');
}

main().catch(error => { console.error(error.message); process.exitCode = 1; });
