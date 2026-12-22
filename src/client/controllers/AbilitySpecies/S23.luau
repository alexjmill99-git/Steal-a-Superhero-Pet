--!nonstrict
-- S23 Cloudseed species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-s23-1202).
--
-- Kit: Shared.Pets.AbilityKits.S23 (roster-4 "S23 Cloudseed": plant growth, spotted salamander, Tier 2, Heavy, leaf
-- green and bloom pink). This module draws what is specific to the species on top of the Cast Director's shared
-- spectacle stack: the hero shapes (the module's own parts, sphere-meshed blossoms, brick vine segments, and VfxMeshPool
-- spikes), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S23CloudseedNiagara), the Q's season grade (one per client, restored exactly), the hook's garden (every
-- sprout the `sprout` op plants, drawn growing for its 6 s life, outliving the cast that planted it) and the cast
-- performance of the pet body (CloudseedRig, the skinned body-plan rig of rebuild b0x, on the S13 bone seam; the atlas
-- body as the fallback). The avatar's body belongs to the universal cast clip; on a manual cast S23 throws pods and the
-- Q seed from the avatar's hand (the PetController "Hand" socket point) and never poses an avatar joint.
--
-- Template: S13 Haildrum (skinned body-plan seam) through the batch 4 S24 Starglide plumbing (gating, CastFX
-- subscription, cast clock, pools, the probe-plan law 11 fade (G16), layer log, Studio entry points, cleanup at End),
-- with L08's Reduced fix: the local player's ReducedEffects wins at acceptance.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S23" (and the S23 sprout pulses). Every other cast is ignored.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at and sweeps,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on
-- the cast clock only (G19). The garden runs on server time (its sprouts live past their cast).
-- Ownership in motion: pods and the Q seed leave the pet's mouth (CastOrigin bone) or the avatar's hand at release and
-- fly to their server landing points; every flower, vine, spear, thorn, the nursery cloud and the tree sit at their
-- server positions.
--
-- Performance channels (batch 2 rule): every pose is keyed by anatomical channel through CHANNELS / BONE_MAP, so a
-- rebuilt rig is a map edit. The profile's interim cast poses (keyed by the legacy row ids, which the kit keeps) still
-- stack under these on the driven bones (G13; measured in the Studio phase).
--
-- Studio test entry: S23.Debug(), S23.WaitFreeze(...), S23.Bench(n, frames), S23.Stats, S23.Garden() (gate tool conventions).


local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S23 = {}

local KIT_ID = "S23"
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
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local Soft = optional(controllers, "AbilitySoftVolume")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
-- The species bakes (Shared.Vfx.S23CloudseedNiagara, generated from the bake manifest) are registered as
-- AbilityLibrary.Cloudseed at module start (the S12 pattern); absent until the bake lands, so species bursts skip.
local SPECIES_LIB = "Cloudseed"
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S23CloudseedNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[SPECIES_LIB] = lib[SPECIES_LIB] or entries
			Species = entries
		end
	end
end

local Lighting = game:GetService("Lighting")
-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 247, 250) -- white-hot blossom light
local PINK = Color3.fromRGB(255, 150, 190) -- bloom pink (kit saturated)
-- Neon clips a light pink to white, so glowing pink bodies use this deeper value; solid blossoms are SmoothPlastic.
local PINK_NEON = Color3.fromRGB(236, 84, 140)
local BLOSSOM = Color3.fromRGB(255, 168, 200) -- cherry blossom (SmoothPlastic bodies: petals, crown, curtains)
local ROSE = Color3.fromRGB(214, 96, 140) -- the shaded side of a blossom, petal outsides
local LEAF = Color3.fromRGB(92, 196, 70) -- leaf green (kit complement): vines, stems, spears, leaves
local LEAF_DEEP = Color3.fromRGB(52, 128, 44) -- the shaded side of a vine or leaf
local LEAF_NEON = Color3.fromRGB(70, 200, 40) -- lit green edges
local UMBER = Color3.fromRGB(62, 40, 28) -- bark umber (kit dark): trunk, roots, thorns, soil haze
local BARK = Color3.fromRGB(92, 72, 56) -- gate 2: (96, 64, 42) read red-brown under the Studio sun -- bark mid (the trunk's lit faces)
local FLUFF = Color3.fromRGB(250, 238, 244) -- seed fluff (opaque tufts)
local GOLD = Color3.fromRGB(232, 160, 40) -- autumn (Q phase 3 only)
local AUTUMN = Color3.fromRGB(196, 90, 30)
local TINT = { emissive = PINK, core = CORE, dark = UMBER }
local TINT_LEAF = { emissive = LEAF, core = CORE, dark = UMBER }
local TINT_FLUFF = { emissive = FLUFF, core = CORE, dark = UMBER }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = UMBER }
local TINT_SOIL = { emissive = BARK, core = CORE, dark = UMBER }

-- ── Performance channels → atlas groups (fallback) and CloudseedRig bones (a rebuilt rig is a map edit) ──
local CHANNELS = {
	spine = "Body",
	head = "Head",
	jaw = "Jaw",
	foreL = "LegFL",
	foreR = "LegFR",
	hindL = "LegBL",
	hindR = "LegBR",
	tail = "Tail",
}
S23.CHANNELS = CHANNELS
local GROUP_CHANNEL = {} -- atlas group name -> channel
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end
-- CloudseedRig (skinned body-plan rig, kind sprawler, 26 bones). Each channel: { { bone, weight } }. Every bone below
-- is in profile.drives, so each delta multiplies onto BodyPlanPose's pose (nothing is written absolutely). Lift
-- (motion.lift) rides the spine channel as a translation on Body. Model axes: -Z forward (the snout), +X right;
-- positive pitch lifts the front of a bone (head up, foot forward), positive yaw turns it left.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	chest = { { "Chest", 1 } },
	head = { { "Head", 1 } },
	jaw = { { "Jaw", 1 } },
	gillL = { { "GillL", 1 } },
	gillR = { { "GillR", 1 } },
	foreL = { { "FrontL", 0.7 }, { "FrontLowerL", 0.3 } },
	foreR = { { "FrontR", 0.7 }, { "FrontLowerR", 0.3 } },
	hindL = { { "HindL", 1 } },
	hindR = { { "HindR", 1 } },
	tail = { { "Tail1", 0.4 }, { "Tail2", 0.3 }, { "Tail3", 0.2 }, { "Tail4", 0.1 } },
}
S23.BONE_MAP = BONE_MAP

local casts = {} -- castId -> state
local linger = setmetatable({}, { __mode = "k" }) -- pet model -> { lift, at } (a lift eases out after a cast)
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, law11Faded = 0, sprouts = 0, sproutPulses = 0 }
S23.Stats = stats

local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S23/audio-cues.md lists the cues) ───────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S23.SetAudioHook(fn)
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
	-- Batch 4 template fix (L08): the Director answered "Full" at acceptance for a Reduced Effects player, so the
	-- local player's ReducedEffects attribute wins; the Director's answer is used otherwise.
	if player and player:GetAttribute("ReducedEffects") == true then
		st.quality = "Reduced"
		return "Reduced"
	end
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		st.quality = "Reduced"
		return "Reduced"
	end
	return st.quality or "Full"
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

local function cameraDistance(position)
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - position).Magnitude else 100
end

-- Opacity for a large set-piece part near the follow camera: fully shown beyond `far` studs (flat distance), gone
-- inside `near`, so nothing opaque walls off the camera-to-caster line (law 8, the S13 R precedent).
local function cameraClear(position, near, far)
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	local d = flat(camera.CFrame.Position - position).Magnitude
	return clamp01((d - (near or 10)) / math.max(1, (far or 24) - (near or 10)))
end

-- ── Per-layer stage log (acceptance step 3) ─────────────────────────────────────────────────────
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

-- ── Law 11 (warnings win) ───────────────────────────────────────────────────────────────────────
local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- Per-part pass (S13, batch 1): each pooled mesh whose bottom lies below floor + 4 and whose centre is inside a live
-- warning keeps at most the warning opacity. The element sets its unfaded value each frame; a part its element left
-- alone gets that value back first. The column is tested at no lower than the floor (B7).
local LAW11_LOW = 4
local CollectionService = game:GetService("CollectionService")
local liveWarnings = {} -- refreshed once per frame, before the law 11 pass
local liveWarningFloor = nil

local function refreshWarnings()
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	liveWarningFloor = nil
	local first = liveWarnings[1]
	if first then
		local o = first:GetAttribute("WarningOrigin")
		liveWarningFloor = if typeof(o) == "Vector3" then o.Y else first.Position.Y
	end
end

-- Plan containment exactly as the gate's burial probe tests it (WarningShape, WarningOrigin, WarningDirection,
-- WarningLength, WarningWidth, WarningRadius, WarningInner).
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

-- 0.35 when the part's centre lies inside any live warning in plan and its bottom (centre minus half the unrotated
-- Size.Y) is under that warning floor + 4; else 1. Merged-copy crowd (lead, 1 Dec): BeamCylinder columns and RingTorus
-- rings stayed opaque for up to 7 samples where WarningFactor's height window disagreed with the probe.
local function probeFactor(part)
	if not liveWarningFloor then
		return 1
	end
	if part.Position.Y - part.Size.Y * 0.5 >= liveWarningFloor + LAW11_LOW then
		return 1
	end
	local pos = part.Position
	for _, w in liveWarnings do
		if w.Parent and insideWarningPlan(w, pos) then
			return 0.35
		end
	end
	return 1
end

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	-- Plan-only, like the gate's burial probe (centre inside the warning in plan): the column is tested just over the
	-- cast floor and 3 studs up, whatever the part's own height (rig gates 7-8: tall slanted BeamCylinder columns whose
	-- centres sat high in the air stayed opaque, because WarningFactor ignores points over 40 or 3 under its floor).
	local y = floorY or p.Y
	return math.min(warningOpacity(Vector3.new(p.X, y + 0.5, p.Z), true), warningOpacity(Vector3.new(p.X, y + 3, p.Z), true))
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		-- Centre and the four plan corners (S35's corner sampling): a slab straddling a warning edge fades as soon as
		-- any of it is inside (rig gate 6: E trench plates sat opaque on a warning edge for 4 samples).
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z) } do
				f = math.min(f, law11Factor(cf * c, floorY))
				if f < 1 then
					break
				end
			end
		end
	end
	f = math.min(f, probeFactor(part))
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

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 120 -- leak guard only; casts end on the cast clock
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

local function show(h, cframe, size, transparency)
	if not h then
		return
	end
	if size then
		h:SetSize(size)
	end
	h:PivotTo(cframe)
	h:SetTransparency(transparency or 0)
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	if library == SPECIES_LIB and not Species then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h and opts.loopFor then
		table.insert(st.flips, h)
	end
	return h
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S23BeamAnchors"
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

local function beam(st, library, effect, a0, a1, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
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

-- ── Studio bench parent (S23 has no held prop) ─────────────────────────────────────────────────
local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S23Bench"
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

-- CloudseedRig's sockets are bones (no Attachments): the posed world frame of a named bone, else nil.
local function boneFrame(model, name)
	local bone = model and model:FindFirstChild(name, true)
	if bone and bone:IsA("Bone") then
		return bone.TransformedWorldCFrame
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

local function petModel(st)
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
		return model and model.Parent and model:GetPivot()
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local function castOrigin(st, name)
	if st.kind == "pet" then
		local model = petModel(st)
		local frame = boneFrame(model, name or "CastOrigin")
		if frame then
			return frame.Position
		end
		local socket = findAttachment(model, name or "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
	end
	local root = casterRoot(st)
	return root and root.Position
end

-- The avatar's casting hand: the same point as PetController.GetSocket(userId, "Hand") (below the right hand's centre).
local function handPoint(st)
	local _, hand = avatarParts(st.userId)
	if hand then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)).Position
	end
	local root = casterRoot(st)
	return root and (root * CFrame.new(1, 0.5, -1)).Position
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S23BeamAnchors", "S23Own", "S23Garden" } do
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

-- ── Own parts (ribbon, ray blades, rim wall, nebula): plain anchored parts in one folder, freed at End ──
local ownFolder
local function ownParent()
	if not ownFolder or not ownFolder.Parent then
		ownFolder = Instance.new("Folder")
		ownFolder.Name = "S23Own"
		ownFolder.Parent = Workspace
	end
	return ownFolder
end

local function ownPart(st, shape, color, material, size, transparency)
	local p
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		p.Shape = shape or Enum.PartType.Block
	end
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Size = size or Vector3.one
	p.Transparency = transparency or 1
	p.CFrame = CFrame.new(0, -4096, 0)
	p.Parent = ownParent()
	st.own = st.own or {}
	st.ownRec = st.ownRec or {}
	local rec = { part = p, base = p.Transparency }
	table.insert(st.own, rec)
	st.ownRec[p] = rec
	return p
end

-- Law 11 for own parts: the element writes each part's unfaded transparency into rec.base; this pass fades it.
local function law11Own(st)
	local floorY = st.floorY or 0
	for _, rec in st.own or {} do
		local p = rec.part
		if p.Parent then
			local base = rec.base
			local f = 1
			if base < 1 then
				if bottomOf(p) < floorY + LAW11_LOW then
					f = law11Factor(p.Position, floorY)
				end
				f = math.min(f, probeFactor(p))
			end
			local want = if f < 1 then fadeTo(base, f) else base
			if f < 1 then
				stats.law11Faded += 1
			end
			if p.Transparency ~= want then
				p.Transparency = want
			end
		end
	end
end

-- Set an own part's frame, size and (unfaded) transparency; the law 11 pass applies the fade after the layers run.
-- G02 retrofit: a kit-mesh or smoke stand-in for an own part (filled in below, after the pool helpers).
local Standin = {}

local function place(st, p, cframe, size, transparency)
	if not p then
		return
	end
	if getmetatable(p) == Standin then
		p:Put(cframe, size, transparency)
		return
	end
	if size and p.Size ~= size then
		p.Size = size
	end
	p.CFrame = cframe
	local rec = st.ownRec and st.ownRec[p]
	if rec then
		rec.base = transparency
	end
end

-- ── Cast performance: the AtlasPetRig raptor (S50's re-pose at Character + 2) ─────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- and adds the species performance: every articulation group turns about its own pivot, children follow, and a root
-- motion lifts the whole body. Model axes: -Z forward, +X right. Positive pitch raises the front of a group (nose up,
-- foot forward); positive yaw turns it left; for the wings, WingL rises with negative roll and WingR with positive roll,
-- and a wing folds back with +yaw (L) / -yaw (R).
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3, lift = number, [group] = CFrame }
local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	local root = motion.root or CFrame.identity
	if motion.lift and motion.lift ~= 0 then
		root = CFrame.new(0, motion.lift, 0) * root
	end
	if root ~= CFrame.identity then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * root * p:Inverse() * modelFrame:Inverse()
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

