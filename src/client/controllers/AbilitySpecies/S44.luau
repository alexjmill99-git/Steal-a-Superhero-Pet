--!nonstrict
-- S44 Zenith species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s44-1130).
--
-- Kit: Shared.Pets.AbilityKits.S44 (roster-1 "S44 Zenith": the paragon, flight, strength, heat vision and freeze
-- breath, Tier 3, Standard). Template: S50 Sevenbell / S35 Luckdial (atlas bodies). This module draws what is specific
-- to the species on top of the Cast Director's shared spectacle stack: the paragon emblem on the caster's chest (the
-- hook), the cast constructs (the ripped floor chunk, the uppercut fist's forearm, the Q shock ring panels and the cape
-- of water: studded brick and lit props built here per cast), the hero meshes (VfxMeshPool), the Niagara layers
-- (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in Shared.Vfx.S44ZenithNiagara, library
-- "Zenith") and the cast performance of the AtlasPetRig loon. The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S44 poses no avatar joint and only attaches effects to the avatar's hands, head and chest.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S44". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil,
-- movement.start/finish) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast, and
-- every cast ends on the cast clock (no real-time safety net; a Director.Freeze hold keeps it alive).
-- Hook: abilityKit.hook.wind = { counter = "Emblem", before, count, need, spent, scale } (S01's spend + scale op). The
-- emblem fills a third per E, F, R or Q; a cast with spent = true is paragon-charged: the hero outlines turn gold, the
-- emblem flares and a gold ring bursts at the source (lead ruling 30 Nov: charged must look different, not only bigger).
-- Ownership in motion: eye beams start at the avatar's head (manual) or the loon's PortraitAim (pet), re-read every
-- frame; breath leaves the mouth (avatar head, loon CastOrigin); M1 fists leave the casting hand (avatar) or the
-- CastOriginL/R sockets (loon); the emblem and the cape ride the caster's chest and back. Released fronts, stars, the
-- chunk landing, eruptions, the crater and the ring are planted on the server's footprint parts. The Q caster follows
-- the server's Dive (abilityKit.movement), sampled on the cast clock.
-- Pet performance: channel -> group map (CHANNEL below), re-posed at RenderPriority.Character + 2 after PetController's
-- BulkMoveTo, only while a migrated S44 cast is live.
-- Law 11: every construct part and pooled mesh fades through GroundReaction.WarningFactor each frame, tested at its own
-- column no lower than the floor (B7).
--
-- Studio test entry: S44.Debug(), S44.LayerLog(), S44.WaitFreeze(), S44.FreezeAt(), S44.Bench() through the
-- S44StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S44 = {}

local KIT_ID = "S44"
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
local Species = nil -- the species bakes (S44ZenithNiagara), registered as AbilityLibrary.Zenith
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S44ZenithNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Zenith = lib.Zenith or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 248, 236) -- kit core: white-hot
local RED = Color3.fromRGB(226, 30, 42) -- kit saturated: primary red
local RED_HOT = Color3.fromRGB(255, 104, 72) -- the heat glow between red and the core
local NAVY = Color3.fromRGB(14, 24, 62) -- kit dark: navy (alpha-blended haze, outline shells, smoke)
local GOLD = Color3.fromRGB(255, 192, 48) -- kit complement: gold
local GOLD_LIGHT = Color3.fromRGB(255, 230, 150)
local BLUE = Color3.fromRGB(36, 96, 236) -- kit accent (Tier 3 third hue): primary blue
local BLUE_DEEP = Color3.fromRGB(26, 52, 140) -- the chunk's body, the ring's foot
local FROST = Color3.fromRGB(214, 236, 255) -- white breath, faintly blue
local ICE = Color3.fromRGB(150, 200, 255)
local TINT = { emissive = RED, core = CORE, dark = NAVY }
local BLUETINT = { emissive = BLUE, core = CORE, dark = NAVY }
local FROSTTINT = { emissive = ICE, core = CORE, dark = NAVY }
local GOLDTINT = { emissive = GOLD, core = CORE, dark = NAVY }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, charged = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S44/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind, charged = st and st.charged })
	end
end

function S44.SetAudioHook(fn)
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

-- A frame whose +Y runs from a to b (for meshes authored along +Y: beams, columns, cones).
local function alongY(a, b, upHint)
	local d = b - a
	if d.Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	local look = CFrame.lookAt(a, b, upHint or (if math.abs(d.Unit.Y) > 0.98 then Vector3.zAxis else UP))
	return look * CFrame.Angles(-math.pi / 2, 0, 0)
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
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality, charged = st.charged,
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

-- Outline colour of a hero: navy (the palette dark), gold on a paragon-charged cast (the gold rim).
local function rim(st)
	return if st.charged then GOLD else NAVY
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
	if h then
		table.insert(st.flips, h)
	end
	return h
end

local LIB = "Zenith" -- species Niagara library (S44ZenithNiagara, registered at module start)
local function speciesBurst(st, effect, opts)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts)
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S44BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	st.attachments = st.attachments or {}
	table.insert(st.attachments, a)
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
	if h then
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
		propFolder.Name = "S44Props"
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

local function avatarCharacter(userId)
	local owner = Players:GetPlayerByUserId(userId)
	return owner and owner.Character
end

local function petModel(st)
	if st.kind ~= "pet" then
		return nil
	end
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
		st.model = model
	end
	return model
end

local function casterRoot(st)
	if st.kind == "pet" then
		local model = petModel(st)
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local character = avatarCharacter(st.userId)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.CFrame
end

local function modelScale(model)
	local ok, s = pcall(function()
		return model:GetScale()
	end)
	return if ok and type(s) == "number" then s else 1
end

-- The casting hand (avatar) or the matching side socket (loon). side: 1 right, -1 left.
local function handPoint(st, side)
	if st.kind == "pet" then
		local model = petModel(st)
		local a = findAttachment(model, if side < 0 then "CastOriginL" else "CastOriginR") or findAttachment(model, "CastOrigin")
		if a then
			return a.WorldPosition
		end
	else
		local character = avatarCharacter(st.userId)
		local hand = character and (character:FindFirstChild(if side < 0 then "LeftHand" else "RightHand") or character:FindFirstChild(if side < 0 then "Left Arm" else "Right Arm"))
		if hand then
			return hand.Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 1.5 + root.RightVector * side else (st.origin or Vector3.zero) + UP * 2
end

