-- Sunwell only. Active poses come from RegentDrive. Release records are
-- created exclusively from EnemyFX Impact. No projected or scheduled hits.
local art = require(script.Parent.RegentArt)
local sprite = art.draw
local Sun = { begin = art.begin, finish = art.finish }
local line = "SunwellRegent.StaffSightline"
local mark = "SunwellRegent.DialStrike"
local wave = "SunwellRegent.ThreeEruptions"
local life = { [line] = 1.13, [mark] = 1.35, [wave] = 1.03 }
function Sun.owns(key)
	return life[key] ~= nil
end
function Sun.life(key)
	return life[key]
end
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local up, pi = Vector3.yAxis, math.pi
local tau = pi * 2
local color = Color3.fromHex
local gold, amber, hot, ink, aqua, red =
	color("FFB716"), color("FB5704"), color("FFFECC"), color("172143"), color("29E6ED"), color("DE3F12")
local metal = Enum.Material.Metal
local function sat(a)
	return math.clamp(a, 0, 1)
end
local function ease(a)
	a = sat(a)
	return a * a * (3 - 2 * a)
end
local function axis(dir)
	return if math.abs(dir:Dot(up)) > 0.97 then Vector3.xAxis else up
end
local function shaft(draw, k, a, b, w, c, alpha, mat)
	local d = b - a
	if d.Magnitude < 0.025 or alpha < 0.02 then
		return
	end
	local frame = CFrame.lookAlong((a + b) * 0.5, d, axis(d.Unit)) * rot(-pi / 2, 0, 0)
	draw(k, frame, v(w, d.Magnitude, w), c, alpha, mat)
end
local function ray(draw, k, a, b, w, x, c, alpha)
	local d = b - a
	if d.Magnitude > 0.02 then
		draw(k, a, b, d, d, axis(d.Unit), 0, 0, w, x, c, alpha, true)
	end
end
local function curl(draw, k, frame, r, turn, rise, w, c, alpha)
	local p = frame * rot(0, turn, 0)
	local q = frame * rot(0, turn + 2.31, 0)
	local a = p.Position + p.LookVector * r
	local b = q.Position + q.LookVector * r + frame.UpVector * rise
	draw(k, a, b, -p.RightVector, -q.RightVector, frame.UpVector, r * 0.86, r * 0.86, w * 0.07, w, c, alpha, true)
	draw(
		k .. "rim",
		a,
		b,
		-p.RightVector,
		-q.RightVector,
		frame.UpVector,
		r * 0.86,
		r * 0.86,
		0.03,
		w * 0.22,
		hot,
		0.88 * alpha,
		true
	)
end
local function hotRing(k, frame, sz, clock, count, draw, opacity, tint)
	for j = 1, count do
		local theta = tau * j / count + clock
		curl(
			draw,
			k .. j,
			frame,
			sz * (1 + 0.074 * math.sin(theta * 3 + clock)),
			theta,
			sz * 0.19,
			sz * 0.095,
			tint,
			opacity
		)
	end
end
local function head(k, center, sz, t, draw, spike, amp)
	local basis = cf(center) * rot(0.44, t * 2, 0.29)
	for i = 1, 4 do
		local dir = (basis * rot(0, i * pi * 0.5, 0)).LookVector
		shaft(
			spike,
			k .. "sh" .. i,
			center + dir * sz * 0.67,
			center + dir * sz * 0.88,
			0.12 * sz,
			if i % 2 == 0 then hot else gold,
			amp
		)
	end
	hotRing(k .. "pulse", basis, sz * 0.59, -t * 3, 3, draw, amp, gold)
