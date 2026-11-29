'use strict';

// node tools/upload_w1_assets.js --check HubPaint CourtPaint
// node tools/upload_w1_assets.js --upload HubPaint CourtPaint
// node tools/upload_w1_assets.js --ids
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const crypto = require('node:crypto');
const { once } = require('node:events');
const { setTimeout: delay } = require('node:timers/promises');
const {
  ROOT, GROUP_ID, SKY_FAMILIES, configuration, verifyKey, preflight, createAsset, pollOperation, moderationState,
} = require('./lib/roblox_cloud');

const ART = path.join(ROOT, 'world/art');
const RECEIPTS = path.join(ART, 'upload-receipts.jsonl');
const IDS = path.join(ART, 'cloud-ids.json');
const FAMILIES = new Set([
  'HubPaint', 'CourtPaint', 'BiomePaint', 'EncounterPaint', 'MarketPaint', 'LodgePaint', 'BlockTerrain',
  'StrengthTraining', 'BlockGates', 'BlockShops',
  'CinderPaint', 'ReclaimPaint', 'ConductorPaint', 'BulwarkPaint', 'MeridianPaint', 'SealPaint',
  ...Object.keys(SKY_FAMILIES),
]);
const SEP = process.platform === 'win32' ? '\\\\.\\pipe\\' : '\0';
const LOCK = SEP + 'superhero-pets-w1-' + crypto.createHash('sha256').update(ROOT).digest('hex').slice(0, 16);

function readReceipts() {
  const records = new Map();
  const bytes = fs.existsSync(RECEIPTS) ? fs.readFileSync(RECEIPTS) : Buffer.alloc(0);
  const end = bytes.lastIndexOf(10) + 1;
  for (const line of bytes.subarray(0, end).toString('utf8').split('\n').filter(Boolean)) {
    const record = JSON.parse(line);
    if (record.creatorId !== GROUP_ID) throw Error('Unexpected creator in the persisted W1 receipt');
    records.set(record.name, record);
  }
  return { records, end, partial: end !== bytes.length };
}

function recordEvent(records, asset, event) {
  const row = {
    name: asset.name, type: asset.type, sha256: asset.hash, creatorId: GROUP_ID,
    at: new Date().toISOString(), ...event,
  };
  fs.appendFileSync(RECEIPTS, JSON.stringify(row) + '\n', { flush: true });
  records.set(row.name, row);
  return row;
}

function idMapping(records) {
  const result = { creator: { type: 'Group', id: GROUP_ID }, models: {}, images: {} };
  for (const row of [...records.values()].sort((a,b) => a.name.localeCompare(b.name))) {
    if (row.status === 'uploaded') {
      result[row.type === 'Image' ? 'images' : 'models'][row.name] = row.assetId;
    }
  }
  return result;
}

function plan(families) {
  if (!families.length || families.some(f => !FAMILIES.has(f)) || families.length !== new Set(families).size) {
    throw Error('Specify distinct export families: ' + [...FAMILIES].join(', '));
  }
  const catalog = JSON.parse(fs.readFileSync(path.join(ART, 'catalog.json'), 'utf8'));
  const assets = [];
  for (const family of families) {
    if (Object.hasOwn(SKY_FAMILIES, family)) {
      const skies = SKY_FAMILIES[family].map(name => preflight(name, 'Image'));
      if (family === 'HighNoonSky') {
        const records = readReceipts().records;
        const hashes = new Set(SKY_FAMILIES.SkyPaint.map(name =>
          records.get(name)?.sha256 || preflight(name, 'Image').hash));
        for (const sky of skies) {
          if (hashes.has(sky.hash)) throw Error('The daylight variant duplicates existing sky bytes: ' + sky.name);
          hashes.add(sky.hash);
        }
      }
      assets.push(...skies);
      continue;
    }
    const names = Object.keys(catalog).filter(name => catalog[name].atlas === family).sort();
    if (!names.length) throw Error('The catalog has no exported models for ' + family);
    assets.push(preflight(family, 'Image'));
    for (const name of names) {
      const triangles = catalog[name].triangles;
      if (!Number.isInteger(triangles) || triangles <= 0 || triangles > 10000 || FAMILIES.has(name)) {
        throw Error('Invalid triangle count or name for ' + name);
      }
      assets.push(preflight(name, 'Model'));
    }
  }
  return assets;
}

