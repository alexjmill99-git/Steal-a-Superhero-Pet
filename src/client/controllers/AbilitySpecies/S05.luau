--!nonstrict
-- S05 Mistcloak species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s05-1130).
--
-- Kit: Shared.Pets.AbilityKits.S05 (roster-4 "S05 Mistcloak": toxic vapour, Tier 1, Standard). Plumbing from S35/S50
-- (cast state, layers, pooled meshes, flipbooks, stage log, Studio entry points); the pet performance uses S13's
-- skinned body-plan seam on MistcloakRig (cloud v250): performance channels map to bones with weights and multiply
-- onto the bones BodyPlanPose drives, in PetController setBone's model-pivot basis, at RenderPriority.Character + 2.
-- This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: vapour
-- balls and billows, the rolling fog banks, the condensation cloud and its shower, the tailwind funnel and haze ball,
-- the closed-weather dome and its mushroom, the hook's lingering haze clouds and their ignitions, the Niagara layers
-- (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in Shared.Vfx.S05MistcloakNiagara,
-- library "Mistcloak") and the cast performance of the skunk. The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S05 only holds a vapour orb and throws its spark from that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S05". It listens to EchowingNet.CastFX itself (as EnemyReaction does);
-- the Cast Director loads it from controllers/AbilitySpecies.
--
-- Hook "Flammable": ground Mark CastVerbs carry each planted haze cloud (echo id, floor position, radius, lifetime).
-- This module draws the haze for its full lifetime (low fog for clouds, a hovering ball for R's), and a detonate target
-- either ignites it (a flame column and the HazeIgnite bake, on the detonating cast's clock) or, for R, tears it off
-- the floor as a twister that streams into R's ball. Skipped detonations (another zone) just clear it.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop and gate holds pause them. Casts end on the cast clock (G19), never on a
-- real-time safety net. Haze clouds outside casts run on server time.
-- Ownership in motion: the vapour orb, sparks and fan glows follow the casting socket every frame (the tail-fan
-- sockets CastOriginL/R of the pet, the avatar's right hand); thrown balls leave it at release and land at their
-- server positions; banks, cloud, funnel, dome and haze are planted on the server's footprint parts.
-- Law 11: after the layers pose a cast, every pooled mesh and own part whose column reaches a live enemy warning keeps
-- at most GroundReaction's warning opacity (S13 law11Pass, column clamped to the floor).
--
-- Studio test entry: S05.Debug(), S05.LayerLog(), S05.WaitFreeze(), S05.Stats through the S05StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S05 = {}

local KIT_ID = "S05"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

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
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): the M1 vapour ball is an orb (AbilitySoftOrb) inside a
-- travelling fog skin of smoke points (AbilitySoftVolume), not a Neon ball inside a translucent ball.
local Orb = optional(controllers, "AbilitySoftOrb")
local Soft = optional(controllers, "AbilitySoftVolume")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local PetsFolder = SharedFolder:WaitForChild("Pets")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local BodyPlanPose = optional(PetsFolder, "BodyPlanPose")
local LIB = "Mistcloak" -- species Niagara library (S05MistcloakNiagara, registered here)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S05MistcloakNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Mistcloak = lib.Mistcloak or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(242, 255, 222) -- kit core: white-hot with a green cast
local JADE = Color3.fromRGB(40, 214, 124) -- kit saturated: toxic jade
local JADE_HOT = Color3.fromRGB(150, 255, 190)
local DARK = Color3.fromRGB(14, 46, 34) -- kit dark: deep bottle jade (alpha haze, outline shells)
local FOG = Color3.fromRGB(32, 92, 62) -- lit fog body (dark lifted toward jade so the alpha fog reads green)
local YELLOW = Color3.fromRGB(255, 214, 40) -- kit complement: warning yellow (sparks, fire)
local FLAME = Color3.fromRGB(255, 168, 30)
local JADETINT = { emissive = JADE, core = CORE, dark = DARK }
local FIRETINT = { emissive = YELLOW, core = CORE, dark = DARK }

local casts = {} -- castId -> state
local hazes = {} -- planted object id -> haze cloud
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	hazes = 0, ignitions = 0, sucked = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S05/audio-cues.md lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S05.SetAudioHook(fn)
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

-- Sets a handle's size, frame and transparency in one call (nil-safe).
local function put(h, size, frame, transparency)
	if not h then
		return
	end
	h:SetSize(size)
	h:PivotTo(frame)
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
	opts.color = opts.color or JADETINT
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
	VaporBillow = { "Impact", "SmokeLinger" },
	FogRoll = { "Impact", "DustColumn" },
	HazeIgnite = { "Energy", "EnergyImpact" },
	MushroomRise = { "Impact", "ShockDome" },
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

-- ── Own parts (vapour balls, droplets, sparks, rain streaks), folder S05Props ──────────────────────────
local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S05Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local function ownPart(st, shape, color, material, size)
	local cap = if st.quality == "Reduced" then 40 else 90
	st.own = st.own or {}
	if #st.own >= cap then
		return nil
	end
	local p = Instance.new("Part")
	p.Name = "S05Fx"
	p.Shape = shape or Enum.PartType.Ball
	p.Color = color or JADE
	p.Material = material or Enum.Material.Neon
	p.Size = size or Vector3.one
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.CFrame = PARK
	p.Parent = propParent()
	table.insert(st.own, p)
	return p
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

-- The casting socket: a tail-fan outlet of the pet (side -1 = left fan CastOriginL, +1 = right, 0 = between them) or
-- the avatar's right hand.
local function castSocket(st, side)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		if model then
			local name = if side == nil or side == 0 then "CastOrigin" elseif side < 0 then "CastOriginL" else "CastOriginR"
			local p = socketOf(model, name) or socketOf(model, "CastOrigin")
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
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S05BeamAnchors" } do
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

-- ── Cast performance: MistcloakRig (skinned body-plan rig, S13 seam) ───────────────────────────────────
-- Performance data is keyed by anatomical channel; CHANNELS maps each channel to rig bones with weights, so a later
-- retarget is only a map edit. Deltas are model space (-Z forward, +X right): positive pitch raises the front of a
-- part (nose up) and tips an upright part (the tail) backward, positive yaw turns left, positive roll tips the top of
-- a part toward -X (the creature's left). Bones BodyPlanPose drives are multiplied onto its pose; others are written
-- absolutely and reset when no cast poses them.
local CHANNELS = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	TailBase = { { "TailBase", 1 } },
	TailArc = { { "TailArc", 1 } },
	FanL = { { "TailFanL", 1 } },
	FanR = { { "TailFanR", 1 } },
	ForeL = { { "FrontL", 1 } },
	ForeR = { { "FrontR", 1 } },
	ForeLowerL = { { "FrontLowerL", 1 } },
	ForeLowerR = { { "FrontLowerR", 1 } },
	HindL = { { "HindL", 1 } },
	HindR = { { "HindR", 1 } },
	HindLowerL = { { "HindLowerL", 1 } },
	HindLowerR = { { "HindLowerR", 1 } },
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

-- ── Law 11 (S13 law11Pass): every frame, after the layers have posed a cast, each pooled mesh and own part whose
-- column lies inside a live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most the warning
-- opacity. The column is tested at no lower than the floor, so rising and sinking parts fade too.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	-- The lower of the true bottom and the gate's own test (centre minus half the unrotated Size.Y).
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

-- Wide parts (fog banks, the dome) are tested at their centre and at the four corners of their footprint.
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
		own = {},
		quality = "Full",
		lights = 0,
		started = clockOf(payload.castId),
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
	if st.orbs and Orb then
		pcall(Orb.End, st.orbs)
		st.orbs = nil
	end
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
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

-- A short-lived light on an own part (budget: two per cast).
local function flashLight(st, position, color, brightness, range, t0, dur)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if st.lights >= 2 then
		return nil
	end
	st.lights += 1
	local holder = ownPart(st, Enum.PartType.Ball, color, Enum.Material.SmoothPlastic, Vector3.one * 0.2)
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
		local k = envelope(t, t0, t0 + dur, 0.03, dur * 0.8)
		light.Brightness = brightness * k
		return t < t0 + dur
	end
end

-- A jade ring racing out over the floor (law 10: drawn to the footprint edge on the first damaging frame).
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = color or JADE, outline = true, outlineColor = DARK, size = Vector3.new(2 * r0, 0.5, 2 * r0) })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(window(t, t0, t0 + (t1 - t0) * 0.35), 2.2)
		stamp(st, "groundRing", r * (1 - k))
		put(h, Vector3.new(2 * r, (thick or 0.8) * (1 - 0.5 * k), 2 * r), CFrame.new(center + UP * 0.12), fadeTo(clamp01(k ^ 1.4), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── Vapour pieces ────────────────────────────────────────────────────────────────────────────────
-- A billow: a scalloped dark-jade fog dome on the floor, a puff on top, a glowing jade lobe inside and a white-hot
-- heart at the burst. Hero of the M1 beats (top `height` studs). Settles into the hook's haze cloud.
local function billow(st, at, height, t0, t1, name)
	local w = height * 1.45
	local dome = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, size = Vector3.new(w, height * 0.62, w) })
	local puff = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE_HOT:Lerp(CORE, 0.5), outline = false, size = Vector3.one * height * 0.6 })
	local lobe = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * height * 0.55 })
	local heart = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * height * 0.3 })
	local sideL = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE_HOT:Lerp(CORE, 0.4), outline = false, size = Vector3.one * height * 0.5 })
	local sideR = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE_HOT:Lerp(CORE, 0.4), outline = false, size = Vector3.one * height * 0.5 })
	local fired = false
	return function(t)
		if t < t0 then
			hide(dome)
			hide(puff)
			hide(lobe)
			hide(heart)
			hide(sideL)
			hide(sideR)
			return true
		end
		if not fired then
			fired = true
			cue("Billow", st, at)
			speciesBurst(st, "VaporBillow", { at = cameraFacing(at), size = height * 1.9, lifetime = 0.9, color = JADETINT })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(at + UP * height * 0.35), size = height * 0.8, lifetime = 0.35, color = JADETINT })
		end
		local grow = easeOut(window(t, t0, t0 + 0.1), 2.2)
		local k = window(t, t0 + 0.12, t1)
		local h = height * (0.35 + 0.65 * grow) * (1 + 0.08 * k)
		local swirl = CFrame.Angles(0, t * 0.8, 0)
		put(dome, Vector3.new(w * (0.5 + 0.5 * grow) * (1 + 0.12 * k), h * 0.62, w * (0.5 + 0.5 * grow) * (1 + 0.12 * k)), CFrame.new(at) * swirl, clamp01(0.3 + 0.7 * k ^ 1.6))
		put(puff, Vector3.one * h * 0.66, CFrame.new(at + UP * h * 0.68) * swirl, clamp01(0.05 + 0.95 * k ^ 1.5))
		put(lobe, Vector3.one * h * 0.5 * (1 - 0.25 * k), CFrame.new(at + UP * h * 0.72), clamp01(0.0 + 1.0 * k ^ 1.3))
		put(heart, Vector3.one * h * 0.4 * (1 - 0.45 * window(t, t0, t0 + 0.4)), CFrame.new(at + UP * h * 0.78), clamp01(window(t, t0 + 0.15, t0 + 0.42)))
		local cam = Workspace.CurrentCamera
		local across = if cam then rightOf(unitFlat(cam.CFrame.LookVector)) else Vector3.xAxis
		put(sideL, Vector3.one * h * 0.52, CFrame.new(at + UP * h * 0.36 - across * h * 0.36), clamp01(0.08 + 0.92 * k ^ 1.4))
		put(sideR, Vector3.one * h * 0.46, CFrame.new(at + UP * h * 0.32 + across * h * 0.38), clamp01(0.1 + 0.9 * k ^ 1.4))
		stamp(st, name or "billow", h * (1 - k))
		if k >= 1 then
			free(st, sideL)
			free(st, sideR)
			free(st, dome)
			free(st, puff)
			free(st, lobe)
			free(st, heart)
			return false
		end
		return true
	end
