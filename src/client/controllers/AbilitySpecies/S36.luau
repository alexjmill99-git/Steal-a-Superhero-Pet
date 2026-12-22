--!nonstrict
-- S36 Sirocco species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-s36-1202).
--
-- Kit: Shared.Pets.AbilityKits.S36 (roster-4 "S36 Sirocco": sand body, greater roadrunner, Tier 3, Rapid, desert gold
-- and turquoise). This module draws what is specific to the species on top of the Cast Director's shared spectacle
-- stack: the sand mantle (cast geometry, built here and handed from cast to cast per caster), the hero shapes (the
-- module's own studded sand parts and a few VfxMeshPool meshes), the Niagara layers (AbilityFlipbookPlayer: shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S36SiroccoNiagara), the Q's sandstorm grade (one per client,
-- restored exactly) and the cast performance of the pet body (SiroccoRig, the skinned body-plan rig of rebuild b05 S8,
-- on the S13 bone seam; the AtlasPetRig body as the fallback). The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); on a manual cast S36 only wraps the avatar in the sand mantle and sprays from its hand.
--
-- Template: S13 Haildrum (skinned body-plan seam) through the batch 2 S30 Macewing plumbing (gating, CastFX
-- subscription, cast clock, pools, the probe-plan law 11 fade (G16), layer log, Studio entry points, cleanup at End,
-- one prop per caster handed from cast to cast), assembled like batch 4's S24.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S36". Every other cast is ignored.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at and sweeps,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on
-- the cast clock only (G19).
-- Ownership in motion: the mantle rides the caster every frame (the pet's posed Body bone, the avatar's
-- HumanoidRootPart); M1 blades leave the pet's posed heel bones or the avatar's casting hand; the E wheel rides the
-- server sweep front; the F, R and Q pieces sit at their server footprints.
--
-- Performance channels (batch 2 rule): every pose is keyed by anatomical channel through CHANNELS / BONE_MAP, so a
-- rebuilt rig is a map edit. The profile's interim cast poses (keyed by the row ids, which the kit keeps) still stack
-- under these on the driven bones (G13; measured in the Studio phase).
-- Hook (Sand: `field` kind SandField + the `sweep` op): abilityKit.hook.sweep.fields lists the caster's live sand at
-- acceptance (drawn as ochre ripples); a CastVerb "Push" whose targets carry phase "sweep" lifts a sand gust under each
-- pushed enemy from its old to its new position.
--
-- Studio test entry: S36.Debug(), S36.WaitFreeze(...), S36.Bench(n, frames), S36.Stats (gate tool conventions).


local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S36 = {}

local KIT_ID = "S36"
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
local Soft = optional(controllers, "AbilitySoftVolume") -- shared soft-hero helper (retrofit F1/F2): hazes and dust are Niagara smoke
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
-- The species bakes (Shared.Vfx.S36SiroccoNiagara, generated from the bake manifest) are registered as
-- AbilityLibrary.Sirocco at module start (the S12 pattern); absent until the bake lands, so species bursts skip.
local SPECIES_LIB = "Sirocco"
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S36SiroccoNiagara")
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
local CORE = Color3.fromRGB(255, 248, 228) -- white-hot, warm
local OCHRE = Color3.fromRGB(226, 160, 60) -- sand ochre (kit saturated): sand bodies
local OCHRE_LIGHT = Color3.fromRGB(240, 196, 120) -- sunlit sand
local OCHRE_DEEP = Color3.fromRGB(176, 112, 44) -- shaded sand
-- Gold as drawn in Neon (lit edges, crests, lips): Neon boosts the channels, so a deeper value renders as desert gold.
local GOLD = Color3.fromRGB(232, 150, 30)
local SIENNA = Color3.fromRGB(110, 52, 24) -- burnt sienna (kit dark): hazes, caps, pillars, shaded faces
local SIENNA_MID = Color3.fromRGB(150, 78, 36)
local TURQ = Color3.fromRGB(48, 200, 190) -- turquoise (kit complement): the glass line, the hub ring
local TURQ_NEON = Color3.fromRGB(20, 170, 160) -- turquoise as drawn in Neon
local TINT = { emissive = OCHRE, core = CORE, dark = SIENNA }
local TINT_GOLD = { emissive = Color3.fromRGB(246, 196, 92), core = CORE, dark = SIENNA }
local TINT_GLASS = { emissive = TURQ, core = CORE, dark = SIENNA }
local SAND = Enum.Material.Sand
local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

-- ── Performance channels → atlas groups (fallback) and SiroccoRig bones (a rebuilt rig is a map edit) ──
local CHANNELS = {
	spine = "Body",
	head = "Head",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
}
S36.CHANNELS = CHANNELS
local GROUP_CHANNEL = {} -- atlas group name -> channel
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end
-- SiroccoRig (skinned body-plan rig, kind bird, 21 bones). Each channel: { { bone, weight } }. Bones BodyPlanPose
-- drives (profile.drives: Body, NeckMid, Head, WingL/R, WristL/R, LegL/R, FootL/R, TailFan) take the delta multiplied
-- onto its pose; HeelL/R (the heel spurs, not driven) are written absolutely and reset when no cast poses them. Lift
-- (motion.lift) rides the spine channel as a translation on Body.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	wingL = { { "WingL", 0.7 }, { "WristL", 0.3 } },
	wingR = { { "WingR", 0.7 }, { "WristR", 0.3 } },
	legL = { { "LegL", 0.7 }, { "FootL", 0.3 } },
	legR = { { "LegR", 0.7 }, { "FootR", 0.3 } },
	heelL = { { "HeelL", 1 } },
	heelR = { { "HeelR", 1 } },
	tail = { { "TailFan", 1 } },
}
S36.BONE_MAP = BONE_MAP

local casts = {} -- castId -> state
local holders = {} -- casterKey -> mantle holder
local linger = setmetatable({}, { __mode = "k" }) -- pet model -> { lift, at } (a lift eases out after a cast)
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, law11Faded = 0, sweeps = 0 }
S36.Stats = stats

local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S36/audio-cues.md lists the cues) ───────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S36.SetAudioHook(fn)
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
		beamHolder.Name = "S36BeamAnchors"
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

