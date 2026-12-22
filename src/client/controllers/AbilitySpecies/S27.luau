--!nonstrict
-- S27 Deepcall species hero layers (pet ability overhaul, Phase 4 batch 7). Loaded by CastDirector's species loader.
-- Template seam: batch 5's S20 Rainlope (skinned body-plan rig, channel -> bone map, J3 Reduced fix, K3 law 11 fix,
-- SkySetPiece). Decisions: D:\Roblox\SuperheroPets\ability\S27\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S27". The Cast Director draws the shared spectacle stack; this module
-- draws Deepcall's calls: sea creatures rising out of the floor as if it were ocean. M1 a spectral swordfish, a giant
-- crab claw and the whale's own fluke; E six spectral sharks arcing along the lane; F a whirlpool of curling crests
-- round a dark spiral that collapses into a geyser; R a ring of kelp and coral 26 tall round the caster; Q the open sea,
-- the shadow beneath, an oxblood kraken with gold sucker rims and eight tentacles 50 tall, and the humpback (the pet's
-- own body, 46 long) breaching over it and landing on the kraken.
-- Every call hits twice (kit rows, hook "King of the deep"): at the breach and when it dives back.
--
-- Creatures are hard (MeshKit meshes: SerpentSegment chains with gold trim inlays, Lance, Petal, JawArc, ClawHook,
-- BoulderRound, BranchTree; the whale is AbilityRigDouble of the caster's own Deepcall body). Water is soft (species
-- Niagara bursts and AbilitySoftVolume lobes over ink-navy core meshes). Floor water is floor art in palette darks.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map; never hidden). Avatar casts never pose the avatar: the call starts at its hand (gold
-- Starburst and a gold call line from the hand to the breach point).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16); the whale
-- double fades through the same factor at its lowest point. The Q's sky goes through the shared SkySetPiece arbiter.
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus five species systems from
-- /Game/AbilityLib/Species/S27 (NS_BreachSpray, NS_BreachWake, NS_CrashCrown, NS_SeaSwell, NS_WhirlSpray), registered
-- by the generated Vfx/S27DeepcallNiagara module as library "Deepcall" once baked.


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

-- Shared soft-hero helpers (retrofit F1/F2) and the rig double (F4b). Each is optional: a missing helper drops its layer.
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
local Rig = optional("AbilityRigDouble")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S27DeepcallNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Deepcall (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Deepcall = Library.Deepcall or entries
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

local KIT_ID = "S27"
-- Species art palette (Decisions): foam white-hot contact core, sea blue spectral bodies, deep navy, ink navy dark (the
-- palette dark, never near-black), trident gold trims and calls; Tier 3 third accent oxblood maroon (kraken, claw,
-- coral). `lime` is the ROLE edge role (pale foam), `grey` the mist.
local ART = {
	core = Color3.fromRGB(236, 246, 255),
	saturated = Color3.fromRGB(30, 84, 190),
	deep = Color3.fromRGB(18, 44, 112),
	dark = Color3.fromRGB(16, 26, 58),
	complement = Color3.fromRGB(222, 172, 58),
	lime = Color3.fromRGB(200, 226, 250),
	grey = Color3.fromRGB(70, 86, 116),
	gold = Color3.fromRGB(255, 214, 110),
	amber = Color3.fromRGB(255, 236, 160), -- lit Neon amber (Q eyes and sucker rims): luminance ~232, warm, not white
	oxblood = Color3.fromRGB(110, 26, 36),
	coral = Color3.fromRGB(168, 48, 46),
	kelp = Color3.fromRGB(22, 74, 86),
	barnacle = Color3.fromRGB(196, 184, 150),
	foam = Color3.fromRGB(170, 204, 240),
}
local SPECIES_LIB = "Deepcall"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (channel -> bone map and the fallback groups) ──────────────────────────────────────────
-- Cast performance (DeepcallRig, skinned `swimmer`; the profile drives Body, Head, PectoralL/R, TailBase, TailStock,
-- Fluke, FlukeL/R and Jaw). Channels (model space, the whale faces -Z): +X pitch lifts the head; Tail/Stock/Fluke +X
-- pitch lifts the tail chain. Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	Jaw = { { "Jaw", 1 } },
	FinL = { { "PectoralL", 1 } },
	FinR = { { "PectoralR", 1 } },
	Tail = { { "TailBase", 1 } },
	Stock = { { "TailStock", 1 } },
	Fluke = { { "Fluke", 0.7 }, { "FlukeL", 0.15 }, { "FlukeR", 0.15 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", Jaw = "Jaw", FinL = "PectoralL", FinR = "PectoralR", Tail = "TailBase", Stock = "TailStock", Fluke = "Fluke" }
local GROUP_ORDER = { "Body", "Head", "Jaw", "PectoralL", "PectoralR", "TailBase", "TailStock", "Fluke" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated
-- The whale double's rig frame: AbilityRigDouble pivots on the companion root's rotation; measure in Studio that the
-- double's nose is -Z (S41 lesson) and put the correction here.
local WHALE_AXES = CFrame.lookAlong(Vector3.zero, -Vector3.xAxis):Inverse() -- measured 10 Dec: the double's nose runs -X in pivot space (Head - Fluke = (-10.2, -2.7, 0)); part 04 also measures it per double
local WHALE_LENGTH = 20 -- studs at scale 1 (the pet's fit)

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- no hook cue (the hook is in the kit rows); kept for the Debug entry points
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, calls = 0, dives = 0, doubles = 0, chains = 0,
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
	folder = Workspace:FindFirstChild("DeepcallFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DeepcallFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The whale performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the Head and Jaw (each call: the head rears and the jaw snaps open), the
-- finisher the tail chain (TailBase -> TailStock -> Fluke wave, the body pitching forward); E the TailBase power stroke
-- (the wave runs down the chain, the body surges, the jaw opens as the sharks breach); F the Body roll onto its side
-- with the tail sweeping a circle; R both pectorals (it rears, flippers raised wide, and slams them down); Q the dive
-- (head down, fluke up) through the wind-up, then a nose-high breach with the jaw open and a settle at the landing.
-- Offsets are studs at the 20-stud fit (BodyPlanProfiles S27 scale note). The profile's interim cast poses keyed by the
-- same row ids may multiply under these (G13): Studio checks rest -> cast -> rest.
local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.3, E + 0.4) -- everything eases back to rest over the tail's end
	-- A travelling wave down the tail chain: phase lag per joint (TailBase leads).
	local function wave(amp, speed, from, lag)
		local s = math.sin((t - from) * speed)
		local s2 = math.sin((t - from) * speed - lag)
		local s3 = math.sin((t - from) * speed - lag * 2)
		return pitch(amp * 0.4 * s), pitch(amp * 0.7 * s2), pitch(amp * s3)
	end
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.05))
		local call = ramp(t, R - 0.03, C + 0.04) * (1 - ramp(t, C + 0.2, C + 0.5)) * settle
		if beat == 1 then
			-- the swordfish call: head rears, jaw snaps open, a heave up and a flick of the right flipper
			out.Body = CFrame.new(0, 0.5 * load - 0.4 * call, 0) * pitch(4 * load - 3 * call)
			out.Head = pitch(10 * load - 8 * call)
			out.Jaw = pitch(-6 * load - 18 * call)
			out.FinR = ang(0, 8 * call, -14 * call)
			out.Fluke = pitch(-10 * load + 14 * call)
		elseif beat == 2 then
			-- the claw call: a sideways bite (head yaw) and a left flipper sweep
			out.Body = CFrame.new(0, 0.4 * load, 0) * ang(0, -6 * load + 8 * call, 0)
			out.Head = ang(8 * load - 6 * call, -10 * load + 14 * call, 0)
			out.Jaw = pitch(-4 * load - 22 * call)
			out.FinL = ang(0, -10 * call, 16 * call)
			out.Stock = pitch(-8 * load + 10 * call)
		else
			-- the finisher: the tail chain coils up, then the fluke wave slaps down (the fluke itself rises ahead)
			local slap = ramp(t, R - 0.05, C + 0.02) * (1 - ramp(t, C + 0.35, C + 0.8)) * settle
			out.Body = CFrame.new(0, 0.7 * load - 0.9 * slap, -0.6 * slap) * pitch(-6 * load + 8 * slap)
			out.Head = pitch(-8 * load + 6 * slap)
			out.Tail = pitch(-6 * load + 10 * slap)
			out.Stock = pitch(-14 * load + 20 * slap)
			out.Fluke = pitch(-24 * load + 32 * slap)
			out.FinL, out.FinR = ang(0, 6 * load, -10 * load), ang(0, -6 * load, 10 * load)
		end
	elseif slot == "E" then
		-- the power stroke: coil (tail lifts), one stroke drives the body down the lane, jaw open as the sharks breach
		local coil = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.1))
		local stroke = ramp(t, R - 0.08, R + 0.12) * (1 - ramp(t, C + 0.5, C + 1.1)) * settle
		local tb, ts, fl = wave(18 * stroke, 9, R, 0.9)
		out.Body = CFrame.new(0, 0.3 * coil, 1.0 * coil - 2.4 * stroke) * pitch(3 * coil - 4 * stroke)
		out.Head = pitch(-6 * coil + 8 * stroke)
		out.Jaw = pitch(-14 * stroke)
		out.Tail = pitch(-8 * coil) * tb
		out.Stock = pitch(-14 * coil) * ts
		out.Fluke = pitch(-20 * coil) * fl
		out.FinL, out.FinR = ang(0, 24 * coil, -8 * coil), ang(0, -24 * coil, 8 * coil)
	elseif slot == "F" then
		-- rolls onto its side and sweeps the tail round in a circle over the spinning water
		local roll = ramp(t, W, R) * settle
		local sweep = ramp(t, R - 0.1, R + 0.1) * (1 - ramp(t, C + 0.9, C + 1.3)) * settle
		local ph = (t - R) * 7
		out.Body = CFrame.new(0, -0.4 * roll, 0) * ang(0, 10 * math.sin(ph) * sweep, -24 * roll)
		out.Head = ang(0, -12 * roll + 10 * math.sin(ph + 0.6) * sweep, 0)
		out.Tail = ang(0, 14 * math.sin(ph - 0.6) * sweep, 0)
		out.Stock = ang(0, 20 * math.sin(ph - 1.2) * sweep, 0)
		out.Fluke = ang(0, 22 * math.sin(ph - 1.8) * sweep, 0)
		out.FinL, out.FinR = ang(0, 0, 12 * roll), ang(0, 0, -20 * roll)
		local pop = ramp(t, C + 0.65, C + 0.72) * (1 - ramp(t, C + 0.9, C + 1.2))
		out.Jaw = pitch(-14 * pop)
	elseif slot == "R" then
		-- rears with both flippers raised wide, slams them down as the ring bursts, rises again as it sinks back
		local rear = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.06))
		local slam = ramp(t, R - 0.05, R + 0.06) * (1 - ramp(t, C + 0.4, C + 0.7)) * settle
		local sink = ramp(t, C + 0.7, C + 0.8) * (1 - ramp(t, C + 1.0, C + 1.4))
		out.Body = CFrame.new(0, 1.6 * rear - 0.9 * slam + 0.4 * sink, 0.4 * rear) * pitch(12 * rear - 6 * slam)
		out.Head = pitch(16 * rear - 8 * slam)
		out.Jaw = pitch(-10 * rear - 6 * sink)
		out.FinL = ang(0, -10 * rear + 4 * slam, -26 * rear + 16 * slam)
		out.FinR = ang(0, 10 * rear - 4 * slam, 26 * rear - 16 * slam)
		out.Stock = pitch(8 * rear - 6 * slam)
		out.Fluke = pitch(10 * rear - 10 * slam + 8 * sink)
	elseif slot == "Q" then
		-- dive (head down, fluke up) through the wind-up; breach nose-high, jaw open at the release; settle at the landing
		local dive = ramp(t, W, R - 0.4) * (1 - ramp(t, R - 0.3, R + 0.05))
		local breach = ramp(t, R - 0.3, R + 0.1) * (1 - ramp(t, C + 1.05, C + 1.5)) * settle
		local land = ramp(t, C + 1.05, C + 1.2) * (1 - ramp(t, C + 1.4, C + 2.2))
		local tb, ts, fl = wave(10 * breach, 6, R, 0.8)
		out.Body = CFrame.new(0, -1.4 * dive + 3.8 * breach - 1.0 * land, 0.5 * dive - 1.4 * breach) * pitch(-14 * dive + 22 * breach - 10 * land)
		out.Head = pitch(-18 * dive + 14 * breach)
		out.Jaw = pitch(-16 * breach * (1 - ramp(t, C + 0.6, C + 1.0)) - 6 * land)
		out.Tail = pitch(-14 * dive + 12 * breach) * tb
		out.Stock = pitch(-24 * dive + 18 * breach) * ts
		out.Fluke = pitch(-30 * dive + 24 * breach + 12 * land) * fl
		out.FinL = ang(0, 20 * dive - 10 * breach, -6 * dive - 20 * breach)
		out.FinR = ang(0, -20 * dive + 10 * breach, 6 * dive + 20 * breach)
	end
	-- G13 (Studio 10 Dec): the profile's interim cast poses (BodyPlanProfiles S27 `casts`, keyed by the same row ids)
	-- still drive under this performance and carry the same deltas, so the two multiply (the whale curled vertical in
	-- front of the camera). Decisions: halve ours, never the profile. Their X is pitch in the bone basis, so ours is too.
	for k, v in out do
		local axis, angle = v:ToAxisAngle()
		out[k] = if math.abs(angle) < 1e-5 or axis.Magnitude < 0.5 then CFrame.new(v.Position * 0.5) else CFrame.new(v.Position * 0.5) * CFrame.fromAxisAngle(axis.Unit, angle * 0.5)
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

