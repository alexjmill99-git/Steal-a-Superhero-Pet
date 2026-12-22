--!nonstrict
-- S04 Zipjack species hero layers (pet ability overhaul, Phase 4 batch 1). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S04.luau (Super speed, hook Afterimages). Template: S13 (skinned body-plan seam).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S04". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Zipjack's own:
-- the hero shapes (kick blades, the backflip lens, the slipstream wake wall and crest, the turnstile vanes and wind
-- ring, the two running rabbits and the sonic clap, the track of light, the dust wall, thirty rim afterimages and the
-- sonic boom cone), the species Niagara layers (S04ZipjackNiagara, library "Zipjack", plus the shared Impact and
-- Energy libraries), the hook's frozen copies, and the pet's performance.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15),
-- never on a real-time net, so the gate tool's Director holds keep their layers (batch 1, G19). Pooled geometry is
-- acquired under the castId and quality; endCast releases it. Every species part fades through
-- GroundReaction.WarningFactor each frame (law 11), including the frozen copies.
--
-- Rig: ZipjackRig (skinned, BodyPlanPose profile S04, model forward -Z, L = -X). Performance channels are bone names.
-- On the live pet the deltas multiply onto profile.drives (the S13 seam: model-pivot basis, as PetController setBone).
-- Frozen copies and the runner are clones of the live pet whose bones this module writes absolutely (a clone drops
-- Bone.Transform; vfx-authoring.md helper), with SpeciesId and OwnerUserId removed. E and Q hide the live pet and
-- run a solid runner clone along the dash and the rim; the live pet reappears at the end of the cast.
-- The avatar's body belongs to the universal avatar cast clip: no avatar joint is posed here.
--
-- Hook (Afterimages): ground Mark CastVerbs from `plant at="lane"` (E, R) carry each copy's id and floor point; a
-- frozen posed copy stands there for its lifetime. Q's `detonate planted="Afterimage"` targets make each copy kick.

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
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local KIT_ID = "S04"
local LIB = "Zipjack"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Zipjack.
local ZIP = nil
do
	local mine = VfxFolder:FindFirstChild("S04ZipjackNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Zipjack = Library.Zipjack or entries
			ZIP = entries
		end
	end
end
Species.Library = ZIP

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local copies = {} -- hook afterimages: id -> copy
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	ghosts = 0, peakGhosts = 0, copies = 0, kicks = 0, errors = 0, lastError = nil,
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

-- Law 11 (lead's batch-1 finding, pattern from baseline-A S13): every frame, after the elements have posed this cast,
-- each pooled mesh and own part whose centre lies inside a live enemy warning and whose bottom is below floor + 4
-- keeps at most GroundReaction's warning opacity. Elements set the unfaded value each frame; a part its element left
-- alone gets its unfaded value back first. The column is tested no lower than the floor, because WarningFactor
-- ignores points more than 3 studs under the warning floor while a rising or sinking shape still shows its top.
-- Clones (runner, trail ghosts, copies) fade in placeClone at their floor point.
local LAW11_LOW = 6 -- wider than the probe's floor + 4, so a shape riding just above it still fades
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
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
		stats.law11Faded = (stats.law11Faded or 0) + 1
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
		stats.law11Faded = (stats.law11Faded or 0) + 1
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

-- ── Folder and own parts (wake streak lines, lamps) ──────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S04Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S04Fx"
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
		part.Shape = if shape == "ball" then Enum.PartType.Ball else Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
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
		local light = part:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = false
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
	-- The pool's real-time expiry is only a leak guard: endCast on the cast clock releases everything (G19).
	opts.lifetime = 120
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (ZIP and ZIP[effect]) then
		return nil
	end
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- Place a handle with an opacity (0..1) faded by any live enemy warning at `p` (law 11).
local function show(h, cf, opacity, p)
	if not h then
		return
	end
	if opacity <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - opacity) -- law11Pass fades it inside live warnings after every element ran
	local _ = p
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
	light.Color, light.Range, light.Shadows, light.Brightness, light.Enabled = color, range or 50, false, 0, true
	light.Parent = part
	return part, light
end

-- ── Scheduler: events fire once at their time; elements update until they return false ──────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

-- A vertical crescent facing along d (the camera sees its face from behind the caster): mesh X stands up, its thin
-- axis lies along d and it bulges to `side` (+1 right, -1 left). `front` is the floor point under the blade.
local function crescentFrame(front, d, height, side, lift)
	local vx = if side >= 0 then UP else -UP
	local vz = vx:Cross(d)
	local centre = front + UP * (height * 0.5 + (lift or 0.2)) - right(d) * side * (0.36 * height)
	return CFrame.fromMatrix(centre, vx, d, vz)
end

-- ── Rig: channels are ZipjackRig bone names ──────────────────────────────────────────────────────
local CHANNELS = {
	"Body", "Head", "EarL", "EarR", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR",
	"HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR",
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones with the same model-pivot basis PetController's setBone uses, so the deltas (model space, nose along -Z, right
-- +X) compose onto whatever BodyPlanPose wrote this frame. `live` multiplies onto driven bones; a clone writes them.
local function buildRig(model, live)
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
	if live then
		local species = model:GetAttribute("SpeciesId") or KIT_ID
		local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
		for _, name in (profile and profile.drives) or {} do
			driven[name] = true
		end
	end
	local rig = { map = {}, bones = bones, scale = model:GetScale(), live = live }
	for _, name in CHANNELS do
		local bone = bones[name]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[name] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[name] == true }
		end
	end
	rig.cast = bones.CastOrigin
	rig.ground = bones.GroundFX
	return rig
end

local function applyPose(rig, deltas)
	for name, entry in rig.map do
		local d = deltas[name]
		if d then
			if d.Position.Magnitude > 0 then
				d = CFrame.new(d.Position * rig.scale) * d.Rotation
			end
			local l = entry.inv * d * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * l
			else
				entry.bone.Transform = l
			end
		elseif not rig.live then
			entry.bone.Transform = CFrame.identity
		end
	end
end

local rigCache = setmetatable({}, { __mode = "k" })
local function liveRig(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local rig = buildRig(model, true)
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

-- ── Performances (model-space deltas per channel; +X pitch lifts the nose and swings a leg forward) ──────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

-- Bound gait at phase `ph` (radians): fronts and hinds swing in opposite phase, the spine flexes and the ears lie flat.
local function gait(out, ph, amount)
	local s = math.sin(ph)
	local c = math.cos(ph)
	addTo(out, "Body", T(0, 0.35 * math.abs(s) * amount, 0) * A(8 * c * amount, 0, 0))
	addTo(out, "FrontL", A(55 * s * amount))
	addTo(out, "FrontR", A(48 * s * amount))
	addTo(out, "FrontLowerL", A(-30 * math.max(0, -s) * amount))
	addTo(out, "FrontLowerR", A(-30 * math.max(0, -s) * amount))
	addTo(out, "HindL", A(-60 * s * amount))
	addTo(out, "HindR", A(-52 * s * amount))
	addTo(out, "HindLowerL", A(30 * math.max(0, s) * amount))
	addTo(out, "HindLowerR", A(30 * math.max(0, s) * amount))
	addTo(out, "HindPawL", A(25 * s * amount))
	addTo(out, "HindPawR", A(25 * s * amount))
	addTo(out, "EarL", A(78 * amount, 0, -6 * amount))
	addTo(out, "EarR", A(78 * amount, 0, 6 * amount))
	addTo(out, "Head", A(-6 * amount))
end

-- Double hind kick (afterimage strike): back arched, both hinds driven out behind.
local function kickPose(out, amount)
	addTo(out, "Body", A(-22 * amount))
	addTo(out, "HindL", A(-95 * amount))
	addTo(out, "HindR", A(-95 * amount))
	addTo(out, "HindLowerL", A(45 * amount))
	addTo(out, "HindLowerR", A(45 * amount))
	addTo(out, "HindPawL", A(40 * amount))
	addTo(out, "HindPawR", A(40 * amount))
	addTo(out, "FrontL", A(-25 * amount))
	addTo(out, "FrontR", A(-25 * amount))
	addTo(out, "Head", A(18 * amount))
	addTo(out, "EarL", A(60 * amount))
	addTo(out, "EarR", A(60 * amount))
end

local Perform = {}

-- M1: beats 1-2 a hind kick (left, then right), beat 3 a rear-up axe stomp, beat 4 a backflip with both hinds out.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA)
	local strike = ramp(t, rA - 0.03, rA + 0.06)
	local recover = ramp(t, cA + 0.12, tU)
	local a = load * (1 - strike)
	local s = strike * (1 - recover)
	if beat == 1 or beat == 2 then
		local side = if beat == 1 then "L" else "R"
		local other = if beat == 1 then "R" else "L"
		local yaw = if beat == 1 then -1 else 1
		addTo(out, "Body", T(0, -0.25 * a, 0) * A(-8 * a - 16 * s, 10 * yaw * (a + s), 6 * yaw * s))
		addTo(out, "Hind" .. side, A(32 * a - 92 * s))
		addTo(out, "HindLower" .. side, A(-34 * a + 46 * s))
		addTo(out, "HindPaw" .. side, A(-20 * a + 38 * s))
		addTo(out, "Hind" .. other, A(10 * (a + s)))
		addTo(out, "FrontL", A(-12 * s))
		addTo(out, "FrontR", A(-12 * s))
		addTo(out, "Head", A(-6 * a + 12 * s, -14 * yaw * s, 0))
		addTo(out, "EarL", A(20 * a + 50 * s))
		addTo(out, "EarR", A(20 * a + 50 * s))
	elseif beat == 3 then
		addTo(out, "Body", T(0, 0.9 * a, 0.3 * a) * A(34 * a - 22 * s))
		addTo(out, "FrontL", A(72 * a - 34 * s))
		addTo(out, "FrontR", A(66 * a - 34 * s))
		addTo(out, "FrontLowerL", A(-40 * a))
		addTo(out, "FrontLowerR", A(-40 * a))
		addTo(out, "HindL", A(-30 * a))
		addTo(out, "HindR", A(-30 * a))
		addTo(out, "Head", A(-12 * a - 16 * s))
		addTo(out, "EarL", A(-18 * a + 40 * s))
		addTo(out, "EarR", A(-18 * a + 40 * s))
	else
		-- Backflip: crouch, then a full backward rotation about the hips with both hinds kicking out at the apex.
		local flip = ramp(t, rA - 0.1, rA + 0.24)
		local arc = math.sin(math.pi * flip)
		local kick = ramp(t, rA - 0.02, rA + 0.08) * (1 - ramp(t, rA + 0.2, rA + 0.34))
		local crouch = load * (1 - ramp(t, rA - 0.1, rA))
		addTo(out, "Body", T(0, -0.45 * crouch + 2.6 * arc * (1 - recover), 0) * A(360 * flip - 10 * crouch))
		addTo(out, "HindL", A(36 * crouch - 100 * kick))
		addTo(out, "HindR", A(36 * crouch - 100 * kick))
		addTo(out, "HindLowerL", A(-36 * crouch + 50 * kick))
		addTo(out, "HindLowerR", A(-36 * crouch + 50 * kick))
		addTo(out, "HindPawL", A(40 * kick))
		addTo(out, "HindPawR", A(40 * kick))
		addTo(out, "FrontL", A(40 * arc))
		addTo(out, "FrontR", A(40 * arc))
		addTo(out, "EarL", A(70 * arc + 30 * crouch))
		addTo(out, "EarR", A(70 * arc + 30 * crouch))
	end
