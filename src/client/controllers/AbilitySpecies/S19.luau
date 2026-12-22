--!nonstrict
-- S19 Snowlens species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s19-1130).
--
-- Kit: Shared.Pets.AbilityKits.S19 (roster-3 "S19 Snowlens": optic beams, Tier 2, Heavy, moon white and indigo).
-- Plumbing from the batch 1 S05 module (cast state, layers, pooled meshes, flipbooks, stage log, Studio entry points,
-- cast-clock endings G19, law 11 per-part fade), which copies S35/S50; the pet performance uses S13's skinned body-plan
-- seam on SnowlensRig: performance channels map to bones with weights and multiply onto the bones BodyPlanPose drives,
-- in PetController setBone's model-pivot basis, at RenderPriority.Character + 2. Beams follow S02's BEAM (a hot core,
-- a wider glow and flashes at both ends).
-- This module draws what is Snowlens's own on top of the Cast Director's shared spectacle stack: the ice lenses (the
-- thrown lens shards, the focus lens 50 up, the tipping defocus lens, the three stacked Diopter lenses and the hook's
-- hovering lens), the beams and cones of light, the ice star, the ghost ice walls and the solid wall, the night, the
-- moon, the spiral welding-arc beam and its frozen floor, the Niagara layers (AbilityFlipbookPlayer: shared Energy and
-- Impact bakes plus the species bakes in Shared.Vfx.S19SnowlensNiagara, library "Snowlens") and the owl's performance.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S19 holds a small ice lens on that clip's
-- casting hand and fires the avatar's beams from it.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S19". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Hook "Focus" (server op `lens`): ground Mark CastVerbs carry each planted lens (echo id, floor point, radius,
-- lifetime, lens = true). One lens hovers per caster (avatar or pet) for its lifetime, 16 studs up, with a faint cone of
-- light down to the strike disc, faded through GroundReaction.WarningFactor. A cast whose part holds the lens strikes
-- under it: abilityKit.hook.lens.under names those parts at acceptance, so the focused beam lands on the part's own
-- server time (a strike event the client did not predict is drawn when it arrives). The lens glides to where each
-- planting cast last attacked.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at/endsAt,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop and gate holds pause them. Casts end on the cast clock (G19),
-- never on a real-time safety net. Hook lenses outside casts run on server time.
-- Ownership in motion: the hand lens, the eye glow and the beams' start follow the casting socket every frame (the
-- pet's EyeL/EyeR beam sockets and WristL/R for the M1 throws, the avatar's right hand); thrown lens shards leave it at
-- release and hover at their server positions; the focus lens, stars, walls and the spiral are planted on the server's
-- footprint parts.
-- Law 11: after the layers pose a cast, every pooled mesh and own part whose column reaches a live enemy warning keeps
-- at most GroundReaction's warning opacity (S13 law11Pass, column clamped to the floor).
--
-- Studio test entry: S19.Debug(), S19.LayerLog(), S19.WaitFreeze(), S19.Stats through the S19StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S19 = {}

local KIT_ID = "S19"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic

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
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local PetsFolder = SharedFolder:WaitForChild("Pets")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local BodyPlanPose = optional(PetsFolder, "BodyPlanPose")
local LIB = "Snowlens" -- species Niagara library (S19SnowlensNiagara, registered here)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S19SnowlensNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Snowlens = lib.Snowlens or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(250, 252, 255) -- kit core: welding-arc white
local ICE = Color3.fromRGB(206, 214, 255) -- kit accent: pale lens ice (moonlit, never cyan)
local INDIGO = Color3.fromRGB(104, 96, 236) -- kit saturated: lens indigo-violet
local INDIGO_HOT = Color3.fromRGB(176, 170, 255) -- lit indigo (glows, rims)
local DARK = Color3.fromRGB(30, 26, 78) -- kit dark: night indigo (alpha haze, outline shells)
-- F fan light ribbons (G05 retrofit): base transparency of the sloped sheet and the floor glare, and the lit
-- ribbons' emission and brightness (tuned against the Neon wedges they replace).
local FAN_SHEET, FAN_GLARE = 0.55, 0.06
local FAN_EMISSION, FAN_BRIGHTNESS = 0.6, 4
local NIGHT = Color3.fromRGB(44, 38, 104) -- lit night haze
local MOON = Color3.fromRGB(255, 214, 140) -- kit complement: moon gold (rims only)
local MOONFACE = Color3.fromRGB(255, 249, 232)
local ICETINT = { emissive = ICE, core = CORE, dark = DARK }
local INDIGOTINT = { emissive = INDIGO_HOT, core = CORE, dark = DARK }

local casts = {} -- castId -> state
local lenses = {} -- caster key -> hook lens
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	lenses = 0, lensMoves = 0, strikes = 0, strikesPredicted = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S19/audio-cues.md lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S19.SetAudioHook(fn)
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

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- A frame whose +Y is `normal` (lenses, discs), turned `spin` radians about it.
local function frameUp(position, normal, spin)
	local n = if normal.Magnitude > 1e-4 then normal.Unit else UP
	local ref = if math.abs(n.Y) < 0.95 then UP else Vector3.xAxis
	local r = ref:Cross(n).Unit
	local b = n:Cross(r).Unit
	local cf = CFrame.fromMatrix(position, r, n, -b)
	return if spin then cf * CFrame.Angles(0, spin, 0) else cf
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

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after windupAt.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 or not st.windupAt then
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
		log.layers[name] = { first = rel, peak = rel, last = rel, peakAmount = amount }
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
	opts.cframe = opts.cframe or PARK
	if opts.outline == nil then
		opts.outline = false
	end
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

local function put(h, size, frame, transparency)
	if not h then
		return
	end
	h:SetSize(size)
	h:PivotTo(frame)
	h:SetTransparency(transparency)
end

-- A BeamCylinder (pivot at its base, along +Y) from a to b, `width` across.
local function span(h, a, b, width, transparency)
	if not h then
		return
	end
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then
		h:SetTransparency(1)
		return
	end
	h:SetSize(Vector3.new(width, len, width))
	h:PivotTo(CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0))
	h:SetTransparency(transparency)
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or ICETINT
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

-- Species bakes, with a shared stand-in only while the species sheets are not loaded (the Niagara take is pending).
local FALLBACK = {
	FrostStar = { "Energy", "Starburst" },
	FrostBurst = { "Impact", "ImpactFlash" },
	MoonRays = { "Energy", "EnergyMotes" },
}
local function speciesBurst(st, effect, opts, poolId)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts, poolId)
	end
	local alt = FALLBACK[effect]
	if alt then
		return burst(st, alt[1], alt[2], opts, poolId)
	end
	return nil
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	local look = flat(camera.CFrame.Position - position)
	if look.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + look)
end

-- ── Own parts (anchors, fan wedges, light holders), folder S19Props ─────────────────────────────────────
local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S19Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local function ownPart(st, shape, color, material, size, class)
	local cap = if st.quality == "Reduced" then 50 else 100
	st.own = st.own or {}
	if #st.own >= cap then
		return nil
	end
	local p = Instance.new(class or "Part")
	p.Name = "S19Fx"
	if p:IsA("Part") then
		p.Shape = shape or Enum.PartType.Ball
	end
	p.Color = color or ICE
	p.Material = material or NEON
	p.Size = size or Vector3.one
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.CFrame = PARK
	p.Parent = propParent()
	table.insert(st.own, p)
	return p
end

-- Two invisible anchor parts with attachments, for a Roblox Beam (Flip.Beam) between moving points.
local function beamAnchors(st)
	local a = ownPart(st, Enum.PartType.Block, CORE, PLASTIC, Vector3.one * 0.2)
	local b = ownPart(st, Enum.PartType.Block, CORE, PLASTIC, Vector3.one * 0.2)
	if not (a and b) then
		return nil
	end
	local a0 = Instance.new("Attachment")
	a0.Parent = a
	local a1 = Instance.new("Attachment")
	a1.Parent = b
	return { a = a, b = b, a0 = a0, a1 = a1 }
end

local function flipBeam(st, anchors, width, color, duration)
	if not (Flip and Flip.Beam and anchors) then
		return nil
	end
	local ok, h = pcall(Flip.Beam, "Energy", "BeamStrip", anchors.a0, anchors.a1, {
		width = width, textureSpeed = 2.4, color = color or ICETINT, quality = st.quality, castId = st.castId,
		speciesId = KIT_ID, duration = duration,
	})
	if ok and h then
		table.insert(st.flips, h)
		return h
	end
	return nil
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

local socketCache = setmetatable({}, { __mode = "k" })
local function socketOf(model, name)
	local cache = socketCache[model]
	if not cache then
		cache = {}
		socketCache[model] = cache
	end
	local s = cache[name]
	if s == nil or (s and not s.Parent) then
		s = model:FindFirstChild(name, true) or false
		cache[name] = s
	end
	if not s then
		return nil
	end
	if s:IsA("Bone") then
		return s.TransformedWorldCFrame.Position
	elseif s:IsA("Attachment") then
		return s.WorldPosition
	end
	return nil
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

-- The casting socket: "eyes" (between the EyeL/EyeR beam sockets), "wingL"/"wingR" (the wrist tips) or "beak" of the
-- pet; the avatar's right hand for every socket.
local SOCKETS = { eyes = { "EyeL", "EyeR" }, wingL = { "WristL" }, wingR = { "WristR" }, beak = { "BeakTip" } }
local function castSocket(st, which)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		if model then
			local names = SOCKETS[which or "eyes"] or SOCKETS.eyes
			local sum, n = Vector3.zero, 0
			for _, name in names do
				local p = socketOf(model, name)
				if p then
					sum += p
					n += 1
				end
			end
			if n > 0 then
				return sum / n
			end
			local p = socketOf(model, "CastOrigin")
			if p then
				return p
			end
			if model.PrimaryPart then
				return model.PrimaryPart.Position + UP * 3
			end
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

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorBelow(position)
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
	rayParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, rayParams)
	return if hit then hit.Position else position
end