end
function Sun.wind(cast, fp, tip, p, aim, low, mesh, spike, draw, now)
	local m = cast.model
	if not m then
		return
	end
	local staff = m:FindFirstChild("Staff")
	local chest = m:FindFirstChild("UpperTorso")
	if not staff or not chest then
		return
	end
	local base = staff.CFrame * v(0, staff.Size.Y * 0.5, 0)
	local bar = tip - base
	local k = "sun" .. cast.key
	local t = now - (cast.lockAt or now)
	local side = aim:Cross(up).Unit
	-- Stagger can extend a hold. It cannot unspool a charge.
	p = math.max(cast.solar or 0, p)
	cast.solar = p
	local load = 0.18 + 0.82 * ease(p / 0.48)
	local close = ease((p - 0.78) / 0.215)
	local power = load * (1 - 0.23 * close)
	local strength = 0.38 + 0.62 * load
	local y0 = if fp then fp.origin.Y else chest.Position.Y - 16
	local function high(pos, minY)
		return pos + up * math.max(0, minY + y0 - pos.Y)
	end
	local wisp = (t * 1.14) % 1
	if cast.move == line then
		-- A strand hauls from each ferrule, crossing the grip in opposite
		-- directions before both mouths collapse into the exact posed tip.
		local basis = CFrame.lookAlong(base, bar, axis(bar.Unit))
		local hub = high(base:Lerp(tip, 0.59), 12)
		local tipSize = (6 + 12 * power) * (1 - 0.27 * close)

		for sign = -1, 1, 2 do
			local start = if sign == 1 then base else tip
			local phase = t * sign * 3.85
			local count = if low then 4 else 7
			local a = start
			for i = 1, count do
				local f = i / count
				local angle = phase + sign * f * 6.6
				local radial = basis.RightVector * math.cos(angle) + basis.UpVector * math.sin(angle)
				local radius = math.sin(pi * f) * power * (if sign == 1 then 12 else 15)
				local spine = if sign == 1 then base:Lerp(tip, f) else tip:Lerp(hub, math.sin(pi * f))
				local b = high(spine + radial * radius + up * math.sin(pi * f) * 6 * load, 5)
				if i == count then
					b = tip
				end
				local id = k .. "belt" .. sign .. "." .. i
				ray(draw, id, a, b, 1.46 * power, 2.24 * power, if sign == 1 then gold else amber, 0.84 * strength)
				ray(draw, id .. "edge", a, b, 0.43 * load, 0.2, hot, strength)
				if i < count then
					local q = (t * 1.9 + i / count) % 1
					sprite(4, b, 6.6 * power, 11 * power, q, 0.74 * strength, math.deg(angle))
				end
				a = b
			end
			local pole = cf(hub) * rot(0.31 * sign, 0, 0.53 * sign)
			hotRing(
				k .. "wrap" .. sign,
				pole,
				(12 + 3 * sign) * power,
				phase,
				3,
				draw,
				0.86 * strength,
				if sign == 1 then gold else aqua
			)
		end
		sprite(1, tip, tipSize * 1.6, tipSize * 1.6, wisp, 0.88, 130 * t)
		sprite(3, tip, tipSize * 0.68, tipSize * 0.68, wisp, 0.98)
		head(k, tip, tipSize * 0.75, t, draw, spike, strength)
		if not low then
			sprite(1, base, 10 * power, 10 * power, 1 - wisp, 0.77, -120 * t)
		end
	elseif cast.move == mark then
		-- Vertical clock behind the shoulders. The pointer counts toward
		-- north over the accepted disc, with no extra footprint outside it.
		local center = chest.Position - aim * 19 - side * 5 + up * 0.7
		local radius = (6 + 16.6 * power)
		local clock = CFrame.lookAlong(center, (aim + side * 0.75).Unit) * rot(-pi / 2, 0, 0)
		sprite(2, center, radius * 2.35, radius * 2.35, wisp, 1, -t * 39)
		sprite(1, center + aim * 1.2, radius * 0.83, radius * 0.83, wisp, 0.94, 138 * t)
		-- Keep the raised shaft physically connected to the dial hub.
		ray(draw, k .. "bridge", center, staff.Position, 1.07, 0.22, gold, strength)
		local pointer = center + (clock * rot(0, -tau * p, 0)).LookVector * radius * 0.76
		shaft(spike, k .. "time", center, pointer, 1.61, hot, strength)
		hotRing(k .. "clock", clock, radius * 0.934, t * 0.91, 4, draw, 0.85, gold)
		for j = 1, 12 do
			local f = clock * rot(0, t * 0.91 + j * pi / 6, 0)
			local d = f.LookVector
			local len = if j % 3 == 0 then 1.14 else 0.99
			shaft(
				mesh,
				k .. "scale" .. j,
				center + d * radius * 0.78,
				center + d * radius * len,
				radius * 0.073,
				ink,
				0.98,
				metal
			)
			if j % 3 == 0 then
				sprite(3, center + d * radius, 6.5 * load, 6.5 * load, wisp, 0.94)
				shaft(
					spike,
					k .. "hand" .. j,
					center + d * radius * 0.86,
					center + d * radius * 1.24,
					radius * 0.05,
					hot,
					1
				)
			end
		end
		local crown = high(base, 8)
		sprite(3, crown, 15 * power, 15 * power, wisp, 0.95)
		sprite(1, tip, 7 * power, 7 * power, wisp, 0.95)
		hotRing(k .. "pin", cf(crown), 7 * power, -t * 4, 3, draw, 0.93, aqua)
		if fp and fp.radius then
			local c = fp.origin + up * 0.24
			local d = (CFrame.lookAlong(c, aim) * rot(0, tau * (1 - p), 0)).LookVector
			local endPoint = c + d * fp.radius * 0.78
			shaft(mesh, k .. "shade", c, endPoint, 0.92, ink, 0.94, metal)
			ray(draw, k .. "needle", c + up * 0.38, endPoint + up * 0.38, 0.85, 0.15, gold, 0.96)
			if not low then
				for j = -1, 1, 2 do
					local a = center + side * radius * 0.84 * j
					local b = c + side * fp.radius * 0.64 * j
					draw(k .. "tie" .. j, a, b, up, -up, side, 8, 3, 0.63, 0.12, gold, 0.72, true)
				end
			end
		end
	elseif cast.move == wave then
		-- Three separate coronae follow the turning shaft. Carry their
		-- positions until release so the sparks depart from the held pose.
		cast.sunStack = cast.sunStack or {}
		for i = 1, 3 do
			local f = (i - 1) * 0.49 + 0.01
			local foot = base:Lerp(tip, f)
			local scale = (0.18 + 0.82 * ease((p - 0.055 * (i - 1)) / 0.38)) * (1 - 0.33 * close)
			local point = foot - up * (2.4 * scale) + (foot - staff.Position) * 0.57 * scale
			point = high(point, 7)
			cast.sunStack[i] = point
			local sz = scale * (12.8 + i * 0.36)
			local a = t * (if i == 2 then -3.8 else 3.6) + i * 2
			local id = k .. "star" .. i
			ray(draw, id .. "rod", foot, point, 0.45, 1.1, hot, 0.89)
			sprite(1, point, sz * 1.18, sz * 1.18, (wisp + i * 0.26) % 1, 0.86, math.deg(a))
			sprite(3, point - aim, sz, sz, (wisp + 0.3 * i) % 1, 1)
			local pole = cf(point) * rot(0.29 * math.sin(a), 0, 0.32 * (i - 2))
			hotRing(id, pole, sz * 0.55, a, 3, draw, 0.9, gold)
			if not low then
				sprite(4, point + up * sz * 0.32, sz * 0.72, sz * 1.32, wisp, 0.83, (i - 2) * 16)
			end
			shaft(spike, id .. "tooth", point, point + up * sz * 0.79, sz * 0.12, hot, 0.82)
		end
		hotRing(
			k .. "sky",
			cf(chest.Position + up * 5) * rot(0.23, 0, -0.14),
			22 * power,
			t * 2.2,
			4,
			draw,
			0.86,
			amber
		)
		sprite(1, tip, 9 * load, 9 * load, wisp, 0.91)
	end
