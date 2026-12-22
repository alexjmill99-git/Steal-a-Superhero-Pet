--!nonstrict
-- E05 Nullcrow species hero layers (pet ability overhaul, Phase 4 batch 7). Loaded by CastDirector's species loader.
-- Template: S20 Rainlope (skinned body-plan seam: channel -> bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece).
-- Decisions: D:\Roblox\SuperheroPets\ability\E05\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E05". The Cast Director draws the shared spectacle stack; this module
-- draws Nullcrow's own nullification: grey talon scratches (ClawCut3, slate over pinlight with a charcoal haze) for the
-- M1 string, three 60-long shadow talons raking the E lane and leaving grey furrows that erupt into a shadow wall, a
-- curtain of grey feathers falling along the F dive, a 40-tall column of graphite hatch bars dropping over the R disc
-- (everything inside greyed), and the Q: a shadow crow at the far edge of the field spreading feathered pinions to the
-- edges of the sky while the field drains to a pencil-grey drawing from the outside in, two pale eyes lit; it folds
-- its wings, the grey collapses to a point and colour slams back in a ring.
-- Every hero has a pinlight core or edge, a slate body and a charcoal (palette dark) haze, smoke or outline behind it.
--
-- Roster 5: no body yet. The pet performs on whatever rig the companion has through BONE_MAP channels named for the
-- crow's planned sockets (Body, Head, WingL, WingR, Tail, FootL, FootR, Eyes); nothing here names the stand-in.
-- Avatar casts never pose the avatar: hand-side shadow and props ride the avatar's hand.
--
-- Hook "Null zones" (server op `nullzone`): abilityKit.hook.nullzone = { lifetime, delay, every, zones }, CastPulse
-- beat "nullzone" with `zones` (planted) or `nulled` (enemy ids whose wind-up was delayed). Each live zone is drawn as
-- a graphite floor film over its footprint for its server lifetime (module-owned parts, law 11 per frame).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
-- The Q's grey grade goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
--
-- Niagara: shared /Game/AbilityLib Energy, Impact and Soft effects plus four species systems from
-- /Game/AbilityLib/Species/E05 (NS_ShadowRake, NS_FeatherShed, NS_GraphiteDrain, NS_NullDrop), registered by the
-- generated Vfx/E05NullcrowNiagara module as library "Nullcrow" once baked.


local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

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

-- Shared soft-hero helpers (retrofit F1/F2): smoke, lines, panes and orbs. Each is optional; a missing helper leaves
-- that layer out and the hard heroes carry the move.
local function optional(name)
	local module = controllers:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end
local Soft = optional("AbilitySoftVolume")
local Line = optional("AbilitySoftLine")
local Orb = optional("AbilitySoftOrb")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E05NullcrowNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Nullcrow (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Nullcrow = Library.Nullcrow or entries
		end
	end
end

local PetController
do
	local module = controllers:FindFirstChild("PetController")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			PetController = result
		end
	end
end

local KIT_ID = "E05"
-- Species art palette (Decisions): pinlight white-hot core (edges, eyes, the ring), pale pinlight rims, slate bodies,
-- deep slate, charcoal dark (the palette dark, never near-black) for shadow, haze, outlines and floor film, pale
-- graphite for hatch strokes and the drained field. `lime` is the ROLE edge role (pale rim), `grey` the graphite film.
local ART = {
	core = Color3.fromRGB(240, 244, 255),
	-- coloured pinlight: blue for halos and rims only; small cores stay pale pinlight (lead, 11 Dec)
	lamp = Color3.fromRGB(112, 150, 255),
	lampCore = Color3.fromRGB(150, 182, 255),
	pin = Color3.fromRGB(214, 222, 246),
	saturated = Color3.fromRGB(104, 116, 142),
	deep = Color3.fromRGB(70, 78, 98),
	dark = Color3.fromRGB(46, 48, 56),
	shadow = Color3.fromRGB(40, 42, 50),
	complement = Color3.fromRGB(150, 158, 178),
	lime = Color3.fromRGB(196, 204, 226),
	grey = Color3.fromRGB(92, 96, 108),
	film = Color3.fromRGB(64, 66, 74),
}
local SPECIES_LIB = "Nullcrow"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data: the channel -> bone map and the fallback groups (the only body-specific code) ──────────────
-- Channels are the crow's planned sockets (model space, the pet faces -Z; +X pitch lifts the front; WingL -Z roll
-- raises the left wing, WingR +Z the right: measured on NullcrowRig, 11 Dec). The map below drives the real crow rig
-- (NullcrowRig: no Crest bone, so the lid narrowing rides the head, which the profile drives and composes).
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	Eyes = { { "Head", 0.4 } }, -- NullcrowRig has no eye, lid or crest bone; the narrowing is a small extra head dip
	WingL = { { "WingL", 1 } }, -- the wrist inherits
	WingR = { { "WingR", 1 } },
	Tail = { { "TailFan", 1 } },
	FootL = { { "LegL", 1 } },
	FootR = { { "LegR", 1 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", Eyes = "Head", WingL = "WingL", WingR = "WingR", Tail = "Tail", FootL = "FootL", FootR = "FootR" }
local GROUP_ORDER = { "Body", "Head", "WingL", "WingR", "Tail", "FootL", "FootR" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- zone id -> null zone film { footprint, plantedAt, expiresAt, floorY, parts }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, zones = 0, nullPulses = 0, greyed = 0, hiddenFrames = 0,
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
	folder = Workspace:FindFirstChild("NullcrowFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "NullcrowFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The crow performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the wings (a backhand flick of WingR on beat 1, WingL on beat 2, both
-- wings flared with a hop on the finisher) with a Head jab; E the feet (it glides low, wings spread flat, and both
-- feet rake forward at the release, Tail fanned as a rudder); F the body (it banks hard, the left wing dragging low and
-- the right high); R the head (it hops to a perch, lands and looks straight up, wings half open); Q the wings (they
-- spread and keep spreading, shivering, the head lifts and the eyes narrow; at the collapse the wings snap shut and the
-- body crouches, then rises as the ring slams out).
local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.25, E + 0.35) -- everything eases back to rest over the tail's end
	local function wings(l, r, yawL, yawR)
		out.WingL = CFrame.Angles(0, rad(yawL or 0), rad(-l)) -- NullcrowRig: WingL rises with -Z roll
		out.WingR = CFrame.Angles(0, rad(yawR or 0), rad(r)) -- WingR rises with +Z roll
	end
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.02))
		local flick = ramp(t, R - 0.02, C + 0.03) * settle
		local hop = math.sin(math.pi * math.clamp((t - W) / math.max(0.1, C + 0.15 - W), 0, 1))
		if beat == 1 then
			wings(10 * load, 30 * load + 60 * flick, 0, -40 * load + 50 * flick)
			out.Body = ang(0, 14 * load - 22 * flick, 0)
			out.Head = pitch(-10 * load + 8 * flick) * ang(0, -10 * flick, 0)
		elseif beat == 2 then
			wings(30 * load + 60 * flick, 10 * load, 40 * load - 50 * flick, 0)
			out.Body = ang(0, -14 * load + 22 * flick, 0)
			out.Head = pitch(10 * load - 16 * flick)
		else
			wings(-10 * load + 75 * flick, -10 * load + 75 * flick, 0, 0)
			out.Body = CFrame.new(0, 1.4 * hop, 0) * pitch(12 * load - 16 * flick)
			out.Head = pitch(-14 * load + 18 * flick)
			out.Tail = ang(25 * flick, 0, 0)
		end
		out.FootL, out.FootR = pitch(-12 * load), pitch(-12 * load)
	elseif slot == "E" then
		local spread = ramp(t, W, R - 0.1) * settle
		local rake = ramp(t, R - 0.05, R + 0.08) * (1 - ramp(t, C + 0.5, C + 0.9))
		local glide = math.sin((t - W) * 6) * spread
		wings(55 * spread + 6 * glide, 55 * spread - 6 * glide, -10 * spread, 10 * spread)
		out.Body = CFrame.new(0, -0.5 * spread, 0) * pitch(-16 * spread + 6 * rake)
		out.FootL, out.FootR = pitch(-25 * spread + 70 * rake), pitch(-25 * spread + 70 * rake)
		out.Head = pitch(8 * spread - 6 * rake)
		out.Tail = ang(-10 * spread, 0, 0) * CFrame.Angles(0, 0, rad(12 * glide))
	elseif slot == "F" then
		local climb = ramp(t, W, R) * (1 - ramp(t, R, R + 0.15))
		local bank = ramp(t, R - 0.1, R + 0.1) * (1 - ramp(t, C + 0.35, C + 0.7))
		wings(60 * climb - 25 * bank, 60 * climb + 70 * bank)
		out.Body = CFrame.new(0, 0.8 * climb, 0) * pitch(20 * climb - 12 * bank) * CFrame.Angles(0, 0, rad(-34 * bank))
		out.Head = pitch(-10 * climb + 6 * bank) * ang(0, 14 * bank, 0)
		out.Tail = ang(-15 * bank, 20 * bank, 0)
		out.FootL, out.FootR = pitch(-40 * (climb + bank)), pitch(-40 * (climb + bank))
	elseif slot == "R" then
		local hop = ramp(t, W, W + (R - W) * 0.5) * (1 - ramp(t, W + (R - W) * 0.5, R - 0.02))
		local look = ramp(t, R - 0.08, R + 0.05) * settle
		wings(45 * hop + 30 * look, 45 * hop + 30 * look)
		out.Body = CFrame.new(0, 1.2 * hop - 0.3 * look, 0) * pitch(-10 * hop + 10 * look)
		out.Head = pitch(45 * look)
		out.Eyes = pitch(-10 * look)
		out.FootL, out.FootR = pitch(-30 * hop + 10 * look), pitch(-30 * hop + 10 * look)
		out.Tail = ang(-20 * look, 0, 0)
	elseif slot == "Q" then
		local parts = cast.parts or {}
		local fold = (parts[2] and type(parts[2].at) == "number" and parts[2].at) or (C + 1.0)
		local slam = (parts[3] and type(parts[3].at) == "number" and parts[3].at) or (C + 1.3)
		local spread = ramp(t, W, R - 0.2) * (1 - ramp(t, fold - 0.12, fold + 0.06))
		local more = ramp(t, R - 0.2, fold - 0.12) * (1 - ramp(t, fold - 0.12, fold + 0.06))
		local shiver = math.sin(t * 38) * 3 * more
		local crouch = ramp(t, fold - 0.12, fold + 0.06) * (1 - ramp(t, slam - 0.05, slam + 0.1))
		local rise = ramp(t, slam - 0.05, slam + 0.1) * settle
		wings(70 * spread + 18 * more + shiver - 12 * crouch + 40 * rise, 70 * spread + 18 * more - shiver - 12 * crouch + 40 * rise)
		out.Body = CFrame.new(0, 0.6 * spread - 0.6 * crouch + 0.8 * rise, 0) * pitch(14 * spread - 10 * crouch)
		out.Head = pitch(24 * spread - 18 * crouch + 10 * rise)
		out.Eyes = pitch(-12 * more)
		out.Tail = ang(30 * spread - 20 * crouch, 0, 0)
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

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Soft-hero helpers, feathers, wings and floor film (E05: no beast forms; the template's form system is removed)
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- The cast's soft field (shadow, ash and graphite dust on the shared helper), or nil when the helper is missing. Call it
-- before the move adds any element: elements run last-added first, so the flush added here runs after every layer.
local function softField(cast)
	if cast.soft == nil then
		cast.soft = false
		if Soft and (not Soft.Ready or Soft.Ready()) then
			local floorY = cast.floorY
			local ok, field = pcall(Soft.New, {
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E05] soft: " .. tostring(err))
				end,
			})
			if ok and field then
				cast.soft = field
				table.insert(cast.elements, function(t)
					Soft.Flush(cast.soft, t)
					return t < cast.k.tailUntil + 0.1
				end)
			end
		end
	end
	return cast.soft or nil
end

-- A soft lobe token (or nil without the helper). style: a Soft style table; key: a group key for separate bodies.
local function lobe(cast, colour, hot, style, key)
	local field = softField(cast)
	if not field then
		return nil
	end
	local ok, tok = pcall(Soft.Lobe, field, colour, hot or false, nil, style, key)
	return if ok then tok else nil
end

local function placeLobe(tok, pos, radius, alpha)
	if tok then
		pcall(Soft.Place, tok, pos, radius, alpha)
	end
end

local LINE_SETTINGS = { bodyTaper = 1, overlap = 0.1, bodySolid = 0.9, bodyBrightness = 1.6, bodyCore = 1 / 1.7 }

-- The cast's line set (pinlight strokes, hatch lines, rings), or nil without the helper.
local function lineSet(cast, colour)
	cast.lines = cast.lines or {}
	local key = tostring(colour)
	if cast.lines[key] == nil then
		cast.lines[key] = false
		if Line then
			local floorY = cast.floorY
			local ok, set = pcall(Line.New, {
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				colour = colour,
				library = "Energy",
				strip = "BeamStrip", -- straight light lines (L02): the jag strip reads as lightning
				settings = LINE_SETTINGS,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E05] line: " .. tostring(err))
				end,
			})
			if ok and set then
				cast.lines[key] = set
			end
		end
	end
	return cast.lines[key] or nil
