--!nonstrict
-- S53 Clearbell species hero layers (pet ability overhaul, Phase 4 batch 6). Loaded by CastDirector's species loader.
-- Template seam: batch 5 S20 (Rainlope) (skinned body-plan rig, channel -> bone map, J3 Reduced fix, K3 law 11 fix,
-- SkySetPiece). Decisions: D:\Roblox\SuperheroPetsbility\S53\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S53". The Cast Director draws the shared spectacle stack; this module
-- draws Clearbell's own invisibility: violet tentacle tips flashing in from nowhere on the stings, six jelly clones that
-- lash inward round the pack (five fade, the sixth is real), the faceted bubble that pops in a 14-tall glitter ring wall,
-- R's invisible wall shown only by the dust it pushes and the enemies it hits, and the Q: the
-- world greying under a ripple of invisibility, a hundred sting flashes from nowhere, the field snapping back and the
-- 30-across moon jelly (clear glass bell, strong violet rim, four opaque violet gonad rings, tentacles to the floor)
-- hanging 40 up and dropping. Every hero has a white-violet core, a saturated violet body and a deep violet-black haze.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map); it is hidden only inside F's pop, E's clone beat and the Q's invisible field. Avatar casts
-- never pose the avatar: the stings come from nowhere and a violet glint marks the hand.
--
-- Hook "Invisible" (server op `ambush`): abilityKit.hook.ambush = { ambush, after, part, idleFor }. Between moves every
-- S53 pet fades its own parts (LocalTransparencyModifier) over `after` s from its last tail: its owner keeps a faint
-- violet outline, others see nothing. An ambush cast draws a violet crit flash on its first damaging part.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, K3 per-part pass and probe plan).
-- The Q's grey world goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus five species systems from
-- /Game/AbilityLib/Species/S53 (NS_StingFlash, NS_GlitterPop, NS_FadeRipple, NS_VioletHaze, NS_PushDust), registered by
-- the generated Vfx/S53ClearbellNiagara module as library "Clearbell" once baked.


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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S53ClearbellNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Clearbell (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Clearbell = Library.Clearbell or entries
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


local KIT_ID = "S53"
-- Species art palette (Decisions; rework r1 3 Dec: no magenta or hot pink anywhere, the kit is "clear glass and faint
-- violet"): white-violet core (sting tips only), strong deep-violet rim (saturated), deep violet, deep violet-black haze
-- (the palette dark, never near-black), lilac highlight (complement, Tier 3's third hue), pale lavender-grey clear glass,
-- opaque violet gonads; `lime` is the ROLE edge role (pale lilac Neon), `grey` the greyed field.
local ART = {
	core = Color3.fromRGB(250, 242, 255),
	saturated = Color3.fromRGB(120, 70, 210),
	deep = Color3.fromRGB(84, 40, 160),
	dark = Color3.fromRGB(42, 20, 70),
	complement = Color3.fromRGB(170, 140, 238),
	lime = Color3.fromRGB(206, 190, 250),
	grey = Color3.fromRGB(96, 92, 110),
	glass = Color3.fromRGB(190, 186, 212),
	gonad = Color3.fromRGB(104, 54, 200),
	black = Color3.fromRGB(30, 16, 48),
}
local SPECIES_LIB = "Clearbell"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (batch 6 template: the channel -> bone map and the fallback groups are in the head part) ──
-- Cast performance (ClearbellRig, medusa; skinned body-plan seam from S13/S20)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Channels (model space, the pet faces -Z): Body (+X pitch tips the bell forward), the four rim bones (pitched / rolled
-- outward to flare the bell; signs to verify in Play), and the four arms (+X pitch swings an arm forward). Retarget is a
-- map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	RimF = { { "RimFront", 1 } },
	RimB = { { "RimBack", 1 } },
	RimL = { { "RimL", 1 } },
	RimR = { { "RimR", 1 } },
	ArmFL = { { "ArmFL", 0.4 }, { "ArmFMidL", 0.3 }, { "ArmFTipL", 0.2 }, { "ArmTipFL", 0.1 } },
	ArmFR = { { "ArmFR", 0.4 }, { "ArmFMidR", 0.3 }, { "ArmFTipR", 0.2 }, { "ArmTipFR", 0.1 } },
	ArmBL = { { "ArmBL", 0.45 }, { "ArmBMidL", 0.35 }, { "ArmBTipL", 0.2 } },
	ArmBR = { { "ArmBR", 0.45 }, { "ArmBMidR", 0.35 }, { "ArmBTipR", 0.2 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", RimF = "Bell", ArmFL = "ArmFL", ArmFR = "ArmFR", ArmBL = "ArmBL", ArmBR = "ArmBR" }
local GROUP_ORDER = { "Body", "Bell", "ArmFL", "ArmFR", "ArmBL", "ArmBR" }
-- ownPart's default colour when a call passes none (batch 6: the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- unused by S53 (Debug reads it); the hook's look is `ghosts` below
local ghosts = setmetatable({}, { __mode = "k" }) -- pet model -> { userId, speciesId, from, after, castUntil, highlight }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, ambushes = 0, stings = 0, ghosts = 0, ghostFrames = 0,
}
Species.Stats = stats

-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────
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
	folder = Workspace:FindFirstChild("ClearbellFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClearbellFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The jelly performs every move with its bell and arms
-- (Decisions): M1 the rim contracts then snaps open while the beat's arm lashes (1 front left, 2 front right, 3 all four
-- plunge, 4 all four flare and snap); E it rises and spins with the rim flared, then hides (it is the sixth clone); F it
-- squeezes small before the pop and bounces after reappearing; R it tips forward and sweeps all four arms ahead (pushing
-- the wall); Q it rises with the rim fully flared and arms spread, then hides (the giant jelly is the pet).
local function flare(out, a)
	-- rims tipped outward by `a` degrees (negative closes the bell). Rework r1 Play check (3 Dec): with the skirt hanging
	-- down, +pitch opens the front rim and -roll opens the left rim; the Studio-phase map rolled L/R the other way (a
	-- saddle: front/back opened while left/right closed, against the idle pulse that contracts all four together).
	out.RimF = (out.RimF or CFrame.identity) * pitch(a)
	out.RimB = (out.RimB or CFrame.identity) * pitch(-a)
	out.RimL = (out.RimL or CFrame.identity) * ang(0, 0, -a)
	out.RimR = (out.RimR or CFrame.identity) * ang(0, 0, a)
end

local function arms(out, fl, fr, bl, br)
	out.ArmFL, out.ArmFR, out.ArmBL, out.ArmBR = fl, fr, bl, br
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
	local pulse = math.sin((t - W) * 9)
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.02))
		local kick = ramp(t, R - 0.02, C + 0.03) * settle
		out.Body = CFrame.new(0, 0.5 * load - 0.2 * kick, 0) * pitch(-6 * load + 10 * kick)
		flare(out, -18 * load + 22 * kick)
		if beat == 1 then
			out.ArmFL = pitch(-50 * load + 70 * kick) * ang(0, 0, -25 * kick)
		elseif beat == 2 then
			out.ArmFR = pitch(-50 * load + 70 * kick) * ang(0, 0, 25 * kick)
		elseif beat == 3 then
			local d = pitch(30 * load - 60 * kick)
			arms(out, d, d, d, d)
		else
			local snapF = pitch(70 * kick)
			local snapB = pitch(-70 * kick)
			arms(out, ang(0, 0, 40 * load) * snapF, ang(0, 0, -40 * load) * snapF, ang(0, 0, 40 * load) * snapB, ang(0, 0, -40 * load) * snapB)
			out.Body = out.Body * CFrame.new(0, 0.8 * load, 0)
		end
	elseif slot == "E" then
		local rise = ramp(t, W, R - 0.1) * settle
		local spin = 200 * smooth(ramp(t, W, R)) * (1 - ramp(t, C + 0.9, E))
		out.Body = CFrame.new(0, 1.2 * rise, 0) * ang(0, spin, 0)
		flare(out, 28 * rise + 6 * pulse * rise)
		arms(out, pitch(-35 * rise), pitch(-35 * rise), pitch(35 * rise), pitch(35 * rise))
	elseif slot == "F" then
		local squeeze = ramp(t, W, R - 0.02) * (1 - ramp(t, R - 0.02, R + 0.15))
		local bounce = ramp(t, R + 0.12, R + 0.22) * (1 - ramp(t, R + 0.3, E)) * settle
		out.Body = CFrame.new(0, -0.4 * squeeze + 0.6 * bounce, 0)
		flare(out, -26 * squeeze + 30 * bounce)
		local tuck = pitch(-20 * squeeze + 25 * bounce)
		arms(out, tuck, tuck, tuck, tuck)
	elseif slot == "R" then
		local load = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.05))
		local push = ramp(t, R - 0.05, R + 0.08) * (1 - ramp(t, C + 0.6, E)) * settle
		out.Body = pitch(-12 * load + 20 * push) * CFrame.new(0, 0, -0.5 * push)
		flare(out, -14 * load + 24 * push)
		local swing = pitch(-45 * load + 55 * push)
		arms(out, swing, swing, swing, swing)
	elseif slot == "Q" then
		local rise = ramp(t, W, W + 0.9) * settle
		out.Body = CFrame.new(0, 2.0 * rise, 0) * ang(0, 40 * pulse * rise, 0)
		flare(out, 34 * rise + 8 * pulse * rise)
		arms(out, ang(0, 0, -30 * rise), ang(0, 0, 30 * rise), ang(0, 0, -30 * rise) * pitch(20 * rise), ang(0, 0, 30 * rise) * pitch(20 * rise))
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

