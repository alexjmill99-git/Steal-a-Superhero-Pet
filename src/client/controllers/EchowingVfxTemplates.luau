-- Authored effect templates for Echowing, built into ReplicatedStorage.EchowingVFX.
--
-- This module is the reproducible source of those templates. In Edit mode run:
--   require(game.StarterPlayer.StarterPlayerScripts.Client.controllers.EchowingVfxTemplates).Build()
-- which replaces ReplicatedStorage.EchowingVFX. Templates can then be tuned by hand in Studio;
-- VfxPlayer always prefers the authored folder and only builds from here when it is missing.
--
-- Conventions (community convention, not an engine feature):
--   ParticleEmitter attributes: EmitCount (number), EmitDelay (s), Tier (1 = always,
--   2 = medium and up, 3 = full only), Fleck (counts against the 72-fleck cap).
--   Template attribute: Lifetime (s until the clone may be recycled).
-- Each effect lays its layers in the order of the brief's recipe: silhouette, dark under-layer,
-- bright core, one flipbook burst, streak sparks, motion trail. Every template still reads with its
-- flipbook layers missing (clients drop flipbooks when memory is low).
local Templates = {}

-- Original textures in world/art/Echowing/vfx. The contact sheet is rendered from
-- /Game/PetVFX/Echowing/NS_EchowingHitBurst in the project's Niagara source.
Templates.Textures = {
	EchoGlow = "",
	EchoKite = "",
	EchoStreak = "",
	EchoRing = "",
	EchoSlashSheet = "",
	EchoBurstSheet = "",
	EchoHitBurstNiagara = "rbxassetid://115224042424242",
}

-- Until an original image is uploaded, soft particle layers use the engine's built-in particle
-- sprite (Roblox client content, not a Creator Store asset) as a placeholder so the layer is not
-- invisible. Rings, streaks and flipbooks have no placeholder: the score draws rings with the
-- ribbon renderer instead, and every effect must read without its flipbook anyway.
local PLACEHOLDER = {
	EchoGlow = "rbxasset://textures/particles/sparkles_main.dds",
	EchoKite = "rbxasset://textures/particles/sparkles_main.dds",
}

function Templates.Texture(name)
	local id = Templates.Textures[name]
	if id and id ~= "" then
		return id
	end
	return PLACEHOLDER[name] or ""
end

function Templates.HasTexture(name)
	local id = Templates.Textures[name]
	return id ~= nil and id ~= ""
end

local ICE = Color3.fromRGB(241, 255, 252) -- #F1FFFC
local AQUA = Color3.fromRGB(112, 230, 220) -- #70E6DC
local BLUE = Color3.fromRGB(105, 169, 223) -- #69A9DF
local DARK = Color3.fromRGB(38, 71, 99) -- #264763

local function seq(...)
	local points = { ... }
	if #points == 1 then
		return NumberSequence.new(points[1])
	end
	local keys = {}
	for index = 1, #points, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(points[index], points[index + 1]))
	end
	return NumberSequence.new(keys)
end

local function colors(a, b)
	return if b then ColorSequence.new(a, b) else ColorSequence.new(a)
end

function Templates.BindHitBurst(pop)
	pop.Texture = Templates.Texture("EchoHitBurstNiagara")
	pop.Size = seq(3.2)
	pop.LightEmission = 0.18
	pop.Brightness = 1.15
	pop.ZOffset = 1.6
end

local function root(model, name)
	local part = Instance.new("Part")
	part.Name = name or "Root"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = model
	return part
end

local function attachment(parent, name, cframe)
	local a = Instance.new("Attachment")
	a.Name = name
	a.CFrame = cframe or CFrame.identity
	a.Parent = parent
	return a
end