-- ── Props: the sand mantle and the Q sand double (cast geometry, studded sand brick) ─────────────
-- Mantle local frame: the origin at the body's centre, -Z forward, +Y up. Ten sand grains (ochre Sand bricks) ring the
-- body low and two gold Neon glints ride among them; the holder turns the ring and a stream of grains trails behind.
local Z90 = CFrame.Angles(0, 0, math.pi / 2)
local MANTLE_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(MANTLE_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	for i = 1, 10 do
		local a = (i - 1) / 10 * math.pi * 2
		local r = 1.7 + 0.25 * math.sin(i * 2.3)
		local y = -0.9 + 0.5 * math.sin(i * 1.7)
		local s = 0.42 + 0.14 * ((i * 7) % 3)
		add("Grain" .. i, Enum.PartType.Block, Vector3.new(s, s * 0.8, s), CFrame.new(math.cos(a) * r, y, math.sin(a) * r) * rot(i * 31, i * 47, i * 13),
			if i % 3 == 0 then OCHRE_DEEP else OCHRE, SAND)
	end
	add("GlintA", Enum.PartType.Ball, Vector3.one * 0.3, CFrame.new(1.9, -0.6, 0.2), GOLD, NEON, true)
	add("GlintB", Enum.PartType.Ball, Vector3.one * 0.26, CFrame.new(-1.8, -1.0, -0.5), GOLD, NEON, true)
	for i = 1, 4 do
		add("Stream" .. i, Enum.PartType.Block, Vector3.new(0.34, 0.3, 0.34), CFrame.new(0.25 * math.sin(i * 2), -0.7 + 0.1 * i, 1.4 + i * 0.75) * rot(i * 25, i * 40, 0),
			if i % 2 == 0 then OCHRE_LIGHT else OCHRE, SAND)
	end
end

-- The Q sand double: a brick roadrunner of sand (feet at the origin, facing -Z), about 3.2 tall at k = 1 (run at 2.2):
-- ochre Sand body and long tail, a sienna back and crest, a gold Neon heel spur on each leg, a turquoise eye glint.
local RUNNER_PARTS = {}
do
	local function add(name, shape, size, cf, color, material, glow)
		table.insert(RUNNER_PARTS, { name = name, shape = shape, size = size, cf = cf, color = color, material = material, glow = glow })
	end
	add("Body", Enum.PartType.Block, Vector3.new(1.1, 1.0, 2.0), CFrame.new(0, 1.9, 0.1) * rot(-12, 0, 0), OCHRE, SAND)
	add("Back", Enum.PartType.Block, Vector3.new(1.0, 0.3, 1.8), CFrame.new(0, 2.45, 0.2) * rot(-12, 0, 0), SIENNA, SMOOTH)
	add("Neck", Enum.PartType.Block, Vector3.new(0.5, 1.0, 0.5), CFrame.new(0, 2.6, -0.9) * rot(25, 0, 0), OCHRE, SAND)
	add("Head", Enum.PartType.Block, Vector3.new(0.6, 0.6, 0.9), CFrame.new(0, 3.1, -1.25), OCHRE_LIGHT, SAND)
	add("Crest", Enum.PartType.Block, Vector3.new(0.25, 0.55, 0.7), CFrame.new(0, 3.5, -1.05) * rot(-25, 0, 0), SIENNA, SMOOTH)
	add("Beak", Enum.PartType.Block, Vector3.new(0.22, 0.2, 0.9), CFrame.new(0, 3.05, -2.05), SIENNA_MID, SMOOTH)
	add("EyeL", Enum.PartType.Ball, Vector3.one * 0.16, CFrame.new(-0.3, 3.2, -1.45), TURQ_NEON, NEON, true)
	add("EyeR", Enum.PartType.Ball, Vector3.one * 0.16, CFrame.new(0.3, 3.2, -1.45), TURQ_NEON, NEON, true)
	add("Tail", Enum.PartType.Block, Vector3.new(0.5, 0.2, 2.4), CFrame.new(0, 2.25, 2.1) * rot(12, 0, 0), OCHRE_DEEP, SAND)
	add("TailTip", Enum.PartType.Block, Vector3.new(0.6, 0.18, 0.6), CFrame.new(0, 2.5, 3.3) * rot(12, 0, 0), SIENNA, SMOOTH)
	add("WingL", Enum.PartType.Block, Vector3.new(0.18, 0.7, 1.5), CFrame.new(-0.62, 2.0, 0.3) * rot(0, 0, 10), OCHRE_DEEP, SAND)
	add("WingR", Enum.PartType.Block, Vector3.new(0.18, 0.7, 1.5), CFrame.new(0.62, 2.0, 0.3) * rot(0, 0, -10), OCHRE_DEEP, SAND)
	add("LegL", Enum.PartType.Block, Vector3.new(0.2, 1.4, 0.2), CFrame.new(-0.3, 0.75, 0.1), SIENNA_MID, SMOOTH)
	add("LegR", Enum.PartType.Block, Vector3.new(0.2, 1.4, 0.2), CFrame.new(0.3, 0.75, 0.1), SIENNA_MID, SMOOTH)
	add("SpurL", Enum.PartType.Block, Vector3.new(0.14, 0.14, 0.5), CFrame.new(-0.3, 0.15, 0.4), GOLD, NEON, true)
	add("SpurR", Enum.PartType.Block, Vector3.new(0.14, 0.14, 0.5), CFrame.new(0.3, 0.15, 0.4), GOLD, NEON, true)
	add("FootL", Enum.PartType.Block, Vector3.new(0.35, 0.12, 0.7), CFrame.new(-0.3, 0.06, -0.15), SIENNA, SMOOTH)
	add("FootR", Enum.PartType.Block, Vector3.new(0.35, 0.12, 0.7), CFrame.new(0.3, 0.06, -0.15), SIENNA, SMOOTH)
	for i, p in { { -0.25, 0.3 }, { 0.25, 0.3 }, { 0, -0.3 } } do
		add("Stud" .. i, Enum.PartType.Cylinder, Vector3.new(0.14, 0.32, 0.32), CFrame.new(p[1], 2.62, p[2]) * Z90, SIENNA_MID, SMOOTH)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S36Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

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

-- SiroccoRig's sockets are bones (no Attachments): the posed world frame of a named bone, else nil.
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

-- The kicking heel: the pet's posed HeelR/HeelL bone (else FootR/FootL); the avatar's casting hand (the avatar body
-- belongs to the universal clip; hand-side effects only).
local function heelPoint(st, side)
	if st.kind == "pet" then
		local model = petModel(st)
		local f = boneFrame(model, if side == "L" then "HeelL" else "HeelR") or boneFrame(model, if side == "L" then "FootL" else "FootR")
		if f then
			return f.Position
		end
		local root = casterRoot(st)
		return root and (root * CFrame.new(if side == "L" then -0.6 else 0.6, -1.8, 0.4)).Position
	end
	return handPoint(st)
end

-- The mantle's frame: the pet's posed Body bone (upright, the model's yaw); the avatar's HumanoidRootPart, low.
local function mantleFrame(st)
	if st.kind == "pet" then
		local model = petModel(st)
		if not model or not model.Parent then
			return nil
		end
		local basis = model:GetPivot()
		local body = boneFrame(model, "Body")
		local at = if body then body.Position else basis.Position
		return CFrame.new(at) * basis.Rotation
	end
	local _, _, root = avatarParts(st.userId)
	if root then
		return root.CFrame * CFrame.new(0, -1.2, 0)
	end
	return nil
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S36BeamAnchors", "S36Own" } do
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

-- ── Mantle holders: one sand mantle per caster, handed from cast to cast so an M1 string never blinks ─
local function casterKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function holderFor(st)
	local key = casterKey(st)
	local h = holders[key]
	if h and h.mantle.model then
		h.owner = st.castId
		h.releasedAt = nil
		return h
	end
	h = { key = key, mantle = Prop.new(MANTLE_PARTS, "SiroccoMantle", if st.kind == "pet" then 1.0 else 0.85), owner = st.castId, kind = st.kind, spin = 0 }
	h.mantle:SetAlpha(1)
	holders[key] = h
	return h
end

local function releaseHolder(st, lingerFor)
	local h = holders[casterKey(st)]
	if h and h.owner == st.castId then
		h.releasedAt = serverNow() + (lingerFor or 0.6)
	end
end

-- ── Own parts (ribbon, ray blades, rim wall, nebula): plain anchored parts in one folder, freed at End ──
local ownFolder
local function ownParent()
	if not ownFolder or not ownFolder.Parent then
		ownFolder = Instance.new("Folder")
		ownFolder.Name = "S36Own"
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

-- ── Retrofit (8 Dec): soft bodies on the shared helper and Neon kit-mesh glow lines ─────────────────
-- The cast's soft field, or nil when the helper is missing. Its flush is layer 1: layers run from the last added to the
-- first, so it runs after every layer has placed its lobes.
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = st.floorY
			st.soft = Soft.New({
				castId = st.castId,
				quality = qualityOf(st),
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = noteError,
			})
			table.insert(st.layers, 1, function(t)
				Soft.Flush(st.soft, t)
				return t < st.tailUntil + 0.1
			end)
		end
	end
	return st.soft or nil
end

-- A Neon BeamCylinder (axis Y, pivot at its base) standing in for a glowing Neon Cylinder or Block.
local function glowLine(st, colour)
	return mesh(st, "BeamCylinder", { material = NEON, color = colour, outline = false, transparency = 1 })
end

local function placeLine(h, a, b, width, transparency)
	if not h then
		return
	end
	local d = b - a
	if d.Magnitude < 1e-3 or transparency >= 0.999 then
		h:SetTransparency(1)
		return
	end
	local y = d.Unit
	local x = if math.abs(y.Y) < 0.95 then y:Cross(UP).Unit else Vector3.xAxis
	h:SetSize(Vector3.new(width, d.Magnitude, width))
	h:PivotTo(CFrame.fromMatrix(a, x, y))
	h:SetTransparency(transparency)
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

-- ── Cast performance: the skinned SiroccoRig (S13's seam on HaildrumRig) ───────────────────────────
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
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
	end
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
-- A sienna-and-ochre shock band on the floor (ShockDisc: a band with a toothed rim, never a filled disc) that expands
-- from r0 to r1 between t0 and t1 and fades (palette darks on the floor: no bright floor discs).
local function floorRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "ShockDisc", { material = SMOOTH, color = color or OCHRE_DEEP, outline = true, outlineColor = SIENNA,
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
		h:SetTransparency(math.clamp(0.15 + k ^ 1.5, 0, 1))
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

-- A frame whose +X runs along v (Part cylinders turn about X).
local function alongX(position, v)
	local x = if v.Magnitude > 1e-4 then v.Unit else Vector3.xAxis
	local up = if math.abs(x.Y) < 0.95 then UP else Vector3.zAxis
	local z = x:Cross(up).Unit
	local y = z:Cross(x).Unit
	return CFrame.fromMatrix(position, x, y, z)
end

local PARK = CFrame.new(0, -4096, 0)
local function sandPart(st, shape, color, material, size)
	return ownPart(st, shape or Enum.PartType.Block, color, material or SAND, size or Vector3.one, 1)
end

local function park(st, p)
	place(st, p, PARK, nil, 1)
end

-- A block from a to b (its long axis Z), `thick` across.
local function segment(st, p, a, b, thick, transparency)
	local d = b - a
	if d.Magnitude < 1e-3 then
		park(st, p)
		return
	end
	place(st, p, CFrame.lookAt((a + b) * 0.5, b), Vector3.new(thick, thick, d.Magnitude), transparency)
end

-- ── The sand mantle: rides the caster, turns, thickens in the wind-up and flares at release ─────
-- opts.flare(t) -> 0..1 (default: the wind-up envelope); opts.hidden(t) -> true while the caster is "dissolved" (Q).
local function addMantle(st, holder, opts)
	opts = opts or {}
	addLayer(st, function(t)
		if holder.owner ~= st.castId or not holder.mantle.model then
			return t < st.tailUntil
		end
		local m = holder.mantle
		local home = mantleFrame(st)
		if home then
			local flare = if opts.flare then opts.flare(t) else envelope(t, st.windupAt, st.releaseAt + 0.25, 0.15, 0.25)
			local scale = (if st.kind == "pet" then 1.0 else 0.85) * (1 + 0.45 * flare)
			m:SetScale(scale)
			m:PivotTo(home * CFrame.Angles(0, -t * (2.2 + 5 * flare), 0))
			m:SetGlow(flare)
		end
		m:SetAlpha(if opts.hidden and opts.hidden(t) then 1 else 0.05)
		return t < st.tailUntil
	end)
end

-- A small dust devil (FunnelTornado, ochre over a sienna haze) spinning up at `at` from t0 to t1 at `height`.
local function addDevil(st, at, t0, t1, height)
	local body = mesh(st, "FunnelTornado", { material = SAND, color = OCHRE, outline = true, outlineColor = SIENNA, transparency = 1 })
	local haze = mesh(st, "FunnelTornado", { material = SMOOTH, color = SIENNA, outline = false, transparency = 1 })
	if body then
		body:Spin(9)
	end
	if haze then
		haze:Spin(-6)
	end
	local puffed = false
	addLayer(st, function(t)
		if t < t0 then
			hide(body)
			hide(haze)
			return true
		end
		local grow = easeOut(window(t, t0, t0 + 0.14), 2)
		local fade = window(t, t1 - 0.12, t1)
		local h = height * (0.3 + 0.7 * grow)
		local w = h * 0.55
		local base = CFrame.new(at)
		show(body, base, Vector3.new(w, h, w), math.clamp(0.08 + fade, 0, 1))
		show(haze, base * CFrame.new(0, -0.2, 0), Vector3.new(w * 1.2, h * 1.02, w * 1.2), math.clamp(0.55 + 0.45 * fade, 0, 1))
		stamp(st, "devil", h * (1 - fade))
		if not puffed then
			puffed = true
			if Species and st.quality == "Full" then
				burst(st, SPECIES_LIB, "DustDevil", { at = CFrame.new(at), size = height * 3.6, loopFor = math.max(0.1, t1 - t), color = TINT })
			end
		end
		if t >= t1 then
			free(st, body)
			free(st, haze)
			return false
		end
		return true
	end)
end

-- A sand-blade crescent (the M1 kick spray): a Sand ochre body, a gold Neon lip, a white-hot lip line and a sienna
-- haze behind. frameFn(t) -> base, tangent, chord, height, alpha (alpha 1 = hidden).
local function addBlade(st, frameFn, untilAt)
	local body = mesh(st, "CrescentThick", { material = SAND, color = OCHRE, outline = true, outlineColor = SIENNA, transparency = 1 })
	local lip = mesh(st, "CrescentThin", { material = NEON, color = GOLD, outline = false, transparency = 1 })
	local core = mesh(st, "CrescentThin", { material = NEON, color = CORE, outline = false, transparency = 1 })
	local haze = mesh(st, "CrescentThick", { material = SMOOTH, color = SIENNA, outline = false, transparency = 1 })
	-- The breaking spray crest (rework r1, 2 Dec): white-hot chunks over the top of the arch where the blade breaks
	-- forward, so the brightest 5% sits on the blade (gate 5: M1 b1 0.30, finisher Reduced 0.47).
	local crest, flecks = {}, {}
	for i = 1, 7 do
		crest[i] = sandPart(st, nil, CORE, NEON)
	end
	for i = 1, 6 do
		flecks[i] = sandPart(st, nil, CORE, NEON)
	end
	addLayer(st, function(t)
		local base, tangent, chord, height, alpha = frameFn(t)
		if not base or alpha >= 1 then
			hide(body)
			hide(lip)
			hide(core)
			hide(haze)
			for _, c in crest do
				park(st, c)
			end
			for _, c in flecks do
				park(st, c)
			end
			if t >= untilAt then
				free(st, body)
				free(st, lip)
				free(st, core)
				free(st, haze)
				return false
			end
			return true
		end
		local back = unitFlat(-UP:Cross(unitFlat(tangent)), st.direction) -- away from the bulge's travel
		showArch(body, base, tangent, chord, height, alpha)
		showArch(lip, base + UP * 0.25, tangent, chord * 1.02, height * 1.04, math.clamp(alpha + 0.05, 0, 1), 0.09 * chord * 0.7)
		showArch(core, base + UP * 0.35, tangent, chord * 0.9, height * 1.05, math.clamp(alpha + 0.05, 0, 1), 0.15 * chord * 0.7)
		local x = unitFlat(tangent)
		local fwd = -back
		for i, c in crest do
			local s = (i - 4) / 7 * 1.4 -- -0.6 .. 0.6 rad either side of the top
			local curl = 0.35 + 0.35 * hash(i * 1.7) + 0.6 * (1 - math.abs(s) / 0.6)
			local p = base + x * (chord * 0.47 * math.sin(s)) + UP * (height * (1.02 * math.cos(s)) + 0.2) + fwd * curl
			local sz = math.max(0.7, chord * 0.11) * (1 - 0.3 * math.abs(s) / 0.6)
			place(st, c, CFrame.fromMatrix(p, x, UP) * rot(0, 0, (i - 4) * 12), Vector3.new(sz * 1.9, sz * 1.2, sz * 1.2),
				math.clamp(alpha + 0.03, 0, 1))
		end
		-- Spray flecks thrown forward and up off the breaking crest.
		for i, c in flecks do
			local f = (t * 2.6 + hash(i * 3.1)) % 1
			local s = (hash(i * 5.3) - 0.5) * 1.1
			local p = base + x * (chord * 0.45 * math.sin(s)) + UP * (height * math.cos(s) + 0.6 + 2.2 * f) + fwd * (0.8 + 2.6 * f)
			place(st, c, CFrame.fromMatrix(p, x, UP) * rot(i * 40, i * 25, 0), Vector3.one * math.max(0.45, chord * 0.06) * (1 - 0.6 * f),
				math.clamp(alpha + 0.1 + 0.6 * f, 0, 1))
		end
		showArch(haze, base - back * 0.9, tangent, chord * 1.12, height * 0.96, math.clamp(0.5 + alpha * 0.5, 0, 1))
		stamp(st, "blade", height * (1 - alpha))
		return true
	end)
end

-- ── The hook made visible: a sand gust under each enemy the sweep pushed ───────────────────────
-- Reads the CastVerb "Push" events whose targets carry phase "sweep" (st.verbEvents, filled by onEvent): an ochre
-- sand streak from the enemy's old floor point to its new one over the push, a turquoise glint riding its head and a
-- SandSpray puff at the start. Visual count capped at 16 per cast for cost (the server pushes every enemy).
local function addSweepGusts(st)
	local seen = 0
	local gusts = {}
	addLayer(st, function(t)
		for _, ev in st.verbEvents or {} do
			if not ev.swept and ev.verb == "Push" then
				ev.swept = true
				for _, target in ev.targets or {} do
					if target.phase == "sweep" and typeof(target.from) == "Vector3" and typeof(target.to) == "Vector3" and seen < 16 then
						seen += 1
						stats.sweeps += 1
						local g = {
							from = target.from,
							to = target.to,
							t0 = t,
							t1 = t + math.max(0.2, target.duration or 0.35),
							body = sandPart(st, nil, OCHRE, SAND),
							glint = sandPart(st, nil, TURQ_NEON, NEON),
							dust = sandPart(st, nil, SIENNA, SMOOTH),
						}
						table.insert(gusts, g)
						cue("SandSweep", st, target.from)
						if Species then
							burst(st, SPECIES_LIB, "SandSpray", { at = CFrame.lookAlong(target.from + UP * 1.2, unitFlat(target.to - target.from, st.direction)),
								size = 10, lifetime = 0.5, velocity = unitFlat(target.to - target.from, st.direction) * 6, color = TINT })
						end
					end
				end
			end
		end
		for i = #gusts, 1, -1 do
			local g = gusts[i]
			local k = easeOut(window(t, g.t0, g.t1), 2)
			local fade = window(t, g.t1, g.t1 + 0.35)
			local head = g.from:Lerp(g.to, k) + UP * 0.6
			local tailP = g.from:Lerp(g.to, math.max(0, k - 0.55)) + UP * 0.4
			segment(st, g.body, tailP, head, 1.1 * (1 - 0.5 * fade), math.clamp(0.1 + fade, 0, 1))
			segment(st, g.dust, tailP - UP * 0.2, head - UP * 0.2, 1.8, math.clamp(0.55 + 0.45 * fade, 0, 1))
			place(st, g.glint, CFrame.new(head + UP * 0.6), Vector3.one * 0.45, math.clamp(0.1 + fade, 0, 1))
			if fade >= 1 then
				park(st, g.body)
				park(st, g.glint)
				park(st, g.dust)
				table.remove(gusts, i)
			end
		end
		return t < st.tailUntil
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Spur kick. Four kicks while running; every heel spur throws a blade of sand 9 tall and a dust devil spins up
-- where the blade lands. 1: the right spur, a crescent thrown out across the fan; 2: the left spur, a straight blade
-- skimming the short lane on the sweep front, stood across it; 3: the running kick, three blades rising in sequence
-- along the dash path; 4 (finisher): both spurs, a 13-tall scissor crescent across the wider fan with a dust devil at
-- each edge, and the fan stays as sand (the field event; GroundReaction draws the residue).
function Moves.M1(st)
	local holder = holderFor(st)
	st.holder = holder
	addMantle(st, holder)
	local beat = st.beat or 1
	local finisher = st.finisher
	local fp = fpPart(st, 1)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local origin = onFloor(st, fp.origin or st.origin)
	local at, endsAt = partTimes(st, 1)
	local spurSide = if finisher then "both" elseif beat == 2 then "L" else "R"
	local released = false
	addLayer(st, function(t)
		if not released and t >= st.releaseAt - 0.02 then
			released = true
			cue(if finisher then "ScissorKick" else "SpurKick", st, origin)
			local heel = heelPoint(st, if spurSide == "L" then "L" else "R")
			if heel and Species then
				burst(st, SPECIES_LIB, "SandSpray", { at = CFrame.lookAlong(heel, dir), size = if finisher then 14 else 9, lifetime = 0.45,
					velocity = dir * 6, color = TINT_GOLD })
			end
		end
		return t < st.tailUntil
	end)

	if finisher then
		-- The scissor crescent: 13 tall, chord 18, thrown out across the F-M fan on the sweep front (r 6 -> 25).
		local radius = fp.radius or 27.2
		addBlade(st, function(t)
			if t < st.releaseAt - 0.03 then
				return nil
			end
			local k = window(t, at, endsAt)
			local fade = window(t, endsAt, endsAt + 0.22)
			local r = 6 + (radius - 8) * easeOut(k, 1.6)
			local grow = easeOut(window(t, st.releaseAt - 0.03, at + 0.05), 2)
			return origin + dir * r, right, 14 + 6 * k, 13 * (0.4 + 0.6 * grow), fade
		end, st.tailUntil)
		for _, side in { -1, 1 } do
			local a = rad(50) * side
			local p = origin + (dir * math.cos(a) + right * math.sin(a)) * (radius * 0.55)
			addDevil(st, onFloor(st, p), at + 0.04, st.tailUntil, 9)
		end
		addLayer(st, function(t)
			if t >= endsAt and not st.landed then
				st.landed = true
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * radius * 0.7), size = 16, lifetime = 0.5, color = TINT })
			end
			return t < st.tailUntil
		end)
	elseif beat == 1 then
		-- Right spur: one crescent thrown from the heel outward across the fan, yawing right to left.
		local radius = fp.radius or 22.8
		addBlade(st, function(t)
			if t < st.releaseAt - 0.03 then
				return nil
			end
			local k = window(t, st.releaseAt - 0.03, at + 0.16)
			local fade = window(t, at + 0.16, at + 0.3)
			local yaw = rad(20 - 40 * k)
			local aim = dir * math.cos(yaw) + right * math.sin(yaw)
			local r = 4 + (radius - 6) * easeOut(k, 1.8)
			return origin + aim * r, rightOf(aim), 10, 9 * (0.45 + 0.55 * easeOut(k * 2, 2)), fade
		end, st.tailUntil)
		addDevil(st, onFloor(st, origin + dir * (radius * 0.75)), at + 0.12, st.tailUntil, 6)
	elseif beat == 2 then
		-- Left spur: a straight blade stood across the short lane, riding the sweep front.
		local length = fp.length or 40
		local width = fp.width or 12.8
		addBlade(st, function(t)
			if t < st.releaseAt - 0.03 then
				return nil
			end
			local k = window(t, at, endsAt)
			local fade = window(t, endsAt, endsAt + 0.18)
			local grow = easeOut(window(t, st.releaseAt - 0.03, at + 0.04), 2)
			return origin + dir * (3 + (length - 5) * k), right, width, 9 * (0.4 + 0.6 * grow), fade
		end, st.tailUntil)
		addDevil(st, onFloor(st, origin + dir * (length * 0.8)), endsAt, st.tailUntil, 6)
	else
		-- The running kick: three blades rising in sequence along the dash path (the last at the heel).
		for i = 1, 3 do
			local along = 3 + 3.5 * (i - 1)
			local riseAt = at - 0.06 + 0.035 * (i - 1)
			addBlade(st, function(t)
				if t < riseAt then
					return nil
				end
				local grow = easeOut(window(t, riseAt, riseAt + 0.08), 2)
				local fade = window(t, at + 0.18, at + 0.3)
				local tilt = rad(25 * (if i % 2 == 0 then 1 else -1))
				local tangent = right * math.cos(tilt) + dir * math.sin(tilt)
				return origin + dir * along, tangent, 8, (7.5 + 0.75 * i) * grow, fade
			end, st.tailUntil)
		end
		addDevil(st, onFloor(st, origin + dir * 12), at + 0.1, st.tailUntil, 6)
	end

	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.08, 0.2)
		local kick = -40 * load + 55 * strike + 10 * recover * (1 - recover)
		local yaw = if spurSide == "L" then 12 elseif spurSide == "R" then -12 else 0
		if spurSide == "both" then
			pose(motion, "legL", rot(kick * 0.8, 0, 6), 1)
			pose(motion, "legR", rot(kick * 0.8, 0, -6), 1)
			pose(motion, "heelL", rot(30 * strike, 0, 0), 1)
			pose(motion, "heelR", rot(30 * strike, 0, 0), 1)
			addLift(motion, 1.3 * strike)
			wingBeat(motion, t, 3, 30 * strike, strike)
		else
			local kickLeg = if spurSide == "L" then "legL" else "legR"
			local standLeg = if spurSide == "L" then "legR" else "legL"
			pose(motion, kickLeg, rot(kick, 0, 0), 1)
			pose(motion, if spurSide == "L" then "heelL" else "heelR", rot(30 * strike, 0, 0), 1)
			pose(motion, standLeg, rot(15 * strike - 10 * load, 0, 0), 1)
		end
		pose(motion, "spine", rot(-10 * (load + strike), yaw * (strike - load), 0), 1)
		pose(motion, "tail", rot(8 * load - 12 * strike, -yaw * strike, 0), 1)
		pose(motion, "head", rot(6 * load - 4 * strike, 0, 0), 1)
	end
end

-- E · Sirocco wheel. A sirocco (squirrel-cage) wheel of sand 22 tall: a drum 10 wide of curved sand vanes with gold
-- lit tips between two sienna brick rims, a turquoise hub ring and white-hot hub on each end face. It rises from the
-- sand beside the caster in the wind-up and rolls down the lane's right half on the server's sweep front while the bird
-- sprints the left half (Dash 30); it keeps rolling after the bird stops, throws a rooster tail of sand off its top rim
-- (to 25) and collapses into a heap at the lane's end. Its axle is yawed 14 degrees so its near end face and hub show
-- to the follow camera (never a flat edge-on sliver). Its track stays as sand (the field event).
local WHEEL_R = 11 -- wheel radius (22 tall)
local WHEEL_W = 10 -- drum width
local WHEEL_SIDE = 6.5 -- lateral offset of the wheel's centre (the lane's right half)
local WHEEL_YAW = rad(14)
local WHEEL_START = 18 -- the wheel rises 18 ahead (its near rim 7 ahead of the caster, ~19 from the camera)
local WHEEL_LEAD = 20 -- and stays at least 20 ahead of the sprinting bird (gate 3: 16 still filled the Reduced frame)
function Moves.E(st)
	local holder = holderFor(st)
	st.holder = holder
	addMantle(st, holder)
	addSweepGusts(st)
	local fp = fpPart(st, 1)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local origin = onFloor(st, fp.origin or st.origin)
	local length = fp.length or 95
	local at, endsAt = partTimes(st, 1)
	local full = st.quality == "Full"
	local vaneCount = if full then 20 else 12
	local rimCount = if full then 16 else 10
	local axis = (right * math.cos(WHEEL_YAW) + dir * math.sin(WHEEL_YAW)).Unit
	local vanes, tips, rims, clods = {}, {}, {}, {}
	for i = 1, vaneCount do
		vanes[i] = sandPart(st, nil, if i % 4 == 0 then OCHRE_DEEP else OCHRE, SAND)
		tips[i] = sandPart(st, nil, GOLD, NEON)
	end
	for i = 1, rimCount * 2 do
		rims[i] = sandPart(st, nil, if i % 2 == 0 then SIENNA else SIENNA_MID, SMOOTH)
	end
	local hubRing = sandPart(st, Enum.PartType.Cylinder, TURQ_NEON, NEON)
	local hubCore = sandPart(st, Enum.PartType.Ball, CORE, NEON)
	local hubFar = sandPart(st, Enum.PartType.Cylinder, TURQ_NEON, NEON)
	-- the sienna haze round the drum: smoke points riding the rolling wheel (it rolls ~90 studs/s, so a locked body)
	local soft = softField(st)
	local hazeBody = soft and Soft.Body(dir)
	local hazeToks = {}
	if soft then
		for i = 1, 5 do
			hazeToks[i] = Soft.Lobe(soft, SIENNA, false, hazeBody)
		end
	end
	for i = 1, (if full then 8 else 4) do
		clods[i] = sandPart(st, nil, if i % 2 == 0 then OCHRE_LIGHT else OCHRE, SAND)
	end
	local track = {}
	for i = 1, (if full then 14 else 8) do
		track[i] = sandPart(st, nil, OCHRE_DEEP, SAND)
	end
	-- The wheel's along-lane position: it rises at 5 ahead during the wind-up, rolls on the front (its centre 4 behind
	-- the damage front, so the leading rim leads the front by 7: art within 10% of the lane), then sits at the end.
	-- Studio (gate 1): the wheel rose at 5 and the sprinting bird (30 in 0.45 s) overtook it, so the follow camera sat
	-- inside the drum. It now rises at WHEEL_START, rolls on the front, and never falls within WHEEL_LEAD of the bird.
	local function along(t)
		local bird = 30 * window(t, st.releaseAt, st.releaseAt + 0.45)
		local front = if t < at then 0 else (length - 4) * window(t, at, endsAt)
		return math.clamp(math.max(WHEEL_START, front - 4, bird + WHEEL_LEAD), WHEEL_START, length - 4)
	end
	local rose, rolled, collapsed = false, false, false
	local sprayOn = nil
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt + 0.1, st.releaseAt), 2)
		local collapse = window(t, endsAt, endsAt + 0.45)
		local gone = window(t, endsAt + 0.3, st.tailUntil)
		if rise <= 0 then
			for _, p in vanes do
				park(st, p)
			end
			return true
		end
		if not rose then
			rose = true
			cue("WheelRise", st, origin + right * WHEEL_SIDE)
		end
		local a = along(t)
		local centre = origin + dir * a + right * WHEEL_SIDE + UP * (WHEEL_R * (rise * (1 - 0.75 * collapse)) - WHEEL_R * (1 - rise) * 0.2)
		local roll = -(a - WHEEL_START) / WHEEL_R - (t - st.windupAt) * 1.5 * (1 - window(t, at, at + 0.1)) -- turning in place in the wind-up
		local frame = CFrame.fromMatrix(centre, axis, UP)
		local scale = 1 - 0.6 * collapse
		local alpha = math.clamp(gone * 1.2 + 1 - cameraClear(centre, WHEEL_R + 2, WHEEL_R + 10), 0, 1)
		for i = 1, vaneCount do
			local ang = roll + (i - 1) / vaneCount * math.pi * 2
			local spoke = frame * CFrame.Angles(ang, 0, 0)
			-- each vane: along the axle, radial 3 deep, tilted 28 degrees forward (a squirrel-cage blade)
			place(st, vanes[i], spoke * CFrame.new(0, 0, -(WHEEL_R - 1.7) * scale) * rot(28, 0, 0),
				Vector3.new(WHEEL_W * scale, 0.7, 3.2 * scale), alpha)
			place(st, tips[i], spoke * CFrame.new(0, 0, -(WHEEL_R - 0.1) * scale), Vector3.new(WHEEL_W * scale * 0.96, 0.32, 0.32), math.clamp(alpha + 0.05, 0, 1))
		end
		for j = 1, rimCount do
			local ang = roll + (j - 0.5) / rimCount * math.pi * 2
			local chord = 2 * math.pi * WHEEL_R / rimCount * 1.05
			for s = 0, 1 do
				local side = (if s == 0 then -1 else 1) * (WHEEL_W * 0.5 + 0.4) * scale
				place(st, rims[j * 2 - s], frame * CFrame.Angles(ang, 0, 0) * CFrame.new(side, 0, -(WHEEL_R - 0.5) * scale),
					Vector3.new(0.9, chord * scale, 1.4 * scale), alpha)
			end
		end
		local near = frame * CFrame.new(-(WHEEL_W * 0.5 + 0.9) * scale, 0, 0)
		place(st, hubRing, near, Vector3.new(0.5, 3.6 * scale, 3.6 * scale), math.clamp(alpha + 0.05, 0, 1))
		place(st, hubCore, near * CFrame.new(-0.2, 0, 0), Vector3.one * 1.5 * scale, math.clamp(alpha + 0.05, 0, 1))
		place(st, hubFar, frame * CFrame.new((WHEEL_W * 0.5 + 0.9) * scale, 0, 0), Vector3.new(0.5, 3.6 * scale, 3.6 * scale), math.clamp(alpha + 0.05, 0, 1))
		for i, tok in hazeToks do
			local a = (i - 1) / 4 * math.pi * 2 + roll
			local off = if i == 1 then Vector3.zero else frame:VectorToWorldSpace(Vector3.new(0, math.cos(a), math.sin(a))) * (WHEEL_R * 0.6 * scale)
			Soft.Place(tok, frame.Position + off, 3.5 * scale, 0.8 * (1 - alpha))
		end
		-- The rooster tail: sand clods flung off the top rim, up and back, cycling (the crest reaches 25).
		local top = centre + UP * WHEEL_R * scale
		for i, c in clods do
			local u = ((t * 1.6) + i / #clods) % 1
			local lift = 4 * math.sin(math.pi * u) * (1 - collapse)
			local p = top - dir * (u * 9) + axis * ((hash(i * 3.1) - 0.5) * WHEEL_W * 0.8) + UP * lift
			place(st, c, CFrame.new(p) * rot(i * 40 + t * 300, i * 20, 0), Vector3.one * (0.8 + 0.5 * hash(i * 1.7)),
				if rise < 1 or t > endsAt then 1 else alpha)
		end
		-- The track: flat sand slabs laid behind the wheel as it passes (palette ochre-dark, on the floor).
		local n = #track
		for i = 1, n do
			local d = WHEEL_START + (length - WHEEL_START - 4) * (i - 0.5) / n
			local laid = a >= d and t >= at
			place(st, track[i], CFrame.new(onFloor(st, origin + dir * d + right * WHEEL_SIDE) + UP * 0.12) * CFrame.lookAlong(Vector3.zero, dir),
				Vector3.new(10.5, 0.25, (length - WHEEL_START - 4) / n * 1.02), if laid then math.clamp(0.2 + gone, 0, 1) else 1)
		end
		stamp(st, "wheel", (2 * WHEEL_R * rise + 3.5) * (1 - collapse))
		if t >= at and not rolled then
			rolled = true
			cue("WheelRoll", st, centre)
		end
		if full and Species and t >= at and t < endsAt and not sprayOn then
			sprayOn = burst(st, SPECIES_LIB, "SandSpray", { at = function()
				return CFrame.lookAlong(top + UP * 1.5, UP * 0.6 - dir)
			end, size = 22, loopFor = math.max(0.1, endsAt - t), color = TINT })
		end
		if t >= endsAt and not collapsed then
			collapsed = true
			cue("WheelCollapse", st, centre)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(onFloor(st, centre)), size = 26, lifetime = 0.6, color = TINT })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(onFloor(st, centre) + UP * 4), size = 22, lifetime = 1.0, color = TINT })
			addRing(st, onFloor(st, centre), 4, 16, t, t + 0.5, OCHRE_DEEP)
		end
		if t >= st.tailUntil then
			return false
		end
		return true
	end)
	-- The wheel's dust wake: a dust devil spinning off behind it twice along the roll (Full).
	if full then
		for i = 1, 2 do
			local when = at + (endsAt - at) * (0.3 + 0.35 * (i - 1))
			local d = WHEEL_START + (length - WHEEL_START - 4) * (0.3 + 0.35 * (i - 1)) - 8
			addDevil(st, onFloor(st, origin + dir * d + right * (WHEEL_SIDE + 4)), when, math.min(st.tailUntil, when + 0.9), 8)
		end
	end

	st.perform = function(t, motion)
		-- The sprint: legs pump hard, the body low and forward, wings tucked, the tail out flat behind to steer.
		local on = envelope(t, st.windupAt, st.tailUntil, 0.25, 0.4)
		local run = window(t, st.releaseAt - 0.1, at + 0.6)
		local cycle = math.sin(t * 2 * math.pi * (3 + 3 * run)) * (25 + 20 * run)
		pose(motion, "legL", rot(cycle, 0, 0), on)
		pose(motion, "legR", rot(-cycle, 0, 0), on)
		pose(motion, "spine", rot(-18, 0, 0), on)
		pose(motion, "head", rot(10, 0, 0), on)
		pose(motion, "wingL", rot(0, 10, 8), on)
		pose(motion, "wingR", rot(0, -10, -8), on)
		pose(motion, "tail", rot(-14, math.sin(t * 9) * 6, 0), on)
		addLift(motion, -0.3 * on)
	end
