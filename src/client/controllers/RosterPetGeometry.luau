-- Temporary cast bodies. The server supplies each travel interval and planted volume.
-- Grade, reflections, sparks, mist and tails from Unreal are bound by RosterPetEffects.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Profiles = require(ReplicatedStorage.Shared.Pets.RosterCastProfiles)

local Geometry = {}
local Recipe = {}
local profiled
local pooled = { Block = {}, Cylinder = {}, Ball = {}, Wedge = {} }
local poolLimit = { Block = 168, Cylinder = 12, Ball = 52, Wedge = 96 }
local up = Vector3.yAxis
local twoPi = 2 * math.pi
local quarter = math.pi / 2
local white = Color3.new(1, 1, 1)
local neon = Enum.Material.Neon
local opaque = Enum.Material.SmoothPlastic
local glass = Enum.Material.Glass
local metal = Enum.Material.Metal

local function palette(shadow, body, bright)
	return {
		dark = Color3.fromHex(shadow),
		body = Color3.fromHex(body),
		light = Color3.fromHex(bright),
	}
end

local palettes = {
	S04 = palette("134B41", "38BA8C", "AFFFDC"),
	S05 = palette("153E38", "44A971", "ABEF95"),
	S06 = palette("4C3863", "AA6B72", "FFCA98"),
	S07 = palette("1B2853", "4C7BC6", "9AF2F6"),
	S08 = palette("4B3440", "B16E53", "FFD19C"),
	S09 = palette("184967", "5F9DCC", "D0F9FF"),
	S10 = palette("442953", "9B67B8", "FFF388"),
	S11 = palette("2C4268", "859CBA", "E0F9DC"),
	S12 = palette("12395A", "267BA2", "9DEDDD"),
	S13 = palette("453447", "B46B65", "FFB59B"),
}

local pairSockets = {
	S05 = { "VaporOutletL", "VaporOutletR" },
	S06 = { "TuningTipL", "TuningTipR" },
	S10 = { "CastOriginL", "CastOriginR" },
	S11 = { "CastOriginL", "CastOriginR" },
}

local function unit(value, fallback)
	return if value.Magnitude > 0.001 then value.Unit else fallback
end

local function flat(value, fallback)
	return unit(Vector3.new(value.X, 0, value.Z), fallback or -Vector3.zAxis)
end

local function orient(point, direction)
	local normal = unit(direction, -Vector3.zAxis)
	return CFrame.lookAlong(point, normal, if math.abs(normal.Y) > 0.98 then Vector3.zAxis else up)
end

local function blend(value)
	local x = math.clamp(value, 0, 1)
	return x * x * (3 - 2 * x)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function envelope(value)
	return math.sin(math.pi * math.clamp(value, 0, 1))
end

local function primitive(state, kind, name, frame, size, color, alpha, material)
	if alpha >= 0.99 then
		return
	end
	local pool = state.parts[kind]
	local n = (state.used[kind] or 0) + 1
	state.used[kind] = n
	local p = pool[n]
	if not p then
		p = table.remove(pooled[kind])
		if not p then
			p = Instance.new(if kind == "Wedge" then "WedgePart" else "Part")
			if kind == "Cylinder" or kind == "Ball" then
				p.Shape = Enum.PartType[kind]
			end
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		end
		pool[n] = p
	end
	p.Name = name
	p.Size = Vector3.new(math.max(0.025, size.X), math.max(0.025, size.Y), math.max(0.025, size.Z))
	p.CFrame = frame
	p.Color = color
	p.Material = material
	p.Transparency = math.clamp(alpha, 0, 1)
	if not p.Parent then
		p.Parent = state.folder
	end
end

local function block(c, name, frame, size, color, alpha, material)
	primitive(c, "Block", name, frame, size, color, alpha + c.fade, material or opaque)
end

local function bevel(c, name, frame, size, color, alpha, material)
	primitive(c, "Wedge", name, frame, size, color, alpha + c.fade, material or opaque)
end

local function sphere(c, name, frame, size, color, alpha, material)
	primitive(c, "Ball", name, frame, size, color, alpha + c.fade, material or glass)
end

local function line(c, name, a, b, width, height, color, alpha, material)
	local delta = b - a
	if delta.Magnitude > 0.015 then
		block(
			c,
			name,
			orient(a:Lerp(b, 0.5), delta),
			Vector3.new(width, height, delta.Magnitude + 0.04),
			color,
			alpha or 0,
			material
		)
	end
end

local function blade(c, name, origin, length, width, rise, angle, color, alpha)
	local f = origin * CFrame.Angles(0, 0, angle)
	bevel(c, name, f, Vector3.new(width, rise, length), color or c.ink.body, alpha or 0.1)
	line(
		c,
		name .. " Leading Edge",
		f.Position - f.LookVector * length * 0.45 + f.UpVector * rise * 0.37,
		f.Position + f.LookVector * length * 0.48 - f.UpVector * rise * 0.23,
		0.10,
		0.08,
		c.ink.light,
		0.06,
		neon
	)
end

local function outline(c, name, n, method, thick, color, alpha, height)
	local last
	for i = 0, n do
		local point = method(i / n, i)
		if last then
			line(c, name, last, point, thick, height or thick, color, alpha, neon)
		end
		last = point
	end
end

local function strand(c, name, center, facing, width, height, length, phase, count)
	if width <= 0.015 then
		return
	end
	local frame = orient(center, facing)
	outline(c, name, count, function(t)
		local x = (2 * t - 1) * width
		return frame:PointToWorldSpace(Vector3.new(x, height * math.sin(math.pi * t), length * x * x / (width * width) + phase))
	end, 0.17, c.ink.light, 0.08)
end

local function groundRange(c, center, direction, distance)
	if not c.ray or distance <= 0.05 then
		return distance
	end
	local key = string.format("%.2f,%.2f|%.2f,%.2f|%.2f", center.X, center.Z, direction.X, direction.Z, distance)
	local limit = c.clips[key]
	if not limit then
		local hit = Workspace:Raycast(center + up * 1.25, direction * distance, c.ray)
		limit = if hit then math.max(0.04, hit.Distance - 0.04) else distance
		c.clips[key] = limit
	end
	return limit
end

local function spokes(c, center, angle, radius, height)
	local direction = c.direction * math.cos(angle) + c.right * math.sin(angle)
	local limit = groundRange(c, center, direction, c.radius)
	return center + direction * math.min(radius, limit) + up * height
end

local function rim(c, name, center, radius, height, start, span, count, width, color, alpha)
	outline(c, name, count, function(t)
		return spokes(c, center, start + t * span, radius, height)
	end, width, color, alpha)
end

local function fieldRibs(c, name, radius, y, height, pieces, twist, tilt, alpha)
	for i = 0, pieces - 1 do
		local angle = i / pieces * twoPi + twist
		local position = spokes(c, c.center, angle, radius, y + height * 0.5)
		local f = orient(position, flat(position - c.center, c.direction)) * CFrame.Angles(tilt, 0, 0)
		bevel(c, name, f, Vector3.new(1.05, height, 1.3), c.ink.body, alpha or 0.1, glass)
		line(
			c,
			name .. " Edge",
			position - up * height * 0.32,
			position + f.UpVector * height * 0.52,
			0.11,
			0.11,
			c.ink.light,
			0.12,
			neon
		)
	end
end

local function frameAt(c, ground, y)
	return orient(ground + up * y, c.direction)
end

local function band(c, name, center, direction, width, height, thickness, rise, pieces, skew)
	local frame = orient(center + up * rise, direction)
	for i = 1, pieces do
		local t = ((i - 0.5) / pieces * 2 - 1)
		local f = frame * CFrame.new(t * width * 0.5, height * 0.47 + math.abs(t) * skew, 0) * CFrame.Angles(0, t * 0.12, 0)
		bevel(c, name, f, Vector3.new(width / pieces * 0.94, height, thickness), c.ink.dark, 0.12)
		line(
			c,
			name .. " Crest",
			f:PointToWorldSpace(Vector3.new(-width / pieces * 0.42, height * 0.40, -thickness * 0.26)),
			f:PointToWorldSpace(Vector3.new(width / pieces * 0.42, height * 0.40, -thickness * 0.26)),
			0.14,
			0.12,
			c.ink.light,
			0.13,
			neon
		)
	end
end

local function discPlate(c, name, center, radius, height, y, color, alpha)
	primitive(
		c,
		"Cylinder",
		name,
		frameAt(c, center, y) * CFrame.Angles(0, 0, quarter),
		Vector3.new(height, radius * 2, radius * 2),
		color,
		alpha + c.fade,
		glass
	)
