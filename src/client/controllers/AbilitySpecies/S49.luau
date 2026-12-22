--!nonstrict
-- S49 Wrathjaw species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s49-1130).
--
-- Kit: Shared.Pets.AbilityKits.S49 (roster-1 "S49 Wrathjaw": rage that grows the body, Tier 4, Heavy). Template: S50
-- Sevenbell and S35 Luckdial (atlas bodies). This module draws what is specific to the species on top of the Cast
-- Director's shared spectacle stack: the summoned studded brick forefeet (M1), the compressed-air shock wall (E), the
-- leap crater and its heaved rim (F), the torn floor slab (R), the 30-tall rage colossus, the jumping field and the red
-- sky (Q), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus
-- the species bakes in Shared.Vfx.S49WrathjawNiagara, library "Wrathjaw") and the cast performance of the AtlasPetRig
-- hippo. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S49 adds only hand flares there.
--
-- Rage (server op "grow", abilityKit.hook.rage = { value, fraction, scale }): every footprint arrives already scaled
-- by the server, so the art sizes itself from the footprint and multiplies its hero heights by the same scale; the
-- hippo's own body grows by that scale while an S49 cast is active (re-posed and resized at Character + 2, eased in
-- and out on the cast clock). Between casts the meter shows as a rage glow on the body (one Highlight per S49 pet,
-- driven by the published AbilityHook counters), with no re-pose (lead ruling, 30 Nov).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S49". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and the gate tool's freezes hold these layers with the rest of the cast, and
-- every cast ends on the cast clock.
-- Ownership in motion: hand flares follow the avatar's right hand; the pet's forefoot clap follows its CastOrigin; the
-- torn slab, the crater, the wall and the field tiles are planted on the server's footprint parts.
-- Performance: keyed by anatomical channel (spine, head, jaw, foreL, ...) through CHANNEL, one map to the atlas
-- groups, so a rebuilt rig is a map edit.
-- Law 11: every construct, part and pooled mesh fades through GroundReaction.WarningFactor each frame, tested at no
-- lower than the cast floor (B7).
--
-- Studio test entry: S49.Debug(), S49.LayerLog(), S49.WaitFreeze(), S49.Bench() through the S49StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local S49 = {}

local KIT_ID = "S49"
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
local PetsFolder = SharedFolder:FindFirstChild("Pets")
local Species = nil -- the species bakes (S49WrathjawNiagara), registered as AbilityLibrary.Wrathjaw
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S49WrathjawNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Wrathjaw = lib.Wrathjaw or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 238, 240) -- kit core: white-hot rage
local RED = Color3.fromRGB(232, 36, 52) -- kit saturated: rage red
local RED_HOT = Color3.fromRGB(255, 104, 92)
local DARK = Color3.fromRGB(34, 16, 48) -- kit dark: deep purple-black (alpha-blended haze, outline shells)
local PURPLE = Color3.fromRGB(124, 70, 228) -- kit complement: storm purple
local PURPLE_LIGHT = Color3.fromRGB(196, 160, 255)
local STONE = Color3.fromRGB(86, 62, 128) -- storm-purple brick (summoned limbs, slabs)
local STONE_DARK = Color3.fromRGB(52, 36, 82)
local TINT = { emissive = RED, core = CORE, dark = DARK }
local REDTINT = TINT
local PURPLETINT = { emissive = PURPLE, core = CORE, dark = DARK }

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

-- ── Audio envelope hooks (no sounds yet; S49/deliver/audio-cues.md lists the cues) ───────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S49.SetAudioHook(fn)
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
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality, rage = st.k,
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
	opts.cframe = opts.cframe or CFrame.new(0, -4096, 0)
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
	-- A loop bake holds only as long as its particle lives, so a held loop needs lifetime = loopFor.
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

local LIB = "Wrathjaw" -- species Niagara library (S49WrathjawNiagara, registered at module start)
local function speciesBurst(st, effect, opts, poolId)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts, poolId)
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S49Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local colossusFolder
local function colossusParent()
	if not colossusFolder or not colossusFolder.Parent then
		colossusFolder = Instance.new("Folder")
		colossusFolder.Name = "S49Colossus"
		colossusFolder.Parent = Workspace
	end
	return colossusFolder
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

-- The casting point: the pet's CastOrigin (between the forefeet / at the jaw), or the avatar's right hand.
local function castPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = findAttachment(model, "CastOrigin")
		if a then
			return if a:IsA("Bone") then a.TransformedWorldCFrame.Position else a.WorldPosition
		end
		local root = casterRoot(st)
		return if root then root.Position + UP * 2 else (st.origin or Vector3.zero) + UP * 3
	end
	local _, hand, root = avatarParts(st.userId)
	if hand then
		return hand.Position
	end
	return if root then root.Position + UP * 1 else (st.origin or Vector3.zero) + UP * 3
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent(), colossusParent() }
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
	local hit
	for _ = 1, 5 do
		hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
		if not hit then
			break
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		local creature = model and (model:FindFirstChildOfClass("Humanoid") or model:GetAttribute("EnemyId") ~= nil or model:GetAttribute("SpeciesId") ~= nil)
		if hit.Instance.Anchored and hit.Instance.CanCollide and not creature then
			break
		end
		table.insert(exclude, if creature then model else hit.Instance)
		params.FilterDescendantsInstances = exclude
		hit = nil
	end
	return if hit then hit.Position else position, hit and hit.Instance
end

local function floorColour(position)
	local _, inst = floorBelow(position)
	if inst and inst:IsA("BasePart") then
		return inst.Color
	end
	return Color3.fromRGB(110, 120, 90)
end

-- ── Cast performance: the AtlasPetRig hippo ──────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot,
-- children follow, a root motion can lift or rear the whole body, and `scale` grows the whole body about the floor
-- point under it (part sizes and offsets, the rage growth). Model axes: -Z forward, +X right. Positive pitch raises
-- the front of a group (nose up, foreleg forward); positive yaw turns it left.
-- Channel map (batch 1 rule): performances are keyed by anatomical channel; only this table names atlas groups.
local CHANNEL = {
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
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), base = table.create(count),
		count = count, pieces = {}, baseSize = {}, decals = {}, scale = 1, hidden = false }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
			table.insert(rig.pieces, piece)
			table.insert(rig.baseSize, piece.Size)
			for _, d in piece:GetChildren() do
				if d:IsA("Decal") then
					table.insert(rig.decals, d)
				end
			end
		end
	end
	-- Rest frames relative to the PrimaryPart (the colossus poses from these), and the body's extent.
	local root = model.PrimaryPart.CFrame
	rig.rest = table.create(count)
	local minY, maxY, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for i, part in parts do
		local cf = root:ToObjectSpace(part.CFrame)
		rig.rest[i] = cf
		if part.Parent and part.Parent.Parent == art then
			local s = part.Size * 0.5
			local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
			local hz = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
			minY, maxY = math.min(minY, cf.Y - hy), math.max(maxY, cf.Y + hy)
			minZ, maxZ = math.min(minZ, cf.Z - hz), math.max(maxZ, cf.Z + hz)
		end
	end
	if minY == math.huge then
		minY, maxY, minZ, maxZ = -2, 2, -2, 2
	end
	rig.floorLocal = Vector3.new(0, minY, (minZ + maxZ) * 0.5)
	rig.height = maxY - minY
	rig.length = maxZ - minZ
	rig.front = minZ -- model -Z is forward
	rig.back = maxZ
	rigs[model] = rig
	return rig
end

S49.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, scaleMicros = 0, scaleWrites = 0 }

local function setRigScale(rig, s)
	if math.abs(s - rig.scale) < 0.004 and not (s == 1 and rig.scale ~= 1) then
		return
	end
	local t0 = os.clock()
	for i, piece in rig.pieces do
		piece.Size = rig.baseSize[i] * s
	end
	rig.scale = s
	S49.Stats.scaleMicros += (os.clock() - t0) * 1e6
	S49.Stats.scaleWrites += 1
end

local function setRigHidden(rig, hidden)
	if rig.hidden == hidden then
		return
	end
	rig.hidden = hidden
	local fade = if hidden then 1 else (rig.model.PrimaryPart and rig.model.PrimaryPart.LocalTransparencyModifier or 0)
	for _, piece in rig.pieces do
		piece.LocalTransparencyModifier = fade
	end
	for _, d in rig.decals do
		d.Transparency = fade
	end
end

-- Wrathjaw's skin has a single weighted torso, a hinged jaw, four jointed legs
-- and a tail chain. Its ears move with Head. Keep the authored Atlas cast clock
-- and rotate these joints over this frame's locomotion pose.
local skinFollowers = setmetatable({}, { __mode = "k" })
-- The rigid Atlas forelegs can swing 70 degrees. On this continuous skin the
-- shoulder carries the lift while the elbow folds back under it. The same
-- split on the haunch keeps the soles under the body through F's airtime.
local skinTargets = {
	Body = { "Body", 1 }, Head = { "Head", 0.64 }, Jaw = { "FaceJaw", 0.90 }, TailBase = { "Tail", 1 },
	FrontL = { "ForeL", 0.45 }, FrontLowerL = { "ForeL", -0.15 },
	FrontR = { "ForeR", 0.45 }, FrontLowerR = { "ForeR", -0.15 },
	HindL = { "HindL", 0.40 }, HindLowerL = { "HindL", -0.15 },
	HindR = { "HindR", 0.40 }, HindLowerR = { "HindR", -0.15 },
}

local function skinFollower(model)
	local skin = skinFollowers[model]
	if skin then
		return skin
	end
	local mesh = model.PrimaryPart
	if not (mesh and mesh:IsA("MeshPart")) then
		return nil
	end
	local body = mesh:FindFirstChild("Body", true)
	if not (body and body:IsA("Bone")) then
		return nil
	end
	local pivot = model:GetPivot()
	skin = { neutralScale = model:GetScale(), entries = {}, mesh = mesh }
	for name, target in skinTargets do
		local bone = mesh:FindFirstChild(name, true)
		if bone and bone:IsA("Bone") then
			local rest = pivot:ToObjectSpace(bone.WorldCFrame)
			skin.entries[name] = {
				channel = target[1], weight = target[2], bone = bone, rest = rest,
				basis = rest.Rotation, inverse = rest.Rotation:Inverse(),
			}
		end
	end
	skinFollowers[model] = skin
	return skin
end

local function applySkin(model, motion)
	local skin = skinFollower(model)
	if not skin then
		return
	end
	local requested = skin.neutralScale * (motion.scale or 1)
	local current = model:GetScale()
	if math.abs(requested - current) >= 0.004 or (requested == skin.neutralScale and current ~= requested) then
		local startedAt = os.clock()
		model:ScaleTo(requested)
		S49.Stats.scaleMicros += (os.clock() - startedAt) * 1e6
		S49.Stats.scaleWrites += 1
	end
	local scale = model:GetScale() / skin.neutralScale
	for name, entry in skin.entries do
		local bone = entry.bone
		local base = bone.Transform
		if entry.applied and base == entry.applied then
			base = entry.base
		end
		local posed = base
		if name == "Body" and motion.root then
			-- The model pivot is on the floor. Rotate the chest about the cast's
			-- planted pivot rather than rotating it about the skin's hub joint.
			local rest = CFrame.new(entry.rest.Position * scale) * entry.basis
			local pivot = CFrame.new((motion.rootPivot or Vector3.zero) * scale)
			local root = CFrame.new(motion.root.Position * scale) * motion.root.Rotation
			posed = rest:Inverse() * pivot * root * pivot:Inverse() * rest * base
		end
		local delta = motion[entry.channel]
		if delta then
			if entry.weight ~= 1 then
				delta = CFrame.identity:Lerp(if entry.weight < 0 then delta:Inverse() else delta, math.abs(entry.weight))
			end
			posed *= entry.inverse * delta * entry.basis
		end
		bone.Transform = posed
		entry.base = base
		entry.applied = bone.Transform
	end
	if motion.hide then
		if skin.fade == nil then
			skin.fade = skin.mesh.LocalTransparencyModifier
		end
		skin.mesh.LocalTransparencyModifier = 1
	elseif skin.fade ~= nil then
		if skin.mesh.LocalTransparencyModifier == 1 then
			skin.mesh.LocalTransparencyModifier = skin.fade
		end
		skin.fade = nil
	end
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), scale = number?,
--            offset = Vector3? (world), hide = bool?, [group] = CFrame }. restRoot (colossus): pose from the rest frames
-- at that PrimaryPart frame instead of the parts' current frames.
local function applyPose(model, motion, restRoot)
	local rig = rigOf(model)
	if not rig then
		applySkin(model, motion)
		return
	end
	local modelFrame = restRoot or model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	if motion.root then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * motion.root * p:Inverse() * modelFrame:Inverse()
	end
	local base, frames = rig.base, rig.frames
	if restRoot then
		for i, rest in rig.rest do
			base[i] = restRoot * rest
		end
	else
		for i, part in rig.parts do
			base[i] = part.CFrame
		end
	end
	local deltas = {}
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m = motion[g.name]
		local d = parentDelta
		local pv = base[n + 1]
		if m then
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * pv
		for _ in g.pieces do
			n += 1
			frames[n] = d * base[n]
		end
	end
	local s = motion.scale or 1
	local offset = motion.offset
	if math.abs(s - 1) > 1e-3 or offset then
		local f = modelFrame * rig.floorLocal
		for i = 1, n do
			local cf = frames[i]
			local p = f + (cf.Position - f) * s
			if offset then
				p += offset
			end
			frames[i] = CFrame.new(p) * cf.Rotation
		end
	end
	setRigScale(rig, s)
	setRigHidden(rig, motion.hide == true)
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- A model that was scaled or hidden and gets no motion this frame goes back to its own size and visibility.
local function restoreRig(model)
	local rig = rigs[model]
	if rig then
		setRigScale(rig, 1)
		setRigHidden(rig, false)
	elseif skinFollowers[model] then
		applySkin(model, {})
		skinFollowers[model] = nil
	end
