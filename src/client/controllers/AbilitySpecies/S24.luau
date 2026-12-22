--!nonstrict
-- S24 Starglide species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-s24-1202).
--
-- Kit: Shared.Pets.AbilityKits.S24 (roster-3 "S24 Starglide": cosmic surfer, Atlantic puffin, Tier 2, Standard, silver
-- and deep-space violet). This module draws what is specific to the species on top of the Cast Director's shared
-- spectacle stack: the floe board of cosmic silver (cast geometry, built here and handed from cast to cast per caster),
-- the hero shapes (VfxMeshPool meshes and the module's own parts), the Niagara layers (AbilityFlipbookPlayer: shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S24StarglideNiagara), the Q's deep-space sky (one per client,
-- restored exactly) and the cast performance of the pet body (StarglideRig, the skinned body-plan rig of rebuild b0x,
-- on the S13 bone seam; the AtlasPetRig body as the fallback). The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); on a manual cast S24 only puts the board under the avatar's feet and fires R from its hand.
--
-- Template: S13 Haildrum (skinned body-plan seam) through the batch 2 S30 Macewing plumbing (gating, CastFX
-- subscription, cast clock, pools, the probe-plan law 11 fade (G16), layer log, Studio entry points, cleanup at End,
-- one prop per caster handed from cast to cast).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S24". Every other cast is ignored.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at and sweeps,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on
-- the cast clock only (G19).
-- Ownership in motion: the board rides the caster every frame (the pet's posed Feet bone, the avatar's
-- HumanoidRootPart); the F board leaves the feet at release, flies the server sweep front out and back and returns to
-- them; the R fan opens from the pet's wrists or the avatar's casting hand (PetController.GetSocket "Hand" point);
-- the Q herald and ribbon and every planted piece sit at their server positions.
--
-- Performance channels (batch 2 rule): every pose is keyed by anatomical channel through CHANNELS / BONE_MAP, so a
-- rebuilt rig is a map edit. The profile's interim cast poses (keyed by the legacy row ids, which the kit keeps) still
-- stack under these on the driven bones (G13; measured in the Studio phase).
-- Hook (the board, `travel` op): abilityKit.hook.travel.before is the Speed this cast spent; the board's star wake in
-- the wind-up and the hero's white edge grow with it (speedK).
--
-- Studio test entry: S24.Debug(), S24.WaitFreeze(...), S24.Bench(n, frames), S24.Stats (gate tool conventions).


local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S24 = {}

local KIT_ID = "S24"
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
local Rig = optional(controllers, "AbilityRigDouble")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = Vfx and optional(Vfx, "MeshKit")
-- The species bakes (Shared.Vfx.S24StarglideNiagara, generated from the bake manifest) are registered as
-- AbilityLibrary.Starglide at module start (the S12 pattern); absent until the bake lands, so species bursts skip.
local SPECIES_LIB = "Starglide"
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S24StarglideNiagara")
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
local CORE = Color3.fromRGB(255, 253, 250) -- white-hot
-- Cosmic violet as drawn in Neon. The kit's saturated c(150,112,255) renders pale pink in Neon (Neon boosts and clips
-- the red and blue channels; gate 1, 2 Dec), so Neon bodies use this deeper value, which renders as the kit's violet.
local VIOLET = Color3.fromRGB(100, 52, 236)
local VIOLET_LIGHT = Color3.fromRGB(196, 174, 255)
local VIOLET_DEEP = Color3.fromRGB(96, 62, 196)
local SILVER = Color3.fromRGB(206, 212, 228) -- cosmic silver (species accent: the board deck, blade bodies)
local SILVER_LIGHT = Color3.fromRGB(236, 240, 250)
local SPACE = Color3.fromRGB(34, 22, 70) -- deep-space violet (palette dark)
local SPACE_MID = Color3.fromRGB(58, 40, 112)
local WAVE_BODY = Color3.fromRGB(88, 28, 150) -- the E wave's opaque deep-violet body (SmoothPlastic)
local NEBULA = Color3.fromRGB(236, 120, 214) -- nebula pink-violet (palette complement)
local TINT = { emissive = VIOLET, core = CORE, dark = SPACE }
local TINT_SILVER = { emissive = SILVER_LIGHT, core = CORE, dark = SPACE }
local TINT_NEBULA = { emissive = NEBULA, core = CORE, dark = SPACE }
local TINT_SPACE = { emissive = SPACE_MID, core = CORE, dark = SPACE }

-- ── Performance channels → atlas groups (fallback) and StarglideRig bones (a rebuilt rig is a map edit) ──
local CHANNELS = {
	spine = "Body",
	head = "Head",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
}
S24.CHANNELS = CHANNELS
local GROUP_CHANNEL = {} -- atlas group name -> channel
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end
-- StarglideRig (skinned body-plan rig, kind bird, 21 bones). Each channel: { { bone, weight } }. Bones BodyPlanPose
-- drives (profile.drives: Body, NeckMid, Head, WingL/R, WristL/R, LegL/R, FootL/R, TailFan) take the delta multiplied
-- onto its pose; ShelfTipL/R (the shelf-edged wing tips, not driven) are written absolutely and reset when no cast poses
-- them. Lift (motion.lift) rides the spine channel as a translation on Body.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	wingL = { { "WingL", 0.7 }, { "WristL", 0.3 } },
	wingR = { { "WingR", 0.7 }, { "WristR", 0.3 } },
	tipL = { { "ShelfTipL", 1 } },
	tipR = { { "ShelfTipR", 1 } },
	legL = { { "LegL", 0.7 }, { "FootL", 0.3 } },
	legR = { { "LegR", 0.7 }, { "FootR", 0.3 } },
	tail = { { "TailFan", 1 } },
}
S24.BONE_MAP = BONE_MAP
local FEET_BONE = "Feet" -- the board rides under it (StarglideRig socket bone)
local WRIST_BONES = { "WristL", "WristR" } -- the R fan opens between them (both wings forward)

local casts = {} -- castId -> state
local holders = {} -- casterKey -> board holder
local linger = setmetatable({}, { __mode = "k" }) -- pet model -> { lift, at } (a lift eases out after a cast)
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, law11Faded = 0 }
S24.Stats = stats

local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S24/audio-cues.md lists the cues) ───────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S24.SetAudioHook(fn)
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
		beamHolder.Name = "S24BeamAnchors"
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