-- ── Cast performance: SnowlensRig (skinned body-plan bird, S13 seam) ─────────────────────────────────────
-- Performance data is keyed by anatomical channel; CHANNELS maps each channel to rig bones with weights, so a later
-- retarget is only a map edit. Deltas are model space (-Z forward, +X right): positive pitch raises the front of a
-- part (beak up), positive yaw turns left, positive roll tips the top of a part toward -X (the owl's left). A wing
-- raise is roll -a on WingL and +a on WingR; a forward sweep is yaw -a on WingL and +a on WingR. Bones BodyPlanPose
-- drives are multiplied onto its pose; others are written absolutely and reset when no cast poses them.
-- The owl's face leads every move (profile lead_joint NeckMid): Neck carries most of a head turn, Head the rest.
local CHANNELS = {
	Body = { { "Body", 1 } },
	Neck = { { "NeckMid", 1 } },
	Head = { { "Head", 1 } },
	WingL = { { "WingL", 1 } },
	WingR = { { "WingR", 1 } },
	WristL = { { "WristL", 1 } },
	WristR = { { "WristR", 1 } },
	LegL = { { "LegL", 1 } },
	LegR = { { "LegR", 1 } },
	FootL = { { "FootL", 1 } },
	FootR = { { "FootR", 1 } },
	Tail = { { "TailFan", 1 } },
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local rigs = setmetatable({}, { __mode = "k" })
local function rigOf(model)
	local cached = rigs[model]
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
		rigs[model] = false
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
	for channel, targets in CHANNELS do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	rigs[model] = rig
	return rig
end

local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	local seen = {}
	for channel, d in motion do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local localDelta = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * localDelta
			else
				entry.bone.Transform = localDelta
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

-- Pose accumulator: add(channel, cframe, weight) composes weighted deltas per channel.
local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- Both wings by one amount: raise (deg), sweep forward (deg), wrist fold (deg).
local function wings(motion, raise, sweep, fold, w)
	poseAdd(motion, "WingL", rot(0, -sweep, -raise), w)
	poseAdd(motion, "WingR", rot(0, sweep, raise), w)
	if fold and fold ~= 0 then
		poseAdd(motion, "WristL", rot(0, -fold, 0), w)
		poseAdd(motion, "WristR", rot(0, fold, 0), w)
	end
end

-- The face turn, shared 60/40 between NeckMid and Head (the owl's head-first turn).
local function face(motion, pitch, yaw, roll, w)
	poseAdd(motion, "Neck", rot(pitch * 0.5, yaw * 0.6, roll * 0.4), w)
	poseAdd(motion, "Head", rot(pitch * 0.5, yaw * 0.4, roll * 0.6), w)
end

-- ── Law 11 (S13 law11Pass): every frame, after the layers have posed a cast, each pooled mesh and own part whose
-- column lies inside a live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most the warning
-- opacity. The column is tested at no lower than the floor, so rising and sinking parts fade too.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if not Ground or not Ground.WarningFactor then
		return 1
	end
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

-- Wide parts (frost discs, walls) are tested at their centre and at the four corners of their footprint.
local function law11Wide(part, floorY)
	local f = law11Factor(part.Position, floorY)
	local s = part.Size
	if f >= 1 and (s.X > 8 or s.Z > 8) then
		local cf = part.CFrame
		for _, o in { Vector3.new(0.4, 0, 0.4), Vector3.new(-0.4, 0, 0.4), Vector3.new(0.4, 0, -0.4), Vector3.new(-0.4, 0, -0.4) } do
			local p = cf:PointToWorldSpace(Vector3.new(o.X * s.X, 0, o.Z * s.Z))
			f = math.min(f, law11Factor(p, floorY))
			if f < 1 then
				break
			end
		end
	end
	return f
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Wide(part, floorY) else 1
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded += 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Part(part, floorY)
	if not part:IsA("BasePart") then
		return
	end
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Wide(part, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded += 1
	elseif rec then
		law11Own[part] = nil
	end
end

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, part in st.own or {} do
		law11Part(part, floorY)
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
		hook = kit.hook,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		own = {},
		quality = "Full",
		lights = 0,
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint
	local probe = (typeof(fp) == "table" and typeof(fp.origin) == "Vector3" and fp.origin) or payload.origin or Vector3.zero
	if typeof(fp) == "table" and fp.parts and fp.parts[1] and typeof(fp.parts[1].origin) == "Vector3" then
		probe = fp.parts[1].origin
	end
	st.floorY = floorBelow(probe).Y
	st.casterKey = tostring(st.userId) .. ":" .. tostring(st.kind)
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
	for _, p in st.own or {} do
		law11Own[p] = nil
		p:Destroy()
	end
	st.own = {}
	if st.onFinish then
		pcall(st.onFinish)
	end
	casts[st.castId] = nil
end

local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[part.source or part.index] or fp.parts[1]
	end
	return fp
end

local function partByIndex(st, index)
	for _, part in st.parts do
		if part.index == index then
			return part
		end
	end
	return nil
end

-- A short-lived light on an own part (budget: two per cast). `follow` (optional) returns the position each frame.
local function flashLight(st, position, color, brightness, range, t0, dur, follow)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if st.lights >= 2 then
		return nil
	end
	st.lights += 1
	local holder = ownPart(st, Enum.PartType.Ball, color, PLASTIC, Vector3.one * 0.2)
	if not holder then
		return nil
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 0
	light.Shadows = false
	light.Parent = holder
	holder.CFrame = CFrame.new(position)
	return function(t)
		local k = envelope(t, t0, t0 + dur, 0.03, math.min(0.3, dur * 0.6))
		light.Brightness = brightness * k
		if follow then
			local p = follow(t)
			if p then
				holder.CFrame = CFrame.new(p)
			end
		end
		return t < t0 + dur
	end
end

-- A frost ring racing out over the floor to `r1` by t0 + `grow` (law 10: drawn to the footprint edge on the first
-- damaging frame), then fading by t1.
local function frostRing(st, center, r1, t0, grow, t1, color, thick)
	local h = mesh(st, "ShockDisc", { material = NEON, color = color or ICE, size = Vector3.new(4, 0.4, 4) })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local r = math.max(1, r1 * (0.25 + 0.75 * easeOut(window(t, t0, t0 + grow), 2.2)))
		local k = window(t, t0 + grow, t1)
		stamp(st, "frostRing", r * (1 - k))
		put(h, Vector3.new(2 * r, (thick or 0.6) * (1 - 0.5 * k), 2 * r), CFrame.new(center + UP * 0.1), fadeTo(clamp01(k ^ 1.3), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A flat frost plate (pale ice, translucent) printed on the floor out to `r`, lasting to t1 (the residue).
local function frostPlate(st, center, r, t0, grow, t1, name)
	local plate = mesh(st, "DiscRipple", { material = NEON, color = ICE, size = Vector3.new(2 * r, 0.25, 2 * r) })
	local haze = if st.quality == "Full" then mesh(st, "ShockDisc", { material = PLASTIC, color = DARK, transparency = 0.5, size = Vector3.new(2 * r, 0.2, 2 * r) }) else nil
	return function(t)
		if t < t0 then
			hide(plate)
			hide(haze)
			return true
		end
		local g = easeOut(window(t, t0, t0 + grow), 2)
		local k = window(t, t1 - 0.6, t1)
		local rr = math.max(0.5, r * g)
		local law = warningOpacity(center)
		put(plate, Vector3.new(2 * rr, 0.25, 2 * rr), CFrame.new(center + UP * 0.06) * CFrame.Angles(0, t * 0.2, 0), fadeTo(clamp01(0.25 + 0.75 * k), law))
		put(haze, Vector3.new(2 * rr * 1.04, 0.2, 2 * rr * 1.04), CFrame.new(center + UP * 0.03), fadeTo(clamp01(0.5 + 0.5 * k), law))
		stamp(st, name or "frostPlate", rr * (1 - k))
		if k >= 1 then
			free(st, plate)
			free(st, haze)
			return false
		end
		return true
	end
end

-- ── Ice lenses ───────────────────────────────────────────────────────────────────────────────────
-- A lens: a flattened pale-ice body (translucent, never Glass: B14), a white-hot rim, an etched indigo ring and a
-- glint. Its +Y is the optical axis. Hero lenses are solid with lit edges, not see-through shells (batch 1 ruling).
local function newLens(st, diameter, poolId)
	local L = {}
	L.body = mesh(st, "SphereShell", { material = PLASTIC, color = ICE, transparency = 0.25, size = Vector3.new(diameter, diameter * 0.18, diameter) }, poolId)
	L.rim = mesh(st, "RingTorus", { material = NEON, color = CORE, size = Vector3.new(diameter * 1.05, diameter * 0.1, diameter * 1.05) }, poolId)
	L.etch = mesh(st, "SigilRing", { material = NEON, color = INDIGO, size = Vector3.new(diameter * 0.78, 0.12, diameter * 0.78) }, poolId)
	L.glint = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.one * diameter * 0.3 }, poolId)
	return L
end

local function placeLens(L, centre, normal, diameter, vis, spin, glint, bodyT)
	if not L then
		return
	end
	if vis <= 0.01 then
		hide(L.body)
		hide(L.rim)
		hide(L.etch)
		hide(L.glint)
		return
	end
	local frame = frameUp(centre, normal, spin)
	put(L.body, Vector3.new(diameter, diameter * 0.18, diameter), frame, fadeTo(bodyT or 0.25, vis))
	put(L.rim, Vector3.new(diameter * 1.05, diameter * 0.1, diameter * 1.05), frame, fadeTo(0, vis))
	put(L.etch, Vector3.new(diameter * 0.78, 0.12, diameter * 0.78), frame * CFrame.new(0, diameter * 0.05, 0) * CFrame.Angles(0, (spin or 0) * 1.5, 0), fadeTo(0.05, vis))
	local g = glint or 0
	if g > 0.01 then
		put(L.glint, Vector3.one * diameter * (0.25 + 0.45 * g), cameraFacing(centre + frame.UpVector * diameter * 0.1), fadeTo(clamp01(1 - g), vis))
	else
		hide(L.glint)
	end
end

local function freeLens(st, L)
	if L then
		free(st, L.body)
		free(st, L.rim)
		free(st, L.etch)
		free(st, L.glint)
	end
end

-- ── The hook: one hovering lens per caster (persists across casts, on server time) ─────────────────────
local LENS_HOVER = 16 -- studs above the floor
local LENS_SIZE = 9
local LENS_RADIUS = 10 -- the strike disc (kit op radius)

local function dropLens(lens)
	if lenses[lens.key] == lens then
		lenses[lens.key] = nil
	end
	if lens.dead then
		return
	end
	lens.dead = true
	if Pool then
		pcall(Pool.ReleaseCast, lens.poolId)
	end
end

local function lensFor(key, create)
	local lens = lenses[key]
	if lens and not lens.dead then
		return lens
	end
	if not create or not Pool then
		return nil
	end
	local poolId = "S19lens:" .. key .. ":" .. tostring(math.floor(os.clock() * 1000))
	local holder = { castId = poolId, quality = "Full", meshes = {} }
	lens = { key = key, poolId = poolId, holder = holder, born = serverNow(), expires = serverNow() + 10, size = LENS_SIZE }
	lens.parts = newLens(holder, LENS_SIZE, poolId)
	-- The light under the lens: six thin lines from the lens to the edge of its strike disc (a drawn cone, not a shell).
	lens.rays = {}
	for i = 1, 6 do
		lens.rays[i] = mesh(holder, "BeamCylinder", { material = NEON, color = ICE, transparency = 0.5, size = Vector3.new(0.25, LENS_HOVER, 0.25) }, poolId)
	end
	lens.disc = mesh(holder, "SigilRing", { material = NEON, color = INDIGO_HOT, transparency = 0.55, size = Vector3.new(2 * LENS_RADIUS, 0.1, 2 * LENS_RADIUS) }, poolId)
	lenses[key] = lens
	stats.lenses += 1
	return lens
end

-- Moves (or creates) a caster's hook lens to the floor point `to`, gliding from where it was (or from `fromPos`
-- with `fromSize`, as when the Snow focus lens descends into it).
local function moveLens(key, to, now, lifetime, id, fromPos, fromSize)
	local lens = lensFor(key, true)
	if not lens then
		return nil
	end
	local current = lens.pos and (lens.pos + UP * LENS_HOVER) or nil
	local start = fromPos or current
	local samePlace = lens.pos and flat(lens.pos - to).Magnitude < 0.75 and not fromPos
	if not samePlace then
		lens.from = start
		lens.fromSize = fromSize or lens.size
		lens.moveAt = now
		lens.moveEnd = now + (if start then 0.45 else 0.3)
		lens.pos = to
		stats.lensMoves += 1
	end
	lens.id = id or lens.id
	lens.expires = math.max(lens.expires or 0, now + (lifetime or 10))
	if id then
		lens.expires = now + (lifetime or 10)
	end
	lens.dead = false
	return lens
end

local function stepLenses(now)
	for key, lens in lenses do
		if lens.dead then
			lenses[key] = nil
			continue
		end
		if now >= lens.expires or not lens.pos then
			dropLens(lens)
			continue
		end
		local age = now - lens.born
		local fout = 1 - smooth((now - (lens.expires - 0.6)) / 0.6)
		local hover = lens.pos + UP * (LENS_HOVER + 0.5 * math.sin(age * 1.7))
		local centre, size = hover, LENS_SIZE
		local moving = lens.moveEnd and now < lens.moveEnd
		if moving and lens.from then
			local k = smooth(window(now, lens.moveAt, lens.moveEnd))
			centre = lens.from:Lerp(hover, k) + UP * (4 * k * (1 - k) * 3)
			size = (lens.fromSize or LENS_SIZE) + (LENS_SIZE - (lens.fromSize or LENS_SIZE)) * k
		end
		local fin = if lens.moveAt then smooth(window(now, lens.moveAt, lens.moveAt + 0.3)) else 1
		if lens.from then
			fin = 1
		end
		local law = warningOpacity(lens.pos)
		local vis = fin * fout * law
		local flash = if lens.flashAt then clamp01(1 - (now - lens.flashAt) / 0.35) else 0
		local tilt = Vector3.new(math.sin(age * 0.9) * 0.08, 1, math.cos(age * 0.7) * 0.08)
		placeLens(lens.parts, centre, tilt, size, vis, age * 0.6, math.max(flash, 0.25 + 0.2 * math.sin(age * 3)))
		for i, ray in lens.rays or {} do
			if moving then
				hide(ray)
			else
				local a = i / 6 * 2 * math.pi + age * 0.4
				local foot = lens.pos + Vector3.new(math.cos(a), 0, math.sin(a)) * LENS_RADIUS + UP * 0.1
				local rayLaw = math.min(warningOpacity(foot), warningOpacity(foot:Lerp(centre, 0.5)))
				span(ray, foot, centre, 0.25 + 0.3 * flash, fadeTo(0.5 - 0.4 * flash, vis * rayLaw))
			end
		end
		if lens.disc then
			if moving then
				hide(lens.disc)
			else
				local discLaw = law
				for k = 0, 3 do
					local e = lens.pos + Vector3.new(math.cos(k * math.pi / 2), 0, math.sin(k * math.pi / 2)) * LENS_RADIUS * 0.8
					discLaw = math.min(discLaw, warningOpacity(e))
				end
				put(lens.disc, Vector3.new(2 * LENS_RADIUS, 0.1, 2 * LENS_RADIUS), CFrame.new(lens.pos + UP * 0.08) * CFrame.Angles(0, -age * 0.4, 0), fadeTo(0.55 - 0.4 * flash, vis * discLaw / math.max(law, 1e-3)))
			end
		end
	end
end

-- The focused beam strike under a lens, on the striking cast's clock: a white-hot beam from the lens to the floor, a
-- frost ring racing to exactly the strike radius (law 10), an ice spike cluster, the FrostBurst bake and a glint.
local function lensStrike(st, lensPos, t0, key)
	local floor = lensPos
	local top = floor + UP * LENS_HOVER
	local beam = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(1.6, LENS_HOVER, 1.6) })
	local glow = mesh(st, "BeamCylinder", { material = NEON, color = INDIGO_HOT, transparency = 0.4, size = Vector3.new(3.6, LENS_HOVER, 3.6) })
	local spikes = mesh(st, "SpikeCluster", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(6, 7, 5) })
	local flare = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.one * 5 })
	addLayer(st, frostRing(st, floor, LENS_RADIUS, t0, 0.06, t0 + 0.55, CORE, 0.7))
	local fired = false
	stats.strikes += 1
	addLayer(st, function(t)
		if t < t0 - 0.02 then
			hide(beam)
			hide(glow)
			hide(spikes)
			hide(flare)
			return true
		end
		if not fired then
			fired = true
			cue("LensStrike", st, floor)
			speciesBurst(st, "FrostBurst", { at = cameraFacing(floor), size = 24, lifetime = 0.9, color = ICETINT })
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(top), size = 9, lifetime = 0.3, color = ICETINT })
			local lens = key and lenses[key]
			if lens then
				lens.flashAt = serverNow()
			end
		end
		local law = warningOpacity(floor)
		local k = window(t, t0 + 0.2, t0 + 0.45)
		local w = 1 + 0.25 * math.sin(t * 60)
		span(beam, floor, top, 1.6 * w * (1 - 0.6 * k), fadeTo(clamp01(k), law))
		span(glow, floor, top, 3.6 * (1 - 0.3 * k), fadeTo(clamp01(0.4 + 0.6 * k), law))
		local sk = window(t, t0, t0 + 0.08)
		local sink = window(t, t0 + 0.5, t0 + 0.8)
		put(spikes, Vector3.new(6, 7, 5) * (0.3 + 0.7 * easeOut(sk, 2)), CFrame.new(floor - UP * 4 * sink) * CFrame.Angles(0, hash(t0) * 6, 0), fadeTo(clamp01(sink), law))
		put(flare, Vector3.one * (3 + 4 * window(t, t0, t0 + 0.05)), cameraFacing(floor + UP * 1.5), clamp01(window(t, t0 + 0.04, t0 + 0.2)))
		stamp(st, "lensStrike", LENS_HOVER * (1 - k))
		if sink >= 1 and k >= 1 then
			free(st, beam)
			free(st, glow)
			free(st, spikes)
			free(st, flare)
			return false
		end
		return true
	end)
