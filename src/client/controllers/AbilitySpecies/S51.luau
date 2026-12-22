--!nonstrict
-- S51 Crownfang species layers for the pet ability overhaul (batch 3, claude-ability-s51-1201).
--
-- Kit: Shared.Pets.AbilityKits.S51 (roster-2 "S51 Crownfang": hypnosis and mind control, Tier 4, Heavy). Template:
-- S50 Sevenbell / S35 Luckdial (atlas body). This module draws what is specific to the species on top of the Cast
-- Director's shared spectacle stack: the spectral hood (cast geometry on the Head group for the pet, over the casting
-- hand for the avatar; one per caster, handed from cast to cast), the hero meshes (VfxMeshPool), the cast constructs
-- (the hood, the control cross, Z shapes: studded parts built here), the Niagara layers (AbilityFlipbookPlayer: shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S51CrownfangNiagara, library "Crownfang"), the charm and
-- sleep marks on enemies (the hook) and the cast performance of the AtlasPetRig cobra. The avatar's body belongs to the
-- universal cast clip (AvatarCastAnimator); S51 only holds its hood over that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S51". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on the cast clock.
-- The charm (server op "charm") arrives as a Mark CastVerb with charm = true and its strikes as CastPulse beat "charm"
-- (they outlive the cast: the charm marks are drawn by a per-enemy registry on server time, like S06's marks); a
-- break is a hit with weakPoint = true (op "markBonus"). Sleep (op "sleep") is read from the enemy's EnemyStatus.
-- Ownership in motion: the hood follows the caster socket every frame (the Head group's PortraitAim for the pet, above
-- the right hand for the avatar); the E cones leave from the hood's eye-spots and follow it; rings, the cross, the moon
-- and the Q hood are planted on the server's footprint parts.
-- Law 11: every construct and pooled mesh fades through GroundReaction.WarningFactor each frame.
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
--
-- Studio test entry: S51.Debug(), S51.LayerLog(), S51.WaitFreeze(), S51.Bench() through the S51StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S51 = {}

local KIT_ID = "S51"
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
local Species = nil -- the species bakes (S51CrownfangNiagara), registered as AbilityLibrary.Crownfang
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S51CrownfangNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Crownfang = lib.Crownfang or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 236, 250) -- kit core: white-hot, faintly rose
local VIOLET = Color3.fromRGB(186, 52, 170) -- kit saturated: red-violet amethyst
local VIOLET_HOT = Color3.fromRGB(240, 128, 226)
local DARK = Color3.fromRGB(38, 12, 44) -- kit dark: black-violet (alpha-blended haze, the hood's body, outline shells)
local GOLD = Color3.fromRGB(236, 184, 72) -- kit complement: royal gold
local GOLD_LIGHT = Color3.fromRGB(255, 226, 150)
local INK = Color3.fromRGB(24, 8, 30) -- the deepest hood shade (violet-black, not grey)
local TINT = { emissive = VIOLET, core = CORE, dark = DARK }
local GOLDTINT = { emissive = GOLD, core = CORE, dark = DARK }

-- Channel -> atlas group map (AtlasPetRig cobra: Body > Head > FaceJaw > Emitter, EmitterL/R; Tail). A rebuilt rig is
-- a map edit: every performance below is keyed by channel.
local CHANNEL = {
	spine = "Body",
	head = "Head",
	hood = "Head",
	jaw = "FaceJaw",
	fang = "Emitter",
	tail = "Tail",
}

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, charms = 0, breaks = 0, sleeps = 0, wakes = 0, strikes = 0 }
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

-- ── Audio envelope hooks (no sounds yet; S51/deliver/audio-cues.md lists the cues) ───────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S51.SetAudioHook(fn)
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
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows; the peak is the
-- largest amount (size x opacity, or 1 for a flash).
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not st.windupAt or not amount or amount <= 0 then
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

local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 12
	opts.cframe = opts.cframe or PARK
	-- The palette dark is a real alpha-blended layer (law 5): the pool only takes energy materials on energy meshes,
	-- so a SmoothPlastic haze is acquired at the default and its part set back to SmoothPlastic (the pool resets the
	-- material on its next acquire).
	local plastic = opts.material == Enum.Material.SmoothPlastic
	if plastic then
		opts.material = nil
	end
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	if plastic and h.Part then
		h.Part.Material = Enum.Material.SmoothPlastic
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
	-- A loop bake holds only as long as its particle lives: the player sets Lifetime from opts.lifetime (default:
	-- one loop), and loopFor only ends the handle. So a held loop needs lifetime = loopFor.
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

local beamHolder
local function attachment(position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S51BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	return a
end

local function beam(st, library, effect, a0, a1, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Beam, library, effect, a0, a1, opts)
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

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S51Props"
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

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S51BeamAnchors", "EchowingEnemies", "Enemies", "EnemyActors" } do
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

-- Enemy models by server id (the charm and sleep marks follow them): CollectionService tag "BatEnemy" with the
-- EnemyId attribute, as EnemyReaction finds them.
local CollectionService = game:GetService("CollectionService")
local enemyById = {}
local function enemyRoot(model)
	local root = model and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
	return if root and root:IsA("BasePart") then root else nil
end
local function enemyModel(id)
	local model = enemyById[id]
	if model and model.Parent and model:GetAttribute("EnemyId") == id then
		return model
	end
	for _, m in CollectionService:GetTagged("BatEnemy") do
		local eid = m:GetAttribute("EnemyId")
		if type(eid) == "string" then
			enemyById[eid] = m
		end
	end
	model = enemyById[id]
	return if model and model.Parent and enemyRoot(model) then model else nil
end

-- The top of an enemy's body (eyes and Zs sit above it).
local function enemyTop(model)
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if ok then
		return cf.Position + UP * (size.Y * 0.5)
	end
	local root = enemyRoot(model)
	return (if root then root.Position else Vector3.zero) + UP * 3
end

-- ── Cast performance: the AtlasPetRig body ───────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs
-- after it (Character + 2) and adds the species performance on top: every articulation group turns about its
-- own pivot, children follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X
-- right. Positive pitch raises the front of a group (nose up); positive yaw turns it left.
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

-- Pose accumulator: pose(motion, channel, cframe, weight) composes weighted rotations per channel's group.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNEL[channel] or channel
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- The cobra rears about its coils: the root pivot sits behind the body centre (model +Z is back).
local REAR_PIVOT = Vector3.new(0, 0, 2.4)

-- ── Cast performance: the avatar ───────────────────────────────────────────────────────────────
-- The universal avatar cast clip (AvatarCastAnimator, via CastDirector -> Pets.Pose) owns the player's body
-- (coordinator decision 29 Nov): S51 writes no avatar joints. The hood follows the avatar's casting hand while the
-- clip plays; S51 keeps its full pet-body performance.

local releaseHood -- forward: the hood holders are defined with the props
-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function partTimes(kit)
	local list = {}
	for i, part in kit.parts or {} do
		list[i] = part
	end
	return list
end

local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		constructs = {},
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
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	for _, c in st.constructs or {} do
		c:Destroy()
	end
	if st.onFinish then
		pcall(st.onFinish)
	end
	releaseHood(st, if st.slot == "M1" then 0.7 else 0.35)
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

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- A floor ring (RingTorus lying flat) expanding r0 -> r1 over [t0, t1].
local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or VIOLET, outline = true, outlineColor = DARK,
		size = Vector3.new(1, 0.104, 1) * 2 * r0 }, poolId)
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

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- A frame whose -Z looks along `normal` (a disc's face), for meshes whose face normal is their +Y axis.
local function faceAlong(position, normal)
	local n = if normal.Magnitude > 1e-3 then normal.Unit else -Vector3.zAxis
	local ref = if math.abs(n.Y) < 0.95 then UP else Vector3.xAxis
	-- +Y of the result points along n (the disc's face normal), X stays horizontal-ish.
	local x = ref:Cross(n)
	if x.Magnitude < 1e-3 then
		x = Vector3.xAxis
	end
	x = x.Unit
	local z = x:Cross(n).Unit
	return CFrame.fromMatrix(position, x, n, z)
end

-- ── Cast constructs: parts built per cast or per caster (the hood, the control cross, Z shapes) ──────────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (lerps to the core), alpha? (floor) }.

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
local G08_TEX = { GoldLeaf = { "rbxassetid://113186699228128", 4 } }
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

local Construct = {}
Construct.__index = Construct
local HOOD_KIT, HOOD_REF -- the hood as kit meshes (soft-hero retrofit G08), set below HOOD

function Construct.new(specs, scale, name, outline)
	if HOOD_KIT and specs == HOOD_REF then
		specs = HOOD_KIT
	end
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = PARK, alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S51Construct"
	kitSerial += 1
	self.kitPool = "S51kit" .. kitSerial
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
		-- Dark palette outline shell (law 5), one Highlight per construct (budget 12 per cast).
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
	if math.abs(value - self.alpha) < 0.02 and not self.partFloors then
		return
	end
	self.alpha = value
	local floors = self.partFloors
	for i, p in self.parts do
		p.Transparency = math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0)
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.15, value)
	end
end

-- Law 11: inside a live enemy warning a construct keeps at most 35% opacity.
function Construct:SetLaw11(opacity)
	local floor = 1 - clamp01(opacity)
	if math.abs(floor - (self.law11 or 0)) < 0.02 then
		return
	end
	self.law11 = floor
	self.alpha = -1
	self:SetAlpha(self.baseAlpha)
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
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	return c
end

-- Law 11 per part (B7): each part's column is tested at no lower than the floor, so a part reaching into a warning
-- fades even when the construct's centre is outside.
local function law11Construct(c, position)
	local centre = c.frame.Position
	local k = math.min(warningOpacity(position or centre), warningOpacity(centre))
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local f = 1 - warningOpacity(p.Position)
		floors[i] = f
		any = any or f > 0
	end
	local had = c.partFloors ~= nil
	c.partFloors = if any then floors else nil
	c:SetLaw11(k)
	if any or had then
		c.alpha = -1
		c:SetAlpha(c.baseAlpha)
	end
end

-- Law 11 for a pooled mesh: the lower of its centre's and its foot's warning factor.
local function law11At(position)
	return math.min(warningOpacity(position), warningOpacity(Vector3.new(position.X, position.Y - 6, position.Z)))
end

-- ── Construct recipes ─────────────────────────────────────────────────────────────────────────────
local CYL = Enum.PartType.Cylinder
local NEON, PLASTIC, METAL = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Metal
local Y90 = CFrame.Angles(0, math.pi / 2, 0)

