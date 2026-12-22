--!nonstrict
-- E06 Cindermimic species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-e06-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\E06\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E06". The Cast Director draws the shared spectacle stack; this module
-- draws Cindermimic's copies: scarlet arm outlines 10 tall that trace each palm swipe and repeat it from the echo (M1),
-- scarlet copies of the macaque that peel off a lunge down the lane like broken video frames and strike further along
-- (E), scarlet frames left at each sideways jump and a tail curl 14 tall from the last one (F), two arm outlines 17 tall
-- scissoring through the fan with a scarlet copy of the nearest teammate spinning in it (R), and the Q: a bridge of fifty
-- scarlet macaque echoes 40 tall arcing over the field under a crimson-black sky, the picture tearing in scan lines, a
-- frozen frame, a skip, every echo striking down at once and the whole bridge replaying the strike.
-- Every hero has a glitch-white core (tear edges, fingertips, strike flashes), scarlet body and a crimson-black dark
-- (Highlight outlines on the copies, deep haze behind the traces, the Niagara dark passes).
--
-- Echoes are AbilityRigDouble copies of the pet's own body (tinted scarlet, never primitives): one frozen snapshot per
-- cast, copied per echo. The F's jump frames copy the caster (the avatar on a manual cast). The R's mirror copies the
-- nearest teammate pet when its body is a mesh rig, else its own.
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (both hands, the tail, the face)
-- through BONE_MAP channels; the stand-in body is reached only through that map (Decisions, "Channel map"). Nothing here
-- names the stand-in species. The avatar's body belongs to the universal avatar cast clip: E06 attaches its traces to
-- the avatar's hand and never poses avatar joints.
--
-- Hook "Copycat" (init's `shadow` op, S56's, reused as is): abilityKit.hook.shadow = { point, delay, aim, parts = {
-- { index, source, footprint } } }. The echo stands at `point` and repeats each damaging part `delay` s later.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3); rig copies take the same
-- per-part factor every frame. The Q's sky goes through the shared SkySetPiece arbiter. No soft matter: every hero is
-- hard (creature copies, Neon traces); plainShare is 0 by construction (no visible plain part over 1.5 studs).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/E06 (NS_GlitchTear, NS_EchoSmear, NS_ScarletStrike, NS_RecursionRain), registered by the
-- generated Vfx/E06CindermimicNiagara module as library "Cindermimic" once baked.


local CollectionService = game:GetService("CollectionService")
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
local MeshKit = require(Shared:WaitForChild("Vfx"):WaitForChild("MeshKit"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local SkySetPiece = require(controllers:WaitForChild("SkySetPiece"))

-- Optional modules (pcall-guarded): the shared rig double (F4b) and PetController.
local function optional(name)
	local module = controllers:FindFirstChild(name)
	if module then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end
local Rig = optional("AbilityRigDouble")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E06CindermimicNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Cindermimic (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Cindermimic = Library.Cindermimic or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "E06"
-- Species art palette (Decisions): glitch white core (tear edges, fingertips, strike flashes), scarlet bodies (the
-- echoes and traces), crimson second tone, crimson-black dark (outlines, haze, the Q sky; never near-black). `lime` is
-- the ROLE edge role (a pale scarlet light), `grey` the frozen-frame grey-pink, `hot` the hot scarlet of a trace's
-- leading edge, `tear` the glitch white of the scan lines.
local ART = {
	core = Color3.fromRGB(255, 240, 240),
	saturated = Color3.fromRGB(214, 26, 44),
	deep = Color3.fromRGB(150, 14, 40),
	dark = Color3.fromRGB(70, 10, 22),
	complement = Color3.fromRGB(150, 14, 40),
	lime = Color3.fromRGB(255, 120, 120),
	grey = Color3.fromRGB(160, 120, 128),
	hot = Color3.fromRGB(255, 92, 92),
	tear = Color3.fromRGB(246, 246, 255),
	-- ember: the lit core inside every echo copy and stroke (Rework 11 Dec: the move, not the lime floor, is the brightest 5%)
	ember = Color3.fromRGB(255, 110, 96),
}
local SPECIES_LIB = "Cindermimic"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's sockets onto CindermimicRig's bones, remapped 11 Dec; Decisions "Channel map") ─
-- Channels (model space, the pet faces -Z): +X pitch tips a joint forward. HandL/HandR are the macaque's arms (shoulder,
-- forearm and hand: every palm swipe and the Q reach), Chest the upper spine (the reach and the shrug), Head the face
-- (the watching look and the head tilt), Jaw the mouth (no jaw bone: a small head nod), Tail the tail (the F sweep:
-- TailBase, TailArc, TailTip), LegL/LegR the braced legs.
-- When the macaque body lands, this map is the only edit (B6, H3). Bones a rig lacks are skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Chest = { { "Chest", 1 } },
	Head = { { "Head", 1 } },
	Jaw = { { "Head", 0.25 } }, -- CindermimicRig has no jaw bone: the mouth beat rides the head as a small nod
	HandL = { { "ArmL", 0.55 }, { "ForearmL", 0.3 }, { "HandL", 0.15 } },
	HandR = { { "ArmR", 0.55 }, { "ForearmR", 0.3 }, { "HandR", 0.15 } },
	LegL = { { "LegL", 0.7 }, { "ShinL", 0.3 } },
	LegR = { { "LegR", 0.7 }, { "ShinR", 0.3 } },
	Tail = { { "TailBase", 0.45 }, { "TailArc", 0.35 }, { "TailTip", 0.2 } },
}
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
local GROUP_MAP = { Body = "Body", Chest = "Body", Head = "Head", HandL = "ArmL", HandR = "ArmR", LegL = "LegL", LegR = "LegR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "ArmL", "ArmR", "LegL", "LegR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- unused (no planted state outlives a cast); Debug lists it
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, doubles = 0, doubleMisses = 0, echoes = 0,
}
Species.Stats = stats
-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────
local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	-- Batch 4 template defect (L08, 2 Dec): the Director answered "Full" at acceptance for a Reduced Effects player,
	-- so the local player's ReducedEffects attribute wins; the Director's answer is used otherwise.
	if localPlayer and localPlayer:GetAttribute("ReducedEffects") == true then
		cast.q = "Reduced"
		return "Reduced"
	end
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
end

local function reduceFlashes()
	local ok, r = pcall(CastDirector.ReduceFlashes)
	return ok and r == true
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
	local c = 1.9
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

-- 0 -> 1 -> 0 spike at `at`: rises over `up`, falls over `down`.
local function spike(t, at, up, down)
	if t < at - up or t > at + down then
		return 0
	end
	if t <= at then
		return smooth(1 - (at - t) / up)
	end
	return 1 - smooth((t - at) / down)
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

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

local function cameraPos()
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

-- A frame at `p` whose -Z faces the camera in plan, turned `turn` degrees off it (no flat camera cards: the
-- comic stars are crossed in pairs and turned off the view axis).
local function facingCamera(p, turn)
	local toCam = unitFlat(cameraPos() - p)
	local cf = CFrame.lookAt(p, p + toCam)
	return if turn then cf * CFrame.Angles(0, rad(turn), 0) else cf
end

-- ── Law 11 (warnings win): S13's per-part pass with the S30/S39 probe-plan test (G16) ───────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }
local liveWarnings = {}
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

local function warningOpacity(position, anyHeight)
	local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
	return if ok and type(k) == "number" then k else 1
end

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	local y = floorY or p.Y
	return math.min(warningOpacity(Vector3.new(p.X, y + 0.5, p.Z), true), warningOpacity(Vector3.new(p.X, y + 3, p.Z), true))
end

