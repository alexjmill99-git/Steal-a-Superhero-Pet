// Upload the shared pet stud maps (tools/pet_forge/make_stud_maps.py output) as Image assets.
// node tools/pet_forge/upload_stud_maps.js [dir]
// Receipts in tools/pet_forge/stud-map-receipts.json make reruns of the same bytes free.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('../lib/roblox_cloud.js');

async function main() {
  const dir = process.argv[2] || 'D:/Roblox/SuperheroPets/pet-forge/shared';
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const receipt = path.join(__dirname, 'stud-map-receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => fs.writeFileSync(receipt, JSON.stringify(records, null, 2) + '\n');
  for (const name of ['PetStudColor', 'PetStudNormal', 'PetStudRoughness']) {
    const bytes = fs.readFileSync(path.join(dir, name + '.png'));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[name];
    if (!row || row.hash !== hash) {
      const request = await cloud.createAsset({type: 'Image', name, filename: name + '.png', bytes, mime: 'image/png'}, config);
      row = records[name] = {hash, operation: request.path};
      save();
    }
    if (!row.assetId) {
      const operation = await cloud.pollOperation(row.operation, config);
      if (!operation.response?.assetId) throw Error(JSON.stringify(operation.error || operation));
      row.assetId = String(operation.response.assetId);
      save();
    }
    console.log(name, row.assetId);
  }
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
