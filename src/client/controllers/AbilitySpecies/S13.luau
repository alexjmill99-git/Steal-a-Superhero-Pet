--!nonstrict
-- S13 Haildrum species hero layers (pet ability overhaul, Phase 2 pilot). Loaded by CastDirector's species hunk.
-- Seam decisions: D:\Roblox\SuperheroPets\ability\coordinator\briefs\phase2-seam-decisions-1129.md.
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S13". The Cast Director draws the shared spectacle stack (aura,
-- dim, impact frames, hit-stop, shake, light, rings, dust skirt, ground mark and debris); this module draws what is
-- Haildrum's own: the hero shapes (cracks, splinter spikes, heaved ridges, slab fans, pit, rubble column, block grid,
-- corrugations, dominoes, the surf), the species Niagara layers, and the cast performance of the pet (re-posed at
-- RenderPriority Character+2, after PetController's BulkMoveTo) or of the avatar (R15 joints in PreSimulation).
-- Every element runs on CastDirector.Clock(castId) (server time less hit-stop) and the server's part times, so the
-- drawn fronts meet the damage on the first damaging frame (law 10). Pool geometry is acquired under the castId and
-- quality, so the Director's End frees it. Art never extends more than 10% past the footprint.
--
-- Niagara: shared /Game/AbilityLib Impact effects (AbilityLibrary) plus two species systems baked from
-- /Game/AbilityLib/Species/S13 (NS_RidgeHeave for E, NS_SurfBreak for Q), registered below as library "Haildrum".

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
-- soft-hero retrofit G04 (9 Dec): the soft helpers and the kit, each optional (the old parts stay without them)
local function optionalModule(parent, name)
	local m = parent and parent:FindFirstChild(name)
	if not (m and m:IsA("ModuleScript")) then
		return nil
	end
	local ok, r = pcall(require, m)
	return if ok then r else nil
end
local Line = optionalModule(controllers, "AbilitySoftLine")
local Orb = optionalModule(controllers, "AbilitySoftOrb")
local MeshKit = optionalModule(Shared:WaitForChild("Vfx"), "MeshKit")
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local Library = require(Shared:WaitForChild("Vfx"):WaitForChild("AbilityLibrary"))
local Perform = require(Shared:WaitForChild("Pets"):WaitForChild("HaildrumCast"))

local KIT_ID = "S13"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()

local Species = {}

-- ── Species Niagara library (generated: D:\Roblox\SuperheroPets\ability\S13\niagara\HaildrumLibrary.generated.luau) ──
local HAILDRUM_LIBRARY = {
	RidgeHeave = {
		system = "/Game/AbilityLib/Species/S13/NS_RidgeHeave",
		seed = 3101,
		version = 2,
		duration = 1.0,
		view = "side",
		pivot = { 0.5, 0.8333 },
		studs = 24.0,
		use = "Haildrum E: ride each racing ridge (emit every 6-8 studs at the crest); tint emissive coral, dark floor colour.",
		stages = { first = 0, peak = 23, last = 61 },
		emissive = { textureId = "rbxassetid://132683215813253", grid = 8, frames = 64, lifetime = 1.0, cellSize = 128 },
		dark = { textureId = "rbxassetid://95212580686521", grid = 8, frames = 64, lifetime = 1.0, cellSize = 128 },
	},
	SurfBreak = {
		system = "/Game/AbilityLib/Species/S13/NS_SurfBreak",
		seed = 3203,
		version = 2,
		duration = 1.6,
		view = "side",
		pivot = { 0.3438, 0.8812 },
		studs = 32.0,
		use = "Haildrum Q: the last wave breaking like surf at the lane end; directional (+U = the lane direction). Pass size 104 for a crest ~46 studs above the ground.",
		directional = true,
		stages = { first = 1, peak = 28, last = 61 },
		emissive = { textureId = "rbxassetid://102613342708849", grid = 8, frames = 64, lifetime = 1.6, cellSize = 128 },
		dark = { textureId = "rbxassetid://81082017432820", grid = 8, frames = 64, lifetime = 1.6, cellSize = 128 },
	},
}
Library.Haildrum = Library.Haildrum or HAILDRUM_LIBRARY
Species.Library = HAILDRUM_LIBRARY

-- Surf crest height in studs per stud of burst size (t05 bake: crest 142 uu in a 320 uu cell; size 104 -> 46 studs).
local SURF_CREST_PER_SIZE = 46 / 104

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local folder
local partFree = {}
local stats = { casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, poseCasts = 0 }
Species.Stats = stats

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

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

-- Hero bricks: the palette navy carrying a quarter of the floor's own colour, so heaved ground reads as Haildrum's
-- navy-and-coral on any floor and never melts into a bright one.
local function heroBrick(cast, _floorColor)
	-- Owner review (29 Nov): the hero wall is the power, not terrain: the palette navy, lifted a touch so studs read.
	return cast.palette.dark:Lerp(Color3.new(1, 1, 1), 0.1)
end

local function warnFactor(p)
	local ok, f = pcall(Ground.WarningFactor, p)
	return if ok and type(f) == "number" then f else 1
end

-- Law 11 (batch 1 pilot touch-up; the gate tool found S13's floor layers opaque inside warnings: 1,100 samples):
-- every frame, after the elements have posed this cast, each pooled mesh and own part whose centre lies inside a
-- live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most GroundReaction's warning opacity.
-- The element sets the unfaded value each frame; a part its element left alone gets its unfaded value back first.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	-- The lower of the true bottom and the gate's own test (centre minus half the unrotated Size.Y).
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	-- GroundReaction ignores points more than 3 studs under the warning's floor, but a spike or slab sinking back
	-- into the floor still shows its top: test its column at no lower than the floor.
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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

-- ── Folder and own parts (crack lines, the pit hole) ────────────────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("HaildrumFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "HaildrumFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)


-- ── Kit stand-ins (soft-hero retrofit G04, 9 Dec; L03's G05 stand-in with L11's line and orb kinds) ───────────────
-- ownPart(cast, shape, kit) returns a stand-in with the Part fields the elements write (Size, CFrame, Transparency,
-- Color, Material) and the law 11 pass reads (Position), forwarded to a soft helper or a pooled GlassPane fitted to the
-- same box. A stand-in starts visible (Transparency 0), as ownPart's Part did. A line is made at its first draw, after the element has set its colour. No motion code changes.
--   line  a straight light line (AbilitySoftLine body on Energy/BeamStrip) down the box's longest axis
--   beam  Neon BeamCylinder down the box's longest axis, a third wider (a solid bar that stands out of the slabs
--         as the old block did; a flat Line ribbon at its centre was buried in the ridge, r1)
--   pane  GlassPane, the box's thinnest axis its thickness (Neon, or SmoothPlastic for a dark or glass plate)
--   orb   a Ball as a Neon SphereShell orb with its glow sheet; bead: the same without the glow (white cores)
local Stand = {}
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local LINE_SETTINGS = { bodyTaper = 1, overlap = 0.1, bodySolid = 0.9, bodyBrightness = 1.6 } -- L02/L11 (G04)

local function lineSetOf(cast)
	if cast.lineSet == nil then
		cast.lineSet = false
		if Line then
			local ok, set = pcall(Line.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, library = "Energy",
				strip = "BeamStrip", colour = { emissive = cast.palette.saturated, core = cast.palette.core }, settings = LINE_SETTINGS })
			cast.lineSet = ok and set or false
		end
	end
	return cast.lineSet or nil
end

local function orbSetOf(cast)
	if cast.orbSet == nil then
		cast.orbSet = false
		if Orb then
			local pal = cast.palette
			local ok, set = pcall(Orb.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = pal.saturated,
				core = pal.core, tint = { emissive = pal.saturated, core = pal.core, dark = pal.dark } })
			cast.orbSet = ok and set or false
		end
	end
	return cast.orbSet or nil
end

local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local function thinZ(cf, size)
	if size.Z <= size.X and size.Z <= size.Y then
		return cf, size
	elseif size.Y <= size.X then
		return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	end
	return cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
end