end

-- F · Granular sink. Over the wind-up the D-S disc turns to quicksand: an ochre spiral disc (SpiralDisc) turning and
-- sinking, a sienna throat at the centre and a ring of heaved sand at the rim. At contact (the pull and the damage) the
-- throat erupts into a sand geyser 14 tall (stacked Sand drums, a white-hot jet tip, a gold crown band, a sienna haze),
-- grains spiral inward over the floor, and the geyser falls back as a crown of clods. The disc stays as sand.
function Moves.F(st)
	local holder = holderFor(st)
	st.holder = holder
	addMantle(st, holder)
	local fp = fpPart(st, 1)
	local centre = onFloor(st, fp.origin or st.origin)
	local radius = fp.radius or 16
	local at = partTimes(st, 1)
	local full = st.quality == "Full"
	local spiral = mesh(st, "SpiralDisc", { material = SMOOTH, color = OCHRE_DEEP, outline = true, outlineColor = SIENNA, transparency = 1 })
	if spiral then
		spiral:Spin(-1.8)
	end
	local throat = sandPart(st, Enum.PartType.Cylinder, SIENNA, SMOOTH)
	local heave = {}
	for i = 1, (if full then 12 else 8) do
		heave[i] = ownPart(st, "Wedge", if i % 2 == 0 then OCHRE else OCHRE_DEEP, SAND, Vector3.one, 1)
	end
	local drums = {}
	for i = 1, 4 do
		drums[i] = sandPart(st, Enum.PartType.Cylinder, if i % 2 == 0 then OCHRE_LIGHT else OCHRE, SAND)
	end
	local rim = {} -- the white-hot vortex rim on the heave crest (rework r1, 2 Dec: gate 5 brightest 5% 0.48)
	for i = 1, (if full then 16 else 10) do
		rim[i] = sandPart(st, nil, CORE, NEON)
	end
	local jet = glowLine(st, CORE) -- Neon BeamCylinder, a quarter wider than the Neon Cylinder it replaces (round shading)
	local crown = glowLine(st, CORE) -- white-hot crown (gate 4: brightest 5% 0.44)
	-- the sienna haze round the geyser: three smoke points up its height (was a SmoothPlastic Cylinder)
	local soft = softField(st)
	local geyserToks = {}
	if soft then
		for i = 1, 3 do
			geyserToks[i] = Soft.Lobe(soft, SIENNA)
		end
	end
	local grains, clods = {}, {}
	for i = 1, (if full then 12 else 6) do
		grains[i] = sandPart(st, nil, if i % 3 == 0 then OCHRE_LIGHT else OCHRE, SAND)
	end
	for i = 1, (if full then 10 else 6) do
		clods[i] = sandPart(st, nil, OCHRE, SAND)
	end
	local erupted = false
	addLayer(st, function(t)
		local form = smooth(window(t, st.windupAt + 0.05, st.releaseAt))
		local fade = window(t, st.tailUntil - 0.35, st.tailUntil)
		-- The quicksand disc and its throat (floor art in palette darks).
		show(spiral, CFrame.new(centre + UP * 0.08), Vector3.new(2 * radius * (0.4 + 0.6 * form), 0.6, 2 * radius * (0.4 + 0.6 * form)),
			math.clamp(1 - form * 0.85 + fade, 0, 1))
		place(st, throat, CFrame.new(centre + UP * 0.1) * rot(0, 0, 90), Vector3.new(0.3, 9 * form, 9 * form), math.clamp(1 - form + fade, 0, 1))
		for i, w in heave do
			local a = (i - 1) / #heave * math.pi * 2 + t * 0.6
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local h = 1.8 * form * (1 - 0.5 * window(t, at, at + 0.4))
			place(st, w, CFrame.lookAlong(centre + out * (radius - 1.2) + UP * h * 0.5, -out), Vector3.new(4.2, h, 2.6), math.clamp(1 - form + fade, 0, 1))
		end
		-- The rim lip: a white-hot band riding the heave crest, brightest from contact while the disc drains.
		local lit = form * (1 - 0.6 * window(t, at + 0.5, st.tailUntil - 0.35))
		local rh = 1.8 * form * (1 - 0.5 * window(t, at, at + 0.4))
		for i, seg in rim do
			local a0 = (i - 1) / #rim * math.pi * 2 - t * 1.8
			local a1 = i / #rim * math.pi * 2 - t * 1.8
			local rr = radius - 0.2
			local p0 = centre + Vector3.new(math.cos(a0) * rr, rh + 0.15, math.sin(a0) * rr)
			local p1 = centre + Vector3.new(math.cos(a1) * rr, rh + 0.15, math.sin(a1) * rr)
			segment(st, seg, p0, p1, 0.55, if lit > 0.05 then math.clamp(1 - lit + fade, 0, 1) else 1)
		end
		-- The pull: grains spiral inward over the floor from contact.
		local pull = window(t, at - 0.05, at + 0.45)
		for i, g in grains do
			local a0 = (i - 1) / #grains * math.pi * 2
			local r = radius * (1 - easeIn(pull, 1.6)) * (0.75 + 0.25 * hash(i * 2.3))
			local a = a0 + pull * 2.4
			local p = centre + Vector3.new(math.cos(a) * r, 0.4, math.sin(a) * r)
			place(st, g, CFrame.new(p) * rot(i * 33, t * 400, 0), Vector3.one * 0.9, if pull > 0 and pull < 1 then 0 else 1)
		end
		-- The geyser: 14 tall in 0.12 s at contact, held 0.25 s, then it falls back (a crown of clods).
		local up = easeOut(window(t, at - 0.02, at + 0.12), 2.5)
		local down = window(t, at + 0.35, at + 0.75)
		local height = 14 * up * (1 - 0.85 * easeIn(down, 2))
		if up > 0 and not erupted then
			erupted = true
			cue("SinkGeyser", st, centre)
			if Species then
				burst(st, SPECIES_LIB, "SandGeyser", { at = CFrame.new(centre), size = 60, lifetime = 1.1, color = TINT_GOLD })
			end
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 30, lifetime = 0.6, color = TINT })
			addRing(st, centre, 4, radius, at, at + 0.45, OCHRE_DEEP)
		end
		local hidden = if height < 0.2 then 1 else 0
		for i, d in drums do
			local r = if i >= 3 then 2.4 else 4.2 - 0.45 * i -- the upper drums sit inside the white-hot jet (gate 3)
			local seg = height / 4
			local y = seg * (i - 0.5)
			place(st, d, CFrame.new(centre + UP * y) * rot(0, t * 200 * (if i % 2 == 0 then 1 else -1), 90), Vector3.new(seg * 1.05, 2 * r, 2 * r), hidden)
		end
		local jetL = height * 0.76 + 1.7
		local jetC = centre + UP * (height * 0.62 + 0.85)
		placeLine(jet, jetC - UP * (jetL * 0.5), jetC + UP * (jetL * 0.5), 6.5, math.max(hidden, down))
		placeLine(crown, centre + UP * (height - 1.5), centre + UP * (height + 0.3), 8.6, math.max(hidden, down * 0.8))
		for i, tok in geyserToks do
			Soft.Place(tok, centre + UP * (height * (i - 0.5) / 3), 4.5, 0.85 * (1 - math.max(hidden, down)))
		end
		stamp(st, "geyser", height)
		-- The crown falls back as clods, outward.
		for i, c in clods do
			local k = window(t, at + 0.15, at + 0.75)
			local a = (i - 1) / #clods * math.pi * 2
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local p = centre + out * (2 + 9 * k) + UP * (14 + 3 * math.sin(math.pi * k * 0.6) - 15 * k * k)
			place(st, c, CFrame.new(p) * rot(i * 50 + t * 300, 0, i * 20), Vector3.one * 1.1, if k > 0 and k < 1 then 0 else 1)
		end
		if t >= st.tailUntil then
			free(st, spiral)
			return false
		end
		return true
	end)

	st.perform = function(t, motion)
		-- A crouch with both feet pressed down (the stamp), the head down, then whipped up at the eruption.
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.3)
		local crouch = load + strike * 0.6
		addLift(motion, -0.45 * crouch + 0.6 * strike)
		pose(motion, "legL", rot(28 * crouch, 0, 8), 1)
		pose(motion, "legR", rot(28 * crouch, 0, -8), 1)
		pose(motion, "head", rot(-18 * load + 22 * strike, 0, 0), 1)
		pose(motion, "spine", rot(-12 * load + 8 * strike, 0, 0), 1)
		pose(motion, "wingL", rot(0, 0, 30 * strike), 1)
		pose(motion, "wingR", rot(0, 0, -30 * strike), 1)
		pose(motion, "tail", rot(10 * load - 14 * strike, 0, 0), 1)
		local _ = recover
	end