end

-- Pose accumulator: compose weighted rotations per channel.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNEL[channel] or channel
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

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
	local rage = (kit.hook and kit.hook.rage) or {}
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
		movement = kit.movement,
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
		rage = rage,
		k = math.clamp(tonumber(rage.scale) or 1, 1, 2), -- the rage scale: footprints already carry it
		constructs = {},
		extra = {},
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint
	local o = (typeof(fp) == "table" and typeof(fp.origin) == "Vector3" and fp.origin) or payload.origin or Vector3.zero
	if typeof(fp) == "table" and fp.parts and fp.parts[1] and typeof(fp.parts[1].origin) == "Vector3" then
		o = fp.parts[1].origin
	end
	st.floorY = o.Y
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local endColossus -- forward
local dressColossus -- forward (Q colossus dressing)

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
	for _, inst in st.extra or {} do
		inst:Destroy()
	end
	for _, c in st.constructs or {} do
		c:Destroy()
	end
	if st.kitPool and Pool then
		pcall(Pool.ReleaseCast, st.kitPool)
	end
	if st.colossus then
		endColossus(st)
	end
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, player ground layers keep 35% opacity. Points are tested at no lower than
-- the cast floor (B7: WarningFactor ignores points more than 3 studs under the warning floor).
-- Belt and braces (gate 2-4 crowd at Full): the live tagged warnings are also read directly, once per frame, with the
-- same plan test the gate's burial probe uses, so a warning GroundReaction has not registered still fades our art.
local CollectionService = game:GetService("CollectionService")
local liveWarnings, liveWarningsAt = {}, -1
local function refreshWarnings()
	local frame = stats.frames
	if frame == liveWarningsAt then
		return liveWarnings
	end
	liveWarningsAt = frame
	table.clear(liveWarnings)
	for _, w in CollectionService:GetTagged("EchowingCombatWarning") do
		local o = w:GetAttribute("WarningOrigin")
		if typeof(o) == "Vector3" and w.Parent then
			local d = w:GetAttribute("WarningDirection")
			d = if typeof(d) == "Vector3" and Vector3.new(d.X, 0, d.Z).Magnitude > 1e-3 then Vector3.new(d.X, 0, d.Z).Unit else Vector3.zAxis
			table.insert(liveWarnings, { shape = w:GetAttribute("WarningShape"), o = o, d = d, length = w:GetAttribute("WarningLength") or 0,
				width = w:GetAttribute("WarningWidth") or 0, r = w:GetAttribute("WarningRadius") or 0, inner = w:GetAttribute("WarningInner") or 0 })
		end
	end
	return liveWarnings
end

local function insideTagged(position)
	for _, w in refreshWarnings() do
		local f = Vector3.new(position.X - w.o.X, 0, position.Z - w.o.Z)
		local inside
		if w.shape == "Lane" then
			local along = f:Dot(w.d)
			inside = along >= 0 and along <= w.length and math.abs(f:Dot(Vector3.new(-w.d.Z, 0, w.d.X))) <= w.width / 2
		else
			local m = f.Magnitude
			inside = m <= w.r and m >= w.inner
		end
		if inside and position.Y - w.o.Y < 45 then
			return true
		end
	end
	return false
end

local function warningOpacity(position, floorY)
	if #refreshWarnings() > 0 and insideTagged(position) then
		return 0.35
	end
	if Ground and Ground.WarningFactor then
		if floorY and position.Y < floorY then
			position = Vector3.new(position.X, floorY, position.Z)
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

-- A stand-in leaves with its cast like a Part (finishState destroys st.extra).
KitPart.Destroy = KitPart.Release

-- The F4 StudTile texture (1-stud pitch at 4) on every face; it ignores Part.Transparency, so it follows the fade.
local function studTexture(p, studs, color)
	local texs = {}
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local tx = Instance.new("Texture")
		tx.Texture = "rbxassetid://87617840836162"
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = studs, studs
		tx.Color3 = color
		tx.Transparency = p.Transparency
		tx.Parent = p
		table.insert(texs, tx)
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(function()
		for _, tx in texs do
			tx.Transparency = p.Transparency
		end
	end)
end

-- A plain anchored part owned by the cast (destroyed at End).
local function newPart(st, name, size, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -4096, 0)
	p.Parent = propParent()
	table.insert(st.extra, p)
	return p
end

-- A cast part drawn as a pooled kit mesh (G06 retrofit); falls back to a plain part if the pool refuses.
local function newKit(st, name, size, color, material, kitName, thin)
	st.kitPool = st.kitPool or (tostring(st.castId) .. "#kit")
	local kp = kitPart({ name = name, size = size, color = color, material = material, kit = kitName, thin = thin }, st.kitPool, if kitName == "SlabTorn" then DARK else nil)
	if not kp then
		return newPart(st, name, size, color, material)
	end
	table.insert(st.extra, kp)
	return kp
end

kitPrewarm()

-- A studded brick part: a smooth block carrying the StudTile texture.
local function newStudPart(st, name, size, color, studs, studColor)
	local p = newPart(st, name, size, color, Enum.Material.SmoothPlastic)
	studTexture(p, studs, studColor or color)
	return p
end

-- Pose a cast part with its law 11 fade (tested at the part's own centre, clamped to the cast floor).
local function place(st, p, cf, transparency)
	p.CFrame = cf
	p.Transparency = if transparency >= 0.999 then 1 else fadeTo(transparency, warningOpacity(cf.Position, st.floorY))
end

local function placeMesh(st, h, cf, size, transparency)
	if not h then
		return
	end
	if size then
		h:SetSize(size)
	end
	h:PivotTo(cf)
	h:SetTransparency(if transparency >= 0.999 then 1 else fadeTo(transparency, warningOpacity(cf.Position, st.floorY)))
end

local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or RED, outline = true, outlineColor = DARK,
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
		placeMesh(st, h, CFrame.new(center + UP * 0.35), Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r), clamp01(k ^ 1.6))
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

-- ── Cast constructs: studded brick built from parts (brick forefeet, the torn slab, its chunks) ──────────────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (Neon accent), studs? (studded top) }.
local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S49Construct"
	kitSerial += 1
	self.poolId = "S49kit#" .. kitSerial
	local plain = 0
	for _, spec in specs do
		local kp = kitPart(spec, self.poolId, outline)
		if kp then
			table.insert(self.parts, kp)
			self.kit = true
			continue
		end
		plain += 1
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape or Enum.PartType.Block
		p.Color = spec.color
		p.Material = spec.material or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		if spec.studs then
			studTexture(p, spec.studs, spec.studColor or spec.color)
		end
		table.insert(self.parts, p)
	end
	if outline and plain > 0 then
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
	if not self.kit then
		Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	-- BulkMoveTo for plain parts; stand-ins refit their mesh on the CFrame write.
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
	if self.kit and Pool and self.poolId then
		pcall(Pool.ReleaseCast, self.poolId)
		self.kit = false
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

-- Law 11 per part: any part whose own centre (clamped to the cast floor) is inside a live warning keeps <= 35%.
local function law11Construct(st, c)
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local f = 1 - warningOpacity(p.Position, st.floorY)
		floors[i] = f
		any = any or f > 0
	end
	local had = c.partFloors ~= nil
	c.partFloors = if any then floors else nil
	c:SetLaw11(warningOpacity(c.frame.Position, st.floorY))
	if any or had then
		c.alpha = -1
		c:SetAlpha(c.baseAlpha)
	end
end

-- ── Construct recipes ────────────────────────────────────────────────────────────────────────────
local BLOCK = Enum.PartType.Block
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic

-- A summoned hippo forefoot of studded storm-purple brick, 1 stud tall at k = 1 (scale it to the height): a stout
-- column, a darker ankle band, four white-hot toenails and a red-hot sole that flares on impact, purple veins.
local FOOT = {
	{ name = "Leg", shape = BLOCK, size = Vector3.new(0.46, 0.78, 0.5), cf = CFrame.new(0, 0.61, 0), color = STONE, material = PLASTIC, kit = false, studs = 8 },
	{ name = "Ankle", shape = BLOCK, size = Vector3.new(0.54, 0.2, 0.58), cf = CFrame.new(0, 0.2, 0), color = STONE_DARK, material = PLASTIC, kit = false, studs = 8 },
	{ name = "Pad", shape = BLOCK, size = Vector3.new(0.58, 0.07, 0.62), cf = CFrame.new(0, 0.07, 0), color = STONE_DARK, material = PLASTIC, kit = false, studs = 8 },
	{ name = "Sole", shape = BLOCK, size = Vector3.new(0.6, 0.035, 0.64), cf = CFrame.new(0, 0.018, 0), color = RED_HOT, material = NEON, glow = true, kit = false },
	{ name = "VeinA", shape = BLOCK, size = Vector3.new(0.035, 0.55, 0.035), cf = CFrame.new(0.13, 0.62, -0.255) * rot(0, 0, 8), color = PURPLE_LIGHT, material = NEON },
	{ name = "VeinB", shape = BLOCK, size = Vector3.new(0.035, 0.4, 0.035), cf = CFrame.new(-0.1, 0.55, -0.255) * rot(0, 0, -12), color = PURPLE_LIGHT, material = NEON },
}
for i, x in { -0.2, -0.067, 0.067, 0.2 } do
	table.insert(FOOT, { name = "Toe" .. i, shape = BLOCK, size = Vector3.new(0.11, 0.1, 0.1), cf = CFrame.new(x, 0.09, -0.31), color = CORE, material = NEON, glow = true, kit = "SphereShell" })
end

-- The torn floor slab, 1 stud across at k = 1 (scale it to 18): a studded stone top, a dark rough underside and
-- red-hot glowing torn edges.
local SLAB = {
	{ name = "Top", shape = BLOCK, size = Vector3.new(1, 0.13, 1), cf = CFrame.new(0, 0.02, 0), color = STONE, material = PLASTIC, kit = false, studs = 8 },
	{ name = "Under", shape = BLOCK, size = Vector3.new(1.04, 1.04, 0.16), cf = CFrame.new(0, -0.1, 0) * CFrame.Angles(math.rad(90), 0, 0), color = STONE_DARK, material = PLASTIC, kit = "SlabTorn" },
	{ name = "EdgeN", shape = BLOCK, size = Vector3.new(1.02, 0.05, 0.03), cf = CFrame.new(0, -0.05, -0.5), color = RED_HOT, material = NEON, glow = true },
	{ name = "EdgeS", shape = BLOCK, size = Vector3.new(1.02, 0.05, 0.03), cf = CFrame.new(0, -0.05, 0.5), color = RED_HOT, material = NEON, glow = true },
	{ name = "EdgeE", shape = BLOCK, size = Vector3.new(0.03, 0.05, 1.02), cf = CFrame.new(0.5, -0.05, 0), color = RED_HOT, material = NEON, glow = true },
	{ name = "EdgeW", shape = BLOCK, size = Vector3.new(0.03, 0.05, 1.02), cf = CFrame.new(-0.5, -0.05, 0), color = RED_HOT, material = NEON, glow = true },
	{ name = "CrackA", shape = BLOCK, size = Vector3.new(0.7, 0.02, 0.03), cf = CFrame.new(0.05, 0.09, 0.1) * rot(0, 28, 0), color = RED, material = NEON, glow = true },
	{ name = "CrackB", shape = BLOCK, size = Vector3.new(0.45, 0.02, 0.03), cf = CFrame.new(-0.2, 0.09, -0.18) * rot(0, -40, 0), color = RED, material = NEON, glow = true },
}

-- A slab chunk (a quarter of the slab), 1 stud across at k = 1.
local CHUNK = {
	{ name = "Top", shape = BLOCK, size = Vector3.new(1, 0.28, 0.9), cf = CFrame.identity, color = STONE, material = PLASTIC, kit = "BrickChunk" },
	{ name = "Edge", shape = BLOCK, size = Vector3.new(1.02, 0.08, 0.06), cf = CFrame.new(0, -0.08, -0.45), color = RED_HOT, material = NEON, glow = true },
}

-- ── Move helpers ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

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
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin)
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- A hand flare on the avatar's casting hand (manual casts): the species' only avatar-side layer.
local function handFlare(st, at, size, color)
	if st.kind ~= "avatar" then
		return
	end
	addLayer(st, function(t)
		if t < at then
			return true
		end
		burst(st, "Energy", "MuzzleFlare", { at = function()
			return CFrame.new(castPoint(st))
		end, size = size or 5, lifetime = 0.35, color = color or REDTINT })
		return false
	end)
end

-- Bricks thrown from a point and falling across an area (debris: floor colour mixed with the palette stone).
local function brickSpray(st, from, count, apex, spreadR, dir, halfAngle, t0, colour)
	local quality = st.quality
	if quality == "Reduced" then
		count = math.max(3, math.floor(count / 2))
	end
	local pieces = {}
	local right = rightOf(dir)
	for i = 1, count do
		local a = (hash(i * 3.1 + st.windupAt) * 2 - 1) * halfAngle
		local r = spreadR * (0.35 + 0.6 * hash(i * 7.7 + st.windupAt))
		local to = from + (dir * math.cos(a) + right * math.sin(a)) * r
		local size = (0.9 + 0.8 * hash(i * 5.3)) * st.k
		local h = mesh(st, "BrickChunk", { material = Enum.Material.SmoothPlastic, color = if i % 3 == 0 then STONE else colour, outline = true,
			outlineColor = DARK, size = Vector3.new(1, 0.627, 0.656) * size })
		pieces[i] = { h = h, to = to, apex = apex * (0.7 + 0.3 * hash(i * 2.9)), delay = (i - 1) * 0.01, spin = hash(i) * 10 + 6 }
	end
	addLayer(st, function(t)
		local alive = false
		for _, p in pieces do
			if p.h then
				local k = window(t, t0 + p.delay, t0 + p.delay + 0.6)
				if t < t0 + p.delay then
					hide(p.h)
					alive = true
				elseif k < 1 then
					local pos = from:Lerp(p.to, k) + UP * (p.apex * 4 * k * (1 - k) + 0.4)
					placeMesh(st, p.h, CFrame.new(pos) * CFrame.Angles(t * p.spin, t * p.spin * 0.7, 0), nil, 0)
					alive = true
				else
					local out = window(t, t0 + p.delay + 0.6, t0 + p.delay + 0.9)
					placeMesh(st, p.h, CFrame.new(p.to + UP * 0.3) * CFrame.Angles(0, p.spin, 0), nil, out)
					alive = alive or out < 1
				end
			end
		end
		stamp(st, "bricks", if alive then 1 else 0)
		return alive
	end)
