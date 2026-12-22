--!nonstrict
-- S22 Clocktide species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s22-1201).
--
-- Kit: Shared.Pets.AbilityKits.S22 (roster-2 "S22 Clocktide": time manipulation, Tier 2, Standard). Template: S50
-- Sevenbell (atlas body, re-posed at Character+2) with S35 Luckdial's per-caster prop (here the pocket watch). This
-- module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the pocket watch
-- (the hook: stored seconds, every cast), the cast constructs (gear-tooth ring, pendulum, tick posts, watch-glass
-- bubble, clock face, frozen field: studded brick and lit props built here per cast), the hero meshes (VfxMeshPool),
-- the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S22ClocktideNiagara, library "Clocktide") and the cast performance of the cricket. The avatar's body
-- belongs to the universal cast clip (AvatarCastAnimator); S22 only holds the watch over that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S22". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and the gate's freeze pause these layers with the rest of the cast. Casts end
-- on the cast clock only. The hook arrives as abilityKit.hook.charge ({ counter, before, need }) and .empowered (the
-- cast that spends 3 s: batch 2 op spend + verb, verb Slow).
-- Ownership in motion: the watch follows the pet's back dial (CastOrigin) or floats over the avatar's casting hand
-- every frame; waves, the blade and the bezel leave the caster at release; the gear ring, posts, bubble and the frozen
-- field are planted on the server's footprint parts; the Q cricket hop drives the owner's S22 pet body (or the casting
-- pet) and the stars hang on the frozen targets the server names (CastVerb Freeze).
-- Body: the cloud body is AtlasPetRig "cricket". Every performance is keyed by anatomical channel through CHANNEL
-- (channel -> rig group); a later skinned rig (rebuild b04) is a map edit plus the S13 bone seam.
-- Law 11: every construct part and pooled mesh fades through GroundReaction.WarningFactor each frame, tested at no
-- lower than the floor (batch 1 B7).
--
-- Studio test entry: S22.Debug(), S22.LayerLog(), S22.WaitFreeze(), S22.Bench() through the S22StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S22 = {}

local KIT_ID = "S22"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local TAU = math.pi * 2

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
local Species = nil -- the species bakes (S22ClocktideNiagara), registered as AbilityLibrary.Clocktide
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S22ClocktideNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Clocktide = lib.Clocktide or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 250, 232) -- kit core: warm white-hot
local BRASS = Color3.fromRGB(200, 152, 70) -- kit saturated: aged brass
local BRASS_LIGHT = Color3.fromRGB(240, 206, 128)
local BRASS_DEEP = Color3.fromRGB(132, 94, 40) -- the shaded faces of brass brick
local GRAPHITE = Color3.fromRGB(54, 58, 62) -- kit dark: graphite (haze, clock face, the stopped floor)
local STONE = Color3.fromRGB(118, 124, 128) -- kit complement: the stopped world's grey
local LIME = Color3.fromRGB(190, 240, 112) -- kit accent: pale lime time-light
local LIME_HOT = Color3.fromRGB(228, 255, 186)
local IVORY = Color3.fromRGB(236, 228, 204) -- the pocket watch's face
local LIMETINT = { emissive = LIME, core = CORE, dark = GRAPHITE }
local BRASSTINT = { emissive = BRASS, core = CORE, dark = GRAPHITE }
local TINT = LIMETINT

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {} }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S22\deliver\audio-cues.md lists the cues) ─────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S22.SetAudioHook(fn)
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

-- A stepped clock: the value advances in `steps` ticks across [0, 1] (the "ticking" of the waves and hands).
local function ticked(k, steps)
	return math.floor(clamp01(k) * steps + 1e-4) / steps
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

local function reduced(st)
	return st.quality == "Reduced"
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
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality,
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
local function mesh(st, name, opts)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = st.castId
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
local function burst(st, library, effect, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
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
	if h then
		table.insert(st.flips, h)
	end
	return h
end

local LIB = "Clocktide" -- species Niagara library (S22ClocktideNiagara, registered at module start)
local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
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
		propFolder.Name = "S22Props"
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
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorBelow(position)
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "EchowingEnemies", "Enemies", "EnemyActors" } do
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
	local hit = Workspace:Raycast(position + UP * 6, -UP * 60, floorParams)
	return if hit then hit.Position else position
end

local function enemyModel(id)
	local folder = Workspace:FindFirstChild("EchowingEnemies") or Workspace:FindFirstChild("Enemies")
	local model = folder and folder:FindFirstChild(tostring(id), true)
	if model and model:IsA("Model") then
		return model
	end
	return nil
end

local function enemyPosition(id)
	local model = enemyModel(id)
	if model and model.PrimaryPart then
		return model.PrimaryPart.Position
	end
	return nil
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- ── Cast performance: the cricket body (channel -> rig group map) ─────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot,
-- children follow, and a root motion can lift, rear or carry the whole body. Model axes: -Z forward, +X right.
-- Positive pitch raises the front of a group (nose up, leg forward); positive yaw turns it left.
-- Channels are anatomical; the map is the only place that names the cloud body's groups (AtlasPetRig "cricket").
-- A skinned rig from rebuild b04 replaces this map (channel -> bone) and the S13 seam in applyPose.
local CHANNEL = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	foreL = "ForeL",
	foreR = "ForeR",
	midL = "MidL",
	midR = "MidR",
	hindL = "HindL", -- the long jumping legs (high knees)
	hindR = "HindR",
	abdomen = "Tail",
	dial = "Emitter", -- the brass dial on the back (CastOrigin)
	dialL = "EmitterL",
	dialR = "EmitterR",
}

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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame }
local function applyPose(model, motion)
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
		local m = motion[g.name]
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

-- Pose accumulator keyed by channel: composes weighted rotations per mapped group.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNEL[channel]
	if not name then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Root motion in model space about a pivot (rear, crouch, lunge).
local function poseRoot(motion, pivot, cf)
	motion.rootPivot = pivot
	motion.root = if motion.root then motion.root * cf else cf
end

-- Phase weights for a stroke: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function partTimes(kit)
	local list = {}
	for i, part in kit.parts or {} do
		list[i] = part
	end
	return list
end

local releaseWatch -- forward: the watch holders are defined with the props

local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local hook = kit.hook or {}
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
		parts = partTimes(kit),
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		freezeTargets = {},
		resolved = false,
		charge = hook.charge, -- { counter, before, need } (E, F, Q)
		empowered = hook.empowered, -- { verb, counter, stacks, need } on the cast that spends
		constructs = {},
		extra = {},
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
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
	for _, inst in st.extra do
		pcall(function()
			inst:Destroy()
		end)
	end
	for _, c in st.constructs do
		c:Destroy()
	end
	releaseWatch(st, if st.slot == "M1" then 0.7 else 0.35)
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, player ground layers keep 35% opacity.
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true) -- any height: species art stands taller than 4 studs
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

-- B7: test a part's column at no lower than the floor.
local function law11At(position, floorY)
	if floorY and position.Y < floorY then
		position = Vector3.new(position.X, floorY, position.Z)
	end
	return warningOpacity(position)
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- ── Cast constructs: studded brick and lit props built from parts ───────────────────────────────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs (fresh per construct,
-- so a construct may move its own pieces): { name, shape, size, cf (local, studs at k = 1), color, material,
-- alpha? (base transparency), glow? (lerps to the core with SetGlow) }.
-- Soft-hero retrofit (G06, 9 Dec): construct parts as pooled kit meshes. Each spec may name `kit` (a MeshKit name,
-- "lens", "none" or false for a plain Part) and `thin` ("X", "Y" or "Z", the box axis a pane is thin along). Defaults:
-- a thin bar (both small sides under 0.3 of its length and at most 2 studs) is a Neon BeamCylinder a third wider; any
-- other Block is a GlassPane on its thinnest axis; a Cylinder disc is a flattened SphereShell lens (4.5% wider); a Ball is
-- a SphereShell at the size a Ball draws (its smallest axis); a Wedge stays a Part. A stand-in answers CFrame, Position,
-- Size, Color, Transparency and Name like a Part; a construct owns one pool castId, released with the construct.
local KitMeshKit = (function()
	local ok, m = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	return if ok then m else nil
end)()
local kitSerial = 0
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name", Material = "_material" }

local function kitThin(cf, size, axis)
	local x, y, z = size.X, size.Y, size.Z
	axis = axis or (if z <= x and z <= y then "Z" elseif x <= y then "X" else "Y")
	if axis == "Z" then
		return cf, size
	elseif axis == "X" then
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(z, y, x)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitLong(cf, size)
	local x, y, z = size.X, size.Y, size.Z
	if y >= x and y >= z then
		return cf, size
	elseif x >= z then
		return CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(y, x, z)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitChoose(spec)
	if spec.kit ~= nil then
		return spec.kit
	end
	local shape = spec.shape or Enum.PartType.Block
	if shape == Enum.PartType.Cylinder then
		return "lens"
	elseif shape == Enum.PartType.Ball then
		return "SphereShell"
	elseif shape ~= Enum.PartType.Block then
		return false
	end
	local s = spec.size
	local long = math.max(s.X, s.Y, s.Z)
	local mid = s.X + s.Y + s.Z - long - math.min(s.X, s.Y, s.Z)
	if mid <= 0.3 * long and mid <= 2 and not spec.thin then
		return "BeamCylinder"
	end
	return "GlassPane"
end

-- Pivot frame and mesh size for a part box (centre cf, size) drawn as kit mesh `name`.
local function kitBox(self, cf, size)
	local name = self._kit
	local f, d
	if self._pivot then
		return cf, size
	end
	if name == "lens" then
		local dd = math.max(size.Y, size.Z) * 1.045
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(dd, dd, math.max(size.X, 0.05))
	elseif name == "SphereShell" then
		local dd = math.min(size.X, size.Y, size.Z)
		return cf, Vector3.new(dd, dd, dd)
	elseif name == "GlassPane" then
		f, d = kitThin(cf, size, self._thin)
	elseif name == "BeamCylinder" then
		f, d = kitLong(cf, size)
		d = Vector3.new(d.X * 1.33, d.Y, d.Z * 1.33)
	elseif self._shape == Enum.PartType.Cylinder then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	else
		f, d = cf, size
	end
	return f * CFrame.new(KitMeshKit.PivotLocal(name, d)), d
end

function KitPart.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = KIT_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return KitPart[k]
end

function KitPart:Put(cf, size)
	if size then
		rawset(self, "_size", size)
	end
	if cf then
		rawset(self, "_cf", cf)
	end
	local h = rawget(self, "_h")
	if not h then
		return
	end
	local pivot, meshSize = kitBox(self, self._cf, self._size)
	if meshSize ~= rawget(self, "_meshSize") then
		rawset(self, "_meshSize", meshSize)
		h:SetSize(meshSize)
	end
	h:PivotTo(pivot)
end

function KitPart:Release()
	local h = rawget(self, "_h")
	if h then
		rawset(self, "_h", nil)
		pcall(function()
			h:Release()
		end)
	end
end

function KitPart.__newindex(self, k, v)
	if k == "CFrame" then
		self:Put(v, nil)
	elseif k == "Size" then
		self:Put(nil, v)
	elseif k == "Color" then
		rawset(self, "_color", v)
		if self._h then
			self._h:SetColor(v)
		end
	elseif k == "Transparency" then
		rawset(self, "_t", v)
		if self._h then
			self._h:SetTransparency(v)
		end
	elseif k == "Material" then
		rawset(self, "_material", v)
		if self._h then
			self._h.Part.Material = v
		end
	else
		rawset(self, k, v)
	end
end