end

-- A flame column where a haze cloud ignites: white flash, a warning-yellow column with a white core and a dark-jade
-- smoke sleeve, the HazeIgnite bake and a light. Height scales with the cloud's radius. On the igniting cast's clock.
local function ignition(st, at, radius, t0, ball)
	if st.slot == "M1" then
		radius *= 1.25 -- the finisher's flash carries the M1 string's biggest frame
	end
	local height = math.max(14, radius * 1.6)
	local base = if ball then at - UP * math.max(0, at.Y - st.floorY) else at
	local width = math.clamp(radius * 1.15, 8, 16)
	local col = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = YELLOW, outline = true, outlineColor = DARK, size = Vector3.new(width, height, width) })
	local core = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(width * 0.42, height, width * 0.42) })
	local sleeve = if st.quality == "Full" or st.slot == "M1" then mesh(st, "PillarColumn", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.5, size = Vector3.new(width * 1.7, height * 0.8, width * 1.7) }) else nil
	local ball3 = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one * radius * 2 })
	local flash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * radius * 1.3 })
	local light = flashLight(st, base + UP * 8, YELLOW, 2.2, 24, t0, 0.4)
	if light then
		addLayer(st, light)
	end
	local fired = false
	stats.ignitions += 1
	return function(t)
		if t < t0 then
			hide(col)
			hide(core)
			hide(sleeve)
			hide(ball3)
			hide(flash)
			return true
		end
		if not fired then
			fired = true
			cue("Ignite", st, base)
			speciesBurst(st, "HazeIgnite", { at = cameraFacing(base), size = height * 1.7, lifetime = 1.0, color = FIRETINT })
			if st.quality == "Full" then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(base + UP * 3), size = height * 0.8, lifetime = 0.5, color = FIRETINT })
			end
		end
		local rise = easeOut(window(t, t0, t0 + 0.09), 2)
		local k = window(t, t0 + 0.1, t0 + 0.85)
		local h = height * rise * (1 + 0.1 * k)
		local law = warningOpacity(base)
		put(col, Vector3.new(width * (1 - 0.45 * k), math.max(0.3, h), width * (1 - 0.45 * k)), CFrame.new(base) * CFrame.Angles(0, t * 5, 0), fadeTo(clamp01(k ^ 1.3), law))
		put(core, Vector3.new(width * 0.42 * (1 - 0.6 * k), math.max(0.3, h * 1.03), width * 0.42 * (1 - 0.6 * k)), CFrame.new(base), fadeTo(clamp01(k * 1.5), law))
		put(sleeve, Vector3.new(width * 1.7, math.max(0.3, h * 0.8), width * 1.7) * (1 + 0.25 * k), CFrame.new(base) * CFrame.Angles(0, -t * 2, 0), fadeTo(clamp01(0.5 + 0.5 * k), law))
		local bk = window(t, t0, t0 + 0.55)
		put(ball3, Vector3.one * radius * (1.2 + 1.2 * easeOut(bk, 2)), CFrame.new(base + UP * (h * 0.4 + 6 * bk)), fadeTo(clamp01(bk ^ 1.2), law))
		put(flash, Vector3.one * radius * 1.3 * (0.6 + 0.6 * window(t, t0, t0 + 0.06)), cameraFacing(base + UP * 3), clamp01(window(t, t0 + 0.04, t0 + 0.16)))
		stamp(st, "ignition", h * (1 - k))
		if k >= 1 then
			free(st, col)
			free(st, core)
			free(st, sleeve)
			free(st, ball3)
			free(st, flash)
			return false
		end
		return true
	end
end

-- ── The hook's haze clouds (persist across casts, on server time) ────────────────────────────────────
-- Cloud: a low scalloped fog dome (dark jade, translucent), a soft jade glow inside it and the VaporBillow bake held
-- with loopFor. Ball (R's): a hovering sphere of fog with a jade heart, bobbing at about 9 studs.
local hazeState = { castId = "S05haze", meshes = {}, flips = {}, own = {}, quality = "Reduced", lights = 0 }

local function dropHaze(hz)
	if hazes[hz.id] == hz then
		hazes[hz.id] = nil
	end
	if hz.dead then
		return
	end
	hz.dead = true
	for _, h in hz.handles do
		pcall(function()
			h:Release()
		end)
	end
	if hz.flip then
		stopFlip(hz.flip)
	end
end

local function addHaze(st, target, now)
	local id = target.echo
	if id == nil or typeof(target.to) ~= "Vector3" then
		return
	end
	if hazes[id] then
		dropHaze(hazes[id])
	end
	local radius = target.radius or 8
	local lifetime = (target.duration and target.duration > 0) and target.duration or 5
	local ball = st and st.slot == "R"
	local key = "S05haze:" .. tostring(id)
	local hz = { id = id, seed = #tostring(id) + (tonumber(string.match(tostring(id), "%d+")) or 0), key = key, position = target.to, radius = radius, born = now, expires = now + lifetime, ball = ball, handles = {} }
	local q = "Reduced"
	local function acquire(name, opts)
		if not Pool then
			return nil
		end
		opts.castId, opts.quality, opts.lifetime, opts.cframe = key, q, lifetime + 3, PARK
		local ok, h = pcall(Pool.Acquire, name, opts)
		if ok and h then
			table.insert(hz.handles, h)
			return h
		end
		return nil
	end
	if ball then
		hz.shell = acquire("SphereShell", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.3, size = Vector3.one * 14 })
		hz.glow = acquire("SphereShell", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.4, size = Vector3.one * 9 })
		hz.heart = acquire("SphereShell", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, transparency = 0.3, size = Vector3.one * 4 })
	else
		hz.shell = acquire("DomeScallop", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.45, size = Vector3.new(radius * 1.8, radius * 0.55, radius * 1.8) })
		hz.glow = acquire("DomeSmooth", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.7, size = Vector3.new(radius * 1.3, radius * 0.35, radius * 1.3) })
	end
	if Flip then
		local ok, h = pcall(Flip.Burst, if Species and Species.VaporBillow then LIB else "Impact", if Species and Species.VaporBillow then "VaporBillow" else "SmokeLinger", {
			at = CFrame.new(hz.position + (if ball then UP * 3 else Vector3.zero)), size = if ball then 22 else radius * 2.2, loopFor = lifetime, lifetime = lifetime,
			castId = key, quality = q, speciesId = KIT_ID, color = JADETINT,
		})
		hz.flip = ok and h or nil
	end
	hazes[id] = hz
	stats.hazes += 1
end