local function emitter(parent, name, props)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Rate = 0
	e.LightInfluence = 0
	e.Brightness = props.Brightness or 2
	e.LockedToPart = props.LockedToPart or false
	e.Shape = props.Shape or Enum.ParticleEmitterShape.Box
	if props.ShapeInOut then
		e.ShapeInOut = props.ShapeInOut
	end
	if props.ShapeStyle then
		e.ShapeStyle = props.ShapeStyle
	end
	e.EmissionDirection = props.EmissionDirection or Enum.NormalId.Front
	e.Texture = Templates.Texture(props.Texture or "")
	e.Color = props.Color or colors(ICE)
	e.LightEmission = props.LightEmission or 1
	e.Size = props.Size or seq(0.5)
	e.Transparency = props.Transparency or seq(0, 0, 1, 1)
	e.Lifetime = props.Lifetime or NumberRange.new(0.2)
	e.Speed = props.Speed or NumberRange.new(0)
	e.SpreadAngle = props.SpreadAngle or Vector2.zero
	e.Drag = props.Drag or 0
	e.Acceleration = props.Acceleration or Vector3.zero
	e.Rotation = props.Rotation or NumberRange.new(0)
	e.RotSpeed = props.RotSpeed or NumberRange.new(0)
	e.ZOffset = props.ZOffset or 0
	e.Orientation = props.Orientation or Enum.ParticleOrientation.FacingCamera
	if props.Squash then
		e.Squash = props.Squash
	end
	if props.Flipbook then
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.FlipbookFramerate = NumberRange.new(30)
		e:SetAttribute("Flipbook", true)
	end
	e:SetAttribute("EmitCount", props.EmitCount or 1)
	e:SetAttribute("EmitDelay", props.EmitDelay or 0)
	e:SetAttribute("Tier", props.Tier or 1)
	if props.Fleck then
		e:SetAttribute("Fleck", true)
	end
	e.Parent = parent
	return e
end

local function beam(parent, name, a0, a1, props)
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0, b.Attachment1 = a0, a1
	b.Enabled = false
	b.FaceCamera = props.FaceCamera ~= false
	b.LightInfluence = 0
	b.LightEmission = props.LightEmission or 1
	b.Brightness = props.Brightness or 2
	b.Color = props.Color or colors(ICE)
	b.Transparency = props.Transparency or seq(0)
	b.Width0 = props.Width0 or 0.2
	b.Width1 = props.Width1 or b.Width0
	b.Segments = props.Segments or 4
	b.ZOffset = props.ZOffset or 0
	b.Texture = Templates.Texture(props.Texture or "")
	b.TextureMode = props.TextureMode or Enum.TextureMode.Stretch
	b.TextureLength = props.TextureLength or 1
	b.TextureSpeed = props.TextureSpeed or 0
	b:SetAttribute("Tier", props.Tier or 1)
	b.Parent = parent
	return b
end

local function trail(parent, name, a0, a1, props)
	local t = Instance.new("Trail")
	t.Name = name
	t.Attachment0, t.Attachment1 = a0, a1
	t.Enabled = false
	t.FaceCamera = props.FaceCamera or false
	t.LightInfluence = 0
	t.LightEmission = props.LightEmission or 1
	t.Brightness = props.Brightness or 2
	t.Lifetime = props.Lifetime or 0.12
	t.MinLength = 0.05
	t.Color = props.Color or colors(ICE, AQUA)
	t.Transparency = props.Transparency or seq(0, 0.1, 1, 1)
	t.WidthScale = props.WidthScale or seq(0, 1, 1, 0)
	t.Texture = Templates.Texture(props.Texture or "")
	t.TextureMode = Enum.TextureMode.Stretch
	t:SetAttribute("Tier", props.Tier or 1)
	t.Parent = parent
	return t
end

local function model(folder, name, lifetime)
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("Lifetime", lifetime)
	m.Parent = folder
	return m
end