-- A stand-in for one spec, or nil when the spec stays a plain Part (the pool refuses, or kit = false).
local function kitPart(spec, poolId, outline)
	local name = kitChoose(spec)
	if not name or not Pool or not KitMeshKit then
		return nil
	end
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = PARK, _size = spec.size, _color = spec.color, _t = 1,
		_name = spec.name, _kit = name, _thin = spec.thin, _pivot = spec.pivot, _material = spec.material or Enum.Material.SmoothPlastic }
	if name == "none" then
		return setmetatable(base, KitPart)
	end
	local meshName = if name == "lens" then "SphereShell" else name
	local entry = KitMeshKit.Get(meshName)
	if not entry then
		return nil
	end
	local material = spec.material or Enum.Material.SmoothPlastic
	local brick = entry.kind == "brick"
	local ok, h = pcall(Pool.Acquire, meshName, {
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if brick and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if (not brick and material ~= Enum.Material.Neon) or (brick and material ~= Enum.Material.SmoothPlastic and material ~= Enum.Material.Plastic) then
		h.Part.Material = material
	end
	base._h = h
	return setmetatable(base, KitPart)
end

local function kitPrewarm()
	if Pool and Pool.Prewarm then
		task.spawn(function()
			pcall(Pool.Prewarm, { "SphereShell", "GlassPane", "BeamCylinder" }, 0)
		end)
	end
end

KitPart.Destroy = KitPart.Release

-- An F4 tiling texture on a plain construct part (GoldLeaf for the control cross's bars), following its colour and fade.
local G08_TEX = { GoldLeaf = { "rbxassetid://113186699228128", 4 }, StudTile = { "rbxassetid://87617840836162", 4 } }
local function g08Texture(p, name)
	local spec = G08_TEX[name]
	if not spec then
		return
	end
	for _, face in Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "G08Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = spec[2], spec[2]
		tx.Color3 = p.Color
		tx.Parent = p
	end
	local function sync()
		local want = 1 - (1 - p.Transparency) ^ 2
		for _, tx in p:GetChildren() do
			if tx:IsA("Texture") then
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(sync)
	sync()
end

-- S22 rules (soft-hero retrofit G08): Neon and translucent pieces take the light defaults above; solid cylinders
-- (weights, the pendulum bob, the clock's face and back, the watch case) are RimDiscs in their own material; solid
-- blocks (teeth, rims, posts, bezel, hands, legs) stay blocks under the F4 GoldLeaf texture (graphite: StudTile);
-- stone debris is BoulderAngular. Floor constructs keep their parts.
local S22_FLOOR = { CogPlate = true, TickRuler = true, StoppedField = true }
local function isBrass(c)
	return c == BRASS or c == BRASS_LIGHT or c == BRASS_DEEP
end
local function s22Kit(specs, name)
	for _, spec in specs do
		if spec.kit ~= nil then
			continue
		end
		if S22_FLOOR[name] then
			spec.kit = false
			continue
		end
		local shape = spec.shape or Enum.PartType.Block
		local light = spec.material == Enum.Material.Neon or (spec.alpha or 0) > 0
		if shape == Enum.PartType.Cylinder then
			spec.kit = "RimDisc"
		elseif light then
			spec.kit = nil -- the defaults
		elseif shape == Enum.PartType.Ball then
			spec.kit = "SphereShell"
		elseif spec.color == STONE then
			spec.kit = "BoulderAngular"
		else
			spec.kit = false
			spec.tex = if isBrass(spec.color) then "GoldLeaf" else "StudTile"
		end
	end
end

local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = PARK, alpha = -1, law11 = 0, baseAlpha = 0, cull = {} }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S22Construct"
	s22Kit(specs, name)
	kitSerial += 1
	self.kitPool = "S22kit" .. kitSerial
	for _, spec in specs do
		local kp = kitPart(spec, self.kitPool, outline)
		if kp then
			kp.Transparency = 1
			table.insert(self.parts, kp)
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
		if spec.tex then
			g08Texture(p, spec.tex)
		end
		table.insert(self.parts, p)
	end
	if outline then
		-- Dark palette outline shell on brick (law 5), one Highlight per construct (budget 12 per cast).
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = outline
		hl.OutlineTransparency = 0.15
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = model
		self.highlight = hl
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

-- Re-size one piece (studs at k = 1) without touching the others.
function Construct:Resize(i, size)
	local spec = self.specs[i]
	spec.size = size
	self.parts[i].Size = size * self.scale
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
	local plain, plainFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, frames[i])
		else
			p:Put(frames[i], nil)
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
	self.alpha = value
	local floors = self.partFloors
	local cull = self.cull
	for i, p in self.parts do
		local t = if cull[i] then 1 else math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0)
		if math.abs(p.Transparency - t) > 0.01 then
			p.Transparency = t
		end
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.15, value)
		self.highlight.Enabled = value < 0.95
	end
end

function Construct:SetLaw11(opacity)
	self.law11 = 1 - clamp01(opacity)
end

-- Glow 0..1 lerps every glow part toward the white-hot core.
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
	self.specs[i].color = color
	self.parts[i].Color = color
end

function Construct:Destroy()
	for _, p in self.parts do
		if typeof(p) ~= "Instance" then
			p:Release()
		end
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

local function construct(st, specs, scale, name, outline)
	local c = Construct.new(specs, scale, name, outline)
	table.insert(st.constructs, c)
	return c
end

-- Law 11 per part: any piece whose own column (at no lower than the floor) is inside a live warning keeps <= 35%
-- opacity; the whole construct follows the worst of its centre and the given point.
local function law11Construct(c, position)
	local floorY = c.floorY
	local centre = c.frame.Position
	local k = math.min(law11At(position or centre, floorY), law11At(centre, floorY))
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local f = 1 - law11At(p.Position, floorY)
		floors[i] = f
		any = any or f > 0
	end
	c.partFloors = if any then floors else nil
	c:SetLaw11(k)
	c:SetAlpha(c.baseAlpha)
end

-- ── Construct recipes ─────────────────────────────────────────────────────────────────────────────
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local NEON, PLASTIC, METAL = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Metal
local Z90 = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's X axis turned to Y (a disc lying flat)
local Y90 = CFrame.Angles(0, math.pi / 2, 0) -- a Cylinder's X axis turned to Z (a disc facing along Z)

local function spec(name, shape, size, cf, color, material, extra)
	local s = { name = name, shape = shape, size = size, cf = cf or CFrame.identity, color = color, material = material or PLASTIC }
	for key, value in extra or {} do
		s[key] = value
	end
	return s
end

-- A rod between two local points (a Block along its Z axis).
local function rodSpec(name, a, b, width, color, material, extra)
	local mid = (a + b) * 0.5
	local len = (b - a).Magnitude
	local cf = if len > 1e-3 then CFrame.lookAt(mid, b, if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else UP) else CFrame.new(mid)
	return spec(name, BLOCK, Vector3.new(width, width, math.max(0.05, len)), cf, color, material, extra)
end

