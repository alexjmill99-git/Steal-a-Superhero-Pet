--!nonstrict
-- S39 Jadestance species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s39-1130).
--
-- Kit: Shared.Pets.AbilityKits.S39 (roster-1 "S39 Jadestance": chi martial artist, Tier 3, Standard). Template: S50
-- Sevenbell (atlas body); plumbing copied from S35 Luckdial (atlas, re-themed). This module draws what is specific to
-- the species on top of the Cast Director's shared spectacle stack: the brush-stroke after-images (jade Neon strokes
-- with a white-hot core on the leading part and an ink-grey wash set behind them, away from the camera), the pooled
-- hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species
-- bakes in Shared.Vfx.S39JadestanceNiagara, library "Jadestance"), the stance aura of the hook and the cast performance
-- of the pet body, keyed by anatomical channel through CHANNELS: the skinned JadestanceRig heron (rebuild b05, cloud
-- v278) on the S13/S30 bone seam, with the AtlasPetRig crane (ATLAS_GROUPS) kept as the fallback. The avatar's body belongs to the universal
-- cast clip (AvatarCastAnimator); S39 only holds a chi glow on that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S39". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and the gate's Freeze hold these layers with the rest of the cast. Casts end
-- on the cast clock (no real-time safety net). The hook arrives as abilityKit.hook.chi ({ count, max, rate, idleFrom,
-- spent, scale, reachOnly }, server op gain at = "idle" + spend reachOnly): a spending cast is drawn at its doubled
-- footprint, and between casts the stance aura climbs with the chi the server will add at the next acceptance.
-- Ownership in motion: the chi glow follows the hand (avatar) or the beak socket (pet) every frame through wind-up;
-- the F charge point follows the wingtip until release; after-images, fronts and the dragon are planted on the server's
-- footprint at release. Law 11: every species part fades through GroundReaction.WarningFactor each frame, tested per
-- part at no lower than the floor (B7).
--
-- Studio test entry: S39.Debug(), S39.LayerLog(), S39.WaitFreeze(), S39.Bench() through the S39StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S39 = {}

local KIT_ID = "S39"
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
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = optional(Vfx, "MeshKit")
local Species = nil -- the species bakes (S39JadestanceNiagara), registered as AbilityLibrary.Jadestance
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S39JadestanceNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Jadestance = lib.Jadestance or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(236, 255, 228) -- kit core: white jade
local JADE = Color3.fromRGB(80, 204, 104) -- kit saturated: jade
local JADE_HOT = Color3.fromRGB(150, 236, 150)
local CELADON = Color3.fromRGB(176, 226, 180) -- kit accent: pale celadon (after-image bodies, feather vanes)
local INK = Color3.fromRGB(38, 44, 42) -- kit dark: ink grey (sumi wash, alpha blended; not near-black)
local INK_DEEP = Color3.fromRGB(30, 36, 34)
local CINNABAR = Color3.fromRGB(206, 58, 48) -- kit complement / third hue: the dragon's eyes and seal stamps
local TINT = { emissive = JADE, core = CORE, dark = INK }
local CELTINT = { emissive = CELADON, core = CORE, dark = INK }

-- Every cast performance is keyed by anatomical channel, so a rebuilt rig is a map edit (batch 2 rule).
-- JadestanceRig (skinned heron, rebuild b05, cloud v278; BodyPlanPose profile S39, kind bird): channel -> bones, each
-- { bone, weight } (S30's MacewingRig seam). beak, tail and crest are dropped on the rig: it has no jaw, tail or crest
-- bone (the beak is rigid, the folded wings hide the tail). SacL/SacR stay rigid on the body.
local CHANNELS = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	wingL = { { "WingL", 0.7 }, { "WristL", 0.3 } },
	wingR = { { "WingR", 0.7 }, { "WristR", 0.3 } },
	legL = { { "LegL", 0.7 }, { "FootL", 0.3 } },
	legR = { { "LegR", 0.7 }, { "FootR", 0.3 } },
}
-- The AtlasPetRig crane (fallback, a private build without the rig): channel -> rigid group. The crane's neck strokes
-- belong to its Body group.
local ATLAS_GROUPS = {
	spine = "Body",
	head = "Head",
	beak = "FaceJaw",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
	crest = "Crest",
}
local GROUP_CHANNEL = {}
for channel, group in ATLAS_GROUPS do
	GROUP_CHANNEL[group] = channel
end

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, strokes = 0, auras = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
local routed = false

-- ── Audio envelope hooks (no sounds yet; S39 deliver\audio-cues.md lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S39.SetAudioHook(fn)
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

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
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
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality, reachK = st.reachK,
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

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	-- A loop bake holds only as long as its particle lives: a held loop needs lifetime = loopFor.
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

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local LIB = "Jadestance" -- species Niagara library (S39JadestanceNiagara, registered at module start)
local floorBelow -- forward: defined with the caster sockets
-- Until the species sheets are uploaded, each species layer falls back to the closest shared bake (ink wash -> the
-- Impact smoke, chi burst -> the Energy impact, roar -> the Energy starburst), so the layer's job is still done.
local CELL_SCALE = { ChiBurst = 44 / 30, DragonRoar = 56 / 40 }
local FALLBACK = { InkWash = { "Impact", "SmokeLinger" }, ChiBurst = { "Energy", "EnergyImpact" }, DragonRoar = { "Energy", "Starburst" } }
local function speciesBurst(st, effect, opts)
	if Species and Species[effect] then
		-- The call sites size each layer for the content; t02 baked ChiBurst and DragonRoar in wider cells (44 and 56
		-- studs, so flung droplets stay inside), so the cell is drawn larger for the same content size.
		opts.size = opts.size and opts.size * (CELL_SCALE[effect] or 1)
		return burst(st, LIB, effect, opts)
	end
	local fb = FALLBACK[effect]
	if not fb then
		return nil
	end
	if effect == "InkWash" then
		-- The shared smoke is a low ground bake: lay it at the wash's floor point, smaller, never camera-facing in the
		-- air (a camera-facing dark blob washes the frame, lead 30 Nov).
		opts.passes = { "dark" }
		opts.color = { dark = INK_DEEP }
		local at = opts.at
		local pos = if typeof(at) == "CFrame" then at.Position elseif typeof(at) == "Vector3" then at else nil
		if pos then
			opts.at = CFrame.new(floorBelow(pos))
		end
		opts.size = (opts.size or 20) * 0.6
		opts.low = true
	end
	return burst(st, fb[1], fb[2], opts)
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S39Props"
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

local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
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
		-- The model pivot (floor, facing): the skinned rig's PrimaryPart is its skin mesh, centred 4 studs up.
		return model and model.PrimaryPart and model:GetPivot()
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

-- A socket's world position this frame: a rig Bone (with the pose written this frame) or an atlas Attachment.
local function socketPosition(a)
	if a:IsA("Bone") then
		return a.TransformedWorldCFrame.Position
	end
	return a.WorldPosition
end

local function findBone(model, name)
	local found = model and model:FindFirstChild(name, true)
	return if found and found:IsA("Bone") then found else nil
end

-- The point the cast's chi leaves from: the beak socket (pet) or the casting hand (avatar), every frame.
local function handPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = findAttachment(model, "CastOrigin")
		if a then
			return socketPosition(a)
		end
	else
		local _, hand = avatarParts(st.userId)
		if hand then
			return hand.Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 2 else (st.origin or Vector3.zero) + UP * 3
end

-- The wingtip the F charge rests on: in front of the crane's right wing (pet) or the hand (avatar).
local function wingtipPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		-- JadestanceRig: past the right wrist along the posed wing (shoulder -> wrist), so the charge rides the wing.
		local wing, wrist = findBone(model, "WingR"), findBone(model, "WristR")
		if wing and wrist then
			local w0, w1 = wing.TransformedWorldCFrame.Position, wrist.TransformedWorldCFrame.Position
			local along = w1 - w0
			if along.Magnitude > 0.01 then
				return w1 + along.Unit * 1.4 * model:GetScale()
			end
		end
		local root = model and model.PrimaryPart and model:GetPivot()
		if root then
			return (root * CFrame.new(1.4, 4.4, -4.2)).Position
		end
	end
	return handPoint(st) + st.direction * 1.6
end

floorBelow = function(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal" } do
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
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
	return if hit then hit.Position else position
end

local function cameraPosition()
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.new(0, 20, 0)
end

local function cameraFacing(position)
	return CFrame.lookAt(position, cameraPosition())
end

-- ── Cast performance: JadestanceRig (skinned, cloud v278) or the AtlasPetRig crane ────────────────
-- The performance is keyed by anatomical channel plus a root motion about the model origin (the floor under the bird).
-- Model axes: -Z forward, +X right. Positive pitch raises the front of a part (head up, leg forward); positive yaw turns
-- it left; positive roll raises the right side (a right wing up). Each body maps the channels:
-- * JadestanceRig (skinned, BodyPlanPose profile S39, kind bird): CHANNELS -> bones, the S13/S21/S30 seam. Deltas in
--   model space are turned into each bone's local frame with the model-pivot basis PetController's setBone uses,
--   multiplied onto the bones BodyPlanPose drives (profile.drives) and written absolutely (then reset) on any other.
--   The root motion goes onto Body as a turn about the root pivot.
-- * The atlas crane (fallback, a private build without the rig): ATLAS_GROUPS -> rigid groups. PetController poses the
--   anchored BlockArt with BulkMoveTo; every articulation group turns about its own pivot and children follow.
-- Both run at RenderPriority.Character + 2, after PetController and BodyPlanPose have posed the body this frame.
local rigs = setmetatable({}, { __mode = "k" })

local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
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
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	rigs[model] = rig
	return rig
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [channel] = CFrame }
local function applyAtlas(model, motion)
	local rig = rigOf(model)
	if not rig then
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
		local channel = GROUP_CHANNEL[g.name]
		local m = channel and motion[channel]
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
end

-- The skinned seam (S13 / S21 / S30): bones with the model-pivot basis PetController's setBone uses.
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")
local skinned = setmetatable({}, { __mode = "k" })
local SINK_K = 0.15 -- share of a root drop the skinned heron keeps (its feet stay on the floor)
local function skinnedRig(model)
	local cached = skinned[model]
	if cached ~= nil then
		return cached or nil
	end
	if model:FindFirstChild("Articulation") then
		skinned[model] = false
		return nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		skinned[model] = false
		return nil
	end
	local driven = {}
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, profile = pcall(BodyPlanPose.Get, species)
		for _, name in (ok and profile and profile.drives) or {} do
			driven[name] = true
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { model = model, map = {}, scale = model:GetScale(), written = {} }
	for channel, targets in CHANNELS do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local rest = pivotInv * restWorld(bone)
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = rest.Rotation, inv = rest.Rotation:Inverse(),
					origin = rest.Position, driven = driven[target[1]] == true })
			end
		end
	end
	skinned[model] = rig
	return rig
end

local function applySkinned(rig, motion)
	local scale = rig.scale
	local touched = {}
	for channel, entries in rig.map do
		local d0 = motion[channel]
		for _, entry in entries do
			local d = d0
			if d and entry.weight ~= 1 then
				d = CFrame.identity:Lerp(d, entry.weight)
			end
			if channel == "spine" and motion.root then
				-- root motion about the root pivot (the floor), expressed about the Body bone's origin (model space)
				-- The heron's legs hang from Body, so a root drop would sink its feet into the floor (the atlas crane
				-- sank with its BlockArt the same way). On the rig only SINK_K of a drop is kept; the profile's crouch
				-- and the leg channels carry the deep stance.
				local p = (motion.rootPivot or Vector3.zero) * scale - entry.origin
				local rp = motion.root.Position
				if rp.Y < 0 then
					rp = Vector3.new(rp.X, rp.Y * SINK_K, rp.Z)
				end
				local root = CFrame.new(rp * scale) * motion.root.Rotation
				local about = CFrame.new(p) * root * CFrame.new(-p)
				d = if d then about * d else about
			end
			if d then
				local l = entry.inv * d * entry.basis
				if entry.driven then
					entry.bone.Transform = entry.bone.Transform * l
				else
					entry.bone.Transform = l
					touched[entry.bone] = true
				end
			end
		end
	end
	-- Bones BodyPlanPose does not drive go back to rest when no cast poses them.
	for bone in rig.written do
		if not touched[bone] then
			bone.Transform = CFrame.identity
		end
	end
	rig.written = touched
end

local function applyPose(model, motion)
	local rig = skinnedRig(model)
	if rig then
		applySkinned(rig, motion)
	else
		applyAtlas(model, motion)
	end
end

-- Pose accumulator keyed by channel: pose(motion, "wingR", cframe, weight) composes weighted rotations per channel.
-- A channel the body has no bone or group for (beak, tail, crest on the rig) is simply not applied.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

-- Phase weights for a strike: load over the wind-up, strike through release, recover after.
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
	local chi = type(kit.hook) == "table" and kit.hook.chi or nil
	local reachK = if type(chi) == "table" and chi.spent and type(chi.scale) == "number" then chi.scale else 1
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		strokes = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		chi = chi,
		reachK = reachK, -- full chi: the server doubled this cast's reach; heroes follow the placed footprint
		heightK = 1 + 0.25 * (reachK - 1),
		started = clockOf(payload.castId),
	}
	local fp = kit.footprint
	if typeof(fp) == "table" and typeof(fp.direction) == "Vector3" then
		st.direction = unitFlat(fp.direction, st.direction)
	end
	st.right = rightOf(st.direction)
	st.base = floorBelow(st.origin or Vector3.zero)
	st.floorY = st.base.Y
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local function partFootprint(st, index)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[index]
	end
	return fp
end

-- A point in the cast's frame: f studs along the aim, u up from the caster's floor, s to the right.
local function local3(st, f, u, s)
	return st.base + st.direction * f + UP * u + st.right * (s or 0)
end