end

-- At acceptance: predicted strikes (hook.lens.under) are scheduled on each part's server time; the planting cast moves
-- the caster's lens to hook.lens.next when its last part lands.
local function scheduleHook(st, plantFrom, plantFromSize)
	local info = st.hook and st.hook.lens
	if type(info) ~= "table" then
		return
	end
	st.predicted = {}
	if typeof(info.at) == "Vector3" and type(info.under) == "table" then
		for _, index in info.under do
			local part = partByIndex(st, index)
			if part then
				local t0 = part.endsAt or part.at or st.contactAt
				st.predicted[index] = true
				stats.strikesPredicted += 1
				lensStrike(st, info.at, t0, st.casterKey)
			end
		end
	end
	if typeof(info.next) == "Vector3" then
		local last
		for _, part in st.parts do
			if not last or (part.endsAt or part.at) >= (last.endsAt or last.at) then
				last = part
			end
		end
		local t0 = last and (last.endsAt or last.at) or st.contactAt
		local to = floorBelow(info.next)
		local moved = false
		addLayer(st, function(t)
			if t >= t0 and not moved then
				moved = true
				local from = if type(plantFrom) == "function" then plantFrom() else plantFrom
				moveLens(st.casterKey, to, serverNow(), 10, nil, from, plantFromSize)
			end
			return not moved
		end)
	end
end

local function onMark(st, payload)
	local now = serverNow()
	local targets = payload.targets or {}
	local planting = false
	for _, target in targets do
		if target.enemyId == nil and target.lens == true and target.phase == "apply" then
			planting = true
		end
	end
	for _, target in targets do
		if target.enemyId ~= nil then
			continue
		end
		if target.lens == true and target.phase == "apply" and typeof(target.to or target.from) == "Vector3" then
			local key = st and st.casterKey or (tostring(payload.ownerId) .. ":" .. (if payload.actor == "Player" then "avatar" else "pet"))
			moveLens(key, target.to or target.from, now, (target.duration and target.duration > 0) and target.duration or 10, target.echo)
		elseif target.lens == true and target.phase == "detonate" then
			if not planting then
				for _, lens in lenses do
					if lens.id == target.echo then
						lens.expires = math.min(lens.expires, now + 0.6)
					end
				end
			end
		elseif target.phase == "strike" and target.lens ~= nil and st and not st.done then
			local index = payload.part
			if not (st.predicted and index and st.predicted[index]) then
				lensStrike(st, target.from or target.to, st.t or clockOf(st.castId), st.casterKey)
			end
		end
	end
end

-- ── Shared cast pieces ───────────────────────────────────────────────────────────────────────────
-- Avatar casts: a small ice lens rides the casting hand from the wind-up through release (no avatar joints are posed).
local function handLens(st, t1)
	if st.kind ~= "avatar" then
		return
	end
	local L = newLens(st, 2.4)
	addLayer(st, function(t)
		local p = castSocket(st, "hand")
		local k = window(t, st.windupAt, st.windupAt + 0.12)
		local out = window(t, t1, t1 + 0.15)
		local vis = k * (1 - out)
		local glint = window(t, st.releaseAt - 0.12, st.releaseAt) * (1 - window(t, st.releaseAt, st.releaseAt + 0.1))
		placeLens(L, p + st.direction * 0.6 + UP * 0.3, st.direction, 2.4 * (0.6 + 0.4 * k), vis, t * 2, glint)
		stamp(st, "handLens", vis)
		if out >= 1 then
			freeLens(st, L)
			return false
		end
		return true
	end)
end

-- The pet's eyes charge white through the wind-up and flash at release (the beam sockets).
local function eyeGlow(st, t1)
	if st.kind ~= "pet" then
		return
	end
	local glow = mesh(st, "SphereShell", { material = NEON, color = CORE, size = Vector3.one * 0.8 })
	local halo = mesh(st, "StarBurst", { material = NEON, color = INDIGO_HOT, transparency = 0.2, size = Vector3.one * 2 })
	addLayer(st, function(t)
		local p = castSocket(st, "eyes")
		local k = window(t, st.windupAt, st.releaseAt)
		local out = window(t, t1, t1 + 0.2)
		local s = (0.6 + 1.2 * k) * (1 - out)
		put(glow, Vector3.one * math.max(0.05, s), CFrame.new(p), if s > 0.05 then 0.05 else 1)
		local fl = window(t, st.releaseAt - 0.04, st.releaseAt) * (1 - window(t, st.releaseAt, st.releaseAt + 0.15))
		put(halo, Vector3.one * (1.5 + 4 * fl), cameraFacing(p), if fl > 0.02 then clamp01(1 - fl) else 1)
		stamp(st, "eyeGlow", s)
		if out >= 1 then
			free(st, glow)
			free(st, halo)
			return false
		end
		return true
	end)
end

-- Moonlight motes drawn inward to a point through the wind-up (anticipation at the source).
local function gather(st, center, radius, t0, t1, count)
	local reduced = st.quality == "Reduced"
	local n = if reduced then math.ceil(count / 2) else count
	local motes = {}
	for i = 1, n do
		motes[i] = { h = mesh(st, "Shard", { material = NEON, color = if i % 3 == 0 then INDIGO_HOT else ICE, size = Vector3.new(0.4, 2.2, 0.4) }), a = i / n * 2 * math.pi + hash(i) * 0.4, y = hash(i * 7) * 6 - 2 }
	end
	addLayer(st, function(t)
		if t > t1 + 0.05 then
			for _, m in motes do
				free(st, m.h)
			end
			return false
		end
		local k = window(t, t0, t1)
		local c = if type(center) == "function" then center() else center
		for _, m in motes do
			if t < t0 then
				hide(m.h)
			else
				local r = radius * (1 - easeOut(k, 1.6)) + 0.5
				local a = m.a + k * 2.2
				local p = c + Vector3.new(math.cos(a) * r, m.y * (1 - k), math.sin(a) * r)
				put(m.h, Vector3.new(0.4, 2.2, 0.4), CFrame.lookAt(p, c) * CFrame.Angles(-math.pi / 2, 0, 0), clamp01(0.2 + 0.8 * window(t, t1 - 0.05, t1 + 0.05)))
			end
		end
		stamp(st, "gather", 1 - k)
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Lens shard. Three wing flicks: left wing, right wing, then both. Each throws a disc of ice that flies to hover
-- 12 studs over the target (finisher 14), catches the light (a glint) and fires a short cold ray down onto the disc's
-- footprint, which frosts out to its edge on the damaging frame.
function Moves.M1(st)
	local beat = st.beat or 1
	local fin = st.finisher
	local fp = st.footprint or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero))
	local radius = fp.radius or 13.6
	local hov = if fin then 14 else 12
	local size = if fin then 13 else 6
	local side = if beat == 1 then "wingL" elseif beat == 2 then "wingR" else "eyes"
	local C = st.contactAt
	local tail = st.tailUntil
	handLens(st, st.releaseAt)
	if fin then
		eyeGlow(st, C + 0.1)
	end
	local L = newLens(st, size)
	local ray = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(1.4, hov, 1.4) })
	local rayGlow = mesh(st, "BeamCylinder", { material = NEON, color = INDIGO_HOT, transparency = 0.35, size = Vector3.new(if fin then 10 else 4.5, hov, 4) })
	local rayHaze = if st.quality == "Full" then mesh(st, "BeamCylinder", { material = PLASTIC, color = DARK, transparency = 0.55, size = Vector3.new(if fin then 9 else 7, hov, 7) }) else nil
	local flick = mesh(st, "CrescentThin", { material = NEON, color = ICE, size = Vector3.new(if fin then 9 else 6, 0.3, 3) })
	local trail = mesh(st, "StreakSheaf", { material = NEON, color = ICE, size = Vector3.new(2, 1, 7) })
	local from
	addLayer(st, function(t)
		if t < st.releaseAt - 0.03 then
			from = castSocket(st, side)
			placeLens(L, from, UP, 0.1, 0)
			hide(ray)
			hide(rayGlow)
			hide(rayHaze)
			hide(flick)
			hide(trail)
			return true
		end
		from = from or castSocket(st, side)
		local top = centre + UP * hov
		-- The flick: a pale crescent snaps off the wing (or the hand) at release.
		local fk = window(t, st.releaseAt - 0.03, st.releaseAt + 0.18)
		if fk < 1 then
			local p0 = castSocket(st, side)
			local swing = CFrame.lookAt(p0, p0 + st.direction) * CFrame.Angles(0, 0, rad((if beat == 2 then -1 else 1) * (60 - 120 * smooth(fk)))) * CFrame.Angles(math.pi / 2, 0, 0)
			put(flick, Vector3.new(if fin then 9 else 6, 0.3, 3) * (0.6 + 0.6 * fk), swing, clamp01(fk ^ 1.5))
		else
			hide(flick)
		end
		-- The disc flies, then hovers and turns its face down to the target.
		local k = window(t, st.releaseAt, C)
		local e = easeOut(k, 1.6)
		local pos = from:Lerp(top, e) + UP * (3 * 4 * k * (1 - k))
		local hoverT = math.max(0, t - C)
		pos += UP * 0.3 * math.sin(hoverT * 8)
		local out = window(t, tail - 0.18, tail)
		local normal = (st.direction * (1 - e) + UP * e)
		local glint = if t >= C then clamp01(1 - (t - C) / 0.2) else 0.3 * k
		placeLens(L, pos, normal, size * (0.5 + 0.5 * e), 1 - out, t * 5, glint)
		if k < 1 then
			local d = top - from
			if d.Magnitude > 0.5 then
				put(trail, Vector3.new(2, 1, 7), CFrame.lookAt(pos - d.Unit * 3.5, pos + d.Unit), 0.25)
			end
		else
			hide(trail)
		end
		-- The cold ray: fires at contact, holds, then thins away.
		if t >= C - 0.01 then
			if not st.rayFired then
				st.rayFired = true
				cue("ShardRay", st, centre)
				speciesBurst(st, "FrostBurst", { at = cameraFacing(centre), size = if fin then 30 else 24, lifetime = 0.9, color = ICETINT })
				burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(top), size = if fin then 9 else 6, lifetime = 0.3, color = ICETINT })
				if fin and st.quality == "Full" then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP), size = 12, lifetime = 0.5, color = ICETINT })
				end
			end
			local rk = window(t, C + 0.14, C + 0.36)
			local law = warningOpacity(centre)
			local flicker = 1 + 0.2 * math.sin(t * 70)
			span(ray, centre, pos, 1.4 * flicker * (1 - 0.7 * rk), fadeTo(clamp01(rk), law))
			span(rayGlow, centre, pos, (if fin then 10 else 4.5) * (1 - 0.3 * rk), fadeTo(clamp01(0.35 + 0.65 * rk), law))
			span(rayHaze, centre, pos, (if fin then 12 else 7), fadeTo(clamp01(0.55 + 0.45 * rk), law))
			stamp(st, "ray", hov * (1 - rk))
		else
			hide(ray)
			hide(rayGlow)
			hide(rayHaze)
		end
		stamp(st, "shard", (1 - out) * size)
		if out >= 1 then
			freeLens(st, L)
			free(st, ray)
			free(st, rayGlow)
			free(st, rayHaze)
			free(st, flick)
			free(st, trail)
			return false
		end
		return true
	end)
	addLayer(st, frostRing(st, centre, radius, C, 0.06, C + 0.4, if fin then CORE else ICE, if fin then 0.8 else 0.55))
	addLayer(st, frostPlate(st, centre, radius * 0.95, C, 0.08, tail, "m1Frost"))
	if fin then
		-- The finisher's crown: an ice spike cluster jumps where the ray lands and a light flashes.
		local spikes = mesh(st, "SpikeCluster", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(7, 9, 6) })
		-- A ring of ice spikes frosts out to the disc's edge with the ray (the finisher's biggest frame).
		local ring = {}
		for i = 1, (if st.quality == "Reduced" then 4 else 8) do
			ring[i] = { a = (i - 0.5) / (if st.quality == "Reduced" then 4 else 8) * 2 * math.pi, h = 5 + 2 * hash(i * 3), m = mesh(st, "SpikeCluster", { material = NEON, color = if i % 2 == 0 then CORE else ICE, outline = true, outlineColor = DARK, size = Vector3.new(4, 6, 3) }) }
		end
		addLayer(st, function(t)
			local law = warningOpacity(centre)
			for i, r in ring do
				if t < C + 0.3 then
					hide(r.m)
				else
					local g = easeOut(window(t, C + 0.3 + 0.01 * i, C + 0.38 + 0.01 * i), 2)
					local sink = window(t, tail - 0.25, tail)
					local d = Vector3.new(math.sin(r.a), 0, math.cos(r.a))
					local pos = centre + d * radius * 0.72 - UP * 4 * sink
					put(r.m, Vector3.new(r.h * 0.7, r.h * (0.2 + 0.8 * g), r.h * 0.55), CFrame.lookAt(pos, pos + d) * CFrame.Angles(-rad(16), 0, 0), fadeTo(clamp01(sink), law))
				end
			end
			if t > tail then
				for _, r in ring do
					free(st, r.m)
				end
				return false
			end
			return true
		end)
		local light = flashLight(st, centre + UP * 6, ICE, 3, 26, C, 0.35)
		if light then
			addLayer(st, light)
		end
		addLayer(st, function(t)
			if t < C then
				hide(spikes)
				return true
			end
			local g = easeOut(window(t, C, C + 0.08), 2)
			local sink = window(t, tail - 0.25, tail)
			put(spikes, Vector3.new(7, 9, 6) * (0.3 + 0.7 * g), CFrame.new(centre - UP * 5 * sink), fadeTo(clamp01(sink), warningOpacity(centre)))
			stamp(st, "crown", 9 * g * (1 - sink))
			if sink >= 1 then
				free(st, spikes)
				return false
			end
			return true
		end)
	end
	scheduleHook(st)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.22)
		if fin then
			wings(motion, 48, -18, 10, load)
			wings(motion, -18, 34, -6, strike)
			face(motion, 10, 0, 0, load)
			face(motion, -16, 0, 0, strike)
			motion.Body = CFrame.new(0, 0.35 * load + 0.15 * strike, 0.1 * load) * rot(6 * load - 8 * strike, 0, 0)
			poseAdd(motion, "Tail", rot(-12, 0, 0), load)
			poseAdd(motion, "Tail", rot(14, 0, 0), strike)
		else
			local s = if beat == 1 then 1 else -1 -- +1: the left wing throws
			local lead, other = if s > 0 then "WingL" else "WingR", if s > 0 then "WingR" else "WingL"
			local wrist = if s > 0 then "WristL" else "WristR"
			-- Left wing: raise = roll -, sweep forward = yaw -; mirrored for the right.
			poseAdd(motion, lead, rot(0, s * 24, -s * 42), load)
			poseAdd(motion, lead, rot(0, -s * 36, s * 22), strike)
			poseAdd(motion, wrist, rot(0, s * 20, 0), load)
			poseAdd(motion, wrist, rot(0, -s * 28, 0), strike)
			poseAdd(motion, other, rot(0, 0, s * 8), load + strike)
			face(motion, -6, s * 18, s * 6, load + strike)
			motion.Body = rot(0, s * 8 * strike, s * 5 * strike)
			poseAdd(motion, "Tail", rot(0, -s * 10, 0), strike)
		end
		poseAdd(motion, "Body", rot(-2, 0, 0), recover * (1 - window(t, st.releaseAt + 0.3, st.tailUntil)))
	end
