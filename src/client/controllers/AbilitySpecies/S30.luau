--!nonstrict
-- S30 Macewing species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s30-1130).
--
-- Kit: Shared.Pets.AbilityKits.S30 (roster-1 "S30 Macewing": winged warrior with a mace, Tier 3, Heavy). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: the gold flanged mace
-- (cast geometry, built here and handed from cast to cast per caster), the hero meshes (VfxMeshPool), the Niagara
-- layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in Shared.Vfx.S30MacewingNiagara)
-- and the cast performance of the pet body (MacewingRig, the skinned rig from rebuild b04, on the S13 bone seam; the
-- AtlasPetRig raptor body as the fallback). The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S30 only carries its mace in that clip's casting hand.
--
-- Template: S50 Sevenbell (atlas re-pose at Character+2, prop on the hand and the pet). Plumbing (gating, CastFX
-- subscription, cast clock, pools, warning fade, layer log, Studio entry points, cleanup at End) follows S50; the
-- per-part law 11 pass follows S13 (batch 1, B7: a part's column is tested at no lower than the floor).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S30". Every other cast is ignored.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at and sweeps,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on
-- the cast clock only (G19).
-- Ownership in motion: the mace follows the caster's grip every frame (the pet's talons, between the LegL and LegR
-- toes; the avatar's right hand); a thrown mace leaves it at release and flies the server's sweep front; the Q's
-- meteor mace and every planted piece land at their server positions.
--
-- Performance channels (batch 2 rule): every pose is keyed by anatomical channel through CHANNELS, so a rebuilt rig
-- for S30 (rebuild batch b04) is a map edit. Hook (crit + fromAbove): each move ends with the falcon climbing and its
-- last hit coming down from above; a gold crit star marks each from-above strike.
--
-- Studio test entry: S30.Debug(), S30.WaitFreeze(...), S30.Bench(n, frames), S30.Stats (gate tool conventions).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S30 = {}

local KIT_ID = "S30"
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
-- legacy-29 p4: the E stoop double, its pull-up spread and the Q rider are copies of the caster's live S30 companion.
local Rig = optional(controllers, "AbilityRigDouble")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
-- The species bakes (Shared.Vfx.S30MacewingNiagara, generated from the bake manifest) are registered as
-- AbilityLibrary.Macewing at module start (the S12 pattern); absent until the bake lands, so species bursts skip.
local SPECIES_LIB = "Macewing"
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S30MacewingNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[SPECIES_LIB] = lib[SPECIES_LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 247, 218) -- gold-white
local GOLD = Color3.fromRGB(252, 180, 40) -- mace gold (Neon reads it lighter; kept off lemon yellow)
local GOLD_DEEP = Color3.fromRGB(206, 132, 18)
local GOLD_LIGHT = Color3.fromRGB(255, 228, 140)
local STORM = Color3.fromRGB(52, 58, 70) -- storm grey (palette dark)
local STORM_MID = Color3.fromRGB(92, 100, 116)
local STORM_LIGHT = Color3.fromRGB(150, 158, 172)
local COPPER = Color3.fromRGB(222, 112, 42) -- Tier 3 third accent: the meteor's leading edge
local TINT = { emissive = GOLD, core = CORE, dark = STORM }
local TINT_COPPER = { emissive = COPPER, core = CORE, dark = STORM }
local TINT_STORM = { emissive = STORM_LIGHT, core = CORE, dark = STORM }

-- ── Performance channels → atlas raptor groups (a rebuilt rig is a map edit) ─────────────────────
local CHANNELS = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
}
S30.CHANNELS = CHANNELS
local GROUP_CHANNEL = {} -- atlas group name -> channel
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end
-- MacewingRig (skinned body-plan rig, 23 bones). Each channel: { { bone, weight } }. Bones BodyPlanPose drives
-- (profile.drives: Body, NeckMid, Head, WingL/R, WristL/R, LegL/R, FootL/R, TailFan) take the delta multiplied onto
-- its pose; any other bone is written absolutely and reset when no cast poses it. The climb (motion.lift) rides the
-- spine channel as a translation on Body.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	jaw = {}, -- no jaw bone on MacewingRig (the beak is rigid)
	wingL = { { "WingL", 0.7 }, { "WristL", 0.3 } },
	wingR = { { "WingR", 0.7 }, { "WristR", 0.3 } },
	legL = { { "LegL", 0.7 }, { "FootL", 0.3 } },
	legR = { { "LegR", 0.7 }, { "FootR", 0.3 } },
	tail = { { "TailFan", 1 } },
}
S30.BONE_MAP = BONE_MAP
local TALON_BONES = { "TalonGripL", "TalonGrip" } -- the mace mounts between them

local casts = {} -- castId -> state
local holders = {} -- casterKey -> mace holder
local linger = setmetatable({}, { __mode = "k" }) -- pet model -> { lift, at } (the climb eases out after a cast)
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, law11Faded = 0 }
S30.Stats = stats
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S30/audio-cues.md lists the cues) ───────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S30.SetAudioHook(fn)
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
		beamHolder.Name = "S30BeamAnchors"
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

