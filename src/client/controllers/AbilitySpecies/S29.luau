--!nonstrict
-- S29 Whiteout species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s29-1201).
--
-- Kit: Shared.Pets.AbilityKits.S29 (roster-2 "S29 Whiteout": self-duplication, Tier 3, Rapid). Template: S50 / S35
-- (atlas body). This module draws what is specific to the species on top of the Cast Director's shared spectacle stack:
-- the hanging frost claw slashes (VfxMeshPool ClawCut3 / CutX), the snow lynxes (cast constructs built here: snow
-- brick bodies with cold blue-grey shadow and gold eyes, pooled per client), the Q's blizzard wall (a world-space snow
-- wall round a visible circle, near arc culled; never a camera-facing layer), the snow copies of the hook (drawn from
-- the server's `field` events and outliving their cast), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact
-- bakes plus the species bakes in Shared.Vfx.S29WhiteoutNiagara, library "Whiteout") and the cast performance of the
-- lynx body. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S29 only shows a pair of gold
-- eyes and frost at that clip's casting hand.
--
-- Rig: the performance is keyed by anatomical channel (spine, head, jaw, earL, ..., tail) through CHANNELS, which maps
-- each channel to the AtlasPetRig lynx group (the cloud body, 1 Dec) and to the b04 WhiteoutRig bone (ready for review).
-- A rig that lands later is a map edit: applyPerformance picks the atlas path (Articulation + BlockArt groups re-posed
-- at Character + 2 after PetController's BulkMoveTo) or the skinned path (S04's model-pivot basis, multiplied onto
-- bones BodyPlanPose drives) from what the live model carries.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S29". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast, and every cast ends on the
-- cast clock (no real-time safety net: the gate's frozen holds stay intact). Snow copies are timed on the server clock
-- from their field's expiresAt, like S48's tails.
-- Law 11: every construct part and pooled mesh fades through GroundReaction.WarningFactor each frame (tested at no
-- lower than the floor, batch 1 B7).
--
-- Studio test entry (through the S29StudioBridge BindableFunction): S29.Debug(), S29.LayerLog(), S29.WaitFreeze(),
-- S29.FreezeAt(), S29.Thaw(), S29.Bench(), S29.Reload().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S29 = {}

local KIT_ID = "S29"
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
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): powder clouds are Niagara smoke on the shared helper, the
-- snow lynxes are copies of the pet's own WhiteoutRig mesh, the snow walls are ArcSegment kit rings.
local Soft = optional(controllers, "AbilitySoftVolume")
local MeshKitHas = nil
do
	local kit = ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("Vfx") and ReplicatedStorage.Shared.Vfx:FindFirstChild("MeshKit")
	local ok, mk = pcall(function()
		return kit and require(kit)
	end)
	if ok and type(mk) == "table" then
		MeshKitHas = function(name)
			local g = mk.Get
			if type(g) == "function" then
				local ok2, e = pcall(g, name)
				return ok2 and e ~= nil
			end
			return mk[name] ~= nil or (type(mk.Entries) == "table" and mk.Entries[name] ~= nil)
		end
	end
end
local Rig = optional(controllers, "AbilityRigDouble")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local PetsFolder = SharedFolder:FindFirstChild("Pets")
local BodyPlanPose = optional(PetsFolder, "BodyPlanPose")
local LIB = "Whiteout" -- species Niagara library (S29WhiteoutNiagara, registered at module start)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S29WhiteoutNiagara")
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
local SNOW = Color3.fromRGB(248, 250, 255) -- kit core: snow white, white-hot
local GOLD = Color3.fromRGB(255, 206, 92) -- kit saturated: pale gold eyes (the identity hue)
local GOLD_HOT = Color3.fromRGB(255, 238, 178)
local SLATE = Color3.fromRGB(46, 56, 78) -- kit dark: cold blue-grey (alpha-blended powder, outline shells)
local FROST = Color3.fromRGB(176, 196, 224) -- kit complement: frost blue-grey (third accent)
local SHADOW = Color3.fromRGB(84, 100, 132) -- the pride's cold blue-grey shadow lynxes (darker: they read against the white)
local DRIFT = Color3.fromRGB(214, 224, 238) -- snow in shade (wall faces, lynx flanks)
local TINT = { emissive = SNOW, core = SNOW, dark = SLATE }
local FROSTTINT = { emissive = FROST, core = SNOW, dark = SLATE }
local GOLDTINT = { emissive = GOLD, core = GOLD_HOT, dark = SLATE }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, copies = 0, lynxLive = 0, lynxBuilt = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S29/deliver/audio-cues.md lists the cues) ───────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S29.SetAudioHook(fn)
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

-- A frame on the floor facing `forward` (horizontal), so a planar mesh facing -Z faces back along it.
local function facing(position, forward)
	local f = unitFlat(forward)
	return CFrame.lookAt(position, position + f)
end

local function cameraPos()
	local camera = Workspace.CurrentCamera
	return camera and camera.CFrame.Position
end

-- Horizontal direction from `position` toward the camera (fallback: back along `aim`).
local function towardCamera(position, aim)
	local c = cameraPos()
	return if c then unitFlat(c - position, -(aim or -Vector3.zAxis)) else -(aim or -Vector3.zAxis)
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

-- ── Law 11 ───────────────────────────────────────────────────────────────────────────────────────
-- Inside an active enemy warning, player layers keep 35% opacity. GroundReaction ignores points more than 3 studs
-- under the warning's floor, so a part sinking into the floor is tested at no lower than the floor (B7).
local LAW11_LOW = 4
local function law11Factor(p, floorY)
	if not (Ground and Ground.WarningFactor) then
		return 1
	end
	if floorY then
		-- The warning lies on the floor: test the part's column just above it (gate r1 found a head and ear tufts
		-- standing over a warning edge opaque for 0.6 s when tested at their own height).
		p = Vector3.new(p.X, floorY + 1, p.Z)
	end
	local ok, k = pcall(Ground.WarningFactor, p, true) -- any height: species art stands taller than 4 studs
	return if ok and type(k) == "number" then k else 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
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

-- Sets a pooled mesh's transparency through law 11 (its own centre, column clamped to the floor).
local function show(h, transparency, floorY)
	if not h then
		return
	end
	local part = h.Part
	local k = 1
	if part and transparency < 1 then
		local cf, s = part.CFrame, part.Size
		local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
		local bottom = math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
		if bottom < (floorY or part.Position.Y) + LAW11_LOW then
			k = law11Factor(part.Position, floorY)
			if k < 1 then
				stats.law11Faded += 1
			end
		end
	end
	h:SetTransparency(fadeTo(transparency, k))
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or (st and st.castId) or "s29loose"
	opts.quality = (st and st.quality) or opts.quality or "Full"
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
	if h and st and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- A species bake when the S29 sheets are present, else the nearest shared bake (Niagara either way).
local FALLBACK = {
	SnowBurst = { "Impact", "DustColumn" },
	FrostRake = { "Energy", "SparkShower" },
	BlizzardSheet = { "Impact", "SmokeLinger" },
	EyeGlint = { "Energy", "MuzzleFlare" },
}
local function speciesBurst(st, effect, opts, poolId)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts, poolId)
	end
	local fb = FALLBACK[effect]
	if fb then
		return burst(st, fb[1], fb[2], opts, poolId)
	end
	return nil
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Workspace:FindFirstChild("S29Props")
		if not propFolder then
			propFolder = Instance.new("Folder")
			propFolder.Name = "S29Props" -- the gate finds folders that start with the species ID
			propFolder.Parent = Workspace
		end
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
	return if found and (found:IsA("Attachment") or found:IsA("Bone")) then found else nil
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart"), character:FindFirstChild("Head")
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

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorBelow(position)
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "CastDirectorFx", "EnemyActors" } do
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
	-- Skip enemies and any other character-like model under the point: r5 found the Q's field centred on a mob, so the
	-- floor read as the mob's head and the snow-grey floor disc cut through the pack at chest height.
	for _ = 1, 6 do
		rayParams.FilterDescendantsInstances = exclude
		local hit = Workspace:Raycast(position + UP * 6, -UP * 40, rayParams)
		if not hit then
			return position
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		local mover = model and (model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildOfClass("AnimationController")
			or model:GetAttribute("EnemyId") ~= nil or model:GetAttribute("EnemyStatus") ~= nil)
		if not mover then
			return hit.Position
		end
		table.insert(exclude, model or hit.Instance)
	end
	return position
end

-- The caster's eye point: between the lynx's eyes (pet: CastOrigin, else head) or the avatar's head.
local function eyePoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			return socket.WorldPosition + UP * 0.3
		end
		local root = model and model.PrimaryPart
		return root and (root.Position + UP * 2)
	end
	local _, _, _, head = avatarParts(st.userId)
	return head and head.Position
end

local function handPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		local socket = findAttachment(model, "CastOrigin")
		return socket and socket.WorldPosition
	end
	local _, hand = avatarParts(st.userId)
	return hand and hand.Position
end

-- ── Cast performance: channels ───────────────────────────────────────────────────────────────────
-- One map from anatomical channel to the body's joint. atlas = AtlasPetRig lynx group (the cloud body on 1 Dec);
-- bone = the b04 WhiteoutRig bone (BodyPlanProfiles S29 drives). A new rig is an edit to this table only.
-- Channel deltas are model space: -Z forward, +X right; +pitch raises the front (nose up, leg swings forward).
local CHANNELS = {
	spine = { atlas = "Body", bone = "Body" },
	head = { atlas = "Head", bone = "Head" },
	jaw = { atlas = "FaceJaw", bone = nil },
	earL = { atlas = "EarL", bone = nil },
	earR = { atlas = "EarR", bone = nil },
	foreL = { atlas = "ForeL", bone = "FrontL" },
	foreR = { atlas = "ForeR", bone = "FrontR" },
	foreLowerL = { atlas = nil, bone = "FrontLowerL" },
	foreLowerR = { atlas = nil, bone = "FrontLowerR" },
	hindL = { atlas = "HindL", bone = "HindL" },
	hindR = { atlas = "HindR", bone = "HindR" },
	hindLowerL = { atlas = nil, bone = "HindLowerL" },
	hindLowerR = { atlas = nil, bone = "HindLowerR" },
	tail = { atlas = "Tail", bone = "TailBase" },
	tailTip = { atlas = nil, bone = "TailArc" },
}
S29.Channels = CHANNELS

