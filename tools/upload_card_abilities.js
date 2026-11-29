// Upload revised card ability pages (tools/bake_pet_card_abilities.py output) as restricted group
// images. Receipts allow safe resume and record each page's hash, asset id and moderation state.
//   node tools/upload_card_abilities.js <pagesDir> <receipt.json> CardAbility01 CardAbility02 ...
// A page is uploaded only when it is named and its bytes differ from the receipt's last upload.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('./lib/roblox_cloud.js');

async function main() {
  const [pagesDir, receiptPath, ...names] = process.argv.slice(2);
  if (!pagesDir || !receiptPath || names.length === 0) throw Error('Usage: <pagesDir> <receipt.json> <page names>');
  if (!names.every(name => /^CardAbility0[1-4]$/.test(name))) throw Error('Pages are CardAbility01 to CardAbility04');
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  const records = fs.existsSync(receiptPath) ? JSON.parse(fs.readFileSync(receiptPath)) : {};
  const save = () => fs.writeFileSync(receiptPath, JSON.stringify(records, null, 2) + '\n');
  for (const name of names) {
    const filename = name + '.png';
    const bytes = fs.readFileSync(path.join(pagesDir, filename));
    if (!bytes.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex'))) throw Error('Expected a PNG: ' + name);
    const width = bytes.readUInt32BE(16), height = bytes.readUInt32BE(20);
    if (width !== 1024 || height !== 1024) throw Error('Expected a 1024 × 1024 page: ' + name);
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    let row = records[name];
    if (row && row.hash !== hash) {
      (records.previousVersions ||= []).push({ name, ...row });
      row = null;
    }
    if (!row) {
      const request = await cloud.createAsset({ type: 'Image', name: name + 'Recast', filename, bytes, mime: 'image/png' }, config);
      row = records[name] = { name, type: 'Image', hash, operation: request.path, uploadedAt: new Date().toISOString() };
      save();
    }
    if (!row.assetId) {
      const operation = await cloud.pollOperation(row.operation, config);
      if (!operation.response?.assetId) throw Error(JSON.stringify(operation.error || operation));
      row.assetId = String(operation.response.assetId);
      save();
    }
    row.moderation = await cloud.moderationState(row, config).catch(error => 'Unread: ' + error.message);
    save();
    console.log(name, 'rbxassetid://' + row.assetId, row.moderation);
  }
}
main().catch(error => { console.error(error.message, error.apiMessage || ''); process.exitCode = 1; });
