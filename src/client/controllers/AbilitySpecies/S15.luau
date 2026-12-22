--!nonstrict
-- S15 Coilcrest species hero layers (pet ability overhaul, Phase 4 batch 2, claude-ability-s15-1130). Loaded by the
-- Cast Director's species loader. Kit: src/shared/Pets/AbilityKits/S15.luau (Light show, hook Showtime).
-- Template: S13 (skinned body-plan seam) with the batch 1 S04 plumbing (cast-clock endings, law 11 pass, channel map).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S15". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Coilcrest's own:
-- the crest-spark rays, the coiled two-colour beam and its spotlight bloom, the prism and its seven blades, the three
-- stacked chord arcs, the dark stage with its tile floor, eight lasers and the mirror ball, the showtime dance floor and
-- second beams, the species Niagara layers (S15CoilcrestNiagara, library "Coilcrest", plus the shared Energy and Impact
-- libraries) and the cockatoo's performance.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15),
-- never on a real-time net, so the gate tool's Director holds keep their layers (batch 1, G19). Pooled geometry is
-- acquired under the castId and quality; endCast releases it. Every species part fades through
-- GroundReaction.WarningFactor each frame (law 11, column clamped to the floor, B7).
--
-- Rig: CoilcrestRig (skinned, BodyPlanPose profile S15, model forward -Z, L = -X). Performance data is keyed by
-- anatomical channel; CHANNELS maps each channel to rig bones with weights (a rebuilt rig is a map edit). Deltas are
-- model-space rotations (+X pitch lifts the nose and raises the crest, +Y yaw turns left, +Z roll lifts the right wing)
-- multiplied onto the bones BodyPlanPose drives (PetController setBone's model-pivot basis) at Character + 2; bones it
-- does not drive are written absolutely and reset when no cast poses them. The companion performs on its own casts and
-- on its owner's manual casts (the crest fans for every cast). The avatar's body belongs to the universal avatar cast
-- clip: no avatar joint is posed here; manual casts fire from the avatar's right hand.
--
-- Hook (Showtime, server op `echo` with `window`): the crest bones lift with the owner's Crest counter (AbilityHook
-- attributes, max 8). abilityKit.hook.showtime = { opened, startedAt, untilAt, delay } marks a cast inside the show:
-- its echo parts (echo = true) each fire a second beam in the other colour, and a lit dance floor follows the owner
-- until untilAt.
--
-- Hero heights (studs, against the 5-stud avatar): M1 rays 10, finisher star 19, E crest column 22 + fan (beam angled down the lane, spotlight star 16), F prism
-- 18, R chord 21, Q light shaft 56 (mirror ball hangs at 17 for the in-frame peak; lasers 50 long, tips ~39).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
-- shared pane helper (soft-hero retrofit G05): a GlassPane kit mesh with light-ribbon rims
local SoftPane = nil
do
	local m = controllers:FindFirstChild("AbilitySoftPane")
	if m then
		local ok, mod = pcall(require, m)
		SoftPane = if ok then mod else nil
	end
end
local Shared = ReplicatedStorage:WaitForChild("Shared")
local VfxFolder = Shared:WaitForChild("Vfx")
local Library = require(VfxFolder:WaitForChild("AbilityLibrary"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local KIT_ID = "S15"
local LIB = "Coilcrest"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)
local CREST_MAX = 8
local CREST_LIFETIME = 6

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Coilcrest.
local COIL = nil
do
	local mine = VfxFolder:FindFirstChild("S15CoilcrestNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Coilcrest = Library.Coilcrest or entries
			COIL = entries
		end
	end
end
Species.Library = COIL

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local shows = {} -- userId -> { startedAt, untilAt, tiles = { part }, reduced }
local folder, showFolder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	secondBeams = 0, shows = 0, errors = 0, lastError = nil,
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
	local c = 1.9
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

-- A frame whose +Y runs along `axis` from `p` (BeamCylinder, HelixCoil and PillarColumn pivot at their start).
local function alongY(p, axis)
	local y = if axis.Magnitude > 1e-4 then axis.Unit else UP
	local x = y:Cross(Vector3.zAxis)
	if x.Magnitude < 1e-3 then
		x = y:Cross(Vector3.xAxis)
	end
	x = x.Unit
	return CFrame.fromMatrix(p, x, y, x:Cross(y))
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast and cast.floorY or p.Y, p.Z), nil
end

local function warnFactor(p)
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

-- Gel colours: shades of the two kit hues, never a rainbow (S03 owns the rainbow beams).
local GELS = {
	Color3.fromRGB(255, 46, 170), -- stage magenta
	Color3.fromRGB(255, 214, 40), -- sulphur yellow
	Color3.fromRGB(255, 112, 206), -- hot pink
	Color3.fromRGB(255, 160, 28), -- gold
	Color3.fromRGB(214, 58, 255), -- violet magenta
	Color3.fromRGB(255, 240, 132), -- lemon
	Color3.fromRGB(255, 72, 120), -- rose
	Color3.fromRGB(255, 128, 52), -- amber
}

-- ── Law 11 (S13 law11Pass pattern, column clamped to the floor, B7) ──────────────────────────────────
local LAW11_LOW = 5 -- wider than the probe's floor + 4, so a shape riding just above it still fades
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
	return warnFactor(p)
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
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

-- ── Folders and own parts (rays' haze, prism panes, tiles, stage, spots) ─────────────────────────────
local function getFolder(name)
	local f = Workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = Workspace
	end
	return f
end

local function newPart(shape, parent)
	local part = Instance.new("Part")
	part.Shape = if shape == "disc" then Enum.PartType.Cylinder elseif shape == "ball" then Enum.PartType.Ball else Enum.PartType.Block
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.CFrame = PARK
	part.Parent = parent
	return part
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 50 else 110
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		if not (folder and folder.Parent) then
			folder = getFolder("S15CoilcrestFx")
		end
		part = newPart(shape, folder)
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
	part.Material = NEON
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		part.CFrame = PARK
		law11Own[part] = nil
		for _, child in part:GetChildren() do
			if child:IsA("Light") then
				child.Enabled = false
			end
		end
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
		opts.outline = false -- energy reads through a deep palette haze, never a black stroke (pilot returns)
	end
	opts.cframe = opts.cframe or PARK
	opts.lifetime = 120 -- leak guard only: endCast on the cast clock releases everything (G19)
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (COIL and COIL[effect]) then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

local function show(h, cf, opacity)
	if not h then
		return
	end
	if opacity <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - opacity) -- law11Pass fades it inside live warnings after every element ran
end

-- A beam segment from a to b on a pooled BeamCylinder (pivot at its start).
-- Soft-hero retrofit G05: a pane set for this cast (released at endCast), nil without the helper or pool.
local function paneSet(cast, colour)
	if not (SoftPane and SoftPane.Ready()) then
		return nil
	end
	local set = SoftPane.New({ castId = cast.id, quality = qualityOf(cast), speciesId = "S15", colour = colour, rim = false, edge = false,
		base = false })
	cast.paneSets = cast.paneSets or {}
	table.insert(cast.paneSets, set)
	return set
end

-- A pane from the set, its fill under the cast's law-11 pass; `plastic` keeps a dark sheet SmoothPlastic.
local function addPane(cast, set, o, plastic)
	local pane = set and SoftPane.Add(set, o)
	if pane then
		if plastic then
			pane.fill.Part.Material = PLASTIC
		end
		table.insert(cast.handles, pane.fill)
	end
	return pane
end

-- A Neon block bar becomes a BeamCylinder a third wider (round shading reads narrower, G01).
local BAR_WIDEN = 1.33

local function beamTo(h, a, b, width, opacity)
	if not h then
		return
	end
	local axis = b - a
	local len = axis.Magnitude
	if opacity <= 0.01 or len < 0.05 then
		h:PivotTo(PARK)
		return
	end
	h:SetSize(Vector3.new(width, len, width))
	h:PivotTo(alongY(a, axis))
	h:SetTransparency(1 - opacity)
end

local function lamp(cast, color, range)
	if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
		return nil
	end
	local part = ownPart(cast, "block")
	if not part then
		return nil
	end
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	local light = part:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
	light.Color, light.Range, light.Shadows, light.Brightness, light.Enabled = color, range or 40, false, 0, true
	light.Parent = part
	return part, light
end

local function attachmentPair(cast)
	local part = ownPart(cast, "block")
	if not part then
		return nil, nil
	end
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(cast.casterFloor)
	local a0 = part:FindFirstChild("A0") or Instance.new("Attachment")
	a0.Name = "A0"
	a0.Parent = part
	local a1 = part:FindFirstChild("A1") or Instance.new("Attachment")
	a1.Name = "A1"
	a1.Parent = part
	return a0, a1
end

-- ── Scheduler: events fire once at their time; elements update until they return false ──────────────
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

-- ── Rig: anatomical channels -> CoilcrestRig bones with weights ───────────────────────────────────
local CHANNELS = {
	Body = { { "Body", 1 } },
	Neck = { { "NeckMid", 1 } },
	Head = { { "Head", 1 } },
	Crest = { { "Crest", 1 } },
	CrestTip = { { "CrestTip", 1 } },
	WingL = { { "WingL", 1 } },
	WingR = { { "WingR", 1 } },
	WristL = { { "WristL", 1 } },
	WristR = { { "WristR", 1 } },
	LegL = { { "LegL", 1 } },
	LegR = { { "LegR", 1 } },
	Tail = { { "TailFan", 1 } },
}
Species.Channels = CHANNELS

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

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
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, bones = bones, scale = model:GetScale(), touched = {} }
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
	rig.crest = bones.CrestTip or bones.Crest
	rig.cast = bones.CastOrigin or bones.BeakTip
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

-- ── Performances (model-space deltas per channel) ────────────────────────────────────────────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

