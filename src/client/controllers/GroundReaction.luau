--!nonstrict
-- Ground reaction for the pet ability overhaul (package 5): cracks, scorch and the power's residue
-- sized to the footprint, studded brick debris in the floor's own sampled colour, a raised crater
-- rim at Ultimate, and the law 11 warning fade.
--
-- Design: reference-analysis/build/production/pet-ability-overhaul.md (laws 7, 9, 11; the
-- spectacle stack ground-mark, debris and Reduced Effects rows; rarity Tier 2 residue 4 s).
-- Seams: pet-ability-overhaul/foundation-interfaces.md, "Package 5 publishes".
--
-- Gated. Every entry point returns nil unless ReplicatedStorage.AbilityOverhaul == true. Only the
-- Cast Director (migrated casts), EnemyReaction (CastVerb, which only migrated casts emit) and the
-- Studio-only fixture call it, so un-migrated casts never reach this module.
--
--   GroundReaction.Mark({ position, footprint, kind, residue, color, palette, lifetime, tier,
--                         rarityTier, burnUntil, lit, direction, quality, seed }) -> handle?
--       footprint: a token ("D-M", "L-L", ...), a radius number, or a table
--       { shape = "Disc"|"Lane"|"Fan"|"Ring"|"Multi"|"Path", radius, width, length, angle (deg),
--         inner, outer, origin, direction, parts, points }. A lane with no origin is centred on
--       `position`. kind: "crack" | "scorch" | "residue" | "impact" (all three, the default), or a
--       list. Lifetimes: Medium 1.5 s, Heavy 3 s, Ultimate 5 s; residue at least 4 s from rarity
--       Tier 2; a Burn mark (burnUntil = server time) keeps its residue lit until exactly then.
--   GroundReaction.Debris({ position, radius, count, crater, quality, tier, direction, footprint,
--                           lifetime, upSpeed, spread, seed }) -> handle?   (6 / 14 / 30 by tier)
--   GroundReaction.Burst({ points, color, material, transparency, size, speed, up, life, shape,
--                          quality }) -> handle?   (shard bursts for shatter and glyph detonation)
--   GroundReaction.Streak({ from, to, width, color, lifetime, grow, quality }) -> handle?
--   GroundReaction.Puff(position, { color, size, count, quality })
--   GroundReaction.Sigil({ position, radius, lifetime, palette, key }) -> handle?   (ground Mark)
--   GroundReaction.DetonateSigil(position, quality?) -> boolean
--   GroundReaction.WarningFactor(position, anyHeight?) -> 0.35 inside an active enemy warning, else 1
--   GroundReaction.Sample(position) -> { color, material, source, y, name }
--       source: "Dressing" (non-queryable floor dressing over the collision floor), "Part", "Terrain"
--   GroundReaction.End(handle) · Clear() · Enabled() · Reduced(quality) · KitState() · DebugState() · Test(...)
--
-- Every piece is a pooled, anchored part with CanCollide, CanQuery and CanTouch false and no shadow,
-- under Workspace.AbilityReactionLocal. Debris uses package 3's VfxMeshPool brick meshes (BrickChunk,
-- BrickPlate, StudCluster, CraterRim) through an optional require once they have loaded, else native
-- studded parts. Each debris effect acquires under its own castId and frees with ReleaseCast. Scorch,
-- residue and sigil films are SurfaceGuis on a fixed top face at a fixed PixelsPerStud with an
-- explicit MaxDistance (AGENTS.md world-space UI rule).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local feedback = script.Parent.Parent:WaitForChild("feedback")
local Settings = require(feedback:WaitForChild("Settings"))

local GroundReaction = {}

local isStudio = RunService:IsStudio()
local player = Players.LocalPlayer

-- ── Tunables (design: spectacle stack) ───────────────────────────────────────────────────────────
local WARNING_TAG = "EchowingCombatWarning"
local WARNING_FADE = 0.35 -- law 11: player ground layers inside an enemy warning keep 35% opacity
local WARNING_CLEAR = 4 -- law 11: nothing opaque sits below 4 studs inside a warning
local LIFETIME = { Light = 0, Medium = 1.5, Heavy = 3, Ultimate = 5 }
local RARITY_RESIDUE = 4 -- rarity Tier 2 and up: ground residue lasts 4 s
local DEBRIS = { Light = 0, Medium = 6, Heavy = 14, Ultimate = 30 }
local CRACKS = { -- main cracks, segments per crack, branches
	Light = { 0, 0, 0 },
	Medium = { 4, 2, 0 },
	Heavy = { 5, 3, 2 },
	Ultimate = { 6, 3, 4 },
}
local RESIDUE_COUNT = { Light = 0, Medium = 6, Heavy = 10, Ultimate = 12 }
local TILES = { Light = 0, Medium = 0, Heavy = 4, Ultimate = 0 } -- uplifted floor tiles (Ultimate uses the rim)
local GRAVITY = 120 -- debris reads floatier than the 196 default
local SURFACE_PPS = 6
local SURFACE_CUTOFF = 320 -- scorch and residue film stay legible beyond the 90-stud "full" ring
local POOL_CAP = 600
local HIDDEN = CFrame.new(0, -5000, 0)
local BLACK = Color3.new(0.05, 0.045, 0.05)
local WHITE = Color3.new(1, 1, 1)
local DEFAULT_PALETTE = {
	core = Color3.fromRGB(255, 250, 235),
	saturated = Color3.fromRGB(255, 176, 64),
	dark = Color3.fromRGB(38, 28, 44),
}

-- The power's residue, by style. `lit` styles start as Neon and cool to a floor-tinted remains.
local RESIDUE = {
	energy = { kind = "block", lit = true, size = Vector3.new(0.9, 0.12, 0.9), diamond = true, mix = 0.45 },
	fire = { kind = "block", lit = true, size = Vector3.new(0.55, 0.3, 0.55), flicker = 11, mix = 0.6, ember = true },
	electric = { kind = "block", lit = true, size = Vector3.new(0.14, 0.1, 1.8), flicker = 22, mix = 0.4, crawl = true },
	ice = { kind = "wedge", size = Vector3.new(0.7, 1.4, 0.9), material = Enum.Material.Glass, transparency = 0.2, spike = true, mix = 0.15 },
	ink = { kind = "cyl", size = Vector3.new(0.08, 2.2, 2.2), material = Enum.Material.SmoothPlastic, reflect = 0.3, puddle = true, mix = 0.12, dark = true },
	sand = { kind = "wedge", size = Vector3.new(1.2, 0.6, 1.2), material = Enum.Material.Sand, pile = true, mix = 0.5 },
}
GroundReaction.ResidueStyles = RESIDUE

-- Footprint tokens from the design ("Footprint tokens"). Package 2's FootprintTokens module is
-- preferred when present; this table is the stand-in.
local TOKENS = {
	["L-S"] = { shape = "Lane", width = 16, length = 50 },
	["L-M"] = { shape = "Lane", width = 20, length = 70 },
	["L-L"] = { shape = "Lane", width = 26, length = 95 },
	["L-XL"] = { shape = "Lane", width = 34, length = 130 },
	["D-S"] = { shape = "Disc", radius = 16 },
	["D-M"] = { shape = "Disc", radius = 22 },
	["D-L"] = { shape = "Disc", radius = 30 },
	["D-XL"] = { shape = "Disc", radius = 40 },
	["F-S"] = { shape = "Fan", angle = 120, radius = 24 },
	["F-M"] = { shape = "Fan", angle = 140, radius = 32 },
	["F-L"] = { shape = "Fan", angle = 160, radius = 42 },
}

-- ── Optional package seams ───────────────────────────────────────────────────────────────────────
local function optional(parent, ...)
	local node = parent
	for _, name in { ... } do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("ModuleScript") then
		local ok, result = pcall(require, node)
		if ok then
			return result
		end
	end
	return nil
end

local FootprintTokens -- package 2, resolved lazily
local MeshPool, MeshKit -- package 3
local Flipbooks -- package 4
local seamsResolved = false
local function resolveSeams()
	if seamsResolved then
		return
	end
	seamsResolved = true
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
	FootprintTokens = optional(sharedFolder, "Pets", "FootprintTokens")
	MeshKit = optional(sharedFolder, "Vfx", "MeshKit")
	MeshPool = optional(script.Parent, "VfxMeshPool")
	Flipbooks = optional(script.Parent, "AbilityFlipbookPlayer")
end

-- ── Gating and quality ───────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end
GroundReaction.Enabled = enabled

-- Server clock. In Studio, Workspace.ReactionFrozenAt (a server time) holds every reaction on that
-- moment for review captures, the way EnemyFxFrozenAt holds enemy casts.
local function now()
	if isStudio then
		local held = Workspace:GetAttribute("ReactionFrozenAt")
		if type(held) == "number" then
			return held
		end
	end
	return Workspace:GetServerTimeNow()
end
GroundReaction.Now = now

