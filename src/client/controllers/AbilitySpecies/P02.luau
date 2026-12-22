--!nonstrict
-- P02 Spearwing Gyrfalcon species hero layers (pet ability overhaul, Phase 4 batch 7). Loaded by CastDirector's species
-- loader. Template: S20 Rainlope (skinned body-plan seam: channel -> bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece).
-- Decisions: D:\Roblox\SuperheroPets\ability\P02\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "P02". The Cast Director draws the shared spectacle stack; this module
-- draws the Armoury of spears: golden spears (Lance meshes in gold metal with a slate outline) called out of rings of
-- gold light, white-hot streaks behind every thrown spear, slate-blue dust and haze for the dark value. M1 wing cuts
-- of gold feathers throw a spear each and the finisher three abreast; E drops a dozen 16-long spears from a slanted row
-- of rings onto the disc; F stands seven 18-long spears point-out as a palisade, then fires them across the fan; R's
-- talons carve a standing cross of claw slashes 16 tall and every planted spear tears free and flies to its centre;
-- Q fills the slate-blue sky with a hundred rings rank on rank, fires three volleys down the lane and a 50-long spear.
--
-- Roster 5: no body exists. Built and tested on a stand-in bird through the Studio fixture seam; nothing here names the
-- stand-in. The pet performance is keyed by the card's planned channels (Wing pair, Talons, Beak, Tail fan) through
-- BONE_MAP; when the gyrfalcon body lands, BONE_MAP and GROUP_MAP are the only edits.
--
-- Hook "Planted spears" (server op `spears`, AbilityMechanics/Ops/spears.luau): abilityKit.hook.spears = { live, pruned,
-- plants = { { part, lifetime, points } }, pull = { part, to, spears = { { id, position } }, footprints } }. Planted
-- spears outlive their cast: the spear field (one pseudo-cast "P02Field" per client) draws each caster's planted spears
-- for their 6 s on the server clock, syncs to `live` at every accept, and flies the pulled ones to their target.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the probe-plan test, G16), the field's too.
-- The Q's sky goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
-- No plain primitives: every hero piece is a MeshKit pool mesh (plainShare 0 by construction).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus five species systems from
-- /Game/AbilityLib/Species/P02 (NS_RingGate, NS_SpearStrike, NS_ConvergeFlare, NS_CarveSparks, NS_FeatherShed),
-- registered by the generated Vfx/P02SpearwingNiagara module as library "Spearwing" once baked.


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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("P02SpearwingNiagara")
	if generated then
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Spearwing = Library.Spearwing or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "P02"
-- Species art palette (Decisions). Gold is metal with a dark edge, never pale; ivory belongs to the falcon only (the
-- feather vanes); slate blue-grey is the dark value (outline shells, haze, dust, floor art), never near-black.
-- Roles the template's keep parts read: core, saturated, deep, dark, complement, lime (edge), grey.
local ART = {
	core = Color3.fromRGB(255, 246, 222), -- white-hot: spear streaks, contact flashes, cut edges
	hot = Color3.fromRGB(255, 222, 140), -- hot gold-white: ring rims, spear glints
	gold = Color3.fromRGB(222, 162, 44), -- spear metal and rings of light
	saturated = Color3.fromRGB(222, 162, 44),
	deep = Color3.fromRGB(150, 96, 22), -- deep gold: shadowed metal, ring backs
	dark = Color3.fromRGB(46, 56, 78), -- slate blue-grey dark: outlines, haze, dust, floor art
	slate = Color3.fromRGB(92, 108, 136), -- blue-grey: sky grade, light haze, cut grooves
	complement = Color3.fromRGB(92, 108, 136),
	lime = Color3.fromRGB(255, 222, 140),
	grey = Color3.fromRGB(92, 108, 136),
	ivory = Color3.fromRGB(238, 230, 210), -- falcon feathers (M1 wing cuts, F cup)
}
local SPECIES_LIB = "Spearwing"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data: the channel -> bone map and the fallback groups ───────────────────────────────────────────────
-- Channels are the card's planned sockets (model space, the pet faces -Z; +X pitch lifts the front). Wings: WingL
-- ang(0, -sweep, -raise), WingR ang(0, sweep, raise) (sweep > 0 forward, raise > 0 up). Talons: +X swings forward.
-- Stand-in assumptions (Decisions): the stand-in bird's Body/NeckMid/Head/WingL/WristL/WingR/WristR/LegL/FootL/LegR/
-- FootR/TailFan bones play Body/Head/Wing/Talon/Tail; it has no beak (jaw) bone, so Beak resolves to nothing (the beak
-- open rides Head pitch); boneRigFor skips missing bones. The real gyrfalcon body changes only this table.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	Beak = {},
	WingL = { { "WingL", 0.7 }, { "WristL", 0.3 } },
	WingR = { { "WingR", 0.7 }, { "WristR", 0.3 } },
	TalonL = { { "LegL", 0.7 }, { "FootL", 0.3 } },
	TalonR = { { "LegR", 0.7 }, { "FootR", 0.3 } },
	Tail = { { "TailFan", 1 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", WingL = "WingL", WingR = "WingR", TalonL = "LegL", TalonR = "LegR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "WingL", "WingR", "LegL", "LegR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white). P02 draws no own parts.
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- spear field: caster key -> { entries = { ... } } (planted spears outlive their cast)
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, hiddenFrames = 0, strikes = 0, spears = 0, planted = 0, pulled = 0, fieldDrawn = 0,
	fieldSkipped = 0, rings = 0,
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
	folder = Workspace:FindFirstChild("SpearwingGyrfalconFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "SpearwingGyrfalconFx"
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


-- Pet performance on the rig: deltas per channel at cast time t (model space). The gyrfalcon performs every move itself.
-- Joints that start each move (Decisions): M1 the leading wing (right on beat 1, left on beat 2: the spear rides its
-- leading feather), the finisher both wings from a rear; E both wings rack back, then drive down as the spears drop;
-- F both wings cup forward round the palisade, then flare open as it fires; R the talons (a short dive, talons thrown
-- forward to carve the cross, then a pull-up with the wings spread as the spears fly home); Q the whole body rises with
-- the wings at full span, then the wings sweep forward to fire, pumping once per volley and thrusting for the last spear.
local function wingL(sweep, raise)
	return ang(0, -sweep, -raise)
end

local function wingR(sweep, raise)
	return ang(0, sweep, raise)
end

-- Rig limit (lead, 11 Dec): SpearwingRig flips 89 triangles at the deep-peck stress pose (Body -15, NeckMid -35, Head
-- -40). Every cast keeps Body nose-down pitch at or above -6 (40%, leaving room for the -9 flight pitch beneath it)
-- and the Head channel at or above -26 (NeckMid 0.35 / Head 0.65 share: -9 / -17, well under 70%).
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
		local cut = ramp(t, R - 0.03, C + 0.06) * settle
		local hop = math.sin(math.pi * math.clamp((t - W) / math.max(0.1, C + 0.2 - W), 0, 1))
		if beat == 1 then
			-- Right wing: raised back and high, then cuts forward and across (the spear leaves its leading feather).
			out.WingR = wingR(-40 * load + 85 * cut, 55 * load - 25 * cut)
			out.WingL = wingL(10 * cut, 15 * load)
			out.Body = CFrame.new(0, 0.5 * hop, 0) * ang(0, 14 * load - 22 * cut, -8 * cut) * pitch(6 * load)
			out.Head = ang(0, -10 * cut, 0) * pitch(-8 * load + 6 * cut)
			out.Tail = ang(-12 * load, 0, 10 * cut)
		elseif beat == 2 then
			out.WingL = wingL(-40 * load + 85 * cut, 50 * load - 30 * cut)
			out.WingR = wingR(10 * cut, 15 * load)
			out.Body = CFrame.new(0, 0.5 * hop, 0) * ang(0, -14 * load + 22 * cut, 8 * cut) * pitch(6 * load)
			out.Head = ang(0, 10 * cut, 0) * pitch(-8 * load + 6 * cut)
			out.Tail = ang(-12 * load, 0, -10 * cut)
		else
			-- Finisher: rears with both wings high and back, then snaps them forward and down; talons kick.
			out.Body = CFrame.new(0, 1.4 * hop, 0) * pitch(22 * load - 6 * cut)
			out.WingL = wingL(-35 * load + 70 * cut, 70 * load - 30 * cut)
			out.WingR = wingR(-35 * load + 70 * cut, 70 * load - 30 * cut)
			out.TalonL, out.TalonR = pitch(-30 * load + 45 * cut), pitch(-30 * load + 45 * cut)
			out.Head = pitch(-18 * load + 14 * cut)
			out.Tail = ang(25 * load, 0, 0)
		end
	elseif slot == "E" then
		local rack = ramp(t, W, R - 0.1) * (1 - ramp(t, R - 0.05, R + 0.12))
		local drive = ramp(t, R - 0.05, R + 0.1) * (1 - ramp(t, C + 0.5, C + 1.0)) * settle
		local lift = 2.2 * rack + 1.2 * drive
		out.Body = CFrame.new(0, lift, 0.3 * rack) * pitch(26 * rack - 6 * drive)
		out.WingL = wingL(-70 * rack + 25 * drive, 35 * rack - 25 * drive)
		out.WingR = wingR(-70 * rack + 25 * drive, 35 * rack - 25 * drive)
		out.Head = pitch(-22 * rack + 16 * drive)
		out.TalonL, out.TalonR = pitch(20 * rack), pitch(20 * rack)
		out.Tail = ang(30 * rack - 10 * drive, 0, 0)
	elseif slot == "F" then
		local cup = ramp(t, W, R - 0.08) * (1 - ramp(t, R - 0.04, R + 0.08))
		local flare = ramp(t, R - 0.04, R + 0.1) * (1 - ramp(t, C + 0.35, C + 0.8)) * settle
		out.Body = CFrame.new(0, -0.4 * cup + 0.8 * flare, 0) * pitch(-6 * cup + 14 * flare)
		out.WingL = wingL(75 * cup - 30 * flare, 10 * cup + 55 * flare)
		out.WingR = wingR(75 * cup - 30 * flare, 10 * cup + 55 * flare)
		out.Head = pitch(10 * cup - 12 * flare)
		out.Tail = ang(-15 * cup + 30 * flare, 0, 0)
	elseif slot == "R" then
		local dive = ramp(t, W, R) * (1 - ramp(t, C - 0.02, C + 0.08))
		local rake = ramp(t, R - 0.04, C + 0.05) * (1 - ramp(t, C + 0.25, C + 0.5))
		local spread = ramp(t, C + 0.1, C + 0.35) * settle
		out.Body = CFrame.new(0, 1.5 * dive - 0.6 * rake + 1.2 * spread, 0) * pitch(-6 * dive + 14 * rake + 10 * spread)
		out.WingL = wingL(-65 * dive + 10 * rake, 15 * dive + 30 * rake + 45 * spread)
		out.WingR = wingR(-65 * dive + 10 * rake, 15 * dive + 30 * rake + 45 * spread)
		out.TalonL = pitch(65 * dive - 50 * rake) * ang(0, 0, -12 * rake)
		out.TalonR = pitch(65 * dive - 50 * rake) * ang(0, 0, 12 * rake)
		out.Head = pitch(24 * dive - 12 * spread)
		out.Tail = ang(-20 * dive + 25 * spread, 0, 0)
	elseif slot == "Q" then
		local rise = ramp(t, W, R - 0.4)
		local span = ramp(t, W + 0.1, R - 0.3) * (1 - ramp(t, R - 0.15, R + 0.05))
		local fire = ramp(t, R - 0.15, R + 0.05) * settle
		local pump = 0
		for _, p in cast.parts or {} do
			if type(p.at) == "number" then
				pump = math.max(pump, spike(t, p.at, 0.06, 0.22))
			end
		end
		local lift = (4 * rise) * settle
		out.Body = CFrame.new(0, lift, 0) * pitch(18 * span + 6 * fire - 6 * pump)
		out.WingL = wingL(-15 * span + 60 * fire + 20 * pump, 25 * span - 5 * fire - 20 * pump)
		out.WingR = wingR(-15 * span + 60 * fire + 20 * pump, 25 * span - 5 * fire - 20 * pump)
		out.Head = pitch(-26 * span + 10 * fire)
		out.TalonL, out.TalonR = pitch(-20 * rise), pitch(-20 * rise)
		out.Tail = ang(28 * span + 10 * pump, 0, 0)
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


-- P02: no multi-part creature form (S20's gazelle construct). Avatar casts call the spears and rings at the avatar's
-- hand; the pet performs on its own body. FORMS stays empty (Debug lists it).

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


-- ── Spear-armoury pieces (all MeshKit pool meshes: no plain primitives) ─────────────────────────────────────────
-- A frame at `pos` whose +Y runs along `y`.
local function axisFrame(pos, y)
	local yv = if y.Magnitude > 1e-4 then y.Unit else UP
	local ref = if math.abs(yv.Y) > 0.95 then Vector3.xAxis else UP
	local x = ref:Cross(yv).Unit
	return CFrame.fromMatrix(pos, x, yv)
end

-- The spear: MeshKit Lance (long diamond-section blade, butt at the pivot, tip along +Y), recoloured gold METAL after
-- acquire with the pool's slate outline hull (metal with a dark edge, lead look note). SPEAR_K thickens the kit's
-- native section so a 14-16 long spear reads at the gate distance.
local SPEAR_K = 1.35
local function lanceSize(len)
	return Vector3.new(0.09 * SPEAR_K * len, len, 0.0495 * SPEAR_K * len)
end

local function lance(cast, len)
	local h = mesh(cast, "Lance", ART.gold, Enum.Material.Neon, lanceSize(len))
	if h then
		pcall(function()
			-- Studio 3: gold metal read brown-bronze at the gate (Metal darkens its colour): base hot gold-white.
			h.Part.Material = Enum.Material.Metal
			h.Part.Color = ART.hot
			h.Part.Reflectance = 0.12
		end)
		h.len = len
		stats.spears += 1
	end
	return h
end

-- Pose a spear: butt at `butt`, pointing along `dir` (tip = butt + dir * len).
local function poseLance(h, butt, dir, len, alpha, roll)
	if not h or h.released then
		return
	end
	if (alpha or 1) <= 0.01 or len <= 0.05 then
		hide(h)
		return
	end
	if h.len ~= len then
		h:SetSize(lanceSize(len))
		h.len = len
	end
	h:PivotTo(axisFrame(butt, dir) * CFrame.Angles(0, roll or 0, 0))
	h:SetTransparency(1 - (alpha or 1))
end

-- A glowing line (BeamCylinder Neon, no outline: never a dark stroke round energy): spear streaks, carve grooves,
-- light lattice. Pivot at `a`, length |b - a|.
local function lineMesh(cast, color, width)
	local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = color or ART.core, transparency = 0, outline = false, size = Vector3.new(width, 1, width) })
	if h then
		h.w = width
	end
	return h
end

local function poseLine(h, a, b, width, alpha)
	if not h or h.released then
		return
	end
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 or (alpha or 1) <= 0.01 then
		hide(h)
		return
	end
	local w = width or h.w or 0.5
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(axisFrame(a, d))
	h:SetTransparency(1 - (alpha or 1))
end

-- A ring of gold light: MeshKit SigilRing (flat spell circle) stood across its normal. Neon gold, no outline; the
-- dark value comes from the slate haze and dust behind it. `material` turns it into floor art (SmoothPlastic slate).
local function ringMesh(cast, d, color, material)
	local h = acquire(cast, "SigilRing", { material = Enum.Material.Neon, color = color or ART.gold, transparency = 0, outline = false, size = Vector3.new(d, math.max(0.12, 0.015 * d), d) })
	if h then
		if material then
			pcall(function()
				h.Part.Material = material
			end)
		end
		h.d = d
		stats.rings += 1
	end
	return h
end

local function poseRing(h, centre, normal, d, alpha, spin)
	if not h or h.released then
		return
	end
	if (alpha or 1) <= 0.01 or d <= 0.05 then
		hide(h)
		return
	end
	if h.d ~= d then
		h:SetSize(Vector3.new(d, math.max(0.12, 0.015 * d), d))
		h.d = d
	end
	h:PivotTo(axisFrame(centre, normal) * CFrame.Angles(0, spin or 0, 0))
	h:SetTransparency(1 - (alpha or 1))
end

-- An ivory falcon feather vane (MeshKit FeatherBlade, SmoothPlastic, slate outline): root at the pivot, along `along`,
-- its face toward `normal`.
local function feather(cast, len)
	local h = mesh(cast, "FeatherBlade", ART.ivory, Enum.Material.Neon, Vector3.new(0.34164 * len, len, 0.10201 * len))
	if h then
		pcall(function()
			h.Part.Material = Enum.Material.SmoothPlastic
		end)
		h.len = len
	end
	return h
end

local function poseFeather(h, root, along, normal, len, alpha)
	if not h or h.released then
		return
	end
	if (alpha or 1) <= 0.01 or len <= 0.05 then
		hide(h)
		return
	end
	local y = along.Unit
	local z = -(normal - y * normal:Dot(y))
	z = if z.Magnitude > 1e-4 then z.Unit else (if math.abs(y.Y) > 0.9 then Vector3.zAxis else UP:Cross(y).Unit)
	if h.len ~= len then
		h:SetSize(Vector3.new(0.34164 * len, len, 0.10201 * len))
		h.len = len
	end
	h:PivotTo(CFrame.fromMatrix(root, y:Cross(z), y, z))
	h:SetTransparency(1 - (alpha or 1))
end

-- The rings' Niagara layer: one volume per cast fed by VolumePuff (one ring born per call; RingGate bakes an opening
-- ring of gold light holding with a spear point glinting in it, a slate haze behind). Until the species sheet is live
-- the shared Energy RingPulse stands in.
local function ringVolume(cast, centre, box, reserve, life, size)
	local lib, eff = SPECIES_LIB, "RingGate"
	if not (Library[SPECIES_LIB] and Library[SPECIES_LIB].RingGate) then
		lib, eff = "Energy", "RingPulse"
	end
	local ok, h = pcall(Flip.Volume, lib, eff, {
		at = centre, box = box, size = size, rate = 0, reserve = reserve, lifetime = life, spin = 0, hero = true,
		color = { emissive = ART.gold, core = ART.core, dark = ART.dark },
		castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID,
	})
	if ok and h then
		cast.volumes = cast.volumes or {}
		table.insert(cast.volumes, h)
		return h
	end
	return nil
end

local function ringPuff(h, pos)
	if h then
		pcall(Flip.VolumePuff, h, pos, 0, 1)
	end
end

-- Contact layers (species sheet with a shared stand-in until it is live). Bursts are rationed per move: each costs up
-- to three emitters against the per-cast 24 / 8 (Decisions).
local TINT = { emissive = ART.gold, core = ART.core, dark = ART.dark }
local function spearStrike(cast, pos, size)
	return speciesBurst(cast, "SpearStrike", { at = pos, size = size, color = TINT }, { "Impact", "ImpactFlash" })
end

local function convergeFlare(cast, pos, size)
	return speciesBurst(cast, "ConvergeFlare", { at = pos, size = size, color = TINT }, { "Energy", "Starburst" })
end

local function featherShed(cast, pos, size)
	return speciesBurst(cast, "FeatherShed", { at = pos, size = size, color = { emissive = ART.ivory, core = ART.core, dark = ART.dark } }, { "Energy", "EnergyMotes" })
end

local function groundRing(cast, pos, size)
	return burst(cast, "Impact", "ShockRingGround", { at = pos, size = size, color = { emissive = ART.gold, dark = ART.dark } })
end

local function slateDust(cast, pos, size)
	return burst(cast, "Impact", "DustSkirt", { at = pos, size = size, color = { emissive = ART.slate, dark = ART.dark } })
end

-- ══════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- The spear field: planted spears outlive their cast (hook "Planted spears", server op `spears`, 6 s)
-- ══════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- One pseudo-cast per client draws every caster's planted spears (pool castId "P02Field"). Entries keep their times
-- on their host cast's clock while it lives (so the gate's frozen holds freeze them too) and on the server clock after
-- (one offset cached per entry). Drawing is capped to the per-cast pool budget (Full 100, Reduced 40, newest first):
-- a drawing limit only, never a server cap (every planted spear exists and is pulled on the server).
local FIELD = { id = "P02Field", handles = {}, own = {}, events = {}, elements = {}, forms = {}, ownCount = 0 }
local FIELD_CAP = { Full = 100, Reduced = 40 }