-- Clock-face angle (clockwise from 12, as seen by the camera the face looks at) to the face's local XZ position. The
-- face lies in local XZ with its normal +Y; frames turn it to face the camera (12 o'clock = local +Z, 3 = local -X).
local function dialPoint(theta, radius, y)
	return Vector3.new(-math.sin(theta) * radius, y or 0, math.cos(theta) * radius)
end

-- A hand from the hub toward clock angle theta (block along local Z), length L, width w, thickness t, at height y.
local function handCF(theta, L, y)
	return CFrame.Angles(0, -theta, 0) * CFrame.new(0, y, L * 0.5)
end

-- ── The pocket watch (the hook): over the pet's back dial or the avatar's casting hand ─────────────
-- One watch per caster, handed from cast to cast. Its three lime segments show the stored seconds (charge.before,
-- then one per hit up to 3); the second hand ticks every quarter second; on the cast that spends, the lid snaps
-- open, the hands run backwards and the segments drain into the Slow.
local WATCH = {
	CASE = 1, FACE = 2, RIM = 3, HUB = 4, HOUR = 5, MINUTE = 6, SECOND = 7, LID = 8, BOW = 9, CROWN = 10,
	SEG1 = 11, -- 11..13
	TICK1 = 14, -- 14..25
}
local function watchSpecs()
	local s = {}
	s[WATCH.CASE] = spec("Case", CYL, Vector3.new(0.16, 1.0, 1.0), Z90, BRASS, METAL)
	s[WATCH.FACE] = spec("Face", CYL, Vector3.new(0.05, 0.88, 0.88), CFrame.new(0, 0.07, 0) * Z90, IVORY, PLASTIC)
	s[WATCH.RIM] = spec("Rim", CYL, Vector3.new(0.06, 1.06, 1.06), CFrame.new(0, 0.05, 0) * Z90, BRASS_LIGHT, METAL, { glow = true })
	s[WATCH.HUB] = spec("Hub", BALL, Vector3.one * 0.09, CFrame.new(0, 0.12, 0), BRASS, METAL)
	s[WATCH.HOUR] = spec("Hour", BLOCK, Vector3.new(0.06, 0.03, 0.22), handCF(0, 0.22, 0.11), GRAPHITE, PLASTIC)
	s[WATCH.MINUTE] = spec("Minute", BLOCK, Vector3.new(0.045, 0.03, 0.34), handCF(0, 0.34, 0.12), GRAPHITE, PLASTIC)
	s[WATCH.SECOND] = spec("Second", BLOCK, Vector3.new(0.025, 0.03, 0.4), handCF(0, 0.4, 0.13), LIME, NEON)
	s[WATCH.LID] = spec("Lid", CYL, Vector3.new(0.05, 1.02, 1.02), CFrame.new(0, 0.12, 0) * Z90, BRASS_LIGHT, METAL)
	s[WATCH.BOW] = spec("Bow", CYL, Vector3.new(0.05, 0.26, 0.26), CFrame.new(0, 0, 0.62) * Z90, BRASS, METAL)
	s[WATCH.CROWN] = spec("Crown", CYL, Vector3.new(0.1, 0.12, 0.12), CFrame.new(0, 0, 0.53) * CFrame.Angles(math.pi / 2, 0, 0) * Z90, BRASS, METAL)
	for i = 0, 2 do
		local theta = rad(150 + i * 30)
		s[WATCH.SEG1 + i] = spec("Second" .. (i + 1), BLOCK, Vector3.new(0.13, 0.04, 0.06),
			CFrame.new(dialPoint(theta, 0.25, 0.1)) * CFrame.Angles(0, -theta, 0), GRAPHITE, NEON)
	end
	for i = 0, 11 do
		local theta = i * TAU / 12
		local long = i % 3 == 0
		s[WATCH.TICK1 + i] = spec("Tick" .. i, BLOCK, Vector3.new(0.03, 0.03, if long then 0.09 else 0.05),
			CFrame.new(dialPoint(theta, 0.37, 0.1)) * CFrame.Angles(0, -theta, 0), GRAPHITE, PLASTIC)
	end
	return s
end

local watches = {} -- casterKey -> { watch, owner, stored, releasedAt, lid, spin }
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function watchSize(st)
	return if st.kind == "pet" then 2.8 else 2.1
end

local function watchFor(st)
	local key = casterKey(st)
	local w = watches[key]
	if w and w.watch.model then
		w.owner = st.castId
		w.releasedAt = nil
		return w
	end
	local watch = Construct.new(watchSpecs(), watchSize(st), "PocketWatch")
	w = { key = key, watch = watch, owner = st.castId, stored = 0, minute = 0 }
	watches[key] = w
	return w
end

function releaseWatch(st, linger)
	local w = watches[casterKey(st)]
	if w and w.owner == st.castId then
		w.releasedAt = serverNow() + (linger or 0.6)
	end
end

-- Watch frame: 2.4 studs above the cricket's back dial (CastOrigin, pet) or the casting hand (avatar), its face
-- turned toward the camera and tilted back a little so it reads from the follow camera.
local function watchFrame(st)
	local pos
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			pos = socket.WorldPosition + UP * 2.4
		end
	else
		local _, hand = avatarParts(st.userId)
		if hand then
			pos = hand.Position + UP * 2.4
		end
	end
	if not pos then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local toCam = if camera then unitFlat(camera.CFrame.Position - pos, -st.direction) else -st.direction
	return CFrame.lookAlong(pos, toCam) * rot(-74, 0, 0)
end

local function setHand(watch, index, theta, length, y)
	watch.specs[index].cf = handCF(theta, length, y)
end

-- Drives the watch for one cast: pops in at wind-up, ticks, shows the stored seconds, spends them on an empowered cast.
local function watchLayer(st)
	local w = watchFor(st)
	st.watch = w
	if st.charge and type(st.charge.before) == "number" then
		w.stored = math.clamp(st.charge.before, 0, 3)
	end
	local spendAt = st.releaseAt
	local spent = false
	local seenPulses = 0
	local flashUntil = 0
	addLayer(st, function(t)
		if w.owner ~= st.castId or not w.watch.model then
			return false
		end
		local watch = w.watch
		local frame = watchFrame(st)
		local pop = envelope(t, st.windupAt, st.tailUntil, 0.12, 0.25)
		local snap = if st.empowered then envelope(t, spendAt - 0.05, spendAt + 0.5, 0.05, 0.4) else 0
		watch:SetScale(watchSize(st) * (0.55 + 0.45 * pop + 0.35 * snap))
		-- Hits store seconds (the server's gain onHit); one segment lights per hit, up to three.
		if #st.pulses > seenPulses then
			for i = seenPulses + 1, #st.pulses do
				local n = #(st.pulses[i].targets or {})
				if n > 0 and not (st.empowered and t < spendAt + 0.4) then
					w.stored = math.min(3, w.stored + 1)
					flashUntil = t + 0.18
				end
			end
			seenPulses = #st.pulses
		end
		local stored = w.stored
		if st.empowered and t >= spendAt then
			-- The spend: the three seconds drain into the Slow over 0.4 s.
			stored = 3 * (1 - window(t, spendAt, spendAt + 0.4))
			if not spent then
				spent = true
				cue("BorrowTime", st)
				if frame then
					burst(st, "Energy", "RingPulse", { at = cameraFacing(frame.Position), size = 9, lifetime = 0.45, color = LIMETINT })
					speciesBurst(st, "TimeStar", { at = cameraFacing(frame.Position), size = 9, lifetime = 0.6, color = LIMETINT })
				end
			end
			if t > spendAt + 0.4 then
				w.stored = 0
			end
		end
		for i = 0, 2 do
			local lit = clamp01(stored - i)
			watch:SetColor(WATCH.SEG1 + i, GRAPHITE:Lerp(LIME, lit):Lerp(LIME_HOT, if t < flashUntil then 0.6 else 0))
		end
		-- Hands: the second hand ticks every quarter second; on the spend all three run backwards.
		local back = if st.empowered then smooth(window(t, spendAt, spendAt + 0.45)) else 0
		local sec = math.floor((t - st.windupAt) * 4) * (TAU / 60) * 2 - back * TAU * 2
		setHand(watch, WATCH.SECOND, sec, 0.4, 0.13)
		setHand(watch, WATCH.MINUTE, rad(60) - back * TAU, 0.34, 0.12)
		setHand(watch, WATCH.HOUR, rad(300) - back * TAU / 3, 0.22, 0.11)
		-- The lid stands open 100 degrees; the spend flicks it wide.
		local lid = rad(100 + 60 * snap)
		watch.specs[WATCH.LID].cf = CFrame.new(0.52, 0.12, 0) * CFrame.Angles(0, 0, lid) * CFrame.new(-0.52, 0, 0) * Z90
		if frame then
			watch:PivotTo(frame, true)
		end
		watch:SetGlow(math.max(snap, if t < flashUntil then 0.5 else 0))
		watch:SetAlpha(1 - pop)
		law11Construct(watch)
		stamp(st, "watch", pop)
		return t < st.tailUntil
	end)
end

-- ── Shared move pieces ───────────────────────────────────────────────────────────────────────────
-- Footprint part placed by the server for a kit part (parts carry their original index as `source` when repeated).
local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[(part and (part.source or part.index)) or 1]
	end
	return fp
end

local function partCentre(st, part)
	local fp = partFootprint(st, part)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin)
end

local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or LIME, outline = true, outlineColor = GRAPHITE, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.35))
		h:SetTransparency(fadeTo(math.clamp(k ^ 1.6, 0, 1), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A WaveFront sized so its floor front sits `r` studs from the pivot (MeshKit: front = 1.4377 x Z size; chord 2.98 x Z).
local function waveSize(r, height)
	local d = math.max(0.2, r / 1.4377)
	return Vector3.new(2.98 * d, height, d)
end

-- Hit sparks at the server's confirmed contacts (pulses), a few per pulse.
local function hitSparks(st, size)
	local seen = 0
	addLayer(st, function(t)
		for i = seen + 1, #st.pulses do
			local pulse = st.pulses[i]
			for j, hit in pulse.targets or {} do
				if j > 3 then
					break
				end
				local p = typeof(hit.position) == "Vector3" and hit.position or enemyPosition(hit.enemyId)
				if p then
					burst(st, "Energy", "EnergyImpact", { at = cameraFacing(p + UP * 1.5), size = size or 7, lifetime = 0.35, color = LIMETINT })
				end
			end
		end
		seen = #st.pulses
		return t < st.tailUntil
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- A ticking wave: a brass WaveFront (white core inside it) that advances in four ticks across the sweep, leaving a
-- lime after-image at each tick position that fades over a quarter second. Returns the layer function.
local function tickingWave(st, origin, dir, radius, height, t0, sweep, opts)
	opts = opts or {}
	local front = mesh(st, "WaveFront", { material = NEON, color = BRASS, outline = true, outlineColor = GRAPHITE, size = waveSize(1, height) })
	local core = mesh(st, "WaveFront", { material = NEON, color = CORE, outline = false, size = waveSize(1, height * 0.55) })
	local ghosts = {}
	local steps = 4
	for i = 1, steps do
		ghosts[i] = mesh(st, "WaveFront", { material = NEON, color = LIME, outline = false, transparency = 0.5, size = waveSize(1, height) })
	end
	local pivot = CFrame.lookAlong(origin, dir)
	local fadeEnd = t0 + sweep + 0.25
	return function(t)
		local law = warningOpacity(origin + dir * radius * 0.5)
		if t < t0 - 0.02 then
			hide(front)
			hide(core)
			for _, g in ghosts do
				hide(g)
			end
			return true
		end
		local k = window(t, t0 - 0.02, t0 + sweep)
		local stepK = math.max(1 / steps, ticked(k, steps)) -- the front jumps forward a tick at a time
		local r = radius * (0.22 + 0.78 * stepK)
		local fade = window(t, t0 + sweep, t0 + sweep + 0.14)
		if front then
			front:SetSize(waveSize(r, height * (0.75 + 0.25 * stepK)))
			front:PivotTo(pivot)
			front:SetTransparency(fadeTo(clamp01(fade), law))
		end
		if core then
			core:SetSize(waveSize(r * 0.96, height * 0.55))
			core:PivotTo(pivot)
			core:SetTransparency(fadeTo(clamp01(0.1 + fade * 1.2), law))
		end
		-- After-images: one at each tick position, born when the front leaves it, gone a quarter second later.
		for i, g in ghosts do
			local born = t0 - 0.02 + (i / steps) * sweep
			if t >= born and i < steps then
				local age = window(t, born, born + 0.25)
				local rr = radius * (0.22 + 0.78 * (i / steps))
				g:SetSize(waveSize(rr, height * (0.75 + 0.25 * i / steps)))
				g:PivotTo(pivot)
				g:SetTransparency(fadeTo(0.45 + 0.55 * age, law))
			else
				hide(g)
			end
		end
		stamp(st, opts.name or "wave", height * (1 - fade))
		if t > fadeEnd then
			free(st, front)
			free(st, core)
			for _, g in ghosts do
				free(st, g)
			end
			return false
		end
		return true
	end
end

-- The second-hand blade (M1 beat 2): an upright brass hand 10 tall from the caster across the fan, sweeping in four
-- ticks, an after-image hand left at each tick.
local function bladeSpecs(length, height)
	return {
		spec("Blade", BLOCK, Vector3.new(0.7, height, length), CFrame.new(0, height * 0.5, -length * 0.5), BRASS, NEON),
		spec("Edge", BLOCK, Vector3.new(0.9, 0.7, length * 1.02), CFrame.new(0, height + 0.2, -length * 0.5), LIME, NEON, { glow = true }),
		spec("Core", BLOCK, Vector3.new(0.3, height * 0.6, length * 0.9), CFrame.new(0, height * 0.55, -length * 0.5), CORE, NEON),
		spec("Weight", CYL, Vector3.new(0.9, 4.2, 4.2), CFrame.new(0, height * 0.45, 2.4) * Y90 * CFrame.Angles(0, 0, 0), BRASS_DEEP, METAL),
	}
end

-- M1 · Ridge scrape. Beat 1: the left foreleg scrapes and a ticking crescent wave 10 tall races over the fan. Beat 2:
-- the right foreleg scrapes and a second hand 10 tall sweeps the fan in ticks. Finisher: both hind legs scrape and a
-- bezel crescent 13 tall with twelve minute ticks on its crest races out (Push).
function Moves.M1(st)
	watchLayer(st)
	hitSparks(st, if st.finisher then 9 else 6)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero))
	local dir = st.direction
	local radius = (fp.radius or 24) * 0.97
	local part = st.parts[1] or { at = st.contactAt }
	local sweep = (part.sweep and part.sweep.duration) or 0.12
	local t0 = part.at or st.contactAt
	if st.finisher then
		addLayer(st, tickingWave(st, origin, dir, radius, 15, t0, sweep, { name = "bezelWave" }))
		-- The bezel: twelve minute ticks riding the crest, white at release.
		local tickSpecs = {}
		for i = 1, 12 do
			table.insert(tickSpecs, spec("MinuteTick" .. i, BLOCK, Vector3.new(0.7, 2.6, 0.7), CFrame.identity, if i % 3 == 0 then CORE else LIME, NEON, { glow = true }))
		end
		local ticks = construct(st, tickSpecs, 1, "BezelTicks")
		ticks.floorY = origin.Y
		ticks:SetAlpha(1)
		addLayer(st, function(t)
			local k = window(t, t0 - 0.02, t0 + sweep)
			local r = radius * (0.22 + 0.78 * math.max(0.25, ticked(k, 4)))
			local fade = window(t, t0 + sweep, t0 + sweep + 0.16)
			local frame = CFrame.lookAlong(origin, dir)
			for i = 1, 12 do
				local a = rad(-55 + (i - 1) * 10)
				local p = Vector3.new(math.sin(a) * r * 0.98, 15.4, -math.cos(a) * r * 1.02)
				ticks.specs[i].cf = CFrame.new(p) * CFrame.Angles(0, -a, 0)
			end
			ticks:PivotTo(frame, true)
			ticks:SetGlow(1 - window(t, t0, t0 + 0.2))
			ticks:SetAlpha(if t < t0 - 0.02 then 1 else fade)
			law11Construct(ticks)
			stamp(st, "bezelTicks", if t >= t0 - 0.02 then 1 - fade else 0)
			return t < t0 + sweep + 0.2
		end)
		addLayer(st, function(t)
			if t >= t0 and not st.finFlash then
				st.finFlash = true
				cue("ScrapeFinisher", st, origin)
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(origin + dir * 3 + UP * 3), size = 10, lifetime = 0.3, color = BRASSTINT })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin), size = 18, lifetime = 0.7, color = BRASSTINT })
				speciesBurst(st, "TimeStar", { at = cameraFacing(origin + dir * radius * 0.6 + UP * 7), size = 16, lifetime = 0.6, color = LIMETINT })
			end
			return t < t0 + 0.1
		end)
		st.perform = function(t, motion)
			local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.25)
			poseRoot(motion, Vector3.new(0, 0, -1.6), CFrame.new(0, 0.4 * load, 0.6 * strike) * rot(-8 * load + 10 * strike, 0, 0))
			pose(motion, "hindL", rot(40, 0, 0), load)
			pose(motion, "hindR", rot(40, 0, 0), load)
			pose(motion, "hindL", rot(-50, 0, -6), strike)
			pose(motion, "hindR", rot(-50, 0, 6), strike)
			pose(motion, "head", rot(-14, 0, 0), strike)
			pose(motion, "abdomen", rot(18, 0, 0), strike)
			pose(motion, "dial", rot(0, 90 * strike, 0), 1 - rec)
		end
		return
	end
	if beat == 2 then
		-- The second hand: sweeps from the right edge of the fan to the left in four ticks.
		local half = rad((fp.angle or 120) * 0.5) * 0.95
		local length = radius
		local hand = construct(st, bladeSpecs(length, 10), 1, "SecondHand", GRAPHITE)
		hand.floorY = origin.Y
		hand:SetAlpha(1)
		local ghosts = {}
		for i = 1, 4 do
			local g = construct(st, { spec("Ghost", BLOCK, Vector3.new(0.6, 10, length), CFrame.new(0, 5, -length * 0.5), LIME, NEON, { alpha = 0.45 }) }, 1, "HandGhost")
			g.floorY = origin.Y
			g:SetAlpha(1)
			ghosts[i] = g
		end
		local function angleAt(k)
			return -half + 2 * half * k -- right edge to left (positive yaw turns left)
		end
		addLayer(st, function(t)
			local start = t0 - 0.04
			local k = window(t, start, t0 + 0.1)
			local stepK = ticked(k, 4)
			local load = smooth(window(t, st.windupAt, start))
			local a = if t < start then -half - rad(18) * load else angleAt(stepK)
			local fade = window(t, t0 + 0.12, t0 + 0.32)
			hand:PivotTo(CFrame.new(origin) * CFrame.lookAlong(Vector3.zero, dir).Rotation * CFrame.Angles(0, a, 0), true)
			hand:SetGlow(envelope(t, start, t0 + 0.2, 0.03, 0.15))
			hand:SetAlpha(if t < st.windupAt + 0.04 then 1 else math.max(1 - window(t, st.windupAt, start), fade))
			law11Construct(hand)
			for i, g in ghosts do
				local born = start + (i / 4) * (t0 + 0.1 - start)
				if t >= born and i < 4 then
					local age = window(t, born, born + 0.25)
					g:PivotTo(CFrame.new(origin) * CFrame.lookAlong(Vector3.zero, dir).Rotation * CFrame.Angles(0, angleAt((i - 1) / 4), 0), true)
					g:SetAlpha(age)
					law11Construct(g)
				else
					g:SetAlpha(1)
				end
			end
			stamp(st, "secondHand", if t >= start then 10 * (1 - fade) else 0)
			if t >= t0 and not st.handFlash then
				st.handFlash = true
				cue("ScrapeTick", st, origin)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(origin + dir * 2 + UP * 2), size = 8, lifetime = 0.4, color = BRASSTINT })
			end
			return t < t0 + 0.36
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			pose(motion, "foreR", rot(40, 10, 0), load)
			pose(motion, "foreR", rot(-30, -40, 0), strike)
			pose(motion, "spine", rot(0, -12 * strike + 8 * load, 0), 1)
			pose(motion, "head", rot(-8, -20, 0), strike)
			pose(motion, "abdomen", rot(10, 18, 0), strike)
		end
		return
	end
	-- Beat 1: the ticking crescent.
	addLayer(st, tickingWave(st, origin, dir, radius, 12, t0, sweep, { name = "tickWave" }))
	addLayer(st, function(t)
		if t >= t0 and not st.waveFlash then
			st.waveFlash = true
			cue("ScrapeTick", st, origin)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(origin + dir * 2 + UP * 1.5), size = 8, lifetime = 0.4, color = BRASSTINT })
		end
		return t < t0 + 0.1
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
		pose(motion, "foreL", rot(40, -10, 0), load)
		pose(motion, "foreL", rot(-30, 40, 0), strike)
		pose(motion, "spine", rot(0, 12 * strike - 8 * load, 0), 1)
		pose(motion, "head", rot(-8, 20, 0), strike)
		pose(motion, "abdomen", rot(10, -18, 0), strike)
	end
