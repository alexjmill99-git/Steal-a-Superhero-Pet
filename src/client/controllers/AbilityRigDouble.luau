--!strict
-- AbilityRigDouble: a creature double for an ability, copied from a companion's own body (soft-hero retrofit F4,
-- chunk B, claude-retrofit-f4b-1208). Replaces creature constructs built from Ball and Block parts.
--
--   local Rig = require(controllers.AbilityRigDouble)
--   local d = Rig.FromCompanion(model, { name = "L04ToadDouble", parent = folder })  -- nil when no body is found
--   Rig.Place(d, CFrame.lookAlong(foot, face), scale)    -- foot centre at the frame; scale = multiple of the pet's size
--   Rig.SetAlpha(d, 0.3)                                  -- each part keeps its own base transparency
--   Rig.Destroy(d)
--
-- Herds and prides (S20's 30 gazelles, S29's 21 lynxes) use one frozen snapshot per pose, never live rigs:
--   local snap = Rig.Snapshot(model, { pose = { HindL = CFrame.Angles(...) } })  -- cached by the caller per pose
--   for i = 1, 30 do herd[i] = Rig.Copy(snap, { parent = folder }) end
-- A snapshot keeps the companion's current bone pose (plus any `pose` overrides, in the same delta form
-- PetController's setBone writes). Copies are anchored, non-colliding, non-queryable, shadowless and have no
-- scripts, GUIs, prompts, sounds, emitters or animator, so nothing drives them after the copy: a skinned mesh
-- holds the pose its Bone.Transform values give it. Bone.Transform is not carried by Clone, so Copy re-applies it.
--
-- Body kinds:
--   mesh  a Tripo mesh rig (one or more skinned MeshParts and their Bones). The gate counts MeshParts as authored.
--   block the older BlockArt parts. They are plain Parts, so the gate's plainPrimitive counts any over 1.5 studs.
-- Scaling: Model:ScaleTo scales parts and bone offsets; a pose's translation is scaled here to match.

local AbilityRigDouble = {}

export type Double = {
	model: Model,
	kind: string,
	parts: { { part: BasePart, alpha: number } },
	bones: { { bone: Bone, transform: CFrame } },
	across: number, -- largest horizontal extent at scale 1, studs
	height: number,
	scale: number,
	baseScale: number,
}

local PARK = CFrame.new(0, -4096, 0)
local STRIP = {
	"LuaSourceContainer", "GuiBase3d", "LayerCollector", "ProximityPrompt", "ClickDetector", "Sound", "ParticleEmitter",
	"Beam", "Trail", "Light", "Highlight", "Humanoid", "AnimationController", "Animator", "Constraint", "JointInstance",
	"WeldConstraint", "ValueBase", "Fire", "Smoke", "Sparkles", "ForceField",
}

local function strippable(d: Instance): boolean
	for _, c in STRIP do
		if d:IsA(c) then
			return true
		end
	end
	return false
end

-- The visible body of a companion: its skinned mesh rig, else its BlockArt.
local function bodyKind(model: Model): (string?, Instance?)
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") and d.MeshId ~= "" and d.Transparency < 0.95 and d:FindFirstChildWhichIsA("Bone", true) then
			return "mesh", model
		end
	end
	local art = model:FindFirstChild("BlockArt")
	if art then
		return "block", art
	end
	for _, d in model:GetDescendants() do -- a skinned mesh whose bones sit on another part
		if d:IsA("MeshPart") and d.MeshId ~= "" and d.Transparency < 0.95 then
			return "mesh", model
		end
	end
	return nil, nil
end

local function bonesOf(root: Instance): { Bone }
	local out = {}
	for _, d in root:GetDescendants() do
		if d:IsA("Bone") then
			table.insert(out, d)
		end
	end
	return out
end