end

local function lens(c, name, frame, width, height, depth, alpha)
	sphere(c, name, frame, Vector3.new(width, height, depth), c.ink.body, alpha)
	local n = if c.reduced then 8 else 15
	outline(c, name .. " Bevel", n, function(t)
		local angle = t * twoPi
		return frame:PointToWorldSpace(Vector3.new(math.cos(angle) * width * 0.49, math.sin(angle) * height * 0.49, -depth * 0.16))
	end, 0.11, c.ink.light, math.min(0.92, alpha - 0.13))
end

local function fold(c, name, frame, width, height, depth, alpha)
	local x, y = width * 0.5, height * 0.5
	outline(c, name .. " Edge", 6, function(_, i)
		local angle = i * twoPi / 6
		return frame:PointToWorldSpace(Vector3.new(x * math.cos(angle), y * math.sin(angle), -depth * (i % 2)))
	end, 0.16, c.ink.light, alpha)
	bevel(
		c,
		name .. " Lip",
		frame * CFrame.new(0, -y * 0.45, depth * 0.14),
		Vector3.new(width * 0.8, height * 0.43, depth),
		c.ink.dark,
		alpha + 0.12
	)
end

local function flash(c, name, frame, size, alpha)
	block(c, name, frame, size, c.ink.light:Lerp(white, 0.30), alpha, neon)
end

local function braced(c, name, frame, width, height, length, twist)
	bevel(c, name, frame * CFrame.Angles(0, 0, twist or 0), Vector3.new(width, height, length), c.ink.dark, 0.12, metal)
	local n = if c.reduced then 2 else 4
	for i = 1, n do
		local t = (i - 0.5) / n - 0.5
		flash(c, name .. " Pin", frame * CFrame.new(t * width, height * 0.42, -length * 0.28), Vector3.new(0.26, 0.18, 0.28), 0.16)
	end
end

local function cloud(c, name, frame, width, height, length, alpha, lobes)
	for i = 1, lobes do
		local z = (i % 2) * length * 0.17
		local x = ((i - 0.5) / lobes - 0.5) * width
		sphere(
			c,
			name,
			frame * CFrame.new(x, height * 0.12 * math.cos(i * 2), z),
			Vector3.new(width / lobes * 1.8, height * (0.86 + 0.14 * math.cos(i)), length),
			if i % 2 == 0 then c.ink.dark else c.ink.body,
			alpha
		)
	end
end

local function wire(c, name, frame, width, height, length, stagger, pieces)
	outline(c, name, pieces, function(t, i)
		local zig = if i % 2 == 0 then 1 else -1
		return frame:PointToWorldSpace(Vector3.new(width * (t - 0.5), height * zig + height, -length * t + stagger * (i % 3)))
	end, 0.13, c.ink.light, 0.08, 0.16)
end

local function aperture(c, name, position, width, height, faces, spin)
	fold(c, name, orient(position, faces) * CFrame.Angles(0, 0, spin), width, height, 0.40, 0.08)
end

local function wake(c, start, finish, width, height, sharpen)
	local dir = flat(finish - start, c.direction)
	local right = dir:Cross(up)
	for _, sign in ipairs({ -1, 1 }) do
		local endPoint = finish + right * sign * width
		local mid = start:Lerp(finish, 0.62) + right * sign * width * 0.43
		line(c, "Wake Root", start + up * height * 0.25, mid + up * height, 0.18, 0.17, c.ink.dark, 0.18)
		line(c, "Wake Separation", mid + up * height, endPoint + up * height * 0.44, 0.11, 0.10, c.ink.light, sharpen, neon)
	end
end

local function sails(c, center, direction, half, curves, spread, height)
	local frame = orient(center, direction)
	for i = 1, curves do
		local t = ((i - 0.5) / curves * 2 - 1)
		local f = frame
			* CFrame.new(t * half, height * 0.68 * (1 - math.abs(t)), math.abs(t) * spread)
			* CFrame.Angles(-0.23, t * 0.50, t * 0.28)
		blade(c, "Wind Sail", f, math.max(0.8, height * 4.1), half * 1.55 / curves, height * (1.0 - 0.40 * math.abs(t)), t * 0.23)
	end
end

local function fieldCenter(c)
	return (c.release.plantGround and c.release.plantGround[c.beat])
		or (c.release.strikeCenters and c.release.strikeCenters[c.beat])
		or c.release.groundOrigin
		or c.release.areaOrigin
end

local function sectorBase(c)
	return c.release.groundOrigin or c.release.areaOrigin
end

local function sampleLane(c, sweep)
	local length = math.max(0.01, sweep.endsAt - sweep.startsAt)
	local phase = math.clamp((c.now - sweep.startsAt) / length, 0, 1)
	local point = sweep.start:Lerp(sweep.finish, phase)
	local direction = flat(sweep.finish - sweep.start, c.direction)
	local old = sweep.start:Lerp(sweep.finish, math.max(0, phase - 0.22))
	return point, direction, sweep.width * 0.5, phase, old
end

local function familySource(c, frame, progress, traveling)
	if c.profile then
		profiled.DrawSource(c, frame, progress, traveling)
		return
	end
	local slot = c.move.slot
	local length = (0.56 + progress * 0.90) * (if slot >= 4 then 1.32 else 1)
	local body = frame * CFrame.new(0, 0, -0.33 - 0.46 * progress)
	local a = 0.07 + (1 - progress) * 0.25
	local pair = pairSockets[c.pet.Id]
	local twoSides = pair and not traveling and c.accept.actor ~= "Player"
	local l = if twoSides then c.socket(pair[1]) else body * CFrame.new(-length * 0.44, 0, 0)
	local r = if twoSides then c.socket(pair[2]) else body * CFrame.new(length * 0.44, 0, 0)
	l, r = l or body, r or body
	local id = c.pet.Id
	if id == "S04" then
		blade(
			c,
			"Banked Heel Edge",
			body * CFrame.Angles(0, 0, -0.51 + 0.55 * progress),
			length * 2.3,
			length * 0.64,
			length * 0.69,
			(slot - 3) * 0.11
		)
	elseif id == "S05" then
		cloud(c, "Cupped Vapor", l, length * 1.2, length * 0.74, length, a + 0.24, 2)
		cloud(c, "Cupped Vapor", r, length * 1.2, length * 0.68, length * 0.9, a + 0.25, 2)
	elseif id == "S06" then
		local lift = 0.12 * math.sin(progress * twoPi * (2 + slot))
		blade(c, "Tuning Tongue", l * CFrame.new(0, lift, 0), length * 1.6, length * 0.31, length * 0.39, -0.54)
		blade(c, "Tuning Tongue", r * CFrame.new(0, -lift, 0), length * 1.6, length * 0.31, length * 0.39, 0.54)
	elseif id == "S07" then
		fold(
			c,
			"Loaded Fold",
			body * CFrame.Angles(0, 0, slot * 0.23 * (1 - progress)),
			length * 1.4,
			length * 1.05,
			length * 0.4,
			a
		)
	elseif id == "S08" then
		braced(
			c,
			"Preloaded Rivet Plate",
			body * CFrame.Angles(0.31 * (1 - progress), 0, 0),
			length * 1.48,
			length * 0.61,
			length * 1.6,
			0.07 * slot
		)
	elseif id == "S09" then
		local f = body * CFrame.Angles(slot * -0.08, 0, 0)
		bevel(c, "Iced Breath Needle", f, Vector3.new(length * 0.67, length * 0.69, length * 1.9), c.ink.body, a, glass)
		bevel(
			c,
			"Iced Needle Facet",
			f * CFrame.Angles(0, 0, 0.73),
			Vector3.new(length * 0.42, length * 0.46, length * 1.7),
			c.ink.light,
			a + 0.13,
			neon
		)
	elseif id == "S10" then
		wire(
			c,
			"Between Quills",
			orient(l.Position:Lerp(r.Position, 0.5), body.LookVector),
			math.max(length, (l.Position - r.Position).Magnitude),
			length * 0.20,
			length * 0.2,
			0.18,
			7
		)
		blade(c, "Quill Chip", body, length * 1.4, length * 0.30, length * 0.42, 0.3)
	elseif id == "S11" then
		lens(c, "Compressed Cheek Seal", if slot % 2 == 0 then l else r, length * 1.52, length * 1.20, length * 0.56, a + 0.19)
	elseif id == "S12" then
		sails(c, body.Position, body.LookVector, length * 0.75, 2, 0.31, length * 0.50)
	else
		bevel(
			c,
			"Beak Chisel Slug",
			body * CFrame.Angles(-0.55 * progress, 0, 0),
			Vector3.new(length * 0.69, length * 0.72, length * 1.86),
			c.ink.dark,
			a
		)
		flash(c, "Chisel Ridge", body * CFrame.new(0, 0.14, -0.36), Vector3.new(length * 0.39, 0.12, length * 0.94), 0.08)
	end