local function standApply(self)
	local d = rawget(self, "_d")
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	local off = t >= 0.995 or cf == PARK
	if d.kit == "line" then
		if off then
			if d.bolt then
				Line.Hide(d.bolt)
			end
			return
		end
		if not d.bolt then
			local c = d.Color
			local ok, bolt = pcall(Line.Bolt, d.set, { body = 1, bodyLegs = 1, colour = { emissive = c, core = c:Lerp(Color3.new(1, 1, 1), 0.3) } })
			if not ok or not bolt then
				return
			end
			d.bolt = bolt
		end
		local mcf, msize = longY(cf, size)
		local half = msize.Y * 0.5
		local w = math.max(msize.X, msize.Z)
		Line.Pose(d.bolt, (mcf * CFrame.new(0, -half, 0)).Position, (mcf * CFrame.new(0, half, 0)).Position,
			{ alpha = 1 - t, width = w * 1.3, body = w * 1.3, amp = 0 })
		return
	end
	if d.orb then
		if off then
			Orb.Hide(d.orb)
			return
		end
		Orb.Place(d.orb, cf.Position, math.max(size.X, size.Y, size.Z), 1 - t)
		return
	end
	local h = d.h
	if h.released then
		return
	end
	if off then
		h:SetTransparency(1)
		return
	end
	local name, mcf, msize = "GlassPane", nil, nil
	if d.kit == "beam" then
		name = "BeamCylinder"
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	else
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	h:SetTransparency(t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif KIT_FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not KIT_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	if k == "Color" then
		if d.orb then
			d.orb.body.Part.Color = v
		elseif d.h and not d.h.released then
			d.h.Part.Color = v
		end
		return
	elseif k == "Material" then
		if d.h and not d.h.released then
			d.h.Part.Material = if v == PLASTIC then PLASTIC else NEON
		end
		return
	end
	standApply(self)
end

function Stand.Destroy(self)
	local d = rawget(self, "_d")
	if d.bolt then
		pcall(Line.Hide, d.bolt)
	elseif d.orb then
		pcall(Orb.Hide, d.orb)
	elseif d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

local function kitOwn(cast, kit)
	local d = { kit = kit, Size = Vector3.one, CFrame = PARK, Transparency = 0, Color = cast.palette.saturated, Material = NEON }
	if kit == "line" then
		d.set = lineSetOf(cast)
		if not d.set then
			return nil
		end
	elseif kit == "orb" or kit == "bead" then
		local set = orbSetOf(cast)
		if not set then
			return nil
		end
		local ok, orb = pcall(Orb.Add, set, { core = false, shell = 0, glow = if kit == "orb" then 3 else false, hero = kit == "orb" })
		if not ok or not orb then
			return nil
		end
		d.orb = orb
	else
		local name = if kit == "beam" then "BeamCylinder" else "GlassPane"
		if not (MeshKit and MeshKit.Get(name)) then
			return nil
		end
		local ok, h = pcall(Pool.Acquire, name, { castId = cast.id, quality = qualityOf(cast), lifetime = 120, cframe = PARK,
			color = d.Color, material = NEON, outline = false, transparency = 1 })
		if not ok or not h then
			return nil
		end
		d.h = h
		h:SetTransparency(1)
	end
	return setmetatable({ _d = d }, Stand)
end

local function ownPart(cast, shape, kit)
	local cap = if qualityOf(cast) == "Reduced" then 40 else 90
	if cast.ownCount >= cap then
		return nil
	end
	if kit then
		local k = kitOwn(cast, kit)
		if k then
			cast.ownCount += 1
			table.insert(cast.own, k)
			return k
		end
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = if shape == "disc" then Enum.PartType.Cylinder else Enum.PartType.Block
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
		if getmetatable(part) == Stand then
			law11Own[part] = nil
			part:Destroy()
			continue
		end
		law11Own[part] = nil
		part.CFrame = PARK
		local shape = part:GetAttribute("Shape") or "block"
		partFree[shape] = partFree[shape] or {}
		table.insert(partFree[shape], part)
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
	if cast.lineSet then
		pcall(Line.End, cast.lineSet)
	end
	if cast.orbSet then
		pcall(Orb.End, cast.orbSet)
	end
	cast.lineSet, cast.orbSet = nil, nil
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	-- The pool's real-time expiry is only a leak guard (batch 1, G19): endCast on the cast clock releases everything,
	-- and a Director hold (gate tool) pauses that clock, so held frames keep their meshes.
	opts.lifetime = 120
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

-- ── Scheduler: events fire once at their time; elements update until they return false ──────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

-- Deterministic per-cast random.
local function rngFor(cast, salt)
	local seed = 0
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Primitives ───────────────────────────────────────────────────────────────────────────────────

-- A zigzag floor crack from a to b: a hot Neon line (white at the growing front, coral behind) over a dark navy
-- under-line (GroundReaction.Streak). Grows over [t0, t0 + grow]; fades over [fadeAt, fadeAt + fade].
local function crack(cast, a, b, t0, grow, fadeAt, fade, opts)
	opts = opts or {}
	local rnd = rngFor(cast, opts.salt or 7)
	local pal = cast.palette
	local dir = unitFlat(b - a)
	local side = right(dir)
	local total = flat(b - a).Magnitude
	local count = opts.segments or math.max(3, math.floor(total / 4.5))
	local points = { a }
	for i = 1, count - 1 do
		local s = total * i / count
		local jag = (if i % 2 == 0 then 1 else -1) * rnd:NextNumber(0.6, 1.0) * (opts.jag or 1.6)
		table.insert(points, a + dir * s + side * jag)
	end
	table.insert(points, b)
	local segs = {}
	local walked = 0
	local width = opts.width or 0.42
	for i = 1, #points - 1 do
		local p0, p1 = floorAt(cast, points[i]), floorAt(cast, points[i + 1])
		local len = flat(p1 - p0).Magnitude
		local part = ownPart(cast, "block")
		if part then
			part.Material = Enum.Material.Neon
			part.Color = pal.core
			table.insert(segs, { part = part, p0 = p0 + UP * 0.08, p1 = p1 + UP * 0.08, len = len, from = walked })
		end
		pcall(Ground.Streak, {
			from = p0,
			to = p1,
			width = width * 2.6,
			color = pal.dark,
			lifetime = math.max(0.4, fadeAt + fade - t0),
			grow = grow * (len / math.max(total, 1)),
			quality = qualityOf(cast),
		})
		walked += len
	end
	local warn = warnFactor(a)
	element(cast, function(t)
		local front = total * ramp(t, t0, t0 + grow)
		local fadeU = ramp(t, fadeAt, fadeAt + fade)
		local hot = 1 - ramp(t, t0 + grow, t0 + grow + 0.12)
		for _, s in segs do
			local shown = clamp(front - s.from, 0, s.len)
			if shown <= 0.01 then
				s.part.CFrame = PARK
			else
				local u = shown / s.len
				local p1 = s.p0:Lerp(s.p1, u)
				s.part.Size = Vector3.new(width, 0.16, shown)
				s.part.CFrame = CFrame.lookAt((s.p0 + p1) / 2, p1 + (p1 - s.p0).Unit * 0.01)
				local nearFront = front - (s.from + s.len) < 2
				s.part.Color = if opts.white or (nearFront and hot > 0) then pal.core else pal.saturated:Lerp(pal.core, 0.25 * hot)
				s.part.Transparency = 1 - (1 - fadeU) * warn
			end
		end
		return t < fadeAt + fade
	end)
	return points, total
end

-- A splinter spike erupting from the floor at `p`: base rises from below the floor at `riseAt` (0.07 s, overshoot),
-- holds, then sinks back by `sinkEnd`.
local function spike(cast, p, height, riseAt, holdUntil, sinkEnd, rnd)
	local base = floorAt(cast, p)
	local width = 0.14128 * height * 1.7
	local h = acquire(cast, "SpikeSingle", {
		material = Enum.Material.Neon,
		color = cast.palette.saturated,
		outlineColor = cast.palette.dark,
		size = Vector3.new(width, height, width * 1.15),
		cframe = PARK,
	})
	if not h then
		return
	end
	local tilt = CFrame.Angles(rad(rnd:NextNumber(-14, 14)), rad(rnd:NextNumber(0, 360)), rad(rnd:NextNumber(-14, 14)))
	element(cast, function(t)
		if t < riseAt then
			h:PivotTo(PARK)
			return true
		end
		local up = outBack((t - riseAt) / 0.07)
		local down = ramp(t, holdUntil, sinkEnd)
		local lift = height * (up * (1 - down) - 1)
		h:PivotTo(CFrame.new(base + UP * lift) * tilt)
		if t > holdUntil then
			h:SetColor(cast.palette.saturated:Lerp(cast.palette.dark, down * 0.6))
		end
		if t >= sinkEnd then
			h:PivotTo(PARK) -- batch 1: a sunk spike leaves the floor instead of waiting under it for the cast to end
		end
		return t < sinkEnd
	end)
end

-- A studded slab hinged on its near edge at `hinge`, its free end pointing along `outward`; it swings up to
-- `angle` degrees over [t0, t0 + up], holds, and falls back by `t1`. size = (width, thickness, length).
local function slab(cast, hinge, outward, size, angle, t0, up, hold, t1, color)
	local base, sampled = floorAt(cast, hinge)
	local h = acquire(cast, "BrickStudSlab", {
		material = Enum.Material.SmoothPlastic,
		color = color or heroBrick(cast, sampled),
		size = size,
		cframe = PARK,
		outline = false,
	})
	if not h then
		return nil
	end
	local frame = CFrame.lookAt(base, base + unitFlat(outward))
	local warn = warnFactor(base)
	element(cast, function(t)
		if t < t0 then
			h:PivotTo(PARK)
			return true
		end
		local a = angle * outBack((t - t0) / up) * (1 - ramp(t, hold, t1))
		h:PivotTo(frame * CFrame.Angles(rad(a), 0, 0) * CFrame.new(0, size.Y / 2, -size.Z / 2))
		if warn < 1 then
			h:SetTransparency(0.55)
		end
		return t < t1
	end)
	return h
end

-- ── Cast performance ─────────────────────────────────────────────────────────────────────────────

-- ── Skinned plan rigs (HaildrumRig, cloud v229) ──────────────────────────────────────────────────────
-- Performance channels -> HaildrumRig bones (retarget map in HaildrumCast's header). Each entry: { bone, weight }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	Crest = { { "Crest", 1 } },
	WingL = { { "WingL", 1 } },
	WingR = { { "WingR", 1 } },
	Tail = { { "TailFan", 1 } },
	FootL = { { "LegL", 1 } },
	FootR = { { "LegR", 1 } },
}
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones of a plan rig with the same model-pivot basis PetController's setBone uses, so the deltas (model space,
-- beak along -Z) compose onto whatever BodyPlanPose wrote this frame. Bones BodyPlanPose does not drive are
-- written absolutely and reset when no cast poses them.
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
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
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
	rig.head = bones.Head
	rig.beak = bones.BeakTip or bones.CastOrigin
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

local rigCache = setmetatable({}, { __mode = "k" }) -- model -> rig description

local GROUP_ORDER = { "Body", "Head", "Crest", "WingL", "WingR", "Tail", "FootL", "FootR" }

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
			local folder = art:FindFirstChild(pivot.Name)
			for _, part in folder and folder:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces, children = {} }
		end
	end
	for _, g in groups do
		for _, other in groups do
			if other.pivot == g.parentPivot then
				table.insert(other.children, g)
			end
		end
	end
	local rig = { groups = groups, root = model.PrimaryPart, list = {}, frames = {} }
	rigCache[model] = rig
	return rig
end

-- Groups in parent-first order with their own parts (pivot + pieces), cached once per model.
local function orderedGroups(rig)
	if rig.ordered then
		return rig.ordered
	end
	local ordered = {}
	local seen = {}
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

-- Applies the deltas on top of the pose PetController drew this frame. Hierarchical like NativePetRig: each group
-- turns about its own pivot (axes in model space) and carries its children. One transform per group, one multiply
-- and one BulkMoveTo entry per moved part.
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
	local ordered = orderedGroups(rig)
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = deltas[g.name]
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