-- The two eyes, re-read every frame (lead ruling: a strafing cast keeps the beam origin on the head).
local function eyePoints(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local aim = findAttachment(model, "PortraitAim")
		if aim and model.PrimaryPart then
			local right = model.PrimaryPart.CFrame.RightVector
			local k = 0.42 * modelScale(model)
			return aim.WorldPosition - right * k, aim.WorldPosition + right * k
		end
	else
		local character = avatarCharacter(st.userId)
		local head = character and character:FindFirstChild("Head")
		if head then
			local f = head.CFrame
			return (f * CFrame.new(-0.22, 0.12, -0.55)).Position, (f * CFrame.new(0.22, 0.12, -0.55)).Position
		end
	end
	local root = casterRoot(st)
	local p = if root then root.Position + UP * 2.5 else (st.origin or Vector3.zero) + UP * 3
	local r = rightOf(st.direction) * 0.3
	return p - r, p + r
end

local function mouthPoint(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local a = findAttachment(model, "CastOrigin")
		if a then
			return a.WorldPosition
		end
	else
		local character = avatarCharacter(st.userId)
		local head = character and character:FindFirstChild("Head")
		if head then
			return (head.CFrame * CFrame.new(0, -0.3, -0.62)).Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 2.2 + st.direction else (st.origin or Vector3.zero) + UP * 3
end

-- Chest (emblem) and back (cape) frames: -Z out of the chest, +Y up.
local function chestFrame(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local art = model and model:FindFirstChild("BlockArt")
		local body = art and art:FindFirstChild("Body")
		local shoulder = body and body:FindFirstChild("Stepped Shoulder")
		if shoulder and shoulder:IsA("BasePart") then
			return shoulder.CFrame * CFrame.new(0, -shoulder.Size.Y * 0.05, -shoulder.Size.Z * 0.5 - 0.06), modelScale(model)
		end
		local root = casterRoot(st)
		return root and root * CFrame.new(0, 2.6, -2), 1
	end
	local character = avatarCharacter(st.userId)
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if torso then
		return torso.CFrame * CFrame.new(0, 0.15, -torso.Size.Z * 0.5 - 0.06), 0.75
	end
	return nil, 1
end

local function backFrame(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local art = model and model:FindFirstChild("BlockArt")
		local body = art and art:FindFirstChild("Body")
		local cap = body and body:FindFirstChild("Dorsal Cap")
		if cap and cap:IsA("BasePart") then
			return cap.CFrame * CFrame.new(0, cap.Size.Y * 0.5, -cap.Size.Z * 0.35), modelScale(model)
		end
		local root = casterRoot(st)
		return root and root * CFrame.new(0, 3.2, -0.5), 1
	end
	local character = avatarCharacter(st.userId)
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if torso then
		return torso.CFrame * CFrame.new(0, torso.Size.Y * 0.42, torso.Size.Z * 0.5 + 0.05), 0.8
	end
	return nil, 1
end

local floorParams
local function floorBelow(position)
	if not floorParams then
		floorParams = RaycastParams.new()
		floorParams.FilterType = Enum.RaycastFilterType.Exclude
	end
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S44BeamAnchors" } do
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

local function floorColour(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { propParent() }
	local review = Workspace:FindFirstChild("WorldReview")
	local hit = Workspace:Raycast(position + UP * 6, -UP * 20, params)
	if review then
		-- The floor dressing under Workspace.WorldReview is not queryable; sample it by name when the ray misses it.
		local best, bestD = nil, 20
		for _, part in review:GetDescendants() do
			if part:IsA("BasePart") and part.Size.X > 30 and part.Size.Z > 30 then
				local local_ = part.CFrame:PointToObjectSpace(position)
				if math.abs(local_.X) <= part.Size.X * 0.5 and math.abs(local_.Z) <= part.Size.Z * 0.5 then
					local d = math.abs(local_.Y - part.Size.Y * 0.5)
					if d < bestD then
						best, bestD = part, d
					end
				end
			end
		end
		if best then
			return best.Color
		end
	end
	return if hit and hit.Instance then hit.Instance.Color else Color3.fromRGB(110, 150, 80)
end

-- ── Cast performance: the AtlasPetRig loon ───────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot,
-- children follow, and a root motion can lift or pitch the whole body. Model axes: -Z forward, +X right. Positive
-- pitch raises the front of a group (bill up); positive yaw turns it left; for the wings a negative roll on WingL and
-- a positive roll on WingR raise them.
-- Channel map (batch-1 rule): performances are keyed by anatomical channel; a rebuilt rig is a map edit.
local CHANNEL = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	wingL = "WingL",
	wingR = "WingR",
	tail = "Tail",
}
S44.Channels = CHANNEL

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

-- Pose accumulator: pose(motion, channel, cframe, weight) composes weighted rotations per group through CHANNEL.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNEL[channel] or channel
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

local function lift(motion, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion.root = if motion.root then motion.root * part else part
	motion.rootPivot = motion.rootPivot or Vector3.new(0, 2.6, 0)
end

-- Wings: spread (raise) both, or one side. a > 0 raises.
local function wings(motion, a, w, sweepBack)
	pose(motion, "wingL", rot(sweepBack or 0, 0, -a), w)
	pose(motion, "wingR", rot(sweepBack or 0, 0, a), w)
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
		wind = wind, -- abilityKit.hook.wind (S01's spend + scale): the emblem
		charged = type(wind) == "table" and wind.spent == true,
		constructs = {},
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	if st.charged then
		stats.charged += 1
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

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- Upright and turned to the camera about the vertical only (stars and flat bakes that must stand on the floor).
local function cameraUpright(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	local to = flat(camera.CFrame.Position - position)
	if to.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + to.Unit)
end

-- ── Cast constructs: studded brick and lit props built from parts (chunk, forearm, ring panels, cape, emblem) ──────
-- A Construct is a set of anchored, non-colliding parts posed together from one frame. Specs:
-- { name, shape, size, cf (local, studs at k = 1), color, material, glow? (lerps to the core with SetGlow), alpha? }.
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
kitPrewarm()

local Construct = {}
Construct.__index = Construct

function Construct.new(specs, scale, name, outline)
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = PARK, alpha = -1, law11 = 0, baseAlpha = 0 }, Construct)
	local model = Instance.new("Model")
	model.Name = name or "S44Construct"
	kitSerial += 1
	self.poolId = "S44kit#" .. kitSerial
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
			-- The texture is opaque and ignores Part.Transparency: follow the part's fade.
			local texs = {}
			for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
				local tx = Instance.new("Texture")
				tx.Texture = "rbxassetid://87617840836162" -- F4 chunk B StudTile (4 studs per tile)
				tx.Face = face
				tx.StudsPerTileU, tx.StudsPerTileV = spec.studs, spec.studs
				tx.Color3 = spec.studColor or spec.color
				tx.Parent = p
				table.insert(texs, tx)
			end
			p:GetPropertyChangedSignal("Transparency"):Connect(function()
				for _, tx in texs do
					tx.Transparency = p.Transparency
				end
			end)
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
	self:_move(frames)
end

-- BulkMoveTo for plain parts; stand-ins refit their mesh on the CFrame write.
function Construct:_move(frames)
	if not self.kit then
		Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	local plain, plainFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, frames[i])
		elseif frames[i] then
			p:Put(frames[i], nil)
		end
	end
	if #plain > 0 then
		Workspace:BulkMoveTo(plain, plainFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Per-part frames (ring panels): frames[i] in world space, sizes optional.
function Construct:PlaceEach(frames, sizes)
	if sizes then
		for i, s in sizes do
			local p = self.parts[i]
			if typeof(p) == "Instance" then
				p.Size = s
			else
				rawset(p, "_size", s)
			end
		end
	end
	self:_move(frames)
end

function Construct:Point(localPos)
	return self.frame * (localPos * self.scale)
end

function Construct:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	local value = math.max(self.baseAlpha, self.law11 or 0)
	if math.abs(value - self.alpha) < 0.02 and not self.partFloors and not self.partAlpha then
		return
	end
	self.alpha = value
	local floors = self.partFloors
	local each = self.partAlpha
	for i, p in self.parts do
		p.Transparency = math.max(value, self.specs[i].alpha or 0, if floors then floors[i] or 0 else 0, if each then each[i] or 0 else 0)
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.15, value)
	end
end

function Construct:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - (self.glow or -1)) < 0.03 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(spec.glowTo or CORE, g)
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

-- Law 11 at part level: each part is tested at its own column, no lower than the floor (B7: WarningFactor ignores
-- points more than 3 studs under the warning floor, so a slab sunk into the floor must be tested at the floor).
local function law11Construct(c, floorY)
	local floors = c.partFloors or {}
	local any = false
	for i, p in c.parts do
		local pos = p.Position
		if floorY then
			pos = Vector3.new(pos.X, math.max(pos.Y, floorY + 0.5), pos.Z)
		end
		local f = 1 - warningOpacity(pos)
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

-- Law 11 for a pooled mesh standing on the floor at `base` (its column is tested at the floor and at mid height).
local function law11At(base, height)
	local k = warningOpacity(base + UP * 0.5)
	if height and height > 4 then
		k = math.min(k, warningOpacity(base + UP * math.min(3.5, height * 0.5)))
	end
	return k
end

-- ── Construct recipes ─────────────────────────────────────────────────────────────────────────────
-- Law 11 for a flat disc or crack centred at c with radius r (centre and eight rim points).
local function lawDisc(c, r)
	local pts = { c }
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(pts, c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
	end
	local k = 1
	for _, p in pts do
		k = math.min(k, warningOpacity(p + UP * 0.5))
	end
	return k
end

-- Law 11 over a long or wide shape: the lowest opacity of its sample points, each tested at the floor (B7).
local function lawMin(points, floorY)
	local k = 1
	for _, p in points do
		k = math.min(k, warningOpacity(Vector3.new(p.X, if floorY then math.max(floorY + 0.5, math.min(p.Y, floorY + 3)) else p.Y, p.Z)))
	end
	return k
end

local CYL, WEDGE = Enum.PartType.Cylinder, Enum.PartType.Wedge
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local Z90 = CFrame.Angles(0, 0, math.pi / 2)

-- The paragon emblem: a diamond 1 stud across at k = 1 (navy plate, gold rim, three fill bars that light red as the
-- emblem fills, a white-hot heart for the flare). Faces -Z.
local EMBLEM = {}
do
	local q = CFrame.Angles(0, 0, math.pi / 4)
	table.insert(EMBLEM, { name = "Plate", size = Vector3.new(0.72, 0.72, 0.1), cf = q, color = NAVY, material = PLASTIC })
	local e = 0.5
	for i, c in { Vector3.new(0, e, 0), Vector3.new(e, 0, 0), Vector3.new(0, -e, 0), Vector3.new(-e, 0, 0) } do
		-- Rim bars along the four edges of the rotated square.
		local mid = (c + ({ Vector3.new(e, 0, 0), Vector3.new(0, -e, 0), Vector3.new(-e, 0, 0), Vector3.new(0, e, 0) })[i]) * 0.5
		local angle = ({ -45, 45, -45, 45 })[i]
		table.insert(EMBLEM, { name = "Rim" .. i, size = Vector3.new(0.72, 0.09, 0.16), cf = CFrame.new(mid + Vector3.new(0, 0, -0.02)) * CFrame.Angles(0, 0, rad(angle)), color = GOLD, material = NEON, glow = true, glowTo = CORE })
	end
	for i, y in { -0.2, 0, 0.2 } do
		local w = 2 * (0.5 - math.abs(y)) * 0.62
		table.insert(EMBLEM, { name = "Fill" .. i, size = Vector3.new(w, 0.13, 0.12), cf = CFrame.new(0, y, -0.04), color = NAVY, material = NEON })
	end
	table.insert(EMBLEM, { name = "Heart", size = Vector3.new(0.18, 0.18, 0.08), cf = CFrame.new(0, 0, -0.1) * q, color = CORE, material = NEON, alpha = 0 })
end
for _, spec in EMBLEM do
	spec.kit = false -- pieces under 1.5 studs at the emblem's 1.6 scale stay plain parts
end
local EMBLEM_FILL = { 6, 7, 8 }
local EMBLEM_HEART = 9

-- The floor chunk (R): 20 x 3.4 x 20 at k = 1, a studded slab ripped from the floor. Top plate in the floor colour
-- shaded toward navy (it reads as floor), body in deep primary blue with gold rim bars (the palette hero) and a red-hot
-- torn underside. Specs are built per cast (the top plate takes the sampled floor colour).
local function chunkSpecs(top)
	local specs = {
		-- Retrofit: body and top are solid blocks carrying the F4 StudTile texture (studs as texture, owner 8 Dec; the
		-- top at the old 5-stud pitch, which replaces the 16 cylinder studs: those draw nothing now).
		{ name = "Body", size = Vector3.new(20, 3.0, 20), cf = CFrame.new(0, -0.3, 0), color = BLUE_DEEP, material = PLASTIC, kit = false, studs = 8, studColor = BLUE_DEEP:Lerp(NAVY, 0.35) },
		{ name = "Top", size = Vector3.new(19.6, 0.5, 19.6), cf = CFrame.new(0, 1.35, 0), color = top, material = PLASTIC, kit = false, studs = 20, studColor = top },
		{ name = "Underside", size = Vector3.new(18.4, 0.4, 18.4), cf = CFrame.new(0, -1.95, 0), color = RED_HOT, material = NEON, glow = true, glowTo = CORE },
	}
	for i, e in { { 0, 10 }, { 0, -10 }, { 10, 0 }, { -10, 0 } } do
		local alongX = e[1] == 0
		table.insert(specs, { name = "Rim" .. i, size = if alongX then Vector3.new(20.4, 0.7, 0.7) else Vector3.new(0.7, 0.7, 20.4), cf = CFrame.new(e[1], 1.2, e[2]), color = GOLD, material = NEON, glow = true, glowTo = GOLD_LIGHT })
	end
	-- 4 x 4 studs on the top plate.
	for ix = 0, 3 do
		for iz = 0, 3 do
			table.insert(specs, { name = "Stud", shape = CYL, size = Vector3.new(0.6, 2.4, 2.4), cf = CFrame.new(-7.5 + ix * 5, 1.9, -7.5 + iz * 5) * Z90, color = top:Lerp(BLUE_DEEP, 0.35), material = PLASTIC, kit = "none" })
		end
	end
	-- Torn rock hanging under the slab (navy wedges).
	for i = 1, 6 do
		local a = i * math.pi / 3 + 0.4
		local r = 4 + 3.5 * hash(i * 2.7)
		table.insert(specs, { name = "Root" .. i, shape = WEDGE, size = Vector3.new(2.6, 3.2 + 2 * hash(i), 2.6), cf = CFrame.new(math.cos(a) * r, -3.6, math.sin(a) * r) * CFrame.Angles(math.pi, a, 0), color = NAVY:Lerp(BLUE_DEEP, 0.3), material = PLASTIC, kit = "BoulderAngular" })
	end
	return specs
end

-- The cape of water (Q): three hanging panels with lit edges, hinged at the top edge. 1 stud long at k = 1.
local function capeSpecs()
	local specs = {}
	for i, a in { -16, 0, 16 } do
		local cf = CFrame.Angles(0, 0, rad(a)) * CFrame.new(0, -0.5, 0)
		table.insert(specs, { name = "Water" .. i, size = Vector3.new(0.55, 1, 0.05), cf = cf, color = BLUE, material = PLASTIC, alpha = 0.3 })
		table.insert(specs, { name = "Edge" .. i, size = Vector3.new(0.08, 1, 0.07), cf = cf * CFrame.new(0.27 * (if i == 2 then 0 else (i - 2)), 0, 0), color = ICE, material = NEON })
	end
	return specs
end

-- ── The paragon emblem (hook) ───────────────────────────────────────────────────────────────────
-- Fills one third per E, F, R or Q (server state abilityKit.hook.wind): before = the stacks this cast started with,
-- count = after its gain, spent = this cast fired charged. During the wind-up it shows `before`; at release it steps to
-- `count` (a gain lights one more bar) or, when spent, flares white-gold, bursts a gold ring and empties.
local function emblemLayer(st)
	local wind = st.wind
	if type(wind) ~= "table" or st.slot == "M1" then
		return
	end
	local need = math.max(1, wind.need or 3)
	local before = math.clamp(wind.before or 0, 0, need)
	local after = math.clamp(wind.count or before, 0, need)
	-- The avatar is seen from behind by its own follow camera, so a manual cast also wears the emblem on its back (a
	-- cape-clasp copy facing the camera); the loon shows its chest as it circles.
	local sites = { chestFrame }
	if st.kind ~= "pet" then
		table.insert(sites, function(cast)
			local f, k = backFrame(cast)
			return f and f * CFrame.new(0, -0.35, 0) * CFrame.Angles(0, math.pi, 0), k
		end)
	end
	for site, frameOf in sites do
		local em = construct(st, EMBLEM, 1.6, "S44Emblem")
		em:SetAlpha(1)
		local flared = site > 1
		addLayer(st, function(t)
			local frame, k = frameOf(st)
			if not frame then
				em:SetAlpha(1)
				return t < st.tailUntil
			end
			em:SetScale((if st.kind == "pet" then 1.5 else 1.15) * (k or 1) * (1 + 0.35 * envelope(t, st.releaseAt - 0.05, st.releaseAt + 0.35, 0.05, 0.3)))
			em:PivotTo(frame) -- the diamond's -Z faces out of the chest (the chest frame's -Z)
			local shown = if t < st.releaseAt then before else (if st.charged then 0 else after)
			local pulse = 0.5 + 0.5 * math.sin(t * 14)
			for i, index in EMBLEM_FILL do
				local p = em.parts[index]
				if i <= shown then
					p.Color = RED:Lerp(RED_HOT, if shown >= need then pulse * 0.6 else 0)
				elseif st.charged and t < st.releaseAt then
					p.Color = GOLD:Lerp(CORE, pulse * 0.5) -- full: the bars burn gold through the wind-up
				else
					p.Color = NAVY:Lerp(BLUE_DEEP, 0.4)
				end
			end
			local flare = if st.charged then envelope(t, st.releaseAt - 0.08, st.releaseAt + 0.45, 0.06, 0.35) else 0.4 * envelope(t, st.releaseAt - 0.02, st.releaseAt + 0.25, 0.04, 0.2)
			em:SetGlow(flare)
			em.partAlpha = em.partAlpha or {}
			em.partAlpha[EMBLEM_HEART] = 1 - flare
			local out = window(t, st.tailUntil - 0.35, st.tailUntil)
			em:SetAlpha(out)
			law11Construct(em, floorBelow(frame.Position).Y)
			if st.charged and not flared and t >= st.releaseAt - 0.04 then
				flared = true
				cue("EmblemFlare", st, frame.Position)
				burst(st, "Energy", "RingPulse", { at = CFrame.new(frame.Position), size = 9, lifetime = 0.45, color = GOLDTINT })
				burst(st, "Energy", "Starburst", { at = cameraFacing(frame.Position), size = 7, lifetime = 0.4, color = GOLDTINT })
			end
			stamp(st, "emblem", (1 - out) * (shown / need + flare))
			return t < st.tailUntil
		end)
	end
end

-- A gold ring at the source on a charged cast (the second charged tell, beside the gold outlines and the flare).
local function chargedRing(st, at, radius)
	if not st.charged then
		return
	end
	local ring = mesh(st, "RingTorus", { material = NEON, color = GOLD, outline = true, outlineColor = NAVY, size = Vector3.new(1, 0.1, 1) * 4 })
	local t0 = st.releaseAt
	addLayer(st, function(t)
		if not ring then
			return false
		end
		if t < t0 then
			hide(ring)
			return true
		end
		local k = window(t, t0, t0 + 0.5)
		local r = 2 + radius * easeOut(k, 2.2)
		ring:SetSize(Vector3.new(2 * r, 0.8 * (1 - 0.6 * k), 2 * r))
		ring:PivotTo(CFrame.new(at + UP * 0.4))
		ring:SetTransparency(fadeTo(k ^ 1.5, warningOpacity(at)))
		stamp(st, "chargedRing", r * (1 - k))
		if k >= 1 then
			free(st, ring)
			return false
		end
		return true
	end)
end

-- ── Shared move pieces ─────────────────────────────────────────────────────────────────────────────
local Moves = {}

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

-- A comic-book impact star standing on the floor at `at`: red star with a navy (charged: gold) outline, a gold rim
-- star behind it and a white-hot core star in front, turned to the camera; the shared Starburst and ImpactFlash bakes
-- and a navy haze behind. Height `h` (the star's top above the floor). Starts at t0, lasts `life`.
local function impactStar(st, at, h, t0, life, opts)
	opts = opts or {}
	local star = mesh(st, "StarBurst", { material = NEON, color = opts.color or RED, outline = true, outlineColor = rim(st), size = Vector3.new(h, h * 0.935, h * 0.2) })
	local back = mesh(st, "StarBurst", { material = NEON, color = GOLD, outline = false, size = Vector3.new(h, h, h * 0.2) })
	local core = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.new(h, h, h * 0.2) * 0.5 })
	local haze = if st.quality == "Full" and not opts.noHaze then mesh(st, "SphereShell", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.55, size = Vector3.one * h * 0.8 }) else nil
	local fired = false
	life = life or 0.4
	return function(t)
		if t < t0 then
			hide(star)
			hide(back)
			hide(core)
			hide(haze)
			return true
		end
		if not fired then
			fired = true
			cue(opts.cue or "Star", st, at)
			burst(st, "Energy", "Starburst", { at = cameraFacing(at + UP * h * 0.5), size = h * 1.3, lifetime = 0.4, color = if st.charged then GOLDTINT else TINT })
			if st.quality == "Full" then
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(at + UP * h * 0.45), size = h * 1.1, lifetime = 0.3, color = TINT })
			end
		end
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + 0.06), 2)
		local s = (0.35 + 0.65 * grow) * (1 + 0.12 * k)
		local centre = at + UP * ((opts.lift or 0) + h * 0.5 * s)
		local face = cameraUpright(centre) * CFrame.Angles(0, 0, t * 1.5) -- -Z (the dome) faces the camera
		local law = law11At(at, h + (opts.lift or 0))
		if star then
			star:SetSize(Vector3.new(h, h * 0.935, h * 0.2) * s)
			star:PivotTo(face)
			star:SetTransparency(fadeTo(clamp01(k ^ 1.6), law))
		end
		if back then
			back:SetSize(Vector3.new(h, h, h * 0.2) * s * 1.12)
			back:PivotTo(face * CFrame.new(0, 0, h * 0.06) * CFrame.Angles(0, 0, 0.3))
			back:SetTransparency(fadeTo(clamp01(0.15 + k ^ 1.3), law))
		end
		if core then
			core:SetSize(Vector3.new(h, h, h * 0.2) * s * 0.7)
			core:PivotTo(face * CFrame.new(0, 0, -h * 0.05))
			core:SetTransparency(fadeTo(clamp01(k * 1.6), law))
		end
		if haze then
			haze:SetSize(Vector3.one * h * (0.8 + 0.4 * k))
			haze:PivotTo(CFrame.new(centre) * CFrame.new(0, 0, 0))
			haze:SetTransparency(fadeTo(0.55 + 0.45 * k, law))
		end
		stamp(st, opts.name or "impactStar", h * s * (1 - k))
		if k >= 1 then
			free(st, star)
			free(st, back)
			free(st, core)
			free(st, haze)
			return false
		end
		return true
	end
