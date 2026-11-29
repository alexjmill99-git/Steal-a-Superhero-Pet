-- Articulated acoustic bodies ride the same frame, wall limits and cast clock as the ribbon score.
local G = require(script.Parent.EchowingGeometry)
local AreaFlight = require(game.ReplicatedStorage.Shared.Pets.AreaFlight)
local Moves = require(game.ReplicatedStorage.Shared.BatMoves)
local Resonance = {}
local up, tau = Vector3.yAxis, 2 * math.pi
local dark = Color3.fromRGB(28, 31, 67)
local blue = Color3.fromRGB(57, 76, 143)
local aqua, ice = Color3.fromRGB(76, 230, 213), G.Ice

local function frame(point, forward)
	return CFrame.lookAlong(point, forward, if math.abs(forward.Y) > 0.97 then Vector3.xAxis else up)
end

local function pulse(s, key, point, forward, scale)
	local id = "sonar" .. key
	if not s.once[id] then
		s:play(
			id,
			s.accept.action,
			frame(point, forward),
			{ scale = scale, quality = if s.reduced then 1 else s.quality }
		)
	end
end

local function spar(s, key, a, b, width, color, opacity)
	local delta = b - a
	if delta.Magnitude < 0.025 then
		return
	end
	G.Solid(
		s,
		key,
		"Spar",
		frame((a + b) * 0.5, delta.Unit),
		Vector3.new(width, width, delta.Magnitude + width * 0.24),
		color,
		opacity
	)
end

-- Split at the altitude to the longest edge. Each half is a thin right-triangular WedgePart.
local function skin(s, key, a, b, c, color, opacity)
	local ab, ac, bc = b - a, c - a, c - b
	if ab.Magnitude > bc.Magnitude and ab.Magnitude >= ac.Magnitude then
		a, c = c, a
	elseif ac.Magnitude > bc.Magnitude then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local n = ac:Cross(ab)
	if n.Magnitude < 0.005 then
		return
	end
	local right = n.Unit
	local back = bc.Unit
	local vertical = back:Cross(right).Unit
	local h = math.abs(ab:Dot(vertical))
	G.Solid(
		s,
		key .. "L",
		"Membrane",
		CFrame.fromMatrix((a + b) * 0.5, right, vertical, back),
		Vector3.new(0.10, h, math.max(0.02, math.abs(ab:Dot(back)))),
		color,
		opacity
	)
	G.Solid(
		s,
		key .. "R",
		"Membrane",
		CFrame.fromMatrix((a + c) * 0.5, -right, vertical, -back),
		Vector3.new(0.10, h, math.max(0.02, math.abs(ac:Dot(back)))),
		color,
		opacity
	)
end

-- The knuckle and notched trailing edge give the silhouette a bat's fingered wing.
local function wing(s, key, cf, sign, span, lift, opacity)
	local wrist = cf.Position
	local function point(x, y, z)
		return cf:PointToWorldSpace(Vector3.new(x * span * sign, y * span, z * span))
	end
	local knuckle = point(0.42, 0.16 + lift * 0.36, -0.32)
	local tip = point(1, 0.10 + lift * 0.82, -0.08)
	local notch = point(0.58, -0.05 + lift * 0.38, 0.075)
	local finger = point(0.53, -0.10 + lift * 0.34, 0.28)
	local inner = point(0.22, -0.04 + lift * 0.12, 0.16)
	skin(s, key .. "web1", wrist, knuckle, inner, dark, opacity * 0.89)
	skin(s, key .. "web2", inner, knuckle, finger, blue, opacity * 0.78)
	skin(s, key .. "web3", finger, knuckle, notch, dark, opacity * 0.91)
	skin(s, key .. "web4", notch, knuckle, tip, blue, opacity * 0.83)
	spar(s, key .. "leading", wrist, knuckle, span * 0.076, aqua, opacity)
	spar(s, key .. "tip", knuckle, tip, span * 0.056, ice, opacity)
	spar(s, key .. "finger", knuckle, finger, span * 0.036, aqua, opacity)