-- The hood, 1 stud tall at k = 1 (scale it to the hood's height), bottom centre at the origin, a flat flare in the XY
-- plane facing -Z (the cobra's front). A black-violet body in twelve stepped rows, royal gold rims along both edges,
-- red-violet ribs fanned from the neck on both faces, and on the back (+Z, the side the follow camera sees) the
-- cobra's spectacle: two gold-rimmed eye-spots with red-violet cores.
local HOOD = {}
local HOOD_ROWS = 12
local function hoodWidth(y)
	return 0.22 + 0.74 * math.sin(math.pi * math.clamp(y, 0, 1) ^ 0.85) ^ 0.6
end
local HOOD_EYE = { Vector3.new(-0.24, 0.42, 0.045), Vector3.new(0.24, 0.42, 0.045) } -- back-face eye-spot centres
do
	for i = 0, HOOD_ROWS - 1 do
		local y = (i + 0.5) / HOOD_ROWS
		local w = hoodWidth(y)
		local h = 1 / HOOD_ROWS + 0.006
		table.insert(HOOD, { name = "HoodRow", size = Vector3.new(w, h, 0.05), cf = CFrame.new(0, y, 0), color = if i % 2 == 0 then DARK else INK, material = PLASTIC })
		for _, s in { -1, 1 } do
			table.insert(HOOD, { name = "HoodRim", size = Vector3.new(0.05, h, 0.08), cf = CFrame.new(s * w * 0.5, y, 0), color = GOLD, material = NEON, glow = true })
		end
	end
	-- Ribs: from the neck to the rim, both faces.
	local neck = Vector3.new(0, 0.08, 0)
	for _, target in { { -0.32, 0.86 }, { -0.42, 0.62 }, { -0.36, 0.34 }, { 0, 0.97 }, { 0.36, 0.34 }, { 0.42, 0.62 }, { 0.32, 0.86 } } do
		local tip = Vector3.new(target[1], target[2], 0)
		local mid = (neck + tip) / 2
		local length = (tip - neck).Magnitude
		for _, z in { -0.03, 0.03 } do
			local at = mid + Vector3.new(0, 0, z)
			table.insert(HOOD, { name = "HoodRib", size = Vector3.new(0.026, 0.026, length), cf = CFrame.lookAt(at, tip + Vector3.new(0, 0, z)), color = VIOLET, material = NEON, glow = true })
		end
	end
	-- The spectacle on the back face: gold ring, red-violet disc, white-hot centre (cylinders face +Z).
	for _, e in HOOD_EYE do
		local face = CFrame.new(e) * Y90
		table.insert(HOOD, { name = "EyeRim", shape = CYL, size = Vector3.new(0.02, 0.24, 0.24), cf = face, color = GOLD, material = NEON, glow = true })
		table.insert(HOOD, { name = "EyeDisc", shape = CYL, size = Vector3.new(0.03, 0.18, 0.18), cf = CFrame.new(e + Vector3.new(0, 0, 0.006)) * Y90, color = VIOLET, material = NEON, glow = true })
		table.insert(HOOD, { name = "EyeCore", shape = CYL, size = Vector3.new(0.04, 0.07, 0.07), cf = CFrame.new(e + Vector3.new(0, 0, 0.012)) * Y90, color = CORE, material = NEON })
	end
end

-- Soft-hero retrofit (G08): the hood is the F4 CobraHood (black-violet body) with its gold trim and violet glow inlays,
-- all pivoted at the hood's bottom centre, 1 tall at k = 1, front -Z, spectacle on the back: the frame HOOD uses.
HOOD_REF = HOOD
if KitMeshKit and KitMeshKit.Get("CobraHood") and KitMeshKit.Get("CobraHoodTrim") and KitMeshKit.Get("CobraHoodGlow") then
	HOOD_KIT = {
		{ name = "HoodBody", size = KitMeshKit.Get("CobraHood").nativeSize, cf = CFrame.new(), color = DARK, material = PLASTIC, kit = "CobraHood", pivot = true },
		{ name = "HoodTrim", size = KitMeshKit.SizeFor("CobraHoodTrim", 1.00743), cf = CFrame.new(), color = GOLD, material = NEON, glow = true, kit = "CobraHoodTrim", pivot = true },
		{ name = "HoodGlow", size = KitMeshKit.SizeFor("CobraHoodGlow", 0.82034), cf = CFrame.new(), color = VIOLET, material = NEON, glow = true, kit = "CobraHoodGlow", pivot = true },
	}
end

-- The puppeteer's control cross, 1 stud across at k = 1: two crossed gold bars with hooked ends and a crown of points
-- at the centre, hung flat (XZ plane), strings drop from the four hooks.
local CROSS = {}
local CROSS_HOOKS = { Vector3.new(0.5, -0.05, 0), Vector3.new(-0.5, -0.05, 0), Vector3.new(0, -0.05, 0.5), Vector3.new(0, -0.05, -0.5) }
do
	table.insert(CROSS, { name = "BarX", size = Vector3.new(1, 0.07, 0.07), cf = CFrame.new(), color = GOLD, material = METAL, glow = true, kit = false, tex = "GoldLeaf" })
	table.insert(CROSS, { name = "BarZ", size = Vector3.new(0.07, 0.07, 1), cf = CFrame.new(), color = GOLD, material = METAL, glow = true, kit = false, tex = "GoldLeaf" })
	for _, h in CROSS_HOOKS do
		table.insert(CROSS, { name = "Hook", size = Vector3.new(0.09, 0.12, 0.09), cf = CFrame.new(h), color = GOLD_LIGHT, material = NEON, glow = true, kit = "SphereShell" })
	end
	table.insert(CROSS, { name = "Hub", shape = CYL, size = Vector3.new(0.1, 0.22, 0.22), cf = CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.pi / 2), color = DARK, material = PLASTIC, kit = "RimDisc" })
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5
		table.insert(CROSS, { name = "CrownPoint", size = Vector3.new(0.04, 0.16, 0.04), cf = CFrame.new(math.cos(a) * 0.09, 0.12, math.sin(a) * 0.09) * CFrame.Angles(0, -a, rad(14)), color = GOLD_LIGHT, material = NEON, glow = true, kit = "SpikeSingle" })
	end
	table.insert(CROSS, { name = "Jewel", shape = Enum.PartType.Ball, size = Vector3.one * 0.08, cf = CFrame.new(0, 0.12, 0), color = VIOLET, material = NEON, glow = true })
end

-- A Z, 1 stud tall at k = 1, in the XY plane (faces -Z; posed facing the camera): three red-violet neon strokes with a
-- black-violet backing so it reads on any floor.
local ZED = {
	{ name = "ZTop", size = Vector3.new(0.7, 0.14, 0.06), cf = CFrame.new(0, 0.43, 0), color = VIOLET_HOT, material = NEON, glow = true },
	{ name = "ZDiag", size = Vector3.new(0.14, 0.95, 0.06), cf = CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, rad(-38)), color = VIOLET_HOT, material = NEON, glow = true },
	{ name = "ZBottom", size = Vector3.new(0.7, 0.14, 0.06), cf = CFrame.new(0, -0.43, 0), color = VIOLET_HOT, material = NEON, glow = true },
	{ name = "ZBack", size = Vector3.new(0.86, 1.04, 0.03), cf = CFrame.new(0, 0, 0.05), color = DARK, material = PLASTIC, alpha = 0.35 },
}

-- ── The hood: one per caster, handed from cast to cast ───────────────────────────────────────────────
-- Pet: cast geometry on the Head group, a spectral flare behind the head (bottom at the neck, under PortraitAim),
-- facing the cobra's front, so the follow camera sees its back and the spectacle. Avatar: over the casting hand,
-- facing the aim. Height: pet 5.2 at rest, avatar 3.4; a move's flare scales it (E 2.3x).
local HOOD_PET, HOOD_AVATAR = 5.2, 3.4
local hoods = {} -- casterKey -> { hood, owner, releasedAt, flare }
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function hoodFor(st)
	local key = casterKey(st)
	local d = hoods[key]
	if d and d.hood.model then
		d.owner = st.castId
		d.releasedAt = nil
		return d
	end
	local hood = Construct.new(HOOD, if st.kind == "pet" then HOOD_PET else HOOD_AVATAR, "CrownHood")
	hood:SetAlpha(1)
	d = { key = key, hood = hood, owner = st.castId, flare = 0 }
	hoods[key] = d
	return d
end

function releaseHood(st, linger)
	local d = hoods[casterKey(st)]
	if d and d.owner == st.castId then
		d.releasedAt = serverNow() + (linger or 0.6)
	end
end

-- The hood's base frame (bottom centre, -Z = facing) and its base height for a caster, or nil.
local function hoodBase(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		if not model or not model.PrimaryPart then
			return nil
		end
		local look = unitFlat(model.PrimaryPart.CFrame.LookVector, st.direction)
		local eye = findAttachment(model, "PortraitAim")
		local at = if eye then eye.WorldPosition else model.PrimaryPart.Position + UP * 4
		-- Behind the eyes, its spectacle at eye height: the bottom sits 0.42 of the hood below the eye line.
		return CFrame.lookAlong(at - look * 0.9 - UP * (HOOD_PET * 0.42), look), HOOD_PET
	end
	local _, hand, root = avatarParts(st.userId)
	if not hand then
		return nil
	end
	local look = st.direction
	if root then
		look = unitFlat(st.direction, unitFlat(root.CFrame.LookVector))
	end
	return CFrame.lookAlong(hand.Position + UP * 0.9, look), HOOD_AVATAR
end

-- Drives the hood for one cast: it rises with the wind-up, flares to `flare` x at release (held `hold` s), settles.
local function hoodLayer(st, flare, hold)
	local d = hoodFor(st)
	st.hood = d
	flare = flare or 1.3
	hold = hold or 0.2
	addLayer(st, function(t)
		if d.owner ~= st.castId or not d.hood.model then
			return false
		end
		local base, height = hoodBase(st)
		local pop = envelope(t, st.windupAt, st.tailUntil, 0.1, 0.25)
		local flareW = envelope(t, st.releaseAt - 0.12, st.contactAt + hold, 0.1, 0.3)
		local k = height and height * (0.55 + 0.45 * pop) * (1 + (flare - 1) * flareW) or 1
		d.flare = flareW
		d.height = k
		d.hood:SetScale(k)
		if base then
			-- A slow sway while it is up (the hypnotic carriage), a lean back as it flares.
			local sway = math.sin(t * 3.1) * 0.06 * (1 - flareW)
			d.frame = base * CFrame.Angles(rad(-8 * flareW), 0, sway)
			d.hood:PivotTo(d.frame)
		end
		d.hood:SetGlow(0.15 + 0.6 * flareW)
		d.hood:SetAlpha(1 - pop)
		law11Construct(d.hood)
		stamp(st, "hood", k * pop)
		return t < st.tailUntil
	end)
	return d
end

-- World position of a hood eye-spot (side -1 left, 1 right) on the caster's hood, or nil.
local function hoodEye(st, side)
	local d = st.hood
	if not d or not d.frame or not d.hood.model then
		return nil
	end
	local e = HOOD_EYE[if side < 0 then 1 else 2]
	return d.hood:Point(Vector3.new(e.X, e.Y, -0.06))
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}
local LIB = "Crownfang" -- species Niagara library (S51CrownfangNiagara, registered at module start)