end

-- E: a deep coil (ears flat), a full-stretch sprint through the dash, then a braking skid with the forelegs braced.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local coil = ramp(t, wA, rA - 0.04) * (1 - ramp(t, rA - 0.04, rA + 0.02))
	local sprint = ramp(t, rA - 0.04, rA + 0.03) * (1 - ramp(t, cA - 0.04, cA + 0.1))
	local skid = ramp(t, cA - 0.05, cA + 0.1) * (1 - ramp(t, tU - 0.55, tU))
	addTo(out, "Body", T(0, -0.55 * coil + 0.2 * sprint - 0.2 * skid, 0.3 * coil) * A(-8 * coil - 10 * sprint + 16 * skid))
	addTo(out, "HindL", A(38 * coil - 72 * sprint + 12 * skid))
	addTo(out, "HindR", A(38 * coil - 66 * sprint + 12 * skid))
	addTo(out, "HindLowerL", A(-40 * coil + 30 * sprint))
	addTo(out, "HindLowerR", A(-40 * coil + 30 * sprint))
	addTo(out, "HindPawL", A(-24 * coil + 34 * sprint))
	addTo(out, "HindPawR", A(-24 * coil + 34 * sprint))
	addTo(out, "FrontL", A(-16 * coil + 74 * sprint + 46 * skid))
	addTo(out, "FrontR", A(-16 * coil + 66 * sprint + 46 * skid))
	addTo(out, "FrontLowerL", A(-24 * sprint - 10 * skid))
	addTo(out, "FrontLowerR", A(-24 * sprint - 10 * skid))
	addTo(out, "Head", A(-12 * coil + 8 * sprint + 10 * skid))
	addTo(out, "EarL", A(72 * coil + 84 * sprint + 30 * skid))
	addTo(out, "EarR", A(72 * coil + 84 * sprint + 30 * skid))
end

-- F: one heel planted (left hind), three turns on it with the other legs flung out and the ears splayed.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local plant = ramp(t, wA, rA) * (1 - ramp(t, cA + 0.4, tU))
	local spin = ramp(t, rA - 0.06, cA + 0.36)
	local out_ = math.sin(math.pi * clamp((t - (rA - 0.06)) / (cA + 0.42 - rA), 0, 1))
	addTo(out, "Body", T(0, -0.15 * plant, 0) * A(0, -1080 * spin, 14 * out_) * A(-6 * plant))
	addTo(out, "HindL", A(14 * plant))
	addTo(out, "HindPawL", A(-18 * plant))
	addTo(out, "HindR", A(-46 * out_, 0, 34 * out_))
	addTo(out, "HindLowerR", A(30 * out_))
	addTo(out, "FrontL", A(30 * out_, 0, -40 * out_))
	addTo(out, "FrontR", A(30 * out_, 0, 40 * out_))
	addTo(out, "Head", A(10 * out_))
	addTo(out, "EarL", A(30 * plant, 0, -50 * out_))
	addTo(out, "EarR", A(30 * plant, 0, 50 * out_))
end

-- R: it rears up with the forepaws wide, claps them together as the two rabbits cross, then drops back down.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local rear = ramp(t, wA, rA) * (1 - ramp(t, cA + 0.45, tU - 0.2))
	local cross = cA + 0.18
	local clap = ramp(t, cross - 0.08, cross) * (1 - ramp(t, cross + 0.12, cross + 0.4))
	addTo(out, "Body", T(0, 0.9 * rear, 0.4 * rear) * A(46 * rear))
	addTo(out, "HindL", A(-38 * rear))
	addTo(out, "HindR", A(-38 * rear))
	addTo(out, "HindLowerL", A(20 * rear))
	addTo(out, "HindLowerR", A(20 * rear))
	addTo(out, "FrontL", A(44 * rear, 0, -30 * rear + 36 * clap))
	addTo(out, "FrontR", A(44 * rear, 0, 30 * rear - 36 * clap))
	addTo(out, "Head", A(-18 * rear - 10 * clap))
	addTo(out, "EarL", A(-16 * rear + 40 * clap))
	addTo(out, "EarR", A(-16 * rear + 40 * clap))
end

-- The Q runner (and the E runner): gallop while `run`, a sliding skid, three foot taps, then an upright stance.
local function runnerPose(t, out, run, skid, tap, proud)
	local ph = t * 26
	gait(out, ph, run)
	addTo(out, "Body", T(0, -0.25 * skid, 0) * A(20 * skid, 0, -12 * skid))
	addTo(out, "FrontL", A(50 * skid))
	addTo(out, "FrontR", A(50 * skid))
	addTo(out, "HindL", A(18 * skid))
	addTo(out, "HindR", A(18 * skid))
	local taps = math.max(0, math.sin(tap * math.pi * 3))
	addTo(out, "HindR", A(16 * taps * (1 - skid)))
	addTo(out, "HindPawR", A(-28 * taps))
	addTo(out, "Head", A(14 * proud))
	addTo(out, "EarL", A(-14 * proud))
	addTo(out, "EarR", A(-14 * proud))
end

-- ── Clones: the runner and the frozen copies ─────────────────────────────────────────────────────
local templates = setmetatable({}, { __mode = "k" }) -- live model -> { solid = Model, ghost = Model, feet, height }

local function strip(c)
	c:SetAttribute("SpeciesId", nil)
	c:SetAttribute("OwnerUserId", nil)
	for _, d in c:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("GuiBase") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Highlight")
			or d:IsA("Trail") or d:IsA("Sound") or d:IsA("AnimationController") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.LocalTransparencyModifier = 0
			if not d:IsA("MeshPart") then
				d.Transparency = 1
			end
		end
	end
	for _, b in c:GetDescendants() do
		if b:IsA("Bone") then
			b.Transform = CFrame.identity
		end
	end
end

local function templateFor(model)
	local cached = templates[model]
	if cached then
		return cached
	end
	local solid = model:Clone()
	strip(solid)
	local ghost = solid:Clone()
	for _, d in ghost:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		elseif d:IsA("MeshPart") then
			d.Material = NEON
			d.Transparency = 0.4
		end
	end
	local pivot = solid:GetPivot()
	local groundBone = solid:FindFirstChild("GroundFX", true)
	local feet = if groundBone and groundBone:IsA("Bone") then pivot.Position.Y - groundBone.WorldPosition.Y else 0
	local _, size = solid:GetBoundingBox()
	cached = { solid = solid, ghost = ghost, feet = feet, height = size.Y, scale = solid:GetScale() }
	templates[model] = cached
	return cached
end

local liveGhosts = {}
-- Clones are pooled per live pet, kind and scale (a skinned clone plus ScaleTo is the costly step, so Q's thirty copies
-- and the trail ghosts reuse parked clones after the first cast). A clone writes every channel absolutely when posed.
local function newClone(cast, kind, scale, color)
	local model = cast.model
	if not model or not model.Parent then
		return nil
	end
	local ok, tpl = pcall(templateFor, model)
	if not ok or not tpl then
		return nil
	end
	scale = scale or 1
	local key = kind .. ":" .. string.format("%.2f", scale)
	tpl.pool = tpl.pool or {}
	tpl.pool[key] = tpl.pool[key] or {}
	local free = tpl.pool[key]
	local g = free and table.remove(free)
	if not g or not g.model.Parent then
		local c = (if kind == "solid" then tpl.solid else tpl.ghost):Clone()
		if math.abs(scale - 1) > 1e-3 then
			c:ScaleTo(tpl.scale * scale)
		end
		local parts = {}
		for _, d in c:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(parts, d)
			end
		end
		c:PivotTo(PARK)
		c.Parent = getFolder()
		g = { model = c, parts = parts, rig = buildRig(c, false), feet = tpl.feet * scale, height = tpl.height * scale, kind = kind, key = key, tpl = tpl }
		stats.ghosts += 1
	end
	g.dead = false
	g.base = if kind == "solid" then 0 else 0.4
	if kind ~= "solid" then
		for _, part in g.parts do
			part.Color = color or cast.palette.saturated
		end
	end
	liveGhosts[g] = true
	local n = 0
	for _ in liveGhosts do
		n += 1
	end
	stats.peakGhosts = math.max(stats.peakGhosts, n)
	return g
end

local function freeClone(g)
	if g and not g.dead then
		g.dead = true
		liveGhosts[g] = nil
		if g.highlight then
			g.highlight:Destroy()
			g.highlight = nil
		end
		g.model:PivotTo(PARK)
		g.lastCf = nil
		for _, part in g.parts do
			part.Transparency = 1
		end
		local free = g.tpl.pool[g.key]
		if g.model.Parent and #free < 40 then
			table.insert(free, g)
		else
			g.model:Destroy()
		end
	end
end

-- Stand a clone on the floor point `p`, facing `d`. Law 11: each part fades by the warning under its own centre, tested
-- no lower than the floor, so a copy standing across a warning edge fades the part that is inside.
local function placeClone(g, p, d, opacity, lift)
	if not g or g.dead then
		return
	end
	local cf = CFrame.lookAt(p + UP * (g.feet + (lift or 0)), p + UP * (g.feet + (lift or 0)) + d)
	if g.lastCf ~= cf then
		g.model:PivotTo(cf) -- a standing copy is moved once, not every frame (crowd frame time)
		g.lastCf = cf
	end
	for _, part in g.parts do
		local c = part.Position
		local f = warnFactor(Vector3.new(c.X, math.max(p.Y, math.min(c.Y, p.Y + 3)), c.Z))
		local tr = 1 - (1 - g.base) * opacity * f
		if g.kind == "solid" and opacity >= 0.999 and f >= 0.999 then
			tr = 0
		end
		if part.Transparency ~= tr then
			part.Transparency = tr
		end
	end
end

local function poseClone(g, deltas)
	if g and not g.dead and g.rig then
		applyPose(g.rig, deltas)
	end
end

local function setLiveHidden(cast, hidden)
	local model = cast.model
	if not model or not model.Parent then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
	cast.liveHidden = hidden
end

-- ── Hook copies (Afterimages) ────────────────────────────────────────────────────────────────────
local COPY_LIFE = 4
local function poseRunning(g, ph)
	local out = {}
	gait(out, ph, 1)
	poseClone(g, out)
end

-- A planted copy: a frozen mid-stride rabbit, mint, a little taller than the pet, with a slow pulse and a fade.
local function placeCopy(cast, id, position, lifetime, facing, ph)
	if copies[id] then
		return copies[id]
	end
	local g = newClone(cast, "ghost", 1.15, cast.palette.saturated)
	if not g then
		return nil
	end
	poseRunning(g, ph or 1.2)
	local copy = { id = id, g = g, position = position, facing = facing, born = serverNow(), expires = serverNow() + (lifetime or COPY_LIFE), palette = cast.palette }
	copies[id] = copy
	stats.copies += 1
	return copy
