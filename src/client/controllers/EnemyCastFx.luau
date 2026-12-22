-- Cosmetic enemy cast effects and audio around the server's authoritative ground warnings.
-- Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md · moves: phases/11.
--
-- The server owns the warning parts (tag EchowingCombatWarning under Workspace.EnemyWarnings) and
-- every hit. This module never draws, moves or hides them. It adds:
--   * a posed wind-up tell at the caster's CastSocket while EnemyCastMove/EnemyCastLockAt are set;
--   * per damaging beat (EnemyFX "Impact"), that move's `fx` family release along the locked
--     footprint, for the footprints whose beat matches the event (misses play too);
--   * a positioned warning, timed servo and per-zone release from the managed sound bank.
-- "Canceled" clears the cast's tells and any pending anticipation immediately and blocks later
-- releases for that (enemyId, seq). Events whose generation differs from the model's are ignored.
--
-- Layer rules: effects sit just above the floor, stay translucent and inside the footprint (inset
-- from its border), so the feet and the escape edge stay readable. Rings effect the band only.
-- Reduced effects keep the posed source, leading volume, first wake and both Niagara layers.
local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Enemies = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Enemies")
local Roster = require(Enemies:WaitForChild("Roster"))
local Shapes = require(Enemies:WaitForChild("Shapes"))

local Sound = require(script.Parent.Parent.feedback.Sound)

local EnemyCastFx = {}

-- Niagara sheets per Roster `fx` family (tools/niagara/bake_enemy_casts.py → pack_enemy_sheets.py).
-- Each row: ground = top-down release print (4x4, 16 cells over the family duration), crest =
-- upright billboard (cells 0-7 anticipation at CastSocket across the wind-up, cells 8-15 release
-- crest), optional ground variants (ring band ratios). Values are rbxassetid:// ids once uploaded.
local Motion = require(script.Parent:WaitForChild("EnemyCastMotion"))
local Raid = require(script.Parent:WaitForChild("RaidEffects"))
local X = { performance = require(script.Parent:WaitForChild("GuardianPerformance")) }
EnemyCastFx.Textures = require(script.Parent:WaitForChild("EnemyCastFxSheets"))
EnemyCastFx.Textures.guardianIris = {
	crest = "rbxassetid://109196270193598",
	files = { crest = "guardianIris/GuardianIrisCrest.png" },
}
-- Zones 8–10 authored families (tools/niagara/install_enemy_late.py); the zone 1–7 table stays untouched.
do
	local late = script.Parent:WaitForChild("EnemyCastLateSheets", 5)
	if late then
		for name, row in require(late) :: any do
			EnemyCastFx.Textures[name] = row
		end
	end
end

local UP = Vector3.yAxis
local TAU = math.pi * 2
local LIFT = 0.12 -- floor clearance above the warning plates (plates top out near +0.06)
local INSET = 0.55 -- keep every layer this far inside the footprint border
local PARK = CFrame.new(0, -5000, 0)

local MAX_FX = 24 -- concurrent release/anticipation instances
local PARTICLE_CAP = 220 -- live burst particles across all casts
local LIMITS = {
	Beam = 320, Block = 220, Ball = 72, Cylinder = 64, Wedge = 24, Shard = 40, Spike = 36,
	Host = 28, Print = 64, Crest = 64,
}
-- Contact burst (Niagara NS_<Family>Impact: flash, shock ring, separated ridges, decay motes).
local IMPACT_TIME = { guardian = 0.95, field = 0.6 } -- visual tail only; damage stays on server beats
local IMPACT_LIFT = 0.36 -- burst centre height as a fraction of its board size

-- Flipbook playback of the Niagara sheets.
local CELL = 256 -- sheet cell in pixels (1024 px sheet, 4x4)
local PRINT_LIFT = 0.1 -- print plane height above the floor (warning plates top out near +0.06)
local PRINT_PPS = 16 -- fixed SurfaceGui pixel density
local PRINT_CUTOFF = 240 -- print MaxDistance (studs)
local CREST_CUTOFF = 200 -- crest MaxDistance (studs)
-- A Top-face SurfaceGui lays its top edge toward the part's +Z, so the print part looks along
-- -aim to put the sheet's far end (top) down the lane. Flip to 1 if Studio shows it reversed.
local PRINT_FORWARD = -1
local LOCAL_SHEETS = "rbxasset://textures/SuperheroPetEnemyVFX/"

local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_FIRE = "rbxasset://textures/particles/fire_main.dds"
local TEX_EMBER = "rbxasset://textures/particles/fire_sparks_main.dds"

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local WHITE = rgb(255, 253, 246)
local CREAM = rgb(245, 236, 214)
local TAN = rgb(196, 165, 118)
local DUST = rgb(168, 146, 114)
local SAND = rgb(222, 192, 134)
local SAND_DARK = rgb(150, 118, 76)
local PALE = rgb(226, 229, 238)
local TEAL = rgb(96, 222, 178)
local GREEN = rgb(126, 236, 120)
local TOXIC = rgb(150, 232, 86)
local TOXIC_DIM = rgb(92, 128, 70)
local VAPOR = rgb(176, 196, 156)
local CANISTER = rgb(112, 124, 104)
local ICE = rgb(226, 248, 255)
local FROST = rgb(150, 212, 255)
local EMBER = rgb(255, 140, 58)
local EMBER_DULL = rgb(214, 108, 60)
local FLAME = rgb(255, 104, 38)
local FLAME_LIGHT = rgb(255, 204, 120)
local ORANGE = rgb(255, 152, 72)
local SLAG = rgb(255, 118, 46)
local ASH = rgb(70, 62, 58)
local CYAN = rgb(120, 232, 255)
local VOLT = rgb(255, 242, 150)
local LIGHT = rgb(222, 246, 255)
local VIOLET = rgb(192, 152, 255)
local VIOLET_LIGHT = rgb(232, 216, 255)
local GOLD = rgb(255, 214, 118)
local AMBER = rgb(255, 178, 66)
local BRASS = rgb(230, 188, 98)
local SIGNAL = rgb(255, 226, 120)
local WARM = rgb(255, 244, 214)
local PALE_BLUE = rgb(190, 220, 255)
local DARK = rgb(42, 38, 50)
local STEEL = rgb(204, 208, 218)
local MARK = rgb(236, 236, 255)
local REDGOLD = rgb(255, 124, 84)

local started = false
local folder, anchor
local frameId = 0
local registry = {} -- key -> pooled drawable touched this frame
local free = { Beam = {}, Block = {}, Ball = {}, Cylinder = {}, Wedge = {}, Shard = {}, Spike = {}, Host = {}, Print = {}, Crest = {} }
local counts = { Beam = 0, Block = 0, Ball = 0, Cylinder = 0, Wedge = 0, Shard = 0, Spike = 0, Host = 0, Print = 0, Crest = 0 }
-- EditableMesh shapes for the authored zone 8–10 families (star shard, spike). Built once in preload;
-- their pre-made MeshParts are the pool's stock. Until they exist, painters fall back to blocks/wedges.
local meshStock = { Shard = {}, Spike = {} }
local meshReady = { Shard = false, Spike = false }
local busyHosts = {} -- emitter hosts waiting for their particles to die
local busySounds = {}
local particles = {} -- { n, expires }
local transparencyCache = {}
local colorCache = {}

local models = {} -- enemyId -> model
local modelInfo = {} -- model -> { socket, ground, hrp, connections }
local casts = {} -- "enemyId#seq" -> cast
local snapshots = {} -- "enemyId#seq" -> { version, byIndex = { [index] = snap }, created }
local canceled = {} -- "enemyId#seq" -> os.clock()
local fxList = {}
local fxSerial = 0
local warned = {}
local lastSweep = 0
local previewSerial = 0
local function castKey(enemyId, seq)
	return tostring(enemyId) .. "#" .. tostring(seq)
end

local frozenAt = nil -- Studio only (EnemyCastFx.Freeze): hold the effect clock at one server time
local pinnedFor = nil
local hidWarnings = false

-- Studio review: copy the warning parts present now (untagged) so a held wind-up frame keeps them.
local function pinWarnings(at)
	pinnedFor = at
	local pinned = workspace:FindFirstChild("EnemyFxPinnedWarnings")
	if pinned then
		pinned:Destroy()
	end
	if not at then
		return 0
	end
	pinned = Instance.new("Folder")
	pinned.Name = "EnemyFxPinnedWarnings"
	for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
		-- Only warnings that were live at the held time: their cast locked before it, their beat after it.
		local ends = part:GetAttribute("WarningEndsAt")
		local cast = casts[castKey(part:GetAttribute("WarningEnemyId"), part:GetAttribute("WarningCastSeq"))]
		local live = type(ends) == "number" and ends > at and (cast == nil or cast.lockAt == nil or cast.lockAt <= at)
		if live and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local copy = part:Clone()
			for _, item in copy:GetDescendants() do
				for _, tag in CollectionService:GetTags(item) do
					CollectionService:RemoveTag(item, tag)
				end
			end
			for _, tag in CollectionService:GetTags(copy) do
				CollectionService:RemoveTag(copy, tag)
			end
			copy.Parent = pinned
		end
	end
	pinned.Parent = workspace
	return #pinned:GetChildren()
end


local function horizontal(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t)
end

local function easeIn(t)
	t = math.clamp(t, 0, 1)
	return t * t
end

-- 0 → 1 over [0, rise], hold until `hold`, back to 0 at `fall`.
local function env(age, rise, hold, fall)
	if age < 0 or age >= fall then
		return 0
	elseif age < rise then
		return age / rise
	elseif age < hold then
		return 1
	end
	return 1 - (age - hold) / (fall - hold)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- ── Quality ─────────────────────────────────────────────────────────────────────────────────────

local Settings = require(script.Parent.Parent.feedback.Settings)
X.signal = require(script.Parent.MarshalSignal)
X.Solar = require(script.Parent:WaitForChild("RegentSun"))
X.Rime = require(script.Parent:WaitForChild("RimeEffects"))
X.Forge = require(script.Parent:WaitForChild("ForgeFX"))
X.Vapor = require(script.Parent:WaitForChild("PurgeVapor"))
X.Gild = require(script.Parent:WaitForChild("ConductorStorm"))
X.span = require(script.Parent:WaitForChild("SpanEffects"))
X.Seer = require(script.Parent:WaitForChild("SeerSky"))
X.seal = require(script.Parent:WaitForChild("SealEffects"))
-- Resolve the original module once per move. The handlers retain their native
-- bridge, contact and finish signatures, including the alternate beat clocks.
X.byMove = {}
for key in Roster.Moves do
	for _, handler in { X.Solar, X.Rime, X.Forge, X.Vapor, X.Gild, X.span, X.Seer, X.seal } do
		if handler.owns(key) then
			assert(not X.byMove[key], key)
			X.byMove[key] = handler
		end
	end
end
local function lowMode()
	local player = Players.LocalPlayer
	if not player then
		return false
	end
	return Settings.Quality() == 1
end

local function cameraPosition()
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

-- 3 full, 2 medium, 1 reduced with the essential motion retained.
local function qualityAt(position)
	if lowMode() then
		return 1
	end
	local distance = (cameraPosition() - position).Magnitude
	local medium = Players.LocalPlayer and Players.LocalPlayer:GetAttribute("EffectsQuality") == "Medium"
	if distance > 190 then
		return 1
	elseif distance > 95 or medium then
		return 2
	end
	return 3
end

-- ── Pools ───────────────────────────────────────────────────────────────────────────────────────

local function makePart(name, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Locked = true
	part.Transparency = 1
	part.Material = Enum.Material.Neon
	if shape then
		part.Shape = shape
	end
	part.CFrame = PARK
	return part
end

local function root()
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "EnemyCastFxLive"
		anchor = makePart("Attachments")
		anchor.CFrame = CFrame.identity
		anchor.Parent = folder
		folder.Parent = workspace
		-- A destroyed folder invalidates every pooled instance.
		for kind in free do
			table.clear(free[kind])
			counts[kind] = 0
		end
		table.clear(registry)
		table.clear(busyHosts)
		for cast, voice in busySounds do
			voice.Stop()
			cast.windupSound = nil
		end
		table.clear(busySounds)
		for kind in meshStock do
			table.clear(meshStock[kind])
			meshReady[kind] = false
		end
	end
	return folder
end

local function create(kind)
	if counts[kind] >= LIMITS[kind] then
		return nil
	end
	root()
	counts[kind] += 1
	local entry = { kind = kind }
	if kind == "Beam" then
		local a = Instance.new("Attachment")
		local b = Instance.new("Attachment")
		a.Parent, b.Parent = anchor, anchor
		local beam = Instance.new("Beam")
		beam.Name = "EnemyCastRibbon"
		beam.Attachment0, beam.Attachment1 = a, b
		beam.Enabled = false
		beam.LightInfluence = 0
		beam.FaceCamera = false
		beam.Segments = 6
		beam.Parent = anchor
		entry.a, entry.b, entry.beam = a, b, beam
	elseif kind == "Host" then
		local part = makePart("EnemyCastEmitter")
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Rate = 0
		emitter.Parent = part
		part.Parent = folder
		entry.part, entry.emitter = part, emitter
	elseif kind == "Print" or kind == "Crest" then
		-- World-space flipbook (AGENTS "All world-space UI"): the print is a fixed-density
		-- SurfaceGui on a footprint-sized plane, the crest a stud-sized BillboardGui with zero
		-- pixel offsets. Both have a finite MaxDistance and never grow with distance.
		local part = makePart(if kind == "Print" then "EnemyCastPrint" else "EnemyCastCrest")
		local gui
		if kind == "Print" then
			part.Size = Vector3.new(1, 0.02, 1)
			gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Top
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = PRINT_PPS
			gui.MaxDistance = PRINT_CUTOFF
		else
			gui = Instance.new("BillboardGui")
			gui.Size = UDim2.fromScale(2, 2)
			gui.MaxDistance = CREST_CUTOFF
		end
		gui.LightInfluence = 0
		gui.Brightness = 1.6
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = true
		gui.Enabled = false
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Size = UDim2.fromScale(1, 1)
		label.ImageRectSize = Vector2.new(CELL, CELL)
		label.Parent = gui
		gui.Parent = part
		part.Parent = folder
		entry.part, entry.gui, entry.label = part, gui, label
	elseif kind == "Wedge" then
		local part = Instance.new("WedgePart")
		part.Name = "EnemyCastWedge"
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Locked = true
		part.Transparency = 1
		part.CFrame = PARK
		part.Parent = folder
		entry.part = part
	elseif meshStock[kind] then
		local part = table.remove(meshStock[kind])
		if not part or not part.Parent then
			counts[kind] -= 1
			return nil
		end
		entry.part = part
	else
		local shape = if kind == "Ball"
			then Enum.PartType.Ball
			elseif kind == "Cylinder" then Enum.PartType.Cylinder
			else Enum.PartType.Block
		local part = makePart("EnemyCast" .. kind, shape)
		part.Parent = folder
		entry.part = part
	end
	return entry
end

local function acquire(kind)
	root()
	return table.remove(free[kind]) or create(kind)
end

local function release(entry)
	if entry.beam then
		entry.beam.Enabled = false
	elseif entry.gui then
		entry.gui.Enabled = false
		entry.part.CFrame = PARK
	elseif entry.part then
		entry.part.Transparency = 1
		entry.part.CFrame = PARK
	end
	table.insert(free[entry.kind], entry)
end

-- Immediate-mode use: an entry stays bound to `key` while it is touched every frame.
local function take(key, kind)
	local entry = registry[key]
	if entry and entry.kind ~= kind then
		release(entry)
		entry = nil
	end
	if not entry then
		entry = acquire(kind)
		if not entry then
			return nil
		end
		registry[key] = entry
	end
	entry.frame = frameId
	return entry
end

local function finishFrame()
	for key, entry in registry do
		if entry.frame ~= frameId then
			release(entry)
			registry[key] = nil
		end
	end
end

local function transparencyOf(opacity)
	local step = math.clamp(math.floor(opacity * 40 + 0.5), 0, 40)
	local value = transparencyCache[step]
	if not value then
		value = NumberSequence.new(1 - step / 40)
		transparencyCache[step] = value
	end
	return value, step
end

-- Keyed by a 5-bit-per-channel quantization so lerped colours cannot grow the cache.
local function colorOf(color)
	local r = math.floor(color.R * 31 + 0.5)
	local g = math.floor(color.G * 31 + 0.5)
	local b = math.floor(color.B * 31 + 0.5)
	local key = r * 1024 + g * 32 + b
	local value = colorCache[key]
	if not value then
		value = ColorSequence.new(Color3.new(r / 31, g / 31, b / 31))
		colorCache[key] = value
	end
	return value
end

-- ── Drawing primitives ──────────────────────────────────────────────────────────────────────────

local function frameAt(position, tangent, normal)
	local x = tangent.Unit
	local y = normal - x * normal:Dot(x)
	if y.Magnitude < 1e-3 then
		y = x:Cross(if math.abs(x.Y) > 0.9 then Vector3.xAxis else UP)
	end
	return CFrame.fromMatrix(position, x, y.Unit)
end

-- A beam from p to q. `normal` is the ribbon's face normal (UP lies flat on the floor).
local function ribbon(key, p, q, t0, t1, normal, c0, c1, w0, w1, color, opacity, billboard)
	if opacity < 0.015 or (q - p).Magnitude < 0.02 then
		return
	end
	local entry = take(key, "Beam")
	if not entry then
		return
	end
	entry.a.CFrame = frameAt(p, t0, normal)
	entry.b.CFrame = frameAt(q, t1, normal)
	local beam = entry.beam
	beam.CurveSize0, beam.CurveSize1 = c0, c1
	beam.Width0, beam.Width1 = math.max(0.02, w0), math.max(0.02, w1)
	local sequence, step = transparencyOf(math.clamp(opacity, 0, 1))
	if entry.step ~= step then
		beam.Transparency = sequence
		entry.step = step
	end
	if entry.color ~= color then
		beam.Color = colorOf(color)
		entry.color = color
	end
	local face = billboard == true
	if entry.billboard ~= face then
		beam.FaceCamera = face
		entry.billboard = face
	end
	if not entry.lit then
		beam.LightEmission = 0.7
		beam.Brightness = 1.6
		entry.lit = true
	end
	beam.Enabled = true
end

local function strip(key, a, b, w0, w1, color, opacity, billboard)
	local offset = b - a
	if offset.Magnitude < 0.02 then
		return
	end
	ribbon(key, a, b, offset, offset, UP, 0, 0, w0, w1, color, opacity, billboard)
end

-- Circle arc in the plane spanned by axisA (angle 0) and axisB (angle +π/2); `normal` faces the beam.
local function arc(key, center, axisA, axisB, normal, radius, from, to, pieces, w0, w1, color, opacity, tailFade)
	if radius < 0.08 or opacity < 0.015 then
		return
	end
	local increment = (to - from) / pieces
	local sign = if increment >= 0 then 1 else -1
	local curve = radius * 4 / 3 * math.tan(math.abs(increment) / 4)
	for index = 1, pieces do
		local a0 = from + (index - 1) * increment
		local a1 = a0 + increment
		local p = center + (axisA * math.cos(a0) + axisB * math.sin(a0)) * radius
		local q = center + (axisA * math.cos(a1) + axisB * math.sin(a1)) * radius
		local t0 = (-axisA * math.sin(a0) + axisB * math.cos(a0)) * sign
		local t1 = (-axisA * math.sin(a1) + axisB * math.cos(a1)) * sign
		local wa = lerp(w0, w1, (index - 1) / pieces)
		local wb = lerp(w0, w1, index / pieces)
		local alpha = if tailFade then opacity * (index / pieces) else opacity
		ribbon(key .. index, p, q, t0, t1, normal, curve, curve, wa, wb, color, alpha)
	end
end

local function solid(key, kind, cframe, size, color, opacity, material)
	if opacity < 0.015 then
		return
	end
	local entry = take(key, kind)
	if not entry then
		return
	end
	local part = entry.part
	part.CFrame = cframe
	part.Size = size
	if entry.color ~= color then
		part.Color = color
		entry.color = color
	end
	material = material or Enum.Material.Neon
	if entry.material ~= material then
		part.Material = material
		entry.material = material
	end
	part.Transparency = 1 - math.clamp(opacity, 0, 1)
end

-- Zig-zag billboard bolt. `vertical` scales the jitter on the axis that leaves the floor plane.
local function bolt(key, a, b, count, jitter, width, color, opacity, seed, vertical)
	local offset = b - a
	local length = offset.Magnitude
	if length < 0.05 or opacity < 0.015 then
		return
	end
	local u = offset / length
	local side = u:Cross(if math.abs(u.Y) > 0.9 then Vector3.xAxis else UP).Unit
	local lift = u:Cross(side).Unit
	local random = Random.new(seed)
	local previous = a
	for index = 1, count do
		local point = a + offset * (index / count)
		if index < count then
			point += side * random:NextNumber(-jitter, jitter) + lift * random:NextNumber(-jitter, jitter) * (vertical or 1)
		end
		local segment = point - previous
		ribbon(key .. index, previous, point, segment, segment, lift, 0, 0, width, width * 0.8, color, opacity, true)
		previous = point
	end
end

-- ── Niagara sheet flipbooks ─────────────────────────────────────────────────────────────────────

-- Uploaded id first; in Studio, the locally installed sheet when EnemyVfxLocalSheets is set.
local function sheet(familyName, look)
	local row = EnemyCastFx.Textures[familyName]
	if not row then
		return nil
	end
	local id = row[look]
	if typeof(id) == "string" and id:match("^rbxasset") then
		return id
	end
	local file = row.files and row.files[look]
	if file and RunService:IsStudio() and workspace:GetAttribute("EnemyVfxLocalSheets") == true then
		return LOCAL_SHEETS .. file
	end
	return nil
end

local function cellAt(age, duration, first, count)
	local k = math.clamp(age / math.max(duration, 0.01), 0, 0.9999)
	return first + math.floor(k * count)
end

-- Cells per side of a 1024 px sheet: 2 (512 px), 4 (256 px) or 8 (128 px).
local function flip(entry, image, cell, transparency, grid)
	local label = entry.label
	grid = grid or 4
	if entry.grid ~= grid then
		local size = 1024 / grid
		label.ImageRectSize = Vector2.new(size, size)
		entry.grid = grid
		entry.cell = nil
	end
	if entry.image ~= image then
		label.Image = image
		entry.image = image
	end
	if entry.cell ~= cell then
		local size = 1024 / grid
		label.ImageRectOffset = Vector2.new((cell % grid) * size, math.floor(cell / grid) * size)
		entry.cell = cell
	end
	if entry.fade ~= transparency then
		label.ImageTransparency = transparency
		entry.fade = transparency
	end
	entry.gui.Enabled = true
end

-- Flat print: sizeX across, sizeZ along the part's Z; the cframe already faces PRINT_FORWARD.
local function printPlane(key, cframe, sizeX, sizeZ, image, cell, transparency, grid)
	local entry = take(key, "Print")
	if not entry then
		return
	end
	entry.part.CFrame = cframe
	local size = Vector3.new(math.max(0.2, sizeX), 0.02, math.max(0.2, sizeZ))
	if entry.size ~= size then
		entry.part.Size = size
		entry.size = size
	end
	-- Small marks should retain their baked texels even from a close camera.
	-- Keep long strips bounded by the existing surface budget.
	local longest = math.max(size.X, size.Z)
	local density = math.clamp(math.ceil(1024 / (grid or 4) / longest), PRINT_PPS, 64)
	if entry.density ~= density then
		entry.gui.PixelsPerStud = density
		entry.density = density
	end
	flip(entry, image, cell, transparency or 0, grid)
end

local function crestBoard(key, position, size, image, cell, transparency, grid, tint)
	local entry = take(key, "Crest")
	if not entry then
		return
	end
	entry.part.CFrame = CFrame.new(position)
	entry.label.ImageColor3 = tint or WHITE
	if grid == 4 and X.performance.HighDetail[image] then
		image, cell, grid = X.performance.Detail(image, cell, position, size, lowMode())
	end
	-- Keep the cast in world space. When a camera cuts through a burst,
	-- let the actual 3D front carry the hit instead of stretching a single
	-- flipbook cell across the viewport. Never touch the floor or its warning.
	local camera = workspace.CurrentCamera
	if camera then
		local depth = math.max(0.1, camera.CFrame.LookVector:Dot(position-camera.CFrame.Position))
		local viewport = camera.ViewportSize
		local pixels = size*viewport.Y / (2*depth*math.tan(math.rad(camera.FieldOfView)*0.5))
		local limit = math.min(math.min(viewport.X,viewport.Y)*0.46, 1.52*1024/(grid or 4))
		local over = math.clamp((pixels/math.max(1,limit)-1)*1.34, 0, 1)
		local opacity = (1-(transparency or 0)) * (1-over*over*(3-2*over))
		transparency = 1-opacity
	end
	if entry.size ~= size then
		entry.gui.Size = UDim2.fromScale(size, size)
		entry.size = size
	end
	flip(entry, image, cell, transparency or 0, grid)
end

-- ── Particles ───────────────────────────────────────────────────────────────────────────────────

local function NS(...)
	local values = { ... }
	if #values == 1 then
		return NumberSequence.new(values[1])
	end
	local keys = {}
	for index = 1, #values, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(values[index], values[index + 1]))
	end
	return NumberSequence.new(keys)
end

local function preset(t)
	t.color = t.color or ColorSequence.new(WHITE)
	t.size = t.size or NS(0.4)
	t.transparency = t.transparency or NS(0, 0.1, 1, 1)
	t.lifetime = t.lifetime or NumberRange.new(0.3)
	t.speed = t.speed or NumberRange.new(2)
	t.spread = t.spread or Vector2.new(60, 60)
	t.accel = t.accel or Vector3.zero
	t.drag = t.drag or 0
	t.light = t.light or 0.8
	t.influence = t.influence or 0
	t.brightness = t.brightness or 1.4
	t.rotation = t.rotation or NumberRange.new(0, 360)
	t.rotSpeed = t.rotSpeed or NumberRange.new(-30, 30)
	t.dir = t.dir or Enum.NormalId.Top
	t.rate = t.rate or 0
	return t
end

local function CS(a, b)
	return if b then ColorSequence.new(a, b) else ColorSequence.new(a)
end

local NR = NumberRange.new
local V2 = Vector2.new
local V3 = Vector3.new

local P = {
	chips = preset({
		texture = TEX_SPARK,
		color = CS(CREAM, TAN),
		size = NS(0, 0.32, 1, 0.08),
		lifetime = NR(0.22, 0.38),
		speed = NR(5, 9),
		spread = V2(55, 55),
		accel = V3(0, -28, 0),
		light = 0.35,
	}),
	dust = preset({
		texture = TEX_SMOKE,
		color = CS(TAN, DUST),
		size = NS(0, 0.8, 1, 2.4),
		transparency = NS(0, 0.62, 0.5, 0.76, 1, 1),
		lifetime = NR(0.5, 0.8),
		speed = NR(1.5, 3.5),
		spread = V2(80, 80),
		accel = V3(0, 0.8, 0),
		drag = 3,
		light = 0,
		influence = 1,
	}),
	sand = preset({
		texture = TEX_SMOKE,
		color = CS(SAND, SAND_DARK),
		size = NS(0, 0.7, 1, 2),
		transparency = NS(0, 0.58, 1, 1),
		lifetime = NR(0.45, 0.7),
		speed = NR(2, 4),
		spread = V2(70, 70),
		drag = 3,
		light = 0,
		influence = 1,
	}),
	sandUp = preset({
		texture = TEX_SMOKE,
		color = CS(SAND, SAND_DARK),
		size = NS(0, 0.6, 1, 1.8),
		transparency = NS(0, 0.5, 1, 1),
		lifetime = NR(0.45, 0.65),
		speed = NR(6, 9),
		spread = V2(18, 18),
		accel = V3(0, -14, 0),
		light = 0,
		influence = 1,
	}),
	spark = preset({
		texture = TEX_SPARK,
		color = CS(WHITE, CYAN),
		size = NS(0, 0.28, 1, 0),
		transparency = NS(0),
		lifetime = NR(0.18, 0.32),
		speed = NR(8, 14),
		spread = V2(180, 180),
		accel = V3(0, -10, 0),
		light = 1,
	}),
	ice = preset({
		texture = TEX_SPARK,
		color = CS(ICE, FROST),
		size = NS(0, 0.35, 1, 0),
		lifetime = NR(0.3, 0.5),
		speed = NR(0.5, 2),
		spread = V2(180, 180),
	}),
	ember = preset({
		texture = TEX_EMBER,
		color = CS(EMBER, ASH),
		size = NS(0, 0.22, 1, 0.05),
		transparency = NS(0, 0, 1, 1),
		lifetime = NR(0.5, 0.9),
		speed = NR(2, 5),
		spread = V2(45, 45),
		accel = V3(0, 3, 0),
		light = 0.9,
	}),
	fire = preset({
		texture = TEX_FIRE,
		color = CS(FLAME_LIGHT, FLAME),
		size = NS(0, 0.9, 1, 0.25),
		transparency = NS(0, 0.35, 1, 1),
		lifetime = NR(0.25, 0.4),
		speed = NR(3, 5),
		spread = V2(15, 15),
		accel = V3(0, 5, 0),
		light = 0.75,
		dir = Enum.NormalId.Front,
	}),
	mist = preset({
		texture = TEX_SMOKE,
		color = CS(TOXIC, TOXIC_DIM),
		size = NS(0, 0.7, 1, 1.8),
		transparency = NS(0, 0.6, 1, 1),
		lifetime = NR(0.5, 0.8),
		speed = NR(1, 2),
		spread = V2(40, 40),
		light = 0.2,
		dir = Enum.NormalId.Front,
	}),
	vapor = preset({
		texture = TEX_SMOKE,
		color = CS(VAPOR, TOXIC_DIM),
		size = NS(0, 1, 1, 3),
		transparency = NS(0, 0.55, 1, 1),
		lifetime = NR(0.8, 1.2),
		speed = NR(2, 4),
		spread = V2(70, 70),
		accel = V3(0, 0.5, 0),
		drag = 2,
		light = 0.1,
	}),
	haze = preset({
		texture = TEX_SMOKE,
		color = CS(TOXIC_DIM),
		size = NS(0, 1.6, 1, 3.6),
		transparency = NS(0, 0.66, 1, 1),
		lifetime = NR(1, 1.3),
		speed = NR(1, 2.5),
		spread = V2(85, 85),
		drag = 1.5,
		light = 0.1,
	}),
	cloudFall = preset({
		texture = TEX_SMOKE,
		color = CS(TOXIC_DIM, TOXIC),
		size = NS(0, 1.4, 1, 2.2),
		transparency = NS(0, 0.55, 1, 1),
		lifetime = NR(0.55, 0.7),
		speed = NR(6, 8),
		spread = V2(10, 10),
		light = 0.15,
		dir = Enum.NormalId.Bottom,
	}),
	heat = preset({
		texture = TEX_SMOKE,
		color = CS(ORANGE, ASH),
		size = NS(0, 0.9, 1, 2.4),
		transparency = NS(0, 0.6, 1, 1),
		lifetime = NR(0.4, 0.6),
		speed = NR(2, 4),
		spread = V2(70, 70),
		light = 0.4,
	}),
}

local sparkleCache = {}
local function sparkle(color)
	local cached = sparkleCache[color]
	if not cached then
		cached = preset({
			texture = TEX_SPARK,
			color = CS(WHITE, color),
			size = NS(0, 0.3, 1, 0),
			lifetime = NR(0.3, 0.5),
			speed = NR(1.5, 4),
			spread = V2(180, 180),
			light = 1,
		})
		sparkleCache[color] = cached
	end
	return cached
end

local streamCache = {}
local function windupSparkle(color)
	local cached = streamCache[color]
	if not cached then
		cached = preset({
			texture = TEX_SPARK,
			color = CS(color),
			size = NS(0, 0.22, 1, 0),
			lifetime = NR(0.25, 0.4),
			speed = NR(0.5, 1.5),
			spread = V2(180, 180),
			light = 1,
			rate = 14,
		})
		streamCache[color] = cached
	end
	return cached
end

local function applyPreset(emitter, pr)
	emitter.Texture = pr.texture
	emitter.Color = pr.color
	emitter.Size = pr.size
	emitter.Transparency = pr.transparency
	emitter.Lifetime = pr.lifetime
	emitter.Speed = pr.speed
	emitter.SpreadAngle = pr.spread
	emitter.Acceleration = pr.accel
	emitter.Drag = pr.drag
	emitter.LightEmission = pr.light
	emitter.LightInfluence = pr.influence
	emitter.Brightness = pr.brightness
	emitter.Rotation = pr.rotation
	emitter.RotSpeed = pr.rotSpeed
	emitter.EmissionDirection = pr.dir
	emitter.Rate = pr.rate
	emitter.LockedToPart = false
end

local function particleBudget(count, lifetime)
	local clock = os.clock()
	local used = 0
	for index = #particles, 1, -1 do
		local row = particles[index]
		if row.expires <= clock then
			table.remove(particles, index)
		else
			used += row.n
		end
	end
	count = math.max(0, math.min(count, PARTICLE_CAP - used))
	if count > 0 then
		table.insert(particles, { n = count, expires = clock + lifetime })
	end
	return count
end

local function hostFor(pr, cframe, size, shape, partial)
	local host = acquire("Host")
	if not host then
		return nil
	end
	local emitter = host.emitter
	if host.preset ~= pr then
		applyPreset(emitter, pr)
		host.preset = pr
	end
	host.part.CFrame = cframe
	host.part.Size = size
	emitter.Shape = if shape == "Disc" then Enum.ParticleEmitterShape.Disc else Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.ShapePartial = partial or 0 -- Disc: inner-radius proportion (0 = filled)
	return host
end

-- One-shot burst. Skipped below full/medium quality; halved at medium.
local function burst(fx, pr, cframe, size, count, shape, partial)
	if fx.q < 2 then
		return
	end
	if fx.q == 2 then
		count = math.ceil(count * 0.5)
	end
	count = particleBudget(count, pr.lifetime.Max)
	if count <= 0 then
		return
	end
	local host = hostFor(pr, cframe, size, shape, partial)
	if not host then
		return
	end
	host.emitter:Emit(count)
	host.untilClock = os.clock() + pr.lifetime.Max + 0.1
	host.streaming = false
	table.insert(busyHosts, host)
end

local function burstPoint(fx, pr, position, count, size)
	burst(fx, pr, CFrame.new(position), size or V3(0.6, 0.6, 0.6), count, "Box")
end

local function burstDisc(fx, pr, center, outer, inner, count, height)
	outer = math.max(0.3, outer)
	burst(
		fx,
		pr,
		CFrame.new(center + UP * (height or 0.25)),
		V3(outer * 2, 0.2, outer * 2),
		count,
		"Disc",
		math.clamp((inner or 0) / outer, 0, 0.98)
	)
end

local function burstLane(fx, pr, t0, t1, widthFraction, count, height)
	local length = math.max(0.5, fx.l * (t1 - t0))
	local center = fx.c + fx.d * (fx.l * (t0 + t1) * 0.5) + UP * (height or 0.3)
	burst(fx, pr, CFrame.lookAlong(center, fx.d), V3(math.max(0.4, fx.w * widthFraction), 0.3, length), count, "Box")
end

local function streamStart(pr, cframe)
	local host = hostFor(pr, cframe, V3(0.4, 0.4, 0.4), "Box")
	if not host then
		return nil
	end
	host.emitter.Enabled = true
	host.streaming = true
	host.untilClock = math.huge
	table.insert(busyHosts, host)
	return host
end

local function streamStop(host)
	if host and host.streaming then
		host.emitter.Enabled = false
		host.streaming = false
		host.untilClock = os.clock() + host.preset.lifetime.Max + 0.1
	end
end

local function updateHosts(clock)
	for index = #busyHosts, 1, -1 do
		local host = busyHosts[index]
		if not host.streaming and clock >= host.untilClock then
			table.remove(busyHosts, index)
			host.emitter:Clear()
			host.part.CFrame = PARK
			table.insert(free.Host, host)
		end
	end
end

-- ── Audio ───────────────────────────────────────────────────────────────────────────────────────
-- The authoritative move selects the zone even when the actor has streamed out.
local strikeByMove = {}
for _, zone in Roster.Zones do
	local function indexTemplate(name)
		for _, key in Roster.Templates[name].moves do
			strikeByMove[key] = "EnemyStrikeZone" .. zone.index
		end
	end
	indexTemplate(zone.guardian.template)
	for _, pocket in zone.field.pockets do
		for _, name in pocket.templates do
			indexTemplate(name)
		end
	end
end

local function layer(cast, cue, origin, gain)
	return {
		cue = cue, origin = origin,
		volume = (gain or 1) * (if cast.guardian then 1.25 else 1),
		rollOffMin = if cast.guardian then 16 else 10,
		rollOffMax = if cast.guardian then 170 else 110,
	}
end

local function inRange(cast, point)
	local character = Players.LocalPlayer.Character
	return character and (character:GetPivot().Position - point).Magnitude <= (if cast.guardian then 170 else 110)
end

local function stopWindupAudio(cast)
	local voice = cast.windupSound
	if voice then
		cast.windupSound = nil
		busySounds[cast] = nil
		voice.Stop()
	end
end

-- ── Footprint helpers ───────────────────────────────────────────────────────────────────────────

-- Lane point: t along the locked length, s sideways (+ right of aim), h above the floor.
local function LP(fx, t, s, h)
	return fx.c + fx.d * (fx.l * t) + fx.r * (s or 0) + UP * (h or LIFT)
end

local function tMax(fx)
	return math.max(0.05, (fx.l - INSET) / fx.l)
end

local function sideMax(fx)
	return math.max(0.1, fx.w * 0.5 - INSET)
end

local function rMax(fx)
	return math.max(0.3, fx.outer - INSET)
end

local function ring(fx, tag, center, radius, width, color, opacity, from, to, widthEnd, tailFade)
	local pieces = math.clamp(math.ceil(radius * 0.9), 6, 16)
	if from then
		pieces = math.max(3, math.ceil(pieces * math.abs(to - from) / TAU))
	end
	arc(
		fx.id .. tag,
		center,
		fx.d,
		fx.r,
		UP,
		radius,
		from or 0,
		to or TAU,
		pieces,
		width,
		widthEnd or width,
		color,
		opacity,
		tailFade
	)
end

local function sock(fx)
	return fx.socket
end

local function dashProgress(fx, age, time)
	local info = fx.cast and fx.cast.model and modelInfo[fx.cast.model]
	local hrp = info and info.hrp
	if hrp and hrp.Parent then
		local along = (hrp.Position - fx.c):Dot(fx.d)
		return math.clamp(along / fx.l, 0.02, tMax(fx))
	end
	return math.clamp(age / time, 0, 1) * tMax(fx)
end

local function every(fx, tag, interval, age, stop)
	if age > stop then
		return false
	end
	local n = math.floor(age / interval)
	if (fx.timers[tag] or -1) < n then
		fx.timers[tag] = n
		return true
	end
	return false
end

local function once(fx, tag, condition)
	if condition and not fx.timers[tag] then
		fx.timers[tag] = true
		return true
	end
	return false
end

-- Thin pulse just inside the footprint border: the low-effects contact cue and the base layer.
local function edgePulse(fx, age, peak)
	local alpha = env(age, 0.03, 0.08, 0.32) * peak
	if alpha < 0.015 then
		return
	end
	local color = fx.fam.color
	if fx.kind == "lane" then
		local s = sideMax(fx)
		local t0, t1 = INSET / fx.l, tMax(fx)
		strip(fx.id .. "eL", LP(fx, t0, -s), LP(fx, t1, -s), 0.18, 0.18, color, alpha)
		strip(fx.id .. "eR", LP(fx, t0, s), LP(fx, t1, s), 0.18, 0.18, color, alpha)
		strip(fx.id .. "eN", LP(fx, t0, -s), LP(fx, t0, s), 0.18, 0.18, color, alpha)
		strip(fx.id .. "eF", LP(fx, t1, -s), LP(fx, t1, s), 0.18, 0.18, color, alpha)
	else
		ring(fx, "eO", fx.c + UP * LIFT, rMax(fx), 0.18, color, alpha)
		if fx.kind == "ring" and fx.inner > 0 then
			ring(fx, "eI", fx.c + UP * LIFT, fx.inner + INSET, 0.18, color, alpha)
		end
	end
end

-- ── Families ────────────────────────────────────────────────────────────────────────────────────
-- soundAt "socket" plays the release at the rig socket, otherwise at the footprint.
local FAMILY = {}

FAMILY.ceramicKnock = {
	color = CREAM,
	duration = 0.42,
	soundAt = "socket",
	start = function(fx)
		burstPoint(fx, P.chips, LP(fx, 0.72, 0, 0.8), 10)
	end,
	paint = function(fx, age)
		local head = math.min(1, age / 0.07) * 0.78
		local a = env(age, 0.02, 0.1, 0.26)
		strip(fx.id .. "s", sock(fx), LP(fx, head, 0, 0.85), 0.4, 0.12, CREAM, 0.7 * a)
		if age >= 0.05 then
			local k = math.clamp((age - 0.05) / 0.25, 0, 1)
			local cap = math.max(0.4, math.min(sideMax(fx), fx.l * 0.28 - INSET, 2.2))
			ring(fx, "k", LP(fx, 0.72, 0, LIFT), 0.3 + k * cap, 0.35 * (1 - k) + 0.08, CREAM, 0.6 * (1 - k))
		end
	end,
}

FAMILY.lowArc = {
	color = PALE,
	duration = 0.48,
	start = function(fx)
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.8, rMax(fx) * 0.5, 8)
	end,
	paint = function(fx, age)
		local head = -2.6 + 5.2 * ease(age / 0.24)
		local tail = math.max(-2.6, head - 1.6)
		local a = env(age, 0.02, 0.24, 0.46)
		ring(fx, "a", fx.c + UP * 0.45, rMax(fx) * 0.78, 0.25, PALE, 0.6 * a, tail, head, 0.7, true)
	end,
}

