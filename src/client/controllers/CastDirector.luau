--!nonstrict
-- Cast Director: the shared client spectacle stack for migrated pet ability casts.
--
-- Spec: reference-analysis/build/production/pet-ability-overhaul.md ("The spectacle stack",
-- "Who sees what", "Comfort and reduced effects", "Per-cast budget"). Seams:
-- reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md, package 1.
--
-- A migrated move picks a juice tier (Light, Medium, Heavy, Ultimate) and passes clocks,
-- positions and its palette. The Director adds the layers every move shares: caster aura flare,
-- world dim, impact frame, hit-stop, camera shake, field-of-view punch, light, shockwave rings and
-- dust skirt, audio envelope hooks and the Ultimate move-name banner. Ground marks, debris and
-- enemy reactions belong to package 5; shared meshes to package 3; Niagara flipbooks to package
-- 4. All four are optional requires with a native stand-in, so the Director runs alone.
--
-- The director handles kit casts in all environments. The three effect
-- controllers call Event() only for casts whose CastAccepted payload carries an abilityKit table
-- (version 1). The existing kit field stays the species string on every cast; see Wants().
--
--   local handle = CastDirector.Begin(spec)
--   -- spec = { castId, speciesId, slot, tier, moveName, casterModel, socket, -- socket(): CFrame, read every frame
--   --          origin, direction, footprint, windupAt, releaseAt, contactAt, tailUntil, palette,
--   --          caster = { kind = "avatar" | "pet", userId, teamSlot }?, finisher?, token?, archetype? }
--   handle:Release()                       -- at releaseAt (auto at releaseAt if never called)
--   handle:Contact(points, targets, opts?) -- on the authoritative hit result; opts.phase marks a Q phase
--   handle:End()                           -- at tailUntil (auto) or on cancel; frees everything at once
--   CastDirector.Quality(castId)           -- "Full" or "Reduced" under the three-Full-casts rule
--   CastDirector.ReduceFlashes()           -- the setting, defaulting to the OS reduced-motion flag
--   CastDirector.Clock(castId)             -- the cast's effect clock: server time less hit-stop
--
-- Owner switches (ReplicatedStorage attributes; absent means on): CastDirectorImpactFrames,
-- CastDirectorWorldDim, CastDirectorBanner. Reduce flashes overrides the first two per player.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Sound = require(script.Parent.Parent.feedback.Sound)
local CastAudio = require(ReplicatedStorage.Shared.Pets.CastSoundPalettes)
CastAudio.Register(Sound)
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")
local Workspace = game:GetService("Workspace")

local Settings = require(script.Parent.Parent:WaitForChild("feedback"):WaitForChild("Settings"))
local Combat = require(script.Parent.BatCombatController)
local Pets = require(script.Parent.PetController)

local CastDirector = {}
local Handle = {}
Handle.__index = Handle

local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- ── The spectacle stack, one row per juice tier (design table, 60 fps) ──────────────────────────
local TIERS = {
	Light = {
		name = "Light", rank = 1,
		aura = 0.18, auraFinisherOnly = true, windLines = 4, moteRate = 30,
		dim = 0, skyTint = false, impactFrames = 0, phaseFrames = 0,
		hitStop = 0.040, hitStopFinisherOnly = true,
		shake = 0.15, shakeTime = 0.22, fov = 0, fovTime = 0,
		lights = 1, glow = false, lightRange = 40, lightBrightness = 6,
		rings = 1, ringsFinisherOnly = true, ringLife = 0.45, ringWall = 1.6, dustCount = 10,
		debris = 0, crater = false, mark = 0,
		audioRiser = false, audioThump = false, audioTail = false, audioSting = false, volume = 0.55,
		banner = false,
		defaultWindup = 0.15, defaultTravel = 0.05, defaultTail = 0.45,
	},
	Medium = {
		name = "Medium", rank = 2,
		aura = 0.20, auraFinisherOnly = false, windLines = 6, moteRate = 40,
		dim = 0, skyTint = false, impactFrames = 0, phaseFrames = 0,
		hitStop = 0.050, hitStopFinisherOnly = false,
		shake = 0.30, shakeTime = 0.30, fov = 4, fovTime = 0.35,
		lights = 1, glow = false, lightRange = 46, lightBrightness = 7,
		rings = 1, ringsFinisherOnly = false, ringLife = 0.6, ringWall = 2.4, dustCount = 16,
		debris = 6, crater = false, mark = 1.5,
		audioRiser = true, audioThump = true, audioTail = true, audioSting = false, volume = 0.75,
		banner = false,
		defaultWindup = 0.35, defaultTravel = 0.15, defaultTail = 1.0,
	},
	Heavy = {
		name = "Heavy", rank = 3,
		aura = 0.35, auraFinisherOnly = false, windLines = 8, moteRate = 55,
		dim = -0.3, skyTint = false, impactFrames = 2, phaseFrames = 0,
		hitStop = 0.070, hitStopFinisherOnly = false,
		shake = 0.60, shakeTime = 0.45, fov = 8, fovTime = 0.45,
		lights = 2, glow = false, lightRange = 54, lightBrightness = 8.5,
		rings = 2, ringsFinisherOnly = false, ringLife = 0.8, ringWall = 3.4, dustCount = 20,
		debris = 14, crater = false, mark = 3,
		audioRiser = true, audioThump = true, audioTail = true, audioSting = false, volume = 1,
		banner = false,
		defaultWindup = 0.6, defaultTravel = 0.2, defaultTail = 1.6,
	},
	Ultimate = {
		name = "Ultimate", rank = 4,
		aura = { 0.6, 1.2 }, auraFinisherOnly = false, windLines = 10, moteRate = 70,
		dim = -0.6, skyTint = true, impactFrames = 3, phaseFrames = 1,
		hitStop = 0.090, hitStopFinisherOnly = false,
		shake = 1.0, shakeTime = 0.75, fov = 14, fovTime = 0.6,
		lights = 2, glow = true, lightRange = 60, lightBrightness = 10,
		rings = 3, ringsFinisherOnly = false, ringLife = 1.0, ringWall = 4.6, dustCount = 24,
		debris = 30, crater = true, mark = 5,
		audioRiser = true, audioThump = true, audioTail = true, audioSting = true, volume = 1.15,
		banner = true,
		defaultWindup = 1.2, defaultTravel = 0.35, defaultTail = 3.0,
	},
}
CastDirector.Tiers = TIERS
local SLOT_TIER = { M1 = "Light", F = "Medium", R = "Medium", E = "Heavy", Q = "Ultimate" }
local LEGACY_SLOT = { "M1", "E", "F", "R", "Q" } -- today's numeric slots (keyboard map in BatCombatController)

-- ── Per-cast budget (design table) ───────────────────────────────────────────────────────────────
local CAPS = {
	Full = { parts = 120, emitters = 24, particles = 600, particlesMobile = 200, beams = 40, lights = 2, highlights = 12 },
	Reduced = { parts = 50, emitters = 8, particles = 250, particlesMobile = 90, beams = 14, lights = 1, highlights = 6 },
}
local KINDS = { "parts", "emitters", "particles", "beams", "lights", "highlights" }
local HIGHLIGHT_GLOBAL_CAP = 255
local MAX_FULL = 3
local OTHER_FULL_RADIUS = 90
local PET_SHAKE_SCALE = 0.35
local Q_STAGGER = 1.2
local Q_STAGGER_DEFER = 0.6 -- a pet Q's camera peak may slip this far; later than that it is dropped
local FLASH_MIN_GAP = 1 / 3 + 0.005 -- full-screen brightness changes at most three per second
local CONTACT_GRACE = 0.12 -- a miss still lands its camera response this long after contactAt
local CONTACT_LIGHT_BRIGHTNESS = 6 -- contact flash ceiling on every tier (Phase 2 review)
local MAX_LIFETIME = 15
local SHAKE_LIMIT = 1.25

-- Footprint tokens in studs (design "Footprint tokens"), used when package 2's FootprintTokens is absent.
local TOKENS = {
	["L-S"] = { kind = "lane", width = 16, length = 50 },
	["L-M"] = { kind = "lane", width = 20, length = 70 },
	["L-L"] = { kind = "lane", width = 26, length = 95 },
	["L-XL"] = { kind = "lane", width = 34, length = 130 },
	["D-S"] = { kind = "disc", radius = 16 },
	["D-M"] = { kind = "disc", radius = 22 },
	["D-L"] = { kind = "disc", radius = 30 },
	["D-XL"] = { kind = "disc", radius = 40 },
	["F-S"] = { kind = "fan", angle = 120, radius = 24 },
	["F-M"] = { kind = "fan", angle = 140, radius = 32 },
	["F-L"] = { kind = "fan", angle = 160, radius = 42 },
	RING = { kind = "ring", inner = 10, outer = 22 },
	MULTI = { kind = "disc", radius = 22 },
	PATH = { kind = "lane", width = 20, length = 70 },
}

-- Built-in engine textures for the native stand-ins (packages 3 and 4 replace them).
local TEX = {
	shock = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	core = "rbxasset://textures/particles/explosion01_core_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
	spark = "rbxasset://textures/particles/sparkles_main.dds",
}

local phaseVolume = { Riser = 0.58, Crack = 0.75, Thump = 0.88, Tail = 0.60, Sting = 0.76 }

local DEFAULT_PALETTE = {
	core = Color3.fromRGB(255, 252, 240),
	saturated = Color3.fromRGB(96, 196, 255),
	dark = Color3.fromRGB(18, 24, 44),
	complement = Color3.fromRGB(255, 160, 72),
}

-- Names asked of the optional libraries. Packages 3 and 4 may publish other names; edit here.
-- Package 3 MeshKit names: ShockDisc is the floor band with a raised crest, RingWall the upright band.
local MESH_NAMES = { ring = "ShockDisc", wall = "RingWall" }
local FLIPBOOK_NAMES = { dust = { "Impact", "DustSkirt" }, motes = { "Energy", "ChargeMotes" } }

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local logs, logOrder = {}, {}
local serial = 0
local started = false
local frozenAt, frozenClock = nil, nil
local frozenTotal = 0
local highlightsLive = 0
local lastFlashAt = -math.huge
local lastLightFlashAt = -math.huge -- the last full-strength release or contact light, any cast
local lastPetQPeak = -math.huge
local fullNow, fullPeak = 0, 0
local audioHook = nil
local optional = {}
local stats = { wants = 0, events = 0, begins = 0, inert = 0, ended = 0, impactFrames = 0, flashesSkipped = 0, ignoredPulses = 0, latePulses = 0, routed = 0 }

local folder, anchor
local partPool = {}

local function serverNow()
	return frozenAt or Workspace:GetServerTimeNow()
end

-- Visual clock for screen and camera layers: stops while a Studio review hold is active.
local function vclock()
	if frozenClock then
		return frozenClock - frozenTotal
	end
	return os.clock() - frozenTotal
end

local function castNow(cast)
	return serverNow() - cast.holdLag
end

local function castClock(cast)
	return castNow(cast) - cast.lag
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function flat(v)
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-3 then h.Unit else nil
end

local function toColor(v, fallback)
	if typeof(v) == "Color3" then
		return v
	elseif type(v) == "string" then
		local ok, c = pcall(Color3.fromHex, v)
		if ok then
			return c
		end
	elseif type(v) == "table" then
		local r, g, b = v[1] or v.r or v.R, v[2] or v.g or v.G, v[3] or v.b or v.B
		if type(r) == "number" and type(g) == "number" and type(b) == "number" then
			if r > 1 or g > 1 or b > 1 then
				return Color3.fromRGB(r, g, b)
			end
			return Color3.new(r, g, b)
		end
	end
	return fallback
end

local function normalizePalette(p)
	p = type(p) == "table" and p or {}
	return {
		core = toColor(p.core, DEFAULT_PALETTE.core),
		saturated = toColor(p.saturated, DEFAULT_PALETTE.saturated),
		dark = toColor(p.dark, DEFAULT_PALETTE.dark),
		complement = toColor(p.complement, DEFAULT_PALETTE.complement),
	}
end

local function switchOn(name)
	return ReplicatedStorage:GetAttribute(name) ~= false
end

local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Optional require with a ten-second retry, so a package that lands later is picked up.
local function optionalModule(name, parent)
	local entry = optional[name]
	local now = os.clock()
	if entry and (entry.module or now - entry.checkedAt < 10) then
		return entry.module or nil
	end
	local module = false
	local child = (parent or script.Parent):FindFirstChild(name)
	-- VfxMeshPool waits for Shared.Vfx.MeshKit when required; skip it until the manifest is there.
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local vfx = shared and shared:FindFirstChild("Vfx")
	if name == "VfxMeshPool" and not (vfx and vfx:FindFirstChild("MeshKit")) then
		child = nil
	end
	if child and child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok and type(result) == "table" then
			module = result
		elseif not ok then
			warn("[CastDirector] optional " .. name .. " failed to load: " .. tostring(result))
		end
	end
	optional[name] = { module = module, checkedAt = now }
	return module or nil
end

local function sharedPets()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	return shared and shared:FindFirstChild("Pets")
end

local function call(module, method, ...)
	local fn = module and module[method]
	if type(fn) ~= "function" then
		return false, nil
	end
	local ok, result = pcall(fn, ...)
	if not ok then
		warn("[CastDirector] " .. method .. " failed: " .. tostring(result))
	end
	return ok, result
end

local function normalizeTier(tier, slot)
	if type(tier) == "string" then
		for name in TIERS do
			if string.lower(name) == string.lower(tier) then
				return name
			end
		end
	end
	if type(slot) == "number" then
		slot = LEGACY_SLOT[slot]
	end
	return SLOT_TIER[slot] or "Medium"
end

local function normalizeSlot(slot)
	if type(slot) == "number" then
		return LEGACY_SLOT[slot] or tostring(slot)
	end
	return slot
end

