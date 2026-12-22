--!nonstrict
-- S06 Fennecho species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s06-1130).
--
-- Kit: Shared.Pets.AbilityKits.S06 (roster-1 "S06 Fennecho": radar sense and acrobatics, Tier 1, Rapid). Template: S50
-- Sevenbell plumbing, through the S35 baseline-A copy (cast-clock endings, G19). This module draws what is specific to
-- the species on top of the Cast Director's shared spectacle stack: the radar (the ears' ping, weak points on marked
-- enemies, radar rings, the radar screen, the pulse wall, the dark domain), the radar-ghost fox (a neon wireframe
-- afterimage that carries the acrobatics on avatar casts and the clones and the run on E and Q), the baton, the hero
-- meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S06FennechoNiagara, library "Fennecho") and the cast performance of the NextTen native fennec (rigid
-- Articulation groups re-posed at Character+2, after PetController's BulkMoveTo; the S50 seam). The avatar's body
-- belongs to the universal cast clip (AvatarCastAnimator); S06 attaches its hand-side effects to the casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S06". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- The hook (server op "markBonus"): abilityKit.hook.ping = { at, origin, radius, lifetime, enemies } when this cast's
-- acceptance pinged; CastVerb Mark targets carry the R/E/Q weak points; hits on a weak point carry weakPoint = true.
-- Ownership in motion: the baton and the ping leave the casting hand (avatar) or the ear tips / CastOrigin (pet) and
-- are re-read every frame until release; rings, pins, clones, the screen and the dome are planted on the server's
-- footprint parts and on the enemies' live positions.
-- Law 11: every construct and pooled mesh fades through GroundReaction.WarningFactor each frame.
--
-- Studio test entry: S06.Debug(), S06.LayerLog(), S06.WaitFreeze(), S06.Bench(), S06.Stats through the S06StudioBridge.

-- Studio test entry: S06.Debug(), S06.LayerLog(), S06.WaitFreeze(), S06.Bench() through the S06StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S06 = {}

local KIT_ID = "S06"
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
local Rig = optional(controllers, "AbilityRigDouble")
local MeshKitM = (function()
	local vfx = ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("Vfx")
	local m = vfx and vfx:FindFirstChild("MeshKit")
	if not m then
		return nil
	end
	local ok, r = pcall(require, m)
	return if ok then r else nil
end)()
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S06FennechoNiagara), registered as AbilityLibrary.Fennecho
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S06FennechoNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Fennecho = lib.Fennecho or entries
			Species = entries
		end
	end
end


local CollectionService = game:GetService("CollectionService")
local Tokens = nil
do
	local pets = SharedFolder:FindFirstChild("Pets")
	local module = pets and pets:FindFirstChild("FootprintTokens")
	if module then
		local ok, result = pcall(require, module)
		Tokens = if ok then result else nil
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 250, 228) -- kit core: white-hot, warm
local GREEN = Color3.fromRGB(64, 255, 136) -- kit saturated: radar green
local GREEN_HOT = Color3.fromRGB(170, 255, 200)
local TEAL = Color3.fromRGB(12, 52, 40) -- kit dark: deep radar teal (alpha-blended haze, the screen, outline shells)
local TEAL_MID = Color3.fromRGB(22, 96, 70)
local AMBER = Color3.fromRGB(255, 170, 40) -- kit complement: amber (weak points, the baton)
local AMBER_HOT = Color3.fromRGB(255, 220, 140)
local TINT = { emissive = GREEN, core = CORE, dark = TEAL }
local GREENTINT = TINT
local AMBERTINT = { emissive = AMBER, core = CORE, dark = TEAL }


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
local routed = false

-- ── Audio envelope hooks (no sounds yet; S06/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S06.SetAudioHook(fn)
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
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 12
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
	return h
end

local beamHolder
local function attachment(position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S06BeamAnchors"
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
		propFolder.Name = "S06Props"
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
		return model and model.Parent and model:GetPivot()
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S06BeamAnchors" } do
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

-- ── Cast performance: the AtlasPetRig body ───────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs
-- after it (Character + 2) and adds the species performance on top: every articulation group turns about its
-- own pivot, children follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X
-- right. Positive pitch raises the front of a group (nose up, foreleg forward); positive yaw turns it left.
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

local function blend(a, b, w)
	return a:Lerp(b, w)
end

-- Pose accumulator: add(name, cframe, weight) composes weighted rotations per group.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end


-- ── Cast performance: the avatar ───────────────────────────────────────────────────────────────
-- The universal avatar cast clip (AvatarCastAnimator, via CastDirector -> Pets.Pose) owns the player's body
-- (coordinator decision 29 Nov): S06 writes no avatar joints. On an avatar cast the acrobat is the radar-ghost fox.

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
		ping = kit.hook and kit.hook.ping, -- abilityKit.hook.ping (server op markBonus), nil when this cast did not ping
		constructs = {},
		highlights = 0,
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

local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or GREEN, outline = true, outlineColor = TEAL,
		size = Vector3.new(1, 0.104, 1) * 2 * r0, cframe = CFrame.new(0, -4096, 0) }, poolId)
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

-- ── Cast constructs: studded brick and lit props built from parts (dice, chips, cards, paw, slot machine) ──────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (Neon accent), core? (white-hot) }.

-- Soft-hero retrofit (G07, 10 Dec): construct parts are pooled kit meshes through the shared G06 stand-in below
-- (baton: BeamCylinder rod and grip, SphereShell caps; weak points and pins: GlassPane core, SphereShell halo,
-- BeamCylinder ticks). A refused mesh stays a Part. Each construct owns one pool castId, released in Destroy.
local PARK = CFrame.new(0, -4096, 0)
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
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name" }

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
		_name = spec.name, _kit = name, _thin = spec.thin }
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
	if not brick and material ~= Enum.Material.Neon then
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

local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S06Construct"
	kitSerial += 1
	self.poolId = "S06kit:" .. kitSerial
	for _, spec in specs do
		local kp = kitPart(spec, self.poolId)
		if kp then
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
	local real, realFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(real, p)
			table.insert(realFrames, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #real > 0 then
		Workspace:BulkMoveTo(real, realFrames, Enum.BulkMoveMode.FireCFrameChanged)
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

local constructs = setmetatable({}, { __mode = "k" }) -- live constructs (law 11 sweep)
local function construct(st, specs, scale, name, outline)
	local c = Construct.new(specs, scale, name, outline)
	st.constructs = st.constructs or {}
	table.insert(st.constructs, c)
	constructs[c] = st
	return c
end

-- Samples the construct's centre, the given point and four corners of its footprint (at its scale), so a part that
-- reaches into a warning fades even when the centre is outside.
local CORNERS = { Vector3.new(0.6, 0, 0.6), Vector3.new(-0.6, 0, 0.6), Vector3.new(0.6, 0, -0.6), Vector3.new(-0.6, 0, -0.6) }
local function law11Construct(c, position)
	local centre = c.frame.Position
	local k = math.min(warningOpacity(position or centre), warningOpacity(centre))
	local near = k < 1
	if not near then
		for _, o in CORNERS do
			if warningOpacity(centre + o * c.scale) < 1 then
				near = true
				break
			end
		end
	end
	-- Per part (law 11 at part level): any part whose own centre is inside a live warning keeps <= 35% opacity.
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


-- ── Cast performance: the skinned FennechoRig (cloud v250), with the NextTen native body as a fallback ─────────
-- Performance channels -> FennechoRig bones with weights (the S13 HaildrumRig seam). Deltas are model-space rotations
-- (-Z forward, +X right, positive pitch raises the front) composed with the same model-pivot basis PetController's
-- setBone uses: multiplied onto the bones BodyPlanPose drives this frame (profile.drives), written absolutely on the
-- others and reset when no cast poses them. `motion.root` (whole-body flips, hops and spins) composes onto Body, the
-- skeleton root. L is the creature's left (-X). A native body (Articulation groups) maps channels through NATIVE.
local BONE_MAP = {
	body = { { "Body", 1 } },
	neck = { { "Head", 0.5 } },
	head = { { "Head", 1 } },
	earL = { { "TuningEarL", 1 } },
	earR = { { "TuningEarR", 1 } },
	foreL = { { "FrontL", 1 }, { "FrontLowerL", 0.35 } },
	foreR = { { "FrontR", 1 }, { "FrontLowerR", 0.35 } },
	hindL = { { "HindL", 1 }, { "HindLowerL", 0.3 } },
	hindR = { { "HindR", 1 }, { "HindLowerR", 0.3 } },
	tailBase = { { "TailBase", 1 } },
	tail = { { "TailBase", 0.45 }, { "TailArc", 0.8 } },
}
local NATIVE = {
	body = "Body", neck = "Neck", head = "Head", earL = "TuningEarL", earR = "TuningEarR", foreL = "ForelegL",
	foreR = "ForelegR", hindL = "HindlegL", hindR = "HindlegR", tailBase = "TailBase", tail = "TailBrush",
}
S06.BoneMap = BONE_MAP
S06.NativeMap = NATIVE

local BodyPlanPose = nil
do
	local pets = SharedFolder:FindFirstChild("Pets")
	local module = pets and pets:FindFirstChild("BodyPlanPose")
	if module then
		local ok, result = pcall(require, module)
		BodyPlanPose = if ok then result else nil
	end
end

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local boneRigs = setmetatable({}, { __mode = "k" })
local function boneRigFor(model)
	local cached = boneRigs[model]
	if cached ~= nil then
		return cached or nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		boneRigs[model] = false
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, p = pcall(BodyPlanPose.Get, species)
		profile = ok and p or nil
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, touched = {}, bones = bones, driven = driven }
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	boneRigs[model] = rig
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			local local_ = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * local_
			else
				entry.bone.Transform = if seen[entry.bone] then entry.bone.Transform * local_ else local_
				rig.touched[entry.bone] = true
				seen[entry.bone] = true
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

local function isBoneRig(model)
	return model and not model:FindFirstChild("Articulation") and boneRigFor(model) ~= nil
end

-- Body pivot in model space (the native root motion's pivot); bone rigs turn about the Body bone itself.
local function bodyPivot(model)
	if not model or isBoneRig(model) then
		return Vector3.zero
	end
	local rig = rigOf(model)
	if not rig then
		return Vector3.new(0, 1.5, 0)
	end
	if not rig.bodyPivot then
		local g = rig.byName[NATIVE.body]
		local mf = model.PrimaryPart.CFrame
		rig.bodyPivot = if g then mf:PointToObjectSpace(g.pivot.Position) else Vector3.new(0, 1.5, 0)
	end
	return rig.bodyPivot
end

-- motion: channel-keyed deltas plus root/rootPivot, built by a move's perform().
local function applyPerformance(model, motion)
	local rig = boneRigFor(model)
	if rig and not model:FindFirstChild("Articulation") then
		local deltas = {}
		for key, cf in motion do
			if key ~= "root" and key ~= "rootPivot" and typeof(cf) == "CFrame" then
				deltas[key] = cf
			end
		end
		if motion.root then
			deltas.body = motion.root * (deltas.body or CFrame.identity)
		end
		reposeBones(rig, deltas)
		return
	end
	local native = { root = motion.root, rootPivot = motion.rootPivot }
	for key, cf in motion do
		if key ~= "root" and key ~= "rootPivot" then
			native[NATIVE[key] or key] = cf
		end
	end
	applyPose(model, native)
end

local function releasePerformance(model)
	local rig = boneRigs[model]
	if rig then
		reposeBones(rig, {})
	end
end

-- A socket's world position: an Attachment or a Bone (the skinned rig's sockets are bones).
local function socketPos(model, name)
	local found = model and model:FindFirstChild(name, true)
	if not found then
		return nil
	end
	if found:IsA("Attachment") then
		return found.WorldPosition
	elseif found:IsA("Bone") then
		return found.TransformedWorldCFrame.Position
	end
	return nil
end


-- ── Enemies on this client (BatEnemy models, keyed by EnemyId) ──────────────────────────────────────
local ENEMY_TAG = "BatEnemy"
local enemyById = {}
local function enemyModel(id)
	if id == nil then
		return nil
	end
	local m = enemyById[id]
	if m and m.Parent and m:GetAttribute("EnemyId") == id then
		return m
	end
	for _, model in CollectionService:GetTagged(ENEMY_TAG) do
		local eid = model:GetAttribute("EnemyId")
		if eid ~= nil then
			enemyById[eid] = model
		end
	end
	m = enemyById[id]
	return if m and m.Parent then m else nil
end

local function enemyRoot(model)
	local root = model and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart)
	return if root and root:IsA("BasePart") then root else nil
end