end

-- Zipjack. Long blades split from the heel edge into open, thin wakes.
function Recipe.WindKick(c)
	local base = sectorBase(c)
	local reach = c.radius * (0.20 + 0.80 * c.arrival)
	local head = spokes(c, base, lerp(-c.half, c.half, c.arrival), reach, 0.48)
	local f = orient(head, c.direction)
	sails(c, head, c.direction, 2.2, 3, 0.38, 0.72)
	rim(c, "Heel Rake", base, reach, 0.33, -c.half, c.half * 2, c.detail, 0.20, c.ink.light, 0.10)
	rim(c, "Rake Wake", base, reach * 0.76, 0.21, -c.half, c.half * 1.62, c.detail, 0.10, c.ink.dark, 0.14)
	return f
end

function Recipe.SlipstreamDash(c, point, direction, half, progress, trail, beat)
	local f = orient(point + up * 0.64, direction)
	sails(c, f.Position, direction, half * 0.92, if c.reduced then 3 else 5, 2.2, if beat == 1 then 0.98 else 0.64)
	wake(c, trail, point, half * 0.94, 0.37 + (1 - progress) * 0.45, if beat == 1 then 0.10 else 0.37)
	return f
end

function Recipe.Turnstile(c)
	local radius = c.radius * (0.39 + c.arrival * 0.61)
	local spin = c.age * 5.0
	local head = spokes(c, c.center, spin, radius, 0.38)
	rim(c, "Pivot Race", c.center, radius, 0.22, spin - twoPi, twoPi, c.detail + 3, 0.14, c.ink.dark, 0.07)
	for _, angle in ipairs({ spin, spin + math.pi }) do
		local start = spokes(c, c.center, angle, radius * 0.2, 0.35)
		local tip = spokes(c, c.center, angle + 0.46, radius, 0.62)
		local frame = orient(start:Lerp(tip, 0.5), tip - start)
		blade(c, "Centrifugal Arm", frame, (tip - start).Magnitude, 0.62, 0.81, -0.33)
	end
	return orient(head, head - c.center)
end

function Recipe.Overtake(c, point, direction, half, progress, trail, beat)
	local f = orient(point + up * (if beat == 1 then 0.60 else 1.10), direction)
	local tilt = if beat == 1 then -0.33 else 0.31
	for _, sign in ipairs({ -1, 1 }) do
		blade(
			c,
			"Opposite Wake Wing",
			f * CFrame.new(half * sign * 0.48, 0, 0),
			2.5 + progress * 1.5,
			half * 0.83,
			0.76,
			sign * tilt
		)
	end
	wake(c, trail, point, half, 0.54, 0.19)
	return f
end

function Recipe.LastLap(c)
	local spin = c.arrival * twoPi - math.pi
	local radius = c.radius * 0.94
	local head = spokes(c, c.center, spin, radius, 0.8)
	local f = orient(head, c.direction * -math.sin(spin) + c.right * math.cos(spin))
	rim(
		c,
		"Lap Traces",
		c.center,
		radius,
		0.20,
		-math.pi,
		math.max(0.001, c.arrival) * twoPi,
		c.detail + 4,
		0.15,
		c.ink.light,
		0.14
	)
	if c.waiting then
		blade(c, "Lap Heel", f, 3.4, 0.68, 0.72, -0.26)
	else
		local progress = blend(c.hitAge / 0.48)
		local side = c.radius * lerp(-0.95, 0.95, progress)
		local width = math.sqrt(math.max(0.02, c.radius ^ 2 - side ^ 2)) * 2
		head = c.center + c.direction * side + up * 0.56
		f = orient(head, c.direction)
		sails(c, head, c.direction, width * 0.50, 5, 0.52, 1.05 * (1 - 0.42 * progress))
	end
	return f
end

-- Mistcloak. Dim underlying vapor volumes descend and bead instead of reading
-- as a series of bright cloned shock rings.
function Recipe.MistDart(c)
	local r = c.radius * (0.14 + c.arrival * 0.76)
	cloud(c, "Scalloped Vapor Bloom", frameAt(c, c.center, 0.56), r * 1.85, 1.12, r * 1.71, 0.61, 5)
	rim(c, "Settling Seed Bloom", c.center, r, 0.16, 0, twoPi, c.detail + 4, 0.13, c.ink.light, 0.37)
	return frameAt(c, c.center, 0.77)
end

function Recipe.VaporCloak(c, point, direction, half, progress, trail, beat)
	local f = orient(point + up * (if beat == 1 then 1.15 else 0.79), direction)
	cloud(c, "Rolling Blanket", f, half * 1.9, 1.54, 3.2, 0.58, if c.reduced then 3 else 7)
	cloud(c, "Blanket Underfold", orient(trail:Lerp(point, 0.68) + up * 0.59, direction), half * 1.7, 0.76, 2.2, 0.66, 4)
	strand(c, "Vapor Leading Curl", point, direction, half * 0.90, 0.70, -1.5, progress * 0.2, 8)
	return f
end

function Recipe.CondensationTrap(c)
	local drop = blend((c.hitAge + 0.18) / 0.45)
	local y = lerp(3.5, 0.40, drop)
	local radius = c.radius * 0.84
	cloud(c, "Condensation Shelf", frameAt(c, c.center, y), radius * 1.9, 0.85 + drop * 0.31, radius * 1.35, 0.57, 5)
	local n = if c.reduced then 7 else 14
	for i = 1, n do
		local a = i * 2.39996
		local p = spokes(c, c.center, a, radius * math.sqrt(i / n), y - 0.22)
		sphere(c, "Condensing Bead", CFrame.new(p), Vector3.new(0.31, 0.65, 0.32), c.ink.light, 0.33)
	end
	return frameAt(c, c.center, y)
end

function Recipe.TailwindInversion(c)
	local base = sectorBase(c)
	local r = c.radius * (if c.waiting then c.arrival else 1 - 0.78 * blend(c.hitAge / 0.42))
	local a = math.max(0.01, c.half * 0.85)
	for _, sign in ipairs({ -1, 1 }) do
		local p = spokes(c, base, sign * a * 0.55, r * 0.71, 0.84)
		cloud(c, "Retracting Lobe", orient(p, base - p), c.radius * 0.71, 1.39, c.radius * 0.25, 0.59, 3)
	end
	rim(c, "Reversed Vapor Edge", base, r, 0.27, -a, a * 2, c.detail, 0.17, c.ink.light, 0.28)
	return orient(spokes(c, base, 0, r, 0.84), -c.direction)
end

function Recipe.ClosedWeather(c)
	local top = math.max(0.85, 8.5 - c.beat * 1.82)
	local y = if c.waiting then top else lerp(top, 0.30, blend(c.hitAge / 0.50))
	local pieces = if c.reduced then 8 else 14
	for i = 1, pieces do
		local angle = i * twoPi / pieces
		local p = spokes(c, c.center, angle, c.radius * 0.88, y)
		local span = c.radius * twoPi / pieces
		local f = orient(p, p - c.center) * CFrame.Angles(-0.35, 0, 0)
		sphere(c, "Dome Scallop", f, Vector3.new(span * 1.19, 1.35, c.radius * 0.26), c.ink.body, 0.64)
		if i % 2 == 0 then
			line(c, "Descending Lobe Edge", p - up * 1.56, p, 0.17, 0.15, c.ink.light, 0.37, neon)
		end
	end
	cloud(c, "Dome Crown", frameAt(c, c.center, y + 1.0), c.radius * 1.0, 1.6, c.radius * 1.25, 0.67, 4)
	return frameAt(c, c.center, y)
end

-- Fennecho. Alternating copper tongues meet in raised, stationary nodes.
function Recipe.ForkFlick(c)
	local base = sectorBase(c)
	local r = c.radius * c.arrival
	for _, sign in ipairs({ -1, 1 }) do
		rim(
			c,
			"Offset Tuning Front",
			base + c.right * sign * 0.27,
			r,
			0.42 + sign * 0.18,
			-c.half + sign * 0.08,
			c.half * 2,
			c.detail,
			0.18,
			if sign == -1 then c.ink.body else c.ink.light,
			0.12
		)
	end
	local p = spokes(c, base, lerp(-0.72, 0.64, c.arrival), r, 0.54)
	blade(c, "Fork Meeting Tooth", orient(p, c.direction), 1.8, 0.45, 0.56, 0.43)
	return orient(p, c.direction)