end

-- R · Dune exchange. A dune 16 tall rises over the lane's near end and travels the L-M lane on the server's sweep
-- front: a windward slope toward the camera (Sand ochre with three lighter wind ripples), a steep shaded slip face
-- toward the far end, a gold Neon crest line with a white-hot crest spray and a sienna haze behind the slip. Behind
-- it the uncovered floor shows dark sienna wet-sand strips; at the far end it slumps into a low burying mound.
local DUNE_H = 16
local DUNE_BACK = 12 -- windward depth
local DUNE_SLIP = 8 -- slip-face depth
function Moves.R(st)
	local holder = holderFor(st)
	st.holder = holder
	-- Studio (gates 1, 4): the mantle's low grains drew 0.14-0.2 past the lane's near edge even unflared; the bird sheds
	-- its mantle into the dune for R (hidden from wind-up to tail).
	addMantle(st, holder, { flare = function()
		return 0
	end, hidden = function()
		return true
	end })
	addSweepGusts(st)
	local fp = fpPart(st, 1)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local origin = onFloor(st, fp.origin or st.origin)
	local length = fp.length or 70
	local width = (fp.width or 20) * 1.05
	local at, endsAt = partTimes(st, 1)
	local full = st.quality == "Full"
	local back = ownPart(st, "Wedge", OCHRE, SAND, Vector3.one, 1)
	local slip = ownPart(st, "Wedge", OCHRE_DEEP, SAND, Vector3.one, 1)
	local crest = glowLine(st, GOLD) -- Neon BeamCylinders along the crest (were Neon Blocks)
	local crestCore = glowLine(st, CORE)
	-- the sienna haze blown off the slip face: smoke points riding the travelling dune (a locked body)
	local soft = softField(st)
	local duneBody = soft and Soft.Body(dir)
	local duneToks = {}
	if soft then
		for i = 1, 4 do
			duneToks[i] = Soft.Lobe(soft, SIENNA, false, duneBody)
		end
	end
	local ripples = {}
	for i = 1, 3 do
		ripples[i] = sandPart(st, nil, OCHRE_LIGHT, SAND)
	end
	local studs = {}
	for i = 1, (if full then 6 else 0) do
		studs[i] = sandPart(st, Enum.PartType.Cylinder, OCHRE_LIGHT, SAND)
	end
	local strips = {}
	for i = 1, (if full then 8 else 4) do
		strips[i] = sandPart(st, nil, SIENNA, SMOOTH)
	end
	-- The crest's along-lane position: 14 at contact to the lane's end (art within 10% of the lane's 70).
	local function crestAt(t)
		return 14 + (length - 14) * window(t, at, endsAt)
	end
	local risen, settled = false, false
	local sprayOn = nil
	local slope = math.atan2(DUNE_H, DUNE_BACK)
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt + 0.15, at), 2)
		local slump = window(t, endsAt, endsAt + 0.6)
		local fade = window(t, st.tailUntil - 0.4, st.tailUntil)
		if rise <= 0 then
			park(st, back)
			park(st, slip)
			return true
		end
		if not risen then
			risen = true
			cue("DuneRise", st, origin + dir * 14)
		end
		local c = crestAt(t)
		local h = DUNE_H * rise * (1 - 0.68 * smooth(slump))
		local alpha = fade
		local crestPoint = onFloor(st, origin + dir * c)
		-- WedgePart: the tall face is +Z, the slope falls toward -Z. Windward: +Z = +dir (tall face at the crest), its
		-- slope toward the camera. Slip: +Z = -dir (tall face at the crest), its short slope toward the far end.
		place(st, back, CFrame.lookAlong(crestPoint - dir * (DUNE_BACK * 0.5) + UP * (h * 0.5), -dir), Vector3.new(width, math.max(0.1, h), DUNE_BACK), alpha)
		place(st, slip, CFrame.lookAlong(crestPoint + dir * (DUNE_SLIP * 0.5) + UP * (h * 0.5), dir), Vector3.new(width * 0.98, math.max(0.1, h), DUNE_SLIP), alpha)
		local cp = crestPoint + UP * (h + 0.1)
		placeLine(crest, cp - right * (width * 0.49), cp + right * (width * 0.49), 1.9, math.clamp(alpha + slump * 0.6, 0, 1))
		local cc = crestPoint + UP * (h + 1.3)
		placeLine(crestCore, cc - right * (width * 0.47), cc + right * (width * 0.47), 2.2, math.clamp(alpha + slump, 0, 1))
		for i, tok in duneToks do
			local x = ((i - 0.5) / #duneToks - 0.5) * width
			Soft.Place(tok, crestPoint + dir * (DUNE_SLIP + 1.5) + right * x + UP * (h * 0.45), math.max(1, h * 0.3), 0.8 * (1 - math.max(alpha, slump)))
		end
		-- Wind ripples across the windward slope (lighter sand), lying on the slope.
		for i, r in ipairs(ripples) do
			local f = i / 4
			local p = crestPoint - dir * (DUNE_BACK * f) + UP * (h * (1 - f) + 0.15)
			place(st, r, CFrame.lookAlong(p, -dir) * CFrame.Angles(slope, 0, 0), Vector3.new(width * 0.92, 0.3, 0.9), alpha)
		end
		for i, s in studs do
			local f = 0.25 + 0.5 * ((i - 1) % 3) / 2
			local side = (if i <= 3 then -0.25 else 0.25) * width
			local p = crestPoint - dir * (DUNE_BACK * f) + right * side + UP * (h * (1 - f) + 0.2)
			place(st, s, CFrame.lookAlong(p, -dir) * CFrame.Angles(slope, 0, 0) * rot(0, 0, 90), Vector3.new(0.4, 1.3, 1.3), alpha)
		end
		-- The uncovered near end: dark wet-sand strips appear behind the dune's windward foot.
		local n = #strips
		for i, s in strips do
			local d = 3 + (length - 6) * (i - 0.5) / n
			local uncovered = c - DUNE_BACK > d and t >= at
			place(st, s, CFrame.lookAlong(onFloor(st, origin + dir * d) + UP * 0.1 + right * ((hash(i * 4.1) - 0.5) * 6), dir),
				Vector3.new(width * 0.25 + 3 * hash(i * 1.3), 0.12, (length - 6) / n * 0.6), if uncovered then math.clamp(0.25 + fade, 0, 1) else 1)
		end
		stamp(st, "dune", h * (1 - alpha))
		if full and Species and t >= at - 0.05 and t < endsAt and not sprayOn then
			sprayOn = burst(st, SPECIES_LIB, "SandSpray", { at = function()
				return CFrame.lookAlong(onFloor(st, origin + dir * crestAt(st.t or t)) + UP * (DUNE_H + 0.8), dir + UP * 0.4)
			end, size = 24, loopFor = math.max(0.1, endsAt - t), color = TINT })
		end
		if t >= endsAt and not settled then
			settled = true
			cue("DuneSettle", st, crestPoint)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(crestPoint), size = 28, lifetime = 0.6, color = TINT })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(crestPoint + UP * 5), size = 24, lifetime = 1.0, color = TINT })
		end
		return t < st.tailUntil
	end)
	-- Dust devils peel off the dune's two ends mid-travel (Full).
	if full then
		local mid = at + (endsAt - at) * 0.5
		for _, side in { -1, 1 } do
			addDevil(st, onFloor(st, origin + dir * (14 + (length - 14) * 0.45) + right * side * (width * 0.5 + 2)), mid, math.min(st.tailUntil, mid + 0.8), 9)
		end
	end

	st.perform = function(t, motion)
		-- The tail whips hard to one side and across (it heaves the dune), the body turns into it, the legs brace wide.
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.35)
		pose(motion, "tail", rot(-6 * strike, 45 * load - 60 * strike, 0), 1)
		pose(motion, "spine", rot(-6 * strike, -14 * load + 18 * strike, 0), 1)
		pose(motion, "legL", rot(-10 * load, 0, 12 * (load + strike)), 1)
		pose(motion, "legR", rot(10 * load, 0, -12 * (load + strike)), 1)
		pose(motion, "head", rot(8 * strike, 10 * load - 12 * strike, 0), 1)
		pose(motion, "wingL", rot(0, 0, 18 * strike), 1)
		pose(motion, "wingR", rot(0, 0, -18 * strike), 1)
		local _ = recover
	end
