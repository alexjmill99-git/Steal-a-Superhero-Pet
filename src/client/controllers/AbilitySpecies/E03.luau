--!nonstrict
-- E03 Fission Newt species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-e03-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\E03\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E03". The Cast Director draws the shared spectacle stack; this module
-- draws Fission's own atomic theatre: two small suns orbiting its shoulders that spit beads bursting in hazard-striped
-- rings (M1), swell to 10 across and swing on crossing orbits (E), a heat front rolling the lane over a scorched, glowing
-- floor (F), a sun splitting 1 -> 2 -> 4 -> 8 into seeking pieces (R), and the Q: the suns fusing over its back, a
-- fireball at ground zero climbing into a mushroom cloud 70 tall with a dust ring racing out under a scorched sky.
-- Every hero has a white-hot core, radiation yellow or reactor orange body and a hazard-black dark (stripes, soot, scorch).
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (two shoulder suns, curled tail,
-- head) through BONE_MAP channels and SOCKET_MAP; the stand-in body is reached only through those maps (Decisions,
-- "Channel map"). Nothing here names the stand-in species. The avatar's body belongs to the universal avatar cast clip:
-- E03's suns ride the avatar's hand and it never poses avatar joints.
--
-- Hook "Chain reaction" (server op `fission`): abilityKit.hook.fission = { radius, lifetime, charged, footprints }, and the
-- op's Mark CastVerbs (phase "fission", key "Fission": chargeOf / burstOf). Charges (a glyph over each charged enemy) and
-- bursts are drawn by a module registry on server time (stepCharges), outside any one cast.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Soft matter (cloud, stem, dust) is the shared AbilitySoftVolume over dark cores; suns,
-- beads and the fireball are AbilitySoftOrb; the heat front is AbilitySoftPane; trails are AbilitySoftLine. No plain
-- parts except hidden anchors and floor art (plainShare <= 0.05).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus five species systems from
-- /Game/AbilityLib/Species/E03 (NS_AtomFlash, NS_HeatShimmer, NS_FireballBloom, NS_DustRing, NS_ChargeGlow), registered
-- by the generated Vfx/E03FissionNiagara module as library "Fission" once baked.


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

-- Optional modules (pcall-guarded): the shared soft helpers (retrofit F1/F2: cloud, stem and dust are Niagara smoke over
-- dark cores; suns, beads and the fireball are orbs; the heat front is panes; trails are lines) and PetController.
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
local Orb = optional("AbilitySoftOrb")
local Pane = optional("AbilitySoftPane")
local Line = optional("AbilitySoftLine")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E03FissionNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Fission (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Fission = Library.Fission or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "E03"
-- Species art palette (Decisions): white-hot cores, radiation yellow bodies, reactor orange heat, hazard black / scorch
-- dark; `deep` the burnt amber shadow, `lime` the ROLE edge role (pale yellow light), `grey` the scorched dust, `red` the
-- cloud rim, `soot` the cloud's dark red-brown underside.
local ART = {
	core = Color3.fromRGB(255, 250, 224),
	hot = Color3.fromRGB(255, 250, 224),
	saturated = Color3.fromRGB(250, 204, 24),
	yellow = Color3.fromRGB(250, 204, 24),
	deep = Color3.fromRGB(176, 104, 10),
	dark = Color3.fromRGB(40, 32, 26),
	black = Color3.fromRGB(30, 26, 22),
	complement = Color3.fromRGB(240, 110, 22),
	orange = Color3.fromRGB(240, 110, 22),
	red = Color3.fromRGB(196, 44, 18),
	soot = Color3.fromRGB(92, 40, 24),
	lime = Color3.fromRGB(255, 236, 150),
	grey = Color3.fromRGB(118, 96, 78),
	ember = Color3.fromRGB(255, 170, 40),
}
local SPECIES_LIB = "Fission"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's planned sockets onto the stand-in's bones; Decisions "Channel map") ──────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front; legs: +X swings a leg forward. Chest carries the
-- shoulders (where the suns orbit), Head and Jaw the spit, Gills the flare (harmless when absent), Tail1..Tail4 the
-- curled tail from base to tip (the F's S unwind runs a phase down them), ForeL/R and HindL/R the sprawled legs.
-- When the newt body lands, this map and SOCKET_MAP are the only edit (B6, H3). Bones a rig lacks are skipped.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Chest = { { "Chest", 1 } },
	Head = { { "Head", 1 } },
	-- FissionNewtRig (11 Dec) has no Jaw or Gill bones: the jaw snap rides the head at a third, the gills are unkeyed.
	Jaw = { { "Head", 0.35 } },
	ForeL = { { "FrontL", 0.5 }, { "FrontLowerL", 0.3 }, { "FrontPawL", 0.2 } },
	ForeR = { { "FrontR", 0.5 }, { "FrontLowerR", 0.3 }, { "FrontPawR", 0.2 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.25 }, { "HindPawL", 0.15 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.25 }, { "HindPawR", 0.15 } },
	Tail1 = { { "Tail1", 1 } },
	Tail2 = { { "Tail2", 1 } },
	Tail3 = { { "Tail3", 1 } },
	Tail4 = { { "Tail4", 0.7 }, { "TailTip", 0.3 } },
}
-- The two shoulder suns are sockets this module owns: each orbits the world position of its shoulder bone (+ SUN_LIFT up,
-- SUN_OUT out to its side). A rig without the bone falls back to the cast socket +- the side offset.
-- FissionNewtRig carries its own SunL / SunR bones (Chest children, 1.7 over each shoulder): the suns ride them.
local SOCKET_MAP = { SunL = "SunL", SunR = "SunR" }
local SUN_LIFT, SUN_OUT = 0.5, 0.4
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
local GROUP_MAP = { Body = "Body", Chest = "Body", Head = "Head", ForeL = "ForeL", ForeR = "ForeR", HindL = "HindL", HindR = "HindR", Tail2 = "Tail" }
local GROUP_ORDER = { "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- charge glyphs and bursts drawn outside any cast (registry, stepCharges): key -> entry
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, charges = 0, bursts = 0,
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
	folder = Workspace:FindFirstChild("FissionNewtFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "FissionNewtFx"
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

-- Pet performance on the rig: deltas per channel at cast time t (channels: BONE_MAP in the head). The newt performs
-- every move itself (never hidden). Joints that start each move (Decisions): M1 the Chest twisting toward the spitting
-- shoulder with a Head snap and Jaw open, the finisher a rear on the hinds with both Fore up and a Tail lash; E the Chest
-- heaving up as both suns swell (Gills flare), Head tracking the orbit; F the Tail (an S unwinding base to tip, Body
-- counter-yaw); R the Head and right Fore lifting the sun, Jaw snapping at each split; Q the Tail curling over the back,
-- Chest up, Gills flared, Head up to the touch, a duck at the flash and a lean back as the cloud climbs.
local function tailCurl(out, curl, sway, wave, phase)
	-- curl: pitch up per segment (the tail rolls up over the back); sway: yaw; wave: S amplitude (deg) with phase.
	for i = 1, 4 do
		local w = if wave then wave * math.sin(phase - i * 1.1) else 0
		local prev = out["Tail" .. i] or CFrame.identity
		out["Tail" .. i] = prev * ang(curl * (0.6 + 0.2 * i), sway + w, 0)
	end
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
		local side = if beat % 2 == 1 then 1 else -1 -- odd beats spit from the left sun, even from the right
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.04))
		local spit = ramp(t, R - 0.03, R + 0.04) * (1 - ramp(t, C + 0.05, C + 0.3)) * settle
		if cast.finisher or beat == 4 then
			local rear = ramp(t, W, R - 0.02) * (1 - ramp(t, C + 0.1, C + 0.35))
			out.Body = CFrame.new(0, 0.5 * rear, 0.3 * rear) * pitch(22 * rear - 8 * spit)
			out.Chest = pitch(10 * rear)
			out.ForeL, out.ForeR = pitch(55 * rear), pitch(55 * rear)
			out.HindL, out.HindR = pitch(-20 * rear), pitch(-20 * rear)
			out.Head = pitch(-12 * rear + 16 * spit)
			out.Jaw = pitch(-30 * spit)
			tailCurl(out, 0, 0, 30 * (rear + spit), t * 18)
		else
			out.Chest = ang(0, 22 * side * load - 10 * side * spit, -8 * side * load)
			out.Body = ang(0, 6 * side * load, 0)
			out.Head = pitch(-8 * load + 12 * spit) * ang(0, 10 * side * load, 0)
			out.Jaw = pitch(-28 * spit)
			if side > 0 then
				out.ForeL = pitch(20 * load)
			else
				out.ForeR = pitch(20 * load)
			end
			tailCurl(out, 0, -12 * side * load, nil, 0)
		end
	elseif slot == "E" then
		local heave = ramp(t, W, R) * (1 - ramp(t, C + 0.7, E - 0.1))
		local fling = ramp(t, R - 0.05, R + 0.1) * settle
		local track = math.sin((t - R) * 6) * fling
		out.Chest = CFrame.new(0, 0.4 * heave, 0) * pitch(16 * heave)
		out.Body = pitch(8 * heave - 4 * fling) * ang(0, 8 * track, 0)
		out.Head = pitch(-18 * heave) * ang(0, 20 * track, 0)
		out.GillL, out.GillR = ang(0, 0, 35 * heave), ang(0, 0, -35 * heave)
		out.ForeL, out.ForeR = pitch(30 * heave - 15 * fling), pitch(30 * heave - 15 * fling)
		tailCurl(out, 6 * heave, -14 * track, nil, 0)
	elseif slot == "F" then
		local cock = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.05))
		local unwind = ramp(t, R - 0.08, R + 0.05) * (1 - ramp(t, C + 0.5, E - 0.1))
		out.Body = ang(0, -14 * cock + 10 * unwind * math.sin((t - R) * 9), 0)
		out.HindL, out.HindR = pitch(-18 * (cock + unwind)), pitch(-18 * (cock + unwind))
		out.Head = pitch(-6 * cock + 6 * unwind)
		tailCurl(out, 8 * cock, 30 * cock, 40 * unwind, (t - R) * 12)
	elseif slot == "R" then
		local lift = ramp(t, W, R - 0.1) * (1 - ramp(t, R, R + 0.2))
		local W1 = W + (R - W) * 0.35
		local W2 = W + (R - W) * 0.7
		local snap = spike(t, W1, 0.03, 0.12) + spike(t, W2, 0.03, 0.12) + spike(t, R - 0.05, 0.03, 0.15)
		local throw = ramp(t, R - 0.04, R + 0.08) * (1 - ramp(t, C + 0.1, E - 0.1))
		out.Head = pitch(-30 * lift + 10 * throw)
		out.Jaw = pitch(-22 * math.min(1, snap))
		out.ForeR = pitch(70 * lift - 20 * throw)
		out.Chest = pitch(12 * lift) * ang(0, -10 * lift, 0)
		out.Body = pitch(6 * lift - 6 * throw)
		tailCurl(out, 4 * lift, 10 * lift, nil, 0)
	elseif slot == "Q" then
		local curl = ramp(t, W, R - 0.4) * (1 - ramp(t, C + 0.4, E - 0.2))
		local reach = ramp(t, W + 0.3, R - 0.05) * (1 - ramp(t, R, R + 0.12))
		local duck = ramp(t, R - 0.02, R + 0.08) * (1 - ramp(t, C + 0.2, C + 0.6))
		local lean = ramp(t, C + 0.3, C + 1.2) * (1 - ramp(t, E - 0.6, E))
		out.Body = CFrame.new(0, -0.4 * duck, 0.3 * lean) * pitch(10 * reach - 10 * duck - 8 * lean)
		out.Chest = pitch(18 * reach - 6 * duck)
		out.Head = pitch(-28 * reach + 18 * duck - 14 * lean)
		out.Jaw = pitch(-16 * reach)
		out.GillL, out.GillR = ang(0, 0, 40 * (reach + 0.5 * lean)), ang(0, 0, -40 * (reach + 0.5 * lean))
		out.ForeL, out.ForeR = pitch(25 * reach - 20 * duck), pitch(25 * reach - 20 * duck)
		out.HindL, out.HindR = pitch(-15 * duck), pitch(-15 * duck)
		tailCurl(out, 30 * curl, 0, nil, 0) -- the tail rolls up over its back (Tail1..4 pitch up, tip most)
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

