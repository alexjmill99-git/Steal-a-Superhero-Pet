-- Tidal Court. Reuse the shipped species Niagara renders and holo art.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Library = require(Shared.Vfx.AbilityLibrary)
local MeshKit = require(Shared.Vfx.MeshKit)
local Shots = require(script.Parent.CinematicShots)
local species = {
	Quasar = require(Shared.Vfx.P01QuasarNiagara),
	Sea = require(Shared.Vfx.S54TyphoonNiagara),
	Rain = require(Shared.Vfx.S20RainlopeNiagara),
	Rapierfin = require(Shared.Vfx.L02RapierfinNiagara),
	Stillwind = require(Shared.Vfx.L03StillwindNiagara),
}
local CinematicImpact = require(script.Parent.CinematicImpact)
local PetHolo = require(script.Parent.Parent.ui.PetHolo)
local HoloPages = require(script.Parent.Parent.ui.PetHoloTextures)

local function optional(name)
	local folder = script.Parent.Parent:FindFirstChild("feedback")
	local module = folder and folder:FindFirstChild(name)
	if module then
		local ok, result = pcall(require, module)
		return if ok then result else nil
	end
	return nil
end
local Settings, Sound = optional("Settings"), optional("Sound")

local Fx = {}

local WHITE = Color3.new(1, 1, 1)
local GRID = {
	[2] = Enum.ParticleFlipbookLayout.Grid2x2,
	[4] = Enum.ParticleFlipbookLayout.Grid4x4,
	[8] = Enum.ParticleFlipbookLayout.Grid8x8,
}
local PASSES = { "dark", "emissive", "core" }
local RING_FACES = { "L02", "L03", "S28", "S18", "S41", "L01", "L05", "S02" }
local Palettes = require(Shared.Pets.CastSoundPalettes)
-- Build the score on the same clock as the authored camera and contact markers.
local AUDIO = {}
local function score(time, cue, pitch, volume)
	table.insert(AUDIO, { at = time, cue = cue, pitch = pitch, volume = volume })
end

-- Index by picture time. Contacts lock to the cast, while the air and water
-- leads are placed relative to real playback so speed ramps cannot swallow them.
local function lead(at, seconds, cue, pitch, volume)
	score(Shots.scene(Shots.playback(at) - seconds), cue, pitch, volume)
end
local beds = { "CineBed", "CombatLayer", "AmbienceBedZone5", "AmbienceBedZone7", "AuraLoop", "TrailLoop" }
score(0, "PetSwim", 0.78, 0.95)
score(0.26, "PaletteMetalCharge", 1.26, 0.6)
score(1.08, "PetFlap", 1.15, 0.76)
score(1.38, "PetSwim", 0.68, 1)
score(1.69, "PaletteWindExtra", 0.53, 1.15)
score(2.04, "PaletteSpeedExtra", 1.32, 0.95)
score(2.78, "PetFlap", 1.31, 0.58)
score(3.36, "PetSwim", 1.35, 0.56)
score(4.36, "PetSwim", 1.04, 0.76)
score(5.12, "PetFlap", 0.73, 0.75)
score(5.49, "EnemyStrikeZone7", 0.8, 0.68)
score(6.9, "PaletteShadowExtra", 1.12, 0.76)
score(7.36, "PetFlap", 0.65, 0.9)