local function enemyHeight(model)
	local h = model and tonumber(model:GetAttribute("EnemyHeight"))
	if h then
		return h
	end
	local scale = model and tonumber(model:GetAttribute("EnemyRigScale")) or 1
	return 5 * scale
end

-- Live enemies whose centre is inside a placed footprint (FootprintTokens.Contains on the described footprint).
local function enemiesIn(fp, pad)
	local out = {}
	if type(fp) ~= "table" or not Tokens then
		return out
	end
	for _, model in CollectionService:GetTagged(ENEMY_TAG) do
		local root = enemyRoot(model)
		local id = model:GetAttribute("EnemyId")
		if root and id ~= nil and model.Parent and (model:GetAttribute("EnemyHp") or 1) > 0 then
			local ok, inside = pcall(Tokens.Contains, fp, root.Position, pad or 0)
			if ok and inside then
				local hull = model:FindFirstChild("EnemyQueryHull", true)
				table.insert(out, { id = id, model = model, root = root, hull = if hull and hull:IsA("BasePart") then hull else nil })
			end
		end
	end
	table.sort(out, function(a, b)
		return tostring(a.id) < tostring(b.id)
	end)
	return out
end

-- Green outline on an enemy for a window of the cast clock ("shows the target's outline in green"). Highlights are
-- capped per cast (design budget 12; S06 uses at most 8).
local function outline(st, model, t0, t1, color, fill)
	if not model or st.highlights >= 8 then
		return
	end
	st.highlights += 1
	local hl = Instance.new("Highlight")
	hl.Name = "S06Outline"
	hl.FillColor = color or GREEN
	hl.FillTransparency = 1
	hl.OutlineColor = color or GREEN
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = model
	hl.Parent = propParent()
	st.extra = st.extra or {}
	table.insert(st.extra, hl)
	addLayer(st, function(t)
		local k = envelope(t, t0, t1, 0.05, 0.2)
		hl.OutlineTransparency = 1 - 0.95 * k
		hl.FillTransparency = 1 - (fill or 0) * k
		hl.Enabled = k > 0.01 and model.Parent ~= nil
		return t < t1
	end)
end

-- ── Weak points (the hook): a glowing amber reticle on every enemy that carries this fox's Mark ────────────
-- Fed by abilityKit.hook.ping (pinged ids and lifetime) and by CastVerb Mark targets of S06 casts. Module-level, so a
-- weak point outlives the cast that placed it, up to its server lifetime.
local weak = {} -- [enemyId] = { untilAt, construct, burnUntil, flashAt }
local WEAK = {
	{ name = "Core", shape = Enum.PartType.Block, size = Vector3.new(0.55, 0.55, 0.55), cf = CFrame.Angles(0, math.rad(45), math.rad(45)), color = AMBER, material = Enum.Material.Neon, glow = true },
	{ name = "Halo", shape = Enum.PartType.Ball, size = Vector3.new(1.0, 1.0, 1.0), cf = CFrame.identity, color = AMBER, material = Enum.Material.Neon, alpha = 0.7 },
	{ name = "TickN", shape = Enum.PartType.Block, size = Vector3.new(0.12, 0.42, 0.12), cf = CFrame.new(0, 0.95, 0), color = GREEN, material = Enum.Material.Neon },
	{ name = "TickS", shape = Enum.PartType.Block, size = Vector3.new(0.12, 0.42, 0.12), cf = CFrame.new(0, -0.95, 0), color = GREEN, material = Enum.Material.Neon },
	{ name = "TickE", shape = Enum.PartType.Block, size = Vector3.new(0.42, 0.12, 0.12), cf = CFrame.new(0.95, 0, 0), color = GREEN, material = Enum.Material.Neon },
	{ name = "TickW", shape = Enum.PartType.Block, size = Vector3.new(0.42, 0.12, 0.12), cf = CFrame.new(-0.95, 0, 0), color = GREEN, material = Enum.Material.Neon },
}

local function markWeak(id, lifetime, now)
	if id == nil then
		return
	end
	local w = weak[id]
	local untilAt = now + (lifetime or 2.5)
	if w then
		w.untilAt = math.max(w.untilAt, untilAt)
		w.flashAt = now
		return
	end
	weak[id] = { untilAt = untilAt, flashAt = now }
end

local function burnWeak(id, untilAt)
	local w = weak[id]
	if w then
		w.burnUntil = math.max(w.burnUntil or 0, untilAt)
	end
end

local function weakPosition(model)
	local root = enemyRoot(model)
	if not root then
		return nil
	end
	-- Above the head (a floating target glyph, its bottom well over floor + 3), a little toward the camera.
	local p = root.Position + UP * (enemyHeight(model) * 0.5 + 2.2)
	local camera = Workspace.CurrentCamera
	if camera then
		p += unitFlat(camera.CFrame.Position - p) * 1.4
	end
	return p
end

local function stepWeak(now)
	for id, w in weak do
		local model = enemyModel(id)
		if now > w.untilAt or not model or (model:GetAttribute("EnemyHp") or 1) <= 0 then
			if w.construct then
				w.construct:Destroy()
			end
			weak[id] = nil
			continue
		end
		local pos = weakPosition(model)
		if not pos then
			continue
		end
		if not w.construct then
			w.construct = Construct.new(WEAK, 1.4, "S06WeakPoint")
		end
		local c = w.construct
		local burning = (w.burnUntil or 0) > now
		local flash = 1 - window(now, w.flashAt or 0, (w.flashAt or 0) + 0.35)
		local pulse = 0.5 + 0.5 * math.sin(now * 9)
		local appear = easeOut(window(now, (w.flashAt or now) - 0.01, (w.flashAt or now) + 0.15), 2)
		local fade = window(now, w.untilAt - 0.3, w.untilAt)
		c:SetScale((if burning then 4.6 else 1.4) * (0.4 + 0.6 * appear) * (1 + 0.25 * flash))
		c:PivotTo(cameraFacing(pos) * CFrame.Angles(0, 0, now * 1.5))
		c:SetGlow(if burning then 0.6 + 0.4 * pulse else 0.25 * pulse + 0.75 * flash)
		c:SetAlpha(fade)
		law11Construct(c, pos)
	end
end

local function clearWeak()
	for id, w in weak do
		if w.construct then
			w.construct:Destroy()
		end
		weak[id] = nil
	end
end

-- ── The radar-ghost fox: a neon wireframe afterimage (body, head, the big ears, legs and brush) ─────────────────
-- Local frame at k = 1: studs, -Z forward, feet on y = 0. Translucent radar green with an outline Highlight; the eyes
-- and the ear tips glow amber and white.
local GHOST = {
	{ name = "Body", size = Vector3.new(1.3, 1.2, 2.6), cf = CFrame.new(0, 1.55, 0.1), color = GREEN, alpha = 0.55 },
	{ name = "Chest", size = Vector3.new(1.15, 1.15, 0.9), cf = CFrame.new(0, 1.75, -1.15) * CFrame.Angles(math.rad(12), 0, 0), color = GREEN, alpha = 0.5 },
	{ name = "Head", size = Vector3.new(1.25, 1.05, 1.15), cf = CFrame.new(0, 2.65, -1.75), color = GREEN, alpha = 0.45 },
	{ name = "Snout", size = Vector3.new(0.55, 0.45, 0.75), cf = CFrame.new(0, 2.45, -2.55), color = GREEN, alpha = 0.45 },
	{ name = "EarL", size = Vector3.new(0.55, 1.75, 0.18), cf = CFrame.new(-0.5, 3.75, -1.6) * CFrame.Angles(0, 0, math.rad(18)), color = GREEN_HOT, alpha = 0.3, glow = true },
	{ name = "EarR", size = Vector3.new(0.55, 1.75, 0.18), cf = CFrame.new(0.5, 3.75, -1.6) * CFrame.Angles(0, 0, math.rad(-18)), color = GREEN_HOT, alpha = 0.3, glow = true },
	{ name = "TipL", size = Vector3.new(0.3, 0.3, 0.3), cf = CFrame.new(-0.78, 4.6, -1.6), color = CORE, glow = true },
	{ name = "TipR", size = Vector3.new(0.3, 0.3, 0.3), cf = CFrame.new(0.78, 4.6, -1.6), color = CORE, glow = true },
	{ name = "EyeL", size = Vector3.new(0.22, 0.16, 0.1), cf = CFrame.new(-0.3, 2.8, -2.33), color = AMBER, glow = true },
	{ name = "EyeR", size = Vector3.new(0.22, 0.16, 0.1), cf = CFrame.new(0.3, 2.8, -2.33), color = AMBER, glow = true },
	{ name = "LegFL", size = Vector3.new(0.32, 1.2, 0.32), cf = CFrame.new(-0.42, 0.6, -1.05), color = GREEN, alpha = 0.5 },
	{ name = "LegFR", size = Vector3.new(0.32, 1.2, 0.32), cf = CFrame.new(0.42, 0.6, -1.05), color = GREEN, alpha = 0.5 },
	{ name = "LegHL", size = Vector3.new(0.36, 1.2, 0.36), cf = CFrame.new(-0.45, 0.6, 1.0), color = GREEN, alpha = 0.5 },
	{ name = "LegHR", size = Vector3.new(0.36, 1.2, 0.36), cf = CFrame.new(0.45, 0.6, 1.0), color = GREEN, alpha = 0.5 },
	{ name = "Brush", size = Vector3.new(0.7, 0.7, 2.1), cf = CFrame.new(0, 2.0, 2.0) * CFrame.Angles(math.rad(28), 0, 0), color = GREEN_HOT, alpha = 0.4 },
}
for _, spec in GHOST do
	spec.material = Enum.Material.Neon
end
local GHOST_SCALE = 1.25

-- Soft-hero retrofit (G07, 10 Dec): the ghost is a copy of the pet's own FennechoRig mesh (AbilityRigDouble), its
-- texture stripped and drawn in translucent radar-green Neon with the same outline Highlight, behind the Construct
-- interface (PivotTo, SetScale, SetAlpha, SetGlow, law 11). One frozen snapshot per client, copied per ghost. The block
-- ghost stays as the fallback when no S06 companion with a mesh body is in the workspace.
local GHOST_TOP = 4.6 -- ear-tip height of the block ghost at k = 1: the rig copy is scaled to it
local ghostSnap = nil
local ghostTried = 0
local GhostRig = setmetatable({}, { __index = Construct })
GhostRig.__index = GhostRig

local function ghostSource(st)
	if ghostSnap or not Rig or os.clock() - ghostTried < 2 then
		return ghostSnap
	end
	ghostTried = os.clock()
	local model = st and (st.model or companionModel(st.userId))
	if not (model and model.PrimaryPart) then
		local folder = Workspace:FindFirstChild("EchowingCompanions")
		for _, m in (if folder then folder:GetChildren() else {}) do
			if m:IsA("Model") and m:GetAttribute("SpeciesId") == KIT_ID and m.PrimaryPart then
				model = m
				break
			end
		end
	end
	if not (model and model.PrimaryPart) then
		return nil
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "S06RadarGhost" })
	if not ok or not snap or snap.kind ~= "mesh" or snap.height < 0.5 then
		return nil
	end
	for _, d in snap.model:GetDescendants() do
		if d:IsA("SurfaceAppearance") or d:IsA("Decal") or d:IsA("Texture") then
			d:Destroy()
		end
	end
	for _, e in snap.parts do
		if e.part:IsA("MeshPart") then
			e.part.TextureID = ""
		end
		e.part.Material = Enum.Material.Neon
		e.part.Color = GREEN
		e.alpha = 0.5
	end
	ghostSnap = snap
	return snap
end

local function rigGhost(st, scale)
	local snap = ghostSource(st)
	if not snap then
		return nil
	end
	local ok, d = pcall(Rig.Copy, snap, { parent = propParent(), name = "S06RadarGhost" })
	if not ok or not d then
		return nil
	end
	local self = setmetatable({ parts = {}, specs = {}, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0, d = d, model = d.model, rig = true }, GhostRig)
	for i, e in d.parts do
		self.parts[i] = e.part
		self.specs[i] = { alpha = e.alpha }
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = GREEN
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = d.model
	self.highlight = hl
	self:SetScale(scale or GHOST_SCALE)
	st.constructs = st.constructs or {}
	table.insert(st.constructs, self)
	constructs[self] = st
	return self
end

function GhostRig:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	self.rigK = GHOST_TOP * k / self.d.height
	self:PivotTo(self.frame, true)
end

function GhostRig:PivotTo(frame, force)
	if not force and frame == self.frame then
		return
	end
	self.frame = frame
	Rig.Place(self.d, frame, self.rigK)
end