local function stepHazes(now)
	for _, hz in hazes do
		if now >= hz.expires or hz.consumed then
			dropHaze(hz)
			continue
		end
		local age = now - hz.born
		local fin = smooth(age / 0.35)
		local fout = 1 - smooth((now - (hz.expires - 0.7)) / 0.7)
		local vis = fin * fout
		local p = hz.position
		local floorY = p.Y
		if hz.ball then
			local c = p + UP * (9 + 0.6 * math.sin(age * 2.2))
			local s = 14 * (0.9 + 0.1 * math.sin(age * 3))
			put(hz.shell, Vector3.one * s, CFrame.new(c) * CFrame.Angles(0, age * 0.9, 0), fadeTo(1 - 0.7 * vis, 1))
			put(hz.glow, Vector3.one * s * 0.66, CFrame.new(c), fadeTo(1 - 0.6 * vis, 1))
			put(hz.heart, Vector3.one * s * 0.3, CFrame.new(c), fadeTo(1 - 0.7 * vis, 1))
		else
			local r = hz.radius
			local breathe = 1 + 0.05 * math.sin(age * 2.4 + (hz.seed or 0))
			put(hz.shell, Vector3.new(r * 1.8 * breathe, r * 0.55 * (0.6 + 0.4 * fin), r * 1.8 * breathe), CFrame.new(p) * CFrame.Angles(0, age * 0.35, 0), 1 - 0.55 * vis)
			put(hz.glow, Vector3.new(r * 1.3, r * 0.35, r * 1.3), CFrame.new(p), 1 - 0.3 * vis)
		end
		for _, h in hz.handles do
			law11Handle(h, floorY)
		end
	end
end

-- R's suction: a torn haze cloud lifts as a twister and streams along an arc into the ball.
local function suction(st, hz, ballAt, t0)
	local from = hz.position
	local r = hz.radius
	local twist = mesh(st, "FunnelTornado", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.3, size = Vector3.new(r * 0.9, 10, r * 0.9) })
	local twistDark = mesh(st, "FunnelBands", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.4, size = Vector3.new(r * 1.0, 10.5, r * 1.0) })
	local puff = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.25, size = Vector3.one * r })
	local streak = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(4, 2, 14) })
	local dist = (flat(ballAt - from)).Magnitude
	local t1 = t0 + 0.12 + math.min(0.45, dist / 90)
	local fired = false
	stats.sucked += 1
	return function(t)
		if t < t0 then
			hide(twist)
			hide(twistDark)
			hide(puff)
			hide(streak)
			return true
		end
		if not fired then
			fired = true
			cue("Tear", st, from)
			speciesBurst(st, "VaporBillow", { at = cameraFacing(from), size = r * 2, lifetime = 0.5, color = JADETINT })
		end
		local law = warningOpacity(from)
		local tw = window(t, t0, t0 + 0.5)
		local th = 10 + 6 * easeOut(window(t, t0, t0 + 0.15), 2)
		put(twist, Vector3.new(r * 0.9 * (1 - 0.6 * tw), th, r * 0.9 * (1 - 0.6 * tw)), CFrame.new(from) * CFrame.Angles(0, t * 9, 0), fadeTo(clamp01(0.3 + 0.7 * tw ^ 1.5), law))
		put(twistDark, Vector3.new(r * (1 - 0.6 * tw), th * 1.05, r * (1 - 0.6 * tw)), CFrame.new(from) * CFrame.Angles(0, -t * 6, 0), fadeTo(clamp01(0.4 + 0.6 * tw ^ 1.5), law))
		local k = window(t, t0 + 0.08, t1)
		local e = smooth(k)
		local pos = from:Lerp(ballAt, e) + UP * (4 + 8 * 4 * e * (1 - e))
		put(puff, Vector3.one * math.max(2, r * (1 - 0.75 * e)), CFrame.new(pos), if k >= 1 then 1 else 0.3)
		local dir = ballAt - pos
		if dir.Magnitude > 0.5 and k < 1 then
			put(streak, Vector3.new(4, 2, 10 + 8 * (1 - e)), CFrame.lookAt(pos + dir.Unit * 3, pos + dir.Unit * 10), 0.15)
		else
			hide(streak)
		end
		stamp(st, "suction", th * (1 - tw))
		if tw >= 1 and k >= 1 then
			free(st, twist)
			free(st, twistDark)
			free(st, puff)
			free(st, streak)
			return false
		end
		return true
	end
end

local function onMark(st, payload)
	local now = serverNow()
	local t0 = (st and st.t) or now
	local ballAt
	for _, target in payload.targets or {} do
		if target.enemyId == nil and target.ground and target.echo ~= nil then
			if target.phase == "apply" then
				addHaze(st, target, now)
			elseif target.phase == "detonate" then
				local hz = hazes[target.echo]
				if hz and not target.skipped and st then
					if st.slot == "R" then
						if not ballAt then
							local fp = st.footprint or {}
							local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin or hz.position
							ballAt = floorBelow(origin + st.direction * ((fp.radius or 32) * 0.55)) + UP * 9
						end
						addLayer(st, suction(st, hz, ballAt, t0))
					else
						addLayer(st, ignition(st, hz.position, hz.radius, t0, hz.ball))
					end
				end
				if hz then
					hz.consumed = true
					dropHaze(hz)
				end
			end
		end
	end
end

-- A release flare at the casting socket: a vapour shell bursting off the fans (or the hand), a jade ring and a flare,
-- so the release frame carries the cast's first broad shape (stage law: burst within 0.1 s).
local function releaseFlare(st, size, tint)
	local shell = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.25, size = Vector3.one * size })
	local ring = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(size, size * 0.12, size) })
	local hot = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * size * 0.5 })
	addLayer(st, function(t)
		if t < st.releaseAt - 0.02 then
			hide(shell)
			hide(ring)
			hide(hot)
			return true
		end
		if not st.flared then
			st.flared = true
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(castSocket(st, 0)), size = size * 1.4, lifetime = 0.3, color = tint or JADETINT })
		end
		local k = window(t, st.releaseAt - 0.02, st.releaseAt + 0.3)
		local p0 = castSocket(st, 0)
		put(shell, Vector3.one * size * (0.5 + 1.1 * easeOut(k, 2)), CFrame.new(p0), clamp01(0.25 + 0.75 * k))
		put(ring, Vector3.new(size * (0.6 + 1.6 * easeOut(k, 2)), size * 0.12, size * (0.6 + 1.6 * easeOut(k, 2))), CFrame.new(p0) * CFrame.Angles(math.rad(70), 0, 0), clamp01(k ^ 1.3))
		put(hot, Vector3.one * size * 0.5 * (1 - 0.6 * k), cameraFacing(p0), clamp01(k * 1.6))
		stamp(st, "releaseFlare", size * (1 - k))
		if k >= 1 then
			free(st, shell)
			free(st, ring)
			free(st, hot)
			return false
		end
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Avatar casts: a vapour orb rides the casting hand through the wind-up (no avatar joints are posed).
local function handOrb(st, t1, size)
	if st.kind ~= "avatar" then
		return
	end
	local orb = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.2, size = Vector3.one * (size or 1.6) })
	local heart = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * (size or 1.6) * 0.45 })
	addLayer(st, function(t)
		local p = castSocket(st, 0)
		local k = window(t, st.windupAt, st.windupAt + 0.12)
		local out = window(t, t1, t1 + 0.1)
		local s = (size or 1.6) * k * (1 - out) * (1 + 0.15 * math.sin(t * 30))
		put(orb, Vector3.one * math.max(0.05, s), CFrame.new(p), if s > 0.05 then 0.2 else 1)
		put(heart, Vector3.one * math.max(0.05, s * 0.45), CFrame.new(p), if s > 0.05 then 0 else 1)
		stamp(st, "handOrb", s)
		if out >= 1 then
			free(st, orb)
			free(st, heart)
			return false
		end
		return true
	end)
end

-- The cast's orb set and soft field (shared helpers), or nil when a helper is missing (the balls are the fallback).
local function softOrb(st, o)
	if not (Orb and Orb.Ready and Orb.Ready()) then
		return nil
	end
	if not st.orbs then
		st.orbs = Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = JADE, core = CORE,
			tint = JADETINT, onError = noteError })
	end
	local ok, orb = pcall(Orb.Add, st.orbs, o)
	if not ok then
		noteError(orb)
		return nil
	end
	return orb
end

local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = floorBelow(st.origin or Vector3.zero).Y
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = noteError })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