-- Pose accumulator: add(motion, channel, cframe, weight) composes weighted rotations per channel.
local function poseAdd(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

-- Atlas path (PetController poses the anchored BlockArt with BulkMoveTo at Character + 1; this runs at Character + 2):
-- every articulation group turns about its own pivot, children follow, and a root motion can lift or turn the body.
local rigs = setmetatable({}, { __mode = "k" })

local function atlasRig(model)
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
	local rig = { kind = "atlas", model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	rig.channelOf = {}
	for channel, map in CHANNELS do
		if map.atlas and rig.byName[map.atlas] then
			rig.channelOf[map.atlas] = channel
		end
	end
	return rig
end

-- Skinned path (S04's seam): bones with the same model-pivot basis PetController's setBone uses.
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function skinnedRig(model)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local driven = {}
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(KIT_ID) then
		local ok, profile = pcall(BodyPlanPose.Get, KIT_ID)
		for _, name in (ok and profile and profile.drives) or {} do
			driven[name] = true
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { kind = "skinned", model = model, map = {}, scale = model:GetScale() }
	for channel, map in CHANNELS do
		local bone = map.bone and bones[map.bone]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[channel] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[map.bone] == true, written = false }
		end
	end
	return rig
end

local function rigOf(model)
	local rig = rigs[model]
	if rig ~= nil then
		return rig or nil
	end
	rig = atlasRig(model) or skinnedRig(model)
	rigs[model] = rig or false
	return rig
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [channel] = CFrame }
local function applyPerformance(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	if rig.kind == "atlas" then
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
			local channel = rig.channelOf[g.name]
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
		return
	end
	-- skinned: the root motion rides on the spine channel
	if motion.root then
		motion.spine = if motion.spine then motion.root * motion.spine else motion.root
	end
	for channel, entry in rig.map do
		local d = motion[channel]
		if d then
			if d.Position.Magnitude > 0 then
				d = CFrame.new(d.Position * rig.scale) * d.Rotation
			end
			local l = entry.inv * d * entry.basis
			entry.bone.Transform = if entry.driven then entry.bone.Transform * l else l
			entry.written = true
		elseif entry.written and not entry.driven then
			entry.bone.Transform = CFrame.identity
			entry.written = false
		end
	end
end

-- Phase weights for a strike: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── The pet's own body in its snowfall: invisible, only the gold eyes show (E and Q) ─────────────────
local hidden = setmetatable({}, { __mode = "k" }) -- model -> { parts, until }
local function setPetVisibility(model, visibility)
	local rec = hidden[model]
	if not rec then
		if visibility >= 0.999 then
			return
		end
		rec = { parts = {} }
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.99 then
				table.insert(rec.parts, d)
			end
		end
		hidden[model] = rec
	end
	local v = 1 - clamp01(visibility)
	for _, p in rec.parts do
		p.LocalTransparencyModifier = v
	end
	if visibility >= 0.999 then
		hidden[model] = nil
	end
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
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
		parts = kit.parts or {},
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		lynxes = {},
		own = {},
		quality = "Full",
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

local releaseLynx -- forward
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
	for _, l in st.lynxes do
		releaseLynx(l)
	end
	table.clear(st.lynxes)
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
	end
	for _, inst in st.own do
		inst:Destroy()
	end
	if st.kind == "pet" and st.model then
		setPetVisibility(st.model, 1)
	end
	casts[st.castId] = nil
end

-- Footprint part placed by the server for a kit part.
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

local function partAt(st, i)
	local p = st.parts[i]
	return (p and p.at) or st.contactAt
end

-- ── Own parts (snow brick, wall panels, floor prints) ─────────────────────────────────────────────
local function ownPart(st, shape, color, material)
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color or SNOW
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -4096, 0)
	p.Parent = propParent()
	if st then
		table.insert(st.own, p)
	end
	return p
end

-- Sets an own part's transparency through law 11.
local function showPart(p, transparency, floorY)
	if transparency >= 1 then
		p.Transparency = 1
		return
	end
	local k = law11Factor(p.Position, floorY) -- every visible own part, whatever its height
	if k < 1 then
		stats.law11Faded += 1
	end
	p.Transparency = fadeTo(transparency, k)
end

-- ── Snow lynxes: cast constructs (snow brick body, cold blue-grey shadow, gold eyes), pooled per client ─────
-- Unit length 1 (nose to tail tip about 1.1); root on the floor under the body's centre, facing -Z. Legs turn about
-- their hips (+pitch swings a leg forward), so a gait or a pounce is four angles plus a body pitch.
local BLOCK = Enum.PartType.Block
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local LYNX = {
	{ name = "Torso", size = Vector3.new(0.3, 0.26, 0.52), at = Vector3.new(0, 0.44, 0.03), tone = "body" },
	{ name = "Chest", size = Vector3.new(0.32, 0.3, 0.2), at = Vector3.new(0, 0.48, -0.2), tone = "light" },
	{ name = "Belly", size = Vector3.new(0.24, 0.06, 0.44), at = Vector3.new(0, 0.3, 0.03), tone = "dark" },
	{ name = "Head", size = Vector3.new(0.22, 0.2, 0.2), at = Vector3.new(0, 0.62, -0.37), tone = "light" },
	{ name = "Muzzle", size = Vector3.new(0.13, 0.08, 0.08), at = Vector3.new(0, 0.56, -0.49), tone = "light" },
	{ name = "EarL", size = Vector3.new(0.05, 0.12, 0.04), at = Vector3.new(-0.075, 0.77, -0.35), rz = 12, tone = "body" },
	{ name = "EarR", size = Vector3.new(0.05, 0.12, 0.04), at = Vector3.new(0.075, 0.77, -0.35), rz = -12, tone = "body" },
	{ name = "TuftL", size = Vector3.new(0.02, 0.08, 0.02), at = Vector3.new(-0.085, 0.86, -0.35), rz = 12, tone = "dark" },
	{ name = "TuftR", size = Vector3.new(0.02, 0.08, 0.02), at = Vector3.new(0.085, 0.86, -0.35), rz = -12, tone = "dark" },
	{ name = "EyeL", size = Vector3.new(0.06, 0.03, 0.02), at = Vector3.new(-0.055, 0.65, -0.475), tone = "eye" },
	{ name = "EyeR", size = Vector3.new(0.06, 0.03, 0.02), at = Vector3.new(0.055, 0.65, -0.475), tone = "eye" },
	{ name = "ForeL", size = Vector3.new(0.1, 0.38, 0.11), hip = Vector3.new(-0.1, 0.4, -0.2), leg = "foreL", tone = "body" },
	{ name = "ForeR", size = Vector3.new(0.1, 0.38, 0.11), hip = Vector3.new(0.1, 0.4, -0.2), leg = "foreR", tone = "body" },
	{ name = "HindL", size = Vector3.new(0.11, 0.4, 0.12), hip = Vector3.new(-0.1, 0.42, 0.22), leg = "hindL", tone = "body" },
	{ name = "HindR", size = Vector3.new(0.11, 0.4, 0.12), hip = Vector3.new(0.1, 0.42, 0.22), leg = "hindR", tone = "body" },
	{ name = "Tail", size = Vector3.new(0.07, 0.07, 0.14), at = Vector3.new(0, 0.53, 0.34), rx = 25, tone = "body" },
	{ name = "TailTip", size = Vector3.new(0.075, 0.075, 0.04), at = Vector3.new(0, 0.57, 0.41), rx = 25, tone = "dark" },
}
local TONES = {
	snow = { body = SNOW, light = SNOW, dark = SLATE, eye = GOLD },
	shadow = { body = SHADOW, light = DRIFT, dark = SLATE, eye = GOLD },
	copy = { body = DRIFT, light = SNOW, dark = SLATE, eye = GOLD },
	-- lit snow tops with cold blue-grey shadow flanks, legs and belly (F's runners; lead review r4)
	lit = { body = SNOW, light = SNOW, dark = SHADOW, eye = GOLD, legs = SHADOW },
}

local Lynx = {}
Lynx.__index = Lynx
local lynxFree = {}

local function newLynx()
	local model = Instance.new("Model")
	model.Name = "S29SnowLynx"
	local self = setmetatable({ parts = {}, model = model, scale = 1, alpha = 1, frames = table.create(#LYNX) }, Lynx)
	for i, spec in LYNX do
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = BLOCK
		p.Material = if spec.tone == "eye" then NEON else PLASTIC
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Transparency = 1
		p.Parent = model
		self.parts[i] = p
	end
	model.Parent = propParent()
	stats.lynxBuilt += 1
	return self
end

-- Takes a lynx from the client pool: length (studs), tone ("snow" | "shadow" | "copy"), outline colour or nil.
local acquireRigLynx -- forward (rig lynxes, below)
local function acquireLynx(st, length, tone, outline)
	local rigged = acquireRigLynx and acquireRigLynx(st, length, tone, outline)
	if rigged then
		return rigged
	end
	local l = table.remove(lynxFree) or newLynx()
	if not l.model.Parent then
		l.model.Parent = propParent()
	end
	l.tone = TONES[tone or "snow"] or TONES.snow
	for i, spec in LYNX do
		l.parts[i].Color = if spec.hip and l.tone.legs then l.tone.legs else l.tone[spec.tone]
		l.parts[i].Size = spec.size * length
	end
	l.scale = length
	l.alpha = 1
	l.eyeGlow = 0
	l.live = true
	if outline then
		local hl = l.highlight or Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = outline
		hl.OutlineTransparency = 0.2
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = l.model
		l.highlight = hl
	elseif l.highlight then
		l.highlight.Parent = nil
	end
	if st then
		table.insert(st.lynxes, l)
	end
	stats.lynxLive += 1
	return l
end

function releaseLynx(l)
	if not l.live then
		return
	end
	l.live = false
	stats.lynxLive -= 1
	if l.rig then
		l:Release()
		return
	end
	stats.lynxLive += 1
	for _, p in l.parts do
		p.Transparency = 1
		p.CFrame = CFrame.new(0, -4096, 0)
	end
	if l.highlight then
		l.highlight.Parent = nil
	end
	stats.lynxLive -= 1
	table.insert(lynxFree, l)
end

-- pose = { fore = deg, hind = deg (both legs), foreL/foreR/hindL/hindR = deg override, pitch = deg (body, about
-- the torso centre), lift = studs (root up), crouch = 0..1 (body down, legs folded), head = deg (pitch), yawHead = deg }
function Lynx:Pose(root, pose)
	pose = pose or {}
	local k = self.scale
	local crouch = pose.crouch or 0
	local body = root * CFrame.new(0, (pose.lift or 0) - crouch * 0.12 * k, 0)
	if pose.pitch and pose.pitch ~= 0 then
		local c = CFrame.new(0, 0.44 * k, 0)
		body = body * c * CFrame.Angles(rad(pose.pitch), 0, 0) * c:Inverse()
	end
	if pose.roll and pose.roll ~= 0 then
		local c = CFrame.new(0, 0.44 * k, 0)
		body = body * c * CFrame.Angles(0, 0, rad(pose.roll)) * c:Inverse()
	end
	local headFrame = body
	if pose.head or pose.yawHead then
		local c = CFrame.new(0, 0.56 * k, -0.28 * k)
		headFrame = body * c * CFrame.Angles(rad(pose.head or 0), rad(pose.yawHead or 0), 0) * c:Inverse()
	end
	local frames = self.frames
	for i, spec in LYNX do
		if spec.hip then
			local a = pose[spec.leg] or (if spec.leg == "foreL" or spec.leg == "foreR" then pose.fore else pose.hind) or 0
			local fold = crouch * (if spec.leg == "foreL" or spec.leg == "foreR" then 25 else 40)
			local len = spec.size.Y * k
			frames[i] = body * CFrame.new(spec.hip * k) * CFrame.Angles(rad(a + fold), 0, 0) * CFrame.new(0, -len * 0.5 * (1 - 0.25 * crouch), 0)
		else
			local base = if i >= 4 and i <= 11 then headFrame else body
			frames[i] = base * CFrame.new(spec.at * k) * CFrame.Angles(rad(spec.rx or 0), 0, rad(spec.rz or 0))
		end
	end
	Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	self.frame = root
end

-- alpha: 1 hidden .. 0 solid. eye: 0..1 extra eye brightness (eyes stay a little more opaque than the snow).
function Lynx:Show(alpha, floorY, eye)
	self.alpha = alpha
	local base = clamp01(alpha)
	local near = base < 1 -- every part is tested on its own column (r1: a head-first lynx crossed a warning edge)
	local ks = self.ks or {}
	self.ks = ks
	local anyIn = false
	if near then
		-- Every visible part is tested whatever its height (r3: ear tufts above floor + 4 on our floor read as below it
		-- on the warning's raised floor and stayed opaque for 0.5-0.7 s).
		for i, p in self.parts do
			ks[i] = law11Factor(p.Position, floorY)
			anyIn = anyIn or ks[i] < 1
		end
		if anyIn then
			-- A lynx standing across a warning edge: also test each part's footprint corners plus a stud, so its parts
			-- fade together (r4 Reduced: a copy's hind legs and torso stayed opaque at the edge for 1.4 s).
			for i, p in self.parts do
				if ks[i] >= 1 then
					local hx, hz = p.Size.X * 0.5 + 1, p.Size.Z * 0.5 + 1
					local c = p.Position
					for _, o in { Vector3.new(hx, 0, hz), Vector3.new(-hx, 0, hz), Vector3.new(hx, 0, -hz), Vector3.new(-hx, 0, -hz) } do
						ks[i] = math.min(ks[i], law11Factor(c + o, floorY))
					end
				end
			end
		end
	end
	for i, p in self.parts do
		local tr = base
		if LYNX[i].tone == "eye" then
			tr = clamp01(base - 0.3 * (eye or 0))
			p.Color = GOLD:Lerp(GOLD_HOT, eye or 0)
		end
		if anyIn and tr < 1 and ks[i] < 1 then
			tr = fadeTo(tr, ks[i])
			stats.law11Faded += 1
		end
		p.Transparency = tr
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.2, base)
	end
end

-- ── Rig lynxes (soft-hero retrofit G02): copies of the pet's own WhiteoutRig mesh ──────────────────────
-- The block construct above stays as the fallback when no S29 companion with a mesh body is in the workspace.
-- One frozen snapshot per client (AbilityRigDouble), its texture stripped to the tone colour (snow brick), copied per
-- lynx; the four leg bones and the head take the same pose angles the block lynx turns, written in bone space.
-- The gold eyes stay two small Neon parts at the block lynx's eye points (under 1.5 studs below a 25-stud lynx).
local RIG_LEGS = { FrontL = "foreL", FrontR = "foreR", HindL = "hindL", HindR = "hindR" }
local EYE_AT = { Vector3.new(-0.055, 0.65, -0.46), Vector3.new(0.055, 0.65, -0.46) }
local EYE_SIZE = Vector3.new(0.06, 0.03, 0.02)
local rigSnap = nil
local rigTried = 0
local rigFree = {}
local rigFreeTex = {}
local RigLynx = {}
RigLynx.__index = RigLynx

local function rigSource(st)
	if rigSnap or not Rig or os.clock() - rigTried < 2 then
		return
	end
	rigTried = os.clock()
	local model = st and (st.model or companionModel(st.userId))
	if not model then
		local folder = Workspace:FindFirstChild("EchowingCompanions")
		for _, m in (if folder then folder:GetChildren() else {}) do
			if m:IsA("Model") and m:GetAttribute("SpeciesId") == KIT_ID and m.PrimaryPart then
				model = m
				break
			end
		end
	end
	if not (model and model.PrimaryPart) then
		return
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "S29SnowLynx" })
	if not ok or not snap or snap.kind ~= "mesh" then
		return
	end
	local rootInv = model.PrimaryPart.CFrame.Rotation:Inverse()
	local basis = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") and (RIG_LEGS[d.Name] or d.Name == "Head") then
			basis[d.Name] = (rootInv * d.TransformedWorldCFrame).Rotation
		end
	end
	-- Two snapshots: "snow" and "lit" lynxes keep the pet's own texture (Whiteout is a white lynx with grey
	-- markings, which reads against a white sky where one flat tone did not: r2 Q finale cover 0.83 -> 0.43);
	-- "shadow" and "copy" lynxes are stripped to their tone colour.
	local ok2, flat = pcall(Rig.Snapshot, model, { name = "S29SnowLynx" })
	if not ok2 or not flat then
		return
	end
	for _, d in flat.model:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	for _, e in flat.parts do
		if e.part:IsA("MeshPart") then
			e.part.TextureID = ""
		end
		e.part.Material = PLASTIC
	end
	rigSnap = { snap = flat, tex = snap, basis = basis }
end

local function newRigLynx(textured)
	local d = Rig.Copy(if textured then rigSnap.tex else rigSnap.snap, { parent = propParent(), name = "S29SnowLynx" })
	local self = setmetatable({ d = d, bones = {}, eyes = {}, scale = 1, rigScale = 1, alpha = 1, rig = true, textured = textured }, RigLynx)
	for _, b in d.bones do
		self.bones[b.bone.Name] = b
	end
	for i = 1, 2 do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "EyeL" else "EyeR"
		p.Material = NEON
		p.Color = GOLD
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Parent = d.model
		self.eyes[i] = p
	end
	stats.lynxBuilt += 1
	return self
end

function acquireRigLynx(st, length, tone, outline)
	rigSource(st)
	if not rigSnap then
		return nil
	end
	local textured = tone == nil or tone == "snow" or tone == "lit"
	local list = if textured then rigFreeTex else rigFree
	local l = table.remove(list) or newRigLynx(textured)
	if not l.d.model.Parent then
		l.d.model.Parent = propParent()
	end
	l.tone = TONES[tone or "snow"] or TONES.snow
	if not textured then
		for _, e in l.d.parts do
			e.part.Color = l.tone.body
		end
	end
	l.scale = length
	l.rigScale = 1.1 * length / math.max(rigSnap.snap.across, 0.1)
	for _, e in l.eyes do
		e.Size = EYE_SIZE * length
	end
	l.alpha = 1
	l.live = true
	if outline then
		local hl = l.highlight or Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = outline
		hl.OutlineTransparency = 0.2
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = l.d.model
		l.highlight = hl
	elseif l.highlight then
		l.highlight.Parent = nil
	end
	if st then
		table.insert(st.lynxes, l)
	end
	stats.lynxLive += 1
	return l
end

function RigLynx:Pose(root, pose)
	pose = pose or {}
	local k = self.scale
	local crouch = pose.crouch or 0
	local body = root * CFrame.new(0, (pose.lift or 0) - crouch * 0.12 * k, 0)
	if pose.pitch and pose.pitch ~= 0 then
		local c = CFrame.new(0, 0.44 * k, 0)
		body = body * c * CFrame.Angles(rad(pose.pitch), 0, 0) * c:Inverse()
	end
	if pose.roll and pose.roll ~= 0 then
		local c = CFrame.new(0, 0.44 * k, 0)
		body = body * c * CFrame.Angles(0, 0, rad(pose.roll)) * c:Inverse()
	end
	local d = self.d
	Rig.Place(d, body, self.rigScale)
	local ks = d.scale
	local basis = rigSnap.basis
	for name, leg in RIG_LEGS do
		local b, B = self.bones[name], basis[name]
		if b and B then
			local fore = leg == "foreL" or leg == "foreR"
			local a = pose[leg] or (if fore then pose.fore else pose.hind) or 0
			local fold = crouch * (if fore then 25 else 40)
			local t = b.transform
			b.bone.Transform = CFrame.new(t.Position * ks) * t.Rotation * (B:Inverse() * CFrame.Angles(rad(a + fold), 0, 0) * B)
		end
	end
	local headFrame = body
	local hb, HB = self.bones.Head, basis.Head
	if pose.head or pose.yawHead then
		local c = CFrame.new(0, 0.56 * k, -0.28 * k)
		local turn = CFrame.Angles(rad(pose.head or 0), rad(pose.yawHead or 0), 0)
		headFrame = body * c * turn * c:Inverse()
		if hb and HB then
			local t = hb.transform
			hb.bone.Transform = CFrame.new(t.Position * ks) * t.Rotation * (HB:Inverse() * turn * HB)
		end
	elseif hb then
		local t = hb.transform
		hb.bone.Transform = CFrame.new(t.Position * ks) * t.Rotation
	end
	for i, e in self.eyes do
		e.CFrame = headFrame * CFrame.new(EYE_AT[i] * k)
	end
	self.frame = root
end

function RigLynx:Show(alpha, floorY, eye)
	self.alpha = alpha
	local base = clamp01(alpha)
	local kk = 1
	if base < 1 and self.frame then
		local c = self.frame.Position
		local h = 0.55 * self.scale + 1
		for _, o in { Vector3.zero, Vector3.new(h, 0, h), Vector3.new(-h, 0, h), Vector3.new(h, 0, -h), Vector3.new(-h, 0, -h) } do
			kk = math.min(kk, law11Factor(c + o, floorY))
		end
		if kk < 1 then
			stats.law11Faded += 1
		end
	end
	Rig.SetAlpha(self.d, if kk < 1 then fadeTo(base, kk) else base)
	for _, e in self.eyes do
		local tr = clamp01(base - 0.3 * (eye or 0))
		e.Color = GOLD:Lerp(GOLD_HOT, eye or 0)
		e.Transparency = if kk < 1 and tr < 1 then fadeTo(tr, kk) else tr
	end
	if self.highlight then
		self.highlight.OutlineTransparency = math.max(0.2, base)
	end
end

function RigLynx:Release()
	Rig.SetAlpha(self.d, 1)
	self.d.model:PivotTo(CFrame.new(0, -4096, 0))
	for _, e in self.eyes do
		e.Transparency = 1
	end
	if self.highlight then
		self.highlight.Parent = nil
	end
	table.insert(if self.textured then rigFreeTex else rigFree, self)
end

-- A gallop cycle (phase in cycles) or a pounce arc (k 0..1: gather, stretch, reach, land).
local function gallop(phase)
	local s = math.sin(phase * math.pi * 2)
	local c = math.cos(phase * math.pi * 2)
	return { foreL = 40 * s, foreR = 40 * math.sin(phase * math.pi * 2 + 0.6), hindL = -40 * s, hindR = -40 * math.sin(phase * math.pi * 2 + 0.6), pitch = 6 * c, lift = 0 }
end

local function pounce(k)
	if k < 0.15 then
		local g = k / 0.15
		return { crouch = 0.6 * g, fore = 10, hind = 20, pitch = -6 * g, head = -6 }
	elseif k < 0.85 then
		local f = (k - 0.15) / 0.7
		return { fore = 70 - 20 * f, hind = -70 + 40 * f, pitch = 14 - 28 * f, head = 8 - 12 * f }
	end
	local l = (k - 0.85) / 0.15
	return { crouch = 0.5 * (1 - l), fore = 20 * (1 - l), hind = 10, pitch = -4 * (1 - l), head = -8 }
end

-- ── Hanging frost claw slashes (the M1 and E heroes) ────────────────────────────────────────────
-- One set = three parallel cuts (MeshKit ClawCut3: XY plane, facing -Z, height = Y): a white-hot core cut drawn on
-- fast with a slate outline, a frost body slightly larger behind it, and the FrostRake Niagara layer peeling frost off
-- the strokes. frame: the set's centre frame (its -Z faces the viewer), height in studs, roll in degrees (0 = the
-- mesh's own diagonal). t0 = the instant the cut is drawn; hold = seconds it hangs; floorY for law 11.
local function slashSet(st, frame, height, roll, t0, hold, floorY, opts)
	opts = opts or {}
	local core = mesh(st, "ClawCut3", { material = NEON, color = SNOW, outline = true, outlineColor = SLATE })
	local body = mesh(st, "ClawCut3", { material = NEON, color = opts.body or FROST, outline = false, transparency = 0.25 })
	local w = height * 0.767
	local fired = false
	local name = opts.name or "slash"
	local frameAt = frame * CFrame.Angles(0, 0, rad(roll or 0))
	return function(t)
		if t < t0 then
			hide(core)
			hide(body)
			return true
		end
		if not fired then
			fired = true
			cue(opts.cue or "Slash", st, frame.Position)
			if st.quality == "Full" or not opts.reducedSkip then
				local along = frameAt.UpVector
				speciesBurst(st, "FrostRake", { at = frameAt * CFrame.Angles(0, 0, rad(-90)), size = height * 1.6, lifetime = 0.6, color = FROSTTINT, direction = along })
			end
		end
		local draw = easeOut(window(t, t0, t0 + 0.06), 2)
		local fade = window(t, t0 + hold, t0 + hold + (opts.fadeTime or 0.25))
		local glow = 1 - smooth(window(t, t0 + 0.05, t0 + 0.25))
		local h = height * (0.25 + 0.75 * draw)
		if core then
			core:SetSize(Vector3.new(w * (0.55 + 0.45 * draw), h, w * 0.04))
			core:PivotTo(frameAt * CFrame.new(0, -0.1 * height * fade, 0))
			core:SetColor(SNOW:Lerp(opts.coreTo or FROST, (1 - glow) * 0.55))
			show(core, clamp01(fade ^ 1.3), floorY)
		end
		if body then
			body:SetSize(Vector3.new(w * 1.12 * (0.55 + 0.45 * draw), h * 1.08, w * 0.05))
			body:PivotTo(frameAt * CFrame.new(0, -0.1 * height * fade, 0.15))
			show(body, clamp01(0.25 + 0.75 * fade), floorY)
		end
		stamp(st, name, h * (1 - fade))
		if fade >= 1 then
			free(st, core)
			free(st, body)
			return false
		end
		return true
	end
end

-- Height of a set's bounding box once rolled, so callers stand it on the floor (bottom 0.15 above it).
local function slashCentreY(floorY, height, roll)
	local r = rad(roll or 0)
	return floorY + 0.15 + 0.5 * (math.abs(math.cos(r)) * height + math.abs(math.sin(r)) * height * 0.767)
end

-- A flat frost mark on the floor (claw trenches laid flat, or a ring): the move's ground residue.
local function floorClaw(st, centre, along, length, t0, life, color, floorY)
	local h = mesh(st, "ClawCut3", { material = NEON, color = color or SLATE, outline = false })
	local fwd = unitFlat(along)
	-- Laid flat: the mesh's Y (cut length) along `along`, its face up.
	local frame = CFrame.lookAt(centre + UP * 0.12, centre + UP * 1.12, fwd) -- face up, cuts along `along`
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + 0.08), 2)
		h:SetSize(Vector3.new(length * 0.767 * grow, length, 0.1))
		h:PivotTo(frame)
		show(h, clamp01(0.15 + 0.85 * k ^ 2), floorY)
		stamp(st, "floorClaw", 1 - k)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

local function floorRing(st, centre, r0, r1, t0, t1, color, thick, floorY, name)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or FROST, outline = true, outlineColor = SLATE, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		h:SetSize(Vector3.new(2 * r, (thick or 0.8) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(centre + UP * 0.3))
		show(h, clamp01(k ^ 1.6), floorY)
		stamp(st, name or "floorRing", r * (1 - k))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A powder cloud: snow balls that burst up and out from a floor point to `height`, a blue-grey skirt under them, then
-- thin and settle (the F clouds 14 tall; smaller for landings and copies breaking). Solid shapes, not a shell.
local function powderBalls(st, at, height, t0, life, floorY, name)
	local balls = {}
	local n = if st.quality == "Reduced" then 5 else 9
	for i = 1, n do
		local a = i * 2.39996
		local ring = if i == 1 then 0 else (0.35 + 0.4 * hash(i * 1.7))
		local yk = if i == 1 then 0.45 else (0.15 + 0.75 * hash(i * 3.1))
		local dark = i > n - 2
		local p = ownPart(st, Enum.PartType.Ball, if dark then SHADOW else SNOW, if i <= 2 then NEON else PLASTIC) -- white-hot core
		balls[i] = { part = p, off = Vector3.new(math.cos(a) * ring, yk, math.sin(a) * ring), r = (if i == 1 then 0.72 else 0.44 + 0.22 * hash(i)), dark = dark }
	end
	local fired = false
	return function(t)
		if t < t0 then
			return true
		end
		if not fired then
			fired = true
			cue("PowderBurst", st, at)
			speciesBurst(st, "SnowBurst", { at = CFrame.new(at), size = height * 3.2, lifetime = 1.0, color = TINT })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(at), size = height * 1.4, lifetime = 0.8, color = FROSTTINT })
			end
		end
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + 0.16), 2.4)
		local settle = smooth(window(t, t0 + life * 0.5, t0 + life))
		for _, b in balls do
			local d = b.r * height * 0.55 * (0.4 + 0.6 * grow) * (1 + 0.25 * k)
			b.part.Size = Vector3.one * d
			local pos = at + Vector3.new(b.off.X * height * 0.45 * (0.5 + 0.5 * grow), b.off.Y * height * grow * (1 + 0.15 * k) + d * 0.5 * (if b.dark then 0.2 else 0.5), b.off.Z * height * 0.45 * (0.5 + 0.5 * grow))
			b.part.CFrame = CFrame.new(pos - UP * height * 0.35 * settle)
			showPart(b.part, clamp01(settle ^ 0.8 + (if b.dark then 0.15 else 0)), floorY)
		end
		stamp(st, name or "powder", height * grow * (1 - settle))
		if k >= 1 then
			for _, b in balls do
				b.part.Transparency = 1
			end
			return false
		end
		return true
	end