-- ── Props: the floe board and the Q herald (cast geometry, studded silver brick) ────────────────
-- Local frame of the board: the origin on the deck's top centre (the feet stand on it), the nose toward -Z, +Y up.
-- 1 unit = 1 stud at k = 1 (7 studs tail to nose). An irregular six-sided floe of cosmic silver: Metal deck facets, a
-- Neon violet rim, a white-hot nose tip, a deep-space underside, studs on the deck (brick world).
local Z90 = CFrame.Angles(0, 0, math.pi / 2)
local BOARD_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(BOARD_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Deck", Enum.PartType.Block, Vector3.new(2.4, 0.38, 5.4), CFrame.new(0, -0.19, 0.1), SILVER, Enum.Material.Metal)
	add("NoseL", Enum.PartType.Block, Vector3.new(1.2, 0.36, 1.9), CFrame.new(-0.55, -0.19, -2.85) * rot(0, -28, 0), SILVER, Enum.Material.Metal)
	add("NoseR", Enum.PartType.Block, Vector3.new(1.2, 0.36, 1.9), CFrame.new(0.55, -0.19, -2.85) * rot(0, 28, 0), SILVER, Enum.Material.Metal)
	add("Tail", Enum.PartType.Block, Vector3.new(2.1, 0.36, 1.1), CFrame.new(0.1, -0.19, 3.05) * rot(0, 8, 0), SILVER, Enum.Material.Metal)
	add("Facet", Enum.PartType.Block, Vector3.new(1.4, 0.42, 2.2), CFrame.new(0.35, -0.13, -0.6) * rot(0, -12, 0), SILVER_LIGHT, Enum.Material.Metal)
	add("Under", Enum.PartType.Block, Vector3.new(2.2, 0.16, 6.2), CFrame.new(0, -0.46, 0.1), SPACE, Enum.Material.SmoothPlastic)
	add("RimL", Enum.PartType.Block, Vector3.new(0.18, 0.24, 5.6), CFrame.new(-1.25, -0.2, 0.05), VIOLET, Enum.Material.Neon, true)
	add("RimR", Enum.PartType.Block, Vector3.new(0.18, 0.24, 5.6), CFrame.new(1.25, -0.2, 0.05), VIOLET, Enum.Material.Neon, true)
	add("NoseTip", Enum.PartType.Ball, Vector3.one * 0.55, CFrame.new(0, -0.15, -3.7), CORE, Enum.Material.Neon, true)
	add("TailLight", Enum.PartType.Block, Vector3.new(1.0, 0.12, 0.35), CFrame.new(0, -0.3, 3.65), VIOLET_LIGHT, Enum.Material.Neon, true)
	for i, p in { { -0.6, 1.3 }, { 0.6, 1.3 }, { -0.6, 2.1 }, { 0.6, 2.1 } } do
		add("Stud" .. i, Enum.PartType.Cylinder, Vector3.new(0.18, 0.45, 0.45), CFrame.new(p[1], 0.07, p[2]) * Z90, SILVER_LIGHT, Enum.Material.Metal)
	end
end
local BOARD_NOSE = Vector3.new(0, -0.15, -3.7)
local BOARD_TAIL = Vector3.new(0, -0.3, 3.65)
local BOARD_LENGTH = 7.4

-- The Q herald: a brick puffin double standing on its own board (the board parts reused), feet at the origin, facing
-- -Z. Deep-space violet back and wings with violet Neon rims, a silver-white belly and face, a silver beak striped
-- white-hot and violet. About 4.1 tall at k = 1 (scaled 2.2 for the run).
local HERALD_PARTS = {}
do
	for _, spec in BOARD_PARTS do
		table.insert(HERALD_PARTS, spec)
	end
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(HERALD_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Body", Enum.PartType.Block, Vector3.new(1.7, 2.0, 1.6), CFrame.new(0, 1.5, 0), SPACE_MID, Enum.Material.SmoothPlastic)
	add("Belly", Enum.PartType.Block, Vector3.new(1.4, 1.6, 0.3), CFrame.new(0, 1.4, -0.82), SILVER_LIGHT, Enum.Material.SmoothPlastic)
	add("Head", Enum.PartType.Block, Vector3.new(1.4, 1.2, 1.3), CFrame.new(0, 3.05, -0.2), SPACE_MID, Enum.Material.SmoothPlastic)
	add("Face", Enum.PartType.Block, Vector3.new(1.44, 0.7, 1.0), CFrame.new(0, 3.0, -0.36), SILVER_LIGHT, Enum.Material.SmoothPlastic)
	add("Beak", Enum.PartType.Block, Vector3.new(0.5, 0.78, 0.9), CFrame.new(0, 2.92, -1.25), SILVER, Enum.Material.Metal)
	add("BeakStripe", Enum.PartType.Block, Vector3.new(0.52, 0.13, 0.5), CFrame.new(0, 3.12, -1.22), CORE, Enum.Material.Neon, true)
	add("BeakBand", Enum.PartType.Block, Vector3.new(0.52, 0.13, 0.5), CFrame.new(0, 2.74, -1.27), VIOLET, Enum.Material.Neon, true)
	add("EyeL", Enum.PartType.Ball, Vector3.one * 0.28, CFrame.new(-0.56, 3.25, -0.72), CORE, Enum.Material.Neon, true)
	add("EyeR", Enum.PartType.Ball, Vector3.one * 0.28, CFrame.new(0.56, 3.25, -0.72), CORE, Enum.Material.Neon, true)
	add("WingL", Enum.PartType.Block, Vector3.new(0.3, 1.6, 1.3), CFrame.new(-0.98, 1.8, 0.1) * rot(0, 0, 10), SPACE, Enum.Material.SmoothPlastic)
	add("WingR", Enum.PartType.Block, Vector3.new(0.3, 1.6, 1.3), CFrame.new(0.98, 1.8, 0.1) * rot(0, 0, -10), SPACE, Enum.Material.SmoothPlastic)
	add("WingRimL", Enum.PartType.Block, Vector3.new(0.32, 1.7, 0.18), CFrame.new(-1.02, 1.8, -0.56) * rot(0, 0, 10), VIOLET, Enum.Material.Neon, true)
	add("WingRimR", Enum.PartType.Block, Vector3.new(0.32, 1.7, 0.18), CFrame.new(1.02, 1.8, -0.56) * rot(0, 0, -10), VIOLET, Enum.Material.Neon, true)
	add("TailFan", Enum.PartType.Block, Vector3.new(0.9, 0.25, 0.8), CFrame.new(0, 0.9, 0.95) * rot(15, 0, 0), SPACE, Enum.Material.SmoothPlastic)
	add("FootL", Enum.PartType.Block, Vector3.new(0.4, 0.3, 0.6), CFrame.new(-0.4, 0.15, -0.2), VIOLET_LIGHT, Enum.Material.Neon, true)
	add("FootR", Enum.PartType.Block, Vector3.new(0.4, 0.3, 0.6), CFrame.new(0.4, 0.15, -0.2), VIOLET_LIGHT, Enum.Material.Neon, true)
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S24Boards"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local STUD_TILE = "rbxassetid://87617840836162"
local Prop = {}
Prop.__index = Prop

function Prop.new(specs, name, scale)
	local self = setmetatable({ parts = {}, byName = {}, offsets = {}, specs = specs, scale = 0, frame = CFrame.new(0, -4096, 0), glow = -1, alpha = -1, hot = 0 }, Prop)
	local model = Instance.new("Model")
	model.Name = name
	for i, spec in specs do
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape
		p.Color = spec.color
		p.Material = spec.material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if spec.material == Enum.Material.Metal and spec.shape == Enum.PartType.Block then
			-- Soft-hero retrofit (G03): the floe's silver blocks carry the StudTile texture (4 studs a tile), faded with the prop.
			local tex = Instance.new("Texture")
			tex.Texture = STUD_TILE
			tex.Face = Enum.NormalId.Top
			tex.StudsPerTileU, tex.StudsPerTileV = 4, 4
			tex.Parent = p
			self.textures = self.textures or {}
			table.insert(self.textures, tex)
		end
		p.Parent = model
		table.insert(self.parts, p)
		self.byName[spec.name] = i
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

-- A per-part offset (applied about the part's own centre, after its rest frame): the herald's raised wing.
function Prop:SetOffset(name, cf)
	local i = self.byName[name]
	if i then
		self.offsets[i] = cf
	end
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
		local f = frame * CFrame.new(cf.Position * k) * cf.Rotation
		local o = self.offsets[i]
		if o then
			f = f * CFrame.new(o.Position * k) * o.Rotation
		end
		frames[i] = f
	end
	Workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Prop:Point(localPoint)
	return self.frame * (localPoint * self.scale)
end

function Prop:Nose()
	return self:Point(BOARD_NOSE)
end

function Prop:Tail()
	return self:Point(BOARD_TAIL)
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
	for _, p in self.parts do
		p.Transparency = a
	end
	for _, tex in self.textures or {} do
		tex.Transparency = if self.hot > 0.5 then 1 else a -- a hot (Neon) deck shows its glow, not the stud tile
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

-- Hot: the silver deck heats to glowing Neon silver-white (a thrown board reads as a hero blade) and a silver-violet
-- smear Trail runs off its length. `wake` (0..1) lengthens the trail (the Speed hook made visible).
function Prop:SetHot(hot, wake)
	hot = clamp01(hot)
	if math.abs(hot - self.hot) >= 0.03 then
		self.hot = hot
		for i, spec in self.specs do
			if not spec.glow and spec.material == Enum.Material.Metal then
				local p = self.parts[i]
				p.Material = if hot > 0.5 then Enum.Material.Neon else Enum.Material.Metal
				p.Color = spec.color:Lerp(SILVER_LIGHT, hot * 0.8)
			end
		end
		for _, tex in self.textures or {} do
			tex.Transparency = if hot > 0.5 then 1 else math.max(self.alpha, 0)
		end
	end
	local on = hot > 0.05 or (wake or 0) > 0.05
	if on and not self.trail then
		local deck = self.parts[1]
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "WakeA", "WakeB"
		a0.Parent, a1.Parent = deck, deck
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(CORE, VIOLET)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
		trail.Parent = deck
		self.trail, self.smear = trail, { a0, a1 }
	end
	if self.trail then
		self.trail.Enabled = on
		self.trail.Lifetime = 0.18 + 0.5 * clamp01(math.max(hot, wake or 0))
		local half = 0.35 * self.scale
		self.smear[1].Position = Vector3.new(0, -half, 0)
		self.smear[2].Position = Vector3.new(0, half, 0)
	end
end

function Prop:Opacity(floorY)
	-- Law 11 for a prop: the lowest warning factor over its parts, tested at any height (S50 batch 1 fix), each part's
	-- height held inside the 0-36 band over the cast floor when one is given.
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

-- Soft-hero retrofit (G03): the puffin double on its board is a copy of the caster's own Starglide rig (AbilityRigDouble)
-- standing on the floe board prop, in place of the brick puffin. The raised-wing pose is a second frozen copy shown
-- once the wing is more than half up. Without a companion body it is the old brick herald.
local companionModel
local PUFFIN_HEIGHT = 4.1 -- the brick puffin's height at k = 1, feet on the deck
local Puffin = {}
Puffin.__index = Puffin

local function newPuffin(st, name, scale)
	local model = Rig and companionModel(st.userId)
	local rest = model and Rig.FromCompanion(model, { name = name .. "Rig", parent = propParent() })
	if not rest then
		return Prop.new(HERALD_PARTS, name, scale)
	end
	local raised = Rig.FromCompanion(model, { name = name .. "RigRaised", parent = propParent(),
		pose = { WingR = CFrame.Angles(0, 0, math.rad(80)), WingL = CFrame.Angles(0, 0, math.rad(-20)) } })
	local self = setmetatable({ board = Prop.new(BOARD_PARTS, name, scale), rest = rest, raised = raised, k = scale,
		raise = 0, baseAlpha = 1, law11 = 0 }, Puffin)
	self.model = self.board.model
	self.rigScale = PUFFIN_HEIGHT * scale / math.max(rest.height, 0.5)
	-- The real pet is deep-space navy, so under the Q night it keeps the brick herald's violet rim as an outline.
	self.rims = {}
	for _, d in { rest, raised } do
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = VIOLET_LIGHT
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Enabled = false
		hl.Adornee = d.model
		hl.Parent = d.model
		self.rims[d] = hl
	end
	Rig.SetAlpha(rest, 1)
	if raised then
		Rig.SetAlpha(raised, 1)
	end
	return self
end

function Puffin:PivotTo(frame)
	self.board:PivotTo(frame)
	Rig.Place(self.rest, frame, self.rigScale)
	if self.raised then
		Rig.Place(self.raised, frame, self.rigScale)
	end
end

function Puffin:ApplyAlpha()
	local a = math.max(self.baseAlpha, self.law11)
	local up = self.raised and self.raise > 0.5
	Rig.SetAlpha(self.rest, if up then 1 else a)
	if self.raised then
		Rig.SetAlpha(self.raised, if up then a else 1)
	end
	for d, hl in self.rims do
		local shown = if d == self.rest then not up else up
		hl.Enabled = shown and a < 0.9
	end
end

function Puffin:SetAlpha(a)
	self.baseAlpha = clamp01(a)
	self.board:SetAlpha(a)
	self:ApplyAlpha()
end

function Puffin:SetLaw11(alpha)
	self.law11 = clamp01(alpha)
	self.board:SetLaw11(alpha)
	self:ApplyAlpha()
end

function Puffin:Opacity(floorY)
	return self.board:Opacity(floorY)
end

function Puffin:SetGlow(g)
	self.board:SetGlow(g)
end

function Puffin:SetHot(hot, wake)
	self.board:SetHot(hot, wake)
end

-- The brick herald's wing raise (WingR rotated -95 about its centre) picks the raised copy.
function Puffin:SetOffset(name, cf)
	if name == "WingR" then
		local _, _, z = cf:ToOrientation()
		local raise = math.clamp(-z / math.rad(95), 0, 1)
		if (raise > 0.5) ~= (self.raise > 0.5) then
			self.raise = raise
			self:ApplyAlpha()
		end
		self.raise = raise
	end
end

function Puffin:Destroy()
	self.board:Destroy()
	self.model = nil
	Rig.Destroy(self.rest)
	Rig.Destroy(self.raised)
end


-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────
function companionModel(userId)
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

-- StarglideRig's sockets are bones (no Attachments): the posed world frame of a named bone, else nil.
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

-- The R fan's mouth: between the pet's posed wrists (both wings forward), else the avatar's hand.
local function mouthPoint(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local sum, n = Vector3.zero, 0
		for _, name in WRIST_BONES do
			local f = boneFrame(model, name)
			if f then
				sum += f.Position
				n += 1
			end
		end
		if n > 0 then
			return sum / n + st.direction * 1.2
		end
		return castOrigin(st, "CastOrigin")
	end
	return handPoint(st)
end

-- The board's frame under the caster: the pet's posed Feet bone (the rig hover keeps it off the floor), facing the
-- model's forward; the avatar's HumanoidRootPart, under its feet. The board leans with the body's roll and pitch.
local function boardFrame(st)
	if st.kind == "pet" then
		local model = petModel(st)
		if not model or not model.Parent then
			return nil
		end
		local basis = model:GetPivot()
		local feet = boneFrame(model, FEET_BONE)
		local body = boneFrame(model, "Body")
		local at = if feet then feet.Position else (basis * Vector3.new(0, -2.3, 0))
		local lean = if body then body.Rotation else basis.Rotation
		return CFrame.new(at - lean.UpVector * 0.15) * lean
	end
	local _, _, root = avatarParts(st.userId)
	if root then
		return root.CFrame * CFrame.new(0, -3.05, 0)
	end
	return nil
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S24BeamAnchors", "S24Own" } do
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

-- ── Board holders: one board per caster, handed from cast to cast so an M1 string never blinks ───
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function holderFor(st)
	local key = casterKey(st)
	local h = holders[key]
	if h and h.board.model then
		h.owner = st.castId
		h.releasedAt = nil
		return h
	end
	h = { key = key, board = Prop.new(BOARD_PARTS, "StarglideBoard", if st.kind == "pet" then 1.0 else 0.8), owner = st.castId, kind = st.kind }
	h.board:SetAlpha(0)
	holders[key] = h
	return h
end

local function releaseHolder(st, lingerFor)
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		h.releasedAt = serverNow() + (lingerFor or 0.6)
	end
end

-- The Speed hook made visible: the share of the board's Speed this cast spends (0..1).
local function speedK(st)
	local travel = st.hook and st.hook.travel
	if type(travel) ~= "table" then
		return 0
	end
	return clamp01((travel.before or 0) / math.max(1, travel.max or 5))
end

-- ── Own parts (ribbon, ray blades, rim wall, nebula): plain anchored parts in one folder, freed at End ──
local ownFolder
local function ownParent()
	if not ownFolder or not ownFolder.Parent then
		ownFolder = Instance.new("Folder")
		ownFolder.Name = "S24Own"
		ownFolder.Parent = Workspace
	end
	return ownFolder
end

-- Soft-hero retrofit (G03, claude-retrofit-g03-1209): an own part with a kit role is a stand-in that keeps the Part
-- fields the elements write (Size, CFrame, Transparency, Color, Material) and forwards them to a pooled kit mesh fitted
-- to the same box: orb -> SphereShell, beam -> BeamCylinder (long axis), pane -> GlassPane (thin axis). Without MeshKit,
-- or when the pool refuses, it is the old part.
-- Legacy-29 P2 (11 Dec): shard -> Shard for the R ray blades (tapered: tip at the mouth, broken back end at the rim),
-- which the GlassPane flattened into slanted rectangles.
local KIT_MESH = { orb = "SphereShell", beam = "BeamCylinder", pane = "GlassPane", shard = "Shard" }
local STAND_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local PARKED = CFrame.new(0, -4096, 0)
local Stand = {}

local function longAxisY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local function thinAxisZ(cf, size)
	if size.Z <= size.X and size.Z <= size.Y then
		return cf, size
	elseif size.Y <= size.X then
		return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	end
	return cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
end

local function standApply(d)
	local h = d.h
	if not h or h.released then
		return
	end
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	if t >= 0.995 or cf.Position.Y < -4000 then
		h:SetTransparency(1)
		return
	end
	local mcf, msize = cf, size
	if d.kit == "orb" then
		msize = Vector3.one * math.max(size.X, size.Y, size.Z) * 1.02
	elseif d.kit == "beam" then
		mcf, msize = longAxisY(cf, size)
		local w = math.max(msize.X, msize.Z)
		msize = Vector3.new(w * 1.05, msize.Y, w * 1.05)
	elseif d.kit == "shard" then
		-- the wedge frame: X thin, Y height, +Z toward the rim; the shard's +Y (to its tip) runs to the mouth (-Z)
		mcf = CFrame.fromMatrix(cf.Position, cf.XVector, -cf.ZVector)
		msize = Vector3.new(math.max(0.3, size.X) * 1.6, size.Z, size.Y * 1.25)
	elseif d.kit == "pane" then
		mcf, msize = thinAxisZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	end
	local name = KIT_MESH[d.kit]
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	h:SetTransparency(t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif k == "Parent" then
		return if d.h and not d.h.released then d.h.Part.Parent else nil
	elseif STAND_FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not STAND_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	if k == "Color" or k == "Material" then
		if d.h and not d.h.released then
			d.h.Part[k] = v
		end
		return
	end
	standApply(d)
end

function Stand.Destroy(self)
	local h = rawget(self, "_d").h
	if h and not h.released then
		pcall(function()
			h:Release()
		end)
	end
end

local plainOwnPart

local function ownPart(st, shape, color, material, size, transparency, kit)
	if kit and MeshKit and Pool then
		local h = mesh(st, KIT_MESH[kit], { material = Enum.Material.Neon, color = color, outline = false, transparency = 1 })
		if h then
			material = material or Enum.Material.Neon
			if material ~= Enum.Material.Neon then
				h.Part.Material = material
			end
			local d = { kit = kit, h = h, Size = size or Vector3.one, CFrame = PARKED, Transparency = transparency or 1, Color = color, Material = material }
			local self = setmetatable({ _d = d }, Stand)
			st.own = st.own or {}
			st.ownRec = st.ownRec or {}
			local rec = { part = self, base = d.Transparency }
			table.insert(st.own, rec)
			st.ownRec[self] = rec
			return self
		end
	end
	return plainOwnPart(st, shape, color, material, size, transparency)
end

function plainOwnPart(st, shape, color, material, size, transparency)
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
local function place(st, p, cframe, size, transparency)
	if not p then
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

-- ── Cast performance: the skinned StarglideRig (S13's seam on HaildrumRig) ───────────────────────────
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
-- A violet shock band on the floor (ShockDisc: a band with a toothed rim, never a filled disc) that expands from r0 to
-- r1 between t0 and t1 and fades; palette violet over a deep-space outline (no bright floor discs).
local function floorRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = color or VIOLET, outline = true, outlineColor = SPACE,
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

-- The pet's lift and its wing beat (shared by the moves).
local function wingSpread(motion, w, roll, yaw)
	pose(motion, "wingL", rot(0, yaw or 0, -(roll or 0)), w)
	pose(motion, "wingR", rot(0, -(yaw or 0), roll or 0), w)
	pose(motion, "tipL", rot(0, 0, -(roll or 0) * 0.4), w)
	pose(motion, "tipR", rot(0, 0, (roll or 0) * 0.4), w)
end

-- ── The board layer: rides the caster unless the move has thrown it ─────────────────────────────
-- opts.free(t) returns a world CFrame (and a scale) while the board is off the feet; opts.glow(t), opts.hot(t) and
-- opts.alpha(t) (transparency; the Q sends the board off to carry the herald).
local function addBoard(st, holder, opts)
	opts = opts or {}
	local sk = speedK(st)
	addLayer(st, function(t)
		if holder.owner ~= st.castId or not holder.board.model then
			return t < st.tailUntil
		end
		local board = holder.board
		local freeFrame, scale = nil, nil
		if opts.free then
			freeFrame, scale = opts.free(t)
		end
		local home = boardFrame(st)
		if freeFrame then
			board:SetScale(scale or board.scale)
			board:PivotTo(freeFrame)
		elseif home then
			board:SetScale(if st.kind == "pet" then 1.0 else 0.8)
			board:PivotTo(home)
		end
		board:SetAlpha(if opts.alpha then opts.alpha(t) else 0)
		local wind = envelope(t, st.windupAt, st.releaseAt + 0.2, 0.15, 0.25) * sk -- the Speed this cast spends shows as a wake in the wind-up
		board:SetGlow(math.max(if opts.glow then opts.glow(t) else 0, wind * 0.6))
		board:SetHot(if opts.hot then opts.hot(t) else 0, math.max(wind, 0.25))
		return t < st.tailUntil
	end)
end

-- Speed made visible at release: a white silver flare off the board's nose, scaled by the Speed spent.
local function speedFlare(st, holder)
	local sk = speedK(st)
	if sk <= 0.05 or not holder.board.model then
		return
	end
	cue("BoardSpeed", st, holder.board:Nose())
	burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(holder.board:Nose()), size = 4 + 6 * sk, lifetime = 0.3, color = TINT_SILVER })
	if Species then
		burst(st, SPECIES_LIB, "StarWake", { at = CFrame.new(holder.board:Tail()), size = 8 + 10 * sk, lifetime = 0.6,
			velocity = -st.direction * 4, color = TINT_SILVER })
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Board cut. Beats 1-3 are carving passes: the board's outer edge throws an upright silver arc 10 tall (Metal
-- silver body, violet Neon lip, white-hot crest line, deep-space haze behind) and draws a violet carve line on the floor.
-- 1 sweeps the arc across the fan left to right; 2 stands three arcs along the dash path as an S; 3 throws one wide
-- arc out across the fan. Beat 4 (finisher) is the kick-flip: the board leaves the feet and cartwheels down the lane
-- and back inside an upright silver ring 13 across, turned 45 degrees off the lane so it reads as an ellipse.
function Moves.M1(st)
	local holder = holderFor(st)
	st.holder = holder
	local beat = st.beat or 1
	local finisher = st.finisher
	local fp = fpPart(st, 1)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local origin = onFloor(st, fp.origin or st.origin)
	local at, endsAt = partTimes(st, 1)

	if finisher then
		local length = fp.length or 42.5
		local half = (endsAt - at) / 2
		local axis = (right + dir).Unit -- the ring's axis: 45 degrees off the lane
		-- Rework 1 (lead return 2 Dec): the kick-flip ring is the board's own spin trace, half the old size and held
		-- 9 ahead on the lane (it filled the left-centre beside the camera); the board flips inside it, spins out down
		-- the lane and back through it, then drops home under the feet.
		local RING_AHEAD = 9
		local RING_D = BOARD_LENGTH -- 7.4, the spinning board's sweep
		local ringAt = origin + dir * RING_AHEAD + UP * 9.0 -- its top at 12.7 (finisher minimum 12)
		local function front(t)
			local out = math.max(0, length - RING_AHEAD - 2)
			if t < at then
				return 0
			elseif t < at + half then
				return out * window(t, at, at + half)
			end
			return out * (1 - window(t, at + half, endsAt))
		end
		local function boardCentre(t)
			local home = boardFrame(st)
			local homeP = if home then home.Position else origin + UP * 0.4
			if t < at then
				return homeP:Lerp(ringAt, easeOut(window(t, st.releaseAt - 0.08, at), 2))
			elseif t <= endsAt then
				return ringAt + dir * front(t)
			end
			return ringAt:Lerp(homeP, easeIn(window(t, endsAt, endsAt + 0.15), 2))
		end
		local ringCore = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
		local ringBody = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = VIOLET, outline = true, outlineColor = SPACE, transparency = 1 })
		local ringHaze = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = SPACE, outline = false, transparency = 1 })
		local released, turned, caught = false, false, false
		local spin = 0
		addBoard(st, holder, {
			free = function(t)
				if t < st.releaseAt - 0.08 or t > endsAt + 0.15 then
					return nil
				end
				local centre = boardCentre(t)
				spin = (t - (st.releaseAt - 0.08)) * math.pi * 4 -- two turns a second, end over end about the ring axis
				local basis = CFrame.fromMatrix(Vector3.zero, axis, UP)
				return CFrame.new(centre) * basis * CFrame.fromAxisAngle(Vector3.xAxis, spin), 1.0 -- long axis (Z) turns about the ring axis (X)
			end,
			glow = function(t)
				return envelope(t, st.releaseAt - 0.1, endsAt + 0.1, 0.06, 0.2)
			end,
			hot = function(t)
				return envelope(t, st.releaseAt - 0.05, endsAt, 0.05, 0.1)
			end,
		})
		addLayer(st, function(t)
			if t >= st.releaseAt - 0.02 and not released then
				released = true
				cue("KickFlip", st, origin)
				speedFlare(st, holder)
			end
			if t < st.releaseAt then
				hide(ringCore)
				hide(ringBody)
				hide(ringHaze)
				return true
			end
			local grow = easeOut(window(t, st.releaseAt, at), 2)
			local fade = window(t, endsAt, math.min(st.tailUntil, endsAt + 0.35))
			local d = RING_D * (0.35 + 0.65 * grow)
			local centre = ringAt
			-- The ring stands upright, its axis 45 degrees off the lane (an ellipse from the follow camera, never a bullseye).
			local frame = CFrame.fromMatrix(centre, UP:Cross(axis).Unit, axis) -- RingTorus turns about its +Y: Y = axis
			show(ringCore, frame, Vector3.new(d * 0.92, d * 0.104 * 0.8, d * 0.92), math.clamp(fade * 1.2, 0, 1))
			show(ringBody, frame, Vector3.new(d, d * 0.104 * 1.6, d), math.clamp(fade, 0, 1))
			show(ringHaze, frame * CFrame.new(0, -0.6, 0), Vector3.new(d * 1.12, d * 0.104 * 1.6, d * 1.12), math.clamp(0.4 + fade * 0.6, 0, 1))
			stamp(st, "kickRing", (centre.Y - origin.Y + d / 2) * (1 - fade))
			local bc = boardCentre(math.min(t, endsAt))
			st.wakePos = bc
			if not turned and t >= at + half then
				turned = true
				cue("BoardTurn", st, bc)
				burst(st, "Energy", "Starburst", { at = cameraFacing(bc), size = 9, lifetime = 0.3, brightness = 2.2, color = TINT_SILVER })
				addRing(st, onFloor(st, bc), 3, 8, t, t + 0.4, VIOLET)
			end
			if not caught and t >= endsAt then
				caught = true
				cue("BoardCatch", st, origin)
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin), size = 14, lifetime = 0.45, color = TINT })
			end
			if Species and st.quality == "Full" and not st.wakeOn then
				st.wakeOn = burst(st, SPECIES_LIB, "StarWake", { at = function()
					return CFrame.new(st.wakePos or origin)
				end, size = 6, loopFor = math.max(0.1, endsAt - t), color = TINT_SILVER })
			end
			if fade >= 1 then
				free(st, ringCore)
				free(st, ringBody)
				free(st, ringHaze)
				return false
			end
			return true
		end)
		st.perform = function(t, motion)
			local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.25)
			local hang = envelope(t, st.releaseAt - 0.05, endsAt + 0.05, 0.08, 0.15)
			pose(motion, "legL", rot(30, 0, 0), load)
			pose(motion, "legR", rot(30, 0, 0), load)
			pose(motion, "legL", rot(-55, 0, 0), strike) -- the kick
			pose(motion, "legR", rot(-40, 0, 0), strike)
			pose(motion, "spine", rot(-14, 0, 0), strike + hang * 0.5)
			pose(motion, "head", rot(12, 0, 0), strike)
			wingSpread(motion, load * 0.6 + hang, 55, 0)
			pose(motion, "tail", rot(-15, 0, 0), strike)
			addLift(motion, 2.6 * hang)
			return recover
		end
		return
	end

	-- Carving passes.
	local side = if beat == 2 then -1 else 1
	local casterAt = onFloor(st, st.origin or origin)
	local reach = fp.radius or fp.length or 22
	local fadeEnd = math.min(st.tailUntil, at + 0.34)
	local arcs = {}
	local count = if beat == 2 then 3 else 1
	for i = 1, count do
		arcs[i] = {
			body = mesh(st, "CrescentThick", { material = Enum.Material.Metal, color = SILVER, outline = true, outlineColor = VIOLET_DEEP, transparency = 1 }),
			lip = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = VIOLET_LIGHT, outline = false, transparency = 1 }), -- gate 2: a deep violet lip lost the brightest 5%
			core = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
			haze = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = SPACE, outline = false, transparency = 1 }),
		}
	end
	local line = ownPart(st, Enum.PartType.Block, VIOLET, Enum.Material.Neon, Vector3.new(0.6, 0.12, 1), 1)
	local lineCore = ownPart(st, Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(0.22, 0.14, 1), 1)
	local released, landed = false, false
	addBoard(st, holder, {
		glow = function(t)
			return envelope(t, st.releaseAt - 0.08, at + 0.2, 0.06, 0.15)
		end,
		hot = function(t)
			return envelope(t, st.releaseAt - 0.04, at + 0.12, 0.04, 0.1) * 0.6
		end,
	})
	local carveFrom = nil
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			cue("BoardCarve", st, casterAt)
			speedFlare(st, holder)
			if holder.board.model then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(holder.board:Tail()), size = 6, lifetime = 0.35, velocity = -dir * 6, color = TINT_SILVER })
			end
		end
		-- The carve line follows the board from release (the dash) and fades behind it.
		local tail = if holder.board.model then holder.board:Tail() else casterAt
		if t >= st.releaseAt and not carveFrom then
			carveFrom = casterAt + dir * 1.5 -- inside the footprint (the board tail starts behind the caster)
		end
		if carveFrom then
			local to = onFloor(st, tail)
			local span = flat(to - carveFrom)
			local len = math.max(0.5, span.Magnitude)
			local lineFade = window(t, at + 0.1, fadeEnd)
			local frame = CFrame.lookAlong((carveFrom + to) / 2 + UP * 0.08, if span.Magnitude > 0.1 then span.Unit else dir)
			place(st, line, frame, Vector3.new(0.7, 0.12, len), math.clamp(0.1 + lineFade, 0, 1))
			place(st, lineCore, frame + UP * 0.02, Vector3.new(0.25, 0.14, len), math.clamp(lineFade * 1.2, 0, 1))
		end
		if t < st.releaseAt - 0.03 then
			for _, a in arcs do
				hide(a.body)
				hide(a.lip)
				hide(a.core)
				hide(a.haze)
			end
			return true
		end
		local k = easeOut(window(t, st.releaseAt - 0.03, at + 0.08), 2)
		local fade = clamp01((t - (at + 0.08)) / math.max(0.05, fadeEnd - (at + 0.08)))
		for i, a in arcs do
			local base, tangent, chord, height
			if beat == 1 then
				-- Sweeps across the fan from the left to the right at 0.55 of the reach, facing out.
				-- Kept inside the F-S fan (120 degrees): the 14 chord at 0.68 of the reach spans +-25 degrees, so the base sweeps
				-- +-30 (gate 4: law 10 p95 0.14 with a +-55 sweep at 0.55).
				local yaw = rad(-30 + 60 * k)
				local ray = CFrame.fromAxisAngle(UP, -yaw) * dir
				base = casterAt + ray * (reach * 0.68)
				tangent = rightOf(ray)
				chord, height = 14, 10
			elseif beat == 2 then
				-- Three arcs stand along the dash path as an S: each rises as the board passes it, yawed +-35 degrees.
				local frac = (i - 0.5) / count
				local sideOff = side * (if i == 2 then -2.5 else 2.5)
				base = casterAt + dir * (4 + (reach * 0.9) * frac) + right * sideOff
				tangent = CFrame.fromAxisAngle(UP, rad(if i % 2 == 0 then 35 else -35)) * right
				chord, height = 12, 10
				local ki = window(t, st.releaseAt - 0.03 + (i - 1) * 0.05, at + (i - 1) * 0.04)
				k = easeOut(ki, 2)
			else
				-- The cut back throws one wide arc out across the fan, facing the follow camera.
				base = casterAt + dir * (4 + (reach * 0.85 - 4) * k)
				tangent = right
				chord, height = 24, 10
			end
			local h = height * (0.3 + 0.7 * k)
			local alpha = math.clamp(fade * 1.1, 0, 1)
			showArch(a.body, base, tangent, chord, h, alpha)
			showArch(a.lip, base + UP * 0.25, tangent, chord * 0.98, h * 1.02, alpha, 0.03 * chord)
			showArch(a.core, base + UP * 0.35, tangent, chord * 0.9, h * 1.03, math.clamp(alpha * 1.2, 0, 1), 0.02 * chord)
			local away = flat(base - (Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position or casterAt))
			away = if away.Magnitude > 0.1 then away.Unit else dir
			showArch(a.haze, base + away * 0.9 - UP * 0.2, tangent, chord * 1.1, h * 1.12, math.clamp(0.45 + fade * 0.55, 0, 1), 0.1 * chord)
			stamp(st, "arc" .. i, chord * h * (1 - fade))
			if i == 1 then
				st.arcPos = base + UP * h
			end
			if i == 1 and not st.arcTrail and st.quality == "Full" then
				st.arcTrail = burst(st, "Energy", "SparkShower", { at = function()
					return CFrame.new(st.arcPos or casterAt)
				end, size = 7, loopFor = math.max(0.1, fadeEnd - t), color = TINT_SILVER })
			end
		end
		if t >= at and not landed then
			landed = true
			local hitAt = if beat == 3 then casterAt + dir * reach * 0.6 else casterAt + dir * reach * 0.5
			burst(st, "Energy", "Starburst", { at = cameraFacing(hitAt + UP * 4), size = 8, lifetime = 0.28, brightness = 2.0, color = TINT_SILVER })
			addRing(st, onFloor(st, hitAt), 2, 7, t, t + 0.35, VIOLET)
		end
		if fade >= 1 then
			for _, a in arcs do
				free(st, a.body)
				free(st, a.lip)
				free(st, a.core)
				free(st, a.haze)
			end
			return false
		end
		return true
	end)
	-- Performance: the carve banks the body into the turn and pumps the legs; the outer wing lifts as a sail.
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		pose(motion, "spine", rot(0, side * 16, side * 20), load)
		pose(motion, "spine", rot(0, -side * 22, -side * 24), strike)
		pose(motion, "head", rot(0, side * 18, -side * 10), strike)
		pose(motion, "legL", rot(28, 0, 0), load)
		pose(motion, "legR", rot(28, 0, 0), load)
		pose(motion, "legL", rot(-12, 0, side * 10), strike)
		pose(motion, "legR", rot(-12, 0, side * 10), strike)
		pose(motion, side > 0 and "wingL" or "wingR", rot(0, 0, side > 0 and -50 or 50), load + strike * 0.7)
		pose(motion, side > 0 and "tipL" or "tipR", rot(0, 0, side > 0 and -20 or 20), load + strike * 0.7)
		pose(motion, "tail", rot(0, side * 15, 0), strike)
		addLift(motion, 0.6 * strike)
		return recover
	end