-- Each returning seal gets a different weight. The caught one stops short.
local returns = 0
for _, beat in Shots.openingStrikes do
	local move, hit = beat.move, beat.hit
	if move == "L02BillSweep" or move == "L02ReefTack" then
		local speed = if move == "L02ReefTack" then 1.32 elseif hit < 1 then 0.84 elseif hit < 4 then 1.08 else 0.74
		lead(hit, 0.14, "AvatarM1", speed * 1.2, 0.93)
		score(hit, "PaletteEarthExtra", speed, 0.96)
		score(hit + 0.018, "PaletteMetalImpactTail", speed * 0.91, 0.47)
	elseif move == "L03QuietSquall" then
		lead(hit, 0.13, "PaletteBladeExtra", 1.18, 1.1)
		score(hit, "PaletteFireExtra", 1.31, 1.07)
	elseif move == "TidalRing" then
		score(beat.release, "PaletteSpeedExtra", 1.14, 0.95)
		score(hit, "PalettePortalImpactTail", 0.83, 1.05)
	elseif move == "Plunge" then
		score(12.77, "PetFlap", 0.69, 1.12)
		score(12.88, "PaletteShadowExtra", 1.22, 0.89)
		score(13.21, "PaletteMetalCharge", 0.88, 0.55)
		score(13.39, "PetSwim", 1.45, 0.92)
		score(hit, "EnemyStrikeZone8", 0.73, 1.04)
		score(hit, "PaletteEarthExtra", 0.85, 1.07)
		score(hit + 0.04, "PaletteSpeedExtra", 0.74, 1.07)
		score(14.15, "PetSwim", 1.19, 0.74)
	elseif move == "Return" then
		returns += 1
		score(beat.release, "EnemyStrikeZone2", 1.5 - returns * 0.14, 0.82)
		score(hit, "EnemyStrikeZone8", 1.37 - returns * 0.18, 0.78)
		score(hit, "PetStepHeavy", 1.25 - returns * 0.14, 0.85)
	elseif move == "L02BreakingReach" then
		score(beat.release, "PaletteMetalCharge", 1.45, 0.85)
		if hit < 10 then
			score(hit, "PaletteFireImpactTail", 1.12, 1.12)
			score(hit + 0.05, "PaletteIceImpactTail", 0.86, 0.7)
		end
	elseif move == "L03DeadCalm" then
		score(beat.release, "PetSwim", 1.18, 0.77)
		score(hit, "PaletteEarthExtra", 0.71, 1.2)
		score(hit, "PaletteEarthImpactTail", 1.15, 0.65)
	elseif move == "Captured" then
		score(beat.release, "PaletteMetalRelease", 0.71, 0.67)
		score(8.64, "PaletteBellRelease", 0.73, 0.52)
	elseif move == "L03ThermalTheft" then
		score(8.7, "PalettePsiExtra", 0.75, 1.15)
		score(9.11, "PetFlap", 0.58, 0.54)
		score(9.82, "PaletteBellRelease", 1.02, 0.31)
		score(10.34, "PaletteWindExtra", 0.62, 0.95)
		score(9.44, "PortalOpen", 0.72, 0.7)
		lead(beat.release, 1.27, "PaletteShadowExtra", 0.76, 1.05)
		lead(beat.release, 0.88, "PalettePortalCharge", 1, 0.89)
		score(beat.release, "PaletteWindExtra", 1.28, 1.35)
		score(hit + 0.02, "PalettePortalImpactTail", 0.63, 0.72)
		score(hit, "PaletteFireImpactTail", 0.73, 1.38)
		score(hit, "PaletteEarthExtra", 0.85, 1.02)
		score(hit + 0.07, "PaletteEarthImpactTail", 0.68, 0.94)
		score(12.39, "PetStepHeavy", 0.69, 1.12)
		score(12.5, "PaletteMechImpactTail", 0.79, 0.49)
	end
end
-- One bell and one slam for the paired seal. Foil and paper take over after it.
score(14.56, "EnemyStrikeZone8", 0.62, 0.75)
score(14.65, "PalettePsiExtra", 0.59, 1.35)
score(15.25, "PaletteBellRelease", 0.59, 0.8)
score(15.94, "PaletteSpeedExtra", 1.05, 1)
score(16.37, "PalettePortalImpactTail", 0.62, 1.15)
score(16.37, "PaletteFireExtra", 0.81, 1.08)
score(16.44, "PackRip", 0.86, 0.84)
score(16.68, "PalettePsiExtra", 0.51, 0.87)
score(17.48, "CardDeal", 0.71, 0.36)
score(17.05, "PaletteIceExtra", 0.8, 0.46)
score(18.05, "PaletteShadowExtra", 0.62, 0.85)
for i = 0, 4 do
	score(18.83 + i * 0.275, "CardDeal", 0.83 + i * 0.09, 0.7)