end

-- Radial crack star on the floor: `rays` neon red rays growing to `radius` from `centre`, a white-hot centre disc
-- and a dark alpha print, from t0, fading over `hold`.
local function crackStar(st, centre, radius, rays, t0, hold, yaw)
	local parts = {}
	for i = 1, rays do
		local len = radius * (0.7 + 0.3 * hash(i * 4.1 + st.windupAt))
		parts[i] = { p = newPart(st, "Crack", Vector3.new(0.4 * st.k, 0.14, len), RED, NEON), hot = newPart(st, "CrackCore", Vector3.new(0.2 * st.k, 0.18, len), CORE, NEON), len = len,
			a = (yaw or 0) + (i - 1) / rays * math.pi * 2 + (hash(i * 9.3) - 0.5) * 0.4 }
	end
	local print = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.5,
		size = Vector3.new(radius * 1.8, 0.12, radius * 1.8) })
	local hotR = math.max(4, radius * 0.8) -- the white-hot core of the star (lead review 2: the hit, not the floor, is brightest)
	local hot = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(hotR, 0.16, hotR) })
	addLayer(st, function(t)
		if t < t0 then
			return true
		end
		local grow = easeOut(window(t, t0, t0 + 0.07), 2)
		local out = window(t, t0 + hold * 0.55, t0 + hold)
		for _, c in parts do
			local len = math.max(0.1, c.len * grow)
			local d = Vector3.new(math.cos(c.a), 0, math.sin(c.a))
			place(st, c.p, CFrame.lookAt(centre + d * (len * 0.5) + UP * 0.08, centre + d * len + UP * 0.08), out ^ 1.3)
			c.p.Size = Vector3.new(1.0 * st.k * (1 - 0.5 * out), 0.14, len)
			local hl = len * 0.8
			place(st, c.hot, CFrame.lookAt(centre + d * (hl * 0.5) + UP * 0.1, centre + d * hl + UP * 0.1), clamp01(out * 1.6))
			c.hot.Size = Vector3.new(0.55 * st.k, 0.18, hl)
		end
		placeMesh(st, print, CFrame.new(centre + UP * 0.05), nil, 0.5 + 0.5 * out)
		placeMesh(st, hot, CFrame.new(centre + UP * 0.12), Vector3.new(hotR, 0.16, hotR) * (0.6 + 0.6 * grow), clamp01(window(t, t0 + 0.2, t0 + 0.45)))
		stamp(st, "crackStar", radius * grow * (1 - out))
		if out >= 1 then
			for _, c in parts do
				c.p.Transparency = 1
				c.hot.Transparency = 1
			end
			free(st, print)
			free(st, hot)
			return false
		end
		return true
	end)
end

-- Upthrust crack shards (red neon spike clusters with a dark outline) at points round a centre.
local function shards(st, centre, count, height, radius, t0, life)
	local list = {}
	for i = 1, count do
		local a = (i - 1) / count * math.pi * 2 + hash(i * 3.3 + st.windupAt) * 0.6
		local r = radius * (0.35 + 0.55 * hash(i * 6.1 + st.windupAt))
		local h = mesh(st, "SpikeCluster", { material = Enum.Material.Neon, color = RED, outline = true, outlineColor = DARK,
			size = Vector3.new(0.824, 1, 0.619) * height })
		list[i] = { h = h, at = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r, height = height * (0.7 + 0.3 * hash(i * 2.2)), tilt = (hash(i * 8.8) - 0.5) * 30, yaw = hash(i) * 360 }
	end
	addLayer(st, function(t)
		if t < t0 then
			for _, s in list do
				hide(s.h)
			end
			return true
		end
		local rise = easeOut(window(t, t0, t0 + 0.06), 2)
		local out = window(t, t0 + life * 0.6, t0 + life)
		local top = 0
		for _, s in list do
			if s.h then
				local h = s.height * rise * (1 - 0.6 * out)
				local cf = CFrame.new(s.at + UP * (h * 0.44 - 0.3 - 1.2 * out)) * rot(s.tilt, s.yaw, 0)
				s.h:SetSize(Vector3.new(0.824, 1, 0.619) * math.max(0.3, h))
				s.h:PivotTo(cf)
				-- law 11 at the spike's base and its body centre (the pivot sits at the base; gate 5 Reduced: edge streaks)
				local k11 = math.min(warningOpacity(cf.Position, st.floorY), warningOpacity((cf * CFrame.new(0, h * 0.45, 0)).Position, st.floorY))
				s.h:SetTransparency(fadeTo(out ^ 1.4, k11))
				top = math.max(top, h)
			end
		end
		stamp(st, "shards", top)
		if out >= 1 then
			for _, s in list do
				free(st, s.h)
			end
			return false
		end
		return true
	end)
end

-- An expanding arc front along a fan: `n` short neon bars at radius r(t), from t0 over `dur`, to `radius`.
local function fanFront(st, origin, dir, angle, radius, t0, dur, color, height)
	local n = if st.quality == "Reduced" then 7 else 11
	local half = math.rad(angle) * 0.5 * 0.96
	local bars = {}
	for i = 1, n do
		bars[i] = newPart(st, "Front", Vector3.new(1, height or 0.8, 0.7), color or RED, NEON)
	end
	local right = rightOf(dir)
	addLayer(st, function(t)
		if t < t0 then
			return true
		end
		local k = window(t, t0, t0 + dur)
		local r = math.max(2, radius * k)
		local seg = 2 * r * math.sin(half / n) * 1.05
		local out = window(t, t0 + dur, t0 + dur + 0.22)
		for i, b in bars do
			local a = -half + (i - 0.5) / n * half * 2
			local d = dir * math.cos(a) + right * math.sin(a)
			local pos = origin + d * r + UP * ((height or 0.8) * 0.5)
			b.Size = Vector3.new(seg, (height or 0.8) * (1 - 0.5 * out), 0.7)
			place(st, b, CFrame.lookAt(pos, pos + d), out)
		end
		stamp(st, "front", r * (1 - out))
		return out < 1
	end)
end

-- ── M1 · Smash ───────────────────────────────────────────────────────────────────────────────────
-- Three double-fisted ground smashes. A giant studded brick forefoot (beats 1 and 2, 9.5 tall) or both forefeet
-- (finisher, 13 tall) hang over the stamp point through the wind-up and come down at release; at contact the floor
-- cracks in a red star 20 across (26 on the finisher) with shards thrust up, bricks fly 12 high, and a red front rolls
-- out across the fan on the server sweep. Everything scales with the rage.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local k = st.k
	local side = if st.finisher then 0 elseif beat == 2 then 1 else -1
	local stampAt = floorBelow(origin + dir * (9 * k) + right * (side * 4 * k))
	local landT = st.contactAt
	local footH = (if st.finisher then 13 else 10.5) * k
	local feet = {}
	local offsets = if st.finisher then { -0.32, 0.32 } else { 0 }
	for i, o in offsets do
		local foot = construct(st, FOOT, footH, "SmashFoot", DARK)
		foot:SetAlpha(1)
		feet[i] = { c = foot, offset = right * (o * footH) }
	end
	local yaw = CFrame.lookAt(Vector3.zero, dir)
	local target = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = true, outlineColor = RED, size = Vector3.new(10, 0.8, 10) * k })
	addLayer(st, function(t)
		if t > landT + 0.12 or not target then
			free(st, target)
			return false
		end
		local w = smooth(window(t, st.windupAt, st.windupAt + 0.12))
		local r = (if st.finisher then 5.5 else 5) * k * (1.3 - 0.3 * window(t, st.windupAt, landT))
		placeMesh(st, target, CFrame.new(stampAt + UP * 0.4), Vector3.new(2 * r, 0.9 * k, 2 * r), 1 - w)
		stamp(st, "stampRing", r)
		return true
	end)
	addLayer(st, function(t)
		local appear = easeOut(window(t, st.windupAt, st.windupAt + 0.12), 2)
		local drop = window(t, st.releaseAt, landT)
		local out = window(t, landT + 0.25, landT + 0.42)
		for _, f in feet do
			local lift
			if t < st.releaseAt then
				lift = footH * (0.9 + 0.25 * smooth(window(t, st.windupAt, st.releaseAt))) -- raised higher through the wind-up
			else
				lift = footH * 1.15 * (1 - drop * drop)
			end
			local sink = 1.5 * k * out
			f.c:PivotTo(CFrame.new(stampAt + f.offset + UP * (lift - sink)) * yaw)
			f.c:SetAlpha(if t < st.windupAt then 1 else math.max(1 - appear, out))
			f.c:SetGlow(math.max(0.45 * window(t, st.windupAt, st.releaseAt), envelope(t, landT - 0.02, landT + 0.3, 0.02, 0.25)))
			law11Construct(st, f.c)
		end
		if t >= landT and not st.smashed then
			st.smashed = true
			cue(if st.finisher then "SmashDouble" else "Smash", st, stampAt)
			burst(st, "Impact", "ImpactFlash", { at = CFrame.new(stampAt + UP * 1), size = (if st.finisher then 16 else 11) * k, lifetime = 0.45, color = REDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(stampAt), size = (if st.finisher then 22 else 16) * k, lifetime = 0.7, color = REDTINT })
			if st.finisher then
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(stampAt), size = 12 * k, lifetime = 0.8, color = REDTINT })
			end
		end
		stamp(st, "foot", if t >= st.windupAt and out < 1 then footH else 0)
		return out < 1
	end)
	local starR = (if st.finisher then 13 else 10) * k
	crackStar(st, stampAt, starR, if st.finisher then 10 else 8, landT, if st.finisher then 0.55 else 0.4, hash(beat))
	shards(st, stampAt, if st.finisher then 6 else 4, (if st.finisher then 9 else 5.5) * k, starR * 0.8, landT, if st.finisher then 0.5 else 0.36)
	brickSpray(st, stampAt, if st.finisher then 10 else 7, 12 * k, math.min((fp.radius or 28) * 0.8, 22 * k), dir, math.rad((fp.angle or 140) * 0.42), landT, floorColour(stampAt))
	local sweep = st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration or 0.2
	fanFront(st, origin, dir, fp.angle or 140, fp.radius or 28, landT, sweep, RED, if st.finisher then 1.6 else 1.3)
	if not st.finisher then
		local flash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(7, 7, 7) * k })
		local spike = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.6, 9, 1.6) * k })
		addLayer(st, function(t)
			if t < landT then
				hide(flash)
				hide(spike)
				return true
			end
			local f = window(t, landT, landT + 0.3)
			local h = 9 * k * easeOut(window(t, landT, landT + 0.04), 2)
			placeMesh(st, flash, CFrame.new(stampAt + UP * 1.5 * k) * CFrame.Angles(0, t * 4, 0), Vector3.new(7, 6, 7) * k * (0.6 + 0.7 * easeOut(f, 3)), clamp01(f ^ 0.9))
			placeMesh(st, spike, CFrame.new(stampAt + UP * (h * 0.5)), Vector3.new(1.6 * k * (1 - 0.6 * f), math.max(0.3, h), 1.6 * k * (1 - 0.6 * f)), clamp01(f * 1.4))
			stamp(st, "smashFlash", 9 * k * (1 - f))
			if f >= 1 then
				free(st, flash)
				free(st, spike)
				return false
			end
			return true
		end)
	end
	if st.finisher then
		-- White-hot core column and a purple-black haze over the double smash.
		local col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.4, 13, 2.4) * k })
		local glow = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = RED, outline = true, outlineColor = DARK, size = Vector3.new(5, 12, 5) * k })
		local haze = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.5, size = Vector3.one * 10 * k })
		addLayer(st, function(t)
			if t < landT then
				hide(col)
				hide(glow)
				hide(haze)
				return true
			end
			local b = window(t, landT, landT + 0.4)
			local h = 13 * k * easeOut(window(t, landT, landT + 0.05), 2)
			placeMesh(st, glow, CFrame.new(stampAt + UP * (h * 0.47)) * CFrame.Angles(0, t * 3, 0), Vector3.new(5 * (1 - 0.5 * b), math.max(0.3, h * 0.94), 5 * (1 - 0.5 * b)) * Vector3.new(k, 1, k), clamp01(b ^ 1.2))
			placeMesh(st, col, CFrame.new(stampAt + UP * (h * 0.5)), Vector3.new(2.4 * k * (1 - 0.6 * b), math.max(0.3, h), 2.4 * k * (1 - 0.6 * b)), clamp01(b * 1.5))
			placeMesh(st, haze, CFrame.new(stampAt + UP * 5 * k), Vector3.one * (10 + 6 * b) * k, 0.55 + 0.45 * b)
			stamp(st, "finisherColumn", h * (1 - b))
			if b >= 1 then
				free(st, col)
				free(st, glow)
				free(st, haze)
				return false
			end
			return true
		end)
	end
	handFlare(st, st.releaseAt, if st.finisher then 6 else 4)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
		motion.rootPivot = Vector3.new(0, 0, 2.6)
		if st.finisher then
			motion.root = CFrame.new(0, 0.5 * load, 0) * rot(26 * load - 6 * strike, 0, 0)
			pose(motion, "foreL", rot(70, 0, 0), load)
			pose(motion, "foreR", rot(70, 0, 0), load)
			pose(motion, "foreL", rot(-14, 0, 0), strike)
			pose(motion, "foreR", rot(-14, 0, 0), strike)
			pose(motion, "head", rot(24, 0, 0), load)
			pose(motion, "head", rot(-26, 0, 0), strike)
			pose(motion, "jaw", rot(-28, 0, 0), load)
			pose(motion, "tail", rot(30, 0, 0), strike)
		else
			local fore = if side < 0 then "foreL" else "foreR"
			motion.root = CFrame.new(0, 0.3 * load, 0) * rot(14 * load - 4 * strike, 0, side * 6 * load)
			pose(motion, fore, rot(66, 0, side * 8), load)
			pose(motion, fore, rot(-12, 0, 0), strike)
			pose(motion, "spine", rot(0, -side * 12, 0), load + strike)
			pose(motion, "head", rot(14, side * 16, 0), load)
			pose(motion, "head", rot(-20, -side * 10, 0), strike)
			pose(motion, "jaw", rot(-18, 0, 0), strike)
			pose(motion, "tail", rot(16, -side * 18, 0), strike)
		end
	end