end

-- The cast's soft field (the shared smoke helper), or nil when the helper is missing (the balls are the fallback).
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = floorBelow(st.origin or Vector3.zero).Y
			local ok, field = pcall(Soft.New, {
				castId = st.castId,
				quality = st.quality,
				speciesId = KIT_ID,
				floorY = floorY,
				hotTint = SNOW, -- the white-hot heart of a powder cloud is the glow sheet tinted snow (was Neon balls)
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					stats.errors += 1
					stats.lastError = "soft: " .. tostring(err)
				end,
			})
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

-- A powder cloud (retrofit G02): the same lobes, burst, rise and settle as the snow-ball cloud, each lobe now a smoke
-- emission point on the shared helper (snow lobes and blue-grey skirt lobes), one group per cloud, and a mid-tone
-- scalloped core under the larger clouds. The SnowBurst and DustSkirt bakes still fire at the burst.
local POWDER = { name = "powder", life = 0.85, rise = 0.1 }
local POWDER_CORE = SNOW:Lerp(SHADOW, 0.55)
local POWDER_SKIRT = DRIFT:Lerp(SHADOW, 0.45) -- the blue-grey skirt, lighter than SHADOW: the lift turned it navy
local function powderCloud(st, at, height, t0, life, floorY, name)
	local field = softField(st)
	if not field then
		return powderBalls(st, at, height, t0, life, floorY, name)
	end
	local key = name or "powder"
	local lobes = {}
	local n = if st.quality == "Reduced" then 7 else 9 -- points cost no parts: Reduced keeps more than the 5 balls
	for i = 1, n do
		local a = i * 2.39996
		local ring = if i == 1 then 0 else (0.35 + 0.4 * hash(i * 1.7))
		local yk = if i == 1 then 0.45 else (0.15 + 0.75 * hash(i * 3.1))
		local dark = i > n - 2 and st.quality ~= "Reduced" -- one tone at Reduced (notes: blue lobes drew navy dots)
		local hot = i <= 2
		lobes[i] = { tok = Soft.Lobe(field, if dark then POWDER_SKIRT else SNOW, hot, nil, if hot then nil else POWDER, if hot then nil else key), off = Vector3.new(math.cos(a) * ring, yk, math.sin(a) * ring), r = (if i == 1 then 0.72 else 0.44 + 0.22 * hash(i)), dark = dark }
	end
	local core = if height >= 9 then mesh(st, "DomeScallop", { material = NEON, color = POWDER_CORE, outline = false, transparency = 1 }) else nil
	local fired = false
	return function(t)
		if t < t0 then
			return true
		end
		if not fired then
			fired = true
			cue("PowderBurst", st, at)
			speciesBurst(st, "SnowBurst", { at = CFrame.new(at), size = height * 3.2, lifetime = 1.0, color = TINT })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(at), size = height * 1.4, lifetime = 0.8, color = FROSTTINT })
			end
		end
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + 0.16), 2.4)
		local settle = smooth(window(t, t0 + life * 0.5, t0 + life))
		for _, b in lobes do
			local d = b.r * height * 0.55 * (0.4 + 0.6 * grow) * (1 + 0.25 * k)
			local pos = at + Vector3.new(b.off.X * height * 0.45 * (0.5 + 0.5 * grow), b.off.Y * height * grow * (1 + 0.15 * k) + d * 0.5 * (if b.dark then 0.2 else 0.5), b.off.Z * height * 0.45 * (0.5 + 0.5 * grow))
			Soft.Place(b.tok, pos - UP * height * 0.35 * settle, d * 0.5, if k >= 1 then 0 else 1 - clamp01(settle ^ 0.8 + (if b.dark then 0.15 else 0)))
		end
		if core then
			local on = window(t, t0 + 0.12, t0 + 0.2) * (1 - window(t, t0 + life * 0.45, t0 + life * 0.7))
			if on <= 0 then
				hide(core)
			else
				local w = height * 0.42 * (0.6 + 0.4 * grow)
				core:SetSize(Vector3.new(w, height * 0.4 * grow, w))
				core:PivotTo(CFrame.new(at - UP * height * 0.35 * settle))
				show(core, 1 - on, floorY)
			end
		end
		stamp(st, name or "powder", height * grow * (1 - settle))
		return k < 1
	end