-- Wings: lift raises both (left -Z roll, right +Z roll), sweep brings them forward, fold bends the wrists in.
local function wings(out, lift, sweep, fold)
	addTo(out, "WingL", A(0, -(sweep or 0), -lift))
	addTo(out, "WingR", A(0, sweep or 0, lift))
	if fold and fold ~= 0 then
		addTo(out, "WristL", A(0, fold, 0))
		addTo(out, "WristR", A(0, -fold, 0))
	end
end

local function crest(out, amount, trill)
	addTo(out, "Crest", A(30 * amount + (trill or 0)))
	addTo(out, "CrestTip", A(34 * amount + 1.4 * (trill or 0)))
end

local Perform = {}

-- M1: four head bobs. Beat 1 bobs to the left, 2 straight down the lane, 3 a deep bob at the target, 4 a hop with the
-- wings flared and the crest fully up.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA)
	local strike = ramp(t, rA - 0.03, rA + 0.05)
	local recover = ramp(t, cA + 0.1, tU)
	local a = load * (1 - strike)
	local s = strike * (1 - recover)
	local yaw = if beat == 1 then 16 else 0
	local depth = if beat == 3 then 1.3 else 1
	addTo(out, "Body", T(0, -0.1 * a, 0.08 * a) * A(6 * a - 8 * s * depth, yaw * 0.4 * (a + s), 0))
	addTo(out, "Neck", A(16 * a - 26 * s * depth, yaw * 0.6 * (a + s), 0))
	addTo(out, "Head", A(10 * a - 22 * s * depth, yaw * (a + s), 0))
	crest(out, 0.25 * a + 0.9 * s, 0)
	addTo(out, "Tail", A(-8 * a + 10 * s))
	if beat == 4 then
		local hop = math.sin(math.pi * clamp((t - (rA - 0.05)) / 0.3, 0, 1))
		addTo(out, "Body", T(0, 0.9 * hop, 0))
		wings(out, 55 * s + 15 * a, 10 * s, -20 * s)
		crest(out, 0.6 * s, 4 * math.sin(t * 60) * s)
	else
		wings(out, 12 * s, 4 * s, 0)
	end
end

-- E: it rears back and the crest fans fully with the wings opening, then the head drives forward and holds the beam,
-- shivering, with the wings braced; the crest trills through the hold.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local hold = cA + 1.0
	local rear = ramp(t, wA, rA - 0.05) * (1 - ramp(t, rA - 0.05, rA + 0.04))
	local fire = ramp(t, rA - 0.05, rA + 0.04) * (1 - ramp(t, hold, tU - 0.1))
	local fan = ramp(t, wA, rA) * (1 - ramp(t, hold + 0.1, tU))
	local shiver = math.sin(t * 70) * fire
	addTo(out, "Body", T(0, 0.15 * rear - 0.1 * fire, 0.25 * rear - 0.15 * fire) * A(14 * rear - 10 * fire))
	addTo(out, "Neck", A(16 * rear - 20 * fire + 1.5 * shiver))
	addTo(out, "Head", A(12 * rear - 16 * fire + 2 * shiver))
	crest(out, fan * 1.25, 5 * shiver)
	wings(out, 38 * rear + 24 * fire, 12 * fire, -14 * fire)
	addTo(out, "Tail", A(16 * fan))
	addTo(out, "LegL", A(-10 * fire))
	addTo(out, "LegR", A(-10 * fire))
end

-- F: the screech: the neck stretches up with the crest raised, then the head snaps forward-down as the wings snap wide,
-- and fold back through the tail.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local stretch = ramp(t, wA, rA) * (1 - ramp(t, rA, rA + 0.06))
	local snap = ramp(t, rA - 0.02, rA + 0.05) * (1 - ramp(t, cA + 0.3, tU))
	local scream = math.sin(t * 90) * stretch
	addTo(out, "Body", T(0, 0.25 * stretch, 0) * A(-6 * stretch + 8 * snap))
	addTo(out, "Neck", A(26 * stretch - 18 * snap))
	addTo(out, "Head", A(18 * stretch - 14 * snap + 3 * scream))
	crest(out, stretch * 1.1 + 0.7 * snap, 3 * scream)
	wings(out, 10 * stretch + 72 * snap, -8 * snap, -26 * snap)
	addTo(out, "Tail", A(18 * snap))
end

-- R: the chord: wings raised and swept forward like a conductor's arms, the body turning right to left across the fan
-- as the three arcs sweep, the head leading the turn.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local raise = ramp(t, wA, rA) * (1 - ramp(t, cA + 0.5, tU))
	local sweepU = lin(t, rA - 0.04, cA + 0.45)
	local turn = (-38 + 76 * smooth(sweepU)) * raise
	addTo(out, "Body", T(0, 0.3 * raise, 0) * A(8 * raise, -turn * 0.5, 0))
	addTo(out, "Neck", A(10 * raise, -turn * 0.3, 0))
	addTo(out, "Head", A(6 * raise, -turn * 0.4, 0))
	crest(out, 0.9 * raise, 2 * math.sin(t * 40) * raise)
	wings(out, 64 * raise, 36 * raise * (1 - 0.4 * sweepU), -18 * raise)
	addTo(out, "Tail", A(12 * raise, turn * 0.3, 0))
end

-- Q: it crouches and spreads everything (crest at full, wings high and wide), rises onto the music, turns once slowly
-- on the spot through the laser sweep, throws the head back on the final beat and settles.
function Perform.Q(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local final = cast.finalAt or (cA + 2.05)
	local crouch = ramp(t, wA, wA + 0.5) * (1 - ramp(t, rA - 0.25, rA))
	local spread = ramp(t, wA + 0.3, rA) * (1 - ramp(t, final + 0.5, tU))
	local spin = lin(t, rA, final)
	local throw = ramp(t, final - 0.08, final + 0.04) * (1 - ramp(t, final + 0.35, tU))
	local beat = math.max(0, math.sin((t - cA) * math.pi * 4)) * spread
	addTo(out, "Body", T(0, -0.3 * crouch + 0.7 * spread, 0) * A(-8 * crouch + 6 * throw, 360 * smooth(spin) * (1 - throw * 0), 0))
	addTo(out, "Neck", A(-12 * crouch + 10 * spread + 18 * throw + 4 * beat))
	addTo(out, "Head", A(-10 * crouch + 8 * spread + 22 * throw + 4 * beat))
	crest(out, 0.3 * crouch + 1.3 * spread, 6 * math.sin(t * 50) * spread)
	wings(out, 20 * crouch + 80 * spread + 10 * throw, -10 * spread, -30 * spread)
	addTo(out, "Tail", A(20 * spread))
end

-- ── Hook state: crest level and the showtime dance floor ─────────────────────────────────────────
local hookCache = {} -- player -> { [attr] = { raw, value, changedAt } }

local function crestValue(player)
	if not player then
		return 0
	end
	local cache = hookCache[player]
	if not cache then
		cache = {}
		hookCache[player] = cache
	end
	local best = 0
	local now = serverNow()
	for _, attr in { "AbilityHook" .. KIT_ID, "AbilityHookavatar" } do
		local raw = player:GetAttribute(attr)
		local rec = cache[attr]
		if not rec or rec.raw ~= raw then
			local value = 0
			if type(raw) == "string" then
				local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if ok and type(data) == "table" and type(data.counters) == "table" then
					value = tonumber(data.counters.Crest) or 0
				end
			end
			rec = { raw = raw, value = value, changedAt = now }
			cache[attr] = rec
		end
		if now - rec.changedAt < CREST_LIFETIME then
			best = math.max(best, rec.value)
		end
	end
	return clamp(best / CREST_MAX, 0, 1)
end

local function showFor(userId)
	local s = shows[userId]
	if s and serverNow() < s.untilAt + 0.4 then
		return s
	end
	return nil
end

-- The crest term every S15 companion carries outside and inside casts: up with the counter, full and trilling in a show.
local function crestTerm(model, out)
	local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
	local level = crestValue(owner)
	local s = owner and showFor(owner.UserId)
	local trill = 0
	if s then
		level = 1
		trill = 5 * math.sin(serverNow() * 44)
	end
	if level > 0.01 or trill ~= 0 then
		crest(out, 0.9 * level, trill)
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

-- One light dart flies from the socket to `p`, where a ray of light `height` tall erupts from the floor and fades.
local function lightRay(cast, p, height, color, t0, t1, hold, fade, rnd, darts)
	local base = floorAt(cast, p)
	local pal = cast.palette
	local core = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(1.1, height, 1.1) })
	local sheath = acquire(cast, "BeamCylinder", { color = color:Lerp(pal.core, 0.22), transparency = 0.1, size = Vector3.new(2.3, height, 2.3) })
	local dart = if darts then acquire(cast, "Shard", { color = color:Lerp(pal.core, 0.4), size = Vector3.new(0.1385, 1, 0.1624) * 3.2 }) else nil
	local haze = ownPart(cast, "disc")
	if haze then
		haze.Material = NEON
		haze.Color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.4)
		haze.Size = Vector3.new(0.12, 5.4, 5.4)
		haze.CFrame = PARK
	end
	local lean = CFrame.Angles(rad(rnd:NextNumber(-7, 7)), 0, rad(rnd:NextNumber(-7, 7)))
	element(cast, function(t)
		if dart then
			if t >= t0 and t < t1 then
				local from = cast.socket()
				local u = outQuad((t - t0) / math.max(0.02, t1 - t0))
				local pos = from:Lerp(base + UP * 1.2, u)
				local axis = (base + UP * 1.2) - from
				dart:PivotTo(alongY(pos, axis))
				dart:SetTransparency(0)
			else
				dart:PivotTo(PARK)
			end
		end
		if t < t1 then
			if core then core:PivotTo(PARK) end
			if sheath then sheath:PivotTo(PARK) end
			if haze then haze.CFrame = PARK end
			return true
		end
		local up = outBack((t - t1) / 0.07)
		local f = ramp(t, hold, fade)
		local h = math.max(0.2, height * up * (1 + 0.15 * f))
		local frame = CFrame.new(base) * lean
		if core then
			core:SetSize(Vector3.new(1.1 * (1 - 0.6 * f), h, 1.1 * (1 - 0.6 * f)))
			core:PivotTo(alongY(base, frame.UpVector))
			core:SetTransparency(f)
		end
		if sheath then
			sheath:SetSize(Vector3.new(2.3 + 0.6 * f, h, 2.3 + 0.6 * f))
			sheath:PivotTo(alongY(base, frame.UpVector))
			sheath:SetTransparency(0.1 + 0.9 * f)
		end
		if haze then
			haze.CFrame = CFrame.new(base + UP * 0.07) * CFrame.Angles(0, 0, math.pi / 2)
			haze.Transparency = 0.25 + 0.75 * f
		end
		return t < fade
	end)
