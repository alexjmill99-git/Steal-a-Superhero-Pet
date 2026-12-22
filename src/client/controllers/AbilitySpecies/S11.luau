--!nonstrict
-- S11 Fogglass species hero layers (pet ability overhaul, Phase 4 batch 1). Loaded by CastDirector's species loader.
-- Template: S13 Haildrum (skinned body-plan seam), baseline-A copy (cast-clock endings, G19; law 11 per-part fade).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S11". The Cast Director draws the shared spectacle stack (aura, dim,
-- impact frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is
-- Fogglass's own: glass bubbles and their shard rings, the rolling fog bank and its lens wheel, the glass and real
-- frog copies with their tongues, the two ghost exposures of the field, the six lens walls with their eyes, beams and
-- the white bloom, the species Niagara layers, and the cast performance of the pet on FogglassRig (bones composed at
-- RenderPriority Character+2 onto BodyPlanPose's basis, the S13 seam). The avatar's body belongs to the universal
-- avatar cast clip: S11 writes no avatar joints; its hand-side effects (the cheek bubble) sit on the avatar's hand.
-- Every element runs on CastDirector.Clock(castId) and the server's part times, so drawn fronts meet the damage on
-- the first damaging frame (law 10). Casts end on the cast clock (a Director hold pauses it). Every species part
-- fades through GroundReaction.WarningFactor each frame (law 11), its column tested at no lower than the floor.
--
-- Hook "Illusions": false parts (glass, fog, ghosts, eyes) are drawn in glass and translucent sea green; real parts
-- (the finisher bubble, lens beams, the real copy's tongue, the snap, the bloom) are white-hot and soft pink.
--
-- Niagara: species systems baked from /Game/AbilityLib/Species/S11 (FogRoll, LensBeam, DewBloom, GlassBurst),
-- registered as library "Fogglass" by the generated Vfx/S11FogglassNiagara, plus shared Impact and Energy effects.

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
local Library = require(Shared:WaitForChild("Vfx"):WaitForChild("AbilityLibrary"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local Soft = nil -- shared soft-hero helper (retrofit F1): fog, mist and bank bodies are Niagara smoke, not balls
do
	local softModule = controllers:FindFirstChild("AbilitySoftVolume")
	if softModule and softModule:IsA("ModuleScript") then
		local ok, result = pcall(require, softModule)
		Soft = if ok then result else nil
	end
end

local KIT_ID = "S11"
local LIB = "Fogglass"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()

local Species = {}

-- ── Species Niagara library (generated: tree/src/shared/Vfx/S11FogglassNiagara.luau) ───────────────────────────
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S11FogglassNiagara")
	if generated then
		local ok, lib = pcall(require, generated)
		if ok and type(lib) == "table" then
			Library[LIB] = Library[LIB] or lib
			Species.Library = lib
		end
	end
end

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = { casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, copies = 0 }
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

local function turn(d, degrees)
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

local function onFloor(cast, p)
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z)
end

-- ── Law 11: enemy warnings win ────────────────────────────────────────────────────────────────────
-- Every frame, after the elements have posed this cast, each pooled mesh, own part and copy part whose centre lies
-- inside a live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most GroundReaction's warning
-- opacity. The column is tested at no lower than the floor (lead, 00:45): a part rising out of or sinking into the
-- floor is faded too. The element sets the unfaded value each frame; a part its element left alone gets it back.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	-- The lower of the true bottom and the gate's own test (centre minus half the unrotated Size.Y).
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if p.Y < floorY then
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
	for _, copy in cast.copies do
		for _, part in copy.parts do
			law11Part(part, floorY)
		end
	end
end

-- ── Camera cone (law 8): nothing opaque between the follow camera and the caster ─────────────────────
local function coneOpacity(cast, p, radius)
	local cam = Workspace.CurrentCamera
	local b = cast.casterNow
	if not cam or not b then
		return 1
	end
	local a = cam.CFrame.Position
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-3 then
		return 1
	end
	local u = clamp((p - a):Dot(ab) / len2, 0, 1)
	local d = (a + ab * u - p).Magnitude
	return ramp(d, radius * 0.6, radius)
end

-- Opacity for a part near the line from the camera to `target` (the Q hall centre): 1 clear of it, `floor` on it.
local function lineOpacity(target, p, radius)
	local cam = Workspace.CurrentCamera
	if not cam then
		return 1
	end
	local a = cam.CFrame.Position
	local ab = target - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-3 then
		return 1
	end
	local u = clamp((p - a):Dot(ab) / len2, 0, 1)
	if u >= 0.98 then
		return 1 -- at or past the target: not in front of it
	end
	return ramp((a + ab * u - p).Magnitude, radius * 0.5, radius)
end

-- ── Folder and own parts ─────────────────────────────────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S11Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S11Fx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 50 else 110
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = if shape == "disc" then Enum.PartType.Cylinder elseif shape == "ball" then Enum.PartType.Ball else Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.CFrame = PARK
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Transparency = 0
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0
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
	-- The pool's real-time expiry is only a leak guard (G19): endCast on the cast clock releases everything.
	opts.lifetime = 120
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

local function tints(pal, emissive)
	return { emissive = emissive or pal.saturated, dark = pal.dark }
end

-- ── Scheduler ────────────────────────────────────────────────────────────────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

-- The cast's soft field (smoke bodies on the shared helper), or nil when the helper is missing. Call it before the
-- move adds any element: elements run last-added first, so the flush added here runs after every layer has placed.
local function softField(cast)
	if cast.soft == nil then
		cast.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = cast.floorY
			cast.soft = Soft.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[S11] soft: " .. tostring(err))
				end,
			})
			table.insert(cast.elements, function(t)
				Soft.Flush(cast.soft, t)
				return t < cast.k.tailUntil + 0.1
			end)
		end
	end
	return cast.soft or nil
end

local function rngFor(cast, salt)
	local seed = 0
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Primitives ───────────────────────────────────────────────────────────────────────────────────

-- A flat floor ring (ShockDisc) at `centre` growing from d0 to d1 over [t0, t0 + grow], fading by t1.
local function floorRing(cast, centre, d0, d1, t0, grow, t1, color, startT)
	local base = onFloor(cast, centre) + UP * 0.06
	local h = acquire(cast, "ShockDisc", { material = Enum.Material.Neon, color = color, outline = false, transparency = 1 })
	if not h then
		return nil
	end
	element(cast, function(t)
		if t < t0 then
			h:PivotTo(PARK)
			return true
		end
		local d = d0 + (d1 - d0) * ramp(t, t0, t0 + grow)
		h:SetSize(Vector3.new(d, 0.065 * math.min(d, 6), d))
		h:PivotTo(CFrame.new(base))
		h:SetTransparency((startT or 0.15) + (1 - (startT or 0.15)) * ramp(t, t0 + grow, t1))
		return t < t1
	end)
	return h
end

-- An upright shard ring (RingTorus standing on its edge, facing `facing`), bottom on the floor at `p`.
local function standingRing(cast, p, facing, d0, d1, t0, grow, t1, color, material)
	local h = acquire(cast, "RingTorus", { material = material or Enum.Material.Neon, color = color, outline = false, transparency = 1 })
	if not h then
		return nil
	end
	local base = onFloor(cast, p)
	local f = unitFlat(facing)
	element(cast, function(t)
		if t < t0 then
			h:PivotTo(PARK)
			return true
		end
		local d = d0 + (d1 - d0) * outBack((t - t0) / grow)
		h:SetSize(Vector3.new(d, d * 0.104 * 1.6, d))
		-- the torus axis is its +Y: lay it along `f` so the ring stands facing the camera side
		h:PivotTo(CFrame.lookAt(base + UP * (d * 0.5), base + UP * (d * 0.5) + f) * CFrame.Angles(rad(90), 0, 0))
		h:SetTransparency(0.05 + 0.95 * ramp(t, t0 + grow, t1))
		return t < t1
	end)
	return h
end

-- A standing glass lens (the magnified false image) inside a shard ring, with a deep sea-green haze disc behind it
-- (the alpha-blended dark of law 5). Bottom on the floor at `p`, facing `facing`.
local function lensDisc(cast, p, facing, d0, d1, t0, grow, t1)
	local pal = cast.palette
	local glass = ownPart(cast, "disc")
	local haze = ownPart(cast, "disc")
	if not glass or not haze then
		return
	end
	glass.Material = Enum.Material.Glass
	glass.Color = pal.saturated:Lerp(pal.core, 0.5)
	glass.Reflectance = 0.15
	haze.Material = Enum.Material.SmoothPlastic
	haze.Color = pal.dark
	local base = onFloor(cast, p)
	local f = unitFlat(facing)
	element(cast, function(t)
		if t < t0 then
			glass.CFrame, haze.CFrame = PARK, PARK
			return true
		end
		local dd = d0 + (d1 - d0) * outBack((t - t0) / grow)
		local fade = ramp(t, t0 + grow, t1)
		local c0 = base + UP * (dd * 0.5)
		-- a Cylinder's axis is its X: point it at the camera side
		glass.Size = Vector3.new(0.3, dd * 0.92, dd * 0.92)
		glass.CFrame = CFrame.lookAt(c0, c0 + f) * CFrame.Angles(0, rad(90), 0)
		glass.Transparency = 0.4 + 0.6 * fade
		haze.Size = Vector3.new(0.3, dd * 1.08, dd * 1.08)
		haze.CFrame = CFrame.lookAt(c0 - f * 0.35, c0) * CFrame.Angles(0, rad(90), 0)
		haze.Transparency = 0.85 * fade -- opaque at peak: a translucent haze behind the glass lens would not be drawn (G5)
		return t < t1
	end)
end

-- A glass bubble (SphereShell, Glass) whose centre follows posFn(t) and diameter sizeFn(t) over [t0, t1).
local function bubble(cast, posFn, sizeFn, t0, t1, color)
	local h = acquire(cast, "SphereShell", { material = Enum.Material.Glass, color = color, outline = "highlight", outlineColor = cast.palette.complement, transparency = 0.3 })
	local rim = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = cast.palette.complement, outline = false, transparency = 0.82 })
	element(cast, function(t)
		if t < t0 or t >= t1 then
			if h then
				h:PivotTo(PARK)
			end
			if rim then
				rim:PivotTo(PARK)
			end
			return t < t1
		end
		local p, d = posFn(t), sizeFn(t)
		if h then
			h:SetSize(Vector3.new(d, d, d))
			h:PivotTo(CFrame.new(p) * CFrame.Angles(0, t * 2, 0))
			h:SetTransparency(0.3)
		end
		if rim then
			rim:SetSize(Vector3.new(d, d, d) * 1.06)
			rim:PivotTo(CFrame.new(p))
			rim:SetTransparency(0.82)
		end
		return true
	end)
	return h
end