-- quality: "Full" | "Reduced" (CastDirector.Quality), a VfxPlayer number (1 = reduced) or nil
-- (the player's ReducedEffects setting).
local function reduced(quality)
	if quality == "Reduced" or quality == 1 then
		return true
	elseif quality == "Full" or quality == 2 or quality == 3 then
		return false
	end
	return Settings.Reduced()
end
GroundReaction.Reduced = reduced

local function tierName(tier)
	if tier == "Light" or tier == "Medium" or tier == "Heavy" or tier == "Ultimate" then
		return tier
	end
	if type(tier) == "number" then
		return ({ "Light", "Medium", "Heavy", "Ultimate" })[math.clamp(math.floor(tier), 1, 4)]
	end
	return "Medium"
end
GroundReaction.TierName = tierName

-- ── Containers and pool ──────────────────────────────────────────────────────────────────────────
local localFolder
local function folder()
	if localFolder and localFolder.Parent then
		return localFolder
	end
	localFolder = Workspace:FindFirstChild("AbilityReactionLocal")
	if not localFolder then
		localFolder = Instance.new("Folder")
		localFolder.Name = "AbilityReactionLocal"
		localFolder.Parent = Workspace
	end
	return localFolder
end
GroundReaction.Folder = folder

local pools = {} -- [kind] = { free = { part } }
local created = 0
local live = 0

local function basePart(kind)
	local part
	if kind == "wedge" then
		part = Instance.new("WedgePart")
	else
		part = Instance.new("Part")
		if kind == "cyl" then
			part.Shape = Enum.PartType.Cylinder
		elseif kind == "ball" then
			part.Shape = Enum.PartType.Ball
		end
	end
	part.Name = "Reaction_" .. kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Locked = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Transparency = 1
	part.CFrame = HIDDEN
	part:SetAttribute("ReactionKind", kind)
	if kind == "decal" then
		part.Size = Vector3.new(4, 0.05, 4)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Film"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = SURFACE_PPS
		gui.MaxDistance = SURFACE_CUTOFF
		gui.AlwaysOnTop = false
		gui.LightInfluence = 1
		gui.Brightness = 1
		gui.ClipsDescendants = true
		gui.ResetOnSpawn = false
		gui.Enabled = false
		gui.Parent = part
	end
	part.Parent = folder()
	created += 1
	return part
end

local function acquire(kind)
	local pool = pools[kind]
	if not pool then
		pool = { free = {} }
		pools[kind] = pool
	end
	local part = table.remove(pool.free)
	if not part or not part.Parent then
		if created >= POOL_CAP then
			return nil
		end
		part = basePart(kind)
	end
	live += 1
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0
	part.Transparency = 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.FrontSurface = Enum.SurfaceType.Smooth
	return part
end

local function release(part)
	if not part then
		return
	end
	local kind = part:GetAttribute("ReactionKind")
	part.Transparency = 1
	part.CFrame = HIDDEN
	if kind == "decal" then
		local gui = part:FindFirstChild("Film")
		if gui then
			gui.Enabled = false
			for _, child in gui:GetChildren() do
				if child:IsA("GuiObject") then
					child.Visible = false
				end
			end
		end
	end
	local pool = pools[kind]
	if pool then
		table.insert(pool.free, part)
	end
	live = math.max(0, live - 1)
end

GroundReaction.Pool = { Acquire = acquire, Release = release }

-- ── Floor sampling ───────────────────────────────────────────────────────────────────────────────
local IGNORE_NAMES = { "AbilityReactionLocal", "EnemyActors", "EnemyWarnings", "EchowingVFXLive", "FeedbackWorld" }
local function sampleParams(extra)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, name in IGNORE_NAMES do
		local item = Workspace:FindFirstChild(name)
		if item then
			table.insert(ignore, item)
		end
	end
	if Workspace.CurrentCamera then
		table.insert(ignore, Workspace.CurrentCamera)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, model in CollectionService:GetTagged("BatEnemy") do
		table.insert(ignore, model)
	end
	if extra then
		for _, item in extra do
			table.insert(ignore, item)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- The world dresses its collision floors with paving, joint beds and flags that have CanQuery off, so
-- a raycast passes through what the player sees and lands on the collision floor beneath (measured on
-- CalibrationYard.Court: the visible CutStoneApron flag is #CAD1C4, the floor under it #95C65E). A grid
-- index of the non-queryable, near-flat parts under Workspace.WorldReview finds the visible top.
local DRESS_CELL = 24
local DRESS_ROOT = "WorldReview"
local dressGrid = nil -- [cellKey] = { entry }
local dressByPart = {}
local function dressKey(cx, cz)
	return cx * 65536 + cz
end
local function dressEntry(part)
	if not part:IsA("BasePart") or part.CanQuery or part.Transparency >= 0.5 then
		return nil
	end
	-- Which local axis points up: its half size is the part's vertical half extent.
	local cf = part.CFrame
	local ax = { math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(-cf.LookVector.Y) }
	local axis = if ax[1] >= ax[2] and ax[1] >= ax[3] then 1 elseif ax[2] >= ax[3] then 2 else 3
	if ax[axis] < 0.94 then
		return nil -- tilted dressing (ramps, leaning slabs) is not a floor
	end
	local size = part.Size
	local halves = { size.X * 0.5, size.Y * 0.5, size.Z * 0.5 }
	local vertical = halves[axis]
	if vertical > 2 then
		return nil -- props and walls; floor dressing is thin
	end
	return { part = part, axis = axis, halves = halves, top = cf.Position.Y + vertical, color = part.Color, material = part.Material }
end
local function dressInsert(part)
	local entry = dressEntry(part)
	if not entry then
		return
	end
	local p, s = part.Position, part.Size
	local reach = math.max(s.X, s.Z, s.Y) * 0.5
	local cells = {}
	for cx = math.floor((p.X - reach) / DRESS_CELL), math.floor((p.X + reach) / DRESS_CELL) do
		for cz = math.floor((p.Z - reach) / DRESS_CELL), math.floor((p.Z + reach) / DRESS_CELL) do
			local key = dressKey(cx, cz)
			local list = dressGrid[key]
			if not list then
				list = {}
				dressGrid[key] = list
			end
			table.insert(list, entry)
			table.insert(cells, key)
		end
	end
	entry.cells = cells
	dressByPart[part] = entry
end
local function dressRemove(part)
	local entry = dressByPart[part]
	if not entry then
		return
	end
	dressByPart[part] = nil
	for _, key in entry.cells do
		local list = dressGrid[key]
		if list then
			local i = table.find(list, entry)
			if i then
				table.remove(list, i)
			end
		end
	end
end
local function dressIndex()
	if dressGrid then
		return dressGrid
	end
	local root = Workspace:FindFirstChild(DRESS_ROOT)
	if not root then
		return nil
	end
	dressGrid = {}
	for _, part in root:GetDescendants() do
		dressInsert(part)
	end
	-- Streaming adds and removes world parts as the player moves.
	root.DescendantAdded:Connect(function(part)
		if part:IsA("BasePart") then
			dressInsert(part)
		end
	end)
	root.DescendantRemoving:Connect(dressRemove)
	return dressGrid
end
-- The highest visible dressing whose top sits within 2 studs above the collision floor at `position`.
local function dressAt(position, floorY)
	local grid = dressIndex()
	if not grid then
		return nil
	end
	local list = grid[dressKey(math.floor(position.X / DRESS_CELL), math.floor(position.Z / DRESS_CELL))]
	if not list then
		return nil
	end
	local best
	for _, e in list do
		if e.top >= floorY - 0.25 and e.top <= floorY + 2 and (not best or e.top > best.top) then
			local part = e.part
			if part.Parent and part.Transparency < 0.5 then
				local rel = part.CFrame:PointToObjectSpace(Vector3.new(position.X, e.top, position.Z))
				local inside = true
				local coords = { rel.X, rel.Y, rel.Z }
				for i = 1, 3 do
					if i ~= e.axis and math.abs(coords[i]) > e.halves[i] then
						inside = false
						break
					end
				end
				if inside then
					best = e
				end
			end
		end
	end
	return best
end

local lastSamples = {}
local function remember(sample)
	table.insert(lastSamples, 1, sample)
	lastSamples[9] = nil
	return sample
end
-- Floor colour and material under `position`: the visible part's colour and material (including
-- non-queryable floor dressing laid over the collision floor), or the terrain material's colour.
-- Translucent and noncolliding queryable parts are skipped.
function GroundReaction.Sample(position: Vector3, params)
	local skip = {}
	params = params or sampleParams()
	local origin = position + Vector3.new(0, 4, 0)
	for _ = 1, 4 do
		local result = Workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
		if not result then
			break
		end
		local inst = result.Instance
		local dress = dressAt(result.Position, result.Position.Y)
		if dress then
			return remember({
				color = dress.color,
				material = dress.material,
				source = "Dressing",
				y = dress.top,
				name = dress.part:GetFullName(),
			})
		end
		if inst:IsA("Terrain") then
			local ok, color = pcall(function()
				return (inst :: Terrain):GetMaterialColor(result.Material)
			end)
			return remember({
				color = if ok then color else Color3.fromRGB(110, 110, 110),
				material = result.Material,
				source = "Terrain",
				y = result.Position.Y,
				name = "Terrain." .. result.Material.Name,
			})
		elseif inst:IsA("BasePart") and inst.Transparency < 0.9 then
			return remember({
				color = inst.Color,
				material = inst.Material,
				source = "Part",
				y = result.Position.Y,
				name = inst:GetFullName(),
			})
		end
		table.insert(skip, inst)
		params = sampleParams(skip)
	end
	return { color = Color3.fromRGB(110, 110, 110), material = Enum.Material.Plastic, source = "None", y = position.Y - 3, name = "none" }
end

-- ── Law 11: enemy warnings win ───────────────────────────────────────────────────────────────────
local warnings = {} -- [BasePart] = shape cache
local settleAll -- set with the effect registry below; run when a warning arrives
local pinnedCache = setmetatable({}, { __mode = "k" }) -- review-hold copies, kept apart from live warnings
local function readWarning(part, store)
	store = store or warnings
	local cache = store[part]
	if cache and cache.ready then
		return cache
	end
	cache = cache or {}
	local shape = part:GetAttribute("WarningShape")
	local origin = part:GetAttribute("WarningOrigin")
	if type(shape) ~= "string" or typeof(origin) ~= "Vector3" then
		-- Attributes not replicated yet: fall back to the plate's own geometry.
		cache.shape = if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then "Disc" else "Box"
		cache.cframe = part.CFrame
		cache.size = part.Size
		cache.ready = false
		store[part] = cache
		return cache
	end
	cache.shape = shape
	cache.origin = origin
	local direction = part:GetAttribute("WarningDirection")
	direction = if typeof(direction) == "Vector3" then Vector3.new(direction.X, 0, direction.Z) else Vector3.zAxis
	cache.direction = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.zAxis
	cache.width = tonumber(part:GetAttribute("WarningWidth")) or 0
	cache.length = tonumber(part:GetAttribute("WarningLength")) or 0
	cache.radius = tonumber(part:GetAttribute("WarningRadius")) or 0
	cache.inner = tonumber(part:GetAttribute("WarningInner")) or 0
	cache.ready = true
	store[part] = cache
	return cache
end

local function insideWarning(part, position, anyHeight, store)
	local w = readWarning(part, store)
	local floorY = if w.origin then w.origin.Y else part.Position.Y
	local height = position.Y - floorY
	if height < -3 or (not anyHeight and height >= WARNING_CLEAR) or height > 40 then
		return false
	end
	if w.shape == "Disc" or w.shape == "Ring" then
		local center = w.origin or part.Position
		local d = Vector3.new(position.X - center.X, 0, position.Z - center.Z).Magnitude
		local radius = if (w.radius or 0) > 0 then w.radius else math.max(part.Size.Y, part.Size.Z) * 0.5
		if w.shape == "Ring" then
			return d <= radius and d >= (w.inner or 0)
		end
		return d <= radius
	elseif w.shape == "Lane" then
		local rel = position - w.origin
		local along = rel:Dot(w.direction)
		local right = Vector3.new(-w.direction.Z, 0, w.direction.X)
		return along >= 0 and along <= w.length and math.abs(rel:Dot(right)) <= w.width * 0.5
	end
	local rel = w.cframe:PointToObjectSpace(position)
	return math.abs(rel.X) <= w.size.X * 0.5 and math.abs(rel.Z) <= w.size.Z * 0.5
end

-- 0.35 inside an active enemy warning footprint and below 4 studs over its floor, else 1. With
-- `anyHeight`, any height up to 40 studs counts (for callers that test a whole column).
-- The live warning (or review-hold copy) whose footprint holds `position`, or nil.
local function warningAt(position: Vector3, anyHeight: boolean?): BasePart?
	for part in warnings do
		if part.Parent and insideWarning(part, position, anyHeight) then
			return part
		end
	end
	if isStudio and Workspace:GetAttribute("ReactionFrozenAt") ~= nil then
		local pinned = Workspace:FindFirstChild("EnemyFxPinnedWarnings")
		if pinned then
			for _, part in pinned:GetChildren() do
				if part:IsA("BasePart") and insideWarning(part, position, anyHeight, pinnedCache) then
					return part
				end
			end
		end
	end
	return nil
end

-- True while a warning returned by warningAt is still live (tagged and in the world, or a held copy).
local function warningLive(part: BasePart): boolean
	if not part.Parent then
		return false
	end
	if warnings[part] then
		return true
	end
	return isStudio and Workspace:GetAttribute("ReactionFrozenAt") ~= nil and part.Parent.Name == "EnemyFxPinnedWarnings"
end

function GroundReaction.WarningFactor(position: Vector3, anyHeight: boolean?): number
	if typeof(position) ~= "Vector3" then
		return 1
	end
	for part in warnings do
		if part.Parent and insideWarning(part, position, anyHeight) then
			return WARNING_FADE
		end
	end
	-- Studio review hold: EnemyCastFx.Freeze pins untagged copies of the warnings live at the held
	-- time; while a reaction hold is on, they count as live so held frames match gameplay.
	if isStudio and Workspace:GetAttribute("ReactionFrozenAt") ~= nil then
		local pinned = Workspace:FindFirstChild("EnemyFxPinnedWarnings")
		if pinned then
			for _, part in pinned:GetChildren() do
				if part:IsA("BasePart") and insideWarning(part, position, anyHeight, pinnedCache) then
					return WARNING_FADE
				end
			end
		end
	end
	return 1
end

local function warningCount()
	local n = 0
	for part in warnings do
		if part.Parent then
			n += 1
		end
	end
	return n
end

-- ── Footprints ───────────────────────────────────────────────────────────────────────────────────
local function flat(v)
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else nil
end

local function tokenTable(token)
	resolveSeams()
	if FootprintTokens then
		for _, fname in { "Get", "Resolve", "Dimensions" } do
			local fn = FootprintTokens[fname]
			if type(fn) == "function" then
				local ok, result = pcall(fn, token)
				if ok and type(result) == "table" then
					return result
				end
			end
		end
		local t = (type(FootprintTokens.Tokens) == "table" and FootprintTokens.Tokens[token]) or FootprintTokens[token]
		if type(t) == "table" then
			return t
		end
	end
	return TOKENS[token]
end

local SHAPES = { disc = "Disc", d = "Disc", lane = "Lane", l = "Lane", fan = "Fan", f = "Fan", ring = "Ring", multi = "Multi", path = "Path" }

-- Normalised footprint: { shape, center, origin, dir, width, length, radius, angle (rad), inner, outer, parts, points }.
local function normalize(footprint, position, direction)
	local fp = footprint
	-- Package 2's placed footprints (FootprintTokens.Place / Describe) carry dimensions that are
	-- already scaled, beside a `scale` field. Only a bare token or a kit-row spec { token, scale }
	-- applies the scale here.
	local fromToken = false
	if type(fp) == "string" then
		fp = tokenTable(fp) or { shape = "Disc", radius = 16 }
		fromToken = true
	elseif type(fp) == "number" then
		fp = { shape = "Disc", radius = fp }
	elseif type(fp) ~= "table" then
		fp = { shape = "Disc", radius = 12 }
	end
	if type(fp.token) == "string" and not (fp.shape or fp.kind) then
		local base = tokenTable(fp.token)
		if base then
			local merged = table.clone(base)
			for k, v in fp do
				merged[k] = v
			end
			fp = merged
			fromToken = true
		end
	end
	local scale = if fromToken then (tonumber(fp.scale) or 1) else 1
	local shapeName = tostring(fp.shape or fp.kind or fp.type or "Disc")
	local shape = SHAPES[string.lower(shapeName)] or shapeName
	local dir = flat(fp.direction) or flat(direction) or Vector3.new(0, 0, -1)
	local out = { shape = shape, dir = dir }
	local angle = tonumber(fp.angle or fp.degrees)
	if angle and angle > math.pi * 2 then
		angle = math.rad(angle)
	end
	out.angle = angle or math.rad(120)
	out.radius = (tonumber(fp.radius or fp.r) or 16) * scale
	out.width = (tonumber(fp.width or fp.w) or 16) * scale
	out.length = (tonumber(fp.length or fp.len or fp.l) or 50) * scale
	local radii = type(fp.radii) == "table" and fp.radii or nil
	out.inner = (tonumber(fp.inner or (radii and radii[1])) or 0) * scale
	out.outer = (tonumber(fp.outer or (radii and radii[2]) or fp.radius) or out.radius) * scale
	if shape == "Lane" then
		if typeof(fp.origin) == "Vector3" then
			out.origin = fp.origin
		else
			out.origin = position - dir * (out.length * 0.5)
		end
		out.center = out.origin + dir * (out.length * 0.5)
	elseif shape == "Fan" then
		out.origin = if typeof(fp.origin) == "Vector3" then fp.origin else position
		out.center = out.origin + dir * (out.radius * 0.5)
	else
		out.center = if typeof(fp.center) == "Vector3" then fp.center elseif typeof(fp.origin) == "Vector3" then fp.origin else position
		out.origin = out.center
	end
	if shape == "Multi" and type(fp.parts) == "table" then
		out.parts = fp.parts
	elseif shape == "Path" and type(fp.points) == "table" then
		out.points = fp.points
	end
	-- Extent used for scaling crack widths and debris.
	out.extent = if shape == "Lane"
		then out.width * 0.5 + out.length * 0.15
		elseif shape == "Ring" then out.outer
		else out.radius
	return out
end
GroundReaction.Normalize = normalize

local function randomPoint(fp, rng, minFrac)
	minFrac = minFrac or 0
	if fp.shape == "Lane" then
		local right = Vector3.new(-fp.dir.Z, 0, fp.dir.X)
		return fp.origin + fp.dir * (fp.length * rng:NextNumber(0.04, 0.96)) + right * (fp.width * rng:NextNumber(-0.45, 0.45))
	elseif fp.shape == "Fan" then
		local half = fp.angle * 0.5 * 0.9
		local a = rng:NextNumber(-half, half)
		local r = fp.radius * math.sqrt(rng:NextNumber(math.max(minFrac, 0.08) ^ 2, 0.92))
		local d = CFrame.fromAxisAngle(Vector3.yAxis, a):VectorToWorldSpace(fp.dir)
		return fp.origin + d * r
	elseif fp.shape == "Ring" then
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber(fp.inner ^ 2, fp.outer ^ 2))
		return fp.center + Vector3.new(math.sin(a), 0, math.cos(a)) * r
	end
	local a = rng:NextNumber(0, math.pi * 2)
	local r = fp.radius * math.sqrt(rng:NextNumber(minFrac ^ 2, 0.9))
	return fp.center + Vector3.new(math.sin(a), 0, math.cos(a)) * r
