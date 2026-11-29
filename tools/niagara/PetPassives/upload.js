// Receipts persist before polling so a timeout can resume the same upload.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const cloud = require('../../lib/roblox_cloud');
async function upload() {
  const dir = path.join(cloud.ROOT, 'world/art/PetPassives');
  const ledger = path.join(dir, 'receipts.json');
  const records = fs.existsSync(ledger) ? JSON.parse(fs.readFileSync(ledger)) : {};
  const { pages } = JSON.parse(fs.readFileSync(path.join(dir, process.argv[2] || 'manifest.json')));
  const config = cloud.configuration();
  await cloud.verifyKey(config);
  function save() {
    fs.writeFileSync(ledger + '.new', JSON.stringify(records, null, 2) + '\n');
    fs.renameSync(ledger + '.new', ledger);
  }
  for (const [filename, page] of Object.entries(pages)) {
    const bytes = fs.readFileSync(path.join(dir, filename));
    const hash = crypto.createHash('sha256').update(bytes).digest('hex');
    if (hash !== page.sha256) throw Error('Unexpected sheet digest ' + filename);
    if (records[filename]?.hash !== hash) {
      const op = await cloud.createAsset({type:'Image',name:path.parse(filename).name,bytes,filename,mime:'image/png'},config);
      records[filename] = { hash, operation:op.path };
      save();
    }
    const entry = records[filename];
    if (!entry.assetId) {
      const op = await cloud.pollOperation(entry.operation,config);
      if (!op.response?.assetId) throw Error(JSON.stringify(op.error || op));
      entry.assetId = String(op.response.assetId);
      save();
    }
    console.log(filename, entry.assetId);
  }
}
upload().catch(e=>{ console.error(e.message,e.apiMessage || ''); process.exitCode=1; });