-- Glow lifts the whole body toward the hot green (the block ghost lit its ears, eyes and tips).
function GhostRig:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - (self.glow or -1)) < 0.03 then
		return
	end
	self.glow = g
	local c = GREEN:Lerp(GREEN_HOT, 0.6 * g)
	for _, p in self.parts do
		p.Color = c
	end
end

function GhostRig:Destroy()
	if self.d then
		Rig.Destroy(self.d)
		self.d, self.model = nil, nil
	end
end

local function ghost(st, scale)
	local g = rigGhost(st, scale) or construct(st, GHOST, scale or GHOST_SCALE, "S06RadarGhost", GREEN)
	if g.highlight then
		g.highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		g.highlight.OutlineTransparency = 0.1
	end
	g:SetAlpha(1)
	return g
end

-- Ghost frame at a floor point facing `look`, with an optional body roll (flip) about its middle.
local function ghostFrame(floor, look, pitch, yaw, lift, scale)
	local s = scale or GHOST_SCALE
	local mid = 1.6 * s
	return CFrame.lookAlong(floor + UP * ((lift or 0) + mid), look) * CFrame.Angles(math.rad(pitch or 0), math.rad(yaw or 0), 0) * CFrame.new(0, -mid, 0)
end

-- ── Caster sockets: ear tips (pet), the casting hand (avatar) ─────────────────────────────────────────
local function earTips(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local l, r = socketPos(model, "TuningTipL"), socketPos(model, "TuningTipR")
		if l and r then
			return l, r
		end
		local c = socketPos(model, "CastOrigin")
		if c then
			return c + UP, c + UP
		end
		return nil
	end
	local character = select(1, avatarParts(st.userId))
	local head = character and character:FindFirstChild("Head")
	if head then
		local right = head.CFrame.RightVector
		return head.Position + UP * 1 - right * 0.6, head.Position + UP * 1 + right * 0.6
	end
	return nil
end

local function castSocket(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local socket = socketPos(model, "CastOrigin")
		if socket then
			return socket
		end
		local root = casterRoot(st)
		return root and root.Position + UP
	end
	local _, hand, root = avatarParts(st.userId)
	if hand then
		return hand.Position
	end
	return root and root.Position or (st.origin or Vector3.zero) + UP * 2
end

local function casterFloor(st)
	local root = casterRoot(st)
	return floorBelow(if root then root.Position else (st.origin or Vector3.zero))
end

-- ── Shared hero pieces ───────────────────────────────────────────────────────────────────────────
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

local function partCentre(st, part)
	local fp = partFootprint(st, part)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin)
end

local LIB = "Fennecho" -- species Niagara library (S06FennechoNiagara, registered at module start)
local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

-- An upright radar ring standing on the floor at `at` (its bottom on the floor), facing the camera: diameter `d`
-- (= its height), a green neon band with a white-hot inner ring, flashing in at t0 and thinning out over `life`.
local function radarRing(st, at, d, t0, life, poolId)
	local band = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(d, 0.12 * d, d), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local core = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(d * 0.84, 0.06 * d, d * 0.84), cframe = CFrame.new(0, -4096, 0) }, poolId)
	-- The dark value: a deep teal haze filling the ring (alpha blended, >= 8.5 across so it stands, never floor art).
	local hd = math.max(8.5, 0.8 * d)
	local haze = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.5, size = Vector3.one * hd, cframe = CFrame.new(0, -4096, 0) }, poolId)
	life = life or 0.32
	return function(t)
		if t < t0 then
			hide(band)
			hide(core)
			hide(haze)
			return true
		end
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + 0.07), 2)
		local dd = d * (0.55 + 0.45 * grow)
		local camera = Workspace.CurrentCamera
		local look = if camera then unitFlat(camera.CFrame.Position - at, -st.direction) else -st.direction
		local frame = CFrame.lookAlong(at + UP * (dd * 0.5), look) * CFrame.Angles(math.pi / 2, 0, 0)
		local law = warningOpacity(at)
		if band then
			band:SetSize(Vector3.new(dd, 0.12 * d * (1 - 0.5 * k), dd))
			band:SetColor(CORE:Lerp(GREEN_HOT, window(t, t0 + life * 0.55, t0 + life))) -- white-hot band, its green carried by the outline and haze
			band:PivotTo(frame)
			band:SetTransparency(fadeTo(clamp01(k ^ 1.5), law))
		end
		if core then
			core:SetSize(Vector3.new(dd * 0.84, 0.1 * d * (1 - 0.6 * k), dd * 0.84))
			core:PivotTo(frame)
			core:SetTransparency(fadeTo(clamp01(k * 1.3), law))
		end
		if haze then
			haze:SetSize(Vector3.one * hd * (0.6 + 0.4 * grow))
			haze:PivotTo(CFrame.new(at + UP * (dd * 0.5)))
			haze:SetTransparency(fadeTo(clamp01(0.45 + 0.55 * k), law))
		end
		stamp(st, "radarRing", dd * (1 - k))
		if k >= 1 then
			free(st, band)
			free(st, core)
			free(st, haze)
			return false
		end
		return true
	end
end

-- F's ring burst: a stack of rings shooting up 12 tall from the bounce point (ConeRings, apex on the floor), a white
-- core spine and a deep teal haze, distinct from the M1's single upright radar ring.
local function ringBurst(st, at, h, t0, poolId)
	local rings = mesh(st, "ConeRings", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(h * 0.75, h, h * 0.75), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local spine = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.4, h, 1.4), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local haze = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.5, size = Vector3.one * 9, cframe = CFrame.new(0, -4096, 0) }, poolId)
	return function(t)
		if t < t0 then
			hide(rings)
			hide(spine)
			hide(haze)
			return true
		end
		local k = window(t, t0, t0 + 0.45)
		local grow = easeOut(window(t, t0, t0 + 0.08), 2)
		local law = warningOpacity(at)
		if rings then
			rings:SetColor(CORE:Lerp(GREEN_HOT, window(t, t0 + 0.2, t0 + 0.45)))
			rings:SetSize(Vector3.new(h * 0.75 * (0.6 + 0.6 * k), math.max(0.3, h * grow), h * 0.75 * (0.6 + 0.6 * k)))
			rings:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * 5, 0))
			rings:SetTransparency(fadeTo(clamp01(k ^ 1.4), law))
		end
		if spine then
			spine:SetSize(Vector3.new(1.4 * (1 - 0.7 * k), math.max(0.3, h * 1.05 * grow), 1.4 * (1 - 0.7 * k)))
			spine:PivotTo(CFrame.new(at))
			spine:SetTransparency(fadeTo(clamp01(k * 1.3), law))
		end
		if haze then
			haze:SetSize(Vector3.one * (9 + 3 * k))
			haze:PivotTo(CFrame.new(at + UP * (h * 0.45)))
			haze:SetTransparency(fadeTo(clamp01(0.45 + 0.55 * k), law))
		end
		stamp(st, "ringBurst", h * grow * (1 - k))
		if k >= 1 then
			free(st, rings)
			free(st, spine)
			free(st, haze)
			return false
		end
		return true
	end
end

-- A deep teal haze ball (the dark value) behind a strike, standing (>= 8.5 across).
local function hazeBall(st, at, d, t0, life, poolId)
	local h = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.4, size = Vector3.one * d, cframe = CFrame.new(0, -4096, 0) }, poolId)
	return function(t)
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t0 + (life or 0.6))
		if h then
			h:SetSize(Vector3.one * d * (0.7 + 0.4 * easeOut(k, 2)))
			h:PivotTo(CFrame.new(at))
			h:SetTransparency(fadeTo(clamp01(0.35 + 0.65 * k), warningOpacity(at)))
		end
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A white-hot strike flash at a point: a camera-facing star, the species StrikeFlash bake and a cut cross.
local function strikeFlash(st, at, size, t0, poolId)
	local star = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = true, outlineColor = TEAL, size = Vector3.new(size, size, size * 0.12), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local cut = mesh(st, "CutX", { material = Enum.Material.Neon, color = GREEN_HOT, outline = false, size = Vector3.new(size * 1.3, size * 1.3, size * 0.05), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local fired = false
	return function(t)
		if t < t0 then
			hide(star)
			hide(cut)
			return true
		end
		if not fired then
			fired = true
			cue("Strike", st, at)
			if not speciesBurst(st, "StrikeFlash", { at = cameraFacing(at), size = size * 1.4, lifetime = 0.6, color = AMBERTINT }) then
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(at), size = size, lifetime = 0.4, color = AMBERTINT }, poolId)
			end
		end
		local k = window(t, t0, t0 + 0.28)
		local law = warningOpacity(at)
		local f = cameraFacing(at)
		if star then
			star:SetSize(Vector3.new(size, size, size * 0.12) * (0.5 + 0.7 * easeOut(window(t, t0, t0 + 0.05), 2)) * (1 - 0.4 * k))
			star:PivotTo(f * CFrame.Angles(0, math.pi, t * 2))
			star:SetTransparency(fadeTo(clamp01(k ^ 1.2), law))
		end
		if cut then
			cut:SetSize(Vector3.new(size * 1.3, size * 1.3, size * 0.05) * (0.6 + 0.6 * k))
			cut:PivotTo(f * CFrame.Angles(0, math.pi, 0))
			cut:SetTransparency(fadeTo(clamp01(0.1 + k), law))
		end
		stamp(st, "strikeFlash", size * (1 - k))
		if k >= 1 then
			free(st, star)
			free(st, cut)
			return false
		end
		return true
	end
end

-- A strike line between two points (CutLine along X): white core over a green sheath, flashing in and thinning.
local function strikeLine(st, a, b, t0, life, poolId)
	local sheath = mesh(st, "CutLine", { material = Enum.Material.Neon, color = GREEN, outline = false, size = Vector3.new(1, 1.4, 1.4), cframe = CFrame.new(0, -4096, 0) }, poolId)
	local core = mesh(st, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1, 0.7, 0.7), cframe = CFrame.new(0, -4096, 0) }, poolId)
	life = life or 0.6
	return function(t)
		if t < t0 then
			hide(sheath)
			hide(core)
			return true
		end
		local k = window(t, t0, t0 + life)
		local draw = easeOut(window(t, t0, t0 + 0.06), 2)
		local d = b - a
		local len = math.max(0.5, d.Magnitude * draw)
		local dir = if d.Magnitude > 1e-3 then d.Unit else st.direction
		local frame = CFrame.lookAlong(a + dir * (len * 0.5), dir) * CFrame.Angles(0, math.pi / 2, 0)
		local law = math.min(warningOpacity(a), warningOpacity(b))
		if sheath then
			sheath:SetSize(Vector3.new(len, 1.6 * (1 - 0.7 * k), 1.6 * (1 - 0.7 * k)))
			sheath:PivotTo(frame)
			sheath:SetTransparency(fadeTo(clamp01(0.15 + k), law))
		end
		if core then
			core:SetSize(Vector3.new(len, 0.8 * (1 - 0.7 * k), 0.8 * (1 - 0.7 * k)))
			core:PivotTo(frame)
			core:SetTransparency(fadeTo(clamp01(k * 1.2), law))
		end
		stamp(st, "strikeLine", len * (1 - k))
		if k >= 1 then
			free(st, sheath)
			free(st, core)
			return false
		end
		return true
	end
end

-- ── The ear ping (hook): two range rings snap out from the fox across the ping radius, EarPing bake, and every
-- pinged enemy gains its weak point as the front reaches it.
local function pingLayer(st)
	local ping = st.ping
	if type(ping) ~= "table" then
		return
	end
	local radius = ping.radius or 40
	local lifetime = ping.lifetime or 2.5
	local t0 = st.windupAt
	local floor = casterFloor(st)
	local rings = {}
	for i = 1, 2 do
		rings[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = if i == 1 then GREEN else CORE, outline = false, size = Vector3.new(4, 0.5, 4), cframe = CFrame.new(0, -4096, 0) })
	end
	local pending = {}
	for _, id in ping.enemies or {} do
		pending[id] = true
	end
	local fired = false
	addLayer(st, function(t)
		if not fired then
			fired = true
			cue("EarPing", st, floor)
			local l, r = earTips(st)
			if l then
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(l), size = 2.4, lifetime = 0.25, color = GREENTINT })
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(r), size = 2.4, lifetime = 0.25, color = GREENTINT })
			end
			speciesBurst(st, "EarPing", { at = cameraFacing(floor), size = 30, lifetime = 0.8, color = GREENTINT })
		end
		local alive = false
		for i, h in rings do
			local k = window(t, t0 + (i - 1) * 0.1, t0 + (i - 1) * 0.1 + 0.6)
			if h then
				local rr = 2 + (radius - 2) * easeOut(k, 1.8)
				h:SetSize(Vector3.new(2 * rr, 0.5 * (1 - k) + 0.1, 2 * rr))
				h:PivotTo(CFrame.new(floor + UP * 3.4)) -- at ear height: a sonar ring, not floor art (law 10)
				h:SetTransparency(fadeTo(clamp01(0.15 + k ^ 1.4), warningOpacity(floor)))
				if k >= 1 then
					free(st, h)
					rings[i] = nil
				else
					alive = true
				end
			end
		end
		local front = 2 + (radius - 2) * easeOut(window(t, t0, t0 + 0.6), 1.8)
		local now = serverNow()
		for id in pending do
			local model = enemyModel(id)
			local root = enemyRoot(model)
			if not root or flat(root.Position - floor).Magnitude <= front then
				pending[id] = nil
				markWeak(id, lifetime - (t - t0), now)
			end
		end
		stamp(st, "earPing", front)
		return alive or next(pending) ~= nil and t < t0 + 1
	end)