-- Multi-part own-part forms (template seam, kept for the Debug probe; S53 builds no brick creature form: its clones and
-- the giant jelly are pooled glass/Neon meshes drawn by `jelly` below).
local function seg(list, name, parent, jx, jy, jz, cx, cy, cz, sx, sy, sz, shape, role, rx, ry, rz)
	table.insert(list, {
		name = name,
		parent = parent,
		joint = CFrame.new(jx, jy, jz) * ang(rx, ry, rz),
		centre = Vector3.new(cx, cy, cz),
		size = Vector3.new(sx, sy, sz),
		shape = shape or "block",
		role = role or "body",
	})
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
-- Clearbell's look: tentacle lashes, sting flashes, jelly bells (clones and the Q colossus)
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- A frame at `pos` whose +Y points along `up` (Tentacle meshes grow +Y from their base pivot).
local function upFrame(pos, up)
	local u = if up.Magnitude > 1e-4 then up.Unit else UP
	local side = u:Cross(if math.abs(u.Y) > 0.95 then Vector3.xAxis else UP)
	side = if side.Magnitude > 1e-4 then side.Unit else Vector3.xAxis
	return CFrame.fromMatrix(pos, side, u)
end

-- A sting flash at a contact (rework r1, 3 Dec: violet, not a white ball): the StingFlash bake tinted strong violet over
-- the violet-black dark, a violet Neon flash ball and a small white core, snapping open and gone by 0.22 s.
local function stingFlash(cast, pos, size, dir)
	speciesBurst(cast, "StingFlash", { at = pos, size = size * 1.4, direction = dir, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
	local ball = ownPart(cast, "ball", Enum.Material.Neon, ART.deep)
	local core = ownPart(cast, "ball", Enum.Material.Neon, ART.core)
	if not ball then
		return
	end
	local t0 = clockOf(cast)
	stats.stings += 1
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.05)
		local fade = 1 - lin(t, t0 + 0.08, t0 + 0.22)
		if fade <= 0 then
			ball.CFrame = PARK
			if core then
				core.CFrame = PARK
			end
			return false
		end
		ball.Size = Vector3.one * size * (0.14 + 0.16 * outBack(a))
		ball.CFrame = CFrame.new(pos)
		ball.Transparency = 1 - 0.8 * fade
		if core then
			core.Size = Vector3.one * size * (0.05 + 0.04 * outBack(a))
			core.CFrame = CFrame.new(pos)
			core.Transparency = 1 - fade
		end
		return true
	end)
end

-- One tentacle lash: a violet Tentacle mesh (pale violet edge Neon, dark violet hull) with a deep haze copy behind it and a
-- white-hot tip. It shimmers into view at `show`, swings its direction from `from` to `to` by `hit` (the contact) and is
-- gone by `out`. `base` is where it comes "from nowhere"; `len` its length.
local function lash(cast, o)
	local len, w = o.len, o.width or o.len * 0.22
	local body = mesh(cast, "Tentacle", o.color or ART.deep, Enum.Material.Neon, Vector3.new(w, len, w * 0.8))
	local tipCore = ownPart(cast, "ball", Enum.Material.Neon, ART.core)
	local back = qualityOf(cast) ~= "Reduced" and haze(cast, "Tentacle", Vector3.new(w * 1.3, len * 1.04, w)) or nil
	local tip = ownPart(cast, "ball", Enum.Material.Neon, ART.complement)
	element(cast, function(t)
		local base = if type(o.base) == "function" then o.base(t) else o.base
		local appear = lin(t, o.show, o.show + 0.06)
		local fade = 1 - lin(t, o.hit + 0.12, o.out)
		if t < o.show or fade <= 0 or not base then
			hide(body)
			hide(back)
			if tip then
				tip.CFrame = PARK
			end
			if tipCore then
				tipCore.CFrame = PARK
			end
			return t < o.out
		end
		local a = smooth(lin(t, o.show, o.hit))
		local d = o.from:Lerp(o.to, a)
		d = if d.Magnitude > 1e-3 then d.Unit else o.to
		local cf = upFrame(base, d)
		local vis = appear * fade
		if body then
			body:PivotTo(cf)
			body:SetTransparency(1 - vis)
		end
		if back then
			local cam = Workspace.CurrentCamera
			local away = if cam then unitFlat(base - cam.CFrame.Position, d) else Vector3.zero
			back:PivotTo(upFrame(base + away * 0.6, d))
			back:SetTransparency(1 - 0.55 * vis)
		end
		if tip then
			local hot = spike(t, o.hit, 0.06, 0.2)
			tip.Size = Vector3.one * (w * 0.75 + 0.8 * hot)
			tip.CFrame = CFrame.new(base + d * len)
			tip.Transparency = 1 - vis
			if tipCore then
				tipCore.Size = Vector3.one * (w * 0.3 + 0.3 * hot)
				tipCore.CFrame = CFrame.new(base + d * len)
				tipCore.Transparency = 1 - vis * hot
			end
		end
		return t < o.out
	end)
end

