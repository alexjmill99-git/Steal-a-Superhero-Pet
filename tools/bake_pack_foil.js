// Bake registered RGBA sprites and a scrub-able curl from an upright wrapper.
// node tools/bake_pack_foil.js <transparent master.png> <art output directory>
// Coordinates refer to the teal/gold Dispatch master. The original stays intact.
const fs = require('node:fs/promises');
const path = require('node:path');
const sharp = require('sharp');

const width = 640;
const height = 944;
const stripHeight = 120;
const poseWidth = 256;
const frameCount = 33;
const atlasSize = 1024;

async function saveRGBA(folder, name, pixels, w, h) {
  await sharp(pixels, { raw: { width: w, height: h, channels: 4 } })
    .png().toFile(path.join(folder, name + '.png'));
}

function split(master) {
  const body = Buffer.from(master);
  const seal = Buffer.from(master.subarray(0, width * stripHeight * 4));
  // The original gold crimp ends at row 95. Extend its last embossed rib down to
  // the perforation so neither the seal nor filtered curl frames sample teal ink.
  const firstInkRow = 96;
  const lastRibTop = 83;
  for (let x = 0; x < width; x++) {
    // Irregular perforation, with longer fibres between the fine serrations.
    const edge = Math.round(109 + 2.2 * Math.sin(x * 0.17) + 2.8 * Math.sin(x * 0.051) + 1.4 * Math.sin(x * 0.83));
    for (let y = 0; y < stripHeight; y++) {
      const i = (y * width + x) * 4;
      if (y >= firstInkRow) {
        const t = Math.min(1, (y - firstInkRow) / (edge - firstInkRow - 1));
        const ribY = lastRibTop + Math.round(t * (firstInkRow - 1 - lastRibTop));
        const sample = (ribY * width + x) * 4;
        master.copy(seal, i, sample, sample + 3);
      }
      if (y < edge) {
        body[i + 3] = 0;
      } else {
        seal[i + 3] = 0;
        if (y === edge && body[i + 3] > 0) {
          body[i] = 206;
          body[i + 1] = 180;
          body[i + 2] = 122;
        }
      }
    }
  }
  return { body, seal };
}

function curl(seal, progress) {
  // Inverse texture mapping around a circular bend. The material beyond the
  // crack tip retains its exact rest coordinates. The free end exits tangent
  // to the bend. This preserves strip length through the fold.
  const scale = poseWidth / width;
  const mid = stripHeight * scale / 2;
  const crack = poseWidth * progress;
  const radius = poseWidth * 0.28;
  const limit = 1.36;
  const sin = Math.sin(limit), cos = Math.cos(limit);
  const elbowX = crack - radius * sin;
  const elbowY = mid - radius * (1 - cos);
  const margin = Math.ceil(mid + 3);
  const top = -poseWidth;
  const stride = poseWidth + 2 * margin;
  const rows = poseWidth + Math.ceil(mid * 2) + 3;
  const pixels = Buffer.alloc(stride * rows * 4);
  let left = stride, right = 0, first = rows, last = 0;
  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < stride; x++) {
      const px = x - margin + 0.5, py = y + top + 0.5;
      let u = px, v = py, angle = 0;
      if (px < crack) {
        const dx = crack - px, dy = py - mid + radius;
        angle = Math.atan2(dx, dy);
        if (angle <= limit) {
          u = crack - radius * angle;
          v = mid + Math.hypot(dx, dy) - radius;
        } else {
          angle = limit;
          u = crack - radius * limit + (px - elbowX) * cos + (py - elbowY) * sin;
          v = mid - (px - elbowX) * sin + (py - elbowY) * cos;
        }
      }
      if (u < 0 || v < 0 || u >= poseWidth || v >= mid * 2) continue;
      const sx = Math.min(width-1, Math.max(0, u/scale-0.5));
      const sy = Math.min(stripHeight-1, Math.max(0, v/scale-0.5));
      const ix = Math.floor(sx), iy = Math.floor(sy);
      const fx = sx-ix, fy = sy-iy;
      const a = (iy*width+ix)*4, b = (iy*width+Math.min(width-1, ix+1))*4;
      const nextRow = iy+1 < stripHeight ? 4*width : 0;
      const dest = (y*stride+x)*4;
      // Changing foil normals leave a narrow rolling highlight and a darker lip.
      const shade = 1 - 0.23*Math.sin(angle) + 0.26*Math.exp(-((angle-0.64)**2)/0.025)*Math.min(1, angle*8);
      for (let c = 0; c < 4; c++) {
        const upper = seal[a+c]*(1-fx) + seal[b+c]*fx;
        const lower = seal[a+nextRow+c]*(1-fx) + seal[b+nextRow+c]*fx;
        pixels[dest+c] = Math.min(255, Math.round((upper*(1-fy)+lower*fy)*(c===3 ? 1 : shade)));
      }
      if (pixels[dest+3]) {
        left = Math.min(left,x); right = Math.max(right,x);
        first = Math.min(first,y); last = Math.max(last,y);
      }
    }
  }
  const w = right-left+1, h = last-first+1;
  const trim = Buffer.alloc(w*h*4);
  for (let y=0; y<h; y++) {
    const start = ((first+y)*stride+left)*4;
    pixels.copy(trim,y*w*4,start,start+w*4);
  }
  return { trim, w, h, originX:left-margin, originY:first+top };
}

async function bake(masterPath, folder) {
  await fs.mkdir(folder, { recursive: true });
  const master = await sharp(masterPath).extract({left:60,top:42,width:944,height:1392})
    .resize(width,height,{fit:'fill'}).ensureAlpha().raw().toBuffer();
  const { body, seal } = split(master);
  await saveRGBA(folder,'DispatchBody',body,width,height);
  await saveRGBA(folder,'DispatchSeal',seal,width,stripHeight);
  const frames = Array.from({length:frameCount}, (_,index) => ({index,...curl(seal,index/(frameCount-1))}));
  const placements = [];
  const shelves = [];
  let bottom = 0;
  const atlas = Buffer.alloc(atlasSize*atlasSize*4);
  for (const frame of frames.toSorted((a,b)=>b.h-a.h)) {
    const {w,h,trim,originX,originY} = frame;
    let shelf = shelves.find(row => row.x+w+4 <= atlasSize && h+4 <= row.height);
    if (!shelf) {
      shelf = {x:0,y:bottom,height:h+4};
      bottom += shelf.height;
      shelves.push(shelf);
    }
    if (bottom > atlasSize) throw Error('Foil poses exceed the atlas');
    const x = shelf.x+2, y = shelf.y+2;
    for (let row=0;row<h;row++) trim.copy(atlas,((y+row)*atlasSize+x)*4,row*w*4,(row+1)*w*4);
    placements[frame.index] = [x,y,w,h,originX,originY];
    shelf.x += w+4;
  }
  await saveRGBA(folder,'DispatchCurl',atlas,atlasSize,atlasSize);
  await fs.writeFile(path.join(folder,'poses.json'),JSON.stringify(placements));
  console.log('Baked body, seal and',frames.length,'registered poses in',bottom,'atlas rows');
}
bake(...process.argv.slice(2)).catch(error=>{console.error(error.message); process.exitCode=1;});
