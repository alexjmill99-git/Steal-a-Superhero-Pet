-- All positions below follow the server's release frame. The copper mass and dark undersides
-- carry the silhouette at arena distance. The move's Niagara bake rides its moving face.
local RatchetPath = require(game.ReplicatedStorage.Shared.Pets.RatchetPath)
local Pangolin = {}
local up = Vector3.yAxis
local shell = Color3.fromRGB(156, 60, 30)
local copper = Color3.fromRGB(238, 111, 41)
local coal = Color3.fromRGB(66, 39, 39)
local gold = Color3.fromRGB(255, 216, 118)
local tau = math.pi * 2

local function piece(s, wedge, frame, size, color, lit, fade)
	if fade >= 1 then
		return
	end
	local pool = if wedge then s.scales else s.blocks
	local index = if wedge then s.scaleCount + 1 else s.blockCount + 1
	if wedge then
		s.scaleCount = index
	else
		s.blockCount = index
	end
	local p = pool[index]
	if not p then
		p = Instance.new(if wedge then "WedgePart" else "Part")
		p.Name = if wedge then "ArmorScale" else "Strut"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Parent = s.folder
		pool[index] = p
	end
	p.Size, p.CFrame, p.Color = size, frame, color
	p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Transparency = math.clamp(fade, 0, 1)
end

local function strut(s, a, b, width, color, lit, fade)
	local length = (b - a).Magnitude
	if length > 0.02 then
		piece(s, false, CFrame.lookAt((a + b) * 0.5, b), Vector3.new(width, width, length), color, lit, fade)
	end
end

local function scale(s, cf, width, height, depth, fade)
	piece(s, true, cf, Vector3.new(width, height, depth), shell, false, fade)
	-- A darker root and one hot bevel keep the shape readable against bright grass.
	piece(
		s,
		true,
		cf * CFrame.new(0, -height * 0.19, depth * 0.04),
		Vector3.new(width * 1.04, height * 0.70, depth * 1.04),
		coal,
		false,
		fade
	)
	piece(
		s,
		true,
		cf * CFrame.new(0, height * 0.16, -depth * 0.01),
		Vector3.new(width * 0.84, height * 0.76, depth * 0.91),
		copper,
		false,
		fade
	)
	piece(
		s,
		false,
		cf * CFrame.new(0, height * 0.48, depth * 0.46),
		Vector3.new(width * 0.91, math.max(0.12, height * 0.10), 0.23),
		gold,
		true,
		fade
	)
end

local function rangeAt(s, key, center, dir, radius)
	if not s.clearance[key] then
		local hit = workspace:Raycast(center + up * 1.2, dir * radius, s.ray)
		s.clearance[key] = if hit then math.max(0, hit.Distance - 0.25) else radius
	end
	return s.clearance[key]
end

local function jab(s, age)
	local t = math.clamp(age / 0.25, 0, 1)
	local fade = math.clamp((age - 0.17) / 0.16, 0, 1)
	local count = if s.reduced then 5 else 9
	local half = math.rad(s.move.sector / 2)
	for i = 1, count do
		local angle = -half + (2 * i - 1) * half / count
		local dir = s.direction * math.cos(angle) + s.right * math.sin(angle)
		local r = rangeAt(s, i, s.base, dir, s.move.distance)
		local depth = math.min(r, 5.6)
		if depth < 0.2 then
			continue
		end
		local d = math.max(depth / 2, (r - depth / 2) * (0.28 + 0.72 * (1 - (1 - t) ^ 3)))
		local delay = (i - 1) / count * 0.065
		local peel = math.clamp((age - delay) / 0.080, 0, 1)
		local cf = CFrame.lookAlong(s.base + dir * d + up * (0.8 + 1.3 * math.sin(t * math.pi))
			+ (s.fieldStart - s.base) * (1 - peel), dir)
		scale(s, cf, math.max(0.3, d * 2 * half / count), 0.35 + 2.15 * peel, depth, fade)
	end
end