local function speciesBurst(st, effect, opts, poolId)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts, poolId)
end

-- Footprint part placed by the server for a kit part (parts carry their original index as `source` when repeated).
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

local function partCentre(st, part)
	local fp = partFootprint(st, part)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin or Vector3.zero)
end

local function partAt(st, index)
	for _, part in st.parts do
		if part.index == index then
			return part.at
		end
	end
	return st.contactAt
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- The point a move leaves from: the front of the hood between its eye-spots, or above the casting hand.
local function hoodFront(st)
	local l, r = hoodEye(st, -1), hoodEye(st, 1)
	if l and r then
		return (l + r) / 2
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 3 else (st.origin or Vector3.zero) + UP * 3
end

local function toCamera(position, fallback)
	local camera = Workspace.CurrentCamera
	if not camera then
		return fallback or Vector3.zAxis
	end
	local d = camera.CFrame.Position - position
	return if d.Magnitude > 1e-3 then d.Unit else (fallback or Vector3.zAxis)
end

-- A spiral ring hero (M1): a red-violet SpiralDisc with a white-hot inner spiral, a royal gold rim and a black-violet
-- backing disc behind it (the palette's dark, alpha blended). d = diameter in studs.
local function ringHero(st, d)
	local r = { d = d }
	if st.quality == "Full" then
		r.haze = mesh(st, "SpiralDisc", { material = PLASTIC, color = DARK, outline = false, transparency = 0.4, size = Vector3.new(d * 1.2, d * 0.045, d * 1.2) })
	end
	r.disc = mesh(st, "SpiralDisc", { material = NEON, color = VIOLET, outline = true, outlineColor = DARK, size = Vector3.new(d, d * 0.045, d) })
	r.core = mesh(st, "SpiralDisc", { material = NEON, color = CORE, outline = false, size = Vector3.new(d * 0.45, d * 0.045, d * 0.45) })
	r.rim = mesh(st, "RingTorus", { material = NEON, color = GOLD, outline = true, outlineColor = DARK, size = Vector3.new(d * 1.08, d * 0.09, d * 1.08) })
	r.lip = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = false, size = Vector3.new(d * 0.98, d * 0.06, d * 0.98) })
	return r
end

-- Pose a ring hero at `pos`, face along `normal` (toward the viewer), turned `spin` radians, at scale k and opacity.
local function placeRing(st, r, pos, normal, spin, k, alpha)
	local law = law11At(pos)
	local f = faceAlong(pos, normal) * CFrame.Angles(0, spin, 0)
	local d = r.d * k
	local n = normal.Unit
	if r.haze then
		r.haze:SetSize(Vector3.new(d * 1.2, d * 0.045, d * 1.2))
		r.haze:PivotTo(f - n * 0.5)
		r.haze:SetTransparency(fadeTo(clamp01(0.4 + 0.6 * alpha), law))
	end
	if r.disc then
		r.disc:SetSize(Vector3.new(d, d * 0.045, d))
		r.disc:PivotTo(f)
		r.disc:SetTransparency(fadeTo(alpha, law))
	end
	if r.core then
		r.core:SetSize(Vector3.new(d * 0.55, d * 0.045, d * 0.55))
		r.core:PivotTo((f + n * 0.12) * CFrame.Angles(0, -spin * 0.6, 0))
		r.core:SetTransparency(fadeTo(clamp01(alpha * 1.2), law))
	end
	if r.lip then
		-- The white-hot inner lip: the ring's leading edge.
		r.lip:SetSize(Vector3.new(d * 0.98, d * 0.06, d * 0.98))
		r.lip:PivotTo(f + n * 0.08)
		r.lip:SetTransparency(fadeTo(alpha, law))
	end
	if r.rim then
		r.rim:SetSize(Vector3.new(d * 1.08, d * 0.09, d * 1.08))
		r.rim:PivotTo(f)
		r.rim:SetTransparency(fadeTo(alpha, law))
	end
end

local function hideRing(r)
	hide(r.haze)
	hide(r.disc)
	hide(r.core)
	hide(r.rim)
	hide(r.lip)
end

local function freeRing(st, r)
	free(st, r.haze)
	free(st, r.disc)
	free(st, r.core)
	free(st, r.rim)
	free(st, r.lip)
end

-- One spiral ring: it drifts from the hood (sampled through the wind-up) to `to` between t0 and t1, turning, then
-- bursts at t1: the ring swells and fades, a SpiralBurst bake and a floor ring mark the contact.
local function driftRing(st, d, to, t0, t1, label, normalFn)
	local r = ringHero(st, d)
	local from
	local burstDone = false
	local floorAt = floorBelow(to)
	local target = Vector3.new(to.X, floorAt.Y + d * 0.5 + 0.6, to.Z)
	return function(t)
		if t < t0 then
			from = hoodFront(st) + st.direction * 3
			hideRing(r)
			return true
		end
		from = from or (hoodFront(st) + st.direction * 3)
		local k = window(t, t0, t1)
		local e = easeOut(k, 1.8)
		local pos = from:Lerp(target, e) + UP * (1.2 * math.sin(k * math.pi))
		local normal = if normalFn then normalFn(pos) else toCamera(pos, -st.direction)
		local spin = t * 7
		if t < t1 then
			placeRing(st, r, pos, normal, spin, 0.25 + 0.75 * easeOut(k, 2.2), 0.05)
			stamp(st, label, d * (0.45 + 0.55 * k))
			return true
		end
		if not burstDone then
			burstDone = true
			cue("RingBurst", st, target)
			speciesBurst(st, "SpiralBurst", { at = cameraFacing(target), size = d * 2.6, lifetime = 0.6 })
			burst(st, "Energy", "RingPulse", { at = cameraFacing(target), size = d * 1.6, lifetime = 0.4 })
			addLayer(st, groundRing(st, floorAt, d * 0.3, d * 1.1, t1, t1 + 0.35, VIOLET, 0.7))
		end
		local b = window(t, t1, t1 + 0.28)
		placeRing(st, r, target, normal, spin, 1 + 0.45 * easeOut(b, 2), clamp01(b ^ 1.3))
		stamp(st, label, d * (1 + 0.45 * b) * (1 - b))
		if b >= 1 then
			freeRing(st, r)
			return false
		end
		return true
	end
end

-- M1 · Swaying strike. Three slow sways and a strike: each sway sends spiral rings off the hood (beat 1 one ring 9.5
-- across the front fan; beat 2 three rings 8 down a lane; beat 3 six rings 8 pulsing out round the cobra) and the
-- finisher lunges with a ring 13 across that bursts at the contact and throws a red-violet crescent on.
function Moves.M1(st)
	local beat = st.beat or 1
	hoodLayer(st, if st.finisher then 1.5 else 1.2, 0.15)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local landT = st.contactAt
	local side = if beat == 2 then -1 elseif beat == 1 then 1 else 0
	if not st.finisher then
		if beat == 1 then
			local reach = (fp.radius or 24) * 0.62
			addLayer(st, driftRing(st, 11, origin + dir * reach + right * 2.5, st.releaseAt, landT, "spiralRing"))
		elseif beat == 2 then
			local length = fp.length or 42
			for i, f in { 0.38, 0.62, 0.86 } do
				local delay = (i - 1) * 0.045
				addLayer(st, driftRing(st, 7, origin + dir * (length * f) + right * ((i - 2) * 1.6), st.releaseAt + delay, landT + delay, "laneRings"))
			end
		else
			local centre = typeof(fp.origin) == "Vector3" and fp.origin or (casterRoot(st) and casterRoot(st).Position) or origin
			local reach = (fp.radius or 12) * 0.78
			-- Six rings on the front and side arc (-100 to 100 degrees): none between the follow camera and the cobra.
			for i = 1, 6 do
				local a = math.rad(-100 + (i - 1) * 40)
				local out = dir * math.cos(a) + right * math.sin(a)
				addLayer(st, driftRing(st, 7, centre + out * reach, st.releaseAt, landT, "novaRings", function(pos)
					local cam = toCamera(pos, -dir)
					local n = out:Lerp(cam, 0.55)
					return if n.Magnitude > 1e-3 then n.Unit else cam
				end))
			end
		end
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.25)
			if beat == 3 then
				-- Sway back: rear and flare.
				motion.rootPivot = REAR_PIVOT
				motion.root = CFrame.new(0, 0.6 * load, 0) * rot(12 * load + 4 * strike, 0, 0)
				pose(motion, "head", rot(-6 * load + 10 * strike, 0, 0), 1)
				pose(motion, "tail", rot(0, 18 * load, 0), 1)
			else
				-- Sway to one side, the head counter-turning so the hood keeps its face to the prey.
				motion.rootPivot = REAR_PIVOT
				motion.root = CFrame.new(side * 0.5 * load, 0, 0) * rot(0, side * 12 * load - side * 6 * strike, side * 10 * load)
				pose(motion, "head", rot(-8 * load, -side * 14 * load + side * 18 * strike, 0), 1)
				pose(motion, "jaw", rot(10, 0, 0), strike)
				pose(motion, "tail", rot(0, -side * 22 * load, 0), 1)
			end
		end
		return
	end
	-- Finisher: the strike.
	local reach = (fp.radius or 28.8) * 0.5
	local contact = origin + dir * reach
	addLayer(st, driftRing(st, 10, contact, st.releaseAt, landT, "strikeRing")) -- lead review: rings ~30% smaller (finisher cover)
	local floorAt = floorBelow(contact)
	local wave = mesh(st, "CrescentThick", { material = NEON, color = VIOLET, outline = true, outlineColor = DARK, size = Vector3.new(22, 1.5, 9.6) })
	local waveCore = mesh(st, "CrescentThick", { material = NEON, color = CORE, outline = false, size = Vector3.new(16, 1.2, 7) })
	addLayer(st, function(t)
		if t < landT then
			hide(wave)
			hide(waveCore)
			return true
		end
		local k = window(t, landT, landT + 0.4)
		local at = floorAt + UP * 2.2 + dir * (2 + 12 * easeOut(k, 2))
		local f = CFrame.lookAlong(at, dir)
		local law = law11At(at)
		if wave then
			wave:SetSize(Vector3.new(22, 1.5, 9.6) * (0.7 + 0.5 * k))
			wave:PivotTo(f)
			wave:SetTransparency(fadeTo(clamp01(k ^ 1.4), law))
		end
		if waveCore then
			waveCore:SetSize(Vector3.new(16, 1.2, 7) * (0.7 + 0.5 * k))
			waveCore:PivotTo(f + UP * 0.25)
			waveCore:SetTransparency(fadeTo(clamp01(k * 1.6), law))
		end
		stamp(st, "strikeCrescent", 22 * (1 - k))
		if k >= 1 then
			free(st, wave)
			free(st, waveCore)
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.3)
		motion.rootPivot = REAR_PIVOT
		motion.root = CFrame.new(0, 0.9 * load, -2.2 * strike) * rot(22 * load - 14 * strike, 0, 0)
		pose(motion, "spine", rot(-6 * strike, 0, 0), 1)
		pose(motion, "head", rot(14 * load - 30 * strike, 0, 0), 1)
		pose(motion, "jaw", rot(26, 0, 0), strike)
		pose(motion, "fang", rot(-12, 0, 0), strike)
		pose(motion, "tail", rot(16 * strike, 0, 0), 1)
	end