-- ── Cast performance: the skinned CloudseedRig (S13's seam on HaildrumRig) ───────────────────────────
-- Same model-pivot basis as PetController's setBone, so the model-space deltas (beak along -Z) compose onto whatever
-- BodyPlanPose wrote this frame.
local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")
local boneRigs = setmetatable({}, { __mode = "k" })

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function boneRigOf(model)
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
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		profile = BodyPlanPose.Get(species)
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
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

local function reposeBones(rig, motion)
	local seen = {}
	for channel, entries in rig.map do
		local d = motion[channel]
		if channel == "spine" and motion.lift and motion.lift ~= 0 then
			d = CFrame.new(0, motion.lift, 0) * (d or CFrame.identity)
		end
		if d then
			for _, entry in entries do
				local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
				if delta.Position.Magnitude > 0 then
					delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
				end
				local local_ = entry.inv * delta * entry.basis
				if entry.driven then
					entry.bone.Transform = entry.bone.Transform * local_
				else
					entry.bone.Transform = local_
					rig.touched[entry.bone] = true
					seen[entry.bone] = true
				end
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

-- One entry for both seams: a skinned body-plan rig (bones, no Articulation) or the atlas body.
local function posePet(model, motion)
	if not model:FindFirstChild("Articulation") and model:FindFirstChildWhichIsA("Bone", true) then
		local rig = boneRigOf(model)
		if rig then
			reposeBones(rig, motion)
		end
		return
	end
	applyPose(model, motion)
end

-- Channel pose accumulator: pose(motion, "wingL", cframe, weight).
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

local function addLift(motion, value)
	motion.lift = math.max(motion.lift or 0, value)
end

-- Wing beat: both wings rise and fall together (rate in beats per second, amplitude in degrees).
local function wingBeat(motion, t, rate, amp, w)
	local a = math.sin(t * rate * 2 * math.pi) * amp
	pose(motion, "wingL", rot(0, 0, -a), w)
	pose(motion, "wingR", rot(0, 0, a), w)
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
		hook = kit.hook,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	if typeof(st.aim) == "Vector3" and typeof(st.origin) == "Vector3" and flat(st.aim - st.origin).Magnitude > 1 then
		st.direction = unitFlat(st.aim - st.origin, st.direction)
	end
	st.floorY = floorBelow(st.origin or Vector3.zero).Y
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
	for _, prop in st.props or {} do
		prop:Destroy()
	end
	for _, rec in st.own or {} do
		rec.part:Destroy()
	end
	st.own, st.ownRec = nil, nil
	if st.soft then
		pcall(Soft.End, st.soft)
		st.soft = false
	end
	if st.kind == "pet" and st.model and (st.liftNow or 0) > 0.05 then
		linger[st.model] = { lift = st.liftNow, at = serverNow() }
	end
	casts[st.castId] = nil
end

-- The cast's floor under a point (cached floor height; per-frame layers never raycast).
local function onFloor(st, p)
	return Vector3.new(p.X, st.floorY or p.Y, p.Z)
end

local function footOrigin(st)
	local fp = st.footprint or {}
	if typeof(fp.origin) == "Vector3" then
		return fp.origin
	end
	if fp.parts and fp.parts[1] and typeof(fp.parts[1].origin) == "Vector3" then
		return fp.parts[1].origin
	end
	return st.origin or Vector3.zero
end


-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A palette shock band on the floor (ShockDisc: a band with a toothed rim, never a filled disc) that expands from r0 to
-- r1 between t0 and t1 and fades; a palette colour over an umber outline (no bright floor discs).
local function floorRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = color or ROSE, outline = true, outlineColor = UMBER,
		size = Vector3.new(2 * r0, 0.5, 2 * r0) })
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
		stamp(st, "floorRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.5 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.12))
		h:SetTransparency(math.clamp(0.1 + k ^ 1.5, 0, 1))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

local function addRing(st, center, r0, r1, t0, t1, color)
	addLayer(st, floorRing(st, center, r0, r1, t0, t1, color))
end

-- Footprint part i of a MULTI (or the footprint itself) and its server times.
local function fpPart(st, i)
	local fp = st.footprint or {}
	if fp.parts then
		return fp.parts[i] or fp.parts[1] or fp
	end
	return fp
end

local function partTimes(st, i)
	local p = st.parts[i] or st.parts[1]
	if p then
		return p.at or st.contactAt, p.endsAt or p.at or st.contactAt
	end
	return st.contactAt, st.contactAt
end

-- An upright crescent (CrescentThick stood on its chord, bulge up) whose crest stands `height` over `base` and whose
-- chord runs along `tangent`. The crest sits 1.607 x Size.Z over the pivot (curvature centre), so Z = height / 1.607.
local function showArch(h, base, tangent, chord, height, transparency, thick)
	if not h then
		return
	end
	local x = unitFlat(tangent)
	local frame = CFrame.fromMatrix(base, x, UP) * rot(90, 0, 0)
	show(h, frame, Vector3.new(chord, thick or (0.07 * chord * 0.7), height / 1.607), transparency)
end

-- ── S23 geometry helpers ─────────────────────────────────────────────────────────────────────────
-- Studio gate 1: the mesh pool only hands out energy materials, so a SmoothPlastic request came back Neon (R's spears
-- and F's thorns read as glowing lime). Acquire at the default and set the part back to SmoothPlastic, as S51 and S52
-- do (the pool resets the material on its next acquire).
local poolMesh = mesh
local function mesh(st, name, opts, poolId)
	local plastic = opts and opts.material == Enum.Material.SmoothPlastic
	if plastic then
		opts.material = nil
	end
	local h = poolMesh(st, name, opts, poolId)
	if h and plastic then
		pcall(function()
			h.Part.Material = Enum.Material.SmoothPlastic
		end)
	end
	return h
end

local HIDDEN = CFrame.new(0, -4096, 0)

-- An ellipsoid own part (a Block with a Sphere SpecialMesh fits its Size on every axis): petals, blossoms, tufts, knots.
local function ownBlob(st, color, material, transparency)
	local p = ownPart(st, Enum.PartType.Block, color, material or Enum.Material.SmoothPlastic, Vector3.one, transparency or 1)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

-- ── G02 soft-hero retrofit: kit meshes and smoke in place of own parts ───────────────────────────────────────────
-- A stand-in takes the part's place in place/hideOwn and .Color, so the move still poses its old box: `fit` maps
-- that box onto the kit mesh. Pooled meshes take law 11 from the cast's mesh pass; smoke takes the warning callback.
Standin.__index = function(self, k)
	if k == "Color" then
		return rawget(self, "colour")
	end
	return Standin[k]
end
Standin.__newindex = function(self, k, v)
	if k == "Color" then
		self:SetColour(v)
	else
		rawset(self, k, v)
	end
end

-- Box fits: (cframe of the old part's centre, its size) -> (pivot cframe, mesh size).
local FIT = {}
function FIT.ball(cf, size)
	return cf, size
end
-- Petal, root at the bottom of the box, width X, length Y; the cupped face toward +Z (the axis of S23's fans).
function FIT.petal(cf, size)
	return cf * CFrame.new(0, -size.Y * 0.5, 0) * CFrame.Angles(0, math.pi, 0), Vector3.new(size.X, size.Y, math.max(size.Z, size.X * 0.4))
end
-- A flat falling petal (thin in Y): length Z.
function FIT.flatPetal(cf, size)
	return cf * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, -size.Z * 0.5, 0), Vector3.new(size.X, size.Z, math.max(size.Y, size.X * 0.4))
end
-- The jaw's lobes: width Z, thin in X, the cupped face toward -side X (the other lobe).
local function jawFit(side)
	return function(cf, size)
		return cf * CFrame.new(0, -size.Y * 0.5, 0) * CFrame.Angles(0, side * math.pi / 2, 0),
			Vector3.new(size.Z, size.Y, math.max(size.X, size.Z * 0.4))
	end
end
-- SpikeSingle along the box's longest axis, base at its -axis end (dir -1: base at the +axis end).
local function spikeFit(dir)
	dir = dir or 1
	return function(cf, size)
		local x, y, z = size.X, size.Y, size.Z
		if x >= y and x >= z then
			return cf * CFrame.new(-dir * x * 0.5, 0, 0) * CFrame.Angles(0, 0, -dir * math.pi / 2), Vector3.new(math.max(y, z), x, math.max(y, z))
		elseif z >= y then
			return cf * CFrame.new(0, 0, -dir * z * 0.5) * CFrame.Angles(dir * math.pi / 2, 0, 0), Vector3.new(math.max(x, y), z, math.max(x, y))
		end
		return cf * CFrame.new(0, -dir * y * 0.5, 0) * CFrame.Angles(if dir < 0 then math.pi else 0, 0, 0), Vector3.new(math.max(x, z), y, math.max(x, z))
	end
end
FIT.spike = spikeFit(1)

-- A pooled kit mesh posed through its fit; nil when the pool refuses (the caller keeps its own part).
local function kit(st, name, color, material, fit, opts)
	opts = opts or {}
	local h = mesh(st, name, { material = material or Enum.Material.SmoothPlastic, color = color, outline = opts.outline == true,
		outlineColor = opts.outlineColor, transparency = 1, size = Vector3.one, cframe = CFrame.new(0, -4096, 0) })
	if not h then
		return nil
	end
	return setmetatable({ kind = "kit", h = h, fit = fit or FIT.ball, colour = color }, Standin)
end

local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				hotTint = Color3.fromRGB(255, 232, 244), -- G02 (S29 lesson): white fluff glows on the glow sheet, never a lifted grey
				warning = function(pos)
					return warningOpacity(pos)
				end, onError = noteError })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

-- Smoke lobes over the old part's footprint: n lobes round its centre (o.spread of its width), one radius each.
local function smoke(st, color, o)
	o = o or {}
	local field = softField(st)
	if not field then
		return nil
	end
	local lobes = {}
	for i = 1, o.n or 1 do
		lobes[i] = Soft.Lobe(field, color, o.hot == true, o.body, o.style, o.group)
	end
	if o.style and not o.body then
		pcall(Soft.Reserve, field, color, o.style.cell or 4, o.style, o.hot == true)
	end
	return setmetatable({ kind = "smoke", lobes = lobes, colour = color, o = o }, Standin)
end

function Standin:Put(cf, size, tr)
	size = size or rawget(self, "size") or Vector3.one
	rawset(self, "size", size)
	if self.kind == "smoke" then
		if not cf or tr >= 0.99 or cf.Position.Y < -1000 then
			return -- not placed this frame: the lobes stop emitting
		end
		local o = self.o
		local alpha = math.clamp((1 - tr) * (o.alphaK or 1), 0, 1)
		local n = #self.lobes
		local wide = math.max(size.X, size.Z)
		local r = if n > 1 then math.max(0.6, math.min(size.Y * 0.7, wide / (n * 0.8))) else math.max(0.5, (size.X + size.Y + size.Z) / 6)
		r *= o.rK or 1
		local pos = cf.Position
		for i, tok in self.lobes do
			local off = if n > 1 then wide * (o.spread or 0.32) else 0
			local az = (i - 1) / n * 2 * math.pi + (o.az or 0)
			Soft.Place(tok, pos + cf:VectorToWorldSpace(Vector3.new(math.cos(az) * off, 0, math.sin(az) * off)), r, alpha)
		end
		return
	end
	local h = self.h
	if not cf or tr >= 0.995 or cf.Position.Y < -1000 then
		h:SetTransparency(1)
		return
	end
	local pcf, psize = self.fit(cf, size)
	h:SetSize(psize)
	h:PivotTo(pcf)
	h:SetTransparency(tr)
end

-- A colour change: kit meshes recolour at once; smoke changes its lobes' colour only on a clear step (each colour is
-- an emitter), so a lerp through autumn costs two or three emitters, not one per frame.
function Standin:SetColour(v)
	if self.kind == "kit" then
		rawset(self, "colour", v)
		pcall(function()
			self.h.Part.Color = v
		end)
		return
	end
	local c = rawget(self, "colour")
	if math.abs(c.R - v.R) + math.abs(c.G - v.G) + math.abs(c.B - v.B) > 0.22 then
		rawset(self, "colour", v)
		for _, tok in self.lobes do
			tok.colour = v
		end
	end
end

local function blob(st, color, material, transparency)
	return kit(st, "SphereShell", color, material, FIT.ball) or ownBlob(st, color, material, transparency)
end
-- Kit mesh with its own fit, or the old ellipsoid part.
local function kitBlob(st, name, color, material, fit)
	return kit(st, name, color, material, fit) or ownBlob(st, color, material, 1)
end
local function kitBlock(st, name, color, material, fit)
	return kit(st, name, color, material, fit) or ownPart(st, Enum.PartType.Block, color, material, Vector3.one, 1)
end
-- Smoke, or the kit ball, or the old ellipsoid part.
local function smokeBlob(st, color, o)
	return smoke(st, color, o) or blob(st, color, Enum.Material.SmoothPlastic, 1)
end

local function hideOwn(st, p)
	if p then
		place(st, p, HIDDEN, nil, 1)
	end
end

-- A frame on the segment a -> b (look along it); upHint keeps a near-vertical segment from flipping.
local function segFrame(a, b, upHint)
	local along = b - a
	local len = along.Magnitude
	if len < 1e-3 then
		return CFrame.new(a), 0
	end
	local u = along / len
	local up = if math.abs(u:Dot(UP)) > 0.95 then (upHint or -Vector3.zAxis) else UP
	return CFrame.lookAt((a + b) * 0.5, b, up), len
end

local function outBack(x, s)
	x = clamp01(x)
	s = s or 1.7
	local y = x - 1
	return 1 + (s + 1) * y * y * y + s * y * y
end

local function lerpColor(a, b, k)
	return a:Lerp(b, clamp01(k))
end

-- The seed's source: the pet's mouth (CastOrigin bone) or the avatar's casting hand.
local function sourcePoint(st)
	if st.kind == "pet" then
		return castOrigin(st, "CastOrigin") or ((st.origin or Vector3.zero) + UP * 2)
	end
	return handPoint(st) or ((st.origin or Vector3.zero) + UP * 3)
end

-- True when p would sit between the follow camera and the caster (or within 6 studs of the caster): opaque cast art
-- skips those places (law 8; the S13 R precedent).
local function blocksCamera(st, p, pad)
	local camera = Workspace.CurrentCamera
	local root = casterRoot(st)
	local b = if root then root.Position else st.origin
	if not b then
		return false
	end
	if flat(p - b).Magnitude < 6 then
		return true
	end
	if not camera then
		return false
	end
	local a = camera.CFrame.Position
	local ab = b - a
	local k = clamp01((p - a):Dot(ab) / math.max(1e-3, ab:Dot(ab)))
	local closest = a + ab * k
	return flat(p - closest).Magnitude < (pad or 6) and k < 1
end

-- The sprout plan of this cast (abilityKit.hook.sprout.plants), filtered to one part.
local function sproutPoints(st, partIndex)
	local hook = st.hook and st.hook.sprout
	local list = {}
	if type(hook) == "table" and type(hook.plants) == "table" then
		for _, plant in hook.plants do
			if (partIndex == nil or plant.part == partIndex) and typeof(plant.position) == "Vector3" then
				table.insert(list, plant.position)
			end
		end
	end
	return list
end

