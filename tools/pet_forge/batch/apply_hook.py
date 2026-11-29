"""Route profiled species through BodyPlanPose in a COPY of PetController (batch S6).

python tools/pet_forge/batch/apply_hook.py <PetController.luau in> <out>

Used on the private-duplicate source copy (prepare_private.py). Species without a
BodyPlanProfiles entry keep their current pose code. The same three edits are the
scoped change for the cloud turn at S8.
"""
import sys
from pathlib import Path

s = Path(sys.argv[1]).read_text()
edits = [
    ("local RosterPoses = require(ReplicatedStorage.Shared.Pets.RosterCastPoses)\n",
     "local RosterPoses = require(ReplicatedStorage.Shared.Pets.RosterCastPoses)\nlocal BodyPlanPose = require(ReplicatedStorage.Shared.Pets.BodyPlanPose)\n"),
    ("\t\tslot = move and move.slot,\n\t}\n", "\t\tslot = move and move.slot,\n\t\taction = action,\n\t}\n"),
    ("local function animate(r, now, dt)\n\tnow = poseClock(r, now)\n",
     """local function animate(r, now, dt)
	now = poseClock(r, now)
	if BodyPlanPose.Has(r.species) then
		local phase, load, release = r.cast, 0, 0
		if phase then
			load, release = castWeights(phase, now)
			if now >= phase.release + phase.tail then
				r.cast = nil
			end
		end
		r.bodyPlan = r.bodyPlan or BodyPlanPose.State()
		BodyPlanPose.Apply(r.species, r.bodyPlan, {
			now = now,
			dt = dt,
			travel = r.flight,
			load = load,
			release = release,
			castName = phase and phase.action,
			role = r.role,
			look = r.frame and r.frame.LookVector,
		}, function(name, delta)
			setBone(r, name, delta)
		end)
		return
	end
"""),
]
# A species with a BodyPlanProfiles entry naming its rig (settings rig.rig_name) spawns that
# rig from ReplicatedStorage ahead of the NextTen native template and the atlas body.
edits.append((
    """	local supplied = nativeTemplates[pet.Id]
	local atlas = if supplied then nil else AtlasPetRig.Build(pet.Id)
	local native = supplied or atlas
	local source = native or (if pet.Id == "S02" then template else ReplicatedStorage:FindFirstChild(pet.Rig or ""))
""",
    """	local planRig = BodyPlanPose.RigFor(pet.Id)
	local supplied = if planRig then nil else nativeTemplates[pet.Id]
	local atlas = if supplied or planRig then nil else AtlasPetRig.Build(pet.Id)
	local native = supplied or atlas
	local source = native or planRig or (if pet.Id == "S02" then template else ReplicatedStorage:FindFirstChild(pet.Rig or ""))
"""))
edits.append((
    """	model.Name = (if native then pet.Id else pet.Rig:gsub("Rig$", "")) .. "_" .. r.owner.UserId
""",
    """	model.Name = (if native then pet.Id else (if planRig then planRig.Name else pet.Rig):gsub("Rig$", "")) .. "_" .. r.owner.UserId
"""))
# Bones a body-plan profile drives are animated joints, not sockets, whatever their name
# (Neck, Jaw, Cheek, Leg, Arm, Fin, Spine, Crest...; S11 pilot, 29 Nov).
edits.append((
    """					or bone.Name:match("^Hind")
				then model:GetPivot():ToObjectSpace(bone.WorldCFrame).Rotation""",
    """					or bone.Name:match("^Hind")
					or (BodyPlanPose.Has(pet.Id) and table.find(BodyPlanPose.Get(pet.Id).drives, bone.Name) ~= nil)
				then model:GetPivot():ToObjectSpace(bone.WorldCFrame).Rotation"""))
# A profile `hover.studs` is the follower's total float: the rig's floor pivot sits that far
# above the walking surface, whatever the atlas body's Flying flag says (S41: the atlas
# Flying shortcut had left it at Tuning.PivotHeight 1.45; S27 floats 0.9). In Recovery it rests
# on the ground (ground + 0), so the recovery pose's body_drop is measured from the floor.
edits.append((
    """	if not r.body.Flying then
		goal = CFrame.new(goal.X, ground + r.body.GroundLift, goal.Z) * goal.Rotation
	end
""",
    """	local planHover = BodyPlanPose.Get(r.species)
	planHover = planHover and planHover.hover and planHover.hover.studs
	if planHover then -- a resting floater settles onto the floor in Recovery
		goal = CFrame.new(goal.X, ground + (if role == "Recovery" then 0 else planHover), goal.Z) * goal.Rotation
	elseif not r.body.Flying then
		goal = CFrame.new(goal.X, ground + r.body.GroundLift, goal.Z) * goal.Rotation
	end
"""))
# Giant bodies stay inside the pen fence and rest on an inset bed (S27 pilot, owner size rule 29 Nov).
edits.append(('\t\t\tlocal pos = floor.CFrame:PointToWorldSpace(\n\t\t\t\tVector3.new((bed - 3) * 7, floor.Size.Y / 2 + 0.32, -floor.Size.Z / 2 + 5)\n\t\t\t)', '\t\t\t-- Giant bodies (owner 29 Nov: large animals are large pets) rest inside the pen fence.\n\t\t\tlocal reach = r.body and r.body.BodyRadius or 0\n\t\t\tlocal bedX = math.max(0, floor.Size.X / 2 - reach)\n\t\t\tlocal pos = floor.CFrame:PointToWorldSpace(\n\t\t\t\tVector3.new(math.clamp((bed - 3) * 7, -bedX, bedX), floor.Size.Y / 2 + 0.32, -floor.Size.Z / 2 + math.max(5, reach))\n\t\t\t)'))
edits.append(('\t\tlocal pos = floor.CFrame:PointToWorldSpace(penPad(floor, slot) + offset)', '\t\t-- Giant residents (owner 29 Nov: large animals are large pets) stay inside the pen fence.\n\t\tlocal localPos = penPad(floor, slot) + offset\n\t\tlocal reach = r.body and r.body.BodyRadius or 0\n\t\tlocal limX, limZ = math.max(0, floor.Size.X / 2 - reach), math.max(0, floor.Size.Z / 2 - reach)\n\t\tlocalPos = Vector3.new(math.clamp(localPos.X, -limX, limX), localPos.Y, math.clamp(localPos.Z, -limZ, limZ))\n\t\tlocal pos = floor.CFrame:PointToWorldSpace(localPos)'))
for old, new in edits:
    if new in s or (old not in s and "BodyPlanPose.RigFor" in s):
        continue  # already applied: the checkout carries the S8 cloud PetController since 29 Nov
    if "action = action," in new and "\t\taction = action,\n" in s:
        continue  # the cast timing already carries the action id
    assert s.count(old) == 1, ("hook anchor not found exactly once", old[:60])
    s = s.replace(old, new)
Path(sys.argv[2]).write_text(s)
print("HOOKED", sys.argv[2])