-- Head blur ghosts for the Q: two translucent copies of the head's main blocks at the extremes of the peck.
local function ghostsFor(cast, model)
	if cast.ghosts ~= nil then
		return cast.ghosts or nil
	end
	local rig = rigFor(model)
	local head = rig and rig.groups.Head
	if not head then
		cast.ghosts = false
		return nil
	end
	local ghosts = {}
	local count = if qualityOf(cast) == "Reduced" then 1 else 2
	for k = 1, count do
		local set = { angle = if k == 1 then 22 else -26, parts = {} }
		for _, piece in head.pieces do
			if piece.Size.Magnitude > 0.45 then
				local copy = ownPart(cast, "block")
				if copy then
					copy.Size = piece.Size
					copy.Color = cast.palette.saturated:Lerp(piece.Color, 0.45)
					copy.Material = Enum.Material.Neon
					copy.Transparency = 0.7
					table.insert(set.parts, { part = copy, source = piece })
				end
			end
		end
		table.insert(ghosts, set)
	end
	cast.ghosts = ghosts
	return ghosts
end

local function stepSmear(cast, rig, blur)
	if not rig.head then
		return
	end
	if cast.smear == nil then
		local set = {}
		set.arc = acquire(cast, "CrescentThin", { material = Enum.Material.Neon, color = cast.palette.saturated, outline = false, transparency = 0.4, size = Vector3.new(1, 0.01915, 0.43152) * 6.5, cframe = PARK })
		set.ghosts = {}
		for i, angle in { 24, 4, -26 } do
			local g = acquire(cast, "SpikeSingle", { material = Enum.Material.Neon, color = if i == 2 then cast.palette.core else (cast.palette.accent or cast.palette.core), outline = false, transparency = 0.45, size = Vector3.new(0.75, 3.4, 0.85), cframe = PARK })
			if g then
				table.insert(set.ghosts, { h = g, angle = angle })
			end
		end
		cast.smear = set
	end
	local set = cast.smear
	local model = cast.model
	local rot = if model then model:GetPivot().Rotation else CFrame.identity
	local head = rig.head.TransformedWorldCFrame.Position
	local show = blur > 0.05
	-- Beak ghosts: the beak at three points of the peck, pointing forward-down from the head, so the stack reads
	-- from behind (a vertical fan) and from the side (a blurred wedge).
	for _, g in set.ghosts do
		if show then
			local frame = CFrame.new(head) * rot * CFrame.Angles(rad(g.angle - 90), 0, 0)
			g.h:PivotTo(frame * CFrame.new(0, 0.6, 0))
			g.h:SetTransparency(1 - 0.6 * blur)
		else
			g.h:PivotTo(PARK)
		end
	end
	if set.arc then
		if show then
			set.arc:PivotTo(CFrame.new(head) * rot * CFrame.Angles(rad(-20), 0, rad(90)))
			set.arc:SetTransparency(1 - 0.6 * blur)
		else
			set.arc:PivotTo(PARK)
		end
	end
end

local function stepGhosts(cast, model, blur)
	local rig = rigFor(model)
	if rig and rig.kind == "bones" then
		stepSmear(cast, rig, blur)
		return
	end
	local ghosts = ghostsFor(cast, model)
	if not ghosts or not rig then
		return
	end
	local pivot = rig.groups.Head.pivot.Position
	local rootRot = rig.root.CFrame.Rotation
	for _, set in ghosts do
		local rot = rootRot * CFrame.Angles(rad(set.angle), 0, 0) * rootRot:Inverse()
		local transform = CFrame.new(pivot) * rot * CFrame.new(-pivot)
		for _, item in set.parts do
			item.part.CFrame = if blur > 0.05 then transform * item.source.CFrame else PARK
			item.part.Transparency = 1 - 0.32 * blur
		end
	end
end

local function performPets()
	local started = os.clock()
	-- One re-pose per pet model per frame: the newest active cast of that pet owns its pose (overlapping M1 beats
	-- and echo tails would otherwise re-pose the same body twice).
	local owner = {}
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
			end
		end
	end
	local any = false
	for model, cast in owner do
		local t = clockOf(cast)
		local deltas, extras = Perform.Pet(cast.slot, cast.beat, cast.info, t)
		if next(deltas) then
			any = true
			repose(model, deltas)
		end
		if cast.slot == "Q" then
			stepGhosts(cast, model, extras.blur or 0)
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

local AVATAR_JOINTS = {
	RightShoulder = "RightUpperArm",
	LeftShoulder = "LeftUpperArm",
	RightElbow = "RightLowerArm",
	LeftElbow = "LeftLowerArm",
	Waist = "UpperTorso",
	Neck = "Head",
}

local function avatarJoint(character, name)
	local part = character:FindFirstChild(AVATAR_JOINTS[name])
	local motor = part and part:FindFirstChild(name)
	return if motor and (motor:IsA("Motor6D") or (motor:IsA("AnimationConstraint") and motor.Attachment0)) then motor else nil
end

local function performAvatars()
	for _, cast in casts do
		if cast.casterKind == "avatar" then
			local owner = Players:GetPlayerByUserId(cast.userId)
			local character = owner and owner.Character
			if character then
				local t = clockOf(cast)
				local pose = if cast.ended then {} else Perform.Avatar(cast.slot, cast.beat, cast.info, t)
				cast.touchedJoints = cast.touchedJoints or {}
				for name in AVATAR_JOINTS do
					local motor = avatarJoint(character, name)
					if motor then
						local rot = pose[name]
						if rot then
							local rest = (if motor:IsA("AnimationConstraint") then motor.Attachment0.CFrame else motor.C0).Rotation
							motor.Transform = rest:Inverse() * rot * rest
							cast.touchedJoints[motor] = true
						elseif cast.touchedJoints[motor] then
							motor.Transform = CFrame.identity
							cast.touchedJoints[motor] = nil
						end
					end
				end
			end
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────

local M = {}

-- Splinters along a crack's points at the given fractions of its length.
local function splintersAlong(cast, points, total, t0, grow, fractions, height, holdUntil, sinkEnd, rnd)
	local walked = {}
	local acc = 0
	walked[1] = 0
	for i = 2, #points do
		acc += flat(points[i] - points[i - 1]).Magnitude
		walked[i] = acc
	end
	for _, f in fractions do
		local d = total * f
		for i = 2, #points do
			if walked[i] >= d then
				local u = (d - walked[i - 1]) / math.max(0.01, walked[i] - walked[i - 1])
				local p = points[i - 1]:Lerp(points[i], u)
				spike(cast, p, height * rnd:NextNumber(0.94, 1.08), t0 + grow * f, holdUntil, sinkEnd, rnd)
				break
			end
		end
	end
end