-- ── The pod (M1) and the seed (Q): thrown from the source at `t0`, landing at `to` at `t1` on a lob ───────────
-- kind "pod": a leaf-green seed pod with a pink Neon tip and an umber cap. kind "seed": a white-hot glowing seed in a
-- pink halo. Held at the source over the last `holdFor` s of the wind-up. A seed-fluff trail follows it.
local function addSeed(st, kind, to, t0, t1, apex, scale)
	scale = scale or 1
	local isSeed = kind == "seed"
	local body = blob(st, if isSeed then CORE else LEAF, if isSeed then Enum.Material.Neon else Enum.Material.SmoothPlastic, 1)
	local tip = blob(st, PINK_NEON, Enum.Material.Neon, 1)
	local cap = blob(st, UMBER, Enum.Material.SmoothPlastic, 1)
	local size = if isSeed then Vector3.new(1.4, 1.4, 1.8) * scale else Vector3.new(1.2, 1.2, 2.0) * scale
	local from = nil
	local current = nil
	local trail = nil
	local holdFor = if isSeed then 0.9 else 0.18
	addLayer(st, function(t)
		if t < t0 then
			local k = window(t, t0 - holdFor, t0)
			local src = sourcePoint(st)
			if k <= 0 or not src then
				hideOwn(st, body)
				hideOwn(st, tip)
				hideOwn(st, cap)
				return true
			end
			from = src
			local frame = CFrame.lookAlong(src + st.direction * 0.4, st.direction)
			local grow = easeOut(k, 2)
			place(st, body, frame, size * grow, 0)
			if isSeed then
				local pulse = 0.75 + 0.25 * math.sin(t * 18)
				place(st, tip, frame, size * (1.8 * grow * pulse), 0.45)
				hideOwn(st, cap)
			else
				place(st, tip, frame * CFrame.new(0, 0, -size.Z * 0.42 * grow), size * 0.45 * grow, 0)
				place(st, cap, frame * CFrame.new(0, 0, size.Z * 0.42 * grow), size * Vector3.new(0.7, 0.7, 0.3) * grow, 0)
			end
			stamp(st, kind .. "Held", grow)
			return true
		end
		from = from or sourcePoint(st) or to
		local k = window(t, t0, t1)
		if k >= 1 then
			hideOwn(st, body)
			hideOwn(st, tip)
			hideOwn(st, cap)
			if trail then
				stopFlip(trail)
				trail = nil
			end
			return false
		end
		local p = from:Lerp(to, k) + UP * (apex * 4 * k * (1 - k))
		local vel = (to - from) + UP * (apex * 4 * (1 - 2 * k))
		current = p
		local frame = CFrame.lookAlong(p, if vel.Magnitude > 1e-3 then vel.Unit else st.direction) * rot(0, 0, t * 540)
		place(st, body, frame, size, 0)
		if isSeed then
			place(st, tip, frame, size * (1.9 + 0.3 * math.sin(t * 24)), 0.45)
			hideOwn(st, cap)
		else
			place(st, tip, frame * CFrame.new(0, 0, -size.Z * 0.42), size * 0.45, 0)
			place(st, cap, frame * CFrame.new(0, 0, size.Z * 0.42), size * Vector3.new(0.7, 0.7, 0.3), 0)
		end
		stamp(st, kind, 1)
		if not trail and Species then
			trail = burst(st, SPECIES_LIB, "SeedFluff", { at = function()
				return CFrame.new(current or to)
			end, size = (if isSeed then 9 else 5) * scale, loopFor = math.max(0.1, t1 - t), color = if isSeed then TINT else TINT_FLUFF })
		end
		return true
	end)
end

-- A rosette of flat leaves on the floor round `c`, unfolding out to `r` between t0 and t1 and folding back over the
-- tail (the M1 disc's footprint picture; leaf green with deep shade, never a bright disc).
local function addRosette(st, c, r, t0, t1, count, color)
	local leaves = {}
	for i = 1, count do
		leaves[i] = { part = ownBlob(st, if i % 2 == 0 then LEAF_DEEP else (color or LEAF), Enum.Material.SmoothPlastic, 1), a = (i - 1) / count * 2 * math.pi + hash(i * 3.1) * 0.3 }
	end
	addLayer(st, function(t)
		if t < t0 then
			return true
		end
		local open = easeOut(window(t, t0, t1), 2.4)
		local fold = smooth(window(t, st.tailUntil - 0.3, st.tailUntil))
		local k = open * (1 - fold)
		for _, leaf in leaves do
			local dir = Vector3.new(math.cos(leaf.a), 0, math.sin(leaf.a))
			local len = r * 0.62 * k
			local centre = c + dir * (r * 0.38 + len * 0.5 - r * 0.3) + UP * 0.25
			if k < 0.02 then
				hideOwn(st, leaf.part)
			else
				place(st, leaf.part, CFrame.lookAlong(centre, dir) * rot(-4, 0, 0), Vector3.new(r * 0.26 * k, 0.45, len), 0)
			end
		end
		stamp(st, "rosette", k * r)
		return t < st.tailUntil
	end)
end

-- ── The hook's garden: every sprout of the `sprout` op, drawn growing for its life (module level) ─────────────────
-- A sprout record comes from a CastPulse beat = "sprout" (planting list): a leaf-green stem with two leaves and a pink
-- bud that opens as it grows (height 2.5 -> 9, the bud's glow 0.3 -> 1.0: bigger plants hit harder), and a flat leaf
-- rosette out to 0.9 of its disc (the footprint picture). A tick that hits (CastPulse with fieldId and growth) snaps
-- the bud with a small petal burst. Own parts, faded through WarningFactor, gone at expiresAt.
local garden = {}
local gardenCount = 0
local GARDEN_MAX = 40 -- client safety net; the server keeps 30 per caster (Ops/sprout MAX_LIVE)
local gardenFolder

local function gardenPart(color, material, ball)
	if not gardenFolder or not gardenFolder.Parent then
		gardenFolder = Instance.new("Folder")
		gardenFolder.Name = "S23Garden"
		gardenFolder.Parent = Workspace
	end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Color, p.Material, p.Transparency = color, material or Enum.Material.SmoothPlastic, 1
	p.Size = Vector3.one
	p.CFrame = HIDDEN
	if ball then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	p.Parent = gardenFolder
	return p
end

-- G02: the sprout's stem (SpikeSingle), leaves (Petal), bud and glow (SphereShell) are pooled kit meshes under the
-- sprout's own cast id; this proxy keeps stepGarden's .Size/.CFrame writes and applies the fit with the fade.
local GardenProxy = {}
GardenProxy.__index = function(self, k)
	if k == "Position" then
		return rawget(self, "cf").Position
	elseif k == "Size" then
		return rawget(self, "size")
	elseif k == "CFrame" then
		return rawget(self, "cf")
	end
	return GardenProxy[k]
end
GardenProxy.__newindex = function(self, k, v)
	if k == "Size" then
		rawset(self, "size", v)
	elseif k == "CFrame" then
		rawset(self, "cf", v)
	elseif k == "Transparency" then
		self:Apply(v)
	end
end
function GardenProxy:Apply(tr)
	local h = rawget(self, "h")
	if tr >= 0.995 then
		h:SetTransparency(1)
		return
	end
	local cf, size = rawget(self, "fit")(rawget(self, "cf"), rawget(self, "size"))
	h:SetSize(size)
	h:PivotTo(cf)
	h:SetTransparency(tr)
end
-- A leaf box along X (thin in Y): Petal rooted at its -X end, width along Z, cupped face up.
local function gardenLeafFit(cf, size)
	return cf * CFrame.new(-size.X * 0.5, 0, 0) * CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(0, -1, 0)),
		Vector3.new(size.Z, size.X, math.max(size.Y, size.Z * 0.4))
end
local function gardenStemFit(cf, size)
	return cf * CFrame.new(0, -size.Y * 0.5, 0), Vector3.new(math.max(size.X, size.Z) * 1.6, size.Y * 1.15, math.max(size.X, size.Z) * 1.6)
end

local function gardenMesh(rec, name, color, material, fit)
	if not Pool then
		return nil
	end
	local plastic = material == Enum.Material.SmoothPlastic
	local ok, h = pcall(Pool.Acquire, name, { castId = "S23Garden:" .. tostring(rec.id), quality = if rec.reduced then "Reduced" else "Full",
		lifetime = 30, color = color, material = if plastic then nil else material, outline = false, transparency = 1,
		size = Vector3.one, cframe = HIDDEN })
	if not ok or not h then
		return nil
	end
	if plastic then
		pcall(function()
			h.Part.Material = Enum.Material.SmoothPlastic
		end)
	end
	table.insert(rec.handles, h)
	return setmetatable({ h = h, fit = fit, cf = HIDDEN, size = Vector3.one }, GardenProxy)
end

local function destroySprout(id)
	local rec = garden[id]
	if rec then
		for _, p in rec.parts do
			p:Destroy()
		end
		for _, h in rec.handles do
			pcall(function()
				h:Release()
			end)
		end
		garden[id] = nil
		gardenCount -= 1
	end
end

local function plantSprout(s, castId, reduced)
	if type(s) ~= "table" or typeof(s.position) ~= "Vector3" or not s.id or garden[s.id] then
		return
	end
	if gardenCount >= GARDEN_MAX then
		local oldestId, oldestAt = nil, math.huge
		for id, rec in garden do
			if rec.plantedAt < oldestAt then
				oldestId, oldestAt = id, rec.plantedAt
			end
		end
		if oldestId then
			destroySprout(oldestId)
		end
	end
	local rec = {
		id = s.id,
		castId = castId,
		position = s.position,
		radius = s.radius or 6,
		plantedAt = s.plantedAt or serverNow(),
		expiresAt = s.expiresAt or (serverNow() + 6),
		seed = hash((s.key or 1) * 7.7 + s.position.X * 0.13),
		parts = {},
		handles = {},
		reduced = reduced,
	}
	local function add(color, material, ball)
		local p = gardenPart(color, material, ball)
		table.insert(rec.parts, p)
		return p
	end
	local function addKit(name, color, material, fit, ball)
		return gardenMesh(rec, name, color, material, fit) or add(color, material, ball)
	end
	rec.stem = addKit("SpikeSingle", LEAF, Enum.Material.SmoothPlastic, gardenStemFit, false)
	rec.leafL = addKit("Petal", LEAF_DEEP, Enum.Material.SmoothPlastic, gardenLeafFit, true)
	rec.leafR = addKit("Petal", LEAF, Enum.Material.SmoothPlastic, gardenLeafFit, true)
	rec.bud = addKit("SphereShell", ROSE, Enum.Material.SmoothPlastic, FIT.ball, true)
	rec.glow = addKit("SphereShell", PINK_NEON, Enum.Material.Neon, FIT.ball, true)
	rec.rosette = {}
	for i = 1, (if reduced then 3 else 5) do
		rec.rosette[i] = add(if i % 2 == 0 then LEAF_DEEP else LEAF, Enum.Material.SmoothPlastic, true)
	end
	garden[s.id] = rec
	gardenCount += 1
	stats.sprouts += 1
	if Flip then
		pcall(Flip.Burst, "Impact", "DustSkirt", { at = CFrame.new(rec.position), size = 7, lifetime = 0.5, color = TINT_SOIL,
			castId = "S23Garden:" .. tostring(s.id), quality = if reduced then "Reduced" else "Full", speciesId = KIT_ID })
	end
end

local function gardenPulse(payload)
	stats.sproutPulses += 1
	local reduced = player and player:GetAttribute("ReducedEffects") == true
	for _, s in payload.sprouts or {} do
		plantSprout(s, payload.castId, reduced)
	end
	for _, id in payload.expired or {} do
		local rec = garden[id]
		if rec then
			rec.expiresAt = math.min(rec.expiresAt, serverNow())
		end
	end
	if payload.fieldId and garden[payload.fieldId] and type(payload.targets) == "table" and #payload.targets > 0 then
		local rec = garden[payload.fieldId]
		rec.snapAt = serverNow()
		rec.growth = payload.growth
		if Flip and Species then
			local top = rec.top or (rec.position + UP * 3)
			pcall(Flip.Burst, SPECIES_LIB, "PetalBurst", { at = cameraFacing(top), size = 4 + 6 * (payload.growth or 0.5), lifetime = 0.45,
				color = TINT, castId = "S23Garden:" .. tostring(rec.id), quality = if rec.reduced then "Reduced" else "Full", speciesId = KIT_ID })
		end
	end
end

local function gardenFade(p, base, floorY)
	if base >= 1 then
		p.Transparency = 1 -- a GardenProxy hides on this write
		return
	end
	local f = 1
	if bottomOf(p) < floorY + LAW11_LOW then
		f = law11Factor(p.Position, floorY)
	end
	f = math.min(f, probeFactor(p))
	local want = if f < 1 then fadeTo(base, f) else base
	if getmetatable(p) == GardenProxy then
		p:Apply(want)
	elseif p.Transparency ~= want then
		p.Transparency = want
	end
end

local function stepGarden(now)
	for id, rec in garden do
		if now > rec.expiresAt + 0.35 then
			destroySprout(id)
			continue
		end
		local life = math.max(1e-3, rec.expiresAt - rec.plantedAt)
		local age = clamp01((now - rec.plantedAt) / life)
		local sprout = easeOut(window(now, rec.plantedAt, rec.plantedAt + 0.25), 2)
		local wither = window(now, rec.expiresAt, rec.expiresAt + 0.35)
		local k = sprout * (1 - wither)
		local snap = if rec.snapAt then 1 - window(now, rec.snapAt, rec.snapAt + 0.25) else 0
		local h = (2.5 + 6.5 * age) * k
		local sway = math.sin(now * 2.1 + rec.seed * 6.28) * 4 * k
		local c = rec.position
		local floorY = c.Y
		local base = CFrame.new(c) * CFrame.Angles(0, rec.seed * 6.28, 0) * rot(sway, 0, sway * 0.5)
		local stemW = 0.35 + 0.35 * age
		rec.stem.Size = Vector3.new(stemW, math.max(0.05, h), stemW)
		rec.stem.CFrame = base * CFrame.new(0, h * 0.5, 0)
		gardenFade(rec.stem, if k > 0.02 then 0 else 1, floorY)
		local leafLen = (1.2 + 2.6 * age) * k
		for side, leaf in { [-1] = rec.leafL, [1] = rec.leafR } do
			local at = base * CFrame.new(0, h * (0.45 + 0.1 * side), 0) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
				* rot(0, 0, -40) * CFrame.new(leafLen * 0.5, 0, 0)
			leaf.Size = Vector3.new(math.max(0.05, leafLen), 0.25, math.max(0.05, leafLen * 0.42))
			leaf.CFrame = at
			gardenFade(leaf, if k > 0.02 then 0 else 1, floorY)
		end
		local budS = (0.9 + 2.3 * age) * k * (1 + 0.25 * snap)
		local open = 0.6 + 0.4 * age - 0.35 * snap
		local top = base * CFrame.new(0, h + budS * 0.35, 0)
		rec.top = top.Position
		rec.bud.Size = Vector3.new(budS * open * 1.3, budS, budS * open * 1.3)
		rec.bud.CFrame = top
		gardenFade(rec.bud, if k > 0.02 then 0 else 1, floorY)
		rec.glow.Size = Vector3.new(budS * 0.62, budS * 0.75, budS * 0.62)
		rec.glow.CFrame = top * CFrame.new(0, budS * 0.18, 0)
		gardenFade(rec.glow, if k > 0.02 then math.clamp(0.75 - 0.65 * age - 0.3 * snap, 0, 1) else 1, floorY)
		local n = #rec.rosette
		for i, leaf in rec.rosette do
			local a = (i - 1) / n * 2 * math.pi + rec.seed * 3
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local len = rec.radius * 0.62 * k
			leaf.Size = Vector3.new(math.max(0.05, rec.radius * 0.22 * k), 0.3, math.max(0.05, len))
			leaf.CFrame = CFrame.lookAlong(c + dir * (rec.radius * 0.28 + len * 0.5) + UP * 0.18, dir)
			gardenFade(leaf, if k > 0.02 then 0.05 else 1, floorY)
		end
	end
end

local function clearGarden()
	for id in garden do
		destroySprout(id)
	end
end

function S23.Garden()
	local list = {}
	for id, rec in garden do
		table.insert(list, { id = id, castId = rec.castId, age = serverNow() - rec.plantedAt, life = rec.expiresAt - rec.plantedAt,
			position = rec.position, radius = rec.radius })
	end
	return { count = gardenCount, sprouts = list }
end

local Moves = {}

-- Studio gate 1 (batch lesson "no bright floor discs"): the plumbing's floorRing draws a Neon disc in the given colour,
-- which put pink-white floor bands under M1, F and Q and drew the brightest pixels onto the floor. S23's rings are
-- floor art in palette darks: a deep tone of the colour in SmoothPlastic with an umber outline.
local function addRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = (color or ROSE):Lerp(UMBER, 0.45),
		outline = true, outlineColor = UMBER, size = Vector3.new(2 * r0, 0.5, 2 * r0) })
	addLayer(st, function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "floorRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.4 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.1))
		h:SetTransparency(math.clamp(0.2 + k ^ 1.5, 0, 1))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end)
end