end

-- E · Snow focus. A lens 20 across forms 50 studs up over the target (leaned 20 studs past it, away from the camera
-- line, so more of the pillar stays in frame). Moonlight pours into it from above; at release a cone of pale light
-- narrows from the lens to a white-hot point on the floor (the first part). The point flash-freezes into an ice star 30
-- across (the second part, Freeze) over a frost plate to the footprint edge; Tier 2's second set piece: the star
-- shatters (the third part, Launch) and the lens descends to hover as the hook's lens.
function Moves.E(st)
	local fps = (st.footprint and st.footprint.parts) or {}
	local p1 = st.parts[1]
	local p2 = partByIndex(st, 2) or p1
	local p3 = partByIndex(st, 3) or p2
	local point = floorBelow((fps[1] and fps[1].origin) or st.aim or st.origin)
	local starR = 15
	local plateR = (fps[2] and fps[2].radius) or 18.7
	local dir = st.direction
	local lensPos = point + dir * 20 + UP * 46
	local axis = (point - lensPos).Unit
	local C1 = p1 and p1.at or st.contactAt
	local C2 = p2 and p2.at or C1 + 0.18
	local C3 = p3 and p3.at or C1 + 0.62
	local tail = st.tailUntil
	local W0, R = st.windupAt, st.releaseAt
	local reduced = st.quality == "Reduced"
	handLens(st, R)
	eyeGlow(st, C1 + 0.1)
	gather(st, lensPos, 14, W0, R, 10)
	-- The focus lens.
	local L = newLens(st, 20)
	local skyCone = mesh(st, "ConeShock", { material = NEON, color = ICE, transparency = 0.6, size = Vector3.new(26, 22, 26) })
	local cone = mesh(st, "ConeShock", { material = NEON, color = ICE, transparency = 0.35, size = Vector3.new(20, 50, 20) })
	local coneHaze = if not reduced then mesh(st, "ConeShock", { material = PLASTIC, color = DARK, transparency = 0.55, size = Vector3.new(24, 50, 24) }) else nil
	local core = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(1.5, 50, 1.5) })
	local aimLine = mesh(st, "BeamCylinder", { material = NEON, color = INDIGO_HOT, transparency = 0.3, size = Vector3.new(0.5, 10, 0.5) })
	local point3 = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.one * 6 })
	local lensHandoff = { pos = lensPos, size = 20 }
	addLayer(st, function(t)
		local form = easeOut(window(t, W0 + 0.05, R - 0.1), 2)
		local out = window(t, C3, C3 + 0.25)
		local vis = form * (1 - out)
		local wob = math.sin(t * 2.3) * 0.04
		local normal = -axis + Vector3.new(wob, 0, -wob)
		local glint = window(t, R - 0.1, R) * (1 - window(t, R, R + 0.25)) + 0.4 * window(t, C3 - 0.05, C3) * (1 - out)
		placeLens(L, lensPos, normal, 20 * (0.3 + 0.7 * form), vis, t * 0.8, glint)
		-- Moonlight pours into the lens from the sky through the wind-up.
		local sk = window(t, W0 + 0.15, R)
		if sk > 0 and out < 1 then
			put(skyCone, Vector3.new(26, 22, 26), CFrame.lookAt(lensPos, lensPos - axis) * CFrame.Angles(-math.pi / 2, 0, 0), fadeTo(0.6, sk * (1 - out)))
		else
			hide(skyCone)
		end
		-- The owl's aiming line from its eyes (or the hand) up to the lens in the wind-up.
		if t < R + 0.05 and t > W0 + 0.1 then
			local eyesP = castSocket(st, "eyes")
			span(aimLine, eyesP, lensPos, 0.5 + 0.4 * window(t, W0, R), fadeTo(0.3, warningOpacity(eyesP)))
		else
			hide(aimLine)
		end
		-- The cone narrows from the lens to the point: its apex descends from the lens to the floor by the first part,
		-- 20 across at the lens (the lens's own width).
		if t >= R - 0.02 and t < C2 + 0.35 then
			local nk = easeOut(window(t, R - 0.02, C1), 1.8)
			local fade = window(t, C2, C2 + 0.35)
			local apex = lensPos:Lerp(point, nk)
			local len = (lensPos - apex).Magnitude
			if len > 0.3 then
				local cf = CFrame.lookAt(apex, lensPos) * CFrame.Angles(-math.pi / 2, 0, 0)
				put(cone, Vector3.new(20, len, 20), cf, fadeTo(0.35 + 0.65 * fade, warningOpacity(point)))
				put(coneHaze, Vector3.new(24, len, 24), cf, fadeTo(0.55 + 0.45 * fade, warningOpacity(point)))
			else
				hide(cone)
				hide(coneHaze)
			end
			stamp(st, "cone", len * (1 - fade))
		else
			hide(cone)
			hide(coneHaze)
		end
		-- The white-hot core of the focus, then the point flash.
		if t >= C1 - 0.06 and t < C3 then
			local fk = window(t, C2, C3)
			span(core, point, lensPos, 1.5 * (1 + 0.3 * math.sin(t * 60)) * (1 - 0.6 * fk), fadeTo(clamp01(fk), warningOpacity(point)))
			local pk = window(t, C1 - 0.02, C1 + 0.03) * (1 - window(t, C1 + 0.12, C2 + 0.1))
			put(point3, Vector3.one * (4 + 10 * pk), cameraFacing(point + UP * 1.5), clamp01(1 - pk))
			if not st.pointFired and t >= C1 then
				st.pointFired = true
				cue("FocusPoint", st, point)
				burst(st, "Energy", "Starburst", { at = cameraFacing(point + UP * 2), size = 18, lifetime = 0.4, color = ICETINT })
				burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(lensPos), size = 16, lifetime = 0.35, color = ICETINT })
			end
		else
			hide(core)
			hide(point3)
		end
		stamp(st, "focusLens", vis * 20)
		if out >= 1 and t > C2 + 0.4 then
			freeLens(st, L)
			free(st, skyCone)
			free(st, cone)
			free(st, coneHaze)
			free(st, core)
			free(st, aimLine)
			free(st, point3)
			return false
		end
		return true
	end)
	-- Release: eight ribs of light snap out of the lens rim at once and converge on the falling apex (the cone's burst
	-- within 0.1 s of release), with a white ring flashing round the lens.
	local nRibs = if reduced then 4 else 8
	local ribs = {}
	for i = 1, nRibs do
		ribs[i] = mesh(st, "BeamCylinder", { material = NEON, color = if i % 2 == 0 then CORE else ICE, size = Vector3.new(0.6, 40, 0.6) })
	end
	local relRing = mesh(st, "RingTorus", { material = NEON, color = CORE, size = Vector3.new(24, 1.5, 24) })
	local nRain = if reduced then 6 else 8
	local rain = {}
	for i = 1, nRain do
		rain[i] = mesh(st, "Shard", { material = NEON, color = if i % 3 == 0 then CORE else ICE, size = Vector3.new(0.7, 3.2, 0.8) })
	end
	addLayer(st, function(t)
		if t < R - 0.02 then
			for _, r in ribs do
				hide(r)
			end
			hide(relRing)
			return true
		end
		local nk = easeOut(window(t, R - 0.02, C1), 1.8)
		local apex = lensPos:Lerp(point, nk)
		local fade = window(t, C2, C2 + 0.3)
		local right = rightOf(dir)
		local frame = frameUp(lensPos, -axis)
		for i, r in ribs do
			local a = (i - 1) / nRibs * 2 * math.pi + t * 0.6
			local rim = frame:PointToWorldSpace(Vector3.new(math.cos(a) * 10, 0, math.sin(a) * 10))
			span(r, apex, rim, 0.6 * (1 - 0.5 * fade), fadeTo(clamp01(fade), warningOpacity(point)))
		end
		local rk = window(t, R - 0.02, R + 0.25)
		put(relRing, Vector3.new(20 + 16 * rk, 1.5 * (1 - rk) + 0.2, 20 + 16 * rk), frame, clamp01(rk ^ 1.3))
		-- Frost shards shed from the lens rim at release and fall down the cone to the point.
		for i, h in rain do
			local a = (i - 1) / nRain * 2 * math.pi + 0.3
			local rim = frame:PointToWorldSpace(Vector3.new(math.cos(a) * 11, 0, math.sin(a) * 11))
			local k = window(t, R - 0.02 + (i % 4) * 0.02, C1 + 0.12)
			local pos = rim:Lerp(point + UP * 1, easeOut(k, 1.4))
			local dirv = (point - rim).Unit
			put(h, Vector3.new(0.7, 3.2, 0.8), CFrame.lookAt(pos, pos + dirv) * CFrame.Angles(-math.pi / 2, 0, 0), if k >= 1 then 1 else fadeTo(0, warningOpacity(pos)))
		end
		stamp(st, "ribs", 10 * (1 - fade))
		if fade >= 1 then
			for _, r in ribs do
				free(st, r)
			end
			free(st, relRing)
			for _, h in rain do
				free(st, h)
			end
			return false
		end
		return true
	end)
	addLayer(st, frostRing(st, point, (fps[1] and fps[1].radius) or 13.6, C1, 0.05, C1 + 0.45, CORE, 0.8))
	addLayer(st, frostRing(st, point, plateR, C2, 0.06, C2 + 0.5, ICE, 0.6))
	addLayer(st, frostPlate(st, point, plateR * 0.98, C2 - 0.05, 0.2, tail, "eFrost"))
	-- The ice star: six long arms 15 out and six short ones between, ice with a white-hot ridge, rising at C2; a spire
	-- in the middle. At C3 every piece is thrown up and spins away (the shatter).
	local arms = {}
	local n = if reduced then 6 else 12
	for i = 1, n do
		local long = (i % 2 == 1) or reduced
		local a = (i - 1) / n * 2 * math.pi + math.atan2(dir.X, dir.Z)
		local len = if long then starR else starR * 0.55
		arms[i] = {
			a = a, len = len, long = long,
			body = mesh(st, "Shard", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(len * 0.3, len, len * 0.34) }),
			ridge = mesh(st, "Shard", { material = NEON, color = CORE, size = Vector3.new(len * 0.07, len * 0.96, len * 0.08) }),
			spin = (hash(i * 3) - 0.5) * 12, up = 10 + hash(i * 5) * 10,
		}
	end
	-- The frozen rim (lead review 1 Dec): at the flash-freeze the star throws upright faceted crystal spikes 8-14 tall round
	-- its whole 30-across rim (an outer ring at the star's tips and an inner ring between its arms), opaque ice with an
	-- indigo shadow hull, rising in a ripple outward. They stand through the shatter (only the star's arms fly) and sink
	-- into the frost in the tail.
	local crown = {}
	local rings = if reduced then { { n = 10, r = starR } } else { { n = 18, r = starR }, { n = 6, r = starR * 0.6 } }
	for ri, ring in rings do
		for i = 1, ring.n do
			local a = (i - 0.5) / ring.n * 2 * math.pi + ri * 0.2
			local h = if ri == 1 then 8 + 6 * hash(i * 9 + ri) else 9 + 5 * hash(i * 5)
			table.insert(crown, { a = a, r = ring.r, h = h, delay = 0.006 * i + 0.03 * (ri - 1), mesh = mesh(st, "SpikeCluster", {
				material = NEON, color = if i % 3 == 0 then CORE else ICE, outline = ri == 1, outlineColor = DARK,
				size = Vector3.new(h * 0.75, h, h * 0.6) }) })
		end
	end
	addLayer(st, function(t)
		for _, c in crown do
			local d = Vector3.new(math.sin(c.a), 0, math.cos(c.a))
			-- Frost buds prick up round the rim as the cone comes down (release), then shoot up at the freeze.
			local bud = 0.14 * easeOut(window(t, R, C1), 2)
			local rise = bud + (1 - bud) * easeOut(window(t, C2 + c.delay, C2 + 0.1 + c.delay), 2)
			local sink = window(t, tail - 0.45, tail)
			if t < R then
				hide(c.mesh)
			else
				local pos = point + d * c.r - UP * (c.h * 0.9 * sink)
				local law = warningOpacity(pos)
				local cf = CFrame.lookAt(pos, pos + d) * CFrame.Angles(-rad(10), 0, 0)
				put(c.mesh, Vector3.new(c.h * 0.75 * (0.5 + 0.5 * rise), c.h * math.max(0.06, rise), c.h * 0.6 * (0.5 + 0.5 * rise)), cf, fadeTo(clamp01(sink * 1.3), law))
			end
		end
		stamp(st, "iceCrown", if t >= C2 then 12 * (1 - window(t, tail - 0.45, tail)) else 0)
		if t > tail then
			for _, c in crown do
				free(st, c.mesh)
			end
			return false
		end
		return true
	end)
	local spire = mesh(st, "SpikeCluster", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(9, 13, 8) })
	local spireCore = mesh(st, "SpikeSingle", { material = NEON, color = CORE, size = Vector3.new(1.4, 12, 1.4) })
	local light = flashLight(st, point + UP * 8, ICE, 4, 40, C1, 0.45)
	if light then
		addLayer(st, light)
	end
	addLayer(st, function(t)
		if t < C2 - 0.04 then
			for _, arm in arms do
				hide(arm.body)
				hide(arm.ridge)
			end
			hide(spire)
			hide(spireCore)
			return true
		end
		if not st.starFired then
			st.starFired = true
			cue("StarFreeze", st, point)
			speciesBurst(st, "FrostStar", { at = cameraFacing(point), size = 42, lifetime = 1.4, color = ICETINT })
			if not reduced then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(point + UP * 0.2), size = plateR * 2.1, lifetime = 0.6, color = ICETINT })
			end
		end
		local g = easeOut(window(t, C2 - 0.04, C2 + 0.12), 2.4)
		local sh = window(t, C3, C3 + 0.75)
		local law = warningOpacity(point)
		for i, arm in arms do
			local d = Vector3.new(math.sin(arm.a), 0, math.cos(arm.a))
			local len = arm.len * (0.2 + 0.8 * g)
			local lift = if sh > 0 then arm.up * (4 * sh * (1 - sh) * 1.2 + sh * 0.3) else 0
			local base = point + UP * lift + d * (sh * 8)
			-- Each arm is a shard laid out along d, tipped up 24 degrees; it spins as it flies.
			local cf = CFrame.lookAt(base, base + d) * CFrame.Angles(-math.pi / 2 + rad(32), 0, 0) * CFrame.Angles(0, arm.spin * sh, arm.spin * sh * 0.5)
			local tr = clamp01(window(t, C3 + 0.35, C3 + 0.75))
			put(arm.body, Vector3.new(len * 0.3, len, len * 0.34), cf * CFrame.new(0, len * 0.5, 0), fadeTo(tr, law))
			put(arm.ridge, Vector3.new(len * 0.07, len * 0.96, len * 0.08), cf * CFrame.new(0, len * 0.5, -len * 0.06), fadeTo(clamp01(tr + 0.05), law))
		end
		local sg = easeOut(window(t, C2, C2 + 0.14), 2)
		local sp = sh
		put(spire, Vector3.new(9, 13, 8) * (0.2 + 0.8 * sg), CFrame.new(point + UP * (sp * 16)) * CFrame.Angles(sp * 2, sp * 4, 0), fadeTo(clamp01(window(t, C3 + 0.3, C3 + 0.7)), law))
		put(spireCore, Vector3.new(1.4, 12 * sg, 1.4), CFrame.new(point + UP * (sp * 16)), fadeTo(clamp01(window(t, C3, C3 + 0.3)), law))
		if sh > 0 and not st.shatterFired then
			st.shatterFired = true
			cue("StarShatter", st, point)
			for i = 1, (if reduced then 2 else 6) do
				local a = (i - 1) / 6 * 2 * math.pi
				local p = point + Vector3.new(math.sin(a), 0, math.cos(a)) * starR * 0.8
				speciesBurst(st, "FrostBurst", { at = cameraFacing(p), size = 22, lifetime = 0.9, color = ICETINT })
			end
			if not reduced then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(point + UP * 4), size = 20, lifetime = 0.6, color = ICETINT })
			end
		end
		stamp(st, "iceStar", (13 * sg) * (1 - window(t, C3 + 0.3, C3 + 0.7)))
		if t > C3 + 0.8 then
			for _, arm in arms do
				free(st, arm.body)
				free(st, arm.ridge)
			end
			free(st, spire)
			free(st, spireCore)
			return false
		end
		return true
	end)
	addLayer(st, frostRing(st, point, plateR, C3, 0.08, C3 + 0.55, CORE, 0.5))
	scheduleHook(st, function()
		return lensHandoff.pos
	end, 20)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, W0, R, 0.14, 0.3)
		local hold = window(t, R, C2) * (1 - window(t, C3, C3 + 0.4))
		-- Wind-up: the wings spread high and the face tilts up to the lens; the owl rises off the floor.
		wings(motion, 52, -10, 14, load)
		face(motion, 26, 0, 8 * math.sin(t * 6), load)
		motion.Body = CFrame.new(0, 0.5 * load + 0.25 * hold, 0.05 * load) * rot(8 * load - 10 * strike, 0, 0)
		poseAdd(motion, "Tail", rot(-10, 0, 0), load)
		-- Release: the wings beat down and the face snaps down to the point; the tail fans up.
		wings(motion, -24, 18, -10, strike)
		face(motion, -30, 0, 0, strike + 0.6 * hold)
		poseAdd(motion, "Tail", rot(16, 0, 0), strike + 0.5 * hold)
		poseAdd(motion, "LegL", rot(-14, 0, 0), load)
		poseAdd(motion, "LegR", rot(-14, 0, 0), load)
		poseAdd(motion, "Body", rot(-4, 0, 0), recover * (1 - window(t, C3 + 0.3, st.tailUntil)))
	end