end

function Recipe.TremoloBurst(c)
	local phase = c.beat * 0.68 + blend(c.hitAge / 0.35)
	for i, sign in ipairs({ -1, 1 }) do
		local r = c.radius * lerp(0.72, 0.95, 0.5 + math.sin(phase * 5 + i) * 0.5)
		rim(
			c,
			"Tremolo Tuning Wall",
			c.center,
			r,
			0.91 + sign * 0.34,
			sign * 0.22,
			twoPi - 0.31,
			c.detail + 4,
			if i == 1 then 0.24 else 0.12,
			if sign == 1 then c.ink.light else c.ink.dark,
			0.15
		)
	end
	fieldRibs(c, "Tremolo Posts", c.radius * 0.63, 0.15, 1.15 + 0.45 * math.sin(phase * 8), 8, phase, 0.35, 0.25)
	return frameAt(c, c.center, 1.03)
end

function Recipe.SilentInterval(c)
	local inner = if c.waiting then c.radius * 0.91 else c.radius * (1 - blend(c.hitAge / 0.48))
	rim(c, "Silent Boundary", c.center, c.radius * 0.95, 0.49, 0, twoPi, c.detail + 5, 0.23, c.ink.dark, 0.06)
	rim(c, "Inward Sound Line", c.center, inner, 0.61, 0, twoPi, c.detail + 3, 0.13, c.ink.light, 0.23)
	return frameAt(c, c.center, 0.81)
end

function Recipe.Countertone(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.8, direction)
	local reflection = if progress < 0.5 then 0.6 + 3 * progress else 1.1
	strand(c, "Outgoing Tone", point + direction * reflection, direction, half * 0.94, 1.35, 0.76, 0, 11)
	strand(c, "Reflected Tone", point - direction * reflection, -direction, half * 0.94, 1.15, 0.76, 0, 11)
	block(c, "Interference Stripe", f * CFrame.Angles(0, 0, 0.1), Vector3.new(half * 1.83, 0.39, 0.76), c.ink.dark, 0.27)
	for i = -2, 2 do
		flash(
			c,
			"Pressure Node",
			orient(point + f.RightVector * i * half / 2.6 + up * (0.71 + 0.14 * math.cos(i * 2)), direction),
			Vector3.new(0.34, 0.46, 0.65),
			0.17
		)
	end
	line(c, "Reflected Wake", trail + up * 0.25, point + up * 0.25, 0.22, 0.12, c.ink.body, 0.38)
	return f
end

function Recipe.StandingChoir(c)
	local r, count = c.radius, c.detail + 5
	local shift = c.age * 2.3 + c.beat * 0.7
	for _, sign in ipairs({ -1, 1 }) do
		outline(c, "Bent Wave Surface", count, function(t)
			local angle = t * twoPi
			return spokes(
				c,
				c.center,
				angle,
				r * (0.76 + 0.17 * math.cos(angle * 2.0) * sign),
				1.52 + 0.90 * math.sin(angle * 3 + sign * shift)
			)
		end, 0.25, if sign < 0 then c.ink.dark else c.ink.body, 0.12, 0.38)
	end
	local head
	for i = 1, (if c.reduced then 4 else 7) do
		local a = shift + i * 0.52
		local p = spokes(c, c.center, a, r * 0.78, 1.6 + 0.45 * math.sin(a * 3))
		local f = orient(p, p - c.center) * CFrame.Angles(0, 0, a)
		flash(c, "Traveling Antinode", f, Vector3.new(0.42, 0.66, 0.57), 0.10)
		head = head or f
	end
	return head
end

-- Switchstep. Folded apertures have stationary world pins or a snapped leg
-- of travel. The floor trace is distinct from the independently moving seam.
function Recipe.PadSweep(c)
	local base = sectorBase(c)
	for i = 1, 5 do
		local a = lerp(-c.half * 0.86, c.half * 0.86, (i - 1) / 4)
		local r = c.radius * lerp(0.43, 0.99, blend(c.arrival * 1.3 - i * 0.08))
		local p = spokes(c, base, a, r, 0.92)
		aperture(c, "Closing Pad Fold", p, 2.2, 1.31, p - base, a * 0.67 + c.arrival * 0.93)
	end
	rim(c, "Pad Fold Reach", base, c.radius * c.arrival, 0.15, -c.half, c.half * 2, c.detail, 0.11, c.ink.body, 0.33)
	return frameAt(c, spokes(c, base, 0, c.radius * c.arrival, 0.68), 0)
end

function Recipe.SwitchbackSpool(c, point, direction, half, progress, trail, _, pass)
	local right = direction:Cross(up)
	local bend = if pass == 1 then envelope(progress) else -envelope(progress)
	local head = point + right * bend * half * 0.53
	local f = orient(head + up * 0.86, direction)
	fold(c, "Stitch Runner", f * CFrame.Angles(0, 0, bend * 0.80), 3.6, 2.03, 0.57, 0.09)
	line(c, "Zigzag Seam", trail + up * 0.18, head + up * 0.37, 0.25, 0.22, c.ink.light, 0.16, neon)
	line(c, "Closed Spool Width", point + up * 0.19 - right * half, point + up * 0.19 + right * half, 0.16, 0.18, c.ink.body, 0.16)
	return f
end

function Recipe.SwapPrint(c)
	local t = blend((c.hitAge + 0.28) / 0.56)
	local left = c.center + c.right * c.radius * lerp(-0.63, 0.63, t) + c.direction * envelope(t) * 3.4
	local right = c.center - c.right * c.radius * lerp(-0.63, 0.63, t) - c.direction * envelope(t) * 3.4
	aperture(c, "Left Printed Door", left + up * 1.05, 3.6, 2.1, c.direction, t * math.pi)
	aperture(c, "Right Printed Door", right + up * 1.05, 3.6, 2.1, c.direction, -t * math.pi)
	line(c, "Transposition Seam", left + up * 0.35, right + up * 0.35, 0.18, 0.24, c.ink.light, 0.22, neon)
	return frameAt(c, left, 1.25)
end

function Recipe.UpsideStep(c)
	local t = blend((c.hitAge + 0.31) / 0.48)
	local top = c.center + up * 7.0
	local head = top:Lerp(c.center + up * 0.61, t)
	fold(c, "High Pad Fold", orient(top, -up), c.radius * 0.80, c.radius * 0.61, 0.64, 0.26)
	fold(c, "Transferred Fold", orient(head, up), c.radius * (0.43 + t * 0.45), c.radius * (0.36 + t * 0.32), 0.52, 0.07)
	for _, sign in ipairs({ -1, 1 }) do
		line(c, "Transfer Column", head + c.right * sign * 2.4, top + c.right * sign * 3.6, 0.13, 0.18, c.ink.body, 0.31)
	end
	return orient(head, -up)
end

function Recipe.FourCornerTransit(c)
	local r = c.radius * 0.74
	local corners = { -math.pi * 0.75, -math.pi * 0.25, math.pi * 0.25, math.pi * 0.75 }
	local phase = math.clamp((c.hitAge + 0.20) / 0.53, 0, 1)
	for i, angle in ipairs(corners) do
		local p = spokes(c, c.center, angle, r, 1.26)
		aperture(c, "Fixed Transit Pad", p, 3.8, 2.16, c.center - p, (i % 2) * 0.51 + 0.22)
	end
	local side = lerp(-r * 0.95, r * 0.95, phase)
	local p = c.center + c.right * side + up * 0.68
	local length = math.sqrt(math.max(0.01, r * r - side * side))
	line(c, "Zipper Closure", p - c.direction * length, p + c.direction * length, 0.38, 0.40, c.ink.light, 0.10, neon)
	for i = -3, 3 do
		local f = orient(p + c.direction * i * length / 3.5, c.right) * CFrame.Angles(0, 0, i % 2 * 0.65)
		bevel(c, "Transit Stitch Tooth", f, Vector3.new(0.92, 0.91, 1.6), c.ink.dark, 0.15)
	end
	return orient(p, c.right)
end