local function partFactor(part, floorY)
	-- law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
				Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
				f = math.min(f, law11Factor(cf * c, floorY))
				if f < 1 then
					break
				end
			end
		end
	end
	return math.min(f, probeFactor(part))
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local f = partFactor(h.Part, floorY)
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
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local f = if part.Transparency < 1 then partFactor(part, floorY) else 1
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

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("CindermimicFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CindermimicFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

local function ownPart(cast, shape, material, color, extra)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = getFolder()
	end
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or OWN_DEFAULT_COLOR
	part.Transparency = 0
	part.LocalTransparencyModifier = 0 -- a recycled form part may carry the near-camera fade
	part.CFrame = PARK
	part.Size = Vector3.new(1, 1, 1)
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
		if part:GetAttribute("Shape") == "silhouette" then
			part:Destroy()
		else
			part.CFrame = PARK
			if part.Parent ~= folder then
				part.Parent = getFolder()
			end
			local shape = part:GetAttribute("Shape") or "block"
			partFree[shape] = partFree[shape] or {}
			table.insert(partFree[shape], part)
		end
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120 -- leak guard only; endCast on the cast clock releases everything (G19)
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

-- A species burst with a shared stand-in drawn alongside until the species sheet exists (never instead of it).
local function speciesBurst(cast, effect, opts, fallback)
	local lib = Library[SPECIES_LIB]
	if lib and lib[effect] then
		return burst(cast, SPECIES_LIB, effect, opts)
	end
	if fallback then
		local f = table.clone(opts)
		return burst(cast, fallback[1], fallback[2], f)
	end
	return nil
end

local function stopFlip(h)
	if h then
		pcall(Flip.Stop, h)
	end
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
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Enemy lookup (same tag and attribute as EnemyReaction) ────────────────────────────────────────
local enemyById = {}
local function findEnemy(enemyId)
	local model = enemyById[enemyId]
	if model and model.Parent and model:GetAttribute("EnemyId") == enemyId then
		return model
	end
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		local id = m:GetAttribute("EnemyId")
		if type(id) == "string" then
			enemyById[id] = m
		end
	end
	model = enemyById[enemyId]
	return if model and model.Parent then model else nil
end

local extentsCache = setmetatable({}, { __mode = "k" })
local function enemyTop(model)
	local ext = extentsCache[model]
	if not ext then
		local ok, size = pcall(model.GetExtentsSize, model)
		ext = if ok then size else Vector3.new(4, 5, 4)
		extentsCache[model] = ext
	end
	local ok, pivot = pcall(model.GetPivot, model)
	local p = if ok then pivot.Position else Vector3.zero
	return p, ext
end


-- (BONE_MAP, GROUP_MAP and GROUP_ORDER are in the head part.)

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- Pet performance on the rig: deltas per channel at cast time t. The macaque performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the arms (the right palm swipes beats 1 and 3, the left palm chops beat 2,
-- both palms clap in on the finisher), the chest turning with each swipe; E the right arm and chest (a long reach down
-- the lane, the body lunging after it, glitch twitches as each copy peels off); F the legs and body (a crouch, three hop
-- snaps, then a full body spin that sweeps the tail); R the head (it watches the nearest teammate), the chest and both
-- arms (the shrug), then both arms crossing through the fan; Q the right arm and chest (the reach the bridge grows from,
-- held through the wind-up, twitching at the tear and frozen at the frozen frame), then both arms slamming down at the
-- strike and a recoil at the replay. Shoulder lifts stay at or under 55 degrees (the stand-in's deform gate); height
-- comes from the chest pitch and a body rear.
local function glitch(t, from, to, seed)
	-- a stepped twitch: holds a random offset for 1/20 s at a time between `from` and `to` (a broken frame)
	if t < from or t > to then
		return 0
	end
	local step = math.floor(t * 20)
	return (((step * 7919 + seed * 104729) % 97) / 48.5 - 1)
end

local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.25, E + 0.35) -- everything eases back to rest over the tail's end
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.02))
		local swipe = ramp(t, R - 0.04, C + 0.06) * settle
		if beat == 1 or beat == 3 then
			-- the right palm: cocked out, swept across the body (beat 3 the backhand: the other way)
			local s = if beat == 1 then 1 else -1
			out.HandR = pitch(30 * load + 45 * swipe) * ang(0, s * (-50 * load + 80 * swipe), 0)
			out.HandL = pitch(10 * load)
			out.Chest = ang(4 * load, s * (-22 * load + 30 * swipe), 0)
			out.Head = ang(-6 * load, s * 10 * swipe, 0)
			out.Body = CFrame.new(0, 0, -0.3 * swipe) * ang(0, s * 10 * swipe, 0)
			out.LegL, out.LegR = pitch(-8 * load), pitch(6 * load)
		elseif beat == 2 then
			-- the left palm: raised high and chopped down the lane
			out.HandL = pitch(55 * load - 35 * swipe)
			out.HandR = pitch(10 * load)
			out.Chest = pitch(-14 * load + 30 * swipe)
			out.Head = pitch(-8 * load + 12 * swipe)
			out.Body = CFrame.new(0, 0.4 * load, -0.5 * swipe) * pitch(-6 * load + 10 * swipe)
		else
			-- the finisher: both palms wide, then clapped in as the arm outlines swipe in from every side
			local hop = math.sin(math.pi * clamp((t - (R - 0.12)) / 0.3, 0, 1))
			out.HandL = pitch(40 * load + 20 * swipe) * ang(0, -55 * load + 70 * swipe, 0)
			out.HandR = pitch(40 * load + 20 * swipe) * ang(0, 55 * load - 70 * swipe, 0)
			out.Chest = pitch(-12 * load + 22 * swipe)
			out.Head = pitch(-10 * load + 10 * swipe)
			out.Body = CFrame.new(0, 0.9 * hop, -0.4 * swipe) * pitch(-8 * load + 8 * swipe)
			out.LegL, out.LegR = pitch(-20 * load + 15 * swipe), pitch(-20 * load + 15 * swipe)
		end
	elseif slot == "E" then
		-- the reach: the chest and right arm drive down the lane, the body lunges after them; each copy peeling off
		-- twitches the body a frame sideways (glitch)
		local load = ramp(t, W, R - 0.05)
		local reach = ramp(t, R - 0.06, R + 0.08) * settle
		local tw = glitch(t, C + 0.25, C + 0.75, 3)
		out.Chest = pitch(-10 * load + 32 * reach) * ang(0, 0, 4 * tw)
		out.HandR = pitch(-20 * load + 55 * reach) * ang(0, -6 * reach, 0)
		out.HandL = pitch(25 * load - 10 * reach) * ang(0, 0, -20 * reach)
		out.Head = pitch(-12 * load + 16 * reach) * ang(0, 8 * tw, 0)
		out.Jaw = pitch(12 * reach)
		out.Body = CFrame.new(0.35 * tw, 0.2 * load, 0.4 * load - 1.2 * reach) * pitch(-6 * load + 14 * reach)
		out.LegL, out.LegR = pitch(-22 * load + 30 * reach), pitch(-22 * load - 10 * reach)
	elseif slot == "F" then
		-- a crouch, three hop snaps (the blink's frames), then a full body spin that sweeps the tail from the last spot
		local crouch = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R))
		local hops = math.abs(math.sin((t - W) * math.pi * 3 / math.max(0.05, R - W))) * (1 - ramp(t, R, R + 0.02))
		local spin = smooth(ramp(t, C - 0.02, C + 0.24))
		out.Body = CFrame.new(0, -0.5 * crouch + 0.7 * hops, 0) * ang(-10 * crouch, 360 * spin * settle, 0)
		out.LegL, out.LegR = pitch(-35 * crouch + 20 * spin * settle), pitch(-35 * crouch + 20 * spin * settle)
		out.HandL, out.HandR = pitch(30 * crouch) * ang(0, 0, -30 * spin * settle), pitch(30 * crouch) * ang(0, 0, 30 * spin * settle)
		out.Chest = pitch(14 * crouch - 10 * spin * settle)
		out.Tail = ang(-20 * crouch, 70 * spin * settle, 0)
	elseif slot == "R" then
		-- it watches the nearest teammate (the head leads, the chest follows), shrugs, then crosses both arms through the fan
		local side = cast.mirrorSide or 1
		local watch = ramp(t, W, W + 0.15) * (1 - ramp(t, R - 0.12, R - 0.02))
		local shrug = spike(t, W + (R - W) * 0.55, 0.1, 0.16)
		local cross = ramp(t, R - 0.04, C + 0.1) * settle
		local load = ramp(t, R - 0.2, R - 0.04) * (1 - cross)
		out.Head = ang(-4 * watch, side * 40 * watch, 10 * shrug)
		out.Chest = ang(-6 * shrug, side * 14 * watch, 0) * CFrame.new(0, 0.25 * shrug, 0)
		out.HandL = pitch(30 * shrug + 45 * load + 25 * cross) * ang(0, -50 * load + 60 * cross, -30 * shrug)
		out.HandR = pitch(30 * shrug + 45 * load + 25 * cross) * ang(0, 50 * load - 60 * cross, 30 * shrug)
		out.Body = CFrame.new(0, 0.15 * shrug, -0.4 * cross) * ang(0, side * 8 * watch, 0)
		out.Jaw = pitch(8 * shrug)
	elseif slot == "Q" then
		-- the reach the bridge grows from (held through the wind-up), a twitch at the tear, frozen at the frozen frame,
		-- both arms slammed down at the strike, a recoil at the replay
		local reach = ramp(t, W, W + 0.25)
		local tw = glitch(t, R - 0.45, R - 0.2, 11)
		local slam = ramp(t, R - 0.03, C) * settle
		local replay = spike(t, C + 0.6, 0.05, 0.3)
		local held = reach * (1 - slam)
		out.Chest = pitch(26 * held + 20 * slam - 10 * replay) * ang(0, 0, 5 * tw)
		out.HandR = pitch(55 * held + 15 * slam) * ang(0, -4 * held, 0)
		out.HandL = pitch(20 * held + 50 * slam) * ang(0, 0, -25 * held)
		out.Head = pitch(-18 * held + 20 * slam) * ang(0, 10 * tw, 0)
		out.Jaw = pitch(14 * held * (0.5 + 0.5 * math.abs(tw)))
		out.Body = CFrame.new(0.3 * tw, 0.5 * held - 0.5 * slam + 0.3 * replay, -0.8 * held) * pitch(14 * held + 8 * slam)
		out.LegL, out.LegR = pitch(-25 * held + 20 * slam), pitch(10 * held - 15 * slam)
	end
	return out
end
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones of a plan rig with the same model-pivot basis PetController's setBone uses, so the deltas (model space)
-- compose onto whatever BodyPlanPose wrote this frame. Driven bones multiply; the rest are written absolutely and
-- reset when no cast poses them.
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
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {}, bones = bones }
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
	rig.socket = bones.CastOrigin or bones.Head
	rig.tail = { bones.TailBase, bones.TailArc, bones.TailTip }
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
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
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		local boneRig = boneRigFor(model, model:GetAttribute("SpeciesId") or KIT_ID)
		rigCache[model] = boneRig or false
		return boneRig
	end
	if not articulation or not art or not model.PrimaryPart then
		rigCache[model] = false
		return nil
	end
	local groups = {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		if motor and motor.Part1 == pivot then
			local pieces = {}
			local f = art:FindFirstChild(pivot.Name)
			for _, part in f and f:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces }
		end
	end
	local rig = { kind = "groups", groups = groups, root = model.PrimaryPart }
	rigCache[model] = rig
	return rig
end

local function orderedGroups(rig)
	if rig.ordered then
		return rig.ordered
	end
	local ordered, seen = {}, {}
	local function visit(g)
		if seen[g] then
			return
		end
		for _, other in rig.groups do
			if other.pivot == g.parentPivot then
				visit(other)
			end
		end
		seen[g] = true
		local own = { g.pivot }
		for _, part in g.pieces do
			table.insert(own, part)
		end
		g.own = own
		table.insert(ordered, g)
	end
	for _, name in GROUP_ORDER do
		if rig.groups[name] then
			visit(rig.groups[name])
		end
	end
	for _, g in rig.groups do
		visit(g)
	end
	rig.ordered = ordered
	for _, g in ordered do
		for _, other in ordered do
			if other.pivot == g.parentPivot then
				g.parent = other
			end
		end
	end
	return ordered
end