end

-- Points inside a footprint for barrage landings.
local function pointsIn(fp, n, rnd)
	local pts = {}
	local o, d = fp.origin, unitFlat(fp.direction or -Vector3.zAxis)
	for i = 1, n do
		local p
		if fp.kind == "lane" then
			local along = (fp.length or 40) * (0.18 + 0.78 * (i - 0.5) / n)
			local across = (fp.width or 14) * rnd:NextNumber(-0.3, 0.3)
			p = o + d * along + right(d) * across
		elseif fp.kind == "fan" then
			local half = (fp.angle or 120) * 0.5 * 0.86
			local a = -half + 2 * half * (i - 0.5) / n + rnd:NextNumber(-4, 4)
			local r = (fp.radius or 24) * rnd:NextNumber(0.38, 0.9)
			p = o + turnY(d, a) * r
		else
			local a = (i / n) * math.pi * 2 + rnd:NextNumber(-0.25, 0.25)
			local r = (fp.radius or 14) * math.sqrt(rnd:NextNumber(0.08, 0.72))
			p = o + Vector3.new(math.cos(a), 0, math.sin(a)) * r
		end
		table.insert(pts, p)
	end
	return pts
end

local BEAT_COLOUR = { 1, 2, 3, 5 } -- magenta, yellow, hot pink, violet magenta (finisher rays; its star is white-gold)

function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local beat = cast.beat or 1
	local fin = beat == 4
	local color = GELS[BEAT_COLOUR[beat] or 1]
	cast.mainColour = color
	local rnd = rngFor(cast, 3 + beat)
	local height = if fin then 12 else 10
	local n = if fin then (if reduced then 8 else 16) else (if reduced then 6 else 12)
	-- The crest spark: a comic star flashes at the socket on the bob.
	local star = acquire(cast, "StarBurst", { color = color:Lerp(pal.core, 0.35), size = Vector3.new(1, 0.93489, 0.12488) * 4 })
	element(cast, function(t)
		local u = ramp(t, r - 0.03, r + 0.02) * (1 - ramp(t, c + 0.08, c + 0.22))
		if star then
			local p = cast.socket()
			local cam = Workspace.CurrentCamera
			local look = if cam then unitFlat(cam.CFrame.Position - p) else -cast.facing
			star:SetSize(Vector3.new(1, 0.93489, 0.12488) * (2 + 4 * u))
			show(star, CFrame.lookAt(p + UP * 0.6, p + UP * 0.6 + look) * CFrame.Angles(0, 0, t * 6), u)
		end
		return t < c + 0.25
	end)
	at(cast, r - 0.02, function()
		burst(cast, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(cast.socket(), cast.facing), size = if fin then 8 else 5, color = { emissive = color } })
	end)
	local pts = pointsIn(fp, n, rnd)
	for i, p in pts do
		local land = c - 0.01 + 0.025 * (i - 1) / n
		lightRay(cast, p, height * rnd:NextNumber(0.95, 1.08), if i % 3 == 0 then color:Lerp(pal.core, 0.3) else color, r, land, c + 0.16, tU, rnd, not reduced or i % 2 == 1)
		if not reduced or i % 2 == 0 then
			at(cast, land, function()
				burst(cast, "Energy", "Starburst", { at = floorAt(cast, p) + UP * (height * 0.9), size = if fin then 9 else 7, color = { emissive = color } })
			end)
		end
	end
	if fin then
		-- Finisher: a standing white-gold star 14 tall plants at the middle of the fan and throws its rays.
		local centre = fp.origin + unitFlat(fp.direction) * (fp.radius or 27) * 0.5
		local base = floorAt(cast, centre)
		local big = acquire(cast, "StarBurst", { color = pal.accent or GELS[2], size = Vector3.new(1, 0.93489, 0.12488) * 19 })
		local core = acquire(cast, "StarBurst", { color = pal.core, size = Vector3.new(1, 0.93489, 0.12488) * 8 })
		element(cast, function(t)
			local up = outBack((t - c) / 0.08)
			local f = ramp(t, c + 0.2, tU)
			local s = 19 * up
			local cf = CFrame.lookAt(base + UP * (s * 0.47), base + UP * (s * 0.47) - cast.facing) * CFrame.Angles(0, 0, (t - c) * 2)
			if big then
				big:SetSize(Vector3.new(1, 0.93489, 0.12488) * math.max(0.1, s))
				show(big, cf, if t >= c then 1 - f else 0)
			end
			if core then
				core:SetSize(Vector3.new(1, 0.93489, 0.12488) * math.max(0.1, s * 0.52))
				show(core, cf * CFrame.new(0, 0, -0.4), if t >= c then 1 - f else 0)
			end
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Energy", "Starburst", { at = base + UP * 7, size = 16, color = { emissive = color } })
			burst(cast, "Impact", "DustSkirt", { at = base, size = 10, color = { dark = pal.dark } })
		end)
	end
end