end

local function stepCopies(now)
	for id, copy in copies do
		if copy.kick then
			local u = clamp((now - copy.kick.at) / 0.42, 0, 1)
			local out = {}
			kickPose(out, ramp(u, 0, 0.25))
			poseClone(copy.g, out)
			local p = copy.position + copy.kick.dir * (3.5 * outQuad(u / 0.3))
			placeClone(copy.g, p, -copy.kick.dir, 1 - ramp(u, 0.45, 1))
			if u >= 1 then
				freeClone(copy.g)
				copies[id] = nil
			end
		elseif now >= copy.expires then
			freeClone(copy.g)
			copies[id] = nil
		else
			local age = now - copy.born
			local opacity = ramp(age, 0, 0.12) * (1 - ramp(now, copy.expires - 0.5, copy.expires)) * (0.85 + 0.15 * math.sin(age * 9))
			placeClone(copy.g, copy.position, copy.facing, opacity)
		end
	end
end

-- A copy kicks toward `centre` (Q's field): it turns its back, drives both hinds out and shatters into a flash.
local function kickCopy(cast, copy, centre)
	local dir = unitFlat(centre - copy.position, copy.facing)
	copy.kick = { at = serverNow(), dir = dir }
	stats.kicks += 1
	local pal = cast.palette
	local p = copy.position
	burst(cast, "Impact", "SpeedCone", { at = p + UP * 2.5, direction = dir, size = 14, color = { emissive = pal.core, dark = pal.dark } })
	burst(cast, "Energy", "EnergyImpact", { at = p + dir * 5 + UP * 2, size = 10, color = { emissive = pal.saturated } })
	burst(cast, "Impact", "ShockRingGround", { at = p, size = 20, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

-- M1 "Wind kick": beats 1-2 throw a 9-tall air blade down the turned fan with two side blades; beat 3 slams a blade
-- down onto the target disc; beat 4 (the finisher) throws a 14-tall lens of two crescents down the short lane.
local function airBlade(cast, origin, d, reach, t0, t1, height, side, core, tailEnd)
	local pal = cast.palette
	local kk = height
	local blade = acquire(cast, "CrescentThick", { material = NEON, color = if core then pal.core else pal.saturated, size = Vector3.new(kk, 1.0, 0.4358 * kk) })
	local rim = core and acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(kk * 1.3, 0.9, 0.43152 * kk * 1.3) })
	local haze = core and acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(kk * 1.45, 1.1, 0.4358 * kk * 1.45) })
	element(cast, function(t)
		if t < t0 - 0.02 then
			return true
		end
		local u = outQuad(lin(t, t0, t1))
		local p = origin + d * (1.5 + (reach - 1.5) * u)
		local alpha = ramp(t, t0 - 0.02, t0 + 0.02) * (1 - ramp(t, t1 + 0.02, tailEnd))
		local cf = crescentFrame(p, d, kk, side)
		show(blade, cf, alpha, p)
		show(rim, cf * CFrame.new(0, 0.35, 0), alpha * 0.75, p)
		show(haze, cf * CFrame.new(0, 1.2, 0), alpha * 0.72, p)
		return t < tailEnd
	end)
end

-- The kick's swipe: a horizontal crescent of wind (white core over a mint rim and a teal haze) sweeping across the fan
-- from `fromDeg` to `toDeg` off the aim, 3.5 studs up so it stands clear of the floor art, its tips inside the fan.
local function swipe(cast, origin, d, width, ahead, t0, t1, tailEnd, fromDeg, toDeg, lift)
	local pal = cast.palette
	local core = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(width, 0.9, 0.4358 * width) })
	local rim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(width * 1.1, 1.2, 0.43152 * width * 1.1) })
	local haze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 1.18, 1.4, 0.4358 * width * 1.18) })
	element(cast, function(t)
		if t < t0 - 0.03 then
			return true
		end
		local u = outQuad(lin(t, t0, t1))
		local yaw = fromDeg + (toDeg - fromDeg) * u
		local dd = turnY(d, yaw)
		local alpha = ramp(t, t0 - 0.03, t0 + 0.01) * (1 - ramp(t, t1 + 0.02, tailEnd))
		local centre = origin + dd * ahead + UP * (lift or 3.6)
		local cf = CFrame.lookAt(centre, centre + dd)
		show(core, cf, alpha, centre)
		show(rim, cf * CFrame.new(0, -0.4, 0.5), alpha * 0.7, centre)
		show(haze, cf * CFrame.new(0, -0.9, 1.2), alpha * 0.62, centre)
		return t < tailEnd
	end)
end

function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local beat = cast.beat or 1
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.1
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = if beat == 4 then 9 else 6, color = { emissive = pal.core, dark = pal.dark } })
	end)
	if beat == 1 or beat == 2 then
		local side = if beat == 1 then -1 else 1
		local origin = fp.origin
		local half = (fp.angle or 120) / 2
		local reach = (fp.radius or 24) * 0.9
		airBlade(cast, origin, fp.direction, reach, c - 0.02, c + dur + 0.02, 13.5, side, true, tU)
		swipe(cast, origin, fp.direction, 27, 3.5, r - 0.01, c + dur, tU, -side * 30, side * 30, 4.8)
		if not reduced then
			swipe(cast, origin, fp.direction, 28, 8.5, r + 0.02, c + dur + 0.03, tU, -side * 18, side * 34, 7.5)
		end
		if not reduced then
			airBlade(cast, origin, turnY(fp.direction, -(half - 16)), reach * 0.94, c, c + dur + 0.04, 9, side, false, tU - 0.04)
			airBlade(cast, origin, turnY(fp.direction, half - 16), reach * 0.94, c, c + dur + 0.04, 9, side, false, tU - 0.04)
		end
		at(cast, c, function()
			burst(cast, "Impact", "SpeedCone", { at = origin + UP * 3, direction = fp.direction, size = 22, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	elseif beat == 3 then
		-- Axe kick: a 10-tall blade drops edge-down onto the target point and splits the floor ring.
		local centre, radius = fp.origin, fp.radius or 13.6
		local d = unitFlat(centre - cast.casterFloor, fp.direction)
		local blade = acquire(cast, "CrescentThin", { material = NEON, color = pal.core, size = Vector3.new(10, 0.6, 4.3) })
		local rim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(11.2, 0.75, 4.8) })
		local haze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(12, 1, 5.2) })
		local ring = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated, size = Vector3.new(4, 0.5, 4) })
		element(cast, function(t)
			local drop = outQuad(lin(t, r, c))
			local alpha = ramp(t, r - 0.03, r + 0.01) * (1 - ramp(t, c + 0.1, tU))
			local p = centre + UP * (6 * (1 - drop))
			local cf = crescentFrame(p, d, 10, 1, 0) * CFrame.Angles(0, rad(90), 0)
			show(blade, cf, alpha, centre)
			show(rim, cf * CFrame.new(0, 0.3, 0), alpha * 0.75, centre)
			show(haze, cf * CFrame.new(0, 0.9, 0), alpha * 0.5, centre)
			local g = outQuad(lin(t, c, c + 0.16))
			local size = 4 + (radius * 2 * 0.92 - 4) * g
			if ring then
				ring:SetSize(Vector3.new(size, 0.5, size))
			end
			show(ring, CFrame.new(centre + UP * 0.1), (if t >= c then 1 else 0) * (1 - ramp(t, c + 0.08, tU)), centre)
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 1, size = 12, color = { emissive = pal.core, dark = pal.dark } })
			burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.6, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	else
		-- Finisher: a lens of two 14-tall crescents (white cores, mint rims, teal haze) races down the lane.
		local origin, d = fp.origin, fp.direction
		local length = (fp.length or 42.5) * 0.92
		local t0, t1 = c - 0.02, c + dur + 0.02
		local pieces = {}
		for _, side in { -1, 1 } do
			table.insert(pieces, {
				side = side,
				core = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(33, 2.8, 0.4358 * 33) }),
				rim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(37, 2.4, 0.43152 * 37) }),
				haze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(39, 3, 0.4358 * 39) }),
			})
		end
		-- The backflip's own kick: a broad swipe at the caster (the hinds' arc) and a white ring rolling off the flip.
		swipe(cast, origin, d, 15, 4, r - 0.06, c + 0.04, tU - 0.1, 0, 0, 5.2)
		local flipRing = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(10, 1.1, 10) })
		local flipRim = acquire(cast, "RingTorus", { material = NEON, color = pal.saturated, size = Vector3.new(11.5, 1.6, 11.5) })
		element(cast, function(t)
			local u = outQuad(lin(t, r - 0.08, c + 0.2))
			local alpha = ramp(t, r - 0.1, r - 0.04) * (1 - ramp(t, c + 0.12, c + 0.4))
			local p = origin + d * (2 + 8 * u) + UP * 6.5
			local cf = CFrame.fromMatrix(p, right(d), d) * CFrame.Angles(0, rad(360 * u), 0)
			local sz = 9 + 4 * u
			if flipRing then
				flipRing:SetSize(Vector3.new(sz, 1.1, sz))
			end
			if flipRim then
				flipRim:SetSize(Vector3.new(sz * 1.15, 1.6, sz * 1.15))
			end
			show(flipRing, cf, alpha, origin)
			show(flipRim, cf, alpha * 0.6, origin)
			return t < c + 0.42
		end)
		local streak = (not reduced) and acquire(cast, "StreakSheaf", { material = NEON, color = pal.accent, size = Vector3.new(5, 2.4, 18) })
		local sweepCore = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(20, 1.8, 0.4358 * 20) })
		local sweepRim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(23, 2.2, 0.43152 * 23) })
		local shock = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated:Lerp(pal.core, 0.45), size = Vector3.new(4, 0.6, 4) })
		local shockShade = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.3, 4) })
		local laneHalf = (fp.width or 13.6) / 2
		element(cast, function(t)
			if t < r - 0.04 then
				return true
			end
			local u = outQuad(lin(t, c - 0.02, c + dur + 0.02))
			local front = 1.5 + (length - 1.5) * u
			local alpha = ramp(t, r - 0.04, r) * (1 - ramp(t, c + dur + 0.05, tU))
			-- the white sweep: a horizontal crescent of wind 8 up, carried at the lens
			local sp = origin + d * front + UP * 8
			show(sweepCore, CFrame.lookAt(sp, sp + d), alpha, sp)
			show(sweepRim, CFrame.lookAt(sp, sp + d) * CFrame.new(0, -0.5, 0.6), alpha * 0.7, sp)
			-- the ground shock: a long band under the lens path, from the flip point to the lens (inside the lane)
			local len = math.max(2, front)
			local gp = origin + d * (len * 0.5) + UP * 0.12
			if shock then
				shock:SetSize(Vector3.new((laneHalf - 0.6) * 2, 0.6, len))
			end
			if shockShade then
				shockShade:SetSize(Vector3.new((laneHalf - 0.4) * 2, 0.3, len))
			end
			show(shock, CFrame.lookAt(gp, gp + d), alpha, gp)
			show(shockShade, CFrame.lookAt(gp, gp + d) * CFrame.new(0, -0.05, 0), alpha * 0.5, gp)
			return t < tU
		end)
		element(cast, function(t)
			if t < t0 - 0.03 then
				return true
			end
			local u = outQuad(lin(t, t0, t1))
			local p = origin + d * (1.5 + (length - 1.5) * u)
			local alpha = ramp(t, t0 - 0.03, t0 + 0.02) * (1 - ramp(t, t1 + 0.05, tU))
			for _, pc in pieces do
				local cf = crescentFrame(p + right(d) * pc.side * 5.8, d, 33, pc.side, 0.2)
				show(pc.core, cf, alpha, p)
				show(pc.rim, cf * CFrame.new(0, 0.6, 0), alpha * 0.8, p)
				show(pc.haze, cf * CFrame.new(0, 1.6, 0), alpha * 0.55, p)
			end
			if streak then
				local sp = p - d * 8 + UP * 7
				show(streak, CFrame.lookAt(sp, sp + d), alpha * 0.8, p)
			end
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Impact", "SpeedCone", { at = origin + UP * 6, direction = d, size = 30, color = { emissive = pal.core, dark = pal.dark } })
			burst(cast, "Energy", "MuzzleFlare", { at = origin + d * 3 + UP * 7, size = 14, color = { emissive = pal.saturated } })
		end)
	end
