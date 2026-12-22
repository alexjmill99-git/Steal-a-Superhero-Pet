--!nonstrict
-- S18 Glassbolt species hero layers (pet ability overhaul, Phase 4 batch 2). Loaded by the Cast Director's species loader.
-- Kit: src/shared/Pets/AbilityKits/S18.luau (Energy-blade assassin, hook Cut lines). Template: S13 (skinned body-plan
-- seam), plumbing copied from batch 1's S04 (ZipjackRig, same seam, runner clones).
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S18". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is Glassbolt's own:
-- the cut lines (the hook: every slash hangs as a thin emerald-on-white line for 0.5 s, then detonates), the glass
-- heroes they detonate into (M1 crescents and the X, E's six walls with shard crests and the circuit node, F's star of
-- twelve blades, R's two scissoring planes and the seam fins, Q's twelve mirrors, the bouncing streak, the rising fins
-- and the shatter), the species Niagara layers (S18GlassboltNiagara, library "Glassbolt": CutFlash, ShardBurst,
-- MirrorShatter, plus the shared Impact and Energy libraries) and the pet's performance.
--
-- Look (lead, batch 1 review): white glass panes are opaque faceted slabs (SmoothPlastic GlassPane / Shard meshes) with
-- bottle-green dark edges (inverted-hull outline in the palette dark), hard emerald cut lines, and a deep bottle-green
-- alpha-blended dark layer (backing panes, Niagara dark passes). Nothing translucent sits behind Glass (B14): no Glass
-- material is used at all.
--
-- Clocks: every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times: a
-- line is drawn HANG (0.5 s) before its part's damaging frame and detonates on it, so the drawn glass meets the damage
-- on the first damaging frame (law 10). Casts end on the cast clock (tailUntil + 0.15), never on a real-time net (G19).
-- Pooled geometry is acquired under the castId and quality; endCast releases it. Every species part fades through
-- GroundReaction.WarningFactor each frame (law 11, law11Pass), including the runner clone.
--
-- Rig: GlassboltRig (skinned, BodyPlanPose profile S18, hexapod kind, model forward -Z, L = -X). Performances are keyed
-- by anatomical channel (spine, abdomen, head, shoulderL, elbowL, bladeL, ..., midL, hindL, ...) through one CHANNEL_MAP
-- to the rig's bones (batch 2 rule), with the right-side leg yaw/roll mirrored. On the live pet the deltas multiply onto
-- profile.drives (the S13 seam: model-pivot basis, as PetController setBone). E and Q hide the live pet while the
-- mantis is a streak of light, and a solid runner clone (bones written absolutely, SpeciesId and OwnerUserId removed)
-- reappears at the far end; the live pet reappears at the end of the cast. The avatar is never hidden (lead, 30 Nov):
-- it gets a flash and a short cut at its hand instead. No avatar joint is posed here.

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

local KIT_ID = "S18"
local LIB = "Glassbolt"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local PARK = CFrame.new(0, -4096, 0)

-- Kit timing mirrored from AbilityKits/S18.luau (the hook and the drawn geometry; the server owns every damage time).
local HANG = 0.5 -- a cut line hangs this long before it detonates
local E_VANISH = 0.3 -- the mantis vanishes this long after acceptance
local E_SEG = 0.06 -- one E segment is drawn in this long
local Q_VANISH = 0.6 -- Q's mirrors stand by here and the mantis becomes the streak
local Q_DRAW = 1.2 / 16 -- one Q line
local Q_LINES = 16
local Q_WAVE = 4
local Q_SIDE = 13 -- bounce points off the centreline
local Q_STEP = 6.8
local MIRROR_SIDE = 15 -- mirror planes off the centreline
local MIRRORS = { 10, 28, 46, 64, 82, 100 } -- mirror centres along the lane (each side), 14.4 wide, 18 tall
local MIRROR_H = 18
local FIN_H = { 20, 30, 40, 50 }
local STAIR = { 8, 11, 14, 18, 22, 26 } -- E step heights near to far (lead ruling 1 Dec: rising staircase; far crest to 32) -- Q detonation fin heights per wave, near to far (hero: the last wave)

local Species = {}

-- Species Niagara library (generated from the bake manifest and upload receipts), registered as AbilityLibrary.Glassbolt.
local GB = nil
do
	local mine = VfxFolder:FindFirstChild("S18GlassboltNiagara")
	if mine then
		local ok, entries = pcall(require, mine)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Glassbolt = Library.Glassbolt or entries
			GB = entries
		end
	end
end
Species.Library = GB

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, ownParts = 0, peakOwnParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	ghosts = 0, peakGhosts = 0, fallbacks = 0, errors = 0, lastError = nil,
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
-- The runner clone fades in placeClone at its floor point.
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return part.Position.Y - hy * 0.5
end

-- S18 (gate runs 3 and 10: a shard hull stayed opaque for 0.3-0.4 s inside a boss warning): WarningFactor only counts
-- points between 3 under and 40 over each warning's own floor and tests some shapes by their part box, so it can miss a
-- column the law 11 probe counts. The fade therefore also reads each tagged warning's published footprint (WarningShape,
-- WarningOrigin, WarningRadius/Inner, WarningDirection/Length/Width, as EnemyWarnings writes it) in plan, at any height,
-- and takes GroundReaction's warning opacity (35%) inside it.
local CollectionService = game:GetService("CollectionService")
local WARN_FADE = 0.35 -- law 11: player ground layers fade to 35% inside a live enemy warning

local function inTaggedWarning(pos)
	for _, w in CollectionService:GetTagged("EchowingCombatWarning") do
		local o = w:GetAttribute("WarningOrigin")
		if typeof(o) == "Vector3" then
			local f = Vector3.new(pos.X - o.X, 0, pos.Z - o.Z)
			if w:GetAttribute("WarningShape") == "Lane" then
				local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
				d = Vector3.new(d.X, 0, d.Z)
				if d.Magnitude > 1e-4 then
					d = d.Unit
					local along = f:Dot(d)
					local across = math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X)))
					if along >= -1 and along <= (w:GetAttribute("WarningLength") or 0) + 1 and across <= (w:GetAttribute("WarningWidth") or 0) / 2 + 1 then
						return true
					end
				end
			else
				local r = w:GetAttribute("WarningRadius") or 0
				local inner = w:GetAttribute("WarningInner") or 0
				if f.Magnitude <= r + 1 and f.Magnitude >= inner - 1 then
					return true
				end
			end
		end
	end
	return false
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local f = warnFactor(p)
	if f >= 1 and inTaggedWarning(p) then
		f = WARN_FADE
	end
	return f
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	-- S18 (gate run 10: a shard hull stayed opaque for 0.3-0.4 s): every handle not wholly above the warning band is
	-- tested, at its centre and at its own bottom, whatever the caster's floor (the warning floor may sit higher)
	local f = 1
	if part.Transparency < 1 and bottomOf(part) < floorY + 40 then
		local bottom = bottomOf(part)
		local c = part.Position
		f = math.min(law11Factor(c, floorY), warnFactor(Vector3.new(c.X, bottom + 0.5, c.Z)))
	end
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
	local f = 1
	if part.Transparency < 1 and bottomOf(part) < floorY + 40 then
		local c = part.Position
		f = math.min(law11Factor(c, floorY), warnFactor(Vector3.new(c.X, bottomOf(part) + 0.5, c.Z)))
	end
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

-- ── Folder and own parts (cut lines, streak, plane slabs, lamps) ──────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S18Fx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S18Fx"
		folder.Parent = Workspace
	end
	return folder
end

local function ownPart(cast, shape)
	local cap = if qualityOf(cast) == "Reduced" then 60 else 120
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
	if library == LIB and not (GB and GB[effect]) then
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


-- ── Rig: anatomical channels -> GlassboltRig bones (batch 2 channel map) ─────────────────────────────
-- A rebuilt rig landing mid-batch is a map edit. `mirror` flips yaw and roll for a right-side leg, so one leg
-- performance reads the same on both sides (legs point along -X on the left and +X on the right: on the left, -yaw
-- carries the foot forward and -roll lifts it, the profile's measured signs).
local CHANNEL_MAP = {
	spine = { bone = "Body" },
	abdomen = { bone = "Abdomen" },
	head = { bone = "Head" },
	shoulderL = { bone = "ArmL" },
	elbowL = { bone = "ForearmL" },
	bladeL = { bone = "BladeL" },
	shoulderR = { bone = "ArmR" },
	elbowR = { bone = "ForearmR" },
	bladeR = { bone = "BladeR" },
	midL = { bone = "MidL" },
	midLowerL = { bone = "MidLowerL" },
	hindL = { bone = "HindL" },
	hindLowerL = { bone = "HindLowerL" },
	midR = { bone = "MidR", mirror = true },
	midLowerR = { bone = "MidLowerR", mirror = true },
	hindR = { bone = "HindR", mirror = true },
	hindLowerR = { bone = "HindLowerR", mirror = true },
}
Species.ChannelMap = CHANNEL_MAP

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
	for channel, entry in CHANNEL_MAP do
		local bone = bones[entry.bone]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[channel] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[entry.bone] == true, mirror = entry.mirror == true }
		end
	end
	rig.cast = bones.CastOrigin
	rig.tipL = bones.BladeTipL
	rig.tipR = bones.BladeTipR
	rig.ground = bones.GroundFX
	return rig
end

local function applyPose(rig, deltas)
	for channel, entry in rig.map do
		local d = deltas[channel]
		if d then
			if entry.mirror then
				local x, y, z = d:ToEulerAnglesXYZ()
				d = CFrame.new(d.Position * Vector3.new(-1, 1, 1)) * CFrame.Angles(x, -y, -z)
			end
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