-- Glass shards flung from `p` (own wedge blocks), falling under gravity, fading by t0 + life.
local function shards(cast, p, count, speed, size, t0, life, color, rnd)
	for _ = 1, count do
		local part = ownPart(cast, "block")
		if not part then
			return
		end
		part.Material = Enum.Material.Glass
		part.Color = color
		part.Size = Vector3.new(size * 0.25, size, size * 0.12)
		local dir = Vector3.new(rnd:NextNumber(-1, 1), rnd:NextNumber(0.1, 1), rnd:NextNumber(-1, 1)).Unit
		local v = dir * speed * rnd:NextNumber(0.6, 1)
		local spin = Vector3.new(rnd:NextNumber(-9, 9), rnd:NextNumber(-9, 9), rnd:NextNumber(-9, 9))
		local floorY = cast.floorY
		element(cast, function(t)
			if t < t0 then
				part.CFrame = PARK
				return true
			end
			local u = t - t0
			local pos = p + v * u - UP * (45 * u * u)
			if pos.Y < floorY + size * 0.3 then
				pos = Vector3.new(pos.X, floorY + size * 0.3, pos.Z)
			end
			part.CFrame = CFrame.new(pos) * CFrame.Angles(spin.X * u, spin.Y * u, spin.Z * u)
			part.Transparency = 0.25 + 0.75 * lin(t, t0 + life * 0.5, t0 + life)
			return u < life
		end)
	end
end

-- A beam cylinder between two points (BeamCylinder pivot at its start, along +Y).
local function placeBeam(h, a, b, width)
	local len = (b - a).Magnitude
	if len < 0.05 then
		h:PivotTo(PARK)
		return
	end
	h:SetSize(Vector3.new(width, len, width))
	local dir = (b - a) / len
	local ref = if math.abs(dir.Y) > 0.95 then Vector3.xAxis else UP
	local x = dir:Cross(ref).Unit
	local z = x:Cross(dir).Unit
	h:PivotTo(CFrame.fromMatrix(a, x, dir, z))
end

-- ── Cast performance on FogglassRig (skinned body-plan, BodyPlanPose profile) ─────────────────────────
-- Channels are bone names; deltas are model-space rotations about each bone's pivot (front -Z, up +Y, right +X;
-- +pitch raises the front), multiplied onto the bones BodyPlanPose drives (profile.drives) and written absolutely
-- on the rest, which reset when no cast poses them (S13 seam).
local CHANNELS = { "Body", "Head", "Jaw", "CheekL", "CheekR", "FrontL", "FrontR", "FrontLowerL", "FrontLowerR", "FrontPawL", "FrontPawR", "HindL", "HindR", "HindLowerL", "HindLowerR", "HindPawL", "HindPawR" }

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function boneRigFor(model, species)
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
	local profile = species and BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { map = {}, scale = (profile and profile.Scale) or 1, touched = {}, bones = bones }
	for _, name in CHANNELS do
		local bone = bones[name]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[name] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[name] == true }
		end
	end
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		local entry = rig.map[channel]
		if entry then
			local delta = d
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
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

local rigCache = setmetatable({}, { __mode = "k" })
local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local rig = boneRigFor(model, model:GetAttribute("SpeciesId") or KIT_ID)
	rigCache[model] = rig or false
	return rig
end

local function A(p, y, r)
	return CFrame.Angles(rad(p), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x, y, z)
end

-- Symmetric limb pair: left gets (p, y, r), right gets (p, -y, -r).
local function pair(out, base, p, y, r)
	out[base .. "L"] = A(p, y, r)
	out[base .. "R"] = A(p, -(y or 0), -(r or 0))
end

local function cheeks(out, swell)
	out.CheekL = T(-0.14 * swell, 0.04 * swell, 0) * A(0, 16 * swell, 6 * swell)
	out.CheekR = T(0.14 * swell, 0.04 * swell, 0) * A(0, -16 * swell, -6 * swell)
end

-- One distinct performance per move (from the frog's anatomy: the cheeks and jaw spit, the hind legs launch, the
-- front legs reach and clap, the head aims). info = { windupAt, releaseAt, contactAt, tailUntil, parts }.
local Perform = {}
Species.Perform = Perform

function Perform.M1(info, t, beat, finisher)
	local wa, ra, c, tu = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local k = if finisher then 1.7 else 1
	local load = ramp(t, wa, ra) * (1 - ramp(t, ra, ra + 0.05))
	local kick = ramp(t, ra - 0.02, ra + 0.04) * (1 - ramp(t, c + 0.08, tu))
	local side = if beat == 2 then 0 elseif beat == 3 then -1 else 1
	local out = {}
	out.Body = T(0, (0.05 * load + (if finisher then 0.5 else 0.12) * kick) * k, (0.1 * load - 0.2 * kick) * k) * A((4 * load - 6 * kick) * k, 8 * side * kick, 0)
	out.Head = A((14 * load - 20 * kick) * k, 10 * side * kick, 0)
	out.Jaw = A(-34 * kick * k, 0, 0)
	cheeks(out, 1.2 * load * k + 0.3 * kick)
	pair(out, "Front", (-8 * load + 10 * kick) * k, 0, 0)
	if finisher then
		pair(out, "Hind", 14 * load - 36 * kick, 0, 0)
		pair(out, "HindLower", -12 * load + 40 * kick, 0, 0)
		pair(out, "HindPaw", 8 * load - 30 * kick, 0, 0)
	end
	return out
end

function Perform.E(info, t)
	local wa, ra, c, tu = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local rear = ramp(t, wa, ra - 0.1) * (1 - ramp(t, ra - 0.05, ra + 0.1))
	local blow = ramp(t, ra - 0.05, ra + 0.1) * (1 - ramp(t, c + 2.5, tu))
	local breath = math.sin((t - ra) * 9) * blow
	local out = {}
	out.Body = T(0, 0.6 * rear - 0.14 * blow, 0.2 * rear - 0.3 * blow) * A(34 * rear - 10 * blow, 0, 0)
	pair(out, "Front", 48 * rear - 16 * blow, 0, 10 * rear)
	pair(out, "FrontLower", -26 * rear + 10 * blow, 0, 0)
	pair(out, "Hind", -18 * rear, 0, 0)
	pair(out, "HindLower", 22 * rear, 0, 0)
	out.Head = A(22 * rear - 12 * blow + 3 * breath, 0, 0)
	out.Jaw = A(-10 * rear - 36 * blow - 4 * breath, 0, 0)
	cheeks(out, 1.6 * rear + (0.7 + 0.3 * breath) * blow)
	return out
end

function Perform.F(info, t)
	local wa, c, tu = info.windupAt, info.contactAt, info.tailUntil
	local lashAt = c + 0.36
	local load = ramp(t, wa, wa + 0.16) * (1 - ramp(t, wa + 0.16, wa + 0.22))
	local u = lin(t, wa + 0.18, c)
	local air = if t > wa + 0.18 and t < c then math.sin(math.pi * u) else 0
	local land = ramp(t, c - 0.03, c + 0.04) * (1 - ramp(t, c + 0.12, c + 0.3))
	local lash = ramp(t, lashAt - 0.08, lashAt) * (1 - ramp(t, lashAt + 0.15, tu))
	local out = {}
	out.Body = T(0, -0.28 * load + 1.8 * air - 0.16 * land, -0.1 * air) * A(-6 * load + 12 * air - 8 * lash, 0, 0)
	pair(out, "Hind", 18 * load - 40 * air + 10 * land, 0, 0)
	pair(out, "HindLower", -16 * load + 46 * air - 10 * land, 0, 0)
	pair(out, "HindPaw", 10 * load - 36 * air, 0, 0)
	pair(out, "Front", -8 * load + 28 * air - 12 * land + 18 * lash, 0, 0)
	out.Head = A(-8 * load + 14 * air - 14 * lash, 0, 0)
	out.Jaw = A(-44 * lash - 10 * air, 0, 0)
	cheeks(out, 0.4 * air + 0.6 * lash)
	return out
end

function Perform.R(info, t)
	local wa, ra, c, tu = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local snapAt = c + 0.6
	local open = ramp(t, wa, ra) * (1 - ramp(t, snapAt - 0.03, snapAt + 0.02))
	local clap = ramp(t, snapAt - 0.03, snapAt + 0.02) * (1 - ramp(t, snapAt + 0.2, tu))
	local sway = math.sin((t - c) * 22) * open * ramp(t, c, c + 0.1)
	local out = {}
	out.Body = T(0, 0.05 * open - 0.12 * clap, 0.1 * clap) * A(4 * open - 6 * clap, 0, 3 * sway)
	pair(out, "Front", 10 * open + 8 * clap, 24 * open - 22 * clap, 28 * open - 18 * clap)
	pair(out, "FrontLower", -6 * open - 16 * clap, 0, 10 * open)
	out.Head = A(6 * open - 8 * clap, 4 * sway, 18 * open + 6 * sway)
	out.Jaw = A(-14 * clap, 0, 0)
	cheeks(out, 0.8 * open - 0.3 * clap)
	return out
end

function Perform.Q(info, t)
	local wa, c, tu = info.windupAt, info.contactAt, info.tailUntil
	local bloomAt = c + 2.4
	local rise = ramp(t, wa, wa + 1.0)
	local bow = ramp(t, bloomAt - 0.12, bloomAt + 0.06) * (1 - ramp(t, bloomAt + 0.7, tu))
	local stand = rise * (1 - bow) * (1 - ramp(t, bloomAt + 0.7, tu))
	-- a gaze nod toward each beam as it fires (beam k at c + 0.3 + 0.35k from wall at 30 + 60k + 180 degrees)
	local nod, look = 0, 0
	for kk = 0, 5 do
		local bt = c + 0.3 + 0.35 * kk
		local e = ramp(t, bt - 0.06, bt) * (1 - ramp(t, bt + 0.1, bt + 0.3))
		nod += e
		local ang = ((30 + 60 * kk + 180) % 360)
		if ang > 180 then
			ang -= 360
		end
		look += e * clamp(-ang * 0.25, -25, 25)
	end
	local out = {}
	out.Body = T(0, 0.85 * stand - 0.1 * bow, 0.12 * stand) * A(36 * stand - 12 * bow, look * 0.3, 0)
	pair(out, "Hind", -24 * stand, 0, 0)
	pair(out, "HindLower", 28 * stand, 0, 0)
	pair(out, "HindPaw", -20 * stand, 0, 0)
	pair(out, "Front", 38 * stand - 10 * bow, 0, 26 * stand)
	pair(out, "FrontLower", -14 * stand, 0, 0)
	out.Head = A(30 * stand - 28 * bow - 6 * nod, look, 0)
	out.Jaw = A(-12 * nod - 20 * bow, 0, 0)
	cheeks(out, 1.4 * stand + 0.4 * nod)
	return out
end

local function poseFor(cast, t)
	local f = Perform[cast.slot]
	if not f then
		return {}
	end
	if cast.slot == "M1" then
		return f(cast.info, t, cast.beat, cast.finisher)
	end
	return f(cast.info, t)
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

