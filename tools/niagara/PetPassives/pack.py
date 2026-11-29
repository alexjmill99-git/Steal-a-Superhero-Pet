"""Pack GPU captures verbatim. Run with uv run --with pillow python pack.py <takes> <project>."""
import hashlib
import json
from pathlib import Path
import shutil
import sys
from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE.parent),str(HERE)]
from motifs import RECIPES

REPO = HERE.parents[2]
OUT = REPO / "world/art/PetPassives"
CONTENT = REPO / "tools/niagara/Content/PetPassives"


def pack(takes, project):
    OUT.mkdir(parents=True, exist_ok=True)
    source = {}
    for take in sorted(takes.glob("*/results.json")):
        record = json.loads(take.read_text())
        for key, data in record["layers"].items():
            source[key] = (take.parent, record["engine"], data)
    ids = list(RECIPES)
    manifest = {}
    for start in range(0,len(ids),2):
        group = ids[start:start+2]
        if any(f"{id}/{kind}" not in source for id in group for kind in ("Aura","Trail")):
            continue
        filename = "PetPassives_" + "_".join(group) + ".png"
        page = Image.new("RGBA", (1024,1024))
        layers = {}
        for index, species in enumerate(group):
            for side, kind in enumerate(("Aura","Trail")):
                key = f"{species}/{kind}"
                take, engine, data = source[key]
                offset = [side*512, index*512]
                first = None
                moves = False
                for i in range(16):
                    with Image.open(take/key/f"frame_{i:02}.png") as img:
                        assert img.mode == "RGBA" and img.size == (128,128)
                        alpha = img.getchannel("A")
                        assert alpha.getbbox() and alpha.getextrema()[0] == 0
                        if first is None:
                            first = img.copy()
                        else:
                            moves |= ImageChops.difference(first,img).convert("RGB").getbbox() is not None or ImageChops.difference(first,img).getchannel("A").getbbox() is not None
                        page.paste(img,(offset[0]+i%4*128,offset[1]+i//4*128))
                if not moves:
                    raise ValueError(f"Frozen take: {key}")
                layers[key] = {**data,"offset":offset,"engine":engine}
                folder = CONTENT/species
                folder.mkdir(parents=True,exist_ok=True)
                for prefix in ("NS_","M_"):
                    asset = project/"Content/PetPassives"/species/f"{prefix}{species}{kind}.uasset"
                    shutil.copyfile(asset,folder/asset.name)
        page.save(OUT/filename)
        manifest[filename] = {"sha256":hashlib.sha256((OUT/filename).read_bytes()).hexdigest(),"layers": layers}
    (OUT/"manifest.json").write_text(json.dumps({"cell":128,"grid":[4,4],"sheetSize":1024,"pages":manifest},indent=2)+"\n")
    print(len(manifest),"pages packed")


if __name__=="__main__":
    pack(*map(Path,sys.argv[1:]))

