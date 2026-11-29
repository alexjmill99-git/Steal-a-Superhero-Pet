// Upload a forged pet GLB (tools/pet_forge/forge_mesh.py output) as a Model asset.
// node tools/pet_forge/upload_forge.js <S01> <path/to/forge.glb>
// Receipts live beside the species spec so a rerun of the same bytes reuses the asset.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('../lib/roblox_cloud.js');

async function main() {
  const [id, file] = process.argv.slice(2);
  if (!id || !file) throw Error('Usage: upload_forge.js <species id> <forge.glb>');
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const receipt = path.join(__dirname, 'species', id + '-receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => fs.writeFileSync(receipt, JSON.stringify(records, null, 2) + '\n');
  const bytes = fs.readFileSync(file);
  const hash = crypto.createHash('sha256').update(bytes).digest('hex');
  let row = records[hash];
  if (!row) {
    const request = await cloud.createAsset({type: 'Model', name: id + 'Forge', filename: id + 'Forge.glb', bytes,
      mime: 'model/gltf-binary'}, config);
    row = records[hash] = {operation: request.path, uploaded: new Date().toISOString()};
    save();
  }
  if (!row.assetId) {
    const operation = await cloud.pollOperation(row.operation, config);
    if (!operation.response?.assetId) throw Error(JSON.stringify(operation.error || operation));
    row.assetId = String(operation.response.assetId);
    save();
  }
  records.latest = hash;
  save();
  console.log(id, row.assetId);
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