FAMILY.dustTrail = {
	color = DUST,
	duration = 0.95,
	paint = function(fx, age)
		local progress = dashProgress(fx, age, 0.32)
		if every(fx, "d", 0.05, age, 0.4) then
			local behind = math.max(0.02, progress - 1.2 / fx.l)
			burst(fx, P.dust, CFrame.lookAlong(LP(fx, behind, 0, 0.4), fx.d), V3(fx.w * 0.4, 0.3, 1), 3, "Box")
		end
		strip(
			fx.id .. "g",
			LP(fx, 0.02),
			LP(fx, math.max(0.03, progress)),
			fx.w * 0.35,
			fx.w * 0.45,
			DUST,
			0.32 * env(age, 0.05, 0.45, 0.95)
		)
	end,
}

FAMILY.toolArc = {
	color = TEAL,
	duration = 0.42,
	soundAt = "socket",
	paint = function(fx, age)
		local radius = math.max(1, math.min(fx.l * 0.75, fx.l - INSET))
		local limit = math.asin(math.min(1, sideMax(fx) / radius))
		local head = -limit + 2 * limit * ease(age / 0.13)
		local a = env(age, 0.01, 0.14, 0.4)
		ring(fx, "a", fx.c + UP * 0.9, radius, 0.2, TEAL, 0.7 * a, -limit, head, 0.55, true)
		if once(fx, "spark", age >= 0.12) then
			burstPoint(fx, sparkle(TEAL), LP(fx, radius / fx.l * 0.95, 0, 0.9), 6)
		end
	end,
}

FAMILY.greenRipple = {
	color = GREEN,
	duration = 0.55,
	start = function(fx)
		burstPoint(fx, sparkle(GREEN), sock(fx), 6)
	end,
	paint = function(fx, age)
		for index, lag in { 0, 0.09 } do
			local k = ease((age - lag) / 0.36)
			if age >= lag then
				local radius = 0.6 + k * (rMax(fx) - 0.6)
				ring(
					fx,
					"r" .. index,
					fx.c + UP * LIFT,
					radius,
					0.55 * (1 - k) + 0.15,
					GREEN,
					(0.6 - index * 0.15) * (1 - k * k)
				)
			end
		end
	end,
}

FAMILY.sandWake = {
	color = SAND,
	duration = 0.85,
	paint = function(fx, age)
		local front = math.max(0.03, ease(age / 0.4) * tMax(fx))
		local a = env(age, 0.02, 0.42, 0.84)
		local s = sideMax(fx) * 0.85
		strip(fx.id .. "f", LP(fx, front, -s, 0.3), LP(fx, front, s, 0.3), 1.1, 1.1, SAND, 0.55 * a)
		strip(fx.id .. "w", LP(fx, math.max(0.02, front - 0.3)), LP(fx, front), fx.w * 0.2, fx.w * 0.55, SAND, 0.3 * a)
		if every(fx, "s", 0.06, age, 0.42) then
			burst(fx, P.sand, CFrame.lookAlong(LP(fx, front, 0, 0.3), fx.d), V3(fx.w * 0.6, 0.3, 1.2), 3, "Box")
		end
	end,
}

FAMILY.dustRing = {
	color = DUST,
	duration = 0.6,
	start = function(fx)
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.9, rMax(fx) * 0.5, 14)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.32)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.2 * fx.outer, rMax(fx), k), 1.2 * (1 - k) + 0.25, DUST, 0.55 * (1 - k))
	end,
}

FAMILY.frostLine = {
	color = FROST,
	duration = 0.8,
	start = function(fx)
		burstLane(fx, P.ice, 0.05, tMax(fx), 0.25, 14, 0.3)
	end,
	paint = function(fx, age)
		local head = math.max(0.03, math.min(1, age / 0.15) * tMax(fx))
		local a = env(age, 0.01, 0.3, 0.78)
		strip(fx.id .. "l", LP(fx, 0.02, 0, 0.14), LP(fx, head, 0, 0.14), 0.55, 0.3, FROST, 0.6 * a)
		strip(fx.id .. "c", LP(fx, 0.02, 0, 0.16), LP(fx, head, 0, 0.16), 0.18, 0.1, ICE, 0.8 * a)
		for index = 1, 5 do
			local t = index / 6 * tMax(fx)
			local born = 0.15 * t / tMax(fx)
			if age >= born then
				local height = 0.25 + 0.6 * ease((age - born) / 0.1)
				local side = if index % 2 == 0 then 0.4 else -0.4
				local frame = CFrame.new(LP(fx, t, side, height * 0.5))
					* CFrame.Angles(0, math.pi / 4 + index, 0.25 * side)
				solid(fx.id .. "i" .. index, "Block", frame, V3(0.35, height, 0.35), FROST, 0.6 * a)
			end
		end
	end,
}

FAMILY.iceTick = {
	color = FROST,
	duration = 0.72,
	start = function(fx)
		burstPoint(fx, sparkle(ICE), fx.c + UP * 1, 8)
	end,
	paint = function(fx, age)
		local rise = ease(age / 0.12)
		local sink = math.clamp((age - 0.35) / 0.3, 0, 1)
		local height = math.max(0.05, 2.2 * rise * (1 - sink * 0.7))
		local frame = CFrame.new(fx.c + UP * (height * 0.5 - 0.1)) * CFrame.Angles(0, math.pi / 4, 0.12)
		solid(fx.id .. "t", "Block", frame, V3(0.9, height, 0.9), FROST, 0.6 * (1 - sink))
		local k = ease(age / 0.3)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.25, 0.55, k) * fx.outer, 0.3, ICE, 0.55 * (1 - k))
	end,
}

FAMILY.emberPuff = {
	color = EMBER,
	duration = 0.62,
	soundAt = "socket",
	start = function(fx)
		burstLane(fx, P.fire, 0.12, tMax(fx) * 0.75, 0.35, 14, 0.5)
		burstLane(fx, P.ember, 0.1, tMax(fx) * 0.8, 0.3, 8, 0.4)
	end,
	paint = function(fx, age)
		local a = env(age, 0.02, 0.12, 0.32)
		local head = math.max(0.03, math.min(1, age / 0.08) * tMax(fx))
		strip(fx.id .. "c", sock(fx), LP(fx, head, 0, 0.6), 0.8, 0.25, FLAME, 0.6 * a)
	end,
}

FAMILY.emberRing = {
	color = EMBER_DULL,
	duration = 0.9,
	start = function(fx)
		burstDisc(fx, P.ember, fx.c, rMax(fx) * 0.85, rMax(fx) * 0.3, 16)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.3)
		ring(
			fx,
			"r",
			fx.c + UP * LIFT,
			lerp(0.3 * fx.outer, rMax(fx), k),
			0.9 * (1 - k) + 0.25,
			EMBER_DULL,
			0.55 * (1 - k)
		)
	end,
}

FAMILY.greenJet = {
	color = TOXIC,
	duration = 0.65,
	soundAt = "socket",
	paint = function(fx, age)
		local head = math.max(0.12, math.min(1, age / 0.12) * tMax(fx))
		local a = env(age, 0.02, 0.32, 0.62)
		local width = math.clamp(fx.w * 0.22, 0.6, 1.8)
		strip(fx.id .. "s", sock(fx), LP(fx, 0.1, 0, 0.7), width * 0.6, width, TOXIC, 0.55 * a)
		strip(fx.id .. "j", LP(fx, 0.1, 0, 0.7), LP(fx, head, 0, 0.6), width, width * 1.3, TOXIC, 0.5 * a)
		strip(fx.id .. "c", LP(fx, 0.1, 0, 0.72), LP(fx, head, 0, 0.62), width * 0.35, width * 0.4, LIGHT, 0.6 * a)
		if every(fx, "m", 0.07, age, 0.35) then
			burstLane(fx, P.mist, 0.1, head, width / math.max(fx.w, 0.1), 4, 0.6)
		end
	end,
}

FAMILY.vaporBurst = {
	color = VAPOR,
	duration = 1.4,
	lead = 0.45,
	leadPaint = function(fx, age)
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local from = fx.leadFrom
		local to = fx.c + UP * 0.4
		local position = from:Lerp(to, t) + UP * (math.sin(t * math.pi) * 2.5)
		local frame = CFrame.new(position) * CFrame.Angles(age * 9, 0, math.pi / 2)
		solid(fx.id .. "can", "Cylinder", frame, V3(0.9, 0.6, 0.6), CANISTER, 0.85, Enum.Material.SmoothPlastic)
	end,
	start = function(fx)
		burstDisc(fx, P.vapor, fx.c, rMax(fx) * 0.7, 0, 16, 0.3)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.3)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.2 * fx.outer, rMax(fx), k), 0.8 * (1 - k) + 0.2, VAPOR, 0.5 * (1 - k))
	end,
}

FAMILY.sparkTrail = {
	color = CYAN,
	duration = 0.6,
	paint = function(fx, age)
		local progress = math.max(0.05, dashProgress(fx, age, 0.3))
		local a = env(age, 0.02, 0.35, 0.58)
		local seed = fx.seed + math.floor(age / 0.05)
		local count = math.clamp(math.floor(progress * fx.l / 2.5), 3, 10)
		local jitter = math.min(0.5, sideMax(fx) * 0.5)
		bolt(
			fx.id .. "b",
			LP(fx, 0.02, 0, 0.4),
			LP(fx, progress, 0, 0.5),
			count,
			jitter,
			0.22,
			CYAN,
			0.8 * a,
			seed,
			0.4
		)
		bolt(
			fx.id .. "v",
			LP(fx, 0.02, 0, 0.4),
			LP(fx, progress, 0, 0.5),
			count,
			jitter,
			0.12,
			VOLT,
			0.8 * a,
			seed + 7,
			0.4
		)
		if every(fx, "s", 0.06, age, 0.35) then
			burstPoint(fx, P.spark, LP(fx, progress, 0, 0.5), 4)
		end
	end,
}

FAMILY.boltDown = {
	color = VOLT,
	duration = 0.45,
	start = function(fx)
		burstPoint(fx, P.spark, fx.c + UP * 0.4, 12)
	end,
	paint = function(fx, age)
		local a = env(age, 0.001, 0.08, 0.3)
		local seed = fx.seed + math.floor(age / 0.04)
		local top = fx.c + UP * 16 + fx.r * 1.2
		local floor = fx.c + UP * 0.1
		bolt(fx.id .. "m", top, floor, 7, 0.9, 0.5, WHITE, 0.95 * a, seed, 1)
		bolt(fx.id .. "n", top, floor, 7, 0.9, 0.22, VOLT, 0.9 * a, seed, 1)
		bolt(
			fx.id .. "f",
			fx.c + UP * 6,
			fx.c + fx.r * math.min(2, rMax(fx) * 0.4) + UP * 0.1,
			3,
			0.4,
			0.2,
			VOLT,
			0.7 * a,
			seed + 3,
			1
		)
		local k = ease(age / 0.22)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.4, math.min(rMax(fx), fx.outer * 0.55), k), 0.4, VOLT, 0.6 * (1 - k))
	end,
}

FAMILY.lightTrace = {
	color = LIGHT,
	duration = 0.5,
	soundAt = "socket",
	paint = function(fx, age)
		local head = math.max(0.03, math.clamp(age / 0.22, 0, 1) * tMax(fx))
		local length = math.min(5, fx.l * 0.2) / fx.l
		local a = env(age, 0.001, 0.22, 0.48)
		strip(
			fx.id .. "h",
			LP(fx, math.max(0.02, head - length), 0, 0.3),
			LP(fx, head, 0, 0.3),
			0.12,
			0.42,
			LIGHT,
			0.9 * a
		)
		strip(fx.id .. "g", LP(fx, 0.02, 0, 0.2), LP(fx, head, 0, 0.2), 0.12, 0.12, LIGHT, 0.3 * a)
	end,
}

FAMILY.bandPulse = {
	color = VIOLET,
	duration = 0.62,
	start = function(fx)
		local lo, hi = fx.inner + INSET, rMax(fx)
		burstDisc(fx, sparkle(VIOLET), fx.c, hi, math.min(lo, hi * 0.95), 14, 0.3)
	end,
	paint = function(fx, age)
		local lo, hi = fx.inner + INSET, rMax(fx)
		if hi <= lo then
			hi = lo + 0.1
		end
		local k = ease(age / 0.36)
		local width = math.max(0.3, (hi - lo) * 0.28)
		local radius = math.clamp(lerp(lo, hi, k), lo + width * 0.5, hi - width * 0.5)
		local center = fx.c + UP * LIFT
		ring(fx, "p", center, radius, width, VIOLET, 0.55 * (1 - k * 0.7) * env(age, 0.02, 0.36, 0.6))
		local rim = 0.5 * env(age, 0.02, 0.1, 0.4)
		ring(fx, "i", center, lo, 0.2, VIOLET_LIGHT, rim)
		ring(fx, "o", center, hi, 0.2, VIOLET_LIGHT, rim)
	end,
}

FAMILY.sealSurge = {
	color = GOLD,
	duration = 0.72,
	paint = function(fx, age)
		local side = math.min(fx.w * 0.6, 4, sideMax(fx) * 2)
		local plate = math.min(side, fx.l * 0.3)
		local limit = math.max(0.05, (fx.l - INSET - plate * 0.5) / fx.l)
		local t = math.min(limit, 0.04 + ease(age / 0.3) * 0.85)
		local a = env(age, 0.02, 0.34, 0.7)
		solid(fx.id .. "p", "Block", CFrame.lookAlong(LP(fx, t, 0, 0.3), fx.d), V3(side, 0.12, plate), GOLD, 0.5 * a)
		strip(fx.id .. "t", LP(fx, 0.03), LP(fx, t), side * 0.5, side * 0.7, GOLD, 0.25 * a)
		if once(fx, "d", age >= 0.3) then
			burst(fx, P.dust, CFrame.lookAlong(LP(fx, t, 0, 0.3), fx.d), V3(side, 0.3, plate), 8, "Box")
		end
	end,
}