local function fieldKey(cast)
	return tostring(cast.userId) .. "|" .. tostring(cast.casterKind) .. "|"
		.. (if cast.casterKind == "pet" then tostring(cast.speciesId) else "avatar")
end

local function hostNow(e)
	local host = e.host
	if host and not host.ended then
		local t = clockOf(host)
		e.offset = serverNow() - t
		return t
	end
	return serverNow() - (e.offset or 0)
end

-- Move an entry's times onto another cast's clock (a pulled spear follows the pulling cast).
local function rehost(e, cast)
	hostNow(e)
	local off = serverNow() - clockOf(cast)
	local shift = (e.offset or 0) - off
	e.plantAt += shift
	e.untilAt += shift
	e.host, e.offset = cast, off
end

-- A spear has landed: the field draws it stuck at `tip` (floor point), leaning along `dir` (into the ground).
local function plantSpear(cast, tip, dir, len, landAt, untilAt)
	local key = cast.fieldKey or fieldKey(cast)
	local f = cues[key]
	if not f then
		f = { entries = {} }
		cues[key] = f
	end
	local d = if dir.Magnitude > 1e-4 then dir.Unit else -UP
	local side = d:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local e = {
		pos = tip, dir = d, side = side, len = len, depth = math.clamp(len * 0.16, 1.6, 6),
		plantAt = landAt, untilAt = untilAt, host = cast, floorY = tip.Y,
	}
	hostNow(e)
	table.insert(f.entries, e)
	stats.planted += 1
	return e