-- Shared enemy contact accent for M1, E, R and Q: flash, flipbook pop, a few streak sparks
-- and one thin ring. Front of the attachment = travel or swing direction.
local function hitSpark(folder)
	local m = model(folder, "HitSpark", 0.4)
	local r = root(m)
	m.PrimaryPart = r
	local a = attachment(r, "Emit")
	emitter(a, "Under", {
		Texture = "EchoGlow",
		Color = colors(DARK),
		LightEmission = 0,
		Brightness = 1,
		Size = seq(0, 1.3, 1, 1.9),
		Transparency = seq(0, 0.45, 1, 1),
		Lifetime = NumberRange.new(0.12),
		ZOffset = 0.6,
		Tier = 2,
	})
	emitter(a, "Flash", {
		Texture = "EchoGlow",
		Size = seq(0, 1.1, 1, 0.6),
		Transparency = seq(0, 0.05, 1, 1),
		Lifetime = NumberRange.new(0.06),
		ZOffset = 1.5,
		Brightness = 3,
	})
	local pop = emitter(a, "Pop", {
		Flipbook = true,
		Color = colors(ICE, AQUA),
		Transparency = seq(0, 0, 1, 0.4),
		Lifetime = NumberRange.new(0.16),
		Tier = 2,
	})
	Templates.BindHitBurst(pop)
	emitter(a, "Sparks", {
		Texture = "EchoKite",
		Color = colors(ICE, AQUA),
		Size = seq(0, 0.16, 1, 0.04),
		Squash = seq(0, -1.6, 1, -1.2),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.12, 0.2),
		Speed = NumberRange.new(16, 26),
		Drag = 5,
		SpreadAngle = Vector2.new(40, 40),
		EmitCount = 6,
		ZOffset = 0.8,
		Fleck = true,
		Tier = 2,
	})
	emitter(a, "Ring", {
		Texture = "EchoRing",
		Color = colors(AQUA),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.02),
		Size = seq(0, 1.0, 1, 2.6),
		Transparency = seq(0, 0.25, 1, 1),
		Lifetime = NumberRange.new(0.15),
		Tier = 3,
	})
end

-- F impact on an enemy: contact flash in front of the target, 8-10 streak sparks continuing along
-- travel out the far side in a 35 degree cone, one thin ring 0.4 to 1.6 radius perpendicular to travel.
local function needleImpact(folder)
	local m = model(folder, "NeedleImpact", 0.4)
	local r = root(m)
	m.PrimaryPart = r
	local a = attachment(r, "Emit")
	emitter(a, "Under", {
		Texture = "EchoGlow",
		Color = colors(DARK),
		LightEmission = 0,
		Brightness = 1,
		Size = seq(0, 1.6, 1, 2.0),
		Transparency = seq(0, 0.4, 1, 1),
		Lifetime = NumberRange.new(0.1),
		ZOffset = 0.8,
		Tier = 2,
	})
	emitter(a, "Flash", {
		Texture = "EchoGlow",
		Size = seq(0, 1.4, 1, 0.9),
		Transparency = seq(0, 0, 1, 1),
		Lifetime = NumberRange.new(0.06),
		ZOffset = 2,
		Brightness = 4,
	})
	emitter(a, "Pop", {
		Texture = "EchoBurstSheet",
		Flipbook = true,
		Color = colors(ICE, AQUA),
		Size = seq(1.6),
		Lifetime = NumberRange.new(0.14),
		ZOffset = 1.6,
		Tier = 2,
	})
	emitter(a, "Spray", {
		Texture = "EchoKite",
		Color = colors(ICE, AQUA),
		Size = seq(0, 0.18, 1, 0.05),
		Squash = seq(0, -2.2, 1, -1.4),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.18),
		Speed = NumberRange.new(30, 45),
		Drag = 5,
		SpreadAngle = Vector2.new(17.5, 17.5),
		EmitCount = 9,
		Fleck = true,
		Tier = 2,
	})
	emitter(a, "Ring", {
		Texture = "EchoRing",
		Color = colors(ICE, AQUA),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.02),
		Size = seq(0, 0.93, 1, 3.7),
		Transparency = seq(0, 0.15, 1, 1),
		Lifetime = NumberRange.new(0.16),
		ZOffset = 0.4,
	})
end

-- F against a wall: two short reflected ticks and three sparks along the surface. No ring.
local function needleWall(folder)
	local m = model(folder, "NeedleWall", 0.3)
	local r = root(m)
	m.PrimaryPart = r
	local a = attachment(r, "Emit")
	emitter(a, "Ticks", {
		Texture = "EchoKite",
		Color = colors(ICE),
		Size = seq(0, 0.2, 1, 0.06),
		Squash = seq(-2.4),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.12),
		Speed = NumberRange.new(14),
		Drag = 6,
		SpreadAngle = Vector2.new(55, 55),
		EmitCount = 2,
	})
	emitter(a, "Sparks", {
		Texture = "EchoKite",
		Color = colors(AQUA),
		Size = seq(0, 0.12, 1, 0.03),
		Squash = seq(-1.4),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.14),
		Speed = NumberRange.new(10, 16),
		Drag = 5,
		SpreadAngle = Vector2.new(80, 80),
		EmitCount = 3,
		Fleck = true,
		Tier = 2,
	})