-- A lobbed vapour ball from the casting socket to `to`, landing at `t1`: a jade orb (SphereShell body, white core and
-- the shared ChargeOrb glow) in a dark fog skin of smoke that rides with it (a locked body: it flies ~60 studs/s).
-- Falls back to the old own neon part and translucent fog ball when a helper is missing.
local function lob(st, side, to, t1, apex, size)
	local orb = softOrb(st, { size = size, core = 0.55, coreOff = 0.15, glow = 3.4, hero = true })
	local field = softField(st)
	local ball = if orb then nil else ownPart(st, Enum.PartType.Ball, JADE, Enum.Material.Neon, Vector3.one * size)
	local skin = if field then nil else ownPart(st, Enum.PartType.Ball, FOG, Enum.Material.SmoothPlastic, Vector3.one * size * 1.35)
	local body = field and Soft.Body(Vector3.zAxis)
	local fog = field and {}
	if fog then
		for i = 1, 3 do
			fog[i] = Soft.Lobe(field, FOG, false, body)
		end
	end
	local trail = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(2, 1, 7) })
	local from
	addLayer(st, function(t)
		if t < st.releaseAt then
			from = castSocket(st, side)
			if ball then
				ball.Transparency = 1
			end
			if skin then
				skin.Transparency = 1
			end
			if orb then
				Orb.Hide(orb)
			end
			hide(trail)
			return true
		end
		from = from or castSocket(st, side)
		local k = window(t, st.releaseAt, t1)
		local pos = from:Lerp(to + UP * 1.5, k) + UP * (apex * 4 * k * (1 - k))
		local vis = k < 1
		if ball then
			ball.CFrame = CFrame.new(pos)
			ball.Transparency = if vis then 0 else 1
		end
		if skin then
			skin.CFrame = CFrame.new(pos) * CFrame.Angles(t * 7, t * 5, 0)
			skin.Transparency = if vis then 0.45 else 1
		end
		if orb then
			if vis then
				Orb.Place(orb, pos, size, 1)
			else
				Orb.Hide(orb)
			end
		end
		if fog then
			local r = size * 1.35 * 0.5
			for i, tok in fog do
				local a = t * 6 + i * 2.1
				Soft.Place(tok, pos + Vector3.new(math.cos(a), math.sin(a * 0.7) * 0.6, math.sin(a)) * r * 0.35, r, if vis then 0.9 else 0) -- notes: a 0.45-clear ball maps to 0.85-1
			end
		end
		local k2 = window(t - 0.03, st.releaseAt, t1)
		local behind = from:Lerp(to + UP * 1.5, k2) + UP * (apex * 4 * k2 * (1 - k2))
		local d = pos - behind
		if vis and d.Magnitude > 0.05 then
			put(trail, Vector3.new(2, 1, 7), CFrame.lookAt(pos - d.Unit * 3.5, pos + d.Unit), 0.2)
		else
			hide(trail)
		end
		stamp(st, "lob", if vis then size else 0)
		return t < t1 + 0.05
	end)
end

-- M1 · Mist dart. Beats 1-2: a tail flick (left fan, then right) lobs a vapour ball that bursts into a billow 10 tall
-- on its disc and stays as haze. Beat 3 (finisher): both fans flick a ball onto the target and a spark after it; at
-- contact every haze cloud on the field ignites (the server's detonate targets arrive as ground Marks).
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero))
	local radius = fp.radius or 13.6
	local landT = st.contactAt
	local side = if beat == 1 then -1 elseif beat == 2 then 1 else 0
	handOrb(st, st.releaseAt, if st.finisher then 2.2 else 1.6)
	lob(st, side, centre, landT, if beat == 2 then 9 else 6, if st.finisher then 2.6 else 2.2)
	-- The flick: a jade crescent snaps off the fan (or the hand) at release with a puff of vapour, so the release reads.
	local flick = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(if st.finisher then 9 else 7, 0.3, 3) })
	local flickPuff = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.3, size = Vector3.one * 2.5 })
	addLayer(st, function(t)
		if t < st.releaseAt - 0.03 then
			hide(flick)
			hide(flickPuff)
			return true
		end
		if not st.flicked then
			st.flicked = true
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(castSocket(st, side)), size = if st.finisher then 7 else 5, lifetime = 0.25, color = if st.finisher then FIRETINT else JADETINT })
		end
		local k = window(t, st.releaseAt - 0.03, st.releaseAt + 0.2)
		local p0 = castSocket(st, side)
		local toward = flat(centre - p0)
		toward = if toward.Magnitude > 0.1 then toward.Unit else st.direction
		local swing = CFrame.lookAt(p0, p0 + toward) * CFrame.Angles(0, 0, math.rad((side ~= 0 and side or 1) * (60 - 120 * smooth(k)))) * CFrame.Angles(math.pi / 2, 0, 0)
		put(flick, Vector3.new(if st.finisher then 9 else 7, 0.3, 3) * (0.6 + 0.6 * k), swing, clamp01(k ^ 1.5))
		put(flickPuff, Vector3.one * (2 + 4 * easeOut(k, 2)), CFrame.new(p0 + toward * 2 * k), clamp01(0.3 + 0.7 * k))
		stamp(st, "flick", 1 - k)
		if k >= 1 then
			free(st, flick)
			free(st, flickPuff)
			return false
		end
		return true
	end)
	addLayer(st, billow(st, centre, if st.finisher then 12.5 else 11.5, landT, landT + 0.42, "billow"))
	addLayer(st, groundRing(st, centre, radius * 0.4, radius, landT, landT + 0.36, FOG, 0.5))
	if st.finisher then
		releaseFlare(st, 5, FIRETINT)
		-- The spark: a warning-yellow streak chases the ball off the tail and lands on it a beat later.
		local spark = ownPart(st, Enum.PartType.Ball, YELLOW, Enum.Material.Neon, Vector3.one * 0.9)
		local sparkCore = ownPart(st, Enum.PartType.Ball, CORE, Enum.Material.Neon, Vector3.one * 0.45)
		local tail = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = YELLOW, outline = false, size = Vector3.new(2.4, 1.2, 9) })
		local from
		addLayer(st, function(t)
			if t < st.releaseAt then
				from = castSocket(st, 0)
				return true
			end
			from = from or castSocket(st, 0)
			local k = window(t, st.releaseAt + 0.03, landT)
			local pos = from:Lerp(centre + UP * 2, k) + UP * (5 * 4 * k * (1 - k))
			local vis = k < 1
			for i, p in { spark, sparkCore } do
				if p then
					p.CFrame = CFrame.new(pos)
					p.Transparency = if vis then 0 else 1
					p.Size = Vector3.one * (if i == 1 then 0.9 else 0.45) * (1 + 0.4 * math.sin(t * 60))
				end
			end
			local d = centre - pos
			if vis and d.Magnitude > 0.5 then
				put(tail, Vector3.new(2.4, 1.2, 9), CFrame.lookAt(pos - d.Unit * 4.5, pos + d.Unit), 0.05)
			else
				hide(tail)
			end
			stamp(st, "spark", if vis then 1 else 0)
			if k >= 1 and not st.sparked then
				st.sparked = true
				cue("Spark", st, centre)
				burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * 2), size = 10, lifetime = 0.45, color = FIRETINT })
			end
			return t < landT + 0.05
		end)
		-- If the ignition events are late or missing, the finisher still flashes its own billow (no extra damage).
		addLayer(st, function(t)
			if t >= landT + 0.25 and not st.ignitedOwn and not st.sawIgnite then
				st.ignitedOwn = true
				addLayer(st, ignition(st, centre, 8, t, false))
			end
			return t < landT + 0.3
		end)
	end
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.22)
		if st.finisher then
			motion.Body = CFrame.new(0, 0.12 * load, 0.08 * load) * rot(8 * load - 6 * strike, 0, 0)
			poseAdd(motion, "TailBase", rot(-18, 0, 0), load)
			poseAdd(motion, "TailBase", rot(26, 0, 0), strike)
			poseAdd(motion, "TailArc", rot(-22, 0, 0), load)
			poseAdd(motion, "TailArc", rot(30, 0, 0), strike)
			poseAdd(motion, "FanL", rot(0, 0, 24), load)
			poseAdd(motion, "FanR", rot(0, 0, -24), load)
			poseAdd(motion, "FanL", rot(28, 0, -10), strike)
			poseAdd(motion, "FanR", rot(28, 0, 10), strike)
			poseAdd(motion, "Head", rot(-14, 0, 0), strike)
			poseAdd(motion, "ForeL", rot(20, 0, 0), load)
			poseAdd(motion, "ForeR", rot(20, 0, 0), load)
		else
			local s = side
			poseAdd(motion, "TailBase", rot(-10, s * 14, -s * 8), load)
			poseAdd(motion, "TailBase", rot(18, -s * 18, s * 12), strike)
			poseAdd(motion, "TailArc", rot(-16, 0, -s * 10), load)
			poseAdd(motion, "TailArc", rot(24, 0, s * 16), strike)
			poseAdd(motion, if s < 0 then "FanL" else "FanR", rot(-12, 0, s * -20), load)
			poseAdd(motion, if s < 0 then "FanL" else "FanR", rot(30, 0, s * 26), strike)
			poseAdd(motion, "Head", rot(4, -s * 14, 0), load + strike)
			poseAdd(motion, "Body", rot(0, s * 6, s * 4), strike)
		end
	end
end