end

-- F · Defocus. A lens 9 across (a lit rim and etching, almost no body) forms in front of the owl at head height,
-- face-on; the owl's beam hits it. At release the lens tips forward and the beam spreads into a soft blinding fan: a wide
-- flat wedge of pale light raking from the lens down across the fan's floor, hard-edged white rays inside it, frost glare
-- printed on the floor and a night-indigo haze under it; the front races out on the server's sweep to the fan's edge,
-- then the fan softens into a pale frost mist (the Slow). Lead review 1 Dec: no translucent blob near the lens.
function Moves.F(st)
	local fp = st.footprint or {}
	local origin = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or st.origin or Vector3.zero)
	local dir = unitFlat(fp.direction or st.direction)
	local side = rightOf(dir)
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) * 0.5)
	local C = st.contactAt
	local sweep = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.3
	local tail = st.tailUntil
	local R, W0 = st.releaseAt, st.windupAt
	local reduced = st.quality == "Reduced"
	local lensC = origin + dir * 9 + UP * 10
	handLens(st, R)
	eyeGlow(st, C + sweep)
	gather(st, lensC, 9, W0, R, 8)
	local L = newLens(st, 9)
	local feed = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(1.2, 6, 1.2) })
	local feedGlow = mesh(st, "BeamCylinder", { material = NEON, color = INDIGO_HOT, transparency = 0.4, size = Vector3.new(2.8, 6, 2.8) })
	local flare = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.one * 8 })
	-- The fan (the hero): a wide flat wedge of pale light raking from the tipped lens down across the fan's floor.
	-- Layers: the sloped light sheet (N thin triangles, pale ice, mostly translucent), hard-edged rays inside it (white
	-- cores from the lens to the front), frost glare printed on the floor behind the front (flat ice triangles) and a
	-- deep night-indigo haze under the glare (flat SmoothPlastic triangles, real alpha). No sphere or dome anywhere.
	local N = if reduced then 6 else 10
	-- Soft-hero retrofit (G05, 9 Dec): each triangle is one untextured light ribbon (a Beam, the panes class's
	-- ribbon), not a WedgePart pair. Attachment0 at the apex (width ~0), Attachment1 at the chord's middle with its
	-- Y along the chord (a non-camera-facing Beam spreads its width along the attachment's Y, used as given) and its
	-- X on the sheet's normal, so the ribbon is exactly the triangle. One invisible anchor holds every attachment.
	local fanAnchor = ownPart(st, Enum.PartType.Block, CORE, PLASTIC, Vector3.one * 0.2)
	local function fanRibbon(color, lit)
		if not fanAnchor then
			return {}
		end
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent, a1.Parent = fanAnchor, fanAnchor
		local beam = Instance.new("Beam")
		beam.Name = "S19FanSheet"
		beam.Texture = ""
		beam.Color = ColorSequence.new(color)
		beam.FaceCamera, beam.Segments, beam.CurveSize0, beam.CurveSize1 = false, 1, 0, 0
		beam.LightInfluence = 0
		beam.LightEmission = if lit then FAN_EMISSION else 0
		beam.Brightness = if lit then FAN_BRIGHTNESS else 1
		beam.Width0 = 0.02
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Enabled = false
		beam.Parent = fanAnchor
		return { beam = beam, a0 = a0, a1 = a1 }
	end
	local wedges, glare, haze = {}, {}, {}
	for i = 1, N do
		wedges[i] = fanRibbon(ICE, true)
		glare[i] = fanRibbon(ICE, true)
		haze[i] = fanRibbon(DARK, false)
	end
	local nRays = if reduced then 5 else 9
	local rays = {}
	for i = 1, nRays do
		rays[i] = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(0.45, 10, 0.45) })
	end
	local chords = {}
	for i = 1, N do
		chords[i] = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(0.8, 4, 0.8) })
	end

	-- One triangle: apex a, chord b-c (a light ribbon from fanRibbon).
	local function tri(r, a, b, c, transparency)
		if not r.beam then
			return
		end
		local chord = c - b
		local normal = (b - a):Cross(c - a)
		if chord.Magnitude < 1e-3 or normal.Magnitude < 1e-4 or transparency >= 0.995 then
			r.beam.Enabled = false
			return
		end
		local y, x = chord.Unit, normal.Unit
		r.a0.WorldCFrame = CFrame.fromMatrix(a, x, y)
		r.a1.WorldCFrame = CFrame.fromMatrix((b + c) / 2, x, y)
		r.beam.Width1 = chord.Magnitude
		r.beam.Transparency = NumberSequence.new(transparency)
		r.beam.Enabled = true
	end

	addLayer(st, function(t)
		local form = easeOut(window(t, W0 + 0.05, R - 0.05), 2)
		local tip = easeOut(window(t, R - 0.04, R + 0.1), 2)
		local out = window(t, C + sweep, tail - 0.1)
		-- Face-on to the owl in the wind-up; tipped 50 degrees forward and down at release.
		local normal = (-dir * (1 - tip) + (dir * 0.55 - UP * 0.85) * tip)
		local glint = 0.35 * window(t, R - 0.1, R) * (1 - window(t, R, R + 0.2))
		placeLens(L, lensC, normal, 9 * (0.3 + 0.7 * form), form * (1 - window(t, C + sweep, C + sweep + 0.3)), t * 1.2, glint, 0.88)
		local eyes = castSocket(st, "eyes")
		if t > W0 + 0.1 and t < C + sweep then
			local fl = math.min(warningOpacity(eyes), warningOpacity(lensC))
			span(feed, eyes, lensC, 1.2 * (1 + 0.3 * math.sin(t * 50)), fadeTo(0, fl))
			span(feedGlow, eyes, lensC, 2.8, fadeTo(0.4, fl))
		else
			hide(feed)
			hide(feedGlow)
		end
		local fk = window(t, R - 0.03, R + 0.06) * (1 - window(t, R + 0.08, R + 0.35))
		put(flare, Vector3.one * (3 + 4 * fk), cameraFacing(lensC), if fk > 0.02 then clamp01(1 - 0.7 * fk) else 1)
		if t >= R and not st.fanFired then
			st.fanFired = true
			cue("Defocus", st, lensC)
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(lensC + dir * 2 - UP * 2), size = 6, lifetime = 0.3, color = ICETINT })
		end
		-- The fan: its front on the server sweep (radius r at C + sweep * r / radius), the sheet softening after it.
		local front = if t < C then math.max(2, 6 * window(t, R, C)) else radius * window(t, C, C + sweep)
		local soft = window(t, C + sweep, tail)
		local law = warningOpacity(origin + dir * math.min(front, radius) * 0.5)
		local vis = if t >= R - 0.01 and soft < 1 then 1 else 0
		local lensNow = lensC
		local function arc(a, r)
			return origin + (dir * math.cos(a) + side * math.sin(a)) * r
		end
		for i = 1, N do
			local a0 = -half + (i - 1) / N * 2 * half
			local a1 = -half + i / N * 2 * half
			local pA = arc(a0, front) + UP * 0.15
			local pB = arc(a1, front) + UP * 0.15
			local edge = math.abs((i - 0.5) / N * 2 - 1) -- 0 centre, 1 edges
			local w, g, h = wedges[i], glare[i], haze[i]
			if vis > 0 and front > 2.5 then
				local lawI = math.min(law, warningOpacity(arc((a0 + a1) / 2, front * 0.6)))
				tri(w, lensNow, pA, pB, fadeTo(FAN_SHEET + 0.12 * edge + 0.38 * soft, lawI))
				local inner = math.min(front - 0.5, 3)
				-- the old wedges' top faces stood at 0.155 (glare) and 0.115 (haze): the ribbons lie there
				local gA, gB = arc(a0, front) + UP * 0.155, arc(a1, front) + UP * 0.155
				local gO = arc((a0 + a1) / 2, inner) + UP * 0.155
				tri(g, gO, gA, gB, fadeTo(FAN_GLARE + 0.15 * edge + 0.8 * soft, lawI))
				tri(h, gO - UP * 0.04, gA - UP * 0.04, gB - UP * 0.04, fadeTo(0.4 + 0.6 * soft, lawI))
			else
				for _, q in { w, g, h } do
					if q.beam then
						q.beam.Enabled = false
					end
				end
			end
			if chords[i] then
				if vis > 0 and front > 2.5 then
					span(chords[i], pA, pB, 0.9 * (1 - 0.5 * soft), fadeTo(clamp01(soft * 1.4), law))
				else
					hide(chords[i])
				end
			end
		end
		for i, ray in rays do
			if vis > 0 and front > 2.5 then
				local a = -half * 0.92 + (i - 1) / math.max(1, nRays - 1) * 2 * half * 0.92
				local foot = arc(a, front) + UP * 0.2
				local lawR = math.min(warningOpacity(foot), warningOpacity(foot:Lerp(lensNow, 0.5)))
				span(ray, foot, lensNow, 0.45 * (1 - 0.4 * soft) * (1 + 0.2 * math.sin(t * 40 + i)), fadeTo(clamp01(0.1 + soft * 1.2), lawR))
			else
				hide(ray)
			end
		end
		stamp(st, "fan", if vis > 0 then 9 * (1 - soft) else 0)
		stamp(st, "defocusLens", form * 9)
		if t > tail then
			freeLens(st, L)
			free(st, feed)
			free(st, feedGlow)
			free(st, flare)
			for i = 1, N do
				free(st, chords[i])
			end
			for _, ray in rays do
				free(st, ray)
			end
			return false
		end
		return true
	end)
	-- The soft blinding mist that lingers on the fan (Slow): pale motes and a frost print near the front.
	addLayer(st, function(t)
		if t >= C + sweep and not st.mistFired then
			st.mistFired = true
			for i = 1, (if reduced then 2 else 4) do
				local a = -half + (i - 0.5) / (if reduced then 2 else 4) * 2 * half
				local p = origin + (dir * math.cos(a) + side * math.sin(a)) * radius * 0.7
				burst(st, "Energy", "EnergyMotes", { at = CFrame.new(p + UP * 2), size = 16, lifetime = 0.9, color = ICETINT })
			end
			if not reduced then
				speciesBurst(st, "FrostBurst", { at = cameraFacing(origin + dir * radius * 0.6), size = 26, lifetime = 0.9, color = ICETINT })
			end
		end
		return not st.mistFired
	end)
	local light = flashLight(st, lensC, CORE, 4, 40, R, 0.35)
	if light then
		addLayer(st, light)
	end
	scheduleHook(st)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, W0, R, 0.12, 0.3)
		local hold = window(t, R, C + sweep) * (1 - window(t, C + sweep, tail))
		-- Wind-up: the face draws in to a point, wings fold close; release: wings and face open wide into the fan.
		face(motion, -12, 0, 0, load)
		wings(motion, 8, -14, 18, load)
		motion.Body = CFrame.new(0, -0.08 * load + 0.2 * strike, 0.06 * load) * rot(-5 * load + 7 * strike, 0, 0)
		wings(motion, 34, 26, -12, strike + 0.6 * hold)
		face(motion, 10, 0, 0, strike)
		poseAdd(motion, "Tail", rot(10, 0, 0), strike + hold)
		poseAdd(motion, "Body", rot(-3, 0, 0), recover * (1 - window(t, C + sweep + 0.2, tail)))
	end
