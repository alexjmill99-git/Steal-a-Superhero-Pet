// Upload or resume the three original starter face textures.
const fs = require('node:fs');
const path = require('node:path');
const cloud = require('./lib/roblox_cloud.js');

async function main() {
  const destination = path.join(cloud.ROOT, 'world/art/Starters/faces/receipts.json');
  const records = fs.existsSync(destination) ? JSON.parse(fs.readFileSync(destination, 'utf8')) : {};
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const write = () => fs.writeFileSync(destination, JSON.stringify(records, null, 2) + '\n');

  for (const name of ['EchowingFace', 'SpringbackFace', 'PrismhornFace']) {
    const asset = cloud.preflight(name, 'Image');
    let record = records[name];
    if (record && record.hash !== asset.hash) {
      throw Error('Face source changed after upload: ' + name);
    }
    if (!record) {
      const operation = await cloud.createAsset(asset, config);
      record = records[name] = { hash: asset.hash, operation: operation.path };
      write();
    }
    if (!record.assetId) {
      const result = await cloud.pollOperation(record.operation, config);
      if (!result.response?.assetId) throw Error(JSON.stringify(result.error || result));
      record.assetId = String(result.response.assetId);
      write();
    }
    const moderation = await cloud.moderationState({ name, type: 'Image', assetId: record.assetId }, config);
    console.log(name, record.assetId, moderation);
  }
}

main().catch(error => {
  console.error(error.message, error.apiMessage || '');
  process.exitCode = 1;
});
