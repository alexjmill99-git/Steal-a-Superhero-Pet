// Register revised wrapper prints and retain operation receipts for interrupted uploads.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('./lib/roblox_cloud');
const directory = path.join(cloud.ROOT, 'world/art/WorldOnePacks');
const receipt = path.join(directory, 'asset-receipts.json');
const sheets = ['Wrappers1', 'Wrappers2', 'Wrappers3', 'Wrappers4', 'Silhouettes', 'SealedMystery',
  'DispatchSeal', 'DispatchCurl'];

async function main() {
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  function save() {
    fs.writeFileSync(receipt + '.new', JSON.stringify(records, null, 2) + '\n');
    fs.renameSync(receipt + '.new', receipt);
  }
  for (const key of sheets) {
    const filename = key === 'SealedMystery' ? 'covers/Mystery.png' : key + '.png';
    const bytes = fs.readFileSync(path.join(directory, filename));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[key];
    if (!row || row.hash !== hash) {
      const result = await cloud.createAsset({ name: 'World One ' + key, type: 'Image', filename: path.basename(filename), bytes, mime: 'image/png' }, config);
      row = records[key] = { hash, operation: result.path };
      save();
    }
    if (!row.assetId) {
      const result = await cloud.pollOperation(row.operation, config);
      if (!result.response?.assetId) throw Error(JSON.stringify(result.error || result));
      row.assetId = String(result.response.assetId);
      save();
    }
    console.log(key, row.assetId);
  }
  const moduleSource = ['-- Restricted project images registered by upload_world_one_pack_art.js.', 'return {',
    ...sheets.map(key => '  ' + key + ' = "rbxassetid://' + records[key].assetId + '",'), '}', ''].join('\n');
  fs.writeFileSync(path.join(cloud.ROOT, 'src/client/ui/WorldOnePackAssets.luau'), moduleSource);
}

main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