local function normalizeFootprint(fp, token)
	local f = fp
	if type(f) == "string" then
		token, f = f, nil
	end
	if not f and token then
		local tokens = sharedPets() and optionalModule("FootprintTokens", sharedPets())
		if tokens then
			local getter = tokens.Get or tokens.Resolve
			local ok, dims = pcall(function()
				return if type(getter) == "function" then getter(token) else tokens[token]
			end)
			if ok and type(dims) == "table" then
				f = dims
			end
		end
		f = f or TOKENS[token]
	end
	f = type(f) == "table" and f or { kind = "disc", radius = 16 }
	-- Package 2 places MULTI as parts; the Director's rings follow the first part.
	if type(f.parts) == "table" and type(f.parts[1]) == "table" then
		f = f.parts[1]
	end
	local kind = string.lower(tostring(f.kind or f.shape or f.type or f.token or ""))
	if string.find(kind, "lane") or string.find(kind, "rect") or string.find(kind, "path") or string.sub(kind, 1, 2) == "l-" then
		kind = "lane"
	elseif string.find(kind, "fan") or string.find(kind, "cone") or string.find(kind, "sector") or string.sub(kind, 1, 2) == "f-" then
		kind = "fan"
	elseif string.find(kind, "ring") or string.find(kind, "annulus") then
		kind = "ring"
	else
		kind = "disc"
	end
	local result = {
		kind = kind,
		token = token or f.token,
		width = f.width or f.w or (f.size and f.size.X),
		length = f.length or f.l or f.reach or (f.size and f.size.Z),
		radius = f.radius or f.r or f.outer,
		angle = f.angle or f.degrees or f.sector,
		inner = f.inner,
		outer = f.outer,
		-- Package 2's placed footprint (FootprintTokens.Describe): origin is the lane's near end or
		-- the fan's vertex, and the centre only for a disc or ring; a PATH centres on its route.
		center = f.center,
		origin = if typeof(f.origin) == "Vector3" then f.origin else nil,
		direction = flat(f.direction),
	}
	if typeof(result.center) ~= "Vector3" then
		local points = f.points
		if type(points) == "table" and typeof(points[1]) == "Vector3" and typeof(points[#points]) == "Vector3" then
			result.center = (points[1] + points[#points]) / 2
		elseif (kind == "disc" or kind == "ring") and result.origin then
			result.center = result.origin
		else
			result.center = nil
		end
	end
	result.width = result.width or 20
	result.length = result.length or 70
	result.radius = result.radius or (if kind == "fan" then 32 else 22)
	result.angle = result.angle or 140
	return result
end

local function ringRadius(fp)
	if fp.kind == "lane" then
		return math.max(8, fp.width * 0.75)
	elseif fp.kind == "fan" then
		return fp.radius * 0.7
	elseif fp.kind == "ring" then
		return fp.outer or fp.radius
	end
	return fp.radius
end

local function footprintCenter(cast)
	local fp = cast.footprint
	if typeof(fp.center) == "Vector3" then
		return fp.center
	end
	local origin, dir = fp.origin or cast.origin, fp.direction or cast.direction
	if fp.kind == "lane" then
		return origin + dir * (fp.length * 0.5)
	elseif fp.kind == "fan" then
		return origin + dir * (fp.radius * 0.45)
	end
	return origin
end

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.RespectCanCollide = true
floorParams.IgnoreWater = false

local function refreshFloorFilter()
	local ignore = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, name in { "EchowingCompanions", "CastDirectorFx", "CastDirectorFixtures", "EnemyActors" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	floorParams.FilterDescendantsInstances = ignore
end

local function floorBelow(position, depth)
	local hit = Workspace:Raycast(position + UP * 1.5, -UP * ((depth or 30) + 1.5), floorParams)
	return if hit then hit.Position else position - UP * 2.5
end

-- Law 11: player ground layers fade to 35% inside an active enemy warning. Package 5 answers
-- this when present; otherwise the warning parts tagged EchowingCombatWarning are read directly.
local function warningFactor(position)
	local ground = optionalModule("GroundReaction")
	if ground then
		local ok, value = call(ground, "WarningFactor", position)
		if ok and type(value) == "number" then
			return value
		end
	end
	local now = Workspace:GetServerTimeNow()
	for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
		if part:IsA("BasePart") and part:IsDescendantOf(Workspace) then
			local endsAt = part:GetAttribute("WarningEndsAt")
			if not endsAt or endsAt >= now then
				local origin = part:GetAttribute("WarningOrigin") or part.Position
				local offset = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z)
				local radius = part:GetAttribute("WarningRadius")
				if radius and offset.Magnitude <= radius then
					return 0.35
				end
				local dir = flat(part:GetAttribute("WarningDirection"))
				local length, width = part:GetAttribute("WarningLength"), part:GetAttribute("WarningWidth")
				if dir and length and width then
					local depth = offset:Dot(dir)
					if depth >= 0 and depth <= length and math.abs(offset:Dot(dir:Cross(UP))) <= width / 2 then
						return 0.35
					end
				end
			end
		end
	end
	return 1
end

-- ── Pools and the per-cast budget ────────────────────────────────────────────────────────────────
local function newPart(name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	return p
end

local function fxFolder()
	if folder and folder.Parent and anchor and anchor.Parent == folder then
		return folder
	end
	folder = Instance.new("Folder")
	folder.Name = "CastDirectorFx"
	anchor = newPart("CastDirectorAnchor")
	anchor.CFrame = CFrame.identity
	anchor.Parent = folder
	folder.Parent = Workspace
	refreshFloorFilter()
	return folder
end

local function capOf(cast, kind)
	local caps = CAPS[cast.quality]
	if kind == "particles" then
		return if cast.mobile then caps.particlesMobile else caps.particles
	end
	return caps[kind]
end

-- Package 3's VfxMeshPool keeps its own per-cast counts for every mesh acquired under a castId (by
-- the Director's rings or by the move's own hero meshes). Parts and Highlights share one per-cast
-- budget, so the Director adds the pool's live counts for the cast to its own. Pool meshes the
-- Director acquires are counted by the pool only, never twice.
local function poolUse(cast)
	local entry = optional.VfxMeshPool
	local pool = entry and entry.module
	if not pool or type(pool.Counters) ~= "function" then
		return 0, 0
	end
	local ok, counters = pcall(pool.Counters)
	local row = ok and type(counters) == "table" and type(counters.perCast) == "table" and counters.perCast[tostring(cast.castId)]
	if type(row) ~= "table" then
		return 0, 0
	end
	return row.parts or 0, row.highlights or 0
end

-- Grants up to n of a resource under the cast's current caps and records peaks and denials.
local function take(cast, kind, n)
	local extra = 0
	if kind == "parts" or kind == "highlights" then
		local poolParts, poolHighlights = poolUse(cast)
		extra = if kind == "parts" then poolParts else poolHighlights
	end
	local used = cast.used[kind]
	local granted = math.max(0, math.min(n, capOf(cast, kind) - used - extra))
	if kind == "highlights" then
		granted = math.max(0, math.min(granted, HIGHLIGHT_GLOBAL_CAP - highlightsLive))
		highlightsLive += granted
	end
	cast.used[kind] = used + granted
	if cast.used[kind] + extra > cast.peak[kind] then
		cast.peak[kind] = cast.used[kind] + extra
	end
	if granted < n then
		cast.denied[kind] = (cast.denied[kind] or 0) + (n - granted)
	end
	return granted
end

local function give(cast, kind, n)
	if kind == "highlights" then
		highlightsLive = math.max(0, highlightsLive - n)
	end
	cast.used[kind] = math.max(0, cast.used[kind] - n)
end

local function prune(cast)
	local t = os.clock()
	local log = cast.particleLog
	for i = #log, 1, -1 do
		if log[i].expires <= t then
			give(cast, "particles", log[i].n)
			table.remove(log, i)
		end
	end
end

local function acquirePart(cast, name)
	if take(cast, "parts", 1) < 1 then
		return nil
	end
	local p = table.remove(partPool) or newPart("CastFx")
	p.Name = name or "CastFx"
	p.Size = Vector3.one * 0.2
	p.Parent = fxFolder()
	table.insert(cast.parts, p)
	return p
end

local function track(cast, instance)
	table.insert(cast.instances, instance)
	return instance
end

local function makeEmitter(cast, props, name)
	if take(cast, "emitters", 1) < 1 then
		return nil
	end
	local part = acquirePart(cast, name or "CastFxEmitter")
	if not part then
		give(cast, "emitters", 1)
		return nil
	end
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.LightInfluence = 0
	e.Speed = NumberRange.new(0)
	for key, value in props do
		e[key] = value
	end
	e.Parent = part
	track(cast, e)
	table.insert(cast.emitters, e)
	return e, part
end

-- Emits under the live-particle budget. Reduced casts emit half (Reduced Effects rule).
local function emit(cast, emitter, count, lifetime)
	if not emitter or count <= 0 then
		return 0
	end
	prune(cast)
	local n = if cast.quality == "Reduced" then math.ceil(count * 0.5) else count
	n = take(cast, "particles", n)
	if n > 0 then
		emitter:Emit(n)
		table.insert(cast.particleLog, { expires = os.clock() + lifetime + 0.05, n = n })
	end
	return n
end

local function makeBeam(cast, props)
	if take(cast, "beams", 1) < 1 then
		return nil
	end
	fxFolder()
	local a0 = track(cast, Instance.new("Attachment"))
	local a1 = track(cast, Instance.new("Attachment"))
	a0.Parent, a1.Parent = anchor, anchor
	local b = track(cast, Instance.new("Beam"))
	b.Attachment0, b.Attachment1 = a0, a1
	b.LightInfluence = 0
	for key, value in props do
		b[key] = value
	end
	b.Parent = anchor
	return b, a0, a1
end

local function addLayer(cast, update, stop)
	table.insert(cast.layers, { update = update, stop = stop })
end

-- ── Log ──────────────────────────────────────────────────────────────────────────────────────────
local function newLog(cast)
	return {
		castId = cast.castId,
		speciesId = cast.spec.speciesId,
		slot = cast.slot,
		tier = cast.tierName,
		viewer = cast.viewer,
		distance = 0,
		far = false,
		quality = cast.quality,
		qualities = {},
		shake = 0,
		fov = 0,
		exposure = 0,
		sky = 0,
		impactFrames = 0,
		impactEvents = 0,
		impactSkipped = 0,
		vignettePulses = 0,
		hitStop = 0,
		hitStops = 0,
		staggered = nil,
		aura = false,
		rings = 0,
		dust = 0,
		lights = {},
		banner = false,
		audio = {},
		ground = {},
		enemyReactions = 0,
		times = {},
	}
end

local function stamp(cast, key)
	cast.log.times[key] = math.floor((castNow(cast) - cast.beganAt) * 1000 + 0.5) / 1000
end

-- ── Screen layers: impact frame, vignette, banner ───────────────────────────────────────────────
local screenGui, linesFrame, vignetteFrame, bannerGui
local lines, bands = {}, {}
local grade, dimGrade
local impact = nil
local vignettePulses = {}
local vignetteHold = 0
local banner = nil

local function playerGui()
	return player and player:FindFirstChildOfClass("PlayerGui")
end

local function ensureScreen()
	if screenGui and screenGui.Parent then
		return true
	end
	local pg = playerGui()
	if not pg then
		return false
	end
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CastDirectorScreen"
	screenGui.DisplayOrder = 3 -- under FeedbackScreenFx (4) and the HUD (5)
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	linesFrame = Instance.new("Frame")
	linesFrame.Name = "SpeedLines"
	linesFrame.BackgroundTransparency = 1
	linesFrame.Size = UDim2.fromScale(1, 1)
	linesFrame.Visible = false
	linesFrame.Parent = screenGui
	table.clear(lines)
	for i = 1, 36 do
		local line = Instance.new("Frame")
		line.Name = "Line" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = WHITE
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.45, 0.4),
			NumberSequenceKeypoint.new(1, 0),
		})
		gradient.Parent = line
		line.Parent = linesFrame
		lines[i] = line
	end

	vignetteFrame = Instance.new("Frame")
	vignetteFrame.Name = "Vignette"
	vignetteFrame.BackgroundTransparency = 1
	vignetteFrame.Size = UDim2.fromScale(1, 1)
	vignetteFrame.Visible = false
	vignetteFrame.Parent = screenGui
	table.clear(bands)
	for _, side in { "Top", "Bottom", "Left", "Right" } do
		local band = Instance.new("Frame")
		band.Name = side
		band.BorderSizePixel = 0
		band.BackgroundColor3 = Color3.fromRGB(8, 10, 20)
		band.BackgroundTransparency = 1
		local horizontal = side == "Top" or side == "Bottom"
		band.Size = if horizontal then UDim2.fromScale(1, 0.24) else UDim2.fromScale(0.17, 1)
		band.AnchorPoint = Vector2.new(if side == "Right" then 1 else 0, if side == "Bottom" then 1 else 0)
		band.Position = UDim2.fromScale(if side == "Right" then 1 else 0, if side == "Bottom" then 1 else 0)
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Rotation = if side == "Top" then 90 elseif side == "Bottom" then 270 elseif side == "Left" then 0 else 180
		gradient.Parent = band
		band.Parent = vignetteFrame
		table.insert(bands, band)
	end
	screenGui.Parent = pg
	return true
end

local function ensureGrades()
	if not (grade and grade.Parent) then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "CastDirectorImpact"
		grade.Enabled = false
		grade.Parent = Lighting
	end
	if not (dimGrade and dimGrade.Parent) then
		dimGrade = Instance.new("ColorCorrectionEffect")
		dimGrade.Name = "CastDirectorDim"
		dimGrade.Enabled = false
		dimGrade.Parent = Lighting
	end
end

-- One rate limit for every full-screen brightness change: impact frames and vignette pulses.
local function flashAllowed()
	local t = vclock()
	if t - lastFlashAt < FLASH_MIN_GAP then
		stats.flashesSkipped += 1
		return false
	end
	lastFlashAt = t
	return true
end

local function vignettePulse(cast, peak)
	if Settings.Reduced() or not flashAllowed() then
		cast.log.impactSkipped += 1
		return false
	end
	table.insert(vignettePulses, { start = vclock(), peak = peak or 0.42 })
	cast.log.vignettePulses += 1
	return true
end

local function setCastLights(enabled)
	for _, cast in casts do
		for _, slot in cast.lightSlots do
			if slot.busy then
				slot.light.Enabled = enabled
			end
		end
	end
end

local function finishImpact()
	if not impact then
		return
	end
	setCastLights(true)
	for _, h in impact.highlights do
		h:Destroy()
	end
	if impact.granted > 0 and impact.cast then
		give(impact.cast, "highlights", impact.granted)
	end
	impact = nil
	if grade then
		grade.Enabled = false
	end
	if linesFrame then
		linesFrame.Visible = false
	end
end

local function attackTellOn(model)
	local tell = model:FindFirstChild("AttackTell")
	return tell and tell:IsA("Highlight") and tell.Enabled
end

local function layoutLines(center)
	local camera = Workspace.CurrentCamera
	if not camera or not ensureScreen() then
		return
	end
	local size = camera.ViewportSize
	local point, onScreen = camera:WorldToViewportPoint(center)
	local cx = if onScreen then math.clamp(point.X, size.X * 0.2, size.X * 0.8) else size.X * 0.5
	local cy = if onScreen then math.clamp(point.Y, size.Y * 0.2, size.Y * 0.8) else size.Y * 0.5
	local minDim = math.min(size.X, size.Y)
	local diag = size.Magnitude
	local random = Random.new(math.floor(center.X * 7 + center.Z * 13) % 100000)
	for i, line in lines do
		local angle = (i - 1) / #lines * math.pi * 2 + random:NextNumber(-0.09, 0.09)
		local inner = minDim * random:NextNumber(0.17, 0.27)
		local length = diag * random:NextNumber(0.45, 0.7)
		local mid = inner + length * 0.5
		line.Position = UDim2.fromOffset(cx + math.cos(angle) * mid, cy + math.sin(angle) * mid)
		line.Size = UDim2.fromOffset(length, random:NextNumber(3, 10))
		line.Rotation = math.deg(angle)
	end
end

-- The impact frame: 2 (Heavy) or 3 (Ultimate) frames of high-contrast monochrome, white
-- Highlights on the caster and its targets, and a radial speed-line overlay. Frames are counted
-- in rendered frames. It never draws a full-white screen.
local function triggerImpactFrame(cast, frames, center, targets)
	if frames <= 0 then
		return false
	end
	if not flashAllowed() then
		cast.log.impactSkipped += 1
		return false
	end
	finishImpact()
	ensureGrades()
	impact = { cast = cast, frames = frames, shown = 0, highlights = {}, granted = 0, overlay = not Settings.Reduced() }
	local models = {}
	if cast.casterModel and cast.casterModel.Parent then
		table.insert(models, cast.casterModel)
	end
	for _, model in targets or {} do
		if typeof(model) == "Instance" and model.Parent and not attackTellOn(model) then
			table.insert(models, model)
		end
	end
	local granted = take(cast, "highlights", #models)
	impact.granted = granted
	for i = 1, granted do
		local h = Instance.new("Highlight")
		h.Name = "CastImpactFrame"
		h.Adornee = models[i]
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.FillColor = WHITE
		h.FillTransparency = 0
		h.OutlineColor = BLACK
		h.OutlineTransparency = 0
		h.Enabled = false
		h.Parent = fxFolder()
		table.insert(impact.highlights, h)
	end
	if impact.overlay then
		layoutLines(center)
	end
	cast.log.impactEvents += 1
	return true
end

local function stepImpactFrame()
	if not impact then
		return
	end
	if frozenAt and impact.shown >= 1 then
		return -- Studio review hold keeps the current frame on screen
	end
	if impact.shown >= impact.frames then
		finishImpact()
		return
	end
	impact.shown += 1
	stats.impactFrames += 1
	if impact.cast then
		impact.cast.log.impactFrames += 1
	end
	-- One polarity for the whole impact frame, so each one is a single flash under the
	-- three-per-second rule: a darkened high-contrast monochrome world, white silhouettes with a
	-- black outline, and speed lines alternating white and black around the impact point.
	grade.Enabled = true
	grade.Saturation = -1
	grade.Contrast = 1
	grade.Brightness = -0.3
	grade.TintColor = Color3.new(0.94, 0.96, 1)
	setCastLights(false) -- the release and contact lights follow the frozen frame instead of blowing it out
	for _, h in impact.highlights do
		h.Enabled = true
		h.FillColor = WHITE
		h.OutlineColor = BLACK
	end
	if impact.overlay and linesFrame then
		linesFrame.Visible = true
		local flip = impact.shown % 2 == 0
		for i, line in lines do
			line.BackgroundColor3 = if (i % 2 == 0) ~= flip then WHITE else BLACK
		end
	end
end

local function stepVignette()
	local t = vclock()
	local value = vignetteHold
	for i = #vignettePulses, 1, -1 do
		local p = vignettePulses[i]
		local age = t - p.start
		local v
		if age < 0.06 then
			v = p.peak * ease(age / 0.06)
		else
			local u = (age - 0.06) / 0.32
			v = if u >= 1 then 0 else p.peak * (1 - ease(u))
			if u >= 1 and not frozenAt then
				table.remove(vignettePulses, i)
			end
		end
		value = math.max(value, v)
	end
	if value <= 0.002 then
		if vignetteFrame and vignetteFrame.Visible then
			vignetteFrame.Visible = false
		end
		return
	end
	if not ensureScreen() then
		return
	end
	vignetteFrame.Visible = true
	for _, band in bands do
		band.BackgroundTransparency = 1 - math.clamp(value, 0, 0.6)
	end
end

-- Ultimate banner placement (29 Nov follow-up). A fixed 0.855 of the screen sat over the Power label and level bar
-- in short windows (1568x671). The banner is placed each time it is shown: just above the top of the bottom HUD
-- stack (move row, Power label and level bar) and below the caster's feet on screen, clamped to the screen, so it
-- covers neither (Phase 2 review: at 0.63 it sat across the avatar).
local BANNER_Y = 0.855 -- fallback only: no camera or screen size yet
local BANNER_MARGIN = 8 -- px kept clear of the HUD and the caster
local BANNER_TILT = 2 -- degrees; the slab's rotated corners need this much extra height
local BANNER_HUD = "ExpeditionHUD"

local function ensureBanner()
	if bannerGui and bannerGui.Parent then
		return bannerGui
	end
	local pg = playerGui()
	if not pg then
		return nil
	end
	bannerGui = Instance.new("ScreenGui")
	bannerGui.Name = "CastDirectorBanner"
	bannerGui.DisplayOrder = 4
	bannerGui.ResetOnSpawn = false
	bannerGui.Enabled = false
	-- Same screen area as the HUD, so the placement works in one coordinate space.
	bannerGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	local slab = Instance.new("Frame")
	slab.Name = "Slab"
	slab.AnchorPoint = Vector2.new(0.5, 0.5)
	slab.Position = UDim2.fromScale(0.5, BANNER_Y)
	slab.Size = UDim2.new(0.44, 0, 0, 48)
	slab.Rotation = -BANNER_TILT
	slab.BorderSizePixel = 0
	slab.Parent = bannerGui
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(220, 30)
	limit.MaxSize = Vector2.new(680, 56)
	limit.Parent = slab
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BorderSizePixel = 0
	accent.Size = UDim2.new(0, 10, 1, 0)
	accent.Parent = slab
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.BorderSizePixel = 0
	rule.AnchorPoint = Vector2.new(0, 1)
	rule.Position = UDim2.new(0, 10, 1, 0)
	rule.Size = UDim2.new(1, -10, 0, 3)
	rule.Parent = slab
	local label = Instance.new("TextLabel")
	label.Name = "MoveName"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(26, 0)
	label.Size = UDim2.new(1, -40, 1, -3)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = WHITE
	label.Parent = slab
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 40
	textLimit.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	bannerGui.Parent = pg
	return bannerGui
end

-- Rectangles (GUI space) of the HUD's visible pieces.
local function bannerHudRects(area)
	local rects = {}
	local pg = playerGui()
	local hud = pg and pg:FindFirstChild(BANNER_HUD)
	if not (hud and hud:IsA("LayerCollector") and hud.Enabled) then
		return rects
	end
	local function shows(obj)
		if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
			if obj.Text ~= "" and obj.TextTransparency < 0.9 then
				return true
			end
		elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
			if obj.Image ~= "" and obj.ImageTransparency < 0.9 then
				return true
			end
		end
		return obj.BackgroundTransparency < 0.9
	end
	local function walk(parent)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				if child.Visible then
					local size = child.AbsoluteSize
					local full = size.X > area.X * 0.8 and size.Y > area.Y * 0.8
					if size.X >= 2 and size.Y >= 2 and not full and shows(child) then
						local pos = child.AbsolutePosition
						table.insert(rects, { x0 = pos.X, y0 = pos.Y, x1 = pos.X + size.X, y1 = pos.Y + size.Y })
					end
					walk(child)
				end
			elseif child:IsA("Folder") then
				walk(child)
			end
		end
	end
	walk(hud)
	return rects
end

-- The caster's on-screen box (GUI space), or nil when it is off camera.
local function bannerCasterRect(cast, camera)
	local model = cast.casterModel
	if not (camera and model and model.Parent and model:IsA("Model")) then
		return nil
	end
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if not ok then
		return nil
	end
	local rect = nil
	for _, sx in { -0.5, 0.5 } do
		for _, sy in { -0.5, 0.5 } do
			for _, sz in { -0.5, 0.5 } do
				local v = camera:WorldToScreenPoint(cf:PointToWorldSpace(Vector3.new(sx * size.X, sy * size.Y, sz * size.Z)))
				if v.Z > 0 then
					rect = rect or { x0 = math.huge, y0 = math.huge, x1 = -math.huge, y1 = -math.huge }
					rect.x0, rect.x1 = math.min(rect.x0, v.X), math.max(rect.x1, v.X)
					rect.y0, rect.y1 = math.min(rect.y0, v.Y), math.max(rect.y1, v.Y)
				end
			end
		end
	end
	return rect
end

-- Centre, width and height (banner-GUI offsets) for this showing.
local function placeBanner(cast, gui)
	local camera = Workspace.CurrentCamera
	local origin, area = gui.AbsolutePosition, gui.AbsoluteSize
	if area.X < 50 or area.Y < 50 then
		if not camera then
			return nil
		end
		local inset = GuiService:GetGuiInset()
		origin, area = Vector2.new(0, -inset.Y), camera.ViewportSize
	end
	local guiOrigin = origin
	-- Studio review only: Workspace attribute CastDirectorBannerArea (a Rect in GUI space) stands in for the screen,
	-- so a window size the review machine cannot open can be checked inside a larger viewport.
	if IS_STUDIO then
		local stand = Workspace:GetAttribute("CastDirectorBannerArea")
		if typeof(stand) == "Rect" then
			origin, area = stand.Min, stand.Max - stand.Min
		end
	end
	local tilt = math.rad(BANNER_TILT)
	local h = math.clamp(math.floor(area.Y * 0.07), 34, 52)
	local w0 = math.clamp(area.X * 0.44, 260, 680)
	local top, bottom = origin.Y, origin.Y + area.Y
	local caster = bannerCasterRect(cast, camera)
	-- The banner's top edge may not rise above this line (the caster's feet, or mid-screen when off camera).
	local ceiling = if caster then math.max(top, caster.y1) + BANNER_MARGIN else top + area.Y * 0.5
	local rects = bannerHudRects(area)
	local function hudTopFor(x0, x1)
		local t = bottom
		for _, r in rects do
			if r.x1 > x0 - BANNER_MARGIN and r.x0 < x1 + BANNER_MARGIN and r.y1 > ceiling then
				t = math.min(t, r.y0)
			end
		end
		return t
	end
	local best = nil
	local wide, narrow = w0, math.max(260, w0 * 0.8)
	local low = math.max(34, math.floor(h * 0.8))
	-- Preference: centred (full width, 80% width, then 80% and lower), then stepped sideways, then a short banner.
	local tries = {
		{ wide, 0, 0, h }, { narrow, 0, 0, h }, { narrow, 0, 0, low },
		{ wide, 1, 24, h }, { narrow, 1, 24, low }, { 240, 0, 24, low },
	}
	for _, try in tries do
		local w, hh = try[1], try[4]
		local tall = hh * math.cos(tilt) + w * math.sin(tilt)
		for k = try[2], try[3] do
			-- Alternating steps right and left of centre.
			local shift = (if k % 2 == 1 then 1 else -1) * math.ceil(k / 2) * area.X * 0.03
			local cx = origin.X + area.X * 0.5 + shift
			local x0, x1 = cx - w / 2, cx + w / 2
			if x0 >= origin.X + BANNER_MARGIN and x1 <= origin.X + area.X - BANNER_MARGIN then
				local hudTop = hudTopFor(x0, x1)
				local room = hudTop - BANNER_MARGIN - ceiling
				if room >= tall then
					return {
						x = cx - guiOrigin.X, y = hudTop - BANNER_MARGIN - tall / 2 - guiOrigin.Y, w = w, h = hh,
						hudTop = hudTop, ceiling = ceiling, fits = true,
					}
				end
				if not best or room > best.room then
					best = { cx = cx, w = w, hudTop = hudTop, room = room }
				end
			end
		end
	end
	if not best then
		return nil
	end
	-- No gap is tall enough: the roomiest slot, height shrunk to the gap (30 px at least), kept above the HUD.
	local hh = math.max(30, best.room - best.w * math.sin(tilt))
	local tall = hh * math.cos(tilt) + best.w * math.sin(tilt)
	local y = math.clamp(best.hudTop - BANNER_MARGIN - tall / 2, top + tall / 2, bottom - tall / 2)
	return { x = best.cx - guiOrigin.X, y = y - guiOrigin.Y, w = best.w, h = hh, hudTop = best.hudTop, ceiling = ceiling, fits = false }
end

local function showBanner(cast)
	local gui = ensureBanner()
	if not gui then
		return false
	end
	local slab = gui.Slab
	slab.BackgroundColor3 = cast.palette.dark
	slab.Accent.BackgroundColor3 = cast.palette.saturated
	slab.Rule.BackgroundColor3 = cast.palette.core
	slab.MoveName.Text = string.upper(tostring(cast.spec.moveName or cast.slot or "Ultimate"))
	slab.MoveName.UIStroke.Color = cast.palette.dark
	local at = placeBanner(cast, gui)
	if at then
		slab.Size = UDim2.fromOffset(at.w, at.h)
		cast.log.bannerAt = {
			x = math.floor(at.x + 0.5), y = math.floor(at.y + 0.5), w = math.floor(at.w + 0.5), h = math.floor(at.h + 0.5),
			hudTop = math.floor(at.hudTop + 0.5), ceiling = math.floor(at.ceiling + 0.5), fits = at.fits,
		}
	else
		slab.Size = UDim2.new(0.44, 0, 0, 48)
	end
	banner = { start = vclock(), cast = cast, at = at }
	cast.log.banner = true
	return true
end

local function stepBanner()
	if not banner then
		return
	end
	local gui = bannerGui
	if not gui then
		banner = nil
		return
	end
	local age = vclock() - banner.start
	if age >= 0.8 then
		gui.Enabled = false
		banner = nil
		return
	end
	gui.Enabled = true
	local slab = gui.Slab
	local at = banner.at
	local function place(dx)
		slab.Position = if at then UDim2.fromOffset(at.x + dx, at.y) else UDim2.new(0.5, dx, BANNER_Y, 0)
	end
	local alpha
	if age < 0.1 then
		alpha = ease(age / 0.1)
		place(-46 * (1 - alpha))
	elseif age > 0.62 then
		alpha = 1 - ease((age - 0.62) / 0.18)
		place(30 * (1 - alpha))
	else
		alpha = 1
		place(0)
	end
	slab.BackgroundTransparency = 1 - 0.9 * alpha
	slab.Accent.BackgroundTransparency = 1 - alpha
	slab.Rule.BackgroundTransparency = 1 - alpha
	slab.MoveName.TextTransparency = 1 - alpha
	slab.MoveName.UIStroke.Transparency = 1 - alpha
end

-- ── Camera: shake and field-of-view punch ───────────────────────────────────────────────────────
local shakes, punches = {}, {}
local previousCamera, previousApplied, previousOffset = nil, nil, Vector3.zero
local fovState = { managing = false, base = 70, applied = 70, camera = nil }
local currentShake, currentFov = 0, 0
local peakOffset = 0

local function addShake(cast, amp, duration, direction)
	if amp <= 0 then
		return
	end
	table.insert(shakes, { amp = amp, dur = duration, start = vclock(), dir = direction, seed = math.random() * 1000 })
	if amp > cast.log.shake then
		cast.log.shake = amp
	end
end

local function addPunch(cast, degrees, duration)
	if degrees <= 0 then
		return
	end
	table.insert(punches, { deg = degrees, dur = duration, start = vclock() })
	if degrees > cast.log.fov then
		cast.log.fov = degrees
	end
end

local function applyCameraOffset(camera, movement)
	if previousOffset.Magnitude > 0 and camera == previousCamera and camera.CFrame == previousApplied then
		camera.CFrame -= previousOffset
	end
	if movement.Magnitude > 0 then
		camera.CFrame += movement
	end
	previousCamera, previousApplied, previousOffset = camera, camera.CFrame, movement
end

local function applyFov(camera, delta)
	if delta == 0 and not fovState.managing then
		return
	end
	local current = camera.FieldOfView
	if not fovState.managing or fovState.camera ~= camera then
		fovState.managing, fovState.base, fovState.camera = true, current, camera
	elseif math.abs(current - fovState.applied) > 0.01 then
		fovState.base = current -- another system changed the field of view; adopt it as the base
	end
	camera.FieldOfView = math.clamp(fovState.base + delta, 1, 120)
	fovState.applied = camera.FieldOfView
	if delta == 0 then
		fovState.managing = false
	end
end

local function stepCamera()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local t = vclock()
	local allowed = Settings.Get("SettingCameraShake") ~= false and not VRService.VREnabled
	local offset = Vector3.zero
	local cf = camera.CFrame
	for i = #shakes, 1, -1 do
		local s = shakes[i]
		local u = (t - s.start) / s.dur
		if u >= 1 then
			table.remove(shakes, i)
		elseif allowed and not frozenAt then
			local decay = (1 - u) ^ 2
			local n1 = math.noise(s.seed, t * 21) * 2
			local n2 = math.noise(s.seed + 31.7, t * 21) * 2
			if s.dir then
				-- Directional on lanes: the major axis follows the lane as the screen sees it.
				local d = s.dir - cf.LookVector * s.dir:Dot(cf.LookVector)
				d = if d.Magnitude > 0.15 then d.Unit else cf.UpVector
				local p = cf.LookVector:Cross(d)
				p = if p.Magnitude > 1e-3 then p.Unit else cf.RightVector
				offset += (d * n1 + p * n2 * 0.35) * s.amp * decay
			else
				offset += (cf.RightVector * n1 + cf.UpVector * n2) * s.amp * decay
			end
		end
	end
	if offset.Magnitude > SHAKE_LIMIT then
		offset = offset.Unit * SHAKE_LIMIT
	end
	currentShake = offset.Magnitude
	peakOffset = math.max(peakOffset, currentShake)
	applyCameraOffset(camera, offset)

	local fov = 0
	for i = #punches, 1, -1 do
		local p = punches[i]
		local age = t - p.start
		local v
		if age < 0.05 then
			v = p.deg * ease(age / 0.05)
		else
			local u = (age - 0.05) / p.dur
			v = if u >= 1 then 0 else p.deg * (1 - ease(u))
			if u >= 1 then
				table.remove(punches, i)
			end
		end
		fov = math.max(fov, v)
	end
	if VRService.VREnabled then
		fov = 0
	end
	currentFov = fov
	applyFov(camera, fov)
end

-- ── World dim, exposure and sky tint ────────────────────────────────────────────────────────────
local exposureState = { managing = false, base = 0, applied = 0, current = 0 }
local skyState = { managing = false, atmosphere = nil, baseColor = nil, baseDecay = nil, appliedColor = nil, current = 0 }
local currentExposure = 0

local function dimEnvelope(cast, clock)
	local start, peakAt = cast.windupAt, math.max(cast.windupAt + 0.05, cast.releaseAt)
	if clock < start then
		return 0
	elseif clock < peakAt then
		return ease((clock - start) / (peakAt - start))
	end
	local hold = (cast.impactClock or ((cast.contactAt or cast.releaseAt) + CONTACT_GRACE)) + 0.15
	if clock < hold then
		return 1
	end
	return 1 - ease((clock - hold) / 0.5)
end

local function applyExposure(delta)
	if math.abs(delta) < 1e-4 then
		delta = 0
	end
	if delta == 0 and not exposureState.managing then
		return
	end
	local current = Lighting.ExposureCompensation
	if not exposureState.managing then
		exposureState.managing, exposureState.base = true, current
	elseif math.abs(current - exposureState.applied) > 1e-3 then
		exposureState.base = current -- the server or another system changed it; adopt that
	end
	Lighting.ExposureCompensation = exposureState.base + delta
	exposureState.applied = Lighting.ExposureCompensation
	if delta == 0 then
		exposureState.managing = false
	end
end

local function applySky(color, k)
	if k < 1e-3 and not skyState.managing then
		return
	end
	local atmosphere = skyState.atmosphere
	if not (atmosphere and atmosphere.Parent) then
		atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
		skyState.atmosphere = atmosphere
		skyState.managing = false
	end
	if not atmosphere then
		return
	end
	if not skyState.managing then
		skyState.managing = true
		skyState.baseColor, skyState.baseDecay = atmosphere.Color, atmosphere.Decay
	elseif atmosphere.Color ~= skyState.appliedColor then
		skyState.baseColor, skyState.baseDecay = atmosphere.Color, atmosphere.Decay
	end
	if k < 1e-3 then
		atmosphere.Color, atmosphere.Decay = skyState.baseColor, skyState.baseDecay
		skyState.managing = false
		return
	end
	local tint = color or DEFAULT_PALETTE.complement
	atmosphere.Color = skyState.baseColor:Lerp(tint:Lerp(BLACK, 0.35), 0.55 * k)
	atmosphere.Decay = skyState.baseDecay:Lerp(tint:Lerp(BLACK, 0.55), 0.5 * k)
	skyState.appliedColor = atmosphere.Color
end

-- The untinted Atmosphere Color and Decay while the sky tint is live (nil otherwise), so SkySetPiece never captures the
-- tint as a base (batch 7 merged check, 11 Dec).
function CastDirector.SkyBase()
	if skyState.managing and skyState.atmosphere and skyState.atmosphere.Parent then
		return skyState.baseColor, skyState.baseDecay
	end
	return nil, nil
end

local function stepDim(dt)
	local target, tint, sky, hold = 0, nil, 0, 0
	local reduceFlashes = Settings.ReduceFlashes()
	local dimOn = switchOn("CastDirectorWorldDim")
	for _, cast in casts do
		if cast.viewer == "OwnerManual" and cast.tier.dim ~= 0 and dimOn then
			local e = dimEnvelope(cast, castClock(cast))
			if e > 0 then
				if reduceFlashes then
					-- Reduce flashes: no exposure change, a mild vignette instead.
					if not Settings.Reduced() then
						hold = math.max(hold, 0.22 * e)
					end
				else
					local d = cast.tier.dim * e
					if d < target then
						target, tint = d, cast.palette.complement
						sky = if cast.tier.skyTint then e else 0
					end
					if d < cast.log.exposure then
						cast.log.exposure = d
					end
					if cast.tier.skyTint and e > cast.log.sky then
						cast.log.sky = e
					end
				end
			end
		end
	end
	vignetteHold = hold
	-- Smoothed so an early End never snaps the frame brightness.
	local alpha = 1 - math.exp(-dt * 14)
	exposureState.current += (target - exposureState.current) * alpha
	if math.abs(exposureState.current) < 0.002 and target == 0 then
		exposureState.current = 0
	end
	currentExposure = exposureState.current
	applyExposure(exposureState.current)
	skyState.current += (sky - skyState.current) * alpha
	if skyState.current < 0.003 and sky == 0 then
		skyState.current = 0
	end
	applySky(tint or skyState.lastTint, skyState.current)
	skyState.lastTint = tint or skyState.lastTint
	ensureGrades()
	local k = math.clamp(-exposureState.current / 0.6, 0, 1)
	if k > 0.002 then
		dimGrade.Enabled = true
		dimGrade.TintColor = WHITE:Lerp(tint or skyState.lastTint or DEFAULT_PALETTE.complement, 0.2 * k)
		dimGrade.Saturation = -0.12 * k
	elseif dimGrade.Enabled then
		dimGrade.Enabled = false
	end
end

-- ── Hit-stop ────────────────────────────────────────────────────────────────────────────────────
local frozenTracks = {}

local function pauseModel(model, duration)
	if typeof(model) ~= "Instance" or not model.Parent then
		return
	end
	local untilClock = os.clock() + duration
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	if animator then
		for _, trackInstance in animator:GetPlayingAnimationTracks() do
			local entry = frozenTracks[trackInstance]
			if entry then
				entry.untilClock = math.max(entry.untilClock, untilClock)
			else
				frozenTracks[trackInstance] = { speed = trackInstance.Speed, untilClock = untilClock }
				trackInstance:AdjustSpeed(0)
			end
		end
	end
	-- Seam for procedural animators (PetController, EnemyAnimator, package 5): server time the
	-- hit-stop ends. Client-local attribute; never replicates.
	model:SetAttribute("CastHitStopUntil", Workspace:GetServerTimeNow() + duration)
end

local function stepTracks()
	local t = os.clock()
	for trackInstance, entry in frozenTracks do
		if t >= entry.untilClock or not trackInstance.IsPlaying then
			frozenTracks[trackInstance] = nil
			if trackInstance.IsPlaying then
				trackInstance:AdjustSpeed(entry.speed)
			end
		end
	end
end

local function hitStop(cast, duration, targets)
	if duration <= 0 then
		return
	end
	cast.hitStopUntil = math.max(cast.hitStopUntil, os.clock() + duration)
	cast.log.hitStop = math.max(cast.log.hitStop, duration)
	cast.log.hitStops += 1
	for _, e in cast.emitters do
		e.TimeScale = 0
	end
	pauseModel(cast.casterModel, duration)
	for _, model in targets do
		pauseModel(model, duration)
	end
	if cast.viewer == "OwnerManual" then
		-- The owner's pose clock (PetController) and legacy effect clocks share this lag.
		pcall(Combat.HitStop, duration, 0)
	end
end

-- ── World layers (native stand-ins) ─────────────────────────────────────────────────────────────
local function casterRadius(cast)
	if cast.radius then
		return cast.radius
	end
	local radius = 2.2
	local model = cast.casterModel
	if typeof(model) == "Instance" and model:IsA("Model") then
		local ok, size = pcall(function()
			return model:GetExtentsSize()
		end)
		if ok then
			radius = math.clamp(math.max(size.X, size.Z) * 0.55, 1.6, 12)
		end
	end
	cast.radius = radius
	return radius
end

local function socketFrame(cast)
	local ok, frame = pcall(cast.socket)
	if ok and typeof(frame) == "CFrame" then
		cast.lastSocket = frame
		return frame
	end
	local model = cast.casterModel
	if typeof(model) == "Instance" and model.Parent then
		local pivotOk, pivot = pcall(model.GetPivot, model)
		if pivotOk then
			cast.lastSocket = pivot
			return pivot
		end
	end
	if cast.lastSocket then
		return cast.lastSocket
	end
	return if cast.origin then CFrame.lookAlong(cast.origin, cast.direction or -Vector3.zAxis) else CFrame.identity
end

local function casterFloor(cast)
	local t = os.clock()
	if cast.floorAt and t - cast.floorAt < 0.1 and cast.floorPoint then
		return cast.floorPoint
	end
	local model = cast.casterModel
	local from = socketFrame(cast).Position
	if typeof(model) == "Instance" and model.Parent then
		local ok, pivot = pcall(model.GetPivot, model)
		if ok then
			from = pivot.Position
		end
	end
	cast.floorPoint = floorBelow(from, 40)
	cast.floorAt = t
	return cast.floorPoint
end

-- A crisp ring from four Bezier beams (k = 0.5523 per quarter circle). Flat on the floor by
-- default; vertical = true stands the ribbon up as a band. A non-camera-facing Beam spreads its
-- width along the attachments' secondary (Y) axis, so a flat ring puts Y on the radius and a
-- standing band puts Y up (checked in Play, 29 Nov: the 28 Nov build had the two swapped, which
-- half-buried every shockwave ring in the floor).
local BEZIER_K = 0.5523
local function freeBeams(cast, beams)
	for _, b in beams do
		if b.Parent then
			local a0, a1 = b.Attachment0, b.Attachment1
			b:Destroy()
			if a0 then
				a0:Destroy()
			end
			if a1 and a1.Parent and #a1:GetChildren() == 0 then
				a1:Destroy()
			end
			give(cast, "beams", 1)
		end
	end
	table.clear(beams)
end

-- segments: 4 quarter arcs by default; 3 arcs of 120 degrees (k = 0.7698, radial error under
-- 0.2%) for the shockwave layers, so three nested Ultimate rings fit the 40-beam budget.
local function beamRing(cast, props, vertical, segments)
	local n = segments or 4
	if capOf(cast, "beams") - cast.used.beams < n then
		cast.denied.beams = (cast.denied.beams or 0) + n
		return nil
	end
	local k = if n == 4 then BEZIER_K else 4 / 3 * math.tan(math.pi / (2 * n))
	local ring = { beams = {}, atts = {}, vertical = vertical == true }
	for i = 1, n do
		local b, a0 = makeBeam(cast, props)
		if not b then
			for _, beam in ring.beams do
				beam.Enabled = false
			end
			return nil
		end
		b.FaceCamera = false
		b.Segments = 14
		ring.beams[i], ring.atts[i] = b, a0
	end
	-- Each beam runs from its own attachment to the next one around the circle.
	for i = 1, n do
		local nextAtt = ring.atts[i % n + 1]
		local own = ring.beams[i].Attachment1
		ring.beams[i].Attachment1 = nextAtt
		own:Destroy()
	end
	-- ring.nearFade = true thins the arc where it passes within a few studs of the camera, so a
	-- standing band or a dust wall sweeping past the follow camera never fills the screen.
	function ring.set(center, radius, width, transparency, color)
		radius = math.max(0.05, radius)
		local camera = ring.nearFade and Workspace.CurrentCamera
		local eye = camera and camera.CFrame.Position
		for i = 1, n do
			local a = (i - 1) * math.pi * 2 / n
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			ring.atts[i].CFrame = CFrame.fromMatrix(center + radial * radius, tangent, if ring.vertical then UP else radial)
			local b = ring.beams[i]
			b.CurveSize0 = k * radius
			b.CurveSize1 = k * radius
			b.Width0, b.Width1 = width, width
			if eye and transparency < 0.995 then
				local keys = {}
				for j = 0, 4 do
					local t = j / 4
					local angle = a + t * math.pi * 2 / n
					local point = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
					local near = math.clamp(((point - eye).Magnitude - 7) / 9, 0, 1)
					keys[j + 1] = NumberSequenceKeypoint.new(t, 1 - (1 - math.clamp(transparency, 0, 1)) * near)
				end
				b.Transparency = NumberSequence.new(keys)
			else
				b.Transparency = NumberSequence.new(math.clamp(transparency, 0, 1))
			end
			if color then
				b.Color = ColorSequence.new(color)
			end
			b.Enabled = transparency < 0.995
		end
	end
	function ring.free()
		freeBeams(cast, ring.beams)
	end
	return ring
end

-- Package 3's pool, once its ring templates are loaded. Acquire yields the first time a template
-- loads, which a render-step layer must not do, so the Director prewarms the two ring meshes on its
-- own thread and uses the pool only after a probe acquire succeeded; until then (or if the meshes
-- fail to load) the native beam rings stand in.
local poolState = nil -- nil | "warming" | "ready" | "failed"
local function poolReady()
	local pool = optionalModule("VfxMeshPool")
	if not pool then
		return nil
	end
	if poolState == nil then
		poolState = "warming"
		task.spawn(function()
			local names = { MESH_NAMES.ring, MESH_NAMES.wall }
			pcall(pool.Prewarm, names, 6)
			local loaded = true
			for _, name in names do
				local ok, h = pcall(pool.Acquire, name, { castId = "CastDirectorProbe", quality = "Full", outline = false })
				if ok and type(h) == "table" then
					pcall(pool.Release, h)
				else
					loaded = false
				end
			end
			poolState = if loaded then "ready" else "failed"
			if not loaded then
				warn("[CastDirector] VfxMeshPool ring meshes did not load; native rings stay in use")
			end
		end)
	end
	return if poolState == "ready" then pool else nil
end

-- Acquires a pool mesh under this cast (seam: castId and quality on every Acquire). The hull outline
-- is asked for only on opaque Neon, so the pool never spends a Highlight on the Director's rings; a
-- mesh that would push the cast's parts or Highlights past the shared budget is handed back.
local function poolAcquire(cast, pool, name, opts)
	opts.castId = cast.castId
	opts.quality = cast.quality
	opts.material = Enum.Material.Neon
	opts.outline = (opts.transparency or 0) <= 0.25
	local ok, h = call(pool, "Acquire", name, opts)
	if not ok or type(h) ~= "table" then
		cast.denied.parts = (cast.denied.parts or 0) + 1
		return nil
	end
	local poolParts, poolHighlights = poolUse(cast)
	local over = cast.used.parts + poolParts > capOf(cast, "parts")
		or cast.used.highlights + poolHighlights > capOf(cast, "highlights")
	if cast.ended or over then
		call(pool, "Release", h)
		if not cast.ended then
			cast.denied.parts = (cast.denied.parts or 0) + (h.count or 1)
		end
		return nil
	end
	cast.peak.parts = math.max(cast.peak.parts, cast.used.parts + poolParts)
	cast.peak.highlights = math.max(cast.peak.highlights, cast.used.highlights + poolHighlights)
	cast.log.poolMeshes = (cast.log.poolMeshes or 0) + 1
	return h
end

local function ringEmitter(cast, center, radius, life, transparency, color, width)
	local diameter = math.min(100, radius * 2 / 0.86)
	local e, part = makeEmitter(cast, {
		Texture = TEX.shock,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.02),
		SpreadAngle = Vector2.zero,
		Lifetime = NumberRange.new(life),
		LightEmission = 0.5,
		Brightness = 2.5,
		Rotation = NumberRange.new(0, 360),
		ZOffset = 0.4,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, diameter * (width or 0.22)),
			NumberSequenceKeypoint.new(0.3, diameter * 0.78),
			NumberSequenceKeypoint.new(1, diameter),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, transparency),
			NumberSequenceKeypoint.new(0.55, 1 - (1 - transparency) * 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(cast.palette.core, color or cast.palette.saturated),
	}, "CastShockwave")
	if part then
		part.CFrame = CFrame.new(center + UP * 0.3)
	end
	return e