local scratchParts, scratchFrames = {}, {}
local function repose(model, deltas)
	local rig = rigFor(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		reposeBones(rig, deltas)
		return
	end
	-- Atlas fallback: channel deltas by group name, hierarchical, one BulkMoveTo.
	local byGroup = {}
	for channel, d in deltas do
		byGroup[GROUP_MAP[channel] or channel] = d
	end
	local ordered = orderedGroups(rig)
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = byGroup[g.name]
		local T = parentT
		if d then
			local pivot = g.pivot.Position
			local local_ = CFrame.new(pivot) * (rootRot * d * rootInv) * CFrame.new(-pivot)
			T = if parentT then parentT * local_ else local_
		end
		if T then
			transforms[g] = T
			for _, part in g.own do
				n += 1
				scratchParts[n] = part
				scratchFrames[n] = T * part.CFrame
			end
		end
	end
	if n == 0 then
		return
	end
	for i = #scratchParts, n + 1, -1 do
		scratchParts[i] = nil
		scratchFrames[i] = nil
	end
	Workspace:BulkMoveTo(scratchParts, scratchFrames, Enum.BulkMoveMode.FireCFrameChanged)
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

-- Hiding the pet while a beast form stands in for it: LocalTransparencyModifier on the client only, never a rig edit.
-- PetController writes its body's modifier every frame (arrival fade), so a hidden pet is hidden again each frame
-- after it (S04/S07 pattern), and restored once when no cast hides it.
local hiddenModels = setmetatable({}, { __mode = "k" }) -- model -> parts list
local function setModelHidden(model, hidden)
	local parts = hiddenModels[model]
	if hidden then
		if not parts then
			parts = {}
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			hiddenModels[model] = parts
		end
		for _, p in parts do
			p.LocalTransparencyModifier = 1
		end
	elseif parts then
		for _, p in parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		hiddenModels[model] = nil
	end
end

local function performPets()
	local started = os.clock()
	local owner = {}
	local hide = {}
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
				local t = clockOf(cast)
				if cast.hideFrom and t >= cast.hideFrom and t < (cast.hideTo or 0) then
					hide[model] = true
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local deltas = performPet(cast, clockOf(cast))
		if next(deltas) then
			any = true
			repose(model, deltas)
		end
	end
	for model in hide do
		setModelHidden(model, true)
		stats.hiddenFrames += 1
	end
	for model in hiddenModels do
		if not hide[model] then
			setModelHidden(model, false)
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The cast socket: the pet's CastOrigin bone or the avatar's hand.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local rig = rigFor(model)
			local bone = rig and rig.kind == "bones" and rig.socket
			if bone then
				return bone.TransformedWorldCFrame.Position
			end
			local att = model:FindFirstChild("CastOrigin", true)
			if att and att:IsA("Attachment") then
				return att.WorldPosition
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 1.5
			end
		end
	else
		if PetController and PetController.GetSocket then
			local ok, s = pcall(PetController.GetSocket, cast.userId, "Hand", cast.speciesId)
			if ok and s then
				if typeof(s) == "Vector3" then
					return s
				elseif typeof(s) == "CFrame" then
					return s.Position
				elseif typeof(s) == "Instance" then
					if s:IsA("Attachment") then
						return s.WorldPosition
					elseif s:IsA("BasePart") then
						return s.Position
					elseif s:IsA("Bone") then
						return s.TransformedWorldCFrame.Position
					end
				end
			end
		end
		local owner = Players:GetPlayerByUserId(cast.userId)
		local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
		if hand then
			return hand.Position
		end
	end
	return cast.casterFloor + UP * 2.5
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Beast forms
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- A form is a chain of rigid segments (own Parts) posed from the cast clock. Authored in studs at scale 1 in the form's
-- frame: origin on the floor under the body, facing -Z, +Y up, +X right. seg = { name, parent, joint = CFrame (in the
-- parent's joint frame; rest rotation included), centre = Vector3 (part centre from its own joint), size, shape,
-- role }. Roles colour the part: body jungle green studded brick, deep (belly and limbs), stripe rust, edge lime Neon
-- (lit edges), hot white-hot Neon (claws, horn, fangs, knuckles), tail rust and tail2 grey (the mongoose's own tail,
-- kept by every form), eye white-hot, horn ivory, mon/mon2 (the true mongoose's own grizzled grey and rust).
-- Each form's Model carries one Highlight with a dark moss outline (the brick world's dark outline shell, law 5).
local ROLE = {
	body = { ART.saturated, Enum.Material.Plastic, true },
	deep = { ART.deep, Enum.Material.Plastic, false },
	stripe = { ART.complement, Enum.Material.Plastic, false },
	edge = { ART.lime, Enum.Material.Neon, false },
	hot = { ART.core, Enum.Material.Neon, false },
	eye = { ART.core, Enum.Material.Neon, false },
	tail = { ART.complement, Enum.Material.Plastic, false },
	tail2 = { ART.grey, Enum.Material.Plastic, false },
	horn = { Color3.fromRGB(226, 196, 150), Enum.Material.SmoothPlastic, false },
	mon = { Color3.fromRGB(132, 124, 112), Enum.Material.Plastic, true },
	mon2 = { ART.complement, Enum.Material.Plastic, false },
}

local FORMS = {}

-- E06: no multi-part creature form (S20's gazelle construct). Creature copies are AbilityRigDouble copies of the pet's
-- own body (below); FORMS stays empty (Debug lists it).

-- Size in and out: 0 before `inAt`, outBack to 1 over `dur`, back down to 0 after `outAt`.
local function shiftScale(t, inAt, outAt, dur)
	if t < inAt then
		return 0
	end
	local up = outBack(lin(t, inAt, inAt + (dur or 0.12)))
	if outAt and t > outAt then
		up *= 1 - smooth(lin(t, outAt, outAt + (dur or 0.12)))
	end
	return math.max(0, up)
end
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function look(pos, facing)
	return CFrame.lookAt(pos, pos + unitFlat(facing))
end

-- Turn a flat direction by `deg` toward its right (FootprintTokens.Turn convention).
local function turnFlat(d, deg)
	local a = rad(deg)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

-- A pooled mesh in the species palette with the slate outline shell.
local function mesh(cast, name, color, material, size)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = true, outlineColor = ART.dark, size = size })
end

-- A pooled translucent haze (no outline): the deep palette haze behind a glowing water hero (law 5).
local function haze(cast, name, size)
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0.45, outline = false, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function partTimes(cast)
	local list = {}
	-- Studio (2 Dec): the payload's parts carry only `token`; each part's placed footprint is the kit footprint's
	-- `parts[index]` (MULTI) or the kit footprint itself (single shape), so attach it here.
	local kfp = cast.fp
	for _, p in cast.parts do
		if type(p.at) == "number" then
			if p.footprint == nil and type(kfp) == "table" then
				p.footprint = if kfp.kind == "multi" and kfp.parts then kfp.parts[p.index] else kfp
			end
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos` (CrescentThick/Thin sized chord x thickness x height).
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- The avatar caster's live floor point (its root). nil for pet casts or a missing root.
local function liveCasterFloor(cast)
	if cast.casterKind == "pet" then
		return nil
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return Vector3.new(root.Position.X, cast.floorY, root.Position.Z)
end

-- The caster's current floor point (pet: its model pivot; avatar: its root), or the acceptance floor.
local function casterNow(cast)
	local live = liveCasterFloor(cast)
	if live then
		return live
	end
	local model = cast.model
	if model and model.Parent then
		local ok, pivot = pcall(model.GetPivot, model)
		if ok then
			return Vector3.new(pivot.Position.X, cast.floorY, pivot.Position.Z)
		end
	end
	return cast.casterFloor
end

-- ── E06 helpers (after the keep parts: they use hide, look and partTimes) ─────────────────────────────────────
local function vec(v)
	if typeof(v) == "Vector3" then
		return v
	end
	if type(v) == "table" then
		return Vector3.new(v[1] or v.X or v.x or 0, v[2] or v.Y or v.y or 0, v[3] or v.Z or v.z or 0)
	end
	return nil
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- A pool mesh line from a to b (BeamCylinder: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Camera guard (checklist 2): a copy or trace that comes near the follow camera fades to 0.15 instead of enclosing it
-- (orbiting and strafing casts swing the camera round the copies).
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.15 + 0.85 * math.clamp((d - r) / 6, 0, 1)
end

-- ── Glow bars: Neon BeamCylinders (no outline shell: a deep crimson under-stroke is the haze behind energy, law 5) ─────
local function bar(cast, color, material, width)
	return acquire(cast, "BeamCylinder", { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = false,
		size = Vector3.new(width or 0.8, 1, width or 0.8) })
end

local function putBar(h, a, b, width, alpha)
	if not h or h.released then
		return
	end
	if alpha <= 0.01 or (b - a).Magnitude < 0.05 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(width, (b - a).Magnitude, width))
	h:PivotTo(lineCF(a, b))
	h:SetTransparency(1 - alpha * camClear((a + b) * 0.5, (b - a).Magnitude * 0.5))
end

-- ── The arm outline (M1 and R): the outline of a macaque's forearm and open palm, drawn as Neon strokes ─────────────
-- Points in the arm's plane: x across (palm width), y up from the elbow; total height 1.5 units. A thumb, four fingers
-- and the forearm's two sides. Reduced keeps the silhouette with fewer strokes (the tips joined directly).
local ARM_FULL = {
	{ -0.20, 0.00 }, { -0.22, 0.45 }, { -0.32, 0.85 }, { -0.52, 1.07 }, { -0.27, 1.00 }, { -0.25, 1.45 }, { -0.13, 1.13 },
	{ -0.03, 1.50 }, { 0.07, 1.13 }, { 0.17, 1.43 }, { 0.25, 1.11 }, { 0.36, 1.29 }, { 0.33, 0.87 }, { 0.22, 0.45 }, { 0.19, 0.00 },
}
local ARM_LITE = {
	{ -0.20, 0.00 }, { -0.22, 0.45 }, { -0.52, 1.07 }, { -0.25, 1.45 }, { -0.03, 1.50 }, { 0.17, 1.43 }, { 0.36, 1.29 }, { 0.22, 0.45 }, { 0.19, 0.00 },
}
local TIP_Y = 1.25 -- strokes reaching above this are the finger strokes: hot scarlet, the leading edge of the swipe

-- An arm outline: strokes (Neon scarlet, hot scarlet fingers) over a wider deep crimson under-stroke at Full.
-- Rework 11 Dec: `core` adds a lit ember line inside every stroke (camera side), so the outline reads lit, not as a flat
-- dull-red cutout; the deep under-stroke stays the dark.
local function armOutline(cast, lite, under, color, core)
	local pts = if lite then ARM_LITE else ARM_FULL
	local arm = { pts = pts, segs = {}, under = {}, core = {} }
	for i = 1, #pts - 1 do
		local hotSeg = pts[i][2] > TIP_Y or pts[i + 1][2] > TIP_Y
		arm.segs[i] = bar(cast, if hotSeg then ART.hot else (color or ART.saturated), Enum.Material.Neon, 1.0)
		if under then
			arm.under[i] = bar(cast, ART.deep, Enum.Material.SmoothPlastic, 1.7)
		end
		if core then
			arm.core[i] = bar(cast, ART.ember, Enum.Material.Neon, 0.45)
		end
	end
	return arm
end

-- Pose an arm outline: elbow at `base`, plane spanned by `across` and `up` (unit vectors), `height` studs tall.
local function placeArm(arm, base, across, up, height, alpha, width)
	local u = height / 1.5
	local w = (width or 1.0) * math.max(0.8, height / 10)
	local pts = arm.pts
	for i, h in arm.segs do
		local a = base + across * (pts[i][1] * u) + up * (pts[i][2] * u)
		local b = base + across * (pts[i + 1][1] * u) + up * (pts[i + 1][2] * u)
		putBar(h, a, b, w, alpha)
		local back = Vector3.zero
		local cam = workspace.CurrentCamera
		if cam then
			back = (((a + b) * 0.5) - cam.CFrame.Position).Unit * 0.6
		end
		local g = arm.under[i]
		if g then
			-- the under-stroke sits just behind the stroke (away from the camera) so the haze frames it
			putBar(g, a + back, b + back, w * 2.1, alpha * 0.62)
		end
		local c = arm.core[i]
		if c then
			-- the lit ember core sits just in front of the stroke (camera side)
			putBar(c, a - back, b - back, w * 0.75, alpha)
		end
	end
end

local function hideArm(arm)
	for _, h in arm.segs do
		hide(h)
	end
	for _, h in arm.under do
		hide(h)
	end
	for _, h in arm.core do
		hide(h)
	end
end

-- ── Rig doubles: scarlet copies of a creature's own body (AbilityRigDouble) ─────────────────────────────────────────
-- The owner's E06 pet: the casting pet, else the companion of the cast's species, else any companion the owner has.
local function ownerPet(cast)
	if cast.casterKind == "pet" and cast.model and cast.model.Parent then
		return cast.model
	end
	local model = companion(cast.userId, cast.speciesId)
	if model then
		return model
	end
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if companions then
		for _, m in companions:GetChildren() do
			if m:IsA("Model") and m:GetAttribute("OwnerUserId") == cast.userId then
				return m
			end
		end
	end
	return nil
end

-- Strip a snapshot's surface art and tint it (every copy inherits it; G07 S06 pattern). Neon reads as light, so the
-- echo body is SmoothPlastic scarlet; its outline is the group's crimson-black Highlight.
local function isAura(p)
	-- PetAura decoration riding the companion (Aura%02d_*): never part of an echo (full1: an aura boulder on the E copies
	-- stood outside the lane and failed the drawn edge)
	local q = p
	while q and q ~= workspace do
		if string.match(q.Name, "^Aura%d%d_") then
			return true
		end
		q = q.Parent
	end
	return false
end

local function tintSnapshot(d, color, material)
	for _, e in d.parts do
		local p = e.part
		if isAura(p) then
			e.alpha = 1
			p.Transparency = 1
			continue
		end
		for _, ch in p:GetChildren() do
			if ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture") then
				ch:Destroy()
			end
		end
		if p:IsA("MeshPart") then
			pcall(function()
				p.TextureID = ""
			end)
		end
		p.Material = material or Enum.Material.SmoothPlastic
		p.Color = color
		p.Reflectance = 0
	end
end

-- A frozen, tinted snapshot of `model` (cached per cast and key). Only mesh bodies: a block body would count as plain
-- primitives at the gate, so it returns nil and the move keeps its traces.
local function snapshotOf(cast, model, key, color, material)
	cast.snaps = cast.snaps or {}
	local k = key or "pet"
	if cast.snaps[k] ~= nil then
		return cast.snaps[k] or nil
	end
	cast.snaps[k] = false
	if not Rig or not model then
		stats.doubleMisses += 1
		return nil
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "CindermimicEcho" })
	if not ok or not snap or snap.kind ~= "mesh" then
		if ok and snap then
			pcall(Rig.Destroy, snap)
		end
		stats.doubleMisses += 1
		return nil
	end
	tintSnapshot(snap, color or ART.saturated, material)
	cast.snaps[k] = snap
	return snap
end

-- The cast's echo group: one Model under the species folder with one crimson-black outline Highlight (12 per cast).
local function echoGroup(cast, name, outline)
	cast.groups = cast.groups or {}
	local g = cast.groups[name]
	if g and g.Parent then
		return g
	end
	g = Instance.new("Model")
	g.Name = name
	g.Parent = getFolder()
	if outline ~= false then
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = outline or ART.dark
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Adornee = g
		hl.Parent = g
	end
	cast.groups[name] = g
	table.insert(cast.models, g)
	return g
end

-- One copy from a snapshot, parked, in the cast's group `group`. Returns a record or nil.
local function newDouble(cast, snap, group, color, outline)
	if not snap then
		return nil
	end
	local ok, d = pcall(Rig.Copy, snap, { parent = echoGroup(cast, group or "Echoes", outline) })
	if not ok or not d then
		return nil
	end
	if color then
		for _, e in d.parts do
			e.part.Color = color
		end
	end
	d.model:PivotTo(PARK)
	stats.doubles += 1
	local rec = { d = d, parked = true, k = nil }
	cast.doubles = cast.doubles or {}
	table.insert(cast.doubles, rec)
	return rec
end

-- Place a copy: foot centre at `frame` (-Z forward), `height` studs tall, opacity `alpha`. Each visible part takes the
-- law 11 per-part factor (enemy warnings win) and the camera guard. The scale only changes when it moves by over 2%, so
-- a held copy is not rescaled every frame.
local function placeDouble(cast, rec, frame, height, alpha)
	if not rec then
		return
	end
	if rec.core then
		-- the lit core (Rework 11 Dec): a Neon ember copy 0.78 of the size, centred in the dark body and drawn a little
		-- toward the camera, so the dark body shows as a rim round a lit inner figure
		local kc = rec.coreScale or 0.78
		local cf = frame
		if alpha > 0.01 then
			local cam = workspace.CurrentCamera
			local toCam = Vector3.zero
			if cam then
				local v = cam.CFrame.Position - frame.Position
				if v.Magnitude > 0.1 then
					toCam = v.Unit
				end
			end
			cf = frame + frame.UpVector * (height * (1 - kc) * 0.5) + toCam * math.min(2.5, height * 0.09)
		end
		placeDouble(cast, rec.core, cf, height * kc, alpha)
	end
	local d = rec.d
	if alpha <= 0.01 then
		if not rec.parked then
			d.model:PivotTo(PARK)
			rec.parked = true
		end
		return
	end
	local k = height / math.max(0.1, d.height)
	if rec.k == nil or math.abs(k - rec.k) > 0.02 * rec.k then
		rec.k = k
	end
	local ok = pcall(Rig.Place, d, frame, rec.k)
	if not ok then
		return
	end
	rec.parked = false
	local guard = camClear(frame.Position + frame.UpVector * (height * 0.5), height * 0.6)
	for _, e in d.parts do
		local p = e.part
		local f = partFactor(p, cast.floorY or frame.Position.Y)
		p.Transparency = 1 - (1 - e.alpha) * alpha * guard * f
	end
end

-- An echo copy with a lit core (Rework 11 Dec): the dark body from `snap` in `group` (outline `outline`, glitch white
-- for the hero copies) and a Neon ember core from `coreSnap` in its own group without an outline.
local function newEcho(cast, snap, coreSnap, group, outline)
	local rec = newDouble(cast, snap, group, nil, outline)
	if rec and coreSnap then
		rec.core = newDouble(cast, coreSnap, (group or "Echoes") .. "Core", nil, false)
	end
	return rec
end

-- The core snapshot of a body (Neon ember), cached per cast like the body's.
local function coreOf(cast, model, key)
	return snapshotOf(cast, model, (key or "pet") .. "Core", ART.ember, Enum.Material.Neon)
end

-- Recolour a copy (and its core) for the crimson replay.
local function recolour(rec, body, core)
	if not rec then
		return
	end
	for _, e in rec.d.parts do
		e.part.Color = body
	end
	if rec.core and core then
		for _, e in rec.core.d.parts do
			e.part.Color = core
		end
	end
end

local function freeDoubles(cast)
	for _, rec in cast.doubles or {} do
		pcall(Rig.Destroy, rec.d)
	end
	cast.doubles = nil
	for _, snap in cast.snaps or {} do
		if snap then
			pcall(Rig.Destroy, snap)
		end
	end
	cast.snaps = nil
end

-- ── Echo data from the hook (init's shadow op) ─────────────────────────────────────────────────────────────────────
-- The echo's spot and its parts: { point, delay, parts = { { index, source, at, endsAt, footprint } } } with each copy's
-- time taken from the payload's parts (or the source part's time + delay).
local function echoOf(cast)
	if cast.echoInfo ~= nil then
		return cast.echoInfo or nil
	end
	cast.echoInfo = false
	local sh = cast.shadow
	if type(sh) ~= "table" then
		return nil
	end
	local delay = tonumber(sh.delay) or 0.5
	local byIndex = {}
	for _, p in cast.parts do
		if type(p.index) == "number" then
			byIndex[p.index] = p
		end
	end
	local list = {}
	for _, e in sh.parts or {} do
		local own = byIndex[e.index]
		local src = byIndex[e.source]
		local at0 = (own and own.at) or (src and src.at and src.at + delay) or (cast.k.contactAt + delay)
		table.insert(list, { index = e.index, source = e.source, at = at0, endsAt = (own and own.endsAt) or at0 + 0.1,
			footprint = e.footprint })
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	local info = { point = vec(sh.point), delay = delay, parts = list }
	if info.point then
		info.point = Vector3.new(info.point.X, cast.floorY, info.point.Z)
	end
	cast.echoInfo = info
	return info
end

-- The cast's own damaging parts (the echo's copies left out), in time order.
local function mainParts(cast)
	local skip = {}
	local sh = cast.shadow
	for _, e in (type(sh) == "table" and sh.parts) or {} do
		skip[e.index] = true
	end
	local out = {}
	for _, p in partTimes(cast) do
		if not skip[p.index] then
			table.insert(out, p)
		end
	end
	return out
end

-- A broken-frame flicker: 1 most of the time, dropping to 0.25 for single 1/30 s frames (seeded per copy).
local function flicker(t, seed, rate)
	local f = math.floor(t * 30)
	return if ((f * 131 + seed * 977) % 100) < (rate or 12) then 0.25 else 1
end

-- ── E06 shared pieces ───────────────────────────────────────────────────────────────────────────────
local function hash(n)
	return ((n * 7919 + 104729) % 1009) / 1009
end

local function camRight(fallback)
	local cam = workspace.CurrentCamera
	if cam then
		local r = flat(cam.CFrame.RightVector)
		if r.Magnitude > 0.1 then
			return r.Unit
		end
	end
	return fallback
end

-- Niagara beats: the species sheet with a shared stand-in drawn alongside until it exists.
local function strikeBurst(cast, pos, size, emissive)
	return speciesBurst(cast, "ScarletStrike", { at = pos, size = size, color = { emissive = emissive or ART.saturated, dark = ART.dark } },
		{ "Impact", "ImpactFlash" })
end

local function tearBurst(cast, pos, size)
	return speciesBurst(cast, "GlitchTear", { at = pos, size = size, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
end

local function smearLoop(cast, where, size, loopFor, emissive)
	return speciesBurst(cast, "EchoSmear", { at = where, size = size, loopFor = math.max(0.2, loopFor),
		color = { emissive = emissive or ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
end

local function ringBurst(cast, pos, size, emissive)
	-- floor art in palette darks (checklist 8; full1: the F ring read as a saturated red floor disc)
	burst(cast, "Impact", "ShockRingGround", { at = pos, size = size, color = { emissive = emissive or ART.dark, dark = ART.dark } })
end

-- Crescent fronts (CrescentThick/Thin: chord on X, pivot at the curvature centre, the leading edge 0.7 chord ahead).
local function crescent(cast, name, color, material)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = false,
		size = Vector3.new(1, 0.1, 0.44) })
end

local function putCrescent(h, cf, chord, thick, alpha)
	if not h or h.released then
		return
	end
	if alpha <= 0.01 or chord < 0.3 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(chord, thick, chord * 0.4358))
	h:PivotTo(cf)
	h:SetTransparency(1 - alpha * camClear(cf.Position, 2))
end

-- A swipe front: scarlet crescent body, white-hot leading edge, deep crimson haze behind (three values, law 5).
local function newFront(cast, color)
	return {
		body = crescent(cast, "CrescentThick", color or ART.saturated),
		edge = crescent(cast, "CrescentThin", ART.core),
		haze = crescent(cast, "CrescentThick", ART.dark, Enum.Material.SmoothPlastic),
	}
end

-- Pose a front whose leading edge stands `reach` studs from `pivot` along `facing` (flat, or upright with `upright`).
local function putFront(front, pivot, facing, reach, alpha, opts)
	local o = opts or {}
	local chord = math.min(reach / 0.7, o.maxChord or 1e9)
	local base = if o.upright then archFrame(pivot, facing) else look(pivot, facing) * CFrame.Angles(0, 0, rad(o.roll or 0))
	local back = if o.upright then -unitFlat(facing) else -base.LookVector
	putCrescent(front.body, base, chord, o.thick or 1.4, alpha)
	putCrescent(front.edge, base + (-back) * 0.5, chord * 1.02, (o.thick or 1.4) * 0.45, alpha)
	putCrescent(front.haze, base + back * 1.2, chord * 1.1, (o.thick or 1.4) * 2.2, alpha * 0.55)
end

local function hideFront(front)
	hide(front.body)
	hide(front.edge)
	hide(front.haze)
end

-- Scan-line tears: thin glitch-white Neon bars lying across the view (camera right), each alive for single frames.
local function scanBars(cast, n)
	local list = {}
	for i = 1, n do
		list[i] = bar(cast, ART.tear, Enum.Material.Neon, 0.4)
	end
	return list
end

local function putScan(h, centre, across, length, width, alpha)
	putBar(h, centre - across * (length * 0.5), centre + across * (length * 0.5), width, alpha)
end

-- The scan bar sweep over a copy (Rework 11 Dec): a thin glitch-white Neon bar rising through the copy, in front of it,
-- every ~0.45 s (seeded), across the view. `frame` is the copy's foot frame (its UpVector the copy's up).
local function sweepBar(cast)
	return bar(cast, ART.tear, Enum.Material.Neon, 0.3)
end

local function putSweep(h, frame, height, t, seed, alpha)
	if not h then
		return
	end
	if alpha <= 0.01 or not frame then
		hide(h)
		return
	end
	local toCam = Vector3.zero
	local cam = workspace.CurrentCamera
	if cam then
		local v = cam.CFrame.Position - frame.Position
		if v.Magnitude > 0.1 then
			toCam = v.Unit
		end
	end
	local u = (t * 2.2 + seed * 0.37) % 1
	local c = frame.Position + frame.UpVector * (height * (0.1 + 0.8 * u)) + toCam * (height * 0.2)
	putScan(h, c, camRight(Vector3.xAxis), height * 0.55, math.max(0.3, height * 0.016), alpha)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- ── M1 Palm trace: four swipes; each leaves a scarlet arm outline 10 tall that repeats the swipe from the echo ──────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local main = mainParts(cast)[1] or { at = C, endsAt = C + 0.12 }
	local s0, s1 = main.at - 0.05, math.max(main.endsAt or 0, main.at + 0.12)
	local ec = echoOf(cast)
	local eAt = (ec and ec.parts[1] and ec.parts[1].at) or (main.at + 0.5)
	local S = (ec and ec.point) or (o - rgt * 7 + dir * 2)
	local fp = cast.fp or {}
	local radius = fp.radius or 24
	local laneLen = fp.length or 45
	local laneW = fp.width or 14.4
	local dE = unitFlat((o + dir * (if beat == 2 then laneLen * 0.5 else radius * 0.5)) - S)

	if beat == 4 then
		-- The finisher (CLONES): the four lingering arm outlines stand round the fan in the wind-up (frozen, flickering) and
		-- all swipe in at once, palms converging on the fan's middle, 14 tall; a wide crescent front crosses the fan. The
		-- echo: a scarlet copy of the macaque lunges in from the echo's spot half a second later behind a crimson front.
		local H = 16
		local ANG = { -50, -17, 17, 50 }
		local arms = {}
		for j = 1, 4 do
			arms[j] = { arm = armOutline(cast, true, not reduced, if reduced then ART.ember else nil, not reduced), a = ANG[j], at = W + 0.03 * j }
		end
		element(cast, function(t)
			local fade = 1 - lin(t, E - 0.3, E - 0.05)
			local u = smooth(lin(t, s0, s1))
			for j, a in arms do
				if t < a.at or fade <= 0 then
					hideArm(a.arm)
				else
					local d = turnFlat(dir, a.a)
					local lean = rad(-8 + 40 * u)
					local up = (UP * math.cos(lean) - d * math.sin(lean)).Unit
					local base = o + d * (16 - 8 * u) + UP * 0.6
					local alpha = (if t < s0 then 0.85 * flicker(t, j, 14) else 1) * fade
					placeArm(a.arm, base, right(d), up, H * shiftScale(t, a.at, nil, 0.1), alpha)
				end
			end
			return t < E
		end)
		local front = newFront(cast)
		local efront = newFront(cast, ART.deep)
		element(cast, function(t)
			local u = smooth(lin(t, s0, s1 + 0.06))
			local a = (if t >= s0 then 1 else 0) * (1 - lin(t, s1 + 0.08, s1 + 0.3))
			putFront(front, o + UP * 3.5, dir, 4 + (radius * 0.9 - 4) * u, a, { maxChord = radius * 1.35, thick = 1.8 })
			local ue = smooth(lin(t, eAt - 0.05, eAt + 0.15))
			local ae = (if t >= eAt - 0.05 then 1 else 0) * (1 - lin(t, eAt + 0.15, eAt + 0.32))
			putFront(efront, o + UP * 3.5, dir, 4 + (radius * 0.85 - 4) * ue, ae, { maxChord = radius * 1.3, thick = 1.5 })
			return t < E
		end)
		local snap = snapshotOf(cast, ownerPet(cast), "pet", ART.deep)
		local echoD = newEcho(cast, snap, coreOf(cast, ownerPet(cast), "pet"), "PalmTrace", ART.tear)
		local sweepD = sweepBar(cast)
		element(cast, function(t)
			if not echoD then
				return false
			end
			if t < eAt - 0.25 or t > eAt + 0.4 then
				placeDouble(cast, echoD, CFrame.new(), 9, 0)
				hide(sweepD)
				return t < E
			end
			local lunge = smooth(lin(t, eAt - 0.06, eAt + 0.08))
			local p = S:Lerp(o + dE * 4, lunge * 0.6)
			local alpha = flicker(t, 41, 18) * (1 - lin(t, eAt + 0.2, eAt + 0.4))
			local cf = look(p, dE) * CFrame.Angles(-rad(30 * lunge), 0, 0)
			placeDouble(cast, echoD, cf, 9, alpha)
			putSweep(sweepD, cf, 9, t, 41, alpha)
			return t < E
		end)
		at(cast, main.at, function()
			strikeBurst(cast, o + dir * (radius * 0.45) + UP * 4, 26)
			ringBurst(cast, o + dir * 4, radius * 1.4)
		end)
		at(cast, eAt - 0.22, function()
			tearBurst(cast, S + UP * 4.5, 12)
		end)
		at(cast, eAt, function()
			strikeBurst(cast, o + dir * (radius * 0.4) + UP * 3, 20, ART.deep)
		end)
		return
	end

	-- Beats 1-3: the arm outline (10 tall) traces the palm through the swipe, holds frozen (a broken frame, flickering)
	-- and then skips to the echo's spot and repeats the swipe there in crimson, aimed at the original's middle.
	-- Rework 11 Dec: 13 tall with a lit ember core in every stroke; the echo's repeat is as tall as the swipe and has its
	-- own lit core, and its trace is as wide as the original's (M1 cover was 0.08)
	local H = 15
	local sgn = if beat == 3 then -1 else 1
	local arm = armOutline(cast, reduced, not reduced, if reduced then ART.ember else nil, not reduced)
	local echoArm = armOutline(cast, true, false, ART.deep, not reduced)
	-- `src, k`: during the wind-up the elbow rides the posed hand socket (3D) and travels out to its stance (k 1 -> 0)
	local function swingFan(target, base0, d0, a, h, alpha, src, k)
		local d = turnFlat(d0, a)
		local b = base0 + d * 9 + UP * 0.6
		if src and k and k > 0 then
			b = b:Lerp(src, k)
		end
		placeArm(target, b, right(d), (UP * 0.94 + d * 0.34).Unit, h, alpha, 1.5)
	end
	local function swingChop(target, base0, d0, theta, h, alpha, src, k)
		local up = (UP * math.cos(rad(theta)) + d0 * math.sin(rad(theta))).Unit
		local b = base0 + d0 * 5 + UP * 0.6
		if src and k and k > 0 then
			b = b:Lerp(src, k)
		end
		placeArm(target, b, right(d0), up, h, alpha, 1.5)
	end
	element(cast, function(t)
		local fade = 1 - lin(t, eAt - 0.1, eAt - 0.06)
		if t < W or fade <= 0 then
			hideArm(arm)
		else
			local grow = H * shiftScale(t, W, nil, 0.14)
			local u = smooth(lin(t, s0, s1))
			local alpha = if t > s1 + 0.04 then 0.85 * flicker(t, beat, 16) else 1
			-- the outline opens from the casting hand (the avatar's hand or the pet's socket) and reaches its stance by
			-- the release, so the swipe is carried from the limb (motion rule)
			local src, k = nil, 0
			if t < s0 + 0.06 then
				src = socketOf(cast)
				k = 1 - smooth(lin(t, W + 0.04, s0 + 0.06))
			end
			if beat == 2 then
				swingChop(arm, o, dir, -15 + 95 * u, grow, alpha * fade, src, k)
			else
				swingFan(arm, o, dir, sgn * (55 - 110 * u), grow, alpha * fade, src, k)
			end
		end
		-- the echo's repeat
		if t < eAt - 0.08 or t > eAt + 0.34 then
			hideArm(echoArm)
		else
			local u = smooth(lin(t, eAt - 0.04, eAt + 0.12))
			local alpha = flicker(t, beat + 7, 14) * (1 - lin(t, eAt + 0.16, eAt + 0.34))
			if beat == 2 then
				swingChop(echoArm, S, dE, -15 + 95 * u, H, alpha)
			else
				swingFan(echoArm, S, dE, sgn * (55 - 110 * u), H, alpha)
			end
		end
		return t < E
	end)
	-- The palm's trace: a scarlet crescent front with a white-hot edge (beat 2: an upright arch running down the lane).
	local front = newFront(cast)
	local efront = newFront(cast, ART.deep)
	element(cast, function(t)
		local u = smooth(lin(t, s0, s1 + 0.06))
		local a = (if t >= s0 then 1 else 0) * (1 - lin(t, s1 + 0.06, s1 + 0.26))
		local ue = smooth(lin(t, eAt - 0.04, eAt + 0.16))
		local ae = (if t >= eAt - 0.04 then 1 else 0) * (1 - lin(t, eAt + 0.16, eAt + 0.34))
		if beat == 2 then
			local chord = math.min(13.8, laneW * 0.95)
			putFront(front, o + dir * (5 + (laneLen * 0.85 - 5) * u), dir, chord * 0.7, a, { upright = true, thick = 1.6 })
			putFront(efront, S + dE * (5 + (laneLen * 0.8 - 5) * ue), dE, chord * 0.7 * 0.9, ae, { upright = true, thick = 1.3 })
		else
			putFront(front, o + UP * 4, dir, 4 + (radius * 0.9 - 4) * u, a, { maxChord = radius * 1.4, roll = sgn * 12, thick = 2.6 })
			putFront(efront, S + UP * 4, dE, 4 + (radius * 0.95 - 4) * ue, ae, { maxChord = radius * 1.55, roll = sgn * 12, thick = 2.4 })
		end
		return t < E
	end)
	at(cast, main.at, function()
		local hit = if beat == 2 then o + dir * (laneLen * 0.45) + UP * 3 else o + dir * (radius * 0.5) + UP * 4
		strikeBurst(cast, hit, 16)
	end)
	at(cast, eAt - 0.08, function()
		tearBurst(cast, S + UP * 5, 10)
	end)
	at(cast, eAt + 0.06, function()
		local hit = if beat == 2 then S + dE * (laneLen * 0.45) + UP * 3 else S + dE * (radius * 0.45) + UP * 4
		strikeBurst(cast, hit, 13, ART.deep)
	end)
end

-- ── E Glitch Echo: a lunging copy down the lane; three bigger copies peel off it and strike further along ──────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local parts = mainParts(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.3, footprint = cast.fp }
	local lfp = (type(p1.footprint) == "table" and p1.footprint) or {}
	local laneO = vec(lfp.origin) or o
	laneO = Vector3.new(laneO.X, cast.floorY, laneO.Z)
	local laneDir = (lfp.direction and unitFlat(vec(lfp.direction))) or dir
	local laneLen = lfp.length or 85.5
	local laneW = lfp.width or 23.4
	local sw0 = p1.at
	local sw1 = math.max(p1.endsAt or 0, p1.at + 0.3)
	local ec = echoOf(cast)
	local delay = (ec and ec.delay) or 0.5
	-- Rework 11 Dec: every copy is a dark crimson body with a lit ember core, a glitch-white outline and a scan bar sweep
	local snap = snapshotOf(cast, ownerPet(cast), "pet", ART.deep)
	local coreSnap = coreOf(cast, ownerPet(cast), "pet")
	local REACH_H = 20
	local function reachPos(t)
		local u = lin(t, sw0, sw1)
		return laneO + laneDir * (4 + (laneLen - 8) * u)
	end
	-- The reacher: grows out of the caster through the wind-up, then lunges the whole lane low and reaching.
	local reacher = newEcho(cast, snap, coreSnap, "GlitchEcho", ART.tear)
	element(cast, function(t)
		if not reacher then
			return false
		end
		if t < W + 0.1 or t > sw1 + 0.55 then
			placeDouble(cast, reacher, CFrame.new(), REACH_H, 0)
			return t < E
		end
		local p, pitchDeg, h, alpha
		if t < sw0 then
			local u = smooth(lin(t, W + 0.1, R))
			local src = socketOf(cast)
			p = Vector3.new(src.X, cast.floorY, src.Z):Lerp(o + laneDir * 4, u)
			pitchDeg = 55 * u
			h = 4 + (REACH_H - 4) * u
			alpha = flicker(t, 5, 20)
		elseif t <= sw1 then
			p = reachPos(t)
			pitchDeg = 62
			h = REACH_H
			alpha = 1
		else
			p = reachPos(sw1)
			pitchDeg = 62 + 18 * smooth(lin(t, sw1, sw1 + 0.12))
			h = REACH_H
			alpha = flicker(t, 6, 18) * (1 - lin(t, sw1 + 0.3, sw1 + 0.55))
		end
		placeDouble(cast, reacher, look(p, laneDir) * CFrame.Angles(-rad(pitchDeg), 0, 0), h, alpha)
		return t < E
	end)
	-- Afterimage frames: the lunge leaves a frozen copy every sixth of the lane (broken video frames), fading fast.
	local frames = {}
	for i = 1, (if reduced then 2 else 4) do
		frames[i] = { rec = newDouble(cast, snap, "GlitchEcho", ART.dark), at = sw0 + (sw1 - sw0) * (i / ((if reduced then 2 else 4) + 1)) }
	end
	element(cast, function(t)
		for i, f in frames do
			local alpha = (if t >= f.at then 0.7 else 0) * (1 - lin(t, f.at + 0.08, f.at + 0.3)) * flicker(t, 30 + i, 22)
			placeDouble(cast, f.rec, look(reachPos(f.at), laneDir) * CFrame.Angles(-rad(62), 0, 0), REACH_H, alpha)
		end
		return t < E
	end)
	-- The lane front: a flat crescent riding with the reacher, as wide as the lane (law 10: the first damaging frame).
	local front = newFront(cast)
	element(cast, function(t)
		local a = (if t >= sw0 - 0.02 then 1 else 0) * (1 - lin(t, sw1, sw1 + 0.18))
		local head = reachPos(math.min(t, sw1))
		local chord = laneW * 0.98
		putFront(front, head - laneDir * (chord * 0.7 - 3) + UP * 1.2, laneDir, chord * 0.7, a, { thick = 1.6 })
		return t < E
	end)
	-- The three copies: each peels off the reacher a block to the side, skips toward its disc in three broken frames,
	-- slams down (its part), holds bowed, then replays the strike in crimson when the echo repeats it.
	-- Rework 11 Dec (lead): the copies strike 28-55 ahead (kit discs 28/41/54), full height, standing just off their discs
	local SPEC = { { h = 28, fwd = 28, side = 8 }, { h = 34, fwd = 41, side = -8 }, { h = 40, fwd = 54, side = 8 } }
	local copies = {}
	for i = 1, 3 do
		local p = parts[i + 1]
		local fp2 = p and type(p.footprint) == "table" and p.footprint
		local centre = (fp2 and vec(fp2.origin)) or (o + dir * SPEC[i].fwd + rgt * SPEC[i].side)
		centre = Vector3.new(centre.X, cast.floorY, centre.Z)
		local hitAt = (p and p.at) or (C + 0.15 * (i + 1))
		local peel = math.max(sw0, hitAt - 0.24)
		local K0 = reachPos(peel) + rgt * (8 * (if SPEC[i].side > 0 then 1 else -1))
		local sgn = if SPEC[i].side > 0 then 1 else -1
		local stance = centre + rgt * (sgn * (5 + 2 * i)) - laneDir * 2
		copies[i] = {
			centre = centre, at = hitAt, h = SPEC[i].h, peel = peel, K0 = K0, stance = stance,
			inward = unitFlat(centre - stance),
			K2 = stance + UP * (SPEC[i].h * 0.18),
			rec = newEcho(cast, snap, coreSnap, "GlitchEchoCopies", ART.tear), -- glitch-white tear edge (outline only)
			ghost = if reduced then nil else newDouble(cast, coreSnap, "GlitchEchoGhost", ART.saturated, false),
			sweep = sweepBar(cast),
			replay = hitAt + delay, seed = i * 17, recoloured = false,
		}
	end
	local function copyFrame(c, t)
		-- (frame, alpha) of a copy at t
		if t < c.peel then
			return nil, 0
		end
		local slamAt, replayAt = c.at, c.replay
		local down = look(c.stance, c.inward) * CFrame.Angles(-rad(40), 0, 0) -- strikes in across its disc
		if t < slamAt - 0.06 then
			-- skips toward its disc in three broken frames (stepped, never smooth)
			local step = math.floor(clamp(lin(t, c.peel, slamAt - 0.06) * 3, 0, 2.999))
			local p = if step == 0 then c.K0 elseif step == 1 then c.K0:Lerp(c.K2, 0.5) + UP * (c.h * 0.12) else c.K2
			return look(p, c.inward) * CFrame.Angles(-rad(18), 0, 0), flicker(t, c.seed, 10)
		elseif t < slamAt then
			local u = lin(t, slamAt - 0.06, slamAt)
			return (look(c.K2, c.inward) * CFrame.Angles(-rad(18), 0, 0)):Lerp(down, u * u), 1
		elseif t < replayAt - 0.12 then
			return down, 0.92 * flicker(t, c.seed + 3, 8)
		elseif t < replayAt - 0.06 then
			return look(c.K2, c.inward) * CFrame.Angles(-rad(18), 0, 0), 1 -- the skip back: one frame up
		elseif t < replayAt then
			local u = lin(t, replayAt - 0.06, replayAt)
			return (look(c.K2, c.inward) * CFrame.Angles(-rad(18), 0, 0)):Lerp(down, u * u), 1
		end
		return down, flicker(t, c.seed + 5, 12) * (1 - lin(t, replayAt + 0.2, E - 0.1))
	end
	element(cast, function(t)
		for _, c in copies do
			if c.rec then
				if not c.recoloured and t >= c.replay - 0.12 then
					c.recoloured = true
					recolour(c.rec, ART.dark, ART.saturated) -- the crimson replay
				end
				local cf, alpha = copyFrame(c, t)
				if cf then
					placeDouble(cast, c.rec, cf, c.h, alpha)
				else
					placeDouble(cast, c.rec, CFrame.new(), c.h, 0)
				end
				putSweep(c.sweep, cf, c.h, t, c.seed, if cf then alpha else 0)
				-- the broken-frame ghost: a scarlet Neon copy a block off, for two frames at the peel and at the skip back
				if c.ghost then
					local on = (t >= c.peel and t < c.peel + 0.07) or (t >= c.replay - 0.12 and t < c.replay - 0.06)
					if on and cf then
						placeDouble(cast, c.ghost, cf + camRight(rgt) * 1.6, c.h, 0.55)
					else
						placeDouble(cast, c.ghost, CFrame.new(), c.h, 0)
					end
				end
			end
		end
		return t < E
	end)
	-- Scan-line tears across each copy at its slam and its replay.
	local bars = scanBars(cast, if reduced then 3 else 6)
	element(cast, function(t)
		local across = camRight(rgt)
		for j, b in bars do
			local c = copies[(j - 1) % 3 + 1]
			local on = (t >= c.at - 0.03 and t < c.at + 0.12) or (t >= c.replay - 0.12 and t < c.replay + 0.08)
			local fr = math.floor(t * 20)
			if on and hash(fr * 3 + j) > 0.3 then
				local y = c.h * (0.15 + 0.7 * hash(fr + j * 13))
				putScan(b, c.centre + UP * y - laneDir * (c.h * 0.2), across, c.h * 1.3, 0.45, 0.95)
			else
				hide(b)
			end
		end
		return t < E
	end)
	-- Niagara: the smear riding the lunge (path), tears where copies peel (source), strikes at each disc (contact).
	at(cast, R - 0.12, function()
		tearBurst(cast, o + laneDir * 3 + UP * 5, 14)
	end)
	local rsweep = sweepBar(cast)
	element(cast, function(t)
		if t < sw0 or t > sw1 + 0.3 then
			hide(rsweep)
		else
			putSweep(rsweep, look(reachPos(math.min(t, sw1)), laneDir) * CFrame.Angles(-rad(62), 0, 0), REACH_H, t, 3, 1)
		end
		return t < E
	end)
	at(cast, sw0, function()
		smearLoop(cast, function()
			return CFrame.new(reachPos(math.min(clockOf(cast), sw1)) + UP * 4)
		end, 26, sw1 - sw0)
	end)
	for i, c in copies do
		at(cast, c.peel, function()
			tearBurst(cast, c.K0 + UP * (c.h * 0.5), c.h * 1.2)
		end)
		at(cast, c.at, function()
			strikeBurst(cast, c.centre + UP * 3, 30)
			if not reduced or i == 3 then
				ringBurst(cast, c.centre, 28)
			end
			if i == 3 then
				burst(cast, "Impact", "ImpactFlash", { at = c.centre + UP * 4, size = 24, color = { emissive = ART.core } })
			end
		end)
		at(cast, c.replay, function()
			strikeBurst(cast, c.centre + UP * 3, 24, ART.deep)
		end)
	end
	at(cast, sw1, function()
		strikeBurst(cast, reachPos(sw1) + UP * 2, 20)
	end)
end

-- ── F Tail offset: three sideways jumps, each leaving a crimson-black glitch tear, and a tail curl from the last spot ─
-- Rework 11 Dec (lead: F read as a pale white-grey smear): every layer is in the palette. At each hop spot a glitch tear
-- 13 tall (a broken video frame: crimson-black bands slipping sideways, ember-lit core bands in front, thin glitch-white
-- edge lines) and a dark copy of the caster with a lit ember core; at the landing the tail curl, a crimson-black helix
-- round a scarlet coil and an ember core, crossed by thin white scan lines. White is an edge only.
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local mv = type(k.movement) == "table" and k.movement or {}
	local from = vec(mv.from) or cast.casterFloor
	local to = vec(mv.to) or (from + dir * 16)
	from = Vector3.new(from.X, cast.floorY, from.Z)
	to = Vector3.new(to.X, cast.floorY, to.Z)
	local fpo = vec((cast.fp or {}).origin) or to
	local centre = Vector3.new(fpo.X, cast.floorY, fpo.Z)
	local radius = (cast.fp and cast.fp.radius) or 16
	local ec = echoOf(cast)
	local eAt = (ec and ec.parts[1] and ec.parts[1].at) or (C + 0.5)
	-- The caster's frames: copies of whoever jumps (the avatar on a manual cast, the pet on an autonomous one).
	local body
	if cast.casterKind == "pet" then
		body = ownerPet(cast)
	else
		local owner = Players:GetPlayerByUserId(cast.userId)
		body = owner and owner.Character
	end
	local snap = snapshotOf(cast, body, "caster", ART.dark)
	local coreSnap = coreOf(cast, body, "caster")
	local spots = { from, from:Lerp(to, 1 / 3) - rgt * 4, from:Lerp(to, 2 / 3) + rgt * 4 }
	local times = { R - 0.21, R - 0.14, R - 0.07 }
	local frames = {}
	local BANDS = if reduced then 5 else 8
	local SLAB_H = 10
	local slabs = {}
	for i = 1, (if reduced then 2 else 3) do
		local j = if reduced then i + 1 else i
		frames[i] = { rec = newEcho(cast, snap, coreSnap, "TailOffset", ART.tear), p = spots[j], at = times[j], seed = 50 + j }
		local s = { p = spots[j], at = times[j], seed = 80 + j, dark = {}, lit = {}, edge = {} }
		for b = 1, BANDS do
			s.dark[b] = bar(cast, ART.dark, Enum.Material.SmoothPlastic, 1.5)
			if b % 2 == 0 then
				s.lit[b] = bar(cast, ART.ember, Enum.Material.Neon, 0.45)
			end
		end
		s.edge[1] = bar(cast, ART.tear, Enum.Material.Neon, 0.22)
		if not reduced then
			s.edge[2] = bar(cast, ART.tear, Enum.Material.Neon, 0.22)
		end
		slabs[i] = s
	end
	local function frameAlpha(t, t0, seed)
		local on = (t >= t0 and t < C + 0.6) or (t >= eAt - 0.06 and t < eAt + 0.25)
		if not on then
			return 0
		end
		local a = if t < C + 0.3 or t >= eAt - 0.06 then 1 else 1 - lin(t, C + 0.3, C + 0.6)
		return a * flicker(t, seed, 12)
	end
	element(cast, function(t)
		for _, f in frames do
			if f.rec then
				local h = f.rec.d.height -- the caster at its own size
				placeDouble(cast, f.rec, look(f.p, dir), h, 0.95 * frameAlpha(t, f.at, f.seed))
			end
		end
		-- the glitch tears: each opens upward in two frames and its bands slip sideways every 1/15 s
		local across = camRight(rgt)
		local cam = workspace.CurrentCamera
		local fr = math.floor(t * 15)
		for _, s in slabs do
			local alpha = frameAlpha(t, s.at, s.seed)
			local grow = lin(t, s.at, s.at + 0.07)
			local toCam = Vector3.zero
			if cam then
				local v = flat(cam.CFrame.Position - s.p)
				if v.Magnitude > 0.1 then
					toCam = v.Unit
				end
			end
			for b = 1, BANDS do
				local y = 0.8 + (SLAB_H - 1.6) * (b - 0.5) / BANDS
				if alpha <= 0.01 or y > SLAB_H * grow then
					hide(s.dark[b])
					hide(s.lit[b])
				else
					local slip = (hash(fr * 7 + b + s.seed) - 0.5) * 3.2
					local len = 6 + 4 * hash(b * 11 + s.seed)
					local c = s.p + UP * y + across * slip - toCam * 0.4
					putScan(s.dark[b], c, across, len, 1.5, alpha)
					if s.lit[b] then
						putScan(s.lit[b], c + toCam * 1.0, across, len * 0.8, 0.6, alpha)
					end
				end
			end
			for e, h in s.edge do
				if alpha <= 0.01 or grow < 1 then
					hide(h)
				else
					local b = if e == 1 then BANDS else 1 + math.floor(hash(fr + s.seed * 3) * (BANDS - 1))
					local y = 0.8 + (SLAB_H - 1.6) * (b - 0.5) / BANDS + 0.8
					local slip = (hash(fr * 7 + b + s.seed) - 0.5) * 3.2
					putScan(h, s.p + UP * y + across * slip + toCam * 0.7, across, 6 + 4 * hash(b * 11 + s.seed), 0.22, alpha)
				end
			end
		end
		return t < E
	end)
	-- The tail curl: a crimson-black helix whips up round the landing spot round a scarlet coil and an ember core, and a
	-- deep crescent sweeps a full turn at the tail tip's radius; thin white scan lines cross it. The echo whips it again.
	local hz = acquire(cast, "HelixRibbon", { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0, outline = false, size = Vector3.new(18, 14, 18) })
	local outer = acquire(cast, "HelixRibbon", { material = Enum.Material.Neon, color = ART.saturated, transparency = 0, outline = false, size = Vector3.new(14, 14, 14) })
	local inner = acquire(cast, "HelixRibbon", { material = Enum.Material.Neon, color = ART.ember, transparency = 0, outline = false, size = Vector3.new(9, 12, 9) })
	local sweep = newFront(cast, ART.deep)
	local lines = {}
	for i = 1, (if reduced then 2 else 3) do
		lines[i] = bar(cast, ART.tear, Enum.Material.Neon, 0.22)
	end
	local recoloured = false
	element(cast, function(t)
		local function whip(t0)
			local grow = outBack(lin(t, t0 - 0.03, t0 + 0.12))
			local spin = 900 * lin(t, t0 - 0.03, t0 + 0.45)
			local alpha = (if t >= t0 - 0.03 then 1 else 0) * (1 - lin(t, t0 + 0.3, t0 + 0.55))
			return grow, spin, alpha
		end
		local t0 = if t >= eAt - 0.05 then eAt else C
		if t0 == eAt and not recoloured then
			recoloured = true
			pcall(function()
				outer.Part.Color = ART.deep
			end)
		end
		local grow, spin, alpha = whip(t0)
		local scale = if t0 == eAt then 0.85 else 1
		for _, item in { { hz, 18, 14.2, 0, 0.15 }, { outer, 14, 14, 1, 0 }, { inner, 9, 12, 0, 0 } } do
			local h = item[1]
			if h then
				if alpha <= 0.01 or grow <= 0.02 then
					hide(h)
				else
					h:SetSize(Vector3.new(item[2], item[3] * grow, item[2]) * scale)
					h:PivotTo(CFrame.new(centre) * CFrame.Angles(0, rad(if item[4] == 1 then -spin else spin), 0))
					h:SetTransparency(1 - alpha * (1 - item[5]) * camClear(centre + UP * 7, 10))
				end
			end
		end
		local across = camRight(rgt)
		local fr = math.floor(t * 15)
		for i, h in lines do
			if alpha <= 0.01 or grow <= 0.3 then
				hide(h)
			else
				local y = 14 * grow * scale * (0.15 + 0.75 * hash(fr * 5 + i * 31))
				putScan(h, centre + UP * y + across * ((hash(fr + i * 7) - 0.5) * 3), across, 15 * scale, 0.22, alpha)
			end
		end
		local su = lin(t, t0 - 0.02, t0 + 0.25)
		local sa = alpha * (1 - lin(t, t0 + 0.25, t0 + 0.4))
		putFront(sweep, centre + UP * 4, turnFlat(dir, 360 * su), (radius - 2) * 0.75 * scale, sa, { thick = 1.2 })
		return t < E
	end)
	for i, j in { 1, 2, 3 } do
		if not reduced or i > 1 then
			at(cast, times[j], function()
				tearBurst(cast, spots[j] + UP * 6, 7)
			end)
		end
	end
	at(cast, C, function()
		strikeBurst(cast, centre + UP * 4, 26)
		ringBurst(cast, centre, radius * 2.1)
		smearLoop(cast, centre + UP * 7, 22, 0.45, ART.deep)
	end)
	at(cast, eAt, function()
		strikeBurst(cast, centre + UP * 4, 24, ART.deep)
	end)
end

-- ── R Mirror swipe: it watches the nearest teammate, shrugs and crosses both hands through the fan ─────────────────
-- Fixed copy behaviour (lead ruling 10 Dec, Decisions): a scarlet copy of the nearest teammate pet's body (a mesh body;
-- its own body otherwise) spins through the fan at 70% of the hands' height. No teammate special is read.
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local main = mainParts(cast)[1] or { at = C, endsAt = C + 0.1 }
	local s0, s1 = main.at - 0.05, math.max(main.endsAt or 0, main.at + 0.14)
	local radius = (cast.fp and cast.fp.radius) or 32
	local ec = echoOf(cast)
	local eAt = (ec and ec.parts[1] and ec.parts[1].at) or (main.at + 0.5)
	local S = (ec and ec.point) or (o + rgt * 8 + dir * 2)
	local dE = unitFlat((o + dir * radius * 0.5) - S)
	-- the nearest teammate (another companion of the same owner)
	local me = ownerPet(cast)
	local mate, best = nil, math.huge
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if companions then
		for _, m in companions:GetChildren() do
			if m:IsA("Model") and m ~= me and m:GetAttribute("OwnerUserId") == cast.userId then
				local ok, piv = pcall(m.GetPivot, m)
				if ok then
					local d = (piv.Position - o).Magnitude
					if d < best then
						mate, best = m, d
					end
				end
			end
		end
	end
	if mate then
		local ok, piv = pcall(mate.GetPivot, mate)
		cast.mirrorSide = if ok and rgt:Dot(piv.Position - o) < 0 then -1 else 1
	end
	-- Rework 11 Dec: a dark crimson body with a lit ember core, a glitch-white outline and a scan bar sweep
	local snap = mate and snapshotOf(cast, mate, "mate", ART.deep) or nil
	local coreSnap = mate and coreOf(cast, mate, "mate") or nil
	if not snap then
		snap = snapshotOf(cast, me, "pet", ART.deep)
		coreSnap = coreOf(cast, me, "pet")
	end
	local copy = newEcho(cast, snap, coreSnap, "MirrorSwipe", ART.tear)
	local csweep = sweepBar(cast)
	local HANDS = 17
	local COPY_H = HANDS * 0.7
	local copyAt = o + dir * 15
	element(cast, function(t)
		if not copy then
			return false
		end
		if t < R - 0.25 then
			placeDouble(cast, copy, CFrame.new(), COPY_H, 0)
			hide(csweep)
			return t < E
		end
		local spin = 360 * smooth(lin(t, s0, s0 + 0.32)) + (if t >= eAt - 0.04 then 360 * smooth(lin(t, eAt - 0.04, eAt + 0.25)) else 0)
		local rise = shiftScale(t, R - 0.25, nil, 0.12)
		local alpha = (if t < s0 then flicker(t, 61, 20) else 1) * (1 - lin(t, E - 0.35, E - 0.1))
		local cf = look(copyAt, -dir) * CFrame.Angles(0, rad(spin), 0)
		placeDouble(cast, copy, cf, math.max(0.5, COPY_H * rise), alpha)
		putSweep(csweep, cf, COPY_H * rise, t, 61, alpha)
		return t < E
	end)
	-- The crossing hands: two arm outlines 17 tall rise either side and scissor across the fan, palms to the camera.
	-- Rework 11 Dec: lit ember cores in every stroke (the light outline keeps the R inside the mesh pool cap)
	local hot = if reduced then ART.ember else nil
	local arms = { { arm = armOutline(cast, true, not reduced, hot, not reduced), s = -1 }, { arm = armOutline(cast, true, not reduced, hot, not reduced), s = 1 } }
	local earms = { { arm = armOutline(cast, true, false, ART.deep, not reduced), s = -1 }, { arm = armOutline(cast, true, false, ART.deep, not reduced), s = 1 } }
	local function scissor(a, base0, d0, phi, h, alpha, src, k)
		local r0 = right(d0)
		local up = (UP * math.cos(rad(phi)) + r0 * (a.s * math.sin(rad(phi)))).Unit
		local b = base0 + r0 * (9 * a.s) + UP * 0.6
		if src and k and k > 0 then
			b = b:Lerp(src, k)
		end
		placeArm(a.arm, b, r0, up, h, alpha, 1.4)
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.4, E - 0.1)
		local u = smooth(lin(t, s0, s1))
		for _, a in arms do
			if t < W + 0.08 or fade <= 0 then
				hideArm(a.arm)
			else
				local src = if t < s0 + 0.06 then socketOf(cast) else nil
				scissor(a, o + dir * (9 + 4 * u), dir, 35 - 83 * u, HANDS * shiftScale(t, W + 0.08, nil, 0.16), fade * (if t > s1 + 0.1 then 0.85 * flicker(t, 70, 12) else 1), src, 1 - smooth(lin(t, W + 0.08, s0 + 0.06)))
			end
		end
		for _, a in earms do
			if t < eAt - 0.08 or t > eAt + 0.36 then
				hideArm(a.arm)
			else
				local ue = smooth(lin(t, eAt - 0.04, eAt + 0.12))
				scissor(a, S + dE * (6 + 3 * ue), dE, 35 - 83 * ue, HANDS * 0.85, flicker(t, 71, 14) * (1 - lin(t, eAt + 0.16, eAt + 0.36)))
			end
		end
		return t < E
	end)
	local front = newFront(cast)
	local efront = newFront(cast, ART.deep)
	element(cast, function(t)
		local u = smooth(lin(t, s0, s1 + 0.08))
		local a = (if t >= s0 then 1 else 0) * (1 - lin(t, s1 + 0.1, s1 + 0.35))
		putFront(front, o + UP * 4, dir, 4 + (radius * 0.9 - 4) * u, a, { maxChord = radius * 1.55, thick = 1.8 })
		local ue = smooth(lin(t, eAt - 0.04, eAt + 0.16))
		local ae = (if t >= eAt - 0.04 then 1 else 0) * (1 - lin(t, eAt + 0.16, eAt + 0.36))
		putFront(efront, S + UP * 4, dE, 4 + (radius * 0.8 - 4) * ue, ae, { maxChord = radius * 1.4, thick = 1.4 })
		return t < E
	end)
	at(cast, R - 0.25, function()
		tearBurst(cast, copyAt + UP * (COPY_H * 0.5), COPY_H * 1.4)
	end)
	at(cast, main.at, function()
		strikeBurst(cast, o + dir * 16 + UP * 5, 32)
		burst(cast, "Impact", "ImpactFlash", { at = o + dir * 12 + UP * 11, size = 16, color = { emissive = ART.core } })
		ringBurst(cast, o + dir * 6, radius * 1.4)
	end)
	at(cast, eAt, function()
		strikeBurst(cast, S + dE * 14 + UP * 5, 24, ART.deep)
	end)
end

-- ── Q Scarlet recursion: a bridge of fifty echoes 40 tall, the tear, the frozen frame, the skip, the strike ────────
-- Colossus framing (Decisions): the bridge runs from the caster's hand forward-left to a left foot 50 ahead, arcs across
-- the field and comes down at a right foot 66 ahead (plan path below, aim frame), so it reads side-on as an arch across
-- the default view and never encloses or crosses the camera. Its crown (42 + the echo's depth) leaves the top of the
-- default frame (G17); the identity beat is the frozen frame just before the strike: the whole bridge torn by scan lines
-- under the crimson-black sky, its lower two thirds in frame. The strike (every echo diving into the disc) reads whole.
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local main = mainParts(cast)[1] or { at = C, footprint = cast.fp }
	local qfp = (type(main.footprint) == "table" and main.footprint) or cast.fp or {}
	local Cq = vec(qfp.origin) or (o + dir * 60)
	Cq = Vector3.new(Cq.X, cast.floorY, Cq.Z)
	local qr = qfp.radius or 40
	local ec = echoOf(cast)
	local eAt = (ec and ec.parts[1] and ec.parts[1].at) or (C + 0.6)
	local CROWN = 44
	local N = if reduced then 24 else 50
	local LEN = if reduced then 18 else 14 -- each echo's length along the chain (studs; real mass, S25 lesson)

	-- The chain path (Studio phase): the reach runs low from the hand forward-left to the bridge's left foot, then the
	-- bridge arcs across the default view (side-on, F0 ahead, feet HALF either side of the aim line) and comes down at the
	-- right foot. The camera stands 24 behind the caster, so nothing encloses or crosses it.
	local F0, HALF, SA = 42, 46, 0.3
	local HAND, FOOT = Vector2.new(2, -1), Vector2.new(F0 - 4, -HALF)
	local function planAt(s)
		if s < SA then
			return HAND:Lerp(FOOT, s / SA)
		end
		local th = math.pi * (s - SA) / (1 - SA)
		return Vector2.new(F0 - 4 + 8 * math.sin(th), -HALF * math.cos(th))
	end
	local function heightAt(s)
		if s < SA then
			return 4 + 4 * (s / SA)
		end
		return 8 + (CROWN - 8) * math.sin(math.pi * (s - SA) / (1 - SA))
	end
	local function worldAt(s)
		local p = planAt(s)
		return o + dir * p.X + rgt * p.Y + UP * heightAt(s)
	end
	local SAMPLES = 240
	local acc, pts = { 0 }, { worldAt(0) }
	for j = 1, SAMPLES do
		pts[j + 1] = worldAt(j / SAMPLES)
		acc[j + 1] = acc[j] + (pts[j + 1] - pts[j]).Magnitude
	end
	local total = acc[SAMPLES + 1]
	local function atLen(L)
		L = clamp(L, 0, total)
		for j = 1, SAMPLES do
			if acc[j + 1] >= L then
				local u = (L - acc[j]) / math.max(1e-6, acc[j + 1] - acc[j])
				return pts[j]:Lerp(pts[j + 1], u), (pts[j + 1] - pts[j]).Unit, (j - 1 + u) / SAMPLES
			end
		end
		return pts[SAMPLES + 1], (pts[SAMPLES + 1] - pts[SAMPLES]).Unit, 1
	end
	local spacing = (total - LEN) / math.max(1, N - 1)
	local function chainFrame(i)
		local p, tan = atLen((i - 1) * spacing)
		local x = -dir - tan * (-dir):Dot(tan)
		x = if x.Magnitude > 1e-3 then x.Unit else rgt
		return CFrame.fromMatrix(p, x, tan)
	end
	-- Neon (Studio phase): under the crimson-black dusk SmoothPlastic echoes went maroon and read as the dark layer
	local snap = snapshotOf(cast, ownerPet(cast), "petNeon", ART.saturated, Enum.Material.Neon)
	local G0, G1 = W + 0.15, R - 0.55 -- the chain grows one echo after another
	local echoes = {}
	for i = 1, N do
		local _, _, s = atLen((i - 1) * spacing + LEN * 0.5)
		local p2 = planAt(s)
		local tgt = o + dir * p2.X + rgt * p2.Y
		local off = flat(tgt - Cq)
		if off.Magnitude > qr - 4 then
			tgt = Cq + off.Unit * (qr - 4)
		end
		echoes[i] = {
			rec = nil, i = i, born = G0 + (G1 - G0) * (i - 1) / math.max(1, N - 1),
			slot = chainFrame(i), next = chainFrame(math.min(N, i + 1)), prev = chainFrame(math.max(1, i - 1)),
			land = CFrame.fromMatrix(Vector3.new(tgt.X, cast.floorY, tgt.Z) + UP * (LEN - 1.8), -dir, -UP),
			gone = eAt + 0.3 + (E - 0.45 - (eAt + 0.3)) * (1 - (i - 1) / math.max(1, N - 1)),
			colour = if i % 5 == 0 then ART.deep else ART.saturated, recoloured = false,
		}
	end
	local across = camRight(rgt)
	local function bandShift(e, t)
		-- the tear: during R-0.45..R-0.2 bands of the picture slide sideways (changing every 1/20 s)
		if t < R - 0.45 or t >= R - 0.2 then
			return Vector3.zero
		end
		local fr = math.floor(t * 20)
		local y = e.slot.Position.Y - cast.floorY
		for b = 1, (if reduced then 2 else 3) do
			local y0 = 4 + 40 * hash(fr * 7 + b * 31)
			if y >= y0 and y < y0 + 6 then
				return across * ((hash(fr * 11 + b) - 0.5) * 7)
			end
		end
		return Vector3.zero
	end
	element(cast, function(t)
		if not snap then
			return false
		end
		for _, e in echoes do
			if t < e.born then
				continue
			end
			if not e.rec then
				-- two echoes in three are torn frames: their edge (outline) is glitch white, the rest crimson-black
				e.rec = if e.i % 3 ~= 0 then newDouble(cast, snap, "ScarletRecursionTorn", e.colour, ART.tear)
					else newDouble(cast, snap, "ScarletRecursion", e.colour)
				stats.echoes += 1
				if not e.rec then
					continue
				end
			end
			local cf, alpha = e.slot, 1
			if t < e.born + 0.06 then
				local from = if e.i == 1 then e.slot.Rotation + socketOf(cast) else e.prev
				cf = from:Lerp(e.slot, lin(t, e.born, e.born + 0.06)) -- reaches out of the hand, then each previous echo's
				alpha = flicker(t, e.i, 30)
			elseif t < R - 0.45 then
				cf = e.slot + UP * (0.25 * math.sin(t * 9 + e.i * 0.7))
			elseif t < R - 0.06 then
				cf = e.slot + bandShift(e, t) -- the tear, then the frozen frame (held exactly)
			elseif t < R then
				cf = e.next -- the skip: every echo jumps one place on
			elseif t < C then
				local u = lin(t, R, C)
				cf = e.next:Lerp(e.land, u * u) -- every echo strikes down at once
			elseif t < eAt - 0.16 then
				cf, alpha = e.land, flicker(t, e.i + 90, 8)
			elseif t < eAt - 0.06 then
				cf = if t < eAt - 0.11 then e.land:Lerp(e.slot, 0.55) else e.slot -- the replay: skipped back up in two frames
				if not e.recoloured then
					e.recoloured = true
					for _, pe in e.rec.d.parts do
						pe.part.Color = ART.deep
					end
				end
			elseif t < eAt then
				local u = lin(t, eAt - 0.06, eAt)
				cf = e.slot:Lerp(e.land, u * u)
			else
				cf = e.land
				alpha = flicker(t, e.i + 120, 10) * (1 - lin(t, e.gone, e.gone + 0.1))
			end
			placeDouble(cast, e.rec, cf, LEN, alpha)
		end
		return t < E
	end)
	-- Scan-line tears across the bridge (the tear), one bar sweeping down through the frozen frame.
	local bars = scanBars(cast, if reduced then 5 else 10)
	local sweepBar = bar(cast, ART.tear, Enum.Material.Neon, 1.6)
	local mid = o + dir * F0
	element(cast, function(t)
		local fr = math.floor(t * 20)
		local tearOn = t >= R - 0.45 and t < C + 0.08 -- the tear runs on through the skip and the strike
		local replayOn = t >= eAt - 0.16 and t < eAt + 0.05
		local after = t >= C + 0.08 and t < E - 0.5 -- the picture keeps glitching over the struck field, sparser
		for j, b in bars do
			if ((tearOn or replayOn) and hash(fr * 5 + j) > 0.35) or (after and hash(fr * 5 + j) > 0.7) then
				local y = 3 + 40 * hash(fr * 13 + j * 7)
				putScan(b, mid + UP * y + dir * (8 * (hash(j * 3) - 0.5)), across, 70 + 40 * hash(fr + j), 0.9 + 0.6 * hash(j), 0.95)
			else
				hide(b)
			end
		end
		if t >= R - 0.2 and t < R - 0.06 then
			local y = CROWN * (1 - lin(t, R - 0.2, R - 0.06))
			putScan(sweepBar, mid + UP * y, across, 120, 1.6, 1)
		else
			hide(sweepBar)
		end
		return t < E
	end)
	-- Sky (Tier 4): crimson-black over this client while the bridge stands; the frozen frame drains the colour for one
	-- beat (one dip, never repeated faster than three a second).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local dusk = smooth(lin(t, W + 0.1, W + 0.8)) * (1 - smooth(lin(t, eAt + 0.4, E - 0.1)))
		local freeze = ramp(t, R - 0.2, R - 0.17) * (1 - ramp(t, R - 0.06, R - 0.02))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		local baseOut = piece:Base("Lighting", "OutdoorAmbient") or Color3.fromRGB(128, 128, 128)
		local baseAmb = piece:Base("Lighting", "Ambient") or Color3.fromRGB(70, 70, 70)
		local baseClock = piece:Base("Lighting", "ClockTime") or 14
		-- crimson-black dusk (Studio phase): the darkening is lighting (dusk clock, low brightness, crimson-black ambient),
		-- not a ColorCorrection tint, so Neon echoes, glitch-white edges and scan bars keep their colour and white (a
		-- tint turned the lime field olive and the white bars pink); the frozen frame drains the colour one beat
		local atm = game:GetService("Lighting"):FindFirstChildOfClass("Atmosphere")
		local function abase(key)
			return piece:Base("Atmosphere", key) or (atm and atm[key])
		end
		-- r04: a night clock and crimson ambient went near-black and counted as a screen-filling layer; the field now only
		-- darkens and greys (neutral), and the crimson-black lives in the sky and the far haze (Atmosphere)
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.5 * dusk - 0.1 * freeze),
				ClockTime = baseClock + (math.max(baseClock, 17.4) - baseClock) * dusk,
				OutdoorAmbient = baseOut:Lerp(Color3.fromRGB(78, 56, 60), dusk), Ambient = baseAmb:Lerp(Color3.fromRGB(52, 34, 38), dusk) },
			ColorCorrection = { Brightness = -0.04 * dusk, Contrast = 0.15 * dusk, Saturation = -0.5 * dusk - 0.35 * freeze,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 234, 236), dusk) },
			Atmosphere = atm and {
				Color = (abase("Color") or Color3.new(1, 1, 1)):Lerp(Color3.fromRGB(120, 20, 36), dusk),
				Decay = (abase("Decay") or Color3.new(1, 1, 1)):Lerp(Color3.fromRGB(60, 8, 20), dusk),
				Density = (abase("Density") or 0.3) + (math.max(abase("Density") or 0.3, 0.42) - (abase("Density") or 0.3)) * dusk,
				Haze = (abase("Haze") or 0) + (2.2 - (abase("Haze") or 0)) * dusk,
			} or nil,
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)
	-- Niagara: the smear riding the chain's growing head (path), tears as it grows and at the tear (source), strikes along
	-- the landing line, the ring, the flash and the recursion rain (contact and decay); the replay strikes in crimson.
	at(cast, G0, function()
		smearLoop(cast, function()
			local n = clamp(math.floor(lin(clockOf(cast), G0, G1) * (N - 1)) + 1, 1, N)
			return CFrame.new(echoes[n].slot.Position)
		end, 22, G1 - G0 + 0.1)
	end)
	for j = 1, (if reduced then 2 else 5) do
		local e = echoes[math.max(1, math.floor(N * j / (if reduced then 2 else 5)))]
		at(cast, e.born, function()
			tearBurst(cast, e.slot.Position, 14)
		end)
	end
	at(cast, R - 0.45, function()
		tearBurst(cast, mid + UP * 26, 56)
	end)
	at(cast, C, function()
		local nb = if reduced then 4 else 8
		for j = 1, nb do
			local e = echoes[math.max(1, math.floor(N * (j - 0.5) / nb))]
			strikeBurst(cast, Vector3.new(e.land.Position.X, cast.floorY + 3, e.land.Position.Z), 30)
		end
		ringBurst(cast, Cq, qr * 2)
		burst(cast, "Impact", "ImpactFlash", { at = Cq + UP * 5, size = 40, color = { emissive = ART.core } })
		speciesBurst(cast, "RecursionRain", { at = Cq + UP * 18, size = 90, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end)
	at(cast, eAt, function()
		for j = 1, (if reduced then 2 else 4) do
			local e = echoes[math.max(1, math.floor(N * (j - 0.5) / (if reduced then 2 else 4)))]
			strikeBurst(cast, Vector3.new(e.land.Position.X, cast.floorY + 3, e.land.Position.Z), 26, ART.deep)
		end
		ringBurst(cast, Cq, qr * 1.7, ART.dark)
	end)
end
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle (on the cast clock; casts end on it, never on a real-time net, G19)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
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
	freeOwn(cast) -- parks the form parts back in the folder first, so destroying a form's Model keeps them
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	freeDoubles(cast) -- the rig copies and their snapshots
	for _, model in cast.models or {} do
		model:Destroy()
	end
	if cast.sky then
		pcall(function()
			cast.sky:Pop() -- idempotent: the Q's sky element pops it at the tail; a canceled cast pops it here
		end)
		cast.sky = nil
	end
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function directionOf(k, fp, origin)
	local d = typeof(fp.direction) == "Vector3" and fp.direction
		or (fp.parts and fp.parts[1] and typeof(fp.parts[1].direction) == "Vector3" and fp.parts[1].direction)
		or (typeof(k.direction) == "Vector3" and k.direction)
		or nil
	if not d and type(k.movement) == "table" and typeof(k.movement.from) == "Vector3" and typeof(k.movement.to) == "Vector3" then
		d = k.movement.to - k.movement.from
	end
	if not d and fp.origin and origin then
		d = fp.origin - origin
	end
	return unitFlat(d or -Vector3.zAxis)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local hook = type(k.hook) == "table" and k.hook or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		shadow = type(hook.shadow) == "table" and hook.shadow or nil, -- the Copycat echo (init's shadow op)
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		forms = {},
		ownCount = 0,
		models = {},
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.dir = directionOf(k, fp, origin)
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[E06] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function step()
	refreshWarnings()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[E06] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E06] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
		end
	end
	for _, cast in casts do
		if not cast.ended then
			law11Pass(cast)
			if clockOf(cast) > cast.k.tailUntil + 0.15 then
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

local MESHES = { "BeamCylinder", "CrescentThick", "CrescentThin", "HelixRibbon" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose and BodyPlanPose. The avatar's
	-- body belongs to the universal avatar cast clip: E06 writes no avatar joints; its traces start at the hand.
	RunService:BindToRenderStep("CindermimicCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "GlitchTear" }, { SPECIES_LIB, "EchoSmear" }, { SPECIES_LIB, "ScarletStrike" },
			{ SPECIES_LIB, "RecursionRain" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "RubbleSpray" }, { "Impact", "ShockRingGround" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, cues = {} }
	for id, cast in casts do
		table.insert(out.casts, {
			id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements,
			handles = #cast.handles, own = cast.ownCount, forms = #cast.forms, quality = cast.q, hideFrom = cast.hideFrom,
			hideTo = cast.hideTo, strike = cast.strike and cast.strike.index or nil, seq = cast.seq,
		})
	end
	for key, cue in cues do
		out.cues[key] = { forms = cue.forms, armed = cue.armed, untilAt = cue.untilAt }
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("CindermimicStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "CindermimicStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E06 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E06 companion" }
				end
				local fake = { slot = "E", info = { windupAt = 0, releaseAt = 0.75, contactAt = 1.4, tailUntil = 2.6 }, hideFrom = 0.3, hideTo = 2.2, k = {} }
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 0.2)
				local t0 = os.clock()
				for _ = 1, n do
					repose(model, deltas)
				end
				local each = (os.clock() - t0) / n * 1e6
				local rig = rigFor(model)
				return { microsPerPet = each, fivePets = each * 5, rig = rig and rig.kind or "none" }
			elseif command == "rig" then
				local model = companion(localPlayer.UserId, KIT_ID)
				local rig = model and rigFor(model)
				local mapped = {}
				for channel, entries in (rig and rig.map) or {} do
					local names = {}
					for _, e in entries do
						table.insert(names, e.bone.Name .. (if e.driven then "*" else ""))
					end
					mapped[channel] = table.concat(names, ",")
				end
				return { model = model and model:GetFullName(), kind = rig and rig.kind, mapped = mapped }
			elseif command == "forms" then
				-- Part counts per form (budget check without a cast).
				local out = {}
				for name, def in FORMS do
					out[name] = { segments = #def.segs, height = def.height }
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded, stats.forms, stats.strikes, stats.hiddenFrames = 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