function M.M1(cast)
	local k, fp, pal = cast.k, cast.fp, cast.palette
	local c, r = k.contactAt, k.releaseAt
	local reduced = qualityOf(cast) == "Reduced"
	local rnd = rngFor(cast, 3)
	local beat = cast.beat or 1
	local hold, sinkEnd = c + 0.2, k.tailUntil
	-- The peck itself: a small hot flash under the beak (the Director adds the finisher's ring and dust).
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socketFloor(), size = if beat == 4 then 9 else 6, color = { emissive = pal.core, dark = pal.dark } })
	end)
	if beat == 1 then
		-- Left-turned fan: three cracks across the 120° opening, three splinters each.
		local origin, dir, radius = fp.origin, fp.direction, fp.radius
		at(cast, c - 0.03, function()
			for i, ang in { -40, 0, 40 } do
				if not (reduced and i == 2) then
					local d = (CFrame.Angles(0, rad(-ang), 0) * dir)
					local b = origin + d * radius * 0.86
					local pts, total = crack(cast, origin + d * 1.5, b, c - 0.03, 0.13, hold, sinkEnd - hold, { salt = i })
					splintersAlong(cast, pts, total, c - 0.03, 0.13, if reduced then { 0.55, 0.9 } else { 0.42, 0.68, 0.92 }, 9, hold, sinkEnd, rnd)
				end
			end
			burst(cast, "Impact", "FissureLine", { at = origin, direction = dir, size = radius, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	elseif beat == 2 then
		-- A crack runs out to the target point and a ring of splinters erupts around it.
		local centre, radius = fp.origin, fp.radius
		local from = cast.casterFloor
		at(cast, r, function()
			crack(cast, from + unitFlat(centre - from) * 1.5, centre, r, math.max(0.06, c - r), hold, sinkEnd - hold, { salt = 21 })
		end)
		at(cast, c - 0.01, function()
			local n = if reduced then 4 else 7
			for i = 1, n do
				local a = (i / n) * math.pi * 2 + rnd:NextNumber(-0.2, 0.2)
				local p = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * rnd:NextNumber(0.45, 0.7)
				spike(cast, p, 9 * rnd:NextNumber(0.92, 1.06), c + 0.01 * i, hold, sinkEnd, rnd)
			end
			local h = acquire(cast, "SpikeCluster", { material = Enum.Material.Neon, color = pal.core, outlineColor = pal.dark, size = Vector3.new(0.82439, 1, 0.61883) * 10, cframe = PARK })
			if h then
				local base = floorAt(cast, centre)
				element(cast, function(t)
					local up = outBack((t - c) / 0.07) * (1 - ramp(t, hold, sinkEnd))
					h:PivotTo(CFrame.new(base + UP * (10 * up - 10)))
					h:SetColor(pal.core:Lerp(pal.saturated, ramp(t, c, c + 0.12)))
					return t < sinkEnd
				end)
			end
			burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
		end)
	elseif beat == 3 then
		-- One long straight seam down the path, splinters alternating sides.
		local pts = fp.points or { fp.origin, fp.origin + fp.direction * 26 }
		local a, b = pts[1], pts[#pts]
		at(cast, c - 0.03, function()
			local points, total = crack(cast, a + unitFlat(b - a) * 1.5, b, c - 0.03, 0.14, hold, sinkEnd - hold, { salt = 31, jag = 1.2 })
			local side = right(unitFlat(b - a))
			local fractions = if reduced then { 0.35, 0.65, 0.92 } else { 0.25, 0.4, 0.55, 0.7, 0.84, 0.97 }
			for i, f in fractions do
				local p = a:Lerp(b, f) + side * (if i % 2 == 0 then 2.4 else -2.4)
				spike(cast, p, 9 * rnd:NextNumber(0.94, 1.08), c - 0.03 + 0.14 * f, hold, sinkEnd, rnd)
			end
			burst(cast, "Impact", "FissureLine", { at = a, direction = unitFlat(b - a), size = total, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
			local _ = points
		end)
	else
		-- Finisher: five cracks fan out and a fan of studded slabs lifts to stand 12+ tall, then drops.
		local origin, dir, radius = fp.origin, fp.direction, fp.radius
		at(cast, c - 0.04, function()
			local angles = if reduced then { -50, 0, 50 } else { -56, -28, 0, 28, 56 }
			for i, ang in angles do
				local d = CFrame.Angles(0, rad(-ang), 0) * dir
				crack(cast, origin + d * 1.5, origin + d * radius * 0.9, c - 0.04, 0.12, c + 0.3, 0.2, { salt = 40 + i })
			end
			local slabs = if reduced then 4 else 7
			for i = 1, slabs do
				local ang = -60 + 120 * (i - 1) / math.max(1, slabs - 1)
				local d = CFrame.Angles(0, rad(-ang), 0) * dir
				local hinge = origin + d * (radius * 0.42 + rnd:NextNumber(-1, 1))
				slab(cast, hinge, d, Vector3.new(5.5, 1.4, 13.5), 66 + rnd:NextNumber(-6, 8), c + 0.012 * i, 0.09, c + 0.26, k.tailUntil)
				if not reduced or i % 2 == 1 then
					burst(cast, "Impact", "RubbleSpray", { at = hinge, direction = d, size = 14, color = { emissive = pal.saturated } })
				end
			end
		end)
	end
end

-- E: three heaved ridges race down the lane (fastest last) and pile up at the end; the pile bursts (Tier 2 set piece).
local function ridgeTent(cast, w, ls, theta, color)
	-- Two slabs leaning on each other: a heaved A-frame across the lane, `ls` long at `theta` degrees.
	local a = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = color, size = Vector3.new(w, 1.8, ls), cframe = PARK, outline = false })
	local b = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = color, size = Vector3.new(w, 1.8, ls), cframe = PARK, outline = false })
	return a, b
end

local function placeTent(a, b, base, dir, ls, theta, lift)
	-- base: the crest's floor point; the slabs' hinges sit half a span either side along dir.
	local span = ls * math.cos(rad(theta))
	local front = base + dir * (span / 2) + UP * lift
	local back = base - dir * (span / 2) + UP * lift
	if a then
		a:PivotTo(CFrame.lookAt(front, front - dir) * CFrame.Angles(rad(theta), 0, 0) * CFrame.new(0, 0.9, -ls / 2))
	end
	if b then
		b:PivotTo(CFrame.lookAt(back, back + dir) * CFrame.Angles(rad(theta), 0, 0) * CFrame.new(0, 0.9, -ls / 2))
	end
end

function M.E(cast)
	local k, pal = cast.k, cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local fpParts = cast.fp.parts or {}
	local lanes = {}
	for i = 1, 3 do
		lanes[i] = fpParts[i]
	end
	local pileFp = fpParts[4]
	local strikes = Perform.Strikes("E", cast.beat, cast.info)
	-- Each peck of the roll pings the floor under the beak (every other peck at Reduced).
	for i, s in strikes do
		if not reduced or i % 2 == 0 then
			at(cast, s, function()
				burst(cast, "Impact", "ImpactFlash", { at = cast.socketFloor(), size = 4 + 0.35 * i, color = { emissive = pal.core } })
			end)
		end
	end
	local floorColor = select(2, floorAt(cast, cast.casterFloor)) or Color3.fromRGB(150, 140, 120)
	local across = if reduced then 3 else 5
	local pile = { slabs = {} }
	-- Release: radial speed lines burst out from the caster along the floor (white heads, coral tails).
	at(cast, k.releaseAt - 0.02, function()
		local n = if reduced then 4 else 10
		local origin = cast.casterFloor
		local aim = (lanes[1] and lanes[1].direction) or Vector3.zAxis
		aim = Vector3.new(aim.X, 0, aim.Z).Unit
		-- Law 10 (batch 1): the speed lines burst forward inside the first lane, spread across its width, instead of
		-- radially round the caster (the gate read 116% past the lane, behind the caster).
		local laneWidth = (lanes[1] and lanes[1].width) or 20
		local laneLength = (lanes[1] and lanes[1].length) or 60
		local side = right(aim)
		local lines = {}
		for i = 1, n do
			local x = ((i - 0.5) / n - 0.5) * (laneWidth - 4)
			local d = aim
			local h = acquire(cast, "StreakSheaf", { material = Enum.Material.Neon, color = if i % 2 == 0 then pal.core else pal.saturated, outline = false, size = Vector3.new(2.6, 1.6, 16), cframe = PARK })
			if h then
				table.insert(lines, { h = h, d = d, side = side * x })
			end
		end
		local t0 = k.releaseAt
		element(cast, function(t)
			local u = clamp((t - t0) / 0.32, 0, 1)
			for _, line in lines do
				local p = origin + line.side + line.d * math.min(10 + 34 * (1 - (1 - u) ^ 2), laneLength - 9) + UP * 1.2
				line.h:PivotTo(CFrame.lookAt(p, p + line.d))
				line.h:SetTransparency(u ^ 1.5)
			end
			if u >= 1 then
				for _, line in lines do
					line.h:PivotTo(PARK)
				end
			end
			return u < 1
		end)
	end)
	at(cast, k.contactAt + 0.08, function()
		if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
			return
		end
		local lamp = ownPart(cast, "block")
		if not lamp then
			return
		end
		lamp.Transparency = 1
		lamp.Size = Vector3.new(0.2, 0.2, 0.2)
		local light = lamp:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
		light.Color, light.Range, light.Shadows = pal.saturated, 52, false
		light.Parent = lamp
		local t0 = k.contactAt + 0.08
		local aim = (lanes[1] and lanes[1].direction) or Vector3.zAxis
		element(cast, function(t)
			local u = clamp((t - t0) / 0.45, 0, 1)
			lamp.CFrame = CFrame.new(cast.casterFloor + aim * (8 + 30 * u) + UP * 14)
			light.Brightness = 6 * (1 - u)
			light.Enabled = u < 1
			return u < 1
		end)
	end)
	for _, part in cast.parts do
		local index = cast.sourceIndex(part)
		local lane = lanes[index]
		if lane and part.sweep then
			local isEcho = part.echo == true
			local t0, dur = part.at, part.sweep.duration
			local origin, dir, length, width = lane.origin, lane.direction, lane.length, lane.width
			local side = right(dir)
			-- Batch 1: the gate measured the ridges at 22.4-24.9 against the E minimum of 24, so each ridge now heaves 26-28.
			local height = (if index == 3 then 28 else 26) * (if isEcho then 0.7 else 1)
			local theta = 64
			local ls = height / math.sin(rad(theta))
			at(cast, t0 - 0.05, function()
				-- The floor splits behind each ridge: one hot seam per ridge, offset across the lane; the centre one
				-- (first ridge) stays white-hot: the fracture from the caster to the breach.
				-- Law 10 (batch 1): the side seams sit 0.2 of the width off centre (was 0.28, which let their jag cross the
				-- lane edge by ~1 stud, p95 0.11).
				local seamX = (index - 2) * width * 0.2
				if index == 1 and not isEcho then
					crack(cast, origin + dir * 1.5, origin + dir * (length - (if pileFp then 10 else 0)), t0, dur, k.tailUntil - 0.3, 0.3, { salt = 69, jag = 1.4, segments = if reduced then 6 else 12, width = 0.9, white = true })
				end
				crack(cast, origin + side * seamX + dir * 2, origin + side * seamX + dir * (length - (if pileFp then 10 else 0)), t0, dur, k.tailUntil - 0.4, 0.4, { salt = 70 + index + (if isEcho then 9 else 0), jag = 2.2, segments = if reduced then 6 else 12 })
				local tents = {}
				if not isEcho then
					for j = 1, across do
						local a, b = ridgeTent(cast, width / across * 0.96, ls, theta, heroBrick(cast, floorColor))
						-- Coral emissive along the crest where the slabs meet, with a white-hot core where the ridge breaks.
						local glow, core = ownPart(cast, "block", "beam"), ownPart(cast, "block", "beam")
						for _, bar in { glow, core } do
							bar.Material = Enum.Material.Neon
						end
						if glow then
							glow.Color = pal.saturated
						end
						if core then
							core.Color = pal.core
						end
						table.insert(tents, { a = a, b = b, x = (j - (across + 1) / 2) * width / across, glow = glow, core = core, w = width / across * 0.96 })
					end
				end
				-- Fracture seams: vertical coral lines where neighbouring slabs split, hot at the top.
				local seams = {}
				if not isEcho then
					for j = 0, across do
						local bar = ownPart(cast, "block", "beam")
						if bar then
							bar.Material = Enum.Material.Neon
							bar.Color = if j % 2 == 0 then pal.core else pal.saturated
							-- Batch 1 law 10: the outermost seams sat on the lane edge (p95 0.11); inset them to the tents' 0.96 span.
							table.insert(seams, { part = bar, x = (j - across / 2) * width / across * 0.9 })
						end
						-- Diagonal fractures across the camera-facing slab (one per tent, alternating lean).
						if j < across and not reduced then
							local diag = ownPart(cast, "block", "beam")
							if diag then
								diag.Material = Enum.Material.Neon
								diag.Color = pal.saturated:Lerp(pal.core, 0.35)
								table.insert(seams, { part = diag, x = (j + 0.5 - across / 2) * width / across, lean = if j % 2 == 0 then 28 else -28 })
							end
						end
					end
				end
				-- The face the caster sees: a translucent coral energy wake leaning on the ridge's back slope.
				-- (Round 2: the translucent back wake washed the frame; dropped. The crest and the breach carry the light.)
				local backH = nil
				local frontH = acquire(cast, "WaveFront", {
					material = Enum.Material.Neon,
					color = if isEcho then pal.saturated:Lerp(pal.core, 0.3) else pal.saturated,
					outlineColor = pal.dark,
					transparency = if isEcho then 0.35 else 0,
					size = Vector3.new(width * 0.98, if isEcho then height * 0.8 else height * 0.62, 4.5),
					cframe = PARK,
				})
				local lastHeave = -1
				local stopAt = length - (if pileFp then 10 else 0)
				local endAt = t0 + dur
				element(cast, function(t)
					local u = clamp((t - t0) / dur, 0, 1)
					local s = math.min(stopAt, length * u)
					local rise = outBack((t - t0) / 0.12)
					local centre = origin + dir * s
					local base = floorAt(cast, centre)
					if t >= endAt then
						-- Arrived: slabs settle into the pile, stacked by ridge order.
						if not isEcho and not pile.taken then
							for _, tent in tents do
								table.insert(pile.slabs, { a = tent.a, b = tent.b, x = tent.x, level = index, base = base, ls = ls, theta = theta, dir = dir })
								for _, bar in { tent.glow, tent.core } do
									if bar then
										bar.CFrame = PARK
									end
								end
							end
							for _, seam in seams do
								seam.part.CFrame = PARK
							end
							if backH then
								backH:PivotTo(PARK)
							end
							tents = {}
						end
						if frontH then
							frontH:SetTransparency(ramp(t, endAt, endAt + 0.18))
							if t > endAt + 0.2 then
								frontH:PivotTo(PARK)
								frontH = nil
							end
						end
						return frontH ~= nil
					end
					local lsNow = ls * rise * (0.2 + 0.8 * ramp(s, 3, 18))
					local topY = lsNow * math.sin(rad(theta))
					local spanBack = lsNow * math.cos(rad(theta)) * 0.5
					-- Batch 1 law 10: never set the seams or the back wake behind the lane's start (at the first damaging frame the
					-- ridge has barely left the caster, and the 1.1-stud set-back put 11 seam bars behind it: p95 0.11).
					local seamBack = math.min(spanBack * 0.55 + 1.1, math.max(0, s - 0.6))
					for _, seam in seams do
						local mid = base + side * seam.x - dir * seamBack + UP * (topY * 0.5)
						seam.part.Size = Vector3.new(if seam.lean then 0.6 else 1.0, topY * (if seam.lean then 0.8 else 0.95), 0.7)
						seam.part.CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(rad(-(90 - theta) * 0.9), 0, rad(seam.lean or 0))
					end
					if backH then
						backH:SetSize(Vector3.new(width * 0.98, math.max(1, topY * 0.75), 5))
						local back = base - dir * math.min(spanBack + 1.5, math.max(0, s - 2.6))
						backH:PivotTo(CFrame.lookAt(back, back - dir))
					end
					for _, tent in tents do
						placeTent(tent.a, tent.b, base + side * tent.x, dir, lsNow, theta, 0)
						local top = base + side * tent.x + UP * (topY + 0.6)
						if tent.glow then
							tent.glow.Size = Vector3.new(tent.w * 1.04, 1.4, 2.6)
							tent.glow.CFrame = CFrame.lookAt(top, top + dir)
						end
						if tent.core then
							tent.core.Size = Vector3.new(tent.w * 1.06, 1.3, 1.9)
							tent.core.CFrame = CFrame.lookAt(top + UP * 0.6, top + UP * 0.6 + dir)
						end
					end
					if frontH then
						frontH:PivotTo(CFrame.lookAt(base + dir * (ls * 0.5), base + dir * (ls * 0.5 + 1)))
					end
					-- Species Niagara: an eruption rides the crest every 7 studs (every 12 at Reduced).
					local step = if reduced then 12 else 7
					local mark = math.floor(s / step)
					if mark > lastHeave then
						lastHeave = mark
						-- The breach: a white-hot flash where the ridge tears the surface, sparks and thin white arcs
						-- off the crest top. Coral (the heave curtain) stays the mid value.
						local crestTop = base + UP * (lsNow * math.sin(rad(theta)))
						burst(cast, "Impact", "ImpactFlash", { at = base + dir * (ls * 0.45) + UP * (lsNow * math.sin(rad(theta)) * 0.75), size = if isEcho then 18 else 32, brightness = 5, color = { emissive = pal.core } })
						burst(cast, "Energy", "SparkShower", { at = crestTop, size = if isEcho then 16 else 24, brightness = 4, color = { emissive = pal.core } })
						if not reduced and mark % 2 == 0 then
							burst(cast, "Energy", "BoltStrike", { at = crestTop + side * width * ((mark % 4) / 2 - 0.5) * 0.6, size = 14, brightness = 3, color = { emissive = pal.core } })
						end
						burst(cast, "Haildrum", "RidgeHeave", {
							at = base + dir * (ls * 0.25),
							size = if isEcho then 26 else 36,
							brightness = 2,
							-- The dark pass (dust and rubble) only on every other heave and in the floor's own colour,
							-- so it stays an accent and never the dominant mass.
							passes = if mark % 2 == 0 and not reduced then nil else { "emissive" },
							color = { emissive = pal.saturated, dark = floorColor },
						})
						if not reduced then
							for _, x in { -0.33, 0.33 } do
								burst(cast, "Haildrum", "RidgeHeave", { at = base + dir * (ls * 0.25) + side * width * x, size = if isEcho then 24 else 34, passes = { "emissive" }, brightness = 2, color = { emissive = pal.saturated } })
							end
						end
					end
					return true
				end)
			end)
		end
	end
	-- The pile and its burst (part 4; its echo replays a smaller burst).
	for _, part in cast.parts do
		local index = cast.sourceIndex(part)
		if index == 4 and pileFp then
			local centre = pileFp.origin
			local isEcho = part.echo == true
			if not isEcho then
				-- Before the burst the pile stacks: each ridge's slabs climb onto the previous one (peak ~28 studs).
				element(cast, function(t)
					if pile.taken then
						return false
					end
					for _, item in pile.slabs do
						local lift = (item.level - 1) * 3.2
						placeTent(item.a, item.b, item.base + right(item.dir) * item.x * 0.75, item.dir, item.ls, item.theta + 8, lift)
					end
					return t < part.at
				end)
			end
			at(cast, part.at - 0.01, function()
				pile.taken = true
				local rnd = rngFor(cast, 44)
				local base = floorAt(cast, centre)
				if not isEcho then
					local t0 = part.at
					for _, item in pile.slabs do
						for _, h in { item.a, item.b } do
							if h then
								local v = (flat(item.dir) * rnd:NextNumber(-6, 14) + right(item.dir) * rnd:NextNumber(-18, 18) + UP * rnd:NextNumber(34, 52))
								local spin = Vector3.new(rnd:NextNumber(-8, 8), rnd:NextNumber(-4, 4), rnd:NextNumber(-8, 8))
								local start = h:GetPivot()
								element(cast, function(t)
									local dt = math.max(0, t - t0)
									local pos = start.Position + v * dt + Vector3.new(0, -60 * dt * dt, 0)
									if pos.Y < base.Y - 3 or dt > 1.1 then
										h:PivotTo(PARK)
										return false
									end
									h:PivotTo(CFrame.new(pos) * start.Rotation * CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt))
									return true
								end)
							end
						end
					end
				end
				-- Round 2: no translucent dome here (it washed the frame); a white-hot flash and sparks mark the burst.
				burst(cast, "Impact", "ImpactFlash", { at = base + UP * 10, size = if isEcho then 18 else 30, brightness = 5, color = { emissive = pal.core } })
				burst(cast, "Energy", "SparkShower", { at = base + UP * 14, size = if isEcho then 20 else 32, brightness = 4, color = { emissive = pal.core } })
				burst(cast, "Impact", "BrickBurst", { at = base, size = if isEcho then 22 else 34, color = { emissive = pal.core, dark = floorColor } })
				if not isEcho then
					burst(cast, "Impact", "DustColumn", { at = base, size = 26, color = { emissive = pal.saturated, dark = floorColor:Lerp(pal.dark, 0.3) } })
				end
			end)
		end
	end
