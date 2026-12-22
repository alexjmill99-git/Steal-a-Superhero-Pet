--!strict
-- AbilityFlipbookPlayer: plays the shared Niagara effect libraries (src/shared/Vfx/AbilityLibrary.luau) through
-- ParticleEmitter flipbooks and Beams. Package 4 of the pet ability overhaul
-- (reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md).
--
--   local h = AbilityFlipbookPlayer.Burst(library, effect, { at, count, size, color, lifetime, velocity, quality, ... })
--   local b = AbilityFlipbookPlayer.Beam(library, effect, attachment0, attachment1, { width, textureSpeed, quality, ... })
--   AbilityFlipbookPlayer.Stop(h)
--
-- Each library effect is one Niagara simulation baked into separate passes that register exactly:
--   dark      alpha blended, LightEmission 0 (smoke, soot, studded brick; law 5), drawn first
--   emissive  the tintable body, LightEmission 1
--   core      the white-hot core of Energy effects, LightEmission 1, untinted, drawn last
-- When the caller passes
-- a speciesId, play only for migrated species (AbilityKits.IsMigrated) or the Studio fixture T00.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")

local Library = require(ReplicatedStorage.Shared.Vfx.AbilityLibrary)

local Player = {}

export type Quality = "Full" | "Reduced"