end

-- A flying energy fist from `from()` to `to` over [t0, t1]: red FistGiant (knuckles -Z) with a white streak sheaf
-- and a punch ring travelling with it.
local function flyingFist(st, fromFn, to, t0, t1, size)
	local fist = mesh(st, "FistGiant", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(0.80, 0.49, 1) * size })
	local streak = mesh(st, "StreakSheaf", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.34, 0.18, 1) * size * 2.2 })
	local ring = mesh(st, "RingTorus", { material = NEON, color = CORE, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.1, 1) * size })
	local from
	return function(t)
		if t < t0 - 0.06 then
			from = fromFn()
			hide(fist)
			hide(streak)
			hide(ring)
			return true
		end
		from = from or fromFn()
		local k = window(t, t0, t1)
		local dir = to - from
		local unit = if dir.Magnitude > 1e-3 then dir.Unit else st.direction
		local pos = from:Lerp(to, easeIn(k, 1.4))
		local look = CFrame.lookAt(pos, pos + unit)
		local gone = window(t, t1, t1 + 0.08)
		local law = law11At(Vector3.new(pos.X, floorBelow(pos).Y, pos.Z), 1)
		if fist then
			fist:PivotTo(look * CFrame.new(0, 0, size * 0.5))
			fist:SetTransparency(fadeTo(gone, law))
		end
		if streak then
			streak:PivotTo(look * CFrame.new(0, 0, size * 1.2))
			streak:SetTransparency(fadeTo(clamp01(0.2 + gone), law))
		end
		if ring then
			local r = size * (0.9 + 1.4 * k)
			ring:SetSize(Vector3.new(r, 0.12 * r, r))
			ring:PivotTo(look * CFrame.new(0, 0, size * 0.3) * CFrame.Angles(math.pi / 2, 0, 0))
			ring:SetTransparency(fadeTo(clamp01(0.1 + 0.9 * gone), law))
		end
		stamp(st, "fist", size * (1 - gone))
		if gone >= 1 then
			free(st, fist)
			free(st, streak)
			free(st, ring)
			return false
		end
		return true
	end
end

-- A flat ground ring expanding from r0 to r1 over [t0, t1].
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "ShockDisc", { material = NEON, color = color or BLUE, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.065, 1) * 2 * r0 })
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
		h:SetSize(Vector3.new(2 * r, (thick or 0.5) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.2))
		h:SetTransparency(fadeTo(math.clamp(k ^ 1.6, 0, 1), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── M1 · One-two ─────────────────────────────────────────────────────────────────────────────────
-- Beat 1 (jab, L-S lane): a red energy fist 4 long flies from the right hand down the lane inside a punch ring and
-- bursts in a comic impact star 10 tall at the far stretch. Beat 2 (cross, F-S fan): the left fist hooks across the
-- front behind a flat red crescent and three stars 9-10 tall land across the fan. Beat 3 (finisher, D-S on the
-- target): the uppercut, a giant red fist 12 long erupts knuckles-up from the floor under the target on a red forearm
-- with a gold cuff, a star 14 tall bursts over it and the target is launched 15 studs (server verb).
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local landT = st.contactAt
	if beat == 1 then
		local len = fp.length or 26
		local at = floorBelow(origin + dir * math.min(len * 0.62, 17))
		addLayer(st, flyingFist(st, function()
			return handPoint(st, 1)
		end, at + UP * 4.5, st.releaseAt, landT, 4))
		addLayer(st, impactStar(st, at, 11, landT, 0.36))
		-- The punch's air wake down the lane: a cone of rings from the hand to the star, 12 across at its mouth.
		local wake = mesh(st, "ConeRings", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.8, 1) * 6 })
		addLayer(st, function(t)
			if not wake then
				return false
			end
			if t < landT - 0.02 then
				hide(wake)
				return true
			end
			local k = window(t, landT - 0.02, landT + 0.3)
			local from = handPoint(st, 1)
			local tip = at + UP * 4.5
			local length = math.max(1, (tip - from).Magnitude)
			wake:SetSize(Vector3.new(19 * (0.6 + 0.4 * k), length, 19 * (0.6 + 0.4 * k)))
			wake:PivotTo(alongY(from, tip)) -- apex at the hand, the rings opening toward the star
			wake:SetTransparency(fadeTo(clamp01(0.15 + k ^ 1.3), law11At(floorBelow(from:Lerp(tip, 0.5)), 4)))
			stamp(st, "punchWake", length * (1 - k))
			if k >= 1 then
				free(st, wake)
				return false
			end
			return true
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			pose(motion, "spine", rot(0, -14, 0), load)
			pose(motion, "spine", rot(-6, 18, 0), strike)
			pose(motion, "wingR", rot(-30, 0, 40), load) -- the right wing cocks back
			pose(motion, "wingR", rot(40, 0, 10), strike) -- and jabs forward
			pose(motion, "head", rot(-10, 10, 0), strike)
			lift(motion, CFrame.new(0, 0, -0.8), strike)
		end
		return
	end
	if beat == 2 then
		local r = fp.radius or 25
		local half = math.rad((fp.angle or 120) * 0.5)
		-- The hook: a flat crescent swept from right to left across the fan at r 14, 4 studs up.
		local slash = mesh(st, "CrescentThick", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.07, 0.4358) * 26 })
		local slashCore = mesh(st, "CrescentThick", { material = NEON, color = CORE, outline = false, size = Vector3.new(1, 0.07, 0.4358) * 20 })
		addLayer(st, flyingFist(st, function()
			return handPoint(st, -1)
		end, floorBelow(origin + dir * 13) + UP * 4.5, st.releaseAt, landT, 4))
		addLayer(st, function(t)
			if t < st.releaseAt then
				hide(slash)
				hide(slashCore)
				return true
			end
			local k = window(t, st.releaseAt, landT + 0.3)
			local swing = easeOut(window(t, st.releaseAt, landT + 0.05), 2)
			local yaw = (-0.5 + swing) * 1.1 -- sweeps right to left
			local centre = floorBelow(origin) + UP * 4
			local f = CFrame.lookAt(centre, centre + dir) * CFrame.Angles(0, yaw, 0)
			local law = lawMin({ origin + dir * 6, origin + dir * 13, origin + dir * 13 + right * 10, origin + dir * 13 - right * 10 }, origin.Y)
			for i, m in { slash, slashCore } do
				if m then
					local s = (if i == 1 then 26 else 20) * (0.7 + 0.3 * swing)
					m:SetSize(Vector3.new(1, 0.07, 0.4358) * s)
					m:PivotTo(f * CFrame.new(0, 0, -s * 0.05))
					m:SetTransparency(fadeTo(clamp01(k ^ 1.4 + (if i == 2 then 0.15 else 0)), law))
				end
			end
			stamp(st, "hookSlash", 26 * (1 - k))
			return k < 1
		end)
		for i, a in { 0.8, 0, -0.8 } do
			local p = floorBelow(origin + (dir * math.cos(a * half) + right * math.sin(a * half)) * (r * 0.6))
			addLayer(st, impactStar(st, p, if i == 2 then 10 else 9, landT + (i - 1) * 0.03, 0.34, { noHaze = i ~= 2 }))
		end
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			pose(motion, "spine", rot(0, 16, 0), load)
			pose(motion, "spine", rot(-4, -24, 0), strike)
			pose(motion, "wingL", rot(-30, 0, -40), load)
			pose(motion, "wingL", rot(30, -30, -15), strike) -- the left wing hooks across
			pose(motion, "head", rot(0, -14, 0), strike)
			pose(motion, "tail", rot(0, 20, 0), strike)
		end
		return
	end
	-- Finisher: the uppercut.
	local target = floorBelow(origin)
	local fistLen = 12
	local fist = mesh(st, "FistGiant", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(0.80, 0.49, 1) * fistLen })
	local fistCore = mesh(st, "FistGiant", { material = NEON, color = RED_HOT, outline = false, size = Vector3.new(0.80, 0.49, 1) * fistLen * 0.7 })
	local arm = mesh(st, "BeamCylinder", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(3.4, 4, 3.4) })
	local armCore = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(1.4, 4, 1.4) })
	local cuff = mesh(st, "RingTorus", { material = NEON, color = GOLD, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.1, 1) * 4.6 })
	local crack = mesh(st, "CrackPlane", { material = NEON, color = RED_HOT, outline = false, size = Vector3.new(1, 0.969, 0.015) * 18 })
	addLayer(st, groundRing(st, target, 3, (fp.radius or 14.4), landT, landT + 0.4, GOLD, 0.6))
	addLayer(st, impactStar(st, target + dir * 0.5, 14, landT + 0.02, 0.45, { name = "uppercutStar", cue = "UppercutStar", lift = 9 })) -- the star bursts over the knuckles
	chargedRing(st, target, 8)
	local fired = false
	addLayer(st, function(t)
		local rise = easeOut(window(t, landT - 0.04, landT + 0.06), 2.4)
		if t < landT - 0.04 then
			hide(fist)
			hide(fistCore)
			hide(crack)
			hide(arm)
			hide(armCore)
			hide(cuff)
			return true
		end
		if not fired then
			fired = true
			cue("Uppercut", st, target)
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(target), size = 12, lifetime = 0.8, color = TINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(target + UP * 3), size = 14, lifetime = 0.45, color = TINT })
		end
		local wrist = target + UP * (-fistLen + (fistLen + 1.5) * rise) -- the wrist rides up to 1.5 above the floor
		local up = CFrame.lookAt(wrist, wrist + UP, dir) -- knuckles (-Z) up
		local law = law11At(target, 14)
		local out = window(t, landT + 0.25, landT + 0.5)
		if fist then
			fist:PivotTo(up * CFrame.new(0, 0, 0))
			fist:SetTransparency(fadeTo(out, law))
		end
		if fistCore then
			fistCore:PivotTo(up * CFrame.new(0, 0, -fistLen * 0.1))
			fistCore:SetTransparency(fadeTo(clamp01(0.2 + out), law))
		end
		local armLen = math.max(0.2, wrist.Y - target.Y + 0.6)
		local armBase = Vector3.new(wrist.X, target.Y - 0.3, wrist.Z)
		if arm then
			arm:SetSize(Vector3.new(3.4, armLen, 3.4))
			arm:PivotTo(CFrame.new(armBase))
			arm:SetTransparency(fadeTo(out, law))
		end
		if armCore then
			armCore:SetSize(Vector3.new(1.4, armLen * 1.01, 1.4))
			armCore:PivotTo(CFrame.new(armBase))
			armCore:SetTransparency(fadeTo(out, law))
		end
		if cuff then
			cuff:SetSize(Vector3.new(4.6, 0.7, 4.6))
			cuff:PivotTo(CFrame.new(wrist - UP * 0.4))
			cuff:SetTransparency(fadeTo(if wrist.Y > target.Y + 0.2 then out else 1, law))
		end
		if crack then
			crack:PivotTo(CFrame.new(target + UP * 0.12) * CFrame.Angles(-math.pi / 2, t * 0.2, 0))
			crack:SetTransparency(fadeTo(clamp01(0.1 + window(t, landT + 0.1, st.tailUntil)), lawDisc(target, 9)))
		end
		stamp(st, "uppercutFist", (wrist.Y - target.Y + fistLen) * (1 - out))
		if t > st.tailUntil then
			free(st, fist)
			free(st, fistCore)
			free(st, crack)
			free(st, arm)
			free(st, armCore)
			free(st, cuff)
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		-- The loon rears up: it drops low over the wind-up, then the whole body climbs nose-up with both wings thrown up.
		lift(motion, CFrame.new(0, -0.6, 0) * rot(-12, 0, 0), load)
		lift(motion, CFrame.new(0, 1.6, 0) * rot(34, 0, 0), strike)
		wings(motion, -20, load, 20)
		wings(motion, 70, strike, -20)
		pose(motion, "head", rot(28, 0, 0), strike)
		pose(motion, "tail", rot(-30, 0, 0), strike)
		pose(motion, "spine", rot(0, 0, 0), recover)
	end