end

-- ── E · Thunderclap ──────────────────────────────────────────────────────────────────────────────
-- It rears and claps its front feet together. Through the wind-up two storm-purple pressure plates squeeze the air at
-- the clap point; at release a white flash and the ThunderClap bake burst there, and a shock front 28 tall, a curved
-- wall of faceted panes (deep purple-black backing, storm-purple neon faces, a white-hot lip, a red foot where it
-- grinds the floor) rolls out across the 160-degree fan on the server sweep and shoves everything it reaches. A thin
-- after-ridge trails it, and the wall dies at the rim.
function Moves.E(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local k = st.k
	local R = fp.radius or 42 * k
	local half = math.rad((fp.angle or 160) * 0.5) * 0.96
	local landT = st.contactAt
	local sweep = st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration or 0.55
	local reduced = st.quality == "Reduced"
	local n = if reduced then 12 else 18
	local H = 28 * k
	-- The pressure plates and the clap.
	local plates = {}
	for i, s in { -1, 1 } do
		plates[i] = { s = s, face = newKit(st, "PressurePlate", Vector3.new(0.5, 4, 3.2) * k, PURPLE, NEON, "GlassPane", "Z"), back = newKit(st, "PlateBack", Vector3.new(0.4, 4.4, 3.6) * k, DARK, PLASTIC, "GlassPane", "Z") }
	end
	local orb = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = PURPLE_LIGHT, outline = false, transparency = 0.3, size = Vector3.one * 2 })
	local star = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(10, 10, 10) * k })
	addLayer(st, function(t)
		local c = castPoint(st)
		if st.kind == "pet" then
			c += dir * 1.5 * k + UP * 0.5
		end
		local squeeze = smooth(window(t, st.windupAt + 0.1, st.releaseAt))
		local gap = (5.5 - 5.1 * squeeze) * k
		local out = window(t, st.releaseAt, st.releaseAt + 0.12)
		for _, p in plates do
			local pos = c + right * (p.s * gap * 0.5)
			local alpha = math.max(1 - easeOut(window(t, st.windupAt, st.windupAt + 0.15), 2), out)
			place(st, p.back, CFrame.lookAt(pos + right * p.s * 0.3 * k, pos + right * p.s * 2), math.max(alpha, 0.25))
			place(st, p.face, CFrame.lookAt(pos, pos + right * p.s), alpha)
		end
		if orb then
			local r = (1 + 2.5 * squeeze) * k
			placeMesh(st, orb, CFrame.new(c), Vector3.one * r, if t < st.windupAt then 1 else math.max(0.3 + 0.5 * (1 - squeeze), out))
		end
		if t >= st.releaseAt and not st.clapped then
			st.clapped = true
			cue("Clap", st, c)
			speciesBurst(st, "ThunderClap", { at = cameraFacing(floorBelow(c)), size = 44 * k, lifetime = 0.9, color = PURPLETINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(c), size = 9 * k, lifetime = 0.4, color = PURPLETINT })
		end
		local fl = window(t, st.releaseAt, st.releaseAt + 0.22)
		if t >= st.releaseAt and fl < 1 then
			placeMesh(st, star, CFrame.new(c) * CFrame.Angles(0, t * 4, 0), Vector3.new(10, 10, 10) * k * (0.5 + 0.8 * easeOut(fl, 3)), clamp01(fl ^ 0.8))
		else
			hide(star)
		end
		stamp(st, "pressurePlates", if t >= st.windupAt and out < 1 then 4 * k else 0)
		stamp(st, "clapFlash", if t >= st.releaseAt and fl < 1 then 10 * k * (1 - fl) else 0)
		return t < st.releaseAt + 0.25
	end)
	-- The wall: one pane per facet across the fan.
	local panes = {}
	for i = 1, n do
		local a = -half + (i - 0.5) / n * half * 2
		local edge = math.abs(a) / half
		local p = {
			a = a,
			h = H * (0.82 + 0.18 * math.cos(edge * math.pi * 0.5)),
			facet = (if i % 2 == 0 then 1 else -1) * 7,
			face = newKit(st, "WallFace", Vector3.new(1, 1, 0.5), PURPLE, NEON, "GlassPane", "Z"),
			lip = newKit(st, "WallLip", Vector3.new(1, 2.6 * k, 1.1), CORE, NEON, "GlassPane", "Z"),
			crest = newKit(st, "WallCrest", Vector3.new(1, 3 * k, 0.7), PURPLE_LIGHT, NEON, "GlassPane", "Z"),
			foot = newKit(st, "WallFoot", Vector3.new(1, 1.6, 1.6), RED, NEON, "BeamCylinder"),
		}
		if not reduced then
			p.back = newKit(st, "WallBack", Vector3.new(1, 1, 1.4), DARK, PLASTIC, "GlassPane", "Z")
			p.ridge = newKit(st, "AfterRidge", Vector3.new(1, 0.7 * k, 0.6), PURPLE_LIGHT, NEON, "GlassPane", "Z")
		end
		panes[i] = p
	end
	local hazeFired = {}
	addLayer(st, function(t)
		if t < landT then
			return true
		end
		local kk = window(t, landT, landT + sweep)
		local r = math.max(2.5 * k, R * kk)
		local riseK = easeOut(window(t, landT, landT + 0.12), 2)
		local out = window(t, landT + sweep - 0.05, landT + sweep + 0.3)
		local seg = 2 * r * math.sin(half / n) * 1.08
		local top = 0
		for _, p in panes do
			local d = dir * math.cos(p.a) + right * math.sin(p.a)
			local h = p.h * (0.55 + 0.45 * riseK) * (1 - 0.35 * out)
			-- The pane leans forward 16 degrees (a breaking wall of compressed air) and is faceted +-7 degrees in yaw.
			local baseCf = CFrame.lookAt(origin + d * r, origin + d * (r + 1)) * rot(0, p.facet, 0)
			local lean = baseCf * rot(-16, 0, 0)
			local mid = lean * CFrame.new(0, h * 0.5, 0)
			p.face.Size = Vector3.new(seg, h, 0.5)
			place(st, p.face, mid, 0.22 + 0.78 * out)
			if p.back then
				p.back.Size = Vector3.new(seg * 1.02, h * 0.96, 1.4)
				place(st, p.back, mid * CFrame.new(0, -h * 0.02, 0.95), 0.3 + 0.7 * out)
			end
			p.lip.Size = Vector3.new(seg * 1.04, 2.6 * k, 1.1)
			place(st, p.lip, lean * CFrame.new(0, h - 1.1 * k, -0.15), out ^ 0.7)
			p.crest.Size = Vector3.new(seg * 1.03, 3 * k, 0.7)
			place(st, p.crest, lean * CFrame.new(0, h - 3.9 * k, -0.35), 0.1 + 0.9 * out)
			p.foot.Size = Vector3.new(seg * 1.04, 1.6, 1.6)
			place(st, p.foot, baseCf * CFrame.new(0, 0.8, 0), out)
			if p.ridge then
				local rr = math.max(1, r - 6 * k)
				local rcf = CFrame.lookAt(origin + d * rr, origin + d * (rr + 1)) * rot(-16, p.facet, 0)
				p.ridge.Size = Vector3.new(2 * rr * math.sin(half / n) * 1.04, 0.7 * k, 0.6)
				place(st, p.ridge, rcf * CFrame.new(0, h * 0.62, 0), 0.35 + 0.65 * math.max(out, 1 - window(t, landT + 0.08, landT + 0.2)))
			end
			top = math.max(top, h)
		end
		-- Dark dust haze rolling along the base of the wall (Full).
		if not reduced then
			for j, f in { 0.25, 0.5, 0.75 } do
				if kk >= f and not hazeFired[j] then
					hazeFired[j] = true
					for _, a in { -half * 0.6, 0, half * 0.6 } do
						local d = dir * math.cos(a) + right * math.sin(a)
						burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + d * r), size = 14 * k, lifetime = 0.7, color = PURPLETINT })
					end
				end
			end
		end
		stamp(st, "shockWall", top * (1 - out))
		if out >= 1 then
			for _, p in panes do
				for _, part in { p.face, p.back, p.lip, p.crest, p.foot, p.ridge } do
					if part then
						part.Transparency = 1
					end
				end
			end
			return false
		end
		return true
	end)
	handFlare(st, st.releaseAt, 6, PURPLETINT)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.06))
		local clap = smooth(window(t, st.releaseAt - 0.06, st.releaseAt + 0.04))
		local recover = smooth(window(t, landT + sweep, landT + sweep + 0.5))
		local rear = load * (1 - recover)
		motion.rootPivot = Vector3.new(0, 0, 2.8)
		motion.root = CFrame.new(0, 0.8 * rear, 0) * rot(32 * rear - 10 * clap * (1 - recover), 0, 0)
		local spread = load * (1 - clap)
		pose(motion, "foreL", rot(60, 38, 0), spread)
		pose(motion, "foreR", rot(60, -38, 0), spread)
		pose(motion, "foreL", rot(55, -12, 0), clap * (1 - recover))
		pose(motion, "foreR", rot(55, 12, 0), clap * (1 - recover))
		pose(motion, "head", rot(26, 0, 0), load * (1 - clap))
		pose(motion, "head", rot(-14, 0, 0), clap * (1 - recover))
		pose(motion, "jaw", rot(-34, 0, 0), envelope(t, st.windupAt + 0.2, landT + 0.3, 0.2, 0.2))
		pose(motion, "earL", rot(0, 0, 30), rear)
		pose(motion, "earR", rot(0, 0, -30), rear)
		pose(motion, "tail", rot(28, 0, 0), clap * (1 - recover))
	end
end