-- E03: no multi-part creature form (S20's gazelle construct). The suns, beads and pieces are orbs; FORMS stays empty
-- (Debug lists it). E03's drawing helpers need part 05's mesh/hide/turnFlat, so they open part 06.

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

-- ── E03 drawing helpers (after part 05: mesh, hide, turnFlat) ─────────────────────────────────────────
-- A pool mesh line from a to b (BeamCylinder: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- Camera guard (checklist 2, E02 lesson): a shape whose centre comes within r + 6 of the follow camera fades to 0.2
-- instead of enclosing it (orbiting and strafing casts, pet casts toward the camera). Gate-neutral at the gate camera.
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.2 + 0.8 * math.clamp((d - r) / 6, 0, 1)
end

-- ── Pool lines (Neon BeamCylinder): orbit paths, trails, crack veins ──────────────────────────────
local function newLine(cast, color, material)
	return mesh(cast, "BeamCylinder", color or ART.orange, material or Enum.Material.Neon, Vector3.new(1, 1, 1))
end

local function poseLine(h, a, b, width, alpha)
	if not h then
		return
	end
	if alpha <= 0.01 or (b - a).Magnitude < 0.05 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(width, (b - a).Magnitude, width))
	h:PivotTo(lineCF(a, b))
	h:SetTransparency(1 - math.clamp(alpha, 0, 1) * camClear((a + b) * 0.5, (b - a).Magnitude * 0.5))
end

-- ── Hazard rings: a closed polygon of Neon BeamCylinder bars (16 at Full, 8 at Reduced) alternating radiation yellow
-- and hazard black: the striped edge reads at any distance and thickness (MeshKit ArcSegment's band is only 3% of its
-- radius deep, a hairline on a 9-stud ring, so it was rejected). A ring lies in the plane normal to `axis`; `w` is the
-- bar thickness; `spin` turns the stripes round the ring.
local function newHazardRing(cast, n, colours)
	local ring = { segs = {}, n = n }
	for i = 1, n do
		local col = if colours then colours[(i - 1) % #colours + 1] else (if i % 2 == 1 then ART.yellow else ART.black)
		ring.segs[i] = newLine(cast, col)
	end
	return ring
end

-- Pose a hazard ring: centre c, axis (the ring's plane normal), radius r, bar thickness w, alpha, spin (radians).
local function poseHazardRing(ring, c, axis, r, w, alpha, spin)
	if not ring then
		return
	end
	local ax = if axis.Magnitude > 1e-4 then axis.Unit else UP
	local x = (if math.abs(ax.Y) > 0.95 then Vector3.xAxis else UP):Cross(ax).Unit
	local y = ax:Cross(x).Unit
	local show = alpha > 0.01 and r > 0.1
	local n = ring.n
	for i, seg_ in ring.segs do
		if seg_ then
			if not show then
				hide(seg_)
			else
				local a0 = (spin or 0) + (i - 1) / n * 2 * math.pi
				local a1 = (spin or 0) + i / n * 2 * math.pi
				local p0 = c + (x * math.cos(a0) + y * math.sin(a0)) * r
				local p1 = c + (x * math.cos(a1) + y * math.sin(a1)) * r
				-- each bar runs a little past its corner so the polygon closes without notches
				local ext = (p1 - p0).Unit * (w * 0.35)
				poseLine(seg_, p0 - ext, p1 + ext, w, alpha)
			end
		end
	end
end

local function hideHazardRing(ring)
	if ring then
		for _, seg_ in ring.segs do
			hide(seg_)
		end
	end
end

-- An upright ring axis facing `dir` turned `deg` (never along the camera's view axis: law, no bullseyes).
local function ringAxis(dir, deg)
	return turnFlat(dir, deg)
end

-- ── Orbs (AbilitySoftOrb: Neon SphereShell body, white core, glow sheet) ─────────────────────────
local function orbSet(cast)
	if cast.orbSet == nil then
		cast.orbSet = false
		if Orb and Orb.Ready and Orb.Ready() then
			local ok, set = pcall(Orb.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.yellow, core = ART.hot,
				onError = function(err)
					warn("[E03] orb: " .. tostring(err))
				end })
			cast.orbSet = ok and set or false
		end
	end
	return cast.orbSet or nil
end

local function newOrb(cast, o)
	local set = orbSet(cast)
	if not set then
		return nil
	end
	local ok, orb = pcall(Orb.Add, set, o)
	return if ok then orb else nil
end

-- Place an orb (alpha through law 11 at the cast floor and the camera guard); d <= 0 or alpha <= 0 hides it. `colour`
-- recolours the body (the fireball cooling yellow -> orange -> red).
local function placeOrb(cast, orb, pos, d, alpha, coreAlpha, colour)
	if not orb then
		return
	end
	if d <= 0.05 or alpha <= 0.01 then
		pcall(Orb.Hide, orb)
		return
	end
	local f = law11Factor(pos, cast.floorY) * camClear(pos, d * 0.5)
	if colour and orb.body and orb.body.Part then
		orb.body.Part.Color = colour
	end
	pcall(Orb.Place, orb, pos, d, alpha * f, (coreAlpha or alpha) * f)
end

local function hideOrb(orb)
	if orb then
		pcall(Orb.Hide, orb)
	end
end

-- ── Soft field (cloud, stem, dust on the shared helper, neutral sheets), or nil when the helper is missing. Call it
-- before the move adds any element: elements run last-added first, so its flush runs after every layer.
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
				hotTint = ART.ember,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E03] soft: " .. tostring(err))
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

-- ── Panes (AbilitySoftPane: GlassPane fill + rim ribbons), the heat front ───────────────────────
local function paneSet(cast)
	if cast.paneSet == nil then
		cast.paneSet = false
		if Pane and Pane.Ready and Pane.Ready() then
			local ok, set = pcall(Pane.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.orange, rim = ART.yellow,
				edge = ART.yellow, base = ART.dark, onError = function(err)
					warn("[E03] pane: " .. tostring(err))
				end })
			cast.paneSet = ok and set or false
		end
	end
	return cast.paneSet or nil
end

-- ── Lines (AbilitySoftLine bolts: the split arcs and the fused point's streak) ─────────────────
local function lineSet(cast)
	if cast.lineSet == nil then
		cast.lineSet = false
		if Line and Line.Ready and Line.Ready() then
			local floorY = cast.floorY
			local ok, set = pcall(Line.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, floorY = floorY,
				colour = { emissive = ART.yellow, core = ART.hot, dark = ART.dark },
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E03] line: " .. tostring(err))
				end })
			cast.lineSet = ok and set or false
		end
	end
	return cast.lineSet or nil