end


-- ── Pet performance channels ─────────────────────────────────────────────────────────────────────
-- Performance data is keyed by anatomical channel (body, neck, head, earL/R, foreL/R, hindL/R, tailBase, tail);
-- applyPerformance maps channels to FennechoRig bones (BONE_MAP) or native groups (NATIVE). A retarget is a map edit.
local function pose(motion, channel, cf, w)
	poseAdd(motion, channel, cf, w)
end

-- World direction to model space (for root translations toward a world point).
local function toModel(st, v)
	local model = st.model
	if model and model.Parent then
		return model:GetPivot():VectorToObjectSpace(v)
	end
	return v
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

local function earsUp(motion, w)
	pose(motion, "earL", rot(-18, 0, 14), w)
	pose(motion, "earR", rot(-18, 0, -14), w)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Hit points for a beat: live enemies inside the footprint, else points spread over it.
local function hitPoints(st, fp, fallbackCount)
	local list = {}
	for _, e in enemiesIn(fp, 1) do
		table.insert(list, { pos = floorBelow(e.root.Position), model = e.model, id = e.id })
		if #list >= 6 then
			break
		end
	end
	if #list > 0 or type(fp) ~= "table" then
		return list
	end
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local right = rightOf(dir)
	local n = fallbackCount or 3
	for i = 1, n do
		local p
		if fp.kind == "fan" then
			local half = math.rad((fp.angle or 120) * 0.5) * 0.7
			local a = if n == 1 then 0 else -half + (i - 1) / (n - 1) * half * 2
			p = origin + (dir * math.cos(a) + right * math.sin(a)) * (fp.radius or 24) * 0.6
		elseif fp.kind == "lane" then
			p = origin + dir * (fp.length or 40) * (0.3 + 0.55 * (i - 1) / math.max(1, n - 1)) + right * ((i % 2) * 2 - 1) * (fp.width or 14) * 0.18
		elseif fp.anchorCaster then
			local a = (i - 1) / n * math.pi * 2
			p = origin + (dir * math.cos(a) + right * math.sin(a)) * (fp.radius or 14) * 0.6
		else
			p = if i == 1 then origin else origin + (dir * math.cos(i * 2.1) + right * math.sin(i * 2.1)) * (fp.radius or 14) * 0.5
		end
		table.insert(list, { pos = floorBelow(p) })
	end
	return list
end

-- A spinning acrobat's arc (CrescentThick, flat in XZ, bulging toward -Z): the kick or heel sweep's swoosh.
local function swoosh(st, centre, look, radius, t0, life, tilt, spin)
	local sheath = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(2 * radius, 1.2, radius), cframe = CFrame.new(0, -4096, 0) })
	local core = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2 * radius * 0.92, 0.7, radius * 0.9), cframe = CFrame.new(0, -4096, 0) })
	return function(t)
		if t < t0 then
			hide(sheath)
			hide(core)
			return true
		end
		local k = window(t, t0, t0 + life)
		local frame = CFrame.lookAlong(centre, look) * CFrame.Angles(math.rad(tilt or 0), math.rad((spin or 0) * k), 0)
		local law = warningOpacity(centre)
		for i, m in { sheath, core } do
			if m then
				local s = 0.75 + 0.35 * easeOut(k, 2)
				m:SetSize((if i == 1 then Vector3.new(2 * radius, 1.2, radius) else Vector3.new(2 * radius * 0.92, 0.7, radius * 0.9)) * s)
				m:PivotTo(frame)
				m:SetTransparency(fadeTo(clamp01(k ^ 1.3 + (if i == 2 then 0.1 else 0)), law))
			end
		end
		stamp(st, "swoosh", radius * (1 - k))
		if k >= 1 then
			free(st, sheath)
			free(st, core)
			return false
		end
		return true
	end
end

-- The baton: an amber rod with radar-green caps and a white-hot middle grip.
local BATON = {
	{ name = "Rod", shape = Enum.PartType.Cylinder, size = Vector3.new(3.2, 0.42, 0.42), cf = CFrame.identity, color = AMBER, material = Enum.Material.Neon, glow = true, kit = "BeamCylinder" },
	{ name = "Grip", shape = Enum.PartType.Cylinder, size = Vector3.new(0.7, 0.5, 0.5), cf = CFrame.identity, color = CORE, material = Enum.Material.Neon, kit = "BeamCylinder" },
	{ name = "CapA", shape = Enum.PartType.Ball, size = Vector3.new(0.7, 0.7, 0.7), cf = CFrame.new(1.65, 0, 0), color = GREEN, material = Enum.Material.Neon },
	{ name = "CapB", shape = Enum.PartType.Ball, size = Vector3.new(0.7, 0.7, 0.7), cf = CFrame.new(-1.65, 0, 0), color = GREEN, material = Enum.Material.Neon },
}

-- M1 · Ear flick. A four-hit acrobatic string. Each hit lands on a radar ring 10 tall at the target with its outline lit
-- green: 1 flip kick (forward somersault, crescent swoosh), 2 spinning heel (a full turn, flat swoosh around the fox),
-- 3 thrown baton that ricochets out and back down the short lane, 4 handspring finisher (ring 14, a white strike column
-- 15 tall). On a pet cast the fennec itself flips; on an avatar cast the radar-ghost fox does, from the casting hand.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	if beat == 2 then
		fp = table.clone(fp)
		fp.anchorCaster = true
	end
	local dir = st.direction
	local landT = st.contactAt
	local points = hitPoints(st, st.footprint, if beat == 4 then 1 else 3)
	local ringD = if st.finisher then 16 else 10.5
	for i, p in points do
		local t0 = landT + (i - 1) * 0.02
		if beat == 3 then
			-- The baton's front reaches each point on the sweep clock.
			local sweep = (type(st.footprint) == "table" and st.footprint.sweep) or { duration = 0.15 }
			local len = (type(st.footprint) == "table" and st.footprint.length) or 40
			local o = (type(st.footprint) == "table" and typeof(st.footprint.origin) == "Vector3") and st.footprint.origin or p.pos
			t0 = landT + clamp01(flat(p.pos - o):Dot(dir) / len) * sweep.duration
		end
		addLayer(st, radarRing(st, p.pos, ringD, t0, if st.finisher then 0.45 else 0.32))
		if p.model then
			outline(st, p.model, t0 - 0.02, t0 + 0.4, GREEN, 0.15)
		end
	end
	local hero = points[1] and points[1].pos or floorBelow((fp.origin or st.origin or Vector3.zero) + dir * 10)
	-- The acrobat: the pet body flips (pet cast) or the radar ghost leaves the hand (avatar cast).
	local g = if st.kind == "avatar" then ghost(st, 1.05) else nil
	local fromFloor = casterFloor(st)
	if beat == 1 then
		local centre = (fromFloor + hero) * 0.5 + UP * 3.5
		addLayer(st, swoosh(st, centre, unitFlat(hero - fromFloor, dir), 7, st.releaseAt - 0.02, 0.28, 90, 0))
	elseif beat == 2 then
		addLayer(st, swoosh(st, fromFloor + UP * 1.2, dir, 11, st.releaseAt - 0.02, 0.3, 0, 300))
	end
	local baton
	if beat == 3 then
		baton = construct(st, BATON, 1.3, "S06Baton")
		baton:SetAlpha(1)
	end
	local column, ccore, haze
	if st.finisher then
		column = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(7, 17, 7), cframe = CFrame.new(0, -4096, 0) })
		ccore = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.6, 15.4, 2.6), cframe = CFrame.new(0, -4096, 0) })
		haze = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.5, size = Vector3.one * 11, cframe = CFrame.new(0, -4096, 0) })
	end
	if st.finisher then
		addLayer(st, strikeFlash(st, hero + UP * 7, 15, landT))
	end
	local blasted = false
	addLayer(st, function(t)
		local k = window(t, st.windupAt, st.tailUntil)
		if g then
			local from = castSocket(st)
			local floorFrom = floorBelow(from)
			local look = unitFlat(hero - floorFrom, dir)
			local go = easeOut(window(t, st.windupAt + 0.02, landT), 2)
			local back = smooth(window(t, landT + 0.08, st.tailUntil - 0.05))
			local pos = floorFrom:Lerp(hero - look * 2.5, go * (1 - back))
			local frame
			if beat == 1 then
				frame = ghostFrame(pos, look, -360 * smooth(window(t, st.windupAt, landT)), 0, 3 * math.sin(math.pi * go) * (1 - back))
			elseif beat == 2 then
				frame = ghostFrame(floorFrom + dir * 2.5, look, 0, 360 * smooth(window(t, st.windupAt, landT + 0.05)), 0.5)
			elseif beat == 3 then
				frame = ghostFrame(floorFrom + dir * 2, look, 8 * go, 0, 0)
			else
				frame = ghostFrame(pos, look, -360 * smooth(window(t, st.windupAt, landT)), 0, 4.5 * math.sin(math.pi * go) * (1 - back))
			end
			g:PivotTo(frame)
			g:SetAlpha(clamp01(1 - envelope(t, st.windupAt, st.tailUntil, 0.06, 0.15) * 0.8))
			law11Construct(g)
			stamp(st, "ghost", 5 * (1 - k))
		end
		if baton then
			local from = castSocket(st)
			local fpL = st.footprint or {}
			local len = fpL.length or 40
			local o = typeof(fpL.origin) == "Vector3" and fpL.origin or floorBelow(from)
			local sweep = fpL.sweep or { duration = 0.15 }
			local outK = window(t, landT, landT + sweep.duration)
			local backK = window(t, landT + sweep.duration, landT + 2 * sweep.duration)
			local along = len * 0.92 * (outK - backK)
			local pos
			if t < landT then
				pos = from + UP * 0.6
			else
				pos = (o + dir * along + UP * 2.2):Lerp(from, smooth(window(t, landT + 2 * sweep.duration - 0.06, landT + 2 * sweep.duration + 0.05)))
			end
			baton:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 26, math.rad(80)))
			baton:SetAlpha(if t > landT + 2 * sweep.duration + 0.1 then 1 else 0)
			baton:SetGlow(envelope(t, landT, landT + 2 * sweep.duration, 0.03, 0.1))
			law11Construct(baton, pos)
			stamp(st, "baton", 3)
		end
		if st.finisher then
			if t >= landT and not blasted then
				blasted = true
				cue("Handspring", st, hero)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(hero + UP * 3), size = 12, lifetime = 0.45, color = GREENTINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(hero), size = 18, lifetime = 0.5, color = GREENTINT })
				speciesBurst(st, "StrikeFlash", { at = cameraFacing(hero + UP * 6), size = 18, lifetime = 0.6, color = AMBERTINT })
			end
			local b = window(t, landT, landT + 0.42)
			local grow = easeOut(window(t, landT, landT + 0.07), 2)
			local law = warningOpacity(hero)
			if t >= landT then
				if column then
					column:SetSize(Vector3.new(7 * (1 - 0.5 * b), 17 * grow, 7 * (1 - 0.5 * b)))
					column:PivotTo(CFrame.new(hero) * CFrame.Angles(0, t * 4, 0))
					column:SetTransparency(fadeTo(clamp01(b ^ 1.3), law))
				end
				if ccore then
					ccore:SetSize(Vector3.new(5 * (1 - 0.5 * b), 17.4 * grow, 5 * (1 - 0.5 * b)))
					ccore:PivotTo(CFrame.new(hero))
					ccore:SetTransparency(fadeTo(clamp01(b * 1.4), law))
				end
				if haze then
					haze:SetSize(Vector3.one * (13 + 7 * b))
					haze:PivotTo(CFrame.new(hero + UP * 5))
					haze:SetTransparency(fadeTo(0.55 + 0.45 * b, law))
				end
				stamp(st, "finisherColumn", 17 * grow * (1 - b))
			else
				hide(column)
				hide(ccore)
				hide(haze)
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.2)
		local pivot = bodyPivot(st.model)
		motion.rootPivot = pivot
		local flip = smooth(window(t, st.windupAt + 0.02, landT + 0.04))
		if beat == 1 or beat == 4 then
			-- Somersault forward over the beat (the handspring higher), landing as the hit lands.
			local hop = (if beat == 4 then 3.2 else 2.2) * math.sin(math.pi * flip)
			local fwd = toModel(st, dir) * ((if beat == 4 then 3 else 2) * flip * (1 - recover))
			motion.root = CFrame.new(fwd + Vector3.new(0, hop, 0)) * rot(-360 * flip, 0, 0)
			pose(motion, "hindL", rot(-50, 0, 0), strike)
			pose(motion, "hindR", rot(-50, 0, 0), strike)
			pose(motion, "foreL", rot(40, 0, 0), load)
			pose(motion, "foreR", rot(40, 0, 0), load)
		elseif beat == 2 then
			motion.root = CFrame.new(0, 0.6 * math.sin(math.pi * flip), 0) * rot(0, 360 * flip, 0)
			pose(motion, "hindR", rot(-30, 0, -40), strike)
			pose(motion, "tail", rot(10, 40, 0), strike)
		else
			pose(motion, "head", rot(14, -20, 0), load)
			pose(motion, "head", rot(-10, 25, 0), strike)
			pose(motion, "foreR", rot(60, 0, 0), load)
			pose(motion, "foreR", rot(-30, 0, 0), strike)
			pose(motion, "body", rot(0, 12 * strike, 0), 1)
		end
		earsUp(motion, load + strike)
		pose(motion, "tail", rot(25, 0, 0), strike)
	end
