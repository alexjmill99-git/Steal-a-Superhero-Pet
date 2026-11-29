local RunService = game:GetService("RunService")

local Geometry = {}

Geometry.Ice = Color3.fromRGB(241, 255, 252)
Geometry.Aqua = Color3.fromRGB(84, 225, 248)
Geometry.Blue = Color3.fromRGB(68, 130, 229)
Geometry.Shadow = Color3.fromRGB(23, 48, 97)

local folder
local anchor
local free = { Membrane = {}, Spar = {}, Beam = {}, Ball = {}, Kite = {}, Light = {}, Sound = {}, Number = {} }
local counts = { Membrane = 0, Spar = 0, Beam = 0, Ball = 0, Kite = 0, Light = 0, Sound = 0, Number = 0 }
local limits = { Membrane = 192, Spar = 160, Beam = 680, Ball = 64, Kite = 72, Light = 1, Sound = 32, Number = 36 }
-- Combat-number camera cutoffs in studs (03 world UI table). A transient is capped at
-- its target's own plate cutoff when that is shorter. Pool entries move between targets,
-- so the cutoff is restated on every acquisition, never only at creation.
local NUMBER_CUTOFF = { Mob = 52, Guardian = 70, Pickup = 36 }
Geometry.NumberCutoff = NUMBER_CUTOFF
local sequences = {}
local colors = {}
local illumination = {
	[Geometry.Shadow] = { 0, 1, -0.19 },
	[Geometry.Blue] = { 0.45, 1.15, 0.05 },
	[Geometry.Aqua] = { 0.79, 1.45, 0.11 },
	[Geometry.Ice] = { 1, 2.15, 0.25 },
}

local function makePart(name)
	local part = Instance.new(if name == "Membrane" then "WedgePart" else "Part")
	part.Name = name
	part.Size = Vector3.new(0.05, 0.05, 0.05)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Material = Enum.Material.Neon
	return part
end

function Geometry.Root()
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "EchowingVisuals"
		anchor = makePart("RibbonAttachments")
		anchor.Parent = folder
		folder.Parent = workspace
	end
	return folder
end

local function acquire(kind, createOnly)
	local entry = if createOnly then nil else table.remove(free[kind])
	if entry or counts[kind] >= limits[kind] then
		return entry
	end
	Geometry.Root()
	counts[kind] += 1
	entry = { kind = kind }
	if kind == "Beam" then
		local a = Instance.new("Attachment")
		local b = Instance.new("Attachment")
		a.Parent = anchor
		b.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Name = "PressureRibbon"
		beam.Attachment0 = a
		beam.Attachment1 = b
		beam.Enabled = false
		beam.LightInfluence = 0
		beam.LightEmission = 0.62
		beam.Parent = anchor
		entry.a, entry.b, entry.beam = a, b, beam
	else
		local part = makePart(kind)
		if kind == "Membrane" then
			part.Material = Enum.Material.SmoothPlastic
		elseif kind == "Ball" or kind == "Spar" then
			part.Shape = Enum.PartType.Ball
		elseif kind == "Light" then
			entry.light = Instance.new("PointLight")
			entry.light.Enabled = false
			entry.light.Color = Geometry.Aqua
			entry.light.Parent = part
		elseif kind == "Sound" then
			entry.sound = Instance.new("Sound")
			entry.sound.RollOffMode = Enum.RollOffMode.InverseTapered
			entry.sound.RollOffMinDistance = 10
			entry.sound.RollOffMaxDistance = 90
			entry.sound.Parent = part
		elseif kind == "Number" then
			local gui = Instance.new("BillboardGui")
			gui.AlwaysOnTop = false
			gui.Enabled = false
			gui.MaxDistance = NUMBER_CUTOFF.Mob
			gui.Size = UDim2.fromScale(3, 1.25) -- studs; pixel offsets stay zero
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Font = Enum.Font.GothamBlack
			label.TextScaled = true
			label.TextStrokeColor3 = Color3.fromRGB(19, 30, 57)
			label.Parent = gui
			gui.Parent = part
			entry.gui, entry.label = gui, label
		end
		part.Parent = folder
		entry.part = part
	end
	return entry