end

-- Shockwave rings and the dust skirt at the impact point. Light: finisher only. Medium: one ring.
-- Heavy: two. Ultimate: three. Reduced keeps the first ring only and half the dust.
--
-- Readability at the default follow camera (about 24 studs back, 13 up, pitched 20 degrees down):
-- a flat floor ring foreshortens to a hairline at that angle, so every ring also stands a band
-- of light up off the floor (the shock wall, up to 4.6 studs on an Ultimate) with a dark lip on
-- the hero ring. The flat ring keeps a wider dark under-ring for value contrast on bright floors
-- (law 5). Rings are nested inside the footprint so the inner, brightest one lands in frame.

-- The horizontal direction and distance from a point to the camera.
local function cameraFlat(point)
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil, math.huge
	end
	local offset = camera.CFrame.Position - point
	local h = Vector3.new(offset.X, 0, offset.Z)
	return (if h.Magnitude > 1e-3 then h.Unit else nil), h.Magnitude
end

-- The floor's own colour under a point (stand-in for package 5's sampled floor colour).
local function floorColorAt(position)
	local hit = Workspace:Raycast(position + UP * 1.5, -UP * 12, floorParams)
	if not hit then
		return Color3.fromRGB(150, 138, 118)
	end
	if hit.Instance:IsA("Terrain") then
		local ok, color = pcall(function()
			return Workspace.Terrain:GetMaterialColor(hit.Material)
		end)
		return if ok then color else Color3.fromRGB(150, 138, 118)
	end
	return hit.Instance.Color
