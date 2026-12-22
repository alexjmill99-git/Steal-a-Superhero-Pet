--!nonstrict
-- S43 Eclipsa species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s43-1201).
--
-- Kit: Shared.Pets.AbilityKits.S43 (roster-2 "S43 Eclipsa": light and dark in one body, Tier 3, Rapid). Template: S35
-- Luckdial and S50 Sevenbell (atlas bodies). This module draws what is specific to the species on top of the Cast
-- Director's shared spectacle stack: the eclipse meter (a sun disc over the ocelot's head that a black moon covers hit by
-- hit), the claw crescents (black crescents with gold corona edges), the falling crescent blade, the umbra edge, the ring
-- of gold fire, the Totality sky (one per client: black moon, white corona, copper horizon, dark field), the hero meshes
-- (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S43EclipsaNiagara, library "Eclipsa") and the cast performance of the AtlasPetRig ocelot. The avatar's body
-- belongs to the universal cast clip (AvatarCastAnimator); S43 only lights a crescent glint at that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S43". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Hook: abilityKit.hook.wind = { counter = "Eclipse", before, count, need, spent, scale } (S01's spend + scale op). A spent
-- cast ("totality") is drawn in darkness and every hero is drawn x scale. Floor art always takes its size from the
-- published (already scaled and wall-clipped) footprint, so the drawn front matches the server's (law 10).
-- Body: performances are keyed by anatomical channel through CHANNELS (channel -> atlas group). A later skinned rig for
-- S43 (the rebuild is at S0) is a map edit plus the S13 bone seam.
-- Law 11: every construct and pooled mesh fades through GroundReaction.WarningFactor each frame.
--
-- Studio test entry: S43.Debug(), S43.LayerLog(), S43.WaitFreeze(), S43.Bench(), S43.Stats through S43StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local S43 = {}

local KIT_ID = "S43"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad

local function optional(parent, name)
	local module = parent and parent:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok then result else nil
end

local controllers = script.Parent and script.Parent.Parent
if not (controllers and controllers:FindFirstChild("CastDirector")) and player then
	-- A Studio hot-reload copy lives outside the controllers folder; find the live one.
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
if Pool and Pool.Prewarm then
	-- The construct stand-ins (G06 retrofit) take these from the first cast on; load the templates up front so a
	-- cast's set-up never yields on a mesh load.
	task.spawn(function()
		pcall(Pool.Prewarm, { "SphereShell", "GlassPane" }, 0)
	end)
end
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local LIB = "Eclipsa" -- species Niagara library (S43EclipsaNiagara, registered as AbilityLibrary.Eclipsa)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S43EclipsaNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 248, 226) -- kit core: warm corona white
local GOLD = Color3.fromRGB(238, 150, 34) -- corona gold for Neon (kit saturated 255,186,46 renders lemon in Neon)
local GOLD_HOT = Color3.fromRGB(255, 222, 128)
local UMBRA = Color3.fromRGB(38, 24, 40) -- kit dark: umbra violet-brown (alpha haze, outline shells, the black moon)
local UMBRA_DEEP = Color3.fromRGB(24, 15, 27) -- the moon's face and the crescents' bodies (umbra, not grey-black)
local COPPER = Color3.fromRGB(214, 104, 56) -- kit accent: eclipse copper (the Q's dominant light)
local COPPER_DEEP = Color3.fromRGB(120, 52, 30)
local TINT = { emissive = GOLD, core = CORE, dark = UMBRA }
local COPPERTINT = { emissive = COPPER, core = CORE, dark = UMBRA }
local WHITETINT = { emissive = GOLD_HOT, core = CORE, dark = UMBRA }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, spent = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S43/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S43.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(castId)
	if Director and Director.Clock then
		local ok, value = pcall(Director.Clock, castId)
		if ok and type(value) == "number" then
			return value
		end
	end
	return serverNow()
end

local function clamp01(x)
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 2.5)
end

local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

-- 1 inside [a, b], ramping in over `fin` and out over `fout`.
local function envelope(t, a, b, fin, fout)
	if t < a or t > b then
		return 0
	end
	return math.min(clamp01((t - a) / math.max(1e-3, fin)), clamp01((b - t) / math.max(1e-3, fout)))
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-3 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function rightOf(direction)
	return Vector3.new(-direction.Z, 0, direction.X)
end

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

local function qualityOf(st)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return "Reduced"
	end
	return st.quality or "Full"
end

local function cameraPos()
	local camera = Workspace.CurrentCamera
	return camera and camera.CFrame.Position
end

-- Horizontal unit vector from `position` toward the camera (fallback: back along the cast).
local function towardCamera(position, fallback)
	local cam = cameraPos()
	return if cam then unitFlat(cam - position, fallback) else (fallback or Vector3.zAxis)
end

local function cameraFacing(position)
	local cam = cameraPos()
	if not cam then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, cam)
end

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality, spent = st.spent,
			clocks = { release = st.releaseAt - st.windupAt, contact = st.contactAt - st.windupAt, tail = st.tailUntil - st.windupAt }, layers = {} }
		st.layerLog = log
		layerLogs[st.castId] = log
		table.insert(layerOrder, st.castId)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local rel = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		row = { first = rel, peak = rel, last = rel, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local PARK = CFrame.new(0, -4096, 0)
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 12
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	st.meshes[h] = true
	return h
end

local function free(st, h)
	if h and st.meshes[h] then
		st.meshes[h] = nil
		pcall(function()
			h:Release()
		end)
	end
end

local function hide(h)
	if h then
		h:SetTransparency(1)
	end
end

-- Mesh kit geometry used here (Shared.Vfx.MeshKit: nativeSize and pivot, normalised, from the box centre).
local KIT = {
	CrescentThick = { n = Vector3.new(1, 0.07017, 0.4358), p = Vector3.new(0, 0, 0.48237) },
	CrescentThin = { n = Vector3.new(1, 0.01915, 0.43152), p = Vector3.new(0, 0, 0.34973) },
	ClawCut3 = { n = Vector3.new(0.76711, 1, 0.02595), p = Vector3.new(-0.00166, 0, 0) },
	CutLine = { n = Vector3.new(1, 0.03392, 0.02396), p = Vector3.zero },
	RingWall = { n = Vector3.new(1, 0.38314, 1), p = Vector3.new(0, -0.19157, 0) },
	RingTorus = { n = Vector3.new(1, 0.104, 1), p = Vector3.zero },
	ShockDisc = { n = Vector3.new(1, 0.065, 1), p = Vector3.new(0, -0.0325, 0) },
	PillarColumn = { n = Vector3.new(0.48226, 1, 0.48226), p = Vector3.new(0, -0.5, 0) },
	StarBurst = { n = Vector3.new(1, 0.93489, 0.12488), p = Vector3.zero },
	WaveFront = { n = Vector3.new(1, 0.29049, 0.33558), p = Vector3.new(0, -0.14524, 0.43589) },
	StreakSheaf = { n = Vector3.new(0.34, 0.1811, 1), p = Vector3.zero },
}

-- Pivot frame that puts the mesh's box centre at `centre` (a CFrame) for a mesh of size `size` (studs).
local function pivotFor(name, centre, size)
	local k = KIT[name]
	if not k then
		return centre
	end
	local off = Vector3.new(k.p.X * size.X / k.n.X, k.p.Y * size.Y / k.n.Y, k.p.Z * size.Z / k.n.Z)
	return centre * CFrame.new(off)
end

-- Uniform size from the mesh's largest native axis (= 1).
local function sized(name, k)
	return KIT[name].n * k
end

-- A crescent (mesh lies in its XZ plane, bulges toward -Z) whose chord runs along `chord` and bulges toward `bulge`.
local function crescentFrame(centre, chord, bulge)
	local a = chord.Unit
	local b = (bulge - a * bulge:Dot(a))
	b = if b.Magnitude > 1e-3 then b.Unit else UP
	return CFrame.fromMatrix(centre, a, a:Cross(b))
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

local function speciesBurst(st, effect, opts, poolId)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts, poolId)
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S43Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────
local function companionModel(userId)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == KIT_ID then
			return model
		end
	end
	return nil
end

-- Sockets are Attachments on the atlas body and Bones on the skinned EclipsaRig (rebuild b05); both answer .WorldPosition.
local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
	if found and found:IsA("Bone") then
		return { WorldPosition = found.TransformedWorldCFrame.Position }
	end
	return if found and found:IsA("Attachment") then found else nil
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

local function casterRoot(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		return model and model:GetPivot() -- the skinned rig has no PrimaryPart
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

-- The casting point: the ocelot's right forepaw (CastOrigin; CastOriginL/R for the left/right paw) or the avatar's
-- right hand. Followed every frame.
local function socketPos(st, which)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, which or "CastOrigin") or findAttachment(model, "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
	else
		local _, hand = avatarParts(st.userId)
		if hand then
			return hand.Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 1.5 else (st.origin or Vector3.zero) + UP * 2
end

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorBelow(position)
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S43Sky", "EnemyActors" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	floorParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, floorParams)
	return if hit then hit.Position else position
end

-- ── Cast performance, keyed by channel: the skinned EclipsaRig (cloud, rebuild b05) or the AtlasPetRig ocelot ──────
-- Performances write anatomical channels (spine, head, foreL, ...) as model-space rotations (-Z forward, +X right;
-- positive pitch raises the front of a part, positive yaw turns it left) plus a root motion about ROOT_PIVOT.
-- Skinned rig (S13's seam on HaildrumRig): BONE_MAP turns each channel into weighted bones; deltas compose onto the
-- per-bone basis PetController's setBone uses, multiplied onto bones BodyPlanPose drives (profile.drives) and written
-- absolutely on the rest, which reset when no cast poses them. Atlas body: CHANNELS maps channels to rigid groups,
-- re-posed at Character + 2 after PetController's BulkMoveTo. A new rig is a map edit.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	foreL = { { "FrontL", 0.6 }, { "FrontLowerL", 0.4 } },
	foreR = { { "FrontR", 0.6 }, { "FrontLowerR", 0.4 } },
	hindL = { { "HindL", 1 } },
	hindR = { { "HindR", 1 } },
	tail = { { "TailBase", 0.5 }, { "TailArc", 0.3 }, { "TailTip", 0.2 } },
	-- jaw, earL, earR: EclipsaRig has no jaw or ear bones; those channels are atlas-only.
}
local ROOT_BONE = "Body"
local CHANNELS = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	earL = "EarL",
	earR = "EarR",
	foreL = "ForeL",
	foreR = "ForeR",
	hindL = "HindL",
	hindR = "HindR",
	tail = "Tail",
}
local ROOT_PIVOT = Vector3.new(0, 0, 2.4) -- the hips (model space): rears and crouches turn about them

local GROUP_CHANNEL = {}
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end

local rigs = setmetatable({}, { __mode = "k" })

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Skinned plan rig (S13's boneRigFor): per mapped bone its model-pivot basis and whether BodyPlanPose drives it.
local function boneRigFor(model)
	local bones = {}
	local meshes = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		elseif d:IsA("MeshPart") then
			table.insert(meshes, d)
		end
	end
	if not bones[ROOT_BONE] then
		return nil
	end
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, got = pcall(BodyPlanPose.Get, species)
		profile = ok and got or nil
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { kind = "bones", model = model, map = {}, touched = {}, art = meshes, scale = (profile and profile.Scale) or 1,
		profiled = profile ~= nil }
	local function entry(name, weight)
		local bone = bones[name]
		if not bone then
			return nil
		end
		local rest = pivotInv * restWorld(bone)
		local basis = rest.Rotation
		return { bone = bone, weight = weight, basis = basis, inv = basis:Inverse(), driven = driven[name] == true, rest = rest.Position }
	end
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local e = entry(target[1], target[2])
			if e then
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], e)
			end
		end
	end
	rig.root = entry(ROOT_BONE, 1)
	return rig
end