-- M1 · Pod bead. A seed pod leaves the mouth (pet) or the hand (avatar) on a lob and lands 0.12 s before contact on the
-- disc's centre; a leaf rosette unfolds over the disc, and a spiked seed-flower opens from it and snaps shut on the
-- contact frame (the damage). Beat 1: a two-lobed jaw 9 tall (leaf-green lobes, pink inner faces, white teeth) that
-- opens in a V across the view and claps. Beat 2: a tulip crown of five pink petals 9.5 tall that erupts closed, opens
-- wide and snaps up into a spiked bud. Beat 3 (finisher): a lotus 13 tall whose eight petals open flat over the disc
-- and fold over into a spiked ball (Pull).
local function petalFrame(base, angle, tilt)
	-- A petal hinged at `base`, turned `angle` round the vertical and tilted `tilt` degrees outward (negative = over).
	return base * CFrame.Angles(0, angle, 0) * CFrame.Angles(math.rad(-tilt), 0, 0)
end

function Moves.M1(st)
	local fp = fpPart(st, 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(d)
	local c = onFloor(st, fp.origin or footOrigin(st))
	local R = fp.radius or 13.6
	local beat = st.beat or 1
	local finisher = st.finisher or beat >= 3
	local reduced = st.quality == "Reduced"
	local C = partTimes(st, 1)
	local landAt = C - (if finisher then 0.15 else 0.18) -- Studio: the flower opens 0.08 s after release (stage law burst)
	addSeed(st, "pod", c + UP * 0.6, st.releaseAt, landAt, if finisher then 7 else 5, if finisher then 1.5 else 1)
	addRosette(st, c, R, landAt, C - 0.01, if reduced then 4 else 6)
	local landed, snapped = false, false
	addLayer(st, function(t)
		if not landed and t >= landAt then
			landed = true
			cue("PodLand", st, c)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(c), size = 10, lifetime = 0.5, color = TINT_SOIL })
			if Species and beat ~= 1 then
				burst(st, SPECIES_LIB, "VineBurst", { at = CFrame.lookAlong(c, d), size = if finisher then 18 else 12, lifetime = 0.8, color = TINT_LEAF })
			end
		end
		if not snapped and t >= C then
			snapped = true
			cue("FlowerSnap", st, c)
			local top = c + UP * (if finisher then 8 else 5)
			burst(st, "Energy", "Starburst", { at = cameraFacing(top), size = if finisher then 12 else 8, lifetime = 0.22, brightness = 2.2, color = TINT })
			if Species then
				burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(top), size = if finisher then 26 else 16, lifetime = 0.7, color = TINT })
			end
			-- gate 3: the finisher's ShockRingGround drew the brightest pixels on the floor; the dark pull ring carries it
		end
		return t < st.tailUntil
	end)
	if finisher then
		addRing(st, c, R * 1.0, 2, C - 0.02, C + 0.28, ROSE) -- the pull: a rose band drawn in to the centre
	end

	if beat == 1 then
		-- The jaw: two lobes hinged on the forward axis, opening sideways (a V across the view) and clapping shut.
		local H, W = 12, 15
		-- Studio gate 2: hinged along the view the lobes showed their edges (cover 0.069); hinged across the view the
		-- camera sees the near lobe's green back and the far lobe's pink, toothed face, and the snap reads as a mouth.
		local base = CFrame.fromMatrix(c, d, UP)
		local lobes = {}
		for _, s in { -1, 1 } do
			local lobe = { s = s, outer = kitBlob(st, "Petal", LEAF, Enum.Material.SmoothPlastic, jawFit(s)),
				inner = kitBlob(st, "Petal", BLOSSOM, Enum.Material.SmoothPlastic, jawFit(s)),
				glow = kitBlob(st, "Petal", CORE, Enum.Material.Neon, jawFit(s)), teeth = {} }
			for i = 1, (if reduced then 3 else 5) do
				lobe.teeth[i] = kitBlock(st, "SpikeSingle", CORE, Enum.Material.Neon, spikeFit(-s))
			end
			table.insert(lobes, lobe)
		end
		-- Rework 1 (lead): a white-hot core flares in the bite at the snap and glows in the open mouth through the tail.
		local snapCore = blob(st, CORE, Enum.Material.Neon, 1)
		addLayer(st, function(t)
			if t < landAt then
				return true
			end
			local rise = easeOut(window(t, landAt, landAt + 0.09), 2)
			local snap = easeIn(window(t, C - 0.035, C), 2)
			local sink = smooth(window(t, st.tailUntil - 0.25, st.tailUntil))
			-- gate 4: the held frames fall after the snap and showed a closed green ball; the trap now re-opens through
			-- the tail (its near lobe further, toward the camera) so the pink, toothed mouth faces the follow camera.
			local reopen = smooth(window(t, C + 0.06, C + 0.3)) * (1 - sink)
			local open = 46 * rise * (1 - snap) - 2 * snap + 40 * reopen
			local h = H * rise * (1 - sink)
			for _, lobe in lobes do
				local lean = open * (if lobe.s < 0 then 1.35 else 0.7)
				local hinge = base * CFrame.new(lobe.s * 0.5, -0.3 * sink * H, 0) * CFrame.Angles(0, 0, math.rad(-lobe.s * lean))
				local centre = hinge * CFrame.new(lobe.s * 0.7, h * 0.5, 0)
				if h < 0.05 then
					hideOwn(st, lobe.outer)
					hideOwn(st, lobe.inner)
					hideOwn(st, lobe.glow)
					for _, tooth in lobe.teeth do
						hideOwn(st, tooth)
					end
				else
					place(st, lobe.outer, centre, Vector3.new(2.4, h, W), 0)
					place(st, lobe.inner, centre * CFrame.new(-lobe.s * 0.55, -h * 0.03, 0), Vector3.new(0.9, h * 0.9, W * 0.86), 0)
					place(st, lobe.glow, centre * CFrame.new(-lobe.s * 0.85, -h * 0.05, 0), Vector3.new(0.6, h * 0.72, W * 0.7), 0.1)
					local n = #lobe.teeth
					for i, tooth in lobe.teeth do
						local th = math.rad(-70 + 140 * (i - 1) / math.max(1, n - 1))
						local p = centre * CFrame.new(-lobe.s * 0.7, (h * 0.5) * math.cos(th) * 0.92, (W * 0.5) * math.sin(th) * 0.92)
						place(st, tooth, p * CFrame.new(-lobe.s * 0.7, 0, 0), Vector3.new(2.6, 0.75, 0.75), 0)
					end
				end
			end
			local core = envelope(t, C - 0.04, st.tailUntil - 0.12, 0.04, 0.3)
			if h < 0.05 or core <= 0.01 then
				hideOwn(st, snapCore)
			else
				local s = 3.2 + 3.2 * core + 1.4 * snap * (1 - reopen)
				place(st, snapCore, CFrame.new(c + UP * (h * 0.82)), Vector3.new(s, s * 0.85, s), 0.05)
			end
			stamp(st, "jaw", h)
			return t < st.tailUntil
		end)
	elseif beat == 2 then
		-- The tulip: five petals hinged on a small ring, erupting closed, opening wide, snapping up into a spiked bud.
		local H, W = 9.5, 4.4
		local petals = {}
		for i = 1, (if reduced then 4 else 5) do
			petals[i] = { a = (i - 1) * 2 * math.pi / (if reduced then 4 else 5) + 0.3, outer = kitBlob(st, "Petal", ROSE, Enum.Material.SmoothPlastic, FIT.petal),
				inner = kitBlob(st, "Petal", BLOSSOM, Enum.Material.SmoothPlastic, FIT.petal), spike = kitBlock(st, "SpikeSingle", CORE, Enum.Material.Neon, FIT.spike) }
		end
		local stem = blob(st, LEAF_DEEP, Enum.Material.SmoothPlastic, 1)
		local budCore = blob(st, CORE, Enum.Material.Neon, 1) -- rework 1: white-hot core at the snap
		addLayer(st, function(t)
			if t < landAt then
				return true
			end
			local rise = easeOut(window(t, landAt, landAt + 0.06), 2)
			local open = easeOut(window(t, landAt + 0.04, C - 0.035), 2)
			local snap = easeIn(window(t, C - 0.035, C), 2)
			local sink = smooth(window(t, st.tailUntil - 0.25, st.tailUntil))
			local tilt = -6 + 46 * open * (1 - snap) - 14 * snap
			local h = H * rise * (1 - sink)
			local lift = -H * 0.6 * (1 - rise)
			local base = CFrame.new(c + UP * (1.4 + lift)) * CFrame.lookAlong(Vector3.zero, d)
			for _, p in petals do
				if h < 0.05 then
					hideOwn(st, p.outer)
					hideOwn(st, p.inner)
					hideOwn(st, p.spike)
				else
					local frame = petalFrame(base, p.a, tilt) * CFrame.new(0, h * 0.5, -1.2)
					place(st, p.outer, frame, Vector3.new(W, h, 1.1), 0)
					place(st, p.inner, frame * CFrame.new(0, 0, 0.45), Vector3.new(W * 0.84, h * 0.9, 0.6), 0)
					place(st, p.spike, frame * CFrame.new(0, h * 0.5 + 0.6, 0) * rot(-tilt * 0.4, 0, 0), Vector3.new(0.35, 1.8, 0.35), 0)
				end
			end
			if h < 0.05 then
				hideOwn(st, stem)
			else
				place(st, stem, CFrame.new(c + UP * (0.7 + lift * 0.5)), Vector3.new(1.4, 1.6, 1.4), 0)
			end
			local core = envelope(t, C - 0.05, st.tailUntil - 0.12, 0.05, 0.3)
			if h < 0.05 or core <= 0.01 then
				hideOwn(st, budCore)
			else
				local s = 2.6 + 2.4 * core
				place(st, budCore, CFrame.new(c + UP * (1.4 + lift + h * (0.55 + 0.3 * snap))), Vector3.new(s, s, s), 0.05)
			end
			stamp(st, "tulip", h)
			return t < st.tailUntil
		end)
	else
		-- The lotus: a double ring of petals 13 tall, opening flat over the disc and folding over into a spiked ball.
		local H, W = 16, 9.5
		local count = if reduced then 6 else 8
		local petals = {}
		for i = 1, count do
			petals[i] = { a = (i - 1) * 2 * math.pi / count, outer = kitBlob(st, "Petal", if i % 2 == 0 then ROSE else BLOSSOM, Enum.Material.SmoothPlastic, FIT.petal),
				edge = kitBlob(st, "Petal", CORE, Enum.Material.Neon, FIT.petal), spike = kitBlock(st, "SpikeSingle", CORE, Enum.Material.Neon, FIT.spike) }
		end
		local sepals = {}
		for i = 1, (if reduced then 3 else 5) do
			sepals[i] = { a = (i - 0.5) * 2 * math.pi / (if reduced then 3 else 5), part = kitBlob(st, "Petal", UMBER, Enum.Material.SmoothPlastic, FIT.petal) }
		end
		local heart = blob(st, CORE, Enum.Material.Neon, 1)
		addLayer(st, function(t)
			if t < landAt then
				return true
			end
			local rise = easeOut(window(t, landAt, landAt + 0.05), 2)
			local open = easeOut(window(t, landAt + 0.05, C - 0.04), 2)
			local fold = easeIn(window(t, C - 0.04, C + 0.04), 2)
			local sink = smooth(window(t, st.tailUntil - 0.3, st.tailUntil))
			local tilt = 4 + 64 * open * (1 - fold) - 38 * fold
			local h = H * rise * (1 - sink)
			local base = CFrame.new(c + UP * 1.0) * CFrame.lookAlong(Vector3.zero, d)
			for _, p in petals do
				if h < 0.05 then
					hideOwn(st, p.outer)
					hideOwn(st, p.edge)
					hideOwn(st, p.spike)
				else
					local frame = petalFrame(base, p.a, tilt) * CFrame.new(0, h * 0.5, -1.6)
					place(st, p.outer, frame, Vector3.new(W, h, 1.2), 0)
					-- Rework 2 (lead: finisher brightest 0.16): as the petals fold, the white-hot strips slide to their outer
					-- faces, so the closed bud shows lit seams on the snap instead of hiding them inside the ball.
					place(st, p.edge, frame * CFrame.new(0, h * 0.05, 0.55 - 1.15 * fold), Vector3.new(W * (0.62 - 0.36 * fold), h * 0.85, 0.5), 0.05)
					place(st, p.spike, frame * CFrame.new(0, h * 0.5 + 0.9, 0), Vector3.new(0.45, 2.6, 0.45), 0)
				end
			end
			for _, s in sepals do
				if h < 0.05 then
					hideOwn(st, s.part)
				else
					local frame = petalFrame(base, s.a, 70) * CFrame.new(0, h * 0.18, -1.2)
					place(st, s.part, frame, Vector3.new(3.2, h * 0.36, 0.8), 0)
				end
			end
			-- Rework 1 (lead): the white-hot heart glows in the open lotus, rides to the crown of the folded ball at the
			-- snap and holds there through the tail (brightest 5% on the snap).
			local glow = envelope(t, C - 0.12, st.tailUntil - 0.15, 0.06, 0.3)
			if h < 0.05 or glow <= 0.01 then
				hideOwn(st, heart)
			else
				-- rw2c: a white-hot pistil spindle from the lotus centre up past the petal tips, so the snap's white core
				-- shows above the closed bud and between the open petals (rw2b: the heart rode inside the closing ball).
				local s = 3.4 + 2 * glow
				local len = (h + 6) * glow
				place(st, heart, CFrame.new(c + UP * (1 + len * 0.5)), Vector3.new(s, math.max(0.1, len), s), 0.05)
			end
			stamp(st, "lotus", h)
			return t < st.tailUntil
		end)
	end

	-- Performance: the head draws back and up with the jaw opening (the gill fans flare on the spit side), then snaps
	-- forward and down to spit at release; the finisher flares both gill fans and lashes the tail.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.3)
		pose(motion, "chest", rot(10, 0, 0), load)
		pose(motion, "head", rot(14, 0, 0), load)
		pose(motion, "jaw", rot(-18, 0, 0), load)
		pose(motion, "gillR", rot(6, 18, 8), load)
		pose(motion, "chest", rot(-6, 0, 0), strike)
		pose(motion, "head", rot(-16, 0, 0), strike)
		pose(motion, "jaw", rot(-28, 0, 0), strike)
		pose(motion, "gillR", rot(-14, -18, -8), strike)
		if finisher then
			pose(motion, "gillL", rot(-12, 24, 12), load + strike)
			pose(motion, "gillR", rot(-12, -24, -12), load + strike)
			local lash = math.sin((t - st.windupAt) * 14) * 18
			pose(motion, "tail", rot(0, lash, 0), load + strike)
			pose(motion, "foreL", rot(-18, 0, 0), strike)
			pose(motion, "foreR", rot(-18, 0, 0), strike)
		end
		return recover
	end
end

-- E · Cloudseed bank. Rework 2 (lead return 2, 2 Dec 16:10): a tunnel of knotted vines. As the server's sweep front
-- runs down the L-L lane, four pairs of trunk-thick vines (8 vines; 3 pairs at Reduced; 6 -> 4.5 across, twisted
-- bark-green and leaf-green bands, leaf clusters) burst from both lane edges in turn, rise 22 -> 28 tall and lean
-- inward so each pair crosses and knots into a round arch over the lane (a leaf-deep knot with a white-hot heart and
-- pink blooms). Every arch stands upright across the lane with its plane turned 25 degrees, alternately left and
-- right, and its knot leans 4 down-lane, so the follow camera sees ellipses braided down the lane, never concentric
-- rings. rw2a: 7 pairs 12 studs apart nested so tightly that the near pair hid the rest. rw2b: 4 even arches 22-28
-- tall: the near crossbar hid every far knot. Now the near two arches are a tall gateway (30-32, crossbars above the
-- frame top, legs framing the lane) and the far two stand lower with their knots 4 off the centre line, alternately,
-- so their knots, hearts and blooms read inside the gateway (checked with work\epreview.py before Studio). At part 2
-- pink bloom clusters open on every vine, so the held frame is the blooming tunnel. The near pair stands beside the camera cone (segments inside it are culled). White-hot sap
-- bursts where each vine breaks the floor and dies away (no lit bead holds on the floor). The held frame is the closed
-- tunnel: the far knot closes about 0.9 s after part 1, just before the bloom (part 2). Unlike R's field of thin
-- spears across a fan, E is a few massive vines meeting overhead.
local E_RISE = 0.3
local E_YAW = math.rad(25)
local E_HALF = 9 -- feet 9 out along the turned axis: 8.2 lateral; vine half thickness 3 keeps the art inside 11.2
local VINE_BARK = Color3.fromRGB(64, 88, 40) -- bark-green bands of the twisted vines
local KNOT_DARK = Color3.fromRGB(58, 62, 32) -- the knot: bark-green going to umber where the vines twist together

