"""pack_ability_lib.py splits keys as Library/Effect; re-key the S50 take's 'Species/S50/<Effect>' rows as
'SpeciesS50/<Effect>' in a sibling take folder (frames copied) so the shared packer runs unchanged."""
import json, shutil, sys
from pathlib import Path
src, dst = Path(sys.argv[1]), Path(sys.argv[2])
res = json.loads((src / "results.json").read_text(encoding="utf-8"))
out = dict(res); out["systems"] = {}
for key, row in res["systems"].items():
    if row.get("status") != "captured":
        print("skip", key, row.get("status")); continue
    effect = key.split("/")[-1]
    new = "SpeciesS50/" + effect
    out["systems"][new] = row
    target = dst / "SpeciesS50" / effect
    if target.exists():
        shutil.rmtree(target)
    shutil.copytree(src / key, target)
    print("re-keyed", key, "->", new)
dst.mkdir(parents=True, exist_ok=True)
(dst / "results.json").write_text(json.dumps(out, indent=1), encoding="utf-8")