end

local function releaseEntry(e)
	if e.h then
		local h = e.h
		e.h = nil
		pcall(function()
			h:Release()
		end)
		local i = table.find(FIELD.handles, h)
		if i then
			table.remove(FIELD.handles, i)
		end
	end
end

-- A pulled spear: it shudders, tears free (rising out along its own shaft), turns and flies tip first to the target,
-- arriving on the pulling part's time with a white-hot streak behind it over the whole line it strikes.
local function stepPulled(e, t)
	local p = e.pull
	local target = p.to + UP * p.h
	local rest = e.pos + e.dir * e.depth
	if t >= p.at then
		local a = 1 - lin(t, p.at, p.at + 0.3)
		poseLine(p.streak, p.start or rest, target, 0.9, a)
		law11Handle(p.streak, e.floorY) -- the field steps after the casts' law11Pass: fade its streaks here (Studio 3)
		if e.h then
			hide(e.h)
		end
		return a <= 0
	end
	local toDir = target - rest
	toDir = if toDir.Magnitude > 1e-3 then toDir.Unit else -e.dir
	if t < p.launch then
		local tear = smooth(ramp(t, p.tear, p.launch))
		local shake = math.sin(t * 70) * (1 - tear) * ramp(t, p.tear - 0.1, p.tear) * 0.25
		local dir = e.dir:Lerp(toDir, tear)
		dir = if dir.Magnitude > 1e-3 then dir.Unit else toDir
		local tip = rest - e.dir * ((e.depth + 1.5) * tear) + e.side * shake
		p.start = tip
		poseLance(e.h, tip - dir * e.len, dir, e.len, 1)
		return false
	end
	local u = lin(t, p.launch, p.at)
	local start = p.start or rest
	local tip = start:Lerp(target, u ^ 1.35)
	local dir = target - start
	dir = if dir.Magnitude > 1e-3 then dir.Unit else toDir
	poseLance(e.h, tip - dir * e.len, dir, e.len, 1)
	poseLine(p.streak, start, tip - dir * (e.len * 0.25), 0.9, 0.85)
	law11Handle(p.streak, e.floorY)
	return false