end

-- ── E · Clockwork peal ───────────────────────────────────────────────────────────────────────────
-- Sixteen studded brass gear teeth 24 tall rise through the floor in a ring (radius 14) round the target, turn one
-- notch, then another, grinding (GearGrind at three teeth per notch, a brass ChimeRing at the hub). A brass pendulum
-- (rod 24, bob 7 across) hangs over the ring and swings one tick per notch (Tier 2 second set piece). A graphite cog
-- plate with a brass rim and spokes fills the disc on the first damaging frame (law 10).
local TEETH = 16
local TOOTH_H = 24
local GEAR_R = 14
local function gearSpecs()
	local s = {}
	local pitch = TAU / TEETH
	for i = 0, TEETH - 1 do
		local a = i * pitch
		local base = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -GEAR_R)
		table.insert(s, spec("Tooth" .. i, BLOCK, Vector3.new(3.6, TOOTH_H, 3.2), base * CFrame.new(0, TOOTH_H * 0.5, 0), BRASS, PLASTIC))
		table.insert(s, spec("ToothFace" .. i, BLOCK, Vector3.new(0.9, TOOTH_H - 2, 0.5), base * CFrame.new(0, TOOTH_H * 0.5 - 0.5, 1.75), LIME, NEON, { glow = true }))
		table.insert(s, spec("ToothCap" .. i, BLOCK, Vector3.new(3.8, 0.6, 3.4), base * CFrame.new(0, TOOTH_H + 0.3, 0), LIME, NEON, { glow = true }))
		table.insert(s, spec("StudA" .. i, CYL, Vector3.new(0.6, 1.2, 1.2), base * CFrame.new(-0.9, TOOTH_H + 0.8, 0) * Z90, BRASS_LIGHT, PLASTIC))
		table.insert(s, spec("StudB" .. i, CYL, Vector3.new(0.6, 1.2, 1.2), base * CFrame.new(0.9, TOOTH_H + 0.8, 0) * Z90, BRASS_LIGHT, PLASTIC))
		-- the rim band between teeth
		table.insert(s, spec("Rim" .. i, BLOCK, Vector3.new(5.7, 3.2, 3.8), CFrame.Angles(0, a + pitch * 0.5, 0) * CFrame.new(0, 1.6, -GEAR_R), BRASS_DEEP, PLASTIC))
	end
	return s
end

local function platePieces(radius)
	local s = {}
	table.insert(s, spec("CogPlate", CYL, Vector3.new(0.3, radius * 2, radius * 2), CFrame.new(0, 0.2, 0) * Z90, GRAPHITE, NEON, { alpha = 0.15 }))
	for i = 0, 23 do
		local a = i * TAU / 24
		table.insert(s, spec("PlateRim" .. i, BLOCK, Vector3.new(radius * TAU / 24 * 1.02, 0.5, 1.2), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.4, -(radius - 0.7)), BRASS, NEON, { glow = true }))
	end
	for i = 0, 7 do
		local a = i * TAU / 8
		table.insert(s, spec("Spoke" .. i, BLOCK, Vector3.new(1.4, 0.45, radius * 0.86), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.38, -radius * 0.45), BRASS_DEEP, PLASTIC))
	end
	table.insert(s, spec("PlateHub", CYL, Vector3.new(0.7, 6, 6), CFrame.new(0, 0.5, 0) * Z90, BRASS, METAL))
	return s
end

local function pendulumSpecs()
	return {
		spec("Pivot", BALL, Vector3.one * 2.2, CFrame.identity, BRASS_LIGHT, METAL),
		spec("Rod", BLOCK, Vector3.new(0.7, 24, 0.7), CFrame.new(0, -12, 0), BRASS, METAL, { kit = "BeamCylinder" }),
		spec("RodCore", BLOCK, Vector3.new(0.25, 22, 0.8), CFrame.new(0, -12, 0), LIME, NEON, { glow = true }),
		spec("Bob", CYL, Vector3.new(1.4, 7.2, 7.2), CFrame.new(0, -24, 0) * Y90, BRASS, METAL),
		spec("BobRim", CYL, Vector3.new(0.8, 8.2, 8.2), CFrame.new(0, -24, 0) * Y90, LIME, NEON, { glow = true }),
		spec("BobFace", CYL, Vector3.new(1.6, 4.4, 4.4), CFrame.new(0, -24, 0) * Y90, BRASS_LIGHT, METAL),
	}
end

function Moves.E(st)
	watchLayer(st)
	hitSparks(st, 8)
	local centre = floorBelow(partCentre(st, st.parts[1]))
	local dir, right = st.direction, rightOf(st.direction)
	local fp = partFootprint(st, st.parts[1]) or {}
	local radius = fp.radius or 22
	local riseAt = st.contactAt
	local notch1 = (st.parts[2] and st.parts[2].at) or (riseAt + 0.45)
	local notch2 = (st.parts[3] and st.parts[3].at) or (riseAt + 0.9)
	local fadeAt = st.tailUntil - 0.45
	local gear = construct(st, gearSpecs(), 1, "GearRing", GRAPHITE)
	gear.floorY = centre.Y
	gear:SetAlpha(1)
	local baseSpecs = {}
	for i, s in gear.specs do
		baseSpecs[i] = s.cf
	end
	local plate = construct(st, platePieces(radius * 0.98), 1, "CogPlate")
	plate.floorY = centre.Y
	plate:SetAlpha(1)
	local pendulum = construct(st, pendulumSpecs(), 1, "Pendulum", GRAPHITE)
	pendulum.floorY = centre.Y
	pendulum:SetAlpha(1)
	local pivotPos = centre + UP * 32.6 - dir * 2
	local notches = { riseAt, notch1, notch2 }
	local fired = {}
	local pitch = TAU / TEETH
	addLayer(st, function(t)
		-- Rise: each tooth climbs out of the floor in a quick sequence round the ring, full height at contact.
		local turn = 0
		for n = 2, 3 do
			local k = window(t, notches[n] - 0.08, notches[n] + 0.06)
			local over = math.sin(math.pi * clamp01(k)) * 0.18 * (1 - k) -- a small overshoot as the notch seats
			turn += pitch * (easeOut(k, 3) + over)
		end
		local grind = 0
		for n = 2, 3 do
			grind = math.max(grind, envelope(t, notches[n] - 0.06, notches[n] + 0.22, 0.04, 0.18))
		end
		for i = 0, TEETH - 1 do
			local delay = (i / TEETH) * 0.16
			local rise = easeOut(window(t, riseAt - 0.2 + delay, riseAt - 0.04 + delay * 0.5), 2.4)
			local sink = smooth(window(t, fadeAt, st.tailUntil))
			local dy = -TOOTH_H * (1 - rise) - TOOTH_H * 0.9 * sink
			for j = 1, 6 do
				local idx = i * 6 + j
				gear.specs[idx].cf = CFrame.new(0, dy, 0) * baseSpecs[idx]
			end
		end
		gear:PivotTo(CFrame.new(centre) * CFrame.lookAlong(Vector3.zero, dir).Rotation * CFrame.Angles(0, turn, 0), true)
		-- Law 8: no opaque tooth between the follow camera and the caster, none within 12 studs of the camera or 6 of
		-- the caster (S13 R precedent). A culled tooth hides all six of its pieces.
		local cam = Workspace.CurrentCamera
		local root = casterRoot(st)
		if cam then
			local camPos = cam.CFrame.Position
			local casterPos = (root and root.Position) or st.origin or centre
			local seg = casterPos - camPos
			local segLen2 = math.max(1e-3, seg:Dot(seg))
			for i = 0, TEETH - 1 do
				local p = gear.parts[i * 6 + 1].Position
				local q = p - camPos
				local along = math.clamp(q:Dot(seg) / segLen2, 0, 1)
				local off = flat(q - seg * along).Magnitude
				local cull = flat(q).Magnitude < 12 or flat(p - casterPos).Magnitude < 7 or (p - casterPos):Dot(dir) < 4 or (along > 0 and along < 1 and off < 8)
				for j = 1, 6 do
					gear.cull[i * 6 + j] = cull
				end
			end
		end
		gear:SetGlow(math.max(grind, envelope(t, riseAt - 0.05, riseAt + 0.3, 0.05, 0.25)))
		gear:SetAlpha(if t < riseAt - 0.22 then 1 else smooth(window(t, st.tailUntil - 0.15, st.tailUntil)))
		law11Construct(gear, centre)
		stamp(st, "gearTeeth", if t >= riseAt - 0.22 then TOOTH_H * (1 - smooth(window(t, fadeAt, st.tailUntil))) else 0)
		-- The cog plate: lands on the floor as the teeth break through and spins with them.
		local plateIn = easeOut(window(t, riseAt - 0.12, riseAt), 2)
		plate:SetScale(0.3 + 0.7 * plateIn)
		plate:PivotTo(CFrame.new(centre) * CFrame.Angles(0, turn, 0), true)
		plate:SetGlow(envelope(t, riseAt - 0.02, riseAt + 0.25, 0.02, 0.2))
		plate:SetAlpha(if t < riseAt - 0.12 then 1 else math.max(0, window(t, st.tailUntil - 0.5, st.tailUntil)))
		law11Construct(plate, centre)
		stamp(st, "cogPlate", plateIn)
		-- The pendulum: lowers in during the wind-up, swings a tick to each side per notch.
		local drop = easeOut(window(t, st.windupAt, riseAt - 0.1), 2)
		local swingTo = 0
		local last = 0
		for n = 1, 3 do
			if t >= notches[n] - 0.12 then
				last = n
			end
		end
		if last > 0 then
			local side = if last % 2 == 1 then 1 else -1
			local from = if last == 1 then 0 else -side
			local k = smooth(window(t, notches[last] - 0.12, notches[last] + 0.08))
			swingTo = (from + (side - from) * k) * rad(28)
		end
		local frame = CFrame.lookAlong(pivotPos + UP * 30 * (1 - drop), dir) * CFrame.Angles(0, 0, swingTo)
		pendulum:PivotTo(frame, true)
		pendulum:SetGlow(grind)
		pendulum:SetAlpha(if drop <= 0.01 then 1 else smooth(window(t, st.tailUntil - 0.3, st.tailUntil)))
		law11Construct(pendulum, centre)
		stamp(st, "pendulum", drop)
		-- Grinding and the peal at each notch (the rise counts as the first).
		for n = 1, 3 do
			if t >= notches[n] and not fired[n] then
				fired[n] = true
				cue(if n == 1 then "GearRise" else "GearNotch", st, centre)
				for _, a in { -50, 50, 180 } do
					local p = centre + (dir * math.cos(rad(a)) + right * math.sin(rad(a))) * GEAR_R
					if not speciesBurst(st, "GearGrind", { at = cameraFacing(p), size = 30, lifetime = 0.9, color = BRASSTINT }) then
						burst(st, "Energy", "SparkShower", { at = CFrame.new(p + UP * 10), size = 14, lifetime = 0.5, color = BRASSTINT })
					end
				end
				local hub = pivotPos + UP * 0
				if n == 1 then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 40, lifetime = 0.9, color = BRASSTINT })
					burst(st, "Impact", "BrickBurst", { at = CFrame.new(centre + dir * 6), size = 18, lifetime = 0.8, color = BRASSTINT })
				end
				if not reduced(st) or n == 1 then
					if not speciesBurst(st, "ChimeRing", { at = cameraFacing(hub - UP * 22), size = 46, lifetime = 1.1, color = if n == 1 then LIMETINT else BRASSTINT }) then
						burst(st, "Energy", "RingPulse", { at = cameraFacing(hub - UP * 22), size = 30, lifetime = 0.6, color = LIMETINT })
					end
				end
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, groundRing(st, centre, 4, radius, riseAt, riseAt + 0.45, BRASS, 0.6))
	addLayer(st, groundRing(st, centre, GEAR_R - 2, radius + 1, notch1, notch1 + 0.35, BRASS, 0.7))
	-- The cricket rears and stamps the rise, then nods each notch.
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.35)
		poseRoot(motion, Vector3.new(0, 0, 1.8), CFrame.new(0, 1.2 * load, 0) * rot(30 * load - 6 * strike, 0, 0))
		pose(motion, "foreL", rot(60, 0, 0), load)
		pose(motion, "foreR", rot(60, 0, 0), load)
		pose(motion, "foreL", rot(-24, 0, 0), strike)
		pose(motion, "foreR", rot(-24, 0, 0), strike)
		pose(motion, "midL", rot(30, 0, 0), load)
		pose(motion, "midR", rot(30, 0, 0), load)
		pose(motion, "hindL", rot(-20, 0, 0), load)
		pose(motion, "hindR", rot(-20, 0, 0), load)
		pose(motion, "head", rot(-20, 0, 0), load)
		local nod = envelope(t, notch1 - 0.06, notch1 + 0.16, 0.05, 0.1) + envelope(t, notch2 - 0.06, notch2 + 0.16, 0.05, 0.1)
		pose(motion, "head", rot(-16, 0, 0), nod)
		pose(motion, "dial", rot(0, -45 * (window(t, notch1 - 0.08, notch1 + 0.06) + window(t, notch2 - 0.08, notch2 + 0.06)), 0), 1 - rec * 0.5)
		pose(motion, "abdomen", rot(16, 0, 0), strike)
	end