end

-- ── Shoulder suns (own sockets, SOCKET_MAP in the head) ───────────────────────────────────────────
-- World position of sun `name` ("SunL" / "SunR"): its shoulder bone (+ lift, + out to its side), circling it slowly;
-- the avatar's sit either side of its hand socket.
local function sunPos(cast, name, t)
	local sideSign = if name == "SunL" then -1 else 1
	local wob = (t or 0) * 2.4 + (if name == "SunL" then 0 else math.pi)
	local circle = Vector3.new(math.cos(wob), 0.4 * math.sin(wob * 1.3), math.sin(wob)) * 0.45
	if cast.casterKind == "pet" then
		local model = cast.model
		if model and model.Parent then
			local rig = rigFor(model)
			local bone = rig and rig.bones and rig.bones[SOCKET_MAP[name]]
			local okP, pivot = pcall(model.GetPivot, model)
			local side = if okP then pivot.RightVector * sideSign else right(cast.dir) * sideSign
			if bone then
				return bone.TransformedWorldCFrame.Position + UP * SUN_LIFT + side * SUN_OUT + circle
			end
			if okP then
				return pivot.Position + UP * (1.5 + SUN_LIFT) + side * 1.4 + circle
			end
		end
	end
	return socketOf(cast) + UP * 1.4 + right(cast.dir) * (1.3 * sideSign) + circle
end

-- The cast's two shoulder suns (orbs 1.8 across), drawn from the wind-up to the tail unless a move takes one over
-- (cast.sunOverride[name] = true while the move draws that sun itself).
local function shoulderSuns(cast)
	cast.sunOverride = cast.sunOverride or {}
	local suns = {}
	for _, name in { "SunL", "SunR" } do
		suns[name] = newOrb(cast, { size = 1.8, core = 0.7, coreOff = 0.1, glow = 3.4 })
	end
	element(cast, function(t)
		local W, E = cast.k.windupAt, cast.k.tailUntil
		local a = lin(t, W - 0.05, W + 0.08) * (1 - lin(t, E - 0.2, E))
		for name, orb in suns do
			if cast.sunOverride[name] or a <= 0.01 then
				hideOrb(orb)
			else
				placeOrb(cast, orb, sunPos(cast, name, t), 1.8 * (1 + 0.12 * math.sin(t * 9)), a, a)
			end
		end
		return t < E
	end)
	return suns
end

-- Contact flash: the species AtomFlash with the shared ImpactFlash standing in until the sheet exists.
local function atomFlash(cast, pos, size, emissive)
	return speciesBurst(cast, "AtomFlash", { at = pos, size = size, color = { emissive = emissive or ART.yellow, dark = ART.dark } },
		{ "Impact", "ImpactFlash" })
end

-- ── E03 shared pieces ───────────────────────────────────────────────────────────────────────────────
-- Enemies inside a fan (aim `dir`, half-angle `half` deg, radius) from `o`, nearest first: { pos (floor point), model }.
local function enemiesInFan(cast, o, dir, radius, half)
	local list = {}
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		if m:IsA("Model") and m.Parent then
			local p = enemyTop(m)
			local d = Vector3.new(p.X - o.X, 0, p.Z - o.Z)
			local dist = d.Magnitude
			if dist > 0.5 and dist <= radius and math.deg(math.acos(math.clamp(d.Unit:Dot(dir), -1, 1))) <= half then
				table.insert(list, { pos = Vector3.new(p.X, cast.floorY, p.Z), dist = dist, model = m })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.dist < b.dist
	end)
	return list
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- ── M1 Solar spit: a bead from the alternating shoulder sun bursts in an upright hazard ring 9 tall (finisher: two
-- crossed rings 13 tall, an atom) ───────────────────────────────────────────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local beat = cast.beat or 1
	local fin = cast.finisher == true or beat == 4
	local dir = cast.dir
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	shoulderSuns(cast)
	local name = if beat % 2 == 1 then "SunL" else "SunR"
	-- the burst point: the beat's own spot in its footprint, pulled onto the nearest enemy inside it when there is one
	local T
	if fin then
		T = o + dir * 13
	elseif beat == 2 then
		T = o + dir * 20
	elseif beat == 3 then
		T = o + turnFlat(dir, 24) * 13
	else
		T = o + turnFlat(dir, -20) * 12
	end
	if not fin then
		local near = enemiesInFan(cast, o, dir, if beat == 2 then 44 else 22, if beat == 2 then 12 else 58)
		if near[1] then
			T = near[1].pos
		end
	end
	T = floorAt(cast, T)
	local ringH = if fin then 13 else 9
	local centre = T + UP * (ringH * 0.5 + 0.4)
	-- The bead: swells on the sun through the wind-up, flies R..C on a short arc, bursts at C.
	local bead = newOrb(cast, { size = if fin then 3 else 1.6, core = 0.75, coreOff = 0.1, glow = 3.4, hero = true })
	local trail = newLine(cast, ART.orange)
	element(cast, function(t)
		if t < R - 0.06 or t >= C then
			cast.sunOverride[name] = t >= R - 0.06 and t < C + 0.12
			hideOrb(bead)
			hide(trail)
			return t < E
		end
		cast.sunOverride[name] = true
		local s = sunPos(cast, name, t)
		local u = lin(t, R - 0.06, C)
		local p = bezier(s, (s + centre) * 0.5 + UP * (if beat == 2 then 2 else 3.5), centre, u)
		local back = bezier(s, (s + centre) * 0.5 + UP * 3, centre, math.max(0, u - 0.25))
		local d = (if fin then 3 else 1.6) * (1 + 0.25 * (1 - u))
		placeOrb(cast, bead, p, d, 1, 1)
		poseLine(trail, back, p, if fin then 0.9 else 0.5, 0.85 * u)
		return true
	end)
	-- The burst: upright hazard ring(s) turned off the camera axis, a white-hot centre flash.
	local n = if reduced then 8 else 16
	local rings = { newHazardRing(cast, n) }
	local axes = { ringAxis(dir, 30) }
	if fin then
		rings[2] = newHazardRing(cast, n)
		rings[3] = newHazardRing(cast, n)
		axes = { ringAxis(dir, 32), ringAxis(dir, -28), (ringAxis(dir, 2) + UP * 1.6).Unit }
	elseif beat == 3 then
		axes = { (ringAxis(dir, 30) + UP * 0.85).Unit } -- tilted toward the wide fan
	end
	local flash = newOrb(cast, { size = if fin then 4 else 2.4, core = 0.8, coreOff = 0.1, glow = 3.6, hero = true })
	element(cast, function(t)
		local grow = outBack(lin(t, C, C + 0.1))
		local fade = 1 - lin(t, C + 0.18, E - 0.02)
		for i, ring in rings do
			if t < C or fade <= 0.01 then
				hideHazardRing(ring)
			else
				poseHazardRing(ring, centre, axes[i], ringH * 0.5 * grow, if fin then 2.4 else 1.2, fade, (t - C) * (if i == 1 then 3 else -3))
			end
		end
		local f = spike(t, C, 0.02, 0.22)
		if f <= 0.01 then
			hideOrb(flash)
		else
			placeOrb(cast, flash, centre, (if fin then 6 else 3.6) * (0.6 + 0.4 * f), f, f)
		end
		return t < E
	end)
	at(cast, C, function()
		atomFlash(cast, centre, if fin then 28 else 16)
		if fin then
			burst(cast, "Impact", "ShockRingGround", { at = T, size = 26, color = { emissive = ART.deep, dark = ART.dark } })
		end
	end)