-- ══════════════════════════════════════════════════════════════════════════════════════════════════
-- Deepcall's constructs (replaces S20's gazelle form system): soft field, call line, kit-mesh helpers, bending
-- SerpentSegment chains, arc paths, the sea creatures and the whale double. Every piece is a pool mesh under the cast
-- (law 11 and the End release already cover cast.handles) or the caster's own rig double (faded here, destroyed at End).
-- ══════════════════════════════════════════════════════════════════════════════════════════════════

-- Species Niagara at screen scale: the t01 bakes fill only part of their cell (BreachSpray about 0.3 of the width, the
-- crown about 0.9), so a call's spray size is scaled per system here (Studio 10 Dec, round 12: sprays read as specks).
local NIAGARA_K = { BreachSpray = 2.5, BreachWake = 2, CrashCrown = 1.5, SeaSwell = 1, WhirlSpray = 1.5 }
local function sb(cast, name, opts, fallback)
	opts.size = (opts.size or 10) * (NIAGARA_K[name] or 1)
	return speciesBurst(cast, name, opts, fallback)
end

-- The cast's soft field (water mist, foam and spray mass on the shared helper), or nil when the helper is missing.
-- Call it before the move adds any element: elements run last-added first, so the flush added here runs after every
-- layer (the cloud S20 pattern).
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
					warn("[S27] soft: " .. tostring(err))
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

-- A soft lobe token (nil without the helper) and its placement; colour fixed per token (one emitter per colour).
local function lobe(soft, colour, style, group)
	if not soft then
		return nil
	end
	local ok, tok = pcall(Soft.Lobe, soft, colour, false, nil, style, group)
	return if ok then tok else nil
end
local function putLobe(tok, pos, r, alpha)
	if tok and alpha > 0.01 then
		Soft.Place(tok, pos, r, alpha)
	end
end