-- ── Performances (model-space deltas per channel; +X pitch lifts the nose, cocks a forearm or blade back and lowers
-- the abdomen; -pitch on a forearm or blade strikes forward; +yaw swings a forward-pointing arm to the mantis' left) ──
local function A(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function T(x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0)
end

local function addTo(out, name, cf)
	out[name] = (out[name] or CFrame.identity) * cf
end

-- Both raptorial arms at once: `cock` > 0 raises forearm and blade (the fold), < 0 strikes them forward.
local function arms(out, cockL, cockR, yawL, yawR, rollL, rollR)
	addTo(out, "shoulderL", A(0, yawL or 0, rollL or 0))
	addTo(out, "shoulderR", A(0, yawR or 0, rollR or 0))
	addTo(out, "elbowL", A(cockL))
	addTo(out, "bladeL", A(cockL * 0.9))
	addTo(out, "elbowR", A(cockR))
	addTo(out, "bladeR", A(cockR * 0.9))
end

-- The four walking legs: `crouch` > 0 splays them (body drops), `lift` raises the feet off the floor (a leap tuck).
local function legs(out, crouch, lift, reach)
	for _, side in { "L", "R" } do
		addTo(out, "mid" .. side, A(0, -6 * (reach or 0), 10 * crouch - 26 * (lift or 0)))
		addTo(out, "hind" .. side, A(0, 8 * (reach or 0), 10 * crouch - 22 * (lift or 0)))
		addTo(out, "midLower" .. side, A(0, 0, -14 * crouch + 30 * (lift or 0)))
		addTo(out, "hindLower" .. side, A(0, 0, -14 * crouch + 26 * (lift or 0)))
	end
end

local Perform = {}

-- M1: the slash happens at the start of the wind-up (that is when the line is drawn); the arm holds its follow-through
-- while the line hangs and recoils at the detonation. Beats 1-2 one sickle each (left, then right), beat 3 both
-- forearms thrust, beat 4 both blades cross down into the X.
function Perform.M1(cast, t, out)
	local k = cast.k
	local wA, rA, tU = k.windupAt, k.releaseAt, k.tailUntil
	local beat = cast.beat or 1
	local s0 = wA + (if beat == 4 then 0.06 else 0.05)
	local s1 = wA + (if beat == 4 then 0.16 else 0.11)
	local cock = ramp(t, wA, s0) * (1 - ramp(t, s0, s1))
	local strike = ramp(t, s0, s1) * (1 - ramp(t, rA + 0.15, tU))
	local kick = ramp(t, rA - 0.03, rA + 0.02) * (1 - ramp(t, rA + 0.02, rA + 0.2))
	if beat == 1 or beat == 2 then
		local L = beat == 1
		local yawOut = if L then 24 else -24
		local cockAmt = 34 * cock - 48 * strike
		if L then
			arms(out, cockAmt, 6 * strike, yawOut * cock - 30 * strike, 0)
		else
			arms(out, 6 * strike, cockAmt, 0, yawOut * cock + 30 * strike)
		end
		addTo(out, "spine", T(0, -0.1 * cock, -0.15 * strike) * A(-4 * cock - 8 * strike + 4 * kick, (if L then -1 else 1) * (6 * cock - 14 * strike), 0))
		addTo(out, "head", A(-6 * strike, (if L then 1 else -1) * 10 * strike, 0))
		addTo(out, "abdomen", A(5 * strike - 4 * kick))
	elseif beat == 3 then
		arms(out, 30 * cock - 58 * strike, 30 * cock - 58 * strike, 6 * cock, -6 * cock)
		addTo(out, "spine", T(0, -0.15 * cock, 0.2 * cock - 0.45 * strike) * A(-6 * cock - 12 * strike))
		addTo(out, "head", A(-10 * strike))
		addTo(out, "abdomen", A(8 * strike))
		legs(out, 0.5 * strike, 0, 0.6 * strike)
	else
		-- The X: both blades raised high and wide, then slashed down across each other; the body rears and drops.
		arms(out, 46 * cock - 60 * strike, 46 * cock - 60 * strike, 30 * cock - 34 * strike, -30 * cock + 34 * strike, -10 * cock, 10 * cock)
		addTo(out, "spine", T(0, 0.3 * cock - 0.2 * strike, 0.1 * cock - 0.3 * strike) * A(14 * cock - 16 * strike + 5 * kick))
		addTo(out, "head", A(8 * cock - 12 * strike))
		addTo(out, "abdomen", A(-6 * cock + 10 * strike))
		legs(out, 0.6 * strike, 0, 0)
	end
end

-- E: a tight coil with both blades sheathed, then the mantis is gone (hidden) until the runner reappears at the end.
-- The live pet's performance covers the coil; `arrive` is the runner's: blades out wide, body low, then folded.
function Perform.E(cast, t, out)
	local k = cast.k
	local wA = k.windupAt
	local coil = ramp(t, wA, wA + E_VANISH - 0.04)
	arms(out, 40 * coil, 40 * coil, 8 * coil, -8 * coil)
	addTo(out, "spine", T(0, -0.35 * coil, 0.3 * coil) * A(-8 * coil))
	addTo(out, "head", A(-10 * coil))
	addTo(out, "abdomen", A(-6 * coil))
	legs(out, 0.9 * coil, 0, 0)
end

local function arrivePose(out, open, fold, bow)
	arms(out, -52 * open + 38 * fold, -52 * open + 38 * fold, 34 * open, -34 * open, -12 * open, 12 * open)
	addTo(out, "spine", T(0, -0.3 * open, 0) * A(-10 * open - 6 * bow))
	addTo(out, "head", A(8 * open - 16 * bow))
	addTo(out, "abdomen", A(-6 * open + 6 * bow))
	legs(out, 0.8 * open, 0, 0)
end

-- F: a deep crouch with the blades raised high, then nose down and blades forward through the dive, landing in a
-- planted strike that eases back to the fold.
function Perform.F(cast, t, out)
	local k = cast.k
	local wA, rA, tU = k.windupAt, k.releaseAt, k.tailUntil
	local crouch = ramp(t, wA, wA + 0.25) * (1 - ramp(t, wA + 0.25, wA + 0.32))
	local dive = ramp(t, wA + 0.28, rA - 0.05) * (1 - ramp(t, rA + 0.35, tU))
	local tuck = ramp(t, wA + 0.25, wA + 0.4) * (1 - ramp(t, rA - 0.12, rA))
	local land = ramp(t, rA - 0.03, rA + 0.04) * (1 - ramp(t, rA + 0.12, rA + 0.4))
	arms(out, 50 * crouch - 54 * dive, 50 * crouch - 54 * dive, 0, 0, -12 * crouch, 12 * crouch)
	addTo(out, "spine", T(0, -0.45 * crouch - 0.25 * land, 0) * A(-6 * crouch - 28 * dive + 10 * land))
	addTo(out, "head", A(6 * crouch - 14 * dive))
	addTo(out, "abdomen", A(10 * crouch - 12 * dive + 8 * land))
	legs(out, 1.1 * crouch + 0.8 * land, tuck, 0)
end

-- R: arms opened to opposite sides (left high and out, right low and out), then both sweep across each other through
-- the fan while the thorax twists; held while the arcs hang, a shiver at the detonation, back to the fold.
function Perform.R(cast, t, out)
	local k = cast.k
	local wA, rA, tU = k.windupAt, k.releaseAt, k.tailUntil
	local open = ramp(t, wA, wA + 0.25) * (1 - ramp(t, wA + 0.25, wA + 0.45))
	local sweep = ramp(t, wA + 0.25, wA + 0.45) * (1 - ramp(t, rA + 0.3, tU))
	local kick = ramp(t, rA - 0.03, rA + 0.02) * (1 - ramp(t, rA + 0.02, rA + 0.2))
	arms(out, 22 * open - 34 * sweep, 12 * open - 34 * sweep, 34 * open - 38 * sweep, -34 * open + 38 * sweep, -22 * open, 18 * open + 10 * sweep)
	addTo(out, "spine", T(0, -0.1 * open, 0) * A(-4 * sweep + 4 * kick, 16 * open - 20 * sweep, 0))
	addTo(out, "abdomen", A(4 * sweep, -10 * open + 14 * sweep, 0))
	addTo(out, "head", A(-6 * sweep, -8 * open + 10 * sweep, 0))
	legs(out, 0.5 * (open + sweep), 0, 0)
end

-- Q: it rears up tall with both blades spread wide like a mirror frame, then is gone into the streak (the runner lands
-- at the far end and sheathes: arrivePose with `fold` and `bow`).
function Perform.Q(cast, t, out)
	local k = cast.k
	local wA = k.windupAt
	local rear = ramp(t, wA, wA + Q_VANISH - 0.08)
	arms(out, -14 * rear, -14 * rear, 36 * rear, -36 * rear, -14 * rear, 14 * rear)
	addTo(out, "spine", T(0, 0.45 * rear, 0.2 * rear) * A(18 * rear))
	addTo(out, "head", A(12 * rear))
	addTo(out, "abdomen", A(8 * rear))
	legs(out, -0.3 * rear, 0, 0)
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
-- Clones are pooled per live pet, kind and scale (a skinned clone plus ScaleTo is the costly step, so the runner
-- reuses a parked clone after the first cast). A clone writes every channel absolutely when posed.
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

-- ── Glass, line and burst builders ───────────────────────────────────────────────────────────────
-- A vertical crescent facing along d (the camera sees its face from behind the caster): mesh X stands up, its thin
-- axis lies along d and it bulges to `side` (+1 right, -1 left). `front` is the floor point under the blade.
local function crescentFrame(front, d, height, side, lift)
	local vx = if side >= 0 then UP else -UP
	local vz = vx:Cross(d)
	local centre = front + UP * (height * 0.5 + (lift or 0.2)) - right(d) * side * (0.36 * height)
	return CFrame.fromMatrix(centre, vx, d, vz)
end

-- Damaging parts by their kit index (the server sorts them by time).
local function partsByIndex(cast)
	local out = {}
	for _, p in cast.parts do
		if p.index then
			out[p.index] = p
		end
	end
	return out
end

local function fpPart(cast, index)
	local parts = cast.fp.parts
	return parts and parts[index]
end

-- A placed lane's centreline on the floor: near end, far end, unit direction, length.
local function laneLine(lane)
	local a = lane.origin
	local d = unitFlat(lane.direction or -Vector3.zAxis)
	local len = lane.length or 20
	return a, a + d * len, d, len
end

-- Opaque glass: a white SmoothPlastic mesh with bottle-green hull edges (the lead's look: faceted slabs, dark edges).
local function glass(cast, mesh, size, color, noOutline)
	return acquire(cast, mesh, { material = PLASTIC, color = color or cast.paneColor, outline = not noOutline, outlineColor = cast.palette.dark, size = size })
end

-- The alpha-blended bottle-green layer behind a glass piece (law 5 dark value); skipped at Reduced (the hull edge stays).
local function darkBack(cast, mesh, size)
	if cast.reduced then
		return nil
	end
	return acquire(cast, mesh, { material = PLASTIC, color = cast.palette.dark, size = size, transparency = 0.4 })
end

local function neon(cast, mesh, size, color)
	return acquire(cast, mesh, { material = NEON, color = color or cast.palette.saturated, size = size })
end

-- Species Niagara with a shared-library stand-in until the bake lands (the stand-in is logged as open).
local FALLBACK = {
	CutFlash = { "Energy", "BoltStrip" },
	ShardBurst = { "Impact", "RubbleSpray" },
	MirrorShatter = { "Impact", "ShockDome" },
}
local function gb(cast, effect, opts)
	local pal = cast.palette
	opts.color = opts.color or { emissive = pal.saturated, dark = pal.dark }
	if GB and GB[effect] then
		return burst(cast, LIB, effect, opts)
	end
	local fb = FALLBACK[effect]
	stats.fallbacks = (stats.fallbacks or 0) + 1
	return fb and burst(cast, fb[1], fb[2], opts)
end

local function hide(part)
	if part then
		part.Transparency = 1
		part.CFrame = PARK
	end
end

-- A cut line (the hook): an emerald glow bar over a white core bar, drawn from a to b between d0 and d1, hanging with a
-- shimmer until `det`, where it flashes white and thick for a few frames and snaps away by det + after.
local function cutLine(cast, a, b, d0, d1, det, opts)
	opts = opts or {}
	local pal = cast.palette
	local glow = ownPart(cast, "block")
	local core = ownPart(cast, "block")
	if not glow or not core then
		return
	end
	glow.Material, glow.Color = NEON, pal.saturated
	core.Material, core.Color = NEON, pal.core
	hide(glow)
	hide(core)
	local w = opts.width or 0.5
	local endAt = det + (opts.after or 0.16)
	local seed = opts.seed or (a.X * 0.37 + b.Z * 0.11)
	element(cast, function(t)
		if t < d0 then
			return true
		end
		if t >= endAt then
			hide(glow)
			hide(core)
			return false
		end
		local u = lin(t, d0, math.max(d0 + 0.01, d1))
		local tip = a:Lerp(b, u)
		local len = (tip - a).Magnitude
		if len < 0.05 then
			return true
		end
		local flash = ramp(t, det - 0.025, det + 0.015) * (1 - ramp(t, det + 0.03, endAt))
		local fade = if t >= det then 1 - ramp(t, det + 0.03, endAt) else 1
		local shimmer = 0.88 + 0.12 * math.sin(t * 38 + seed)
		local thick = w * (1 + 1.8 * flash)
		local cf = CFrame.lookAt(a:Lerp(tip, 0.5), tip)
		glow.Size = Vector3.new(thick, thick, len)
		glow.CFrame = cf
		glow.Transparency = 1 - (0.82 * shimmer + 0.18 * flash) * fade
		core.Size = Vector3.new(thick * 0.4, thick * 0.4, len + 0.15)
		core.CFrame = cf
		core.Transparency = 1 - fade
		return true
	end)
end

-- The streak of light the mantis becomes (E, Q): a white ball inside an emerald glow, moving through `points`
-- (world positions) at `times`.
local function streakHead(cast, points, times)
	local pal = cast.palette
	local core = ownPart(cast, "ball")
	local glow = ownPart(cast, "ball")
	if not core or not glow then
		return
	end
	core.Material, core.Color, core.Size = NEON, pal.core, Vector3.new(1.4, 1.4, 1.4)
	glow.Material, glow.Color, glow.Size = NEON, pal.saturated, Vector3.new(3.4, 3.4, 3.4)
	hide(core)
	hide(glow)
	local n = #points
	element(cast, function(t)
		if t < times[1] then
			return true
		end
		if t > times[n] + 0.06 then
			hide(core)
			hide(glow)
			return false
		end
		local p = points[n]
		for i = 1, n - 1 do
			if t <= times[i + 1] then
				p = points[i]:Lerp(points[i + 1], lin(t, times[i], times[i + 1]))
				break
			end
		end
		core.CFrame = CFrame.new(p)
		glow.CFrame = CFrame.new(p)
		core.Transparency = 0
		glow.Transparency = 0.45
		return true
	end)
end

-- The avatar is never hidden (lead, 30 Nov): when the mantis vanishes on a manual cast, its hand flashes and throws a
-- short cut along the aim.
local function handCut(cast, t0, d)
	if cast.casterKind ~= "avatar" then
		return
	end
	local pal = cast.palette
	at(cast, t0, function()
		local p = cast.socket()
		burst(cast, "Impact", "ImpactFlash", { at = p, size = 7, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "MuzzleFlare", { at = p + d * 1.5, size = 8, color = { emissive = pal.saturated } })
	end)
	local p0 = cast.casterFloor + UP * 3.2
	cutLine(cast, p0 + d * 1.5, p0 + d * 9 + UP * 1.2, t0, t0 + 0.05, t0 + 0.14, { width = 0.4 })
end

local function hideLive(cast, t0)
	at(cast, t0, function()
		if cast.model then
			local pal = cast.palette
			local p = cast.model:GetPivot().Position
			burst(cast, "Impact", "ImpactFlash", { at = p, size = 8, color = { emissive = pal.core, dark = pal.dark } })
			setLiveHidden(cast, true)
		end
	end)
end

-- The runner: a solid clone of the pet that reappears at the far end of E and Q while the live pet is hidden.
local function startRunner(cast)
	if cast.runner ~= nil then
		return cast.runner or nil
	end
	local g = newClone(cast, "solid", 1, nil)
	cast.runner = g or false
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

-- The streak reads as the mantis (lead, 30 Nov): at each corner of its path an emerald afterimage of the mantis flashes
-- in a slashing pose (blades thrown wide) facing along the next cut, and fades in `life` s. Clones are pooled per pet.
local function streakGhost(cast, p, d, t0, life)
	at(cast, t0, function()
		local g = newClone(cast, "ghost", 1.1, cast.palette.saturated)
		if not g then
			return
		end
		local out = {}
		arrivePose(out, 1, 0, 0)
		addTo(out, "spine", A(-12))
		poseClone(g, out)
		table.insert(cast.trails, g)
		element(cast, function(t)
			if g.dead then
				return false
			end
			local u = clamp((t - t0) / life, 0, 1)
			placeClone(g, p, d, 0.9 * (1 - u))
			if u >= 1 then
				freeClone(g)
				return false
			end
			return true
		end)
	end)
end

-- The runner lands at `p` facing `d` at `t0`: blades out wide, then folded (sheathed) with a bow from `foldAt`.
local function runnerArrive(cast, p, d, t0, foldAt)
	local pal = cast.palette
	local k = cast.k
	at(cast, t0, function()
		startRunner(cast)
		burst(cast, "Impact", "ImpactFlash", { at = p + UP * 3, size = 12, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = p + UP * 4, size = 12, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustSkirt", { at = p, size = 12, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	element(cast, function(t)
		if t < t0 then
			return true
		end
		local g = cast.runner
		if not g then
			return t < k.tailUntil
		end
		local out = {}
		local open = ramp(t, t0, t0 + 0.1) * (1 - ramp(t, foldAt, foldAt + 0.3))
		local fold = ramp(t, foldAt, foldAt + 0.3)
		arrivePose(out, open, fold, fold * (1 - ramp(t, foldAt + 0.6, foldAt + 1.0)))
		poseClone(g, out)
		placeClone(g, p, d, 1 - ramp(t, k.tailUntil - 0.3, k.tailUntil - 0.05))
		return t < k.tailUntil
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

-- A flat glass crescent (white slab, emerald leading rim, bottle-green haze under it) that bursts out of a cut at
-- `det`, pushing from 0.5 to 0.85 of the reach across the fan, turning `side` x 18 degrees, and shattering.
local function glassSweep(cast, origin, d, reach, det, tU, _side, lift)
	local width = reach * 0.95 -- horns stay inside the fan from the first damaging frame (law 10 drawn edge)
	local depth = 0.4358 * width
	local slab = glass(cast, "CrescentThick", Vector3.new(width, 0.9, depth))
	local rim = neon(cast, "CrescentThin", Vector3.new(width * 1.04, 0.7, 0.43152 * width * 1.04))
	local haze = darkBack(cast, "CrescentThick", Vector3.new(width * 1.08, 0.5, depth * 1.08))
	element(cast, function(t)
		if t < det - 0.01 then
			return true
		end
		local u = outQuad(lin(t, det, det + 0.1))
		local alpha = ramp(t, det - 0.01, det + 0.01) * (1 - ramp(t, det + 0.2, math.min(tU, det + 0.42)))
		local dd = d
		local front = reach * (0.76 + 0.12 * u)
		-- MeshKit pivot (curvature centre) sits 0.48237 x width behind the box centre; the bulge is half the depth ahead
		local pivot = origin + dd * (front - 0.48237 * width - 0.5 * depth) + UP * (lift or 3.2)
		local cf = CFrame.lookAt(pivot, pivot + dd)
		show(slab, cf, alpha, pivot)
		show(rim, cf * CFrame.new(0, 0.25, -0.4), alpha, pivot)
		show(haze, cf * CFrame.new(0, -0.6, 0.6), alpha * 0.6, pivot)
		return t < tU
	end)
end

-- A vertical glass crescent `height` tall that bursts at `det` and flies down `d` from 0.35 to 0.9 of the reach.
local function glassCrescent(cast, origin, d, reach, height, det, tU, side)
	local slab = glass(cast, "CrescentThick", Vector3.new(height, 1.0, 0.4358 * height))
	local rim = neon(cast, "CrescentThin", Vector3.new(height * 1.06, 0.8, 0.43152 * height * 1.06))
	local haze = darkBack(cast, "CrescentThick", Vector3.new(height * 1.12, 1.2, 0.4358 * height * 1.12))
	element(cast, function(t)
		if t < det - 0.01 then
			return true
		end
		local u = outQuad(lin(t, det, det + 0.12))
		local alpha = ramp(t, det - 0.01, det + 0.01) * (1 - ramp(t, det + 0.18, tU))
		local p = origin + d * (reach * (0.35 + 0.55 * u))
		local cf = crescentFrame(p, d, height, side)
		show(slab, cf, alpha, p)
		show(rim, cf * CFrame.new(0, 0.4, 0), alpha, p)
		show(haze, cf * CFrame.new(0, 1.2, 0), alpha * 0.6, p)
		return t < tU
	end)
end

-- M1 "Sickle snap": the slash is drawn at the start of the wind-up as a thin emerald line, hangs 0.5 s and detonates
-- on the beat's damaging frame. Beats 1-2: a chord across the turned fan becomes a flat glass crescent sweeping the fan
-- and a vertical glass crescent 12 tall flying out. Beat 3: two parallel thrust lines become two 12-tall crescents
-- racing down the lane over a white floor slash. Beat 4 (the finisher): an X drawn in the air over two crossing floor
-- cuts becomes two crossed glass blades 15 tall punching forward.
function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local wA, c, tU = k.windupAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local reduced = cast.reduced
	local d0 = wA + (if beat == 4 then 0.06 else 0.05)
	local d1 = wA + (if beat == 4 then 0.16 else 0.11)
	at(cast, d0, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socket(), size = if beat == 4 then 7 else 5, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	if beat == 1 or beat == 2 then
		local side = if beat == 1 then -1 else 1
		local origin, d = fp.origin, unitFlat(fp.direction or cast.facing)
		local reach = fp.radius or 21.6
		local half = (fp.angle or 120) / 2
		local pA = origin + turnY(d, side * (half - 14)) * reach * 0.72 + UP * (if beat == 1 then 5.6 else 2.2)
		local pB = origin + turnY(d, -side * (half - 14)) * reach * 0.62 + UP * (if beat == 1 then 2.2 else 5.6)
		cutLine(cast, pA, pB, d0, d1, c, { width = 0.55 })
		glassSweep(cast, origin, d, reach, c, tU, side, 3.4)
		glassCrescent(cast, origin, d, reach, 15, c, tU, side)
		-- the other blade's echo: a second, smaller crescent peeling off the cut toward the far side of the fan
		glassCrescent(cast, origin + right(d) * (-side * 4), turnY(d, -side * 16), reach * 0.9, 12, c + 0.04, tU, -side)
		at(cast, c, function()
			gb(cast, "CutFlash", { at = pA:Lerp(pB, 0.5), direction = (pB - pA).Unit, size = 26 })
			if not reduced then
				gb(cast, "ShardBurst", { at = floorAt(cast, origin + d * reach * 0.6), size = 18 })
			end
		end)
	elseif beat == 3 then
		local origin, _, d, len = laneLine(fp)
		local sd = right(d)
		for _, s in { -3.2, 3.2 } do
			local a = origin + d * 3 + sd * s + UP * 2.6
			local b = origin + d * (len * 0.92) + sd * s * 0.7 + UP * 2.2
			cutLine(cast, a, b, d0, d1, c, { width = 0.5 })
			glassCrescent(cast, origin + sd * s, d, len, 12, c, tU, if s < 0 then -1 else 1)
		end
		local band = ownPart(cast, "block")
		if band then
			band.Material, band.Color = NEON, pal.core
			hide(band)
			local width = (fp.width or 13.6) * 0.85
			element(cast, function(t)
				if t < c - 0.01 then
					return true
				end
				local u = outQuad(lin(t, c, c + 0.1))
				local alpha = 1 - ramp(t, c + 0.06, c + 0.32)
				if alpha <= 0.01 then
					hide(band)
					return false
				end
				local l = math.max(1, len * 0.92 * u)
				local p = origin + d * (l * 0.5) + UP * 0.15
				band.Size = Vector3.new(width * (0.4 + 0.6 * u), 0.25, l)
				band.CFrame = CFrame.lookAt(p, p + d)
				band.Transparency = 1 - 0.9 * alpha
				return true
			end)
		end
		at(cast, c, function()
			gb(cast, "CutFlash", { at = origin + d * (len * 0.5) + UP * 2.4, direction = d, size = 30 })
			gb(cast, "ShardBurst", { at = floorAt(cast, origin + d * (len * 0.55)), size = 20 })
		end)
	else
		local byIdx = partsByIndex(cast)
		local p1, p2 = fpPart(cast, 1), fpPart(cast, 2)
		local det1 = (byIdx[1] and byIdx[1].at) or c
		local det2 = (byIdx[2] and byIdx[2].at) or (c + 0.05)
		local d = cast.facing
		local cross = cast.casterFloor + d * 15
		if p1 and p2 then
			local a1, b1 = laneLine(p1)
			local a2, b2 = laneLine(p2)
			cross = a1:Lerp(b1, 0.5)
			cutLine(cast, a1 + UP * 0.35, b1 + UP * 0.35, d0, d1, det1, { width = 0.45 })
			cutLine(cast, a2 + UP * 0.35, b2 + UP * 0.35, d0 + 0.04, d1 + 0.04, det2, { width = 0.45 })
		end
		local sd = right(d)
		-- the X in the air, facing the camera, drawn as the blades cross
		cutLine(cast, cross - sd * 6.5 + UP * 14.5, cross + sd * 6.5 + UP * 1, d0, d1, det1, { width = 0.6 })
		cutLine(cast, cross + sd * 6.5 + UP * 14.5, cross - sd * 6.5 + UP * 1, d0 + 0.04, d1 + 0.04, det2, { width = 0.6 })
		-- each X stroke's floor lane flashes as a white slash band on its detonation (the X read on the floor too)
		for i, lane in { p1, p2 } do
			local band = lane and ownPart(cast, "block")
			if band then
				band.Material, band.Color = NEON, pal.core
				hide(band)
				local la, lb, ld, ll = laneLine(lane)
				local det = if i == 1 then det1 else det2
				local width = (lane.width or 13.6) * 0.8
				element(cast, function(t)
					if t < det - 0.01 then
						return true
					end
					local u = outQuad(lin(t, det, det + 0.08))
					local alpha = 1 - ramp(t, det + 0.08, det + 0.4)
					if alpha <= 0.01 then
						hide(band)
						return false
					end
					local p = la:Lerp(lb, 0.5) + UP * 0.15
					band.Size = Vector3.new(width * (0.35 + 0.65 * u), 0.25, ll * 0.95)
					band.CFrame = CFrame.lookAt(p, p + ld)
					band.Transparency = 1 - 0.85 * alpha
					return true
				end)
			end
		end
		local blades = {}
		for i, sgn in { -1, 1 } do
			local det = if i == 1 then det1 else det2
			table.insert(blades, {
				det = det,
				sgn = sgn,
				slab = glass(cast, "CrescentThick", Vector3.new(27, 1.4, 0.4358 * 27)),
				rim = neon(cast, "CrescentThin", Vector3.new(28.6, 1.2, 0.43152 * 28.6)),
				haze = darkBack(cast, "CrescentThick", Vector3.new(30, 1.6, 0.4358 * 30)),
			})
		end
		local flashX = neon(cast, "CutX", Vector3.new(24, 24, 0.6), pal.core)
		element(cast, function(t)
			for _, bl in blades do
				local u = outQuad(lin(t, bl.det, bl.det + 0.12))
				local alpha = ramp(t, bl.det - 0.01, bl.det + 0.01) * (1 - ramp(t, bl.det + 0.25, tU))
				local diag = (sd * math.cos(rad(42)) * bl.sgn + UP * math.sin(rad(42))).Unit
				local pos = cross + UP * 12 + d * (1 + 5 * u)
				local cf = CFrame.fromMatrix(pos, diag, d)
				show(bl.slab, cf, alpha, cross)
				show(bl.rim, cf * CFrame.new(0, -0.5, -0.3), alpha, cross)
				show(bl.haze, cf * CFrame.new(0, 1.4, 0), alpha * 0.6, cross)
			end
			local fa = ramp(t, det1 - 0.01, det1 + 0.01) * (1 - ramp(t, det2 + 0.04, det2 + 0.2))
			local fpos = cross + UP * 12 + d * 0.5
			show(flashX, CFrame.lookAt(fpos, fpos + d), fa, cross)
			return t < tU
		end)
		at(cast, det1, function()
			gb(cast, "ShardBurst", { at = cross, size = 24 })
			gb(cast, "CutFlash", { at = cross + UP * 8, direction = (sd + UP).Unit, size = 26 })
		end)
		at(cast, det2, function()
			gb(cast, "CutFlash", { at = cross + UP * 8, direction = (-sd + UP).Unit, size = 26 })
			burst(cast, "Impact", "DustSkirt", { at = cross, size = 26, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	end
end

-- A glass wall standing on the segment a->b (floor points), facing the camera side, rising at `det` to `height` with
-- shard crests to `crest`, an emerald cut seam across its face and a bottle-green back; it shatters from `breakAt`.
-- (lead ruling, 1 Dec: rising staircase) A glass step standing across the view at the middle of segment a->b: its face
-- toward the camera (normal against the cast aim), as wide as the segment's lateral span, `height` tall. Opaque white
-- glass with a thick bottle-green frame (an opaque dark slab behind, larger on every side) and an emerald cut seam along
-- its top edge that flares white on its damaging frame. Heights climb near to far, so the six steps show as a zigzag
-- staircase climbing down the lane. `crest` adds shard spikes on top (the far step carries the hero).
local function stairWall(cast, a, b, riseAt, det, breakAt, tU, height, crest)
	local pal = cast.palette
	local d = cast.facing
	local sd = right(d)
	local mid = a:Lerp(b, 0.5)
	local span = math.abs((b - a):Dot(sd))
	local width = math.max(10, span + 3)
	local pane = glass(cast, "GlassPane", Vector3.new(width, height, 1.2))
	local frame = ownPart(cast, "block")
	if frame then
		frame.Material, frame.Color = PLASTIC, pal.dark
		hide(frame)
	end
	local seam = neon(cast, "CutLine", Vector3.new(width * 0.96, 0.8, 0.8))
	local crests = {}
	for i = 1, (if crest and crest > 0 then 3 else 0) do
		local h = crest * (if i == 2 then 1 else 0.7)
		table.insert(crests, { h = glass(cast, "Shard", Vector3.new(2.6, h, 1.8), nil, cast.reduced), f = (i - 2) * 0.3, height = h, tilt = (i - 2) * 10 })
	end
	element(cast, function(t)
		if t < riseAt - 0.01 then
			return true
		end
		local rise = outBack(lin(t, riseAt, riseAt + 0.1))
		local sink = (1 - math.min(1, rise)) * height
		local alpha = ramp(t, riseAt - 0.01, riseAt + 0.01) * (1 - ramp(t, breakAt, breakAt + 0.3))
		local flare = ramp(t, det - 0.02, det + 0.01) * (1 - ramp(t, det + 0.06, breakAt + 0.05))
		local drop = ramp(t, breakAt, breakAt + 0.3) * 3
		local camera = Workspace.CurrentCamera
		if camera then
			local dist = flat(camera.CFrame.Position - mid).Magnitude
			alpha *= 0.12 + 0.88 * clamp((dist - 6) / 9, 0, 1)
		end
		local base = mid - UP * (sink + drop)
		local cf = CFrame.lookAt(base, base - d) -- the face (-Z) toward the camera
		show(pane, cf, alpha, mid)
		if frame then
			if alpha <= 0.01 then
				hide(frame)
			else
				frame.Size = Vector3.new(width + 2.4, height + 1.4, 0.6)
				frame.CFrame = cf * CFrame.new(0, height * 0.5 + 0.2, 0.95)
				frame.Transparency = 1 - 0.95 * alpha
			end
		end
		if seam then
			seam:SetSize(Vector3.new(width * 0.96, 0.8 + 1.4 * flare, 0.8 + 1.2 * flare))
			seam:SetColor(pal.saturated:Lerp(pal.core, flare))
		end
		show(seam, cf * CFrame.new(0, height - 0.3, -0.75), alpha, mid)
		for _, cr in crests do
			local p = base + sd * (width * cr.f) + UP * (height + cr.height * 0.5 - 0.6)
			show(cr.h, CFrame.fromMatrix(p, sd, UP) * CFrame.Angles(0, 0, rad(cr.tilt)), alpha, mid)
		end
		return t < tU
	end)
end

-- E "Glass circuit": coil, the mantis vanishes (the pet hides; the avatar's hand flashes), an angular path of light
-- draws itself along the floor down the lane in six segments behind a low streak, and a glass step stands up across the
-- view on each segment as it is drawn, climbing near to far (8, 11, 14, 18, 22, 26, the last crested to 32: lead ruling
-- 1 Dec, rising staircase), so the whole zigzag staircase stands at the release; the runner reappears at the far end,
-- each step bursts on its damaging frame (0.5 s after its segment was drawn) near to far, and the circuit node bursts
-- into a crown of glass shards (Tier 2 second set piece).
function M.E(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local wA, r, c, tU = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = cast.reduced
	local d = unitFlat(fp.direction or cast.facing)
	local byIdx = partsByIndex(cast)
	local vanish = wA + E_VANISH
	local segs = {}
	for i = 1, 6 do
		local lane = fpPart(cast, i)
		if lane then
			local a, b = laneLine(lane)
			table.insert(segs, { a = a, b = b, det = (byIdx[i] and byIdx[i].at) or (r + (i - 1) * E_SEG), i = i })
		end
	end
	if #segs == 0 then
		return
	end
	hideLive(cast, vanish)
	handCut(cast, vanish, d)
	at(cast, wA + 0.04, function()
		burst(cast, "Energy", "EnergyMotes", { at = cast.socket(), size = 10, color = { emissive = pal.saturated } })
	end)
	-- the streak and the path of light
	local points, times = {}, {}
	-- (lead review, 1 Dec) the emerald cut is drawn on the floor joining the walls; the streak runs low along it, and a
	-- mantis afterimage marks every turn at both qualities
	for i, s in segs do
		local t0, t1 = vanish + (i - 1) * E_SEG, vanish + i * E_SEG
		s.t1 = t1
		if i == 1 then
			table.insert(points, s.a + UP * 1.4)
			table.insert(times, t0)
		end
		table.insert(points, s.b + UP * 1.4)
		table.insert(times, t1)
		cutLine(cast, s.a + UP * 0.4, s.b + UP * 0.4, t0, t1, s.det, { width = 1.3, after = 0.22 })
		if i < #segs then
			streakGhost(cast, floorAt(cast, s.b), unitFlat(segs[i + 1].b - segs[i + 1].a, d), t1, 0.4)
		end
	end
	streakHead(cast, points, times)
	-- the runner reappears where the path ends
	local endP = floorAt(cast, segs[#segs].b)
	local arrive = vanish + #segs * E_SEG
	runnerArrive(cast, endP, d, arrive, arrive + 0.9)
	-- the walls rise as their segments are drawn, so all six stand at the release; they burst near to far on their
	-- damaging frames and shatter just after
	local lampPart, light = lamp(cast, pal.saturated, 48)
	for _, s in segs do
		local mid = s.a:Lerp(s.b, 0.5)
		s.breakAt = s.det + 0.14
		local h = STAIR[s.i] or 20
		stairWall(cast, s.a, s.b, s.t1 - 0.02, s.det, s.breakAt, tU, h, if s.i == #segs then 6 else 0)
		at(cast, s.det, function()
			if s.i == 1 then
				-- the release reads at once at both qualities: the first wall's flash and glints (law 6 burst)
				burst(cast, "Impact", "ImpactFlash", { at = mid + UP * 8, size = 18, color = { emissive = pal.core, dark = pal.dark } })
				burst(cast, "Energy", "Starburst", { at = mid + UP * 18, size = 14, color = { emissive = pal.saturated } })
				burst(cast, "Impact", "DustSkirt", { at = mid, size = 20, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
				burst(cast, "Energy", "SparkShower", { at = mid + UP * 12, size = 16, color = { emissive = pal.core } })
				burst(cast, "Impact", "SpeedCone", { at = mid + UP * 4, direction = d, size = 20, color = { emissive = pal.core, dark = pal.dark } })
			end
			if not reduced and s.i % 2 == 1 then
				gb(cast, "ShardBurst", { at = mid, size = 26 })
			elseif s.i % 2 == 0 or reduced then
				gb(cast, "CutFlash", { at = mid + UP * 3, direction = unitFlat(s.b - s.a), size = 24 })
			end
			if lampPart then
				lampPart.CFrame = CFrame.new(mid + UP * 10)
			end
		end)
	end
	if light then
		local first, last = segs[1].det, segs[#segs].det
		element(cast, function(t)
			light.Brightness = 4 * ramp(t, first - 0.02, first + 0.03) * (1 - ramp(t, last + 0.1, last + 0.6))
			return t < last + 0.65
		end)
	end
	-- the circuit node: the caster arrives on it and it bursts into a crown of glass shards 26 tall
	local nodeLane = fpPart(cast, 7)
	local node = (nodeLane and nodeLane.origin) or floorAt(cast, cast.casterFloor + d * 88)
	local nodeAt = (byIdx[7] and byIdx[7].at) or c
	local crown = {}
	local nCrown = if reduced then 3 else 6
	for i = 1, nCrown do
		table.insert(crown, { h = glass(cast, "Shard", Vector3.new(3.4, 26, 2.4)), yaw = (i - 1) * (360 / nCrown) + 15, lean = if i % 2 == 0 then 14 else 22 })
	end
	element(cast, function(t)
		if t < nodeAt - 0.01 then
			return true
		end
		local rise = outBack(lin(t, nodeAt, nodeAt + 0.1))
		local alpha = ramp(t, nodeAt - 0.01, nodeAt + 0.01) * (1 - ramp(t, tU - 0.5, tU - 0.1))
		for _, cr in crown do
			local out = turnY(d, cr.yaw)
			local tilt = CFrame.fromAxisAngle(right(out), -rad(cr.lean))
			local foot = node + out * 2.5 - UP * (1 - math.min(1, rise)) * 26
			local cf = CFrame.new(foot) * tilt * CFrame.new(0, 13, 0) * CFrame.lookAt(Vector3.zero, out)
			-- camera side shards stay out of the follow camera's line to the caster (law 8)
			local camSide = clamp((out:Dot(-cast.facing) - 0.4) / 0.4, 0, 1)
			show(cr.h, cf, alpha * (1 - 0.7 * camSide), node)
		end
		return t < tU
	end)
	at(cast, nodeAt, function()
		gb(cast, "ShardBurst", { at = node, size = 32 })
		burst(cast, "Impact", "ImpactFlash", { at = node + UP * 6, size = 22, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Energy", "Starburst", { at = node + UP * 20, size = 16, color = { emissive = pal.saturated } })
		if not reduced then
			burst(cast, "Impact", "DustColumn", { at = node, size = 22, color = { emissive = pal.saturated, dark = pal.dark } })
		end
	end)
	if not reduced then
		for i, s in segs do
			if i % 2 == 0 then
				at(cast, s.breakAt, function()
					gb(cast, "ShardBurst", { at = s.a:Lerp(s.b, 0.5), size = 22 })
				end)
			end
		end
	end
end

-- F "Critical angle": crouch, a 25-stud leap that comes down blade first behind a falling glass spearhead and a light
-- trail, the landing strike, a star of twelve cut lines along the floor, and 0.5 s later twelve glass blades jutting
-- 13 tall along the rays.
function M.F(cast)
	local k, pal = cast.k, cast.palette
	local wA, r, tU = k.windupAt, k.releaseAt, k.tailUntil
	local reduced = cast.reduced
	local byIdx = partsByIndex(cast)
	local landing = fpPart(cast, 1)
	local centre = (landing and landing.origin) or cast.casterFloor + cast.facing * 22
	local mv = k.movement
	local from = (mv and mv.from) or cast.casterFloor
	local to = (mv and mv.to) or centre
	local mStart = (mv and mv.start) or (r - 0.45)
	local mFinish = (mv and mv.finish) or r
	local height = (mv and mv.height) or 25
	local function arcAt(t)
		local u = clamp((t - mStart) / math.max(0.05, mFinish - mStart), 0, 1)
		return from:Lerp(to, u) + UP * (4 * height * u * (1 - u) + 3), u
	end
	at(cast, wA + 0.03, function()
		burst(cast, "Impact", "DustSkirt", { at = from, size = 10, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		burst(cast, "Energy", "EnergyMotes", { at = cast.socket(), size = 9, color = { emissive = pal.saturated } })
	end)
	at(cast, mStart, function()
		burst(cast, "Impact", "SpeedCone", { at = from + UP * 2, direction = UP, size = 18, color = { emissive = pal.core, dark = pal.dark } })
	end)
	-- the dive: a light trail from the apex down to the caster, and a glass spearhead pointing down ahead of it
	local trailG, trailC = ownPart(cast, "block"), ownPart(cast, "block")
	if trailG and trailC then
		trailG.Material, trailG.Color = NEON, pal.saturated
		trailC.Material, trailC.Color = NEON, pal.core
		hide(trailG)
		hide(trailC)
	end
	local spear = glass(cast, "Shard", Vector3.new(2.4, 7, 1.8))
	local apexT = mStart + (mFinish - mStart) * 0.5
	element(cast, function(t)
		if t < apexT or t > r + 0.3 then
			if t > r + 0.3 then
				hide(trailG)
				hide(trailC)
				show(spear, PARK, 0, centre)
				return false
			end
			return true
		end
		local apex = from:Lerp(to, 0.5) + UP * (height + 3)
		local p = arcAt(math.min(t, mFinish))
		local fade = 1 - ramp(t, r + 0.05, r + 0.3)
		local len = math.max(0.5, (apex - p).Magnitude)
		local cf = CFrame.lookAt(apex:Lerp(p, 0.5), p)
		if trailG and trailC then
			trailG.Size = Vector3.new(1.6, 1.6, len)
			trailG.CFrame = cf
			trailG.Transparency = 1 - 0.75 * fade
			trailC.Size = Vector3.new(0.6, 0.6, len)
			trailC.CFrame = cf
			trailC.Transparency = 1 - fade
		end
		local dir = (p - apex).Unit
		show(spear, CFrame.fromMatrix(p + dir * 2, right(cast.facing), -dir), fade * (1 - ramp(t, r, r + 0.08)), p)
		return true
	end)
	-- landing: the strike, then the star of twelve lines and the twelve blades
	at(cast, r, function()
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 2, size = 16, color = { emissive = pal.core, dark = pal.dark } })
		burst(cast, "Impact", "DustSkirt", { at = centre, size = 20, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		gb(cast, "ShardBurst", { at = centre, size = 22 })
	end)
	for j = 2, 13 do
		local lane = fpPart(cast, j)
		if lane then
			local a, _, dirOut = laneLine(lane)
			local det = (byIdx[j] and byIdx[j].at) or (r + HANG)
			local ray0, ray1 = a + dirOut * 1.5 + UP * 0.35, a + dirOut * 15.2 + UP * 0.35
			cutLine(cast, ray0, ray1, r + 0.01, r + 0.09, det, { width = 0.5, after = 0.18 })
			-- law 8: blades on the camera side of the landing stay short so the caster stays in view
			local camSide = dirOut:Dot(-cast.facing) > 0.55
			local h = if camSide then 9 else 15
			local blade = glass(cast, "Shard", Vector3.new(4.4, h, 2.2))
			local seam = (not reduced) and neon(cast, "CutLine", Vector3.new(h * 0.8, 0.5, 0.5))
			local foot = a + dirOut * 9.5
			element(cast, function(t)
				if t < det - 0.01 then
					return true
				end
				local rise = outBack(lin(t, det, det + 0.08))
				local alpha = ramp(t, det - 0.01, det + 0.01) * (1 - ramp(t, det + 0.35, tU))
				local sink = (1 - math.min(1, rise)) * h + ramp(t, det + 0.35, tU) * h * 0.6
				local tilt = CFrame.fromAxisAngle(right(dirOut), -rad(20))
				local cf = CFrame.new(foot - UP * sink) * tilt * CFrame.new(0, h * 0.5, 0) * CFrame.lookAt(Vector3.zero, -dirOut)
				show(blade, cf, alpha, foot)
				if seam then
					show(seam, cf * CFrame.new(0, 0, -1.05) * CFrame.Angles(0, 0, rad(90)), alpha, foot)
				end
				return t < tU
			end)
			if (not reduced and j % 2 == 0) or j % 4 == 0 then
				at(cast, det, function()
					gb(cast, "CutFlash", { at = a + dirOut * 8 + UP * 1, direction = dirOut, size = 18 })
				end)
			end
		end
	end
	local det = (byIdx[2] and byIdx[2].at) or (r + HANG)
	at(cast, det, function()
		gb(cast, "ShardBurst", { at = centre, size = 30 })
		burst(cast, "Impact", "DustSkirt", { at = centre, size = 30, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
end

-- R "Double bevel": the arms open to opposite sides, then sweep across each other drawing two arcs (knee height right
-- to left, head height left to right) and a seam line where they cross. 0.5 s later each arc detonates into a flat
-- plane of glass across the whole fan, the two planes scissor in opposite directions and shatter, and the seam bursts
-- into a row of glass fins up to 18 tall.
local function glassPlane(cast, origin, d, radius, angle, height, det, tU, turn)
	local pal = cast.palette
	local n = 7
	local spread = angle - 16 -- with the 8-degree scissor the outer slabs stay inside the fan (law 10)
	local step = spread / n
	local pieces = {}
	local chord = 2 * radius * 0.78 * math.sin(rad(step / 2)) * 1.08
	for i = 1, n do
		local slab, under, rim = ownPart(cast, "block"), (not cast.reduced) and ownPart(cast, "block") or nil, ownPart(cast, "block")
		if slab then
			slab.Material, slab.Color = PLASTIC, cast.paneColor
			hide(slab)
		end
		if under then
			under.Material, under.Color = PLASTIC, pal.dark
			hide(under)
		end
		if rim then
			rim.Material, rim.Color = NEON, pal.saturated
			hide(rim)
		end
		table.insert(pieces, { slab = slab, under = under, rim = rim, yaw = -spread / 2 + (i - 0.5) * step })
	end
	element(cast, function(t)
		if t < det - 0.01 then
			return true
		end
		local alpha = ramp(t, det - 0.01, det + 0.01) * (1 - ramp(t, det + 0.28, math.min(tU, det + 0.62)))
		if alpha <= 0.01 and t > det + 0.1 then
			for _, pc in pieces do
				hide(pc.slab)
				hide(pc.under)
				hide(pc.rim)
			end
			return false
		end
		local sc = outQuad(lin(t, det, det + 0.22)) * turn
		local drop = ramp(t, det + 0.28, det + 0.62) * 1.5
		for _, pc in pieces do
			local dd = turnY(d, pc.yaw + sc)
			local len = radius * 0.9 - 2
			local c0 = origin + dd * (2 + len * 0.5) + UP * (height - drop)
			local cf = CFrame.lookAt(c0, c0 + dd)
			if pc.slab then
				pc.slab.Size = Vector3.new(chord, 0.35, len)
				pc.slab.CFrame = cf
				pc.slab.Transparency = 1 - alpha
			end
			if pc.under then
				pc.under.Size = Vector3.new(chord * 1.05, 0.25, len * 1.03)
				pc.under.CFrame = cf * CFrame.new(0, -0.32, 0)
				pc.under.Transparency = 1 - 0.6 * alpha
			end
			if pc.rim then
				pc.rim.Size = Vector3.new(chord * 1.02, 0.4, 0.7)
				pc.rim.CFrame = cf * CFrame.new(0, 0.05, -len * 0.5)
				pc.rim.Transparency = 1 - alpha
			end
		end
		return true
	end)
end

function M.R(cast)
	local k, pal = cast.k, cast.palette
	local wA, r, tU = k.windupAt, k.releaseAt, k.tailUntil
	local reduced = cast.reduced
	local byIdx = partsByIndex(cast)
	local knee, seamLane = fpPart(cast, 1), fpPart(cast, 3)
	local origin = (knee and knee.origin) or cast.casterFloor
	local d = unitFlat((knee and knee.direction) or cast.facing)
	local radius = (knee and knee.radius) or 32
	local angle = (knee and knee.angle) or 140
	local detK = (byIdx[1] and byIdx[1].at) or (r + 0.03)
	local detH = (byIdx[2] and byIdx[2].at) or (detK + 0.05)
	local detS = (byIdx[3] and byIdx[3].at) or (detK + 0.1)
	local s0, s1 = wA + 0.25, wA + 0.45
	at(cast, wA + 0.03, function()
		burst(cast, "Energy", "EnergyMotes", { at = cast.socket(), size = 10, color = { emissive = pal.saturated } })
	end)
	-- two arcs drawn by the sweeping blades, six chords each
	local arcR = radius * 0.78
	local function arc(h, fromYaw, toYaw, det)
		local n = 6
		for i = 1, n do
			local y0 = fromYaw + (toYaw - fromYaw) * (i - 1) / n
			local y1 = fromYaw + (toYaw - fromYaw) * i / n
			local a = origin + turnY(d, y0) * arcR + UP * h
			local b = origin + turnY(d, y1) * arcR + UP * h
			cutLine(cast, a, b, s0 + (s1 - s0) * (i - 1) / n, s0 + (s1 - s0) * i / n, det, { width = 0.55, after = 0.2 })
		end
	end
	local half = angle / 2 - 4
	arc(1.5, half, -half, detK) -- the right arm at knee height, right to left (positive yaw is the caster's right)
	arc(5.5, -half, half, detH) -- the left arm at head height, left to right
	at(cast, s0, function()
		burst(cast, "Impact", "SpeedCone", { at = origin + UP * 3, direction = d, size = 20, color = { emissive = pal.core, dark = pal.dark } })
	end)
	-- the seam where the blades cross (drawn at the crossing, mid sweep)
	local sa, sb = origin + d * 3, origin + d * 30
	if seamLane then
		local a, b = laneLine(seamLane)
		sa, sb = a + (b - a).Unit * 3, b
	end
	local mid = (s0 + s1) / 2
	cutLine(cast, sa + UP * 0.35, sb + UP * 0.35, mid, mid + 0.06, detS, { width = 0.5, after = 0.2 })
	-- the planes
	glassPlane(cast, origin, d, radius, angle, 1.5, detK, tU, 8)
	glassPlane(cast, origin, d, radius, angle, 5.5, detH, tU, -8)
	-- the seam fins
	local fins = {}
	for i, spec in { { 8, 12 }, { 14, 16 }, { 20, 18 }, { 26, 14 } } do
		if not reduced or i % 2 == 1 or i == 3 then
			table.insert(fins, {
				f = spec[1],
				h = spec[2],
				pane = glass(cast, "Shard", Vector3.new(3.4, spec[2], 2.2)),
				seam = (not reduced) and neon(cast, "CutLine", Vector3.new(spec[2] * 0.8, 0.5, 0.5)),
				delay = (i - 1) * 0.03,
			})
		end
	end
	local sd = unitFlat(sb - sa, d)
	element(cast, function(t)
		if t < detS - 0.01 then
			return true
		end
		for _, fin in fins do
			local t0 = detS + fin.delay
			local rise = outBack(lin(t, t0, t0 + 0.08))
			local alpha = ramp(t, t0 - 0.01, t0 + 0.01) * (1 - ramp(t, t0 + 0.45, tU))
			local sink = (1 - math.min(1, rise)) * fin.h + ramp(t, t0 + 0.45, tU) * fin.h * 0.5
			local foot = sa + sd * (fin.f - 3)
			local cf = CFrame.lookAt(foot + UP * (fin.h * 0.5 - sink), foot + UP * (fin.h * 0.5 - sink) - sd)
			show(fin.pane, cf, alpha, foot)
			if fin.seam then
				show(fin.seam, cf * CFrame.new(0, 0, -1.15) * CFrame.Angles(0, 0, rad(90)), alpha, foot)
			end
		end
		return t < tU
	end)
	at(cast, detK, function()
		gb(cast, "CutFlash", { at = origin + d * arcR + UP * 1.5, direction = right(d), size = 30 })
		burst(cast, "Impact", "ShockRingGround", { at = origin, size = radius * 1.6, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	at(cast, detH, function()
		gb(cast, "CutFlash", { at = origin + d * arcR + UP * 5.5, direction = -right(d), size = 30 })
	end)
	at(cast, detS, function()
		gb(cast, "ShardBurst", { at = sa:Lerp(sb, 0.45), size = 24 })
		if not reduced then
			gb(cast, "ShardBurst", { at = sa:Lerp(sb, 0.8), size = 22 })
		end
	end)
	at(cast, detK + 0.3, function()
		for _, y in (if reduced then { 0 } else { -45, 0, 45 }) do
			gb(cast, "ShardBurst", { at = floorAt(cast, origin + turnY(d, y) * radius * 0.6), size = 22 })
		end
	end)
end

-- Q "Total reflection": twelve mirrors rise along both sides of the lane, the mantis (the pet hides; the avatar's hand
-- flashes) becomes a streak bouncing between them and draws sixteen cut lines in 1.2 s, the runner lands at the far end
-- and sheathes, the lines detonate near to far in four waves into glass fins rising 20 to 50, the last wave crashes
-- toward the camera, and the mirrors shatter last across the whole lane.
function M.Q(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local wA, r, tU = k.windupAt, k.releaseAt, k.tailUntil
	local reduced = cast.reduced
	local byIdx = partsByIndex(cast)
	local shatterLane = fpPart(cast, Q_LINES + 1)
	local d = unitFlat((shatterLane and shatterLane.direction) or fp.direction or cast.facing)
	local sd = right(d)
	local base = cast.casterFloor
	local shatterAt = (byIdx[Q_LINES + 1] and byIdx[Q_LINES + 1].at) or (r + 1.25)
	local vanish = wA + Q_VANISH
	-- the mirrors
	local mirrors = {}
	for _, s in { -1, 1 } do
		for i, f in MIRRORS do
			local foot = floorAt(cast, base + d * f + sd * s * MIRROR_SIDE)
			table.insert(mirrors, {
				s = s,
				f = f,
				foot = foot,
				rise = wA + 0.05 + (i - 1) * 0.07,
				pane = glass(cast, "GlassPane", Vector3.new(15.6, MIRROR_H, 0.9)),
				-- the bottle-green alpha back is an own slab at both qualities (keeps the Reduced pool budget for the fins)
				back = ownPart(cast, "block"),
			})
			hide(mirrors[#mirrors].back)
		end
	end
	-- the bottle-green canyon: tall alpha haze curtains behind each mirror row (the Q's dark value layer at its peak)
	local curtains = {}
	for _, sgn in { -1, 1 } do
		for i = 1, 3 do
			local part = ownPart(cast, "block")
			if part then
				part.Material, part.Color = PLASTIC, pal.dark
				hide(part)
				table.insert(curtains, { part = part, s = sgn, f = 19 + (i - 1) * 36, rise = wA + 0.1 + (i - 1) * 0.12 })
			end
		end
	end
	element(cast, function(t)
		for _, cu in curtains do
			local rise = outQuad(lin(t, cu.rise, cu.rise + 0.3))
			local alpha = rise * (1 - ramp(t, shatterAt + 0.1, shatterAt + 0.6))
			if alpha <= 0.01 then
				hide(cu.part)
			else
				local h = 48 * rise
				local foot = floorAt(cast, base + d * cu.f + sd * cu.s * (MIRROR_SIDE + 2.2))
				cu.part.Size = Vector3.new(0.6, h, 36.5)
				cu.part.CFrame = CFrame.lookAt(foot + UP * (h * 0.5), foot + UP * (h * 0.5) + d)
				cu.part.Transparency = 1 - 0.72 * alpha
			end
		end
		return t < tU
	end)
	element(cast, function(t)
		for _, m in mirrors do
			if t >= m.rise - 0.01 then
				local rise = outBack(lin(t, m.rise, m.rise + 0.14))
				local sink = (1 - math.min(1, rise)) * MIRROR_H
				local topple = outQuad(lin(t, shatterAt, shatterAt + 0.4)) * 70
				local alpha = ramp(t, m.rise - 0.01, m.rise + 0.01) * (1 - ramp(t, shatterAt + 0.05, shatterAt + 0.45))
				local inward = -sd * m.s
				local cf = CFrame.lookAt(m.foot - UP * sink, m.foot - UP * sink + inward) * CFrame.Angles(rad(topple), 0, 0)
				show(m.pane, cf, alpha, m.foot)
				if m.back then
					if alpha <= 0.01 then
						hide(m.back)
					else
						m.back.Material, m.back.Color = PLASTIC, pal.dark
						m.back.Size = Vector3.new(16.8, MIRROR_H + 1.2, 0.5)
						m.back.CFrame = cf * CFrame.new(0, (MIRROR_H + 1.2) * 0.5 - 0.6, 0.9)
						m.back.Transparency = 1 - 0.62 * alpha
					end
				end
			end
		end
		return t < tU
	end)
	at(cast, wA + 0.05, function()
		burst(cast, "Energy", "EnergyMotes", { at = cast.socket(), size = 12, color = { emissive = pal.saturated } })
		burst(cast, "Impact", "DustSkirt", { at = base + d * 10, size = 18, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	hideLive(cast, vanish)
	handCut(cast, vanish, d)
	-- the streak and its sixteen lines
	local function hgt(j)
		return 2.5 + 9.5 * (((j * 7) % 5) / 4)
	end
	local points, times = {}, {}
	local lines = {}
	for j = 1, Q_LINES do
		local lane = fpPart(cast, j)
		local a, b
		if lane then
			a, b = laneLine(lane)
		else
			a = base + d * (6 + Q_STEP * (j - 1)) + sd * (if j % 2 == 1 then -Q_SIDE else Q_SIDE)
			b = base + d * (6 + Q_STEP * j) + sd * (if j % 2 == 1 then Q_SIDE else -Q_SIDE)
		end
		local t0, t1 = vanish + (j - 1) * Q_DRAW, vanish + j * Q_DRAW
		local det = (byIdx[j] and byIdx[j].at) or (r + (math.ceil(j / Q_WAVE) - 1) * Q_WAVE * Q_DRAW)
		local pa, pb = a + UP * hgt(j - 1), b + UP * hgt(j)
		if j == 1 then
			table.insert(points, pa)
			table.insert(times, t0)
		end
		table.insert(points, pb)
		table.insert(times, t1)
		cutLine(cast, pa, pb, t0, t1, det, { width = 0.6, after = 0.2 })
		table.insert(lines, { a = a, b = b, pb = pb, det = det, wave = math.ceil(j / Q_WAVE), j = j, bounce = t1 })
		if j < Q_LINES and j % (if reduced then 4 else 2) == 1 then
			-- the mantis kicks off the mirror it struck, facing back across the lane
			local back = unitFlat(a - b, d)
			streakGhost(cast, floorAt(cast, b - back * 1.5), back, t1, 0.3)
		end
	end
	streakHead(cast, points, times)
	-- each bounce leaves an emerald cut across the mirror it struck (until the shatter)
	for _, ln in lines do
		local best, bestD = nil, math.huge
		for _, m in mirrors do
			local dist = (flat(m.foot - ln.b)).Magnitude
			if dist < bestD then
				best, bestD = m, dist
			end
		end
		if best and not best.cut then
			best.cut = true
			local m = best
			cutLine(cast, m.foot + d * 5.5 - sd * m.s * 0.7 + UP * 2, m.foot - d * 5.5 - sd * m.s * 0.7 + UP * 15.5, ln.bounce, ln.bounce + 0.05, shatterAt, { width = 0.45, after = 0.12 })
		end
		if not reduced or ln.j % 2 == 0 then
			at(cast, ln.bounce, function()
				burst(cast, "Impact", "ImpactFlash", { at = ln.pb, size = 6, color = { emissive = pal.core, dark = pal.dark } })
			end)
		end
	end
	-- the runner lands at the far end and sheathes
	local landAt = vanish + Q_LINES * Q_DRAW
	local farP = floorAt(cast, base + d * 112)
	runnerArrive(cast, farP, d, landAt, landAt + 0.12)
	-- the fins, near to far
	for _, ln in lines do
		local keep = true -- every line's fin at both qualities (Reduced drops their hull edges to stay in the pool budget)
		if keep then
			local h = FIN_H[ln.wave] + (((ln.j * 5) % 3) - 1) * 2
			local foot = ln.a:Lerp(ln.b, 0.5)
			local fin = glass(cast, "Shard", Vector3.new(({ 12, 11, 10, 12 })[ln.wave], h, 1.8), nil, reduced and ln.wave < 4)
			local seam = (not reduced) and neon(cast, "CutLine", Vector3.new(h * 0.85, 0.7, 0.7))
			local last = ln.wave == 4
			local breakAt = if last then shatterAt else ln.det + 0.8
			element(cast, function(t)
				if t < ln.det - 0.01 then
					return true
				end
				local rise = outBack(lin(t, ln.det, ln.det + 0.1))
				local sink = (1 - math.min(1, rise)) * h
				local alpha = ramp(t, ln.det - 0.01, ln.det + 0.01) * (1 - ramp(t, breakAt, breakAt + (if last then 0.4 else 0.22)))
				-- the last wave crashes toward the camera (law 1: angle a far hero toward the camera, never shrink it)
				local crash = if last then outQuad(lin(t, shatterAt - 0.2, shatterAt + 0.25)) * 38 else 0
				local root = foot - UP * sink
				local cf = CFrame.lookAt(root, root - d) * CFrame.Angles(rad(-crash), 0, 0) * CFrame.new(0, h * 0.5, 0)
				show(fin, cf, alpha, foot)
				if seam then
					show(seam, cf * CFrame.new(0, 0, -0.9) * CFrame.Angles(0, 0, rad(90)), alpha, foot)
				end
				return t < tU
			end)
		end
	end
	-- wave bursts and the moving light
	local lampPart, light = lamp(cast, pal.saturated, 60)
	for w = 1, Q_WAVE do
		local wl = {}
		for _, ln in lines do
			if ln.wave == w then
				table.insert(wl, ln)
			end
		end
		if #wl > 0 then
			local det = wl[1].det
			at(cast, det, function()
				local centre = wl[1].a:Lerp(wl[#wl].b, 0.5)
				gb(cast, "ShardBurst", { at = centre, size = 20 + 6 * w })
				for i, ln in wl do
					if (not reduced and i % 2 == 1) or i == 1 then
						gb(cast, "CutFlash", { at = ln.a:Lerp(ln.b, 0.5) + UP * 4, direction = unitFlat(ln.b - ln.a), size = 28 })
					end
				end
				if lampPart then
					lampPart.CFrame = CFrame.new(centre + UP * 14)
				end
				if w == Q_WAVE then
					burst(cast, "Energy", "Starburst", { at = centre + UP * 46, size = 26, color = { emissive = pal.saturated } })
				end
			end)
		end
	end
	if light then
		local first = r
		element(cast, function(t)
			light.Brightness = 5 * ramp(t, first - 0.02, first + 0.04) * (1 - ramp(t, shatterAt + 0.2, shatterAt + 0.8))
			return t < shatterAt + 0.85
		end)
	end
	-- the shatter
	at(cast, shatterAt, function()
		local picks = if reduced then { 1, 12 } else { 1, 7, 6, 12 }
		for _, i in picks do
			local m = mirrors[i]
			if m then
				gb(cast, "MirrorShatter", { at = m.foot, size = 40 })
			end
		end
		gb(cast, "ShardBurst", { at = base + d * 106, size = 36 })
		burst(cast, "Impact", "ImpactFlash", { at = base + d * 60 + UP * 8, size = 30, color = { emissive = pal.core, dark = pal.dark } })
		if lampPart then
			lampPart.CFrame = CFrame.new(base + d * 60 + UP * 16)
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
	for _, g in cast.trails do
		freeClone(g)
	end
	table.clear(cast.trails)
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
			core = typeof(pal.core) == "Color3" and pal.core or Color3.fromRGB(248, 255, 250),
			saturated = typeof(pal.saturated) == "Color3" and pal.saturated or Color3.fromRGB(22, 214, 96),
			dark = typeof(pal.dark) == "Color3" and pal.dark or Color3.fromRGB(10, 50, 30),
			accent = typeof(pal.accent) == "Color3" and pal.accent or Color3.fromRGB(214, 255, 226),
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
	cast.paneColor = cast.palette.core:Lerp(Color3.fromRGB(222, 238, 228), 0.4) -- glass white, a little below the core so the cut lines and flashes stay brightest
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
			warn("[S18] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- One re-pose per live pet per frame: the newest active cast of that pet owns its pose. Pets hidden while the mantis
-- is a streak are not posed (the runner carries the arrival).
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
					warn("[S18] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(alive)
					warn("[S18] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
			if cast.liveHidden then
				setLiveHidden(cast, true) -- PetController may respawn the body; keep it hidden while the mantis is a streak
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

local MESHES = { "CrescentThin", "CrescentThick", "CutLine", "CutX", "GlassPane", "Shard" }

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
	RunService:BindToRenderStep("GlassboltCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
			-- PetController writes the body's LocalTransparencyModifier every frame (its arrival fade), so a pet that is a
			-- streak of light is hidden again here, after it.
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
		{ "Impact", "ShockRingGround" }, { "Impact", "RubbleSpray" }, { "Impact", "ShockDome" }, { "Energy", "EnergyMotes" },
		{ "Energy", "MuzzleFlare" }, { "Energy", "Starburst" }, { "Energy", "BoltStrip" }, { "Energy", "SparkShower" },
	}
	if GB then
		for _, effect in { "CutFlash", "ShardBurst", "MirrorShatter" } do
			if GB[effect] then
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
	local out = { stats = table.clone(stats), casts = {}, library = GB ~= nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, runner = cast.runner and true or false })
	end
	return out
end

-- Cost of one live re-pose (R sweep, 17 channels) averaged over n calls, per pet and for five pets.
function Species.Bench(n, _frames)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and liveRig(model)
	if not rig then
		return { error = "no S18 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 0.75, contactAt = 0.78, tailUntil = 1.63 } }
	local deltas = {}
	Perform.R(fake, 0.4, deltas)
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
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("GlassboltStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "GlassboltStudioBridge"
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