end

-- F release at the hand: one-shot muzzle flipbook about 2.2 wide for 0.08 s, then two thin sonic
-- rings perpendicular to travel (0.4 to 1.3 radius in 0.10 s), the second 0.03 s late and 0.5 ahead.
local function needleMuzzle(folder)
	local m = model(folder, "NeedleMuzzle", 0.3)
	local r = root(m)
	m.PrimaryPart = r
	local a = attachment(r, "Emit")
	emitter(a, "Under", {
		Texture = "EchoGlow",
		Color = colors(DARK),
		LightEmission = 0,
		Brightness = 1,
		Size = seq(0, 1.2, 1, 1.8),
		Transparency = seq(0, 0.5, 1, 1),
		Lifetime = NumberRange.new(0.08),
		Tier = 2,
	})
	emitter(a, "Glint", {
		Texture = "EchoGlow",
		Size = seq(0, 0.9, 1, 0.3),
		Lifetime = NumberRange.new(0.06),
		ZOffset = 1,
		Brightness = 4,
	})
	emitter(a, "Burst", {
		Texture = "EchoBurstSheet",
		Flipbook = true,
		Color = colors(ICE, AQUA),
		Size = seq(2.2),
		Lifetime = NumberRange.new(0.08),
		ZOffset = 0.8,
		Tier = 2,
	})
	local ring = {
		Texture = "EchoRing",
		Color = colors(ICE, AQUA),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.02),
		Size = seq(0, 0.93, 1, 3.0),
		Transparency = seq(0, 0.1, 1, 1),
		Lifetime = NumberRange.new(0.10),
	}
	emitter(a, "RingA", ring)
	local ahead = attachment(r, "Ahead", CFrame.new(0, 0, -0.5))
	ring.EmitDelay = 0.03
	ring.Tier = 2
	emitter(ahead, "RingB", ring)
end

-- F gather at the hand (predicted for the owner): a pinpoint glint and six to eight flecks pulled
-- inward. Parented to a part because Sphere shapes misbehave on attachments.
local function needleGather(folder)
	local m = model(folder, "NeedleGather", 0.3)
	local r = root(m)
	r.Size = Vector3.new(1.6, 1.6, 1.6)
	r.Shape = Enum.PartType.Ball
	m.PrimaryPart = r
	emitter(r, "Pull", {
		Texture = "EchoKite",
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Color = colors(AQUA, ICE),
		Size = seq(0, 0.05, 0.6, 0.12, 1, 0),
		Squash = seq(-1.2),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.1),
		Speed = NumberRange.new(7),
		EmitCount = 7,
		LockedToPart = true,
		Fleck = true,
		Tier = 2,
	})
	local a = attachment(r, "Emit")
	emitter(a, "Glint", {
		Texture = "EchoGlow",
		Size = seq(0, 0.1, 1, 0.35),
		Transparency = seq(0, 0.1, 1, 0.3),
		Lifetime = NumberRange.new(0.1),
		LockedToPart = true,
		ZOffset = 0.5,
		Brightness = 3,
	})
end

-- One sonar pulse left by the needle head: a thin ring perpendicular to travel, 0.35 to 1.1 radius
-- in 0.12 s. This is the bat's signature on F.
local function sonarRing(folder)
	local m = model(folder, "SonarRing", 0.2)
	local r = root(m)
	m.PrimaryPart = r
	local a = attachment(r, "Emit")
	emitter(a, "Ring", {
		Texture = "EchoRing",
		Color = colors(AQUA, BLUE),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Speed = NumberRange.new(0.02),
		Size = seq(0, 0.81, 1, 2.56),
		Transparency = seq(0, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.12),
		Tier = 2,
	})
end