local function roller(s, age, burst)
	local reach = s.release.maxDistance
	local distance = math.clamp(age * s.release.speed, 0, reach)
	local open = math.clamp(age / 0.14, 0, 1)
	open = open * open * (3 - 2 * open)
	local radius = 0.65 + 2.95 * open
	local fade = math.clamp((age - reach / s.release.speed) / 0.30, 0, 1)
	local body = s.base + s.direction * distance + (s.launch - s.base) * (1 - open) + up * (radius * open + 0.15)
	local cf = CFrame.lookAlong(body, s.direction)
	local width = s.move.lane
	piece(s, false, cf, Vector3.new(width - 1, radius, radius * 0.92), coal, false, fade)
	local steps = if s.reduced then 5 else 8
	for i = 1, steps do
		local angle = tau * i / steps + distance / radius
		local tooth = cf * CFrame.Angles(angle, 0, 0) * CFrame.new(0, radius - 0.5, 0)
		scale(s, tooth, width - 1.2, 1.4, 2.9, fade)
	end
	for _, sign in { -1, 1 } do
		local axle = body + s.right * ((width / 2 - 0.9) * sign)
		strut(s, axle - up * 1.6, axle + up * 1.6, 1.0, gold, true, fade)
	end
	local mark = math.floor(distance / 9)
	if s.mark ~= mark and fade == 0 then
		s.mark = mark
		burst(s, body + s.direction * 0.8, if s.reduced then 7 else 10, 0.40)
	end
end

local function ratchet(s, age, socket, burst)
	local release = s.release
	local start = if socket then socket.Position else s.lastSocket or release.origin
	s.lastSocket = start
	local tip, back = RatchetPath.Sample(release, start, age)
	if not back then
		local u = math.clamp(age / math.max(0.001, math.min(0.13, release.maxDistance / release.speed)), 0, 1)
		tip += (s.launch - release.origin) * (1 - u * u * (3 - 2 * u))
	end
	tip = s.stoppedAt or tip
	local offset = tip - start
	local delta = if back then tip - (s.lastTip or release.endpoint) else offset
	local horizontal = Vector3.new(delta.X, 0, delta.Z)
	local heading = if horizontal.Magnitude > 0.001 then horizontal.Unit else s.headDirection or -s.direction
	s.lastTip, s.headDirection = tip, heading
	s.tetherTip = tip
	local tailAt = s.stoppedAge or 2 * release.maxDistance / release.speed
	local fade = math.clamp((age - tailAt) / 0.32, 0, 1)
	local count = if s.reduced then 6 else 12
	local prev = start
	for i = 1, count do
		local u = i / count
		local slack = math.sin(u * math.pi) * (if back then 0.5 else 2.2) * math.min(1, offset.Magnitude / 4)
		local pt = start:Lerp(tip, u) + up * slack + s.right * (math.sin(u * tau * 2 - age * 8) * slack * 0.62)
		strut(s, prev, pt, if back then 0.65 else 0.34, if i % 2 == 0 then coal else copper, false, fade)
		prev = pt
	end
	local turnAt = release.maxDistance / release.speed
	local spread = math.clamp((age - turnAt + 0.10) / 0.10, 0, 1)
	spread = spread * spread * (3 - 2 * spread)
	local width = 4 + (s.move.lane - 4) * spread
	local cf = CFrame.lookAlong(tip, if back then heading else -heading)
	piece(s, false, cf, Vector3.new(width, 0.70, 0.9), coal, false, fade)
	for i = -2, 2 do
		local off = cf * CFrame.new(i * width / 5, 0, 0) * CFrame.Angles(-0.24, i * 0.12, 0)
		scale(s, off, math.max(0.5, width / 6), 1.4 + 1.6 * spread, 2 + 2 * spread, fade)
	end
	if back and not s.latched then
		s.latched = true
		burst(s, tip, 11, 0.48)
	end
end