end

-- ── E · Heat vision ──────────────────────────────────────────────────────────────────────────────
-- Anticipation: the eyes swell white-red (charge orbs on both eyes), the head draws back, wings spread. Release: two
-- red beams with white cores and a navy haze leave the eyes (re-read every frame) and their contact points sweep the
-- lane near to far on the server's sweep clock (part 1), each dragging a white-hot groove along the floor while a red
-- front bar spans the whole lane width. Part 2 follows 0.3 s later: the grooves erupt near to far in two lines of
-- magma columns, 20 tall near rising to 28 at the far end (the E hero), each with the HeatErupt bake, embers and soot.
-- Tail: the columns subside into the scorched grooves (the ground mark).
function Moves.E(st)
	emblemLayer(st)
	local p1 = st.parts[1] or { index = 1, at = st.contactAt }
	local p2 = st.parts[2] or { index = 2, at = st.contactAt + 0.3 }
	local lane1 = partFootprint(st, p1) or st.footprint or {}
	local lane2 = partFootprint(st, p2) or lane1
	local origin = typeof(lane1.origin) == "Vector3" and lane1.origin or (st.origin or Vector3.zero)
	local dir = typeof(lane1.direction) == "Vector3" and unitFlat(lane1.direction, st.direction) or st.direction
	local right = rightOf(dir)
	local L = lane1.length or 95
	local W = lane1.width or 26
	local sweep1 = (lane1.sweep and lane1.sweep.duration) or 0.6
	local sweep2 = (lane2.sweep and lane2.sweep.duration) or 0.6
	local floorY = floorBelow(origin).Y
	local SIDE = W * 0.3 -- the two lines stand well apart, beside the camera's view down the lane (no bullseye read)
	local function pointAt(d, side)
		local p = origin + dir * d + right * side
		return Vector3.new(p.X, floorY, p.Z)
	end
	chargedRing(st, origin, 10)

	-- Anticipation: charge orbs on the eyes and two red pin-points that grow.
	local eyeOrbs = {}
	for i = 1, 2 do
		eyeOrbs[i] = mesh(st, "SphereShell", { material = NEON, color = RED_HOT, outline = false, size = Vector3.one * 0.3 })
	end
	local orbFired = false
	addLayer(st, function(t)
		local a, b = eyePoints(st)
		local grow = window(t, st.windupAt, st.releaseAt)
		local on = envelope(t, st.windupAt, p1.at + sweep1 + 0.1, 0.1, 0.12)
		if not orbFired and t >= st.windupAt + 0.05 then
			orbFired = true
			for _, e in { a, b } do
				burst(st, "Energy", "ChargeOrb", { at = function()
					local x, y = eyePoints(st)
					return CFrame.new(if e == a then x else y)
				end, size = 3, loopFor = math.max(0.2, st.releaseAt - t), color = TINT })
			end
		end
		for i, m in eyeOrbs do
			if m then
				local s = 0.3 + 1.1 * grow + 0.3 * math.sin(t * 40) * grow
				m:SetSize(Vector3.one * s)
				m:PivotTo(CFrame.new(if i == 1 then a else b))
				m:SetColor(RED_HOT:Lerp(CORE, grow))
				m:SetTransparency(fadeTo(1 - on, lawMin({ if i == 1 then a else b }, floorY)))
			end
		end
		stamp(st, "eyeCharge", grow * on)
		return t < p1.at + sweep1 + 0.15
	end)

	-- The beams: two each (red with navy outline/haze, white core), eyes -> the sweep point on the floor.
	local beams = {}
	for i, side in { -SIDE, SIDE } do
		beams[i] = {
			side = side,
			haze = if st.quality == "Full" then mesh(st, "BeamCylinder", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.6, size = Vector3.new(2.6, 10, 2.6) }) else nil,
			body = mesh(st, "BeamCylinder", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(1.5, 10, 1.5) }),
			core = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.6, 10, 0.6) }),
			a0 = attachment(st),
			a1 = attachment(st),
		}
	end
	local beamStart = st.releaseAt
	local beamEnd = math.max(p1.at + sweep1 + 0.08, p2.at + sweep2 + 0.12)
	local stripsOn = false
	addLayer(st, function(t)
		local a, b = eyePoints(st)
		if t < beamStart then
			for _, bm in beams do
				hide(bm.haze)
				hide(bm.body)
				hide(bm.core)
			end
			return true
		end
		local k = window(t, p1.at, p1.at + sweep1) -- the server's sweep clock
		local fire = easeOut(window(t, beamStart, beamStart + 0.06), 2)
		local out = window(t, beamEnd - 0.06, beamEnd + 0.1)
		local d = 3 + (L - 3) * k
		for i, bm in beams do
			local eye = if i == 1 then a else b
			local hit = pointAt(d, bm.side * (0.4 + 0.6 * k)) + UP * 0.3
			local len = math.max(0.5, (hit - eye).Magnitude * fire)
			local f = alongY(eye, hit)
			local law = lawMin({ eye, eye:Lerp(hit, 0.5), hit }, floorY)
			if bm.haze then
				bm.haze:SetSize(Vector3.new(3, len, 3))
				bm.haze:PivotTo(f)
				bm.haze:SetTransparency(fadeTo(clamp01(0.6 + 0.4 * out), law))
			end
			if bm.body then
				bm.body:SetSize(Vector3.new(1.6, len, 1.6))
				bm.body:PivotTo(f)
				bm.body:Spin(9)
				bm.body:SetTransparency(fadeTo(out, law))
			end
			if bm.core then
				bm.core:SetSize(Vector3.new(0.65, len * 1.0, 0.65))
				bm.core:PivotTo(f)
				bm.core:SetTransparency(fadeTo(out, law))
			end
			bm.a0.WorldPosition = eye
			bm.a1.WorldPosition = hit
		end
		if not stripsOn then
			stripsOn = true
			cue("HeatBeams", st, origin)
			for _, bm in beams do
				beam(st, "Energy", "BeamStrip", bm.a0, bm.a1, { width = 2.4, textureSpeed = 3, duration = beamEnd - t + 0.05, color = TINT })
				burst(st, "Energy", "MuzzleFlare", { at = bm.a0, size = 4, lifetime = 0.35, color = TINT })
				burst(st, "Energy", "SparkShower", { at = bm.a1, size = 7, loopFor = beamEnd - t, color = TINT })
			end
		end
		stamp(st, "heatBeams", L * k * (1 - out))
		if t > beamEnd + 0.12 then
			for _, bm in beams do
				free(st, bm.haze)
				free(st, bm.body)
				free(st, bm.core)
			end
			return false
		end
		return true
	end)

	-- The grooves and the front bar: plain parts (one construct), drawn behind the contact points.
	local grooveSpecs = {}
	for i = 1, 2 do
		table.insert(grooveSpecs, { name = "Scorch" .. i, size = Vector3.new(4.4, 0.12, 1), cf = CFrame.identity, color = NAVY, material = PLASTIC, alpha = 0.25, kit = false })
		table.insert(grooveSpecs, { name = "Groove" .. i, size = Vector3.new(3.2, 0.2, 1), cf = CFrame.identity, color = RED_HOT, material = NEON, kit = false })
		table.insert(grooveSpecs, { name = "GrooveCore" .. i, size = Vector3.new(1.4, 0.24, 1), cf = CFrame.identity, color = CORE, material = NEON, kit = false })
	end
	table.insert(grooveSpecs, { name = "Front", size = Vector3.new(1, 0.3, 1.8), cf = CFrame.identity, color = RED, material = NEON, kit = false })
	local grooves = construct(st, grooveSpecs, 1, "S44Grooves")
	grooves:SetAlpha(1)
	addLayer(st, function(t)
		if t < p1.at then
			grooves:SetAlpha(1)
			return true
		end
		local k = window(t, p1.at, p1.at + sweep1)
		local d = 3 + (L - 3) * k
		local cool = window(t, p2.at + sweep2, st.tailUntil)
		local frames, sizes = {}, {}
		for i, side in { -SIDE, SIDE } do
			local a, b = pointAt(3, side), pointAt(d, side * (0.4 + 0.6 * k))
			local mid = (a + b) * 0.5
			local len = math.max(0.5, (b - a).Magnitude)
			local f = CFrame.lookAt(mid, mid + (b - a).Unit)
			local base = (i - 1) * 3
			frames[base + 1], sizes[base + 1] = f * CFrame.new(0, 0.06, 0), Vector3.new(4.4, 0.12, len)
			frames[base + 2], sizes[base + 2] = f * CFrame.new(0, 0.1, 0), Vector3.new(3.2, 0.2, len)
			frames[base + 3], sizes[base + 3] = f * CFrame.new(0, 0.14, 0), Vector3.new(1.4, 0.24, len)
		end
		local front = pointAt(d, 0)
		local frontOn = envelope(t, p1.at, p1.at + sweep1 + 0.05, 0.02, 0.06)
		frames[7], sizes[7] = CFrame.lookAt(front + UP * 0.15, front + UP * 0.15 + dir), Vector3.new(W * 0.98, 0.3, 1.8)
		grooves:PlaceEach(frames, sizes)
		grooves.partAlpha = { 0.25 + 0.6 * cool, cool * 0.7, clamp01(cool * 1.4), 0.25 + 0.6 * cool, cool * 0.7, clamp01(cool * 1.4), 1 - frontOn }
		grooves:SetAlpha(window(t, st.tailUntil - 0.25, st.tailUntil))
		for i, p in grooves.parts do
			if i == 2 or i == 5 then
				p.Color = RED_HOT:Lerp(RED, cool)
			end
		end
		law11Construct(grooves, floorY)
		stamp(st, "grooves", d * (1 - cool))
		return t < st.tailUntil
	end)

	-- The eruption: two lines of magma columns, near to far on part 2's sweep clock.
	local count = if st.quality == "Full" then 14 else 6
	local columns = 0
	for line, side in { -SIDE, SIDE } do
		for i = 0, count - 1 do
			local d = 4 + (L - 8) * (i / (count - 1))
			local at = pointAt(d, side)
			local t0 = p2.at + sweep2 * clamp01((d - 0) / L)
			local H = 20 + 8 * (d / L)
			local col = mesh(st, "PillarColumn", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(0.48, 1, 0.48) * 6 })
			local core = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.48, 1, 0.48) * 3 })
			local haze = if st.quality == "Full" and i % 3 == line % 3 then mesh(st, "PillarColumn", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.6, size = Vector3.new(0.48, 1, 0.48) * 9 }) else nil
			columns += 1
			local fired = false
			local spin = (hash(i * 3.3 + line) - 0.5) * 6
			addLayer(st, function(t)
				if t < t0 then
					hide(col)
					hide(core)
					hide(haze)
					return true
				end
				if not fired then
					fired = true
					if i % 3 == 0 then
						cue("Erupt", st, at)
					end
					if d >= 12 and (st.quality == "Full" or i % 2 == 0) then -- the near columns carry themselves (no camera-filling sprite)
						speciesBurst(st, "HeatErupt", { at = cameraUpright(at), size = H * 1.45, lifetime = 0.9, color = TINT })
					end
					if st.quality == "Full" and i % 3 == 1 then
						burst(st, "Impact", "RubbleSpray", { at = CFrame.new(at), size = 9, lifetime = 0.7, color = TINT })
					end
				end
				local rise = easeOut(window(t, t0, t0 + 0.12), 2.2)
				local fall = window(t, math.max(t0 + 0.32, p2.at + sweep2 + 0.02), st.tailUntil - 0.05)
				local h = math.max(0.3, H * rise * (1 - 0.85 * fall ^ 0.8))
				local w = 14 * (1 - 0.45 * fall)
				local law = law11At(at, h)
				if haze then
					haze:SetSize(Vector3.new(w * 1.6, h * 0.9, w * 1.6) * Vector3.new(0.48, 1, 0.48))
					haze:PivotTo(CFrame.new(at))
					haze:SetTransparency(fadeTo(clamp01(0.6 + 0.4 * fall), law))
				end
				if col then
					col:SetSize(Vector3.new(w * 0.48, h, w * 0.48))
					col:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * spin, 0))
					col:SetColor(RED:Lerp(RED_HOT, envelope(t, t0, t0 + 0.4, 0.05, 0.3)))
					col:SetTransparency(fadeTo(clamp01(fall ^ 1.4), law))
				end
				if core then
					core:SetSize(Vector3.new(w * 0.5, math.max(0.3, h * 0.55), w * 0.5)) -- the white-hot lower half where the floor breaks
					core:PivotTo(CFrame.new(at) * CFrame.Angles(0, -t * spin, 0))
					core:SetTransparency(fadeTo(clamp01(0.05 + fall * 1.3), law))
				end
				stamp(st, "eruption", h * (1 - fall))
				if t >= st.tailUntil then
					free(st, col)
					free(st, core)
					free(st, haze)
					return false
				end
				return true
			end)
		end
	end
	st.columns = columns
	-- The eruption wall: the gap between neighbouring columns of a line erupts as a red wall with a white-hot lower band
	-- the moment the eruption front (part 2, 0.2 s behind the beams) reaches it, so each line reads as one erupting
	-- wall 20 tall (28 at the far end) rising right behind the beams' sweep front (the kit's "erupts in a line").
	local curtainSpecs = {}
	for line = 1, 2 do
		for i = 1, count - 1 do
			table.insert(curtainSpecs, { name = "Curtain" .. line .. "_" .. i, size = Vector3.new(1, 1, 1), cf = CFrame.identity, color = RED, material = NEON, thin = "X" })
			table.insert(curtainSpecs, { name = "CurtainHot" .. line .. "_" .. i, size = Vector3.new(1, 1, 1), cf = CFrame.identity, color = CORE, material = NEON, thin = "X" })
		end
	end
	local curtains = construct(st, curtainSpecs, 1, "S44Curtains")
	curtains:SetAlpha(1)
	addLayer(st, function(t)
		if t < p2.at then
			curtains:SetAlpha(1)
			return true
		end
		local frames, sizes, each = {}, {}, {}
		local fall = window(t, p2.at + sweep2 + 0.1, st.tailUntil - 0.1)
		local n = 0
		for _, side in { -SIDE, SIDE } do
			for i = 0, count - 2 do
				local d0 = 4 + (L - 8) * (i / (count - 1))
				local d1 = 4 + (L - 8) * ((i + 1) / (count - 1))
				local tLate = p2.at + sweep2 * clamp01(d1 / L)
				local rise = easeOut(window(t, tLate, tLate + 0.12), 2)
				local h = math.max(0.2, (20 + 8 * ((d0 + d1) * 0.5 / L)) * rise * (1 - 0.9 * fall))
				local a, b = pointAt(d0, side), pointAt(d1, side)
				local mid = (a + b) * 0.5
				local face = CFrame.lookAt(mid, mid + (b - a).Unit)
				local hot = h * 0.38 * (1 - 0.6 * fall)
				n += 1
				frames[n] = face * CFrame.new(0, h * 0.5, 0)
				sizes[n] = Vector3.new(1.6, h, (b - a).Magnitude)
				each[n] = if rise <= 0 then 1 else 0.08 + 0.6 * fall
				n += 1
				frames[n] = face * CFrame.new(0, hot * 0.5, 0)
				sizes[n] = Vector3.new(1.9, math.max(0.2, hot), (b - a).Magnitude)
				each[n] = if rise <= 0 then 1 else clamp01(0.05 + 0.9 * fall)
			end
		end
		curtains:PlaceEach(frames, sizes)
		curtains.partAlpha = each
		curtains:SetAlpha(window(t, st.tailUntil - 0.15, st.tailUntil))
		law11Construct(curtains, floorY)
		stamp(st, "fireCurtain", 1 - fall)
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local charge = envelope(t, st.windupAt, st.releaseAt + 0.05, 0.2, 0.05)
		local fire = envelope(t, st.releaseAt, p2.at + sweep2, 0.05, 0.25)
		local k = window(t, p1.at, p1.at + sweep1)
		-- Draws the head back and spreads the wings over the charge, then glares down the lane, the head tracking the
		-- beams from near (bill down) to far (level).
		lift(motion, CFrame.new(0, 0.5, 0) * rot(10, 0, 0), charge)
		wings(motion, 55, charge, 10)
		pose(motion, "head", rot(26, 0, 0), charge)
		pose(motion, "head", rot(-26 + 22 * k, 0, 0), fire)
		pose(motion, "spine", rot(-8, 0, 0), fire)
		wings(motion, 30, fire, -25)
		pose(motion, "tail", rot(18, 0, 0), fire)
		lift(motion, CFrame.new(0, 0, 0.6), fire) -- the recoil of the beams
	end
end

-- ── F · Freeze breath ────────────────────────────────────────────────────────────────────────────
-- Anticipation: it inhales, frost motes drawn into the mouth, chest swelling, head back. Release: a white frost wave
-- front 18 tall (the hero) races out over the 140-degree fan on the server's sweep clock, with a primary-blue second
-- crest and a navy shadow front behind it; a fluted breath cone pours from the mouth into it (secondary, translucent);
-- FrostPuff gusts stream along the cone. As the front passes, ice spikes plant across the fan (ground mark) and the
-- server's Freeze shells the enemies (EnemyReaction). Tail: the spikes glint and melt.
function Moves.F(st)
	emblemLayer(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local right = rightOf(dir)
	local R = fp.radius or 32
	local half = math.rad((fp.angle or 140) * 0.5)
	local sweep = (fp.sweep and fp.sweep.duration) or 0.35
	local t0 = st.contactAt
	local floor = floorBelow(origin)
	chargedRing(st, floor, 9)
	-- Inhale: motes into the mouth and a frost ring tightening on it.
	local inhaleRing = mesh(st, "RingTorus", { material = NEON, color = ICE, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.1, 1) * 4 })
	local inhaled = false
	addLayer(st, function(t)
		local m = mouthPoint(st)
		if not inhaled then
			inhaled = true
			burst(st, "Energy", "EnergyMotes", { at = function()
				return CFrame.new(mouthPoint(st))
			end, size = 8, loopFor = math.max(0.2, st.releaseAt - st.windupAt), color = FROSTTINT })
		end
		local k = window(t, st.windupAt, st.releaseAt)
		if inhaleRing then
			local r = 4.5 * (1 - 0.7 * k)
			inhaleRing:SetSize(Vector3.new(r, 0.12 * r, r))
			inhaleRing:PivotTo(CFrame.lookAt(m, m + dir) * CFrame.Angles(math.pi / 2, 0, 0))
			inhaleRing:SetTransparency(fadeTo(if t < st.releaseAt + 0.04 then 0.2 * (1 - k) else 1, lawMin({ m }, floor.Y)))
		end
		stamp(st, "inhale", k)
		if t > st.releaseAt + 0.05 then
			free(st, inhaleRing)
			return false
		end
		return true
	end)
	-- The frost wave fronts (white hero, blue second crest, navy shadow front).
	local fronts = {
		{ m = mesh(st, "WaveFront", { material = NEON, color = FROST, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.29, 0.336) * 20 }), lag = 0, hMul = 1, alpha = 0 },
		{ m = mesh(st, "WaveFront", { material = NEON, color = BLUE, outline = false, size = Vector3.new(1, 0.29, 0.336) * 20 }), lag = 2.6, hMul = 0.82, alpha = 0.05 },
		{ m = if st.quality == "Full" then mesh(st, "WaveFront", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.5, size = Vector3.new(1, 0.29, 0.336) * 20 }) else nil, lag = 5, hMul = 0.7, alpha = 0.5 },
	}
	local cone = mesh(st, "ConeSpeed", { material = PLASTIC, color = FROST, outline = false, transparency = 0.55, size = Vector3.new(0.766, 1, 0.766) * 4 })
	local fired = false
	local puffs = 0
	addLayer(st, function(t)
		if t < st.releaseAt then
			for _, f in fronts do
				hide(f.m)
			end
			hide(cone)
			return true
		end
		if not fired then
			fired = true
			cue("FreezeBreath", st, origin)
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(mouthPoint(st)), size = 9, lifetime = 0.3, color = FROSTTINT })
			for g = 1, if st.quality == "Full" then 5 else 1 do
				local side = (g - 3) * 0.3
				speciesBurst(st, "FrostPuff", { at = CFrame.new(mouthPoint(st) + dir * 3), size = 18, lifetime = 0.5, velocity = (dir + right * side).Unit * 40, color = FROSTTINT })
			end
		end
		local k = window(t, t0, t0 + sweep) -- the server's sweep clock
		local r = math.max(7, R * easeOut(k, 1.4)) -- the gust leaves the mouth at release already 7 out (release burst)
		local out = window(t, t0 + sweep + 0.05, t0 + sweep + 0.45)
		local face = CFrame.lookAt(floor, floor + dir)
		local law = lawMin({ floor + dir * r, floor + (dir * math.cos(half * 0.7) + right * math.sin(half * 0.7)) * r, floor + (dir * math.cos(half * 0.7) - right * math.sin(half * 0.7)) * r, floor + dir * math.min(r, 10) }, floor.Y)
		for _, f in fronts do
			if f.m then
				local rr = math.max(1.5, r - f.lag)
				local h = 18 * f.hMul * (0.45 + 0.55 * easeOut(k, 2))
				-- WaveFront: pivot = curvature centre on the floor, front about 0.436 / 0.336 of its depth ahead of it.
				local depth = rr * 0.336 / 0.436
				local width = 2 * rr * math.sin(half) * 1.06
				f.m:SetSize(Vector3.new(width, h, depth))
				f.m:PivotTo(face)
				f.m:SetTransparency(fadeTo(clamp01(f.alpha + out * (1 - f.alpha)), law))
			end
		end
		if cone then
			local m = mouthPoint(st)
			local tip = floor + dir * math.min(r * 0.8, 16) + UP * 3.5 -- short and low: breath leaving the mouth, not a pillar down the view
			local len = math.max(1, (tip - m).Magnitude)
			cone:SetSize(Vector3.new(2 * r * math.sin(half) * 0.8, len, 16 * (0.4 + 0.6 * k)))
			cone:PivotTo(alongY(m, tip))
			cone:Spin(5)
			cone:SetTransparency(fadeTo(clamp01(0.55 + 0.45 * out), law))
		end
		-- Breath gusts along the cone.
		local due = math.floor((t - st.releaseAt) / 0.045)
		local cap = if st.quality == "Full" then 9 else 4
		while puffs < math.min(due, cap) do
			puffs += 1
			local m = mouthPoint(st)
			local spread = (hash(puffs * 5.1 + st.windupAt) - 0.5) * 2 * half * 0.8
			local v = (dir * math.cos(spread) + right * math.sin(spread)) * 62 + UP * 6
			speciesBurst(st, "FrostPuff", { at = CFrame.new(m + dir * 2), size = 16 + 6 * hash(puffs), lifetime = 0.55, velocity = v, color = FROSTTINT })
		end
		stamp(st, "frostFront", 18 * (1 - out) * k)
		if out >= 1 then
			for _, f in fronts do
				free(st, f.m)
			end
			free(st, cone)
			return false
		end
		return true
	end)
	-- Ice spikes planted as the front passes (ground mark), across the fan.
	local spikes = if st.quality == "Full" then 6 else 5
	for i = 1, spikes do
		local a = (-1 + 2 * (i - 0.5) / spikes) * half * 0.85
		local d = R * (0.35 + 0.5 * hash(i * 7.7))
		local at = floorBelow(origin + (dir * math.cos(a) + right * math.sin(a)) * d)
		local tHit = t0 + sweep * (d / R)
		local h = 3 + 3.5 * hash(i * 1.9)
		local spike = mesh(st, "SpikeCluster", { material = PLASTIC, color = ICE, outline = true, outlineColor = rim(st), size = Vector3.new(0.824, 1, 0.619) * h })
		local yaw = hash(i * 3.1) * math.pi * 2
		addLayer(st, function(t)
			if not spike then
				return false
			end
			if t < tHit then
				hide(spike)
				return true
			end
			local grow = easeOut(window(t, tHit, tHit + 0.1), 2)
			local melt = window(t, st.tailUntil - 0.35, st.tailUntil)
			spike:SetSize(Vector3.new(0.824, 1, 0.619) * h * (0.3 + 0.7 * grow) * (1 - 0.5 * melt))
			spike:PivotTo(CFrame.new(at) * CFrame.Angles(0, yaw, 0))
			spike:SetColor(ICE:Lerp(CORE, envelope(t, tHit, tHit + 0.3, 0.03, 0.25)))
			spike:SetTransparency(fadeTo(melt, math.min(law11At(at, h), lawDisc(at, h * 0.45))))
			stamp(st, "iceSpikes", h * grow * (1 - melt))
			if t >= st.tailUntil then
				free(st, spike)
				return false
			end
			return true
		end)
	end
	st.perform = function(t, motion)
		local inhale = envelope(t, st.windupAt, st.releaseAt + 0.02, 0.2, 0.03)
		local blow = envelope(t, st.releaseAt, t0 + sweep + 0.25, 0.04, 0.2)
		lift(motion, CFrame.new(0, 0.3, 0.4) * rot(14, 0, 0), inhale)
		pose(motion, "head", rot(30, 0, 0), inhale)
		pose(motion, "jaw", rot(-6, 0, 0), inhale)
		wings(motion, 35, inhale, 25)
		lift(motion, CFrame.new(0, -0.2, -0.6) * rot(-10, 0, 0), blow)
		pose(motion, "head", rot(-16, 8 * math.sin(t * 12), 0), blow)
		pose(motion, "jaw", rot(-30, 0, 0), blow) -- the bill opens
		wings(motion, -15, blow, -35)
		pose(motion, "tail", rot(22, 0, 0), blow)
	end