end
GroundReaction.RandomPoint = randomPoint

-- ── Palette helpers ──────────────────────────────────────────────────────────────────────────────
local function paletteOf(spec)
	local palette = type(spec.palette) == "table" and spec.palette or {}
	local saturated = if typeof(spec.color) == "Color3" then spec.color else palette.saturated or DEFAULT_PALETTE.saturated
	return {
		core = palette.core or saturated:Lerp(WHITE, 0.75),
		saturated = saturated,
		dark = palette.dark or saturated:Lerp(BLACK, 0.8),
	}
end
GroundReaction.PaletteOf = paletteOf

local function crackColor(floor)
	return floor:Lerp(BLACK, 0.64)
end
local function scorchColor(floor)
	return floor:Lerp(BLACK, 0.72)
end
local function shade(color, amount)
	-- amount > 0 lightens toward white, < 0 darkens toward black
	return if amount >= 0 then color:Lerp(WHITE, amount) else color:Lerp(BLACK, -amount)
end

-- ── Effect registry and the frame loop ───────────────────────────────────────────────────────────
local effects = {} -- [handle] = true
local loop
local factorClock = 0
local stats = { marks = 0, debris = 0, bursts = 0, streaks = 0, ended = 0 }

-- A tracked piece: { part, base (transparency before law 11), factor, target, pos, ground }
local function track(effect, part, base, ground)
	local piece = { part = part, base = base or 0, factor = 1, target = 1, ground = ground }
	table.insert(effect.pieces, piece)
	return piece
end

local frameDt = 1 / 60 -- real frame time: law 11 fades keep easing while a review hold freezes the clock
-- Law 11: a piece drops to the warning fade on the frame it meets a live warning (an eased drop left it opaque
-- over the warning for about a quarter of a second) and eases back up only after the warning has gone.
local function easeFactor(piece)
	if piece.target < piece.factor then
		piece.factor = piece.target
	else
		piece.factor += (piece.target - piece.factor) * math.min(1, frameDt * 14)
	end
end

local function applyFactor(piece, _dt)
	easeFactor(piece)
	local opacity = (1 - piece.base) * piece.factor
	piece.part.Transparency = 1 - opacity
end

local function endEffect(effect)
	if effect.done then
		return
	end
	effect.done = true
	effects[effect] = nil
	for _, piece in effect.pieces do
		if not piece.handle then
			release(piece.part)
		end
	end
	table.clear(effect.pieces)
	if effect.meshes and MeshPool then
		-- Each debris effect owns its pool castId, so ReleaseCast frees exactly its own meshes.
		if effect.castKey and type(MeshPool.ReleaseCast) == "function" then
			pcall(MeshPool.ReleaseCast, effect.castKey)
		else
			for _, h in effect.meshes do
				pcall(MeshPool.Release, h)
			end
		end
		table.clear(effect.meshes)
	end
	stats.ended += 1
end

-- Law 11 target for one piece (see step): latch onto the live warning whose footprint holds it.
local function refreshPiece(piece, anyWarning)
	local hit = nil
	if anyWarning then
		local span = piece.span
		if span then
			-- A film covers the footprint: it fades whole if any of nine points is inside a warning.
			for ix = -1, 1 do
				for iz = -1, 1 do
					local p = span.cframe:PointToWorldSpace(Vector3.new(ix * span.x * 0.9, 0, iz * span.z * 0.9))
					hit = hit or warningAt(p, false)
				end
			end
		else
			-- Centre or underside: a tumbling brick whose centre clears 4 studs can still hang low.
			local part = piece.part
			local pos = part.Position
			local size = part.Size
			local half = math.max(size.X, size.Y, size.Z) * 0.5
			hit = warningAt(pos, false) or warningAt(Vector3.new(pos.X, pos.Y - half, pos.Z), false)
		end
	end
	-- Once inside a warning a piece stays faded for that warning's whole life, so a brick bouncing
	-- across its edge does not flicker.
	if hit then
		piece.latch = hit
	elseif piece.latch and not warningLive(piece.latch) then
		piece.latch = nil
	end
	piece.target = if piece.latch then WARNING_FADE else 1
end

local lastT
local function step(dt)
	local t = now()
	frameDt = dt
	-- Simulated time follows the (possibly held) server clock, so a hold also freezes debris.
	local simDt = if lastT then math.clamp(t - lastT, 0, 0.05) else dt
	lastT = t
	factorClock += dt
	-- While any enemy warning is live, every piece is checked every frame, so nothing sits opaque inside a
	-- warning that has just appeared; with none live, the cheap 0.1 s refresh only clears old latches.
	local anyWarning = next(warnings) ~= nil or (isStudio and Workspace:GetAttribute("ReactionFrozenAt") ~= nil)
	local refresh = anyWarning or factorClock >= 0.1
	if refresh then
		factorClock = 0
	end
	for effect in effects do
		local alive = effect:update(t, simDt)
		if alive == false then
			endEffect(effect)
		else
			for _, piece in effect.pieces do
				if refresh then
					refreshPiece(piece, anyWarning)
				end
				if not piece.manual then
					applyFactor(piece, dt)
				end
			end
		end
	end
	if next(effects) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- Settle the law 11 fade of an effect's pieces at once, outside the frame step.
local function settle(effect)
	for _, piece in effect.pieces do
		refreshPiece(piece, true)
		if not piece.manual then
			applyFactor(piece, frameDt)
		end
	end
end

-- A new enemy warning can replicate after this frame's step has run; fade everything under it on arrival
-- instead of one frame later.
settleAll = function()
	for effect in effects do
		if not effect.done then
			settle(effect)
		end
	end
end

local function register(effect)
	effect.pieces = effect.pieces or {}
	effects[effect] = true
	-- Pieces are placed before the first frame step; settle their law 11 fade now, so none sits opaque inside a
	-- live warning for the frame between placement and that step.
	if next(warnings) ~= nil or (isStudio and Workspace:GetAttribute("ReactionFrozenAt") ~= nil) then
		settle(effect)
	end
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	return effect
end