end
-- Contact is one server event per accepted section. Travelling energy
-- and residual traces have no hit queries.
local function channel(fx, t, low, mesh, spike, draw, fade)
	local k = fx.id
	local c, d, r = fx.c + up * 0.23, fx.d, fx.r
	local tip = fx.socket
	local w, l = fx.w, fx.l
	local reach = c + d * (l * 0.975) + up * math.min(4, w * 0.24)
	local travel = 1 - (1 - sat(t / 0.56)) ^ 2
	local front = tip:Lerp(reach, travel)
	local prev = fx.previous or tip
	fx.previous = front
	local bright = 1 - ease((t - 0.35) / 0.55)
	local size = math.min(w, 23)
	local heat = fade * bright
	-- Fill both rails immediately. The beam starts at the release socket.
	for i = -1, 1, 2 do
		local start = c + r * i * w * 0.46
		ray(draw, k .. "track" .. i, start, start + d * l, 0.37, 0.64, gold, 0.95 * fade)
		for j = 0, 4 do
			local a = start + d * (l * (j + 0.1) / 5)
			local b = a + d * l * 0.105 - r * i * w * 0.24
			shaft(mesh, k .. "slat" .. i .. "_" .. j, a, b, math.min(0.77, l * 0.075), amber, fade)
		end
	end
	for i, col in { ink, red, amber, gold, hot } do
		local breadth = size * ({ 0.67, 0.57, 0.41, 0.27, 0.112 })[i]
		ray(draw, k .. "core" .. i, tip, reach, breadth * 0.78, breadth, col, heat * ({ 0.38, 0.56, 0.7, 0.9, 1 })[i])
	end
	local along = reach - tip
	local direction = if along.Magnitude > 0.1 then along.Unit else d
	local basis = CFrame.lookAlong(front, direction, axis(direction)) * rot(-pi / 2, 0, 0)
	local radius = size * (0.41 + 0.1 * math.sin(pi * travel))
	shaft(spike, k .. "spear", front - direction * radius, front + direction * radius * 0.71, radius * 0.64, hot, fade)
	shaft(mesh, k .. "head", prev - direction * 0.8, front + direction * radius * 0.19, radius * 0.93, gold, heat)
	sprite(1, front, radius * 2.76, radius * 2.76, (t * 1.6) % 1, fade, 195 * t)
	sprite(5, front + direction, radius * 2.87, radius * 2.87, sat(t / 0.94), fade)
	sprite(3, front, radius * 1.32, radius * 1.32, (t * 2) % 1, heat)
	hotRing(k .. "crest", basis, radius, 8 * t, 4, draw, fade, gold)
	for sign = -1, 1, 2 do
		local offset = r * sign * size * 0.29
		local last = tip
		for j = 1, 5 do
			local frac = j / 5
			local angle = frac * 6.2 - 8 * t
			local pt = tip:Lerp(reach, frac) + offset * math.sin(angle) + up * (4 + sign * 3 * math.cos(angle) + t * 8)
			local id = k .. "wake" .. sign .. "_" .. j
			ray(draw, id, last, pt, 1.37, 0.36, if sign == 1 then hot else amber, 0.91 * fade)
			if not low or j % 2 == 1 then
				sprite(4, pt, size * 0.40, size * 0.76, (t * 1.52 + 0.2 * j) % 1, 0.78 * fade, -sign * 56)
			end
			last = pt
		end
		shaft(spike, k .. "wing" .. sign, prev + offset - up, front + offset * 0.35, 1.5, hot, heat)
	end
	sprite(5, reach, 1.3 * size, 1.3 * size, sat(t / 1.06), fade)
