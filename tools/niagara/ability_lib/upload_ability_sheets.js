// Upload the packed ability library sheets to the project group and keep receipts. Rerun to resume.
//   node tools/niagara/ability_lib/upload_ability_sheets.js <sheets dir with manifest.json> [Library/Effect,...]
// Copies each uploaded PNG to world/art/AbilityLib/sheets/ and records the asset id per file (by SHA-256) in
// world/art/AbilityLib/sheets-receipts.json. Uses tools/lib/roblox_cloud.js (group 4515569 key).
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('../../lib/roblox_cloud.js');

const delay = ms => new Promise(resolve => setTimeout(resolve, ms));

async function main() {
  const [sheetDir, only] = process.argv.slice(2);
  if (!sheetDir) throw Error('Usage: node upload_ability_sheets.js <sheets dir> [Library/Effect,...]');
  const manifest = JSON.parse(fs.readFileSync(path.join(sheetDir, 'manifest.json')));
  const chosen = only ? new Set(only.split(',')) : null;
  const directory = path.join(cloud.ROOT, 'world/art/AbilityLib');
  const copies = path.join(directory, 'sheets');
  fs.mkdirSync(copies, { recursive: true });
  const receipt = path.join(directory, 'sheets-receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => {
    fs.writeFileSync(receipt + '.new', JSON.stringify(records, null, 2) + '\n');
    fs.renameSync(receipt + '.new', receipt);
  };
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  for (const [key, entry] of Object.entries(manifest.systems).sort()) {
    if (chosen && !chosen.has(key) && !chosen.has(key.split('/')[0])) continue;
    const groups = [...Object.entries(entry.passes),
      ...Object.entries(entry.streak || {}).map(([pass, info]) => [pass + '_up', info])];
    for (const [pass, info] of groups) {
      for (const [index, filename] of info.files.entries()) {
        const bytes = fs.readFileSync(path.join(sheetDir, filename));
        const hash = crypto.createHash('sha256').update(bytes).digest('hex');
        if (hash !== info.sha256[index]) throw Error('Digest differs from the manifest for ' + filename);
        let row = records[filename];
        if (row?.hash !== hash) {
          const history = { ...row?.history };
          if (row?.assetId) history[row.hash] = { assetId: row.assetId };
          const name = path.parse(filename).name;
          let request;
          for (let attempt = 0; ; attempt++) {
            try {
              request = await cloud.createAsset({ type: 'Image', name, bytes, filename, mime: 'image/png' }, config);
              break;
            } catch (error) {
              if (error.httpStatus === 429 && attempt < 8) {
                await delay(Math.max(5, error.retryAfter || 10) * 1000);
                continue;
              }
              throw error;
            }
          }
          row = records[filename] = { hash, operation: request.path, system: key, pass };
          if (Object.keys(history).length) row.history = history;
          save();
        }
        if (!row.assetId) {
          const operation = await cloud.pollOperation(row.operation, config);
          if (!operation.response?.assetId) throw Error(JSON.stringify(operation.error || operation));
          row.assetId = String(operation.response.assetId);
          save();
        }
        fs.copyFileSync(path.join(sheetDir, filename), path.join(copies, filename));
        console.log(key, pass, filename, row.assetId);
      }
    }
  }
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