-- Copies `source` (the companion model or its BlockArt) frozen in its current pose, framed at the foot centre with
-- the companion's heading (-Z forward). `frame` is the companion's root rotation.
local function freeze(kind: string, source: Instance, frame: CFrame, opts: { [string]: any }?): Double?
	local o = opts or {}
	local srcBones = bonesOf(source)
	local copy = source:Clone()
	local dstBones = bonesOf(copy)
	local double = Instance.new("Model")
	double.Name = o.name or "RigDouble"
	local bones = {}
	if #srcBones == #dstBones then
		for i, b in dstBones do
			local t = srcBones[i].Transform
			local delta = o.pose and o.pose[b.Name]
			if delta then
				t = t * delta
			end
			table.insert(bones, { bone = b, transform = t })
		end
	end
	local parts = {}
	local hidden = {}
	local inv = frame:Inverse()
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, d in copy:GetDescendants() do
		if strippable(d) then
			d:Destroy()
		end
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow, d.Massless = true, false, false, false, false, true
			d.LocalTransparencyModifier = 0
			local visible = d.Transparency < 0.95 and (kind == "block" or d:IsA("MeshPart"))
			if visible then
				table.insert(parts, { part = d, alpha = d.Transparency })
				local rel = inv * d.CFrame
				local half = d.Size / 2
				local e = Vector3.new(
					math.abs(rel.RightVector.X) * half.X + math.abs(rel.UpVector.X) * half.Y + math.abs(rel.LookVector.X) * half.Z,
					math.abs(rel.RightVector.Y) * half.X + math.abs(rel.UpVector.Y) * half.Y + math.abs(rel.LookVector.Y) * half.Z,
					math.abs(rel.RightVector.Z) * half.X + math.abs(rel.UpVector.Z) * half.Y + math.abs(rel.LookVector.Z) * half.Z)
				lo, hi = lo:Min(rel.Position - e), hi:Max(rel.Position + e)
			elseif kind == "mesh" and not d:FindFirstChildWhichIsA("Bone", true) and not d:FindFirstChildWhichIsA("BasePart", true) and not (copy:IsA("Model") and d == copy.PrimaryPart) then
				table.insert(hidden, d) -- a mesh rig's invisible helper part: not needed in a frozen copy
			else
				d.Transparency = 1
			end
		end
	end
	for _, d in hidden do
		d:Destroy()
	end
	if #parts == 0 then
		copy:Destroy()
		double:Destroy()
		return nil
	end
	if copy:IsA("Model") then
		for _, c in copy:GetChildren() do
			c.Parent = double
		end
		copy:Destroy()
	else
		copy.Parent = double
	end
	for _, b in bones do
		b.bone.Transform = b.transform
	end
	local size = hi - lo
	double.WorldPivot = frame * CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local baseScale = if source:IsA("Model") then (source :: Model):GetScale() else 1
	double:PivotTo(PARK)
	double.Parent = o.parent
	return {
		model = double, kind = kind, parts = parts, bones = bones,
		across = math.max(size.X, size.Z, 0.1), height = size.Y, scale = 1, baseScale = baseScale,
	}
end

-- A double of the companion's body, frozen in the pose it holds now. nil if the model has no visible body.
function AbilityRigDouble.FromCompanion(model: Model?, opts: { [string]: any }?): Double?
	if not model or not model.Parent then
		return nil
	end
	local kind, source = bodyKind(model)
	local root = model.PrimaryPart
	if not kind or not source or not root then
		return nil
	end
	return freeze(kind, source, root.CFrame.Rotation, opts)
end

-- A frozen snapshot for a herd: the same as FromCompanion, parked and unparented. Copy it per member.
function AbilityRigDouble.Snapshot(model: Model?, opts: { [string]: any }?): Double?
	local o = table.clone(opts or {})
	o.parent = nil
	return AbilityRigDouble.FromCompanion(model, o)
end

-- One herd member from a snapshot: a clone with the frozen pose re-applied (Clone does not carry Bone.Transform).
function AbilityRigDouble.Copy(snap: Double, opts: { [string]: any }?): Double
	local o = opts or {}
	local model = snap.model:Clone()
	if o.name then
		model.Name = o.name
	end
	local parts, bones = {}, {}
	local srcParts = {}
	for i, e in snap.parts do
		srcParts[e.part] = i
	end
	local srcList, dstList = snap.model:GetDescendants(), model:GetDescendants()
	for i, d in dstList do
		local s = srcList[i]
		if d:IsA("BasePart") and s and srcParts[s] then
			table.insert(parts, { part = d, alpha = snap.parts[srcParts[s]].alpha })
		end
	end
	local dstBones = bonesOf(model)
	for i, b in dstBones do
		local src = snap.bones[i]
		if src then
			b.Transform = src.transform
			table.insert(bones, { bone = b, transform = src.transform })
		end
	end
	model.Parent = o.parent
	return {
		model = model, kind = snap.kind, parts = parts, bones = bones,
		across = snap.across, height = snap.height, scale = snap.scale, baseScale = snap.baseScale,
	}
end

-- Foot centre at `frame` (-Z forward), `scale` times the pet's size. Rescaling re-applies the pose with its
-- translation scaled, the way PetController's setBone does.
function AbilityRigDouble.Place(d: Double, frame: CFrame, scale: number?)
	local k = scale or d.scale
	if math.abs(k - d.scale) > 0.002 * d.scale then
		d.model:ScaleTo(d.baseScale * k)
		for _, b in d.bones do
			local t = b.transform
			b.bone.Transform = CFrame.new(t.Position * k) * t.Rotation
		end
		d.scale = k
	end
	d.model:PivotTo(frame)
end

function AbilityRigDouble.SetAlpha(d: Double, a: number)
	for _, e in d.parts do
		e.part.Transparency = 1 - (1 - e.alpha) * (1 - math.clamp(a, 0, 1))
	end
end

function AbilityRigDouble.Destroy(d: Double?)
	if d and d.model then
		d.model:Destroy()
	end
end

return AbilityRigDouble