end

-- E · Look into my eyes. The hood flares to 12 tall. Twin cones of spiral light leave its eye-spots (red-violet ring
-- frames 42 long with mouths 24 across, a white-hot rim at each mouth, a helix of light inside, a black-violet haze
-- cone behind) and sweep the fan from the middle out to both edges over the server's travel, so the swept floor is lit
-- (a fan of spiral glyphs) when the first damaging frame lands; they hold at the edges, then fold back into the hood.
-- Everything touched is charmed (the charm registry draws spiral eyes over each).
local CONE_LENGTH, CONE_MOUTH = 42, 24
function Moves.E(st)
	hoodLayer(st, 2.3, 0.9)
	local dir = st.direction
	local right = rightOf(dir)
	local fp = st.footprint or {}
	local apexOrigin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local halfFan = math.rad(((fp.angle or 160) * 0.5) - 3)
	local radius = fp.radius or 42
	local floorY = floorBelow(apexOrigin).Y
	local sweepFrom, sweepTo = st.releaseAt + 0.08, st.contactAt
	local holdUntil = st.contactAt + 0.35
	local foldUntil = holdUntil + 0.45
	local cones = {}
	for i, s in { -1, 1 } do
		local c = { side = s }
		if st.quality == "Full" then
			c.haze = mesh(st, "ConeShock", { material = PLASTIC, color = DARK, outline = false, transparency = 0.55, size = Vector3.new(CONE_MOUTH * 1.12, CONE_LENGTH, CONE_MOUTH * 1.12) })
		end
		c.rings = mesh(st, "ConeRings", { material = NEON, color = VIOLET, outline = true, outlineColor = DARK, size = Vector3.new(CONE_MOUTH, CONE_LENGTH, CONE_MOUTH) })
		c.inner = mesh(st, "ConeRings", { material = NEON, color = VIOLET_HOT, outline = false, size = Vector3.new(CONE_MOUTH * 0.55, CONE_LENGTH * 0.94, CONE_MOUTH * 0.55) })
		c.lip = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = true, outlineColor = DARK, size = Vector3.new(CONE_MOUTH, 1.6, CONE_MOUTH) })
		c.helix = mesh(st, "HelixRibbon", { material = NEON, color = CORE, outline = false, size = Vector3.new(6, CONE_LENGTH * 0.9, 6) })
		c.a0 = attachment(apexOrigin)
		c.a1 = attachment(apexOrigin)
		st.attachments = st.attachments or {}
		table.insert(st.attachments, c.a0)
		table.insert(st.attachments, c.a1)
		cones[i] = c
	end
	-- The lit fan on the floor: spiral glyphs that light as a cone passes over their bearing.
	local glyphs = {}
	for _, row in { { r = 0.32, n = 5, s = 9 }, { r = 0.62, n = 7, s = 12 }, { r = 0.86, n = 9, s = 11 } } do
		for j = 1, row.n do
			local a = -halfFan + (j - 0.5) / row.n * halfFan * 2
			local at = apexOrigin + (dir * math.cos(a) + right * math.sin(a)) * radius * row.r
			local h = mesh(st, "SpiralDisc", { material = NEON, color = VIOLET, outline = false, transparency = 1, size = Vector3.new(row.s, 0.3, row.s) })
			table.insert(glyphs, { h = h, at = Vector3.new(at.X, floorY + 0.25, at.Z), bearing = math.abs(a), s = row.s, spin = hash(j * 3.3 + row.r) * 6 })
		end
	end
	local emitted = false
	addLayer(st, function(t)
		local base = hoodFront(st)
		-- Bearing of each cone: hidden before release, grows out at the middle, sweeps to the edges, holds, folds.
		local grow = easeOut(window(t, st.releaseAt - 0.04, sweepFrom + 0.06), 2)
		local sweep = easeOut(window(t, sweepFrom, sweepTo), 2.2)
		local fold = smooth(window(t, holdUntil, foldUntil))
		local bearing = math.rad(10) + (halfFan - math.rad(10)) * sweep
		local alive = t < foldUntil
		for _, c in cones do
			local eye = hoodEye(st, c.side) or base
			local a = c.side * bearing
			local flatDir = dir * math.cos(a) + right * math.sin(a)
			-- Pitch so the mouth's centre stands at half the mouth height over the floor (the cone reads side-on).
			local length = CONE_LENGTH * grow * (1 - 0.85 * fold)
			local rise = (floorY + CONE_MOUTH * 0.5) - eye.Y
			local axis = (flatDir * CONE_LENGTH + UP * rise).Unit
			local apex = CFrame.fromMatrix(eye, rightOf(flatDir), axis) -- +Y along the cone axis (vZ = vX x vY)
			local mouthK = (0.35 + 0.65 * grow) * (1 - 0.6 * fold)
			local vis = t >= st.releaseAt - 0.04 and alive
			local law = law11At(eye + axis * length * 0.7)
			if c.haze then
				c.haze:SetSize(Vector3.new(CONE_MOUTH * 1.12 * mouthK, math.max(0.2, length), CONE_MOUTH * 1.12 * mouthK))
				c.haze:PivotTo(apex - axis * 0.4)
				c.haze:SetTransparency(if vis then fadeTo(0.55 + 0.45 * fold, law) else 1)
			end
			if c.rings then
				c.rings:SetSize(Vector3.new(CONE_MOUTH * mouthK, math.max(0.2, length), CONE_MOUTH * mouthK))
				c.rings:PivotTo(apex * CFrame.Angles(0, t * 2.4 * c.side, 0))
				c.rings:SetTransparency(if vis then fadeTo(0.05 + 0.9 * fold, law) else 1)
			end
			if c.inner then
				c.inner:SetSize(Vector3.new(CONE_MOUTH * 0.55 * mouthK, math.max(0.2, length * 0.94), CONE_MOUTH * 0.55 * mouthK))
				c.inner:PivotTo(apex * CFrame.Angles(0, -t * 3.1 * c.side, 0))
				c.inner:SetTransparency(if vis then fadeTo(0.15 + 0.85 * fold, law) else 1)
			end
			if c.lip then
				local mouth = eye + axis * length
				c.lip:SetSize(Vector3.new(CONE_MOUTH * mouthK * 1.02, 1.6, CONE_MOUTH * mouthK * 1.02))
				c.lip:PivotTo(apex.Rotation + mouth)
				c.lip:SetTransparency(if vis then fadeTo(clamp01(0.05 + fold), law) else 1)
			end
			if c.helix then
				c.helix:SetSize(Vector3.new(6 * mouthK + 2, math.max(0.2, length * 0.9), 6 * mouthK + 2))
				c.helix:PivotTo(apex * CFrame.Angles(0, t * 9 * c.side, 0))
				c.helix:SetTransparency(if vis then fadeTo(0.1 + 0.9 * fold, law) else 1)
			end
			c.a0.WorldPosition = eye
			c.a1.WorldPosition = eye + axis * length
			if vis and not c.beam and t >= sweepFrom then
				c.beam = beam(st, "Energy", "HelixStrip", c.a0, c.a1, { width = 7, textureSpeed = 3, color = TINT, duration = math.max(0.2, foldUntil - t) })
			end
			c.mouthTop = CONE_MOUTH * mouthK
			if vis then
				stamp(st, "gazeCones", CONE_MOUTH * mouthK * (1 - fold))
			end
			-- At the first damaging frame the cones stand at the fan's edges: the Niagara gaze plays along each.
			if t >= sweepTo and not c.niagara then
				c.niagara = true
				speciesBurst(st, "GazeCone", { at = CFrame.new(eye), direction = axis, size = 50, lifetime = 1.2 })
			end
		end
		if t >= st.releaseAt and not emitted then
			emitted = true
			cue("HoodFlare", st, base)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(base), size = 10, lifetime = 0.35, color = GOLDTINT })
		end
		-- The floor fan lights behind the sweeping cones and lingers through the tail.
		for _, g in glyphs do
			if g.h then
				local lit = bearing >= g.bearing - 0.02 and t >= sweepFrom
				g.litAt = g.litAt or (if lit then t else nil)
				if g.litAt then
					local k = window(t, g.litAt, g.litAt + 0.12)
					local out = window(t, st.tailUntil - 0.55, st.tailUntil - 0.05)
					g.h:SetSize(Vector3.new(g.s, 0.3, g.s) * (0.5 + 0.5 * k))
					g.h:PivotTo(CFrame.new(g.at) * CFrame.Angles(0, g.spin + t * 1.4, 0))
					g.h:SetTransparency(fadeTo(clamp01(0.25 + 0.75 * out), warningOpacity(g.at)))
					stamp(st, "floorFan", g.s * (1 - out))
				else
					g.h:SetTransparency(1)
				end
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rear = envelope(t, st.windupAt, st.tailUntil, 0.45, 0.4)
		local flare = envelope(t, st.releaseAt - 0.1, holdUntil, 0.1, 0.3)
		motion.rootPivot = REAR_PIVOT
		motion.root = CFrame.new(0, 1.6 * rear, 0.4 * rear) * rot(18 * rear, 0, 0)
		pose(motion, "spine", rot(6 * rear, 0, 0), 1)
		-- Looking down into their eyes: the head tips forward as the hood flares, a slow hypnotic sway before it.
		pose(motion, "head", rot(-16 * flare, math.sin(t * 2.6) * 10 * (1 - flare), 0), 1)
		pose(motion, "jaw", rot(6, 0, 0), flare)
		pose(motion, "tail", rot(0, math.sin(t * 2) * 18, 0), rear)
	end
end