end

-- E · Blind fury. It closes its eyes; the ears draw the pulse in. A radar pulse wall 28 tall sweeps out over the disc
-- (green band, white-hot rim at its top and foot, a deep teal haze inside), and every enemy lights up as a green
-- wireframe and gains a weak point. Then one blur: a radar-ghost clone appears striking at every enemy at once, and a
-- strike line joins each to the next (white core, green sheath), with a white flash at each hit.
function Moves.E(st)
	local pulsePart = st.parts[1] or { index = 1, at = st.contactAt }
	local blurPart = st.parts[2] or { index = 2, at = st.contactAt + 0.45 }
	local fp = partFootprint(st, pulsePart) or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin))
	local radius = fp.radius or 22
	local pulseT, blurT = pulsePart.at, blurPart.at
	local dir = st.direction
	local wall = mesh(st, "RingWall", { material = Enum.Material.Neon, color = GREEN, outline = false, transparency = 0.35, size = Vector3.new(8, 28, 8), cframe = CFrame.new(0, -4096, 0) })
	local wallDark = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.35, size = Vector3.new(9, 28, 9), cframe = CFrame.new(0, -4096, 0) })
	local rimMid = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(8, 1.2, 8), cframe = CFrame.new(0, -4096, 0) })
	local rimTop = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(8, 0.8, 8), cframe = CFrame.new(0, -4096, 0) })
	local rimFoot = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(8, 1.0, 8), cframe = CFrame.new(0, -4096, 0) })
	local haze = mesh(st, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.6, size = Vector3.new(8, 4, 8), cframe = CFrame.new(0, -4096, 0) })
	local grid = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = GREEN, outline = false, size = Vector3.new(2 * radius, 0.3, 2 * radius), cframe = CFrame.new(0, -4096, 0) })
	-- The dark value on the floor: the swept disc darkens to a deep teal scope (alpha blended) under the grid.
	local scope = Instance.new("Part")
	scope.Name = "S06Scope"
	scope.Shape = Enum.PartType.Cylinder
	scope.Anchored, scope.CanCollide, scope.CanQuery, scope.CanTouch, scope.CastShadow = true, false, false, false, false
	scope.Material = Enum.Material.SmoothPlastic
	scope.Color = TEAL
	scope.Transparency = 1
	scope.Size = Vector3.new(0.12, 2 * radius * 0.97, 2 * radius * 0.97)
	scope.CFrame = CFrame.new(centre + UP * 0.18) * CFrame.Angles(0, 0, math.pi / 2)
	scope.Parent = propParent()
	st.extra = st.extra or {}
	table.insert(st.extra, scope)
	st.ownParts = { scope }
	-- Targets: live enemies in the disc, else five points on it (the blur still strikes the air).
	local targets = {}
	for _, e in enemiesIn(fp, 1) do
		table.insert(targets, { model = e.model, id = e.id, root = e.root })
		if #targets >= 8 then
			break
		end
	end
	if #targets == 0 then
		local right = rightOf(dir)
		for i = 1, 5 do
			local a = i * 2 * math.pi / 5
			table.insert(targets, { pos = floorBelow(centre + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.55) })
		end
	end
	-- Order the strike chain around the disc so the lines read as one blur.
	for _, tg in targets do
		local p = if tg.root then tg.root.Position else tg.pos
		local v = flat(p - centre)
		tg.angle = math.atan2(v:Dot(rightOf(dir)), v:Dot(dir))
	end
	table.sort(targets, function(a, b)
		return a.angle < b.angle
	end)
	for i, tg in targets do
		if tg.model then
			outline(st, tg.model, pulseT, blurT + 0.5, GREEN, 0.35)
		end
		local g = ghost(st, GHOST_SCALE)
		tg.ghost = g
		tg.t = blurT + (i - 1) * 0.025
	end
	local fired = false
	addLayer(st, function(t)
		local law = warningOpacity(centre)
		-- The pulse wall: rises at the centre through the last of the wind-up, then sweeps to the edge.
		local rise = easeOut(window(t, st.releaseAt - 0.2, pulseT), 2)
		local sweep = easeOut(window(t, pulseT - 0.05, pulseT + 0.32), 2.2)
		local fade = window(t, pulseT + 0.3, blurT + 0.35)
		local r = 3 + (radius - 3) * sweep
		local h = 28 * rise
		if t >= st.releaseAt - 0.2 and fade < 1 then
			if wall then
				wall:SetSize(Vector3.new(2 * r, math.max(0.3, h), 2 * r))
				wall:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 1.5, 0))
				local flash = 1 - window(t, pulseT + 0.15, blurT + 0.1)
				wall:SetColor(GREEN_HOT:Lerp(CORE, flash))
				wall:SetTransparency(fadeTo(clamp01(0.62 - 0.22 * flash + 0.38 * fade), law))
			end
			if wallDark then
				wallDark:SetSize(Vector3.new(2 * r + 1.2, math.max(0.3, h * 0.96), 2 * r + 1.2))
				wallDark:PivotTo(CFrame.new(centre))
				wallDark:SetTransparency(fadeTo(clamp01(0.3 + 0.7 * fade), law))
			end
			if rimMid then
				rimMid:SetSize(Vector3.new(2 * r, 1.4, 2 * r))
				rimMid:PivotTo(CFrame.new(centre + UP * (h * (0.25 + 0.5 * ((t * 1.6) % 1)))))
				rimMid:SetTransparency(fadeTo(clamp01(fade * 1.2), law))
			end
			if rimTop then
				rimTop:SetSize(Vector3.new(2 * r, 1.8, 2 * r))
				rimTop:PivotTo(CFrame.new(centre + UP * h))
				rimTop:SetTransparency(fadeTo(clamp01(fade * 1.2), law))
			end
			if rimFoot then
				rimFoot:SetSize(Vector3.new(2 * r, 2.2, 2 * r))
				rimFoot:PivotTo(CFrame.new(centre + UP * 0.4))
				rimFoot:SetTransparency(fadeTo(clamp01(fade * 1.2), law))
			end
			if haze then
				haze:SetSize(Vector3.new(2 * r, h * 0.55, 2 * r))
				haze:PivotTo(CFrame.new(centre))
				haze:SetTransparency(fadeTo(clamp01(0.15 + 0.85 * fade), law))
			end
			stamp(st, "pulseWall", h * (1 - fade))
		else
			hide(wall)
			hide(wallDark)
			hide(rimMid)
			hide(rimTop)
			hide(rimFoot)
			hide(haze)
		end
		do
			-- The scope darkens with the wind-up (eyes closed: the world goes to radar) and holds through the blur.
			local on = easeOut(window(t, st.windupAt + 0.15, st.releaseAt), 2)
			local off = window(t, st.tailUntil - 0.7, st.tailUntil)
			local rr = radius * 0.97
			scope.Size = Vector3.new(0.12, 2 * rr, 2 * rr)
			scope.Transparency = if t >= st.windupAt + 0.15 then fadeTo(clamp01(1 - 0.88 * on + 0.88 * off), law) else 1
		end
		if grid then
			if t >= pulseT then
				local gk = window(t, pulseT, st.tailUntil)
				grid:SetSize(Vector3.new(2 * r, 0.3, 2 * r))
				grid:PivotTo(CFrame.new(centre + UP * 0.3) * CFrame.Angles(0, -t * 0.8, 0))
				grid:SetTransparency(fadeTo(clamp01(0.2 + 0.8 * gk ^ 1.5), law))
			else
				hide(grid)
			end
		end
		if t >= pulseT and not fired then
			fired = true
			cue("RadarPulse", st, centre)
			if not speciesBurst(st, "RadarPulse", { at = cameraFacing(centre), size = 2 * radius, lifetime = 1.0, color = GREENTINT }) then
				burst(st, "Energy", "RingPulse", { at = CFrame.new(centre), size = 2 * radius, lifetime = 0.6, color = GREENTINT })
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = 2 * radius, lifetime = 0.6, color = GREENTINT })
		end
		return t < st.tailUntil
	end)
	-- The blur: ghost clones and the strike chain.
	local prev
	for i, tg in targets do
		local function where()
			if tg.root and tg.root.Parent then
				return floorBelow(tg.root.Position)
			end
			return tg.pos or centre
		end
		local spot = where()
		local hitAt = spot + UP * 2.5
		addLayer(st, hazeBall(st, hitAt, 10, tg.t - 0.02, 0.7))
		addLayer(st, strikeFlash(st, hitAt, 14, tg.t))
		if prev then
			addLayer(st, strikeLine(st, prev, hitAt, tg.t - 0.02, 0.7))
		end
		prev = hitAt
		local g = tg.ghost
		local side = rightOf(dir) * (if i % 2 == 0 then 1 else -1)
		addLayer(st, function(t)
			local p = where()
			local look = unitFlat(p - centre, dir)
			local k = window(t, tg.t - 0.05, tg.t + 0.55)
			local lunge = easeOut(window(t, tg.t - 0.05, tg.t + 0.03), 2)
			local from = p - look * 6 + side * 1.5
			g:PivotTo(ghostFrame(from:Lerp(p - look * 2, lunge), look, -14 * lunge, 0, 1.2 * (1 - lunge)))
			g:SetAlpha(if t < tg.t - 0.05 then 1 else clamp01(k ^ 1.5))
			g:SetGlow(1 - k)
			law11Construct(g, p)
			if t >= tg.t - 0.05 then
				stamp(st, "clones", 5 * (1 - k))
			end
			return t < tg.t + 0.6
		end)
	end
	if #targets > 1 then
		-- Close the loop: last to first.
		local first = targets[1]
		local p1 = (if first.root then floorBelow(first.root.Position) else first.pos) + UP * 2.5
		addLayer(st, strikeLine(st, prev, p1, targets[#targets].t, 0.7))
	end
	st.perform = function(t, motion)
		local closed = envelope(t, st.windupAt, pulseT + 0.1, 0.12, 0.08)
		local blur = envelope(t, blurT - 0.1, blurT + 0.35, 0.06, 0.25)
		motion.rootPivot = bodyPivot(st.model)
		motion.root = CFrame.new(0, -0.4 * closed + 1.2 * blur, 0) * rot(-6 * closed - 14 * blur, 360 * smooth(window(t, blurT - 0.1, blurT + 0.3)), 0)
		pose(motion, "head", rot(-22, 0, 0), closed) -- eyes closed, listening
		pose(motion, "neck", rot(-10, 0, 0), closed)
		pose(motion, "earL", rot(-30, -10, 24), closed) -- the dishes flare forward and up
		pose(motion, "earR", rot(-30, 10, -24), closed)
		pose(motion, "foreL", rot(-30, 0, 0), blur)
		pose(motion, "foreR", rot(50, 0, 0), blur)
		pose(motion, "hindL", rot(-40, 0, 0), blur)
		pose(motion, "tail", rot(30, 0, 0), closed + blur)
	end
end

-- F · Ricochet baton. The baton leaves the paw (or hand) and bounces from enemy to enemy down the lane off invisible
-- angles, on the server sweep's arrival clock (Tokens.Arrival), each bounce a ring burst 12 tall with a white flash and
-- a green outline on the enemy; with nobody in the lane it zig-zags off four bank points. Then it flies home.
function Moves.F(st)
	local fp = st.footprint or {}
	local dir = st.direction
	local right = rightOf(dir)
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local len = fp.length or 70
	local width = fp.width or 20
	local sweep = fp.sweep or { duration = 0.6 }
	local t0 = st.contactAt
	local nodes = {}
	for _, e in enemiesIn(fp, 1) do
		local arrive = 0
		if Tokens and e.hull then
			local ok, a = pcall(Tokens.Arrival, fp, e.hull.CFrame, e.hull.Size, 1)
			arrive = if ok then a else flat(e.root.Position - origin):Dot(dir)
		else
			arrive = flat(e.root.Position - origin):Dot(dir)
		end
		table.insert(nodes, { model = e.model, root = e.root, t = t0 + clamp01(arrive / len) * sweep.duration })
	end
	if #nodes == 0 then
		for i = 1, 4 do
			local along = len * (0.18 + 0.22 * (i - 1))
			local p = origin + dir * along + right * (if i % 2 == 1 then -1 else 1) * width * 0.32
			table.insert(nodes, { pos = floorBelow(p), t = t0 + (along / len) * sweep.duration })
		end
	end
	table.sort(nodes, function(a, b)
		return a.t < b.t
	end)
	local lastT = nodes[#nodes].t
	local homeT = math.max(lastT + 0.12, t0 + sweep.duration)
	local backT = homeT + 0.42
	local function inLane(p)
		local v = flat(p - origin)
		local along = math.clamp(v:Dot(dir), 4.5, len - 4.5)
		local lat = math.clamp(v:Dot(right), -(width * 0.5 - 4.5), width * 0.5 - 4.5)
		return Vector3.new(origin.X, p.Y, origin.Z) + dir * along + right * lat
	end
	for _, n in nodes do
		local function where()
			if n.root and n.root.Parent then
				return inLane(floorBelow(n.root.Position))
			end
			return inLane(n.pos)
		end
		n.where = where
		addLayer(st, ringBurst(st, where(), 13, n.t))
		addLayer(st, strikeFlash(st, where() + UP * 3.5, 9, n.t))
		if n.model then
			outline(st, n.model, n.t - 0.02, n.t + 0.45, GREEN, 0.2)
		end
	end
	local baton = construct(st, BATON, 2.0, "S06Baton")
	baton:SetAlpha(1)
	local streak = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = AMBER, outline = false, transparency = 0.2, size = Vector3.new(2.4, 1.2, 7), cframe = CFrame.new(0, -4096, 0) })
	local lastPos
	addLayer(st, function(t)
		local hand = castSocket(st)
		local pos
		if t < st.releaseAt then
			pos = hand + UP * 0.8
		elseif t < nodes[1].t then
			local k = window(t, st.releaseAt, nodes[1].t)
			pos = hand:Lerp(nodes[1].where() + UP * 3, easeOut(k, 1.6)) + UP * (2 * math.sin(math.pi * k))
		elseif t < homeT then
			local idx = 1
			for i = 1, #nodes do
				if t >= nodes[i].t then
					idx = i
				end
			end
			local a = nodes[idx].where() + UP * 3
			local b = if nodes[idx + 1] then nodes[idx + 1].where() + UP * 3 else origin + dir * len * 0.95 + UP * 4
			local tb = if nodes[idx + 1] then nodes[idx + 1].t else homeT
			local k = window(t, nodes[idx].t, tb)
			pos = a:Lerp(b, k) + UP * (1.5 * math.sin(math.pi * k))
			if not nodes[idx].cued then
				nodes[idx].cued = true
				cue("BatonBounce", st, a)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(a), size = 6, lifetime = 0.35, color = AMBERTINT })
			end
		else
			local k = window(t, homeT, backT)
			local far = origin + dir * len * 0.95 + UP * 4
			if nodes[#nodes].t >= homeT - 0.12 then
				far = nodes[#nodes].where() + UP * 3
			end
			pos = far:Lerp(castSocket(st) + UP * 0.8, easeOut(k, 1.4)) + UP * (5 * math.sin(math.pi * k))
		end
		local vel = if lastPos then pos - lastPos else dir
		lastPos = pos
		baton:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 30, math.rad(80)))
		baton:SetAlpha(if t > backT + 0.05 then 1 else 0)
		baton:SetGlow(envelope(t, st.releaseAt, backT, 0.05, 0.1))
		law11Construct(baton, pos)
		if streak then
			if t > st.releaseAt and t < backT and vel.Magnitude > 0.05 then
				streak:SetSize(Vector3.new(2.4, 1.2, math.clamp(vel.Magnitude * 6, 3, 9)))
				streak:PivotTo(CFrame.lookAlong(pos - vel.Unit * 2, vel.Unit))
				streak:SetTransparency(fadeTo(0.2, warningOpacity(pos)))
			else
				hide(streak)
			end
		end
		stamp(st, "baton", 4)
		if t >= backT and not st.caught then
			st.caught = true
			cue("BatonCatch", st, hand)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(castSocket(st)), size = 3, lifetime = 0.25, color = AMBERTINT })
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.25)
		local catch = envelope(t, backT - 0.1, backT + 0.25, 0.08, 0.2)
		motion.rootPivot = bodyPivot(st.model)
		motion.root = CFrame.new(0, 0.9 * load, 0) * rot(22 * load - 8 * strike, 0, 0)
		pose(motion, "foreR", rot(80, 0, -10), load) -- the throwing paw wound back and up
		pose(motion, "foreR", rot(-40, 0, 0), strike)
		pose(motion, "foreL", rot(30, 0, 0), load)
		pose(motion, "head", rot(10, -18, 0), load)
		pose(motion, "head", rot(-8, 15, 0), strike)
		pose(motion, "foreR", rot(55, 0, 0), catch)
		pose(motion, "head", rot(18, 0, 0), catch)
		earsUp(motion, load + strike * 0.5)
		pose(motion, "tail", rot(20, -25, 0), strike)
	end