FAMILY.sealStamp = {
	color = GOLD,
	duration = 0.75,
	lead = 0.2,
	byKind = { lane = "sealSurge" },
	leadPaint = function(fx, age)
		local t = easeIn(age / fx.fam.lead)
		local side = rMax(fx) * 1.2
		local frame = CFrame.lookAlong(fx.c + UP * lerp(4.5, 0.25, t), fx.d)
		solid(fx.id .. "plate", "Block", frame, V3(side, 0.18, side), GOLD, 0.45)
	end,
	start = function(fx)
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.9, rMax(fx) * 0.5, 10)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.4)
		local side = rMax(fx) * 1.2
		solid(
			fx.id .. "plate",
			"Block",
			CFrame.lookAlong(fx.c + UP * 0.2, fx.d),
			V3(side, 0.14, side),
			GOLD,
			0.5 * (1 - k)
		)
		local q = ease(age / 0.3)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.4 * fx.outer, rMax(fx), q), 0.6 * (1 - q) + 0.2, GOLD, 0.55 * (1 - q))
	end,
}

FAMILY.gaugeBeam = {
	color = AMBER,
	duration = 0.45,
	soundAt = "socket",
	start = function(fx)
		burstPoint(fx, sparkle(AMBER), LP(fx, 0.88, 0, 0.5), 8)
	end,
	paint = function(fx, age)
		local head = math.max(0.13, ease(age / 0.1) * math.min(0.92, tMax(fx)))
		local a = env(age, 0.01, 0.14, 0.42)
		strip(fx.id .. "s", sock(fx), LP(fx, 0.12, 0, 0.7), 0.7, 0.6, AMBER, 0.6 * a)
		strip(fx.id .. "b", LP(fx, 0.12, 0, 0.7), LP(fx, head, 0, 0.55), 0.6, 0.35, AMBER, 0.55 * a)
		strip(fx.id .. "c", LP(fx, 0.12, 0, 0.72), LP(fx, head, 0, 0.57), 0.2, 0.12, WHITE, 0.8 * a)
		if age > 0.09 then
			local k = math.clamp((age - 0.09) / 0.25, 0, 1)
			ring(fx, "k", LP(fx, 0.88, 0, LIFT), 0.3 + k * math.min(sideMax(fx), 1.8), 0.3, AMBER, 0.6 * (1 - k))
		end
	end,
}

FAMILY.shockRing = {
	color = WHITE,
	duration = 0.55,
	start = function(fx)
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.85, rMax(fx) * 0.6, 12)
	end,
	paint = function(fx, age)
		for index, lag in { 0, 0.07 } do
			if age >= lag then
				local k = ease((age - lag) / (0.28 + lag))
				local color = if index == 1 then WHITE else PALE
				ring(
					fx,
					"r" .. index,
					fx.c + UP * LIFT,
					lerp(0.15 * fx.outer, rMax(fx), k),
					0.9 * (1 - k) + 0.2,
					color,
					(0.65 - 0.2 * index) * (1 - k)
				)
			end
		end
	end,
}

FAMILY.signalBeam = {
	color = SIGNAL,
	duration = 0.6,
	soundAt = "socket",
	paint = function(fx, age)
		local a = env(age, 0.02, 0.36, 0.58)
		local far = tMax(fx)
		strip(fx.id .. "s", sock(fx), LP(fx, 0.06, 0, 0.8), 0.5, 0.45, SIGNAL, 0.5 * a)
		strip(fx.id .. "b", LP(fx, 0.06, 0, 0.8), LP(fx, far, 0, 0.6), 0.45, 0.3, SIGNAL, 0.45 * a)
		local dash = math.min(3, fx.l * 0.1) / fx.l
		for index = 0, 2 do
			local t = math.max(0.06 + dash, ((age * 2.4) + index / 3) % 1 * far)
			local along = function(x)
				return lerp(0.8, 0.6, x / far)
			end
			strip(
				fx.id .. "d" .. index,
				LP(fx, t - dash, 0, along(t - dash) + 0.02),
				LP(fx, t, 0, along(t) + 0.02),
				0.25,
				0.7,
				WHITE,
				0.85 * a
			)
		end
	end,
}

FAMILY.lampFlash = {
	color = WARM,
	duration = 0.3,
	soundAt = "socket",
	start = function(fx)
		burstPoint(fx, sparkle(WARM), sock(fx), 6)
	end,
	paint = function(fx, age)
		local a = env(age, 0.001, 0.05, 0.22)
		local inner = math.max(0.2, fx.w - 2 * INSET)
		strip(fx.id .. "f", LP(fx, 0.03), LP(fx, tMax(fx)), math.min(fx.w * 0.45, inner), inner, WARM, 0.5 * a)
		local size = math.max(0.3, 1.6 - age * 4)
		solid(fx.id .. "b", "Ball", CFrame.new(sock(fx)), V3(size, size, size), WARM, 0.7 * a)
	end,
}

FAMILY.brassRipple = {
	color = BRASS,
	duration = 0.62,
	start = function(fx)
		burstDisc(fx, sparkle(BRASS), fx.c, rMax(fx), rMax(fx) * 0.7, 10)
	end,
	paint = function(fx, age)
		for index, lag in { 0, 0.1 } do
			if age >= lag then
				local k = ease((age - lag) / 0.34)
				local radius = lerp(0.2 * fx.outer, rMax(fx), k)
				ring(fx, "r" .. index, fx.c + UP * LIFT, radius, 0.75 * (1 - k) + 0.2, BRASS, 0.6 * (1 - k))
				if index == 1 then
					ring(fx, "w", fx.c + UP * (LIFT + 0.02), radius, 0.12, WHITE, 0.5 * (1 - k))
				end
			end
		end
	end,
}

FAMILY.amberCore = {
	color = AMBER,
	duration = 0.55,
	soundAt = "socket",
	paint = function(fx, age)
		local head = math.max(0.07, math.clamp(age / 0.2, 0, 1) * tMax(fx))
		local a = env(age, 0.01, 0.26, 0.52)
		strip(fx.id .. "s", sock(fx), LP(fx, 0.06, 0, 0.6), 0.45, 0.45, AMBER, 0.6 * a)
		strip(fx.id .. "b", LP(fx, 0.06, 0, 0.6), LP(fx, head, 0, 0.6), 0.45, 0.35, AMBER, 0.7 * a)
		strip(fx.id .. "c", LP(fx, 0.06, 0, 0.62), LP(fx, head, 0, 0.62), 0.14, 0.14, WHITE, 0.9 * a)
		if age < 0.24 then
			solid(fx.id .. "h", "Ball", CFrame.new(LP(fx, head, 0, 0.6)), V3(1, 1, 1), AMBER, 0.7 * a)
		end
		if once(fx, "end", age >= 0.2) then
			burstPoint(fx, sparkle(AMBER), LP(fx, tMax(fx), 0, 0.5), 6)
		end
	end,
}

FAMILY.sandEruption = {
	color = SAND,
	duration = 0.75,
	start = function(fx)
		burstLane(fx, P.sandUp, 0.08, tMax(fx), 0.6, 14, 0.2)
	end,
	paint = function(fx, age)
		local a = env(age, 0.001, 0.1, 0.35)
		strip(fx.id .. "f", LP(fx, 0.04), LP(fx, tMax(fx)), fx.w * 0.6, fx.w * 0.6, SAND, 0.35 * a)
		local random = Random.new(fx.seed)
		for index = 1, 4 do
			local t = 0.2 + 0.6 * (index - 1) / 3
			local side = random:NextNumber(-0.3, 0.3) * fx.w
			local v0 = 9 + random:NextNumber(0, 3)
			local height = v0 * age - 20 * age * age
			if height > 0 then
				local frame = CFrame.new(LP(fx, t, side, height)) * CFrame.Angles(age * 6, age * 4, 0)
				solid(
					fx.id .. "k" .. index,
					"Block",
					frame,
					V3(0.5, 0.5, 0.5),
					SAND_DARK,
					0.9,
					Enum.Material.SmoothPlastic
				)
			end
		end
	end,
}

FAMILY.whitePulse = {
	color = WHITE,
	duration = 0.42,
	paint = function(fx, age)
		local head = math.max(0.04, ease(age / 0.18) * tMax(fx))
		local band = math.min(6, fx.l * 0.16) / fx.l
		local a = env(age, 0.001, 0.2, 0.4)
		strip(
			fx.id .. "p",
			LP(fx, math.max(0.02, head - band), 0, 0.15),
			LP(fx, head, 0, 0.15),
			fx.w * 0.35,
			math.min(fx.w * 0.6, fx.w - 2 * INSET),
			WHITE,
			0.5 * a
		)
		strip(fx.id .. "g", LP(fx, 0.02), LP(fx, head), 0.2, 0.2, WHITE, 0.25 * a)
	end,
}

FAMILY.orbitStrike = {
	color = PALE_BLUE,
	duration = 0.52,
	paint = function(fx, age)
		local head = math.max(0.05, ease(age / 0.2) * tMax(fx))
		local a = env(age, 0.01, 0.24, 0.5)
		for _, sign in { -1, 1 } do
			local s = sign * fx.w * 0.22
			strip(fx.id .. "l" .. sign, LP(fx, 0.03, s, 0.5), LP(fx, head, s, 0.5), 0.3, 0.3, PALE_BLUE, 0.6 * a)
		end
		local radius = math.min(1.6, fx.w * 0.2)
		arc(fx.id .. "v", LP(fx, head, 0, radius + 0.15), UP, fx.r, fx.d, radius, 0, TAU, 8, 0.22, 0.22, WHITE, 0.7 * a)
	end,
}

FAMILY.orbitCollapse = {
	color = PALE_BLUE,
	duration = 0.5,
	lead = 0.3,
	leadPaint = function(fx, age)
		local t = easeIn(age / fx.fam.lead)
		for index = 1, (if fx.q >= 2 then 2 else 1) do
			local radius = lerp(rMax(fx) * (0.95 - 0.1 * index), 0.15 * fx.outer, t)
			local height = lerp(3.5 + index * 0.6, 0.2, t)
			ring(fx, "c" .. index, fx.c + UP * height, radius, 0.3, PALE_BLUE, 0.55 * (0.4 + 0.6 * t))
		end
	end,
	start = function(fx)
		burstPoint(fx, sparkle(PALE_BLUE), fx.c + UP * 0.5, 14)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.25)
		ring(fx, "f", fx.c + UP * LIFT, lerp(0.3, 0.55 * rMax(fx), k), 0.5, WHITE, 0.75 * (1 - k))
		local size = math.max(0.1, 2 * (1 - k))
		solid(fx.id .. "b", "Ball", CFrame.new(fx.c + UP * 0.4), V3(size, size * 0.5, size), WHITE, 0.6 * (1 - k))
	end,
}

FAMILY.flameSeam = {
	color = FLAME,
	duration = 0.9,
	paint = function(fx, age)
		local head = math.max(0.04, math.clamp(age / 0.2, 0, 1) * tMax(fx))
		local a = env(age, 0.02, 0.45, 0.88)
		local width = math.clamp(fx.w * 0.25, 0.8, 2.4)
		local flicker = 0.85 + 0.15 * math.sin(age * 40)
		strip(fx.id .. "s", LP(fx, 0.03, 0, 0.25), LP(fx, head, 0, 0.25), width, width * 0.8, FLAME, 0.5 * a * flicker)
		strip(
			fx.id .. "c",
			LP(fx, 0.03, 0, 0.27),
			LP(fx, head, 0, 0.27),
			width * 0.35,
			width * 0.3,
			FLAME_LIGHT,
			0.7 * a
		)
		if every(fx, "f", 0.07, age, 0.45) then
			burstLane(fx, P.fire, 0.03, head, width / math.max(fx.w, 0.1), 6, 0.3)
		end
	end,
}

FAMILY.pressureFront = {
	color = ORANGE,
	duration = 0.62,
	start = function(fx)
		burstDisc(fx, P.heat, fx.c, rMax(fx) * 0.8, rMax(fx) * 0.4, 12)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.36)
		local radius = lerp(0.2 * fx.outer, rMax(fx) - 0.2, k)
		ring(fx, "f", fx.c + UP * LIFT, radius, lerp(2.2, 0.4, k), ORANGE, 0.5 * (1 - k ^ 1.5))
		ring(fx, "h", fx.c + UP * (LIFT + 0.02), math.max(0.3, radius - 1.2), 1, FLAME_LIGHT, 0.25 * (1 - k))
	end,
}

FAMILY.slagDrop = {
	color = SLAG,
	duration = 0.95,
	lead = 0.34,
	leadPaint = function(fx, age)
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local size = if fx.guardian then 1.8 else 1.5
		local position = fx.c + UP * lerp(12, size * 0.5, t * t) + fx.r * (1 - t) * 1.2
		solid(fx.id .. "slag", "Ball", CFrame.new(position), V3(size, size, size), SLAG, 0.85)
	end,
	start = function(fx)
		burstPoint(fx, P.ember, fx.c + UP * 0.5, 14, V3(1, 0.4, 1))
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.6, rMax(fx) * 0.3, 8)
	end,
	paint = function(fx, age)
		local k = math.clamp(age / 0.6, 0, 1)
		local size = if fx.guardian then 1.8 else 1.5
		solid(
			fx.id .. "slag",
			"Ball",
			CFrame.new(fx.c + UP * size * 0.45),
			V3(size, size * 0.8, size),
			SLAG:Lerp(ASH, k),
			0.8 * (1 - k)
		)
		local q = ease(age / 0.3)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.2, 0.7, q) * rMax(fx), 0.8 * (1 - q) + 0.2, SLAG, 0.6 * (1 - q))
	end,
}

FAMILY.spikeCrown = {
	color = TOXIC,
	duration = 0.62,
	start = function(fx)
		burstDisc(fx, P.mist, fx.c, rMax(fx) * 0.75, rMax(fx) * 0.2, 10)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.3)
		ring(
			fx,
			"f",
			fx.c + UP * LIFT,
			lerp(0.2 * fx.outer, 0.7 * rMax(fx), k),
			1.4 * (1 - k) + 0.3,
			TOXIC,
			0.4 * (1 - k)
		)
		local rise = ease(age / 0.08)
		local sink = math.clamp((age - 0.25) / 0.3, 0, 1)
		local height = 2.2 * rise * (1 - sink)
		if height > 0.05 then
			for index = 1, 12 do
				local angle = index / 12 * TAU
				local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
				local base = fx.c + outward * (rMax(fx) * 0.78)
				local frame = CFrame.lookAlong(base + UP * (height * 0.5), outward) * CFrame.Angles(-0.25, 0, 0)
				solid(
					fx.id .. "s" .. index,
					"Block",
					frame,
					V3(0.45, height, 0.45),
					DARK,
					0.85 * (1 - sink),
					Enum.Material.SmoothPlastic
				)
			end
		end
	end,
}

FAMILY.cloudSettle = {
	color = TOXIC,
	duration = 1.3,
	lead = 0.6,
	leadPaint = function(fx, age)
		if once(fx, "fall", true) then
			burstDisc(fx, P.cloudFall, fx.c + UP * 5.5, rMax(fx) * 0.55, 0, 14, 0)
		end
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local diameter = lerp(1, 0.6 * fx.outer, t)
		local frame = CFrame.new(fx.c + UP * 0.09) * CFrame.Angles(0, 0, math.pi / 2)
		solid(fx.id .. "spot", "Cylinder", frame, V3(0.04, diameter, diameter), DARK, 0.35, Enum.Material.SmoothPlastic)
	end,
	start = function(fx)
		burstDisc(fx, P.haze, fx.c, rMax(fx) * 0.8, 0, 16, 0.3)
	end,
	paint = function(fx, age)
		local k = ease(age / 0.4)
		ring(fx, "r", fx.c + UP * LIFT, lerp(0.3 * fx.outer, rMax(fx), k), 1.6 * (1 - k) + 0.4, TOXIC, 0.45 * (1 - k))
	end,
}

FAMILY.sparkBeam = {
	color = GOLD,
	duration = 0.5,
	soundAt = "socket",
	paint = function(fx, age)
		local head = math.max(0.06, math.clamp(age / 0.22, 0, 1) * tMax(fx))
		local tail = math.max(0.03, head - math.min(6, fx.l * 0.15) / fx.l)
		local a = env(age, 0.01, 0.26, 0.48)
		local seed = fx.seed + math.floor(age / 0.04)
		bolt(
			fx.id .. "b",
			LP(fx, tail, 0, 0.6),
			LP(fx, head, 0, 0.6),
			5,
			math.min(0.5, fx.w * 0.08),
			0.28,
			GOLD,
			0.9 * a,
			seed,
			0.6
		)
		strip(fx.id .. "c", sock(fx), LP(fx, head, 0, 0.6), 0.12, 0.12, REDGOLD, 0.45 * a)
		if once(fx, "end", head >= tMax(fx) - 0.01) then
			burstPoint(fx, P.spark, LP(fx, tMax(fx), 0, 0.5), 10)
		end
	end,
}

FAMILY.crownDischarge = {
	color = VOLT,
	duration = 0.52,
	start = function(fx)
		burstDisc(fx, P.spark, fx.c, rMax(fx) * 0.85, rMax(fx) * 0.35, 16)
	end,
	paint = function(fx, age)
		local a = env(age, 0.001, 0.14, 0.45)
		local seed = fx.seed + math.floor(age / 0.05)
		for index = 1, 10 do
			local angle = (index + 0.5) / 10 * TAU
			local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			-- Radials start at 0.3 R so the centre of the warning stays visible through the flash.
			local from = fx.c + outward * (0.3 * fx.outer) + UP * 0.3
			local to = fx.c + outward * (rMax(fx) * 0.95) + UP * 0.3
			bolt(fx.id .. "r" .. index, from, to, 4, 0.5, 0.25, VOLT, 0.8 * a, seed + index, 0.3)
		end
		local k = ease(age / 0.3)
		ring(fx, "w", fx.c + UP * LIFT, lerp(0.3 * fx.outer, rMax(fx), k), 0.6 * (1 - k) + 0.2, WHITE, 0.55 * (1 - k))
	end,
}

FAMILY.pressSlam = {
	color = STEEL,
	duration = 0.6,
	start = function(fx)
		burstLane(fx, P.dust, 0.05, tMax(fx), 0.7, 14, 0.3)
	end,
	paint = function(fx, age)
		local a = env(age, 0.001, 0.05, 0.22)
		local inner = math.max(0.2, fx.w - 2 * INSET)
		strip(fx.id .. "s", LP(fx, INSET / fx.l, 0, 0.14), LP(fx, tMax(fx), 0, 0.14), inner, inner, STEEL, 0.4 * a)
	end,
}

FAMILY.markerFall = {
	color = MARK,
	duration = 1.3,
	lead = 0.26,
	leadPaint = function(fx, age)
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local frame = CFrame.lookAlong(fx.c + UP * lerp(10, 1.2, t * t), fx.d)
		solid(fx.id .. "mark", "Block", frame, V3(1.1, 2.4, 1.1), MARK, 0.7)
	end,
	start = function(fx)
		burstDisc(fx, P.dust, fx.c, rMax(fx) * 0.8, rMax(fx) * 0.4, 10)
	end,
	paint = function(fx, age)
		if age < 0.25 then
			local frame = CFrame.lookAlong(fx.c + UP * (1.2 - age * 4), fx.d)
			solid(fx.id .. "mark", "Block", frame, V3(1.1, 2.4, 1.1), MARK, 0.7 * (1 - age / 0.25))
		end
		local flash = ease(age / 0.2)
		ring(fx, "f", fx.c + UP * LIFT, lerp(0.3, rMax(fx), flash), 0.5, WHITE, 0.6 * (1 - flash))
		-- The scar cools after its beat.
		local cool = math.clamp(age / 1.2, 0, 1)
		ring(fx, "s", fx.c + UP * (LIFT + 0.01), rMax(fx) * 0.55, 0.5, SLAG:Lerp(ASH, cool), 0.55 * (1 - cool))
	end,
}

-- Unknown `fx` keys still get the edge pulse and a neutral release sound.
local GENERIC = { color = PALE, duration = 0.35 }

for name, fam in FAMILY do
	fam.name = name
end
GENERIC.name = "generic"
-- These land along their whole lane at once, so their print sections play together.
for _, name in { "lampFlash", "pressSlam", "signalBeam", "sandEruption" } do
	FAMILY[name].travel = false
end

-- Set dressing that remains after the main front passes, or describes how a contact lands.
local CARRIER = {
	frostLine = function(fx, age)
		local a = env(age, 0.01, 0.3, 0.78)
		for index = 1, 5 do
			local t = index / 6 * tMax(fx)
			local born = 0.15 * t / tMax(fx)
			if age >= born then
				local height = 0.25 + 0.6 * ease((age - born) / 0.1)
				local side = if index % 2 == 0 then 0.4 else -0.4
				local frame = CFrame.new(LP(fx, t, side, height * 0.5))
					* CFrame.Angles(0, math.pi / 4 + index, 0.25 * side)
				solid(fx.id .. "i" .. index, "Block", frame, V3(0.35, height, 0.35), FROST, 0.6 * a)
			end
		end
	end,
	iceTick = function(fx, age)
		local rise = ease(age / 0.12)
		local sink = math.clamp((age - 0.35) / 0.3, 0, 1)
		local height = math.max(0.05, 2.2 * rise * (1 - sink * 0.7))
		local frame = CFrame.new(fx.c + UP * (height * 0.5 - 0.1)) * CFrame.Angles(0, math.pi / 4, 0.12)
		solid(fx.id .. "t", "Block", frame, V3(0.9, height, 0.9), FROST, 0.6 * (1 - sink))
	end,
	boltDown = function(fx, age)
		local a = env(age, 0.001, 0.08, 0.3)
		local seed = fx.seed + math.floor(age / 0.04)
		local top = fx.c + UP * 16 + fx.r * 1.2
		bolt(fx.id .. "m", top, fx.c + UP * 0.1, 7, 0.9, 0.5, WHITE, 0.95 * a, seed, 1)
		bolt(fx.id .. "n", top, fx.c + UP * 0.1, 7, 0.9, 0.22, VOLT, 0.9 * a, seed, 1)
	end,
	sandEruption = function(fx, age)
		local random = Random.new(fx.seed)
		for index = 1, 4 do
			local t = 0.2 + 0.6 * (index - 1) / 3
			local side = random:NextNumber(-0.3, 0.3) * fx.w
			local height = (9 + random:NextNumber(0, 3)) * age - 20 * age * age
			if height > 0 then
				local frame = CFrame.new(LP(fx, t, side, height)) * CFrame.Angles(age * 6, age * 4, 0)
				solid(
					fx.id .. "k" .. index,
					"Block",
					frame,
					V3(0.5, 0.5, 0.5),
					SAND_DARK,
					0.9,
					Enum.Material.SmoothPlastic
				)
			end
		end
	end,
	slagDrop = function(fx, age)
		local k = math.clamp(age / 0.6, 0, 1)
		local size = if fx.guardian then 1.8 else 1.5
		solid(
			fx.id .. "slag",
			"Ball",
			CFrame.new(fx.c + UP * size * 0.45),
			V3(size, size * 0.8, size),
			SLAG:Lerp(ASH, k),
			0.8 * (1 - k)
		)
	end,
	spikeCrown = function(fx, age)
		local rise = ease(age / 0.08)
		local sink = math.clamp((age - 0.25) / 0.3, 0, 1)
		local height = 2.2 * rise * (1 - sink)
		if height > 0.05 then
			for index = 1, 12 do
				local angle = index / 12 * TAU
				local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
				local base = fx.c + outward * (rMax(fx) * 0.78)
				local frame = CFrame.lookAlong(base + UP * (height * 0.5), outward) * CFrame.Angles(-0.25, 0, 0)
				solid(
					fx.id .. "s" .. index,
					"Block",
					frame,
					V3(0.45, height, 0.45),
					DARK,
					0.85 * (1 - sink),
					Enum.Material.SmoothPlastic
				)
			end
		end
	end,
	markerFall = function(fx, age)
		if age < 0.25 then
			local frame = CFrame.lookAlong(fx.c + UP * (1.2 - age * 4), fx.d)
			solid(fx.id .. "mark", "Block", frame, V3(1.1, 2.4, 1.1), MARK, 0.7 * (1 - age / 0.25))
		end
	end,
}

-- Ring sheets are baked per band ratio; pick the closest to this footprint's (inner+inset)/(outer-inset).
local RING_VARIANTS = { { "ground", 0.40 }, { "groundR38", 0.375 }, { "groundR46", 0.46 } }

local function printLook(fx)
	if fx.kind ~= "ring" then
		return "ground"
	end
	local ratio = (fx.inner + INSET) / math.max(0.5, fx.outer - INSET)
	local best, gap = "ground", math.huge
	for _, row in RING_VARIANTS do
		local d = math.abs(row[2] - ratio)
		if d < gap and (row[1] == "ground" or sheet(fx.fam.name, row[1])) then
			best, gap = row[1], d
		end
	end
	return best
end

local function printTiles(fx)
	local width = math.max(0.4, fx.w - 2 * INSET)
	local length = math.max(0.4, fx.l - 2 * INSET)
	local count = math.clamp(math.floor(length / (1.5 * width) + 0.5), 1, 6)
	return width, length, count
end

-- Every section is present at the damaging beat. The travelling highlight runs through the
-- tiles with a small delay, leaving one continuous footprint during the stroke.
local function paintPrint(fx, age, image)
	local duration = fx.printTime
	local forward = fx.d * PRINT_FORWARD
	if fx.kind == "lane" then
		local width, length, count = printTiles(fx)
		local section = length / count
		for index = 0, count - 1 do
			local local_ = math.max(0, age - index * fx.printStep)
			if local_ < duration then
				local center = fx.c + fx.d * (INSET + (index + 0.5) * section) + UP * PRINT_LIFT
				printPlane(
					fx.id .. "p" .. index,
					CFrame.lookAlong(center, forward),
					width,
					section,
					image,
					cellAt(local_, duration, 0, 16),
					0.12
				)
			end
		end
	elseif age < duration then
		local size = 2 * rMax(fx)
		printPlane(
			fx.id .. "p",
			CFrame.lookAlong(fx.c + UP * PRINT_LIFT, forward),
			size,
			size,
			image,
			cellAt(age, duration, 0, 16),
			0.12
		)
	end
end

-- Upright Niagara contact bursts planted on the footprint's own contact points. Guardians fill a
-- lane with up to three bursts and a ring band with four; field mobs plant one smaller burst.
local function impactPoints(fx)
	local guardian = fx.guardian
	if fx.kind == "lane" then
		local count = if guardian and fx.q >= 2 then math.clamp(math.floor(fx.l / 15 + 0.5), 1, 3) else 1
		local size = math.clamp(fx.w * (if guardian then 1.5 else 1.15), 3.5, if guardian then 19 else 9)
		local points = {}
		for i = 1, count do
			local along = if count == 1 then (if guardian then 0.5 else 0.62) else (i - 0.5) / count
			table.insert(points, { LP(fx, along, 0, 0), size, (i - 1) * 0.07 })
		end
		return points
	elseif fx.kind == "ring" then
		local band = fx.outer - fx.inner
		local radius = (fx.outer + fx.inner) * 0.5
		local size = math.clamp(band * 1.25, 3.5, 16)
		local count = if guardian and fx.q >= 2 then 4 else 2
		local points = {}
		for i = 0, count - 1 do
			local angle = i * TAU / count
			local offset = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			table.insert(points, { fx.c + offset * radius, size, i * 0.05 })
		end
		return points
	end
	local size = math.clamp(fx.outer * (if guardian then 1.35 else 1.0), 3.5, if guardian then 26 else 11)
	return { { fx.c, size, 0 } }
end