-- Law 11: inside an active enemy warning, species parts keep at most 35% opacity. Tested at no lower than the floor (B7).
local function warningOpacity(position, floorY)
	if Ground and Ground.WarningFactor then
		if floorY and position.Y < floorY + 0.3 then
			position = Vector3.new(position.X, floorY + 0.3, position.Z)
		end
		local ok, k = pcall(Ground.WarningFactor, position, true) -- any height: species art stands taller than 4 studs
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- ── Kit stand-ins (legacy-29 phase 2, claude-legacy29-p2b-1211) ─────────────────────────────────────
-- A table that answers Size, CFrame, Position, Transparency, Color, Parent and Destroy like a Part and draws its box as
-- a pooled kit mesh or a Beam: pane = GlassPane on the box's XY face (thin on Z, pivot at its bottom edge); bar =
-- BeamCylinder along the box's longest axis (or opts.axis), a third wider (it draws about 1/1.33 of its box); orb =
-- SphereShell at the smallest axis (as a Ball draws); flat = a Beam in the box's XY plane (length X, width Y); ribbon = a
-- camera-facing Beam along the longest axis (or opts.axis). A refused mesh falls back to opts.fallback ("flat" or
-- "ribbon"), or returns nil so the caller keeps its Part. `_h.Part` is the drawn mesh (law 11 probes test it).
local KitStand = {}
local KIT_MESH = { pane = "GlassPane", bar = "BeamCylinder", orb = "SphereShell" }
local KIT_ENERGY = { [Enum.Material.Neon] = true, [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true }
local KIT_PARK = CFrame.new(0, -4096, 0)

local function kitLong(size, axis)
	if axis == "X" or (axis == nil and size.X >= size.Y and size.X >= size.Z) then
		return size.X, size.Y, size.Z, CFrame.Angles(0, 0, -math.pi / 2), Vector3.xAxis
	elseif axis == "Z" or (axis == nil and size.Z >= size.Y) then
		return size.Z, size.X, size.Y, CFrame.Angles(math.pi / 2, 0, 0), Vector3.zAxis
	end
	return size.Y, size.X, size.Z, CFrame.identity, Vector3.yAxis
end

local function kitDraw(s)
	local size, cf = s._size, s._cf
	local h = s._h
	if h then
		if h.released then
			return
		end
		if s.kind == "pane" then
			h:SetSize(size)
			h:PivotTo(cf * CFrame.new(0, -size.Y * 0.5, 0))
		elseif s.kind == "bar" then
			local len, w1, w2, rot = kitLong(size, s.axis)
			h:SetSize(Vector3.new(math.max(0.05, w1 * 1.33), math.max(0.05, len), math.max(0.05, w2 * 1.33)))
			h:PivotTo(cf * rot * CFrame.new(0, -len * 0.5, 0))
		else
			local d = math.max(0.05, math.min(size.X, size.Y, size.Z))
			h:SetSize(Vector3.new(d, d, d))
			h:PivotTo(cf)
		end
		return
	end
	local b = s._beam
	if not b then
		return
	end
	local len, axisLocal, w
	if s.kind == "flat" then
		len, axisLocal, w = size.X, Vector3.xAxis, size.Y
	else
		local l, w1, w2, _, ax = kitLong(size, s.axis)
		len, axisLocal, w = l, ax, math.max(w1, w2)
	end
	local half = cf:VectorToWorldSpace(axisLocal) * (len * 0.5)
	local p0, p1 = cf.Position - half, cf.Position + half
	if s.kind == "flat" then
		s._a0.WorldCFrame = CFrame.fromMatrix(p0, cf.ZVector, cf.YVector)
		s._a1.WorldCFrame = CFrame.fromMatrix(p1, cf.ZVector, cf.YVector)
	else
		s._a0.WorldPosition, s._a1.WorldPosition = p0, p1
	end
	local ww = w * s.widthK
	b.Width0, b.Width1 = ww, ww
end

local function kitAlpha(s)
	local t = math.clamp(s._tr, 0, 1)
	if s._h then
		if not s._h.released then
			s._h:SetTransparency(t)
		end
	elseif s._beam then
		s._beam.Transparency = NumberSequence.new(t)
	end
end

KitStand.__index = function(s, k)
	if k == "CFrame" then
		return s._cf
	elseif k == "Position" then
		return s._cf.Position
	elseif k == "Size" then
		return s._size
	elseif k == "Transparency" then
		return s._tr
	elseif k == "Color" then
		return s._color
	elseif k == "Parent" then
		return if s._dead then nil else Workspace
	end
	return KitStand[k]
end

KitStand.__newindex = function(s, k, v)
	if s._dead then
		return
	end
	if k == "CFrame" then
		s._cf = v
		kitDraw(s)
	elseif k == "Size" then
		s._size = v
		kitDraw(s)
	elseif k == "Transparency" then
		s._tr = v
		kitAlpha(s)
	elseif k == "Color" then
		s._color = v
		if s._h then
			if not s._h.released then
				s._h:SetColor(v)
			end
		elseif s._beam then
			s._beam.Color = ColorSequence.new(v)
		end
	elseif k ~= "Parent" then
		rawset(s, k, v) -- Material, Shape, Name ...: kept, not drawn
	end
end

function KitStand.Destroy(s)
	if s._dead then
		return
	end
	s._dead = true
	if s._h then
		pcall(function()
			s._h:Release()
		end)
	end
	if s._beam then
		s._beam:Destroy()
		s._a0:Destroy()
		s._a1:Destroy()
	end
end

function KitStand.GetAttribute()
	return nil
end

function KitStand.SetAttribute() end

-- The drawn instance for a law 11 probe: the pooled mesh, or the stand-in itself (its box) for a Beam.
local function kitDrawn(p)
	if typeof(p) ~= "Instance" and p._h and not p._h.released and p._h.Part then
		return p._h.Part
	end
	return p
end

-- opts: { castId, quality, lifetime, fallback, axis, outline, outlineColor, emission, brightness, unlit, zOffset, widthK, name }
local function kitStand(kind, color, material, opts)
	opts = opts or {}
	local s = { kind = kind, axis = opts.axis or false, widthK = opts.widthK or 1, _size = Vector3.one, _cf = KIT_PARK, _tr = 1,
		_color = color, _dead = false, _h = false, _beam = false, _a0 = false, _a1 = false }
	if s.axis == false then
		s.axis = nil
	end
	local meshName = KIT_MESH[kind]
	if meshName and Pool then
		local energy = KIT_ENERGY[material] == true
		local ok, h = pcall(Pool.Acquire, meshName, { castId = opts.castId, quality = opts.quality, lifetime = opts.lifetime or 40,
			material = if energy then material else Enum.Material.Neon, color = color, outline = opts.outline or false,
			outlineColor = opts.outlineColor, transparency = 1, size = Vector3.one, cframe = KIT_PARK })
		if ok and h then
			if not energy and material then
				h.Part.Material = material
			end
			s._h = h
		end
	end
	if not s._h then
		local fb = if meshName then opts.fallback else kind
		if fb ~= "flat" and fb ~= "ribbon" then
			return nil
		end
		s.kind = fb
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "KitStandA0", "KitStandA1"
		a0.Parent, a1.Parent = Workspace.Terrain, Workspace.Terrain
		local b = Instance.new("Beam")
		b.Name = opts.name or "KitStand"
		b.Attachment0, b.Attachment1 = a0, a1
		b.FaceCamera = fb == "ribbon"
		b.Segments = 1
		local glow = opts.emission or (if material == Enum.Material.Neon then 0.6 else 0)
		b.LightEmission = glow
		b.LightInfluence = if glow > 0 or opts.unlit then 0 else 1
		b.Brightness = if glow > 0 then (opts.brightness or 4) else 1
		b.ZOffset = opts.zOffset or 0
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new(1)
		b.Width0, b.Width1 = 0, 0
		b.Parent = Workspace.Terrain
		s._beam, s._a0, s._a1 = b, a0, a1
	end
	return setmetatable(s, KitStand)
end

-- BulkMoveTo for a list that may hold stand-ins.
local function kitBulkMove(parts, frames)
	local ps, fs = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(ps, p)
			table.insert(fs, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #ps > 0 then
		Workspace:BulkMoveTo(ps, fs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ── Law 11 probe pass (merged-copy crowd, lead 1 Dec; reference S30 insideWarningPlan) ─────────────────────────
-- WarningFactor only fades points inside the warning's height window, while the gate's burial probe tests a part's
-- centre in plan and its bottom under the warning floor + 4. Tall beam columns and rings escaped the fade. After the
-- layers pose each frame, every S39 part (pooled meshes and their outlines, stroke parts and joints, aura meshes)
-- whose centre is inside a live EchowingCombatWarning in plan and whose bottom is under that warning's floor + 4 keeps
-- at most 35% opacity. The value a layer set is restored as soon as the part leaves the warning.
local CollectionService = game:GetService("CollectionService")
local LAW11_LOW = 4
local LAW11_FADE = 0.35
local liveWarnings = {}

local function insideWarningPlan(w, pos)
	local o = w:GetAttribute("WarningOrigin")
	if typeof(o) ~= "Vector3" then
		return false
	end
	local f = Vector3.new(pos.X - o.X, 0, pos.Z - o.Z)
	if w:GetAttribute("WarningShape") == "Lane" then
		local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
		d = Vector3.new(d.X, 0, d.Z)
		if d.Magnitude < 1e-3 then
			return false
		end
		d = d.Unit
		local along = f:Dot(d)
		local across = math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X)))
		return along >= 0 and along <= (w:GetAttribute("WarningLength") or 0) and across <= (w:GetAttribute("WarningWidth") or 0) / 2
	end
	local r = w:GetAttribute("WarningRadius") or 0
	local inner = w:GetAttribute("WarningInner") or 0
	return f.Magnitude <= r and f.Magnitude >= inner
end

-- The lower of the unrotated bottom (as the probe computes it) and the rotated box bottom.
local function bottomOf(part)
	local cf, sz = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - sz.Y * 0.5)
end

local function probeFactor(part)
	if #liveWarnings == 0 then
		return 1
	end
	local pos, bottom = part.Position, bottomOf(part)
	for _, w in liveWarnings do
		if w.Parent then
			local o = w:GetAttribute("WarningOrigin")
			local floor = if typeof(o) == "Vector3" then o.Y else w.Position.Y
			if bottom < floor + LAW11_LOW and insideWarningPlan(w, pos) then
				return LAW11_FADE
			end
		end
	end
	return 1
end

local probeState = setmetatable({}, { __mode = "k" }) -- part or handle -> { base, applied }

local function probePart(part)
	local rec = probeState[part]
	if rec and math.abs(part.Transparency - rec.applied) < 1e-4 then
		part.Transparency = rec.base -- untouched by its layer this frame: start from the layer's value
	end
	probeState[part] = nil
	if part.Transparency >= 1 then
		return
	end
	if probeFactor(kitDrawn(part)) < 1 then
		local base = part.Transparency
		local faded = fadeTo(base, LAW11_FADE)
		part.Transparency = faded
		probeState[part] = { base = base, applied = faded }
	end
end

local function probeHandle(h)
	if not h or h.released or not h.Part then
		return
	end
	local rec = probeState[h]
	if rec and h.transparency ~= nil and math.abs(h.transparency - rec.applied) < 1e-4 then
		h:SetTransparency(rec.base)
	end
	probeState[h] = nil
	local t = h.transparency or h.Part.Transparency
	if t >= 1 then
		return
	end
	if probeFactor(h.Part) < 1 then
		local faded = fadeTo(t, LAW11_FADE)
		h:SetTransparency(faded) -- also hides the outline shell past 25%
		probeState[h] = { base = t, applied = faded }
	end
end

-- Pooled mesh with the law 11 fade folded in.
local function setMesh(h, cf, size, transparency, floorY, probe)
	if not h then
		return
	end
	h:SetSize(size)
	h:PivotTo(cf)
	-- Law 11: the gate tests each part's centre; test the pivot and the given centre and keep the stronger fade.
	local law = warningOpacity(cf.Position, floorY)
	if probe then
		law = math.min(law, warningOpacity(probe, floorY))
	end
	h:SetTransparency(fadeTo(clamp01(transparency), law))
end

-- ── Brush strokes ────────────────────────────────────────────────────────────────────────────────
-- A Stroke is a polyline of n segments drawn as three layers of round, non-colliding parts: jade Neon (the body), a
-- thinner white-hot core strip nudged toward the camera (only on the segments flagged hot, the leading part), and an
-- ink-grey wash (alpha blended SmoothPlastic, wider) set behind it away from the camera: the brush edge and the
-- palette-dark haze behind a glowing hero (law 5). Points and widths are set every frame; unused segments park.
local Stroke = {}
Stroke.__index = Stroke

local CYL = Enum.PartType.Cylinder
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local strokeLive = setmetatable({}, { __mode = "k" })