end

-- A straight light line (one body leg on the shared BeamStrip; L02's settings) or nil.
local function newLine(cast, colour, body)
	local set = lineSet(cast, colour)
	if not set then
		return nil
	end
	local ok, bolt = pcall(Line.Bolt, set, { body = body or 1, bodyLegs = 1, forks = 0 })
	return if ok then bolt else nil
end

local function poseLine(bolt, a, b, width, alpha, t)
	if bolt then
		pcall(Line.Pose, bolt, a, b, { alpha = alpha, width = width, body = width * 0.8, amp = 0, kink = 0, grow = 1, t = t })
	end
end

local function hideLine(bolt)
	if bolt then
		pcall(Line.Hide, bolt)
	end
end

-- A polyline (ring, talon edge, crack) of `n` legs, or nil.
local function newPath(cast, colour, n, width)
	local set = lineSet(cast, colour)
	if not set or not Line.Path then
		return nil
	end
	local ok, path = pcall(Line.Path, set, n, { width = width })
	return if ok then path else nil
end

local function posePath(path, points, width, alpha)
	if path then
		pcall(Line.PosePath, path, points, { alpha = alpha, width = width })
	end
end

-- Pinlight orbs (the Q's two eyes, the collapse point): a Neon SphereShell body, a white core and a glow sheet.
local function orbSet(cast)
	if cast.orbs == nil then
		cast.orbs = false
		if Orb then
			local ok, set = pcall(Orb.New, {
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				colour = ART.lamp,
				core = ART.pin, -- lead 11 Dec: pale pinlight small core, blue only as halo/rim
				onError = function(err)
					warn("[E05] orb: " .. tostring(err))
				end,
			})
			if ok and set then
				cast.orbs = set
			end
		end
	end
	return cast.orbs or nil
end

-- One feather (FeatherBlade, energy kind: Neon) with its outline shell in `rim` (the pencil line of the drawing).
local function feather(cast, colour, rim)
	return acquire(cast, "FeatherBlade", { material = Enum.Material.Neon, color = colour, transparency = 0, outline = true,
		outlineColor = rim or ART.pin, size = Vector3.new(0.34, 1, 0.1) })
end

-- Grey an enemy model on this client for `duration` (R: everything inside loses its colour and its glow).
local greyed = setmetatable({}, { __mode = "k" }) -- model -> { hl, untilAt }
local function greyEnemy(model, untilAt)
	if not model then
		return
	end
	local g = greyed[model]
	if not g then
		local hl = Instance.new("Highlight")
		hl.Name = "NullcrowGrey"
		hl.FillColor = ART.grey
		hl.FillTransparency = 0.12
		hl.OutlineColor = ART.pin
		hl.OutlineTransparency = 0.35
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Adornee = model
		hl.Parent = model
		g = { hl = hl }
		greyed[model] = g
		stats.greyed += 1
	end
	g.untilAt = math.max(g.untilAt or 0, untilAt)
end

local function stepGreyed(now)
	for model, g in greyed do
		local left = g.untilAt - now
		if left <= 0 or not model.Parent then
			if g.hl then
				g.hl:Destroy()
			end
			greyed[model] = nil
		elseif g.hl then
			local a = math.clamp(left / 0.4, 0, 1)
			g.hl.FillTransparency = 1 - 0.88 * a
			g.hl.OutlineTransparency = 1 - 0.65 * a
		end
	end
end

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

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Nullcrow pieces: feathers and wings, scratches, floor film
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- Pose a feather: root point, axis (unit, root -> tip), face normal (unit; the vane's -Z faces it), length, alpha.
local function placeFeather(h, root, axis, face, len, width, alpha)
	if not h then
		return
	end
	if len <= 0.05 or alpha <= 0.01 then
		hide(h)
		return
	end
	local y = axis.Unit
	local z = -face
	z = (z - y * z:Dot(y))
	if z.Magnitude < 1e-3 then
		z = y:Cross(Vector3.xAxis)
	end
	z = z.Unit
	local x = y:Cross(z).Unit
	h:SetSize(Vector3.new(len * 0.34 * (width or 1), len, math.max(0.2, len * 0.06)))
	h:PivotTo(CFrame.fromMatrix(root, x, y, z))
	h:SetTransparency(1 - alpha)
end

-- A wing: `n` feathers alternating charcoal and slate with pinlight rims (the crow's pencil-drawn pinion).
local function newWing(cast, n, rim, cores)
	local w = { feathers = {} }
	for i = 1, n do
		local h = feather(cast, if i % 2 == 0 then ART.saturated else ART.shadow, rim)
		if h then
			local hot = nil
			if cores and i % 2 == 0 then
				-- the white-hot shaft: a narrow pinlight vane in front of the slate vane (a core, never the whole feather)
				hot = acquire(cast, "FeatherBlade", { material = Enum.Material.Neon, color = ART.pin, transparency = 0, outline = false,
					size = Vector3.new(0.1, 1, 0.1) })
			end
			table.insert(w.feathers, { h = h, hot = hot, u = if n > 1 then (i - 1) / (n - 1) else 1 })
		end
	end
	return w
end

-- Pose a wing in the frame `out` (lateral, away from the body), `up`, `fwd` (toward the camera side): spread s 0..1
-- (0 folded back and down, 1 fanned from down-in to out-and-up), arm length, primary length, tip curl toward fwd
-- (degrees), alpha. The outermost feather is the longest.
local function poseWing(w, shoulder, out, up, fwd, s, arm, primary, curl, alpha)
	for _, f in w.feathers do
		local u = f.u
		local root = shoulder + out * (arm * s * (0.12 + 0.88 * u)) + up * (arm * 0.3 * s * u)
		local theta = rad(-150 + ((-95 + 120 * u) + 150) * s)
		local v = out * math.cos(theta) + up * math.sin(theta)
		local c = rad((curl or 0) * u * s)
		v = (v * math.cos(c) + fwd * math.sin(c)).Unit
		local len = primary * (0.45 + 0.55 * u ^ 0.7) * (0.3 + 0.7 * s)
		placeFeather(f.h, root, v, fwd, len, 1, alpha)
		if f.hot then
			placeFeather(f.hot, root + fwd * math.max(0.3, len * 0.03) + v * (len * 0.06), v, fwd, len * 0.86, 0.2, alpha)
		end
	end
end

local function hideWing(w)
	for _, f in w.feathers do
		hide(f.h)
		hide(f.hot)
	end
end

-- Floor film (graphite): flat slabs under 0.6 thick are floor art (plainFloorShare, owner 3 Dec). Returns specs
-- { cf, size, shape } covering a footprint (disc, lane, fan, path; multi recurses) on floor height y.
local FILM = 0.2
local function filmSpecs(fp, y, list, slices)
	list = list or {}
	if type(fp) ~= "table" then
		return list
	end
	local kind = fp.kind
	local o = typeof(fp.origin) == "Vector3" and Vector3.new(fp.origin.X, y + FILM * 0.5 + 0.05, fp.origin.Z) or nil
	local d = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction) or -Vector3.zAxis
	if kind == "multi" then
		for _, part in fp.parts or {} do
			filmSpecs(part, y, list, slices)
		end
	elseif not o then
		return list
	elseif kind == "disc" or kind == "ring" then
		local r = fp.radius or fp.outer or 16
		table.insert(list, { cf = CFrame.new(o) * CFrame.Angles(0, 0, rad(90)), size = Vector3.new(FILM, r * 2, r * 2), shape = "disc" })
	elseif kind == "lane" then
		local len, wid = fp.length or 50, fp.width or 16
		table.insert(list, { cf = look(o + d * (len * 0.5), d), size = Vector3.new(wid, FILM, len), shape = "block" })
	elseif kind == "fan" then
		local r = fp.radius or 24
		local half = rad((fp.angle or 120) * 0.5)
		local n = slices or 6
		for i = 1, n do
			local a = -half + (i - 0.5) / n * half * 2
			local sd = turnFlat(d, math.deg(a))
			local w = 2 * r * math.tan(half / n) * 0.92 -- inside the arc (law 10)
			local r0 = math.min(r * 0.5, (w * 0.5) / math.tan(math.max(rad(2), half / n)))
			local len = math.max(0.5, r - r0)
			table.insert(list, { cf = look(o + sd * (r0 + len * 0.5), sd), size = Vector3.new(w, FILM, len), shape = "block" })
		end
	elseif kind == "path" and type(fp.points) == "table" then
		local wid = fp.width or 16
		for i = 1, #fp.points - 1 do
			local a, b = fp.points[i], fp.points[i + 1]
			local seg = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if seg.Magnitude > 0.1 then
				local mid = Vector3.new((a.X + b.X) * 0.5, o.Y, (a.Z + b.Z) * 0.5)
				table.insert(list, { cf = look(mid, seg), size = Vector3.new(wid, FILM, seg.Magnitude + 0.5), shape = "block" })
			end
		end
	end
	return list
end

-- A lit pool mesh with its outline shell in `rim` (pinlight rims draw the pencil line; charcoal for the dark shell).
local function lit(cast, name, colour, size, rim)
	return acquire(cast, name, { material = Enum.Material.Neon, color = colour, transparency = 0, outline = rim ~= false,
		outlineColor = if rim then rim else ART.dark, size = size })
end

-- A solid dark core (brick kind, SmoothPlastic): the middle of a soft shadow body.
local function core(cast, name, size)
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0, outline = false, size = size })
end

-- A grey talon scratch (ClawCut3: three parallel diagonal cuts): pinlight cuts in front of slate cuts with a charcoal
-- haze behind. pose(t) returns pos (centre), face (unit toward the viewer side), roll (deg), scale, fade, alive.
local function scratch(cast, w, h, pose)
	local size = Vector3.new(w, h, 0.5)
	local body = lit(cast, "ClawCut3", ART.saturated, size, ART.dark)
	local hot = acquire(cast, "ClawCut3", { material = Enum.Material.Neon, color = ART.lamp, transparency = 0, outline = false, size = size * 0.86 })
	local back = qualityOf(cast) ~= "Reduced" and haze(cast, "ClawCut3", size * 1.18) or nil
	local pinCore = acquire(cast, "ClawCut3", { material = Enum.Material.Neon, color = ART.pin, transparency = 0, outline = false, size = size * 0.5 })
	element(cast, function(t)
		local pos, face, roll, s, fade, alive = pose(t)
		if not pos or (s or 0) <= 0.02 or (fade or 0) <= 0 then
			hide(body)
			hide(hot)
			hide(back)
			hide(pinCore)
			return alive ~= false
		end
		local cf = CFrame.lookAt(pos, pos + face) * CFrame.Angles(0, 0, rad(roll))
		if body then
			body:SetSize(Vector3.new(w * s, h * s, 0.5))
			body:PivotTo(cf)
			body:SetTransparency(1 - fade)
		end
		if hot then
			hot:SetSize(Vector3.new(w * 0.86 * s, h * 0.86 * s, 0.4))
			hot:PivotTo(cf * CFrame.new(0, 0, -0.35))
			hot:SetTransparency(1 - fade)
		end
		if pinCore then
			pinCore:SetSize(Vector3.new(w * 0.5 * s, h * 0.5 * s, 0.3))
			pinCore:PivotTo(cf * CFrame.new(0, 0, -0.6))
			pinCore:SetTransparency(1 - fade)
		end
		if back then
			back:SetSize(Vector3.new(w * 1.18 * s, h * 1.18 * s, 0.6))
			back:PivotTo(cf * CFrame.new(0, 0, 0.7))
			back:SetTransparency(1 - 0.5 * fade)
		end
		return alive ~= false
	end)
end

-- A face direction toward the camera from `pos`, turned `turn` degrees off it (never dead camera-facing).
local function faceCam(pos, turn)
	local toCam = unitFlat(cameraPos() - pos)
	return turnFlat(toCam, turn or 0)
end

-- Shadow gathering at the cast socket (the pet's CastOrigin or the avatar's hand) from `from` to `to`: two charcoal
-- smoke lobes that follow the socket every frame (attached layer).
local HAND_STYLE = { name = "hand", fill = 6, life = 0.8, rise = 0.1 }
local function handShadow(cast, from, to)
	local toks = { lobe(cast, ART.dark, false, HAND_STYLE), lobe(cast, ART.deep, false, HAND_STYLE) }
	element(cast, function(t)
		local a = ramp(t, from, from + 0.12) * (1 - ramp(t, to - 0.1, to))
		if a > 0.02 then
			local p = socketOf(cast)
			placeLobe(toks[1], p, 1.4 + 0.8 * a, 0.9 * a)
			placeLobe(toks[2], p + UP * 0.8, 1.0 + 0.6 * a, 0.7 * a)
		end
		return t < to
	end)
end

local M = {}

-- ── M1 Rook scratch: three talon flicks, each a grey scratch 10 tall (finisher a crossed pair 13 tall) ──────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C }
	local o = Vector3.new((fp.origin or cast.casterFloor).X, cast.floorY, (fp.origin or cast.casterFloor).Z)
	softField(cast)
	if cast.casterKind ~= "pet" then
		handShadow(cast, W, C + 0.1)
	end
	if beat == 1 then
		-- A rising backhand scratch thrown across the F-S fan to 0.7 of its radius, slanted up to the right.
		local r = (fp.radius or 21.6) * 0.5
		scratch(cast, 13.5, 18, function(t)
			if t < C - 0.03 then
				return nil, dir, 0, 0, 0, true
			end
			local a = lin(t, C - 0.03, C + 0.12)
			local fade = 1 - lin(t, C + 0.2, C + 0.42)
			local p = o + dir * (3 + (r - 3) * smooth(a)) + UP * 8
			return p, faceCam(p, 25), 28, 0.55 + 0.45 * outBack(math.min(1, a * 1.5)), fade, t < E
		end)
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = o + dir * 5 + UP * 5, size = 9, color = { emissive = ART.core } })
			speciesBurst(cast, "FeatherShed", { at = o + dir * (r * 0.8) + UP * 6, size = 18, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	elseif beat == 2 then
		-- A down-cut scratch riding the short lane's sweep front, slanted down to the right.
		local len = fp.length or 45
		scratch(cast, 13.5, 18, function(t)
			if t < C - 0.02 then
				return nil, dir, 0, 0, 0, true
			end
			local u = lin(t, p1.at, p1.endsAt or C)
			local fade = 1 - lin(t, (p1.endsAt or C) + 0.05, (p1.endsAt or C) + 0.3)
			local p = o + dir * (4 + (len * 0.45 - 4) * smooth(u)) + UP * 8
			return p, faceCam(p, -25), -32, 0.55 + 0.45 * outBack(lin(t, C - 0.02, C + 0.06)), fade, t < E
		end)
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = o + dir * 5 + UP * 5, size = 8, color = { emissive = ART.core } })
			speciesBurst(cast, "FeatherShed", { at = o + dir * (len * 0.5) + UP * 6, size = 18, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	else
		-- The finisher: both talons cross, a pair of scratches 13 tall crossed as an X flying out across the F-M fan,
		-- shadow torn off behind them (ShadowRake), a charcoal ring on the floor.
		local r = (fp.radius or 27.2) * 0.45
		for _, roll in { 38, -38 } do
			scratch(cast, 16, 21, function(t)
				if t < C - 0.04 then
					return nil, dir, 0, 0, 0, true
				end
				local a = lin(t, C - 0.04, C + 0.14)
				local fade = 1 - lin(t, C + 0.26, C + 0.52)
				local p = o + dir * (4 + (r - 4) * smooth(a)) + UP * 10
				return p, faceCam(p, 20), roll, 0.5 + 0.5 * outBack(a), fade, t < E
			end)
		end
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = o + dir * 6 + UP * 7, size = 12, color = { emissive = ART.core } })
			speciesBurst(cast, "ShadowRake", { at = o + dir * (r * 0.7) + UP * 4, size = 34, direction = dir, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SkidDust" })
			burst(cast, "Impact", "ShockRingGround", { at = o + dir * 3, size = r * 2, color = { emissive = ART.deep, dark = ART.dark } })
		end)
	end
end

-- ── E Shadow Talons: a low glide; three shadow talons 60 long rake the lane, leave furrows, which erupt ─────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local rake = parts[1] or { at = C, endsAt = C + 0.45, footprint = cast.fp }
	local erupt = parts[2] or { at = C + 0.65 }
	local fp = rake.footprint or {}
	local o = typeof(fp.origin) == "Vector3" and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or cast.casterFloor
	local lane = fp.length or 95
	local half = (fp.width or 26) * 0.5
	local reduced = qualityOf(cast) == "Reduced"
	local rgt = right(dir)
	local soft = softField(cast)
	local L, H, T = 60, 26, 7 -- talon length, height, thickness (the roster's 60; E slot 24+)
	local AHEAD = 14 -- the talon bases start 14 ahead of the lane start: the follow camera (24 behind, dash 30) stays behind them
	local travel = lane - L * 0.88 - 3 - AHEAD -- the base slides so the hooked tip ends inside the lane end
	local rakeEnd = rake.endsAt or (rake.at + 0.45)
	if cast.casterKind ~= "pet" then
		handShadow(cast, W, R + 0.1)
	end
	-- Where talon i's base is at time t (floor point) and its yaw off the lane (the swing in from the side).
	local function baseAt(i, t)
		local u = smooth(lin(t, rake.at, rakeEnd))
		local lateral = i * math.min(6.5, half - 6)
		return o + rgt * lateral + dir * (AHEAD + travel * u)
	end
	local talons = {}
	for i = -1, 1 do
		local tl = {
			i = i,
			body = lit(cast, "ClawHook", ART.shadow, Vector3.new(L, H, T), ART.pin),
			edge = lit(cast, "ClawHook", ART.saturated, Vector3.new(L * 0.96, H * 0.9, T * 0.5), false),
			furrow = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.dark),
			seam = newLine(cast, ART.core, 0.7),
			wake = {},
		}
		for j = 1, (if reduced then 2 else 4) do
			table.insert(tl.wake, lobe(cast, ART.dark, false, { name = "talonWake", fill = 8, life = 1.0, rise = 0.08 }, "t" .. i))
		end
		table.insert(talons, tl)
	end
	element(cast, function(t)
		local show = ramp(t, W + 0.3, R - 0.1)
		local fade = 1 - lin(t, erupt.at + 0.05, erupt.at + 0.35)
		for _, tl in talons do
			local i = tl.i
			if show <= 0.02 or fade <= 0 then
				hide(tl.body)
				hide(tl.edge)
			else
				-- Wind-up: the talons rise beside the caster, swung 40 deg off the lane and lifted; at the release they
				-- slam down onto the lane start and straighten; then the base slides with the rake front.
				local slam = smooth(lin(t, R - 0.12, R + 0.02))
				local yaw = (1 - slam) * (40 + 8 * i)
				local lift = (1 - slam) * 10
				local roll = i * 18 + (1 - slam) * 12
				local s = (0.45 + 0.55 * show) * (0.6 + 0.4 * slam)
				local base = baseAt(i, t) + UP * lift
				local fwd = turnFlat(dir, yaw)
				local side = right(fwd)
				local up = (UP * math.cos(rad(roll)) + side * math.sin(rad(roll))).Unit
				local cf = CFrame.fromMatrix(base, fwd, up, fwd:Cross(up))
				-- camClear (lead, 11 Dec): after the dash the follow camera sits a few studs behind the talon bases, so a
				-- talon whose box is within 6 studs of the camera is all but gone (its outline drops out with it) and
				-- reaches full strength only from 16: the mobs and the lane edge stay readable between and through them.
				local cam = cameraPos()
				local rel = cf:PointToObjectSpace(cam) -- talon frame: X along the talon, Y up, Z across
				local nearest = Vector3.new(clamp(rel.X, 0, L * s), clamp(rel.Y, 0, H * s), clamp(rel.Z, -T * s * 0.5, T * s * 0.5))
				local clear = math.max(0.03, lin((rel - nearest).Magnitude, 6, 16))
				local vis = fade * clear
				if tl.body then
					tl.body:SetSize(Vector3.new(L * s, H * s, T * s))
					tl.body:PivotTo(cf)
					tl.body:SetTransparency(1 - vis)
				end
				if tl.edge then
					tl.edge:SetSize(Vector3.new(L * 0.96 * s, H * 0.9 * s, T * 0.5 * s))
					tl.edge:PivotTo(cf * CFrame.new(0.6 * s, -0.4 * s, 0))
					tl.edge:SetTransparency(1 - vis)
				end
				-- shadow torn off the talon's back half (soft wake), cleared from the camera the same way
				for j, tok in tl.wake do
					local f = (j - 0.5) / #tl.wake
					local wp = base + fwd * (L * (0.05 + 0.45 * f) * s) + up * (H * (0.25 + 0.45 * f) * s)
					local wc = lin((cam - wp).Magnitude, 12, 22)
					placeLobe(tok, wp, 3.2 * s, 0.85 * fade * slam * wc)
				end
			end
			-- The furrow: from the lane start to the tip's floor point, growing with the rake; it stays until the tail.
			local grow = lin(t, R - 0.02, rakeEnd)
			local ff = 1 - lin(t, E - 0.5, E)
			local tip = baseAt(i, t) + dir * (L * 0.85)
			local a = o + rgt * (i * math.min(6.5, half - 6))
			local len = math.max(0, (tip - a):Dot(dir)) * math.min(1, grow * 1.2)
			if tl.furrow then
				if len <= 0.5 or ff <= 0 then
					tl.furrow.CFrame = PARK
				else
					tl.furrow.Size = Vector3.new(3, 0.25, len)
					tl.furrow.CFrame = look(a + dir * (len * 0.5) + UP * 0.18, dir)
					tl.furrow.Transparency = 1 - 0.85 * ff
				end
			end
			if tl.seam then
				if len <= 0.5 or ff <= 0 then
					hideLine(tl.seam)
				else
					local hot = 1 - lin(t, rakeEnd, rakeEnd + 0.4) + spike(t, erupt.at, 0.04, 0.3)
					poseLine(tl.seam, a + UP * 0.45, a + dir * len + UP * 0.45, 0.5 + 0.5 * math.min(1, hot), ff * (0.45 + 0.55 * math.min(1, hot)), t)
				end
			end
		end
		return t < E
	end)
	-- Niagara: shadow torn off each talon tip along the rake (path), sparks at the slam (source).
	for _, frac in { 0, 0.5 } do
		at(cast, rake.at + (rakeEnd - rake.at) * frac, function()
			for i = -1, 1, (if reduced then 2 else 1) do
				local tip = baseAt(i, clockOf(cast)) + dir * (L * 0.7)
				speciesBurst(cast, "ShadowRake", { at = tip + UP * 3, size = 24, direction = dir, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SkidDust" })
			end
		end)
	end
	at(cast, R, function()
		burst(cast, "Impact", "ImpactFlash", { at = o + dir * 6 + UP * 4, size = 16, color = { emissive = ART.core } })
	end)
	-- Tier 2 second set piece: the furrows snap shut and throw up a shadow wall 12 tall along each one.
	local wall = {}
	if soft then
		for i = -1, 1 do
			for j = 1, (if reduced then 3 else 6) do
				table.insert(wall, { tok = lobe(cast, ART.dark, false, { name = "shadowWall", fill = 8, life = 1.1, rise = 0.15 }, "w" .. i), i = i, f = (j - 0.5) / (if reduced then 3 else 6) })
			end
		end
	end
	local wallCore = {}
	for i = -1, 1 do
		wallCore[i] = lit(cast, "Menhir", ART.dark, Vector3.new(2.4, 9, 30), ART.pin)
	end
	-- The walls start WALL0 past the lane start (20 past the talon bases): the follow camera never sits beside a wall.
	local WALL0 = AHEAD + 20
	local span = math.max(10, AHEAD + travel + L * 0.85 - WALL0)
	element(cast, function(t)
		local up = smooth(lin(t, erupt.at - 0.05, erupt.at + 0.12)) * (1 - lin(t, erupt.at + 0.5, E - 0.1))
		for _, w in wall do
			local a = o + rgt * (w.i * math.min(6.5, half - 6))
			local p = a + dir * (WALL0 + span * w.f) + UP * (2 + 8 * up)
			placeLobe(w.tok, p, 3 + 2.5 * up, 0.9 * up)
		end
		for i = -1, 1 do
			local h = wallCore[i]
			if h then
				if up <= 0.02 then
					hide(h)
				else
					local a = o + rgt * (i * math.min(6.5, half - 6))
					h:SetSize(Vector3.new(2.4, 9 * up, span * 0.9))
					h:PivotTo(look(a + dir * (WALL0 + span * 0.5), dir))
				end
			end
		end
		return t < E
	end)
	at(cast, erupt.at, function()
		for i = -1, 1, (if reduced then 2 else 1) do
			local a = o + rgt * (i * math.min(6.5, half - 6))
			speciesBurst(cast, "NullDrop", { at = a + dir * (lane * 0.45), size = 40, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		end
		burst(cast, "Impact", "DustSkirt", { at = o + dir * (lane * 0.5), size = half * 2, color = { dark = ART.dark, emissive = ART.deep } })
	end)
end

-- ── F Barbed glide: it banks and drags one wing; a curtain of grey feathers falls along its path ──────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local mv = type(k.movement) == "table" and k.movement or {}
	local fp = cast.fp or {}
	local from = typeof(mv.from) == "Vector3" and Vector3.new(mv.from.X, cast.floorY, mv.from.Z) or cast.casterFloor
	local to = typeof(mv.to) == "Vector3" and Vector3.new(mv.to.X, cast.floorY, mv.to.Z) or (from + dir * 60)
	local pathLen = math.max(1, (to - from).Magnitude)
	local ms, mf = mv.start or R, mv.finish or C
	local half = (fp.width or 18) * 0.5
	local rgt = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local rng = rngFor(cast, 31)
	softField(cast)
	local side = -(half - 3.5) -- the dragged (left) wing's side of the path
	-- The curtain: feathers loosed as the caster passes, hanging 5-17 up, falling and tumbling (hero, 12+ tall).
	local n = if reduced then 10 else 26
	local feathers = {}
	for j = 1, n do
		local along = (j - 0.5) / n * pathLen
		table.insert(feathers, {
			h = feather(cast, if j % 3 == 0 then ART.complement elseif j % 2 == 0 then ART.saturated else ART.shadow, ART.pin),
			hot = acquire(cast, "FeatherBlade", { material = Enum.Material.Neon, color = ART.pin, transparency = 0, outline = false, size = Vector3.new(0.2, 1, 0.1) }),
			along = along,
			x = side + rng:NextNumber(-3, 3),
			y0 = rng:NextNumber(5, 15),
			len = rng:NextNumber(5, 8),
			born = ms + (mf - ms) * along / pathLen,
			spin = rng:NextNumber(-3, 3),
			sway = rng:NextNumber(0, math.pi * 2),
		})
	end
	element(cast, function(t)
		for _, f in feathers do
			local age = t - f.born
			local fade = 1 - lin(t, math.max(f.born + 0.9, E - 0.5), E)
			if age < 0 or fade <= 0 then
				hide(f.h)
				hide(f.hot)
			else
				local drop = math.min(f.y0 - 0.5, age * 3.2)
				local p = from + dir * f.along + rgt * (f.x + 1.2 * math.sin(f.sway + age * 3)) + UP * (f.y0 - drop)
				local axis = (UP * math.cos(f.sway + age * f.spin) + dir * math.sin(f.sway + age * f.spin) * 0.6 + rgt * 0.3).Unit
				local s = outBack(lin(age, 0, 0.12))
				local near = lin((p - cameraPos()).Magnitude, 9, 17) -- the camera never stands inside the curtain
				placeFeather(f.h, p, axis, faceCam(p, 30), f.len * s, 1, fade * near)
				if f.hot then
					local fc = faceCam(p, 30)
					placeFeather(f.hot, p + fc * 0.15 + axis * (f.len * s * 0.04), axis, fc, f.len * s * 0.86, 0.2, fade * near)
				end
			end
		end
		return t < E
	end)
	-- The dragged wing's streak: a charcoal furrow on the floor along the left edge, a pinlight seam that cools.
	local streak = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.dark)
	local seam = newLine(cast, ART.core, 0.6)
	element(cast, function(t)
		local u = lin(t, ms, mf)
		local ff = 1 - lin(t, E - 0.45, E)
		local len = pathLen * u
		local a = from + rgt * side
		if len <= 0.5 or ff <= 0 then
			if streak then
				streak.CFrame = PARK
			end
			hideLine(seam)
		else
			if streak then
				streak.Size = Vector3.new(2.2, 0.25, len)
				streak.CFrame = look(a + dir * (len * 0.5) + UP * 0.18, dir)
				streak.Transparency = 1 - 0.85 * ff
			end
			local hot = 1 - lin(t, mf, mf + 0.5)
			poseLine(seam, a + UP * 0.45, a + dir * len + UP * 0.45, 0.4 + 0.4 * hot, ff * (0.4 + 0.6 * hot), t)
		end
		return t < E
	end)
	-- Niagara: FeatherShed loops along the curtain as the caster passes (path), NullDrop where it lands (contact).
	local loops = if reduced then 1 else 3
	for j = 1, loops do
		local frac = (j - 0.5) / loops
		at(cast, ms + (mf - ms) * frac, function()
			speciesBurst(cast, "FeatherShed", { at = from + dir * (pathLen * frac) + rgt * side + UP * 10, size = 34,
				loopFor = math.max(0.3, E - 0.3 - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	end
	at(cast, mf, function()
		speciesBurst(cast, "NullDrop", { at = to, size = 30, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
	end)
	-- Avatar casts: a shadow wing drags from the hand side (the pet drags its own wing, performPet).
	if cast.casterKind ~= "pet" then
		local wing = newWing(cast, if reduced then 4 else 7, ART.pin)
		element(cast, function(t)
			local a = ramp(t, W + 0.05, R) * (1 - ramp(t, mf + 0.1, mf + 0.4))
			if a <= 0.02 then
				hideWing(wing)
			else
				local p = socketOf(cast)
				poseWing(wing, p, -rgt, (UP * 0.5 - rgt * 0.2).Unit, -dir, 0.8 * a, 3, 9, 20, a)
			end
			return t < E
		end)
	end
end

-- ── R Gloam perch: it lands and looks up; a column of grey 40 tall drops over the disc ──────────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local fp = cast.fp or {}
	local centre = typeof(fp.origin) == "Vector3" and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or (cast.casterFloor + cast.dir * 22)
	local radius = fp.radius or 22
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local H = 40
	local ringR = radius * 0.78
	if cast.casterKind ~= "pet" then
		handShadow(cast, W, C)
	end
	-- Hatch bars on the rim (graphite pencil strokes): the arc facing the camera (within 55 deg of it) is left out so
	-- the camera always looks into the column from outside, never through a bar.
	local camDir = unitFlat(cameraPos() - centre)
	local n = if reduced then 13 else 18
	local bars = {}
	for i = 1, n do
		local a = (i - 0.5) / n * math.pi * 2
		local d = Vector3.new(math.cos(a), 0, math.sin(a))
		if d:Dot(camDir) < math.cos(rad(55)) then
			local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Metal, color = if i % 2 == 0 then ART.deep else ART.grey,
				transparency = 0, outline = true, outlineColor = ART.pin, size = Vector3.new(2, H, 2) })
			if h then
				local strip = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.pin, transparency = 0, outline = false, size = Vector3.new(0.6, H * 0.9, 0.6) })
				table.insert(bars, { h = h, strip = strip, d = d, lean = if i % 2 == 0 then 6 else -6, delay = (i % 4) * 0.025 })
			end
		end
	end
	local cap = newPath(cast, ART.core, if reduced then 8 else 12, 1.4)
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.55, E - 0.05)
		local cue = ramp(t, W + 0.1, R - 0.05) -- faint bars hang high in the sky during the wind-up
		for _, b in bars do
			local drop = smooth(lin(t, R - 0.05 + b.delay, C + b.delay))
			local y = H * (1 - drop) + 30 * (1 - cue)
			if cue <= 0.02 or fade <= 0 then
				hide(b.h)
				hide(b.strip)
			else
				local foot = centre + b.d * ringR + UP * y
				local tilt = CFrame.fromAxisAngle(right(b.d), rad(b.lean * (1 - 0.5 * drop)))
				b.h:SetSize(Vector3.new(2, H, 2))
				b.h:PivotTo(CFrame.new(foot) * tilt)
				b.h:SetTransparency(1 - fade * (0.35 + 0.65 * drop))
				if b.strip then
					b.strip:SetSize(Vector3.new(0.6, H * 0.9, 0.6))
					b.strip:PivotTo(CFrame.new(foot + camDir * 1.1) * tilt)
					b.strip:SetTransparency(1 - fade * drop)
				end
			end
		end
		if cap then
			local drop = smooth(lin(t, R - 0.05, C))
			if cue <= 0.02 or fade <= 0 then
				pcall(Line.HidePath, cap)
			else
				local pts = {}
				local legs = if reduced then 8 else 12
				local y = H + H * (1 - drop) * 0.6
				for i = 0, legs do
					local a = i / legs * math.pi * 2
					table.insert(pts, centre + Vector3.new(math.cos(a), 0, math.sin(a)) * ringR + UP * y)
				end
				posePath(cap, pts, 1.4, fade * (0.4 + 0.6 * drop))
			end
		end
		return t < E
	end)
	-- Inside: graphite dust falling through the column over a dark core (soft hero layer).
	local dust = {}
	if soft then
		for j = 1, (if reduced then 3 else 6) do
			-- rise 0: the helper builds Speed = NumberRange(rise * 0.6, rise), which a negative rise inverts (21 "invalid
			-- range" refusals per cast, merged check 12 Dec); the fall is drawn by the placement below instead.
			table.insert(dust, { tok = lobe(cast, ART.grey, false, { name = "graphite", fill = 8, life = 1.0, rise = 0 }), j = j })
		end
	end
	local pillar = core(cast, "Menhir", Vector3.new(6, 20, 5))
	element(cast, function(t)
		local a = smooth(lin(t, C - 0.05, C + 0.15)) * (1 - lin(t, E - 0.6, E - 0.1))
		for _, d in dust do
			local ang = d.j * 1.9 + t * 0.6
			local fall = (d.j * 5 - math.max(0, t - C) * 4) % 30 -- falls 4 studs/s through the column, wrapping at the top
			local p = centre + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (3 + (d.j % 3) * 2.5) + UP * (6 + fall)
			placeLobe(d.tok, p, 4.5, 0.85 * a)
		end
		if pillar then
			if a <= 0.02 or t < C + 0.12 then
				hide(pillar)
			else
				pillar:SetSize(Vector3.new(6, 20 * a, 5))
				pillar:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 0.3, 0))
			end
		end
		return t < E
	end)
	at(cast, C, function()
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 6, size = 18, color = { emissive = ART.core } })
		speciesBurst(cast, "NullDrop", { at = centre, size = 64, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2, color = { emissive = ART.deep, dark = ART.dark } })
		-- Everything inside loses its colour and its glow: enemies in the disc are greyed on this client for the stun.
		local untilAt = serverNow() + 1.8
		for _, model in CollectionService:GetTagged(ENEMY_TAG) do
			local p = enemyTop(model)
			if p and flat(p - centre).Magnitude <= radius + 1 then
				greyEnemy(model, untilAt)
			end
		end
	end)
end

-- ── Q Nightfall pinions: shadow wings to the edges of the sky, the field drained grey, two pale eyes ───────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local drain = parts[1] or { at = C, footprint = cast.fp }
	local fold = (parts[2] and parts[2].at) or (C + 1.0)
	local slam = (parts[3] and parts[3].at) or (C + 1.3)
	local fp = drain.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z) or (cast.casterFloor + dir * 40)
	local FR = fp.radius or 40
	local reduced = qualityOf(cast) == "Reduced"
	local rgt = right(dir)
	local soft = softField(cast)
	-- Colossus framing (Decisions): the crow stands just past the field's far edge (46 beyond the centre, 86 ahead of the
	-- caster, ~110 from the follow camera), its body 24 up, so body, head and eyes sit inside the default frame; the
	-- wings span about 260 and their tips leave the frame at the sides and top (reaching to the edges of the sky).
	local crowAt = centre + dir * 46
	local BODY_Y = 24
	if cast.casterKind ~= "pet" then
		handShadow(cast, W, C)
	end

	-- The grade: the field drains to a pencil-grey drawing (saturation down, contrast up, every other effect dimmer),
	-- then colour slams back in a pulse with the ring. Through the shared arbiter, one per client.
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local grey = smooth(lin(t, W + 0.1, C)) * (1 - lin(t, slam - 0.02, slam + 0.06))
		local burstBack = spike(t, slam + 0.04, 0.06, 0.8)
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.3 * grey) },
			ColorCorrection = { Saturation = -0.92 * grey + 0.45 * burstBack, Contrast = 0.2 * grey, Brightness = -0.05 * grey,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(226, 230, 242), grey) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The drained floor: a graphite film over the D-XL disc closing from the rim inward (outside in), held through the
	-- drawing, then collapsing to a point at the centre with the fold.
	local nSeg = if reduced then 12 else 24
	local film = {}
	for i = 1, nSeg do
		local p = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.film)
		if p then
			table.insert(film, { part = p, a = (i - 0.5) / nSeg * math.pi * 2 })
		end
	end
	element(cast, function(t)
		local closing = smooth(lin(t, W + 0.1, C - 0.1))
		local collapse = smooth(lin(t, fold, fold + 0.28))
		local outer = FR * (1 - collapse)
		local inner = math.min(outer, FR * (1 - closing))
		local show = ramp(t, W + 0.1, W + 0.3) * (1 - ramp(t, fold + 0.25, fold + 0.32))
		for _, s in film do
			local len = outer - inner
			if show <= 0.02 or len <= 0.3 then
				s.part.CFrame = PARK
			else
				local d = Vector3.new(math.cos(s.a), 0, math.sin(s.a))
				local w = 2 * math.pi * outer / nSeg * 1.04
				s.part.Size = Vector3.new(math.max(0.3, w), 0.2, len)
				s.part.CFrame = look(centre + d * ((outer + inner) * 0.5) + UP * 0.16, d)
				s.part.Transparency = 1 - 0.78 * show
			end
		end
		return t < E
	end)

	-- The shadow crow: two pinions of FeatherBlades (charcoal and slate vanes with pinlight rims), spreading through the
	-- wind-up and still spreading to the drawing, shivering, folded shut at `fold` as the crow sinks into the centre.
	local nF = if reduced then 6 else 13
	local wings = { L = newWing(cast, nF, ART.lamp, true), R = newWing(cast, nF, ART.lamp, true) }
	local function crowState(t)
		local spread = smooth(lin(t, W + 0.1, C - 0.15))
		local more = lin(t, C - 0.15, fold - 0.05)
		local shut = smooth(lin(t, fold - 0.05, fold + 0.18))
		local sink = smooth(lin(t, fold + 0.05, fold + 0.3))
		local pos = crowAt:Lerp(centre, sink) + UP * (BODY_Y * (1 - sink))
		local scale = (0.5 + 0.5 * spread) * (1 + 0.15 * more) * (1 - 0.92 * sink)
		local alpha = ramp(t, W + 0.05, W + 0.3) * (1 - ramp(t, fold + 0.2, fold + 0.32))
		return pos, spread * (1 - shut), scale, alpha, more
	end
	element(cast, function(t)
		local pos, spread, scale, alpha, more = crowState(t)
		if alpha <= 0.02 then
			hideWing(wings.L)
			hideWing(wings.R)
			return t < E
		end
		local shiver = math.sin(t * 30) * 0.015 * more
		for side, w in { L = -1, R = 1 } do
			local out = rgt * w
			local shoulder = pos + out * (5 * scale) + UP * (2 * scale)
			local up = (UP + out * shiver).Unit
			poseWing(wings[side], shoulder, out, up, -dir, math.max(0.08, spread), 30 * scale, 78 * scale, 35, alpha)
		end
		return t < E
	end)
	-- The body: charcoal smoke over two dark boulder cores (body and head), the head toward the camera.
	local bodyCore = core(cast, "BoulderRound", Vector3.new(14, 11, 13))
	local headCore = core(cast, "BoulderRound", Vector3.new(7, 6, 7))
	local beak = lit(cast, "SpikeSingle", ART.deep, Vector3.new(1.6, 6, 1.8), ART.pin)
	local smoke = {}
	if soft then
		for j = 1, (if reduced then 3 else 7) do
			table.insert(smoke, { tok = lobe(cast, if j % 2 == 0 then ART.dark else ART.shadow, false, { name = "crowBody", fill = 8, life = 1.2, rise = 0.05 }), j = j })
		end
	end
	element(cast, function(t)
		local pos, _, scale, alpha = crowState(t)
		local head = pos - dir * (5 * scale) + UP * (7 * scale)
		if alpha <= 0.02 then
			hide(bodyCore)
			hide(headCore)
			hide(beak)
		else
			if bodyCore then
				bodyCore:SetSize(Vector3.new(14, 11, 13) * scale)
				bodyCore:PivotTo(look(pos - UP * (5.5 * scale), -dir))
				bodyCore:SetTransparency(1 - alpha)
			end
			if headCore then
				headCore:SetSize(Vector3.new(7, 6, 7) * scale)
				headCore:PivotTo(look(head - UP * (3 * scale), -dir))
				headCore:SetTransparency(1 - alpha)
			end
			if beak then
				beak:SetSize(Vector3.new(1.6, 6, 1.8) * scale)
				local tipDir = (-dir - UP * 0.25).Unit
				beak:PivotTo(CFrame.fromMatrix(head - dir * (2.5 * scale), rgt, tipDir, rgt:Cross(tipDir)))
				beak:SetTransparency(1 - alpha)
			end
		end
		for _, s in smoke do
			local a = s.j * 0.9 + t * 0.7
			local p = pos + Vector3.new(math.cos(a), 0, math.sin(a)) * (4 * scale) + UP * ((s.j % 3 - 1) * 3 * scale)
			placeLobe(s.tok, p, 5 * scale, 0.85 * alpha)
		end
		return t < E
	end)
	-- The two pale eyes: lit as the drawing completes, held until the fold, narrowing as it folds.
	local orbs = orbSet(cast)
	local eyes = {}
	if orbs then
		for _, s in { -1, 1 } do
			local ok, eye = pcall(Orb.Add, orbs, { size = 5, core = 0.6, coreOff = 0.2, shell = 0, glow = 4, life = E - W + 0.5, hero = true })
			if ok and eye then
				table.insert(eyes, { orb = eye, s = s })
			end
		end
	end
	element(cast, function(t)
		local pos, _, scale = crowState(t)
		local lid = ramp(t, C - 0.4, C - 0.15) * (1 - ramp(t, fold, fold + 0.15))
		local head = pos - dir * (5 * scale) + UP * (7 * scale)
		for _, e in eyes do
			if lid <= 0.02 then
				pcall(Orb.Hide, e.orb)
			else
				local p = head - dir * (3.2 * scale) + rgt * (e.s * 1.9 * scale) + UP * (0.6 * scale)
				pcall(Orb.Place, e.orb, p, 5 * math.max(0.4, scale) * (0.6 + 0.4 * lid), lid, lid)
			end
		end
		return t < E
	end)
	-- Niagara: feathers shed off each pinion (path), the graphite drain swirling into the centre (sustain), the null
	-- drop at the collapse point and the ring (contact).
	local sheds = if reduced then 1 else 2
	for _, w in { -1, 1 } do
		for j = 1, sheds do
			at(cast, W + 0.4, function()
				local _, _, scale = crowState(clockOf(cast))
				speciesBurst(cast, "FeatherShed", { at = function()
					local p, _, sc = crowState(clockOf(cast))
					return CFrame.new(p + rgt * (w * (30 + 34 * j) * sc) + UP * (18 * sc))
				end, size = 56 * math.max(0.6, scale), loopFor = math.max(0.3, fold - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
			end)
		end
	end
	at(cast, W + 0.3, function()
		speciesBurst(cast, "GraphiteDrain", { at = centre + UP * 6, size = 80, loopFor = math.max(0.3, slam - clockOf(cast)), color = { emissive = ART.complement, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	-- The collapse point: a pinlight point at the centre, swelling as the grey pours into it, gone at the slam.
	local point = nil
	if orbs then
		local ok, o = pcall(Orb.Add, orbs, { size = 6, core = 0.6, coreOff = 0, shell = 0.2, glow = 3.4, life = E - W + 0.5, hero = true })
		point = ok and o or nil
	end
	element(cast, function(t)
		local a = ramp(t, fold, fold + 0.1) * (1 - ramp(t, slam, slam + 0.05)) * law11Factor(centre + UP * 4, cast.floorY)
		if point then
			if a <= 0.02 then
				pcall(Orb.Hide, point)
			else
				local d = 6 * (1 - 0.7 * lin(t, fold + 0.1, slam))
				pcall(Orb.Place, point, centre + UP * 4, d, a, a)
			end
		end
		return t < E
	end)
	-- The ring: colour slams back in a pinlight ring racing out from the centre to the field edge.
	local disc = lit(cast, "ShockDisc", ART.deep, Vector3.new(2, 1.2, 2), ART.lamp)
	local ring = newPath(cast, ART.lamp, if reduced then 8 else 14, 2.2)
	element(cast, function(t)
		if t < slam then
			hide(disc)
			if ring then
				pcall(Line.HidePath, ring)
			end
			return t < E
		end
		local u = outBack(lin(t, slam, slam + 0.35))
		local fade = 1 - lin(t, slam + 0.3, slam + 0.9)
		local r = math.max(1, FR * 1.05 * u)
		if disc then
			if fade <= 0 then
				hide(disc)
			else
				disc:SetSize(Vector3.new(r * 2, 1.2 + 1.5 * fade, r * 2))
				disc:PivotTo(CFrame.new(centre + UP * 0.1))
				disc:SetTransparency(1 - fade)
			end
		end
		if ring then
			if fade <= 0 then
				pcall(Line.HidePath, ring)
			else
				local pts = {}
				local legs = if reduced then 8 else 14
				for i = 0, legs do
					local a = i / legs * math.pi * 2
					table.insert(pts, centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r + UP * 1.2)
				end
				posePath(ring, pts, 2.2, fade)
			end
		end
		return t < E
	end)
	at(cast, fold, function()
		speciesBurst(cast, "NullDrop", { at = centre, size = 50, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
	end)
	at(cast, slam, function()
		burst(cast, "Energy", "Starburst", { at = centre + UP * 4, size = 30, color = { emissive = ART.lamp } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = FR * 2, color = { emissive = ART.pin, dark = ART.dark } })
		burst(cast, "Impact", "DustSkirt", { at = centre, size = FR * 1.6, color = { dark = ART.dark, emissive = ART.deep } })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The hook's cue: each live null zone is a graphite film over its footprint for its server lifetime
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function dropCue(key, cue)
	for _, e in cue.parts or {} do
		e.part:Destroy()
	end
	cue.parts = nil
	cues[key] = nil
end

local function addZone(z, floorY)
	if type(z) ~= "table" or z.id == nil or cues[z.id] then
		return
	end
	local untilAt = tonumber(z.expiresAt) or (serverNow() + 5)
	if untilAt <= serverNow() then
		return
	end
	local fp = z.footprint
	local y = floorY or (type(fp) == "table" and typeof(fp.origin) == "Vector3" and fp.origin.Y) or 0
	local cue = { id = z.id, plantedAt = tonumber(z.plantedAt) or serverNow(), untilAt = untilAt, floorY = y, parts = {} }
	for _, spec in filmSpecs(fp, y, nil, 6) do
		local p = Instance.new("Part")
		p.Shape = if spec.shape == "disc" then Enum.PartType.Cylinder else Enum.PartType.Block
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = ART.film
		p.Size = spec.size
		p.CFrame = spec.cf
		p.Transparency = 1
		p.Name = "NullZone"
		p.Parent = getFolder()
		table.insert(cue.parts, { part = p, pos = spec.cf.Position })
	end
	cues[z.id] = cue
	stats.zones += 1
end

local function updateCue(cast, hook)
	if type(hook) ~= "table" or type(hook.zones) ~= "table" then
		return
	end
	for _, z in hook.zones do
		addZone(z, cast.floorY)
	end
end

local function stepCues()
	local now = serverNow()
	stepGreyed(now)
	for key, cue in cues do
		if now > cue.untilAt then
			dropCue(key, cue)
			continue
		end
		-- fades in over 0.25 s, out over the last 0.6 s; floor art, so a live enemy warning fades it to 35% (law 11)
		local a = math.clamp((now - cue.plantedAt) / 0.25, 0, 1) * math.clamp((cue.untilAt - now) / 0.6, 0, 1)
		for _, e in cue.parts do
			local f = law11Factor(e.pos, cue.floorY)
			e.part.Transparency = 1 - 0.55 * a * f
		end
	end
end

-- CastPulse beat "nullzone": new zones (draw them) or nulled enemies (a graphite flicker on each: its wind-up slowed).
local function onNullPulse(payload)
	for _, z in payload.zones or {} do
		addZone(z, nil)
	end
	for _, id in payload.expired or {} do
		local cue = cues[id]
		if cue then
			dropCue(id, cue)
		end
	end
	if type(payload.nulled) == "table" then
		local untilAt = serverNow() + 0.5
		for _, id in payload.nulled do
			local model = findEnemy(id)
			if model then
				local p, ext = enemyTop(model)
				pcall(Flip.Burst, SPECIES_LIB, "NullDrop", { at = p - UP * ((ext and ext.Y or 4) * 0.5), size = 12, speciesId = KIT_ID, color = { emissive = ART.saturated, dark = ART.dark } })
				greyEnemy(model, untilAt)
				stats.nullPulses += 1
			end
		end
	end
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
	for _, model in cast.models or {} do
		model:Destroy()
	end
	-- the soft-hero helper sets (their live sprites and ribbons play out or are released)
	if cast.soft and Soft then
		pcall(Soft.End, cast.soft)
	end
	for _, set in cast.lines or {} do
		if set and Line then
			pcall(Line.End, set)
		end
	end
	if cast.orbs and Orb then
		pcall(Orb.End, cast.orbs)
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
	local nullzone = type(hook.nullzone) == "table" and hook.nullzone or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		nullzone = nullzone,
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
	updateCue(cast, nullzone) -- zones an earlier cast planted that this client has not drawn yet
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[E05] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[E05] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E05] element: " .. tostring(alive))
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
	stepCues()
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
	if kind == "CastPulse" and payload.beat == "nullzone" then
		if payload.kitId == KIT_ID or (type(payload.abilityKit) == "table" and payload.abilityKit.kitId == KIT_ID) then
			pcall(onNullPulse, payload)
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

local MESHES = { "ClawCut3", "ClawHook", "FeatherBlade", "BeamCylinder", "Menhir", "BoulderRound", "SpikeSingle", "ShockDisc", "SphereShell" }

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
	-- body belongs to the universal avatar cast clip: E05 writes no avatar joints; its hand-side shadow rides the hand.
	RunService:BindToRenderStep("NullcrowCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(cues) or next(greyed) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "ShadowRake" }, { SPECIES_LIB, "FeatherShed" }, { SPECIES_LIB, "GraphiteDrain" }, { SPECIES_LIB, "NullDrop" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" },
			{ "Impact", "DustColumn" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("NullcrowStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "NullcrowStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E05 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E05 companion" }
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