end

-- F: one deep peck; a ring appears; the echo returns and the ring drops into a pit (Pull); a rubble column spits
-- the enemies out (Launch).
function M.F(cast)
	local k, pal = cast.k, cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local fpParts = cast.fp.parts or {}
	local r = k.releaseAt
	at(cast, r - 0.01, function()
		burst(cast, "Impact", "ImpactFlash", { at = cast.socketFloor(), size = 9, color = { emissive = pal.core } })
		local target = fpParts[1] and fpParts[1].origin or cast.casterFloor
		crack(cast, cast.casterFloor + unitFlat(target - cast.casterFloor) * 1.5, target, r, math.max(0.05, k.contactAt - r), k.tailUntil - 0.4, 0.4, { salt = 51, segments = 5 })
	end)
	for _, part in cast.parts do
		local index = cast.sourceIndex(part)
		local fp = fpParts[index]
		if fp then
			local centre, radius = fp.origin, fp.radius
			local isEcho = part.echo == true
			local scale = if isEcho then 0.8 else 1
			local base, floorColor = floorAt(cast, centre)
			floorColor = floorColor or Color3.fromRGB(150, 140, 120)
			if index == 1 then
				-- The sounding: a coral ring snaps out to the footprint edge and holds; a crack web glows inside.
				at(cast, part.at - 0.02, function()
					local ring = acquire(cast, "ShockDisc", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(4, 1.2, 4), cframe = PARK })
					local web = acquire(cast, "CrackPlane", { material = Enum.Material.Neon, color = pal.saturated:Lerp(pal.core, 0.3), outlineColor = pal.dark, size = Vector3.new(1, 0.96902, 0.01508) * radius * 1.2 * scale, cframe = PARK })
					local t0 = part.at
					local endAt = (cast.partAt(2, isEcho) or (t0 + 0.4)) + 0.05
					element(cast, function(t)
						local u = outBack((t - t0) / 0.12)
						-- Batch 1 law 10: 0.95 so the ring's dark outline shell stays inside the disc (Reduced p95 0.11).
						local d = radius * 2 * scale * 0.95 * math.max(0.15, u)
						if ring then
							ring:SetSize(Vector3.new(d, 1.2, d))
							ring:PivotTo(CFrame.new(base + UP * 0.1))
						end
						if web then
							web:PivotTo(CFrame.new(base + UP * 0.12) * CFrame.Angles(rad(-90), 0, 0))
						end
						return t < endAt
					end)
					burst(cast, "Impact", "ShockRingGround", { at = base, size = radius * 2 * scale, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
				end)
			elseif index == 2 then
				-- The echo returns (a ripple running inward), then the ring drops into a pit: a dark hole, a sinking
				-- crater rim and an inward spiral while the Pull drags enemies in.
				at(cast, part.at - 0.18, function()
					local ripple = acquire(cast, "DiscRipple", { material = Enum.Material.Neon, color = pal.core, outlineColor = pal.dark, size = Vector3.new(radius * 2, 0.6, radius * 2), cframe = PARK })
					local t0 = part.at - 0.18
					element(cast, function(t)
						local u = clamp((t - t0) / 0.18, 0, 1)
						local d = radius * 2 * scale * (1 - 0.85 * u)
						if ripple then
							ripple:SetSize(Vector3.new(d, 0.6, d))
							ripple:PivotTo(CFrame.new(base + UP * 0.14))
							ripple:SetTransparency(u * 0.6)
						end
						return t < part.at
					end)
				end)
				at(cast, part.at - 0.01, function()
					local t0 = part.at
					local closeAt = if isEcho then t0 + 0.6 else (cast.partAt(3, false) or (t0 + 0.45)) + 0.25
					local hole = ownPart(cast, "disc")
					if hole then
						hole.Material = Enum.Material.SmoothPlastic
						hole.Color = pal.dark
					end
					local rim = acquire(cast, "CraterRim", { material = Enum.Material.SmoothPlastic, color = floorColor, size = Vector3.new(1, 0.22951, 0.96825) * radius * 1.7 * scale, cframe = PARK, outline = false })
					local swirl = acquire(cast, "SpiralDisc", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(0.98314, 0.04433, 1) * radius * 1.5 * scale, cframe = PARK })
					if swirl then
						swirl:Spin(-7)
					end
					element(cast, function(t)
						local open = outBack((t - t0) / 0.14) * (1 - ramp(t, closeAt, closeAt + 0.3))
						local d = radius * 1.45 * scale * math.max(0.05, open)
						if hole then
							hole.Size = Vector3.new(0.2, d, d)
							hole.CFrame = CFrame.new(base + UP * 0.22) * CFrame.Angles(0, 0, math.pi / 2)
							hole.Transparency = 1 - warnFactor(base)
						end
						if rim then
							rim:PivotTo(CFrame.new(base + UP * (-1.6 * open + 0.2)))
						end
						if swirl then
							swirl:PivotTo(CFrame.new(base + UP * 0.2))
							swirl:SetTransparency(1 - open)
						end
						return t < closeAt + 0.3
					end)
					burst(cast, "Impact", "CraterRim", { at = base, size = radius * 2 * scale, flat = true, color = { emissive = pal.saturated, dark = floorColor:Lerp(pal.dark, 0.4) } })
				end)
			elseif index == 3 then
				-- The pit spits: a rubble column 20 tall erupts from it and crumbles back.
				at(cast, part.at - 0.03, function()
					local t0 = part.at - 0.03
					local height = 20 * scale
					local column = acquire(cast, "HexColumns", { material = Enum.Material.SmoothPlastic, color = heroBrick(cast, floorColor), size = Vector3.new(0.79796, 1, 0.83481) * height * Vector3.new(0.62, 1, 0.62), cframe = PARK, outline = false })
					local core = (not reduced) and acquire(cast, "PillarColumn", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(0.48226, 1, 0.48226) * height * Vector3.new(0.75, 1.05, 0.75), cframe = PARK })
					if core then
						core:Spin(9)
					end
					local endAt = k.tailUntil
					element(cast, function(t)
						local up = outBack((t - t0) / 0.13)
						local down = ramp(t, t0 + 0.45, endAt)
						local y = height * (up * (1 - down) - 1)
						if column then
							column:PivotTo(CFrame.new(base + UP * y) * CFrame.Angles(0, (t - t0) * 0.6, 0))
						end
						if core then
							core:PivotTo(CFrame.new(base + UP * (y * 1.05)))
							core:SetTransparency(ramp(t, t0 + 0.25, t0 + 0.6))
						end
						return t < endAt
					end)
					burst(cast, "Impact", "DustColumn", { at = base, size = 24 * scale, color = { emissive = pal.saturated, dark = floorColor:Lerp(pal.dark, 0.35) } })
					burst(cast, "Impact", "BrickBurst", { at = base, size = 26 * scale, color = { emissive = pal.core, dark = floorColor } })
				end)
			end
		end
	end
