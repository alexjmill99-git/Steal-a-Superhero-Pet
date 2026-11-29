// Upload only the two starter rigs and the starter Niagara sheets. Receipts allow safe resume.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('./lib/roblox_cloud.js');
const art = path.resolve(__dirname, '../world/art/Starters');
const rigs = ['Springback', 'Prismhorn'];
const sheets = ['SpringJab','PressureWave','RatchetReturn','DoubleWind','Unstrung',
  'PrismRam','SplitBarrier','FacetHinge','BevelLock','VaultOfFacets',
  'EchoSweep','ResonantBurst','NeedleNote','EchoFan','OverdriveChorus'];

async function main() {
  const mode = process.argv[2];
  if (!['rigs', 'sheets'].includes(mode)) throw Error('Choose rigs or sheets');
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const model = mode === 'rigs';
  const receipt = path.join(art, mode + '-receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => fs.writeFileSync(receipt, JSON.stringify(records, null, 2) + '\n');
  for (const name of model ? rigs : sheets) {
    const filename = name + (model ? '.glb' : '.png');
    const bytes = fs.readFileSync(path.join(art, filename));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[name];
    if (row && hash !== row.hash) {
      if (model || !process.argv.slice(3).includes(name)) throw Error('Revised image needs explicit selection: ' + name);
      (records.previousVersions ||= []).push({name, ...row});
      row = null;
    }
    if (!row) {
      const request = await cloud.createAsset({type: model ? 'Model' : 'Image', name, filename, bytes,
        mime: model ? 'model/gltf-binary' : 'image/png'}, config);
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