-- A narrow colored fracture lives inside the dark expanding pressure wave.
-- Both boards sample the same timed Niagara cell, including paged impacts.
function X.impactBoard(fx, index, position, size, image, cell, t)
	local key = fx.id .. "impact" .. index
	if not fx.guardian then
		crestBoard(key, position, size, image, cell, 0.02)
		return
	end
	local inner = X.performance.Accent[fx.fam.name] or fx.fam.color
	local shade = Color3.fromRGB(16, 7, 27):Lerp(inner, 0.043)
	local cover = if t < 0.12 then inner:Lerp(shade,t/0.12) else shade
	crestBoard(key, position, size, image, cell, if fx.q == 1 then 0.27 else 0.08, 4, cover)
	if fx.q > 1 then
		crestBoard(key.."rim", position + UP*(size*0.015), size*(0.67+0.23*t), image, cell,
			0.19+0.36*t, 4, inner:Lerp(WHITE,0.16))
	end
end

local function paintImpact(fx, age)
	local duration = fx.impactTime
	for i, point in fx.impactPoints do
		local local_ = age - point[3]
		if local_ >= 0 and local_ < duration then
			local size = point[2]
			-- Slight swell through the shock stage gives the board depth against the floor print.
			local swell = size * (0.88 + 0.12 * ease(math.min(1, local_ / (duration * 0.5))))
			X.impactBoard(fx, i, point[1] + UP * (swell * IMPACT_LIFT), swell, fx.impact,
				cellAt(local_, duration, 0, 16), local_ / duration)
		end
	end
end

-- A single rib of light curves around the physical head. The thinner trailing ribs sample
-- its own earlier frames. Their gaps leave the ground warning visible from the combat camera.
local function paintMotion(fx, age)
	local life = fx.strokeTime + 0.18
	if age >= life then
		return
	end
	local profile = fx.profile
	local frame, width = Motion.Sample(fx, age)
	local fade = 1 - easeIn((age - fx.strokeTime * 0.70) / (life - fx.strokeTime * 0.70))
	local color = fx.fam.color
	local pose = frame * CFrame.Angles(profile.tilt, 0, 0)
	local headSize = V3(width * profile.span, width * profile.height, width * profile.depth)
	if fx.guardian then
		X.shardAt(fx.id .. "head", pose, headSize, color:Lerp(DARK, 0.9), 0.92 * fade, Enum.Material.SmoothPlastic)
		X.performance.Front(fx, age, frame, width, fade, X.facet)
		if fx.kind == "lane" then
			X.performance.Signature(fx.id.."shade", fx.cast.move, frame, width*0.84,
				math.min(1,age/fx.strokeTime), true, fade, fx.q == 1, solid, X.spikeAt, crestBoard)
		end
	else
		X.shardAt(fx.id .. "head", pose, headSize, color:Lerp(DARK, 0.31), 0.68 * fade, Enum.Material.SmoothPlastic)
		X.performance.FieldFront(fx, age, frame, width, fade, X.facet, crestBoard)
	end
	-- The near end stays at the actual launch point until enough stroke history exists.
	-- Then it detaches. For a planted or split beat both ends lie on that individual mark.
	local previousAge = math.max(0, age - fx.strokeTime * 0.45)
	local behind, oldWidth = Motion.Sample(fx, previousAge)
	local separation = (frame.Position - behind.Position).Magnitude
	if fx.kind == "ring" and separation > 0.12 then
		local radius = (fx.inner + fx.outer) * 0.5
		local center = Vector3.new(fx.c.X, frame.Position.Y, fx.c.Z)
		local first, last = Motion.BandAngle(fx, previousAge), Motion.BandAngle(fx, age)
		local segments = math.max(2, math.ceil((last - first) / 0.42))
		-- A chord between two earlier positions could cross the safe hole.
		arc(fx.id .. "bandWake", center, fx.d, fx.r, UP, radius, first, last,
			segments, oldWidth * 0.03, width * 0.30, if fx.guardian then DARK else color, (if fx.guardian then 0.85 else 0.57) * fade, true)
	elseif separation > 0.12 then
		local bend = separation * 0.24
		local backTangent = if fx.freeFromSocket then (frame.Position - behind.Position).Unit else behind.LookVector
		ribbon(fx.id .. "body", behind.Position, frame.Position, backTangent, frame.LookVector,
			UP, bend, bend, oldWidth * 0.025, width * (if fx.guardian then 0.51 else 0.32),
			if fx.guardian then DARK else color, (if fx.guardian then 0.89 else 0.45) * fade, true)
		if fx.q >= 2 then
			local lift = UP * (width * 0.065)
			ribbon(fx.id .. "filament", behind.Position + lift, frame.Position + lift, backTangent, frame.LookVector,
				UP, bend, bend, oldWidth * 0.012, width * 0.075, color:Lerp(WHITE, 0.4), 0.7 * fade, true)
		end
	end
	for i = 0, (if fx.q >= 2 then 2 else 1) do
		local delay = i * fx.strokeTime * 0.18
		if age >= delay then
			local rib, breadth = Motion.Sample(fx, age - delay)
			local w = breadth * (0.17 / (1 + i * 1.7))
			local half = breadth * 0.48
			local nose = rib.Position + rib.LookVector * (breadth * 0.15)
			local back = nose - rib.LookVector * (breadth * 0.34) + UP * (breadth * 0.13)
			local opacity = fade * (0.82 / (1 + i * 0.85))
			for sign = -1, 1, 2 do
				local across = rib.RightVector * sign
				ribbon(fx.id .. "wake" .. i .. "/" .. sign, nose, back + across * half, across,
					across - rib.LookVector * 1.4, UP, half * 0.40, half * 0.42,
					w, w * 0.16, color:Lerp(WHITE, if i == 0 then 0.34 else 0.08), opacity, true)
			end
		end
	end
	if fx.crest then
		local size = width * (if fx.kind == "ring" then 1.0 else 1.32)
		crestBoard(fx.id .. "crest", frame.Position, size, fx.crest, cellAt(age, life, 8, 8), 1 - (if fx.guardian then 0.79 else 0.94) * fade, 4,
			if fx.guardian then color else WHITE)
	end
end

local function familyFor(moveKey)
	local move = moveKey and Roster.Moves[moveKey]
	return (move and FAMILY[move.fx]) or GENERIC, move
end

local function delegate(fam, kind)
	local other = fam.byKind and fam.byKind[kind]
	return (other and FAMILY[other]) or fam
end

-- ── Enemy models ────────────────────────────────────────────────────────────────────────────────

local function infoFor(model)
	local info = modelInfo[model]
	if not info then
		return nil
	end
	if not info.socket or not info.socket.Parent or not info.socket:IsDescendantOf(model) then
		info.socket = model:FindFirstChild("CastSocket", true)
	end
	if not info.hrp or not info.hrp.Parent then
		info.hrp = model:FindFirstChild("HumanoidRootPart")
	end
	if info.hrp and (not info.ground or not info.ground.Parent) then
		info.ground = info.hrp:FindFirstChild("GroundFX")
	end
	return info
end

local function socketPosition(cast)
	if cast.model then
		local info = infoFor(cast.model)
		if info and info.socket and info.socket:IsA("Attachment") then
			return info.socket.WorldPosition
		end
		if info and info.hrp then
			return info.hrp.Position + info.hrp.CFrame.LookVector * 1.2 + UP * 0.5
		end
	end
	return cast.fakeSocket
end

local function casterFloor(cast)
	if cast.model then
		local info = infoFor(cast.model)
		if info and info.ground and info.ground:IsA("Attachment") then
			return info.ground.WorldPosition
		end
		if info and info.hrp then
			return info.hrp.Position - UP * 3
		end
	end
	return cast.fakeFloor
end

local function aimDirection(cast)
	local aim = cast.aim
	if typeof(aim) == "Vector3" then
		local flat = horizontal(aim)
		if flat.Magnitude > 1e-3 then
			return flat.Unit
		end
	end
	local info = cast.model and infoFor(cast.model)
	if info and info.hrp then
		local look = horizontal(info.hrp.CFrame.LookVector)
		if look.Magnitude > 1e-3 then
			return look.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function targetFloor(cast, caster, direction)
	if cast.fakeTarget then
		return cast.fakeTarget
	end
	local userId = cast.model and cast.model:GetAttribute("EnemyTargetUserId")
	local player = userId and Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if rootPart and caster then
		return Vector3.new(rootPart.Position.X, caster.Y, rootPart.Position.Z)
	end
	return caster and (caster + direction * 8)
end

-- ── Authored zone 8–10 families (owner decision 2026-11-28) ──────────────────────────────────────
-- One family per move. Each pairs temporary geometry with a silhouette specific to the move (tower
-- shield, shield wall, counterweight, battering rams, telescope beam, survey ring, orb beam, planets,
-- star shards, lance, seal discs, seal blade, crown, seal wheel) with that move's baked Niagara
-- layers from EnemyCastLateSheets (tools/niagara/enemy_late_vfx.py, /Game/EnemyVFX/Late/<Family>/):
--   source  cells 0-31 of the 8x8 `source` sheet at the move's source points across the wind-up;
--   crest   cells 32-63 on the travelling head after release;
--   ground  32 frames (ground1/ground2) laid flat inside the locked footprint;
--   impact  32 frames (impact1/impact2) planted on the move's contact points.
-- Each family's `attach` line declares what follows the caster or its hand every frame, what flies
-- free after release, and where the impacts are planted. All pieces are pooled, noncolliding and
-- immediate-mode: they exist only while their cast paints, so Canceled, defeat and a generation change
-- clear them at once. Reduced effects keep the source sheet, the main silhouette, the first wake rib
-- and every sheet; secondary pieces (chips, studs, splinters, ticks, motes) need medium quality.

local K = {} -- authored palette and materials
K.IRON = rgb(62, 59, 58)
K.IRON_LIT = rgb(96, 92, 88)
K.SLATE = rgb(117, 111, 103)
K.MORTAR = rgb(88, 83, 77)
K.AMBER8 = rgb(245, 192, 79)
K.AMBER_HOT = rgb(255, 230, 168)
K.WOOD = rgb(96, 72, 52)
K.CRYSTAL = rgb(185, 166, 255)
K.CRYSTAL_HOT = rgb(240, 236, 255)
K.BRASS9 = rgb(201, 163, 90)
K.LAVENDER = rgb(200, 197, 218)
K.VIOLET_DEEP = rgb(112, 86, 214)
K.DUSK = rgb(70, 64, 92)
K.GOLD10 = rgb(216, 182, 92)
K.GOLD_DEEP = rgb(150, 116, 52)
K.MARBLE = rgb(233, 228, 236)
K.SEAL_GLOW = rgb(246, 231, 168)
K.METAL = Enum.Material.Metal
K.SMOOTH = Enum.Material.SmoothPlastic
K.NEON = Enum.Material.Neon
local DEBRIS_G = 60 -- visual gravity for chips and splinters (studs/s²)

function X.fadeOut(age, from, to)
	return 1 - math.clamp((age - from) / (to - from), 0, 1)
end

function X.ballistic(p0, v, t)
	return p0 + v * t + Vector3.new(0, -0.5 * DEBRIS_G * t * t, 0)
end

function X.castScale(cast)
	local model = cast and cast.model
	local height = model and model:GetAttribute("EnemyHeight")
	if type(height) == "number" and height > 0 then
		return math.clamp(height / 5.6, 0.85, 2.8)
	end
	return if cast and cast.guardian then 2.4 else 1
end

function X.rootFrame(cast)
	local info = cast.model and infoFor(cast.model)
	if info and info.hrp and info.hrp.Parent then
		return info.hrp.CFrame
	end
	if cast.fakeFloor then
		return CFrame.lookAlong(cast.fakeFloor + UP * 3, aimDirection(cast))
	end
	return nil
end

-- Follow the posed segment. Keep the old path for preview rigs.
function X.limbPoint(cast, name, along)
	local side = if name == "Left Arm" then "Left" else "Right"
	local segment = cast.model and cast.model:FindFirstChild(side .. (if along > 0 then "Hand" else "UpperArm"))
	if segment then
		return segment.CFrame * V3(0, segment.Size.Y * (if along > 0 then -0.5 else 0.25), 0)
	end
	local limb = cast.model and cast.model:FindFirstChild(name)
	if limb and limb:IsA("BasePart") then
		return limb.CFrame:PointToWorldSpace(Vector3.new(0, -limb.Size.Y * 0.5 * along, 0))
	end
	local body = X.rootFrame(cast)
	if body then
		local s = X.castScale(cast)
		return body:PointToWorldSpace(Vector3.new((if name == "Left Arm" then -1.5 else 1.5) * s, -0.4 * along * s, -0.6 * s))
	end
	return nil
end

function X.headTop(cast)
	local head = cast.model and cast.model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position + UP * head.Size.Y * 1.1
	end
	local body = X.rootFrame(cast)
	return body and (body.Position + UP * 2.8 * X.castScale(cast))
end

function X.bothHands(cast)
	local out = {}
	for _, name in { "Right Arm", "Left Arm" } do
		local point = X.limbPoint(cast, name, 1)
		if point then
			table.insert(out, point)
		end
	end
	return out
end

function X.cylBetween(key, a, b, diameter, color, opacity, material)
	local offset = b - a
	local length = offset.Magnitude
	if length < 0.03 then
		return
	end
	local up = if math.abs(offset.Y) > 0.95 * length then Vector3.xAxis else UP
	local frame = CFrame.lookAlong((a + b) * 0.5, offset, up) * CFrame.Angles(0, math.pi / 2, 0)
	solid(key, "Cylinder", frame, V3(length, diameter, diameter), color, opacity, material)
end

-- A disc whose axis is `normal`; `spin` turns it about that axis.
function X.discAt(key, center, normal, diameter, thickness, color, opacity, material, spin)
	local up = if math.abs(normal.Y) > 0.95 then Vector3.xAxis else UP
	local frame = CFrame.lookAlong(center, normal, up) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(spin or 0, 0, 0)
	solid(key, "Cylinder", frame, V3(thickness, diameter, diameter), color, opacity, material)
end

-- EditableMesh shapes (built in preload); faceted fallbacks until they exist.
function X.shardAt(key, frame, size, color, opacity, material)
	if meshReady.Shard then
		solid(key, "Shard", frame, size, color, opacity, material)
	else
		X.spikeAt(key, frame, size, color, opacity, material)
	end
end

function X.facet(key, frame, size, color, opacity)
	if meshReady.Shard then
		X.shardAt(key, frame, size, color, opacity)
	else
		X.spikeAt(key, frame, size, color, opacity)
	end
end

-- Niagara source contracts into the actual casting socket. The independent
-- second half opens at contact, never between two disjoint footprints.
function X.iris(key, position, size, family, progress, isImpact)
	local tint = X.performance.Accent[family.name] or family.color
	local cell = cellAt(progress, 1, if isImpact then 8 else 0, 8)
	crestBoard(key, position, size, sheet("guardianIris", "crest"), cell, if isImpact then 0.27 else 0.19, 4, tint)
end

-- Light the perimeter of a planted strike above the feet. The heat and gas
-- fronts use upright Niagara jets, while electrical tines discharge to ground.
-- No chords cross the centre of a ring or span a pair of lanes.
function X.edgeLight(fx, index, age, pos, tip, tint, alpha, span)
	local key = fx.id .. "edge" .. index
	local name = fx.fam.name
	local bottom = pos * 2 - tip
	local foot = Vector3.new(bottom.X, fx.c.Y + 0.35, bottom.Z)
	local hot = tint:Lerp(WHITE, 0.56)
	if name == "crownDischarge" or name == "boltDown" then
		bolt(key .. "fork", foot, tip, 5, span * 0.052, span * 0.024, hot, alpha * 0.93,
			fx.seed + 71 * index + math.floor(age * 14), 0.5)
	else
		local tangent = tip - foot
		local curl = if name == "spikeCrown" then span * 0.38 else span * 0.14
		ribbon(key .. "rib", foot, tip, UP, tangent, UP, curl, curl, 0.09, span * 0.027, hot, alpha * 0.83, true)
	end
	if not fx.crest or index % 2 == 0 then return end
	local u = (age - (index % 3) * 0.044) / 0.64
	if u < 0 or u >= 1 then return end
	local soft = name == "pressureFront" or name == "spikeCrown" or name == "cloudSettle" or name == "slagDrop"
	local size = span * (if soft then 0.62 else 0.38)
	local where = pos:Lerp(tip, 0.45 + 0.55 * u)
	local offset = horizontal(where - fx.c)
	local limit = fx.outer - INSET - size * 0.5
	if offset.Magnitude > limit then
		where -= offset.Unit * (offset.Magnitude - limit)
	end
	crestBoard(key .. "jet", where, size, fx.crest, cellAt(u, 1, 8, 8), 1 - 0.88 * alpha)
end

function X.spikeAt(key, frame, size, color, opacity, material)
	if meshReady.Spike then
		solid(key, "Spike", frame, size, color, opacity, material)
	else
		local half = V3(size.X, size.Y, size.Z * 0.5)
		solid(key, "Wedge", frame * CFrame.new(0, 0, -size.Z * 0.25), half, color, opacity, material)
		solid(key .. "b", "Wedge", frame * CFrame.new(0, 0, size.Z * 0.25) * CFrame.Angles(0, math.pi, 0), half, color, opacity, material)
	end
end

-- Lane geometry from a resolved footprint (wind-up pieces, before any release fx exists).
function X.laneFrame(fp)
	local d = fp.direction
	return fp.origin, d, Shapes.Right(d), fp.width or 6, fp.length or 10
end

-- ── Shared silhouettes ──────────────────────────────────────────────────────────────────────────

-- Tower shield; `frame` faces forward (-Z), centred on the slab.
function X.drawShield(key, frame, s, alpha, q)
	if alpha < 0.02 then
		return
	end
	local w, h, d = 2.3 * s, 3.0 * s, 0.3 * s
	solid(key .. "slab", "Block", frame, V3(w, h, d), K.IRON, alpha, K.METAL)
	solid(key .. "spine", "Block", frame * CFrame.new(0, 0, -d * 0.45), V3(0.34 * s, h * 0.86, d * 0.4), K.IRON_LIT, alpha, K.METAL)
	solid(key .. "rimT", "Block", frame * CFrame.new(0, h * 0.5, 0), V3(w * 1.04, 0.16 * s, d * 1.15), K.AMBER8, 0.95 * alpha, K.NEON)
	solid(key .. "rimB", "Block", frame * CFrame.new(0, -h * 0.5, 0), V3(w * 1.04, 0.16 * s, d * 1.15), K.AMBER8, 0.95 * alpha, K.NEON)
	solid(key .. "rimL", "Block", frame * CFrame.new(-w * 0.5, 0, 0), V3(0.16 * s, h, d * 1.15), K.AMBER8, 0.95 * alpha, K.NEON)
	solid(key .. "rimR", "Block", frame * CFrame.new(w * 0.5, 0, 0), V3(0.16 * s, h, d * 1.15), K.AMBER8, 0.95 * alpha, K.NEON)
	solid(key .. "boss", "Ball", frame * CFrame.new(0, 0.1 * s, -d * 0.7), V3(0.72, 0.72, 0.5) * s, K.AMBER8, alpha, K.METAL)
	if q >= 2 then
		for i, offset in { V3(-0.75, 1.1, 0), V3(0.75, 1.1, 0), V3(-0.75, -1.1, 0), V3(0.75, -1.1, 0) } do
			solid(key .. "stud" .. i, "Ball", frame * CFrame.new(offset * s + V3(0, 0, -d * 0.55)), V3(0.22, 0.22, 0.22) * s, K.IRON_LIT, alpha, K.METAL)
		end
	end
end

-- A hand-made rig piece by name (EnemyRigs looks pass: TowerShield*, SealShield*, StaffOrb), cached per cast.
function X.rigPart(cast, names)
	local model = cast.model
	if not model then
		return nil
	end
	cast.rigParts = cast.rigParts or {}
	local key = table.concat(names, "|")
	local found = cast.rigParts[key]
	if found and found.Parent then
		return found
	end
	for _, name in names do
		local part = model:FindFirstChild(name, true)
		if part and part:IsA("BasePart") then
			cast.rigParts[key] = part
			return part
		end
	end
	return nil
end

-- Translucent amber bulwark pane projected off a rig shield; `frame` faces forward, `size` is the face.
function X.drawPane(key, frame, size, alpha, q)
	if alpha < 0.02 then
		return
	end
	local w, h = size.X, size.Y
	solid(key .. "pane", "Block", frame, V3(w, h, 0.12), K.AMBER8, 0.34 * alpha, K.NEON)
	for i, edge in { { 0, h * 0.5, w * 1.04, 0.16 }, { 0, -h * 0.5, w * 1.04, 0.16 }, { -w * 0.5, 0, 0.16, h }, { w * 0.5, 0, 0.16, h } } do
		solid(key .. "rim" .. i, "Block", frame * CFrame.new(edge[1], edge[2], 0), V3(edge[3], edge[4], 0.18), K.AMBER_HOT, 0.92 * alpha, K.NEON)
	end
	solid(key .. "boss", "Ball", frame * CFrame.new(0, 0, -0.12), V3(0.55, 0.55, 0.3) * (w / 2.2), K.AMBER_HOT, 0.85 * alpha, K.NEON)
	if q >= 2 then
		solid(key .. "brace", "Block", frame, V3(w * 0.9, 0.08, 0.14), K.AMBER8, 0.6 * alpha, K.NEON)
		solid(key .. "spine", "Block", frame, V3(0.08, h * 0.9, 0.14), K.AMBER8, 0.6 * alpha, K.NEON)
	end
end

K.SHIELD_FACE = { "TowerShieldFace", "TowerShieldFaceL", "TowerShieldFaceR" }
K.SHIELD_BOSS = { "TowerShieldBoss", "TowerShieldBossL", "TowerShieldBossR" }

-- The cast's shield: a bulwark pane 1.3x the rig's own TowerShield, `push` studs in front of it and
-- following the arm every frame; rigs without the prop fall back to the drawn iron tower shield.
function X.castShield(key, cast, fallback, s, alpha, q, push)
	local face = X.rigPart(cast, K.SHIELD_FACE)
	if face then
		local frame = face.CFrame * CFrame.new(0, 0, -(0.25 + (push or 0)))
		X.drawPane(key, frame, V3(face.Size.X * 1.3, face.Size.Y * 1.22, 0), alpha, q)
		return frame, face.Size.X * 1.3
	end
	X.drawShield(key, fallback, s, alpha, q)
	return fallback, 2.3 * s
end

-- One shield-wall panel; `pivot` is the bottom centre of its front face looking down the lane.
function X.drawPanel(key, pivot, width, height, depth, s, alpha, q)
	if alpha < 0.02 or height < 0.05 then
		return
	end
	local frame = pivot * CFrame.new(0, height * 0.5, depth * 0.5)
	solid(key .. "slab", "Block", frame, V3(width, height, depth), K.IRON, alpha, K.METAL)
	solid(key .. "rim", "Block", frame * CFrame.new(0, height * 0.5, 0), V3(width * 1.02, 0.22 * s, depth * 1.12), K.AMBER8, 0.95 * alpha, K.NEON)
	solid(key .. "boss", "Ball", frame * CFrame.new(0, height * 0.12, -depth * 0.6), V3(0.5, 0.5, 0.36) * s, K.AMBER8, alpha, K.METAL)
	if q >= 2 then
		solid(key .. "band", "Block", frame * CFrame.new(0, -height * 0.28, -depth * 0.52), V3(width * 0.96, 0.12 * s, depth * 0.2), K.IRON_LIT, alpha, K.METAL)
	end
end

-- Battering ram whose iron head sits at `front`, pointing along `d`.
function X.drawRam(key, front, d, s, alpha, q)
	if alpha < 0.02 then
		return
	end
	local length, dia = 3.0 * s, 0.8 * s
	local back = front - d * length
	X.cylBetween(key .. "log", back, front - d * 0.4 * s, dia, K.WOOD, alpha, Enum.Material.Wood)
	solid(key .. "head", "Block", CFrame.lookAlong(front - d * 0.3 * s, d), V3(1.05, 1.05, 0.6) * s, K.IRON, alpha, K.METAL)
	for i, at in { 0.3, 0.72 } do
		local c = back:Lerp(front, at)
		X.cylBetween(key .. "band" .. i, c - d * 0.08 * s, c + d * 0.08 * s, dia * 1.14, K.AMBER8, 0.95 * alpha, K.NEON)
	end
	if q >= 2 then
		X.cylBetween(key .. "cap", back - d * 0.12 * s, back + d * 0.12 * s, dia * 1.08, K.IRON, alpha, K.METAL)
	end
end

-- Trebuchet counterweight: iron box, amber straps, brass lifting ring.
function X.drawWeight(key, center, d, size, alpha, q)
	if alpha < 0.02 then
		return
	end
	local frame = CFrame.lookAlong(center, d)
	solid(key .. "box", "Block", frame, size, K.IRON, alpha, K.METAL)
	for i, y in { -0.26, 0.26 } do
		solid(key .. "strap" .. i, "Block", frame * CFrame.new(0, size.Y * y, 0), V3(size.X * 1.03, size.Y * 0.14, size.Z * 1.03), K.AMBER8, 0.95 * alpha, K.NEON)
	end
	X.discAt(key .. "ring", center + UP * (size.Y * 0.5 + size.Y * 0.16), Shapes.Right(d), size.X * 0.32, size.X * 0.06, K.BRASS9, alpha, K.METAL)
	if q >= 2 then
		for i, x in { -0.42, 0.42 } do
			solid(key .. "rivet" .. i, "Ball", frame * CFrame.new(size.X * x, 0, -size.Z * 0.5), V3(0.3, 0.3, 0.3) * (size.X / 4), K.IRON_LIT, alpha, K.METAL)
		end
	end
end

-- Golden seal disc lying on `normal` with its sun glyph and rays.
function X.drawSeal(key, center, normal, diameter, thick, spin, alpha, q)
	if alpha < 0.02 then
		return
	end
	X.discAt(key .. "disc", center, normal, diameter, thick, K.GOLD10, alpha, K.METAL, spin)
	X.discAt(key .. "glyph", center + normal * thick * 0.52, normal, diameter * 0.56, 0.05, K.SEAL_GLOW, 0.95 * alpha, K.NEON, spin)
	X.discAt(key .. "core", center + normal * thick * 0.56, normal, diameter * 0.24, 0.06, K.GOLD10, alpha, K.METAL, spin)
	local a = if math.abs(normal.Y) > 0.9 then Vector3.xAxis else UP
	local u = normal:Cross(a).Unit
	local v = normal:Cross(u).Unit
	for i = 1, (if q >= 2 then 8 else 4) do
		local angle = spin + (i - 1) / (if q >= 2 then 8 else 4) * TAU
		local radial = u * math.cos(angle) + v * math.sin(angle)
		local mid = center + normal * thick * 0.55 + radial * diameter * 0.39
		solid(key .. "ray" .. i, "Block", CFrame.lookAlong(mid, radial, normal), V3(diameter * 0.05, 0.06, diameter * 0.16), K.SEAL_GLOW, 0.95 * alpha, K.NEON)
	end
end

-- Golden lance; `frame` sits at the seal guard looking along the thrust.
function X.drawLance(key, frame, s, alpha, q)
	if alpha < 0.02 then
		return
	end
	local base = frame.Position
	local look = frame.LookVector
	X.cylBetween(key .. "shaft", base - look * 0.9 * s, base + look * 4.6 * s, 0.24 * s, K.GOLD10, alpha, K.METAL)
	X.spikeAt(key .. "tip", CFrame.lookAlong(base + look * 5.25 * s, look) * CFrame.Angles(-math.pi / 2, 0, 0), V3(0.62, 1.5, 0.62) * s, K.MARBLE, alpha, K.NEON)
	solid(key .. "guard", "Block", frame * CFrame.Angles(0, 0, math.pi / 4), V3(1.45, 1.45, 0.18) * s, K.GOLD10, alpha, K.METAL)
	solid(key .. "seal", "Block", frame * CFrame.new(0, 0, -0.06 * s) * CFrame.Angles(0, 0, math.pi / 4), V3(0.92, 0.92, 0.2) * s, K.SEAL_GLOW, 0.95 * alpha, K.NEON)
	if q >= 2 then
		solid(key .. "pommel", "Ball", CFrame.new(base - look * 1.0 * s), V3(0.38, 0.38, 0.38) * s, K.GOLD10, alpha, K.METAL)
	end