export type BurstOptions = {
	at: Vector3 | CFrame | Attachment | BasePart | (() -> CFrame),
	count: number?, -- particles per pass (default 1: one particle carries the whole simulation)
	size: number?, -- studs across the full baked cell (default: the manifest's studs)
	color: Color3 | { emissive: Color3?, core: Color3?, dark: Color3? }?, -- tint per pass (core stays white)
	lifetime: number?, -- seconds for the whole bake (default: the simulated duration)
	velocity: Vector3?, -- drift applied to every particle (studs/s)
	spread: number?, -- scatter radius in studs when count > 1
	direction: Vector3?, -- travel direction for directional bakes (SpeedCone, RubbleSpray, FissureLine ...)
	flat: boolean?, -- lay the bake on the ground (default: true for top-view bakes)
	passes: { string }?, -- subset of { "dark", "emissive", "core" }
	brightness: number?, -- ParticleEmitter.Brightness for the emissive and core passes (default 1.6)
	sizeCurve: { { number } }?, -- size over lifetime: { { t, scale }, ... } with t in 0..1 (default constant)
	streak: boolean?, -- VelocityParallel: the particle travels along opts.velocity, baked +U along it
	roll: number?, -- streak only: extra Rotation in degrees (default 0)
	quality: Quality?,
	castId: any?,
	speciesId: string?,
	loopFor: number?, -- loop bakes (ChargeOrb, ArcCrawl): seconds to hold before the handle ends itself
}

-- A soft hero's body (design "Hard and soft heroes"): flipbook particles emitted through a box over time.
export type VolumeOptions = {
	at: Vector3 | CFrame, -- the box centre (upright; a CFrame's rotation turns the box)
	box: Vector3, -- emission box in studs
	size: number, -- studs across one particle's baked cell
	rate: number, -- particles per second per pass (halved at Reduced); 0 for a volume fed by VolumePuff
	reserve: number?, -- particles expected alive when fed by VolumePuff (counted against the cast budget)
	lifetime: number?, -- seconds per particle (default: the simulated duration)
	color: Color3 | { emissive: Color3?, core: Color3?, dark: Color3? }?,
	passes: { string }?,
	brightness: number?,
	sizeCurve: { { number } }?,
	alpha: number?, -- 0..1 opacity of every particle (default 1; the bake carries its own fade)
	rise: number?, -- upward drift in studs/s
	drag: number?,
	spin: number?, -- largest turn rate in degrees/s, either way (default 20)
	locked: boolean?, -- particles ride with the box (a body that travels); default: they stay where they were born
	hero: boolean?, -- this volume carries the move's silhouette: the gate counts it toward hero height
	quality: Quality?,
	castId: any?,
	speciesId: string?,
}

export type BeamOptions = {
	width: number?,
	textureSpeed: number?,
	textureLength: number?,
	color: Color3 | { emissive: Color3?, core: Color3?, dark: Color3? }?,
	segments: number?,
	curveSize0: number?,
	curveSize1: number?,
	flicker: number?, -- variant swaps per second for multi-variant strips (BoltStrip), default 20
	quality: Quality?,
	castId: any?,
	speciesId: string?,
	duration: number?, -- auto stop after this many seconds
}

-- Per-cast budget (pet-ability-overhaul.md "Per-cast budget").
local BUDGET = {
	Full = { emitters = 24, particles = 600, particlesMobile = 200, beams = 40 },
	Reduced = { emitters = 8, particles = 250, particlesMobile = 90, beams = 14 },
}
-- Engine cap per emitter (particles per second).
local EMIT_PER_SECOND = { desktop = 400, mobile = 100 }
local PASS_ORDER = { "dark", "emissive", "core" }
local PASS_Z = { dark = 0, emissive = 0.6, core = 1.2 }
local DEFAULT_BRIGHTNESS = 1.6
local FOLDER_NAME = "AbilityFlipbookFx"
local GRID = {
	[2] = Enum.ParticleFlipbookLayout.Grid2x2,
	[4] = Enum.ParticleFlipbookLayout.Grid4x4,
	[8] = Enum.ParticleFlipbookLayout.Grid8x8,
}

type Pass = { textureId: string, grid: number, frames: number, lifetime: number, cellSize: number }

type Handle = {
	kind: "burst" | "beam" | "volume",
	library: string,
	effect: string,
	castId: any,
	quality: Quality,
	emitters: { ParticleEmitter },
	beams: { Beam },
	holder: Part?,
	follow: (() -> CFrame)?,
	particles: number,
	endsAt: number,
	stopped: boolean,
	dropped: { string },
	variants: { [Beam]: { string } }?,
	flickerRate: number?,
	nextFlick: number?,
	flickIndex: number?,
	rate: number?, -- volume: particles per second per pass
	owed: number?, -- volume: fractional particles carried to the next frame
	particleLife: number?,
}

local folder: Folder? = nil
local emitterPool: { [string]: { ParticleEmitter } } = {}
local holderPool: { Part } = {}
local beamPool: { Beam } = {}
local live: { [Handle]: boolean } = {}
local casts: { [any]: { emitters: number, particles: number, beams: number } } = {}
local emitterLoad: { [ParticleEmitter]: { t: number, n: number } } = {}
local preloaded: { [string]: boolean } = {}
local heartbeat: RBXScriptConnection? = nil

-- Gating ----------------------------------------------------------------------------------------------

local kitsModule: any = false
local function abilityKits(): any
	if kitsModule == false then
		kitsModule = nil
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local pets = shared and shared:FindFirstChild("Pets")
		local kits = pets and pets:FindFirstChild("AbilityKits")
		if kits and kits:IsA("ModuleScript") then
			local ok, result = pcall(require, kits)
			kitsModule = ok and result or nil
		end
	end
	return kitsModule
end

function Player.Enabled(speciesId: string?): boolean
	if speciesId == nil then
		return true
	end
	if speciesId == "T00" then
		return RunService:IsStudio()
	end
	local kits = abilityKits()
	return kits ~= nil and type(kits.IsMigrated) == "function" and kits.IsMigrated(speciesId) == true
end

-- Quality and budget ------------------------------------------------------------------------------------

local function isMobile(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local castDirector: any = false
local function resolveQuality(quality: Quality?, castId: any): Quality
	if quality == "Full" or quality == "Reduced" then
		return quality
	end
	if castDirector == false then
		castDirector = nil
		local module = script.Parent:FindFirstChild("CastDirector")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			castDirector = ok and result or nil
		end
	end
	if castDirector and castId ~= nil and type(castDirector.Quality) == "function" then
		local ok, q = pcall(castDirector.Quality, castId)
		if ok and (q == "Full" or q == "Reduced") then
			return q
		end
	end
	local player = Players.LocalPlayer
	if player and (player:GetAttribute("ReducedEffects") == true or player:GetAttribute("EffectsQuality") == "Low") then
		return "Reduced"
	end
	return "Full"
end

local function bucket(castId: any)
	local key = if castId == nil then "_" else castId
	local b = casts[key]
	if not b then
		b = { emitters = 0, particles = 0, beams = 0 }
		casts[key] = b
	end
	return b, key
end

local function particleCap(quality: Quality): number
	local caps = BUDGET[quality]
	return if isMobile() then caps.particlesMobile else caps.particles
end

-- Returns how many particles this emitter may still emit within the rolling second.
local function emitAllowance(emitter: ParticleEmitter, wanted: number): number
	local cap = if isMobile() then EMIT_PER_SECOND.mobile else EMIT_PER_SECOND.desktop
	local now = os.clock()
	local load = emitterLoad[emitter]
	if not load or now - load.t >= 1 then
		load = { t = now, n = 0 }
		emitterLoad[emitter] = load
	end
	local allowed = math.clamp(cap - load.n, 0, wanted)
	load.n += allowed
	return allowed
end

-- Instances -----------------------------------------------------------------------------------------------

local function fxFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = workspace:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = FOLDER_NAME
	f.Parent = workspace
	folder = f
	return f
end

local function acquireHolder(): Part
	local part = table.remove(holderPool)
	if not part then
		local p = Instance.new("Part")
		p.Name = "FlipbookHolder"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		local origin = Instance.new("Attachment")
		origin.Name = "Origin"
		origin.Parent = p
		part = p
	end
	return part :: Part
end

local function releaseHolder(part: Part)
	part.Parent = nil
	part:SetAttribute("HeroVolume", nil)
	if #holderPool < 48 then
		table.insert(holderPool, part)
	else
		part:Destroy()
	end
end

local function acquireEmitter(textureId: string): ParticleEmitter
	local list = emitterPool[textureId]
	local emitter = list and table.remove(list)
	if not emitter then
		local e = Instance.new("ParticleEmitter")
		e.Name = "Flipbook"
		e.Enabled = false
		e.Rate = 0
		e.Texture = textureId
		emitter = e
	end
	return emitter :: ParticleEmitter
end

local function releaseEmitter(emitter: ParticleEmitter)
	emitter:Clear()
	emitter.Parent = nil
	local list = emitterPool[emitter.Texture]
	if not list then
		list = {}
		emitterPool[emitter.Texture] = list
	end
	if #list < 12 then
		table.insert(list, emitter)
	else
		emitterLoad[emitter] = nil
		emitter:Destroy()
	end
end

-- Warm sheets through ParticleEmitter carriers. PreloadAsync given a bare asset-id string reports Failure within
-- about 0.05 s, and neither a bare string nor an ImageLabel readies the 3D texture: a later emitter still takes
-- 0.35-2.7 s. After an emitter carrier, emitters and Beams with that id are ready in 0.03 s, still 20 s after the
-- carrier is destroyed (private Play, 2026-11-29). An id that fails is cleared so a later call can retry it.
local function preload(ids: { string })
	local pending = {}
	for _, id in ids do
		if id ~= "" and not preloaded[id] then
			preloaded[id] = true
			table.insert(pending, id)
		end
	end
	if #pending == 0 then
		return
	end
	task.spawn(function()
		local carriers: { ParticleEmitter } = {}
		for _, id in pending do
			local carrier = Instance.new("ParticleEmitter")
			carrier.Enabled = false
			carrier.Texture = id
			table.insert(carriers, carrier)
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, carriers)
		for i, id in pending do
			carriers[i]:Destroy()
			local ok, status = pcall(ContentProvider.GetAssetFetchStatus, ContentProvider, id)
			if not ok or status ~= Enum.AssetFetchStatus.Success then
				preloaded[id] = nil
			end
		end
	end)
end

-- Placement -------------------------------------------------------------------------------------------------

local function resolveAt(at: any): (CFrame, (() -> CFrame)?)
	if typeof(at) == "Vector3" then
		return CFrame.new(at), nil
	elseif typeof(at) == "CFrame" then
		return at, nil
	elseif typeof(at) == "Instance" and at:IsA("Attachment") then
		local a = at :: Attachment
		return a.WorldCFrame, function()
			return a.WorldCFrame
		end
	elseif typeof(at) == "Instance" and at:IsA("BasePart") then
		local p = at :: BasePart
		return p.CFrame, function()
			return p.CFrame
		end
	elseif type(at) == "function" then
		return at(), at
	end
	error("AbilityFlipbookPlayer: opts.at must be a Vector3, CFrame, Attachment, BasePart or function")
end

local function tintFor(color: any, pass: string): Color3
	if pass == "core" then
		if typeof(color) == "table" and typeof(color.core) == "Color3" then
			return color.core
		end
		return Color3.new(1, 1, 1)
	end
	if typeof(color) == "Color3" then
		return if pass == "dark" then (color :: Color3):Lerp(Color3.new(0, 0, 0), 0.55) else color
	elseif typeof(color) == "table" and typeof(color[pass]) == "Color3" then
		return color[pass]
	end
	-- Untinted dark passes default to a neutral soot grey so they stay a dark accent (law 5).
	return if pass == "dark" then Color3.new(0.4, 0.39, 0.38) else Color3.new(1, 1, 1)
end

-- Screen-space angle (degrees, Roblox particle Rotation sense) of a world direction at a point.
local function screenAngle(origin: Vector3, direction: Vector3): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	local a = camera:WorldToViewportPoint(origin)
	local b = camera:WorldToViewportPoint(origin + direction.Unit * 4)
	local dx, dy = b.X - a.X, b.Y - a.Y
	if math.abs(dx) + math.abs(dy) < 1e-3 then
		return 0
	end
	-- The baked travel direction points to the cell's right (+U); viewport Y grows downward, and a positive
	-- particle Rotation turns the texture clockwise on screen.
	return math.deg(math.atan2(dy, dx))
end

-- Centre of the particle for an effect whose origin sits at pivot (u, v) of its cell.
local function placement(entry: any, base: CFrame, size: number, opts: BurstOptions, flat: boolean): (CFrame, number)
	local pivot = entry.pivot or { 0.5, 0.5 }
	local u, v = pivot[1], pivot[2]
	local position = base.Position
	local rotation = 0
	if flat then
		-- Top-view bakes: cell up (-V) is the effect's forward on the floor.
		local forward = if opts.direction then Vector3.new(opts.direction.X, 0, opts.direction.Z) else Vector3.new(0, 0, -1)
		if forward.Magnitude < 1e-3 then
			forward = Vector3.new(0, 0, -1)
		end
		forward = forward.Unit
		local right = forward:Cross(Vector3.yAxis)
		position += forward * (v - 0.5) * size - right * (u - 0.5) * size + Vector3.new(0, 0.12, 0)
		-- VelocityPerpendicular particles lie flat; Rotation turns the cell's up toward forward.
		rotation = -math.deg(math.atan2(forward.X, -forward.Z)) + (entry.flatRotation or 0)
		return CFrame.new(position), rotation
	end
	local up = Vector3.yAxis
	if opts.direction and opts.direction.Magnitude > 1e-3 then
		local d = opts.direction.Unit
		rotation = screenAngle(position, d)
		local flatDir = Vector3.new(d.X, 0, d.Z)
		if flatDir.Magnitude > 1e-3 then
			position += flatDir.Unit * (0.5 - u) * size
		end
	else
		local camera = workspace.CurrentCamera
		if camera and math.abs(u - 0.5) > 1e-3 then
			position += camera.CFrame.RightVector * (0.5 - u) * size
		end
	end
	position += up * (v - 0.5) * size
	return CFrame.new(position), rotation
end

-- Burst ---------------------------------------------------------------------------------------------------

local function configure(emitter: ParticleEmitter, pass: string, info: Pass, entry: any, opts: BurstOptions, rotation: number, flat: boolean, lifetime: number, size: number, quality: Quality)
	emitter.Texture = info.textureId
	emitter.FlipbookLayout = GRID[info.grid] or Enum.ParticleFlipbookLayout.Grid8x8
	if entry.loop then
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		emitter.FlipbookFramerate = NumberRange.new(info.frames / entry.loop)
		emitter.FlipbookStartRandom = false
	else
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	emitter.Lifetime = NumberRange.new(lifetime)
	-- ParticleEmitter.Size is the half-extent: a particle of Size s draws a quad 2s studs across (measured in
	-- private Play beside a 10-stud part, 2026-11-29). `size` is the full cell width in studs.
	local half = size * 0.5
	if opts.sizeCurve and #opts.sizeCurve >= 2 then
		local keys = {}
		for _, point in opts.sizeCurve do
			table.insert(keys, NumberSequenceKeypoint.new(math.clamp(point[1], 0, 1), math.max(0, point[2] * half)))
		end
		table.sort(keys, function(a, b)
			return a.Time < b.Time
		end)
		if keys[1].Time > 0 then
			table.insert(keys, 1, NumberSequenceKeypoint.new(0, keys[1].Value))
		end
		if keys[#keys].Time < 1 then
			table.insert(keys, NumberSequenceKeypoint.new(1, keys[#keys].Value))
		end
		emitter.Size = NumberSequence.new(keys)
	else
		emitter.Size = NumberSequence.new(half)
	end
	emitter.Squash = NumberSequence.new(0)
	emitter.Transparency = NumberSequence.new(0)
	emitter.Color = ColorSequence.new(tintFor(opts.color, pass))
	emitter.Rotation = NumberRange.new(rotation)
	emitter.RotSpeed = NumberRange.new(0)
	emitter.SpreadAngle = Vector2.new(0, 0)
	emitter.Acceleration = Vector3.zero
	emitter.Drag = 0
	emitter.VelocityInheritance = 0
	emitter.LightEmission = if pass == "dark" then 0 else 1
	emitter.LightInfluence = if pass == "dark" then 0.15 else 0
	emitter.Brightness = if pass == "dark" then 1 else (opts.brightness or DEFAULT_BRIGHTNESS) + (if quality == "Reduced" and pass == "emissive" then 0.4 else 0)
	emitter.ZOffset = PASS_Z[pass] or 0
	emitter.TimeScale = 1
	if flat then
		emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Speed = NumberRange.new(0.01)
	elseif opts.streak and opts.velocity and opts.velocity.Magnitude > 1e-3 then
		-- VelocityParallel at Rotation 0 lays the texture's +U axis along the velocity and turns the quad about
		-- that axis to face the camera, with V mirrored (arrow probe in private Play, 2026-11-29). The bakes
		-- travel toward +U, so directional sheets (SpeedCone, SkidDust, RubbleSpray) stream along the motion as
		-- they are. A velocity pointing at the camera is edge-on. opts.roll adds an in-plane turn.
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Speed = NumberRange.new(opts.velocity.Magnitude)
		emitter.Rotation = NumberRange.new(opts.roll or entry.streakRoll or 0)
	else
		emitter.Orientation = Enum.ParticleOrientation.FacingCamera
		-- Drift leaves along the Origin attachment's look vector (Burst aims it at opts.velocity).
		emitter.EmissionDirection = Enum.NormalId.Front
		local drift = opts.velocity
		emitter.Speed = NumberRange.new(if drift then drift.Magnitude else 0)
	end
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
end

local function ensureHeartbeat()
	if heartbeat then
		return
	end
	heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		for handle in live do
			if handle.stopped then
				continue
			end
			if handle.follow and handle.holder then
				local ok, cf = pcall(handle.follow)
				if ok and typeof(cf) == "CFrame" then
					handle.holder.CFrame = CFrame.new(cf.Position)
				end
			end
			if handle.variants and handle.nextFlick and now >= handle.nextFlick then
				handle.flickIndex = (handle.flickIndex or 1) + 1
				for beam, ids in handle.variants do
					beam.Texture = ids[((handle.flickIndex :: number) - 1) % #ids + 1]
				end
				handle.nextFlick = now + 1 / (handle.flickerRate or 20)
			end
			if handle.kind == "volume" and (handle.rate or 0) > 0 then
				local owed = (handle.owed or 0) + (handle.rate :: number) * math.min(dt, 0.1)
				local n = math.floor(owed)
				handle.owed = owed - n
				if n > 0 then
					for _, emitter in handle.emitters do
						emitter:Emit(emitAllowance(emitter, n))
					end
				end
			end
			if now >= handle.endsAt then
				Player.Stop(handle)
			end
		end
		if next(live) == nil and heartbeat then
			heartbeat:Disconnect()
			heartbeat = nil
		end
	end)
end

local function entryFor(library: string, effect: string): any
	local lib = (Library :: any)[library]
	local entry = lib and lib[effect]
	if not entry then
		error(`AbilityFlipbookPlayer: unknown effect {library}/{effect}`)
	end
	return entry
end

function Player.Burst(library: string, effect: string, opts: BurstOptions): Handle?
	if not Player.Enabled(opts.speciesId) then
		return nil
	end
	local entry = entryFor(library, effect)
	if entry.strip then
		error(`AbilityFlipbookPlayer: {library}/{effect} is a Beam strip; use Beam()`)
	end
	local quality = resolveQuality(opts.quality, opts.castId)
	local b, key = bucket(opts.castId)
	local caps = BUDGET[quality]
	local base, follow = resolveAt(opts.at)
	local size = opts.size or entry.studs or 16
	local flat = if opts.flat ~= nil then opts.flat else entry.view == "top"
	local center, rotation = placement(entry, base, size, opts, flat)
	-- A held loop (loopFor without lifetime) keeps its particle alive until the hold ends; a particle that lived only
	-- the simulated duration vanished after one loop while the handle stayed open. An explicit lifetime still wins.
	local lifetime = opts.lifetime or (if opts.loopFor and opts.loopFor > 0 then opts.loopFor else entry.duration)
	local chained = entry.chain ~= nil
	local sheetLife = if chained then lifetime / 2 else lifetime
	local count = math.max(1, math.floor(opts.count or 1))
	if quality == "Reduced" then
		count = math.max(1, math.floor(count / 2))
	end

	local wanted: { string } = {}
	for _, pass in PASS_ORDER do
		if entry[pass] and (opts.passes == nil or table.find(opts.passes, pass)) then
			if pass == "core" and quality == "Reduced" then
				continue -- Reduced folds the core into a brighter emissive pass
			end
			table.insert(wanted, pass)
		end
	end
	local handle: Handle = {
		kind = "burst", library = library, effect = effect, castId = key, quality = quality,
		emitters = {}, beams = {}, holder = nil, follow = follow, particles = 0,
		endsAt = os.clock() + (opts.loopFor or lifetime) + 0.15, stopped = false, dropped = {},
	}
	local holder = acquireHolder()
	holder.CFrame = center
	if count > 1 and opts.spread then
		holder.Size = Vector3.new(opts.spread * 2, 0.2, opts.spread * 2)
	else
		holder.Size = Vector3.new(0.2, 0.2, 0.2)
	end
	local origin = holder:FindFirstChild("Origin") :: Attachment
	if opts.velocity and opts.velocity.Magnitude > 1e-3 and not flat then
		origin.CFrame = CFrame.lookAt(Vector3.zero, opts.velocity.Unit)
	else
		origin.CFrame = CFrame.identity
	end
	holder.Parent = fxFolder()
	handle.holder = holder
	local cap = particleCap(quality)
	local textures = {}
	for _, pass in wanted do
		local sheets = { entry[pass] :: Pass }
		if chained and entry.chain[pass] then
			table.insert(sheets, entry.chain[pass] :: Pass)
		end
		for index, info in sheets do
			if b.emitters + 1 > caps.emitters then
				table.insert(handle.dropped, pass .. "#" .. index .. ":emitters")
				continue
			end
			local n = math.min(count, cap - b.particles)
			if n <= 0 then
				table.insert(handle.dropped, pass .. "#" .. index .. ":particles")
				continue
			end
			local emitter = acquireEmitter(info.textureId)
			configure(emitter, pass, info, entry, opts, rotation, flat, sheetLife, size, quality)
			emitter.LockedToPart = follow ~= nil
			emitter.Parent = if count > 1 and opts.spread then holder else holder:FindFirstChild("Origin")
			b.emitters += 1
			b.particles += n
			handle.particles += n
			table.insert(handle.emitters, emitter)
			table.insert(textures, info.textureId)
			local delay = (index - 1) * sheetLife
			if delay <= 0 then
				emitter:Emit(emitAllowance(emitter, n))
			else
				task.delay(delay, function()
					if not handle.stopped then
						emitter:Emit(emitAllowance(emitter, n))
					end
				end)
			end
		end
	end
	preload(textures)
	live[handle] = true
	ensureHeartbeat()
	return handle
end

-- Volume --------------------------------------------------------------------------------------------------
-- Smoke, ash, foam, fog and fire as the hero's body: one emitter per pass fills `box` at `rate` until VolumeEnd,
-- each particle playing the whole bake at a random turn. Particles stay where they were born, so a moving box
-- leaves its wake behind. Move or resize the box with VolumeSet; VolumeEnd stops the emission and lets the live
-- particles finish.

function Player.Volume(library: string, effect: string, opts: VolumeOptions): Handle?
	if not Player.Enabled(opts.speciesId) then
		return nil
	end
	local entry = entryFor(library, effect)
	if entry.strip then
		error(`AbilityFlipbookPlayer: {library}/{effect} is a Beam strip; use Beam()`)
	end
	local quality = resolveQuality(opts.quality, opts.castId)
	local b, key = bucket(opts.castId)
	local caps = BUDGET[quality]
	local life = opts.lifetime or entry.duration
	local rate = math.max(0, opts.rate) * (if quality == "Reduced" then 0.5 else 1)
	local wanted: { string } = {}
	for _, pass in PASS_ORDER do
		if entry[pass] and (opts.passes == nil or table.find(opts.passes, pass)) then
			if pass == "core" and quality == "Reduced" then
				continue
			end
			table.insert(wanted, pass)
		end
	end
	local handle: Handle = {
		kind = "volume", library = library, effect = effect, castId = key, quality = quality,
		emitters = {}, beams = {}, holder = nil, follow = nil, particles = 0,
		endsAt = math.huge, stopped = false, dropped = {}, rate = rate, owed = 0, particleLife = life,
	}
	local holder = acquireHolder()
	holder.CFrame = if typeof(opts.at) == "CFrame" then opts.at else CFrame.new(opts.at :: Vector3)
	holder.Size = opts.box:Max(Vector3.one * 0.2)
	holder:SetAttribute("HeroVolume", if opts.hero then true else nil)
	holder.Parent = fxFolder()
	handle.holder = holder
	local cap = particleCap(quality)
	local textures = {}
	local burstOpts: BurstOptions = {
		at = holder.CFrame, size = opts.size, color = opts.color, brightness = opts.brightness, sizeCurve = opts.sizeCurve,
	}
	for _, pass in wanted do
		local info = entry[pass] :: Pass
		local alive = math.max(math.ceil(rate * life), opts.reserve or 0)
		if b.emitters + 1 > caps.emitters or b.particles + alive > cap then
			table.insert(handle.dropped, pass .. ":" .. (if b.emitters + 1 > caps.emitters then "emitters" else "particles"))
			continue
		end
		local emitter = acquireEmitter(info.textureId)
		configure(emitter, pass, info, entry, burstOpts, 0, false, life, opts.size, quality)
		emitter.Lifetime = NumberRange.new(life * 0.85, life * 1.15)
		emitter.Rotation = NumberRange.new(0, 360)
		local spin = opts.spin or 20
		emitter.RotSpeed = NumberRange.new(-spin, spin)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Speed = NumberRange.new((opts.rise or 0) * 0.6, opts.rise or 0)
		emitter.Drag = opts.drag or 0
		emitter.Transparency = NumberSequence.new(1 - math.clamp(opts.alpha or 1, 0, 1))
		emitter.LockedToPart = opts.locked == true
		emitter.Parent = holder
		b.emitters += 1
		b.particles += alive
		handle.particles += alive
		table.insert(handle.emitters, emitter)
		table.insert(textures, info.textureId)
	end
	preload(textures)
	live[handle] = true
	ensureHeartbeat()
	return handle
end

-- Move, resize or re-rate a live volume. Nil leaves that value as it is.
function Player.VolumeSet(handle: Handle?, at: (Vector3 | CFrame)?, box: Vector3?, rate: number?)
	if not handle or handle.stopped or handle.kind ~= "volume" or not handle.holder then
		return
	end
	if at then
		handle.holder.CFrame = if typeof(at) == "CFrame" then at else CFrame.new(at :: Vector3)
	end
	if box then
		handle.holder.Size = box:Max(Vector3.one * 0.2)
	end
	if rate and handle.endsAt == math.huge then
		handle.rate = math.max(0, rate) * (if handle.quality == "Reduced" then 0.5 else 1)
	end
end

-- Emit n particles per pass around one point, for a volume whose shape the caller choreographs. Call VolumeSet
-- afterwards in the same frame to leave the holder on the volume's bounds.
function Player.VolumePuff(handle: Handle?, position: Vector3, jitter: number, n: number)
	if not handle or handle.stopped or handle.kind ~= "volume" or not handle.holder or handle.endsAt ~= math.huge then
		return
	end
	handle.holder.CFrame = CFrame.new(position)
	handle.holder.Size = Vector3.one * math.max(0.2, jitter * 2)
	for _, emitter in handle.emitters do
		emitter:Emit(emitAllowance(emitter, n))
	end
end

-- Emit n particles per pass through the box as it stands now (a body's first fill, so it appears whole).
function Player.VolumeEmit(handle: Handle?, n: number)
	if not handle or handle.stopped or handle.kind ~= "volume" or handle.endsAt ~= math.huge then
		return
	end
	for _, emitter in handle.emitters do
		emitter:Emit(emitAllowance(emitter, n))
	end
end

-- Stop emitting. The live particles play out, then the handle frees itself.
function Player.VolumeEnd(handle: Handle?)
	if not handle or handle.stopped or handle.kind ~= "volume" or handle.endsAt ~= math.huge then
		return
	end
	handle.rate = 0
	handle.endsAt = os.clock() + (handle.particleLife or 1) * 1.15 + 0.1
end

-- Beam ----------------------------------------------------------------------------------------------------

function Player.Beam(library: string, effect: string, attachment0: Attachment, attachment1: Attachment, opts: BeamOptions?): Handle?
	local o: BeamOptions = opts or {}
	if not Player.Enabled(o.speciesId) then
		return nil
	end
	local entry = entryFor(library, effect)
	if not entry.strip then
		error(`AbilityFlipbookPlayer: {library}/{effect} is a flipbook; use Burst()`)
	end
	local quality = resolveQuality(o.quality, o.castId)
	local b, key = bucket(o.castId)
	local caps = BUDGET[quality]
	local width = o.width or entry.studs or 6
	local handle: Handle = {
		kind = "beam", library = library, effect = effect, castId = key, quality = quality,
		emitters = {}, beams = {}, holder = nil, follow = nil, particles = 0,
		endsAt = os.clock() + (o.duration or math.huge), stopped = false, dropped = {}, variants = {},
		flickerRate = o.flicker or 20, nextFlick = os.clock() + 1 / (o.flicker or 20), flickIndex = 1,
	}
	local widths = { dark = 1.12, emissive = 1.0, core = 0.42 }
	local speeds = { dark = 0.8, emissive = 1.0, core = 1.35 }
	local textures = {}
	for _, pass in PASS_ORDER do
		local info = entry[pass]
		if not info or (pass == "core" and quality == "Reduced") then
			continue
		end
		if b.beams + 1 > caps.beams then
			table.insert(handle.dropped, pass .. ":beams")
			continue
		end
		local beam = table.remove(beamPool) or Instance.new("Beam")
		beam.Name = "AbilityBeam_" .. pass
		beam.Texture = info.textureId
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = o.textureLength or width * 4
		beam.TextureSpeed = (o.textureSpeed or 1.5) * speeds[pass]
		beam.Width0 = width * widths[pass]
		beam.Width1 = width * widths[pass]
		beam.FaceCamera = true
		beam.Segments = math.max(1, math.floor((o.segments or 12) * (if quality == "Reduced" then 0.5 else 1)))
		beam.CurveSize0 = o.curveSize0 or 0
		beam.CurveSize1 = o.curveSize1 or 0
		beam.LightEmission = if pass == "dark" then 0 else 1
		beam.LightInfluence = if pass == "dark" then 0.15 else 0
		beam.Brightness = if pass == "dark" then 1 else DEFAULT_BRIGHTNESS
		beam.Color = ColorSequence.new(tintFor(o.color, pass))
		beam.Transparency = NumberSequence.new(0)
		beam.ZOffset = PASS_Z[pass] * 0.1
		beam.Attachment0 = attachment0
		beam.Attachment1 = attachment1
		beam.Enabled = true
		beam.Parent = fxFolder()
		b.beams += 1
		table.insert(handle.beams, beam)
		table.insert(textures, info.textureId)
		if info.textureIds and #info.textureIds > 1 then
			(handle.variants :: any)[beam] = info.textureIds
			for _, id in info.textureIds do
				table.insert(textures, id)
			end
		end
	end
	if next(handle.variants :: any) == nil then
		handle.variants = nil
	end
	preload(textures)
	live[handle] = true
	ensureHeartbeat()
	return handle
end

-- Stop and accounting -------------------------------------------------------------------------------------

function Player.Stop(handle: Handle?)
	if not handle or handle.stopped then
		return
	end
	handle.stopped = true
	live[handle] = nil
	local b = casts[handle.castId]
	if b then
		b.emitters = math.max(0, b.emitters - #handle.emitters)
		b.particles = math.max(0, b.particles - handle.particles)
		b.beams = math.max(0, b.beams - #handle.beams)
		if b.emitters == 0 and b.particles == 0 and b.beams == 0 then
			casts[handle.castId] = nil
		end
	end
	for _, emitter in handle.emitters do
		releaseEmitter(emitter)
	end
	for _, beam in handle.beams do
		beam.Enabled = false
		beam.Attachment0 = nil
		beam.Attachment1 = nil
		beam.Parent = nil
		if #beamPool < 40 then
			table.insert(beamPool, beam)
		else
			beam:Destroy()
		end
	end
	if handle.holder then
		releaseHolder(handle.holder)
		handle.holder = nil
	end
	table.clear(handle.emitters)
	table.clear(handle.beams)
end

-- Cut all layers of a local reel together, even when a burst outlives its mesh.
function Player.StopCast(castId: string)
	for handle in live do
		if handle.castId == castId then Player.Stop(handle) end
	end
end

-- Live budget use for a cast (nil castId: calls made without one).
function Player.Budget(castId: any): { emitters: number, particles: number, beams: number }
	local b = casts[if castId == nil then "_" else castId]
	return { emitters = b and b.emitters or 0, particles = b and b.particles or 0, beams = b and b.beams or 0 }
end

function Player.Preload(entries: { { string } })
	local ids = {}
	for _, pair in entries do
		local entry = entryFor(pair[1], pair[2])
		for _, pass in PASS_ORDER do
			local info = entry[pass]
			if info then
				table.insert(ids, info.textureId)
				for _, id in info.textureIds or {} do
					table.insert(ids, id)
				end
			end
			if entry.chain and entry.chain[pass] then
				table.insert(ids, entry.chain[pass].textureId)
			end
		end
	end
	preload(ids)
end

function Player.Effects(library: string): { string }
	local list = {}
	for name in ((Library :: any)[library] or {}) do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

-- Studio test entry points --------------------------------------------------------------------------------
-- execute_luau (Play client):
--   local P = require(game.Players.LocalPlayer.PlayerScripts.Client.controllers.AbilityFlipbookPlayer)
--   P.Test("board", { library = "Impact", floor = "light"|"dark"|"grass", quality = "Full"|"Reduced",
--                     effects = { ... }, spacing = 22, repeatFire = false })   -- 5-stud block avatar per spot
--   P.Test("camera", { x = 55, y = 7, height = 9, distance = 56, fov = 70 })  -- held review camera, HUD hidden
--   P.Test("fire", { after = 0.25 })   -- fire the board once and freeze every flipbook after `after` s
--   P.Test("one", { library = "Energy", effect = "PlasmaShell", quality = "Reduced" })
--   P.Test("beam", { effect = "BeamStrip" })
--   P.Test("streak", { velocities = { Vector3.new(30, 0, 0) } })   -- VelocityParallel SpeedCone
--   P.Test("cap", { quality = "Full", n = 12, count = 30 })   -- per-cast budget admission and drops
--   P.Test("quality", { user = 1 })   -- Studio render level for the graphics table (1-10 slider)
--   P.Test("loaded")   -- image fetch state of every live emitter and beam
--   P.Test("clear")    -- stop everything, remove the board, restore camera and HUD

local testState: { folder: Folder?, loop: thread?, origin: Vector3? } = {}

local FLOORS = {
	light = Color3.fromRGB(233, 237, 242),
	dark = Color3.fromRGB(42, 45, 51),
	grass = Color3.fromRGB(95, 158, 58),
}

local function testRig(origin: Vector3, floorColor: Color3, columns: number, spacing: number): (Folder, { Vector3 })
	local f = Instance.new("Folder")
	f.Name = "AbilityFlipbookTest"
	f.Parent = workspace
	local width = columns * spacing + spacing
	local floor = Instance.new("Part")
	floor.Name = "TestFloor"
	floor.Anchored = true
	floor.CanCollide = true
	floor.Size = Vector3.new(width, 1, spacing * 2.2)
	floor.CFrame = CFrame.new(origin + Vector3.new(width / 2 - spacing, -0.5, 0))
	floor.Color = floorColor
	floor.Material = Enum.Material.SmoothPlastic
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.Parent = f
	local spots = {}
	for i = 1, columns do
		local x = (i - 1) * spacing
		local spot = origin + Vector3.new(x, 0, 0)
		table.insert(spots, spot)
		-- 5-stud reference avatar (block figure) beside each effect
		local body = Instance.new("Model")
		body.Name = "Avatar5"
		local function block(name: string, size: Vector3, offset: Vector3, color: Color3)
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.Size = size
			p.CFrame = CFrame.new(spot + Vector3.new(-spacing * 0.32, 0, spacing * 0.25) + offset)
			p.Color = color
			p.Parent = body
		end
		block("Legs", Vector3.new(1.4, 2, 0.8), Vector3.new(0, 1, 0), Color3.fromRGB(40, 60, 120))
		block("Torso", Vector3.new(1.8, 2, 0.9), Vector3.new(0, 3, 0), Color3.fromRGB(200, 70, 60))
		block("Head", Vector3.new(1, 1, 1), Vector3.new(0, 4.5, 0), Color3.fromRGB(240, 200, 160))
		body.Parent = f
	end
	return f, spots
end

function Player.Test(name: string, opts: { [string]: any }?): any
	assert(RunService:IsStudio(), "AbilityFlipbookPlayer.Test runs in Studio only")
	local o = opts or {}
	if name == "clear" then
		if testState.loop then
			pcall(task.cancel, testState.loop)
			testState.loop = nil
		end
		if testState.folder then
			testState.folder:Destroy()
			testState.folder = nil
		end
		for handle in live do
			Player.Stop(handle)
		end
		if o.camera ~= false then
			RunService:UnbindFromRenderStep("AbilityFlipbookTestCamera")
			local camera = workspace.CurrentCamera
			camera.CameraType = Enum.CameraType.Custom
			for _, g in (testState :: any).hiddenGuis or {} do
				if g.Parent then
					g.Enabled = true
				end
			end
			;(testState :: any).hiddenGuis = nil
		end
		return "cleared"
	elseif name == "loaded" then
		local rows = {}
		for _, d in fxFolder():GetDescendants() do
			if d:IsA("ParticleEmitter") or d:IsA("Beam") then
				local ok, loaded = pcall(function()
					return ContentProvider:GetAssetFetchStatus(d.Texture)
				end)
				table.insert(rows, { d.Name, d.Texture, ok and tostring(loaded) or "?" })
			end
		end
		return rows
	elseif name == "budget" then
		return Player.Budget(o.castId)
	elseif name == "quality" then
		-- Studio render quality for the graphics-level table. o.user (1-10, the player's graphics slider) maps to
		-- the 21 render levels as 1,3,5,...,17 then 21; o.level sets a render level directly. Changing the level
		-- clears live particles, so fire after switching.
		local userMap = { 1, 3, 5, 7, 9, 11, 13, 15, 17, 21 }
		local level = o.level or (o.user and userMap[o.user]) or 21
		local enumItem = (Enum.QualityLevel :: any)[string.format("Level%02d", level)]
		settings().Rendering.QualityLevel = enumItem
		return tostring(settings().Rendering.QualityLevel)
	elseif name == "streak" then
		-- VelocityParallel streaks: a directional bake carried along a velocity (the baked +U axis follows it).
		local origin: Vector3 = o.origin or ((testState.origin :: Vector3?) or Vector3.new(0, 300, -400))
		local handles = {}
		for i, v in o.velocities or { Vector3.new(30, 0, 0), Vector3.new(20, 20, 0), Vector3.new(0, 30, 0) } do
			local h = Player.Burst(o.library or "Impact", o.effect or "SpeedCone", {
				at = origin + Vector3.new((i - 1) * 16, 6, 0), castId = "streak" .. i, velocity = v, streak = true,
				roll = o.roll,
				size = o.size or 12, quality = o.quality,
				sizeCurve = { { 0, 0.6 }, { 0.3, 1 }, { 1, 1.1 } },
			})
			if h then
				h.endsAt += o.hold or 0
				table.insert(handles, h)
			end
		end
		return #handles
	elseif name == "cap" then
		-- Per-cast budget: fire `n` bursts of one effect under one castId and report what was admitted and dropped.
		local castId = "cap:" .. tostring(o.quality or "Full")
		local origin: Vector3 = o.origin or Vector3.new(0, 300, -400)
		local admitted, dropped = 0, {}
		for i = 1, o.n or 12 do
			local h = Player.Burst(o.library or "Impact", o.effect or "ImpactFlash", {
				at = origin + Vector3.new(i * 3, 0, 0), castId = castId, quality = o.quality, count = o.count or 30,
				spread = 2,
			})
			if h then
				admitted += #h.emitters
				for _, d in h.dropped do
					dropped[d] = (dropped[d] or 0) + 1
				end
			end
		end
		local used = Player.Budget(castId)
		local caps = BUDGET[resolveQuality(o.quality, nil)]
		return { emittersAdmitted = admitted, live = used, caps = caps, mobile = isMobile(), dropped = dropped }
	elseif name == "fire" then
		-- Fire the current board once, wait `after` seconds, then freeze every flipbook (TimeScale 0) for a still.
		local fire = (testState :: any).fire
		assert(fire, "build a board first")
		for _, d in fxFolder():GetDescendants() do
			if d:IsA("ParticleEmitter") then
				d.TimeScale = 1
			end
		end
		fire()
		local started = os.clock()
		if o.after then
			task.wait(o.after)
			for _, d in fxFolder():GetDescendants() do
				if d:IsA("ParticleEmitter") then
					d.TimeScale = 0
				end
			end
			for handle in live do
				handle.endsAt += 30 -- hold the frozen frame for the capture
			end
		end
		return { waited = os.clock() - started, budget = Player.Budget(nil) }
	elseif name == "camera" then
		-- Hold a fixed review camera (the game's camera controller resets CameraType every frame) and hide the
		-- HUD; Test("clear") restores both.
		local camera = workspace.CurrentCamera
		local center: Vector3 = o.center or ((testState.origin :: Vector3) + Vector3.new(o.x or 0, o.y or 8, 0))
		local cf = CFrame.lookAt(center + Vector3.new(o.side or 0, o.height or 26, o.distance or 80), center)
		local fov = o.fov or 70
		RunService:UnbindFromRenderStep("AbilityFlipbookTestCamera")
		RunService:BindToRenderStep("AbilityFlipbookTestCamera", Enum.RenderPriority.Camera.Value + 10, function()
			camera.CameraType = Enum.CameraType.Scriptable
			camera.FieldOfView = fov
			camera.CFrame = cf
		end)
		local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		local hidden = (testState :: any).hiddenGuis or {}
		if gui and o.hud ~= true then
			for _, g in gui:GetChildren() do
				if g:IsA("ScreenGui") and g.Enabled then
					g.Enabled = false
					table.insert(hidden, g)
				end
			end
		end
		;(testState :: any).hiddenGuis = hidden
		return tostring(cf)
	elseif name == "board" or name == "one" or name == "beam" then
		Player.Test("clear")
		local library = o.library or "Impact"
		local effects = if name == "board" then (o.effects or Player.Effects(library)) else { o.effect }
		if name == "board" then
			local filtered = {}
			for _, e in effects do
				if not (Library :: any)[library][e].strip then
					table.insert(filtered, e)
				end
			end
			effects = filtered
		end
		local spacing = o.spacing or 34
		local origin: Vector3 = o.origin or Vector3.new(0, 300, -400)
		local rig, spots = testRig(origin, FLOORS[o.floor or "light"] or FLOORS.light, #effects, spacing)
		testState.folder = rig
		testState.origin = origin
		local period = o.period or 2.6
		local shots = {}
		for i, effect in effects do
			table.insert(shots, { effect = effect, at = spots[i] })
		end
		if name == "beam" then
			local a0 = Instance.new("Attachment")
			local a1 = Instance.new("Attachment")
			local anchor = Instance.new("Part")
			anchor.Anchored = true
			anchor.Transparency = 1
			anchor.CanCollide = false
			anchor.Size = Vector3.one
			anchor.CFrame = CFrame.new(origin + Vector3.new(0, 4, 0))
			anchor.Parent = rig
			a0.Parent = anchor
			a1.Parent = anchor
			a0.Position = Vector3.new(-2, 0, 0)
			a1.Position = Vector3.new(o.length or 40, 0, 0)
			local handle = Player.Beam("Energy", o.effect or "BeamStrip", a0, a1, {
				width = o.width, quality = o.quality, color = o.color or Color3.fromRGB(170, 120, 255),
				textureSpeed = o.textureSpeed,
			})
			return { effect = o.effect, beams = handle and #handle.beams or 0, dropped = handle and handle.dropped }
		end
		local function fire()
			for _, shot in shots do
				local entry = (Library :: any)[library][shot.effect]
				-- airborne (centre-pivot side-view) bakes are lifted so the whole burst sits above the floor
				local pivot = entry.pivot or { 0.5, 0.5 }
				local lift = if entry.view == "side" and pivot[2] < 0.85 then (o.size or entry.studs) * (0.98 - pivot[2]) else 0
				Player.Burst(library, shot.effect, {
					-- one cast per effect so each board spot gets its own per-cast budget
					castId = "test:" .. library .. "/" .. shot.effect,
					at = shot.at + Vector3.new(0, lift, 0), quality = o.quality, size = o.size or entry.studs,
					color = o.color or (if library == "Energy" then Color3.fromRGB(170, 120, 255) else Color3.fromRGB(255, 236, 214)),
					direction = if entry.directional then Vector3.new(1, 0, 0) else nil,
					loopFor = if entry.loop then period - 0.2 else nil,
				})
			end
		end
		;(testState :: any).fire = fire
		if o.repeatFire == false then
			return { library = library, effects = effects, origin = origin, spacing = spacing }
		end
		fire()
		if o.repeatFire ~= false then
			testState.loop = task.spawn(function()
				while testState.folder == rig do
					task.wait(period)
					if testState.folder ~= rig then
						break
					end
					fire()
				end
			end)
		end
		return { library = library, effects = effects, origin = origin, spacing = spacing,
			budget = Player.Budget(nil) }
	end
	error("unknown test " .. tostring(name))
end

return Player
