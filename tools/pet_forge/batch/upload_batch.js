// Upload a batch pet's stud-scale rig and its exact reviewed maps as restricted assets, with receipts.
// node tools/pet_forge/batch/upload_batch.js <settings.json> [rig dir] [--dry]
// Uploads <Name>-game-rig-studs.glb (Model, from studs_glb.py; the cloud rig is built from it with
// LoadAsset) and the Color/Normal/Roughness maps (Image). Receipts go to
// tools/pet_forge/species/<ID>-batch-receipts.json keyed RigStuds/Color/Normal/Roughness with the
// sha256, so a rerun of the same bytes is free and a changed file is re-uploaded. make_cloud_args.py
// reads these receipts.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('../../lib/roblox_cloud.js');

async function main() {
  const args = process.argv.slice(2);
  const flag = args.includes('--dry') ? '--dry' : null;
  const [settingsPath, rigArg] = args.filter(a => a !== '--dry');
  const S = JSON.parse(fs.readFileSync(settingsPath));
  const rigDir = rigArg || path.join(S.work, 'tripo-rig');
  const files = [{key: 'RigStuds', type: 'Model', file: path.join(rigDir, `${S.name}-game-rig-studs.glb`), mime: 'model/gltf-binary'}];
  for (const [k, p] of Object.entries(S.rig.maps || {})) files.push({key: k, type: 'Image', file: p, mime: 'image/png'});
  const receipt = path.join(__dirname, '..', 'species', `${S.id}-batch-receipts.json`);
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => fs.writeFileSync(receipt, JSON.stringify(records, null, 2) + '\n');
  const config = flag === '--dry' ? null : cloud.configuration();
  if (config) await cloud.verifyKey(config);
  for (const f of files) {
    const bytes = fs.readFileSync(f.file);
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[f.key];
    if (flag === '--dry') { console.log('DRY', f.key, f.type, path.basename(f.file), hash.slice(0, 12), row && row.hash === hash ? 'cached ' + row.assetId : 'would upload'); continue; }
    if (!row || row.hash !== hash) {
      const name = `${S.name}${f.key}`;
      const request = await cloud.createAsset({type: f.type, name, filename: path.basename(f.file), bytes, mime: f.mime}, config);
      row = records[f.key] = {hash, file: f.file, operation: request.path, at: new Date().toISOString()};
      save();
    }
    if (!row.assetId) {
      const op = await cloud.pollOperation(row.operation, config);
      if (!op.response?.assetId) throw Error(JSON.stringify(op.error || op));
      row.assetId = String(op.response.assetId);
      save();
    }
    console.log(S.id, f.key, row.assetId);
  }
}
main().catch(e => { console.error(e.message, e.apiMessage || ''); process.exitCode = 1; });