end

-- R · Sound map. One sharp bark: a shock cone leaves the muzzle, the fan turns to a dark radar screen (deep teal
-- triangles laid exactly over the F-M fan, green range arcs and spokes), a radar sweep blade 18 tall crosses the fan,
-- and as it passes each enemy a weak-point pin 18 tall drops onto it.
local function triangleWedges(o, a, b, thickness)
	-- Two WedgeParts for the triangle o-a-b (isosceles at o): each a right triangle o-m-a and o-m-b.
	local m = (a + b) * 0.5
	local out = {}
	for _, p in { a, b } do
		local u = m - o
		local v = p - m
		local l, h = u.Magnitude, v.Magnitude
		if l > 1e-3 and h > 1e-3 then
			local uz, vy = u.Unit, v.Unit
			local x = vy:Cross(uz)
			local centre = o + uz * (l * 0.5) + vy * (h * 0.5)
			table.insert(out, { cf = CFrame.fromMatrix(centre, x, vy, uz), size = Vector3.new(thickness, h, l) })
		end
	end
	return out
end

function Moves.R(st)
	local fp = st.footprint or {}
	local origin = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero))
	local dir = st.direction
	local right = rightOf(dir)
	local radius = fp.radius or 32
	local half = math.rad((fp.angle or 140) * 0.5)
	local slices = 7
	local screenParts = {}
	local folder = Instance.new("Model")
	folder.Name = "S06RadarScreen"
	-- The screen: deep teal triangles (alpha-blended dark).
	for i = 1, slices do
		local a1 = -half + (i - 1) / slices * 2 * half
		local a2 = -half + i / slices * 2 * half
		local pa = origin + (dir * math.cos(a1) + right * math.sin(a1)) * radius
		local pb = origin + (dir * math.cos(a2) + right * math.sin(a2)) * radius
		for _, w in triangleWedges(origin + UP * 0.22, pa + UP * 0.22, pb + UP * 0.22, 0.12) do
			local p = Instance.new("WedgePart")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = TEAL
			p.Size = w.size
			p.CFrame = w.cf
			p.Transparency = 1
			p.Parent = folder
			table.insert(screenParts, { part = p, base = 0.3 })
		end
	end
	-- Range arcs and spokes: radar-green neon lines.
	local lines = {}
	local function line(a, b, thick, color, base)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		local d = b - a
		p.Size = Vector3.new(thick, 0.1, d.Magnitude)
		p.CFrame = CFrame.lookAlong((a + b) * 0.5, d.Unit)
		p.Transparency = 1
		p.Parent = folder
		table.insert(lines, { part = p, base = base or 0.1, r = flat((a + b) * 0.5 - origin).Magnitude })
	end
	for _, rr in { 0.25, 0.5, 0.75, 0.97 } do
		local n = 10
		for i = 1, n do
			local a1 = -half + (i - 1) / n * 2 * half
			local a2 = -half + i / n * 2 * half
			line(origin + (dir * math.cos(a1) + right * math.sin(a1)) * radius * rr + UP * 0.32,
				origin + (dir * math.cos(a2) + right * math.sin(a2)) * radius * rr + UP * 0.32, if rr > 0.9 then 0.5 else 0.3, GREEN, 0.15)
		end
	end
	for i = 0, 6 do
		local a = -half + i / 6 * 2 * half
		line(origin + UP * 0.32, origin + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.97 + UP * 0.32, 0.25, GREEN, 0.35)
	end
	folder.Parent = propParent()
	st.extra = st.extra or {}
	table.insert(st.extra, folder)
	-- The sweep blade: a standing triangle from the fox (0 tall) to the rim (18 tall), with a white leading edge.
	-- Soft-hero retrofit (G07, 10 Dec): the blade is one untextured light ribbon (G05's triangle Beam: Attachment0 at the
	-- apex, Attachment1 at the middle of the rim edge with its Y up the edge, X on the blade's normal); the edge is a Neon
	-- BeamCylinder a third wider. The WedgePart and the edge block stay as the fallback when the pool refuses.
	local bladeA0, bladeA1 = Instance.new("Attachment"), Instance.new("Attachment")
	bladeA0.Parent, bladeA1.Parent = Workspace.Terrain, Workspace.Terrain
	local blade = Instance.new("Beam")
	blade.Name = "S06SweepBlade"
	blade.Texture = ""
	blade.Color = ColorSequence.new(GREEN_HOT)
	blade.FaceCamera, blade.Segments, blade.CurveSize0, blade.CurveSize1 = false, 1, 0, 0
	blade.LightInfluence, blade.LightEmission, blade.Brightness = 0, 0.6, 4
	blade.Width0, blade.Width1 = 0.02, 18
	blade.Attachment0, blade.Attachment1 = bladeA0, bladeA1
	blade.Enabled = false
	blade.Parent = bladeA0
	st.attachments = st.attachments or {}
	table.insert(st.attachments, bladeA0)
	table.insert(st.attachments, bladeA1)
	local edgeMesh = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1, size = Vector3.new(1.86, 18, 1.86), cframe = CFrame.new(0, -4096, 0), lifetime = 40 })
	local edge
	if not edgeMesh then
		edge = Instance.new("Part")
		edge.Anchored, edge.CanCollide, edge.CanQuery, edge.CanTouch, edge.CastShadow = true, false, false, false, false
		edge.Material = Enum.Material.Neon
		edge.Color = CORE
		edge.Size = Vector3.new(1.4, 18, 1.4)
		edge.Transparency = 1
		edge.Parent = folder
	end
	st.ownParts = folder:GetChildren() -- law 11 post-pass
	local cone = mesh(st, "ConeShock", { material = Enum.Material.Neon, color = GREEN_HOT, outline = false, transparency = 0.3, size = Vector3.new(6, 9, 6), cframe = CFrame.new(0, -4096, 0) })
	-- Pins: every enemy in the fan (else three bank points), dropping as the blade passes.
	local pins = {}
	for _, e in enemiesIn(fp, 1) do
		local v = flat(e.root.Position - origin)
		table.insert(pins, { model = e.model, root = e.root, id = e.id, angle = math.atan2(v:Dot(right), v:Dot(dir)) })
		if #pins >= 10 then
			break
		end
	end
	if #pins == 0 then
		for i = 1, 3 do
			local a = -half * 0.6 + (i - 1) * half * 0.6
			table.insert(pins, { pos = floorBelow(origin + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.6), angle = a })
		end
	end
	local sweepFrom, sweepTo = st.releaseAt - 0.05, st.contactAt + 0.3
	for _, pin in pins do
		pin.t = sweepFrom + clamp01((pin.angle + half) / (2 * half)) * (sweepTo - sweepFrom)
		pin.shaft = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(0.9, 18, 0.9), cframe = CFrame.new(0, -4096, 0) })
		pin.head = construct(st, WEAK, 3.2, "S06Pin")
		pin.head:SetAlpha(1)
		if pin.model then
			outline(st, pin.model, pin.t, pin.t + 0.6, AMBER, 0.1)
		end
	end
	local barked = false
	addLayer(st, function(t)
		local law = warningOpacity(origin + dir * radius * 0.5)
		local on = smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.12))
		local off = window(t, st.tailUntil - 0.6, st.tailUntil)
		local level = on * (1 - off)
		for _, s in screenParts do
			s.part.Transparency = fadeTo(1 - (1 - s.base) * level, law)
		end
		for _, l in lines do
			local scan = if t >= st.releaseAt then clamp01(1 - math.abs(l.r / radius - window(t, st.releaseAt, st.releaseAt + 0.5)) * 4) else 0
			l.part.Transparency = fadeTo(1 - (1 - l.base) * level, law)
			l.part.Color = GREEN:Lerp(CORE, scan)
		end
		-- The blade turns across the fan.
		local sk = smooth(window(t, sweepFrom, sweepTo))
		local bladeOn = envelope(t, sweepFrom, sweepTo + 0.25, 0.06, 0.25)
		local a = -half + sk * 2 * half
		local radial = dir * math.cos(a) + right * math.sin(a)
		-- A lit Beam reads about 0.07 clearer than a Neon wedge at the same transparency (G05 S19).
		local bladeT = fadeTo(1 - math.min(1, 0.92 * bladeOn), law)
		local normal = UP:Cross(radial)
		bladeA0.WorldCFrame = CFrame.fromMatrix(origin, normal, UP)
		bladeA1.WorldCFrame = CFrame.fromMatrix(origin + radial * radius + UP * 9, normal, UP)
		blade.Transparency = NumberSequence.new(bladeT)
		blade.Enabled = bladeT < 0.995
		local edgeT = fadeTo(1 - bladeOn, law)
		if edgeMesh then
			edgeMesh:PivotTo(CFrame.new(origin + radial * (radius - 0.3)) * CFrame.new(MeshKitM and MeshKitM.PivotLocal("BeamCylinder", Vector3.new(1.86, 18, 1.86)) or Vector3.zero))
			edgeMesh:SetTransparency(edgeT)
		else
			edge.CFrame = CFrame.new(origin + radial * (radius - 0.3) + UP * 9)
			edge.Transparency = edgeT
		end
		stamp(st, "sweepBlade", 18 * bladeOn)
		stamp(st, "screen", radius * level)
		if t >= st.releaseAt and not barked then
			barked = true
			cue("Bark", st, origin)
			local muzzle = castSocket(st)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(muzzle), size = 5, lifetime = 0.25, color = GREENTINT })
			speciesBurst(st, "RadarPulse", { at = cameraFacing(origin + dir * radius * 0.45), size = radius * 1.4, lifetime = 1.0, color = GREENTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + dir * 6), size = 16, lifetime = 0.5, color = GREENTINT })
		end
		if cone then
			local ck = window(t, st.releaseAt, st.releaseAt + 0.35)
			if t >= st.releaseAt and ck < 1 then
				local muzzle = castSocket(st)
				cone:SetSize(Vector3.new(6, 9, 6) * (0.6 + 1.2 * ck))
				cone:PivotTo(CFrame.lookAlong(muzzle, dir) * CFrame.Angles(-math.pi / 2, 0, 0))
				cone:SetTransparency(fadeTo(clamp01(0.3 + 0.7 * ck), law))
			else
				hide(cone)
			end
		end
		local now = serverNow()
		for _, pin in pins do
			local p = if pin.root and pin.root.Parent then floorBelow(pin.root.Position) else pin.pos
			local drop = easeOut(window(t, pin.t - 0.08, pin.t + 0.04), 3)
			local k = window(t, pin.t + 0.5, st.tailUntil)
			local plaw = warningOpacity(p)
			if t >= pin.t - 0.08 and k < 1 then
				if pin.shaft then
					pin.shaft:SetSize(Vector3.new(0.9 * (1 - 0.5 * k), 18 * drop, 0.9 * (1 - 0.5 * k)))
					pin.shaft:PivotTo(CFrame.new(p + UP * (18 * (1 - drop))))
					pin.shaft:SetTransparency(fadeTo(clamp01(k ^ 1.4), plaw))
				end
				pin.head:PivotTo(cameraFacing(p + UP * (18 + 22 * (1 - drop))) * CFrame.Angles(0, 0, t * 2))
				pin.head:SetAlpha(clamp01(k ^ 1.4))
				pin.head:SetGlow(1 - window(t, pin.t, pin.t + 0.4))
				law11Construct(pin.head, p)
				stamp(st, "pins", 18 * drop * (1 - k))
				if t >= pin.t and not pin.landed then
					pin.landed = true
					cue("Pin", st, p)
					burst(st, "Energy", "EnergyImpact", { at = CFrame.new(p + UP * 2), size = 6, lifetime = 0.35, color = AMBERTINT })
					if pin.id ~= nil then
						markWeak(pin.id, 6, now)
					end
				end
			else
				hide(pin.shaft)
				pin.head:SetAlpha(1)
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.35)
		motion.rootPivot = bodyPivot(st.model)
		motion.root = CFrame.new(toModel(st, dir) * (0.8 * strike)) * CFrame.new(0, -0.3 * load, 0) * rot(-6 * load + 6 * strike, 0, 0)
		pose(motion, "head", rot(-16, 0, 0), load) -- head low, gathering the bark
		pose(motion, "head", rot(24, 0, 0), strike) -- the bark: muzzle thrown up and forward
		pose(motion, "neck", rot(16, 0, 0), strike)
		pose(motion, "body", rot(-8, 0, 0), strike) -- chest drops
		pose(motion, "earL", rot(-40, 0, 6), load + strike) -- ears pinned forward to listen
		pose(motion, "earR", rot(-40, 0, -6), load + strike)
		pose(motion, "foreL", rot(-12, 0, 0), strike)
		pose(motion, "foreR", rot(-12, 0, 0), strike)
		pose(motion, "tail", rot(40, 0, 0), strike)
	end