end

-- E · Star surf (rework 1, lead return 2 Dec 07:30). The wave stands side-on ACROSS the lane, 18-30 studs ahead of the
-- caster (never over the follow camera): seven WaveCurl sections (five Reduced) span the lane and its shoulders, the
-- centre 22 tall and the shoulders tapering, their curls toward the camera so the concave face is seen square-on. The
-- body is opaque deep violet (SmoothPlastic, palette-dark outline), the face a darker space violet, and a lit silver
-- crest (a white-hot lip on a silver foam band) runs along the top. A galaxy turns inside the face (a spiral disc, a
-- white hub, orbiting star motes and the StarGalaxy flipbook). The puffin rides its board across the upper face under
-- the lip (the board leaves the caster in the wind-up to carry it, as in the Q). The wave rises in the wind-up and keeps
-- its distance ahead of the caster through the server Dive (it rides down the lane with it), then the lip crashes
-- forward in a star break.
local WAVE_H = 26 -- the box (gate 10 measured its top 1.1 under the size); the visible crest (0.9 h) about 23
local WAVE_AHEAD = 25 -- the lip edge, studs ahead of the caster; the crest about 28, the back base about 36 (gate 7: at
-- 20 the rider's head on the crest, 24.6 up, was above the frame top)
local WAVE_DEPTH = 14
local WAVE_W = 84 -- across the lane and its shoulders
-- WaveCurl profile (tools/vfx_mesh_kit/shapes.py): pivot at the floor at mid depth; the crest top is 0.9 h at
-- z -0.21 depth, the lip edge 0.54-0.63 h at z -0.40..-0.45 depth, the back base +0.36 depth; a section's height falls
-- to 0.67 at its ends, so sections overlap 2.4x to keep one continuous crest.
local CREST_Y, CREST_Z, LIP_Y, LIP_Z = 0.9, -0.21, 0.6, -0.43
local WAVE_H_KIT = 22
function Moves.E(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = fpPart(st, 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(d)
	local o = onFloor(st, fp.origin or st.origin)
	local L = fp.length or 95
	local a0, a1 = partTimes(st, 1)
	if a1 <= a0 then
		a1 = a0 + 0.7
	end
	local reduced = st.quality == "Reduced"
	local N = if reduced then 7 else 9
	local sk = speedK(st)
	local H = WAVE_H
	local WT = WAVE_W * (1 + 0.15 * sk) -- a full board widens the wave 15% (its height stays inside the follow frame)
	local SW = WT / N
	local crashAt = math.max(a1, st.contactAt or a1) + 0.25 -- the lip breaks just after the Launch lands
	local sections = {}
	for i = 1, N do
		local u = (i - (N + 1) / 2) / ((N - 1) / 2) -- -1 .. 1 across the wave
		sections[i] = {
			x = u * (WT - SW) / 2,
			lined = math.abs(u) <= 0.51, -- the level crest carries the silver crest and the white-hot lip
			k = 0.42 + 0.58 * (1 - u ^ 4), -- a level crest across the lane, the shoulders falling to about 9
			lag = math.abs(u) * 0.12, -- the shoulders rise a beat after the centre
			body = mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = WAVE_BODY, outline = false, transparency = 1 }),
			face = mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = SPACE_MID, outline = false, transparency = 1 }),
			foam = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = SILVER_LIGHT, outline = false, transparency = 1 }),
			lip = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
		}
	end
	local galaxy = mesh(st, "SpiralDisc", { material = Enum.Material.Neon, color = NEBULA, outline = true, outlineColor = SPACE, transparency = 1 })
	local hub = ownPart(st, Enum.PartType.Ball, CORE, Enum.Material.Neon, Vector3.one * 2.4, 1, "orb")
	if galaxy then
		pcall(function()
			galaxy:Spin(rad(160))
		end)
	end
	local MOTES = if reduced then 6 else 12
	local motes = {}
	for m = 1, MOTES do
		motes[m] = { part = ownPart(st, Enum.PartType.Ball, if m % 3 == 0 then NEBULA else CORE, Enum.Material.Neon, Vector3.one * 0.7, 1, "orb"), phase = m / MOTES }
	end
	local rider = newPuffin(st, "StarglideSurfer", 1.4) -- 5.7 tall: its head just under the crest line
	rider:SetAlpha(1)
	st.props = st.props or {}
	table.insert(st.props, rider)

	-- The caster's progress down the lane (the server Dive), read from its root; the sweep clock if it can't be read.
	local function progress(t)
		local root = casterRoot(st)
		local p = if root then flat(root.Position - o):Dot(d) else L * window(t, a0, a1)
		return math.clamp(p, 0, L)
	end
	-- The wave's base frame: X across the lane, Y up, the curl (-Z) toward the camera; the pivot under its back.
	local waveS = 0
	local function waveFrame()
		local pivot = o + d * (waveS + WAVE_AHEAD - LIP_Z * WAVE_DEPTH)
		return CFrame.fromMatrix(pivot, UP:Cross(d).Unit, UP)
	end
	local function riderLocal(t)
		local ride = smooth(window(t, st.releaseAt - 0.05, crashAt))
		local x = (0.72 - 0.24 * ride) * WT * 0.5 -- the right shoulder toward the centre, clear of the HUD health bar
		local u = x / (WT * 0.5)
		local k = 0.42 + 0.58 * (1 - u ^ 4)
		local depth = WAVE_DEPTH * (0.75 + 0.25 * k)
		return Vector3.new(x, math.min(15, H * k * 0.66), depth * -0.52), ride -- high on the face, under the crest line
	end
	-- The board leaves the caster to carry the surfer (it rises and fades in the wind-up, comes back over the tail).
	local function boardAway(t)
		return smooth(window(t, st.windupAt + 0.15, st.windupAt + 0.55)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil - 0.1)))
	end
	addBoard(st, holder, {
		glow = function(t)
			return envelope(t, st.windupAt, st.releaseAt, 0.2, 0.3) * 0.8
		end,
		free = function(t)
			local k = boardAway(t)
			local home = boardFrame(st)
			if k <= 0 or not home then
				return nil
			end
			return home + UP * (10 * k), nil
		end,
		alpha = boardAway,
	})
	local released, crashed, galaxyFlip = false, false, nil
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			cue("WaveClimb", st, o + d * (WAVE_AHEAD + 6))
			speedFlare(st, holder)
		end
		if t <= crashAt then
			waveS = progress(t)
		end
		local base = waveFrame()
		local brk = window(t, crashAt, crashAt + 0.5)
		for _, sec in sections do
			local rise = easeOut(window(t, st.windupAt + 0.15 + sec.lag, st.releaseAt + 0.1 + sec.lag), 2)
			-- never under 8.5 tall while seen (a low curl counts as floor art for law 10): it fades in and out instead
			local h = math.max(8.5, H * sec.k * rise * (1 - 0.6 * easeIn(brk, 1.5)))
			local alpha = math.clamp(math.max(easeIn(brk, 1.2) * 1.05, 1 - rise * 2.5), 0, 1)
			if rise <= 0.01 then
				hide(sec.body)
				hide(sec.face)
				hide(sec.foam)
				hide(sec.lip)
				continue
			end
			local depth = WAVE_DEPTH * (0.75 + 0.25 * sec.k)
			-- the lip pitches forward toward the camera as the wave breaks
			local frame = base * CFrame.new(sec.x, 0, 0) * CFrame.new(0, 0, -2 * brk) * rot(-30 * easeOut(brk, 2), 0, 0)
			show(sec.body, frame, Vector3.new(SW * 3, h, depth), alpha)
			show(sec.face, frame * CFrame.new(0, 0.05, 0.8), Vector3.new(SW * 2.9, math.max(8.5, h * 0.8), depth * 0.72), math.clamp(alpha * 1.1, 0, 1))
			-- The lit silver crest: a silver foam band along the crest top and a white-hot line on the curling lip's edge
			-- (BeamCylinder lies along +Y; turned across the lane).
			local crestAt = frame * Vector3.new(0, h * (CREST_Y - 0.05), depth * (CREST_Z - 0.12) - 0.4)
			local lipAt = frame * Vector3.new(0, h * (LIP_Y - 0.02), depth * (LIP_Z - 0.04) - 0.6)
			if sec.lined then
				show(sec.foam, CFrame.fromMatrix(crestAt, d, right), Vector3.new(0.128 * 14, SW * 1.04, 0.128 * 14), math.clamp(0.05 + alpha * 1.1, 0, 1))
				show(sec.lip, CFrame.fromMatrix(lipAt, d, right), Vector3.new(0.128 * 7, SW * 1.04, 0.128 * 7), math.clamp(alpha * 1.2, 0, 1))
			else
				hide(sec.foam)
				hide(sec.lip)
			end
		end
		stamp(st, "wave", H * smooth(window(t, st.windupAt + 0.15, st.releaseAt + 0.1)) * (1 - brk))
		-- The galaxy turns inside the face, under the lip.
		local g = envelope(t, st.releaseAt - 0.25, crashAt + 0.2, 0.2, 0.3)
		local normal = (-d * 0.94 + UP * 0.34).Unit -- faces the follow camera
		local gx = UP:Cross(normal).Unit
		local gy = normal:Cross(gx).Unit
		local gCentre = base * Vector3.new(0, WAVE_H_KIT * 0.5, -WAVE_DEPTH * 0.62) -- on the face, over the pet's label (gate 7)
		if g > 0.01 then
			local diam = 12.5 * g
			show(galaxy, CFrame.fromMatrix(gCentre, gx, normal), Vector3.new(diam * 0.983, 0.6, diam), clamp01(1 - g))
			place(st, hub, CFrame.new(gCentre + normal * 0.5), Vector3.one * (2.4 * g), clamp01(1 - g))
			stamp(st, "galaxy", diam * g)
			if Species and not galaxyFlip then
				galaxyFlip = burst(st, SPECIES_LIB, "StarGalaxy", { at = function()
					return CFrame.new(waveFrame() * Vector3.new(0, WAVE_H_KIT * 0.5, -WAVE_DEPTH * 0.62 - 0.4))
				end, size = 22, loopFor = math.max(0.2, crashAt + 0.3 - t), color = TINT_NEBULA })
				if galaxyFlip and galaxyFlip.emitters then
					for _, e in galaxyFlip.emitters do
						e.RotSpeed = NumberRange.new(-120) -- the galaxy turns
					end
				end
			end
			-- Star motes orbit the galaxy's axis inside the face.
			for _, m in motes do
				local a = (t * 0.8 + m.phase) * 2 * math.pi
				-- an ellipse 8.5 x 4.3 (its lowest mote stays 3.5 over the floor: law 10 floor art)
				place(st, m.part, CFrame.new(gCentre + gx * math.cos(a) * 8.5 + gy * math.sin(a) * 4.3 + normal * 0.6), Vector3.one * (0.6 + 0.5 * g), clamp01(1 - g))
			end
		else
			hide(galaxy)
			place(st, hub, CFrame.new(0, -4096, 0), nil, 1)
			for _, m in motes do
				place(st, m.part, CFrame.new(0, -4096, 0), nil, 1)
			end
		end
		-- The surfer: the puffin on its board across the upper face, under the lip.
		local away = boardAway(t)
		local lp, ride = riderLocal(t)
		local seen = math.min(window(t, st.windupAt + 0.35, st.windupAt + 0.6), 1 - window(t, crashAt + 0.1, crashAt + 0.4))
		if seen > 0.01 and away > 0.01 then
			local along = right - d * 0.3
			rider:PivotTo(CFrame.lookAlong(base * lp, along.Unit, UP) * rot(0, 0, -10)) -- riding the crest across the lane
			rider:SetAlpha(clamp01(1 - seen))
			rider:SetGlow(0.6 * seen)
			rider:SetHot(0, seen)
			stamp(st, "rider", (base * lp).Y - o.Y + 5.7)
		else
			rider:SetAlpha(1)
		end
		if st.quality == "Full" and not st.sprayOn and t >= st.releaseAt then
			st.sprayOn = burst(st, "Energy", "SparkShower", { at = function()
				local p = riderLocal(clockOf(st.castId))
				return CFrame.new(waveFrame() * (p + Vector3.new(0, 1.5, 1)))
			end, size = 10, loopFor = math.max(0.2, crashAt - t), color = TINT_SILVER })
		end
		if not crashed and t >= crashAt then
			crashed = true
			-- The break (rework 1: the old crash's floor ring, dust and smoke by the caster out-covered the wave and took
			-- the held frame): a star break off the lip, a silver burst at the crest, a small dark skirt at the wave's foot.
			local at = base * Vector3.new(0, H * LIP_Y, WAVE_DEPTH * LIP_Z)
			cue("WaveBreak", st, at)
			if Species then
				burst(st, SPECIES_LIB, "StarBreak", { at = CFrame.lookAlong(onFloor(st, at), -d), size = 30, lifetime = 1.0, color = TINT })
			end
			burst(st, "Energy", "Starburst", { at = cameraFacing(base * Vector3.new(0, H * CREST_Y, WAVE_DEPTH * CREST_Z)), size = 12, lifetime = 0.35, brightness = 2.4, color = TINT_SILVER })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(onFloor(st, at)), size = 16, lifetime = 0.8, color = TINT_SPACE })
		end
		if brk >= 1 and t > crashAt + 0.6 then
			for _, sec in sections do
				free(st, sec.body)
				free(st, sec.face)
				free(st, sec.foam)
				free(st, sec.lip)
			end
			free(st, galaxy)
			rider:SetAlpha(1)
			return false
		end
		return true
	end)
	-- Performance: the wings carry the climb (raised and beating in the wind-up), then the legs crouch for the ride with
	-- the wings spread level for balance and the tail fan pressed down.
	st.perform = function(t, motion)
		local climb = smooth(window(t, st.windupAt, st.releaseAt))
		local ride = envelope(t, st.releaseAt - 0.05, a1 + 0.1, 0.1, 0.3)
		local land = window(t, a1, a1 + 0.4)
		pose(motion, "spine", rot(20, 0, 0), climb * (1 - ride))
		wingSpread(motion, climb * (1 - ride), 60, 0)
		if climb > 0 and ride < 1 then
			local beat = math.sin(t * 3.2 * 2 * math.pi) * 18 * climb * (1 - ride)
			pose(motion, "wingL", rot(0, 0, -beat), 1)
			pose(motion, "wingR", rot(0, 0, beat), 1)
		end
		pose(motion, "spine", rot(-8, 0, 12), ride)
		pose(motion, "legL", rot(32, 0, 0), ride)
		pose(motion, "legR", rot(32, 0, 0), ride)
		wingSpread(motion, ride, 14, -18)
		pose(motion, "head", rot(-8, 0, 0), ride)
		pose(motion, "tail", rot(14, 0, 0), ride)
		addLift(motion, 1.5 * climb * (1 - ride))
		return land
	end