end

-- R: two sets of ridges lift at right angles and drop; then a grid of standing blocks 16 tall (Stun).
function M.R(cast)
	local k, pal = cast.k, cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local fpParts = cast.fp.parts or {}
	local fp1 = fpParts[1]
	if not fp1 then
		return
	end
	local centre, radius, dir = fp1.origin, fp1.radius, fp1.direction
	local base, floorColor = floorAt(cast, centre)
	floorColor = floorColor or Color3.fromRGB(150, 140, 120)
	local spacing = if reduced then 11 else 8
	local lines = {}
	for x = -radius + spacing / 2, radius - spacing / 2 + 0.01, spacing do
		table.insert(lines, x)
	end
	local function ridgeSet(t0, axis, isEcho)
		local across = right(axis)
		local holdUntil = t0 + 0.2
		local downAt = t0 + 0.32
		for _, x in lines do
			local half = math.sqrt(math.max(0, radius * radius - x * x)) * 0.92
			if half > 3 then
				local mid = base + across * x
				crack(cast, mid - axis * half, mid + axis * half, t0 - 0.02, 0.08, k.tailUntil - 0.35, 0.35, { salt = math.floor(x * 10) + (if isEcho then 500 else 0), jag = 0.8 })
				if not isEcho then
					local h = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = heroBrick(cast, floorColor), size = Vector3.new(half * 2, 2.2, 7), cframe = PARK, outline = false })
					if h then
						local frame = CFrame.lookAt(mid, mid + across) * CFrame.Angles(rad(90), 0, 0)
						element(cast, function(t)
							local up = outBack((t - t0) / 0.08) * (1 - ramp(t, holdUntil, downAt))
							h:PivotTo(frame * CFrame.new(0, 0, 0) + UP * (7 * up - 7 + 3.5))
							return t < downAt
						end)
					end
				end
			end
		end
	end
	for _, part in cast.parts do
		local index = cast.sourceIndex(part)
		local isEcho = part.echo == true
		if index == 1 then
			at(cast, part.at - 0.03, function()
				ridgeSet(part.at, dir, isEcho)
				burst(cast, "Impact", "ImpactFlash", { at = base, size = 14, color = { emissive = pal.core } })
			end)
		elseif index == 2 then
			at(cast, part.at - 0.03, function()
				ridgeSet(part.at, right(dir), isEcho)
			end)
		elseif index == 3 then
			at(cast, part.at - 0.03, function()
				local t0 = part.at - 0.02
				local rnd = rngFor(cast, 61 + (if isEcho then 9 else 0))
				local endAt = k.tailUntil
				local height = 16 * (if isEcho then 0.7 else 1)
				local cells = {}
				local across = right(dir)
				-- Owner review: never stand a block between the follow camera and the caster. Skip cells behind the
				-- caster (seen from the camera) and inside a cone from the camera to the caster (3 studs wide at the
				-- caster, widening to 7 at the camera). The ridges, crack grid and ring still cover the whole disc.
				local camera = Workspace.CurrentCamera
				local camPos = camera and camera.CFrame.Position
				local casterPos = cast.casterFloor
				if cast.casterKind == "pet" and cast.model and cast.model.PrimaryPart then
					casterPos = cast.model.PrimaryPart.Position
				elseif cast.casterKind == "avatar" then
					local owner = Players:GetPlayerByUserId(cast.userId)
					local hrp = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
					casterPos = if hrp then hrp.Position else casterPos
				end
				local function hidesCaster(p)
					if not camPos then
						return false
					end
					local a2, b2 = flat(camPos), flat(casterPos)
					local view = b2 - a2
					local len = view.Magnitude
					if len < 1 then
						return false
					end
					local along = (flat(p) - a2):Dot(view / len)
					if along > len - 3.5 then
						return along < len + 6 and (flat(p) - b2).Magnitude < 6 -- beside or just past the caster
					end
					local closest = a2 + view / len * math.max(0, along)
					local widen = 3 + 4 * (1 - math.clamp(along / len, 0, 1))
					return (flat(p) - closest).Magnitude < widen
				end
				for _, x in lines do
					for _, z in lines do
						if x * x + z * z <= (radius - 2.5) ^ 2 then
							local p = base + across * x + dir * z
							if not hidesCaster(p) then
								table.insert(cells, { x = x, z = z, d = math.sqrt(x * x + z * z) })
							end
						end
					end
				end
				for _, cell in cells do
					local p = base + across * cell.x + dir * cell.z
					local delay = cell.d / radius * 0.12
					local h = acquire(cast, "Brick2x4", {
						material = Enum.Material.SmoothPlastic,
						color = if isEcho then pal.saturated else heroBrick(cast, floorColor),
						size = Vector3.new(3.8, 3.2, height),
						transparency = if isEcho then 0.45 else 0,
						cframe = PARK,
						outline = false,
					})
					local cap = (not isEcho) and ownPart(cast, "block", "pane")
					if cap then
						cap.Material = Enum.Material.Neon
						cap.Color = pal.saturated
						cap.Size = Vector3.new(4.0, 0.35, 3.4)
					end
					if h then
						local yaw = CFrame.lookAt(p, p + across) * CFrame.Angles(rad(-90), 0, 0)
						local wobble = rnd:NextNumber(-4, 4)
						element(cast, function(t)
							local up = outBack((t - t0 - delay) / 0.1)
							if t < t0 + delay then
								h:PivotTo(PARK)
								return true
							end
							local down = ramp(t, endAt - 0.45, endAt)
							local y = height * (up * (1 - down) - 1)
							h:PivotTo(yaw * CFrame.Angles(0, rad(wobble), 0) + UP * (y + height / 2))
							if cap then
								cap.CFrame = CFrame.new(p + UP * (y + height + 0.15)) * (yaw * CFrame.Angles(0, rad(wobble), 0)).Rotation * CFrame.Angles(rad(90), 0, 0)
								cap.Color = pal.core:Lerp(pal.saturated, ramp(t, t0 + delay, t0 + delay + 0.2))
							end
							return t < endAt
						end)
					end
				end
				local ripple = acquire(cast, "DiscRipple", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(4, 0.5, 4), cframe = PARK })
				if ripple then
					element(cast, function(t)
						local u = ramp(t, t0, t0 + 0.3)
						local d = radius * 2 * math.max(0.1, u)
						ripple:SetSize(Vector3.new(d, 0.5, d))
						ripple:PivotTo(CFrame.new(base + UP * 0.15))
						ripple:SetTransparency(ramp(t, t0 + 0.3, t0 + 0.7))
						return t < t0 + 0.7
					end)
				end
				burst(cast, "Impact", "ShockRingGround", { at = base, size = radius * 2, flat = true, color = { emissive = pal.saturated, dark = pal.dark } })
				burst(cast, "Impact", "BrickBurst", { at = base, size = 22, color = { emissive = pal.core, dark = floorColor } })
			end)
		end
	end