end

-- Q · World on fire. The world goes black: a deep teal dome closes over the field (the Director dims the sky) and the
-- field is redrawn in glowing outlines (green range rings, amber outlines on every enemy). Radar rings 46 tall sweep
-- out from the fox to the field, and every enemy's weak point burns bright. The radar-ghost fox crosses the field in one
-- unbroken run: twelve strikes, each a white flash on the black, its afterimages hanging behind it. Sight returns (the
-- dome tears away) and every strike lands at once: twelve white-green strike columns and the finale.
function Moves.Q(st)
	local markPart = st.parts[1] or { index = 1, at = st.contactAt }
	local fp = partFootprint(st, markPart) or {}
	local field = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin))
	local fieldR = fp.radius or 30
	local dir, right = st.direction, rightOf(st.direction)
	local strikes = {}
	local landT = st.contactAt + 1.35
	for _, part in st.parts do
		local pfp = partFootprint(st, part)
		if pfp and pfp.token == "D-S" then
			table.insert(strikes, { index = part.index, pos = floorBelow(pfp.origin), at = part.at })
			landT = part.at
		end
	end
	table.sort(strikes, function(a, b)
		return a.index < b.index
	end)
	if #strikes == 0 then
		for k = 1, 12 do
			local a = k * math.pi / 6
			table.insert(strikes, { pos = floorBelow(field + (dir * math.cos(a) + right * math.sin(a)) * fieldR * 0.6) })
		end
	end
	local runStart = st.contactAt + 0.08
	for k, s in strikes do
		s.t = runStart + (k - 1) * ((landT - 0.12 - runStart) / math.max(1, #strikes - 1))
	end
	local domeR = fieldR + 3
	local dome = mesh(st, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = TEAL, outline = false, transparency = 0.4, size = Vector3.new(2 * domeR, domeR * 0.94, 2 * domeR), cframe = CFrame.new(0, -4096, 0) })
	local domeRim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2 * domeR, 1.2, 2 * domeR), cframe = CFrame.new(0, -4096, 0) })
	local rangeRings = {}
	for i, rr in { 0.33, 0.66, 0.95 } do
		rangeRings[i] = { r = fieldR * rr, h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = if i == 3 then AMBER else CORE, outline = false, size = Vector3.new(2 * fieldR * rr, 0.5, 2 * fieldR * rr), cframe = CFrame.new(0, -4096, 0) }) }
	end
	-- The sweeping rings: upright, leaving the fox and growing to 46 tall as they reach the field.
	local sweepers = {}
	for i = 1, 3 do
		sweepers[i] = {
			band = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = if i == 2 then AMBER else CORE, outline = true, outlineColor = TEAL, size = Vector3.new(6, 1, 6), cframe = CFrame.new(0, -4096, 0) }),
			core = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(6, 1, 6), cframe = CFrame.new(0, -4096, 0) }),
			t0 = st.windupAt + 0.25 + (i - 1) * 0.28,
		}
	end
	local enemies = enemiesIn(fp, 2)
	for i, e in enemies do
		if i <= 8 then
			outline(st, e.model, st.windupAt + 0.4, landT + 0.2, if i % 2 == 0 then AMBER else GREEN, 0.05)
		end
	end
	local runner = ghost(st, 1.45)
	local trail = {}
	for i = 1, 6 do
		trail[i] = ghost(st, 1.45)
	end
	for _, s in strikes do
		addLayer(st, strikeFlash(st, s.pos + UP * 4, 16, s.t))
	end
	-- Sight returns: every strike lands at once.
	local columns = {}
	for _, s in strikes do
		table.insert(columns, {
			pos = s.pos,
			col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = GREEN, outline = true, outlineColor = TEAL, size = Vector3.new(6, 18, 6), cframe = CFrame.new(0, -4096, 0) }),
			core = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.8, 18.5, 2.8), cframe = CFrame.new(0, -4096, 0) }),
		})
	end
	local finale = false
	local burned = false
	addLayer(st, function(t)
		local law = warningOpacity(field)
		local close = smooth(window(t, st.windupAt + 0.1, st.windupAt + 0.55))
		local open = smooth(window(t, landT - 0.05, landT + 0.35))
		local dark = close * (1 - open)
		if dome then
			if dark > 0.01 then
				dome:SetSize(Vector3.new(2 * domeR, domeR * 0.94 * (0.3 + 0.7 * close), 2 * domeR) * (1 + 0.15 * open))
				dome:PivotTo(CFrame.new(field))
				dome:SetTransparency(fadeTo(clamp01(1 - 0.62 * dark), law))
			else
				hide(dome)
			end
		end
		if domeRim then
			domeRim:SetSize(Vector3.new(2 * domeR, 2.6, 2 * domeR) * (1 + 0.2 * open))
			domeRim:PivotTo(CFrame.new(field + UP * 0.5))
			domeRim:SetTransparency(fadeTo(clamp01(1 - dark - 0.6 * envelope(t, landT, landT + 0.5, 0.02, 0.4)), law))
		end
		for i, rr in rangeRings do
			if rr.h then
				local on = smooth(window(t, st.windupAt + 0.3 + i * 0.1, st.windupAt + 0.6 + i * 0.1))
				rr.h:SetSize(Vector3.new(2 * rr.r, 1.2, 2 * rr.r))
				rr.h:PivotTo(CFrame.new(field + UP * 0.35) * CFrame.Angles(0, t * (0.3 + 0.2 * i), 0))
				rr.h:SetTransparency(fadeTo(clamp01(1 - on * (1 - open) * 0.9), law))
			end
		end
		stamp(st, "dome", domeR * 0.94 * dark)
		-- Sweepers: from the fox to the far side of the field.
		local fox = casterFloor(st)
		for _, sw in sweepers do
			local k = window(t, sw.t0, sw.t0 + 1.0)
			if t >= sw.t0 and t < landT + 0.4 then
				local d = 6 + 40 * easeOut(k, 1.6)
				local reach = flat(field - fox).Magnitude + fieldR * 0.55
				local at = fox + unitFlat(field - fox, dir) * (reach * easeOut(k, 1.3))
				local look = unitFlat(field - fox, dir)
				local frame = CFrame.lookAlong(at + UP * (d * 0.5), look) * CFrame.Angles(math.pi / 2, 0, 0)
				local hold = window(t, landT - 0.1, landT + 0.4)
				local alpha = clamp01(0.1 + 0.9 * hold)
				local slaw = warningOpacity(at)
				if sw.band then
					sw.band:SetSize(Vector3.new(d, 1.6, d))
					sw.band:PivotTo(frame)
					sw.band:SetTransparency(fadeTo(alpha, slaw))
				end
				if sw.core then
					sw.core:SetSize(Vector3.new(d * 0.88, 3.0, d * 0.88))
					sw.core:PivotTo(frame)
					sw.core:SetTransparency(fadeTo(clamp01(alpha + 0.15), slaw))
				end
				stamp(st, "sweepRings", d * (1 - hold))
			else
				hide(sw.band)
				hide(sw.core)
			end
		end
		if t >= st.contactAt and not burned then
			burned = true
			cue("WeakPointsBurn", st, field)
			local now = serverNow()
			for _, e in enemies do
				markWeak(e.id, landT - t + 0.5, now)
				burnWeak(e.id, now + (landT - t) + 0.2)
			end
			speciesBurst(st, "RadarPulse", { at = cameraFacing(field), size = 2 * fieldR, lifetime = 1.0, color = AMBERTINT })
		end
		-- The run.
		if t >= runStart - 0.1 and t < landT + 0.3 then
			local idx = 0
			for k, s in strikes do
				if t >= s.t then
					idx = k
				end
			end
			local a = if idx == 0 then fox else strikes[idx].pos
			local b = if strikes[idx + 1] then strikes[idx + 1].pos else field
			local ta = if idx == 0 then runStart - 0.1 else strikes[idx].t
			local tb = if strikes[idx + 1] then strikes[idx + 1].t else landT
			local k = window(t, ta, tb)
			local look = unitFlat(b - a, dir)
			local pos = a:Lerp(b, k)
			runner:PivotTo(ghostFrame(pos, look, -360 * k, 0, 2.5 * math.sin(math.pi * k)))
			runner:SetAlpha(if t > landT then 1 else 0.1)
			runner:SetGlow(1 - k)
			law11Construct(runner, pos)
			for i, g in trail do
				local s = strikes[idx - i + 1]
				if s and t < landT then
					local age = window(t, s.t, s.t + 0.6)
					g:PivotTo(ghostFrame(s.pos, unitFlat(s.pos - field, dir), -20, 0, 0.5))
					g:SetAlpha(clamp01(0.3 + 0.7 * age))
					law11Construct(g, s.pos)
				else
					g:SetAlpha(1)
				end
			end
			stamp(st, "run", 5)
		else
			runner:SetAlpha(1)
			for _, g in trail do
				g:SetAlpha(1)
			end
		end
		-- Every strike lands at once.
		if t >= landT and not finale then
			finale = true
			cue("SightReturns", st, field)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(field), size = 2 * fieldR, lifetime = 0.8, color = GREENTINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(field + UP * 10), size = 30, lifetime = 0.5, color = AMBERTINT })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(field), size = 2 * fieldR, lifetime = 1.0, color = GREENTINT })
				burst(st, "Impact", "CraterRim", { at = CFrame.new(field), size = fieldR, lifetime = 1.4, color = GREENTINT })
			end
			for _, c in columns do
				speciesBurst(st, "StrikeFlash", { at = cameraFacing(c.pos + UP * 6), size = 16, lifetime = 0.6, color = AMBERTINT })
			end
		end
		local ck = window(t, landT, landT + 0.7)
		local grow = easeOut(window(t, landT, landT + 0.08), 2)
		for _, c in columns do
			local claw = warningOpacity(c.pos)
			if t >= landT and ck < 1 then
				if c.col then
					c.col:SetSize(Vector3.new(6 * (1 - 0.5 * ck), 18 * grow, 6 * (1 - 0.5 * ck)))
					c.col:PivotTo(CFrame.new(c.pos) * CFrame.Angles(0, t * 3, 0))
					c.col:SetTransparency(fadeTo(clamp01(ck ^ 1.3), claw))
				end
				if c.core then
					c.core:SetSize(Vector3.new(2.8 * (1 - 0.6 * ck), 18.5 * grow, 2.8 * (1 - 0.6 * ck)))
					c.core:PivotTo(CFrame.new(c.pos))
					c.core:SetTransparency(fadeTo(clamp01(ck * 1.3), claw))
				end
			else
				hide(c.col)
				hide(c.core)
			end
		end
		stamp(st, "strikeColumns", 18 * grow * (1 - ck))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local crouch = envelope(t, st.windupAt, runStart, 0.3, 0.1)
		local spring = envelope(t, runStart - 0.1, landT + 0.1, 0.1, 0.15)
		local roar = envelope(t, landT, st.tailUntil, 0.1, 0.5)
		motion.rootPivot = bodyPivot(st.model)
		motion.root = CFrame.new(0, -0.5 * crouch + 1.5 * spring, 0) * rot(-6 * crouch - 18 * spring + 12 * roar, 720 * smooth(window(t, runStart, landT)), 0)
		pose(motion, "head", rot(-12, 0, 0), crouch)
		pose(motion, "head", rot(30, 0, 0), roar)
		earsUp(motion, crouch + roar)
		pose(motion, "foreL", rot(-40, 0, 0), spring)
		pose(motion, "foreR", rot(50, 0, 0), spring)
		pose(motion, "hindL", rot(-50, 0, 0), spring)
		pose(motion, "hindR", rot(30, 0, 0), spring)
		pose(motion, "tail", rot(35, 0, 0), crouch + spring)
	end