-- The call: a gold line from the cast socket (pet CastOrigin or the avatar's hand) to the breach point, shown over
-- [from, to]; a gold Starburst at the socket at `from`. One line set per cast.
local function callLine(cast, target, from, to, width)
	at(cast, from, function()
		local src = socketOf(cast)
		if src then
			burst(cast, "Energy", "Starburst", { at = src, size = 6, color = { emissive = ART.gold } })
		end
	end)
	if not (Line and Line.Ready and Line.Ready()) then
		return
	end
	if cast.line == nil then
		local ok, set = pcall(Line.New, {
			castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, floorY = cast.floorY,
			colour = { emissive = ART.gold, core = ART.core, dark = ART.deep },
			warning = function(pos)
				return law11Factor(pos, cast.floorY)
			end,
			onError = function(err)
				warn("[S27] line: " .. tostring(err))
			end,
		})
		cast.line = if ok then set else false
	end
	if not cast.line then
		return
	end
	local ok, bolt = pcall(Line.Bolt, cast.line, { width = (width or 1) * 3.2, body = (width or 1) * 1.1, forks = 0 })
	if not ok or not bolt then
		return
	end
	element(cast, function(t)
		local a = ramp(t, from, from + 0.06) * (1 - ramp(t, to - 0.08, to))
		local src = a > 0.01 and socketOf(cast)
		if not src then
			Line.Hide(bolt)
			return t < to
		end
		local dst = if typeof(target) == "function" then target(t) else target
		Line.Pose(bolt, src, dst, { alpha = a, width = (width or 1) * 3.2, body = (width or 1) * 1.1, amp = 0.5, grow = smooth(lin(t, from, from + 0.1)), bow = 0.15, t = t })
		return t < to
	end)
end

-- ── Kit-mesh helpers ────────────────────────────────────────────────────────────────────────────────
-- A pooled kit mesh: brick kinds take SmoothPlastic, energy kinds Neon; `outline` asks the pool's dark shell.
local function kit(cast, name, color, material, outline, size)
	return acquire(cast, name, {
		material = material or Enum.Material.SmoothPlastic, color = color, transparency = 0,
		outline = outline ~= false, outlineColor = ART.dark, size = size or Vector3.one,
	})
end

-- Park a pooled handle (part 05's `hide` is declared after this part).
local function stow(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function put(h, cf, size, alpha)
	if not h or h.released then
		return
	end
	if not cf or (alpha or 1) <= 0.01 then
		h:PivotTo(PARK)
		return
	end
	if size then
		h:SetSize(size)
	end
	h:PivotTo(cf)
	h:SetTransparency(1 - (alpha or 1))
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

-- ── Bending chains (SerpentSegment + SerpentSegmentTrim; F4c: pivot at the front joint, body +Z to the back anchor) ──
local SEG_NATIVE = Vector3.new(0.73278, 1, 0.7954)
local SEG_REACH = (0.3977 + 0.33878) / 0.7954 -- back-anchor distance per stud of Size.Z
local TRIM_NATIVE = Vector3.new(0.47482, 0.06475, 1)
local TRIM_K = 0.68248

-- VfxMeshPool's budget counts every outline shell as a part (Full 120, Reduced 50): `outline` false keeps a long chain
-- inside it (Studio 10 Dec: the Q's eight outlined arms alone asked for 144).
local function newChain(cast, n, color, trimColor, outline)
	local ch = { segs = {}, trims = {} }
	for i = 1, n do
		ch.segs[i] = kit(cast, "SerpentSegment", color, Enum.Material.SmoothPlastic, outline ~= false, SEG_NATIVE)
		if trimColor then
			ch.trims[i] = kit(cast, "SerpentSegmentTrim", trimColor, Enum.Material.Neon, false, TRIM_NATIVE)
		end
	end
	stats.chains += 1
	return ch
end

local function hideChain(ch)
	if not ch then
		return
	end
	for i, h in ch.segs do
		stow(h)
		stow(ch.trims[i])
	end
end

-- points[1 .. n+1] from the front joint to the back; width(i) or a number = studs across; up(i) or a Vector3 = the
-- dorsal side (the trim's belly plates face away from it).
local function poseChain(ch, points, width, up, alpha)
	if not ch then
		return
	end
	for i, h in ch.segs do
		local a, b = points[i], points[i + 1]
		local trim = ch.trims[i]
		if not a or not b or alpha <= 0.01 or (b - a).Magnitude < 0.05 then
			stow(h)
			stow(trim)
		else
			local d = b - a
			local L = d.Magnitude
			local back = d / L
			local u = if typeof(up) == "function" then up(i) else (up or UP)
			if math.abs(u:Dot(back)) > 0.98 then
				u = if math.abs(back.Y) < 0.9 then UP else Vector3.xAxis
			end
			local cf = CFrame.lookAt(a, a - back, u) -- -Z toward the front, so the body runs +Z to the next point
			local w = if type(width) == "function" then width(i) else width
			local size = Vector3.new(w, w * 1.15, L / SEG_REACH)
			put(h, cf, size, alpha)
			if trim then
				put(trim, cf, Vector3.new(TRIM_NATIVE.X * TRIM_K * size.X / SEG_NATIVE.X * (ch.trimX or 1), TRIM_NATIVE.Y * TRIM_K * size.Y, TRIM_NATIVE.Z * TRIM_K * size.Z / SEG_NATIVE.Z), alpha)
			end
		end
	end
end

-- n+1 points behind the head along a path(u) (u in 0..1), spaced segLen apart by arc length (searching back in u).
local function trailPoints(path, u, n, segLen)
	local pts = { path(u) }
	local cu = u
	for i = 1, n do
		local prev = pts[i]
		local p = prev
		for _ = 1, 40 do
			cu -= 0.006
			p = path(cu)
			if (p - prev).Magnitude >= segLen then
				break
			end
		end
		pts[i + 1] = p
	end
	return pts
end

-- A breach arc from `from` to `to` (both under the floor by `sink`), apex `h` above the floor.
-- `flat` (optional, e.g. 3) flattens the top: height (1 - |2u - 1|^flat), so a leap wider than it is tall still reads as
-- an arc (a steep parabola read as a vertical post at the gate camera, 10 Dec).
local function arcPath(from, to, floorY, h, sink, flat)
	local a = Vector3.new(from.X, floorY - (sink or 3), from.Z)
	local b = Vector3.new(to.X, floorY - (sink or 3), to.Z)
	return function(u)
		local k = if flat then 1 - math.abs(2 * u - 1) ^ flat else 4 * u * (1 - u)
		return a:Lerp(b, u) + UP * ((h + (sink or 3)) * k)
	end
end

-- A rising, curling limb: n+1 points from `base` up, bending toward -outward by `curl` (0 straight, 1 slammed down).
local function curlPoints(base, outward, H, n, curl, sway, t, seed)
	local pts = { base }
	local p = base
	local L = H / n
	for i = 1, n do
		local s = (i - 0.5) / n
		local phi = rad(curl * 165 * s ^ 1.35 + (sway or 0) * 9 * math.sin(t * 2.2 + i * 0.8 + (seed or 0)))
		p += (UP * math.cos(phi) - outward * math.sin(phi)) * L
		pts[i + 1] = p
	end
	return pts
end

-- ── The sea creatures ───────────────────────────────────────────────────────────────────────────────
-- Fish bodies are two OrbUV ellipsoids along the path (Neon: the calls are spectral), bending at the middle point, with
-- the pool's dark outline shell as the edge. Studio 10 Dec: SerpentSegment chains (scale bands and spikes) read as a
-- centipede, not a shark, at the gate camera, so they stay on the kraken's tentacles only.
local function newFishBody(cast, color, lean)
	return {
		front = kit(cast, "OrbUV", color, Enum.Material.Neon, true),
		rear = kit(cast, "OrbUV", color, Enum.Material.Neon, not lean),
	}
end

local function hideFishBody(b)
	stow(b.front)
	stow(b.rear)
end

-- pts[1] nose, pts[2] middle, pts[3] tail root; w the body's width across.
local function poseFishBody(b, pts, w, alpha)
	local p1, p2, p3 = pts[1], pts[2], pts[3]
	local l1, l2 = (p1 - p2).Magnitude, (p2 - p3).Magnitude
	if l1 < 0.05 or l2 < 0.05 then
		hideFishBody(b)
		return
	end
	local c1 = p1:Lerp(p2, 0.55)
	put(b.front, CFrame.lookAt(c1, p1, UP), Vector3.new(w, w * 1.08, l1 * 1.5), alpha)
	local c2 = p2:Lerp(p3, 0.5)
	put(b.rear, CFrame.lookAt(c2, p2, UP), Vector3.new(w * 0.62, w * 0.72, l2 * 1.25), alpha)
end

-- A spectral shark 14 long: a sea-blue Neon body with a dark outline, foam-white Neon JawArc jaws open at the nose, a
-- deep-navy Petal dorsal, two pectorals and a forked Petal tail. pose(sh, path, u, alpha, jaw) puts its nose at path(u).
local function newShark(cast, len)
	local reduced = qualityOf(cast) == "Reduced"
	return {
		len = len, w = len * 0.26,
		-- Reduced: 6 parts a shark (pool budget 50 for six sharks and the strip)
		body = newFishBody(cast, ART.saturated, reduced),
		upper = kit(cast, "JawArc", ART.core, Enum.Material.Neon, not reduced),
		lower = not reduced and kit(cast, "JawArc", ART.core, Enum.Material.Neon, true) or nil,
		dorsal = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, not reduced),
		finL = not reduced and kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true) or nil,
		finR = not reduced and kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true) or nil,
		tailA = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, not reduced),
		tailB = not reduced and kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true) or nil,
	}
end

local function hideShark(sh)
	hideFishBody(sh.body)
	stow(sh.upper)
	stow(sh.lower)
	stow(sh.dorsal)
	stow(sh.finL)
	stow(sh.finR)
	stow(sh.tailA)
	stow(sh.tailB)
end

local function poseShark(sh, path, u, alpha, jaw)
	if alpha <= 0.01 then
		hideShark(sh)
		return
	end
	local body = sh.len * 0.8 -- the tail fin carries the last fifth
	local pts = trailPoints(path, u, 2, body / 2)
	local w = sh.w
	poseFishBody(sh.body, pts, w, alpha)
	local head = pts[1]
	local fwd = (pts[1] - pts[2]).Unit
	local hcf = CFrame.lookAt(head, head + fwd, UP)
	local jw = w * 0.95
	local open = rad(10 + 26 * (jaw or 0))
	put(sh.upper, hcf * CFrame.new(0, w * 0.1, w * 0.35) * CFrame.Angles(open * 0.6, 0, 0), Vector3.new(jw, jw * 0.39, jw * 0.76), alpha)
	put(sh.lower, hcf * CFrame.new(0, -w * 0.12, w * 0.35) * CFrame.Angles(0, 0, math.pi) * CFrame.Angles(open * 0.6, 0, 0), Vector3.new(jw * 0.9, jw * 0.35, jw * 0.7), alpha)
	local mcf = CFrame.lookAt(pts[2], pts[2] + (pts[1] - pts[2]).Unit, UP)
	put(sh.dorsal, mcf * CFrame.new(0, w * 0.42, w * 0.2) * CFrame.Angles(rad(-38), 0, 0), Vector3.new(w * 0.6, w * 1.15, w * 0.3), alpha)
	put(sh.finL, mcf * CFrame.new(-w * 0.4, -w * 0.25, -w * 0.5) * CFrame.Angles(rad(-55), 0, rad(70)), Vector3.new(w * 0.45, w * 0.9, w * 0.22), alpha)
	put(sh.finR, mcf * CFrame.new(w * 0.4, -w * 0.25, -w * 0.5) * CFrame.Angles(rad(-55), 0, rad(-70)), Vector3.new(w * 0.45, w * 0.9, w * 0.22), alpha)
	local tail = pts[3]
	local tcf = CFrame.lookAt(tail, tail + (pts[2] - pts[3]).Unit, UP)
	put(sh.tailA, tcf * CFrame.Angles(rad(-138), 0, 0), Vector3.new(w * 0.5, w * 1.25, w * 0.26), alpha)
	put(sh.tailB, tcf * CFrame.Angles(rad(148), 0, 0), Vector3.new(w * 0.42, w * 0.8, w * 0.24), alpha)