end

-- ── Q set piece: a sandstorm (one per client, restored exactly) ─────────────────────────────────
-- b4sky (2 Dec): the grade and the Lighting go through the shared SkySetPiece arbiter, which captures the base once
-- for every overlapping sky cast and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local sky = nil

local function attachSkyLighting(sp)
	if sp.piece then
		return
	end
	local piece = SkySetPiece.Push("S36")
	sp.piece = piece
	sp.saved = { brightness = piece:Base("Lighting", "Brightness"), ambient = piece:Base("Lighting", "Ambient"),
		outdoor = piece:Base("Lighting", "OutdoorAmbient") }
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
	local sp = { startAt = st.windupAt, untilAt = st.tailUntil, centre = centre, parts = {}, castId = st.castId }
	if ownerManual then
		attachSkyLighting(sp)
	end
	-- Far sand curtains behind the field: tall sienna and ochre dust walls (alpha), far past the hourglass.
	local dir = st.direction
	local across = rightOf(dir)
	sp.curtains = {}
	-- Retrofit (8 Dec): each curtain is a grid of Niagara smoke points on the sky's own field (one group per curtain),
	-- not a SmoothPlastic slab. The sky outlives single casts, so it has its own castId key.
	if Soft and Soft.Ready and Soft.Ready() then
		sp.soft = Soft.New({ castId = "S36sky:" .. tostring(st.castId), quality = qualityOf(st), speciesId = KIT_ID, floorY = st.floorY })
	end
	local curtainStyle = { name = "curtain" }
	for i = 1, (if st.quality == "Reduced" then 3 else 6) do
		local size = Vector3.new(70 + 40 * hash(i * 6.1), 40 + 30 * hash(i * 2.3), 4)
		local p = centre + dir * (95 + 40 * hash(i * 8.3)) + across * ((hash(i * 3.7) - 0.5) * 170) + UP * (14 + 16 * hash(i * 5.9))
		local cf = CFrame.lookAlong(p, -dir) * CFrame.Angles(0, 0, rad((hash(i * 1.3) - 0.5) * 16))
		local rec = { alpha = 0.35 + 0.15 * hash(i * 4.1), points = {} }
		if sp.soft then
			local nx, ny = math.max(2, math.ceil(size.X / 24)), math.max(2, math.ceil(size.Y / 24))
			for ix = 1, nx do
				for iy = 1, ny do
					local local_ = Vector3.new(((ix - 0.5) / nx - 0.5) * size.X, ((iy - 0.5) / ny - 0.5) * size.Y, 0)
					table.insert(rec.points, { tok = Soft.Lobe(sp.soft, if i % 2 == 0 then SIENNA else SIENNA_MID, false, nil, curtainStyle, i),
						pos = cf * local_, r = math.min(size.X / nx, size.Y / ny) * 0.55 })
				end
			end
		end
		sp.curtains[i] = rec
	end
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
		if sp.piece then
			sp.piece:Pop() -- the grade and the Lighting return to base once no other sky cast holds them
		end
		if sp.soft and Soft then
			pcall(Soft.End, sp.soft)
		end
		sky = nil
		return
	end
	local fall = smooth(window(now, sp.startAt, sp.startAt + 0.8))
	local lift = smooth(window(now, sp.untilAt - 0.8, sp.untilAt))
	local k = fall * (1 - lift)
	sp.k = k
	-- A warm, dimmed sandstorm light (the hourglass's Neon lines and the stream stay the brightest pixels).
	if sp.piece then
		local sv = sp.saved
		sp.piece:Set({
			ColorCorrection = {
				Brightness = -0.06 * k,
				Contrast = 0.12 * k,
				Saturation = -0.08 * k,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 188), k),
			},
			Lighting = {
				Brightness = sv.brightness * (1 - 0.35 * k),
				Ambient = sv.ambient:Lerp(Color3.fromRGB(120, 78, 40), k),
				OutdoorAmbient = sv.outdoor:Lerp(Color3.fromRGB(150, 100, 56), k),
			},
		})
	end
	for _, c in sp.curtains or {} do
		for _, pt in c.points do
			Soft.Place(pt.tok, pt.pos, pt.r, k * (0.55 + c.alpha)) -- the slabs were 50-65% clear; lobes under 0.45 stop emitting
		end
	end
	if sp.soft then
		Soft.Flush(sp.soft, now)
	end