-- Rivetclaw. These low, broad steel heads carry stamped recesses and raised
-- lugs. The moving slab, jaw closure and reverse repair have different mass.
function Recipe.RivetJab(c)
	local base = sectorBase(c)
	local r = c.radius * c.arrival
	local p = spokes(c, base, 0, r * 0.82, 0.66)
	local f = orient(p, c.direction)
	for i = -1, 1 do
		braced(
			c,
			"Jab Flattens Foreplate",
			f * CFrame.new(i * (1.06 + c.arrival * 1.13), 0, math.abs(i) * 0.67),
			1.86,
			0.97,
			1.43,
			i * 0.18 * (1 - c.arrival)
		)
	end
	rim(c, "Stamped Sector Dent", base, r, 0.19, -c.half, c.half * 2, c.detail, 0.18, c.ink.dark, 0.17)
	return f
end

function Recipe.PileDriverWave(c, point, direction, half, progress)
	local f = orient(point + up * 0.80, direction)
	local pieces = if c.reduced then 5 else 9
	for i = 1, pieces do
		local t = (i - 0.5) / pieces * 2 - 1
		braced(
			c,
			"Segmented Driver Plate",
			f * CFrame.new(t * half, -math.abs(t) * 0.38, math.abs(t) * (0.42 + progress)),
			half * 1.79 / pieces,
			1.19,
			2.24,
			t * 0.28
		)
	end
	return f
end

function Recipe.CatchAndSet(c)
	local grip = blend((c.hitAge + 0.23) / 0.38)
	local wide = c.radius * lerp(0.86, 0.13, grip)
	for _, sign in ipairs({ -1, 1 }) do
		local f = frameAt(c, c.center + c.right * sign * wide, 0.72) * CFrame.Angles(0, sign * 0.59, sign * -0.18)
		braced(c, "Matching Recoil Jaw", f, 3.4, 1.86, 3.82, 0.25 * sign)
	end
	local plate = frameAt(c, c.center, 0.31 + envelope(grip) * 1.21)
	braced(c, "Pressure Set Plate", plate, c.radius * 0.87, 0.57, c.radius * 0.54)
	return plate
end

function Recipe.ReversePeen(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.38, direction)
	local segments = if c.reduced then 4 else 7
	for i = 1, segments do
		local t = ((i - 0.5) / segments * 2 - 1)
		local dent = math.cos(progress * 8 + t * 6) * (1 - progress)
		braced(
			c,
			"Reforming Steel Tooth",
			f * CFrame.new(t * half, 0.17 + dent * 0.32, dent * 0.71) * CFrame.Angles(dent * 0.51, 0, t * 0.21),
			half * 1.8 / segments,
			0.57,
			1.11
		)
	end
	line(c, "Peen Repair Mark", trail + up * 0.18, point + up * 0.18, 0.42, 0.17, c.ink.body, 0.20)
	return f
end

function Recipe.PressureVessel(c)
	local rep = blend((c.hitAge + 0.15) / 0.70)
	local r = c.radius * lerp(0.23, 0.96, rep)
	for _, sign in ipairs({ -1, 1 }) do
		for i = 0, 4 do
			local angle = sign * quarter + math.rad((i - 2) * 21)
			local p = spokes(c, c.center, angle, r, lerp(1.98, 0.41, rep))
			local f = orient(p, p - c.center) * CFrame.Angles(0.42 * (1 - rep), 0, sign * 0.23)
			braced(c, "Flattening Shoulder Lobe", f, r * 0.39, lerp(2.44, 0.45, rep), lerp(0.85, 2.25, rep))
		end
	end
	rim(c, "Hammered Impression", c.center, r, 0.17, 0, twoPi, c.detail + 5, 0.24, c.ink.dark, 0.18)
	return orient(spokes(c, c.center, rep * twoPi, r, 0.8), c.direction)
end

-- Frostveil. Material changes expose warm threads, glass ice and the
-- taller outward fault of the crown.
local amber = Color3.fromRGB(250, 177, 107)

function Recipe.FrostFang(c)
	local r = c.radius * (0.23 + c.arrival * 0.74)
	for i = 0, 8 do
		local angle = i * twoPi / 9 + 0.12
		local root = spokes(c, c.center, angle, r * 0.18, 0.13)
		local tip = spokes(c, c.center, angle, r, 0.23)
		local f = orient(root:Lerp(tip, 0.54), tip - root) * CFrame.Angles(0.28, 0, 0.13)
		bevel(c, "Frost Fang Shard", f, Vector3.new(0.54, 0.77, (tip - root).Magnitude), c.ink.body, 0.20, glass)
	end
	rim(c, "Frost Edge Growth", c.center, r, 0.16, 0, twoPi, c.detail + 4, 0.14, c.ink.light, 0.12)
	return frameAt(c, c.center, 0.91)
end

function Recipe.GlacierVeil(c)
	local drop = blend((c.hitAge + 0.24) / 0.40)
	local w, h = c.radius * 1.71, lerp(4.95, 1.40, drop)
	local center = c.center + up * lerp(3.9, 0.21, drop)
	local n = if c.reduced then 7 else 12
	for i = 1, n do
		local t = (i - 0.5) / n * 2 - 1
		local f = orient(center + c.right * t * w * 0.5 + c.direction * (1 - math.abs(t)) * 2.2, c.direction)
		local angle = 0.12 * math.sin(c.beat + t * 6)
		bevel(
			c,
			"Descending Glacier Sheet",
			f * CFrame.Angles(0.30, 0, angle),
			Vector3.new(w / n * 0.82, h, 0.69 + math.abs(t) * 0.51),
			c.ink.body,
			0.28,
			glass
		)
		line(c, "Glacier Rip Edge", f.Position - up * h * 0.44, f.Position + up * h * 0.42, 0.10, 0.11, c.ink.light, 0.18, neon)
	end
	return orient(center, -up)
end

function Recipe.ColdSink(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.40, direction)
	band(c, "Cold Sink Scraper", point, direction, half * 1.84, 0.64, 1.4, 0.14, 6, 0.12)
	for i = -2, 2 do
		local start = trail + f.RightVector * i * half * 0.35 + up * (0.25 + math.abs(i) * 0.16)
		local stop = f.Position + f.RightVector * i * half * 0.15 + direction * progress * 1.2
		line(c, "Extracted Heat Thread", start, stop, 0.12, 0.12, amber, 0.23, neon)
	end
	return f
end

function Recipe.WhiteBreath(c)
	local base = sectorBase(c)
	local r = c.radius * c.arrival
	local fracture = if c.beat == 2 then blend(c.hitAge / 0.22) else 0
	for i = 1, (if c.reduced then 6 else 10) do
		local n = if c.reduced then 6 else 10
		local a = lerp(-c.half, c.half, i / n)
		local p = spokes(c, base, a, r * (0.74 + 0.21 * (i % 2)), 0.48)
		local peak = CFrame.Angles(-0.31, 0, 0.24 * (i % 2))
		local frame = orient(p + up * envelope(fracture) * 0.72, p - base) * peak
		blade(c, "White Breath Crystal Comb", frame, 2.42 - fracture * 1.23, 0.67, 1.35, 0.33 * (i % 3 - 1) + fracture)
		local inner = spokes(c, base, a - 0.11, r * 0.49, 0.11)
		line(c, "Fracture Lace", inner, p, 0.09, 0.10, c.ink.light, 0.31, neon)
	end
	return frameAt(c, spokes(c, base, 0, r * 0.89, 0.24), 0.66)
end

function Recipe.HeatEclipse(c)
	local phase = blend((c.hitAge + 0.02) / 0.73)
	local r = c.radius
	local motion = c.age * 1.27
	local height = lerp(4.64, 0.54, phase)
	fieldRibs(
		c,
		"Tipping Ice Crown",
		r * lerp(0.37, 0.91, phase),
		0.13,
		height,
		if c.reduced then 11 else 17,
		0.12,
		phase * -1.13,
		0.13
	)
	local threads = if c.reduced then 5 else 9
	for i = 1, threads do
		local a = i / threads * twoPi
		local start = spokes(c, c.center, a, r * 0.97, 0.8)
		local stop = spokes(c, c.center, a + motion * 0.47, r * lerp(0.42, 0.09, phase), 1.70)
		line(c, "Inward Thermal Draw", start, stop, 0.10, 0.12, amber, 0.30 + phase * 0.54, neon)
	end
	return frameAt(c, c.center, math.max(0.72, height))
end