end

-- The swordfish 11 long: a sea-blue Neon body with a dark outline, a gold-white Neon Lance bill (the bright leading
-- edge), a gold Petal sail and a Petal tail fork.
local function newSwordfish(cast)
	return {
		len = 7.5, w = 2.4,
		body = newFishBody(cast, ART.saturated),
		bill = kit(cast, "Lance", ART.gold, Enum.Material.Neon, true),
		sail = kit(cast, "Petal", ART.complement, Enum.Material.SmoothPlastic, true),
		tailA = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true),
		tailB = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true),
	}
end

local function poseSwordfish(f, path, u, alpha)
	if alpha <= 0.01 then
		hideFishBody(f.body)
		stow(f.bill)
		stow(f.sail)
		stow(f.tailA)
		stow(f.tailB)
		return
	end
	local pts = trailPoints(path, u, 2, f.len / 2)
	poseFishBody(f.body, pts, f.w, alpha)
	local head = pts[1]
	local fwd = (pts[1] - pts[2]).Unit
	local hcf = CFrame.lookAt(head, head + fwd, UP)
	put(f.bill, hcf * CFrame.new(0, 0, -0.2) * CFrame.Angles(rad(-90), 0, 0), Vector3.new(0.6, 5.5, 0.4), alpha)
	local mcf = CFrame.lookAt(pts[2], pts[2] + fwd, UP)
	put(f.sail, mcf * CFrame.new(0, f.w * 0.4, -0.8) * CFrame.Angles(rad(-25), 0, 0), Vector3.new(2.6, 4.4, 0.7), alpha)
	local tail = pts[3]
	local tcf = CFrame.lookAt(tail, tail + (pts[2] - tail).Unit, UP)
	put(f.tailA, tcf * CFrame.Angles(rad(-135), 0, 0), Vector3.new(1.2, 3.4, 0.5), alpha)
	put(f.tailB, tcf * CFrame.Angles(rad(135), 0, 0), Vector3.new(1.2, 3.4, 0.5), alpha)
end

-- The whale: the caster's own Deepcall body as a rig double (mesh rig, so not a plain primitive); without a companion,
-- a deep-navy chain with gold trim and Petal flukes. place(w, centreCF, scale, alpha): centreCF is the body's middle,
-- -Z the nose.
local function newWhale(cast)
	local w = {}
	local model = companion(cast.userId, KIT_ID)
	if Rig and model then
		local ok, d = pcall(Rig.FromCompanion, model, { name = "S27WhaleDouble", parent = getFolder() })
		if ok and d then
			w.d = d
			stats.doubles += 1
			cast.doubles = cast.doubles or {}
			table.insert(cast.doubles, d)
			pcall(Rig.Place, d, PARK, 1)
			-- The rig frame (S41 lesson): measure the nose in the double's pivot space from its bones (Head minus the
			-- fluke) and turn the double so the nose runs along the frame's -Z. Falls back to WHALE_AXES.
			local headB, tailB, names = nil, nil, {}
			for _, e in d.bones do
				table.insert(names, e.bone.Name)
				if e.bone.Name == "Head" then
					headB = e.bone
				elseif e.bone.Name == "Fluke" or (e.bone.Name == "TailStock" and not tailB) then
					tailB = e.bone
				end
			end
			w.axes = WHALE_AXES
			if headB and tailB then
				local piv = d.model:GetPivot()
				local n = piv:VectorToObjectSpace(headB.TransformedWorldCFrame.Position - tailB.TransformedWorldCFrame.Position)
				local flat = Vector3.new(n.X, 0, n.Z)
				if flat.Magnitude > 0.1 then
					w.axes = CFrame.lookAlong(Vector3.zero, flat.Unit):Inverse()
				end
				local f = getFolder()
				if f and not f:GetAttribute("S27WhaleNose") then
					f:SetAttribute("S27WhaleNose", n)
					f:SetAttribute("S27WhaleSize", Vector3.new(d.across, d.height, d.baseScale))
					f:SetAttribute("S27Bones", table.concat(names, ","))
				end
			end
		end
	end
	if not w.d then
		w.chain = newChain(cast, 5, ART.deep, ART.complement)
		w.flukeL = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true)
		w.flukeR = kit(cast, "Petal", ART.deep, Enum.Material.SmoothPlastic, true)
	end
	return w
end

local function placeWhale(cast, w, cf, scale, alpha)
	if w.d then
		local d = w.d
		if alpha <= 0.01 then
			d.model:PivotTo(PARK)
			return
		end
		local frame = cf * (w.axes or WHALE_AXES) * CFrame.new(0, -d.height * scale * 0.5, 0)
		pcall(Rig.Place, d, frame, scale)
		-- law 11: the whole double fades by its lowest point's warning factor
		local low = cf.Position - UP * (math.abs(cf.LookVector.Y) * WHALE_LENGTH * scale * 0.5 + d.height * scale * 0.5)
		local f = law11Factor(low, cast.floorY)
		pcall(Rig.SetAlpha, d, 1 - alpha * f)
		return
	end
	-- fallback chain: nose at +front
	local L = WHALE_LENGTH * scale
	local pts = {}
	for i = 0, 5 do
		pts[i + 1] = (cf * CFrame.new(0, 0, -L * 0.5 + L * i / 5)).Position
	end
	poseChain(w.chain, pts, function(i)
		return L * 0.22 * (1 - 0.13 * (i - 1))
	end, cf.UpVector, alpha)
	local tail = cf * CFrame.new(0, 0, L * 0.5)
	put(w.flukeL, tail * CFrame.Angles(0, 0, rad(-70)) * CFrame.Angles(rad(-90), 0, 0), Vector3.new(L * 0.14, L * 0.2, L * 0.05), alpha)
	put(w.flukeR, tail * CFrame.Angles(0, 0, rad(70)) * CFrame.Angles(rad(-90), 0, 0), Vector3.new(L * 0.14, L * 0.2, L * 0.05), alpha)
end

-- ── Floor water and splashes ───────────────────────────────────────────────────────────────────────
-- A patch of dark water where a call breaks the floor: an ink-navy RimDisc 0.3 thick and a deep-navy ripple ring
-- (floor art in palette darks). draw(t) by the caller's show(t) 0..1 and its radius.
local function waterPatch(cast)
	return {
		disc = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false),
		ripple = kit(cast, "DiscRipple", ART.deep, Enum.Material.Neon, false),
	}
end

local function drawPatch(cast, wp, pos, radius, show, t)
	local p = Vector3.new(pos.X, cast.floorY, pos.Z)
	if show <= 0.01 then
		stow(wp.disc)
		stow(wp.ripple)
		return
	end
	put(wp.disc, CFrame.new(p + UP * 0.08), Vector3.new(radius * 2, 0.3, radius * 2), 0.92 * show)
	local rr = radius * (1.1 + 0.25 * ((t * 1.6) % 1))
	put(wp.ripple, CFrame.new(p + UP * 0.2) * CFrame.Angles(0, t * 0.8, 0), Vector3.new(rr * 2, 0.2, rr * 2), 0.55 * show * (1 - (t * 1.6) % 1 * 0.6))
end