end

-- ── E Twin Suns: both suns swell to 10 across and swing on opposite tilted orbits; two crossings, two flashes and
-- rings (the second 26 tall) ──────────────────────────────────────────────────────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local p2 = parts[2] or { at = C + 0.55 }
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	cast.sunOverride = { SunL = true, SunR = true }
	local O = o + dir * 20 + UP * 7
	local RO, TILT = 15, rad(62)
	local u = { SunL = -rgt * math.cos(TILT) + UP * math.sin(TILT), SunR = rgt * math.cos(TILT) + UP * math.sin(TILT) }
	local function orbitAt(name, th)
		return O + (dir * math.cos(th) + u[name] * math.sin(th)) * RO
	end
	-- theta over time: pi (near crossing) at R, 0 (far crossing) at C, -pi (near) at part 2, then on to -1.6 pi.
	local function theta(t)
		if t < C then
			return math.pi * (1 - smooth(lin(t, R, C)))
		elseif t < p2.at then
			return -math.pi * lin(t, C, p2.at)
		end
		return -math.pi - 0.6 * math.pi * smooth(lin(t, p2.at, E - 0.3))
	end
	local SUN = 10
	local suns = {}
	for _, name in { "SunL", "SunR" } do
		suns[name] = newOrb(cast, { size = SUN, core = 0.6, coreOff = 0.15, glow = 3.4, hero = true })
	end
	local function sunState(name, t)
		local shoulder = sunPos(cast, name, t)
		if t < R then
			local s = 1.8 + (6 - 1.8) * smooth(lin(t, W, R))
			return shoulder + UP * (1.5 * lin(t, W, R)), s
		end
		local p = orbitAt(name, theta(t))
		local leave = smooth(lin(t, R, R + 0.12))
		local back = smooth(lin(t, E - 0.45, E - 0.1))
		local pos = shoulder:Lerp(p, leave):Lerp(shoulder, back)
		local s = (6 + (SUN - 6) * leave) * (1 - back) + 1.8 * back
		return pos, s
	end
	element(cast, function(t)
		local a = lin(t, W - 0.05, W + 0.1) * (1 - lin(t, E - 0.15, E))
		for name, orb in suns do
			if a <= 0.01 then
				hideOrb(orb)
			else
				local pos, s = sunState(name, t)
				placeOrb(cast, orb, pos, s * (1 + 0.05 * math.sin(t * 13)), a, a)
			end
		end
		return t < E
	end)
	-- Fire on the suns: flame points round each (Soft.Flame), so they read as burning suns, not balls.
	if soft then
		local style = Soft.FlameStyle(soft, "sun", { cell = 11, colour = ART.orange })
		local pts = {}
		for _, name in { "SunL", "SunR" } do
			for i = 1, (if reduced then 3 else 6) do
				table.insert(pts, { name = name, tok = Soft.Flame(soft, style, name), a = i * 2.1 })
			end
		end
		element(cast, function(t)
			local a = lin(t, R - 0.1, R + 0.1) * (1 - lin(t, E - 0.5, E - 0.2))
			for _, p in pts do
				local pos, s = sunState(p.name, t)
				local off = Vector3.new(math.cos(p.a + t * 3), 0.6 * math.sin(p.a * 1.7 + t * 2), math.sin(p.a + t * 3)) * (s * 0.5)
				Soft.Place(p.tok, pos + off, s * 0.55, a)
			end
			return t < E
		end)
	end
	-- The two orbit paths: rings of Neon BeamCylinder segments in reactor orange (a gyroscope round the disc).
	local nseg = if reduced then 8 else 16
	local paths = {}
	for _, name in { "SunL", "SunR" } do
		local segs = {}
		for i = 1, nseg do
			segs[i] = newLine(cast, ART.orange)
		end
		paths[name] = segs
	end
	element(cast, function(t)
		local a = lin(t, R - 0.15, R + 0.1) * (1 - lin(t, E - 0.6, E - 0.2))
		for name, segs in paths do
			for i, h in segs do
				local a0 = (i - 1) / nseg * 2 * math.pi
				local a1 = i / nseg * 2 * math.pi
				poseLine(h, orbitAt(name, a0), orbitAt(name, a1), if reduced then 1.2 else 1.1, 0.9 * a)
			end
		end
		return t < E
	end)
	-- Crossing rings: the far crossing at C (22 across), the near crossing at part 2 (26 tall, Tier 2 set piece).
	local n = if reduced then 8 else 16
	local far, near = orbitAt("SunL", 0), orbitAt("SunL", math.pi)
	local cross = {
		{ ring = newHazardRing(cast, n), at = C, c = Vector3.new(far.X, math.max(far.Y, o.Y + 11.5), far.Z), r = 11, axis = ringAxis(dir, 35) },
		{ ring = newHazardRing(cast, n), at = p2.at, c = Vector3.new(near.X, o.Y + 13.5, near.Z), r = 13, axis = ringAxis(dir, -35) },
	}
	element(cast, function(t)
		for _, x in cross do
			local grow = outBack(lin(t, x.at, x.at + 0.12))
			local fade = 1 - lin(t, x.at + 0.35, x.at + 0.7)
			if t < x.at or fade <= 0.01 then
				hideHazardRing(x.ring)
			else
				poseHazardRing(x.ring, x.c, x.axis, x.r * grow, 2.8, fade, (t - x.at) * 2.5)
			end
		end
		return t < E
	end)
	at(cast, W + 0.05, function()
		for _, name in { "SunL", "SunR" } do
			speciesBurst(cast, "ChargeGlow", { at = function()
				return CFrame.new((sunState(name, clockOf(cast))))
			end, size = 10, loopFor = math.max(0.2, R - W), color = { emissive = ART.yellow, dark = ART.dark } })
		end
	end)
	for _, x in cross do
		at(cast, x.at, function()
			atomFlash(cast, x.c, 40)
			burst(cast, "Impact", "ShockRingGround", { at = Vector3.new(x.c.X, o.Y, x.c.Z), size = 34, color = { emissive = ART.deep, dark = ART.dark } })
		end)
	end
end