end

-- Q · Hourglass run. The sky turns to a sandstorm. The roadrunner's sand double (a brick runner of sand, 2.2x) bursts
-- from the caster and laps the D-L field, a wall of sand rising behind it; at contact the wall funnels up into an
-- hourglass 60 tall standing on the target, leaning 30 degrees away from the camera (so the neck and the bottom bulb
-- read in the default frame; the top bulb may clip, G17): sienna studded caps and four pillars, opaque Sand masses in
-- the bulbs with gold lit rims, faint turquoise glass lines (meridian ribs and a waist ring per bulb). The top sand pours
-- through the neck (a white-hot stream with SandStream grains) onto the enemies in the bottom, whose pile rises over
-- them (they sink to the chest at the Stun). The double hops onto the top cap and the hourglass flips 180 degrees about
-- its neck; everything falls the other way, and the glass bursts: ribs and shards fly, the sand collapses into a surge
-- ring across the disc, the caps and pillars topple and sink.
local HG_H = 60
local HG_LEAN = rad(45) -- Studio (gate 2): 30 put the neck at the frame top from the follow camera; 45 shows bottom bulb, neck and the top flare
local HG_BULB = 16 -- bulb radius at its widest
local HG_NECK = 2.4
local LAP_R = 26
-- Bulb profile: radius at s (0 = cap, 30 = neck) along a half.
local function bulbRadius(s)
	local u = s / (HG_H * 0.5)
	return HG_NECK + (HG_BULB - HG_NECK) * math.sin(math.pi * math.clamp(1 - u, 0, 1) * 0.5 + (1 - u) * 0.35) ^ 1.3 * (1 - 0.08 * u)