async function uploadOne(records, asset, config) {
  let previous = records.get(asset.name);
  if (previous && previous.sha256 !== asset.hash) {
    throw Error('Frozen source changed after the first upload receipt: ' + asset.name);
  }
  if (previous?.status === 'uploaded') return;
  if (previous?.status === 'started') {
    throw Error('An earlier create has no operation receipt. Reconcile it before recreating ' + asset.name);
  }
  if (previous?.status !== 'processing') {
    for (let attempt = 0; ; attempt++) {
      recordEvent(records, asset, { status: 'started' });
      try {
        const created = await createAsset(asset, config);
        previous = recordEvent(records, asset, { status: 'processing', operation: created.path });
        break;
      } catch (error) {
        // A disconnected create may already have reached Roblox. Keep started to
        // prevent duplicate uploads. Explicit 4xx responses rejected the request.
        if (error.httpStatus >= 400 && error.httpStatus < 500) {
          recordEvent(records, asset, {
            status: 'rejected', httpStatus: error.httpStatus, message: error.apiMessage,
          });
          if (error.httpStatus === 429 && attempt < 4) {
            await delay(Math.max(2, Math.min(60, error.retryAfter || 4 * (attempt+1))) * 1000);
            continue;
          }
        }
        throw Error(error.message + (error.apiMessage ? ' — ' + error.apiMessage : ''));
      }
    }
  }
  const completed = await pollOperation(previous.operation, config);
  if (completed.error) {
    const message = String(completed.error.message || 'Operation failed').slice(0, 320);
    recordEvent(records, asset, { status: 'failed', operation: previous.operation, message });
    throw Error(asset.name + ': ' + message);
  }
  const created = completed.response;
  if (!created || !/^\d+$/.test(String(created.assetId)) || created.assetType !== asset.type
      || String(created.creationContext?.creator?.groupId) !== GROUP_ID) {
    throw Error('Unexpected creator, type, or ID in the completed operation for ' + asset.name);
  }
  recordEvent(records, asset, {
    status: 'uploaded', operation: previous.operation, assetId: String(created.assetId),
    revisionId: String(created.revisionId || ''), moderation: created.moderationResult?.moderationState || 'Unknown',
  });
  fs.writeFileSync(IDS, JSON.stringify(idMapping(records), null, 2) + '\n', { flush: true });
  console.log('UPLOADED', asset.type, asset.name, String(created.assetId));
}

async function main([mode, ...families]) {
  if (mode === '--ids') {
    console.log(JSON.stringify(idMapping(readReceipts().records), null, 2));
    return;
  }
  if (mode === '--verify-key') {
    console.log(JSON.stringify(await verifyKey(configuration())));
    return;
  }
  if (!['--check', '--upload', '--refresh'].includes(mode)) {
    throw Error('Expected --check, --upload, --ids, --refresh or --verify-key');
  }
  const assets = mode === '--refresh' ? [] : plan(families);
  if (mode === '--check') {
    for (const a of assets) console.log(a.type, a.name, a.hash, a.bytes.length);
    return;
  }
  // Windows named pipes are exclusive and released by the OS on process death.
  // Keep one writer for both the resumable event log and the derived ID mapping.
  const lock = net.createServer(socket => socket.end());
  lock.listen(LOCK);
  await once(lock, 'listening');
  try {
    const { records, partial, end } = readReceipts();
    if (partial) fs.truncateSync(RECEIPTS, end);
    if (mode === '--refresh') {
      const config = configuration();
      for (const row of records.values()) {
        if (row.status !== 'uploaded' || row.moderation === 'Approved') continue;
        const moderation = await moderationState(row, config);
        if (moderation !== row.moderation) {
          recordEvent(records, { ...row, hash: row.sha256 }, {
            status: 'uploaded', operation: row.operation, assetId: row.assetId, revisionId: row.revisionId, moderation,
          });
        }
      }
      const counts = {};
      for (const row of records.values()) {
        const state = row.status === 'uploaded' ? row.moderation : row.status;
        counts[state] = (counts[state] || 0) + 1;
      }
      console.log('MODERATION', JSON.stringify(counts));
      return;
    }
    for (const a of assets) {
      if (records.has(a.name) && records.get(a.name).sha256 !== a.hash) {
        throw Error('A prepared source changed since its first receipt: ' + a.name);
      }
    }
    const pending = assets.filter(a => records.get(a.name)?.status !== 'uploaded');
    if (pending.length) {
      const config = configuration();
      await verifyKey(config);
      for (const a of pending) await uploadOne(records, a, config);
    }
    fs.writeFileSync(IDS, JSON.stringify(idMapping(records), null, 2) + '\n', { flush: true });
    console.log('COMPLETE', pending.length, 'uploaded,', assets.length - pending.length, 'reused');
  } finally {
    lock.close();
  }
}

main(process.argv.slice(2)).catch(error => {
  console.error(error.code === 'EADDRINUSE' ? 'Another W1 receipt writer is active' : error.message);
  process.exitCode = 1;
});
