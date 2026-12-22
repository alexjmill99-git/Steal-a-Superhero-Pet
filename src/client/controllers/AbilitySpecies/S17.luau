--!nonstrict
-- S17 Breakwater species hero layers (pet ability overhaul, Phase 4 batch 2). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S17.luau (Force fields, hook Force fields via S03's `cover` op). Template: S13's skinned
-- body-plan seam, with S04's channel-mapped performance and S03's standing-pane handling.
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and only
-- for casts whose abilityKit.kitId == "S17" (later events by castId). The Cast Director draws the shared spectacle stack
-- (aura, dim, impact frames, hit-stop, shake, FOV, light, rings, dust skirt, ground mark and debris); this module draws what
-- is Breakwater's own: hexagonal hard-light constructs with ivory edges over a deep sea-glass dark (the batch 2 lead's look):
--   M1  folding screens of force panes 12 tall (finisher 14) riding the fan sweep front, shattering; the finisher's centre
--       pane stops and stands as the hook barrier;
--   E   a bubble formed at the chest and swelling with the Push front: a band of hex panes 16 tall (camera-side arc
--       culled) under an ivory line cap to 28, popping into panes and a pane ring;
--   F   a slab of force 20 wide hung over the lane, hammering the far, middle and near pads with a crown of shards;
--   R   a cage of thick ivory straps over a 50% dark hex fill closing round the pack, lifting it 10, squeezing, dropping;
--   Q   an outer hex dome 50 tall over the field (light-bending lines over a sea-glass veil), an inner dome growing from the
--       centre, floor bricks peeling up into a ring wall pressed against the outer wall, both domes shattering into
--       falling panes;
-- the species flipbooks (library "Breakwater", S17BreakwaterNiagara: PaneShatter, DomeFall, ForceRipple) and the shared
-- Impact and Energy ones; the hook's standing panes; and the walrus's own performance per move.
--
-- No translucent shell is a hero (batch 1 ruling, lead review 30 Nov): E's hero is a band of framed dark panes the camera
-- stays outside of, R's is a strap frame, Q's the brick ring pressed against the wall; domes and caps are ivory line
-- layers only. Law 8: standing panes, the slab, bricks, band panes and falling panes fade inside the cone from the camera
-- to the caster (2 studs wide at the camera, 6 at the caster; the S13 precedent).
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15), never
-- on a real-time net (batch 1, G19). Pooled geometry is acquired under the castId and quality; endCast releases it. Law 11:
-- every pooled handle and own part is faded per frame after its element posed it (S13 law11Pass), with the warning test
-- column clamped to the floor (B7).
--
-- Rig: BreakwaterRig (skinned, BodyPlanPose profile S17 "pinniped", model forward -Z, L = -X; sockets are bones:
-- CastOrigin, Chest, TuskTipL/R, GroundFX). Performances are keyed by anatomical channel (spine, neck, head, jaw, foreL,
-- ...) through CHANNEL_MAP to bones, multiplied onto profile.drives (model-pivot basis, as PetController setBone), the rest
-- written absolutely and reset when no cast poses them. The pet performs on manual and autonomous casts (S04). The avatar's
-- body belongs to the universal avatar cast clip: no avatar joint is posed here; hand-side effects follow its RightHand.
--
-- Hook: ground Mark CastVerbs carrying `pane` (op `cover`) stand a barrier pane for its lifetime; the M1 finisher's centre
-- pane hands over to it.
--
-- Hero heights (studs, against the 5-stud avatar): M1 panes 12, finisher 14; E band 16, cap 28; F slab top 20, shard crown
-- 13; R cage 26 closed, 36 lifted; Q outer dome 50, ring wall about 19.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local VfxFolder = Shared:WaitForChild("Vfx")
local Library = require(VfxFolder:WaitForChild("AbilityLibrary"))
local MeshKit = require(VfxFolder:WaitForChild("MeshKit"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local KIT_ID = "S17"
local LIB = "Breakwater"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)
local WHITE = Color3.new(1, 1, 1)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Breakwater.
local BW = nil
do
	local mine = VfxFolder:FindFirstChild("S17BreakwaterNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Breakwater = Library.Breakwater or entries
			BW = entries
		end
	end
end
Species.Library = BW

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local panes = {} -- hook pane id (server planted object id) -> pane
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	panes = 0, handovers = 0, errors = 0, lastError = nil, law11Faded = 0, camFaded = 0,
}
Species.Stats = stats

local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
end

local function smooth(x)
	local u = clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

local function ramp(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return smooth((t - a) / (b - a))
end

local function lin(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return clamp((t - a) / (b - a), 0, 1)
end

local function outQuad(u)
	u = clamp(u, 0, 1)
	return 1 - (1 - u) * (1 - u)
end

local function outBack(x)
	local u = clamp(x, 0, 1)
	local c = 1.7
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function right(d)
	return Vector3.new(-d.Z, 0, d.X)
end

local function turnY(d, degrees)
	local a = rad(degrees)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

-- An upright frame facing `normal` (its -Z looks along normal) standing at `base` (bottom edge centre).
local function facing(base, normal)
	local n = unitFlat(normal)
	return CFrame.lookAt(base, base + n)
end

-- A frame whose +Y axis is `axis` (domes and slabs).
local function axisFrame(pos, axis)
	local y = axis.Unit
	local ref = if math.abs(y.Y) > 0.9 then Vector3.xAxis else UP
	local x = ref:Cross(y).Unit
	local z = x:Cross(y).Unit
	return CFrame.fromMatrix(pos, x, y, z)
end

-- ── Law 11 (S13 law11Pass, batch 1 B7 column clamp) ──────────────────────────────────────────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	if part.Position.Y < -2000 then
		return -- parked
	end
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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
	if part.Position.Y < -2000 then
		law11Own[part] = nil
		return
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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

local function law11Pass(cast)
	local floorY = cast.floorY or 0
	for _, h in cast.handles do
		law11Handle(h, floorY)
	end
	for _, part in cast.own do
		law11Part(part, floorY)
	end
end

-- ── Law 8: the cone from the camera to the caster ────────────────────────────────────────────────
-- Returns an opacity multiplier for a piece centred at p with a rough half-extent `pad`: 1 outside the cone, 0.1 inside.
local function coneFactor(cone, p, pad)
	if not cone then
		return 1
	end
	local v = p - cone.a
	local s = v:Dot(cone.u)
	if s <= 0 or s >= cone.len - 0.5 then
		return 1
	end
	local perp = (v - cone.u * s).Magnitude - (pad or 0)
	local radius = 2 + 4 * (s / cone.len)
	if perp >= radius + 1.5 then
		return 1
	end
	stats.camFaded += 1
	return 0.1 + 0.9 * clamp((perp - radius) / 1.5, 0, 1)
end

-- ── Folder and own parts ─────────────────────────────────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("BreakwaterFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BreakwaterFx"
		folder.Parent = Workspace
	end
	return folder
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 30 else 70
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = if shape == "disc" then Enum.PartType.Cylinder else Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
	part.CFrame = PARK
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		part.CFrame = PARK
		local shape = part:GetAttribute("Shape") or "block"
		partFree[shape] = partFree[shape] or {}
		table.insert(partFree[shape], part)
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	if opts.outline == nil then
		opts.outline = false
	end
	opts.cframe = opts.cframe or PARK
	-- The pool's real-time expiry is only a leak guard: endCast on the cast clock releases everything (G19). 600 s, not
	-- 120: a gate run holds a Q for a dozen frozen captures, and 120 s of real time expired the dome mid-hold (1 Dec).
	opts.lifetime = 600
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (BW and BW[effect]) then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- Place a handle at `cf` with opacity (0..1); law11Pass fades it inside live warnings after every element ran.
local function show(h, cf, opacity)
	if not h then
		return
	end
	if opacity <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - opacity)
end

-- ── Scheduler ────────────────────────────────────────────────────────────────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

local function rngFor(cast, salt)
	local seed = 0
	local s = tostring(cast.id)
	for i = 1, #s do
		seed = (seed * 31 + string.byte(s, i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Palette helpers ──────────────────────────────────────────────────────────────────────────────
-- Pane fill: the deep sea-glass lifted toward the saturated blue so the dark reads as glass, never black.
local function fillColor(cast)
	return cast.palette.dark:Lerp(cast.palette.saturated, 0.32)
end

local function edgeColor(cast)
	return cast.palette.accent
end

-- A hard-light pane: a dark sea-glass GlassPane with an ivory rim (inverted hull) and, when `frame`, an ivory Neon pane
-- 6% larger just behind it so the edge reads as a lit frame from any side. Returns { body, frame }.
local function newPane(cast, w, h, frame, thick, crest)
	local body = acquire(cast, "GlassPane", {
		material = PLASTIC,
		color = fillColor(cast),
		transparency = 0.12,
		outline = true,
		outlineColor = edgeColor(cast),
		size = Vector3.new(w, h, thick or 0.9),
	})
	local fr = nil
	if frame then
		fr = acquire(cast, "GlassPane", { material = NEON, color = edgeColor(cast), size = Vector3.new(w * 1.14, h * 1.07, (thick or 0.9) * 0.5) })
	end
	-- crest: a white-hot Neon bar along the top edge (the leading edge the brightest pixels belong on)
	-- (soft-hero retrofit G05: a Neon BeamCylinder laid along the edge; the old block only when the pool is out)
	local cr = nil
	if crest then
		cr = acquire(cast, "BeamCylinder", { material = NEON, color = cast.palette.core })
		if not cr then
			cr = ownPart(cast, "block")
			if cr then
				cr.Material = NEON
				cr.Color = cast.palette.core
			end
		end
	end
	return { body = body, frame = fr, crest = cr, w = w, h = h, thick = thick or 0.9 }
end

-- Pose a pane at `base` (bottom edge centre) facing `normal`, sized w x h, opacity `o`. The frame sits 0.3 further
-- along `normal` (local -Z), so from the follow camera behind the caster it shows only as the ivory rim round the pane.
local function posePane(p, base, normal, w, h, o, tilt)
	local cf = facing(base, normal) * (tilt or CFrame.identity)
	if p.body then
		if w ~= p.w or h ~= p.h then
			p.body:SetSize(Vector3.new(math.max(0.2, w), math.max(0.2, h), p.thick))
			if p.frame then
				p.frame:SetSize(Vector3.new(math.max(0.2, w) * 1.14, math.max(0.2, h) * 1.07, p.thick * 0.5))
			end
			p.w, p.h = w, h
		end
		show(p.body, cf, o * 0.88)
	end
	if p.frame then
		show(p.frame, cf * CFrame.new(0, -h * 0.035, -0.3), o)
	end
	if p.crest and typeof(p.crest) ~= "Instance" then
		-- the same bar box, the cylinder's Y laid along the pane's width, its height a third taller (BeamCylinder rule)
		local size = Vector3.new(0.75 * 1.33, math.max(0.2, w) * 1.08, p.thick + 0.5)
		local centre = cf * CFrame.new(0, h, 0) * CFrame.Angles(0, 0, -math.pi / 2)
		if o > 0.01 then
			p.crest:SetSize(size)
		end
		show(p.crest, centre * CFrame.new(MeshKit.PivotLocal("BeamCylinder", size)), o)
	elseif p.crest then
		if o <= 0.01 then
			p.crest.CFrame = PARK
		else
			p.crest.Size = Vector3.new(math.max(0.2, w) * 1.08, 0.75, p.thick + 0.5)
			p.crest.CFrame = cf * CFrame.new(0, h, 0)
			p.crest.Transparency = 1 - o
		end
	end
end

local function parkPane(p)
	if p.crest and typeof(p.crest) ~= "Instance" then
		p.crest:PivotTo(PARK)
	elseif p.crest then
		p.crest.CFrame = PARK
	end
	if p.body then
		p.body:PivotTo(PARK)
	end
	if p.frame then
		p.frame:PivotTo(PARK)
	end
end

-- R's containment cage (lead review 30 Nov: the frame is the hero, never a translucent shell): seven thick ivory Neon
-- straps (three latitude rings and four great circles through the poles) round a hex-panel fill of dark sea-glass at
-- about 50%, so the lifted pack reads through the gaps; the dark value layer is the fill plus a ground shadow.
local CAGE_LATS = { { 0, 1 }, { 0.643, 0.766 }, { -0.643, 0.766 } } -- sin / cos of 0 and +-40 degrees

local function newCage(cast)
	local pal = cast.palette
	local fill = acquire(cast, "SphereHex", { material = PLASTIC, color = pal.dark:Lerp(pal.saturated, 0.25), transparency = 0.5, size = Vector3.one * 4 })
	local bars = {}
	for i = 1, 7 do
		bars[i] = acquire(cast, "RingTorus", { material = NEON, color = edgeColor(cast), size = Vector3.new(4, 1.1, 4) })
	end
	return { fill = fill, bars = bars }
end

-- Pose the cage at `centre`, radius r, opacity o; `squash` flattens it vertically, `spin` turns the straps.
local function poseCage(cage, centre, r, o, squash, spin)
	squash = squash or 1
	if cage.fill then
		cage.fill:SetSize(Vector3.new(2 * r * 0.97, 2 * r * 0.97 * squash, 2 * r * 0.97))
		show(cage.fill, CFrame.new(centre) * CFrame.Angles(0, spin, 0), o * 0.5)
	end
	for i, bar in cage.bars do
		if bar then
			if i <= 3 then
				local lat = CAGE_LATS[i]
				local rr = r * lat[2]
				bar:SetSize(Vector3.new(2 * rr, 1.1, 2 * rr))
				show(bar, CFrame.new(centre + UP * (r * squash * lat[1])) * CFrame.Angles(0, spin, 0), o)
			else
				local yaw = (i - 4) * math.pi / 4 + spin
				bar:SetSize(Vector3.new(2 * r, 1.1, 2 * r * squash))
				show(bar, CFrame.new(centre) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.pi / 2, 0, 0), o)
			end
		end
	end
end

local function parkCage(cage)
	if cage.fill then
		cage.fill:PivotTo(PARK)
	end
	for _, bar in cage.bars do
		if bar then
			bar:PivotTo(PARK)
		end
	end
end

-- A flying shard of a shattered pane: from `p` with velocity `v`, gravity, spin; fades over its life.
local function shard(cast, p, v, t0, life, len, color)
	local h = acquire(cast, "Shard", { material = NEON, color = color or edgeColor(cast), size = Vector3.new(0.13849, 1, 0.16238) * (len or 3) })
	if not h then
		return
	end
	local rnd = rngFor(cast, math.floor(p.X * 7 + p.Z * 13) % 997)
	local spin = Vector3.new(rnd:NextNumber(-9, 9), rnd:NextNumber(-9, 9), rnd:NextNumber(-9, 9))
	local floorY = cast.floorY
	element(cast, function(t)
		if t < t0 then
			h:PivotTo(PARK)
			return true
		end
		local a = t - t0
		local pos = p + v * a - UP * (60 * a * a * 0.5)
		if pos.Y < floorY + 0.3 then
			pos = Vector3.new(pos.X, floorY + 0.3, pos.Z)
		end
		local cf = CFrame.new(pos) * CFrame.Angles(spin.X * a, spin.Y * a, spin.Z * a)
		local o = 1 - ramp(a, life * 0.55, life)
		show(h, cf, o)
		if a >= life then
			h:PivotTo(PARK)
			return false
		end
		return true
	end)
end

-- ── Rig: performance channels -> BreakwaterRig bones (one map; a rebuilt rig is a map edit) ──────────
local CHANNEL_MAP = {
	spine = { { "Body", 1 } },
	neck = { { "Neck", 1 } },
	head = { { "Head", 1 } },
	jaw = { { "Jaw", 1 } },
	foreL = { { "FrontL", 1 } },
	foreLowerL = { { "FrontLowerL", 1 } },
	flipperL = { { "FrontFlipperL", 1 } },
	foreR = { { "FrontR", 1 } },
	foreLowerR = { { "FrontLowerR", 1 } },
	flipperR = { { "FrontFlipperR", 1 } },
	hindL = { { "HindL", 1 } },
	hindLowerL = { { "HindLowerL", 1 } },
	hindFlipL = { { "HindFlipperL", 1 } },
	hindR = { { "HindR", 1 } },
	hindLowerR = { { "HindLowerR", 1 } },
	hindFlipR = { { "HindFlipperR", 1 } },
	tail = { { "TailBase", 1 } },
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones with the same model-pivot basis PetController's setBone uses, so the deltas (model space, nose along -Z, right
-- +X) compose onto whatever BodyPlanPose wrote this frame.
local function buildRig(model)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local driven = {}
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, bones = bones, scale = model:GetScale(), touched = {} }
	for channel, targets in CHANNEL_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	return rig
end

local function applyPose(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local l = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * l
			else
				entry.bone.Transform = l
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

local rigCache = setmetatable({}, { __mode = "k" })
local function liveRig(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local rig = buildRig(model)
	rigCache[model] = rig or false
	return rig
end

local function companion(userId, species)
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if not companions then
		return nil
	end
	for _, model in companions:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == species then
			return model
		end
	end
	return nil
end

-- ── Performances (model-space deltas per channel; +X pitch lifts the nose and swings a flipper forward; a left limb
-- spreads outward with -Z roll, a right limb with +Z) ──────────────────────────────────────────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

-- Both fore flippers: pitch (forward/up), spread (outward roll), elbow and flipper flex.
local function fores(out, pitch, spread, lower, flip, sideL, sideR)
	addTo(out, "foreL", A(pitch * (sideL or 1), 0, -spread * (sideL or 1)))
	addTo(out, "foreR", A(pitch * (sideR or 1), 0, spread * (sideR or 1)))
	addTo(out, "foreLowerL", A(lower * (sideL or 1)))
	addTo(out, "foreLowerR", A(lower * (sideR or 1)))
	addTo(out, "flipperL", A(flip * (sideL or 1)))
	addTo(out, "flipperR", A(flip * (sideR or 1)))
end

local Perform = {}

-- M1 Tusk brace: rear back (chest up, head high), then drive the tusks forward and down with the neck while one fore
-- flipper slaps forward (beat 1 left, beat 2 right); the finisher rears higher and slams both flippers and the chest down.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA)
	local strike = ramp(t, rA - 0.04, cA + 0.06)
	local recover = ramp(t, cA + 0.14, tU)
	local a = load * (1 - strike)
	local s = strike * (1 - recover)
	if beat == 1 or beat == 2 then
		local yaw = if beat == 1 then -1 else 1
		local L = if beat == 1 then 1 else 0.25
		local R = if beat == 1 then 0.25 else 1
		addTo(out, "spine", T(0, 0.35 * a, 0.25 * a - 0.5 * s) * A(9 * a - 6 * s, 8 * yaw * (a + s), 0))
		addTo(out, "neck", A(16 * a - 24 * s, 6 * yaw * s, 0))
		addTo(out, "head", A(10 * a - 16 * s))
		addTo(out, "jaw", A(-10 * a - 16 * s))
		addTo(out, "foreL", A(24 * a * L - 30 * s * L, 0, -6 * a * L))
		addTo(out, "foreR", A(24 * a * R - 30 * s * R, 0, 6 * a * R))
		addTo(out, "foreLowerL", A(-16 * a * L + 10 * s * L))
		addTo(out, "foreLowerR", A(-16 * a * R + 10 * s * R))
		addTo(out, "flipperL", A(-12 * a * L + 18 * s * L))
		addTo(out, "flipperR", A(-12 * a * R + 18 * s * R))
		addTo(out, "tail", A(6 * a))
	else
		addTo(out, "spine", T(0, 0.9 * a - 0.35 * s, 0.4 * a - 0.8 * s) * A(18 * a - 10 * s))
		addTo(out, "neck", A(22 * a - 30 * s))
		addTo(out, "head", A(12 * a - 18 * s))
		addTo(out, "jaw", A(-14 * a - 24 * s))
		fores(out, 40 * a - 34 * s, 14 * a + 10 * s, -22 * a + 12 * s, -14 * a + 22 * s)
		addTo(out, "hindL", A(-10 * a))
		addTo(out, "hindR", A(-10 * a))
		addTo(out, "tail", A(12 * a - 6 * s))
	end
end

-- E Bubble burst: rises tall with both flippers cradling the bubble at the chest (wind-up tremble), flings them wide and
-- throws the head back with a roar as it swells, then settles.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local rise = ramp(t, wA, rA)
	local fling = ramp(t, rA - 0.03, cA + 0.12)
	local settle = ramp(t, cA + 0.7, tU)
	local cradle = rise * (1 - fling)
	local wide = fling * (1 - settle)
	local tremble = math.sin(t * 46) * 1.6 * cradle
	addTo(out, "spine", T(0, 1.3 * rise * (1 - settle) + 0.3 * wide, 0.2 * rise) * A(16 * rise * (1 - settle) + tremble, 0, 0))
	addTo(out, "neck", A(16 * cradle + 26 * wide))
	addTo(out, "head", A(8 * cradle + 18 * wide))
	addTo(out, "jaw", A(-6 * cradle - 30 * wide))
	-- cradle: flippers forward and inward; wide: flung up and outward.
	fores(out, 34 * cradle + 30 * wide, -18 * cradle + 46 * wide, 22 * cradle - 10 * wide, 10 * cradle - 20 * wide)
	addTo(out, "hindL", A(-8 * rise * (1 - settle)))
	addTo(out, "hindR", A(-8 * rise * (1 - settle)))
	addTo(out, "tail", A(10 * rise * (1 - settle)))
end

-- F Battering pane: rears onto the hind flippers with both fore flippers raised high, then chops them down with each of
-- the three hammers (far, middle, near), the head nodding down on each.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, tU = k.windupAt, k.releaseAt, k.tailUntil
	local rear = ramp(t, wA, rA) * (1 - ramp(t, tU - 0.45, tU))
	local chop = 0
	for _, part in cast.parts do
		local pa = part.at
		chop = math.max(chop, ramp(t, pa - 0.1, pa) * (1 - ramp(t, pa + 0.04, pa + 0.18)))
	end
	addTo(out, "spine", T(0, 1.6 * rear - 0.6 * chop, 0.5 * rear) * A(22 * rear - 12 * chop))
	addTo(out, "neck", A(14 * rear - 22 * chop))
	addTo(out, "head", A(6 * rear - 14 * chop))
	addTo(out, "jaw", A(-14 * chop))
	fores(out, 70 * rear - 62 * chop, 10 * rear, -26 * rear + 14 * chop, 10 * chop)
	addTo(out, "hindL", A(-12 * rear))
	addTo(out, "hindR", A(-12 * rear))
	addTo(out, "hindFlipL", A(14 * rear))
	addTo(out, "hindFlipR", A(14 * rear))
	addTo(out, "tail", A(14 * rear))
end

-- R Containment: crouches and draws both flippers in (closing the sphere at contact), sweeps head and flippers up as the
-- sphere lifts, clenches on the squeeze and throws them down for the drop.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local crouch = ramp(t, wA, rA) * (1 - ramp(t, cA - 0.02, cA + 0.2))
	local close = ramp(t, rA - 0.05, cA) * (1 - ramp(t, cA + 0.05, cA + 0.3))
	local lift = ramp(t, cA, cA + 0.42) * (1 - ramp(t, cA + 0.62, cA + 0.85))
	local clench = ramp(t, cA + 0.42, cA + 0.6) * (1 - ramp(t, cA + 0.66, cA + 0.8))
	local drop = ramp(t, cA + 0.66, cA + 0.85) * (1 - ramp(t, tU - 0.4, tU))
	addTo(out, "spine", T(0, -0.5 * crouch + 0.8 * lift - 0.4 * drop, 0) * A(-6 * crouch + 14 * lift - 8 * drop))
	addTo(out, "neck", A(-12 * crouch + 26 * lift - 18 * drop))
	addTo(out, "head", A(-6 * crouch + 18 * lift - 10 * drop))
	addTo(out, "jaw", A(-18 * lift - 10 * clench))
	fores(out, 10 * crouch + 18 * close + 50 * lift - 30 * drop, 24 * crouch - 34 * close + 10 * lift, 18 * close + 20 * clench, -20 * clench + 14 * drop)
	addTo(out, "hindL", A(8 * crouch))
	addTo(out, "hindR", A(8 * crouch))
	addTo(out, "tail", A(8 * lift))
end

-- Q Pressure dome: a huge rear-up and inhale (jaw wide, flippers spread) while the dome closes; a crushing chest slam at
-- release; flippers press outward and the body strains (tremble) while the inner dome grows; the head is thrown up with
-- a roar at the shatter; then it settles.
function Perform.Q(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local shatterAt = (cast.parts[4] and cast.parts[4].at) or (cA + 2.3)
	local rear = ramp(t, wA, rA - 0.05) * (1 - ramp(t, rA - 0.05, cA + 0.05))
	local slam = ramp(t, rA - 0.05, cA + 0.05) * (1 - ramp(t, cA + 0.2, cA + 0.5))
	local press = ramp(t, cA + 0.2, cA + 0.5) * (1 - ramp(t, shatterAt - 0.05, shatterAt + 0.1))
	local roar = ramp(t, shatterAt - 0.05, shatterAt + 0.1) * (1 - ramp(t, tU - 0.7, tU))
	local strain = math.sin(t * 38) * 1.4 * press
	addTo(out, "spine", T(0, 2.2 * rear - 0.7 * slam - 0.2 * press + 0.6 * roar, 0.5 * rear) * A(26 * rear - 10 * slam + strain + 10 * roar))
	addTo(out, "neck", A(26 * rear - 26 * slam - 8 * press + 30 * roar))
	addTo(out, "head", A(16 * rear - 14 * slam - 4 * press + 20 * roar))
	addTo(out, "jaw", A(-28 * rear - 12 * slam - 8 * press - 34 * roar))
	fores(out, 26 * rear - 20 * slam + 12 * press + 24 * roar, 36 * rear + 10 * slam + 54 * press + 30 * roar, -10 * rear + 16 * slam, -16 * press)
	addTo(out, "hindL", A(-12 * rear + 6 * press))
	addTo(out, "hindR", A(-12 * rear + 6 * press))
	addTo(out, "tail", A(12 * rear + 8 * roar))
end

-- ── Hand-side focus (manual casts: the avatar's RightHand; pet casts: CastOrigin) ───────────────────
-- A small hex pane hovers at the socket through the wind-up, flaring white at release.
local function focusPane(cast, t0, t1, size)
	local p = newPane(cast, size * 0.85, size, true, 0.3)
	element(cast, function(t)
		if t < t0 then
			parkPane(p)
			return true
		end
		local grow = outBack(lin(t, t0, t0 + 0.12))
		local gone = ramp(t, t1, t1 + 0.08)
		local socket = cast.socket()
		local face = cast.facing
		local s = size * grow * (1 + 0.5 * gone)
		posePane(p, socket - UP * (s * 0.5) + face * 0.8, face, s * 0.85, s, (1 - gone) * cast.cone(socket, s), CFrame.Angles(0, 0, rad(30 * math.sin(t * 9))))
		if t >= t1 + 0.08 then
			parkPane(p)
			return false
		end
		return true
	end)
	at(cast, t1, function()
		burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = size * 2.4, color = { emissive = cast.palette.saturated, dark = cast.palette.dark } })
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

-- M1: a folding screen of n panes on the fan arc rides the sweep front and shatters at its end. The finisher's centre
-- pane stops at `stopAt` studs and stands until the hook pane takes over.
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local reduced = cast.reduced
	local beat = cast.beat or 1
	local finisher = cast.finisher or beat == 3
	local part = cast.parts[1] or {}
	local c = part.at or k.contactAt
	local sd = (part.sweep and part.sweep.duration) or 0.16
	local radius = fp.radius or 27
	local angle = rad(fp.angle or 140)
	local dir = unitFlat(fp.direction or cast.facing)
	local origin = floorAt(cast, fp.origin or cast.casterFloor)
	local n = if finisher then (if reduced then 5 else 7) else (if reduced then 3 else 5)
	local height = if finisher then 14 else 12
	local stopAt = 8
	local middle = (n + 1) / 2
	local seg = angle / n
	local rnd = rngFor(cast, 5)
	focusPane(cast, k.windupAt, k.releaseAt, if finisher then 3.4 else 2.6)
	local items = {}
	for i = 1, n do
		local a = -angle / 2 + seg * (i - 0.5)
		local d = (dir * math.cos(a) + right(dir) * math.sin(a)).Unit
		local framed = (i == middle) or not reduced
		table.insert(items, { d = d, pane = newPane(cast, 1, height, framed, nil, true), stays = finisher and i == middle, shattered = false, jitter = rnd:NextNumber(-0.04, 0.04) })
	end
	cast.screenPane = nil
	local shatterAt = c + sd
	element(cast, function(t)
		if t < k.releaseAt then
			for _, it in items do
				parkPane(it.pane)
			end
			return true
		end
		local front = 3 + (radius - 3) * lin(t, c, c + sd) -- the server front: radius x progress
		local rise = outBack(lin(t, k.releaseAt, k.releaseAt + 0.09))
		local alive = false
		for _, it in items do
			if it.stays then
				if cast.handedOver then
					parkPane(it.pane)
				else
					local r = math.min(front, stopAt)
					local base = origin + it.d * (r * math.cos(seg / 2))
					local w = 2 * r * math.sin(seg / 2) * 0.94
					local settle = ramp(t, c + sd, c + sd + 0.12)
					w = w + (14 - w) * settle -- it widens into the barrier as the others shatter
					posePane(it.pane, base, it.d, w, height * rise, cast.cone(base + UP * height * 0.5, w * 0.5))
					alive = true
				end
			elseif t < shatterAt + it.jitter then
				local r = front
				local base = origin + it.d * (r * math.cos(seg / 2))
				local w = 2 * r * math.sin(seg / 2) * 0.94
				posePane(it.pane, base, it.d, w, height * rise, cast.cone(base + UP * height * 0.5, w * 0.5))
				alive = true
			elseif not it.shattered then
				it.shattered = true
				parkPane(it.pane)
				local r = radius * 0.96
				local mid = origin + it.d * r + UP * (height * 0.5)
				if not reduced or it == items[1] or it == items[#items] then
					burst(cast, LIB, "PaneShatter", { at = mid, size = math.max(10, 2 * r * math.sin(seg / 2)) * 1.4, color = { emissive = pal.saturated, dark = pal.dark } })
				end
				for s = 1, (if reduced then 1 else 2) do
					local v = it.d * rnd:NextNumber(14, 24) + UP * rnd:NextNumber(8, 16) + right(it.d) * rnd:NextNumber(-6, 6)
					shard(cast, mid + UP * rnd:NextNumber(-3, 3), v, t, 0.5, rnd:NextNumber(2.2, 3.6), if s == 1 then edgeColor(cast) else pal.saturated)
				end
			end
		end
		return alive or t < shatterAt + 0.1
	end)
	-- The leading edge: a white-hot floor line under the screen (thin Neon arc segments), brightest at the front.
	local lines = {}
	for i = 1, n do
		local part_ = ownPart(cast, "block")
		if part_ then
			part_.Material = NEON
			part_.Color = pal.core
			table.insert(lines, { p = part_, d = items[i].d })
		end
	end
	element(cast, function(t)
		local live = t >= c - 0.01 and t < shatterAt + 0.06
		local front = 3 + (radius - 3) * lin(t, c, c + sd)
		for _, l in lines do
			if live then
				local base = origin + l.d * (front * math.cos(seg / 2)) + UP * 0.12
				local w = 2 * front * math.sin(seg / 2)
				l.p.Size = Vector3.new(w, 0.22, 0.6)
				l.p.CFrame = facing(base, l.d)
				l.p.Transparency = 0.05
			else
				l.p.CFrame = PARK
			end
		end
		return t < shatterAt + 0.1
	end)
	at(cast, shatterAt, function()
		if finisher then
			burst(cast, "Impact", "ShockRingGround", { at = origin, size = radius * 1.6, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "DustSkirt", { at = origin + dir * radius * 0.8, size = radius * 0.9, flat = true, color = { emissive = pal.dark, dark = pal.dark } })
	end)
	if finisher then
		cast.pendingPaneAt = origin + dir * stopAt
	end
end

-- E: the bubble forms at the chest through the wind-up and expands with the server front (radius 22 x progress) as an
-- OBJECT the follow camera stays outside of (lead review 30 Nov): a band of dark sea-glass hex panes with ivory frames and
-- white-hot crests, floor to 16 studs, its camera-side arc culled so the walrus, the avatar and the pushed enemies read
-- inside it; a bright ivory rim ring on the floor at the front; above the band an ivory line cap: a DomeHex half whose
-- axis points away from the camera, centred 6 above the floor (top 28), so its open rim never crosses the camera.
-- It holds, then pops into panes and a ring of panes rising from the floor.
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local reduced = cast.reduced
	local part = cast.parts[1] or {}
	local c = part.at or k.contactAt
	local sd = (part.sweep and part.sweep.duration) or 0.35
	local R = fp.radius or 22
	local centre = floorAt(cast, fp.origin or cast.casterFloor)
	local popAt = c + sd + 0.25
	local BAND, TOP = 16, 28
	local N = if reduced then 10 else 16
	local seg = 2 * math.pi / N
	local band = {}
	for i = 1, N do
		table.insert(band, { a = (i - 0.5) * seg, pane = newPane(cast, 4, BAND, not reduced, 0.8, true) })
	end
	local cap = acquire(cast, "DomeHex", { material = NEON, color = edgeColor(cast), transparency = 0.8, size = Vector3.new(4, 2, 4) })
	-- the dark value layer: a deep sea-glass print on the floor inside the bubble, growing with it
	local print_ = ownPart(cast, "disc")
	if print_ then
		print_.Material = PLASTIC
		print_.Color = pal.dark
	end
	local seed = acquire(cast, "SphereHex", { material = NEON, color = pal.saturated, transparency = 0.2, size = Vector3.one * 2 })
	local ring = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(4, 0.6, 4) })
	focusPane(cast, k.windupAt, k.releaseAt, 2.8)
	local function parkAll()
		for _, b in band do
			parkPane(b.pane)
		end
		for _, h in { cap, ring } do
			if h then
				h:PivotTo(PARK)
			end
		end
		if print_ then
			print_.CFrame = PARK
		end
	end
	element(cast, function(t)
		local chest = cast.chest()
		if t < k.releaseAt then
			-- wind-up: the seed bubble trembles and swells at the chest
			local g = lin(t, k.windupAt, k.releaseAt)
			local r = 0.8 + 2.4 * g + 0.18 * math.sin(t * 40) * g
			if seed then
				seed:SetSize(Vector3.one * (2 * r))
				show(seed, CFrame.new(chest) * CFrame.Angles(0, t * 2, 0), 0.55 + 0.4 * g)
			end
			parkAll()
			return true
		end
		if t >= popAt then
			if seed then
				seed:PivotTo(PARK)
			end
			parkAll()
			return false
		end
		local prog = lin(t, c, c + sd)
		local r = if t < c then 3.4 + 0.6 * lin(t, k.releaseAt, c) else math.max(3.4, R * prog)
		local wob = 1 + 0.02 * math.sin((t - c - sd) * 30) * ramp(t, c + sd, c + sd + 0.05)
		r *= wob
		-- the seed rides the chest until the band outgrows it
		if seed then
			if r < 7 then
				seed:SetSize(Vector3.one * (2 * math.min(r, 4)))
				show(seed, CFrame.new(chest), 0.9)
			else
				seed:PivotTo(PARK)
			end
		end
		local camPos = cast.camPos()
		local toCam = unitFlat(camPos - centre, -cast.facing)
		local o = 1 - 0.35 * ramp(t, popAt - 0.05, popAt)
		local h = BAND * clamp(r / 12, 0.3, 1)
		local w = 2 * r * math.sin(seg / 2) * 1.04
		for _, b in band do
			local d = Vector3.new(math.cos(b.a), 0, math.sin(b.a))
			-- cull the camera-side arc (gone inside 75 degrees of the camera, back by 100): the front half stays
			local cull = 1 - ramp(d:Dot(toCam), -0.17, 0.26)
			local base = centre + d * (r * math.cos(seg / 2))
			if cull <= 0.01 then
				parkPane(b.pane)
			else
				posePane(b.pane, base, d, w, h, cull * o * cast.cone(base + UP * h * 0.5, w * 0.5))
			end
		end
		-- the cap: ivory lines on the camera-far half of the sphere (centre easing from the chest to 6 up: top 28)
		if cap then
			local cy = chest.Y - centre.Y
			local hc = cy + ((TOP - R) - cy) * prog
			cap:SetSize(Vector3.new(2 * r, r * 0.9555, 2 * r))
			-- lines only; thinner as the bubble nears full size, when its rim sweeps past the screen edges
			show(cap, axisFrame(centre + UP * hc, -toCam), 0.28 * o * (1 - 0.7 * ramp(r, 13, R)))
		end
		-- the floor layers stop short of the camera: a ring or print sliding under the lens sheets the lower screen
		local camFlat = flat(camPos - centre).Magnitude
		local near = 1 - ramp(r, camFlat - 9, camFlat - 3)
		if print_ then
			local pr = math.min(r * 0.95, camFlat - 4)
			print_.Size = Vector3.new(0.12, 2 * pr, 2 * pr)
			print_.CFrame = CFrame.new(centre + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
			print_.Transparency = 0.35 + 0.4 * ramp(t, popAt - 0.08, popAt)
		end
		-- the bright leading edge where the bubble meets the floor
		if ring then
			ring:SetSize(Vector3.new(2 * r, 0.9, 2 * r))
			show(ring, CFrame.new(centre + UP * 0.25), 0.95 * math.max(near, 0.15))
		end
		return true
	end)
	-- light bending on the far wall while it holds
	at(cast, c + sd * 0.7, function()
		if reduced then
			return
		end
		local d = unitFlat(centre - cast.camPos(), cast.facing)
		for i, ang in { -38, 0, 38 } do
			local dd = turnY(d, ang)
			burst(cast, LIB, "ForceRipple", { at = centre + dd * (R * 0.9) + UP * (9 + 4 * (i % 2)), size = 16, color = { emissive = pal.saturated, dark = pal.dark }, loopFor = 0.45 })
		end
	end)
	at(cast, popAt, function()
		local d = unitFlat(centre - cast.camPos(), cast.facing)
		burst(cast, LIB, "PaneShatter", { at = centre + d * (R * 0.35) + UP * 2, size = R * 2.6, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Energy", "RingPulse", { at = centre + UP * 6, size = R * 2.1, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = R * 2.1, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = centre, size = R * 1.9, flat = true, color = { emissive = pal.dark, dark = pal.dark } })
		local rnd = rngFor(cast, 11)
		for i = 1, (if reduced then 4 else 10) do
			local a = rad(rnd:NextNumber(-80, 80))
			local dd = (d * math.cos(a) + right(d) * math.sin(a)).Unit
			local p = centre + dd * (R * rnd:NextNumber(0.75, 0.95)) + UP * rnd:NextNumber(4, 20)
			shard(cast, p, dd * rnd:NextNumber(4, 10) + UP * rnd:NextNumber(4, 12), popAt, rnd:NextNumber(0.7, 1.0), rnd:NextNumber(3, 6), if i % 2 == 0 then pal.saturated else edgeColor(cast))
		end
	end)
	-- Tier 2 second set piece: the pop leaves a ring of hex panes standing round the edge, rising then sinking.
	local count = if reduced then 6 else 12
	local ringPanes = {}
	for i = 1, count do
		table.insert(ringPanes, { a = (i - 0.5) / count * math.pi * 2, pane = newPane(cast, 8, 7, false, 0.6) })
	end
	element(cast, function(t)
		if t < popAt then
			for _, rp in ringPanes do
				parkPane(rp.pane)
			end
			return true
		end
		local up = outBack(lin(t, popAt, popAt + 0.14))
		local down = ramp(t, k.tailUntil - 0.45, k.tailUntil)
		for _, rp in ringPanes do
			local d = Vector3.new(math.cos(rp.a), 0, math.sin(rp.a))
			local base = centre + d * (R * 0.93) - UP * (7 * (1 - up) + 7 * down)
			posePane(rp.pane, base, d, 8, 7, (1 - 0.6 * down) * cast.cone(base + UP * 3.5, 4))
		end
		return t < k.tailUntil
	end)
end

-- F: the slab hangs over the far pad, slams, rebounds and glides to the middle and near pads, then shatters.
function M.F(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local reduced = cast.reduced
	local dir = unitFlat(fp.direction or cast.facing)
	local pads = {}
	for i, part in cast.parts do
		local placed = fp.parts and fp.parts[i]
		local o = (placed and placed.origin) or (cast.casterFloor + dir * (76 - 28 * (i - 1)))
		table.insert(pads, { at = part.at, p = floorAt(cast, o), radius = (placed and placed.radius) or 14.4 })
	end
	table.sort(pads, function(a, b)
		return a.at < b.at
	end)
	if #pads == 0 then
		return
	end
	local W, L, TH = 20, 24, 4
	local HANG = 16
	local slab = acquire(cast, "GlassPane", { material = PLASTIC, color = fillColor(cast), transparency = 0.08, outline = true, outlineColor = edgeColor(cast), size = Vector3.new(W, L, TH) })
	-- the neon face plate: a Neon GlassPane in the slab's own frame (soft-hero retrofit G05); the old block without the pool
	local facePane = acquire(cast, "GlassPane", { material = NEON, color = pal.core, size = Vector3.new(W - 1.2, L - 1.2, 0.35) })
	local face = nil
	if not facePane then
		face = ownPart(cast, "block")
		if face then
			face.Material = NEON
			face.Color = pal.core
			face.Size = Vector3.new(W - 1.2, 0.35, L - 1.2)
		end
	end
	-- the ivory rim: a Neon pane 6% larger at mid thickness, seen round the dark slab from above and below
	local top = acquire(cast, "GlassPane", { material = NEON, color = edgeColor(cast), size = Vector3.new(W * 1.06, L * 1.06, TH * 0.4) })
	local shadow = ownPart(cast, "disc")
	if shadow then
		shadow.Material = PLASTIC
		shadow.Color = pal.dark
		shadow.Size = Vector3.new(0.2, 26, 26)
	end
	focusPane(cast, k.windupAt, k.releaseAt, 3)
	local lastAt = pads[#pads].at
	local endAt = lastAt + 0.16
	-- slab centre height over the floor and its pad position at time t
	local function state(t)
		local first = pads[1]
		if t < first.at then
			local drop = lin(t, first.at - 0.11, first.at)
			return first.p, HANG * (1 - drop * drop), lin(t, k.windupAt, k.windupAt + 0.2)
		end
		for i = 1, #pads do
			local pd = pads[i]
			local nx = pads[i + 1]
			if not nx or t < nx.at then
				if not nx then
					local rb = lin(t, pd.at, pd.at + 0.1)
					return pd.p, 2.5 * math.sin(math.pi * rb), 1
				end
				local up = outQuad(lin(t, pd.at, pd.at + 0.1))
				local glide = smooth(lin(t, pd.at + 0.03, nx.at - 0.08))
				local drop = lin(t, nx.at - 0.08, nx.at)
				local h = (HANG * 0.7) * up * (1 - drop * drop)
				return pd.p:Lerp(nx.p, glide), h, 1
			end
		end
		return pads[#pads].p, 0, 1
	end
	element(cast, function(t)
		if t < k.windupAt or t >= endAt then
			if slab then
				slab:PivotTo(PARK)
			end
			if top then
				top:PivotTo(PARK)
			end
			if face then
				face.CFrame = PARK
			end
			if facePane then
				facePane:PivotTo(PARK)
			end
			if shadow then
				shadow.CFrame = PARK
			end
			return t < endAt
		end
		local pos, h, appear = state(t)
		local base = pos + UP * (h + TH * 0.5)
		local o = appear * cast.cone(base, 8)
		-- GlassPane pivot is its bottom edge centre; its plane (X, Y) lies flat with Y along the lane and Z vertical.
		local cf = CFrame.fromMatrix(base - dir * (L / 2), right(dir), dir, right(dir):Cross(dir))
		if slab then
			show(slab, cf, 0.92 * o)
		end
		if top then
			show(top, cf * CFrame.new(0, -L * 0.03, 0), 0.95 * o)
		end
		local hot = 0
		for _, pd in pads do
			hot = math.max(hot, 1 - lin(t, pd.at, pd.at + 0.14))
			if t < pd.at - 0.12 then
				hot = math.max(hot, 0)
			end
		end
		if facePane then
			local fb = pos + UP * (h + 0.18) - dir * ((L - 1.2) / 2)
			facePane.Part.Color = pal.saturated:Lerp(pal.core, 0.4 + 0.6 * hot)
			show(facePane, CFrame.fromMatrix(fb, right(dir), dir, right(dir):Cross(dir)), (0.55 + 0.45 * hot) * o)
		end
		if face then
			face.CFrame = CFrame.lookAt(pos + UP * (h + 0.18), pos + UP * (h + 0.18) + dir)
			face.Color = pal.saturated:Lerp(pal.core, 0.4 + 0.6 * hot)
			face.Transparency = 1 - (0.55 + 0.45 * hot) * o
		end
		if shadow then
			local near = 1 - clamp(h / HANG, 0, 1)
			shadow.CFrame = CFrame.new(pos + UP * 0.08) * CFrame.Angles(0, 0, math.pi / 2)
			shadow.Size = Vector3.new(0.15, 18 + 6 * near, 18 + 6 * near)
			shadow.Transparency = 1 - (0.25 + 0.4 * near) * appear
		end
		return true
	end)
	-- each hammer splashes a ring of force panes up round the pad (one set of panes, re-posed at each hammer)
	local splash = {}
	local splashN = if reduced then 6 else 10
	for i = 1, splashN do
		table.insert(splash, { a = (i - 0.5) / splashN * math.pi * 2, pane = newPane(cast, 8, 13, true, 0.6, true) })
	end
	-- a deep sea-glass print under each hammer (the dark value layer), one per pad, lingering into the tail
	local prints = {}
	for _, pd in pads do
		local part_ = ownPart(cast, "disc")
		if part_ then
			part_.Material = PLASTIC
			part_.Color = pal.dark
			table.insert(prints, { p = part_, pd = pd })
		end
	end
	element(cast, function(t)
		for _, pr in prints do
			local pd = pr.pd
			if t < pd.at then
				pr.p.CFrame = PARK
			else
				local grow = outQuad(lin(t, pd.at, pd.at + 0.12))
				local fade = ramp(t, k.tailUntil - 0.35, k.tailUntil)
				local r = pd.radius * (0.6 + 0.35 * grow)
				pr.p.Size = Vector3.new(0.12, 2 * r, 2 * r)
				pr.p.CFrame = CFrame.new(pd.p + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
				pr.p.Transparency = 0.3 + 0.7 * fade
			end
		end
		return t < k.tailUntil
	end)
	element(cast, function(t)
		local pd = nil
		for _, q in pads do
			if t >= q.at then
				pd = q
			end
		end
		if not pd or t >= pd.at + 0.4 then
			for _, sp in splash do
				parkPane(sp.pane)
			end
			return t < lastAt + 0.4
		end
		local up = outBack(lin(t, pd.at, pd.at + 0.08))
		local down = ramp(t, pd.at + 0.16, pd.at + 0.4)
		for _, sp in splash do
			local d = Vector3.new(math.cos(sp.a), 0, math.sin(sp.a))
			local base = pd.p + d * (pd.radius * 0.8) - UP * (13 * (1 - up) + 13 * down)
			posePane(sp.pane, base, d, 8, 13, (1 - 0.5 * down) * cast.cone(base + UP * 6, 4), CFrame.Angles(rad(-12), 0, 0))
		end
		return true
	end)
	-- each hammer: white flash, ring, dark skirt and a crown of shards up to 13 studs
	local rnd = rngFor(cast, 23)
	for i, pd in pads do
		at(cast, pd.at, function()
			burst(cast, "Impact", "ImpactFlash", { at = pd.p + UP * 1.5, size = 16, color = { emissive = pal.core, dark = pal.dark } })
			burst(cast, "Impact", "ShockRingGround", { at = pd.p, size = pd.radius * 2, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
			if not reduced or i == #pads then
				burst(cast, "Impact", "DustSkirt", { at = pd.p, size = pd.radius * 1.8, flat = true, color = { emissive = pal.dark, dark = pal.dark } })
			end
			for s = 1, (if reduced then 3 else 7) do
				local a = rnd:NextNumber(0, math.pi * 2)
				local d = Vector3.new(math.cos(a), 0, math.sin(a))
				local p = pd.p + d * rnd:NextNumber(8, 11) + UP * 1
				-- apex v^2 / 2g with g = 60: 36-40 studs/s rises 11-13 studs
				shard(cast, p, d * rnd:NextNumber(3, 7) + UP * rnd:NextNumber(36, 40), pd.at, rnd:NextNumber(0.75, 0.9), rnd:NextNumber(4, 7), if s % 2 == 0 then pal.saturated else edgeColor(cast))
			end
		end)
	end
	at(cast, endAt, function()
		local last = pads[#pads]
		burst(cast, LIB, "PaneShatter", { at = last.p + UP * 3, size = 34, color = { emissive = pal.saturated, dark = pal.dark } })
		for s = 1, (if reduced then 3 else 6) do
			local a = rnd:NextNumber(0, math.pi * 2)
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			shard(cast, last.p + d * rnd:NextNumber(2, 9) + UP * 2, d * rnd:NextNumber(8, 14) + UP * rnd:NextNumber(6, 12), endAt, 0.7, rnd:NextNumber(4, 6.5), if s % 2 == 0 then pal.saturated else edgeColor(cast))
		end
	end)
end

-- R: hex panes gather round the target (radius 17), the cage (ivory straps over a 50% dark sea-glass hex fill) closes to
-- radius 15 at contact (centre 11 up), lifts 10, squeezes to 8 (flattening, the straps flaring white) and drops onto the
-- floor as the second part lands, then shatters. A deep sea-glass ground shadow is the dark layer under it throughout.
function M.R(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local reduced = cast.reduced
	local first = fp.parts and fp.parts[1] or fp
	local T0 = floorAt(cast, first.origin or (cast.casterFloor + cast.facing * 30))
	local c = (cast.parts[1] and cast.parts[1].at) or k.contactAt
	local landAt = (cast.parts[2] and cast.parts[2].at) or (c + 0.85)
	local cage = newCage(cast)
	local shadow = ownPart(cast, "disc")
	if shadow then
		shadow.Material = PLASTIC
		shadow.Color = pal.dark
	end
	local gather = {}
	local count = if reduced then 4 else 8
	for i = 1, count do
		table.insert(gather, { a = (i - 0.5) / count * math.pi * 2, pane = newPane(cast, 7, 9, not reduced, 0.6, true) })
	end
	focusPane(cast, k.windupAt, k.releaseAt, 2.8)
	element(cast, function(t)
		if t < k.windupAt or t >= c then
			for _, g in gather do
				parkPane(g.pane)
			end
			return t < c
		end
		local appear = outBack(lin(t, k.windupAt, k.windupAt + 0.2))
		local fly = lin(t, k.releaseAt, c)
		for i, g in gather do
			local a = g.a + 0.6 * lin(t, k.windupAt, c)
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			local r = 17 - 2 * fly
			local lift = 2 + 9 * fly + 1.2 * math.sin(t * 6 + i)
			local base = T0 + d * r + UP * lift
			posePane(g.pane, base, d, 7 * appear, 9 * appear, (1 - fly) * cast.cone(base + UP * 4, 4), CFrame.Angles(rad(-25 * fly), 0, 0))
		end
		return true
	end)
	element(cast, function(t)
		if t < k.releaseAt or t >= landAt + 0.06 then
			parkCage(cage)
			if shadow then
				shadow.CFrame = PARK
			end
			return t < landAt + 0.06
		end
		local close = lin(t, k.releaseAt, c)
		local r = 17 - 2 * outQuad(close)
		local lift = 10 * smooth(lin(t, c, c + 0.42))
		local squeeze = smooth(lin(t, c + 0.4, c + 0.6))
		r = r - 7 * squeeze
		local drop = lin(t, c + 0.62, landAt)
		local cy = 11 + lift - (lift + 3) * drop * drop
		local o = (0.35 + 0.65 * close)
		local squash = 1 - 0.22 * squeeze + 0.06 * squeeze * math.sin(t * 50)
		poseCage(cage, T0 + UP * cy, r, o, squash, t * 0.8)
		for _, bar in cage.bars do
			if bar then
				bar:SetColor(edgeColor(cast):Lerp(pal.core, squeeze))
			end
		end
		if shadow then
			local sr = r * (0.95 - 0.25 * lift / 10)
			shadow.Size = Vector3.new(0.12, 2 * sr, 2 * sr)
			shadow.CFrame = CFrame.new(T0 + UP * 0.07) * CFrame.Angles(0, 0, math.pi / 2)
			shadow.Transparency = 1 - (0.75 - 0.25 * lift / 10) * o
		end
		return true
	end)
	-- a second, brighter half shell on the far side while closed (the "squeeze" glow)
	at(cast, c, function()
		burst(cast, "Energy", "Starburst", { at = T0 + UP * 11, size = 20, color = { emissive = pal.saturated, dark = pal.dark } })
		if not reduced then
			local d = unitFlat(T0 - cast.camPos(), cast.facing)
			burst(cast, LIB, "ForceRipple", { at = T0 + d * 10 + UP * 14, size = 18, color = { emissive = pal.saturated, dark = pal.dark }, loopFor = 0.5 })
		end
	end)
	at(cast, landAt, function()
		burst(cast, LIB, "PaneShatter", { at = T0 + UP * 4, size = 36, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Impact", "ShockRingGround", { at = T0, size = 30, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = T0, size = 28, flat = true, color = { emissive = pal.dark, dark = pal.dark } })
		local rnd = rngFor(cast, 31)
		for i = 1, (if reduced then 4 else 9) do
			local a = rnd:NextNumber(0, math.pi * 2)
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			shard(cast, T0 + d * rnd:NextNumber(4, 8) + UP * rnd:NextNumber(3, 9), d * rnd:NextNumber(8, 14) + UP * rnd:NextNumber(5, 12), landAt, rnd:NextNumber(0.6, 0.8), rnd:NextNumber(3.5, 6), if i % 2 == 0 then pal.saturated else edgeColor(cast))
		end
	end)
end

-- Q: the outer dome closes over the field, the inner dome grows with the server sweep, floor bricks peel up into a ring
-- wall against the outer wall, the ring crush flattens it, and both domes shatter into falling panes.
function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local reduced = cast.reduced
	local first = fp.parts and fp.parts[1] or fp
	local O = floorAt(cast, first.origin or cast.casterFloor)
	local R, H = (first.radius or 40), 50
	local p2 = cast.parts[2] or {}
	local sweepAt = p2.at or (k.contactAt + 0.25)
	local sd = (p2.sweep and p2.sweep.duration) or 1.6
	local touchAt = sweepAt + sd
	local crushAt = (cast.parts[3] and cast.parts[3].at) or (k.contactAt + 1.9)
	local shatterAt = (cast.parts[4] and cast.parts[4].at) or (k.contactAt + 2.3)
	local tU = k.tailUntil
	-- the outer dome: ivory light-bending lines over a deep sea-glass veil, and its rim band
	local lines = acquire(cast, "DomeHex", { material = NEON, color = edgeColor(cast), transparency = 0.8, size = Vector3.new(2 * R, H, 2 * R) })
	local veil = acquire(cast, "DomeHex", { material = PLASTIC, color = pal.dark, transparency = 0.62, size = Vector3.new(2 * R * 1.01, H * 1.01, 2 * R * 1.01) })
	local rim = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(2 * R, 1.2, 2 * R) })
	-- the inner dome (lead review 30 Nov: never cyan or teal): ivory lines, deep sea-glass panes once it nears the wall
	-- (Full), an ivory floor ring with a dark rim outside it
	local inner = acquire(cast, "DomeHex", { material = NEON, color = edgeColor(cast), transparency = 0.8, size = Vector3.new(4, 2, 4) })
	local innerFill = if reduced then nil else acquire(cast, "DomeHex", { material = PLASTIC, color = pal.dark:Lerp(pal.saturated, 0.35), transparency = 0.8, size = Vector3.new(4, 2, 4) })
	local innerRing = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(4, 0.9, 4) })
	local innerRim = acquire(cast, "RingTorus", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 1.2, 4) })
	-- the pressed zone: a deep sea-glass band on the floor against the wall (ShockDisc band = 58-100% of its radius)
	local pressed = acquire(cast, "ShockDisc", { material = PLASTIC, color = pal.dark, transparency = 0.5, size = Vector3.new(2 * R * 0.97, 0.8, 2 * R * 0.97) })
	focusPane(cast, k.windupAt, k.releaseAt, 3.6)
	element(cast, function(t)
		if t >= shatterAt then
			for _, h in { lines, veil, rim, inner, innerFill, innerRing, innerRim } do
				if h then
					h:PivotTo(PARK)
				end
			end
			if pressed then
				local p = 1 - ramp(t, shatterAt + 0.2, shatterAt + 0.6)
				if p > 0.01 then
					show(pressed, CFrame.new(O + UP * 0.1), 0.6 * p)
				else
					pressed:PivotTo(PARK)
				end
			end
			return t < shatterAt + 0.6
		end
		local camFlat = flat(cast.camPos() - O).Magnitude
		local close = smooth(lin(t, k.windupAt + 0.15, k.releaseAt - 0.05))
		local band = smooth(lin(t, k.windupAt, k.windupAt + 0.35))
		local h = 3 + (H - 3) * close
		local strain = ramp(t, touchAt - 0.05, touchAt) + 0.6 * ramp(t, crushAt - 0.02, crushAt + 0.05) * (1 - ramp(t, crushAt + 0.1, crushAt + 0.3))
		local flicker = 0.08 * math.sin(t * 34) * ramp(t, touchAt, shatterAt)
		if lines then
			lines:SetSize(Vector3.new(2 * R, h, 2 * R))
			show(lines, CFrame.new(O) * CFrame.Angles(0, t * 0.05, 0), (0.32 + 0.25 * strain + flicker) * band)
		end
		if veil then
			veil:SetSize(Vector3.new(2 * R * 1.01, h * 1.01, 2 * R * 1.01))
			show(veil, CFrame.new(O), (0.46 + 0.12 * strain) * band)
		end
		if rim then
			show(rim, CFrame.new(O + UP * 0.4), 0.9 * band)
		end
		-- the inner dome: radius 40 x sweep progress, height 1.25 x radius (it meets the outer apex)
		local prog = lin(t, sweepAt, sweepAt + sd)
		local ri = R * prog
		if inner then
			if t >= sweepAt and ri > 0.8 then
				inner:SetSize(Vector3.new(2 * ri, ri * (H / R), 2 * ri))
				-- secondary layer: thin light-bending lines until it nears the outer wall (never a pale hero shell)
				local o = if ri < 30 then 0.07 else 0.07 + 0.18 * lin(ri, 30, 40)
				-- once the camera is inside it, a Neon veil over the whole sky would wash the outer dome's lines out
				local camIn = ramp(ri, camFlat - 3, camFlat + 2)
				show(inner, CFrame.new(O) * CFrame.Angles(0, -t * 0.4, 0), (o + 0.25 * strain) * (1 - 0.7 * camIn))
			else
				inner:PivotTo(PARK)
			end
		end
		if innerFill then
			if t >= sweepAt and ri > 30 then
				innerFill:SetSize(Vector3.new(2 * ri * 1.01, ri * (H / R) * 1.01, 2 * ri * 1.01))
				local camIn = ramp(ri, camFlat - 3, camFlat + 2)
				show(innerFill, CFrame.new(O) * CFrame.Angles(0, -t * 0.4, 0), (0.22 * lin(ri, 30, 38) + 0.1 * strain) * (1 - camIn))
			else
				innerFill:PivotTo(PARK)
			end
		end
		if innerRing then
			if t >= sweepAt and ri > 0.8 then
				innerRing:SetSize(Vector3.new(2 * ri, 1.0, 2 * ri))
				show(innerRing, CFrame.new(O + UP * 0.3), 0.95)
			else
				innerRing:PivotTo(PARK)
			end
		end
		if innerRim then
			if t >= sweepAt and ri > 2 then
				innerRim:SetSize(Vector3.new(2 * ri + 3, 1.3, 2 * ri + 3))
				show(innerRim, CFrame.new(O + UP * 0.25), 0.85)
			else
				innerRim:PivotTo(PARK)
			end
		end
		if pressed then
			local p = ramp(t, sweepAt + sd * 0.5, sweepAt + sd * 0.85) * (1 - ramp(t, shatterAt + 0.2, shatterAt + 0.6))
			if p > 0.01 then
				show(pressed, CFrame.new(O + UP * 0.1), 0.6 * p)
			else
				pressed:PivotTo(PARK)
			end
		end
		return true
	end)
	-- light bending: glints and refraction streaks crawl over the front of the dome while it holds
	at(cast, k.releaseAt, function()
		burst(cast, "Energy", "RingPulse", { at = O + UP * 1, size = 2 * R * 1.02, color = { emissive = pal.core, dark = pal.dark } })
		if reduced then
			return
		end
		local d = unitFlat(O + cast.facing * 10 - cast.camPos(), cast.facing)
		for i, ang in { -55, -20, 20, 55 } do
			local dd = turnY(d, ang)
			burst(cast, LIB, "ForceRipple", { at = O + dd * (R * 0.82) + UP * (12 + 6 * (i % 2)), size = 26, color = { emissive = pal.saturated, dark = pal.dark }, loopFor = shatterAt - k.releaseAt - 0.2 })
		end
	end)
	-- bricks: start flat on the floor (palette, studs up), peel up when the inner front reaches them, ride it out and
	-- stand against the outer wall in two tiers (wall top about 15 studs)
	local camD = unitFlat(O + cast.facing * 10 - cast.camPos(), cast.facing)
	local rnd = rngFor(cast, 41)
	local count = if reduced then 20 else 40
	local bricks = {}
	for i = 1, count do
		local tier = if i % 2 == 0 then 2 else 1
		local span = rad(230)
		local a = -span / 2 + span * ((i - 0.5) / count) + rnd:NextNumber(-0.04, 0.04)
		local d = (camD * math.cos(a) + right(camD) * math.sin(a)).Unit
		local r0 = rnd:NextNumber(8, 32)
		local rw = if tier == 1 then rnd:NextNumber(33.5, 35.5) else rnd:NextNumber(31.0, 33.0)
		local w = rnd:NextNumber(5.5, 7.5)
		local len = if tier == 1 then rnd:NextNumber(10, 12.5) else rnd:NextNumber(11, 14)
		local color = if i % 3 == 0 then edgeColor(cast):Lerp(pal.saturated, 0.15) else pal.dark:Lerp(WHITE, 0.14)
		local h = acquire(cast, "BrickStudSlab", { material = PLASTIC, color = color, size = Vector3.new(w, 1.3, len) })
		if h then
			table.insert(bricks, { h = h, d = d, r0 = r0, rw = rw, w = w, len = len, tier = tier, lean = rnd:NextNumber(62, 80), roll = rnd:NextNumber(-8, 8) })
		end
	end
	element(cast, function(t)
		local prog = lin(t, sweepAt, sweepAt + sd)
		local ri = R * prog
		local crush = ramp(t, crushAt - 0.03, crushAt + 0.06) * (1 - 0.6 * ramp(t, crushAt + 0.1, crushAt + 0.4))
		local fall = ramp(t, shatterAt + 0.4, shatterAt + 0.9) -- the wall stands through the first of the falling panes
		local sink = ramp(t, tU - 0.5, tU)
		for _, b in bricks do
			local reachAt = ri >= b.r0
			local vis = 1
			local r, ang, lift
			if not reachAt then
				-- a floor brick rising out of the floor just ahead of the inner front, then peeling up as it arrives
				local appear = if t >= sweepAt then ramp(ri, b.r0 - 8, b.r0 - 1) else 0
				r, ang, lift = b.r0, 0, 0.1 * appear - 1.4 * (1 - appear)
				vis = clamp(appear * 3, 0, 1)
			else
				local ride = math.min(b.rw, math.max(b.r0, ri - 1.5))
				local peel = ramp(ri, b.r0, b.r0 + 6)
				r = ride
				ang = b.lean * peel
				lift = (if b.tier == 2 then 5.5 * ramp(ride, b.rw - 3, b.rw) else 0)
			end
			ang = ang * (1 - 0.15 * crush) * (1 - fall) -- it falls back flat after the shatter
			lift = lift * (1 - fall) - 2 * sink
			-- hinge on the brick's inner edge; it leans outward against the wall
			local base = O + b.d * r + UP * lift
			local frame = facing(base, b.d) * CFrame.Angles(rad(ang), 0, rad(b.roll * (if reachAt then 1 else 0))) * CFrame.new(0, 0.65, -b.len * 0.5)
			local squash = 1 - 0.2 * crush
			b.h:SetSize(Vector3.new(b.w, 1.3, b.len * squash))
			show(b.h, frame, vis * cast.cone(base + UP * 4, b.len * 0.5) * (1 - sink))
		end
		return t < tU
	end)
	at(cast, crushAt, function()
		burst(cast, "Energy", "RingPulse", { at = O + UP * 3, size = 2 * R * 0.9, color = { emissive = pal.core, dark = pal.dark } })
		if not reduced then
			burst(cast, "Impact", "DustSkirt", { at = O + camD * 30, size = 40, flat = true, color = { emissive = pal.dark, dark = pal.dark } })
		end
	end)
	-- the shatter: both domes break into falling panes, each tumbling down and shattering on the floor
	at(cast, shatterAt, function()
		burst(cast, LIB, "DomeFall", { at = O + camD * 12, size = 2 * R * 1.31, color = { emissive = pal.saturated, dark = pal.dark } }) -- 100-stud cell
		burst(cast, "Energy", "Starburst", { at = O + camD * 20 + UP * 24, size = 34, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "ShockRingGround", { at = O, size = 2 * R, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	local fallCount = if reduced then 10 else 26
	local falling = {}
	for i = 1, fallCount do
		local a = rad(-110 + 220 * ((i - 0.5) / fallCount) + rnd:NextNumber(-5, 5))
		local d = (camD * math.cos(a) + right(camD) * math.sin(a)).Unit
		local elev = rnd:NextNumber(0.25, 0.85) -- position on the dome: 0 rim, 1 apex
		local rr = R * math.cos(elev * math.pi / 2) * rnd:NextNumber(0.9, 1.0)
		local hh = H * math.sin(elev * math.pi / 2)
		local w = if reduced then rnd:NextNumber(11, 15) else rnd:NextNumber(8, 12) -- fewer, larger panes at Reduced
		table.insert(falling, {
			p = O + d * rr + UP * hh,
			d = d,
			pane = newPane(cast, w, w * 1.1, not reduced and i % 3 == 0, 0.6),
			w = w,
			vx = d * rnd:NextNumber(-2, 3),
			spin = Vector3.new(rnd:NextNumber(-3, 3), rnd:NextNumber(-2, 2), rnd:NextNumber(-3, 3)),
			delay = rnd:NextNumber(0, 0.18),
			landed = false,
		})
	end
	element(cast, function(t)
		local any = false
		for _, f in falling do
			local t0 = shatterAt + f.delay
			if t < t0 or f.landed then
				parkPane(f.pane)
			else
				local a = t - t0
				local pos = f.p + f.vx * a - UP * (0.5 * 46 * a * a)
				if pos.Y <= O.Y + 0.5 then
					f.landed = true
					parkPane(f.pane)
					if not reduced then
						burst(cast, "Energy", "EnergyImpact", { at = Vector3.new(pos.X, O.Y + 1, pos.Z), size = 8, color = { emissive = pal.saturated, dark = pal.dark } })
					end
				else
					any = true
					local tilt = CFrame.Angles(f.spin.X * a, f.spin.Y * a, f.spin.Z * a)
					local base = pos - UP * (f.w * 0.55)
					posePane(f.pane, base, f.d, f.w, f.w * 1.1, cast.cone(pos, f.w * 0.6), tilt)
				end
			end
		end
		return t < shatterAt or any
	end)
end

-- ── Hook panes (ground Mark applies carrying `pane`, op "cover") ───────────────────────────────────
local function dropPane(pane)
	if panes[pane.id] == pane then
		panes[pane.id] = nil
	end
	pcall(Pool.ReleaseCast, pane.key)
	if pane.glints then
		pcall(Flip.Stop, pane.glints)
	end
	pane.dead = true
end

local function nearestEnemyDir(p)
	local best, dir = 60, nil
	local enemies = Workspace:FindFirstChild("Enemies") or Workspace:FindFirstChild("EchowingEnemies")
	if not enemies then
		return nil
	end
	for _, m in enemies:GetChildren() do
		local root = m:IsA("Model") and (m.PrimaryPart or m:FindFirstChild("HumanoidRootPart"))
		if root then
			local d = flat(root.Position - p)
			if d.Magnitude < best then
				best, dir = d.Magnitude, d.Unit
			end
		end
	end
	return dir
end

local function standPane(id, position, normal, width, height, lifetime, palette, handed)
	if panes[id] then
		return panes[id]
	end
	local key = "S17pane:" .. tostring(id)
	local pane = { id = id, key = key, at = serverNow(), expires = serverNow() + (lifetime or 4), position = position, normal = unitFlat(normal), width = width or 14, height = height or 14, instant = handed, palette = palette }
	local fill = palette.dark:Lerp(palette.saturated, 0.32)
	local function get(name, opts)
		opts.castId = key
		opts.quality = "Reduced"
		opts.lifetime = 30
		opts.cframe = PARK
		local ok, h = pcall(Pool.Acquire, name, opts)
		return if ok then h else nil
	end
	pane.body = get("GlassPane", { material = PLASTIC, color = fill, transparency = 0.12, outline = true, outlineColor = palette.accent, size = Vector3.new(pane.width, pane.height, 0.9) })
	pane.frame = get("GlassPane", { material = NEON, color = palette.accent, transparency = 0, outline = false, size = Vector3.new(pane.width * 1.06, pane.height * 1.04, 0.45) })
	local ok, g = pcall(Flip.Burst, LIB, "ForceRipple", {
		at = CFrame.new(position + UP * (pane.height * 0.5)), size = math.max(pane.width, pane.height) * 1.3, color = { emissive = palette.saturated, dark = palette.dark },
		loopFor = math.max(0.2, (lifetime or 4) - 0.3), quality = "Reduced", castId = key, speciesId = KIT_ID,
	})
	if ok and BW and BW.ForceRipple then
		pane.glints = g
	end
	panes[id] = pane
	stats.panes += 1
	return pane
end

local function stepPanes(now)
	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position
	local me = localPlayer and localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
	local cone = nil
	if camPos and me then
		local d = me.Position - camPos
		if d.Magnitude > 1 then
			cone = { a = camPos, u = d.Unit, len = d.Magnitude }
		end
	end
	for _, pane in panes do
		if now >= pane.expires then
			pcall(Flip.Burst, LIB, "PaneShatter", { at = pane.position + UP * (pane.height * 0.5), size = pane.width * 1.5, color = { emissive = pane.palette.saturated, dark = pane.palette.dark }, quality = "Reduced", castId = pane.key .. ":end", speciesId = KIT_ID })
			dropPane(pane)
			continue
		end
		local age = now - pane.at
		local rise = if pane.instant then 1 else outBack(age / 0.16)
		local fadeOut = smooth((now - (pane.expires - 0.35)) / 0.35)
		local threat = nearestEnemyDir(pane.position)
		local front = if threat and threat:Dot(pane.normal) < 0 then -pane.normal else pane.normal
		local base = pane.position
		local cf = facing(base, front)
		local warn = law11Factor(base + UP * 0.5, base.Y)
		local o = (1 - fadeOut) * coneFactor(cone, base + UP * (pane.height * 0.5), pane.width * 0.5)
		local shimmer = 0.04 * math.sin(age * 5)
		if pane.body then
			pane.body:SetSize(Vector3.new(pane.width, math.max(0.2, pane.height * rise), 0.9))
			pane.body:PivotTo(cf)
			pane.body:SetTransparency(1 - (1 - 0.12) * o * warn)
		end
		if pane.frame then
			pane.frame:SetSize(Vector3.new(pane.width * 1.06, math.max(0.2, pane.height * rise * 1.04), 0.45))
			pane.frame:PivotTo(cf * CFrame.new(0, -pane.height * 0.02, -0.3))
			pane.frame:SetTransparency(1 - (0.92 + shimmer) * o * warn)
		end
	end
end

local function onVerb(payload)
	if payload.verb ~= "Mark" then
		return
	end
	local cast = casts[payload.castId]
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId == nil and target.ground and typeof(pos) == "Vector3" and type(target.pane) == "table" and target.echo ~= nil then
			if target.phase == "detonate" then
				local pane = panes[target.echo]
				if pane then
					dropPane(pane)
				end
			else
				local handed = false
				if cast and cast.pendingPaneAt and flat(cast.pendingPaneAt - pos).Magnitude < 6 then
					cast.handedOver = true
					handed = true
					stats.handovers += 1
				end
				local palette = (cast and cast.palette) or { dark = Color3.fromRGB(16, 40, 62), saturated = Color3.fromRGB(50, 84, 124), accent = Color3.fromRGB(255, 240, 205), core = Color3.fromRGB(255, 251, 238) }
				local floor = pos
				standPane(target.echo, floor, target.pane.normal or Vector3.zAxis, target.pane.width, target.pane.height, target.duration, palette, handed)
			end
		end
	end
end

-- ── Cast lifecycle ───────────────────────────────────────────────────────────────────────────────
local function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	for _, h in cast.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	freeOwn(cast)
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local pal = k.palette or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = k.parts or {},
		palette = {
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(255, 251, 238),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(50, 84, 124),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(16, 40, 62),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(255, 240, 205),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
	}
	cast.reduced = qualityOf(cast) == "Reduced"
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	local floorOrigin = fp.origin or (fp.parts and fp.parts[1] and fp.parts[1].origin)
	cast.floorY = (floorOrigin and floorOrigin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.facing = unitFlat((fp.direction or (typeof(payload.aim) == "Vector3" and (payload.aim - origin)) or -Vector3.zAxis), -Vector3.zAxis)
	cast.model = companion(cast.userId, cast.speciesId or KIT_ID)
	local function character()
		local owner = Players:GetPlayerByUserId(cast.userId)
		return owner and owner.Character
	end
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model:FindFirstChild("CastOrigin", true)
			socket = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local ch = character()
			local hand = ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2.5)
	end
	cast.chest = function()
		local p
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model:FindFirstChild("Chest", true)
			p = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local ch = character()
			local torso = ch and (ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso"))
			p = torso and torso.Position
		end
		return p or (cast.casterFloor + UP * 3)
	end
	cast.focus = function()
		if cast.casterKind == "pet" and cast.model and cast.model.Parent then
			return cast.model:GetPivot().Position
		end
		local ch = character()
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		return (root and root.Position) or (cast.casterFloor + UP * 3)
	end
	cast.camPos = function()
		local cam = Workspace.CurrentCamera
		return (cam and cam.CFrame.Position) or (cast.casterFloor - cast.facing * 24 + UP * 10)
	end
	-- Law 8: refreshed every frame by step(); pieces multiply their opacity by cast.cone(p, pad).
	cast.coneData = nil
	cast.cone = function(p, pad)
		return coneFactor(cast.coneData, p, pad)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			warn("[S17] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live pet per frame: the newest active cast of that pet owns its pose.
local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if not cast.ended then
			local model = cast.model
			if not model or not model.Parent then
				model = companion(cast.userId, cast.speciesId or KIT_ID)
				cast.model = model
			end
			if model then
				local current = owner[model]
				if not current or cast.k.windupAt > current.k.windupAt then
					owner[model] = cast
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local fn = Perform[cast.slot]
		local rig = fn and liveRig(model)
		if rig then
			local out = {}
			fn(cast, clockOf(cast), out)
			if next(out) then
				any = true
				applyPose(rig, out)
			end
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

local function step()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			local camPos = cast.camPos()
			local focus = cast.focus()
			local d = focus - camPos
			cast.coneData = if d.Magnitude > 1 then { a = camPos, u = d.Unit, len = d.Magnitude } else nil
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
					warn("[S17] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S17] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
			if t > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastVerb" then
		if enabled() then
			local ok, err = pcall(onVerb, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
		return
	end
	if kind == "CastAccepted" then
		local k = payload.abilityKit
		if type(k) == "table" and k.kitId == KIT_ID and not payload.replay then
			begin(payload)
		end
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "GlassPane", "DomeHex", "SphereHex", "RingTorus", "Shard", "BrickStudSlab" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(function(kind, payload)
		local ok, err = pcall(onEvent, kind, payload)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	-- The pet performance is written just before render, after PetController's pose (Character + 2).
	RunService:BindToRenderStep("BreakwaterCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
		if next(panes) then
			local ok, err = pcall(stepPanes, serverNow())
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
	end)
	task.spawn(function()
		if enabled() then
			pcall(Pool.Prewarm, MESHES, 2)
		end
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when it
	-- turns on; no species re-warm).
	local list = {
		{ "Impact", "ImpactFlash" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" }, { "Energy", "MuzzleFlare" },
		{ "Energy", "RingPulse" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" },
	}
	if BW then
		for _, effect in { "PaneShatter", "DomeFall", "ForceRipple" } do
			if BW[effect] then
				table.insert(list, { LIB, effect })
			end
		end
	end
	task.spawn(function()
		pcall(Flip.Preload, list)
	end)
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, panes = 0, library = BW ~= nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q })
	end
	for _ in panes do
		out.panes += 1
	end
	return out
end

-- Cost of one live re-pose (the Q press, 16 channels) averaged over n calls, per pet and for five pets.
function Species.Bench(n)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S17 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.3, contactAt = 1.4, tailUntil = 5.1 }, parts = { {}, {}, {}, { at = 3.7 } } }
	local deltas = {}
	Perform.Q(fake, 2.4, deltas)
	n = n or 200
	local t0 = os.clock()
	for _ = 1, n do
		applyPose(rig, deltas)
	end
	local each = (os.clock() - t0) / n * 1e6
	return { microsPerPet = each, fivePets = each * 5 }
end

-- Studio: command-bar and MCP code run in a separate VM. The game's copy publishes a BindableFunction on the local player;
-- a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("BreakwaterStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "BreakwaterStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n)
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.camFaded, stats.law11Faded = 0, 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