-- E · Vapor cloak. Two rolling fog banks pour down the lane on the server's sweep fronts: the lower bank 22 tall,
-- the upper bank cresting it at 32 as it rolls over (the second part, which leaves the Burn field and the haze).
-- Each bank: a curling dark-jade fog wall (WaveCurl, alpha), a jade-lit crest shell inside it, a white-hot crest line on
-- the leading curl, the FogRoll bake held on the front and spray along the top.
function Moves.E(st)
	handOrb(st, st.releaseAt, 2.4)
	releaseFlare(st, 7)
	local banks = {}
	for i, part in st.parts do
		local fp = partFootprint(st, part)
		if fp and typeof(fp.origin) == "Vector3" then
			table.insert(banks, { part = part, fp = fp, index = i })
		end
	end
	if #banks == 0 then
		return
	end
	for i, b in banks do
		local fp = b.fp
		local dir = unitFlat(fp.direction or st.direction)
		local width = fp.width or 26
		local length = fp.length or 95
		local origin = fp.origin
		local height = if i == 1 then 22 else 32
		local t0 = b.part.at or st.contactAt
		local dur = (fp.sweep and fp.sweep.duration) or 0.8
		local wall = mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.4, size = Vector3.new(width, height, height * 1.03) })
		local crest = mesh(st, "WaveCurl", { material = Enum.Material.Neon, color = JADE, outline = false, size = Vector3.new(width * 0.96, height * 1.06, height * 0.5) })
		local line = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.2, width * 0.9, 2.2) })
		local skirt = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = JADE, outline = true, outlineColor = DARK, size = Vector3.new(width, 0.5, width) })
		local holdFlip
		local start = 10 -- clear of the caster (law 8: no opaque geometry within 6 studs of the caster)
		addLayer(st, function(t)
			if t < t0 - 0.12 then
				hide(wall)
				hide(crest)
				hide(line)
				hide(skirt)
				return true
			end
			local k = window(t, t0, t0 + dur)
			local front = start + (length - start) * k
			local rise = easeOut(window(t, t0 - 0.12, t0 + 0.3), 1.6)
			local out = window(t, t0 + dur, t0 + dur + 0.55)
			local h = height * (0.3 + 0.7 * rise) * (1 - 0.35 * out)
			local base = floorBelow(origin + dir * front)
			local frame = CFrame.lookAt(base, base + dir) -- -Z along the lane: the curl leads
			local roll = math.sin(t * 7 + i) * 0.04
			local law = warningOpacity(base)
			put(wall, Vector3.new(width, h, h * 1.03), frame * CFrame.Angles(roll, 0, 0) * CFrame.new(0, 0, 0.12 * h), fadeTo(clamp01(0.3 + 0.7 * out), law))
			put(crest, Vector3.new(width * 0.96, h * 1.08, h * 0.5), frame * CFrame.new(0, 0, -0.08 * h), fadeTo(clamp01(0.1 + 0.9 * out), law))
			put(line, Vector3.new(2.4 + 0.6 * math.sin(t * 40), width * 0.92, 2.4), frame * CFrame.new(-width * 0.46, h * 1.06, 0.02 * h) * CFrame.Angles(0, 0, -math.pi / 2), fadeTo(clamp01(out * 1.6), law))
			put(skirt, Vector3.new(width * 1.0, 0.6, width * 0.5), frame * CFrame.new(0, 0.1, -width * 0.12), fadeTo(clamp01(0.25 + 0.75 * out), law))
			if not holdFlip and t >= t0 then
				cue("FogBank", st, base)
				holdFlip = speciesBurst(st, "FogRoll", {
					at = function()
						local b2 = floorBelow(origin + dir * (start + (length - start) * window(st.t or t, t0, t0 + dur)))
						return CFrame.lookAt(b2, b2 + rightOf(dir))
					end,
					size = height * ((Species and Species.FogRoll and Species.FogRoll.studs) or 30) / 22, loopFor = dur + 0.5, color = JADETINT,
				})
				if st.quality == "Full" then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(floorBelow(origin + dir * start)), size = width, lifetime = 0.8, color = JADETINT })
				end
			end
			stamp(st, if i == 1 then "bankLow" else "bankHigh", h * (1 - out))
			if out >= 1 then
				free(st, wall)
				free(st, crest)
				free(st, line)
				free(st, skirt)
				return false
			end
			return true
		end)
		addLayer(st, groundRing(st, floorBelow(origin + dir * (start + 6)), 3, width * 0.45, t0, t0 + 0.4, JADE, 0.6))
	end
	-- The second bank's light: a jade release flash on the crest.
	local light = flashLight(st, floorBelow(banks[1].fp.origin + st.direction * 20) + UP * 12, JADE_HOT, 6, 50, st.contactAt, 0.5)
	if light then
		addLayer(st, light)
	end
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.6)
		local hold = envelope(t, st.releaseAt, st.contactAt + 1.0, 0.1, 0.4)
		motion.Body = CFrame.new(0, -0.18 * load - 0.1 * hold, 0.1 * load) * rot(-6 * load + 4 * strike, 0, 0)
		poseAdd(motion, "TailBase", rot(-24, 0, 0), load)
		poseAdd(motion, "TailArc", rot(-18, 0, 0), load)
		poseAdd(motion, "TailBase", rot(30, 0, 0), strike + 0.5 * hold)
		poseAdd(motion, "TailArc", rot(24, 0, 0), strike + 0.5 * hold)
		poseAdd(motion, "FanL", rot(0, 0, 36), load + hold)
		poseAdd(motion, "FanR", rot(0, 0, -36), load + hold)
		poseAdd(motion, "FanL", rot(34, 0, 0), strike)
		poseAdd(motion, "FanR", rot(34, 0, 0), strike)
		poseAdd(motion, "Head", rot(-12, 0, 0), load + hold)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(-14, 0, 0), load)
			poseAdd(motion, "ForeLower" .. s, rot(18, 0, 0), load)
			poseAdd(motion, "Hind" .. s, rot(14, 0, 0), load)
		end
	end
end

-- F · Condensation trap. A flat cloud forms 20 studs over the target (a lens of two scalloped domes, dark jade with a
-- jade underside), droplets bead on its belly through the wind-up, then a hard shower drops in two waves: rain streaks
-- from belly to floor with white cores and splash rings. The spent cloud sinks into haze (the hook).
function Moves.F(st)
	handOrb(st, st.releaseAt, 1.8)
	local p1 = st.parts[1] or { index = 1, at = st.contactAt }
	local fp = partFootprint(st, p1) or st.footprint or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero))
	local radius = fp.radius or 22
	local cloudY = 20
	local w = radius * 2 * 0.95
	local top = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, size = Vector3.new(w, 5, w) })
	local belly = mesh(st, "DomeScallop", { material = Enum.Material.Neon, color = JADE, outline = false, size = Vector3.new(w * 0.92, 3, w * 0.92) })
	local wave2 = (st.parts[2] and st.parts[2].at) or (st.contactAt + 0.45)
	local showerEnd = wave2 + 0.55
	addLayer(st, function(t)
		local form = easeOut(window(t, st.windupAt + 0.05, st.releaseAt), 2)
		local sink = window(t, showerEnd, st.tailUntil - 0.05)
		local y = cloudY - 12 * smooth(sink)
		local scale = 0.35 + 0.65 * form
		local c = centre + UP * y
		put(top, Vector3.new(w * scale, 5 + 2 * form, w * scale), CFrame.new(c) * CFrame.Angles(0, t * 0.4, 0), clamp01(1 - 0.9 * form + 0.9 * sink))
		put(belly, Vector3.new(w * 0.92 * scale, 3, w * 0.92 * scale), CFrame.new(c) * CFrame.Angles(math.pi, -t * 0.3, 0), clamp01(1 - 0.75 * form + 0.9 * sink + 0.2 * envelope(t, st.contactAt, showerEnd, 0.05, 0.2)))
		stamp(st, "cloud", (y + 6) * form * (1 - sink))
		if sink >= 1 then
			free(st, top)
			free(st, belly)
			return false
		end
		return true
	end)
	-- Beading droplets on the belly during the wind-up.
	local drops = {}
	for i = 1, (if st.quality == "Full" then 10 else 5) do
		local a = hash(i * 2.3) * math.pi * 2
		local r = radius * 0.75 * math.sqrt(hash(i * 5.1))
		drops[i] = { p = ownPart(st, Enum.PartType.Ball, CORE, Enum.Material.Neon, Vector3.one), at = centre + Vector3.new(math.cos(a) * r, cloudY - 1.6, math.sin(a) * r), d = hash(i * 7.7) * 0.25 }
	end
	addLayer(st, function(t)
		for _, d in drops do
			if d.p then
				local k = window(t, st.windupAt + 0.12 + d.d, st.releaseAt)
				local fall = window(t, st.releaseAt, st.contactAt)
				d.p.Size = Vector3.one * (0.3 + 1.0 * k)
				d.p.CFrame = CFrame.new(d.at - UP * (cloudY - 1) * fall * fall)
				d.p.Transparency = if k > 0 and fall < 1 then 0 else 1
			end
		end
		stamp(st, "beads", window(t, st.windupAt + 0.12, st.releaseAt))
		return t < st.contactAt + 0.05
	end)
	-- The shower: streaks re-seeded every 0.07 s inside the disc, cloud belly to floor.
	local n = if st.quality == "Full" then 12 else 6
	local streaks = {}
	for i = 1, n do
		streaks[i] = {
			body = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(0.7, cloudY, 0.7) }),
			core = if i % 2 == 0 then mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(0.3, cloudY, 0.3) }) else nil,
		}
	end
	local splashes = 0
	addLayer(st, function(t)
		local active = (t >= st.contactAt - 0.05 and t < st.contactAt + 0.4) or (t >= wave2 - 0.05 and t < showerEnd)
		local seed = math.floor(t / 0.07)
		local law = warningOpacity(centre)
		for i, s in streaks do
			if active then
				local a = hash(i * 3.1 + seed * 1.7) * math.pi * 2
				local r = radius * 0.92 * math.sqrt(hash(i * 1.3 + seed * 2.9))
				local foot = centre + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				local len = cloudY - 1
				put(s.body, Vector3.new(0.7, len, 0.7), CFrame.new(foot), fadeTo(0.05, law))
				put(s.core, Vector3.new(0.3, len, 0.3), CFrame.new(foot), fadeTo(0, law))
			else
				hide(s.body)
				hide(s.core)
			end
		end
		if active and st.quality == "Full" and splashes < 10 and math.floor(t / 0.09) ~= st.lastSplash then
			st.lastSplash = math.floor(t / 0.09)
			splashes += 1
			local a = hash(splashes * 4.4) * math.pi * 2
			local r = radius * 0.8 * math.sqrt(hash(splashes * 9.2))
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + Vector3.new(math.cos(a) * r, 0.2, math.sin(a) * r)), size = 6, lifetime = 0.35, color = JADETINT })
		end
		stamp(st, "shower", if active then cloudY else 0)
		if t > showerEnd + 0.05 then
			for _, s in streaks do
				free(st, s.body)
				free(st, s.core)
			end
			return false
		end
		return true
	end)
	addLayer(st, function(t)
		if t >= st.contactAt and not st.f1 then
			st.f1 = true
			cue("ShowerHit", st, centre)
			speciesBurst(st, "VaporBillow", { at = cameraFacing(centre), size = radius * 1.6, lifetime = 0.9, color = JADETINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = radius * 1.8, lifetime = 0.6, color = JADETINT })
		end
		if t >= wave2 and not st.f2 then
			st.f2 = true
			cue("ShowerHard", st, centre)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * cloudY * 0.5), size = cloudY, lifetime = 0.5, color = JADETINT })
		end
		return t < wave2 + 0.05
	end)
	addLayer(st, groundRing(st, centre, radius * 0.5, radius, st.contactAt, st.contactAt + 0.45, JADE, 0.6))
	addLayer(st, groundRing(st, centre, radius * 0.6, radius, wave2, wave2 + 0.45, JADE_HOT, 0.5))
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.5)
		local wring = envelope(t, st.contactAt, showerEnd, 0.08, 0.3)
		motion.Body = CFrame.new(0, 0.1 * load, 0) * rot(10 * load, 0, 0)
		poseAdd(motion, "Head", rot(26, 0, 0), load)
		poseAdd(motion, "Head", rot(-10, 0, 0), strike)
		poseAdd(motion, "TailBase", rot(-30, 0, 0), load)
		poseAdd(motion, "TailArc", rot(-20, 0, 0), load)
		poseAdd(motion, "FanL", rot(-10, 0, 30), load)
		poseAdd(motion, "FanR", rot(-10, 0, -30), load)
		poseAdd(motion, "FanL", rot(26, 18 * math.sin(t * 18), -12), wring)
		poseAdd(motion, "FanR", rot(26, -18 * math.sin(t * 18), 12), wring)
		poseAdd(motion, "ForeL", rot(16, 0, 0), load)
		poseAdd(motion, "ForeR", rot(16, 0, 0), load)
	end