-- ── F Thermal tail: the tail unwinds an S; a heat front 14 tall rolls the lane over a scorched, glowing floor ──────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	shoulderSuns(cast)
	local LANE, LEN, H = 20, 66, 14
	local S0, S1 = C, C + 0.6 -- the server sweep
	local function frontAt(t)
		return 4 + (LEN - 4) * smooth(lin(t, S0 - 0.05, S1))
	end
	local function frontPoint(x, t)
		local d = frontAt(t) + 3.5 * math.sin(math.pi * x / (LANE * 0.5) + (t - S0) * 6)
		return o + dir * d + rgt * x
	end
	-- The heat front: SoftPane panes in an S across the lane (orange fill, yellow rims, scorch base line).
	local set = paneSet(cast)
	local np = if reduced then 4 else 6
	local panes = {}
	if set then
		for i = 1, np do
			local ok, pane = pcall(Pane.Add, set, { colour = ART.orange, shell = 0.35, rimWidth = 1.1, edgeWidth = 0.5, baseWidth = 0.7 })
			if ok and pane then
				panes[i] = { pane = pane, x = -LANE * 0.5 + LANE * (i - 0.5) / np }
				if pane.fill then
					table.insert(cast.handles, pane.fill) -- law 11 fades the fill with the cast's handles
				end
			end
		end
	end
	element(cast, function(t)
		local rise = outBack(lin(t, S0 - 0.08, S0 + 0.1)) * (1 - smooth(lin(t, S1 - 0.05, S1 + 0.3)))
		for _, p in panes do
			if rise <= 0.02 then
				pcall(Pane.Hide, p.pane)
			else
				local a = p.x - LANE / np * 0.5
				local b = p.x + LANE / np * 0.5
				local pa, pb = frontPoint(a, t), frontPoint(b, t)
				local base = floorAt(cast, (pa + pb) * 0.5)
				local along = (pb - pa)
				local normal = UP:Cross(along).Unit
				if normal:Dot(dir) < 0 then
					normal = -normal
				end
				local h = H * rise * (0.9 + 0.1 * math.sin(t * 11 + p.x))
				local f = law11Factor(base, cast.floorY)
				pcall(Pane.Place, p.pane, base, normal, along.Magnitude * 1.08, h, 0.6 * f, 0.95 * f, 0.8 * f, 0.9 * f)
			end
		end
		return t < E
	end)
	-- Flame at the front's foot (soft fire class) so the heat reads hot even before the species sheet exists.
	if soft then
		local style = Soft.FlameStyle(soft, "heat", { cell = 9, colour = ART.orange })
		local pts = {}
		for i = 1, (if reduced then 3 else 6) do
			pts[i] = { tok = Soft.Flame(soft, style, "heat" .. i), x = -LANE * 0.5 + LANE * (i - 0.5) / (if reduced then 3 else 6) }
		end
		-- upper flame row (soft fire class): a second row of flame points up the front to its 14-stud top (lit smoke lobes
		-- read as a mustard gas cloud on the lime floor, Studio r02/r05: rejected)
		local haze = {}
		for i = 1, (if reduced then 3 else 6) do
			haze[i] = { tok = Soft.Flame(soft, style, "haze" .. i), x = -LANE * 0.5 + LANE * i / (if reduced then 3 else 6) - LANE / (if reduced then 3 else 6) }
		end
		element(cast, function(t)
			local a = lin(t, S0 - 0.05, S0 + 0.05) * (1 - lin(t, S1, S1 + 0.25))
			for _, p in pts do
				Soft.Place(p.tok, frontPoint(p.x, t) + UP * 3, 2.6, a)
			end
			for i, p in haze do
				local y = 8.5 + 1.2 * math.sin(t * 7 + i)
				Soft.Place(p.tok, frontPoint(p.x, t) - dir * 0.8 + UP * y, 3.0, a * 0.85)
			end
			return t < E
		end)
	end
	-- Behind it: a scorched lane strip (floor art, palette dark) with orange glowing veins (Neon pool lines, zigzag).
	local strip = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.dark)
	local nv = if reduced then 4 else 8
	local veins = {}
	local rng = rngFor(cast, 3)
	for i = 1, nv do
		local x0 = (rng:NextNumber() - 0.5) * LANE * 0.8
		local d0 = 6 + (LEN - 12) * (i - 1) / nv
		veins[i] = { h = newLine(cast, ART.orange), a = o + dir * d0 + rgt * x0, b = o + dir * (d0 + 6 + rng:NextNumber() * 4) + rgt * (x0 + (rng:NextNumber() - 0.5) * 8), d = d0 }
	end
	element(cast, function(t)
		local front = frontAt(t)
		local fade = 1 - lin(t, E - 0.4, E)
		if strip then
			if t < S0 - 0.05 or fade <= 0.01 then
				strip.CFrame = PARK
			else
				local len = math.max(0.5, front - 3)
				strip.Size = Vector3.new(LANE, 0.25, len)
				strip.CFrame = CFrame.lookAt(o + dir * (3 + len * 0.5) + UP * 0.12, o + dir * (3 + len) + UP * 0.12)
				strip.Transparency = 1 - 0.55 * fade
			end
		end
		for _, v in veins do
			local lit = if front >= v.d then fade * (0.75 + 0.25 * math.sin(t * 9 + v.d)) else 0
			poseLine(v.h, v.a + UP * 0.25, v.b + UP * 0.25, 0.35, lit)
		end
		return t < E
	end)
	at(cast, S0, function()
		speciesBurst(cast, "HeatShimmer", { at = function()
			return CFrame.new(o + dir * frontAt(clockOf(cast)))
		end, size = 48, loopFor = 0.65, color = { emissive = ART.orange, dark = ART.dark } })
		burst(cast, "Impact", "ImpactFlash", { at = o + dir * 6 + UP * 2, size = 12, color = { emissive = ART.yellow } })
	end)
end