-- F · Sleep. A crescent moon 14 tall rises beside the cobra (to its right, off the camera's line to it), white-rose
-- with a red-violet glow and a black-violet backing; at release it brightens, a soft violet pulse rolls along the
-- floor to the disc edge (22), and three big Z shapes drift up from the moon. Every sleeper gets its own drifting Zs
-- from the sleep registry until it wakes.
function Moves.F(st)
	hoodLayer(st, 1.25, 0.3)
	local root = casterRoot(st)
	local fp = st.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or (root and root.Position) or (st.origin or Vector3.zero)
	local floorAt = floorBelow(centre)
	local radius = fp.radius or 22
	local dir = st.direction
	local right = rightOf(dir)
	local MOON = 14
	local moonAt = floorAt + right * 6 - dir * 1 + UP * (MOON * 0.5 + 3.5)
	local moon = mesh(st, "CrescentThick", { material = NEON, color = CORE:Lerp(VIOLET, 0.25), outline = true, outlineColor = DARK, size = Vector3.new(MOON, MOON * 0.07, MOON * 0.436) })
	local moonGlow = mesh(st, "CrescentThick", { material = NEON, color = VIOLET, outline = false, transparency = 0.35, size = Vector3.new(MOON * 1.12, MOON * 0.05, MOON * 0.5) })
	local moonBack = if st.quality == "Full" then mesh(st, "CrescentThick", { material = PLASTIC, color = DARK, outline = false, transparency = 0.4, size = Vector3.new(MOON * 1.25, MOON * 0.04, MOON * 0.58) }) else nil
	-- The pulse print (lead review: no filled floor disc): a red-violet sigil ring with a black-violet centre.
	local disc = mesh(st, "SigilRing", { material = NEON, color = VIOLET, outline = false, transparency = 1, size = Vector3.new(4, 0.3, 4) })
	local discDark = if st.quality == "Full" then mesh(st, "SpiralDisc", { material = PLASTIC, color = DARK, outline = false, transparency = 1, size = Vector3.new(4, 0.3, 4) }) else nil
	local zeds = {}
	for i, s in { 3, 4.5, 6 } do
		local z = construct(st, ZED, s, "MoonZ")
		z:SetAlpha(1)
		zeds[i] = { c = z, s = s, delay = (i - 1) * 0.16 }
	end
	addLayer(st, groundRing(st, floorAt, 2, radius, st.releaseAt, st.contactAt, VIOLET, 0.6))
	addLayer(st, groundRing(st, floorAt, 1, radius * 0.9, st.releaseAt + 0.06, st.contactAt + 0.1, GOLD, 0.35))
	local pulsed = false
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt, st.releaseAt), 2)
		local glow = envelope(t, st.releaseAt - 0.05, st.contactAt + 0.25, 0.05, 0.3)
		local out = window(t, st.tailUntil - 0.45, st.tailUntil - 0.05)
		local pos = moonAt - UP * (4 * (1 - rise)) + UP * math.sin(t * 2.2) * 0.25
		local cam = unitFlat(toCamera(pos, -dir), -dir)
		-- Tips vertical, face (thickness) toward the camera, bulging to the right: the waxing crescent.
		local f = CFrame.fromMatrix(pos, UP, cam)
		local k = (0.55 + 0.45 * rise) * (1 + 0.08 * glow)
		local law = law11At(pos)
		if moon then
			moon:SetSize(Vector3.new(MOON, MOON * 0.07, MOON * 0.436) * k)
			moon:PivotTo(f)
			moon:SetColor(CORE:Lerp(VIOLET, 0.25 * (1 - glow)))
			moon:SetTransparency(fadeTo(clamp01((1 - rise) * 0.8 + out), law))
		end
		if moonGlow then
			moonGlow:SetSize(Vector3.new(MOON * 1.12, MOON * 0.05, MOON * 0.5) * k)
			moonGlow:PivotTo(f - cam * 0.3)
			moonGlow:SetTransparency(fadeTo(clamp01(0.55 - 0.3 * glow + out), law))
		end
		if moonBack then
			moonBack:SetSize(Vector3.new(MOON * 1.25, MOON * 0.04, MOON * 0.58) * k)
			moonBack:PivotTo(f - cam * 0.7)
			moonBack:SetTransparency(fadeTo(clamp01(0.4 + 0.6 * out), law))
		end
		stamp(st, "moon", MOON * k * (1 - out) * (if t >= st.windupAt then 1 else 0))
		if t >= st.releaseAt and not pulsed then
			pulsed = true
			cue("Lullaby", st, floorAt)
			speciesBurst(st, "SleepPulse", { at = CFrame.new(floorAt), size = radius * 2.2, lifetime = 1.0 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(pos), size = 10, lifetime = 0.4, color = TINT })
		end
		-- The pulse print: a violet ripple disc grown to the disc edge, lingering through the tail.
		if disc then
			if t >= st.releaseAt then
				local g = easeOut(window(t, st.releaseAt, st.contactAt), 2)
				disc:SetSize(Vector3.new(2 * radius * g + 2, 0.3, 2 * radius * g + 2))
				disc:PivotTo(CFrame.new(floorAt + UP * 0.2) * CFrame.Angles(0, -t * 0.8, 0))
				disc:SetTransparency(fadeTo(clamp01(0.55 + 0.45 * out), warningOpacity(floorAt)))
				if discDark then
					local dk = 2 * radius * 0.3 * g + 1
					discDark:SetSize(Vector3.new(dk, 0.3, dk))
					discDark:PivotTo(CFrame.new(floorAt + UP * 0.12) * CFrame.Angles(0, t * 0.5, 0))
					discDark:SetTransparency(fadeTo(clamp01(0.5 + 0.5 * out), warningOpacity(floorAt)))
				end
				stamp(st, "pulseDisc", radius * g * (1 - out))
			else
				disc:SetTransparency(1)
				if discDark then
					discDark:SetTransparency(1)
				end
			end
		end
		-- The moon's Zs drift up and to the right after release.
		for _, z in zeds do
			local k2 = window(t, st.releaseAt + z.delay, st.releaseAt + z.delay + 1.1)
			if k2 > 0 and k2 < 1 then
				local p = pos + UP * (MOON * 0.45 + 9 * k2) + right * (2 + 3 * k2) + cam * 0.5
				z.c:PivotTo(CFrame.lookAlong(p, -cam) * CFrame.Angles(0, 0, math.sin(t * 3 + z.s) * 0.25))
				z.c:SetScale(z.s * (0.6 + 0.4 * easeOut(k2 * 3, 2)))
				z.c:SetAlpha(clamp01(math.max(0, (k2 - 0.7) / 0.3)))
				z.c:SetGlow(0.3 * (1 - k2))
				law11Construct(z.c, p)
				stamp(st, "moonZ", z.s * (1 - k2))
			else
				z.c:SetAlpha(1)
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local lull = envelope(t, st.windupAt, st.tailUntil, 0.3, 0.4)
		local nod = envelope(t, st.releaseAt - 0.05, st.contactAt + 0.5, 0.08, 0.4)
		motion.rootPivot = REAR_PIVOT
		motion.root = CFrame.new(0, 0.8 * lull, 0) * rot(8 * lull, 0, math.sin(t * 4) * 6 * lull)
		pose(motion, "head", rot(-18 * nod, math.sin(t * 4 + 0.6) * 10 * lull, 0), 1)
		pose(motion, "jaw", rot(8, 0, 0), nod)
		pose(motion, "tail", rot(0, math.sin(t * 4 + 1.2) * 16, 0), lull)
	end
end

