--!nonstrict
-- S37 Atlasback species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s37-1130).
--
-- Kit: Shared.Pets.AbilityKits.S37 (roster-1 "S37 Atlasback": super strength, the lifter, Tier 4, Heavy). Template:
-- S50 Sevenbell (atlas body), with S35 Luckdial's constructs and S13 Haildrum's per-part law 11 pass. This module draws
-- what is specific to the species on top of the Cast Director's shared spectacle stack: the hard-light spade on the
-- casting hand or the horn (every cast), the lifted constructs (floor slabs, the torn strip, the gold hard-light plate,
-- the gunmetal cantilever truss and the torn disc with its rim plates, roots and pit: studded brick and plates built here
-- per cast), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.S37AtlasbackNiagara, library "Atlasback"), the Q's brightened sky (one per client) and the
-- cast performance of the beetle's body (AtlasbackRig, skinned, cloud since rebuild b05; the AtlasPetRig beetle as a
-- fallback). The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S37 only holds its spade in that
-- clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S37". It listens to EchowingNet.CastFX itself (as EnemyReaction does); the
-- Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Hook "Lift" (server op markBonus with `verb`): lifting parts send Mark CastVerbs (a gold lift glyph over each enemy);
-- a bonus hit arrives as a Launch CastVerb with markBonus = true and draws the gold lift flare and a white rim burst.
-- Ownership in motion: the spade follows the caster socket every frame (CastOrigin on the beetle's head, the right hand
-- for the avatar); the cantilever's pivot is the beetle's wing cases (Body) or the avatar's hand; slabs, strip, plate
-- and disc are planted on the server's footprint parts.
-- Law 11: every construct part and pooled mesh fades through GroundReaction.WarningFactor each frame, testing its column
-- at no lower than the floor (B7).
--
-- Studio test entry: S37.Debug(), S37.LayerLog(), S37.WaitFreeze(), S37.Bench() through the S37StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S37 = {}

local KIT_ID = "S37"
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
local Species = nil -- the species bakes (S37AtlasbackNiagara), registered as AbilityLibrary.Atlasback
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S37AtlasbackNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Atlasback = lib.Atlasback or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 246, 222) -- kit core: white-hot, warm
local GOLD = Color3.fromRGB(255, 170, 30) -- kit saturated: molten gold
local GOLD_HOT = Color3.fromRGB(255, 214, 120)
local GOLD_DEEP = Color3.fromRGB(196, 110, 18)
local GUN = Color3.fromRGB(44, 54, 64) -- kit dark: gunmetal (alpha-blended haze, armour undersides, outline shells)
local GUN_LIGHT = Color3.fromRGB(84, 98, 112)
local STEEL = Color3.fromRGB(104, 128, 158) -- kit complement: steel
local INK = Color3.fromRGB(24, 30, 38) -- the pit and seams (gunmetal-black, not near-black grey)
local ROOT = Color3.fromRGB(58, 52, 50) -- torn roots (gunmetal-brown)
local EARTH = Color3.fromRGB(122, 104, 78) -- fallback floor brick when no floor is sampled
local TINT = { emissive = GOLD, core = CORE, dark = GUN }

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

