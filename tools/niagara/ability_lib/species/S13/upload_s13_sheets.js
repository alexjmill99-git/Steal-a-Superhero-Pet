// S13 COPY of tools/niagara/ability_lib/upload_ability_sheets.js (package 4). Changes: receipts go ONLY to
// D:/Roblox/SuperheroPets/ability/S13/niagara/sheets-receipts.json and nothing is copied into the checkout.
//   node D:/Roblox/SuperheroPets/ability/S13/niagara/upload_s13_sheets.js <sheets dir with manifest.json> [S13/Effect,...]
// Uses the checkout's tools/lib/roblox_cloud.js (group 4515569 key); 429s retried as the original.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
// SASP_REPO points at the checkout when this file runs from a copy outside it.
const cloud = require(path.join(process.env.SASP_REPO || path.resolve(__dirname, '../../../../..'), 'tools/lib/roblox_cloud.js'));

const delay = ms => new Promise(resolve => setTimeout(resolve, ms));

async function main() {
  const [sheetDir, only] = process.argv.slice(2);
  if (!sheetDir) throw Error('Usage: node upload_ability_sheets.js <sheets dir> [Library/Effect,...]');
  const manifest = JSON.parse(fs.readFileSync(path.join(sheetDir, 'manifest.json')));
  const chosen = only ? new Set(only.split(',')) : null;
  const receipt = 'D:/Roblox/SuperheroPets/ability/S13/niagara/sheets-receipts.json';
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
        console.log(key, pass, filename, row.assetId);
      }
    }
  }
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