-- The F lance: three stacked beams tail to head (dark under-layer 0.9, aqua sheath 0.7 with a
-- fast-scrolling streak, ice core 0.28 tapering to 0 at the tail), a hairline 0.2 to one side for
-- the reference's double line, and a small bright dart with a 0.08 s trail at the head.
-- The score moves the Tail, Head, HairTail and HairHead attachments each frame.
local function needleLance(folder)
	local m = model(folder, "NeedleLance", 0.6)
	local r = root(m)
	m.PrimaryPart = r
	local tail = attachment(r, "Tail")
	local head = attachment(r, "Head")
	local hairTail = attachment(r, "HairTail")
	local hairHead = attachment(r, "HairHead")
	beam(r, "Under", tail, head, {
		Color = colors(DARK),
		LightEmission = 0,
		Brightness = 1,
		Width0 = 0.3,
		Width1 = 1.2,
		Transparency = seq(0, 0.85, 0.5, 0.5, 1, 0.35),
		ZOffset = -0.05,
		Tier = 2,
	})
	beam(r, "Sheath", tail, head, {
		Texture = "EchoStreak",
		Color = colors(AQUA, ICE),
		LightEmission = 0.5,
		Width0 = 0.25,
		Width1 = 0.95,
		Transparency = seq(0, 0.85, 0.4, 0.35, 1, 0.12),
		TextureSpeed = 4,
	})
	beam(r, "Core", tail, head, {
		Texture = "EchoStreak",
		Color = colors(ICE),
		Width0 = 0,
		Width1 = 0.42,
		Transparency = seq(0, 0.5, 0.3, 0.05, 1, 0),
		Brightness = 4,
		ZOffset = 0.05,
	})
	beam(r, "Hair", hairTail, hairHead, {
		Color = colors(ICE),
		Width0 = 0,
		Width1 = 0.12,
		Transparency = seq(0, 0.9, 0.5, 0.35, 1, 0.2),
		Brightness = 2.5,
		ZOffset = 0.05,
		Tier = 2,
	})
	local dart = root(m, "Dart")
	dart.Size = Vector3.new(0.3, 0.3, 0.3)
	local d0 = attachment(dart, "TrailA", CFrame.new(0, 0.07, 0))
	local d1 = attachment(dart, "TrailB", CFrame.new(0, -0.07, 0))
	trail(dart, "DartTrail", d0, d1, {
		Lifetime = 0.08,
		Color = colors(ICE, AQUA),
		Transparency = seq(0, 0, 1, 1),
		FaceCamera = true,
	})
	local glow = attachment(dart, "Glow")
	emitter(glow, "DartGlow", {
		Texture = "EchoGlow",
		Size = seq(0.55),
		Transparency = seq(0, 0.05, 0.9, 0.05, 1, 1),
		Lifetime = NumberRange.new(0.5),
		LockedToPart = true,
		ZOffset = 0.3,
		Brightness = 3,
	})
end

-- M1, both turns: the hand trail that follows the swing, a slash flipbook at release and streak
-- sparks thrown along the crescent. The score places the Trail part on the live hand each frame.
local function sweepPlayer(folder)
	local m = model(folder, "SweepPlayer", 0.45)
	local r = root(m)
	m.PrimaryPart = r
	local a0 = attachment(r, "TrailA", CFrame.new(0, 0.32, 0))
	local a1 = attachment(r, "TrailB", CFrame.new(0, -0.32, 0))
	trail(r, "HandTrail", a0, a1, {
		Texture = "EchoStreak",
		Lifetime = 0.12,
		Color = colors(ICE, AQUA),
		Transparency = seq(0, 0.05, 0.6, 0.5, 1, 1),
	})
	local a = attachment(r, "Emit")
	emitter(a, "Slash", {
		Texture = "EchoSlashSheet",
		Flipbook = true,
		Color = colors(ICE, AQUA),
		Size = seq(3.4),
		Lifetime = NumberRange.new(0.16),
		ZOffset = 0.5,
		Tier = 2,
	})
	emitter(a, "Streaks", {
		Texture = "EchoKite",
		Color = colors(ICE, AQUA),
		Size = seq(0, 0.17, 1, 0.04),
		Squash = seq(0, -2, 1, -1.2),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.14, 0.22),
		Speed = NumberRange.new(22, 34),
		Drag = 5,
		SpreadAngle = Vector2.new(4, 50),
		EmitCount = 7,
		EmitDelay = 0.02,
		Fleck = true,
		Tier = 2,
	})
end