-- A moon jelly: a clear glass bell (DomeSmooth body with a violet outline), strong violet Neon rim and white-hot inner
-- rim, four opaque violet gonad rings on the bell, oral arms (Tentacle meshes) and marginal tentacles (own Neon bars) to the
-- floor. Returns an object; draw(frame at the rim centre with +Y the bell axis, diameter, dome height, transparency 0..1,
-- solid 0..1, splay 0..1, armTarget?) poses it, park() hides it.
local function jelly(cast, opts)
	local reduced = qualityOf(cast) == "Reduced"
	local j = { parts = {}, arms = {}, tentacles = {}, tips = {}, gonads = {}, floorY = opts.floorY or cast.floorY }
	j.bell = acquire(cast, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = opts.glass or ART.glass, transparency = 0.5, outline = true, outlineColor = ART.saturated, size = Vector3.new(opts.d, opts.h, opts.d) })
	j.inner = (not reduced and opts.inner) and acquire(cast, "DomeSmooth", { material = Enum.Material.SmoothPlastic, color = ART.deep, transparency = 0.72, outline = false, size = Vector3.new(opts.d * 0.9, opts.h * 0.85, opts.d * 0.9) }) or nil
	j.shade = (not reduced and opts.shade) and haze(cast, "DomeSmooth", Vector3.new(opts.d * 1.1, opts.h * 1.15, opts.d * 1.1)) or nil
	j.rim = mesh(cast, "RingTorus", ART.saturated, Enum.Material.Neon, Vector3.new(opts.d * 1.02, opts.d * 0.05, opts.d * 1.02))
	j.hot = opts.big and mesh(cast, "RingTorus", ART.lime, Enum.Material.Neon, Vector3.new(opts.d * 0.94, opts.d * 0.02, opts.d * 0.94)) or nil
	for i = 1, (if reduced and not opts.big then 2 else 4) do
		j.gonads[i] = mesh(cast, "RingTorus", ART.gonad, Enum.Material.Neon, Vector3.new(opts.d * 0.22, opts.d * 0.05, opts.d * 0.22))
	end
	for i = 1, (if reduced then (opts.armsReduced or 1) else (opts.arms or 4)) do
		j.arms[i] = mesh(cast, "Tentacle", ART.deep, Enum.Material.Neon, Vector3.new(1, 1, 1))
	end
	for i = 1, (if reduced then (opts.tentaclesReduced or 3) else (opts.tentacles or 8)) do
		local p = ownPart(cast, "block", Enum.Material.Neon, ART.deep, opts.extra)
		if p then
			table.insert(j.tentacles, p)
			j.tips[p] = ownPart(cast, "ball", Enum.Material.Neon, if opts.big then ART.core else ART.complement, opts.extra)
		end
	end
	j.lantern = opts.big and ownPart(cast, "ball", Enum.Material.Neon, ART.complement, opts.extra) or nil
	function j.park()
		if j.lantern then
			j.lantern.CFrame = PARK
		end
		hide(j.bell)
		hide(j.inner)
		hide(j.shade)
		hide(j.rim)
		hide(j.hot)
		for _, g in j.gonads do
			hide(g)
		end
		for _, a in j.arms do
			hide(a)
		end
		for _, p in j.tentacles do
			p.CFrame = PARK
			if j.tips[p] then
				j.tips[p].CFrame = PARK
			end
		end
	end
	function j.draw(cf, d, h, tr, solid, splay, armTarget, armLen)
		if tr >= 0.98 then
			j.park()
			return
		end
		local axis = cf.UpVector
		if j.bell then
			j.bell:SetSize(Vector3.new(d, h, d))
			j.bell:PivotTo(cf)
			j.bell:SetTransparency(1 - (1 - tr) * (if opts.big then 0.3 + 0.15 * solid else 0.5 + 0.35 * solid))
		end
		if j.inner then
			j.inner:SetSize(Vector3.new(d * 0.9, h * 0.85, d * 0.9))
			j.inner:PivotTo(cf * CFrame.new(0, 0.1, 0))
			j.inner:SetTransparency(1 - (1 - tr) * (if opts.big then 0.45 else 0.28))
		end
		if j.shade then
			local cam = Workspace.CurrentCamera
			local away = if cam then unitFlat(cf.Position - cam.CFrame.Position, -Vector3.zAxis) else Vector3.zero
			j.shade:SetSize(Vector3.new(d * 1.1, h * 1.15, d * 1.1))
			j.shade:PivotTo(cf + away * (d * 0.06))
			j.shade:SetTransparency(1 - (1 - tr) * 0.55)
		end
		if j.rim then
			j.rim:SetSize(Vector3.new(d * 1.02, d * 0.05, d * 1.02))
			j.rim:PivotTo(cf)
			j.rim:SetTransparency(tr)
		end
		if j.lantern then
			j.lantern.Size = Vector3.one * (d * 0.12)
			j.lantern.CFrame = cf * CFrame.new(0, h * 0.3, 0)
			j.lantern.Transparency = tr
		end
		if j.hot then
			j.hot:SetSize(Vector3.new(d * 0.94, d * (if opts.big then 0.045 else 0.02), d * 0.94))
			j.hot:PivotTo(cf * CFrame.new(0, d * 0.012, 0))
			j.hot:SetTransparency(tr)
		end
		local n = #j.gonads
		for i, g in j.gonads do
			local a = (i - 0.5) / n * math.pi * 2 + math.pi / 4
			g:SetSize(Vector3.new(d * 0.22, d * 0.05, d * 0.22))
			g:PivotTo(cf * CFrame.new(math.cos(a) * d * 0.16, h * 0.45, math.sin(a) * d * 0.16))
			g:SetTransparency(tr)
		end
		local hang = math.max(1, (cf.Position.Y - j.floorY))
		for i, a in j.arms do
			local base = cf.Position + axis * (h * 0.1) + (cf.RightVector * math.cos(i * 1.57) + cf.LookVector * math.sin(i * 1.57)) * (d * 0.06)
			local len = armLen or hang * 0.92
			local dir = -UP
			if armTarget then
				local to = armTarget - base
				dir = if to.Magnitude > 1e-3 then to.Unit else -UP
				len = math.min(len, to.Magnitude)
			end
			a:SetSize(Vector3.new(d * 0.1, len, d * 0.08))
			a:PivotTo(upFrame(base, dir) * CFrame.Angles(0, i * 1.57, 0))
			a:SetTransparency(tr)
		end
		local nt = #j.tentacles
		for i, p in j.tentacles do
			local a = (i - 0.5) / nt * math.pi * 2
			local out = cf.RightVector * math.cos(a) + cf.LookVector * math.sin(a)
			local root = cf.Position + out * (d * 0.48)
			local sway = math.sin(clockOf(cast) * 3 + i) * 0.08
			local dir = (-UP + out * (0.12 + sway)):Lerp(unitFlat(out, out) + -UP * 0.05, splay)
			dir = dir.Unit
			local len = hang * (1 - 0.15 * splay) + d * 0.25 * splay
			p.Size = Vector3.new(math.max(0.3, d * 0.022), math.max(0.5, len), math.max(0.3, d * 0.022))
			p.CFrame = upFrame(root + dir * (len * 0.5), dir)
			p.Transparency = tr
			local tip = j.tips[p]
			if tip then
				tip.Size = Vector3.one * math.max(0.6, d * 0.05)
				tip.CFrame = CFrame.new(root + dir * len)
				tip.Transparency = tr
			end
		end
	end
	return j
end

-- An ambush (abilityKit.hook.ambush.ambush): a violet crit flash on the first damaging part, above its contact point.
local function ambushFlash(cast, pos)
	stats.ambushes += 1
	-- rework r1: violet with a small white core (was a 16-stud white Starburst)
	burst(cast, "Energy", "Starburst", { at = pos, size = 9, color = { emissive = ART.saturated } })
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = 5, color = { emissive = ART.core } })
end

local M = {}