-- E: the coiled beam. The crest fans fully at the top of a light column 13.5 studs tall, 5 ahead and 6 right of the
-- caster; from there a beam with two strands (magenta and lemon) wound round a white-hot core fires DOWN the lane to the floor at
-- its far end, so the follow camera sees its length in perspective (lead review, 30 Nov: the end-on coil read as rings).
-- A scorched line burns along the lane under it, deep plum haze hangs behind it, and both ends flash.
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local first = (fp.parts and fp.parts[1]) or fp
	local dir = unitFlat(first.direction or cast.facing)
	cast.facing = dir
	cast.mainColour = pal.saturated
	local length = first.length or 95
	local origin = floorAt(cast, first.origin or cast.casterFloor)
	local floorY = origin.Y
	local hold = c + 1.0
	local collapse = hold + 0.24
	local lemon = GELS[6]
	-- The emitter: a light column rising from the floor 3 ahead of the caster to the fanned crest at 22.
	-- The column stands to the caster's right, so the beam crosses the frame diagonally from the high fan to the lane's
	-- far end and the follow camera sees its length (a beam straight down the view line reads as a disc or a stub).
	local base = floorAt(cast, origin + dir * 5 + right(dir) * 6)
	local P = base + UP * 13.5 -- where the beam leaves the crest fan (camera eye height, so the fan and beam stay in frame)
	local F = floorAt(cast, origin + dir * (length - 3)) + UP * 1.2 -- where it meets the floor
	local axis = F - P
	local span = axis.Magnitude
	local unit = axis.Unit
	local R = 6.5 -- strand radius: the helix reads along the beam, not as rings
	local column = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(1, 1, 1) })
	local columnSheath = acquire(cast, "BeamCylinder", { color = pal.saturated, size = Vector3.new(1, 1, 1) })
	local fan = {}
	for i = 1, (if reduced then 5 else 7) do
		local h = acquire(cast, "FeatherBlade", { color = if i % 2 == 0 then lemon else pal.saturated, size = Vector3.new(0.34164, 1, 0.10201) * 13 })
		if h then
			table.insert(fan, h)
		end
	end
	element(cast, function(t)
		local rise = outQuad(lin(t, w + 0.02, r - 0.12))
		local open = ramp(t, w + 0.2, r - 0.04) * (1 - ramp(t, hold, collapse))
		local f = ramp(t, hold, collapse)
		local top = base + UP * (13.5 * rise)
		local fanAt = top + dir * 2.5 -- the fan opens just behind the beam's mouth, so the beam reads in front of it
		local op = if t >= w + 0.02 then 1 - f else 0
		beamTo(column, base, top, 1.2, op)
		beamTo(columnSheath, base, top, 3, op * 0.55)
		local cam = Workspace.CurrentCamera
		local look = if cam then unitFlat(cam.CFrame.Position - P) else -dir
		local frame = CFrame.lookAt(fanAt, fanAt + look)
		for i, h in fan do
			local a = (-75 + 150 * (i - 1) / math.max(1, #fan - 1)) * open
			show(h, frame * CFrame.Angles(0, 0, rad(a)) * CFrame.new(0, 0.6, 0), open * (1 - f))
		end
		return t < collapse
	end)
	at(cast, w + 0.05, function()
		burst(cast, "Energy", "ChargeOrb", { at = CFrame.new(P), size = 9, color = { emissive = pal.saturated }, loopFor = math.max(0.1, r - w - 0.08) })
		burst(cast, "Energy", "RingPulse", { at = cast.crestPoint(), size = 9, color = { emissive = lemon } })
	end)
	-- The beam: two HelixCoil strands half a turn apart round a white-hot core, extending from P to F between release and
	-- the first damaging frame, spinning through the 1 s hold, then unwinding.
	local strandA = acquire(cast, "HelixCoil", { color = pal.saturated, size = Vector3.new(2 * R, 1, 2 * R) })
	local strandB = acquire(cast, "HelixCoil", { color = lemon, size = Vector3.new(2 * R, 1, 2 * R) })
	local core = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(2.2, 1, 2.2) })
	local hair = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(0.3, 1, 0.3) })
	local feed = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(0.6, 1, 0.6) })
	local a0, a1 = attachmentPair(cast)
	local strip
	element(cast, function(t)
		local on = t >= r
		local grow = outQuad((t - r) / math.max(0.04, c - r))
		local fade = ramp(t, hold, collapse)
		local len = math.max(0.5, span * grow)
		local spin = (t - r) * 9
		local unwind = 1 + 0.6 * fade
		local frame = alongY(P, unit)
		local op = if on then 1 - fade else 0
		if strandA then
			strandA:SetSize(Vector3.new(2 * R * unwind, len, 2 * R * unwind))
			show(strandA, frame * CFrame.Angles(0, spin, 0), op)
		end
		if strandB then
			strandB:SetSize(Vector3.new(2 * R * unwind, len, 2 * R * unwind))
			show(strandB, frame * CFrame.Angles(0, spin + math.pi, 0), op)
		end
		beamTo(hair, P, P + unit * span * outQuad((t - r) / 0.05), 0.3, if on and t < c + 0.05 then 1 else 0)
		local pulse = 1 + 0.15 * math.sin(t * 40)
		beamTo(core, P, P + unit * len, 2.2 * pulse * (1 - 0.8 * fade), if t >= c - 0.02 then 1 - fade else 0)
		beamTo(feed, cast.crestPoint(), P, 0.6, if t >= w + 0.1 then 0.8 * (1 - fade) else 0)
		if a0 and on then
			a0.WorldPosition = P
			a1.WorldPosition = P + unit * len
		end
		return t < collapse
	end)
	at(cast, r, function()
		burst(cast, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(P, unit), size = 14, color = { emissive = pal.saturated } })
		burst(cast, "Energy", "Starburst", { at = P, size = 14, color = { emissive = lemon } })
		if a0 then
			local ok, b = pcall(Flip.Beam, "Energy", "BeamStrip", a0, a1, {
				width = 13, textureSpeed = 2.6, color = { emissive = pal.saturated, dark = pal.dark }, castId = cast.id,
				quality = qualityOf(cast), speciesId = KIT_ID, duration = hold - r + 0.1,
			})
			strip = ok and b or nil
		end
	end)
	-- The scorched line: a self-lit deep plum strip burns along the lane floor as the beam's foot travels, with a hot
	-- magenta seam that cools; it outlives the beam (the tail).
	local scorch = ownPart(cast, "block")
	local seam = ownPart(cast, "block")
	local edges = { ownPart(cast, "block"), ownPart(cast, "block") }
	for _, e in edges do
		if e then
			e.Color = pal.saturated
		end
	end
	if scorch then
		scorch.Color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.4)
	end
	local near = origin + dir * 2
	local laneLen = (F - near):Dot(dir)
	element(cast, function(t)
		local grow = outQuad(lin(t, r, c))
		local f = ramp(t, hold + 0.2, tU)
		local cool = ramp(t, c + 0.2, hold + 0.3)
		local l = math.max(0.2, laneLen * grow)
		local mid = near + dir * (l / 2)
		local cf = CFrame.lookAt(mid + UP * 0.07, mid + UP * 0.07 + dir)
		if scorch then
			scorch.Size = Vector3.new(16, 0.12, l)
			scorch.CFrame = if t >= r then cf else PARK
			scorch.Transparency = 0.12 + 0.88 * f
		end
		for n, e in edges do
			if e then
				e.Size = Vector3.new(0.9, 0.14, l)
				e.CFrame = if t >= r then cf * CFrame.new((n == 1 and -1 or 1) * 7.6, 0.02, 0) else PARK
				e.Transparency = 0.1 + 0.9 * f
			end
		end
		if seam then
			seam.Size = Vector3.new(2.6, 0.14, l)
			seam.CFrame = if t >= r then cf * CFrame.new(0, 0.02, 0) else PARK
			seam.Color = pal.core:Lerp(pal.saturated, 0.3 + 0.7 * cool)
			seam.Transparency = f
		end
		return t < tU
	end)
	-- The haze behind the beam: deep plum smoke (alpha, dark pass only) shed along the beam, just beyond and below it.
	local puffs = if reduced then 4 else 8
	for i = 1, puffs do
		local u = (i - 0.5) / puffs
		at(cast, r + (c - r) * u, function()
			local p = P + unit * span * u + dir * 3 - UP * 2.5
			burst(cast, "Impact", "SmokeLinger", { at = p, size = 26, passes = { "dark" }, color = { dark = pal.dark } })
		end)
	end
	-- The haze curtain: translucent self-lit deep plum slats hang from the beam down to the floor along its length, so
	-- the bright strands read against a dark value layer the whole way (not only at the ends).
	local slats = {}
	local slatCount = if reduced then 6 else 10
	local slatSet = paneSet(cast, pal.dark:Lerp(Color3.new(0, 0, 0), 0.3))
	for i = 1, slatCount do
		-- G05: each slat is a GlassPane fill (0.38 clear at full, as the Neon slat was), no light lines
		local pane = addPane(cast, slatSet, { shell = 0.38, rim = false, edge = false, base = false })
		local part = if pane then nil else ownPart(cast, "block")
		if part then
			part.Color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.3)
		end
		if pane or part then
			table.insert(slats, { part = part, pane = pane, u = (i - 0.5) / slatCount })
		end
	end
	local horiz = flat(F - P)
	local hdir = horiz.Unit
	element(cast, function(t)
		local grow = outQuad((t - r) / math.max(0.04, c - r))
		local f = ramp(t, hold, collapse + 0.2)
		for _, sl in slats do
			if t >= r and sl.u <= grow then
				local b = P + unit * span * sl.u
				local fl = Vector3.new(b.X, floorY, b.Z)
				local h = math.max(0.2, b.Y - floorY - 1.5)
				if sl.pane then
					SoftPane.Place(sl.pane, fl, hdir:Cross(UP), horiz.Magnitude / slatCount + 0.4, h, 1 - f)
				else
					sl.part.Size = Vector3.new(0.2, h, horiz.Magnitude / slatCount + 0.4)
					sl.part.CFrame = CFrame.lookAt(fl + UP * (h / 2), fl + UP * (h / 2) + hdir)
					sl.part.Transparency = 0.38 + 0.62 * f
				end
			elseif sl.pane then
				SoftPane.Hide(sl.pane)
			else
				sl.part.CFrame = PARK
			end
		end
		return t < tU
	end)
	-- A self-lit deep plum backdrop stands at the lane's far end behind the beam's foot, so the impact reads against dark.
	-- G05: a Neon RimDisc (kit, Y its thickness) in place of the Neon Cylinder disc; the Cylinder is the fallback.
	local backdropDisc = acquire(cast, "RimDisc", { color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.45), size = Vector3.one, transparency = 1 })
	if backdropDisc then
		backdropDisc.Part.Material = NEON
	end
	local backdrop = if backdropDisc then nil else ownPart(cast, "disc")
	if backdrop then
		backdrop.Color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.45)
	end
	element(cast, function(t)
		if backdropDisc then
			local u = outQuad(lin(t, r, c + 0.1))
			local f = ramp(t, hold, tU)
			local back = Vector3.new(F.X, floorY, F.Z) + dir * 1.5 + UP * 11
			local d = 22 * u + 0.1
			if t >= r then
				backdropDisc:SetSize(Vector3.new(d, 0.4, d))
				-- the disc's Y (thickness) along the lane, as the Cylinder's X was; RimDisc pivots 0.052/0.164 below centre
				backdropDisc:PivotTo(CFrame.fromMatrix(back, UP, dir) * CFrame.new(0, -0.4 * 0.052 / 0.164, 0))
				backdropDisc:SetTransparency(0.15 + 0.85 * f)
			else
				backdropDisc:SetTransparency(1)
			end
		elseif backdrop then
			local u = outQuad(lin(t, r, c + 0.1))
			local f = ramp(t, hold, tU)
			local back = Vector3.new(F.X, floorY, F.Z) + dir * 1.5 + UP * 11
			backdrop.Size = Vector3.new(0.4, 22 * u + 0.1, 22 * u + 0.1)
			backdrop.CFrame = if t >= r then CFrame.fromMatrix(back, dir, UP, dir:Cross(UP)) else PARK
			backdrop.Transparency = 0.15 + 0.85 * f
		end
		return t < tU
	end)
	-- Far end (contact): the Tier 2 set piece, a spotlight star 16 tall with five swinging stage lights and the bloom.
	local tip = floorAt(cast, Vector3.new(F.X, floorY, F.Z))
	local bigStar = acquire(cast, "StarBurst", { color = lemon, size = Vector3.new(1, 0.93489, 0.12488) * 16 })
	local spots = {}
	for i = 1, (if reduced then 3 else 5) do
		local h = acquire(cast, "BeamCylinder", { color = if i % 2 == 0 then pal.saturated else lemon, transparency = 0.15, size = Vector3.new(1.1, 26, 1.1) })
		if h then
			table.insert(spots, { h = h, i = i })
		end
	end
	element(cast, function(t)
		local up = outBack((t - c) / 0.1)
		local f = ramp(t, hold, tU)
		local on = t >= c
		if bigStar then
			local s = 16 * up
			bigStar:SetSize(Vector3.new(1, 0.93489, 0.12488) * math.max(0.1, s))
			show(bigStar, CFrame.lookAt(tip + UP * (s * 0.47), tip + UP * (s * 0.47) - dir) * CFrame.Angles(0, 0, (t - c) * 1.5), if on then 1 - f else 0)
		end
		for _, s in spots do
			local n = #spots
			local a = (-50 + 100 * (s.i - 1) / math.max(1, n - 1)) + 14 * math.sin((t - c) * 4 + s.i)
			local d = CFrame.fromAxisAngle(dir, rad(a)) * UP
			local len = 26 * outQuad((t - c) / 0.12)
			beamTo(s.h, tip, tip + d * len, 1.1, if on then 0.85 * (1 - f) else 0)
		end
		return t < tU
	end)
	at(cast, c, function()
		burst(cast, "Energy", "Starburst", { at = tip + UP * 8, size = 18, color = { emissive = lemon } })
		burst(cast, LIB, "CoilBloom", { at = tip, size = 50, flat = false, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(F, -unit), size = 12, color = { emissive = pal.core } })
	end)
	for i, f in { 0.35, 0.7 } do
		at(cast, c + 0.33 * i, function()
			burst(cast, "Energy", "EnergyImpact", { at = P:Lerp(F, f), size = 12, color = { emissive = pal.saturated } })
		end)
	end
	at(cast, hold, function()
		for _, f in { 0.2, 0.5, 0.8 } do
			burst(cast, "Energy", "EnergyMotes", { at = P:Lerp(F, f), size = 14, color = { emissive = lemon } })
		end
		if strip then
			pcall(Flip.Stop, strip)
		end
	end)