end


-- ── Law 11 post-pass (batch 1 lead finding, 00:45; the baseline-A S13 pattern) ───────────────────────────────
-- Every frame, after the layers have posed a cast, each pooled mesh and own part whose bottom is below floor + 4 keeps
-- at most GroundReaction's warning opacity, testing its column at no lower than the floor (a ring, pin or column
-- rising from the floor shows its top while its centre is still below the warning's floor). A layer sets the unfaded
-- value each frame; a part its layer left alone gets its unfaded value back first.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	if Ground and Ground.WarningFactor then
		local ok, f = pcall(Ground.WarningFactor, p, true)
		if ok and type(f) == "number" then
			return f
		end
	end
	return 1
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and (h.transparency or 0) < 1 then
		local base = h.transparency or 0
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its layer did not set it this frame
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif rec then
		law11Own[part] = nil
	end
end

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, c in st.constructs or {} do
		for _, part in c.parts do
			if typeof(part) == "Instance" and part.Parent then
				law11Part(part, floorY)
			end
		end
	end
	for _, part in st.ownParts or {} do
		if part.Parent then
			law11Part(part, floorY)
		end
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
	st.floorY = floorBelow(st.aim or st.origin or Vector3.zero).Y
	if st.kind == "pet" then
		st.model = companionModel(st.userId)
	end
	local okPing, errPing = pcall(pingLayer, st)
	if not okPing then
		noteError(errPing)
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S06] " .. tostring(err))
		end
	end
end

-- Weak points from Mark verbs (R pins, E pulse, Q darkness) and flashes on weak-point hits.
local function onVerb(st, payload)
	if payload.verb ~= "Mark" then
		return
	end
	local now = serverNow()
	for _, target in payload.targets or {} do
		if target.enemyId ~= nil and (target.phase == nil or target.phase == "apply") then
			markWeak(target.enemyId, tonumber(target.duration) or tonumber(target.lifetime) or 4, now)
		end
	end
end

local function onHits(st, targets)
	for _, r in targets or {} do
		if type(r) == "table" and r.weakPoint then
			local w = weak[r.enemyId]
			if w then
				w.flashAt = serverNow()
			end
			stats.weakHits = (stats.weakHits or 0) + 1
			local model = enemyModel(r.enemyId)
			local pos = model and weakPosition(model)
			if pos and st then
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(pos), size = 3.5, lifetime = 0.25, color = AMBERTINT })
			end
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
	local st = casts[payload.castId] or (S06.Recent and S06.Recent[payload.castId])
	if not st then
		return
	end
	if kind == "CastVerb" then
		local ok, err = pcall(onVerb, st, payload)
		if not ok then
			noteError(err)
		end
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
		onHits(st, payload.targets)
	elseif kind == "CastResolved" then
		st.resolved = true
		onHits(st, payload.targets)
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S06.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S06.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local posedLast = {}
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
		if st.perform and st.kind == "pet" then
			do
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
	end
	for model in posedLast do
		if not petMotions[model] then
			pcall(releasePerformance, model)
		end
	end
	posedLast = petMotions
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPerformance, model, motion)
		local us = (os.clock() - p0) * 1e6
		S06.Stats.poseMicros += us
		S06.Stats.poseFrames += 1
		S06.Stats.poseMaxMicros = math.max(S06.Stats.poseMaxMicros, us)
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
		local okLaw, errLaw = pcall(law11Pass, st)
		if not okLaw then
			noteError(errLaw)
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 or (st.t > st.tailUntil + 3 and not S06.frozen) then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	local okWeak, errWeak = pcall(stepWeak, now)
	if not okWeak then
		noteError(errWeak)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S06.Start()
	if started then
		return
	end
	started = true
	S06.connections = {}
	RunService:BindToRenderStep("S06SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if S06.stopped then
			return
		end
		S06.connections[#S06.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S06.Event, only CastVerb comes from here.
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
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" },
			{ "Energy", "RingPulse" }, { "Energy", "BoltStrip" }, { "Energy", "BeamStrip" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" } }
		if Species then
			for _, effect in { "RadarPulse", "StrikeFlash", "EarPing" } do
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

function S06.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local flipInfo = {}
		for i, h in st.flips do
			if type(h) == "table" and i <= 10 then
				table.insert(flipInfo, string.format("%s/%s e=%d drop=%s stop=%s", tostring(h.library), tostring(h.effect), h.emitters and #h.emitters or -1,
					h.dropped and table.concat(h.dropped, ",") or "", tostring(h.stopped)))
			end
		end
		local partsN = 0
		for _, c in st.constructs or {} do
			partsN += #c.parts
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, flipInfo = flipInfo, constructs = #(st.constructs or {}), constructParts = partsN, ping = st.ping ~= nil })
	end
	local weakCount = 0
	for _ in weak do
		weakCount += 1
	end
	return { stats = stats, live = live, weakPoints = weakCount, species = Species ~= nil, speciesEffects = Species and (function()
		local list = {}
		for k in Species do
			table.insert(list, k)
		end
		return list
	end)() or nil }
end

-- Studio capture helper: wait for the next S06 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S06.WaitFreeze(slot, field, offset, kind, timeout)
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
		S06.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S06.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S06.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S06.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S06.Thaw()
	S06.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S06.Stop()
	S06.stopped = true
	RunService:UnbindFromRenderStep("S06SpeciesLayers")
	for _, c in S06.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	clearWeak()
	for model in posedLast do
		pcall(releasePerformance, model)
	end
	table.clear(posedLast)
end

function S06.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S06.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S06StudioBridge")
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
function S06.LayerLog(castId)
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
function S06.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "RadarPulse", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s06probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s50probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S06.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	if opts.follow then
		local fixed = at
		opts.at = function()
			return fixed
		end
	else
		opts.at = at
	end
	opts.follow = nil
	opts.castId = opts.castId or "s50probe2"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of a full cast pose on the live S06 companion body, applied n times per frame (a stand-in
-- for n S06 bodies), reported per body.
function S06.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local model = companionModel(player.UserId)
	if not model then
		return { error = "no S06 companion" }
	end
	n = n or 5
	frames = frames or 120
	local total, peak = 0, 0
	for _ = 1, frames do
		local t0 = os.clock()
		for _ = 1, n do
			local motion = { rootPivot = bodyPivot(model), root = CFrame.new(0, 0.5, 0) * rot(12, 30, 0) }
			poseAdd(motion, "head", rot(-20, 15, 5), 1)
			poseAdd(motion, "earL", rot(-20, 0, 15), 1)
			poseAdd(motion, "earR", rot(-20, 0, -15), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "fore" .. sd, rot(40, 0, 0), 1)
				poseAdd(motion, "hind" .. sd, rot(-15, 0, 0), 1)
			end
			poseAdd(motion, "tail", rot(20, 10, 0), 1)
			applyPerformance(model, motion)
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	releasePerformance(model)
	return { bodies = n, frames = frames, avgMsPerBody = total / frames / n, peakMs = peak, avgMs = total / frames, rig = if isBoneRig(model) then "bones" else "native" }
end

S06.Moves = Moves
S06.Construct = Construct

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S06StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S06StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S06[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S06.Start()

return S06