end

-- R · Parallax frost. Two offset ghost images of a studded ice wall 20 tall (translucent, lit indigo edges) slide down
-- the lane on the two server sweeps, one a beat behind the other and offset to each side; they close the gap as they
-- travel and merge at the lane's end into one solid studded ice wall (the third part, Stun), which stands through the
-- tail and crumbles.
function Moves.R(st)
	local fps = (st.footprint and st.footprint.parts) or {}
	local lane = fps[1] or st.footprint or {}
	local origin = floorBelow(typeof(lane.origin) == "Vector3" and lane.origin or st.origin or Vector3.zero)
	local dir = unitFlat(lane.direction or st.direction)
	local side = rightOf(dir)
	local width = lane.width or 20
	local length = lane.length or 70
	local pA = st.parts[1]
	local pB = partByIndex(st, 2) or pA
	local pM = partByIndex(st, 3) or pB
	local CA = pA and pA.at or st.contactAt
	local dA = (pA and pA.sweep and pA.sweep.duration) or 0.7
	local CB = pB and pB.at or CA + 0.08
	local dB = (pB and pB.sweep and pB.sweep.duration) or 0.65
	local CM = pM and pM.at or CA + 0.78
	local mergeAt = floorBelow(origin + dir * (length - 2.5))
	local tail = st.tailUntil
	local W0, R = st.windupAt, st.releaseAt
	local reduced = st.quality == "Reduced"
	local H = 20
	local wallW = width * 0.9
	handLens(st, R)
	eyeGlow(st, CB + 0.2)
	local function ghost(colour)
		return {
			body = mesh(st, "BrickWall", { material = PLASTIC, color = ICE, transparency = 0.45, size = Vector3.new(wallW, H, 3) }),
			glow = mesh(st, "WaveFront", { material = NEON, color = colour, transparency = 0.55, size = Vector3.new(wallW * 1.02, H * 1.02, 2) }),
			top = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(0.8, wallW, 0.8) }),
			haze = if not reduced then mesh(st, "BrickWall", { material = PLASTIC, color = DARK, transparency = 0.6, size = Vector3.new(wallW * 1.06, H * 0.9, 1.5) }) else nil,
		}
	end
	local gA, gB = ghost(CORE), ghost(ICE)
	local function placeGhost(g, base, vis, lean)
		local frame = CFrame.lookAt(base, base + dir) * CFrame.Angles(rad(lean), 0, 0)
		put(g.body, Vector3.new(wallW, H, 3), frame * CFrame.new(0, H * 0.5, 0), fadeTo(0.45, vis))
		put(g.glow, Vector3.new(wallW * 1.02, H * 0.9, 5), frame * CFrame.new(0, 0, -1.5), fadeTo(0.55, vis))
		put(g.haze, Vector3.new(wallW * 1.06, H * 0.9, 1.5), frame * CFrame.new(0, H * 0.45, -2.2), fadeTo(0.6, vis))
		local a = (frame * CFrame.new(-wallW * 0.5, H, -1.4)).Position
		local b = (frame * CFrame.new(wallW * 0.5, H, -1.4)).Position
		span(g.top, a, b, 0.8, fadeTo(0, vis))
	end
	-- Wind-up preview: the two ghost outlines shimmer just ahead of the caster.
	local function slide(g, C, d, offset, startLean)
		return function(t)
			if t < W0 + 0.15 then
				placeGhost(g, origin, 0, 0)
				return true
			end
			local law
			if t < C then
				local pk = window(t, W0 + 0.15, R)
				local base = floorBelow(origin + dir * 14 + side * offset * 2.2)
				law = warningOpacity(base)
				placeGhost(g, base, 0.35 * pk * law * (0.7 + 0.3 * math.sin(t * 20)), startLean * pk)
			else
				local k = window(t, C, C + d)
				local front = math.max(14, length * k)
				local close = 1 - smooth(k)
				local base = floorBelow(origin + dir * math.min(front, length - 2.5) + side * offset * close)
				law = warningOpacity(base)
				local merged = window(t, CM - 0.04, CM + 0.06)
				placeGhost(g, base, law * (1 - merged), startLean * (1 - k))
				stamp(st, "ghostWall", H * (1 - merged))
				if merged >= 1 then
					free(st, g.body)
					free(st, g.glow)
					free(st, g.top)
					free(st, g.haze)
					return false
				end
			end
			return true
		end
	end
	addLayer(st, slide(gA, CA, dA, -1.2, -6))
	addLayer(st, slide(gB, CB, dB, 1.2, 6))
	-- The frost trail behind the walls: a lane-wide plate growing with the first front (inside the lane).
	local trail = mesh(st, "BrickPlate", { material = NEON, color = ICE, transparency = 0.45, size = Vector3.new(width * 0.9, 0.3, 4) })
	addLayer(st, function(t)
		if t < CA then
			hide(trail)
			return true
		end
		local k = window(t, CA, CA + dA)
		local len = math.max(1, length * k)
		local out = window(t, tail - 0.5, tail)
		local mid = origin + dir * (len * 0.5)
		put(trail, Vector3.new(width * 0.9, 0.3, len), CFrame.lookAt(mid + UP * 0.08, mid + UP * 0.08 + dir), fadeTo(clamp01(0.45 + 0.55 * out), warningOpacity(mid)))
		stamp(st, "frostTrail", len * (1 - out))
		if out >= 1 then
			free(st, trail)
			return false
		end
		return true
	end)
	-- The merged solid wall at the end.
	local solid = mesh(st, "BrickWall", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(wallW, H, 4) })
	local seam = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(1.4, H, 1.4) })
	local cap = mesh(st, "BeamCylinder", { material = NEON, color = INDIGO_HOT, size = Vector3.new(1.1, wallW, 1.1) })
	local light = flashLight(st, mergeAt + UP * 10, ICE, 4, 40, CM, 0.4)
	if light then
		addLayer(st, light)
	end
	addLayer(st, function(t)
		if t < CM - 0.04 then
			hide(solid)
			hide(seam)
			hide(cap)
			return true
		end
		if not st.mergeFired then
			st.mergeFired = true
			cue("WallMerge", st, mergeAt)
			speciesBurst(st, "FrostBurst", { at = cameraFacing(mergeAt), size = 30, lifetime = 0.9, color = ICETINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(mergeAt + UP * 10), size = 22, lifetime = 0.4, color = ICETINT })
			if not reduced then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(mergeAt + UP * 0.2), size = 26, lifetime = 0.6, color = ICETINT })
			end
		end
		local law = warningOpacity(mergeAt)
		local g = easeOut(window(t, CM - 0.04, CM + 0.06), 2)
		local crumble = window(t, tail - 0.45, tail)
		local frame = CFrame.lookAt(mergeAt, mergeAt + dir)
		put(solid, Vector3.new(wallW, H * (0.85 + 0.15 * g), 4), frame * CFrame.new(0, H * 0.5 * (0.85 + 0.15 * g) - 6 * crumble, 0), fadeTo(clamp01(crumble * 1.2), law))
		local sk = window(t, CM, CM + 0.3)
		span(seam, mergeAt, mergeAt + UP * H, 1.4 * (1 - sk), if sk >= 1 then 1 else fadeTo(clamp01(sk), law))
		local a = (frame * CFrame.new(-wallW * 0.5, H, -2.1)).Position
		local b = (frame * CFrame.new(wallW * 0.5, H, -2.1)).Position
		span(cap, a, b, 1.1, fadeTo(clamp01(window(t, CM + 0.2, CM + 0.6) + crumble), law))
		stamp(st, "solidWall", H * g * (1 - crumble))
		if crumble >= 1 then
			free(st, solid)
			free(st, seam)
			free(st, cap)
			return false
		end
		return true
	end)
	addLayer(st, frostRing(st, mergeAt, (fps[3] and fps[3].radius) or 13.6, CM, 0.07, CM + 0.5, CORE, 0.6))
	addLayer(st, function(t)
		if t >= tail - 0.45 and not st.crumbleFired then
			st.crumbleFired = true
			if not reduced then
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(mergeAt + UP * 3), size = 18, lifetime = 0.6, color = { emissive = ICE, core = CORE, dark = DARK } })
			end
		end
		return not st.crumbleFired
	end)
	scheduleHook(st)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, W0, R, 0.15, 0.3)
		local sweepK = window(t, CA, CM)
		local hold = window(t, R, CA + 0.1) * (1 - window(t, CM, CM + 0.3))
		-- Wind-up: the face turns to one side and one wing leads; release: the face sweeps across as the walls slide.
		face(motion, 0, 34, -8, load)
		motion.Body = CFrame.new(0.1 * load, 0.03, 0.06 * load) * rot(0, -8 * load + 7 * strike, 0)
		poseAdd(motion, "WingR", rot(0, 18, 24), load)
		poseAdd(motion, "Tail", rot(0, 10, 0), load)
		face(motion, -8, 34 - 68 * sweepK, 6 * sweepK, strike + hold)
		wings(motion, 14, 10, -8, strike + hold)
		poseAdd(motion, "Tail", rot(8, -10, 0), strike)
		poseAdd(motion, "Body", rot(-3, 0, 0), recover * (1 - window(t, CM + 0.3, st.tailUntil)))
	end