end

-- Q: the head blurs and the floor glows coral; three corrugations 30 tall roll down the lane with door-sized slabs
-- flipping end over end ahead of each; the last wave breaks like surf (Launch, K.O.).
function M.Q(cast)
	local k, pal = cast.k, cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local fpParts = cast.fp.parts or {}
	local floorColor = select(2, floorAt(cast, cast.casterFloor)) or Color3.fromRGB(150, 140, 120)
	-- Wind-up: the floor under the caster glows coral and pulses with the hammering.
	at(cast, k.windupAt, function()
		local glow = acquire(cast, "ShockDisc", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(4, 0.8, 4), cframe = PARK })
		local ripple = acquire(cast, "DiscRipple", { material = Enum.Material.Neon, color = pal.saturated, outlineColor = pal.dark, size = Vector3.new(6, 0.4, 6), cframe = PARK })
		local stop = (cast.partAt(4, false) or (k.releaseAt + 2.3)) + 0.2
		local strikes = Perform.Strikes("Q", cast.beat, cast.info)
		element(cast, function(t)
			local grow = ramp(t, k.windupAt, k.releaseAt)
			local pulse = 0
			for _, s in strikes do
				local d = t - s
				if d >= 0 and d < 0.08 then
					pulse = math.max(pulse, 1 - d / 0.08)
				end
			end
			local p = cast.casterFloor
			if cast.casterKind == "pet" and cast.model and cast.model.PrimaryPart then
				p = floorAt(cast, cast.model.PrimaryPart.Position)
			end
			local d = 6 + 14 * grow + 2 * pulse
			-- Law 10 (batch 1): the glow sits just ahead of the caster inside the first lane, not centred on it, so no
			-- part of it lies behind the caster where the Q lands nothing (the gate read 45% past the first lane).
			local laneDir = (fpParts[1] and fpParts[1].direction) or cast.fp.direction or Vector3.zAxis
			laneDir = Vector3.new(laneDir.X, 0, laneDir.Z).Unit
			local halfWidth = ((fpParts[1] and fpParts[1].width) or 34) * 0.5 - 1.5
			d = math.min(d, halfWidth * 2)
			p = p + laneDir * (d * 0.5 + 1)
			if glow then
				glow:SetSize(Vector3.new(d, 0.8, d))
				glow:PivotTo(CFrame.new(p + UP * 0.1))
				glow:SetColor(pal.saturated:Lerp(pal.core, pulse * 0.3))
				glow:SetTransparency(ramp(t, stop - 0.3, stop))
			end
			if ripple then
				local rd = d * (0.6 + 0.4 * ((t * 6) % 1))
				ripple:SetSize(Vector3.new(rd, 0.4, rd))
				ripple:PivotTo(CFrame.new(p + UP * 0.16))
				ripple:SetTransparency(math.max(0.2, ramp(t, stop - 0.3, stop)))
			end
			return t < stop
		end)
	end)
	local dominoes = if reduced then 3 else 6
	-- The rolling corrugations: the lane's floor is laid as rows of studded slabs at fixed places along it, and each
	-- wave passes under them as a travelling hump (30 tall), lifting and tilting every row in turn. The ground rolls;
	-- nothing races across it (E's ridges are A-frames that travel; Q's slabs stay put and swell).
	local sweeps = {}
	for _, part in cast.parts do
		if part.sweep and not part.echo and fpParts[cast.sourceIndex(part)] then
			table.insert(sweeps, part)
		end
	end
	local laneFp = fpParts[1]
	if laneFp and #sweeps > 0 then
		at(cast, sweeps[1].at - 0.05, function()
			local origin, dir, length, width = laneFp.origin, laneFp.direction, laneFp.length, laneFp.width
			local side = right(dir)
			local step = if reduced then 10 else 7
			local cols = if reduced then 2 else 3
			local H, half = 30, 11
			local navy = heroBrick(cast, floorColor)
			local rows = {}
			for s = 8, length - 4, step do
				for c = 1, cols do
					local x = (c - (cols + 1) / 2) * width / cols
					local base = floorAt(cast, origin + dir * s + side * x)
					local h = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = navy, size = Vector3.new(width / cols * 0.94, 2.2, step * 1.12), cframe = PARK, outline = false })
					if h then
						table.insert(rows, { h = h, s = s, base = base, frame = CFrame.lookAt(base, base + dir) })
					end
				end
			end
			local endAt = k.tailUntil - 0.2
			local function heightAt(s, tt)
				local best = 0
				for _, part in sweeps do
					local front = length * clamp((tt - part.at) / part.sweep.duration, 0, 1)
					local alive = ramp(tt, part.at, part.at + 0.15) * (1 - ramp(tt, part.at + part.sweep.duration, part.at + part.sweep.duration + 0.3))
					local u = (s - front) / half
					if math.abs(u) < 1 and alive > 0 then
						local c = math.cos(u * math.pi / 2)
						best = math.max(best, H * c * c * alive * (0.2 + 0.8 * ramp(s, 6, 26)))
					end
				end
				return best
			end
			element(cast, function(tt)
				for _, row in rows do
					local hh = heightAt(row.s, tt)
					if hh < 0.25 then
						row.h:PivotTo(PARK)
					else
						local slope = (heightAt(row.s + 1.5, tt) - heightAt(row.s - 1.5, tt)) / 3
						row.h:PivotTo(row.frame * CFrame.new(0, hh, 0) * CFrame.Angles(math.atan(slope), 0, 0))
						row.h:SetColor(navy:Lerp(pal.saturated, clamp(hh / H, 0, 1) ^ 2 * 0.85))
					end
				end
				return tt < endAt
			end)
		end)
	end
	for _, part in cast.parts do
		local index = cast.sourceIndex(part)
		local fp = fpParts[index]
		local isEcho = part.echo == true
		if fp and part.sweep then
			local t0, dur = part.at, part.sweep.duration
			local origin, dir, length, width = fp.origin, fp.direction, fp.length, fp.width
			local side = right(dir)
			local height = 30 * (if isEcho then 0.6 else 1)
			at(cast, t0 - 0.05, function()
				local doms = {}
				if not isEcho then
					for j = 1, dominoes do
						local h = acquire(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = pal.core:Lerp(floorColor, 0.35), size = Vector3.new(4.5, 1.1, 8.5), cframe = PARK, outline = false })
						if h then
							table.insert(doms, { h = h, x = (j - (dominoes + 1) / 2) * width / dominoes, lead = 1 + 2.5 * (j % 2), phase = j * 0.9 })
						end
					end
				end
				-- The energy under each rolling hump: a coral wave face with a white-hot crest line.
				local frontH = acquire(cast, "WaveFront", {
					material = Enum.Material.Neon,
					color = pal.saturated,
					outlineColor = pal.dark,
					transparency = if isEcho then 0.35 else 0,
					size = Vector3.new(width * 0.98, height * 0.8, 8),
					cframe = PARK,
				})
				local lastHeave = -1
				local endAt = t0 + dur
				element(cast, function(t)
					local u = clamp((t - t0) / dur, 0, 1)
					local s = length * u
					local rise = outBack((t - t0) / 0.18) * (1 - ramp(t, endAt - 0.05, endAt + 0.25))
					local base = floorAt(cast, origin + dir * s)
					local crestH = height * rise * (0.2 + 0.8 * ramp(s, 6, 26))
					-- Door-sized slabs ride the crest and flip end over end down the lane, like dominoes tipping forward.
					for _, dom in doms do
						local ds = s + dom.lead
						local phi = (ds / 5) + dom.phase
						local p = floorAt(cast, origin + dir * math.min(length, ds) + side * dom.x)
						if t > endAt + 0.25 then
							dom.h:PivotTo(PARK)
						else
							local lift = crestH * (0.9 + 0.1 * math.sin(phi * 1.3)) + 3
							dom.h:PivotTo(CFrame.lookAt(p, p + dir) * CFrame.new(0, lift, 0) * CFrame.Angles(-phi * 2.4, 0, 0))
						end
					end
					if frontH then
						frontH:SetSize(Vector3.new(width * 0.98, math.max(1, crestH * 0.85), 8))
						frontH:PivotTo(CFrame.lookAt(base + dir * 2, base + dir * 3))
						frontH:SetTransparency(math.max(if isEcho then 0.35 else 0, ramp(t, endAt, endAt + 0.25)))
					end
					local stepB = if reduced then 16 else 10
					local mark = math.floor(s / stepB)
					if mark > lastHeave and t < endAt then
						lastHeave = mark
						burst(cast, "Haildrum", "RidgeHeave", { at = base + side * ((mark % 3) - 1) * width * 0.28, size = if isEcho then 26 else 36, color = { emissive = pal.saturated, dark = floorColor:Lerp(pal.dark, 0.35) } })
						if not reduced and not isEcho and mark % 2 == 0 then
							burst(cast, "Impact", "RubbleSpray", { at = base, direction = dir, size = 22, color = { emissive = pal.saturated, dark = floorColor } })
						end
					end
					return t < endAt + 0.3
				end)
			end)
		elseif fp and index == 4 then
			-- The surf: the last wave rears into a 52-stud curl past the top of the frame and crashes toward the caster on the disc (+ species SurfBreak).
			local centre = fp.origin
			local dir = fp.direction or cast.fp.direction
			local base = floorAt(cast, centre)
			local tBreak = part.at
			-- Round 4 (scale law): the curl stands 52 studs tall, rising past the top of the default camera's frame, then
			-- pitches forward and down toward the caster so its white-hot lip crashes into view exactly on the server disc
			-- (kit: D-M at forward 62) at the surf's first damaging frame (tBreak). Geometry: the lip sits at local
			-- (0, 0.93H, -0.22H); pitched 70 deg it lands ~0.88H in front of the curl's back, about 5 studs off the floor.
			local CRASH_PITCH = 70
			local height = 52 * (if isEcho then 0.6 else 1)
			local reach = height * 0.877
			at(cast, tBreak - 0.95, function()
				local width = math.min((fpParts[1] and fpParts[1].width or 34) * 1.42, (fp.radius or 22) * 2.2)
				local curl = acquire(cast, "WaveCurl", { material = Enum.Material.Neon, color = pal.saturated:Lerp(pal.core, 0.15), outlineColor = pal.dark, size = Vector3.new(width, height, height * 0.95), cframe = PARK, transparency = if isEcho then 0.35 else 0 })
				-- The white-hot lip along the curl's crest.
				local lip = (not isEcho) and ownPart(cast, "block", "beam")
				if lip then
					lip.Material = Enum.Material.Neon
					lip.Color = pal.core
				end
				local shell = (not reduced) and acquire(cast, "WaveCurl", { material = Enum.Material.Glass, color = pal.core, outlineColor = pal.dark, size = Vector3.new(width * 1.04, height * 1.06, height), cframe = PARK, transparency = 0.45 })
				local t0 = tBreak - 0.95
				local endAt = k.tailUntil
				local back = base + dir * reach
				element(cast, function(t)
					local rise = outBack((t - t0) / 0.42)
					-- Accelerating fall: the crest tips slowly, then slams (eased in), landing on tBreak.
					local fall = clamp((t - (tBreak - 0.5)) / 0.5, 0, 1) ^ 1.7
					local sink = ramp(t, tBreak + 0.35, endAt)
					local frame = CFrame.lookAt(back, back - dir) * CFrame.new(0, -height * 0.6 * sink, 0) * CFrame.Angles(rad(-CRASH_PITCH * fall), 0, 0)
					if lip then
						local hNow = height * math.max(0.05, rise)
						lip.Size = Vector3.new(width * 0.96, 2.6, 3.6)
						lip.CFrame = frame * CFrame.new(0, hNow * 0.93, -hNow * 0.22)
						lip.Transparency = ramp(t, tBreak + 0.3, tBreak + 0.65)
					end
					if curl then
						curl:SetSize(Vector3.new(width, height * math.max(0.05, rise), height * 0.95))
						curl:PivotTo(frame)
						curl:SetColor(pal.saturated:Lerp(pal.core, 0.15 + 0.45 * ramp(t, tBreak - 0.2, tBreak) * (1 - ramp(t, tBreak, tBreak + 0.25))))
					end
					if shell then
						shell:SetSize(Vector3.new(width * 1.04, height * 1.06 * math.max(0.05, rise), height))
						shell:PivotTo(frame * CFrame.new(0, 0, 1.5))
						shell:SetTransparency(0.45 + 0.55 * sink)
					end
					return t < endAt
				end)
			end)
			at(cast, tBreak - 0.02, function()
				local size = height / SURF_CREST_PER_SIZE * 0.8
				burst(cast, "Haildrum", "SurfBreak", { at = base + dir * 8, direction = -dir, size = size, color = { emissive = pal.saturated, dark = floorColor:Lerp(pal.dark, 0.35) } })
				burst(cast, "Impact", "ShockDome", { at = base, size = if isEcho then 26 else 40, color = { emissive = pal.core, dark = pal.dark } })
				-- White brick foam, white sparks and a contact flash with light: the break is the brightest moment of the cast.
				burst(cast, "Impact", "BrickBurst", { at = base, size = if isEcho then 30 else 52, color = { emissive = pal.core, dark = pal.core:Lerp(floorColor, 0.2) } })
				-- The crash lands on the disc centre: flash, foam and sparks where the lip hits.
				burst(cast, "Impact", "ImpactFlash", { at = base + UP * 6, size = if isEcho then 30 else 48, brightness = 5, color = { emissive = pal.core } })
				burst(cast, "Energy", "SparkShower", { at = base + UP * 8, size = if isEcho then 26 else 44, brightness = 4, color = { emissive = pal.core } })
				if not reduced then
					burst(cast, "Impact", "DustSkirt", { at = base, size = 40, color = { emissive = pal.saturated, dark = floorColor } })
				end
				local lamp = if cast.casterKind == "avatar" and localPlayer and cast.userId == localPlayer.UserId
					then ownPart(cast, "block")
					else nil
				if lamp then
					lamp.Transparency, lamp.Size = 1, Vector3.new(0.2, 0.2, 0.2)
					lamp.CFrame = CFrame.new(base + UP * 10)
					local light = lamp:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
					light.Color, light.Range, light.Shadows, light.Brightness, light.Enabled = pal.core, 60, false, 7, true
					light.Parent = lamp
					local t0 = tBreak
					element(cast, function(tt)
						local u = clamp((tt - t0) / 0.5, 0, 1)
						light.Brightness = 7 * (1 - u)
						light.Enabled = u < 1
						return u < 1
					end)
				end
			end)
		end
	end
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
	freeOwn(cast)
	stats.active -= 1
	-- Avatar joints are reset by the next performAvatars pass (pose empty while ended), then the cast is dropped.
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
		palette = {
			core = typeof(k.palette and k.palette.core) == "Color3" and k.palette.core or Color3.fromRGB(255, 243, 230),
			saturated = typeof(k.palette and k.palette.saturated) == "Color3" and k.palette.saturated or Color3.fromRGB(239, 109, 100),
			dark = typeof(k.palette and k.palette.dark) == "Color3" and k.palette.dark or Color3.fromRGB(27, 41, 70),
			accent = typeof(k.palette and k.palette.accent) == "Color3" and k.palette.accent or Color3.fromRGB(184, 225, 235),
		},
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	-- Non-echo part count: echo copies carry index = count + ordinal of their source.
	local primaries = 0
	for _, part in partsInfo do
		if not part.echo then
			primaries += 1
		end
	end
	cast.sourceIndex = function(part)
		return if part.echo then part.index - primaries else part.index
	end
	cast.partAt = function(index, echo)
		for _, part in partsInfo do
			if cast.sourceIndex(part) == index and (part.echo == true) == (echo == true) then
				return part.at
			end
		end
		return nil
	end
	cast.socketFloor = function()
		local socket
		if cast.casterKind == "pet" then
			local model = cast.model or companion(cast.userId, cast.speciesId)
			cast.model = model
			local att = model and model:FindFirstChild("CastOrigin", true)
			socket = att and ((att:IsA("Attachment") and att.WorldPosition) or (att:IsA("Bone") and att.TransformedWorldCFrame.Position))
		else
			local owner = Players:GetPlayerByUserId(cast.userId)
			local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
			socket = hand and hand.Position
		end
		socket = socket or cast.casterFloor
		return floorAt(cast, Vector3.new(socket.X, cast.floorY, socket.Z))
	end
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S13] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function step()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[S13] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S13] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11Pass(cast)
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