local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		rig = boneRigFor(model)
		if rig then
			rigs[model] = rig
		end
		return rig
	end
	if not articulation or not art or not model.PrimaryPart then
		return nil
	end
	local groups, byPivot = {}, {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(pivot.Name)
		if motor and pieces then
			local g = { name = pivot.Name, pivot = pivot, parentPart = motor.Part0, pieces = {} }
			for _, part in pieces:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(g.pieces, part)
				end
			end
			byPivot[pivot] = g
			table.insert(groups, g)
		end
	end
	for _, g in groups do
		g.parent = byPivot[g.parentPart]
	end
	local function depth(g)
		local d = 0
		local p = g.parent
		while p do
			d += 1
			p = p.parent
		end
		return d
	end
	table.sort(groups, function(a, b)
		return depth(a) < depth(b)
	end)
	local parts, count = {}, 0
	for _, g in groups do
		count += 1 + #g.pieces
	end
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count, art = {} }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
			table.insert(rig.art, piece)
		end
	end
	rigs[model] = rig
	return rig
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame, hidden = 0..1 }
local function applyBonePose(rig, motion)
	local seen = {}
	local function put(e, d)
		local local_ = e.inv * d * e.basis
		if e.driven then
			e.bone.Transform = e.bone.Transform * local_
		else
			e.bone.Transform = local_
			rig.touched[e.bone] = true
			seen[e.bone] = true
		end
	end
	-- Root motion about ROOT_PIVOT, expressed at the root bone's origin: translation M*b - b, rotation of M.
	local rootD = nil
	if motion.root and rig.root then
		local p = motion.rootPivot or Vector3.zero
		local M = CFrame.new(p) * motion.root * CFrame.new(-p)
		local b = rig.root.rest
		rootD = CFrame.new((M * b - b) * rig.scale) * M.Rotation
	end
	for channel, entries in rig.map do
		local d = motion[channel]
		if channel == "spine" and rootD then
			d = if d then rootD * d else rootD
		end
		if d then
			for _, e in entries do
				put(e, if e.weight == 1 then d else CFrame.identity:Lerp(d, e.weight))
			end
		end
	end
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		applyBonePose(rig, motion)
		local hidden = motion.hidden or 0
		if hidden > 0.01 or rig.hidden then
			for _, piece in rig.art do
				piece.LocalTransparencyModifier = hidden
			end
			rig.hidden = if hidden > 0.01 then true else nil
		end
		return
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	if motion.root then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * motion.root * p:Inverse() * modelFrame:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m = motion[GROUP_CHANNEL[g.name] or g.name]
		local d = parentDelta
		if m then
			local pv = g.pivot.CFrame
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * g.pivot.CFrame
		for _, piece in g.pieces do
			n += 1
			frames[n] = d * piece.CFrame
		end
	end
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	-- Umbra edge: the ocelot runs unseen inside the shadow (LocalTransparencyModifier only; restored when no cast hides it).
	local hidden = motion.hidden or 0
	if hidden > 0.01 or rig.hidden then
		for _, piece in rig.art do
			piece.LocalTransparencyModifier = hidden
		end
		rig.hidden = if hidden > 0.01 then true else nil
	end
end

local function poseAdd(motion, name, cf, w)
	if not name or w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Channel pose: poseCh(motion, "foreR", rot(...), w).
local function poseCh(motion, channel, cf, w)
	poseAdd(motion, channel, cf, w)
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local wind = kit.hook and kit.hook.wind
	local spent = type(wind) == "table" and wind.spent == true
	local st = {
		castId = payload.castId,
		kit = kit,
		slot = kit.slot,
		beat = kit.beat,
		finisher = kit.finisher == true,
		kind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		species = caster.species or kit.speciesId,
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = kit.parts or {},
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		resolved = false,
		wind = wind,
		spent = spent,
		scale = if spent then (tonumber(wind.scale) or 1) else 1,
		constructs = {},
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local finishState -- forward

-- Law 11: inside an active enemy warning, player layers keep 35% opacity. The column under a point is tested no lower
-- than the floor (batch 1 B7): a part sunk below the floor still fades.
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function columnOpacity(position, floorY)
	if floorY and position.Y < floorY then
		position = Vector3.new(position.X, floorY + 0.5, position.Z)
	end
	return warningOpacity(position)
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- Sets a pooled mesh's transparency through law 11 at its own position (and a floor-clamped column test).
-- Tests the mesh's pivot and, when given, its body centre (a crescent's or a front's pivot sits off its body).
local function law11Set(h, transparency, floorY, at)
	if not h then
		return
	end
	local k = columnOpacity(h:GetPivot().Position, floorY)
	if at then
		k = math.min(k, columnOpacity(at, floorY))
	end
	h:SetTransparency(fadeTo(transparency, k))
end

-- ── Cast constructs: plain anchored parts posed together (moon and sun discs, eyes, curtain panels) ─────────
local Construct = {}
Construct.__index = Construct

-- Soft-hero retrofit (G06, 9 Dec): each construct part is a pooled kit mesh behind a stand-in that answers the
-- Part fields the moves use (CFrame, Position, Size, Color, Transparency). Upright Cylinder discs are flattened
-- SphereShell lenses (Z along the disc normal, 4.5% wider, as S47); Ball parts are SphereShells at the size a Ball
-- draws (its smallest axis); Block panels are GlassPanes (bottom-edge pivot). Neon stays Neon; SmoothPlastic is set
-- after Acquire. Each construct owns a pool castId, released by Destroy. A part the pool refuses stays a plain Part.
local kitSerial = 0
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Position = true, Size = "_size", Color = "_color", Transparency = "_t", Name = "_name" }

local function kitBox(shape, cf, size)
	if shape == Enum.PartType.Cylinder then
		local d = math.max(size.Y, size.Z) * 1.045
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(d, d, math.max(size.X, 0.05))
	elseif shape == Enum.PartType.Ball then
		local d = math.min(size.X, size.Y, size.Z)
		return cf, Vector3.new(d, d, d)
	end
	return cf * CFrame.new(0, -size.Y / 2, 0), size -- GlassPane pivots on its bottom edge
end

function KitPart.__index(self, k)
	local f = KIT_FIELDS[k]
	if f == true then
		return rawget(self, "_cf").Position
	elseif f then
		return rawget(self, f)
	end
	return KitPart[k]
end

function KitPart.__newindex(self, k, v)
	if k == "CFrame" or k == "Size" then
		rawset(self, if k == "CFrame" then "_cf" else "_size", v)
		local pivot, size = kitBox(self._shape, self._cf, self._size)
		if size ~= self._meshSize then
			rawset(self, "_meshSize", size)
			self._h:SetSize(size)
		end
		self._h:PivotTo(pivot)
	elseif k == "Color" then
		rawset(self, "_color", v)
		self._h:SetColor(v)
	elseif k == "Transparency" then
		rawset(self, "_t", v)
		self._h:SetTransparency(v)
	else
		rawset(self, k, v)
	end
end

local function kitPart(spec, poolId)
	if not Pool then
		return nil
	end
	local name = if spec.shape == Enum.PartType.Block then "GlassPane" else "SphereShell"
	local material = spec.material or Enum.Material.SmoothPlastic
	local ok, h = pcall(Pool.Acquire, name, {
		castId = poolId, quality = "Full", lifetime = math.huge, outline = false, cframe = PARK,
		material = if material == Enum.Material.Neon then material else Enum.Material.Neon, color = spec.color, transparency = 1,
	})
	if not ok or not h then
		return nil
	end
	if material ~= Enum.Material.Neon then
		h.Part.Material = material
	end
	return setmetatable({ _h = h, _shape = spec.shape or Enum.PartType.Block, _cf = PARK, _size = spec.size, _color = spec.color, _t = 1,
		_name = spec.name }, KitPart)
end