end

-- Law 11 for the expanding rings (enemy warnings always win). A ring is one mesh, so it cannot fade in part:
-- the whole ring drops to the warning fade on any frame its centre or any of eight points on its band lies inside
-- a live enemy warning, whenever that warning appeared, and eases back over 0.15 s once it is clear.
local RING_WARNING_SAMPLES = 8
local function ringWarningTarget(center, radius)
	if next(CollectionService:GetTagged("EchowingCombatWarning")) == nil then
		return 1
	end
	local f = warningFactor(center)
	if f < 1 then
		return f
	end
	for k = 0, RING_WARNING_SAMPLES - 1 do
		local a = k * math.pi * 2 / RING_WARNING_SAMPLES
		f = math.min(f, warningFactor(center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)))
		if f < 1 then
			return f
		end
	end
	return f
end

-- One fade state per ring, shared by its mesh and beam layers. It runs on real time, not the cast clock, which
-- stands still through hit-stop.
local function ringFade(state, center, radius)
	local now = os.clock()
	local dt = if state.at then math.clamp(now - state.at, 0, 0.1) else 0
	state.at = now
	local target = ringWarningTarget(center, radius)
	if target < state.f then
		state.f = target
	else
		state.f = math.min(target, state.f + dt / 0.15)
	end
	return state.f
end

-- A warning can replicate after this frame's layers ran: live ring meshes re-check on its arrival (deferred so
-- package 5 has registered it) instead of one frame later.
local liveRingFades = {}
CollectionService:GetInstanceAddedSignal("EchowingCombatWarning"):Connect(function()
	if next(liveRingFades) == nil then
		return
	end
	task.defer(function()
		for state in liveRingFades do
			pcall(state.reapply)
		end
	end)
end)

-- Law 10 on lanes and cones (batch 1, S35 gap G22): the rings, the core flash and the dust skirt must stay inside
-- the damaging shape. A caster-centred ring on a lane that starts at the caster put half its band behind the caster,
-- where no damage lands. fitRing keeps the ring's centre on the impact point when a ring of the wanted radius fits
-- there, and otherwise moves it to the spot on the lane spine or cone axis where it fits best, shrinking the radius
-- to the room left. `margin` is the band's outer spill (beam width and dark under-ring) kept inside the edge.
-- Discs and rings keep the caster- or impact-centred rings unchanged.
local RING_EDGE_MARGIN = 1.6
local function laneRoom(fp, origin, dir, point)
	local rel = point - origin
	rel = Vector3.new(rel.X, 0, rel.Z)
	local along = rel:Dot(dir)
	local side = math.abs(rel:Dot(Vector3.new(-dir.Z, 0, dir.X)))
	return math.min(fp.width * 0.5 - side, along, fp.length - along)
end
local function fanRoom(fp, origin, dir, point)
	local rel = point - origin
	rel = Vector3.new(rel.X, 0, rel.Z)
	local dist = rel.Magnitude
	if dist < 1e-3 then
		return 0
	end
	local half = math.rad(math.clamp(fp.angle, 1, 359) * 0.5)
	local room = fp.radius - dist
	if half < math.pi * 0.5 then
		-- Distance to each edge ray: perpendicular where the foot lies on the ray, else to the vertex.
		for _, s in { -1, 1 } do
			local edge = (CFrame.Angles(0, s * half, 0) * CFrame.lookAlong(Vector3.zero, dir)).LookVector
			edge = Vector3.new(edge.X, 0, edge.Z).Unit
			local foot = rel:Dot(edge)
			local d = if foot > 0 then (rel - edge * foot).Magnitude else dist
			-- Outside the sector: no room at this point.
			local inside = math.acos(math.clamp(rel.Unit:Dot(dir), -1, 1)) <= half
			room = math.min(room, if inside then d else -d)
		end
	else
		local inside = math.acos(math.clamp(rel.Unit:Dot(dir), -1, 1)) <= half
		room = math.min(room, if inside then dist else -dist)
	end
	return room
end
local function fitRing(cast, center, radius)
	local fp = cast.footprint
	if fp.kind ~= "lane" and fp.kind ~= "fan" then
		return center, radius, false
	end
	local origin = fp.origin or cast.origin
	local dir = fp.direction or cast.direction
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then
		return center, radius, false
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local room = if fp.kind == "lane" then laneRoom else fanRoom
	local function fit(point)
		return math.max(0, room(fp, origin, dir, point) - RING_EDGE_MARGIN)
	end
	local here = fit(center)
	if here >= radius then
		return center, radius, true
	end
	-- Best point on the spine or axis (coarse search, 24 steps), at the impact's height.
	local reach = if fp.kind == "lane" then fp.length else fp.radius
	local best, bestRoom = center, here
	for k = 1, 24 do
		local p = origin + dir * (reach * k / 25)
		p = Vector3.new(p.X, center.Y, p.Z)
		local r = fit(p)
		if r > bestRoom then
			best, bestRoom = p, r
		end
	end
	-- Keep the impact centre when it holds at least 70% of the best room (the ring stays on the hit).
	if here >= bestRoom * 0.7 and here > 0 then
		best, bestRoom = center, here
	end
	return best, math.max(1.5, math.min(radius, bestRoom)), true
end