-- ── R Split: one sun rises and splits 1 -> 2 -> 4 -> 8 over the caster; the eight pieces seek targets and burst 10
-- across where they land ────────────────────────────────────────────────────────────────────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	shoulderSuns(cast)
	local apex = o + dir * 2 + UP * 19
	local W1, W2, W3 = W + (R - W) * 0.35, W + (R - W) * 0.7, R - 0.05
	local function count(t)
		return if t < W1 then 1 elseif t < W2 then 2 elseif t < W3 then 4 else 8
	end
	local SIZE = { [1] = 10, [2] = 7.5, [4] = 5.5, [8] = 4 }
	local RING = { [1] = 0, [2] = 4, [4] = 6.5, [8] = 9 }
	local starts = { [1] = W, [2] = W1, [4] = W2, [8] = W3 }
	-- piece j's position in a stage of n: on a horizontal ring of radius RING[n] round the apex (j's group slot)
	local function slot(j, n, t)
		local g = math.floor((j - 1) / (8 / n))
		local spin = (t - W) * 1.6
		local a = (g + 0.5) / n * 2 * math.pi + spin
		return apex + (rgt * math.cos(a) + dir * math.sin(a) * 0.6 + UP * math.sin(a) * 0.35) * RING[n]
	end
	-- targets: enemies in the F-M fan, nearest first, round-robin; else spread fan points
	local found = enemiesInFan(cast, o, dir, 32, 70)
	local targets = {}
	for j = 1, 8 do
		if #found > 0 then
			targets[j] = found[(j - 1) % #found + 1].pos
		else
			local a = -60 + 120 * (j - 0.5) / 8
			targets[j] = floorAt(cast, o + turnFlat(dir, a) * (14 + 12 * ((j * 3) % 4) / 3))
		end
	end
	local pieces = {}
	for j = 1, 8 do
		pieces[j] = { orb = newOrb(cast, { size = 3, core = 0.7, coreOff = 0.1, glow = 3.4, hero = j <= 2 }), trail = newLine(cast, ART.yellow),
			ring = if (not reduced or j % 2 == 1) then newHazardRing(cast, if reduced then 4 else 8) else nil }
	end
	local function piecePos(j, t)
		if t < R then
			local n = count(t)
			local s0 = starts[n]
			local sep = smooth(lin(t, s0, s0 + 0.14))
			local parentN = if n == 1 then 1 else n // 2
			local from = if n == 1 then sunPos(cast, "SunR", t) else slot(j, parentN, t)
			local to = slot(j, n, t)
			if n == 1 then
				return from:Lerp(to, smooth(lin(t, W, W + (W1 - W) * 0.8))), 1.8 + (SIZE[1] - 1.8) * smooth(lin(t, W, W1 - 0.05))
			end
			return from:Lerp(to, sep), SIZE[parentN] + (SIZE[n] - SIZE[parentN]) * sep
		end
		local s = slot(j, 8, R)
		local u = lin(t, R, C)
		local T = targets[j] + UP * 1.5
		return bezier(s, (s + T) * 0.5 + UP * 9, T, u * u), 4
	end
	element(cast, function(t)
		cast.sunOverride.SunR = t >= W and t < E - 0.3
		local a = lin(t, W - 0.02, W + 0.08)
		for j, p in pieces do
			local n = count(t)
			if not (t >= W and t < C) then
				hideOrb(p.orb)
				hide(p.trail)
			else
				-- before the eight split, pieces in the same group share a position (drawn as one)
				local first = t >= R or (j - 1) % (8 // n) == 0
				local pos, s = piecePos(j, t)
				if first then
					placeOrb(cast, p.orb, pos, s, a, a)
				else
					hideOrb(p.orb)
				end
				if t >= R then
					local back = piecePos(j, math.max(R, t - 0.07))
					poseLine(p.trail, back, pos, 0.45, 0.9)
				else
					hide(p.trail)
				end
			end
		end
		-- landing bursts: each piece swells to 10 across and a flat hazard ring of radius 5 marks the burst
		for j, p in pieces do
			local T = targets[j]
			local sw = outBack(lin(t, C, C + 0.1))
			local f = 1 - lin(t, C + 0.12, C + 0.45)
			if t >= C and f > 0.01 then
				placeOrb(cast, p.orb, T + UP * 2, 10 * sw, 0.85 * f, f)
				poseHazardRing(p.ring, T + UP * 0.3, UP, 5 * sw, 0.7, f, (t - C) * 2)
			else
				if t >= C then
					hideOrb(p.orb)
				end
				hideHazardRing(p.ring)
			end
		end
		return t < E
	end)
	-- landing fire puffs (soft hero mass on each 10-across burst): two hot lobes per landing, orange over yellow
	if soft then
		local puffs = {}
		for j = 1, 8 do
			if not reduced or j % 2 == 1 then
				table.insert(puffs, { j = j, a = Soft.Lobe(soft, ART.orange, true), b = Soft.Lobe(soft, ART.yellow, true) })
			end
		end
		element(cast, function(t)
			local g = outBack(lin(t, C, C + 0.12))
			local f = (1 - lin(t, C + 0.2, C + 0.6))
			local a = if t < C then 0 else f
			for _, p in puffs do
				local T = targets[p.j]
				Soft.Place(p.a, T + UP * (2.5 + 1.5 * lin(t, C, C + 0.6)), 3.2 * g, a * 0.85)
				Soft.Place(p.b, T + UP * 1.6, 2.2 * g, a)
			end
			return t < E
		end)
	end
	for _, ts in { W1, W2, W3 } do
		at(cast, ts, function()
			atomFlash(cast, apex, 14, ART.hot)
		end)
	end
	at(cast, C, function()
		for j = 1, 8 do
			if not reduced or j % 2 == 1 then
				atomFlash(cast, targets[j] + UP * 2, 22)
			end
		end
	end)
end

-- ── Q Fission bloom: the suns fuse over its back; the point streaks to ground zero 60 ahead; a fireball climbs into a
-- mushroom cloud 70 tall with a dust ring racing out; every charge detonates in the ring's wake; scorched sky ────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.55 }
	local GZ = (p1.footprint and p1.footprint.origin) or (o + dir * 60)
	GZ = Vector3.new(GZ.X, cast.floorY, GZ.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	cast.sunOverride = { SunL = true, SunR = true }
	local RING0, RING1 = 6, 46
	cast.qRing = { centre = GZ, from = p2.at - 0.05, to = p2.at + 0.85, r0 = RING0, r1 = RING1 }

	-- Sky (Tier 4): scorched: darker, orange-red grade, contrast up from the touch to the tail (SkySetPiece, one per
	-- client; never Lighting.ExposureCompensation).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local scorch = smooth(lin(t, C + 0.25, C + 1.0)) * (1 - smooth(lin(t, E - 0.8, E - 0.05)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.4 * scorch) },
			ColorCorrection = { Contrast = 0.12 * scorch, Saturation = 0.08 * scorch,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 200, 160), scorch) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- Wind-up: the two suns spiral together over its back and touch at R.
	local function back(t)
		local a, b = sunPos(cast, "SunL", t), sunPos(cast, "SunR", t)
		return (a + b) * 0.5 + UP * (3 + 4 * smooth(lin(t, W, R)))
	end
	local suns = { newOrb(cast, { size = 3, core = 0.6, coreOff = 0.15, glow = 3.4, hero = true }),
		newOrb(cast, { size = 3, core = 0.6, coreOff = 0.15, glow = 3.4, hero = true }) }
	local fused = newOrb(cast, { size = 4, core = 0.8, coreOff = 0.1, glow = 3.6, hero = true })
	local spiralTrail = {}
	for i = 1, (if reduced then 4 else 8) do
		spiralTrail[i] = newLine(cast, ART.orange)
	end
	local function spiral(i, t)
		local u = lin(t, W, R)
		local ang_ = 2 * math.pi * 3 * u ^ 1.6 + (i - 1) * math.pi
		local r = 4 * (1 - u ^ 1.3)
		local c = back(t)
		return c + (rgt * math.cos(ang_) + dir * math.sin(ang_)) * r + UP * (0.6 * math.sin(ang_ * 0.5))
	end
	element(cast, function(t)
		local a = lin(t, W - 0.02, W + 0.1)
		for i, orb in suns do
			if t < W or t >= R then
				hideOrb(orb)
			else
				placeOrb(cast, orb, spiral(i, t), 3 + 1.2 * lin(t, W, R), a, a)
			end
		end
		-- the trail: each sun's last few positions (spiral ribbons over its back)
		local half = #spiralTrail // 2
		for i, h in spiralTrail do
			local which = if i <= half then 1 else 2
			local step = (i - 1) % half
			local t0 = t - step * 0.05
			local t1 = t - (step + 1) * 0.05
			if t < W + 0.1 or t >= R then
				hide(h)
			else
				poseLine(h, spiral(which, math.max(W, t1)), spiral(which, math.max(W, t0)), 0.5 * (1 - step / half), 0.85 * a)
			end
		end
		return t < E
	end)
	-- R..C: the fused point streaks on a low arc to ground zero (orb + a SoftLine streak behind it).
	local streakSet = lineSet(cast)
	local streak
	if streakSet then
		local okB, b = pcall(Line.Bolt, streakSet, { width = 4, body = 1.2, forks = 0 })
		streak = okB and b or nil
	end
	local function fusedPos(t)
		local s = back(R)
		local T = GZ + UP * 6
		return bezier(s, (s + T) * 0.5 + UP * 12, T, smooth(lin(t, R, C)))
	end
	element(cast, function(t)
		if t < R - 0.04 or t >= C + 0.05 then
			hideOrb(fused)
			if streak then
				pcall(Line.Hide, streak)
			end
			return t < E
		end
		local p = fusedPos(t)
		placeOrb(cast, fused, p, 4 + 2 * spike(t, R, 0.03, 0.15), 1, 1)
		if streak and t >= R then
			pcall(Line.Pose, streak, fusedPos(math.max(R, t - 0.08)), p, { alpha = 0.9, width = 4, body = 1.2, amp = 0.3, t = t })
		end
		return true
	end)

	-- The cloud: cap centre and radius over time (identity beat at C+0.9: centre 24, radius 12, top ~33, in frame).
	local function capY(t)
		return 6 + 18 * smooth(lin(t, C, C + 0.9)) + 32 * smooth(lin(t, C + 0.9, C + 2.6))
	end
	local function capR(t)
		return 6 + 12 * smooth(lin(t, C + 0.1, C + 0.9)) + 10 * smooth(lin(t, C + 0.9, C + 2.6))
	end
	local function drift(t)
		return rgt * (2 * math.max(0, t - C))
	end
	local function cloudFade(t)
		return 1 - smooth(lin(t, E - 0.7, E - 0.05))
	end
	-- The fireball: grows 4 -> 22 across in 0.35 s, climbs with the cap, cools yellow -> orange -> red, then stays as
	-- the cap's glowing heart.
	local ball = newOrb(cast, { size = 22, core = 0.72, coreOff = 0.1, glow = 3.2, hero = true })
	element(cast, function(t)
		if t < C then
			hideOrb(ball)
			return t < E
		end
		local g = smooth(lin(t, C, C + 0.35))
		local d = 11 + 11 * g - 6 * smooth(lin(t, C + 0.9, C + 2.0))
		local cool = lin(t, C, C + 1.4)
		local col = if cool < 0.5 then ART.yellow:Lerp(ART.orange, cool * 2) else ART.orange:Lerp(ART.red, (cool - 0.5) * 2)
		local a = (1 - 0.45 * lin(t, C + 0.9, C + 1.6)) * cloudFade(t) * (0.9 + 0.1 * math.sin(t * 7))
		placeOrb(cast, ball, GZ + drift(t) + UP * capY(t), d, a, a * (1 - 0.25 * cool), col)
		return t < E
	end)
	-- The white-hot heart at the contact (three values: a small core inside the yellow fireball, gone by C+0.45; the held
	-- frame's white is this core, never a pale hero).
	local heart = newOrb(cast, { size = 13, core = 0.85, coreOff = 0.05, glow = 1.8, hero = true })
	element(cast, function(t)
		local f = spike(t, C - 0.03, 0.03, 0.5)
		if f <= 0.01 then
			hideOrb(heart)
		else
			placeOrb(cast, heart, GZ + drift(t) + UP * (capY(t) + 4) - dir * 8, 13 * (0.75 + 0.25 * f), f, f, ART.hot) -- on the fireball's camera face, over the crowd
		end
		return t < E
	end)
	-- Cores: the cap's dark heart (BoulderRound, soot) and the stem's hazard-black core (BoulderRound column).
	local capCore = mesh(cast, "BoulderRound", ART.soot, Enum.Material.SmoothPlastic, Vector3.new(4, 2, 4))
	local stemCore = mesh(cast, "BoulderRound", ART.black, Enum.Material.SmoothPlastic, Vector3.new(4, 4, 4))
	element(cast, function(t)
		local show = lin(t, C + 0.37, C + 0.6) * cloudFade(t)
		if capCore then
			if show <= 0.01 then
				hide(capCore)
			else
				local r = capR(t)
				capCore:SetSize(Vector3.new(r * 1.1, r * 0.55, r * 1.1))
				capCore:PivotTo(CFrame.new(GZ + drift(t) + UP * (capY(t) + r * 0.05)))
				capCore:SetTransparency(1 - show)
			end
		end
		if stemCore then
			local top = capY(t) - capR(t) * 0.4
			if show <= 0.01 or top < 3 then
				hide(stemCore)
			else
				local w = 3 + 1.5 * lin(t, C + 0.9, C + 2.6)
				-- the stem leans with the drift: from ground zero up to under the cap
				local a_, b_ = GZ + UP * 0.5, GZ + drift(t) * 0.7 + UP * top
				stemCore:SetSize(Vector3.new(w, (b_ - a_).Magnitude, w))
				stemCore:PivotTo(CFrame.lookAt((a_ + b_) * 0.5, b_) * CFrame.Angles(-math.pi / 2, 0, 0))
				stemCore:SetTransparency(1 - show)
			end
		end
		return t < E
	end)
	-- The cloud volume (soft hero): cap torus lobes (orange body, red rim, soot underside), hot folds inside (EmberFold,
	-- yellow-orange), the stem column (smoke + fire at Full) over the hazard-black core above.
	if soft then
		local nCap = if reduced then 8 else 14
		local capLobes, rimLobes, underLobes, hotLobes = {}, {}, {}, {}
		for i = 1, nCap do
			capLobes[i] = { tok = Soft.Lobe(soft, ART.orange), a = (i - 1) / nCap * 2 * math.pi }
		end
		if not reduced then
			for i = 1, 6 do
				rimLobes[i] = { tok = Soft.Lobe(soft, ART.red), a = (i - 0.5) / 6 * 2 * math.pi }
			end
		end
		for i = 1, (if reduced then 4 else 6) do
			underLobes[i] = { tok = Soft.Lobe(soft, ART.soot), a = (i - 0.5) / (if reduced then 4 else 6) * 2 * math.pi }
		end
		for i = 1, (if reduced then 3 else 6) do
			hotLobes[i] = { tok = Soft.Lobe(soft, ART.yellow, true), a = (i - 1) / (if reduced then 3 else 6) * 2 * math.pi }
		end
		Soft.Reserve(soft, ART.orange, 6)
		Soft.Reserve(soft, ART.soot, 4)
		local col = Soft.Column(soft, { base = GZ, height = 10, width = 9, smoke = ART.soot, fire = if reduced then nil else ART.orange,
			key = "stem", points = if reduced then 3 else 5 })
		element(cast, function(t)
			local show = lin(t, C + 0.25, C + 0.5) * cloudFade(t)
			local cy, r = capY(t), capR(t)
			local c = GZ + drift(t) + UP * cy
			local roll = (t - C) * 0.8
			for _, l in capLobes do
				local a = l.a + roll
				local p = c + (rgt * math.cos(a) + dir * math.sin(a)) * (r * 0.72) + UP * (r * 0.12 * math.sin(a * 2 + t))
				Soft.Place(l.tok, p, r * 0.5, show)
			end
			for _, l in rimLobes do
				local a = l.a - roll * 0.7
				local p = c + (rgt * math.cos(a) + dir * math.sin(a)) * (r * 0.95) + UP * (r * 0.32)
				Soft.Place(l.tok, p, r * 0.36, show)
			end
			for _, l in underLobes do
				local a = l.a + roll * 0.5
				local p = c + (rgt * math.cos(a) + dir * math.sin(a)) * (r * 0.55) - UP * (r * 0.38)
				Soft.Place(l.tok, p, r * 0.4, show * 0.9)
			end
			local glow = 0.75 + 0.25 * math.sin(t * 5)
			for _, l in hotLobes do
				local a = l.a - roll
				local p = c + (rgt * math.cos(a) + dir * math.sin(a)) * (r * 0.42)
				Soft.Place(l.tok, p, r * 0.34, show * glow)
			end
			-- the stem: from ground zero to under the cap, widening as it climbs
			local top = cy - r * 0.35
			col.base = GZ + drift(t) * 0.35
			col.h = math.max(4, top)
			col.w = 7 + 4 * lin(t, C + 0.9, C + 2.6)
			local grow = smooth(lin(t, C + 0.3, C + 0.9))
			Soft.ColumnStep(col, grow, lin(t, C + 0.3, C + 0.45) * cloudFade(t), lin(t, C + 0.3, C + 0.6) * (1 - lin(t, C + 2.0, C + 2.8)), nil)
			return t < E
		end)
	end
	-- Ground zero: a hazard-black scorch disc (floor art) and a hazard-striped collar round the stem's foot.
	local disc = ownPart(cast, "disc", Enum.Material.SmoothPlastic, ART.black)
	local collar = newHazardRing(cast, if reduced then 8 else 16)
	element(cast, function(t)
		local g = smooth(lin(t, C, C + 0.6)) * (1 - lin(t, E - 0.4, E))
		if disc then
			if g <= 0.01 then
				disc.CFrame = PARK
			else
				disc.Size = Vector3.new(0.3, 36 * g, 36 * g)
				disc.CFrame = CFrame.new(GZ + UP * 0.15) * CFrame.Angles(0, 0, math.pi / 2)
				disc.Transparency = 1 - 0.7 * g
			end
		end
		local cg = outBack(lin(t, C + 0.15, C + 0.4)) * cloudFade(t)
		if cg <= 0.01 then
			hideHazardRing(collar)
		else
			poseHazardRing(collar, GZ + drift(t) * 0.35 + UP * 0.8, UP, 8 * cg, 1.6, cg, (t - C) * 0.6)
		end
		return t < E
	end)
	-- The dust ring (part 2): soft dust lobes on a circle racing out from 6 to 46 over a dark ridge core (ArcSegment).
	local ridge = newHazardRing(cast, if reduced then 8 else 16, { ART.dark, ART.soot })
	local function ringR(t)
		local u = lin(t, cast.qRing.from, cast.qRing.to)
		return RING0 + (RING1 - RING0) * (1 - (1 - u) ^ 2), u
	end
	element(cast, function(t)
		local r, u = ringR(t)
		local a = if t < cast.qRing.from then 0 else (1 - smooth(lin(u, 0.7, 1))) * (1 - lin(t, E - 0.4, E))
		if a <= 0.01 then
			hideHazardRing(ridge)
		else
			poseHazardRing(ridge, GZ + UP * 0.6, UP, r, 1.8 + 1.2 * (1 - u), a, 0)
		end
		return t < E
	end)
	if soft then
		local nr = if reduced then 10 else 20
		local dust = {}
		for i = 1, nr do
			dust[i] = { tok = Soft.Lobe(soft, ART.grey), a = (i - 0.5) / nr * 2 * math.pi }
		end
		Soft.Reserve(soft, ART.grey, 3)
		element(cast, function(t)
			local r, u = ringR(t)
			local a = if t < cast.qRing.from then 0 else (1 - smooth(lin(u, 0.75, 1))) * 0.9
			for _, l in dust do
				local p = GZ + (rgt * math.cos(l.a) + dir * math.sin(l.a)) * r + UP * (1.8 + 1.2 * u)
				Soft.Place(l.tok, p, 2.6 + 1.6 * u, a)
			end
			return t < E
		end)
	end
	-- Niagara: the fusing glow at the touch (source), the fireball bloom and floor flash (contact), the dust ring and
	-- skirt (decay).
	at(cast, R - 0.02, function()
		-- the touch: our own flash is radiation yellow and smaller behind Reduce flashes (the white frame is the Director's)
		if reduceFlashes() then
			atomFlash(cast, back(R), 14, ART.yellow)
		else
			atomFlash(cast, back(R), 22, ART.hot)
		end
	end)
	at(cast, C, function()
		speciesBurst(cast, "FireballBloom", { at = GZ + UP * 12, size = 64, color = { emissive = ART.yellow, dark = ART.soot } },
			{ "Impact", "ImpactFlash" })
		burst(cast, "Impact", "ShockRingGround", { at = GZ, size = 40, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, p2.at, function()
		speciesBurst(cast, "DustRing", { at = GZ, size = 96, color = { emissive = ART.orange, dark = ART.grey } }, { "Impact", "DustSkirt" })
		burst(cast, "Impact", "DustSkirt", { at = GZ, size = 70, color = { dark = ART.dark, emissive = ART.grey } })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Hook: charges and bursts (module registry, drawn on server time outside any one cast)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- A pseudo cast owns the registry's pool meshes and orbs (VfxMeshPool castId "E03Charges"); its law 11 pass runs in
-- stepCharges with each entry's own floor.
local REG = { id = "E03Charges", k = { tailUntil = math.huge }, handles = {}, own = {}, ownCount = 0, elements = {}, events = {},
	floorY = 0, casterKind = "pet", dir = -Vector3.zAxis }
local glyphFree, burstFree = {}, {}
local burstSeq = 0

local function newGlyph()
	local now = serverNow()
	while #glyphFree > 0 do
		local g = table.remove(glyphFree)
		if now - g.made < 100 then
			return g -- pool meshes carry a 120 s leak guard: an older glyph is dropped, not reused
		end
	end
	return { orb = newOrb(REG, { size = 1.3, core = 0.7, coreOff = 0.1, glow = 3.0 }), ring = newHazardRing(REG, 4), made = now }
end

local function dropCue(key)
	local e = cues[key]
	if not e then
		return
	end
	cues[key] = nil
	if e.kind == "charge" then
		hideOrb(e.g.orb)
		hideHazardRing(e.g.ring)
		stopFlip(e.flip)
		table.insert(glyphFree, e.g)
	else
		hideOrb(e.b.orb)
		hideHazardRing(e.b.ring)
		table.insert(burstFree, e.b)
	end
end

local function addCharge(enemyId, untilAt)
	if enemyId == nil then
		return
	end
	local key = "c:" .. tostring(enemyId)
	local e = cues[key]
	if e then
		e.untilAt = math.max(e.untilAt, untilAt)
		return
	end
	e = { kind = "charge", id = tostring(enemyId), untilAt = untilAt, g = newGlyph(), born = serverNow() }
	cues[key] = e
	stats.charges += 1
end

-- When a Q cast's dust ring passes `pos` (server time), or nil.
local function ringPass(castId, pos)
	local cast = casts[castId]
	local q = cast and cast.qRing
	if not q then
		return nil
	end
	local d = Vector3.new(pos.X - q.centre.X, 0, pos.Z - q.centre.Z).Magnitude
	if d <= q.r0 then
		return 0
	end
	-- invert r = r0 + (r1 - r0) (1 - (1 - u)^2)
	local x = math.clamp((d - q.r0) / (q.r1 - q.r0), 0, 1)
	local u = 1 - math.sqrt(1 - x)
	local castT = q.from + u * (q.to - q.from)
	return math.max(0, castT - clockOf(cast))
end

local function addBurst(pos, radius, delay)
	burstSeq += 1
	local now = serverNow()
	local b
	while #burstFree > 0 and not b do
		local x = table.remove(burstFree)
		if now - x.made < 100 then
			b = x
		end
	end
	b = b or { orb = newOrb(REG, { size = 10, core = 0.6, coreOff = 0.1, glow = 3.2, hero = true }), ring = newHazardRing(REG, 8), made = now }
	cues["b:" .. burstSeq] = { kind = "burst", pos = pos, radius = radius or 10, startAt = serverNow() + (delay or 0), b = b, flashed = false }
	stats.bursts += 1
end

-- The op's Mark CastVerbs (phase "fission", key "Fission"): new charges and bursts.
local function onMark(payload)
	local now = serverNow()
	for _, target in payload.targets or {} do
		if type(target) == "table" and target.enemyId == nil and target.phase == "fission" and target.key == "Fission" then
			local pos = (typeof(target.from) == "Vector3" and target.from) or (typeof(target.to) == "Vector3" and target.to) or nil
			if target.chargeOf ~= nil then
				addCharge(target.chargeOf, (type(target.expiresAt) == "number" and target.expiresAt) or (now + 6))
			elseif target.burstOf ~= nil then
				local key = "c:" .. tostring(target.burstOf)
				if cues[key] then
					local e = cues[key]
					e.untilAt = math.min(e.untilAt, now + 0.05)
				end
				if pos then
					local delay = (target.depth or 0) * 0.08 + (ringPass(payload.castId, pos) or 0)
					addBurst(pos, target.radius, delay)
				end
			end
		end
	end
end

-- Charges the cast's acceptance reports (abilityKit.hook.fission.charged = { [id] = expiresAt }): glyphs this client
-- missed (joined late) appear.
local function readCharges(cast)
	local info = cast.fission
	if type(info) ~= "table" or type(info.charged) ~= "table" then
		return
	end
	for id, untilAt in info.charged do
		if type(untilAt) == "number" then
			addCharge(id, untilAt)
		end
	end
end

local function stepCharges()
	local now = serverNow()
	local keys = {}
	for key in cues do
		table.insert(keys, key)
	end
	for _, key in keys do
		local e = cues[key]
		if e.kind == "charge" then
			local model = findEnemy(e.id)
			if not model or now >= e.untilAt then
				dropCue(key)
				continue
			end
			local p, ext = enemyTop(model)
			local foot = p.Y - ext.Y * 0.5
			local pos = p + UP * (ext.Y * 0.5 + 2)
			e.pos = pos
			REG.floorY = foot
			local born = lin(now, e.born, e.born + 0.15)
			local a = born * (1 - lin(now, e.untilAt - 0.3, e.untilAt))
			placeOrb(REG, e.g.orb, pos, 1.3 * (1 + 0.18 * math.sin(now * 8)), a, a)
			poseHazardRing(e.g.ring, pos, (UP + Vector3.new(0.3, 0, 0.2)).Unit, 1.5, 0.35, a, now * 3)
			if not e.flip and Library[SPECIES_LIB] and Library[SPECIES_LIB].ChargeGlow then
				e.flip = speciesBurst(REG, "ChargeGlow", { at = function()
					return CFrame.new(e.pos or pos)
				end, size = 6, loopFor = math.max(0.3, e.untilAt - now), color = { emissive = ART.yellow, dark = ART.dark } })
			end
		else
			local t = now - e.startAt
			if t < 0 then
				continue
			end
			if t > 0.55 then
				dropCue(key)
				continue
			end
			REG.floorY = e.pos.Y
			if not e.flashed then
				e.flashed = true
				atomFlash(REG, e.pos + UP * 2, 22)
			end
			local sw = outBack(lin(t, 0, 0.12))
			local f = 1 - lin(t, 0.14, 0.5)
			placeOrb(REG, e.b.orb, e.pos + UP * 2.5, 2 * e.radius * 0.55 * sw, 0.8 * f, f)
			-- the burst edge stands at its damage radius from the first frame (lead, 11 Dec: legible on the first damaging frame)
			poseHazardRing(e.b.ring, e.pos + UP * 0.3, UP, e.radius * (0.94 + 0.06 * sw), 0.8, f, t * 2)
		end
	end
	-- law 11 on the registry's pool meshes (each entry placed with its own floor above)
	for i = #REG.handles, 1, -1 do
		local h = REG.handles[i]
		if h.released then
			table.remove(REG.handles, i)
		else
			law11Handle(h, REG.floorY)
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
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	if cast.orbSet then
		pcall(Orb.End, cast.orbSet)
		cast.orbSet = nil
	end
	if cast.paneSet then
		pcall(Pane.End, cast.paneSet)
		cast.paneSet = nil
	end
	if cast.lineSet then
		pcall(Line.End, cast.lineSet)
		cast.lineSet = nil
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
	local fission = type(hook.fission) == "table" and hook.fission or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		fission = fission,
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
	local okS, errS = pcall(readCharges, cast) -- glyphs for the caster's live charges this client missed (hook.fission)
	if not okS then
		warn("[E03] charges: " .. tostring(errS))
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[E03] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[E03] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E03] element: " .. tostring(alive))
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
	local okS, errS = pcall(stepCharges)
	if not okS then
		warn("[E03] charges: " .. tostring(errS))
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
		-- the fission op's charge and burst targets (any caster's: a charge outlives its cast)
		local ok, err = pcall(onMark, payload)
		if not ok then
			warn("[E03] mark: " .. tostring(err))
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

local MESHES = { "ArcSegment", "BoulderRound", "BeamCylinder", "SphereShell", "GlassPane" }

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
	-- body belongs to the universal avatar cast clip: E03 writes no avatar joints; its suns ride the hand.
	RunService:BindToRenderStep("FissionCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
		-- Flip.Preload errors on the first unknown entry and preloads nothing, so list only the species
		-- effects the generated module carries (DustRing is unbaked; its Impact/DustSkirt fallback is listed).
		local list = { { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" } }
		for _, effect in { "AtomFlash", "HeatShimmer", "FireballBloom", "DustRing", "ChargeGlow" } do
			if Library[SPECIES_LIB] and Library[SPECIES_LIB][effect] then
				table.insert(list, { SPECIES_LIB, effect })
			end
		end
		pcall(Flip.Preload, list)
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("FissionNewtStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FissionNewtStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E03 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E03 companion" }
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