end

-- ── F · Skipped beat ─────────────────────────────────────────────────────────────────────────────
-- One frame it is here, the next at the far end (the server Dash of 0.05 s). A lime frame tear and the cricket's
-- frozen after-image stay at the start; a graphite ruler with lime tick lines lies along the whole lane; a beat later
-- (contact) eight thin brass tick posts 12.5 tall pop along the lane from 18 studs out to its end, each with a white flash and a lime cap,
-- and the after-image shatters.
local function ghostOf(model)
	if not model then
		return nil
	end
	local ok, copy = pcall(function()
		local was = model.Archivable
		model.Archivable = true
		local c = model:Clone()
		model.Archivable = was
		return c
	end)
	if not ok or not copy then
		return nil
	end
	copy:SetAttribute("SpeciesId", nil)
	copy:SetAttribute("OwnerUserId", nil)
	copy.Name = "S22AfterImage"
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Material = NEON
			d.Color = LIME
			d.Transparency = if d.Transparency >= 0.99 then 1 else 0.45
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	copy.Parent = propParent()
	return copy
end

local POSTS = 8
local function postSpecs()
	local s = {}
	for i = 1, POSTS do
		table.insert(s, spec("Post" .. i, BLOCK, Vector3.new(1.0, 12.5, 1.0), CFrame.identity, BRASS, PLASTIC))
		table.insert(s, spec("PostCore" .. i, BLOCK, Vector3.new(0.35, 11, 0.35), CFrame.identity, CORE, NEON, { glow = true }))
		table.insert(s, spec("PostCap" .. i, BLOCK, Vector3.new(1.5, 0.7, 1.5), CFrame.identity, LIME, NEON, { glow = true }))
		table.insert(s, spec("PostStud" .. i, CYL, Vector3.new(0.5, 0.9, 0.9), CFrame.identity, BRASS_LIGHT, PLASTIC))
	end
	return s
end

local function rulerSpecs(width, length)
	local s = { spec("Ruler", BLOCK, Vector3.new(width * 0.96, 0.2, length * 0.98), CFrame.new(0, 0.15, -length * 0.49), GRAPHITE, NEON, { alpha = 1 }) } -- review r4: no fill under the camera; tick lines only
	local n = 10
	for i = 0, n do
		local z = -length * 0.98 * (i / n)
		local long = i % 5 == 0
		table.insert(s, spec("RulerTick" .. i, BLOCK, Vector3.new(if long then width * 0.9 else width * 0.55, 0.25, if long then 0.6 else 0.35), CFrame.new(0, 0.3, z), LIME, NEON, { glow = true }))
	end
	return s
end

function Moves.F(st)
	watchLayer(st)
	hitSparks(st, 8)
	local fp = st.footprint or {}
	local start = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero))
	local dir = st.direction
	local right = rightOf(dir)
	local length = fp.length or 70
	local width = fp.width or 20
	local hitAt = (st.parts[1] and st.parts[1].at) or st.contactAt
	local moveAt = (st.movement and st.movement.start) or st.releaseAt
	local landing = (st.movement and typeof(st.movement.to) == "Vector3") and floorBelow(st.movement.to) or (start + dir * 62)
	-- The ruler along the lane.
	local ruler = construct(st, rulerSpecs(width, length), 1, "TickRuler")
	ruler.floorY = start.Y
	ruler:SetAlpha(1)
	-- The posts, zigzagging across the lane centre.
	local posts = construct(st, postSpecs(), 1, "TickPosts", GRAPHITE)
	posts.floorY = start.Y
	posts:SetAlpha(1)
	local postAt = {}
	for i = 1, POSTS do
		local along = 18 + (i - 1) * (length - 22) / (POSTS - 1) -- thin after-image ticks from 18 studs down the lane (review: clear of the camera)
		local side = (if i % 2 == 0 then 1 else -1) * width * 0.18
		postAt[i] = { along = along, side = side, at = hitAt + (i - 1) * 0.022 }
	end
	-- The frame tear at the start (both casters) and the cricket's after-image (pet casts).
	local tear = construct(st, {
		spec("TearL", BLOCK, Vector3.new(0.5, 8, 0.5), CFrame.new(-2, 4, 0), LIME, NEON, { glow = true }),
		spec("TearR", BLOCK, Vector3.new(0.5, 8, 0.5), CFrame.new(2, 4, 0), LIME, NEON, { glow = true }),
		spec("TearTop", BLOCK, Vector3.new(4.5, 0.5, 0.5), CFrame.new(0, 8, 0), LIME, NEON, { glow = true }),
		spec("TearCore", BLOCK, Vector3.new(3.4, 7.4, 0.2), CFrame.new(0, 4, 0), CORE, NEON, { alpha = 0.35 }),
	}, 1, "FrameTear")
	tear.floorY = start.Y
	tear:SetAlpha(1)
	local ghost
	local fired = {}
	addLayer(st, function(t)
		local frame = CFrame.lookAlong(start, dir)
		-- Ruler: the ticks light one after another as the cricket jumps (release), flash white on the hit.
		local lay = easeOut(window(t, moveAt - 0.04, moveAt + 0.08), 2)
		ruler:PivotTo(frame, true)
		for i = 0, 10 do
			local spec_ = ruler.specs[2 + i]
			local lit = window(t, moveAt + i * 0.012, moveAt + i * 0.012 + 0.06)
			spec_.alpha = 1 - lit
		end
		ruler:SetGlow(envelope(t, hitAt - 0.02, hitAt + 0.25, 0.02, 0.2))
		ruler:SetAlpha(if lay <= 0.01 then 1 else smooth(window(t, st.tailUntil - 0.3, st.tailUntil)))
		law11Construct(ruler, start + dir * length * 0.5)
		stamp(st, "ruler", lay)
		-- Posts: pop up in sequence a beat after the jump, hold, sink.
		local tallest = 0
		for i, p in postAt do
			local up = easeOut(window(t, p.at - 0.03, p.at + 0.05), 2.2)
			local down = smooth(window(t, p.at + 0.22, p.at + 0.5))
			local h = 12.5 * up * (1 - 0.9 * down)
			tallest = math.max(tallest, h)
			local base = CFrame.new(Vector3.new(p.side, 0, -p.along))
			local y = h - 12.5 * 0.5
			posts.specs[(i - 1) * 4 + 1].cf = base * CFrame.new(0, y, 0)
			posts.specs[(i - 1) * 4 + 2].cf = base * CFrame.new(0, y + 0.3, -0.45)
			posts.specs[(i - 1) * 4 + 3].cf = base * CFrame.new(0, h + 0.35, 0)
			posts.specs[(i - 1) * 4 + 4].cf = base * CFrame.new(0, h + 0.9, 0) * Z90
			if t >= p.at and not fired[i] then
				fired[i] = true
				local world = start + dir * p.along + right * p.side
				if i == 1 then
					cue("SkippedBeatHit", st, world)
				end
				if i % 2 == 1 or not reduced(st) then
					if not speciesBurst(st, "TimeStar", { at = cameraFacing(world + UP * 10), size = 12, lifetime = 0.55, color = LIMETINT }) then
						burst(st, "Energy", "EnergyImpact", { at = cameraFacing(world + UP * 10), size = 9, lifetime = 0.4, color = LIMETINT })
					end
				end
				if i == 1 or i == POSTS then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(world), size = 14, lifetime = 0.6, color = BRASSTINT })
				end
			end
		end
		posts:PivotTo(frame, true)
		-- Review r4: after the jump the follow camera rides over the lane; posts and ruler ticks within 16 studs of it
		-- (or behind it) are culled so the strike reads ahead of the camera, not as walls beside it.
		local camera = Workspace.CurrentCamera
		if camera then
			local cp = camera.CFrame.Position
			local look = unitFlat(camera.CFrame.LookVector, dir)
			for i = 1, #posts.parts do
				local q = flat(posts.parts[i].Position - cp)
				posts.cull[i] = q.Magnitude < 16 or q:Dot(look) < 4
			end
			for i = 2, #ruler.parts do
				local q = flat(ruler.parts[i].Position - cp)
				ruler.cull[i] = q:Dot(look) < 6
			end
		end
		posts:SetGlow(envelope(t, hitAt - 0.02, hitAt + 0.3, 0.02, 0.25))
		posts:SetAlpha(if t < hitAt - 0.04 then 1 else smooth(window(t, hitAt + 0.5, hitAt + 0.6)))
		law11Construct(posts, start + dir * length * 0.5)
		stamp(st, "tickPosts", tallest)
		-- The tear and the after-image: born at the jump, hold through the beat, shatter on the hit.
		if t >= moveAt and not fired.ghost then
			fired.ghost = true
			cue("SkippedBeatJump", st, start)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(start + UP * 3), size = 9, lifetime = 0.3, color = LIMETINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(landing + UP * 3), size = 12, lifetime = 0.4, color = LIMETINT })
			if st.kind == "pet" then
				ghost = ghostOf(st.model or companionModel(st.userId))
				if ghost then
					table.insert(st.extra, ghost)
				end
			end
		end
		local tearK = envelope(t, moveAt - 0.02, hitAt + 0.2, 0.03, 0.18)
		tear:SetScale(0.6 + 0.4 * tearK + 0.3 * window(t, hitAt, hitAt + 0.2))
		tear:PivotTo(CFrame.lookAlong(start, -dir), true)
		tear:SetGlow(window(t, hitAt - 0.05, hitAt))
		tear:SetAlpha(1 - tearK)
		law11Construct(tear, start)
		stamp(st, "frameTear", tearK)
		if ghost then
			local shatter = window(t, hitAt, hitAt + 0.2)
			local law = warningOpacity(start)
			for _, d in ghost:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 0.99 then
					d.Transparency = fadeTo(0.45 + 0.55 * shatter, law)
				end
			end
			if shatter >= 1 then
				ghost:Destroy()
				ghost = nil
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, groundRing(st, landing, 2, 12, moveAt, moveAt + 0.35, LIME, 0.8))
	-- The cricket crouches on its hind legs, launches (the Dash carries it), and lands braced.
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.08, 0.3)
		poseRoot(motion, Vector3.new(0, 0, 1.6), CFrame.new(0, -0.6 * load + 0.5 * strike, 0) * rot(10 * load - 8 * strike, 0, 0))
		pose(motion, "hindL", rot(55, 0, 0), load)
		pose(motion, "hindR", rot(55, 0, 0), load)
		pose(motion, "hindL", rot(-60, 0, 0), strike)
		pose(motion, "hindR", rot(-60, 0, 0), strike)
		pose(motion, "foreL", rot(-30, 0, 0), strike)
		pose(motion, "foreR", rot(-30, 0, 0), strike)
		pose(motion, "head", rot(14, 0, 0), load)
		pose(motion, "abdomen", rot(-14, 0, 0), strike)
		pose(motion, "dial", rot(0, 120 * strike, 0), 1 - rec)
	end
end