-- R · Puppet strings. A gold control cross 11 across hangs 20 studs over the pack (studded gold bars, hooked ends, a
-- crown at the hub). Threads of light drop from its hooks to the floor ring over the server's travel; when the Pull
-- lands each pulled enemy gets its own thread from the nearest hook, followed every frame as it is marched in. At the
-- knot (part 2) a gold helix 16 tall twists shut on the centre, the threads snap and a spiral burst marks the knot.
-- A spiral sigil turns on the floor under the vortex (radius 16).
local CROSS_SIZE, CROSS_HEIGHT = 28, 12.5
function Moves.R(st)
	hoodLayer(st, 1.4, 0.4)
	local part1 = st.parts[1] or { index = 1, at = st.contactAt }
	local centre = floorBelow(partCentre(st, part1))
	local knotT = partAt(st, 2)
	local fp = partFootprint(st, part1) or {}
	local radius = fp.radius or 16
	local cross = construct(st, CROSS, CROSS_SIZE, "ControlCross", DARK)
	cross:SetAlpha(1)
	st.threads = {}
	st.crossCentre = centre
	local hooks = {}
	for i = 1, 4 do
		local a0, a1 = attachment(centre), attachment(centre)
		st.attachments = st.attachments or {}
		table.insert(st.attachments, a0)
		table.insert(st.attachments, a1)
		local a = (i - 0.5) * math.pi / 2
		hooks[i] = { rope = mesh(st, "BeamCylinder", { material = NEON, color = VIOLET_HOT, outline = false, size = Vector3.new(0.5, 1, 0.5) }), a0 = a0, a1 = a1, ground = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * 0.75, hook = i }
	end
	-- Two more threads from each hook, to the inner and outer floor ring (twelve threads marking the vortex).
	for i = 1, 8 do
		local a0, a1 = attachment(centre), attachment(centre)
		table.insert(st.attachments, a0)
		table.insert(st.attachments, a1)
		local a = (i - 0.5) * math.pi / 4 + 0.2
		local r = radius * (if i % 2 == 0 then 0.45 else 0.95)
		table.insert(hooks, { rope = mesh(st, "BeamCylinder", { material = NEON, color = VIOLET_HOT, outline = false, size = Vector3.new(0.5, 1, 0.5) }), a0 = a0, a1 = a1, ground = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r, hook = ((i - 1) % 4) + 1 })
	end
	local sigil = mesh(st, "SigilRing", { material = NEON, color = VIOLET, outline = false, transparency = 1, size = Vector3.new(radius * 2, 0.3, radius * 2) })
	-- The drain: a red-violet spiral turning inward under the sigil (the pack is marched into it), black-violet below.
	local drain = mesh(st, "SpiralDisc", { material = NEON, color = VIOLET_HOT, outline = false, transparency = 1, size = Vector3.new(radius * 2, 0.4, radius * 2) })
	local drainDark = if st.quality == "Full" then mesh(st, "SpiralDisc", { material = PLASTIC, color = DARK, outline = false, transparency = 1, size = Vector3.new(radius * 2.1, 0.3, radius * 2.1) }) else nil
	local helix = mesh(st, "HelixRibbon", { material = NEON, color = GOLD, outline = true, outlineColor = DARK, size = Vector3.new(10, 18, 10) })
	local helixCore = mesh(st, "HelixRibbon", { material = NEON, color = CORE, outline = false, size = Vector3.new(4.5, 18, 4.5) })
	local knotted = false
	addLayer(st, function(t)
		local appear = easeOut(window(t, st.windupAt + 0.1, st.releaseAt), 2)
		local out = window(t, st.tailUntil - 0.45, st.tailUntil - 0.05)
		local jerk = envelope(t, knotT - 0.05, knotT + 0.25, 0.05, 0.2)
		local march = envelope(t, st.contactAt, knotT, 0.05, 0.1)
		local height = CROSS_HEIGHT + 10 * (1 - appear) + 2.5 * jerk
		local frame = CFrame.new(centre + UP * height) * CFrame.Angles(math.sin(t * 6) * 0.12 * march + 0.25 * jerk, t * 0.6, math.cos(t * 6) * 0.12 * march)
		cross:PivotTo(frame)
		cross:SetAlpha(clamp01(1 - appear + out))
		cross:SetGlow(0.2 + 0.7 * jerk)
		law11Construct(cross, centre)
		stamp(st, "controlCross", height * appear * (1 - out))
		-- Threads to the floor ring: they drop over the travel and hang until the knot snaps them.
		local drop = easeOut(window(t, st.releaseAt, st.contactAt), 2.4)
		for i, h in hooks do
			h.a0.WorldPosition = cross:Point(CROSS_HOOKS[h.hook or i])
			h.a1.WorldPosition = h.a0.WorldPosition:Lerp(h.ground, drop)
			-- The thread itself: a thin red-violet rope mesh between the hook and its end (the beam adds the flow).
			if h.rope then
				local span = h.a1.WorldPosition - h.a0.WorldPosition
				if t >= st.releaseAt and t < knotT + 0.04 and span.Magnitude > 0.2 then
					h.rope:SetSize(Vector3.new(1.0, span.Magnitude, 1.0))
					h.rope:PivotTo(faceAlong(h.a0.WorldPosition, span.Unit))
					-- Law 11 along the whole rope: both ends and the middle (the part's centre is mid-span).
					local mid = h.a0.WorldPosition + span * 0.5
					h.rope:SetTransparency(fadeTo(0.05, math.min(law11At(h.a1.WorldPosition), law11At(mid), warningOpacity(Vector3.new(mid.X, h.a1.WorldPosition.Y, mid.Z)))))
				else
					h.rope:SetTransparency(1)
				end
			end
			if not h.beam and t >= st.releaseAt and t < knotT then
				h.beam = beam(st, "Energy", "BeamStrip", h.a0, h.a1, { width = 1.2, textureSpeed = 2, color = TINT, duration = math.max(0.1, knotT - t) })
			end
		end
		-- Per-enemy threads (added by the Pull verb) follow their enemy.
		for _, th in st.threads do
			local model = th.model
			if model and model.Parent and enemyRoot(model) then
				th.a1.WorldPosition = enemyTop(model)
			end
			th.a0.WorldPosition = cross:Point(CROSS_HOOKS[th.hook])
			if th.rope then
				local span = th.a1.WorldPosition - th.a0.WorldPosition
				if t < knotT + 0.04 and span.Magnitude > 0.2 then
					th.rope:SetSize(Vector3.new(0.4, span.Magnitude, 0.4))
					th.rope:PivotTo(faceAlong(th.a0.WorldPosition, span.Unit))
					local mid = th.a0.WorldPosition + span * 0.5
					th.rope:SetTransparency(fadeTo(0.05, math.min(law11At(th.a1.WorldPosition), law11At(mid), warningOpacity(Vector3.new(mid.X, th.a1.WorldPosition.Y, mid.Z)))))
				else
					th.rope:SetTransparency(1)
				end
			end
			if not th.beam and t < knotT then
				th.beam = beam(st, "Energy", "BeamStrip", th.a0, th.a1, { width = 1.0, textureSpeed = 3, color = { emissive = GOLD, core = CORE, dark = DARK }, duration = math.max(0.1, knotT - t) })
			end
		end
		local open = easeOut(window(t, st.releaseAt, st.contactAt), 2)
		for i, dh in { drain, drainDark } do
			if t >= st.releaseAt then
				local s = radius * 2.16 * (0.5 + 0.5 * open) * (1 - 0.3 * march) * (if i == 2 then 1.0 else 0.97)
				dh:SetSize(Vector3.new(s, 0.4, s))
				dh:PivotTo(CFrame.new(centre + UP * (if i == 1 then 0.16 else 0.1)) * CFrame.Angles(0, t * (if i == 1 then 3.2 else 1), 0))
				dh:SetTransparency(fadeTo(clamp01((if i == 1 then 0.35 else 0.45) + 0.6 * out), warningOpacity(centre)))
				if i == 1 then
					stamp(st, "drainSpiral", s * 0.5 * (1 - out))
				end
			elseif dh then
				dh:SetTransparency(1)
			end
		end
		if sigil then
			if t >= st.releaseAt then
				sigil:SetSize(Vector3.new(radius * 2.16, 0.3, radius * 2.16) * (1 - 0.35 * march - 0.2 * jerk))
				sigil:PivotTo(CFrame.new(centre + UP * 0.2) * CFrame.Angles(0, -t * 2.2, 0))
				sigil:SetTransparency(fadeTo(clamp01(0.12 + 0.88 * out), warningOpacity(centre)))
				stamp(st, "vortexSigil", radius * (1 - out))
			else
				sigil:SetTransparency(1)
			end
		end
		-- The knot: a gold helix twists shut on the centre.
		local tw = window(t, st.contactAt + 0.1, knotT)
		local after = window(t, knotT, knotT + 0.5)
		for i, hx in { helix, helixCore } do
			if hx then
				if t >= st.contactAt + 0.1 and after < 1 then
					local w = (if i == 1 then 10 else 4.5) * (1.6 - 0.9 * tw) * (1 - 0.6 * after)
					hx:SetSize(Vector3.new(w, 18 * (0.6 + 0.4 * tw), w))
					hx:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * (6 + 14 * tw), 0))
					hx:SetTransparency(fadeTo(clamp01(0.1 + 0.9 * after), law11At(centre + UP * 6)))
					if i == 1 then
						stamp(st, "knotHelix", 16 * (0.6 + 0.4 * tw) * (1 - after))
					end
				else
					hx:SetTransparency(1)
				end
			end
		end
		if t >= knotT and not knotted then
			knotted = true
			cue("Knot", st, centre)
			speciesBurst(st, "SpiralBurst", { at = cameraFacing(centre + UP * 6), size = 26, lifetime = 0.6, color = GOLDTINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 8), size = 14, lifetime = 0.35, color = GOLDTINT })
			for _, h in hooks do
				stopFlip(h.beam)
			end
			for _, th in st.threads do
				stopFlip(th.beam)
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rise = envelope(t, st.windupAt, st.tailUntil, 0.35, 0.4)
		local march = envelope(t, st.contactAt, knotT, 0.05, 0.1)
		local jerk = envelope(t, knotT - 0.06, knotT + 0.2, 0.06, 0.2)
		motion.rootPivot = REAR_PIVOT
		motion.root = CFrame.new(0, 1.1 * rise, 0) * rot(12 * rise, 0, 0)
		-- The puppeteer: the head works side to side as the pack is marched, then jerks up at the knot.
		pose(motion, "head", rot(-10 * rise + 24 * jerk, math.sin(t * 9) * 14 * march, math.sin(t * 9) * 6 * march), 1)
		pose(motion, "jaw", rot(22, 0, 0), jerk)
		pose(motion, "tail", rot(0, math.sin(t * 9 + 1) * 14 * march, 0), 1)
	end
end

-- Pull verb on an R cast: one thread per pulled enemy from the nearest hook.
local function pullVerb(st, payload)
	if st.slot ~= "R" or not st.threads or not st.crossCentre then
		return
	end
	for _, target in payload.targets or {} do
		local model = target.enemyId and enemyModel(target.enemyId)
		if model then
			local from = typeof(target.from) == "Vector3" and target.from or enemyRoot(model).Position
			local d = flat(from - st.crossCentre)
			local hook = if math.abs(d.X) > math.abs(d.Z) then (if d.X > 0 then 1 else 2) else (if d.Z > 0 then 3 else 4)
			local a0, a1 = attachment(st.crossCentre), attachment(from)
			st.attachments = st.attachments or {}
			table.insert(st.attachments, a0)
			table.insert(st.attachments, a1)
			local rope = mesh(st, "BeamCylinder", { material = NEON, color = GOLD_LIGHT, outline = false, size = Vector3.new(0.4, 1, 0.4) })
			table.insert(st.threads, { model = model, hook = hook, a0 = a0, a1 = a1, rope = rope })
		end
	end
end

-- ── The violet sky: one per client ─────────────────────────────────────────────────────────────────
-- The world tints violet (Q) in world space only (no camera-facing grade: a ColorCorrection tint washed the gate's
-- held frame pale): a red-violet spell sigil 92 across and a gold inner sigil turn on the field floor, eased in and
-- out. The first All hail the king on screen raises it; a second Q while it is up extends it.
local violetSky = nil
local function acquireSky(st, centre)
	if violetSky and not violetSky.done then
		if st.tailUntil > violetSky.untilAt then
			violetSky.untilAt = st.tailUntil
		end
		violetSky.reused = (violetSky.reused or 0) + 1
		return violetSky
	end
	local sk = { startAt = st.windupAt + 0.15, peakAt = st.releaseAt, untilAt = st.tailUntil, centre = centre, level = 0,
		st = { castId = "S51sky", quality = st.quality, meshes = {}, flips = {} } }
	sk.sigil = mesh(sk.st, "SigilRing", { material = NEON, color = VIOLET, outline = false, transparency = 1, size = Vector3.new(92, 1.4, 92), lifetime = 12 })
	sk.inner = mesh(sk.st, "SigilRing", { material = NEON, color = GOLD, outline = false, transparency = 1, size = Vector3.new(40, 0.8, 40), lifetime = 12 })
	violetSky = sk
	return sk
end

local function endSky(sk)
	sk.done = true
	if sk.grade then
		sk.grade:Destroy()
	end
	for h in sk.st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(sk.st.meshes)
	if violetSky == sk then
		violetSky = nil
	end
end