end

local function stepField()
	local q = qualityOf(FIELD)
	local cap = FIELD_CAP[q] or 100
	local drawn = 0
	for key, f in cues do
		for i = #f.entries, 1, -1 do -- newest first: the newest spears win the drawing budget
			local e = f.entries[i]
			local t = hostNow(e)
			local done
			if e.pull then
				if not e.h and drawn < cap then
					e.h = lance(FIELD, e.len)
				end
				done = stepPulled(e, t)
			else
				done = t >= e.untilAt + 0.05 or (e.dropAt ~= nil and t >= e.dropAt + 0.3)
			end
			if done then
				releaseEntry(e)
				table.remove(f.entries, i)
			elseif not e.pull and t >= e.plantAt then
				if not e.h then
					if drawn < cap then
						e.h = lance(FIELD, e.len)
					else
						stats.fieldSkipped += 1
					end
				end
				local age = t - e.plantAt
				local quiver = math.sin(age * 38) * math.exp(-age * 7) * 6
				local sink = ramp(t, e.untilAt - 0.45, e.untilAt) * 4
				local alpha = 1 - ramp(t, e.untilAt - 0.25, e.untilAt)
				if e.dropAt then
					sink += ramp(t, e.dropAt, e.dropAt + 0.3) * 4
					alpha *= 1 - ramp(t, e.dropAt, e.dropAt + 0.3)
				end
				local dir = CFrame.fromAxisAngle(e.side, rad(quiver)) * e.dir
				local tip = e.pos + e.dir * (e.depth + sink)
				poseLance(e.h, tip - dir * e.len, dir, e.len, alpha)
			elseif e.h and not e.pull then
				hide(e.h)
			end
			if e.h then
				drawn += 1
				law11Handle(e.h, e.floorY)
			end
		end
		if #f.entries == 0 then
			cues[key] = nil
		end
	end
	stats.fieldDrawn = drawn
end

-- At every accept: sync this caster's drawn spears to the server's live list (spears pruned when the caster left the
-- zone, or knocked out, fade), then hand the pulled spears to this cast.
local function readSpears(cast)
	local key = fieldKey(cast)
	cast.fieldKey = key
	local hook = cast.spears
	local f = cues[key]
	if type(hook) ~= "table" or not f then
		return
	end
	if type(hook.live) == "table" then
		for _, e in f.entries do
			if not e.pull and not e.dropAt then
				local t = hostNow(e)
				if t >= e.plantAt + 0.3 then
					local found = false
					for _, s in hook.live do
						if typeof(s.position) == "Vector3" and flat(s.position - e.pos).Magnitude < 1.5 then
							found = true
							break
						end
					end
					if not found then
						e.dropAt = t
					end
				end
			end
		end
	end
	local pull = hook.pull
	if type(pull) ~= "table" or type(pull.spears) ~= "table" then
		return
	end
	local partAt
	for _, p in partTimes(cast) do
		if p.index == pull.part then
			partAt = p.at
		end
	end
	partAt = partAt or cast.k.contactAt
	local to = if typeof(pull.to) == "Vector3" then floorAt(cast, pull.to) else cast.casterFloor
	local h = if cast.slot == "Q" then 7 else 3
	local n = 0
	for _, s in pull.spears do
		if typeof(s.position) ~= "Vector3" then
			continue
		end
		for _, e in f.entries do
			if not e.pull and flat(s.position - e.pos).Magnitude < 1.5 then
				rehost(e, cast)
				local stagger = (n % 6) * 0.02
				e.pull = {
					at = partAt, tear = partAt - 0.42 + stagger, launch = partAt - 0.2 + stagger * 0.5, to = to, h = h,
					streak = lineMesh(cast, ART.core, 0.9),
				}
				n += 1
				stats.pulled += 1
				break
			end
		end
	end
	cast.pulledCount = n
end

-- ══════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- Thrown spears
-- ══════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- o = { len, show, launch, land, from = fn(t) -> tip before launch (or Vector3), fromDir = fn(t) -> dir (or Vector3),
--       to = buried tip point, arc?, streak = width?, plant = { tip, dir, untilAt }?, fade = s after landing (unplanted),
--       grow = true (the spear slides out of its ring tip first over 0.15 s), onLand = fn() }
local function throwSpear(cast, o)
	local h = lance(cast, o.len)
	local line = if o.streak then lineMesh(cast, ART.core, o.streak) else nil
	local landed = false
	local launchTip
	local function value(v, t)
		return if type(v) == "function" then v(t) else v
	end
	element(cast, function(t)
		if t < o.show then
			hide(h)
			hide(line)
			return true
		end
		if t < o.launch then
			local tip = value(o.from, t)
			local dir = value(o.fromDir, t)
			local g = if o.grow then outBack(lin(t, o.show, o.show + 0.15)) else 1
			local len = o.len * math.max(0.05, g)
			poseLance(h, tip - dir * len, dir, len, math.min(1, lin(t, o.show, o.show + 0.06)))
			launchTip = tip
			hide(line)
			return true
		end
		local start = launchTip or value(o.from, o.launch)
		if t < o.land then
			local u = lin(t, o.launch, o.land)
			local e = u ^ 1.4
			local tip = start:Lerp(o.to, e) + UP * ((o.arc or 0) * math.sin(math.pi * u))
			local dir = o.to - start
			dir = if dir.Magnitude > 1e-3 then dir.Unit else -UP
			poseLance(h, tip - dir * o.len, dir, o.len, 1)
			poseLine(line, start, tip - dir * (o.len * 0.3), o.streak, 0.9)
			return true
		end
		if not landed then
			landed = true
			if o.plant then
				plantSpear(cast, o.plant.tip, o.plant.dir, o.len, o.land, o.plant.untilAt)
				hide(h)
			end
			if o.onLand then
				o.onLand()
			end
		end
		local fadeLine = 1 - lin(t, o.land, o.land + 0.28)
		poseLine(line, start, o.to, o.streak, 0.9 * fadeLine)
		if not o.plant then
			local a = 1 - lin(t, o.land, o.land + (o.fade or 0.18))
			local dir = o.to - start
			dir = if dir.Magnitude > 1e-3 then dir.Unit else -UP
			poseLance(h, o.to - dir * o.len, dir, o.len, a)
			return a > 0 or fadeLine > 0
		end
		return fadeLine > 0
	end)
	return h
end

-- The server's plant points for a part (abilityKit.hook.spears.plants), dropped to the floor; `fallback()` otherwise.
local function planPoints(cast, partIndex, fallback)
	local hook = cast.spears
	if type(hook) == "table" and type(hook.plants) == "table" then
		for _, plan in hook.plants do
			if plan.part == partIndex and type(plan.points) == "table" and #plan.points > 0 then
				local out = {}
				for _, p in plan.points do
					if typeof(p) == "Vector3" then
						table.insert(out, (floorAt(cast, Vector3.new(p.X, cast.floorY, p.Z))))
					end
				end
				return out, plan.lifetime or 6
			end
		end
	end
	local out = {}
	for _, p in fallback() do
		table.insert(out, (floorAt(cast, Vector3.new(p.X, cast.floorY, p.Z))))
	end
	return out, 6
end

local function partAt(parts, index, default)
	for _, p in parts do
		if p.index == index then
			return p
		end
	end
	return parts[index] or default
end

local M = {}