end

-- F · Board toss. It leaps off; the board grows to 14 and stands on its tail as a silver blade (Neon-hot silver, white
-- rims, a deep-space haze fin), spinning as it skates the lane on the server's sweep front, out and back, a violet cut
-- line opening on the floor behind it; it flashes at the turn and returns under the feet on the second pass.
function Moves.F(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = fpPart(st, 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(d)
	local o = onFloor(st, fp.origin or st.origin)
	local L = fp.length or 70
	local at, endsAt = partTimes(st, 1)
	if endsAt <= at then
		endsAt = at + 0.84
	end
	local half = (endsAt - at) / 2
	local BLADE = 2.0 -- board scale as a blade (14.8 tall)
	local function front(t)
		-- The blade leaves at release (gate 3: a front held until the part start put the release burst at 0.11 s).
		if t < st.releaseAt then
			return 0
		elseif t < at + half then
			return L * window(t, st.releaseAt, at + half)
		end
		return L * (1 - window(t, at + half, endsAt))
	end
	local maxFront = 0
	local function bladeFrame(t)
		local k = easeOut(window(t, st.releaseAt - 0.06, at), 2)
		local scale = 1 + (BLADE - 1) * k
		local back = window(t, endsAt - 0.08, endsAt + 0.06)
		local pos = o + d * front(math.min(t, endsAt)) + UP * (BOARD_LENGTH * 0.5 * scale + 0.25)
		-- The blade faces the follow camera broadside (gate 1: a spinning fin read edge-on half the time) and sways 20
		-- degrees either side as it carves.
		local spinA = rad(20) * math.sin((t - st.releaseAt) * 9)
		local upright = CFrame.new(pos) * CFrame.fromMatrix(Vector3.zero, right, UP) * CFrame.fromAxisAngle(UP, spinA) * rot(90, 0, 0)
		if back > 0 then
			local home = boardFrame(st)
			if home then
				upright = upright:Lerp(home, smooth(back))
				scale = scale + (1 - scale) * smooth(back)
			end
		end
		return upright, scale
	end
	local haze = ownPart(st, Enum.PartType.Block, SPACE, Enum.Material.SmoothPlastic, Vector3.new(5, 15, 0.3), 1, "pane")
	local cut = ownPart(st, Enum.PartType.Block, VIOLET, Enum.Material.Neon, Vector3.new(1.1, 0.12, 1), 1)
	local cutCore = ownPart(st, Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(0.35, 0.14, 1), 1)
	-- The V wake: two spray walls open behind the blade like a hull's bow wake (silver-white lip, violet body, a
	-- deep-space haze behind), 7.5 tall at the blade and falling to 1 at 30 behind it, inside the lane (law 10).
	local WAKE_K = if st.quality == "Reduced" then 4 else 7
	local WAKE_LEN = 30
	local laneHalf = math.max(3, (fp.width or 14) * 0.5 - 0.8)
	local wake = {}
	for side = -1, 1, 2 do
		for k = 1, WAKE_K do
			table.insert(wake, {
				side = side,
				k = k,
				body = ownPart(st, Enum.PartType.Block, VIOLET, Enum.Material.Neon, Vector3.new(0.5, 1, 1), 1, "pane"),
				lip = ownPart(st, Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(0.6, 0.5, 1), 1, "beam"),
				haze = ownPart(st, Enum.PartType.Block, SPACE, Enum.Material.SmoothPlastic, Vector3.new(0.4, 1, 1), 1, "pane"),
			})
		end
	end
	addBoard(st, holder, {
		free = function(t)
			if t < st.releaseAt - 0.06 or t > endsAt + 0.06 then
				return nil
			end
			return bladeFrame(t)
		end,
		glow = function(t)
			return envelope(t, st.releaseAt - 0.08, endsAt, 0.06, 0.12)
		end,
		hot = function(t)
			return envelope(t, st.releaseAt - 0.06, endsAt - 0.04, 0.05, 0.1)
		end,
	})
	local released, turned, caught = false, false, false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			cue("BoardToss", st, o)
			speedFlare(st, holder)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(o + UP * 4), size = 8, lifetime = 0.25, color = TINT_SILVER })
		end
		if t < st.releaseAt - 0.06 then
			return true
		end
		local frame, scale = bladeFrame(math.min(t, endsAt))
		local f = front(math.min(t, endsAt))
		maxFront = math.max(maxFront, f)
		local flying = envelope(t, st.releaseAt - 0.04, endsAt, 0.05, 0.08)
		place(st, haze, frame * CFrame.new(0, -0.9 * scale, 0.2 * scale) * rot(90, 0, 0), Vector3.new(3.4 * scale, BOARD_LENGTH * scale * 1.05, 0.3),
			math.clamp(1 - 0.6 * flying, 0, 1))
		stamp(st, "blade", BOARD_LENGTH * scale * flying)
		-- The V wake follows the blade's motion (out, then back), clipped to the lane's length.
		local ft = math.min(t, endsAt)
		local m = if ft < at + half then d else -d
		local wakeK = envelope(t, st.releaseAt - 0.04, endsAt + 0.1, 0.03, 0.25)
		for _, w in wake do
			local u0 = (w.k - 1) / WAKE_K * WAKE_LEN
			local u1 = w.k / WAKE_K * WAKE_LEN
			local a0 = f - (if m == d then u0 else -u0)
			local a1 = f - (if m == d then u1 else -u1)
			a0, a1 = math.clamp(a0, 0, L), math.clamp(a1, 0, L)
			local seg = math.abs(a1 - a0)
			if wakeK <= 0.01 or seg < 0.3 then
				place(st, w.body, CFrame.new(0, -4096, 0), nil, 1)
				place(st, w.lip, CFrame.new(0, -4096, 0), nil, 1)
				place(st, w.haze, CFrame.new(0, -4096, 0), nil, 1)
				continue
			end
			local x0 = math.min(laneHalf, 1.6 + u0 * 0.32) * w.side
			local x1 = math.min(laneHalf, 1.6 + u1 * 0.32) * w.side
			local p0 = o + d * a0 + right * x0
			local p1 = o + d * a1 + right * x1
			local hgt = (7.5 * (1 - (u0 + u1) * 0.5 / WAKE_LEN) + 1) * wakeK
			local along = (p1 - p0)
			local len = along.Magnitude + 0.4
			local mid = (p0 + p1) * 0.5
			local frame = CFrame.lookAlong(mid + UP * (hgt * 0.5), along.Unit, UP)
			local fade = 1 - wakeK
			place(st, w.body, frame, Vector3.new(0.5, hgt, len), math.clamp(fade + 0.05, 0, 1))
			place(st, w.lip, frame * CFrame.new(0, hgt * 0.5, 0), Vector3.new(0.7, 0.6, len), math.clamp(fade, 0, 1))
			place(st, w.haze, frame * CFrame.new(0.55 * w.side, -0.2, 0), Vector3.new(0.4, hgt * 1.05, len), math.clamp(0.3 + 0.7 * fade, 0, 1))
		end
		-- The floor cut runs from the lane origin to the farthest point the blade reached, fading after the catch.
		local cutFade = window(t, endsAt, st.tailUntil)
		if maxFront > 0.5 then
			local mid = o + d * (maxFront * 0.5) + UP * 0.08
			place(st, cut, CFrame.lookAlong(mid, d), Vector3.new(1.1, 0.12, maxFront), math.clamp(0.05 + cutFade, 0, 1))
			place(st, cutCore, CFrame.lookAlong(mid + UP * 0.02, d), Vector3.new(0.35, 0.14, maxFront), math.clamp(cutFade * 1.2, 0, 1))
		end
		if Species and not st.wakeOn and t >= at then
			st.wakeOn = burst(st, SPECIES_LIB, "StarWake", { at = function()
				local tt = clockOf(st.castId)
				return CFrame.lookAlong(o + d * front(math.min(tt, endsAt)) + UP * 3, if tt < at + half then -d else d)
			end, size = 14, loopFor = math.max(0.2, endsAt - t), color = TINT_SILVER })
		end
		if st.quality == "Full" and not st.sprayOn and t >= at then
			st.sprayOn = burst(st, "Energy", "SparkShower", { at = function()
				local tt = clockOf(st.castId)
				return CFrame.new(o + d * front(math.min(tt, endsAt)) + UP * 1)
			end, size = 8, loopFor = math.max(0.2, endsAt - t), color = TINT_SILVER })
		end
		if not turned and t >= at + half then
			turned = true
			local p = o + d * L + UP * 7
			cue("BladeTurn", st, p)
			burst(st, "Energy", "Starburst", { at = cameraFacing(p), size = 16, lifetime = 0.35, brightness = 2.4, color = TINT_SILVER })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(onFloor(st, o + d * L)), size = 18, lifetime = 0.5, color = TINT })
		end
		if not caught and t >= endsAt then
			caught = true
			cue("BoardCatch", st, o)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(o), size = 12, lifetime = 0.45, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(o), size = 12, lifetime = 0.6, color = TINT_SPACE })
		end
		return t < st.tailUntil
	end)
	-- Performance: a crouch, then the leap off the board (legs tucked, wings up and beating) held while the board flies;
	-- it lands as the board returns.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.05))
		local hang = envelope(t, st.releaseAt - 0.06, endsAt + 0.05, 0.08, 0.15)
		local land = window(t, endsAt, endsAt + 0.3)
		pose(motion, "legL", rot(34, 0, 0), load * (1 - hang))
		pose(motion, "legR", rot(34, 0, 0), load * (1 - hang))
		pose(motion, "spine", rot(10, 0, 0), load * (1 - hang))
		pose(motion, "legL", rot(-45, 0, 0), hang)
		pose(motion, "legR", rot(-45, 0, 0), hang)
		pose(motion, "head", rot(-12, 0, 0), hang)
		wingSpread(motion, hang, 48, 0)
		if hang > 0 then
			local beat = math.sin(t * 3.0 * 2 * math.pi) * 22 * hang
			pose(motion, "wingL", rot(0, 0, -beat), 1)
			pose(motion, "wingR", rot(0, 0, beat), 1)
		end
		pose(motion, "tail", rot(-12, 0, 0), hang)
		addLift(motion, 3.2 * hang)
		return land
	end