-- ── R · Borrowed second ──────────────────────────────────────────────────────────────────────────
-- A watch-glass bubble 17 tall on the target, inside a brass bezel ring with twelve hour marks on the floor, a geodesic frame
-- of lime-edged ribs and sparse faceted panes (no translucent shell as the hero), dust hanging still inside
-- (StillDust), a graphite haze under it. It swells at release, holds 1.6 s, then thins to its field print (the hook's
-- Slow field) until the field ends. Ribs inside the camera's line to the caster and within 12 studs of the camera are
-- culled (no camera inside the bubble).
local DOME_MERIDIANS = 12
local DOME_LATS = { 0, 20, 40, 58, 74, 90 }
local function domeSpecs(R)
	local s = {}
	local function P(lat, lon)
		local c = math.cos(rad(lat))
		return Vector3.new(c * math.cos(lon) * R, math.sin(rad(lat)) * R, c * math.sin(lon) * R)
	end
	local ribs, panes = {}, {}
	for m = 0, DOME_MERIDIANS - 1 do
		local lon = m * TAU / DOME_MERIDIANS
		for j = 1, #DOME_LATS - 1 do
			local a, b = P(DOME_LATS[j], lon), P(DOME_LATS[j + 1], lon)
			table.insert(s, rodSpec("Rib", a, b, 0.55, LIME, NEON, { glow = true }))
			table.insert(ribs, #s)
		end
	end
	for j = 2, 4 do
		for m = 0, DOME_MERIDIANS - 1 do
			local lon0, lon1 = m * TAU / DOME_MERIDIANS, (m + 1) * TAU / DOME_MERIDIANS
			table.insert(s, rodSpec("Hoop", P(DOME_LATS[j], lon0), P(DOME_LATS[j], lon1), 0.45, BRASS_LIGHT, NEON, { glow = true }))
			table.insert(ribs, #s)
		end
	end
	-- Panes on alternate facets of the two lower bands: faceted pale-lime glass, secondary.
	for j = 1, 2 do
		for m = 0, DOME_MERIDIANS - 1, 2 do
			local lon0, lon1 = (m + (j - 1)) * TAU / DOME_MERIDIANS, (m + j) * TAU / DOME_MERIDIANS
			local A, B = P(DOME_LATS[j], lon0), P(DOME_LATS[j], lon1)
			local C, D = P(DOME_LATS[j + 1], lon1), P(DOME_LATS[j + 1], lon0)
			local centre = (A + B + C + D) / 4
			local x = (B - A).Unit
			local yv = (D - A) - x * (D - A):Dot(x)
			local y = yv.Unit
			local w = ((B - A).Magnitude + (C - D).Magnitude) * 0.46
			local h = yv.Magnitude * 0.92
			table.insert(s, spec("Pane", BLOCK, Vector3.new(w, h, 0.15), CFrame.fromMatrix(centre, x, y), LIME, NEON, { alpha = 0.78 }))
			table.insert(panes, #s)
		end
	end
	return s, ribs, panes
end

local function bezelSpecs(R)
	local s = {}
	for i = 0, 35 do
		local a = i * TAU / 36
		table.insert(s, spec("Bezel" .. i, BLOCK, Vector3.new(R * TAU / 36 * 1.04, 1.6, 2.2), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.8, -R), BRASS, PLASTIC))
	end
	for i = 0, 11 do
		local a = i * TAU / 12
		table.insert(s, spec("Hour" .. i, BLOCK, Vector3.new(if i % 3 == 0 then 1.6 else 1.0, 0.5, 4.2), CFrame.Angles(0, a, 0) * CFrame.new(0, 1.7, -(R - 2.6)), LIME, NEON, { glow = true }))
	end
	table.insert(s, spec("FieldPrint", CYL, Vector3.new(0.2, R * 2 - 1, R * 2 - 1), CFrame.new(0, 0.12, 0) * Z90, GRAPHITE, NEON, { alpha = 0.35 }))
	return s
end

function Moves.R(st)
	watchLayer(st)
	hitSparks(st, 8)
	local centre = floorBelow(partCentre(st, st.parts[1]))
	local fp = partFootprint(st, st.parts[1]) or {}
	local R = (fp.radius or 22)
	local domeR = R * 0.78 -- review (lead): reads as an object inside its bezel, 17 tall
	local formAt, holdUntil = st.contactAt, st.contactAt + 1.2
	local domeSpecList = domeSpecs(domeR)
	local dome = construct(st, domeSpecList, 1, "WatchGlass", GRAPHITE)
	dome.floorY = centre.Y
	dome:SetAlpha(1)
	local bezel = construct(st, bezelSpecs(R * 0.97), 1, "Bezel", GRAPHITE)
	bezel.floorY = centre.Y
	bezel:SetAlpha(1)
	local haze = mesh(st, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = GRAPHITE, outline = false, transparency = 0.7, size = Vector3.new(2 * domeR, domeR * 0.5, 2 * domeR) })
	local dust
	local fired = false
	addLayer(st, function(t)
		local swell = easeOut(window(t, st.releaseAt - 0.02, formAt + 0.12), 2.6)
		local thin = smooth(window(t, holdUntil, holdUntil + 0.6))
		local gone = smooth(window(t, st.tailUntil - 0.4, st.tailUntil))
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or st.origin or centre
		-- Near-arc cull: ribs on the camera's line to the caster, or within 12 studs of the camera.
		if camPos then
			local seg = casterPos - camPos
			local segLen = seg.Magnitude
			for i, p in dome.parts do
				local q = p.Position - camPos
				local along = if segLen > 1e-3 then math.clamp(q:Dot(seg) / (segLen * segLen), 0, 1) else 0
				local off = (q - seg * along).Magnitude
				local toCam = flat(camPos - centre)
				toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else -Vector3.zAxis
				local rel = p.Position - centre
				local nearLow = flat(rel):Dot(toCam) > domeR * 0.45 and rel.Y < domeR * 0.55
				dome.cull[i] = flat(q).Magnitude < 12 or (along > 0 and along < 1 and off < 7) or nearLow
			end
		end
		dome:SetScale(math.max(0.05, 0.35 + 0.65 * swell))
		dome:PivotTo(CFrame.new(centre) * CFrame.Angles(0, (t - formAt) * 0.25, 0), true)
		dome:SetGlow(envelope(t, formAt - 0.05, formAt + 0.35, 0.05, 0.3))
		dome:SetAlpha(if swell <= 0.01 then 1 else math.max(0.55 * thin, gone))
		law11Construct(dome, centre)
		stamp(st, "watchGlass", domeR * swell * (1 - thin * 0.6) * (1 - gone))
		bezel:PivotTo(CFrame.new(centre) * CFrame.Angles(0, -(t - formAt) * 0.4, 0), true)
		bezel:SetGlow(envelope(t, formAt - 0.03, formAt + 0.3, 0.03, 0.25))
		bezel:SetAlpha(if t < st.releaseAt - 0.08 then 1 else gone)
		law11Construct(bezel, centre)
		stamp(st, "bezel", 1 - gone)
		if haze then
			haze:SetSize(Vector3.new(2 * domeR, domeR * 0.42, 2 * domeR) * (0.4 + 0.6 * swell))
			haze:PivotTo(CFrame.new(centre))
			haze:SetTransparency(fadeTo(if t < formAt - 0.05 then 1 else 0.72 + 0.28 * math.max(thin, gone), warningOpacity(centre)))
		end
		if t >= formAt and not fired then
			fired = true
			cue("BorrowedSecond", st, centre)
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * domeR * 0.5) * CFrame.Angles(math.pi / 2, 0, 0), size = domeR * 2.2, lifetime = 0.6, color = LIMETINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 36, lifetime = 0.8, color = BRASSTINT })
			dust = speciesBurst(st, "StillDust", { at = cameraFacing(centre + UP * domeR * 0.45), size = domeR * 1.6, loopFor = holdUntil - formAt + 0.6, color = LIMETINT })
			if not dust then
				burst(st, "Energy", "EnergyMotes", { at = cameraFacing(centre + UP * domeR * 0.45), size = domeR * 1.4, lifetime = 1.6, color = LIMETINT })
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, groundRing(st, centre, 3, R, formAt, formAt + 0.4, LIME, 1.0))
	-- The cricket raises its forelegs and chirps; the back dial winds backward.
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.5)
		poseRoot(motion, Vector3.new(0, 0, 1.8), CFrame.new(0, 0.8 * load + 0.4 * strike, 0) * rot(22 * load + 12 * strike, 0, 0))
		pose(motion, "foreL", rot(50, 0, 20), load + strike)
		pose(motion, "foreR", rot(50, 0, -20), load + strike)
		pose(motion, "head", rot(24, 0, 0), strike)
		pose(motion, "jaw", rot(-18, 0, 0), strike)
		pose(motion, "dial", rot(0, -200 * window(t, st.windupAt, st.releaseAt + 0.3), 0), 1 - rec)
		pose(motion, "dialL", rot(0, 0, 25), strike)
		pose(motion, "dialR", rot(0, 0, -25), strike)
	end
end

-- ── Q · Midnight backlog ─────────────────────────────────────────────────────────────────────────
-- A brass clock face 50 across stands beyond the far edge of the field, leaning back so it reads whole from the follow
-- camera; it strikes (ChimeRing) at the end of the wind-up. The world stops: a graphite dial floor with brass hour marks
-- covers the field, frozen targets turn stone grey (Highlights), rain and debris hang in the air, and a lime second hand
-- ticks loudly on the clock. The cricket alone moves, hopping through the frozen field; each kick hangs a lime impact
-- star on its target and lights an hour on the clock. Twelve stars. It hops back to its start and chirps. Colour
-- returns from the centre outward and all twelve stars burst in the same frame (the server's twelve parts).
local CLOCK_D = 50 -- face diameter
local CLOCK_AHEAD = 92 -- studs from the caster to the clock's foot (beyond the field's far edge, standing shape)
local CLOCK_TILT = 32 -- degrees the face leans back from vertical (reads whole from the follow camera)
local HOP_TIME = 0.135
local HOP_START = 0.05 -- the Freeze verb names the targets at the stop; the first hop leaves a moment later
local RETURN_TIME = 0.22

local function clockSpecs()
	local s = {}
	local R = CLOCK_D * 0.5
	-- index 1: face (graphite), 2: back plate (brass rim)
	table.insert(s, spec("ClockFace", CYL, Vector3.new(1.0, CLOCK_D, CLOCK_D), CFrame.new(0, 0, 0) * Z90, GRAPHITE, PLASTIC))
	table.insert(s, spec("ClockBack", CYL, Vector3.new(1.6, CLOCK_D + 3.6, CLOCK_D + 3.6), CFrame.new(0, -0.8, 0) * Z90, BRASS_DEEP, METAL))
	for i = 0, 35 do
		local theta = i * TAU / 36
		table.insert(s, spec("Bezel" .. i, BLOCK, Vector3.new((R + 1.4) * TAU / 36 * 1.05, 1.8, 2.4), CFrame.new(dialPoint(theta, R + 0.6, 0.6)) * CFrame.Angles(0, -theta, 0), BRASS, METAL))
	end
	-- hour marks 39..50 (light lime one by one as stars are kicked)
	for i = 0, 11 do
		local theta = i * TAU / 12
		local long = i == 0
		table.insert(s, spec("HourMark" .. i, BLOCK, Vector3.new(if long then 2.6 else 1.6, 0.8, if long then 6.5 else 4.6), CFrame.new(dialPoint(theta, R - 4.4, 0.7)) * CFrame.Angles(0, -theta, 0), BRASS_LIGHT, NEON, { glow = true }))
	end
	-- minute dots 51..98
	for i = 0, 59 do
		if i % 5 ~= 0 then
			local theta = i * TAU / 60
			table.insert(s, spec("Minute" .. i, BLOCK, Vector3.new(0.5, 0.5, 1.4), CFrame.new(dialPoint(theta, R - 1.6, 0.6)) * CFrame.Angles(0, -theta, 0), BRASS, NEON))
		end
	end
	return s