-- A cubic Bezier point.
local function bez3(p0, p1, p2, p3, f)
	local u = 1 - f
	return p0 * (u * u * u) + p1 * (3 * u * u * f) + p2 * (3 * u * f * f) + p3 * (f * f * f)
end

function Moves.E(st)
	local reduced = st.quality == "Reduced"
	local fp = fpPart(st, 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(d)
	local o = onFloor(st, fp.origin or st.origin)
	local L = fp.length or 95
	local at, endsAt = partTimes(st, 1)
	local sweep = if endsAt > at + 0.05 then endsAt - at else 0.7
	local bloomAt = partTimes(st, 2)
	if bloomAt <= at then
		bloomAt = at + 0.95
	end
	-- Own parts: Full 4 x (2 x (5 segments + sap + 2 leaves + vine bloom) + knot + heart + 2 blooms) + 2 fissure = 90;
	-- Reduced 3 x (2 x (4 segments + sap + vine bloom) + knot + heart + 2 blooms) = 48 (budget 50).
	-- { distance down the lane (of 95), knot height, knot offset to the right }
	-- rw2d-g: with the near crossbar above the frame top, the held max was the frame where it swept through (1.12 s,
	-- the crossbar in view, cover 0.32); once the arch stood its crossbar left the frame and cover fell to 0.22. The
	-- gate's follow frame top is lower than measured in rework 1 (the knot at 20 sat on the top edge 37 away), so the
	-- near gateway knots at 17: its crossbar, knot, heart and blooms stay in frame through the hold and the tunnel
	-- recedes inside it to the far arches (26-28 tall, the hero height). rw2g tried closing every knot together at the
	-- far knot's time: worse (0.25), and the lead asked for the vines to burst in sequence.
	-- rw2i: the gate's cover counts pixels changed against a no-cast frame; the near arch 10 out filled ~0.20 of
	-- the play box, so the gateway stands 6 out, beside the caster (its near foot 8.5 from the caster, outside the
	-- 6-stud ring), framing the lane as the lead asked ("the near pair starts beside the camera cone").
	local layout = if reduced then { { 6, 17, 0 }, { 36, 28, 0 }, { 72, 27, 5 } }
		else { { 6, 17, 0 }, { 28, 28, 0 }, { 52, 26, 5 }, { 78, 28, -5 } }
	local nSegs = if Pool then 2 else (if reduced then 4 else 5) -- G02: two Tentacle meshes per vine
	local arches = {}
	for i, row in layout do
		local u = row[1] * L / 95
		local h = row[2]
		local yaw = if i % 2 == 1 then E_YAW else -E_YAW
		local across = right * math.cos(yaw) + d * math.sin(yaw)
		local mid = o + d * u
		local knot = mid + UP * h + d * 4 + right * row[3]
		local ar = { u = u, at = at + sweep * (u / L), h = h, knot = knot, across = across, vines = {}, blooms = {} }
		for _, e in { -1, 1 } do
			local foot = mid + across * (e * E_HALF)
			local v = {
				e = e,
				foot = foot,
				p1 = foot + UP * (h * 0.62) + across * e, -- rw2b: round shoulders, so the opening shows the next arch
				p2 = knot + across * (e * E_HALF),
				p3 = knot - across * (e * 1.5), -- the two vines cross over each other at the knot
				segs = {},
				across = across,
			}
			for k = 1, nSegs do
				-- rw2h: lit leaf-green vines over the lime floor sit under the gate's change threshold (a lit LEAF side
				-- differs from the floor by ~65 of 90) and read weak; the trunks are bark-green and deep leaf bands.
				local colour = if k % 2 == 1 then VINE_BARK else LEAF_DEEP
				v.segs[k] = kit(st, "Tentacle", colour, Enum.Material.SmoothPlastic, FIT.ball, { outline = true, outlineColor = KNOT_DARK })
					or ownPart(st, Enum.PartType.Cylinder, colour, Enum.Material.SmoothPlastic, Vector3.one, 1)
			end
			v.sap = blob(st, CORE, Enum.Material.Neon, 1)
			v.bloom = blob(st, if e < 0 then BLOSSOM else ROSE, Enum.Material.SmoothPlastic, 1)
			v.leaves = {}
			if not reduced then
				for k, f in { 0.55, 0.8 } do
					local colour = if (k + e) % 2 == 0 then LEAF else LEAF_DEEP
					v.leaves[k] = { f = f, part = kit(st, "Petal", colour, Enum.Material.SmoothPlastic, FIT.ball) or ownBlob(st, colour, Enum.Material.SmoothPlastic, 1) }
				end
			end
			table.insert(ar.vines, v)
		end
		ar.knotPart = blob(st, KNOT_DARK, Enum.Material.SmoothPlastic, 1)
		ar.heart = blob(st, CORE, Enum.Material.Neon, 1)
		for k = 1, 2 do
			ar.blooms[k] = { part = blob(st, if (i + k) % 2 == 0 then ROSE else BLOSSOM, Enum.Material.SmoothPlastic, 1), side = if k == 1 then -1 else 1 }
		end
		table.insert(arches, ar)
	end
	local fissure = if reduced then nil else ownPart(st, Enum.PartType.Block, UMBER, Enum.Material.SmoothPlastic, Vector3.one, 1)
	local fissureCore = if reduced then nil else ownPart(st, Enum.PartType.Block, LEAF_NEON, Enum.Material.Neon, Vector3.one, 1)

	local function vinePoint(v, f)
		-- a slight twist: the vine winds round its own line as it climbs
		local tw = math.sin(f * math.pi * 3 + v.e * 1.3) * 0.7 * math.sin(math.pi * f)
		return bez3(v.foot, v.p1, v.p2, v.p3, f) + d * tw
	end

	-- Draw one vine's segments for f in [0, g]; segments inside the camera cone are culled. Returns the tip.
	local function drawVine(v, g, drop, fade)
		local m = #v.segs
		for k, seg in v.segs do
			local a = vinePoint(v, (k - 1) / m * g) - UP * drop
			local b = vinePoint(v, k / m * g) - UP * drop
			local frame, len = segFrame(a, b, d)
			if g < 0.02 or len < 0.05 or blocksCamera(st, (a + b) * 0.5, 4) then
				hideOwn(st, seg)
			elseif getmetatable(seg) == Standin then
				-- G02: a Tentacle from a to b, its curl (+X) toward the lane so the two vines lean into the knot
				local w = 6 - 1.5 * (k - 1) / math.max(1, m - 1)
				local y = (b - a) / len
				local inward = -v.across * v.e
				local x = inward - y * inward:Dot(y)
				x = if x.Magnitude > 1e-3 then x.Unit else right
				place(st, seg, CFrame.fromMatrix(a - y * (w * 0.3), x, y, x:Cross(y)), Vector3.new(w * 1.6, len + w * 0.6, w * 1.3), fade)
			else
				local w = 6 - 1.5 * (k - 1) / math.max(1, m - 1)
				place(st, seg, frame * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(len + w * 0.5, w, w), fade)
			end
		end
		return vinePoint(v, g) - UP * drop
	end

	local begun, bloomed = false, false
	addLayer(st, function(t)
		if t < st.releaseAt - 0.02 then
			return true
		end
		-- Stage law burst: at release every vine breaks the soil as a stub; the sweep front then raises them in turn.
		local stub = 0.14 * smooth(window(t, st.releaseAt - 0.02, st.releaseAt + 0.04))
		if not begun then
			begun = true
			cue("VineWave", st, o)
			burst(st, "Impact", "FissureLine", { at = CFrame.lookAlong(o + d * (L * 0.5), d), size = L, lifetime = sweep + 0.6, flat = true, color = TINT_SOIL })
		end
		local front = L * clamp01((t - at) / sweep)
		local sink = smooth(window(t, st.tailUntil - 0.45, st.tailUntil))
		if fissure and front > 0.5 then
			local m = o + d * (front * 0.5) + UP * 0.1
			place(st, fissure, CFrame.lookAlong(m, d), Vector3.new(2.6, 0.2, front), sink)
			place(st, fissureCore, CFrame.lookAlong(m + UP * 0.06, d), Vector3.new(0.5, 0.2, front), math.clamp(0.2 + sink, 0, 1))
		end
		stamp(st, "front", front)
		-- rw2 clip: at 7.5 across the blooms bunched into a pink balloon cluster over the knot (rw1g's rejected look);
		-- they are 5.2-5.6 across and the overshoot is milder.
		local bloomK = outBack(window(t, bloomAt - 0.06, bloomAt + 0.14), 1.1) * (1 - sink)
		local tallest = 0
		for i, ar in arches do
			local g = math.max(easeOut(window(t, ar.at - 0.04, ar.at + E_RISE), 2), stub)
			local drop = sink * ar.h * 0.7
			if not ar.burst and t >= ar.at - 0.04 then
				ar.burst = true
				if Species then
					for vi, v in ar.vines do
						-- rw2d: the near gateway's soil bursts filled the early frames (the held max); only the far arches burst
						if i > 1 and (not reduced or vi == 1) then
							burst(st, SPECIES_LIB, "VineBurst", { at = CFrame.lookAlong(v.foot, d), size = 7, lifetime = 0.5, color = TINT_LEAF })
						end
					end
				end
			end
			local flash = envelope(t, ar.at - 0.06, ar.at + 0.45, 0.05, 0.3)
			local tipSum = Vector3.zero
			for _, v in ar.vines do
				local tip = drawVine(v, g, drop, sink * 0.8)
				tipSum += tip
				tallest = math.max(tallest, tip.Y - o.Y)
				-- Sap: a white-hot flash as the vine breaks the floor, then a small lit bead at its foot (rw2b: the held
				-- frame needs white-hot on the hero; the flash itself stays small so the release frame doesn't win).
				if g < 0.05 then
					hideOwn(st, v.sap)
				else
					local s = 2.4 + 1.4 * flash
					-- rwj: in front of the trunk (toward the camera), not inside it
					place(st, v.sap, CFrame.new(v.foot - d * 3.2 + UP * (1.4 - drop * 0.3)), Vector3.new(s, s * 0.8, s), math.clamp(0.05 + (1 - flash) * 0.1 + sink, 0, 1))
				end
				-- A pink bud on the vine's inner flank as the knot closes, opening at part 2 (the tunnel blooms at once).
				local vb = math.max(bloomK, 0.5 * clamp01(g - 0.6) / 0.4)
				if vb <= 0.01 then
					hideOwn(st, v.bloom)
				else
					local bp = vinePoint(v, 0.4) - UP * drop - ar.across * (v.e * 2.6) - d * 1.5
					place(st, v.bloom, CFrame.new(bp) * CFrame.Angles(0, i + v.e, 0.3), Vector3.new(5.2, 4.4, 5.2) * vb, 0)
				end
				for _, lf in v.leaves do
					local lk = clamp01((g - lf.f) / 0.25) * (1 - sink)
					if lk <= 0.01 then
						hideOwn(st, lf.part)
					else
						local lp = vinePoint(v, lf.f) - UP * drop + ar.across * (v.e * 0.5) + UP
						if getmetatable(lf.part) == Standin then
							-- G02: a Petal leaf rooted on the vine, out and up from its outer flank, cupped face up
							local out = (ar.across * v.e + UP * 0.7 + d * (lf.f - 0.65)).Unit
							local x = UP:Cross(out)
							x = if x.Magnitude > 1e-3 then x.Unit else right
							place(st, lf.part, CFrame.fromMatrix(lp, x, out, x:Cross(out)), Vector3.new(4.6, 7.5, 2.2) * lk, 0)
						else
							place(st, lf.part, CFrame.new(lp) * CFrame.Angles(0.3 * v.e, i * 1.7 + lf.f * 4, 0.2), Vector3.new(7.5, 4, 7.5) * lk, 0)
						end
					end
				end
			end
			-- The knot closes as the pair meets overhead: it forms between the two growing tips (rw2j: the held frame
			-- falls as the near pair closes, so the knot, heart and buds must already show there).
			local knotK = window(t, ar.at + E_RISE * 0.35, ar.at + E_RISE * 0.75) * (1 - sink)
			local kp = (ar.knot - UP * drop):Lerp(tipSum * 0.5, 1 - g)
			if knotK <= 0.01 then
				hideOwn(st, ar.knotPart)
			else
				place(st, ar.knotPart, CFrame.new(kp) * CFrame.Angles(0.4, t * 0.8 + i, 0.3), Vector3.new(10, 7.5, 9) * knotK, 0)
			end
			local heartK = math.max(0.7 * knotK, envelope(t, bloomAt - 0.04, st.tailUntil - 0.2, 0.08, 0.35) * (1 - sink))
			if heartK > 0.01 then
				local s = 4 + 1 * bloomK
				-- the heart hangs under the knot, toward the camera, so it reads below the frame top
				place(st, ar.heart, CFrame.new(kp - d * 3.5 - UP * 3), Vector3.new(s, s * 0.8, s) * heartK, 0.05)
			else
				hideOwn(st, ar.heart)
			end
			for _, bl in ar.blooms do
				local b = math.max(bloomK, 0.45 * knotK)
				if b <= 0.01 then
					hideOwn(st, bl.part)
				else
					place(st, bl.part, CFrame.new(kp + ar.across * (bl.side * 4.6) - UP * 1.2 - d * 1.5) * CFrame.Angles(0, i + bl.side, 0), Vector3.new(5.6, 4.8, 5.6) * b, 0)
				end
			end
		end
		stamp(st, "vines", tallest)
		if not bloomed and t >= bloomAt then
			bloomed = true
			local last = arches[#arches]
			cue("KnotBloom", st, o + d * (L * 0.5))
			if Species then
				for i, ar in arches do
					if not reduced or i % 2 == 1 then
						burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(ar.knot + UP * 1.5), size = 12, lifetime = 0.8, color = TINT })
					end
				end
				local first = arches[1]
				burst(st, SPECIES_LIB, "SeedFluff", { at = function()
					local k = window(clockOf(st.castId), bloomAt, bloomAt + 0.9)
					return CFrame.lookAlong(first.knot:Lerp(last.knot, k) + UP * 3, d)
				end, size = 24, loopFor = 1.0, color = TINT_FLUFF })
				burst(st, SPECIES_LIB, "PetalFall", { at = CFrame.new(o + d * (L * 0.55) + UP * 27), size = 50, lifetime = 1.4, color = TINT })
			end
			burst(st, "Energy", "Starburst", { at = cameraFacing(last.knot), size = 10, lifetime = 0.2, brightness = 2, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(o + d * (L * 0.55)), size = 30, lifetime = 0.9, color = TINT_SOIL })
		end
		return t < st.tailUntil
	end)

	-- Performance: chest and chin lift as both gill fans gather back (load), then the whole front drives low and long,
	-- the jaw wide and the front legs slamming down; the tail sweeps through.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.25, 0.5)
		pose(motion, "chest", rot(12, 0, 0), load)
		pose(motion, "head", rot(14, 0, 0), load)
		pose(motion, "gillL", rot(-6, 22, 8), load)
		pose(motion, "gillR", rot(-6, -22, -8), load)
		pose(motion, "foreL", rot(26, 0, 0), load)
		pose(motion, "foreR", rot(26, 0, 0), load)
		pose(motion, "tail", rot(-6, 0, 0), load)
		pose(motion, "chest", rot(-10, 0, 0), strike)
		pose(motion, "head", rot(-12, 0, 0), strike)
		pose(motion, "jaw", rot(-26, 0, 0), strike)
		pose(motion, "gillL", rot(-14, -20, -10), strike)
		pose(motion, "gillR", rot(-14, 20, 10), strike)
		pose(motion, "foreL", rot(-22, 0, 0), strike)
		pose(motion, "foreR", rot(-22, 0, 0), strike)
		pose(motion, "tail", rot(8, 22 * math.sin((t - st.releaseAt) * 7), 0), strike)
		addLift(motion, 0.35 * load)
		return recover
	end
