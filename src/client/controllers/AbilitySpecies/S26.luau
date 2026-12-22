--!nonstrict
-- S26 Zephyroo species hero layers (pet ability overhaul, Phase 4 batch 3). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S26.luau (Gravity control, hook Airtime). Template: the S13 seam via S04 (skinned
-- body-plan rig, channel map, runner clone).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S26". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Zephyroo's own:
-- the hero shapes (M1's kick cones and tassel whip, F's 14-tall stop ring, R's spiral funnel and vanes, E's five bound
-- rings, arcs and gravity spout, Q's frame ribs and drifting field of bricks, slabs and loot with the pinball and the
-- slam), the tassel ribbon, the Airtime hook's downward shock ring, the species Niagara layers (S26ZephyrooNiagara,
-- library "Zephyroo", plus the shared Impact and Energy libraries), and the pet's performance.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so
-- drawn fronts meet the damage on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15),
-- never on a real-time net (batch 1, G19). Pooled geometry is acquired under the castId and quality; endCast releases
-- it. Every species part fades through GroundReaction.WarningFactor each frame (law 11), the runner per part.
--
-- Rig: ZephyrooRig (skinned, BodyPlanPose profile S26, kind hopper, model forward -Z). Performances are keyed by
-- anatomical channel (spine, head, earL/R, foreL/R, hindL/R, shinL/R, footL/R, tail, tassel ...) and CHANNEL_MAP turns
-- them into bones with weights; on the live pet they multiply onto profile.drives (the S13 seam: model-pivot basis, as
-- PetController setBone) and write the rest absolutely, reset when no cast poses them. E and Q hide the live pet and run
-- a solid runner clone (bones written absolutely, SpeciesId and OwnerUserId removed); the live pet reappears at the end.
-- The avatar's body belongs to the universal avatar cast clip: no avatar joint is posed here; its hand trails a ribbon.
--
-- Hook (Airtime): abilityKit.hook.airtime = { air, part, at, footprint } from the server op `airtime`; an in-air cast
-- draws the downward shock ring on that part's clock.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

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