local function spawnRings(cast, center, clock)
	local tier = cast.tier
	if tier.ringsFinisherOnly and not cast.finisher then
		return
	end
	local radius = ringRadius(cast.footprint)
	if tier.ringsFinisherOnly then
		radius *= 0.6
	end
	local fitted
	center, radius, fitted = fitRing(cast, center, radius)
	cast.log.ringFit = if fitted then { radius = math.floor(radius * 10 + 0.5) / 10, center = center } else nil
	local floor = floorBelow(center, 30)
	local factor = warningFactor(floor)
	local count = if cast.quality == "Reduced" then 1 else tier.rings
	local pool = poolReady()
	local delays = { 0, 0.09, 0.2 }
	local scales = if tier.rings >= 3 then { 0.42, 0.7, 1 } elseif tier.rings == 2 then { 0.55, 1 } else { 1 }
	local wallScale = { 1, 0.8, 0.65 }
	-- Outer rings start wider, so the three stay visibly nested while they expand together.
	local startScale = { 0.15, 0.32, 0.45 }
	-- Law 11: inside an enemy warning nothing opaque stands below 4 studs, so the wall lies down.
	local wallAllowed = factor >= 1
	for i = 1, count do
		local life = tier.ringLife * (1 + (i - 1) * 0.15)
		-- The 8-stud floor on the inner rings never pushes a ring past a fitted lane or cone edge.
		local r = if tier.rings > 1 then math.max(math.min(8, radius), radius * scales[i]) else radius * scales[i]
		local start = clock + delays[i]
		local s0 = startScale[i]
		local peakAlpha = if i == 1 then 1 else 0.85
		local fadeState = { f = factor }
		local wallHeight = tier.ringWall * wallScale[i]
		local core, sat, dark = cast.palette.core, cast.palette.saturated, cast.palette.dark
		-- A soft glow particle under the hero ring (Full only).
		if i == 1 and cast.quality == "Full" then
			local glow = ringEmitter(cast, floor, r * 1.05, life, 1 - 0.55 * factor, sat)
			if glow then
				addLayer(cast, function(now)
					if now < start then
						return true
					end
					emit(cast, glow, 1, life)
					return false
				end, function() end)
			end
		end
		-- Package 3's meshes when its pool is ready: RingWall (upright band with flame crests, spun
		-- about Y) for every ring, and ShockDisc (floor band with a raised crest) under the hero ring
		-- only; its band is 42% of the radius, so on the wider rings it would sheet the lower screen as
		-- they sweep under the follow camera. Both pivot at the floor centre. Each keeps its dark
		-- inverted-hull outline while opaque (outline only on opaque Neon: no pool Highlights).
		local poolDisc, poolWall = nil, nil
		if pool then
			local pivot = CFrame.new(floor + UP * 0.05)
			local t0 = if i == 1 then 0.05 else 0.2
			if i == 1 then
				poolDisc = poolAcquire(cast, pool, MESH_NAMES.ring, {
					color = sat,
					transparency = t0,
					outlineColor = dark,
					cframe = pivot,
					size = Vector3.new(0.4, 0.1, 0.4),
				})
			end
			if wallAllowed then
				poolWall = poolAcquire(cast, pool, MESH_NAMES.wall, {
					color = sat,
					transparency = t0,
					outlineColor = dark,
					cframe = pivot,
					size = Vector3.new(0.4, 0.1, 0.4),
				})
			end
			if poolDisc or poolWall then
				for _, h in { poolDisc, poolWall } do
					if h then
						h:SetTransparency(1)
					end
				end
				if poolWall then
					poolWall:Spin(if i % 2 == 0 then -2.4 else 2.4)
				end
				-- Re-applied when a warning arrives between frames (see liveRingFades).
				fadeState.reapply = function()
					local last = fadeState.last
					if not last then
						return
					end
					local target = ringWarningTarget(floor, last.rr)
					if target >= fadeState.f then
						return
					end
					fadeState.f = target
					local fade = 1 - (1 - t0) * last.alphaBase * target
					if poolDisc then
						poolDisc:SetTransparency(fade)
					end
					if poolWall then
						poolWall:SetTransparency(1 - (1 - fade) * 0.92)
					end
				end
				liveRingFades[fadeState] = true
				addLayer(cast, function(now)
					local u = (now - start) / life
					if u < 0 then
						return true
					elseif u >= 1 then
						return false
					end
					local grow = 1 - (1 - u) ^ 3
					local rr = r * (s0 + (1 - s0) * grow)
					local alphaBase = peakAlpha * (1 - ease((u - 0.5) / 0.5))
					local alpha = alphaBase * ringFade(fadeState, floor, rr)
					fadeState.last = { rr = rr, alphaBase = alphaBase }
					-- Neon blooms toward white on its own, so the meshes take the saturated colour early.
					local color = core:Lerp(sat, math.clamp(u * 6, 0, 1))
					local fade = 1 - (1 - t0) * alpha
					if poolDisc then
						poolDisc:SetSize(Vector3.new(rr * 2, math.clamp(rr * 0.04, 0.25, 0.9), rr * 2))
						poolDisc:SetColor(color)
						poolDisc:SetTransparency(fade)
					end
					if poolWall then
						local height = math.max(0.1, wallHeight * ease(u / 0.12) * (1 - 0.55 * u))
						poolWall:SetSize(Vector3.new(rr * 2, height, rr * 2))
						poolWall:SetColor(color)
						poolWall:SetTransparency(1 - (1 - fade) * 0.92)
					end
					return true
				end, function()
					liveRingFades[fadeState] = nil
					for _, h in { poolDisc, poolWall } do
						if h then
							call(pool, "Release", h)
						end
					end
				end)
			end
		end
		-- Native beam stand-in for whatever the pool did not draw. Allocation order is the order of
		-- importance: the standing wall reads from the low camera, the flat ring from above, the dark
		-- under-ring and lip give value contrast. Three 120-degree arcs per layer keep three Ultimate
		-- rings inside 40 beams; every arc thins where it passes the camera.
		local needWall = wallAllowed and not poolWall
		local needFloor = not poolDisc
		local wall = if needWall then beamRing(cast, { LightEmission = 0.2, Brightness = 1.4, ZOffset = 0.3 }, true, 3) else nil
		local flatRing = if needFloor then beamRing(cast, { LightEmission = 0.15, Brightness = 1.4, ZOffset = 0.25 }, false, 3) else nil
		local under = if needFloor then beamRing(cast, { LightEmission = 0, ZOffset = 0.1 }, false, 3) else nil
		local lip = if i == 1 and wall then beamRing(cast, { LightEmission = 0, ZOffset = 0.2 }, true, 3) else nil
		local layers = { wall, flatRing, under, lip }
		for _, ring in layers do
			if ring then
				ring.nearFade = true
			end
		end
		local function hideAll()
			for _, ring in layers do
				if ring then
					ring.set(floor, 0.1, 0.1, 1)
				end
			end
		end
		if wall or flatRing or under then
			addLayer(cast, function(now)
				local u = (now - start) / life
				if u < 0 then
					hideAll()
					return true
				end
				if u >= 1 then
					hideAll()
					return false
				end
				local grow = 1 - (1 - u) ^ 3
				local rr = r * (s0 + (1 - s0) * grow)
				local alpha = peakAlpha * ringFade(fadeState, floor, rr) * (1 - ease((u - 0.5) / 0.5))
				local color = core:Lerp(sat, math.clamp(u * 2.5, 0, 1))
				local width = math.clamp(r * (0.1 - 0.06 * u), 0.5, 2.6)
				if flatRing then
					flatRing.set(floor + UP * 0.14, rr, width, 1 - alpha, color)
				end
				if under then
					under.set(floor + UP * 0.07, rr + width * 0.1, width * 1.6, 1 - alpha * 0.65, dark)
				end
				if wall then
					local height = wallHeight * ease(u / 0.12) * (1 - 0.55 * u)
					wall.set(floor + UP * (height * 0.5), rr, math.max(0.05, height), 1 - alpha * 0.88, color)
					if lip then
						local t = 0.32 * (1 - 0.4 * u)
						lip.set(floor + UP * (height + t * 0.5), rr, t, 1 - alpha * 0.85, dark)
					end
				end
				return true
			end, function() end)
		end
		cast.log.rings += 1
	end
	-- White-hot core at the centre: a neon ball that blooms and fades in 0.16 s (Full only).
	if cast.quality == "Full" and not tier.ringsFinisherOnly then
		local ball = acquirePart(cast, "CastCoreFlash")
		if ball then
			ball.Shape = Enum.PartType.Ball
			ball.Material = Enum.Material.Neon
			ball.Color = cast.palette.core
			local start = clock
			local size = math.clamp(radius * 0.45, 3, 16)
			local ballFade = { f = factor }
			addLayer(cast, function(now)
				local u = (now - start) / 0.16
				if u >= 1 then
					ball.Transparency = 1
					return false
				end
				local d = size * (0.45 + 0.55 * ease(u))
				ball.Size = Vector3.one * d
				ball.CFrame = CFrame.new(floor + UP * d * 0.3)
				ball.Transparency = 1 - (1 - u * u) * 0.9 * ringFade(ballFade, floor, d * 0.5)
				return true
			end, function()
				ball.Shape = Enum.PartType.Block
				ball.Material = Enum.Material.Plastic
				ball.Transparency = 1
			end)
		end
	end
	-- Dust skirt: the floor's own colour kicked outward along the ground with the first ring.
	local flipbook = optionalModule("AbilityFlipbookPlayer")
	local dustCount = tier.dustCount
	if flipbook then
		local n = if cast.quality == "Reduced" then math.ceil(dustCount * 0.5) else dustCount
		n = take(cast, "particles", n)
		-- The skirt's dark pass is the floor's own colour shaded toward the palette dark, so it stays a dark accent.
		-- The bare palette dark (which the player darkens a further 55% on dark passes) read as black blobs round
		-- the caster on bright floors (S13 review, 29 Nov).
		local floorTint = floorColorAt(floor)
		local ground = optionalModule("GroundReaction")
		if ground then
			local okSample, sample = call(ground, "Sample", floor)
			if okSample and type(sample) == "table" and typeof(sample.color) == "Color3" then
				floorTint = sample.color
			end
		end
		local ok, h = call(flipbook, "Burst", FLIPBOOK_NAMES.dust[1], FLIPBOOK_NAMES.dust[2], {
			at = CFrame.new(floor),
			count = n,
			size = radius * 0.3,
			color = {
				dark = floorTint:Lerp(cast.palette.dark, 0.35):Lerp(Color3.new(0, 0, 0), 0.2),
				emissive = cast.palette.dark,
			},
			lifetime = 1.1,
			-- AbilityFlipbookPlayer takes velocity as a Vector3 drift (it read .Magnitude of a number and errored);
			-- the skirt scatters across `spread` and drifts up off the floor.
			velocity = Vector3.new(0, radius * 0.08, 0),
			spread = radius * 0.5,
			quality = cast.quality,
		})
		if ok and h then
			table.insert(cast.particleLog, { expires = os.clock() + 1.2, n = n })
			addLayer(cast, function()
				return true
			end, function()
				call(flipbook, "Stop", h)
			end)
			cast.log.dust += n
			return
		end
		give(cast, "particles", n)
	end
	local dust = floorColorAt(floor):Lerp(Color3.fromRGB(128, 120, 108), 0.3):Lerp(cast.palette.dark, 0.1)
	local skirtRadius = math.max(4, radius * (if tier.rings >= 3 then 0.42 elseif tier.rings == 2 then 0.55 else 0.8))
	if fitted then
		skirtRadius = math.min(skirtRadius, radius / 1.6) -- the skirt rolls out 1.6x its radius: keep it inside the lane or cone
	end
	local e, part = makeEmitter(cast, {
		Texture = TEX.smoke,
		Lifetime = NumberRange.new(0.6, 1.0),
		Speed = NumberRange.new(skirtRadius * 0.8, skirtRadius * 1.3),
		Drag = 2.8,
		Acceleration = UP * 2,
		SpreadAngle = Vector2.new(12, 4),
		EmissionDirection = Enum.NormalId.Front,
		LightEmission = 0,
		LightInfluence = 0,
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, math.clamp(skirtRadius * 0.1, 1, 2)),
			NumberSequenceKeypoint.new(1, math.clamp(skirtRadius * 0.22, 2, 4.5)),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - 0.5 * factor),
			NumberSequenceKeypoint.new(0.6, 1 - 0.28 * factor),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(dust),
	}, "CastDustSkirt")
	if part then
		-- Radial skirt: the carrier steps round the inner ring and bursts outward from each point, so
		-- the dust rolls out with the shockwave. Headings that would roll toward the camera are left
		-- out: a puff a few studs from the lens reads as a dark blob over the caster.
		local toCamera, cameraDistance = cameraFlat(floor)
		local headings = 10
		local per = math.max(1, math.floor(dustCount / 7))
		for k = 0, headings - 1 do
			local angle = k * math.pi * 2 / headings + 0.2
			local heading = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local reach = skirtRadius * 1.6
			local towardCamera = toCamera and heading:Dot(toCamera) > 0.35 and cameraDistance < reach + 16
			if towardCamera then
				cast.log.dustCulled = (cast.log.dustCulled or 0) + per
			else
				part.CFrame = CFrame.lookAlong(floor + UP * 0.6 + heading * skirtRadius * 0.5, heading)
				cast.log.dust += emit(cast, e, per, 1.0)
			end
		end
	end
end