local function stepSky(now)
	local sk = violetSky
	if not sk or sk.done then
		return
	end
	if now > sk.untilAt + 0.9 then
		endSky(sk)
		return
	end
	local level = math.min(smooth(window(now, sk.startAt, sk.peakAt)), 1 - smooth(window(now, sk.untilAt - 0.2, sk.untilAt + 0.8)))
	sk.level = level
	local law = warningOpacity(sk.centre)
	if sk.sigil then
		sk.sigil:PivotTo(CFrame.new(sk.centre + UP * 0.22) * CFrame.Angles(0, now * 0.35, 0))
		sk.sigil:SetTransparency(fadeTo(clamp01(1 - 0.7 * level), law))
	end
	if sk.inner then
		sk.inner:PivotTo(CFrame.new(sk.centre + UP * 0.25) * CFrame.Angles(0, -now * 0.6, 0))
		sk.inner:SetTransparency(fadeTo(clamp01(1 - 0.6 * level), law))
	end
end

-- Q · All hail the king. A spectral hood 55 tall rises over the far side of the field (42 ahead, seen from behind as
-- the follow camera looks at it: black-violet body, red-violet ribs, royal gold rims) and leans 10 degrees toward the
-- camera; its two eye-spots become spirals 12 across turning at ~22 studs (red-violet SpiralDiscs with white-hot cores,
-- gold rims, black-violet halos, the HoodSpirals bake held on each). The world tints violet. Every enemy on the field
-- bows (the charm registry's spiral eyes); the cobra rises over them. On the hiss the eyes flash and spin up, a ring
-- rolls out across the field and the strike arcs fly between the mobs; on the snap the hood shatters in a white flash,
-- the eyes burst and every charmed enemy takes the backlash (gold spiral bursts from the break registry).
local QHOOD = 55
function Moves.Q(st)
	hoodLayer(st, 1.6, 2.0)
	local dir = st.direction
	local root = casterRoot(st)
	local casterAt = root and root.Position or (st.origin or Vector3.zero)
	local field = floorBelow(partCentre(st, st.parts[1] or { index = 1 }))
	local hissT, snapT = partAt(st, 2), partAt(st, 3)
	-- Sunk 6 studs into the floor so the spiral eyes stand at ~17 studs, inside the follow camera's frame.
	local base = floorBelow(flat(casterAt) + Vector3.new(0, casterAt.Y, 0) + dir * 42) - UP * 6
	acquireSky(st, field)
	local hood = construct(st, HOOD, QHOOD * 0.15, "KingHood")
	hood:SetAlpha(1)
	local eyes = {}
	for i, s in { -1, 1 } do
		local e = { side = s }
		if st.quality == "Full" then
			e.halo = mesh(st, "SpiralDisc", { material = PLASTIC, color = DARK, outline = false, transparency = 0.3, size = Vector3.new(16, 0.6, 16) })
		end
		e.disc = mesh(st, "SpiralDisc", { material = NEON, color = VIOLET, outline = true, outlineColor = DARK, size = Vector3.new(12, 0.5, 12) })
		e.core = mesh(st, "SpiralDisc", { material = NEON, color = CORE, outline = false, size = Vector3.new(5.5, 0.5, 5.5) })
		e.lip = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = false, size = Vector3.new(12, 0.9, 12) })
		e.rim = mesh(st, "RingTorus", { material = NEON, color = GOLD, outline = true, outlineColor = DARK, size = Vector3.new(13.5, 1.3, 13.5) })
		eyes[i] = e
	end
	local hissed, snapped, eyesLit = false, false, false
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt + 0.2, st.releaseAt), 2.4)
		local snap = window(t, snapT, snapT + 0.4)
		local hiss = envelope(t, hissT - 0.05, hissT + 0.35, 0.05, 0.3)
		local out = window(t, snapT + 0.1, snapT + 0.6)
		local k = QHOOD * (0.15 + 0.85 * rise) * (1 + 0.08 * hiss + 0.1 * snap)
		local frame = CFrame.lookAlong(base, dir) * CFrame.Angles(rad(10), 0, 0)
		hood:SetScale(k)
		hood:PivotTo(frame)
		hood:SetGlow(0.42 + 0.18 * envelope(t, st.contactAt - 0.04, st.contactAt + 0.5, 0.04, 0.3) + 0.2 * hiss + 0.5 * envelope(t, snapT - 0.03, snapT + 0.3, 0.03, 0.25))
		hood:SetAlpha(clamp01((1 - rise) * 0.9 + out))
		law11Construct(hood, base)
		stamp(st, "kingHood", k * (1 - out) * (if t >= st.windupAt + 0.2 then 1 else 0))
		-- The eye-spots: on the camera side of the hood, turning faster on the hiss, bursting on the snap.
		local spin = t * (1.6 + 7 * smooth(window(t, hissT - 0.1, hissT + 0.3)))
		local open = smooth(window(t, st.releaseAt - 0.35, st.releaseAt + 0.1))
		for _, e in eyes do
			local local0 = HOOD_EYE[if e.side < 0 then 1 else 2]
			local at = hood:Point(Vector3.new(local0.X, local0.Y, 0.1)) + toCamera(base, -dir) * 0.8
			local normal = toCamera(at, -dir)
			local f = faceAlong(at, normal)
			local law = law11At(at)
			local ek = open * (1 + 0.15 * hiss + 0.5 * snap)
			local fadeE = clamp01(1 - open + out)
			if e.halo then
				e.halo:SetSize(Vector3.new(16, 0.6, 16) * ek)
				e.halo:PivotTo(f - normal * 0.4)
				e.halo:SetTransparency(fadeTo(clamp01(0.3 + 0.7 * fadeE), law))
			end
			if e.disc then
				e.disc:SetSize(Vector3.new(12, 0.5, 12) * ek)
				e.disc:PivotTo(f * CFrame.Angles(0, spin * e.side, 0))
				e.disc:SetTransparency(fadeTo(fadeE, law))
			end
			if e.core then
				e.core:SetSize(Vector3.new(5.5, 0.5, 5.5) * ek * (1 + 0.4 * hiss))
				e.core:PivotTo((f + normal * 0.25) * CFrame.Angles(0, -spin * 1.4 * e.side, 0))
				e.core:SetTransparency(fadeTo(fadeE, law))
			end
			if e.lip then
				-- A white-hot lip inside the gold rim: the eye's hottest edge.
				e.lip:SetSize(Vector3.new(12, 0.9, 12) * ek)
				e.lip:PivotTo(f + normal * 0.15)
				e.lip:SetTransparency(fadeTo(fadeE, law))
			end
			if e.rim then
				e.rim:SetSize(Vector3.new(13.5, 1.3, 13.5) * ek)
				e.rim:PivotTo(f)
				e.rim:SetTransparency(fadeTo(fadeE, law))
			end
			e.at = at
			stamp(st, "spiralEyes", 12 * ek * (1 - fadeE))
		end
		if t >= st.releaseAt and not eyesLit then
			eyesLit = true
			cue("HoodOpens", st, base)
			for _, e in eyes do
				if e.at then
					speciesBurst(st, "HoodSpirals", { at = function()
						return CFrame.new(e.at or base)
					end, size = 15, loopFor = math.max(0.5, snapT - t + 0.15) })
				end
			end
		end
		-- The bow: the eyes flash white-hot as the field stops and turns to the cobra.
		if t >= st.contactAt and not st.bowed then
			st.bowed = true
			cue("Bow", st, field)
			for _, e in eyes do
				if e.at then
					burst(st, "Energy", "RingPulse", { at = cameraFacing(e.at), size = 18, lifetime = 0.45, color = TINT })
				end
			end
		end
		if t >= hissT and not hissed then
			hissed = true
			cue("Hiss", st, field)
			for _, e in eyes do
				if e.at then
					burst(st, "Energy", "Starburst", { at = cameraFacing(e.at), size = 18, lifetime = 0.35, color = TINT })
				end
			end
			addLayer(st, groundRing(st, field, 4, 44, hissT, hissT + 0.5, VIOLET, 1.6))
			speciesBurst(st, "SpiralBurst", { at = cameraFacing(field + UP * 6), size = 40, lifetime = 0.6 })
		end
		if t >= snapT and not snapped then
			snapped = true
			cue("Snap", st, base)
			for _, e in eyes do
				if e.at then
					speciesBurst(st, "SpiralBurst", { at = cameraFacing(e.at), size = 34, lifetime = 0.6, color = GOLDTINT })
				end
			end
			burst(st, "Energy", "Starburst", { at = cameraFacing(hood:Point(Vector3.new(0, 0.55, 0))), size = 40, lifetime = 0.4, color = GOLDTINT })
			addLayer(st, groundRing(st, field, 6, 46, snapT, snapT + 0.45, GOLD, 1.2))
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rise = envelope(t, st.windupAt, st.tailUntil, 1.2, 0.5)
		local hissW = envelope(t, hissT - 0.12, hissT + 0.3, 0.1, 0.25)
		local snapW = envelope(t, snapT - 0.05, snapT + 0.35, 0.05, 0.3)
		motion.rootPivot = REAR_PIVOT
		-- It rises over them: the whole body lifts and rears, the head looking down on the bowed field.
		motion.root = CFrame.new(0, 3.2 * rise, 0.6 * rise) * rot(18 * rise, 0, math.sin(t * 1.7) * 3 * rise)
		pose(motion, "spine", rot(8 * rise, 0, 0), 1)
		pose(motion, "head", rot(-14 * rise - 16 * hissW + 30 * snapW, 0, 0), 1)
		pose(motion, "jaw", rot(30, 0, 0), hissW)
		pose(motion, "fang", rot(-14, 0, 0), hissW)
		pose(motion, "tail", rot(0, math.sin(t * 2.2) * 20, 0), rise)
	end
end

-- ── The hook on enemies: charm eyes, strike arcs, breaks, and sleepers' Zs ─────────────────────────────
-- These outlive their casts (the server's charm field ticks after the cast ends), so they are drawn by per-enemy
-- registries on server time, each with its own pool id, and end with the enemy's status.
local charms = {} -- enemyId -> { model, untilAt, born, fx (pseudo-state), eyes }
local sleepers = {} -- enemyId -> { model, born, fx, zs }

local function fxState(id, quality)
	return { castId = id, quality = quality or (if player and player:GetAttribute("ReducedEffects") == true then "Reduced" else "Full"), meshes = {}, flips = {} }
end

local function releaseFx(fx)
	for h in fx.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(fx.meshes)
	for _, c in fx.constructs or {} do
		c:Destroy()
	end
end

local function charmEnemy(id, untilAt, quality)
	local model = enemyModel(id)
	if not model then
		return
	end
	local c = charms[id]
	if c then
		c.untilAt = math.max(c.untilAt, untilAt)
		c.broken = nil
		return
	end
	stats.charms += 1
	local fx = fxState("S51charm:" .. tostring(id), quality)
	c = { model = model, untilAt = untilAt, born = serverNow(), fx = fx, eyes = {} }
	for i = 1, 2 do
		c.eyes[i] = {
			disc = mesh(fx, "SpiralDisc", { material = NEON, color = VIOLET, outline = true, outlineColor = DARK, size = Vector3.new(1.5, 0.12, 1.5), lifetime = 8 }),
			core = mesh(fx, "SpiralDisc", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.6, 0.12, 0.6), lifetime = 8 }),
		}
	end
	charms[id] = c