end

-- A pair of gold eyes opening in the white (own neon parts + the EyeGlint bake): at a world point, facing the camera.
local function eyePair(st, at, size, t0, t1, floorY, glint, socket)
	local eyes = { ownPart(st, BLOCK, GOLD, NEON), ownPart(st, BLOCK, GOLD, NEON) }
	-- socket: a cold blue-grey hollow in the snow behind the pair, so gold reads against the white (Q, lead review r4)
	local hollow = if socket then ownPart(st, BLOCK, SLATE, PLASTIC) else nil
	local fired = false
	return function(t)
		if t < t0 or t > t1 then
			for _, e in eyes do
				e.Transparency = 1
			end
			if hollow then
				hollow.Transparency = 1
			end
			return t < t1
		end
		if glint and not fired then
			fired = true
			speciesBurst(st, "EyeGlint", { at = CFrame.new(at), size = size * 4, lifetime = 0.8, color = GOLDTINT })
		end
		local open = easeOut(window(t, t0, t0 + 0.14), 2)
		local close = window(t, t1 - 0.12, t1)
		local toCam = towardCamera(at)
		local right = rightOf(-toCam)
		for i, e in eyes do
			local s = if i == 1 then -1 else 1
			e.Size = Vector3.new(size * 0.9, size * 0.42 * open * (1 - close) + 0.02, size * 0.2)
			e.CFrame = CFrame.lookAt(at + right * s * size * 0.75, at + right * s * size * 0.75 + toCam) * CFrame.Angles(0, 0, rad(-s * 12))
			e.Color = GOLD:Lerp(GOLD_HOT, 0.5 * (1 - window(t, t0 + 0.1, t0 + 0.4)))
			e.Transparency = fadeTo(0, law11Factor(at, floorY))
		end
		if hollow then
			hollow.Size = Vector3.new(size * 3.6, size * 1.5 * (0.3 + 0.7 * open), 0.3)
			hollow.CFrame = CFrame.lookAt(at - toCam * 0.25, at - toCam * 0.25 + toCam)
			showPart(hollow, clamp01(0.1 + close), floorY)
		end
		stamp(st, "eyes", open * (1 - close))
		return true
	end
end

-- The snow wall: panels of snow brick standing on a circle of radius r round `centre`, `height` tall, rising from the
-- floor and dropping at once. The arc toward the camera is culled (no camera inside the wall, no opaque geometry
-- between the camera and the field), so the wall closes the screen's edges and leaves a visible circle. Blue-grey
-- shade on the inner lower face is the dark value; blizzard sheets stand in front of the panels.
local function snowWallBlocks(st, centre, r, height, tRise, tUp, tDrop, tGone, floorY, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local count = opts.count or (if reduced then 18 else 30)
	local cull = opts.cull or 58 -- degrees each side of the camera direction left open
	local panels = {}
	local arc = 2 * math.pi * r / count
	for i = 1, count do
		local a = (i - 0.5) / count * math.pi * 2
		local hk = 0.82 + 0.3 * hash(i * 2.3 + (opts.seed or 0))
		local face = ownPart(st, BLOCK, if i % 3 == 0 then DRIFT else SNOW, PLASTIC)
		local shade = ownPart(st, BLOCK, SLATE, PLASTIC)
		local rim = ownPart(st, BLOCK, SNOW, NEON) -- the lit snow crest along the wall top
		panels[i] = { a = a, hk = hk, face = face, shade = shade, rim = rim, delay = hash(i * 5.1) * 0.12 }
	end
	local sheets = {}
	local fired, dropped = false, false
	return function(t)
		if t < tRise then
			return true
		end
		local camDir = towardCamera(centre)
		local camA = math.atan2(camDir.Z, camDir.X)
		if not fired then
			fired = true
			cue(opts.cue or "SnowWallRise", st, centre)
			if not reduced or opts.sheetsReduced then
				local nSheets = opts.sheets or 8
				for i = 1, nSheets do
					-- Far and side arcs only (within opts.sheetArc of the far side): a sheet near the camera washes the
					-- whole frame white (r5 Q held frames).
					local span = rad(opts.sheetArc or 100) * 2
					local a = camA + math.pi + (i - (nSheets + 1) / 2) / nSheets * math.min(span, 2 * math.pi - rad(cull * 2)) * 0.95
					local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * (r - 1.5)
					local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
					-- Emissive and core only: the wall's shaded inner band is the dark value (r2: the dark pass read as
					-- navy blotches over the white).
					local h = speciesBurst(st, "BlizzardSheet", { at = CFrame.new(p), size = height * (opts.sheetScale or 1.3), loopFor = math.max(0.5, tGone - t), color = TINT, direction = tangent, passes = { "emissive", "core" } })
					if h then
						table.insert(sheets, h)
					end
				end
			end
		end
		if t >= tDrop and not dropped then
			dropped = true
			cue(opts.dropCue or "SnowDrop", st, centre)
			for _, h in sheets do
				stopFlip(h)
			end
			if opts.dropBurst ~= false then
				for i = 1, (if reduced then 3 else 6) do
					local a = camA + math.pi + (i - 3.5) / 6 * math.pi * 1.4
					speciesBurst(st, "SnowBurst", { at = CFrame.new(centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r), size = height * 1.4, lifetime = 1.0, color = TINT })
				end
			end
		end
		local rise = easeOut(window(t, tRise, tUp), 2.2)
		local drop = smooth(window(t, tDrop, tGone))
		local any = false
		for _, p in panels do
			local da = math.abs(((p.a - camA + math.pi) % (2 * math.pi)) - math.pi)
			local culled = math.deg(da) < cull
			if culled or rise <= 0 then
				p.face.Transparency = 1
				p.shade.Transparency = 1
				p.rim.Transparency = 1
				continue
			end
			local edgeFade = clamp01((math.deg(da) - cull) / 14)
			local h = height * p.hk * easeOut(window(t, tRise + p.delay, tUp + p.delay), 2.2) * (1 - drop)
			if h < 0.2 then
				p.face.Transparency = 1
				p.shade.Transparency = 1
				p.rim.Transparency = 1
				continue
			end
			any = true
			local dir = Vector3.new(math.cos(p.a), 0, math.sin(p.a))
			local base = centre + dir * r
			local look = CFrame.lookAt(base, base - dir) -- -Z faces the centre
			p.face.Size = Vector3.new(arc * 1.12, h, 2.2)
			p.face.CFrame = look * CFrame.new(0, h * 0.5, 0.6)
			local sh = math.min(h, height * 0.32)
			p.shade.Size = Vector3.new(arc * 1.1, sh, 0.4)
			p.shade.CFrame = look * CFrame.new(0, sh * 0.5, -0.65)
			local tr = clamp01(1 - edgeFade + drop * 0.6)
			local rimH = math.min(h * 0.12, 3)
			p.rim.Size = Vector3.new(arc * 1.12, rimH, 2.4)
			p.rim.CFrame = look * CFrame.new(0, h - rimH * 0.5, 0.5)
			showPart(p.rim, clamp01(tr + 0.1), floorY)
			showPart(p.face, tr, floorY)
			showPart(p.shade, clamp01(tr + 0.35), floorY)
		end
		stamp(st, opts.name or "snowWall", height * rise * (1 - drop))
		return any or t < tGone
	end