function Construct.new(shared, scale, name)
	local specs = table.create(#shared) -- own copies: per-part alphas are per construct
	for i, spec in shared do
		specs[i] = table.clone(spec)
	end
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = PARK, alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S43Construct"
	kitSerial += 1
	self.poolId = "S43kit#" .. kitSerial
	for _, spec in specs do
		local kp = kitPart(spec, self.poolId)
		if kp then
			table.insert(self.parts, kp)
			self.kit = true
			continue
		end
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape or Enum.PartType.Block
		p.Color = spec.color
		p.Material = spec.material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		table.insert(self.parts, p)
	end
	model.Parent = propParent()
	self.model = model
	self:SetScale(scale or 1)
	return self
end

function Construct:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	for i, spec in self.specs do
		self.parts[i].Size = spec.size * k
	end
	self:PivotTo(self.frame, true)
end

function Construct:PivotTo(frame, force)
	if not force and frame == self.frame then
		return
	end
	self.frame = frame
	local k = self.scale
	local frames = table.create(#self.parts)
	for i, spec in self.specs do
		local cf = spec.cf
		frames[i] = frame * CFrame.new(cf.Position * k) * cf.Rotation
	end
	if not self.kit then
		Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	local plain, plainFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #plain > 0 then
		Workspace:BulkMoveTo(plain, plainFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Construct:Point(localPos)
	return self.frame * (localPos * self.scale)
end

function Construct:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	local value = math.max(self.baseAlpha, self.law11 or 0)
	if math.abs(value - self.alpha) < 0.02 and not self.partFloors then
		return
	end
	self.alpha = value
	local floors = self.partFloors
	for i, p in self.parts do
		p.Transparency = math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0)
	end
end

-- Per-part transparency override (each part's own alpha on top of the construct's), for parts that fade separately.
function Construct:SetPartAlpha(i, a)
	self.specs[i].alpha = clamp01(a)
	self.alpha = -1
	self:SetAlpha(self.baseAlpha)
end

function Construct:SetLaw11(opacity)
	local floor = 1 - clamp01(opacity)
	if math.abs(floor - (self.law11 or 0)) < 0.02 then
		return
	end
	self.law11 = floor
	self.alpha = -1
	self:SetAlpha(self.baseAlpha)
end

function Construct:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - (self.glow or -1)) < 0.03 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(CORE, g)
		end
	end
end

function Construct:SetColor(i, color)
	self.parts[i].Color = color
end

function Construct:Destroy()
	if self.kit and Pool and self.poolId then
		pcall(Pool.ReleaseCast, self.poolId)
		self.kit = false
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

local function construct(st, specs, scale, name)
	local c = Construct.new(specs, scale, name)
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	return c
end

-- Law 11 per part: any part whose own centre (floor-clamped column) is inside a live warning keeps <= 35% opacity.
local function law11Construct(c, floorY)
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local f = 1 - columnOpacity(p.Position, floorY)
		floors[i] = f
		any = any or f > 0
	end
	local had = c.partFloors ~= nil
	c.partFloors = if any then floors else nil
	if any or had then
		c.alpha = -1
		c:SetAlpha(c.baseAlpha)
	end
end

local CYL, BALL, BLOCK = Enum.PartType.Cylinder, Enum.PartType.Ball, Enum.PartType.Block
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic

-- A disc facing local +X? Cylinder parts run along X, so a disc construct spec is turned so X = the face normal.
-- Discs here are posed with a frame whose -Z faces the viewer; Y90 turns the cylinder's X onto Z.
local Y90 = CFrame.Angles(0, math.pi / 2, 0)

-- ── One dusk grade per client (Lighting ColorCorrection). Casts request a grade; the strongest request wins. ──────
local grade = { requests = {}, effect = nil }
local function requestGrade(id, fn)
	grade.requests[id] = fn
end
local function dropGrade(id)
	grade.requests[id] = nil
end

local function stepGrade()
	local best, bestW = nil, 0
	for id, fn in grade.requests do
		local ok, g = pcall(fn)
		if not ok or g == nil then
			grade.requests[id] = nil
		elseif g.w > bestW then
			best, bestW = g, g.w
		end
	end
	if not best then
		if grade.effect then
			grade.effect:Destroy()
			grade.effect = nil
		end
		return
	end
	if not grade.effect or not grade.effect.Parent then
		local e = Instance.new("ColorCorrectionEffect")
		e.Name = "S43DuskGrade"
		e.Parent = game:GetService("Lighting")
		grade.effect = e
	end
	local w = bestW
	grade.effect.Brightness = (best.brightness or 0) * w
	grade.effect.Contrast = (best.contrast or 0) * w
	grade.effect.Saturation = (best.saturation or 0) * w
	grade.effect.TintColor = Color3.new(1, 1, 1):Lerp(best.tint or Color3.new(1, 1, 1), w)
end

-- Camera-distance fade for a grade centred on a point (as S50's storm grade): full within 70 studs, gone past 130.
local function nearCamera(position)
	local cam = cameraPos()
	if not cam then
		return 1
	end
	return 1 - clamp01(((cam - position).Magnitude - 70) / 60)
end

-- ── The eclipse meter: a sun disc over the ocelot's head that a black moon covers hit by hit ────────────────
-- One per S43 pet body. The count is the larger of the pet's own counter (AbilityHookS43) and the owner's avatar counter
-- while the owner's kit is S43 (AbilityHookavatar), read from the server's published hook snapshot; a cast's hook.wind
-- updates it at acceptance (a spending cast shows totality, black with a flaring corona, until its release).
local SUN = {
	{ name = "Corona", shape = CYL, size = Vector3.new(0.05, 2.9, 2.9), cf = CFrame.new(0, 0, -0.06) * Y90, color = CORE, material = NEON, alpha = 1 },
	{ name = "Sun", shape = CYL, size = Vector3.new(0.08, 2.2, 2.2), cf = Y90, color = GOLD, material = NEON, glow = true },
	{ name = "Moon", shape = CYL, size = Vector3.new(0.08, 2.24, 2.24), cf = CFrame.new(0, 0, 0.08) * Y90, color = UMBRA_DEEP, material = PLASTIC },
}
local meters = {} -- userId -> { c = Construct, shown, count, need, flareAt, spentUntil }

local function snapshotCount(owner, key)
	local raw = owner:GetAttribute(key)
	if type(raw) ~= "string" then
		return nil
	end
	local ok, snap = pcall(HttpService.JSONDecode, HttpService, raw)
	if ok and type(snap) == "table" and type(snap.counters) == "table" then
		local v = snap.counters.Eclipse
		if type(v) == "table" then
			v = v.value or v.count
		end
		return tonumber(v)
	end
	return nil
end

local function meterCount(userId)
	local owner = Players:GetPlayerByUserId(userId)
	if not owner then
		return 0
	end
	local best = snapshotCount(owner, "AbilityHook" .. KIT_ID) or 0
	if owner:GetAttribute("BatKit") == KIT_ID then
		best = math.max(best, snapshotCount(owner, "AbilityHookavatar") or 0)
	end
	return best
end

local function noteMeter(st)
	local m = meters[st.userId]
	if not m then
		m = { count = 0, need = 10, shown = 0 }
		meters[st.userId] = m
	end
	if type(st.wind) == "table" then
		m.need = tonumber(st.wind.need) or m.need
		if st.spent then
			m.spentUntil = st.releaseAt + 0.12
			m.flareAt = st.windupAt
			stats.spent += 1
		end
	end
end

local lastScan = 0
local function stepMeters(now)
	if enabled() and now - lastScan > 1 then
		lastScan = now
		local folder = Workspace:FindFirstChild("EchowingCompanions")
		for _, model in (folder and folder:GetChildren()) or {} do
			local uid = model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID and model:GetAttribute("OwnerUserId")
			if uid and not meters[uid] then
				meters[uid] = { count = 0, need = 10, shown = 0 }
			end
		end
	end
	for userId, m in meters do
		local model = companionModel(userId)
		if not model then
			if m.c then
				m.c:Destroy()
				m.c = nil
			end
			if not model then
				meters[userId] = nil
			end
			continue
		end
		m.polledAt = m.polledAt or 0
		if now - m.polledAt > 0.2 then
			m.polledAt = now
			m.count = meterCount(userId)
		end
		local need = math.max(1, m.need or 10)
		local target = clamp01(m.count / need)
		local totality = (m.spentUntil and now < m.spentUntil) or target >= 1
		if totality then
			target = 1
		end
		m.shown += (target - m.shown) * 0.25
		if not m.c then
			m.c = Construct.new(SUN, 1, "S43EclipseMeter")
		end
		local label = findAttachment(model, "Label")
		local top = if label then label.WorldPosition else model:GetPivot().Position + UP * 5
		local pos = top + UP * 1.6
		local toCam = towardCamera(pos, -model:GetPivot().LookVector)
		local frame = CFrame.lookAlong(pos, -toCam) -- -Z away from the camera: the discs' +Z faces the viewer
		local flare = if m.flareAt then envelope(now, m.flareAt, m.flareAt + 0.9, 0.08, 0.6) else 0
		m.c:SetScale(1 + 0.25 * flare + (if totality then 0.12 * (0.5 + 0.5 * math.sin(now * 9)) else 0))
		m.c:PivotTo(frame)
		-- The moon slides in from the right as the meter fills (offset 1.1 disc widths at 0, centred at totality).
		local slide = (1 - m.shown) * 2.5
		local moonPart = m.c.parts[3]
		moonPart.CFrame = frame * CFrame.new(slide * m.c.scale, 0, 0.09) * Y90
		m.c:SetPartAlpha(1, if totality then 0.15 - 0.15 * flare else 1)
		m.c:SetPartAlpha(3, if m.shown < 0.02 then 1 else 0)
		m.c:SetGlow(if totality then 0.6 else 0.1)
		m.c:SetAlpha(0)
		law11Construct(m.c)
	end
end

-- ── Shared hero pieces ───────────────────────────────────────────────────────────────────────────
-- An eclipse crescent: a black (umbra) crescent with a gold corona edge and a white-hot leading line. `set(frame, k,
-- alpha, glow)` poses it by its box centre: frame's X = chord, frame's -Z = bulge, k = chord length in studs.
local function eclipseCrescent(st, opts, poolId)
	opts = opts or {}
	local body = mesh(st, "CrescentThick", { material = PLASTIC, color = UMBRA_DEEP, outline = true, outlineColor = GOLD }, poolId)
	local rim = mesh(st, "CrescentThick", { material = NEON, color = GOLD, outline = false }, poolId)
	local edge = if opts.noEdge then nil else mesh(st, "CrescentThin", { material = NEON, color = CORE, outline = false }, poolId)
	local self = { body = body, rim = rim, edge = edge }
	function self.set(frame, k, alpha, glow, floorY)
		local s1 = sized("CrescentThick", k)
		local s2 = sized("CrescentThick", k * 1.1) * Vector3.new(1, 0.6, 1)
		local s3 = sized("CrescentThin", k * 1.13)
		if body then
			body:SetSize(s1)
			body:PivotTo(pivotFor("CrescentThick", frame, s1))
			law11Set(body, alpha, floorY, frame.Position)
		end
		if rim then
			-- Behind the body (toward the frame's +Y normal's back) and pushed toward the bulge so its edge shows.
			local f = frame * CFrame.new(0, -0.12, -k * 0.035)
			rim:SetSize(s2)
			rim:PivotTo(pivotFor("CrescentThick", f, s2))
			rim:SetColor(GOLD:Lerp(GOLD_HOT, glow or 0))
			law11Set(rim, alpha, floorY, frame.Position)
		end
		if edge then
			local f = frame * CFrame.new(0, 0.1, -k * 0.06)
			edge:SetSize(s3)
			edge:PivotTo(pivotFor("CrescentThin", f, s3))
			law11Set(edge, clamp01(alpha + (1 - (glow or 0)) * 0.15), floorY, frame.Position) -- the white-hot leading edge
		end
	end
	function self.hide()
		hide(body)
		hide(rim)
		hide(edge)
	end
	function self.free()
		free(st, body)
		free(st, rim)
		free(st, edge)
	end
	return self
end

-- A small crescent glint at the casting paw or hand through the wind-up (the hand-side effect on manual casts).
local function pawGlint(st, socket)
	local glint = eclipseCrescent(st, { noEdge = true })
	local flashed = false
	addLayer(st, function(t)
		local e = envelope(t, st.windupAt, st.releaseAt + 0.12, 0.06, 0.1)
		if e <= 0 then
			glint.hide()
			return t < st.releaseAt + 0.12
		end
		local pos = socketPos(st, socket) + UP * 0.6
		local toCam = towardCamera(pos, -st.direction)
		local right = rightOf(-toCam)
		local frame = crescentFrame(pos, UP, right) * rot(0, 0, 0)
		glint.set(frame, (2.2 + 1.4 * e) * math.min(st.scale, 1.3), 1 - e, e)
		stamp(st, "pawGlint", e)
		if t >= st.releaseAt and not flashed then
			flashed = true
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(pos), size = 4 * st.scale, lifetime = 0.25, color = TINT })
		end
		return true
	end)
end

-- Floor darkness under a cast's footprint (umbra haze with a gold rim): the "cast in darkness" of a totality cast, the
-- R's darkness inside the ring and the Q's dark field. Discs only take the disc's radius; lanes the lane's box. Sized
-- from the published footprint, so it never reaches past the damage shape (law 10).
local function darkFloor(st, fp, t0, t1, t2, opts, poolId)
	opts = opts or {}
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" then
		return function()
			return false
		end
	end
	local floorY = floorBelow(fp.origin + UP * 2).Y
	local pad = Instance.new("Part")
	pad.Name = "S43UmbraFloor"
	pad.Anchored, pad.CanCollide, pad.CanQuery, pad.CanTouch, pad.CastShadow = true, false, false, false, false
	pad.Material = PLASTIC
	pad.Color = opts.color or UMBRA
	pad.Transparency = 1
	local cf, size
	if fp.kind == "disc" or fp.kind == "ring" then
		local r = (fp.radius or fp.outer or 16) * (opts.inset or 0.98)
		pad.Shape = CYL
		size = Vector3.new(0.12, 2 * r, 2 * r)
		cf = CFrame.new(Vector3.new(fp.origin.X, floorY + 0.08, fp.origin.Z)) * CFrame.Angles(0, 0, math.pi / 2)
	elseif fp.kind == "lane" then
		local d = unitFlat(fp.direction, st.direction)
		local len = fp.length or 50
		local w = (fp.width or 16) * (opts.inset or 0.98)
		size = Vector3.new(w, 0.12, len)
		local mid = fp.origin + d * (len * 0.5)
		cf = CFrame.lookAlong(Vector3.new(mid.X, floorY + 0.08, mid.Z), d)
	else
		pad:Destroy()
		return function()
			return false
		end
	end
	pad.Size = size
	pad.CFrame = cf
	pad.Parent = propParent()
	st.extra = st.extra or {}
	table.insert(st.extra, pad)
	local ring = nil
	if (fp.kind == "disc" or fp.kind == "ring") and not opts.noRim then
		local r = (fp.radius or fp.outer or 16)
		ring = mesh(st, "RingTorus", { material = NEON, color = opts.rim or GOLD, outline = false, size = Vector3.new(2 * r, 0.6, 2 * r) }, poolId)
	end
	local peak = opts.alpha or 0.3
	return function(t)
		local k = envelope(t, t0, t2, math.max(0.05, t1 - t0), opts.fadeOut or 0.5)
		local law = columnOpacity(fp.origin, floorY)
		pad.Transparency = fadeTo(1 - (1 - peak) * k, law)
		if ring then
			local r = (fp.radius or fp.outer or 16) * 0.985
			ring:SetSize(Vector3.new(2 * r, 0.35, 2 * r))
			ring:PivotTo(CFrame.new(fp.origin.X, floorY + 0.18, fp.origin.Z))
			law11Set(ring, 1 - 0.85 * k * (opts.rimGlow or 1), floorY)
		end
		stamp(st, opts.name or "darkFloor", k)
		if t > t2 then
			pad.Transparency = 1
			hide(ring)
			return false
		end
		return true
	end
end

-- Footprint part placed by the server for a kit part.
local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[part.source or part.index]
	end
	return fp
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- A swiping claw crescent travels a path p(k) with frame(k); afterimages (ghosts) hang behind it.
local function clawPath(st, opts)
	local hero = eclipseCrescent(st, nil)
	local ghosts = {}
	local nGhost = if st.quality == "Reduced" then 1 else 3
	for i = 1, nGhost do
		ghosts[i] = eclipseCrescent(st, { noEdge = true })
	end
	local t0, t1, tEnd = opts.t0, opts.t1, opts.tEnd
	local fired = false
	local floorY = opts.floorY
	return function(t)
		if t < t0 - 0.06 then
			hero.hide()
			for _, g in ghosts do
				g.hide()
			end
			return true
		end
		local k = window(t, t0, t1)
		local fade = window(t, t1, tEnd)
		local appear = easeOut(window(t, t0 - 0.06, t0 + 0.03), 2)
		local frame, size = opts.frame(easeOut(k, 1.6))
		hero.set(frame, size * (0.7 + 0.3 * appear), clamp01(1 - appear + fade ^ 1.3), 1 - k * 0.6, floorY)
		for i, g in ghosts do
			local gk = easeOut(clamp01(k - i * 0.16), 1.6)
			local gf, gs = opts.frame(gk)
			local a = 0.35 + 0.18 * i + 0.65 * fade
			if k - i * 0.16 <= 0 then
				g.hide()
			else
				g.set(gf, gs * (1 - 0.08 * i), clamp01(a), 0, floorY)
			end
		end
		stamp(st, opts.name or "clawCrescent", size * (1 - fade) * appear)
		if t >= t0 and not fired then
			fired = true
			if opts.onFire then
				opts.onFire(frame)
			end
		end
		if t > tEnd then
			hero.free()
			for _, g in ghosts do
				g.free()
			end
			return false
		end
		return true
	end