function GroundReaction.End(handle)
	if type(handle) == "table" and effects[handle] then
		endEffect(handle)
	end
end

function GroundReaction.Clear()
	for effect in effects do
		endEffect(effect)
	end
end

-- ── Ground marks ─────────────────────────────────────────────────────────────────────────────────
local function flatCFrame(position, dir, y)
	local look = dir or Vector3.new(0, 0, -1)
	return CFrame.lookAlong(Vector3.new(position.X, y, position.Z), look)
end

-- One crack polyline: segments grow outward from the impact, glow in the power's colour while hot
-- (Heavy and Ultimate) and cool to a crevice in the floor's darkened colour.
local function buildCrack(effect, points, w0, w1, floorSample, startDelay, hot, palette)
	local count = #points - 1
	for i = 1, count do
		local a, b = points[i], points[i + 1]
		local seg = b - a
		local len = Vector3.new(seg.X, 0, seg.Z).Magnitude
		if len > 0.05 then
			local part = acquire("block")
			if not part then
				return
			end
			local width = w0 + (w1 - w0) * ((i - 1) / math.max(1, count - 1))
			local sample = floorSample(a:Lerp(b, 0.5))
			local y = sample.y + 0.045
			local mid = a:Lerp(b, 0.5)
			part.Color = if hot then palette.core else crackColor(sample.color)
			part.Material = if hot then Enum.Material.Neon else Enum.Material.SmoothPlastic
			part.Size = Vector3.new(width, 0.07, 0.05)
			part.CFrame = flatCFrame(mid, seg, y)
			local piece = track(effect, part, 1, true)
			piece.crack = {
				mid = Vector3.new(mid.X, y, mid.Z),
				dir = seg,
				len = len + width * 0.6,
				width = width,
				appear = startDelay + (i - 1) * 0.035,
				floor = crackColor(sample.color),
				hot = hot,
			}
		end
	end
end

local function jitterPolyline(rng, from, to, segments, lateral)
	local points = { from }
	local d = to - from
	local right = Vector3.new(-d.Z, 0, d.X)
	right = if right.Magnitude > 1e-4 then right.Unit else Vector3.xAxis
	for i = 1, segments - 1 do
		local p = from + d * (i / segments) + right * rng:NextNumber(-lateral, lateral)
		table.insert(points, p)
	end
	table.insert(points, to)
	return points
end