end
local function fracture(fx, t, low, mesh, spike, draw, fade)
	local k = fx.id
	local c = fx.c + up * 0.17
	local rad = fx.outer
	local open = 1 - (1 - sat(t / 0.52)) ^ 3
	local roll = rad * (0.23 + 0.73 * open)
	local tip = fx.socket
	local height = rad * (1.08 + 0.83 * ease(t / 0.21)) * (1 - ease((t - 0.46) / 0.73))
	local cap = c + up * height
	local warmth = 1 - ease((t - 0.46) / 0.68)
	ray(draw, k .. "link", tip, c, 1.25, 0.66, hot, fade)
	-- The pillar is raised at the locked centre. Twelve black rays and
	-- illuminated insets split the original disc at once.
	for j, col in { ink, amber, gold, hot } do
		local w = rad * ({ 0.69, 0.51, 0.32, 0.16 })[j]
		ray(draw, k .. "column" .. j, c, cap, w, w * 0.32, col, ({ 0.52, 0.71, 0.9, 1 })[j] * warmth)
	end
	shaft(spike, k .. "pillar", c, cap, rad * 0.25, hot, warmth)
	sprite(4, c + up * height * 0.53, rad * 1.08, height * 1.21, (t * 1.4) % 1, 0.95 * warmth)
	sprite(5, c + up * height * 0.58, rad * 1.77, rad * 1.77, sat(t / 1.25), fade)
	sprite(2, cap, rad * 1.25, rad * 1.25, (t * 0.7) % 1, warmth, 165 * t)
	local count = if low then 8 else 12
	local base = CFrame.lookAlong(c, fx.d)
	for i = 1, count do
		local id = k .. "ray" .. i
		local face = base * rot(0, tau * i / count, 0)
		local d = face.LookVector
		local bend = c + d * rad * 0.46 + face.RightVector * (if i % 2 == 1 then 1 else -1) * rad * 0.093
		local endPoint = c + d * rad * 0.975
		shaft(mesh, id, c, bend, 1.65, ink, fade, metal)
		ray(draw, id .. "seam", c + up * 0.55, bend + up * 0.55, 0.43, 0.75, hot, fade)
		ray(draw, id .. "seam2", bend, endPoint, 1.36, 0.09, gold, fade)
		local arm = base * rot(0, tau * i / count + t * 0.74, 0)
		local foot = c + arm.LookVector * roll
		local rise = rad * (0.56 + 0.22 * math.sin(i * 4 + t * 7) + 0.24 * open) * fade
		local top = foot + up * rise + arm.RightVector * 3.7
		local before = fx[id] or c
		shaft(spike, id .. "shard", foot, top, 1.82, gold, fade)
		ray(draw, id .. "wake", before, top, 0.99, 0.13, hot, fade)
		fx[id] = top
		sprite(4, foot + up * rise * 0.54, rad * 0.73, rise * 1.44, (t * 1.2 + i * 0.17) % 1, 0.92 * fade, -16)
		if not low and i % 2 == 0 then
			sprite(6, foot + up * 7, 17, 16, sat(t / 1.16), fade)
		end
	end
	hotRing(k .. "wheel", cf(c + up * (3 + t * 11)), roll, -t * 3.25, 5, draw, fade, gold)
	hotRing(k .. "vortex", cf(c + up * (8 + t * 14)), roll * 0.64, t * 5.6, 4, draw, warmth, aqua)