end

-- Gold slash streak on the floor, from a to b, drawn by a needle CutLine (floor art inside the footprint).
local function floorStreak(st, a, b, t0, t1, width, floorY)
	local h = mesh(st, "CutLine", { material = NEON, color = GOLD, outline = false })
	local core = mesh(st, "CutLine", { material = NEON, color = CORE, outline = false })
	return function(t)
		if t < t0 then
			hide(h)
			hide(core)
			return true
		end
		local draw = easeOut(window(t, t0, t0 + 0.08), 2)
		local fade = window(t, t0 + 0.08, t1)
		local p1 = a:Lerp(b, draw)
		local mid = (a + p1) * 0.5
		local len = math.max(0.2, (p1 - a).Magnitude)
		local d = unitFlat(b - a)
		local cf = CFrame.fromMatrix(Vector3.new(mid.X, floorY + 0.15, mid.Z), d, UP)
		for i, m in { h, core } do
			if m then
				local w = width * (if i == 1 then 1 else 0.4)
				m:SetSize(Vector3.new(len, w * 0.3, w))
				m:PivotTo(cf)
				law11Set(m, clamp01(fade ^ 1.2 + (if i == 2 then 0.2 + fade else 0)), floorY)
			end
		end
		stamp(st, "floorStreak", 1 - fade)
		if t > t1 then
			free(st, h)
			free(st, core)
			return false
		end
		return true
	end
end

-- M1 · Eclipse claw. Four swipes, four shapes; each claw arc is a black crescent with a thin gold corona edge, 10 tall.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local s = st.scale
	local floorY = floorBelow(origin + UP * 2).Y
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local paw = if beat == 2 then "CastOriginL" else "CastOriginR"
	pawGlint(st, paw)
	if st.spent then
		addLayer(st, darkFloor(st, fp, st.windupAt, st.releaseAt, st.tailUntil, { name = "totalityFloor", alpha = 0.4 }))
	end
	local t0, t1 = st.releaseAt, st.contactAt + (if fp.sweep then fp.sweep.duration else 0.1)
	local tEnd = math.min(st.tailUntil, t1 + 0.32)
	if beat == 1 then
		-- Forehand: an upright ")" crescent 10 tall sweeps right to left across the fan at 0.55 of its radius.
		local r = (fp.radius or 24) * 0.5
		local half = rad((fp.angle or 120) * 0.5) * 0.9
		local H = 12.5 * s
		addLayer(st, clawPath(st, { t0 = t0, t1 = t1, tEnd = tEnd, floorY = floorY, name = "clawSweep",
			frame = function(k)
				local a = half - 2 * half * k
				local dirA = dir * math.cos(a) + right * math.sin(a)
				local swipe = dir * math.sin(a) - right * math.cos(a) -- toward the swipe's travel (leftward round the fan)
				local centre = base + dirA * r + UP * (H * 0.5 + 0.1) -- stands on the floor
				local roll = CFrame.fromAxisAngle(dirA, rad(25 - 50 * k))
				return crescentFrame(centre, roll * UP, swipe), H
			end,
			onFire = function(frame)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(frame.Position), size = 9 * s, lifetime = 0.4, color = TINT })
			end,
		}))
		-- Three gold claw streaks on the floor along the arc (inside the fan).
		for i = -1, 1 do
			local ri = r + i * 3.2 * s
			local a0, a1 = half * 0.8, -half * 0.8
			local pa = base + (dir * math.cos(a0) + right * math.sin(a0)) * ri
			local pb = base + (dir * math.cos(a1) + right * math.sin(a1)) * ri
			addLayer(st, floorStreak(st, pa, pb, t0 + 0.03 * (i + 1), tEnd, 1.6 * s, floorY))
		end
	elseif beat == 2 then
		-- Backhand: the crescent leaves the left paw tilted 30° and flies the lane.
		local len = fp.length or 26
		local H = 10 * s
		local from
		addLayer(st, clawPath(st, { t0 = t0, t1 = t1, tEnd = tEnd, floorY = floorY, name = "clawThrow",
			frame = function(k)
				from = from or base
				local centre = base + dir * (3 + (len - 5) * k) + UP * (H * 0.5 + 0.1)
				local chord = CFrame.fromAxisAngle(dir, rad(-30)) * UP
				return crescentFrame(centre, chord, dir), H
			end,
			onFire = function(frame)
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(frame.Position), size = 6 * s, lifetime = 0.25, color = TINT })
			end,
		}))
		addLayer(st, floorStreak(st, base + dir * 2, base + dir * (len - 0.5), t0, tEnd, 1.1 * s, floorY))
	elseif beat == 3 then
		-- Overhead chop: a crescent 11 tall drops onto the target and leaves a gold crescent print.
		local H = 11 * s
		local hitAt = st.contactAt
		local printed = false
		local print_ = nil
		addLayer(st, clawPath(st, { t0 = st.releaseAt - 0.02, t1 = hitAt, tEnd = math.min(st.tailUntil, hitAt + 0.3), floorY = floorY, name = "clawChop",
			frame = function(k)
				local centre = base + UP * (H * 0.5 + 6 * (1 - k)) - dir * 1.5
				return crescentFrame(centre, UP, -dir), H
			end,
		}))
		addLayer(st, function(t)
			if t >= hitAt and not printed then
				printed = true
				cue("ChopHit", st, base)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(base), size = 10 * s, lifetime = 0.5, color = TINT })
				speciesBurst(st, "ClawBurst", { at = cameraFacing(base + UP * 3), size = 12 * s, lifetime = 0.5, color = TINT })
				print_ = mesh(st, "CrescentThick", { material = NEON, color = GOLD, outline = false })
			end
			if print_ then
				local k = window(t, hitAt, hitAt + 0.45)
				local r = (fp.radius or 13.6) * 0.8
				local sz = sized("CrescentThick", 2 * r)
				local frame = CFrame.fromMatrix(base + UP * 0.12, rightOf(dir), UP) -- lying flat, bulging away from the caster
				print_:SetSize(sz)
				print_:PivotTo(pivotFor("CrescentThick", frame, sz))
				law11Set(print_, clamp01(0.1 + k ^ 1.2), floorY)
				stamp(st, "chopPrint", 1 - k)
				if k >= 1 then
					free(st, print_)
					return false
				end
			end
			return true
		end)
	else
		-- Finisher: a full spin; four crescents 14 tall wheel round the ocelot as one eclipse ring and fly out to the rim.
		local R = fp.radius or 16
		local H = 12.5 * s
		local spinT0 = st.releaseAt - 0.06
		for i = 0, 3, 2 do -- lead review: two crescents (cover 0.49 -> about 0.25), opposite each other
			addLayer(st, clawPath(st, { t0 = spinT0, t1 = st.contactAt + 0.1, tEnd = math.min(st.tailUntil, st.contactAt + 0.42), floorY = floorY, name = "eclipseRing",
				frame = function(k)
					local a = i * math.pi * 0.5 + k * math.pi * 1.5
					local radial = dir * math.cos(a) + right * math.sin(a)
					local tangent = right * math.cos(a) - dir * math.sin(a)
					local centre = base + radial * (5 + (R * 0.6 - 5) * k) + UP * (H * 0.5 + 0.1)
					-- Lead review: nothing between the camera and the caster; a crescent on the camera side shrinks away.
					local toCam = towardCamera(base, -dir)
					local behind = smooth(window(radial:Dot(toCam), 0.15, 0.55))
					return crescentFrame(centre, UP, tangent), H * (1 - 0.97 * behind)
				end,
				onFire = if i == 0 then function()
					burst(st, "Energy", "Starburst", { at = cameraFacing(base + UP * 6), size = 14 * s, lifetime = 0.35, color = TINT })
				end else nil,
			}))
		end
		-- The black disc ring under it: umbra floor with a gold rim at the footprint edge.
		addLayer(st, darkFloor(st, fp, st.releaseAt - 0.05, st.contactAt, st.tailUntil, { name = "spinFloor", alpha = 0.6, fadeOut = 0.3, rimGlow = 0.25 }))
		addLayer(st, function(t)
			if t >= st.contactAt and not st.spinBurst then
				st.spinBurst = true
				speciesBurst(st, "ClawBurst", { at = cameraFacing(base + UP * 4), size = 14 * s, lifetime = 0.6, color = TINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(base), size = R * 1.8, lifetime = 0.5, color = TINT })
			end
			return t < st.contactAt + 0.05
		end)
	end
	-- Performance: the paw that swipes starts the move; the spine twists into it; the tail counters.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		if beat == 1 or beat == 2 then
			local side = if beat == 1 then 1 else -1
			local paw = if beat == 1 then "foreR" else "foreL"
			poseCh(motion, paw, rot(55, side * 25, side * 20), load)
			poseCh(motion, paw, rot(-15, -side * 55, -side * 25), strike)
			poseCh(motion, "spine", rot(0, -side * 14, 0), load)
			poseCh(motion, "spine", rot(0, side * 20, 0), strike)
			poseCh(motion, "head", rot(-8, side * 22, 0), strike)
			poseCh(motion, "tail", rot(10, -side * 35, 0), strike)
			poseCh(motion, "earL", rot(-20, 0, 0), load + strike)
			poseCh(motion, "earR", rot(-20, 0, 0), load + strike)
		elseif beat == 3 then
			motion.rootPivot = ROOT_PIVOT
			motion.root = CFrame.new(0, 0.7 * load, 0) * rot(22 * load - 10 * strike, 0, 0)
			poseCh(motion, "foreR", rot(70, 0, 0), load)
			poseCh(motion, "foreR", rot(-30, 0, 0), strike)
			poseCh(motion, "foreL", rot(40, 0, 0), load)
			poseCh(motion, "head", rot(18, 0, 0), load)
			poseCh(motion, "head", rot(-16, 0, 0), strike)
			poseCh(motion, "jaw", rot(-18, 0, 0), strike)
			poseCh(motion, "tail", rot(35, 0, 0), strike)
		else
			local spin = smooth(window(t, st.releaseAt - 0.06, st.contactAt + 0.12))
			motion.rootPivot = Vector3.zero
			motion.root = CFrame.new(0, 0.6 * math.sin(spin * math.pi), 0) * rot(0, -360 * spin, 0)
			poseCh(motion, "foreL", rot(30, 40, 0), load + strike)
			poseCh(motion, "foreR", rot(30, -40, 0), load + strike)
			poseCh(motion, "tail", rot(25, 0, 0), strike)
			poseCh(motion, "spine", rot(-6, 0, 0), load)
		end
	end
end