end

local function sweep(s, r, t)
	if t >= 0.43 then
		return
	end
	local u = math.clamp(t / 0.18, 0, 1)
	local sign = if s.accept.actor == "Bat" then -1 else 1
	local flat = Vector3.new(r.direction.X, 0, r.direction.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	local cf = frame(r.areaOrigin or r.origin, flat.Unit)
	local source = if r.impactAt then r.strikeCenters[1] else s:launchPoint()
	local limit = s:clip("sonarSweep", cf, 18, -math.pi / 3, math.pi / 3, 16, 0.1)
	local opacity = 1 - math.clamp((t - 0.16) / 0.27, 0, 1)
	local count = if s.reduced or s.quality == 1 then 3 else 5
	for i = 1, count do
		local a = math.rad(-50 + 100 * (i - 1) / (count - 1))
		local dir = cf.LookVector * math.cos(a) + cf.RightVector * math.sin(a)
		local reach = math.min(17.6, limit(a))
		local tip = reach * (0.62 + 0.38 * u)
		local span = math.min(6.0, tip * 0.56)
		local pos = cf.Position + dir * (tip - span) + up * (0.1 + math.sin(a + sign * u) * 0.75)
		local dispatch = math.clamp((t - (i - 1) * 0.010) / 0.105, 0, 1)
		pos = source:Lerp(pos, dispatch * dispatch * (3 - 2 * dispatch))
		span *= 0.15 + 0.85 * dispatch
		local tangent = up:Cross(dir)
		local root = frame(pos, tangent * sign)
		wing(s, "blade" .. i, root, sign, span, 0.18 + 0.40 * math.sin(math.pi * u + a), opacity)
		if i % 2 == 1 and t < 0.20 then
			pulse(s, "sweep" .. i, pos + dir * span * 0.74, dir, 0.78)
		end
	end
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- All three contours sample one path. The translucent folded membrane belongs only to its head.
local function pressureArc(s, key, plane, radius, width, alpha, head)
	if radius < 0.12 or alpha < 0.018 then
		return
	end
	local lo, hi = if head then -2.01 else -2.75, if head then 1.94 else 2.60
	local pieces = if s.reduced or s.quality == 1 then 6 else 10
	local function taper(a)
		return 0.06 + 0.94 * math.max(0, math.sin(math.pi * (a - lo) / (hi - lo))) ^ 0.75
	end
	local function band(suffix, shift, w, tint, opacity, brightness)
		G.Arc(s, key .. suffix, plane, radius + shift, lo, hi, pieces, {
			color = tint,
			opacity = opacity,
			width = w,
			billboard = true,
			brightness = brightness,
			shape = function(a)
				return w * taper(a), 0
			end,
		})
	end
	if head then
		local function point(a, inset, depth)
			return plane:PointToWorldSpace(
				Vector3.new(math.sin(a) * (radius - inset), depth, -math.cos(a) * (radius - inset))
			)
		end
		for i = 1, pieces do
			local a, b = lo + (hi - lo) * (i - 1) / pieces, lo + (hi - lo) * i / pieces
			local wa, wb = width * taper(a), width * taper(b)
			local left, right = point(a, 0, 0), point(b, 0, 0)
			local innerA, innerB = point(a, wa * 0.78, wa * 1.18), point(b, wb * 0.78, wb * 1.18)
			skin(s, key .. "foldA" .. i, left, right, innerA, blue, alpha * 0.62)
			skin(s, key .. "foldB" .. i, innerA, right, innerB, blue, alpha * 0.62)
		end
		band("body", -width * 0.19, width, aqua, alpha * 0.85, 1.2)
	end
	band(
		"rim",
		0,
		if head then width * 0.37 else width,
		if head then ice else G.Aqua,
		alpha,
		if head then 1.75 else 1.25
	)
end

local function resonantBurst(s, now)
	local a, r, hit = s.accept, s.release, s.hit
	local socket = if a.actor == "Bat" then "CastOrigin" else "Hand"
	if not r or now < r.releaseAt then
		local hand = s:socket(socket)
		local u = math.clamp((now - a.acceptedAt) / math.max(0.03, a.releaseAt - a.acceptedAt), 0, 1)
		local offset = a.aim - hand.Position
		local aim = if offset.Magnitude > 0.01 then offset.Unit else hand.LookVector
		local intake = frame(hand.Position, aim) * CFrame.Angles(math.pi / 2, 0, -0.60 + u * 0.65)
		local coil = math.sin(math.pi * u)
		pressureArc(
			s,
			"intake",
			intake,
			0.52 + 2.62 * coil,
			0.11 + 0.35 * smooth((u - 0.68) / 0.32),
			0.28 + 0.68 * smooth(u / 0.22),
			false
		)
		G.Solid(s, "palm", "Ball", hand, Vector3.one * (0.24 + 0.57 * u), ice, 0.35 + 0.52 * u)
		if u >= 0.55 and not s.once.palmSheet then
			s:play("palmSheet", a.action, hand, {
				scale = 0.42,
				quality = 1,
				follow = function()
					return if not s.release then s:socket(socket) else nil
				end,
			})
		end
		if s.canLight then
			G.Light(s, hand.Position, 3 + 4 * u, 0.75 * u * u)
		end
		return
	end
	local t = now - r.releaseAt
	local contact = if hit then now - hit.resolvedAt else -1
	local duration = if hit then math.max(0, hit.resolvedAt - r.releaseAt) else r.maxDistance / r.speed
	local source = if a.actor == "Bat" then s.launchPet else s.launchHand
	local function sample(age)
		local dist = math.min(r.maxDistance, r.speed * math.clamp(age, 0, duration))
		local pos, dir = s:flight(dist)
		pos += ((source or r.origin) - r.origin) * (1 - smooth(age / 0.13))
		if hit and age >= duration then
			pos = hit.point
		end
		return pos, dir
	end
	local pos, dir = sample(t)
	local face = if hit and hit.outcome == "wall" and contact >= 0 then -hit.normal else dir
	local function planeAt(p, heading, roll)
		return frame(p, heading) * CFrame.Angles(0, 0, roll) * CFrame.Angles(math.pi / 2, 0, 0)
	end
	local radius = 0.55 + 10.3 * smooth(t / 0.15)
	local fade = if contact >= 0 then 1 - smooth(contact / 0.24) else 1
	local peelAmount = smooth((t - 0.14) / 0.23)
	local strength = (0.38 + 0.62 * smooth(t / 0.095)) * (1 - 0.48 * peelAmount) * fade
	pressureArc(
		s,
		"crest",
		planeAt(pos, face, -0.33 + smooth(t / 0.20) * 0.42),
		radius,
		(0.38 + 2.10 * smooth(t / 0.12)) * (1 - 0.76 * peelAmount) * (0.32 + fade * 0.68),
		strength,
		true
	)
	s.crestSheetFrame = frame(pos + up * radius * 0.89, dir)
	if t >= 0.045 and t <= 0.20 and not s.once.crestSheet then
		s:play("crestSheet", a.action, s.crestSheetFrame, {
			scale = 0.92,
			quality = 1,
			follow = function()
				return s.crestSheetFrame
			end,
		})
	end
	for i = 1, 2 do
		-- A filament is born on the lip and slows down. It never restarts at the hand.
		local sincePeel = t - (if i == 1 then 0.093 else 0.163)
		if sincePeel <= 0 then
			continue
		end
		local peel = smooth(sincePeel / 0.12)
		local separation = smooth(sincePeel / 0.29)
		local lag = math.min(if i == 1 then 0.11 else 0.17, (if i == 1 then 8 else 13) / r.speed)
		local age = t - lag * separation
		local ringAge = math.max(0, age - duration)
		local opacity = (if i == 1 then 0.81 else 0.53) * peel * (1 - smooth(ringAge / (0.42 + 0.09 * i)))
		if opacity < 0.018 then
			continue
		end
		local center, heading = sample(age)
		-- A released ring slows just behind the impact, then broadens as it dissipates.
		center -= heading * math.min(i * 1.35 * separation, age * r.speed * 0.12)
		local size = 0.55 + 10.3 * smooth(age / 0.15) - i * 0.82 * separation + 2.7 * smooth(ringAge / 0.45)
		if i == 1 then
			s.crestSheetFrame = frame(center + up * size * 0.89, heading)
		end
		pressureArc(
			s,
			"peel" .. i,
			planeAt(center, heading, 0.13 * i),
			size,
			(if i == 1 then 0.40 else 0.25) * (1 - 0.48 * smooth(ringAge / 0.45)),
			opacity,
			false
		)
	end
	if not hit or contact < 0 or hit.outcome == "air" then
		return
	end
	local normal = if hit.outcome == "wall" then hit.normal else -dir
	if contact < 0.14 then
		pulse(s, "contact", hit.point + normal * 0.15, normal, 1.28)
		local flash = (1 - smooth(contact / 0.14))
		G.Solid(s, "contactCore", "Ball", frame(hit.point, normal), Vector3.one * (0.55 + 2.35 * flash), ice, flash)
		if s.canLight then
			G.Light(s, hit.point, 11, 2.1 * flash)
		end
	end
	local center = hit.blastCenter or hit.point
	local surface = if hit.outcome == "wall"
		then planeAt(hit.point + normal * 0.15, normal, 0)
		else s:floor("pressureFloor", center, dir, 15)
	if surface and contact < 0.82 then
		local limit = s:clip("pressurePrint", surface, 15, -math.pi, math.pi, 28, 0)
		local radiusAt = 14.4 + 0.48 * smooth(contact / 0.26)
		for i = 1, 6 do
			local start = -math.pi + tau * (i - 1) / 6 + 0.04
			G.Arc(s, "print" .. i, surface, radiusAt, start, start + 0.76, 4, {
				color = G.Aqua,
				opacity = 0.63 * (1 - smooth(contact / 0.82)),
				width = 0.21,
				limit = limit,
				crop = true,
				billboard = true,
				visibleAt = function(point, width)
					return s:floorVisible(point, width)
				end,
			})
		end
	end
end

local function fork(s, cf, age, travel, opacity)
	local d = cf.LookVector
	local dist = math.min(travel + 0.4, 7)
	local tail = cf.Position - d * dist
	for _, sign in { -1, 1 } do
		local side = cf.RightVector * sign
		local shoulder = tail + side * 1.55
		local tip = cf.Position + side * (2.2 + 0.36 * math.sin(age * 51)) + cf.UpVector * 0.6
		local edge = tip - side * 0.48
		skin(s, "tine" .. sign, shoulder, tip, edge - d * dist * 0.65, blue, opacity)
		spar(s, "forkSpine" .. sign, tail, shoulder, 0.68, dark, opacity)
		spar(s, "forkLip" .. sign, shoulder, tip, 0.48, aqua, opacity)
		spar(s, "forkEdge" .. sign, edge - d * dist * 0.6, tip, 0.18, ice, opacity)
	end
end

local function flock(s, r, t)
	local count = if s.reduced or s.quality == 1 then 3 elseif s.quality == 2 then 5 else 7
	local cf = frame(r.areaOrigin or r.origin, Vector3.new(r.direction.X, 0, r.direction.Z).Unit)
	local limit = s:clip("sonarFlock", cf, 18, -math.pi / 2, math.pi / 2, 20, 0.1)
	for i = 1, count do
		local age = t - 0.055 * (i - 1)
		if age < 0 or age >= 1.46 then
			continue
		end
		local bearing = math.ceil((i - 1) / 2) / math.floor(count / 2)
		local a = math.rad(70 * bearing * (if i % 2 == 0 then -1 else 1))
		local dir = cf.LookVector * math.cos(a) + cf.RightVector * math.sin(a)
		local dist = math.min(15.5, limit(a) - 2)
		if dist < 1 then
			continue
		end
		local out = math.min(age / 0.68, 1)
		local back = math.clamp((age - 0.68) / 0.78, 0, 1)
		local home = s:socket(if s.accept.actor == "Bat" then "CastOrigin" else "Hand").Position
		local start = if r.impactAt then r.strikeCenters[1] else s:launchPoint()
		local pos = start:Lerp(cf.Position + dir * dist, smooth(out)):Lerp(home, smooth(back))
			+ up * (math.sin(out * math.pi) * 5.4 + math.sin(back * math.pi) * 3.2)
		local toward = home - (cf.Position + dir * dist)
		local flat = Vector3.new(toward.X, 0, toward.Z)
		local incoming = if flat.Magnitude > 0.001 then flat.Unit else -dir
		local heading = CFrame.lookAlong(pos, dir):Lerp(CFrame.lookAlong(pos, incoming), math.min(back * 4, 1))
		local fade = smooth(age / 0.07) * (1 - back)
		local lift = math.sin(age * 14 + i * 0.70) * 0.69
		for _, sign in { -1, 1 } do
			wing(s, "echo" .. i .. "/" .. sign, heading, sign, if i == 1 then 3.6 else 2.05, lift, fade)
		end
		if out == 1 and back < 0.32 then
			pulse(s, "answer" .. i, pos, -dir, 0.85)
		end
	end
end

-- Restrict the solid resonator to the impact side of a wall. Low ribs leave the boss
-- warning surface clear, even when the acoustic shell spans the player's escape route.
local function surfacePoint(s, origin, point, limit)
	local delta = point - origin
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude > 0.01 then
		local allowed = limit(math.atan2(flat.X, -flat.Z))
		if flat.Magnitude > allowed then
			point -= flat.Unit * (flat.Magnitude - allowed)
		end
	end
	local hit = s.hit
	if hit and hit.outcome == "wall" then
		local depth = (point - hit.point):Dot(hit.normal)
		if depth < 0.12 then
			point += hit.normal * (0.12 - depth)
		end
	end
	if point.Y < origin.Y + 0.85 and not s:floorVisible(point, 0.45) then
		point += up * (origin.Y + 0.9 - point.Y)
	end
	return point
end

local function chorus(s, center, forward, radius, phase, alpha, contact)
	local limit = if contact then s:clip("chorusWalls", CFrame.new(center), 19, -math.pi, math.pi, 32, 0.1) else nil
	local cf = frame(center, forward)
	local count = if s.reduced or s.quality == 1 then 6 else 10
	for voice = 1, 3 do
		local open = smooth((phase - (voice - 1) * 0.15) / 0.42)
		local strength = if voice == 1 then 1 else open * (if voice == 2 then 0.70 else 0.50)
		if strength <= 0.015 then
			continue
		end
		local orbit = cf * CFrame.Angles(0, tau * voice / 3 + phase * 0.63, 0) * CFrame.Angles(0, 0, 0.40)
		local last
		for j = 0, count do
			local a = math.pi * j / count
			local amp = radius * (0.89 + 0.105 * math.cos(a * 4 - phase * 5 + voice))
			local p = orbit:PointToWorldSpace(Vector3.new(math.cos(a) * amp, math.sin(a) * amp * 0.88, 0))
			if limit then
				p = surfacePoint(s, center, p, limit)
			end
			if last then
				local key = "voice" .. voice .. "/" .. j
				local inner = center:Lerp(p, if voice == 1 then 0.75 else 0.94) + cf.LookVector * 0.5
				if limit then
					inner = surfacePoint(s, center, inner, limit)
				end
				skin(s, key .. "vane", last, p, inner, if voice == 2 then blue else dark, alpha * strength * 0.83)
				spar(s, key, last, p, math.max(0.13, radius * 0.062 * strength),
					if voice == 1 then ice else aqua, alpha * strength)
			end
			last = p
		end
	end
end

function Resonance.Render(s, now)
	local a, r, hit = s.accept, s.release, s.hit
	if hit and hit.outcome == "canceled" then
		return
	end
	if now < a.acceptedAt then
		return
	end
	if a.slot == 2 then
		resonantBurst(s, now)
		return
	end
	if not r or now < r.releaseAt then
		if now > a.releaseAt then
			return
		end
		local source = s:socket(if a.actor == "Bat" then "CastOrigin" else "Hand")
		if s.canLight then
			local gather = math.clamp(1 - (a.releaseAt - now) / 0.18, 0, 1)
			G.Light(s, source.Position, 5 + 3 * gather, 0.92 * gather * gather)
		end
		s:play("sonarIntake", a.action, source, {
			scale = if a.slot == 1 then 0.36 else 0.64,
			follow = function()
				return if not s.release then s:socket(if a.actor == "Bat" then "CastOrigin" else "Hand") else nil
			end,
		})
		return
	end
	if r.impactAt and now < r.impactAt then
		local point, heading, u = AreaFlight.Sample(r, Moves[r.slot], s:launchPoint(), now)
		if point then
			local cf = frame(point, heading)
			local span = (if r.slot == 4 then 3.5 else 2.7) * (0.45 + 0.55 * u)
			wing(s, "leadWing", cf, 1, span, 0.55 - 0.4 * u, 1)
			if r.slot == 4 then
				wing(s, "leadWingLeft", cf, -1, span, 0.55 - 0.4 * u, 1)
			end
			pulse(s, "lead" .. math.floor(u * (if s.reduced then 2 else 4)), point, heading, 0.58)
		end
		return
	end
	local t = now - (r.impactAt or r.releaseAt)
	local age = if hit then now - hit.resolvedAt else -1
	local d = r.direction
	if r.slot == 1 then
		sweep(s, r, t)
	elseif r.slot == 4 then
		flock(s, r, t)
	elseif age < 0 then
		local travel = math.min(t * r.speed, r.maxDistance)
		local pos, heading = s:flightFromSocket(travel)
		local cf = frame(pos, heading)
		if r.slot == 3 then
			fork(s, cf, t, travel, 1)
		else
			chorus(s, pos, heading, 0.55 + 3.25 * smooth(t / 0.15), t * 3, 1)
		end
		local band = math.floor(travel / (if s.reduced or s.quality == 1 then 12 else 7))
		pulse(s, "flight" .. band, pos, heading, if r.slot == 3 then 0.85 else 1.22)
	end
	if hit and age >= 0 then
		local pt = hit.point
		local normal = if hit.outcome == "wall" then hit.normal else -d
		if age < 0.18 then
			pulse(s, "break", pt, normal, if hit.outcome == "air" then 0.52 elseif r.slot == 5 then 2.0 else 1.12)
		end
		if hit.outcome == "air" or r.slot ~= 5 then
			return
		end
		local life = 1.08
		if age >= life then
			return
		end
		local u = math.min(age / 0.32, 1)
		local alpha = 1 - math.clamp((age - 0.26) / (life - 0.26), 0, 1)
		local center = hit.blastCenter or pt
		local floor = s:floor("chorusResonator", center, d, 19)
		local base = if hit.outcome == "wall"
			then center + normal * 1.4
			else (if floor then floor.Position + up * 0.8 else center)
		chorus(
			s,
			base,
			if hit.outcome == "wall"
				then normal
				else (if Vector3.new(d.X, 0, d.Z).Magnitude > 0.001
					then Vector3.new(d.X, 0, d.Z).Unit
					else Vector3.zAxis),
			3 + 13.3 * u,
			age * 2.2,
			alpha,
			true
		)
	end
end

return Resonance