local function cracksFor(effect, fp, tier, rng, floorSample, palette, hot)
	local plan = CRACKS[tier] or CRACKS.Medium
	local mains, segs, branches = plan[1], plan[2], plan[3]
	if mains == 0 then
		return
	end
	local extent = fp.extent
	local w0 = math.clamp(extent * 0.035, 0.35, 1.4) * (if tier == "Ultimate" then 1.2 else 1)
	local w1 = w0 * 0.35
	local function branchFrom(points, side)
		if #points < 3 then
			return
		end
		local base = points[2]
		local along = points[3] - points[2]
		local rot = CFrame.fromAxisAngle(Vector3.yAxis, side * rng:NextNumber(0.5, 0.8))
		local d = rot:VectorToWorldSpace(along) * rng:NextNumber(0.6, 0.9)
		buildCrack(effect, jitterPolyline(rng, base, base + d, 2, d.Magnitude * 0.12), w1 * 1.4, w1 * 0.7, floorSample, 0.08, hot, palette)
	end
	if fp.shape == "Lane" then
		local right = Vector3.new(-fp.dir.Z, 0, fp.dir.X)
		local laneSegs = math.clamp(math.ceil(fp.length / 11), 4, 12)
		local from = fp.origin + fp.dir * (fp.length * 0.04)
		local to = fp.origin + fp.dir * (fp.length * 0.94)
		local points = jitterPolyline(rng, from, to, laneSegs, fp.width * 0.1)
		buildCrack(effect, points, math.clamp(fp.width * 0.07, 0.4, 1.6), math.clamp(fp.width * 0.03, 0.2, 0.7), floorSample, 0, hot, palette)
		local n = math.max(branches + mains - 2, 2)
		for k = 1, n do
			local i = math.clamp(math.floor(k * (#points - 1) / (n + 1)) + 1, 1, #points)
			local side = if k % 2 == 0 then 1 else -1
			local base = points[i]
			local d = (fp.dir * rng:NextNumber(0.3, 0.7) + right * side) .Unit * (fp.width * rng:NextNumber(0.28, 0.42))
			buildCrack(effect, jitterPolyline(rng, base, base + d, 2, fp.width * 0.04), w1 * 1.6, w1 * 0.7, floorSample, 0.04 * i, hot, palette)
		end
		return
	end
	local r0, r1 = extent * 0.1, extent * 0.9
	if fp.shape == "Ring" then
		r0, r1 = fp.inner + (fp.outer - fp.inner) * 0.1, fp.outer * 0.95
	end
	local center = if fp.shape == "Fan" then fp.origin else fp.center
	local spread = if fp.shape == "Fan" then fp.angle * 0.85 else math.pi * 2
	local start = if fp.shape == "Fan" then -spread * 0.5 else rng:NextNumber(0, math.pi * 2)
	local made = {}
	for k = 1, mains do
		local a = if fp.shape == "Fan"
			then start + spread * ((k - 0.5) / mains) + rng:NextNumber(-0.08, 0.08)
			else start + spread * (k / mains) + rng:NextNumber(-0.25, 0.25)
		local d = CFrame.fromAxisAngle(Vector3.yAxis, a):VectorToWorldSpace(fp.dir)
		local reach = r1 * rng:NextNumber(0.75, 1)
		local points = { center + d * r0 }
		for s = 1, segs do
			local r = r0 + (reach - r0) * (s / segs)
			local wobble = CFrame.fromAxisAngle(Vector3.yAxis, rng:NextNumber(-0.2, 0.2)):VectorToWorldSpace(d)
			table.insert(points, center + wobble * r)
		end
		buildCrack(effect, points, w0, w1, floorSample, 0, hot, palette)
		table.insert(made, points)
	end
	for k = 1, math.min(branches, #made) do
		branchFrom(made[k], if k % 2 == 0 then 1 else -1)
	end
end

-- A soft blot on a SurfaceGui: concentric round frames build a radial falloff.
local function blob(gui, index, x, y, w, h, color, transparency)
	local frame = gui:FindFirstChild("B" .. index)
	if not frame then
		frame = Instance.new("Frame")
		frame.Name = "B" .. index
		frame.BorderSizePixel = 0
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		frame.Parent = gui
	end
	frame.Position = UDim2.fromScale(x, y)
	frame.Size = UDim2.fromScale(w, h)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.Visible = true
	frame:SetAttribute("Base", transparency)
	return frame
end

-- A film part: transparent flat part with a top SurfaceGui. Canvas X runs along the part's Z axis
-- and canvas Y along its X axis (measured on a 4 x 20 part: canvas 200 x 40 at 10 px/stud).
local function film(effect, cframe, sizeX, sizeZ, lit)
	local part = acquire("decal")
	if not part then
		return nil
	end
	part.Transparency = 1
	part.Size = Vector3.new(math.max(sizeX, 0.2), 0.05, math.max(sizeZ, 0.2))
	part.CFrame = cframe
	local gui = part:FindFirstChild("Film")
	gui.LightInfluence = if lit then 0 else 1
	gui.Brightness = if lit then 1.6 else 1
	gui.Enabled = true
	local piece = track(effect, part, 1, true)
	piece.manual = true -- the frames carry opacity; the part stays invisible
	piece.gui = gui
	piece.span = { cframe = cframe, x = sizeX * 0.5, z = sizeZ * 0.5 }
	return piece
end

local function scorchFor(effect, fp, rng, floorColor, tier, y)
	local color = scorchColor(floorColor)
	-- A Burn field's scorch covers the whole field (law 10: the picture matches the ticking area).
	local frac = if effect.burnUntil then 0.97 elseif tier == "Ultimate" then 0.8 elseif tier == "Heavy" then 0.72 else 0.6
	if fp.shape == "Lane" then
		local piece = film(effect, flatCFrame(fp.center, fp.dir, y + 0.035), fp.width, fp.length * 0.96, false)
		if not piece then
			return
		end
		local n = math.clamp(math.ceil(fp.length / (fp.width * 0.55)), 3, 14)
		local i = 0
		for k = 1, n do
			local along = (k - 0.5) / n
			for ring = 1, 3 do
				i += 1
				local s = (1.15 - ring * 0.28) * rng:NextNumber(0.85, 1.1) * frac * 1.2 -- fraction of the lane width
				blob(piece.gui, i, along + rng:NextNumber(-0.02, 0.02), 0.5 + rng:NextNumber(-0.08, 0.08), s * fp.width / (fp.length * 0.96), s, color, 0.86)
			end
		end
		piece.blobs = i
		return piece
	end
	local center = if fp.shape == "Fan" then fp.origin + fp.dir * (fp.radius * 0.45) else fp.center
	local radius = if fp.shape == "Fan" then fp.radius * 0.5 elseif fp.shape == "Ring" then fp.outer else fp.radius
	local size = if fp.shape == "Ring" then fp.outer * 2 else radius * 2 * frac
	local piece = film(effect, flatCFrame(center, fp.dir, y + 0.035), size, size, false)
	if not piece then
		return
	end
	local i = 0
	if fp.shape == "Ring" then
		-- Canvas fractions: the band's centre line and width over the 2 x outer square.
		local mid = (fp.inner + fp.outer) / (4 * fp.outer)
		local band = (fp.outer - fp.inner) / (2 * fp.outer)
		for k = 1, 16 do
			local a = (k / 16) * math.pi * 2
			i += 1
			blob(piece.gui, i, 0.5 + math.cos(a) * mid, 0.5 + math.sin(a) * mid, band * 1.05, band * 1.05, color, 0.8)
		end
	else
		for ring = 1, 5 do
			i += 1
			local s = 1 - (ring - 1) * 0.18
			blob(piece.gui, i, 0.5, 0.5, s, s, color, 0.85)
		end
		for k = 1, 6 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(0.22, 0.34)
			local s = rng:NextNumber(0.25, 0.42)
			i += 1
			blob(piece.gui, i, 0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r, s, s, color, 0.82)
		end
	end
	piece.blobs = i
	return piece
end

-- The lit residue film: a soft glow in the power's colour with a white-hot core.
local function glowFilm(effect, fp, rng, palette, y)
	local center = if fp.shape == "Fan" then fp.origin + fp.dir * (fp.radius * 0.45) elseif fp.shape == "Lane" then fp.center else fp.center
	local piece
	local i = 0
	if fp.shape == "Lane" then
		piece = film(effect, flatCFrame(center, fp.dir, y + 0.06), fp.width * 0.7, fp.length * 0.9, true)
		if not piece then
			return
		end
		local n = math.clamp(math.ceil(fp.length / fp.width), 3, 10)
		for k = 1, n do
			i += 1
			blob(piece.gui, i, (k - 0.5) / n, 0.5, 1.6 / n, 0.7, palette.saturated, 0.72)
		end
		i += 1
		blob(piece.gui, i, 0.5, 0.5, 0.95, 0.16, palette.core, 0.6)
	else
		local radius = if fp.shape == "Fan" then fp.radius * 0.45 elseif fp.shape == "Ring" then fp.outer elseif effect.burnUntil then fp.radius * 0.92 else fp.radius * 0.6
		piece = film(effect, flatCFrame(center, fp.dir, y + 0.06), radius * 2, radius * 2, true)
		if not piece then
			return
		end
		if fp.shape == "Ring" then
			local mid = (fp.inner + fp.outer) / (4 * fp.outer)
			local band = (fp.outer - fp.inner) / (2 * fp.outer)
			for k = 1, 12 do
				local a = (k / 12) * math.pi * 2
				i += 1
				blob(piece.gui, i, 0.5 + math.cos(a) * mid, 0.5 + math.sin(a) * mid, band * 0.8, band * 0.8, palette.saturated, 0.7)
			end
		else
			i += 1
			blob(piece.gui, i, 0.5, 0.5, 1, 1, palette.saturated, 0.82)
			i += 1
			blob(piece.gui, i, 0.5, 0.5, 0.62, 0.62, palette.saturated, 0.72)
			i += 1
			blob(piece.gui, i, 0.5, 0.5, 0.26, 0.26, palette.core, 0.5)
			for _ = 1, 4 do
				local a = rng:NextNumber(0, math.pi * 2)
				local r = rng:NextNumber(0.18, 0.3)
				i += 1
				blob(piece.gui, i, 0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r, 0.22, 0.22, palette.saturated, 0.7)
			end
		end
	end
	piece.blobs = i
	piece.glow = true
	return piece
end

local function residueFor(effect, fp, tier, rng, floorSample, palette, style, count, sizeMul)
	local def = RESIDUE[style] or RESIDUE.energy
	local scale = math.clamp(fp.extent / 20, 0.7, 1.6) * (sizeMul or 1)
	for _ = 1, count do
		local p = randomPoint(fp, rng, 0.18)
		local sample = floorSample(p)
		local part = acquire(def.kind)
		if not part then
			return
		end
		local size = def.size * scale * rng:NextNumber(0.75, 1.25)
		local yaw = rng:NextNumber(0, math.pi * 2)
		local cf
		if def.kind == "cyl" then
			part.Size = Vector3.new(size.X, size.Y, size.Z)
			cf = CFrame.new(p.X, sample.y + size.X * 0.5 + 0.02, p.Z) * CFrame.Angles(0, yaw, math.pi / 2)
		elseif def.spike then
			part.Size = size
			cf = CFrame.new(p.X, sample.y + size.Y * 0.4, p.Z) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), yaw, rng:NextNumber(-0.35, 0.35))
		elseif def.pile then
			part.Size = size
			cf = CFrame.new(p.X, sample.y + size.Y * 0.5, p.Z) * CFrame.Angles(0, yaw, 0)
		else
			part.Size = size
			local tilt = if def.diamond then math.pi / 4 else 0
			cf = CFrame.new(p.X, sample.y + size.Y * 0.5 + 0.03, p.Z) * CFrame.Angles(0, yaw + tilt, 0)
		end
		part.CFrame = cf
		local remains = (if def.dark then palette.dark else palette.saturated):Lerp(sample.color, def.mix)
		local piece = track(effect, part, def.transparency or 0, true)
		piece.residue = {
			def = def,
			hot = if def.lit then palette.saturated else nil,
			core = palette.core,
			remains = remains,
			cf = cf,
			size = size,
			seed = rng:NextNumber(0, 10),
			appear = rng:NextNumber(0.02, 0.18),
		}
		part.Reflectance = def.reflect or 0
		if def.lit then
			part.Material = Enum.Material.Neon
			part.Color = palette.saturated
		else
			part.Material = def.material or Enum.Material.SmoothPlastic
			part.Color = remains
		end
	end
end

-- Burn: flame tongues (thin lit wedges) that flicker over the field until it expires, so a lit field
-- reads at follow distance and not only from above.
local function tonguesFor(effect, fp, rng, floorSample, palette, count)
	for _ = 1, count do
		local p = randomPoint(fp, rng, 0.12)
		local sample = floorSample(p)
		local part = acquire("wedge")
		if not part then
			return
		end
		local h = rng:NextNumber(1.4, 2.6) * math.clamp(fp.extent / 16, 0.8, 1.5)
		local w = h * rng:NextNumber(0.28, 0.4)
		part.Size = Vector3.new(w * 0.5, h, w)
		part.Material = Enum.Material.Neon
		part.Color = palette.saturated
		local yaw = rng:NextNumber(0, math.pi * 2)
		local piece = track(effect, part, 0.1, true)
		piece.tongue = {
			base = Vector3.new(p.X, sample.y, p.Z),
			yaw = yaw,
			h = h,
			w = w,
			seed = rng:NextNumber(0, 10),
			appear = rng:NextNumber(0.02, 0.2),
		}
	end
end

local function tilesFor(effect, fp, rng, floorSample, count)
	for k = 1, count do
		local a = (k / count) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local r = fp.extent * rng:NextNumber(0.12, 0.22)
		local center = if fp.shape == "Lane" then fp.origin + fp.dir * (fp.length * 0.08) else fp.center
		local p = center + Vector3.new(math.sin(a), 0, math.cos(a)) * r
		local sample = floorSample(p)
		local part = acquire("block")
		if not part then
			return
		end
		local s = math.clamp(fp.extent / 14, 0.9, 2)
		part.Size = Vector3.new(2 * s, 0.5 * s, 1.6 * s)
		part.Material = Enum.Material.Plastic
		part.TopSurface = Enum.SurfaceType.Studs
		part.Color = shade(sample.color, rng:NextNumber(-0.08, 0.06))
		local outward = Vector3.new(math.sin(a), 0, math.cos(a))
		local cf = CFrame.lookAlong(Vector3.new(p.X, sample.y + 0.15 * s, p.Z), outward) * CFrame.Angles(math.rad(rng:NextNumber(14, 26)), 0, math.rad(rng:NextNumber(-8, 8)))
		part.CFrame = cf * CFrame.new(0, -1, 0)
		local piece = track(effect, part, 0, true)
		piece.tile = { cf = cf, appear = rng:NextNumber(0, 0.06) }
	end
end

local function residueLifetime(base, rarityTier)
	if (tonumber(rarityTier) or 1) >= 2 then
		return math.max(base, RARITY_RESIDUE)
	end
	return base
end

local function kindSet(kind)
	local set = {}
	if type(kind) == "table" then
		for _, k in kind do
			set[k] = true
		end
	elseif kind == nil or kind == "impact" or kind == "all" then
		set.crack, set.scorch, set.residue = true, true, true
	else
		set[kind] = true
	end
	return set
end

local function markUpdate(effect, t, dt)
	local age = t - effect.start
	local life = effect.lifetime
	local residueLife = effect.residueLife
	local fadeAll = if life > 0 then math.clamp((age - life * 0.7) / (life * 0.3), 0, 1) else 1
	local litUntil = effect.burnUntil
	local moves = effect.moves
	table.clear(moves.parts)
	table.clear(moves.cframes)
	for _, piece in effect.pieces do
		local part = piece.part
		if piece.crack then
			local c = piece.crack
			local grow = math.clamp((age - c.appear) / 0.06, 0, 1)
			if grow <= 0 then
				piece.base = 1
			else
				local len = c.len * grow
				part.Size = Vector3.new(c.width, 0.07, math.max(len, 0.05))
				-- Grow from the inner end outward.
				local d = Vector3.new(c.dir.X, 0, c.dir.Z).Unit
				local mid = c.mid - d * (c.len * (1 - grow) * 0.5)
				table.insert(moves.parts, part)
				table.insert(moves.cframes, CFrame.lookAlong(mid - Vector3.new(0, 0.02 * fadeAll, 0), d))
				if c.hot then
					local cool = math.clamp((age - c.appear - 0.12) / 0.4, 0, 1)
					part.Color = effect.palette.core:Lerp(effect.palette.saturated, math.min(1, cool * 2)):Lerp(c.floor, math.max(0, cool * 2 - 1))
					if cool >= 1 and part.Material ~= Enum.Material.SmoothPlastic then
						part.Material = Enum.Material.SmoothPlastic
					end
				end
				piece.base = fadeAll
			end
		elseif piece.residue then
			local r = piece.residue
			local appear = math.clamp((age - r.appear) / 0.1, 0, 1)
			local rLife = residueLife
			local fade
			if litUntil then
				-- Burn: lit until exactly the field's end, then the ash goes in 0.5 s.
				fade = math.clamp((t - litUntil) / 0.5, 0, 1)
				if t < litUntil then
					local flick = 0.5 + 0.5 * math.sin(age * (r.def.flicker or 8) + r.seed)
					part.Material = Enum.Material.Neon
					part.Color = (r.hot or r.remains):Lerp(r.core, 0.35 * flick)
				elseif not effect.litEndedAt then
					effect.litEndedAt = t
				end
				if t >= litUntil and part.Material == Enum.Material.Neon then
					part.Material = Enum.Material.SmoothPlastic
					part.Color = r.remains
				end
			else
				fade = if rLife > 0 then math.clamp((age - rLife * 0.7) / (rLife * 0.3), 0, 1) else 1
				if r.hot then
					local cool = math.clamp((age - 0.35) / 0.5, 0, 1)
					if r.def.flicker and cool < 1 then
						local flick = 0.5 + 0.5 * math.sin(age * r.def.flicker + r.seed)
						part.Color = r.hot:Lerp(r.core, 0.3 * flick):Lerp(r.remains, cool)
					else
						part.Color = r.hot:Lerp(r.remains, cool)
					end
					if cool >= 1 and part.Material == Enum.Material.Neon then
						part.Material = Enum.Material.SmoothPlastic
					end
				end
			end
			local base = r.def.transparency or 0
			piece.base = 1 - (1 - base) * appear * (1 - fade)
			if appear < 1 then
				table.insert(moves.parts, part)
				table.insert(moves.cframes, r.cf * CFrame.new(0, -(1 - appear) * 0.3, 0))
			end
			if r.def.crawl and (not litUntil or t < litUntil) then
				part.Size = Vector3.new(r.size.X, r.size.Y, r.size.Z * (0.6 + 0.4 * math.abs(math.sin(age * 9 + r.seed))))
			end
		elseif piece.tongue then
			local tg = piece.tongue
			local grow = math.clamp((age - tg.appear) / 0.12, 0, 1)
			local shrink = if litUntil then math.clamp((t - litUntil) / 0.3, 0, 1) else math.clamp((age - residueLife * 0.7) / (residueLife * 0.3), 0, 1)
			local flick = 0.75 + 0.25 * math.sin(age * 13 + tg.seed) + 0.1 * math.sin(age * 29 + tg.seed * 2)
			local h = math.max(0.05, tg.h * grow * (1 - shrink) * flick)
			part.Size = Vector3.new(tg.w * 0.5, h, tg.w)
			part.Color = effect.palette.saturated:Lerp(effect.palette.core, 0.35 * (0.5 + 0.5 * math.sin(age * 17 + tg.seed)))
			table.insert(moves.parts, part)
			table.insert(moves.cframes, CFrame.new(tg.base + Vector3.new(0, h * 0.5, 0)) * CFrame.Angles(0, tg.yaw, 0))
			piece.base = if grow <= 0 or shrink >= 1 then 1 else 0.1 + 0.3 * shrink
		elseif piece.tile then
			local tl = piece.tile
			local rise = math.clamp((age - tl.appear) / 0.1, 0, 1)
			local over = 1 + 0.25 * math.sin(math.pi * rise)
			table.insert(moves.parts, part)
			table.insert(moves.cframes, tl.cf * CFrame.new(0, -(1 - rise * over) * 0.6 - fadeAll * 0.5, 0))
			piece.base = fadeAll
		elseif piece.gui then
			-- Scorch fades with the mark; the glow film burns bright, then cools (or holds for Burn).
			local opacity
			if piece.glow then
				if litUntil then
					opacity = if t < litUntil then 0.85 + 0.15 * math.sin(age * 7) else 0
				else
					opacity = math.clamp(1 - (age - 0.25) / 0.6, 0, 1) * math.clamp(age / 0.06, 0, 1)
				end
			else
				local fadeIn = math.clamp(age / 0.12, 0, 1)
				opacity = fadeIn * (1 - fadeAll)
			end
			opacity *= piece.factor
			for i = 1, piece.blobs or 0 do
				local frame = piece.gui:FindFirstChild("B" .. i)
				if frame then
					local base = frame:GetAttribute("Base") or 0.8
					frame.BackgroundTransparency = 1 - (1 - base) * opacity
				end
			end
			easeFactor(piece)
		end
	end
	if #moves.parts > 0 then
		Workspace:BulkMoveTo(moves.parts, moves.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local endAt = math.max(life, residueLife, if litUntil then litUntil - effect.start + 0.55 else 0)
	return age < endAt
end

-- Places the ground mark. Returns a handle (or nil when gated off or Light).
function GroundReaction.Mark(spec)
	if not enabled() or type(spec) ~= "table" or typeof(spec.position) ~= "Vector3" then
		return nil
	end
	local tier = tierName(spec.tier)
	local isBurn = type(spec.burnUntil) == "number"
	if tier == "Light" and not isBurn and not spec.lifetime then
		return nil -- the spectacle stack: Light has no ground mark
	end
	local isReduced = reduced(spec.quality)
	local rng = Random.new(tonumber(spec.seed) or math.floor(os.clock() * 1000) % 100000)
	local fp = normalize(spec.footprint, spec.position, spec.direction)
	local palette = paletteOf(spec)
	local style = if type(spec.residue) == "string" then spec.residue else "energy"
	local params = sampleParams()
	local cache = {}
	local function floorSample(p)
		local key = string.format("%d,%d", math.floor(p.X / 3), math.floor(p.Z / 3))
		local s = cache[key]
		if not s then
			s = GroundReaction.Sample(p, params)
			cache[key] = s
		end
		return s
	end
	local centerSample = floorSample(if fp.shape == "Lane" then fp.center else fp.center)
	local lifetime = tonumber(spec.lifetime) or LIFETIME[tier] or 1.5
	local effect = {
		kind = "mark",
		start = now(),
		lifetime = lifetime,
		residueLife = residueLifetime(lifetime, spec.rarityTier),
		burnUntil = if isBurn then spec.burnUntil else nil,
		palette = palette,
		tier = tier,
		footprint = fp,
		floor = centerSample,
		style = style,
		reduced = isReduced,
		moves = { parts = {}, cframes = {} },
		update = markUpdate,
		pieces = {},
	}
	if isBurn then
		effect.residueLife = math.max(0, spec.burnUntil - effect.start)
	end
	local kinds = kindSet(spec.kind)
	if isBurn then
		kinds.residue = true
	end
	if fp.shape == "Multi" and fp.parts then
		-- Each part marks its own ground; package 2 parts carry `origin` and an `at` offset (seconds
		-- after contact), so later parts mark when they land.
		for _, sub in fp.parts do
			local child = table.clone(spec)
			child.footprint = sub
			child.position = if type(sub) == "table" and typeof(sub.center) == "Vector3"
				then sub.center
				elseif type(sub) == "table" and typeof(sub.origin) == "Vector3" then sub.origin
				else spec.position
			local delay = if type(sub) == "table" then tonumber(sub.at) or 0 else 0
			if delay > 0 then
				task.delay(math.min(delay, 5), GroundReaction.Mark, child)
			else
				GroundReaction.Mark(child)
			end
		end
		return nil
	elseif fp.shape == "Path" and fp.points then
		for i = 1, #fp.points - 1 do
			local a, b = fp.points[i], fp.points[i + 1]
			local child = table.clone(spec)
			child.footprint = { shape = "Lane", origin = a, direction = b - a, width = fp.width, length = (b - a).Magnitude }
			GroundReaction.Mark(child)
		end
		return nil
	end
	local hot = (tier == "Heavy" or tier == "Ultimate") and not (RESIDUE[style] or RESIDUE.energy).dark
	if kinds.crack then
		cracksFor(effect, fp, if tier == "Light" then "Medium" else tier, rng, floorSample, palette, hot)
		if not isReduced then
			tilesFor(effect, fp, rng, floorSample, TILES[tier] or 0)
		end
	end
	if kinds.scorch and (tier == "Heavy" or tier == "Ultimate" or spec.kind == "scorch" or isBurn) then
		scorchFor(effect, fp, rng, centerSample.color, tier, centerSample.y)
	end
	if kinds.residue then
		local count = RESIDUE_COUNT[tier] or RESIDUE_COUNT.Medium
		if isBurn then
			count = math.max(count, 10)
		end
		if isReduced then
			count = math.ceil(count / 2) -- Reduced Effects: half the particles, the silhouette stays
		end
		residueFor(effect, fp, tier, rng, floorSample, palette, if isBurn and not RESIDUE[style] then "fire" else style, count, if isBurn then 1.6 else 1)
		if isBurn and (RESIDUE[style] or RESIDUE.fire).lit then
			tonguesFor(effect, fp, rng, floorSample, palette, if isReduced then 4 else 9)
		end
		if (RESIDUE[style] or RESIDUE.energy).lit or isBurn then
			glowFilm(effect, fp, rng, palette, centerSample.y)
		end
	end
	stats.marks += 1
	register(effect)
	return effect
end

-- ── Ballistic pieces: debris, shards ─────────────────────────────────────────────────────────────
local function burstUpdate(effect, t, dt)
	local age = t - effect.start
	local moves = effect.moves
	table.clear(moves.parts)
	table.clear(moves.cframes)
	local anyAlive = false
	dt = math.min(dt, 1 / 20)
	for _, piece in effect.pieces do
		local b = piece.body
		if b then
			if age >= b.delay then
				local life = b.life
				if b.state == "fly" then
					b.vel -= Vector3.new(0, effect.gravity * dt, 0)
					b.pos += b.vel * dt
					b.rot = b.rot * CFrame.fromAxisAngle(b.axis, b.spin * dt)
					local bottom = b.pos.Y - b.half
					if b.floor and bottom <= b.floor and b.vel.Y < 0 then
						if b.bounces < effect.bounces then
							b.bounces += 1
							b.pos = Vector3.new(b.pos.X, b.floor + b.half, b.pos.Z)
							b.vel = Vector3.new(b.vel.X * 0.45, -b.vel.Y * 0.32, b.vel.Z * 0.45)
							b.spin *= 0.4
						else
							b.state = "rest"
							b.pos = Vector3.new(b.pos.X, b.floor + b.half * 0.85, b.pos.Z)
							local _, yaw = b.rot:ToEulerAnglesYXZ()
							b.restRot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(b.restTilt), 0, 0)
							b.restAt = age
						end
					end
				elseif b.state == "rest" then
					b.rot = b.rot:Lerp(b.restRot, math.min(1, dt * 18))
				end
				local fade = math.clamp((age - (life - 0.45)) / 0.45, 0, 1)
				local sink = if b.state == "rest" then fade * b.half * 1.6 else 0
				piece.base = 1 - (1 - b.alpha) * (1 - fade) * math.clamp((age - b.delay) / 0.04, 0, 1)
				table.insert(moves.parts, piece.part)
				table.insert(moves.cframes, CFrame.new(b.pos - Vector3.new(0, sink, 0)) * b.rot)
				if age < life then
					anyAlive = true
				end
			else
				piece.base = 1
				anyAlive = true
			end
		elseif piece.rim then
			local rm = piece.rim
			local rise = math.clamp((age - rm.appear) / 0.12, 0, 1)
			local over = 1 + 0.18 * math.sin(math.pi * rise)
			local fall = math.clamp((age - (effect.lifetime - 0.6)) / 0.6, 0, 1)
			table.insert(moves.parts, piece.part)
			table.insert(moves.cframes, rm.cf * CFrame.new(0, -(1 - rise * over) * rm.h - fall * rm.h, 0))
			piece.base = if rise <= 0 then 1 else fall * 0.6
			if age < effect.lifetime then
				anyAlive = true
			end
		elseif piece.gui then
			local fade = math.clamp((age - (effect.lifetime - 0.6)) / 0.6, 0, 1)
			local opacity = math.clamp(age / 0.1, 0, 1) * (1 - fade) * piece.factor
			for i = 1, piece.blobs or 0 do
				local frame = piece.gui:FindFirstChild("B" .. i)
				if frame then
					frame.BackgroundTransparency = 1 - (1 - (frame:GetAttribute("Base") or 0.8)) * opacity
				end
			end
			easeFactor(piece)
		end
	end
	if #moves.parts > 0 then
		Workspace:BulkMoveTo(moves.parts, moves.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return anyAlive
end

local function addBody(effect, part, pos, vel, opts)
	local size = part.Size
	local piece = track(effect, part, 1, false)
	piece.body = {
		pos = pos,
		vel = vel,
		rot = CFrame.Angles(opts.rng:NextNumber(0, 6.28), opts.rng:NextNumber(0, 6.28), opts.rng:NextNumber(0, 6.28)),
		axis = Vector3.new(opts.rng:NextNumber(-1, 1), opts.rng:NextNumber(-1, 1), opts.rng:NextNumber(-1, 1)).Unit,
		spin = opts.rng:NextNumber(5, 12),
		half = math.min(size.X, size.Y, size.Z) * 0.5,
		floor = opts.floor,
		bounces = 0,
		state = "fly",
		delay = opts.delay or 0,
		life = opts.life,
		alpha = opts.alpha or 0,
		restTilt = opts.rng:NextNumber(-12, 12),
	}
	part.CFrame = CFrame.new(pos)
	return piece
end

-- Package 3's studded brick meshes, when its kit is present. The pool loads a template the first time
-- it is asked (a yield), so the kit is prewarmed in the background and used only once it has loaded;
-- until then, and whenever the kit is absent, debris uses native studded parts.
local KIT_DEBRIS = { chunk = "BrickChunk", plate = "BrickPlate", studs = "StudCluster", rim = "CraterRim" }
local kitState = nil -- nil = not tried, "loading", "ready", "absent"
local debrisSerial = 0
local function kitEntry(name)
	if not MeshKit then
		return nil
	end
	local ok, entry = pcall(function()
		return if type(MeshKit.Get) == "function" then MeshKit.Get(name) else MeshKit[name]
	end)
	return if ok and type(entry) == "table" and typeof(entry.nativeSize) == "Vector3" then entry else nil
end
local function kitDebris()
	resolveSeams()
	if kitState == "ready" then
		return KIT_DEBRIS
	elseif kitState ~= nil then
		return nil
	end
	if not (MeshPool and MeshKit and type(MeshPool.Acquire) == "function" and type(MeshPool.Prewarm) == "function") then
		kitState = "absent"
		return nil
	end
	local names = {}
	for _, name in KIT_DEBRIS do
		if not kitEntry(name) then
			kitState = "absent"
			return nil
		end
		table.insert(names, name)
	end
	kitState = "loading"
	task.spawn(function()
		local ok = pcall(MeshPool.Prewarm, names, 0)
		kitState = if ok then "ready" else "absent"
	end)
	return nil
end
GroundReaction.KitState = function()
	return kitState
end

-- One studded debris piece: a package 3 kit mesh when ready (returns part, handle), else a native part.
local function debrisPiece(kit, name, width, color, castKey)
	if kit and name then
		local entry = kitEntry(name)
		if entry then
			local size = entry.nativeSize * (width / math.max(entry.nativeSize.X, 1e-3))
			local ok, handle = pcall(MeshPool.Acquire, name, {
				material = Enum.Material.Plastic,
				color = color,
				quality = "Full",
				castId = castKey,
				size = size,
				outline = false,
				cframe = HIDDEN,
			})
			if ok and type(handle) == "table" and handle.Part then
				handle.Part.Transparency = 1
				return handle.Part, handle
			end
		end
	end
	return nil, nil
end

-- Studded brick debris thrown from the impact in the floor's own sampled colour.
function GroundReaction.Debris(spec)
	if not enabled() or type(spec) ~= "table" or typeof(spec.position) ~= "Vector3" then
		return nil
	end
	if reduced(spec.quality) then
		return nil -- Reduced Effects drops debris
	end
	local tier = tierName(spec.tier)
	local count = math.floor(tonumber(spec.count) or DEBRIS[tier] or 6)
	local crater = spec.crater == true or (spec.crater == nil and tier == "Ultimate")
	if count <= 0 and not crater then
		return nil
	end
	local rng = Random.new(tonumber(spec.seed) or math.floor(os.clock() * 7919) % 100000)
	local radius = tonumber(spec.radius) or 12
	local fp = if spec.footprint then normalize(spec.footprint, spec.position, spec.direction) else nil
	local params = sampleParams()
	local lifetime = tonumber(spec.lifetime) or math.max(LIFETIME[tier] or 1.5, 1.4)
	local effect = {
		kind = "debris",
		start = now(),
		lifetime = lifetime,
		gravity = tonumber(spec.gravity) or GRAVITY,
		bounces = 1,
		moves = { parts = {}, cframes = {} },
		update = burstUpdate,
		pieces = {},
		samples = {},
	}
	local scale = math.clamp(radius / 18, 0.7, 1.6) * (if tier == "Ultimate" then 1.25 else 1)
	local spread = tonumber(spec.spread) or 0.35
	local upSpeed = tonumber(spec.upSpeed)
	local kit = kitDebris()
	-- Unique per effect: several debris bursts of one cast (Launch bricks per mob) end at different times.
	debrisSerial += 1
	local castKey = "p5-debris:" .. tostring(spec.castId or "loose") .. ":" .. debrisSerial
	effect.castKey = castKey
	effect.meshes = {}
	effect.source = if kit then "VfxMeshPool" else "native"
	for i = 1, count do
		local start
		if fp and fp.shape == "Lane" then
			start = randomPoint(fp, rng, 0)
		else
			local a = rng:NextNumber(0, math.pi * 2)
			start = spec.position + Vector3.new(math.sin(a), 0, math.cos(a)) * (radius * spread * math.sqrt(rng:NextNumber()))
		end
		local sample = GroundReaction.Sample(start, params)
		if i <= 3 then
			table.insert(effect.samples, { name = sample.name, color = sample.color:ToHex(), material = sample.material.Name })
		end
		local plate = i % 3 == 0
		local studs = i % 5 == 0
		local s = scale * rng:NextNumber(0.75, 1.25)
		local color = shade(sample.color, rng:NextNumber(-0.1, 0.06))
		local kitName = if not kit then nil elseif studs then kit.studs elseif plate then kit.plate else kit.chunk
		local part, handle = debrisPiece(kit, kitName, (if studs then 1.5 elseif plate then 1.8 else 2) * s, color, castKey)
		if handle then
			table.insert(effect.meshes, handle)
		else
			part = acquire("block")
			if not part then
				break
			end
			part.Size = if plate then Vector3.new(1.8 * s, 0.4 * s, 1.8 * s) else Vector3.new(1.8 * s, 1.1 * s, 0.9 * s)
			part.Material = if plate and sample.material ~= Enum.Material.Neon and sample.material ~= Enum.Material.Glass and sample.material ~= Enum.Material.ForceField
				then sample.material
				else Enum.Material.Plastic
			part.TopSurface = Enum.SurfaceType.Studs
			part.Color = color
		end
		local out = start - spec.position
		out = if Vector3.new(out.X, 0, out.Z).Magnitude > 0.1 then Vector3.new(out.X, 0, out.Z).Unit else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit
		local horiz = rng:NextNumber(6, 15) * math.sqrt(radius / 16)
		local up = upSpeed and upSpeed * rng:NextNumber(0.75, 1) or rng:NextNumber(18, 30) * (if tier == "Ultimate" then 1.25 else 1)
		local piece = addBody(effect, part, Vector3.new(start.X, sample.y + part.Size.Y * 0.5, start.Z), out * horiz + Vector3.new(0, up, 0), {
			rng = rng,
			floor = sample.y,
			delay = rng:NextNumber(0, 0.05),
			life = lifetime,
		})
		piece.handle = handle
	end
	if crater then
		local center = spec.position
		local sample = GroundReaction.Sample(center, params)
		local rc = math.clamp(radius * 0.32, 4, 12)
		local n = 12
		-- Package 3's CraterRim (fourteen studded slabs leaning outward) when the kit is ready.
		local rimPart, rimHandle = debrisPiece(kit, kit and kit.rim, rc * 2.3, shade(sample.color, -0.06), castKey)
		if rimHandle then
			table.insert(effect.meshes, rimHandle)
			local entry = kitEntry(kit.rim)
			local h = rimPart.Size.Y
			local pivotY = if entry then entry.pivot.Y * (rimPart.Size.Y / entry.nativeSize.Y) else -h * 0.36
			local cf = CFrame.new(center.X, sample.y - pivotY - h * 0.08, center.Z)
			rimPart.CFrame = cf * CFrame.new(0, -h, 0)
			local piece = track(effect, rimPart, 1, true)
			piece.rim = { cf = cf, h = h, appear = 0 }
			piece.handle = rimHandle
			n = 0
		end
		for k = 1, n do
			local a = (k / n) * math.pi * 2
			local outward = Vector3.new(math.sin(a), 0, math.cos(a))
			local p = center + outward * rc
			local ps = GroundReaction.Sample(p, params)
			local part = acquire("block")
			if not part then
				break
			end
			local h = rng:NextNumber(2.2, 3.4) * math.clamp(rc / 7, 0.8, 1.5)
			part.Size = Vector3.new(2 * rc * math.tan(math.pi / n) * 1.15, h, 0.9 * math.clamp(rc / 7, 0.8, 1.4))
			part.Material = Enum.Material.Plastic
			part.TopSurface = Enum.SurfaceType.Studs
			part.Color = shade(ps.color, rng:NextNumber(-0.12, 0.02))
			local cf = CFrame.lookAlong(Vector3.new(p.X, ps.y, p.Z), outward) * CFrame.Angles(-math.rad(rng:NextNumber(30, 42)), 0, 0) * CFrame.new(0, h * 0.5 - 0.45, 0)
			part.CFrame = cf * CFrame.new(0, -h, 0)
			local piece = track(effect, part, 1, true)
			piece.rim = { cf = cf, h = h, appear = rng:NextNumber(0, 0.04) }
		end
		-- Dark bowl inside the rim.
		local bowl = film(effect, CFrame.new(center.X, sample.y + 0.05, center.Z), rc * 2, rc * 2, false)
		if bowl then
			local dark = scorchColor(sample.color)
			bowl.blobs = 3
			blob(bowl.gui, 1, 0.5, 0.5, 1, 1, dark, 0.55)
			blob(bowl.gui, 2, 0.5, 0.5, 0.7, 0.7, dark, 0.5)
			blob(bowl.gui, 3, 0.5, 0.5, 0.4, 0.4, dark:Lerp(BLACK, 0.5), 0.5)
		end
		effect.crater = { radius = rc, color = sample.color:ToHex() }
	end
	stats.debris += 1
	register(effect)
	return effect
end

-- Generic shard burst (shell shatter, glyph detonation, guard-break shards). Not floor-coloured.
function GroundReaction.Burst(spec)
	if not enabled() or type(spec) ~= "table" or type(spec.points) ~= "table" then
		return nil
	end
	local isReduced = reduced(spec.quality)
	local rng = Random.new(math.floor(os.clock() * 104729) % 100000)
	local effect = {
		kind = "burst",
		start = now(),
		lifetime = tonumber(spec.life) or 0.8,
		gravity = tonumber(spec.gravity) or GRAVITY,
		bounces = 0,
		moves = { parts = {}, cframes = {} },
		update = burstUpdate,
		pieces = {},
	}
	local center = spec.center
	local params = sampleParams()
	for i, p in spec.points do
		if isReduced and i % 2 == 0 then
			continue
		end
		local part = acquire(spec.shape or "wedge")
		if not part then
			break
		end
		local s = (tonumber(spec.size) or 0.8) * rng:NextNumber(0.7, 1.3)
		part.Size = Vector3.new(s * 0.7, s * 1.3, s * 0.5)
		part.Material = spec.material or Enum.Material.Glass
		part.Color = if typeof(spec.color) == "Color3" then spec.color else WHITE
		local out = if typeof(center) == "Vector3" then p - center else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		out = if out.Magnitude > 0.05 then out.Unit else Vector3.yAxis
		local floorY = if spec.floor == false then nil else GroundReaction.Sample(p, params).y
		addBody(effect, part, p, out * (tonumber(spec.speed) or 14) * rng:NextNumber(0.7, 1.2) + Vector3.new(0, tonumber(spec.up) or 10, 0), {
			rng = rng,
			floor = floorY,
			life = effect.lifetime,
			alpha = tonumber(spec.transparency) or 0,
		})
	end
	stats.bursts += 1
	register(effect)
	return effect
end

-- A ground streak (drag groove, skid line) from `from` toward `to`, growing over `grow` seconds.
local function streakUpdate(effect, t, dt)
	local age = t - effect.start
	local grow = if effect.grow > 0 then math.clamp(age / effect.grow, 0, 1) else 1
	local tip = if effect.follow then effect.follow() else nil
	local to = if typeof(tip) == "Vector3" then Vector3.new(tip.X, effect.y, tip.Z) else effect.from:Lerp(effect.to, grow)
	local d = to - effect.from
	local len = Vector3.new(d.X, 0, d.Z).Magnitude
	local fade = math.clamp((age - (effect.lifetime - 0.5)) / 0.5, 0, 1)
	local piece = effect.pieces[1]
	if piece then
		if len > 0.1 then
			piece.part.Size = Vector3.new(effect.width, 0.06, len)
			piece.part.CFrame = CFrame.lookAlong(effect.from:Lerp(to, 0.5), Vector3.new(d.X, 0, d.Z))
			piece.base = 0.15 + 0.85 * fade
		else
			piece.base = 1
		end
	end
	return age < effect.lifetime
end

function GroundReaction.Streak(spec)
	if not enabled() or type(spec) ~= "table" or typeof(spec.from) ~= "Vector3" then
		return nil
	end
	local sample = GroundReaction.Sample(spec.from)
	local part = acquire("block")
	if not part then
		return nil
	end
	part.Color = if typeof(spec.color) == "Color3" then spec.color else crackColor(sample.color)
	part.Material = Enum.Material.SmoothPlastic
	part.Size = Vector3.new(0.1, 0.06, 0.1)
	local y = sample.y + 0.05
	local effect = {
		kind = "streak",
		start = now(),
		from = Vector3.new(spec.from.X, y, spec.from.Z),
		to = if typeof(spec.to) == "Vector3" then Vector3.new(spec.to.X, y, spec.to.Z) else Vector3.new(spec.from.X, y, spec.from.Z),
		y = y,
		width = tonumber(spec.width) or 0.5,
		lifetime = tonumber(spec.lifetime) or 1.5,
		grow = tonumber(spec.grow) or 0.4,
		follow = spec.follow,
		update = streakUpdate,
		pieces = {},
		floor = sample,
	}
	track(effect, part, 1, true)
	stats.streaks += 1
	register(effect)
	return effect
end

-- A dust puff at a floor point, tinted from the floor. Package 4's Impact library plays it when
-- present; the stand-in is three expanding floor-tinted balls.
local function puffUpdate(effect, t, dt)
	local age = t - effect.start
	local u = math.clamp(age / effect.life, 0, 1)
	local moves = effect.moves
	table.clear(moves.parts)
	table.clear(moves.cframes)
	for i, piece in effect.pieces do
		local p = piece.puff
		local s = p.size * (0.5 + 1.1 * (1 - (1 - u) ^ 2))
		piece.part.Size = Vector3.new(s, s * 0.7, s)
		table.insert(moves.parts, piece.part)
		table.insert(moves.cframes, CFrame.new(p.origin + p.drift * (1 - (1 - u) ^ 2)))
		piece.base = 0.35 + 0.65 * u
		local _ = i
	end
	if #moves.parts > 0 then
		Workspace:BulkMoveTo(moves.parts, moves.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return u < 1
end

function GroundReaction.Puff(position, opts)
	if not enabled() or typeof(position) ~= "Vector3" then
		return nil
	end
	opts = opts or {}
	resolveSeams()
	local sample = GroundReaction.Sample(position)
	local color = if typeof(opts.color) == "Color3" then opts.color else shade(sample.color, 0.25)
	local size = tonumber(opts.size) or 1.6
	if Flipbooks and type(Flipbooks.Burst) == "function" then
		local ok = pcall(Flipbooks.Burst, "Impact", "DustPuff", {
			at = CFrame.new(position.X, sample.y + 0.2, position.Z),
			count = opts.count or 3,
			size = size,
			color = color,
			quality = if reduced(opts.quality) then "Reduced" else "Full",
		})
		if ok then
			return true
		end
	end
	local rng = Random.new(math.floor(os.clock() * 31337) % 100000)
	local effect = { kind = "puff", start = now(), life = tonumber(opts.life) or 0.45, moves = { parts = {}, cframes = {} }, update = puffUpdate, pieces = {} }
	local n = if reduced(opts.quality) then 1 else (opts.count or 3)
	for _ = 1, n do
		local part = acquire("ball")
		if not part then
			break
		end
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		local piece = track(effect, part, 0.35, true)
		local spread = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * size * 0.4
		piece.puff = {
			origin = Vector3.new(position.X, sample.y + size * 0.3, position.Z) + spread,
			drift = spread * 0.8 + Vector3.new(0, size * rng:NextNumber(0.3, 0.7), 0) + (if typeof(opts.drift) == "Vector3" then opts.drift else Vector3.zero),
			size = size * rng:NextNumber(0.7, 1.2),
		}
	end
	register(effect)
	return effect
end

-- A ground Mark (package 2 `Mark` target with `ground = true`): a lit sigil in the species' colours
-- on the floor for the mark's lifetime, at most one per point. Detonation ends it with a burst.
local sigils = {} -- [key] = effect
local function sigilUpdate(effect, t, _dt)
	local age = t - effect.start
	local piece = effect.pieces[1]
	if not piece then
		return false
	end
	local fadeIn = math.clamp(age / 0.15, 0, 1)
	local fadeOut = math.clamp((age - effect.lifetime) / 0.3, 0, 1)
	local opacity = fadeIn * (1 - fadeOut) * (0.78 + 0.22 * math.sin(age * 5)) * piece.factor
	for i = 1, piece.blobs or 0 do
		local frame = piece.gui:FindFirstChild("B" .. i)
		if frame then
			frame.BackgroundTransparency = 1 - (1 - (frame:GetAttribute("Base") or 0.8)) * opacity
			if frame:GetAttribute("Spin") then
				frame.Rotation = 45 + (age * 40) % 360
			end
		end
	end
	easeFactor(piece)
	return age < effect.lifetime + 0.3
end

function GroundReaction.Sigil(spec)
	if not enabled() or type(spec) ~= "table" or typeof(spec.position) ~= "Vector3" then
		return nil
	end
	local key = spec.key or string.format("%d,%d", math.floor(spec.position.X / 2), math.floor(spec.position.Z / 2))
	local old = sigils[key]
	if old and effects[old] then
		endEffect(old)
	end
	local palette = paletteOf(spec)
	local radius = math.clamp(tonumber(spec.radius) or 8, 2, 40)
	local sample = GroundReaction.Sample(spec.position)
	local effect = {
		kind = "sigil",
		start = now(),
		lifetime = math.clamp(tonumber(spec.lifetime) or 6, 0.3, 30),
		update = sigilUpdate,
		pieces = {},
		floor = sample,
		key = key,
	}
	local piece = film(effect, CFrame.new(spec.position.X, sample.y + 0.07, spec.position.Z), radius * 2, radius * 2, true)
	if not piece then
		return nil
	end
	local i = 0
	for k = 1, 16 do
		local a = (k / 16) * math.pi * 2
		i += 1
		blob(piece.gui, i, 0.5 + math.cos(a) * 0.44, 0.5 + math.sin(a) * 0.44, 0.07, 0.07, palette.saturated, 0.15)
	end
	for k = 1, 6 do
		local a = (k / 6) * math.pi * 2 + 0.26
		i += 1
		blob(piece.gui, i, 0.5 + math.cos(a) * 0.27, 0.5 + math.sin(a) * 0.27, 0.09, 0.09, palette.core, 0.2)
	end
	i += 1
	blob(piece.gui, i, 0.5, 0.5, 0.3, 0.3, palette.dark, 0.25)
	i += 1
	local diamond = blob(piece.gui, i, 0.5, 0.5, 0.2, 0.2, palette.saturated, 0.1)
	local corner = diamond:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0.12, 0)
	end
	diamond:SetAttribute("Spin", true)
	i += 1
	blob(piece.gui, i, 0.5, 0.5, 0.07, 0.07, palette.core, 0)
	piece.blobs = i
	effect.palette = palette
	effect.radius = radius
	effect.center = Vector3.new(spec.position.X, sample.y, spec.position.Z)
	sigils[key] = effect
	register(effect)
	return effect
end

-- Ends the ground sigil nearest `position` (within its radius); with `burst`, its pieces fly.
function GroundReaction.DetonateSigil(position, quality)
	if not enabled() or typeof(position) ~= "Vector3" then
		return false
	end
	local best, bestD
	for key, effect in sigils do
		if not effects[effect] then
			sigils[key] = nil
		else
			local d = Vector3.new(effect.center.X - position.X, 0, effect.center.Z - position.Z).Magnitude
			if d <= effect.radius + 2 and (not bestD or d < bestD) then
				best, bestD = effect, d
			end
		end
	end
	if not best then
		return false
	end
	local points = {}
	for k = 1, 12 do
		local a = (k / 12) * math.pi * 2
		table.insert(points, best.center + Vector3.new(math.sin(a) * best.radius * 0.44, 0.4, math.cos(a) * best.radius * 0.44))
	end
	sigils[best.key] = nil
	endEffect(best)
	GroundReaction.Burst({ points = points, center = best.center, color = best.palette.saturated, material = Enum.Material.Neon, size = 0.6, speed = 10, up = 12, life = 0.6, quality = quality })
	return true
end

-- ── Warning tracking ─────────────────────────────────────────────────────────────────────────────
local started = false
local function startWarnings()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(WARNING_TAG):Connect(function(part)
		if part:IsA("BasePart") then
			warnings[part] = warnings[part] or {}
			if settleAll then
				settleAll()
			end
		end
	end)
	CollectionService:GetInstanceRemovedSignal(WARNING_TAG):Connect(function(part)
		warnings[part] = nil
	end)
	for _, part in CollectionService:GetTagged(WARNING_TAG) do
		if part:IsA("BasePart") then
			warnings[part] = {}
		end
	end
end
startWarnings()

-- ── Studio seams ─────────────────────────────────────────────────────────────────────────────────
function GroundReaction.Lifetime(tier, rarityTier)
	local base = LIFETIME[tierName(tier)] or 1.5
	return base, residueLifetime(base, rarityTier)
end

function GroundReaction.DebrisCount(tier)
	return DEBRIS[tierName(tier)] or 0
end

local function describe(effect)
	if type(effect) ~= "table" then
		return effect
	end
	local counts = {}
	for _, piece in effect.pieces do
		local key = if piece.crack then "crack" elseif piece.residue then "residue" elseif piece.tongue then "tongue" elseif piece.tile then "tile" elseif piece.rim then "rim" elseif piece.body then "body" elseif piece.gui then "film" else "other"
		counts[key] = (counts[key] or 0) + 1
	end
	return {
		kind = effect.kind,
		tier = effect.tier,
		lifetime = effect.lifetime,
		residueLife = effect.residueLife,
		burnUntil = effect.burnUntil,
		litEndedAt = effect.litEndedAt,
		floor = effect.floor and { name = effect.floor.name, color = effect.floor.color:ToHex(), material = effect.floor.material.Name } or nil,
		samples = effect.samples,
		crater = effect.crater,
		source = effect.source,
		counts = counts,
		parts = #effect.pieces,
		reduced = effect.reduced,
		minFactor = (function()
			local m = 1
			for _, piece in effect.pieces do
				m = math.min(m, piece.factor)
			end
			return m
		end)(),
	}
end
GroundReaction.Describe = describe

function GroundReaction.DebugState()
	if not isStudio then
		return {}
	end
	local active = {}
	for effect in effects do
		table.insert(active, describe(effect))
	end
	local free = 0
	for _, pool in pools do
		free += #pool.free
	end
	local samples = {}
	for _, s in lastSamples do
		table.insert(samples, { name = s.name, color = s.color:ToHex(), material = s.material.Name, source = s.source })
	end
	return {
		enabled = enabled(),
		active = active,
		created = created,
		live = live,
		free = free,
		stats = table.clone(stats),
		warnings = warningCount(),
		lastSamples = samples,
		folderChildren = if localFolder then #localFolder:GetChildren() else 0,
	}
end

-- Studio-only test entry: ("mark", spec) | ("debris", spec) | ("sample", position) |
-- ("factor", position) | ("clear").
function GroundReaction.Test(name, spec)
	if not isStudio then
		return nil
	end
	if name == "mark" then
		return describe(GroundReaction.Mark(spec)) or "gated"
	elseif name == "debris" then
		return describe(GroundReaction.Debris(spec)) or "gated or reduced"
	elseif name == "impact" then
		local mark = GroundReaction.Mark(spec)
		local fp = mark and mark.footprint
		local debris = GroundReaction.Debris({
			position = if fp and fp.shape == "Lane" then fp.origin + fp.dir * (fp.length * 0.15) else spec.position,
			radius = fp and fp.extent or 12,
			tier = spec.tier,
			quality = spec.quality,
			footprint = if fp and fp.shape == "Lane" then spec.footprint else nil,
			direction = spec.direction,
		})
		return { mark = describe(mark) or "gated", debris = describe(debris) or "gated or reduced" }
	elseif name == "sample" then
		local s = GroundReaction.Sample(spec)
		return { name = s.name, color = s.color:ToHex(), material = s.material.Name, source = s.source, y = s.y }
	elseif name == "factor" then
		return GroundReaction.WarningFactor(spec)
	elseif name == "clear" then
		GroundReaction.Clear()
		return true
	elseif name == "state" then
		return GroundReaction.DebugState()
	end
	return nil
end

local _ = player
return GroundReaction