end

local function release(entry)
	if entry.beam then
		entry.beam.Enabled = false
	elseif entry.light then
		entry.light.Enabled = false
	elseif entry.sound then
		entry.sound:Stop()
		entry.sound.TimePosition = 0
	elseif entry.gui then
		entry.gui.Enabled = false
	else
		entry.part.Transparency = 1
	end
	table.insert(free[entry.kind], entry)
end

function Geometry.Warm()
	task.spawn(function()
		local targets = { { "Beam", 172 }, { "Kite", 24 }, { "Ball", 14 }, { "Number", 6 } }
		for _, target in targets do
			local kind, amount = table.unpack(target)
			while counts[kind] < amount do
				for _ = 1, math.min(8, amount - counts[kind]) do
					release(acquire(kind, true))
				end
				RunService.Heartbeat:Wait()
			end
		end
	end)
end

local function use(draw, key, kind)
	-- A cast can draw a beam and a solid for the same named accent in one frame.
	key = kind .. "/" .. key
	local entry = draw.parts[key]
	if not entry then
		entry = acquire(kind)
		if not entry then
			return nil
		end
		draw.parts[key] = entry
	end
	entry.frame = draw.frame
	return entry
end

function Geometry.Begin(draw)
	draw.frame += 1
end

function Geometry.Finish(draw)
	for key, entry in draw.parts do
		if entry.frame ~= draw.frame then
			release(entry)
			draw.parts[key] = nil
		end
	end
end

function Geometry.Clear(draw)
	for _, entry in draw.parts do
		release(entry)
	end
	table.clear(draw.parts)
end

local function transparency(opacity, tapered)
	local step = math.clamp(math.floor(opacity * 48 + 0.5), 0, 48)
	local key = step + (if tapered then 49 else 0)
	local value = sequences[key]
	if not value then
		local alpha = 1 - step / 48
		if tapered then
			value = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.22, 1 - (1 - alpha) * 0.28),
				NumberSequenceKeypoint.new(1, alpha),
			})
		else
			value = NumberSequence.new(alpha)
		end
		sequences[key] = value
	end
	return value
end

local function colorSequence(color)
	local sequence = colors[color]
	if not sequence then
		sequence = ColorSequence.new(color)
		colors[color] = sequence
	end
	return sequence
end

local function attachmentFrame(position, tangent, across)
	local axis = tangent.Unit
	local width = across - axis * across:Dot(axis)
	if width.Magnitude < 0.01 then
		width = axis:Cross(if math.abs(axis.Y) > 0.90 then Vector3.xAxis else Vector3.yAxis)
	end
	return CFrame.fromMatrix(position, axis, width.Unit)
end

function Geometry.Ribbon(draw, key, pointA, pointB, tangentA, tangentB, acrossA, acrossB, bendA, bendB, style)
	if style.opacity < 0.013 or (pointA - pointB).Magnitude < 0.015 then
		return
	end
	local entry = use(draw, key, "Beam")
	if not entry then
		return
	end
	entry.a.CFrame = attachmentFrame(pointA, tangentA, acrossA)
	entry.b.CFrame = attachmentFrame(pointB, tangentB, acrossB)
	local beam = entry.beam
	beam.CurveSize0 = bendA
	beam.CurveSize1 = bendB
	beam.Width0 = style.width
	beam.Width1 = style.widthEnd or style.width
	local opacity = transparency(style.opacity, style.tapered)
	if opacity ~= entry.opacity then
		beam.Transparency = opacity
		entry.opacity = opacity
	end
	local color = style.color
	if color ~= entry.color then
		beam.Color = colorSequence(color)
		entry.color = color
	end
	local light = illumination[color] or illumination[Geometry.Ice]
	local emission = style.emission or light[1]
	if emission ~= entry.emission then
		beam.LightEmission = emission
		entry.emission = emission
	end
	local brightness = style.brightness or light[2]
	if brightness ~= entry.brightness then
		beam.Brightness = brightness
		entry.brightness = brightness
	end
	local depth = style.depth or light[3]
	if depth ~= entry.depth then
		beam.ZOffset = depth
		entry.depth = depth
	end
	local billboard = style.billboard == true
	if billboard ~= entry.billboard then
		beam.FaceCamera = billboard
		entry.billboard = billboard
	end
	local segments = style.segments or 6
	if segments ~= entry.segments then
		beam.Segments = segments
		entry.segments = segments
	end
	if not beam.Enabled then
		beam.Enabled = true
	end