end

-- A ring of beads around `center`, in the plane spanned by u and v (armillary and orbit rings).
function X.beadRing(key, center, u, v, radius, count, size, spin, color, alpha, material)
	for i = 1, count do
		local angle = spin + (i - 1) / count * TAU
		solid(key .. i, "Ball", CFrame.new(center + (u * math.cos(angle) + v * math.sin(angle)) * radius), V3(size, size, size), color, alpha, material)
	end
end

-- Two thinner ribs sampled from earlier positions of the same head path (any path: dash, beam, roll).
function X.headTrail(fx, age, pos, width, color)
	local trail = fx.trail
	if not trail then
		trail = {}
		fx.trail = trail
	end
	local last = trail[#trail]
	if not last or age - last[1] > 0.012 then
		table.insert(trail, { age, pos })
		if #trail > 48 then
			table.remove(trail, 1)
		end
	end
	local function at(back)
		local target = age - back
		for i = #trail, 1, -1 do
			if trail[i][1] <= target then
				return trail[i][2]
			end
		end
		return trail[1][2]
	end
	local fade = X.fadeOut(age, fx.crestTime * 0.6, fx.crestTime + 0.1)
	local p1, p2, p3 = at(0.05), at(0.11), at(0.19)
	if (pos - p1).Magnitude > 0.15 then
		local t = pos - p1
		ribbon(fx.id .. "wake1/1", p1, pos, t, t, UP, 0, 0, width * 0.06, width * 0.42, color:Lerp(WHITE, 0.35), 0.62 * fade, true)
	end
	if fx.q >= 2 and (p1 - p2).Magnitude > 0.15 then
		local t = p1 - p2
		ribbon(fx.id .. "wake2", p2, p1, t, t, UP, 0, 0, width * 0.03, width * 0.14, color, 0.42 * fade, true)
	end
	if fx.q >= 3 and (p2 - p3).Magnitude > 0.15 then
		local t = p2 - p3
		ribbon(fx.id .. "wake3", p3, p2, t, t, UP, 0, 0, width * 0.02, width * 0.06, color, 0.26 * fade, true)
	end
end

-- Ring families trace their wake around the safe centre, never across it.
function X.bandWake(fx, age, width, color)
	local life = fx.strokeTime + 0.18
	if age >= life then
		return
	end
	local fade = 1 - easeIn((age - fx.strokeTime * 0.7) / (life - fx.strokeTime * 0.7))
	local radius = (fx.inner + fx.outer) * 0.5
	local first, last = Motion.BandAngle(fx, math.max(0, age - fx.strokeTime * 0.45)), Motion.BandAngle(fx, age)
	if last - first > 0.05 then
		arc(fx.id .. "wake1/", fx.c + UP * 0.65 * fx.scale, fx.d, fx.r, UP, radius, first, last,
			math.max(2, math.ceil((last - first) / 0.42)), width * 0.03, width * 0.32, color, 0.57 * fade, true)
	end
end

-- 32-frame sheets in two 4x4 pages.
function X.paged(fx, look, age, duration)
	local frame = cellAt(age, duration, 0, 32)
	return fx.sheets[look .. (if frame < 16 then "1" else "2")], frame % 16
end

function X.lateCrest(fx, age, pos, size, tag)
	if not fx.source or age >= fx.crestTime then
		return
	end
	crestBoard(fx.id .. "crest" .. (tag or ""), pos, size, fx.source, 32 + cellAt(age, fx.crestTime, 0, 32), 0.04 + 0.5 * easeIn(age / fx.crestTime), 8)
end

function X.latePrint(fx, age)
	local duration, look = fx.printTime, fx.groundLook
	local forward = fx.d * PRINT_FORWARD
	if fx.kind == "lane" then
		local width, length, count = printTiles(fx)
		local section = length / count
		for index = 0, count - 1 do
			local local_ = age - index * fx.printStep
			if local_ >= 0 and local_ < duration then
				local image, cell = X.paged(fx, look, local_, duration)
				if image then
					local center = fx.c + fx.d * (INSET + (index + 0.5) * section) + UP * PRINT_LIFT
					printPlane(fx.id .. "p" .. index, CFrame.lookAlong(center, forward), width, section, image, cell, 0.08)
				end
			end
		end
	elseif age < duration then
		local image, cell = X.paged(fx, look, age, duration)
		if image then
			local size = 2 * rMax(fx)
			printPlane(fx.id .. "p", CFrame.lookAlong(fx.c + UP * PRINT_LIFT, forward), size, size, image, cell, 0.08)
		end
	end
end

function X.lateImpact(fx, age)
	local duration = fx.impactTime
	for i, point in fx.impactPoints do
		local local_ = age - point[3]
		if local_ >= 0 and local_ < duration then
			local image, cell = X.paged(fx, "impact", local_, duration)
			if image then
				local size = point[2] * (0.9 + 0.1 * ease(math.min(1, local_ / (duration * 0.4))))
				X.impactBoard(fx, i, point[1] + UP * (size * IMPACT_LIFT), size, image, cell, local_ / duration)
			end
		end
	end
end

function X.lanePoints(fx, list, size)
	local out = {}
	for _, row in list do
		table.insert(out, { LP(fx, math.min(row[1], tMax(fx)), 0, 0), size * (row[3] or 1), row[2] })
	end
	return out
end

-- Debris that flies free after release: seeded once per fx so a late join replays the same arcs.
function X.debris(fx, tag, count, born, origin, spread, up, color, size, life, kind)
	fx.debris = fx.debris or {}
	local list = fx.debris[tag]
	if not list then
		list = {}
		local random = Random.new(fx.seed + #tag * 13)
		for i = 1, count do
			local angle = random:NextNumber(0, TAU)
			local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			list[i] = { v = outward * random:NextNumber(spread * 0.5, spread) + UP * random:NextNumber(up * 0.7, up),
				spin = random:NextNumber(5, 13), born = born + random:NextNumber(0, 0.05), size = random:NextNumber(0.7, 1.2) }
		end
		fx.debris[tag] = list
	end
	return function(age)
		for i, row in list do
			local t = age - row.born
			if t > 0 and t < life then
				local pos = X.ballistic(origin, row.v, t)
				if pos.Y > origin.Y - 0.6 then
					local frame = CFrame.new(pos) * CFrame.Angles(t * row.spin, t * row.spin * 0.6, 0)
					if kind == "Shard" then
						X.shardAt(fx.id .. tag .. i, frame, size * row.size, color, 0.95 * X.fadeOut(t, life * 0.6, life), K.NEON)
					else
						solid(fx.id .. tag .. i, "Block", frame, size * row.size, color, 0.95 * X.fadeOut(t, life * 0.6, life), K.SMOOTH)
					end
				end
			end
		end
	end
end

local LATE = {}

-- Zone 8 · Brace Warden ──────────────────────────────────────────────────────────────────────────
LATE.braceRam = {
	attach = "An amber bulwark pane projects off the warden's own TowerShield (left arm) and follows that arm every frame through the wind-up and the dash; chips fly free from behind it; furrows, the contact burst at the dash start and the bash burst at the stop are planted on the locked lane.",
	color = K.AMBER8,
	duration = 1.0, printTime = 0.9, impactTime = 0.7, crestTime = 0.45, travel = 0.3, sourceSize = 2.0, sourcePush = 0.3,
	sources = function(cast)
		local boss = X.rigPart(cast, K.SHIELD_BOSS)
		if boss then
			return { boss.Position }
		end
		local body = X.rootFrame(cast)
		return if body then { body:PointToWorldSpace(V3(0, 0.1, -1.6) * X.castScale(cast)) } else {}
	end,
	windupGeo = function(cast, p, now, s, q)
		local body = X.rootFrame(cast)
		if body then
			local raise = ease(p / 0.35)
			local jitter = if p > 0.7 then 0.04 * s * math.sin(now * 60) else 0
			X.castShield("w" .. cast.key .. "sh", cast, body * CFrame.new(jitter, lerp(-1.1, 0, raise) * s, -1.25 * s) * CFrame.Angles(lerp(0.6, 0, raise), 0, 0),
				s, ease(p / 0.25), q, 0.05 * math.sin(now * 40) * math.max(0, p - 0.7))
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local body = X.rootFrame(fx.cast)
		local alpha = X.fadeOut(age, 0.5, 0.78)
		local progress = dashProgress(fx, age, 0.3)
		fx.reach = math.max(fx.reach or 0.03, progress)
		local bash = 0.9 * s * env(age, 0.18, 0.26, 0.45)
		local fallback
		if body and fx.cast.model and (body.Position - fx.c).Magnitude < fx.l + 10 then
			fallback = body * CFrame.new(0, 0, -1.3 * s - bash)
		else
			fallback = CFrame.lookAlong(LP(fx, progress, 0, 2.3 * s), fx.d)
		end
		local frame = X.castShield(fx.id .. "sh", fx.cast, fallback, s, alpha, fx.q, bash)
		local boss = frame:PointToWorldSpace(V3(0, 0, -0.35))
		solid(fx.id .. "head", "Ball", CFrame.new(boss), V3(0.8, 0.8, 0.8) * s, K.AMBER_HOT, 0.9 * alpha * X.fadeOut(age, 0.2, 0.5), K.NEON)
		for side = -1, 1, 2 do
			local a0, a1 = LP(fx, 0.03, side * 0.27 * fx.w, 0.07), LP(fx, fx.reach, side * 0.27 * fx.w, 0.07)
			local length = (a1 - a0).Magnitude
			if length > 0.3 then
				local mid = (a0 + a1) * 0.5
				solid(fx.id .. "fur" .. side, "Block", CFrame.lookAlong(mid, fx.d), V3(0.4 * s, 0.06, length), K.IRON, 0.85 * X.fadeOut(age, 0.6, 1.0), K.SMOOTH)
				solid(fx.id .. "furg" .. side, "Block", CFrame.lookAlong(mid + UP * 0.02, fx.d), V3(0.12 * s, 0.05, length * 0.94), K.AMBER8, 0.75 * X.fadeOut(age, 0.15, 0.55), K.NEON)
			end
		end
		if fx.q >= 2 then
			X.debris(fx, "chip", 6, 0.02, LP(fx, math.max(0.04, progress - 0.06), 0, 0.4), 6, 13, K.SLATE, V3(0.45, 0.3, 0.4) * s, 0.55)(age)
		end
		return boss, 1.6 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.28, 0 }, { 0.9, 0.22, 1.15 } }, math.clamp(fx.w * 1.1, 4, 9))
	end,
}

LATE.plateRebound = {
	attach = "An amber bulwark pane rides the warden's TowerShield as it is hoisted overhead through the wind-up, then detaches and is planted rim-down in front of the warden; the flagstone heave ring and the slam burst are planted on the locked self disc.",
	color = K.AMBER8,
	duration = 0.95, printTime = 1.0, impactTime = 0.8, crestTime = 0.45, sourceSize = 2.4, sourcePush = 0.3,
	sources = function(cast)
		local boss = X.rigPart(cast, K.SHIELD_BOSS)
		if boss then
			return { boss.Position }
		end
		local body = X.rootFrame(cast)
		return if body then { body:PointToWorldSpace(V3(0, 3.4, -0.9) * X.castScale(cast)) } else {}
	end,
	windupGeo = function(cast, p, now, s, q)
		local body = X.rootFrame(cast)
		if body then
			local raise = ease(p / 0.4)
			local frame = body * CFrame.new(0, lerp(0.6, 3.4, raise) * s, -0.55 * s) * CFrame.Angles(-0.6 * raise, 0, 0)
			X.castShield("w" .. cast.key .. "sh", cast, frame * CFrame.new(0.03 * s * math.sin(now * 55) * math.max(0, p - 0.7), 0, 0), s, ease(p / 0.25), q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local body = X.rootFrame(fx.cast)
		local face = X.rigPart(fx.cast, K.SHIELD_FACE)
		local over = if face then face.CFrame * CFrame.new(0, 0, -0.25)
			elseif body then body * CFrame.new(0, 3.4 * s, -0.55 * s) * CFrame.Angles(-0.6, 0, 0)
			else CFrame.lookAlong(fx.c + UP * 3.4 * s, fx.d)
		local planted = CFrame.lookAlong(fx.c + fx.d * 1.4 * s + UP * 1.35 * s, fx.d) * CFrame.Angles(-0.32, 0, 0)
		local frame = over:Lerp(planted, ease(age / 0.08)) * CFrame.new(0.05 * s * math.sin(age * 70) * X.fadeOut(age, 0.08, 0.4), 0, 0)
		if face then
			X.drawPane(fx.id .. "sh", frame, V3(face.Size.X * 1.3, face.Size.Y * 1.22, 0), X.fadeOut(age, 0.45, 0.75), fx.q)
		else
			X.drawShield(fx.id .. "sh", frame, s, X.fadeOut(age, 0.45, 0.75), fx.q)
		end
		local count = if fx.q >= 2 then 10 else 6
		local radius = lerp(0.3, 0.86, ease(age / 0.3)) * rMax(fx)
		local alpha = X.fadeOut(age, 0.45, 0.75)
		for i = 1, count do
			local angle = (i + 0.37) / count * TAU
			local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local k = math.clamp((age - 0.02 * (i % 3)) / 0.5, 0, 1)
			local lift = math.sin(math.pi * k) * 0.9 * s
			local key = fx.id .. "slab" .. i
			if i == 1 then
				key = fx.id .. "head"
				local edge = fx.c + outward * radius + UP * (lift*0.5 + 0.17*s)
				X.headTrail(fx, age, edge, 1.9*s, K.AMBER8)
			end
			solid(key, "Block", CFrame.lookAlong(fx.c + outward * radius + UP * (lift * 0.5 - 0.05), outward) * CFrame.Angles(0.45 * (1 - k) + 0.12, 0, 0),
				V3(1.6, 0.4, 1.1) * s, if i % 2 == 0 then K.SLATE else K.MORTAR, 0.97 * alpha, K.SMOOTH)
			if fx.q >= 2 then
				solid(fx.id .. "seam" .. i, "Block", CFrame.lookAlong(fx.c + outward * math.max(0.4, radius - 0.75 * s) + UP * 0.08, outward),
					V3(0.12 * s, 0.05, 1.0 * s), K.AMBER8, 0.8 * X.fadeOut(age, 0.1, 0.4), K.NEON)
			end
		end
		ring(fx, "amb", fx.c + UP * LIFT, radius, 0.35 * s, K.AMBER8, 0.55 * X.fadeOut(age, 0.05, 0.35))
		return frame.Position, 2.0 * s
	end,
	wake = false,
	impacts = function(fx)
		return { { fx.c + fx.d * 1.4 * fx.scale, math.clamp(fx.outer * 1.0, 4, 11), 0 } }
	end,
}

-- Zone 8 · Buttress Colossus ─────────────────────────────────────────────────────────────────────
function X.wallLayout(w, s)
	local span = math.max(2, w - 2 * INSET)
	return span / 5, 1.45 * s, 0.34 * s
end

LATE.buttressDrive = {
	attach = "Both of the Colossus's TowerShields (or the shoulders on a rig without them) carry the wind-up source; the five-panel wall rises at the caster's lane start, then flies free down the locked lane and topples at the far end; furrows and three contact bursts are planted along the lane.",
	color = K.AMBER8,
	duration = 1.3, printTime = 1.1, impactTime = 1.0, crestTime = 0.5, travel = 0.42, sourceSize = 1.7, crestScale = 1.0,
	sources = function(cast)
		local out = {}
		for _, side in { "R", "L" } do
			local boss = X.rigPart(cast, { "TowerShieldBoss" .. side })
			local point = if boss then boss.Position else X.limbPoint(cast, if side == "R" then "Right Arm" else "Left Arm", -0.75)
			if point then
				table.insert(out, point)
			end
		end
		return out
	end,
	windupGeo = function(cast, p, _now, s, q, fps)
		local fp = fps and fps[1]
		if not fp or p < 0.6 then
			return
		end
		local c, d, r, w = X.laneFrame(fp)
		local pw, height, depth = X.wallLayout(w, s)
		local rise = ease((p - 0.6) / 0.4)
		for i = 1, 5 do
			local x = (i - 3) * pw
			X.drawPanel("w" .. cast.key .. "pn" .. i, CFrame.lookAlong(c + d * (1.4 + 0.5 * s) + r * x, d), pw - 0.3, height * rise, depth, s, 1, q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local pw, height, depth = X.wallLayout(fx.w, s)
		local start, stop = 1.4 + 0.5 * s, fx.l - INSET - depth - 0.6
		local alpha = X.fadeOut(age, 0.72, 1.05)
		local mid
		for i = 1, 5 do
			local lag = math.abs(i - 3) * 0.012
			local k = ease(math.clamp((age - lag) / 0.42, 0, 1))
			local along = lerp(start, stop, k)
			local tip = ease(math.clamp((age - 0.47 - lag) / 0.3, 0, 1))
			local x = (i - 3) * pw
			local pivot = CFrame.lookAlong(fx.c + fx.d * along + fx.r * x + UP * (-0.6 * tip * s), fx.d) * CFrame.Angles(-1.3 * tip, 0, 0)
			X.drawPanel(fx.id .. "pn" .. i, pivot, pw - 0.3, height, depth, s, alpha, fx.q)
			local fa = 0.8 * X.fadeOut(age, 0.7, 1.25)
			local a0, a1 = fx.c + fx.d * start + fx.r * x + UP * 0.07, fx.c + fx.d * along + fx.r * x + UP * 0.07
			if (a1 - a0).Magnitude > 0.4 then
				solid(fx.id .. "fur" .. i, "Block", CFrame.lookAlong((a0 + a1) * 0.5, fx.d), V3(0.3 * s, 0.06, (a1 - a0).Magnitude), K.IRON, fa, K.SMOOTH)
			end
			if i == 3 then
				mid = fx.c + fx.d * along + UP * height
			end
		end
		solid(fx.id .. "head", "Block", CFrame.lookAlong(mid, fx.d), V3(fx.w * 0.6, 0.18 * s, 0.4 * s), K.AMBER_HOT, 0.85 * X.fadeOut(age, 0.3, 0.55), K.NEON)
		return mid, math.min(fx.w * 0.5, 7)
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.33, 0.1 }, { 0.66, 0.22 }, { 0.96, 0.4, 1.15 } }, math.clamp(fx.w * 1.25, 6, 19))
	end,
}

LATE.counterweight = {
	attach = "The caster raises the heavier guard (source at the hand); the counterweight is independent: it hangs high over the locked mark, drops on its rope and lands exactly on the beat; floor shards, the crater print and the slam burst are planted at the mark centre; chunks and the snapped rope fly free.",
	color = K.AMBER8,
	duration = 1.3, printTime = 1.15, impactTime = 1.1, crestTime = 0.4, lead = 0.62, sourceSize = 1.8, wake = false,
	leadPaint = function(fx, age)
		local s = fx.scale
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local fall = easeIn(math.clamp((t - 0.3) / 0.7, 0, 1))
		local size = V3(6.2, 5.0, 6.2) * (s / 2.4)
		local bottom = lerp(26, 0, fall)
		local center = fx.c + UP * (bottom + size.Y * 0.5) + fx.r * ((1 - fall) * 0.5 * math.sin(age * 9))
		local appear = math.clamp(t / 0.12, 0, 1)
		X.drawWeight(fx.id .. "w", center, fx.d, size, appear, fx.q)
		X.cylBetween(fx.id .. "rope", center + UP * size.Y * 0.62, center + UP * (size.Y * 0.62 + 18), 0.3 * (s / 2.4) * 2, K.IRON, 0.95 * appear, K.SMOOTH)
	end,
	geo = function(fx, age)
		local s = fx.scale
		local base = V3(6.2, 5.0, 6.2) * (s / 2.4)
		local squash = 1 - 0.2 * env(age, 0.0, 0.03, 0.16)
		local sink = easeIn(math.clamp((age - 0.6) / 0.5, 0, 1)) * base.Y * 0.55
		local size = V3(base.X * (2 - squash), base.Y * squash, base.Z * (2 - squash))
		local center = fx.c + UP * (size.Y * 0.5 - sink)
		local alpha = X.fadeOut(age, 0.75, 1.1)
		X.drawWeight(fx.id .. "w", center, fx.d, size, alpha, fx.q)
		local drop = 0.5 * DEBRIS_G * age * age
		X.cylBetween(fx.id .. "rope", center + UP * (size.Y * 0.62 + 2.5 - drop), center + UP * (size.Y * 0.62 + 18 - drop), 0.3 * (s / 2.4) * 2, K.IRON, 0.95 * X.fadeOut(age, 0.05, 0.35), K.SMOOTH)
		local count = if fx.q >= 2 then 9 else 5
		local rise = ease(age / 0.07)
		local shardAlpha = X.fadeOut(age, 0.7, 1.05)
		for i = 1, count do
			local angle = (i + 0.2) / count * TAU
			local outward = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local radius = (0.4 + 0.14 * (i % 2)) * rMax(fx)
			local length = (1.8 + 0.6 * (i % 3)) * (s / 2.4) * rise
			solid(fx.id .. (if i == 1 then "head" else "slab" .. i), "Block",
				CFrame.lookAlong(fx.c + outward * radius + UP * (length * 0.3), outward) * CFrame.Angles(0.75, 0, 0),
				V3(1.5 * (s / 2.4), 0.5 * (s / 2.4), length), if i % 2 == 0 then K.SLATE else K.MORTAR, 0.97 * shardAlpha, K.SMOOTH)
		end
		if fx.q >= 2 then
			X.debris(fx, "chunk", 8, 0, fx.c + UP * 0.6, 16, 22, K.SLATE, V3(0.7, 0.55, 0.6) * (s / 2.4) * 1.6, 0.85)(age)
		end
		return center + UP * size.Y * 0.5, size.X
	end,
	impacts = function(fx)
		return { { fx.c, math.clamp(fx.outer * 1.35, 6, 26), 0 } }
	end,
}

LATE.twinPress = {
	attach = "Each hand carries a source; one ram forms at the start of each locked lane beside its hand, cocks back, then flies free down its own lane (never into the corridor) and thuds at the far end; each lane's furrow and bursts are planted on that lane.",
	color = K.AMBER8,
	duration = 1.1, printTime = 1.0, impactTime = 0.9, crestTime = 0.45, travel = 0.36, sourceSize = 1.6, crestScale = 1.1,
	sources = X.bothHands,
	windupGeo = function(cast, p, _now, s, q, fps)
		if not fps then
			return
		end
		local appear = ease(p / 0.3)
		local cock = ease(math.clamp((p - 0.5) / 0.4, 0, 1)) * 1.4 * (s / 2.4)
		for i, fp in fps do
			local c, d = X.laneFrame(fp)
			X.drawRam("w" .. cast.key .. "ram" .. i, c + d * (3.0 * s + 0.6 - cock) + UP * 1.5 * (s / 2.4) * 1.2, d, s, appear, q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local k = ease(math.clamp(age / 0.36, 0, 1))
		local along = lerp(3.0 * s + 0.6, fx.l - INSET - 0.4, k)
		local thud = env(age, 0.34, 0.38, 0.5)
		local front = fx.c + fx.d * (along - 0.4 * thud) + UP * 1.5 * (s / 2.4) * 1.2
		local alpha = X.fadeOut(age, 0.55, 0.85)
		X.drawRam(fx.id .. "ram", front, fx.d, s, alpha, fx.q)
		solid(fx.id .. "head", "Ball", CFrame.new(front + fx.d * 0.1), V3(0.9, 0.9, 0.9) * s, K.AMBER_HOT, 0.85 * X.fadeOut(age, 0.25, 0.5), K.NEON)
		local a0, a1 = LP(fx, 0.04, 0, 0.07), fx.c + fx.d * along + UP * 0.07
		if (a1 - a0).Magnitude > 0.4 then
			solid(fx.id .. "fur", "Block", CFrame.lookAlong((a0 + a1) * 0.5, fx.d), V3(0.45 * s, 0.06, (a1 - a0).Magnitude), K.IRON, 0.8 * X.fadeOut(age, 0.6, 1.05), K.SMOOTH)
		end
		return front, 1.8 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.5, 0.14 }, { 0.95, 0.34, 1.15 } }, math.clamp(fx.w * 1.3, 5, 14))
	end,
}

-- Zone 9 · Sight Surveyor ────────────────────────────────────────────────────────────────────────
function X.telescope(key, socket, dir, s, alpha)
	local front = socket + dir * 1.5 * s
	X.cylBetween(key .. "tube", socket - dir * 0.25 * s, front, 0.3 * s, K.BRASS9, alpha, K.METAL)
	X.cylBetween(key .. "band", socket + dir * 0.45 * s, socket + dir * 0.7 * s, 0.4 * s, K.BRASS9:Lerp(WHITE, 0.25), alpha, K.METAL)
	solid(key .. "lens", "Ball", CFrame.new(front), V3(0.42, 0.42, 0.42) * s, K.CRYSTAL_HOT, alpha, K.NEON)
	return front
end

LATE.pointerCast = {
	attach = "The brass telescope is held in the casting hand every frame and swings level with the locked aim; the beam is drawn from the live lens to the lane's far end; three facet prisms fly free along it; the far-end star, trail motes and contact burst are planted.",
	color = K.CRYSTAL,
	duration = 0.85, printTime = 0.8, impactTime = 0.7, crestTime = 0.4, travel = 0.18, sourceSize = 1.5,
	sources = function(cast)
		local socket = socketPosition(cast)
		return if socket then { socket + aimDirection(cast) * 1.5 * X.castScale(cast) } else {}
	end,
	windupGeo = function(cast, p, _now, s)
		local socket = socketPosition(cast)
		if socket then
			X.telescope("w" .. cast.key .. "ts", socket, (-UP):Lerp(aimDirection(cast), ease(p / 0.4)).Unit, s, 1)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local socket = socketPosition(fx.cast) or fx.socket
		local front = X.telescope(fx.id .. "ts", socket, fx.d, s, X.fadeOut(age, 0.5, 0.8))
		local finish = LP(fx, tMax(fx), 0, 0.9 * s)
		local tip = front:Lerp(finish, ease(age / 0.12))
		local thin = X.fadeOut(age, 0.12, 0.45)
		X.cylBetween(fx.id .. "core", front, tip, 0.28 * s * thin + 0.05, K.CRYSTAL_HOT, 0.95 * thin, K.NEON)
		X.cylBetween(fx.id .. "sheath", front, tip, 0.85 * s * thin + 0.1, K.CRYSTAL, 0.32 * thin, K.NEON)
		local head = tip
		for i = 1, 3 do
			local k = math.clamp((age - (i - 1) * 0.05) / 0.22, 0, 1)
			if k > 0 and k < 1 then
				local pos = front:Lerp(finish, ease(k))
				if i == 1 then
					head = pos
				end
				X.shardAt(fx.id .. (if i == 1 then "head" else "facet" .. i), CFrame.lookAlong(pos, fx.d) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, age * 12 + i, 0),
					V3(0.5, 1.3, 0.5) * s, K.CRYSTAL_HOT, 0.95, K.NEON)
			end
		end
		local star = env(age, 0.1, 0.16, 0.5)
		if star > 0.02 then
			for i, angle in { 0, math.pi / 2 } do
				solid(fx.id .. "star" .. i, "Block", CFrame.lookAlong(finish, fx.d) * CFrame.Angles(0, 0, angle + math.pi / 4),
					V3(0.16, 2.2, 0.16) * s * (0.6 + 0.4 * star), K.CRYSTAL_HOT, 0.95 * star, K.NEON)
			end
		end
		if fx.q >= 2 then
			for i = 1, 6 do
				local t = i / 7 * tMax(fx)
				local born = 0.12 * t / tMax(fx)
				if age > born then
					solid(fx.id .. "mote" .. i, "Ball", CFrame.new(LP(fx, t, 0, 0.4 + 0.15 * (age - born))), V3(0.3, 0.3, 0.3) * s, K.CRYSTAL_HOT, 0.85 * X.fadeOut(age - born, 0.25, 0.6), K.NEON)
				end
			end
		end
		return head, 1.3 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.94, 0.12 } }, math.clamp(fx.w * 1.3, 4, 9))
	end,
}