-- ── Props: the mace and the Q's rider (cast geometry, studded gold brick) ────────────────────────
-- Local frame of the mace: the grip at the origin, the handle along +Y, the flanged head on top. 1 unit = 1 stud at
-- k = 1 (6.6 studs pommel to crown).
local Z90 = CFrame.Angles(0, 0, math.pi / 2)
local MACE_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(MACE_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Handle", Enum.PartType.Cylinder, Vector3.new(4.3, 0.42, 0.42), CFrame.new(0, 1.6, 0) * Z90, GOLD_DEEP, Enum.Material.Metal)
	add("Pommel", Enum.PartType.Ball, Vector3.one * 0.66, CFrame.new(0, -0.6, 0), GOLD, Enum.Material.Metal)
	add("WrapA", Enum.PartType.Cylinder, Vector3.new(0.18, 0.54, 0.54), CFrame.new(0, -0.15, 0) * Z90, STORM, Enum.Material.SmoothPlastic)
	add("WrapB", Enum.PartType.Cylinder, Vector3.new(0.18, 0.54, 0.54), CFrame.new(0, 0.45, 0) * Z90, STORM, Enum.Material.SmoothPlastic)
	add("Collar", Enum.PartType.Cylinder, Vector3.new(0.32, 0.86, 0.86), CFrame.new(0, 3.6, 0) * Z90, GOLD_LIGHT, Enum.Material.Metal)
	add("Head", Enum.PartType.Ball, Vector3.one * 1.8, CFrame.new(0, 4.55, 0), GOLD, Enum.Material.Metal)
	for i = 0, 5 do
		local a = i * 60
		add("Flange" .. i, Enum.PartType.Block, Vector3.new(0.24, 2.1, 0.95), CFrame.new(0, 4.55, 0) * rot(0, a, 0) * CFrame.new(0, 0, -0.95), GOLD_LIGHT, Enum.Material.Metal)
		add("Edge" .. i, Enum.PartType.Block, Vector3.new(0.26, 1.7, 0.16), CFrame.new(0, 4.55, 0) * rot(0, a, 0) * CFrame.new(0, 0, -1.44), GOLD, Enum.Material.Neon, true)
		add("Stud" .. i, Enum.PartType.Cylinder, Vector3.new(0.16, 0.3, 0.3), CFrame.new(0, 4.55, 0) * rot(0, a + 30, 0) * CFrame.new(0, 0.55, -0.82) * CFrame.Angles(0, math.pi / 2, 0), GOLD_LIGHT, Enum.Material.Metal)
	end
	add("Crown", Enum.PartType.Block, Vector3.new(0.5, 0.9, 0.5), CFrame.new(0, 5.75, 0) * rot(0, 45, 0), GOLD_LIGHT, Enum.Material.Neon, true)
	add("CrownCap", Enum.PartType.Ball, Vector3.one * 0.42, CFrame.new(0, 6.2, 0), CORE, Enum.Material.Neon, true)
end
local MACE_HEAD = Vector3.new(0, 4.55, 0)
local MACE_TOP = 6.4
local MACE_BOTTOM = -0.95
local MACE_LENGTH = MACE_TOP - MACE_BOTTOM -- 7.35 at k = 1

-- F4 chunk B (soft-hero retrofit): the mace as kit meshes in MACE_PARTS' frame: the Mace body (Metal, heats to Neon),
-- its inverted-hull outline and the MaceGlow inlay (the Neon flange edges and crown). Prop.new uses these once the
-- templates have loaded and falls back to MACE_PARTS before that or if a load fails.
local MACE_MESH = nil
local OUTLINE_DARK = Color3.fromRGB(16, 12, 26)
do
	local AssetService = game:GetService("AssetService")
	local okKit, Kit = pcall(function()
		return require(SharedFolder:WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	local body = okKit and Kit.Get("Mace")
	local glow = okKit and Kit.Get("MaceGlow")
	if body and glow then
		task.spawn(function()
			local function load(id)
				local ok, part = pcall(function()
					return AssetService:CreateMeshPartAsync(id)
				end)
				return if ok and typeof(part) == "Instance" then part else nil
			end
			local bodyPart, hullPart, glowPart = load(body.meshId), load(body.outlineMeshId), load(glow.meshId)
			if not (bodyPart and hullPart and glowPart) then
				return
			end
			-- Studs per normalised unit at k = 1: the pommel-to-crown anchors span MACE_LENGTH.
			local L = MACE_LENGTH / (body.anchors.crown.Y - body.anchors.pommel.Y)
			local gL = L * glow.anchors.bodyScale.X
			local centre = -body.pivot * L -- the body's bounding-box centre from the grip
			MACE_MESH = {
				{ name = "MaceBody", template = bodyPart, size = body.nativeSize * L, cf = CFrame.new(centre), color = GOLD, material = Enum.Material.Metal, head = MACE_HEAD - centre },
				{ name = "MaceOutline", template = hullPart, size = body.outlineNativeSize * L, cf = CFrame.new(centre + body.outlineOffset * L), color = OUTLINE_DARK, material = Enum.Material.SmoothPlastic, hull = true },
				{ name = "MaceGlow", template = glowPart, size = glow.nativeSize * gL, cf = CFrame.new(-glow.pivot * gL), color = GOLD, material = Enum.Material.Neon, glow = true },
			}
		end)
	end
end

-- The Q rider: a storm-grey brick falcon with gold-rimmed wings, wings swept up, perched on the pommel.
-- Local frame: feet at the origin, facing -Z, up +Y.
local RIDER_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(RIDER_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Body", Enum.PartType.Block, Vector3.new(1.3, 1.5, 2.6), CFrame.new(0, 1.3, 0) * rot(-20, 0, 0), STORM_MID, Enum.Material.SmoothPlastic)
	add("Chest", Enum.PartType.Block, Vector3.new(1.1, 1.1, 0.9), CFrame.new(0, 1.2, -0.95) * rot(-20, 0, 0), STORM_LIGHT, Enum.Material.SmoothPlastic)
	add("Head", Enum.PartType.Ball, Vector3.one * 1.0, CFrame.new(0, 2.35, -1.25), STORM, Enum.Material.SmoothPlastic)
	add("Beak", Enum.PartType.Block, Vector3.new(0.3, 0.3, 0.55), CFrame.new(0, 2.25, -1.85) * rot(-25, 0, 0), GOLD, Enum.Material.Neon, true)
	add("Tail", Enum.PartType.Block, Vector3.new(0.9, 0.2, 1.8), CFrame.new(0, 0.9, 1.9) * rot(18, 0, 0), STORM, Enum.Material.SmoothPlastic)
	for _, s in { -1, 1 } do
		local tag = if s < 0 then "L" else "R"
		add("Wing" .. tag, Enum.PartType.Block, Vector3.new(3.6, 0.26, 1.7), CFrame.new(s * 2.2, 2.2, 0.3) * rot(0, s * -12, s * 38), STORM_MID, Enum.Material.SmoothPlastic)
		add("WingTip" .. tag, Enum.PartType.Block, Vector3.new(2.4, 0.22, 1.2), CFrame.new(s * 4.6, 3.95, 0.8) * rot(0, s * -22, s * 52), STORM, Enum.Material.SmoothPlastic)
		add("Rim" .. tag, Enum.PartType.Block, Vector3.new(5.6, 0.3, 0.2), CFrame.new(s * 3.2, 3.1, -0.35) * rot(0, s * -14, s * 44), GOLD, Enum.Material.Neon, true)
		add("Talon" .. tag, Enum.PartType.Block, Vector3.new(0.25, 0.6, 0.25), CFrame.new(s * 0.35, 0.3, -0.2), GOLD, Enum.Material.Neon, true)
	end
end

-- The E stoop double: a storm-grey brick falcon in a stoop (wings folded back along the body, gold-rimmed), facing -Z,
-- origin at the body centre. Mid storm grey with gold rims, so its dark is the palette's and its edges are lit.
local STOOP_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(STOOP_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Body", Enum.PartType.Block, Vector3.new(1.4, 1.3, 3.6), CFrame.new(0, 0, 0), STORM_MID, Enum.Material.SmoothPlastic)
	add("Chest", Enum.PartType.Block, Vector3.new(1.2, 1.1, 1.2), CFrame.new(0, -0.15, -1.5), STORM_LIGHT, Enum.Material.SmoothPlastic)
	add("Head", Enum.PartType.Ball, Vector3.one * 1.1, CFrame.new(0, 0.25, -2.3), STORM, Enum.Material.SmoothPlastic)
	add("Beak", Enum.PartType.Block, Vector3.new(0.34, 0.34, 0.7), CFrame.new(0, 0.1, -3.0) * rot(-20, 0, 0), GOLD, Enum.Material.Neon, true)
	add("Tail", Enum.PartType.Block, Vector3.new(0.9, 0.22, 2.0), CFrame.new(0, 0.15, 2.6) * rot(8, 0, 0), STORM, Enum.Material.SmoothPlastic)
	for _, sgn in { -1, 1 } do
		local tag = if sgn < 0 then "L" else "R"
		add("Wing" .. tag, Enum.PartType.Block, Vector3.new(1.3, 0.28, 4.4), CFrame.new(sgn * 0.95, 0.35, 0.9) * rot(0, sgn * -8, sgn * 14), STORM_MID, Enum.Material.SmoothPlastic)
		add("Primaries" .. tag, Enum.PartType.Block, Vector3.new(0.9, 0.24, 2.4), CFrame.new(sgn * 1.25, 0.45, 3.3) * rot(0, sgn * -14, sgn * 18), STORM, Enum.Material.SmoothPlastic)
		add("Rim" .. tag, Enum.PartType.Block, Vector3.new(0.22, 0.3, 4.8), CFrame.new(sgn * 1.62, 0.5, 1.0) * rot(0, sgn * -8, sgn * 14), GOLD, Enum.Material.Neon, true)
		add("Talon" .. tag, Enum.PartType.Block, Vector3.new(0.3, 0.7, 0.3), CFrame.new(sgn * 0.4, -0.85, -0.9) * rot(30, 0, 0), GOLD, Enum.Material.Neon, true)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S30Maces"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local Prop = {}
Prop.__index = Prop

function Prop.new(specs, name, scale)
	if specs == MACE_PARTS and MACE_MESH then
		specs = MACE_MESH
	end
	local self = setmetatable({ parts = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), glow = -1, alpha = -1, hot = 0 }, Prop)
	local model = Instance.new("Model")
	model.Name = name
	for _, spec in specs do
		local p
		if spec.template then
			p = spec.template:Clone()
		else
			p = Instance.new("Part")
			p.Shape = spec.shape
		end
		p.Name = spec.name
		p.Color = spec.color
		p.Material = spec.material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		table.insert(self.parts, p)
	end
	model.Parent = propParent()
	self.model = model
	self:SetScale(scale or 1)
	return self
end

function Prop:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	for i, spec in self.specs do
		self.parts[i].Size = spec.size * k
	end
	self:PivotTo(self.frame, true)
end

function Prop:PivotTo(frame, force)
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
	Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Prop:Point(localPoint)
	return self.frame * (localPoint * self.scale)
end

function Prop:Head()
	return self:Point(MACE_HEAD)
end

function Prop:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - self.glow) < 0.02 then
		return
	end
	self.glow = g
	for i, spec in self.specs do
		if spec.glow then
			self.parts[i].Color = spec.color:Lerp(CORE, g)
		end
	end
end

function Prop:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	a = math.max(clamp01(a), self.law11 or 0)
	if math.abs(a - self.alpha) < 0.02 then
		return
	end
	self.alpha = a
	for i, p in self.parts do
		-- an inverted hull renders only while it and its body are opaque (MeshKit outline rule)
		p.Transparency = if self.specs[i].hull and a > 0.25 then 1 else a
	end
end

-- Law 11: inside a live enemy warning the prop keeps at most the warning opacity (held, thrown or planted).
function Prop:SetLaw11(alpha)
	alpha = clamp01(alpha)
	if math.abs(alpha - (self.law11 or 0)) < 0.02 then
		return
	end
	local base = self.baseAlpha or math.max(self.alpha, 0)
	self.law11 = alpha
	self.alpha = -1
	self:SetAlpha(base)
end

-- Hot: the gold heats to glowing Neon (a thrown or falling mace reads as a hero) with a smear Trail off the head.
function Prop:SetHot(hot, color)
	hot = clamp01(hot)
	if math.abs(hot - self.hot) < 0.03 then
		return
	end
	self.hot = hot
	for i, spec in self.specs do
		if not spec.glow and spec.material == Enum.Material.Metal then
			local p = self.parts[i]
			p.Material = if hot > 0.5 then Enum.Material.Neon else Enum.Material.Metal
			p.Color = spec.color:Lerp(color or GOLD_LIGHT, hot * 0.8)
		end
	end
	if hot > 0.05 and not self.trail then
		local head = if self.specs[1].head then self.parts[1] else self.parts[6] or self.parts[1]
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "SmearA", "SmearB"
		a0.Parent, a1.Parent = head, head
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.22
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(CORE, GOLD)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		trail.Parent = head
		self.trail, self.smear = trail, { a0, a1 }
	end
	if self.trail then
		self.trail.Enabled = hot > 0.05
		local half = 1.5 * self.scale
		local off = (self.specs[1].head or Vector3.zero) * self.scale
		self.smear[1].Position = off + Vector3.new(0, -half, 0)
		self.smear[2].Position = off + Vector3.new(0, half, 0)
	end
end

function Prop:Opacity(floorY)
	-- Law 11 for a prop: the lowest warning factor over its parts, tested at any height (S50 batch 1 fix), each part's
	-- height held inside the 0-36 band over the cast floor when one is given (a 40-long planted mace).
	local o = 1
	for _, p in self.parts do
		local pos = p.Position
		if floorY then
			pos = Vector3.new(pos.X, math.clamp(pos.Y, floorY, floorY + 36), pos.Z)
		end
		o = math.min(o, warningOpacity(pos, true), probeFactor(p))
		if o < 1 then
			break
		end
	end
	return o
end

function Prop:Destroy()
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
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

local function petModel(st)
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
		st.model = model
	end
	return model
end

-- The talon point: MacewingRig's TalonGripL/TalonGrip bones (posed), else the mean of the atlas LegL and LegR toes, so
-- the mace rides the posed feet.
local function talonPoint(model)
	if not model then
		return nil
	end
	local found, sum0 = 0, Vector3.zero
	for _, name in TALON_BONES do
		local bone = model:FindFirstChild(name, true)
		if bone and bone:IsA("Bone") then
			sum0 += bone.TransformedWorldCFrame.Position
			found += 1
		end
	end
	if found > 0 then
		return sum0 / found
	end
	local art = model:FindFirstChild("BlockArt")
	if not art then
		return nil
	end
	local sum, n = Vector3.zero, 0
	for _, ch in { "legL", "legR" } do
		local folder = art:FindFirstChild(CHANNELS[ch])
		if folder then
			for _, part in folder:GetChildren() do
				if part:IsA("BasePart") and (part.Name == "Spread Toe" or part.Name == "Heel") then
					sum += part.Position
					n += 1
				end
			end
		end
	end
	return if n > 0 then sum / n else nil
end

-- Mace frame at the grip: in the talons (pet, handle forward and down) or the right fist (avatar, handle forward).
local function gripFrame(st)
	if st.kind == "pet" then
		local model = petModel(st)
		if not model or not model.Parent then
			return nil
		end
		local basis = model:GetPivot() -- skinned rigs may have no PrimaryPart
		local talon = talonPoint(model) or (basis * Vector3.new(0, -2.4, -0.4))
		return CFrame.new(talon) * basis.Rotation * rot(-100, 0, 0) * CFrame.new(0, -0.3, 0)
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		-- Same point as PetController.GetSocket(userId, "Hand"), so the mace rides the universal clip's casting hand.
		return hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0) * rot(-90, 0, 0)
	end
	return nil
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
		local socket = findAttachment(petModel(st), name or "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
	end
	local root = casterRoot(st)
	return root and root.Position
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S30BeamAnchors" } do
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

-- ── Mace holders: one mace per caster, handed from cast to cast so an M1 string never blinks ─────
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function holderFor(st)
	local key = casterKey(st)
	local h = holders[key]
	if h and h.mace.model then
		h.owner = st.castId
		h.releasedAt = nil
		return h
	end
	h = { key = key, mace = Prop.new(MACE_PARTS, "MacewingMace", if st.kind == "pet" then 0.9 else 0.72), owner = st.castId }
	h.mace:SetAlpha(0)
	holders[key] = h
	return h
end

local function releaseHolder(st, linger)
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		h.releasedAt = serverNow() + (linger or 0.6)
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

-- ── Cast performance: the skinned MacewingRig (S13's seam on HaildrumRig) ───────────────────────────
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

-- ── Rig doubles (legacy-29 p4, 11 Dec) ───────────────────────────────────────────────────────────
-- A falcon double is a frozen AbilityRigDouble copy of the caster's own S30 companion (MacewingRig, its own texture),
-- posed from the rest pose by a channel motion through BONE_MAP (the same bone math as reposeBones), behind Prop's
-- interface (SetAlpha, SetGlow, SetScale, PivotTo, SetLaw11, Opacity, Destroy), so the move code is unchanged.
-- `scale` stays the Prop recipe's scale (the move code places the double's mace from it); the copy's own size comes
-- from `len` studs nose to tail (or wingtip to wingtip with `span`) per unit of recipe scale. `centre` puts the frame
-- at the body centre (the stoop recipe's origin) rather than the feet (the rider recipe's).
local RigProp = {}
RigProp.__index = RigProp
local GLOW_TINT = Color3.fromRGB(255, 214, 120)

local function restPose(model, motion)
	local rig = boneRigOf(model)
	if not rig then
		return nil
	end
	local want = {}
	for channel, entries in rig.map do
		local d = motion[channel]
		if d then
			for _, entry in entries do
				local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
				want[entry.bone] = entry.inv * delta.Rotation * entry.basis
			end
		end
	end
	local out = {}
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") then
			out[b.Name] = b.Transform:Inverse() * (want[b] or CFrame.identity)
		end
	end
	return out
end

function RigProp.new(st, name, scale, motion, opts)
	if not Rig then
		return nil
	end
	local model = petModel(st) or companionModel(st.userId)
	if not model or not model.Parent then
		return nil
	end
	local okPose, poseMap = pcall(restPose, model, motion or {})
	local ok, d = pcall(Rig.FromCompanion, model, { name = name, parent = propParent(), pose = okPose and poseMap or nil })
	if not ok or not d then
		return nil
	end
	-- Facing: the companion's nose in its root frame (a rig not built facing -Z would fly sideways, G07 S41).
	local fix = CFrame.identity
	local root = model.PrimaryPart
	local head, tail
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") then
			if b.Name == "Head" then
				head = b
			elseif b.Name == "TailFan" then
				tail = b
			end
		end
	end
	if root and head and tail then
		local v = root.CFrame.Rotation:VectorToObjectSpace(head.WorldPosition - tail.WorldPosition)
		v = Vector3.new(v.X, 0, v.Z)
		if v.Magnitude > 0.05 then
			fix = CFrame.lookAlong(Vector3.zero, v.Unit):Inverse()
		end
	end
	local self = setmetatable({ d = d, model = d.model, fix = fix, opts = opts, scale = 0, frame = CFrame.new(0, -4096, 0),
		glow = -1, alpha = -1, parts = {}, sa = {} }, RigProp)
	for _, e in d.parts do
		table.insert(self.parts, e.part)
		local sa = e.part:FindFirstChildWhichIsA("SurfaceAppearance")
		if sa then
			table.insert(self.sa, sa)
		end
	end
	self:SetScale(scale)
	return self
end

function RigProp:SetScale(k)
	-- Rescale in 6% steps (ScaleTo is costly per frame; S20 herd rule).
	if self.scale > 0 and math.abs(k - self.scale) < 0.06 * self.scale then
		return
	end
	self.scale = k
	local per = self.opts.len or self.opts.span
	self.k = per * k / math.max(0.5, self.d.across)
	self:PivotTo(self.frame, true)
end

function RigProp:PivotTo(frame, force)
	if not force and frame == self.frame then
		return
	end
	self.frame = frame
	local drop = if self.opts.centre then CFrame.new(0, -self.d.height * self.k * 0.5, 0) else CFrame.identity
	Rig.Place(self.d, frame * drop * self.fix, self.k)
end

function RigProp:Point(localPoint)
	return self.frame * (localPoint * self.scale)
end

-- Glow: the falcon's own texture warms toward gold (SurfaceAppearance.Color tints it; no extra parts).
function RigProp:SetGlow(g)
	g = clamp01(g)
	if math.abs(g - self.glow) < 0.04 then
		return
	end
	self.glow = g
	local c = Color3.new(1, 1, 1):Lerp(GLOW_TINT, g)
	for _, sa in self.sa do
		pcall(function()
			sa.Color = c
		end)
	end
end

function RigProp:SetHot() end

function RigProp:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	a = math.max(clamp01(a), self.law11 or 0)
	if math.abs(a - self.alpha) < 0.02 then
		return
	end
	self.alpha = a
	Rig.SetAlpha(self.d, a)
end

RigProp.SetLaw11 = Prop.SetLaw11
RigProp.Opacity = Prop.Opacity

function RigProp:Destroy()
	if self.model then
		Rig.Destroy(self.d)
		self.model = nil
	end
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

-- The hook in the body: from contact on, the falcon climbs (lift eases up to `height`) and beats its wings, so every
-- move ends higher than it started. The climb eases back down after the cast (linger).
local function climb(st, t, motion, height, from)
	local k = easeOut(window(t, from or st.contactAt, st.tailUntil - 0.1), 2)
	if k > 0 then
		addLift(motion, height * k)
		wingBeat(motion, t, 2.6, 26 * (1 - 0.4 * k), k)
		pose(motion, "legL", rot(-18, 0, 0), k)
		pose(motion, "legR", rot(-18, 0, 0), k)
		pose(motion, "tail", rot(-12, 0, 0), k)
	end
	st.liftNow = height * k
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
	if st.kind == "pet" and st.model and (st.liftNow or 0) > 0.05 then
		linger[st.model] = { lift = st.liftNow, at = serverNow() }
	end
	releaseHolder(st, if st.slot == "M1" then 0.7 else 0.35)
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
-- A flat ring on the floor that expands from r0 to r1 between t0 and t1 and fades.
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or GOLD, outline = true, outlineColor = STORM,
		size = Vector3.new(1, 0.104, 1) * 2 * r0 })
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
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(math.clamp(k ^ 1.6, 0, 1))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The crit star (the hook made visible): a gold-white comic star over each from-above strike, a copper rim star
-- behind it, popping in 0.06 s and fading over 0.4 s. Camera facing.
local function critStar(st, position, size)
	stamp(st, "critStar", size)
	cue("CritFromAbove", st, position)
	local back = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = COPPER, outline = false, size = Vector3.new(1, 0.935, 0.125) * size * 1.25 })
	local front = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1, 0.935, 0.125) * size })
	local t0 = st.t
	burst(st, "Energy", "Starburst", { at = cameraFacing(position), size = size * 1.6, lifetime = 0.45, brightness = 2.2 })
	addLayer(st, function(t)
		local k = window(t, t0, t0 + 0.46)
		local pop = easeOut(window(t, t0, t0 + 0.06), 2)
		local s = size * (0.5 + 0.5 * pop) * (1 + 0.15 * k)
		local face = cameraFacing(position) * rot(0, 180, k * 40)
		if back then
			show(back, face * CFrame.new(0, 0, 0.3), Vector3.new(1, 0.935, 0.125) * s * 1.25, math.clamp(0.15 + k * 1.1, 0, 1))
		end
		if front then
			show(front, face, Vector3.new(1, 0.935, 0.125) * s, math.clamp(k * 1.2, 0, 1))
		end
		if k >= 1 then
			free(st, back)
			free(st, front)
			return false
		end
		return true
	end)
