--!nonstrict
-- S55 Lodestar species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-s55-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\S55\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S55" (the LodestarRig body may run another kit: E06 uses it as a stand-in
-- body, and nothing here assumes the pet runs this kit). The Cast Director draws the shared spectacle stack; this module
-- draws Lodestar's magnetism: gunmetal iron bricks (square-stud StudTile texture, pole-coloured outline) hanging on
-- red and cobalt field lines and fired off the punches (M1), a red-capped iron anchor block 20 tall dragged down the lane
-- on a brick chain and yanked back (E), a brick girder assembled 40 overhead and dropped (F), two magnet pylons bridging
-- the lane with flaring field lines (R), and the Q: a blued-steel sky, every loose brick and piece of debris lifted along
-- field lines into an iron ball 30 across with a red north cap and a cobalt south cap, crawling with arcs, brought down
-- into a crater 30 across.
-- Every hero has a white-hot core (furrows, sparks, arc cores), gunmetal iron body with magnet red or cobalt edges and a
-- blued-iron dark (grit, haze, outline).
-- The pet performs every move itself on LodestarRig through the BONE_MAP channels. The avatar's body belongs to the
-- universal avatar cast clip: S55 attaches its bricks and chain to the avatar's hand and never poses avatar joints.
-- Hook "Polarity" (server op `polarity`, Ops/polarity.luau): Mark CastVerb targets tagged `polarity = true` charge
-- enemies (phase "charge": a floating red or cobalt horseshoe glyph per charged enemy, module-level, outside any cast) and
-- collide pairs (phase "collide": the pair's field lines snap together, a spark and grit at the midpoint).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Soft matter (iron grit and crater dust) is the shared AbilitySoftVolume over blued cores;
-- field lines and arcs are AbilitySoftLine bolts; plain parts are textured iron (StudTile, RivetedSteel) or under 1.5
-- studs (plainShare <= 0.05).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/S55 (NS_FieldSpark, NS_ScrapLift, NS_PolarArc, NS_IronCrater), registered by the
-- generated Vfx/S55LodestarNiagara module as library "Lodestar" once baked.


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

-- Optional modules (pcall-guarded): the shared soft helpers (retrofit F1/F2: iron grit is Niagara smoke over blued
-- cores; field lines are SoftLine bolts) and PetController.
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
local Soft = optional("AbilitySoftVolume")
local Line = optional("AbilitySoftLine")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S55LodestarNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Lodestar (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Lodestar = Library.Lodestar or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "S55"
-- Species art palette (Decisions): white-hot core, magnet red (north) and cobalt (south) poles and field lines, gunmetal
-- iron bodies (a lit metal, never near-black), blued-iron dark (outline, grit, haze); `lime` is the ROLE edge role (the
-- lit iron edge), `grey` the grit tint for soft volumes.
local ART = {
	core = Color3.fromRGB(255, 244, 228),
	saturated = Color3.fromRGB(206, 40, 38),
	deep = Color3.fromRGB(128, 26, 28),
	dark = Color3.fromRGB(38, 44, 58),
	complement = Color3.fromRGB(36, 88, 214),
	cobaltDeep = Color3.fromRGB(22, 50, 132),
	lime = Color3.fromRGB(126, 134, 150),
	grey = Color3.fromRGB(70, 78, 96),
	iron = Color3.fromRGB(108, 116, 134),
	ironLit = Color3.fromRGB(156, 166, 186),
	hot = Color3.fromRGB(255, 214, 170),
	redHot = Color3.fromRGB(255, 120, 104),
	blueHot = Color3.fromRGB(130, 176, 255),
}
local SPECIES_LIB = "Lodestar"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (LodestarRig, kind primate; Decisions "Channel map") ─────────────────────────────────────────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front (a positive arm pitch swings the arm forward and up).
-- The profile limits two-arm lifts to ~55 deg at the shoulder (deform gate); overhead reach comes from Chest pitch and a
-- Body rear-up. A new rig is a map edit (B6, H3); bones a rig lacks are skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Chest = { { "Chest", 1 } },
	Head = { { "Head", 1 } },
	Jaw = { { "Jaw", 1 } },
	ArmL = { { "ArmL", 0.6 }, { "ForearmL", 0.3 }, { "HandL", 0.1 } },
	ArmR = { { "ArmR", 0.6 }, { "ForearmR", 0.3 }, { "HandR", 0.1 } },
	LegL = { { "LegL", 0.6 }, { "ShinL", 0.3 }, { "FootL", 0.1 } },
	LegR = { { "LegR", 0.6 }, { "ShinR", 0.3 }, { "FootR", 0.1 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", ArmL = "ArmL", ArmR = "ArmR", LegL = "LegL", LegR = "LegR" }
local GROUP_ORDER = { "Body", "Head", "ArmL", "ArmR", "LegL", "LegR" }
-- ownPart's default colour when a call passes none (gunmetal iron, never pure white).
local OWN_DEFAULT_COLOR = ART.iron

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- enemyId -> polarity glyph { colour, parts, untilAt }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, hiddenFrames = 0, bricks = 0, charges = 0, collisions = 0, swaps = 0,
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
	folder = Workspace:FindFirstChild("LodestarFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "LodestarFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The gorilla performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the punching arm (ArmR beat 1, ArmL beat 2, both fists on the finisher)
-- with a Chest drop and a Body dip into the ground punch; E the chest leads the slam (both arms over and down), then both
-- arms haul back on the chain (the yank); F ArmR points straight up (Chest pitched back, Head up), then the fist pulls
-- down as the girder drops; R both arms thrown wide (Chest open), then clapped in at the swap; Q the chest beat (fists
-- alternate on the chest, the jaw roars), both arms up with a Body rear-up and Chest pitch (two-arm lifts stay <= 55 deg,
-- profile deform gate), then both fists brought down with the ball.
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
		local punch = ramp(t, R - 0.04, C + 0.02) * settle
		if beat == 1 or beat == 2 then
			local main, other = "ArmR", "ArmL"
			if beat == 2 then
				main, other = "ArmL", "ArmR"
			end
			local roll = if beat == 1 then -1 else 1
			-- the fist cocks high, then hammers down into the floor ahead; the chest follows it down, the legs brace
			out[main] = pitch(70 * load - 20 * punch) * ang(0, 0, roll * 12 * load)
			out[other] = pitch(-10 * load + 8 * punch)
			out.Chest = pitch(-10 * load + 22 * punch) * ang(0, roll * -14 * load + roll * 10 * punch, 0)
			out.Body = CFrame.new(0, -0.5 * punch, -0.3 * punch) * pitch(10 * punch)
			out.Head = pitch(6 * load - 10 * punch)
			out.LegL, out.LegR = pitch(-12 * punch), pitch(-12 * punch)
			out.Jaw = pitch(-8 * punch)
		else
			-- the finisher: both fists raised together (<= 55 deg), the body rears, then a double ground punch
			local up = ramp(t, W, R - 0.03) * (1 - ramp(t, R - 0.03, C + 0.02))
			local slam = ramp(t, R - 0.05, C + 0.03) * settle
			out.ArmL, out.ArmR = pitch(52 * up - 15 * slam), pitch(52 * up - 15 * slam)
			out.Chest = pitch(-18 * up + 28 * slam)
			out.Body = CFrame.new(0, 0.8 * up - 0.6 * slam, 0.3 * up - 0.4 * slam) * pitch(-10 * up + 14 * slam)
			out.Head = pitch(-8 * up - 8 * slam)
			out.Jaw = pitch(-14 * slam)
			out.LegL, out.LegR = pitch(-18 * slam), pitch(-18 * slam)
		end
	elseif slot == "E" then
		-- chest-led slam (arms over and down onto the anchor), then the haul: both arms pull back hand over hand
		local lift = ramp(t, W, R - 0.08) * (1 - ramp(t, R - 0.06, R + 0.06))
		local slam = ramp(t, R - 0.08, R + 0.06) * (1 - ramp(t, C + 0.1, C + 0.35))
		local haul = ramp(t, C + 0.25, C + 0.6) * settle
		local hand = math.sin((t - C) * 18) * haul
		out.Chest = pitch(-22 * lift + 26 * slam - 12 * haul)
		out.Body = CFrame.new(0, 0.6 * lift - 0.5 * slam, 0.6 * haul) * pitch(-8 * lift + 12 * slam - 10 * haul)
		out.ArmL = pitch(50 * lift - 10 * slam + 30 * haul + 18 * hand)
		out.ArmR = pitch(50 * lift - 10 * slam + 30 * haul - 18 * hand)
		out.Head = pitch(-10 * lift + 12 * slam)
		out.Jaw = pitch(-12 * slam)
		out.LegL, out.LegR = pitch(-16 * slam - 12 * haul), pitch(-16 * slam + 10 * haul)
	elseif slot == "F" then
		-- ArmR points up at the girder, the chest pitches back to look at it; the fist pulls down at the release
		local point = ramp(t, W, W + (R - W) * 0.55) * (1 - ramp(t, R - 0.05, R + 0.08))
		local pull = ramp(t, R - 0.05, R + 0.1) * settle
		out.ArmR = pitch(95 * point + 20 * pull) * ang(0, 0, -8 * point)
		out.ArmL = pitch(-8 * point - 10 * pull)
		out.Chest = pitch(-18 * point + 14 * pull)
		out.Head = pitch(-22 * point + 10 * pull)
		out.Body = CFrame.new(0, 0.3 * point - 0.3 * pull, 0) * pitch(-6 * point + 8 * pull)
		out.LegL, out.LegR = pitch(-8 * pull), pitch(-8 * pull)
	elseif slot == "R" then
		-- both arms thrown wide (the poles), then clapped in at the swap; a second clap-down at the stun
		local wide = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.04, R + 0.08))
		local clap = ramp(t, R - 0.04, R + 0.08) * settle
		local stun = spike(t, C + 0.5, 0.05, 0.25)
		out.ArmL = pitch(40 * wide + 45 * clap - 15 * stun) * ang(0, 0, 50 * wide - 10 * clap)
		out.ArmR = pitch(40 * wide + 45 * clap - 15 * stun) * ang(0, 0, -50 * wide + 10 * clap)
		out.Chest = pitch(-14 * wide + 12 * clap + 8 * stun)
		out.Body = CFrame.new(0, 0.4 * wide - 0.3 * stun, 0) * pitch(-6 * wide + 6 * clap)
		out.Head = pitch(-8 * wide + 6 * clap)
		out.Jaw = pitch(-16 * clap * (1 - ramp(t, C + 0.2, C + 0.5)))
	elseif slot == "Q" then
		-- chest beat (fists alternate on the chest, roar), arms up with a rear-up through the gather, both fists down
		local beatEnd = W + (R - W) * 0.4
		local beating = ramp(t, W, W + 0.1) * (1 - ramp(t, beatEnd - 0.08, beatEnd))
		local beatL = math.max(0, math.sin((t - W) * 22))
		local beatR = math.max(0, -math.sin((t - W) * 22))
		local raise = ramp(t, beatEnd - 0.05, R - 0.2)
		local downAt = C + 1.0
		local down = ramp(t, downAt - 0.12, downAt + 0.02)
		local held = raise * (1 - down)
		local strain = math.sin(t * 40) * held * (1 - ramp(t, R - 0.2, R)) * 0.5 + math.sin(t * 40) * held * ramp(t, R, downAt) * 0.6
		out.ArmL = pitch(35 * beating * beatL + 52 * held + strain - 20 * down * settle) * ang(0, 0, 25 * beating * beatL)
		out.ArmR = pitch(35 * beating * beatR + 52 * held - strain - 20 * down * settle) * ang(0, 0, -25 * beating * beatR)
		out.Chest = pitch(-6 * beating - 24 * held + 30 * down * settle)
		out.Body = CFrame.new(0, 1.1 * held - 0.7 * down * settle, 0.4 * held) * pitch(-12 * held + 16 * down * settle)
		out.Head = pitch(-14 * beating - 20 * held + 14 * down * settle)
		out.Jaw = pitch(-22 * beating - 10 * held - 18 * down * settle)
		out.LegL, out.LegR = pitch(-10 * held - 20 * down * settle), pitch(-10 * held - 20 * down * settle)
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

-- S55: no multi-part creature form. Avatar casts carry the bricks and the chain from the avatar's hand; the pet performs
-- on its own body. FORMS stays empty (Debug lists it).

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

-- ── Iron: own Block parts under the F4 tiling textures (owner rule 8 Dec: no modelled round studs; a Texture child clears
-- the plain-primitive gate). Bricks wear StudTile (square studs, 1-stud pitch); the anchor, girder plates and pylons
-- wear RivetedSteel. Textures are made once per part and follow its colour and fade (E02/L12 pattern). A textured part
-- goes back to its own free list (shape "brick" or "plate") so a later Neon or plain request never receives one.
local TEX = { brick = { "rbxassetid://87617840836162", 4 }, plate = { "rbxassetid://87617840836162", 8 } } -- Studio phase: RivetedSteel read near-black on the board; plates use the square-stud tile at 8
local function ironTexture(p, kind)
	if p:FindFirstChild("S55Tex") then
		return
	end
	local tex = TEX[kind] or TEX.brick
	for _, face in Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "S55Tex"
		tx.Texture = tex[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = tex[2], tex[2]
		tx.Color3 = p.Color
		tx.Parent = p
	end
	local function sync()
		local want = 1 - (1 - p.Transparency) ^ 2
		for _, tx in p:GetChildren() do
			if tx:IsA("Texture") then
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(sync)
	sync()
end

-- An iron brick (shape "brick": square-stud texture) or a riveted plate (shape "plate"), SmoothPlastic so the texture
-- reads, gunmetal by default.
local function iron(cast, color, kind, extra)
	kind = kind or "brick"
	local p = ownPart(cast, kind, Enum.Material.SmoothPlastic, color or ART.iron, extra)
	if p then
		p.Reflectance = 0.06
		ironTexture(p, kind)
		stats.bricks += 1
	end
	return p
end

-- A heated, magnetised brick: the same square-stud iron in Neon `hot` (the white-hot accent of the palette; the leading
-- glow of the field, one brick in three or four, never a whole hero).
local function hotIron(cast, kind)
	-- Studio phase: textured Neon read as pale beige (no glow under the Texture); the lit edge brick instead.
	return iron(cast, ART.ironLit, kind)
end

-- A Model holding a construct's iron with one outline Highlight in its pole colour (red or cobalt: the magnetised edge)
-- or the blued-iron dark. Budget: at most 4 per cast (12 Highlights per cast, design).
local function outlined(cast, name, parts, edge)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = getFolder()
	for _, p in parts do
		if p then
			p.Parent = model
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = edge or ART.dark
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	if cast then
		cast.models = cast.models or {}
		table.insert(cast.models, model)
	end
	return model
end

-- The cast's soft field (iron grit on the shared helper, neutral sheets tinted blued iron), or nil when the helper is
-- missing. Call it before the move adds any element: elements run last-added first, so its flush runs after every layer.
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
					warn("[S55] soft: " .. tostring(err))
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

-- The cast's field-line set (AbilitySoftLine on the shared BoltStrip, tinted per bolt), or nil when the helper is
-- missing (the move then draws no lines; its iron still carries the shape).
local function lineSet(cast)
	if cast.lines == nil then
		cast.lines = false
		if Line and Line.Ready and Line.Ready() then
			local floorY = cast.floorY
			cast.lines = Line.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				colour = { emissive = ART.saturated, core = ART.core, dark = ART.dark },
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[S55] line: " .. tostring(err))
				end,
			})
		end
	end
	return cast.lines or nil
end

-- A field line in a pole colour (a SoftLine bolt with a solid body, no forks), or nil.
local function fieldLine(cast, colour, body, width)
	local set = lineSet(cast)
	if not set then
		return nil
	end
	local hot = if colour == ART.complement then ART.blueHot else ART.redHot
	return Line.Bolt(set, { width = width or 3.6, body = body or 1.5, forks = 0,
		colour = { emissive = colour, core = ART.core, dark = ART.dark } }) -- white-hot core, pole-coloured edge (Studio: redHot/blueHot never reached the bright band)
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

-- ── S55 shared pieces ───────────────────────────────────────────────────────────────────────────────
-- A right-handed frame with X along `x` and Y as close to `y` as stays orthogonal.
local function frameXY(c, x, y)
	x = if x.Magnitude > 1e-4 then x.Unit else Vector3.xAxis
	local z = x:Cross(y)
	if z.Magnitude < 1e-4 then
		z = x:Cross(if math.abs(x.Y) < 0.9 then UP else Vector3.zAxis)
	end
	z = z.Unit
	return CFrame.fromMatrix(c, x, z:Cross(x), z)
end

-- A pool mesh line from a to b (BeamCylinder: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Camera guard (checklist 2): iron near the follow camera fades to 0.2 instead of enclosing it (orbiting and strafing
-- casts swing the camera round the anchor, pylons and the ball).
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.2 + 0.8 * math.clamp((d - r) / 6, 0, 1)
end

local function park(p)
	if p then
		p.CFrame = PARK
	end
end

-- Place an own iron part: centre c, X along `along`, Y toward `up`, size s, opacity a (0 hides).
local function put(p, c, along, up, s, a)
	if not p then
		return
	end
	if a <= 0.01 then
		p.CFrame = PARK
		return
	end
	p.Size = s
	p.CFrame = frameXY(c, along, up)
	p.Transparency = 1 - a * camClear(c, s.Magnitude * 0.5)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- A point and tangent on an upright arch: feet at `a` and `b`, crown `h` above the chord.
local function archAt(a, b, h, u)
	local p = a:Lerp(b, u) + UP * (h * 4 * u * (1 - u))
	local tan = (b - a) + UP * (h * 4 * (1 - 2 * u))
	return p, tan
end

-- Pose a field line (SoftLine bolt) or hide it.
local function poseLine(bolt, from, to, alpha, t, o)
	if not bolt then
		return
	end
	if alpha <= 0.01 then
		Line.Hide(bolt)
		return
	end
	o = o or {}
	Line.Pose(bolt, from, to, { alpha = alpha, width = o.width, body = o.body, amp = o.amp or 0.35, grow = o.grow or 1,
		bow = o.bow or 0, taper = o.taper or 0.9, t = t, kink = o.kink or 0.4 })
end

-- Field spark (FieldSpark: white-hot snap, filings combed out, magnet glow, blued grit) with Starburst standing in.
local function spark(cast, pos, size, colour)
	return speciesBurst(cast, "FieldSpark", { at = pos, size = size, color = { emissive = colour or ART.saturated, dark = ART.dark } },
		{ "Energy", "Starburst" })
end

local function crater(cast, pos, size, colour)
	return speciesBurst(cast, "IronCrater", { at = pos, size = size, color = { emissive = colour or ART.saturated, dark = ART.dark } },
		{ "Impact", "DustColumn" })
end

local function dustSkirt(cast, pos, size)
	burst(cast, "Impact", "DustSkirt", { at = pos, size = size, color = { dark = ART.dark, emissive = ART.grey } })
end

local function poleColour(name)
	return if name == "blue" then ART.complement else ART.saturated
end

-- ── Polarity glyphs (module-level, outside any cast; abilityKit hook "polarity") ──────────────────────────────
-- One small horseshoe magnet per charged enemy in its pole colour (three Neon pieces, each under 1.5 studs: a mark glyph,
-- not a hero), floating over the enemy's head, turning slowly. The server's charge targets set and clear it; it expires
-- with the charge (6 s) on this client's server clock.
local GLYPH_LIFE = 6
local function glyphParts()
	local list = {}
	for i = 1, 3 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Size = if i == 3 then Vector3.new(1.4, 0.36, 0.36) else Vector3.new(0.36, 1.1, 0.36)
		p.CFrame = PARK
		p.Parent = getFolder()
		list[i] = p
	end
	return list
end

local function dropGlyph(id)
	local g = cues[id]
	if g then
		for _, p in g.parts do
			p:Destroy()
		end
		cues[id] = nil
	end
end

local function setGlyph(id, colour, now)
	if colour ~= "red" and colour ~= "blue" then
		dropGlyph(id)
		return
	end
	local g = cues[id]
	if not g then
		g = { parts = glyphParts(), born = now }
		cues[id] = g
		stats.charges += 1
	end
	g.colour = colour
	g.untilAt = now + GLYPH_LIFE
	g.flipAt = now
	local c = poleColour(colour)
	for i, p in g.parts do
		p.Color = if i == 3 then c else c:Lerp(ART.core, 0.25)
	end
end

local function stepCues()
	local now = serverNow()
	for id, g in cues do
		local model = findEnemy(id)
		if not model or now >= g.untilAt then
			dropGlyph(id)
			continue
		end
		local pos, ext = enemyTop(model)
		local top = pos + UP * (ext.Y * 0.5 + 1.6)
		g.pos = top
		local turn = CFrame.Angles(0, (now - g.born) * 2.2, 0)
		local pop = 1 + 0.6 * spike(now, g.flipAt, 0.04, 0.25)
		local base = CFrame.new(top) * turn
		local f = law11Factor(top, pos.Y - ext.Y * 0.5)
		local alpha = f * (1 - lin(now, g.untilAt - 0.4, g.untilAt))
		for i, p in g.parts do
			local off = if i == 1 then Vector3.new(-0.55, 0, 0) elseif i == 2 then Vector3.new(0.55, 0, 0) else Vector3.new(0, 0.55, 0)
			p.Size = (if i == 3 then Vector3.new(1.4, 0.36, 0.36) else Vector3.new(0.36, 1.1, 0.36)) * pop
			p.CFrame = base * CFrame.new(off * pop)
			p.Transparency = 1 - alpha
		end
	end
end

-- A collision (server midpoint strike): the two enemies' field lines snap into the point, a white-hot spark, grit.
local function drawCollide(cast, target, now)
	local point = typeof(target.point) == "Vector3" and target.point or target.from
	if typeof(point) ~= "Vector3" then
		return
	end
	stats.collisions += 1
	local radius = target.radius or 8
	local function posOf(id)
		local g = cues[id]
		if g and g.pos then
			return g.pos
		end
		local m = findEnemy(id)
		if m then
			local p = enemyTop(m)
			return p
		end
		return point + UP * 3
	end
	local pa, pb = posOf(target.a), posOf(target.b)
	local t0 = clockOf(cast)
	local red = fieldLine(cast, ART.saturated, 1.0, 2.2)
	local blue = fieldLine(cast, ART.complement, 1.0, 2.2)
	element(cast, function(t)
		local u = smooth(lin(t, t0, t0 + 0.12))
		local alpha = 1 - lin(t, t0 + 0.18, t0 + 0.5)
		local hit = point + UP * 3
		poseLine(red, pa, pa:Lerp(hit, u), alpha, t, { bow = 3 * (1 - u), width = 2.2, body = 1.0 })
		poseLine(blue, pb, pb:Lerp(hit, u), alpha, t, { bow = 3 * (1 - u), width = 2.2, body = 1.0 })
		return alpha > 0
	end)
	spark(cast, point + UP * 3, radius * 2.2, ART.saturated)
	spark(cast, point + UP * 3, radius * 1.6, ART.complement)
	dustSkirt(cast, point, radius * 2)
end

-- Mark CastVerb targets tagged `polarity` (any S55 caster; glyphs are module-level, collisions ride the live cast).
local function onPolarity(payload)
	local now = serverNow()
	local cast = payload.castId and casts[payload.castId]
	for _, target in payload.targets or {} do
		if type(target) == "table" and target.polarity then
			if target.phase == "charge" and target.chargeOf ~= nil then
				setGlyph(target.chargeOf, target.colour, now)
			elseif target.phase == "collide" and target.enemyId == nil then
				dropGlyph(target.a)
				dropGlyph(target.b)
				if cast and not cast.ended then
					drawCollide(cast, target, now)
				end
			end
		end
	end
end

local M = {}

-- ── M1 Lodestar jab: three ground punches; iron bricks hang on field-line arcs 12 tall, then fire forward ─────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local fin = beat >= 3
	local soft = softField(cast)
	local n = if fin then (if reduced then 8 else 18) else (if reduced then 6 else 12)
	local crown = if fin then 14 else 12
	local half = if fin then 11 else 8
	local ahead = if fin then 8 else 7
	local radius = (cast.fp and cast.fp.radius) or (if fin then 30.4 else (if beat == 1 then 24 else 28.8))
	local spread = if fin then 62 else (if beat == 1 then 52 else 60)
	local colourOf = function(side)
		if beat == 1 then
			return ART.saturated
		elseif beat == 2 then
			return ART.complement
		end
		return if side < 0 then ART.saturated else ART.complement
	end
	-- The arcs: three nested arches across the view (outer 1, middle 0.72, inner 0.45), each a field line.
	local ARCS = { { w = 1, h = 1 }, { w = 0.72, h = 0.8 }, { w = 0.45, h = 0.58 } }
	local BS = if fin then Vector3.new(5.6, 2.8, 2.8) else Vector3.new(5.0, 2.5, 2.5)
	if reduced then
		BS *= 1.2
	end
	local rng = rngFor(cast, 21 + beat)
	local bricks, redParts, blueParts = {}, {}, {}
	for i = 1, n do
		local j = (i - 1) % 3 + 1
		local u = 0.12 + 0.76 * ((i - 1) // 3 + 0.5) / math.ceil(n / 3)
		if j == 2 then
			u = 1 - u
		end
		local side = if u < 0.5 then -1 else 1
		local colour = colourOf(side)
		local p = if i % 3 == 0 then hotIron(cast) else iron(cast, if i % 3 == 1 then ART.ironLit else ART.iron)
		if p then
			table.insert(if colour == ART.complement then blueParts else redParts, p)
		end
		local a = -spread + 2 * spread * (i - 0.5) / n + rng:NextNumber(-4, 4)
		bricks[i] = {
			part = p, arc = j, u = u, spin = rng:NextNumber(-1, 1),
			from = o + dir * rng:NextNumber(2, 5) + rgt * rng:NextNumber(-5, 5),
			lift = W + (R - W) * (0.05 + 0.35 * rng:NextNumber()),
			target = o + turnFlat(dir, a) * (radius * rng:NextNumber(0.72, 0.92)),
			land = C + 0.02 + 0.05 * rng:NextNumber(),
		}
	end
	if #redParts > 0 then
		outlined(cast, "JabRed", redParts, ART.saturated)
	end
	if #blueParts > 0 then
		outlined(cast, "JabBlue", blueParts, ART.complement)
	end
	-- the arch frame: its centre slides from `ahead` out toward the fan edge with the release (the WAVE front)
	local function front(t)
		if t < R then
			return ahead
		end
		return ahead + (radius * 0.78 - ahead) * smooth(lin(t, R, C + 0.06))
	end
	local function arch(t, j)
		local c = o + dir * front(t)
		local w = half * ARCS[j].w
		return c - rgt * w, c + rgt * w, crown * ARCS[j].h
	end
	element(cast, function(t)
		if t < W then
			for _, b in bricks do
				park(b.part)
			end
			return true
		end
		local fade = 1 - lin(t, E - 0.2, E)
		for _, b in bricks do
			local a, bb, h = arch(t, b.arc)
			local hang, tan = archAt(a, bb, h, b.u)
			if t < b.lift then
				park(b.part)
			elseif t < R then
				-- lifted off the floor along a curve onto its place on the field line (the magnetised spray)
				local u = smooth(lin(t, b.lift, math.min(R - 0.02, b.lift + 0.16)))
				local p = bezier(b.from, b.from:Lerp(hang, 0.5) + UP * 3, hang, u)
				put(b.part, p, tan:Lerp(UP, 0.5 * (1 - u)), dir, BS * (0.6 + 0.4 * u), 1)
			elseif t < b.land then
				-- fired: the bricks leave the arch and fly to their landing points across the fan
				local u = lin(t, R + 0.02, b.land)
				local p = bezier(hang, hang:Lerp(b.target, 0.55) + UP * 2, b.target + UP * (BS.Y * 0.5), smooth(u))
				put(b.part, p, turnFlat(dir, 360 * u * b.spin), UP:Lerp(dir, 0.4 * (1 - u)), BS, 1)
			else
				put(b.part, b.target + UP * (BS.Y * 0.5), turnFlat(dir, 90 + 40 * b.spin), UP, BS, fade)
			end
		end
		return t < E
	end)
	-- The field lines: the outer and middle arches (beats 1 and 2: the beat's pole colour; the finisher: red left half,
	-- cobalt right half). They flare at the release and travel with the front, then fade into the landing.
	local lines = {}
	if fin then
		local nArcs = if reduced then 1 else 2
		for j = 1, nArcs do
			table.insert(lines, { arc = j, half = -1, bolt = fieldLine(cast, ART.saturated) })
			table.insert(lines, { arc = j, half = 1, bolt = fieldLine(cast, ART.complement) })
		end
	else
		for j = 1, (if reduced then 1 else 2) do
			table.insert(lines, { arc = j, bolt = fieldLine(cast, colourOf(0)) })
		end
	end
	element(cast, function(t)
		local alpha = lin(t, W + 0.03, W + 0.12) * (1 - lin(t, C + 0.04, C + 0.2))
		local flare = 1 + 0.6 * spike(t, R, 0.02, 0.12)
		for _, l in lines do
			local a, b, h = arch(t, l.arc)
			if l.half then
				local mid = archAt(a, b, h, 0.5)
				local foot = if l.half < 0 then a else b
				poseLine(l.bolt, foot, mid, alpha, t, { bow = h * 0.22, width = 3.8 * flare, body = 1.6 * flare })
			else
				poseLine(l.bolt, a, b, alpha, t, { bow = h, width = 3.8 * flare, body = 1.6 * flare })
			end
		end
		return t < E
	end)
	-- Niagara: source FieldSpark at the punch, path ScrapLift under the arch through the wind-up, contact sparks and
	-- rubble at the landings (the finisher adds the shock ring and a grit bank).
	local punch = o + dir * 3
	at(cast, W + (R - W) * 0.1, function()
		speciesBurst(cast, "ScrapLift", { at = punch + dir * (ahead - 3) + UP * 5, size = if fin then 22 else 16,
			loopFor = math.max(0.1, R - W), color = { emissive = colourOf(0), dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end)
	at(cast, R, function()
		spark(cast, punch + UP * 1.5, if fin then 18 else 12, colourOf(0))
	end)
	at(cast, C + 0.04, function()
		for i = 1, n, (if reduced then 3 else 2) do
			spark(cast, bricks[i].target + UP, if fin then 10 else 8, colourOf(if bricks[i].u < 0.5 then -1 else 1))
		end
		burst(cast, "Impact", "RubbleSpray", { at = o + dir * (radius * 0.6) + UP, size = if fin then 26 else 18, color = { dark = ART.dark, emissive = ART.iron } })
		if fin then
			burst(cast, "Impact", "ShockRingGround", { at = o + dir * 4, size = radius * 1.4, color = { emissive = ART.deep, dark = ART.dark } })
			burst(cast, "Impact", "ImpactFlash", { at = o + dir * 6 + UP * 3, size = 14, color = { emissive = ART.core } })
		end
	end)
	if soft and fin then
		local lobes = {}
		local nl = if reduced then 2 else 4
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), a = -spread + 2 * spread * (i - 0.5) / nl }
		end
		element(cast, function(t)
			local alpha = 0.7 * lin(t, C, C + 0.08) * (1 - lin(t, E - 0.35, E))
			for _, l in lobes do
				Soft.Place(l.tok, o + turnFlat(dir, l.a) * (radius * 0.8) + UP * 2, 1.8, alpha)
			end
			return t < E
		end)
	end
end

-- ── E Anchor press: an iron anchor block 20 tall slams down, drags itself down the lane on a brick chain, is yanked back ─
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local fp = cast.fp or {}
	local LEN = fp.length or 95
	local START, FAR, BACK = 10, math.min(LEN - 8, LEN * 0.88), 14
	-- Studio (lead note d): the server sweep runs ~150 studs/s, out C..C+0.58, back C+0.62..C+1.22 (hits sampled 11 Dec).
	local OUT, TURN, RET = C + 0.58, C + 0.62, C + 1.22
	local BW, BH, BD = 20, 24, 12
	-- position along the lane (the anchor's centre) at cast time t
	local function along(t)
		if t < OUT then
			return START + (FAR - START) * lin(t, C, OUT)
		elseif t < TURN then
			return FAR
		elseif t < RET then
			return FAR + (BACK - FAR) * lin(t, TURN, RET)
		end
		return BACK
	end
	-- the anchor drops from 7 above its slam spot through the wind-up's last third; it rides the floor after
	local function lift(t)
		if t < R - 0.12 then
			return 7 * (1 - smooth(lin(t, W, W + (R - W) * 0.6))) + 7 * smooth(lin(t, W + (R - W) * 0.6, R - 0.12))
		elseif t < R then
			local u = lin(t, R - 0.12, R)
			return 7 * (1 - u * u)
		end
		return 0
	end
	local function tilt(t)
		-- dragged forward it leans back on its heel; yanked back it leans toward the caster
		local fwd = spike(t, C + 0.12, 0.1, 0.2) * 12
		local bwd = spike(t, OUT + 0.12, 0.08, 0.2) * -14
		return fwd + bwd
	end
	local grow = function(t)
		return smooth(lin(t, W, W + (R - W) * 0.55))
	end
	local body = iron(cast, ART.iron, "plate")
	local cap = iron(cast, ART.saturated, "plate")
	local band = hotIron(cast, "plate")
	local shackle = { iron(cast, ART.iron), iron(cast, ART.iron), iron(cast, ART.iron) }
	outlined(cast, "Anchor", { body, cap, band, shackle[1], shackle[2], shackle[3] }, ART.saturated)
	local function anchorFrame(t)
		local x = along(t)
		local base = o + dir * x + UP * lift(t)
		return CFrame.fromMatrix(base, rgt, UP, -dir) * CFrame.Angles(rad(tilt(t)), 0, 0)
	end
	element(cast, function(t)
		local g = grow(t)
		local fade = 1 - lin(t, E - 0.65, E - 0.35)
		if t < W or g <= 0.01 or fade <= 0.01 then
			for _, p in { body, cap, band, shackle[1], shackle[2], shackle[3] } do
				park(p)
			end
			return t < E
		end
		local f = anchorFrame(t)
		local h = BH * g
		local up, side = f.UpVector, f.RightVector
		local c = f.Position + up * (h * 0.5)
		put(body, c, side, up, Vector3.new(BW, h, BD), fade)
		put(band, f.Position + up * (h * 0.3), side, up, Vector3.new(BW + 0.5, 2.6 * g, BD + 0.5), fade)
		put(cap, f.Position + up * (h + 0.8 * g), side, up, Vector3.new(BW + 0.6, 1.6 * g, BD + 0.6), fade)
		local topY = h + 1.6 * g
		put(shackle[1], f.Position + up * (topY + 2.6 * g) - side * 2.6, side, up, Vector3.new(1.4, 5.2 * g, 1.4), fade)
		put(shackle[2], f.Position + up * (topY + 2.6 * g) + side * 2.6, side, up, Vector3.new(1.4, 5.2 * g, 1.4), fade)
		put(shackle[3], f.Position + up * (topY + 5.2 * g), side, up, Vector3.new(6.6, 1.4, 1.4), fade)
		return t < E
	end)
	-- The chain of iron bricks from the caster's hand to the shackle: slack while the anchor drags, taut on the yank.
	local nLinks = if reduced then 7 else 14
	local links = {}
	for i = 1, nLinks do
		links[i] = if i % 3 == 0 then hotIron(cast) else iron(cast, if i % 2 == 0 then ART.ironLit else ART.iron)
	end
	outlined(cast, "Chain", links, ART.dark)
	local function shackleTop(t)
		local f = anchorFrame(t)
		return f.Position + f.UpVector * (BH + 1.6 + 5.2)
	end
	element(cast, function(t)
		local show = lin(t, R - 0.1, R + 0.05) * (1 - lin(t, E - 0.5, E - 0.25))
		if show <= 0.01 then
			for _, p in links do
				park(p)
			end
			return t < E
		end
		local a = socketOf(cast)
		local b = shackleTop(t)
		local taut = spike(t, OUT + 0.05, 0.1, 0.35)
		local sag = (b - a).Magnitude * 0.12 * (1 - taut)
		local n = #links
		for i, p in links do
			local u = (i - 0.5) / n
			local q = a:Lerp(b, u) - UP * (sag * 4 * u * (1 - u))
			local d = b - a
			local twist = if i % 2 == 0 then 90 else 0
			local alongV = if d.Magnitude > 1e-3 then d.Unit else dir
			local upV = CFrame.fromAxisAngle(alongV, rad(twist)):VectorToWorldSpace(UP)
			put(p, q, alongV, upV, Vector3.new((b - a).Magnitude / n * 0.92, 1.6, 2.2), show)
		end
		return t < E
	end)
	-- The drag furrow: two white-hot lines at the anchor's foot edges from its slam spot to where it is, cooling.
	local furrow = { mesh(cast, "BeamCylinder", ART.hot, Enum.Material.Neon, Vector3.new(1.8, 1, 1.8)),
		mesh(cast, "BeamCylinder", ART.hot, Enum.Material.Neon, Vector3.new(1.8, 1, 1.8)) }
	element(cast, function(t)
		local hot = lin(t, C - 0.02, C + 0.04) * (1 - lin(t, RET + 0.1, E - 0.3))
		for i, g in furrow do
			if g then
				if hot <= 0.02 then
					hide(g)
				else
					local side = rgt * (if i == 1 then -BW * 0.45 else BW * 0.45)
					local a = o + dir * START + side + UP * 0.3
					local b = o + dir * math.max(START + 0.5, along(math.min(t, OUT))) + side + UP * 0.3
					g:SetSize(Vector3.new(1.8, (b - a).Magnitude, 1.8))
					g:PivotTo(lineCF(a, b))
					g:SetTransparency(1 - hot)
				end
			end
		end
		return t < E
	end)
	-- The pull: two red field lines from the hand to the cap flare through the yank.
	local pullLines = { fieldLine(cast, ART.saturated), fieldLine(cast, ART.saturated) }
	element(cast, function(t)
		local alpha = lin(t, R - 0.15, R) * (1 - lin(t, RET + 0.05, RET + 0.3))
		local flare = 1 + 0.8 * spike(t, OUT + 0.05, 0.05, 0.25)
		local a = socketOf(cast)
		local b = shackleTop(t)
		poseLine(pullLines[1], a, b, alpha, t, { bow = 5, width = 2.8 * flare, body = 1.2 * flare })
		poseLine(pullLines[2], a, b - UP * 4, alpha * 0.8, t, { bow = 9, width = 2.2 * flare, body = 0.9 * flare })
		return t < E
	end)
	-- Iron grit trails behind the dragged block (soft lobes), and a grit bank where it is yanked back to.
	if soft then
		local trail = {}
		for i = 1, (if reduced then 2 else 5) do
			trail[i] = { tok = Soft.Lobe(soft, ART.grey), lag = i * 5 }
		end
		element(cast, function(t)
			local alpha = 0.8 * lin(t, C, C + 0.05) * (1 - lin(t, RET + 0.2, E - 0.45))
			local x = along(t)
			local back = if t < OUT then -1 else 1
			for _, l in trail do
				local xx = math.clamp(x + back * l.lag, START, FAR)
				Soft.Place(l.tok, o + dir * xx + UP * 2.5, 2.4, alpha)
			end
			return t < E
		end)
	end
	-- Niagara: the slam (source), ScrapLift riding the block (path), craters at the slam and the return (contact).
	at(cast, R, function()
		local slam = o + dir * START
		crater(cast, slam, 40, ART.saturated)
		spark(cast, slam + UP * (BH + 2), 22, ART.saturated)
		burst(cast, "Impact", "ImpactFlash", { at = slam + UP * 3, size = 22, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = slam, size = 30, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, C, function()
		speciesBurst(cast, "ScrapLift", { at = function()
			return anchorFrame(clockOf(cast)).Position + UP * 6
		end, size = 30, loopFor = RET - C, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end)
	at(cast, OUT, function()
		local p = o + dir * FAR
		crater(cast, p, 36, ART.saturated)
		dustSkirt(cast, p, 30)
	end)
	at(cast, RET, function()
		local p = o + dir * BACK
		crater(cast, p, 34, ART.complement)
		spark(cast, p + UP * 12, 20, ART.complement)
		dustSkirt(cast, p, 32)
	end)
	at(cast, E - 0.8, function()
		burst(cast, "Impact", "RubbleSpray", { at = o + dir * BACK + UP * 6, size = 28, color = { dark = ART.dark, emissive = ART.iron } })
	end)
end

-- ── F Iron fall: the gorilla points up; a brick girder assembles 40 overhead and drops ──────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local T = (cast.fp and cast.fp.origin) or (o + dir * 22)
	T = Vector3.new(T.X, cast.floorY, T.Z)
	local radius = (cast.fp and cast.fp.radius) or 16
	local LEN = 30
	local per = if reduced then 4 else 8
	local DROP = R - 0.25
	-- girder centre, axis (along) and up at cast time t
	local function girder(t)
		local tiltHang = 30
		if t < DROP then
			return T + UP * 40, turnFlat(rgt, 0), tiltHang
		elseif t < C then
			local u = lin(t, DROP, C)
			local y = 40 + (6 - 40) * u * u
			return T + UP * y - dir * (2 * u), rgt, tiltHang + (55 - tiltHang) * u
		end
		local settle = spike(t, C, 0.02, 0.2)
		return T + UP * (6 + 0.8 * settle) - dir * 2, rgt, 55 - 4 * settle
	end
	local function frame(t)
		local c, ax, tiltDeg = girder(t)
		local axis = CFrame.fromAxisAngle(dir, rad(-tiltDeg)):VectorToWorldSpace(ax)
		local up = axis:Cross(dir).Unit
		if up.Y < 0 then
			up = -up
		end
		return c, axis, up
	end
	local rng = rngFor(cast, 31)
	local rows = { { y = 3.0, size = Vector3.new(LEN / per * 0.96, 1.6, 5.6), col = ART.iron },
		{ y = 0, size = Vector3.new(LEN / per * 0.96, 4.4, 2.0), col = ART.hot },
		{ y = -3.0, size = Vector3.new(LEN / per * 0.96, 1.6, 5.6), col = ART.iron } }
	local pieces, red, blue = {}, {}, {}
	for r, row in rows do
		for i = 1, per do
			local x = -LEN * 0.5 + LEN * (i - 0.5) / per
			local p = if row.col == ART.hot then hotIron(cast) else iron(cast, row.col)
			if p then
				table.insert(if x < 0 then red else blue, p)
			end
			local a = rng:NextNumber(0, 360)
			table.insert(pieces, { part = p, x = x, y = row.y, size = row.size,
				from = T + turnFlat(dir, a) * rng:NextNumber(6, 13), at = W + (R - W) * (0.08 + 0.45 * rng:NextNumber()) })
		end
	end
	outlined(cast, "GirderRed", red, ART.saturated)
	outlined(cast, "GirderBlue", blue, ART.complement)
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.3, E)
		local c, axis, up = frame(t)
		for _, pc in pieces do
			if t < pc.at then
				park(pc.part)
			else
				local slot = c + axis * pc.x + up * pc.y
				local u = smooth(lin(t, pc.at, pc.at + 0.3))
				local p = if u < 1 then bezier(pc.from, pc.from:Lerp(slot, 0.4) + UP * 12, slot, u) else slot
				put(pc.part, p, axis, up, pc.size * (0.5 + 0.5 * u), fade)
			end
		end
		return t < E
	end)
	-- The magnetising pull: a red and a cobalt field line from the pointing hand to the girder's two ends.
	local lines = { fieldLine(cast, ART.saturated), fieldLine(cast, ART.complement) }
	element(cast, function(t)
		local alpha = lin(t, W + 0.05, W + 0.15) * (1 - lin(t, R - 0.05, C))
		local c, axis = frame(t)
		local src = socketOf(cast)
		poseLine(lines[1], src, c - axis * (LEN * 0.5), alpha, t, { bow = 4, width = 2.6, body = 1.1 })
		poseLine(lines[2], src, c + axis * (LEN * 0.5), alpha, t, { bow = 4, width = 2.6, body = 1.1 })
		return t < E
	end)
	-- The crater: torn iron-dark slabs heave round the strike (Full 6, Reduced 3).
	local ring = {}
	local nr = if reduced then 3 else 6
	for i = 1, nr do
		local d = turnFlat(dir, (i - 0.5) * 360 / nr + 15)
		ring[i] = { h = mesh(cast, "SlabTorn", if i % 2 == 0 then ART.grey else ART.dark, Enum.Material.SmoothPlastic, Vector3.new(7, 5, 1.6)), d = d }
	end
	element(cast, function(t)
		local heave = outBack(lin(t, C - 0.02, C + 0.12)) * (1 - smooth(lin(t, E - 0.4, E)))
		for _, r in ring do
			if r.h then
				if heave <= 0.02 then
					hide(r.h)
				else
					r.h:SetSize(Vector3.new(7, 5 * heave, 1.6))
					r.h:PivotTo(look(T + r.d * (radius * 0.6), r.d) * CFrame.Angles(rad(-28), 0, 0))
				end
			end
		end
		return t < E
	end)
	if soft then
		local lobes = {}
		local nl = if reduced then 3 else 6
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), a = i * (2 * math.pi / nl) }
		end
		element(cast, function(t)
			local u = lin(t, C, C + 0.35)
			local alpha = 0.8 * lin(t, C, C + 0.04) * (1 - lin(t, E - 0.4, E))
			for _, l in lobes do
				Soft.Place(l.tok, T + Vector3.new(math.cos(l.a), 0, math.sin(l.a)) * (3 + (radius - 5) * smooth(u)) + UP * 2.2, 2.2, alpha)
			end
			return t < E
		end)
	end
	-- Niagara: arcs on the girder as it magnetises (source), the strike (contact).
	at(cast, W + (R - W) * 0.3, function()
		speciesBurst(cast, "PolarArc", { at = function()
			return (frame(clockOf(cast)))
		end, size = 40, loopFor = math.max(0.1, C - (W + (R - W) * 0.3)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
	end)
	at(cast, C, function()
		crater(cast, T, radius * 2.6, ART.saturated)
		burst(cast, "Impact", "ImpactFlash", { at = T + UP * 3, size = 20, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = T, size = radius * 2, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Impact", "RubbleSpray", { at = T + UP, size = 24, color = { dark = ART.dark, emissive = ART.iron } })
		spark(cast, T + UP * 8, 18, ART.complement)
	end)
end

-- ── R Pole swap: two magnet pylons bridge the lane with flaring field lines; the lane swaps ends and clashes ────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.5 }
	local fp1 = (p1.footprint) or cast.fp or {}
	local LEN = fp1.length or 70
	local HALF = (fp1.width or 20) * 0.5
	local Mid = o + dir * (LEN * 0.5)
	local PH = 22
	local sides = { { s = -1, col = ART.saturated }, { s = 1, col = ART.complement } }
	local pylons = {}
	for i, sd in sides do
		local shaft = iron(cast, ART.iron, "plate")
		local cap = iron(cast, sd.col, "plate")
		local foot = iron(cast, ART.ironLit, "plate")
		pylons[i] = { s = sd.s, col = sd.col, parts = { shaft, cap, foot } }
		outlined(cast, "Pylon" .. i, pylons[i].parts, sd.col)
	end
	local function pylonTop(py, t)
		local rise = outBack(lin(t, W, W + (R - W) * 0.6))
		local lean = -py.s * (10 * spike(t, p2.at, 0.04, 0.3))
		-- Studio (footprint law): the pylons stand just INSIDE the lane edges (drawn art must read 0 outside the lane).
		local base = Mid + rgt * (py.s * math.max(HALF - 3.6, 3.6))
		local up = CFrame.fromAxisAngle(dir, rad(lean)):VectorToWorldSpace(UP)
		return base, up, rise
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.35, E)
		for _, py in pylons do
			local base, up, rise = pylonTop(py, t)
			if rise <= 0.02 or fade <= 0.01 then
				for _, p in py.parts do
					park(p)
				end
			else
				local h = PH * rise
				put(py.parts[1], base + up * (h * 0.5), dir, up, Vector3.new(6, h, 6), fade)
				put(py.parts[2], base + up * (h + 1.6), dir, up, Vector3.new(7, 3.2, 7), fade)
				put(py.parts[3], base + up * 0.8, dir, up, Vector3.new(7, 1.6, 7), fade)
			end
		end
		return t < E
	end)
	-- Four field lines bridge the lane between the pole heads (side-on arcs, never a ring), alternating red and
	-- cobalt; they flare at the swap (part 1) and snap white at the clash (part 2).
	local nl = if reduced then 2 else 4
	local lines = {}
	for i = 1, nl do
		lines[i] = { bolt = fieldLine(cast, if i % 2 == 1 then ART.saturated else ART.complement, 1.3, 3.0), bow = 2 + 7 * (i - 1) / math.max(1, nl - 1), drop = (i - 1) * 2.2 }
	end
	element(cast, function(t)
		local alpha = lin(t, W + (R - W) * 0.5, R - 0.05) * (1 - lin(t, E - 0.4, E - 0.1))
		local flare = 1 + 0.7 * spike(t, R, 0.03, 0.2) + 0.6 * spike(t, p2.at, 0.03, 0.25)
		local aBase, aUp = pylonTop(pylons[1], t)
		local bBase, bUp = pylonTop(pylons[2], t)
		for _, l in ipairs(lines) do
			local a = aBase + aUp * (PH + 1.1 - l.drop)
			local b = bBase + bUp * (PH + 1.1 - l.drop)
			poseLine(l.bolt, a, b, alpha, t, { bow = l.bow, width = 4.6 * flare, body = 1.9 * flare })
		end
		return t < E
	end)
	-- Grit kicked along the lane middle at the clash (soft lobes).
	if soft then
		local lobes = {}
		for i = 1, (if reduced then 2 else 4) do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), x = LEN * (0.2 + 0.6 * (i - 0.5) / (if reduced then 2 else 4)) }
		end
		element(cast, function(t)
			local alpha = 0.75 * lin(t, p2.at, p2.at + 0.06) * (1 - lin(t, E - 0.4, E))
			for _, l in lobes do
				Soft.Place(l.tok, o + dir * l.x + UP * 2, 2.2, alpha)
			end
			return t < E
		end)
	end
	-- Niagara: arcs on each pole head (source), sparks in the lane middle at the swap and the clash (contact).
	at(cast, W + (R - W) * 0.5, function()
		for _, py in pylons do
			speciesBurst(cast, "PolarArc", { at = function()
				local base, up = pylonTop(py, clockOf(cast))
				return base + up * (PH + 1.1)
			end, size = 21, loopFor = math.max(0.1, p2.at + 0.3 - (W + (R - W) * 0.5)), color = { emissive = py.col, dark = ART.dark } }, { "Energy", "Starburst" })
		end
	end)
	at(cast, math.min(p1.at, R + 0.04), function()
		spark(cast, Mid + UP * 6, 22, ART.saturated)
		spark(cast, Mid + UP * 6, 18, ART.complement)
	end)
	at(cast, p2.at, function()
		burst(cast, "Impact", "ImpactFlash", { at = Mid + UP * 5, size = 24, color = { emissive = ART.core } })
		spark(cast, Mid - dir * (LEN * 0.22) + UP * 4, 18, ART.saturated)
		spark(cast, Mid + dir * (LEN * 0.22) + UP * 4, 18, ART.complement)
		dustSkirt(cast, Mid, 30)
	end)
end

-- ── Q Load bearing: debris lifts along field lines into an iron ball 30 across overhead, brought down into a crater ───
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local lift = parts[1] or { at = C, footprint = cast.fp }
	local crash = parts[2] or { at = C + 1.0 }
	local Cq = (lift.footprint and lift.footprint.origin) or (cast.casterFloor + dir * 70)
	Cq = Vector3.new(Cq.X, cast.floorY, Cq.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local DOWN = crash.at
	local GATHER, COMPACT = R - 0.35, R
	local CRATER, EDGE = 30, 40

	-- Sky (Tier 4): a blued-steel dark over this client while the ball hangs (SkySetPiece, one per client).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local dusk = smooth(lin(t, W + 0.2, W + 1.0)) * (1 - smooth(lin(t, DOWN + 0.5, E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.2 * dusk) },
			ColorCorrection = { Contrast = 0.06 * dusk, Saturation = -0.08 * dusk,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(206, 218, 240), dusk) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- Ball centre, diameter and spin at cast time t.
	local function ball(t)
		if t < GATHER then
			local u = smooth(lin(t, W + 0.1, GATHER))
			return Cq + UP * (12 + 18 * u), 10 + 34 * u
		elseif t < COMPACT then
			local u = smooth(lin(t, GATHER, COMPACT))
			return Cq + UP * (30 - 12 * u), 44 - 10 * u
		elseif t < DOWN - 0.15 then
			local u = lin(t, COMPACT, DOWN - 0.15)
			return Cq + UP * (18 - 2 * u + 0.4 * math.sin(t * 30) * u), 34
		elseif t < DOWN then
			local u = lin(t, DOWN - 0.15, DOWN)
			return Cq + UP * (16 + (9 - 16) * u * u), 34
		end
		return Cq + UP * (9 - 1.5 * spike(t, DOWN, 0.02, 0.2)), 34
	end
	local function spinOf(t)
		local s = lin(t, W + 0.1, DOWN)
		return rad(40 * (t - W) + 260 * s * s)
	end
	local function rot(t)
		return CFrame.fromAxisAngle(rgt, spinOf(t))
	end
	local squash = function(t)
		return 1 - 0.3 * lin(t, DOWN, DOWN + 0.08)
	end

	-- The core: a blued-iron boulder inside the shell (gives the ball its mass; holds at Reduced and low graphics).
	local core = mesh(cast, "BoulderRound", ART.dark, Enum.Material.SmoothPlastic, Vector3.new(8, 8, 8))
	element(cast, function(t)
		if not core then
			return false
		end
		local c, D = ball(t)
		local show = lin(t, W + 0.1, W + 0.3) * (1 - lin(t, E - 0.4, E))
		if show <= 0.01 then
			hide(core)
			return t < E
		end
		local d = D * 0.8
		local s = squash(t)
		core:SetSize(Vector3.new(d, d * 0.85 * s, d))
		core:PivotTo(CFrame.new(c) * rot(t) * CFrame.new(0, -d * 0.42 * s, 0))
		core:SetTransparency(1 - show)
		return t < E
	end)
	-- The pole caps: a red north cap on the ball's left, a cobalt south cap on its right (pole axis across the view).
	local caps = {
		{ s = -1, h = mesh(cast, "RimDisc", ART.saturated, Enum.Material.SmoothPlastic, Vector3.new(10, 1.6, 10)) },
		{ s = 1, h = mesh(cast, "RimDisc", ART.complement, Enum.Material.SmoothPlastic, Vector3.new(10, 1.6, 10)) },
	}
	element(cast, function(t)
		local c, D = ball(t)
		local show = lin(t, W + 0.3, W + 0.6) * (1 - lin(t, E - 0.4, E))
		for _, cp in caps do
			if cp.h then
				if show <= 0.01 then
					hide(cp.h)
				else
					local d = D * 0.62
					local axis = cp.s * rgt
					cp.h:SetSize(Vector3.new(d, D * 0.12, d))
					cp.h:PivotTo(frameXY(c + axis * (D * 0.47), dir, axis) * CFrame.fromAxisAngle(UP, spinOf(t)))
					cp.h:SetTransparency(1 - show)
				end
			end
		end
		return t < E
	end)
	-- The shell: iron bricks lifted from the floor across the field along curved paths into the ball (each a tangent
	-- plate on the sphere, spinning with it); at the crash they burst outward and lie scattered to the footprint edge.
	local n = if reduced then 18 else 44
	local rng = rngFor(cast, 41)
	local shell, red, blue = {}, {}, {}
	local BS = if reduced then Vector3.new(7, 3.5, 3.5) else Vector3.new(5.0, 2.5, 2.5)
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 1, n do
		local yv = 1 - 2 * (i - 0.5) / n
		local rr = math.sqrt(1 - yv * yv)
		local th = golden * i
		-- local sphere point: x along the pole axis (rgt), y up, z along -dir
		local lp = Vector3.new(yv, rr * math.cos(th), rr * math.sin(th))
		local p = if i % 4 == 0 then hotIron(cast) elseif i % 4 == 2 then iron(cast, ART.ironLit) else iron(cast, ART.iron)
		if p then
			table.insert(if lp.X < 0 then red else blue, p)
		end
		local a = rng:NextNumber(0, 360)
		shell[i] = {
			part = p, lp = lp,
			from = Cq + turnFlat(dir, a) * rng:NextNumber(8, 34),
			at = W + 0.12 + (GATHER - 0.2 - W - 0.12) * rng:NextNumber(),
			land = Cq + turnFlat(dir, a + rng:NextNumber(-25, 25)) * rng:NextNumber(CRATER - 6, EDGE - 2),
			spin = rng:NextNumber(-1, 1),
		}
	end
	outlined(cast, "BallRed", red, ART.saturated)
	outlined(cast, "BallBlue", blue, ART.complement)
	local function slotOf(b, t)
		local c, D = ball(t)
		local r = rot(t)
		local world = CFrame.fromMatrix(Vector3.zero, rgt, UP, -dir) * r
		local nrm = world:VectorToWorldSpace(b.lp)
		local s = squash(t)
		local pos = c + Vector3.new(nrm.X, nrm.Y * s, nrm.Z) * (D * 0.5)
		return pos, nrm
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.45, E)
		for _, b in shell do
			if t < b.at then
				park(b.part)
			elseif t < DOWN then
				local slot, nrm = slotOf(b, t)
				local u = smooth(lin(t, b.at, b.at + 0.55))
				local p = if u < 1 then bezier(b.from, b.from:Lerp(slot, 0.35) + UP * 18, slot, u) else slot
				local along = nrm:Cross(UP)
				if along.Magnitude < 0.1 then
					along = rgt
				end
				put(b.part, p, along:Lerp(UP, 0.6 * (1 - u)), nrm:Lerp(UP, 1 - u), BS * (0.6 + 0.4 * u), 1)
			else
				local u = lin(t, DOWN + 0.02, DOWN + 0.4)
				local slot = slotOf(b, DOWN)
				local p = bezier(slot, slot:Lerp(b.land, 0.5) + UP * 9, b.land + UP * (BS.Y * 0.5), smooth(u))
				put(b.part, p, turnFlat(dir, 90 + 300 * u * b.spin), UP:Lerp(dir, 0.5 * (1 - u)), BS, fade)
			end
		end
		return t < E
	end)
	-- Field lines: lift lines rise from the floor into the ball through the gather; cap-to-cap arcs over and under it.
	local liftN = if reduced then 2 else 4
	local liftLines = {}
	for i = 1, liftN do
		local a = (i - 0.5) * 360 / liftN + 45
		liftLines[i] = { bolt = fieldLine(cast, if i % 2 == 1 then ART.saturated else ART.complement, 1.2, 2.8),
			foot = Cq + turnFlat(dir, a) * 26 }
	end
	element(cast, function(t)
		local alpha = lin(t, W + 0.1, W + 0.3) * (1 - lin(t, COMPACT, COMPACT + 0.35))
		local c, D = ball(t)
		for _, l in liftLines do
			local top = c - UP * (D * 0.35) + (l.foot - Cq) * 0.15
			poseLine(l.bolt, l.foot + UP * 0.5, top, alpha, t, { bow = 6, width = 2.8, body = 1.2 })
		end
		return t < E
	end)
	local arcN = if reduced then 2 else 4
	local arcs = {}
	for i = 1, arcN do
		local over = i % 2 == 1
		local k2 = (i - 1) // 2
		arcs[i] = { bolt = fieldLine(cast, if k2 == 0 then ART.saturated else ART.complement, 1.4, 3.2), over = over, k = 0.75 + 0.35 * k2 }
	end
	element(cast, function(t)
		local alpha = lin(t, GATHER - 0.3, GATHER) * (1 - lin(t, DOWN, DOWN + 0.12))
		local flare = 1 + 0.6 * spike(t, COMPACT, 0.05, 0.3)
		local c, D = ball(t)
		local a = c - rgt * (D * 0.55)
		local b = c + rgt * (D * 0.55)
		for _, l in arcs do
			poseLine(l.bolt, a, b, alpha, t, { bow = (if l.over then 1 else -1) * D * l.k, width = 3.2 * flare, body = 1.4 * flare })
		end
		return t < E
	end)
	-- Crawling arcs over the surface (Full only): short bolts re-aimed every 0.12 s between nearby shell points.
	local crawl = {}
	if not reduced then
		for i = 1, 3 do
			crawl[i] = fieldLine(cast, if i == 2 then ART.complement else ART.saturated, 0.7, 2.0)
		end
	end
	element(cast, function(t)
		local alpha = lin(t, GATHER, COMPACT) * (1 - lin(t, DOWN - 0.05, DOWN + 0.05))
		local slot = math.floor(t / 0.12)
		for i, bolt in crawl do
			local ia = (slot * 7 + i * 13) % n + 1
			local ib = (ia + 3 + i) % n + 1
			local pa = slotOf(shell[ia], t)
			local pb = slotOf(shell[ib], t)
			poseLine(bolt, pa, pb, alpha, t, { bow = 2, width = 3.2, body = 1.2, amp = 0.8, kink = 1.2 })
		end
		return t < E
	end)
	-- The crater: a blued floor disc of radius 30 (floor art, 0.3 thick) and a rim of torn slabs heaved outward.
	local disc = ownPart(cast, "disc", Enum.Material.SmoothPlastic, ART.dark)
	local rim = {}
	local nr = if reduced then 6 else 12
	for i = 1, nr do
		local d = turnFlat(dir, (i - 0.5) * 360 / nr)
		rim[i] = { h = mesh(cast, "SlabTorn", if i % 2 == 0 then ART.grey else ART.dark, Enum.Material.SmoothPlastic, Vector3.new(12, 8, 2.4)), d = d }
	end
	element(cast, function(t)
		local open = outBack(lin(t, DOWN - 0.01, DOWN + 0.12)) * (1 - smooth(lin(t, E - 0.5, E)))
		if disc then
			if open <= 0.02 then
				park(disc)
			else
				disc.Size = Vector3.new(0.3, CRATER * 2 * math.min(1, open), CRATER * 2 * math.min(1, open))
				disc.CFrame = CFrame.new(Cq + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
				disc.Transparency = 0.1 + 0.9 * (1 - math.min(1, open))
			end
		end
		for _, r in rim do
			if r.h then
				if open <= 0.02 then
					hide(r.h)
				else
					r.h:SetSize(Vector3.new(12, 8 * open, 2.4))
					r.h:PivotTo(look(Cq + r.d * CRATER, r.d) * CFrame.Angles(rad(-32), 0, 0))
				end
			end
		end
		return t < E
	end)
	-- Crater dust: a soft column 30 tall over a blued boulder core.
	if soft then
		local dcore = mesh(cast, "BoulderRound", ART.grey, Enum.Material.SmoothPlastic, Vector3.new(16, 11, 14))
		local col = Soft.Column(soft, { base = Cq, height = 30, width = 40, smoke = ART.grey, core = dcore, key = "qdust", points = if reduced then 3 else 5 })
		element(cast, function(t)
			if t >= DOWN then
				local g = smooth(lin(t, DOWN, DOWN + 0.4))
				local alpha = 1 - lin(t, E - 0.6, E)
				Soft.ColumnStep(col, g, alpha, nil, g * alpha)
			end
			return t < E
		end)
	end
	-- Niagara: ScrapLift columns under the ball through the gather (path), PolarArc on the ball from the compaction to
	-- the drop (source of the arcs), the IronCrater, flash, ring and rubble at the crash (contact).
	at(cast, W + 0.1, function()
		for i, a in { 0, 120, 240 } do
			speciesBurst(cast, "ScrapLift", { at = Cq + turnFlat(dir, a + 30) * 14 + UP * 14, size = 40, loopFor = math.max(0.1, COMPACT - W - 0.1),
				color = { emissive = if i == 2 then ART.complement else ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
		end
	end)
	at(cast, GATHER - 0.1, function()
		for _, col in { ART.saturated, ART.complement } do
			speciesBurst(cast, "PolarArc", { at = function()
				return (ball(clockOf(cast)))
			end, size = 70, loopFor = math.max(0.1, DOWN - GATHER + 0.1), color = { emissive = col, dark = ART.dark } }, { "Energy", "Starburst" })
		end
	end)
	at(cast, COMPACT, function()
		spark(cast, (ball(COMPACT)) - rgt * 15, 26, ART.saturated)
		spark(cast, (ball(COMPACT)) + rgt * 15, 26, ART.complement)
	end)
	at(cast, DOWN, function()
		crater(cast, Cq, 74, ART.saturated)
		burst(cast, "Impact", "ImpactFlash", { at = Cq + UP * 6, size = 40, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = Cq, size = EDGE * 2, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Impact", "RubbleSpray", { at = Cq + UP * 3, size = 50, color = { dark = ART.dark, emissive = ART.iron } })
		dustSkirt(cast, Cq, EDGE * 2)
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
	freeOwn(cast) -- parks the own parts back in the folder first, so destroying a construct's Model keeps them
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
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	if cast.lines then
		pcall(Line.End, cast.lines)
		cast.lines = nil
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
		polarity = type(hook.polarity) == "table" and hook.polarity or nil,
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
	-- The server's live charges at acceptance (abilityKit.hook.polarity.charges): refresh the glyphs this client knows.
	if cast.polarity and type(cast.polarity.charges) == "table" then
		local now = serverNow()
		for id, colour in cast.polarity.charges do
			if not cues[id] or cues[id].colour ~= colour then
				pcall(setGlyph, id, colour, now)
			end
		end
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S55] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S55] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S55] element: " .. tostring(alive))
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
	local okC, errC = pcall(stepCues)
	if not okC then
		warn("[S55] glyphs: " .. tostring(errC))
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
	if kind == "CastVerb" and payload.verb == "Mark" then
		-- polarity charges and collisions (only targets tagged `polarity`, which only Ops/polarity sends)
		local ok, err = pcall(onPolarity, payload)
		if not ok then
			warn("[S55] polarity: " .. tostring(err))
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

local MESHES = { "BeamCylinder", "SlabTorn", "BoulderRound", "RimDisc" }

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
	-- body belongs to the universal avatar cast clip: S55 writes no avatar joints; its bricks and chain leave the hand.
	RunService:BindToRenderStep("LodestarCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "FieldSpark" }, { SPECIES_LIB, "ScrapLift" }, { SPECIES_LIB, "PolarArc" }, { SPECIES_LIB, "IronCrater" },
			{ "Energy", "Starburst" }, { "Energy", "BoltStrip" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" },
			{ "Impact", "RubbleSpray" }, { "Impact", "DustColumn" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("LodestarStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "LodestarStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S55 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S55 companion" }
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