-- Voltquill. The charge follows each posed quill bank, then the live front
-- travels independently. In the signature the cage stays planted.
function Recipe.StaticQuill(c)
	local r = c.radius * (0.21 + c.arrival * 0.77)
	local frame = frameAt(c, c.center, 0.45)
	for i = 0, 4 do
		local p = spokes(c, c.center, i * twoPi / 5, r * 0.34, 0.34)
		local tip = spokes(c, c.center, i * twoPi / 5 + 0.19, r, 0.30)
		wire(c, "Quill Discharge Branch", orient(p:Lerp(tip, 0.15), tip - p), 0.98, 0.27, (tip - p).Magnitude, 0.31, 4)
	end
	flash(c, "Discharge Fork Fault", frame, Vector3.new(0.54, 1.05, 0.66), 0.13)
	return frame
end

function Recipe.ArcVolley(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.87, direction)
	for i = -1, 1 do
		local side = i * half * 0.53
		local pitch = if i == 0 then -0.14 else 0.26 * i
		local frame = f * CFrame.new(side, 0.27 * math.abs(i), 0.78 * math.abs(i)) * CFrame.Angles(pitch, 0, 0)
		bevel(c, "Staggered Current Sheet", frame, Vector3.new(half * 0.71, 1.28, 2.67), c.ink.dark, 0.14)
		wire(c, "Current Sheet Filament", frame, half * 0.54, 0.38, 1.20 + progress, i * 0.82, 6)
		line(c, "Volley Wake Wire", trail + f.RightVector * side + up * 0.45, frame.Position, 0.10, 0.10, c.ink.body, 0.17, neon)
	end
	return f
end

function Recipe.InductionBed(c)
	local lift = blend((c.hitAge + 0.22) / 0.52)
	local count = if c.reduced then 10 else 20
	for i = 1, count do
		local angle = i * 2.39996 + lift * 0.82
		local pos = spokes(c, c.center, angle, c.radius * math.sqrt(i / count) * 0.96, lift * (0.5 + i % 4 * 0.54))
		local f = orient(pos, pos - c.center) * CFrame.Angles(i * 0.17, 0, 1.2 * lift)
		bevel(c, "Lifted Iron Filing", f, Vector3.new(0.28, 0.71, 0.68), c.ink.body, 0.18, metal)
	end
	local center = frameAt(c, c.center, lift * 1.8)
	wire(c, "Reversed Polarity", center, c.radius * 1.55, 0.29 + lift * 0.33, 2.25, 0.70, 9)
	return center
end

function Recipe.OpposedPoles(c, point, direction, half, progress, trail, _, pass)
	local f = orient(point + up * 0.67, direction)
	local turn = if pass % 2 == 0 then 0.40 else -0.40
	for i = 1, (if c.reduced then 6 else 10) do
		local n = if c.reduced then 6 else 10
		local t = (i - 0.5) / n * 2 - 1
		blade(c, "Inward Pole Fin", f * CFrame.new(t * half, 0.26 * (i % 2), -0.2 * (i % 3)), 2.71, half * 1.7 / n, 0.96, turn)
	end
	wire(c, "Closing Pole Arc", f, half * 1.94, 0.49 + 0.19 * progress, 2.07, 0.7, 12)
	line(c, "Magnetic Streak Behind Bank", trail + up * 0.53, f.Position, 0.13, 0.22, c.ink.body, 0.30, neon)
	return f
end

function Recipe.FaradayFan(c)
	local r = c.radius
	local ribs = if c.reduced then 12 else 18
	fieldRibs(c, "Faraday Cage Rib", r * 0.88, 0.3, 3.1 + c.arrival * 0.80, ribs, 0, 0.28, 0.18)
	local u = if c.waiting then c.arrival * 0.15 else blend(c.hitAge / 0.35)
	local sign = if c.beat % 2 == 1 then 1 else -1
	local move = lerp(-r * 0.82, r * 0.82, u) * sign
	local width = math.sqrt(math.max(0.02, r ^ 2 - move ^ 2))
	local p = c.center + c.direction * move
	local f = frameAt(c, p, 0.31)
	if not c.waiting then
		band(c, "Faraday Sheet", p, c.direction, width * 1.96, 0.82, 1.91, 0.31, 8, 0.17)
		wire(c, "Cage Wave Edge", f, width * 1.96, 0.28, 1.41, 0.70, 11)
	end
	return f
end

-- Fogglass. Convex lenses turn through a wider silhouette than the
-- thin rim catching light on one side.
function Recipe.CheekPop(c)
	local r = c.radius
	local height = 1.21 * (if c.waiting then 1 else 1 - blend(c.hitAge / 0.14) * 0.72)
	local f = frameAt(c, c.center, height) * CFrame.Angles(-0.16, 0.21, 0.08)
	lens(c, "Convex Pop Lens", f, r * 1.61, r * 0.40, 1.38, 0.43)
	return f
end

function Recipe.FogbankRoll(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.80, direction)
	for i = -1, 1 do
		local center = f
			* CFrame.new(i * half * 0.54, 0.51 * (1 - math.abs(i)), math.abs(i) * 0.81)
			* CFrame.Angles(-0.20, i * 0.31, i * 0.18 + progress * 0.12)
		lens(c, "Rolling Fogbank Lens", center, half * 0.95, 3.92, 1.78, 0.50 + math.abs(i) * 0.08)
	end
	local trailing = orient(trail + up * 0.58, direction) * CFrame.Angles(-0.51, 0, 0)
	lens(c, "Lens Just Behind Pop", trailing, half * 1.75, 1.34, 0.84, 0.70)
	return f
end

function Recipe.FalseShore(c)
	local base = sectorBase(c)
	local peel = if c.waiting then 0 else blend(c.hitAge / 0.42)
	local r = c.radius * lerp(0.93, 0.15, peel)
	local p = spokes(c, base, 0, r, 0.81 + envelope(peel) * 2.34)
	local f = orient(p, c.direction) * CFrame.Angles(-0.85 * peel, 0, 0)
	lens(c, "Peeled False Horizon", f, c.radius * 1.47, lerp(1.96, 4.75, peel), 0.85, 0.46)
	rim(c, "Horizon Floor Edge", base, r, 0.22, -c.half, c.half * 2, c.detail, 0.12, c.ink.body, 0.18)
	return f
end

function Recipe.DoubleExposure(c)
	local converge = blend((c.hitAge + 0.23) / 0.40)
	local r = c.radius
	for _, sign in ipairs({ -1, 1 }) do
		local f = frameAt(c, c.center + c.right * sign * r * 0.48 * (1 - converge), 1.23 + sign * 0.23)
			* CFrame.Angles(-0.30 * converge, sign * 0.22, sign * 0.32)
		lens(c, "Offset Exposure Plane", f, r * 1.21, 4.6, 1.07, 0.59)
		rim(
			c,
			"Exposure Floor Reflection",
			c.center + c.right * sign * r * 0.08 * (1 - converge),
			r * 0.87,
			0.14,
			sign * 0.31,
			twoPi - 0.62,
			c.detail + 1,
			0.12,
			c.ink.light,
			0.32
		)
	end
	return frameAt(c, c.center, 1.38)
end

function Recipe.HallOfDew(c)
	local t = blend((c.hitAge + 0.07) / 0.55)
	local r = c.radius * lerp(0.78, 0.36, t)
	local spin = (if c.waiting then c.arrival else 1) * 0.81 + t * 0.93
	for i = 1, 6 do
		local angle = i / 6 * twoPi + spin
		local p = spokes(c, c.center, angle, r, 1.65 + (i % 2) * 0.52)
		local f = orient(p, p - c.center) * CFrame.Angles(-0.46 * t, 0.35, (i % 2) * 0.19)
		lens(c, "Convex Hall Wall", f, 5.6 + t * 1.82, 3.7 + (i % 2) * 0.52, 1.30, 0.58)
	end
	return frameAt(c, spokes(c, c.center, twoPi / 6 + spin, r, 1.4), 0.35)
end

-- Tideshell. The water has a readable cutaway edge and the floor can
-- be seen between the separated bow, trough and returning crest.
local function waterRidge(c, point, direction, half, height, curl, name)
	band(c, name, point, direction, half * 1.86, height, 1.67 + curl, 0.13, if c.reduced then 6 else 10, 0.22)
	strand(c, name .. " Foam Line", point + up * height * 0.65, direction, half * 0.91, 0.49, 0.65 + curl, 0.06, 10)
end