end

-- A dented gold shock plate on the floor: a studded slab punched 0.6 into the floor with a gold rim ring and a
-- storm-grey dust skirt.
local function shockPlate(st, center, radius, t0, life)
	local slab = mesh(st, "BrickStudSlab", { material = Enum.Material.Metal, color = GOLD_DEEP, outline = true, outlineColor = STORM,
		size = Vector3.new(radius * 1.2, radius * 0.24, radius * 1.2) })
	local rim = groundRing(st, center, radius * 0.4, radius, t0, t0 + 0.32, GOLD, 1.1)
	local yaw = hash(center.X + center.Z) * 90
	local burstDone = false
	addLayer(st, function(t)
		if t < t0 then
			hide(slab)
			return true
		end
		local k = window(t, t0, t0 + life)
		local dent = easeOut(window(t, t0, t0 + 0.08), 2)
		if slab then
			slab:SetSize(Vector3.new(radius * 1.2, radius * 0.24, radius * 1.2))
			slab:PivotTo(CFrame.new(center + UP * (0.25 - 0.6 * dent)) * rot(0, yaw, 0))
			slab:SetTransparency(math.clamp(smooth(window(k, 0.55, 1)), 0, 1))
			stamp(st, "shockPlate", radius * (1 - k))
		end
		if not burstDone then
			burstDone = true
			cue("PlateDent", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = radius * 2.1, lifetime = 0.5, color = TINT })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(center), size = radius * 1.8, lifetime = 0.8, color = TINT_STORM })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(center + UP * 1.5), size = radius * 1.1, lifetime = 0.5 })
			end
		end
		local alive = rim(t)
		if k >= 1 then
			free(st, slab)
			return alive
		end
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Mace swing. Beats 1 and 2: swings from the left and the right; each throws a gold crescent arc 12 tall (a
-- gold-white core inside a gold body over a storm-grey haze) across the fan and lands a dented shock plate. Beat 3
-- (finisher): the overhead chop from above (crit): a vertical arc 16 tall comes down onto a dented plate at the target.
function Moves.M1(st)
	local holder = holderFor(st)
	st.holder = holder
	local beat = st.beat or 1
	local finisher = st.finisher
	local side = if beat == 2 then -1 else 1 -- 1: from the left (sweeps to the right), -1: from the right
	local fp = st.footprint or {}
	local origin = footOrigin(st)
	local casterAt = st.origin or origin
	local dir = st.direction
	local right = rightOf(dir)
	local reach = if finisher then (fp.radius or 14.4) else (fp.radius or 27)
	local travelEnd = st.contactAt + (if finisher then 0.06 else 0.16)
	local fadeEnd = math.min(st.tailUntil, travelEnd + (if finisher then 0.42 else 0.26))
	local arcHeight = if finisher then 17 else 15
	local tilt = 45
	-- Side swings: the tilted crescent's tips span arcHeight vertically. Finisher: a crescent 30 across facing the
	-- camera, bulge down (CrescentThick: its leading edge 0.70 x chord below the pivot, its tips 0.26 x chord below).
	local chord = if finisher then 30 else 22
	local plateAt = if finisher then origin else (casterAt + dir * reach * 0.62)
	plateAt = floorBelow(plateAt)

	local haze = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = STORM, outline = false, transparency = 1 })
	local outer = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = if finisher then GOLD else GOLD_LIGHT, outline = true, outlineColor = GOLD_DEEP, transparency = 1 })
	local inner = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	local colCore = if finisher then mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }) else nil
	local colBody = if finisher then mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = GOLD_DEEP, transparency = 1 }) else nil
	local plated = false
	local swung = false
	addLayer(st, function(t)
		-- The mace: carried in the grip, swung through the strike (it turns about the grip's forward axis).
		local grip = gripFrame(st)
		if grip and holder.owner == st.castId then
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.25)
			local swing = if finisher then rot(-70 * load + 80 * strike, 0, 0) else rot(-50 * load + 60 * strike, side * 12 * (load - strike), 0)
			holder.mace:SetAlpha(0)
			holder.mace:PivotTo(grip * swing)
			holder.mace:SetGlow(envelope(t, st.releaseAt - 0.12, st.releaseAt + 0.25, 0.08, 0.2))
		end
		if t >= st.releaseAt - 0.02 and not swung then
			swung = true
			cue(if finisher then "MaceChop" else "MaceSwing", st, casterAt)
			if holder.mace.model then
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(holder.mace:Head()), size = if finisher then 9 else 6, lifetime = 0.25 })
			end
		end
		if t < st.releaseAt then
			hide(haze)
			hide(outer)
			hide(inner)
			return true
		end
		local k = easeOut(window(t, st.releaseAt, travelEnd), if finisher then 1.6 else 2.0)
		local fade = clamp01((t - travelEnd) / math.max(0.05, fadeEnd - travelEnd))
		local frame
		if finisher then
			-- The arc comes down from above onto the plate, facing the camera, bulge down.
			local drop = 10 * (1 - k)
			frame = CFrame.lookAlong(plateAt + UP * (0.3 + 0.70 * chord + drop), dir) * rot(-90, 0, 0)
		else
			-- The tilted arc sweeps across the fan and travels out from the caster.
			local dist = 5 + (reach * 0.6 - 5) * k
			local yaw = side * (-30 + 60 * k)
			local d = (CFrame.fromAxisAngle(UP, rad(yaw)) * dir)
			-- Facing the camera, bulge down, rolled `tilt` degrees toward the swing: the low bulge sits on the floor.
			local roll = side * (tilt - 10)
			local h0 = 0.70 * chord * math.cos(rad(roll)) + 0.3
			frame = CFrame.lookAlong(casterAt + d * dist + UP * h0, d) * rot(0, 0, roll) * rot(-90, 0, 0)
		end
		local size = Vector3.new(chord, 0.07 * chord * 0.9, 0.436 * chord)
		local alpha = math.clamp(fade * 1.1, 0, 1)
		if outer then
			show(outer, frame, size, alpha)
		end
		if inner then
			show(inner, frame * CFrame.new(0, 0, 0.5), Vector3.new(chord * 0.86, 0.05 * chord, 0.436 * chord * 0.72), math.clamp(alpha, 0, 1))
		end
		if haze then
			show(haze, frame * CFrame.new(0, 0, 0.9), size * Vector3.new(1.08, 1.6, 1.12), math.clamp(0.5 + fade * 0.6, 0, 1))
		end
		stamp(st, "arc", chord * arcHeight * (1 - fade))
		if colBody then
			-- The chop line: a white-hot column 18 tall standing on the plate from contact.
			local ck = window(t, st.contactAt - 0.02, st.contactAt + 0.04)
			local cf = window(t, st.contactAt + 0.12, fadeEnd)
			if ck > 0 and cf < 1 then
				local h = 18 * easeOut(ck, 2)
				show(colCore, CFrame.new(plateAt), Vector3.new(0.128 * 2.2, h, 0.128 * 2.2), math.clamp(cf, 0, 1))
				show(colBody, CFrame.new(plateAt), Vector3.new(0.128 * 5.5, h * 0.95, 0.128 * 5.5), math.clamp(0.2 + cf, 0, 1))
				stamp(st, "chopColumn", h * (1 - cf))
			else
				hide(colCore)
				hide(colBody)
			end
		end
		if not st.arcTrail and st.quality == "Full" then
			st.arcTrail = burst(st, "Energy", "SparkShower", { at = function()
				return cameraFacing(frame.Position)
			end, size = arcHeight, loopFor = math.max(0.1, fadeEnd - t) })
		end
		if t >= st.contactAt and not plated then
			plated = true
			shockPlate(st, plateAt, if finisher then 7.5 else 5, st.contactAt, if finisher then 0.75 else 0.5)
			burst(st, "Energy", "Starburst", { at = cameraFacing(plateAt + UP * 3), size = if finisher then 16 else 11, lifetime = 0.35, brightness = 2.4 })
			if finisher then
				critStar(st, plateAt + UP * 7, 7)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(plateAt + UP * 2), size = 16, lifetime = 0.5 })
			end
		end
		return t < fadeEnd + 0.05
	end)
	-- Performance: the side swings turn the body and swing the talons across; the chop rears and drives both feet down.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		if finisher then
			pose(motion, "spine", rot(24, 0, 0), load)
			pose(motion, "spine", rot(-16, 0, 0), strike)
			pose(motion, "head", rot(-20, 0, 0), load)
			pose(motion, "head", rot(14, 0, 0), strike)
			pose(motion, "wingL", rot(0, 0, -70), load)
			pose(motion, "wingR", rot(0, 0, 70), load)
			pose(motion, "wingL", rot(0, 0, 25), strike)
			pose(motion, "wingR", rot(0, 0, -25), strike)
			pose(motion, "legL", rot(-45, 0, 0), load)
			pose(motion, "legR", rot(-45, 0, 0), load)
			pose(motion, "legL", rot(65, 0, 0), strike)
			pose(motion, "legR", rot(65, 0, 0), strike)
			addLift(motion, 2.2 * load)
		else
			pose(motion, "spine", rot(0, side * 22, 0), load)
			pose(motion, "spine", rot(0, -side * 26, 0), strike)
			pose(motion, "head", rot(0, -side * 18, 0), strike)
			pose(motion, side > 0 and "wingL" or "wingR", rot(0, 0, side > 0 and -55 or 55), load + strike * 0.6)
			pose(motion, "legL", rot(35, side * 25, 0), strike)
			pose(motion, "legR", rot(35, side * 25, 0), strike)
			addLift(motion, 0.8 * (load + strike))
		end
		pose(motion, "tail", rot(10, side * 20, 0), strike)
		climb(st, t, motion, if finisher then 3 else 1.5, st.contactAt)
		return recover
	end