end
local CLOCK_HOUR1 = 39
local CLOCK_HANDS = {}
local function clockWithHands()
	local s = clockSpecs()
	local R = CLOCK_D * 0.5
	CLOCK_HANDS.hour = #s + 1
	table.insert(s, spec("HourHand", BLOCK, Vector3.new(2.6, 0.8, R * 0.52), handCF(0, R * 0.52, 1.1), BRASS_LIGHT, METAL))
	CLOCK_HANDS.minute = #s + 1
	table.insert(s, spec("MinuteHand", BLOCK, Vector3.new(1.6, 0.8, R * 0.8), handCF(0, R * 0.8, 1.4), BRASS_LIGHT, METAL))
	CLOCK_HANDS.second = #s + 1
	table.insert(s, spec("SecondHand", BLOCK, Vector3.new(0.7, 0.8, R * 0.9), handCF(0, R * 0.9, 1.8), LIME, NEON, { glow = true }))
	CLOCK_HANDS.hub = #s + 1
	table.insert(s, spec("Hub", CYL, Vector3.new(1.6, 4, 4), CFrame.new(0, 1.6, 0) * Z90, BRASS, METAL))
	-- the stand: two legs from the bottom of the rim to the floor (local -Z is 6 o'clock)
	CLOCK_HANDS.legs = #s + 1
	for _, x in { -9, 9 } do
		table.insert(s, spec("Leg", BLOCK, Vector3.new(2.6, 2.6, 13), CFrame.new(x, -1.2, -R - 4.5), BRASS_DEEP, METAL))
	end
	return s
end

local function fieldSpecs(R)
	local s = {}
	table.insert(s, spec("StoppedFloor", CYL, Vector3.new(0.25, R * 2, R * 2), CFrame.new(0, 0.16, 0) * Z90, GRAPHITE, NEON, { alpha = 0.3 }))
	for i = 0, 11 do
		local a = i * TAU / 12
		table.insert(s, spec("FloorHour" .. i, BLOCK, Vector3.new(if i % 3 == 0 then 2.4 else 1.4, 0.3, 6.5), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.35, -(R - 4.2)), BRASS, NEON, { glow = true }))
	end
	for i = 0, 47 do
		local a = i * TAU / 48
		table.insert(s, spec("FloorRim" .. i, BLOCK, Vector3.new(R * TAU / 48 * 1.03, 0.3, 0.9), CFrame.Angles(0, a, 0) * CFrame.new(0, 0.32, -(R - 0.6)), LIME, NEON, { glow = true }))
	end
	return s
end

-- Twelve kick targets: the frozen enemies the server named (CastVerb Freeze, nearest first along a loop), cycling
-- when there are fewer than twelve; with none, the clock positions on the field.
local function starTargets(st, centre, R, dir)
	local right = rightOf(dir)
	local list = {}
	for _, target in st.freezeTargets do
		local p = enemyPosition(target.enemyId) or (typeof(target.from) == "Vector3" and target.from or nil)
		if p and flat(p - centre).Magnitude <= R + 2 then
			table.insert(list, { id = target.enemyId, pos = p })
		end
	end
	-- order them round the field like a clock (from 12 o'clock, clockwise from above)
	table.sort(list, function(a, b)
		local da, db = flat(a.pos - centre), flat(b.pos - centre)
		local aa = math.atan2(da:Dot(right), da:Dot(dir)) % TAU
		local ab = math.atan2(db:Dot(right), db:Dot(dir)) % TAU
		return aa < ab
	end)
	local out = {}
	for k = 1, 12 do
		if #list > 0 then
			local e = list[(k - 1) % #list + 1]
			local stack = math.floor((k - 1) / #list) -- stars stacked on one enemy ring round it
			local a = stack * 1.3
			local off = if stack > 0 then (dir * math.cos(a) + right * math.sin(a)) * 2.2 + UP * stack * 0.8 else Vector3.zero
			table.insert(out, { id = e.id, base = e.pos, offset = off })
		else
			local a = (k - 1) * TAU / 12
			local p = floorBelow(centre + (dir * math.cos(a) + right * math.sin(a)) * R * 0.6)
			table.insert(out, { base = p + UP * 2.5, offset = Vector3.zero })
		end
	end
	return out
end

local function starPosition(target)
	local p = (target.id and enemyPosition(target.id)) or target.base
	return p + UP * 2.2 + target.offset
end

function Moves.Q(st)
	watchLayer(st)
	local first = st.parts[1] or { at = st.contactAt, index = 1 }
	local fp = partFootprint(st, first) or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or partCentre(st, first))
	local R = fp.radius or 40
	local dir = st.direction
	local stopAt = first.at or st.contactAt
	local landAt = (st.parts[2] and st.parts[2].at) or (stopAt + 2.0)
	local strikeAt = st.releaseAt - 0.1
	local casterFloor = floorBelow(st.origin or (centre - dir * 20))
	local root = casterRoot(st)
	if root then
		casterFloor = floorBelow(root.Position)
	end
	-- The clock: its foot beyond the far edge, leaning back, facing the caster.
	local footPos = floorBelow(casterFloor + dir * CLOCK_AHEAD)
	if math.abs(footPos.Y - casterFloor.Y) > 12 then
		footPos = Vector3.new(footPos.X, casterFloor.Y, footPos.Z)
	end
	local half = CLOCK_D * 0.5
	-- Face frame: local +Y = the face normal (toward the caster, tilted up), local +Z = 12 o'clock (up the lean).
	local tilt = rad(CLOCK_TILT)
	local normal = (-dir * math.cos(tilt) + UP * math.sin(tilt)).Unit
	local twelve = (UP * math.cos(tilt) + dir * math.sin(tilt)).Unit
	local xAxis = normal:Cross(twelve) -- local X so that (X, Y=normal, Z=twelve) is right-handed
	local clockCentre = footPos + UP * 3.4 + twelve * (half + 2.6) + normal * 0.5
	local clockFrame = CFrame.fromMatrix(clockCentre, xAxis, normal, twelve)
	local clock = construct(st, clockWithHands(), 1, "MidnightClock", GRAPHITE)
	clock.floorY = footPos.Y
	clock:SetAlpha(1)
	-- The stopped field.
	local field = construct(st, fieldSpecs(R), 1, "StoppedField")
	field.floorY = centre.Y
	field:SetAlpha(1)
	-- Hanging rain and debris (Reduced keeps half the rain and no debris).
	local rainSpecs = {}
	local drops = if reduced(st) then 28 else 56
	local dropAt = {}
	for i = 1, drops do
		local a, r = hash(i * 3.1) * TAU, math.sqrt(hash(i * 7.7)) * R * 0.95
		local h = 3 + hash(i * 1.9) * 26
		dropAt[i] = Vector3.new(math.cos(a) * r, h, math.sin(a) * r)
		table.insert(rainSpecs, spec("Rain" .. i, BLOCK, Vector3.new(0.14, 2.8, 0.14), CFrame.new(dropAt[i]), Color3.fromRGB(214, 222, 228), NEON, { alpha = 0.25 }))
	end
	if not reduced(st) then
		for i = 1, 14 do
			local a, r = hash(i * 5.3) * TAU, math.sqrt(hash(i * 2.9)) * R * 0.8
			local p = Vector3.new(math.cos(a) * r, 2 + hash(i * 4.1) * 9, math.sin(a) * r)
			table.insert(rainSpecs, spec("Debris" .. i, BLOCK, Vector3.new(1.2, 0.8, 1.6) * (0.8 + hash(i) * 0.8), CFrame.new(p) * CFrame.Angles(hash(i * 2) * 3, hash(i * 3) * 3, hash(i * 4) * 3), STONE, PLASTIC))
		end
	end
	local air = construct(st, rainSpecs, 1, "HangingRain")
	air.floorY = centre.Y
	air:SetAlpha(1)
	local airBase = {}
	for i, s in air.specs do
		airBase[i] = s.cf
	end
	-- The star meshes and the hop trail.
	local stars, cores = {}, {}
	for k = 1, 12 do
		stars[k] = mesh(st, "StarBurst", { material = NEON, color = LIME, outline = true, outlineColor = GRAPHITE, size = Vector3.one * 3.6 })
		cores[k] = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.one * 2.2 })
	end
	local trailSpecs = {}
	for k = 1, 13 do
		table.insert(trailSpecs, spec("Hop" .. k, BLOCK, Vector3.new(0.6, 0.6, 1), CFrame.identity, LIME, NEON, { alpha = 0.3 }))
	end
	local trail = construct(st, trailSpecs, 1, "HopTrail")
	trail.floorY = centre.Y
	trail:SetAlpha(1)
	local returnFront = mesh(st, "RingTorus", { material = NEON, color = LIME, outline = true, outlineColor = GRAPHITE, size = Vector3.new(2, 0.2, 2) })
	local greyed = {} -- enemy id -> Highlight
	local targets = nil
	local hopModel = nil
	local hopFrom = nil
	local hopLift = 2.2
	local fired = {}
	local function hopPoint(k)
		-- k = 0: the start; 1..12: just short of each star's target, on the floor
		if k == 0 or not targets then
			return hopFrom or casterFloor
		end
		local tp = targets[k].base
		local prev = if k == 1 then (hopFrom or casterFloor) else targets[k - 1].base
		local back = unitFlat(prev - tp, -dir)
		return floorBelow(tp + back * 3.2)
	end
	local function hopTimes(k)
		if k <= 12 then
			return stopAt + HOP_START + (k - 1) * HOP_TIME, stopAt + HOP_START + k * HOP_TIME
		end
		local a = stopAt + HOP_START + 12 * HOP_TIME + 0.04
		return a, a + RETURN_TIME
	end
	addLayer(st, function(t)
		local cam = Workspace.CurrentCamera
		-- The clock rises out of the horizon over the wind-up, strikes, stands through the stop, cracks and sinks.
		local rise = easeOut(window(t, st.windupAt, strikeAt - 0.15), 2.2)
		local sink = smooth(window(t, landAt + 0.5, st.tailUntil))
		local dropBy = -CLOCK_D * 1.2 * (1 - rise) - CLOCK_D * 1.2 * sink
		local strike = envelope(t, strikeAt, strikeAt + 0.4, 0.02, 0.35)
		-- The second hand ticks every quarter second while time is stopped (loudly), races while it runs.
		local secAngle
		if t < stopAt then
			secAngle = (t - st.windupAt) * TAU * 1.2
		elseif t < landAt then
			secAngle = (stopAt - st.windupAt) * TAU * 1.2 + math.floor((t - stopAt) * 4) * TAU / 60
		else
			secAngle = (stopAt - st.windupAt) * TAU * 1.2 + (landAt - stopAt) * 4 * TAU / 60 + (t - landAt) * TAU * 3
		end
		clock.specs[CLOCK_HANDS.second].cf = handCF(secAngle, half * 0.9, 1.8)
		local midnight = smooth(window(t, st.windupAt, strikeAt))
		clock.specs[CLOCK_HANDS.minute].cf = handCF(rad(-90) * (1 - midnight), half * 0.8, 1.4)
		clock.specs[CLOCK_HANDS.hour].cf = handCF(rad(-30) * (1 - midnight), half * 0.52, 1.1)
		clock:PivotTo(CFrame.new(UP * dropBy) * clockFrame, true)
		clock:SetGlow(math.max(strike, envelope(t, landAt - 0.02, landAt + 0.3, 0.02, 0.28)))
		clock:SetAlpha(if rise <= 0.01 then 1 else sink * sink)
		law11Construct(clock, footPos)
		stamp(st, "clockFace", (CLOCK_D + 4) * rise * (1 - sink))
		if t >= strikeAt and not fired.strike then
			fired.strike = true
			cue("ClockStrike", st, clockCentre)
			if not speciesBurst(st, "ChimeRing", { at = CFrame.lookAt(clockCentre + normal * 3, clockCentre + normal * 10), size = CLOCK_D * 1.5, lifetime = 1.3, color = LIMETINT }) then
				burst(st, "Energy", "RingPulse", { at = CFrame.lookAt(clockCentre + normal * 3, clockCentre + normal * 10), size = CLOCK_D * 1.2, lifetime = 0.8, color = LIMETINT })
			end
		end
		-- The stopped field: greys from the centre outward to the edge at the stop; colour returns from the centre out.
		local grey = easeOut(window(t, stopAt - 0.25, stopAt), 2)
		local back = window(t, landAt, landAt + 0.32)
		field:SetScale(math.max(0.05, 0.15 + 0.85 * grey))
		field:PivotTo(CFrame.new(centre) * CFrame.lookAlong(Vector3.zero, dir).Rotation, true)
		field:SetGlow(envelope(t, landAt - 0.02, landAt + 0.3, 0.02, 0.28))
		field:SetAlpha(if grey <= 0.01 then 1 else smooth(back))
		law11Construct(field, centre)
		stamp(st, "stoppedField", grey * (1 - back))
		if returnFront then
			if t >= landAt and back < 1 then
				local r = 2 + (R - 2) * easeOut(back, 1.8)
				returnFront:SetSize(Vector3.new(2 * r, 1.2, 2 * r))
				returnFront:PivotTo(CFrame.new(centre + UP * 0.5))
				returnFront:SetTransparency(fadeTo(back ^ 2, warningOpacity(centre)))
			else
				hide(returnFront)
			end
		end
		-- Frozen targets turn stone grey.
		if t >= stopAt and not fired.grey then
			fired.grey = true
			local n = 0
			for _, target in st.freezeTargets do
				local model = enemyModel(target.enemyId)
				if model and n < 8 and not greyed[target.enemyId] then
					n += 1
					local hl = Instance.new("Highlight")
					hl.Name = "S22Stopped"
					hl.FillColor = STONE
					hl.FillTransparency = 0.2
					hl.OutlineColor = GRAPHITE
					hl.OutlineTransparency = 0.3
					hl.DepthMode = Enum.HighlightDepthMode.Occluded
					hl.Adornee = model
					hl.Parent = propParent()
					greyed[target.enemyId] = hl
					table.insert(st.extra, hl)
				end
			end
			cue("WorldStops", st, centre)
			if not reduced(st) then
				speciesBurst(st, "StillDust", { at = cameraFacing(centre + UP * 10), size = R * 1.6, loopFor = landAt - stopAt, color = LIMETINT })
			end
		end
		if t >= landAt and not fired.colour then
			fired.colour = true
			for id, hl in greyed do
				hl:Destroy()
				greyed[id] = nil
			end
		end
		-- Rain and debris hang in the air; at the landing they fall and vanish.
		local fall = window(t, landAt, landAt + 0.4)
		for i = 1, #air.specs do
			air.specs[i].cf = CFrame.new(0, -26 * fall * fall, 0) * airBase[i]
		end
		air:PivotTo(CFrame.new(centre), true)
		air:SetAlpha(if grey < 0.5 then 1 else fall)
		law11Construct(air, centre)
		stamp(st, "hangingRain", if grey >= 0.5 then 1 - fall else 0)
		-- The kicks: targets resolved at the stop (the Freeze verb has arrived by then).
		if t >= stopAt + HOP_START and not targets then
			targets = starTargets(st, centre, R, dir)
			hopModel = companionModel(st.userId)
			if hopModel and hopModel.PrimaryPart then
				hopFrom = floorBelow(hopModel.PrimaryPart.Position)
				hopLift = hopModel.PrimaryPart.Position.Y - hopFrom.Y
			end
			st.hop = { model = hopModel }
		end
		local brightest = 0
		for k = 1, 12 do
			local s, c = stars[k], cores[k]
			local _, kickAt = hopTimes(k)
			if targets and t >= kickAt then
				local p = starPosition(targets[k])
				local pop = easeOut(window(t, kickAt, kickAt + 0.08), 2)
				local burstK = window(t, landAt, landAt + 0.3)
				local scale = (0.4 + 0.6 * pop) * (1 + 2.2 * easeOut(burstK, 2))
				local law = warningOpacity(p)
				local spin = if t < landAt then 0 else (t - landAt) * 9
				if s then
					s:SetSize(Vector3.one * 3.6 * scale)
					s:PivotTo(cameraFacing(p) * CFrame.Angles(math.pi / 2, spin, 0))
					s:SetTransparency(fadeTo(burstK ^ 1.3, law))
				end
				if c then
					c:SetSize(Vector3.one * 2.2 * scale)
					c:PivotTo(cameraFacing(p - (if cam then (p - cam.CFrame.Position).Unit * 0.4 else Vector3.zero)) * CFrame.Angles(math.pi / 2, -spin, 0))
					c:SetTransparency(fadeTo(clamp01(burstK * 1.4), law))
				end
				brightest = math.max(brightest, 1 - burstK)
				if not fired["kick" .. k] then
					fired["kick" .. k] = true
					cue("Kick", st, p)
					if k % 3 == 1 then
						burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(p), size = 6, lifetime = 0.22, color = LIMETINT })
					end
					clock:SetColor(CLOCK_HOUR1 + ((k % 12)), LIME)
				end
				if t >= landAt and not fired["land" .. k] then
					fired["land" .. k] = true
					if k <= (if reduced(st) then 2 else 4) then
						if not speciesBurst(st, "TimeStar", { at = cameraFacing(p), size = 20, lifetime = 0.9, color = LIMETINT }) then
							burst(st, "Energy", "Starburst", { at = cameraFacing(p), size = 16, lifetime = 0.6, color = LIMETINT })
						end
					end
				end
			else
				hide(s)
				hide(c)
			end
		end
		stamp(st, "impactStars", brightest)
		if t >= landAt and not fired.land then
			fired.land = true
			cue("Backlog", st, centre)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = R * 2, lifetime = 0.8, color = LIMETINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = R * 1.8, lifetime = 1.0, color = BRASSTINT })
		end
		-- The hop trail: a lime streak from each hop's take-off to its landing, fading a quarter second after.
		for k = 1, 13 do
			local a, b = hopTimes(k)
			if targets and t >= a and t < b + 0.25 then
				local p0 = hopPoint(k - 1) + UP * 1.2
				local p1 = (if k <= 12 then hopPoint(k) else (hopFrom or casterFloor)) + UP * 1.2
				local reach = window(t, a, b)
				local tip = p0:Lerp(p1, reach)
				local len = math.max(0.2, (tip - p0).Magnitude)
				trail.specs[k].size = Vector3.new(0.6, 0.6, len)
				trail.parts[k].Size = trail.specs[k].size
				trail.specs[k].cf = CFrame.lookAt((p0 + tip) * 0.5 - centre, tip - centre + Vector3.new(0, 1e-3, 0))
				trail.specs[k].alpha = 0.3 + 0.7 * window(t, b, b + 0.25)
			else
				trail.specs[k].alpha = 1
				trail.specs[k].cf = CFrame.new(0, -500, 0)
			end
		end
		trail:PivotTo(CFrame.new(centre), true)
		trail:SetAlpha(0)
		law11Construct(trail, centre)
		if t >= hopTimes(13) and not fired.chirp then
			local _, back13 = hopTimes(13)
			if t >= back13 then
				fired.chirp = true
				cue("Chirp", st, hopFrom or casterFloor)
				burst(st, "Energy", "RingPulse", { at = cameraFacing((hopFrom or casterFloor) + UP * 3), size = 8, lifetime = 0.4, color = LIMETINT })
			end
		end
		return t < st.tailUntil
	end)
	-- The cricket: rears and stridulates through the wind-up (the clock rises), then (the casting pet, or the owner's
	-- S22 pet on an avatar cast) hops target to target through the stopped field, kicks with both hind legs at each, and
	-- hops back; it chirps as colour returns.
	st.performModel = function()
		return (st.hop and st.hop.model) or (if st.kind == "pet" then (st.model or companionModel(st.userId)) else companionModel(st.userId))
	end
	st.perform = function(t, motion, model)
		local load = smooth(window(t, st.windupAt, strikeAt))
		local strikeW = envelope(t, strikeAt - 0.05, stopAt + 0.1, 0.05, 0.1)
		if t < stopAt or not targets then
			poseRoot(motion, Vector3.new(0, 0, 1.8), CFrame.new(0, 1.0 * load, 0) * rot(26 * load, 0, 0))
			local saw = math.sin(t * 40) * load
			pose(motion, "hindL", rot(30 + 10 * saw, 0, 10), load)
			pose(motion, "hindR", rot(30 - 10 * saw, 0, -10), load)
			pose(motion, "head", rot(20, 0, 0), load)
			pose(motion, "jaw", rot(-20, 0, 0), strikeW)
			pose(motion, "dial", rot(0, 360 * load, 0), 1)
			return
		end
		-- Hops: which hop is running?
		local frameNow = model and model.PrimaryPart and model.PrimaryPart.CFrame
		if not frameNow then
			return
		end
		local pos, face, kick = nil, dir, 0
		for k = 1, 13 do
			local a, b = hopTimes(k)
			if t < a then
				pos = hopPoint(k - 1)
				break
			elseif t <= b then
				local p0 = hopPoint(k - 1)
				local p1 = if k <= 12 then hopPoint(k) else (hopFrom or casterFloor)
				local u = window(t, a, b)
				local arc = 4 * u * (1 - u) * math.min(5, 1.5 + (p1 - p0).Magnitude * 0.08)
				pos = p0:Lerp(p1, u) + UP * arc
				face = unitFlat(p1 - p0, dir)
				kick = envelope(u, 0.75, 1, 0.12, 0.2)
				break
			end
		end
		if not pos then
			-- back at the start: chirp
			pos = hopFrom or casterFloor
			local chirp = envelope(t, landAt - 0.12, landAt + 0.3, 0.05, 0.25)
			pose(motion, "head", rot(26, 0, 0), chirp)
			pose(motion, "jaw", rot(-24, 0, 0), chirp)
			pose(motion, "dialL", rot(0, 0, 30 * math.sin(t * 50)), chirp)
			pose(motion, "dialR", rot(0, 0, -30 * math.sin(t * 50)), chirp)
			if t > landAt + 0.4 then
				return
			end
		end
		local world = pos + UP * hopLift
		local localPos = frameNow:PointToObjectSpace(world)
		local localDir = frameNow:VectorToObjectSpace(face)
		poseRoot(motion, Vector3.zero, CFrame.new(localPos) * CFrame.lookAlong(Vector3.zero, localDir).Rotation)
		pose(motion, "hindL", rot(-70, 0, 0), kick)
		pose(motion, "hindR", rot(-70, 0, 0), kick)
		pose(motion, "hindL", rot(40, 0, 0), 1 - kick)
		pose(motion, "hindR", rot(40, 0, 0), 1 - kick)
		pose(motion, "foreL", rot(-30, 0, 0), 1)
		pose(motion, "foreR", rot(-30, 0, 0), 1)
		pose(motion, "abdomen", rot(-12, 0, 0), kick)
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
	local fn = Moves[st.slot]
	if fn then
		local ok, err = pcall(fn, st)
		if not ok then
			noteError(err)
			warn("[S22] " .. tostring(err))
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
	if kind == "CastVerb" then
		if payload.verb == "Freeze" then
			for _, target in payload.targets or {} do
				if target.enemyId ~= nil then
					table.insert(st.freezeTargets, target)
				end
			end
		end
	elseif kind == "CastPulse" then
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
S22.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S22.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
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
		if st.perform then
			local model
			if st.performModel then
				model = st.performModel()
			elseif st.kind == "pet" then
				model = st.model or companionModel(st.userId)
				st.model = model
			end
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion, model)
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
		S22.Stats.poseMicros += us
		S22.Stats.poseFrames += 1
		S22.Stats.poseMaxMicros = math.max(S22.Stats.poseMaxMicros, us)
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
	-- Watches: a watch not reclaimed by the next cast shrinks away.
	for key, w in watches do
		if S22.frozen then
			break
		elseif w.releasedAt and now > w.releasedAt then
			local k = window(now, w.releasedAt, w.releasedAt + 0.25)
			w.watch:SetAlpha(k)
			if k >= 1 then
				w.watch:Destroy()
				watches[key] = nil
			end
		elseif not w.releasedAt and not casts[w.owner] then
			w.releasedAt = now + 0.3
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S22.Start()
	if started then
		return
	end
	started = true
	S22.connections = {}
	RunService:BindToRenderStep("S22SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S22.stopped then
			return
		end
		S22.connections[#S22.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" },
			{ "Energy", "RingPulse" }, { "Energy", "EnergyMotes" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "BrickBurst" } }
		if Species then
			for _, effect in { "GearGrind", "TimeStar", "StillDust", "ChimeRing" } do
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

function S22.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local partsN = 0
		for _, c in st.constructs do
			partsN += #c.parts
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, constructs = #st.constructs, constructParts = partsN, charge = st.charge, empowered = st.empowered, freezeTargets = #st.freezeTargets })
	end
	local watchCount = 0
	for _ in watches do
		watchCount += 1
	end
	return { stats = stats, live = live, watches = watchCount, species = Species ~= nil, channels = CHANNEL }
end

-- Studio capture helper: wait for the next S22 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S22.WaitFreeze(slot, field, offset, kind, timeout)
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
		S22.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S22.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S22.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S22.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S22.Thaw()
	S22.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, watches) and require a fresh clone whose Source