function Recipe.KeelShove(c)
	local base = sectorBase(c)
	local reach = c.radius * (0.19 + 0.81 * c.arrival)
	for _, sign in ipairs({ -1, 1 }) do
		local start = spokes(c, base, sign * 0.12, reach * 0.20, 0.36)
		local tip = spokes(c, base, sign * c.half, reach, 0.64)
		local f = orient(start:Lerp(tip, 0.5), tip - start)
		blade(c, "Diverging Bow Wake", f, (tip - start).Magnitude, 0.93, 0.96, sign * 0.42)
		line(c, "Split Water Bevel", start, tip, 0.14, 0.12, c.ink.light, 0.12, neon)
	end
	return frameAt(c, spokes(c, base, 0, reach * 0.64, 0.34), 0.28)
end

function Recipe.Bowbreaker(c)
	local returnSurf = blend((c.hitAge + 0.08) / 0.63)
	local r = c.radius * lerp(0.93, 0.14, returnSurf)
	discPlate(c, "Depressed Volume", c.center, c.radius * 0.81, 0.24, 0.10, c.ink.dark, 0.68)
	fieldRibs(
		c,
		"Breaking Wall Segments",
		r,
		0.11,
		lerp(2.6, 0.49, returnSurf),
		if c.reduced then 10 else 16,
		0.22,
		returnSurf * 0.92,
		0.32
	)
	rim(c, "Volume Lip", c.center, r, lerp(2.8, 0.27, returnSurf), 0, twoPi, c.detail + 5, 0.20, c.ink.light, 0.16)
	return frameAt(c, c.center, lerp(2.1, 0.35, returnSurf))
end

function Recipe.BilgeSurge(c, point, direction, half, progress, trail)
	local f = orient(point + up * 0.76, direction)
	local height = 0.63 + envelope(progress) * 0.93
	waterRidge(c, point, direction, half, height, 0.95, "Return Rush Trough")
	local endPoint = point - direction * math.max(0.4, (point - trail).Magnitude * 0.8)
	for _, sign in ipairs({ -1, 1 }) do
		line(
			c,
			"Drained Gutter",
			endPoint + f.RightVector * half * sign + up * 0.14,
			point + f.RightVector * half * sign + up * 0.13,
			0.21,
			0.15,
			c.ink.dark,
			0.14
		)
	end
	return f
end

function Recipe.HullRoll(c, point, direction, half, progress, trail)
	local roll = progress * twoPi
	local f = orient(point + up * 0.48, direction) * CFrame.Angles(roll, 0, 0)
	for i = 1, 5 do
		local offset = (i / 5 - 0.6) * half * 1.6
		local face = f * CFrame.new(offset, 0.72, -0.51) * CFrame.Angles(0.08 * i, 0, 0)
		bevel(c, "Turning Hull Shingle", face, Vector3.new(half * 0.33, 1.38, 2.15), c.ink.dark, 0.18)
	end
	strand(c, "Side-Running Water Ridge", point + up * 0.34, direction, half * 0.94, 0.63, -0.73, 0, 11)
	wake(c, trail, point, half * 0.85, 0.32, 0.30)
	return f
end

function Recipe.DryDock(c)
	local t = if c.waiting then 0 else blend(c.hitAge / 0.81)
	local radius = c.radius
	local r = radius * lerp(0.95, 0.13, t)
	local height = lerp(3.35, 0.41, t)
	local n = if c.reduced then 12 else 20
	for i = 0, n - 1 do
		local a = i / n * twoPi
		local p = spokes(c, c.center, a, r, height * 0.51)
		local f = orient(p, c.center - p) * CFrame.Angles(t * 0.74, 0, 0)
		bevel(c, "Inward Cutaway Basin", f, Vector3.new(r * twoPi / n * 0.93, height, 1.75), c.ink.body, 0.25, glass)
	end
	rim(c, "Skimming Basin Foam", c.center, r, height, 0, twoPi, c.detail + 7, 0.19, c.ink.light, 0.12)
	rim(c, "Exposed Dock Stain", c.center, radius * 0.90, 0.16, 0, twoPi, c.detail + 3, 0.17, c.ink.dark, 0.30)
	return frameAt(c, spokes(c, c.center, t + 0.2, r, 0.21), math.max(0.35, height * 0.55))
end

-- Haildrum. The low geometry displaces the floor instead of drawing a
-- projectile above it. Later grain peels away from the first raised ridge.
local function ridges(c, center, direction, half, height, splits, boost, name)
	local f = orient(center + up * height * 0.41, direction)
	for i = 1, splits do
		local t = (i - 0.5) / splits * 2 - 1
		local y = height * (0.67 + 0.25 * (i % 3) + 0.12 * math.sin(i * 2.1))
		local face = f * CFrame.new(t * half, y * 0.11, boost * math.abs(t)) * CFrame.Angles(0.12 * (i % 3), t * 0.28, t * 0.19)
		bevel(c, name, face, Vector3.new(half * 1.87 / splits, y, 1.31 + math.abs(t) * 0.41), c.ink.dark, 0.08)
		line(
			c,
			name .. " Wood Grain",
			face.Position + face.UpVector * y * 0.36 - face.RightVector * half / splits * 0.75,
			face.Position + face.UpVector * y * 0.38 + face.RightVector * half / splits * 0.75,
			0.13,
			0.10,
			c.ink.light,
			0.17,
			neon
		)
	end
	return f
end

function Recipe.ChiselTap(c)
	local base = sectorBase(c)
	local reach = c.radius * (0.20 + c.arrival * 0.77)
	for i = -2, 2 do
		local angle = c.half * i * 0.48
		local p = spokes(c, base, angle, reach * (0.92 - 0.08 * math.abs(i)), 0.18)
		ridges(c, p, p - base, 1.6, 0.61, 3, 0.31, "Outward Ground Grain")
	end
	return frameAt(c, spokes(c, base, 0, reach, 0.41), 0)
end

function Recipe.HollowRoll(c, point, direction, half, progress, trail, beat)
	local height = 0.66 + 0.22 * beat + envelope(progress) * 0.26
	local face =
		ridges(c, point, direction, half * 0.94, height, if c.reduced then 6 else 10, 0.31 + beat * 0.26, "Passing Ground Ridge")
	ridges(c, trail:Lerp(point, 0.51), direction, half * 0.89, height * 0.28, 6, 0.25, "Detached Grain")
	return face
end

function Recipe.SoundingBore(c)
	local t = blend((c.hitAge + 0.16) / 0.42)
	local r = c.radius * lerp(0.90, 0.16, t)
	local n = if c.reduced then 9 else 15
	for i = 1, n do
		local p = spokes(c, c.center, i / n * twoPi, r, 0.18)
		ridges(c, p, c.center - p, r * 0.24, lerp(1.44, 0.26, t), 2, 0.26, "Dropping Cavity Face")
	end
	return frameAt(c, c.center, 0.78)
end

function Recipe.HeartwoodBeat(c)
	local r = c.radius
	local lift = envelope(blend((c.hitAge + 0.16) / 0.69))
	for _, direction in ipairs({ c.direction, c.right }) do
		for i = -2, 2 do
			local forward = i * r * 0.29
			local half = math.sqrt(r ^ 2 - forward ^ 2) * 0.89
			ridges(
				c,
				c.center + direction * forward,
				direction,
				half,
				0.23 + lift * (0.89 + 0.21 * math.abs(i)),
				if c.reduced then 4 else 7,
				0.13,
				"Cross-Grain Rafter"
			)
		end
	end
	return frameAt(c, c.center, 0.61 + lift * 0.43)
end

function Recipe.FaultDrum(c, point, direction, half, progress, trail)
	local f = ridges(
		c,
		point,
		direction,
		half * 0.97,
		1.71 + 0.49 * envelope(progress),
		if c.reduced then 7 else 12,
		0.77,
		"Fault Cross Section"
	)
	for i = 1, (if c.reduced then 1 else 3) do
		local p = trail:Lerp(point, (i - 1) * 0.25)
		ridges(c, p, direction, half * (0.87 + i * 0.025), 0.26 + i * 0.16, 7, 0.44, "Fallen Corrugation")
	end
	return f
end

profiled = require(script.Parent.RosterProfileGeometry)({
	block = block,
	wedge = bevel,
	sphere = sphere,
	beam = line,
	rim = rim,
	blade = blade,
	braced = braced,
	fold = fold,
	lens = lens,
	wire = wire,
	spokes = spokes,
	orient = orient,
	lerp = lerp,
	smooth = blend,
	flat = flat,
})

function Geometry.Has(action)
	return Recipe[action] ~= nil or Profiles.Actions[action] ~= nil
end