end

-- E · Stoop (lead review 1, 30 Nov: the stoop must read in profile, not end-on). Wind-up: a gold-white streak rises
-- from the caster into the sky (it climbs out of view). Release: a spectral double of the falcon (storm-grey brick,
-- gold-rimmed folded wings, the mace forward in its talons) stoops in from high on one side of the lane, so the follow
-- camera sees it from above-behind in three-quarter profile: its Mach cone streams back up the dive line, off the view
-- axis, and a stoop column (white core, gold body, storm-grey haze) traces the dive from the sky to the floor. It hits
-- the lane a third of the way down (from above: crit star), skims the rest just ahead of the server sweep front while
-- the trench rips open and presses flat behind it, and pulls up and climbs at the far end. The caster rides the server
-- Dive down the same lane underneath.
function Moves.E(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = st.footprint or {}
	local lane = (fp.parts and fp.parts[1]) or fp
	local origin = typeof(lane.origin) == "Vector3" and lane.origin or (st.origin or Vector3.zero)
	local dir = typeof(lane.direction) == "Vector3" and unitFlat(lane.direction, st.direction) or st.direction
	local length = lane.length or 95
	local right = rightOf(dir)
	local part = st.parts[1] or { at = st.releaseAt + 0.15, sweep = { duration = 0.55 } }
	local sweepStart = part.at
	local sweepEnd = part.at + ((part.sweep and part.sweep.duration) or 0.55)
	local mv = st.movement
	local moveEnd = (mv and mv.finish) or (st.releaseAt + 0.55)
	local moveTo = (mv and typeof(mv.to) == "Vector3") and mv.to or (origin + dir * 76)
	local reduced = st.quality == "Reduced"
	local floorY = st.floorY or origin.Y
	local function lift(p, h)
		return Vector3.new(p.X, floorY + h, p.Z)
	end

	-- The dive path (world points) and its clock: in from high on the left, onto the lane a third of the way down,
	-- skim to the far end, pull up.
	local side = -right
	-- Rig gate 6: the strike point must sit ahead of the diving caster (the follow camera rides 24 behind it), so the
	-- double never crosses between the camera and the caster.
	-- Rig gate 15: the follow camera rides the caster's Dive about 24 behind it, so the whole dive (start, column and
	-- strike) is staged in the far half of the lane, never beside the lens.
	local P0 = lift(origin + dir * 60 + side * 30, 34)
	local P1 = lift(origin + dir * 84 + side * 2, 6.5)
	local P2 = lift(origin + dir * math.min(94, length - 1), 7)
	local P3 = P2 + dir * 10 + UP * 18
	local tA = st.releaseAt
	local tB = st.releaseAt + 0.34
	-- Rig gate 13: a long skim let the follow camera catch the double up close (a wall of dark wing plates); it now
	-- skims briefly and climbs away, so the held peak is the dive seen from the side.
	local tC = tB + 0.22
	local tD = tC + 0.3
	local function pathAt(t)
		if t <= tB then
			local k = easeIn(window(t, tA, tB), 1.7)
			-- A slight belly in the dive curve so it swoops onto the lane rather than spearing it.
			local mid = P0:Lerp(P1, 0.5) + UP * -4 + side * -3
			local a, b = P0:Lerp(mid, k), mid:Lerp(P1, k)
			return a:Lerp(b, k)
		elseif t <= tC then
			return P1:Lerp(P2, window(t, tB, tC))
		end
		return P2:Lerp(P3, easeOut(window(t, tC, tD), 1.8))
	end
	local function velAt(t)
		local d = pathAt(t + 0.02) - pathAt(t - 0.02)
		return if d.Magnitude > 1e-3 then d.Unit else dir
	end

	-- Wind-up climb streak.
	local riseCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	local riseBody = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 })
	-- The stoop column along the dive line, sky to floor.
	local colCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	local colBody = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = GOLD_DEEP, transparency = 1 })
	local colHaze = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = STORM_MID, outline = false, transparency = 1 })
	-- The Mach cone on the double's beak, streaming back along its velocity.
	local cone = mesh(st, "ConeShock", { material = Enum.Material.SmoothPlastic, color = STORM_MID, outline = false, transparency = 1 })
	local coneGold = mesh(st, "ConeRings", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = STORM, transparency = 1 })
	local coneCore = mesh(st, "ConeSpeed", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	-- Sound-barrier rings on the dive line, upright across the velocity (seen as ellipses from the follow camera).
	local barrier = {}
	for i = 1, (if reduced then 1 else 2) do
		barrier[i] = { at = tA + 0.08 + (i - 1) * 0.1, body = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = if i == 1 then CORE else GOLD, outline = i ~= 1, outlineColor = GOLD_DEEP, transparency = 1 }) }
	end
	-- Trench: plates rip up just ahead of the sweep front and press flat behind it, two gold edge lines.
	local plates = {}
	local plateCount = if reduced then 6 else 12
	for i = 1, plateCount do
		plates[i] = mesh(st, "BrickStudSlab", { material = Enum.Material.Slate, color = STORM_MID, outline = true, outlineColor = STORM, transparency = 1 })
	end
	local edgeL = mesh(st, "CutLine", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 })
	local edgeR = mesh(st, "CutLine", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 })
	-- The double and its mace (cast geometry, freed at End).
	-- legacy-29 p4: the double is a copy of the caster's own falcon (wings folded back, talons forward, as the dive pose
	-- of the performance below); the brick recipe draws only when no companion body is found.
	local STOOP_POSE = { head = rot(-20, 0, 0), wingL = rot(0, 55, 18), wingR = rot(0, -55, -18), legL = rot(70, 0, 0),
		legR = rot(70, 0, 0), tail = rot(10, 0, 0) }
	local double = RigProp.new(st, "S30StoopDouble", 4.4, STOOP_POSE, { len = 20 / 4.4, centre = true })
		or Prop.new(STOOP_PARTS, "S30StoopDouble", 4.4) -- about 20 long: it reads as a falcon 30-60 studs out
	double:SetAlpha(1)
	local doubleMace = Prop.new(MACE_PARTS, "S30StoopMace", 2.2)
	doubleMace:SetAlpha(1)
	-- At the pull-up the double opens its wings (the rider build: wings swept up, gold rims), so the follow camera sees a
	-- falcon's V from behind rather than the folded body's slab (rig gate 17).
	local spread = RigProp.new(st, "S30StoopSpread", 4.2, {}, { span = 44 / 4.2 })
		or Prop.new(RIDER_PARTS, "S30StoopSpread", 4.2)
	spread:SetAlpha(1)
	st.props = { double, doubleMace, spread }

	local cued, boomed, struck, pulled = false, false, false, false
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = root and root.Position or origin
		-- The caster's own mace: in the grip, held forward through the stoop, glowing hot.
		local grip = gripFrame(st)
		if grip and holder.owner == st.castId then
			holder.mace:SetAlpha(0)
			holder.mace:PivotTo(grip * rot(-20 * window(t, st.windupAt, st.releaseAt), 0, 0))
			local hot = envelope(t, st.releaseAt - 0.1, moveEnd + 0.2, 0.1, 0.25)
			holder.mace:SetHot(hot)
			holder.mace:SetGlow(hot)
		end
		-- Anticipation: the climb streak rises from the caster into the sky over the wind-up.
		local rise = window(t, st.windupAt + 0.1, st.releaseAt)
		local riseFade = window(t, st.releaseAt, st.releaseAt + 0.25)
		if rise > 0 and riseFade < 1 then
			local h = 6 + 40 * easeIn(rise, 1.6)
			local base = CFrame.new(st.origin or casterPos)
			show(riseCore, base, Vector3.new(0.13 * 6, h, 0.13 * 6), math.clamp(0.15 + riseFade, 0, 1))
			show(riseBody, base, Vector3.new(0.13 * 16, h * 0.96, 0.13 * 16), math.clamp(0.35 + riseFade, 0, 1))
			stamp(st, "climbStreak", h * (1 - riseFade))
			if not cued then
				cued = true
				cue("StoopClimb", st, casterPos)
				burst(st, "Impact", "SpeedCone", { at = CFrame.new(casterPos), direction = UP, size = 22, lifetime = 0.55, color = TINT })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(st.origin or casterPos), size = 16, lifetime = 0.7, color = TINT_STORM })
			end
		else
			hide(riseCore)
			hide(riseBody)
		end
		if t < tA then
			for _, h in { colCore, colBody, colHaze, cone, coneGold, coneCore } do
				hide(h)
			end
			return true
		end
		-- The double: shown from release, fading after the pull-up.
		local pos = pathAt(t)
		local vel = velAt(t)
		local k = double.scale
		local fade = window(t, tD - 0.1, tD + 0.12)
		local bank = (1 - window(t, tB - 0.05, tB + 0.1)) * 25
		local frame = CFrame.lookAlong(pos, vel) * rot(0, 0, bank)
		local opened = t >= tC
		double:SetAlpha(if opened then 1 else fade)
		double:SetGlow(envelope(t, tA, tC, 0.05, 0.2))
		double:PivotTo(frame)
		spread:SetAlpha(if opened then fade else 1)
		spread:SetGlow(envelope(t, tC, tD + 0.1, 0.05, 0.2))
		spread:PivotTo(CFrame.lookAlong(pos, unitFlat(vel, dir)) * rot(-25, 0, 0) * CFrame.new(0, -1.6 * spread.scale, 0))
		doubleMace:SetAlpha(fade)
		doubleMace:SetHot(1 - fade)
		doubleMace:SetGlow(1)
		doubleMace:PivotTo(frame * CFrame.new(0, -0.9 * k, -1.2 * k) * rot(-96, 0, 0))
		stamp(st, "stoopDouble", 10 * (1 - fade))
		if not boomed then
			boomed = true
			cue("SonicBoom", st, P0)
			burst(st, SPECIES_LIB, "SonicStoop", { at = CFrame.new(P0), size = 26, lifetime = 0.4, brightness = 2 })
			burst(st, "Impact", "SpeedCone", { at = function()
				return CFrame.new(pathAt(clockOf(st.castId)))
			end, direction = velAt(tA + 0.15), size = 30, lifetime = 0.55, color = TINT })
		end
		-- The stoop column: from the dive start to the double (clipped at the floor), held through the skim.
		local colFade = window(t, tB + 0.25, tB + 0.75)
		if colFade < 1 then
			local tip = Vector3.new(pos.X, math.max(floorY + 0.2, pos.Y - 2.5), pos.Z)
			local axis = P0 - tip
			local frameC = CFrame.lookAlong(tip, axis.Unit) * CFrame.Angles(-math.pi / 2, 0, 0) -- +Y up the dive line
			local len = axis.Magnitude
			show(colCore, frameC, Vector3.new(0.128 * 4, len, 0.128 * 4), math.clamp(colFade * 1.1, 0, 1))
			show(colBody, frameC, Vector3.new(0.128 * 12, len, 0.128 * 12), math.clamp(0.1 + colFade, 0, 1))
			show(colHaze, frameC, Vector3.new(0.128 * 24, len * 1.02, 0.128 * 24), math.clamp(0.4 + colFade * 0.6, 0, 1))
			stamp(st, "stoopColumn", len * (1 - colFade))
		else
			hide(colCore)
			hide(colBody)
			hide(colHaze)
		end
		-- The Mach cone on the beak, opening back along the velocity: through the dive only (off the view axis); it clears
		-- as the double levels out, so the lane skim never shows it end-on.
		if fade < 1 then
			local divePhase = 1 - window(t, tB, tB + 0.15)
			local nose = (frame * CFrame.new(0, 0, -2.2 * k)).Position
			local frameK = CFrame.lookAlong(nose, vel) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(math.pi, 0, 0) -- +Y backward
			local mouth = 18 + 24 * divePhase
			local len = 26 + 30 * divePhase
			local spin = rot(0, (t * 720) % 360, 0)
			-- Rig clip: even narrow, the skim cone read end-on as an arch over the caster; it shows in the dive only.
			local a = 1 - (1 - fade) * divePhase
			show(cone, frameK * spin, Vector3.new(mouth, len, mouth), math.clamp(0.25 + 0.75 * a, 0, 1))
			show(coneGold, frameK * spin:Inverse(), Vector3.new(mouth * 0.82, len * 0.86, mouth * 0.82), math.clamp(a, 0, 1))
			show(coneCore, frameK, Vector3.new(mouth * 0.3, len * 0.7, mouth * 0.3), math.clamp(0.05 + a, 0, 1))
			stamp(st, "sonicCone", mouth * len * (1 - a))
		else
			hide(cone)
			hide(coneGold)
			hide(coneCore)
		end
		for _, b in barrier do
			local bk = window(t, b.at, b.at + 0.45)
			if t >= b.at and bk < 1 then
				local d = 12 + 30 * easeOut(bk, 2.2)
				local p = pathAt(b.at) - velAt(b.at) * (4 * bk)
				-- Upright across the velocity: the torus axis (+Y) along the velocity.
				local frameB = CFrame.lookAlong(p, velAt(b.at)) * CFrame.Angles(-math.pi / 2, 0, 0)
				show(b.body, frameB, Vector3.new(d, 0.104 * d * 0.8, d), math.clamp(bk ^ 1.3, 0, 1))
				stamp(st, "barrierRing", d * (1 - bk))
			else
				hide(b.body)
			end
		end
		-- The strike from above: the double hits the lane (crit star) and the floor rips open.
		if t >= tB and not struck then
			struck = true
			cue("StoopStrike", st, P1)
			-- Rig gates 10-11: the strike is 25 studs ahead of the diving caster, so its star stays in the distance.
			critStar(st, P1 + UP * 7, 6)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(P1 + UP * 2), size = 12, lifetime = 0.4 })
			burst(st, "Impact", "FissureLine", { at = CFrame.new(onFloor(st, P1)), direction = dir, size = 40, lifetime = 0.9, color = TINT_STORM })
			if not reduced then
				burst(st, "Impact", "RubbleSpray", { at = CFrame.new(onFloor(st, P1)), direction = dir, size = 22, lifetime = 0.8, color = TINT_STORM })
			end
		end
		-- The trench follows the server sweep front: plates rip up at the front, then press flat behind it.
		local front = length * window(t, sweepStart, sweepEnd)
		local trenchFade = window(t, st.tailUntil - 0.5, st.tailUntil)
		for i, plate in plates do
			local along = (i - 0.5) * (length - 4) / plateCount + 2
			if plate then
				if along <= front + 4 then
					local behind = front - along
					local rip = envelope(behind, -4, 6, 3, 6)
					local press = easeOut(clamp01((behind - 2) / 8), 2)
					local p = onFloor(st, origin + dir * along)
					local yaw = (hash(i * 3.3) - 0.5) * 20
					plate:SetSize(Vector3.new(9, 1.2 * (1 - 0.6 * press), 6.6))
					plate:PivotTo(CFrame.lookAlong(p + UP * (0.25 + 1.1 * rip - 0.35 * press), dir) * rot(-24 * rip, yaw, 0))
					-- Plates the follow camera rides over clear (a ripped slab beside the lens walled the frame).
					plate:SetTransparency(math.clamp(1 - (1 - trenchFade) * cameraClear(p, 10, 22), 0, 1))
				else
					plate:SetTransparency(1)
				end
			end
		end
		if front > 1 then
			for s, edge in { [-1] = edgeL, [1] = edgeR } do
				if edge then
					local mid = origin + dir * (front * 0.5) + right * (s * 5.2) + UP * 0.25
					edge:SetSize(Vector3.new(front, 0.034 * 14, 0.024 * 14))
					edge:PivotTo(CFrame.lookAlong(onFloor(st, mid) + UP * 0.25, right) * rot(0, 90, 0))
					edge:SetTransparency(math.clamp(0.05 + trenchFade, 0, 1))
				end
			end
			stamp(st, "trench", front * (1 - trenchFade))
		end
		-- The pull-up at the far end: dust and a storm-grey roll, the double climbs away.
		if t >= tC and not pulled then
			pulled = true
			cue("StoopPullUp", st, P2)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(onFloor(st, P2)), size = 24, lifetime = 0.6, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(onFloor(st, P2)), size = 30, lifetime = 1.2, color = TINT_STORM })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(onFloor(st, moveTo)), size = 26, lifetime = 1.6, color = TINT_STORM })
		end
		return t < st.tailUntil + 0.05
	end)
	-- Performance: crouch and spread in the wind-up, fold the wings back and dive nose down through the stoop, then pull
	-- up and climb.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.2))
		local dive = smooth(window(t, st.releaseAt - 0.2, st.releaseAt)) * (1 - smooth(window(t, moveEnd - 0.05, moveEnd + 0.2)))
		pose(motion, "spine", rot(14, 0, 0), load * (1 - dive))
		wingBeat(motion, t, 3.2, 40, load * (1 - dive))
		addLift(motion, 4 * load * (1 - dive))
		pose(motion, "spine", rot(-34, 0, 0), dive)
		pose(motion, "head", rot(-20, 0, 0), dive)
		pose(motion, "wingL", rot(0, 55, 18), dive)
		pose(motion, "wingR", rot(0, -55, -18), dive)
		pose(motion, "legL", rot(70, 0, 0), dive)
		pose(motion, "legR", rot(70, 0, 0), dive)
		pose(motion, "tail", rot(10, 0, 0), dive)
		local pull = smooth(window(t, moveEnd - 0.05, moveEnd + 0.25))
		pose(motion, "spine", rot(28, 0, 0), pull * (1 - smooth(window(t, moveEnd + 0.25, moveEnd + 0.7))))
		climb(st, t, motion, 6, moveEnd)
	end