local function performPets()
	local started = os.clock()
	-- One re-pose per pet model per frame: the newest active cast of that pet owns its pose.
	local owner = {}
	for _, cast in casts do
		if cast.casterKind == "pet" and not cast.ended then
			local model = cast.model
			if not model or not model.Parent then
				model = companion(cast.userId, cast.speciesId)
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
		local rig = rigFor(model)
		if rig then
			local deltas = poseFor(cast, clockOf(cast))
			if next(deltas) then
				any = true
				reposeBones(rig, deltas)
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

-- ── Frog copies (F): a frozen, scaled copy of the caster's body ─────────────────────────────────────
-- Built from the owner's live FogglassRig companion when there is one (its bone poses copied, since :Clone() drops
-- Bone.Transform), else from ReplicatedStorage.FogglassRig. SpeciesId and OwnerUserId are removed so nothing treats a
-- copy as a pet. kind: "glass" (glass body, sea green, translucent) or "real" (the frog's own finish, pink rim).
local function frogCopy(cast, kind, height)
	local source = cast.model or companion(cast.userId, KIT_ID) or ReplicatedStorage:FindFirstChild("FogglassRig")
	if not source or not source:IsA("Model") then
		return nil
	end
	local ok, copy = pcall(function()
		return source:Clone()
	end)
	if not ok or not copy then
		return nil
	end
	copy:SetAttribute("SpeciesId", nil)
	copy:SetAttribute("OwnerUserId", nil)
	for name in copy:GetAttributes() do
		copy:SetAttribute(name, nil)
	end
	local parts = {}
	for _, d in copy:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") or d:IsA("BillboardGui") or d:IsA("Highlight") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Massless = true
			if d.Transparency >= 0.99 then
				d.Transparency = 1
			else
				table.insert(parts, d)
			end
		end
	end
	-- copy the live bone poses (the hop silhouette) before scaling
	if source.Parent and source ~= ReplicatedStorage:FindFirstChild("FogglassRig") then
		local live = {}
		for _, d in source:GetDescendants() do
			if d:IsA("Bone") then
				live[d.Name] = d.Transform
			end
		end
		for _, d in copy:GetDescendants() do
			if d:IsA("Bone") and live[d.Name] then
				d.Transform = live[d.Name]
			end
		end
	end
	local _, size = copy:GetBoundingBox()
	local scale = height / math.max(size.Y, 0.5)
	pcall(function()
		copy:ScaleTo(copy:GetScale() * scale)
	end)
	local pal = cast.palette
	for _, part in parts do
		if kind == "glass" then
			for _, sa in part:GetChildren() do
				if sa:IsA("SurfaceAppearance") or sa:IsA("Decal") or sa:IsA("Texture") then
					sa:Destroy()
				end
			end
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
			part.Material = Enum.Material.Glass
			part.Color = pal.saturated:Lerp(pal.core, 0.6)
			part.Transparency = 0.3
			part.Reflectance = 0.3
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = if kind == "glass" then 0.55 else 1
	hl.FillColor = if kind == "glass" then pal.core else pal.saturated
	hl.OutlineColor = if kind == "glass" then pal.core else pal.complement
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = copy
	copy.Name = "S11Copy_" .. kind
	copy:PivotTo(PARK)
	copy.Parent = getFolder()
	local rec = { model = copy, parts = parts, kind = kind, rig = boneRigFor(copy, nil), base = {}, highlight = hl }
	for _, part in parts do
		rec.base[part] = part.Transparency
	end
	table.insert(cast.copies, rec)
	stats.copies += 1
	return rec
end

local function copyTransparency(rec, extra)
	for _, part in rec.parts do
		local b = rec.base[part] or 0
		part.Transparency = 1 - (1 - b) * (1 - extra)
	end
	rec.highlight.OutlineTransparency = clamp(extra * 1.4, 0, 1)
	rec.highlight.FillTransparency = if rec.kind == "glass" then 0.55 + 0.45 * extra else 1
end

local function destroyCopies(cast)
	for _, rec in cast.copies do
		for _, part in rec.parts do
			law11Own[part] = nil
		end
		pcall(function()
			rec.model:Destroy()
		end)
		stats.copies -= 1
	end
	table.clear(cast.copies)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────

local M = {}

-- M1 Cheek pop: each beat spits three glass bubbles 6 across that arrive on the damaging frame, sit for a beat
-- magnifying what is behind them, then pop into shard rings 9 tall (false images: they Mark). The finisher is one
-- bubble 14 across lobbed onto the target that pops into an 18-tall ring of white shards (the real hit, x2 on Marks).
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local r, c, tu = k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 5)
	local beat = cast.beat or 1
	local casterF = cast.casterFloor
	local wa = k.windupAt
	-- the cheek bubble swelling on the source (pet cheek or avatar hand) through the wind-up
	local swellSize = if cast.finisher then 5 else 2.4
	bubble(cast, function()
		return cast.socket()
	end, function(t)
		return 0.4 + swellSize * ramp(t, wa, r)
	end, wa, r, pal.saturated:Lerp(pal.core, 0.4))
	if not cast.finisher then
		local points = {}
		if fp.kind == "lane" then
			for i, f in { 0.38, 0.62, 0.86 } do
				table.insert(points, fp.origin + fp.direction * fp.length * f + right(fp.direction) * (if i == 2 then 0 else (i - 2) * 2.6))
			end
		else
			local spread = if beat == 3 then 46 else 34
			for _, ang in { -spread, 0, spread } do
				table.insert(points, fp.origin + turn(fp.direction, ang) * fp.radius * (if ang == 0 then 0.66 else 0.58))
			end
		end
		local popAt = c
		at(cast, r, function()
			burst(cast, LIB, "GlassBurst", { at = cast.socket(), size = 6, color = tints(pal, pal.complement) })
		end)
		for i, p in points do
			local landing = onFloor(cast, p) + UP * 3.1
			local from
			bubble(cast, function(t)
				from = from or cast.socket()
				local u = lin(t, r, c)
				local arc = math.sin(math.pi * u) * 2.2
				return from:Lerp(landing, u) + UP * arc
			end, function(t)
				return 3 + 3 * ramp(t, r, c)
			end, r, popAt, pal.saturated:Lerp(pal.core, 0.45))
			local facing = casterF - p
			at(cast, popAt, function()
				burst(cast, LIB, "GlassBurst", { at = landing, size = 11, color = tints(pal, pal.complement) })
			end)
			if not (reduced and i == 2) then
				standingRing(cast, p, facing, 5, 10, popAt, 0.07, tu, pal.complement)
				lensDisc(cast, p, facing, 4.5, 9.4, popAt, 0.07, tu)
				local sh = acquire(cast, "ShardCluster", { material = Enum.Material.Glass, color = pal.saturated:Lerp(pal.core, 0.5), outline = false, transparency = 0.3 })
				if sh then
					local base = landing
					element(cast, function(t)
						if t < popAt then
							sh:PivotTo(PARK)
							return true
						end
						local d = 4 + 5 * outBack((t - popAt) / 0.08)
						sh:SetSize(Vector3.new(1, 0.53, 0.87) * d)
						sh:PivotTo(CFrame.new(base) * CFrame.Angles(0, (t - popAt) * 3, 0))
						sh:SetTransparency(0.3 + 0.7 * ramp(t, popAt + 0.08, tu))
						return t < tu
					end)
				end
			end
			floorRing(cast, p, 2, 9, popAt, 0.1, tu, pal.saturated, 0.35)
		end
	else
		-- Finisher: one bubble 14 across lobbed onto the target, landing on the damaging frame, popping 0.1 s later.
		local centre = fp.origin
		local landing = onFloor(cast, centre) + UP * 7
		local popAt = c
		-- release: a pink spit ring and a flare at the mouth (the burst lands on the release frame)
		at(cast, r, function()
			burst(cast, "Energy", "MuzzleFlare", { at = cast.socket(), size = 9, color = { emissive = pal.complement, core = pal.core, dark = pal.dark } })
			burst(cast, LIB, "GlassBurst", { at = cast.socket(), size = 8, color = tints(pal, pal.complement) })
		end)
		local spit = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
		if spit then
			element(cast, function(t)
				if t < r then
					spit:PivotTo(PARK)
					return true
				end
				local u = lin(t, r, r + 0.2)
				local dd = 3 + 8 * u
				local src = cast.socket()
				local dir = unitFlat(centre - src)
				spit:SetSize(Vector3.new(dd, 0.6, dd))
				spit:PivotTo(CFrame.lookAt(src + dir * (1 + 4 * u), src + dir * (2 + 4 * u)) * CFrame.Angles(rad(90), 0, 0))
				spit:SetTransparency(0.1 + 0.9 * u)
				return u < 1
			end)
		end
		local from
		bubble(cast, function(t)
			from = from or cast.socket()
			local u = lin(t, r, c)
			return from:Lerp(landing, u) + UP * (math.sin(math.pi * u) * 7)
		end, function(t)
			return 5 + 9 * ramp(t, r, c - 0.03)
		end, r, popAt + 0.02, pal.saturated:Lerp(pal.core, 0.35))
		-- a deep sea-green haze shell round the bubble (law 5's alpha dark); it encloses the glass, so its near side is
		-- drawn in front of it, and it lingers as a dark puff after the pop
		local hazeShell = acquire(cast, "SphereShell", { material = Enum.Material.SmoothPlastic, color = pal.dark, outline = false, transparency = 1 })
		if hazeShell then
			element(cast, function(t)
				if t < r then
					hazeShell:PivotTo(PARK)
					return true
				end
				local u = lin(t, r, c)
				local p = (from or cast.socket()):Lerp(landing, u) + UP * (math.sin(math.pi * u) * 7)
				local dd = (5 + 9 * ramp(t, r, c - 0.03)) * 1.18 * (1 + 0.5 * ramp(t, popAt, tu))
				hazeShell:SetSize(Vector3.new(dd, dd, dd))
				hazeShell:PivotTo(CFrame.new(p))
				hazeShell:SetTransparency(0.5 + 0.5 * ramp(t, popAt + 0.1, tu))
				return t < tu
			end)
		end
		at(cast, popAt, function()
			burst(cast, LIB, "GlassBurst", { at = landing, size = 24, color = tints(pal, pal.complement) })
			burst(cast, "Impact", "ImpactFlash", { at = onFloor(cast, centre), size = 12, color = { emissive = pal.core, dark = pal.dark } })
			shards(cast, landing, if reduced then 6 else 14, 26, 2.6, popAt, 0.55, pal.saturated:Lerp(pal.core, 0.5), rnd)
		end)
		local facing = casterF - centre
		standingRing(cast, centre, facing, 9, 30, popAt, 0.08, tu, pal.core) -- 30 across: 4% past the D-S 0.9 edge
		standingRing(cast, centre, facing, 6, 18, popAt + 0.03, 0.08, tu - 0.05, pal.complement)
		lensDisc(cast, centre, facing, 8, 27, popAt, 0.08, tu)
		local star = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 0 })
		if star then
			element(cast, function(t)
				if t < popAt then
					star:PivotTo(PARK)
					return true
				end
				local d = 6 + 8 * outBack((t - popAt) / 0.06)
				star:SetSize(Vector3.new(1, 0.935, 0.125) * d)
				star:PivotTo(CFrame.lookAt(landing, landing + unitFlat(facing)) * CFrame.Angles(0, math.pi, 0))
				star:SetTransparency(ramp(t, popAt + 0.08, popAt + 0.25))
				return t < popAt + 0.25
			end)
		end
		floorRing(cast, centre, 4, fp.radius * 2 * 0.97, popAt, 0.14, tu, pal.complement, 0.2)
	end