-- ── M1 Primary cut: two wing cuts of gold-edged feathers, each throwing a spear on as a line 24 long; the finisher
-- opens three rings abreast and throws three spears that stay planted ─────────────────────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local o = cast.casterFloor
	local rgt = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	if beat <= 2 then
		-- The cut: five ivory feather vanes (9 long) fan from the shoulder in a plane tilted 35 deg (right wing high on the
		-- right, left wing mirrored), sweep from behind that side across the front (R-0.03 .. C+0.06), a gold crescent of
		-- light with a white-hot edge leaves the leading feather at C and flies out to 0.75 of the fan, a slate haze
		-- crescent behind it; the leading feather's spear (10 long) flies on as a 24-long line.
		local side = if beat == 1 then 1 else -1
		local tilt = rad(35) * side
		local lat = (rgt * math.cos(tilt) + UP * math.sin(tilt)).Unit * side
		local normal = dir:Cross(lat).Unit
		local nF = if reduced then 3 else 5
		local vanes = {}
		for i = 1, nF do
			vanes[i] = feather(cast, 9 - (i - 1) * 0.6)
		end
		local function rootAt()
			local s = socketOf(cast)
			return Vector3.new(s.X, math.max(s.Y, o.Y + 3.5), s.Z) + rgt * (side * 1.2)
		end
		local function sweepAngle(t)
			-- -110 deg (behind on that side) to +40 deg (across the front)
			return rad(-110 + 150 * smooth(lin(t, R - 0.03, C + 0.06)))
		end
		element(cast, function(t)
			local a = ramp(t, W, W + 0.06) * (1 - ramp(t, C + 0.12, C + 0.3))
			local root = rootAt()
			local base = sweepAngle(t)
			for i, h in vanes do
				local ai = base - rad(14) * (i - 1)
				local along = dir * math.cos(ai) + lat * math.sin(ai) * -1
				poseFeather(h, root, along, normal, 9 - (i - 1) * 0.6, a)
			end
			return t < C + 0.3
		end)
		-- The crescent of light: CrescentThick gold body, CrescentThin white-hot edge, slate haze behind (no outline).
		local w = if beat == 1 then 20 else 18
		local hgt = 9
		local body = acquire(cast, "CrescentThick", { material = Enum.Material.Neon, color = ART.gold, transparency = 0, outline = false, size = Vector3.new(w, w * 0.07, hgt) })
		local edge = acquire(cast, "CrescentThin", { material = Enum.Material.Neon, color = ART.core, transparency = 0, outline = false, size = Vector3.new(w * 0.92, w * 0.02, hgt * 0.9) })
		local back = not reduced and haze(cast, "CrescentThick", Vector3.new(w * 1.1, w * 0.08, hgt * 1.1)) or nil
		local reach = (fp.radius or 27.2) * 0.75
		local roll = -side * rad(35)
		element(cast, function(t)
			if t < C - 0.02 then
				hide(body)
				hide(edge)
				hide(back)
				return true
			end
			local u = lin(t, C - 0.02, C + 0.14)
			local fade = 1 - lin(t, C + 0.18, C + 0.4)
			local s = 0.5 + 0.5 * outBack(math.min(1, u * 1.4))
			local p = o + dir * (3 + (reach - 3) * smooth(u)) + UP * (hgt * 0.5 * s + 0.6)
			local cf = look(p, dir) * CFrame.Angles(0, 0, roll) * CFrame.Angles(rad(90), 0, 0)
			if body then
				body:SetSize(Vector3.new(w * s, w * 0.07 * s, hgt * s))
				body:PivotTo(cf)
				body:SetTransparency(1 - fade)
			end
			if edge then
				edge:SetSize(Vector3.new(w * 0.92 * s, w * 0.02 * s, hgt * 0.9 * s))
				edge:PivotTo(cf * CFrame.new(0, 0, -0.5 * s))
				edge:SetTransparency(1 - fade)
			end
			if back then
				back:SetSize(Vector3.new(w * 1.1 * s, w * 0.08 * s, hgt * 1.1 * s))
				back:PivotTo(cf * CFrame.new(0, 0, 0.8 * s))
				back:SetTransparency(1 - 0.55 * fade)
			end
			return fade > 0
		end)
		-- The spear on the leading feather, then the 24-long line down the cut.
		local lineEnd = o + dir * 24 + rgt * (side * -3) + UP * 2
		throwSpear(cast, {
			len = 10, show = R - 0.03, launch = C, land = C + 0.12, streak = 0.55, fade = 0.12,
			from = function(t)
				local ai = sweepAngle(t)
				local along = dir * math.cos(ai) + lat * math.sin(ai) * -1
				return rootAt() + along * 9
			end,
			fromDir = function(t)
				local ai = sweepAngle(t) + rad(60)
				return (dir * math.cos(ai) + lat * math.sin(ai) * -1).Unit
			end,
			to = lineEnd,
			onLand = function()
				spearStrike(cast, Vector3.new(lineEnd.X, o.Y, lineEnd.Z), 10)
			end,
		})
		at(cast, C, function()
			featherShed(cast, rootAt() + dir * 3, 14)
		end)
		return
	end
	-- Finisher: three rings of gold light open abreast at shoulder height (W..R), a spear 14 long slides out of each
	-- point first, all three fly at R and land at C on the server's plant points, planted for 6 s.
	local pts, life = planPoints(cast, 1, function()
		local r = (fp.radius or 32) * 0.8
		return { o + turnFlat(dir, -12) * r, o + dir * r, o + turnFlat(dir, 12) * r }
	end)
	local untilAt = C + life
	for i, pt in pts do
		local sideOff = (i - (#pts + 1) * 0.5) * 7
		local ringC = o + dir * 3 + rgt * sideOff + UP * 10
		local aim = pt - ringC
		aim = if aim.Magnitude > 1e-3 then aim.Unit else dir
		local ring = ringMesh(cast, 7)
		local openAt = W + 0.03 * i
		element(cast, function(t)
			local s = outBack(lin(t, openAt, openAt + 0.16))
			local a = 1 - lin(t, C + 0.05, C + 0.3)
			poseRing(ring, ringC, aim, 7 * s, if t < openAt then 0 else a, t * 3)
			return t < C + 0.3
		end)
		local stuck = (aim * Vector3.new(1, 0, 1)).Unit * 0.55 - UP * 0.83
		throwSpear(cast, {
			len = 14, show = R - 0.16, launch = R, land = C, streak = 0.7, grow = true,
			from = ringC + aim * 2, fromDir = aim,
			to = pt + stuck.Unit * 1.6,
			plant = { tip = pt, dir = stuck.Unit, untilAt = untilAt },
			onLand = if i == 2 or #pts == 1 then function()
				spearStrike(cast, pt, 16)
				groundRing(cast, pt, 14)
			end else nil,
		})
	end
	at(cast, R, function()
		featherShed(cast, o + UP * 8 + dir * 2, 16)
	end)
end

-- ── E Gilded Spearfall: a dozen rings of gold light open in a slanted row overhead; a 16-long spear drops from each
-- and they land in sequence across the disc and stay standing. Tier 2 second set piece: a lattice of light snaps
-- between the standing spears (part 3, Push) ───────────────────────────────────────────────────────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local p1 = partAt(parts, 1, { at = C })
	local p2 = partAt(parts, 2, { at = C + 0.35 })
	local p3 = partAt(parts, 3, { at = C + 0.8 })
	local reduced = qualityOf(cast) == "Reduced"
	local fp1 = p1.footprint or (cast.fp.parts and cast.fp.parts[1]) or cast.fp
	local centre = floorAt(cast, Vector3.new((fp1.origin or (o + dir * 26)).X, cast.floorY, (fp1.origin or (o + dir * 26)).Z))
	local radius = fp1.radius or 22
	local pts, life = planPoints(cast, 1, function()
		local out = {}
		local rowDir = turnFlat(dir, 40)
		local across = right(rowDir)
		for i = 1, 12 do
			local u = (i - 1) / 11
			table.insert(out, centre + rowDir * (-0.8 * radius + 1.6 * radius * u) + across * (if i % 2 == 1 then -3 else 3))
		end
		return out
	end)
	local untilAt = p1.at + life
	local n = #pts
	-- Spears fall 35 deg off vertical toward the caster, so the rings tilt toward the follow camera (ellipses, never
	-- edge-on) and every spear is seen side-on as it drops. Rings sit 17-26 up (Decisions: framing).
	local fall = (-dir * 0.57 - UP * 0.82).Unit
	local vol = ringVolume(cast, centre + UP * 22 + dir * 12, Vector3.new(radius * 2.2, 12, radius * 2.4), n + 2, (C + 0.6) - W, 20)
	local strikes = if reduced then 2 else 4
	for i, pt in pts do
		local u = if n > 1 then (i - 1) / (n - 1) else 0.5
		local h = 17 + 8 * u + (i % 2) * 1.5
		local ringC = pt - fall * (h / 0.82)
		local openAt = W + 0.12 + (R - W - 0.3) * u * 0.85
		local landAt = C - 0.12 + 0.24 * u
		local dropAt = landAt - 0.16
		local ring = ringMesh(cast, 8.5)
		element(cast, function(t)
			local s = outBack(lin(t, openAt, openAt + 0.18))
			local a = if t < openAt then 0 else (1 - lin(t, landAt + 0.25, landAt + 0.6))
			poseRing(ring, ringC, fall, 8.5 * s, a, t * 2.4 + i)
			return t < landAt + 0.6
		end)
		at(cast, openAt, function()
			ringPuff(vol, ringC)
		end)
		local strikeHere = (i - 1) % math.max(1, math.floor(n / strikes)) == 0
		throwSpear(cast, {
			len = 16, show = R - 0.25 + 0.1 * u, launch = dropAt, land = landAt, streak = 0.8, grow = true,
			from = function(t)
				return ringC + fall * (4 * smooth(lin(t, R - 0.25 + 0.1 * u, dropAt)))
			end,
			fromDir = fall,
			to = pt + fall * 2.5,
			plant = { tip = pt, dir = fall, untilAt = untilAt },
			onLand = if strikeHere then function()
				spearStrike(cast, pt, 14)
			end else nil,
		})
	end
	-- Floor: a slate spell circle under the disc (palette dark floor art, never a bright disc), gold ground rings at the
	-- parts and slate dust.
	local floorRing = ringMesh(cast, radius * 1.9, ART.dark, Enum.Material.SmoothPlastic)
	element(cast, function(t)
		local a = ramp(t, C - 0.15, C) * (1 - ramp(t, E - 0.5, E - 0.1)) * 0.55
		poseRing(floorRing, centre + UP * 0.08, UP, radius * 1.9, a, t * 0.6)
		return t < E
	end)
	at(cast, p1.at, function()
		groundRing(cast, centre, radius * 2)
		if not reduced then -- Reduced emitter budget (8): the part-3 flare must still fit
			slateDust(cast, centre, radius * 1.4)
		end
	end)
	if not reduced then
		at(cast, p2.at, function()
			groundRing(cast, centre, radius * 1.6)
		end)
	end
	-- Part 3: the lattice of light between neighbouring standing spears (white-hot, cooling to gold), a flare and ring.
	local nLinks = if reduced then math.min(6, n - 1) else n - 1
	local step = math.max(1, math.floor((n - 1) / math.max(1, nLinks)))
	local links = {}
	for i = 1, n - 1, step do
		local j = math.min(n, i + step)
		local a = pts[i] - fall * 9
		local b = pts[j] - fall * 9
		table.insert(links, { h = lineMesh(cast, ART.core, 0.7), a = a, b = b })
	end
	element(cast, function(t)
		local on = lin(t, p3.at - 0.08, p3.at)
		local fade = 1 - lin(t, p3.at + 0.25, p3.at + 0.7)
		for _, l in links do
			if on <= 0 or fade <= 0 then
				hide(l.h)
			else
				poseLine(l.h, l.a, l.a:Lerp(l.b, on), 0.7, fade)
				if l.h and not l.h.released then
					l.h:SetColor(ART.core:Lerp(ART.gold, lin(t, p3.at + 0.05, p3.at + 0.4)))
				end
			end
		end
		return t < p3.at + 0.7
	end)
	at(cast, p3.at, function()
		convergeFlare(cast, centre + UP * 7, 26)
		groundRing(cast, centre, radius * 2.2)
	end)
	at(cast, R - 0.05, function()
		featherShed(cast, o + UP * 7, 16)
	end)
end

-- ── F Wingguard fan: seven 18-long spears rise point-out from rings on the floor as a palisade in front of the
-- caster (Guard), then fire outward across the fan and plant at its arc ─────────────────────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local fp = cast.fp
	local radius = fp.radius or 35.7
	local reduced = qualityOf(cast) == "Reduced"
	local pts, life = planPoints(cast, 1, function()
		local out = {}
		local open = (fp.angle or 160) * 0.85
		for i = 1, 7 do
			table.insert(out, o + turnFlat(dir, -open * 0.5 + open * (i - 1) / 6) * (radius * 0.85))
		end
		return out
	end)
	local untilAt = C + life
	local sweep = (fp.sweep and fp.sweep.duration) or 0.25
	local landAt = C + sweep * 0.85
	for i, pt in pts do
		local dI = unitFlat(pt - o, dir)
		local base = o + dI * 5
		local stand = (UP * math.cos(rad(20)) + dI * math.sin(rad(20))).Unit
		local riseAt = W + 0.04 + 0.025 * i
		local ring = ringMesh(cast, 4)
		element(cast, function(t)
			local s = outBack(lin(t, riseAt - 0.06, riseAt + 0.1))
			local a = 1 - lin(t, C + 1.2, E - 0.1)
			poseRing(ring, base + UP * 0.15, UP, 4 * s, if t < riseAt - 0.06 then 0 else a * 0.9, t * 2)
			return t < E
		end)
		local stuck = (dI * 0.8 - UP * 0.6).Unit
		throwSpear(cast, {
			len = 18, show = riseAt, launch = R + 0.02, land = landAt, streak = 0.8,
			from = function(t)
				local rise = smooth(lin(t, riseAt, riseAt + 0.22))
				local turn = smooth(lin(t, R - 0.08, R + 0.02))
				local d = stand:Lerp(dI, turn * 0.8).Unit
				return base - UP * 1 + stand * (18 * rise) + d * 0.01
			end,
			fromDir = function(t)
				local turn = smooth(lin(t, R - 0.08, R + 0.02))
				return stand:Lerp((dI - UP * 0.1).Unit, turn).Unit
			end,
			to = pt + stuck * 2.2,
			plant = { tip = pt, dir = stuck, untilAt = untilAt },
			onLand = if (i == 1 or i == 4 or i == 7) and not (reduced and i ~= 4) then function()
				spearStrike(cast, pt, 13)
			end else nil,
		})
	end
	at(cast, R, function()
		featherShed(cast, o + UP * 6 + dir * 3, 18)
	end)
	at(cast, C, function()
		groundRing(cast, o, radius * 1.7)
		slateDust(cast, o + dir * 6, 18)
	end)
end

-- ── R Talon cross: a short dive; the talons carve a planted cross of two standing claw slashes 16 tall along the two
-- arms (16 x 50 at right angles); every planted spear on the field tears free and flies to the cross's centre ─────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local reduced = qualityOf(cast) == "Reduced"
	local pA = partAt(parts, 1, { at = C })
	local pB = partAt(parts, 2, { at = C + 0.15 })
	local pC = partAt(parts, 3, { at = C + 0.5 })
	local centre = if pC.footprint and pC.footprint.origin then pC.footprint.origin else (o + dir * 24)
	centre = floorAt(cast, Vector3.new(centre.X, cast.floorY, centre.Z))
	local H = 16
	local arms = {}
	for idx, p in { pA, pB } do
		local fpA = p.footprint
		local d = if fpA and typeof(fpA.direction) == "Vector3" then unitFlat(fpA.direction, dir) else turnFlat(dir, if idx == 1 then 45 else -45)
		local L = (fpA and fpA.length) or 50
		local start = if fpA and fpA.origin then Vector3.new(fpA.origin.X, cast.floorY, fpA.origin.Z) else centre - d * (L * 0.5)
		table.insert(arms, { d = d, L = L, start = start, at = p.at })
	end
	for _, arm in arms do
		local slash = acquire(cast, "ClawCut3", { material = Enum.Material.Neon, color = ART.gold, transparency = 0, outline = false, size = Vector3.new(arm.L, H, 0.6) })
		local shade = not reduced and haze(cast, "ClawCut3", Vector3.new(arm.L * 1.03, H * 1.05, 0.8)) or nil
		local groove = lineMesh(cast, ART.core, 1.0)
		local normal = arm.d:Cross(UP).Unit
		local towardCam = cameraPos() and flat(cameraPos() - centre) or -dir
		local behind = if normal:Dot(towardCam) > 0 then -normal else normal -- the haze sits on the far side
		element(cast, function(t)
			local carve = smooth(lin(t, arm.at - 0.07, arm.at + 0.03))
			local fade = 1 - lin(t, pC.at + 0.35, E - 0.2)
			if carve <= 0.01 or fade <= 0 then
				hide(slash)
				hide(shade)
				hide(groove)
				return t < E
			end
			local len = arm.L * carve
			local mid = arm.start + arm.d * (len * 0.5)
			local cf = CFrame.fromMatrix(mid + UP * (H * 0.5), arm.d, UP)
			if slash then
				slash:SetSize(Vector3.new(len, H, 0.6))
				slash:PivotTo(cf)
				slash:SetTransparency(1 - fade)
			end
			if shade then
				shade:SetSize(Vector3.new(len * 1.03, H * 1.05, 0.8))
				shade:PivotTo(cf + behind * 0.9)
				shade:SetTransparency(1 - 0.5 * fade)
			end
			local gw = 1.0 * (1 - 0.5 * lin(t, arm.at + 0.1, pC.at + 0.4))
			poseLine(groove, arm.start + UP * 0.15, arm.start + arm.d * len + UP * 0.15, gw, 0.95 * (1 - lin(t, E - 0.5, E - 0.05)))
			if groove and not groove.released then
				groove:SetColor(ART.core:Lerp(ART.deep, lin(t, arm.at + 0.05, arm.at + 0.6)))
			end
			return t < E
		end)
		-- Niagara path layer: carve sparks ride the talon front along the arm.
		at(cast, arm.at - 0.07, function()
			speciesBurst(cast, "CarveSparks", {
				at = function()
					local tt = clockOf(cast)
					local c = smooth(lin(tt, arm.at - 0.07, arm.at + 0.03))
					return CFrame.new(arm.start + arm.d * (arm.L * c) + UP * 1)
				end,
				size = 16, loopFor = 0.16, color = TINT,
			}, { "Energy", "SparkShower" })
		end)
		at(cast, arm.at, function()
			slateDust(cast, arm.start + arm.d * (arm.L * 0.5), 20)
		end)
	end
	-- The centre: the pulled spears converge (the field flies them, readSpears), a white-hot comic star 10 tall and the
	-- convergence flare, a gold ground ring the size of the centre disc.
	local star = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = ART.core, transparency = 0, outline = false, size = Vector3.new(1, 0.93, 0.12) })
	local discR = (pC.footprint and pC.footprint.radius) or 13.6
	element(cast, function(t)
		local s = outBack(lin(t, pC.at - 0.03, pC.at + 0.1))
		local fade = 1 - lin(t, pC.at + 0.15, pC.at + 0.5)
		if t < pC.at - 0.03 or fade <= 0 then
			hide(star)
			return t < pC.at + 0.5
		end
		if star then
			local d = 10 * s
			star:SetSize(Vector3.new(d, d * 0.93, d * 0.12))
			star:PivotTo(facingCamera(centre + UP * (d * 0.5 + 0.5), 0))
			star:SetTransparency(1 - fade)
			star:SetColor(ART.core:Lerp(ART.hot, lin(t, pC.at, pC.at + 0.3)))
		end
		return t < pC.at + 0.5
	end)
	at(cast, pC.at, function()
		convergeFlare(cast, centre + UP * 5, 30)
		groundRing(cast, centre, discR * 2)
	end)
	at(cast, C - 0.04, function()
		featherShed(cast, o + dir * 12 + UP * 3, 14)
	end)