end

-- The snow wall (retrofit G02): sixteen ArcSegment kit rings in snow brick round the circle, the same rise, per-panel
-- height and delay, near-arc cull and drop as the block panels, a second ArcSegment ring a stud inside in blue-grey at
-- a third of the height for the shaded inner band (the dark value). The lit Neon crest bar is gone: a brick kit mesh
-- cannot be Neon, and the ring's top bead carries the edge. The blizzard sheets and drop bursts are unchanged.
local RING_UNIT = 2.41443 -- ArcSegment: ring radius at native size (pivot centre to band midline)
local function snowWall(st, centre, r, height, tRise, tUp, tDrop, tGone, floorY, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	if not (Pool and MeshKitHas and MeshKitHas("ArcSegment")) then
		return snowWallBlocks(st, centre, r, height, tRise, tUp, tDrop, tGone, floorY, opts)
	end
	local cull = opts.cull or 58
	local panels = {}
	for i = 1, 16 do
		local rot = (i - 1) * math.pi / 8
		local hk = 0.82 + 0.3 * hash(i * 2.3 + (opts.seed or 0))
		local face = mesh(st, "ArcSegment", { material = PLASTIC, color = if i % 3 == 0 then DRIFT else SNOW, outline = not reduced, outlineColor = SLATE, transparency = 1 })
		-- Reduced: no shade ring and no outlines (the cast's 50-mesh budget; the r1 Q wall lost segments)
		local shade = if reduced then nil else mesh(st, "ArcSegment", { material = PLASTIC, color = SLATE, outline = false, transparency = 1 })
		panels[i] = { rot = rot, a = math.atan2(-math.cos(rot), -math.sin(rot)), hk = hk, face = face, shade = shade, delay = hash(i * 5.1) * 0.12 }
	end
	local L, Li = r / RING_UNIT, math.max(r - 1, 1) / RING_UNIT
	local sheets = {}
	local fired, dropped = false, false
	return function(t)
		if t < tRise then
			return true
		end
		local camDir = towardCamera(centre)
		local camA = math.atan2(camDir.Z, camDir.X)
		if not fired then
			fired = true
			cue(opts.cue or "SnowWallRise", st, centre)
			if not reduced or opts.sheetsReduced then
				local nSheets = opts.sheets or 8
				for i = 1, nSheets do
					local span = rad(opts.sheetArc or 100) * 2
					local a = camA + math.pi + (i - (nSheets + 1) / 2) / nSheets * math.min(span, 2 * math.pi - rad(cull * 2)) * 0.95
					local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * (r - 1.5)
					local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
					local h = speciesBurst(st, "BlizzardSheet", { at = CFrame.new(p), size = height * (opts.sheetScale or 1.3), loopFor = math.max(0.5, tGone - t), color = TINT, direction = tangent, passes = { "emissive", "core" } })
					if h then
						table.insert(sheets, h)
					end
				end
			end
		end
		if t >= tDrop and not dropped then
			dropped = true
			cue(opts.dropCue or "SnowDrop", st, centre)
			for _, h in sheets do
				stopFlip(h)
			end
			if opts.dropBurst ~= false then
				for i = 1, (if reduced then 3 else 6) do
					local a = camA + math.pi + (i - 3.5) / 6 * math.pi * 1.4
					speciesBurst(st, "SnowBurst", { at = CFrame.new(centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r), size = height * 1.4, lifetime = 1.0, color = TINT })
				end
			end
		end
		local rise = easeOut(window(t, tRise, tUp), 2.2)
		local drop = smooth(window(t, tDrop, tGone))
		local any = false
		for _, p in panels do
			local da = math.abs(((p.a - camA + math.pi) % (2 * math.pi)) - math.pi)
			local h = height * p.hk * easeOut(window(t, tRise + p.delay, tUp + p.delay), 2.2) * (1 - drop)
			if math.deg(da) < cull or rise <= 0 or h < 0.2 then
				hide(p.face)
				hide(p.shade)
				continue
			end
			any = true
			local edgeFade = clamp01((math.deg(da) - cull) / 14)
			local frame = CFrame.new(centre) * CFrame.Angles(0, p.rot, 0)
			local tr = clamp01(1 - edgeFade + drop * 0.6)
			if p.face then
				p.face:SetSize(Vector3.new(L, h, 0.29733 * L))
				p.face:PivotTo(frame)
				show(p.face, tr, floorY)
			end
			if p.shade then
				local sh = math.min(h, height * 0.32)
				p.shade:SetSize(Vector3.new(Li, sh, 0.29733 * Li))
				p.shade:PivotTo(frame)
				show(p.shade, clamp01(tr + 0.35), floorY)
			end
		end
		stamp(st, opts.name or "snowWall", height * rise * (1 - drop))
		return any or t < tGone
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

local function floorOf(st, point)
	return floorBelow(point or st.origin or Vector3.zero)
end

-- M1 · Rime rake. Four claw swipes from a crouch; each leaves three parallel frost slashes hanging in the air.
-- b1 (WAVE F-S): the right forepaw sweeps across; the slashes lie near-horizontal over the fan, 10 tall.
-- b2 (CLONES F-M): a snow copy springs from its left and rakes crosswise; a diagonal set 10 tall, the copy bursts.
-- b3 (STAMP D-S on the target): both forepaws rake down; a vertical set 11 tall and claw trenches on the floor.
-- b4 (SPIN RING 5-20, finisher): it rears and spins; four sets 14 tall stand round it, white-hot, a frost ring.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local c = st.contactAt
	local fl = floorOf(st, origin)
	local floorY = fl.Y
	if beat == 1 then
		local r = fp.radius or 24
		local at = Vector3.new(origin.X, floorY, origin.Z) + dir * r * 0.5
		local y = slashCentreY(floorY, 16, 62)
		local frame = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) - dir) -- faces back toward the caster
		addLayer(st, slashSet(st, frame, 16, 62, c, 0.18, floorY, { name = "slashB1" }))
		addLayer(st, floorClaw(st, at + dir * r * 0.15, right, r * 0.75, c, 0.4, FROST, floorY))
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			motion.rootPivot = Vector3.new(0, 0, 0)
			motion.root = CFrame.new(0, -0.35 * load, 0) * rot(-6 * load, 0, 0)
			poseAdd(motion, "foreR", rot(55, 0, -25), load)
			poseAdd(motion, "foreR", rot(30, 0, 40), strike)
			poseAdd(motion, "spine", rot(0, 14, 0), load)
			poseAdd(motion, "spine", rot(0, -18, 0), strike)
			poseAdd(motion, "head", rot(-8, 10, 0), load)
			poseAdd(motion, "head", rot(4, -16, 0), strike)
			poseAdd(motion, "earL", rot(-25, 0, 0), load + strike)
			poseAdd(motion, "earR", rot(-25, 0, 0), load + strike)
			poseAdd(motion, "tail", rot(20, -15, 0), strike)
		end
	elseif beat == 2 then
		local r = fp.radius or 27
		local root = casterRoot(st)
		local from = (root and root.Position or origin) - right * 3
		from = Vector3.new(from.X, floorY, from.Z)
		local at = Vector3.new(origin.X, floorY, origin.Z) + dir * r * 0.5 + right * 2
		local y = slashCentreY(floorY, 10, -35)
		local frame = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) - dir)
		addLayer(st, slashSet(st, frame, 10, -35, c, 0.16, floorY, { name = "slashB2" }))
		local copy = acquireLynx(st, 5.5, "copy", nil)
		addLayer(st, function(t)
			if t < st.windupAt + 0.02 then
				return true
			end
			local k = window(t, st.releaseAt - 0.04, c + 0.02)
			local pos = from:Lerp(at - dir * 2.5, k) + UP * (3.5 * 4 * k * (1 - k))
			local face = unitFlat(at - from, dir)
			copy:Pose(facing(pos, face), pounce(0.1 + 0.85 * k))
			local gone = window(t, c + 0.02, c + 0.1)
			copy:Show(clamp01(0.15 + gone + (1 - window(t, st.windupAt, st.windupAt + 0.08))), floorY, 0.6)
			stamp(st, "copyB2", 1 - gone)
			if gone >= 1 then
				releaseLynx(copy)
				return false
			end
			return true
		end)
		addLayer(st, powderCloud(st, at, 6, c + 0.03, 0.45, floorY, "powderB2"))
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
			poseAdd(motion, "spine", rot(0, -20, -8), load)
			poseAdd(motion, "spine", rot(0, 22, 6), strike)
			poseAdd(motion, "foreL", rot(50, 0, 20), load)
			poseAdd(motion, "foreL", rot(25, 0, -35), strike)
			poseAdd(motion, "head", rot(-6, -24, 0), load)
			poseAdd(motion, "head", rot(0, 20, 0), strike)
			poseAdd(motion, "tail", rot(10, 25, 0), strike)
		end
	elseif beat == 3 then
		local target = Vector3.new(origin.X, floorY, origin.Z)
		local y = slashCentreY(floorY, 11, -8)
		local frame = CFrame.lookAt(Vector3.new(target.X, y, target.Z), Vector3.new(target.X, y, target.Z) - dir)
		addLayer(st, slashSet(st, frame, 11, -8, c, 0.18, floorY, { name = "slashB3" }))
		addLayer(st, floorClaw(st, target + dir * 1.5, dir, 11, c + 0.02, 0.5, SLATE, floorY))
		addLayer(st, floorRing(st, target, 3, (fp.radius or 13.6) * 0.92, c, c + 0.3, FROST, 0.6, floorY, "ringB3"))
		burst(st, "Impact", "DustSkirt", { at = CFrame.new(target), size = 10, lifetime = 0.6, color = FROSTTINT })
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.22)
			motion.rootPivot = Vector3.new(0, 0, 1.5)
			motion.root = CFrame.new(0, 0.9 * strike - 0.3 * load, -0.8 * strike) * rot(22 * load - 18 * strike, 0, 0)
			for _, s in { "L", "R" } do
				poseAdd(motion, "fore" .. s, rot(70, 0, 0), load)
				poseAdd(motion, "fore" .. s, rot(-30, 0, 0), strike)
				poseAdd(motion, "hind" .. s, rot(-30, 0, 0), strike)
			end
			poseAdd(motion, "head", rot(20, 0, 0), load)
			poseAdd(motion, "head", rot(-25, 0, 0), strike)
			poseAdd(motion, "jaw", rot(-20, 0, 0), strike)
		end
	else
		-- Finisher: four sets stand round it in a spin, 14 tall, white-hot, a frost ring on the floor.
		local centre = Vector3.new(origin.X, floorY, origin.Z)
		local outer = fp.outer or 20
		local rr = outer * 0.6
		for i = 0, 3 do
			local a = i * math.pi / 2 + math.pi / 4
			local out = dir * math.cos(a) + right * math.sin(a)
			local at = centre + out * rr
			local roll = 20 - i * 15
			local y = slashCentreY(floorY, 14, roll)
			local frame = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) - out) -- faces the centre
			addLayer(st, slashSet(st, frame, 14, roll, c + i * 0.035, 0.2, floorY, { name = "slashFin" .. i, coreTo = SNOW, reducedSkip = i % 2 == 1 }))
		end
		addLayer(st, floorRing(st, centre, (fp.inner or 5) + 1, outer * 0.97, c, c + 0.42, FROST, 1.0, floorY, "finRing"))
		burst(st, "Energy", "Starburst", { at = CFrame.new(centre + UP * 6), size = 18, lifetime = 0.4, color = FROSTTINT })
		addLayer(st, powderCloud(st, centre, 7, c, 0.5, floorY, "finPowder"))
		st.perform = function(t, motion)
			local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.16, 0.25)
			local spin = smooth(window(t, st.releaseAt - 0.04, st.releaseAt + 0.22))
			motion.rootPivot = Vector3.new(0, 0, 0)
			motion.root = CFrame.new(0, 1.2 * (load + strike) * (1 - rec), 0) * CFrame.Angles(0, -spin * math.pi * 2, 0) * rot(30 * load + 20 * strike, 0, 0)
			for _, s in { "L", "R" } do
				poseAdd(motion, "fore" .. s, rot(80, 0, if s == "L" then -30 else 30), load + strike)
				poseAdd(motion, "hind" .. s, rot(-20, 0, 0), load)
			end
			poseAdd(motion, "head", rot(-15, 0, 0), load + strike)
			poseAdd(motion, "tail", rot(-30, 0, 0), strike)
		end
	end