end

-- E Fogbank roll: the bank (lit sea-green mist 20 tall, its depth growing from the frog's mouth to 12) rolls the lane
-- on the server sweep's clock, a wheel of five lenses (28 across) turning inside it. Each lens comes over the top of
-- the wheel at its part time and flashes a focused white shaft down to the floor (the real hits, x2 on the fog's Marks).
function M.E(cast)
	local k, pal = cast.k, cast.palette
	local wa, r, c, tu = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 11)
	local field = softField(cast) -- first, so its flush runs after every layer below
	local lane = cast.fpPart(1) or cast.fp
	local O, d = lane.origin, lane.direction
	local side = right(d)
	local length = lane.length or 95
	local width = lane.width or 26
	local dur = 2.5
	local rollEnd = c + dur
	local function front(t)
		return length * lin(t, c, rollEnd)
	end
	local function depth(t)
		return math.min(12, math.max(1.5, front(t)))
	end
	local function bankCentre(t)
		return onFloor(cast, O + d * (front(t) - depth(t) * 0.5))
	end
	local function grow(t)
		return 0.6 + 0.4 * ramp(t, r - 0.25, c + 0.1)
	end
	local fade = function(t)
		return ramp(t, rollEnd, tu)
	end

	-- Wind-up: mist gathers and spirals into the frog's mouth (WindLines), a pink pulse in the cheeks.
	local wind = acquire(cast, "WindLines", { material = Enum.Material.Neon, color = pal.saturated:Lerp(pal.core, 0.3), outline = false, transparency = 1 })
	if wind then
		element(cast, function(t)
			if t >= r + 0.1 then
				wind:PivotTo(PARK)
				return false
			end
			local p = onFloor(cast, cast.socket())
			local hgt = 3 + 7 * ramp(t, wa, r)
			wind:SetSize(Vector3.new(0.82, 1, 0.92) * hgt * 1.1)
			wind:PivotTo(CFrame.new(p) * CFrame.Angles(0, -(t - wa) * 9, 0))
			wind:SetTransparency(0.35 + 0.65 * (1 - ramp(t, wa, wa + 0.3)) + 0.65 * ramp(t, r - 0.05, r + 0.1))
			return true
		end)
	end
	at(cast, wa + 0.05, function()
		burst(cast, LIB, "FogRoll", { at = function()
			return CFrame.new(onFloor(cast, cast.socket()))
		end, size = 12, color = tints(pal), loopFor = math.max(0.3, r - wa - 0.1) })
	end)

	-- The bank: billows tumbling forward over the crest, dark sea green with a lighter crest. A Niagara smoke body
	-- (shared helper): it rolls 38 studs/s, so its billow points only measure it and a locked volume per tone rides
	-- the bank. A mid-tone scalloped core sits inside it, so the wall keeps its body where the smoke thins.
	local billows = {}
	local bank = field and Soft.Body(d)
	local BODY_TONE = pal.dark:Lerp(pal.saturated, 0.35)
	local CREST_TONE = pal.dark:Lerp(pal.saturated, 0.6) -- lifted 1.55x on screen: lighter tones read neon cyan or clip to grey
	-- A wall 20 tall across the lane: a low row of five big billows, a high row of four, a light crest of four.
	local rows = if reduced
		then { { y = 5.5, dia = 12.5, cols = 4 }, { y = 12.5, dia = 11.5, cols = 3 }, { y = 17, dia = 7.5, cols = 3, crest = true } }
		else { { y = 5.5, dia = 12.5, cols = 5 }, { y = 12.5, dia = 11.5, cols = 4 }, { y = 17, dia = 7.5, cols = 4, crest = true } }
	local LAT = width * 0.5 - 5 -- outer billow centres; their edge stays within 10% of the lane edge
	for _, row in rows do
		for col = 1, row.cols do
			if field then
				table.insert(billows, {
					tok = Soft.Lobe(field, if row.crest then CREST_TONE else BODY_TONE, false, bank),
					lateral = -LAT + 2 * LAT * (col - 1) / math.max(1, row.cols - 1) + rnd:NextNumber(-0.8, 0.8),
					y = row.y,
					orbitR = rnd:NextNumber(1.2, 2.6),
					phase = rnd:NextNumber(0, math.pi * 2),
					dia = row.dia * rnd:NextNumber(0.92, 1.08),
					alpha = if row.crest then 0.85 else 1,
				})
			end
		end
	end
	local bankCore = field and acquire(cast, "DomeScallop", { material = Enum.Material.Neon, color = pal.dark:Lerp(pal.saturated, 0.42), outline = false, transparency = 1 })
	-- the foot: low mist left behind the bank, lagging 0.12-0.6 s and thinning (standing smoke points: it stays put)
	local trail = {}
	for i = 1, (if reduced then 3 else 6) do
		if field then
			table.insert(trail, { tok = Soft.Lobe(field, BODY_TONE), lag = 0.1 * i + 0.05, lateral = (if i % 2 == 0 then 1 else -1) * rnd:NextNumber(2, LAT) })
		end
	end
	element(cast, function(t)
		if t < r - 0.25 then
			if bankCore then
				bankCore:PivotTo(PARK)
			end
			return true
		end
		local centre = bankCentre(t)
		local g = grow(t)
		local f = fade(t)
		local roll = -(t - r) * 6 -- tumbling forward (the top moves along +d)
		for _, b in billows do
			local a = b.phase + roll
			local fwd = math.cos(a) * b.orbitR * (depth(t) / 12)
			local dia = b.dia * g * (1 + 0.3 * f)
			local up = math.max((b.y + math.sin(a) * b.orbitR) * g, dia * 0.5 - 0.5)
			local p = centre + d * fwd + side * b.lateral + UP * up
			Soft.Place(b.tok, p, dia * 0.5, b.alpha * (1 - f) * coneOpacity(cast, p, 9))
		end
		for _, b in trail do
			local tt = t - b.lag
			if tt >= c then
				local p = bankCentre(tt) - d * 4 + side * b.lateral + UP * 3.5
				local dia = 9 * (1 + b.lag)
				Soft.Place(b.tok, p, dia * 0.45, (1 - 0.6 * b.lag) * (1 - f) * coneOpacity(cast, p, 9))
			end
		end
		if bankCore then
			-- shown 0.12 s after the smoke, gone before it thins; 45% of the wall's width and half its height
			local show = ramp(t, r - 0.13, r + 0.05) * (1 - ramp(t, rollEnd - 0.35, rollEnd))
			if show <= 0.01 then
				bankCore:PivotTo(PARK)
			else
				local cw = width * 0.45 * g
				bankCore:SetSize(Vector3.new(cw, 10 * g, math.max(3, depth(t) * 0.7)))
				bankCore:PivotTo(CFrame.lookAt(centre, centre + d))
				bankCore:SetTransparency(1 - 0.85 * show * coneOpacity(cast, centre + UP * 5, 9))
			end
		end
		return t < tu
	end)
	at(cast, r, function()
		burst(cast, LIB, "FogRoll", { at = function()
			return CFrame.new(bankCentre(clockOf(cast)))
		end, size = 30, color = tints(pal), loopFor = (rollEnd - r) + 0.25 })
	end)

	-- The lens wheel: five glass lenses on spokes, axle across the lane at 13 up, radius 9.5; lens k crosses the top
	-- (straight up) at its beam part's time, so the shaft falls from the top lens.
	local beamTimes = {}
	for _, part in cast.parts do
		if part.index >= 2 then
			beamTimes[part.index - 1] = part.at
		end
	end
	local t1 = beamTimes[1] or (c + 0.36)
	local dt = ((beamTimes[5] or (t1 + 1.9)) - t1) / 4
	local omega = (2 * math.pi / 5) / math.max(dt, 0.1)
	local AXLE, SPOKE, LENS = 13, 10, 14
	local lenses = {}
	for i = 1, 5 do
		local disc = ownPart(cast, "disc")
		local rim = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
		if disc then
			disc.Material = Enum.Material.Glass
			disc.Color = pal.saturated:Lerp(pal.core, 0.45)
			disc.Reflectance = 0.2
		end
		lenses[i] = { disc = disc, rim = rim, at = beamTimes[i] or (t1 + dt * (i - 1)) }
	end
	local spokes = {}
	if not reduced then
		for i = 1, 5 do
			local s = ownPart(cast, "block")
			if s then
				s.Material = Enum.Material.Neon
				s.Color = pal.saturated:Lerp(pal.core, 0.3)
				spokes[i] = s
			end
		end
	end
	element(cast, function(t)
		if t < r - 0.2 then
			for _, L in lenses do
				if L.disc then
					L.disc.CFrame = PARK
				end
				if L.rim then
					L.rim:PivotTo(PARK)
				end
			end
			for _, s in spokes do
				s.CFrame = PARK
			end
			return true
		end
		local g = grow(t)
		local f = fade(t)
		local axle = bankCentre(t) + UP * AXLE * g
		for i, L in lenses do
			-- angle from the forward axis toward up; lens i is straight up (90 deg) at L.at, rolling forward
			local alpha = math.pi / 2 + omega * (L.at - t)
			local radial = (d * math.cos(alpha) + UP * math.sin(alpha))
			local centre = axle + radial * SPOKE * g
			local flash = ramp(t, L.at - 0.05, L.at) * (1 - ramp(t, L.at + 0.1, L.at + 0.35))
			-- paddle lens: its plane holds the radial direction and the axle; its normal is tangential
			local tangent = radial:Cross(side).Unit
			local dia = LENS * g * (1 + 0.15 * flash)
			if L.disc then
				L.disc.Size = Vector3.new(0.5, dia, dia)
				L.disc.CFrame = CFrame.fromMatrix(centre, tangent, radial, tangent:Cross(radial).Unit)
				L.disc.Color = pal.saturated:Lerp(pal.core, 0.45 + 0.55 * flash)
				L.disc.Material = if flash > 0.3 then Enum.Material.Neon else Enum.Material.Glass
				L.disc.Transparency = 1 - (1 - (0.25 - 0.15 * flash)) * (1 - f)
			end
			if L.rim then
				L.rim:SetSize(Vector3.new(dia, dia * 0.104 * 1.4, dia))
				L.rim:PivotTo(CFrame.fromMatrix(centre, radial, tangent))
				L.rim:SetTransparency(1 - (1 - (0.1 - 0.1 * flash)) * (1 - f))
			end
			local s = spokes[i]
			if s then
				s.Size = Vector3.new(0.6, SPOKE * g, 0.6)
				s.CFrame = CFrame.fromMatrix(axle + radial * SPOKE * g * 0.5, side, radial, side:Cross(radial).Unit)
				s.Transparency = 1 - 0.6 * (1 - f)
			end
		end
		return t < tu
	end)

	-- The five focused shafts: from the top lens to the floor at each beam disc, with a floor ring to the D-S edge.
	for i = 1, 5 do
		local L = lenses[i]
		local part = cast.fpPart(i + 1)
		local foot = onFloor(cast, if part then part.origin else (O + d * (9 + 18 * (i - 1))))
		local radius = (part and part.radius) or 16
		local tb = L.at
		local core = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
		local shell = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.saturated, outline = false, transparency = 1 })
		local cone = acquire(cast, "ConeShock", { material = Enum.Material.Neon, color = pal.saturated:Lerp(pal.core, 0.4), outline = false, transparency = 1 })
		element(cast, function(t)
			local on = ramp(t, tb - 0.02, tb + 0.01) * (1 - ramp(t, tb + 0.18, tb + 0.42))
			if on <= 0.01 then
				if core then
					core:PivotTo(PARK)
				end
				if shell then
					shell:PivotTo(PARK)
				end
				if cone then
					cone:PivotTo(PARK)
				end
				return t < tb + 0.5
			end
			local g = grow(t)
			local top = bankCentre(t) + UP * (AXLE + SPOKE) * g
			local foot2 = Vector3.new(foot.X, foot.Y, foot.Z)
			if core then
				placeBeam(core, foot2, top, 2.6 * on)
				core:SetTransparency(0)
			end
			if shell then
				placeBeam(shell, foot2, top, 9 * on)
				shell:SetTransparency(1 - 0.45 * on)
			end
			if cone then
				local cd = 14 * on
				cone:SetSize(Vector3.new(cd, cd * 0.9, cd))
				cone:PivotTo(CFrame.new(foot2 + UP * 0.2))
				cone:SetTransparency(1 - 0.6 * on)
			end
			return true
		end)
		at(cast, tb, function()
			burst(cast, LIB, "LensBeam", { at = foot, size = 30, color = tints(pal) })
			burst(cast, "Impact", "ShockRingGround", { at = foot, size = radius * 2 * 0.95, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
		floorRing(cast, foot, 3, radius * 2 * 0.96, tb, 0.14, tb + 0.7, pal.saturated:Lerp(pal.core, 0.3), 0.4)
	end
	-- Tail: the bank thins and the lenses crack at the lane end.
	at(cast, rollEnd, function()
		local p = bankCentre(rollEnd) + UP * 12
		burst(cast, LIB, "GlassBurst", { at = p, size = 26, color = tints(pal, pal.complement) })
		shards(cast, p, if reduced then 6 else 12, 22, 3, rollEnd, 0.7, pal.saturated:Lerp(pal.core, 0.5), rnd)
	end)
end

-- F False shore: three frog copies 13 tall hop out of the caster in a fan (left glass, right glass, centre real) and
-- tongue-lash: the glass ones on the damaging frame and 0.12 s later, each sweeping its side's F-M (Marks) and
-- shattering; the real one's pink tongue sweeps the whole fan last (x2 on the Marks) and pulls.
function M.F(cast)
	local k, pal = cast.k, cast.palette
	local wa, r, c, tu = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 17)
	local real = cast.fpPart(3) or cast.fp
	local O = onFloor(cast, real.origin)
	local d = real.direction
	local radius = real.radius or 32
	local HEIGHT = 13
	local plans = {
		{ kind = "glass", angle = -42, dist = 12, lashAt = c, part = cast.fpPart(1), sweep = { -95, 40 } },
		{ kind = "glass", angle = 42, dist = 12, lashAt = c + 0.12, part = cast.fpPart(2), sweep = { 95, -40 } },
		{ kind = "real", angle = 0, dist = 13, lashAt = c + 0.36, part = real, sweep = { -70, 70 } },
	}
	for i, plan in plans do
		local hopStart = wa + 0.04 + 0.03 * (i - 1)
		local land = onFloor(cast, O + turn(d, plan.angle) * plan.dist)
		local facing = turn(d, plan.angle * 0.5)
		local rec
		at(cast, hopStart, function()
			rec = frogCopy(cast, plan.kind, HEIGHT)
		end)
		local shatterAt = plan.lashAt + 0.14
		-- the landing splash on the release frame: a ring of dew and glass droplets round each copy
		floorRing(cast, land, 3, 12, r, 0.12, r + 0.5, if plan.kind == "real" then pal.complement else pal.saturated, 0.3)
		at(cast, r, function()
			shards(cast, land + UP * 1.2, if reduced then 4 else 9, 16, 1.6, r, 0.45, pal.saturated:Lerp(pal.core, 0.5), rnd)
			burst(cast, LIB, "GlassBurst", { at = land + UP * 3, size = 14, color = tints(pal, if plan.kind == "real" then pal.complement else pal.saturated) })
		end)
		local tongueTip = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = if plan.kind == "real" then pal.complement else pal.saturated:Lerp(pal.core, 0.4), outline = false, transparency = 1 })
		local tongue = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = if plan.kind == "real" then pal.complement else pal.saturated:Lerp(pal.core, 0.4), outline = false, transparency = 1 })
		local tongueCore = if plan.kind == "real" then acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 }) else nil
		local tipStar = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
		local swipe = acquire(cast, "CrescentThick", { material = Enum.Material.Neon, color = if plan.kind == "real" then pal.complement:Lerp(pal.core, 0.3) else pal.saturated:Lerp(pal.core, 0.65), outline = false, transparency = 1 })
		element(cast, function(t)
			if not rec then
				return t < hopStart + 0.2
			end
			local endAt = if plan.kind == "glass" then shatterAt else tu
			if t >= endAt then
				rec.model:PivotTo(PARK)
				for _, h in { tongueTip, tongue, tongueCore, swipe, tipStar } do
					if h then
						h:PivotTo(PARK)
					end
				end
				return false
			end
			-- hop: from the caster (scaled up out of it) along an arc to the landing spot, landing on the release frame
			local u = lin(t, hopStart, r)
			local pos = O:Lerp(land, smooth(u)) + UP * (math.sin(math.pi * u) * 6)
			local lashU = lin(t, plan.lashAt - 0.06, plan.lashAt + 0.1)
			local lunge = math.sin(math.pi * lashU) * 1.4
			pos += facing * lunge
			local cf = CFrame.lookAt(pos, pos + facing) * CFrame.Angles(rad(math.sin(math.pi * u) * -14), 0, 0)
			rec.model:PivotTo(cf)
			-- copy pose: crouch, stretch in the air, jaw opens for the lash
			if rec.rig then
				local air = math.sin(math.pi * u)
				local jaw = math.sin(math.pi * lashU)
				local pose = {}
				pair(pose, "Hind", -36 * air, 0, 0)
				pair(pose, "HindLower", 40 * air, 0, 0)
				pair(pose, "Front", 26 * air + 16 * jaw, 0, 0)
				pose.Head = A(10 * air - 12 * jaw, 0, 0)
				pose.Jaw = A(-46 * jaw, 0, 0)
				reposeBones(rec.rig, pose)
			end
			local appear = ramp(t, hopStart, hopStart + 0.12)
			local vanish = if plan.kind == "real" then ramp(t, plan.lashAt + 0.3, tu) else 0
			copyTransparency(rec, 1 - appear * (1 - vanish))
			-- tongue: from the mouth out to the swiping tip on the fan's arc, sweeping across its fan
			if lashU > 0 and lashU < 1 then
				local sweepU = smooth(lin(t, plan.lashAt - 0.02, plan.lashAt + 0.1))
				local ang = plan.sweep[1] + (plan.sweep[2] - plan.sweep[1]) * sweepU
				local reach = radius * 0.85
				local tip = onFloor(cast, (plan.part and plan.part.origin or O) + turn(d, ang) * reach) + UP * 1.6
				local mouth = pos + UP * HEIGHT * 0.45 + facing * HEIGHT * 0.6
				local w = if plan.kind == "real" then 3.2 else 2.2
				local ext = math.sin(math.pi * lashU)
				local tipNow = mouth:Lerp(tip, math.min(1, ext * 1.3))
				if tongue then
					placeBeam(tongue, mouth, tipNow, w)
					tongue:SetTransparency(if plan.kind == "real" then 0 else 0.35)
				end
				if tongueCore then
					placeBeam(tongueCore, mouth, tipNow, w * 0.45)
					tongueCore:SetTransparency(0)
				end
				if tongueTip then
					tongueTip:SetSize(Vector3.new(4.5, 4.5, 4.5))
					tongueTip:PivotTo(CFrame.new(tipNow))
					tongueTip:SetTransparency(0)
				end
				if tipStar then
					local cam = Workspace.CurrentCamera
					local toward = if cam then unitFlat(cam.CFrame.Position - tipNow) else -d
					tipStar:SetSize(Vector3.new(1, 0.935, 0.125) * (if plan.kind == "real" then 10 else 7) * ext)
					tipStar:PivotTo(CFrame.lookAt(tipNow, tipNow - toward))
					tipStar:SetTransparency(0)
				end
				if swipe then
					-- a flat crescent across the swept arc, inside the fan (radius 0.9), at 1.2 studs
					local mid = plan.sweep[1] + (plan.sweep[2] - plan.sweep[1]) * sweepU * 0.5
					local span = math.abs(plan.sweep[2] - plan.sweep[1]) * sweepU
					local chord = 2 * reach * math.sin(rad(math.max(span, 10) * 0.5))
					local origin = onFloor(cast, plan.part and plan.part.origin or O)
					local midDir = turn(d, mid)
					local sag = reach * math.cos(rad(math.max(span, 10) * 0.5))
					local centre = origin + midDir * ((sag + reach) * 0.5) + UP * 1.2
					swipe:SetSize(Vector3.new(chord, 0.6, math.max(2, reach - sag)))
					swipe:PivotTo(CFrame.lookAt(centre, centre + midDir)) -- bulges along -Z: outward
					swipe:SetTransparency(if plan.kind == "real" then 0.05 else 0.25)
				end
			else
				for _, h in { tongueTip, tongue, tongueCore, tipStar } do
					if h then
						h:PivotTo(PARK)
					end
				end
				if swipe then
					if t > plan.lashAt + 0.1 and t < plan.lashAt + 0.4 then
						swipe:SetTransparency(0.1 + 0.9 * lin(t, plan.lashAt + 0.1, plan.lashAt + 0.4))
					else
						swipe:PivotTo(PARK)
					end
				end
			end
			return true
		end)
		at(cast, plan.lashAt, function()
			local origin = onFloor(cast, plan.part and plan.part.origin or O)
			burst(cast, "Impact", "ShockRingGround", { at = origin + turn(d, (plan.sweep[1] + plan.sweep[2]) * 0.5) * radius * 0.55, size = radius * 0.8, flat = true, color = { emissive = if plan.kind == "real" then pal.complement else pal.saturated, dark = pal.dark } })
		end)
		if plan.kind == "glass" then
			at(cast, shatterAt, function()
				local p = land + UP * HEIGHT * 0.5
				burst(cast, LIB, "GlassBurst", { at = p, size = 22, color = tints(pal, pal.saturated) })
				shards(cast, p, if reduced then 4 else 8, 30, 3.2, shatterAt, 0.6, pal.saturated:Lerp(pal.core, 0.5), rnd)
				local sh = acquire(cast, "ShardCluster", { material = Enum.Material.Glass, color = pal.saturated:Lerp(pal.core, 0.5), outline = false, transparency = 0.3 })
				if sh then
					element(cast, function(t)
						local dd = 8 + 8 * outBack((t - shatterAt) / 0.1)
						sh:SetSize(Vector3.new(1, 0.53, 0.87) * dd)
						sh:PivotTo(CFrame.new(p) * CFrame.Angles(0, (t - shatterAt) * 2, 0))
						sh:SetTransparency(0.3 + 0.7 * ramp(t, shatterAt + 0.1, shatterAt + 0.45))
						return t < shatterAt + 0.45
					end)
				end
			end)
		else
			at(cast, plan.lashAt, function()
				burst(cast, LIB, "LensBeam", { at = onFloor(cast, O + d * radius * 0.6), size = 26, color = tints(pal, pal.complement) })
			end)
			floorRing(cast, O + d * 0.5, 4, radius * 1.9, plan.lashAt, 0.16, tu, pal.complement, 0.5)
		end
	end