local KIT_ID = "S26"
local LIB = "Zephyroo"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Zephyroo.
local ZEP = nil
do
	local mine = VfxFolder:FindFirstChild("S26ZephyrooNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Zephyroo = Library.Zephyroo or entries
			ZEP = entries
		end
	end
end
Species.Library = ZEP

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	ghosts = 0, peakGhosts = 0, airRings = 0, errors = 0, lastError = nil,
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

-- Floor probe: GroundReaction.Sample with an exclude list that skips every character and Humanoid model (players, the
-- BatEnemy-tagged enemies, Workspace.EnemyActors), the pets (EchowingCompanions, so a floor taken under a pet never lands
-- on its own mesh) and every effect folder, rebuilt at most once a second.
local CollectionService = game:GetService("CollectionService")
local FLOOR_IGNORE = { "EchowingCompanions", "EnemyActors", "EnemyWarnings", "AbilityReactionLocal", "AbilityFlipbookFx",
	"VfxMeshPool", "CastDirectorFx", "EchowingVFXLive", "FeedbackWorld", "S26Fx" }
local floorParams, floorParamsAt = nil, -math.huge
local function floorRayParams()
	local now = os.clock()
	if floorParams and now - floorParamsAt < 1 then
		return floorParams
	end
	local ignore = {}
	for _, name in FLOOR_IGNORE do
		local item = Workspace:FindFirstChild(name)
		if item then
			table.insert(ignore, item)
		end
	end
	if Workspace.CurrentCamera then
		table.insert(ignore, Workspace.CurrentCamera)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, model in CollectionService:GetTagged("BatEnemy") do
		table.insert(ignore, model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	floorParams, floorParamsAt = params, now
	return params
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3, floorRayParams())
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
-- Clones (the runner) fade in placeClone at their floor point.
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

-- ── Folder and own parts (bound arcs, frame ribs, lamps) ──────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S26Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S26Fx"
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

-- A glowing bar from a to b (soft-hero retrofit G05): a pooled BeamCylinder (pivot at its base, axis Y), a third wider
-- than the square Neon block it replaces so the round shading keeps the width on screen. Returns nil without the pool.
local BAR_WIDEN = 1.33
local function bar(cast, color, material)
	local h = acquire(cast, "BeamCylinder", { material = NEON, color = color, size = Vector3.new(1, 1, 1), transparency = 1 })
	if h and material and material ~= NEON then
		h.Part.Material = material -- a dark shade bar keeps its SmoothPlastic (set after the pool's acquire, S48)
	end
	return h
end

local function placeBar(h, a: Vector3, b: Vector3, width: number, transparency: number)
	if not h then
		return
	end
	local v = b - a
	if v.Magnitude < 0.05 or transparency >= 0.995 then
		h:SetTransparency(1)
		return
	end
	h:SetSize(Vector3.new(width * BAR_WIDEN, v.Magnitude, width * BAR_WIDEN))
	h:PivotTo(CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0))
	h:SetTransparency(transparency)
end

local function burst(cast, library, effect, opts)
	if library == LIB and not (ZEP and ZEP[effect]) then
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
-- axis lies along d and it bulges to `side` (+1 right, -1 left). `front` is the floor point under the blade (S04).
local function crescentFrame(front, d, height, side, lift)
	local vx = if side >= 0 then UP else -UP
	local vz = vx:Cross(d)
	local centre = front + UP * (height * 0.5 + (lift or 0.2)) - right(d) * side * (0.36 * height)
	return CFrame.fromMatrix(centre, vx, d, vz)
end

-- ── Rig: anatomical channels mapped to ZephyrooRig bones ──────────────────────────────────────────
-- Every performance is keyed by anatomical channel (batch 1 rule); deltas are authored at the rig's unit scale and
-- scaled with the pet (as S04). CHANNEL_MAP turns each channel into one or more
-- bones with weights; a retargeted or rebuilt rig is a map edit. A weighted channel spreads its rotation along a chain
-- (the tail curl: TailBase 0.45, TailArc 0.35, TailTip 0.2), and only the first bone of a chain takes a translation.
local CHANNEL_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	earL = { { "EarL", 1 } },
	earR = { { "EarR", 1 } },
	foreL = { { "FrontL", 1 } },
	foreR = { { "FrontR", 1 } },
	foreLowerL = { { "FrontLowerL", 1 } },
	foreLowerR = { { "FrontLowerR", 1 } },
	forePawL = { { "FrontPawL", 1 } },
	forePawR = { { "FrontPawR", 1 } },
	hindL = { { "HindL", 1 } },
	hindR = { { "HindR", 1 } },
	shinL = { { "HindLowerL", 1 } },
	shinR = { { "HindLowerR", 1 } },
	footL = { { "HindPawL", 1 } },
	footR = { { "HindPawR", 1 } },
	tail = { { "TailBase", 0.45 }, { "TailArc", 0.35 }, { "TailTip", 0.2 } },
	tassel = { { "TailEnd", 1 } },
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones with the same model-pivot basis PetController's setBone uses, so the deltas (model space, nose along -Z, right
-- +X, +pitch raises the front of a bone) compose onto whatever BodyPlanPose wrote this frame. `live` multiplies onto
-- driven bones and writes the rest absolutely (reset when no cast poses them); a clone writes every bone.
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
	local rig = { channels = {}, bones = bones, scale = model:GetScale(), live = live, touched = {} }
	for channel, list in CHANNEL_MAP do
		local entries = {}
		for i, pair in list do
			local bone = bones[pair[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				table.insert(entries, { bone = bone, w = pair[2], first = i == 1, basis = basis, inv = basis:Inverse(), driven = driven[pair[1]] == true })
			end
		end
		if #entries > 0 then
			rig.channels[channel] = entries
		end
	end
	return rig
end

local function applyPose(rig, deltas)
	local seen = {}
	for channel, entries in rig.channels do
		local d = deltas[channel]
		if d then
			for _, e in entries do
				local part = d
				if e.w < 1 then
					part = CFrame.new():Lerp(d.Rotation, e.w)
				end
				if e.first and d.Position.Magnitude > 0 then
					part = CFrame.new(d.Position * rig.scale) * part.Rotation
				elseif not e.first then
					part = part.Rotation
				end
				local l = e.inv * part * e.basis
				if e.driven and rig.live then
					e.bone.Transform = e.bone.Transform * l
				else
					e.bone.Transform = l
					seen[e.bone] = true
				end
			end
		end
	end
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
		end
	end
	rig.touched = seen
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

-- ── Performances (model-space deltas per channel; positions at unit scale) ────────────────────────────────
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

-- Time of the cast's last damaging part (the closing hop starts there).
local function lastDamage(k)
	local last = k.contactAt
	for _, p in k.parts or {} do
		last = math.max(last, p.endsAt or p.at or last)
	end
	return last
end

-- The hook's closing hop: every move ends in a hop (Airtime). A crouch, a 1.8-stud spring off both long feet with the
-- tassel trailing, and a soft catch. Runs from the last damaging part for 0.55 s.
local function closingHop(cast, t, out)
	local t0 = cast.hopAt or lastDamage(cast.k)
	local u = lin(t, t0, t0 + 0.55)
	if u <= 0 or u >= 1 then
		return
	end
	local crouch = (1 - ramp(u, 0, 0.18)) * ramp(u, 0, 0.08) + ramp(u, 0.82, 0.9) * (1 - ramp(u, 0.9, 1))
	local air = math.sin(math.pi * lin(u, 0.15, 0.85))
	addTo(out, "spine", T(0, -0.35 * crouch + 1.8 * air, 0) * A(-8 * air))
	addTo(out, "hindL", A(-22 * air + 14 * crouch))
	addTo(out, "hindR", A(-22 * air + 14 * crouch))
	addTo(out, "shinL", A(30 * air - 20 * crouch))
	addTo(out, "shinR", A(30 * air - 20 * crouch))
	addTo(out, "footL", A(-24 * air))
	addTo(out, "footR", A(-24 * air))
	addTo(out, "foreL", A(18 * air))
	addTo(out, "foreR", A(18 * air))
	addTo(out, "tail", A(-26 * air))
	addTo(out, "earL", A(30 * air))
	addTo(out, "earR", A(30 * air))
end

local Perform = {}

-- M1: beat 1 a hop and a forward kick of the right foot that whips across the fan; beat 2 a higher hop and an axe kick,
-- both feet driven down onto the target; beat 3 a full spin on the tail with the tassel whipping out at full length.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local load = ramp(t, wA, rA)
	local strike = ramp(t, rA - 0.03, rA + 0.06)
	local recover = ramp(t, cA + 0.12, tU)
	local a = load * (1 - strike)
	local s = strike * (1 - recover)
	local hop = math.sin(math.pi * clamp(lin(t, wA, cA + 0.2), 0, 1))
	if beat == 1 then
		local yaw = 40 * (lin(t, rA - 0.02, cA + 0.1) - 0.5) * 2 * s
		addTo(out, "spine", T(0, 1.2 * hop - 0.25 * a, 0) * A(-10 * a - 6 * s, 18 * a - yaw, 0))
		addTo(out, "hindR", A(-26 * a + 98 * s))
		addTo(out, "shinR", A(34 * a - 48 * s))
		addTo(out, "footR", A(20 * a - 30 * s))
		addTo(out, "hindL", A(-14 * (a + s)))
		addTo(out, "foreL", A(20 * a - 10 * s))
		addTo(out, "foreR", A(20 * a - 10 * s))
		addTo(out, "head", A(-6 * a + 10 * s, -12 * s, 0))
		addTo(out, "tail", A(-10 * a, -30 * a + 40 * s, 0))
		addTo(out, "earL", A(20 * a + 40 * s))
		addTo(out, "earR", A(20 * a + 40 * s))
	elseif beat == 2 then
		addTo(out, "spine", T(0, 2.2 * hop, 0.2 * a) * A(26 * a - 30 * s))
		addTo(out, "hindL", A(70 * a - 40 * s))
		addTo(out, "hindR", A(64 * a - 40 * s))
		addTo(out, "shinL", A(-40 * a + 20 * s))
		addTo(out, "shinR", A(-40 * a + 20 * s))
		addTo(out, "footL", A(-20 * a + 30 * s))
		addTo(out, "footR", A(-20 * a + 30 * s))
		addTo(out, "foreL", A(-30 * a))
		addTo(out, "foreR", A(-30 * a))
		addTo(out, "head", A(-14 * a - 18 * s))
		addTo(out, "tail", A(30 * a - 20 * s))
		addTo(out, "earL", A(-16 * a + 44 * s))
		addTo(out, "earR", A(-16 * a + 44 * s))
	else
		-- Tail whip: a crouch, then one full turn about the vertical through the hips with the tail flung straight out.
		local spin = ramp(t, rA - 0.06, cA + 0.18)
		local crouch = load * (1 - ramp(t, rA - 0.06, rA))
		local fling = ramp(t, rA - 0.04, rA + 0.04) * (1 - recover)
		addTo(out, "spine", T(0, -0.4 * crouch + 1.6 * math.sin(math.pi * spin), 0) * A(-12 * fling, 360 * spin, 0))
		addTo(out, "tail", A(36 * fling, 0, 0))
		addTo(out, "tassel", A(20 * fling))
		addTo(out, "hindL", A(-30 * fling))
		addTo(out, "hindR", A(-30 * fling))
		addTo(out, "shinL", A(36 * crouch))
		addTo(out, "shinR", A(36 * crouch))
		addTo(out, "foreL", A(-30 * fling, 0, -20 * fling))
		addTo(out, "foreR", A(-30 * fling, 0, 20 * fling))
		addTo(out, "earL", A(60 * fling))
		addTo(out, "earR", A(60 * fling))
	end
	closingHop(cast, t, out)
end

-- F: a spring straight up, then a dead stop: every limb locks splayed, the ears and tassel freeze mid-swing, and the body
-- shivers once as the motion leaves it as the ring; it drops on the Dive's descent.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = k.movement
	local mFinish = (mv and mv.finish) or (cA + 0.25)
	local coil = ramp(t, wA, rA) * (1 - ramp(t, rA, rA + 0.08))
	local rise = ramp(t, rA - 0.02, rA + 0.12) * (1 - ramp(t, mFinish - 0.08, mFinish + 0.05))
	local lock = ramp(t, cA - 0.08, cA - 0.02) * (1 - ramp(t, mFinish - 0.05, mFinish + 0.15))
	local shiver = if t >= cA and t < cA + 0.12 then math.sin((t - cA) * 120) * (1 - (t - cA) / 0.12) else 0
	local liftY = if cast.casterKind == "pet" then 0 else 3.2 * rise
	addTo(out, "spine", T(0, liftY - 0.5 * coil, 0) * A(6 * lock + 3 * shiver, 0, 2 * shiver))
	addTo(out, "hindL", A(30 * coil - 40 * lock, 0, -18 * lock))
	addTo(out, "hindR", A(30 * coil - 40 * lock, 0, 18 * lock))
	addTo(out, "shinL", A(-40 * coil + 30 * lock))
	addTo(out, "shinR", A(-40 * coil + 30 * lock))
	addTo(out, "foreL", A(50 * lock, 0, -30 * lock))
	addTo(out, "foreR", A(50 * lock, 0, 30 * lock))
	addTo(out, "head", A(10 * lock))
	addTo(out, "tail", A(-40 * lock, 20 * lock, 0))
	addTo(out, "earL", A(-30 * lock, 0, -20 * lock))
	addTo(out, "earR", A(-30 * lock, 0, 20 * lock))
	closingHop(cast, t, out)
end

-- R: it rears onto its tail and kicks the air with both heels (a forward heel strike), then hauls back with its head
-- and forepaws as the fan is dragged in, and hops over its own spiral as the enemies are set down.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, cA, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local rear = ramp(t, wA, rA - 0.05) * (1 - ramp(t, rA, rA + 0.1))
	local kick = ramp(t, rA - 0.05, rA + 0.05) * (1 - ramp(t, cA + 0.15, cA + 0.35))
	local haul = ramp(t, cA + 0.05, cA + 0.3) * (1 - ramp(t, cA + 0.45, tU - 0.2))
	addTo(out, "spine", T(0, 0.8 * rear + 0.6 * kick, 0.3 * rear) * A(30 * rear - 10 * kick - 14 * haul))
	addTo(out, "tail", A(40 * rear + 20 * kick))
	addTo(out, "hindL", A(-20 * rear + 110 * kick))
	addTo(out, "hindR", A(-20 * rear + 104 * kick))
	addTo(out, "shinL", A(30 * rear - 60 * kick))
	addTo(out, "shinR", A(30 * rear - 60 * kick))
	addTo(out, "footL", A(-40 * kick))
	addTo(out, "footR", A(-40 * kick))
	addTo(out, "foreL", A(-30 * rear + 60 * haul))
	addTo(out, "foreR", A(-30 * rear + 60 * haul))
	addTo(out, "foreLowerL", A(-40 * haul))
	addTo(out, "foreLowerR", A(-40 * haul))
	addTo(out, "head", A(-10 * rear + 20 * haul))
	addTo(out, "earL", A(50 * kick + 20 * haul))
	addTo(out, "earR", A(50 * kick + 20 * haul))
	closingHop(cast, t, out)
end

-- The runner's airborne pose (E bounds, Q pinball): legs tucked on the way up, stretched long on the way down, the tail
-- counterweighting; `land` compresses for the catch; `flip` turns the whole body over (Q's apex).
local function airPose(out, up, down, land, flip)
	addTo(out, "spine", T(0, -0.4 * land, 0) * A(14 * up - 12 * down + 360 * (flip or 0)))
	addTo(out, "hindL", A(50 * up - 40 * down - 10 * land))
	addTo(out, "hindR", A(46 * up - 40 * down - 10 * land))
	addTo(out, "shinL", A(-60 * up + 40 * down + 30 * land))
	addTo(out, "shinR", A(-60 * up + 40 * down + 30 * land))
	addTo(out, "footL", A(30 * up - 30 * down))
	addTo(out, "footR", A(30 * up - 30 * down))
	addTo(out, "foreL", A(30 * up + 10 * down))
	addTo(out, "foreR", A(30 * up + 10 * down))
	addTo(out, "tail", A(-30 * up + 24 * down + 20 * land))
	addTo(out, "head", A(-10 * up + 8 * down))
	addTo(out, "earL", A(40 * up + 20 * down))
	addTo(out, "earR", A(40 * up + 20 * down))
end

-- Two stamps of both feet (Q's wind-up).
local function stampPose(out, s)
	addTo(out, "spine", T(0, 0.9 * s, 0) * A(-6 * s))
	addTo(out, "hindL", A(30 * s))
	addTo(out, "hindR", A(30 * s))
	addTo(out, "shinL", A(-40 * s))
	addTo(out, "shinR", A(-40 * s))
	addTo(out, "foreL", A(-20 * s))
	addTo(out, "foreR", A(-20 * s))
	addTo(out, "tail", A(24 * s))
	addTo(out, "earL", A(-10 * s))
	addTo(out, "earR", A(-10 * s))
end

-- ── Clones: the runner ─────────────────────────────────────────────────────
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

-- ── Runner (E bounds, Q pinball) ──────────────────────────────────────────────────────────────────
-- A solid clone of the live pet performs E's five bounds and Q's pinball while the live pet is hidden (S04's seam).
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

-- ── Tassel ribbon (a Trail between two points that follow the tassel, or the avatar's hand) ───────────────
local ribbonTexture = nil
do
	local ok, entry = pcall(function()
		return Library.Energy and Library.Energy.BeamStrip
	end)
	if ok and type(entry) == "table" and type(entry.emissive) == "table" then
		ribbonTexture = entry.emissive.textureId
	end
end

-- source() returns two world points (the ribbon's edges) or nil. The ribbon fades through the warning at its points.
local function ribbon(cast, source, width, life, t0, t1)
	local part = Instance.new("Part")
	part.Name = "S26Ribbon"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(cast.casterFloor)
	local a0 = Instance.new("Attachment")
	local a1 = Instance.new("Attachment")
	a0.Parent, a1.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = life or 0.35
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.75
	trail.LightInfluence = 0
	if ribbonTexture then
		trail.Texture = ribbonTexture
		trail.TextureMode = Enum.TextureMode.Stretch
	end
	local pal = cast.palette
	trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, pal.core), ColorSequenceKeypoint.new(0.25, pal.saturated), ColorSequenceKeypoint.new(1, pal.accent) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	trail.Enabled = false
	trail.Parent = part
	part.Parent = getFolder()
	table.insert(cast.ribbons, part)
	local lastF = 1
	element(cast, function(t)
		local live = t >= (t0 or -math.huge) and t <= (t1 or math.huge)
		local p0, p1 = nil, nil
		if live then
			p0, p1 = source()
		end
		if not p0 or not p1 then
			trail.Enabled = false
			return t < (t1 or math.huge)
		end
		local base = part.CFrame
		local mid = (p0 + p1) * 0.5
		local dir = p1 - p0
		local len = dir.Magnitude
		if len < 1e-3 then
			dir, len = UP, 1
		end
		local w = (width or 1.6) * 0.5
		a0.Position = base:PointToObjectSpace(mid - dir / len * w)
		a1.Position = base:PointToObjectSpace(mid + dir / len * w)
		trail.Enabled = true
		local f = warnFactor(Vector3.new(mid.X, math.max(mid.Y, cast.floorY or mid.Y), mid.Z))
		if math.abs(f - lastF) > 0.02 then
			lastF = f
			local start = 1 - (1 - 0.05) * f
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, start), NumberSequenceKeypoint.new(1, 1) })
		end
		return t < (t1 or math.huge)
	end)
	return trail
end

-- The tassel edges on a pet model or a runner clone (TailTip -> TailEnd, stretched to a ribbon 2.5x the tassel).
local function tasselOf(getModel)
	return function()
		local model = getModel()
		if not model or not model.Parent then
			return nil
		end
		local tip = model:FindFirstChild("TailTip", true)
		local tail = model:FindFirstChild("TailEnd", true)
		if not (tip and tail and tip:IsA("Bone") and tail:IsA("Bone")) then
			return nil
		end
		local a = tip.TransformedWorldCFrame.Position
		local b = tail.TransformedWorldCFrame.Position
		return a, a + (b - a) * 2.5
	end
end

local function handOf(cast)
	return function()
		local owner = Players:GetPlayerByUserId(cast.userId)
		local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
		if not hand then
			return nil
		end
		return hand.Position - UP * 0.7, hand.Position + UP * 0.7
	end
end

-- ── Shared pieces ─────────────────────────────────────────────────────────────────────────────────
-- A floor shock ring that reaches its full radius (95% of the disc) at t0, the disc's first damaging frame (law 10):
-- a lilac disc, a white-hot rim on its leading edge and a dusk mauve-brown shade under it.
local function floorRing(cast, centre, radius, t0, grow, tEnd, rimColor)
	local pal = cast.palette
	local disc = acquire(cast, "ShockDisc", { material = NEON, color = pal.dark:Lerp(pal.saturated, 0.25), size = Vector3.new(2, 0.4, 2) })
	local rim = acquire(cast, "RingWall", { material = NEON, color = rimColor or pal.core, size = Vector3.new(2, 0.9, 2) })
	local shade = (not cast.reduced) and acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(2, 0.2, 2) })
	element(cast, function(t)
		if t < t0 - grow - 0.02 then
			return true
		end
		local g = outQuad(lin(t, t0 - grow, t0))
		local d = 2 * radius * 0.95 * (0.12 + 0.88 * g)
		local on = ramp(t, t0 - grow - 0.02, t0 - grow + 0.02)
		local fade = 1 - ramp(t, t0 + 0.12, tEnd)
		if disc then
			disc:SetSize(Vector3.new(d, 0.4, d))
		end
		if rim then
			rim:SetSize(Vector3.new(d, 0.7 + 0.8 * (1 - g), d))
		end
		if shade then
			shade:SetSize(Vector3.new(d * 1.02, 0.2, d * 1.02))
		end
		show(disc, CFrame.new(centre + UP * 0.12), on * fade * 0.5, centre)
		show(rim, CFrame.new(centre + UP * 0.05), on * (1 - ramp(t, t0 + 0.05, tEnd - 0.1)), centre)
		show(shade, CFrame.new(centre + UP * 0.05), on * fade * 0.5, centre)
		return t < tEnd
	end)
end

local function zep(effect)
	return ZEP and ZEP[effect] ~= nil
end

-- The hook (Airtime): a cast accepted in the air drops a downward shock ring from the caster to the floor. The server
-- part (abilityKit.hook.airtime) is a D-S disc at the caster's floor landing at `at`: a white ring falls from the caster's
-- feet onto the floor 0.12 s before, opens to the disc's edge at `at`, and the AirRing take bursts under it.
local function airRing(cast)
	local hook = cast.k.hook
	local info = hook and hook.airtime
	if type(info) ~= "table" or not info.air or type(info.at) ~= "number" then
		return
	end
	local fp = type(info.footprint) == "table" and info.footprint or {}
	local centre = floorAt(cast, typeof(fp.origin) == "Vector3" and fp.origin or cast.casterFloor)
	local radius = fp.radius or 16
	local t0 = info.at
	local pal = cast.palette
	stats.airRings = (stats.airRings or 0) + 1
	local drop = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(5, 1.2, 5) })
	local dropRim = acquire(cast, "RingTorus", { material = NEON, color = pal.saturated, size = Vector3.new(6.5, 1.6, 6.5) })
	local fromY = nil
	element(cast, function(t)
		if t < t0 - 0.16 then
			return true
		end
		if not fromY then
			fromY = math.max(cast.socket().Y, centre.Y + 3)
		end
		local u = lin(t, t0 - 0.14, t0 - 0.01)
		local y = fromY + (centre.Y + 0.6 - fromY) * u * u
		local alpha = ramp(t, t0 - 0.16, t0 - 0.12) * (1 - ramp(t, t0, t0 + 0.06))
		local p = Vector3.new(centre.X, y, centre.Z)
		show(drop, CFrame.new(p), alpha, centre)
		show(dropRim, CFrame.new(p + UP * 0.2), alpha * 0.7, centre)
		return t < t0 + 0.08
	end)
	floorRing(cast, centre, radius, t0, 0.1, t0 + 0.6, pal.core)
	at(cast, t0 - 0.08, function()
		if zep("AirRing") then
			burst(cast, LIB, "AirRing", { at = centre, size = 38, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 1.8, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
end

-- ── Move scripts ──────────────────────────────────────────────────────────────────────────────────
local M = {}

-- M1 "Tassel kick". Beat 1: an air cone 9 tall kicked out of the right foot sweeps across the fan (it never points down
-- the camera axis for long: it whips from -45 to +45 degrees), a white rim on its mouth. Beat 2: an air cone 10 tall
-- drops point-up onto the target and splits the floor ring. Beat 3 (finisher): a lilac ribbon helix 13 tall whirls round
-- the caster while a white tassel blade and a ring whip out to the disc's edge. The tassel ribbon trails every beat.
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local beat = cast.beat or 1
	local sweep = cast.parts[1] and cast.parts[1].sweep
	local dur = (sweep and sweep.duration) or 0.1
	if cast.model then
		ribbon(cast, tasselOf(function()
			return cast.model
		end), 1.8, 0.35, k.windupAt, tU)
	end
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = if beat == 3 then 9 else 6, color = { emissive = pal.core, dark = pal.dark } })
	end)
	if beat == 1 then
		local origin, d = fp.origin, fp.direction
		local reach = (fp.radius or 21.6) * 0.9
		local W = 14
		local cone = acquire(cast, "ConeShock", { material = NEON, color = pal.saturated, size = Vector3.new(W, 3, W) })
		local core = acquire(cast, "ConeShock", { material = NEON, color = pal.core, size = Vector3.new(W * 0.55, 3, W * 0.55) })
		local haze = (not reduced) and acquire(cast, "ConeShock", { material = PLASTIC, color = pal.dark, size = Vector3.new(W * 1.2, 3, W * 1.2) })
		local mouth = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(W, 1.2, W) })
		local sides = {}
		if not reduced then
			for _, off in { -38, 38 } do
				table.insert(sides, { h = acquire(cast, "ConeShock", { material = NEON, color = pal.saturated:Lerp(pal.accent, 0.35), size = Vector3.new(8, 3, 8) }), off = off })
			end
		end
		element(cast, function(t)
			if t < r - 0.03 then
				return true
			end
			local u = outQuad(lin(t, r - 0.02, c + dur))
			local L = math.max(2, reach * u)
			local yaw = -45 + 90 * lin(t, r - 0.02, c + dur + 0.04)
			local axis = turnY(d, yaw)
			local apex = origin + axis * 1.2 + UP * 7.2
			local alpha = ramp(t, r - 0.03, r) * (1 - ramp(t, c + dur + 0.04, tU))
			local cf = CFrame.fromMatrix(apex, right(axis), axis)
			for _, pair in { { cone, W, 1 }, { core, W * 0.55, 1 }, { haze, W * 1.2, 0.55 } } do
				local h = pair[1]
				if h then
					h:SetSize(Vector3.new(pair[2], L, pair[2]))
					show(h, cf, alpha * pair[3], apex)
				end
			end
			local m = apex + axis * L
			show(mouth, CFrame.fromMatrix(m, right(axis), axis), alpha, m)
			for _, sd in sides do
				if sd.h then
					local ax = turnY(d, yaw * 0.6 + sd.off)
					local ap = origin + ax * 1.5 + UP * 4.6
					sd.h:SetSize(Vector3.new(8, L * 0.8, 8))
					show(sd.h, CFrame.fromMatrix(ap, right(ax), ax), alpha * 0.7, ap)
				end
			end
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Impact", "SpeedCone", { at = origin + UP * 4, direction = d, size = 20, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	elseif beat == 2 then
		local centre, radius = fp.origin, fp.radius or 13.6
		local Wd = radius * 2 * 0.9
		local cone = acquire(cast, "ConeShock", { material = NEON, color = pal.saturated, size = Vector3.new(Wd, 10, Wd) })
		local core = acquire(cast, "ConeShock", { material = NEON, color = pal.core, size = Vector3.new(Wd * 0.5, 9.5, Wd * 0.5) })
		local haze = (not reduced) and acquire(cast, "ConeShock", { material = PLASTIC, color = pal.dark, size = Vector3.new(Wd * 1.06, 10.4, Wd * 1.06) })
		local d = unitFlat(centre - cast.casterFloor, fp.direction)
		element(cast, function(t)
			if t < r - 0.04 then
				return true
			end
			local drop = outQuad(lin(t, r - 0.03, c))
			local apex = centre + UP * (10 + 7 * (1 - drop))
			local cf = CFrame.fromMatrix(apex, right(d), -UP)
			local alpha = ramp(t, r - 0.04, r) * (1 - ramp(t, c + 0.08, tU))
			show(cone, cf, alpha * 0.85, centre)
			show(core, cf, alpha, centre)
			show(haze, cf, alpha * 0.5, centre)
			return t < tU
		end)
		floorRing(cast, centre, radius, c, 0.05, tU)
		at(cast, c, function()
			burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 1.5, size = 12, color = { emissive = pal.core, dark = pal.dark } })
			burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.6, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
		end)
	else
		local origin = fp.origin
		local radius = (fp.radius or 25.3) * 0.95
		local helix = acquire(cast, "HelixRibbon", { material = NEON, color = pal.saturated, size = Vector3.new(8.5, 13, 8.5) })
		local helixCore = acquire(cast, "HelixRibbon", { material = NEON, color = pal.core, size = Vector3.new(5, 12.4, 5) })
		local helixHaze = (not reduced) and acquire(cast, "HelixRibbon", { material = PLASTIC, color = pal.dark, size = Vector3.new(9.5, 13.4, 9.5) })
		local ring = acquire(cast, "RingWall", { material = NEON, color = pal.saturated, size = Vector3.new(6, 1.4, 6) })
		local ringCore = acquire(cast, "RingWall", { material = NEON, color = pal.core, size = Vector3.new(6, 0.7, 6) })
		local shade = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(6, 0.2, 6) })
		local blade = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(11, 1.2, 0.4358 * 11) })
		local bladeRim = acquire(cast, "CrescentThin", { material = NEON, color = pal.accent, size = Vector3.new(12.5, 1.5, 0.43152 * 12.5) })
		element(cast, function(t)
			if t < r - 0.08 then
				return true
			end
			local grow = outQuad(lin(t, r - 0.06, c))
			local alpha = ramp(t, r - 0.08, r - 0.03) * (1 - ramp(t, c + 0.12, tU))
			local spin = rad(900) * (t - r)
			local base = CFrame.new(origin) * CFrame.Angles(0, spin, 0)
			local hs = 0.4 + 0.6 * grow
			if helix then
				helix:SetSize(Vector3.new(8.5 * hs, 13 * hs, 8.5 * hs))
			end
			if helixCore then
				helixCore:SetSize(Vector3.new(5 * hs, 12.4 * hs, 5 * hs))
			end
			if helixHaze then
				helixHaze:SetSize(Vector3.new(9.5 * hs, 13.4 * hs, 9.5 * hs))
			end
			show(helix, base, alpha * 0.9, origin)
			show(helixCore, CFrame.new(origin) * CFrame.Angles(0, -spin * 0.7, 0), alpha, origin)
			show(helixHaze, base * CFrame.Angles(0, rad(30), 0), alpha * 0.45, origin)
			local R = math.max(3, radius * grow)
			for _, h in { ring, ringCore } do
				if h then
					h:SetSize(Vector3.new(2 * R, if h == ring then 1.4 else 0.7, 2 * R))
				end
			end
			if shade then
				shade:SetSize(Vector3.new(2 * R, 0.2, 2 * R))
			end
			local tilt = CFrame.new(origin + UP * 2.4) * CFrame.Angles(rad(8), 0, rad(-6))
			show(ring, tilt, alpha * 0.85, origin)
			show(ringCore, tilt, alpha, origin)
			show(shade, CFrame.new(origin + UP * 0.05), alpha * 0.45, origin)
			-- the tassel blade: one turn round the ring's edge, the brightest point of the whip
			local ang = rad(360) * lin(t, r - 0.06, c + 0.16)
			local out = Vector3.new(math.sin(ang), 0, math.cos(ang))
			local bp = origin + out * (R - 2.4) + UP * 2.6
			local bladeAlpha = alpha * (1 - ramp(t, c + 0.16, c + 0.3))
			show(blade, CFrame.lookAt(bp, bp + out), bladeAlpha, bp)
			show(bladeRim, CFrame.lookAt(bp, bp + out) * CFrame.new(0, 0, 0.6), bladeAlpha * 0.8, bp)
			return t < tU
		end)
		at(cast, c, function()
			burst(cast, "Impact", "DustSkirt", { at = origin, size = radius * 1.8, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
			burst(cast, "Energy", "RingPulse", { at = origin + UP * 2, size = radius * 1.6, flat = true, color = { emissive = pal.saturated } })
		end)
	end
end

-- F "Dead stop": it springs up and stops dead in the air. Streaks of its motion are drained into it, a white stop flash,
-- and all of it leaves as one flat upright ring 14 tall (lilac band, white lips, mauve haze) that opens to the disc's
-- edge on the first damaging frame. Stun.
function M.F(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local centre = floorAt(cast, fp.origin or cast.casterFloor)
	local radius = (fp.radius or 16) * 0.95
	local H = 14
	if cast.model then
		ribbon(cast, tasselOf(function()
			return cast.model
		end), 1.8, 0.3, k.windupAt, c)
	end
	if cast.casterKind == "avatar" then
		ribbon(cast, handOf(cast), 1.2, 0.3, r, c)
	end
	-- drained motion: streaks converge on the caster before the stop
	local streaks = {}
	for i = 1, (if reduced then 3 else 6) do
		local h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 2 == 0 then pal.accent else pal.saturated, size = Vector3.new(2.2, 1.2, 10) })
		local a = rad(i * (360 / (if reduced then 3 else 6)) + 15)
		table.insert(streaks, { h = h, dir = Vector3.new(math.sin(a), 0.25 * ((i % 3) - 1), math.cos(a)).Unit })
	end
	element(cast, function(t)
		if t < r then
			return true
		end
		local u = outQuad(lin(t, r, c - 0.02))
		local s = cast.socket()
		local alpha = ramp(t, r, r + 0.05) * (1 - ramp(t, c - 0.04, c + 0.02))
		for _, st in streaks do
			local p = s + st.dir * (12 * (1 - u) + 2)
			show(st.h, CFrame.lookAt(p, s), alpha, p)
		end
		return t < c + 0.03
	end)
	-- The ring is built from upright panels so its near arc (inside the follow camera's cone) can be left out: a full
	-- 14-tall band 16 out passes right in front of the camera (no camera-facing wall). A full floor lip keeps the disc.
	local camera = Workspace.CurrentCamera
	local camDir = camera and unitFlat(camera.CFrame.Position - centre, -cast.facing) or -cast.facing
	local panels = {}
	local paneSet = nil
	if SoftPane and SoftPane.Ready() then
		paneSet = SoftPane.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = pal.saturated,
			rim = pal.core, edge = false, base = false })
		cast.paneSets = cast.paneSets or {}
		table.insert(cast.paneSets, paneSet)
	end
	local nP = if reduced then 10 else 18
	for i = 0, nP - 1 do
		local a = (i + 0.5) * (2 * math.pi / nP)
		local dir = Vector3.new(math.sin(a), 0, math.cos(a))
		if dir:Dot(camDir) < math.cos(rad(58)) and paneSet then
			-- soft-hero retrofit G05: the panel body is a GlassPane fill (0.58 clear, as the block was) with its lip as
			-- the pane's top light ribbon; the shade is a second fill in SmoothPlastic palette dark, 0.7 inside it.
			local body = SoftPane.Add(paneSet, { colour = pal.saturated, shell = 0.58, rimWidth = 1.25, rim = pal.core, edge = false, base = false })
			local shadePanel = (not reduced) and SoftPane.Add(paneSet, { colour = pal.dark, shell = 0.5, rim = false, edge = false, base = false })
			if shadePanel then
				shadePanel.fill.Part.Material = PLASTIC
			end
			if body then
				-- the fills join the cast's handles so the law-11 pass fades them inside an enemy warning
				table.insert(cast.handles, body.fill)
				if shadePanel then
					table.insert(cast.handles, shadePanel.fill)
				end
				table.insert(panels, { dir = dir, body = body, shade = shadePanel })
			end
		elseif dir:Dot(camDir) < math.cos(rad(58)) then
			local body = ownPart(cast, "block")
			local lip = ownPart(cast, "block")
			local shadePanel = (not reduced) and ownPart(cast, "block")
			if body and lip then
				body.Material, body.Color = NEON, pal.saturated
				lip.Material, lip.Color = NEON, pal.core
				if shadePanel then
					shadePanel.Material, shadePanel.Color = PLASTIC, pal.dark
				end
				table.insert(panels, { dir = dir, body = body, lip = lip, shade = shadePanel })
			end
		end
	end
	local lipLow = acquire(cast, "RingTorus", { material = NEON, color = pal.core, size = Vector3.new(4, 1.0, 4) })
	local accentLip = (not reduced) and acquire(cast, "RingTorus", { material = NEON, color = pal.accent, size = Vector3.new(4, 0.7, 4) })
	element(cast, function(t)
		if t < c - 0.16 then
			return true
		end
		local g = outQuad(lin(t, c - 0.14, c))
		local R = 2 + (radius - 2) * g
		local on = ramp(t, c - 0.16, c - 0.12)
		local fade = 1 - ramp(t, c + 0.14, tU)
		local rise = 0.35 + 0.65 * g
		local h = H * rise
		local arcLen = 2 * math.pi * R / nP + 0.25
		for _, pn in panels do
			local base = centre + pn.dir * R
			if not pn.lip then
				-- pane panels (G05): the fill from the floor point, facing out; its top rim is the lip
				local a = on * fade
				SoftPane.Place(pn.body, base, pn.dir, arcLen, h, a, a, 0, 0)
				if pn.shade then
					SoftPane.Place(pn.shade, base - pn.dir * 0.7 - UP * (h * 0.01), pn.dir, arcLen, h * 1.02, a)
				end
				continue
			end
			local cf = CFrame.lookAt(base + UP * (h * 0.5), base + UP * (h * 0.5) + pn.dir)
			pn.body.Size = Vector3.new(arcLen, h, 0.6)
			pn.body.CFrame = cf
			pn.body.Transparency = 1 - 0.42 * on * fade
			pn.lip.Size = Vector3.new(arcLen, 0.9, 0.9)
			pn.lip.CFrame = cf * CFrame.new(0, h * 0.5, 0)
			pn.lip.Transparency = 1 - on * fade
			if pn.shade then
				pn.shade.Size = Vector3.new(arcLen, h * 1.02, 0.5)
				pn.shade.CFrame = cf * CFrame.new(0, 0, 0.7)
				pn.shade.Transparency = 1 - 0.5 * on * fade
			end
		end
		for _, hd in { lipLow, accentLip } do
			if hd then
				hd:SetSize(Vector3.new(2 * R, if hd == lipLow then 1.0 else 0.7, 2 * R))
			end
		end
		show(lipLow, CFrame.new(centre + UP * 0.4), on * fade, centre)
		show(accentLip, CFrame.new(centre + UP * 0.15), on * fade * 0.85, centre)
		return t < tU
	end)
	at(cast, c - 0.03, function()
		burst(cast, "Energy", "Starburst", { at = cast.socket(), size = 12, color = { emissive = pal.core } })
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = 10, color = { emissive = pal.core, dark = pal.dark } })
	end)
	at(cast, c - 0.08, function()
		if zep("AirRing") then
			burst(cast, LIB, "AirRing", { at = centre, size = 40, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.7, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
	end)
end

-- R "Heel transfer": it kicks the air with both heels (a white crescent off the feet). The fan's air collapses inward (a
-- flat lilac arc racing from the fan's edge to its vertex) and stands up as a spiral funnel 18 tall that spins, tips back
-- toward the caster and pours a chain of lilac and gold vanes over its head down to its heels, where the swept-up enemies
-- are set down with a thump (the second part).
function M.R(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local fan = (fp.parts and fp.parts[1]) or fp
	local origin = fan.origin or cast.casterFloor
	local d = fan.direction or cast.facing
	local R = (fan.radius or 32) * 0.92
	local setAt = c + 0.45
	for _, p in cast.parts do
		if p.index == 2 then
			setAt = p.at
		end
	end
	local B = floorAt(cast, origin + d * 16)
	if cast.model then
		ribbon(cast, tasselOf(function()
			return cast.model
		end), 1.8, 0.35, k.windupAt, tU)
	end
	-- the heel kick
	local kick = acquire(cast, "CrescentThick", { material = NEON, color = pal.core, size = Vector3.new(9, 1.2, 0.4358 * 9) })
	local kickRim = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(10.5, 1.4, 0.43152 * 10.5) })
	element(cast, function(t)
		if t < r - 0.05 then
			return true
		end
		local u = outQuad(lin(t, r - 0.04, r + 0.1))
		local p = origin + d * (2 + 6 * u)
		local alpha = ramp(t, r - 0.05, r - 0.02) * (1 - ramp(t, r + 0.1, r + 0.3))
		local cf = crescentFrame(p, d, 9, 1, 0.5)
		show(kick, cf, alpha, p)
		show(kickRim, cf * CFrame.new(0, 0.4, 0), alpha * 0.8, p)
		return t < r + 0.3
	end)
	-- the fan collapsing inward: a flat arc from the fan's edge to its vertex (the Pull)
	local chord = 2 * R * math.sin(rad(60)) * 0.9
	local arc = acquire(cast, "CrescentThin", { material = NEON, color = pal.saturated, size = Vector3.new(chord, 1.0, 0.43152 * chord) })
	local arcCore = acquire(cast, "CrescentThin", { material = NEON, color = pal.core, size = Vector3.new(chord * 0.96, 0.6, 0.43152 * chord * 0.96) })
	element(cast, function(t)
		if t < c - 0.03 then
			return true
		end
		local u = outQuad(lin(t, c, c + 0.4))
		local rr = R + (5 - R) * u
		local sc = math.max(0.12, rr / R)
		for _, h in { arc, arcCore } do
			if h then
				local w = if h == arc then chord else chord * 0.96
				h:SetSize(Vector3.new(w * sc, if h == arc then 1.0 else 0.6, 0.43152 * w * sc))
			end
		end
		local p = origin + d * (rr * 0.5) + UP * 0.6
		local alpha = ramp(t, c - 0.03, c) * (1 - ramp(t, c + 0.35, c + 0.5))
		show(arc, CFrame.lookAt(p, p + d), alpha * 0.9, p)
		show(arcCore, CFrame.lookAt(p + UP * 0.2, p + UP * 0.2 + d), alpha, p)
		return t < c + 0.5
	end)
	-- the spiral funnel at the fan's middle, tipping back toward the caster
	local funnel = acquire(cast, "FunnelTornado", { material = NEON, color = pal.saturated, size = Vector3.new(16, 18, 16) })
	local coil = acquire(cast, "HelixCoil", { material = NEON, color = pal.core, size = Vector3.new(8, 17, 8) })
	local funnelHaze = acquire(cast, "FunnelTornado", { material = PLASTIC, color = pal.dark:Lerp(pal.saturated, 0.3), size = Vector3.new(17, 18.5, 17) })
	local floor = (not reduced) and acquire(cast, "SpiralDisc", { material = NEON, color = pal.saturated, size = Vector3.new(30, 0.6, 30) })
	element(cast, function(t)
		if t < c - 0.06 then
			return true
		end
		local g = outBack(lin(t, c - 0.05, c + 0.12))
		local tip = ramp(t, c + 0.15, setAt)
		local alpha = ramp(t, c - 0.06, c - 0.02) * (1 - ramp(t, setAt + 0.1, tU))
		local spin = rad(620) * (t - c)
		local tiltAxis = right(d)
		local base = CFrame.fromMatrix(B, tiltAxis, UP) * CFrame.fromAxisAngle(Vector3.xAxis, rad(-48) * tip)
		local sc = math.max(0.15, g) * (1 - 0.35 * ramp(t, setAt, tU))
		if funnel then
			funnel:SetSize(Vector3.new(16 * sc, 18 * sc, 16 * sc))
		end
		if coil then
			coil:SetSize(Vector3.new(8 * sc, 17 * sc, 8 * sc))
		end
		if funnelHaze then
			funnelHaze:SetSize(Vector3.new(17 * sc, 18.5 * sc, 17 * sc))
		end
		show(funnel, base * CFrame.Angles(0, spin, 0), alpha * 0.82, B)
		show(coil, base * CFrame.Angles(0, -spin * 1.3, 0), alpha, B)
		show(funnelHaze, base * CFrame.Angles(0, spin * 0.6, 0), alpha * 0.32, B)
		show(floor, CFrame.new(B + UP * 0.1) * CFrame.Angles(0, spin * 0.5, 0), alpha * 0.55, B)
		return t < tU
	end)
	-- the vanes poured over the caster: a helical chain from the funnel's top to the caster's heels
	local heels = origin - d * 1.5
	local vanes = {}
	for i = 1, (if reduced then 4 else 8) do
		local h = acquire(cast, "StreakSheaf", { material = NEON, color = if i % 2 == 0 then pal.accent else pal.saturated, size = Vector3.new(2.4, 1.4, 7) })
		table.insert(vanes, { h = h, t0 = c + 0.12 + i * 0.035, phase = i * 1.3 })
	end
	element(cast, function(t)
		local anyLeft = false
		for _, v in vanes do
			local s = lin(t, v.t0, v.t0 + 0.32)
			if t < v.t0 + 0.4 then
				anyLeft = true
			end
			local top = B + UP * 18
			local p = top:Lerp(heels, s)
			p = Vector3.new(p.X, heels.Y + 1.5 + 16.5 * math.cos(s * math.pi * 0.5), p.Z)
			local swirl = right(d) * 2.6 * math.cos(v.phase + s * 9) + UP * 2.6 * math.sin(v.phase + s * 9)
			local q = p + swirl
			local nextP = top:Lerp(heels, math.min(1, s + 0.05))
			nextP = Vector3.new(nextP.X, heels.Y + 1.5 + 16.5 * math.cos(math.min(1, s + 0.05) * math.pi * 0.5), nextP.Z)
			local alpha = (if t >= v.t0 then 1 else 0) * (1 - ramp(s, 0.85, 1))
			show(v.h, CFrame.lookAt(q, q + (nextP - p) + Vector3.new(0, 0, 1e-3)), alpha, q)
		end
		return anyLeft
	end)
	-- the set-down
	local radius2 = (fp.parts and fp.parts[2] and fp.parts[2].radius) or 16 * 0.85
	local setCentre = floorAt(cast, (fp.parts and fp.parts[2] and fp.parts[2].origin) or origin)
	floorRing(cast, setCentre, radius2, setAt, 0.06, tU)
	at(cast, setAt, function()
		burst(cast, "Impact", "ImpactFlash", { at = setCentre + UP * 1.5, size = 11, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = setCentre, size = radius2 * 1.7, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
		if not reduced then
			burst(cast, "Impact", "BrickBurst", { at = setCentre, size = 14, color = { emissive = pal.accent, dark = pal.dark } })
		end
	end)
	at(cast, c, function()
		burst(cast, "Energy", "RingPulse", { at = B + UP * 1, size = 26, flat = true, color = { emissive = pal.saturated } })
	end)
end

-- E "Zephyr vault": a coil, then five bounds 20 high down the lane on the server clock. The runner (a solid clone of the
-- pet) lands on each ring as it opens; each landing throws the ring and a sand-gold plume 16 tall, and each bound leaves
-- a gold arc. The fifth landing throws the gravity spout: a lilac core column and a stack of palette bricks 26 tall that
-- hang, turning, and fall. On a manual cast the runner bounds beside the avatar's arc and the avatar's hand trails lilac.
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local mv = k.movement
	local mStart = (mv and mv.start) or r
	local d = fp.direction or cast.facing
	local side = right(d)
	local offset = if cast.casterKind == "avatar" then side * 3 else Vector3.zero
	local landings, times = {}, {}
	local fparts = fp.parts or {}
	for i = 1, 5 do
		local placed = fparts[i]
		landings[i] = floorAt(cast, ((placed and placed.origin) or (cast.casterFloor + d * 16 * i)) + offset)
		times[i] = c - (5 - i) * 0.3
	end
	for _, p in cast.parts do
		if p.index and p.index <= 5 and type(p.at) == "number" then
			times[p.index] = p.at
		end
	end
	local startP = cast.petFloor or floorAt(cast, ((mv and mv.from) or cast.casterFloor) + offset)
	local radius = ((fparts[1] and fparts[1].radius) or 13.6)
	cast.runnerFacing = d
	at(cast, k.windupAt, function()
		startRunner(cast)
	end)
	at(cast, k.windupAt + 0.04, function()
		burst(cast, "Energy", "EnergyMotes", { at = startP + UP * 2, size = 12, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustSkirt", { at = startP, size = 10, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
	end)
	-- release: the take-off kicks a small ring and a spray off the floor at once (the release burst)
	floorRing(cast, startP, 8, r + 0.02, 0.04, r + 0.5)
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = startP + UP * 1.5, size = 9, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "SkidDust", { at = startP, direction = -d, size = 12, color = { emissive = pal.accent, dark = pal.dark } })
		burst(cast, "Energy", "RingPulse", { at = startP + UP * 0.5, size = 16, flat = true, color = { emissive = pal.saturated } })
	end)
	-- the runner: coil, five bounds, the catch and the closing hop
	local HOP = 20
	element(cast, function(t)
		local g = cast.runner
		if not g then
			return t < tU
		end
		local out = {}
		local p, lift = startP, 0
		if t < mStart then
			local coil = ramp(t, k.windupAt, mStart)
			addTo(out, "spine", T(0, -0.5 * coil, 0.2 * coil) * A(-10 * coil))
			addTo(out, "hindL", A(30 * coil))
			addTo(out, "hindR", A(30 * coil))
			addTo(out, "shinL", A(-44 * coil))
			addTo(out, "shinR", A(-44 * coil))
			addTo(out, "tail", A(20 * coil))
			addTo(out, "earL", A(30 * coil))
			addTo(out, "earR", A(30 * coil))
		elseif t < times[5] then
			local i = 1
			while i < 5 and t >= times[i] do
				i += 1
			end
			local from = if i == 1 then startP else landings[i - 1]
			local t0 = if i == 1 then mStart else times[i - 1]
			local u = lin(t, t0, times[i])
			p = from:Lerp(landings[i], u)
			lift = HOP * 4 * u * (1 - u)
			local land = if i > 1 then 1 - ramp(t - t0, 0, 0.08) else 0
			airPose(out, 1 - ramp(u, 0.2, 0.6), ramp(u, 0.4, 0.9), land, 0)
		else
			p = landings[5]
			local u = lin(t, times[5], times[5] + 0.5)
			local land = 1 - ramp(u, 0, 0.3)
			lift = 2.2 * math.sin(math.pi * lin(t, times[5] + 0.18, times[5] + 0.6))
			airPose(out, 0, 0, land, 0)
		end
		poseClone(g, out)
		local fade = 1 - ramp(t, tU - 0.3, tU - 0.05)
		placeClone(g, floorAt(cast, p), d, fade, lift)
		return t < tU
	end)
	-- landings: ring, plume, and the arc of the bound just made
	for i = 1, 5 do
		local L, Ti = landings[i], times[i]
		local ringCentre = floorAt(cast, (fparts[i] and fparts[i].origin) or L)
		floorRing(cast, ringCentre, radius, Ti, 0.07, Ti + 0.75)
		at(cast, Ti - 0.02, function()
			if zep("BoundPlume") then
				burst(cast, LIB, "BoundPlume", { at = L, size = if i == 5 then 52 else 44, color = { emissive = pal.accent, dark = pal.dark } })
			else
				burst(cast, "Impact", "DustColumn", { at = L, size = 16, color = { emissive = pal.accent, dark = pal.dark } })
			end
			burst(cast, "Impact", "ShockRingGround", { at = ringCentre, size = radius * 1.8, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
		local from = if i == 1 then startP else landings[i - 1]
		local t0 = if i == 1 then mStart else times[i - 1]
		local segN = if reduced then 3 else 6
		local segs = {}
		for j = 1, segN do
			local part = bar(cast, if j % 2 == 0 then pal.accent else pal.accent:Lerp(pal.core, 0.35))
			if part then
				table.insert(segs, { part = part, s0 = (j - 1) / segN, s1 = j / segN })
			end
		end
		local function arcPoint(s)
			local q = from:Lerp(L, s)
			return q + UP * (HOP * 4 * s * (1 - s) + 2.5)
		end
		element(cast, function(t)
			local u = lin(t, t0, Ti)
			local fade = 1 - ramp(t, Ti + 0.25, Ti + 0.9)
			for _, sg in segs do
				if u >= sg.s1 and fade > 0 then
					local a, b = arcPoint(sg.s0), arcPoint(sg.s1)
					local ext = (b - a).Unit * 0.15 -- the block ran 0.3 past its two points
					placeBar(sg.part, a - ext, b + ext, 0.55, 1 - 0.95 * fade)
				else
					sg.part:SetTransparency(1)
				end
			end
			return t < Ti + 0.95
		end)
	end
	-- the gravity spout at the fifth landing (hero element, 26 tall)
	local L5, T5 = landings[5], times[5]
	local column = acquire(cast, "PillarColumn", { material = NEON, color = pal.core, size = Vector3.new(1.8, 26, 1.8) })
	local sheath = acquire(cast, "PillarColumn", { material = NEON, color = pal.saturated, size = Vector3.new(4.2, 26, 4.2) })
	local bricks = {}
	local nB = if reduced then 5 else 10
	for i = 1, nB do
		local s = 2.2 + (i % 3) * 0.9
		local h = acquire(cast, "BrickChunk", { material = PLASTIC, color = if i % 3 == 0 then pal.saturated else pal.accent, size = Vector3.new(s, s * 0.7, s), outline = true, outlineColor = pal.dark })
		local a = i * 2.4
		table.insert(bricks, { h = h, top = 4 + 22 * (i / nB), off = Vector3.new(math.cos(a), 0, math.sin(a)) * (1.2 + (i % 4) * 0.7), spin = Vector3.new(0.6 + (i % 3) * 0.4, 1.1, 0.4 + (i % 2) * 0.5), delay = i * 0.02 })
	end
	element(cast, function(t)
		if t < T5 - 0.04 then
			return true
		end
		local g = outQuad(lin(t, T5, T5 + 0.16))
		local cAlpha = ramp(t, T5 - 0.04, T5) * (1 - ramp(t, T5 + 0.3, T5 + 0.7))
		if column then
			column:SetSize(Vector3.new(1.8, math.max(0.5, 26 * g), 1.8))
		end
		if sheath then
			sheath:SetSize(Vector3.new(4.2, math.max(0.5, 26 * g), 4.2))
		end
		show(column, CFrame.new(L5), cAlpha, L5)
		show(sheath, CFrame.new(L5), cAlpha * 0.4, L5)
		for _, b in bricks do
			local rise = outQuad(lin(t, T5 + b.delay, T5 + 0.35 + b.delay))
			local fall = lin(t, T5 + 0.75, T5 + 1.05)
			local y = b.top * rise * (1 - fall * fall)
			local alpha = ramp(t, T5 + b.delay, T5 + b.delay + 0.03) * (1 - ramp(t, T5 + 1.0, tU))
			local p = L5 + b.off * (1 + 1.5 * rise) + UP * (y + 1)
			local age = t - T5
			show(b.h, CFrame.new(p) * CFrame.Angles(b.spin.X * age, b.spin.Y * age, b.spin.Z * age), alpha, p)
		end
		return t < tU
	end)
	at(cast, T5, function()
		burst(cast, "Impact", "ImpactFlash", { at = L5 + UP * 2, size = 14, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "MuzzleFlare", { at = L5 + UP * 14, size = 16, color = { emissive = pal.saturated } })
		if not reduced then
			burst(cast, "Impact", "RubbleSpray", { at = L5, size = 18, color = { emissive = pal.accent, dark = pal.dark } })
		end
	end)
end

-- Q "Zero-gravity hop". Wind-up: the runner bounds to the field's middle and stamps both feet twice; faceted lilac frame
-- ribs climb from the rim to a crown 48 up (the near arc in the camera's cone is left out), over a dusk mauve-brown floor
-- shade. Release: gravity lets go: palette bricks, dust slabs and gold loot drift up, turning (enemies Launch on the
-- server), a sand-gold zero-g haze hangs. The runner pinballs between the bricks for 1.0 s (each touch a burst), flips
-- at the crown and stamps down: a white column drops through the field, everything falls at once, the slam ring.
function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tU = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local field = (fp.parts and fp.parts[1]) or fp
	local C = floorAt(cast, field.origin or cast.casterFloor)
	local RAD = (field.radius or 30) * 0.95
	local CROWN = 52
	local d = cast.facing
	local slamAt = c
	for _, p in cast.parts do
		if p.index == 2 and type(p.at) == "number" then
			slamAt = p.at
		end
	end
	local liftAt = slamAt - 1.0
	for _, p in cast.parts do
		if p.index == 1 and type(p.at) == "number" then
			liftAt = p.at
		end
	end
	local startP = cast.petFloor or cast.casterFloor
	at(cast, k.windupAt, function()
		startRunner(cast)
	end)
	if cast.casterKind == "avatar" then
		ribbon(cast, handOf(cast), 1.4, 0.45, k.windupAt, slamAt + 0.2)
	end
	ribbon(cast, tasselOf(function()
		return cast.runner and cast.runner.model or nil
	end), 2.4, 0.5, k.windupAt, tU)
	-- the floor shade (the dark value layer under the field); no bright rim line (it read as a white disc across the
	-- lower frame, lead review 1)
	local shade = acquire(cast, "DiscRipple", { material = PLASTIC, color = pal.dark, size = Vector3.new(2 * RAD, 0.2, 2 * RAD) })
	element(cast, function(t)
		local on = ramp(t, k.windupAt + 0.1, k.windupAt + 0.5)
		local fade = 1 - ramp(t, slamAt + 0.4, tU)
		show(shade, CFrame.new(C + UP * 0.06), on * fade * 0.6, C)
		return t < tU
	end)
	-- frame ribs: arches from the far rim toward the crown, segment by segment. Only the far arc is built (more than
	-- 100 degrees round from the camera's side) and each rib stops at 72% of its arch, so no rib crosses the top of the
	-- frame: the frame reads as an object beyond the field, never as a dome round the camera (lead review 1, S17 lesson).
	local camera = Workspace.CurrentCamera
	local camDir = camera and unitFlat(camera.CFrame.Position - C, -d) or -d
	local ribN = if reduced then 8 else 12
	local segN = if reduced then 3 else 5
	local RIB_END = 0.72
	local ribs = {}
	for i = 0, ribN - 1 do
		local a = rad(22.5 + i * (360 / ribN))
		local dir = Vector3.new(math.sin(a), 0, math.cos(a))
		if dir:Dot(camDir) < math.cos(rad(100)) then
			local segs = {}
			for j = 1, segN do
				local part = bar(cast, if j == segN then Color3.fromRGB(255, 248, 236) else pal.saturated)
				if part then
					local shadePart = (not reduced) and bar(cast, pal.dark, PLASTIC)
					table.insert(segs, { part = part, shade = shadePart, s0 = RIB_END * (j - 1) / segN, s1 = RIB_END * j / segN })
				end
			end
			table.insert(ribs, { dir = dir, segs = segs, delay = (i % 3) * 0.06 })
		end
	end
	local function ribPoint(dir, s, collapse)
		local ang = s * math.pi * 0.5
		local rr = RAD * 0.92 * math.cos(ang) * (1 - 0.2 * collapse)
		local h = CROWN * math.sin(ang) * (1 - 0.85 * collapse)
		return C + dir * rr + UP * (h + 0.3)
	end
	element(cast, function(t)
		local collapse = outQuad(lin(t, slamAt, slamAt + 0.3))
		local fade = 1 - ramp(t, slamAt + 0.25, slamAt + 0.7)
		for _, rib in ribs do
			local grow = lin(t, k.windupAt + 0.15 + rib.delay, liftAt - 0.1)
			for _, sg in rib.segs do
				local vis = clamp((grow * RIB_END - sg.s0) / (sg.s1 - sg.s0), 0, 1)
				if vis > 0 and fade > 0 then
					local a = ribPoint(rib.dir, sg.s0, collapse)
					local b = ribPoint(rib.dir, sg.s0 + (sg.s1 - sg.s0) * vis, collapse)
					local u = (b - a).Magnitude > 0.05 and (b - a).Unit or Vector3.yAxis
					placeBar(sg.part, a - u * 0.2, b + u * 0.2, 1.1, 1 - 0.95 * fade) -- the block ran 0.4 past its points
					if sg.shade then
						placeBar(sg.shade, a - u * 0.1 + rib.dir * 0.6, b + u * 0.1 + rib.dir * 0.6, 1.7, 1 - 0.6 * fade)
					end
				else
					sg.part:SetTransparency(1)
					if sg.shade then
						sg.shade:SetTransparency(1)
					end
				end
			end
		end
		return t < slamAt + 0.75
	end)
	-- the drifting field: bricks, dust slabs and loot rise from the floor, turning slowly
	local rng_ = Random.new(cast.id and (tonumber(tostring(cast.id):match("%d+")) or 7) or 7)
	local drift = {}
	-- The hero: big palette bricks drifting up and turning, sand gold with lit sand-gold edges (the outline hull in a hot
	-- sand gold), a quarter lilac; dusk mauve-brown dust slabs are the dark value layer among them.
	local nBrick = if reduced then 10 else 16
	local edge = Color3.fromRGB(255, 226, 150)
	for i = 1, nBrick do
		local s = rng_:NextNumber(8, 12)
		local colour = if i % 4 == 0 then pal.saturated elseif i % 7 == 0 then pal.core:Lerp(pal.accent, 0.4) else pal.accent
		local name = if i % 4 == 0 then "BrickPlate" elseif i % 4 == 1 then "BrickChunk" else "BrickStudSlab"
		local h = acquire(cast, name, { material = PLASTIC, color = colour, size = Vector3.new(s, s * 0.55, s * 0.8), outline = true, outlineColor = edge })
		-- anywhere round the field, the near arc included, except a 9-stud lane on the camera's line to the middle
		local spot = C
		for _ = 1, 16 do
			local a = rng_:NextNumber(0, math.pi * 2)
			local rr = math.sqrt(rng_:NextNumber(0.1, 1)) * (RAD - 5)
			spot = C + Vector3.new(math.cos(a), 0, math.sin(a)) * rr
			local off = spot - C
			local along = off:Dot(camDir)
			local lateral = (off - camDir * along).Magnitude
			if along < 0 or lateral > 9 then
				break
			end
		end
		table.insert(drift, {
			h = h,
			base = spot,
			top = rng_:NextNumber(6, CROWN - 8),
			spin = Vector3.new(rng_:NextNumber(-1, 1), rng_:NextNumber(-1, 1), rng_:NextNumber(-1, 1)) * 0.8,
			delay = rng_:NextNumber(0, 0.18),
		})
	end
	for i = 1, (if reduced then 4 else 10) do
		local w = rng_:NextNumber(10, 15)
		local h = acquire(cast, "BrickPlate", { material = PLASTIC, color = pal.dark, size = Vector3.new(w, 0.9, w * 0.7), outline = false })
		local spot = C
		for _ = 1, 12 do
			local a = rng_:NextNumber(0, math.pi * 2)
			spot = C + Vector3.new(math.cos(a), 0, math.sin(a)) * rng_:NextNumber(4, RAD - 6)
			if (spot - C):Dot(camDir) < 0 then
				break
			end
		end
		local sign = if i % 2 == 0 then 1 else -1
		table.insert(drift, { h = h, base = spot, top = rng_:NextNumber(8, 40), spin = Vector3.new(0.5, 0.3, 0.4) * sign, delay = rng_:NextNumber(0, 0.12), slab = true })
	end
	-- dropped loot drifting up: white-hot stud clusters, the held frame's brightest points at both qualities
	for i = 1, (if reduced then 5 else 8) do
		local h = acquire(cast, "StudCluster", { material = NEON, color = Color3.fromRGB(255, 248, 236), size = Vector3.new(2.4, 1.5, 2.4) })
		local a = rng_:NextNumber(0, math.pi * 2)
		table.insert(drift, { h = h, base = C + Vector3.new(math.cos(a), 0, math.sin(a)) * rng_:NextNumber(3, RAD - 6), top = rng_:NextNumber(5, 26), spin = Vector3.new(0, 3, 0.6), delay = rng_:NextNumber(0, 0.25) })
		local _ = i
	end
	element(cast, function(t)
		if t < liftAt - 0.05 then
			return true
		end
		for _, b in drift do
			-- most of the rise in the first 0.45 s, then a slow drift for the rest of the pinball
			local rise = 0.85 * outQuad(lin(t, liftAt + b.delay, liftAt + b.delay + 0.45)) + 0.15 * lin(t, liftAt, slamAt - 0.05)
			local fall = lin(t, slamAt - 0.04, slamAt + 0.16)
			local y = (b.top * rise) * (1 - fall * fall) + 0.6
			local alpha = ramp(t, liftAt + b.delay - 0.02, liftAt + b.delay + 0.05) * (1 - ramp(t, slamAt + 0.35, tU - 0.2))
			local age = t - liftAt
			local p = b.base + UP * y
			show(b.h, CFrame.new(p) * CFrame.Angles(b.spin.X * age, b.spin.Y * age, b.spin.Z * age), alpha * (if b.slab then 0.85 else 1), p)
		end
		return t < tU
	end)
	at(cast, liftAt, function()
		burst(cast, "Energy", "RingPulse", { at = C + UP * 1, size = RAD * 1.8, flat = true, color = { emissive = pal.saturated } })
		for _, hgt in (if reduced then { 14 } else { 10, 24, 38 }) do
			if zep("ZeroGDrift") then
				burst(cast, LIB, "ZeroGDrift", { at = C + UP * hgt, size = 44, loopFor = slamAt - liftAt, color = { emissive = pal.accent, dark = pal.dark } })
			end
		end
	end)
	-- the pinball: waypoints on the drifting bricks, rising to the crown, then the flip and the stamp
	local stops = {}
	local nStops = 6
	table.sort(drift, function(a, b)
		return a.top < b.top
	end)
	for i = 1, nStops do
		local b = drift[math.clamp(math.floor(i * #drift / (nStops + 1)), 1, #drift)]
		table.insert(stops, b)
	end
	local pinStart = liftAt + 0.05
	local apexAt = slamAt - 0.22
	local stamp = slamAt - 0.08
	local hopIn = k.windupAt + 0.35
	local function brickPos(b, t)
		local rise = 0.85 * outQuad(lin(t, liftAt + b.delay, liftAt + b.delay + 0.45)) + 0.15 * lin(t, liftAt, slamAt - 0.05)
		return b.base + UP * (b.top * rise + 0.6)
	end
	element(cast, function(t)
		local g = cast.runner
		if not g then
			return t < tU
		end
		local out = {}
		local p, lift, face = C, 0, d
		if t < hopIn then
			local u = lin(t, k.windupAt, hopIn)
			p = startP:Lerp(C, u)
			lift = 8 * 4 * u * (1 - u)
			airPose(out, 1 - ramp(u, 0.2, 0.6), ramp(u, 0.4, 0.9), 0, 0)
		elseif t < pinStart then
			local s1 = math.max(0, math.sin(math.pi * lin(t, hopIn + 0.05, liftAt - 0.4)))
			local s2 = math.max(0, math.sin(math.pi * lin(t, liftAt - 0.38, liftAt)))
			stampPose(out, s1 + s2)
		elseif t < apexAt then
			local seg = (apexAt - pinStart) / (nStops + 1)
			local i = math.clamp(math.floor((t - pinStart) / seg) + 1, 1, nStops + 1)
			local a = if i == 1 then C else brickPos(stops[i - 1], t)
			local b = if i <= nStops then brickPos(stops[i], t) else C + UP * (CROWN - 2)
			local u = lin(t, pinStart + (i - 1) * seg, pinStart + i * seg)
			local q = a:Lerp(b, outQuad(u))
			p = Vector3.new(q.X, C.Y, q.Z)
			lift = q.Y - C.Y
			face = unitFlat(b - a, d)
			airPose(out, 1 - u, u, 0, 0)
		elseif t < stamp then
			local u = lin(t, apexAt, stamp)
			p, lift = C, CROWN - 2 - 3 * u
			airPose(out, 0.5, 0.5, 0, u)
		else
			local u = lin(t, stamp, slamAt)
			p = C
			lift = (CROWN - 5) * (1 - u * u)
			if t >= slamAt then
				lift = 1.6 * math.sin(math.pi * lin(t, slamAt + 0.15, slamAt + 0.6))
			end
			airPose(out, 0, 1, if t >= slamAt then 1 - ramp(t, slamAt, slamAt + 0.3) else 0, 0)
		end
		poseClone(g, out)
		local fade = 1 - ramp(t, tU - 0.3, tU - 0.05)
		placeClone(g, p, face, fade, lift)
		return t < tU
	end)
	-- each touch: a small burst on the brick
	local touchSeg = (apexAt - pinStart) / (nStops + 1)
	for i = 1, nStops do
		local b = stops[i]
		local tt = pinStart + i * touchSeg
		at(cast, tt, function()
			local q = brickPos(b, tt)
			b.spin = b.spin * 2.2
			burst(cast, "Impact", "ImpactFlash", { at = q, size = 5, color = { emissive = pal.core, dark = pal.dark } })
		end)
	end
	-- the stamp: a white column driven down through the field, then everything falls and the slam ring opens
	local column = acquire(cast, "PillarColumn", { material = NEON, color = Color3.fromRGB(255, 250, 242), size = Vector3.new(1.1, 2, 1.1) })
	local columnRim = acquire(cast, "PillarColumn", { material = NEON, color = pal.saturated, size = Vector3.new(5, 2, 5) })
	element(cast, function(t)
		if t < stamp - 0.02 then
			return true
		end
		local u = lin(t, stamp, slamAt)
		local bottom = CROWN * (1 - u)
		local height = math.max(1, CROWN + 2 - bottom)
		local alpha = ramp(t, stamp - 0.02, stamp + 0.02) * (1 - ramp(t, slamAt + 0.08, slamAt + 0.35))
		local w = 1 + 0.6 * ramp(t, slamAt, slamAt + 0.06)
		if column then
			column:SetSize(Vector3.new(1.1 * w, height, 1.1 * w))
		end
		if columnRim then
			columnRim:SetSize(Vector3.new(5 * w, height, 5 * w))
		end
		local base = C + UP * bottom
		show(column, CFrame.new(base), alpha, C)
		show(columnRim, CFrame.new(base), alpha * 0.85, C)
		return t < slamAt + 0.4
	end)
	floorRing(cast, C, field.radius or 30, slamAt, 0.12, tU)
	at(cast, slamAt, function()
		if zep("GravitySlam") then
			burst(cast, LIB, "GravitySlam", { at = C, size = 82, color = { emissive = pal.saturated, dark = pal.dark } })
		end
		burst(cast, "Impact", "ImpactFlash", { at = C + UP * 2, size = 22, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = C, size = RAD * 2, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
		burst(cast, "Impact", "CraterRim", { at = C, size = 22, flat = true, color = { emissive = pal.accent, dark = pal.dark } })
		if not reduced then
			burst(cast, "Impact", "RubbleSpray", { at = C, size = 30, color = { emissive = pal.accent, dark = pal.dark } })
		end
	end)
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
	for _, g in cast.trails do
		freeClone(g)
	end
	table.clear(cast.trails)
	for _, part in cast.ribbons do
		part:Destroy()
	end
	table.clear(cast.ribbons)
	endRunner(cast)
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
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(255, 247, 234),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(200, 168, 255),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(78, 52, 66),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(232, 188, 104),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		events = {},
		elements = {},
		handles = {},
		own = {},
		trails = {},
		ribbons = {},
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
			warn("[S26] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	local okRing, errRing = pcall(airRing, cast)
	if not okRing then
		stats.errors += 1
		stats.lastError = tostring(errRing)
		warn("[S26] airtime: " .. tostring(errRing))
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
					warn("[S26] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S26] element: " .. tostring(alive))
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
	"ConeShock", "RingTorus", "ShockDisc", "DiscRipple", "HelixRibbon", "HelixCoil", "CrescentThin", "CrescentThick",
	"StreakSheaf", "RingWall", "FunnelTornado", "SpiralDisc", "PillarColumn", "BrickChunk", "BrickPlate", "BrickStudSlab",
	"StudCluster",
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
	RunService:BindToRenderStep("ZephyrooCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
	end)
	task.spawn(function()
		if enabled() then
			pcall(Pool.Prewarm, MESHES, 2)
		end
	end)
	-- Preload the sheets this kit plays once at start (since v236 sheets requested while the switch is off warm when
	-- it turns on; no species re-warm).
	local list = {
		{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "DustSkirt" }, { "Impact", "DustColumn" },
		{ "Impact", "ShockRingGround" }, { "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" }, { "Impact", "CraterRim" }, { "Impact", "SmokeLinger" },
		{ "Energy", "EnergyImpact" }, { "Energy", "EnergyMotes" }, { "Energy", "MuzzleFlare" }, { "Energy", "RingPulse" },
		{ "Energy", "Starburst" },
	}
	if ZEP then
		for _, effect in { "BoundPlume", "AirRing", "ZeroGDrift", "GravitySlam" } do
			if ZEP[effect] then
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
	local out = { stats = table.clone(stats), casts = {}, library = ZEP ~= nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, runner = cast.runner and true or false })
	end
	return out
end

-- Cost of one live re-pose (R heel kick, every channel) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S26 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 0.5, contactAt = 0.58, tailUntil = 1.6, parts = {} }, casterKind = "pet" }
	local deltas = {}
	Perform.R(fake, 0.6, deltas)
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
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("ZephyrooStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "ZephyrooStudioBridge"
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