-- E · Crescent fall. A black disc slides over a gold one above the target in the wind-up. At release the remaining
-- crescent, 30 across, drops edge-first like a blade, broadside to the camera, and buries a horn in the floor: it
-- stands 24+ above the floor with a gold seam column, an umbra crater and a gold crack rim.
function Moves.E(st)
	local fp = st.footprint or {}
	local s = st.scale
	local centre0 = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero)
	local floorY = floorBelow(centre0 + UP * 3).Y
	local target = Vector3.new(centre0.X, floorY, centre0.Z)
	local dir = st.direction
	pawGlint(st, "CastOrigin")
	if st.spent then
		addLayer(st, darkFloor(st, fp, st.windupAt, st.releaseAt, st.tailUntil, { name = "totalityFloor", alpha = 0.45 }))
	end
	local D = 28 * s -- disc diameter in the sky
	local skyY = 20 * s
	local discs = construct(st, {
		{ name = "Halo", shape = CYL, size = Vector3.new(0.1, D * 1.18, D * 1.18), cf = CFrame.new(0, 0, -0.15) * Y90, color = COPPER, material = NEON, alpha = 0.55 },
		{ name = "Sun", shape = CYL, size = Vector3.new(0.2, D, D), cf = Y90, color = GOLD, material = NEON, glow = true },
		{ name = "Moon", shape = CYL, size = Vector3.new(0.2, D * 1.02, D * 1.02), cf = CFrame.new(0, 0, 0.25) * Y90, color = UMBRA_DEEP, material = PLASTIC },
	}, 1, "S43CrescentDiscs")
	discs:SetAlpha(1)
	local blade = eclipseCrescent(st, nil)
	local column = mesh(st, "PillarColumn", { material = NEON, color = GOLD, outline = true, outlineColor = UMBRA })
	local columnCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false })
	local hitAt = st.contactAt
	local landed = false
	addLayer(st, darkFloor(st, fp, hitAt - 0.02, hitAt + 0.05, st.tailUntil, { name = "crater", alpha = 0.3, fadeOut = 0.6 }))
	addLayer(st, function(t)
		local toCam = towardCamera(target, -dir)
		local side = rightOf(-toCam) -- screen right, horizontal
		local discCentre = target + UP * skyY + (-toCam) * 4
		-- Wind-up: the discs fade in, the moon slides over from screen left and stops leaving a crescent on the right.
		local show = envelope(t, st.windupAt, hitAt + 0.25, 0.12, 0.25)
		local cover = smooth(window(t, st.windupAt + 0.08, st.releaseAt))
		local frame = CFrame.lookAlong(discCentre, -toCam)
		discs:PivotTo(frame)
		discs.parts[3].CFrame = frame * CFrame.new(-D * (1.15 - 0.85 * cover), 0, 0.25) * Y90
		discs:SetGlow(0.25 * cover)
		discs:SetPartAlpha(2, if t < st.releaseAt then 0 else 1) -- the sun's crescent becomes the blade at release
		discs:SetAlpha(1 - show)
		law11Construct(discs, floorY)
		stamp(st, "eclipseDiscs", show * D)
		-- The blade: from the remaining crescent's place to a horn buried in the floor, chord upright, bulging right.
		if t >= st.releaseAt - 0.02 then
			local k = easeIn(window(t, st.releaseAt, hitAt), 2.2)
			local chordLen = (D + (30 * s - D) * k)
			local startC = discCentre + side * (D * 0.38)
			local endC = target + side * 2 + UP * (chordLen * 0.5 - 4 * s) -- buried 4: stands chordLen - 4 tall (26 at 30 across)
			local c = startC:Lerp(endC, k)
			local tilt = CFrame.fromAxisAngle(-toCam, rad(-12 * (1 - k)))
			local bf = crescentFrame(c, tilt * UP, side)
			local fade = window(t, st.tailUntil - 0.5, st.tailUntil)
			blade.set(bf, chordLen, clamp01(fade), 1 - window(t, hitAt, hitAt + 0.4), floorY)
			stamp(st, "blade", chordLen * (1 - fade))
		else
			blade.hide()
		end
		if t >= hitAt and not landed then
			landed = true
			cue("BladeBury", st, target)
			speciesBurst(st, "ClawBurst", { at = cameraFacing(target + UP * 8), size = 30 * s, lifetime = 0.8, color = TINT })
			speciesBurst(st, "UmbraSmoke", { at = cameraFacing(target + UP * 5), size = 34 * s, lifetime = 1.4, color = TINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(target + UP * 4), size = 22 * s, lifetime = 0.5, color = TINT })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(target), size = 26 * s, lifetime = 1.2, color = TINT })
		end
		-- Gold seam: a light column bursting up the buried blade's line.
		if t >= hitAt then
			local k = window(t, hitAt, hitAt + 0.7)
			local h = 26 * s * easeOut(window(t, hitAt, hitAt + 0.08), 2) * (1 - 0.3 * k)
			local base = target + side * 2
			for i, m in { column, columnCore } do
				if m then
					local w = (if i == 1 then 5 else 2.2) * s * (1 - 0.6 * k)
					local sz = Vector3.new(w, math.max(0.3, h), w)
					m:SetSize(sz)
					m:PivotTo(CFrame.new(base) * CFrame.Angles(0, t * 3, 0))
					law11Set(m, clamp01(k ^ 1.4 + (if i == 2 then 0.15 else 0)), floorY)
				end
			end
			stamp(st, "seamColumn", h * (1 - k))
			if k >= 1 then
				free(st, column)
				free(st, columnCore)
			end
		else
			hide(column)
			hide(columnCore)
		end
		if t > st.tailUntil then
			blade.free()
			return false
		end
		return true
	end)
	-- Performance: the ocelot crouches and looks up at the sky while the moon slides, then rips its right paw down as
	-- the blade falls (the paw carries the release).
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.18, 0.4)
		motion.rootPivot = ROOT_PIVOT
		motion.root = CFrame.new(0, -0.4 * load + 0.5 * strike, 0) * rot(-6 * load + 18 * strike, 0, 0)
		poseCh(motion, "head", rot(32, 0, 0), load)
		poseCh(motion, "head", rot(-10, 0, 0), strike)
		poseCh(motion, "foreR", rot(95, 0, -10), load)
		poseCh(motion, "foreR", rot(-35, 0, 0), strike)
		poseCh(motion, "foreL", rot(-10, 0, 0), load)
		poseCh(motion, "tail", rot(45, 0, 0), load + strike * 0.5)
		poseCh(motion, "jaw", rot(-22, 0, 0), strike)
		poseCh(motion, "spine", rot(6, 0, 0), recover * 0)
	end
end