end

local FLUFF_DROP = { name = "fluffDrop", cell = 6, life = 0.4, gap = 0.06, first = 2, rise = 0 }

-- F · Floating nursery. A cloud of opaque seed fluff (white-pink tufts with pink Neon cores and umber seed dots) leaves
-- the gill fans at release and drifts out over the D-M disc, where it hangs 14-19 up and turns slowly for the 4 s
-- burn. Each server pulse (0, 1, 2, 3 s) drops a ring of tufts that land on the pulse frame, and a dark thorn sprouts
-- where each lands (umber spike, pink tip). The burn residue under it is GroundReaction's Burn mark.
function Moves.F(st)
	local reduced = st.quality == "Reduced"
	local fp = fpPart(st, 1)
	local c = onFloor(st, fp.origin or footOrigin(st))
	local R = fp.radius or 22
	local C = partTimes(st, 1)
	local tufts = {}
	-- G02: the cloud is smoke riding one travelling body (it drifts); cores and seed dots are SphereShell meshes.
	local cloudBody = if Soft then Soft.Body(Vector3.zAxis) else nil
	for i = 1, (if reduced then 8 else 14) do
		local a = hash(i * 2.7) * 2 * math.pi
		local r = 2 + 7 * math.sqrt(hash(i * 5.3))
		tufts[i] = {
			off = Vector3.new(math.cos(a) * r, (hash(i * 8.1) - 0.5) * 3.5, math.sin(a) * r),
			size = 4.6 + 2.4 * hash(i * 3.9),
			body = smokeBlob(st, FLUFF, { body = cloudBody, rK = 0.6 }),
			glow = if i % 2 == 1 then smoke(st, FLUFF, { body = cloudBody, hot = true, rK = 0.5 }) else nil,
			core = blob(st, PINK_NEON, Enum.Material.Neon, 1),
			seed = if reduced then nil else blob(st, UMBER, Enum.Material.SmoothPlastic, 1),
		}
	end
	local underside = smokeBlob(st, Color3.fromRGB(150, 96, 120), { body = cloudBody, n = 3 }) -- shaded belly of the cloud
	local function cloudCentre(t)
		local src = sourcePoint(st) or c
		local k = easeOut(window(t, st.windupAt + 0.25, st.releaseAt), 2) -- gate 2: drifts over in the wind-up
		local hang = c + UP * 11.5 + Vector3.new(math.cos(t * 1.4), 0, math.sin(t * 1.4)) * (3.5 * k) + UP * (0.8 * math.sin(t * 2.3))
		return (src + UP * 2):Lerp(hang, k), 0.25 * smooth(window(t, st.windupAt + 0.15, st.windupAt + 0.35)) + 0.75 * k
	end
	-- Pulses: each part's ring of drops and their thorns.
	local pulses = {}
	local partCount = #(st.parts or {})
	for k = 1, math.max(1, partCount) do
		local pAt = partTimes(st, k)
		local points = if k == 1 then sproutPoints(st, 1) else {}
		local want = if reduced then 4 else 6
		if #points == 0 then
			for j = 1, want do
				local a = (j - 1) / want * 2 * math.pi + k * 0.7
				local r = R * (0.3 + 0.55 * hash(k * 11 + j))
				table.insert(points, c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			end
		end
		local drops = {}
		for j, p in points do
			drops[j] = { to = onFloor(st, p), seed = hash(k * 31 + j), fall = smokeBlob(st, FLUFF, { style = FLUFF_DROP }),
				thorn = mesh(st, "SpikeSingle", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = true, outlineColor = LEAF_DEEP }),
				tip = blob(st, PINK_NEON, Enum.Material.Neon, 1), h = 4 + 3 * hash(k * 17 + j) }
		end
		pulses[k] = { at = pAt, drops = drops }
		addRing(st, c, 3, R, pAt - 0.16, pAt + 0.06, ROSE)
	end
	local released = false
	addLayer(st, function(t)
		if t < st.windupAt + 0.2 then
			return true
		end
		if not released and t >= st.releaseAt - 0.05 then
			released = true
			cue("NurseryRelease", st, c)
			if Species then
				burst(st, SPECIES_LIB, "SeedFluff", { at = function()
					return CFrame.new((cloudCentre(clockOf(st.castId))))
				end, size = 22, loopFor = math.max(0.5, st.tailUntil - 0.3 - t), color = TINT_FLUFF })
			end
		end
		local centre, scale = cloudCentre(t)
		local fade = smooth(window(t, st.tailUntil - 0.45, st.tailUntil))
		scale *= (1 - 0.6 * fade)
		for i, tf in tufts do
			local wob = Vector3.new(0, math.sin(t * 2 + i) * 0.4, 0)
			local p = centre + tf.off * scale + wob
			local s = tf.size * scale
			place(st, tf.body, CFrame.new(p) * CFrame.Angles(0, i, 0), Vector3.new(s, s * 0.82, s), fade)
			place(st, tf.glow, CFrame.new(p + UP * s * 0.1), Vector3.new(s, s * 0.82, s), fade)
			place(st, tf.core, CFrame.new(p - UP * s * 0.3), Vector3.new(s * 0.3, s * 0.22, s * 0.3), math.clamp(0.35 + fade, 0, 1))
			place(st, tf.seed, CFrame.new(p - UP * s * 0.42), Vector3.one * (s * 0.22), fade)
		end
		place(st, underside, CFrame.new(centre - UP * 2.2 * scale), Vector3.new(16, 3, 16) * scale, math.clamp(0.15 + fade, 0, 1))
		stamp(st, "cloud", (centre.Y - c.Y + 3) * (1 - fade))
		for k, pulse in pulses do
			for _, dr in pulse.drops do
				local fallK = window(t, pulse.at - 0.38, pulse.at)
				if fallK <= 0 or fallK >= 1 then
					hideOwn(st, dr.fall)
				else
					local from = centre - UP * 2
					local p = from:Lerp(dr.to + UP * 0.6, easeIn(fallK, 1.6)) + Vector3.new(math.sin(t * 9 + dr.seed * 6) * 0.6, 0, 0)
					place(st, dr.fall, CFrame.new(p), Vector3.new(1.6, 1.3, 1.6), 0)
				end
				if not dr.landed and t >= pulse.at - (if k == 1 then 0.05 else 0) then
					dr.landed = true
					if Species and (k == 1 or not reduced) then
						burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(dr.to + UP * 1.5), size = 7, lifetime = 0.45, color = TINT })
					end
				end
				-- Rework 2 (lead: F burst 0.11 s): pulse 1's thorns break the soil at release (stage law burst).
				local shoot = if k == 1 then 0.3 * smooth(window(t, st.releaseAt - 0.03, st.releaseAt + 0.02)) else 0
				local grow = math.max(easeOut(window(t, pulse.at, pulse.at + 0.14), 2), shoot) * (1 - smooth(window(t, st.tailUntil - 0.4, st.tailUntil)))
				if dr.thorn then
					if grow <= 0.01 then
						hide(dr.thorn)
					else
						local h = dr.h * grow
						show(dr.thorn, CFrame.new(dr.to - UP * 0.3) * CFrame.Angles((dr.seed - 0.5) * 0.4, dr.seed * 6, (dr.seed - 0.5) * 0.3), Vector3.new(1.3, h, 1.4), 0)
					end
				end
				if grow <= 0.01 then
					hideOwn(st, dr.tip)
				else
					place(st, dr.tip, CFrame.new(dr.to + UP * (dr.h * grow - 0.4)), Vector3.one * (0.7 * grow), 0)
				end
			end
			if not pulse.flashed and t >= pulse.at then
				pulse.flashed = true
				cue("NurseryPulse", st, c)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(c), size = 2 * R * 0.8, lifetime = 0.6, color = TINT_SOIL })
			end
		end
		if t >= st.tailUntil - 0.5 and not st.decayed then
			st.decayed = true
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(c + UP * 2), size = 24, lifetime = 1.0, color = TINT_SOIL })
		end
		return t < st.tailUntil
	end)

	-- Performance: head tips up, both gill fans swell and pump upward to loft the fluff; the jaw opens on the release
	-- and on each pulse; the chin ends high.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.3, 0.6)
		pose(motion, "head", rot(-6, 0, 0), load)
		pose(motion, "chest", rot(-4, 0, 0), load)
		pose(motion, "gillL", rot(12, 18, 8), load)
		pose(motion, "gillR", rot(12, -18, -8), load)
		pose(motion, "head", rot(22, 0, 0), strike)
		pose(motion, "chest", rot(9, 0, 0), strike)
		pose(motion, "gillL", rot(-24, -12, -14), strike)
		pose(motion, "gillR", rot(-24, 12, 14), strike)
		pose(motion, "jaw", rot(-20, 0, 0), strike)
		local pump = 0
		for _, pulse in pulses do
			pump = math.max(pump, envelope(t, pulse.at - 0.3, pulse.at + 0.2, 0.15, 0.2))
		end
		pose(motion, "gillL", rot(-10, 0, -8), pump)
		pose(motion, "gillR", rot(-10, 0, 8), pump)
		pose(motion, "jaw", rot(-12, 0, 0), pump)
		pose(motion, "head", rot(12, 0, 0), envelope(t, st.releaseAt, st.tailUntil, 0.3, 0.5))
		return recover
	end
end

-- R · Germination front. Six rows of spear sprouts race across the F-M fan (the front crosses 32 studs in 0.3 s from
-- contact, so the inner part lands as it passes 27.2 and the full fan with Launch as it reaches the rim): leaf-green
-- hexagonal spears with umber outline shells and white-hot tips, 9 tall in the inner row up to 17.5 at the rim (every
-- row reads from the follow camera), tilted 8 degrees outward. Rows erupt with soil; the spears sway and sink.
local R_ROWS = { { 7.5, 9 }, { 12, 11 }, { 16.5, 13 }, { 21, 15 }, { 26, 16.5 }, { 31, 17.5 } }
function Moves.R(st)
	local reduced = st.quality == "Reduced"
	local fp = fpPart(st, #(st.parts or {}) > 1 and 2 or 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(d)
	local o = onFloor(st, fp.origin or st.origin)
	local RAD = fp.radius or 32
	local arc = math.rad(fp.angle or 140)
	local C = st.contactAt
	local FRONT = 0.3 -- s for the front to cross RAD (the kit part times are 0.255 and 0.3)
	local rows = {}
	for i, row in R_ROWS do
		local r, h = row[1] * RAD / 32, row[2]
		local spacing = if reduced then 5.6 else 4.6
		local count = math.clamp(math.floor(r * arc / spacing), 3, if reduced then 8 else 10)
		local spears = {}
		for j = 1, count do
			local a = -arc / 2 + arc * (j - 0.5) / count + (hash(i * 13 + j) - 0.5) * 0.05
			local dir = d * math.cos(a) + right * math.sin(a)
			local p = o + dir * (r + (hash(i * 7 + j) - 0.5) * 1.2)
			if not blocksCamera(st, p + UP * 3, 5) then
				table.insert(spears, { p = p, dir = dir, h = h * (0.9 + 0.2 * hash(i * 3 + j)), seed = hash(i * 19 + j),
					mesh = mesh(st, "SpikeSingle", { material = Enum.Material.SmoothPlastic, color = if (i + j) % 3 == 0 then LEAF_DEEP else LEAF,
						outline = true, outlineColor = UMBER }),
					tip = blob(st, CORE, Enum.Material.Neon, 1) })
			end
		end
		rows[i] = { r = r, at = C + FRONT * (r / RAD), spears = spears }
	end
	local burstRows = {}
	addLayer(st, function(t)
		if t < st.releaseAt - 0.02 then
			return true
		end
		local sink = smooth(window(t, st.tailUntil - 0.45, st.tailUntil))
		local tallest = 0
		-- Studio (stage law burst): every spear breaks the soil as a shoot at release; the front then raises each row.
		local stub = 0.12 * smooth(window(t, st.releaseAt - 0.02, st.releaseAt + 0.04))
		for i, row in rows do
			if not burstRows[i] and t >= row.at - 0.02 then
				burstRows[i] = true
				if i == 1 then
					cue("GerminationFront", st, o)
				end
				if Species and (not reduced or i % 2 == 0) then
					for _, a in { -arc * 0.3, 0, arc * 0.3 } do
						local dir = d * math.cos(a) + right * math.sin(a)
						burst(st, SPECIES_LIB, "VineBurst", { at = CFrame.lookAlong(o + dir * row.r, dir), size = 6 + row.r * 0.35, lifetime = 0.7, color = TINT_SOIL })
					end
				end
				if i == #rows then
					burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAlong(o + d * row.r + UP, d), size = 18, lifetime = 0.7, color = TINT_SOIL })
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(o + d * (row.r * 0.7)), size = 40, lifetime = 0.9, color = TINT_SOIL })
					for _, a in { -arc * 0.35, 0, arc * 0.35 } do
						local dir = d * math.cos(a) + right * math.sin(a)
						if Species then
							burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(o + dir * row.r + UP * 16),
								size = 12, lifetime = 0.6, color = TINT_LEAF })
						end
					end
				end
			end
			local g = math.max(easeOut(window(t, row.at - 0.03, row.at + 0.08), 2.6), stub)
			for _, sp in row.spears do
				local h = sp.h * g * (1 - 0.85 * sink)
				local sway = math.sin(t * 3 + sp.seed * 6) * 3 * g
				local frame = CFrame.new(sp.p - UP * (0.4 + sink * 2)) * CFrame.lookAlong(Vector3.zero, sp.dir) * rot(-(8 + sway), 0, (sp.seed - 0.5) * 6)
				if sp.mesh then
					if g <= 0.01 then
						hide(sp.mesh)
					else
						show(sp.mesh, frame, Vector3.new(1.5, h, 1.7), 0)
					end
				end
				if g <= 0.05 then
					hideOwn(st, sp.tip)
				else
					local tip = (frame * CFrame.new(0, h - 0.2, 0)).Position
					place(st, sp.tip, CFrame.new(tip), Vector3.new(1.0, 2.6, 1.0) * g, math.clamp(sink, 0, 1))
					tallest = math.max(tallest, tip.Y - o.Y)
				end
			end
		end
		stamp(st, "spears", tallest)
		return t < st.tailUntil
	end)

	-- Performance: the head loads to the left and sweeps right across the fan with the jaw open; FrontR stamps at release.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.3, 0.5)
		pose(motion, "head", rot(4, 24, -10), load)
		pose(motion, "chest", rot(0, 15, 0), load)
		pose(motion, "gillL", rot(-4, 18, 6), load)
		pose(motion, "foreR", rot(30, 0, 0), load)
		pose(motion, "tail", rot(0, -12, 0), load)
		pose(motion, "head", rot(2, -26, 12), strike)
		pose(motion, "chest", rot(0, -17, 0), strike)
		pose(motion, "jaw", rot(-22, 0, 0), strike)
		pose(motion, "gillL", rot(-16, -22, -10), strike)
		pose(motion, "gillR", rot(-10, 14, 8), strike)
		pose(motion, "foreR", rot(-24, 0, 0), strike)
		pose(motion, "tail", rot(0, 18, 0), strike)
		return recover
	end