-- ── Audio envelope hooks (no sounds yet; S37/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S37.SetAudioHook(fn)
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
		beamHolder.Name = "S37BeamAnchors"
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
		propFolder.Name = "S37Props"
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
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S37BeamAnchors" } do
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

-- ── Channel map (batch 1 rule): every performance is keyed by anatomical channel; a rebuilt rig is a map edit.
-- AtlasbackRig (rebuild b05, cloud v278): the wing cases are the Body's dorsal shell; the front walking pair is Arm (coxa),
-- Forearm, Blade (the foot; BladeL/R stay at rest, as in the rebuild's own Play gate). The horn chain rides the Head bone
-- (CastOrigin at the upper horn tip), so hornL/hornR, jaw and tail have no bones and are dropped on the rig.
local CHANNELS = {
	spine = "Body", wingCases = "Body", head = "Head",
	foreL = "ArmL", midL = "MidL", hindL = "HindL", foreR = "ArmR", midR = "MidR", hindR = "HindR",
}
-- The atlas beetle (fallback): AtlasBodyRecipes `beetle` articulation groups.
local ATLAS_GROUPS = {
	spine = "Body", wingCases = "Body", head = "Head", jaw = "FaceJaw", hornL = "HornL", hornR = "HornR",
	foreL = "ForeL", midL = "MidL", hindL = "HindL", foreR = "ForeR", midR = "MidR", hindR = "HindR", tail = "Tail",
}

-- ── Cast performance: AtlasbackRig (skinned) or the AtlasPetRig beetle ────────────────────────────────
-- The performance is keyed by anatomical channel (CHANNELS above) plus a root motion about a pivot near the hind feet.
-- Model axes: -Z forward, +X right. Positive pitch raises the front of a part (nose up, foreleg forward); positive yaw
-- turns it left. Both bodies run at RenderPriority.Character + 2, after PetController and BodyPlanPose posed the body:
-- * AtlasbackRig (skinned, BodyPlanPose profile S37, hexapod): channels -> bones through the S13 / S04 / S21 seam (the
--   model-pivot basis PetController's setBone uses), multiplied onto the bones the profile drives, written absolutely
--   (then reset) on any other; the root motion goes onto Body about the pivot.
-- * The atlas beetle (fallback, a private build without the rig): ATLAS_GROUPS -> rigid articulation groups, re-posed
--   with BulkMoveTo over PetController's pose; children follow their group.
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
	local channelsOf = {}
	for ch, group in ATLAS_GROUPS do
		channelsOf[group] = channelsOf[group] or {}
		table.insert(channelsOf[group], ch)
	end
	for _, g in groups do
		table.sort(channelsOf[g.name] or {})
		g.channels = channelsOf[g.name]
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
		local m = nil
		for _, ch in g.channels or {} do
			local c = motion[ch]
			if c then
				m = if m then m * c else c
			end
		end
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


-- The skinned seam (S13 / S04 / S21): bones with the model-pivot basis PetController's setBone uses.
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")
local skinned = setmetatable({}, { __mode = "k" })
local function skinnedRig(model)
	local cached = skinned[model]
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
	local rig = { model = model, map = {}, bones = {}, scale = model:GetScale(), written = {}, body = bones.Body }
	for channel, name in CHANNELS do
		local bone = bones[name]
		if bone then
			local entry = rig.bones[name]
			if not entry then
				local rest = pivotInv * restWorld(bone)
				entry = { bone = bone, basis = rest.Rotation, inv = rest.Rotation:Inverse(), origin = rest.Position, driven = driven[name] == true, channels = {} }
				rig.bones[name] = entry
			end
			table.insert(entry.channels, channel)
			rig.map[channel] = entry
		end
	end
	for _, entry in rig.bones do
		table.sort(entry.channels)
	end
	skinned[model] = rig
	return rig
end

-- Channels that share a bone (spine and wingCases on Body) compose in a fixed order; the root motion goes onto Body.
local function applySkinned(rig, motion)
	local scale = rig.scale
	local touched = {}
	for name, entry in rig.bones do
		local d = nil
		for _, channel in entry.channels do
			local c = motion[channel]
			if c then
				d = if d then d * c else c
			end
		end
		if name == "Body" and motion.root then
			-- root motion about rootPivot (model space, authored studs), expressed about the Body bone's origin
			local p = (motion.rootPivot or Vector3.zero) * scale - entry.origin
			local root = CFrame.new(motion.root.Position * scale) * motion.root.Rotation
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
-- (coordinator decision 29 Nov): S37 writes no avatar joints. The hard-light spade follows the avatar's casting hand
-- while the clip plays; S37 keeps its full pet-body performance.


local releaseProp -- forward: the spade holders are defined with the props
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
		handles = {}, -- pooled meshes and own parts for the law 11 pass
		own = {},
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
	releaseProp(st, if st.slot == "M1" then 0.7 else 0.35)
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
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or GOLD, outline = true, outlineColor = GUN,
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

-- Soft-hero retrofit (G07, 10 Dec): construct and own parts drawn as pooled MeshKit meshes (G06 kit stand-ins);
-- brick and gunmetal blocks keep their box under the F4 StudTile / RivetedSteel textures.
local KIT_PARK = CFrame.new(0, -4096, 0)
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
	elseif name == "RimDisc" then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	elseif name == "Shard" then
		f, d = kitLong(cf, size)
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
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = KIT_PARK, _size = spec.size, _color = spec.color, _t = 1,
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
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = KIT_PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if (brick or spec.hull) and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if material ~= h.Part.Material then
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

-- Moves a mixed list of Parts and stand-ins: Parts in one BulkMoveTo, stand-ins through their CFrame setter.
local function bulkMove(parts, frames)
	local real, realFrames = {}, {}
	for i, p in parts do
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

-- An F4 tiling texture on every face of a plain part (StudTile 1-stud pitch, RivetedSteel plating), tinted with the
-- part's colour and following its fade.
local G07_TEX = { StudTile = { "rbxassetid://87617840836162", 4 }, RivetedSteel = { "rbxassetid://126628384904380", 8 } }
local function g07Texture(p, name)
	local spec = G07_TEX[name]
	if not spec then
		return
	end
	for _, face in Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "G07Tex"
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

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S37Construct"
	kitSerial += 1
	self.poolId = "S37kit:" .. kitSerial
	for _, spec in specs do
		local kp = if spec.tex then nil else kitPart(spec, self.poolId, outline)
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
		if spec.tex then
			g07Texture(p, spec.tex)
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
	bulkMove(self.parts, frames)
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
-- ── Law 11 (S13's per-part pass, B7) ──────────────────────────────────────────────────────────────
-- Every frame, after the layers have posed this cast, each pooled mesh, construct part and own part whose centre lies
-- inside a live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most GroundReaction's warning
-- opacity. Its column is tested at no lower than the floor, so a slab rising from or sinking into the floor still fades.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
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
		for _, p in c.parts do
			law11Part(p, floorY)
		end
	end
	for _, p in st.own do
		if typeof(p) ~= "Instance" or p.Parent then
			law11Part(p, floorY)
		end
	end
	local holder = st.spadeHolder -- the spade is held below 4 studs on the avatar's hand (gate run 1: persistent opaque)
	if holder and holder.owner == st.castId and holder.spade.model then
		for _, p in holder.spade.parts do
			law11Part(p, floorY)
		end
	end
end

-- ── Own parts (cracks, roots, smear wedges, panes, the pit): anchored, non-colliding, destroyed at End ──────
local HIDDEN = CFrame.new(0, -4096, 0)
local BLOCK_ = Enum.PartType.Block
local function ownPart(st, color, material, shape, transparency)
	local p = Instance.new("Part")
	p.Name = "S37Piece"
	p.Shape = shape or Enum.PartType.Block
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = transparency or 1
	p.Size = Vector3.one
	p.CFrame = HIDDEN
	p.Parent = propParent()
	table.insert(st.own, p)
	st.extra = st.extra or {}
	table.insert(st.extra, p)
	return p
end

-- An own part drawn as a kit mesh on the cast's pool (kit "none" draws nothing); a Part when the pool refuses.
local function ownKit(st, color, material, kit, shape)
	local kp = kitPart({ name = "S37Piece", shape = shape or BLOCK_, size = Vector3.one, color = color, material = material or Enum.Material.SmoothPlastic, kit = kit },
		tostring(st.castId) .. "#kit")
	if not kp then
		return ownPart(st, color, material, shape)
	end
	table.insert(st.own, kp)
	st.extra = st.extra or {}
	table.insert(st.extra, kp)
	return kp
end

-- An own part that keeps its box under an F4 texture.
local function ownTex(st, color, material, tex, shape)
	local p = ownPart(st, color, material, shape)
	g07Texture(p, tex)
	return p
end

-- A thin glowing strip on the floor from a to b (cracks, seams, outlines).
local function stripBetween(p, a, b, width, thick, lift)
	local d = flat(b - a)
	local len = d.Magnitude
	if len < 0.05 then
		p.CFrame = HIDDEN
		return
	end
	local mid = (a + b) * 0.5 + UP * (lift or 0.06)
	p.Size = Vector3.new(width, thick or 0.12, len)
	p.CFrame = CFrame.lookAt(mid, mid + d)
end

-- A bar between two points in 3D (roots, jacks, the horn shaft).
local function barBetween(p, a, b, width)
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then
		p.CFrame = HIDDEN
		return
	end
	p.Size = Vector3.new(width, width, len)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b)
end

-- Floor point and its colour (debris and the brick tops of torn ground take the floor's colour; heroes take the palette).
local function floorHit(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S37BeamAnchors" } do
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
	if hit then
		return hit.Position, hit.Instance.Color
	end
	return position, EARTH
end

-- The brick top of a lifted piece: the floor's colour pulled a third toward gunmetal so it reads as the power's, not terrain.
local function earthTop(color)
	return (color or EARTH):Lerp(GUN, 0.38)
end

-- ── Channel map: see the body section (CHANNELS for AtlasbackRig, ATLAS_GROUPS for the atlas fallback).
local LEGS = { "foreL", "midL", "hindL", "foreR", "midR", "hindR" }
local function poseCh(motion, channel, cf, w)
	poseAdd(motion, channel, cf, w)
end
-- Six legs planted wide: each leg splays out (roll) and presses down (pitch), front pair braced forward.
local function plantLegs(motion, w, press)
	for _, ch in LEGS do
		local side = if string.sub(ch, -1) == "L" then -1 else 1
		local front = string.sub(ch, 1, 4) == "fore"
		local hind = string.sub(ch, 1, 4) == "hind"
		poseCh(motion, ch, rot(if front then 14 elseif hind then -12 else 0, 0, side * (16 + 10 * (press or 0))), w)
	end
end

-- ── Construct recipes ─────────────────────────────────────────────────────────────────────────────
local BLOCK, CYL = Enum.PartType.Block, Enum.PartType.Cylinder
local NEON, PLASTIC, METAL = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Metal
local Z90 = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder part's axis is X; this stands it on Y

-- A torn floor slab, w wide (X) and l long (Z), local origin at the middle of its far (-Z) edge on the top face, so it
-- levers up about that hinge. Brick top in the floor's colour (pulled toward gunmetal), gunmetal body and underside
-- with molten-gold veins and white-hot rims (what the camera sees once it stands up).
local function slabSpecs(w, l, thick, topColor, hinged)
	local z0 = if hinged then l * 0.5 else 0 -- hinged: the slab lies behind its hinge (+Z)
	local specs = {
		{ name = "Top", size = Vector3.new(w, 0.5, l), cf = CFrame.new(0, -0.25, z0), color = topColor, material = PLASTIC, tex = "StudTile" },
		{ name = "Body", size = Vector3.new(w * 0.98, thick - 0.5, l * 0.98), cf = CFrame.new(0, -0.25 - thick * 0.5, z0), color = GUN, material = METAL, tex = "RivetedSteel" },
		{ name = "Under", size = Vector3.new(w * 0.9, 0.3, l * 0.9), cf = CFrame.new(0, -thick - 0.1, z0), color = GUN_LIGHT, material = METAL, tex = "RivetedSteel" },
	}
	-- Molten veins across the underside, and white-hot rims round it.
	for i = -1, 1 do
		table.insert(specs, { name = "Vein", size = Vector3.new(w * 0.8, 0.22, 0.55), cf = CFrame.new(0, -thick - 0.3, z0 + i * l * 0.28) * rot(0, i * 14, 0), color = GOLD, material = NEON, glow = true })
	end
	table.insert(specs, { name = "VeinSpine", size = Vector3.new(0.55, 0.22, l * 0.82), cf = CFrame.new(w * 0.12, -thick - 0.3, z0) * rot(0, 8, 0), color = GOLD, material = NEON, glow = true })
	for _, s in { -1, 1 } do
		table.insert(specs, { name = "RimX", size = Vector3.new(0.45, thick * 0.9, l), cf = CFrame.new(s * w * 0.5, -thick * 0.5, z0), color = GOLD_HOT, material = NEON, glow = true })
		table.insert(specs, { name = "RimZ", size = Vector3.new(w, thick * 0.9, 0.45), cf = CFrame.new(0, -thick * 0.5, z0 + s * l * 0.5), color = GOLD_HOT, material = NEON, glow = true })
	end
	-- Studs on the brick top: the StudTile texture (G07; modelled studs read as Lego).
	return specs
end

-- One segment of the E strip: w wide, l long, local origin at the centre of its top face.
local function stripSpecs(w, l, topColor)
	return {
		{ name = "Top", size = Vector3.new(w, 0.6, l * 1.12), cf = CFrame.new(0, -0.3, 0), color = topColor, material = PLASTIC, tex = "StudTile" },
		{ name = "Body", size = Vector3.new(w * 0.96, 2.2, l * 1.1), cf = CFrame.new(0, -1.7, 0), color = GUN, material = METAL, tex = "RivetedSteel" },
		{ name = "Seam", size = Vector3.new(w * 0.92, 0.35, 0.5), cf = CFrame.new(0, 0.12, -l * 0.5), color = GOLD, material = NEON, glow = true },
		{ name = "WallL", size = Vector3.new(0.7, 2.9, l * 1.1), cf = CFrame.new(-w * 0.5, -1.3, 0), color = GUN_LIGHT, material = METAL, tex = "RivetedSteel" },
		{ name = "WallR", size = Vector3.new(0.7, 2.9, l * 1.1), cf = CFrame.new(w * 0.5, -1.3, 0), color = GUN_LIGHT, material = METAL, tex = "RivetedSteel" },
		{ name = "VeinU", size = Vector3.new(w * 0.7, 0.25, 0.45), cf = CFrame.new(0, -2.9, l * 0.15), color = GOLD, material = NEON, glow = true },
		{ name = "Crest", size = Vector3.new(w * 0.86, 0.4, 0.7), cf = CFrame.new(0, 0.3, -l * 0.5), color = GOLD_HOT, material = NEON, glow = true, alpha = 0 },
	}
end

-- The cantilever truss, local origin on the floor at the pivot, the arm along -Z from z = -4 to z = -40. Gunmetal
-- panels taper from 18 to 7 tall; gold chords and lattice; a white-hot strip on the leading (+X) face.
local TRUSS_PANELS = 8
local function trussSpecs()
	local specs = {
		{ name = "Chord", size = Vector3.new(1.6, 1.1, 33.6), cf = CFrame.new(0, 0.55, -20.8), color = GUN_LIGHT, material = METAL, tex = "RivetedSteel" },
		{ name = "Collar", size = Vector3.new(3.2, 6, 3.2), cf = CFrame.new(0, 3, -3.4), color = GUN, material = METAL, tex = "RivetedSteel" },
	}
	for i = 1, TRUSS_PANELS do
		local h = 18 - 9 * (i - 1) / (TRUSS_PANELS - 1)
		local zc = -(4 + 4.2 * (i - 0.5))
		table.insert(specs, { name = "Panel", size = Vector3.new(1.0, h, 4.25), cf = CFrame.new(0, h * 0.5, zc), color = GUN, material = METAL, kit = "Truss" })
		table.insert(specs, { name = "TopChord", size = Vector3.new(1.5, 0.7, 4.6), cf = CFrame.new(0, h, zc), color = GOLD, material = NEON, glow = true })
		local diag = math.sqrt(h * h + 16)
		table.insert(specs, { name = "Lattice", size = Vector3.new(1.25, 0.45, diag), cf = CFrame.new(0, h * 0.5, zc) * CFrame.Angles(math.atan2(h, 4.2) * (if i % 2 == 0 then 1 else -1), 0, 0), color = GOLD, material = NEON, glow = true })
		table.insert(specs, { name = "Lead", size = Vector3.new(0.3, 0.5, 4.4), cf = CFrame.new(0.68, h - 0.35, zc), color = CORE, material = NEON })
		table.insert(specs, { name = "Rivet", size = Vector3.new(1.3, 0.8, 0.8), cf = CFrame.new(0, h * 0.25, zc + 1.7), color = GOLD_HOT, material = NEON, glow = true })
	end
	table.insert(specs, { name = "Tip", size = Vector3.new(1.8, 9, 1.4), cf = CFrame.new(0, 4.5, -37.6), color = GOLD_HOT, material = NEON, glow = true })
	return specs
end

-- The Q disc, local origin at the centre of its earth top face; the torn bowl steps down 11 studs underneath. Gunmetal
-- steps with two molten-gold annuli (the rim ring and an inner ring) and gold veins radiating across the underside.
local DISC_R = 40
local DISC_STEPS = { { 40, 3, GUN }, { 32, 3, GUN_LIGHT }, { 22, 3, GUN }, { 12, 2, GUN_LIGHT } }
local function discSpecs(topColor)
	local specs = {
		{ name = "Earth", shape = CYL, size = Vector3.new(1.6, DISC_R * 2, DISC_R * 2), cf = CFrame.new(0, -0.8, 0) * Z90, color = topColor, material = PLASTIC, tex = "StudTile" },
	}
	local y = -1.6
	for i, step in DISC_STEPS do
		local r, h, col = step[1], step[2], step[3]
		table.insert(specs, { name = "Step" .. i, shape = CYL, size = Vector3.new(h, r * 2 - 0.4, r * 2 - 0.4), cf = CFrame.new(0, y - h * 0.5, 0) * Z90, color = col, material = PLASTIC, kit = "RimDisc" })
		if i == 1 or i == 3 then
			table.insert(specs, { name = "Annulus" .. i, shape = CYL, size = Vector3.new(0.3, r * 2 - 0.8, r * 2 - 0.8), cf = CFrame.new(0, y - h - 0.1, 0) * Z90, color = GOLD, material = NEON, glow = true })
		end
		y -= h
	end
	-- Radial veins on the underside of the outer step (between the gold annuli), and a white-hot core plug.
	for k = 0, 7 do
		local a = k * math.pi / 4 + 0.2
		table.insert(specs, { name = "Vein", size = Vector3.new(1.0, 0.35, 8), cf = CFrame.new(math.cos(a) * 27, -7.85, math.sin(a) * 27) * CFrame.Angles(0, -a + math.pi / 2, 0), color = GOLD_HOT, material = NEON, glow = true })
	end
	table.insert(specs, { name = "Core", shape = CYL, size = Vector3.new(0.4, 9, 9), cf = CFrame.new(0, y - 0.15, 0) * Z90, color = GOLD_HOT, material = NEON, glow = true })
	-- Brick studs on the earth top: its StudTile texture (G07).
	return specs
end

-- A rim plate that locks upright round the disc: local origin at its foot, standing along +Y, facing outward (+Z).
local RIM_PLATE = {
	{ name = "Plate", size = Vector3.new(11.5, 7.42, 1.44), cf = CFrame.new(0, 3.5, 0) * CFrame.Angles(0, math.pi, 0), color = GOLD_DEEP, material = METAL, kit = "SlabTorn" },
	{ name = "Trim", size = Vector3.new(10.4, 0.7, 1.5), cf = CFrame.new(0, 7, 0), color = GOLD, material = NEON, glow = true },
	{ name = "Band", size = Vector3.new(10.2, 0.5, 1.4), cf = CFrame.new(0, 2.2, 0), color = GOLD, material = NEON, glow = true },
	{ name = "Rivet", size = Vector3.new(1.4, 1.4, 1.5), cf = CFrame.new(0, 4.8, 0.1), color = CORE, material = NEON },
}

-- The hard-light spade: a curved horn blade of gold planes with a white-hot edge (the lift lever, every cast). Local
-- origin at its grip, the blade along -Z, curving up.
local SPADE = {
	{ name = "Shank", size = Vector3.new(0.5, 0.5, 2.4), cf = CFrame.new(0, 0, -1.2), color = GOLD, material = NEON, glow = true },
	{ name = "Blade", size = Vector3.new(1.9, 0.25, 1.8), cf = CFrame.new(0, 0.25, -3.1) * rot(18, 0, 0), color = GOLD, material = NEON, glow = true },
	{ name = "Tip", size = Vector3.new(1.4, 0.2, 0.9), cf = CFrame.new(0, 0.75, -4.2) * rot(38, 0, 0), color = GOLD_HOT, material = NEON, glow = true },
	{ name = "Edge", size = Vector3.new(1.95, 0.12, 0.2), cf = CFrame.new(0, 0.95, -4.6) * rot(38, 0, 0), color = CORE, material = NEON },
	{ name = "Haze", size = Vector3.new(2.3, 0.6, 3.4), cf = CFrame.new(0, 0, -3.1), color = GUN, material = PLASTIC, alpha = 0.55 },
}

-- A lift glyph over a Lifted enemy (Mark verb): two gold chevrons pointing up and a white-hot dot.
local GLYPH = {
	{ name = "ChevL1", size = Vector3.new(0.35, 1.6, 0.35), cf = CFrame.new(-0.5, 0, 0) * rot(0, 0, -40), color = GOLD, material = NEON, glow = true },
	{ name = "ChevR1", size = Vector3.new(0.35, 1.6, 0.35), cf = CFrame.new(0.5, 0, 0) * rot(0, 0, 40), color = GOLD, material = NEON, glow = true },
	{ name = "ChevL2", size = Vector3.new(0.3, 1.3, 0.3), cf = CFrame.new(-0.42, 0.9, 0) * rot(0, 0, -40), color = GOLD_HOT, material = NEON, glow = true },
	{ name = "ChevR2", size = Vector3.new(0.3, 1.3, 0.3), cf = CFrame.new(0.42, 0.9, 0) * rot(0, 0, 40), color = GOLD_HOT, material = NEON, glow = true },
	{ name = "Dot", size = Vector3.new(0.5, 0.5, 0.5), cf = CFrame.new(0, -0.9, 0), color = CORE, material = NEON },
}

-- ── Spade holders: one spade per caster, handed from cast to cast so an M1 string never blinks ─────────
local holders = {}
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

-- Spade frame: on the beetle's head socket (CastOrigin, between the horns, blade forward-down like the horn's spade) or
-- in the avatar's casting hand (PetController's Hand point), blade forward.
local function spadeFrame(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			return socket.WorldCFrame * rot(-12, 0, 0)
		end
		return nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0) * rot(-90, 0, 0)
	end
	return nil
end

local function spadeFor(st)
	local key = casterKey(st)
	local h = holders[key]
	if h and h.spade.model then
		h.owner = st.castId
		h.releasedAt = nil
		return h
	end
	h = { key = key, spade = Construct.new(SPADE, if st.kind == "pet" then 1.3 else 0.9, "S37Spade"), owner = st.castId }
	h.spade:SetAlpha(1)
	holders[key] = h
	return h
end

function releaseProp(st, linger)
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		h.releasedAt = serverNow() + (linger or 0.6)
	end
end

-- The spade layer: summoned at wind-up, flares white at release, follows the socket every frame.
local function spadeLayer(st)
	local h = spadeFor(st)
	st.spadeHolder = h
	addLayer(st, function(t)
		local frame = spadeFrame(st)
		if not frame or h.owner ~= st.castId then
			return t < st.tailUntil
		end
		local appear = smooth(window(t, st.windupAt, st.windupAt + 0.12))
		h.spade:PivotTo(frame)
		h.spade:SetAlpha(1 - appear)
		h.spade:SetGlow(envelope(t, st.releaseAt - 0.05, st.releaseAt + 0.25, 0.05, 0.2))
		stamp(st, "spade", appear)
		st.spadeTip = h.spade:Point(Vector3.new(0, 0.9, -4.6))
		return t < st.tailUntil
	end)
end

-- The pivot of the cantilever and the horn shaft: the beetle's wing cases (Body group pivot) or the avatar's hand.
local function wingCasePoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local sk = model and skinnedRig(model)
		if sk then
			return sk.body.WorldPosition
		end
		local rig = model and rigOf(model)
		local body = rig and rig.byName.Body
		if body then
			return body.pivot.Position
		end
		return model and model.PrimaryPart and model.PrimaryPart.Position
	end
	local _, hand, root = avatarParts(st.userId)
	return (hand and hand.Position) or (root and root.Position)
end

-- ── Helpers shared by the moves ────────────────────────────────────────────────────────────────────
local Moves = {}
local GOLDTINT = { emissive = GOLD, core = CORE, dark = GUN }
local STEELTINT = { emissive = GOLD_HOT, core = CORE, dark = STEEL }
local LIB = "Atlasback" -- species Niagara library (S37AtlasbackNiagara, registered at module start)

local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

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

local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

local function floorTint(color)
	return { emissive = GOLD, core = CORE, dark = color or EARTH }
end

-- M1 · Spade nudge. Beats 1 and 2: the horn scoops under a 12 x 12 slab of floor in the fan; its outline cracks gold
-- through the wind-up, the slab levers up on its far edge (standing 12 tall, gunmetal underside and molten veins to the
-- camera at contact) and slaps down beyond it like a pancake. Beat 3 (finisher): a slab tears up in front of the caster,
-- is thrown end over end and planted upright on the target, 15 tall, in a white-hot crack burst.
function Moves.M1(st)
	spadeLayer(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = if typeof(fp.direction) == "Vector3" then unitFlat(fp.direction, st.direction) else st.direction
	local right = rightOf(dir)
	local beat = st.beat or 1
	if not st.finisher then
		local radius = fp.radius or 27
		local W, L = 12, 12
		local hinge, floorColor = floorHit(origin + dir * (radius * 0.55))
		st.floorY = hinge.Y
		local slab = construct(st, slabSpecs(W, L, 2.4, earthTop(floorColor), true), 1, "SpadeSlab", GUN)
		slab:SetAlpha(1)
		local base = CFrame.lookAt(hinge, hinge + dir)
		-- The hole it leaves (pit with molten edges) and the cracks that run out across the fan.
		local holeCentre = hinge - dir * (L * 0.5)
		local hole = ownPart(st, INK, PLASTIC)
		local edges = {}
		for i = 1, 4 do
			edges[i] = ownPart(st, GOLD, NEON)
		end
		local cracks = {}
		local half = math.rad((fp.angle or 140) * 0.5) * 0.8
		for i = 1, 5 do
			local a = -half + (i - 1) / 4 * half * 2 + (hash(i * 3.1 + beat) - 0.5) * 0.12
			local d = (dir * math.cos(a) + right * math.sin(a))
			local from = holeCentre + d * 5
			local to = origin + d * (radius * (0.86 + 0.08 * hash(i + beat * 7)))
			cracks[i] = { part = ownPart(st, GOLD, NEON), from = from, to = to, delay = 0.02 * i }
		end
		local landed = false
		addLayer(st, function(t)
			local lever = st.releaseAt - 0.06
			local theta
			if t < lever then
				theta = 0
			elseif t < st.contactAt then
				theta = 90 * smooth(window(t, lever, st.contactAt)) ^ 0.8
			else
				theta = 90 + 90 * window(t, st.contactAt, st.contactAt + 0.16) ^ 1.6
			end
			local sink = smooth(window(t, st.tailUntil - 0.18, st.tailUntil))
			slab:PivotTo(base * CFrame.new(0, -2.6 * sink, 0) * CFrame.Angles(-rad(theta), 0, 0))
			slab:SetAlpha(if t < lever then 1 else sink * 0.9) -- flush with the floor until it levers up (no z-fight)
			slab:SetGlow(envelope(t, st.contactAt - 0.05, st.contactAt + 0.3, 0.05, 0.25))
			stamp(st, "slab", 12 * math.sin(rad(theta)) + 0.01)
			if theta >= 180 and not landed then
				landed = true
				local at = hinge + dir * (L * 0.5)
				cue("SlabSlap", st, at)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(at), size = 16, lifetime = 0.6, color = floorTint(floorColor) })
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(at), size = 10, lifetime = 0.7, color = floorTint(floorColor) })
			end
			-- Hole and cracks: outline glows through the wind-up, cracks run out at release, fade over the tail.
			local glow = smooth(window(t, st.windupAt, st.releaseAt))
			local fade = window(t, st.contactAt + 0.1, st.tailUntil)
			local holeOn = t >= lever
			hole.Size = Vector3.new(W - 0.6, 0.12, L - 0.6)
			hole.CFrame = CFrame.lookAt(holeCentre + UP * 0.05, holeCentre + UP * 0.05 + dir)
			hole.Transparency = if holeOn then 0.1 + 0.9 * fade else 1
			local corners = { holeCentre + (dir + right) * 6, holeCentre + (dir - right) * 6, holeCentre + (-dir - right) * 6, holeCentre + (-dir + right) * 6 }
			for i, e in edges do
				stripBetween(e, corners[i], corners[i % 4 + 1], 0.5, 0.16, 0.08)
				e.Transparency = 1 - glow * (1 - fade) * 0.95
			end
			for _, c in cracks do
				local k = easeOut(window(t, st.releaseAt + c.delay, st.contactAt + 0.04 + c.delay), 2)
				stripBetween(c.part, c.from, c.from:Lerp(c.to, k), 0.42, 0.14, 0.07)
				c.part.Transparency = if k > 0 then 0.05 + 0.95 * fade else 1
				c.part.Color = GOLD:Lerp(CORE, envelope(t, st.contactAt - 0.02, st.contactAt + 0.12, 0.02, 0.1))
			end
			stamp(st, "cracks", glow * (1 - fade))
			if t >= st.contactAt and not st.sprayed then
				st.sprayed = true
				cue("Scoop", st, hinge)
				burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAt(holeCentre, holeCentre + right) , size = 12, lifetime = 0.7, color = floorTint(floorColor) })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(hinge + UP * 3), size = 10, lifetime = 0.45, color = GOLDTINT })
				burst(st, "Energy", "Starburst", { at = cameraFacing(hinge + UP * 6), size = 11, lifetime = 0.3, color = GOLDTINT }) -- white-hot contact on the lever edge
			end
			return t < st.tailUntil
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			local side = if beat == 2 then 1 else -1
			motion.rootPivot = Vector3.new(0, 0, 1.6)
			motion.root = CFrame.new(0, -0.3 * load + 0.2 * strike, 0) * rot(-8 * load + 10 * strike, side * 8 * strike, 0)
			poseCh(motion, "head", rot(-30, side * 10, 0), load)
			poseCh(motion, "head", rot(36, side * 22, side * 8), strike)
			poseCh(motion, "hornL", rot(16, 0, 0), strike)
			poseCh(motion, "hornR", rot(16, 0, 0), strike)
			poseCh(motion, "jaw", rot(-14, 0, 0), strike)
			poseCh(motion, if side > 0 then "foreR" else "foreL", rot(22, 0, 0), load)
			poseCh(motion, if side > 0 then "foreR" else "foreL", rot(-10, 0, 0), strike)
			plantLegs(motion, 0.5 * load + 0.4 * strike, 0)
		end
		return
	end
	-- Finisher: tear a slab up in front of the caster, throw it end over end, plant it upright on the target.
	local target, floorColor = floorHit(origin)
	st.floorY = target.Y
	local W, L = 12, 15
	local slab = construct(st, slabSpecs(W, L, 2.6, earthTop(floorColor), false), 1, "ThrownSlab", GUN)
	slab:SetAlpha(1)
	local fromFloor = floorHit((st.origin or origin) + st.direction * 5)
	local planted = CFrame.lookAt(target, target + dir) * CFrame.new(0, L * 0.5 - 1.2, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	local burstStar = mesh(st, "StarBurst", { material = NEON, color = GOLD, outline = true, outlineColor = GUN, size = Vector3.new(15, 15, 15), cframe = HIDDEN })
	local coreStar = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.new(9, 9, 9), cframe = HIDDEN })
	local ring = mesh(st, "RingTorus", { material = NEON, color = GOLD_HOT, outline = true, outlineColor = GUN, size = Vector3.new(8, 1, 8), cframe = HIDDEN })
	local haze = mesh(st, "SphereShell", { material = PLASTIC, color = GUN, outline = false, transparency = 0.55, size = Vector3.one * 14, cframe = HIDDEN })
	local cracks = {}
	for i = 1, 7 do
		local a = i * math.pi * 2 / 7 + 0.3
		cracks[i] = { part = ownPart(st, GOLD, NEON), to = target + (dir * math.cos(a) + right * math.sin(a)) * (12 + 3 * hash(i * 1.7)) }
	end
	local hit = false
	addLayer(st, function(t)
		local frame
		if t < st.releaseAt then
			-- Torn up out of the floor and stood on end over the wind-up.
			local k = smooth(window(t, st.windupAt, st.releaseAt))
			frame = CFrame.lookAt(fromFloor, fromFloor + dir) * CFrame.new(0, 7.5 * k - 1.3 * (1 - k), 0) * CFrame.Angles(-math.pi / 2 * k, 0, 0)
		elseif t < st.contactAt then
			local k = window(t, st.releaseAt, st.contactAt)
			local pos = (fromFloor + UP * 7.5):Lerp(target + UP * (L * 0.5 - 1.2), k) + UP * (10 * 4 * k * (1 - k))
			frame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.pi / 2 - math.pi * 2 * (1 - k), 0, 0)
		else
			local sink = smooth(window(t, st.tailUntil - 0.2, st.tailUntil))
			frame = planted * CFrame.new(0, 0, L * 0.5 * sink) -- sinks along its long axis into the ground
		end
		slab:PivotTo(frame)
		slab:SetAlpha(if t < st.windupAt + 0.02 then 1 else smooth(window(t, st.tailUntil - 0.12, st.tailUntil)))
		slab:SetGlow(envelope(t, st.contactAt - 0.04, st.contactAt + 0.35, 0.04, 0.3) + 0.35 * envelope(t, st.releaseAt - 0.05, st.contactAt, 0.05, 0.05))
		stamp(st, "thrownSlab", if t >= st.contactAt then L - 1.2 else 1)
		if t >= st.contactAt and not hit then
			hit = true
			cue("SlabPlant", st, target)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(target + UP * 4), size = 16, lifetime = 0.5, color = GOLDTINT })
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(target), size = 12, lifetime = 0.8, color = floorTint(floorColor) })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(target), size = 18, lifetime = 0.8, color = floorTint(floorColor) })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(target), size = 18, lifetime = 0.5, color = GOLDTINT })
		end
		local b = window(t, st.contactAt, st.contactAt + 0.45)
		local grow = easeOut(window(t, st.contactAt, st.contactAt + 0.07), 2)
		if t >= st.contactAt then
			local face = cameraFacing(target + UP * 6)
			if burstStar then
				burstStar:SetSize(Vector3.new(15, 15, 15) * (0.4 + 0.7 * grow))
				burstStar:PivotTo(face * CFrame.Angles(0, 0, t * 2))
				burstStar:SetTransparency(clamp01(b ^ 1.1))
			end
			if coreStar then
				coreStar:SetSize(Vector3.new(9, 9, 9) * (0.4 + 0.6 * grow))
				coreStar:PivotTo(face * CFrame.Angles(0, 0, -t * 3) * CFrame.new(0, 0, 0.5))
				coreStar:SetTransparency(clamp01((b - 0.15) * 1.8))
			end
			if ring then
				local r = 8 + 18 * easeOut(b, 2.2)
				ring:SetSize(Vector3.new(r, 1.2 * (1 - b) + 0.2, r))
				ring:PivotTo(face * CFrame.Angles(math.pi / 2, 0, 0))
				ring:SetTransparency(clamp01(b ^ 1.5))
			end
			if haze then
				haze:SetSize(Vector3.one * (13 + 8 * b))
				haze:PivotTo(CFrame.new(target + UP * 5))
				haze:SetTransparency(0.55 + 0.45 * b)
			end
			stamp(st, "finisherBurst", 15 * grow * (1 - b))
		else
			hide(burstStar)
			hide(coreStar)
			hide(ring)
			hide(haze)
		end
		local ck = easeOut(window(t, st.contactAt, st.contactAt + 0.08), 2)
		local cf = window(t, st.contactAt + 0.15, st.tailUntil)
		for _, c in cracks do
			stripBetween(c.part, target, target:Lerp(c.to, ck), 0.6, 0.15, 0.07)
			c.part.Transparency = if ck > 0 then 0.05 + 0.95 * cf else 1
			c.part.Color = CORE:Lerp(GOLD, window(t, st.contactAt, st.contactAt + 0.25))
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.25)
		motion.rootPivot = Vector3.new(0, 0, 1.6)
		motion.root = CFrame.new(0, 0.5 * strike - 0.4 * load, 0) * rot(-12 * load + 22 * strike, 0, 0)
		poseCh(motion, "head", rot(-34, 0, 0), load)
		poseCh(motion, "head", rot(48, 0, 0), strike)
		poseCh(motion, "hornL", rot(20, 0, -6), strike)
		poseCh(motion, "hornR", rot(20, 0, 6), strike)
		poseCh(motion, "foreL", rot(28, 0, 0), load)
		poseCh(motion, "foreR", rot(28, 0, 0), load)
		poseCh(motion, "foreL", rot(-16, 0, 0), strike)
		poseCh(motion, "foreR", rot(-16, 0, 0), strike)
		plantLegs(motion, load + strike, 0.5)
	end