end

-- E · Whiteout rake (BLINK, six D-M sets). Snow closes in round the disc (a snow wall 12 tall at the rim, near arc
-- culled, snowfall), the lynx vanishes (only gold eyes), six claw sets 26 tall cross the disc from six directions in
-- half a second, gold eyes between them; claw trenches stay on the floor; the snow drops and it reappears.
function Moves.E(st)
	local first = partFootprint(st, st.parts[1] or { index = 1 }) or st.footprint or {}
	local centre = typeof(first.origin) == "Vector3" and first.origin or (st.movement and st.movement.to) or st.aim or st.origin
	local fl = floorBelow(centre)
	centre = Vector3.new(centre.X, fl.Y, centre.Z)
	local floorY = fl.Y
	local radius = first.radius or 22
	local c = st.contactAt
	local lastAt = partAt(st, #st.parts) or (c + 0.5)
	-- Snow closes in: a wall 12 tall at the rim through the six sets, dropping after the last.
	addLayer(st, snowWall(st, centre, radius * 1.03, 12, st.windupAt + 0.05, st.releaseAt, lastAt + 0.2, lastAt + 0.45, floorY,
		{ count = if st.quality == "Reduced" then 14 else 22, cull = 62, sheets = 5, name = "eWall", cue = "SnowClosesIn", seed = 7 }))
	-- Six claw sets, each from its own direction across the disc, facing the camera within 50 degrees.
	for i = 1, math.max(1, #st.parts) do
		local part = st.parts[i]
		local pf = partFootprint(st, part) or first
		local d = unitFlat(typeof(pf.direction) == "Vector3" and pf.direction or st.direction, st.direction)
		local t0 = (part and part.at) or (c + (i - 1) * 0.1)
		local offset = d * radius * 0.28 * (if i % 2 == 0 then -1 else 1) + rightOf(d) * radius * 0.22 * (hash(i * 7.7) - 0.5)
		local at = centre + offset
		local toCam = towardCamera(at, st.direction)
		local slashRoll = math.deg(math.atan2(d:Dot(rightOf(-toCam)), 1)) * 0.9 + (if i % 2 == 0 then -35 else 35)
		local y = slashCentreY(floorY, 26, slashRoll)
		local frame = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) + toCam)
		addLayer(st, slashSet(st, frame, 26, slashRoll, t0, 0.45 - (i - 1) * 0.04, floorY, { name = "eSet" .. i, cue = "ClawSet", reducedSkip = i % 2 == 0 }))
		addLayer(st, floorClaw(st, at, d, radius * 0.7, t0 + 0.02, 1.4, SLATE, floorY))
		-- Gold eyes between the sets: the lynx is seen only as eyes, a new pair before each set.
		local eyeAt = centre + rightOf(toCam) * radius * 0.35 * (if i % 2 == 0 then 1 else -1) + UP * (7 + 4 * hash(i * 3.3)) - offset * 0.4
		addLayer(st, eyePair(st, eyeAt, 1.1, t0 - 0.12, t0 + 0.16, floorY, i == 1 or i == 4))
	end
	addLayer(st, function(t)
		if t >= c and not st.eFlash then
			st.eFlash = true
			burst(st, "Energy", "Starburst", { at = CFrame.new(centre + UP * 10), size = 30, lifetime = 0.45, color = FROSTTINT })
			if st.quality == "Full" then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = radius * 2, lifetime = 0.7, color = FROSTTINT })
			end
		end
		return t < c + 0.1
	end)
	addLayer(st, powderCloud(st, centre, 9, lastAt + 0.15, 0.7, floorY, "ePowder"))
	-- The caster's own eyes in the snow while it is unseen (avatar: at the head; pet: its body fades).
	addLayer(st, function(t)
		local p = eyePoint(st)
		if p and t >= st.windupAt + 0.1 and t <= lastAt + 0.2 and not st.casterEyes then
			st.casterEyes = true
			addLayer(st, eyePair(st, p, 0.5, st.windupAt + 0.1, lastAt + 0.25, floorY, false))
		end
		return t < lastAt + 0.3
	end)
	st.invisible = { from = st.windupAt + 0.12, to = lastAt + 0.2, fin = 0.15, fout = 0.25 }
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.5, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.5 * load, 0) * rot(-8 * load, 0, 0)
		local flurry = envelope(t, c, lastAt, 0.03, 0.08)
		local sw = math.sin((t - c) * 40)
		poseAdd(motion, "foreR", rot(60 + 30 * sw, 0, -20), flurry)
		poseAdd(motion, "foreL", rot(60 - 30 * sw, 0, 20), flurry)
		poseAdd(motion, "head", rot(-10, 0, 0), load)
		poseAdd(motion, "earL", rot(-30, 0, 0), load + strike)
		poseAdd(motion, "earR", rot(-30, 0, 0), load + strike)
		poseAdd(motion, "tail", rot(25, 0, 0), rec)
	end
end