-- ── M1 Unseen sting: four stings from nowhere, only the tentacle tips flash into view ──────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local fp = cast.fp
	local o = cast.casterFloor
	if cast.casterKind ~= "pet" then
		at(cast, W + 0.02, function()
			burst(cast, "Energy", "Starburst", { at = socketOf(cast), size = 4, color = { emissive = ART.saturated } })
		end)
	end
	local show, out = math.max(W, C - 0.14), C + 0.34
	if beat == 1 then
		-- from the left of the fan, arcing down onto its centre
		local centre = o + dir * 12
		local base = o + dir * 9 - rgt * 6 + UP * 8
		lash(cast, { base = base, from = (-rgt * 0.5 + UP * 0.85), to = (centre - base), len = 10.5, show = show, hit = C, out = out })
		at(cast, C, function()
			stingFlash(cast, centre + UP * 1.2, 7, dir)
			speciesBurst(cast, "VioletHaze", { at = centre + UP * 2.5, size = 14, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	elseif beat == 2 then
		-- from the right, a horizontal lash across the short lane (side-on)
		local base = o + rgt * 8 + dir * 15 + UP * 9
		lash(cast, { base = base, from = (rgt * 0.3 + UP * 0.95), to = (-rgt - UP * 0.3), len = 12, show = show, hit = C, out = out })
		at(cast, C, function()
			stingFlash(cast, o + dir * 15 + UP * 5.5, 7, -rgt)
			speciesBurst(cast, "VioletHaze", { at = o + dir * 15 + UP * 5.5, size = 14, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	elseif beat == 3 then
		-- straight down from above onto the target disc
		local centre = (fp.origin and Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z)) or (o + dir * 14)
		local base = centre + UP * 12.5 - dir * 1
		lash(cast, { base = base, from = (dir + UP * 0.2), to = -UP, len = 11.5, show = show, hit = C, out = out })
		at(cast, C, function()
			stingFlash(cast, centre + UP * 1, 7, -UP)
			speciesBurst(cast, "VioletHaze", { at = centre + UP * 2.5, size = 14, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
			burst(cast, "Impact", "ShockRingGround", { at = centre, size = (fp.radius or 13.6) * 2, color = { emissive = ART.deep, dark = ART.dark } })
		end)
	else
		-- the finisher: four tips at once from four sides (left, right, far and above), 14 up, closing on the fan centre
		local centre = o + dir * 14
		local bases = {
			centre - rgt * 10 + UP * 13,
			centre + rgt * 10 + UP * 13,
			centre + dir * 9 + UP * 13,
			centre + UP * 15 - dir * 1,
		}
		for i, base in bases do
			local outward = unitFlat(base - centre, dir)
			lash(cast, { base = base, from = (outward * 0.6 + UP * 0.8), to = (centre + UP * 1 - base), len = (centre + UP * 1 - base).Magnitude * 0.96,
				width = 4.4, show = math.max(W, C - 0.2) + (i - 1) * 0.015, hit = C, out = C + 0.45, color = if i == 4 then ART.saturated else ART.deep })
		end
		at(cast, C, function()
			stingFlash(cast, centre + UP * 1.5, 18, dir)
			burst(cast, "Impact", "ShockRingGround", { at = centre, size = 22, color = { emissive = ART.deep, dark = ART.dark } })
			speciesBurst(cast, "VioletHaze", { at = centre + UP * 5, size = 30, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	end
end

-- ── E Now you see me: six jelly clones round the pack sting inward; five fade; it was the sixth ─────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.45 }
	local centre = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 20)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local RING, D, H, RIM = 16, 11, 7, 17.5
	-- Clone 6 stands on the caster's side of the ring, 30 deg off the camera line (never between camera and caster).
	local toCaster = unitFlat(cast.casterFloor - centre, -dir)
	-- Studio 3 Dec: a full ring put clones beside and behind the camera (a cage of tentacles); the six now stand on the
	-- 240 deg arc away from the caster (-120..120 from the far side), the sixth on the flank nearest the caster.
	local ARC = { 0, 40, -40, 80, -80, 112 }
	local d6 = turnFlat(-toCaster, 120)
	if cast.casterKind == "pet" then
		cast.hideFrom, cast.hideTo = W + 0.35, p2.at + 0.45
	end
	local clones = {}
	for i = 1, 6 do
		local d = turnFlat(-toCaster, ARC[i])
		local c = { i = i, d = d, pos = centre + d * RING, real = i == 6 }
		c.j = jelly(cast, { glass = Color3.fromRGB(160, 142, 212), d = D, h = H, arms = 4, armsReduced = 2, tentacles = 8, tentaclesReduced = 5, inner = true, shade = false })
		clones[i] = c
	end
	element(cast, function(t)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for _, c in clones do
			local s = shiftScale(t, W + 0.1 + c.i * 0.04, nil, 0.25)
			local fade = if c.real then 1 - lin(t, p2.at + 0.35, p2.at + 0.55) else 1 - lin(t, C + 0.15, C + 0.4)
			local solid = if c.real then lin(t, C + 0.1, C + 0.3) else 0
			local shimmer = 0.5 + 0.5 * math.sin(t * 14 + c.i * 1.3)
			local pos = c.pos
			if c.real then
				-- the sixth lunges at the centre for its own sting, then shrinks back toward the caster
				pos = pos:Lerp(centre, 0.45 * smooth(lin(t, p2.at - 0.1, p2.at)))
				pos = pos:Lerp(casterNow(cast), smooth(lin(t, p2.at + 0.15, p2.at + 0.5)))
				s *= 1 - 0.6 * lin(t, p2.at + 0.15, p2.at + 0.5)
			end
			local near = camPos and (pos + UP * 15 - camPos).Magnitude < 12
			if s <= 0.02 or fade <= 0 or near then
				c.j.park()
			else
				local bob = math.sin(t * 5 + c.i) * 0.6
				local cf = CFrame.new(pos + UP * (RIM * (0.85 + 0.15 * s) + bob))
				local lashing = t >= C - 0.05 and t < C + 0.25
				local target = if lashing or (c.real and t >= p2.at - 0.1 and t < p2.at + 0.15) then centre + UP * 1 else nil
				local tr = 1 - fade * (0.75 + 0.25 * (if c.real then 1 else shimmer))
				c.j.draw(cf, D * s, H * s, tr, solid, 0, target, nil)
			end
		end
		return t < E
	end)
	-- Niagara: glitter as each clone shimmers in (source), stings at the centre (contact), five shatter (decay), violet-black
	-- haze under the clones (dark layer).
	for _, c in clones do
		at(cast, W + 0.12 + c.i * 0.04, function()
			speciesBurst(cast, "GlitterPop", { at = c.pos + UP * 4, size = if reduced then 8 else 12, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "SparkShower" })
		end)
		if not c.real then
			at(cast, C + 0.2, function()
				speciesBurst(cast, "GlitterPop", { at = c.pos + UP * RIM * 0.7, size = 16, color = { emissive = ART.lime, dark = ART.dark } }, { "Energy", "SparkShower" })
			end)
		end
	end
	at(cast, C, function()
		stingFlash(cast, centre + UP * 2, 13, dir)
		speciesBurst(cast, "VioletHaze", { at = centre + UP * 4, size = 44, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = 30, color = { emissive = ART.dark, dark = ART.dark } })
	end)
	at(cast, p2.at, function()
		stingFlash(cast, centre + UP * 2.5, 18, dir)
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = 24, color = { emissive = ART.dark, dark = ART.dark } })
	end)
end

-- ── F Vanish: it pops like a bubble in a 14-tall ring of glitter and reappears 20 on ───────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local mv = type(k.movement) == "table" and k.movement or {}
	local MOVE_START = 0.4 -- the kit row's movement.start (the client record carries absolute server times)
	local pop = (cast.fp and cast.fp.origin) or cast.casterFloor
	pop = Vector3.new(pop.X, cast.floorY, pop.Z)
	local land = (typeof(mv.to) == "Vector3" and Vector3.new(mv.to.X, cast.floorY, mv.to.Z)) or (pop + dir * 20)
	local radius = (cast.fp and cast.fp.radius) or 16
	local reduced = qualityOf(cast) == "Reduced"
	if cast.casterKind == "pet" then
		cast.hideFrom, cast.hideTo = R - 0.02, R + MOVE_START + 0.1
	end
	-- the bubble: faceted glass panes with a violet outline, swelling over the windup, popping at the release
	local bubble = acquire(cast, "SphereHex", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(160, 142, 212), transparency = 0.55, outline = true, outlineColor = ART.saturated, size = Vector3.one * 6 })
	local centre = pop + UP * 3.5
	element(cast, function(t)
		if not bubble then
			return false
		end
		if t < W or t > R + 0.06 then
			hide(bubble)
			return t < R + 0.1
		end
		local g = smooth(lin(t, W, R))
		local wob = 1 + 0.05 * math.sin(t * 22)
		local burstUp = lin(t, R, R + 0.06)
		bubble:SetSize(Vector3.new(1, 1, 1) * (6 + 3 * g + 3 * burstUp) * wob)
		bubble:PivotTo(CFrame.new(centre) * CFrame.Angles(0, t * 2, 0))
		bubble:SetTransparency(0.55 + 0.45 * burstUp)
		return true
	end)
	-- Rework r1 (3 Dec): the flying burst shards were dropped (they streaked across and in front of the camera); the bubble
	-- pops straight into the glitter ring below, which stays round the old spot, ahead of the camera.
	-- the glitter ring, 14 tall: three tiers of thin violet / lilac / white flecks spinning out from the pop (radius 4 -> 11)
	-- and settling, gone before the blink lands. Rework r1: only the far arc is drawn (flecks on the camera's side of the
	-- ring and within 22 studs of the camera are culled; r11 still put flecks across the lens), so the ring reads as an
	-- object ahead of the camera.
	local glitter = {}
	local perTier = if reduced then 12 else 24
	for tier = 1, 3 do
		for i = 1, perTier do
			local col = if i % 3 == 0 then ART.core elseif i % 3 == 1 then ART.complement else ART.saturated
			local p = ownPart(cast, "block", Enum.Material.Neon, col, 40)
			if p then
				table.insert(glitter, { part = p, a = (i - 1) / perTier * math.pi * 2 + tier * 0.35, y = 1.5 + (tier - 1) * 5.6 + (i % 2) * 1.2, tier = tier })
			end
		end
	end
	-- glitter streams: thin falling curtains tying the tiers to the floor (the ring reads 14 tall)
	for i = 1, (if reduced then 4 else 8) do
		local p = ownPart(cast, "block", Enum.Material.Neon, if i % 2 == 0 then ART.saturated else ART.deep, 40)
		if p then
			table.insert(glitter, { part = p, a = (i - 0.5) / (if reduced then 4 else 8) * math.pi * 2, y = 7, tier = 2, stream = true })
		end
	end
	local maxR = math.min(8, radius * 0.94) -- r10: radius 11 round a caster 24 from the camera filled the frame
	local mv0 = R + MOVE_START
	element(cast, function(t)
		local grow = outBack(lin(t, R, R + 0.25))
		local fade = 1 - lin(t, mv0 - 0.1, mv0 - 0.01)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		local toCam = if camPos then unitFlat(camPos - pop, -dir) else -dir
		for _, g in glitter do
			if t < R or fade <= 0 then
				g.part.CFrame = PARK
			else
				local r = 4 + (maxR - 4) * grow
				local a = g.a + t * (2.2 - g.tier * 0.5)
				local pos = pop + Vector3.new(math.cos(a) * r, g.y * (0.6 + 0.4 * grow), math.sin(a) * r)
				local flat = unitFlat(pos - pop, dir)
				if (camPos and (pos - camPos).Magnitude < 22) or flat:Dot(toCam) > -0.15 then
					g.part.CFrame = PARK
				else
					local twinkle = 0.5 + 0.5 * math.sin(t * 30 + g.a * 7)
					if g.stream then
						local hh = 14 * (0.6 + 0.4 * grow)
						g.part.Size = Vector3.new(0.3, hh, 0.3)
						g.part.CFrame = CFrame.new(Vector3.new(pos.X, pop.Y + hh * 0.5, pos.Z))
					else
						g.part.Size = Vector3.new(0.4, 1.6, 0.15) * (0.8 + 0.4 * twinkle)
						g.part.CFrame = CFrame.lookAt(pos, pop + UP * g.y) * CFrame.Angles(0, 0, rad(45))
					end
					g.part.Transparency = 1 - fade * (0.55 + 0.45 * twinkle)
				end
			end
		end
		return t < mv0 + 0.05
	end)
	at(cast, R, function()
		stingFlash(cast, centre, 7, dir)
		speciesBurst(cast, "GlitterPop", { at = pop, size = 24, color = { emissive = ART.complement, dark = ART.dark } }, { "Energy", "SparkShower" })
	end)
	-- the reappearance 20 on: a small glass bubble swells round the pet and pops (rework r1)
	local small = acquire(cast, "SphereHex", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(160, 142, 212), transparency = 0.5, outline = true, outlineColor = ART.saturated, size = Vector3.one * 3 })
	local landC = land + UP * 2.2
	-- r13: the client shows the caster landing before the server's move start, so the pop follows the caster's arrival
	-- (within 5 of the landing spot), with the kit's start as the fallback.
	local arrivedAt, popped = nil, false
	element(cast, function(t)
		if not small then
			return false
		end
		if not arrivedAt and t >= R then
			local c = casterNow(cast)
			if c and (Vector3.new(c.X, 0, c.Z) - Vector3.new(land.X, 0, land.Z)).Magnitude < 5 then
				arrivedAt = t
			end
		end
		local start = arrivedAt or mv0
		local a0, a1 = start - 0.02, start + 0.16
		if t >= a1 and not popped then
			popped = true
			speciesBurst(cast, "GlitterPop", { at = land, size = 10, color = { emissive = ART.complement, dark = ART.dark } }, { "Energy", "SparkShower" })
			stingFlash(cast, landC, 5, dir)
		end
		if t < a0 or t > a1 + 0.05 then
			hide(small)
			return t < E and t < a1 + 0.1 or not popped and t < E
		end
		local g = smooth(lin(t, a0, a1))
		local burstUp = lin(t, a1, a1 + 0.05)
		small:SetSize(Vector3.one * (2.5 + 2 * g + 1.5 * burstUp))
		small:PivotTo(CFrame.new(landC) * CFrame.Angles(0, t * 2, 0))
		small:SetTransparency(0.5 + 0.5 * burstUp)
		return t < E
	end)

end

-- ── R Invisible wall: a near-invisible 18-tall wall of violet-framed panes crosses the lane ─────────────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local across = right(dir)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.7, footprint = cast.fp }
	local o = cast.casterFloor
	local len = (p1.footprint and p1.footprint.length) or 70
	local width = math.min(20, (p1.footprint and p1.footprint.width) or 20)
	local reduced = qualityOf(cast) == "Reduced"
	local HT = 18
	local endsAt = p1.endsAt or (p1.at + 0.7)
	local function frontAt(t)
		return math.max(3, len * lin(t, p1.at, endsAt))
	end
	-- Rework r1 (3 Dec): no lit frame. The wall itself is near invisible: four deep violet ForceField panes at high
	-- transparency (a refraction shimmer) and thin, low-emissive shimmer edges at its ends and top; the dust it pushes and
	-- the enemies it hits show its shape.
	local panes = {}
	for i = 1, 4 do
		panes[i] = acquire(cast, "GlassPane", { material = Enum.Material.ForceField, color = ART.deep, transparency = 0, outline = false, size = Vector3.new(width / 4, HT, 0.4) })
	end
	local edges = {}
	for i = 1, 3 do
		edges[i] = ownPart(cast, "block", Enum.Material.ForceField, ART.saturated)
	end
	-- Rework r3 (3 Dec, owner rule "hard and soft heroes"): the dust it pushes is a soft-matter volume, not balls. The
	-- front moves ~100 studs/s, so (L04's travelling bank) the dust rides with it: locked Niagara volumes whose box sits
	-- on the wall's face every frame, first filled at release so the bank appears whole. Body = VioletHaze dark pass
	-- (grey-violet, the bank along the foot), wisps = PushDust dark pass climbing the face to 18 (the wall's height reads
	-- through the dust), lit = VioletHaze emissive motes (faint lilac); a low dark DomeScallop core inside the bank.
	local DUST_TINT = Color3.fromRGB(186, 170, 230) -- ~1.5 x the wanted grey-violet (124,113,153): the baked dust is mid grey
	local WISP_TINT = Color3.fromRGB(170, 156, 216)
	local DUST_CORE = Color3.fromRGB(64, 54, 90)
	local vols = {}
	local function volume(key, effect, pass, o2)
		local lib = Library[SPECIES_LIB]
		if not (Flip.Volume and lib and lib[effect]) then
			return
		end
		o2.castId, o2.quality, o2.speciesId, o2.passes, o2.locked, o2.at = cast.id, qualityOf(cast), KIT_ID, { pass }, true, PARK
		local ok, h = pcall(Flip.Volume, SPECIES_LIB, effect, o2)
		if ok and h and #h.emitters > 0 then
			vols[key] = { h = h, alpha = o2.alpha or 1, applied = -1 }
			-- endCast releases every handle on the cast clock: a volume stops emitting and its live dust plays out
			table.insert(cast.handles, { Release = function()
				pcall(Flip.VolumeEnd, h)
			end })
		end
	end
	volume("body", "VioletHaze", "dark", { box = Vector3.new(width, 7, 3), size = if reduced then 22 else 20, rate = 36, lifetime = 1.0, color = { dark = DUST_TINT }, rise = 1.5, spin = 30, hero = true })
	volume("wisp", "PushDust", "dark", { box = Vector3.new(width * 0.9, 10, 1.6), size = 15, rate = 20, lifetime = 0.9, color = { dark = WISP_TINT }, alpha = 0.7, rise = 2.5, spin = 25, hero = true })
	if not reduced then
		volume("lit", "VioletHaze", "emissive", { box = Vector3.new(width, 14, 2), size = 9, rate = 12, lifetime = 0.8, color = { emissive = ART.lime }, brightness = 1.4, alpha = 0.8, rise = 2 })
	end
	local LAYOUT = { body = { 3.5, 1.3 }, wisp = { 12, 0.4 }, lit = { 7, 0.8 } } -- box centre height, ahead of the front
	local dustCore = acquire(cast, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = DUST_CORE, transparency = 0, outline = false, size = Vector3.one })
	local filled = false
	element(cast, function(t)
		local form = lin(t, p1.at - 0.05, p1.at + 0.1)
		local fade = 1 - lin(t, endsAt, endsAt + 0.45)
		local f = frontAt(t)
		local alive = form > 0 and fade > 0
		-- law 11: the bank's foot inside a live enemy warning takes the warning's opacity (sampled across the front)
		local warn = 1
		if alive then
			for j = -2, 2 do
				warn = math.min(warn, warningOpacity(o + dir * (f + 1.2) + across * (j * width * 0.22) + UP * 1))
			end
		end
		for key, v in vols do
			local lay = LAYOUT[key]
			if alive then
				Flip.VolumeSet(v.h, look(o + dir * (f + lay[2]) + UP * lay[1], dir), nil, if warn < 0.45 or t > endsAt then 0 else nil)
			end
			local a = v.alpha * fade * warn
			if math.abs(a - v.applied) > 0.02 then
				v.applied = a
				for _, em in v.h.emitters do
					em.Transparency = NumberSequence.new(1 - math.clamp(a, 0, 1))
				end
			end
		end
		if alive and not filled then
			filled = true
			for key, v in vols do
				Flip.VolumeEmit(v.h, if key == "body" then 16 else 8) -- the bank appears whole at release
			end
		end
		if dustCore then
			if alive and t > p1.at + 0.07 then
				dustCore:SetSize(Vector3.new(width * 0.48, 3.2 * (0.6 + 0.4 * form), 2.6))
				dustCore:PivotTo(look(o + dir * (f + 1.1), dir))
				dustCore:SetTransparency(1 - fade)
			else
				hide(dustCore)
			end
		end
		return t < E
	end)
	local flashed = {}
	local lastFront = 0
	element(cast, function(t)
		local form = smooth(lin(t, W + 0.15, R)) -- the shimmer traces up from the floor during the windup
		local fade = 1 - lin(t, endsAt + 0.05, endsAt + 0.4)
		local f = frontAt(t)
		local base = o + dir * f
		local h = HT * form
		if form <= 0.02 or fade <= 0 then
			for _, p in panes do
				hide(p)
			end
			for _, e in edges do
				e.CFrame = PARK
			end
			return t < E
		end
		local ripple = 0.5 + 0.5 * math.sin(t * 18)
		for i, p in panes do
			p:SetSize(Vector3.new(width / 4 * 0.98, math.max(0.5, h), 0.4))
			p:PivotTo(look(base + across * ((i - 2.5) * width / 4), dir))
			p:SetTransparency(1 - fade * (0.35 + 0.15 * ripple))
		end
		for i, e in edges do
			if i == 3 then
				e.Size = Vector3.new(width, 0.35, 0.35)
				e.CFrame = look(base + UP * h, dir)
			else
				e.Size = Vector3.new(0.35, math.max(0.5, h), 0.35)
				e.CFrame = look(base + across * ((if i == 1 then -1 else 1) * width * 0.5) + UP * (h * 0.5), dir)
			end
			e.Transparency = 1 - fade * 0.6
		end
		-- the enemies it hits show its shape: a violet shimmer imprint where the front passes each one in the lane
		if t >= p1.at and t <= endsAt then
			for _, m in CollectionService:GetTagged(ENEMY_TAG) do
				if not flashed[m] and m.Parent then
					local p = enemyTop(m)
					local rel = p - o
					local along, side = rel:Dot(dir), rel:Dot(across)
					if math.abs(side) <= width * 0.5 + 1 and along > lastFront - 1 and along <= f + 1 then
						flashed[m] = true
						local spot = Vector3.new(p.X, cast.floorY, p.Z)
						stingFlash(cast, spot + UP * 3.5, 9, dir)
						local imprint = ownPart(cast, "block", Enum.Material.ForceField, ART.saturated, 24)
						if imprint then
							local t0 = t
							element(cast, function(tt)
								local fd = 1 - lin(tt, t0 + 0.08, t0 + 0.4)
								if fd <= 0 then
									imprint.CFrame = PARK
									return false
								end
								imprint.Size = Vector3.new(5, 8, 0.3)
								imprint.CFrame = look(o + dir * frontAt(tt) + across * side + UP * 4, dir)
								imprint.Transparency = 1 - 0.7 * fd
								return true
							end)
						end
					end
				end
			end
		end
		lastFront = f
		return t < E
	end)
	-- the wake: PushDust thrown off the foot behind the travelling bank (the bank itself is the locked volume above)
	local step = if reduced then 0.3 else 0.2
	local n = math.max(1, math.floor((endsAt - p1.at) / step))
	for i = 0, n do
		at(cast, p1.at + i * step, function()
			local f = frontAt(clockOf(cast))
			if warningOpacity(o + dir * f + UP * 1) < 0.45 then
				return
			end
			local nd = if reduced then 0 else 1
			for j = -nd, nd do
				speciesBurst(cast, "PushDust", { at = o + dir * f + across * (j * width * 0.4), size = if reduced then 24 else 20, direction = dir, color = { emissive = ART.lime, dark = ART.dark } }, { "Impact", "SkidDust" })
			end
		end)
	end
	at(cast, R, function()
		burst(cast, "Energy", "Starburst", { at = o + dir * 3 + UP * HT, size = 10, color = { emissive = ART.saturated } })
	end)
	at(cast, endsAt, function()
		burst(cast, "Impact", "DustSkirt", { at = o + dir * len, size = 18, color = { dark = ART.dark, emissive = ART.deep } })
	end)
end

-- ── Q Nothing there: the world greys under a ripple of invisibility, a hundred stings, the jelly drops ─────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local field = parts[1] or { at = C, footprint = cast.fp }
	local drop = parts[2] or { at = C + 2.4 }
	local apex = cast.casterFloor
	local fieldR = (field.footprint and field.footprint.radius) or 40
	local passT = ((field.footprint and field.footprint.sweep and field.footprint.sweep.duration) or 0.9)
	local fOut, fBack = field.at + passT, field.at + passT * 2
	local reduced = qualityOf(cast) == "Reduced"
	local EXTRA = 60
	if cast.casterKind == "pet" then
		cast.hideFrom, cast.hideTo = W + 0.9, E - 0.5
	end

	-- Grey world (SkySetPiece): desaturated and dimmed from W+0.6, held through the field, snapping back at the pass end.
	local piece
	local ok = pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = if ok then piece else nil
	element(cast, function(t)
		if not piece then
			return false
		end
		-- Studio 3 Dec: tried keeping the grey through the hang; ColorCorrection greys the jelly too, so the colour snaps
		-- back at the end of the field, as the kit orders it.
		local g = smooth(lin(t, W + 0.6, field.at)) * (1 - smooth(lin(t, fBack, fBack + 0.12)))
		-- Lead ruling 3 Dec: grey the world through Lighting only (no ColorCorrection: it greyed the jelly too and the gate
		-- scored the grade as cover). Neon and emissive layers stay saturated.
		local function base(key, default)
			local v = piece:Base("Lighting", key)
			return if v == nil then default else v
		end
		local GREY = Color3.fromRGB(112, 110, 126)
		piece:Set({
			Lighting = {
				Brightness = base("Brightness", 2) * (1 - 0.6 * g),
				Ambient = base("Ambient", GREY):Lerp(GREY, g),
				OutdoorAmbient = base("OutdoorAmbient", GREY):Lerp(GREY, g),
				EnvironmentDiffuseScale = base("EnvironmentDiffuseScale", 1) * (1 - 0.8 * g),
				EnvironmentSpecularScale = base("EnvironmentSpecularScale", 1) * (1 - 0.8 * g),
				ColorShift_Top = base("ColorShift_Top", Color3.new(0, 0, 0)):Lerp(Color3.fromRGB(120, 112, 150), g),
			},
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The invisibility front: a ring of pale violet Neon segments over a deep violet band, out to the D-XL rim (pass 1) and
	-- back in (pass 2); inside it a palette-dark translucent floor and every enemy faded (restored at the snap).
	local function frontR(t)
		if t < field.at then
			return 3 * smooth(lin(t, W + 0.6, W + 1.0))
		elseif t < fOut then
			-- Lead ruling 3 Dec: the visible ripple runs out fast (0.45 s) and stays out; segments near the camera are culled
			return math.max(3, fieldR * smooth(lin(t, field.at, field.at + 0.45)))
		elseif t < fBack then
			return fieldR
		end
		return 0
	end
	local ring, band = {}, {}
	for i = 1, (if reduced then 24 else 48) do
		ring[i] = ownPart(cast, "block", Enum.Material.Neon, ART.lime, EXTRA)
	end
	for i = 1, (if reduced then 0 else 24) do
		band[i] = ownPart(cast, "block", Enum.Material.Neon, ART.deep, EXTRA)
	end
	-- Studio 3 Dec: the palette-dark floor disc inside the front was dropped: it filled the whole floor (hero cover 0.83) and
	-- out-weighed the hanging jelly in the gate's peak choice; the front ring, the faded enemies and the stings carry it.
	local floorDisc = nil
	cast.fadedParts = cast.fadedParts or {}
	local faded = {}
	element(cast, function(t)
		local r = frontR(t)
		local live = t >= W + 0.6 and t < fBack and r > 0.5
		local cam = Workspace.CurrentCamera
		local camFlat = cam and Vector3.new(cam.CFrame.Position.X, apex.Y, cam.CFrame.Position.Z)
		local function place(list, rr, h, w)
			local n = #list
			for i, p in list do
				if p then
					if not live then
						p.CFrame = PARK
					else
						local a = (i - 0.5) / n * math.pi * 2
						local pos = apex + Vector3.new(math.cos(a), 0, math.sin(a)) * rr + UP * (h * 0.5)
						if camFlat and (Vector3.new(pos.X, apex.Y, pos.Z) - camFlat).Magnitude < 18 then
							p.CFrame = PARK
							continue
						end
						p.Size = Vector3.new(math.max(0.3, 2 * math.pi * rr / n * 0.82), h, w)
						p.CFrame = CFrame.lookAt(pos, apex + UP * (h * 0.5)) * CFrame.Angles(0, math.pi / 2, 0)
						p.Transparency = 0.05
					end
				end
			end
		end
		place(ring, r, 0.7, 0.9)
		place(band, math.max(0.5, r - 1.2), 0.25, 1.0)
		if floorDisc then
			if not live then
				floorDisc.CFrame = PARK
			else
				floorDisc.Size = Vector3.new(0.2, r * 2, r * 2)
				floorDisc.CFrame = CFrame.new(apex + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
				floorDisc.Transparency = 0.72
			end
		end
		-- enemies inside the front stand "in nothing": faded on this client until the field snaps back
		if live and t >= field.at then
			for _, m in CollectionService:GetTagged(ENEMY_TAG) do
				if not faded[m] and m.Parent then
					local p = enemyTop(m)
					if (Vector3.new(p.X, apex.Y, p.Z) - apex).Magnitude <= r then
						faded[m] = true
						for _, d in m:GetDescendants() do
							if d:IsA("BasePart") and d.LocalTransparencyModifier < 0.5 then
								d.LocalTransparencyModifier = 0.5
								table.insert(cast.fadedParts, d)
							end
						end
					end
				end
			end
		elseif t >= fBack and #cast.fadedParts > 0 then
			for _, d in cast.fadedParts do
				if d.Parent then
					d.LocalTransparencyModifier = 0
				end
			end
			table.clear(cast.fadedParts)
		end
		return t < fBack + 0.2
	end)
	at(cast, W + 0.6, function()
		speciesBurst(cast, "FadeRipple", { at = apex, size = 18, color = { emissive = ART.lime, dark = ART.dark } }, { "Energy", "RingPulse" })
	end)
	at(cast, field.at, function()
		speciesBurst(cast, "FadeRipple", { at = apex, size = 40, color = { emissive = ART.lime, dark = ART.dark } }, { "Energy", "RingPulse" })
		for i = -1, 1 do
			speciesBurst(cast, "VioletHaze", { at = apex + turnFlat(dir, i * 40) * 22 + UP * 4, size = 50, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end
	end)
	at(cast, fOut, function()
		speciesBurst(cast, "FadeRipple", { at = apex, size = 40, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "RingPulse" })
	end)

	-- A hundred stings from nowhere (Reduced 40): streaks from every direction onto enemies behind the front (random points
	-- inside it when none), from a reused pool of 20 own parts; every fourth also bursts StingFlash.
	local rng = rngFor(cast, 53)
	local pool = {}
	for i = 1, (if reduced then 10 else 20) do
		local p = ownPart(cast, "block", Enum.Material.Neon, if i % 2 == 0 then ART.complement else ART.saturated, EXTRA)
		if p then
			table.insert(pool, { part = p, t0 = -1 })
		end
	end
	local count = if reduced then 40 else 100
	local nextSlot = 0
	for i = 1, count do
		local when = field.at + (fBack - field.at) * ((i - 1) + rng:NextNumber()) / count
		at(cast, when, function()
			if #pool == 0 then
				return
			end
			local t = clockOf(cast)
			local r = math.max(4, frontR(t))
			local target
			local list = {}
			for _, m in CollectionService:GetTagged(ENEMY_TAG) do
				local p = enemyTop(m)
				if (Vector3.new(p.X, apex.Y, p.Z) - apex).Magnitude <= r then
					table.insert(list, p)
				end
			end
			if #list > 0 then
				target = list[rng:NextInteger(1, #list)] + UP * 2
			else
				local a, rr = rng:NextNumber() * math.pi * 2, math.sqrt(rng:NextNumber()) * r
				target = apex + Vector3.new(math.cos(a), 0, math.sin(a)) * rr + UP * 1.5
			end
			local az, el = rng:NextNumber() * math.pi * 2, rad(rng:NextNumber(20, 60))
			local from = target + Vector3.new(math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)) * 8
			nextSlot = nextSlot % #pool + 1
			local s = pool[nextSlot]
			s.t0, s.from, s.to = t, from, target
			stats.stings += 1
			if i % (if reduced then 5 else 4) == 0 then
				speciesBurst(cast, "StingFlash", { at = target, size = 10, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
			end
		end)
	end
	element(cast, function(t)
		for _, s in pool do
			local u = t - s.t0
			if s.t0 < 0 or u > 0.14 then
				s.part.CFrame = PARK
			else
				local head = s.from:Lerp(s.to, math.min(1, u / 0.05))
				local tail = s.from:Lerp(s.to, math.max(0, (u - 0.05) / 0.09))
				local mid = (head + tail) / 2
				local l = math.max(0.4, (head - tail).Magnitude)
				s.part.Size = Vector3.new(0.55, 0.55, l)
				local along = if (head - tail).Magnitude > 1e-3 then (head - tail).Unit else (s.to - s.from).Unit
				s.part.CFrame = CFrame.lookAt(mid, mid + along)
				s.part.Transparency = 0
			end
		end
		return t < fBack + 0.2
	end)

	-- Second phase: the jelly, 30 across, revealed hanging (rim 40 up) over the point 30 ahead and 6 right; it sinks pulsing
	-- to 24 (fully in the follow camera's frame), hangs a beat, then drops onto the D-S tilted 25 deg toward the camera and
	-- lies there, tentacles splayed, until the tail.
	local P = (drop.footprint and drop.footprint.origin) or (apex + dir * 30)
	P = Vector3.new(P.X, cast.floorY, P.Z) + rgt * 6
	-- Lead ruling 3 Dec 13:30: the identity is the jelly HANGING ~40 up, placed far enough ahead to frame it (the gate
	-- camera sees ~13 + 0.26 x distance up, and the HUD health bar masks the top centre): 100 ahead and 50 right, rim 40 at the reveal settling to 36 (the dome top
	-- may clip; the rim, the four rings and the tentacles to the floor stay in frame). It then swoops down onto the D-S.
	local HANG = Vector3.new(apex.X, cast.floorY, apex.Z) + dir * 68 + rgt * 45
	local DIAM, DOME = 30, 8
	local big = jelly(cast, { d = DIAM, h = DOME, arms = 4, armsReduced = 2, tentacles = 16, tentaclesReduced = 8, inner = true, shade = true, big = true, extra = EXTRA, floorY = cast.floorY })
	local revealAt, hangAt, dropAt = fBack - 0.1, fBack + 0.15, drop.at - 0.18
	-- the jelly's shadow: a palette-dark ellipse on the landing spot, darkening while it hangs (the drop's telegraph)
	local shadow = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.dark, EXTRA)
	element(cast, function(t)
		if not shadow then
			return false
		end
		local on = lin(t, revealAt, dropAt) * (1 - lin(t, E - 0.5, E - 0.1))
		if on <= 0 then
			shadow.CFrame = PARK
			return t < E
		end
		shadow.Size = Vector3.new(0.15, DIAM * (0.7 + 0.4 * on), DIAM * (0.7 + 0.4 * on))
		shadow.CFrame = CFrame.new(P + UP * 0.1) * CFrame.Angles(0, 0, math.pi / 2)
		shadow.Transparency = 1 - 0.6 * on
		return t < E
	end)
	element(cast, function(t)
		local s = outBack(lin(t, revealAt, revealAt + 0.15))
		local fade = 1 - lin(t, E - 0.5, E - 0.1)
		if t < revealAt or fade <= 0 then
			big.park()
			return t < E
		end
		local rimY, where
		if t < hangAt then
			rimY, where = 40.5 - 18.5 * smooth(lin(t, revealAt + 0.1, hangAt)), HANG
		elseif t < dropAt then
			rimY, where = 22, HANG
		else
			local u = lin(t, dropAt, drop.at)
			rimY = 22 - 13 * u * u - 1 * lin(t, drop.at, drop.at + 0.4)
			where = HANG:Lerp(P, smooth(u))
		end
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - where, -dir) else -dir
		local axisTilt = UP:Cross(toCam)
		local tilt = rad(25) * smooth(lin(t, dropAt, drop.at))
		local rot = if axisTilt.Magnitude > 1e-3 then CFrame.fromAxisAngle(axisTilt.Unit, tilt) else CFrame.identity
		local pulse = if t < dropAt then math.sin((t - revealAt) * 7) else 0
		local squash = 1 - 0.3 * lin(t, drop.at, drop.at + 0.12) + 0.1 * lin(t, drop.at + 0.12, drop.at + 0.4)
		local cf = CFrame.new(where + UP * rimY) * rot
		local splay = smooth(lin(t, drop.at, drop.at + 0.3))
		big.draw(cf, DIAM * s * (1 + 0.06 * pulse), DOME * s * (1 - 0.1 * pulse) * squash, 1 - fade, 0.4, splay, nil, nil)
		return t < E
	end)
	at(cast, fBack, function()
		-- the field snaps back into view: a white flash at the jelly and a glitter ring
		burst(cast, "Energy", "Starburst", { at = HANG + UP * 26, size = 30, color = { emissive = ART.lime } })
		-- a violet-black haze bank behind the hanging bell (the Q's dark value layer; the clear glass reads against it)
		for i = -1, 1 do
			speciesBurst(cast, "VioletHaze", { at = HANG + dir * 8 + rgt * (i * 22) + UP * (20 - math.abs(i) * 5), size = 56, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end
		speciesBurst(cast, "GlitterPop", { at = P, size = 40, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "SparkShower" })
	end)
	at(cast, drop.at, function()
		stingFlash(cast, P + UP * 5, 30, dir)
		burst(cast, "Impact", "ShockRingGround", { at = P, size = 34, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Impact", "DustSkirt", { at = P, size = 30, color = { dark = ART.dark, emissive = ART.deep } })
		speciesBurst(cast, "VioletHaze", { at = P + UP * 5, size = 50, color = { emissive = ART.deep, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		speciesBurst(cast, "GlitterPop", { at = P, size = 34, color = { emissive = ART.lime, dark = ART.dark } }, { "Energy", "SparkShower" })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The hook's look: every S53 pet fades from view between moves (its own parts, LocalTransparencyModifier). Its owner
-- keeps a faint violet outline; other players see nothing. Visible from each cast's windup to its tail (fade-in 0.15 s),
-- faded over `after` s from the tail (fully faded = an ambush is armed). Restored when the switch turns off, the owner's
-- PetDown<species> is set, or the model leaves (unequip). Models inside a cast's hide window belong to performPets.
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local GHOST_OWNER, GHOST_OTHER, GHOST_AFTER = 0.82, 1, 2.5

local function ghostOf(model, userId, speciesId)
	local g = ghosts[model]
	if not g then
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		g = { userId = userId, speciesId = speciesId, from = serverNow(), after = GHOST_AFTER, castUntil = nil, parts = parts, alpha = -1 }
		ghosts[model] = g
		stats.ghosts += 1
	end
	return g
end

local function setGhost(model, g, alpha)
	-- Rework r1 Play check (3 Dec): PetController rewrites the PrimaryPart's LocalTransparencyModifier every frame (its
	-- arrival fade), and on ClearbellRig the PrimaryPart is the only visible part (ClearbellSkin), so the fade never
	-- showed. This step runs after PetController (Character+2) and re-asserts the primary every frame.
	local prim = model.PrimaryPart
	if prim and math.abs(prim.LocalTransparencyModifier - alpha) > 0.001 then
		prim.LocalTransparencyModifier = alpha
	end
	if math.abs(alpha - g.alpha) < 0.005 then
		return
	end
	g.alpha = alpha
	for _, p in g.parts do
		if p.Parent then
			p.LocalTransparencyModifier = alpha
		end
	end
	local own = localPlayer and g.userId == localPlayer.UserId
	if own and alpha > 0.3 then
		if not g.highlight or not g.highlight.Parent then
			local hl = Instance.new("Highlight")
			hl.Name = "ClearbellOutline"
			hl.FillTransparency = 1
			hl.OutlineColor = ART.saturated
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = model
			hl.Parent = getFolder()
			g.highlight = hl
		end
		g.highlight.OutlineTransparency = 1 - 0.65 * math.clamp((alpha - 0.3) / 0.5, 0, 1)
		g.highlight.Enabled = true
	elseif g.highlight then
		g.highlight.Enabled = false
	end
end

local function dropGhost(model, g)
	setGhost(model, g, 0)
	if g.highlight then
		g.highlight:Destroy()
		g.highlight = nil
	end
	ghosts[model] = nil
end

local lastGhostScan = 0
local function stepGhosts()
	local on = enabled()
	local now = serverNow()
	if on and os.clock() - lastGhostScan > 1 then
		lastGhostScan = os.clock()
		for _, player in Players:GetPlayers() do
			local model = companion(player.UserId, KIT_ID)
			if model and model.Parent then
				ghostOf(model, player.UserId, KIT_ID)
			end
		end
	end
	-- a live cast of this kit keeps its pet visible on the cast clock (so a gate hold that freezes the clock never fades it)
	local live = {}
	for _, cast in casts do
		if not cast.ended and cast.model and cast.casterKind == "pet" then
			live[cast.model] = cast
		end
	end
	for model, g in ghosts do
		local owner = Players:GetPlayerByUserId(g.userId)
		if not on or not model.Parent or not owner or owner:GetAttribute("PetDown" .. tostring(g.speciesId)) then
			dropGhost(model, g)
			continue
		end
		if hiddenModels[model] then
			continue -- inside a cast's hide window (F's pop, E's clones, the Q): performPets owns the parts
		end
		local alpha
		local cast = live[model]
		if cast then
			alpha = (g.inAlpha or 0) * (1 - math.clamp((clockOf(cast) - cast.k.windupAt) / 0.15, 0, 1))
		else
			local from = g.castUntil or g.from
			local own = localPlayer and g.userId == localPlayer.UserId
			alpha = math.clamp((now - from) / math.max(0.1, g.after), 0, 1) * (if own then GHOST_OWNER else GHOST_OTHER)
		end
		setGhost(model, g, alpha)
		stats.ghostFrames += 1
	end
end

-- A cast of this kit by a pet makes it visible for the cast and restarts its fade from the cast's tail.
local function ghostCast(cast, ambush)
	if cast.casterKind ~= "pet" or not cast.model then
		return
	end
	local g = ghostOf(cast.model, cast.userId, cast.speciesId or KIT_ID)
	local offset = serverNow() - clockOf(cast) -- cast clock -> server time (0 unless hit-stop paused it)
	g.inAlpha = math.max(0, g.alpha)
	g.castUntil = math.max(g.castUntil or 0, cast.k.tailUntil + offset) -- the fade restarts from the latest tail
	g.after = (type(ambush) == "table" and tonumber(ambush.after)) or GHOST_AFTER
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
	freeOwn(cast)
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
	for _, d in cast.fadedParts or {} do -- the Q's faded enemies (a canceled cast restores them here)
		if d.Parent then
			d.LocalTransparencyModifier = 0
		end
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
	local ambush = type(hook.ambush) == "table" and hook.ambush or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		ambush = ambush ~= nil and ambush.ambush == true,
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
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S53] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	-- Ambush (hook "Invisible"): the crit flash on the first damaging part.
	if cast.ambush then
		local first = partTimes(cast)[1]
		local fpp = first and first.footprint
		local where = (fpp and fpp.origin) or (cast.casterFloor + cast.dir * 12)
		if fpp and fpp.kind == "lane" then
			where = cast.casterFloor + cast.dir * 8
		end
		-- rework r1: a fan or disc centred on the caster put the crit flash on the caster (a white ball at the hand in M1's
		-- held frame); the flash goes on the strike area ahead instead.
		if (Vector3.new(where.X, 0, where.Z) - Vector3.new(cast.casterFloor.X, 0, cast.casterFloor.Z)).Magnitude < 4 then
			where = cast.casterFloor + cast.dir * 12
		end
		at(cast, (first and first.at) or k.contactAt, function()
			ambushFlash(cast, Vector3.new(where.X, cast.floorY, where.Z) + UP * 4)
		end)
	end
	pcall(ghostCast, cast, ambush)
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
					warn("[S53] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S53] element: " .. tostring(alive))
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

local MESHES = { "Tentacle", "DomeSmooth", "RingTorus", "RingWall", "SphereHex", "Shard", "GlassPane" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose and BodyPlanPose; the hook's fade
	-- follows it. The avatar's body belongs to the universal avatar cast clip: S53 writes no avatar joints.
	RunService:BindToRenderStep("ClearbellCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
		if enabled() or next(ghosts) then
			stepGhosts()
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
			{ SPECIES_LIB, "StingFlash" }, { SPECIES_LIB, "GlitterPop" }, { SPECIES_LIB, "FadeRipple" },
			{ SPECIES_LIB, "VioletHaze" }, { SPECIES_LIB, "PushDust" },
			{ "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "RingPulse" }, { "Impact", "ImpactFlash" },
			{ "Impact", "DustSkirt" }, { "Impact", "SkidDust" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("ClearbellStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "ClearbellStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S53 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S53 companion" }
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