end

-- E · Atlas heave (rebuilt after the lead's review, 1 Dec). The strip of ground, 24 wide, tears along a molten-gold seam
-- through the wind-up while the horn digs under its near end; the near end peels up on the horn, then the beetle whips it
-- like a rug: a rolling ridge runs away down the lane with the server's sweep front, growing to 25 tall, its crest curling
-- over with a white-hot lip, roots and dark earth trailing under it, lifting what it passes. Every piece of the strip is
-- laid end to end along the wave (a chain from the floor to the crest), so the ridge reads as one rug of ground: studded
-- floor brick on top, gunmetal underside, dark earth below. The strip starts 8 studs ahead of the caster and the ridge
-- grows over its first 16 studs, so the camera cone and the caster's surroundings stay clear (law 8).
local STRIP_SEGMENTS = 22
function Moves.E(st)
	spadeLayer(st)
	local fp = st.footprint or {}
	local O = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local D = if typeof(fp.direction) == "Vector3" then unitFlat(fp.direction, st.direction) else st.direction
	local R = rightOf(D)
	local width = math.min(fp.width or 24, 24) - 0.4
	local length = fp.length or 60
	local floorPos, floorColor = floorHit(O + D * (length * 0.5))
	local floorY = floorPos.Y
	st.floorY = floorY
	local s0 = 8
	local segLen = (length - s0) / STRIP_SEGMENTS
	local brick = GUN_LIGHT -- law 5 (lead review, 1 Dec): the summoned strip is palette brick, gunmetal; floor colour is for debris only
	local studColor = Color3.fromRGB(214, 150, 62) -- bronze-gold studs
	local dirt = INK -- the deep gunmetal underside and curl (the dark value)
	local segs = {}
	for i = 1, STRIP_SEGMENTS do
		segs[i] = {
			a = s0 + (i - 1) * segLen,
			b = s0 + i * segLen,
			top = ownTex(st, brick, PLASTIC, "StudTile"),
			under = ownTex(st, GUN, PLASTIC, "RivetedSteel"), -- deep gunmetal underside
			earth = ownTex(st, dirt, PLASTIC, "RivetedSteel"),
			seamL = ownKit(st, GOLD, NEON, "GlassPane"),
			seamR = ownKit(st, GOLD, NEON, "GlassPane"),
			studL = ownKit(st, studColor, PLASTIC, "none", CYL), -- the top's StudTile texture carries the studs (G07)
			studR = ownKit(st, studColor, PLASTIC, "none", CYL),
			vein = ownKit(st, GOLD, NEON, "BeamCylinder"), -- a molten crack across the torn brick (value contrast and the hot read, gate6)
			veinAt = (hash(i * 3.3) - 0.5) * 0.6,
			veinTurn = (hash(i * 7.9) - 0.5) * 30,
		}
	end
	local crestBar = ownKit(st, CORE, NEON, "BeamCylinder")
	local crestGlow = ownKit(st, GOLD_HOT, NEON, "GlassPane")
	local roots = {}
	for i = 1, 8 do
		roots[i] = { part = ownKit(st, ROOT, PLASTIC, "BeamCylinder"), across = (i - 4.5) / 4 * width * 0.42, back = 1 + (i % 3) * 1.2, len = 4 + 3 * hash(i * 2.7), w = 0.5 + 0.4 * hash(i * 5.1) }
	end
	local outline = {}
	for i = 1, 3 do
		outline[i] = ownPart(st, GOLD, NEON)
	end
	local sweepT = (fp.sweep and fp.sweep.duration) or 0.5
	local PEEL, RIDGE, BACK, FRONT, GROW = 6, 25, 14, 3.2, 28 -- gate6/7: a gentle back slope, and the ridge grows to 25 only past ~36 studs, so near the caster it is a low hump and the tall crest reads as a wave in perspective, not a wall
	-- Height and forward curl of the rug at arc position s.
	local function front(t)
		local k = window(t, st.contactAt, st.contactAt + sweepT)
		return s0 + (length - s0) * k, k
	end
	local function shape(s, t)
		local peel = smooth(window(t, st.releaseAt - 0.25, st.contactAt)) * (1 - smooth(window(t, st.contactAt, st.contactAt + 0.12)))
		local y = PEEL * peel * math.max(0, 1 - (s - s0) / 10) ^ 1.5
		local dx = 0
		if t >= st.contactAt then
			local p = front(t)
			local fade = 1 - smooth(window(t, st.contactAt + sweepT + 0.05, st.contactAt + sweepT + 0.35))
			local amp = RIDGE * math.max(0.25, smooth((p - s0) / GROW)) * fade
			local d = s - p
			local bump = if d < 0 then math.exp(-(d / BACK) ^ 2) else math.exp(-(d / FRONT) ^ 2)
			y = math.max(y, amp * bump)
			dx = 5 * (amp / RIDGE) * math.exp(-((d + 1.2) / 2.6) ^ 2) -- the crest lip curls forward over the front
			-- The far end flicks up like a rug's edge as the ridge arrives.
			local crack = envelope(t, st.contactAt + sweepT - 0.06, st.contactAt + sweepT + 0.3, 0.08, 0.2)
			y = math.max(y, 14 * crack * math.max(0, 1 - (length - s) / 8) ^ 1.5)
		end
		return y, dx
	end
	local function pointAt(s, t, sink)
		local y, dx = shape(s, t)
		local p = O + D * (s + dx)
		return Vector3.new(p.X, floorY + math.max(y, 0) + 0.15 - sink, p.Z), y
	end
	local fired = {}
	addLayer(st, function(t)
		local visible = t >= st.windupAt + 0.02
		local sinkK = smooth(window(t, st.tailUntil - 0.4, st.tailUntil))
		local sink = 3 * sinkK
		local crestY, crestP, crestUp = 0, nil, UP
		for _, sg in segs do
			local a, ya = pointAt(sg.a, t, sink)
			local b, yb = pointAt(sg.b, t, sink)
			local along = b - a
			local len = along.Magnitude
			if len < 1e-3 then
				along, len = D, segLen
			end
			local f = along / len
			local up = R:Cross(f)
			local frame = CFrame.fromMatrix((a + b) * 0.5, R, up)
			local L = len * 1.1 + 0.2 -- each piece reaches its neighbours: one rug from the floor to the crest
			local lift = math.max(ya, yb)
			local hot = clamp01(lift / 10)
			local parts = {
				{ sg.top, Vector3.new(width, 0.6, L), CFrame.new(0, -0.3, 0) },
				{ sg.under, Vector3.new(width * 0.97, 1.5, L), CFrame.new(0, -1.35, 0) },
				{ sg.earth, Vector3.new(width * 0.9, 0.9, L * 0.96), CFrame.new(0, -2.5, 0) },
				{ sg.seamL, Vector3.new(0.5, 1.6, L), CFrame.new(-width * 0.5, -1.0, 0) },
				{ sg.seamR, Vector3.new(0.5, 1.6, L), CFrame.new(width * 0.5, -1.0, 0) },
				{ sg.studL, Vector3.new(0.5, 1.7, 1.7), CFrame.new(-width * 0.25, 0.2, 0) * Z90 },
				{ sg.studR, Vector3.new(0.5, 1.7, 1.7), CFrame.new(width * 0.25, 0.2, 0) * Z90 },
				{ sg.vein, Vector3.new(width * 0.8, 0.2, 0.45), CFrame.new(0, 0.02, sg.veinAt * L) * CFrame.Angles(0, rad(sg.veinTurn), 0) },
			}
			for i, row in parts do
				local part = row[1]
				part.Size = row[2]
				part.CFrame = frame * row[3]
				if not visible then
					part.Transparency = 1
				elseif i == 4 or i == 5 or i == 8 then
					-- The tear seams glow molten while the strip is up, white-hot at the crest.
					part.Transparency = math.max(1 - math.max(math.min(1, hot * 2), 0.35 * smooth(window(t, st.windupAt, st.releaseAt))), sinkK)
					part.Color = GOLD:Lerp(CORE, clamp01((lift - 14) / 10))
				else
					part.Transparency = 0.85 * sinkK
				end
			end
			if lift > crestY then
				crestY = lift
				crestP = if ya > yb then a else b
				crestUp = up
			end
		end
		stamp(st, "strip", crestY + 0.01)
		-- The white-hot crest lip and the roots and earth trailing under it.
		local ridgeOn = crestY > 8 and t >= st.contactAt and sinkK < 1
		if ridgeOn and crestP then
			local lip = crestP + crestUp * 0.6
			crestBar.Size = Vector3.new(width - 0.4, 1.2, 1.3)
			crestBar.CFrame = CFrame.fromMatrix(lip, R, crestUp)
			crestGlow.Size = Vector3.new(width + 0.8, 2.6, 2.8)
			crestGlow.CFrame = CFrame.fromMatrix(lip - crestUp * 0.3, R, crestUp)
			crestBar.Transparency, crestGlow.Transparency = 0, 0.4
			for i, r in roots do
				local top = crestP - crestUp * 2.6 - D * r.back + R * r.across
				local sway = Vector3.new(math.sin(t * 9 + i), 0, math.cos(t * 7 + i)) * 0.8
				barBetween(r.part, top, top - UP * r.len + sway, r.w)
				r.part.Transparency = 0
			end
		else
			crestBar.Transparency, crestGlow.Transparency = 1, 1
			for _, r in roots do
				r.part.Transparency = 1
			end
		end
		-- The tear line: molten seams on the floor round the strip, hot through the whip, then cooling.
		local glow = smooth(window(t, st.windupAt, st.releaseAt))
		local cool = window(t, st.contactAt + sweepT + 0.2, st.tailUntil)
		local a, b = O + D * s0, O + D * length
		local half = width * 0.5 + 0.3
		stripBetween(outline[1], a - R * half, b - R * half, 0.6, 0.15, 0.08)
		stripBetween(outline[2], a + R * half, b + R * half, 0.6, 0.15, 0.08)
		stripBetween(outline[3], b - R * half, b + R * half, 0.6, 0.15, 0.08)
		for _, o in outline do
			o.Transparency = 1 - glow * (1 - cool) * 0.95
			o.Color = GOLD:Lerp(CORE, envelope(t, st.releaseAt - 0.1, st.contactAt + sweepT, 0.1, 0.2) * 0.7)
		end
		stamp(st, "tearLine", glow * (1 - cool))
		if t >= st.releaseAt and not fired.release then
			fired.release = true
			cue("HeaveRip", st, a)
			burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAt(a, a + R), size = 16, lifetime = 0.8, color = floorTint(floorColor) })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(a + UP * 4), size = 14, lifetime = 0.5, color = GOLDTINT })
		end
		-- Crest bursts as the ridge front runs: one every ~9 studs, at the crest.
		if t >= st.contactAt then
			local p, k = front(t)
			for n = 1, 6 do
				local sAt = s0 + (n - 0.5) * (length - s0) / 6
				if p >= sAt and not fired[n] then
					fired[n] = true
					local at = Vector3.new(0, floorY, 0) + flat(O + D * sAt)
					local _, yNow = pointAt(sAt, t, 0)
					if n == 1 then
						cue("HeaveWhip", st, at)
					end
					burst(st, "Energy", "Starburst", { at = cameraFacing(at + UP * (yNow + 1)), size = 14, lifetime = 0.3, color = GOLDTINT })
					speciesBurst(st, "HeaveRidge", { at = cameraFacing(at), size = 34, lifetime = 0.9, color = floorTint(floorColor) })
					if st.quality == "Full" and n % 2 == 0 then
						burst(st, "Impact", "DustSkirt", { at = CFrame.new(at), size = 18, lifetime = 0.8, color = floorTint(floorColor) })
					end
				end
			end
			if k >= 1 and not fired.ending then
				fired.ending = true
				local endAt = Vector3.new(0, floorY, 0) + flat(b)
				cue("HeaveCrack", st, endAt)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(endAt + UP * 8), size = 20, lifetime = 0.5, color = GOLDTINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(endAt), size = 26, lifetime = 0.6, color = GOLDTINT })
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(endAt), size = 14, lifetime = 0.9, color = floorTint(floorColor) })
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local dig = envelope(t, st.windupAt, st.releaseAt, 0.2, 0.08)
		local heave = envelope(t, st.releaseAt - 0.12, st.contactAt + 0.12, 0.12, 0.1)
		local whip = envelope(t, st.contactAt, st.contactAt + sweepT + 0.2, 0.05, 0.25)
		local wob = math.sin((t - st.contactAt) * 22) * whip
		motion.rootPivot = Vector3.new(0, 0, 1.4)
		motion.root = CFrame.new(0, -0.5 * dig + 0.9 * heave, 0.4 * dig) * rot(-10 * dig + 26 * heave - 8 * whip, 8 * wob, 0)
		poseCh(motion, "head", rot(-40, 0, 0), dig)
		poseCh(motion, "head", rot(55, 0, 0), heave)
		poseCh(motion, "head", rot(-25, 18 * wob, 10 * wob), whip)
		poseCh(motion, "hornL", rot(24, 0, -8), heave)
		poseCh(motion, "hornR", rot(24, 0, 8), heave)
		poseCh(motion, "wingCases", rot(6, 6 * wob, 0), whip)
		poseCh(motion, "foreL", rot(30, 0, -10), dig)
		poseCh(motion, "foreR", rot(30, 0, 10), dig)
		plantLegs(motion, dig + heave, heave)
		poseCh(motion, "tail", rot(-18, 0, 0), heave)
	end