LATE.surveyRing = {
	attach = "Brass beads orbit the tracing hand during the wind-up; the survey ring, its upright crystal shards and the surveyor's needle are planted on the band of the locked ring around the caster's floor point and never enter the safe hole.",
	color = K.CRYSTAL,
	duration = 0.95, printTime = 0.95, impactTime = 0.7, crestTime = 0.45, sourceSize = 1.6,
	windupGeo = function(cast, p, now, s)
		local socket = socketPosition(cast)
		if socket then
			local aim = aimDirection(cast)
			X.beadRing("w" .. cast.key .. "bead", socket, Shapes.Right(aim), UP, 0.6 * s, 8, 0.16 * s, now * 9, K.BRASS9, 0.5 + 0.5 * p, K.METAL)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local radius = (fx.inner + fx.outer) * 0.5
		local spin = 0.9 * ease(age / 0.55)
		local y = lerp(0.1, 0.55, ease(age / 0.1)) * s
		local alpha = X.fadeOut(age, 0.45, 0.8)
		local count = if fx.q >= 2 then 22 else 14
		local length = TAU * radius / count * 0.86
		for i = 1, count do
			local angle = (i - 1) / count * TAU + spin
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local tangent = fx.r * math.cos(angle) - fx.d * math.sin(angle)
			solid(fx.id .. "seg" .. i, "Block", CFrame.lookAlong(fx.c + radial * radius + UP * y, tangent), V3(0.34 * s, 0.18 * s, length), K.BRASS9, alpha, K.METAL)
			if fx.q >= 2 and i % 2 == 0 then
				solid(fx.id .. "tick" .. i, "Block", CFrame.lookAlong(fx.c + radial * radius + UP * (y + 0.1 * s), radial), V3(0.1 * s, 0.06, 0.9 * s), K.CRYSTAL_HOT, 0.85 * alpha, K.NEON)
			end
		end
		local grow = ease(age / 0.1) * X.fadeOut(age, 0.35, 0.7)
		for i = 1, 6 do
			local angle = (i - 1) / 6 * TAU + spin * 1.3
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local height = 1.7 * s * grow
			if height > 0.05 then
				X.shardAt(fx.id .. "shard" .. i, CFrame.new(fx.c + radial * radius + UP * (y + height * 0.5)) * CFrame.Angles(0, angle, 0), V3(0.5 * s, height, 0.5 * s), K.CRYSTAL, 0.9, K.NEON)
			end
		end
		local frame = Motion.Sample(fx, math.min(age, fx.strokeTime))
		local needle = Vector3.new(frame.Position.X, fx.c.Y + y + 0.5 * s, frame.Position.Z)
		X.shardAt(fx.id .. "head", CFrame.lookAlong(needle, frame.LookVector) * CFrame.Angles(-math.pi / 2, 0, 0), V3(0.55, 1.8, 0.55) * s, K.CRYSTAL_HOT, 0.95 * X.fadeOut(age, 0.4, 0.6), K.NEON)
		return needle, 1.4 * s
	end,
}

-- Zone 9 · Meridian Seer ─────────────────────────────────────────────────────────────────────────
-- Two brass bead rings orbiting the Meridian Seer's hand-made StaffOrb (its CastSocket); the rig carries
-- the orb itself, so only a hot glint is added at its centre.
function X.armillary(key, center, aim, s, scale, spin, alpha, q)
	local right = Shapes.Right(aim)
	solid(key .. "core", "Ball", CFrame.new(center), V3(1, 1, 1) * 0.24 * s * scale, K.CRYSTAL_HOT, 0.75 * alpha, K.NEON)
	X.beadRing(key .. "ra", center, right, UP, 0.62 * s * scale, if q >= 2 then 12 else 8, 0.1 * s, spin, K.BRASS9, alpha, K.METAL)
	local tilt = (aim * 0.5 + UP * 0.866).Unit
	X.beadRing(key .. "rb", center, right, tilt:Cross(right).Unit, 0.7 * s * scale, if q >= 2 then 12 else 8, 0.1 * s, -spin * 1.3, K.BRASS9, alpha, K.METAL)
end

LATE.meridianSight = {
	attach = "Two brass orbit rings circle the Seer's StaffOrb (its CastSocket) every frame through the wind-up and the beam; the beam is drawn from the live orb to the lane's far end; four meridian rings fly free along it; the end-star shards and three contact bursts are planted on the locked lane.",
	color = K.CRYSTAL,
	duration = 1.1, printTime = 1.0, impactTime = 1.0, crestTime = 0.45, travel = 0.3, sourceSize = 1.5, sourcePush = 0.15,
	windupGeo = function(cast, p, now, s, q)
		local socket = socketPosition(cast)
		if socket then
			X.armillary("w" .. cast.key .. "ar", socket, aimDirection(cast), s, 0.5 + 0.5 * ease(p / 0.6), now * 4, 1, q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local socket = socketPosition(fx.cast) or fx.socket
		local orb = socket
		X.armillary(fx.id .. "ar", orb, fx.d, s, 1, age * 6, X.fadeOut(age, 0.45, 0.7), fx.q)
		local finish = LP(fx, tMax(fx), 0, 0.6 * s)
		local tip = orb:Lerp(finish, ease(age / 0.16))
		local thin = X.fadeOut(age, 0.16, 0.6)
		X.cylBetween(fx.id .. "core", orb, tip, 0.62 * s * thin + 0.05, rgb(23, 6, 43), 0.99 * thin, Enum.Material.SmoothPlastic)
		X.cylBetween(fx.id .. "sheath", orb, tip, 0.8 * s * thin + 0.1, K.CRYSTAL, 0.24 * thin, K.NEON)
		local axis = (finish - orb).Unit
		local u = axis:Cross(UP).Unit
		local v = u:Cross(axis).Unit
		local head = tip
		for i = 1, 4 do
			local k = math.clamp((age - (i - 1) * 0.06) / 0.32, 0, 1)
			if k > 0 and k < 1 then
				local center = orb:Lerp(finish, ease(k))
				if i == 1 then
					head = center
				end
				X.beadRing(fx.id .. "mer" .. i, center, u, v, 0.55 * s, if fx.q >= 2 then 12 else 8, 0.16 * s, k * 4 + i, K.BRASS9:Lerp(WHITE, 0.2), 0.95, K.NEON)
			end
		end
		solid(fx.id .. "head", "Ball", CFrame.new(head), V3(0.7, 0.7, 0.7) * s, K.CRYSTAL_HOT, 0.9 * X.fadeOut(age, 0.3, 0.45), K.NEON)
		local splay = ease(math.clamp((age - 0.14) / 0.16, 0, 1)) * X.fadeOut(age, 0.5, 0.8)
		if splay > 0.02 then
			for i = 1, (if fx.q >= 2 then 6 else 4) do
				local angle = i / (if fx.q >= 2 then 6 else 4) * TAU
				local dir = (fx.d * 0.55 + (fx.r * math.cos(angle) + UP * math.max(0.2, math.sin(angle))) * 0.85).Unit
				local length = 2.4 * (s / 2.4) * 2 * splay
				X.shardAt(fx.id .. "end" .. i, CFrame.lookAlong(finish + dir * length * 0.5, dir) * CFrame.Angles(-math.pi / 2, 0, 0), V3(0.5 * s, length, 0.5 * s), K.CRYSTAL, 0.92, K.NEON)
			end
		end
		return head, 1.4 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.33, 0.05 }, { 0.66, 0.1 }, { 0.95, 0.16, 1.1 } }, math.clamp(fx.w * 1.4, 6, 19))
	end,
}

function X.stepAngle(age)
	local u = age / 0.17
	local n = math.floor(u)
	if n >= 3 then
		return 3 * 0.698
	end
	return (n + ease(math.clamp((u - n) / 0.6, 0, 1))) * 0.698
end

LATE.steppedOrbit = {
	attach = "The StaffOrb (the Seer's CastSocket) carries the wind-up source while three small planets circle it; at release the planets step around the band of the locked ring in three jumps, each with its own arc trail, above a brass track planted on the band; the safe centre stays clear.",
	color = K.CRYSTAL,
	duration = 1.1, printTime = 1.05, impactTime = 0.9, crestTime = 0.55, sourceSize = 1.6, wake = false, sourcePush = 0.15,
	windupGeo = function(cast, p, now, s)
		local orb = socketPosition(cast)
		local body = X.rootFrame(cast)
		if orb and body then
			for i, color in { K.CRYSTAL, K.LAVENDER, K.BRASS9 } do
				local angle = now * 3 + (i - 1) * TAU / 3
				solid("w" .. cast.key .. "pl" .. i, "Ball", CFrame.new(orb + (body.LookVector * math.cos(angle) + body.RightVector * math.sin(angle)) * 1.0 * s),
					V3(1, 1, 1) * 0.3 * s * ease(p / 0.4), color, 0.95, if i == 3 then K.METAL else K.NEON)
			end
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local radius = (fx.inner + fx.outer) * 0.5
		local height = 0.65 * s
		local center = fx.c + UP * height
		local alpha = X.fadeOut(age, 0.72, 0.98)
		local step = X.stepAngle(age)
		local head
		for i, color in { K.CRYSTAL, K.LAVENDER, K.BRASS9 } do
			local angle = fx.socketAngle + (i - 1) * TAU / 3 + step
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local pos = center + radial * radius
			solid(fx.id .. (if i == 1 then "head" else "pl" .. i), "Ball", CFrame.new(pos), V3(1, 1, 1) * 0.72 * s, color, 0.95 * alpha, if i == 3 then K.METAL else K.NEON)
			if i ~= 3 then
				solid(fx.id .. "plc" .. i, "Ball", CFrame.new(pos), V3(1, 1, 1) * 0.36 * s, K.CRYSTAL_HOT, alpha, K.NEON)
			end
			arc(fx.id .. "tr" .. i, center, fx.d, fx.r, UP, radius, angle - 0.55, angle, 4, 0.04, 0.5 * s, color, 0.6 * alpha, true)
			X.lateCrest(fx, age, pos, 1.7 * s, i)
			head = head or pos
		end
		local track = X.fadeOut(age, 0.6, 0.95)
		local count = if fx.q >= 2 then 24 else 12
		for i = 1, count do
			local angle = (i - 1) / count * TAU
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local tangent = fx.r * math.cos(angle) - fx.d * math.sin(angle)
			solid(fx.id .. "trk" .. i, "Block", CFrame.lookAlong(fx.c + radial * radius + UP * 0.22, tangent), V3(0.28 * s, 0.1, TAU * radius / count * 0.7), K.BRASS9, 0.95 * track, K.METAL)
		end
		return nil
	end,
	impacts = function(fx)
		local radius = (fx.inner + fx.outer) * 0.5
		local size = math.clamp((fx.outer - fx.inner) * 1.25, 4, 16)
		local out = {}
		for i = 1, 3 do
			for j, at in { 0, 0.51 } do
				if j == 1 or fx.q >= 2 then
					local angle = fx.socketAngle + (i - 1) * TAU / 3 + (if j == 2 then 3 * 0.698 else 0)
					table.insert(out, { fx.c + (fx.d * math.cos(angle) + fx.r * math.sin(angle)) * radius, size, at + (i - 1) * 0.02 })
				end
			end
		end
		return out
	end,
}

LATE.fallingMarkers = {
	attach = "The StaffOrb on the raised staff (the Seer's CastSocket) carries the wind-up source; each star shard is independent: it falls over its own locked mark (never re-aimed at the moving target), embeds and cools on its beat; splinters fly free; each scar and burst is planted at its own mark.",
	color = K.CRYSTAL,
	duration = 1.4, printTime = 1.25, impactTime = 0.95, crestTime = 0.4, lead = 0.5, sourceSize = 1.6, wake = false, sourcePush = 0.15,
	leadPaint = function(fx, age)
		local s = fx.scale
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local length = 6.2 * (s / 2.4)
		local start = fx.c + UP * 30 - fx.d * 7
		local finish = fx.c + UP * (length * 0.35)
		local pos = start:Lerp(finish, easeIn(t))
		local dir = (finish - start).Unit
		local frame = CFrame.lookAlong(pos, dir) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, age * 3, 0)
		local appear = math.clamp(t / 0.15, 0, 1)
		X.shardAt(fx.id .. "shard", frame, V3(1.7, 6.2, 1.7) * (s / 2.4), K.CRYSTAL, 0.92 * appear, K.NEON)
		X.shardAt(fx.id .. "core", frame, V3(0.8, 4.6, 0.8) * (s / 2.4), K.CRYSTAL_HOT, appear, K.NEON)
		X.discAt(fx.id .. "cap", pos - dir * length * 0.3, dir, 1.5 * (s / 2.4), 0.3 * (s / 2.4), K.BRASS9, appear, K.METAL)
		ribbon(fx.id .. "streak", pos - dir * 9, pos - dir * length * 0.4, dir, dir, UP, 0, 0, 0.1, 1.2 * (s / 2.4), K.CRYSTAL, 0.6 * appear, true)
	end,
	geo = function(fx, age)
		local s = fx.scale
		local cool = math.clamp(age / 1.0, 0, 1)
		local alpha = X.fadeOut(age, 0.9, 1.3)
		local tilt = CFrame.Angles(-0.2, 0, 0)
		local frame = CFrame.lookAlong(fx.c + UP * 1.4 * (s / 2.4), fx.d) * tilt
		local color = K.CRYSTAL:Lerp(K.DUSK, cool)
		X.shardAt(fx.id .. "head", frame, V3(1.7, 6.2, 1.7) * (s / 2.4), color, 0.95 * alpha, if cool < 0.6 then K.NEON else K.SMOOTH)
		X.shardAt(fx.id .. "core", frame, V3(0.8, 4.6, 0.8) * (s / 2.4), K.CRYSTAL_HOT, (1 - cool) * alpha, K.NEON)
		if fx.q >= 2 then
			X.debris(fx, "spl", 7, 0, fx.c + UP * 0.8, 13, 15, K.CRYSTAL, V3(0.35, 1.1, 0.35) * (s / 2.4) * 1.5, 0.75, "Shard")(age)
		end
		return fx.c + UP * 3 * (s / 2.4), 2 * s
	end,
	impacts = function(fx)
		return { { fx.c, math.clamp(fx.outer * 1.35, 6, 24), 0 } }
	end,
}

-- Zone 10 · Seal Bearer ──────────────────────────────────────────────────────────────────────────
LATE.sealThrust = {
	attach = "The lance and its seal guard ride the caster's body through wind-up and dash; the thrust extends at the dash stop; the seal mark at the stop and both contact bursts are planted on the locked lane.",
	color = K.GOLD10,
	duration = 0.95, printTime = 0.85, impactTime = 0.7, crestTime = 0.45, travel = 0.3, sourceSize = 1.7,
	sources = function(cast)
		local body = X.rootFrame(cast)
		return if body then { body:PointToWorldSpace(V3(0.45, 0.1, -1.1) * X.castScale(cast)) } else {}
	end,
	windupGeo = function(cast, p, _now, s, q)
		local body = X.rootFrame(cast)
		if body then
			local back = ease(p / 0.6) * 0.8 * s
			X.drawLance("w" .. cast.key .. "ln", body * CFrame.new(0.45 * s, 0.1 * s, -1.1 * s + back), s, 1, q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local body = X.rootFrame(fx.cast)
		local thrust = env(age, 0.05, 0.16, 0.3) * 1.2 * s
		local frame
		if body and fx.cast.model and (body.Position - fx.c).Magnitude < fx.l + 10 then
			frame = body * CFrame.new(0.45 * s, 0.1 * s, -1.1 * s - thrust)
		else
			frame = CFrame.lookAlong(LP(fx, dashProgress(fx, age, 0.3), 0, 2.4 * s), fx.d)
		end
		local alpha = X.fadeOut(age, 0.45, 0.7)
		X.drawLance(fx.id .. "ln", frame, s, alpha, fx.q)
		local tip = frame.Position + frame.LookVector * 5.3 * s
		solid(fx.id .. "head", "Ball", CFrame.new(tip), V3(0.7, 0.7, 0.7) * s, K.SEAL_GLOW, 0.9 * alpha * X.fadeOut(age, 0.2, 0.45), K.NEON)
		if age > 0.22 then
			fx.mark = fx.mark or Vector3.new(tip.X, fx.c.Y + 0.1, tip.Z)
			local k = ease((age - 0.22) / 0.2)
			local markAlpha = X.fadeOut(age, 0.45, 0.85)
			solid(fx.id .. "seal", "Block", CFrame.lookAlong(fx.mark, fx.d) * CFrame.Angles(0, math.pi / 4, 0), V3(2.8, 0.06, 2.8) * s * (0.6 + 0.4 * k), K.SEAL_GLOW, 0.85 * markAlpha, K.NEON)
			if fx.q >= 2 then
				for i = 1, 4 do
					local angle = (i - 1) * math.pi / 2
					local dir = fx.d * math.cos(angle) + fx.r * math.sin(angle)
					solid(fx.id .. "ray" .. i, "Block", CFrame.lookAlong(fx.mark + dir * 2.2 * s * k + UP * 0.02, dir), V3(0.14 * s, 0.05, 1.4 * s), K.GOLD10, 0.85 * markAlpha, K.NEON)
				end
			end
		end
		return tip, 1.4 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.35, 0 }, { 0.92, 0.22, 1.15 } }, math.clamp(fx.w * 1.1, 4, 9))
	end,
}

LATE.twinStamps = {
	attach = "Both spread hands carry a source; each seal disc is independent: it descends over its own locked mark and stamps on the beat, holds with a glowing glyph, then lifts; the four-stud gap between the marks is never covered; each burst is planted at its own mark.",
	color = K.GOLD10,
	duration = 1.0, printTime = 0.95, impactTime = 0.75, crestTime = 0.4, lead = 0.4, sourceSize = 1.6, wake = false,
	sources = X.bothHands,
	leadPaint = function(fx, age)
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local diameter = 2 * (fx.outer - INSET) * 0.82
		local center = fx.c + UP * lerp(9, 0.35, easeIn(t))
		X.drawSeal(fx.id .. "seal", center, UP, diameter, 0.5 * fx.scale, age * 2.5, math.clamp(t / 0.15, 0, 1), fx.q)
	end,
	geo = function(fx, age)
		local diameter = 2 * (fx.outer - INSET) * 0.82
		local squash = 1 - 0.35 * env(age, 0, 0.03, 0.14)
		local lift = ease(math.clamp((age - 0.38) / 0.35, 0, 1)) * 1.2
		local thick = 0.5 * fx.scale * squash
		local alpha = X.fadeOut(age, 0.45, 0.75)
		local center = fx.c + UP * (thick * 0.5 + 0.05 + lift)
		local spin = fx.fam.lead*2.5 + ease(age/0.37)*1.73
		local spread = math.min(2 - squash, 1.14)*diameter
		X.drawSeal(fx.id .. "seal", center, UP, spread, thick, spin, alpha, fx.q)
		-- Follow the outer endpoint of the first rotating gold ray on each seal.
		local radial = V3(-math.sin(spin), 0, -math.cos(spin))
		X.headTrail(fx, age, center + UP*thick*0.55 + radial*spread*0.47, diameter*0.29, K.SEAL_GLOW)
		solid(fx.id .. "head", "Ball", CFrame.new(center + UP * 0.4), V3(1, 0.4, 1) * diameter * 0.2, K.SEAL_GLOW, 0.9 * X.fadeOut(age, 0.05, 0.3), K.NEON)
		return center + UP * 0.6, diameter * 0.45
	end,
	impacts = function(fx)
		return { { fx.c, math.clamp(fx.outer * 1.55, 5, 12), 0 } }
	end,
}

-- Zone 10 · Spire Sealkeeper ─────────────────────────────────────────────────────────────────────
function X.sealBlade(key, socket, aim, diameter, s, alpha, q)
	local center = socket + UP * diameter * 0.42
	local right = Shapes.Right(aim)
	X.cylBetween(key .. "haft", socket - UP * 0.3 * s, center, 0.22 * s, K.MARBLE, alpha, K.METAL)
	X.discAt(key .. "disc", center, right, diameter, 0.32 * s, K.GOLD10, alpha, K.METAL)
	X.discAt(key .. "glow", center, right, diameter * 0.6, 0.36 * s, K.SEAL_GLOW, 0.95 * alpha, K.NEON)
	if q >= 2 then
		X.discAt(key .. "core", center, right, diameter * 0.26, 0.4 * s, K.GOLD10, alpha, K.METAL)
	end
	return center
end

LATE.sealCleave = {
	attach = "The seal blade is held overhead in the casting hand through the wind-up; at release it slams onto the lane start and the cleave plane flies free down the locked lane's centre; the seam, the seal tiles that pop up behind the plane and three bursts are planted on the lane.",
	color = K.GOLD10,
	duration = 1.4, printTime = 1.15, impactTime = 1.0, crestTime = 0.5, travel = 0.4, sourceSize = 1.8, crestScale = 1.0,
	windupGeo = function(cast, p, _now, s, q)
		local socket = socketPosition(cast)
		if socket then
			X.sealBlade("w" .. cast.key .. "bl", socket, aimDirection(cast), 2.3 * s * (0.55 + 0.45 * ease(p / 0.5)), s, 1, q)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local diameter = 2.3 * s
		local socket = socketPosition(fx.cast) or fx.socket
		local slam = ease(age / 0.07)
		local rest = LP(fx, 0.04, 0, 0)
		X.sealBlade(fx.id .. "bl", socket:Lerp(rest + UP * 0.1, slam), fx.d, diameter, s, X.fadeOut(age, 0.3, 0.6), fx.q)
		local k = ease(math.clamp(age / 0.4, 0, 1))
		local along = lerp(0.06, tMax(fx), k)
		local height = 2.7 * s
		local plane = LP(fx, along, 0, height * 0.5)
		local alpha = X.fadeOut(age, 0.36, 0.56)
		solid(fx.id .. "head", "Block", CFrame.lookAlong(plane, fx.d), V3(0.24 * s, height, 1.3 * s), K.SEAL_GLOW, 0.88 * alpha, K.NEON)
		solid(fx.id .. "edge", "Block", CFrame.lookAlong(plane, fx.d), V3(0.08 * s, height * 1.04, 1.4 * s), WHITE, 0.95 * alpha, K.NEON)
		local a0, a1 = LP(fx, 0.04, 0, 0.07), LP(fx, along, 0, 0.07)
		local seamAlpha = X.fadeOut(age, 0.8, 1.3)
		if (a1 - a0).Magnitude > 0.4 then
			solid(fx.id .. "seam", "Block", CFrame.lookAlong((a0 + a1) * 0.5, fx.d), V3(0.7 * s, 0.06, (a1 - a0).Magnitude), K.GOLD_DEEP, 0.9 * seamAlpha, K.SMOOTH)
			solid(fx.id .. "seamg", "Block", CFrame.lookAlong((a0 + a1) * 0.5 + UP * 0.02, fx.d), V3(0.18 * s, 0.05, (a1 - a0).Magnitude * 0.96), K.GOLD10, 0.9 * X.fadeOut(age, 0.3, 0.9), K.NEON)
		end
		local spacing = math.max(3, 2.1 * s)
		local tiles = math.floor((fx.l - 2 * INSET) / spacing)
		for i = 1, math.min(tiles, if fx.q >= 2 then 14 else 7) do
			local t = (i * spacing) / fx.l
			if t <= along then
				local born = 0.4 * (t / tMax(fx))
				local u = age - born
				local pop = math.sin(math.pi * math.clamp(u / 0.6, 0, 1)) * 0.6 * s
				solid(fx.id .. "tile" .. i, "Block", CFrame.lookAlong(LP(fx, t, 0, 0.12 + pop * 0.5), fx.d) * CFrame.Angles(0, math.pi / 4, 0),
					V3(1.0, 0.25, 1.0) * s * 0.7, K.GOLD10, 0.95 * X.fadeOut(u, 0.45, 0.75), K.METAL)
			end
		end
		return LP(fx, along, 0, height), 1.6 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.33, 0.08 }, { 0.66, 0.17 }, { 0.96, 0.38, 1.1 } }, math.clamp(fx.w * 1.3, 6, 19))
	end,
}

LATE.recedingCrown = {
	attach = "A halo of gold beads circles above the caster's head through the wind-up (source at the crown); at release the crown of tines and its gold band are planted on the locked ring's outer band and recede toward, but never into, the safe centre.",
	color = K.GOLD10,
	duration = 1.15, printTime = 1.1, impactTime = 0.95, crestTime = 0.5, sourceSize = 1.9, wake = false,
	sources = function(cast)
		local top = X.headTop(cast)
		return if top then { top } else {}
	end,
	windupGeo = function(cast, p, now, s)
		local top = X.headTop(cast)
		if top then
			local aim = aimDirection(cast)
			X.beadRing("w" .. cast.key .. "halo", top + UP * 0.3 * s, aim, Shapes.Right(aim), 0.75 * s * (0.6 + 0.4 * p), 12, 0.16 * s, now * 2, K.GOLD10, 0.6 + 0.4 * p, K.NEON)
		end
	end,
	geo = function(fx, age)
		local s = fx.scale
		local radius = lerp(fx.outer - INSET - 0.8, fx.inner + INSET + 0.8, ease(math.clamp(age / 0.42, 0, 1)))
		local count = if fx.q >= 2 then 16 else 10
		local height = 1.8 * s * ease(age / 0.08) * (1 - 0.85 * ease(math.clamp((age - 0.32) / 0.32, 0, 1)))
		local alpha = X.fadeOut(age, 0.5, 0.8)
		for i = 1, count do
			local angle = (i - 1) / count * TAU
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local base = fx.c + radial * radius
			if height > 0.05 then
				X.spikeAt(fx.id .. (if i == 1 then "head" else "tine" .. i), CFrame.lookAlong(base + UP * height * 0.5, radial) * CFrame.Angles(-0.18, 0, 0),
					V3(0.42 * s, height, 0.42 * s), K.GOLD10, alpha, K.METAL)
				solid(fx.id .. "tip" .. i, "Ball", CFrame.new(base + UP * height * 0.98 - radial * height * 0.09), V3(0.24, 0.24, 0.24) * s, K.SEAL_GLOW, alpha, K.NEON)
			end
		end
		local segments = if fx.q >= 2 then 24 else 14
		for i = 1, segments do
			local angle = (i - 0.5) / segments * TAU
			local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
			local tangent = fx.r * math.cos(angle) - fx.d * math.sin(angle)
			solid(fx.id .. "band" .. i, "Block", CFrame.lookAlong(fx.c + radial * radius + UP * 0.25, tangent), V3(0.3 * s, 0.12, TAU * radius / segments * 0.8), K.SEAL_GLOW, 0.9 * alpha, K.NEON)
		end
		for i = 1, 4 do
			local angle = (i - 1) * math.pi / 2 + math.pi / 4
			X.lateCrest(fx, age, fx.c + (fx.d * math.cos(angle) + fx.r * math.sin(angle)) * radius + UP * height * 0.7, 2.2 * s, i)
		end
		return nil
	end,
	impacts = function(fx)
		local radius = lerp(fx.outer - INSET - 0.8, fx.inner + INSET + 0.8, 0.4)
		local out = {}
		for i = 0, (if fx.q >= 2 then 3 else 1) do
			local angle = i * TAU / (if fx.q >= 2 then 4 else 2)
			table.insert(out, { fx.c + (fx.d * math.cos(angle) + fx.r * math.sin(angle)) * radius, math.clamp((fx.outer - fx.inner) * 1.2, 4, 16), 0.06 + i * 0.04 })
		end
		return out
	end,
}