function Geometry.Prepare(state)
	state.parts = { Block = {}, Cylinder = {}, Ball = {}, Wedge = {} }
	state.used = {}
	state.clips = {}
	local id = state.pet.Id
	local profile = Profiles.Actions[state.move.id]
	if profile then
		state.profile = profile
		state.figure = {}
		local family = profile.family
		palettes[id] = palettes[id] or palette(family.dark, family.body, family.edge)
	end
	state.ink = palettes[id]
	state.detail = if state.reduced then 10 else 18
	state.fade = 0
end

function Geometry.Cleanup(state)
	for kind, pieces in pairs(state.parts) do
		for _, piece in ipairs(pieces) do
			local pool = pooled[kind]
			if #pool < poolLimit[kind] then
				piece.Parent = nil
				table.insert(pool, piece)
			else
				piece:Destroy()
			end
		end
	end
end

function Geometry.Release(state)
	local release = state.release
	state.direction = flat(release.direction)
	state.right = state.direction:Cross(up)
	state.radius = release.radius or state.move.disc or state.move.distance
	state.half = math.rad(release.sector or state.move.sector or 360) / 2
	local excluded = { state.folder }
	local enemies = Workspace:FindFirstChild("EnemyActors")
	if enemies then
		table.insert(excluded, enemies)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	state.ray = RaycastParams.new()
	state.ray.FilterDescendantsInstances = excluded
	state.ray.RespectCanCollide = true
end

function Geometry.ContactFrame(state, point)
	return orient(point + up * 0.20, state.direction or -Vector3.zAxis)
end

local function preparePlant(c, now)
	local release, move = c.release, c.move
	local first = release.impactAt or release.releaseAt
	c.arrival = blend((now - release.releaseAt) / math.max(0.015, first - release.releaseAt))
	c.beat, c.plantedAt = 1, first
	for i, timeAt in ipairs(release.beatTimes or {}) do
		if now >= timeAt then
			c.beat, c.plantedAt = i, timeAt
		else
			break
		end
	end
	if not release.beatTimes and move.beats then
		for i, offset in ipairs(move.beats) do
			if now >= first + offset then
				c.beat, c.plantedAt = i, first + offset
			else
				break
			end
		end
	end
	c.hitAge = now - c.plantedAt
	c.waiting = now < first
	c.center = fieldCenter(c) or release.origin
end

local function seedCarrier(c)
	local lift = envelope(c.arrival) * (if c.move.slot >= 4 then 1.95 else 0.68)
	local launch = c.launchFrame.Position
	local landing = c.center + up * 0.18
	local point = launch:Lerp(landing, c.arrival) + up * lift
	local tangent = unit(landing - launch, c.direction)
	local frame = orient(point, tangent)
	familySource(c, frame, c.arrival, true)
	return frame
end

local function boundary(c)
	local n = c.detail + (if c.move.sector then 0 else 5)
	local p = if c.move.sector then sectorBase(c) else c.center
	local r = c.radius * (if c.move.sector then c.arrival else 1)
	if not p or r <= 0.04 then
		return
	end
	rim(c, "Visible Damage Bound", p, r, 0.13, -c.half, c.half * 2, n, 0.10, c.ink.body, 0.29)
	if c.move.sector then
		for _, sign in ipairs({ -1, 1 }) do
			local a = p + up * 0.12
			local b = spokes(c, p, c.half * sign, r, 0.13)
			line(c, "Visible Fan Edge", a, b, 0.09, 0.08, c.ink.dark, 0.38)
		end
	end
end

local function laneDraw(c, draw)
	local release = c.release
	local sweeps = release.laneSweeps
	if not sweeps then
		local ground = release.groundOrigin or release.origin
		sweeps = {
			{
				start = ground,
				finish = ground + c.direction * release.maxDistance,
				startsAt = release.releaseAt,
				endsAt = release.releaseAt + release.maxDistance / math.max(1, release.speed),
				width = release.lane or c.move.lane,
				beat = 1,
			},
		}
	end
	local last = c.launchFrame
	local castFade = c.fade
	for i, sweep in ipairs(sweeps) do
		local point, direction, half, progress, trail = sampleLane(c, sweep)
		local after = c.now - sweep.endsAt
		local fade = blend(after / if c.move.slot >= 4 then 0.95 else 0.48)
		local hasFootprint = half > 0.015 and flat(sweep.finish - sweep.start, Vector3.zero).Magnitude > 0.01
		if c.now >= sweep.startsAt and fade < 0.99 and hasFootprint then
			c.fade = math.max(castFade, fade)
			local right = direction:Cross(up)
			if c.profile and sweep.instant then
				last = profiled.PlantLane(c, sweep, direction, half) or last
				-- A simultaneous plant fills the lane on its first damaging
				-- frame. Keep both long edges legible below the suspended body.
				for _, sign in ipairs({ -1, 1 }) do
					local shoulder = right * half * sign + up * 0.13
					line(c, "Simultaneous Lane Edge", sweep.start + shoulder, sweep.finish + shoulder, 0.13, 0.11, c.ink.body, 0.24)
				end
			else
				last = draw(c, point, direction, half, progress, trail, sweep.beat or 1, i) or last
			end
			line(
				c,
				"Lane Hit Edge",
				point - right * half + up * 0.15,
				point + right * half + up * 0.15,
				0.14,
				0.09,
				c.ink.body,
				0.23
			)
			if i == 1 and c.age < 0.14 then
				-- Leave a short, widening breakaway edge from the actual wrist
				-- or socket; the full-width damage head follows the server floor path.
				local lag = blend(c.age / 0.14)
				local a = c.launchFrame.Position:Lerp(last.Position, lag)
				line(
					c,
					"Detaching Source Edge",
					a,
					last.Position,
					lerp(0.24, 0.08, lag),
					0.21,
					c.ink.light,
					0.22 + lag * 0.58,
					neon
				)
			end
		elseif c.now < sweep.startsAt then
			local hold = sweep.startsAt - release.releaseAt
			if hold > 0.02 and c.age <= hold and (i == 1 or c.move.id == "OpposedPoles") then
				local span = sweep.start + up * 0.56 - c.launchFrame.Position
				local u = blend(c.age / hold)
				local p = c.launchFrame.Position + span * u + up * envelope(u) * 0.72
				last = orient(p, span)
				familySource(c, last, u, true)
			end
			if c.move.id == "BilgeSurge" then
				local right = direction:Cross(up)
				for _, sign in ipairs({ -1, 1 }) do
					line(
						c,
						"Lane Draining Before Return",
						sweep.start + right * half * sign + up * 0.10,
						sweep.finish + right * half * sign + up * 0.10,
						0.32,
						0.12,
						c.ink.dark,
						0.29
					)
				end
			end
		end
	end
	c.fade = castFade
	return last
end

function Geometry.Draw(state, now, source)
	local draw = if state.profile then (if state.move.lane then profiled.DrawLane else profiled.DrawArea) else Recipe[state.move.id]
	table.clear(state.used)
	state.now = now
	state.fade = if state.resolved
		then blend((now - (state.resolved.resolvedAt or now)) / math.max(0.08, state.expires - (state.resolved.resolvedAt or now)))
		else 0
	if not state.release then
		if source then
			local acceptedAt, releaseAt = state.accept.acceptedAt, state.accept.releaseAt
			local t = blend((now - acceptedAt) / math.max(0.02, releaseAt - acceptedAt))
			state.age = math.max(0, now - acceptedAt)
			familySource(state, source, t, false)
		end
	else
		state.age = math.max(0, now - state.release.releaseAt)
		if state.move.lane then
			state.headFrame = laneDraw(state, draw)
		else
			preparePlant(state, now)
			local carrier
			if state.waiting then
				carrier = seedCarrier(state)
			end
			local typeMovesBeforeGround = state.move.sector
				or state.move.slot >= 4
				or (state.profile and state.move.slot > 1)
				or state.move.id == "SilentInterval"
				or state.move.id == "CondensationTrap"
				or state.move.id == "DoubleExposure"
			-- Plant the first structure from the travelling gesture. For longer
			-- signatures the planted build develops before its first damage beat.
			local timedPrelude = state.move.id == "S50SeventhInterval"
			if not state.waiting or timedPrelude or (typeMovesBeforeGround and state.arrival >= 0.08) then
				state.headFrame = draw(state) or carrier
				if not state.waiting or state.move.sector then
					boundary(state)
				end
			else
				state.headFrame = carrier
			end
			if carrier and state.arrival < 0.62 and not timedPrelude then
				state.headFrame = carrier
			end
		end
	end
	for kind, pieces in pairs(state.parts) do
		for i = (state.used[kind] or 0) + 1, #pieces do
			pieces[i].Transparency = 1
		end
	end
end

return Geometry