end

-- F · False floor. A faceted gold hard-light plate assembles on the floor under the enemies (a hex sigil turning round it)
-- through the wind-up; at contact it shoots up 12 studs on four light jacks, its rim blades flare, then it drops out:
-- the panes split and fall as the lifted enemies come down.
local PANES = 12
function Moves.F(st)
	spadeLayer(st)
	local fp = st.footprint or {}
	local C, floorColor = floorHit(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin))
	st.floorY = C.Y
	local radius = math.min(fp.radius or 16, 16) - 0.8
	local dir = st.direction
	local base = CFrame.lookAt(C, C + dir)
	local panes, rims = {}, {}
	for i = 1, PANES do
		local a = (i - 0.5) * math.pi * 2 / PANES
		panes[i] = {
			body = ownKit(st, GOLD, NEON, "GlassPane"),
			edge = ownKit(st, CORE, NEON, "BeamCylinder"),
			a = a,
			tilt = if i % 2 == 0 then 4 else -4,
			fall = Vector3.new(math.cos(a), 0, math.sin(a)),
			spin = (hash(i * 5.3) - 0.5) * 6,
		}
		rims[i] = ownKit(st, GOLD_HOT, NEON, "GlassPane")
	end
	local hub = ownKit(st, GOLD_HOT, NEON, "lens", CYL)
	local under = ownKit(st, GUN, PLASTIC, "RimDisc", CYL)
	local jacks = {}
	for j = 1, 4 do
		jacks[j] = { a = ownKit(st, GOLD, NEON, "BeamCylinder"), b = ownKit(st, GOLD, NEON, "BeamCylinder"), angle = math.pi / 4 + (j - 1) * math.pi / 2 }
	end
	local sigil = mesh(st, "SigilRing", { material = NEON, color = GOLD, outline = true, outlineColor = GUN, size = Vector3.new(radius * 2, 0.2, radius * 2), cframe = HIDDEN })
	local shadow = mesh(st, "ShockDisc", { material = PLASTIC, color = GUN, outline = false, transparency = 0.5, size = Vector3.new(radius * 2, 0.2, radius * 2), cframe = HIDDEN })
	local fired = {}
	local HOLD = 0.45
	addLayer(st, function(t)
		local assemble = smooth(window(t, st.windupAt, st.releaseAt))
		local riseK = easeOut(window(t, st.contactAt, st.contactAt + 0.16), 2.4)
		local dropT = st.contactAt + HOLD
		local drop = window(t, dropT, dropT + 0.4)
		local h = 0.25 + 12 * riseK
		local plate = base * CFrame.new(0, h, 0)
		for i, p in panes do
			local r0, r1 = 2.2, radius
			local mid = (r0 + r1) * 0.5
			local local_ = CFrame.Angles(0, -p.a + math.pi / 2, 0) * CFrame.new(0, 0, -mid) * rot(p.tilt, 0, 0)
			local cf = plate * local_
			if drop > 0 then
				local fallOff = p.fall * (6 * drop) - UP * (14 * drop * drop)
				cf = (CFrame.new(fallOff) * cf) * CFrame.Angles(p.spin * drop, 0, p.spin * 0.6 * drop)
			end
			p.body.Size = Vector3.new(2 * math.pi * r1 / PANES * 0.82, 0.7, r1 - r0)
			p.body.CFrame = cf
			p.edge.Size = Vector3.new(2 * math.pi * r1 / PANES * 0.8, 0.45, 0.55)
			p.edge.CFrame = cf * CFrame.new(0, 0.35, -(r1 - r0) * 0.5)
			local alpha = if t < st.windupAt then 1 else 1 - assemble * 0.9
			alpha = math.max(alpha, drop)
			p.body.Transparency = math.max(alpha, 0.08)
			p.edge.Transparency = alpha
			p.body.Color = GOLD:Lerp(CORE, envelope(t, st.contactAt - 0.03, st.contactAt + 0.2, 0.03, 0.17) * 0.6)
			local rim = rims[i]
			rim.Size = Vector3.new(2 * math.pi * r1 / PANES * 0.7, 2.6 * riseK + 0.1, 0.6)
			rim.CFrame = cf * CFrame.new(0, 0.35 + rim.Size.Y * 0.5, -(r1 - r0) * 0.5 - 0.3)
			rim.Transparency = math.max(1 - riseK, drop)
		end
		hub.Size = Vector3.new(0.9, 4.2, 4.2)
		hub.CFrame = plate * CFrame.new(0, 0.2, 0) * Z90
		hub.Transparency = math.max(1 - assemble, drop)
		under.Size = Vector3.new(1.2, radius * 2 + 0.6, radius * 2 + 0.6)
		under.CFrame = plate * CFrame.new(0, -0.9, 0) * Z90
		under.Transparency = if riseK > 0 then math.max(0.35, drop) else 1
		-- Light jacks: an X of two bars per jack from the floor to the plate's underside.
		for _, j in jacks do
			local dirJ = Vector3.new(math.cos(j.angle), 0, math.sin(j.angle))
			local w = base:VectorToWorldSpace(dirJ)
			local foot = C + w * 9
			local top = foot + UP * (h - 1.2)
			barBetween(j.a, foot - w * 2.5, top + w * 2.5, 0.7)
			barBetween(j.b, foot + w * 2.5, top - w * 2.5, 0.7)
			local ja = if riseK > 0.02 then math.max(0.05, drop * 1.2) else 1
			j.a.Transparency, j.b.Transparency = ja, ja
		end
		local topY = if riseK > 0 then h + 0.35 + 2.6 * riseK else 0.4
		stamp(st, "plate", topY * (1 - drop))
		if sigil then
			sigil:SetSize(Vector3.new(radius * 2, 0.2, radius * 2) * (0.6 + 0.4 * assemble))
			sigil:PivotTo(CFrame.new(C + UP * 0.1) * CFrame.Angles(0, t * 1.6, 0))
			sigil:SetTransparency(if t < st.windupAt then 1 else 0.15 + 0.85 * window(t, st.contactAt, st.contactAt + 0.6))
		end
		if shadow then
			shadow:PivotTo(CFrame.new(C + UP * 0.06))
			shadow:SetTransparency(if riseK > 0 then 0.45 + 0.55 * drop else 1)
		end
		if t >= st.contactAt and not fired.lift then
			fired.lift = true
			cue("PlateLift", st, C)
			if not speciesBurst(st, "LiftFlare", { at = cameraFacing(C + UP * 6), size = 26, lifetime = 0.8, color = GOLDTINT }) then
				burst(st, "Energy", "Starburst", { at = cameraFacing(C + UP * 6), size = 20, lifetime = 0.5, color = GOLDTINT })
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 32, lifetime = 0.6, color = GOLDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 30, lifetime = 0.8, color = floorTint(floorColor) })
		end
		if t >= dropT and not fired.drop then
			fired.drop = true
			cue("PlateDrop", st, C)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(C + UP * 11), size = 22, lifetime = 0.6, color = GOLDTINT })
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.contactAt, 0.15, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 1.6)
		motion.root = CFrame.new(0, -0.35 * load + 0.4 * strike, 0) * rot(-6 * load + 16 * strike, 0, 0)
		poseCh(motion, "head", rot(-26, 0, 0), load)
		poseCh(motion, "head", rot(40, 0, 0), strike)
		poseCh(motion, "hornL", rot(18, 0, -10), strike)
		poseCh(motion, "hornR", rot(18, 0, 10), strike)
		poseCh(motion, "foreL", rot(34, 0, 0), load)
		poseCh(motion, "foreR", rot(34, 0, 0), load)
		poseCh(motion, "foreL", rot(-20, 0, 0), strike)
		poseCh(motion, "foreR", rot(-20, 0, 0), strike)
		plantLegs(motion, load, 0)
	end