end

-- F · Mace throw. The mace leaves the talons glowing hot, grows to 12 long and flies end over end down the lane on the
-- server's sweep front and back. Every half turn plants an upright gold ring 14 tall on the floor (its head comes down
-- from above: the crit), each ring a gold body with a white inner ring and a storm-grey shadow ring, fading in 0.5 s.
-- It turns at the far end with a crit star and returns to the grip.
function Moves.F(st)
	local holder = holderFor(st)
	st.holder = holder
	local mace = holder.mace
	local fp = st.footprint or {}
	local origin = footOrigin(st)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local length = (fp.length or 70) - 2
	local part = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.42, passes = 2 } }
	local pass = (part.sweep and part.sweep.duration) or 0.42
	local outStart, turnAt = part.at, part.at + pass
	local backEnd = turnAt + pass
	local heldScale = mace.scale
	local thrownScale = 12 / MACE_LENGTH
	local spinRate = 2.6 -- turns per second of flight
	local reduced = st.quality == "Reduced"
	local ringPool = {}
	local maxRings = if reduced then 4 else 8
	for i = 1, maxRings do
		ringPool[i] = {
			body = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = GOLD_DEEP, transparency = 1 }),
			core = if reduced then nil else mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
			shadow = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = STORM, outline = false, transparency = 1 }),
		}
	end
	local rings = {}
	local nextRing = 1
	local lastHalf = -1
	local turned, caught, thrown = false, false, false
	local function frontAt(t)
		if t < outStart then
			return 0
		elseif t < turnAt then
			return length * smooth(window(t, outStart, turnAt))
		elseif t < backEnd then
			return length * (1 - smooth(window(t, turnAt, backEnd)))
		end
		return 0
	end
	local laneAxis = rightOf(dir) -- the spin axis (end over end in the lane's vertical plane)
	addLayer(st, function(t)
		local grip = gripFrame(st)
		local flying = t >= st.releaseAt and t < backEnd
		if not flying then
			if grip and holder.owner == st.castId then
				local load = smooth(window(t, st.windupAt, st.releaseAt))
				mace:SetScale(heldScale)
				mace:SetHot(0)
				mace:SetGlow(load)
				mace:SetAlpha(0)
				mace:PivotTo(grip * rot(60 * load, 0, 0))
				if t >= backEnd and not caught then
					caught = true
					cue("MaceCatch", st, mace:Head())
					burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(grip.Position), size = 8, lifetime = 0.3 })
				end
			end
		else
			if not thrown then
				thrown = true
				cue("MaceThrow", st, origin)
				burst(st, "Impact", "SpeedCone", { at = CFrame.new(origin + UP * 6), direction = dir, size = 26, lifetime = 0.55, color = TINT })
			end
			-- Out from the grip to the lane front, at 6.5 up so the 12-long mace sweeps 0.5..12.5 as it turns.
			local d = frontAt(t)
			local leave = window(t, st.releaseAt, outStart + 0.08)
			local start = grip and grip.Position or (origin + UP * 3)
			local center = onFloor(st, origin + dir * d) + UP * 6.6
			local pos = start:Lerp(center, if t < turnAt then smooth(leave) else 1)
			local backBlend = window(t, backEnd - 0.12, backEnd)
			if grip then
				pos = pos:Lerp(grip.Position, backBlend)
			end
			local angle = (t - st.releaseAt) * spinRate * 2 * math.pi
			local k = if t < backEnd - 0.12 then thrownScale else thrownScale + (heldScale - thrownScale) * backBlend
			mace:SetScale(k)
			mace:SetHot(1 - backBlend * 0.8)
			mace:SetGlow(1)
			mace:SetAlpha(0)
			-- Centre the spin on the mace's middle (handle midpoint) rather than the grip.
			local mid = Vector3.new(0, (MACE_TOP + MACE_BOTTOM) * 0.5 * k, 0)
			local frame = CFrame.lookAlong(pos, dir) * CFrame.fromAxisAngle(Vector3.xAxis, -angle) * CFrame.new(-mid)
			mace:PivotTo(frame)
			stamp(st, "thrownMace", 12 * (1 - backBlend))
			-- A gold ring at every half turn (the head swinging down from above).
			local half = math.floor((t - st.releaseAt) * spinRate * 2)
			if half ~= lastHalf and t >= outStart then
				lastHalf = half
				local slot = ringPool[((nextRing - 1) % maxRings) + 1]
				nextRing += 1
				if slot then
					table.insert(rings, { slot = slot, at = t, pos = onFloor(st, origin + dir * d) })
				end
				if not reduced and half % 2 == 0 then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(center), size = 12, lifetime = 0.45 })
				end
			end
			if t >= turnAt and not turned then
				turned = true
				cue("MaceTurn", st, center)
				critStar(st, center + UP * 6, 8)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(center), size = 18, lifetime = 0.45 })
			end
		end
		-- Rings: stand on the floor, facing along the lane, swell 10% and fade over 0.5 s.
		local any = false
		for _, r in rings do
			local k = window(t, r.at, r.at + 0.5)
			local pop = easeOut(window(t, r.at, r.at + 0.07), 2)
			local d = 14 * (0.7 + 0.3 * pop) * (1 + 0.1 * k)
			local frame = CFrame.lookAlong(r.pos + UP * (d * 0.5), dir) * CFrame.Angles(math.pi / 2, 0, 0)
			if k < 1 then
				any = true
				show(r.slot.body, frame, Vector3.new(d, 0.104 * d * 0.9, d), math.clamp(k ^ 1.4, 0, 1))
				if r.slot.core then
					show(r.slot.core, frame * CFrame.new(0, -0.15, 0), Vector3.new(d * 0.8, 0.06 * d, d * 0.8), math.clamp(0.05 + k * 1.1, 0, 1))
				end
				show(r.slot.shadow, frame * CFrame.new(0, 0.5, 0), Vector3.new(d * 1.1, 0.104 * d, d * 1.1), math.clamp(0.5 + k * 0.5, 0, 1))
				stamp(st, "goldRing", d * (1 - k))
			else
				hide(r.slot.body)
				hide(r.slot.core)
				hide(r.slot.shadow)
			end
		end
		return t < backEnd + 0.1 or any
	end)
	-- Performance: the talons pull back and the wings rise in the wind-up; the throw drives the feet forward with a
	-- body twist; the falcon climbs while the mace flies and catches it high.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.3)
		pose(motion, "legL", rot(-50, 0, 0), load)
		pose(motion, "legR", rot(-50, 0, 0), load)
		pose(motion, "wingL", rot(0, 0, -60), load)
		pose(motion, "wingR", rot(0, 0, 60), load)
		pose(motion, "spine", rot(18, 0, 0), load)
		pose(motion, "legL", rot(80, 0, 0), strike)
		pose(motion, "legR", rot(80, 0, 0), strike)
		pose(motion, "spine", rot(-12, 22, 0), strike)
		pose(motion, "head", rot(-8, -16, 0), strike)
		pose(motion, "tail", rot(14, -18, 0), strike)
		climb(st, t, motion, 4.5, st.releaseAt + 0.1)
	end