local function flashLight(cast, position, follow, life, range, brightness, color, label, duck)
	local slot
	if take(cast, "lights", 1) < 1 then
		-- Budget full: retarget a live flash (it keeps its count) instead of adding a light.
		for _, s in cast.lightSlots do
			if s.kind == "flash" and s.busy then
				slot = s
				break
			end
		end
		if not slot then
			return false
		end
	else
		for _, s in cast.lightSlots do
			if not s.busy and s.kind == "flash" then
				slot = s
				break
			end
		end
		if not slot then
			local part = acquirePart(cast, "CastLight")
			if not part then
				give(cast, "lights", 1)
				return false
			end
			local light = track(cast, Instance.new("PointLight"))
			light.Shadows = false
			light.Parent = part
			slot = { part = part, light = light, kind = "flash" }
			table.insert(cast.lightSlots, slot)
		end
	end
	slot.busy, slot.kind, slot.token = true, "flash", (slot.token or 0) + 1
	local token = slot.token
	-- Reduce flashes: a scene-wide light is a brightness change too, so it rises softly and
	-- peaks at 40% instead of snapping on at full strength.
	local soft = Settings.ReduceFlashes()
	if soft then
		brightness *= 0.4
		life *= 1.6
	end
	-- Crowd comfort (at most three full-screen brightness changes a second): five pets and other
	-- players can stack scene lights into a strobe, so a light plays at 35% when another
	-- full-strength light started within the last third of a second, or (for any cast but the
	-- owner's manual one) when a screen flash did. The owner's contact light lands with its own
	-- impact frame and counts as part of it. duck = true (from the caller): this light would land
	-- within a third of a second of the cast's own impact frame, so it plays at 35%.
	local t = vclock()
	if duck or t - lastLightFlashAt < FLASH_MIN_GAP or (cast.viewer ~= "OwnerManual" and t - lastFlashAt < FLASH_MIN_GAP) then
		brightness *= 0.35
		cast.log.lightsDucked = (cast.log.lightsDucked or 0) + 1
	else
		lastLightFlashAt = t
	end
	slot.part.Position = position
	slot.light.Range = range
	slot.light.Color = color
	slot.light.Brightness = if soft then 0 else brightness
	slot.light.Enabled = not (impact and impact.shown > 0)
	local start = castClock(cast)
	cast.log.lights[label] = true
	addLayer(cast, function(now)
		if slot.token ~= token then
			return false
		end
		local u = (now - start) / life
		if u >= 1 then
			slot.light.Enabled = false
			slot.busy = false
			give(cast, "lights", 1)
			return false
		end
		if follow then
			slot.part.Position = follow()
		end
		local attack = if soft then ease(u / 0.35) else 1
		slot.light.Brightness = brightness * attack * (1 - u) ^ 1.5
		return true
	end, function() end)
	return true
end

local function sustainedGlow(cast)
	if take(cast, "lights", 1) < 1 then
		return
	end
	local part = acquirePart(cast, "CastGlow")
	if not part then
		give(cast, "lights", 1)
		return
	end
	local light = track(cast, Instance.new("PointLight"))
	light.Shadows = false
	light.Range = 34
	light.Color = cast.palette.saturated
	light.Brightness = 0
	light.Parent = part
	table.insert(cast.lightSlots, { part = part, light = light, busy = true, kind = "glow" })
	local start = castClock(cast)
	cast.log.lights.glow = true
	addLayer(cast, function(now)
		local fadeStart = cast.tailUntil - 0.45
		local b = (if Settings.ReduceFlashes() then 1.1 else 1.8) * ease((now - start) / 0.2)
		if now > fadeStart then
			b *= 1 - ease((now - fadeStart) / 0.45)
		end
		light.Brightness = b
		part.Position = if cast.impactCenter then cast.impactCenter + UP * 4 else socketFrame(cast).Position
		return true
	end, function() end)
end

-- Caster aura flare at wind-up: a contracting ground ring, rising wind lines and inward motes.
-- Every layer reads the socket each frame, so it stays on a moving caster.
local function startAura(cast, start, finish)
	local tier = cast.tier
	local radius = casterRadius(cast)
	local duration = math.max(0.08, finish - start)
	cast.log.aura = true
	local palette = cast.palette
	-- Ground ring: a crisp ring that contracts onto the caster's floor point as the cast gathers.
	-- Short standing ribbons (they read better than flat lines from the low follow camera).
	local groundRing = beamRing(cast, { LightEmission = 0.3, Brightness = 2, ZOffset = 0.2 }, true)
	local groundUnder = beamRing(cast, { LightEmission = 0, ZOffset = 0.1 }, true)
	local ringFactor = nil
	-- Inward motes on the socket.
	local motesE, motesPart = makeEmitter(cast, {
		Texture = TEX.spark,
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		LockedToPart = true,
		Lifetime = NumberRange.new(0.32),
		Speed = NumberRange.new(radius * 4.2),
		LightEmission = 0.6,
		Brightness = 2.5,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(1, 0.2),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.1),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		Color = ColorSequence.new(palette.core, palette.saturated),
	}, "CastAuraMotes")
	if motesPart then
		motesPart.Size = Vector3.one * radius * 2.6
	end
	-- Rising wind lines.
	local lineCount = if cast.quality == "Reduced" then math.ceil(tier.windLines / 2) else tier.windLines
	local windLines = {}
	for i = 1, lineCount do
		local b, a0, a1 = makeBeam(cast, {
			FaceCamera = true,
			Segments = 8, -- a one-segment beam samples transparency only at its ends
			Width0 = 0.4,
			Width1 = 0.08,
			LightEmission = 0.35,
			Brightness = 2.5,
			Color = ColorSequence.new(palette.saturated, palette.core),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.35, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
		if not b then
			break
		end
		table.insert(windLines, { beam = b, a0 = a0, a1 = a1, angle = (i - 1) / lineCount * math.pi * 2, phase = (i * 0.37) % 1 })
	end
	local moteCarry = 0
	local lastClock = start
	local auraDone = false
	local function freeAura()
		local beams = {}
		for _, w in windLines do
			table.insert(beams, w.beam)
		end
		for _, ring in { groundRing, groundUnder } do
			if ring then
				for _, b in ring.beams do
					table.insert(beams, b)
				end
			end
		end
		freeBeams(cast, beams)
	end
	-- An impact during the aura's fade (short travel) cuts it, so its beams go to the shockwave.
	cast.cutAura = function()
		if not auraDone then
			auraDone = true
			freeAura()
		end
	end
	addLayer(cast, function(now)
		if auraDone then
			return false
		end
		if now < start then
			return true
		end
		local u = (now - start) / duration
		local floor = casterFloor(cast)
		local socket = socketFrame(cast)
		ringFactor = ringFactor or warningFactor(floor)
		local gather = ease(math.min(u, 1))
		local ringFade = if u >= 1 then 1 - ease((now - finish) / 0.15) else 1
		local ringR = radius * (3.2 - 1.9 * gather)
		local ringAlpha = (0.25 + 0.75 * gather) * ringFade * ringFactor
		if groundRing then
			groundRing.set(floor + UP * 0.25, ringR, 0.35 + 0.25 * gather, 1 - ringAlpha, palette.saturated:Lerp(palette.core, gather))
		end
		if groundUnder then
			groundUnder.set(floor + UP * 0.2, ringR + 0.2, 0.9 + 0.3 * gather, 1 - ringAlpha * 0.5, palette.dark)
		end
		if motesPart then
			motesPart.CFrame = socket
			if u < 1 and not frozenAt then
				moteCarry += tier.moteRate * math.max(0, now - lastClock)
				local n = math.floor(moteCarry)
				if n > 0 then
					moteCarry -= n
					emit(cast, motesE, n, 0.32)
				end
			end
		end
		lastClock = now
		local height = math.max(6, (socket.Position.Y - floor.Y) * 2.6)
		local fade = if u >= 1 then 1 - ease((now - finish) / 0.15) else 1
		for _, w in windLines do
			local cycle = ((now - start) * 1.6 + w.phase) % 1
			local radial = Vector3.new(math.cos(w.angle), 0, math.sin(w.angle))
			local pos = floor + radial * radius * (1.9 - 0.5 * ease(u))
			local y0 = height * (cycle * 0.7)
			w.a0.Position = pos + UP * y0
			w.a1.Position = pos + UP * (y0 + height * 0.55) - radial * radius * 0.35
			w.beam.Enabled = fade > 0.01
			w.beam.Width0 = 0.5 * fade * (0.6 + 0.4 * ease(u))
		end
		if u >= 1 and now > finish + 0.15 then
			return false
		end
		return true
	end, function()
		-- The aura ends at release: hand its beams back so contact layers can use them.
		auraDone = true
		freeAura()
	end)
end

-- ── Audio envelope hooks ────────────────────────────────────────────────────────────────────────
local function playCue(cast, cue, position, follow)
	cast.log.audio[cue] = (cast.log.audio[cue] or 0) + 1
	if audioHook then
		local ok, handled = pcall(audioHook, cue, {
			castId = cast.castId,
			tier = cast.tierName,
			viewer = cast.viewer,
			speciesId = cast.spec.speciesId,
			position = position,
			palette = cast.palette,
		})
		if ok and handled then
			return nil
		end
	end
	-- Sevenbell's timed, posed sounds supply its themed cues. Its owner-only Q
	-- sting still belongs to the director. All other species use the shared layers.
	local sevenbell = (cast.spec.audioKit or cast.spec.speciesId) == "S50"
	local owner = cast.viewer ~= "Other"
	local id, slot = cast.spec.audioKit or cast.spec.speciesId, cast.slot
	local total, speed = CastAudio.Timing(id, slot)
	if not total or not Settings.Get("SettingSoundEffects") then return end
	local now = castNow(cast)
	local finish = math.min(cast.tailUntil, cast.windupAt + total)
	local duration = if cue == "Riser" then cast.releaseAt - now else finish - now
	local scale = phaseVolume[cue] * cast.tier.volume * (if owner then 1 else 0.7)
	for layer, name in CastAudio.Resolve(id, slot, cue, owner) do
		if sevenbell and layer > 1 then break end
		if cue == "Thump" and cast.tailAudio and cast.tailAudio[name] then continue end
		if cue == "Tail" then
			cast.tailAudio = cast.tailAudio or {}
			cast.tailAudio[name] = true
		end
		local voice = CastAudio.StartVoice(Sound, name, {
			origin = if cue == "Sting" then nil else position,
			duration = duration, pitch = speed, rollOffMax = 90,
			volume = scale * (if layer == 1 then 0.8 else 1),
			alignEnd = cue == "Riser",
			sustain = cue == "Tail" and layer > 1,
			fade = if cue == "Tail" then 0.12 else 0,
		})
		if voice then
			addLayer(cast, function()
				if voice.stopped or (cue == "Riser" and cast.released) then return false end
				if follow then
					voice.SetPosition(follow())
				end
				return true
			end, voice.Stop)
		end
	end
end

-- ── Cast lifecycle ──────────────────────────────────────────────────────────────────────────────
local function viewerClass(spec)
	local caster = spec.caster
	if type(caster) == "table" and caster.userId ~= nil then
		if player and caster.userId == player.UserId then
			return if caster.kind == "pet" then "OwnerPet" else "OwnerManual"
		end
		return "Other"
	end
	local model = spec.casterModel
	if typeof(model) == "Instance" and player then
		if model == player.Character then
			return "OwnerManual"
		elseif model:GetAttribute("OwnerUserId") == player.UserId then
			return "OwnerPet"
		end
	end
	return "Other"
end

local function viewerPoint()
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		return root.Position
	end
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function castPosition(cast)
	if cast.impactCenter then
		return cast.impactCenter
	end
	return socketFrame(cast).Position
end

local function setQuality(cast, quality)
	if cast.quality ~= quality then
		cast.quality = quality
		table.insert(cast.log.qualities, quality)
	end
end

local function rank()
	local reduced = Settings.Reduced()
	local here = viewerPoint()
	local list = {}
	for _, cast in casts do
		cast.distance = (castPosition(cast) - here).Magnitude
		cast.far = cast.viewer == "Other" and cast.distance > OTHER_FULL_RADIUS
		-- A cast already at Full keeps a 4-stud advantage so orbiting pets do not flap.
		cast.rankKey = cast.distance - (if cast.quality == "Full" then 4 else 0)
		table.insert(list, cast)
	end
	table.sort(list, function(a, b)
		local pa = if a.viewer == "OwnerManual" then 0 else 1
		local pb = if b.viewer == "OwnerManual" then 0 else 1
		if pa ~= pb then
			return pa < pb
		elseif math.abs(a.rankKey - b.rankKey) > 1e-3 then
			return a.rankKey < b.rankKey
		end
		return a.serial < b.serial
	end)
	local full = 0
	for _, cast in list do
		if not reduced and not cast.far and full < MAX_FULL then
			full += 1
			setQuality(cast, "Full")
		else
			setQuality(cast, "Reduced")
		end
	end
	fullNow = full
	fullPeak = math.max(fullPeak, full)
end

local function wantsAura(cast)
	if cast.far then
		return false
	end
	if cast.tier.auraFinisherOnly and not cast.finisher then
		return false
	end
	return true
end

local function auraWindow(cast)
	local d = cast.tier.aura
	if type(d) == "table" then
		d = math.clamp(cast.releaseAt - cast.windupAt, d[1], d[2])
	end
	return math.max(cast.windupAt, cast.releaseAt - d), cast.releaseAt
end

local function doRelease(cast)
	if cast.released or cast.ended then
		return
	end
	cast.released = true
	stamp(cast, "release")
	if cast.far then
		return
	end
	local tier = cast.tier
	local socket = socketFrame(cast)
	local palette = cast.palette
	-- Light at release (owner's manual cast only: pet and other-player casts never add scene lights).
	-- Light and Medium have one light in total; it lands here. When this cast's impact frame is due
	-- less than a third of a second later, the release light is ducked so the impact frame (with its
	-- contact light) stays the one full-screen brightness change.
	if cast.viewer == "OwnerManual" and tier.lights >= 1 then
		local framesDue = switchOn("CastDirectorImpactFrames")
			and not Settings.Reduced()
			and not Settings.ReduceFlashes()
			and tier.impactFrames > 0
		local duck = framesDue and cast.contactAt ~= nil and cast.contactAt - castNow(cast) < FLASH_MIN_GAP
		flashLight(cast, socket.Position + cast.direction * 1.5, function()
			return socketFrame(cast).Position + cast.direction * 1.5
		end, 0.15, tier.lightRange, tier.lightBrightness, palette.core, "release", duck)
	end
	if cast.viewer == "OwnerManual" and tier.glow then
		sustainedGlow(cast)
	end
	playCue(cast, "Crack", socket.Position)
	if tier.audioSting then
		playCue(cast, "Sting", socket.Position)
	end
	-- Camera at release: the field-of-view punch (owner's manual cast only).
	if cast.viewer == "OwnerManual" then
		addPunch(cast, tier.fov, tier.fovTime)
	end
	if tier.banner and cast.viewer == "OwnerManual" and not Settings.Reduced() and switchOn("CastDirectorBanner") then
		showBanner(cast)
	end
end

local function cameraPeak(cast, center, targets)
	local tier = cast.tier
	local reduceFlashes = Settings.ReduceFlashes()
	local scale = if cast.viewer == "OwnerManual" then 1 elseif cast.viewer == "OwnerPet" then PET_SHAKE_SCALE else 0
	if reduceFlashes then
		scale *= 0.5
	end
	local direction = if cast.footprint.kind == "lane" then cast.direction else nil
	addShake(cast, tier.shake * scale, tier.shakeTime, direction)
	local frames = 0
	-- Reduced Effects drops screen overlays: no impact frame (or its vignette stand-in).
	-- Owner's manual casts only: pet and other-player casts never flash full-screen lighting/grades.
	if switchOn("CastDirectorImpactFrames") and not Settings.Reduced() and cast.viewer == "OwnerManual" then
		frames = tier.impactFrames
	end
	if frames > 0 then
		if reduceFlashes then
			vignettePulse(cast, 0.42)
		else
			triggerImpactFrame(cast, frames, center, targets)
		end
	end
end

-- The impact moment: the first authoritative contact, or the planned contact time plus a grace
-- period when the server reports none (a miss still shakes the camera and plants its rings).
local function impactMoment(cast, points, targets)
	if cast.impacted or cast.ended then
		return
	end
	cast.impacted = true
	stamp(cast, "impact")
	local clock = castClock(cast)
	cast.impactClock = clock
	local center = (points and points[1]) or footprintCenter(cast)
	cast.impactCenter = center
	local tier = cast.tier
	local ground = if cast.spec.preview then nil else optionalModule("GroundReaction")
	if tier.mark > 0 and ground then
		local ok = call(ground, "Mark", {
			position = center,
			footprint = cast.footprint,
			kind = cast.spec.markKind or "crack",
			residue = cast.spec.residue,
			color = cast.palette.saturated,
			lifetime = tier.mark,
			quality = cast.quality,
		})
		cast.log.ground.mark = ok
	end
	cast.log.quality = cast.quality
	if cast.far then
		return -- beyond 90 studs another player's cast keeps only its hero shape and ground mark
	end
	if ground and tier.debris > 0 and cast.quality == "Full" then
		local ok = call(ground, "Debris", {
			position = center,
			radius = ringRadius(cast.footprint),
			count = tier.debris,
			crater = tier.crater,
			quality = cast.quality,
		})
		cast.log.ground.debris = if ok then tier.debris else 0
	end
	-- Camera peak, with the owner's pet Q stagger.
	if cast.viewer == "OwnerPet" and cast.isQ then
		local now = vclock()
		local gap = now - lastPetQPeak
		if gap < Q_STAGGER then
			local at = lastPetQPeak + Q_STAGGER
			if at - now <= Q_STAGGER_DEFER then
				cast.log.staggered = { deferred = math.floor((at - now) * 1000 + 0.5) / 1000 }
				lastPetQPeak = at
				local fired = false
				addLayer(cast, function()
					if not fired and vclock() >= at then
						fired = true
						cameraPeak(cast, center, targets)
					end
					return not fired
				end, function() end)
			else
				cast.log.staggered = { dropped = true, gap = math.floor(gap * 1000 + 0.5) / 1000 }
			end
		else
			lastPetQPeak = now
			cameraPeak(cast, center, targets)
		end
	else
		cameraPeak(cast, center, targets)
	end
	-- Light at contact (owner's manual cast only; Heavy and Ultimate have their second light here).
	if cast.viewer == "OwnerManual" and tier.lights >= 2 then
		-- Contact lights start at brightness 6 on every tier (Phase 2 review: 8.5-10 washed the screen).
		flashLight(cast, center + UP * 4, nil, 0.15, tier.lightRange, math.min(tier.lightBrightness, CONTACT_LIGHT_BRIGHTNESS), cast.palette.saturated:Lerp(WHITE, 0.4), "contact")
	end
	if cast.cutAura then
		cast.cutAura()
	end
	-- Needle Note reacts along the lane. A fitted shock disc otherwise lands under the caster.
	if not (cast.slot == "F" and (cast.spec.speciesId == "S02" or cast.spec.audioKit == "S02")) then
		spawnRings(cast, center, clock)
	end
	-- The themed impact and tail sometimes use the same recording. Give that
	-- recording a single sustained voice, even on the first contact frame.
	if tier.audioTail then
		playCue(cast, "Tail", center)
	end
	playCue(cast, "Thump", center)
	local enemy = optionalModule("EnemyReaction")
	if enemy and targets then
		for _, model in targets do
			if typeof(model) == "Instance" then
				local ok = call(enemy, "React", {
					enemyId = model:GetAttribute("EnemyId"),
					model = model,
					verb = "Hit",
					big = tier.rank >= 3,
					boss = model:GetAttribute("EnemyBoss") == true,
					tier = cast.tierName,
					quality = cast.quality,
				})
				if ok then
					cast.log.enemyReactions += 1
				end
			end
		end
	end
end

local function resolveTargets(targets)
	local models = {}
	if type(targets) ~= "table" then
		return models
	end
	for _, target in targets do
		local model
		if typeof(target) == "Instance" then
			model = if target:IsA("Model") then target else target:FindFirstAncestorOfClass("Model")
		elseif type(target) == "table" then
			if typeof(target.model) == "Instance" then
				model = target.model
			elseif target.enemyId ~= nil then
				model = Combat.FindEnemy(target.enemyId)
			end
		elseif target ~= nil then
			model = Combat.FindEnemy(target)
		end
		if model then
			table.insert(models, model)
		end
	end
	return models
end

local function contact(cast, points, targets, opts)
	if cast.ended then
		return
	end
	opts = opts or {}
	if typeof(points) == "Vector3" then
		points = { points }
	end
	points = type(points) == "table" and points or {}
	local models = resolveTargets(targets)
	local tier = cast.tier
	local confirmed = #models > 0 or opts.confirmed == true
	cast.contacts += 1
	if not cast.released then
		doRelease(cast)
	end
	-- Hit-stop on a confirmed hit: the first contact, and each later Ultimate phase.
	if confirmed and not cast.far and (not tier.hitStopFinisherOnly or cast.finisher) then
		if not cast.hitStopped or (opts.phase and tier.phaseFrames > 0) then
			cast.hitStopped = true
			hitStop(cast, tier.hitStop, models)
		end
	end
	if not cast.impacted then
		impactMoment(cast, points, models)
		return
	end
	if cast.far then
		return
	end
	-- Later contacts: an Ultimate phase gets one more impact frame; others a small re-kick.
	local t = vclock()
	if opts.phase and tier.phaseFrames > 0 and cast.viewer == "OwnerManual" and not Settings.Reduced() and switchOn("CastDirectorImpactFrames") then
		if Settings.ReduceFlashes() then
			vignettePulse(cast, 0.3)
		else
			triggerImpactFrame(cast, tier.phaseFrames, points[1] or cast.impactCenter, models)
		end
		addShake(cast, tier.shake * 0.5 * (if Settings.ReduceFlashes() then 0.5 else 1), tier.shakeTime * 0.7, nil)
		cast.lastKick = t
	elseif t - (cast.lastKick or 0) > 0.25 then
		local scale = if cast.viewer == "OwnerManual" then 0.35 elseif cast.viewer == "OwnerPet" then 0.35 * PET_SHAKE_SCALE else 0
		if Settings.ReduceFlashes() then
			scale *= 0.5
		end
		addShake(cast, tier.shake * scale, tier.shakeTime * 0.5, if cast.footprint.kind == "lane" then cast.direction else nil)
		cast.lastKick = t
	end
end

function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	casts[cast.castId] = nil
	stamp(cast, "ended")
	if impact and impact.cast == cast then
		finishImpact()
	end
	if banner and banner.cast == cast then
		banner = nil
		if bannerGui then
			bannerGui.Enabled = false
		end
	end
	for _, layer in cast.layers do
		pcall(layer.stop)
	end
	table.clear(cast.layers)
	for _, instance in cast.instances do
		if instance:IsA("Sound") then
			instance:Stop()
		elseif instance:IsA("ParticleEmitter") then
			instance:Clear()
		end
		instance:Destroy()
	end
	table.clear(cast.instances)
	for _, p in cast.parts do
		p.Parent = nil
		p.CFrame = CFrame.identity
		table.insert(partPool, p)
	end
	table.clear(cast.parts)
	-- Seam with package 3: every pool mesh acquired under this castId (the Director's rings and the
	-- move's own hero meshes) goes back at once. The pool's own peak for the cast is logged first.
	local poolEntry = optional.VfxMeshPool
	local pool = poolEntry and poolEntry.module
	local poolPeak = nil
	if pool then
		local ok, counters = pcall(pool.Counters)
		local row = ok and type(counters) == "table" and type(counters.perCast) == "table" and counters.perCast[tostring(cast.castId)]
		poolPeak = if type(row) == "table" then { parts = row.peakParts, highlights = row.highlights } else nil
		call(pool, "ReleaseCast", cast.castId)
	end
	cast.log.budget = {
		caps = table.clone(CAPS[cast.quality]),
		peak = table.clone(cast.peak),
		denied = table.clone(cast.denied),
		pool = poolPeak,
	}
	cast.log.budget.caps.particles = capOf(cast, "particles")
	cast.log.budget.caps.particlesMobile = nil
	cast.log.distance = math.floor((cast.distance or 0) * 10 + 0.5) / 10
	cast.log.far = cast.far
	cast.log.quality = cast.log.quality or cast.quality
	logs[cast.castId] = cast.log
	table.insert(logOrder, cast.castId)
	while #logOrder > 96 do
		logs[table.remove(logOrder, 1)] = nil
	end
	stats.ended += 1
end

local function stepCast(cast, dt)
	local now = castNow(cast)
	if not frozenAt then
		if os.clock() < cast.hitStopUntil then
			cast.lag += dt
		elseif cast.lag > 0 then
			-- Catch back up to the server clock at 1.6x once the hit-stop ends (law 10).
			cast.lag = math.max(0, cast.lag - dt * 0.6)
		end
	end
	-- Hit-stop and the Studio hold pause this cast's emitters, including ones created mid-stop.
	local paused = frozenAt ~= nil or os.clock() < cast.hitStopUntil
	if paused or cast.emittersPaused then
		cast.emittersPaused = paused
		for _, e in cast.emitters do
			e.TimeScale = if paused then 0 else 1
		end
	end
	if now >= cast.tailUntil or now - cast.windupAt > MAX_LIFETIME then
		endCast(cast)
		return
	end
	local clock = now - cast.lag
	if not cast.auraStarted and wantsAura(cast) then
		local start, finish = auraWindow(cast)
		if clock >= start then
			cast.auraStarted = true
			startAura(cast, start, finish)
		end
	end
	if not cast.riserStarted and not cast.far and cast.tier.audioRiser and clock >= cast.windupAt and clock < cast.releaseAt then
		cast.riserStarted = true
		playCue(cast, "Riser", socketFrame(cast).Position, function()
			return socketFrame(cast).Position
		end)
	end
	if not cast.released and now >= cast.releaseAt then
		doRelease(cast)
	end
	if not cast.impacted and now >= (cast.contactAt or cast.releaseAt) + CONTACT_GRACE then
		impactMoment(cast, nil, nil)
	end
	for i = #cast.layers, 1, -1 do
		local layer = cast.layers[i]
		local ok, alive = pcall(layer.update, clock, dt)
		if not ok then
			warn("[CastDirector] layer failed: " .. tostring(alive))
			alive = false
		end
		if alive == false then
			pcall(layer.stop)
			table.remove(cast.layers, i)
		end
	end
end

local function step(dt)
	local ok, err = pcall(function()
		if next(casts) then
			rank()
		end
		for _, cast in casts do
			stepCast(cast, dt)
		end
		stepTracks()
		stepDim(dt)
		stepImpactFrame()
		stepVignette()
		stepBanner()
		stepCamera()
	end)
	if not ok then
		warn("[CastDirector] step failed: " .. tostring(err))
	end
end

local function ensureStarted()
	if started then
		return
	end
	started = true
	fxFolder()
	poolReady()
	RunService:BindToRenderStep("CastDirector", Enum.RenderPriority.Camera.Value + 1, step)
	Players.PlayerAdded:Connect(refreshFloorFilter)
end

-- ── Public API ──────────────────────────────────────────────────────────────────────────────────
function CastDirector.Enabled()
	return true
end

function CastDirector.ReduceFlashes()
	return Settings.ReduceFlashes()
end

local inert = setmetatable({ castId = nil, inert = true }, Handle)

function CastDirector.Begin(spec)
	if type(spec) ~= "table" or not CastDirector.Enabled() then
		stats.inert += 1
		return inert
	end
	ensureStarted()
	serial += 1
	local castId = spec.castId or ("director:" .. serial)
	local existing = casts[castId]
	if existing then
		return existing.handle
	end
	local tierName = normalizeTier(spec.tier, spec.slot)
	local tier = TIERS[tierName]
	local now = serverNow()
	local windupAt = spec.windupAt or now
	local releaseAt = spec.releaseAt or (windupAt + tier.defaultWindup)
	local contactAt = spec.contactAt
	local tailUntil = spec.tailUntil or ((contactAt or releaseAt) + tier.defaultTail)
	local origin = typeof(spec.origin) == "Vector3" and spec.origin or nil
	local direction = flat(spec.direction)
	local slot = normalizeSlot(spec.slot)
	local cast = {
		castId = castId,
		spec = spec,
		serial = serial,
		slot = slot,
		tierName = tierName,
		tier = tier,
		viewer = if spec.preview then "Preview" else viewerClass(spec),
		palette = normalizePalette(spec.palette),
		casterModel = spec.casterModel,
		socket = if type(spec.socket) == "function" then spec.socket else function()
			return nil
		end,
		windupAt = windupAt,
		releaseAt = releaseAt,
		contactAt = contactAt,
		tailUntil = math.max(tailUntil, releaseAt + 0.2),
		finisher = spec.finisher == true,
		isQ = slot == "Q" or tierName == "Ultimate",
		footprint = normalizeFootprint(spec.footprint, spec.token),
		beganAt = now,
		holdLag = 0,
		lag = 0,
		hitStopUntil = 0,
		quality = nil, -- set by rank() before anything is allocated
		mobile = isMobile(),
		used = {},
		peak = {},
		denied = {},
		particleLog = {},
		parts = {},
		instances = {},
		emitters = {},
		lightSlots = {},
		layers = {},
		contacts = 0,
		distance = 0,
	}
	for _, kind in KINDS do
		cast.used[kind], cast.peak[kind] = 0, 0
	end
	cast.origin = origin or socketFrame(cast).Position
	cast.direction = direction or flat(socketFrame(cast).LookVector) or -Vector3.zAxis
	cast.log = newLog(cast)
	cast.handle = setmetatable({ castId = castId, _cast = cast }, Handle)
	casts[castId] = cast
	stats.begins += 1
	refreshFloorFilter()
	rank()
	cast.log.distance = cast.distance
	cast.log.quality = cast.quality
	return cast.handle
end

function Handle:Release()
	local cast = self._cast
	if cast then
		doRelease(cast)
	end
end

function Handle:Contact(points, targets, opts)
	local cast = self._cast
	if cast then
		contact(cast, points, targets, opts)
	end
end

function Handle:End()
	local cast = self._cast
	if cast then
		endCast(cast)
	end
end

function Handle:Quality()
	return CastDirector.Quality(self.castId)
end

function Handle:Clock()
	return CastDirector.Clock(self.castId)
end

function CastDirector.Quality(castId)
	local cast = casts[castId]
	if cast then
		return cast.quality
	end
	local log = logs[castId]
	return log and log.quality or nil
end

function CastDirector.Clock(castId)
	local cast = casts[castId]
	return if cast then castClock(cast) else serverNow()
end

function CastDirector.Budget(castId)
	local cast = casts[castId]
	if not cast then
		local log = logs[castId]
		return log and log.budget
	end
	prune(cast)
	local caps = {}
	for _, kind in KINDS do
		caps[kind] = capOf(cast, kind)
	end
	return { quality = cast.quality, caps = caps, used = table.clone(cast.used), peak = table.clone(cast.peak), denied = table.clone(cast.denied) }
end

function CastDirector.Log(castId)
	local cast = casts[castId]
	return if cast then cast.log else logs[castId]
end

function CastDirector.Debug()
	local active = {}
	for castId, cast in casts do
		active[castId] = { tier = cast.tierName, viewer = cast.viewer, quality = cast.quality, distance = math.floor(cast.distance * 10) / 10 }
	end
	return {
		enabled = CastDirector.Enabled(),
		reduceFlashes = Settings.ReduceFlashes(),
		reducedEffects = Settings.Reduced(),
		active = active,
		fullNow = fullNow,
		fullPeak = fullPeak,
		highlightsLive = highlightsLive,
		exposureDelta = currentExposure,
		fovDelta = currentFov,
		shakeOffset = currentShake,
		peakOffset = peakOffset,
		impactActive = impact ~= nil,
		frozenTracks = (function()
			local n = 0
			for _ in frozenTracks do
				n += 1
			end
			return n
		end)(),
		frozen = frozenAt ~= nil,
		stats = table.clone(stats),
		optional = {
			VfxMeshPool = optionalModule("VfxMeshPool") ~= nil,
			AbilityFlipbookPlayer = optionalModule("AbilityFlipbookPlayer") ~= nil,
			GroundReaction = optionalModule("GroundReaction") ~= nil,
			EnemyReaction = optionalModule("EnemyReaction") ~= nil,
		},
	}
end

-- Replace the placeholder cues: fn(cue, info) returns true when it played the cue itself.
function CastDirector.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Effect-controller adapter ───────────────────────────────────────────────────────────────────
-- The migrated-cast marker (foundation interfaces, changed 29 Nov): CastAccepted carries an
-- abilityKit table; `kit` stays the species string on every cast. Version 1 is the shape built
-- here; a kit without a version is read as version 1.
local function abilityKitOf(payload)
	local kit = payload.abilityKit
	return if type(kit) == "table" and (kit.version == nil or kit.version == 1) then kit else nil
end

-- Every CastFX event of a migrated cast carries migrated = true (package 2), and its CastAccepted
-- carries abilityKit. The three effect controllers send such an event to the Director only and skip
-- the legacy draw, whatever its action name, so a pilot species never plays its old effect beside the
-- new one. Un-migrated events carry neither and keep today's path exactly.
function CastDirector.IsMigrated(payload)
	return type(payload) == "table" and (payload.migrated == true or payload.abilityKit ~= nil)
end

-- The owner's client predicts a manual cast from the legacy move table before the server answers.
-- For a migrated kit (package 2 picks the Studio fixture kit attribute first, then BatKit) the Director
-- draws the cast from CastAccepted, so the legacy prediction is skipped.
function CastDirector.SkipsLegacyPrediction(payload)
	if not CastDirector.Enabled() or not player or type(payload) ~= "table" then
		return false
	end
	if payload.ownerId ~= nil and payload.ownerId ~= player.UserId then
		return false
	end
	local kitId = player:GetAttribute("BatKit")
	if IS_STUDIO then
		local fixture = player:GetAttribute("AbilityFixtureKit")
		if type(fixture) == "string" and fixture ~= "" then
			kitId = fixture
		end
	end
	local pets = sharedPets()
	local kits = pets and optionalModule("AbilityKits", pets)
	if not kits or kitId == nil then
		return false
	end
	local ok, migrated = call(kits, "IsMigrated", kitId)
	return ok and migrated == true
end

-- True for a CastAccepted whose payload.abilityKit ~= nil (a
-- migrated cast) or for a later event of a cast the Director already tracks. Every un-migrated
-- cast has no abilityKit, answers false here and keeps its current path.
function CastDirector.Wants(kind, payload)
	if type(payload) ~= "table" then
		return false
	end
	local wanted
	if kind == "CastAccepted" then
		wanted = payload.abilityKit ~= nil and not payload.replay
	else
		wanted = payload.castId ~= nil and casts[payload.castId] ~= nil
	end
	if wanted then
		stats.wants += 1
	end
	return wanted
end

local function companionModel(userId, speciesId)
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if not companions then
		return nil
	end
	for _, model in companions:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == speciesId then
			return model
		end
	end
	return nil
end

local function kitPalette(speciesId)
	local pets = sharedPets()
	local kits = pets and optionalModule("AbilityKits", pets)
	if not kits or not speciesId then
		return nil
	end
	local ok, kit = call(kits, "Get", speciesId)
	return ok and type(kit) == "table" and kit.palette or nil
end

local function contactFrom(payload)
	local points, targets = {}, {}
	if type(payload.hits) == "table" then
		for _, hit in payload.hits do
			if typeof(hit.position) == "Vector3" then
				table.insert(points, hit.position)
			end
			-- model is set only by the Studio fixture adapter; server hits resolve by enemyId.
			table.insert(targets, { enemyId = hit.enemyId, model = hit.model })
		end
	end
	if not payload.hitsAlreadyShown and type(payload.targets) == "table" and #targets == 0 then
		for _, target in payload.targets do
			if typeof(target.hitPoint) == "Vector3" then
				table.insert(points, target.hitPoint)
			end
			table.insert(targets, { enemyId = target.enemyId })
		end
	end
	if typeof(payload.point) == "Vector3" then
		table.insert(points, 1, payload.point)
	end
	return points, targets
end

-- context (optional, from the calling controller): { speciesId, socket = fn() -> CFrame, casterModel }
function CastDirector.Event(kind, payload, context)
	if not CastDirector.Enabled() or type(payload) ~= "table" then
		return
	end
	stats.events += 1
	if kind == "CastAccepted" then
		local kit = abilityKitOf(payload)
		if not kit or payload.replay or casts[payload.castId] then
			return
		end
		local caster = type(kit.caster) == "table" and kit.caster or {}
		local userId = caster.userId or payload.ownerId
		local kindName = caster.kind or (if payload.actor == "Player" then "avatar" else "pet")
		local speciesId = kit.speciesId or (context and context.speciesId)
		if kindName == "avatar" then
			-- The avatar's universal cast clip for this key (PetController -> AvatarCastAnimator).
			local slot = kit.slot or payload.slot
			if type(slot) == "string" then
				slot = table.find(LEGACY_SLOT, slot) or (if slot == "MB1" then 1 else nil)
			end
			Pets.Pose(userId, payload.action, kit.windupAt or payload.acceptedAt, kit.releaseAt or payload.releaseAt,
				"Player", payload.aim, payload.solo, payload.targetId, slot)
		end
		local casterModel = context and context.casterModel
		if not casterModel then
			if kindName == "avatar" then
				local owner = Players:GetPlayerByUserId(userId)
				casterModel = owner and owner.Character
			else
				casterModel = companionModel(userId, speciesId)
			end
		end
		local socket = context and context.socket
		if type(socket) ~= "function" or kit.speciesId ~= nil then
			local socketName = if kindName == "avatar" then "Hand" else "CastOrigin"
			socket = function()
				return Pets.GetSocket(userId, socketName, if kindName == "pet" then speciesId else nil)
			end
		end
		local origin = typeof(payload.origin) == "Vector3" and payload.origin or nil
		local direction = payload.direction
		if typeof(direction) ~= "Vector3" and origin and typeof(payload.aim) == "Vector3" then
			direction = payload.aim - origin
		end
		CastDirector.Begin({
			castId = payload.castId,
			speciesId = speciesId,
			audioKit = if CastAudio.Profile(kit.kitId) then kit.kitId else speciesId,
			slot = kit.slot or payload.slot,
			beat = kit.beat,
			tier = kit.tier,
			moveName = kit.name or kit.moveName or payload.moveName or payload.action,
			casterModel = casterModel,
			socket = socket,
			origin = origin,
			direction = direction,
			footprint = kit.footprint or kit.token,
			token = kit.token,
			archetype = kit.archetype,
			windupAt = kit.windupAt or payload.acceptedAt,
			releaseAt = kit.releaseAt or payload.releaseAt,
			contactAt = kit.contactAt,
			tailUntil = kit.tailUntil,
			palette = kit.palette or kitPalette(speciesId),
			finisher = kit.finisher,
			caster = { kind = kindName, userId = userId, teamSlot = caster.teamSlot },
		})
		return
	end
	local cast = casts[payload.castId]
	if not cast then
		if kind == "CastPulse" then
			stats.latePulses += 1
		end
		return
	end
	if kind == "CastReleased" then
		doRelease(cast)
	elseif kind == "CastPulse" then
		-- Burn ticks (beat "burn", hazard ticks) and pulses after CastResolved add no camera, light or
		-- ring: the residue belongs to the move and package 5, and the tail is already playing.
		if cast.resolved or payload.beat == "burn" or payload.burn ~= nil or payload.fieldId ~= nil then
			stats.ignoredPulses += 1
			return
		end
		local points, targets = contactFrom(payload)
		contact(cast, points, targets, { beat = payload.beat, phase = payload.phase })
	elseif kind == "CastResolved" then
		if payload.outcome == "canceled" then
			endCast(cast)
			return
		end
		cast.resolved = true
		local points, targets = contactFrom(payload)
		contact(cast, points, targets, { phase = payload.phase, resolved = true })
	elseif kind == "CastRejected" then
		endCast(cast)
	end
	-- CastVerb and CasterMove need nothing here: package 5 reads verbs itself, and attached
	-- layers already follow the socket every frame.
end

-- ── Studio test entry points ────────────────────────────────────────────────────────────────────
local fixtures

local function fixtureFolder()
	if fixtures and fixtures.Parent then
		return fixtures
	end
	fixtures = Instance.new("Folder")
	fixtures.Name = "CastDirectorFixtures"
	fixtures.Parent = Workspace
	refreshFloorFilter()
	return fixtures
end

local function fixturePart(parent, size, cframe, color, material, transparency)
	local p = newPart("Fixture")
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Parent = parent
	return p
end

local function dummyModel(name, height, color, attributes)
	local model = Instance.new("Model")
	model.Name = name
	local body = fixturePart(model, Vector3.new(height * 0.5, height * 0.62, height * 0.42), CFrame.new(0, height * 0.31, 0), color)
	body.Name = "Body"
	local head = fixturePart(model, Vector3.one * height * 0.34, CFrame.new(0, height * 0.79, -height * 0.05), color:Lerp(WHITE, 0.25))
	head.Name = "Head"
	local socket = Instance.new("Attachment")
	socket.Name = "CastOrigin"
	socket.Position = Vector3.new(height * 0.12, -height * 0.05, -height * 0.2)
	socket.Parent = head
	body.PivotOffset = CFrame.new(0, -height * 0.31, 0) -- pivot at the feet
	model.PrimaryPart = body
	for key, value in attributes or {} do
		model:SetAttribute(key, value)
	end
	model.Parent = fixtureFolder()
	return model, socket
end

local function drawFootprint(fp, origin, direction, color)
	local group = Instance.new("Model")
	group.Name = "Footprint_" .. tostring(fp.token or fp.kind)
	local floorY = floorBelow(origin, 20).Y + 0.08
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local right = direction:Cross(UP).Unit
	local function edge(a, b)
		local span = (b - a).Magnitude
		if span > 0.05 then
			fixturePart(group, Vector3.new(0.3, 0.12, span), CFrame.lookAt((a + b) / 2, b), color, Enum.Material.Neon, 0.35)
		end
	end
	local function arc(center, radius, from, to, sides)
		local last
		for i = 0, sides do
			local a = from + (to - from) * i / sides
			local p = center + (direction * math.cos(a) + right * math.sin(a)) * radius
			if last then
				edge(last, p)
			end
			last = p
		end
	end
	if fp.kind == "lane" then
		local w, l = fp.width / 2, fp.length
		local c1, c2 = base - right * w, base + right * w
		edge(c1, c2)
		edge(c1, c1 + direction * l)
		edge(c2, c2 + direction * l)
		edge(c1 + direction * l, c2 + direction * l)
	elseif fp.kind == "fan" then
		local half = math.rad(fp.angle / 2)
		arc(base, fp.radius, -half, half, 20)
		edge(base, base + (direction * math.cos(-half) + right * math.sin(-half)) * fp.radius)
		edge(base, base + (direction * math.cos(half) + right * math.sin(half)) * fp.radius)
	else
		local center = typeof(fp.center) == "Vector3" and Vector3.new(fp.center.X, floorY, fp.center.Z) or base
		arc(center, fp.radius, 0, math.pi * 2, 36)
		if fp.kind == "ring" and fp.inner then
			arc(center, fp.inner, 0, math.pi * 2, 28)
		end
	end
	group.Parent = fixtureFolder()
	return group
end

local DEFAULT_TEST_FOOTPRINT = { Light = "F-S", Medium = "L-M", Heavy = "D-L", Ultimate = "D-XL" }

local function avatarRoot()
	local character = player and player.Character
	return character and character:FindFirstChild("HumanoidRootPart"), character
end

local function handSocket()
	return Pets.GetSocket(player.UserId, "Hand")
end

-- Plays one fixture cast. opts: viewer ("OwnerManual" | "OwnerPet" | "Other"), distance (Other),
-- footprint (token or table), windup, travel, tail, targets (count, default 3), finisher, phases,
-- moveName, palette, casterModel/socket (override), origin/direction, freezeAt ("windup" |
-- "release" | "impact" | "tail" with optional freezeOffset), wait (yield until it ends and return
-- its log), noOutline.
function CastDirector.Test(tierName, opts)
	assert(IS_STUDIO, "CastDirector.Test runs in Studio only")
	opts = opts or {}
	local tier = TIERS[normalizeTier(tierName, nil)]
	local root = avatarRoot()
	if not root then
		return { error = "No avatar" }
	end
	local cleanup = {}
	local viewer = opts.viewer or "OwnerManual"
	local look = flat(root.CFrame.LookVector) or -Vector3.zAxis
	local casterModel, socket, caster = opts.casterModel, opts.socket, nil
	if viewer == "OwnerManual" then
		casterModel = casterModel or player.Character
		socket = socket or function()
			return handSocket() or root.CFrame
		end
		caster = { kind = "avatar", userId = player.UserId }
	elseif viewer == "OwnerPet" then
		if not casterModel then
			local model, attachment = dummyModel("FixturePet", 3.2, Color3.fromRGB(90, 200, 160), { OwnerUserId = player.UserId, SpeciesId = "T00" })
			casterModel = model
			local angle0 = opts.orbitPhase or 0
			local spin = opts.orbitSpeed or 1.4
			local radius = opts.orbitRadius or 8
			local function orbit()
				local r = root.Parent and root
				if not r then
					return
				end
				local a = angle0 + os.clock() * spin
				local p = floorBelow(r.Position, 10) + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
				model:PivotTo(CFrame.lookAlong(p, Vector3.new(-math.sin(a), 0, math.cos(a)) * (if spin >= 0 then 1 else -1)))
			end
			orbit()
			local conn = RunService.RenderStepped:Connect(orbit)
			table.insert(cleanup, function()
				conn:Disconnect()
			end)
			table.insert(cleanup, function()
				model:Destroy()
			end)
			socket = socket or function()
				return attachment.WorldCFrame
			end
		end
		caster = { kind = "pet", userId = player.UserId, teamSlot = opts.teamSlot or 2 }
	else
		local distance = opts.distance or 40
		local side = look:Cross(UP).Unit
		local spot = root.Position + look * (distance * 0.75) + side * (distance * 0.66)
		spot = floorBelow(spot, 30)
		local face = flat(root.Position - spot) or look
		face = (face + side * 0.8).Unit
		local model, attachment = dummyModel("FixtureOtherPlayer", 5, Color3.fromRGB(210, 150, 90), { OwnerUserId = -1 })
		model:PivotTo(CFrame.lookAlong(spot, face))
		casterModel = model
		socket = socket or function()
			return attachment.WorldCFrame
		end
		caster = { kind = "avatar", userId = -1 }
		table.insert(cleanup, function()
			model:Destroy()
		end)
	end
	local sock = socket()
	local origin = opts.origin or Vector3.new(sock.Position.X, floorBelow(sock.Position, 12).Y, sock.Position.Z)
	local direction = opts.direction or (if viewer == "Other" then flat(casterModel:GetPivot().LookVector) else look)
	local fp = normalizeFootprint(opts.footprint or DEFAULT_TEST_FOOTPRINT[tier.name])
	local probe = { origin = origin, direction = direction, footprint = fp }
	local center = footprintCenter(probe)
	if not opts.noOutline then
		local outline = drawFootprint(fp, origin, direction, Color3.fromRGB(255, 230, 120))
		table.insert(cleanup, function()
			outline:Destroy()
		end)
	end
	-- Dummy targets inside the stated footprint.
	local targets = {}
	local count = opts.targets or 3
	local right = direction:Cross(UP).Unit
	for i = 1, count do
		local u = (i - (count + 1) / 2) / math.max(1, count)
		local spot
		if fp.kind == "lane" then
			spot = origin + direction * (fp.length * (0.35 + 0.15 * i / count)) + right * (u * fp.width * 0.7)
		elseif fp.kind == "fan" then
			local a = u * math.rad(fp.angle) * 0.7
			spot = origin + (direction * math.cos(a) + right * math.sin(a)) * fp.radius * 0.6
		else
			local a = (i - 1) / count * math.pi * 2 + 0.4
			spot = center + (direction * math.cos(a) + right * math.sin(a)) * fp.radius * 0.5
		end
		spot = floorBelow(spot, 20)
		local mob = dummyModel("FixtureMob" .. i, 4, Color3.fromRGB(196, 72, 72), { EnemyId = "fixture-mob-" .. i })
		mob:PivotTo(CFrame.lookAlong(spot, flat(origin - spot) or -direction))
		table.insert(targets, mob)
		table.insert(cleanup, function()
			mob:Destroy()
		end)
	end
	local now = serverNow()
	local windupAt = now + 0.05
	local releaseAt = windupAt + (opts.windup or tier.defaultWindup)
	local contactAt = releaseAt + (opts.travel or tier.defaultTravel)
	local tailUntil = contactAt + (opts.tail or tier.defaultTail)
	local handle = CastDirector.Begin({
		castId = opts.castId or ("fixture:" .. tier.name .. ":" .. viewer .. ":" .. serial + 1),
		speciesId = "T00",
		slot = opts.slot or (if tier.name == "Light" then "M1" elseif tier.name == "Medium" then "F" elseif tier.name == "Heavy" then "E" else "Q"),
		tier = tier.name,
		moveName = opts.moveName or ("Fixture " .. tier.name),
		casterModel = casterModel,
		socket = socket,
		origin = origin,
		direction = direction,
		footprint = fp,
		windupAt = windupAt,
		releaseAt = releaseAt,
		contactAt = contactAt,
		tailUntil = tailUntil,
		palette = opts.palette,
		finisher = if opts.finisher == nil then tier.name == "Light" else opts.finisher,
		caster = caster,
	})
	local castId = handle.castId
	local points = {}
	for _, mob in targets do
		table.insert(points, mob:GetPivot().Position)
	end
	table.insert(points, 1, center)
	-- Fixture events wait on the cast's own clock, so a Studio hold also holds them.
	local function at(time, fn)
		task.spawn(function()
			while true do
				local cast = casts[castId]
				local current = if cast then castNow(cast) else Workspace:GetServerTimeNow()
				if current >= time then
					break
				end
				task.wait()
			end
			fn()
		end)
	end
	at(releaseAt, function()
		handle:Release()
	end)
	at(contactAt, function()
		handle:Contact(points, if opts.miss then {} else targets)
	end)
	for index, phaseAt in opts.phases or {} do
		at(contactAt + phaseAt, function()
			handle:Contact({ center }, targets, { phase = index + 1 })
		end)
	end
	if opts.freezeAt then
		local marks = { windup = (windupAt + releaseAt) / 2, release = releaseAt + 0.03, impact = contactAt, tail = contactAt + 0.4 }
		local mark = (marks[opts.freezeAt] or contactAt) + (opts.freezeOffset or 0)
		at(mark, function()
			if opts.freezeAt == "impact" then
				RunService.RenderStepped:Wait() -- let the impact frame render its first frame
			end
			CastDirector.Freeze()
		end)
	end
	local done = false
	at(tailUntil + 0.2, function()
		handle:End()
		for _, fn in cleanup do
			pcall(fn)
		end
		done = true
	end)
	if opts.wait then
		while not done do
			task.wait(0.1)
			if frozenAt then
				break
			end
		end
		return CastDirector.Log(castId)
	end
	return { castId = castId, viewer = viewer, tier = tier.name, windup = releaseAt - windupAt, endsIn = tailUntil - now }
end

-- Crowd test: the owner's manual cast, five owner pets on their own clocks (two pet Qs whose
-- peaks would land 0.8 s apart, to exercise the stagger) and another player's cast at 40 and at
-- 120 studs. Returns per-cast logs and the frame-time sample.
function CastDirector.CrowdTest(opts)
	assert(IS_STUDIO, "CastDirector.CrowdTest runs in Studio only")
	opts = opts or {}
	local samples, baseline = {}, {}
	local sampling = "baseline"
	local conn = RunService.RenderStepped:Connect(function(dt)
		if sampling == "baseline" then
			table.insert(baseline, dt)
		elseif sampling == "crowd" then
			table.insert(samples, dt)
		end
	end)
	task.wait(1)
	sampling = "crowd"
	fullPeak = 0
	peakOffset = 0
	local ids = {}
	local function run(delay, tier, o)
		task.delay(delay, function()
			local r = CastDirector.Test(tier, o)
			if r and r.castId then
				table.insert(ids, r.castId)
			end
		end)
	end
	local manualTier = opts.manualTier or "Ultimate"
	run(0.0, manualTier, { viewer = "OwnerManual", castId = "crowd:owner", moveName = "Owner " .. manualTier, phases = { 0.9 } })
	run(0.25, "Ultimate", { viewer = "OwnerPet", castId = "crowd:petQ1", orbitPhase = 0, orbitRadius = 8, targets = 2, windup = 1.0, noOutline = true })
	run(1.05, "Ultimate", { viewer = "OwnerPet", castId = "crowd:petQ2", orbitPhase = 1.3, orbitRadius = 9, targets = 2, windup = 1.0, noOutline = true })
	run(0.4, "Heavy", { viewer = "OwnerPet", castId = "crowd:petE", orbitPhase = 2.5, orbitRadius = 10, targets = 2, noOutline = true })
	run(0.55, "Medium", { viewer = "OwnerPet", castId = "crowd:petR", orbitPhase = 3.8, orbitRadius = 7, targets = 2, noOutline = true })
	for beat = 0, 2 do
		run(0.3 + beat * 0.5, "Light", { viewer = "OwnerPet", castId = "crowd:petM1:" .. beat, orbitPhase = 5, orbitRadius = 6, targets = 1, finisher = beat == 2, noOutline = true })
	end
	run(0.6, "Heavy", { viewer = "Other", distance = 40, castId = "crowd:other40", targets = 2 })
	run(0.9, "Ultimate", { viewer = "Other", distance = 120, castId = "crowd:other120", targets = 2, noOutline = true })
	task.wait(opts.duration or 6.5)
	sampling = "done"
	conn:Disconnect()
	local function summary(list)
		if #list == 0 then
			return {}
		end
		local sorted = table.clone(list)
		table.sort(sorted)
		local sum = 0
		for _, v in sorted do
			sum += v
		end
		local function ms(v)
			return math.floor(v * 100000 + 0.5) / 100
		end
		return { frames = #sorted, meanMs = ms(sum / #sorted), p50Ms = ms(sorted[math.ceil(#sorted * 0.5)]), p95Ms = ms(sorted[math.ceil(#sorted * 0.95)]), maxMs = ms(sorted[#sorted]) }
	end
	local result = { casts = {}, frameTime = { baseline = summary(baseline), crowd = summary(samples) }, fullPeak = fullPeak, peakCameraOffset = peakOffset, highlightsLive = highlightsLive }
	for _, castId in ids do
		local log = CastDirector.Log(castId)
		if log then
			result.casts[castId] = {
				viewer = log.viewer,
				tier = log.tier,
				quality = log.quality,
				qualities = log.qualities,
				distance = log.distance,
				far = log.far,
				shake = log.shake,
				fov = log.fov,
				exposure = log.exposure,
				impactFrames = log.impactFrames,
				impactSkipped = log.impactSkipped,
				vignettePulses = log.vignettePulses,
				hitStop = log.hitStop,
				staggered = log.staggered,
				rings = log.rings,
				lights = log.lights,
				lightsDucked = log.lightsDucked or 0,
				dustCulled = log.dustCulled or 0,
				aura = log.aura,
				banner = log.banner,
				budget = log.budget,
				times = log.times,
			}
		end
	end
	return result
end

-- Studio review hold: stops every cast's clock, the impact frame and the camera so a still can be
-- taken; Thaw() resumes each cast from where it stopped.
function CastDirector.Freeze()
	assert(IS_STUDIO, "Studio only")
	if frozenAt then
		return false
	end
	frozenAt = Workspace:GetServerTimeNow()
	frozenClock = os.clock()
	for _, cast in casts do
		for _, e in cast.emitters do
			e.TimeScale = 0
		end
	end
	return true
end

function CastDirector.Thaw()
	assert(IS_STUDIO, "Studio only")
	if not frozenAt then
		return false
	end
	local held = Workspace:GetServerTimeNow() - frozenAt
	frozenTotal += os.clock() - frozenClock
	for _, cast in casts do
		cast.holdLag += held
	end
	frozenAt, frozenClock = nil, nil
	return true
end

function CastDirector.EndAll()
	for _, cast in casts do
		endCast(cast)
	end
	if fixtures then
		fixtures:Destroy()
		fixtures = nil
	end
end

-- Command-bar code runs in a separate Luau VM, so Studio verification reaches this live module
-- through a BindableFunction on the local player (never created outside Studio).
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("CastDirectorStudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "CastDirectorStudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = CastDirector[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

-- Phase 2: species hero layers. controllers/AbilitySpecies/<ID> modules listen to CastFX themselves
-- (filtered by their own kit) and draw that species' hero shapes and cast performance.
function CastDirector.HandleFor(castId)
	local cast = casts[castId]
	return cast and cast.handle or nil
end
local speciesFolder = script.Parent:FindFirstChild("AbilitySpecies")
if speciesFolder then
	for _, module in speciesFolder:GetChildren() do
		if module:IsA("ModuleScript") then
			task.defer(function()
				local ok, err = pcall(require, module)
				if not ok then warn("[CastDirector] species " .. module.Name .. ": " .. tostring(err)) end
			end)
		end
	end
end

return CastDirector