end

-- R · Cantilever. Gunmetal armour plates fold out of the wing cases (the avatar's hand on a manual cast) into a truss 40
-- long, cocked back to the left through the wind-up. It swings through the whole fan in the 0.16 s before contact
-- (lead ruling), laying a molten-gold smear on the floor behind it, so the drawn front covers the footprint on the first
-- damaging frame; it overshoots, recoils and holds, then folds away.
local SMEAR = 15
function Moves.R(st)
	spadeLayer(st)
	local fp = st.footprint or {}
	local O = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local D = if typeof(fp.direction) == "Vector3" then unitFlat(fp.direction, st.direction) else st.direction
	local radius = fp.radius or 36.8
	local halfAngle = (fp.angle or 140) * 0.5
	local floorPos, floorColor = floorHit(O)
	local floorY = floorPos.Y
	st.floorY = floorY
	local truss = construct(st, trussSpecs(), 0.25, "Cantilever", INK)
	truss:SetAlpha(1)
	local smear = {}
	for i = 1, SMEAR do
		local ang = -halfAngle * 0.95 + (i - 1) / (SMEAR - 1) * halfAngle * 1.9
		smear[i] = { glow = ownPart(st, GOLD, NEON), dark = ownPart(st, GUN, PLASTIC), angle = ang, revealed = nil }
	end
	local swing0 = st.contactAt - 0.16
	local START, FINISH, OVER = -(halfAngle + 18), halfAngle - 6, halfAngle - 2 -- ends inside the fan (law 10, gate run 1)
	local function angleAt(t)
		if t < swing0 then
			return START
		elseif t < st.contactAt then
			local k = window(t, swing0, st.contactAt)
			return START + (FINISH - START) * (k * k * (3 - 2 * k))
		elseif t < st.contactAt + 0.1 then
			return FINISH + (OVER - FINISH) * easeOut(window(t, st.contactAt, st.contactAt + 0.1), 2)
		end
		return OVER - 6 * smooth(window(t, st.contactAt + 0.1, st.contactAt + 0.3))
	end
	local fired = {}
	addLayer(st, function(t)
		local pivot = wingCasePoint(st) or O
		pivot = Vector3.new(pivot.X, floorY, pivot.Z)
		local unfold = easeOut(window(t, st.windupAt, st.releaseAt - 0.02), 2)
		local fold = smooth(window(t, st.tailUntil - 0.4, st.tailUntil - 0.05))
		local scale = math.max(0.2, 0.25 + 0.75 * unfold - 0.75 * fold)
		local a = angleAt(t)
		truss:SetScale(scale)
		truss:PivotTo(CFrame.lookAt(pivot, pivot + D) * CFrame.Angles(0, rad(-a), 0))
		truss:SetAlpha(if t < st.windupAt + 0.02 then 1 else fold)
		truss:SetGlow(envelope(t, swing0 - 0.03, st.contactAt + 0.25, 0.04, 0.2))
		stamp(st, "truss", 18 * scale * (1 - fold))
		for _, sm in smear do
			if not sm.revealed and t >= swing0 and a >= sm.angle then
				sm.revealed = t
			end
			local dirS = (CFrame.lookAt(Vector3.zero, D) * CFrame.Angles(0, rad(-sm.angle), 0)).LookVector
			local r0, r1 = 4, radius * 0.93
			stripBetween(sm.glow, pivot + dirS * r0, pivot + dirS * r1, 2 * math.pi * radius / 360 * (halfAngle * 1.9 / (SMEAR - 1)) * 0.75, 0.12, 0.07)
			stripBetween(sm.dark, pivot + dirS * r0, pivot + dirS * r1, 2 * math.pi * radius / 360 * (halfAngle * 1.9 / (SMEAR - 1)) * 1.05, 0.1, 0.04)
			if sm.revealed then
				local age = window(t, sm.revealed, sm.revealed + 0.9)
				sm.glow.Transparency = 0.15 + 0.85 * age
				sm.glow.Color = CORE:Lerp(GOLD, window(t, sm.revealed, sm.revealed + 0.15))
				sm.dark.Transparency = 0.45 + 0.55 * window(t, sm.revealed + 0.2, st.tailUntil)
			else
				sm.glow.Transparency, sm.dark.Transparency = 1, 1
			end
		end
		stamp(st, "smear", if t >= swing0 then 1 - window(t, st.contactAt, st.tailUntil) else 0)
		if t >= swing0 and not fired.swing then
			fired.swing = true
			cue("CantileverSwing", st, pivot)
		end
		if t >= st.contactAt and not fired.contact then
			fired.contact = true
			local tip = truss:Point(Vector3.new(0, 4, -37.6))
			local tipFloor = Vector3.new(tip.X, floorY, tip.Z)
			cue("CantileverHit", st, tipFloor)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(tip), size = 18, lifetime = 0.55, color = GOLDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(tipFloor), size = 22, lifetime = 0.8, color = floorTint(floorColor) })
			for k = 1, 3 do
				local d = (CFrame.lookAt(Vector3.zero, D) * CFrame.Angles(0, rad(halfAngle - k * halfAngle * 0.6), 0)).LookVector
				local at = pivot + d * radius * 0.7
				burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAt(at, at + rightOf(d)), size = 16, lifetime = 0.8, color = floorTint(floorColor) })
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local a = angleAt(t)
		local brace = envelope(t, st.windupAt, st.tailUntil - 0.2, 0.2, 0.3)
		local unfold = envelope(t, st.windupAt, st.contactAt + 0.3, 0.15, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.3 * brace, 0) * rot(0, -a * 0.35 * brace, 0)
		poseCh(motion, "wingCases", rot(18, 0, 0), unfold)
		poseCh(motion, "head", rot(-10, -a * 0.25, 0), brace)
		poseCh(motion, "hornL", rot(10, 0, 0), unfold)
		poseCh(motion, "hornR", rot(10, 0, 0), unfold)
		plantLegs(motion, brace, 0.6)
	end