end

-- ── R · Lift and throw ───────────────────────────────────────────────────────────────────────────
-- Anticipation: the floor in front of the caster cracks in a 20-stud square, gold light in the seams; the chunk tears
-- up (rubble, brick burst) and rises over the caster's head to 16 studs while the loon flies up under it. Release: it is
-- thrown in a downward arc and lands edge-first on the target (server contact), standing in the floor at 55 degrees
-- (the hero, 17-18 tall), with a red-gold impact star 18 tall, a primary-blue shock ring to the D-M edge, cracks and
-- rubble. Tail: dust settles, the chunk sinks back into its crater.
function Moves.R(st)
	emblemLayer(st)
	local fp = st.footprint or {}
	local target = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin))
	local radius = fp.radius or 22
	local dir = st.direction
	local root = casterRoot(st)
	local casterPos = if root then root.Position else (st.origin or target)
	local ripAt = floorBelow(flat(casterPos) + Vector3.new(0, casterPos.Y, 0) + dir * 7)
	local top = floorColour(ripAt):Lerp(NAVY, 0.35)
	local scale = math.clamp(radius / 22, 0.85, 1.25) -- a charged cast throws a bigger chunk with its footprint
	local chunk = construct(st, chunkSpecs(top), scale, "S44Chunk", rim(st))
	chunk:SetAlpha(1)
	local ripCrack = mesh(st, "CrackPlane", { material = NEON, color = GOLD, outline = false, size = Vector3.new(1, 0.969, 0.015) * 22 * scale })
	local hole = mesh(st, "ShockDisc", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.3, size = Vector3.new(1, 0.065, 1) * 18 * scale })
	local landCrack = mesh(st, "CrackPlane", { material = NEON, color = RED_HOT, outline = false, size = Vector3.new(1, 0.969, 0.015) * radius * 1.7 })
	addLayer(st, groundRing(st, target, 4, radius, st.contactAt, st.contactAt + 0.45, BLUE, 0.7))
	addLayer(st, impactStar(st, target - dir * 3, 18, st.contactAt + 0.01, 0.5, { color = RED, name = "slamStar", cue = "ChunkSlam" }))
	chargedRing(st, ripAt, 12)
	local tearT = st.windupAt + 0.18
	local liftT = st.windupAt + 0.42
	local throwT = st.releaseAt
	local landT = st.contactAt
	local stuckYaw = CFrame.lookAt(target, target + dir)
	local tore, landed = false, false
	addLayer(st, function(t)
		-- The rip: seams glow, then the chunk tears up.
		if ripCrack then
			ripCrack:PivotTo(CFrame.new(ripAt + UP * 0.1) * CFrame.Angles(-math.pi / 2, 0, 0))
			ripCrack:SetTransparency(fadeTo(1 - envelope(t, st.windupAt, landT + 0.3, 0.15, 0.3), lawDisc(ripAt, 11 * scale)))
		end
		if hole then
			hole:PivotTo(CFrame.new(ripAt + UP * 0.06))
			hole:SetTransparency(fadeTo(if t < tearT then 1 else 0.3 + 0.7 * window(t, st.tailUntil - 0.5, st.tailUntil), warningOpacity(ripAt)))
		end
		if t >= tearT and not tore then
			tore = true
			cue("ChunkRip", st, ripAt)
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(ripAt), size = 18, lifetime = 0.8, color = TINT })
			burst(st, "Impact", "RubbleSpray", { at = CFrame.new(ripAt), size = 20, lifetime = 0.8, color = TINT })
		end
		local frame
		local over = (if root then casterRoot(st) or root else CFrame.new(casterPos)).Position
		local carry = flat(over) + Vector3.new(0, floorBelow(over).Y, 0) + UP * 16 - dir * 1
		if t < tearT then
			frame = CFrame.new(ripAt - UP * 3) * CFrame.Angles(0, 0, 0)
		elseif t < liftT then
			local k = easeOut(window(t, tearT, liftT), 2)
			frame = CFrame.new(ripAt + UP * (-3 + 6 * k)) * CFrame.Angles(rad(-12 * k), 0, rad(6 * k))
		elseif t < throwT then
			local k = smooth(window(t, liftT, throwT))
			local from = ripAt + UP * 3
			frame = CFrame.new(from:Lerp(carry, k) + UP * math.sin(t * 9) * 0.25 * k) * CFrame.Angles(rad(-12 + 4 * k), 0, rad(6 - 6 * k))
		elseif t < landT then
			local k = easeIn(window(t, throwT, landT), 1.6)
			local stuck = stuckYaw * CFrame.new(0, 7.5 * scale, -2.5) * CFrame.Angles(rad(55), 0, 0)
			local start = CFrame.new(carry) * stuckYaw.Rotation
			local arcUp = UP * (6 * 4 * k * (1 - k))
			local p = start.Position:Lerp(stuck.Position, k) + arcUp
			frame = CFrame.new(p) * start.Rotation:Lerp(stuck.Rotation, k)
		else
			local sink = window(t, st.tailUntil - 0.6, st.tailUntil)
			local shake = envelope(t, landT, landT + 0.25, 0.01, 0.2) * 0.4
			frame = stuckYaw * CFrame.new(math.sin(t * 60) * shake, 7.5 * scale - 9 * sink * sink, -2.5) * CFrame.Angles(rad(55), 0, 0)
		end
		chunk:PivotTo(frame)
		chunk:SetAlpha(if t < tearT then 1 else window(t, st.tailUntil - 0.25, st.tailUntil))
		chunk:SetGlow(envelope(t, tearT, landT + 0.4, 0.1, 0.3))
		law11Construct(chunk, target.Y)
		if t >= landT and not landed then
			landed = true
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(target), size = 22, lifetime = 0.9, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(target), size = radius * 1.4, lifetime = 1.0, color = BLUETINT })
			if st.quality == "Full" then
				burst(st, "Impact", "RubbleSpray", { at = CFrame.new(target), size = 24, lifetime = 0.9, color = TINT })
			end
		end
		if landCrack then
			landCrack:PivotTo(CFrame.new(target + UP * 0.12) * CFrame.Angles(-math.pi / 2, 0.4, 0))
			landCrack:SetTransparency(fadeTo(if t < landT then 1 else 0.1 + 0.9 * window(t, landT + 0.3, st.tailUntil), lawDisc(target, radius * 0.85)))
		end
		local standing = if t >= landT then 17.5 * scale else 0
		stamp(st, "chunk", if t >= tearT then 20 * scale else 0)
		stamp(st, "chunkStanding", standing * (1 - window(t, st.tailUntil - 0.6, st.tailUntil)))
		if t >= st.tailUntil then
			free(st, ripCrack)
			free(st, hole)
			free(st, landCrack)
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local grip = envelope(t, st.windupAt, liftT, 0.15, 0.05)
		local carry = envelope(t, liftT - 0.05, throwT + 0.02, 0.15, 0.03)
		local throw = envelope(t, throwT, landT + 0.35, 0.03, 0.3)
		-- Dives at the floor and hooks the wings under the seam, flies up under the chunk with the wings raised, then
		-- whips the head and wings down as it throws.
		lift(motion, CFrame.new(0, -0.6, -0.8) * rot(-28, 0, 0), grip)
		wings(motion, -35, grip, 30)
		lift(motion, CFrame.new(0, 4.5, 0) * rot(12, 0, 0), carry)
		wings(motion, 85, carry, 0)
		pose(motion, "head", rot(30, 0, 0), carry)
		lift(motion, CFrame.new(0, 2.2, -0.6) * rot(-20, 0, 0), throw)
		wings(motion, -10, throw, -45)
		pose(motion, "head", rot(-30, 0, 0), throw)
		pose(motion, "tail", rot(30, 0, 0), throw)
	end