-- the command bar has set. The Studio bridge is re-pointed at the new copy.
function S22.Stop()
	S22.stopped = true
	RunService:UnbindFromRenderStep("S22SpeciesLayers")
	for _, c in S22.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, w in watches do
		w.watch:Destroy()
		watches[key] = nil
	end
end

function S22.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S22.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S22StudioBridge")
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

-- Per-layer stage logs of the last 24 casts (seconds after windupAt), or one cast's log.
function S22.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe with explicit options (at = CFrame or Vector3).
function S22.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at
	opts.castId = opts.castId or "s22probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or LIMETINT
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and h.emitters and #h.emitters or nil }
end

-- Studio bench: re-pose cost of n S22 atlas bodies with a full cast pose (the re-pose is per S22 body only).
function S22.Bench(n, frames)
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
			local motion = {}
			poseRoot(motion, Vector3.new(0, 0, 1.8), CFrame.new(0, 0.8, 0) * rot(20, 0, 0))
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			for _, sd in { "L", "R" } do
				pose(motion, "fore" .. sd, rot(40, 0, 0), 1)
				pose(motion, "mid" .. sd, rot(20, 0, 0), 1)
				pose(motion, "hind" .. sd, rot(-40, 0, 0), 1)
			end
			pose(motion, "abdomen", rot(20, 10, 0), 1)
			pose(motion, "dial", rot(0, 90, 0), 1)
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

S22.Moves = Moves
S22.Construct = Construct
S22.Channel = CHANNEL

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S22StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S22StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S22[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S22.Start()

return S22