end

-- ── Q sky: one per client. The first Shoulder the sky on screen lifts it; a second Q while it is up extends it. ─────
local sky = nil
local function attachSkyGrade(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S37SkyGrade"
	grade.Enabled = true
	grade.Parent = game:GetService("Lighting")
	sk.grade = grade
end

local function acquireSky(st, center, untilAt)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if sky and not sky.done then
		sky.untilAt = math.max(sky.untilAt, untilAt)
		sky.center = center
		if ownerManual then
			attachSkyGrade(sky)
		end
		return sky
	end
	sky = { grade = nil, startAt = serverNow(), untilAt = untilAt, center = center, poolId = "S37Sky" .. tostring(st.castId), done = false }
	if ownerManual then
		attachSkyGrade(sky)
	end
	sky.ghost = { castId = sky.poolId, quality = st.quality, meshes = {} }
	sky.sun = mesh(sky.ghost, "StarBurst", { material = NEON, color = GOLD_HOT, outline = false, transparency = 0.4, size = Vector3.one * 48, cframe = HIDDEN })
	sky.core = mesh(sky.ghost, "StarBurst", { material = NEON, color = CORE, outline = false, transparency = 0.3, size = Vector3.one * 30, cframe = HIDDEN })
	return sky
end

local function endSky()
	if not sky then
		return
	end
	sky.done = true
	for h in sky.ghost.meshes do
		pcall(function()
			h:Release()
		end)
	end
	if sky.grade then
		sky.grade:Destroy()
	end
	sky = nil
end

local function stepSky(now)
	if not sky or sky.done then
		return
	end
	if S37.frozen then
		return
	end
	local up = smooth(window(now, sky.startAt, sky.startAt + 0.6))
	local down = smooth(window(now, sky.untilAt - 0.7, sky.untilAt))
	local lit = up * (1 - down)
	if sky.grade then
		sky.grade.Brightness = 0.05 * lit -- gate run 1: a stronger warm grade turned the whole lime yard yellow
		sky.grade.Contrast = 0.04 * lit
		sky.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 248, 232), lit)
	end
	local camera = Workspace.CurrentCamera
	if camera and sky.center then
		local away = unitFlat(sky.center - camera.CFrame.Position, -Vector3.zAxis)
		local at = sky.center + away * 60 + UP * 140
		for i, h in { sky.sun, sky.core } do
			if h then
				h:PivotTo(CFrame.lookAt(at, camera.CFrame.Position) * CFrame.Angles(0, 0, now * (if i == 1 then 0.25 else -0.4)))
				h:SetTransparency(1 - lit * (if i == 1 then 0.6 else 0.7))
			end
		end
	end
	if now > sky.untilAt then
		endSky()
	end