end

-- R · Cosmic blast. Both wings forward: a fan-cone opens from the mouth (the pet's wrists, the avatar's hand). Seven
-- ray blades (violet Neon wedges with white-hot cores and deep-space haze backs) lie over the F-M fan, rising from the
-- mouth to 18 at the rim, where a curved rim wall 18 tall stands (violet, a white-hot top edge, haze behind). Star
-- specks stream out along the blades. Three pulses flare it (the server's three parts); the last pushes. The fan lies
-- on the floor plane and opens sideways, so nothing round faces the camera.
local R_HEIGHT = 18
-- Rework 1 (lead return 2 Dec: Full 0.79 / Reduced 0.77 against 0.25-0.40, a camera-facing violet wash): nothing within 8
-- studs of the mouth, the outer arc (the near arc in the camera cone) drops low, the blades are thin low fins further
-- out, and a silver-white core streak with streaming star specks runs down the fan's axis.
local R_NEAR = 8
function Moves.R(st)
	local holder = holderFor(st)
	st.holder = holder
	local fp = fpPart(st, 1)
	local d = unitFlat(fp.direction or st.direction, st.direction)
	local vertex = onFloor(st, fp.origin or st.origin)
	local radius = fp.radius or 32
	local reduced = st.quality == "Reduced"
	local sk = speedK(st)
	local Hh = R_HEIGHT * (1 + 0.15 * sk)
	local lastAt = select(1, partTimes(st, #st.parts))
	local holdEnd = lastAt + 0.18
	local fadeEnd = math.min(st.tailUntil, holdEnd + 0.45)
	local blades = {}
	local yaws = if reduced then { -40, 0, 40 } else { -50, -25, 0, 25, 50 }
	for j, yaw in yaws do
		blades[j] = {
			ray = CFrame.fromAxisAngle(UP, rad(-yaw)) * d,
			k = 0.34 * (1 - 0.35 * math.abs(yaw) / 50), -- low fins, lower toward the near arc
			body = ownPart(st, "Wedge", VIOLET, Enum.Material.Neon, Vector3.new(0.45, 1, 1), 1, "shard"),
			core = ownPart(st, "Wedge", CORE, Enum.Material.Neon, Vector3.new(0.22, 1, 1), 1, "shard"),
			haze = ownPart(st, "Wedge", SPACE, Enum.Material.SmoothPlastic, Vector3.new(0.3, 1, 1), 1, "shard"),
		}
	end
	-- The core streak down the fan's axis (white-hot inside a silver sheath) and the star specks streaming out.
	local streakCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	local streakSheath = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = SILVER_LIGHT, outline = false, transparency = 1 })
	local SPECKS = if reduced then 8 else 18
	local specks = {}
	for k = 1, SPECKS do
		specks[k] = {
			ray = CFrame.fromAxisAngle(UP, rad((hash(k * 5.3) - 0.5) * 110)) * d,
			phase = hash(k * 2.9),
			lift = 1.5 + 9 * hash(k * 7.7),
			size = 0.5 + 0.7 * hash(k * 3.1),
			part = ownPart(st, Enum.PartType.Ball, if k % 4 == 0 then NEBULA elseif k % 3 == 0 then SILVER_LIGHT else CORE, Enum.Material.Neon, Vector3.one, 1, "orb"),
		}
	end
	local SEG = if reduced then 5 else 7
	local rim = {}
	-- Rim tines, not a continuous wall (gate 2: a solid 140-degree wall read as a violet screen at 0.84 cover).
	local segW = (2 * radius * math.sin(rad(140 / SEG / 2))) * 0.3
	for k = 1, SEG do
		local a = -70 + (k - 0.5) * 140 / SEG
		rim[k] = {
			ray = CFrame.fromAxisAngle(UP, rad(-a)) * d,
			k = 1 - 0.72 * (a / 70) ^ 2, -- 18 at the centre, low at the near arc
			body = ownPart(st, Enum.PartType.Block, VIOLET, Enum.Material.Neon, Vector3.new(segW, 1, 0.9), 1, "pane"),
			edge = ownPart(st, Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(segW, 1.2, 1.0), 1, "pane"),
			haze = ownPart(st, Enum.PartType.Block, SPACE, Enum.Material.SmoothPlastic, Vector3.new(segW + 0.3, 1, 0.6), 1, "pane"),
		}
	end
	local mouthFlare = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	addBoard(st, holder, {
		glow = function(t)
			return envelope(t, st.windupAt + 0.1, holdEnd, 0.2, 0.2) * 0.7
		end,
	})
	local released = false
	local pulsed = {}
	addLayer(st, function(t)
		local mouth = mouthPoint(st) or (vertex + UP * 3)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			cue("CosmicBlast", st, mouth)
			speedFlare(st, holder)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(mouth), size = 7, lifetime = 0.3, color = TINT })
		end
		-- Wind-up: the mouth gathers (a white star growing between the wings).
		local gather = smooth(window(t, st.windupAt + 0.05, st.releaseAt))
		local open = easeOut(window(t, st.releaseAt, st.contactAt), 2)
		local fade = window(t, holdEnd, fadeEnd)
		local pulse = 0
		for i = 1, #st.parts do
			local pa = partTimes(st, i)
			pulse = math.max(pulse, envelope(t, pa - 0.02, pa + 0.16, 0.02, 0.12))
			if t >= pa and not pulsed[i] then
				pulsed[i] = true
				cue("BlastPulse", st, mouth)
				local rimMid = vertex + d * radius + UP * (Hh * 0.6)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(rimMid), size = 16 + 4 * i, lifetime = 0.45, color = TINT })
				if Species then
					for j, b in blades do
						if not reduced or j % 2 == 1 then
							if j % 2 == i % 2 or reduced then
								burst(st, SPECIES_LIB, "StarStream", { at = CFrame.lookAlong(vertex + b.ray * (radius * 0.5) + UP * (Hh * 0.35), b.ray),
									size = radius * 0.7, lifetime = 0.9, color = TINT_SILVER })
							end
						end
					end
				end
				if i == #st.parts then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(vertex + d * radius), size = 30, lifetime = 0.9, color = TINT_SPACE })
				end
			end
		end
		if mouthFlare then
			local s = 1.5 + 3 * gather * (1 - open * 0.4) + 2 * pulse -- smaller (rework 1: the white mouth burst filled the lower centre)
			local a = math.clamp(1 - math.max(gather, open) * (1 - fade), 0, 1)
			show(mouthFlare, cameraFacing(mouth) * rot(0, 180, t * 90), Vector3.new(1, 0.935, 0.125) * s, a)
		end
		local reach = radius * open
		for _, b in blades do
			if open <= 0.01 then
				place(st, b.body, CFrame.new(0, -4096, 0), nil, 1)
				place(st, b.core, CFrame.new(0, -4096, 0), nil, 1)
				place(st, b.haze, CFrame.new(0, -4096, 0), nil, 1)
				continue
			end
			local Lb = math.max(1, reach - R_NEAR)
			local hb = Hh * b.k * open * (1 + 0.08 * pulse)
			local centre = vertex + b.ray * (R_NEAR + Lb / 2)
			-- WedgePart: its tall face is at +Z; looking along -ray puts the tall end at the rim, the edge at the mouth.
			local frame = CFrame.lookAlong(centre + UP * (hb / 2), -b.ray)
			local alpha = math.clamp(fade * 1.1, 0, 1)
			place(st, b.body, frame, Vector3.new(0.8, hb, Lb), alpha)
			place(st, b.core, CFrame.lookAlong(centre + UP * (hb * 0.62 / 2) + b.ray * (Lb * 0.01), -b.ray),
				Vector3.new(0.4 + 0.3 * pulse, hb * 0.62, Lb * 0.98), math.clamp(alpha * 1.2, 0, 1))
			place(st, b.haze, CFrame.lookAlong(centre + UP * (hb * 1.12 / 2) + b.ray * 1.2, -b.ray),
				Vector3.new(0.5, hb * 1.12, Lb * 1.04), math.clamp(0.4 + fade * 0.6, 0, 1))
		end
		for _, seg in rim do
			if open <= 0.01 then
				place(st, seg.body, CFrame.new(0, -4096, 0), nil, 1)
				place(st, seg.edge, CFrame.new(0, -4096, 0), nil, 1)
				place(st, seg.haze, CFrame.new(0, -4096, 0), nil, 1)
				continue
			end
			local hw = Hh * seg.k * open
			local base = vertex + seg.ray * math.max(reach, R_NEAR)
			local alpha = math.clamp(fade * 1.1, 0, 1)
			place(st, seg.body, CFrame.lookAlong(base + UP * (hw / 2), seg.ray), Vector3.new(segW, hw, 0.9), alpha)
			place(st, seg.edge, CFrame.lookAlong(base + UP * (hw - 0.4), seg.ray), Vector3.new(segW, 1.2 + 0.8 * pulse, 1.0), math.clamp(alpha * 1.15, 0, 1))
			place(st, seg.haze, CFrame.lookAlong(base + seg.ray * 1.1 + UP * (hw * 1.08 / 2), seg.ray), Vector3.new(segW + 0.3, hw * 1.08, 0.6),
				math.clamp(0.35 + fade * 0.65, 0, 1))
		end
		stamp(st, "fan", Hh * open * (1 - fade))
		-- The core streak and the specks.
		if open > 0.01 and reach > R_NEAR + 1 then
			local len = reach - R_NEAR
			local mid = vertex + d * (R_NEAR + len / 2) + UP * 3.2
			local along = CFrame.fromMatrix(mid, rightOf(d), d)
			local a = math.clamp(fade * 1.1, 0, 1)
			show(streakCore, along, Vector3.new(0.128 * (2.2 + 1.6 * pulse), len, 0.128 * (2.2 + 1.6 * pulse)), a)
			show(streakSheath, along, Vector3.new(0.128 * (5 + 2 * pulse), len * 0.98, 0.128 * (5 + 2 * pulse)), math.clamp(0.35 + a, 0, 1))
		else
			hide(streakCore)
			hide(streakSheath)
		end
		local flow = envelope(t, st.contactAt - 0.05, holdEnd + 0.2, 0.08, 0.3)
		for _, sp in specks do
			if flow <= 0.01 or reach <= R_NEAR then
				place(st, sp.part, CFrame.new(0, -4096, 0), nil, 1)
				continue
			end
			local f = (t * 1.9 + sp.phase) % 1
			local p = vertex + sp.ray * (R_NEAR + (reach - R_NEAR) * f) + UP * (1 + sp.lift * f * (Hh / 18))
			place(st, sp.part, CFrame.new(p), Vector3.one * sp.size * (1 + 0.6 * pulse), clamp01(1 - flow * (1 - f * 0.6)))
		end
		if st.quality == "Full" and not st.streamOn and t >= st.contactAt then
			st.streamOn = burst(st, "Energy", "SparkShower", { at = function()
				return CFrame.new(mouthPoint(st) or mouth)
			end, size = 8, loopFor = math.max(0.2, holdEnd - t), velocity = d * 10, color = TINT_SILVER })
		end
		if fade >= 1 then
			free(st, mouthFlare)
			free(st, streakCore)
			free(st, streakSheath)
			return false
		end
		return true
	end)
	-- Performance: the wings sweep back on the load, then both drive forward together and hold (the kit's "both wings
	-- forward"); the body braces back, the head pushes into the blast, the tail fan presses down.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.04))
		local drive = envelope(t, st.releaseAt - 0.06, holdEnd + 0.1, 0.06, 0.25)
		local recover = window(t, holdEnd, holdEnd + 0.35)
		wingSpread(motion, load * (1 - drive), 25, 40)
		pose(motion, "spine", rot(10, 0, 0), load * (1 - drive))
		wingSpread(motion, drive, 8, -38)
		pose(motion, "tipL", rot(0, -20, 0), drive)
		pose(motion, "tipR", rot(0, 20, 0), drive)
		pose(motion, "spine", rot(-12, 0, 0), drive)
		pose(motion, "head", rot(-10, 0, 0), drive)
		pose(motion, "tail", rot(15, 0, 0), drive)
		pose(motion, "legL", rot(18, 0, 0), drive)
		pose(motion, "legR", rot(18, 0, 0), drive)
		if drive > 0 then
			local shudder = math.sin(t * 40) * 1.5 * drive
			pose(motion, "spine", rot(shudder, 0, 0), 1)
		end
		return recover
	end
end

-- ── Q set piece: deep space (one per client, restored exactly) ──────────────────────────────────
-- b4sky (2 Dec): the grade, the Lighting and the Sky go through the shared SkySetPiece arbiter, which captures the
-- base once for every overlapping sky cast and restores it when the last one ends (a cast that began mid-way through
-- another sky used to save that sky as its base and leave it stuck after both ended).
local SkySetPiece = optional(controllers, "SkySetPiece")
local sky = nil

local function attachSkyLighting(sp)
	if sp.piece then
		return
	end
	local piece = SkySetPiece.Push("S24")
	sp.piece = piece
	sp.saved = { clock = piece:Base("Lighting", "ClockTime"), brightness = piece:Base("Lighting", "Brightness"),
		ambient = piece:Base("Lighting", "Ambient"), outdoor = piece:Base("Lighting", "OutdoorAmbient") }
	if piece:Base("Sky", "StarCount") ~= nil then
		sp.sky = true
		sp.savedSky = { stars = piece:Base("Sky", "StarCount"), celestial = piece:Base("Sky", "CelestialBodiesShown") }
	end
end

-- Soft-hero retrofit (G03): the night's stars and nebula clouds are SphereShell meshes (their own pool id, so the
-- cast's budget is untouched); without the pool they stay the old Neon balls.
local function skyOrb(part, st)
	if not (Pool and MeshKit) then
		return part, nil
	end
	local ok, h = pcall(Pool.Acquire, "SphereShell", { castId = "S24Sky:" .. tostring(st.castId), quality = st.quality, lifetime = 120,
		cframe = PARKED, color = part.Color, material = Enum.Material.Neon, outline = false, transparency = 1 })
	if not ok or not h then
		return part, nil
	end
	-- A Ball part renders at its smallest dimension, so the old flattened nebula clouds drew as balls of that size.
	local size = Vector3.one * math.min(part.Size.X, part.Size.Y, part.Size.Z)
	h:SetSize(size)
	h:PivotTo(part.CFrame * CFrame.new(MeshKit.PivotLocal("SphereShell", size)))
	h:SetTransparency(1)
	h.Part.Name = part.Name
	part:Destroy()
	return h.Part, h
end

local function skyFree(e)
	if e.h then
		pcall(function()
			e.h:Release()
		end)
	else
		e.part:Destroy()
	end
end

local function acquireSky(st, centre)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if sky and not sky.done then
		if st.tailUntil > sky.untilAt then
			sky.untilAt = st.tailUntil
			sky.castId = st.castId -- the sky runs on the latest cast's clock
		end
		if ownerManual then
			attachSkyLighting(sky)
		end
		sky.reused = (sky.reused or 0) + 1
		return sky
	end
	local sp = { startAt = st.windupAt, untilAt = st.tailUntil, centre = centre, stars = {}, parts = {}, castId = st.castId }
	if ownerManual then
		attachSkyLighting(sp)
	end
	local count = if st.quality == "Reduced" then 12 else 30
	local dir = st.direction
	local folder = ownParent()
	for i = 1, count do
		local az = math.atan2(dir.Z, dir.X) + (hash(i * 3.3) - 0.5) * rad(140)
		local el = rad(6 + 26 * hash(i * 7.1))
		local dist = 170 + 70 * hash(i * 1.7)
		local p = centre + Vector3.new(math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)) * dist
		local s = Instance.new("Part")
		s.Shape = Enum.PartType.Ball
		s.Material = Enum.Material.Neon
		s.Color = if i % 5 == 0 then NEBULA elseif i % 3 == 0 then VIOLET_LIGHT else CORE
		s.Size = Vector3.one * (0.8 + 1.6 * hash(i * 9.1))
		s.Anchored, s.CanCollide, s.CanQuery, s.CanTouch, s.CastShadow = true, false, false, false, false
		s.Transparency = 1
		s.CFrame = CFrame.new(p)
		s.Name = "S24Star"
		s.Parent = folder
		local sh
		s, sh = skyOrb(s, st)
		sp.stars[i] = { part = s, h = sh, twinkle = hash(i * 4.4) * math.pi * 2 }
	end
	-- Rework 1 (lead return 2 Dec): a faint pink-violet nebula in world space behind the eight (flattened glowing
	-- clouds facing back along the lane, far past the ribbon), so the night has its third hue.
	sp.nebula = {}
	local across = rightOf(dir)
	for i = 1, (if st.quality == "Reduced" then 3 else 6) do
		local c = Instance.new("Part")
		c.Shape = Enum.PartType.Ball
		c.Material = Enum.Material.Neon
		c.Color = if i % 3 == 0 then VIOLET_DEEP else NEBULA
		c.Size = Vector3.new(60 + 40 * hash(i * 6.1), 22 + 18 * hash(i * 2.3), 6)
		c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, false, false, false, false
		c.Transparency = 1
		local p = centre + dir * (85 + 45 * hash(i * 8.3)) + across * ((hash(i * 3.7) - 0.5) * 150) + UP * (20 + 32 * hash(i * 5.9))
		c.CFrame = CFrame.lookAlong(p, -dir) * CFrame.Angles(0, 0, rad((hash(i * 1.3) - 0.5) * 40))
		c.Name = "S24Nebula"
		c.Parent = folder
		local ch
		c, ch = skyOrb(c, st)
		sp.nebula[i] = { part = c, h = ch, alpha = 0.3 + 0.12 * hash(i * 4.1) }
	end
	sky = sp
	return sp