-- ── F · Leap ─────────────────────────────────────────────────────────────────────────────────────
-- It crouches over a ring of red cracks, jumps 40 studs (the server's validated Leap, apex 40), and comes down in the
-- crater: a purple-black disc radius 22 with red rays, a rim of studded slabs heaved up 13 tall and tilted outward, a
-- red impact column with a white core, shock ring, dust and bricks. Launch.
function Moves.F(st)
	local fp = st.footprint or {}
	local k = st.k
	local mv = st.movement
	local landing = (typeof(fp.origin) == "Vector3" and fp.origin) or (mv and mv.to) or (st.aim or st.origin)
	local from = (mv and mv.from) or st.origin or landing
	local R = fp.radius or 22 * k
	local landT = st.contactAt
	local reduced = st.quality == "Reduced"
	-- Wind-up: the crouch charges a ring of rage under the caster.
	addLayer(st, groundRing(st, from, 7 * k, 2.5 * k, st.windupAt + 0.05, st.releaseAt, RED, 0.7))
	addLayer(st, function(t)
		if t >= st.releaseAt and not st.tookOff then
			st.tookOff = true
			cue("Takeoff", st, from)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(from), size = 14 * k, lifetime = 0.6, color = REDTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(from), size = 12 * k, lifetime = 0.45, color = REDTINT })
		end
		return t < st.releaseAt + 0.05
	end)
	-- Takeoff: the floor cracks and bursts under the jump (the release burst).
	crackStar(st, from, 9 * k, 12, st.releaseAt, 0.55, 0.9)
	shards(st, from, 6, 6 * k, 7 * k, st.releaseAt, 0.45)
	brickSpray(st, from, 12, 10 * k, 9 * k, st.direction, math.pi, st.releaseAt, floorColour(from))
	-- Flight: a red rage trail from the body (pooled neon streak segments following the caster).
	local trail = {}
	for i = 1, (if reduced then 4 else 7) do
		trail[i] = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = if i == 1 then CORE else RED, outline = false, size = Vector3.new(1.4, 1.4, 1.4) * k })
	end
	local history = {}
	addLayer(st, function(t)
		local root = casterRoot(st)
		local flying = t >= st.releaseAt and t <= landT
		if root and flying then
			table.insert(history, 1, root.Position)
			if #history > 14 then
				table.remove(history)
			end
		end
		for i, h in trail do
			local a, b = history[(i - 1) * 2 + 1], history[(i - 1) * 2 + 3]
			if h and a and b and (a - b).Magnitude > 0.05 and (flying or t < landT + 0.15) then
				local w = (1.6 - i * 0.15) * k
				placeMesh(st, h, CFrame.lookAt((a + b) * 0.5, b) * rot(90, 0, 0), Vector3.new(w, (a - b).Magnitude + 0.5, w), clamp01(0.1 + i * 0.08 + (if flying then 0 else window(t, landT, landT + 0.15))))
			else
				hide(h)
			end
		end
		stamp(st, "trail", if flying then 1 else 0)
		return t < landT + 0.2
	end)
	-- The crater.
	local disc = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.45, size = Vector3.new(2 * R, 0.14, 2 * R) })
	crackStar(st, landing, R * 0.95, if reduced then 8 else 12, landT, 1.25, 0.3)
	local slabs = {}
	local count = if reduced then 8 else 12
	local floorCol = floorColour(landing)
	for i = 1, count do
		local a = (i - 1) / count * math.pi * 2 + hash(i * 1.7 + st.windupAt) * 0.2
		local w = 2 * math.pi * R * 0.78 / count * 0.82
		slabs[i] = { a = a, w = w, h = 16 * k * (0.9 + 0.15 * hash(i * 3.9)), tilt = 26 + 8 * hash(i * 5.1),
			body = newKit(st, "RimSlab", Vector3.new(w * 1.15, 16 * k, 2.2 * k), STONE:Lerp(floorCol, 0.25), PLASTIC, "SlabTorn"),
			glow = newKit(st, "RimGlow", Vector3.new(w * 0.92, 2.6 * k, 0.5), CORE, NEON, "GlassPane", "Z") }
	end
	local col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = RED, outline = true, outlineColor = DARK, size = Vector3.new(6, 18, 6) * k })
	local core = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.6, 19, 2.6) * k })
	addLayer(st, function(t)
		if t < landT then
			hide(disc)
			hide(col)
			hide(core)
			return true
		end
		if not st.landed then
			st.landed = true
			cue("Land", st, landing)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(landing), size = 2 * R, lifetime = 0.6, color = REDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(landing), size = 2.2 * R, lifetime = 0.9, color = REDTINT })
			burst(st, "Impact", "ImpactFlash", { at = CFrame.new(landing + UP * 2), size = 16 * k, lifetime = 0.45, color = REDTINT })
			if not reduced then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(landing), size = 2 * R, lifetime = 1.2, color = REDTINT })
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(landing), size = 16 * k, lifetime = 0.9, color = REDTINT })
			end
		end
		local heave = easeOut(window(t, landT, landT + 0.1), 2.2)
		local out = window(t, st.tailUntil - 0.55, st.tailUntil - 0.05)
		placeMesh(st, disc, CFrame.new(landing + UP * 0.06), Vector3.new(2 * R, 0.14, 2 * R) * Vector3.new(0.5 + 0.5 * heave, 1, 0.5 + 0.5 * heave), 0.45 + 0.55 * out)
		local top = 0
		for _, s in slabs do
			local d = Vector3.new(math.cos(s.a), 0, math.sin(s.a))
			local base = landing + d * (R * 0.78)
			local h = s.h
			-- Rises out of the floor (heave), tilts outward, sinks back in the tail.
			local sink = (1 - heave) * h + out * h * 0.9
			local cf = CFrame.lookAt(base, base + d) * rot(-s.tilt, 0, 0) * CFrame.new(0, h * 0.5 - 0.8 * k - sink, 0)
			place(st, s.body, cf, out ^ 2)
			-- the rim's inner faces burn white-hot at landing and cool to rage red (lead review 2)
			s.glow.Color = CORE:Lerp(RED_HOT, window(t, landT + 0.15, landT + 0.6))
			place(st, s.glow, cf * CFrame.new(0, -h * 0.5 + 1.5 * k, -1.2 * k), out)
			top = math.max(top, (h - 0.8 * k - sink) * math.cos(math.rad(s.tilt)))
		end
		local b = window(t, landT, landT + 0.38)
		local ch = 18 * k * easeOut(window(t, landT, landT + 0.06), 2)
		placeMesh(st, col, CFrame.new(landing + UP * (ch * 0.47)) * CFrame.Angles(0, t * 3, 0), Vector3.new(6 * k * (1 - 0.5 * b), math.max(0.3, ch * 0.94), 6 * k * (1 - 0.5 * b)), clamp01(b ^ 1.2))
		placeMesh(st, core, CFrame.new(landing + UP * (ch * 0.5)), Vector3.new(2.6 * k * (1 - 0.6 * b), math.max(0.3, ch), 2.6 * k * (1 - 0.6 * b)), clamp01(b * 1.5))
		stamp(st, "rimSlabs", top)
		stamp(st, "impactColumn", ch * (1 - b))
		return t < st.tailUntil
	end)
	brickSpray(st, landing, 10, 12 * k, R * 0.9, st.direction, math.pi, landT, floorCol)
	handFlare(st, st.releaseAt, 5)
	st.perform = function(t, motion)
		local crouch = smooth(window(t, st.windupAt, st.releaseAt - 0.05)) * (1 - smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.05)))
		local air = envelope(t, st.releaseAt, landT, 0.08, 0.06)
		local descent = smooth(window(t, (st.releaseAt + landT) * 0.5, landT))
		local squash = envelope(t, landT, landT + 0.4, 0.03, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.9 * crouch - 0.7 * squash, 0) * rot(-8 * crouch + (14 - 34 * descent) * air + 6 * squash, 0, 0)
		pose(motion, "foreL", rot(-30, 0, 0), crouch)
		pose(motion, "foreR", rot(-30, 0, 0), crouch)
		pose(motion, "foreL", rot(55, 0, 8), air)
		pose(motion, "foreR", rot(55, 0, -8), air)
		pose(motion, "hindL", rot(-45, 0, 0), air)
		pose(motion, "hindR", rot(-45, 0, 0), air)
		pose(motion, "head", rot(30 - 50 * descent, 0, 0), air)
		pose(motion, "jaw", rot(-36, 0, 0), air * descent + squash)
		pose(motion, "head", rot(-22, 0, 0), squash)
		pose(motion, "tail", rot(40, 0, 0), air)
	end
end

-- ── R · Hurl ─────────────────────────────────────────────────────────────────────────────────────
-- It bites into the floor and tears out a studded slab 18 across: red-hot cracks outline it, it rises out of its pit
-- and hangs over the caster, then flies in a high arc to the target, turning edge-down. It comes down edge first and
-- stands 18 tall in a crater radius 16, red cracks crawl up it, and it breaks into chunks that tumble and sink.
function Moves.R(st)
	local k = st.k
	local dir = st.direction
	local origin = st.origin or Vector3.zero
	local fp = partFootprint(st, st.parts[1] or { index = 1 }) or st.footprint or {}
	local target = floorBelow(partCentre(st, st.parts[1] or { index = 1 }))
	local R = fp.radius or 16 * k
	local W = 18 * k
	local pit = floorBelow(origin + dir * (6 * k + W * 0.5))
	local lift = pit + UP * (10 * k)
	local landT = st.contactAt
	local reduced = st.quality == "Reduced"
	local slab = construct(st, SLAB, W, "HurlSlab", DARK)
	slab:SetAlpha(1)
	-- The pit and its glowing outline.
	local hole = newPart(st, "Pit", Vector3.new(W, 0.25, W), DARK, PLASTIC)
	local outline = {}
	for i = 1, 4 do
		outline[i] = newPart(st, "PitEdge", Vector3.new(W, 0.3, 0.5 * k), RED, NEON)
	end
	local yawCf = CFrame.lookAt(Vector3.zero, dir)
	local standYaw = yawCf -- the standing slab turns its face back along the throw: broadside to the follow camera
	local apex = math.max(lift.Y, target.Y) + 24 * k
	addLayer(st, function(t)
		local crack = easeOut(window(t, st.windupAt, st.windupAt + 0.15), 2)
		local tear = smooth(window(t, st.windupAt + 0.15, st.releaseAt))
		local holeOut = window(t, landT - 0.3, landT - 0.06)
		place(st, hole, CFrame.new(pit + UP * 0.08) * yawCf, if t < st.windupAt + 0.15 then 1 else 0.15 + 0.85 * holeOut)
		for i, e in outline do
			local a = (i - 1) * math.pi * 0.5
			local d = (yawCf * CFrame.Angles(0, a, 0)).LookVector
			place(st, e, CFrame.lookAt(pit + d * (W * 0.5) + UP * 0.12, pit + d * (W * 0.5) + UP * 0.12 + rightOf(d)), math.max(1 - crack, holeOut))
		end
		local pos, frame
		if t < st.releaseAt then
			pos = pit:Lerp(lift, tear) + UP * (-0.8 * k * (1 - tear)) + Vector3.new(0, math.sin(t * 50) * 0.15 * k * tear, 0)
			frame = CFrame.new(pos) * yawCf * rot(-32 * tear, 0, 4 * math.sin(t * 9))
		elseif t < landT then
			local f = window(t, st.releaseAt, landT)
			local flatPos = lift:Lerp(target + UP * (W * 0.5 - 0.6 * k), f)
			local y = flatPos.Y + (apex - math.max(lift.Y, flatPos.Y)) * 4 * f * (1 - f)
			pos = Vector3.new(flatPos.X, y, flatPos.Z)
			frame = CFrame.new(pos) * (yawCf * rot(-32, 0, 0)):Lerp(standYaw * rot(90, 0, 0), smooth(f))
		else
			pos = target + UP * (W * 0.5 - 0.6 * k)
			frame = CFrame.new(pos) * standYaw * rot(90, 0, 0)
		end
		slab:PivotTo(frame)
		local broken = t >= landT + 0.55
		slab:SetAlpha(if t < st.windupAt + 0.15 or broken then 1 else 0)
		slab:SetGlow(0.35 * tear + envelope(t, landT, landT + 0.55, 0.02, 0.4))
		law11Construct(st, slab)
		stamp(st, "slab", if not broken and t >= st.windupAt + 0.15 then W else 0)
		if t >= st.releaseAt and not st.thrown then
			st.thrown = true
			cue("Throw", st, lift)
			burst(st, "Impact", "RubbleSpray", { at = CFrame.new(pit), size = W, lifetime = 0.8, direction = dir, color = REDTINT })
		end
		return t < st.tailUntil
	end)
	-- Crumbs falling from the slab as it tears out.
	brickSpray(st, pit, 6, 4 * k, W * 0.6, dir, math.pi, st.windupAt + 0.25, floorColour(pit))
	-- Landing.
	addLayer(st, groundRing(st, target, 3 * k, R, landT, landT + 0.45, RED, 1.1))
	crackStar(st, target, R * 0.95, if reduced then 8 else 11, landT, 1.1, 0.7)
	local flash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(12, 12, 12) * k })
	addLayer(st, function(t)
		if t < landT then
			hide(flash)
			return true
		end
		if not st.landed then
			st.landed = true
			cue("SlabLand", st, target)
			burst(st, "Impact", "ImpactFlash", { at = CFrame.new(target + UP * 3), size = 20 * k, lifetime = 0.5, color = REDTINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(target), size = 2 * R, lifetime = 0.6, color = REDTINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(target), size = 2.4 * R, lifetime = 1.0, color = REDTINT })
			if not reduced then
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(target), size = 14 * k, lifetime = 0.9, color = REDTINT })
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(target), size = 2 * R, lifetime = 1.4, color = REDTINT })
			end
		end
		local f = window(t, landT, landT + 0.25)
		placeMesh(st, flash, CFrame.new(target + UP * 2 * k) * CFrame.Angles(0, t * 3, 0), Vector3.new(12, 12, 12) * k * (0.5 + 0.9 * easeOut(f, 3)), clamp01(f ^ 0.8))
		stamp(st, "landFlash", 12 * k * (1 - f))
		return f < 1
	end)
	-- The break: four chunks tumble outward and sink.
	local chunks = {}
	for i = 1, 4 do
		local c = construct(st, CHUNK, W * 0.48, "SlabChunk")
		c:SetAlpha(1)
		chunks[i] = { c = c, d = (standYaw * CFrame.Angles(0, (i - 1) * math.pi * 0.5 + 0.6, 0)).LookVector, up = W * (0.25 + 0.5 * ((i - 1) % 2)) }
	end
	addLayer(st, function(t)
		local t0 = landT + 0.55
		if t < t0 then
			return true
		end
		if not st.broke then
			st.broke = true
			cue("SlabBreak", st, target)
			burst(st, "Impact", "RubbleSpray", { at = CFrame.new(target + UP * 2), size = W, lifetime = 0.8, color = REDTINT })
		end
		local f = window(t, t0, t0 + 0.45)
		local out = window(t, st.tailUntil - 0.3, st.tailUntil)
		for i, ch in chunks do
			local pos = target + ch.d * (W * 0.35 * easeOut(f, 2)) + UP * (ch.up * (1 - f) + 1.2 * k - 2 * k * out)
			ch.c:PivotTo(CFrame.new(pos) * CFrame.Angles(f * 2 + i, i, f * 1.5))
			ch.c:SetAlpha(out)
			ch.c:SetGlow(0.6 * (1 - f))
			law11Construct(st, ch.c)
		end
		stamp(st, "chunks", (1 - out) * W * 0.5)
		return out < 1
	end)
	handFlare(st, st.releaseAt, 5)
	st.perform = function(t, motion)
		local bite = smooth(window(t, st.windupAt, st.windupAt + 0.2))
		local heave = smooth(window(t, st.windupAt + 0.2, st.releaseAt))
		local fling = envelope(t, st.releaseAt - 0.05, landT + 0.3, 0.08, 0.3)
		local down = bite * (1 - heave)
		motion.rootPivot = Vector3.new(0, 0, 2.4)
		motion.root = CFrame.new(0, 0.6 * heave, 0) * rot(-10 * down + 20 * heave * (1 - fling) + 8 * fling, 18 * fling, 0)
		pose(motion, "head", rot(-34, 0, 0), down)
		pose(motion, "jaw", rot(-40, 0, 0), bite * (1 - fling))
		pose(motion, "head", rot(30, 0, 0), heave * (1 - fling))
		pose(motion, "head", rot(40, 28, 0), fling)
		pose(motion, "foreL", rot(-24, 0, 0), down)
		pose(motion, "foreR", rot(-24, 0, 0), down)
		pose(motion, "foreL", rot(40, 0, 0), heave * (1 - fling))
		pose(motion, "spine", rot(0, 20, 0), fling)
		pose(motion, "tail", rot(30, -20, 0), fling)
	end