local MESHES = { "SpikeSingle", "SpikeCluster", "BrickStudSlab", "Brick2x4", "WaveFront", "WaveCurl", "ShockDisc", "DiscRipple", "CrackPlane", "CraterRim", "SpiralDisc", "HexColumns", "PillarColumn" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose. The avatar's body belongs to
	-- the universal avatar cast clip (coordinator decision, 29 Nov): S13 writes no avatar joints; its hand-side
	-- effects read the avatar's RightHand.
	RunService:BindToRenderStep("HaildrumCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
	end)
	-- Load the kit's meshes and flipbooks once the overhaul is on, so the first cast has them.
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ "Haildrum", "RidgeHeave" }, { "Haildrum", "SurfBreak" }, { "Impact", "ImpactFlash" }, { "Impact", "FissureLine" },
			{ "Impact", "ShockRingGround" }, { "Impact", "RubbleSpray" }, { "Impact", "BrickBurst" }, { "Impact", "ShockDome" },
			{ "Impact", "DustColumn" }, { "Impact", "CraterRim" }, { "Impact", "DustSkirt" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {} }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q })
	end
	return out
end

-- Studio: command-bar and MCP code runs in a separate VM. The game's own copy publishes a BindableFunction on the
-- local player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("HaildrumStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "HaildrumStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the Q stance, all eight groups), averaged over `n` calls on a live S13 pet.
				local model = companion(localPlayer.UserId, "S13")
				if not model then
					return { error = "no S13 companion" }
				end
				local info = { windupAt = 0, releaseAt = 1, contactAt = 1.1, tailUntil = 4.8, parts = { { at = 1.1 }, { at = 1.55 }, { at = 2.0 }, { at = 3.35 } } }
				local n = (args and args.n) or 200
				local deltas = Perform.Pet("Q", nil, info, 1.6)
				local started = os.clock()
				for _ = 1, n do
					repose(model, deltas)
				end
				local each = (os.clock() - started) / n * 1e6
				return { microsPerPet = each, fivePets = each * 5, groups = (function()
					local c = 0
					for _ in deltas do
						c += 1
					end
					return c
				end)() }
			elseif command == "avatarProbe" then
				local out = {}
				for id, cast in casts do
					local owner = Players:GetPlayerByUserId(cast.userId)
					local character = owner and owner.Character
					local tt = clockOf(cast)
					local pose = Perform.Avatar(cast.slot, cast.beat, cast.info, tt)
					local keys = {}
					for k in pose do
						table.insert(keys, k)
					end
					table.insert(out, { id = id, kind = cast.casterKind, userId = cast.userId, hasChar = character ~= nil,
						sinceWindup = tt - cast.info.windupAt, keys = keys, ended = cast.ended,
						motor = character and avatarJoint(character, "RightShoulder") ~= nil })
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
