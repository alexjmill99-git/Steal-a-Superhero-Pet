// Upload the tutorial guidance textures (tools/bake_tutorial_art.py). Receipts allow safe resume.
// Usage: node tools/upload_tutorial_art.js [Name ...]   (names force a re-upload of a revised image)
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('./lib/roblox_cloud.js');
const art = path.resolve(__dirname, '../world/art/Tutorial');
const names = ['RouteChevron', 'TargetArrow', 'ObjectiveCheck'];

async function main() {
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const receipt = path.join(art, 'receipts.json');
  const records = fs.existsSync(receipt) ? JSON.parse(fs.readFileSync(receipt)) : {};
  const save = () => fs.writeFileSync(receipt, JSON.stringify(records, null, 2) + '\n');
  const forced = process.argv.slice(2);
  for (const name of names) {
    const filename = name + '.png';
    const bytes = fs.readFileSync(path.join(art, filename));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[name];
    if (row && hash !== row.hash) {
      if (!forced.includes(name)) throw Error('Revised image needs explicit selection: ' + name);
      (records.previousVersions ||= []).push({name, ...row});
      row = null;
    }
    if (!row) {
      const request = await cloud.createAsset({type: 'Image', name: 'Tutorial' + name, filename, bytes, mime: 'image/png'}, config);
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
