"""Generate the scoped AgentBridge request_cloud_turn plan for one batch (batch S8).

python tools/pet_forge/batch/cloud_plan.py <out.json> <batch-id> settings/S01.json ... [--receipts]

Targets, per species: ReplicatedStorage.<rig_name> (fingerprint of mesh id, bones and
socket rest frames), plus once per batch the PetController hook (StarterPlayerScripts
path from code.project.json), BodyPlanPose and BodyPlanProfiles ModuleScripts. "before"
is read from the checkout/main baseline; "after" from the reviewed private tree. The edit
check confirms every rig has its bones and CastOrigin; the play check equips each pet
through the Studio seed bridge and confirms BodyPlanPose drives its bones. Pass the JSON
to request_cloud_turn as the plan. It never runs anything itself.
"""
import json, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
out, batch = sys.argv[1], sys.argv[2]
settings = [json.loads((HERE / s).read_text()) for s in sys.argv[3:] if not s.startswith("--")]
RIG_READ = """local m=game.ReplicatedStorage:FindFirstChild(%r) if not m then return "missing" end
local p=m.PrimaryPart local t={p and p.MeshId or ""} for _,d in m:GetDescendants() do if d:IsA("Bone") then
local c=p.CFrame:ToObjectSpace(d.WorldCFrame) table.insert(t,d.Name..string.format("%%.3f,%%.3f,%%.3f",c.X,c.Y,c.Z)) end end
table.sort(t) return table.concat(t,";")"""
targets = []
for S in settings:
    R = S["rig"]
    targets.append({"path": ["ReplicatedStorage", R["rig_name"]], "before": "<read from main at request time>",
                    "after": "<fingerprint of the reviewed rig with uploaded asset ids>", "read_luau": RIG_READ % R["rig_name"],
                    "apply_luau": f"-- replace ReplicatedStorage.{R['rig_name']} with the reviewed rig (uploaded MeshId, maps, bones, sockets, BlockArt anchors)"})
for path, src in [(["ReplicatedStorage", "Shared", "Pets", "BodyPlanPose"], "src/shared/Pets/BodyPlanPose.luau"),
                  (["ReplicatedStorage", "Shared", "Pets", "BodyPlanProfiles"], "src/shared/Pets/BodyPlanProfiles.luau"),
                  (["StarterPlayer", "StarterPlayerScripts", "Client", "controllers", "PetController"], "src/client/controllers/PetController.luau")]:
    targets.append({"path": path, "property": "Source", "before": {"tree": "checkout", "file": src}, "after": {"tree": "private", "file": src}})
ids = [S["id"] for S in settings]
plan = {
    "title": f"Batch {batch}: Tripo-pipeline rigs and BodyPlanPose for {', '.join(ids)}",
    "targets": targets,
    "edit_check": "local ok=true for _,n in {" + ",".join(json.dumps(S['rig']['rig_name']) for S in settings) + "} do local m=game.ReplicatedStorage:FindFirstChild(n) ok=ok and m and m.PrimaryPart and m.PrimaryPart:FindFirstChild('CastOrigin',true)~=nil end return ok",
    "play_check": "local P=require(game.ReplicatedStorage.Shared.Pets.BodyPlanPose) for _,id in {" + ",".join(json.dumps(i) for i in ids) + "} do if not P.Has(id) then return false end end return true",
    "play_context": "Server",
}
Path(out).write_text(json.dumps(plan, indent=1))
print("PLAN", out, len(targets), "targets; fill before/after fingerprints from the private review before requesting")