-- M1, the bat's part: a glint at Head.CastOrigin and a short wing-tip trail. The score drives the
-- connecting beam and rim from the ribbon renderer.
local function sweepBat(folder)
	local m = model(folder, "SweepBat", 0.35)
	local r = root(m)
	m.PrimaryPart = r
	local a0 = attachment(r, "TrailA", CFrame.new(0, 0.18, 0))
	local a1 = attachment(r, "TrailB", CFrame.new(0, -0.18, 0))
	trail(r, "WingTrail", a0, a1, {
		Texture = "EchoStreak",
		Lifetime = 0.1,
		Color = colors(AQUA, BLUE),
		Transparency = seq(0, 0.15, 1, 1),
		Tier = 2,
	})
	local a = attachment(r, "Emit")
	emitter(a, "Glint", {
		Texture = "EchoGlow",
		Color = colors(ICE, AQUA),
		Size = seq(0, 0.8, 1, 0.2),
		Lifetime = NumberRange.new(0.08),
		ZOffset = 0.6,
		Brightness = 3,
	})
	emitter(a, "Flecks", {
		Texture = "EchoKite",
		Color = colors(AQUA),
		Size = seq(0, 0.12, 1, 0.03),
		Squash = seq(-1.2),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.15),
		Speed = NumberRange.new(10, 16),
		Drag = 4,
		SpreadAngle = Vector2.new(30, 30),
		EmitCount = 4,
		Fleck = true,
		Tier = 3,
	})
end

-- Install these additions in places with saved, hand-tuned legacy templates as well.
function Templates.EnsureSonar(folder)
	local sheets = require(game.ReplicatedStorage.Shared.Pets.StarterSheets)
	for _, name in { "EchoSweep", "ResonantBurst", "NeedleNote", "EchoFan", "OverdriveChorus" } do
		local existing = folder:FindFirstChild(name)
		if existing then
			for _, item in existing:GetDescendants() do
				if item:IsA("ParticleEmitter") and (item.Name == "Wavefront" or item.Name == "DisplacedEcho") then
					item.Texture = sheets[name]
					item.LockedToPart = true
				end
			end
			continue
		end
		local m = model(folder, name, 0.64)
		local r = root(m)
		m.PrimaryPart = r
		local a = attachment(r, "WaveOrigin")
		local core = emitter(a, "Wavefront", {
			Flipbook = true,
			Color = colors(Color3.new(1, 1, 1)),
			Size = seq(0, 3.8, 0.30, 6.5, 1, 7.2),
			Lifetime = NumberRange.new(0.44),
			Transparency = seq(0, 0, 0.65, 0.09, 1, 0.68),
			Brightness = 1.1,
			LightEmission = 0.32,
			ZOffset = 0.12,
		})
		core.Texture = sheets[name]
		core.LockedToPart = true
		core:SetAttribute("TraceEmission", true)
		local echo = emitter(a, "DisplacedEcho", {
			Flipbook = true,
			Color = colors(AQUA, BLUE),
			Size = seq(0, 2.8, 0.32, 4.8, 1, 5.8),
			Lifetime = NumberRange.new(0.37, 0.49),
			EmitDelay = 0.065,
			EmitCount = 3,
			Tier = 2,
			Speed = NumberRange.new(3, 7),
			SpreadAngle = Vector2.new(35, 35),
			Rotation = NumberRange.new(-24, 24),
			RotSpeed = NumberRange.new(-30, 30),
			Transparency = seq(0, 0.21, 0.6, 0.34, 1, 1),
			Brightness = 1.15,
			LightEmission = 0.45,
		})
		echo.Texture = sheets[name]
		echo.LockedToPart = true
	end
end

function Templates.Create()
	local folder = Instance.new("Folder")
	folder.Name = "EchowingVFX"
	folder:SetAttribute("Source", "src/client/controllers/EchowingVfxTemplates.luau")
	hitSpark(folder)
	needleImpact(folder)
	needleWall(folder)
	needleMuzzle(folder)
	needleGather(folder)
	needleLance(folder)
	sonarRing(folder)
	sweepPlayer(folder)
	sweepBat(folder)
	Templates.EnsureSonar(folder)
	return folder
end

-- Edit-mode authoring entry point.
function Templates.Build(parent)
	parent = parent or game:GetService("ReplicatedStorage")
	local existing = parent:FindFirstChild("EchowingVFX")
	if existing then
		existing:Destroy()
	end
	local folder = Templates.Create()
	folder.Parent = parent
	return folder
end

return Templates