end

-- ── Q · Strongest there is ───────────────────────────────────────────────────────────────────────
-- It roars; the hippo becomes a 30-tall rage colossus (a full AtlasPetRig body in Workspace.S49Colossus, grown from
-- the pet's own size and place) that bounds to the field centre, turns its chest to the camera and swells, purple veins of light across its hide,
-- the floor sinking under it, while the sky darkens to red (one red sky per client: a red grade, a red sky glow and a
-- ring of purple-black RageSky clouds). It rears with both forefeet raised as high as they go and brings them down:
-- the field, cut into studded tiles over a red-hot glow, jumps in a wave from the centre to the rim (10 studs), then
-- again (13) and again (16), each wave on the server's sweep of its D-XL part. The colossus then shrinks back into
-- the pet.
local SKY_GLOW = Color3.fromRGB(200, 30, 46)

-- One red sky per client. A second Q while it is up re-uses it and extends it.
local rageSky = nil

local function attachRageGrade(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S49RageGrade"
	grade.Enabled = true
	grade.Parent = game:GetService("Lighting")
	sk.grade = grade
end

local function acquireSky(st, center)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if rageSky and not rageSky.done then
		if st.tailUntil > rageSky.untilAt then
			rageSky.untilAt = st.tailUntil
			rageSky.refresh = true
		end
		if ownerManual then
			attachRageGrade(rageSky)
		end
		return rageSky
	end
	local reduced = st.quality == "Reduced"
	local sk = { center = center, dir = st.direction, startAt = st.windupAt + 0.3, pileEnd = st.releaseAt - 0.1, untilAt = st.tailUntil,
		quality = st.quality, poolId = tostring(st.castId) .. "#sky", clumps = {}, bakes = {}, reduced = reduced }
	sk.ghost = { castId = sk.poolId, quality = sk.quality, meshes = {}, flips = {} }
	local count = if reduced then 3 else 6
	for i = 1, count do
		-- Spread over the far half of the ring (behind the field, where the follow camera sees the sky).
		local a = (i - 0.5) / count * math.pi - math.pi * 0.5 + (hash(i) - 0.5) * 0.25
		sk.clumps[i] = { angle = a, seed = hash(i * 11), r = 80 + 30 * hash(i * 3.7), y = 58 + 20 * hash(i * 5.3) }
	end
	if ownerManual then
		attachRageGrade(sk)
	end
	-- The backdrop is a Neon GlassPane (G06 retrofit), kept out of the species folders (not a hero).
	local glow = kitPart({ name = "S49SkyGlow", size = Vector3.new(360, 70, 1), color = SKY_GLOW, material = Enum.Material.Neon,
		kit = "GlassPane", thin = "Z" }, sk.poolId)
	if glow then
		glow._h.Part.Parent = Workspace.CurrentCamera or colossusParent()
	else
		glow = Instance.new("Part")
		glow.Name = "S49SkyGlow"
		glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch, glow.CastShadow = true, false, false, false, false
		glow.Material = Enum.Material.Neon
		glow.Color = SKY_GLOW
		glow.Size = Vector3.new(360, 70, 1)
		glow.Transparency = 1
		glow.Parent = Workspace.CurrentCamera or colossusParent()
	end
	sk.glow = glow
	rageSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	for _, h in sk.bakes do
		if h then
			stopFlip(h)
		end
	end
	if sk.grade then
		sk.grade:Destroy()
	end
	if sk.glow then
		local h = if typeof(sk.glow) == "Instance" then nil else sk.glow._h
		if h then
			-- Hand the pane back to the pool's folder before it is recycled.
			h.Part.Parent = Workspace:FindFirstChild("VfxMeshPool") or h.Part.Parent
		end
		sk.glow:Destroy()
	end
	if Pool then
		pcall(Pool.ReleaseCast, sk.poolId)
	end
	if rageSky == sk then
		rageSky = nil
	end
end

local function stepSky(now)
	local sk = rageSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local pile = easeOut(window(now, sk.startAt, sk.pileEnd), 1.8)
	local fadeOut = smooth(window(now, sk.untilAt - 0.9, sk.untilAt))
	local level = math.min(pile, 1 - fadeOut)
	sk.level = level
	if sk.refresh then
		sk.refresh = false
		for _, h in sk.bakes do
			if h then
				stopFlip(h)
			end
		end
		table.clear(sk.bakes)
	end
	if #sk.bakes == 0 and now >= sk.startAt then
		for _, clump in sk.clumps do
			local d = (CFrame.lookAt(Vector3.zero, sk.dir) * CFrame.Angles(0, -clump.angle, 0)).LookVector
			local pos = sk.center + d * clump.r + UP * clump.y
			local h = speciesBurst(sk.ghost, "RageSky", {
				at = function()
					return cameraFacing(pos)
				end,
				size = 74,
				loopFor = math.max(0.2, sk.untilAt - now),
				brightness = 1.5,
				color = { dark = DARK, emissive = RED, core = CORE },
				passes = { "dark", "emissive" }, -- t02: RageSky bakes emissive and dark only
			}, sk.poolId)
			table.insert(sk.bakes, h or false)
		end
	end
	-- The red grade: the scene darkens and reddens with the sky (eased, never a flash), scaled with camera distance.
	local camera = Workspace.CurrentCamera
	local dist = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((dist - 90) / 70)
	local g = level * near
	if sk.grade then
		sk.grade.Brightness = -0.08 * g
		sk.grade.Contrast = 0.14 * g
		sk.grade.Saturation = 0.05 * g
		sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 222, 222), g)
	end
	-- The red sky glow: a lit red curtain far behind the field, facing the camera.
	if camera then
		local back = sk.center + sk.dir * 60 + UP * 66
		sk.glow.CFrame = CFrame.lookAt(back, Vector3.new(camera.CFrame.Position.X, back.Y, camera.CFrame.Position.Z))
	end
	sk.glow.Transparency = 1 - 0.5 * level
end

-- The colossus: a full atlas hippo body, veined, posed from its rest frames each frame.
local function veinColossus(model, rig0)
	local art = model:FindFirstChild("BlockArt")
	if not art then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { art }
	local touched = {}
	for _, p in art:GetDescendants() do
		if p:IsA("BasePart") then
			touched[p] = p.CanQuery
			p.CanQuery = true
		end
	end
	local plan = { Body = 14, Head = 6, ForeL = 2, ForeR = 2, HindL = 2, HindR = 2 }
	local serial = 0
	for groupName, veins in plan do
		local folder = art:FindFirstChild(groupName)
		if folder then
			local cf, size = nil, nil
			pcall(function()
				local m = Instance.new("Model")
				for _, c in folder:GetChildren() do
					if c:IsA("BasePart") then
						c:Clone().Parent = m
					end
				end
				cf, size = m:GetBoundingBox()
				m:Destroy()
			end)
			if cf and size then
				local reach = size.Magnitude
				for _ = 1, veins do
					serial += 1
					local theta = hash(serial * 7.1) * math.pi * 2
					local pts = {}
					for j = 0, 3 do
						local phi = -0.35 + j * 0.42 + (hash(serial * 3 + j) - 0.5) * 0.2
						local th = theta + (hash(serial * 5 + j) - 0.5) * 0.5
						local d = Vector3.new(math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th))
						local hit = Workspace:Raycast(cf.Position + d * reach, -d * reach, params)
						if hit then
							table.insert(pts, hit.Position + hit.Normal * 0.04)
						end
					end
					for j = 1, #pts - 1 do
						local a, b = pts[j], pts[j + 1]
						local len = (b - a).Magnitude
						if len > 0.05 and len < reach then
							local p = Instance.new("Part")
							p.Name = "RageVein"
							p.Material = Enum.Material.Neon
							p.Color = PURPLE
							p.Size = Vector3.new(0.4, 0.4, len + 0.1)
							p.CFrame = CFrame.lookAt((a + b) * 0.5, b)
							p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
							p.Parent = folder
						end
					end
				end
			end
		end
	end
	for p, was in touched do
		p.CanQuery = was
	end
	rigs[model] = nil -- re-read with the veins as pieces
	return rig0
end

-- Lead review 1: storm-purple hide, ivory tusks in the lower jaw and a white-hot maw that shows when the jaws open.
local IVORY = Color3.fromRGB(242, 232, 206)
local function groupBox(folder)
	local m = Instance.new("Model")
	for _, c in folder:GetChildren() do
		if c:IsA("BasePart") then
			c:Clone().Parent = m
		end
	end
	local cf, size = m:GetBoundingBox()
	m:Destroy()
	return cf, size
end

dressColossus = function(model)
	local art = model:FindFirstChild("BlockArt")
	if not art or not model.PrimaryPart then
		return
	end
	-- Recolour the hide toward storm purple, keeping each piece's own light and dark (white eye pieces, decals and neon kept).
	for _, p in art:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "RageVein" and p.Material ~= Enum.Material.Neon then
			local c = p.Color
			local lum = 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
			if lum < 0.93 then
				p.Color = STONE_DARK:Lerp(PURPLE, math.clamp(lum * 1.1, 0, 1))
			end
		end
	end
	local root = model.PrimaryPart.CFrame
	local jaw = art:FindFirstChild("FaceJaw")
	if jaw then
		local cf, size = groupBox(jaw)
		local lc = root:ToObjectSpace(cf) -- model space: -Z forward
		local frontZ, topY = lc.Z - size.Z * 0.5, lc.Y + size.Y * 0.5
		local function add(name, localCf, sz, color, material)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = sz
			p.Color = color
			p.Material = material
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.CFrame = root * localCf
			p.Parent = jaw
			return p
		end
		-- Two big lower tusks at the front corners, leaning out, and two small inner ones.
		local tH = math.max(size.Y * 1.1, 0.25)
		for _, sx in { -1, 1 } do
			add("RageTusk", CFrame.new(lc.X + sx * size.X * 0.36, topY + tH * 0.38, frontZ + size.Z * 0.14) * CFrame.Angles(math.rad(-12), 0, math.rad(-sx * 10)),
				Vector3.new(size.X * 0.13, tH, size.X * 0.13), IVORY, Enum.Material.SmoothPlastic)
			add("RageTuskSmall", CFrame.new(lc.X + sx * size.X * 0.14, topY + tH * 0.2, frontZ + size.Z * 0.1),
				Vector3.new(size.X * 0.08, tH * 0.55, size.X * 0.08), IVORY, Enum.Material.SmoothPlastic)
		end
		-- The maw: a white-hot glowing bed on top of the lower jaw (it shows when the jaws open: the roar).
		add("RageMaw", CFrame.new(lc.X, topY + size.Y * 0.04, lc.Z + size.Z * 0.05), Vector3.new(size.X * 0.7, size.Y * 0.12, size.Z * 0.75), CORE, Enum.Material.Neon)
	end
	rigs[model] = nil
end

local function buildColossus(withLight)
	local ok, Rig = pcall(require, PetsFolder and PetsFolder:FindFirstChild("AtlasPetRig"))
	if not ok or type(Rig) ~= "table" or not Rig.Build then
		return nil
	end
	local okB, model = pcall(Rig.Build, KIT_ID)
	if not okB or not model or not model.PrimaryPart then
		return nil
	end
	model.Name = "S49RageColossus"
	model:PivotTo(CFrame.new(0, -2000, 0))
	model.Parent = colossusParent()
	pcall(veinColossus, model)
	pcall(dressColossus, model)
	local rig = rigOf(model)
	if not rig then
		model:Destroy()
		return nil
	end
	for _, piece in rig.pieces do
		piece.CastShadow = false
	end
	-- Lead review 1: no fill (it washed the body pink-white); a dark palette outline shell on the brick body only.
	local hl = Instance.new("Highlight")
	hl.Name = "RageOutline"
	hl.FillTransparency = 1
	hl.OutlineColor = DARK
	hl.OutlineTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = model
	local maw, light = nil, nil
	for _, piece in rig.pieces do
		if piece.Name == "RageMaw" then
			maw = piece
		end
	end
	if maw and withLight then
		light = Instance.new("PointLight")
		light.Color = RED_HOT
		light.Range = 40
		light.Brightness = 0
		light.Shadows = false
		light.Parent = maw
	end
	return { model = model, rig = rig, highlight = hl, veins = {}, maw = maw, light = light }
end