end

-- ── Q · From orbit ───────────────────────────────────────────────────────────────────────────────
-- The caster follows the server's Dive (abilityKit.movement; climb over the first fifth, glide, drop over the last).
-- Anticipation: the caster crouches, a primary-blue launch ring and wind lines rise round it, the cape of water forms,
-- the floor cracks gold. Release: it shoots up off a blue-white launch column, a contrail behind it. Sky phase: a point
-- of light grows red-hot round it (ReentryFlame bake, red neon shell, white core) while a red reticle marks the landing.
-- Drop: it comes down fist first (a giant red fist leading it), a fire trail 60 studs tall behind it. Impact (contact,
-- the Director's white impact frame): crater radius 32 with a gold studded rim and a navy floor webbed with red-gold
-- cracks, the CraterBlast bake, and then the second phase: a primary-blue shock ring 30 tall runs out to the 34-stud
-- edge (panels skip the camera cone), with a blue floor band over the ring part's footprint. Tail: the caster stands in
-- the middle, the cape of water still settling; the trail and dust thin.
local function diveSample(mv, now)
	local span = math.max(1e-3, mv.finish - mv.start)
	local t = math.clamp((now - mv.start) / span, 0, 1)
	local base = mv.from:Lerp(mv.to, t)
	local h = mv.height or 10
	local y
	if t < 0.2 then
		y = h * math.sin(t / 0.2 * math.pi * 0.5)
	elseif t > 0.8 then
		y = h * math.sin((1 - t) / 0.2 * math.pi * 0.5)
	else
		y = h
	end
	return base + UP * y, t
end

function Moves.Q(st)
	emblemLayer(st)
	local mv = st.movement
	local p1 = st.parts[1] or { index = 1, at = st.contactAt }
	local p2 = st.parts[2] or { index = 2, at = st.contactAt + 0.3 }
	local crater = partFootprint(st, p1) or {}
	local ringFp = partFootprint(st, p2) or {}
	local centre = floorBelow(typeof(crater.origin) == "Vector3" and crater.origin or (mv and mv.to) or st.aim or st.origin)
	local R = crater.radius or 34
	local craterR = R * (32 / 34)
	local ringOuter = ringFp.outer or R
	local from = floorBelow((mv and mv.from) or st.origin or centre)
	local dir = st.direction
	local landT = st.contactAt
	local moveStart = (mv and mv.start) or st.releaseAt
	local moveFinish = (mv and mv.finish) or landT
	local dropT = moveStart + (moveFinish - moveStart) * 0.8
	local skyT = moveStart + (moveFinish - moveStart) * 0.2
	chargedRing(st, from, 14)

	-- The caster's body centre on the cast clock (server Dive), or the live model before and after the move.
	local function body(t)
		if mv and t >= moveStart and t <= moveFinish then
			local p = diveSample(mv, t)
			return p + UP * 2.6
		end
		local root = casterRoot(st)
		return if root then root.Position else (if t < moveStart then from else centre) + UP * 2.6
	end

	-- Anticipation: launch ring, rising wind lines, gold cracks under the caster.
	local launchRing = mesh(st, "RingTorus", { material = NEON, color = BLUE, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.1, 1) * 6 })
	local windLines = mesh(st, "WindLines", { material = NEON, color = ICE, outline = false, size = Vector3.new(0.82, 1, 0.92) * 9 })
	local floorCrack = mesh(st, "CrackPlane", { material = NEON, color = GOLD, outline = false, size = Vector3.new(1, 0.969, 0.015) * 14 })
	addLayer(st, function(t)
		local k = window(t, st.windupAt, st.releaseAt)
		local on = envelope(t, st.windupAt, st.releaseAt + 0.1, 0.15, 0.1)
		local law = warningOpacity(from)
		if launchRing then
			local r = 9 - 5 * k
			launchRing:SetSize(Vector3.new(2 * r, 1.0, 2 * r))
			launchRing:PivotTo(CFrame.new(from + UP * 0.3))
			launchRing:SetTransparency(fadeTo(1 - on, law))
		end
		if windLines then
			windLines:SetSize(Vector3.new(0.82, 1, 0.92) * (6 + 8 * k))
			windLines:PivotTo(CFrame.new(from) * CFrame.Angles(0, t * 9, 0))
			windLines:SetTransparency(fadeTo(1 - on * 0.85, law))
		end
		if floorCrack then
			floorCrack:PivotTo(CFrame.new(from + UP * 0.1) * CFrame.Angles(-math.pi / 2, 0, 0))
			floorCrack:SetTransparency(fadeTo(1 - envelope(t, st.windupAt + 0.3, st.releaseAt + 1.0, 0.2, 0.6), lawDisc(from, 7)))
		end
		stamp(st, "launchCharge", k * on)
		if t > st.releaseAt + 1.05 then
			free(st, launchRing)
			free(st, windLines)
			free(st, floorCrack)
			return false
		end
		return true
	end)

	-- Release: launch column and contrail.
	local column = mesh(st, "PillarColumn", { material = NEON, color = ICE, outline = true, outlineColor = rim(st), size = Vector3.new(0.48, 1, 0.48) * 8 })
	local columnCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.48, 1, 0.48) * 4 })
	local contrail = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(1.4, 10, 1.4) })
	local launched = false
	addLayer(st, function(t)
		if t < st.releaseAt then
			hide(column)
			hide(columnCore)
			hide(contrail)
			return true
		end
		if not launched then
			launched = true
			cue("Launch", st, from)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(from), size = 20, lifetime = 0.9, color = BLUETINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(from), size = 22, lifetime = 0.6, color = BLUETINT })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(from + UP * 2), size = 12, lifetime = 0.5, color = BLUETINT })
			-- Take-off rubble: studded chunks kicked out of the launch crater (navy and floor-shaded brick, law 9).
			local n = if st.quality == "Full" then 14 else 12
			local fc = floorColour(from)
			for i = 1, n do
				local a = (i / n) * math.pi * 2 + hash(i * 3.3) * 0.4
				local v = Vector3.new(math.cos(a), 0, math.sin(a)) * (10 + 8 * hash(i)) + UP * (14 + 10 * hash(i * 1.7))
				local chunk = mesh(st, "BrickChunk", { material = PLASTIC, color = if i % 3 == 0 then NAVY else fc:Lerp(NAVY, 0.35), outline = true, outlineColor = NAVY, size = Vector3.new(1, 0.627, 0.656) * (1.4 + hash(i * 2.1)) })
				local spin = Vector3.new(hash(i) - 0.5, hash(i + 4) - 0.5, hash(i + 9) - 0.5) * 12
				local t0 = st.releaseAt
				addLayer(st, function(tt)
					if not chunk then
						return false
					end
					local dt = tt - t0
					local pos = from + UP * 0.8 + v * dt - UP * (0.5 * 60 * dt * dt)
					if dt > 1.1 or pos.Y < from.Y - 1 then
						free(st, chunk)
						return false
					end
					chunk:PivotTo(CFrame.new(pos) * CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt))
					chunk:SetTransparency(fadeTo(window(tt, t0 + 0.8, t0 + 1.1), law11At(Vector3.new(pos.X, from.Y, pos.Z), 1)))
					stamp(st, "launchRubble", 1)
					return true
				end)
			end
		end
		local k = window(t, st.releaseAt, st.releaseAt + 0.55)
		local h = 18 * easeOut(window(t, st.releaseAt, st.releaseAt + 0.1), 2)
		local law = law11At(from, h)
		if column then
			column:SetSize(Vector3.new(0.48 * 8 * (1 - 0.6 * k), math.max(0.3, h), 0.48 * 8 * (1 - 0.6 * k)))
			column:PivotTo(CFrame.new(from) * CFrame.Angles(0, t * 5, 0))
			column:SetTransparency(fadeTo(k ^ 1.3, law))
		end
		if columnCore then
			columnCore:SetSize(Vector3.new(0.48 * 4 * (1 - 0.6 * k), math.max(0.3, h * 1.02), 0.48 * 4 * (1 - 0.6 * k)))
			columnCore:PivotTo(CFrame.new(from))
			columnCore:SetTransparency(fadeTo(clamp01(k * 1.4), law))
		end
		if contrail then
			local b = body(t)
			local tail = from + UP * 1
			local len = math.max(0.5, (b - tail).Magnitude)
			local fade = window(t, skyT, skyT + 0.4)
			contrail:SetSize(Vector3.new(1.4 * (1 - 0.5 * fade), len, 1.4 * (1 - 0.5 * fade)))
			contrail:PivotTo(alongY(tail, b))
			contrail:SetTransparency(fadeTo(clamp01(0.1 + fade), law))
		end
		stamp(st, "launchColumn", h * (1 - k))
		if t > skyT + 0.45 and k >= 1 then
			free(st, column)
			free(st, columnCore)
			free(st, contrail)
			return false
		end
		return true
	end)

	-- The re-entry: point of light, red-hot shell, white core, the ReentryFlame bake held on the caster; the leading
	-- fist and the fire trail on the drop.
	local shell = mesh(st, "SphereShell", { material = NEON, color = RED, outline = false, size = Vector3.one * 2 })
	local pointCore = mesh(st, "SphereShell", { material = NEON, color = CORE, outline = false, size = Vector3.one * 1 })
	local smoke = if st.quality == "Full" then mesh(st, "SphereShell", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.5, size = Vector3.one * 3 }) else nil
	local fist = mesh(st, "FistGiant", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(0.80, 0.49, 1) * 6 })
	local trail = mesh(st, "BeamCylinder", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(5, 10, 5) })
	local trailCore = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(2, 10, 2) })
	local reticle = mesh(st, "RingTorus", { material = NEON, color = RED, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.1, 1) * 10 })
	local flameOn = false
	local TRAIL = 60
	addLayer(st, function(t)
		local b = body(t)
		local glow = window(t, moveStart + 0.15, dropT) -- the point grows red-hot through the sky phase
		local on = if t >= moveStart + 0.1 and t <= landT + 0.04 then 1 else 0
		if on > 0 and not flameOn then
			flameOn = true
			cue("ReentryPoint", st, b)
			speciesBurst(st, "ReentryFlame", { at = function()
				return CFrame.new(body(clockOf(st.castId)))
			end, size = 22, loopFor = math.max(0.3, landT - t), color = TINT })
		end
		local law = law11At(Vector3.new(b.X, floorBelow(b).Y, b.Z), 4)
		if shell then
			local s = 2 + 6 * glow
			shell:SetSize(Vector3.one * s * (1 + 0.08 * math.sin(t * 30)))
			shell:PivotTo(CFrame.new(b))
			shell:SetColor(RED:Lerp(RED_HOT, glow))
			shell:SetTransparency(fadeTo(1 - on * (0.25 + 0.6 * glow), law))
		end
		if pointCore then
			pointCore:SetSize(Vector3.one * (1 + 3 * glow))
			pointCore:PivotTo(CFrame.new(b))
			pointCore:SetTransparency(fadeTo(1 - on * (0.4 + 0.6 * glow), law))
		end
		if smoke then
			smoke:SetSize(Vector3.one * (3 + 7 * glow))
			smoke:PivotTo(CFrame.new(b + UP * 2.5))
			smoke:SetTransparency(fadeTo(1 - on * 0.45 * glow, law))
		end
		-- The drop: fist first, the trail above.
		local drop = if t >= dropT and t <= landT + 0.04 then 1 else 0
		if fist then
			fist:PivotTo(CFrame.lookAt(b - UP * 1.5, b - UP * 10, dir) * CFrame.new(0, 0, 3))
			fist:SetTransparency(fadeTo(1 - drop, law))
		end
		local trailOut = window(t, landT + 0.02, landT + 0.4)
		local trailOn = (if t >= dropT then 1 else 0) * (1 - trailOut)
		-- After impact the trail lifts off the crater and thins, so the caster standing in the middle is never hidden.
		local base = if t >= landT then centre + UP * (6 + 40 * easeOut(trailOut, 1.5)) else b
		local fall = if t >= dropT then easeOut(window(t, dropT, landT), 1.5) else 0
		local tlen = math.max(0.5, TRAIL * (0.3 + 0.7 * fall))
		for i, m in { trail, trailCore } do
			if m then
				local w = (if i == 1 then 5 else 2) * (1 - 0.6 * trailOut)
				m:SetSize(Vector3.new(w, tlen, w))
				m:PivotTo(CFrame.new(base))
				m:Spin(if i == 1 then 8 else -8)
				m:SetTransparency(fadeTo(1 - trailOn * (if i == 1 then 1 else 0.9), law11At(Vector3.new(base.X, centre.Y, base.Z), tlen)))
			end
		end
		if reticle then
			local r = craterR * (0.35 + 0.15 * math.sin(t * 8)) * (0.5 + 0.5 * glow)
			reticle:SetSize(Vector3.new(2 * r, 0.6, 2 * r))
			reticle:PivotTo(CFrame.new(centre + UP * 0.25))
			reticle:SetTransparency(fadeTo(1 - envelope(t, moveStart + 0.2, landT, 0.25, 0.05) * 0.7, warningOpacity(centre)))
		end
		stamp(st, "reentryPoint", on * (2 + 6 * glow))
		stamp(st, "fireTrail", trailOn * tlen)
		if t > landT + 0.8 then
			free(st, shell)
			free(st, pointCore)
			free(st, smoke)
			free(st, fist)
			free(st, trail)
			free(st, trailCore)
			free(st, reticle)
			return false
		end
		return true
	end)

	-- Impact: the crater (gold rim, navy floor, red-gold crack web) and the bakes.
	local rimMesh = mesh(st, "CraterRim", { material = PLASTIC, color = GOLD, outline = true, outlineColor = NAVY, size = Vector3.new(1, 0.2295, 0.968) * 2 * craterR })
	local floorDisc = mesh(st, "ShockDisc", { material = PLASTIC, color = NAVY, outline = false, transparency = 0.25, size = Vector3.new(1, 0.065, 1) * 2 * craterR })
	local web = mesh(st, "CrackPlane", { material = NEON, color = RED_HOT, outline = false, size = Vector3.new(1, 0.969, 0.015) * craterR * 1.8 })
	local web2 = if st.quality == "Full" then mesh(st, "CrackPlane", { material = NEON, color = GOLD, outline = false, size = Vector3.new(1, 0.969, 0.015) * craterR * 1.3 }) else nil
	local band = mesh(st, "ShockDisc", { material = NEON, color = BLUE, outline = true, outlineColor = rim(st), size = Vector3.new(1, 0.065, 1) * 2 * ringOuter })
	local hit = false
	addLayer(st, function(t)
		if t < landT then
			hide(rimMesh)
			hide(floorDisc)
			hide(web)
			hide(web2)
			hide(band)
			return true
		end
		if not hit then
			hit = true
			cue("OrbitImpact", st, centre)
			-- Planted beyond the caster, so the camera-facing bake never fills the screen (review lesson 3).
			speciesBurst(st, "CraterBlast", { at = cameraUpright(centre + dir * 14), size = 50 * (R / 34), lifetime = 1.8, color = TINT })
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre + dir * 6 + UP * 4), size = 18, lifetime = 0.3, color = TINT })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(centre), size = craterR * 2.1, lifetime = 1.6, color = GOLDTINT })
			burst(st, "Impact", "RubbleSpray", { at = CFrame.new(centre), size = 34, lifetime = 1.0, color = TINT })
			if st.quality == "Full" then
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(centre + dir * 12), size = 26, lifetime = 2.0, color = TINT })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * 3), size = 20, lifetime = 0.8, color = GOLDTINT })
			end
		end
		local rise = easeOut(window(t, landT, landT + 0.18), 2)
		local sink = window(t, st.tailUntil - 0.6, st.tailUntil)
		local law = warningOpacity(centre)
		if rimMesh then
			rimMesh:SetSize(Vector3.new(2 * craterR, 5.5 * rise * (1 - 0.8 * sink) + 0.2, 2 * craterR * 0.968))
			rimMesh:PivotTo(CFrame.new(centre - UP * 0.4))
			rimMesh:SetTransparency(fadeTo(sink, law))
		end
		if floorDisc then
			floorDisc:SetSize(Vector3.new(2 * craterR, 0.12, 2 * craterR) * (0.6 + 0.4 * rise))
			floorDisc:PivotTo(CFrame.new(centre + UP * 0.05))
			floorDisc:SetTransparency(fadeTo(clamp01(0.25 + 0.75 * sink), law))
		end
		if web then
			web:PivotTo(CFrame.new(centre + UP * 0.14) * CFrame.Angles(-math.pi / 2, 0.3, 0))
			web:SetTransparency(fadeTo(clamp01(0.05 + window(t, landT + 0.5, st.tailUntil)), lawDisc(centre, craterR * 0.9)))
		end
		if web2 then
			web2:PivotTo(CFrame.new(centre + UP * 0.16) * CFrame.Angles(-math.pi / 2, 1.9, 0))
			web2:SetTransparency(fadeTo(clamp01(0.1 + window(t, landT + 0.3, st.tailUntil)), lawDisc(centre, craterR * 0.65)))
		end
		if band then
			-- The ring part's footprint (inner..outer) on the first frame it damages (law 10), then it fades.
			local k = window(t, p2.at - 0.04, p2.at + 0.6)
			local on = if t >= p2.at - 0.04 then 1 else 0
			band:SetSize(Vector3.new(2 * ringOuter * (0.97 + 0.05 * k), 0.4, 2 * ringOuter * (0.97 + 0.05 * k)))
			band:PivotTo(CFrame.new(centre + UP * 0.22))
			band:SetTransparency(fadeTo(1 - on * (1 - k ^ 1.3), law))
		end
		stamp(st, "crater", craterR * rise * (1 - sink))
		if t >= st.tailUntil then
			free(st, rimMesh)
			free(st, floorDisc)
			free(st, web)
			free(st, web2)
			free(st, band)
			return false
		end
		return true
	end)

	-- The second phase: the shock ring, 30 tall, out to the edge. Panels: blue body, white (charged: gold) crest, navy
	-- foot. Panels inside the camera cone are skipped (law 8: nothing opaque between the camera and the caster).
	local PANELS = if st.quality == "Full" then 30 else 14
	local ringSpecs = {}
	for i = 1, PANELS do
		table.insert(ringSpecs, { name = "Body" .. i, size = Vector3.new(4, 22, 1.2), cf = CFrame.identity, color = BLUE, material = NEON, thin = "Z" })
		table.insert(ringSpecs, { name = "Crest" .. i, size = Vector3.new(4, 8, 0.8), cf = CFrame.identity, color = if st.charged then CORE else GOLD, material = NEON, thin = "Z" })
		table.insert(ringSpecs, { name = "Foot" .. i, size = Vector3.new(4, 4, 1.8), cf = CFrame.identity, color = NAVY, material = PLASTIC, alpha = 0.3, thin = "Z" })
	end
	local ring = construct(st, ringSpecs, 1, "S44ShockRing")
	ring:SetAlpha(1)
	local RING_R = 20 -- also on a charged cast: a larger ring would put the camera inside it (lesson 2); the floor band grows
	local ringStart = landT + 0.04
	local ringFull = p2.at + 0.25
	addLayer(st, function(t)
		if t < ringStart then
			ring:SetAlpha(1)
			return true
		end
		local k = window(t, ringStart, ringFull)
		-- Review lesson 4: the ring must read as a ring, fully in frame at the default follow camera (24.3 back, 20.6 deg
		-- down, FOV 70). Its foot runs out to RING_R (20 at the base scale, well inside the camera's 22.7) and its panels
		-- flare outward 30 deg, so the far arc's 30-tall crown (33 slant) stays under the frame top and the side arcs show
		-- the curve. The floor band carries the ring part's damaging footprint (16-34) on its first frame (law 10).
		local r = 4 + (RING_R - 4) * easeOut(k, 1.8)
		local out = window(t, ringFull + 0.15, ringFull + 0.9)
		local H = 33 * (0.35 + 0.65 * easeOut(window(t, ringStart, ringStart + 0.18), 2)) * (1 - 0.7 * out)
		local lean = CFrame.Angles(math.rad(-30 * (0.5 + 0.5 * k)), 0, 0)
		local camera = Workspace.CurrentCamera
		local toCam = if camera then unitFlat(camera.CFrame.Position - centre, -dir) else -dir
		local frames, sizes = {}, {}
		local each = {}
		local width = 2 * math.pi * r / PANELS * 1.05
		for i = 1, PANELS do
			local a = (i - 0.5) / PANELS * math.pi * 2
			local outward = Vector3.new(math.cos(a), 0, math.sin(a))
			local p = centre + outward * r
			local face = CFrame.lookAt(p, p + outward) * lean
			local skip = outward:Dot(toCam) > math.cos(math.rad(50))
			local base = (i - 1) * 3
			local bodyH = H * 0.74
			frames[base + 1], sizes[base + 1] = face * CFrame.new(0, bodyH * 0.5, 0), Vector3.new(width, math.max(0.2, bodyH), 1.2)
			frames[base + 2], sizes[base + 2] = face * CFrame.new(0, bodyH + H * 0.13, -0.1), Vector3.new(width * 0.92, math.max(0.2, H * 0.26), 0.8)
			frames[base + 3], sizes[base + 3] = face * CFrame.new(0, 2, 0.6), Vector3.new(width * 1.05, 4, 1.8)
			local hidden = if skip then 1 else 0
			each[base + 1] = hidden
			each[base + 2] = hidden
			each[base + 3] = math.max(hidden, 0.3)
		end
		ring:PlaceEach(frames, sizes)
		ring.partAlpha = each
		ring:SetAlpha(out)
		law11Construct(ring, centre.Y)
		stamp(st, "shockRing", H * (1 - out))
		return out < 1
	end)

	-- The cape of water: forms over the wind-up, trails through the flight, streams up on the drop, settles after.
	local cape = construct(st, capeSpecs(), 3.6, "S44Cape")
	cape:SetAlpha(1)
	addLayer(st, function(t)
		local frame, k = backFrame(st)
		if mv and t >= moveStart and t <= moveFinish then
			local b = body(t)
			frame = CFrame.lookAt(b + UP * 1.2 + dir * 0.4, b + UP * 1.2 + dir * 2) * CFrame.new(0, 0, 0.5)
		end
		if not frame then
			cape:SetAlpha(1)
			return t < st.tailUntil
		end
		local form = easeOut(window(t, st.windupAt + 0.2, st.windupAt + 0.7), 2)
		local angle -- degrees the cape swings back from hanging straight down
		if t < st.releaseAt then
			angle = 15 + 8 * math.sin(t * 6)
		elseif t < skyT then
			angle = 10
		elseif t < dropT then
			angle = 70 + 10 * math.sin(t * 9)
		elseif t < landT then
			angle = 160
		else
			local s = t - landT
			angle = 15 + 145 * math.exp(-s * 2.2) * math.cos(s * 7) -- still settling
		end
		local len = 3.6 * (k or 1) * form
		cape:SetScale(math.max(0.05, len))
		cape:PivotTo(frame * CFrame.Angles(-math.rad(angle), 0, 0)) -- swings back (+Z)
		cape:SetAlpha(window(t, st.tailUntil - 0.3, st.tailUntil))
		law11Construct(cape, nil)
		stamp(st, "cape", len)
		return t < st.tailUntil
	end)

	st.perform = function(t, motion)
		local crouch = envelope(t, st.windupAt, st.releaseAt + 0.02, 0.3, 0.03)
		local climb = envelope(t, st.releaseAt, skyT + 0.1, 0.02, 0.1)
		local glide = envelope(t, skyT, dropT, 0.1, 0.05)
		local dive = envelope(t, dropT - 0.04, landT + 0.02, 0.04, 0.02)
		local stand = envelope(t, landT, st.tailUntil, 0.05, 0.3)
		lift(motion, CFrame.new(0, -0.7, 0) * rot(-10, 0, 0), crouch)
		wings(motion, -25, crouch, 35)
		lift(motion, rot(70, 0, 0), climb) -- straight up, bill to the sky
		wings(motion, -60, climb, 40)
		lift(motion, rot(-20, 0, 0), glide)
		wings(motion, 20, glide, 30)
		lift(motion, rot(-80, 0, 0), dive) -- fist first: bill to the floor
		wings(motion, -70, dive, 50)
		pose(motion, "head", rot(-20, 0, 0), dive)
		-- Standing in the crater: wings half open, head up, a slow settle.
		lift(motion, CFrame.new(0, 0.4 * math.exp(-(t - landT) * 3), 0) * rot(6, 0, 0), stand)
		wings(motion, 40 * math.exp(-(t - landT) * 1.5) + 10, stand, 0)
		pose(motion, "head", rot(14, 0, 0), stand)
		pose(motion, "tail", rot(-10, 0, 0), stand)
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
			warn("[S44] " .. tostring(err))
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
S44.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by the gate tool).
S44.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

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
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = petModel(st)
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
		S44.Stats.poseMicros += us
		S44.Stats.poseFrames += 1
		S44.Stats.poseMaxMicros = math.max(S44.Stats.poseMaxMicros, us)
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
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S44.Start()
	if started then
		return
	end
	started = true
	S44.connections = {}
	RunService:BindToRenderStep("S44SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S44.stopped then
			return
		end
		S44.connections[#S44.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
			{ "Energy", "RingPulse" }, { "Energy", "BeamStrip" }, { "Energy", "ChargeOrb" }, { "Energy", "EnergyMotes" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" },
			{ "Impact", "RubbleSpray" }, { "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "HeatErupt", "FrostPuff", "ReentryFlame", "CraterBlast" } do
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

function S44.Debug()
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
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, meshes = meshN, constructs = #(st.constructs or {}), constructParts = partsN, charged = st.charged, wind = st.wind, columns = st.columns })
	end
	return { stats = stats, live = live, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S44 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S44.WaitFreeze(slot, field, offset, kind, timeout)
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
		S44.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, charged = st.charged }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S44.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S44.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S44.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S44.Thaw()
	S44.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts) and require a fresh clone whose Source the
-- command bar has set. The Studio bridge is re-pointed at the new copy.
function S44.Stop()
	S44.stopped = true
	RunService:UnbindFromRenderStep("S44SpeciesLayers")
	for _, c in S44.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
end

function S44.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S44.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S44StudioBridge")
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
function S44.LayerLog(castId)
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
function S44.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at or CFrame.new(0, 10, 340)
	opts.castId = opts.castId or "s44probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	if opts.tint then
		opts.color = { dark = opts.tint[1], emissive = opts.tint[2], core = opts.tint[3] }
		opts.tint = nil
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S44 atlas bodies with a full cast pose.
function S44.Bench(n, frames)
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
			lift(motion, CFrame.new(0, 0.5, 0) * rot(12, 0, 0), 1)
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			wings(motion, 40, 1, 10)
			pose(motion, "jaw", rot(-20, 0, 0), 1)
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

S44.Moves = Moves
S44.Construct = Construct

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S44StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S44StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S44[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S44.Start()

return S44
