// Upload the checked Niagara bake to the project group. Resume an interrupted operation by rerunning.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('./lib/roblox_cloud.js');

async function main() {
  const [manifestFile, look] = process.argv.slice(2);
  if (!manifestFile || !['ground', 'crest', 'all'].includes(look)) {
    throw Error('Usage: node tools/upload_enemy_sheets.js <manifest.json> ground|crest|all');
  }
  const { looks } = JSON.parse(fs.readFileSync(manifestFile));
  const directory = path.join(cloud.ROOT, 'world/art/EnemyVFX');
  const receipt = path.join(directory, 'sheets-receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  fs.mkdirSync(directory, { recursive: true });
  function save() {
    fs.writeFileSync(receipt + '.new', JSON.stringify(records, null, 2) + '\n');
    fs.renameSync(receipt + '.new', receipt);
  }
  for (const [key, entry] of Object.entries(looks).sort()) {
    if (look !== 'all' && !key.split('/')[1].startsWith(look)) continue;
    if (entry.status !== 'baked') throw Error('Unfinished bake for ' + key);
    const filename = path.basename(entry.sheet);
    const bytes = fs.readFileSync(path.resolve(path.dirname(manifestFile), entry.sheet));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    if (hash !== entry.sha256) throw Error('Bake digest differs for ' + filename);
    let row = records[filename];
    if (row?.hash !== hash) {
      const history = { ...row?.history };
      if (row) history[row.hash] = { operation: row.operation, assetId: row.assetId };
      let version = history[hash];
      if (!version) {
        const request = await cloud.createAsset({ type: 'Image', name: path.parse(filename).name,
          bytes, filename, mime: 'image/png' }, config);
        version = { operation: request.path };
      }
      delete history[hash];
      row = records[filename] = { hash, ...version };
      if (Object.keys(history).length) row.history = history;
      save();
    }
    if (!row.assetId) {
      const operation = await cloud.pollOperation(row.operation, config);
      if (!operation.response?.assetId) throw Error(JSON.stringify(operation.error || operation));
      row.assetId = String(operation.response.assetId);
      save();
    }
    console.log(key, row.assetId);
  }
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