endColossus = function(st)
	local c = st.colossus
	st.colossus = nil
	if c and c.model then
		c.model:Destroy()
	end
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local k = st.k
	local dir = st.direction
	local right = rightOf(dir)
	local reduced = st.quality == "Reduced"
	local centre = floorBelow((parts[1] and parts[1].origin) or st.aim or st.origin)
	st.floorY = centre.Y
	local W = st.releaseAt -- the forefeet come down at release; contact is the first wave
	local waves = {}
	for i, part in st.parts do
		local p = partFootprint(st, part) or {}
		waves[i] = { at = part.at, dur = (part.sweep and part.sweep.duration) or 0.45, r = p.radius or (40 * k), lift = ({ 10, 13, 16 })[i] or 12 }
	end
	local lastWave = waves[#waves] or { at = st.contactAt, dur = 0.5, r = 46 * k }
	local maxR = 0
	for _, w in waves do
		maxR = math.max(maxR, w.r)
	end
	-- The colossus and where it stands: the forefeet land on the centre, the body turned three-quarters to the camera.
	local colossus = buildColossus(st.kind == "avatar" and player ~= nil and st.userId == player.UserId)
	st.colossus = colossus
	local look = (right * 0.42 - dir * 0.91).Unit -- three-quarters, facing the follow camera (lead review 1)
	local targetH = 30 * (1 + 0.35 * (k - 1))
	local sQ, s0, standAt, startAt = 1, 1, centre, centre
	if colossus then
		local rig = colossus.rig
		sQ = targetH / math.max(1, rig.height)
		standAt = centre - look * (rig.length * 0.36 * sQ)
		local pet = companionModel(st.userId)
		local petRig = pet and rigOf(pet)
		s0 = (if petRig then petRig.height / math.max(1, rig.height) else 1) * k
		st.petFrom = if pet and pet.PrimaryPart then pet.PrimaryPart.Position else nil
		startAt = standAt -- gate 2: bounding in from the pet's place swept a giant body past the follow camera
		st.hidesPet = pet ~= nil
	end
	-- Sky.
	local sky = acquireSky(st, centre)
	st.sky = sky
	-- Floor sinking under the colossus: a dark crater and a raised brick rim.
	local sinkDisc = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.4, size = Vector3.new(2, 0.14, 2) })
	local sinkRim = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = STONE, outline = true, outlineColor = DARK, size = Vector3.new(1, 0.23, 0.968) * 4 })
	-- The floor cracks white-hot under the swelling body (its weight), until the first slam.
	if colossus then
		crackStar(st, standAt, math.min(0.42 * targetH, (waves[1] and waves[1].r or 34) * 0.9 - (standAt - centre).Magnitude), 12, st.windupAt + 0.6, (st.contactAt - st.windupAt - 0.6) / 0.55 * 0.6, 0.4)
	end
	-- The field tiles: studded rings cut over a red-hot under-glow.
	local floorCol = floorColour(centre)
	local tileCol = floorCol:Lerp(STONE, 0.35)
	local rings = if reduced then 6 else 8
	local ringW = maxR / rings
	local tiles = {}
	local budget = if reduced then 56 else 112
	local plan = {}
	local total = 0
	for ri = 1, rings do
		local rMid = (ri - 0.5) * ringW
		local n = math.max(3, math.ceil(2 * math.pi * rMid / (ringW * 1.7)))
		plan[ri] = n
		total += n
	end
	local thin = if total > budget then budget / total else 1
	for ri = 1, rings do
		local rMid = (ri - 0.5) * ringW
		local n = math.max(3, math.floor(plan[ri] * thin + 0.5))
		local arc = 2 * math.pi / n
		local outer = ri * ringW
		for j = 1, n do
			local a = (j - 0.5) * arc + (ri % 2) * arc * 0.5
			local chord = 2 * rMid * math.sin(arc * 0.5) * 0.93
			local p = newStudPart(st, "FieldTile", Vector3.new(chord, 1.2, ringW * 0.9), tileCol, 4)
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			-- The first wave whose radius holds this tile's outer edge (+8%) decides when it appears (law 10 drawn edge).
			local first = #waves
			for wi, w in waves do
				if outer <= w.r * 1.08 then
					first = wi
					break
				end
			end
			table.insert(tiles, { p = p, d = d, r = rMid, a = a, first = first, tilt = (hash(ri * 31 + j) - 0.5) * 24, spin = (hash(ri * 17 + j) - 0.5) * 30 })
		end
	end
	local under = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = RED, outline = false, size = Vector3.new(2, 0.2, 2) })
	local underCore = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2, 0.2, 2) })
	local exposed = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.4, size = Vector3.new(2, 0.1, 2) })
	local slamStar = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(14, 14, 14) * k })
	local slamFired = {}
	local slams = {}
	addLayer(st, function(t)
		local appear = easeOut(window(t, W - 0.55, W - 0.2), 2)
		local endOut = window(t, st.tailUntil - 0.6, st.tailUntil - 0.1)
		-- Sinking floor under the colossus.
		local sink = easeOut(window(t, st.windupAt + 0.55, W), 2)
		local sinkR = math.max(1, 0.45 * targetH * sink * 1.6)
		placeMesh(st, sinkDisc, CFrame.new(standAt + UP * 0.07), Vector3.new(2 * sinkR, 0.14, 2 * sinkR), if t < st.windupAt + 0.55 then 1 else 0.4 + 0.6 * endOut)
		placeMesh(st, sinkRim, CFrame.new(standAt + UP * (0.4 * sink - 0.3)), Vector3.new(1, 0.23, 0.968) * 2 * sinkR * 1.05, if t < st.windupAt + 0.55 then 1 else endOut)
		-- Waves: the front radius and the red under-glow follow the server sweep of each part.
		local front, frontLive = 0, false
		for wi, w in waves do
			if t >= w.at and t <= w.at + w.dur + 0.4 then
				front = math.max(front, w.r * window(t, w.at, w.at + w.dur))
				frontLive = true
			end
			if t >= w.at and not slamFired[wi] then
				slamFired[wi] = true
				cue("FieldJump" .. wi, st, centre)
				speciesBurst(st, "RageQuake", { at = cameraFacing(centre), size = 52 * k, lifetime = 1.2, color = { emissive = RED, core = CORE, dark = floorCol:Lerp(DARK, 0.35) } })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = 2 * w.r, lifetime = w.dur + 0.3, color = REDTINT })
				if not reduced then
					for _, a in { -0.9, 0.9 } do
						local d = (dir * math.cos(a) + right * math.sin(a))
						speciesBurst(st, "RageQuake", { at = cameraFacing(centre + d * w.r * 0.55), size = 46 * k, lifetime = 1.2, color = { emissive = RED, core = CORE, dark = floorCol:Lerp(DARK, 0.35) } })
					end
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 1.1 * w.r, lifetime = 1.0, color = { emissive = RED, core = CORE, dark = floorCol:Lerp(DARK, 0.45) } })
				end
			end
		end
		local glowR = if frontLive then front else 0
		local glowOn = frontLive and glowR > 0.5
		local gr = math.max(glowR, 0.5)
		placeMesh(st, under, CFrame.new(centre + UP * 0.3), Vector3.new(2 * gr, 1.6 * k, 2 * gr), if glowOn then 0.05 else 1)
		placeMesh(st, underCore, CFrame.new(centre + UP * 0.35), Vector3.new(2 * gr - 1.2 * k, 0.9 * k, 2 * gr - 1.2 * k), if glowOn then 0 else 1)
		placeMesh(st, exposed, CFrame.new(centre + UP * 0.04), Vector3.new(2 * gr, 0.1, 2 * gr), if glowOn then 0.45 else 1)
		-- White-hot star where the forefeet come down (each slam).
		local sf = 1
		for _, sl in slams do
			if t >= sl.down and t < sl.down + 0.3 then
				sf = math.min(sf, window(t, sl.down, sl.down + 0.3))
			end
		end
		if sf < 1 then
			placeMesh(st, slamStar, CFrame.new(centre + UP * 3 * k) * CFrame.Angles(0, t * 3, 0), Vector3.new(14, 12, 14) * k * (0.6 + 0.8 * easeOut(sf, 3)), clamp01(sf ^ 0.8))
		else
			hide(slamStar)
		end
		stamp(st, "slamStar", if sf < 1 then 14 * k * (1 - sf) else 0)
		local tallest = 0
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		for _, tile in tiles do
			local visibleFrom = waves[tile.first] and waves[tile.first].at or st.contactAt
			local shown = if tile.first == 1 then appear else window(t, visibleFrom - 0.05, visibleFrom)
			local lift, tilt = 0, 0
			for _, w in waves do
				if tile.r <= w.r * 1.04 then
					local arrive = w.at + w.dur * clamp01(tile.r / math.max(1, w.r))
					local u = window(t, arrive, arrive + 0.6)
					if u > 0 and u < 1 then
						local hgt = w.lift * k * math.sin(math.pi * u)
						if hgt > lift then
							lift, tilt = hgt, math.sin(math.pi * u)
						end
					end
				end
			end
			-- Tiles near the follow camera lift less (gate 6: tiles jumping 16 studs right under the camera filled the frame).
			local at = centre + tile.d * tile.r
			if camPos then
				local near = smooth(clamp01((Vector3.new(at.X - camPos.X, 0, at.Z - camPos.Z).Magnitude - 16 * k) / (26 * k))) -- scales with the rage
				lift *= 0.15 + 0.85 * near
				tilt *= 0.3 + 0.7 * near
			end
			tallest = math.max(tallest, lift)
			local pos = at + UP * (0.45 + lift)
			local cf = CFrame.lookAt(pos, pos + tile.d) * rot(tile.tilt * tilt, tile.spin * tilt, 0)
			place(st, tile.p, cf, math.max(1 - shown, endOut))
		end
		stamp(st, "fieldTiles", tallest)
		stamp(st, "redGlow", if glowOn then glowR else 0)
		return t < st.tailUntil
	end)
	-- The colossus performance (posed in step via st.colossusPose).
	local function slamTimes()
		local list = { { up0 = W - 0.55, top = W - 0.08, down = W, height = 52 } }
		for i = 2, #waves do
			local at = waves[i].at
			-- later rears stay lower so the roaring head stays inside the follow-camera frame (the first rear makes the height)
			table.insert(list, { up0 = at - 0.58, top = at - 0.12, down = at - 0.02, height = if i == #waves then 30 else 26 })
		end
		return list
	end
	for _, sl in slamTimes() do
		table.insert(slams, sl)
	end
	st.colossusPose = function(t)
		if not colossus then
			return nil
		end
		local rig = colossus.rig
		local swap = st.windupAt + 0.12
		local bounded = st.windupAt + 0.55
		local swelled = W - 0.5
		local shrink0 = lastWave.at + lastWave.dur + 0.35
		local shrink1 = st.tailUntil - 0.1
		if t < swap or t > shrink1 then
			return nil
		end
		local motion = {}
		-- Size: the pet's size, bounding to the centre at 45% of full, swelling to 30 tall, shrinking home at the end.
		local s
		local grow = easeOut(window(t, swap, bounded), 2)
		local swell = easeOut(window(t, bounded, swelled), 1.8)
		local home = smooth(window(t, shrink0, shrink1))
		s = s0 + (0.45 * sQ - s0) * grow
		s = s + (sQ - s) * swell
		s = s + (s0 - s) * home
		-- Rage judder while swelling.
		local judder = envelope(t, bounded, swelled + 0.1, 0.1, 0.1)
		local ground = startAt:Lerp(standAt, grow):Lerp(startAt, home)
		local hop = 6 * k * 4 * grow * (1 - grow) + 4 * k * 4 * home * (1 - home)
		local yaw = CFrame.lookAt(Vector3.zero, look)
		local restRoot = CFrame.new(ground + UP * hop) * yaw * CFrame.new(-rig.floorLocal)
		motion.scale = s
		-- Rear and slam, three times; the first rear is the highest (both forefeet as high as they go).
		local rear = 0
		for _, sl in slams do
			local up = smooth(window(t, sl.up0, sl.top))
			local down = window(t, sl.top, sl.down)
			local r = sl.height * up * (1 - down * down)
			if t > sl.down then
				r = 0
			end
			rear = math.max(rear, r)
		end
		local slamW = 0
		for _, sl in slams do
			slamW = math.max(slamW, envelope(t, sl.down, sl.down + 0.35, 0.02, 0.3))
		end
		motion.rootPivot = Vector3.new(0, rig.floorLocal.Y, rig.back - rig.length * 0.12)
		motion.root = CFrame.new(math.sin(t * 55) * 0.05 * judder, 0, 0) * rot(rear - 5 * slamW, 0, 0)
		local raise = clamp01(rear / 26) -- every rear lifts the forefeet as high as they go
		pose(motion, "foreL", rot(95, 0, 14), raise) -- both forefeet as high as they go
		pose(motion, "foreR", rot(95, 0, -14), raise)
		pose(motion, "foreL", rot(-12, 0, 0), slamW)
		pose(motion, "foreR", rot(-12, 0, 0), slamW)
		pose(motion, "hindL", rot(-18, 0, 0), raise)
		pose(motion, "hindR", rot(-18, 0, 0), raise)
		local roar = envelope(t, swap, swelled, 0.1, 0.2) + raise
		-- The head tips down against the rear so the open jaws face the camera; the jaw drops wide (the roar).
		pose(motion, "head", rot(-30, 0, 0), clamp01(raise))
		pose(motion, "head", rot(14, 0, 0), envelope(t, swap, swelled, 0.1, 0.2))
		pose(motion, "jaw", rot(-52, 0, 0), clamp01(roar))
		colossus.roar = clamp01(roar)
		pose(motion, "head", rot(-24, 0, 0), slamW)
		pose(motion, "tail", rot(34, 0, 0), raise + slamW)
		pose(motion, "earL", rot(0, 0, 35), clamp01(roar))
		pose(motion, "earR", rot(0, 0, -35), clamp01(roar))
		-- Veins and the rage glow.
		local veinK = clamp01(swell + raise) * (1 - home)
		colossus.veinK = veinK
		colossus.veinHot = raise * (1 - home)
		local visible = 1 - window(t, shrink1 - 0.12, shrink1)
		colossus.visible = visible
		return motion, restRoot, s
	end
	-- Deep purple-black haze rolling round the colossus' feet (the dark layer), through the swell and the slams.
	addLayer(st, function(t)
		if t < st.windupAt + 0.5 then
			return true
		end
		if not st.hazed then
			st.hazed = true
			local hold = math.max(0.5, (lastWave.at + lastWave.dur) - t)
			local spots = if st.quality == "Reduced" then { 0 } else { -1, 0, 1 }
			for _, sx in spots do
				local at = standAt + rightOf(look) * (sx * 0.22 * targetH) + look * (0.1 * targetH)
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(at), size = 0.9 * targetH, loopFor = hold, color = { emissive = PURPLE, core = CORE, dark = DARK } })
			end
		end
		return false
	end)
	-- The swap: the pet streaks to the centre as a red line of light (the colossus rises there).
	local streak = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = RED_HOT, outline = false, size = Vector3.new(2, 2, 2) })
	addLayer(st, function(t)
		local a = st.petFrom or castPoint(st)
		local k0 = window(t, st.windupAt + 0.1, st.windupAt + 0.3)
		if t < st.windupAt + 0.1 or k0 >= 1 or not streak then
			hide(streak)
			return t < st.windupAt + 0.3
		end
		local b = standAt + UP * 4
		local head = a:Lerp(b, easeOut(k0, 2))
		local tailP = a:Lerp(b, smooth(window(t, st.windupAt + 0.18, st.windupAt + 0.3)))
		local len = math.max(0.3, (head - tailP).Magnitude)
		placeMesh(st, streak, CFrame.lookAt((head + tailP) * 0.5, head) * rot(90, 0, 0), Vector3.new(1.6 * k, len, 1.6 * k), 0.05)
		stamp(st, "swapStreak", len)
		return true
	end)
	-- The swap flash, the roar and the slam contacts on the colossus' forefeet.
	addLayer(st, function(t)
		if t >= st.windupAt + 0.1 and not st.roared then
			st.roared = true
			local at = castPoint(st)
			cue("Roar", st, at)
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(at), size = 10, lifetime = 0.5, color = REDTINT })
			burst(st, "Energy", "Starburst", { at = CFrame.new(startAt + UP * 3), size = 12, lifetime = 0.5, color = REDTINT })
		end
		for i, sl in slams do
			if t >= sl.top - 0.15 and not (st.roarBurst and st.roarBurst[i]) and colossus and colossus.maw then
				st.roarBurst = st.roarBurst or {}
				st.roarBurst[i] = true
				burst(st, "Energy", "Starburst", { at = function()
					return if colossus.maw and colossus.maw.Parent then CFrame.new(colossus.maw.Position) else CFrame.new(centre)
				end, size = 0.45 * targetH, lifetime = 0.45, color = REDTINT })
			end
		end
		if t >= W and not st.slammed then
			st.slammed = true
			cue("Slam", st, centre)
			burst(st, "Impact", "ImpactFlash", { at = CFrame.new(centre + UP * 3), size = 30 * k, lifetime = 0.5, color = REDTINT })
		end
		return t < lastWave.at + 0.2
	end)
	handFlare(st, st.windupAt + 0.1, 8)
	handFlare(st, W, 8)
	-- The pet itself: it roars, then becomes the colossus (hidden while the colossus stands), and returns.
	st.hideBody = function(t)
		return colossus ~= nil and t >= st.windupAt + 0.12 and t < st.tailUntil - 0.1
	end
	st.perform = function(t, motion)
		local roar = envelope(t, st.windupAt, st.windupAt + 0.2, 0.06, 0.1)
		motion.rootPivot = Vector3.new(0, 0, 2.4)
		motion.root = rot(16 * roar, 0, 0)
		pose(motion, "head", rot(34, 0, 0), roar)
		pose(motion, "jaw", rot(-46, 0, 0), roar)
	end