end

local function stepSky(now)
	local sp = sky
	if not sp then
		return
	end
	-- The sky's times are its cast's times, so read that cast's clock (hit-stop and the gate's frozen holds keep the
	-- night up for the whole cast); once the Director drops the cast, its clock is server time again.
	if sp.castId and sp.untilAt > 0 then
		now = clockOf(sp.castId)
	end
	if now > sp.untilAt + 0.05 then
		sp.done = true
		if sp.piece then
			sp.piece:Pop() -- the grade, Lighting and Sky return to base once no other sky cast holds them
		end
		for _, s in sp.stars do
			skyFree(s)
		end
		for _, c in sp.nebula or {} do
			skyFree(c)
		end
		sky = nil
		return
	end
	local fall = smooth(window(now, sp.startAt, sp.startAt + 0.8))
	-- The night lifts after the last detonation (gate 5: a held empty night after the payoff out-covered the detonation by
	-- 0.002 and became the peak frame); without a liftAt it lifts over the last 0.8 s.
	local liftStart = math.min(sp.liftAt or (sp.untilAt - 0.8), sp.untilAt - 0.3)
	local lift = smooth(window(now, liftStart, math.min(sp.untilAt, liftStart + 1.0)))
	-- The night opens to 75% as the herald drops and goes fully deep at the stop (the wing raise), so the held
	-- detonation is the darkest, widest frame (gate 2: every Q hold tied at 0.89 cover and the picker held the carve).
	local deep = if sp.deepAt then 0.75 + 0.25 * smooth(window(now, sp.deepAt - 0.25, sp.deepAt)) else 1
	local k = fall * (1 - lift) * deep
	sp.k = k
	-- Deep space by the Lighting (this client's own, restored exactly) and a light grade; Neon stays lit, so the
	-- ribbon and the herald stay the brightest pixels.
	if sp.piece then
		local sv = sp.saved
		sp.piece:Set({
			ColorCorrection = {
				Brightness = -0.1 * k,
				Contrast = 0.18 * k,
				Saturation = 0.05 * k,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(242, 238, 255), k), -- light, so the ribbon stays silver-white (rework 1)
			},
			Lighting = {
				ClockTime = (sv.clock + ((24.0 - sv.clock) % 24) * k) % 24,
				Brightness = sv.brightness * (1 - 0.8 * k),
				Ambient = sv.ambient:Lerp(Color3.fromRGB(44, 28, 86), k),
				OutdoorAmbient = sv.outdoor:Lerp(Color3.fromRGB(58, 36, 108), k),
			},
			Sky = sp.sky and {
				StarCount = math.floor(sp.savedSky.stars + (5000 - sp.savedSky.stars) * k),
				CelestialBodiesShown = k < 0.5 and sp.savedSky.celestial,
			} or nil,
		})
	end
	for _, s in sp.stars do
		s.part.Transparency = 1 - k * (0.5 + 0.5 * math.sin(now * 2.6 + s.twinkle) ^ 2)
	end
	for _, c in sp.nebula or {} do
		c.part.Transparency = 1 - k * c.alpha
	end