end

-- F: the prism and its seven blades.
function M.F(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local dir = cast.facing
	local centre = fp.origin or cast.casterFloor
	local radius = fp.radius or 16
	local P = floorAt(cast, centre + dir * 4.5)
	local H = 18
	local side = 6.6
	local circ = side / math.sqrt(3)
	cast.mainColour = GELS[5]
	-- Screech: sonic rings at the beak.
	for i, tt in { w + 0.04, w + 0.17 } do
		at(cast, tt, function()
			burst(cast, "Energy", "RingPulse", { at = cast.socket(), size = 6 + 3 * i, color = { emissive = pal.saturated } })
		end)
	end
	-- The prism: three dark plum panes with lit vertical edges and rims, rising during the screech.
	local verts = {}
	for i = 0, 2 do
		local a = rad(90 + 120 * i)
		local v = turnY(dir, 90 + 120 * i)
		local _ = a
		table.insert(verts, P + v * circ)
	end
	local panes, edges, rims = {}, {}, {}
	-- G05: each face is a GlassPane fill in SmoothPlastic plum with its two rims as the pane's top and base light lines;
	-- the vertical edges, stripes and inner flash are Neon BeamCylinders. The block build stays as the fallback.
	local prismSet = paneSet(cast, pal.dark:Lerp(pal.saturated, 0.22))
	for i = 1, 3 do
		local face = addPane(cast, prismSet, { shell = 0.1, rim = pal.accent or GELS[2], base = pal.saturated, edge = false,
			rimWidth = 0.6, baseWidth = 0.6 }, true)
		if face then
			local s1 = acquire(cast, "BeamCylinder", { color = pal.saturated, size = Vector3.one, transparency = 1 })
			local s2 = acquire(cast, "BeamCylinder", { color = pal.accent or GELS[2], size = Vector3.one, transparency = 1 })
			table.insert(panes, { face = face, a = verts[i], b = verts[i % 3 + 1], stripes = { s1, s2 } })
			local e = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.one, transparency = 1 })
			if e then
				table.insert(edges, { h = e, v = verts[i] })
			end
			continue
		end
		local pane = ownPart(cast, "block")
		if pane then
			pane.Material = PLASTIC
			pane.Color = pal.dark:Lerp(pal.saturated, 0.22)
			local s1, s2 = ownPart(cast, "block"), ownPart(cast, "block")
			if s1 then
				s1.Color = pal.saturated
			end
			if s2 then
				s2.Color = pal.accent or GELS[2]
			end
			table.insert(panes, { part = pane, a = verts[i], b = verts[i % 3 + 1], stripes = { s1, s2 } })
		end
		local e = ownPart(cast, "block")
		if e then
			e.Color = pal.core
			table.insert(edges, { part = e, v = verts[i] })
		end
		for _, top in { true, false } do
			local rim = ownPart(cast, "block")
			if rim then
				rim.Color = if top then (pal.accent or GELS[2]) else pal.saturated
				table.insert(rims, { part = rim, a = verts[i], b = verts[i % 3 + 1], top = top })
			end
		end
	end
	local innerBar = if prismSet then acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.one, transparency = 1 }) else nil
	local inner = if innerBar then nil else ownPart(cast, "block")
	if inner then
		inner.Color = pal.core
	end
	local split = c + 0.35
	element(cast, function(t)
		local rise = outBack(lin(t, w + 0.04, r - 0.02))
		local h = math.max(0.1, H * rise)
		local out_ = ramp(t, split, tU - 0.1)
		local fade = ramp(t, split + 0.1, tU)
		local shown = t >= w + 0.04
		for _, p in panes do
			local mid = (p.a + p.b) / 2
			local outward = unitFlat(mid - P)
			local m = mid + outward * 3.5 * out_
			local cf = CFrame.lookAt(m + UP * (h / 2), m + UP * (h / 2) + outward) * CFrame.Angles(rad(-18 * out_), 0, 0)
			if p.face then
				-- the tilted face: its bottom centre and normal from the block's frame (tilt about its middle kept)
				local alpha = if shown then 1 - fade else 0
				SoftPane.Place(p.face, (cf * CFrame.new(0, -h / 2, 0)).Position, cf.LookVector, side, h, alpha)
				for n, st in p.stripes do
					if st then
						local lean = if n == 1 then 14 else -14
						local scf = cf * CFrame.new((n - 1.5) * 1.8, 0, -0.22) * CFrame.Angles(0, 0, rad(lean))
						local half = scf.UpVector * (h * 0.46)
						beamTo(st, scf.Position - half, scf.Position + half, 0.7 * BAR_WIDEN * 0.75, if shown then 0.85 * (1 - fade) else 0)
					end
				end
				continue
			end
			p.part.Size = Vector3.new(side, h, 0.3)
			p.part.CFrame = if shown then cf else PARK
			p.part.Transparency = if shown then 0.1 + 0.9 * fade else 1
			-- Refraction lines across each face: a magenta and a yellow stripe, brightest at the release flash.
			for n, st in p.stripes do
				if st then
					local lean = if n == 1 then 14 else -14
					st.Size = Vector3.new(0.7, h * 0.92, 0.12)
					st.CFrame = if shown then cf * CFrame.new((n - 1.5) * 1.8, 0, -0.22) * CFrame.Angles(0, 0, rad(lean)) else PARK
					st.Transparency = if shown then 0.15 + 0.85 * fade else 1
				end
			end
		end
		local flash = ramp(t, r - 0.03, r) * (1 - ramp(t, c + 0.15, split))
		for _, e in edges do
			local outward = unitFlat(e.v - P)
			local v = e.v + outward * 3.5 * out_
			if e.h then
				e.h.Part.Color = pal.core:Lerp(pal.accent or GELS[2], 0.3 * (1 - flash))
				beamTo(e.h, v, v + UP * h, 0.8 * BAR_WIDEN, if shown then 1 - fade else 0)
				continue
			end
			e.part.Size = Vector3.new(0.8, h, 0.8)
			e.part.CFrame = if shown then CFrame.new(v + UP * (h / 2)) else PARK
			e.part.Color = pal.core:Lerp(pal.accent or GELS[2], 0.3 * (1 - flash))
			e.part.Transparency = if shown then fade else 1
		end
		for _, rim in rims do
			local mid = (rim.a + rim.b) / 2
			local outward = unitFlat(mid - P)
			local y = if rim.top then h else 0.2
			local a, b = rim.a + outward * 3.5 * out_, rim.b + outward * 3.5 * out_
			rim.part.Size = Vector3.new(0.6, 0.6, (b - a).Magnitude)
			rim.part.CFrame = if shown then CFrame.lookAt((a + b) / 2 + UP * y, b + UP * y) else PARK
			rim.part.Transparency = if shown then fade else 1
		end
		if innerBar then
			local base = P + UP * (h * 0.47 - h * 0.45)
			beamTo(innerBar, base, base + UP * math.max(0.1, h * 0.9), 1.3 * BAR_WIDEN, flash)
		end
		if inner then
			inner.Size = Vector3.new(1.3, math.max(0.1, h * 0.9), 1.3)
			inner.CFrame = if flash > 0.02 then CFrame.new(P + UP * (h * 0.47)) else PARK
			inner.Transparency = 1 - flash
		end
		return t < tU
	end)
	-- One white flash splits into seven blades thrown out to the rim of the disc (front at the rim on contact).
	at(cast, r, function()
		burst(cast, "Energy", "Starburst", { at = P + UP * 9, size = 20, color = { emissive = pal.core } })
		burst(cast, "Impact", "ShockDome", { at = P + UP * 2, size = 14, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	local blades = {}
	local count = 7
	for i = 1, count do
		local color = GELS[i]
		local h = acquire(cast, "BladeSickle", { color = color, size = Vector3.new(1, 0.04571, 0.77886) * 9.5 })
		local ray = if not reduced or i % 2 == 1 then acquire(cast, "BeamCylinder", { color = color:Lerp(pal.core, 0.35), size = Vector3.new(0.45, 1, 0.45) }) else nil
		table.insert(blades, { h = h, ray = ray, a = 360 * (i - 1) / count + 12, color = color })
	end
	local ring = acquire(cast, "ShockDisc", { color = pal.saturated, size = Vector3.new(1, 0.065, 1) * 4 })
	local ripple = if not reduced then acquire(cast, "DiscRipple", { color = pal.accent or GELS[2], transparency = 0.35, size = Vector3.new(1, 0.03, 1) * 4 }) else nil
	local plum = ownPart(cast, "disc")
	if plum then
		plum.Material = PLASTIC
		plum.Color = pal.dark
	end
	local floorC = floorAt(cast, centre)
	element(cast, function(t)
		local on = t >= r
		local outU = outQuad(lin(t, r, c))
		local fade = ramp(t, c + 0.3, tU)
		local rr = 2 + (radius - 3.2 - 2) * outU
		for _, b in blades do
			local d = turnY(dir, b.a + (t - r) * 40)
			local pos = floorC + d * rr + UP * 6.2
			local frame = CFrame.lookAt(pos, pos + d) * CFrame.Angles(rad(90), 0, 0) * CFrame.Angles(0, (t - r) * 14, 0)
			show(b.h, frame, if on then 1 - fade else 0)
			if b.ray then
				beamTo(b.ray, P + UP * 9, pos, 0.45, if on and t < c + 0.3 then 0.9 * (1 - ramp(t, c + 0.1, c + 0.3)) else 0)
			end
		end
		local dia = 2 * (2 + (radius - 2) * outU)
		if ring then
			ring:SetSize(Vector3.new(dia, 0.35, dia))
			show(ring, CFrame.new(floorC + UP * 0.05), if on then 0.6 * (1 - fade) else 0)
		end
		if ripple then
			ripple:SetSize(Vector3.new(dia * 0.85, 0.3, dia * 0.85))
			show(ripple, CFrame.new(floorC + UP * 0.08), if on then 0.35 * (1 - fade) else 0)
		end
		if plum then
			if on then
				plum.Size = Vector3.new(0.15, dia * 0.95, dia * 0.95)
				plum.CFrame = CFrame.new(floorC + UP * 0.04) * CFrame.Angles(0, 0, math.pi / 2)
				plum.Transparency = 0.45 + 0.55 * fade
			else
				plum.CFrame = PARK
			end
		end
		return t < tU
	end)
	at(cast, c, function()
		for i = 1, (if reduced then 3 else 6) do
			local d = turnY(dir, 60 * i)
			burst(cast, "Energy", "SparkShower", { at = floorC + d * (radius - 3) + UP * 5, size = 8, color = { emissive = GELS[i] } })
		end
	end)
end

-- R: three stacked arcs sweep the fan.
local WAVE_FRONT = 0.48245 -- WaveFront: front distance from the pivot (curvature centre on the floor) per unit of scale

function M.R(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local dir = unitFlat(fp.direction or cast.facing)
	local origin = floorAt(cast, fp.origin or cast.casterFloor)
	local radius = fp.radius or 32
	local sweep = (fp.sweep and fp.sweep.duration) or 0.45
	local endAt = c + sweep
	cast.mainColour = pal.saturated
	local layers = {
		{ y = 0, color = pal.saturated }, -- low
		{ y = 7, color = pal.core }, -- middle: the white-hot leading band
		{ y = 14, color = pal.accent or GELS[2] }, -- high
	}
	local BAND = 7.4
	for _, L in layers do
		L.h = acquire(cast, "WaveFront", { color = L.color, size = Vector3.new(1, BAND, 0.33558) })
		if not reduced then
			L.ghost = acquire(cast, "WaveFront", { color = L.color, transparency = 0.5, size = Vector3.new(1, BAND * 0.7, 0.33558) })
		end
		-- Wind-up: three small arcs gather stacked in front of the caster (the chord tuned).
		L.tuner = acquire(cast, "CrescentThin", { color = L.color, size = Vector3.new(1, 0.01915, 0.43152) * 3 })
	end
	element(cast, function(t)
		local gather = ramp(t, w, r)
		local sweepU = lin(t, c, endAt)
		local after = ramp(t, endAt, tU)
		for i, L in layers do
			-- tuner: hovering arcs at the socket, stacked, during the wind-up
			if L.tuner then
				local p = cast.casterFloor + dir * 2.5 + UP * (1.5 + i * 1.6)
				L.tuner:SetSize(Vector3.new(1, 0.01915, 0.43152) * (1.5 + 2.5 * gather))
				show(L.tuner, CFrame.lookAt(p, p + dir) * CFrame.new(0, 0, 0.6), if t < r then gather else 0)
			end
			local front = math.max(2.5, radius * sweepU)
			local s = front / WAVE_FRONT
			local rise = 6 * after
			local y = L.y + rise
			if L.h then
				L.h:SetSize(Vector3.new(s, BAND * (1 - 0.5 * after), 0.33558 * s))
				show(L.h, CFrame.lookAt(origin + UP * y, origin + UP * y + dir), if t >= r then 1 - after else 0)
			end
			if L.ghost then
				local lag = math.max(2, radius * lin(t - 0.07, c, endAt))
				local gs = lag / WAVE_FRONT
				L.ghost:SetSize(Vector3.new(gs, BAND * 0.7, 0.33558 * gs))
				show(L.ghost, CFrame.lookAt(origin + UP * y, origin + UP * y + dir), if t >= c then 0.5 * (1 - after) else 0)
			end
		end
		return t < tU
	end)
	at(cast, r - 0.02, function()
		burst(cast, "Energy", "MuzzleFlare", { at = CFrame.lookAlong(cast.socket(), dir), size = 9, color = { emissive = pal.accent or GELS[2] } })
	end)
	-- The dark layer: plum smoke shed along the travelling front.
	local steps = if reduced then 2 else 4
	for i = 1, steps do
		local u = i / steps
		at(cast, c + sweep * u, function()
			for _, a in { -45, 0, 45 } do
				local p = origin + turnY(dir, a) * radius * u * 0.86
				burst(cast, "Impact", "SmokeLinger", { at = p + UP * 3, size = 12, passes = { "dark" }, color = { dark = pal.dark } })
			end
			burst(cast, "Energy", "SparkShower", { at = origin + dir * radius * u * 0.9 + UP * 10, size = 9, color = { emissive = pal.core } })
		end)
	end
	-- The print: a thin magenta arc lies on the floor where the front stopped.
	local print_ = acquire(cast, "CrescentThin", { color = pal.saturated, transparency = 0.3, size = Vector3.new(1, 0.01915, 0.43152) })
	element(cast, function(t)
		if print_ then
			local s = (radius - 1.5) / 0.56577 -- CrescentThin front: (0.34973 + 0.21605) per unit
			print_:SetSize(Vector3.new(s, 0.25, 0.43152 * s))
			show(print_, CFrame.lookAt(origin + UP * 0.1, origin + UP * 0.1 + dir), if t >= endAt then 0.7 * (1 - ramp(t, endAt + 0.2, tU)) else 0)
		end
		return t < tU
	end)
end

-- Q: the dark stage, tile floor, eight lasers and the mirror ball.
function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local w, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local first = (fp.parts and fp.parts[1]) or fp
	local centre = floorAt(cast, first.origin or cast.casterFloor)
	local radius = first.radius or 34.5
	local dir = cast.facing
	local ticks = {}
	for _, part in cast.parts do
		if not part.echo then
			table.insert(ticks, part.at)
		end
	end
	table.sort(ticks)
	local final = ticks[#ticks] or (c + 2.05)
	cast.finalAt = final
	cast.mainColour = pal.saturated
	-- The dark stage: a deep plum disc settles over the floor during the wind-up.
	local stage = ownPart(cast, "disc")
	if stage then
		stage.Material = NEON
		stage.Color = pal.dark:Lerp(Color3.new(0, 0, 0), 0.45)
	end
	element(cast, function(t)
		if stage then
			local u = ramp(t, w + 0.05, w + 0.55)
			local f = ramp(t, final + 0.45, tU)
			local d = 2 * (radius - 0.6) * (0.2 + 0.8 * outQuad(u))
			stage.Size = Vector3.new(0.18, d, d)
			stage.CFrame = if u > 0 then CFrame.new(centre + UP * 0.05) * CFrame.Angles(0, 0, math.pi / 2) else PARK
			stage.Transparency = 0.03 + 0.97 * f
		end
		return t < tU
	end)
	-- The tile floor: lit squares in a checkerboard (world-aligned to the cast's facing), lighting outward from the
	-- caster during the wind-up, changing colour on every beat, flashing white on the final beat.
	local grid = if reduced then 9 else 6
	local tile = grid * 0.86
	local tiles = {}
	local rightV = right(dir)
	local cells = math.floor((radius - 3) / grid)
	for i = -cells, cells do
		for j = -cells, cells do
			if (i + j) % 2 == 0 then
				local off = dir * (i * grid) + rightV * (j * grid)
				local dist = off.Magnitude
				if dist + tile * 0.71 <= radius - 0.5 then
					local part = ownPart(cast, "block")
					if part then
						table.insert(tiles, { part = part, p = centre + off, d = dist, i = i, j = j, behind = math.clamp(-i * grid / 12, 0, 1) })
					end
				end
			end
		end
	end
	local beats = { w + 0.6, ticks[1] or c, ticks[2] or c + 0.5, ticks[3] or c + 1, ticks[4] or c + 1.5 }
	element(cast, function(t)
		local wave = lin(t, w + 0.55, r) * (radius + 2)
		local beat = 0
		for b, bt in beats do
			if t >= bt then
				beat = b
			end
		end
		local flash = ramp(t, final - 0.02, final + 0.02) * (1 - ramp(t, final + 0.1, final + 0.4))
		local f = ramp(t, final + 0.3, tU)
		for _, tl in tiles do
			local lit = tl.d <= wave
			if lit then
				local idx = (tl.i * 3 + tl.j * 5 + beat * 3) % #GELS + 1
				local pulse = 0.5 + 0.5 * math.max(0, math.sin((t - c) * math.pi * 4 + tl.d * 0.2))
				tl.part.Size = Vector3.new(tile, 0.16, tile)
				tl.part.CFrame = CFrame.lookAt(tl.p + UP * 0.14, tl.p + UP * 0.14 + dir)
				tl.part.Color = GELS[idx]:Lerp(pal.dark, 0.25 * (1 - pulse)):Lerp(pal.core, flash)
				tl.part.Transparency = 1 - (0.75 - 0.3 * (1 - pulse) * (1 - flash)) * (1 - 0.5 * tl.behind) * (1 - f)
			else
				tl.part.CFrame = PARK
			end
		end
		return t < tU
	end)
	-- The light shaft and the mirror ball: the shaft climbs from the floor to 56; the ball assembles at the top and is
	-- lowered to hang at 17 in front of the caster by the release, where the default camera holds it through the peak.
	local B = floorAt(cast, centre + dir * 18)
	local shaftCore = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(1, 1, 1) })
	local shaftSheath = acquire(cast, "BeamCylinder", { color = pal.saturated, transparency = 0.4, size = Vector3.new(3, 1, 3) })
	local ball = acquire(cast, "SphereHex", { color = Color3.fromRGB(236, 228, 255), outline = true, outlineColor = pal.dark, size = Vector3.new(1, 1, 1) * 9 })
	local ballCore = acquire(cast, "SphereShell", { color = pal.saturated, size = Vector3.new(1, 0.99905, 1) * 7.4 })
	local glints = {}
	for i = 1, (if reduced then 3 else 6) do
		local g = acquire(cast, "StarBurst", { color = if i % 2 == 0 then (pal.accent or GELS[2]) else pal.core, size = Vector3.new(1, 0.93489, 0.12488) * 2.2 })
		if g then
			table.insert(glints, { h = g, i = i })
		end
	end
	local lampPart, light = lamp(cast, pal.saturated, 46)
	local SHAFT_TOP = 56
	local HANG = 14.5
	element(cast, function(t)
		local climb = outQuad(lin(t, w + 0.12, w + 0.5))
		local form = outBack(lin(t, w + 0.4, w + 0.68))
		local lower = smooth(lin(t, w + 0.68, r))
		local f = ramp(t, final + 0.3, tU)
		local lift = ramp(t, final + 0.25, tU) * 14
		local top = B + UP * (SHAFT_TOP * climb)
		local shaftOp = if t >= w + 0.12 then 1 - f else 0
		beamTo(shaftCore, B, top, 1, shaftOp)
		beamTo(shaftSheath, B, top, 3, shaftOp * 0.6)
		local y = (50 - (50 - HANG) * lower) + lift + 0.4 * math.sin(t * 3)
		local pulse = 0
		for _, bt in ticks do
			pulse = math.max(pulse, 1 - ramp(math.abs(t - bt), 0, 0.12))
		end
		local finalPulse = ramp(t, final - 0.03, final) * (1 - ramp(t, final + 0.15, final + 0.5))
		local size = 9 * form * (1 + 0.1 * pulse + 0.35 * finalPulse)
		local cpos = B + UP * y
		if ball then
			ball:SetSize(Vector3.new(1, 1, 1) * math.max(0.1, size))
			show(ball, CFrame.new(cpos) * CFrame.Angles(0, t * 1.6, 0), if form > 0.01 then 1 - f else 0)
		end
		if ballCore then
			ballCore:SetSize(Vector3.new(1, 0.99905, 1) * math.max(0.1, size * 0.82))
			show(ballCore, CFrame.new(cpos), if form > 0.01 then (0.7 + 0.3 * finalPulse) * (1 - f) else 0)
		end
		for _, g in glints do
			local a = t * 2.2 + g.i * (math.pi * 2 / #glints)
			local p = cpos + Vector3.new(math.cos(a), 0.35 * math.sin(a * 2), math.sin(a)) * (size * 0.55)
			local cam = Workspace.CurrentCamera
			local look = if cam then (cam.CFrame.Position - p).Unit else -dir
			local twinkle = 0.5 + 0.5 * math.sin(t * 17 + g.i * 2)
			show(g.h, CFrame.lookAt(p, p + look) * CFrame.Angles(0, 0, t * 4), if form > 0.3 then twinkle * (1 - f) else 0)
		end
		if lampPart then
			lampPart.CFrame = CFrame.new(cpos)
			light.Brightness = (if t >= r then 3 + 3 * pulse + 4 * finalPulse else 2 * form) * (1 - f)
		end
		return t < tU
	end)
	-- Eight lasers, 50 long, leave the crest rising at about 46 degrees (floor reach ~35, within law 10's 10%) and turn
	-- for 2 s: four clockwise, four counter-clockwise, crossing and uncrossing; they retract on the final beat.
	local lasers = {}
	for i = 1, 8 do
		local color = GELS[i]
		local core = acquire(cast, "BeamCylinder", { color = color:Lerp(pal.core, 0.55), size = Vector3.new(0.55, 1, 0.55) })
		local sheath = if not reduced or i % 2 == 1 then acquire(cast, "BeamCylinder", { color = color, transparency = 0.25, size = Vector3.new(1.8, 1, 1.8) }) else nil
		table.insert(lasers, { core = core, sheath = sheath, i = i, base = 45 * (i - 1), dirSign = if i % 2 == 0 then -1 else 1 })
	end
	element(cast, function(t)
		local out_ = outQuad(lin(t, r, c))
		local retract = ramp(t, final, final + 0.12)
		local len = 50 * out_ * (1 - retract)
		local tau = math.max(0, t - c)
		local o = cast.crestPoint()
		for _, L in lasers do
			local yaw = L.base + L.dirSign * (75 * tau + 12 * math.sin(tau * 2.4 + L.i))
			local pitch = 46 + 4 * math.sin(tau * 3.1 + L.i * 0.8)
			local hd = turnY(dir, yaw)
			local d = (hd * math.cos(rad(pitch)) + UP * math.sin(rad(pitch))).Unit
			-- Lasers swinging back over the follow camera stop short of it (edge-on they would fill the screen).
			local toward = math.max(0, -hd:Dot(dir))
			local myLen = len * (1 - 0.5 * toward)
			local on = t >= r and len > 0.3
			local shimmer = 0.85 + 0.15 * math.sin(t * 30 + L.i)
			beamTo(L.core, o, o + d * myLen, 0.55 * shimmer, if on then 1 else 0)
			beamTo(L.sheath, o, o + d * myLen, 1.8, if on then 0.75 * shimmer else 0)
		end
		return t < final + 0.2
	end)
	at(cast, r, function()
		burst(cast, "Energy", "Starburst", { at = cast.crestPoint() + UP * 1.5, size = 14, color = { emissive = pal.saturated } })
		for i = 1, (if reduced then 3 else 6) do
			local d = turnY(dir, 60 * i + 30)
			burst(cast, "Impact", "SmokeLinger", { at = centre + d * (radius * 0.75) + UP * 4, size = 18, passes = { "dark" }, color = { dark = pal.dark } })
		end
	end)
	-- The final beat: a thousand spots land across the field at once from the ball.
	local spots = {}
	local rnd = rngFor(cast, 77)
	for i = 1, (if reduced then 14 else 36) do
		local part = ownPart(cast, "block")
		if part then
			local a = rnd:NextNumber(0, math.pi * 2)
			local rr = (radius - 1.5) * math.sqrt(rnd:NextNumber(0.02, 1))
			table.insert(spots, { part = part, p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * rr, color = GELS[(i % #GELS) + 1], ph = rnd:NextNumber(0, 6) })
		end
	end
	local throws = {}
	for i = 1, (if reduced then 6 else 14) do
		local h = acquire(cast, "BeamCylinder", { color = GELS[(i % #GELS) + 1]:Lerp(pal.core, 0.4), size = Vector3.new(0.3, 1, 0.3) })
		if h then
			table.insert(throws, { h = h, to = spots[((i * 5) % math.max(1, #spots)) + 1] })
		end
	end
	element(cast, function(t)
		local on = t >= final
		local f = ramp(t, final + 0.25, tU)
		for _, s in spots do
			if on then
				local tw = 0.6 + 0.4 * math.sin(t * 20 + s.ph)
				s.part.Size = Vector3.new(0.9, 0.12, 0.9)
				s.part.CFrame = CFrame.new(s.p + UP * 0.3)
				s.part.Color = s.color:Lerp(pal.core, 0.4)
				s.part.Transparency = 1 - tw * (1 - f)
			else
				s.part.CFrame = PARK
			end
		end
		local ballPos = B + UP * HANG
		for _, th in throws do
			local to = th.to and th.to.p or centre
			beamTo(th.h, ballPos, to + UP * 0.3, 0.3, if on and t < final + 0.18 then 1 - ramp(t, final + 0.06, final + 0.18) else 0)
		end
		return t < tU
	end)
	at(cast, final, function()
		burst(cast, LIB, "SpotScatter", { at = centre + UP * 0.25, size = 74, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, LIB, "SpotScatter", { at = centre + UP * 0.3, size = 66, flat = true, passes = { "emissive" }, color = { emissive = pal.accent or GELS[2] } })
		burst(cast, "Energy", "Starburst", { at = B + UP * HANG, size = 34, color = { emissive = pal.core } })
	end)
end

-- Showtime: each echo part fires a second beam in the other colour, from the casting socket to the part's footprint
-- (for a disc around the caster, a ring of short beams), on the part's own server time.
local function partFootprint(cast, part)
	local fp = cast.fp
	if fp.parts then
		return fp.parts[cast.sourceIndex(part)] or fp.parts[1]
	end
	return fp
end

local function secondBeams(cast)
	local pal = cast.palette
	local main = cast.mainColour or pal.saturated
	local other = if (main.R > 0.9 and main.G > 0.6) then pal.saturated else (pal.accent or GELS[2])
	local reduced = qualityOf(cast) == "Reduced"
	local done = {}
	for _, part in cast.parts do
		if part.echo and type(part.at) == "number" then
			local fp = partFootprint(cast, part)
			local key = string.format("%.2f", part.at)
			if fp and not done[key] then
				done[key] = true
				stats.secondBeams += 1
				local d = unitFlat(fp.direction or cast.facing)
				local targets = {}
				local centred = fp.kind == "disc" and flat((fp.origin or cast.casterFloor) - cast.casterFloor).Magnitude < 3
				if centred then
					local n = if reduced then 3 else 6
					for i = 1, n do
						table.insert(targets, (fp.origin or cast.casterFloor) + turnY(d, 360 * i / n + 30) * (fp.radius or 16) * 0.8)
					end
				elseif fp.kind == "lane" then
					table.insert(targets, fp.origin + d * (fp.length or 50) * 0.9)
				elseif fp.kind == "fan" then
					table.insert(targets, fp.origin + d * (fp.radius or 24) * 0.8)
				else
					table.insert(targets, fp.origin or cast.casterFloor)
				end
				local wide = cast.slot == "E" or cast.slot == "Q"
				local t0, t1 = part.at - 0.05, part.at + 0.3
				local beams = {}
				for _, p in targets do
					local pt = floorAt(cast, p) + UP * (if centred then 3 else 2.5)
					table.insert(beams, {
						p = pt,
						core = acquire(cast, "BeamCylinder", { color = pal.core, size = Vector3.new(1, 1, 1) }),
						sheath = acquire(cast, "BeamCylinder", { color = other, transparency = 0.2, size = Vector3.new(1, 1, 1) }),
					})
				end
				element(cast, function(t)
					local u = outQuad(lin(t, t0, part.at))
					local f = ramp(t, part.at + 0.12, t1)
					local from = cast.socket()
					for _, b in beams do
						local to = from:Lerp(b.p, u)
						local op = if t >= t0 then 1 - f else 0
						beamTo(b.core, from, to, if wide then 1.6 else 0.7, op)
						beamTo(b.sheath, from, to, if wide then 5 else 2.4, op * 0.8)
					end
					return t < t1
				end)
				at(cast, part.at, function()
					for _, b in beams do
						burst(cast, "Energy", "Starburst", { at = b.p, size = if wide then 14 else 8, color = { emissive = other } })
					end
				end)
			end
		end
	end
end

-- ── The showtime dance floor (one per owner per client) ────────────────────────────────────────
local showFree = {}

local function showPart()
	local part = table.remove(showFree)
	if not part then
		if not (showFolder and showFolder.Parent) then
			showFolder = getFolder("S15Showtime")
		end
		part = newPart("block", showFolder)
		part.Material = NEON
	end
	return part
end

local function openShow(userId, info, reduced)
	if type(info) ~= "table" or type(info.untilAt) ~= "number" then
		return
	end
	local s = shows[userId]
	if s then
		s.untilAt = math.max(s.untilAt, info.untilAt)
		return
	end
	stats.shows += 1
	shows[userId] = { startedAt = info.startedAt or serverNow(), untilAt = info.untilAt, tiles = {}, reduced = reduced }
end

local function closeShow(userId)
	local s = shows[userId]
	if not s then
		return
	end
	for _, tl in s.tiles do
		tl.part.CFrame = PARK
		table.insert(showFree, tl.part)
	end
	shows[userId] = nil
end

local function stepShows(now)
	for userId, s in shows do
		if now > s.untilAt + 0.4 then
			closeShow(userId)
			continue
		end
		local owner = Players:GetPlayerByUserId(userId)
		local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			continue
		end
		local grid = if s.reduced then 4.5 else 3.6
		local reach = if s.reduced then 8 else 11
		local floor = floorAt(nil, root.Position - UP * 3)
		local cx, cz = math.floor(floor.X / grid + 0.5), math.floor(floor.Z / grid + 0.5)
		local cells = math.ceil(reach / grid)
		local open = ramp(now, s.startedAt, s.startedAt + 0.3) * (1 - ramp(now, s.untilAt - 0.3, s.untilAt + 0.3))
		local beat = math.floor(now * 4)
		local used = 0
		for i = -cells, cells do
			for j = -cells, cells do
				local p = Vector3.new((cx + i) * grid, floor.Y, (cz + j) * grid)
				local d = flat(p - floor).Magnitude
				if d <= reach then
					used += 1
					local tl = s.tiles[used]
					if not tl then
						tl = { part = showPart() }
						s.tiles[used] = tl
					end
					local idx = ((cx + i) * 3 + (cz + j) * 7 + beat) % #GELS + 1
					local edge = 1 - ramp(d, reach - 3, reach)
					local chase = if (cx + i + cz + j + beat) % 2 == 0 then 1 else 0.45
					tl.part.Size = Vector3.new(grid * 0.86, 0.12, grid * 0.86)
					tl.part.CFrame = CFrame.new(p + UP * 0.08)
					tl.part.Color = GELS[idx]
					tl.part.Transparency = 1 - 0.6 * open * edge * chase * warnFactor(p)
				end
			end
		end
		for n = #s.tiles, used + 1, -1 do
			local tl = table.remove(s.tiles, n)
			tl.part.CFrame = PARK
			table.insert(showFree, tl.part)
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
	for _, set in cast.paneSets or {} do
		pcall(SoftPane.End, set)
	end
	cast.paneSets = nil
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
	local partsInfo = k.parts or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		palette = {
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(255, 250, 236),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(255, 46, 170),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(58, 16, 66),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(255, 214, 40),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId or KIT_ID,
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
		showtime = type(k.hook) == "table" and k.hook.showtime or nil,
	}
	cast.reduced = qualityOf(cast) == "Reduced"
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	local dirSource = fp.direction or (fp.parts and fp.parts[1] and fp.parts[1].direction) or (typeof(payload.aim) == "Vector3" and (payload.aim - origin))
	cast.facing = unitFlat(dirSource or -Vector3.zAxis, -Vector3.zAxis)
	cast.model = companion(cast.userId, KIT_ID)
	local primaries = 0
	for _, part in partsInfo do
		if not part.echo then
			primaries += 1
		end
	end
	cast.sourceIndex = function(part)
		return if part.echo then part.index - primaries else part.index
	end
	-- Sockets: the pet's CastOrigin (beak) and crest tip on its own casts; the avatar's right hand on manual casts.
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model.Parent and model:FindFirstChild("CastOrigin", true)
			socket = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2.5)
	end
	cast.headPoint = function()
		local owner = Players:GetPlayerByUserId(cast.userId)
		local head = owner and owner.Character and owner.Character:FindFirstChild("Head")
		return if head then head.Position else cast.socket() + UP * 2
	end
	cast.crestPoint = function()
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model.Parent and (model:FindFirstChild("CrestTip", true) or model:FindFirstChild("Crest", true))
			if bone and bone:IsA("Bone") then
				return bone.TransformedWorldCFrame.Position
			end
		end
		return cast.socket()
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	if cast.showtime then
		openShow(cast.userId, cast.showtime, cast.reduced)
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			warn("[S15] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	if cast.showtime then
		local ok, err = pcall(secondBeams, cast)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
			warn("[S15] second beam: " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live companion per frame: the newest active cast that names it owns the cast performance; every S15
-- companion also carries the crest term (the hook) between casts.
local companionList, listedAt = {}, -1
local function s15Companions()
	local now = os.clock()
	if now - listedAt > 1 then
		listedAt = now
		table.clear(companionList)
		local companions = Workspace:FindFirstChild("EchowingCompanions")
		for _, model in companions and companions:GetChildren() or {} do
			if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
				table.insert(companionList, model)
			end
		end
	end
	return companionList
end

local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if not cast.ended then
			local model = cast.model
			if model and model.Parent then
				local current = owner[model]
				if not current or cast.k.windupAt > current.k.windupAt then
					owner[model] = cast
				end
			end
		end
	end
	local any = false
	for _, model in s15Companions() do
		if model.Parent then
			local out = {}
			local cast = owner[model]
			if cast then
				local fn = Perform[cast.slot]
				if fn then
					fn(cast, clockOf(cast), out)
				end
			end
			crestTerm(model, out)
			if next(out) then
				local rig = liveRig(model)
				if rig then
					any = true
					applyPose(rig, out)
				end
			end
		end
	end
	if any and next(owner) then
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
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
					warn("[S15] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S15] element: " .. tostring(alive))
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

local MESHES = {
	"BeamCylinder", "HelixCoil", "StarBurst", "Shard", "FeatherBlade", "BladeSickle", "ShockDisc", "DiscRipple",
	"CrescentThin", "WaveFront", "HelixRibbon", "SphereHex", "SphereShell",
}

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
	-- The pet performance is written just before render, after PetController's pose (Character + 2). The crest term
	-- runs for every S15 companion while the overhaul is on, so the crest tracks the hook between casts.
	RunService:BindToRenderStep("CoilcrestCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if enabled() then
			local ok, err = pcall(performPets)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
		if next(shows) then
			local ok, err = pcall(stepShows, serverNow())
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
		{ "Energy", "MuzzleFlare" }, { "Energy", "Starburst" }, { "Energy", "ChargeOrb" }, { "Energy", "RingPulse" },
		{ "Energy", "BeamStrip" }, { "Energy", "EnergyImpact" }, { "Energy", "EnergyMotes" }, { "Energy", "SparkShower" },
		{ "Impact", "DustSkirt" }, { "Impact", "ShockDome" }, { "Impact", "SmokeLinger" },
	}
	if COIL then
		for _, effect in { "CoilBloom", "SpotScatter" } do
			if COIL[effect] then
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
	local out = { stats = table.clone(stats), casts = {}, shows = 0, library = COIL ~= nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, showtime = cast.showtime ~= nil })
	end
	for _ in shows do
		out.shows += 1
	end
	return out
end

-- Cost of one live re-pose (the Q stance: every channel) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S15 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.2, contactAt = 1.3, tailUntil = 4.65 }, finalAt = 3.35 }
	local deltas = {}
	Perform.Q(fake, 2.0, deltas)
	crest(deltas, 0.5, 0)
	n = n or 200
	local t0 = os.clock()
	for _ = 1, n do
		applyPose(rig, deltas)
	end
	local each = (os.clock() - t0) / n * 1e6
	return { microsPerPet = each, fivePets = each * 5 }
end

-- Studio: command-bar and MCP code run in a separate VM. The game's copy publishes a BindableFunction on the local
-- player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("CoilcrestStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "CoilcrestStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n)
			elseif command == "poseProbe" then
				-- Studio: the crest level and the channel angles this module would add to each S15 companion now.
				local out = {}
				for _, model in s15Companions() do
					local deltas = {}
					crestTerm(model, deltas)
					local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
					local row = { crest = crestValue(owner), rig = liveRig(model) ~= nil, channels = {} }
					for name, cf in deltas do
						local _, angle = cf:ToAxisAngle()
						row.channels[name] = math.deg(angle)
					end
					out[model.Name] = row
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