-- F · False spoor (CLONES L-M, sweep 0.5 s). Three snow lynxes rise beside it and run the lane abreast; the left one
-- bursts into a powder cloud 14 tall a third of the way, the right one two thirds of the way; the middle one runs on
-- and fades into snow at the end. Paw prints and a frost streak stay on the lane. Slow.
function Moves.F(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin
	local dir = unitFlat(typeof(fp.direction) == "Vector3" and fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local length = fp.length or 70
	local width = fp.width or 20
	local fl = floorBelow(origin)
	local floorY = fl.Y
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local c = st.contactAt
	local sweep = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.5
	local lanes = { -width * 0.3, 0, width * 0.3 }
	local bursts = { length / 3, nil, length * 2 / 3 }
	for i, side in lanes do
		local l = acquireLynx(st, 13, "lit", if i == 2 then SLATE else SNOW) -- lit snow edge on the outer two (lead review r4)
		local burstAt = bursts[i]
		local burstT = if burstAt then c + sweep * burstAt / length else nil
		local burstPos = burstAt and (base + dir * burstAt + right * side * 0.5)
		addLayer(st, function(t)
			if t < st.windupAt then
				return true
			end
			local rise = easeOut(window(t, st.windupAt, st.releaseAt), 2)
			local run = window(t, st.releaseAt, c + sweep)
			-- The front: at release they leave the caster, at c + sweep the front reaches the lane end.
			local front = if t < c then (t - st.releaseAt) / math.max(0.01, c - st.releaseAt) * 2 else 2 + (length - 4) * window(t, c, c + sweep)
			local pos = base + dir * front + right * side + UP * (-1.5 * (1 - rise))
			local endFade = if i == 2 then window(t, c + sweep, c + sweep + 0.25) else 0
			local gone = burstT and t >= burstT + 0.02
			if gone then
				releaseLynx(l)
				return false
			end
			local pose = if run > 0 then gallop((t - st.releaseAt) * 3.2 + i * 0.3) else { crouch = 0.7 * (1 - rise) + 0.2, head = -6 }
			if run > 0 then
				pose.lift = 0.6 * math.abs(math.sin((t - st.releaseAt) * 3.2 * math.pi * 2))
			end
			l:Pose(facing(pos, dir), pose)
			l:Show(clamp01(1 - rise + endFade), floorY, 0.4)
			stamp(st, "fLynx", rise * (1 - endFade))
			if endFade >= 1 then
				releaseLynx(l)
				return false
			end
			return true
		end)
		if burstPos then
			addLayer(st, powderCloud(st, burstPos, 14, burstT, 0.75, floorY, "fCloud" .. i))
		end
	end
	-- The snow bow-wave at the front: a white-hot crescent of kicked-up snow across the lane, riding the server front
	-- (the move's leading edge carries its brightest pixels).
	local bow = mesh(st, "CrescentThin", { material = NEON, color = SNOW, outline = true, outlineColor = SLATE })
	addLayer(st, function(t)
		if not bow then
			return false
		end
		if t < c then
			hide(bow)
			return true
		end
		local k = window(t, c, c + sweep)
		local fade = window(t, c + sweep, c + sweep + 0.18)
		local front = base + dir * (2 + (length - 4) * k)
		bow:SetSize(Vector3.new(width * 0.88, 0.5, 6.5 * (1 - 0.5 * fade)))
		bow:PivotTo(CFrame.lookAt(front + UP * 0.35, front + UP * 0.35 + dir))
		show(bow, clamp01(fade), floorY)
		stamp(st, "fBow", 1 - fade)
		if fade >= 1 then
			free(st, bow)
			return false
		end
		return true
	end)
	-- Spoor: paw prints along the lane (blue-grey, alternating) and a frost streak down the middle.
	local prints = {}
	local nPrints = if st.quality == "Reduced" then 8 else 14
	for i = 1, nPrints do
		prints[i] = ownPart(st, Enum.PartType.Cylinder, SLATE, PLASTIC)
	end
	local streak = mesh(st, "CutLine", { material = NEON, color = FROST, outline = false })
	addLayer(st, function(t)
		local any = false
		for i, p in prints do
			local along = (i - 0.5) / nPrints * (length - 6) + 3
			local t0 = c + sweep * along / length
			if t < t0 then
				p.Transparency = 1
			else
				any = true
				local fade = window(t, st.tailUntil - 0.35, st.tailUntil)
				local pos = base + dir * along + right * (if i % 2 == 0 then 1.4 else -1.4)
				p.Size = Vector3.new(0.12, 1.4, 1.4)
				p.CFrame = CFrame.new(pos + UP * 0.08) * CFrame.Angles(0, 0, math.pi / 2)
				showPart(p, clamp01(0.25 + 0.75 * fade), floorY)
			end
		end
		if streak then
			local k = window(t, c, c + sweep)
			local fade = window(t, st.tailUntil - 0.4, st.tailUntil)
			local len = math.max(0.5, (length - 2) * k)
			streak:SetSize(Vector3.new(len, 0.5, 2.2))
			streak:PivotTo(CFrame.lookAt(base + dir * (1 + len * 0.5) + UP * 0.1, base + dir * (2 + len * 0.5) + UP * 0.1) * CFrame.Angles(0, math.pi / 2, 0))
			show(streak, if t < c then 1 else clamp01(0.2 + 0.8 * fade), floorY)
		end
		stamp(st, "spoor", if any then 1 else 0)
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.4 * load, 0.6 * strike) * rot(-10 * load + 6 * strike, 0, 0)
		poseAdd(motion, "head", rot(14, 0, 0), strike)
		poseAdd(motion, "jaw", rot(-15, 0, 0), strike)
		poseAdd(motion, "tail", rot(30, 0, 0), load)
		poseAdd(motion, "earL", rot(-20, 0, 15), load)
		poseAdd(motion, "earR", rot(-20, 0, -15), load)
		poseAdd(motion, "foreL", rot(-15, 0, 0), strike)
		poseAdd(motion, "foreR", rot(-15, 0, 0), strike)
	end
end

-- R · Twin blind (CLONES F-M). Two snow lynxes 12 long crouch at the fan's two edges (gold eyes), pounce on release,
-- arc 17 tall and cross over the fan's middle as an X of claw slashes 18 tall flares there, then land on the far sides
-- and break into powder (the snow copies stand where they land). Stun.
function Moves.R(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin
	local dir = unitFlat(typeof(fp.direction) == "Vector3" and fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) * 0.5)
	local fl = floorBelow(origin)
	local floorY = fl.Y
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local cross = base + dir * radius * 0.55
	local c = st.contactAt
	local starts = {}
	for i, s in { -1, 1 } do
		local a = s * half * 0.88
		starts[i] = base + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.62
	end
	for i, s in { -1, 1 } do
		local from = starts[i]
		local land = cross + right * (-s) * radius * 0.2 -- copies stand at cross +- right * 6.4
		local l = acquireLynx(st, 13, "snow", SLATE)
		local face = unitFlat(land - from, dir)
		local launchT = math.max(st.windupAt + 0.15, c - 0.3) -- the pounce leaves during the wind-up, crosses at contact
		local landT = c + 0.25
		addLayer(st, eyePair(st, from + UP * 8.2 + face * 6.0, 0.9, st.windupAt + 0.02, launchT + 0.05, floorY, i == 1))
		addLayer(st, function(t)
			if t < st.windupAt then
				return true
			end
			local appear = easeOut(window(t, st.windupAt, st.windupAt + 0.12), 2)
			local k = window(t, launchT, landT)
			local pos = from:Lerp(land, smooth(k) * 0.4 + k * 0.6) + UP * (10 * 4 * k * (1 - k))
			l:Pose(facing(pos, face), if k > 0 then pounce(0.15 + 0.7 * k) else { crouch = 0.8, head = -4 })
			local gone = window(t, landT + 0.05, landT + 0.15)
			l:Show(clamp01(1 - appear + gone), floorY, 0.5 + 0.5 * envelope(t, launchT - 0.1, c + 0.05, 0.05, 0.1))
			stamp(st, "rLynx", 13 * appear * (1 - gone) + 10 * 4 * k * (1 - k))
			if gone >= 1 then
				releaseLynx(l)
				return false
			end
			return true
		end)
		addLayer(st, powderCloud(st, land, 7, landT + 0.05, 0.55, floorY, "rLand" .. i))
	end
	-- The X of claw slashes where they cross, standing, 18 tall, white-hot core over frost; a frost X on the floor.
	local x = mesh(st, "CutX", { material = NEON, color = SNOW, outline = true, outlineColor = SLATE })
	local xBody = mesh(st, "CutX", { material = NEON, color = FROST, outline = false, transparency = 0.3 })
	local floorX = mesh(st, "CutX", { material = NEON, color = SLATE, outline = false })
	addLayer(st, function(t)
		if t < st.releaseAt then
			hide(x)
			hide(xBody)
			hide(floorX)
			return true
		end
		if t >= c and not st.rFired then
			st.rFired = true
			cue("TwinCross", st, cross)
			speciesBurst(st, "FrostRake", { at = CFrame.lookAt(cross + UP * 11, cross + UP * 11 + towardCamera(cross, dir)), size = 36, lifetime = 0.6, color = FROSTTINT })
			burst(st, "Energy", "Starburst", { at = CFrame.new(cross + UP * 11), size = 26, lifetime = 0.4, color = FROSTTINT })
			if st.quality == "Full" then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(cross), size = radius * 1.2, lifetime = 0.7, color = FROSTTINT })
			end
		end
		local grow = easeOut(window(t, st.releaseAt, c + 0.02), 2) -- the X opens as the lynxes leave and is full as they cross
		local fade = window(t, c + 0.35, c + 0.75)
		local toCam = towardCamera(cross, dir)
		local frame = CFrame.lookAt(cross + UP * 11.15, cross + UP * 11.15 + toCam)
		local s = 22 * (0.4 + 0.6 * grow)
		if x then
			x:SetSize(Vector3.new(s, s, s * 0.04))
			x:PivotTo(frame)
			show(x, clamp01(fade ^ 1.2), floorY)
		end
		if xBody then
			xBody:SetSize(Vector3.new(s * 1.12, s * 1.12, s * 0.05))
			xBody:PivotTo(frame * CFrame.new(0, 0, 0.2))
			show(xBody, clamp01(0.3 + 0.7 * fade), floorY)
		end
		if floorX then
			local fs = radius * 0.7 * grow
			floorX:SetSize(Vector3.new(fs, fs, 0.1))
			floorX:PivotTo(CFrame.lookAt(cross + UP * 0.12, cross + UP * 1.12, dir))
			show(floorX, clamp01(0.2 + 0.8 * window(t, c + 0.5, st.tailUntil)), floorY)
		end
		stamp(st, "rX", s * (1 - fade))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike, rec = swingWeights(t, st.windupAt, st.releaseAt, 0.25, 0.3)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.45 * load, 0) * rot(-12 * load, 0, 0)
		poseAdd(motion, "head", rot(-6, 0, 0), load)
		poseAdd(motion, "head", rot(12, 0, 0), strike)
		poseAdd(motion, "earL", rot(-30, 20, 0), load + strike)
		poseAdd(motion, "earR", rot(-30, -20, 0), load + strike)
		poseAdd(motion, "jaw", rot(-25, 0, 0), strike)
		poseAdd(motion, "tail", rot(35, 0, 0), strike)
		poseAdd(motion, "foreL", rot(25, 0, 0), load)
		poseAdd(motion, "foreR", rot(25, 0, 0), load)
		poseAdd(motion, "hindL", rot(30, 0, 0), load)
		poseAdd(motion, "hindR", rot(30, 0, 0), load)
	end
end

-- Q · Vanishing pride (CLONES, MULTI on the D-XL field). A blizzard: a snow wall 50 tall rises round the field (r 43,
-- the arc toward the camera culled, blizzard sheets standing in front of it) and closes the edges of the screen to white
-- round a visible circle (a frost ring on the floor at the field edge). Gold eyes open in the wall: two, six, twenty.
-- The pride pounces from all sides in three waves (6, 6, 8; blue-grey shadowed snow lynxes 12 long), each landing on
-- its server part; then one lynx 40 long crosses the whole field left to right on the last part's sweep. The snow drops
-- at once and the field is empty and still.
function Moves.Q(st)
	local fpAll = st.footprint or {}
	local p1 = partFootprint(st, st.parts[1] or { index = 1 }) or fpAll
	local centre = typeof(p1.origin) == "Vector3" and p1.origin or st.aim or st.origin
	local fl = floorBelow(centre)
	local floorY = fl.Y
	centre = Vector3.new(centre.X, floorY, centre.Z)
	local dir = st.direction
	local right = rightOf(dir)
	local R = 40
	local WALL_R = 43
	local reduced = st.quality == "Reduced"
	local c = st.contactAt
	local t1, t2, t3 = partAt(st, 1), partAt(st, 2), partAt(st, 3)
	local giant = st.parts[4]
	local tg = (giant and giant.at) or (c + 1.35)
	local gSweep = (giant and giant.sweep and giant.sweep.duration) or 0.5
	local dropAt = tg + gSweep + 0.12
	local w0 = st.windupAt
	-- The blizzard wall and the visible circle.
	addLayer(st, snowWall(st, centre, WALL_R, 50, w0, w0 + 0.55, dropAt, dropAt + 0.22, floorY,
		{ count = 36, cull = 40, sheets = if reduced then 5 else 7, sheetArc = 95, sheetScale = 1.0, sheetsReduced = true, name = "qWall", cue = "BlizzardCloses", dropCue = "SnowDrops", seed = 3 }))
	addLayer(st, floorRing(st, centre, R * 0.96, R * 1.0, w0 + 0.3, dropAt + 0.3, FROST, 1.1, floorY, "qCircle"))
	-- The field inside the circle dims to snow-grey (world-space floor disc, inside the D-XL edge), so the arena's lime
	-- floor no longer dominates the held frame (lead review r4).
	local floorDisc = ownPart(st, Enum.PartType.Cylinder, Color3.fromRGB(96, 108, 130), PLASTIC)
	addLayer(st, function(t)
		local k = smooth(window(t, w0 + 0.1, w0 + 0.6)) * (1 - smooth(window(t, dropAt, dropAt + 0.3)))
		if k <= 0.01 then
			floorDisc.Transparency = 1
			return t < dropAt + 0.3
		end
		floorDisc.Size = Vector3.new(0.15, 2 * R * 0.97, 2 * R * 0.97)
		floorDisc.CFrame = CFrame.new(centre + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
		-- Enemy warnings win over the whole disc: any live warning under it (centre or 16 rim/mid samples) fades the disc
		-- to the warning opacity, so a warning anywhere in the field stays readable.
		local w = law11Factor(centre, floorY)
		for j = 0, 7 do
			local ang = j * math.pi / 4
			local o = Vector3.new(math.cos(ang), 0, math.sin(ang))
			w = math.min(w, law11Factor(centre + o * R * 0.5, floorY), law11Factor(centre + o * R * 0.9, floorY))
		end
		floorDisc.Transparency = fadeTo(clamp01(1 - 0.85 * k), w)
		stamp(st, "qFloor", k)
		return true
	end)
	-- Eyes open in the white: 2, then 6, then 20, on the far and side arcs, 4-30 studs up.
	local camDir = towardCamera(centre, dir)
	local camA = math.atan2(camDir.Z, camDir.X)
	local eyeSlots = {}
	for i = 1, 20 do
		local u = ((i * 0.618034) % 1)
		local a = camA + math.pi + (u - 0.5) * rad(360 - 2 * 48)
		local h = 6 + 22 * ((i * 0.381966 + 0.2) % 1)
		local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * (WALL_R - 1.6) + UP * h
		local openAt = if i <= 2 then w0 + 0.45 elseif i <= 6 then w0 + 0.75 else w0 + 1.0 + (i - 7) * 0.012
		eyeSlots[i] = { a = a, p = p, h = h }
		if not reduced or i <= 6 then
			addLayer(st, eyePair(st, p, 3.0, openAt, dropAt, floorY, i <= 2 or i == 7 or i % 4 == 0, true))
		end
	end
	-- The pride: waves of 6, 6, 8 from the eye slots' feet, landing on their server parts.
	local waves = { { from = 1, n = 6, at = t1, land = 30 }, { from = 7, n = 6, at = t2, land = 18 }, { from = 13, n = 8, at = t3, land = 7 } }
	local FLIGHT = 0.5 -- long, high pounces so each wave is airborne and large in frame
	for w, wave in waves do
		for j = 1, wave.n do
			local slot = eyeSlots[wave.from + j - 1]
			if reduced and j % 2 == 0 then
				continue
			end
			local fromDir = Vector3.new(math.cos(slot.a), 0, math.sin(slot.a))
			local from = centre + fromDir * (WALL_R - 2)
			local landDir = (fromDir + rightOf(fromDir) * (hash(w * 11 + j) - 0.5) * 0.5).Unit
			local land = centre + landDir * wave.land * (0.8 + 0.4 * hash(j * 3.7 + w))
			local face = unitFlat(land - from, -fromDir)
			local tl = wave.at
			local l = acquireLynx(st, 12, "shadow", nil)
			addLayer(st, function(t)
				if t < tl - FLIGHT - 0.15 then
					return true
				end
				local appear = window(t, tl - FLIGHT - 0.15, tl - FLIGHT)
				local k = window(t, tl - FLIGHT, tl)
				local pos = from:Lerp(land, k) + UP * (16 * 4 * k * (1 - k)) -- high arcs: the pride reads against the wall
				local gone = window(t, tl + 0.5, tl + 0.7) -- they hold the landing crouch into the next wave
				l:Pose(facing(pos, face), if k < 1 then pounce(0.12 + 0.76 * k) else pounce(0.9 + 0.1 * window(t, tl, tl + 0.15)))
				l:Show(clamp01(1 - appear + gone), floorY, 0.8)
				stamp(st, "pride" .. w, 12 * appear * (1 - gone))
				if gone >= 1 then
					releaseLynx(l)
					return false
				end
				return true
			end)
			if not reduced or j <= 2 then
				addLayer(st, powderCloud(st, land, 6, tl + 0.18, 0.5, floorY, "prideLand" .. w))
			end
		end
		addLayer(st, function(t)
			if t >= wave.at and not st["wave" .. w] then
				st["wave" .. w] = true
				cue("PrideWave", st, centre)
				if not reduced then
					-- a thin blue-grey ring where the wave lands (no white floor wash: review lesson)
					burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = wave.land * 2.2, lifetime = 0.6, color = { emissive = SHADOW, core = FROST, dark = SLATE } })
				end
			end
			return t < wave.at + 0.05
		end)
	end
	-- The great lynx, 40 long, crossing the whole field on the last part's lane (left to right across the camera).
	local gfp = partFootprint(st, giant or { index = 4 })
	local gDir = unitFlat(gfp and typeof(gfp.direction) == "Vector3" and gfp.direction or right, right)
	local gFrom = (gfp and typeof(gfp.origin) == "Vector3") and Vector3.new(gfp.origin.X, floorY, gfp.origin.Z) or (centre - right * R)
	local gLen = (gfp and gfp.length) or 80.75
	local big = acquireLynx(st, 40, "snow", SLATE)
	addLayer(st, function(t)
		if t < tg - 0.5 then
			return true
		end
		local appear = window(t, tg - 0.5, tg - 0.15)
		local k = window(t, tg, tg + gSweep)
		-- It leaves the wall crouched and runs the field in two long low strides (kept under the follow camera's top
		-- edge: r1's single 22-stud bound lifted the head out of frame), landing at the far side.
		local along = -6 + (gLen + 2) * k
		local pos = gFrom + gDir * along + UP * (2.5 * math.abs(math.sin(k * math.pi * 2.5)))
		local gone = window(t, tg + gSweep + 0.05, tg + gSweep + 0.2)
		local stride = gallop(k * 2.5 + 0.25)
		stride.head = -14
		stride.pitch = (stride.pitch or 0) - 5
		stride.crouch = 0.35 -- a low stalking run: keeps the 40-long body under the frame top
		big:Pose(facing(pos, gDir), if k <= 0 then { crouch = 0.6 * appear, head = -6 } else stride)
		big:Show(clamp01(1 - appear + gone), floorY, 1)
		stamp(st, "giant", 40 * appear * (1 - gone))
		if t >= tg and not st.giantFired then
			st.giantFired = true
			cue("GreatLynx", st, pos)
			burst(st, "Impact", "SkidDust", { at = CFrame.new(gFrom), size = 30, lifetime = 0.8, color = FROSTTINT, direction = gDir })
		end
		if gone >= 1 then
			releaseLynx(big)
			return false
		end
		return true
	end)
	addLayer(st, powderCloud(st, gFrom + gDir * gLen * 0.98, 16, tg + gSweep, 0.7, floorY, "giantLand"))
	-- The drop: one sheet of white settles and the field is empty.
	addLayer(st, function(t)
		if t >= dropAt and not st.qDrop then
			st.qDrop = true
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = R * 1.2, lifetime = 0.9, color = FROSTTINT })
		end
		return t < dropAt + 0.05
	end)
	st.invisible = { from = w0 + 0.35, to = dropAt, fin = 0.3, fout = 0.2 }
	addLayer(st, function(t)
		local p = eyePoint(st)
		if p and not st.casterEyes and t >= w0 + 0.3 then
			st.casterEyes = true
			addLayer(st, eyePair(st, p, 0.5, w0 + 0.3, dropAt, floorY, false))
		end
		return t < dropAt
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, w0, w0 + 0.5))
		local after = smooth(window(t, dropAt, dropAt + 0.4))
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.55 * load * (1 - after), 0) * rot(-10 * load * (1 - after), 0, 0)
		poseAdd(motion, "head", rot(-12, 0, 0), load * (1 - after))
		poseAdd(motion, "earL", rot(-35, 0, 10), load * (1 - after))
		poseAdd(motion, "earR", rot(-35, 0, -10), load * (1 - after))
		poseAdd(motion, "tail", rot(30, 0, 0), after)
		for _, s in { "L", "R" } do
			poseAdd(motion, "fore" .. s, rot(30, 0, 0), load * (1 - after))
			poseAdd(motion, "hind" .. s, rot(40, 0, 0), load * (1 - after))
		end
	end