end
score(20.3, "PaletteMechImpactTail", 0.92, 0.55)
score(20.63, "PaletteShadowExtra", 0.56, 0.58)
score(20.39, "PaletteBellRelease", 0.53, 0.47)
local finale = Shots.cuts[#Shots.cuts][2]
score(finale, "CineFinal", 2.3 / (Shots.length - finale), 1)
table.sort(AUDIO, function(a, b)
	return a.at < b.at
end)

local EMIT_DELAY = 0.03

local s = nil -- scene state, alive between Begin and End

-- ── Small builders ─────────────────────────────────────────────────────────────────────────────

local function part(
	shape: Enum.PartType?,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Transparency = transparency or 0
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return p
end

local MESHES = {
	"Shard",
	"SpiralDisc",
	"FeatherBlade",
	"WaveCurl",
	"StreakSheaf",
	"CutLine",
	"StarBurst",
	"CrescentNested",
	"SphereShell",
	"SigilRing",
	"RingTorus",
	"CrescentThin",
	"DiscRipple",
}
local meshTemplates = {}
-- Creates the mesh-kit templates. Yields, so it runs before the scene starts (cues run inside a
-- render step and may not yield).
local function warm()
	for _, name in MESHES do
		if meshTemplates[name] == nil then
			local entry = MeshKit.Get(name)
			local id = entry and tonumber(string.match(entry.meshId, "%d+"))
			local ok, created = pcall(function()
				return AssetService:CreateMeshPartAsync(Content.fromAssetId(id))
			end)
			meshTemplates[name] = if ok and created then created else false
		end
	end
end

-- Yields. The shot player calls it while it builds the cast, under its load limit.
function Fx.Warm()
	warm()
end

-- A mesh-kit shape, or nil when the mesh could not be created (then the caller uses a primitive).
local function mesh(name: string): MeshPart?
	local template = meshTemplates[name]
	if not template then
		return nil
	end
	local clone = template:Clone()
	clone.Anchored = true
	clone.CanCollide, clone.CanQuery, clone.CanTouch, clone.CastShadow = false, false, false, false
	clone.Material = Enum.Material.Neon
	return clone
end

-- A tiny invisible part for particle emitters. Emitters on an attachment of the far-off anchor are
-- culled with that part and never draw, so each burst gets its own part where it happens.
local function emitterPart(position: Vector3): Part
	local p = part(nil, Vector3.one * 0.2, WHITE, Enum.Material.SmoothPlastic, 1)
	p.Name = "FxSpot"
	p.CFrame = CFrame.new(position)
	p.Parent = s.stage
	return p
end

local function later(seconds: number, fn)
	local scene = s
	task.delay(seconds, function()
		if s == scene then
			fn()
		end
	end)
end

local function expire(instance: Instance, seconds: number)
	later(seconds, function()
		instance:Destroy()
	end)
end

-- Runs fn(age, dt) every frame for `seconds` (math.huge = until the scene ends); return false to stop.
local function run(seconds: number, fn)
	table.insert(s.tasks, { born = s.now, life = seconds, fn = fn })
end

local function tint(color, pass: string): Color3
	if pass == "dark" then
		return Color3.new(0.05, 0.03, 0.08)
	elseif pass == "core" then
		return WHITE
	end
	return color or WHITE
end

-- One baked Niagara flipbook at a point. opts: size (studs), color, loop (seconds to keep looping),
-- follow (function returning a Vector3 each frame), brightness, passes.
local function sheet(library: string, effect: string, where: Vector3, opts)
	local entry = (species[library] or Library[library])[effect]
	if not entry or entry.strip then
		return nil
	end
	opts = opts or {}
	local size = opts.size or entry.studs or 10
	-- A sheet this close to the lens would fill the frame (the close-ups stand a few studs off the action).
	if (where - workspace.CurrentCamera.CFrame.Position).Magnitude < size * 0.6 then
		return nil
	end
	local holder = emitterPart(where)
	local longest = 0
	local emitters = {}
	for _, pass in PASSES do
		local info = entry[pass]
		if info and not (pass == "core" and s.reduced) and not (opts.passes and not table.find(opts.passes, pass)) then
			local emitter = Instance.new("ParticleEmitter")
			emitter.Enabled = false
			emitter.Texture = info.textureId
			emitter.FlipbookLayout = GRID[info.grid] or Enum.ParticleFlipbookLayout.Grid8x8
			local life = info.lifetime or entry.duration or 0.5
			if entry.loop then
				emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
				emitter.FlipbookFramerate = NumberRange.new(info.frames / entry.loop)
				emitter.FlipbookStartRandom = false
				life = opts.loop or entry.loop
			else
				emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			end
			emitter.Lifetime = NumberRange.new(life)
			emitter.Size = NumberSequence.new(size * 0.5)
			emitter.Transparency = if entry.loop
				then NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.08, 0),
					NumberSequenceKeypoint.new(0.9, 0),
					NumberSequenceKeypoint.new(1, 1),
				})
				else NumberSequence.new(0)
			emitter.Color =
				ColorSequence.new(if pass == "core" and opts.coreTint then opts.coreTint else tint(opts.color, pass))
			emitter.Rotation = NumberRange.new(opts.rotation or 0)
			emitter.RotSpeed = NumberRange.new(0)
			emitter.Speed = NumberRange.new(0)
			emitter.Acceleration = Vector3.zero
			emitter.LockedToPart = true
			emitter.LightEmission = if pass == "dark" then 0 else 1
			emitter.LightInfluence = 0
			emitter.Brightness = if pass == "dark" then 1 else (opts.brightness or 1.8)
			emitter.ZOffset = if pass == "dark" then -0.2 elseif pass == "core" then 0.2 else 0
			emitter.Parent = holder
			table.insert(emitters, emitter)
			longest = math.max(longest, life)
		end
	end
	-- A new emitter does not emit in the frame it is parented, so the burst goes out on the next one.
	later(EMIT_DELAY, function()
		for _, emitter in emitters do
			emitter:Emit(1)
		end
	end)
	longest += EMIT_DELAY
	if opts.follow then
		run(longest, function()
			local at = opts.follow()
			if at then
				holder.Position = at
			end
		end)
	end
	expire(holder, longest + 0.2)
	return holder