-- F · Umbra edge. A line of shadow sweeps the lane like the edge of an eclipse crossing the ground: a curved umbra wall
-- 14 tall with a gold limb, the lane left in shadow behind it. The ocelot runs inside it, unseen.
function Moves.F(st)
	local fp = st.footprint or {}
	local s = st.scale
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local floorY = floorBelow(origin + UP * 2).Y
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local len = fp.length or 95 -- the published (scaled, wall-clipped) length
	local width = fp.width or 26
	local sweep = (fp.sweep and fp.sweep.duration) or 0.55
	local frontT0, frontT1 = st.contactAt, st.contactAt + sweep
	pawGlint(st, "CastOrigin")
	local H = 13 * math.min(s, 1.15) -- lead review: no dark sheet between the camera and the caster; the band stays a band
	local BAND = 10 * s -- the moving shadow band: this deep behind the front, never back to the caster
	-- The front starts ahead of where the dash ends (the follow camera rides the dash; the umbra must stay ahead of it).
	local START = 8
	if st.movement and typeof(st.movement.to) == "Vector3" then
		START = math.max(START, (st.movement.to - base):Dot(dir) + 14)
	end
	local wall = mesh(st, "WaveFront", { material = PLASTIC, color = UMBRA, outline = false, transparency = 0.45 })
	local limb = mesh(st, "CrescentThin", { material = NEON, color = GOLD, outline = false })
	local limbCore = mesh(st, "CrescentThin", { material = NEON, color = CORE, outline = false })
	local footLine = mesh(st, "CutLine", { material = NEON, color = CORE, outline = false }) -- white-hot foot of the edge
	-- The band behind the front: an umbra strip that travels with it, and two gold edge lines (inside the lane).
	local strip = Instance.new("Part")
	strip.Name = "S43UmbraLane"
	strip.Anchored, strip.CanCollide, strip.CanQuery, strip.CanTouch, strip.CastShadow = true, false, false, false, false
	strip.Material, strip.Color, strip.Transparency = PLASTIC, UMBRA, 1
	strip.Size = Vector3.new(width * 0.96, 0.12, 1)
	strip.Parent = propParent()
	st.extra = st.extra or {}
	table.insert(st.extra, strip)
	local edges = {}
	for i = 1, 2 do
		edges[i] = mesh(st, "CutLine", { material = NEON, color = GOLD, outline = false })
	end
	local puffs = 0
	local maxPuffs = if st.quality == "Reduced" then 1 else 2
	addLayer(st, function(t)
		local k = window(t, frontT0, frontT1)
		local appear = easeOut(window(t, st.releaseAt - 0.05, frontT0 + 0.05), 2)
		local fade = window(t, frontT1, st.tailUntil)
		local dist = math.min(len - 1.5, START) + math.max(0, len - 1.5 - START) * k
		local frontPos = base + dir * dist
		-- Wall: spans the lane width, its crest leaning forward (-Z = travel).
		if wall then
			local sz = Vector3.new(width * 0.96, H * (0.4 + 0.6 * appear) * (1 - 0.5 * fade), H * 0.45)
			local cf = CFrame.lookAlong(frontPos + UP * (sz.Y * 0.5), dir)
			wall:SetSize(sz)
			wall:PivotTo(pivotFor("WaveFront", cf, sz))
			local wk = math.min(columnOpacity(frontPos, floorY), columnOpacity(frontPos + right * width * 0.4, floorY), columnOpacity(frontPos - right * width * 0.4, floorY))
			wall:SetTransparency(fadeTo(clamp01(0.45 + 0.55 * fade ^ 1.1 + (1 - appear)), wk))
		end
		-- Limb: the eclipse edge, a gold arc over the wall's crest (chord across the lane, bulging up), broadside.
		for i, m in { limb, limbCore } do
			if m then
				local chord = width * 0.98
				local sz = sized("CrescentThin", chord * (if i == 1 then 1 else 0.98)) * Vector3.new(1, if i == 1 then 4 else 2, 0.55)
				local c = frontPos + UP * (H * (0.4 + 0.6 * appear) * (1 - 0.5 * fade) * 0.92) - dir * 0.3
				local cf = crescentFrame(c, right, UP)
				m:SetSize(sz)
				m:PivotTo(pivotFor("CrescentThin", cf, sz))
				law11Set(m, clamp01(fade ^ 1.3 + (1 - appear)), floorY)
			end
		end
		if footLine then
			local p = frontPos + UP * 0.2
			footLine:SetSize(Vector3.new(width * 0.94, 0.5, 0.9))
			footLine:PivotTo(CFrame.fromMatrix(p, right, UP))
			law11Set(footLine, clamp01(0.05 + fade ^ 1.2 + (1 - appear)), floorY)
		end
		-- A band of shadow travels behind the edge (BAND deep), like the umbra crossing the ground.
		local behind = math.max(0.5, math.min(dist, BAND))
		strip.Size = Vector3.new(width * 0.96, 0.12, behind)
		local mid = base + dir * (dist - behind * 0.5)
		strip.CFrame = CFrame.lookAlong(Vector3.new(mid.X, floorY + 0.07, mid.Z), dir)
		strip.Transparency = fadeTo(clamp01(0.35 + 0.65 * fade + (1 - appear)), columnOpacity(mid, floorY))
		for i, m in edges do
			if m then
				local sideOff = right * ((i * 2 - 3) * width * 0.46)
				local p = base + sideOff + dir * (dist - behind * 0.5)
				m:SetSize(Vector3.new(behind, 0.08, 0.45))
				m:PivotTo(CFrame.fromMatrix(Vector3.new(p.X, floorY + 0.14, p.Z), dir, UP))
				law11Set(m, clamp01(0.2 + 0.8 * fade + (1 - appear)), floorY)
			end
		end
		-- Umbra smoke and gold sparks rolling off the front.
		if t >= frontT0 and puffs < maxPuffs and k >= puffs / maxPuffs then
			puffs += 1
			speciesBurst(st, "UmbraSmoke", { at = cameraFacing(frontPos + UP * 4), size = 14 * s, lifetime = 0.9, color = TINT })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(frontPos + UP * H * 0.9), size = 12 * s, lifetime = 0.45, color = TINT })
		end
		stamp(st, "umbraWall", H * appear * (1 - fade))
		stamp(st, "shadowLane", behind * (1 - fade))
		if t > st.tailUntil then
			free(st, wall)
			free(st, limb)
			free(st, limbCore)
			free(st, footLine)
			strip.Transparency = 1
			return false
		end
		return true
	end)
	-- Performance: a low stalk, then a flat-out run inside the shadow (hidden from release to the dash's end).
	local moveStart = (st.movement and st.movement.start) or st.releaseAt
	local moveEnd = (st.movement and st.movement.finish) or (st.releaseAt + 0.5)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local run = envelope(t, moveStart - 0.05, moveEnd + 0.1, 0.06, 0.15)
		motion.rootPivot = ROOT_PIVOT
		motion.root = CFrame.new(0, -0.6 * load * (1 - run) - 0.3 * run, 0) * rot(-5 * load, 0, 0)
		local gait = math.sin(t * 34)
		poseCh(motion, "foreL", rot(35 * gait, 0, 0), run)
		poseCh(motion, "foreR", rot(-35 * gait, 0, 0), run)
		poseCh(motion, "hindL", rot(-30 * gait, 0, 0), run)
		poseCh(motion, "hindR", rot(30 * gait, 0, 0), run)
		poseCh(motion, "spine", rot(8 * gait, 0, 0), run)
		poseCh(motion, "head", rot(-14, 0, 0), load)
		poseCh(motion, "earL", rot(-35, 0, 0), load)
		poseCh(motion, "earR", rot(-35, 0, 0), load)
		poseCh(motion, "tail", rot(-15, 0, 0), load + run)
		motion.hidden = math.max(motion.hidden or 0, 0.85 * envelope(t, st.releaseAt, moveEnd + 0.15, 0.08, 0.2))
	end
end

-- R · Ring contact. A thin ring of gold fire 22 tall rises round the target disc in the wind-up with darkness inside,
-- closes to the footprint edge at contact (touching every enemy), flares, then crushes inward through the tail. Stun.
function Moves.R(st)
	local fp = st.footprint or {}
	local s = st.scale
	local centre0 = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero)
	local floorY = floorBelow(centre0 + UP * 3).Y
	local centre = Vector3.new(centre0.X, floorY, centre0.Z)
	local R = fp.radius or 22
	local H = 22 * s
	pawGlint(st, "CastOrigin")
	-- The ring is a crown of flame tongues (no solid band in front of the camera): N segments round the circle, the near
	-- arc between the camera and the target culled (law 8: the camera-to-caster line and the field stay clear), and a
	-- low gold band at the base (5 tall) so the circle reads closed.
	local nSeg = if st.quality == "Reduced" then 10 else 14
	local segs = {}
	for i = 1, nSeg do
		segs[i] = {
			body = mesh(st, "PillarColumn", { material = NEON, color = GOLD, outline = true, outlineColor = UMBRA }),
			core = if st.quality == "Reduced" and not st.spent then nil else mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false }),
			a = (i - 1) / nSeg * math.pi * 2,
			j = hash(i * 7.3),
		}
	end
	local band = nil -- lead review r8: the base band's near arc sat at the camera; the circle reads from the floor rim
	local haze = nil -- lead review: a full-height haze cylinder spanned the frame; the darkness is the floor and the smoke
	local hitAt = st.contactAt
	addLayer(st, darkFloor(st, fp, st.windupAt + 0.05, st.releaseAt, st.tailUntil, { name = "ringDarkness", alpha = if st.spent then 0.2 else 0.35, rimGlow = 0.25, rim = COPPER }))
	local flames = 0
	local nFlames = if st.quality == "Reduced" then 3 else 6
	local flared = false
	addLayer(st, function(t)
		-- Radius: rises at R + 4, closes to R at contact, crushes to 0.3 R by the tail.
		local close = easeIn(window(t, st.releaseAt, hitAt), 1.6)
		local crush = easeOut(window(t, hitAt + 0.15, st.tailUntil - 0.3), 1.8)
		local r = (R + 4 * s) - 4 * s * close - (R * 0.7) * crush
		local rise = easeOut(window(t, st.windupAt + 0.05, st.releaseAt), 2)
		local fade = window(t, st.tailUntil - 0.35, st.tailUntil)
		local h = H * (0.15 + 0.85 * rise) * (1 - 0.4 * crush)
		local flare = envelope(t, hitAt - 0.02, hitAt + 0.3, 0.03, 0.25)
		local toCam = towardCamera(centre, -st.direction)
		local spin = t * 0.5
		local segW = math.max(1.2, 2 * math.pi * r / nSeg * 0.24)
		for i, sg in segs do
			local a = sg.a + spin
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local near = radial:Dot(toCam) > 0.42 -- within ~65 deg of the camera side: culled (the near arc in the camera cone)
			local hh = h * (0.72 + 0.28 * math.sin(t * 11 + sg.j * 6.28)) * (1 + 0.25 * flare)
			local pos = centre + radial * (r - segW * 0.3)
			for k, m in { sg.body, sg.core } do
				if m then
					if near or hh < 0.3 then
						hide(m)
					else
						local w = segW * (if k == 1 then 1 else 0.45)
						local hk = hh * (if k == 1 then 1 else 0.8)
						local sz = Vector3.new(w, hk, w)
						m:SetSize(sz)
						m:PivotTo(pivotFor("PillarColumn", CFrame.new(pos + UP * (hk * 0.5)) * CFrame.Angles(0, t * 3 + sg.j * 6, 0), sz))
						law11Set(m, clamp01((if k == 1 then 0.05 else (if st.spent then 0.05 else 0.3 - 0.25 * flare)) + (1 - rise) * 0.4 + fade), floorY)
					end
				end
			end
		end
		for i, m in { band, haze } do
			if m then
				local rr = r * (if i == 2 then 0.985 else 1)
				local hh = (if i == 1 then 5 * s else h * 0.8)
				local sz = Vector3.new(2 * rr, hh, 2 * rr)
				m:SetSize(sz)
				m:PivotTo(pivotFor("RingWall", CFrame.new(centre + UP * (hh * 0.5)) * CFrame.Angles(0, t * 1.6, 0), sz))
				law11Set(m, clamp01((if i == 1 then 0.1 else 0.62) + (1 - rise) * 0.5 + fade), floorY)
			end
		end
		if band then
			band:SetColor(GOLD_HOT:Lerp(CORE, math.max(flare, if st.spent then 0.8 else 0))) -- white-hot rim, kept at totality
		end
		stamp(st, "fireRing", h * (1 - fade))
		-- Gold flame tongues licking round the ring (Niagara), and umbra smoke inside.
		if t >= st.windupAt + 0.1 and flames < nFlames then
			local due = st.windupAt + 0.1 + flames * ((hitAt - st.windupAt) / nFlames)
			if t >= due then
				flames += 1
				local a = flames / nFlames * math.pi * 2 + 0.3
				local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r
				if Vector3.new(math.cos(a), 0, math.sin(a)):Dot(toCam) > 0.72 then
					p = centre - toCam * r -- keep the bake on the far arc
				end
				speciesBurst(st, "GoldFlame", { at = cameraFacing(p + UP * h * 0.4), size = H * 0.6, lifetime = 0.9, color = TINT })
			end
		end
		if t >= hitAt and not flared then
			flared = true
			cue("RingContact", st, centre)
			speciesBurst(st, "UmbraSmoke", { at = cameraFacing(centre + UP * 6), size = R * 1.6, lifetime = 1.4, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * 1), size = R * 2, lifetime = 0.45, color = TINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * H * 0.6), size = 16 * s, lifetime = 0.3, color = TINT })
		end
		if t > st.tailUntil then
			for _, sg in segs do
				free(st, sg.body)
				free(st, sg.core)
			end
			free(st, band)
			free(st, haze)
			return false
		end
		return true
	end)
	-- Performance: it rears and spreads both forepaws wide (the ring rising), then claps them together at contact.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, hitAt, 0.12, 0.35)
		motion.rootPivot = ROOT_PIVOT
		motion.root = CFrame.new(0, 0.3 * load + 0.1 * strike, 0) * rot(28 * load + 8 * strike, 0, 0)
		poseCh(motion, "foreL", rot(50, 45, 25), load)
		poseCh(motion, "foreR", rot(50, -45, -25), load)
		poseCh(motion, "foreL", rot(20, -40, -15), strike)
		poseCh(motion, "foreR", rot(20, 40, 15), strike)
		poseCh(motion, "head", rot(14, 0, 0), load)
		poseCh(motion, "jaw", rot(-28, 0, 0), strike)
		poseCh(motion, "tail", rot(40, 0, 0), load + strike)
	end
end

-- ── Q · Totality: the sky set piece (one per client) and the field ──────────────────────────────────────────
-- The sky: a sun disc and a black moon standing beyond the far edge of the field (broadside to the camera, high in the
-- frame), a white corona ring with flaring gold streamers, two long corona streamers falling to the horizon floor, and a
-- world-space copper horizon (a low arc of panels behind the field, copper glow under umbra). One per client: a second
-- Totality while it is up extends it.
local MOON_FORWARD = 80 -- studs beyond the target point (the field centre)
local MOON_Y = 24 -- centre height above the field floor (frame top ~38 there at the default camera)
local MOON_R = 14
local CURTAIN_R = 105 -- the copper horizon's radius about the field centre
local CURTAIN_PANELS = 15
local CURTAIN_SPAN = rad(150)

local skyPiece = nil

local function curtainSpecs()
	local specs = {}
	local step = CURTAIN_SPAN / CURTAIN_PANELS
	local w = CURTAIN_R * step * 1.08
	for i = 0, CURTAIN_PANELS - 1 do
		local a = -CURTAIN_SPAN * 0.5 + (i + 0.5) * step
		local dirA = Vector3.new(math.sin(a), 0, -math.cos(a)) -- local -Z forward
		local pos = dirA * CURTAIN_R
		local face = CFrame.lookAlong(Vector3.zero, -dirA).Rotation -- panel faces the field centre
		table.insert(specs, { name = "Glow" .. i, shape = BLOCK, size = Vector3.new(w, 16, 0.4), cf = CFrame.new(pos + UP * 8) * face, color = COPPER, material = NEON, alpha = 0.25 })
		table.insert(specs, { name = "Dusk" .. i, shape = BLOCK, size = Vector3.new(w, 30, 0.4), cf = CFrame.new(pos + UP * 31 + dirA * 0.6) * face, color = COPPER_DEEP, material = PLASTIC, alpha = 0.2 })
		table.insert(specs, { name = "Umbra" .. i, shape = BLOCK, size = Vector3.new(w, 40, 0.4), cf = CFrame.new(pos + UP * 66 + dirA * 1.2) * face, color = UMBRA, material = PLASTIC, alpha = 0.1 })
	end
	return specs
end
local CURTAIN = curtainSpecs()

local MOON = {
	{ name = "CoronaGlow", shape = CYL, size = Vector3.new(0.2, 3.3, 3.3), cf = CFrame.new(0, 0, -0.6) * Y90, color = COPPER, material = NEON, alpha = 0.45 },
	{ name = "Corona", shape = CYL, size = Vector3.new(0.2, 2.5, 2.5), cf = CFrame.new(0, 0, -0.4) * Y90, color = CORE, material = NEON },
	{ name = "Sun", shape = CYL, size = Vector3.new(0.2, 2, 2), cf = CFrame.new(0, 0, -0.2) * Y90, color = GOLD, material = NEON, glow = true },
	{ name = "Moon", shape = CYL, size = Vector3.new(0.3, 2.04, 2.04), cf = Y90, color = UMBRA_DEEP, material = PLASTIC },
}

local function attachSkyGrade(sk)
	if sk.graded then
		return
	end
	sk.graded = true
	requestGrade("sky", function()
		if sk.done then
			return nil
		end
		local now = sk.ghost.t -- the sky's own (cast) clock
		local near = nearCamera(sk.centre)
		local cover = smooth(window(now, sk.startAt, sk.totalAt))
		local back = smooth(window(now, sk.returnAt - 0.05, sk.returnAt + 0.5))
		local endF = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
		-- Copper first, then out; the returning light lifts it to warm gold-white before the grade clears.
		-- Kept light: the dark field, the umbra horizon and the Director's dim carry the darkness, so the corona and the
		-- marks' cores stay white-hot (gate: bright pixels at the held peak).
		local copper = { brightness = -0.03 - 0.1 * cover + 0.18 * back, contrast = 0.12 + 0.08 * cover, saturation = -0.1 * cover + 0.15 * back,
			tint = Color3.fromRGB(255, 222, 200):Lerp(Color3.fromRGB(246, 212, 192), cover):Lerp(Color3.fromRGB(255, 244, 228), back) }
		copper.w = math.min(smooth(window(now, sk.startAt, sk.startAt + 0.4)), 1 - endF) * near
		return copper
	end)
end