end
function Moves.Q(st)
	local holder = holderFor(st)
	st.holder = holder
	local full = st.quality == "Full"
	local fp = fpPart(st, 1)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local centre = onFloor(st, fp.origin or st.origin)
	local casterP = onFloor(st, st.origin or centre - dir * 45)
	local tPour = partTimes(st, 2)
	local tSink = partTimes(st, 3)
	local tFlip = partTimes(st, 4)
	local tBurst = partTimes(st, 5)
	local at = partTimes(st, 1)
	local sp = acquireSky(st, centre)
	sp.liftAt = tBurst + 0.6
	addSweepGusts(st)
	-- The caster dissolves into the double: the mantle flares through the lap and comes back after the burst.
	addMantle(st, holder, {
		flare = function(t)
			return envelope(t, st.windupAt, tBurst + 0.4, 0.2, 0.4)
		end,
	})
	local runner = Prop.new(RUNNER_PARTS, "SiroccoDouble", 2.2)
	runner:SetAlpha(1)
	st.props = st.props or {}
	table.insert(st.props, runner)

	-- The hourglass frame: built about the neck N with its axis U (leaning 30 degrees away), flipped about `right`.
	local U0 = (UP * math.cos(HG_LEAN) + dir * math.sin(HG_LEAN)).Unit
	local N0 = centre + U0 * (HG_H * 0.5)
	local function glassFrame(t)
		local flip = smooth(window(t, tFlip - 0.1, tFlip + 0.4))
		local base = CFrame.fromMatrix(N0, right, U0) -- X = right, Y = U (the hourglass axis), Z = right x U
		-- Studio (gate 1): flipping about `right` swung one bulb over the follow camera (the held peak became a sienna
		-- bowl overhead). It now cartwheels about its own Z, in the plane facing the camera, so the bulbs swing sideways.
		return base * CFrame.Angles(0, 0, math.pi * flip), flip
	end
	-- Parts.
	local ribs, rings = {}, {}
	local meridians = if full then 8 else 4
	local SEG = { 0, 8, 16, 24, 30 }
	for b = 1, 2 do
		ribs[b] = {}
		for m = 1, meridians do
			ribs[b][m] = {}
			for k = 1, #SEG - 1 do
				ribs[b][m][k] = sandPart(st, nil, TURQ_NEON, NEON)
			end
		end
		rings[b] = {}
		for k = 1, (if full then 10 else 6) do
			rings[b][k] = sandPart(st, nil, TURQ_NEON, NEON)
		end
	end
	local caps = { sandPart(st, Enum.PartType.Cylinder, SIENNA, SMOOTH), sandPart(st, Enum.PartType.Cylinder, SIENNA, SMOOTH) }
	local capRims = { sandPart(st, Enum.PartType.Cylinder, GOLD, NEON), sandPart(st, Enum.PartType.Cylinder, GOLD, NEON) }
	local pillars = {}
	for i = 1, 4 do
		pillars[i] = sandPart(st, nil, SIENNA_MID, SMOOTH)
	end
	local capStuds = {}
	for i = 1, (if full then 8 else 0) do
		capStuds[i] = sandPart(st, Enum.PartType.Cylinder, SIENNA_MID, SMOOTH)
	end
	local massA, massB = {}, {} -- A starts in the top bulb (it drains), B is the bottom pile (it fills)
	for i = 1, 3 do
		massA[i] = sandPart(st, Enum.PartType.Cylinder, if i == 2 then OCHRE_LIGHT else OCHRE, SAND)
		massB[i] = sandPart(st, Enum.PartType.Cylinder, if i == 2 then OCHRE_LIGHT else OCHRE, SAND)
	end
	local rimA, rimB = sandPart(st, Enum.PartType.Cylinder, GOLD, NEON), sandPart(st, Enum.PartType.Cylinder, GOLD, NEON)
	local stream = glowLine(st, CORE) -- Neon BeamCylinders (were Neon Cylinders)
	local neckGlow = glowLine(st, CORE) -- the white-hot neck collar (the value peak)
	local streamBody = glowLine(st, GOLD)
	local wall = {}
	for i = 1, (if full then 24 else 14) do
		wall[i] = sandPart(st, nil, if i % 3 == 0 then OCHRE_DEEP else OCHRE, SAND)
	end
	local surge = {}
	for i = 1, (if full then 16 else 10) do
		surge[i] = ownPart(st, "Wedge", if i % 2 == 0 then OCHRE else OCHRE_DEEP, SAND, Vector3.one, 1)
	end
	local shards = {}
	if full then
		for i = 1, 12 do
			shards[i] = mesh(st, "Shard", { material = NEON, color = TURQ_NEON, outline = false, transparency = 1 })
		end
	end

	-- The lap: from the caster to the circle's near point, then once round counter-clockwise (the server's lap tangent
	-- sense), the wall rising behind the runner; then it waits at the near side and hops onto the top cap at the flip.
	local lapStart, lapEnd = st.windupAt + 0.25, at - 0.05
	local nearAngle = math.atan2(-dir.Z, -dir.X) -- the circle point nearest the caster
	local function circlePoint(a, r)
		return centre + Vector3.new(math.cos(a), 0, math.sin(a)) * (r or LAP_R)
	end
	local function runnerFrame(t)
		if t < lapStart then
			local k = window(t, st.windupAt, lapStart)
			local p = casterP:Lerp(circlePoint(nearAngle), easeIn(k, 1.5))
			return CFrame.lookAlong(p, dir), 0
		elseif t < lapEnd then
			local k = window(t, lapStart, lapEnd)
			local a = nearAngle + k * math.pi * 2
			local p = circlePoint(a)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			return CFrame.lookAlong(p, tangent) * CFrame.Angles(0, 0, rad(-18)), 1
		end
		local wait = circlePoint(nearAngle, LAP_R - 6)
		local hop = window(t, tFlip - 0.35, tFlip - 0.05)
		if hop <= 0 then
			return CFrame.lookAlong(wait, dir), 2
		end
		local frame = glassFrame(t)
		local topP = (frame * CFrame.new(0, HG_H * 0.5 + 1.2, 0)).Position
		if hop < 1 then
			local p = wait:Lerp(topP, hop) + UP * (8 * math.sin(math.pi * hop))
			return CFrame.lookAlong(p, dir), 3
		end
		return CFrame.lookAlong(topP, dir), 4
	end
	local formed, poured, sunk, flipped, bursted = false, false, false, false, false
	local streamFx = nil
	addLayer(st, function(t)
		local frame, flip = glassFrame(t)
		local form = easeOut(window(t, at - 0.05, at + 0.45), 2)
		local burstK = window(t, tBurst, tBurst + 0.9)
		local gone = window(t, tBurst + 0.5, st.tailUntil)
		-- The runner.
		local rf, phase = runnerFrame(t)
		local runnerOn = t >= st.windupAt + 0.05 and t < tBurst + 0.25
		runner:PivotTo(rf)
		runner:SetLaw11(1 - runner:Opacity(st.floorY)) -- law 11: the double fades inside live warnings like every part
		runner:SetAlpha(if runnerOn then 0 else 1)
		runner:SetGlow(if phase == 1 then 0.6 + 0.4 * math.sin(t * 30) else 0.3)
		-- The wall of sand: slabs on the lap circle rise behind the runner to 9, then are drawn up into the glass.
		for i, w in wall do
			local a = nearAngle + (i - 0.5) / #wall * math.pi * 2
			local passAt = lapStart + (i - 0.5) / #wall * (lapEnd - lapStart)
			local h = 9 * easeOut(window(t, passAt, passAt + 0.25), 2) * (1 - form)
			local p = circlePoint(a, LAP_R + 1.5)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			place(st, w, CFrame.lookAlong(p + UP * (h * 0.5), tangent), Vector3.new(2.6, math.max(0.1, h), 2 * math.pi * LAP_R / #wall * 1.05),
				if h < 0.2 then 1 else 0)
		end
		if t < at - 0.05 or gone >= 1 then
			for _, b in ribs do
				for _, m in b do
					for _, p in m do
						park(st, p)
					end
				end
			end
			if gone >= 1 then
				return t < st.tailUntil
			end
			return true
		end
		if not formed then
			formed = true
			cue("HourglassRise", st, centre)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 60, lifetime = 0.7, color = TINT })
		end
		local alpha = math.clamp(gone, 0, 1)
		local grow = form -- the glass draws up from its bottom cap
		local function P(x, y, z) -- hourglass-local point (y along the axis from the neck) to world
			return (frame * CFrame.new(x, y, z)).Position
		end
		-- Glass ribs (meridians) and waist rings, flying outward at the burst.
		for b = 1, 2 do
			local sign = if b == 1 then -1 else 1 -- 1 = the bulb below the neck at rest
			for m = 1, meridians do
				local ang = (m - 0.5) / meridians * math.pi * 2
				local cx, cz = math.cos(ang), math.sin(ang)
				for k = 1, #SEG - 1 do
					local s0, s1 = SEG[k], SEG[k + 1]
					local y0, y1 = sign * (HG_H * 0.5 - s0), sign * (HG_H * 0.5 - s1)
					local r0, r1 = bulbRadius(s0), bulbRadius(s1)
					local a = P(cx * r0, y0, cz * r0)
					local c = P(cx * r1, y1, cz * r1)
					local shown = if b == 1 then grow > (k - 1) / 4 else grow > 0.5 + (4 - k) / 8
					local fly = burstK * 18
					local out = flat((a + c) * 0.5 - N0)
					out = if out.Magnitude > 0.1 then out.Unit else right
					local off = out * fly + UP * (6 * burstK - 14 * burstK * burstK)
					segment(st, ribs[b][m][k], a + off, c + off, 0.32, if shown then math.clamp(0.2 + alpha + burstK * 0.6, 0, 1) else 1)
				end
			end
			-- the waist ring at the bulge (s = 10)
			local ys = sign * (HG_H * 0.5 - 10)
			local rr = bulbRadius(10)
			for k, p in rings[b] do
				local a0 = (k - 1) / #rings[b] * math.pi * 2
				local a1 = k / #rings[b] * math.pi * 2
				local shown = if b == 1 then grow > 0.3 else grow > 0.8
				local off = UP * (-10 * burstK * burstK)
				segment(st, p, P(math.cos(a0) * rr, ys, math.sin(a0) * rr) + off, P(math.cos(a1) * rr, ys, math.sin(a1) * rr) + off, 0.28,
					if shown then math.clamp(0.25 + alpha + burstK, 0, 1) else 1)
			end
		end
		-- Caps (octagonal sienna slabs with a gold lit rim and studs) and four pillars; they topple outward at the burst.
		for i = 1, 2 do
			local y = (if i == 1 then -1 else 1) * (HG_H * 0.5 + 1.2)
			-- gate 3: the bottom cap, tilted with the lean, stood up as a sienna slab behind the pile; only the top cap is drawn
			local shown = if i == 1 then false else grow > 0.9
			local topple = CFrame.new(0, -burstK * burstK * 20, 0) * CFrame.Angles(burstK * rad(70) * (if i == 1 then 1 else -1), 0, 0)
			local capFrame = frame * topple * CFrame.new(0, y, 0) * rot(0, 0, 90)
			place(st, caps[i], capFrame, Vector3.new(2.4, 2 * (HG_BULB + 1.5), 2 * (HG_BULB + 1.5)), if shown then alpha else 1)
			place(st, capRims[i], capFrame * CFrame.new(if i == 1 then 1.3 else -1.3, 0, 0), Vector3.new(0.3, 2 * (HG_BULB + 1.7), 2 * (HG_BULB + 1.7)),
				if shown then math.clamp(alpha + 0.1, 0, 1) else 1)
		end
		for i, s in capStuds do
			local a = (i - 0.5) / #capStuds * math.pi * 2
			place(st, s, frame * CFrame.new(math.cos(a) * (HG_BULB - 1), -(HG_H * 0.5 + 2.7) - burstK * burstK * 20, math.sin(a) * (HG_BULB - 1)) * rot(0, 0, 90),
				Vector3.new(0.6, 1.8, 1.8), 1) -- the bottom cap's studs go with the cap (gate 3)
		end
		for i, pl in pillars do
			local a = rad(45) + (i - 1) * math.pi * 0.5
			local x, z = math.cos(a) * (HG_BULB + 0.5), math.sin(a) * (HG_BULB + 0.5)
			local len = HG_H * (0.2 + 0.8 * grow) + 2.4
			local out = Vector3.new(x, 0, z).Unit
			local tip = CFrame.fromAxisAngle(Vector3.new(-out.Z, 0, out.X), burstK * rad(60))
			place(st, pl, frame * CFrame.new(x, -(HG_H * 0.5) + len * 0.5 - 1.2, z) * tip * CFrame.new(0, -burstK * burstK * 18, 0),
				Vector3.new(1.8, len, 1.8), math.clamp(alpha + 1 - cameraClear(N0, 8, 20), 0, 1))
		end
		-- Sand masses: A fills the upper bulb and drains through the pour; B piles in the lower bulb over the enemies.
		-- After the flip the frame has turned, so the full pile is now on top and falls the other way (it drains).
		local drain = window(t, tPour, tFlip - 0.1)
		local redrain = window(t, tFlip + 0.25, tBurst)
		local aLevel = math.max((1 - drain) * grow, 0.5 * redrain) -- A: full top bulb -> empty -> refills after the flip
		local bLevel = drain * (1 - 0.5 * redrain) -- B: empty -> the full pile -> pours back after the flip
		local collapse = burstK
		local function mass(list, rim, bulbSign, level)
			-- three stacked drums from the cap toward the neck, the top drum lit by a gold rim
			local depth = 22 * level
			for i, d in list do
				local s0 = depth * (i - 1) / 3
				local s1 = depth * i / 3
				local sMid = (s0 + s1) * 0.5
				local r = bulbRadius(sMid) * 0.92
				local y = bulbSign * (HG_H * 0.5 - sMid)
				local f = frame * CFrame.new(0, y, 0) * rot(0, 0, 90)
				-- the burst: the masses slump and shrink into the surge (growing them filled the frame at the tail)
				place(st, d, f * CFrame.new(-collapse * 6, 0, 0), Vector3.new(math.max(0.1, s1 - s0), 2 * r * (1 - collapse * 0.5), 2 * r * (1 - collapse * 0.5)),
					if level < 0.02 then 1 else math.clamp(alpha + collapse * 1.6, 0, 1))
			end
			local sTop = depth
			local rTop = bulbRadius(sTop) * 0.92
			place(st, rim, frame * CFrame.new(0, bulbSign * (HG_H * 0.5 - sTop), 0) * rot(0, 0, 90), Vector3.new(0.25, 2 * rTop + 0.4, 2 * rTop + 0.4),
				if level < 0.02 then 1 else math.clamp(0.15 + alpha + collapse * 1.3, 0, 1))
		end
		mass(massA, rimA, 1, aLevel)
		mass(massB, rimB, -1, bLevel)
		-- The stream through the neck: from the neck to the pile below (or, after the flip, from the neck toward the
		-- bulb that is now below).
		placeLine(neckGlow, frame.Position - frame.UpVector * 1.9, frame.Position + frame.UpVector * 1.9, 2 * HG_NECK + 5.2, math.clamp(alpha + burstK * 1.5, 0, 1))
		local pouring = (t >= tPour - 0.05 and t < tFlip - 0.1) or (t >= tFlip + 0.25 and t < tBurst)
		local below = if t < tFlip then -1 else 1
		-- pileTop: the distance from the neck down the axis to the surface of the sand in the bulb below
		local pileTop = if t < tFlip then (HG_H * 0.5 - 22 * bLevel) else (HG_H * 0.5 - 22 * aLevel)
		local drop = math.max(2, pileTop)
		local a = P(0, 0, 0)
		local c = P(0, below * drop, 0)
		if pouring then
			placeLine(stream, a, c, 2.1, alpha)
			placeLine(streamBody, a, c, 2.9, math.clamp(0.25 + alpha, 0, 1))
			if Species and not streamFx then
				streamFx = burst(st, SPECIES_LIB, "SandStream", { at = function()
					return CFrame.lookAt((a + c) * 0.5, (a + c) * 0.5 - dir) -- upright, facing the camera
				end, size = math.max(12, drop * 1.6), loopFor = math.max(0.1, tBurst - t), color = TINT_GOLD })
			end
		else
			hide(stream)
			hide(streamBody)
		end
		if t >= tPour and not poured then
			poured = true
			cue("HourglassPour", st, N0)
		end
		if t >= tSink and not sunk then
			sunk = true
			cue("HourglassSink", st, centre)
			addRing(st, centre, 8, 24, t, t + 0.5, OCHRE_DEEP)
		end
		if t >= tFlip - 0.1 and not flipped then
			flipped = true
			cue("HourglassFlip", st, N0)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 50, lifetime = 0.6, color = TINT })
		end
		-- The burst: shards, the GlassBurst at the neck and the bulbs, and the surge ring across the disc.
		if t >= tBurst and not bursted then
			bursted = true
			cue("GlassBurst", st, N0)
			if Species then
				burst(st, SPECIES_LIB, "GlassBurst", { at = cameraFacing(N0), size = 70, lifetime = 1.2, color = TINT_GLASS })
				burst(st, SPECIES_LIB, "GlassBurst", { at = cameraFacing(P(0, -HG_H * 0.3, 0)), size = 50, lifetime = 1.0, color = TINT_GLASS })
			end
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(centre + UP * 6), size = 60, lifetime = 1.4, color = TINT })
			addRing(st, centre, 6, 32, t, t + 0.7, OCHRE_DEEP)
		end
		for i, sh in ipairs(shards) do
			if sh then
				if t < tBurst then
					hide(sh)
				else
					local ang = (i - 0.5) / #shards * math.pi * 2
					local out = (right * math.cos(ang) + dir * math.sin(ang) * 0.6 + UP * 0.3).Unit
					local k = window(t, tBurst, tBurst + 0.8)
					local p = N0 + U0 * ((hash(i * 2.7) - 0.5) * 30) + out * (4 + 26 * easeOut(k, 1.6)) + UP * (-16 * k * k)
					show(sh, CFrame.lookAt(p, p + out) * rot(-90, 0, t * 200 + i * 30), Vector3.new(0.5, 4 + 2 * hash(i), 0.6), math.clamp(k ^ 2 + alpha, 0, 1))
				end
			end
		end
		for i, w in surge do
			local ang = (i - 0.5) / #surge * math.pi * 2
			local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local k = window(t, tBurst + 0.05, tBurst + 0.7)
			local r = 6 + 26 * easeOut(k, 1.8)
			local h = 6 * (1 - k)
			place(st, w, CFrame.lookAlong(centre + out * r + UP * (h * 0.5), out), Vector3.new(2 * math.pi * r / #surge * 1.05, math.max(0.1, h), 3.2),
				if k > 0 and k < 1 then math.clamp(alpha, 0, 1) else 1)
		end
		-- Hero height: the glass top over the floor (stamp), the shown height.
		local topY = math.max(P(0, HG_H * 0.5, 0).Y, P(0, -HG_H * 0.5, 0).Y) - centre.Y
		stamp(st, "hourglass", topY * grow * (1 - burstK))
		local _ = flip
		return t < st.tailUntil
	end)

	st.perform = function(t, motion)
		-- It rears (head and tail up and back), its sand mantle flares as the double runs, then it hops at the flip and
		-- spills forward with the burst.
		local rear = envelope(t, st.windupAt, at + 0.2, 0.3, 0.3)
		local hop = envelope(t, tFlip - 0.35, tFlip + 0.25, 0.15, 0.2)
		local spill = envelope(t, tBurst - 0.05, st.tailUntil, 0.1, 0.6)
		pose(motion, "head", rot(25 * rear - 14 * spill, 0, 0), 1)
		pose(motion, "tail", rot(20 * rear - 10 * spill, 0, 0), 1)
		pose(motion, "spine", rot(14 * rear - 16 * spill, 0, 0), 1)
		pose(motion, "wingL", rot(0, 0, 40 * hop + 20 * rear), 1)
		pose(motion, "wingR", rot(0, 0, -40 * hop - 20 * rear), 1)
		pose(motion, "legL", rot(-20 * hop + 20 * spill, 0, 0), 1)
		pose(motion, "legR", rot(-20 * hop - 20 * spill, 0, 0), 1)
		addLift(motion, 2.5 * hop)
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
			warn("[S36] " .. tostring(err))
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
		elseif S36.frozen then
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
	if not S36.frozen then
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
		if h.mantle.model then
			h.mantle:SetLaw11(1 - h.mantle:Opacity())
		end
	end
	-- Holders: a mace not reclaimed by the next cast fades up and away.
	for key, h in holders do
		if S36.frozen then
			break
		elseif h.releasedAt and now > h.releasedAt then
			local k = window(now, h.releasedAt, h.releasedAt + 0.3)
			h.mantle:PivotTo(h.mantle.frame + UP * (k * 2))
			h.mantle:SetAlpha(k)
			if k >= 1 then
				h.mantle:Destroy()
				holders[key] = nil
			end
		elseif not h.releasedAt and not casts[h.owner] then
			h.releasedAt = now + 0.3
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S36.Start()
	if started then
		return
	end
	started = true
	S36.connections = {}
	RunService:BindToRenderStep("S36SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S36.stopped then
			return
		end
		S36.connections[#S36.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
			for _, name in { "SandSpray", "SandStream", "GlassBurst", "DustDevil", "SandGeyser" } do
				table.insert(list, { SPECIES_LIB, name })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S36.Debug()
	local live = {}
	for id, st in casts do
		local n = 0
		for _ in st.meshes do
			n += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, meshes = n, flips = #st.flips, t = st.t and (st.t - st.windupAt) })
	end
	local mantles = 0
	for _ in holders do
		mantles += 1
	end
	return { stats = stats, live = live, holders = mantles, sky = sky ~= nil, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S36 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S36.WaitFreeze(slot, field, offset, kind, timeout)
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
		S36.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S36.Thaw()
	S36.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, mantles) and require a fresh clone.
function S36.Stop()
	S36.stopped = true
	RunService:UnbindFromRenderStep("S36SpeciesLayers")
	for _, c in S36.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, h in holders do
		h.mantle:Destroy()
		holders[key] = nil
	end
	if sky then
		sky.untilAt = -1
		stepSky(serverNow())
	end
end

function S36.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S36.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S36StudioBridge")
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

function S36.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function S36.ResetStats()
	stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
	return true
end

-- Studio bench: re-pose cost of n S36 atlas bodies with a full cast pose.
function S36.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("SiroccoRig")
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

S36.Moves = Moves
S36.Prop = Prop

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S36StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S36StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S36[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S36.Start()

return S36