end

-- R Double exposure: a pink and a green glass exposure of the field (domes 40 across, 19 tall, over tinted floor
-- discs) open on the damaging frame (Marks), slide 3.5 studs apart with a film jitter for 0.6 s, then snap together
-- (the real hit, x2 on the Marks, Stun) in a white ring flash; a faint double ring outlives it.
function M.R(cast)
	local k, pal = cast.k, cast.palette
	local wa, r, c, tu = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 23)
	local disc = cast.fpPart(1) or cast.fp
	local P = onFloor(cast, disc.origin)
	local radius = disc.radius or 22
	local aim = disc.direction or -Vector3.zAxis
	local side = right(aim)
	local snapAt = c + 0.6
	local DOME = radius * 2 * 0.9
	local SLIDE = 3.5

	-- Wind-up: the field's outline traces itself and lifts (a thin pink ring), a white seam line across the middle.
	local outline = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
	if outline then
		element(cast, function(t)
			local dd = radius * 2 * 0.97
			outline:SetSize(Vector3.new(dd, 0.6, dd))
			outline:PivotTo(CFrame.new(P + UP * (0.2 + 0.8 * ramp(t, wa, c))) * CFrame.Angles(0, t * 0.8, 0))
			outline:SetTransparency(1 - 0.75 * ramp(t, wa, r) * (1 - ramp(t, snapAt, snapAt + 0.15)))
			return t < snapAt + 0.15
		end)
	end
	local seam = ownPart(cast, "block")
	if seam then
		seam.Material = Enum.Material.Neon
		seam.Color = pal.core
		element(cast, function(t)
			local on = ramp(t, r - 0.2, c) * (1 - ramp(t, c, c + 0.12))
			if on <= 0.01 then
				seam.CFrame = PARK
				return t < c + 0.12
			end
			seam.Size = Vector3.new(0.5, 18 * on, radius * 1.8)
			seam.CFrame = CFrame.lookAt(P + UP * 9 * on, P + UP * 9 * on + aim)
			seam.Transparency = 0.1
			return true
		end)
	end

	-- The two exposures.
	local exposures = {}
	for i, col in { pal.complement, pal.saturated } do
		local sign = if i == 1 then -1 else 1
		local shell = acquire(cast, "DomeSmooth", { material = Enum.Material.Glass, color = col:Lerp(pal.core, 0.25), outline = "highlight", outlineColor = col, transparency = 1 })
		local haze = (not reduced) and acquire(cast, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = pal.dark, outline = false, transparency = 1 }) or nil
		local floorDisc = ownPart(cast, "disc")
		if floorDisc then
			floorDisc.Material = Enum.Material.Glass
			floorDisc.Color = col
		end
		local ring = acquire(cast, "RingWall", { material = Enum.Material.Neon, color = col, outline = false, transparency = 1 })
		table.insert(exposures, { sign = sign, shell = shell, haze = haze, floorDisc = floorDisc, ring = ring, col = col })
	end
	element(cast, function(t)
		if t < c then
			for _, e in exposures do
				for _, h in { e.shell, e.haze, e.ring } do
					if h then
						h:PivotTo(PARK)
					end
				end
				if e.floorDisc then
					e.floorDisc.CFrame = PARK
				end
			end
			return true
		end
		local open = outBack((t - c) / 0.12)
		local slide = SLIDE * smooth(lin(t, c, snapAt - 0.04)) * (1 - lin(t, snapAt - 0.04, snapAt))
		local jitter = 0.35 * math.sin((t - c) * 70) * (1 - lin(t, snapAt - 0.1, snapAt))
		local gone = ramp(t, snapAt, snapAt + 0.1)
		for _, e in exposures do
			local offset = side * e.sign * (slide + jitter) + aim * e.sign * 0.6 * slide
			local base = P + offset
			local dd = DOME * (0.85 + 0.15 * open)
			if e.shell then
				e.shell:SetSize(Vector3.new(dd, dd * 0.4717, dd))
				e.shell:PivotTo(CFrame.new(base) * CFrame.Angles(0, e.sign * (t - c) * 0.6, 0))
				e.shell:SetTransparency(0.5 + 0.5 * gone)
			end
			if e.haze then
				e.haze:SetSize(Vector3.new(dd, dd * 0.4717, dd) * 0.96)
				e.haze:PivotTo(CFrame.new(base))
				e.haze:SetTransparency(0.8 + 0.2 * gone)
			end
			if e.floorDisc then
				e.floorDisc.Size = Vector3.new(0.12, dd * 0.98, dd * 0.98)
				e.floorDisc.CFrame = CFrame.new(base + UP * 0.08) * CFrame.Angles(0, 0, rad(90))
				e.floorDisc.Transparency = 0.6 + 0.4 * gone
			end
			if e.ring then
				e.ring:SetSize(Vector3.new(dd, 3.2, dd))
				e.ring:PivotTo(CFrame.new(base) * CFrame.Angles(0, -(t - c) * 2, 0))
				e.ring:SetTransparency(0.35 + 0.65 * gone)
			end
		end
		return t < snapAt + 0.12
	end)
	at(cast, c, function()
		burst(cast, LIB, "GlassBurst", { at = P + UP * 8 + side * 4, size = 22, color = tints(pal, pal.complement) })
		burst(cast, LIB, "GlassBurst", { at = P + UP * 8 - side * 4, size = 22, color = tints(pal, pal.saturated) })
	end)

	-- The snap: a white ring wall flashes on the edge, a white star at the centre, the floor print, glass shards.
	local flash = acquire(cast, "RingWall", { material = Enum.Material.Neon, color = pal.complement:Lerp(pal.core, 0.55), outline = false, transparency = 1 })
	if flash then
		element(cast, function(t)
			if t < snapAt then
				flash:PivotTo(PARK)
				return true
			end
			local u = lin(t, snapAt, snapAt + 0.45)
			local dd = radius * 2 * (0.9 + 0.08 * u)
			flash:SetSize(Vector3.new(dd, 15 * (1 - 0.7 * u), dd))
			flash:PivotTo(CFrame.new(P) * CFrame.Angles(0, u * 2, 0))
			flash:SetTransparency(0.3 + 0.7 * smooth(u))
			return u < 1
		end)
	end
	local star = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
	if star then
		element(cast, function(t)
			if t < snapAt then
				star:PivotTo(PARK)
				return true
			end
			local dd = 8 + 12 * outBack((t - snapAt) / 0.06)
			local cam = Workspace.CurrentCamera
			local toward = if cam then unitFlat(cam.CFrame.Position - P) else -aim
			star:SetSize(Vector3.new(1, 0.935, 0.125) * dd)
			star:PivotTo(CFrame.lookAt(P + UP * 9, P + UP * 9 - toward))
			star:SetTransparency(ramp(t, snapAt + 0.08, snapAt + 0.3))
			return t < snapAt + 0.3
		end)
	end
	at(cast, snapAt, function()
		burst(cast, LIB, "DewBloom", { at = P + UP * 9, size = 26, color = tints(pal, pal.complement) })
		burst(cast, "Impact", "ShockRingGround", { at = P, size = radius * 2 * 0.95, flat = true, color = { emissive = pal.core, dark = pal.dark } })
		shards(cast, P + UP * 8, if reduced then 6 else 16, 30, 3, snapAt, 0.7, pal.saturated:Lerp(pal.core, 0.5), rnd)
	end)
	floorRing(cast, P, radius, radius * 2 * 0.96, snapAt, 0.1, tu, pal.core, 0.1)
	-- the afterimage: two thin offset rings (pink and green) that outlive the snap
	for i, col in { pal.complement, pal.saturated } do
		local ghost = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = col, outline = false, transparency = 1 })
		if ghost then
			local off = side * (if i == 1 then -0.9 else 0.9)
			element(cast, function(t)
				if t < snapAt + 0.05 then
					ghost:PivotTo(PARK)
					return true
				end
				local dd = radius * 2 * 0.93
				ghost:SetSize(Vector3.new(dd, 0.5, dd))
				ghost:PivotTo(CFrame.new(P + off + UP * 0.15))
				ghost:SetTransparency(0.3 + 0.7 * ramp(t, snapAt + 0.2, tu))
				return t < tu
			end)
		end
	end