end

-- Q · Herald's run. The sky opens to deep space. The herald (a brick puffin double on its board, 2.2x) drops from
-- orbit 75 up as a silver streak and carves an upright figure eight over the target (68 across, 1.5 to 31.5 up, its
-- plane leaning 20 degrees away from the camera so both loops read), its trail hanging as a ribbon (white-hot Neon core
-- band over a violet band, a deep-space haze behind). It stops dead at the crossing and raises a wing; the ribbon then
-- detonates in sequence from the entry to the end, each of the server's 8 detonation discs taking a light column down
-- from its ribbon point, a star blast and a violet floor band. The pet climbs out of frame in the wind-up (it is the
-- herald from orbit) and settles back over the tail.
local EIGHT_A, EIGHT_B, EIGHT_LEAN, EIGHT_HALF = 34, 45.1, rad(20), 15.95 -- EIGHT_HALF: the lemniscate's half height (0.354 B)
local CARVE_STEP, DETONATE_AT, DETONATE_STEP = 0.15, 1.6, 0.14 -- = the kit Q part times
function Moves.Q(st)
	local holder = holderFor(st)
	st.holder = holder
	local reduced = st.quality == "Reduced"
	local fp = st.footprint or {}
	local p1 = fpPart(st, 1)
	local dir = unitFlat(p1.direction or st.direction, st.direction)
	local right = rightOf(dir)
	-- The anchor (target floor point): the mean of the 8 carve discs (their offsets are symmetric about it).
	local centre = Vector3.zero
	local n = 0
	for i = 1, math.min(8, #(fp.parts or {})) do
		centre += fp.parts[i].origin
		n += 1
	end
	centre = if n > 0 then onFloor(st, centre / n) else onFloor(st, st.origin + dir * 48)
	-- Fit the eight to the follow frame (gate 1: a target 20 ahead put the 31.5 top above the frame and the loops over
	-- the camera). The lean grows as the anchor comes nearer: the smallest lean from 20 degrees whose top stays under the
	-- frame top (13 + D tan 14.4, D = 24 + the anchor's distance + the top's own forward offset), the bottom loop kept
	-- 1.5 over the floor. A blind cast (48.6 ahead) keeps the 20-degree, 30-tall eight.
	local ahead = math.max(0, flat(centre - st.origin):Dot(dir))
	local lean = EIGHT_LEAN
	for deg = 20, 58 do
		lean = rad(deg)
		local top = 1.5 + 2 * EIGHT_HALF * math.cos(lean)
		if top <= 13 + (24 + ahead + EIGHT_HALF * math.sin(lean)) * 0.2568 - 7 then -- the band half width and a margin (gates 2 and 3 clipped at -0.5 and -4.5)
			break
		end
	end
	local mid = 1.5 + EIGHT_HALF * math.cos(lean)
	st.qLean = math.deg(lean)
	local planeUp = (UP * math.cos(lean) + dir * math.sin(lean)).Unit
	local toward = right:Cross(planeUp).Unit -- the plane normal
	if toward:Dot(dir) > 0 then
		toward = -toward -- faces the follow camera
	end
	local function curve(s)
		local sn, cs = math.sin(s), math.cos(s)
		local den = 1 + sn * sn
		local x = EIGHT_A * cs / den
		local y = EIGHT_B * sn * cs / den
		return centre + right * x + planeUp * y + UP * mid
	end
	local C = st.contactAt
	local R0 = C - 0.075 -- the herald meets the figure eight (s = 0) here
	local function sAt(t)
		return (t - R0) / CARVE_STEP * (math.pi / 4)
	end
	local S_END = 2.5 * math.pi -- one full eight and a quarter back to the crossing
	local stopAt = R0 + S_END / (math.pi / 4) * CARVE_STEP
	local orbit = curve(0) + UP * 58 + dir * 6
	local entryStart = R0 - 0.5
	local function entryPoint(k) -- k 0..1 from orbit to the figure eight's start (a curve bending into the run)
		local a, b, c = orbit, curve(0) + UP * 18 - right * 4, curve(0)
		return a:Lerp(b, k):Lerp(b:Lerp(c, k), k)
	end
	local function heraldAt(t)
		if t < entryStart then
			return nil
		elseif t < R0 then
			local k = easeIn(window(t, entryStart, R0), 1.6)
			local p = entryPoint(k)
			return p, (entryPoint(math.min(1, k + 0.02)) - p)
		elseif t < stopAt then
			local s = sAt(t)
			local p = curve(s)
			return p, curve(s + 0.05) - p
		end
		return curve(S_END), curve(S_END + 0.05) - curve(S_END - 0.05)
	end
	local function detonateTime(s)
		local sm = s % (2 * math.pi)
		return C + DETONATE_AT + (sm - math.pi / 8) / (math.pi / 4) * DETONATE_STEP
	end
	local skyState = acquireSky(st, centre)
	if skyState and (not skyState.deepAt or skyState.deepAt < C + DETONATE_AT - 0.1) then
		skyState.deepAt = C + DETONATE_AT - 0.1
	end
	if skyState then
		skyState.liftAt = math.max(skyState.liftAt or 0, C + DETONATE_AT + 7 * DETONATE_STEP + 0.55)
	end

	-- The ribbon: points along the entry and the run, each with the time the herald passes it and the time it detonates.
	local pts = {}
	local ENTRY_SEG = if reduced then 3 else 6
	for i = 0, ENTRY_SEG - 1 do
		local k = i / ENTRY_SEG
		table.insert(pts, { p = entryPoint(k), at = entryStart + (R0 - entryStart) * (k ^ (1 / 1.6)), det = C + 1.42 + i * 0.03, entry = true })
	end
	local dS = if reduced then math.pi / 6 else math.pi / 12
	local s = 0
	while s <= S_END + 1e-3 do
		table.insert(pts, { p = curve(s), at = R0 + s / (math.pi / 4) * CARVE_STEP, det = math.max(C + 1.55, detonateTime(s)), s = s })
		s += dS
	end
	local segs = {}
	for i = 1, #pts - 1 do
		segs[i] = {
			a = pts[i],
			b = pts[i + 1],
			edge = ownPart(st, Enum.PartType.Block, VIOLET, Enum.Material.Neon, Vector3.new(1, 1, 1), 1, "pane"),
			core = ownPart(st, Enum.PartType.Block, SILVER_LIGHT, Enum.Material.Neon, Vector3.new(1, 1, 1), 1, "pane"),
			haze = ownPart(st, Enum.PartType.Block, SPACE, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1), 1, "pane"),
			flutter = hash(i * 2.7) * math.pi * 2,
		}
	end
	-- The herald and its streak head.
	local herald = newPuffin(st, "StarglideHerald", 2.2)
	herald:SetAlpha(1)
	st.props = st.props or {}
	table.insert(st.props, herald)
	local head = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
	-- The detonation columns (one per server detonation disc) and their floor bands.
	local discs = {}
	for k = 1, 8 do
		local part = fp.parts and fp.parts[8 + k]
		local sk = math.pi / 8 + (k - 1) * math.pi / 4
		discs[k] = {
			floor = if part then onFloor(st, part.origin) else onFloor(st, curve(sk)),
			ribbon = curve(sk),
			carveAt = C + (k - 1) * CARVE_STEP,
			detAt = C + DETONATE_AT + (k - 1) * DETONATE_STEP,
			core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }),
			body = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = VIOLET, outline = true, outlineColor = SPACE, transparency = 1 }),
			radius = (part and part.radius) or 13.6,
		}
	end
	-- The board leaves the caster to carry the herald (it rises and fades in the wind-up, comes back over the tail):
	-- the caster's board stays off the floor outside the discs (gate 4: law 10 counted it as floor art, p95 0.13).
	local function boardAway(t)
		return smooth(window(t, st.windupAt + 0.25, st.windupAt + 0.7)) * (1 - smooth(window(t, st.tailUntil - 0.6, st.tailUntil - 0.15)))
	end
	addBoard(st, holder, {
		glow = function(t)
			return envelope(t, st.windupAt, st.releaseAt, 0.3, 0.3) * 0.8
		end,
		free = function(t)
			local k = boardAway(t)
			local home = boardFrame(st)
			if k <= 0 or not home then
				return nil
			end
			return home + UP * (14 * k), nil
		end,
		alpha = boardAway,
	})
	local entered, stopped, raised = false, false, false
	addLayer(st, function(t)
		-- The herald.
		local hp, tangent = heraldAt(math.min(t, st.tailUntil))
		local leaveAt = C + DETONATE_AT + 7 * DETONATE_STEP + 0.45
		local leave = window(t, leaveAt, leaveAt + 0.5)
		if hp then
			if not entered then
				entered = true
				cue("HeraldDrop", st, hp)
				if Species then
					st.heraldWake = burst(st, SPECIES_LIB, "StarWake", { at = function()
						local p = heraldAt(clockOf(st.castId))
						return CFrame.new(p or centre)
					end, size = 18, loopFor = math.max(0.3, stopAt - t), color = TINT_SILVER })
				end
			end
			if leave > 0 then
				hp = hp + UP * (60 * easeIn(leave, 2))
			end
			local fwd = if tangent and tangent.Magnitude > 1e-3 then tangent.Unit else dir
			local bank = if t < stopAt and t >= R0 then math.clamp(-fwd:Dot(planeUp) * 40, -40, 40) else 0
			local upv = (UP - fwd * fwd:Dot(UP))
			upv = if upv.Magnitude > 1e-3 then upv.Unit else UP
			local frame = CFrame.lookAlong(hp, fwd, upv) * rot(0, 0, bank)
			herald:PivotTo(frame * CFrame.new(0, -1.0, 0))
			herald:SetAlpha(math.clamp(leave * 1.1, 0, 1))
			herald:SetGlow(envelope(t, entryStart, stopAt + 0.2, 0.1, 0.2) * 0.8)
			herald:SetHot(0, if t < stopAt then 1 else 0)
			-- The streak head: a white-hot star on the board's nose while it carves.
			local hk = envelope(t, entryStart, stopAt, 0.05, 0.12)
			if head then
				show(head, cameraFacing(hp + fwd * 3) * rot(0, 180, t * 200), Vector3.new(1, 0.935, 0.125) * (4 + 3 * hk), clamp01(1 - hk))
			end
			stamp(st, "herald", (hp - centre).Y)
			-- Stop dead at the crossing; raise a wing.
			if not stopped and t >= stopAt then
				stopped = true
				cue("HeraldStop", st, hp)
				burst(st, "Energy", "Starburst", { at = cameraFacing(hp), size = 14, lifetime = 0.35, brightness = 2.4, color = TINT_SILVER })
			end
			local raise = smooth(window(t, stopAt + 0.03, C + DETONATE_AT - 0.02)) * (1 - leave)
			herald:SetOffset("WingR", CFrame.new(0.4 * raise, 0.9 * raise, 0) * rot(0, 0, -95 * raise))
			herald:SetOffset("WingRimR", CFrame.new(0.4 * raise, 0.9 * raise, 0) * rot(0, 0, -95 * raise))
			if not raised and raise > 0.9 then
				raised = true
				cue("WingRaise", st, hp)
			end
		else
			herald:SetAlpha(1)
		end
		-- The ribbon: each segment appears as the herald passes its far end, hangs (a slight flutter), flashes and breaks
		-- at its detonation time.
		for i, sg in segs do
			local born = window(t, sg.b.at - 0.02, sg.b.at + 0.04)
			if born <= 0 then
				place(st, sg.edge, CFrame.new(0, -4096, 0), nil, 1)
				place(st, sg.core, CFrame.new(0, -4096, 0), nil, 1)
				place(st, sg.haze, CFrame.new(0, -4096, 0), nil, 1)
				continue
			end
			local det = sg.a.det
			local flash = envelope(t, det - 0.01, det + 0.1, 0.01, 0.08)
			-- A detonated segment burns on as a spent violet band and fades over 1.3 s, so the eight still reads through the
			-- whole sequence (gate 5: the held frame after the last detonation had lost the ribbon).
			local gone = window(t, det + 0.3, det + 1.6)
			local f = math.sin(t * 5 + sg.flutter) * 0.5 * (1 - gone)
			local a, b = sg.a.p + toward * f, sg.b.p + toward * f
			local len = (b - a).Magnitude + 0.6
			local along = (b - a).Unit
			local across = toward:Cross(along).Unit
			local frame = CFrame.fromMatrix((a + b) / 2, across, toward) -- X across the band, Y = the face normal, Z along
			local w = 4.2 * (1 + 1.4 * flash) * (1 - 0.6 * gone)
			-- Rework 1 (lead return 2 Dec: the ribbon read all violet): a silver-white core with violet only as a thin edge.
			place(st, sg.edge, frame * CFrame.new(0, -0.3, 0), Vector3.new(w * 1.3, 0.3, len), math.clamp(1 - born + gone, 0, 1))
			place(st, sg.core, frame, Vector3.new(w, 0.36, len), math.clamp(1 - born + gone, 0, 1))
			sg.core.Color = SILVER_LIGHT:Lerp(CORE, if t > det + 0.1 then flash else math.max(flash, 0.35))
			place(st, sg.haze, frame * CFrame.new(0, -0.9, 0), Vector3.new(w * 3.0, 0.2, len * 1.02), math.clamp(0.35 + 0.65 * (1 - born) + gone * 0.65, 0, 1))
			if flash > 0.9 and not sg.burst and (not reduced or i % 2 == 0) and i % 3 == 0 then
				sg.burst = true
				burst(st, "Energy", "Starburst", { at = cameraFacing((a + b) / 2), size = 9, lifetime = 0.3, brightness = 2.2, color = TINT_SILVER })
			end
		end
		-- The discs: a faint column as the herald carves past each (the carve hit), a full column, a star blast and a
		-- floor band at each detonation.
		for k, dk in ipairs(discs) do
			local carve = envelope(t, dk.carveAt - 0.02, dk.carveAt + 0.14, 0.02, 0.1) * 0.5
			local det = envelope(t, dk.detAt - 0.02, dk.detAt + 0.42, 0.02, 0.32)
			local c = math.max(carve, det)
			if c > 0.01 then
				-- The carve column reaches the ribbon; the detonation column shoots on up through it to 48 over the floor
				-- (lead 2 Dec: the held detonation carries the 45+ element while the 30-tall eight reads across its loops).
				local top = dk.ribbon
				local h0 = math.max(1, top.Y - dk.floor.Y)
				local shoot = easeOut(window(t, dk.detAt - 0.02, dk.detAt + 0.1), 2)
				local h = h0 + (math.max(h0 + 16, 48) - h0) * shoot
				show(dk.core, CFrame.new(dk.floor), Vector3.new(0.128 * (1.5 + 4.5 * det), h, 0.128 * (1.5 + 4.5 * det)), clamp01(1 - c))
				show(dk.body, CFrame.new(dk.floor), Vector3.new(0.128 * (2.5 + 6.5 * det), h * 0.98, 0.128 * (2.5 + 6.5 * det)), clamp01(1 - c * 0.9))
				stamp(st, "column" .. k, h * c)
			else
				hide(dk.core)
				hide(dk.body)
			end
			if t >= dk.carveAt and not dk.carved then
				dk.carved = true
				addRing(st, dk.floor, 2, dk.radius * 0.6, t, t + 0.3, VIOLET_DEEP)
			end
			if t >= dk.detAt and not dk.det then
				dk.det = true
				cue("RibbonDetonate", st, dk.ribbon)
				if Species then
					burst(st, SPECIES_LIB, "StarBlast", { at = CFrame.new(dk.ribbon), size = 22, lifetime = 1.0, color = TINT_NEBULA })
				end
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(dk.floor + UP * 2), size = 16, lifetime = 0.5, color = TINT })
				addRing(st, dk.floor, 3, dk.radius, t, t + 0.55, VIOLET)
				if not reduced and k % 2 == 1 then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(dk.floor), size = dk.radius * 1.6, lifetime = 0.9, color = TINT_SPACE })
				end
				if k == 8 and not reduced then
					burst(st, "Impact", "SmokeLinger", { at = CFrame.new(centre + UP * 8), size = 60, lifetime = 1.6, color = TINT_NEBULA })
				end
			end
		end
		if t >= st.tailUntil then
			for _, dk in discs do
				free(st, dk.core)
				free(st, dk.body)
			end
			free(st, head)
			return false
		end
		return true
	end)
	-- Performance: the pet beats its wings and climbs out of frame through the wind-up (it is the herald dropping from
	-- orbit), holds high through the run and settles back over the tail.
	st.perform = function(t, motion)
		local up = smooth(window(t, st.windupAt, st.windupAt + 0.9))
		local down = smooth(window(t, C + DETONATE_AT + 0.8, st.tailUntil))
		local k = up * (1 - down)
		local beat = math.sin(t * 3.4 * 2 * math.pi) * 30 * k
		pose(motion, "wingL", rot(0, 0, -beat - 30 * k), 1)
		pose(motion, "wingR", rot(0, 0, beat + 30 * k), 1)
		pose(motion, "spine", rot(28, 0, 0), k)
		pose(motion, "head", rot(20, 0, 0), k)
		pose(motion, "legL", rot(-35, 0, 0), k)
		pose(motion, "legR", rot(-35, 0, 0), k)
		pose(motion, "tail", rot(-15, 0, 0), k)
		addLift(motion, 24 * k)
		return down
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
			warn("[S24] " .. tostring(err))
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
		if sky then
			sky.untilAt = -1
			stepSky(serverNow())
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
		elseif S24.frozen then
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
	if not S24.frozen then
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
		if h.board.model then
			h.board:SetLaw11(1 - h.board:Opacity())
		end
	end
	-- Holders: a mace not reclaimed by the next cast fades up and away.
	for key, h in holders do
		if S24.frozen then
			break
		elseif h.releasedAt and now > h.releasedAt then
			local k = window(now, h.releasedAt, h.releasedAt + 0.3)
			h.board:PivotTo(h.board.frame + UP * (k * 2))
			h.board:SetAlpha(k)
			if k >= 1 then
				h.board:Destroy()
				holders[key] = nil
			end
		elseif not h.releasedAt and not casts[h.owner] then
			h.releasedAt = now + 0.3
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S24.Start()
	if started then
		return
	end
	started = true
	S24.connections = {}
	RunService:BindToRenderStep("S24SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S24.stopped then
			return
		end
		S24.connections[#S24.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
			for _, name in { "StarGalaxy", "StarBreak", "StarStream", "StarBlast", "StarWake" } do
				table.insert(list, { SPECIES_LIB, name })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S24.Debug()
	local live = {}
	for id, st in casts do
		local n = 0
		for _ in st.meshes do
			n += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, meshes = n, flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	local boards = 0
	for _ in holders do
		boards += 1
	end
	return { stats = stats, live = live, holders = boards, sky = sky ~= nil, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S24 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S24.WaitFreeze(slot, field, offset, kind, timeout)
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
		S24.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S24.Thaw()
	S24.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, boards) and require a fresh clone.
function S24.Stop()
	S24.stopped = true
	RunService:UnbindFromRenderStep("S24SpeciesLayers")
	for _, c in S24.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, h in holders do
		h.board:Destroy()
		holders[key] = nil
	end
	if sky then
		sky.untilAt = -1
		stepSky(serverNow())
	end
end

function S24.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S24.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S24StudioBridge")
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

function S24.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S24.ResetStats()
	stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
	return true
end

-- Studio bench: re-pose cost of n S24 atlas bodies with a full cast pose.
function S24.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("StarglideRig")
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

S24.Moves = Moves
S24.Prop = Prop

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S24StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S24StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S24[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S24.Start()

return S24