-- The two contacts of every call. breach: water thrown up where the creature leaves the floor; dive: the crash where
-- it goes back in. Species bakes (hero = true so the gate counts the volume), shared fallbacks until they are live.
local function breachFx(cast, pos, size, dir)
	stats.calls += 1
	local p = Vector3.new(pos.X, cast.floorY, pos.Z)
	if dir then
		sb(cast, "BreachWake", { at = p + UP * (size * 0.25), size = size * 1.6, direction = dir, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end
	sb(cast, "BreachSpray", { at = p, size = size * 1.8, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
	burst(cast, "Impact", "ShockRingGround", { at = p, size = size * 1.4, color = { emissive = ART.complement, dark = ART.deep } })
end

local function diveFx(cast, pos, size)
	stats.dives += 1
	local p = Vector3.new(pos.X, cast.floorY, pos.Z)
	sb(cast, "BreachSpray", { at = p, size = size * 1.6, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
	burst(cast, "Impact", "ImpactFlash", { at = p + UP * (size * 0.3), size = size * 0.8, color = { emissive = ART.core } })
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

-- A white-hot foam flash at a contact (the brightest 5% on the hero's contact).
local function foamFlash(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.4, color = { emissive = ART.core } })
end

-- The big crash of water (M1 finisher slap, F collapse, Q tentacle tips, the whale's landing).
local function crashFx(cast, pos, size, emissive)
	local p = Vector3.new(pos.X, cast.floorY, pos.Z)
	sb(cast, "CrashCrown", { at = p, size = size, hero = true, color = { emissive = emissive or ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
end

-- A looping sea swell on the floor water (F, R, E strip, Q sea).
local function swell(cast, pos, size, from, to)
	at(cast, from, function()
		sb(cast, "SeaSwell", { at = Vector3.new(pos.X, cast.floorY, pos.Z), size = size, loopFor = math.max(0.3, to - clockOf(cast)),
			color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
end

local function partAt(parts, i, fallbackAt)
	return parts[i] or { at = fallbackAt, endsAt = fallbackAt }
end

local function originOf(cast, p, fallback)
	local o = (p and p.footprint and p.footprint.origin) or fallback
	return Vector3.new(o.X, cast.floorY, o.Z)
end

local M = {}

-- ── M1 Tide call: three calls, each hitting at the breach and again at the dive-back ───────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	if beat == 1 then
		-- The swordfish: breaches at 12 ahead and spears down the lane on an arc (body top ~10), yawed 15 deg so the arc
		-- reads side-on; at part B it turns down and plunges back in at about 34.
		local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.45)
		-- inside the L-S lane (half-width 7.2 at M1): breach 3 left, yaw 18, span 22, patches r 3 (r17 drawn art 0.8)
		local fdir = turnFlat(dir, 18)
		local S = o + dir * 12 - right(dir) * 3
		local T = S + fdir * 22
		local path = arcPath(S, T, cast.floorY, 9, 3)
		local fish = newSwordfish(cast)
		local wpA, wpB = waterPatch(cast), waterPatch(cast)
		element(cast, function(t)
			local u
			if t < pA.at - 0.1 then
				u = nil
			elseif t < pA.at + 0.12 then
				u = 0.62 * smooth(lin(t, pA.at - 0.1, pA.at + 0.12))
			elseif t < pB.at - 0.06 then
				u = 0.62 + 0.14 * lin(t, pA.at + 0.12, pB.at - 0.06)
			else
				u = 0.76 + 0.5 * lin(t, pB.at - 0.06, pB.at + 0.1)
			end
			local alpha = if u then 1 - lin(t, pB.at + 0.08, pB.at + 0.16) else 0
			poseSwordfish(fish, path, u or 0, alpha)
			local show = ramp(t, W, R) * (1 - ramp(t, E - 0.25, E))
			drawPatch(cast, wpA, S, 3, show, t)
			drawPatch(cast, wpB, T, 3, ramp(t, pA.at, pA.at + 0.2) * (1 - ramp(t, E - 0.25, E)), t)
			return t < E
		end)
		callLine(cast, S + UP * 1.5, W + 0.04, pA.at + 0.05, 0.8)
		at(cast, pA.at - 0.08, function()
			breachFx(cast, S, 8, fdir)
		end)
		at(cast, pA.at + 0.02, function()
			foamFlash(cast, path(0.45) + fdir * 1.5, 5)
		end)
		at(cast, pB.at, function()
			diveFx(cast, T, 9)
		end)
	elseif beat == 2 then
		-- The crab claw: bursts up open at 15 ahead, snaps shut at part A (crunch flash between the fingers), drags back
		-- down into the floor at part B. The claw's plane faces the camera so the pincer outline reads.
		local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.5)
		local P = originOf(cast, pA, o + dir * 15)
		local palm = kit(cast, "BoulderRound", ART.oxblood, Enum.Material.SmoothPlastic, true)
		local fingA = kit(cast, "ClawHook", ART.coral, Enum.Material.Neon, true)
		local fingB = kit(cast, "ClawHook", ART.coral, Enum.Material.Neon, true)
		local wp = waterPatch(cast)
		local FH = 9.5 -- finger height; palm 6 + fingers from 4 -> the claw stands ~12.5
		element(cast, function(t)
			local rise = outBack(lin(t, R - 0.12, pA.at - 0.04))
			local drag = smooth(lin(t, pB.at - 0.1, pB.at + 0.06))
			local y = -15 * (1 - rise) - 15 * drag
			local alive = t >= R - 0.12 and t < pB.at + 0.1
			local base = look(P, dir) * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, rad(6 * math.sin(t * 9) * (1 - drag)))
			local open = rad(34) * (1 - smooth(lin(t, pA.at - 0.06, pA.at))) + rad(10) * drag
			local a = if alive then 1 else 0
			put(palm, base, Vector3.new(7, 6, 6.5), a)
			put(fingA, base * CFrame.new(-1.7, 4.2, 0) * CFrame.Angles(0, 0, open), Vector3.new(0.85911 * FH, FH, 0.1667 * FH * 1.4), a)
			put(fingB, base * CFrame.new(1.7, 4.2, 0) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0, 0, open), Vector3.new(0.85911 * FH * 0.9, FH * 0.92, 0.1667 * FH * 1.4), a)
			drawPatch(cast, wp, P, 6, ramp(t, W, R) * (1 - ramp(t, E - 0.25, E)), t)
			return t < E
		end)
		callLine(cast, P + UP * 3, W + 0.04, pA.at, 0.9)
		at(cast, R - 0.1, function()
			breachFx(cast, P, 10, nil)
		end)
		at(cast, pA.at, function()
			foamFlash(cast, P + UP * 10.5 + dir * -0.5, 7)
			burst(cast, "Energy", "Starburst", { at = P + UP * 10.5, size = 10, color = { emissive = ART.gold } })
		end)
		at(cast, pB.at, function()
			diveFx(cast, P, 11)
		end)
	else
		-- The finisher: the whale's fluke (its own body as a double, x1.4) rises 15 tall at 14 ahead with water sheeting
		-- off it, slaps across the fan 30 deg left of the aim (side-on) at part A, lifts once more and slides straight
		-- down (the fluke-up dive) at part B.
		local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.55)
		local Fp = o + dir * 14
		local slapDir = turnFlat(dir, -30)
		local whale = newWhale(cast)
		local SCALE = 1.4
		local half = WHALE_LENGTH * SCALE * 0.5
		local wp, wpL = waterPatch(cast), waterPatch(cast)
		local sheets = {}
		for i = 1, (if reduced then 2 else 4) do
			sheets[i] = lobe(soft, if i % 2 == 0 then ART.deep else ART.foam, { name = "sheet", fill = 7, rise = 0.02, life = 0.9 })
		end
		local tipAt = Fp + slapDir * 13
		element(cast, function(t)
			local rise = smooth(lin(t, W + 0.02, R - 0.02))
			local theta = 12 + 66 * smooth(lin(t, R - 0.02, pA.at)) * (1 - smooth(lin(t, pA.at + 0.2, pB.at - 0.12))) - 7 * smooth(lin(t, pB.at - 0.12, pB.at - 0.04))
			local slide = smooth(lin(t, pB.at - 0.06, pB.at + 0.12))
			local th = rad(theta)
			local tailDir = UP * math.cos(th) + slapDir * math.sin(th)
			-- exposed length of the tail out of the water: grows on the rise, shrinks on the slide
			local expose = 15 * rise * (1 - slide)
			local centre = Fp + tailDir * (expose - half)
			local alive = rise > 0.01 and t < pB.at + 0.14
			placeWhale(cast, whale, CFrame.lookAt(centre, centre - tailDir, -dir), SCALE, if alive then 1 else 0) -- dorsal (navy, gold rim) to the camera
			for i, tok in sheets do
				local s = (i - 0.5) / #sheets
				putLobe(tok, Fp + tailDir * (expose * s), 2.2 + 0.8 * s, if alive then 0.85 * (1 - ramp(t, pA.at - 0.05, pA.at + 0.05) * 0.7) else 0)
			end
			drawPatch(cast, wp, Fp, 7, ramp(t, W, W + 0.15) * (1 - ramp(t, E - 0.3, E)), t)
			drawPatch(cast, wpL, tipAt, 6, ramp(t, pA.at - 0.02, pA.at + 0.1) * (1 - ramp(t, E - 0.3, E)), t)
			return t < E
		end)
		callLine(cast, Fp + UP * 3, W + 0.04, R, 1.1)
		at(cast, W + 0.06, function()
			breachFx(cast, Fp, 12, nil)
		end)
		at(cast, pA.at, function()
			crashFx(cast, tipAt, 38)
			foamFlash(cast, tipAt + UP * 3, 11)
			burst(cast, "Impact", "ShockRingGround", { at = tipAt, size = 30, color = { emissive = ART.complement, dark = ART.deep } })
		end)
		at(cast, pB.at, function()
			diveFx(cast, Fp, 13)
		end)
	end
end

-- ── E Shark run: six spectral sharks breach along the lane in a line, arc 20 up and dive back in ───────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.6)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local lane = (pA.footprint and pA.footprint.length) or 95
	local sweep = math.max(0.1, (pA.endsAt or (pA.at + 0.7)) - pA.at)
	local sweepB = math.max(0.1, (pB.endsAt or (pB.at + 0.7)) - pB.at)
	local sharks = {}
	for i = 1, 6 do
		local x = 13 + 11 * (i - 1)
		local side = if i % 2 == 0 then 1 else -1
		local fdir = turnFlat(dir, side * 75)
		local S = o + dir * x - rgt * (side * 10.6)
		local T = S + fdir * 22
		local along = (T - o):Dot(dir)
		local tb = pA.at + sweep * x / lane - 0.04 -- the breach rides part A's front
		local td = pB.at + sweepB * along / lane -- the dive-back rides part B's front
		sharks[i] = { sh = newShark(cast, 16), path = arcPath(S, T, cast.floorY, 34, 4, 3), S = S, T = T, fdir = fdir, tb = tb, td = td }
	end
	-- the dark-water strip under the run (floor art, three long ovals)
	local strip = {}
	for i = 1, (if reduced then 2 else 3) do
		strip[i] = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false)
	end
	element(cast, function(t)
		for _, s in sharks do
			local u
			if t >= s.tb - 0.1 then
				-- out fast (apex in 0.3 s, so the held frame has the leaping line), glide over the flat top, dive with part B
				if t < s.tb + 0.08 then
					u = 0.5 * smooth(lin(t, s.tb - 0.12, s.tb + 0.08))
				elseif t < s.td - 0.15 then
					u = 0.5 + 0.25 * lin(t, s.tb + 0.08, s.td - 0.15)
				else
					u = 0.75 + 0.35 * lin(t, s.td - 0.15, s.td + 0.1)
				end
			end
			local jaw = if u then math.sin(math.pi * clamp(u, 0, 1)) else 0
			local alpha = if u and u < 1.1 then 1 - lin(u, 1.02, 1.1) else 0
			poseShark(s.sh, s.path, u or 0, alpha, jaw)
		end
		local show = ramp(t, W + 0.05, R) * (1 - ramp(t, E - 0.35, E))
		for i, h in ipairs(strip) do
			local mid = o + dir * (14 + (i - 0.5) * (80 / #strip))
			put(h, CFrame.lookAt(mid + UP * 0.08, mid + UP * 0.08 + dir), Vector3.new(22, 0.3, 80 / #strip + 6), 0.9 * show)
		end
		return t < E
	end)
	callLine(cast, sharks[1].S + UP * 2, W + 0.1, pA.at, 1.2)
	for i, s in sharks do
		at(cast, s.tb, function()
			if reduced and i % 2 == 0 then
				sb(cast, "BreachSpray", { at = s.S, size = 18, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
			else
				breachFx(cast, s.S, 10, s.fdir)
			end
		end)
		at(cast, s.td, function()
			diveFx(cast, s.T, 9)
		end)
	end
	at(cast, pA.at + sweep * 0.5, function()
		foamFlash(cast, sharks[3].path(0.5), 8)
	end)
	for i = 1, (if reduced then 1 else 3) do
		swell(cast, o + dir * (20 + (i - 0.5) * (70 / (if reduced then 1 else 3))), 34, R - 0.1, E - 0.3)
	end
end

-- ── F Whirlpool: the floor turns to dark water and spins; the vortex collapses into a geyser ───────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.7)
	local o = cast.casterFloor
	local Cc = originOf(cast, pA, o + dir * 24)
	local radius = (pA.footprint and pA.footprint.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local base = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false)
	local spiral = kit(cast, "SpiralDisc", ART.deep, Enum.Material.Neon, false)
	local ripple = kit(cast, "DiscRipple", ART.saturated, Enum.Material.Neon, false)
	local crests = {}
	local n = if reduced then 5 else 8
	for i = 1, n do
		crests[i] = {
			body = kit(cast, "WaveCurl", ART.saturated, Enum.Material.Neon, true),
			lip = kit(cast, "CrescentThin", ART.core, Enum.Material.Neon, false),
			back = not reduced and haze(cast, "WaveCurl", Vector3.new(12, 13, 6)) or nil,
			a0 = (i - 1) / n * math.pi * 2,
		}
	end
	local core = kit(cast, "PillarColumn", ART.deep, Enum.Material.Neon, true)
	local column = {}
	for i = 1, (if reduced then 3 else 6) do
		column[i] = lobe(soft, if i % 3 == 0 then ART.deep else ART.foam, { name = "geyser", fill = 7, rise = 0.12, life = 1.0 })
	end
	local spin = 0
	local last = nil
	local camSide = -dir
	element(cast, function(t)
		local show = ramp(t, W, R) * (1 - ramp(t, E - 0.35, E))
		local rate = 1.2 + 3.2 * ramp(t, R - 0.1, pB.at)
		spin += rate * math.clamp(t - (last or t), 0, 0.1)
		last = t
		put(base, CFrame.new(Cc + UP * 0.06), Vector3.new(radius * 2.05, 0.3, radius * 2.05), 0.94 * show)
		put(spiral, CFrame.new(Cc + UP * 0.22) * CFrame.Angles(0, -spin, 0), Vector3.new(radius * 1.85, 0.25, radius * 1.85), 0.75 * show)
		put(ripple, CFrame.new(Cc + UP * 0.3) * CFrame.Angles(0, spin * 0.5, 0), Vector3.new(radius * 1.2, 0.2, radius * 1.2), 0.5 * show)
		-- the ring of crests: rise at the wind-up, spin, fall inward at the collapse; the camera side and the caster's body
		-- are culled by a smooth fade on each crest's current angle
		local grow = outBack(lin(t, W + 0.08, R + 0.05))
		local fall = smooth(lin(t, pB.at - 0.12, pB.at + 0.12))
		local h = 12 * grow * (1 - fall)
		for _, c in crests do
			local a = c.a0 - spin
			local outDir = Vector3.new(math.cos(a), 0, math.sin(a))
			local pos = Cc + outDir * (radius * 0.86 * (1 - 0.35 * fall))
			local away = math.deg(math.acos(clamp(outDir:Dot(camSide), -1, 1))) -- 0 = the camera side
			local cull = ramp(away, 52, 72) * (if (pos - o).Magnitude < 12 then 0 else 1)
			local alpha = show * cull * (if h > 0.3 then 1 else 0)
			local tangent = UP:Cross(outDir)
			local cf = CFrame.lookAt(pos, pos - outDir) * CFrame.Angles(rad(-14 - 30 * fall), 0, 0) -- curling inward
			put(c.body, cf, Vector3.new(10, math.max(0.3, h), 5), alpha)
			put(c.back, cf * CFrame.new(0, 0, 1.2), Vector3.new(11.5, math.max(0.3, h * 1.06), 6), 0.55 * alpha)
			put(c.lip, CFrame.lookAt(pos + UP * h * 0.95 - outDir * 1.2, pos + UP * h * 0.95 - outDir * 1.2 + tangent), Vector3.new(9, 0.8, 3), alpha)
		end
		-- the collapse: a geyser 20 tall (soft foam over an ink-navy core) at the centre
		local g = outBack(lin(t, pB.at - 0.05, pB.at + 0.18)) * (1 - smooth(lin(t, pB.at + 0.5, pB.at + 1.0)))
		local gh = 20 * g
		put(core, CFrame.new(Cc), Vector3.new(5, math.max(0.3, gh * 0.6), 5), if g > 0.02 then 0.9 else 0)
		for i, tok in column do
			local s = (i - 0.5) / #column
			putLobe(tok, Cc + UP * (gh * s) + Vector3.new(math.cos(i * 2.3), 0, math.sin(i * 2.3)) * (1.5 + 2 * s), 3 + 2.5 * s, if g > 0.05 then 0.9 * g else 0)
		end
		return t < E
	end)
	callLine(cast, Cc + UP * 2, W + 0.05, R + 0.05, 1)
	for i = 1, (if reduced then 2 else 4) do
		local a = math.pi * 2 * (i - 0.5) / (if reduced then 2 else 4)
		local p = Cc + (turnFlat(dir, math.deg(a))) * (radius * 0.8)
		if (p - Cc).Unit:Dot(camSide) < 0.4 then
			at(cast, R - 0.05, function()
				sb(cast, "WhirlSpray", { at = p, size = 30, loopFor = math.max(0.3, pB.at - clockOf(cast)), hero = true,
					color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
			end)
		end
	end
	swell(cast, Cc, radius * 1.6, R - 0.1, E - 0.3)
	at(cast, pA.at, function()
		foamFlash(cast, Cc + UP * 3, 10)
		burst(cast, "Impact", "ShockRingGround", { at = Cc, size = radius * 2, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, pB.at, function()
		crashFx(cast, Cc, 40)
		sb(cast, "BreachSpray", { at = Cc, size = 34, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		foamFlash(cast, Cc + UP * 12, 12)
	end)
end

-- ── R Sea wall: kelp and coral 26 tall burst up round the caster in sequence, sway, and sink back ───────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 0.75)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local nStalk = if reduced then 8 else 12
	local nBlade = if reduced then 2 else 3
	local BLADE = 27.5 / (nBlade * 0.978) -- blade length so the stalk stands ~27 (tip anchor at 0.978 of the length)
	local camSide = -dir
	local stalks = {}
	for i = 1, nStalk do
		local a = (i - 1) / nStalk * 360 + 15
		local outDir = turnFlat(dir, a)
		local away = math.deg(math.acos(clamp(outDir:Dot(camSide), -1, 1)))
		if away > 70 then -- the camera-side 140 deg keeps no stalk (Studio 10 Dec: stalks at 50-70 stood beside the camera)
			local order = math.min(a, 360 - a) / 180 -- from the front round both sides
			local st = { outDir = outDir, pos = o + outDir * (17.5 + (i % 3) * 2.2), at = pA.at - 0.14 + 0.25 * order, blades = {}, floats = {}, seed = i * 1.7 }
			for b = 1, nBlade do
				st.blades[b] = kit(cast, "Petal", ART.kelp, Enum.Material.SmoothPlastic, true)
				if not reduced then
					st.floats[b] = kit(cast, "SphereShell", ART.gold, Enum.Material.Neon, false)
				end
			end
			table.insert(stalks, st)
		end
	end
	local corals = {}
	for i = 1, (if reduced then 3 else 6) do
		local a = (i - 0.5) / (if reduced then 3 else 6) * 210 - 105 -- the front 210 deg only (nothing beside the camera)
		local outDir = turnFlat(dir, a)
		table.insert(corals, {
			h = kit(cast, "BranchTree", if i % 2 == 0 then ART.coral else ART.oxblood, Enum.Material.SmoothPlastic, true),
			pos = o + outDir * (16 + (i % 2) * 4), height = 12 + (i % 3) * 2, outDir = outDir,
			at = pA.at - 0.1 + 0.25 * math.abs(a) / 180, yaw = i * 47,
		})
	end
	-- floor water: a dark patch under each stalk and coral foot (floor art round the annulus; nothing near the camera)
	local patches = {}
	for _, st in stalks do
		table.insert(patches, { h = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false), pos = st.pos, r = 4.2 })
	end
	for _, c in corals do
		table.insert(patches, { h = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false), pos = c.pos, r = 4.6 })
	end
	element(cast, function(t)
		local show = ramp(t, W, R) * (1 - ramp(t, E - 0.35, E))
		for _, p in patches do
			put(p.h, CFrame.new(Vector3.new(p.pos.X, cast.floorY + 0.08, p.pos.Z)), Vector3.new(p.r * 2, 0.3, p.r * 2), 0.9 * show)
		end
		local sink = smooth(lin(t, pB.at - 0.1, pB.at + 0.22))
		for _, st in stalks do
			local grow = outBack(lin(t, st.at, st.at + 0.22))
			local y = -28 * (1 - math.min(1, grow)) - 30 * sink
			local alive = t >= st.at and sink < 0.99
			local tangent = UP:Cross(st.outDir)
			local cf = CFrame.lookAt(st.pos + UP * y, st.pos + UP * y + tangent) -- blades face across the ring
			for b, h in st.blades do
				local sway = rad(5 + 3 * b) * math.sin(t * 2.1 + st.seed + b * 0.7)
				cf = cf * CFrame.Angles(0, 0, sway) * CFrame.Angles(rad(-4 * b), 0, 0)
				local size = Vector3.new(0.63408 * BLADE * 0.55, BLADE * math.max(0.05, math.min(1, grow)), 0.29006 * BLADE * 0.5)
				put(h, cf, size, if alive then 1 else 0)
				put(st.floats[b], cf * CFrame.new(0, size.Y * 0.62, size.Z * 0.6), Vector3.one * 1.2, if alive then 1 else 0)
				cf = cf * CFrame.new(0, size.Y * 0.978, size.Z * 0.137)
			end
		end
		for _, c in corals do
			local grow = outBack(lin(t, c.at, c.at + 0.2))
			local y = -c.height * (1 - math.min(1, grow)) - (c.height + 2) * sink
			local alive = t >= c.at and sink < 0.99
			local cf = CFrame.new(c.pos + UP * y) * CFrame.Angles(0, rad(c.yaw), rad(3 * math.sin(t * 1.7 + c.yaw)))
			put(c.h, cf, Vector3.new(0.62245, 1, 0.54097) * c.height, if alive then 1 else 0)
		end
		return t < E
	end)
	callLine(cast, o + dir * 17 + UP * 2, W + 0.05, pA.at, 1)
	for i, st in stalks do
		if not reduced or i % 2 == 1 then
			at(cast, st.at, function()
				sb(cast, "BreachSpray", { at = st.pos, size = 16, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
			end)
		end
	end
	at(cast, pA.at, function()
		foamFlash(cast, o + dir * 18 + UP * 6, 9)
		burst(cast, "Impact", "ShockRingGround", { at = o, size = 48, color = { emissive = ART.complement, dark = ART.deep } })
	end)
	for i = 1, (if reduced then 2 else 4) do
		local st = stalks[1 + math.floor((i - 1) * #stalks / (if reduced then 2 else 4))]
		if st then
			at(cast, pB.at, function()
				diveFx(cast, st.pos, 12)
			end)
		end
	end
	swell(cast, o + dir * 14, 50, R - 0.1, E - 0.3)
end

-- ── Q Release the deep: the open sea, the shadow, the kraken and its tentacles, the humpback breaching onto it ─────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local pA, pB = partAt(parts, 1, C), partAt(parts, 2, C + 1.1)
	local o = cast.casterFloor
	local Qc = originOf(cast, pA, o + dir * 46)
	local radius = (pA.footprint and pA.footprint.radius) or 40
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)

	-- Sky: the arbiter dims this client's sky to abyssal navy for the cast and lets it back at the tail.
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
		local deep = smooth(lin(t, W, W + 0.6)) * (1 - smooth(lin(t, E - 0.8, E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.45 * deep) },
			ColorCorrection = { Contrast = 0.1 * deep, Saturation = -0.1 * deep,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 212, 248), deep) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The sea (floor art): an ink-navy disc over the whole D-XL, a slow ripple, the swells; the shadow beneath.
	local sea = kit(cast, "RimDisc", ART.deep, Enum.Material.SmoothPlastic, false)
	local ripple = kit(cast, "DiscRipple", ART.saturated, Enum.Material.Neon, false)
	local shadow = kit(cast, "RimDisc", ART.dark, Enum.Material.SmoothPlastic, false)
	-- The kraken: oxblood head 30 across, gold eyes on the camera side, pale barnacles; eight tentacles 50 tall on the
	-- far 250 deg of the rim (none on the camera side), bending chains with gold sucker rims on the inner face.
	local head = kit(cast, "BoulderRound", ART.oxblood, Enum.Material.SmoothPlastic, true)
	-- eyes and sucker rims are lit amber Neon (lead 10 Dec: the light comes from the kraken, not from white parts)
	local eyes = { kit(cast, "OrbUV", ART.amber, Enum.Material.Neon, true), kit(cast, "OrbUV", ART.amber, Enum.Material.Neon, true) }
	local barnacles = {}
	if not reduced then
		for i = 1, 4 do
			barnacles[i] = kit(cast, "BoulderAngular", ART.barnacle, Enum.Material.SmoothPlastic, true)
		end
	end
	local ANGLES = { 25, -25, 60, -60, 95, -95, 125, -125 }
	local nSeg = if reduced then 3 else 6
	local arms = {}
	for i, a in ANGLES do
		local outDir = turnFlat(dir, a)
		arms[i] = {
			chain = newChain(cast, nSeg, ART.oxblood, if reduced then nil else ART.amber, false), -- no shells: budget; lit amber rims
			outDir = outDir,
			base = Qc + outDir * (radius * 0.9) - UP * 2,
			riseAt = W + 0.55 + 0.05 * i,
			seed = i * 1.3,
		}
	end
	for _, arm in arms do
		arm.chain.trimX = 1.45 -- wider lit amber sucker rims (the Q's bright value; lead 10 Dec)
	end
	local whale = newWhale(cast)
	local WS = 2.3 -- 46 long
	-- foam round the kraken's head and the landing walls (soft)
	local foam = {}
	for i = 1, (if reduced then 3 else 6) do
		foam[i] = lobe(soft, ART.foam, { name = "foam", fill = 7, rise = 0.05, life = 1.1 }, "head")
	end
	-- (lead 10 Dec: foam is a soft hero. The Neon foam collar and the white crowns are gone; the head foam above swells
	-- into a collar at the slam, over the kraken head as its core, with the CrashCrown Niagara at part A.)
	local wall = {}
	for i = 1, (if reduced then 5 else 10) do
		wall[i] = lobe(soft, if i % 3 == 0 then ART.deep else ART.foam, { name = "wall", fill = 8, rise = 0.14, life = 1.2 }, "wall")
	end
	-- the whale's breach path (keyframes on the cast clock: rise from the far right, apex, land on the kraken, sink)
	local K = {
		{ t = C + 0.22, p = Qc + rgt * 34 - UP * 24, pitch = 76 },
		{ t = C + 0.55, p = Qc + rgt * 25 + UP * 14, pitch = 68 },
		{ t = C + 0.86, p = Qc + rgt * 12 + UP * 32, pitch = 22 },
		{ t = pB.at, p = Qc + rgt * 1 + UP * 23, pitch = -12 },
		{ t = pB.at + 0.5, p = Qc - rgt * 1 + UP * 18, pitch = -16 },
		{ t = E - 0.5, p = Qc - rgt * 4 - UP * 16, pitch = -26 },
	}
	local function whaleAt(t)
		if t < K[1].t or t > K[#K].t then
			return nil
		end
		for i = 1, #K - 1 do
			local a, b = K[i], K[i + 1]
			if t <= b.t then
				local u = smooth(lin(t, a.t, b.t))
				return a.p:Lerp(b.p, u), a.pitch + (b.pitch - a.pitch) * u
			end
		end
		return nil
	end
	element(cast, function(t)
		local flood = smooth(lin(t, W, W + 0.5)) * (1 - smooth(lin(t, E - 0.9, E - 0.1)))
		put(sea, CFrame.new(Qc + UP * 0.06), Vector3.new(radius * 2.1, 0.3, radius * 2.1), 0.9 * flood)
		-- the kraken lights the sea: from the head's rise through the slam the ripple rings glow lit amber (the Q's
		-- bright value comes from the kraken, lead 10 Dec), then fall back to sea blue
		local glow = ramp(t, R - 0.5, R - 0.2) * (1 - ramp(t, pA.at + 0.5, pA.at + 1.0))
		if ripple then
			ripple:SetColor(ART.saturated:Lerp(Color3.fromRGB(255, 242, 190), glow)) -- pale lit amber: Neon on the sea rendered ART.amber at ~205 luminance
		end
		put(ripple, CFrame.new(Qc + UP * 0.3) * CFrame.Angles(0, t * 0.25, 0), Vector3.new(radius * 1.9, 0.2, radius * 1.9), (0.35 + 0.65 * glow) * flood)
		-- the shadow: bigger than the field, sliding beneath from left to right through the wind-up
		local su = lin(t, W + 0.15, R - 0.05)
		local sAlpha = math.sin(math.pi * su) * flood
		local sp = Qc - rgt * (110 - 220 * su) + dir * 6
		put(shadow, CFrame.lookAt(sp + UP * 0.32, sp + UP * 0.32 + rgt), Vector3.new(50, 0.2, 130), 0.85 * sAlpha)
		-- the kraken's head breaks the surface before the release; it sinks under the whale after the landing
		local headUp = smooth(lin(t, R - 0.55, R + 0.05))
		local headSink = smooth(lin(t, pB.at + 0.1, E - 0.7))
		local hy = -22 + 16 * headUp - 18 * headSink + 0.6 * math.sin(t * 2.4)
		local hAlpha = if headUp > 0.01 and headSink < 0.99 then 1 else 0
		local hcf = CFrame.lookAt(Qc + UP * hy, Qc + UP * hy - dir) * CFrame.Angles(rad(-6 * smooth(lin(t, pB.at - 0.05, pB.at + 0.15))), 0, 0)
		put(head, hcf, Vector3.new(30, 22, 26), hAlpha)
		for i, e in eyes do
			local side = if i == 1 then -1 else 1
			put(e, hcf * CFrame.new(side * 6, 12.5, -11.6) * CFrame.Angles(rad(-90), 0, 0) * CFrame.Angles(0, 0, rad(side * 10)), Vector3.new(7, 2.4, 4.6), hAlpha)
		end
		for i, b in barnacles do
			put(b, hcf * CFrame.new((i - 2.5) * 4.5, 19 - math.abs(i - 2.5) * 1.5, -2 + (i % 2) * 5), Vector3.one * (1.4 + (i % 2) * 0.8), hAlpha)
		end
		local fs = outBack(lin(t, pA.at - 0.25, pA.at - 0.02)) * (1 - smooth(lin(t, pA.at + 0.6, pA.at + 1.1)))
		for i, tok in foam do
			local a = i / #foam * math.pi * 2
			putLobe(tok, Qc + Vector3.new(math.cos(a) * (13 + 3 * fs), 1.2 + 3 * fs, math.sin(a) * (11 + 3 * fs)), 3.2 + 3 * fs, hAlpha * (0.8 + 0.2 * fs) * headUp)
		end
		-- the tentacles: rise, curl inward a little, slam onto the sea at part A, wrap at the landing, sink at the tail
		local slam = smooth(lin(t, pA.at - 0.14, pA.at + 0.02))
		local wrap = smooth(lin(t, pB.at - 0.05, pB.at + 0.25))
		local armSink = smooth(lin(t, E - 1.3, E - 0.5))
		for _, arm in arms do
			local rise = smooth(lin(t, arm.riseAt, arm.riseAt + 0.55))
			local H = 50 * rise * (1 - armSink)
			local curl = 0.12 + 0.08 * math.sin(t * 1.8 + arm.seed) * (1 - slam) + 0.83 * slam * (1 - 0.2 * wrap)
			if H < 0.5 then
				hideChain(arm.chain)
			else
				local pts = curlPoints(arm.base, arm.outDir, H, nSeg, curl, 1 - slam, t, arm.seed)
				poseChain(arm.chain, pts, function(i)
					return 4.4 * (1 - 0.62 * (i - 1) / math.max(1, nSeg - 1))
				end, arm.outDir, 1)
				arm.tip = pts[#pts]
			end
		end
		-- the humpback
		local wp, pitchDeg = whaleAt(t)
		if wp then
			local pr = rad(pitchDeg)
			local nose = (-rgt) * math.cos(pr) + UP * math.sin(pr)
			placeWhale(cast, whale, CFrame.lookAt(wp, wp + nose, UP), WS, 1)
		else
			placeWhale(cast, whale, CFrame.new(), WS, 0)
		end
		-- the spray walls thrown up round the landing
		local wl = ramp(t, pB.at - 0.02, pB.at + 0.1) * (1 - ramp(t, pB.at + 0.7, pB.at + 1.3))
		for i, tok in wall do
			local a = (i - 0.5) / #wall * math.pi * 2
			local r = 12 + 10 * lin(t, pB.at, pB.at + 0.8)
			putLobe(tok, Qc + Vector3.new(math.cos(a) * r, 4 + 8 * lin(t, pB.at, pB.at + 0.6), math.sin(a) * r * 0.8), 4.5, wl)
		end
		return t < E
	end)
	callLine(cast, Qc + UP * 4, W + 0.1, R, 1.4)
	for i = 1, (if reduced then 1 else 3) do
		local p = Qc + turnFlat(dir, (i - 2) * 70) * (radius * 0.55)
		swell(cast, p, 60, W + 0.2, E - 0.6)
	end
	-- the arms break the surface
	for i, arm in arms do
		if not reduced or i % 4 == 1 then
			at(cast, arm.riseAt, function()
				sb(cast, "BreachSpray", { at = arm.base, size = 26, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
			end)
		end
	end
	at(cast, R - 0.45, function()
		crashFx(cast, Qc, 50) -- the kraken's head breaks the surface
	end)
	-- part A: the slam (tip crash at alternate arms; started 0.06 early so the crown's white-hot core peaks on the hit,
	-- lit amber like the kraken's eyes and rims: lead 10 Dec)
	at(cast, pA.at - 0.06, function()
		for i, arm in arms do
			if (not reduced and i % 2 == 1) or (reduced and i == 1) then
				local pts = curlPoints(arm.base, arm.outDir, 50, nSeg, 0.83, 0, pA.at, arm.seed)
				crashFx(cast, pts[#pts], 30, ART.amber)
			end
		end
		foamFlash(cast, Qc + UP * 6, 16)
	end)
	at(cast, pA.at - 0.07, function()
		sb(cast, "CrashCrown", { at = Qc - dir * 10, size = 34, hero = true, color = { emissive = ART.amber, dark = ART.dark } }, { "Impact", "DustColumn" })
	end)
	-- the breach on the far right
	at(cast, C + 0.3, function()
		crashFx(cast, Qc + rgt * 30, 48)
		if not reduced then
			breachFx(cast, Qc + rgt * 32, 22, -rgt)
		end
	end)
	-- part B: the whale lands on the kraken (the identity beat)
	at(cast, pB.at, function()
		crashFx(cast, Qc, 92)
		foamFlash(cast, Qc + UP * 18, 26)
		burst(cast, "Energy", "Starburst", { at = Qc + UP * 20, size = 34, color = { emissive = ART.gold } })
		burst(cast, "Impact", "ShockRingGround", { at = Qc, size = radius * 2, color = { emissive = ART.gold, dark = ART.deep } }) -- lit amber rim
		if not reduced then
			sb(cast, "BreachSpray", { at = Qc - rgt * 18, size = 40, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
			sb(cast, "BreachSpray", { at = Qc + rgt * 18, size = 40, hero = true, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		end
	end)
	at(cast, E - 1.2, function()
		diveFx(cast, Qc, 30) -- the deep takes them back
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
	if cast.soft and Soft then
		pcall(Soft.End, cast.soft)
	end
	cast.soft = false
	if cast.line and Line then
		pcall(Line.End, cast.line)
	end
	cast.line = false
	for _, h in cast.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	freeOwn(cast)
	for _, d in cast.doubles or {} do
		if Rig then
			pcall(Rig.Destroy, d)
		end
	end
	cast.doubles = nil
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
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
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
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin and fp.parts[1].origin.Y) or (origin.Y - 3)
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
			warn("[S27] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S27] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S27] element: " .. tostring(alive))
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

local MESHES = {
	"SerpentSegment", "SerpentSegmentTrim", "JawArc", "Petal", "Lance", "ClawHook", "BoulderRound", "BoulderAngular",
	"BranchTree", "RimDisc", "DiscRipple", "SpiralDisc", "WaveCurl", "CrescentThin", "PillarColumn", "SphereShell",
}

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
	-- body belongs to the universal avatar cast clip: S27 writes no avatar joints; its calls start at the hand.
	RunService:BindToRenderStep("DeepcallCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "BreachSpray" }, { SPECIES_LIB, "BreachWake" }, { SPECIES_LIB, "CrashCrown" },
			{ SPECIES_LIB, "SeaSwell" }, { SPECIES_LIB, "WhirlSpray" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustColumn" }, { "Impact", "RubbleSpray" },
			{ "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("DeepcallStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "DeepcallStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S27 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S27 companion" }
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