end

-- ── Q set piece: the season grade (one per client, restored exactly) ─────────────────────────────
-- Spring at the bloom (a warm pink tint, richer colour), autumn at the turn (gold), lifted over the last 0.8 s. Runs on
-- its cast's clock, so the gate's frozen holds keep it; a second Q extends it.
-- b4sky (2 Dec): the grade and the ambients go through the shared SkySetPiece arbiter, which captures the base once for
-- every overlapping sky cast and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local sky = nil

local function acquireSky(st, bloomAt, goldAt)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if sky and not sky.done then
		if st.tailUntil > sky.untilAt then
			sky.untilAt = st.tailUntil
			sky.castId = st.castId
			sky.bloomAt, sky.goldAt = bloomAt, goldAt
		end
		return sky
	end
	local sp = { untilAt = st.tailUntil, castId = st.castId, bloomAt = bloomAt, goldAt = goldAt }
	local piece = SkySetPiece.Push("S23")
	sp.piece = piece
	sp.saved = { ambient = piece:Base("Lighting", "Ambient"), outdoor = piece:Base("Lighting", "OutdoorAmbient") }
	sky = sp
	return sp
end

local function stepSky(now)
	local sp = sky
	if not sp then
		return
	end
	if sp.castId and sp.untilAt > 0 then
		now = clockOf(sp.castId)
	end
	if now > sp.untilAt + 0.05 then
		sp.done = true
		sp.piece:Pop() -- the grade and the ambients return to base once no other sky cast holds them
		sky = nil
		return
	end
	local spring = smooth(window(now, sp.bloomAt - 0.25, sp.bloomAt + 0.25))
	local autumn = smooth(window(now, sp.goldAt, sp.goldAt + 0.35))
	local lift = smooth(window(now, sp.untilAt - 0.8, sp.untilAt))
	local k = spring * (1 - lift)
	-- Studio gate 1: the gold grade washed the whole frame yellow (a pale world), so spring is a mild pink tint and
	-- autumn lives on the tree only; the grade eases back to neutral through the turn.
	-- gate 2: even a mild tint turned the green floor yellow and the umber trunk red; the grade is now contrast only
	-- with a faint pink ambient at the bloom.
	local kk = k * (1 - 0.7 * autumn)
	local amb = Color3.fromRGB(150, 110, 128)
	sp.piece:Set({
		ColorCorrection = { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0.06 * kk, Brightness = -0.02 * kk },
		Lighting = { OutdoorAmbient = sp.saved.outdoor:Lerp(amb, 0.12 * kk), Ambient = sp.saved.ambient:Lerp(amb, 0.08 * kk) },
	})
end

-- Q · Season in a breath. It rears through one long breath with a white-hot seed glowing at its mouth, then spits it
-- in a high arc to the centre. A tree erupts: the trunk (12 across, stacked bark-umber cylinders with dark grooves)
-- rises 0 -> 60 in a second while ten roots tear out to the D-XL rim with soil (part 1, Launch). Branches spread at
-- 28-36 up. At +1.0 it blooms all at once: an umbrella crown of cherry-blossom puffs (26-48 up) with weeping curtains
-- hanging to 8 up at r 20-28, so the bloom reads inside the follow frame. For 1.5 s twelve glowing petals fall and
-- burst on the server's petal discs. The tree turns autumn gold, then scatters (part 14, Push): the crown and curtains
-- blow outward, the trunk crumbles, and eight seeds fly out to the sprout ring.
local Q_TRUNK, Q_TRUNK_D, Q_ROOT_R = 60, 12, 38
-- Rework 1 (lead return 2 Dec): the kit plants the tree 38 ahead of the caster (anchor caster, forward 38), so the
-- follow camera (about 10 up, 22 behind; frame top ~ 10 + 0.345 x distance) sees the umber trunk standing in the field
-- with its root ring round it and the blooming crown above. The crown is a tall dome tiered 24 -> 60 so the lower tiers
-- and the far side read in frame; its 60-tall top may clip (G17). Curtains and roots on the camera side are left out
-- or shortened so nothing hangs or runs at the camera.
local Q_ROOT_VIS = 30
-- G02: the crown's smoke takes fixed cells (lesson: big cloud balls asked for over 84 and lost the white behind them) and
-- reserves its emitters at set-up, before the bloom's bursts fill the cast's budget.
local Q_CROWN = { name = "qCrown", cell = 56, reserve = 48 } -- Reduced shares one crown emitter: 16 sprites thinned the dome
local Q_BELLY = { name = "qBelly", cell = 56 }
local Q_CURTAIN = { name = "qCurtain", cell = 28 }
local Q_TREE_W = 1.15 -- G02: BranchTree width over its native, so the trunk keeps its 12 across
function Moves.Q(st)
	local reduced = st.quality == "Reduced"
	local fp1 = fpPart(st, 1)
	local centre = onFloor(st, fp1.origin or footOrigin(st))
	local C = st.contactAt
	local rootAt = partTimes(st, 1)
	local nParts = #(st.parts or {})
	local scatterAt = if nParts >= 14 then partTimes(st, 14) else C + 3.1
	local bloomAt = C + 1.0
	local goldAt = scatterAt - 0.4
	local petalTimes = {}
	for k = 1, 12 do
		local pAt = partTimes(st, 1 + k)
		local pfp = fpPart(st, 1 + k)
		petalTimes[k] = { at = pAt, to = onFloor(st, pfp.origin or centre), r = pfp.radius or 13.6 }
	end
	acquireSky(st, bloomAt, goldAt)
	local camera = Workspace.CurrentCamera
	local toCam = if camera then flat(camera.CFrame.Position - centre) else -st.direction
	toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else -Vector3.zAxis
	addSeed(st, "seed", centre + UP * 0.8, st.releaseAt, C, 14, 1.3)
	-- Rework 2 (lead: Q Reduced held the 1.64 s release frame): Reduced draws no charge orb; the seed alone glows.
	if not reduced then
		burst(st, "Energy", "ChargeOrb", { at = function()
			return cameraFacing(sourcePoint(st) or centre)
		end, size = 5, loopFor = math.max(0.3, st.releaseAt - st.windupAt), color = TINT })
	end

	-- Trunk: stacked cylinders (axis X turned up), tapering 12 -> 7, with dark grooves.
	-- Reduced own-part budget (50, lead 2 Dec): Reduced keeps 3 trunk drums without grooves, 6 single-segment roots,
	-- 3 single-segment branches, 8 crown puffs, 8 curtains of 2, and lets the flipbooks carry petals and seeds.
	local trunkN = if reduced then 3 else 5
	local trunk = {}
	-- G02: the trunk and its limbs are one BranchTree mesh; the drums stay as the fallback.
	local tree = kit(st, "BranchTree", BARK, Enum.Material.SmoothPlastic, FIT.ball, { outline = true, outlineColor = UMBER })
	if tree then
		trunkN = 0
	end
	for i = 1, trunkN do
		local p = ownPart(st, Enum.PartType.Cylinder, if i % 2 == 0 then BARK else Color3.fromRGB(70, 54, 44), Enum.Material.SmoothPlastic, Vector3.one, 1)
		trunk[i] = { part = p, groove = if reduced then nil else ownPart(st, Enum.PartType.Block, UMBER, Enum.Material.SmoothPlastic, Vector3.one, 1),
			fallA = hash(i * 5.5) * 2 * math.pi }
	end
	local growTip = blob(st, LEAF_NEON, Enum.Material.Neon, 1)
	-- Roots: arched chains radiating to the rim.
	local roots = {}
	for j = 1, (if reduced then 6 else 8) do
		local a = (j - 1) / (if reduced then 6 else 8) * 2 * math.pi + 0.2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local facing = dir:Dot(toCam)
		local len = if facing > 0.7 then 18 elseif facing > 0.3 then 24 else Q_ROOT_VIS
		local tipP = centre + dir * len
		local skip = blocksCamera(st, tipP + UP * 2, 6)
		local segs = {}
		local tentacle = kit(st, "Tentacle", UMBER, Enum.Material.SmoothPlastic, FIT.ball, { outline = true, outlineColor = BARK })
		if tentacle then
			segs[1] = tentacle -- G02: one Tentacle root lying out to the rim, its curl arching up
		else
			for k = 1, (if reduced then 1 else 2) do
				segs[k] = ownPart(st, Enum.PartType.Block, if k == 2 then BARK else UMBER, Enum.Material.SmoothPlastic, Vector3.one, 1)
			end
		end
		roots[j] = { dir = dir, segs = segs, skip = skip, len = len }
	end
	-- Branches.
	local branches = {}
	for j = 1, (if reduced then 3 else 4) do
		local a = (j - 1) / (if reduced then 3 else 4) * 2 * math.pi + 0.5
		local limb = kit(st, "Tentacle", BARK, Enum.Material.SmoothPlastic, FIT.ball, { outline = true, outlineColor = UMBER })
		local segsB = { limb or ownPart(st, Enum.PartType.Block, BARK, Enum.Material.SmoothPlastic, Vector3.one, 1) }
		if not reduced and not limb then
			segsB[2] = ownPart(st, Enum.PartType.Block, UMBER, Enum.Material.SmoothPlastic, Vector3.one, 1)
		end
		branches[j] = { dir = Vector3.new(math.cos(a), 0, math.sin(a)), y0 = 18 + 6 * hash(j * 3.3), segs = segsB }
	end
	-- Crown puffs (umbrella) and the shaded belly.
	local crown = {}
	-- Rework 1: a tall dome tiered 24 -> 60 (was 35 -> 48), so the lower tiers sit inside the follow frame.
	-- rw1a: at 38 ahead the canopy covered 0.28; it is now a broad weeping dome out to r 33, rim 19 up.
	local rings = if reduced then { { 0, 52, 1 }, { 11, 40, 3 }, { 20, 29, 4 }, { 29, 20, 6 } }
		else { { 0, 53, 1 }, { 8, 45, 3 }, { 15, 36, 4 }, { 22, 27, 6 }, { 29, 19, 8 } }
	for ri, ring in rings do
		for j = 1, ring[3] do
			local a = (j - 1) / ring[3] * 2 * math.pi + ri * 0.4
			-- rw1a: the outer tiers' puffs on the camera side would hang between the camera and the trunk; leave them out.
			if ri >= #rings - 1 and Vector3.new(math.cos(a), 0, math.sin(a)):Dot(toCam) > 0.55 then
				continue
			end
			local glow = (j + ri) % 3 == 0
			table.insert(crown, {
				off = Vector3.new(math.cos(a) * ring[1], ring[2] + (hash(ri * 7 + j) - 0.5) * 3, math.sin(a) * ring[1]),
				size = 14 + 6 * hash(ri * 3 + j) + (if ri >= 4 then 2 else 0),
				part = if glow then blob(st, CORE, Enum.Material.Neon, 1) else smokeBlob(st, if j % 2 == 0 then ROSE else BLOSSOM, { style = Q_CROWN, n = 2, spread = 0.22 }),
				base = if glow then CORE elseif j % 2 == 0 then ROSE else BLOSSOM,
				glow = glow,
				fly = Vector3.new(math.cos(a), 0.35, math.sin(a)),
			})
		end
	end
	local BELLY = Color3.fromRGB(170, 72, 110) -- rework 1: a shaded rose underside (the dark is the trunk and roots)
	local belly = smokeBlob(st, BELLY, { n = 5, spread = 0.3, style = Q_BELLY })
	-- Curtains: columns of blossom clusters weeping from the crown edge.
	local curtains = {}
	local nCur = if reduced then 10 else 18
	for j = 1, nCur do
		local a = (j - 0.5) / nCur * 2 * math.pi
		local r = 24 + 9 * hash(j * 4.1)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = centre + dir * r
		if dir:Dot(toCam) < 0.64 and not blocksCamera(st, foot + UP * 10, 7) then -- rework 1: none hang on the camera side
			local clusters = {}
			for k = 1, (if reduced then 2 else 3) do
				-- gate 2: Neon pink rendered hot magenta; blossom bodies are SmoothPlastic, only the lantern tip glows
				local col = if k == 3 then CORE elseif k == 2 then ROSE else BLOSSOM
				clusters[k] = { y = 15 - (k - 1) * (if reduced then 8 else 5.5), part = if k == 3 then blob(st, col, Enum.Material.Neon, 1) else smokeBlob(st, col, { style = Q_CURTAIN }),
					base = col, lantern = k == 3 }
			end
			table.insert(curtains, { dir = dir, r = r, clusters = clusters, seed = hash(j * 9.7) })
		end
	end
	-- Falling petals (one per server petal disc).
	local petals = {}
	for k, pt in petalTimes do
		petals[k] = { pt = pt, part = if reduced then nil else kitBlob(st, "Petal", CORE, Enum.Material.Neon, FIT.flatPetal), spin = hash(k * 6.1) * 6 }
		addRing(st, pt.to, 2, pt.r, pt.at - 0.08, pt.at + 0.22, ROSE)
	end
	-- Seeds flying to the sprout ring at the scatter.
	local seeds = {}
	for i, p in sproutPoints(st, 14) do
		if not reduced then
			table.insert(seeds, { to = onFloor(st, p), part = blob(st, GOLD, Enum.Material.Neon, 1) })
		end
	end
	addRing(st, centre, 6, Q_ROOT_R, C, rootAt + 0.05, BARK) -- the root tear
	addRing(st, centre, 8, fpPart(st, nParts).radius or 40, scatterAt - 0.12, scatterAt + 0.3, GOLD) -- the scatter front

	local flags = {}
	local function once(name, t, at, fn)
		if not flags[name] and t >= at then
			flags[name] = true
			fn()
		end
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.02 then
			return true
		end
		once("land", t, C, function()
			cue("SeedLand", st, centre)
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 3), size = if reduced then 9 else 16, lifetime = 0.25, brightness = 2.4, color = TINT })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(centre), size = 22, lifetime = 3.0, color = TINT_SOIL })
		end)
		once("roots", t, rootAt - 0.04, function()
			cue("RootTear", st, centre)
			for _, root in roots do
				if not root.skip then
					if Species then
						burst(st, SPECIES_LIB, "VineBurst", { at = CFrame.lookAlong(centre + root.dir * Q_ROOT_R * 0.85, root.dir), size = 18, lifetime = 0.9, color = TINT_SOIL })
					end
				end
			end
			burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAlong(centre + UP, UP), size = 26, lifetime = 0.9, color = TINT_SOIL })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 70, lifetime = 1.2, color = TINT_SOIL })
		end)
		once("bloom", t, bloomAt, function()
			cue("Bloom", st, centre + UP * 35)
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 28), size = 46, lifetime = 0.3, brightness = 2.2, color = TINT })
			if Species then
				burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(centre + UP * 28), size = 60, lifetime = 0.9, color = TINT })
				burst(st, SPECIES_LIB, "PetalFall", { at = CFrame.new(centre + UP * 28), size = 80, loopFor = math.max(0.4, goldAt - bloomAt), color = TINT })
			end
		end)
		once("gold", t, goldAt, function()
			cue("Autumn", st, centre + UP * 35)
		end)
		once("scatter", t, scatterAt, function()
			cue("Scatter", st, centre + UP * 30)
			if Species then
				burst(st, SPECIES_LIB, "AutumnScatter", { at = cameraFacing(centre + UP * 28), size = 90, lifetime = 1.4, color = TINT_GOLD })
			end
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(centre + UP * 4), size = 24, lifetime = 1.0, color = TINT_SOIL })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(centre + UP * 3), size = 40, lifetime = 1.6, color = TINT_SOIL })
		end)

		local grow = easeOut(window(t, C, C + 1.0), 2.2)
		local autumn = smooth(window(t, goldAt, goldAt + 0.35))
		local scatter = window(t, scatterAt, scatterAt + 0.65)
		local crumble = smooth(window(t, scatterAt + 0.05, scatterAt + 0.8))
		local gone = smooth(window(t, st.tailUntil - 0.3, st.tailUntil))

		-- Trunk.
		local height = Q_TRUNK * grow
		if tree then
			if height <= 0.05 or crumble >= 1 then
				hideOwn(st, tree)
			else
				-- G02: the BranchTree grows to the trunk's 60; it tips and sinks as it crumbles at the scatter
				local fall = Vector3.new(crumble * 6, -crumble * 18, crumble * 3)
				place(st, tree, CFrame.new(centre + fall) * CFrame.Angles(crumble * 0.35, 0.6, crumble * 0.5),
					Vector3.new(0.622 * Q_TREE_W, 1, 0.541 * Q_TREE_W) * height, crumble * 0.9 + gone)
			end
		end
		for i, seg in trunk do
			local y0 = (i - 1) / trunkN * Q_TRUNK
			local y1 = i / trunkN * Q_TRUNK
			local top = math.min(y1, height)
			local len = top - y0
			if len <= 0.05 or crumble >= 1 then
				hideOwn(st, seg.part)
				if seg.groove then
					hideOwn(st, seg.groove)
				end
			else
				local dia = Q_TRUNK_D * (1 - 0.42 * (y0 / Q_TRUNK))
				local fall = Vector3.new(math.cos(seg.fallA), 0, math.sin(seg.fallA)) * (crumble * (4 + i * 2)) - UP * (crumble * y0 * 0.7)
				local frame = CFrame.new(centre + UP * (y0 + len * 0.5) + fall) * CFrame.Angles(crumble * (hash(i) - 0.5), seg.fallA, math.pi / 2 + crumble * 0.6)
				place(st, seg.part, frame, Vector3.new(len, dia, dia), crumble * 0.9 + gone)
				if seg.groove then
					place(st, seg.groove, frame * CFrame.new(0, 0, dia * 0.47), Vector3.new(len * 0.95, dia * 0.12, 0.8), crumble * 0.9 + gone)
				end
			end
		end
		if grow > 0.01 and grow < 1 then
			place(st, growTip, CFrame.new(centre + UP * height), Vector3.new(6, 3, 6), 0.1)
		else
			hideOwn(st, growTip)
		end
		stamp(st, "trunk", height * (1 - crumble))
		-- Roots: grow out to the rim by part 1, hold, sink in the tail.
		local rootK = math.max(easeOut(window(t, C, rootAt), 2), 0.12 * smooth(window(t, st.releaseAt - 0.02, st.releaseAt + 0.04)))
		local rootSink = smooth(window(t, scatterAt, st.tailUntil))
		for _, root in roots do
			local m = #root.segs
			for k, seg in root.segs do
				if root.skip or rootK <= 0.01 then
					hideOwn(st, seg)
				else
					local function pt(f)
						local r = 5 + (root.len - 5) * f * rootK
						local arch = 4.2 * math.sin(math.pi * math.min(1, f)) * rootK
						return centre + root.dir * r + UP * (arch - 0.6 - rootSink * 3)
					end
					if getmetatable(seg) == Standin then
						local a = pt(0)
						local len = math.max(0.2, (root.len - 5) * rootK)
						local x = UP - root.dir * 0.25
						x = (x - root.dir * x:Dot(root.dir)).Unit
						place(st, seg, CFrame.fromMatrix(a - root.dir * 1.5, x, root.dir, x:Cross(root.dir)), Vector3.new(4.6, len + 2, 3.6),
							math.clamp(rootSink * 0.8 + gone, 0, 1))
					else
						local frame, len = segFrame(pt((k - 1) / m), pt(k / m), root.dir)
						local w = 3.2 - 0.6 * k
						place(st, seg, frame, Vector3.new(w, w * 0.8, len + 0.8), math.clamp(rootSink * 0.8 + gone, 0, 1))
					end
				end
			end
		end
		-- Branches: out over [C + 0.5, C + 1.0].
		local branchK = easeOut(window(t, C + 0.5, bloomAt), 2) * (1 - crumble)
		for _, br in branches do
			local a = centre + UP * br.y0
			local mid = a + br.dir * (12 * branchK) + UP * (6 * branchK)
			local tip = mid + br.dir * (11 * branchK) + UP * (2 * branchK)
			local limb = br.segs[1]
			if getmetatable(limb) == Standin then
				local len = (tip - a).Magnitude
				if branchK <= 0.02 or len < 0.1 then
					hideOwn(st, limb)
				else
					local y = (tip - a) / len
					local x = (UP - y * UP:Dot(y)).Unit
					place(st, limb, CFrame.fromMatrix(a - y * 1.5, x, y, x:Cross(y)), Vector3.new(3.4, len + 2.5, 2.6), gone)
				end
			end
			for k, seg in br.segs do
				if getmetatable(seg) == Standin then
					continue
				end
				local p0, p1 = if k == 1 then a else mid, if k == 1 then mid else tip
				local frame, len = segFrame(p0, p1, br.dir)
				if branchK <= 0.02 or len < 0.1 then
					hideOwn(st, seg)
				else
					local w = if k == 1 then 2.6 else 1.6
					place(st, seg, frame, Vector3.new(w, w, len + 0.6), gone)
				end
			end
		end
		-- Bloom: everything opens at once (overshoot, settle), turns gold, then blows outward and fades.
		local bloom = outBack(window(t, bloomAt - 0.05, bloomAt + 0.25), 1.5)
		local blow = scatter * scatter
		for i, c in crown do
			if bloom <= 0.01 or scatter >= 1 then
				hideOwn(st, c.part)
			else
				local color = if c.glow then lerpColor(CORE, GOLD, autumn) else lerpColor(lerpColor(c.base, GOLD, autumn), AUTUMN, autumn * (i % 2) * 0.6)
				if c.part.Color ~= color then
					c.part.Color = color
				end
				local p = centre + c.off + c.fly * (blow * 34) - UP * (blow * 10)
				local s = c.size * (if reduced then 1.6 else 1) * bloom * (1 - 0.6 * scatter) * (1 - 0.4 * autumn)
				place(st, c.part, CFrame.new(p) * CFrame.Angles(0, i, 0), Vector3.new(s, s * 0.72, s), if c.glow then 0.08 + scatter else scatter)
			end
		end
		if bloom <= 0.01 or scatter >= 0.6 then
			hideOwn(st, belly)
		else
			belly.Color = lerpColor(BELLY, UMBER, autumn)
			place(st, belly, CFrame.new(centre + UP * 23), Vector3.new(56, 9, 56) * (if reduced then 1.15 else 1) * bloom * (1 - 0.35 * autumn), math.clamp(scatter * 1.6, 0, 1))
		end
		for _, cu in curtains do
			for k, cl in cu.clusters do
				local drop = outBack(window(t, bloomAt - 0.02 + k * 0.05, bloomAt + 0.22 + k * 0.05), 1.4)
				if drop <= 0.01 or scatter >= 1 then
					hideOwn(st, cl.part)
				else
					local color = lerpColor(lerpColor(cl.base, GOLD, autumn), AUTUMN, autumn * 0.4 * (k % 2))
					if cl.part.Color ~= color then
						cl.part.Color = color
					end
					local sway = math.sin(t * 1.6 + cu.seed * 6 + k) * 0.8
					local p = centre + cu.dir * (cu.r + sway + blow * 30) + UP * (cl.y + 6 * (1 - drop) - blow * 6)
					local clear = cameraClear(p, 10, 26)
					place(st, cl.part, CFrame.new(p) * CFrame.Angles(0, cu.seed * 6, 0), (if cl.lantern then Vector3.new(4.2, 5.4, 4.2) else Vector3.new(8.5, 11, 8.5)) * (if reduced then 1.3 else 1) * drop * (1 - 0.5 * scatter) * (1 - 0.4 * autumn),
						math.clamp(scatter + (1 - clear), 0, 1))
				end
			end
		end
		stamp(st, "bloom", bloom * (1 - scatter) * 48)
		-- Petals: each falls from the crown to its server disc, tumbling, and bursts on the part frame.
		for k, pe in petals do
			local pt = pe.pt
			local f = window(t, pt.at - 0.55, pt.at)
			if not pe.part then
				-- Reduced: every other petal falls (each disc still bursts)
			elseif f <= 0 or f >= 1 then
				hideOwn(st, pe.part)
			else
				local from = centre + (pt.to - centre) * 0.6 + UP * 26
				local p = from:Lerp(pt.to + UP * 0.8, easeIn(f, 1.5)) + Vector3.new(math.sin(t * 7 + pe.spin) * 1.2, 0, math.cos(t * 6 + pe.spin) * 1.2)
				place(st, pe.part, CFrame.new(p) * CFrame.Angles(t * 5 + pe.spin, t * 3, t * 4), Vector3.new(3.4, 0.5, 2.4), 0)
			end
			once("petal" .. k, t, pt.at, function()
				if Species then
					burst(st, SPECIES_LIB, "PetalBurst", { at = cameraFacing(pt.to + UP * 2.5), size = 2 * pt.r, lifetime = 0.7, color = TINT })
				end
				if not reduced or k % 2 == 0 then
					burst(st, "Energy", "Starburst", { at = cameraFacing(pt.to + UP * 1.5), size = 7, lifetime = 0.18, brightness = 2, color = TINT })
				end
			end)
		end
		-- Seeds: out from the crown to the sprout ring over the scatter's first 0.4 s.
		for _, sd in seeds do
			local f = window(t, scatterAt, scatterAt + 0.4)
			if f <= 0 or f >= 1 then
				hideOwn(st, sd.part)
			else
				local from = centre + UP * 28
				local p = from:Lerp(sd.to, f) + UP * (8 * 4 * f * (1 - f))
				place(st, sd.part, CFrame.new(p), Vector3.one * 1.3, 0)
			end
		end
		return t < st.tailUntil
	end)

	-- Performance: it rears on the hind legs through one long breath (chest and head up, every gill fan spread, the jaw
	-- open), spits with a snap of the head, then stays braced low, head lifting to watch the tree, tail curled.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.06))
		local spit = envelope(t, st.releaseAt - 0.06, st.releaseAt + 0.35, 0.06, 0.25)
		local watch = envelope(t, st.releaseAt + 0.2, st.tailUntil, 0.5, 0.6)
		local breath = math.sin((t - st.windupAt) * 3.2) * 0.5 + 0.5
		pose(motion, "chest", rot(18, 0, 0), load * (1 - spit))
		pose(motion, "head", rot(16 + 4 * breath, 0, 0), load * (1 - spit))
		pose(motion, "gillL", rot(-22, 16, 14), load)
		pose(motion, "gillR", rot(-22, -16, -14), load)
		pose(motion, "jaw", rot(-10 - 8 * breath, 0, 0), load * (1 - spit))
		pose(motion, "foreL", rot(20, 0, 0), load * (1 - spit))
		pose(motion, "foreR", rot(20, 0, 0), load * (1 - spit))
		pose(motion, "tail", rot(-8, 0, 0), load)
		addLift(motion, 0.5 * load * (1 - spit))
		pose(motion, "head", rot(-18, 0, 0), spit)
		pose(motion, "chest", rot(-12, 0, 0), spit)
		pose(motion, "jaw", rot(-30, 0, 0), spit)
		pose(motion, "head", rot(12, 0, 0), watch)
		pose(motion, "tail", rot(0, 26, 0), watch)
		pose(motion, "gillL", rot(10, 24, 12), watch)
		pose(motion, "gillR", rot(10, -24, -12), watch)
	end