end

function Fx.BeginAudio(rate)
	if not Sound or rate <= 0 then
		return
	end
	Palettes.Register(Sound)
	s.mix = { voices = {}, releases = {}, rate = rate, layers = {} }
	for _, cue in beds do
		local voice = Sound.StartLoop(cue, { volume = 0 })
		if voice then
			voice.sound.SoundGroup = Sound.Group("Cinematic")
			s.mix.layers[cue] = voice
			table.insert(s.mix.voices, voice)
		end
	end
	for _, bus in { "Music", "Ambience", "WorldSFX", "CastSFX", "UI" } do
		table.insert(s.mix.releases, Sound.HoldDuck(bus, 0.15, 0.08))
	end
end

function Fx.EndAudio()
	local mix = s and s.mix
	if not mix then
		return
	end
	s.mix = nil
	for _, release in mix.releases do
		release(0.22)
	end
	for _, voice in mix.voices do
		voice.Stop()
	end
end

local function play(cue: string, pitch: number?, volume: number?)
	local mix = s and s.mix
	if not mix or s.t < s.clockAt or s.t >= Shots.length then
		return
	end
	local voice = Sound.StartLoop(cue, { volume = volume, pitch = (pitch or 1) * mix.rate })
	if voice then
		voice.sound.Looped = false
		voice.sound.SoundGroup = Sound.Group("Cinematic")
		voice.sound.Ended:Once(function()
			voice.Stop()
		end)
		table.insert(mix.voices, voice)
	end
end