end

-- Q · Shoulder the sky. Six legs plant; a ring crack 80 across opens and glows. At the tear the whole disc rips free
-- with its enemies and rises on the horn: its gunmetal bowl steps and molten-gold annuli face the camera from below,
-- roots and bricks trail to the pit, sixteen rim plates lock upright round it in a gold ripple and the sky brightens
-- behind. The beetle heaves the near edge up and over: the disc turns face first, rising to 54, and slams down on the
-- enemies it flung up (the hook doubles that hit): white floor flash, gold shock rings, a crater rim 8 tall.
local RIM_PLATES = 16
function Moves.Q(st)
	spadeLayer(st)
	local tearPart = st.parts[1] or { index = 1, at = st.contactAt }
	local slamPart = st.parts[2] or { index = 2, at = st.contactAt + 1.75 }
	local fpTear = partFootprint(st, tearPart) or st.footprint or {}
	local C, floorColor = floorHit(typeof(fpTear.origin) == "Vector3" and fpTear.origin or (st.aim or st.origin))
	local floorY = C.Y
	st.floorY = floorY
	local dir = st.direction
	local right = rightOf(dir)
	local tearT, slamT = tearPart.at or st.contactAt, slamPart.at or (st.contactAt + 1.75)
	local flipT = slamT - 0.62
	local disc = construct(st, discSpecs(earthTop(floorColor)), 1, "TornDisc", INK)
	disc:SetAlpha(1)
	local plates = {}
	for i = 1, RIM_PLATES do
		local p = construct(st, RIM_PLATE, 1, "RimPlate")
		p:SetAlpha(1)
		plates[i] = { c = p, a = (i - 0.5) * math.pi * 2 / RIM_PLATES, lockAt = tearT + 0.5 + 0.022 * i }
	end
	-- Ring crack, radial cracks, the pit, roots and the horn shaft.
	local ring = {}
	for i = 1, 32 do
		local a0, a1 = (i - 1) * math.pi * 2 / 32, i * math.pi * 2 / 32
		local j0, j1 = 39.2 - 0.9 * hash(i), 39.2 - 0.9 * hash(i + 1)
		ring[i] = { part = ownPart(st, GOLD, NEON), from = C + (dir * math.cos(a0) + right * math.sin(a0)) * j0, to = C + (dir * math.cos(a1) + right * math.sin(a1)) * j1 }
	end
	local radial = {}
	for i = 1, 10 do
		local a = i * math.pi * 2 / 10 + 0.15
		local d = dir * math.cos(a) + right * math.sin(a)
		radial[i] = { part = ownPart(st, GOLD, NEON), from = C + d * 39, to = C + d * (22 + 8 * hash(i * 2.3)) }
	end
	local pit = ownPart(st, INK, PLASTIC, CYL)
	local pitEdge = mesh(st, "RingTorus", { material = NEON, color = GOLD, outline = true, outlineColor = GUN, size = Vector3.new(80, 0.8, 80), cframe = HIDDEN })
	local roots = {}
	for i = 1, 12 do
		local a = i * math.pi * 2 / 12 + hash(i * 4.1)
		local r = 8 + 22 * hash(i * 7.7)
		roots[i] = { part = ownKit(st, ROOT, PLASTIC, "BeamCylinder"), local_ = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), w = 0.8 + 0.8 * hash(i * 3.3), sway = hash(i) * 6 }
	end
	local bundle = ownKit(st, GUN, Enum.Material.Metal, "BeamCylinder")
	local shaft = ownKit(st, GOLD, NEON, "BeamCylinder")
	local shaftCore = ownKit(st, CORE, NEON, "BeamCylinder")
	local craterRim = mesh(st, "CraterRim", { material = PLASTIC, color = floorColor, outline = true, outlineColor = GUN, size = Vector3.new(88, 0.5, 88), cframe = HIDDEN })
	local flash = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = false, size = Vector3.new(30, 1, 30), cframe = HIDDEN })
	local tilt = 6
	local function bowlDepthAt(r)
		local y = -1.6
		for _, step in DISC_STEPS do
			if r <= step[1] then
				y -= step[2]
			end
		end
		return y
	end
	local function discFrame(t)
		local base = CFrame.lookAt(C, C + dir)
		if t < tearT then
			return base, 0
		end
		if t < flipT then
			local k = easeOut(window(t, tearT, tearT + 0.6), 2.4)
			local bob = math.sin((t - tearT) * 3.2) * 0.6 * window(t, tearT + 0.6, tearT + 1)
			return base * CFrame.new(0, 46 * k + bob, 0) * CFrame.Angles(rad(-tilt * k), 0, 0), k
		end
		local k = window(t, flipT, slamT)
		local theta = 180 * smooth(k) ^ 0.85
		local hO
		if k < 0.45 then
			hO = 46 + 8 * smooth(k / 0.45)
		else
			local f = (k - 0.45) / 0.55
			hO = 54 - (54 - 0.4) * f * f
		end
		if t >= slamT then
			local sink = smooth(window(t, st.tailUntil - 0.6, st.tailUntil))
			return base * CFrame.new(0, 0.4 - 3 * sink, 0) * CFrame.Angles(-math.pi, 0, 0), 1
		end
		return base * CFrame.new(0, hO, 0) * CFrame.Angles(rad(-tilt) * (1 - k) - rad(theta), 0, 0), 1
	end
	local fired = {}
	local tearLoop
	addLayer(st, function(t)
		local frame, risen = discFrame(t)
		disc:PivotTo(frame)
		local sinkA = smooth(window(t, st.tailUntil - 0.5, st.tailUntil))
		disc:SetAlpha(if t < tearT - 0.02 then 1 else sinkA) -- flush with the floor until it tears free
		disc:SetGlow(envelope(t, tearT - 0.05, tearT + 0.5, 0.05, 0.4) + 0.5 * envelope(t, slamT - 0.05, slamT + 0.6, 0.05, 0.5))
		local topY = frame.Position.Y - floorY
		-- Rim plates: hanging folded below the rim until they lock upright in a ripple.
		local plateTop = 0
		for _, p in plates do
			local lock = if t < tearT then 0 else smooth(window(t, p.lockAt - 0.14, p.lockAt))
			-- Folded flat outward, then locked hanging down round the rim (a molten-gold skirt seen from the follow camera
			-- under the lifted disc; upright round the crater once the disc lands face first). Lead review, 1 Dec.
			local fold = rad(90 + 90 * lock)
			local foot = frame * CFrame.new(math.cos(p.a) * (DISC_R - 0.8), 0, math.sin(p.a) * (DISC_R - 0.8))
			local face = CFrame.lookAt(foot.Position, foot.Position + frame:VectorToWorldSpace(Vector3.new(math.cos(p.a), 0, math.sin(p.a))), frame.UpVector)
			p.c:PivotTo(face * CFrame.Angles(fold, 0, 0))
			p.c:SetAlpha(if t < tearT + 0.3 then 1 else sinkA)
			p.c:SetGlow(envelope(t, p.lockAt - 0.02, p.lockAt + 0.3, 0.02, 0.28))
			plateTop = math.max(plateTop, p.c:Point(Vector3.new(0, 7, 0)).Y - floorY)
		end
		if t >= tearT then
			stamp(st, "disc", math.max(topY, plateTop) * (1 - sinkA))
		end
		-- Wind-up cracks, the pit, roots and the horn shaft.
		local glow = smooth(window(t, st.windupAt, st.releaseAt))
		local cool = window(t, slamT, st.tailUntil)
		for i, c in ring do
			local k = easeOut(window(t, st.windupAt + 0.01 * i, st.releaseAt - 0.2 + 0.006 * i), 2)
			stripBetween(c.part, c.from, c.from:Lerp(c.to, k), 0.8, 0.16, 0.08)
			c.part.Transparency = if k > 0 then 0.05 + 0.95 * math.max(cool, window(t, tearT + 0.4, slamT) * 0.6) else 1
			c.part.Color = GOLD:Lerp(CORE, envelope(t, st.releaseAt - 0.15, tearT + 0.15, 0.1, 0.1))
		end
		for _, c in radial do
			local k = easeOut(window(t, st.releaseAt - 0.5, st.releaseAt), 2)
			stripBetween(c.part, c.from, c.from:Lerp(c.to, k), 0.55, 0.14, 0.08)
			c.part.Transparency = if k > 0 and t < tearT then 0.1 else 1
		end
		stamp(st, "ringCrack", glow * (1 - cool))
		local pitOn = t >= tearT and t < slamT
		pit.Size = Vector3.new(0.2, 78, 78)
		pit.CFrame = CFrame.new(C + UP * 0.07) * Z90
		pit.Transparency = if pitOn then 0.08 else 1
		if pitEdge then
			pitEdge:PivotTo(CFrame.new(C + UP * 0.2))
			pitEdge:SetTransparency(if pitOn then 0.15 else 1)
		end
		local rootsOn = t >= tearT and t < flipT + 0.18
		for _, r in roots do
			if rootsOn then
				local top = frame * Vector3.new(r.local_.X, bowlDepthAt(r.local_.Magnitude), r.local_.Z)
				local snap = window(t, flipT, flipT + 0.18)
				local foot = Vector3.new(top.X, floorY - 0.5, top.Z) + Vector3.new(math.sin(t * 2 + r.sway), 0, math.cos(t * 1.7 + r.sway)) * 1.5
				foot = foot:Lerp(top, snap)
				barBetween(r.part, top, foot, r.w)
				r.part.Transparency = 0
			else
				r.part.Transparency = 1
			end
		end
		if rootsOn then
			local top = frame * Vector3.new(0, bowlDepthAt(0), 0)
			local foot = Vector3.new(top.X, floorY - 0.5, top.Z):Lerp(top, window(t, flipT, flipT + 0.18))
			barBetween(bundle, top, foot, 3.4)
			bundle.Transparency = 0
		else
			bundle.Transparency = 1
		end
		local shaftOn = t >= tearT and t < flipT + 0.1 and st.spadeTip ~= nil
		if shaftOn then
			local nearEdge = frame * Vector3.new(0, bowlDepthAt(30), 30)
			local k = easeOut(window(t, tearT, tearT + 0.12), 2)
			barBetween(shaft, st.spadeTip, st.spadeTip:Lerp(nearEdge, k), 1.4)
			barBetween(shaftCore, st.spadeTip, st.spadeTip:Lerp(nearEdge, k), 0.5)
			shaft.Transparency, shaftCore.Transparency = 0.12, 0
		else
			shaft.Transparency, shaftCore.Transparency = 1, 1
		end
		-- Events on the cast clock.
		if t >= st.releaseAt - 0.3 and not fired.sky then
			fired.sky = true
			acquireSky(st, C, st.tailUntil)
		end
		if t >= st.releaseAt and not fired.split then
			fired.split = true
			cue("GroundSplit", st, C)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 84, lifetime = 1.0, color = floorTint(floorColor) })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(C + UP * 4), size = 40, lifetime = 0.8, color = GOLDTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 80, lifetime = 0.6, color = GOLDTINT })
		end
		if t >= tearT and not fired.tear then
			fired.tear = true
			cue("DiscTear", st, C)
			tearLoop = speciesBurst(st, "DiscTear", { at = cameraFacing(C), size = 96, loopFor = flipT - tearT + 0.2, color = floorTint(floorColor) })
			if tearLoop then
				table.insert(st.flips, tearLoop)
			end
		end
		if t >= tearT + 0.55 and not fired.lock then
			fired.lock = true
			cue("PlatesLock", st, C + UP * 46)
			burst(st, "Energy", "RingPulse", { at = cameraFacing(C + UP * 44), size = 70, lifetime = 0.6, color = GOLDTINT })
		end
		if t >= flipT and not fired.flip then
			fired.flip = true
			cue("DiscFlip", st, C + UP * 50)
		end
		if t >= slamT and not fired.slam then
			fired.slam = true
			cue("DiscSlam", st, C)
			if not speciesBurst(st, "CraterSlam", { at = cameraFacing(C), size = 64, lifetime = 1.2, color = floorTint(floorColor) }) then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(C), size = 80, lifetime = 1.2, color = floorTint(floorColor) })
			end
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(C + UP * 8), size = 40, lifetime = 0.6, color = GOLDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 90, lifetime = 1.2, color = floorTint(floorColor) })
			if st.quality == "Full" then
				for k = 1, 3 do
					local a = k * math.pi * 2 / 3
					burst(st, "Impact", "BrickBurst", { at = CFrame.new(C + (dir * math.cos(a) + right * math.sin(a)) * 28), size = 16, lifetime = 1.0, color = floorTint(floorColor) })
				end
			end
		end
		if craterRim then
			if t >= slamT then
				local up = easeOut(window(t, slamT, slamT + 0.1), 2)
				craterRim:SetSize(Vector3.new(86 + 4 * up, 0.5 + 7.5 * up, 86 + 4 * up))
				craterRim:PivotTo(CFrame.new(C + UP * (0.25 + 3.75 * up)))
				craterRim:SetTransparency(smooth(window(t, st.tailUntil - 0.4, st.tailUntil)))
				stamp(st, "craterRim", 8 * up)
			else
				hide(craterRim)
			end
		end
		if flash then
			if t >= slamT and t < slamT + 0.3 then
				local k = window(t, slamT, slamT + 0.3)
				flash:SetSize(Vector3.new(30 + 60 * k, 1.2 * (1 - k) + 0.2, 30 + 60 * k))
				flash:PivotTo(CFrame.new(C + UP * 0.5))
				flash:SetTransparency(k ^ 1.4)
			else
				hide(flash)
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local plant = envelope(t, st.windupAt, st.tailUntil - 0.4, 0.25, 0.3)
		local crouch = envelope(t, st.windupAt, tearT, 0.4, 0.06)
		local heave = envelope(t, tearT - 0.08, flipT, 0.1, 0.12)
		local flip = envelope(t, flipT - 0.05, slamT, 0.15, 0.06)
		local slam = envelope(t, slamT - 0.05, slamT + 0.5, 0.05, 0.4)
		motion.rootPivot = Vector3.new(0, 0, 1.8)
		motion.root = CFrame.new(0, -0.7 * crouch + 0.6 * heave + 1.1 * flip - 0.4 * slam, 0) * rot(-8 * crouch + 22 * heave + 38 * flip - 14 * slam, 0, 0)
		poseCh(motion, "head", rot(-36, 0, 0), crouch)
		poseCh(motion, "head", rot(42, 0, 0), heave)
		poseCh(motion, "head", rot(30, 0, 0), flip)
		poseCh(motion, "head", rot(-30, 0, 0), slam)
		poseCh(motion, "hornL", rot(22, 0, -10), heave + flip)
		poseCh(motion, "hornR", rot(22, 0, 10), heave + flip)
		poseCh(motion, "jaw", rot(-18, 0, 0), heave + flip)
		poseCh(motion, "wingCases", rot(10, 0, 0), flip)
		plantLegs(motion, plant, crouch + slam)
		poseCh(motion, "tail", rot(-20, 0, 0), heave + flip)
	end