end

-- R · Tailwind inversion. Both fans fan backward and the wind reverses: wind lines converge over the fan onto a
-- funnel 20 tall in front of the caster, whose mouth packs a ball of haze 14 across (fog shell, jade glow, white
-- heart). Every haze cloud on the field is torn up as a twister and streams into the ball (suction layers from the
-- detonate Marks). The ball stays as the hook's haze (planted at the fan centre).
function Moves.R(st)
	handOrb(st, st.releaseAt, 1.8)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local radius = fp.radius or 32
	local ground = floorBelow(origin + dir * (radius * 0.55))
	local ballAt = ground + UP * 9
	local funnel = mesh(st, "FunnelTornado", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.25, size = Vector3.new(19, 20, 19) })
	local bands = mesh(st, "FunnelBands", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.35, size = Vector3.new(17, 20, 17) })
	local shell = mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = FOG, outline = false, transparency = 0.2, size = Vector3.one * 14 })
	local glow = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = JADE, outline = false, transparency = 0.15, size = Vector3.one * 10 })
	local heart = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 4.5 })
	local disc = mesh(st, "SpiralDisc", { material = Enum.Material.Neon, color = JADE, outline = true, outlineColor = DARK, size = Vector3.new(26, 0.4, 26) })
	local lines = {}
	for i = 1, (if st.quality == "Full" then 7 else 4) do
		lines[i] = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = JADE_HOT, outline = false, size = Vector3.new(6, 2.5, 16) })
	end
	local light = flashLight(st, ballAt, JADE_HOT, 5, 40, st.contactAt, 0.6)
	if light then
		addLayer(st, light)
	end
	addLayer(st, function(t)
		local form = easeOut(window(t, st.releaseAt - 0.1, st.contactAt + 0.08), 2)
		local out = window(t, st.tailUntil - 0.45, st.tailUntil)
		local law = warningOpacity(ground)
		local h = 20 * form * (1 - 0.4 * out)
		put(funnel, Vector3.new(19 * form, math.max(0.3, h), 19 * form), CFrame.new(ground) * CFrame.Angles(0, t * 8, 0), fadeTo(clamp01(0.25 + 0.75 * out), law))
		put(bands, Vector3.new(20 * form, math.max(0.3, h * 1.02), 20 * form), CFrame.new(ground) * CFrame.Angles(0, -t * 5, 0), fadeTo(clamp01(0.35 + 0.65 * out), law))
		local pack = window(t, st.contactAt, st.contactAt + 0.6)
		local s = 16 * (0.3 + 0.7 * form) * (1 + 0.15 * (1 - pack) * math.sin(t * 25))
		local c = ground + UP * (6 + 6 * form)
		put(shell, Vector3.one * s, CFrame.new(c) * CFrame.Angles(0, t * 2, 0), fadeTo(clamp01(0.2 + 0.8 * out), law))
		put(glow, Vector3.one * s * 0.7, CFrame.new(c), fadeTo(clamp01(0.15 + 0.85 * out), law))
		put(heart, Vector3.one * s * 0.32 * (1 + 0.3 * envelope(t, st.contactAt, st.contactAt + 0.3, 0.05, 0.2)), CFrame.new(c), fadeTo(clamp01(out * 1.3), law))
		put(disc, Vector3.new(26 * form, 0.4, 26 * form), CFrame.new(ground + UP * 0.12) * CFrame.Angles(0, -t * 3, 0), fadeTo(clamp01(0.2 + 0.8 * out), law))
		-- Wind lines: converge from the fan rim onto the ball, sheaf heads leading inward.
		local half = rad(((fp.angle or 140) * 0.5) * 0.85)
		for i, l in lines do
			local a = -half + (i - 1) / math.max(1, #lines - 1) * half * 2
			local rimDir = dir * math.cos(a) + rightOf(dir) * math.sin(a)
			local phase = ((t * 1.8) + i * 0.37) % 1
			local from = origin + rimDir * (radius * 0.85 * (1 - 0.55 * phase) - 8) + UP * (5 + 4 * hash(i))
			local toward = c - from
			if toward.Magnitude > 1 and form > 0.05 then
				put(l, Vector3.new(6, 2.5, 16), CFrame.lookAt(from, from + toward.Unit), fadeTo(clamp01(0.1 + 0.9 * out + 0.4 * phase), law))
			else
				hide(l)
			end
		end
		if t >= st.contactAt and not st.rFired then
			st.rFired = true
			cue("Inhale", st, c)
			speciesBurst(st, "VaporBillow", { at = cameraFacing(ground), size = 24, lifetime = 1.1, color = JADETINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(c), size = 18, lifetime = 0.5, color = JADETINT })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(ground), size = 22, lifetime = 0.8, color = JADETINT })
			end
		end
		stamp(st, "funnelBall", (c.Y - ground.Y + s * 0.5) * form * (1 - out))
		if out >= 1 then
			free(st, funnel)
			free(st, bands)
			free(st, shell)
			free(st, glow)
			free(st, heart)
			free(st, disc)
			for _, l in lines do
				free(st, l)
			end
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.7)
		local hold = envelope(t, st.releaseAt, st.contactAt + 0.7, 0.1, 0.4)
		motion.Body = CFrame.new(0, -0.2 * (load + hold), -0.06 * hold) * rot(-8 * hold, 0, 0)
		poseAdd(motion, "Head", rot(-10, 0, 0), load + hold)
		poseAdd(motion, "TailBase", rot(10, 0, 0), load)
		poseAdd(motion, "TailBase", rot(34, 0, 0), strike + hold)
		poseAdd(motion, "TailArc", rot(28, 0, 0), strike + hold)
		poseAdd(motion, "FanL", rot(-14, 22, 18), load)
		poseAdd(motion, "FanR", rot(-14, -22, -18), load)
		poseAdd(motion, "FanL", rot(40, -18 + 10 * math.sin(t * 22), 26), strike + hold)
		poseAdd(motion, "FanR", rot(40, 18 - 10 * math.sin(t * 22), -26), strike + hold)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(-18, 0, 0), hold)
			poseAdd(motion, "ForeLower" .. s, rot(20, 0, 0), hold)
			poseAdd(motion, "Hind" .. s, rot(18, 0, 0), hold)
		end
	end
end