end

function Geometry.Stroke(draw, key, a, b, width, finishWidth, color, opacity, up, bend)
	local offset = b - a
	if offset.Magnitude < 0.015 then
		return
	end
	local direction = offset.Unit
	local normal = up or Vector3.yAxis
	if math.abs(direction:Dot(normal)) > 0.975 then
		normal = Vector3.xAxis
	end
	local side = direction:Cross(normal).Unit
	local tangentA, tangentB = direction, direction
	if bend then
		tangentA = (direction + side * bend).Unit
		tangentB = (direction - side * bend).Unit
	end
	local handle = if bend then offset.Magnitude * 0.5 else offset.Magnitude / 3
	Geometry.Ribbon(draw, key, a, b, tangentA, tangentB, tangentA:Cross(side), tangentB:Cross(side), handle, handle, {
		width = width,
		widthEnd = finishWidth,
		color = color,
		opacity = opacity,
		billboard = up == nil,
		tapered = width == 0,
	})
end

local function arcPoint(frame, angle, radius, height)
	return frame:PointToWorldSpace(Vector3.new(radius * math.sin(angle), height, -radius * math.cos(angle)))
end

function Geometry.Arc(draw, key, frame, radius, from, to, pieces, style)
	local increment = (to - from) / pieces
	local curveRatio = math.abs(4 / 3 * math.tan(increment / 4))
	local width = style.width
	for index = 1, pieces do
		local a = from + (index - 1) * increment
		local b = a + increment
		local middle = (a + b) / 2
		local limit = if style.limit then style.limit(middle) else math.huge
		if not style.crop or limit > 0.35 then
			local startRadius, endRadius, centerRadius = radius, radius, radius
			local slope0, slope1 = 0, 0
			if style.offsetAt then
				startRadius += style.offsetAt(a)
				endRadius += style.offsetAt(b)
				centerRadius += style.offsetAt(middle)
				slope0 = (style.offsetAt(a + 0.005) - style.offsetAt(a - 0.005)) / 0.01
				slope1 = (style.offsetAt(b + 0.005) - style.offsetAt(b - 0.005)) / 0.01
			end
			local preClipRadius, preClipEnd = startRadius, endRadius
			if style.crop then
				startRadius = math.min(startRadius, style.limit(a))
				endRadius = math.min(endRadius, style.limit(b))
			end
			local startWidth, endWidth, startHeight, endHeight = width, width, 0, 0
			if style.shape then
				startWidth, startHeight = style.shape(a)
				endWidth, endHeight = style.shape(b)
			end
			local center = arcPoint(frame, middle, math.min(centerRadius, limit), 0)
			local coverage = width + math.abs(increment) * math.min(centerRadius, limit) * 0.48
			if (style.crop or centerRadius <= limit) and (not style.visibleAt or style.visibleAt(center, coverage)) then
				local p = arcPoint(frame, a, math.max(0.05, startRadius), startHeight)
				local q = arcPoint(frame, b, math.max(0.05, endRadius), endHeight)
				local t0 = frame:VectorToWorldSpace(
					Vector3.new(
						startRadius * math.cos(a) + slope0 * math.sin(a),
						0,
						startRadius * math.sin(a) - slope0 * math.cos(a)
					)
				)
				local t1 = frame:VectorToWorldSpace(
					Vector3.new(
						endRadius * math.cos(b) + slope1 * math.sin(b),
						0,
						endRadius * math.sin(b) - slope1 * math.cos(b)
					)
				)
				local up0 = t0:Cross(frame.UpVector)
				local up1 = t1:Cross(frame.UpVector)
				if preClipRadius - startRadius > 0.30 or preClipEnd - endRadius > 0.30 then
					t0, t1 = (q - p).Unit, (q - p).Unit
					up0, up1 = t0:Cross(frame.UpVector), t1:Cross(frame.UpVector)
				end
				Geometry.Ribbon(
					draw,
					key .. index,
					p,
					q,
					t0,
					t1,
					up0,
					up1,
					startRadius * curveRatio,
					endRadius * curveRatio,
					{
						width = startWidth,
						widthEnd = endWidth,
						color = style.color,
						opacity = if style.intensity then style.opacity * style.intensity(middle) else style.opacity,
						billboard = style.billboard,
						emission = style.emission,
						brightness = style.brightness,
						depth = style.depth,
						segments = style.segments or 4,
					}
				)
			end
		end
	end