local function upheaval(s, age)
	local m = s.move
	local ultimate = m.id == "Unstrung"
	for beat, at in m.beats do
		local t = age - at
		local duration = if ultimate then 1.22 else 0.72
		if t < 0 or t >= duration then
			continue
		end
		local center = s.release.strikeCenters[beat] - up * 1.34
		local radius = if m.beatRadius then m.beatRadius[beat] else m.disc
		local lift = math.clamp(t / (if ultimate then 0.19 else 0.14), 0, 1)
		local fade = math.clamp((t - duration * 0.48) / (duration * 0.52), 0, 1)
		-- The copper face falls away after its beat. Only its narrow bevel overlaps the next eruption.
		local shed = math.clamp((t - 0.17) / (if ultimate then 0.29 else 0.23), 0, 1)
		shed = shed * shed * (3 - 2 * shed)
		local h = (if ultimate then 5 + beat * 2.6 else 6.4)
			* (0.18 + 0.82 * math.sin(lift * math.pi / 2))
			* (1 - fade * 0.85)
		local count = if ultimate then (if s.reduced then 7 else 11) else (if s.reduced then 5 else 7)
		for i = 1, count do
			local a = tau * (i / count + beat * 0.073)
			local dir = s.direction * math.cos(a) + s.right * math.sin(a)
			local r = rangeAt(s, beat * 100 + i, center, dir, radius)
			local length = math.min(r, if ultimate then 6 else 4.0)
			if length < 0.2 then
				continue
			end
			local pos = center + dir * ((r - length / 2) * (0.80 + 0.20 * lift))
			local spread = math.clamp((t - 0.025 - 0.075 * i / count) / 0.12, 0, 1)
			local toothHeight = h * (0.14 + 0.86 * spread) * (0.45 + 0.40 * math.sin(i * 4.1) ^ 2) * (1 - 0.55 * shed)
			local cf = CFrame.lookAlong(pos + up * (toothHeight * 0.40), dir)
			local width = r * (if ultimate then 2.28 else 2.50) / count * (1 - 0.71 * shed)
			scale(s, cf, width, toothHeight, length * (1 - 0.59 * shed), math.max(fade, 0.84 * shed))
			if shed > 0 and r > 0.5 then
				local endPoint = pos + dir * (length * 0.4) + up * (0.25 + toothHeight * 0.72)
				strut(s, pos + up * 0.12, endPoint, 0.17, gold, true, 1 - shed * (1 - fade) * 0.76)
			end
			if not s.reduced then
				local veinEnd = pos + dir * (length / 2)
				strut(s, center + dir * (r * 0.19), veinEnd, 0.30, gold, true, fade + 0.15)
			end
		end
		-- A heavy forepad stamp for R, a central breached plate for each Q eruption.
		scale(s, CFrame.lookAlong(center + up * (h * 0.30), s.direction), radius * 0.46, h * 0.76,
			radius * 0.44 * (1 - 0.66 * shed), math.max(fade, shed))
	end
end

function Pangolin.Render(s, now, socket, burst)
	s.scales = s.scales or {}
	s.blocks = s.blocks or {}
	s.scaleCount, s.blockCount = 0, 0
	if not s.release then
		if socket then
			local t =
				math.clamp((now - s.accept.acceptedAt) / math.max(0.01, s.accept.releaseAt - s.accept.acceptedAt), 0, 1)
			for i = 1, 4 do
				local cf = socket * CFrame.Angles(0, i * tau / 4 + t * 1.4, 0) * CFrame.new(0, 0, 1.7 - t)
				scale(s, cf, 0.65, 0.65 + t * 0.30, 1.0, 0.15)
			end
		end
	else
		local age = now - (s.release.impactAt or s.release.releaseAt)
		if s.flightPoint then
			local u, slot = s.flightPhase, s.move.slot
			local dir = s.flightDirection
			local cf = CFrame.lookAlong(s.flightPoint, dir, if math.abs(dir.Y) > 0.98 then Vector3.xAxis else up)
			local width = if slot == 1 then 2.8 elseif slot == 4 then 3.6 else 4.6
			local twist = if slot == 4 then math.sin(u * math.pi) * 0.8 else u * 0.45
			scale(s, cf * CFrame.Angles(-0.2, 0, twist), width * (0.55 + 0.45 * u), 1.15, 3.4, 0.06)
		end
		if s.move.slot == 1 and age >= 0 then
			jab(s, age)
		elseif s.move.slot == 2 then
			roller(s, age, burst)
		elseif s.move.slot == 3 then
			ratchet(s, age, socket, burst)
		elseif s.move.beats and age >= 0 then
			upheaval(s, age)
		end
	end
	for i = s.scaleCount + 1, #s.scales do
		s.scales[i].Transparency = 1
	end
	for i = s.blockCount + 1, #s.blocks do
		s.blocks[i].Transparency = 1
	end
end

function Pangolin.Tail(slot)
	return ({ 0.36, 0.33, 0.37, 0.75, 1.25 })[slot]
end
return Pangolin