end
local function eruption(fx, t, low, mesh, spike, draw, fade)
	local k, c, d, r = fx.id, fx.c + up * 0.15, fx.d, fx.r
	local l, w = fx.l, fx.w
	local i = fx.index
	local span = math.min(w, l * 1.55)
	local open = 1 - (1 - sat(t / 0.245)) ^ 3
	local h = (0.42 + 1.12 * open) * math.min(span, 22) * (0.85 + i * 0.09)
	local lift = ease((t - 0.165) / 0.48)
	local pivot = c + d * l * 0.48
	local edge = pivot + up * (h + lift * 6)
	local previous = fx.previous or pivot
	fx.previous = edge
	local clear = 1 - ease((t - 0.115) / 0.32)
	local fire = 1 - ease((t - 0.19) / 0.65)
	local start = (fx.cast.sunStack and fx.cast.sunStack[i]) or fx.socket
	if t < 0.16 then
		ray(draw, k .. "flash", start, pivot, 1.81, 0.5, gold, 1 - t / 0.16)
	end
	-- Vertical planes across this section only. At +.18 the lower dust is
	-- already climbing, exposing the next red area.
	for sign = -1, 1, 2 do
		local a = c + r * w * 0.46 * sign
		ray(draw, k .. "rail" .. sign, a, a + d * l, 0.71, 0.54, gold, fade)
		local foot = pivot + r * w * sign * 0.084 + up * (lift * 13)
		local peak = edge + r * w * 0.395 * sign
		local base = c + d * l * 0.12 + r * w * sign * 0.31
		local cut = c + d * l * 0.88 - r * w * sign * 0.31
		shaft(mesh, k .. "cut" .. sign, base, cut, 0.99, ink, fade, metal)
		ray(draw, k .. "cutgold" .. sign, base + up * 0.32, cut + up * 0.32, 0.91, 0.22, hot, fade)
		shaft(mesh, k .. "slate" .. sign, foot, peak, span * 0.175, ink, 0.96 * fire, metal)
		shaft(spike, k .. "lip" .. sign, foot + up * 0.42, peak + up * 1.43, span * 0.106, gold, fire)
		ray(draw, k .. "fringe" .. sign, foot, peak, 1.3, 0.34, hot, fire)
		local apex = foot:Lerp(peak, 0.59)
		sprite(4, apex, span * 0.74, h * 0.98, (t * 1.77 + 0.25 * sign) % 1, 0.82 * fire, -sign * 17)
		if not low then
			sprite(5, peak, span * 0.62, span * 0.62, sat(t / 0.9), 0.86 * fade)
			shaft(spike, k .. "fissure" .. sign, foot, edge + r * sign * span * 0.17, span * 0.081, hot, fire)
		end
	end
	shaft(spike, k .. "rise", previous - up * span * 0.3, edge, span * 0.143, hot, fire)
	local front = pivot + up * (h * 0.5 + lift * 12)
	sprite(6, front, span * 1.5, h * 1.22, sat(t / 0.95), fade)
	sprite(3, edge, span * 0.61, span * 0.61, (t * 1.8) % 1, fire)
	sprite(5, pivot + up * span * 0.36, span * 1.1, span * 0.78, sat(t / 0.38), clear)
	hotRing(k .. "curl", cf(edge - up * span * 0.17) * rot(0.22, 0, 0.27), span * 0.48, t * 8, 3, draw, fire, gold)
end
function Sun.release(fx, t, low, mesh, spike, draw, plane)
	local m = fx.cast.move
	local u = sat(t / life[m])
	local fade = 1 - ease((u - 0.39) / 0.6)
	local target = m == mark
	local center = if target then fx.c else fx.c + fx.d * fx.l * 0.5
	local width = if target then fx.outer * 1.96 else fx.w
	local depth = if target then width else fx.l
	if fx.print then
		plane(
			fx.id .. "floor",
			CFrame.lookAlong(center + up * 0.06, fx.d),
			width,
			depth,
			fx.print,
			math.min(15, math.floor(u * 16)),
			1 - 0.88 * fade
		)
	end
	if m == line then
		channel(fx, t, low, mesh, spike, draw, fade)
	elseif m == mark then
		fracture(fx, t, low, mesh, spike, draw, fade)
	else
		eruption(fx, t, low, mesh, spike, draw, fade)
	end
end
return Sun