end

function Geometry.Solid(draw, key, kind, frame, size, color, opacity)
	if opacity < 0.013 then
		return
	end
	local entry = use(draw, key, kind)
	if not entry then
		return
	end
	local part = entry.part
	part.CFrame = frame
	part.Size = size
	part.Color = color
	part.Transparency = 1 - math.clamp(opacity, 0, 1)
end

function Geometry.Light(draw, position, range, brightness)
	local entry = use(draw, "impactLight", "Light")
	if entry then
		entry.part.Position = position
		entry.light.Brightness = brightness
		entry.light.Range = range
		entry.light.Enabled = true
	end
end

function Geometry.AudioSource()
	local entry = acquire("Sound")
	if not entry then
		return nil, nil, nil
	end
	return entry.part, entry.sound, function()
		release(entry)
	end
end

local function numberCutoff(target)
	if type(target) == "number" then
		return target
	end
	local cutoff = NUMBER_CUTOFF.Mob
	local model = nil
	if typeof(target) == "Instance" then
		model = target
	elseif type(target) == "string" then
		if NUMBER_CUTOFF[target] then
			return NUMBER_CUTOFF[target]
		end
		if string.sub(target, -9) == ".Guardian" then
			cutoff = NUMBER_CUTOFF.Guardian
		end
	end
	if model then
		if model:GetAttribute("EnemyGuardian") then
			cutoff = NUMBER_CUTOFF.Guardian
		end
		local plate = model:GetAttribute("EnemyPlateCutoff")
		if type(plate) == "number" and plate > 0 then
			cutoff = math.min(cutoff, plate)
		end
	end
	return cutoff
end

-- `target` names what the number belongs to: an EnemyId ("<Zone>.Guardian" reads as a
-- guardian), an actor model (its EnemyGuardian and EnemyPlateCutoff attributes apply),
-- a role key from NumberCutoff, or an explicit stud cutoff. Omitted means an ordinary mob.
function Geometry.DamageNumber(draw, key, point, amount, critical, opacity, scale, target)
	local entry = use(draw, key, "Number")
	if not entry then
		return
	end
	local cutoff = numberCutoff(target)
	if entry.gui.MaxDistance ~= cutoff then
		entry.gui.MaxDistance = cutoff
	end
	scale = scale or 1
	if entry.scale ~= scale then
		entry.gui.Size = UDim2.fromScale(3 * scale, 1.25 * scale)
		entry.scale = scale
	end
	entry.part.Position = point
	entry.label.Text = tostring(amount)
	entry.label.TextColor3 = if critical then Color3.fromRGB(255, 236, 170) else Geometry.Ice
	entry.label.TextTransparency = 1 - opacity
	entry.label.TextStrokeTransparency = 1 - opacity * 0.82
	entry.gui.Enabled = true
end

return Geometry