-- Q · Closed weather. A scalloped dome of green fog rises from a ring and closes over the field ahead (45 tall); it
-- thickens until the inside is a jade glow with the enemies as silhouettes. The skunk steps back out of the dome,
-- turns its back and clicks one spark off its tail (on avatar casts the spark leaves the hand): the dome goes up as a
-- rolling fireball that climbs into a mushroom 60 tall (white-hot stem, turning fire cap, dark smoke shell, a ring of
-- flame round the stem) while every other haze cloud on the field ignites (detonate Marks).
function Moves.Q(st)
	handOrb(st, st.releaseAt, 2.6)
	local p1 = st.parts[1] or { index = 1, at = st.contactAt }
	local p2 = st.parts[2] or { index = 2, at = st.contactAt + 1.7 }
	local fp = partFootprint(st, p1) or st.footprint or {}
	local centre = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin or Vector3.zero))
	local radius = fp.radius or 30
	local igniteT = p2.at or (st.contactAt + 1.7)
	local sparkT = igniteT - 0.18
	local D = radius * 2
	local outer = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = FOG:Lerp(JADE, 0.45), outline = false, transparency = 0.5, size = Vector3.new(D, 45, D) })
	local inner = mesh(st, "DomeSmooth", { material = Enum.Material.Neon, color = JADE_HOT:Lerp(CORE, 0.4), outline = false, transparency = 0.6, size = Vector3.new(D * 0.92, 40, D * 0.92) })
	local rim = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = FOG, outline = true, outlineColor = DARK, size = Vector3.new(D, 2.4, D) })
	local film = mesh(st, "DiscRipple", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.5, size = Vector3.new(D * 0.95, 0.4, D * 0.95) })
	-- Dome: rises from its rim through the wind-up, closes at contact, thickens to silhouettes; at the spark the dome
	-- itself goes up: it catches (fog -> fire), rolls and lifts a few studs as one opaque rolling fireball, shrinks and
	-- cools to smoke while the mushroom stem and cap take over and climb to 60 (the held peak).
	local DOME_FOG = FOG:Lerp(JADE, 0.45)
	local DOME_FIRE = Color3.fromRGB(232, 96, 18)
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt + 0.1, st.contactAt), 2)
		local thick = smooth(window(t, st.contactAt, st.contactAt + 1.2))
		local catch = smooth(window(t, igniteT - 0.02, igniteT + 0.12))
		local lift = easeOut(window(t, igniteT + 0.05, igniteT + 1.1), 1.8)
		local cool = smooth(window(t, igniteT + 0.6, igniteT + 1.3))
		local gone = window(t, igniteT + 1.1, igniteT + 1.6)
		local law = warningOpacity(centre)
		local h = 45 * rise * (1 - 0.35 * cool)
		local d = D * (0.9 + 0.1 * rise) * (1 + 0.12 * catch - 0.38 * cool)
		local flash = envelope(t, igniteT - 0.02, igniteT + 0.2, 0.02, 0.15)
		-- Camera clearing (lead ruling): any dome surface within 14 studs of the camera fades out.
		local clear = 0
		local cam = Workspace.CurrentCamera
		local at = centre + UP * (4 * lift)
		if cam then
			local rel = cam.CFrame.Position - at
			local e = Vector3.new(rel.X / math.max(1, d * 0.5), rel.Y / math.max(1, h), rel.Z / math.max(1, d * 0.5))
			local surface = math.abs(e.Magnitude - 1) * math.min(d * 0.5, math.max(h, 1))
			clear = clamp01((14 - surface) / 6)
		end
		if outer then
			outer:SetColor(DOME_FOG:Lerp(DOME_FIRE, catch):Lerp(DARK, cool * 0.85))
		end
		if inner then
			inner:SetColor(JADE_HOT:Lerp(CORE, 0.4):Lerp(FLAME, catch))
		end
		local fogT = 0.86 - 0.08 * thick
		local outerT = fogT + (0.05 - fogT) * catch + gone + clear
		local innerT = (0.88 - 0.08 * thick - 0.3 * flash) * (1 - catch) + (0.7 + 0.3 * cool) * catch + gone + clear
		put(outer, Vector3.new(d, math.max(0.3, h), d), CFrame.new(at) * CFrame.Angles(0, t * (0.25 + 1.4 * catch), 0), fadeTo(clamp01(outerT), law))
		put(inner, Vector3.new(d * 0.82, math.max(0.3, h * 0.8), d * 0.82), CFrame.new(at) * CFrame.Angles(0, -t * (0.4 + 1.2 * catch), 0), fadeTo(clamp01(innerT), law))
		put(rim, Vector3.new(d, 2.4, d), CFrame.new(centre + UP * 0.8), fadeTo(clamp01(1 - rise + catch + 3 * thick), law))
		put(film, Vector3.new(d * 0.95, 0.4, d * 0.95), CFrame.new(centre + UP * 0.1) * CFrame.Angles(0, t * 0.6, 0), fadeTo(clamp01(0.85 - 0.1 * thick + catch), law))
		stamp(st, "dome", h * (1 - catch))
		stamp(st, "domeFire", h * catch * (1 - gone))
		if gone >= 1 then
			free(st, outer)
			free(st, inner)
			free(st, rim)
			free(st, film)
			return false
		end
		return true
	end)
	-- Fog churning inside the dome (held bake) and its closing burst.
	addLayer(st, function(t)
		if t >= st.contactAt and not st.qFog then
			st.qFog = true
			cue("DomeClose", st, centre)
			speciesBurst(st, "VaporBillow", { at = cameraFacing(centre), size = D * 0.45, loopFor = igniteT - st.contactAt, color = JADETINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = D * 0.8, lifetime = 0.5, color = JADETINT })
		end
		return t < st.contactAt + 0.05
	end)
	addLayer(st, groundRing(st, centre, radius * 0.7, radius, st.contactAt, st.contactAt + 0.4, FOG, 0.4))
	-- The spark: from the pet's tail (after it turns its back) or the avatar's hand, to the dome's foot.
	local spark = ownPart(st, Enum.PartType.Ball, YELLOW, Enum.Material.Neon, Vector3.one * 1.4)
	local sparkCore = ownPart(st, Enum.PartType.Ball, CORE, Enum.Material.Neon, Vector3.one * 0.7)
	local sparkTail = mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = YELLOW, outline = false, size = Vector3.new(3, 1.5, 12) })
	local foot = centre - st.direction * radius * 0.85
	local from
	addLayer(st, function(t)
		if t < sparkT - 0.08 then
			from = castSocket(st, 0)
			return true
		end
		if not st.clicked then
			st.clicked = true
			cue("TailClick", st, from)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(from), size = 6, lifetime = 0.4, color = FIRETINT })
			burst(st, "Energy", "MuzzleFlare", { at = CFrame.new(from), size = 5, lifetime = 0.25, color = FIRETINT })
		end
		local k = window(t, sparkT, igniteT)
		local pos = from:Lerp(foot + UP * 1.5, k) + UP * (4 * 4 * k * (1 - k))
		local vis = t >= sparkT and k < 1
		for _, p in { spark, sparkCore } do
			if p then
				p.CFrame = CFrame.new(pos)
				p.Transparency = if vis then 0 else 1
			end
		end
		local d = (foot + UP * 1.5) - pos
		if vis and d.Magnitude > 0.5 then
			put(sparkTail, Vector3.new(3, 1.5, 12), CFrame.lookAt(pos - d.Unit * 6, pos + d.Unit), 0.05)
		else
			hide(sparkTail)
		end
		stamp(st, "spark", if vis then 1.4 else 0)
		return t < igniteT + 0.05
	end)
	-- The mushroom (the held peak, lead ruling 30 Nov): an orange-white fireball core rolls up out of the dome on a
	-- white-hot stem, swelling as it climbs; a jade-and-black smoke cap with lit jade rims rides on top of it and
	-- climbs to a 60-stud top; a ring of flame opens round the stem. The fireball stays low enough to read in frame at
	-- the default follow camera, with the brightest pixels on it; the cap's top leaves the frame as it reaches 60.
	local fireball = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one * 20 })
	local fireCore = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 12 })
	local stem = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = YELLOW, outline = true, outlineColor = DARK, size = Vector3.new(9, 30, 9) })
	local stemCore = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(3.6, 30, 3.6) })
	local sleeve = if st.quality == "Full" then mesh(st, "PillarColumn", { material = Enum.Material.SmoothPlastic, color = DARK, outline = false, transparency = 0.45, size = Vector3.new(16, 26, 16) }) else nil
	local capFire = mesh(st, "DomeScallop", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.new(34, 14, 34) })
	local capSmoke = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = DARK:Lerp(FOG, 0.3), outline = false, size = Vector3.new(42, 20, 42) })
	local capRim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = JADE_HOT, outline = true, outlineColor = DARK, size = Vector3.new(42, 2.4, 42) })
	local flameRing = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = YELLOW, outline = true, outlineColor = DARK, size = Vector3.new(20, 2.5, 20) })
	local burstFlash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 24 })
	local ignited = false
	addLayer(st, function(t)
		if t < igniteT then
			hide(fireball)
			hide(fireCore)
			hide(stem)
			hide(stemCore)
			hide(sleeve)
			hide(capFire)
			hide(capSmoke)
			hide(capRim)
			hide(flameRing)
			hide(burstFlash)
			return true
		end
		if not ignited then
			ignited = true
			cue("Mushroom", st, centre)
			speciesBurst(st, "MushroomRise", { at = cameraFacing(centre), size = 52, lifetime = 2.4, color = { emissive = FLAME, core = CORE, dark = DARK } })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = D * 1.1, lifetime = 0.8, color = FIRETINT })
			if st.quality == "Full" then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(centre), size = radius, lifetime = 1.5, color = FIRETINT })
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(centre), size = radius * 0.8, lifetime = 1.0, color = FIRETINT })
			end
		end
		local form = easeOut(window(t, igniteT, igniteT + 0.45), 2)
		local climb = smooth(window(t, igniteT + 1.3, igniteT + 2.25))
		local out = window(t, st.tailUntil - 0.8, st.tailUntil)
		local law = warningOpacity(centre)
		local roll = CFrame.Angles(0, t * 1.6, 0)
		-- Fireball core: rolls up from the dome floor to a centre 20 up, swelling 16 -> 30 across.
		local fbR = (16 + 18 * form) * 0.5 - 3 * climb
		local fbY = 4 + 6 * form + 10 * climb
		put(fireball, Vector3.one * fbR * 2, CFrame.new(centre + UP * fbY) * roll, fadeTo(clamp01(0.05 + 0.95 * out), law))
		local camNow = Workspace.CurrentCamera
		local toward = if camNow then unitFlat(camNow.CFrame.Position - centre) else -st.direction
		local front = D * 0.48 * (1 - smooth(window(t, igniteT + 0.6, igniteT + 1.2)))
		put(fireCore, Vector3.one * fbR * 0.6 * (1 - 0.3 * out), CFrame.new(centre + UP * (fbY + 4) + toward * front), fadeTo(clamp01(out * 1.3), law))
		-- Cap: rides the fireball and climbs to a 60-stud top (cap base 50, 20 tall at full scale).
		local appear = window(t, igniteT + 0.3, igniteT + 0.65)
		local capS = 0.7 + 0.2 * form + 0.1 * climb
		local capBase = math.max(fbY + fbR * 0.5, 14 + 3 * form + 33 * climb)
		local stemH = math.max(0.3, capBase + 2) -- the stem runs up into the cap (one standing mushroom)
		put(stem, Vector3.new(9 * (1 - 0.3 * out), stemH, 9 * (1 - 0.3 * out)), CFrame.new(centre) * CFrame.Angles(0, t * 3, 0), fadeTo(clamp01(out ^ 0.8), law))
		put(stemCore, Vector3.new(3.6 * (1 - 0.5 * out), stemH * 1.01, 3.6 * (1 - 0.5 * out)), CFrame.new(centre), fadeTo(clamp01(out * 1.4), law))
		put(sleeve, Vector3.new(16, stemH * 0.9, 16) * (1 + 0.2 * out), CFrame.new(centre) * CFrame.Angles(0, -t, 0), fadeTo(clamp01(0.45 + 0.55 * out), law))
		put(capFire, Vector3.new(34, 14, 34) * capS, CFrame.new(centre + UP * (capBase - 1)) * roll, fadeTo(clamp01(math.max(0.1 + 0.9 * out, 1 - appear)), law))
		put(capSmoke, Vector3.new(42, 20, 42) * capS * (1 + 0.08 * out), CFrame.new(centre + UP * capBase) * CFrame.Angles(0, -t * 0.8, 0), fadeTo(clamp01(math.max(0.12 + 0.88 * out, 1 - appear)), law))
		put(capRim, Vector3.new(42 * capS, 2.4, 42 * capS), CFrame.new(centre + UP * (capBase + 0.5)), fadeTo(clamp01(math.max(out, 1 - appear)), law))
		local rk = window(t, igniteT + 0.35, igniteT + 1.3)
		put(flameRing, Vector3.new(20 + 26 * easeOut(rk, 2), 2.5, 20 + 26 * easeOut(rk, 2)), CFrame.new(centre + UP * math.max(3, fbY * 0.45)), fadeTo(clamp01(if rk <= 0 then 1 else rk ^ 1.5), law))
		put(burstFlash, Vector3.one * 24 * (0.6 + 0.6 * window(t, igniteT, igniteT + 0.08)), cameraFacing(centre + UP * 8), clamp01(window(t, igniteT + 0.05, igniteT + 0.18)))
		stamp(st, "mushroom", (capBase + 20 * capS) * (1 - out))
		stamp(st, "fireball", fbR * (1 - out))
		if t >= st.tailUntil then
			for _, h in { fireball, fireCore, stem, stemCore, sleeve, capFire, capSmoke, capRim, flameRing, burstFlash } do
				free(st, h)
			end
			return false
		end
		return true
	end)
	-- Pet: rear and press the dome down, then step back out, turn its back (yaw 180) and click the tail; turn back.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.5)
		local step = smooth(window(t, st.contactAt + 0.85, st.contactAt + 1.2))
		local turn = smooth(window(t, st.contactAt + 1.05, sparkT - 0.08)) * (1 - smooth(window(t, igniteT + 0.6, igniteT + 1.1)))
		local click = envelope(t, sparkT - 0.1, sparkT + 0.15, 0.06, 0.1)
		local back = 1 - smooth(window(t, igniteT + 0.6, igniteT + 1.1))
		motion.Body = CFrame.new(0, 0.2 * load - 0.15 * strike, 1.2 * step * back) * rot(14 * load - 8 * strike, 180 * turn, 0)
		poseAdd(motion, "Head", rot(18, 0, 0), load)
		poseAdd(motion, "Head", rot(-18, 0, 0), strike)
		poseAdd(motion, "Head", rot(-6, -20 * turn, 0), turn)
		poseAdd(motion, "TailBase", rot(-14, 0, 0), load)
		poseAdd(motion, "TailBase", rot(18, 0, 0), strike)
		poseAdd(motion, "TailArc", rot(-10, 0, 0), load)
		poseAdd(motion, "FanL", rot(6, 0, 30), load)
		poseAdd(motion, "FanR", rot(6, 0, -30), load)
		poseAdd(motion, "TailBase", rot(-20, 0, 0), click)
		poseAdd(motion, "TailArc", rot(-26, 0, 0), click)
		poseAdd(motion, "FanL", rot(-30, 0, -14), click)
		poseAdd(motion, "FanR", rot(-30, 0, 14), click)
		for _, s in { "L", "R" } do
			poseAdd(motion, "Fore" .. s, rot(26, 0, 0), load)
			poseAdd(motion, "Fore" .. s, rot(-10, 0, 0), strike)
			poseAdd(motion, "Hind" .. s, rot(-10 + 20 * math.sin(t * 14), 0, 0), step * (1 - step) * 4)
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S05.Recent = recent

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
			warn("[S05] " .. tostring(err))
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
			st = st or recent[payload.castId]
			if st then
				for _, target in payload.targets or {} do
					if target.phase == "detonate" and target.ground then
						st.sawIgnite = true
					end
				end
				local ok, err = pcall(onMark, if st.done then nil else st, payload)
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
S05.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for _, hz in hazes do
			dropHaze(hz)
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
		S05.Stats.poseMicros += us
		S05.Stats.poseFrames += 1
		S05.Stats.poseMaxMicros = math.max(S05.Stats.poseMaxMicros, us)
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
		if st.soft then
			local ok, err = pcall(Soft.Flush, st.soft, st.t)
			if not ok then
				noteError(err)
			end
		end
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
	if not S05.frozen then
		stepHazes(now)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S05.Start()
	if started then
		return
	end
	started = true
	S05.connections = {}
	RunService:BindToRenderStep("S05SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S05.stopped then
			return
		end
		S05.connections[#S05.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when it
	-- turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "EnergyImpact" }, { "Energy", "MuzzleFlare" }, { "Energy", "RingPulse" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" }, { "Impact", "BrickBurst" },
			{ "Impact", "SmokeLinger" }, { "Impact", "DustColumn" }, { "Impact", "ShockDome" } }
		if Species then
			for _, effect in { "VaporBillow", "FogRoll", "HazeIgnite", "MushroomRise" } do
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

function S05.Debug()
	local live = {}
	for id, st in casts do
		local partsN = 0
		for _ in st.meshes do
			partsN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			meshes = partsN, own = #(st.own or {}), flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	local hz = {}
	for id, h in hazes do
		table.insert(hz, { id = id, ball = h.ball, radius = h.radius, left = h.expires - serverNow(), at = h.position })
	end
	return { stats = stats, live = live, hazes = hz, species = Species ~= nil, poseStats = S05.Stats }
end

-- Studio capture helper: wait for the next S05 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S05.WaitFreeze(slot, field, offset, kind, timeout)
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
		S05.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S05.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S05.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S05.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S05.Thaw()
	S05.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

function S05.Stop()
	S05.stopped = true
	RunService:UnbindFromRenderStep("S05SpeciesLayers")
	for _, c in S05.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for _, hz in hazes do
		dropHaze(hz)
	end
end

function S05.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S05.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S05StudioBridge")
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

function S05.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S05.ResetStats()
	S05.Stats.poseMicros, S05.Stats.poseFrames, S05.Stats.poseMaxMicros = 0, 0, 0
	return true
end

function S05.GetStats()
	return S05.Stats
end

S05.Moves = Moves
S05._hazeState = hazeState

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S05StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S05StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S05[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S05.Start()

return S05