end

-- R · Wing buffet. Wings snap open to 24 across (two spectral feather fans, storm grey with gold rims, on the shoulders),
-- and the downstroke drives a wall of wind and feathers 18 tall out over the F-M fan on the server sweep front: three
-- curling wind segments (storm-grey body, gold lip, white crest line) arranged on the fan arc, tumbling feathers, and
-- the FeatherFall bake. Push. The wall curls over from above at the front: the crit star at its centre.
function Moves.R(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = st.footprint or {}
	local origin = footOrigin(st)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) * 0.5)
	local part = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.35 } }
	local sweepStart = part.at
	local sweepEnd = part.at + ((part.sweep and part.sweep.duration) or 0.35)
	local reduced = st.quality == "Reduced"
	local wallHeight = 18
	local segAngles = { -0.62, 0, 0.62 } -- radians off the aim (fan half-angle 70°)
	local segs = {}
	for i = 1, #segAngles do
		segs[i] = {
			body = mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = STORM_MID, outline = true, outlineColor = STORM, transparency = 1 }),
			lip = mesh(st, "WaveCurl", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 }),
			crest = if reduced then nil else mesh(st, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
		}
	end
	-- Spectral wings: four FeatherBlade vanes per side fanned from the shoulder, 12 long.
	local wings = {}
	local perWing = if reduced then 3 else 5
	for _, s in { -1, 1 } do
		for i = 1, perWing do
			table.insert(wings, { side = s, i = i, h = mesh(st, "FeatherBlade", { material = Enum.Material.SmoothPlastic, color = STORM_MID, outline = true, outlineColor = GOLD, transparency = 1 }) })
		end
	end
	-- Tumbling feathers riding the wall.
	local feathers = {}
	for i = 1, (if reduced then 4 else 10) do
		feathers[i] = { a = (hash(i * 7.1) - 0.5) * 2 * half * 0.9, y = 3 + hash(i * 2.3) * 13, spin = (hash(i) - 0.5) * 900, h = mesh(st, "FeatherBlade", {
			material = if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic, color = if i % 3 == 0 then GOLD else STORM_LIGHT, outline = false, transparency = 1 }) }
	end
	local snapped, starred = false, false
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = root and root.Position or origin
		local grip = gripFrame(st)
		if grip and holder.owner == st.castId then
			holder.mace:SetAlpha(0)
			holder.mace:PivotTo(grip)
			holder.mace:SetGlow(envelope(t, st.releaseAt - 0.1, st.releaseAt + 0.3, 0.1, 0.2))
		end
		-- Spectral wings: folded high during the wind-up, snapped open at release, fading through the tail.
		local open = easeOut(window(t, st.releaseAt - 0.04, st.releaseAt + 0.06), 2)
		local show0 = window(t, st.windupAt + 0.1, st.windupAt + 0.3)
		local wingFade = window(t, st.releaseAt + 0.35, st.releaseAt + 0.8)
		local shoulder = (root and root * CFrame.new(0, 1.2, 0.4)) or CFrame.lookAlong(origin + UP * 3, dir)
		local flatRoot = CFrame.lookAlong(shoulder.Position, dir)
		for _, w in wings do
			if w.h then
				if show0 <= 0 or wingFade >= 1 then
					hide(w.h)
				else
					local spread = (w.i - 1) / math.max(1, perWing - 1)
					-- Folded: vanes up and back. Open: a flat fan 12 long from each shoulder (24 across).
					local foldRoll = w.side * (-20 - 15 * spread)
					local openRoll = w.side * (-78 + 18 * spread)
					local roll = foldRoll + (openRoll - foldRoll) * open
					local yaw = w.side * (10 + 22 * spread) * (1 - 0.5 * open)
					local frame = flatRoot * CFrame.new(w.side * 0.8, 0, 0) * rot(0, yaw, roll)
					show(w.h, frame, Vector3.new(0.342 * 12 * (0.7 + 0.3 * open), 12 * (0.6 + 0.4 * open), 0.102 * 12), math.clamp(1 - show0 + wingFade, 0, 1))
				end
			end
		end
		if open > 0 then
			stamp(st, "wings", 24 * open * (1 - wingFade))
		end
		if t >= st.releaseAt and not snapped then
			snapped = true
			cue("WingSnap", st, casterPos)
			-- (review 1: a camera-facing RingPulse at the caster washed the frame cream; the snap is a floor ring now)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(onFloor(st, origin)), size = 26, lifetime = 0.5, color = TINT_STORM })
			burst(st, SPECIES_LIB, "FeatherFall", { at = CFrame.new(origin + dir * radius * 0.5 + UP * 6), size = 32, lifetime = 1.6, color = TINT_STORM })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin), size = 22, lifetime = 0.8, color = TINT_STORM })
		end
		if t < sweepStart then
			for _, s in segs do
				hide(s.body)
				hide(s.lip)
				hide(s.crest)
			end
			for _, f in feathers do
				hide(f.h)
			end
			return true
		end
		-- The wall rides the sweep front out to 0.9 of the fan radius (law 10: art inside the fan edge).
		local k = window(t, sweepStart, sweepEnd)
		local dist = 3 + (radius * 0.9 - 3) * easeOut(k, 1.6)
		local fade = window(t, sweepEnd, math.min(st.tailUntil, sweepEnd + 0.55))
		local h = wallHeight * (0.7 + 0.3 * smooth(k * 3)) * (1 - 0.4 * fade)
		local segWidth = 2 * dist * math.sin(0.33) * 1.12
		for i, s in segs do
			local a = segAngles[i]
			local d = CFrame.fromAxisAngle(UP, a) * dir
			local p = onFloor(st, origin + d * dist)
			local frame = CFrame.lookAlong(p, d)
			local depth = math.max(3, 5 * (1 - fade))
			show(s.body, frame, Vector3.new(segWidth, h, depth), math.clamp(0.25 + fade * 0.8, 0, 1))
			show(s.lip, frame * CFrame.new(0, h * 0.06, -depth * 0.1), Vector3.new(segWidth * 0.94, h * 0.82, depth * 0.72), math.clamp(0.08 + fade * 0.95, 0, 1))
			if s.crest then
				show(s.crest, frame * CFrame.new(0, h * 0.98, -depth * 0.35), Vector3.new(segWidth * 0.9, 0.6, 0.5), math.clamp(fade * 1.2, 0, 1))
			end
		end
		stamp(st, "windWall", dist * h * (1 - fade))
		for _, f in feathers do
			if f.h then
				local d = CFrame.fromAxisAngle(UP, f.a) * dir
				local fd = dist * (0.85 + 0.15 * hash(f.y)) - 1
				local p = origin + d * fd + UP * (f.y * (1 - 0.6 * fade))
				show(f.h, CFrame.new(p) * rot(f.spin * t, f.spin * 0.6 * t, 40), Vector3.new(0.342, 1, 0.102) * 3.4, math.clamp(0.05 + fade, 0, 1))
			end
		end
		if k >= 0.6 and not starred then
			starred = true
			critStar(st, onFloor(st, origin + dir * dist) + UP * (wallHeight + 2), 8)
		end
		return t < math.min(st.tailUntil, sweepEnd + 0.6) + 0.05
	end)
	-- Performance: wings folded up high in the wind-up, a hard downstroke at release (wings sweep down and wide), the
	-- body lifting off it.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.05))
		local snap = smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.08)) * (1 - smooth(window(t, st.releaseAt + 0.3, st.releaseAt + 0.7)))
		pose(motion, "wingL", rot(0, -20, -85), load * (1 - snap))
		pose(motion, "wingR", rot(0, 20, 85), load * (1 - snap))
		pose(motion, "spine", rot(16, 0, 0), load * (1 - snap))
		pose(motion, "head", rot(-14, 0, 0), load)
		pose(motion, "wingL", rot(0, 0, 45), snap)
		pose(motion, "wingR", rot(0, 0, -45), snap)
		pose(motion, "spine", rot(-10, 0, 0), snap)
		pose(motion, "tail", rot(-20, 0, 0), snap)
		pose(motion, "legL", rot(-25, 0, 0), snap)
		pose(motion, "legR", rot(-25, 0, 0), snap)
		climb(st, t, motion, 5, st.releaseAt)
	end
end