local function newPart(model, name, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = CYL
	p.Color = color
	p.Material = material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = PARK
	p.Transparency = 1
	p.Parent = model
	return p
end

-- opts: { color, core = bool, ink = bool, name, material (body layer; SmoothPlastic for pure ink strokes) }
function Stroke.new(st, n, opts)
	opts = opts or {}
	local self = setmetatable({ n = n, jade = {}, core = {}, ink = {}, sizes = {}, color = opts.color or JADE, st = st }, Stroke)
	local model = Instance.new("Model")
	model.Name = "S39" .. (opts.name or "Stroke")
	-- legacy-29 phase 2 (flat-stroke ruling, shared with S38): a stroke's body is one kit mesh per segment chosen by its
	-- section (a round jade tube: BeamCylinder; S38's flat ink slab: GlassPane), its secondary layers are Beam ribbons
	-- (white core toward the camera, unlit ink wash behind). A refused mesh falls back to a ribbon, never a Part.
	-- opts.kit = "ribbon" draws the body as a ribbon (floor ink); opts.plain keeps the old parts (the dragon chunks, a
	-- fallback that is destroyed as soon as the SerpentSegment chain is taken).
	local kitMode = if opts.plain or not Pool then nil else (opts.kit or "bar")
	local function body(name, color, material)
		local p = kitMode and kitStand(kitMode, color, material, { castId = st.castId, quality = st.quality, axis = "X", fallback = "ribbon",
			lifetime = 40, outline = opts.highlight == true, outlineColor = INK_DEEP, unlit = material ~= NEON, name = name })
		return p or newPart(model, name, color, material)
	end
	for i = 1, n do
		self.jade[i] = body("Jade", self.color, opts.material or NEON)
		if opts.core ~= false then
			self.core[i] = (kitMode and kitStand("ribbon", CORE, NEON, { axis = "X", zOffset = 0.25, name = "Core" })) or newPart(model, "Core", CORE, NEON)
		end
		if opts.ink ~= false then
			self.ink[i] = (kitMode and kitStand("ribbon", INK, PLASTIC, { axis = "X", unlit = true, zOffset = -0.25, name = "InkWash" }))
				or newPart(model, "InkWash", INK, PLASTIC)
		end
	end
	if opts.joints then
		-- Round jade joints at every point (no seam or end cap shows between segments or chunks).
		self.balls = {}
		for i = 1, n + 1 do
			local b = (kitMode and kitStand("orb", self.color, opts.material or NEON, { castId = st.castId, quality = st.quality, lifetime = 40 }))
				or newPart(model, "Joint", self.color, opts.material or NEON)
			b.Shape = Enum.PartType.Ball
			self.balls[i] = b
		end
	end
	if opts.highlight then
		-- Dark ink outline shell round the whole stroke (law 5 brick-style outline), so overlapping coils separate.
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = INK_DEEP
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = model
		self.highlight = hl
	end
	model.Parent = propParent()
	self.model = model
	st.strokes = st.strokes or {}
	table.insert(st.strokes, self)
	strokeLive[self] = true
	stats.strokes += 1
	return self
end

function Stroke:Destroy()
	for _, list in { self.jade, self.core, self.ink, self.balls or {} } do
		for _, p in list do
			if typeof(p) ~= "Instance" then
				p:Destroy()
			end
		end
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
	strokeLive[self] = nil
end

function Stroke:SetColor(c)
	if c ~= self.color then
		self.color = c
		for _, p in self.jade do
			p.Color = c
		end
	end
end

local function segFrame(a, b)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-3 then
		return CFrame.new(a), 0
	end
	local up = if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else UP
	return CFrame.lookAt((a + b) * 0.5, b, up) * CFrame.Angles(0, math.pi / 2, 0), len
end

-- points: { Vector3 } (#points - 1 segments used, at most n); widths: number or { per point }; alpha: base
-- transparency of the jade (0 = solid); opts: { hot = { [i] = true } or "lead" (the last 35%), inkAlpha, coreAlpha,
-- hide = { [i] = true } (segments to skip, e.g. inside the camera cone), fade = { [i] = extra transparency } }.
function Stroke:Set(points, widths, alpha, opts)
	opts = opts or {}
	local st = self.st
	local floorY = st and st.floorY
	local cam = cameraPosition()
	local segs = math.min(self.n, math.max(0, #points - 1))
	local jadeParts, jadeFrames = {}, {}
	local coreParts, coreFrames = {}, {}
	local inkParts, inkFrames = {}, {}
	local hot = opts.hot
	local hotFrom = if hot == "lead" then math.floor(segs * 0.65) + 1 else math.huge
	local inkAlpha = opts.inkAlpha or 0.35
	local coreAlpha = opts.coreAlpha or 0
	local visible = 0
	for i = 1, self.n do
		local jp, cp, ip = self.jade[i], self.core[i], self.ink[i]
		if i > segs or (opts.hide and opts.hide[i]) or alpha >= 0.99 then
			if jp.Transparency < 1 then
				jp.Transparency = 1
				jp.CFrame = PARK
				if cp then
					cp.Transparency = 1
					cp.CFrame = PARK
				end
				if ip then
					ip.Transparency = 1
					ip.CFrame = PARK
				end
			end
			continue
		end
		local a, b = points[i], points[i + 1]
		local wa = if type(widths) == "table" then (widths[i] or widths[#widths]) else widths
		local wb = if type(widths) == "table" then (widths[i + 1] or wa) else widths
		local w = math.max(0.12, (wa + wb) * 0.5)
		local frame, len = segFrame(a, b)
		if opts.minBottom and floorY then
			-- Keep this segment (and its wash) clear of the floor band, so raised art is never floor art (law 10).
			local need = floorY + opts.minBottom + w * 0.73 + w * 0.35
			if frame.Position.Y < need then
				frame += UP * (need - frame.Position.Y)
			end
		end
		local mid = frame.Position
		local law = warningOpacity(mid, floorY)
		local extra = opts.fade and opts.fade[i] or 0
		if opts.nearCamera and (mid - cam).Magnitude < opts.nearCamera then
			extra = 1 -- nothing within this distance of the camera (no frame-filling blob)
		end
		if opts.colors then
			local c = opts.colors(i)
			if c and jp.Color ~= c then
				jp.Color = c
			end
		end
		local toCam = cam - mid
		toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else UP
		local over = len + w * 0.55
		local js = Vector3.new(over, w, w)
		if self.sizes[i] ~= js then
			self.sizes[i] = js
			jp.Size = js
		end
		jp.Transparency = fadeTo(clamp01(alpha + extra), law)
		if extra >= 1 then
			jp.Transparency = 1
			jp.CFrame = PARK
			if cp then
				cp.Transparency = 1
			end
			if ip then
				ip.Transparency = 1
			end
			continue
		end
		table.insert(jadeParts, jp)
		table.insert(jadeFrames, frame)
		visible += 1
		if cp then
			local isHot = (type(hot) == "table" and hot[i]) or i >= hotFrom
			if isHot then
				local cw = w * 0.42
				cp.Size = Vector3.new(if opts.spine then len * 0.8 else over * 0.96, cw, cw) -- a spine strip stays inside its segment (no pale end cap)
				cp.Transparency = fadeTo(clamp01(math.max(alpha, coreAlpha) + extra), law)
				table.insert(coreParts, cp)
				table.insert(coreFrames, if opts.spine then frame + UP * w * 0.4 + toCam * w * 0.12 else frame + toCam * w * 0.36)
			elseif cp.Transparency < 1 then
				cp.Transparency = 1
				cp.CFrame = PARK
			end
		end
		if ip then
			local iw = w * 1.45
			ip.Size = Vector3.new(over + w * 0.4, iw, iw)
			ip.Transparency = fadeTo(clamp01(math.max(alpha * 0.8, inkAlpha) + extra * 0.6), law)
			table.insert(inkParts, ip)
			local back = toCam * w * 0.75
			if floorY and math.min(a.Y, b.Y) < floorY + 3.5 then
				back = UP * back.Y -- low segments: the wash sinks behind vertically only (no floor art past the footprint, law 10)
			end
			local inkFrame = frame - back - UP * w * 0.12
			if opts.minBottom and floorY and inkFrame.Position.Y < floorY + opts.minBottom + iw * 0.5 then
				inkFrame += UP * (floorY + opts.minBottom + iw * 0.5 - inkFrame.Position.Y)
			end
			table.insert(inkFrames, inkFrame)
		end
	end
	if self.balls then
		local ballParts, ballFrames = {}, {}
		for i, b in self.balls do
			local q = points[i]
			local segOk = q ~= nil and i <= segs + 1 and alpha < 0.99 and not (opts.hide and (opts.hide[i] or opts.hide[i - 1]))
			if segOk and opts.nearCamera and (q - cam).Magnitude < opts.nearCamera then
				segOk = false
			end
			if segOk then
				local wq = if type(widths) == "table" then (widths[i] or widths[#widths]) else widths
				wq = math.max(0.12, wq)
				local f = CFrame.new(q)
				if opts.minBottom and floorY then
					local need = floorY + opts.minBottom + wq * 0.73 + wq * 0.35
					if q.Y < need then
						f = CFrame.new(q.X, need, q.Z)
					end
				end
				if b.Size.X ~= wq then
					b.Size = Vector3.one * wq
				end
				if opts.colors then
					local c = opts.colors(math.max(1, i - 1))
					if c and b.Color ~= c then
						b.Color = c
					end
				end
				b.Transparency = fadeTo(clamp01(alpha), warningOpacity(q, floorY))
				table.insert(ballParts, b)
				table.insert(ballFrames, f)
			elseif b.Transparency < 1 then
				b.Transparency = 1
				b.CFrame = PARK
			end
		end
		if #ballParts > 0 then
			kitBulkMove(ballParts, ballFrames)
		end
	end
	if #jadeParts > 0 then
		kitBulkMove(jadeParts, jadeFrames)
	end
	if #coreParts > 0 then
		kitBulkMove(coreParts, coreFrames)
	end
	if #inkParts > 0 then
		kitBulkMove(inkParts, inkFrames)
	end
	return visible
end

function Stroke:Hide()
	self:Set({}, 1, 1)
end

-- Tapered widths: w0 at the root to w1 at the tip, with a belly at `belly` (0..1) of `peak`.
local function taper(n, w0, w1, peak, belly)
	local out = table.create(n + 1)
	for i = 0, n do
		local u = i / n
		local w = w0 + (w1 - w0) * u
		if peak then
			w += (peak - math.max(w0, w1)) * math.max(0, 1 - math.abs(u - (belly or 0.5)) * 2.2)
		end
		out[i + 1] = math.max(0.12, w)
	end
	return out
end

local function finishState(st)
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
	for _, s in st.strokes or {} do
		s:Destroy()
	end
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	casts[st.castId] = nil
end

-- A flat expanding ring on the floor (jade torus over an ink torus).
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or JADE, outline = false, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	local ink = mesh(st, "RingTorus", { material = PLASTIC, color = INK, outline = false, transparency = 0.4, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			hide(ink)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		local thickness = (thick or 0.9) * (1 - 0.5 * k)
		setMesh(h, CFrame.new(center + UP * 0.35), Vector3.new(2 * r, thickness, 2 * r), k ^ 1.6, st.floorY, center + st.direction * r * 0.7)
		setMesh(ink, CFrame.new(center + UP * 0.2), Vector3.new(2 * r * 1.04, thickness * 1.3, 2 * r * 1.04), 0.4 + 0.6 * k, st.floorY, center + st.direction * r * 0.7)
		if k >= 1 then
			free(st, h)
			free(st, ink)
			return false
		end
		return true
	end
end

-- The chi glow on the casting hand (avatar) or beak socket (pet) through the wind-up: a jade charge on the hand.
local function handGlow(st, untilT)
	local fired = false
	local orb = mesh(st, "SphereShell", { material = NEON, color = JADE_HOT, outline = false, transparency = 0.2, size = Vector3.one })
	addLayer(st, function(t)
		local p = handPoint(st)
		if not fired then
			fired = true
			burst(st, "Energy", "ChargeOrb", { at = function()
				return CFrame.new(handPoint(st))
			end, size = 4, loopFor = math.max(0.2, untilT - t), color = TINT })
		end
		local k = window(t, st.windupAt, untilT)
		if t > untilT + 0.08 then
			free(st, orb)
			return false
		end
		local s = 0.6 + 1.4 * k
		setMesh(orb, CFrame.new(p), Vector3.one * s, 0.15 + 0.5 * window(t, untilT, untilT + 0.08), st.floorY)
		stamp(st, "handGlow", s)
		return true
	end)
end

-- The full-chi flare: a white-cored jade column and ring burst up the caster as the doubled strike leaves (hook).
local function chiFlare(st)
	if st.reachK <= 1 then
		return
	end
	local col = mesh(st, "PillarColumn", { material = NEON, color = JADE, outline = false, size = Vector3.new(4, 12, 4) })
	local core = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(1.8, 12, 1.8) })
	local fired = false
	addLayer(st, function(t)
		if t < st.releaseAt - 0.12 then
			hide(col)
			hide(core)
			return true
		end
		if not fired then
			fired = true
			cue("ChiRelease", st, st.base)
			burst(st, "Energy", "RingPulse", { at = CFrame.new(st.base + UP * 0.5), size = 16, lifetime = 0.5, color = TINT })
			speciesBurst(st, "ChiBurst", { at = cameraFacing(st.base + UP * 5), size = 16, lifetime = 0.6, color = TINT })
		end
		local k = window(t, st.releaseAt - 0.12, st.releaseAt + 0.45)
		local h = 14 * easeOut(window(t, st.releaseAt - 0.12, st.releaseAt + 0.05), 2)
		local root = casterRoot(st)
		local at = if root then floorBelow(root.Position) else st.base
		setMesh(col, CFrame.new(at), Vector3.new(4.5 * (1 - 0.5 * k), math.max(0.2, h), 4.5 * (1 - 0.5 * k)), 0.1 + 0.9 * k ^ 1.4, st.floorY)
		setMesh(core, CFrame.new(at), Vector3.new(2 * (1 - 0.5 * k), math.max(0.2, h * 1.05), 2 * (1 - 0.5 * k)), 0.05 + 0.95 * k ^ 1.2, st.floorY)
		stamp(st, "chiFlare", h * (1 - k))
		if k >= 1 then
			free(st, col)
			free(st, core)
			return false
		end
		return true
	end)
end

-- After-image fade: 0 while the strike lands, rising over the tail.
local function tailFade(t, from, dur)
	return smooth(window(t, from, from + dur))
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Neck-and-beak after-image curve for the beak jab: root at the caster's floor, an S up to the head at hk, then the
-- beak thrust to `reach` along the aim at k (0..1).
-- The neck is drawn in profile across the view (root left of the aim, the beak driving to the right of it), never
-- straight down the camera axis (lead, 30 Nov: no end-on reads).
local function neckCurve(st, k, reach, hk, side)
	local f0 = 2.2
	local s0 = -4.2 + side
	local head = Vector3.new(5.0, 10 * hk, -2.6 + side)
	local tip = Vector3.new(5.0 + (reach - 5.0) * k, 10 * hk - (10 * hk - 3.0) * k, -2.6 + side + (7.2 + side * 0.3) * k)
	local ctrl = { Vector3.new(f0, 0, s0), Vector3.new(f0 + 0.6, 3.6 * hk, s0 - 0.9), Vector3.new(f0 + 1.8, 7.4 * hk, s0 - 0.4), head, head:Lerp(tip, 0.45) + Vector3.new(0, 1.4 * (1 - k), 0), tip }
	local pts = table.create(#ctrl)
	for i, c in ctrl do
		pts[i] = local3(st, c.X, c.Y, c.Z)
	end
	return pts
end

-- M1 · Heron form. A four-strike form; each strike throws a jade after-image of the limb 10 tall (the knee 14).
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local r0, c0 = st.releaseAt, st.contactAt
	local strikeEnd = c0 + 0.08
	local kH = st.heightK
	handGlow(st, r0)
	chiFlare(st)
	if beat == 1 then
		-- 1 · Beak jab: the neck after-image rises 10 and spears the beak down the lane; two ghost copies trail it.
		local reach = math.min((fp.length or 28) * 0.92, (fp.length or 28) - 1)
		local lead = Stroke.new(st, 5, { name = "BeakJab" })
		local ghosts = { Stroke.new(st, 5, { name = "BeakGhost", core = false, ink = false }), Stroke.new(st, 5, { name = "BeakGhost", core = false, ink = false }) }
		local widths = { 3.2, 3.2, 3.0, 4.0, 2.6, 0.45 }
		local fired = false
		addLayer(st, function(t)
			if t < r0 - 0.06 then
				lead:Hide()
				for _, g in ghosts do
					g:Hide()
				end
				return true
			end
			local rise = easeOut(window(t, r0 - 0.06, r0 + 0.02), 2) * kH
			local k = easeOut(window(t, r0, strikeEnd), 2.2)
			local fade = tailFade(t, strikeEnd + 0.04, st.tailUntil - strikeEnd - 0.04)
			lead:Set(neckCurve(st, k, reach, rise, 0), widths, 0.05 + 0.95 * fade, { hot = "lead", inkAlpha = 0.4 + 0.6 * fade })
			for i, g in ghosts do
				local kg = easeOut(window(t, r0 + 0.03 * i, strikeEnd + 0.03 * i), 2.2)
				g:SetColor(CELADON)
				g:Set(neckCurve(st, kg * 0.9, reach, rise, (if i == 1 then -1.4 else 1.4)), widths, 0.45 + 0.15 * i + 0.55 * fade)
			end
			if t >= c0 and not fired then
				fired = true
				local tip = local3(st, reach, 3.2, 0)
				cue("BeakJab", st, tip)
				speciesBurst(st, "ChiBurst", { at = cameraFacing(tip), size = 11, lifetime = 0.45, color = TINT })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(tip), size = 9, lifetime = 0.4, color = TINT })
			end
			stamp(st, "beakAfterimage", 10 * rise * (1 - fade))
			return t < st.tailUntil
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.22)
			motion.root = CFrame.new(0, 0, -1.0 * strike) * rot(6 * strike, 0, 0)
			pose(motion, "spine", rot(-14, 0, 0), load)
			pose(motion, "spine", rot(18, 0, 0), strike)
			pose(motion, "head", rot(22, 0, 0), load)
			pose(motion, "head", rot(-34, 0, 0), strike)
			pose(motion, "beak", rot(-10, 0, 0), strike)
			pose(motion, "wingL", rot(0, -10, -18), strike)
			pose(motion, "wingR", rot(0, 10, 18), strike)
			pose(motion, "tail", rot(16, 0, 0), strike)
		end
		return
	end
	if beat == 2 then
		-- 2 · Wing chop: a wing after-image of seven feather strokes chops down from raised to lying across the fan.
		local radius = (fp.radius or 24) * 0.9
		local half = rad((fp.angle or 120) * 0.5) * 0.88
		local shoulder = Vector3.new(1.0, 9.6, 2.2) -- f, u, s
		local feathers = {}
		for j = 1, 7 do
			feathers[j] = Stroke.new(st, 3, { name = "ChopFeather", core = j == 4, ink = true })
		end
		local slash = mesh(st, "CrescentThick", { material = NEON, color = JADE, outline = false, size = Vector3.new(radius * 2, 1.2, radius * 0.9) })
		local fired = false
		addLayer(st, function(t)
			if t < r0 - 0.08 then
				for _, f in feathers do
					f:Hide()
				end
				hide(slash)
				return true
			end
			local k = smooth(window(t, r0 - 0.08, strikeEnd))
			local fade = tailFade(t, strikeEnd + 0.04, st.tailUntil - strikeEnd - 0.04)
			local s0 = local3(st, shoulder.X, shoulder.Y * kH, shoulder.Z)
			for j, f in feathers do
				local a = -half + (j - 1) / 6 * half * 2
				local down = local3(st, math.cos(a) * radius * (0.62 + 0.3 * (1 - math.abs(a) / half)), 0.4, math.sin(a) * radius)
				local raised = s0 + (UP * 0.85 + st.right * (0.45 + math.sin(a) * 0.35) + st.direction * 0.15).Unit * (radius * 0.55)
				local tip = raised:Lerp(down, k) + UP * (4 * k * (1 - k))
				local mid = s0:Lerp(tip, 0.5) + UP * (2.0 * (1 - k) + 0.8)
				f:SetColor(if j % 2 == 0 then CELADON else JADE)
				f:Set({ s0, mid, mid:Lerp(tip, 0.6), tip }, { 2.6, 2.2, 1.5, 0.3 }, 0.08 + 0.92 * fade, { hot = (if j == 4 then "lead" else nil), inkAlpha = 0.45 + 0.55 * fade })
			end
			if t >= c0 then
				if not fired then
					fired = true
					cue("WingChop", st, local3(st, radius * 0.6, 1, 0))
					speciesBurst(st, "ChiBurst", { at = cameraFacing(local3(st, radius * 0.55, 2, 0)), size = 14, lifetime = 0.5, color = CELTINT })
				end
				local sk = window(t, c0, c0 + 0.3)
				local cf = CFrame.lookAt(local3(st, 0, 0.5, 0), local3(st, 10, 0.5, 0)) -- crescent bulges to -Z (forward)
				local root = cf * CFrame.new(0, 0, 0) -- pivot at the curvature centre (the caster)
				local Rf = fp.radius or 24 -- front at 0.92 Rf, tips inside the 120 deg edges (law 10)
				setMesh(slash, root, Vector3.new(Rf * 1.1, 0.9, Rf * 0.55 * (0.8 + 0.2 * sk)), 0.15 + 0.85 * sk, st.floorY, local3(st, Rf * 0.6, 0.5, 0))
			else
				hide(slash)
			end
			stamp(st, "wingAfterimage", 10 * (1 - fade))
			return t < st.tailUntil
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.22)
			pose(motion, "wingR", rot(0, 10, 72), load)
			pose(motion, "wingR", rot(0, -20, -42), strike)
			pose(motion, "wingL", rot(0, -8, -20), strike)
			pose(motion, "spine", rot(0, 14, 0), load)
			pose(motion, "spine", rot(6, -18, 0), strike)
			pose(motion, "head", rot(-6, 12, 0), strike)
			pose(motion, "tail", rot(10, -10, 0), strike)
		end
		return
	end
	if beat == 3 then
		-- 3 · Sweeping leg: the leg after-image (hip 10 up) rakes its toes round the 140 deg arc; ghost legs fan behind it
		-- and an ink brush arc is left on the floor where the toes passed.
		local radius = (fp.radius or 25.6) * 0.86
		local half = rad((fp.angle or 140) * 0.5) * 0.9
		local leg = Stroke.new(st, 5, { name = "SweepLeg" })
		local ghosts = {}
		for i = 1, 3 do
			ghosts[i] = Stroke.new(st, 3, { name = "SweepGhost", core = false, ink = false })
		end
		local arc = Stroke.new(st, 12, { name = "SweepArc", core = false })
		local fired = false
		local function legPoints(a, hk)
			local hip = local3(st, 0.8, 10 * hk, 0)
			local foot = local3(st, math.cos(a) * radius, 0.3, math.sin(a) * radius)
			local knee = hip:Lerp(foot, 0.42) + UP * 2.6 * hk
			local toe = foot + (foot - st.base).Unit * 2.4
			return { hip, knee, foot:Lerp(knee, 0.12), foot, toe, toe + UP * 0.2 }
		end
		addLayer(st, function(t)
			if t < r0 - 0.06 then
				leg:Hide()
				arc:Hide()
				for _, g in ghosts do
					g:Hide()
				end
				return true
			end
			local k = smooth(window(t, r0 - 0.06, strikeEnd + 0.06))
			local fade = tailFade(t, strikeEnd + 0.08, st.tailUntil - strikeEnd - 0.08)
			local a = -half + 2 * half * k
			leg:Set(legPoints(a, kH), { 2.6, 2.2, 1.6, 1.4, 0.9, 0.3 }, 0.06 + 0.94 * fade, { hot = "lead", inkAlpha = 0.4 + 0.6 * fade })
			for i, g in ghosts do
				local ag = a - i * 0.22
				g:SetColor(CELADON)
				if ag > -half then
					local p = legPoints(ag, kH)
					g:Set({ p[1], p[2], p[4], p[5] }, { 2.2, 1.6, 1.0, 0.3 }, 0.4 + 0.15 * i + 0.6 * fade)
				else
					g:Hide()
				end
			end
			-- The floor arc: revealed up to the foot.
			local pts = {}
			local n = 12
			for i = 0, n do
				local ai = -half + 2 * half * (i / n) * k
				pts[i + 1] = local3(st, math.cos(ai) * radius * 0.97, 0.18, math.sin(ai) * radius * 0.97)
			end
			arc:Set(pts, 0.9, 0.25 + 0.75 * fade, { inkAlpha = 0.3 + 0.7 * fade })
			if t >= c0 and not fired then
				fired = true
				local p = local3(st, radius * 0.8, 1, 0)
				cue("LegSweep", st, p)
				burst(st, "Impact", "SkidDust", { at = CFrame.new(p), size = 14, lifetime = 0.6, color = TINT, direction = st.right })
				speciesBurst(st, "ChiBurst", { at = cameraFacing(p + UP), size = 12, lifetime = 0.45, color = TINT })
			end
			stamp(st, "legAfterimage", 10 * (1 - fade))
			return t < st.tailUntil
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, r0, 0.14, 0.25)
			local sweep = window(t, r0 - 0.06, c0 + 0.14)
			motion.root = CFrame.new(0, -0.4 * (load + strike), 0) * rot(0, 30 * load - 60 * sweep * strike, 0)
			pose(motion, "legR", rot(58, 0, 18), load + strike)
			pose(motion, "legR", rot(0, -40 + 80 * sweep, 0), strike)
			pose(motion, "legL", rot(-12, 0, 0), load + strike)
			pose(motion, "wingL", rot(0, 0, -50), load + strike)
			pose(motion, "wingR", rot(0, 0, 50), load + strike)
			pose(motion, "head", rot(-8, 20 * sweep, 0), strike)
		end
		return
	end
	-- 4 · Rising knee (finisher): a knee after-image drives up out of the floor to 14 on the target, a white-hot kneecap
	-- at its top, a jade launch column and an ink splash ring under it.
	local target = (typeof(fp.origin) == "Vector3" and floorBelow(fp.origin)) or local3(st, 12, 0, 0)
	local radius = fp.radius or 13.6
	local toCaster = unitFlat(st.base - target, -st.direction)
	local knee = Stroke.new(st, 4, { name = "RisingKnee" })
	local column = mesh(st, "PillarColumn", { material = NEON, color = JADE, outline = false, size = Vector3.new(8, 15, 8) })
	local columnCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(2.6, 15, 2.6) })
	local cap = mesh(st, "SphereHex", { material = NEON, color = CORE, outline = false, size = Vector3.one * 3.6 })
	local H = 16 * kH
	local wall = mesh(st, "RingWall", { material = NEON, color = JADE_HOT, outline = false, size = Vector3.new(8, 4, 8) })
	addLayer(st, groundRing(st, target, 2, radius * 0.9, c0, c0 + 0.38, JADE, 1.1))
	local fired = false
	addLayer(st, function(t)
		if t < r0 - 0.05 then
			knee:Hide()
			hide(column)
			hide(columnCore)
			hide(cap)
			return true
		end
		local rise = easeOut(window(t, r0 - 0.05, c0 + 0.04), 2.4)
		local fade = tailFade(t, c0 + 0.12, st.tailUntil - c0 - 0.12)
		local kh = H * rise
		local foot = target - toCaster * 1.2
		local kneeTop = target + UP * kh
		local hip = kneeTop + st.right * 6.0 + toCaster * 1.5 - UP * 4.2 * rise -- thigh across the view (no end-on read)
		knee:Set({ foot, foot:Lerp(kneeTop, 0.5) + toCaster * 0.6, kneeTop, kneeTop:Lerp(hip, 0.55) + UP * 0.6, hip }, { 7.2, 6.6, 7.8, 5.8, 4.0 }, 0.04 + 0.96 * fade, { hot = { [2] = true, [3] = true }, inkAlpha = 0.35 + 0.65 * fade })
		if t >= c0 then
			if not fired then
				fired = true
				cue("RisingKnee", st, kneeTop)
				speciesBurst(st, "ChiBurst", { at = cameraFacing(kneeTop), size = 18, lifetime = 0.6, color = TINT })
				burst(st, "Energy", "Starburst", { at = cameraFacing(kneeTop), size = 12, lifetime = 0.4, color = TINT })
				speciesBurst(st, "InkWash", { at = cameraFacing(target + UP * 3), size = 18, lifetime = 0.9, color = TINT, passes = { "dark" } })
			end
			local ck = window(t, c0, c0 + 0.5)
			local ch = 15 * kH * easeOut(window(t, c0, c0 + 0.08), 2)
			setMesh(column, CFrame.new(target) * CFrame.Angles(0, t * 4, 0), Vector3.new(8 * (1 - 0.4 * ck), math.max(0.2, ch), 8 * (1 - 0.4 * ck)), 0.12 + 0.88 * ck ^ 1.3, st.floorY, target + UP * ch * 0.5)
			setMesh(columnCore, CFrame.new(target), Vector3.new(2.6 * (1 - 0.5 * ck), math.max(0.2, ch * 1.02), 2.6 * (1 - 0.5 * ck)), 0.05 + 0.95 * ck ^ 1.1, st.floorY)
			-- A standing ring wall of chi flares round the launch (upright band, across the motion; inside the disc).
			local wk = window(t, c0, c0 + 0.45)
			local wr = math.min(radius * 0.9, 5 + 7 * easeOut(wk, 2))
			setMesh(wall, CFrame.new(target) * CFrame.Angles(0, -t * 3, 0), Vector3.new(2 * wr, 6 * (1 - 0.4 * wk), 2 * wr), 0.1 + 0.9 * wk ^ 1.3, st.floorY, target + st.direction * wr * 0.7)
		else
			hide(column)
			hide(columnCore)
			hide(wall)
		end
		setMesh(cap, CFrame.new(kneeTop) * CFrame.Angles(0, t * 3, 0), Vector3.one * (2.4 + 1.6 * rise), 0.02 + 0.98 * fade, st.floorY)
		stamp(st, "kneeAfterimage", kh * (1 - fade))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.28)
		motion.root = CFrame.new(0, -0.6 * load + 1.3 * strike, -0.8 * strike) * rot(-6 * load + 10 * strike, 0, 0)
		pose(motion, "legR", rot(-20, 0, 0), load)
		pose(motion, "legR", rot(96, 0, 0), strike)
		pose(motion, "legL", rot(-10, 0, 0), strike)
		pose(motion, "wingL", rot(0, 0, -70), strike)
		pose(motion, "wingR", rot(0, 0, 70), strike)
		pose(motion, "spine", rot(-10, 0, 0), strike)
		pose(motion, "head", rot(18, 0, 0), strike)
		pose(motion, "tail", rot(-14, 0, 0), strike)
	end
end

-- E · Thousand beaks. The neck blurs (four jade neck strokes flicker in turn above the caster), then a hundred beak
-- strikes fill the lane in a second: each a white-hot beak spike stabbing down from 22 (27 at the moving front) on a
-- jade after-image streak. The planted strikes stack into a wall of after-images behind the front; ink wash rolls under
-- them and a burst closes the far end.
function Moves.E(st)
	local fp1 = partFootprint(st, 1) or st.footprint or {}
	local L = fp1.length or 95
	local W = fp1.width or 26
	local lastPart = st.parts[#st.parts] or st.parts[1] or { at = st.contactAt, sweep = { duration = 0.8 } }
	local first = st.parts[1] or lastPart
	local r0 = st.releaseAt
	local runStart = math.min(first.at or st.contactAt, r0 + 0.01) -- the first beaks leave at release
	local runDur = (first.sweep and first.sweep.duration) or 0.8
	local runEnd = (lastPart.at or runStart) + ((lastPart.sweep and lastPart.sweep.duration) or 0.8)
	local kH = st.heightK
	handGlow(st, r0)
	chiFlare(st)
	local reduced = st.quality == "Reduced"
	local N = if reduced then 40 else 100
	local SLOTS = if reduced then 14 else 34
	local LIFE = 0.38
	local strikes = {}
	for j = 1, N do
		local tj = runStart + (j - 1) / (N - 1) * (runEnd - runStart) + (hash(j * 1.7) - 0.5) * 0.012
		local front = L * clamp01((tj - runStart) / runDur)
		local f = math.clamp(front - hash(j * 3.1) * 16, 3, L - 2)
		local crest = front - f < 4
		local reachH = math.min(1, 0.5 + f / 30) -- strikes near the caster stay low (camera), the wall stands from ~20 on
		strikes[j] = { t = tj, f = f, s = (hash(j * 5.3) - 0.5) * W * 0.84, h = (if crest then 27 else 22 - 6 * hash(j * 7.9)) * kH * reachH, back = (if hash(j * 2.3) > 0.5 then 1 else -1) * (4 + 3 * hash(j * 4.1)), crest = crest }
	end
	local slots = {}
	for i = 1, SLOTS do
		slots[i] = {
			beak = mesh(st, "SpikeSingle", { material = NEON, color = CORE, outline = false, size = Vector3.new(1.1, 7, 1.3) }),
			trail = mesh(st, "BeamCylinder", { material = NEON, color = JADE, outline = false, size = Vector3.new(1, 10, 1) }),
		}
	end
	-- The neck blur at the caster.
	local blur = {}
	for i = 1, 4 do
		blur[i] = Stroke.new(st, 4, { name = "NeckBlur", core = i == 1 })
	end
	local fired, sparks, ended = false, 0, false
	addLayer(st, function(t)
		-- Wind-up and run: the neck blur.
		local blurOn = t >= r0 - 0.25 and t <= runEnd + 0.1
		local fade = tailFade(t, runEnd, 0.4)
		for i, b in blur do
			if blurOn or fade < 1 then
				local phase = (math.floor(t * 30) + i) % 4
				local a = rad(-28 + (i - 1) * 19)
				local tipF = 7 + 2.5 * hash(i)
				local tip = local3(st, math.cos(a) * tipF, (10 + 4 * (i % 2)) * kH, math.sin(a) * tipF)
				local root = local3(st, 2.6, 0, 0)
				local mid = root:Lerp(tip, 0.5) + UP * 2.5 - st.direction * 0.6
				b:SetColor(if i % 2 == 0 then CELADON else JADE)
				b:Set({ root, root:Lerp(mid, 0.6), mid, mid:Lerp(tip, 0.6), tip }, { 2.2, 2.0, 1.8, 1.6, 0.4 }, (if phase == 0 then 0.05 else 0.55) + 0.45 * fade, { hot = (if i == 1 then "lead" else nil), inkAlpha = 0.45 + 0.55 * fade })
			else
				b:Hide()
			end
		end
		-- Strikes.
		for i, slot in slots do
			local shown = false
			for j = i, N, SLOTS do
				local s = strikes[j]
				if t >= s.t and t < s.t + LIFE then
					local k = easeOut(window(t, s.t, s.t + 0.06), 2)
					local hold = window(t, s.t + 0.14, s.t + LIFE)
					local landing = local3(st, s.f, 0.2, s.s)
					local start = landing + st.right * s.back - st.direction * 1.5 + UP * s.h -- stabs lean across the view, not down it
					local stab = (landing - start).Unit
					local tipPos = start:Lerp(landing, k)
					local beakLen = 7
					local baseB = tipPos - stab * beakLen
					local cfB = CFrame.lookAt(baseB, tipPos) * CFrame.Angles(-math.pi / 2, 0, 0) -- spike +Y from its base down the stab
					setMesh(slot.beak, cfB, Vector3.new(1.4, beakLen, 1.6) * (if s.crest then 1.3 else 1), 0.0 + 0.9 * hold, st.floorY, (baseB + tipPos) * 0.5)
					local trailLen = math.max(0.5, (baseB - start).Magnitude)
					local cfT = CFrame.lookAt(start, baseB) * CFrame.Angles(-math.pi / 2, 0, 0) -- beam +Y from start toward the beak
					setMesh(slot.trail, CFrame.new(start) * (cfT - cfT.Position), Vector3.new(2.1, trailLen, 2.1) * (if s.crest then 1.35 else 1), 0.15 + 0.8 * hold, st.floorY, (start + baseB) * 0.5)
					shown = true
					if k >= 1 and not s.sparked and j % 9 == 0 and sparks < (if reduced then 3 else 9) then
						s.sparked = true
						sparks += 1
						burst(st, "Energy", "SparkShower", { at = CFrame.new(landing + UP), size = 8, lifetime = 0.35, color = TINT })
					end
					break
				end
			end
			if not shown then
				hide(slot.beak)
				hide(slot.trail)
			end
		end
		if t >= runStart and not fired then
			fired = true
			cue("ThousandBeaks", st, local3(st, L * 0.5, 2, 0))
			for k2 = 1, (if reduced then 2 else 4) do
				local f = L * (k2 - 0.5) / (if reduced then 2 else 4)
				speciesBurst(st, "InkWash", { at = cameraFacing(local3(st, f, 8, 0)), size = 30, lifetime = 1.4, color = TINT, passes = { "dark" } })
			end
		end
		if t >= runEnd - 0.05 and not ended then
			ended = true
			local far = local3(st, L * 0.96, 6, 0)
			speciesBurst(st, "ChiBurst", { at = cameraFacing(far), size = 26, lifetime = 0.7, color = TINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(far), size = 18, lifetime = 0.5, color = TINT })
		end
		stamp(st, "beakWall", if t >= runStart and t < runEnd + LIFE then 22 else 0)
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.08))
		local run = if t >= r0 - 0.08 and t <= runEnd then 1 else smooth(1 - window(t, runEnd, runEnd + 0.3)) * (if t > runEnd then 1 else 0)
		local jab = math.sin(t * 62) * run
		motion.root = CFrame.new(0, -0.5 * load, 0)
		pose(motion, "spine", rot(-16, 0, 0), load * (1 - run))
		pose(motion, "spine", rot(12 + 6 * jab, 0, 0), run)
		pose(motion, "head", rot(30, 0, 0), load * (1 - run))
		pose(motion, "head", rot(-26 + 22 * jab, 8 * math.sin(t * 37), 0), run)
		pose(motion, "beak", rot(-8, 0, 0), run)
		pose(motion, "wingL", rot(0, 30, -14), load + run)
		pose(motion, "wingR", rot(0, -30, 14), load + run)
		pose(motion, "legL", rot(-10, 0, -8), load + run)
		pose(motion, "legR", rot(10, 0, 8), load + run)
		pose(motion, "tail", rot(18, 0, 0), run)
	end
end

-- F · One-inch wing. The wingtip rests on the air: a chi point charges in three tiers (a jade ring per tier) while an ink
-- ensō is brushed round it. Release: a shock sphere 16 tall bursts point-blank, six standing jade torus meridians and
-- two latitude bars round a white-hot core, a translucent jade haze only as the inner layer; a floor shock disc and
-- push streaks follow.
function Moves.F(st)
	local fp = st.footprint or {}
	local centre = (typeof(fp.origin) == "Vector3" and floorBelow(fp.origin)) or local3(st, 7, 0, 0)
	local R = (fp.radius or 16) * 0.5 * st.heightK -- the sphere is 16 tall (radius 8); doubled reach doubles the floor disc
	local floorR = (fp.radius or 16) * 0.93
	local r0 = st.releaseAt
	handGlow(st, r0)
	chiFlare(st)
	local reduced = st.quality == "Reduced"
	local tiers = {}
	for i = 1, 3 do
		tiers[i] = mesh(st, "RingTorus", { material = NEON, color = if i == 3 then CORE else JADE, outline = false, size = Vector3.new(2, 0.2, 2) })
	end
	local enso = Stroke.new(st, 14, { name = "Enso", core = false, material = PLASTIC, color = INK_DEEP })
	local meridians = {}
	for i = 1, (if reduced then 4 else 6) do
		meridians[i] = mesh(st, "RingTorus", { material = NEON, color = if i % 2 == 0 then CELADON else JADE, outline = false, size = Vector3.new(16, 1.7, 16) })
	end
	local lats = { mesh(st, "RingTorus", { material = NEON, color = JADE_HOT, outline = false, size = Vector3.new(14, 1.4, 14) }), mesh(st, "RingTorus", { material = NEON, color = JADE_HOT, outline = false, size = Vector3.new(14, 1.4, 14) }) }
	local coreBall = mesh(st, "SphereHex", { material = NEON, color = CORE, outline = false, size = Vector3.one * 3 })
	local haze = mesh(st, "SphereShell", { material = NEON, color = JADE, outline = false, transparency = 0.8, size = Vector3.one * 14 })
	local disc = mesh(st, "ShockDisc", { material = NEON, color = JADE, outline = false, size = Vector3.new(4, 0.26, 4) })
	local point
	local fired = false
	addLayer(st, function(t)
		local charge = window(t, st.windupAt, r0)
		if t < r0 then
			point = wingtipPoint(st)
		end
		point = point or wingtipPoint(st)
		-- Charge tiers (anticipation): a ring per tier faces the aim round the chi point.
		local face = CFrame.lookAt(point, point + st.direction) * CFrame.Angles(math.pi / 2, 0, 0)
		for i, h in tiers do
			local on = charge >= (i - 1) / 3 and t < r0 + 0.04
			if on then
				local k = window(charge, (i - 1) / 3, i / 3)
				local r = 0.8 + i * 0.8 * easeOut(k, 2)
				setMesh(h, CFrame.new(point) * (face - face.Position) * CFrame.Angles(0, t * (3 + i), 0), Vector3.new(2 * r, 0.25 + 0.1 * i, 2 * r), 0.1, st.floorY)
			else
				hide(h)
			end
		end
		stamp(st, "chargeTiers", charge * 3)
		-- The ensō: brushed round the point through the wind-up (85% closed), it lingers as ink after release.
		local brush = smooth(window(t, st.windupAt + 0.05, r0 - 0.02))
		local efade = tailFade(t, r0 + 0.05, 0.4)
		if brush > 0.02 and efade < 1 then
			local pts = {}
			local n = 14
			local cf = CFrame.lookAt(point, point + st.direction)
			for i = 0, n do
				local a = rad(110) + rad(306) * (i / n) * brush
				pts[i + 1] = (cf * CFrame.new(math.cos(a) * 3.6, math.sin(a) * 3.6, 0)).Position
			end
			enso:Set(pts, taper(n, 0.4, 1.0, 1.3, 0.35), 0.15 + 0.85 * efade, { inkAlpha = 0.3 + 0.7 * efade })
		else
			enso:Hide()
		end
		-- Release: the shock sphere.
		if t < r0 then
			for _, h in meridians do
				hide(h)
			end
			hide(lats[1])
			hide(lats[2])
			hide(coreBall)
			hide(haze)
			hide(disc)
			return true
		end
		if not fired then
			fired = true
			cue("OneInchWing", st, centre + UP * R)
			speciesBurst(st, "ChiBurst", { at = cameraFacing(centre + UP * R), size = 26, lifetime = 0.7, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * R), size = 22, lifetime = 0.45, color = TINT })
			burst(st, "Impact", "SpeedCone", { at = CFrame.new(centre + UP * 4), size = 20, lifetime = 0.5, color = TINT, direction = st.direction })
			if not reduced then
				speciesBurst(st, "InkWash", { at = cameraFacing(centre + UP * 3), size = 26, lifetime = 1.0, color = TINT, passes = { "dark" } })
			end
		end
		local grow = easeOut(window(t, r0, r0 + 0.09), 2.2)
		local k = window(t, r0 + 0.06, st.tailUntil - 0.05)
		local r = R * (0.25 + 0.75 * grow) * (1 + 0.22 * k)
		local c = centre + UP * r
		local spin = (t - r0) * 3.2
		for i, h in meridians do
			local yaw = spin + (i - 1) * math.pi / #meridians
			setMesh(h, CFrame.new(c) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(2 * r, 1.7 * (1 - 0.5 * k), 2 * r), 0.05 + 0.95 * k ^ 1.3, st.floorY, c + (h == meridians[1] and st.direction * r or Vector3.zero))
		end
		for i, h in lats do
			local y = (if i == 1 then 0.5 else -0.5) * r
			local lr = math.sqrt(math.max(0, r * r - y * y))
			setMesh(h, CFrame.new(c + UP * y) * CFrame.Angles(0, -spin, 0), Vector3.new(2 * lr, 1.4 * (1 - 0.5 * k), 2 * lr), 0.05 + 0.95 * k ^ 1.2, st.floorY)
		end
		local flash = window(t, r0, r0 + 0.18)
		setMesh(coreBall, CFrame.new(c), Vector3.one * (4.5 * (1 - flash) + 0.2), if flash >= 1 then 1 else 0.02 + 0.6 * flash, st.floorY)
		setMesh(haze, CFrame.new(c), Vector3.one * (2 * r * 0.9), 0.78 + 0.22 * k, st.floorY)
		local dk = window(t, r0, r0 + 0.45)
		local dr = 2 + (floorR - 2) * easeOut(dk, 2)
		setMesh(disc, CFrame.new(centre + UP * 0.25), Vector3.new(2 * dr, 0.3 * (1 - 0.5 * dk), 2 * dr), 0.45 + 0.55 * dk ^ 1.4, st.floorY, centre + st.direction * dr * 0.7)
		stamp(st, "shockSphere", 2 * r * (1 - k))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.windupAt + 0.22))
		local hold = if t < r0 then 1 else 0
		local snap = smooth(window(t, r0 - 0.03, r0 + 0.06)) * (1 - smooth(window(t, r0 + 0.12, r0 + 0.45)))
		motion.root = CFrame.new(0, -0.5 * load * hold, -1.2 * snap) * rot(4 * load * hold, 0, 0)
		pose(motion, "wingR", rot(-10, 64, 30), load)
		pose(motion, "wingR", rot(0, 12, -14), snap)
		pose(motion, "wingL", rot(0, -20, -40), load)
		pose(motion, "spine", rot(6, 14, 0), load * hold)
		pose(motion, "spine", rot(-8, -10, 0), snap)
		pose(motion, "head", rot(-6, -12, 0), load)
		pose(motion, "legL", rot(-16, 0, 0), load)
		pose(motion, "legR", rot(16, 0, 0), load)
	end
end

-- R · Crane's balance. It rises on one leg, wings out, and turns once: a ring of chi 44 across sweeps at head height (a
-- jade stroke ring with a white-hot sweep head running round it once), and as the head passes, jade feather strokes 18
-- tall stand up round the ring into a crown, then fall away into ink. Feathers and ring segments inside the camera cone
-- are left out (law 8).
function Moves.R(st)
	local fp = st.footprint or {}
	local centre = (typeof(fp.origin) == "Vector3" and floorBelow(fp.origin)) or st.base
	local RR = (fp.radius or 22) * 0.95
	local head = 7 * st.heightK
	local r0 = st.releaseAt
	local c0 = st.contactAt
	local sweepDur = 0.5
	handGlow(st, r0)
	chiFlare(st)
	local reduced = st.quality == "Reduced"
	local n = if reduced then 16 else 24
	local ring = Stroke.new(st, n, { name = "ChiRing" })
	local NF = if reduced then 8 else 14
	local feathers = {}
	for i = 1, NF do
		feathers[i] = mesh(st, "FeatherBlade", { material = NEON, color = if i % 2 == 0 then JADE_HOT else JADE, outline = false, size = Vector3.new(4.5, 18, 1.4) })
	end
	local disc = mesh(st, "ShockDisc", { material = NEON, color = JADE, outline = false, size = Vector3.new(4, 0.26, 4) })
	addLayer(st, groundRing(st, centre, 3, RR * 0.96, r0 - 0.4, r0 + 0.1, INK_DEEP, 0.7))
	local fired = false
	local camDir = unitFlat(cameraPosition() - centre, -st.direction)
	local function inCone(a)
		local d = Vector3.new(math.cos(a), 0, math.sin(a))
		return d:Dot(camDir) > math.cos(rad(62))
	end
	addLayer(st, function(t)
		if t < r0 then
			ring:Hide()
			for _, f in feathers do
				hide(f)
			end
			hide(disc)
			return true
		end
		if not fired then
			fired = true
			cue("CraneBalance", st, centre + UP * head)
			speciesBurst(st, "ChiBurst", { at = cameraFacing(centre + UP * head), size = 22, lifetime = 0.6, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * head), size = RR * 2, lifetime = 0.55, color = TINT })
			for k2 = 1, (if reduced then 2 else 4) do
				local a = (k2 - 0.5) / (if reduced then 2 else 4) * math.pi * 2
				local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * RR * 0.8
				speciesBurst(st, "InkWash", { at = cameraFacing(p + UP * 4), size = 18, lifetime = 1.1, color = TINT, passes = { "dark" } })
			end
		end
		local sweep = window(t, r0, r0 + sweepDur)
		local fade = tailFade(t, r0 + sweepDur + 0.1, st.tailUntil - r0 - sweepDur - 0.15)
		local base = math.atan2(st.direction.Z, st.direction.X)
		-- The ring: drawn up to the sweep head, the head segments white-hot.
		local pts, hot, hideSegs = {}, {}, {}
		for i = 0, n do
			local a = base + (i / n) * math.pi * 2 * math.max(0.02, sweep)
			pts[i + 1] = centre + Vector3.new(math.cos(a) * RR, head + 0.6 * math.sin(a * 3 + t * 6), math.sin(a) * RR)
			if i >= n - 3 then
				hot[i] = true
			end
			if inCone(a) then
				hideSegs[i] = true
			end
		end
		ring:Set(pts, 1.8 * (1 - 0.3 * fade), 0.05 + 0.95 * fade, { hot = hot, hide = hideSegs, inkAlpha = 0.4 + 0.6 * fade })
		-- The feather crown.
		local top = 0
		for i, f in feathers do
			local a = base + (i - 0.5) / NF * math.pi * 2
			local passed = (a - base) / (math.pi * 2) <= sweep
			if passed and not inCone(a) then
				local tp = r0 + (a - base) / (math.pi * 2) * sweepDur
				local up = easeOut(window(t, tp, tp + 0.12), 2)
				local fall = window(t, tp + 0.5, tp + 1.0)
				local hgt = 18 * st.heightK * up
				local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * (RR - 1.5)
				local outward = Vector3.new(math.cos(a), 0, math.sin(a))
				local cf = CFrame.lookAt(p, p - outward) * CFrame.Angles(rad(10 + 50 * fall), 0, 0) -- vane faces in, leans and falls out
				setMesh(f, cf, Vector3.new(4.5, math.max(0.3, hgt), 1.4), 0.08 + 0.92 * fall ^ 1.3, st.floorY, p)
				top = math.max(top, hgt * (1 - fall))
			else
				hide(f)
			end
		end
		local dk = window(t, c0, c0 + 0.45)
		local dr = 3 + (RR * 0.95 - 3) * easeOut(dk, 2)
		setMesh(disc, CFrame.new(centre + UP * 0.25), Vector3.new(2 * dr, 0.3 * (1 - 0.5 * dk), 2 * dr), 0.55 + 0.45 * dk ^ 1.4, st.floorY, centre + st.direction * dr * 0.7)
		stamp(st, "featherCrown", top)
		stamp(st, "chiRing", RR * (1 - fade))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local spin = smooth(window(t, r0, r0 + sweepDur))
		local settle = smooth(window(t, r0 + sweepDur, r0 + sweepDur + 0.45))
		local up = load * (1 - settle)
		motion.root = CFrame.new(0, 1.6 * up, 0) * rot(0, 360 * spin, 0)
		pose(motion, "legL", rot(84, 0, -10), up)
		pose(motion, "legR", rot(-4, 0, 4), up)
		pose(motion, "wingL", rot(0, 0, -86), up)
		pose(motion, "wingR", rot(0, 0, 86), up)
		pose(motion, "spine", rot(-8, 0, 0), up)
		pose(motion, "head", rot(14, 0, 0), up)
		pose(motion, "tail", rot(10, 0, 0), up)
	end
end

-- Q · Jade dragon. Phase 1 (wind-up): it sinks into a deep stance; its aura climbs as a translucent jade column and the
-- dragon's body coils up round it from the floor (2.75 turns to 42, head crest 48), scales banded celadon over jade, a
-- dorsal ridge of spikes, cinnabar eyes, whiskers and horns, over rising ink-wash clouds. Phase 2: it punches; the head
-- races down the lane and the body (opaque jade in ink-outlined chunks, scale bands, a white-hot chi line on the spine,
-- dorsal spikes) uncoils behind it from 10 ahead of the caster, 100 long (200 at full chi), in wide S-curves that
-- rise and dip along its length, a sumi wash running under and behind it, roaring with its jaws open; at the far end it
-- rears high, turns its head back across the view (profile) and bites down, then lifts and holds in profile, roaring,
-- while the body writhes and dissolves into ink from the tail (lead Q review, 30 Nov).
local function headKit(st)
	if not MeshKit then
		return nil
	end
	local h = mesh(st, "DragonHead", { lifetime = 40, color = JADE })
	if not h then
		return nil
	end
	local kit = { head = h }
	kit.trim = mesh(st, "DragonHeadTrim", { lifetime = 40, material = NEON, color = CORE })
	kit.glow = mesh(st, "DragonHeadGlow", { lifetime = 40, material = NEON, color = CORE })
	return kit
end

local function headParts(st, n)
	local kit = headKit(st)
	if kit then
		-- Kit head (DragonHead + teeth + eyes): skull, jaws and horns are the mesh; the whiskers stay strokes.
		st.dragonKit = kit
		return {
			whiskL = Stroke.new(st, n, { name = "DragonWhisker", core = false, ink = false }),
			whiskR = Stroke.new(st, n, { name = "DragonWhisker", core = false, ink = false }),
		}
	end
	return {
		skull = Stroke.new(st, 2, { name = "DragonSkull", ink = false, material = PLASTIC, highlight = true }),
		upper = Stroke.new(st, 3, { name = "DragonJawUpper", ink = false, material = PLASTIC, highlight = true }),
		lower = Stroke.new(st, 3, { name = "DragonJawLower", ink = false, material = PLASTIC, highlight = true }),
		hornL = Stroke.new(st, 3, { name = "DragonHorn", core = false }),
		hornR = Stroke.new(st, 3, { name = "DragonHorn", core = false }),
		whiskL = Stroke.new(st, n, { name = "DragonWhisker", core = false, ink = false }),
		whiskR = Stroke.new(st, n, { name = "DragonWhisker", core = false, ink = false }),
	}
end

-- Draw the head at `at` facing `fwd` (unit), jaws open by `open` (0..1), scale `S`, alpha `alpha`.
local function drawHead(st, hp, eyes, at, fwd, open, S, alpha, t)
	local side = unitFlat(fwd:Cross(UP), st.right)
	local up = side:Cross(fwd).Unit
	local back = at - fwd * 4.5 * S
	local snout = at + fwd * 3.2 * S
	local kit = st.dragonKit
	if kit then
		-- The mesh's jaw is hinged 24 deg open; the head pitches about its neck by half the difference so the gape still
		-- widens for the roar and the snout comes down for the bite.
		local ja = 8 + 46 * open
		local cf = CFrame.lookAt(back, back + fwd, up) * CFrame.Angles(rad((ja - 24) * 0.5), 0, 0)
		local L = 13 * S
		local size = MeshKit.SizeFor("DragonHead", L, "Z")
		local probe = back + fwd * L * 0.4
		setMesh(kit.head, cf, size, alpha, st.floorY, probe)
		local largest = math.max(size.X, size.Y, size.Z)
		for name, h in { DragonHeadTrim = kit.trim, DragonHeadGlow = kit.glow } do
			local e = MeshKit.Get(name)
			setMesh(h, cf, MeshKit.SizeFor(name, largest * e.anchors.bodyScale.X), alpha, st.floorY, probe)
		end
	end
	for i, ws in { hp.whiskL, hp.whiskR } do
		if not kit then
			break
		end
		local s = if i == 1 then -1 else 1
		local pts = {}
		local n = ws.n
		local root = snout + side * s * 1.4 * S
		for k = 0, n do
			local u = k / n
			pts[k + 1] = root - fwd * 12 * S * u + side * s * (2 + 3 * u) * S + up * math.sin(u * 5 + t * 7 + s) * 1.6 * S
		end
		ws:SetColor(CINNABAR)
		ws:Set(pts, taper(n, 0.7 * S, 0.12, nil), math.min(0.98, alpha + 0.1))
	end
	if kit then
		return math.max(back.Y, (back + up * 6.8 * S).Y)
	end
	hp.skull:Set({ back, at, snout }, { 4.6 * S, 5.2 * S, 3.6 * S }, alpha, { hot = { [2] = true }, inkAlpha = math.max(0.35, alpha) })
	local ja = rad(8 + 46 * open)
	local upperTip = snout + (fwd * math.cos(ja) + up * math.sin(ja)) * 5.4 * S
	local lowerTip = snout - up * 0.8 * S + (fwd * math.cos(ja) - up * math.sin(ja)) * 5.0 * S
	hp.upper:Set({ snout + up * 0.6 * S, snout:Lerp(upperTip, 0.5) + up * 0.8 * S, upperTip, upperTip + fwd * 0.6 * S }, { 3.2 * S, 2.8 * S, 1.6 * S, 0.4 * S }, alpha, { hot = "lead", inkAlpha = math.max(0.35, alpha) })
	hp.lower:Set({ snout - up * 0.8 * S, snout:Lerp(lowerTip, 0.5) - up * 0.4 * S, lowerTip, lowerTip + fwd * 0.5 * S }, { 2.8 * S, 2.4 * S, 1.4 * S, 0.4 * S }, alpha, { hot = "lead", inkAlpha = math.max(0.35, alpha) })
	for i, hs in { hp.hornL, hp.hornR } do
		local s = if i == 1 then -1 else 1
		local root = back + up * 2.2 * S + side * s * 1.4 * S
		local tip = root - fwd * 5.5 * S + up * 4.2 * S + side * s * 1.6 * S
		hs:SetColor(CELADON)
		hs:Set({ root, root:Lerp(tip, 0.5) + up * 0.6 * S, tip, tip - fwd * 1.2 * S + up * 0.6 * S }, { 1.4 * S, 1.1 * S, 0.6 * S, 0.2 * S }, alpha, { inkAlpha = math.max(0.4, alpha) })
	end
	for i, ws in { hp.whiskL, hp.whiskR } do
		local s = if i == 1 then -1 else 1
		local pts = {}
		local n = ws.n
		local root = snout + side * s * 1.4 * S
		for k = 0, n do
			local u = k / n
			pts[k + 1] = root - fwd * 12 * S * u + side * s * (2 + 3 * u) * S + up * math.sin(u * 5 + t * 7 + s) * 1.6 * S
		end
		ws:SetColor(CINNABAR) -- Tier 3 third hue: cinnabar whiskers
		ws:Set(pts, taper(n, 0.7 * S, 0.12, nil), math.min(0.98, alpha + 0.1))
	end
	for i, e in eyes do
		if e then
			local s = if i == 1 then -1 else 1
			local p = at + up * 1.8 * S + side * s * 2.0 * S + fwd * 0.6 * S
			setMesh(e, CFrame.new(p), Vector3.one * 0.75 * S, alpha, st.floorY)
		end
	end
	return math.max(back.Y, (back + up * 6.8 * S).Y)
end

function Moves.Q(st)
	local fpLane = partFootprint(st, 1) or st.footprint or {}
	local fpBite = partFootprint(st, 2) or {}
	local L = fpLane.length or 100
	local laneW = fpLane.width or 34
	local bitePoint = (typeof(fpBite.origin) == "Vector3" and floorBelow(fpBite.origin)) or local3(st, L * 0.88, 0, 0)
	local biteF = (bitePoint - st.base):Dot(st.direction)
	local biteR = fpBite.radius or 17.6
	local laneP = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.55 } }
	local biteP = st.parts[2] or { at = st.contactAt + 0.62 }
	local runStart = laneP.at or st.contactAt
	local runDur = (laneP.sweep and laneP.sweep.duration) or 0.55
	local biteT = biteP.at or (runStart + 0.62)
	local r0, w0 = st.releaseAt, st.windupAt
	local reduced = st.quality == "Reduced"
	local NB = if reduced then 22 else 34
	-- The body: opaque jade (SmoothPlastic) in chunks, each with an ink outline shell so overlapping coils separate, scale
	-- bands in two jades, a white-hot chi line along the spine (the brightest pixels) and translucency on no body layer.
	local ALL_HOT = setmetatable({}, { __index = function()
		return true
	end })
	local CHUNKS = if reduced then 3 else 6
	local per = math.ceil(NB / CHUNKS)
	local JADE_DARK = Color3.fromRGB(46, 140, 72)
	local chunks = {}
	for k = 1, CHUNKS do
		chunks[k] = Stroke.new(st, per, { name = "DragonBody", ink = false, material = PLASTIC, color = JADE, highlight = true, joints = true, plain = true })
	end
	local body = {}
	function body:Set(points, widths, alpha, opts)
		opts = opts or {}
		for k, c in chunks do
			local i0 = (k - 1) * per + 1
			local i1 = math.min(NB + 1, k * per + 1)
			if i0 > NB then
				c:Hide()
				continue
			end
			local pp, ww, hide2, fade2 = {}, {}, {}, {}
			for i = i0, i1 do
				pp[#pp + 1] = points[i]
				ww[#ww + 1] = if type(widths) == "table" then widths[i] else widths
				if opts.hide and opts.hide[i] then
					hide2[i - i0 + 1] = true
				end
				if opts.fade and opts.fade[i] then
					fade2[i - i0 + 1] = opts.fade[i]
				end
			end
			c:Set(pp, ww, alpha, { hide = hide2, fade = fade2, hot = ALL_HOT,
				spine = true, coreAlpha = 0, minBottom = opts.minBottom, nearCamera = 9,
				colors = function(j)
					return if (i0 + j) % 2 == 0 then JADE else JADE_DARK
				end })
		end
	end
	local segs = {}
	do
		-- Body: a SerpentSegment chain (kit mesh) in place of the stroke chunks, when the pool has room.
		local first = MeshKit and mesh(st, "SerpentSegment", { lifetime = 40, color = JADE, outline = not reduced })
		if first then
			segs[1] = first
			for i = 2, NB do
				segs[i] = mesh(st, "SerpentSegment", { lifetime = 40, color = if i % 2 == 0 then JADE_DARK else JADE, outline = not reduced })
			end

			for _, c in chunks do
				c:Destroy()
			end
			table.clear(chunks)
			local SEG = MeshKit.Get("SerpentSegment")
			local span = SEG.anchors.back.Z - SEG.anchors.front.Z
			local TRIM = MeshKit.Get("SerpentSegmentTrim")
			function body:Set(points, widths, alpha, opts)
				opts = opts or {}
				if not segs.trims then
					-- The white-hot chi line: the belly-plate inlay turned to the camera side of each segment (acquired after
					-- the head so the head always gets its mesh first).
					segs.trims = true
					for i = 1, NB, if reduced then 2 else 1 do
						segs[-i] = mesh(st, "SerpentSegmentTrim", { lifetime = 40, material = NEON, color = CORE })
					end
				end
				local camNow = cameraPosition()
				for i = 1, NB do
					local h = segs[i]
					if h then
						-- Segment i runs from point i+1 (toward the head, its front pivot) back to point i.
						local a, b = points[i + 1], points[i]
						local d = a - b
						local len = d.Magnitude
						local f = (opts.fade and opts.fade[i]) or 0
						if (opts.hide and opts.hide[i]) or len < 1e-3 or f >= 0.95 then
							hide(h)
							hide(segs[-i])
						else
							local w = if type(widths) == "table" then (widths[i] + widths[i + 1]) * 0.5 else widths
							local minY = st.floorY + (opts.minBottom or 0) + w * 0.4
							if a.Y < minY then
								a = Vector3.new(a.X, minY, a.Z)
							end
							local upv = if math.abs(d.Unit.Y) > 0.98 then st.direction else UP
							local cf = CFrame.lookAt(a, a + d, upv)
							local zs = (len * 1.12) / span * SEG.nativeSize.Z
							local size = Vector3.new(w, w * SEG.nativeSize.Y / SEG.nativeSize.X, zs)
							setMesh(h, cf, size, clamp01(alpha + f), st.floorY, (a + b) * 0.5)
							local tr = segs[-i]
							if tr then
								local k = size / SEG.nativeSize * TRIM.anchors.bodyScale.X
								local cc = cf * CFrame.new(0, -SEG.pivot.Y / SEG.nativeSize.Y * size.Y, 0)
								local v = cc:VectorToObjectSpace(camNow - cc.Position)
								local roll = math.atan2(-v.X, v.Y)
								local tcf = cc * CFrame.Angles(0, 0, roll) * CFrame.new(0, 0.06 * w, 0) * CFrame.Angles(0, 0, math.pi)
								setMesh(tr, tcf, TRIM.nativeSize * k * Vector3.new(1.4, 1, 1), clamp01(alpha + f), st.floorY, (a + b) * 0.5)
							end
						end
					end
				end
			end
		end
	end
	local hp = headParts(st, if reduced then 4 else 7)
	local eyes = if st.dragonKit then {} else {
		mesh(st, "SphereHex", { material = NEON, color = CORE, outline = false, size = Vector3.one * 1.3 }), -- white-hot eyes
		mesh(st, "SphereHex", { material = NEON, color = CORE, outline = false, size = Vector3.one * 1.3 }),
	}
	local NS = if reduced then 6 else 12
	local spikes = {}
	for i = 1, NS do
		spikes[i] = mesh(st, "SpikeSingle", { material = NEON, color = CELADON, outline = false, size = Vector3.new(0.9, 3.5, 1.0) })
	end
	local column = mesh(st, "FunnelTornado", { material = NEON, color = JADE, outline = false, transparency = 0.75, size = Vector3.new(14, 40, 14) })
	local disc = mesh(st, "ShockDisc", { material = NEON, color = JADE, outline = false, size = Vector3.new(4, 0.3, 4) })
	local laneInk = Stroke.new(st, 10, { name = "LaneInk", core = false, ink = false, material = PLASTIC, color = INK_DEEP, kit = "ribbon" })
	local inkTrail = Stroke.new(st, if reduced then 11 else 17, { name = "InkTrail", core = false, ink = false, material = PLASTIC, color = INK_DEEP, kit = "ribbon" })
	handGlow(st, r0)
	chiFlare(st)
	local camPos = cameraPosition()
	local sway = laneW * 0.5 -- S-curves swing across the lane (lead, Q review 30 Nov); with the wash the art spans the full width
	local SB = 1 -- body scale
	-- Coil (phase 1): body param s (0 tail .. 1 neck) round the caster.
	local function coil(s, grow, drop)
		local a = math.atan2(st.direction.Z, st.direction.X) + s * math.pi * 2 * 2.75 -- the tail starts in front of the caster
		local r = 10 - 2.4 * s
		local y = (4.6 + 40 * s * grow) * (1 - drop) + 8 * drop
		return st.base + Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
	end
	-- Lane (phase 2): x studs along the lane.
	local function lane(x, t)
		local u = x / math.max(1, L)
		-- Wide S-curves across the lane (a dragon in perspective, never a tube running from the lens), smaller next to the
		-- caster so the near body doesn't hide the rest; the body rises and dips along its length, higher further out.
		local wave = math.sin(u * math.pi * 2.2 + (t - runStart) * 1.2) * sway * math.clamp(u * 3, 0.25, 1)
		local rise = (0.5 + 0.5 * math.sin(u * math.pi * 3.2 + (t - runStart) * 1.4)) * math.clamp(u * 1.8, 0.2, 1)
		return local3(st, x, 11 + 16 * rise, wave) -- the body stays 11+ up: never floor art past the lane edge (law 10)
	end
	local headY = 0
	local fired = { cloud = false, release = false, bite = false, roar = false }
	addLayer(st, function(t)
		local grow = smooth(window(t, w0 + 0.05, r0 - 0.5))
		local u = easeOut(window(t, runStart, runStart + runDur), 1.4) -- uncoil progress (head along the lane)
		local fadeTail = window(t, biteT + 0.5, st.tailUntil - 0.05) -- dissolve from the tail to the head
		local pts = table.create(NB + 1)
		local hidden = {}
		local fade = {}
		local camSide = unitFlat(camPos - st.base, -st.direction)
		for i = 0, NB do
			local s = i / NB
			local p
			if t < runStart then
				if s > grow + 0.001 then
					p = coil(grow, grow, 0)
					if i > 0 then
						hidden[i] = true
					end
				else
					p = coil(s, 1, 0) -- revealed from the tail up
					p = st.base + (p - st.base) * Vector3.new(1, grow, 1) + UP * 4.6 * (1 - grow)
				end
				-- The swoop: the coil top is out of frame at the default camera, so for the last 0.5 s of the wind-up the neck
				-- (the last fifth of the body) bends down to the head hovering in frame ahead of the caster (held peak reads).
				local swoop = smooth(window(t, r0 - 0.55, r0 - 0.12))
				if swoop > 0 and s > 0.8 then
					local w = (s - 0.8) / 0.2
					local hover = local3(st, 17, 15, 2) -- well ahead: the neck crosses above the caster, never through the camera line
					local target = coil(0.8, 1, 0):Lerp(hover, w) + UP * math.sin(w * math.pi) * 6
					p = p:Lerp(target, swoop)
				end
				-- Coil segments between the camera and the caster stay faint (law 8).
				local d = unitFlat(p - st.base, st.direction)
				if d:Dot(camSide) > 0.45 and p.Y - st.floorY < 22 and flat(p - st.base).Magnitude < 13 then
					hidden[i] = true
				end
			else
				if s >= 1 - u then
					local x = 10 + (biteF - 10) * (u - (1 - s)) -- the uncoiled body starts 10 ahead of the caster
					p = lane(math.max(0, x), t)
				else
					-- The rest of the coil sinks to a low ring round the caster as it pays out, so the coil and the lane
					-- stay one continuous body (no segment bridging the coil top and the lane start in front of the camera).
					local sc = s / math.max(0.05, 1 - u)
					-- Reversed: the part next to the lane is the coil's bottom turn in front of the caster, so coil and lane join
					-- low and ahead (no segment bridging the coil top and the lane start in front of the camera).
					local high = coil(1 - sc, 1, 0)
					-- ...and pours inward into the caster (a tight knot, not a ring in front of the camera).
					local inward = Vector3.new(high.X - st.base.X, 0, high.Z - st.base.Z) * 0.22
					local low = st.base + inward + UP * (6 + 3 * sc)
					p = high:Lerp(low, smooth(window(t, runStart + 0.1, runStart + 0.5))) -- the coil holds while it pays out
				end
				local d = unitFlat(p - st.base, st.direction)
				if d:Dot(camSide) > 0.45 and p.Y - st.floorY < 22 and flat(p - st.base).Magnitude < 12 then
					hidden[i] = true -- camera side of the knot: left out (no translucent blob)
				end
			end
			pts[i + 1] = p
			if fadeTail > 0 and s < fadeTail * 1.15 then
				fade[i] = math.max(fade[i] or 0, clamp01((fadeTail * 1.15 - s) * 5))
			end
		end
		local headAt, headFwd, open = pts[NB + 1], st.direction, 0
		if t < runStart then
			if grow < 0.98 then
				body:Set(pts, taper(NB, 1.2 * SB, 3.8 * SB, 4.6 * SB, 0.8), 0, { hide = hidden, fade = fade })
			else
				body:Set(pts, taper(NB, 1.2 * SB, 3.8 * SB, 4.6 * SB, 0.8), 0, { fade = fade, hide = hidden })
			end
			-- The head waits above the coil, looking down the lane.
			local appear = smooth(window(t, r0 - 0.62, r0 - 0.3))
			headAt = pts[NB + 1] + UP * (2.5 * appear) + st.direction * 1.5
			headFwd = (st.direction * 0.8 + st.right * 0.45 - UP * 0.2).Unit -- three-quarter profile to the camera
			open = 0.25 * appear + 0.55 * window(t, r0 - 0.15, r0)
			if appear > 0.02 then
				headY = drawHead(st, hp, eyes, headAt, headFwd, open, 1.15 + 0.75 * smooth(window(t, r0 - 0.55, r0 - 0.12)), 1 - appear * 0.95, t)
			else
				for _, s in hp do
					s:Hide()
				end
				if st.dragonKit then
					for _, h in st.dragonKit do
						hide(h)
					end
				end
				hide(eyes[1])
				hide(eyes[2])
			end
		else
			-- Phase 2.
			local rear = smooth(window(t, runStart + runDur * 0.6, biteT - 0.1)) * (1 - smooth(window(t, biteT - 0.08, biteT)))
			local slam = smooth(window(t, biteT - 0.08, biteT)) * (1 - smooth(window(t, biteT + 0.15, biteT + 0.45)))
			local hold = smooth(window(t, biteT + 0.15, biteT + 0.45)) * (1 - fadeTail)
			-- Wider toward the head: the far half stays readable down a 100-stud lane.
			local widths = taper(NB, 1.0 * SB, 3.2 * SB, 3.8 * SB, 0.75)
			for i = 1, #widths do
				widths[i] *= 1 + 1.6 * ((i - 1) / NB) ^ 1.2 -- perspective: the far body is drawn thicker
			end
			body:Set(pts, widths, 0, { fade = fade, hide = hidden, minBottom = 3.3 })
			local tip = pts[NB + 1]
			local prev = pts[NB]
			local run = unitFlat(tip - prev, st.direction)
			-- The head turns back across the view (profile: jaws, whiskers and horns read) as it rears, bites down, then
			-- lifts again and holds in profile, roaring, through the tail.
			local side = if (tip - st.base):Dot(st.right) > 0 then -1 else 1
			local across = (st.right * side * 0.9 + st.direction * 0.15).Unit
			local turn = math.max(rear, slam, hold)
			local lift = 24 * rear + 14 * hold
			headAt = tip + UP * lift - UP * 3.5 * slam + run * 2 * (1 - turn)
			headFwd = (run:Lerp(across, turn) + UP * (0.25 * rear - 0.9 * slam + 0.05 * hold))
			headFwd = if headFwd.Magnitude > 1e-3 then headFwd.Unit else st.direction
			open = if t < biteT then math.max(0.55, rear) else 0.1 + 0.8 * hold
			-- The held frame (about contact + 0.15 s): the head leads the uncoil as a large horned profile in the right third of
			-- the frame, above the lane and inside the frame top, jaws open, then rejoins the body's lead as it races on.
			local headPose = smooth(window(t, runStart - 0.05, runStart + 0.08)) * (1 - smooth(window(t, runStart + 0.38, runStart + 0.55)))
			local S = 1.25 + 1.7 * u
			if headPose > 0 then
				local anchor = local3(st, 22, 15, 12)
				local profile = (-st.right * 0.85 + st.direction * 0.3 + UP * 0.1).Unit
				headAt = headAt:Lerp(anchor, headPose)
				headFwd = headFwd:Lerp(profile, headPose)
				headFwd = if headFwd.Magnitude > 1e-3 then headFwd.Unit else profile
				open = math.max(open, 0.85 * headPose)
				S = S + (2.6 - S) * headPose
			end
			headY = drawHead(st, hp, eyes, headAt, headFwd, open, S, math.min(0.98, 0.04 + fadeTail ^ 2 * 0.98), t)
		end
		-- The sumi wash runs under and behind the body (its dark value): every other body point, dropped and pushed away from
		-- the camera, wider; kept above floor + 6 so it is never floor art past the lane.
		do
			local ipts = {}
			local camNow = cameraPosition()
			for i = 1, NB + 1, 2 do
				local q = pts[i]
				if flat(q - st.base).Magnitude < 13 and unitFlat(q - st.base, st.direction):Dot(camSide) > 0.2 then
					local pushed = st.base + st.direction * 13
					q = Vector3.new(pushed.X, q.Y, pushed.Z) -- no wash between the camera and the caster
				end
				local away = unitFlat(q - camNow, st.direction)
				local y = math.max(q.Y - 3, st.floorY + 8)
				ipts[#ipts + 1] = Vector3.new(q.X, y, q.Z) + away * 2.2
			end
			local inkFade = if t < runStart then 0.55 + 0.45 * (1 - grow) else 0.4 + 0.6 * fadeTail
			inkTrail:Set(ipts, 9, inkFade, { minBottom = 3.3 })
		end
		-- Dorsal spikes along the body.
		for i, sp in spikes do
			local idx = math.clamp(math.floor(i / (NS + 1) * NB) + 1, 1, NB)
			local a, b = pts[idx], pts[idx + 1]
			if hidden[idx] or (fade[idx] or 0) >= 0.9 then
				hide(sp)
			else
				local tan = (b - a)
				tan = if tan.Magnitude > 1e-3 then tan.Unit else st.direction
				local nrm = (UP - tan * tan:Dot(UP))
				nrm = if nrm.Magnitude > 1e-3 then nrm.Unit else UP
				local p = (a + b) * 0.5 + nrm * 1.6
				local cf = CFrame.lookAt(p, p + tan, nrm) * CFrame.Angles(rad(30), 0, 0) -- +Y up the ridge, raked back
				setMesh(sp, CFrame.new(p) * (cf - cf.Position), Vector3.new(0.9, 3.4, 1.0), 0.08 + (fade[idx] or 0), st.floorY, p)
			end
		end
		-- The aura column (secondary, translucent) climbs with the coil and drains at release.
		local colK = window(t, r0, r0 + 0.35)
		if t < r0 + 0.4 then
			setMesh(column, CFrame.new(st.base) * CFrame.Angles(0, t * 2.2, 0), Vector3.new(18, math.max(0.5, 42 * grow * (1 - colK)), 18), 0.72 + 0.28 * colK, st.floorY, st.base)
		else
			hide(column)
		end
		-- The ink wake on the floor down the lane behind the head.
		if t >= runStart then
			local lpts = {}
			for i = 0, 10 do
				lpts[i + 1] = local3(st, 2 + (biteF - 2) * u * i / 10, 0.15, 0)
			end
			local lf = window(t, biteT + 0.6, st.tailUntil)
			laneInk:Set(lpts, 5, 0.45 + 0.55 * lf, { inkAlpha = 0.45 + 0.55 * lf })
		else
			laneInk:Hide()
		end
		-- Events.
		if not fired.cloud and t >= w0 + 0.3 then
			fired.cloud = true
			cue("DragonGather", st, st.base)
			for k = 1, (if reduced then 2 else 4) do
				-- Behind the coil (further from the camera) and smaller, so the wash darkens round the dragon without a blob
				-- across the frame.
				local p = st.base + UP * (10 + 10 * k) + st.right * (if k % 2 == 0 then 9 else -9) + st.direction * 12
				speciesBurst(st, "InkWash", { at = cameraFacing(p), size = 22, lifetime = 1.6, color = TINT, passes = { "dark" } })
			end
		end
		if not fired.release and t >= r0 then
			fired.release = true
			cue("DragonPunch", st, st.base + UP * 6)
			speciesBurst(st, "ChiBurst", { at = cameraFacing(st.base + UP * 6 + st.direction * 12), size = 12, lifetime = 0.6, color = TINT })
			for k = 1, (if reduced then 2 else 4) do
				local f = biteF * k / (if reduced then 2 else 4)
				speciesBurst(st, "InkWash", { at = cameraFacing(local3(st, f, 24, 0)), size = 46, lifetime = 1.6, color = TINT, passes = { "dark" } })
			end
		end
		if not fired.roar and t >= runStart + runDur * 0.5 then
			fired.roar = true
			cue("DragonRoar", st, headAt)
			speciesBurst(st, "DragonRoar", { at = cameraFacing(headAt), size = 30, lifetime = 0.9, color = TINT })
		end
		if not fired.bite and t >= biteT then
			fired.bite = true
			cue("DragonBite", st, bitePoint)
			speciesBurst(st, "DragonRoar", { at = cameraFacing(bitePoint + UP * 8), size = 44, lifetime = 1.0, color = TINT })
			speciesBurst(st, "ChiBurst", { at = cameraFacing(bitePoint + UP * 5), size = 34, lifetime = 0.8, color = TINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(bitePoint + UP * 6), size = 22, lifetime = 0.45, color = TINT })
			speciesBurst(st, "InkWash", { at = cameraFacing(bitePoint + UP * 4), size = 40, lifetime = 1.4, color = TINT, passes = { "dark" } })
		end
		if t >= biteT then
			local dk = window(t, biteT, biteT + 0.5)
			local dr = 3 + (biteR * 0.94 - 3) * easeOut(dk, 2)
			setMesh(disc, CFrame.new(bitePoint + UP * 0.25), Vector3.new(2 * dr, 0.34 * (1 - 0.5 * dk), 2 * dr), 0.1 + 0.9 * dk ^ 1.4, st.floorY, bitePoint + st.direction * dr * 0.7)
		else
			hide(disc)
		end
		stamp(st, if t < runStart then "dragonCoil" else "dragonUncoil", headY - st.floorY)
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local sink = smooth(window(t, w0, w0 + 0.45))
		local punch = smooth(window(t, r0 - 0.08, r0 + 0.08))
		local settle = smooth(window(t, biteT + 0.3, biteT + 1.0))
		local stance = sink * (1 - settle)
		motion.root = CFrame.new(0, -1.3 * stance, -0.9 * punch * (1 - settle)) * rot(6 * punch * (1 - settle), 0, 0)
		pose(motion, "legL", rot(-8, 0, -22), stance)
		pose(motion, "legR", rot(8, 0, 22), stance)
		pose(motion, "wingL", rot(0, 0, -40), stance * (1 - punch))
		pose(motion, "wingR", rot(0, 0, 40), stance * (1 - punch))
		pose(motion, "wingR", rot(-20, -70, -10), punch * (1 - settle))
		pose(motion, "wingL", rot(0, 30, -60), punch * (1 - settle))
		pose(motion, "spine", rot(-6, 10, 0), stance * (1 - punch))
		pose(motion, "spine", rot(14, -12, 0), punch * (1 - settle))
		pose(motion, "head", rot(20, 0, 0), stance * (1 - punch))
		pose(motion, "head", rot(-20, 0, 0), punch * (1 - settle))
		pose(motion, "beak", rot(-14, 0, 0), punch * (1 - settle))
		pose(motion, "tail", rot(16, 0, 0), stance)
	end
end

-- ── The hook: the stance aura between casts ──────────────────────────────────────────────────────
-- Each body (a pet, or the avatar casting S39's kit) keeps its last abilityKit.hook.chi. Between casts the chi it will
-- hold at the next acceptance is count + rate x (now - idleFrom), capped at max: the aura climbs with it. A jade wisp
-- funnel and spiralling wind lines rise round the body (2 studs at no chi to 11 at full), an ink ensō ring and a jade
-- ring sit at its feet; at full chi the core runs white-hot and motes stream up. During a cast it holds its level; the
-- spending cast flares it (chiFlare) and drops it to nothing. Every part fades through WarningFactor.
local auras = {} -- [key] = aura state
local function auraKey(userId, kind)
	return tostring(userId) .. ":" .. kind
end

local function noteChi(st)
	local chi = st.chi
	if type(chi) ~= "table" then
		return
	end
	local key = auraKey(st.userId, st.kind)
	local a = auras[key]
	if not a then
		a = { userId = st.userId, kind = st.kind, carrier = { castId = "S39aura:" .. key, meshes = {}, quality = "Reduced", flips = nil }, handles = {} }
		auras[key] = a
		stats.auras += 1
	end
	a.count = if chi.spent then 0 else (tonumber(chi.count) or 0)
	a.max = tonumber(chi.max) or tonumber(chi.need) or 4
	a.rate = tonumber(chi.rate) or 1
	a.idleFrom = tonumber(chi.idleFrom) or st.tailUntil
	a.busyUntil = math.max(a.busyUntil or 0, st.tailUntil)
	a.spentAt = if chi.spent then st.releaseAt else a.spentAt
end

local function auraBody(a)
	if a.kind == "pet" then
		local model = companionModel(a.userId)
		local pp = model and model.PrimaryPart
		return pp and model:GetPivot(), 8 -- the floor under the bird (rig or atlas)
	end
	local _, _, root = avatarParts(a.userId)
	return root and (root.CFrame - UP * 3), 5
end

local function auraMeshes(a)
	local h = a.handles
	if h.funnel and not h.funnel.released then
		return true
	end
	local carrier = a.carrier
	carrier.meshes = {}
	local function get(name, opts)
		opts.lifetime = 3600
		return mesh(carrier, name, opts, carrier.castId)
	end
	h.funnel = get("FunnelTornado", { material = NEON, color = JADE, outline = false, transparency = 0.7, size = Vector3.new(5, 4, 5) })
	h.lines = get("WindLines", { material = NEON, color = CELADON, outline = false, transparency = 0.5, size = Vector3.new(5, 4, 5) })
	h.core = get("HelixRibbon", { material = NEON, color = CORE, outline = false, transparency = 0.6, size = Vector3.new(2, 4, 2) })
	h.ring = get("RingTorus", { material = NEON, color = JADE, outline = false, transparency = 0.3, size = Vector3.new(6, 0.4, 6) })
	h.ink = get("RingTorus", { material = PLASTIC, color = INK, outline = false, transparency = 0.5, size = Vector3.new(7, 0.6, 7) })
	return h.funnel ~= nil
end

local function dropAura(a)
	for _, h in a.handles do
		pcall(function()
			h:Release()
		end)
	end
	a.handles = {}
end

local function stepAura(a, now)
	local frame, bodyH = auraBody(a)
	if not (enabled() and frame) then
		dropAura(a)
		return
	end
	-- The stance is broken while the body strikes: the aura hides through each of its casts (so no aura floor art
	-- sits under a cast's footprint, law 10) and climbs again from the cast's last damaging instant.
	local chi = if now < (a.idleFrom or now) then (a.count or 0) else math.min(a.max, (a.count or 0) + a.rate * (now - (a.idleFrom or now)))
	local frac = clamp01(chi / math.max(1, a.max))
	a.frac = frac
	local casting = now < (a.busyUntil or 0)
	for _, st in casts do -- a frozen or hit-stopped cast keeps its body casting on the cast clock
		if st.userId == a.userId and st.kind == a.kind and not st.done then
			casting = true
			break
		end
	end
	if frac < 0.03 or casting then
		for _, h in a.handles do
			h:SetTransparency(1)
		end
		return
	end
	if not auraMeshes(a) then
		return
	end
	local h = a.handles
	local feet = floorBelow(frame.Position + UP * 2)
	local law = warningOpacity(feet + UP * 0.5, feet.Y)
	local full = frac >= 0.999
	local height = (2 + 9 * frac) * (bodyH / 8)
	local width = 4.2 * (bodyH / 8) * (0.8 + 0.3 * frac)
	local spin = now * (1.5 + 3 * frac)
	local pulse = if full then 0.08 * math.sin(now * 9) else 0
	if h.funnel then
		h.funnel:SetSize(Vector3.new(width * (1 + pulse), height, width * (1 + pulse)))
		h.funnel:PivotTo(CFrame.new(feet) * CFrame.Angles(0, spin, 0))
		h.funnel:SetTransparency(fadeTo(0.78 - 0.3 * frac, law))
		h.funnel:SetColor(if full then JADE_HOT else JADE)
	end
	if h.lines then
		h.lines:SetSize(Vector3.new(width * 1.2, height * 1.05, width * 1.2))
		h.lines:PivotTo(CFrame.new(feet) * CFrame.Angles(0, -spin * 1.4, 0))
		h.lines:SetTransparency(fadeTo(0.62 - 0.32 * frac, law))
	end
	if h.core then
		h.core:SetSize(Vector3.new(width * 0.45, height * 0.9, width * 0.45))
		h.core:PivotTo(CFrame.new(feet) * CFrame.Angles(0, spin * 2, 0))
		h.core:SetTransparency(fadeTo(if full then 0.25 else 0.98 - 0.4 * frac, law))
	end
	if h.ring then
		local r = width * 1.25
		h.ring:SetSize(Vector3.new(2 * r, 0.35, 2 * r))
		h.ring:PivotTo(CFrame.new(feet + UP * 0.2))
		h.ring:SetTransparency(fadeTo(0.55 - 0.45 * frac, law))
	end
	if h.ink then
		local r = width * 1.4
		h.ink:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
		h.ink:PivotTo(CFrame.new(feet + UP * 0.12))
		h.ink:SetTransparency(fadeTo(0.62 - 0.22 * frac, law))
	end
	-- Motes stream up at high chi (one shared Niagara burst every 0.6 s).
	if Flip and frac > 0.5 and (not a.nextMotes or now >= a.nextMotes) then
		a.nextMotes = now + 0.6
		pcall(Flip.Burst, "Energy", "EnergyMotes", { at = CFrame.new(feet + UP * height * 0.4), size = height * 1.2, lifetime = 0.9, castId = a.carrier.castId, quality = "Reduced", speciesId = KIT_ID, color = TINT })
	end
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
	pcall(noteChi, st)
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S39] " .. tostring(err))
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
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
	elseif kind == "CastResolved" then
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
S39.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S39.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for key, a in auras do
			dropAura(a)
			auras[key] = nil
		end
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
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
				end
			end
		end
	end
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S39.Stats.poseMicros += us
		S39.Stats.poseFrames += 1
		S39.Stats.poseMaxMicros = math.max(S39.Stats.poseMaxMicros, us)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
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
	-- Stance auras.
	if not S39.frozen then
		for _, a in auras do
			local ok, err = pcall(stepAura, a, now)
			if not ok then
				noteError(err)
			end
		end
	end
	-- Law 11 probe pass, after every layer has posed this frame.
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	if #liveWarnings > 0 or next(probeState) then
		local ok, err = pcall(function()
			for _, st in casts do
				for h in st.meshes do
					probeHandle(h)
				end
				for _, sk in st.strokes or {} do
					if sk.model then
						for _, list in { sk.jade, sk.core, sk.ink, sk.balls or {} } do
							for _, part in list do
								probePart(part)
							end
						end
					end
				end
			end
			for _, a in auras do
				for _, h in a.handles do
					probeHandle(h)
				end
			end
		end)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S39.Start()
	if started then
		return
	end
	started = true
	S39.connections = {}
	RunService:BindToRenderStep("S39SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S39.stopped then
			return
		end
		S39.connections[#S39.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			if (routed and kind ~= "CastVerb") then
				return
			end
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "ChargeOrb" },
			{ "Energy", "RingPulse" }, { "Energy", "EnergyMotes" }, { "Impact", "SkidDust" }, { "Impact", "SpeedCone" } }
		if Species then
			for _, effect in { "ChiBurst", "InkWash", "DragonRoar" } do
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

function S39.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local partsN = 0
		for _, s in st.strokes or {} do
			partsN += #s.jade + #s.core + #s.ink
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, strokes = #(st.strokes or {}), strokeParts = partsN, reachK = st.reachK, chi = st.chi })
	end
	local auraInfo = {}
	for key, a in auras do
		auraInfo[key] = { frac = a.frac, count = a.count, idleFrom = a.idleFrom, busyUntil = a.busyUntil }
	end
	local bodies = {}
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	for _, model in (folder and folder:GetChildren()) or {} do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			local rig = skinnedRig(model)
			local mapped = {}
			if rig then
				for ch, entries in rig.map do
					local names = {}
					for _, e in entries do
						table.insert(names, e.bone.Name .. (if e.driven then "*" else "") .. "@" .. e.weight)
					end
					mapped[ch] = table.concat(names, " ")
				end
			end
			table.insert(bodies, { name = model.Name, skinned = rig ~= nil, atlas = model:FindFirstChild("Articulation") ~= nil, mapped = mapped })
		end
	end
	return { stats = stats, live = live, auras = auraInfo, species = Species ~= nil, bodies = bodies }
end

-- Studio capture helper: wait for the next S39 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S39.WaitFreeze(slot, field, offset, kind, timeout)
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
		S39.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, reachK = st.reachK }
end

function S39.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S39.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S39.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S39.Thaw()
	S39.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, auras) and require a fresh clone.
function S39.Stop()
	S39.stopped = true
	RunService:UnbindFromRenderStep("S39SpeciesLayers")
	for _, c in S39.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, a in auras do
		dropAura(a)
		auras[key] = nil
	end
end

function S39.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S39.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S39StudioBridge")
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

function S39.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio: the stance aura's state per body (frac 0..1) for the hook check.
function S39.Auras()
	local out = {}
	for key, a in auras do
		out[key] = { frac = a.frac, count = a.count, max = a.max, idleFrom = a.idleFrom, now = serverNow() }
	end
	return out
end

-- Studio probe with explicit options (at = CFrame or Vector3).
function S39.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at
	opts.castId = opts.castId or "s39probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil }
end

local function benchMotion()
	local motion = { root = CFrame.new(0, 1.2, 0) * rot(0, 40, 0) }
	pose(motion, "head", rot(-20, 15, 5), 1)
	pose(motion, "spine", rot(5, -10, 0), 1)
	pose(motion, "wingL", rot(0, 0, -70), 1)
	pose(motion, "wingR", rot(0, 0, 70), 1)
	pose(motion, "legL", rot(80, 0, 0), 1)
	pose(motion, "legR", rot(-6, 0, 0), 1)
	pose(motion, "tail", rot(20, 10, 0), 1)
	return motion
end

-- Studio bench. With the local player's S39 rig spawned: microseconds per skinned re-pose (applySkinned, n times);
-- otherwise n atlas bodies are built and re-posed for `frames` frames.
function S39.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local live = player and companionModel(player.UserId)
	local srig = live and skinnedRig(live)
	if srig then
		local motion = benchMotion()
		n = n or 200
		local t0 = os.clock()
		for _ = 1, n do
			applySkinned(srig, motion)
		end
		local each = (os.clock() - t0) / n * 1e6
		return { skinned = true, microsPerPet = each, fivePets = each * 5 }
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
			local motion = { root = CFrame.new(0, 1.2, 0) * rot(0, 40, 0) }
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			pose(motion, "wingL", rot(0, 0, -70), 1)
			pose(motion, "wingR", rot(0, 0, 70), 1)
			pose(motion, "legL", rot(80, 0, 0), 1)
			pose(motion, "legR", rot(-6, 0, 0), 1)
			pose(motion, "tail", rot(20, 10, 0), 1)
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

S39.Moves = Moves
S39.Stroke = Stroke
S39.CHANNELS = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S39StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S39StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S39[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S39.Start()

return S39