end

-- ── The hook: snow copies (CastVerb "Stun" with field.kind "SnowCopy") ─────────────────────────────────────
-- Each copy is a crouched snow lynx statue at its field's centre, faint gold eyes, a frost ring marking its stun disc;
-- it stands exactly until field.expiresAt on the server clock (outliving its cast) and crumbles into powder. An enemy
-- that touches it (a Stun tick naming the field) breaks a puff of powder off it.
local copies = {} -- field id -> copy
local ownCasts = {} -- castIds this module accepted (a field event names an S29 cast even after it ended)

local function plantCopy(payload)
	local field = payload.field
	local fpd = field.footprint
	if type(fpd) ~= "table" or typeof(fpd.origin) ~= "Vector3" or copies[field.id] then
		return
	end
	local now = serverNow()
	local expiresAt = tonumber(field.expiresAt) or (now + (tonumber(field.duration) or 4))
	local fl = floorBelow(fpd.origin)
	local at = Vector3.new(fpd.origin.X, fl.Y, fpd.origin.Z)
	local face = typeof(fpd.direction) == "Vector3" and unitFlat(fpd.direction) or Vector3.new(0, 0, -1)
	local radius = tonumber(fpd.radius) or 5
	local l = acquireLynx(nil, 7, "copy", nil)
	local ring = nil
	if Pool and Pool.Acquire then
		local ok, h = pcall(Pool.Acquire, "RingTorus", { material = NEON, color = FROST, outline = false, castId = "s29copy" .. tostring(field.id), quality = "Reduced", lifetime = expiresAt - now + 2, cframe = CFrame.new(0, -4096, 0) })
		ring = if ok and type(h) == "table" then h else nil
	end
	copies[field.id] = { id = field.id, lynx = l, ring = ring, at = at, face = -face, radius = radius, bornAt = now, expiresAt = expiresAt, floorY = fl.Y, puffs = 0, castId = payload.castId }
	stats.copies += 1
	speciesBurst(nil, "SnowBurst", { at = CFrame.new(at), size = 14, lifetime = 0.8, color = TINT }, "s29copy")
end

local function stepCopies(now)
	for id, cp in copies do
		local born = window(now, cp.bornAt, cp.bornAt + 0.3)
		local crumble = window(now, cp.expiresAt - 0.3, cp.expiresAt)
		local hit = cp.hitAt and envelope(now, cp.hitAt, cp.hitAt + 0.35, 0.03, 0.3) or 0
		cp.lynx:Pose(facing(cp.at, cp.face), { crouch = 0.55, head = -4 + 10 * hit, lift = -0.4 * crumble * 3 })
		cp.lynx:Show(clamp01(0.08 + (1 - born) + crumble + 0.2 * hit), cp.floorY, 0.35 + 0.65 * hit)
		if cp.ring then
			cp.ring:SetSize(Vector3.new(2 * cp.radius, 0.35, 2 * cp.radius))
			cp.ring:PivotTo(CFrame.new(cp.at + UP * 0.2))
			show(cp.ring, clamp01(0.35 + 0.65 * (1 - born) + crumble - 0.3 * hit), cp.floorY)
		end
		if now >= cp.expiresAt - 0.3 and not cp.crumbled then
			cp.crumbled = true
			speciesBurst(nil, "SnowBurst", { at = CFrame.new(cp.at), size = 12, lifetime = 0.8, color = TINT }, "s29copy")
		end
		if now >= cp.expiresAt then
			releaseLynx(cp.lynx)
			if cp.ring then
				pcall(function()
					cp.ring:Release()
				end)
			end
			copies[id] = nil
			stats.copies -= 1
		end
	end
end

local function copyStruck(payload)
	local cp = copies[payload.field]
	if not cp then
		return
	end
	cp.hitAt = serverNow()
	cp.puffs += 1
	cue("CopyStruck", nil, cp.at)
	speciesBurst(nil, "SnowBurst", { at = CFrame.new(cp.at), size = 10, lifetime = 0.7, color = TINT }, "s29copy")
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
	ownCasts[payload.castId] = true
	task.delay(30, function()
		ownCasts[payload.castId] = nil
	end)
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	local fn = Moves[st.slot]
	if st.kind == "avatar" then
		-- Hand-side: frost leaves the casting hand at release (the avatar's body belongs to the universal clip).
		addLayer(st, function(t)
			if t >= st.releaseAt and not st.handFired then
				st.handFired = true
				if handPoint(st) then
					burst(st, "Energy", "MuzzleFlare", { at = function()
						local p = handPoint(st)
						return CFrame.new(p or Vector3.zero)
					end, size = if st.slot == "M1" then 4 else 7, lifetime = 0.35, color = FROSTTINT })
				end
			end
			return t < st.releaseAt + 0.05
		end)
	end
	if fn then
		local ok, err = pcall(fn, st)
		if not ok then
			noteError(err)
			warn("[S29] " .. tostring(err))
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
	if kind == "CastVerb" then
		if payload.verb == "Stun" and ownCasts[payload.castId] then
			if type(payload.field) == "table" and payload.field.kind == "SnowCopy" then
				plantCopy(payload)
			elseif type(payload.targets) == "table" and #payload.targets > 0 then
				local t1 = payload.targets[1]
				if type(t1) == "table" and t1.phase == "field" and t1.field ~= nil then
					copyStruck({ field = t1.field })
				end
			end
		end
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
S29.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by the gate tool).
S29.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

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
		if st.kind == "pet" and (st.perform or st.invisible) then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and model.PrimaryPart then
				if st.perform then
					local motion = petMotions[model] or {}
					petMotions[model] = motion
					local ok, err = pcall(st.perform, t, motion)
					if not ok then
						noteError(err)
					end
				end
				if st.invisible then
					local inv = st.invisible
					local hiddenK = envelope(t, inv.from, inv.to, inv.fin, inv.fout)
					setPetVisibility(model, 1 - hiddenK)
				end
			end
		end
	end
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPerformance, model, motion)
		local us = (os.clock() - p0) * 1e6
		S29.Stats.poseMicros += us
		S29.Stats.poseFrames += 1
		S29.Stats.poseMaxMicros = math.max(S29.Stats.poseMaxMicros, us)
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
		if st.soft then
			local ok, err = pcall(Soft.Flush, st.soft, st.t)
			if not ok then
				noteError(err)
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
	if not S29.frozen then
		local ok, err = pcall(stepCopies, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S29.Start()
	if started then
		return
	end
	started = true
	S29.connections = {}
	RunService:BindToRenderStep("S29SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S29.stopped then
			return
		end
		S29.connections[#S29.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off are warmed
	-- when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "MuzzleFlare" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockRingGround" }, { "Impact", "SkidDust" }, { "Impact", "DustColumn" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "SnowBurst", "FrostRake", "BlizzardSheet", "EyeGlint" } do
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

function S29.Debug()
	local live = {}
	for id, st in casts do
		local partsN = 0
		for _ in st.own do
			partsN += 1
		end
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			flips = #st.flips, own = partsN, meshes = meshN, lynxes = #st.lynxes })
	end
	local copyN = 0
	for _ in copies do
		copyN += 1
	end
	return { stats = stats, live = live, copies = copyN, lynxFree = #lynxFree, species = Species ~= nil, rig = (function()
		local model = player and companionModel(player.UserId)
		local rig = model and rigOf(model)
		return rig and rig.kind or "none"
	end)() }
end

-- Studio capture helper: wait for the next S29 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S29.WaitFreeze(slot, field, offset, kind, timeout)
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
		S29.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S29.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S29.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S29.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S29.Thaw()
	S29.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy and require a fresh clone whose Source the command bar has set.
function S29.Stop()
	S29.stopped = true
	RunService:UnbindFromRenderStep("S29SpeciesLayers")
	for _, conn in S29.connections or {} do
		conn:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id, cp in copies do
		releaseLynx(cp.lynx)
		if cp.ring then
			pcall(function()
				cp.ring:Release()
			end)
		end
		copies[id] = nil
	end
	for _, l in lynxFree do
		l.model:Destroy()
	end
	table.clear(lynxFree)
end

function S29.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S29.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S29StudioBridge")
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
function S29.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio bench: re-pose cost of n S29 bodies with a full cast pose (the re-pose is per S29 body only).
function S29.Bench(n, frames)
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
			local motion = { rootPivot = Vector3.zero, root = CFrame.new(0, 0.5, 0) * rot(12, 0, 0) }
			poseAdd(motion, "head", rot(-20, 15, 5), 1)
			poseAdd(motion, "spine", rot(5, -10, 0), 1)
			for _, sd in { "L", "R" } do
				poseAdd(motion, "fore" .. sd, rot(40, 0, 0), 1)
				poseAdd(motion, "hind" .. sd, rot(-15, 0, 0), 1)
				poseAdd(motion, "ear" .. sd, rot(-20, 0, 0), 1)
			end
			poseAdd(motion, "tail", rot(20, 10, 0), 1)
			applyPerformance(m, motion)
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

S29.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S29StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S29StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S29[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S29.Start()

return S29