end

-- ── Hook: Lift glyphs over Lifted enemies, and the bonus Launch flare ───────────────────────────────
local glyphs = {} -- enemyId -> { c, untilAt }
local function enemyModel(id)
	local folder = Workspace:FindFirstChild("EchowingEnemies") or Workspace:FindFirstChild("Enemies")
	local model = folder and folder:FindFirstChild(tostring(id), true)
	if model and model:IsA("Model") and model.PrimaryPart then
		return model
	end
	return nil
end

local function liftGlyph(id, lifetime)
	local g = glyphs[id]
	local untilAt = serverNow() + (lifetime or 4)
	if g and g.c.model then
		g.untilAt = math.max(g.untilAt, untilAt)
		return
	end
	local c = Construct.new(GLYPH, 1.4, "S37LiftGlyph")
	c:SetAlpha(0)
	glyphs[id] = { c = c, untilAt = untilAt, born = serverNow() }
end

local function clearGlyph(id)
	local g = glyphs[id]
	if g then
		g.c:Destroy()
		glyphs[id] = nil
	end
end

local function stepGlyphs(now)
	for id, g in glyphs do
		local model = enemyModel(id)
		if not model or now > g.untilAt or not g.c.model then
			clearGlyph(id)
		else
			local top = model.PrimaryPart.Position + UP * (model:GetExtentsSize().Y * 0.5 + 2.4 + math.sin(now * 4) * 0.3)
			local camera = Workspace.CurrentCamera
			local face = if camera then CFrame.lookAt(top, Vector3.new(camera.CFrame.Position.X, top.Y, camera.CFrame.Position.Z)) else CFrame.new(top)
			g.c:PivotTo(face)
			g.c:SetAlpha(smooth(window(now, g.untilAt - 0.3, g.untilAt)))
			g.c:SetGlow(0.3 + 0.3 * math.sin(now * 6))
		end
	end
end

-- A CastVerb from one of this kit's casts: Mark (a lifting part) draws the glyph; a markBonus Launch is the hook paying out.
local function liftVerb(st, payload)
	if payload.verb == "Mark" then
		for _, target in payload.targets or {} do
			if target.enemyId and target.phase == "apply" then
				liftGlyph(target.enemyId, target.duration)
			end
		end
	elseif payload.verb == "Launch" and payload.markBonus then
		stats.bonusLaunches = (stats.bonusLaunches or 0) + #(payload.targets or {})
		for _, target in payload.targets or {} do
			local model = target.enemyId and enemyModel(target.enemyId)
			local at = (model and model.PrimaryPart.Position) or (typeof(target.from) == "Vector3" and target.from + UP * 2)
			if at then
				cue("LiftBonus", st, at)
				if not speciesBurst(st, "LiftFlare", { at = cameraFacing(at + UP * 1.5), size = 18, lifetime = 0.8, color = GOLDTINT }) then
					burst(st, "Energy", "Starburst", { at = cameraFacing(at + UP * 1.5), size = 14, lifetime = 0.5, color = GOLDTINT })
				end
				burst(st, "Energy", "RingPulse", { at = cameraFacing(at + UP * 1.5), size = 12, lifetime = 0.4, color = STEELTINT })
			end
			if target.enemyId then
				clearGlyph(target.enemyId)
			end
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
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S37] " .. tostring(err))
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
	if kind == "CastVerb" then
		if payload.verb == "Mark" or (payload.verb == "Launch" and payload.markBonus) then
			st = st or (S37.Recent and S37.Recent[payload.castId])
			if st then
				local ok, err = pcall(liftVerb, st, payload)
				if not ok then
					noteError(err)
				end
			end
		end
		return
	end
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
S37.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S37.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if sky then
			endSky()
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
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S37.Stats.poseMicros += us
		S37.Stats.poseFrames += 1
		S37.Stats.poseMaxMicros = math.max(S37.Stats.poseMaxMicros, us)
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
		local ok11, err11 = pcall(law11Pass, st)
		if not ok11 then
			noteError(err11)
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 or (st.t > st.tailUntil + 3 and not S37.frozen) then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	-- Spades: a spade not reclaimed by the next cast fades away.
	for key, h in holders do
		if S37.frozen then
			break
		elseif h.releasedAt and now > h.releasedAt then
			local k = window(now, h.releasedAt, h.releasedAt + 0.25)
			h.spade:SetAlpha(k)
			if k >= 1 then
				h.spade:Destroy()
				holders[key] = nil
			end
		elseif not h.releasedAt and not casts[h.owner] then
			h.releasedAt = now + 0.3
		end
	end
	if not S37.frozen then
		stepGlyphs(now)
	end
	stepSky(now)
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S37.Start()
	if started then
		return
	end
	started = true
	S37.connections = {}
	RunService:BindToRenderStep("S37SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if S37.stopped then
			return
		end
		S37.connections[#S37.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- When the Director routes this kit's events through S37.Event, only CastVerb comes from here.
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
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" }, { "Energy", "RingPulse" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" },
			{ "Impact", "RubbleSpray" }, { "Impact", "DustColumn" } }
		if Species then
			for _, effect in { "HeaveRidge", "DiscTear", "CraterSlam", "LiftFlare" } do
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

function S37.Debug()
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
			flips = #st.flips, flipInfo = flipInfo, constructs = #(st.constructs or {}), constructParts = partsN, own = #st.own, floorY = st.floorY })
	end
	local spadeCount, glyphCount = 0, 0
	for _ in holders do
		spadeCount += 1
	end
	for _ in glyphs do
		glyphCount += 1
	end
	local bodies = {}
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	for _, model in (folder and folder:GetChildren()) or {} do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			local rig = skinnedRig(model)
			local mapped = {}
			if rig then
				for ch, e in rig.map do
					mapped[ch] = e.bone.Name .. (if e.driven then "*" else "")
				end
			end
			table.insert(bodies, { name = model.Name, skinned = rig ~= nil, mapped = mapped, scale = rig and rig.scale })
		end
	end
	return { stats = stats, live = live, spades = spadeCount, glyphs = glyphCount, sky = sky ~= nil, species = Species ~= nil, channels = CHANNELS, bodies = bodies }
end

-- Studio capture helper: wait for the next S37 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S37.WaitFreeze(slot, field, offset, kind, timeout)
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
		S37.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S37.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S37.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S37.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S37.Thaw()
	S37.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hammers) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S37.Stop()
	S37.stopped = true
	RunService:UnbindFromRenderStep("S37SpeciesLayers")
	for _, c in S37.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, h in holders do
		h.spade:Destroy()
		holders[key] = nil
	end
	for id in glyphs do
		clearGlyph(id)
	end
	endSky()
end

function S37.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S37.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S37StudioBridge")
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
function S37.LayerLog(castId)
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
function S37.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "CraterSlam", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s50probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s50probe") }
end

-- Studio probe with explicit options (at = CFrame or Vector3; follow = true wraps it in a function).
function S37.ProbeBurst(library, effect, opts)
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

-- Studio bench: re-pose cost of one full cast pose. On the skinned rig (the live companion) it times applySkinned n times;
-- otherwise n atlas bodies are built and re-posed for `frames` frames.
local function benchMotion()
	local motion = { rootPivot = Vector3.new(0, 0, 2.2), root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
	poseAdd(motion, "head", rot(-20, 15, 5), 1)
	poseAdd(motion, "spine", rot(5, -10, 0), 1)
	poseAdd(motion, "wingCases", rot(6, 0, 0), 1)
	for _, sd in { "L", "R" } do
		poseAdd(motion, "fore" .. sd, rot(40, 0, 0), 1)
		poseAdd(motion, "mid" .. sd, rot(0, 0, 12), 1)
		poseAdd(motion, "hind" .. sd, rot(-15, 0, 0), 1)
	end
	poseAdd(motion, "tail", rot(20, 10, 0), 1)
	return motion
end

function S37.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local live = player and companionModel(player.UserId)
	local sk = live and skinnedRig(live)
	if sk then
		local motion = benchMotion()
		n = n or 200
		local t0 = os.clock()
		for _ = 1, n do
			applySkinned(sk, motion)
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
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			applyAtlas(m, benchMotion())
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak, partsPerBody = rigs and nil }
end

S37.Moves = Moves
S37.Construct = Construct
S37.Channels = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S37StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S37StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S37[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S37.Start()

return S37