LATE.closingSeal = {
	attach = "The seal is held overhead in both hands through the wind-up; the stamp seal is independent: it descends over the locked mark, stamps on beat one, holds, then closes up and away; its print and burst are planted at the mark. The lane beat is closingSealLane.",
	color = K.GOLD10,
	duration = 1.2, printTime = 1.1, impactTime = 1.0, crestTime = 0.45, lead = 0.45, sourceSize = 1.9, wake = false,
	byKind = { lane = "closingSealLane" },
	windupGeo = function(cast, p, now, s, q)
		local socket = socketPosition(cast)
		if socket then
			X.drawSeal("w" .. cast.key .. "seal", socket + UP * 0.9 * s, aimDirection(cast), 2.2 * s * (0.5 + 0.5 * ease(p / 0.4)), 0.32 * s, now * 1.5, 1, q)
		end
	end,
	leadPaint = function(fx, age)
		local t = math.clamp(age / fx.fam.lead, 0, 1)
		local diameter = 2 * (fx.outer - INSET) * 0.62
		X.drawSeal(fx.id .. "seal", fx.c + UP * lerp(14, 0.45, easeIn(t)), UP, diameter, 0.8 * (fx.scale / 2.4) * 1.2, t * math.pi / 2, math.clamp(t / 0.15, 0, 1), fx.q)
	end,
	geo = function(fx, age)
		local diameter = 2 * (fx.outer - INSET) * 0.62
		local thick = 0.8 * (fx.scale / 2.4) * 1.2 * (1 - 0.3 * env(age, 0, 0.03, 0.14))
		local close = ease(math.clamp((age - 0.42) / 0.35, 0, 1))
		local center = fx.c + UP * (thick * 0.5 + 0.05 + close * diameter * 0.3)
		local normal = (UP * math.cos(close * math.pi / 2) - fx.d * math.sin(close * math.pi / 2)).Unit
		X.drawSeal(fx.id .. "seal", center, normal, diameter * (1 - 0.45 * close), thick, math.pi / 2, X.fadeOut(age, 0.5, 0.8), fx.q)
		solid(fx.id .. "head", "Ball", CFrame.new(center + UP * 0.5), V3(1, 0.4, 1) * diameter * 0.18, K.SEAL_GLOW, 0.9 * X.fadeOut(age, 0.05, 0.3), K.NEON)
		return center + UP * 0.8, diameter * 0.4
	end,
	impacts = function(fx)
		return { { fx.c, math.clamp(fx.outer * 1.3, 6, 26), 0 } }
	end,
}

LATE.closingSealLane = {
	attach = "On beat two a seal wheel leaves the caster's hand and rolls free down the lane locked along the original aim, then tips over at the far end; its chevron track and two bursts are planted on that lane.",
	color = K.GOLD10,
	duration = 1.1, printTime = 1.0, impactTime = 0.9, crestTime = 0.45, travel = 0.36, sheetRow = "closingSeal", groundLook = "groundLane",
	geo = function(fx, age)
		local s = fx.scale
		local diameter = 2.2 * s
		local k = ease(math.clamp(age / 0.36, 0, 1))
		local startT, endT = 0.04, math.max(0.05, tMax(fx) - diameter * 0.5 / fx.l)
		local along = lerp(startT, endT, k)
		local roll = (along - startT) * fx.l / (diameter * 0.5)
		local tip = ease(math.clamp((age - 0.38) / 0.25, 0, 1))
		local center = LP(fx, along, 0, lerp(diameter * 0.5, 0.25, tip))
		local axis = (fx.r * math.cos(tip * math.pi / 2) + UP * math.sin(tip * math.pi / 2)).Unit
		local alpha = X.fadeOut(age, 0.6, 0.9)
		X.discAt(fx.id .. "wheel", center, axis, diameter, 0.38 * s, K.GOLD10, alpha, K.METAL, -roll)
		X.discAt(fx.id .. "glow", center, axis, diameter * 0.62, 0.42 * s, K.SEAL_GLOW, 0.95 * alpha, K.NEON, -roll)
		local spokeDir = (fx.d * math.cos(roll) - UP * math.sin(roll))
		if tip < 0.05 then
			for i = 0, 1 do
				local dir = if i == 0 then spokeDir else spokeDir:Cross(fx.r).Unit
				solid(fx.id .. "spoke" .. i, "Block", CFrame.lookAlong(center, dir), V3(0.16 * s, 0.16 * s, diameter * 0.92), K.GOLD10, alpha, K.METAL)
			end
		end
		solid(fx.id .. "head", "Ball", CFrame.new(center), V3(0.6, 0.6, 0.6) * s, WHITE, 0.9 * X.fadeOut(age, 0.3, 0.45), K.NEON)
		return center, 1.4 * s
	end,
	impacts = function(fx)
		return X.lanePoints(fx, { { 0.45, 0.14 }, { 0.95, 0.34, 1.1 } }, math.clamp(fx.w * 1.3, 6, 19))
	end,
}

for name, fam in LATE do
	fam.name = name
	fam.late = true
	FAMILY[name] = fam
end

-- Wind-up for an authored family: the source sheet on each source point plus the move's pieces.
function X.lateWindup(cast, fam, now, p, socket, fps)
	local s = X.castScale(cast)
	local q = qualityAt(socket)
	local points = if fam.sources then fam.sources(cast) else { socket }
	if #points == 0 and cast.guardian then
		points = { socket }
	end
	local image = sheet(fam.sheetRow or fam.name, "source")
	local size = (fam.sourceSize or 2) * 1.7 * s * (0.75 + 0.45 * p)
	-- A billboard is depth-tested at its centre: sit the source just in front of the body so the posed
	-- limbs never hide its core from a player facing the caster.
	local body = X.rootFrame(cast)
	local push = if body then Vector3.new(body.LookVector.X, 0, body.LookVector.Z) * ((fam.sourcePush or 0.75) * s) else Vector3.zero
	for i, point in points do
		point += push
		if cast.guardian then
			X.iris("w" .. cast.key .. "iris" .. i, point, size * 0.92, fam, p, false)
		end
		if image then
			crestBoard("w" .. cast.key .. "b" .. i, point, size, image, cellAt(p, 1, 0, 32), 0.06, 8)
		else
			solid("w" .. cast.key .. "g" .. i, "Ball", CFrame.new(point), V3(0.6, 0.6, 0.6) * s * (0.6 + 0.6 * p), fam.color, 0.3 + 0.4 * p)
		end
	end
	if fam.windupGeo then
		fam.windupGeo(cast, p, now, s, q, fps)
	end
end

function X.lateSetup(fx, _cast, fam, fp)
	local row = fam.sheetRow or fam.name
	fx.sheets = {}
	for _, look in { "source", "ground1", "ground2", "groundLane1", "groundLane2", "impact1", "impact2" } do
		fx.sheets[look] = sheet(row, look)
	end
	fx.source = fx.sheets.source
	fx.groundLook = fam.groundLook or "ground"
	fx.print = fx.sheets[fx.groundLook .. "1"]
	fx.crestTime = fam.crestTime or 0.5
	fx.printTime = (fam.printTime or 1) * (if fx.guardian then 1.15 else 1)
	fx.impactTime = (fam.impactTime or 0.8) * (if fx.guardian then 1.1 else 1)
	fx.impactPoints = if fam.impacts then fam.impacts(fx) else impactPoints(fx)
	fx.printStep = 0
	local spread = 0
	if fp.kind == "lane" then
		local _, _, count = printTiles(fx)
		if count > 1 and fam.travel then
			fx.printStep = fam.travel / count
			spread = fx.printStep * (count - 1)
		end
	end
	local last = 0
	for _, point in fx.impactPoints do
		last = math.max(last, point[3])
	end
	fx.duration = math.max(fam.duration or 1, fx.impactTime + last, fx.printTime + spread, fx.crestTime)
end

function X.paintLate(fx, age)
	local fam = fx.fam
	local head, width
	if fam.geo then
		head, width = fam.geo(fx, age)
	end
	if head then
		if fx.guardian and fx.kind == "lane" and age < fx.strokeTime + 0.18 then
			local frame = CFrame.lookAlong(head, fx.d)
			local fade = X.fadeOut(age, fx.strokeTime * 0.72, fx.strokeTime + 0.18)
			X.performance.Front(fx, age, frame, fx.breadth, fade, X.facet)
			X.performance.Signature(fx.id.."shade", fx.cast.move, frame, fx.breadth*0.78,
				math.min(1,age/fx.strokeTime), true, fade, fx.q == 1, solid, X.spikeAt, crestBoard)
		end
		if fam.wake ~= false then
			if fx.kind == "ring" then
				X.bandWake(fx, age, width or 1.5, fam.color)
			else
				X.headTrail(fx, age, head, width or 1.5, fam.color)
			end
		end
		X.lateCrest(fx, age, head, (width or 1.5) * (fam.crestScale or 1.3))
	end
	if fx.print then
		X.latePrint(fx, age)
	else
		edgePulse(fx, age, 0.6)
	end
	if fx.sheets.impact1 then
		X.lateImpact(fx, age)
	end
end

-- ── Casts ───────────────────────────────────────────────────────────────────────────────────────

local function newCast(enemyId, seq, generation, model)
	local key = castKey(enemyId, seq)
	local cast = {
		key = key,
		enemyId = enemyId,
		seq = seq,
		generation = generation,
		model = model,
		created = os.clock(),
		released = {},
		releaseSounds = {},
		leads = {},
		fpVersion = -1,
	}
	casts[key] = cast
	return cast
end

-- Footprints: the warning snapshots (authoritative, already clipped by the server) for every
-- part index they cover; Shapes.Resolve fills any part whose warning was never seen, anchored on
-- the snapshots or, failing those, on the model's GroundFX and EnemyCastAim.
local function footprints(cast)
	local snapshot = snapshots[cast.key]
	local version = if snapshot then snapshot.version else 0
	if cast.fps and cast.fpVersion == version and cast.fpMove == cast.move then
		return cast.fps
	end
	local move = cast.move and Roster.Moves[cast.move]
	if not move then
		return nil
	end
	local byIndex = {}
	if snapshot then
		for index, snap in snapshot.byIndex do
			if cast.generation == nil or snap.generation == nil or snap.generation == cast.generation then
				byIndex[index] = snap
			end
		end
	end
	local direction, casterBase, targetBase
	for index, snap in byIndex do
		local part = move.parts[index]
		if part then
			direction = direction or snap.direction
			local d = snap.direction
			local base = snap.origin
				- Shapes.Right(d) * (part.side or 0)
				- d * ((part.forward or 0) + (if part.kind == "lane" then part.start or 0 else 0))
			if part.anchor == "target" then
				targetBase = targetBase or base
			else
				casterBase = casterBase or base
			end
		end
	end
	direction = direction or aimDirection(cast)
	casterBase = casterBase or casterFloor(cast)
	if not casterBase then
		return nil
	end
	targetBase = targetBase or targetFloor(cast, casterBase, direction)
	local resolved = Shapes.Resolve(move.parts, casterBase, targetBase, direction)
	for _, fp in resolved do
		local snap = byIndex[fp.index]
		if snap then
			fp.origin = snap.origin
			fp.direction = snap.direction
			fp.width = snap.width or fp.width
			fp.length = snap.length or fp.length
			if fp.kind == "ring" then
				fp.outer = snap.radius or fp.outer
				fp.inner = snap.inner or fp.inner
			else
				fp.radius = snap.radius or fp.radius
			end
			fp.due = snap.endsAt
		end
		if not fp.due and cast.impactAt then
			fp.due = cast.impactAt + fp.beat
		end
	end
	cast.fps, cast.fpVersion, cast.fpMove = resolved, version, cast.move
	return resolved
end