end

-- Q · Diopter field. Night falls (one night per client: a second Q extends it) and a full moon rises far ahead over the
-- field. Three ice lenses, each bigger than the last, stack on the line from the moon down to the field, the moonlight
-- narrowing through each. At release the last lens fires a welding-arc beam 6 wide. The owl turns its head and the
-- beam's spot draws a slow spiral outward across the whole field for 2 s on the server's sweep (the spot's radius is the
-- sweep front), the floor freezing white behind it (a frost disc and spiral print out to the front) and bursting 0.35 s
-- behind it (the second sweep: ice spikes and the FrostBurst bake along the trail).
local night = nil
local SPIRAL_TURNS = 3.5

local function acquireNight(st)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if night and not night.done then
		night.untilAt = math.max(night.untilAt, st.tailUntil)
		night.owners[st.castId] = true
		return night
	end
	local Lighting = game:GetService("Lighting")
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S19NightGrade"
	grade.Enabled = true
	grade.Parent = Lighting
	-- Night is a lighting change, not a screen grade: the world loses its sun and ambient light while every Neon layer
	-- (the beam, the frozen spiral, the lenses, the moon) keeps its full brightness, so the white arc reads brightest.
	local saved = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient, EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
		EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale }
	night = { grade = grade, saved = saved, untilAt = st.tailUntil, startAt = st.windupAt, owners = { [st.castId] = true } }
	return night
end

local function endNight(nt)
	if nt.done then
		return
	end
	nt.done = true
	if nt.grade then
		nt.grade:Destroy()
	end
	if nt.saved then
		local Lighting = game:GetService("Lighting")
		for k, v in nt.saved do
			pcall(function()
				Lighting[k] = v
			end)
		end
	end
	if night == nt then
		night = nil
	end
end