end

-- The runner: a solid clone of the pet that does E's dash and Q's laps while the live pet is hidden.
local function startRunner(cast)
	if cast.runner ~= nil then
		return cast.runner or nil
	end
	local g = newClone(cast, "solid", 1, nil)
	cast.runner = g or false
	if g then
		setLiveHidden(cast, true)
	end
	return g
end

local function endRunner(cast)
	if cast.runner then
		freeClone(cast.runner)
	end
	cast.runner = false
	if cast.liveHidden then
		setLiveHidden(cast, false)
	end
end

-- Short-lived trail ghosts behind a moving rabbit (not hook copies).
local function trailGhost(cast, p, d, ph, life, color, scale)
	local g = newClone(cast, "ghost", scale or 1, color or cast.palette.saturated)
	if not g then
		return
	end
	poseRunning(g, ph)
	local t0 = clockOf(cast)
	table.insert(cast.trails, g)
	element(cast, function(t)
		local u = clamp((t - t0) / life, 0, 1)
		placeClone(g, p, d, 0.85 * (1 - u))
		if u >= 1 then
			freeClone(g)
		end
		return u < 1
	end)
end

-- E "Slipstream dash": coil, the 86-stud dash (runner + trail ghosts + one planted copy), a beat later the split wake
-- of four mint streaks and the 20-tall wind wall sweep the lane on the server clock, and where the wake catches the
-- rabbit it stands up into a 28-tall crest.
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local d = fp.direction or Vector3.zAxis
	local side = right(d)
	local origin = fp.origin
	local length = fp.length or 95
	local width = fp.width or 26
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.42
	local mv = k.movement
	local mStart = (mv and mv.start) or r
	local mFinish = (mv and mv.finish) or (r + 0.16)
	local from = (mv and mv.from) or origin
	local to = (mv and mv.to) or (origin + d * 86)
	-- The runner leaves from the pet; on a manual cast it rides beside the avatar's dash.
	local offset = if cast.casterKind == "avatar" then side * 3.5 else Vector3.zero
	local startP = cast.petFloor or (from + offset)
	local endP = floorAt(cast, to + offset)
	local midP = origin + d * (length * 0.5)
	cast.runnerFacing = d
	-- Wind-up: the runner coils where the pet stood; motes pull in and the floor scuffs.
	at(cast, k.windupAt, function()
		startRunner(cast)
	end)
	at(cast, k.windupAt + 0.05, function()
		burst(cast, "Energy", "EnergyMotes", { at = startP + UP * 2, size = 12, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustSkirt", { at = startP, size = 10, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	local trailN = if reduced then 2 else 4
	local dropped = {}
	element(cast, function(t)
		local g = cast.runner
		if not g then
			return t < tU
		end
		local u = smooth(lin(t, mStart, mFinish))
		local p = startP:Lerp(endP, u)
		p = floorAt(cast, p)
		local out = {}
		Perform.E(cast, t, out)
		poseClone(g, out)
		local fadeOut = 1 - ramp(t, tU - 0.3, tU - 0.05)
		placeClone(g, p, d, fadeOut)
		-- Trail ghosts peel off along the dash (each a frozen stride), and the hook copy stands at the lane middle.
		for i = 1, trailN do
			local f = i / (trailN + 1)
			if not dropped[i] and u >= f and t <= mFinish + 0.05 then
				dropped[i] = true
				-- kept inside the lane (law 10): the pet may start beside or behind the avatar
				local q = startP:Lerp(endP, f) - origin
				local along = clamp(q:Dot(d), 4, length - 4)
				local across = clamp(q:Dot(side), -(width / 2 - 3.5), width / 2 - 3.5)
				trailGhost(cast, floorAt(cast, origin + d * along + side * across), d, i * 1.3, 0.32 + 0.04 * i, nil, 1)
			end
		end
		if not cast.copyDropped and u >= 0.5 then
			cast.copyDropped = true
			cast.pendingCopy = placeCopy(cast, "pending:" .. tostring(cast.id), floorAt(cast, midP), COPY_LIFE, d, 2.1)
		end
		return t < tU
	end)
	-- Release: speed lines and a skid at the start, the dash streak sheaf along the path.
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "SkidDust", { at = startP, direction = -d, size = 14, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Impact", "SpeedCone", { at = startP + UP * 2.5, direction = d, size = 26, color = { emissive = pal.core, dark = pal.dark } })
	end)
	do
		local sheafs = {}
		for i = 1, (if reduced then 2 else 4) do
			local h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 2 == 0 then pal.accent else pal.core, size = Vector3.new(3, 1.6, 22) })
			table.insert(sheafs, { h = h, lat = (i - 2.5) * 1.6, hgt = 1.5 + i * 0.9 })
		end
		element(cast, function(t)
			local u = lin(t, mStart, mFinish + 0.12)
			local alpha = ramp(t, mStart - 0.01, mStart + 0.02) * (1 - ramp(t, mFinish + 0.04, mFinish + 0.22))
			for _, s in sheafs do
				local p = startP:Lerp(endP, smooth(u)) - d * 10 + side * s.lat + UP * s.hgt
				show(s.h, CFrame.lookAt(p, p + d), alpha, p)
			end
			return t < mFinish + 0.25
		end)
	end
	-- Contact: the split wake (four streaks splayed in two pairs) and the wind wall ride the sweep front.
	local lanes = if reduced then { -6.5, 6.5 } else { -9.5, -4, 4, 9.5 }
	local streaks = {}
	for i, lat in lanes do
		-- the wake line: a Neon BeamCylinder a third wider than the old block (soft-hero retrofit G05); the block without the pool
		local lineColor = if i % 2 == 0 then pal.saturated else pal.saturated:Lerp(pal.core, 0.25)
		local bar = acquire(cast, "BeamCylinder", { material = NEON, color = lineColor, size = Vector3.new(0.93, 1, 0.93) })
		local line = nil
		if not bar then
			line = ownPart(cast, "block")
			if line then
				line.Material = NEON
				line.Color = lineColor
				line.Size = Vector3.new(0.7, 0.45, 1)
			end
		end
		local head = acquire(cast, "StreakSheaf", { material = NEON, color = pal.core, size = Vector3.new(2.2, 1.4, 9) })
		table.insert(streaks, { line = line, bar = bar, head = head, lat = lat, h = 0.9 + 0.5 * (i % 2) })
	end
	local wall = acquire(cast, "WaveFront", { material = NEON, color = pal.saturated:Lerp(pal.core, 0.45), size = Vector3.new(width * 0.92, 20, 11) })
	local wallCore = acquire(cast, "WaveFront", { material = NEON, color = pal.core, size = Vector3.new(width * 0.7, 16, 8) })
	local wallHaze = acquire(cast, "WaveFront", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 0.96, 21, 12) })
	local lip = acquire(cast, "BeamCylinder", { material = NEON, color = pal.core, size = Vector3.new(3, width * 0.86, 3) })
	local lipGlow = acquire(cast, "BeamCylinder", { material = NEON, color = pal.accent, size = Vector3.new(3.2, width * 0.9, 3.2) })
	local frontAt = function(t)
		return clamp((t - c) / dur, 0, 1) * length
	end
	element(cast, function(t)
		local front = frontAt(t)
		local live = t >= r - 0.01
		local fade = 1 - ramp(t, c + dur + 0.25, tU - 0.1)
		for i, s in streaks do
			local splay = s.lat * (0.55 + 0.45 * clamp(front / length, 0, 1))
			local a = origin + side * splay + UP * s.h
			local b = origin + d * math.max(2.5, front * 0.98) + side * s.lat + UP * s.h
			local alpha = (if live then 1 else 0) * fade
			if s.bar then
				-- BeamCylinder: axis Y, pivot at its base, laid from a to b
				local len = math.max(0.2, (b - a).Magnitude)
				s.bar:SetSize(Vector3.new(0.93, len, 0.93))
				show(s.bar, CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0), 0.85 * alpha, a)
			end
			if s.line then
				local len = (b - a).Magnitude
				s.line.Size = Vector3.new(0.7, 0.45, math.max(0.2, len))
				s.line.CFrame = CFrame.lookAt(a:Lerp(b, 0.5), b)
				s.line.Transparency = 1 - 0.85 * alpha
			end
			show(s.head, CFrame.lookAt(b, b + d), alpha * (1 - ramp(t, c + dur, c + dur + 0.2)), b)
			local _ = i
		end
		local wp = floorAt(cast, origin + d * math.max(3, front * 0.97))
		local wa = (if live then 1 else 0) * (1 - ramp(t, c + dur - 0.04, c + dur + 0.08))
		-- The wall stands up behind the rabbit at release (the wake gathering), full height by contact.
		local rise = outBack(lin(t, r - 0.01, r + 0.08))
		local sink = (1 - rise) * 14
		local cf = CFrame.lookAt(wp, wp + d) * CFrame.new(0, -sink, 0)
		-- Law 8: the wake rushes past the follow camera; while it is within ~10 studs of the lens it thins to a veil.
		local camera = Workspace.CurrentCamera
		if camera then
			local along = (camera.CFrame.Position - wp):Dot(d)
			wa *= 0.15 + 0.85 * clamp(math.abs(along + 4) / 12, 0, 1)
		end
		show(wall, cf, wa * 0.62, wp)
		show(wallCore, cf * CFrame.new(0, 0, 1.4), wa * 0.85, wp) -- on the camera side of the body: the white face reads first
		show(wallHaze, cf * CFrame.new(0, 0, -1.6), wa * 0.62, wp) -- deep teal interior, the dark value on light floors
		-- A white-hot lip along the crest (the leading edge carries the brightest pixels, law 2).
		local lipBase = wp + d * 3.2 + UP * (19.2 - sink) - side * (width * 0.43)
		local lipFrame = CFrame.fromMatrix(lipBase, d, side)
		show(lip, lipFrame, wa * 0.95, wp)
		show(lipGlow, lipFrame * CFrame.new(0, -0.15, 0), wa * 0.5, wp)
		return t < tU
	end)
	-- Niagara wake along the front every ~11 studs (directional SlipWake, +U along the dash).
	local steps = if reduced then 4 else 8
	for i = 1, steps do
		local f = (i - 0.5) / steps
		at(cast, c + dur * f, function()
			local p = floorAt(cast, origin + d * (length * f * 0.97))
			if ZIP and ZIP.SlipWake then
				burst(cast, LIB, "SlipWake", { at = p, direction = d, size = 34, color = { emissive = pal.saturated, dark = pal.dark } })
			else
				burst(cast, "Impact", "SpeedCone", { at = p + UP * 4, direction = d, size = 24, color = { emissive = pal.saturated, dark = pal.dark } })
			end
			if i % 2 == 0 then
				burst(cast, "Impact", "SkidDust", { at = p, direction = d, size = 16, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end)
	end
	-- The crest: where the wake catches the rabbit it stands up 28 tall, white-hot at the lip, and breaks forward.
	local crestAt = c + dur - 0.04
	local endFloor = floorAt(cast, origin + d * (length * 0.96))
	local crest = acquire(cast, "WaveCurl", { material = NEON, color = pal.saturated, size = Vector3.new(width * 0.9, 28, 16) })
	local crestCore = acquire(cast, "WaveCurl", { material = NEON, color = pal.core, size = Vector3.new(width * 0.72, 24.5, 12.5) })
	local crestHaze = acquire(cast, "WaveCurl", { material = PLASTIC, color = pal.dark, size = Vector3.new(width * 0.95, 29.5, 17) })
	local funnel = (not reduced) and acquire(cast, "FunnelTornado", { material = NEON, color = pal.accent, size = Vector3.new(9, 26, 9) })
	element(cast, function(t)
		if t < crestAt - 0.02 then
			return true
		end
		local rise = outBack(lin(t, crestAt, crestAt + 0.12))
		local hold = 1 - ramp(t, crestAt + 0.45, tU - 0.05)
		local lean = ramp(t, crestAt + 0.3, tU) * 28
		local cf = CFrame.lookAt(endFloor, endFloor + d) * CFrame.new(0, -(1 - rise) * 12, 0) * CFrame.Angles(rad(-lean), 0, 0)
		show(crest, cf, 0.6 * hold, endFloor)
		show(crestCore, cf * CFrame.new(0, 0, -1.5), 0.75 * hold, endFloor)
		show(crestHaze, cf * CFrame.new(0, 0, 2.5), 0.45 * hold, endFloor)
		if funnel then
			funnel:Spin(9)
			show(funnel, CFrame.new(endFloor + d * 2) * CFrame.new(0, -(1 - rise) * 10, 0), 0.5 * hold, endFloor)
		end
		return t < tU
	end)
	at(cast, crestAt, function()
		burst(cast, "Impact", "ImpactFlash", { at = endFloor + UP * 6, size = 22, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = endFloor + UP * 24, size = 18, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustColumn", { at = endFloor, size = 24, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	at(cast, tU - 0.3, function()
		if cast.runner then
			burst(cast, "Energy", "EnergyMotes", { at = endP + UP * 2, size = 10, color = { emissive = pal.saturated } })
		end
	end)
	local _ = midP
end

-- F "Turnstile": heel planted, three whips of a flat 32-across wind ring with three upright 14-tall vanes riding it.
function M.F(cast)
	local k, pal = cast.k, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local fpParts = cast.fp.parts or {}
	local centre = (fpParts[1] and fpParts[1].origin) or cast.casterFloor
	local radius = (fpParts[1] and fpParts[1].radius) or 16
	local whips = {}
	for i, part in cast.parts do
		whips[i] = part.at
	end
	local spinStart, spinEnd = r - 0.06, (whips[3] or (c + 0.32)) + 0.12
	local ring = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated, size = Vector3.new(4, 1.2, 4) })
	local ringCore = acquire(cast, "ShockDisc", { material = NEON, color = pal.core, size = Vector3.new(4, 0.9, 4) })
	local spiral = acquire(cast, "SpiralDisc", { material = NEON, color = pal.saturated, size = Vector3.new(4, 0.5, 4) })
	local shade = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.3, 4) })
	local funnel = acquire(cast, "FunnelTornado", { material = NEON, color = pal.saturated, size = Vector3.new(10, 13, 10) })
	local funnelHaze = acquire(cast, "FunnelBands", { material = PLASTIC, color = pal.dark, size = Vector3.new(11, 13.5, 11) })
	local vanes = {}
	for i = 1, (if reduced then 2 else 3) do
		table.insert(vanes, {
			core = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(14, 1, 6.1) }),
			rim = acquire(cast, "CrescentThin", { material = NEON, color = if i == 2 then pal.accent else pal.saturated, size = Vector3.new(15.4, 0.8, 6.6) }),
			haze = acquire(cast, "CrescentThick", { material = PLASTIC, color = pal.dark, size = Vector3.new(16, 1.4, 7) }),
			offset = (i - 1) * (360 / (if reduced then 2 else 3)),
		})
	end
	element(cast, function(t)
		local spin = ramp(t, spinStart, spinEnd)
		local angle = -1080 * spin
		local live = ramp(t, r - 0.04, r + 0.02) * (1 - ramp(t, spinEnd + 0.05, tU))
		-- The ring snaps outward on each whip to the footprint edge (art within 10%), then settles at 0.94 r.
		local g = 0
		for _, w in whips do
			g = math.max(g, outBack(lin(t, w - 0.04, w + 0.05)))
		end
		local reach = radius * 2 * (0.3 + 0.64 * math.min(1, g))
		if ring then
			ring:SetSize(Vector3.new(reach, 1.3, reach))
		end
		if ringCore then
			ringCore:SetSize(Vector3.new(reach * 0.94, 1, reach * 0.94))
		end
		if spiral then
			spiral:SetSize(Vector3.new(reach * 0.9, 0.5, reach * 0.9))
		end
		if shade then
			shade:SetSize(Vector3.new(reach * 0.96, 0.3, reach * 0.96))
		end
		local base = CFrame.new(centre + UP * 0.12) * CFrame.Angles(0, rad(angle), 0)
		show(ring, base * CFrame.new(0, 0.4, 0), live * 0.8, centre)
		show(ringCore, base * CFrame.Angles(0, rad(30), 0) * CFrame.new(0, 0.6, 0), live * 0.6, centre)
		show(spiral, base * CFrame.Angles(0, rad(-angle * 0.5), 0) * CFrame.new(0, 0.2, 0), live * 0.5, centre)
		show(shade, base, live * 0.4, centre)
		show(funnel, base * CFrame.Angles(0, rad(angle * 0.6), 0), live * 0.42, centre)
		show(funnelHaze, base * CFrame.Angles(0, rad(-angle * 0.3), 0), live * 0.35, centre)
		for _, v in vanes do
			local a = rad(angle + v.offset)
			local dirOut = Vector3.new(math.cos(a), 0, math.sin(a))
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local p = centre + dirOut * (reach * 0.5 * 0.72)
			local cf = crescentFrame(p, tangent, 14, 1, 0)
			-- Law 8: a vane passing between the follow camera and the caster thins to a ghost.
			local camSide = clamp((dirOut:Dot(-cast.facing) - 0.35) / 0.4, 0, 1)
			local va = live * (1 - 0.8 * camSide)
			show(v.core, cf, va, p)
			show(v.rim, cf * CFrame.new(0, 0.5, 0), va * 0.8, p)
			show(v.haze, cf * CFrame.new(0, 1.4, 0), va * 0.5, p)
		end
		return t < tU
	end)
	at(cast, k.windupAt + 0.04, function()
		burst(cast, "Impact", "DustSkirt", { at = centre, size = 9, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	for i, w in whips do
		at(cast, w - 0.01, function()
			burst(cast, "Energy", "RingPulse", { at = centre + UP * 0.3, size = radius * 2, flat = true, color = { emissive = pal.saturated } })
			if not reduced or i == 2 then
				burst(cast, "Impact", "SpeedCone", { at = centre + UP * 3, direction = turnY(cast.facing, i * 120), size = 20, color = { emissive = pal.core, dark = pal.dark } })
			end
			if i == 3 then
				burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.8, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
				burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 4, size = 14, color = { emissive = pal.core, dark = pal.dark } })
			end
		end)
	end
end

-- R "Overtake": two big mint rabbits appear at the lane's ends, run at each other and cross in the middle on the clap: a
-- 28-tall vertical shock disc across the lane. They freeze there side by side (dark rims) while their Mach cones carry the
-- two sweep fronts on to the lane's ends; each leaves its frozen copy at the crossing (the hook).
function M.R(cast)
	local k, pal = cast.k, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local fpParts = cast.fp.parts or {}
	local laneA = fpParts[1] or cast.fp
	local d = laneA.direction or cast.facing
	local origin = laneA.origin or cast.casterFloor
	local length = laneA.length or 70
	local half = (laneA.width or 20) / 2
	local farEnd = origin + d * length
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.36
	local cross = c + dur * 0.5
	local mid = floorAt(cast, origin + d * (length * 0.5))
	local scale = 2.7
	local clones = {}
	at(cast, k.windupAt + 0.12, function()
		for i = 1, 2 do
			local g = newClone(cast, "ghost", scale, if i == 1 then pal.saturated else pal.saturated:Lerp(pal.accent, 0.35))
			if g then
				g.base = 0.04 -- the two runners read solid; trail ghosts and copies stay translucent
			end
			clones[i] = g
		end
		burst(cast, "Energy", "MuzzleFlare", { at = origin + d * 3 + UP * 6, size = 14, color = { emissive = pal.saturated } })
		burst(cast, "Energy", "MuzzleFlare", { at = farEnd - d * 3 + UP * 6, size = 14, color = { emissive = pal.saturated } })
	end)
	-- Each rabbit runs from its end to the crossing, arriving on the clap, and freezes there mid-stride beside the other
	-- (a posed copy with a dark palette rim), so the clap frame shows both runners and the shock disc between them.
	element(cast, function(t)
		for i = 1, 2 do
			local g = clones[i]
			if g and not g.dead then
				local u = lin(t, r, cross)
				local lat = right(d) * (if i == 1 then 4.2 else -4.2)
				local start = (if i == 1 then origin + d * 6 else farEnd - d * 6) + lat
				local stop = (if i == 1 then mid - d * 5.5 else mid + d * 5.5) + lat
				local face = if i == 1 then d else -d
				local p = floorAt(cast, start:Lerp(stop, u))
				local out = {}
				local crouch = ramp(t, k.windupAt + 0.12, r) * (1 - ramp(t, r - 0.05, r))
				addTo(out, "Body", T(0, -0.5 * crouch, 0))
				addTo(out, "HindL", A(30 * crouch))
				addTo(out, "HindR", A(30 * crouch))
				addTo(out, "EarL", A(60 * crouch))
				addTo(out, "EarR", A(60 * crouch))
				if t >= r - 0.03 then
					-- the stride freezes at the clap: the phase stops advancing at `cross`
					gait(out, math.min(t, cross) * 30 + i * 1.6, 1)
				end
				poseClone(g, out)
				if t >= cross and not g.highlight then
					local hl = Instance.new("Highlight")
					hl.FillTransparency = 1
					hl.OutlineColor = pal.dark
					hl.OutlineTransparency = 0
					hl.DepthMode = Enum.HighlightDepthMode.Occluded
					hl.Parent = g.model
					g.highlight = hl
				end
				local appear = ramp(t, k.windupAt + 0.12, k.windupAt + 0.3)
				local gone = 1 - ramp(t, tU - 0.5, tU - 0.12)
				placeClone(g, p, face, appear * gone)
				if g.highlight then
					g.highlight.OutlineTransparency = 1 - gone
				end
				if t > tU - 0.1 then
					freeClone(g)
				end
			end
		end
		return t < tU
	end)
	-- A Mach cone trails each running rabbit (its apex at the rabbit's chest, opening back along its path), and two
	-- rails of light race along the lane's edges with the two fronts (flat, inside the lane).
	local mach = {}
	for i = 1, 2 do
		mach[i] = {
			cone = acquire(cast, "ConeShock", { material = NEON, color = if i == 1 then pal.saturated else pal.saturated:Lerp(pal.accent, 0.35), size = Vector3.new(13, 17, 13) }),
			core = acquire(cast, "ConeSpeed", { material = NEON, color = pal.core, size = Vector3.new(5, 9, 5) }),
			haze = acquire(cast, "ConeShock", { material = PLASTIC, color = pal.dark, size = Vector3.new(15.5, 19, 15.5) }),
		}
	end
	-- Launch kicks: a white streak sheaf where each rabbit pushes off (release layers, law 6 burst).
	local kicks = {}
	for i = 1, 2 do
		kicks[i] = acquire(cast, "StreakSheaf", { material = NEON, color = pal.core, size = Vector3.new(4, 2.2, 14) })
	end
	element(cast, function(t)
		local a = ramp(t, r - 0.02, r + 0.01) * (1 - ramp(t, r + 0.08, r + 0.19))
		for i = 1, 2 do
			local start = if i == 1 then origin + d * 4 else farEnd - d * 4
			local face = if i == 1 then d else -d
			local p = start - face * (1 + 3 * lin(t, r, r + 0.3)) + UP * 4.8
			show(kicks[i], CFrame.lookAt(p, p - face), a, p)
		end
		return t < r + 0.32
	end)
	local gates = {}
	for i = 1, 2 do
		gates[i] = {
			ring = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(12, 1.2, 12) }),
			glow = acquire(cast, "RingTorus", { material = NEON, color = if i == 1 then pal.saturated else pal.accent, size = Vector3.new(13.5, 2.2, 13.5) }),
			haze = acquire(cast, "RingTorus", { material = PLASTIC, color = pal.dark, size = Vector3.new(15, 3, 15) }),
			scuff = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated, size = Vector3.new(8, 0.5, 8) }),
			streak = acquire(cast, "StreakSheaf", { material = NEON, color = pal.accent, size = Vector3.new(3.4, 1.8, 12) }),
		}
	end
	element(cast, function(t)
		local a = ramp(t, r - 0.03, r) * (1 - ramp(t, r + 0.08, r + 0.19)) -- gone before the clap
		local grow = 1 + 0.5 * lin(t, r, r + 0.36)
		for i = 1, 2 do
			local start = if i == 1 then origin + d * 9 else farEnd - d * 9
			local face = if i == 1 then d else -d
			local p = start + UP * 7
			local cf = CFrame.lookAt(p, p + face) * CFrame.Angles(rad(90), 0, 0)
			local gt = gates[i]
			if gt.ring then
				gt.ring:SetSize(Vector3.new(12 * grow, 1.2, 12 * grow))
			end
			if gt.glow then
				gt.glow:SetSize(Vector3.new(13.5 * grow, 2.2, 13.5 * grow))
			end
			show(gt.ring, cf, a, p)
			show(gt.glow, cf, a * 0.6, p)
			if gt.haze then
				gt.haze:SetSize(Vector3.new(15 * grow, 3, 15 * grow))
			end
			show(gt.haze, cf * CFrame.new(0, -0.8, 0), a * 0.45, p)
			-- launch scuff on the floor (inside the lane) and a yellow streak trailing the push-off
			local fp0 = start - face * 3 + UP * 0.12
			show(gt.scuff, CFrame.new(fp0), a * 0.7, fp0)
			local sp = start - face * (2 + 4 * lin(t, r, r + 0.3)) + UP * 4.6
			show(gt.streak, CFrame.lookAt(sp, sp - face), a, sp)
		end
		return t < r + 0.4
	end)
	-- light rails (soft-hero retrofit G05): the two 4.6-tall rails are Neon GlassPanes (pivot at the bottom edge's
	-- centre, plane X-Y), the two 1.2-tall rails Neon BeamCylinders a third wider; the old blocks without the pool
	local rails = {}
	for i = 1, 4 do
		local color = if i <= 2 then pal.saturated else pal.accent
		local kit = if i <= 2
			then acquire(cast, "GlassPane", { material = NEON, color = color, size = Vector3.new(1, 4.6, 0.5) })
			else acquire(cast, "BeamCylinder", { material = NEON, color = color, size = Vector3.new(1.33, 1, 1.6) })
		if kit then
			rails[i] = { kit = kit }
		else
			local rail = ownPart(cast, "block")
			if rail then
				rail.Material = NEON
				rail.Color = color
			end
			rails[i] = rail
		end
	end
	element(cast, function(t)
		local u = lin(t, r, c + dur)
		local alpha = ramp(t, r - 0.02, r + 0.02) * (1 - ramp(t, c + dur, tU - 0.15))
		local sideV = right(d)
		local u2 = lin(t, cross, c + dur)
		for i = 1, 2 do
			local start = mid
			local stop = if i == 1 then farEnd - d * 4 else origin + d * 4
			local face = if i == 1 then d else -d
			local p = start:Lerp(stop, u2)
			local m = mach[i]
			local apex = p + face * 3 + UP * 7.5
			local coneCf = CFrame.lookAt(apex, apex + face) * CFrame.Angles(rad(90), 0, 0)
			local ca = ramp(t, cross - 0.01, cross + 0.03) * (1 - ramp(t, c + dur, c + dur + 0.25)) -- fronts after the clap
			show(m.cone, coneCf, ca * 0.5, p)
			show(m.core, coneCf, ca * 0.8, p)
			show(m.haze, coneCf * CFrame.new(0, -0.8, 0), ca * 0.3, p)
		end
		for i, rail in rails do
			if rail and rail.kit then
				local fromFar = i % 2 == 0
				local lat = sideV * ((half - 0.9) * (if i <= 2 then 1 else -1))
				local a = (if fromFar then farEnd - d * 1 else origin + d * 1) + lat
				local b = a:Lerp((if fromFar then origin + d * 1 else farEnd - d * 1) + lat, u)
				local len = math.max(0.2, (b - a).Magnitude)
				local along = if (b - a).Magnitude > 1e-3 then (b - a).Unit else d
				local op = (if i <= 2 then 0.55 else 0.85) * alpha
				if i <= 2 then
					rail.kit:SetSize(Vector3.new(len, 4.6, 0.5))
					show(rail.kit, CFrame.fromMatrix(a:Lerp(b, 0.5), along, UP), op, a)
				else
					-- the low rail's 1.2 x 1.0 box: the cylinder 1.33 wide and 1.6 tall (its X and Z), laid along the lane
					local base = a + UP * 0.8 -- the 1.6 cross-section stands on the floor, as the 1.2 block did
					rail.kit:SetSize(Vector3.new(1.33, len, 1.6))
					show(rail.kit, CFrame.fromMatrix(base, UP:Cross(along).Unit, along), op, a)
				end
			elseif rail then
				local fromFar = i % 2 == 0
				local lat = sideV * ((half - 0.9) * (if i <= 2 then 1 else -1))
				local a = (if fromFar then farEnd - d * 1 else origin + d * 1) + lat
				local b = a:Lerp((if fromFar then origin + d * 1 else farEnd - d * 1) + lat, u)
				local len = math.max(0.2, (b - a).Magnitude)
				local tall = if i <= 2 then 4.6 else 1.2
				rail.Size = Vector3.new(if i <= 2 then 0.5 else 1.0, tall, len)
				rail.CFrame = CFrame.lookAt(a:Lerp(b, 0.5) + UP * (tall * 0.5), b + UP * (tall * 0.5))
				rail.Transparency = 1 - (if i <= 2 then 0.55 else 0.85) * alpha
			end
		end
		return t < tU
	end)
	at(cast, r - 0.01, function()
		for i = 1, 2 do
			local start = if i == 1 then origin + d * 4 else farEnd - d * 4
			local face = if i == 1 then d else -d
			burst(cast, "Impact", "SkidDust", { at = start, direction = -face, size = 16, color = { emissive = pal.saturated, dark = pal.dark } })
			burst(cast, "Impact", "SpeedCone", { at = start + UP * 6, direction = face, size = 26, color = { emissive = pal.core, dark = pal.dark } })
			burst(cast, "Energy", "MuzzleFlare", { at = start + UP * 7, size = 16, color = { emissive = pal.saturated } })
		end
	end)
	-- Streak lines behind each runner along the centreline (flat, inside the lane).
	local lines = {}
	for i = 1, 2 do
		local line = ownPart(cast, "block")
		if line then
			line.Material = NEON
			line.Color = if i == 1 then pal.saturated else pal.accent
		end
		lines[i] = line
	end
	element(cast, function(t)
		local u = lin(t, r, c + dur)
		local alpha = (if t >= r then 1 else 0) * (1 - ramp(t, c + dur, tU))
		for i = 1, 2 do
			local line = lines[i]
			if line then
				local a = if i == 1 then origin + d * 2 else farEnd - d * 2
				local b = (if i == 1 then origin + d * 2 else farEnd - d * 2):Lerp(if i == 1 then farEnd - d * 2 else origin + d * 2, u)
				local lat = right(d) * (if i == 1 then 1.2 else -1.2)
				local len = math.max(0.2, (b - a).Magnitude)
				line.Size = Vector3.new(0.6, 0.35, len)
				line.CFrame = CFrame.lookAt(a:Lerp(b, 0.5) + lat + UP * 0.4, b + lat + UP * 0.4)
				line.Transparency = 1 - 0.85 * alpha
			end
		end
		return t < tU
	end)
	-- The clap (the hero): a vertical shock disc 28 across standing across the lane at the crossing, facing the camera,
	-- a white-hot ring at its edge, deep teal haze discs behind it for the real dark, Mach cones fired both ways, a white
	-- column and a flat ring inside the lane.
	local disc = acquire(cast, "DiscRipple", { material = NEON, color = pal.saturated, size = Vector3.new(4, 0.6, 4) })
	local discCore = acquire(cast, "DiscRipple", { material = NEON, color = pal.core, size = Vector3.new(3, 0.5, 3) })
	local discHaze = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.5, 4) })
	local backHaze = acquire(cast, "ShockDisc", { material = PLASTIC, color = pal.dark, size = Vector3.new(4, 0.5, 4) })
	local rim = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(4, 1.8, 4) })
	local rimGlow = (not reduced) and acquire(cast, "RingTorus", { material = NEON, color = pal.accent, size = Vector3.new(4, 2.8, 4) })
	local column = acquire(cast, "BeamCylinder", { material = NEON, color = pal.core, size = Vector3.new(2.2, 28, 2.2) })
	local coneA = (not reduced) and acquire(cast, "ConeShock", { material = NEON, color = pal.saturated, size = Vector3.new(15, 20, 15) })
	local coneB = (not reduced) and acquire(cast, "ConeShock", { material = NEON, color = pal.saturated, size = Vector3.new(15, 20, 15) })
	local floorRing = acquire(cast, "ShockDisc", { material = NEON, color = pal.saturated, size = Vector3.new(4, 0.6, 4) })
	element(cast, function(t)
		if t < cross - 0.03 then
			return true
		end
		local g = outBack(lin(t, cross - 0.02, cross + 0.08))
		local fade = 1 - ramp(t, cross + 0.25, tU - 0.1)
		local dsz = 4 + 29 * g
		for _, item in { { disc, 1, 0.6 }, { discCore, 0.62, 0.5 }, { discHaze, 1.18, 0.5 }, { backHaze, 1.32, 0.5 }, { rim, 1.02, 1.8 }, { rimGlow, 1.08, 2.8 } } do
			if item[1] then
				item[1]:SetSize(Vector3.new(dsz * item[2], item[3], dsz * item[2]))
			end
		end
		local centre = mid + UP * (dsz * 0.5 + 0.1)
		-- local +Y of `upright` points back at the camera (-d): the hazes sit behind (-Y), the core and rim in front (+Y)
		local upright = CFrame.lookAt(centre, centre + d) * CFrame.Angles(rad(90), 0, 0)
		show(discHaze, upright * CFrame.new(0, -1.4, 0), fade * 0.85, mid)
		show(backHaze, upright * CFrame.new(0, -2.2, 0), fade * 0.8, mid)
		show(disc, upright, fade * 0.8, mid)
		show(discCore, upright * CFrame.new(0, 0.3, 0), fade, mid)
		show(rim, upright * CFrame.new(0, 0.5, 0), fade, mid)
		show(rimGlow, upright * CFrame.new(0, 0.2, 0), fade * 0.6, mid)
		show(column, CFrame.new(mid), fade * (1 - ramp(t, cross + 0.05, cross + 0.4)), mid)
		local push = outQuad(lin(t, cross, cross + 0.3))
		if coneA then
			local pa = mid + d * (2 + 9 * push) + UP * 7
			show(coneA, CFrame.lookAt(pa, pa + d) * CFrame.Angles(rad(-90), 0, 0), fade * 0.55, mid)
		end
		if coneB then
			local pb = mid - d * (2 + 9 * push) + UP * 7
			show(coneB, CFrame.lookAt(pb, pb - d) * CFrame.Angles(rad(-90), 0, 0), fade * 0.55, mid)
		end
		local ringSize = half * 2 * (0.3 + 0.62 * outQuad(lin(t, cross, cross + 0.2)))
		if floorRing then
			floorRing:SetSize(Vector3.new(ringSize, 0.6, ringSize))
		end
		show(floorRing, CFrame.new(mid + UP * 0.1), fade * 0.8, mid)
		return t < tU
	end)
	at(cast, cross - 0.01, function()
		if ZIP and ZIP.SonicClap then
			burst(cast, LIB, "SonicClap", { at = mid, size = 40, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "ImpactFlash", { at = mid + UP * 11, size = 30, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = mid + UP * 11, size = 16, color = { emissive = pal.accent } })
		burst(cast, "Impact", "SpeedCone", { at = mid + UP * 6, direction = d, size = 24, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "SpeedCone", { at = mid + UP * 6, direction = -d, size = 24, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = mid, size = half * 1.8, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		-- The two crossing rabbits each leave a frozen copy here (bound to the server's planted ids when they arrive).
		cast.pendingCopy = placeCopy(cast, "pendingA:" .. tostring(cast.id), floorAt(cast, mid + right(d) * 1.6), COPY_LIFE, d, 0.9)
		cast.pendingCopy2 = placeCopy(cast, "pendingB:" .. tostring(cast.id), floorAt(cast, mid - right(d) * 1.6), COPY_LIFE, -d, 2.6)
	end)
end

-- Q "Last lap": the runner runs the rim (the track of light and a 25-tall dust wall build), thirty afterimages peel off,
-- it skids to the centre and taps its foot, all thirty (and every planted copy) kick inward, and a 50-tall sonic boom
-- cone rises at the centre.
function M.Q(cast)
	local k, pal = cast.k, cast.palette
	local wA, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local fpParts = cast.fp.parts or {}
	local field = fpParts[1] or cast.fp
	local centre = floorAt(cast, field.origin or cast.casterFloor)
	local R = (field.radius or 30)
	local trackR = R * 0.9
	local boomAt = (cast.parts[2] and cast.parts[2].at) or (c + 0.3)
	local startP = cast.petFloor or cast.casterFloor
	local toStart = unitFlat(startP - centre, -cast.facing)
	local a0 = math.atan2(toStart.Z, toStart.X)
	local entry = wA + 0.12
	local lapsEnd = r - 0.04
	local laps = 2.4
	local function rimPoint(a)
		return centre + Vector3.new(math.cos(a), 0, math.sin(a)) * trackR
	end
	local function runAngle(t)
		local u = lin(t, entry, lapsEnd)
		return a0 + laps * math.pi * 2 * (u * (0.55 + 0.45 * u))
	end
	at(cast, wA, function()
		startRunner(cast)
	end)
	-- The runner: a dash out to the rim, the laps, the skid in, the taps, then it stands until the tail.
	element(cast, function(t)
		local g = cast.runner
		if not g then
			return t < tU
		end
		local p, face
		local run, skid, tap, proud = 0, 0, 0, 0
		if t < entry then
			local u = smooth(lin(t, wA, entry))
			p = startP:Lerp(rimPoint(a0), u)
			face = unitFlat(rimPoint(a0) - startP, cast.facing)
			run = u
		elseif t < lapsEnd then
			local a = runAngle(t)
			p = rimPoint(a)
			face = Vector3.new(-math.sin(a), 0, math.cos(a))
			run = 1
		else
			local a = runAngle(lapsEnd)
			local u = outQuad(lin(t, lapsEnd, c - 0.18))
			p = rimPoint(a):Lerp(centre, u)
			face = unitFlat(centre - rimPoint(a), cast.facing)
			skid = ramp(t, lapsEnd, lapsEnd + 0.06) * (1 - ramp(t, c - 0.2, c - 0.12))
			tap = lin(t, c - 0.2, c)
			proud = ramp(t, c, c + 0.3)
			cast.runnerHome = face
		end
		local out = {}
		runnerPose(t, out, run, skid, tap, proud)
		poseClone(g, out)
		placeClone(g, floorAt(cast, p), face, 1 - ramp(t, tU - 0.3, tU - 0.05))
		return t < tU
	end)
	-- Track of light: a mint torus on the rim that brightens with every lap, a white inner line and a yellow outer line.
	local track = acquire(cast, "RingTorus", { material = NEON, color = pal.saturated, size = Vector3.new(trackR * 2, 2.2, trackR * 2) })
	local trackCore = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(trackR * 2 - 1.5, 1.4, trackR * 2 - 1.5) })
	local trackOuter = (not reduced) and acquire(cast, "RingTorus", { material = NEON, color = pal.accent, size = Vector3.new(trackR * 2 + 2.6, 1.1, trackR * 2 + 2.6) })
	-- The dust wall: a whirl of stacked dust bands (teal-grey, alpha) with mint wind bands between them, climbing to 25
	-- as the laps build. Bands, not a solid crown wall, so the field stays visible through it.
	local dustBands = {}
	for band = 1, (if reduced then 2 else 4) do
		table.insert(dustBands, {
			h = acquire(cast, "RingTorus", { material = if band % 2 == 1 then PLASTIC else NEON, color = if band % 2 == 1 then pal.dark:Lerp(Color3.fromRGB(150, 160, 150), 0.4) else pal.saturated, size = Vector3.new(R * 2, 3, R * 2) }),
			k = band,
		})
	end
	element(cast, function(t)
		local build = lin(t, entry, lapsEnd)
		local live = ramp(t, entry, entry + 0.2) * (1 - ramp(t, c + 0.5, tU - 0.1))
		local cf = CFrame.new(centre + UP * 0.6)
		show(track, cf, live * (0.25 + 0.65 * build), centre)
		show(trackCore, cf * CFrame.new(0, 0.2, 0), live * (0.1 + 0.8 * build), centre)
		show(trackOuter, cf, live * 0.6 * build, centre)
		-- The dust wall rises with the laps (25 tall at the last lap), spins with the run and falls away after the kick.
		local wallUp = ramp(t, entry + 0.2, lapsEnd) * (1 - ramp(t, c + 0.1, tU - 0.2))
		local nb = #dustBands
		for _, b in dustBands do
			local hgt = 1.5 + (23.5 * b.k / nb) * wallUp
			local dia = R * 2 * (1 - 0.04 * b.k)
			if b.h then
				b.h:SetSize(Vector3.new(dia, 2.6 + 0.6 * b.k, dia))
			end
			local spin = CFrame.Angles(0, t * (if b.k % 2 == 1 then -2.5 else 3.5), 0)
			show(b.h, CFrame.new(centre + UP * hgt) * spin, (if b.k % 2 == 1 then 0.45 else 0.55) * wallUp, centre)
		end
		return t < tU
	end)
	-- Dust and wind around the rim during the laps (flipbooks follow the runner).
	local puffs = if reduced then 6 else 14
	for i = 1, puffs do
		local tt = entry + (lapsEnd - entry) * (i / (puffs + 1))
		at(cast, tt, function()
			local a = runAngle(tt)
			local p = rimPoint(a)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			burst(cast, "Impact", "SkidDust", { at = p, direction = -tangent, size = 14, color = { emissive = pal.saturated, dark = pal.dark } })
			if i % 2 == 0 then
				burst(cast, "Impact", "DustColumn", { at = p, size = 18, color = { emissive = pal.saturated, dark = pal.dark } })
			end
		end)
	end
	-- Thirty afterimages peel off along the last lap (every 12 degrees), each frozen mid-stride.
	local count = if reduced then 12 else 30
	local ghosts = {}
	local lastLapStart = lapsEnd - (lapsEnd - entry) * 0.42
	for i = 1, count do
		local tt = lastLapStart + (lapsEnd - lastLapStart) * ((i - 0.5) / count)
		at(cast, tt, function()
			local a = runAngle(tt)
			local p = floorAt(cast, rimPoint(a))
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local g = newClone(cast, "ghost", 1.2, if i % 5 == 0 then pal.saturated:Lerp(pal.accent, 0.5) else pal.saturated)
			if g then
				poseRunning(g, i * 0.9)
				table.insert(ghosts, { g = g, p = p, tangent = tangent, born = tt, i = i })
				table.insert(cast.trails, g)
			end
		end)
	end
	element(cast, function(t)
		for _, gh in ghosts do
			if not gh.g.dead then
				local inward = unitFlat(centre - gh.p, gh.tangent)
				local appear = ramp(t, gh.born, gh.born + 0.06)
				if t < c then
					placeClone(gh.g, gh.p, gh.tangent, appear * 0.9)
				else
					-- All at once: turn the back to the centre, double hind kick inward, lunge, then dissolve.
					if not gh.kicked then
						gh.kicked = true
						local out = {}
						kickPose(out, 1)
						poseClone(gh.g, out)
					end
					local lunge = outQuad(lin(t, c, c + 0.12)) * 4
					local fade = 1 - ramp(t, c + 0.35, c + 0.9)
					placeClone(gh.g, gh.p + inward * lunge, -inward, fade, 0.6 * math.sin(math.pi * lin(t, c, c + 0.2)))
					if t > c + 0.92 then
						freeClone(gh.g)
					end
				end
			end
		end
		return t < tU
	end)
	-- The kick: thirty white streaks converge on the centre, a flash on every copy, the floor inside lights up.
	local spokes = {}
	for i = 1, (if reduced then 8 else 16) do
		local a = (i / (if reduced then 8 else 16)) * math.pi * 2
		table.insert(spokes, { h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 2 == 0 then pal.core else pal.accent, size = Vector3.new(3, 1.6, 16) }), a = a })
	end
	element(cast, function(t)
		if t < c - 0.02 then
			return true
		end
		local u = outQuad(lin(t, c - 0.02, c + 0.14))
		local alpha = 1 - ramp(t, c + 0.12, c + 0.32)
		for _, s in spokes do
			local outward = Vector3.new(math.cos(s.a), 0, math.sin(s.a))
			local p = centre + outward * (trackR * (1 - 0.8 * u)) + UP * 2.4
			show(s.h, CFrame.lookAt(p, p - outward), alpha, p)
		end
		return t < c + 0.35
	end)
	at(cast, r - 0.02, function()
		burst(cast, "Impact", "SkidDust", { at = centre + toStart * trackR * 0.6, direction = -toStart, size = 18, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	at(cast, c - 0.1, function()
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 0.8, size = 8, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "RingPulse", { at = centre + UP * 0.3, size = 14, flat = true, color = { emissive = pal.accent } })
	end)
	at(cast, c, function()
		for i = 1, (if reduced then 6 else 12) do
			local a = (i / (if reduced then 6 else 12)) * math.pi * 2
			local p = rimPoint(a)
			burst(cast, "Energy", "EnergyImpact", { at = p + UP * 2, size = 9, color = { emissive = pal.saturated } })
		end
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = R * 2 * 0.95, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	-- The boom: a 50-tall spire cone (apex up) over a white core column, nested ring cones, a teal haze shell.
	local cone = acquire(cast, "ConeShock", { material = NEON, color = pal.saturated, size = Vector3.new(22, 50, 22) })
	local coneHaze = acquire(cast, "ConeShock", { material = PLASTIC, color = pal.dark, size = Vector3.new(25, 52, 25) })
	local rings = acquire(cast, "ConeRings", { material = NEON, color = pal.accent, size = Vector3.new(16, 40, 16) })
	local core = acquire(cast, "BeamCylinder", { material = NEON, color = pal.core, size = Vector3.new(2.2, 52, 2.2) })
	local baseDisc = acquire(cast, "ShockDisc", { material = NEON, color = pal.core, size = Vector3.new(4, 0.8, 4) })
	element(cast, function(t)
		if t < boomAt - 0.04 then
			return true
		end
		local rise = outBack(lin(t, boomAt - 0.03, boomAt + 0.12))
		local hold = 1 - ramp(t, boomAt + 0.5, tU - 0.05)
		local h = 50 * rise
		local apexCf = CFrame.new(centre + UP * h) * CFrame.Angles(math.pi, 0, 0)
		if cone then
			cone:SetSize(Vector3.new(22, math.max(1, h), 22))
			cone:Spin(5)
		end
		if coneHaze then
			coneHaze:SetSize(Vector3.new(25, math.max(1, h * 1.04), 25))
		end
		if rings then
			rings:SetSize(Vector3.new(16, math.max(1, h * 0.8), 16))
		end
		show(cone, apexCf, 0.6 * hold, centre)
		show(coneHaze, CFrame.new(centre + UP * (h * 1.04)) * CFrame.Angles(math.pi, 0, 0), 0.4 * hold, centre)
		show(rings, CFrame.new(centre + UP * (h * 0.8)) * CFrame.Angles(math.pi, 0, 0), 0.7 * hold, centre)
		show(core, CFrame.new(centre), (1 - ramp(t, boomAt + 0.25, boomAt + 0.9)) * rise, centre)
		local bs = 4 + 22 * outQuad(lin(t, boomAt, boomAt + 0.2))
		if baseDisc then
			baseDisc:SetSize(Vector3.new(bs, 0.8, bs))
		end
		show(baseDisc, CFrame.new(centre + UP * 0.15), (1 - ramp(t, boomAt + 0.1, boomAt + 0.6)), centre)
		return t < tU
	end)
	at(cast, boomAt - 0.02, function()
		if ZIP and ZIP.SonicBoom then
			burst(cast, LIB, "SonicBoom", { at = centre, size = ZIP.SonicBoom.studs or 64, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 4, size = 26, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = centre + UP * 48, size = 24, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustColumn", { at = centre, size = 30, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Energy", "EnergyMotes", { at = centre + UP * 20, size = 30, color = { emissive = pal.saturated } })
		local part, light = lamp(cast, pal.saturated, 60)
		if part then
			local t0 = clockOf(cast)
			element(cast, function(t)
				local u = clamp((t - t0) / 1.2, 0, 1)
				part.CFrame = CFrame.new(centre + UP * 22)
				light.Brightness = 8 * (1 - u) ^ 1.5
				light.Enabled = u < 1
				return u < 1
			end)
		end
	end)
end

-- ── Hook verbs ───────────────────────────────────────────────────────────────────────────────────
local function onVerb(payload)
	if payload.verb ~= "Mark" then
		return
	end
	local cast = casts[payload.castId]
	if not cast then
		return
	end
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId == nil and target.ground and typeof(pos) == "Vector3" and target.echo ~= nil then
			if target.phase == "detonate" then
				local copy = copies[target.echo]
				if not copy then
					-- A copy this client never drew (it joined late): stand one for the kick.
					copy = placeCopy(cast, target.echo, floorAt(cast, pos), 1, cast.facing, 1.4)
				end
				if copy and not target.skipped then
					local centre = (cast.fp.parts and cast.fp.parts[1] and cast.fp.parts[1].origin) or cast.casterFloor
					kickCopy(cast, copy, centre)
				elseif copy then
					freeClone(copy.g)
					copies[target.echo] = nil
				end
			else
				-- Bind the copy this cast drew at the crossing or the lane middle to the server's id; else draw one.
				local bound = nil
				for _, key in { "pendingCopy", "pendingCopy2" } do
					local pending = cast[key]
					if pending and not bound and copies[pending.id] == pending and flat(pending.position - pos).Magnitude < 4 then
						copies[pending.id] = nil
						pending.id = target.echo
						pending.expires = pending.born + (target.duration or COPY_LIFE)
						copies[target.echo] = pending
						cast[key] = nil
						bound = pending
					end
				end
				if not bound then
					placeCopy(cast, target.echo, floorAt(cast, pos), target.duration or COPY_LIFE, cast.facing, 1.7)
				end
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
	for _, g in cast.trails do
		freeClone(g)
	end
	table.clear(cast.trails)
	endRunner(cast)
	freeOwn(cast)
	-- A pending copy the server never confirmed (rejected or zone-skipped plant) keeps its own expiry.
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
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(255, 253, 236),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(62, 240, 170),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(14, 58, 52),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(255, 226, 40),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		events = {},
		elements = {},
		handles = {},
		own = {},
		trails = {},
		ownCount = 0,
	}
	cast.reduced = qualityOf(cast) == "Reduced"
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.facing = unitFlat((fp.direction or (typeof(payload.aim) == "Vector3" and (payload.aim - origin)) or -Vector3.zAxis), -Vector3.zAxis)
	cast.model = companion(cast.userId, cast.speciesId or KIT_ID)
	if cast.model then
		cast.petFloor = floorAt(cast, cast.model:GetPivot().Position)
	end
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model
			local bone = model and model:FindFirstChild("CastOrigin", true)
			socket = bone and bone:IsA("Bone") and bone.TransformedWorldCFrame.Position
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2)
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
			warn("[S04] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live pet per frame: the newest active cast of that pet owns its pose. Pets hidden behind a runner
-- are not posed (the runner carries the performance).
local function performPets()
	local started = os.clock()
	local owner = {}
	for _, cast in casts do
		if not cast.ended and not cast.liveHidden then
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
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
					warn("[S04] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S04] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
			if cast.liveHidden then
				setLiveHidden(cast, true) -- PetController may respawn the body; keep it hidden while the runner runs
			end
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
		if casts[payload.castId] then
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

local MESHES = {
	"CrescentThin", "CrescentThick", "StreakSheaf", "WaveFront", "WaveCurl", "FunnelTornado", "FunnelBands", "ShockDisc",
	"SpiralDisc", "DiscRipple", "BeamCylinder", "ConeShock", "ConeRings", "ConeSpeed", "RingTorus", "SphereShell",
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
	-- The pet performance is written just before render, after PetController's pose (Character + 2).
	RunService:BindToRenderStep("ZipjackCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
			-- PetController writes the body's LocalTransparencyModifier every frame (its arrival fade), so a pet that a
			-- runner replaces is hidden again here, after it.
			for _, cast in casts do
				if cast.liveHidden and not cast.ended then
					setLiveHidden(cast, true)
				end
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
		if next(copies) then
			local ok, err = pcall(stepCopies, serverNow())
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
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when
	-- it turns on; no species re-warm).
	local list = {
		{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "SkidDust" }, { "Impact", "DustSkirt" },
		{ "Impact", "DustColumn" }, { "Impact", "ShockRingGround" }, { "Energy", "EnergyImpact" }, { "Energy", "EnergyMotes" },
		{ "Energy", "MuzzleFlare" }, { "Energy", "RingPulse" }, { "Energy", "Starburst" },
	}
	if ZIP then
		for _, effect in { "SlipWake", "SonicClap", "SonicBoom" } do
			if ZIP[effect] then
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
	local out = { stats = table.clone(stats), casts = {}, copies = 0, library = ZIP ~= nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, runner = cast.runner and true or false })
	end
	for _ in copies do
		out.copies += 1
	end
	return out
end

-- Cost of one live re-pose (E sprint, 16 bones) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S04 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 0.6, contactAt = 0.88, tailUntil = 2.3 } }
	local deltas = {}
	Perform.E(fake, 0.75, deltas)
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
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("ZipjackStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "ZipjackStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n)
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