end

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
			warn("[S23] " .. tostring(err))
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
	if kind == "CastPulse" and payload.beat == "sprout" and payload.kitId == KIT_ID then
		gardenPulse(payload) -- the hook's garden outlives the cast that planted it
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
	elseif kind == "CasterMove" then
		-- The server Dive: the cone and trench follow its clock (CastAccepted already carries it as abilityKit.movement).
		st.movement = st.movement or payload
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
local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if sky then
			sky.untilAt = -1
			stepSky(serverNow())
		end
		if gardenCount > 0 then
			clearGarden()
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local poseStart = os.clock()
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = petModel(st)
			if model and model.Parent then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	-- The climb eases out after a cast (the next move starts from above if it comes soon).
	for model, l in linger do
		if not model.Parent then
			linger[model] = nil
		elseif S23.frozen then
			continue
		else
			local k = smooth(window(now, l.at, l.at + 0.8))
			if k >= 1 then
				linger[model] = nil
			else
				local motion = petMotions[model]
				if not motion then
					motion = {}
					petMotions[model] = motion
				end
				addLift(motion, l.lift * (1 - k))
			end
		end
	end
	refreshWarnings()
	if not S23.frozen then
		stepSky(now)
	end
	local posed = false
	for model, motion in petMotions do
		local ok, err = pcall(posePet, model, motion)
		if not ok then
			noteError(err)
		end
		posed = true
	end
	if posed then
		local micros = (os.clock() - poseStart) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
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
		-- Law 11 after the layers posed this frame: every pooled mesh of the cast (warnings refreshed per frame).
		local floorY = st.floorY or 0
		for h in st.meshes do
			law11Handle(h, floorY)
		end
		law11Own(st)
		if st.soft then
			Soft.Flush(st.soft, st.t)
		end
		for _, prop in st.props or {} do
			if prop.model then
				prop:SetLaw11(1 - prop:Opacity(st.floorY))
			end
		end
		-- Ends on the cast clock only (G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer.
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			finishState(st)
		end
	end
	if not S23.frozen then
		stepGarden(now)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S23.Start()
	if started then
		return
	end
	started = true
	S23.connections = {}
	RunService:BindToRenderStep("S23SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S23.stopped then
			return
		end
		S23.connections[#S23.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload at module start (v236: sheets requested while the switch is off warm when it turns on).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" },
			{ "Energy", "ChargeOrb" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" },
			{ "Impact", "FissureLine" }, { "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" }, { "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, name in { "PetalBurst", "SeedFluff", "VineBurst", "PetalFall", "AutumnScatter" } do
				table.insert(list, { SPECIES_LIB, name })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S23.Debug()
	local live = {}
	for id, st in casts do
		local n = 0
		for _ in st.meshes do
			n += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, meshes = n, flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	return { stats = stats, live = live, garden = gardenCount, sky = sky ~= nil, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S23 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S23.WaitFreeze(slot, field, offset, kind, timeout)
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
		S23.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S23.Thaw()
	S23.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the garden) and require a fresh clone.
function S23.Stop()
	S23.stopped = true
	RunService:UnbindFromRenderStep("S23SpeciesLayers")
	for _, c in S23.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	clearGarden()
	if sky then
		sky.untilAt = -1
		stepSky(serverNow())
	end
end

function S23.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S23.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S23StudioBridge")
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

function S23.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S23.ResetStats()
	stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
	return true
end

-- Studio bench: re-pose cost of n S23 bodies (CloudseedRig clones, else atlas bodies) with a full cast pose.
function S23.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("CloudseedRig")
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = if template then template:Clone() else Rig.Build(KIT_ID)
		m:SetAttribute("SpeciesId", KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { lift = 3 }
			pose(motion, "chest", rot(18, 0, 0), 1)
			pose(motion, "head", rot(16, -10, 0), 1)
			pose(motion, "jaw", rot(-25, 0, 0), 1)
			pose(motion, "gillL", rot(-22, 16, 14), 1)
			pose(motion, "gillR", rot(-22, -16, -14), 1)
			pose(motion, "foreL", rot(20, 0, 0), 1)
			pose(motion, "foreR", rot(20, 0, 0), 1)
			pose(motion, "tail", rot(0, 26, 0), 1)
			posePet(m, motion)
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

S23.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S23StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S23StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S23[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S23.Start()

return S23