local function acquireSky(st, centre, floorY, dir)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if skyPiece and not skyPiece.done then
		if st.tailUntil > skyPiece.untilAt then
			skyPiece.untilAt = st.tailUntil
		end
		if ownerManual then
			attachSkyGrade(skyPiece)
		end
		skyPiece.reused = (skyPiece.reused or 0) + 1
		return skyPiece
	end
	local reduced = st.quality == "Reduced"
	local sk = {
		centre = centre, floorY = floorY, dir = dir, startAt = st.windupAt, totalAt = st.releaseAt - 0.1, returnAt = st.contactAt + 1.35,
		untilAt = st.tailUntil, quality = st.quality, poolId = tostring(st.castId) .. "#sky", reduced = reduced,
	}
	sk.ghost = { castId = sk.poolId, quality = sk.quality, meshes = {}, flips = {}, t = st.windupAt, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, slot = "Q", kind = st.kind }
	local folder = Instance.new("Folder")
	folder.Name = "S43Sky"
	folder.Parent = Workspace
	sk.folder = folder
	sk.moon = Construct.new(MOON, MOON_R, "S43Moon")
	sk.moon.model.Parent = folder
	sk.curtain = Construct.new(CURTAIN, 1, "S43Horizon")
	sk.curtain.model.Parent = folder
	-- Corona streamers: gold needles round the rim (12 Full, 6 Reduced), two long ones falling to the floor.
	sk.spikes = {}
	local n = if reduced then 6 else 12
	for i = 1, n do
		sk.spikes[i] = mesh(sk.ghost, "CutLine", { material = NEON, color = if i % 3 == 0 then GOLD_HOT else CORE, outline = false, lifetime = 30 }, sk.poolId)
	end
	sk.falls = {}
	for i = 1, 2 do
		sk.falls[i] = mesh(sk.ghost, "CutLine", { material = NEON, color = GOLD_HOT, outline = false, lifetime = 30 }, sk.poolId)
	end
	sk.flare = nil
	skyPiece = sk
	if ownerManual then
		attachSkyGrade(sk)
	end
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	sk.moon:Destroy()
	sk.curtain:Destroy()
	for h in sk.ghost.meshes do
		pcall(function()
			h:Release()
		end)
	end
	for _, h in sk.ghost.flips do
		stopFlip(h)
	end
	if Pool then
		pcall(Pool.ReleaseCast, sk.poolId)
	end
	if sk.folder then
		sk.folder:Destroy()
	end
	dropGrade("sky")
	if skyPiece == sk then
		skyPiece = nil
	end
end

local function stepSky(now)
	local sk = skyPiece
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	sk.ghost.t = now
	local dir = sk.dir
	local floorY = sk.floorY
	local toCam = towardCamera(sk.centre, -dir)
	local show = smooth(window(now, sk.startAt, sk.startAt + 0.5))
	local endF = smooth(window(now, sk.untilAt - 0.7, sk.untilAt))
	local cover = smooth(window(now, sk.startAt + 0.1, sk.totalAt))
	local back = smooth(window(now, sk.returnAt - 0.08, sk.returnAt + 0.6))
	-- The moon stands beyond the far edge of the field, high in the frame, facing the camera.
	local moonPos = sk.centre + dir * MOON_FORWARD + UP * MOON_Y
	local frame = CFrame.lookAlong(moonPos, -toCam)
	local right = frame.RightVector
	sk.moon:PivotTo(frame)
	-- The black disc slides across the sun from the right; after the diamond ring it slides on to the left.
	local slide = (1 - cover) * 2.3 - back * 0.32
	local moonPart = sk.moon.parts[4]
	moonPart.CFrame = frame * CFrame.new(slide * MOON_R, 0, 0.1) * Y90
	sk.moon:SetPartAlpha(1, clamp01(1 - (0.25 + 0.4 * cover) * show * (1 - endF))) -- copper outer glow
	sk.moon:SetPartAlpha(2, clamp01(1 - cover * show * (1 - endF) * (1 - 0.4 * back))) -- white corona appears at totality
	sk.moon:SetPartAlpha(3, clamp01(1 - show * (1 - endF)))
	sk.moon:SetPartAlpha(4, clamp01(1 - show * (1 - endF)))
	sk.moon.parts[3].Color = GOLD:Lerp(COPPER, cover):Lerp(GOLD_HOT, back)
	sk.moon:SetAlpha(0)
	-- The copper horizon: rises behind the field.
	sk.curtain:PivotTo(CFrame.lookAlong(Vector3.new(sk.centre.X, floorY - 0.5, sk.centre.Z), dir))
	local curtainA = clamp01(1 - show * (1 - endF))
	sk.curtain:SetAlpha(curtainA)
	for i, p in sk.curtain.parts do
		if i % 3 == 1 then
			p.Color = GOLD:Lerp(COPPER, 0.4 + 0.6 * cover):Lerp(GOLD_HOT, back * 0.6)
		end
	end
	-- Corona streamers: needles round the rim, flaring at totality.
	local flare = cover * (1 - endF) * (0.85 + 0.15 * math.sin(now * 7))
	for i, h in sk.spikes do
		if h then
			local a = (i - 0.5) / #sk.spikes * math.pi * 2 + 0.2
			local len = MOON_R * (0.5 + 0.7 * hash(i * 3.1)) * (0.4 + 0.6 * flare) * (1 + 0.6 * back)
			local radial = frame:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), 0))
			local p = moonPos + radial * (MOON_R * 1.05 + len * 0.5) + toCam * 0.8
			h:SetSize(Vector3.new(len, 1.6, 1.6))
			h:PivotTo(CFrame.fromMatrix(p, radial, frame.LookVector:Cross(radial)))
			h:SetTransparency(clamp01(1 - flare))
		end
	end
	-- Two corona streamers fall from the rim to the horizon floor (they ground the sky piece, 45+ tall).
	for i, h in sk.falls do
		if h then
			local sideX = (i * 2 - 3) * MOON_R * 0.45
			local top = moonPos + right * sideX - UP * MOON_R * 0.85 + toCam * 0.9
			local bottom = Vector3.new(top.X, floorY, top.Z)
			local len = (top - bottom).Magnitude
			h:SetSize(Vector3.new(len, 1.6, 1.6))
			h:PivotTo(CFrame.fromMatrix((top + bottom) * 0.5, -UP, right))
			h:SetTransparency(clamp01(1 - flare * 0.95))
		end
	end
	-- Corona flare bake behind the moon (loop), from totality.
	if not sk.flare and now >= sk.totalAt - 0.1 then
		sk.flare = speciesBurst(sk.ghost, "CoronaFlare", { at = function()
			return CFrame.lookAt(moonPos - toCam * 1.5, moonPos + toCam)
		end, size = MOON_R * 4.2, loopFor = math.max(0.3, sk.untilAt - now - 0.2), brightness = 1.4, color = WHITETINT }, sk.poolId) or false
	end
	-- Diamond ring: one white star on the moon's trailing rim as the light returns.
	if not sk.diamond and now >= sk.returnAt - 0.08 then
		sk.diamond = true
		local p = moonPos - right * MOON_R * 0.95 + UP * MOON_R * 0.3 + toCam * 2
		burst(sk.ghost, "Energy", "Starburst", { at = cameraFacing(p), size = 34, lifetime = 0.5, color = WHITETINT }, sk.poolId)
		burst(sk.ghost, "Energy", "MuzzleFlare", { at = cameraFacing(p), size = 22, lifetime = 0.35, color = WHITETINT }, sk.poolId)
	end
	law11Construct(sk.curtain, floorY)
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local s = st.scale
	local dir = st.direction
	local right = rightOf(dir)
	local fieldFp = (fp.parts and fp.parts[#fp.parts]) or fp
	local centre0 = typeof(fieldFp.origin) == "Vector3" and fieldFp.origin or (st.aim or st.origin or Vector3.zero)
	local floorY = floorBelow(centre0 + UP * 3).Y
	local centre = Vector3.new(centre0.X, floorY, centre0.Z)
	local R = fieldFp.radius or 40
	pawGlint(st, "CastOrigin")
	local sky = acquireSky(st, centre, floorY, dir)
	st.sky = sky
	local burstAt = st.contactAt + 1.45
	for _, part in st.parts do
		if part.index == #(fp.parts or {}) then
			burstAt = part.at
		end
	end
	-- The dark field, rimmed copper.
	addLayer(st, darkFloor(st, fieldFp, st.releaseAt - 0.4, st.releaseAt, st.tailUntil, { name = "darkField", alpha = 0.22, rim = COPPER, fadeOut = 0.9 }))
	-- Two gold eyes in the dark over the field.
	local EYES = {}
	for sgn = -1, 1, 2 do
		table.insert(EYES, { name = "Eye", shape = BALL, size = Vector3.new(5.2, 2.1, 0.5), cf = CFrame.new(sgn * 4.4, 0, 0) * rot(0, 0, sgn * -12), color = GOLD, material = NEON, glow = true })
		table.insert(EYES, { name = "Pupil", shape = BLOCK, size = Vector3.new(0.7, 1.9, 0.3), cf = CFrame.new(sgn * 4.4, 0, 0.3), color = UMBRA_DEEP, material = PLASTIC })
	end
	local eyes = construct(st, EYES, s, "S43Eyes")
	eyes:SetAlpha(1)
	addLayer(st, function(t)
		local open = envelope(t, st.releaseAt - 0.05, burstAt + 0.1, 0.18, 0.12)
		local blink = 1 - envelope(t, st.contactAt + 0.45, st.contactAt + 0.6, 0.05, 0.08) * 0.9
		local pos = centre + dir * (R * 0.35) + UP * 15 * s
		local frame = CFrame.lookAlong(pos, -towardCamera(pos, -dir))
		eyes:SetScale(s * (0.6 + 0.4 * open))
		eyes:PivotTo(frame)
		for i, p in eyes.parts do
			if i % 2 == 1 then
				p.Size = Vector3.new(5.2, 2.1 * blink, 0.5) * eyes.scale
			end
		end
		eyes:SetGlow(envelope(t, st.releaseAt, st.releaseAt + 0.3, 0.05, 0.2))
		eyes:SetAlpha(1 - open)
		law11Construct(eyes, floorY)
		stamp(st, "eyes", open)
		return t < burstAt + 0.2
	end)
	-- The claw marks: each mark part lights at its server time from one end to the other, gold, 30 long, from every
	-- direction; at the burst every mark flares white-hot and a light fan rises off it.
	local nBurst = 0
	local maxBurst = if st.quality == "Reduced" then 2 else 4
	for _, part in st.parts do
		local mfp = partFootprint(st, part)
		if mfp and mfp.kind == "lane" then
			local d = unitFlat(mfp.direction, dir)
			local mr = rightOf(d)
			local len = mfp.length or 30
			local w = mfp.width or 13.6
			local a = Vector3.new(mfp.origin.X, floorY, mfp.origin.Z)
			local b = a + d * len
			local mid = (a + b) * 0.5
			local markAt = part.at
			local cut = mesh(st, "ClawCut3", { material = NEON, color = GOLD, outline = true, outlineColor = UMBRA })
			local hot = if st.quality == "Reduced" then nil else mesh(st, "ClawCut3", { material = NEON, color = CORE, outline = false })
			local sheaf = mesh(st, "StreakSheaf", { material = NEON, color = GOLD_HOT, outline = false })
			local fired, flared = false, false
			addLayer(st, function(t)
				if t < markAt - 0.03 then
					hide(cut)
					hide(hot)
					hide(sheaf)
					return true
				end
				-- The stroke draws along the mark in 0.07 s, then holds lit in the dark until the burst.
				local draw = easeOut(window(t, markAt - 0.03, markAt + 0.05), 2)
				local fade = window(t, burstAt + 0.25, burstAt + 1.0)
				local flash = envelope(t, burstAt - 0.02, burstAt + 0.3, 0.02, 0.25)
				local L = len * draw * 0.96
				local c = a + d * (L * 0.5)
				-- Lying flat: local Y along the mark, local X across it, local -Z up.
				local frame = CFrame.fromMatrix(Vector3.new(c.X, floorY + 0.2, c.Z), mr, d)
				local sz = Vector3.new(w * 0.9, L, 0.5)
				if cut then
					cut:SetSize(sz)
					cut:PivotTo(pivotFor("ClawCut3", frame, sz))
					cut:SetColor(GOLD:Lerp(GOLD_HOT, flash))
					law11Set(cut, clamp01(fade ^ 1.2), floorY)
				end
				if hot then
					local hz = sz * Vector3.new(0.6, 0.98, 1.1)
					hot:SetSize(hz)
					hot:PivotTo(pivotFor("ClawCut3", frame * CFrame.new(0, 0, -0.08), hz))
					law11Set(hot, clamp01(1 - math.max(0.75, 0.95 * math.max(envelope(t, markAt - 0.03, markAt + 0.2, 0.02, 0.15), flash)) + fade), floorY)
				end
				-- The swipe itself: a streak sheaf racing along the mark as it draws, and rising off it at the burst.
				if sheaf then
					local sk = envelope(t, markAt - 0.03, markAt + 0.12, 0.02, 0.08)
					local rise = envelope(t, burstAt, burstAt + 0.5, 0.04, 0.4)
					if sk > 0 then
						local hs = Vector3.new(w * 0.7, 2.2, 9)
						sheaf:SetSize(hs)
						sheaf:PivotTo(CFrame.lookAlong(a + d * L + UP * 1.4, d))
						law11Set(sheaf, 1 - sk, floorY)
					elseif rise > 0 then
						local hs = Vector3.new(w * 0.5, 1.6, 6 * s)
						sheaf:SetSize(hs)
						sheaf:PivotTo(CFrame.fromMatrix(mid + UP * (2 + 8 * rise), -mr, d)) -- streak heads (-Z) point up
						law11Set(sheaf, 1 - rise, floorY)
					else
						hide(sheaf)
					end
				end
				if t >= markAt and not fired then
					fired = true
					cue("ClawMark", st, mid)
				end
				if t >= burstAt and not flared then
					flared = true
					if nBurst < maxBurst then
						nBurst += 1
						speciesBurst(st, "ClawBurst", { at = cameraFacing(mid + UP * 4), size = 26 * s, lifetime = 0.8, color = TINT })
					end
				end
				stamp(st, "clawMarks", (1 - fade) * draw)
				if t > burstAt + 1.05 then
					free(st, cut)
					free(st, hot)
					free(st, sheaf)
					return false
				end
				return true
			end)
		end
	end
	-- The returning light: the field floods gold-copper from the moon side, smoke billows off, the field rim rings.
	local lightFlood = mesh(st, "ShockDisc", { material = NEON, color = GOLD, outline = false })
	local flooded = false
	addLayer(st, function(t)
		if t < burstAt then
			hide(lightFlood)
			return true
		end
		if not flooded then
			flooded = true
			cue("Diamond", st, centre)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = R * 2, lifetime = 0.8, color = COPPERTINT })
			speciesBurst(st, "UmbraSmoke", { at = cameraFacing(centre + UP * 8), size = R * 1.4, lifetime = 1.6, color = COPPERTINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(centre + UP * 4), size = 30 * s, lifetime = 0.5, color = WHITETINT })
		end
		local k = window(t, burstAt, burstAt + 0.9)
		local rr = R * (0.3 + 0.68 * easeOut(k, 2.4))
		if lightFlood then
			local sz = Vector3.new(2 * rr, 1.2, 2 * rr)
			lightFlood:SetSize(sz)
			lightFlood:PivotTo(CFrame.new(centre + UP * 0.1))
			lightFlood:SetColor(GOLD_HOT:Lerp(COPPER, k))
			law11Set(lightFlood, clamp01(0.1 + k ^ 1.3), floorY)
		end
		stamp(st, "lightFlood", rr * (1 - k))
		if k >= 1 then
			free(st, lightFlood)
			return false
		end
		return true
	end)
	-- Performance: it rears on its hind legs facing the moon through the wind-up (head up), drops and claws left-right
	-- through the dozen marks, and roars at the returning light.
	st.perform = function(t, motion)
		local rear = envelope(t, st.windupAt, st.releaseAt + 0.1, 0.5, 0.18)
		local claws = envelope(t, st.releaseAt, burstAt - 0.1, 0.06, 0.1)
		local roar = envelope(t, burstAt - 0.05, burstAt + 0.7, 0.06, 0.4)
		motion.rootPivot = ROOT_PIVOT
		motion.root = CFrame.new(0, 0.4 * rear + 0.2 * roar, 0) * rot(48 * rear + 12 * roar - 6 * claws, 0, 0)
		poseCh(motion, "head", rot(26, 0, 0), rear)
		poseCh(motion, "foreL", rot(60, 10, 10), rear)
		poseCh(motion, "foreR", rot(60, -10, -10), rear)
		local beat = math.sin(t * 22)
		poseCh(motion, "foreL", rot(30 * beat, 25 * beat, 0), claws)
		poseCh(motion, "foreR", rot(-30 * beat, 25 * beat, 0), claws)
		poseCh(motion, "spine", rot(0, 10 * beat, 0), claws)
		poseCh(motion, "head", rot(18, 0, 0), roar)
		poseCh(motion, "jaw", rot(-34, 0, 0), roar)
		poseCh(motion, "earL", rot(-30, 0, 0), roar + rear * 0.5)
		poseCh(motion, "earR", rot(-30, 0, 0), roar + rear * 0.5)
		poseCh(motion, "tail", rot(50, 0, 0), rear + roar)
	end