end

local function endCharm(id, broken)
	local c = charms[id]
	if not c then
		return
	end
	charms[id] = nil
	if broken and c.model and c.model.Parent then
		stats.breaks += 1
		local top = enemyTop(c.model)
		local fx = fxState("S51break:" .. tostring(id), c.fx.quality)
		speciesBurst(fx, "SpiralBurst", { at = cameraFacing(top), size = 12, lifetime = 0.6, color = GOLDTINT })
		burst(fx, "Energy", "EnergyImpact", { at = CFrame.new(top), size = 7, lifetime = 0.35, color = GOLDTINT })
	end
	releaseFx(c.fx)
end

local function stepCharms(now)
	local camera = Workspace.CurrentCamera
	local camRight = camera and camera.CFrame.RightVector or Vector3.xAxis
	for id, c in charms do
		local model = c.model
		local status = model and model.Parent and model:GetAttribute("EnemyStatus")
		if not model or not model.Parent or not enemyRoot(model) or now > c.untilAt + 0.1 or (now > c.born + 0.6 and status == nil) then
			endCharm(id, false)
		else
			local top = enemyTop(model) + UP * 0.9
			local law = law11At(top)
			local pop = easeOut(window(now, c.born, c.born + 0.18), 2)
			for i, e in c.eyes do
				local at = top + camRight * (if i == 1 then -0.8 else 0.8)
				local normal = toCamera(at)
				local f = faceAlong(at, normal)
				local spin = now * 8 * (if i == 1 then 1 else -1)
				if e.disc then
					e.disc:SetSize(Vector3.new(1.5, 0.12, 1.5) * pop)
					e.disc:PivotTo(f * CFrame.Angles(0, spin, 0))
					e.disc:SetTransparency(fadeTo(0, law))
				end
				if e.core then
					e.core:SetSize(Vector3.new(0.6, 0.12, 0.6) * pop)
					e.core:PivotTo((f + normal * 0.08) * CFrame.Angles(0, -spin, 0))
					e.core:SetTransparency(fadeTo(0, law))
				end
			end
		end
	end
end

-- One round of charm strikes (CastPulse beat "charm"): an arc from each charmed enemy to each enemy it struck.
local function strikeArcs(castId, payload)
	local fx = fxState("S51strike:" .. tostring(castId))
	for _, strike in payload.strikes or {} do
		local fromModel = strike.source and enemyModel(strike.source)
		local from = (fromModel and enemyTop(fromModel)) or (typeof(strike.from) == "Vector3" and strike.from + UP * 3)
		if from then
			for _, id in strike.hits or {} do
				local model = enemyModel(id)
				if model then
					stats.strikes += 1
					local to = enemyTop(model) - UP * 0.8
					local a0, a1 = attachment(from), attachment(to)
					task.delay(0.5, function()
						a0:Destroy()
						a1:Destroy()
					end)
					beam(fx, "Energy", "BoltStrip", a0, a1, { width = 1.6, flicker = 18, curveSize0 = 3, curveSize1 = -3, duration = 0.35, color = TINT })
					burst(fx, "Energy", "EnergyImpact", { at = CFrame.new(to), size = 5, lifetime = 0.3, color = TINT })
				end
			end
		end
	end
end

local function sleepEnemy(id, quality)
	local model = enemyModel(id)
	if not model or sleepers[id] then
		return
	end
	stats.sleeps += 1
	local fx = fxState("S51sleep:" .. tostring(id), quality)
	fx.constructs = {}
	local s = { model = model, born = serverNow(), fx = fx, zs = {} }
	for i = 1, 3 do
		local z = Construct.new(ZED, 1, "SleepZ")
		z:SetAlpha(1)
		table.insert(fx.constructs, z)
		s.zs[i] = { c = z, phase = (i - 1) / 3, size = 0.9 + 0.45 * i }
	end
	sleepers[id] = s
end

local function stepSleepers(now)
	local camera = Workspace.CurrentCamera
	local camRight = camera and camera.CFrame.RightVector or Vector3.xAxis
	for id, s in sleepers do
		local model = s.model
		local status = model and model.Parent and model:GetAttribute("EnemyStatus")
		local woke = now > s.born + 0.4 and status ~= "Sleep"
		if not model or not model.Parent or not enemyRoot(model) or woke or now > s.born + 4.8 then
			if woke and model and model.Parent and status == nil then
				stats.wakes += 1
				burst(s.fx, "Energy", "EnergyImpact", { at = CFrame.new(enemyTop(model)), size = 5, lifetime = 0.3, color = TINT })
			end
			sleepers[id] = nil
			releaseFx(s.fx)
		else
			local top = enemyTop(model)
			for _, z in s.zs do
				local k = ((now - s.born) * 0.55 + z.phase) % 1
				local p = top + UP * (0.6 + 4.2 * k) + camRight * (0.6 + 1.2 * k + math.sin(now * 2.4 + z.phase * 6) * 0.3)
				local normal = toCamera(p)
				z.c:SetScale(z.size * (0.5 + 0.5 * k))
				z.c:PivotTo(CFrame.lookAlong(p, -normal) * CFrame.Angles(0, 0, math.sin(now * 3 + z.phase * 5) * 0.25))
				z.c:SetAlpha(clamp01(math.max(0, (k - 0.72) / 0.28) + (1 - clamp01(k / 0.12))))
				law11Construct(z.c, p)
			end
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S51.Recent = recent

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
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S51] " .. tostring(err))
		end
	end
end

-- Breaks: a hit from this kit on a charmed enemy carries weakPoint (op markBonus); its charm pops with a gold burst.
local function scanBreaks(targets)
	for _, target in targets or {} do
		if type(target) == "table" and target.weakPoint and target.enemyId and charms[target.enemyId] then
			endCharm(target.enemyId, true)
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
	local st = casts[payload.castId] or recent[payload.castId]
	if not st then
		return
	end
	if kind == "CastVerb" then
		if payload.verb == "Mark" then
			for _, target in payload.targets or {} do
				if target.charm and target.enemyId then
					charmEnemy(target.enemyId, serverNow() + (tonumber(target.duration) or 3), st.quality)
				end
			end
		elseif payload.verb == "Stun" and st.slot == "F" then
			for _, target in payload.targets or {} do
				if target.enemyId then
					sleepEnemy(target.enemyId, st.quality)
				end
			end
		elseif payload.verb == "Pull" then
			pullVerb(st, payload)
		end
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
		if payload.charm and payload.strikes then
			strikeArcs(payload.castId, payload)
		end
		scanBreaks(payload.targets)
	elseif kind == "CastResolved" then
		st.resolved = true
		scanBreaks(payload.targets)
		if payload.outcome == "canceled" and casts[payload.castId] then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		if casts[payload.castId] then
			finishState(st)
		end
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S51.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for id in charms do
			endCharm(id, false)
		end
		for id, s in sleepers do
			sleepers[id] = nil
			releaseFx(s.fx)
		end
		if violetSky then
			endSky(violetSky)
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
		S51.Stats.poseMicros += us
		S51.Stats.poseFrames += 1
		S51.Stats.poseMaxMicros = math.max(S51.Stats.poseMaxMicros, us)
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
	if not S51.frozen then
		-- Hook registries and the sky run on server time (they outlive casts); a gate freeze holds them.
		stepCharms(now)
		stepSleepers(now)
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		-- Hoods: a hood not reclaimed by the next cast shrinks away.
		for key, d in hoods do
			if d.releasedAt and now > d.releasedAt then
				local k = window(now, d.releasedAt, d.releasedAt + 0.25)
				d.hood:SetAlpha(k)
				if k >= 1 then
					d.hood:Destroy()
					hoods[key] = nil
				end
			elseif not d.releasedAt and not casts[d.owner] then
				d.releasedAt = now + 0.3
			end
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S51.Start()
	if started then
		return
	end
	started = true
	S51.connections = {}
	RunService:BindToRenderStep("S51SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote then
			return
		end
		if S51.stopped then
			return
		end
		S51.connections[#S51.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S51.Event, only CastVerb comes from here.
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
		local list = { { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" }, { "Energy", "RingPulse" },
			{ "Energy", "BoltStrip" }, { "Energy", "BeamStrip" }, { "Energy", "HelixStrip" } }
		if Species then
			for _, effect in { "SpiralBurst", "GazeCone", "SleepPulse", "HoodSpirals" } do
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

function S51.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local partsN = 0
		for _, c in st.constructs or {} do
			partsN += #c.parts
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, constructs = #(st.constructs or {}), constructParts = partsN, threads = st.threads and #st.threads or nil })
	end
	local hoodCount, charmCount, sleepCount = 0, 0, 0
	for _ in hoods do
		hoodCount += 1
	end
	for _ in charms do
		charmCount += 1
	end
	for _ in sleepers do
		sleepCount += 1
	end
	return { stats = stats, live = live, hoods = hoodCount, charms = charmCount, sleepers = sleepCount, sky = violetSky ~= nil and violetSky.level or nil, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S51 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S51.WaitFreeze(slot, field, offset, kind, timeout)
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
		S51.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S51.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S51.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S51.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S51.Thaw()
	S51.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hoods, registries) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S51.Stop()
	S51.stopped = true
	RunService:UnbindFromRenderStep("S51SpeciesLayers")
	for _, c in S51.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, d in hoods do
		d.hood:Destroy()
		hoods[key] = nil
	end
	for id in charms do
		endCharm(id, false)
	end
	for id, s in sleepers do
		sleepers[id] = nil
		releaseFx(s.fx)
	end
	if violetSky then
		endSky(violetSky)
	end
end

function S51.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S51.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S51StudioBridge")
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
function S51.LayerLog(castId)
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
function S51.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at
	opts.castId = opts.castId or "s51probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S51 atlas bodies with a full cast pose (the re-pose is per S51 body only).
function S51.Bench(n, frames)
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
			local motion = { rootPivot = REAR_PIVOT, root = CFrame.new(0, 1.5, 0) * rot(16, 0, 4) }
			pose(motion, "spine", rot(6, 0, 0), 1)
			pose(motion, "head", rot(-14, 10, 0), 1)
			pose(motion, "jaw", rot(20, 0, 0), 1)
			pose(motion, "fang", rot(-10, 0, 0), 1)
			pose(motion, "tail", rot(0, 18, 0), 1)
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

S51.Moves = Moves
S51.Construct = Construct
S51.Channel = CHANNEL

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S51StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S51StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S51[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S51.Start()

return S51
