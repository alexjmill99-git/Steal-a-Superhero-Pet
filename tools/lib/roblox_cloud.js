'use strict';

// Adapted from FloorFight's Open Cloud uploader. This project sends only its
// own Blender exports and baked color maps to the same creator.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { parseEnv } = require('node:util');
const { setTimeout: delay } = require('node:timers/promises');

const ROOT = path.resolve(__dirname, '../..');
const API = 'https://apis.roblox.com/assets/v1/';
const GROUP_ID = '4515569';
const FORMATS = {
  Model: { directory: 'meshes', extension: '.fbx', mime: 'model/fbx' },
  Image: { directory: 'textures', extension: '.png', mime: 'image/png' },
};
const SKY_FAMILIES = {
  SkyPaint: ['SkyHorizon', 'SkyZenith', 'SkyNadir'],
  HighNoonSky: ['DaylightHorizon', 'DaylightZenith'],
};
const SKY_IMAGES = new Set(Object.values(SKY_FAMILIES).flat());

function configuration() {
  const names = ['ROBLOX_API_KEY', 'ROBLOX_CREATOR_TYPE', 'ROBLOX_CREATOR_ID'];
  const files = process.env.ROBLOX_ASSET_ENV
    ? [path.resolve(process.env.ROBLOX_ASSET_ENV)]
    : [path.join(ROOT, '.env.local'), path.resolve(ROOT, '../FloorFight/.env.local')];
  const envFile = names.every(key => process.env[key]) ? null : files.find(file => fs.existsSync(file));
  const values = envFile ? parseEnv(fs.readFileSync(envFile, 'utf8')) : {};
  const read = key => process.env[key] || values[key];
  if (read('ROBLOX_CREATOR_TYPE') !== 'Group' || read('ROBLOX_CREATOR_ID') !== GROUP_ID) {
    throw Error('Expected FloorFight asset creator Group ' + GROUP_ID);
  }
  const apiKey = read('ROBLOX_API_KEY');
  if (!apiKey) throw Error('Missing ROBLOX_API_KEY in the environment or creator configuration');
  return { apiKey, groupId: GROUP_ID };
}

async function verifyKey({ apiKey, groupId }) {
  const response = await fetch('https://apis.roblox.com/api-keys/v1/introspect', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ apiKey }),
    signal: AbortSignal.timeout(30000),
    redirect: 'error',
  });
  if (!response.ok) throw Error('Key introspection HTTP ' + response.status);
  const payload = await response.json();
  const scope = (payload.scopes || []).find(s => s.name === 'asset'
    && (s.groupIds || []).some(id => id === '*' || String(id) === groupId)
    && ['read', 'write'].every(action => (s.operations || []).includes(action)));
  if (!payload.enabled || payload.expired !== false || !scope) {
    throw Error('Enabled group asset read/write scope is required');
  }
  return { creatorType: 'Group', creatorId: groupId, assetRead: true, assetWrite: true };
}

function preflight(name, type) {
  if (!/^[A-Za-z][A-Za-z0-9_]{0,75}$/.test(name)) throw Error('Invalid authored asset name');
  const format = FORMATS[type];
  if (!format) throw Error('Unsupported W1 asset type');
  const expected = path.join(fs.realpathSync(ROOT), 'world/art', format.directory);
  const folder = fs.realpathSync(expected);
  if (path.relative(expected, folder) !== '') throw Error('Asset export directory points outside the project');
  const filename = name + format.extension;
  const file = fs.realpathSync(path.join(folder, filename));
  if (path.dirname(file) !== folder) throw Error('Asset source escapes the export folder');
  const bytes = fs.readFileSync(file);
  if (!bytes.length || bytes.length > 20_000_000) throw Error(filename + ' exceeds the supported file size');
  if (type === 'Image') {
    if (bytes.length < 24 || !bytes.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex'))
        || bytes.toString('ascii', 12, 16) !== 'IHDR') {
      throw Error('Expected an authored PNG: ' + name);
    }
    const width = bytes.readUInt32BE(16), height = bytes.readUInt32BE(20);
    const isSky = SKY_IMAGES.has(name);
    if (width !== height || width === 0 || width >= 8000 || (!isSky && width !== 512)) {
      throw Error('Unexpected image dimensions for ' + name + ': ' + width + ' × ' + height);
    }
  } else if (bytes.toString('ascii', 0, 20) !== 'Kaydara FBX Binary  ') {
    throw Error('Expected a binary Blender FBX: ' + name);
  }
  const hash = crypto.createHash('sha256').update(bytes).digest('hex');
  return { name, type, filename, bytes, hash, mime: format.mime };
}

function operationUrl(operation) {
  if (!/^operations\/[A-Za-z0-9_-]+$/.test(operation)) throw Error('Invalid Roblox operation path');
  return API + operation;
}

async function createAsset(asset, { apiKey, groupId }) {
  const form = new FormData();
  form.set('request', JSON.stringify({
    assetType: asset.type,
    displayName: 'Superhero Pets - ' + asset.name,
    description: 'Original World 1 expedition artwork for Steal a Superhero Pet.',
    creationContext: { creator: { groupId }, assetPrivacy: 'Restricted', expectedPrice: 0 },
  }));
  form.set('fileContent', new Blob([asset.bytes], { type: asset.mime }), asset.filename);
  const response = await fetch(API + 'assets', {
    method: 'POST', headers: { 'x-api-key': apiKey }, body: form,
    signal: AbortSignal.timeout(60000), redirect: 'error',
  });
  if (!response.ok) {
    const failure = Error('Roblox create HTTP ' + response.status + ' for ' + asset.name);
    failure.httpStatus = response.status;
    const body = await response.json().catch(() => ({}));
    failure.apiMessage = String(body.message || body.errors?.[0]?.message || '').slice(0, 320);
    failure.retryAfter = Number(response.headers.get('retry-after')) || 0;
    throw failure;
  }
  const receipt = await response.json();
  operationUrl(receipt.path);
  return receipt;
}

async function pollOperation(operation, { apiKey }) {
  for (let attempt = 0; attempt < 90; attempt++) {
    const response = await fetch(operationUrl(operation), {
      headers: { 'x-api-key': apiKey }, signal: AbortSignal.timeout(30000), redirect: 'error',
    });
    if (response.status === 429 || response.status >= 500) {
      const seconds = Number(response.headers.get('retry-after')) || 3;
      await delay(Math.min(60, Math.max(2, seconds)) * 1000);
      continue;
    }
    if (!response.ok) throw Error('Read operation HTTP ' + response.status);
    const receipt = await response.json();
    if (receipt.done) return receipt;
    await delay(1500);
  }
  throw Error('Operation is still processing. Resume the saved operation with the same upload command.');
}

async function moderationState(row, { apiKey, groupId }) {
  if (!/^\d+$/.test(row.assetId)) throw Error('Invalid asset receipt for ' + row.name);
  const response = await fetch(API + 'assets/' + row.assetId, {
    headers: { 'x-api-key': apiKey }, signal: AbortSignal.timeout(30000), redirect: 'error',
  });
  if (!response.ok) throw Error('Read metadata HTTP ' + response.status + ' for ' + row.name);
  const meta = await response.json();
  if (String(meta.assetId) !== row.assetId || String(meta.creationContext?.creator?.groupId) !== groupId
      || meta.assetType !== row.type) {
    throw Error('Unexpected asset metadata for ' + row.name);
  }
  return meta.moderationResult?.moderationState || 'Unknown';
}

module.exports = {
  ROOT, GROUP_ID, SKY_FAMILIES, configuration, verifyKey, preflight, createAsset, pollOperation, moderationState,
};