end

-- ── Totality on any move: the spent cast is played in darkness (a short local dusk grade). ───────────────────
local function totalityGrade(st)
	if not st.spent or st.slot == "Q" then
		return
	end
	local id = "totality:" .. tostring(st.castId)
	local centre = (typeof(st.footprint) == "table" and st.footprint.origin) or st.origin or Vector3.zero
	if st.kind == "avatar" and player and st.userId == player.UserId then
		requestGrade(id, function()
			if st.done then
				return nil
			end
			local now = st.t or st.windupAt
			local w = envelope(now, st.windupAt, st.tailUntil, 0.12, 0.3) * nearCamera(centre) * 0.7
			-- Subtle: the umbra floor under the scaled footprint carries the darkness; a heavy grade washed the frame (r5T).
			return { w = w, brightness = -0.1, contrast = 0.1, saturation = -0.1, tint = Color3.fromRGB(244, 206, 186) }
		end)
		st.gradeId = id
	end
	if st.kind == "pet" or st.kind == "avatar" then
		local at = socketPos(st, "CastOrigin")
		burst(st, "Energy", "Starburst", { at = cameraFacing(at + UP * 2), size = 8, lifetime = 0.4, color = WHITETINT })
	end
end

-- ── Cleanup ──────────────────────────────────────────────────────────────────────────────────────
finishState = function(st)
	if st.done then
		return
	end
	st.done = true
	for h in st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(st.meshes)
	for _, h in st.flips do
		stopFlip(h)
	end
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	for _, c in st.constructs or {} do
		c:Destroy()
	end
	if st.gradeId then
		dropGrade(st.gradeId)
	end
	casts[st.castId] = nil
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local function onAccepted(payload)
	local kit = payload.abilityKit
	if type(kit) ~= "table" or (kit.kitId or kit.speciesId) ~= KIT_ID or payload.replay then
		stats.ignored += 1
		return
	end
	if casts[payload.castId] then
		return
	end
	stats.accepted += 1
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	st.t = clockOf(st.castId)
	noteMeter(st)
	local ok0, err0 = pcall(totalityGrade, st)
	if not ok0 then
		noteError(err0)
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S43] " .. tostring(err))
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		onAccepted(payload)
		return
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	if kind == "CastResolved" then
		st.resolved = true
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S43.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S43.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if skyPiece then
			endSky(skyPiece)
		end
		stepGrade()
		stepMeters(serverNow())
		return
	end
	stats.frames += 1
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and (model.PrimaryPart or rigOf(model)) then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	-- A body that a cast hid last frame and no cast poses now gets its transparency back.
	for model, rig in rigs do
		if rig.hidden and not petMotions[model] and model.Parent then
			petMotions[model] = {}
		end
	end
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S43.Stats.poseMicros += us
		S43.Stats.poseFrames += 1
		S43.Stats.poseMaxMicros = math.max(S43.Stats.poseMaxMicros, us)
		if not ok then
			noteError(err)
		end
	end
	-- Casts end on the cast clock: a Director.Freeze hold (gate tool) keeps them alive.
	for id, st in casts do
		qualityOf(st)
		local alive = false
		for i = #st.layers, 1, -1 do
			local ok, keep = pcall(st.layers[i], st.t)
			if not ok then
				noteError(keep)
				keep = false
			end
			if keep then
				alive = true
			else
				table.remove(st.layers, i)
			end
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	-- The sky runs on the clock of the Q that raised it (frozen with it by a gate hold).
	if skyPiece then
		local owner = nil
		for _, st in casts do
			if st.sky == skyPiece then
				owner = st
				break
			end
		end
		local ok, err = pcall(stepSky, if owner then owner.t else now)
		if not ok then
			noteError(err)
		end
	end
	stepGrade()
	stepMeters(now)
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S43.Start()
	if started then
		return
	end
	started = true
	S43.connections = {}
	RunService:BindToRenderStep("S43SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			noteError(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S43.stopped then
			return
		end
		S43.connections[#S43.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" },
			{ "Energy", "RingPulse" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" } }
		if Species then
			for _, effect in { "CoronaFlare", "UmbraSmoke", "GoldFlame", "ClawBurst" } do
				if Species[effect] then
					table.insert(list, { LIB, effect })
				end
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S43.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, meshes = meshN, constructs = #(st.constructs or {}), spent = st.spent, scale = st.scale, wind = st.wind })
	end
	local meterInfo = {}
	for userId, m in meters do
		meterInfo[tostring(userId)] = { count = m.count, need = m.need, shown = m.shown, built = m.c ~= nil }
	end
	local rigInfo = {}
	for model, rig in rigs do
		local n = 0
		for _ in rig.map or {} do
			n += 1
		end
		table.insert(rigInfo, { name = model.Name, kind = rig.kind or "atlas", channels = n, profiled = rig.profiled, hidden = rig.hidden })
	end
	return { stats = stats, live = live, sky = skyPiece ~= nil, meters = meterInfo, species = Species ~= nil, grade = grade.effect ~= nil,
		rigs = rigInfo, pose = S43.Stats }
end

-- Studio capture helper: wait for the next S43 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S43.WaitFreeze(slot, field, offset, kind, timeout)
	if not IS_STUDIO then
		return nil
	end
	local deadline = os.clock() + (timeout or 10)
	local st
	while os.clock() < deadline do
		for _, candidate in casts do
			if candidate.slot == slot and (kind == nil or candidate.kind == kind) and not candidate.frozenSeen then
				st = candidate
				break
			end
		end
		if st then
			break
		end
		task.wait()
	end
	if not st then
		return { error = "no cast" }
	end
	st.frozenSeen = true
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	while clockOf(st.castId) < target and os.clock() < deadline + 10 do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S43.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, spent = st.spent }
end

function S43.Thaw()
	S43.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy and require a fresh clone whose Source the command bar has set.
function S43.Stop()
	S43.stopped = true
	RunService:UnbindFromRenderStep("S43SpeciesLayers")
	for _, c in S43.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if skyPiece then
		endSky(skyPiece)
	end
	for userId, m in meters do
		if m.c then
			m.c:Destroy()
		end
		meters[userId] = nil
	end
	grade.requests = {}
	stepGrade()
end

function S43.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S43.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S43StudioBridge")
	if bridge then
		bridge.OnInvoke = function(command, ...)
			local fn = fresh[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
	end
	return true
end

function S43.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe: play one species bake at a point and report the handle (game VM).
function S43.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "CoronaFlare", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s43probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3, lifetime = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s43probe") }
end

-- Studio bench: re-pose cost of n S43 atlas bodies with a full cast pose.
function S43.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = ROOT_PIVOT, root = CFrame.new(0, 1.2, 0) * rot(40, 0, 0) }
			poseCh(motion, "head", rot(20, 15, 5), 1)
			poseCh(motion, "spine", rot(5, -10, 0), 1)
			poseCh(motion, "foreL", rot(50, 10, 0), 1)
			poseCh(motion, "foreR", rot(50, -10, 0), 1)
			poseCh(motion, "hindL", rot(-15, 0, 0), 1)
			poseCh(motion, "hindR", rot(-15, 0, 0), 1)
			poseCh(motion, "jaw", rot(-20, 0, 0), 1)
			poseCh(motion, "tail", rot(40, 10, 0), 1)
			applyPose(m, motion)
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

S43.Moves = Moves
S43.Construct = Construct
S43.CHANNELS = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S43StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S43StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S43[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S43.Start()

return S43