function Moves.Q(st)
	local fps = (st.footprint and st.footprint.parts) or {}
	local disc = fps[1] or st.footprint or {}
	local center = floorBelow(typeof(disc.origin) == "Vector3" and disc.origin or st.origin or Vector3.zero)
	local R40 = disc.radius or 40
	local dir = st.direction
	local side = rightOf(dir)
	local p1 = st.parts[1]
	local p2 = partByIndex(st, 2) or p1
	local C = p1 and p1.at or st.contactAt
	local D = (p1 and p1.sweep and p1.sweep.duration) or 2.0
	local C2 = p2 and p2.at or C + 0.35
	local D2 = (p2 and p2.sweep and p2.sweep.duration) or 2.0
	local W0, R = st.windupAt, st.releaseAt
	local tail = st.tailUntil
	local reduced = st.quality == "Reduced"
	local theta0 = 0
	handLens(st, R)
	eyeGlow(st, C + D)
	local nt = acquireNight(st)
	-- The sky: the moon far ahead at the frame top, the three lenses on the line to the field.
	-- The moon stands ahead and to the left, so the moonlight crosses the follow camera diagonally through the lenses
	-- (never end-on).
	local moonAt = center + dir * 140 - side * 95 + UP * 52
	local P3 = center + UP * 24
	local sizes = { 10, 15, 20 }
	local stops = { moonAt:Lerp(P3, 0.36), moonAt:Lerp(P3, 0.7), P3 }
	local axis = (P3 - moonAt).Unit
	local moon = mesh(st, "SphereShell", { material = NEON, color = MOONFACE, size = Vector3.new(24, 24, 24) })
	local moonRim = mesh(st, "RingTorus", { material = NEON, color = MOON, transparency = 0.2, size = Vector3.new(33, 2, 33) })
	local moonHalo = if not reduced then mesh(st, "SphereShell", { material = NEON, color = INDIGO_HOT, transparency = 0.82, size = Vector3.new(46, 46, 46) }) else nil
	local lensesQ = {}
	for i = 1, 3 do
		lensesQ[i] = newLens(st, sizes[i])
	end
	local columns = {
		mesh(st, "BeamCylinder", { material = NEON, color = MOONFACE, transparency = 0.7, size = Vector3.new(14, 10, 14) }),
		mesh(st, "BeamCylinder", { material = NEON, color = ICE, transparency = 0.6, size = Vector3.new(9, 10, 9) }),
		mesh(st, "BeamCylinder", { material = NEON, color = ICE, transparency = 0.45, size = Vector3.new(6, 10, 6) }),
	}
	local beamCore = mesh(st, "BeamCylinder", { material = NEON, color = CORE, size = Vector3.new(2.6, 10, 2.6) })
	local beamGlow = mesh(st, "BeamCylinder", { material = NEON, color = ICE, transparency = 0.35, size = Vector3.new(6, 10, 6) })
	local beamHaze = if not reduced then mesh(st, "BeamCylinder", { material = PLASTIC, color = DARK, transparency = 0.55, size = Vector3.new(10, 10, 10) }) else nil
	local spot = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.one * 6 })
	local spotRing = mesh(st, "RingTorus", { material = NEON, color = CORE, size = Vector3.new(8, 0.6, 8) })
	local anchors = beamAnchors(st)
	local stripBeam = nil
	-- The frozen floor: a frost disc and a spiral print out to the sweep front, over a night-indigo haze.
	local frost = mesh(st, "DiscRipple", { material = NEON, color = ICE, size = Vector3.new(4, 0.25, 4) })
	local frostWhite = mesh(st, "ShockDisc", { material = NEON, color = CORE, transparency = 0.45, size = Vector3.new(4, 0.3, 4) })
	local spiralPrint = mesh(st, "SpiralDisc", { material = NEON, color = CORE, size = Vector3.new(4, 0.3, 4) })
	local floorHaze = mesh(st, "ShockDisc", { material = PLASTIC, color = DARK, transparency = 0.45, size = Vector3.new(4, 0.2, 4) })
	-- Ice spikes popping along the burst trail (a recycled ring of 14, or 7 at Reduced).
	local nSpikes = if reduced then 7 else 14
	local spikes = {}
	for i = 1, nSpikes do
		spikes[i] = { h = mesh(st, "SpikeCluster", { material = PLASTIC, color = ICE, outline = true, outlineColor = DARK, size = Vector3.new(5, 7, 4) }), at = nil, pos = nil }
	end
	local nextSpike, nextBurst, nextSpark = 1, C2, C
	local moonRays = nil

	local function spiralAt(u)
		local r = math.max(1.5, R40 * u)
		local a = theta0 + 2 * math.pi * SPIRAL_TURNS * u
		return center + (dir * math.cos(a) + side * math.sin(a)) * r, a, r
	end
	st.spiral = { center = center, spiralAt = spiralAt, C = C, D = D }

	local light = flashLight(st, center + UP * 4, CORE, 5, 34, C - 0.1, math.max(D, C2 + D2 - C) + 0.45, function(t)
		local u = clamp01((t - C) / D)
		local p = spiralAt(u)
		return p + UP * 3
	end)
	if light then
		addLayer(st, light)
	end

	addLayer(st, function(t)
		-- Night: the grade eases in through the wind-up (never a flash) and lifts over the tail's last 0.8 s.
		if nt and nt.grade and not nt.done then
			local dusk = smooth(window(t, W0, W0 + 0.8))
			local gradeFade = smooth(window(t, nt.untilAt - 0.8, nt.untilAt))
			local nk = dusk * (1 - gradeFade)
			nt.grade.Brightness = 0
			nt.grade.Contrast = 0.12 * nk
			nt.grade.Saturation = -0.2 * nk
			nt.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(222, 226, 255), nk)
			local sv = nt.saved
			if sv then
				local Lighting = game:GetService("Lighting")
				local clock = sv.ClockTime + (24.0 - sv.ClockTime) * nk -- the sun sets through the wind-up
				Lighting.ClockTime = clock % 24
				Lighting.Brightness = sv.Brightness + (0.8 - sv.Brightness) * nk
				Lighting.Ambient = sv.Ambient:Lerp(Color3.fromRGB(70, 70, 118), nk)
				Lighting.OutdoorAmbient = sv.OutdoorAmbient:Lerp(Color3.fromRGB(96, 96, 150), nk)
				Lighting.EnvironmentDiffuseScale = sv.EnvironmentDiffuseScale * (1 - 0.4 * nk)
				Lighting.EnvironmentSpecularScale = sv.EnvironmentSpecularScale * (1 - 0.4 * nk)
			end
		end
		if not moonRays and t >= W0 + 0.2 then
			moonRays = speciesBurst(st, "MoonRays", { at = cameraFacing(center + dir * 20), size = 80, loopFor = math.max(0.5, tail - t), color = { emissive = ICE, core = CORE, dark = DARK }, passes = if reduced then { "dark", "emissive" } else nil })
			if not moonRays then
				moonRays = false
			end
		end
		-- The moon rises from the horizon to its place by R - 0.3.
		local mk = easeOut(window(t, W0 + 0.1, R - 0.3), 2)
		local mPos = moonAt - UP * 30 * (1 - mk)
		-- Pet and observer casts have no local grade. Each sky follows its own tail.
		local dawn = smooth(window(t, tail - 0.8, tail))
		local mvis = mk * (1 - dawn)
		put(moon, Vector3.one * 24, CFrame.new(mPos), fadeTo(0, mvis))
		put(moonRim, Vector3.new(27, 1.6, 27), cameraFacing(mPos) * CFrame.Angles(math.pi / 2, 0, 0), fadeTo(0.2, mvis))
		put(moonHalo, Vector3.one * 36, CFrame.new(mPos), fadeTo(0.86, mvis))
		-- The three lenses appear one after another, each bigger than the last; they glint as the beam passes them.
		local times = { W0 + 0.35, W0 + 0.6, W0 + 0.85 }
		-- The beam holds on the rim spot after the spiral while the burst catches up (the held peak keeps the beam).
		local holdEnd = math.max(C + D, C2 + D2) + 0.25
		local beamOn = t >= R - 0.02 and t < holdEnd + 0.05
		-- The last lens rides 20 studs over the spiral spot (lagging a little), so the beam always stands nearly upright
		-- in the follow camera and shows its whole length (no end-on read); before release it waits over the centre.
		local u = clamp01((t - C) / D)
		local spotPos = if t < C then center:Lerp(spiralAt(0), window(t, R, C)) else spiralAt(u)
		local lag = spiralAt(clamp01((t - C - 0.08) / D))
		local follow = smooth(window(t, R - 0.1, C + 0.15)) * (1 - smooth(window(t, holdEnd, holdEnd + 0.6)))
		local L3 = P3:Lerp((if t < C then spotPos else lag) + UP * 20, follow)
		local stopsNow = { stops[1], stops[2], L3 }
		for i = 1, 3 do
			local f = easeOut(window(t, times[i], times[i] + 0.25), 2) * (1 - dawn)
			local glint = window(t, R - 0.05, R) * (1 - window(t, R, R + 0.3))
			if beamOn then
				glint = math.max(glint, 0.3 + 0.2 * math.sin(t * 9 + i))
			end
			local normal = if i == 3 then (stops[2] - L3) else -axis
			placeLens(lensesQ[i], stopsNow[i], normal, sizes[i] * (0.4 + 0.6 * f), f, t * (0.5 + 0.2 * i) * (if i % 2 == 0 then -1 else 1), glint, 0.5)
		end
		-- The moonlight narrowing through the lenses.
		local from = mPos
		for i = 1, 3 do
			local ck = window(t, times[i] + 0.1, times[i] + 0.3) * (1 - dawn)
			local widths = { 14, 9, 6 }
			if ck > 0 then
				span(columns[i], from, stopsNow[i], widths[i] * (0.6 + 0.4 * ck), fadeTo(({ 0.7, 0.6, 0.45 })[i], ck))
			else
				hide(columns[i])
			end
			from = stopsNow[i]
		end
		-- The welding-arc beam: from the last lens to the spiral spot.
		if beamOn then
			local flick = 1 + 0.18 * math.sin(t * 80) + 0.08 * math.sin(t * 131)
			local law = warningOpacity(spotPos)
			local endFade = window(t, holdEnd - 0.08, holdEnd + 0.05)
			span(beamCore, spotPos, L3, 3 * flick, fadeTo(clamp01(endFade), law))
			span(beamGlow, spotPos, L3, 6, fadeTo(clamp01(0.3 + 0.7 * endFade), law))
			span(beamHaze, spotPos, L3, 10, fadeTo(clamp01(0.55 + 0.45 * endFade), law))
			put(spot, Vector3.one * (6 + 2 * math.sin(t * 50)), cameraFacing(spotPos + UP * 1.2), fadeTo(clamp01(endFade), law))
			put(spotRing, Vector3.new(10, 0.6, 10) * (1 + 0.15 * math.sin(t * 40)), CFrame.new(spotPos + UP * 0.2), fadeTo(clamp01(endFade), law))
			if anchors then
				anchors.a.CFrame = CFrame.new(L3)
				anchors.b.CFrame = CFrame.new(spotPos)
				if stripBeam == nil then
					stripBeam = flipBeam(st, anchors, 5, { emissive = ICE, core = CORE, dark = DARK }, holdEnd - t + 0.1) or false
				end
			end
			stamp(st, "spiralBeam", (L3.Y - spotPos.Y) * (1 - endFade))
			if not st.beamFired then
				st.beamFired = true
				cue("ArcBeam", st, spotPos)
				burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(L3), size = 18, lifetime = 0.4, color = ICETINT })
				burst(st, "Energy", "Starburst", { at = cameraFacing(spotPos + UP * 2), size = 16, lifetime = 0.4, color = ICETINT })
			end
			-- Welding sparks at the spot.
			if t >= nextSpark and t < holdEnd then
				nextSpark = t + (if reduced then 0.22 else 0.11)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(spotPos + UP * 0.8), size = 9, lifetime = 0.45, color = ICETINT, passes = { "core", "emissive" } })
			end
		else
			hide(beamCore)
			hide(beamGlow)
			hide(beamHaze)
			hide(spot)
			hide(spotRing)
			if anchors then
				anchors.a.CFrame = PARK
				anchors.b.CFrame = PARK
			end
		end
		if t >= holdEnd and not st.beamEnded then
			st.beamEnded = true
			cue("ArcEnd", st, spotPos)
			burst(st, "Energy", "Starburst", { at = cameraFacing(spotPos + UP * 2), size = 18, lifetime = 0.4, color = ICETINT })
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(P3), size = 14, lifetime = 0.35, color = ICETINT })
		end
		-- The frozen floor out to the sweep front (law 10: drawn to the front radius on every damaging frame).
		local front = if t < C then 0 else R40 * u
		local fade = window(t, tail - 0.9, tail)
		local law = warningOpacity(center)
		if front > 0.5 then
			put(frost, Vector3.new(2 * front, 0.25, 2 * front), CFrame.new(center + UP * 0.07) * CFrame.Angles(0, t * 0.15, 0), fadeTo(clamp01(0.35 + 0.65 * fade), law))
			put(frostWhite, Vector3.new(2 * front, 0.3, 2 * front), CFrame.new(center + UP * 0.09), fadeTo(clamp01(0.45 + 0.55 * fade), law))
			local _, a = spiralAt(u)
			put(spiralPrint, Vector3.new(2 * front, 0.3, 2 * front), CFrame.new(center + UP * 0.11) * CFrame.Angles(0, -a, 0), fadeTo(clamp01(0.1 + 0.9 * fade), law))
			put(floorHaze, Vector3.new(2 * front * 1.04, 0.2, 2 * front * 1.04), CFrame.new(center + UP * 0.03), fadeTo(clamp01(0.45 + 0.55 * fade), law))
			stamp(st, "frozenFloor", front * (1 - fade))
		else
			hide(frost)
			hide(frostWhite)
			hide(spiralPrint)
			hide(floorHaze)
		end
		-- The burst behind the beam (second sweep): spikes and bakes along the trail, 0.35 s behind.
		local u2 = clamp01((t - C2) / D2)
		if t >= C2 and t < C2 + D2 then
			local trailPos = spiralAt(u2)
			local s = spikes[nextSpike]
			if s and (not s.at or t - s.at > 0.12) then
				s.at, s.pos = t, trailPos + (dir * (hash(t * 7) - 0.5) + side * (hash(t * 11) - 0.5)) * 3
				nextSpike = nextSpike % nSpikes + 1
			end
			if t >= nextBurst then
				nextBurst = t + (if reduced then 0.24 else 0.12)
				speciesBurst(st, "FrostBurst", { at = cameraFacing(trailPos), size = 24, lifetime = 0.9, color = ICETINT, passes = if reduced then { "emissive", "core" } else nil })
			end
		end
		for _, s in spikes do
			if s.at and s.h then
				local age = t - s.at
				local g = easeOut(window(age, 0, 0.08), 2)
				local sink = window(age, 0.6, 1.0)
				local lawS = warningOpacity(s.pos)
				put(s.h, Vector3.new(5, 7, 4) * (0.3 + 0.7 * g), CFrame.new(s.pos - UP * 4 * sink) * CFrame.Angles(0, s.at * 13 % 6.28, 0), fadeTo(clamp01(sink), lawS))
				if sink >= 1 then
					s.at = nil
					hide(s.h)
				end
			elseif s.h then
				hide(s.h)
			end
		end
		if t >= C2 + D2 and not st.finalBurst then
			st.finalBurst = true
			cue("FieldBurst", st, center)
			if not reduced then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.2), size = R40 * 2, lifetime = 0.7, color = ICETINT })
			end
			speciesBurst(st, "FrostStar", { at = cameraFacing(center + dir * 10), size = 60, lifetime = 1.4, color = ICETINT })
		end
		stamp(st, "moon", mvis * 24)
		stamp(st, "lensStack", if beamOn then 3 else 0)
		if t > tail then
			free(st, moon)
			free(st, moonRim)
			free(st, moonHalo)
			for i = 1, 3 do
				freeLens(st, lensesQ[i])
				free(st, columns[i])
			end
			free(st, beamCore)
			free(st, beamGlow)
			free(st, beamHaze)
			free(st, spot)
			free(st, spotRing)
			free(st, frost)
			free(st, frostWhite)
			free(st, spiralPrint)
			free(st, floorHaze)
			for _, s in spikes do
				free(st, s.h)
			end
			return false
		end
		return true
	end)
	st.onFinish = function()
		if night == nt then
			nt.owners[st.castId] = nil
			if next(nt.owners) == nil then
				endNight(nt)
			end
		end
	end
	scheduleHook(st, function()
		return P3
	end, 24)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, W0, R, 0.15, 0.35)
		local spin = window(t, C, C + D)
		local hold = window(t, R, C + 0.1) * (1 - window(t, C + D, C + D + 0.4))
		-- Wind-up: the wings lift high for the three focal planes and the owl rises, face tipped up to the moon.
		wings(motion, 60, -8, 10, load)
		face(motion, 22, 0, 0, load)
		motion.Body = CFrame.new(0, 1.0 * load + 0.8 * hold, 0) * rot(8 * load - 6 * strike, 0, 0)
		poseAdd(motion, "LegL", rot(-30, 0, 0), load + hold)
		poseAdd(motion, "LegR", rot(-30, 0, 0), load + hold)
		poseAdd(motion, "FootL", rot(-26, 0, 0), load + hold)
		poseAdd(motion, "FootR", rot(-26, 0, 0), load + hold)
		-- The spiral: the face turns after the spot (relative to the body's facing, clamped) and tips down to it; the
		-- wings beat slow and silent; the tail steers.
		if hold > 0 then
			local u = clamp01((t - C) / D)
			local v = flat(spiralAt(u) - (st.origin or center))
			local yaw = math.deg(math.atan2(v:Dot(-side), math.max(1e-3, v:Dot(dir) + 1e-3)))
			yaw = math.clamp(yaw, -80, 80) * spin
			face(motion, -18 - 10 * u, yaw, 0, hold)
			wings(motion, 20 + 18 * math.sin(t * 5), 8, 6, hold)
			poseAdd(motion, "Tail", rot(10, -yaw * 0.2, 0), hold)
		end
		wings(motion, -20, 16, -8, strike)
		poseAdd(motion, "Body", rot(-4, 0, 0), recover * (1 - window(t, C + D + 0.4, tail)))
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S19.Recent = recent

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
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S19] " .. tostring(err))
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
		if payload.verb == "Mark" then
			local own = st or recent[payload.castId]
			local mine = own ~= nil
			if not mine then
				for _, target in payload.targets or {} do
					if target.lens ~= nil then
						mine = true
						break
					end
				end
			end
			if mine then
				local ok, err = pcall(onMark, if own and not own.done then own else (if own then own else nil), payload)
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
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S19.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for _, lens in lenses do
			dropLens(lens)
		end
		if night then
			endNight(night)
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	-- Performances first (one re-pose per pet model: its newest cast owns the pose).
	local owner = {}
	for _, st in casts do
		st.t = clockOf(st.castId)
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and model.Parent then
				local cur = owner[model]
				if not cur or st.windupAt > cur.windupAt then
					owner[model] = st
				end
			end
		end
	end
	for model, st in owner do
		local p0 = os.clock()
		local motion = {}
		local ok, err = pcall(st.perform, st.t, motion)
		if ok then
			ok, err = pcall(applyPose, model, motion)
		end
		local us = (os.clock() - p0) * 1e6
		S19.Stats.poseMicros += us
		S19.Stats.poseFrames += 1
		S19.Stats.poseMaxMicros = math.max(S19.Stats.poseMaxMicros, us)
		if not ok then
			noteError(err)
		end
	end
	-- Layers; casts end on the cast clock (a Director.Freeze hold keeps them alive).
	for id, st in casts do
		qualityOf(st)
		local alive = false
		local i = 1
		while i <= #st.layers do
			local ok, keep = pcall(st.layers[i], st.t)
			if not ok then
				noteError(keep)
				keep = false
			end
			if keep then
				alive = true
				i += 1
			else
				table.remove(st.layers, i)
			end
		end
		law11Pass(st)
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				if recent[id] == st then
					recent[id] = nil
				end
			end)
			finishState(st)
		end
	end
	if night and not night.done then
		local any = false
		for castId in night.owners do
			if casts[castId] then
				any = true
			end
		end
		if not any then
			endNight(night)
		end
	end
	if not S19.frozen then
		stepLenses(now)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S19.Start()
	if started then
		return
	end
	started = true
	S19.connections = {}
	RunService:BindToRenderStep("S19SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S19.stopped then
			return
		end
		S19.connections[#S19.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when it
	-- turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "MuzzleFlare" }, { "Energy", "EnergyMotes" },
			{ "Energy", "BeamStrip" }, { "Impact", "ShockRingGround" }, { "Impact", "BrickBurst" }, { "Impact", "ImpactFlash" } }
		if Species then
			for _, effect in { "FrostStar", "FrostBurst", "MoonRays" } do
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

function S19.Debug()
	local live = {}
	for id, st in casts do
		local partsN = 0
		for _ in st.meshes do
			partsN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			meshes = partsN, own = #(st.own or {}), flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	local ls = {}
	for key, lens in lenses do
		table.insert(ls, { key = key, id = lens.id, at = lens.pos, left = lens.expires - serverNow() })
	end
	return { stats = stats, live = live, lenses = ls, night = night ~= nil, species = Species ~= nil, poseStats = S19.Stats }
end

-- Studio capture helper: wait for the next S19 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S19.WaitFreeze(slot, field, offset, kind, timeout)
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
		S19.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S19.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S19.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S19.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S19.Thaw()
	S19.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

function S19.Stop()
	S19.stopped = true
	RunService:UnbindFromRenderStep("S19SpeciesLayers")
	for _, c in S19.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for _, lens in lenses do
		dropLens(lens)
	end
	if night then
		endNight(night)
	end
end

function S19.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S19.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S19StudioBridge")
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

function S19.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S19.ResetStats()
	S19.Stats.poseMicros, S19.Stats.poseFrames, S19.Stats.poseMaxMicros = 0, 0, 0
	return true
end

function S19.GetStats()
	return S19.Stats
end

S19.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S19StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S19StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S19[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S19.Start()

return S19