local function face(card: Part, normal: Enum.NormalId, image: string?, offset: Vector2?, size: Vector2?, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = normal
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	gui.MaxDistance = 100
	gui.Parent = card
	local label = Instance.new("ImageLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = color
	label.BorderSizePixel = 0
	if image then
		label.Image = image
		label.ImageRectOffset, label.ImageRectSize = offset, size
		label.ScaleType = Enum.ScaleType.Crop
	end
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.06, 0)
	round.Parent = label
	local rim = Instance.new("UIStroke")
	rim.Color = WHITE
	rim.Thickness = 3
	rim.Parent = label
	label.Parent = gui
end

-- A pet card prop: a thin box with the card front on one face and the shared back on the other.
local function card(id: string?, height: number): Part
	local c =
		part(nil, Vector3.new(height * 2 / 3, height, 0.12), Color3.fromHex("142844"), Enum.Material.SmoothPlastic)
	c.Name = if id then "Card" .. id else "CardBack"
	local backImage = HoloPages[7]
	face(c, Enum.NormalId.Back, backImage, Vector2.new(258, 322), Vector2.new(252, 376), Color3.fromHex("142844"))
	if id then
		local image, offset, size = PetHolo.front(id)
		face(c, Enum.NormalId.Front, image, offset, size, Color3.fromHex("20304C"))
	else
		face(c, Enum.NormalId.Front, backImage, Vector2.new(258, 322), Vector2.new(252, 376), Color3.fromHex("142844"))
	end
	c.Parent = s.stage
	return c
end

function Fx.Reduced(): boolean
	local playerValue = Players.LocalPlayer:GetAttribute("ReducedEffects")
	return playerValue == true or (Settings ~= nil and Settings.Reduced())
end

-- Keep temporary texture carriers separate from the rigs owned by ReplicatedStorage.
function Fx.Preload(rigs)
	local list = {}
	for _, row in
		{
			{ "Sea", { "WakeSpray", "EyewallCloud" } },
			{ "Rain", { "SplashCrescent" } },
			{ "Energy", { "ChargeOrb", "Starburst", "RingPulse" } },
			{ "Impact", { "ImpactFlash" } },
			{ "Quasar", { "NovaBurst" } },
			{ "Rapierfin", { "ShearWake", "LatticeFlash" } },
			{ "Stillwind", { "CyanTrace", "StillFrost" } },
		}
	do
		for _, effect in row[2] do
			local entry = (species[row[1]] or Library[row[1]])[effect]
			for _, pass in PASSES do
				if entry and entry[pass] then
					local image = Instance.new("ImageLabel")
					image.Image = entry[pass].textureId
					table.insert(list, image)
				end
			end
		end
	end
	local cardImages = { [HoloPages[7]] = true }
	for _, id in RING_FACES do
		local page = PetHolo.front(id)
		if page then
			cardImages[page] = true
		end
	end
	for page in cardImages do
		local image = Instance.new("ImageLabel")
		image.Image = page
		table.insert(list, image)
	end
	local assets = table.clone(list)
	for _, rig in rigs do
		table.insert(assets, rig)
	end
	if Sound then
		local names = table.clone(beds)
		for _, entry in AUDIO do
			table.insert(names, entry.cue)
		end
		Sound.Preload(names, assets)
	else
		local provider = game:GetService("ContentProvider")
		pcall(provider.PreloadAsync, provider, assets)
	end
	for _, image in list do
		image:Destroy()
	end
end

local v = Vector3.new
local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Every prop has a continuous path from one pet to the boss. Front pair
-- pauses face-on, then the fan contracts into a single captured stack.
local function recall(t)
	local age = t - 16.37
	if age < 0 then
		return
	end
	local camera = workspace.CurrentCamera
	for i, p in s.cards do
		local sign = if i % 2 == 0 then 1 else -1
		local slot = math.ceil(i / 2) - 1
		local start = s.origin + (if sign == 1 then v(-14, 11, -3) else v(-15, 4, 3))
		local burst = smooth(age / 1.08)
		local pull = smooth((age - 1.4 - 0.11 * slot) / 2.05)
		local close = smooth((age - 4.65 - 0.08 * slot) / 1.1)
		local spread = s.origin + v(-12 + sign * (3 + slot * 4.5), 8 + math.sin(i * 2) * 4, 3 - slot * 2)
		local arc = sign * (0.27 + slot * 0.56)
		local fan = s.origin + v(14 - math.cos(arc) * 7, 6.1 + 1.3 * math.sin(arc + t * 2), math.sin(arc) * 10)
		local final = s.origin + v(8.6 + i * 0.15, 6.8 + 0.08 * i, 3 - 0.14 * i)
		local pos = start:Lerp(spread, burst):Lerp(fan, pull):Lerp(final, close)
			+ v(0, math.sin(pull * math.pi) * (3 + slot), math.sin(pull * math.pi) * sign * 4)
		local spin = sign * math.pi * 2 * (burst + pull)
		p.CFrame = CFrame.lookAt(pos, camera.CFrame.Position) * CFrame.Angles(0, spin, arc * 0.17 * (1 - close))
		p.Transparency = 0
	end
end

-- Screen-space accents follow the picture clock, including seeks and slow frames.
local function screenLayer(gui)
	local edges = Instance.new("Frame")
	edges.Name = "ChargeEdges"
	edges.Size = UDim2.fromScale(1, 1)
	edges.BorderSizePixel = 0
	edges.BackgroundColor3 = Color3.fromRGB(29, 4, 65)
	edges.BackgroundTransparency = 1
	local gradient = Instance.new("UIGradient")
	local point = NumberSequenceKeypoint.new
	gradient.Transparency = NumberSequence.new({ point(0, 0), point(0.32, 1), point(0.68, 1), point(1, 0) })
	gradient.Parent = edges
	edges.Parent = gui
	local lines = {}
	if not s.softLight then
		for i = 1, 32 do
			local line = Instance.new("Frame")
			line.Name = "SpeedLine"
			line.ZIndex = 2
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.BorderSizePixel = 0
			line.BackgroundColor3 = if i % 3 == 0 then WHITE else Color3.fromRGB(176, 149, 255)
			line.Visible = false
			local fade = Instance.new("UIGradient")
			fade.Transparency = NumberSequence.new({ point(0, 1), point(0.68, 0), point(1, 1) })
			fade.Parent = line
			line.Parent = gui
			lines[i] = line
		end
	end
	return function(t, gather, punch)
		local burst = math.max(0, 1 - math.abs(t - 11.74) / 0.35, 1 - math.abs(t - 16.21) / 0.31)
		local power = math.max(gather * 0.72, burst, punch * 0.7)
		edges.BackgroundTransparency = 1 - power * (if s.softLight then 0.24 else 0.77)
		local view = gui.AbsoluteSize
		for i, line in lines do
			line.Visible = power > 0.03
			if line.Visible then
				local side = if i % 2 == 0 then 1 else -1
				local rise = ((i * 0.618034) % 1 - 0.5) * 0.94
				local u = (i * 0.37 + t * (1.4 + 0.17 * (i % 5))) % 1
				local reach = 0.36 + 0.18 * (if burst > 0 or punch > 0 then u else 1 - u)
				local ray = Vector2.new(side * view.X, rise * view.Y * 1.9)
				line.Rotation = math.deg(math.atan2(ray.Y, ray.X))
				line.Position = UDim2.fromOffset(view.X / 2 + ray.X * reach, view.Y / 2 + ray.Y * reach)
				line.Size =
					UDim2.fromOffset(ray.Magnitude * (0.09 + 0.16 * power), math.max(1, view.Y * (1 + i % 3) * 0.0014))
				line.BackgroundTransparency = 1 - power * math.sin(u * math.pi) * 0.76
			end
		end
	end
end

function Fx.Begin(stage, origin, cast, ui, reduced, clockAt)
	s = {
		stage = stage,
		origin = origin,
		cast = cast,
		reduced = reduced,
		tasks = {},
		now = os.clock(),
		clockAt = clockAt,
		audio = 1,
		cards = {},
		softLight = reduced or (Settings and Settings.ReduceFlashes and Settings.ReduceFlashes()),
	}
	s.screen = screenLayer(ui.gui)
	if not s.softLight then
		local rim = Instance.new("Highlight")
		rim.Name = "ImpactSilhouette"
		rim.Adornee = cast.Sealkeeper.Model
		rim.DepthMode = Enum.HighlightDepthMode.Occluded
		rim.FillColor = Color3.fromRGB(19, 5, 34)
		rim.OutlineColor = Color3.fromRGB(255, 222, 255)
		rim.Enabled = false
		rim.Parent = stage
		s.rim = rim
	end
	s.wakes = {}
	s.splashAt = clockAt
	s.foamAt = clockAt
	s.mistAt = clockAt
	s.grade = Instance.new("ColorCorrectionEffect")
	s.grade.Name = "ImpactGrade"
	s.grade.Parent = workspace.CurrentCamera
	for i = 1, 3 do
		local ripple = mesh("DiscRipple")
		if ripple then
			ripple.Color = Color3.fromHex("74C9E2")
			ripple.Parent = stage
			s.wakes[i] = ripple
		end
	end
	s.perform = CinematicImpact(s, mesh, sheet)
	for i, id in RING_FACES do
		local p = card(id, if i <= 2 then 5.8 else 4.2)
		p.CFrame = CFrame.new(origin - v(0, 150, 0))
		s.cards[i] = p
	end
end

-- Use absolute voice levels here because the ambient and follower loops
-- have very different gameplay gains. The Cinematic bus still owns user volume.
local function layer(mix, name, gain, speed)
	local voice = mix.layers[name]
	if voice and not voice.stopped then
		voice.sound.Volume = gain
		voice.SetSpeed(speed * mix.rate)
	end
end

local function mixScene(t)
	local mix = s.mix
	if not mix or t < s.clockAt then
		return
	end
	local rise = smooth((t - 8.37) / 3.18)
	local charge = smooth((t - 8.25) / 0.62) * (1 - smooth((t - 11.52) / 0.19))
	local seal = smooth((t - 14.31) / 1.52) * (1 - smooth((t - 16.31) / 0.27))
	local dive = smooth((t - 1.31) / 0.45) * (1 - smooth((t - 2.18) / 0.39))
	local aftermath = smooth((t - 16.37) / 1.2)
	local energy = charge * (0.4 + 0.6 * rise) + seal * 0.64
	local fade = smooth(t / 0.16) * (1 - smooth((t - 22.12) / 1.39))
	local rush =
		math.max(0, 1 - math.abs(t - 2.96) / 1.41, 1 - math.abs(t - 6.48) / 1.24, 1 - math.abs(t - 13.6) / 0.94)
	layer(mix, "CineBed", 0.28 * (1 - 0.46 * charge) * (1 - smooth((t - 21.48) / 1.1)), 0.79)
	layer(mix, "CombatLayer", 0.17 * fade * (1 - 0.8 * charge) * (1 - aftermath), 1.08)
	layer(mix, "AmbienceBedZone5", fade * (0.045 + 0.19 * dive + 0.055 * rush), 0.91 - 0.26 * dive)
	layer(mix, "AmbienceBedZone7", fade * (0.11 + 0.24 * energy + 0.12 * aftermath), 0.83 + 0.35 * energy)
	layer(
		mix,
		"AuraLoop",
		fade * (0.025 + 0.29 * energy + 0.12 * aftermath),
		0.55 + charge * (0.15 + rise * 0.71) + seal * 0.27
	)
	layer(mix, "TrailLoop", fade * (0.025 + 0.19 * energy + 0.093 * rush), 0.61 + 0.74 * energy + 0.27 * rush)
end

function Fx.Step(t, dt)
	s.t = t
	mixScene(t)
	s.now = os.clock()
	local fish = s.cast.Rapierfin.Model.PrimaryPart.Position
	if t < 16.37 and t >= s.splashAt then
		local speed = if s.fish then (fish - s.fish).Magnitude / math.max(0.01, t - s.fishTime) else 0
		local behind = fish - s.cast.Rapierfin.Model:GetPivot().LookVector * 3.8
		local wake = v(behind.X, math.min(s.origin.Y + 0.68, fish.Y + 1), behind.Z)
		local size = math.clamp(speed * 0.33, 5, 17)
		sheet(
			"Sea",
			"WakeSpray",
			wake,
			{ size = size, color = Color3.fromHex("76DBFF"), brightness = 1.2, passes = { "emissive", "core" } }
		)
		if speed > 23 and t >= s.foamAt then
			sheet("Rain", "SplashCrescent", wake, {
				size = size * 1.25,
				color = Color3.fromHex("4BB5FF"),
				brightness = 1.3,
				passes = { "emissive", "core" },
			})
			s.foamAt = t + 0.33
		end
		s.fish, s.fishTime = fish, t
		s.splashAt = t + (if s.reduced then 0.24 else 0.12)
	end
	if t >= s.mistAt then
		for _, x in { -34, 32 } do
			sheet(
				"Sea",
				"EyewallCloud",
				s.origin + v(x, 5, -33),
				{ size = 48, color = Color3.fromHex("649BCE"), loop = 6, brightness = 0.55 }
			)
		end
		s.mistAt = t + 5.45
	end
	if t >= 8.54 and t <= 11.58 and t >= (s.gatherAt or 0) then
		local at = s.cast.Stillwind.Socket("BeakTip")
		if at then
			sheet(
				"Stillwind",
				"CyanTrace",
				at.Position + v(3, 0, 1.4),
				{ size = 10 + (t - 8.54) * 3, color = Color3.fromHex("805DFF") }
			)
		end
		s.gatherAt = t + (if s.reduced then 0.46 else 0.26)
	end
	local punch = 0
	if not s.softLight then
		for _, beat in Shots.openingStrikes do
			local age = t - beat.hit
			if age >= 0 and age < 0.15 and beat.move ~= "Captured" then
				punch = math.max(punch, (1 - age / 0.15) ^ 2)
			end
		end
	end
	-- Hold a dark silhouette against the bloom until the stagger clears the blast.
	if s.rim then
		local edge = math.max(0, 1 - math.abs(t - 11.99) / 0.22, 0.75 - math.abs(t - 6.57) / 0.16)
		s.rim.Enabled = edge > 0
		s.rim.FillTransparency = 1 - 0.88 * edge
		s.rim.OutlineTransparency = 1 - edge
	end
	s.grade.Contrast = 0.055 + punch * 0.46
	s.grade.Saturation = 0.04 - punch * 0.56
	local gather = smooth((t - 8.65) / 2.54) * (1 - smooth((t - 11.5) / 0.28))
	s.screen(t, gather, punch)
	s.grade.Brightness = -punch * 0.11 - gather * 0.052
	s.grade.TintColor = WHITE:Lerp(Color3.fromRGB(178, 148, 255), gather)
	for i, p in s.wakes do
		local u = (t * 1.5 + i / 3) % 1
		local w = 2 + u * 5
		p.Size = v(w * 1.45, 0.08, w)
		local tail = fish - s.cast.Rapierfin.Model:GetPivot().LookVector * (1 + u * 5)
		p.CFrame = CFrame.new(tail.X, s.origin.Y + 0.07 + i * 0.014, tail.Z)
		p.Transparency = if t >= 16.37
			then 1
			else 1 - 0.46 * math.sin(u * math.pi) * math.clamp((s.origin.Y + 5 - fish.Y) / 2, 0, 1)
	end
	s.perform(t)
	recall(t)
	for i = #s.tasks, 1, -1 do
		local job = s.tasks[i]
		local age = s.now - job.born
		if age > job.life or job.fn(age, dt) == false then
			table.remove(s.tasks, i)
		end
	end
	while AUDIO[s.audio] and AUDIO[s.audio].at <= t do
		local entry = AUDIO[s.audio]
		if entry.at >= s.clockAt then
			play(entry.cue, entry.pitch, entry.volume)
		end
		s.audio += 1
	end
end

function Fx.Shake(t)
	if not s.reduced then
		for _, beat in Shots.openingStrikes do
			local age = t - beat.hit
			if age >= 0 and age < 0.26 and beat.move ~= "Captured" then
				local k = (1 - age / 0.26) ^ 2 * beat.size * 0.017
				return CFrame.new(k * math.sin(age * 54), k * math.sin(age * 77), -k * 5 * math.cos(age * 23))
					* CFrame.Angles(0, 0, k * 0.16 * math.sin(age * 40))
			end
		end
	end
	return CFrame.identity
end

function Fx.White(t)
	if s.softLight then
		return 0
	end
	return math.max(0.47 * (1 - smooth(math.abs(t - 16.37) / 0.23)), 0.32 * (1 - smooth(math.abs(t - 11.97) / 0.14)))
end

function Fx.Black(t)
	return smooth((t - 23.02) / 0.58)
end

function Fx.End()
	Fx.EndAudio()
	if s and s.grade then
		s.grade:Destroy()
	end
	s = nil
end

return Fx