local function spawnFx(cast, fam, fp, mode, start)
	if #fxList >= MAX_FX and not frozenAt then
		local oldest = table.remove(fxList, 1)
		oldest.dead = true
		X.performance.ClearFloor(oldest)
	end
	fxSerial += 1
	local direction = fp.direction
	local fx = {
		id = "f" .. fxSerial .. ":",
		cast = cast,
		fam = fam,
		mode = mode,
		kind = fp.kind,
		index = fp.index,
		start = start,
		c = fp.origin,
		d = direction,
		r = Shapes.Right(direction),
		w = math.max(0.5, fp.width or 4),
		l = math.max(0.5, fp.length or 6),
		outer = math.max(0.5, fp.outer or fp.radius or 4),
		inner = if fp.kind == "ring" then fp.inner or 0 else 0,
		guardian = cast.guardian,
		seed = (cast.seq or 0) * 131 + fp.index * 17 + fxSerial,
		timers = {},
	}
	local center = if fp.kind == "lane" then LP(fx, 0.5, 0, 0) else fp.origin
	fx.q = qualityAt(center)
	local rig = socketPosition(cast)
	local socket = rig
	-- The taller rigs can now raise a staff above the old 16-stud fallback.
	local reach = if cast.guardian then math.max(16, (cast.model and cast.model:GetAttribute("EnemyHeight") or 14) * 1.6) else 16
	if not socket or horizontal(socket - fp.origin).Magnitude > reach - 2 or math.abs(socket.Y - fp.origin.Y) > reach then
		socket = if fp.kind == "lane" then LP(fx, 0, 0, 1.2) else fp.origin + UP * 3
	end
	fx.socket = socket
	fx.scale = X.castScale(cast)
	if mode == "lead" then
		fx.duration = fam.lead + 0.4
		-- A thrown object (canister) leaves the caster's hand even when the mark is far away.
		fx.leadFrom = if rig and (rig - fp.origin).Magnitude < 70 then rig else fp.origin - direction * 6 + UP * 3
	elseif fam.late then
		Motion.Prepare(fx, Roster.Moves[cast.move].parts[fp.index])
		X.lateSetup(fx, cast, fam, fp)
	else
		Motion.Prepare(fx, Roster.Moves[cast.move].parts[fp.index])
		fx.duration = math.max(fam.duration, fx.strokeTime + 0.18)
		fx.print = sheet(fam.name, printLook(fx))
		fx.crest = sheet(fam.name, "crest")
		fx.impact = sheet(fam.name, "impact")
		if fx.impact then
			fx.impactTime = if fx.guardian then IMPACT_TIME.guardian else IMPACT_TIME.field
			fx.impactPoints = impactPoints(fx)
			local last = fx.impactPoints[#fx.impactPoints][3]
			fx.duration = math.max(fx.duration, fx.impactTime + last)
		end
		if fx.print then
			-- The sheet spans the family's release life; lane sections chain unless the move
			-- lands along its whole length at once. Guardian prints linger as a floor scar.
			fx.printTime = if fx.guardian then math.max(fam.duration * 1.4, 0.8) else math.max(fam.duration, 0.4)
			fx.printStep = 0
			if fp.kind == "lane" then
				local _, _, count = printTiles(fx)
				if count > 1 and fam.travel ~= false then
					fx.printStep = math.min(0.18, fx.printTime * 0.24) / (count - 1)
				end
				fx.duration = math.max(fx.duration, (count - 1) * fx.printStep + fx.printTime)
			end
		end
	end
	local signal = X.signal.Kind(cast)
	if mode == "release" and signal then
		local tip = if cast.sampleAt == start and cast.error < .12 then cast.tip else nil
		X.signal.Begin(fx, signal, tip)
	end
	table.insert(fxList, fx)
	return fx
end

-- Stretch the servo's end to the revised deadline when a slow or stagger
-- extends the warning. Server time continues to run during a Studio pose hold.
local function updateSounds(now)
	for cast, voice in busySounds do
		local point = socketPosition(cast)
		local left = cast.impactAt - now
		if voice.stopped or left <= 0 or not point or not inRange(cast, point) then
			stopWindupAudio(cast)
		else
			voice.SetPosition(point)
			local sound = voice.sound
			if sound.IsLoaded and sound.TimeLength > 0 and cast.audioDue ~= cast.impactAt then
				cast.audioDue = cast.impactAt
				local length = sound.TimeLength
				sound.TimePosition = math.max(0, length - left)
				voice.SetSpeed(math.min(1, length / left))
			end
			local move = Roster.Moves[cast.move]
			if move and move.dash and left <= 0.08 and not cast.dashPlayed then
				cast.dashPlayed = true
				table.insert(cast.releaseSounds, Sound.PlayLayers({ layer(cast, "EnemyDash", point) }))
			end
		end
	end
end

local function endWindup(cast)
	if cast.windup then
		cast.windup = false
		streamStop(cast.stream)
		cast.stream = nil
		stopWindupAudio(cast)
	end
end

local function killLeads(cast)
	for index, fx in cast.leads do
		if typeof(fx) == "table" then
			fx.dead = true
		end
		cast.leads[index] = true -- never re-spawn a lead for this footprint
	end
end

local function cancelCast(key, interrupted)
	canceled[key] = os.clock()
	local cast = casts[key]
	if cast then
		cast.canceled = true
		endWindup(cast)
		killLeads(cast)
		for _, stop in cast.releaseSounds do
			stop()
		end
		table.clear(cast.releaseSounds)
		if interrupted and not cast.fizzled then
			cast.fizzled = true
			local point = socketPosition(cast)
			if point and inRange(cast, point) then
				Sound.Play("EnemyCanceled", layer(cast, "EnemyCanceled", point))
			end
		end
	end
end

local function startWindup(cast, now)
	if cast.windup or cast.windupDone or cast.canceled then
		return
	end
	if not cast.impactAt or now >= cast.impactAt then
		return
	end
	cast.windup = true
	cast.windupDone = true
	local info = modelInfo[cast.model]
	if info and info.rig then
		info.rig.wind = cast
	end
	local socket = socketPosition(cast)
	if socket and inRange(cast, socket) then
		if now - (cast.lockAt or now) < 0.3 then
			table.insert(cast.releaseSounds, Sound.PlayLayers({ layer(cast, "EnemyTell", socket) }))
		end
		local voice = Sound.StartLoop("EnemyWindup", layer(cast, "EnemyWindup", socket))
		if voice then
			voice.sound.Looped = false
			cast.windupSound = voice
			busySounds[cast] = voice
			updateSounds(now)
		end
	end
end

local function paintWindup(cast, now)
	local socket = socketPosition(cast)
	if not socket then
		return
	end
	if (cameraPosition() - socket).Magnitude > 170 then
		streamStop(cast.stream)
		cast.stream = nil
		return
	end
	local fam = familyFor(cast.move)
	local span = math.max(0.1, (cast.impactAt or now + 0.5) - (cast.lockAt or now))
	local p = math.clamp((now - (cast.lockAt or now)) / span, 0, 1)
	local mode = X.signal.Kind(cast)
	if mode then
		X.signal.Cue(cast,mode,socket,aimDirection(cast),p,X.spikeAt,lowMode(),Settings.ReduceFlashes(),now,ribbon)
		return
	end
	if X.byMove[cast.move] == X.Solar then
		local list=footprints(cast)
		X.Solar.wind(cast,list and list[1],socket,p,aimDirection(cast),lowMode(),X.shardAt,X.spikeAt,ribbon,now)
		return
	end
	if X.byMove[cast.move] == X.Rime then
		X.Rime.wind(cast,socket,p,aimDirection(cast),lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[cast.move] == X.Forge then
		local list = footprints(cast)
		X.Forge.wind(cast, list and list[1], socket, p, aimDirection(cast), lowMode(), X.facet, ribbon)
		return
	end
	if X.byMove[cast.move] == X.Vapor then
		local list = footprints(cast)
		X.Vapor.wind(cast,list and list[1],socket,p,aimDirection(cast),lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[cast.move] == X.Gild then
		X.Gild.wind(cast,socket,p,aimDirection(cast),lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[cast.move] == X.span then
		X.span.wind(cast, footprints(cast), socket, p, aimDirection(cast), lowMode(), strip, X.facet)
		return
	end
	if X.byMove[cast.move] == X.Seer then
		X.Seer.wind(cast,footprints(cast),socket,p,aimDirection(cast),lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[cast.move] == X.seal then
		X.seal.wind(cast,footprints(cast),socket,p,aimDirection(cast),lowMode(),X.facet,ribbon)
		return
	end
	if Raid.owns(cast.move) then
		local list=footprints(cast)
		Raid.wind(cast,list and list[1],socket,p,aimDirection(cast),lowMode(),solid,X.facet,ribbon)
		return
	end
	if cast.guardian then
		local aim = aimDirection(cast)
		local size = X.castScale(cast)*(1.29 + p*1.12)
		X.performance.Signature("w"..cast.key.."shade", cast.move, CFrame.lookAlong(socket, aim),
			size, p, false, math.min(1, 0.45+p), lowMode(), solid, X.spikeAt, crestBoard)
	end
	if fam.late then
		X.lateWindup(cast, fam, now, p, socket, footprints(cast))
		return
	end
	local scale = if cast.guardian then X.castScale(cast) * 1.45 else 1
	local crest = sheet(fam.name, "crest")
	if crest then
		-- Niagara anticipation (crest cells 0-7) stretched over this cast's wind-up.
		local size = scale * (if cast.guardian then 0.85 + 1.17*p else 0.91 + 1.21*p)
		local aim = aimDirection(cast)
		if cast.guardian then
			X.iris("w" .. cast.key .. "iris1", socket, scale * (1.84 + 0.52 * p), fam, p, false)
			X.facet("w" .. cast.key .. "grip", CFrame.lookAlong(socket, aim) * CFrame.Angles(-1.57, p * TAU, 0),
				V3(size * 0.31, size * 0.72, size * 0.31), fam.color, 0.32 + 0.37 * p)
		else
			X.facet("w" .. cast.key .. "grip", CFrame.lookAlong(socket, aim) * CFrame.Angles(-1.57, p * TAU, 0),
				V3(size * 0.31, size * 0.69, size * 0.31), fam.color, 0.38 + 0.35 * p)
		end
		crestBoard("w" .. cast.key .. "b", socket, size * 1.2, crest, cellAt(p, 1, 0, 8), 0.12)
		return
	end
	local glow = (0.35 + 0.45 * p) * scale
	local core = (0.15 + 0.2 * p) * scale
	solid("w" .. cast.key .. "g", "Ball", CFrame.new(socket), V3(glow, glow, glow), fam.color, 0.22 + 0.4 * p)
	solid("w" .. cast.key .. "c", "Ball", CFrame.new(socket), V3(core, core, core), WHITE, 0.3 + 0.45 * p)
	if lowMode() then
		streamStop(cast.stream)
		cast.stream = nil
	elseif cast.stream then
		cast.stream.part.CFrame = CFrame.new(socket)
	elseif not cast.streamTried then
		cast.streamTried = true
		cast.stream = streamStart(windupSparkle(fam.color), CFrame.new(socket))
	end
end

local function scheduleLeads(cast, now)
	if cast.canceled or not cast.move or X.byMove[cast.move] then
		return
	end
	local fam0 = familyFor(cast.move)
	local fps = footprints(cast)
	if not fps then
		return
	end
	for _, fp in fps do
		local fam = delegate(fam0, fp.kind)
		local due = fp.due
		if fam.lead and fam.leadPaint and due and not cast.leads[fp.index] and not cast.released[fp.beat] then
			if now >= due - fam.lead and now < due + 0.1 then
				cast.leads[fp.index] = spawnFx(cast, fam, fp, "lead", due - fam.lead)
			end
		end
	end
end

local function soundPoint(fp)
	if fp.kind == "lane" then
		return fp.origin + fp.direction * math.min((fp.length or 6) * 0.35, 8) + UP * 0.5
	end
	return fp.origin + UP * 0.5
end

local function releaseBeat(cast, requested, now, serverBeatAt, lockedParts, hits)
	local fam0, move = familyFor(cast.move)
	if not move then
		return
	end
	-- The victim may have left the mark, and its warning may already have streamed out.
	local fps = lockedParts or footprints(cast)
	if not fps then
		return
	end
	-- `beat` is seconds after the first impact (Shapes / EnemyService); fall back to the earliest
	-- beat not yet released if a payload ever carries something else.
	local beat
	for _, fp in fps do
		if typeof(requested) == "number" and math.abs(fp.beat - requested) < 0.02 then
			beat = fp.beat
			break
		end
	end
	if beat == nil then
		for _, value in Shapes.Beats(fps) do
			if not cast.released[value] then
				beat = value
				break
			end
		end
	end
	if beat == nil or cast.released[beat] then
		return
	end
	cast.released[beat] = true
	endWindup(cast)
	local sum, count = Vector3.zero, 0
	local contact
	for _, hit in hits or {} do
		local player = hit.userId and Players:GetPlayerByUserId(hit.userId)
		local body = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if body and (not contact or player == Players.LocalPlayer) then
			contact = body.Position
		end
	end
	for _, fp in fps do
		if math.abs(fp.beat - beat) < 0.02 then
			local lead = cast.leads[fp.index]
			if typeof(lead) == "table" and not frozenAt then
				lead.dead = true
			end
			cast.leads[fp.index] = true
			local due = serverBeatAt or fp.due or now
			local fx = spawnFx(cast, delegate(fam0, fp.kind), fp, "release", due)
			if not fx.signal then fx.duration = math.max(fx.duration, if cast.guardian then 0.91 else 0.58) end
			if X.byMove[cast.move] == X.Solar then
				fx.socket = socketPosition(cast) or fx.socket
				fx.duration = X.Solar.life(cast.move)
				cast.sunDirection = if fp.kind == "lane" then fp.direction else Vector3.yAxis
			elseif Raid.owns(cast.move) or X.byMove[cast.move] then
				fx.duration=move.recover
				fx.socket=socketPosition(cast) or fx.socket
			end
			if contact and Shapes.Contains(fp, contact) then
				fx.contact = contact
				contact = nil
			end
			if now - due < 0.35 then
				sum += soundPoint(fp)
				count += 1
			end
		end
	end
	if count > 0 then
		local position = sum / count
		if fam0.soundAt == "socket" then
			position = socketPosition(cast) or position
		end
		local info = modelInfo[cast.model]
		if info and info.rig then
			info.rig.pulse, info.rig.at = cast, serverBeatAt or now
			local handler = X.byMove[cast.move]
			if not Raid.owns(cast.move) and (not handler or handler == X.Solar or handler == X.seal) then
				X.performance.Beat(cast, info.rig.at, position, move, beat)
			end
		end
		local strike = strikeByMove[cast.move]
		if strike and inRange(cast, position) then
			-- One release per accepted beat, even on a miss or a multi-lane shape.
			local layers = { layer(cast, strike, position), layer(cast, "Land", position, 0.65) }
			if cast.guardian and beat == 0 and not lowMode() then
				local bass = layer(cast, "PetStepHeavy", position, 0.9)
				bass.pitch = if move.windup >= 1 then 0.56 else 0.72
				bass.rollOffMax = 65
				table.insert(layers, bass)
				if Raid.owns(cast.move) or X.signal.Kind(cast) or X.Solar.owns(cast.move) or X.span.owns(cast.move) then
					local rumble={}
					for i,cue in {"PaletteEarthImpactTail","PaletteMechImpactTail"} do
						if not Sound.Cues()[cue] then
							Sound.Register(cue,{bus="WorldSFX",library=true,volume=.53,minGap=.22})
						end
						local tail=layer(cast,cue,position,if i==1 then .92 else .65)
						tail.at=if i==1 then .035 else .125
						tail.pitch=if i==1 then .57 else .68
						tail.rollOffMax=78
						table.insert(rumble,tail)
					end
					local stop=Sound.PlayLayers(rumble)
					table.insert(cast.releaseSounds,stop)
					task.delay(math.max(0,move.recover-.055-(now-(serverBeatAt or now))),stop)
				end
			end
			if move.dash and not cast.dashPlayed then
				cast.dashPlayed = true
				table.insert(layers, layer(cast, "EnemyDash", socketPosition(cast) or position))
			end
			local stopLayers = Sound.PlayLayers(layers)
			table.insert(cast.releaseSounds, stopLayers)
			if X.signal.Kind(cast) then
				local left = (serverBeatAt or now) + move.recover - now
				task.delay(math.max(0,left-.055), stopLayers)
			end
		end
	end
end

-- ── Server events ───────────────────────────────────────────────────────────────────────────────

local function currentGeneration(model)
	return model and model.Parent and model:GetAttribute("EnemyGeneration")
end

local function onImpact(payload)
	if typeof(payload) ~= "table" or payload.enemyId == nil or payload.seq == nil then
		return
	end
	local key = castKey(payload.enemyId, payload.seq)
	if canceled[key] then
		return
	end
	local model = models[payload.enemyId]
	local generation = currentGeneration(model)
	if (model and model:GetAttribute("EnemyDefeated") == true) or (generation ~= nil and generation ~= payload.generation) then
		return
	end
	local cast = casts[key]
	if cast and cast.generation ~= nil and payload.generation ~= nil and cast.generation ~= payload.generation then
		return
	end
	if not cast then
		cast = newCast(payload.enemyId, payload.seq, payload.generation, model)
		if model then
			cast.guardian = model:GetAttribute("EnemyGuardian") == true
			cast.aim = model:GetAttribute("EnemyCastAim")
		end
	end
	cast.generation = cast.generation or payload.generation
	cast.move = payload.move or cast.move
	if not model and tostring(payload.enemyId):match("%.Guardian$") then
		cast.guardian = true
	end
	releaseBeat(cast, payload.beat, workspace:GetServerTimeNow(), payload.beatAt, payload.footprints, payload.hits)
end

local function onCanceled(payload)
	if typeof(payload) ~= "table" or payload.enemyId == nil then
		return
	end
	if payload.seq ~= nil then
		cancelCast(castKey(payload.enemyId, payload.seq), true)
	end
end

local function onDefeated(payload)
	if typeof(payload) ~= "table" or payload.enemyId == nil then
		return
	end
	for key, cast in casts do
		if cast.enemyId == payload.enemyId and (payload.generation == nil or cast.generation == payload.generation) then
			cancelCast(key)
		end
	end
end

local handlers = { Impact = onImpact, Canceled = onCanceled, Defeated = onDefeated }

-- Model attributes drive the wind-up tell; the Impact event alone drives releases.
local function syncModel(model)
	local enemyId = model:GetAttribute("EnemyId")
	if enemyId == nil then
		return
	end
	if models[enemyId] ~= model then
		models[enemyId] = model
	end
	local generation = model:GetAttribute("EnemyGeneration")
	for key, cast in casts do
		if
			cast.enemyId == enemyId
			and generation ~= nil
			and cast.generation ~= nil
			and cast.generation ~= generation
		then
			cancelCast(key)
		end
	end
	local moveKey = model:GetAttribute("EnemyCastMove")
	local seq = model:GetAttribute("EnemyCastSeq")
	local lockAt = model:GetAttribute("EnemyCastLockAt")
	local defeated = model:GetAttribute("EnemyDefeated") == true
	if moveKey and seq ~= nil and lockAt and not defeated then
		local key = castKey(enemyId, seq)
		if canceled[key] then
			return
		end
		local cast = casts[key] or newCast(enemyId, seq, generation, model)
		cast.model = model
		cast.generation = cast.generation or generation
		cast.move = moveKey
		cast.lockAt = lockAt
		cast.impactAt = model:GetAttribute("EnemyCastImpactAt") or cast.impactAt
		cast.endAt = model:GetAttribute("EnemyCastEndAt") or cast.endAt
		cast.aim = model:GetAttribute("EnemyCastAim") or cast.aim
		cast.guardian = model:GetAttribute("EnemyGuardian") == true
		startWindup(cast, workspace:GetServerTimeNow())
		-- Any other wind-up still showing on this model belongs to an older cast.
		for _, other in casts do
			if other ~= cast and other.enemyId == enemyId and X.span.owns(moveKey) and X.span.owns(other.move) and not other.canceled then
				cancelCast(other.key)
			elseif other ~= cast and other.enemyId == enemyId and other.windup then
				endWindup(other)
			end
		end
	else
		for _, cast in casts do
			if cast.enemyId == enemyId then
				endWindup(cast)
				if defeated then
					cancelCast(cast.key)
				end
			end
		end
	end
end

local WATCHED = {
	EnemyId = true,
	EnemyGeneration = true,
	EnemyCastMove = true,
	EnemyCastSeq = true,
	EnemyCastLockAt = true,
	EnemyCastImpactAt = true,
	EnemyCastEndAt = true,
	EnemyCastAim = true,
	EnemyDefeated = true,
}

local function addModel(model)
	if not model:IsA("Model") or modelInfo[model] then
		return
	end
	local info = { connections = {}, rig = X.performance.Bind(model) }
	modelInfo[model] = info
	table.insert(
		info.connections,
		model.AttributeChanged:Connect(function(name)
			if WATCHED[name] then
				syncModel(model)
			end
		end)
	)
	syncModel(model)
end

local function removeModel(model)
	local info = modelInfo[model]
	if not info then
		return
	end
	for _, connection in info.connections do
		connection:Disconnect()
	end
	modelInfo[model] = nil
	for enemyId, other in models do
		if other == model then
			models[enemyId] = nil
		end
	end
	for _, cast in casts do
		if cast.model == model then
			if X.signal.Kind(cast) or X.Solar.owns(cast.move) then cancelCast(cast.key) end
			endWindup(cast)
			cast.model = nil
		end
	end
end

local function readWarning(part)
	local enemyId = part:GetAttribute("WarningEnemyId")
	local seq = part:GetAttribute("WarningCastSeq")
	if enemyId == nil or seq == nil then
		return false
	end
	local key = castKey(enemyId, seq)
	local origin = part:GetAttribute("WarningOrigin")
	if typeof(origin) ~= "Vector3" then
		return true
	end
	if X.seal.owns(part:GetAttribute("WarningMove")) then X.seal.rim(part) end
	local shape = part:GetAttribute("WarningShape")
	local direction = part:GetAttribute("WarningDirection")
	direction = if typeof(direction) == "Vector3" then horizontal(direction) else Vector3.zero
	direction = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.new(0, 0, -1)
	local snapshot = snapshots[key]
	if not snapshot then
		snapshot = { version = 0, byIndex = {}, created = os.clock() }
		snapshots[key] = snapshot
	end
	local index = part:GetAttribute("WarningIndex")
	if typeof(index) ~= "number" then
		index = 1
		while snapshot.byIndex[index] do
			index += 1
		end
	end
	snapshot.byIndex[index] = {
		kind = if shape == "Lane" then "lane" elseif shape == "Ring" then "ring" else "disc",
		origin = origin,
		direction = direction,
		width = part:GetAttribute("WarningWidth"),
		length = part:GetAttribute("WarningLength"),
		radius = part:GetAttribute("WarningRadius"),
		inner = part:GetAttribute("WarningInner"),
		beat = part:GetAttribute("WarningBeat") or 0,
		endsAt = part:GetAttribute("WarningEndsAt"),
		generation = part:GetAttribute("WarningGeneration"),
	}
	snapshot.version += 1
	local cast = casts[key]
	if not cast and not canceled[key] then
		cast = newCast(enemyId, seq, part:GetAttribute("WarningGeneration"), models[enemyId])
	end
	if cast and not cast.move then
		cast.move = part:GetAttribute("WarningMove")
	end
	return true
end

local function addWarning(part)
	if not part:IsA("BasePart") then
		return
	end
	if readWarning(part) then
		return
	end
	-- Attributes can trail the tag on replication; read once they arrive.
	local connection
	connection = part.AttributeChanged:Connect(function(name)
		if name == "WarningCastSeq" or name == "WarningEnemyId" or name == "WarningOrigin" then
			if readWarning(part) then
				connection:Disconnect()
			end
		end
	end)
	task.delay(3, function()
		connection:Disconnect()
	end)
end

-- ── Frame ───────────────────────────────────────────────────────────────────────────────────────

local function paintFx(fx, age)
	local fam = fx.fam
	if fx.mode == "lead" then
		fam.leadPaint(fx, age)
		return
	end
	if X.byMove[fx.cast.move] == X.Solar then
		X.Solar.release(fx,age,lowMode(),X.shardAt,X.spikeAt,ribbon,printPlane)
		X.performance.Contact(fx,age,crestBoard,X.spikeAt)
		return
	end
	if X.byMove[fx.cast.move] == X.Rime then
		X.Rime.release(fx,age,lowMode(),X.facet,X.headTrail,ribbon)
		X.performance.Contact(fx, age, crestBoard, X.spikeAt)
		return
	end
	if X.byMove[fx.cast.move] == X.Forge then
		if fx.print then
			fx.printStep = 0
			paintPrint(fx, age, fx.print)
		end
		X.Forge.release(fx, age, lowMode(), X.facet, ribbon)
		X.performance.Contact(fx, age, crestBoard, X.spikeAt)
		return
	end
	if X.byMove[fx.cast.move] == X.Vapor then
		X.Vapor.release(fx,age,lowMode(),X.facet,ribbon,socketPosition(fx.cast))
		return
	end
	if X.byMove[fx.cast.move] == X.Gild then
		X.Gild.release(fx,age,lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[fx.cast.move] == X.span then
		X.span.release(fx, age, lowMode(), strip, X.facet, arc)
		if fx.contact then X.performance.Contact(fx, age, crestBoard, X.spikeAt) end
		return
	end
	if X.byMove[fx.cast.move] == X.Seer then
		X.Seer.release(fx,age,lowMode(),X.facet,ribbon)
		return
	end
	if X.byMove[fx.cast.move] == X.seal then
		X.seal.release(fx,age,lowMode(),X.facet,ribbon,X.headTrail)
		return
	end
	if Raid.owns(fx.cast.move) then
		Raid.release(fx,age,lowMode(),solid,X.facet,crestBoard,X.headTrail,ribbon)
		X.performance.Contact(fx, age, crestBoard, X.spikeAt)
		return
	end
	if fx.signal then
		X.signal.Draw(fx, age, X.spikeAt, crestBoard, X.headTrail, paintPrint, Settings.ReduceFlashes(),ribbon,lowMode())
		return
	end
	X.performance.Floor(fx, age, crestBoard)
	X.performance.Contact(fx, age, crestBoard, X.spikeAt)
	if fx.guardian then
		local tip = X.performance.Plant(fx, age, X.facet, X.stepAngle, X.edgeLight, X.spikeAt, crestBoard, solid)
		if tip and fam.late and fam.wake == false then
			if fx.kind == "ring" then
				local delta = tip - fx.c
				local angle = math.atan2(delta:Dot(fx.r), delta:Dot(fx.d))
				local prior = fx.lastTipAngle or angle
				local sweep = (angle - prior + math.pi) % TAU - math.pi
				fx.lastTipAngle = angle
				if math.abs(sweep) > 0.001 then
					arc(fx.id .. "wake1/", fx.c + UP * delta.Y, fx.d, fx.r, UP, horizontal(delta).Magnitude,
						angle - sweep, angle, 3, 0.08, 0.6, fam.color, 0.58, true)
				end
			else
				X.headTrail(fx, age, tip, 2.6, fam.color)
			end
		end
		if age < 0.48 and fx.impactPoints then
			local point = fx.impactPoints[1]
			local limit = if fx.kind == "lane" then fx.w - 1.1 elseif fx.kind == "ring" then fx.outer - fx.inner - 1.1 else fx.outer * 1.55
			local diameter = math.min(limit, point[2])
			X.iris(fx.id .. "iris", point[1] + UP * (diameter * 0.41), diameter, fam, age / 0.48, true)
		end
	end
	if fam.late then
		X.paintLate(fx, age)
		return
	end
	paintMotion(fx, age)
	if fx.impact then
		paintImpact(fx, age)
	end
	if fx.print then
		paintPrint(fx, age, fx.print)
		local carrier = CARRIER[fam.name]
		if fx.q >= 2 and carrier then
			carrier(fx, age)
		end
		return
	end
	if not fx.started then
		fx.started = true
		if fx.q >= 2 and fam.start then
			fam.start(fx)
		end
	end
	if fx.q >= 2 and fam.paint then
		fam.paint(fx, age)
		edgePulse(fx, age, 0.4)
	else
		edgePulse(fx, age, 0.7)
	end
end

local queuedTemplates = {}
local queuedImages = {}
local function warmNearbyArt()
	local eye = cameraPosition()
	local images = {}
	for _, model in models do
		local key = model:GetAttribute("EnemyTemplate")
		local rig = model.PrimaryPart
		local template = key and Roster.Templates[key]
		if template and not queuedTemplates[key] and rig and (rig.Position - eye).Magnitude < 150 then
			queuedTemplates[key] = true
			for _, moveKey in template.moves do
				local fam = familyFor(moveKey)
				for _, part in Roster.Moves[moveKey].parts do
					local name = delegate(fam, part.kind).name
					local row = EnemyCastFx.Textures[name]
					for look in (row and row.files) or {} do
						local id = sheet(name, look)
						if id and not queuedImages[id] then
							queuedImages[id] = true
							local image = Instance.new("ImageLabel")
							image.Image = id
							table.insert(images, image)
						end
					end
				end
			end
		end
	end
	if #images > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(images)
			end)
			for _, image in images do
				image:Destroy()
			end
		end)
	end
end

local function sweep(clock)
	warmNearbyArt()
	for key, cast in casts do
		if not cast.windup and clock - cast.created > 15 and not frozenAt then
			casts[key] = nil
		end
	end
	for key, snapshot in snapshots do
		if clock - snapshot.created > 15 then
			snapshots[key] = nil
		end
	end
	for key, at in canceled do
		if clock - at > 30 then
			canceled[key] = nil
		end
	end
end

local function render()
	frameId += 1
	Raid.begin()
	X.signal.Reset()
	X.Solar.begin()
	X.Rime.begin()
	X.Forge.begin()
	X.Vapor.begin()
	X.Gild.begin()
	X.span.begin()
	X.Seer.begin()
	X.seal.begin()
	if RunService:IsStudio() then
		local hold = workspace:GetAttribute("EnemyFxFrozenAt")
		frozenAt = if type(hold) == "number" then hold else nil
		if frozenAt ~= pinnedFor then
			pinWarnings(frozenAt)
		end
		-- While held, only the pinned copies show; live warnings from later casts stay hidden locally.
		if frozenAt or hidWarnings then
			for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = if frozenAt then 1 else 0
				end
				for _, item in part:GetDescendants() do
					if item:IsA("BasePart") then
						item.LocalTransparencyModifier = if frozenAt then 1 else 0
					end
				end
			end
			hidWarnings = frozenAt ~= nil
		end
		-- Review camera for Studio captures: holds the view at a fixed combat-distance frame.
		local view = workspace:GetAttribute("EnemyFxCamera")
		local camera = workspace.CurrentCamera
		if typeof(view) == "CFrame" and camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = view
			camera.FieldOfView = 70
		end
	end
	local now = frozenAt or workspace:GetServerTimeNow()
	local clock = os.clock()
	for _, cast in casts do
		local handler = X.byMove[cast.move]
		if not cast.canceled and (
			(handler == X.Vapor and not cast.preview and X.Vapor.retired(cast))
			or (handler ~= X.Vapor and (handler or Raid.owns(cast.move) or X.signal.Kind(cast))
				and cast.model and Raid.retired(cast.model))
		) then
			cancelCast(cast.key)
		end
		local held = frozenAt ~= nil and not cast.canceled and cast.lockAt ~= nil and cast.impactAt ~= nil
			and frozenAt >= cast.lockAt and frozenAt < cast.impactAt
		if held then
			paintWindup(cast, now)
		elseif cast.windup and not frozenAt then
			if cast.canceled or (cast.impactAt and now > cast.impactAt + 0.6) then
				endWindup(cast)
			else
				paintWindup(cast, now)
			end
		end
		if cast.impactAt and not cast.canceled and now < (cast.endAt or cast.impactAt) + 0.2 then
			scheduleLeads(cast, now)
		end
	end
	local index = 1
	while index <= #fxList do
		local fx = fxList[index]
		local age = now - fx.start
		if fx.dead or age > fx.duration or fx.cast.canceled then
			X.performance.ClearFloor(fx)
			table.remove(fxList, index)
		else
			if age >= 0 then
				local ok, err = pcall(paintFx, fx, age)
				if not ok then
					fx.dead = true
					if not warned[fx.fam.name] then
						warned[fx.fam.name] = true
						warn("[EnemyCastFx] " .. tostring(fx.fam.name) .. ": " .. tostring(err))
					end
				end
			end
			index += 1
		end
	end
	local eye, reduced = cameraPosition(), lowMode()
	for model, info in modelInfo do
		X.performance.Mantle(model, info.rig, now, eye, reduced, crestBoard, X.spikeAt)
	end
	Raid.finish()
	X.signal.Finish()
	X.Solar.finish()
	X.Rime.finish()
	X.Forge.finish()
	X.Vapor.finish(now, reduced, ribbon)
	X.Gild.finish()
	X.span.finish()
	X.Seer.finish()
	X.seal.finish()
	finishFrame()
	updateHosts(clock)
	updateSounds(workspace:GetServerTimeNow())
	if clock - lastSweep > 1 then
		lastSweep = clock
		sweep(clock)
	end
end

local function preload()
	X.performance.Warm()
	task.spawn(function()
		local assets = { TEX_SPARK, TEX_SMOKE, TEX_FIRE, TEX_EMBER, sheet("guardianIris", "crest") }
		for _, image in X.performance.Sheets do
			table.insert(assets, image)
		end
		for _,family in {"signalBeam", "lampFlash", "brassRipple"} do
			for _,look in {"crest","ground","impact"} do
				local image = sheet(family,look)
				if image then table.insert(assets,image) end
			end
		end
		local names = { "EnemyTell", "EnemyWindup", "EnemyDash", "EnemyCanceled", "Land", "PetStepHeavy" }
		for _, zone in Roster.Zones do
			table.insert(names, "EnemyStrikeZone" .. zone.index)
		end
		Sound.Preload(names, assets)
	end)
	-- Authored zone 8–10 shapes as EditableMeshes: a faceted star shard (elongated octahedron) and a
	-- four-sided spike (crown tine, lance tip). Vertices are centred on the origin, because a MeshPart
	-- made from an EditableMesh renders about the editable's origin. Each face is wound both ways so it
	-- reads from either side; every face has its own vertices so the facets shade flat.
	task.spawn(function()
		local shapes = {
			Shard = {
				verts = { V3(0, 0.5, 0), V3(0, -0.5, 0), V3(0.5, 0.06, 0), V3(0, 0.06, 0.5), V3(-0.5, 0.06, 0), V3(0, 0.06, -0.5) },
				tris = { { 1, 3, 4 }, { 1, 4, 5 }, { 1, 5, 6 }, { 1, 6, 3 }, { 2, 4, 3 }, { 2, 5, 4 }, { 2, 6, 5 }, { 2, 3, 6 } },
			},
			Spike = {
				verts = { V3(0, 0.5, 0), V3(0.5, -0.5, 0.5), V3(-0.5, -0.5, 0.5), V3(-0.5, -0.5, -0.5), V3(0.5, -0.5, -0.5) },
				tris = { { 1, 2, 3 }, { 1, 3, 4 }, { 1, 4, 5 }, { 1, 5, 2 }, { 2, 4, 3 }, { 2, 5, 4 } },
			},
		}
		for kind, shape in shapes do
			local ok, err = pcall(function()
				local editable = AssetService:CreateEditableMesh()
				for _, tri in shape.tris do
					for _, order in { { 1, 2, 3 }, { 1, 3, 2 } } do
						local ids = {}
						for i, corner in order do
							ids[i] = editable:AddVertex(shape.verts[tri[corner]])
						end
						editable:AddTriangle(ids[1], ids[2], ids[3])
					end
				end
				-- The whole pool shares this immutable shape. Release the growable
				-- buffer so other systems (especially pack opening) can build meshes.
				local fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(editable), { FixedSize = true })
				editable:Destroy()
				assert(fixed, "No mesh budget")
				local content = Content.fromObject(fixed)
				for _ = 1, LIMITS[kind] do
					local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
					part.Name = "EnemyCast" .. kind
					part.Anchored = true
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
					part.CastShadow = false
					part.Locked = true
					part.Transparency = 1
					part.Material = Enum.Material.Neon
					part.CFrame = PARK
					part.Parent = root()
					table.insert(meshStock[kind], part)
				end
			end)
			meshReady[kind] = ok and #meshStock[kind] > 0
			if not ok then
				warn("[EnemyCastFx] " .. kind .. " mesh unavailable, using block fallback: " .. tostring(err))
			end
		end
	end)
end

-- ── Public ──────────────────────────────────────────────────────────────────────────────────────

function EnemyCastFx.Init() end

function EnemyCastFx.Start()
	if started then
		return
	end
	started = true
	root()
	preload()
	CollectionService:GetInstanceAddedSignal("BatEnemy"):Connect(addModel)
	CollectionService:GetInstanceRemovedSignal("BatEnemy"):Connect(removeModel)
	for _, model in CollectionService:GetTagged("BatEnemy") do
		addModel(model)
	end
	CollectionService:GetInstanceAddedSignal("EchowingCombatWarning"):Connect(addWarning)
	for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
		addWarning(part)
	end
	RunService:BindToRenderStep("GuardianImpactCamera", Enum.RenderPriority.Camera.Value + 2, X.performance.Camera)
	RunService:BindToRenderStep("EnemyCastFx", Enum.RenderPriority.Character.Value + 5, render)
	if RunService:IsStudio() then
		-- Studio tooling reaches this running instance (a require from another context gets a fresh copy).
		local studio = Instance.new("BindableFunction")
		studio.Name = "EnemyCastFxStudio"
		studio.OnInvoke = function(command, ...)
			if command == "debug" then
				return EnemyCastFx.Debug(...)
			elseif command == "freeze" then
				return EnemyCastFx.Freeze(...)
			elseif command == "preview" then
				return EnemyCastFx.Preview(...)
			elseif command == "cancel" then
				return EnemyCastFx.CancelPreview(...)
			end
			return nil
		end
		studio.Parent = script
	end
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EnemyNet")
		local remote = net:WaitForChild("EnemyFX")
		remote.OnClientEvent:Connect(function(kind, payload)
			local handler = handlers[kind]
			if handler then
				handler(payload)
			end
		end)
	end)
end

-- Studio only: live counts and the implemented family list.
function EnemyCastFx.Debug(key)
	if not RunService:IsStudio() then
		return nil
	end
	if key then
		local cast = casts[key]
		local result = { parts = {}, windup = false, canceled = cast and cast.canceled == true }
		local source = registry["w" .. key .. "b"] or registry["w" .. key .. "b1"]
		result.windup = source ~= nil and source.gui.Enabled and source.label.IsLoaded
		local iris = registry["w" .. key .. "iris1"]
		result.iris = iris ~= nil and iris.gui.Enabled and iris.label.IsLoaded
		for _, fx in fxList do
			if fx.cast == cast and fx.mode == "release" then
				local head = registry[fx.id .. "head"]
				local crest = registry[fx.id .. "crest"] or registry[fx.id .. "crest1"]
				local flash = registry[fx.id .. "iris"]
				local print = registry[fx.id .. (if fx.kind == "lane" then "p0" else "p")]
				local impact = registry[fx.id .. "impact1"]
				local pieces = 0
				for rkey, entry in registry do
					if entry.part and not entry.gui and string.sub(rkey, 1, #fx.id) == fx.id then
						pieces += 1
					end
				end
				result.parts[fx.index] = {
					family = fx.fam.name,
					iris = flash ~= nil and flash.gui.Enabled and flash.label.IsLoaded,
					facet = registry[fx.id .. "facet1"] ~= nil or registry[fx.id .. "facet1a"] ~= nil,
					head = head ~= nil and head.part.Transparency < 0.98,
					wake = registry[fx.id .. "wake1/1"] ~= nil,
					crest = crest ~= nil and crest.gui.Enabled and crest.label.IsLoaded,
					ground = print ~= nil and print.gui.Enabled and print.label.IsLoaded,
					impact = impact ~= nil and impact.gui.Enabled and impact.label.IsLoaded,
					geometry = pieces,
					quality = fx.q,
				}
			end
		end
		return result
	end
	local castCount, windups, snapshotCount = 0, 0, 0
	for _, cast in casts do
		castCount += 1
		windups += if cast.windup then 1 else 0
	end
	for _ in snapshots do
		snapshotCount += 1
	end
	local releases, leads = 0, 0
	for _, fx in fxList do
		if fx.mode == "lead" then
			leads += 1
		else
			releases += 1
		end
	end
	local drawn = { Beam = 0, Block = 0, Ball = 0, Cylinder = 0, Wedge = 0, Shard = 0, Spike = 0 }
	for _, entry in registry do
		drawn[entry.kind] = (drawn[entry.kind] or 0) + 1
	end
	local streams = 0
	for _, host in busyHosts do
		streams += if host.streaming then 1 else 0
	end
	local live = 0
	local clock = os.clock()
	for _, row in particles do
		live += if row.expires > clock then row.n else 0
	end
	local families, missing = {}, {}
	for name in FAMILY do
		table.insert(families, name)
	end
	table.sort(families)
	for moveKey, move in Roster.Moves do
		if not FAMILY[move.fx] or not Motion.Profiles[move.fx] then
			table.insert(missing, moveKey .. " -> " .. tostring(move.fx))
		end
	end
	table.sort(missing)
	local sheetsBound, sheetsOpen = {}, {}
	for _, name in families do
		local fam = FAMILY[name]
		local row = fam.sheetRow or name
		if sheet(row, "ground") or sheet(row, (fam.groundLook or "ground") .. "1") then
			table.insert(sheetsBound, name .. (if sheet(row, if fam.late then "source" else "crest") then "" else " (no crest)"))
		else
			table.insert(sheetsOpen, name)
		end
	end
	return {
		sheetsBound = sheetsBound,
		sheetsOpen = sheetsOpen,
		localSheets = workspace:GetAttribute("EnemyVfxLocalSheets") == true,
		casts = castCount,
		windups = windups,
		snapshots = snapshotCount,
		releases = releases,
		leads = leads,
		drawn = drawn,
		emitterHosts = #busyHosts,
		windupStreams = streams,
		particles = live,
		sounds = (function()
			local n = 0
			for _ in busySounds do
				n += 1
			end
			return n
		end)(),
		pooled = table.clone(counts),
		limits = table.clone(LIMITS),
		lowEffects = lowMode(),
		meshReady = table.clone(meshReady),
		families = families,
		familyCount = #families,
		missing = missing,
	}
end

-- Studio only: play one move through the normal footprint/release path without a server actor.
-- casterFloor and aim are required; targetFloor defaults to 10 studs along the aim.
function EnemyCastFx.Preview(moveKey, floor, aim, target, guardian)
	if not RunService:IsStudio() then
		return nil
	end
	local move = Roster.Moves[moveKey]
	assert(move, "unknown move " .. tostring(moveKey))
	if not started then
		EnemyCastFx.Start()
	end
	previewSerial += 1
	local now = workspace:GetServerTimeNow()
	local direction = horizontal(aim)
	direction = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.new(0, 0, -1)
	local cast = newCast("Preview", previewSerial, 0, nil)
	cast.move = moveKey
	cast.aim = direction
	cast.fakeFloor = floor
	cast.fakeSocket = floor + UP * 3 + direction * 1.2
	cast.fakeTarget = target or (floor + direction * 10)
	cast.guardian = guardian == true
	cast.lockAt = now
	cast.impactAt = now + move.windup
	local fps = Shapes.Resolve(move.parts, floor, target or (floor + direction * 10), direction)
	local beats = Shapes.Beats(fps)
	cast.endAt = cast.impactAt + beats[#beats]
	startWindup(cast, now)
	for _, beat in beats do
		task.delay(move.windup + beat, function()
			if not cast.canceled then
				releaseBeat(cast, beat, workspace:GetServerTimeNow())
			end
		end)
	end
	return cast.key
end

-- Studio only: hold every cast effect and enemy pose at server time `at` (nil resumes), so a capture
-- shows one exact stage of a live cast. The warning parts present at that moment are pinned as untagged
-- copies (the server removes the real ones on the beat), and EnemyAnimator reads the same hold.
function EnemyCastFx.Freeze(at)
	if not RunService:IsStudio() then
		return nil
	end
	frozenAt = at
	workspace:SetAttribute("EnemyFxFrozenAt", at)
	return pinWarnings(at)
end

-- Studio only: cancel a preview (or any cast key) the same way an EnemyFX "Canceled" does.
function EnemyCastFx.CancelPreview(key)
	if RunService:IsStudio() and key then
		cancelCast(key, true)
	end
end

return EnemyCastFx