end

-- Q Hall of dew: six glass lens walls 40 tall rise on a hexagon round the field (none on the camera side) and turn;
-- each shows a giant frog's eye. The eyes open on the damaging frame (Marks). The walls align one at a time and fire
-- a beam across the field to the opposite wall, 26 up (Marks), its focused light drawn on the floor along the lane;
-- when all six cross, the crossing point blooms into a white sphere 40 across (centred 26 up, the real hit, x2,
-- Launch), a floor ring races to the edge and the walls crack and fall outward.
function M.Q(cast)
	local k, pal = cast.k, cast.palette
	local wa, c, tu = k.windupAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 29)
	local soft = softField(cast) -- first, so its flush runs after every layer below
	local field = cast.fpPart(1) or cast.fp
	local P = onFloor(cast, field.origin)
	local R = field.radius or 30
	local aim = field.direction or -Vector3.zAxis
	local HEIGHT, PLINTH, EYE_Y, WIDTH = 40, 6, 14, 21 -- walls 40 tall on 6-stud plinths (tops 46); eyes, beams and bloom 14 up
	local EYE_ON_PANE = EYE_Y - PLINTH
	local bloomAt = c + 2.4
	for _, part in cast.parts do
		if part.index == 8 then
			bloomAt = part.at
		end
	end
	local beamAt = {}
	for kk = 0, 5 do
		beamAt[kk] = c + 0.3 + 0.35 * kk
		for _, part in cast.parts do
			if part.index == kk + 2 then
				beamAt[kk] = part.at
			end
		end
	end
	local function wallDir(kk)
		return turn(aim, 30 + 60 * kk)
	end
	local walls = {}
	for kk = 0, 5 do
		local pos = P + wallDir(kk) * (R - 5) -- inset: every plinth corner ends >= 1.5 studs inside the D-L edge (law 10)
		-- SmoothPlastic, not Glass: Roblox draws no translucent part behind Glass, and the bloom stands behind these walls
		-- deep sea-green haze in the frames (the real dark that frames the bright crossing), lit-rim highlight
		local pane = acquire(cast, "GlassPane", { material = Enum.Material.SmoothPlastic, color = pal.dark:Lerp(pal.saturated, 0.3), outline = "highlight", outlineColor = pal.saturated:Lerp(pal.core, 0.4), transparency = 1 })
		local sclera = ownPart(cast, "disc")
		local iris = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
		local pupil = ownPart(cast, "disc")
		local glint = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 }) -- the eye's highlight (a kit mesh, as S28's blob highlight)
		local plinth = ownPart(cast, "block")
		if plinth then
			plinth.Material = Enum.Material.SmoothPlastic -- a pale translucent step, so the near plinths never wall off the field
			plinth.Color = pal.dark:Lerp(pal.saturated, 0.15)
		end
		if sclera then
			sclera.Material = Enum.Material.Neon
			sclera.Color = Color3.fromRGB(255, 214, 150):Lerp(pal.complement, 0.35)
		end
		if pupil then
			pupil.Material = Enum.Material.SmoothPlastic
			pupil.Color = pal.dark
		end
		walls[kk] = { pos = pos, pane = pane, plinth = plinth, sclera = sclera, iris = iris, pupil = pupil, glint = glint, rise = wa + 0.08 * kk, phase = rnd:NextNumber(0, 6) }
	end
	local fall = function(t)
		return ramp(t, bloomAt + 0.25, bloomAt + 0.9)
	end
	element(cast, function(t)
		for kk, w in walls do
			local up = outBack(lin(t, w.rise, w.rise + 1.0)) -- 0 -> 1, from 40 below the floor
			local toward = unitFlat(P - w.pos)
			-- turning: swing away and back until its beam, then aligned (facing the centre)
			local align = ramp(t, beamAt[kk] - 0.25, beamAt[kk] - 0.05)
			local swing = math.sin((t - wa) * 2.2 + w.phase) * 38 * ramp(t, wa + 0.6, wa + 1.1) * (1 - align)
			local face = turn(toward, swing)
			local tilt = fall(t) * 72
			local base = w.pos + UP * (PLINTH + (HEIGHT + PLINTH) * (up - 1))
			local frame = CFrame.lookAt(base, base + face) * CFrame.Angles(rad(tilt), 0, 0) -- top tips back, away from the field
			local cone = coneOpacity(cast, base + UP * HEIGHT * 0.5, 14)
			cone = math.min(cone, 0.35 + 0.65 * lineOpacity(P + UP * EYE_Y, base + UP * EYE_Y, 15))
			local gone = ramp(t, bloomAt + 0.6, tu)
			if w.plinth then
				-- the plinth faces the centre and never swings (a swinging plinth threw its corners past the edge)
				w.plinth.Size = Vector3.new(17, PLINTH, 3)
				w.plinth.CFrame = CFrame.lookAt(base - UP * (PLINTH * 0.5), base - UP * (PLINTH * 0.5) + toward)
				w.plinth.Transparency = 1 - (1 - 0.3) * cone * (1 - gone)
			end
			if w.pane then
				w.pane:SetSize(Vector3.new(WIDTH, HEIGHT, 1.2))
				w.pane:PivotTo(frame)
				w.pane:SetTransparency(1 - (1 - 0.42) * cone * (1 - gone))
			end
			-- the eye on the inner face, 26 up: opens on the damaging frame, flares as its beam fires
			local open = ramp(t, c - 0.08, c + 0.05)
			local flare = ramp(t, beamAt[kk] - 0.04, beamAt[kk]) * (1 - ramp(t, beamAt[kk] + 0.12, beamAt[kk] + 0.35))
			local eyeCf = frame * CFrame.new(0, EYE_ON_PANE, -0.9)
			local vis = cone * (1 - gone)
			if w.sclera then
				w.sclera.Size = Vector3.new(0.3, 15 * (0.08 + 0.92 * open), 18)
				w.sclera.CFrame = eyeCf * CFrame.Angles(0, rad(90), 0)
				w.sclera.Color = Color3.fromRGB(255, 214, 150):Lerp(pal.complement, 0.35):Lerp(pal.core, 0.6 * flare)
				w.sclera.Transparency = 1 - (0.05 + 0.9 * open) * vis
			end
			if w.iris then
				w.iris:SetSize(Vector3.new(14, 1.8, 14 * (0.1 + 0.9 * open)))
				w.iris:PivotTo(eyeCf * CFrame.new(0, 0, -0.25) * CFrame.Angles(rad(90), 0, 0))
				w.iris:SetTransparency(1 - open * vis)
			end
			if w.pupil then
				-- the treefrog's horizontal slit pupil, narrowing as the eye flares
				w.pupil.Size = Vector3.new(0.3, 5.2 * (1 - 0.5 * flare) * open + 0.05, 13)
				w.pupil.CFrame = eyeCf * CFrame.new(0, 0, -0.45) * CFrame.Angles(0, rad(90), 0)
				w.pupil.Transparency = 1 - open * vis
			end
			if w.glint then
				w.glint:SetSize(Vector3.new(1.6, 1.6, 1.6))
				w.glint:PivotTo(eyeCf * CFrame.new(-3, 2.8, -0.7))
				w.glint:SetTransparency(1 - open * vis)
			end
		end
		return t < tu
	end)
	at(cast, c, function()
		for kk = 0, 5 do
			burst(cast, LIB, "GlassBurst", { at = walls[kk].pos + UP * EYE_Y, size = 16, color = tints(pal, pal.complement) })
		end
	end)

	-- The beams: wall k to wall k + 3, 26 up, core + coloured shell + a Niagara beam strip; light on the floor along
	-- the damage lane; flashes at both ends. All burn until the bloom.
	for kk = 0, 5 do
		local col = if kk % 2 == 0 then pal.complement else pal.saturated
		local a = walls[kk].pos + UP * EYE_Y
		local b = walls[(kk + 3) % 6].pos + UP * EYE_Y
		local core = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
		local shell = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = col, outline = false, transparency = 1 })
		local lanePart = cast.fpPart(kk + 2)
		local caustic = ownPart(cast, "block")
		if caustic then
			caustic.Material = Enum.Material.SmoothPlastic
			caustic.Color = col:Lerp(pal.core, 0.3)
		end
		local tb = beamAt[kk]
		element(cast, function(t)
			local on = ramp(t, tb - 0.02, tb + 0.03) * (1 - ramp(t, bloomAt + 0.05, bloomAt + 0.35))
			local burstW = 1 + 0.6 * (1 - ramp(t, tb, tb + 0.15))
			if on <= 0.01 then
				if core then
					core:PivotTo(PARK)
				end
				if shell then
					shell:PivotTo(PARK)
				end
				if caustic then
					caustic.CFrame = PARK
				end
				return t < bloomAt + 0.4
			end
			local grow = lin(t, tb - 0.02, tb + 0.06)
			local bNow = a:Lerp(b, grow)
			if core then
				placeBeam(core, a, bNow, 4.2 * burstW)
				core:SetTransparency(0)
			end
			if shell then
				placeBeam(shell, a, bNow, 15 * burstW)
				shell:SetTransparency(1 - 0.65 * on)
			end
			if caustic and lanePart then
				local w = (lanePart.width or 17) * 0.94
				local len = (lanePart.length or 59.5) * grow
				local o = onFloor(cast, lanePart.origin)
				local dir = lanePart.direction
				caustic.Size = Vector3.new(w, 0.14, math.max(len, 0.2))
				caustic.CFrame = CFrame.lookAt(o + dir * len * 0.5 + UP * 0.1, o + dir * (len + 1) + UP * 0.1)
				caustic.Transparency = 1 - 0.5 * on
			end
			return true
		end)
		at(cast, tb, function()
			burst(cast, LIB, "LensBeam", { at = onFloor(cast, walls[kk].pos), size = 32, color = tints(pal, col) })
			burst(cast, "Energy", "MuzzleFlare", { at = a, size = 14, color = { emissive = col, core = pal.core, dark = pal.dark } })
		end)
		at(cast, tb + 0.06, function()
			burst(cast, "Energy", "EnergyImpact", { at = b, size = 14, color = { emissive = col, core = pal.core, dark = pal.dark } })
		end)
	end

	-- The crossing: a white-hot knot where the beams meet, growing with every beam that crosses, until it blooms.
	local knot = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
	local knotHalo = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = pal.complement:Lerp(pal.core, 0.4), outline = false, transparency = 1 })
	element(cast, function(t)
		local lit = 0
		for kk = 0, 5 do
			lit += ramp(t, beamAt[kk], beamAt[kk] + 0.08)
		end
		local on = (if lit > 0.01 then 1 else 0) * (1 - ramp(t, bloomAt - 0.03, bloomAt + 0.05))
		if on <= 0.01 then
			if knot then
				knot:PivotTo(PARK)
			end
			if knotHalo then
				knotHalo:PivotTo(PARK)
			end
			return t < bloomAt + 0.1
		end
		local pulse = 1 + 0.08 * math.sin(t * 40)
		local d = (5 + 2.6 * lit) * pulse
		local cp = P + UP * EYE_Y
		if knot then
			knot:SetSize(Vector3.new(d, d, d))
			knot:PivotTo(CFrame.new(cp))
			knot:SetTransparency(0)
		end
		if knotHalo then
			knotHalo:SetSize(Vector3.new(d, d, d) * 2.2)
			knotHalo:PivotTo(CFrame.new(cp))
			knotHalo:SetTransparency(0.55)
		end
		return true
	end)

	-- The hall floor: a pale glass lens over the field (radius 26, inside the D-L edge), from the walls' rise to the bloom.
	local floorLens = ownPart(cast, "disc")
	if floorLens then
		floorLens.Material = Enum.Material.SmoothPlastic
		floorLens.Color = pal.saturated:Lerp(pal.core, 0.55)
		element(cast, function(t)
			local on = ramp(t, wa + 0.4, c) * (1 - ramp(t, bloomAt + 0.4, tu))
			if on <= 0.01 then
				floorLens.CFrame = PARK
				return t < tu
			end
			local dd = (R - 4) * 2 * (0.6 + 0.4 * on)
			floorLens.Size = Vector3.new(0.12, dd, dd)
			floorLens.CFrame = CFrame.new(P + UP * 0.07) * CFrame.Angles(0, 0, rad(90))
			floorLens.Transparency = 1 - 0.5 * on
			return true
		end)
	end

	-- Dew mist: deep sea-green haze pooling on the field floor while the beams cross (the alpha-blended dark). Niagara
	-- smoke points on the shared helper, one group per pool so each keeps its own place on the floor.
	local mist = {}
	local MIST_TONE = pal.dark:Lerp(pal.saturated, 0.2)
	local mistStyle = { name = "mist", cell = 24 } -- a low pool: the size classes chose 60 at Reduced and stood a dark wall
	for i = 1, (if reduced then 7 else 9) do -- the dark layer keeps its silhouette at Reduced
		if soft then
			local a = (i / 9) * math.pi * 2 + rnd:NextNumber(-0.3, 0.3)
			table.insert(mist, { tok = Soft.Lobe(soft, MIST_TONE, false, nil, mistStyle, "m" .. i), a = a, r = rnd:NextNumber(8, R - 9), dia = rnd:NextNumber(10, 14) })
		end
	end
	if soft then
		Soft.Reserve(soft, MIST_TONE, 5, mistStyle) -- before the walls' bursts spend the Reduced emitter budget
	end
	element(cast, function(t)
		local on = ramp(t, wa + 0.5, c) * (1 - ramp(t, bloomAt, bloomAt + 0.5))
		if on > 0.01 then
			for _, m in mist do
				local a = m.a + (t - c) * 0.25
				local p = P + Vector3.new(math.cos(a), 0, math.sin(a)) * m.r + UP * (m.dia * 0.3)
				Soft.Place(m.tok, p, m.dia * 0.3, 0.85 * on * coneOpacity(cast, p, 9))
			end
		end
		return t < bloomAt + 0.6
	end)

	-- The bloom: a white sphere 40 across centred 26 up, a pink glass shell around it, a floor ring to the edge.
	local centre = P + UP * EYE_Y
	-- a pink-white dew sphere with a white-hot core (an all-white 40-stud sphere lifts the whole frame like a light)
	local sphere = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = pal.complement:Lerp(pal.core, 0.25), outline = false, transparency = 1 })
	local sphereCore = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 1 })
	local shell2 = acquire(cast, "SphereShell", { material = Enum.Material.ForceField, color = pal.complement, outline = false, transparency = 1 })
	local equator = acquire(cast, "RingTorus", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
	element(cast, function(t)
		if t < bloomAt - 0.05 then
			for _, h in { sphere, shell2, equator, sphereCore } do
				if h then
					h:PivotTo(PARK)
				end
			end
			return true
		end
		local u = outBack((t - (bloomAt - 0.05)) / 0.17)
		local dd = 3 + 37 * u
		local fade = ramp(t, bloomAt + 0.35, tu)
		if sphere then
			sphere:SetSize(Vector3.new(dd, dd, dd))
			sphere:PivotTo(CFrame.new(centre))
			sphere:SetTransparency(0.98 * fade) -- opaque at peak, so glass never hides it
		end
		if sphereCore then
			sphereCore:SetSize(Vector3.new(dd, dd, dd) * 0.5)
			sphereCore:PivotTo(CFrame.new(centre))
			sphereCore:SetTransparency(fade)
		end
		if shell2 then
			shell2:SetSize(Vector3.new(dd, dd, dd) * 1.22)
			shell2:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t, 0))
			shell2:SetTransparency(0.55 + 0.45 * ramp(t, bloomAt + 0.2, tu))
		end
		if equator then
			local ed = dd * (1.15 + 0.6 * lin(t, bloomAt, bloomAt + 0.8))
			equator:SetSize(Vector3.new(ed, 1.6, ed))
			equator:PivotTo(CFrame.new(centre))
			equator:SetTransparency(0.1 + 0.9 * ramp(t, bloomAt + 0.1, bloomAt + 0.9))
		end
		return t < tu
	end)
	at(cast, bloomAt, function()
		burst(cast, LIB, "DewBloom", { at = centre, size = 46, color = tints(pal, pal.complement) })
		burst(cast, "Impact", "ShockRingGround", { at = P, size = R * 2 * 0.95, flat = true, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = P, size = R * 2 * 0.9, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	at(cast, bloomAt + 0.3, function()
		for kk = 0, 5 do
			local p = walls[kk].pos + UP * HEIGHT * 0.55
			burst(cast, LIB, "GlassBurst", { at = p, size = 30, color = tints(pal, pal.saturated) })
			if not reduced then
				shards(cast, p, 6, 24, 4, bloomAt + 0.3, 0.9, pal.saturated:Lerp(pal.core, 0.5), rnd)
			end
		end
	end)
	floorRing(cast, P, 6, R * 2 * 0.97, bloomAt, 0.2, tu, pal.core, 0.05)
	local ripple = acquire(cast, "DiscRipple", { material = Enum.Material.Neon, color = pal.complement, outline = false, transparency = 1 })
	if ripple then
		element(cast, function(t)
			if t < bloomAt then
				ripple:PivotTo(PARK)
				return true
			end
			local dd = R * 2 * 0.95 * ramp(t, bloomAt, bloomAt + 0.4)
			ripple:SetSize(Vector3.new(dd, 0.4, dd))
			ripple:PivotTo(CFrame.new(P + UP * 0.08))
			ripple:SetTransparency(0.3 + 0.7 * ramp(t, bloomAt + 0.4, tu))
			return t < tu
		end)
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
	if cast.soft and Soft then
		pcall(Soft.End, cast.soft)
	end
	freeOwn(cast)
	destroyCopies(cast)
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
	local partsInfo = k.parts or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher == true,
		fp = fp,
		parts = partsInfo,
		palette = {
			core = typeof(k.palette and k.palette.core) == "Color3" and k.palette.core or Color3.fromRGB(244, 255, 250),
			saturated = typeof(k.palette and k.palette.saturated) == "Color3" and k.palette.saturated or Color3.fromRGB(46, 214, 170),
			dark = typeof(k.palette and k.palette.dark) == "Color3" and k.palette.dark or Color3.fromRGB(18, 74, 66),
			complement = typeof(k.palette and k.palette.complement) == "Color3" and k.palette.complement or Color3.fromRGB(255, 158, 196),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		copies = {},
		ownCount = 0,
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.casterNow = cast.casterFloor + UP * 2
	-- MULTI footprints: fp.parts[index] is the placed shape of kit part `index` (the parts list is time-ordered).
	cast.fpPart = function(index)
		local list = fp.parts
		return list and list[index] or nil
	end
	cast.socket = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model or companion(cast.userId, cast.speciesId)
			cast.model = model
			local att = model and model:FindFirstChild("CastOrigin", true)
			socket = att and ((att:IsA("Attachment") and att.WorldPosition) or (att:IsA("Bone") and att.TransformedWorldCFrame.Position))
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local character = owner and owner.Character
			local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		return socket or (cast.casterFloor + UP * 2)
	end
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S11] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function casterPosition(cast)
	if cast.casterKind == "pet" then
		local model = cast.model
		if model and model.Parent then
			return model:GetPivot().Position
		end
	else
		local owner = Players:GetPlayerByUserId(cast.userId)
		local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		if root then
			return root.Position
		end
	end
	return cast.casterNow
end

local function step()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			cast.casterNow = casterPosition(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[S11] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S11] element: " .. tostring(alive))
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

local MESHES = { "SphereShell", "RingTorus", "ShardCluster", "ShockDisc", "StarBurst", "WindLines", "BeamCylinder", "ConeShock", "CrescentThick", "DomeSmooth", "DomeScallop", "RingWall", "GlassPane", "DiscRipple" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose (BodyPlanPose).
	RunService:BindToRenderStep("FogglassCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	-- Layers step right after the pose (Character+3), so layers attached to the pet's CastOrigin bone or the avatar's
	-- hand read this frame's socket, not last frame's (orbit check: 1.7 studs of lag at 36 studs/s on Heartbeat).
	RunService:BindToRenderStep("FogglassCastStep", Enum.RenderPriority.Character.Value + 3, function()
		if next(casts) then
			step()
		end
	end)
	-- Preload once at start (v236 warms sheets requested while the switch is off); meshes warm when it turns on.
	pcall(Flip.Preload, { { LIB, "FogRoll" }, { LIB, "LensBeam" }, { LIB, "DewBloom" }, { LIB, "GlassBurst" } })
	pcall(Flip.Preload, {
		{ "Impact", "ImpactFlash" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" },
		{ "Energy", "MuzzleFlare" }, { "Energy", "EnergyImpact" },
	})
	local function warm()
		if enabled() then
			task.spawn(function()
				pcall(Pool.Prewarm, MESHES, 2)
			end)
		end
	end
	warm()
end

function Species.Debug()
	local out = { stats = table.clone(stats), casts = {} }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, copies = #cast.copies, quality = cast.q })
	end
	return out
end

-- Cost of `n` pet re-poses (the Q stance, every channel), averaged over `frames` frames, on live S11 pets.
function Species.Bench(n, frames)
	local models = {}
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	for _, model in companions and companions:GetChildren() or {} do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
			table.insert(models, model)
		end
	end
	if #models == 0 then
		return { error = "no S11 companion" }
	end
	local info = { windupAt = 0, releaseAt = 1.5, contactAt = 1.6, tailUntil = 5.4, parts = {} }
	local deltas = Perform.Q(info, 1.2)
	local total, peak = 0, 0
	frames = frames or 60
	n = n or 5
	for _ = 1, frames do
		local s = os.clock()
		for i = 1, n do
			local rig = rigFor(models[(i - 1) % #models + 1])
			if rig then
				reposeBones(rig, deltas)
			end
		end
		local us = (os.clock() - s) * 1e6
		total += us
		peak = math.max(peak, us)
		RunService.Heartbeat:Wait()
	end
	return { avgMicros = total / frames, peakMicros = peak, perPet = total / frames / n, pets = n }
end

-- Studio: command-bar and MCP code runs in a separate VM. The game's own copy publishes a BindableFunction on the
-- local player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("FogglassStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FogglassStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n or 5, args and args.frames or 60)
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