end

-- ── Rage glow between casts (lead ruling 30 Nov: show the meter on the body without re-posing) ───────────
-- One Highlight per S49 companion. The meter: the pet's own AbilityHook<S49> counter, or the avatar's when its owner
-- wears the S49 kit (BatKit), whichever is higher, emptied client-side `lifetime` s after its last rise (the server
-- republishes only on change).
local RAGE_MAX, RAGE_LIFETIME = 100, 12
local glows = setmetatable({}, { __mode = "k" }) -- model -> { highlight, value, risenAt }
local rageReads = {} -- [player][key] = { value, risenAt }

local function readRage(owner, key, now)
	local raw = owner:GetAttribute("AbilityHook" .. key)
	local byOwner = rageReads[owner]
	if not byOwner then
		byOwner = {}
		rageReads[owner] = byOwner
	end
	local rec = byOwner[key] or { value = 0, risenAt = -math.huge, raw = nil }
	byOwner[key] = rec
	if raw ~= rec.raw then
		rec.raw = raw
		local value = 0
		if type(raw) == "string" then
			local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
			if ok and type(data) == "table" and type(data.counters) == "table" then
				value = tonumber(data.counters.Rage) or 0
			end
		end
		if value > rec.value + 1e-3 then
			rec.risenAt = now
		end
		rec.value = value
	end
	if now - rec.risenAt > RAGE_LIFETIME then
		return 0
	end
	return rec.value
end

local lastGlow = 0
local function stepGlows()
	local now = os.clock()
	if now - lastGlow < 0.2 then
		return
	end
	lastGlow = now
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return
	end
	local camera = Workspace.CurrentCamera
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
			local value = 0
			if owner then
				value = readRage(owner, KIT_ID, now)
				if owner:GetAttribute("BatKit") == KIT_ID then
					value = math.max(value, readRage(owner, "avatar", now))
				end
			end
			if IS_STUDIO then
				local fixture = Workspace:GetAttribute("RageFixture")
				if type(fixture) == "number" and fixture > 0 then
					value = math.max(value, fixture)
				end
			end
			local f = clamp01(value / RAGE_MAX)
			local g = glows[model]
			if f > 0.02 and not g then
				local hl = Instance.new("Highlight")
				hl.Name = "S49RageGlow"
				hl.FillColor = RED
				hl.OutlineColor = PURPLE_LIGHT
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Adornee = model
				hl.Parent = model
				g = { highlight = hl }
				glows[model] = g
			end
			if g then
				local far = camera and model.PrimaryPart and (camera.CFrame.Position - model.PrimaryPart.Position).Magnitude > 150
				local pulse = 0.85 + 0.15 * math.sin(now * (3 + 6 * f))
				g.highlight.Enabled = f > 0.02 and not far
				g.highlight.FillTransparency = 1 - 0.4 * f * pulse
				g.highlight.OutlineTransparency = 1 - 0.85 * f
				g.fraction = f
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
			warn("[S49] " .. tostring(err))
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
S49.Recent = recent
local posed = setmetatable({}, { __mode = "k" }) -- models re-posed or resized last frame

-- The body's rage scale on the cast clock: eased in over the first 0.25 s, held, eased out over the last 0.35 s.
local function bodyScale(st, t)
	if st.k <= 1.001 then
		return 1
	end
	local w = math.min(smooth(window(t, st.windupAt, st.windupAt + 0.25)), 1 - smooth(window(t, st.tailUntil - 0.35, st.tailUntil)))
	return 1 + (st.k - 1) * w
end

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if rageSky then
			endSky(rageSky)
		end
		for model in posed do
			restoreRig(model)
			posed[model] = nil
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
		local model = if st.kind == "pet" then (st.model or companionModel(st.userId)) else companionModel(st.userId)
		if st.kind == "pet" then
			st.model = model
		end
		if model and model.PrimaryPart then
			local s = bodyScale(st, t)
			local hidden = st.hideBody and st.hideBody(t)
			local wantsPose = st.kind == "pet" and st.perform ~= nil
			if wantsPose or s ~= 1 or hidden then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				motion.scale = math.max(motion.scale or 1, s)
				if hidden then
					motion.hide = true
				end
				if wantsPose then
					local ok, err = pcall(st.perform, t, motion)
					if not ok then
						stats.errors += 1
						stats.lastError = tostring(err)
					end
				end
			end
		end
		-- The colossus.
		if st.colossus and st.colossusPose then
			local ok, motion, restRoot = pcall(st.colossusPose, t)
			local c = st.colossus
			if ok and motion and c and c.model then
				local p0 = os.clock()
				local ok2, err2 = pcall(applyPose, c.model, motion, restRoot)
				S49.Stats.colossusMicros = (S49.Stats.colossusMicros or 0) + (os.clock() - p0) * 1e6
				S49.Stats.colossusFrames = (S49.Stats.colossusFrames or 0) + 1
				if not ok2 then
					noteError(err2)
				end
				c.parked = false
				-- Veins brighten with the swell; the whole body fades out in the last moment of the shrink; pieces low
				-- enough to sit in an enemy warning fade through WarningFactor (law 11).
				local veinK, visible = c.veinK or 0, c.visible or 1
				if c.light then
					c.light.Brightness = 6 * (c.roar or 0) * visible
				end
				c.highlight.OutlineTransparency = 1 - 0.75 * visible
				for _, piece in c.rig.pieces do
					local alpha
					if piece.Name == "RageVein" then
						piece.Color = RED:Lerp(RED_HOT, veinK):Lerp(CORE, 0.65 * (c.veinHot or 0)) -- rage red, white-hot cores at the rear
						alpha = 1 - (0.25 + 0.75 * veinK) * visible
					else
						alpha = 1 - visible
					end
					if alpha < 0.999 then
						alpha = fadeTo(alpha, warningOpacity(piece.Position, st.floorY))
					end
					if math.abs(piece.Transparency - alpha) > 0.01 then
						piece.Transparency = alpha
					end
				end
			elseif ok and not motion and c and c.model and not c.parked then
				c.parked = true
				c.model:PivotTo(CFrame.new(0, -2000, 0))
			elseif not ok then
				noteError(motion)
			end
		end
	end
	local seen = {}
	for model, motion in petMotions do
		seen[model] = true
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S49.Stats.poseMicros += us
		S49.Stats.poseFrames += 1
		S49.Stats.poseMaxMicros = math.max(S49.Stats.poseMaxMicros, us)
		posed[model] = true
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end
	for model in posed do
		if not seen[model] then
			restoreRig(model)
			posed[model] = nil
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
		if (not alive and st.t > st.releaseAt and st.t > st.tailUntil - 0.05) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	stepSky(now)
	stepGlows()
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S49.Start()
	if started then
		return
	end
	started = true
	S49.connections = {}
	RunService:BindToRenderStep("S49SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if S49.stopped then
			return
		end
		S49.connections[#S49.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
		local list = { { "Energy", "MuzzleFlare" }, { "Energy", "EnergyImpact" }, { "Energy", "Starburst" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "ThunderClap", "RageQuake", "RageSky" } do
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

-- Game-VM readback for a private Studio release check, sampled after Character + 2.
function S49.SkinSample(ownerId)
	if not IS_STUDIO then
		return nil
	end
	local model = companionModel(ownerId)
	local skin = model and skinFollowers[model]
	if not skin then
		return nil
	end
	local angles = {}
	for _, entry in skin.entries do
		if entry.base then
			local _, radians = entry.base:ToObjectSpace(entry.bone.Transform):ToAxisAngle()
			angles[entry.bone.Name] = math.deg(math.abs(radians))
		end
	end
	local point = castPoint({ kind = "pet", userId = ownerId, model = model })
	return { angles = angles, point = point, neutral = skin.neutralScale, scale = model:GetScale() }
end

function S49.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local partsN = #(st.extra or {})
		for _, c in st.constructs or {} do
			partsN += #c.parts
		end
		local meshes = 0
		for _ in st.meshes do
			meshes += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, constructs = #(st.constructs or {}), parts = partsN, meshes = meshes, rage = st.rage, k = st.k,
			colossus = st.colossus ~= nil })
	end
	local glowList = {}
	for model, g in glows do
		table.insert(glowList, { model = model:GetFullName(), fraction = g.fraction, enabled = g.highlight.Enabled })
	end
	return { stats = stats, live = live, species = Species ~= nil, sky = rageSky ~= nil, glows = glowList, poseStats = S49.Stats }
end

-- Studio capture helper: wait for the next S49 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S49.WaitFreeze(slot, field, offset, kind, timeout)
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
		S49.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, k = st.k }
end

function S49.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S49.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S49.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S49.Thaw()
	S49.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts) and require a fresh clone.
function S49.Stop()
	S49.stopped = true
	RunService:UnbindFromRenderStep("S49SpeciesLayers")
	for _, c in S49.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if rageSky then
		endSky(rageSky)
	end
	for model in posed do
		restoreRig(model)
	end
	for model, g in glows do
		g.highlight:Destroy()
		glows[model] = nil
	end
end

function S49.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S49.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S49StudioBridge")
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
function S49.LayerLog(castId)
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
function S49.Probe(effect, at)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "ThunderClap", { at = CFrame.new(at or Vector3.new(10, 20, 340)), size = 40, castId = "s49probe", quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s49probe") }
end

-- Studio bench: re-pose cost of n S49 atlas bodies with a full cast pose at rage scale `scale` (default 1.5), resized
-- every frame (worst case: the swell), on separate rest-posed models.
function S49.Bench(n, frames, scale)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 14, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local roots = {}
	for i, m in models do
		roots[i] = m.PrimaryPart.CFrame
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for i, m in models do
			local motion = { rootPivot = Vector3.new(0, 0, 2.6), root = CFrame.new(0, 0.5, 0) * rot(14, 0, 0), scale = (scale or 1.5) + 0.01 * (f % 2) }
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			pose(motion, "foreL", rot(40, 0, 0), 1)
			pose(motion, "foreR", rot(40, 0, 0), 1)
			pose(motion, "hindL", rot(-15, 0, 0), 1)
			pose(motion, "hindR", rot(-15, 0, 0), 1)
			pose(motion, "tail", rot(20, 10, 0), 1)
			applyPose(m, motion, roots[i])
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	local partsPer = 0
	local rig = rigs[models[1]]
	if rig then
		partsPer = rig.count
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak, partsPerBody = partsPer, scale = scale or 1.5 }
end

S49.Moves = Moves
S49.Construct = Construct

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S49StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S49StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S49[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S49.Start()

return S49