-- Q · Hammer of the sky. Anticipation (1.5 s): the mace is thrust skyward from the grip and shoots up into a gathering
-- ring of storm-grey cloud 48 up over the target, which parts in a ring around a gold shaft of light; the falcon rises.
-- Then the mace falls back through the gap as a meteor: 10 long, 20, 40, glowing gold-white with a copper leading edge,
-- a meteor trail behind it to the clouds (white core, gold body, storm-grey smoke shell), and the falcon rides it down
-- (a brick falcon on the pommel). Release: the impact at the target: a crater of radius 30 (gold flash disc, dark rim,
-- crit star), then phase 2: a ring of gold shock 25 tall rolls to the D-XL edge on the server sweep. Tail: the mace
-- stands in the crater and fades, the rider climbs off, feathers fall for seconds, the clouds drift apart.
function Moves.Q(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local center = (parts[1] and parts[1].origin) or st.aim or st.origin or Vector3.zero
	center = floorBelow(center)
	local ringPart = st.parts[2] or { at = st.contactAt + 0.12, sweep = { duration = 0.6 } }
	local ringStart = ringPart.at
	local ringEnd = ringPart.at + ((ringPart.sweep and ringPart.sweep.duration) or 0.6)
	local ringMax = ((parts[2] and parts[2].radius) or 40) * 0.98
	local craterR = (parts[1] and parts[1].radius) or 30
	local reduced = st.quality == "Reduced"
	local casterAt = st.origin or center
	local toCaster = unitFlat(casterAt - center, -st.direction)
	-- The meteor falls along a line tilted 24° toward the caster (crash toward the camera: the head and crater read in
	-- frame; the handle, rider and trail rise past the frame top).
	-- The meteor falls along a line leaning 46 degrees to the side (and a little away from the caster): it comes down
	-- from high to one side into the frame, and the planted 40-long mace shows its length in profile over the crater.
	local lateral = toCaster:Cross(UP).Unit
	local fallAxis = (UP * math.cos(rad(46)) + lateral * math.sin(rad(46)) * 0.94 - toCaster * math.sin(rad(46)) * 0.34).Unit
	local w0, r0 = st.windupAt, st.releaseAt
	local launchEnd = w0 + 0.45
	local fallStart = r0 - 0.55
	local steps = { { at = fallStart, len = 10 }, { at = fallStart + 0.18, len = 20 }, { at = fallStart + 0.36, len = 40 } }
	local meteor = Prop.new(MACE_PARTS, "S30MeteorMace", 10 / MACE_LENGTH)
	meteor:SetAlpha(1)
	local rider = RigProp.new(st, "S30Rider", 1.4, {}, { span = 12 / 1.4 }) or Prop.new(RIDER_PARTS, "S30Rider", 1.4)
	rider:SetAlpha(1)
	st.props = { meteor, rider }
	-- Clouds: solid storm-grey cloud domes in a ring (dark value at the peak) with gold-lit inner rims.
	local clumps = {}
	local nClouds = if reduced then 5 else 9
	for i = 1, nClouds do
		local a = (i - 1) / nClouds * 2 * math.pi + hash(i * 1.7) * 0.4
		clumps[i] = { a = a, s = 16 + hash(i * 5.3) * 10, y = (hash(i * 9.1) - 0.5) * 6,
			body = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = STORM, outline = true, outlineColor = Color3.fromRGB(34, 38, 48), transparency = 1 }),
			rim = nil } -- (t03: a gold-lit inner dome read as an orange ceiling; the gold shaft carries the light)
	end
	local shaft = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD_LIGHT, outline = false, transparency = 1 })
	-- Meteor trail: three nested columns from the pommel back up the fall line.
	local trailCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	local trailBody = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 })
	local trailSmoke = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = STORM, outline = false, transparency = 1 })
	local headGlow = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = COPPER, outline = false, transparency = 1 })
	-- Impact: crater flash disc, crater rim, shock ring wall (gold body, white crest torus, storm-grey dust shell).
	local flash = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	-- Crater rim: heaved studded chunks round the crater edge (storm grey, gold-lit edges), each cleared near the camera.
	local rimChunks = {}
	local nChunks = if reduced then 8 else 14
	for i = 1, nChunks do
		rimChunks[i] = { a = (i - 1) / nChunks * 2 * math.pi + hash(i * 2.9) * 0.2, s = 4 + hash(i * 6.1) * 3,
			h = mesh(st, "BrickChunk", { material = Enum.Material.Slate, color = STORM_MID, outline = true, outlineColor = GOLD_DEEP, transparency = 1 }) }
	end
	local craterGlow = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1 })
	-- The rolling shock ring: curling wave segments facing outward (gold body, white-hot lip, storm-grey dust behind),
	-- the near arc cleared round the camera so the crater and the planted mace stay in view.
	local ringSegs = {}
	local nSegs = if reduced then 10 else 16
	for i = 1, nSegs do
		ringSegs[i] = { a = (i - 0.5) / nSegs * 2 * math.pi,
			body = mesh(st, "WaveCurl", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = GOLD_DEEP, transparency = 1 }),
			lip = mesh(st, "WaveCurl", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
			dust = if reduced then nil else mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = STORM_MID, outline = false, transparency = 1 }) }
	end
	local falling = {}
	for i = 1, (if reduced then 6 else 14) do
		falling[i] = { r = math.sqrt(hash(i * 3.7)) * craterR * 0.9, a = hash(i * 8.9) * 2 * math.pi, y0 = 16 + hash(i * 1.3) * 22,
			spin = (hash(i * 4.4) - 0.5) * 500, h = mesh(st, "FeatherBlade", { material = if i % 4 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
				color = if i % 4 == 0 then GOLD else STORM_MID, outline = i % 4 ~= 0, outlineColor = STORM, transparency = 1 }) }
	end
	local launched, parted, stepped, impacted, ringed = false, false, 0, false, false
	local trailBake
	local function meteorLength(t)
		local len = 0
		for _, s in steps do
			if t >= s.at then
				len = s.len
			end
		end
		return len
	end
	addLayer(st, function(t)
		local grip = gripFrame(st)
		-- 1. Launch: the held mace glows, then shoots straight up from the grip and out of sight.
		if t < launchEnd then
			if grip and holder.owner == st.castId then
				local load = smooth(window(t, w0, launchEnd - 0.15))
				local up = easeIn(window(t, launchEnd - 0.15, launchEnd), 2)
				holder.mace:SetGlow(load)
				holder.mace:SetHot(load)
				holder.mace:SetAlpha(0)
				local frame = grip * rot(-80 * load, 0, 0)
				holder.mace:PivotTo(CFrame.new(frame.Position + UP * 60 * up) * CFrame.lookAlong(Vector3.zero, st.direction).Rotation * rot(0, 0, 0))
			end
		elseif holder.owner == st.castId then
			holder.mace:SetAlpha(1)
		end
		if t >= w0 + 0.05 and not launched then
			launched = true
			cue("SkyLaunch", st, casterAt)
			burst(st, "Impact", "SpeedCone", { at = CFrame.new(casterAt + UP * 3), direction = UP, size = 30, lifetime = 0.55, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(casterAt + UP * 2) * rot(90, 0, 0), size = 18, lifetime = 0.6 })
		end
		-- 2. Clouds gather (closed over the target), then part in a ring around a gold shaft.
		local gather = easeOut(window(t, w0 + 0.1, w0 + 0.7), 2)
		local part = easeOut(window(t, w0 + 0.7, fallStart + 0.1), 2.2)
		local drift = window(t, st.contactAt + 0.4, st.tailUntil)
		local cloudFade = smooth(window(t, st.tailUntil - 0.9, st.tailUntil))
		for _, c in clumps do
			local r = 10 + 26 * part + 14 * drift
			local p = center + Vector3.new(math.cos(c.a) * r, 0, math.sin(c.a) * r) + UP * (26 + c.y)
			local s = c.s * (0.4 + 0.6 * gather)
			local clear = cameraClear(p, 14, 30)
			local alpha = math.clamp(1 - gather * clear + cloudFade, 0, 1)
			show(c.body, CFrame.new(p) * rot(180, c.a * 57, 0), Vector3.new(1, 0.508, 1) * s * 1.6, alpha)
			if c.rim then
				local lit = part * (1 - drift)
				show(c.rim, CFrame.new(p + UP * 0.6) * rot(180, c.a * 57, 0), Vector3.new(1, 0.508, 1) * s * 1.35, math.clamp(1 - 0.75 * lit * clear + cloudFade, 0, 1))
			end
		end
		stamp(st, "clouds", gather * (1 - cloudFade) * 100)
		if part > 0 and not parted then
			parted = true
			cue("CloudsPart", st, center + UP * 48)
		end
		local shaftK = part * (1 - window(t, st.contactAt, st.contactAt + 0.5))
		if shaftK > 0.01 then
			show(shaft, CFrame.new(center), Vector3.new(0.128 * 14 * shaftK, 30, 0.128 * 14 * shaftK), math.clamp(1 - 0.55 * shaftK, 0, 1))
		else
			hide(shaft)
		end
		-- 3. The meteor: falls from the gap to the target along the fall line, growing in three steps.
		local len = meteorLength(t)
		if t >= fallStart and t < st.tailUntil then
			local fallK = easeIn(window(t, fallStart, st.contactAt), 1.7)
			local headPos = center + fallAxis * (62 * (1 - fallK)) + UP * 0.2
			local k = len / MACE_LENGTH
			local landed = t >= st.contactAt
			local standFade = smooth(window(t, st.contactAt + 0.9, st.contactAt + 1.5))
			meteor:SetScale(k)
			meteor:SetHot(1, CORE)
			meteor:SetGlow(1)
			meteor:SetAlpha(standFade)
			-- Head down: the mace's +Y points up the fall line; the head (local y 4.55..6.4) leads, so the frame sits so
			-- the crown is at headPos.
			local axisFrame = CFrame.fromMatrix(headPos, fallAxis:Cross(toCaster).Unit, -fallAxis)
			local maceFrame = axisFrame * CFrame.new(0, -MACE_TOP * k, 0)
			if landed then
				-- Planted: the head sinks 30% of its size into the crater.
				maceFrame = maceFrame * CFrame.new(0, -0.9 * k * smooth(window(t, st.contactAt, st.contactAt + 0.06)), 0)
			end
			meteor:PivotTo(maceFrame)
			local pommel = meteor:Point(Vector3.new(0, MACE_BOTTOM, 0))
			-- The rider on the pommel (it climbs off and away after the impact: ends higher).
			local riderUp = easeOut(window(t, st.contactAt + 0.2, st.contactAt + 1.4), 1.8)
			rider:SetScale(1.4 + 0.2 * window(t, fallStart, st.contactAt))
			rider:SetAlpha(math.clamp(standFade * 0.5 + riderUp * 0.9, 0, 1))
			rider:SetGlow(envelope(t, st.contactAt - 0.05, st.contactAt + 0.4, 0.05, 0.3))
			rider:PivotTo(CFrame.lookAlong(pommel + UP * (12 * riderUp), unitFlat(-toCaster, st.direction)) * rot(-20 * (1 - riderUp), 0, 0))
			stamp(st, "meteor", len * (1 - standFade))
			-- Step flashes: each growth step pops a gold ring round the head.
			local s = 0
			for i, step in steps do
				if t >= step.at then
					s = i
				end
			end
			if s > stepped then
				stepped = s
				cue("MaceGrow" .. s, st, headPos)
				burst(st, "Energy", "RingPulse", { at = cameraFacing(headPos), size = 8 + 6 * s, lifetime = 0.35 })
				if s == 1 then
					trailBake = burst(st, SPECIES_LIB, "MeteorTrail", { at = function()
						return CFrame.lookAlong(meteor:Head(), fallAxis)
					end, size = 44, loopFor = math.max(0.2, st.contactAt - t + 0.15), brightness = 2.2, color = TINT_COPPER })
				end
			end
			-- Head glow (copper leading edge), trail columns behind it up to the cloud gap.
			if not landed then
				local hg = 2.4 * k
				show(headGlow, CFrame.new(meteor:Head()), Vector3.one * hg, 0.35)
				local tail0 = pommel
				local tail1 = center + fallAxis * 70
				local axis = tail1 - tail0
				local tlen = math.max(1, axis.Magnitude)
				local tf = CFrame.lookAlong(tail0, axis.Unit) * CFrame.Angles(-math.pi / 2, 0, 0)
				show(trailCore, tf, Vector3.new(0.128 * 0.9 * k, tlen, 0.128 * 0.9 * k), 0.05)
				show(trailBody, tf, Vector3.new(0.128 * 2.2 * k, tlen, 0.128 * 2.2 * k), 0.25)
				show(trailSmoke, tf, Vector3.new(0.128 * 4.2 * k, tlen * 1.02, 0.128 * 4.2 * k), 0.45)
				stamp(st, "trail", tlen)
			else
				local tk = window(t, st.contactAt, st.contactAt + 0.45)
				hide(headGlow)
				local tail0 = meteor:Point(Vector3.new(0, MACE_BOTTOM, 0))
				local tail1 = center + fallAxis * 70
				local axis = tail1 - tail0
				local tf = CFrame.lookAlong(tail0, axis.Unit) * CFrame.Angles(-math.pi / 2, 0, 0)
				local tlen = axis.Magnitude * (1 - tk)
				if tk < 1 then
					show(trailCore, tf, Vector3.new(0.128 * 0.9 * k * (1 - tk), tlen, 0.128 * 0.9 * k * (1 - tk)), math.clamp(tk, 0, 1))
					show(trailBody, tf, Vector3.new(0.128 * 2.2 * k, tlen, 0.128 * 2.2 * k), math.clamp(0.25 + tk, 0, 1))
					show(trailSmoke, tf, Vector3.new(0.128 * 5 * k, tlen, 0.128 * 5 * k), math.clamp(0.45 + tk * 0.6, 0, 1))
				else
					hide(trailCore)
					hide(trailBody)
					hide(trailSmoke)
				end
			end
		else
			meteor:SetAlpha(1)
			rider:SetAlpha(1)
		end
		-- 4. Impact (phase 1): the crater.
		if t >= st.contactAt then
			if not impacted then
				impacted = true
				cue("MeteorImpact", st, center)
				critStar(st, center + UP * 16, 14)
				burst(st, "Impact", "CraterRim", { at = CFrame.new(center), size = craterR * 2.1, lifetime = 1.2, color = TINT_STORM })
				burst(st, "Impact", "ImpactFlash", { at = CFrame.new(center + UP * 2), size = 40, lifetime = 0.4 })
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(center + UP * 6), size = 34, lifetime = 0.6 })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(center), size = craterR * 2.2, lifetime = 1.4, color = TINT_STORM })
				if not reduced then
					burst(st, "Impact", "RubbleSpray", { at = CFrame.new(center), size = 30, lifetime = 1.0, color = TINT_STORM })
					burst(st, "Impact", "SmokeLinger", { at = CFrame.new(center), size = craterR * 2, lifetime = 2.0, color = TINT_STORM })
				end
			end
			local fk = window(t, st.contactAt, st.contactAt + 0.35)
			if fk < 1 then
				local r = craterR * (0.55 + 0.45 * easeOut(fk, 2))
				show(flash, CFrame.new(center + UP * 0.25), Vector3.new(2 * r, 0.6, 2 * r), math.clamp(fk ^ 1.3, 0, 1))
			else
				hide(flash)
			end
			local ck = window(t, st.contactAt, st.tailUntil)
			local rimR = craterR * 0.92
			local heave = easeOut(window(t, st.contactAt, st.contactAt + 0.12), 2)
			for _, c in rimChunks do
				local p = onFloor(st, center + Vector3.new(math.cos(c.a) * rimR, 0, math.sin(c.a) * rimR))
				local out = unitFlat(p - center)
				local clear = cameraClear(p, 14, 30)
				show(c.h, CFrame.lookAlong(p + UP * (c.s * 0.2 * heave - 0.4), out) * rot(-28 * heave, 0, 0), Vector3.new(1, 0.627, 0.656) * c.s,
					math.clamp(1 - clear + smooth(window(ck, 0.7, 1)), 0, 1))
			end
			show(craterGlow, CFrame.new(center + UP * 0.15), Vector3.new(2 * rimR * 0.85, 0.3, 2 * rimR * 0.85), math.clamp(0.3 + window(t, st.contactAt, st.contactAt + 1.4) * 0.7, 0, 1))
			stamp(st, "crater", craterR * (1 - ck))
		end
		-- 5. Phase 2: the gold shock ring, 25 tall, rides the server sweep out to the D-XL edge.
		if t >= ringStart then
			local rk = window(t, ringStart, ringEnd)
			local rf = window(t, ringEnd, ringEnd + 0.45)
			if rf < 1 then
				local r = 4 + (ringMax - 4) * easeOut(rk, 1.4)
				local h = 25 * (0.6 + 0.4 * smooth(rk * 3)) * (1 - 0.5 * rf)
				local width = 2 * math.pi * r / nSegs * 1.1
				local camera = Workspace.CurrentCamera
				local toCamera = if camera then unitFlat(camera.CFrame.Position - center, toCaster) else toCaster
				local depth = math.max(2.5, 5 * (1 - rf))
				for _, sg in ringSegs do
					local out = Vector3.new(math.cos(sg.a), 0, math.sin(sg.a))
					local p = onFloor(st, center + out * r)
					local frame = CFrame.lookAlong(p, out)
					-- The near arc (segments facing the camera) clears, and anything close to the camera clears.
					local facing = out:Dot(toCamera)
					local clear = math.min(cameraClear(p + UP * (h * 0.5), 12, 30), clamp01((0.25 - facing) / 0.35))
					local fade = 1 - (1 - rf) * clear
					show(sg.body, frame, Vector3.new(width, h, depth), math.clamp(0.22 + fade * 0.8, 0, 1))
					show(sg.lip, frame * CFrame.new(0, h * 0.08, -depth * 0.12), Vector3.new(width * 0.9, h * 0.8, depth * 0.6), math.clamp(0.15 + fade * 0.9, 0, 1))
					if sg.dust then
						show(sg.dust, frame * CFrame.new(0, 0, depth * 0.5), Vector3.new(width * 1.05, h * 0.6, depth * 1.2), math.clamp(0.4 + fade * 0.6, 0, 1))
					end
				end
				stamp(st, "shockRing", r * h * (1 - rf))
				if not ringed then
					ringed = true
					cue("ShockRing", st, center)
					burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = ringMax * 2, lifetime = 0.7, color = TINT })
				end
			else
				for _, sg in ringSegs do
					hide(sg.body)
					hide(sg.lip)
					hide(sg.dust)
				end
			end
		end
		-- 6. Tail: feathers fall for seconds over the crater.
		if t >= st.contactAt + 0.15 then
			local fallSpan = st.tailUntil - (st.contactAt + 0.15)
			for i, f in falling do
				if f.h then
					local fk = window(t, st.contactAt + 0.15 + (i % 4) * 0.1, st.tailUntil)
					local p = center + Vector3.new(math.cos(f.a) * f.r, 0, math.sin(f.a) * f.r) + UP * (f.y0 * (1 - fk) + 0.5)
					local sway = math.sin(t * 3 + i) * 1.5
					show(f.h, CFrame.new(p + Vector3.new(sway, 0, 0)) * rot(30 + 20 * math.sin(t * 4 + i), f.spin * t * 0.3, 25), Vector3.new(0.342, 1, 0.102) * 3.2, math.clamp(smooth(window(fk, 0.75, 1)), 0, 1))
				end
			end
			if not st.feathered then
				st.feathered = true
				burst(st, SPECIES_LIB, "FeatherFall", { at = CFrame.new(center + UP * 14), size = 40, lifetime = math.max(1, fallSpan), color = TINT_STORM })
			end
		end
		return t < st.tailUntil + 0.05
	end)
	-- Performance: wings beat hard and the falcon rears and rises through the wind-up (it flies straight up), the talons
	-- thrust the mace skyward, it hangs high on folded wings while the meteor falls, flinches at the impact, then
	-- hovers and climbs, wings beating.
	st.perform = function(t, motion)
		local thrust = smooth(window(t, w0, launchEnd)) * (1 - smooth(window(t, launchEnd, launchEnd + 0.3)))
		local rise = easeOut(window(t, w0, fallStart), 2)
		local fold = smooth(window(t, fallStart, fallStart + 0.2)) * (1 - smooth(window(t, st.contactAt, st.contactAt + 0.3)))
		addLift(motion, 9 * rise)
		wingBeat(motion, t, 3.4, 48, rise * (1 - fold))
		pose(motion, "spine", rot(32, 0, 0), thrust)
		pose(motion, "legL", rot(-75, 0, 0), thrust)
		pose(motion, "legR", rot(-75, 0, 0), thrust)
		pose(motion, "head", rot(26, 0, 0), thrust + fold * 0.5)
		pose(motion, "wingL", rot(0, 50, 30), fold)
		pose(motion, "wingR", rot(0, -50, -30), fold)
		pose(motion, "spine", rot(-26, 0, 0), fold)
		local flinch = envelope(t, st.contactAt, st.contactAt + 0.35, 0.04, 0.25)
		pose(motion, "spine", rot(12, 0, 0), flinch)
		pose(motion, "tail", rot(-25, 0, 0), flinch)
		climb(st, t, motion, 9, st.contactAt + 0.05)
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
	st.t = clockOf(st.castId)
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S30] " .. tostring(err))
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
		elseif S30.frozen then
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
					wingBeat(motion, now, 2.2, 22 * (1 - k), 1 - k)
				end
				addLift(motion, l.lift * (1 - k))
			end
		end
	end
	refreshWarnings()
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
	for _, h in holders do
		if h.mace.model then
			h.mace:SetLaw11(1 - h.mace:Opacity())
		end
	end
	-- Holders: a mace not reclaimed by the next cast fades up and away.
	for key, h in holders do
		if S30.frozen then
			break
		elseif h.releasedAt and now > h.releasedAt then
			local k = window(now, h.releasedAt, h.releasedAt + 0.3)
			h.mace:PivotTo(h.mace.frame + UP * (k * 2))
			h.mace:SetAlpha(k)
			if k >= 1 then
				h.mace:Destroy()
				holders[key] = nil
			end
		elseif not h.releasedAt and not casts[h.owner] then
			h.releasedAt = now + 0.3
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S30.Start()
	if started then
		return
	end
	started = true
	S30.connections = {}
	RunService:BindToRenderStep("S30SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S30.stopped then
			return
		end
		S30.connections[#S30.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload at module start (v236: sheets requested while the switch is off warm when it turns on).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" },
			{ "Energy", "MuzzleFlare" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" },
			{ "Impact", "SpeedCone" }, { "Impact", "RubbleSpray" }, { "Impact", "ImpactFlash" }, { "Impact", "SmokeLinger" } }
		if Species then
			table.insert(list, { SPECIES_LIB, "SonicStoop" })
			table.insert(list, { SPECIES_LIB, "MeteorTrail" })
			table.insert(list, { SPECIES_LIB, "FeatherFall" })
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S30.Debug()
	local live = {}
	for id, st in casts do
		local n = 0
		for _ in st.meshes do
			n += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, meshes = n, flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	local maces = 0
	for _ in holders do
		maces += 1
	end
	return { stats = stats, live = live, holders = maces, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S30 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S30.WaitFreeze(slot, field, offset, kind, timeout)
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
		S30.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S30.Thaw()
	S30.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, maces) and require a fresh clone.
function S30.Stop()
	S30.stopped = true
	RunService:UnbindFromRenderStep("S30SpeciesLayers")
	for _, c in S30.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, h in holders do
		h.mace:Destroy()
		holders[key] = nil
	end
end

function S30.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S30.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S30StudioBridge")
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

function S30.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S30.ResetStats()
	stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
	return true
end

-- Studio bench: re-pose cost of n S30 atlas bodies with a full cast pose.
function S30.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("MacewingRig")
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
			pose(motion, "spine", rot(-20, 10, 0), 1)
			pose(motion, "head", rot(14, -10, 0), 1)
			wingBeat(motion, os.clock(), 3, 40, 1)
			pose(motion, "legL", rot(60, 0, 0), 1)
			pose(motion, "legR", rot(60, 0, 0), 1)
			pose(motion, "tail", rot(-15, 10, 0), 1)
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

S30.Moves = Moves
S30.Prop = Prop

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S30StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S30StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S30[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S30.Start()

return S30