end

-- ── Q Golden Phalanx: it rises and spreads its wings; behind it the slate-blue sky fills with a hundred rings of gold
-- light rank on rank, a spear point in each; it brings its wings forward; three volleys, each denser, fire down the
-- lane and stay planted, bristling; one spear 50 long comes last ───────────────────────────────────────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local rgt = right(dir)
	local parts = partTimes(cast)
	local reduced = qualityOf(cast) == "Reduced"
	local vol1 = partAt(parts, 1, { at = C })
	local vol2 = partAt(parts, 2, { at = C + 0.45 })
	local vol3 = partAt(parts, 3, { at = C + 0.9 })
	local last = partAt(parts, 4, { at = C + 1.45 })
	local laneFp = vol1.footprint or (cast.fp.parts and cast.fp.parts[1]) or cast.fp
	local laneLen = laneFp.length or 130
	local laneW = laneFp.width or 34
	local laneO = if laneFp.origin then Vector3.new(laneFp.origin.X, cast.floorY, laneFp.origin.Z) else o

	-- Sky: slate blue-grey overcast through the shared arbiter (one per client; a second Q extends it).
	local piece
	local ok = pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	if not ok then
		piece = nil
	end
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local grey = smooth(lin(t, W, R - 0.2)) * (1 - smooth(lin(t, E - 0.9, E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.32 * grey) },
			ColorCorrection = { Contrast = 0.1 * grey, Saturation = -0.22 * grey,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(232, 238, 248), grey) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The formation: 10 ranks x 10 files raked up and away above the lane (rank r: 22 + 11r ahead, 14 + 3.6r up, 30 + 5r
	-- wide), so every rank sits inside the default frame (Decisions: colossus framing). Slots run rank by rank.
	local slots = {}
	for r = 0, 9 do
		local span = 30 + 5 * r
		for f = 0, 9 do
			local x = (f / 9 - 0.5) * span + (if r % 2 == 1 then span / 36 else -span / 36)
			table.insert(slots, {
				r = r, f = f,
				pos = o + dir * (22 + 11 * r) + rgt * x + UP * (14 + 3.6 * r),
				openAt = W + 0.25 + (R - 0.35 - W - 0.25) * (r / 9) + 0.012 * f,
			})
		end
	end
	table.sort(slots, function(a, b)
		if a.r ~= b.r then
			return a.r < b.r
		end
		return math.abs(a.f - 4.5) < math.abs(b.f - 4.5)
	end)
	local life = (last.at + 0.3) - (W + 0.25)
	local vol = ringVolume(cast, o + dir * 70 + UP * 30, Vector3.new(80, 40, 110), 100, life, 12)
	for _, s in slots do
		at(cast, s.openAt, function()
			ringPuff(vol, s.pos)
		end)
	end
	local laneMid = laneO + dir * (laneLen * 0.55)
	-- Hard rings (SigilRing, hot gold-white, facing down the lane): two files in every rank (Reduced: ranks 0, 4, 9) so
	-- the solid formation reaches the top rank; each grows with its rank so far ranks keep their apparent size.
	local hardSlots = {}
	for _, s in slots do
		local pick = s.f == 1 + s.r % 2 or s.f == 8 - s.r % 2
		if pick and (not reduced or s.r == 0 or s.r == 4 or s.r == 9) then
			table.insert(hardSlots, s)
		end
	end
	for i, s in hardSlots do
		local dR = 5 + 0.9 * s.r
		local ring = ringMesh(cast, dR, ART.core:Lerp(ART.hot, 0.35)) -- warm gold-white thin rings: the white core under the grade
		local face = laneMid - s.pos
		face = if face.Magnitude > 1e-3 then face.Unit else dir
		element(cast, function(t)
			local sc = outBack(lin(t, s.openAt, s.openAt + 0.2))
			local a = if t < s.openAt then 0 else (1 - lin(t, last.at, last.at + 0.5))
			poseRing(ring, s.pos, face, dR * sc, a, t * 2 + i)
			return t < last.at + 0.5
		end)
	end
	-- Volleys: the server's plant points per part (8, 12, 16). Hard spears fly from the front slots; at Reduced every
	-- third. Every plant point becomes a planted spear (the field) whether or not a hard spear flew to it.
	local volleys = { vol1, vol2, vol3 }
	local slotIx = 0
	local untilBase = 6
	for v, part in volleys do
		local pts, plife = planPoints(cast, v, function()
			local counts = { 8, 12, 16 }
			local out = {}
			local files = 4
			local rows = math.ceil(counts[v] / files)
			for row = 1, rows do
				local u = if rows > 1 then (row - 1) / (rows - 1) else 0.5
				for f = 1, files do
					local vv = ((f - 1 + (if row % 2 == 0 then 0.5 else 0)) / files) - 0.5 + 0.5 / files
					table.insert(out, laneO + dir * (laneLen * (0.15 + 0.8 * u)) + rgt * (laneW * 0.8 * vv))
				end
			end
			return out
		end)
		untilBase = plife
		local nStrikes = 0
		for j, pt in pts do
			slotIx += 1
			-- Studio 3: volley spears leave slots spread through every rank (36 of 100), so their streaks run from the
			-- top ranks to the lane and the formation reads as one structure standing on the field.
			local s = slots[math.min(#slots, math.floor((slotIx - 1) * #slots / 36) + 1)]
			local hard = not reduced or (slotIx % 3 == 1)
			local start = s.pos
			local fly = pt - start
			fly = if fly.Magnitude > 1e-3 then fly.Unit else (dir - UP).Unit
			local launch = part.at - 0.24 + 0.006 * (j % 5)
			local strikeHere = j == 1 or j == math.ceil(#pts / 2) or j == #pts
			local function landFx()
				if strikeHere and nStrikes < (if reduced then 1 else 3) then
					nStrikes += 1
					spearStrike(cast, pt, 15)
				end
			end
			if hard then
				throwSpear(cast, {
					len = 14, show = s.openAt + 0.12, launch = launch, land = part.at, streak = 1.0, grow = true,
					from = start, fromDir = fly, to = pt + fly * 2.2,
					plant = { tip = pt, dir = fly, untilAt = part.at + plife },
					onLand = landFx,
				})
			else
				at(cast, part.at, function()
					plantSpear(cast, pt, fly, 14, part.at, part.at + plife)
					landFx()
				end)
			end
		end
		-- The rest of the formation fires as streaks (Niagara SpeedCone) with every volley.
		at(cast, part.at - 0.22, function()
			local from = o + dir * 60 + UP * 30
			local v3 = (laneMid - from).Unit * 190
			burst(cast, "Impact", "SpeedCone", { at = from, count = if reduced then 3 else 6 + 2 * v, spread = 28, velocity = v3, streak = true, size = 12, color = { emissive = ART.hot, dark = ART.dark } })
		end)
		if not reduced or v == 3 then
			at(cast, part.at, function()
				groundRing(cast, laneO + dir * (laneLen * (0.3 + 0.2 * v)), laneW * 1.2)
			end)
		end
	end
	-- Lane edges light up as floor art in deep gold (never a bright floor disc).
	local edges = { lineMesh(cast, ART.deep, 0.8), lineMesh(cast, ART.deep, 0.8) }
	element(cast, function(t)
		local a = ramp(t, C - 0.05, C + 0.1) * (1 - ramp(t, E - 0.6, E - 0.1)) * 0.9
		for i, h in edges do
			local sideV = rgt * ((if i == 1 then -1 else 1) * laneW * 0.5)
			poseLine(h, laneO + sideV + UP * 0.12, laneO + sideV + dir * (laneLen * smooth(lin(t, C - 0.05, C + 0.3))) + UP * 0.12, 0.8, a)
		end
		return t < E
	end)
	-- The last spear, 50 long: a great ring (16) opens at the formation's heart, the spear slides out of it and flies
	-- to the server's last plant point, where it stands planted.
	local bigC = o + dir * 64 + UP * 28
	local lastPts, llife = planPoints(cast, 4, function()
		return { laneO + dir * (laneLen * 0.6) }
	end)
	local lp = lastPts[1] or (laneO + dir * 78)
	local bigFly = (lp - bigC).Unit
	local bigRing = ringMesh(cast, 16, ART.hot)
	element(cast, function(t)
		local s = outBack(lin(t, last.at - 0.7, last.at - 0.45))
		local a = if t < last.at - 0.7 then 0 else (1 - lin(t, last.at + 0.1, last.at + 0.6))
		poseRing(bigRing, bigC, bigFly, 16 * s, a, t * 1.5)
		return t < last.at + 0.6
	end)
	throwSpear(cast, {
		len = 50, show = last.at - 0.5, launch = last.at - 0.18, land = last.at, streak = 2.2, grow = true,
		from = bigC + bigFly * 4, fromDir = bigFly, to = lp + bigFly * 6,
		plant = { tip = lp, dir = bigFly, untilAt = last.at + (llife or untilBase) },
		onLand = function()
			convergeFlare(cast, lp + UP * 8, 44)
			spearStrike(cast, lp, 30)
			groundRing(cast, lp, laneW * 2)
			if not reduced then
				slateDust(cast, lp, 30)
			end
		end,
	})
	local star = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = ART.core, transparency = 0, outline = false, size = Vector3.new(1, 0.93, 0.12) })
	element(cast, function(t)
		local s = outBack(lin(t, last.at - 0.02, last.at + 0.12))
		local fade = 1 - lin(t, last.at + 0.2, last.at + 0.6)
		if t < last.at - 0.02 or fade <= 0 then
			hide(star)
			return t < last.at + 0.6
		end
		if star then
			local d = 16 * s
			star:SetSize(Vector3.new(d, d * 0.93, d * 0.12))
			star:PivotTo(facingCamera(lp + UP * (d * 0.5), 0))
			star:SetTransparency(1 - fade)
		end
		return t < last.at + 0.6
	end)
	at(cast, R - 0.1, function()
		featherShed(cast, o + UP * 10, 26)
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle (on the cast clock; casts end on it, never on a real-time net, G19)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function endCast(cast)
	if cast.ended then
		return
	end
	-- Planted spears hosted by this cast switch to the server clock with the offset cached on their last frame.
	for _, f in cues do
		for _, e in f.entries do
			if e.host == cast then
				hostNow(e)
			end
		end
	end
	cast.ended = true
	for _, h in cast.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	for _, v in cast.volumes or {} do
		pcall(Flip.VolumeEnd, v)
	end
	cast.volumes = nil
	freeOwn(cast)
	table.clear(cast.forms)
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
		or (typeof(k.direction) == "Vector3" and k.direction)
		or (fp.parts and fp.parts[1] and typeof(fp.parts[1].direction) == "Vector3" and fp.parts[1].direction)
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
		spears = type(hook.spears) == "table" and hook.spears or nil,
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
	-- R's MULTI arms are turned +-45 deg off the aim: the cast aim comes from the kit payload first (directionOf), and
	-- falls back to the first part only when the payload carries none.
	cast.dir = directionOf(k, fp, origin)
	if cast.slot == "R" and typeof(k.direction) ~= "Vector3" and fp.parts and fp.parts[3] and fp.parts[3].origin then
		cast.dir = unitFlat(fp.parts[3].origin - cast.casterFloor, cast.dir)
	end
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	-- The spear field first: sync to the server's live spears and hand the pulled ones to this cast.
	local okRead, errRead = pcall(readSpears, cast)
	if not okRead then
		warn("[P02] spears: " .. tostring(errRead))
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[P02] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[P02] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[P02] element: " .. tostring(alive))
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
	local ok, err = pcall(stepField)
	if not ok then
		warn("[P02] field: " .. tostring(err))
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

local MESHES = { "Lance", "SigilRing", "BeamCylinder", "FeatherBlade", "CrescentThick", "CrescentThin", "ClawCut3", "StarBurst" }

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
	-- body belongs to the universal avatar cast clip: P02 writes no avatar joints; its rings and spears ride the hand.
	RunService:BindToRenderStep("SpearwingCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(cues) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "RingGate" }, { SPECIES_LIB, "SpearStrike" }, { SPECIES_LIB, "ConvergeFlare" },
			{ SPECIES_LIB, "CarveSparks" }, { SPECIES_LIB, "FeatherShed" },
			{ "Energy", "RingPulse" }, { "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "EnergyMotes" },
			{ "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "SpeedCone" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("SpearwingGyrfalconStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "SpearwingGyrfalconStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live P02 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no P02 companion" }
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
