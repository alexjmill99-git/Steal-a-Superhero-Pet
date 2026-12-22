-- Meridian Reach. Wind reads the live crystal. Impact owns a detached copy
-- of its last position. Only the two accepted Impact messages can land stars.
local Sky = {}
local modes =
	{ ["MeridianSeer.MeridianSight"] = 1, ["MeridianSeer.SteppedOrbit"] = 2, ["MeridianSeer.FallingMarkers"] = 3 }
function Sky.owns(k)
	return modes[k]
end
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local up, tau = Vector3.yAxis, 2 * math.pi
local sin, cos = math.sin, math.cos
local rgb = Color3.fromHex
local night, blue, cyan, white, gold, rose =
	rgb("381779"), rgb("6465FF"), rgb("35E9FF"), rgb("FFFEF2"), rgb("FFC650"), rgb("FF78D7")
local function sat(x)
	return math.clamp(x, 0, 1)
end
local function ease(x)
	x = sat(x)
	return x * x * (3 - 2 * x)
end
local player = game.Players.LocalPlayer
local settings = require(script.Parent.Parent.feedback.Settings)
local assets = game:GetService("AssetService")
local sheets = require(script.Parent.EnemyCastLateSheets)
local fallback = {
	sheets.meridianSight.source,
	sheets.steppedOrbit.source,
	sheets.fallingMarkers.impact1,
	sheets.fallingMarkers.source,
}
local folder = Instance.new("Folder")
folder.Name = "SeerSky"
local images, boards = {}, {}
local ready = false
local studio = game:GetService("RunService"):IsStudio()
local function warm()
	if ready or player:GetAttribute("TowerFloor") ~= 18 then
		return
	end
	ready = true
	folder.Parent = workspace
	local enc = game:GetService("EncodingService")
	for i, name in { "SeerChart", "SeerSash", "SeerNova", "SeerPillar" } do
		local ok, err = pcall(function()
			if studio and workspace:GetAttribute("SeerCheckFallback") then
				return
			end
			local b = enc:DecompressBuffer(
				enc:Base64Decode(buffer.fromstring(require(script.Parent:WaitForChild(name)))),
				Enum.CompressionAlgorithm.Zstd
			)
			local raw = buffer.create(384 * 384 * 4)
			for j = 0, 384 * 384 - 1 do
				buffer.writeu32(raw, j * 4, buffer.readu32(b, 4 * buffer.readu8(b, 1024 + j)))
			end
			local img = assert(assets:CreateEditableImage({ Size = Vector2.new(384, 384) }))
			img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
			images[i] = img
		end)
		folder:SetAttribute(name, if ok then images[i] ~= nil else tostring(err))
		task.wait()
	end
end
player:GetAttributeChangedSignal("TowerFloor"):Connect(warm)
task.defer(warm)
local drawn, loaded, elapsed, last = 0, 0, 0, 0
local dim = 1
local function sprite(i, p, w, h, t, alpha, angle, tint)
	if alpha < 0.02 or not workspace.CurrentCamera then
		return
	end
	local c = workspace.CurrentCamera.CFrame
	alpha *= sat(((p - c.Position):Dot(c.LookVector) / w - 0.24) * 2.35) * dim
	if alpha < 0.02 then
		return
	end
	drawn += 1
	local obj = boards[drawn]
	if not obj then
		local pivot = Instance.new("Attachment")
		pivot.Name = "SeerNode"
		local board = Instance.new("BillboardGui")
		board.LightInfluence = 0
		board.Adornee = pivot
		board.Name = "Starlight"
		local label = Instance.new("ImageLabel")
		label.Name = "Niagara"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Parent = board
		obj = { pivot = pivot, board = board, sheet = label }
		boards[drawn] = obj
	end
	local sheet = obj.sheet
	local img = images[i]
	local side = if img or i == 3 then 4 else 8
	local tile = if img then 96 elseif side == 8 then 128 else 256
	if obj.kind ~= i or obj.img ~= img then
		if img then
			sheet.ImageContent = Content.fromObject(img)
		else
			sheet.Image = fallback[i]
		end
		sheet.ImageRectSize = Vector2.new(tile, tile)
		obj.kind = i
		obj.img = img
	end
	local cell = math.clamp(math.floor(t * 16), 0, 15)
	sheet.ImageRectOffset = Vector2.new(cell % side * tile, math.floor(cell / side) * tile)
	sheet.ImageColor3 = tint or white
	sheet.ImageTransparency = 1 - sat(alpha)
	sheet.Rotation = angle or 0
	obj.pivot.Parent = workspace.Terrain
	obj.pivot.WorldPosition = p
	obj.board.Size = UDim2.fromScale(w, h)
	obj.board.Parent = folder
	if studio and sheet.IsLoaded then
		loaded += 1
	end
end
function Sky.begin()
	drawn, loaded, elapsed = 0, 0, 0
	if ready then
		dim = if settings.ReduceFlashes() then 0.72 else 1
	end
end
function Sky.finish()
	if drawn == 0 and last == 0 then
		return
	end
	for i = drawn + 1, last do
		local o = boards[i]
		o.pivot.Parent = nil
		o.board.Parent = nil
	end
	if studio then
		folder:SetAttribute("Cost", math.round(elapsed * 1e6))
		folder:SetAttribute("Active", drawn)
		folder:SetAttribute("Loaded", loaded)
	end
	last = drawn
end
local facet, beam
local function line(id, a, b, w, color, opacity, flat, finish)
	local d = b - a
	beam(id, a, b, d, d, up, 0, 0, w, finish or w, color, opacity, not flat)
end
local function arc(id, p, x, y, r, a, span, w, col, alpha, flat)
	local u, vv = x * cos(a) + y * sin(a), y * cos(a) - x * sin(a)
	local b = a + span
	local z, k = x * cos(b) + y * sin(b), y * cos(b) - x * sin(b)
	local c = 4 / 3 * math.tan(span / 4) * r
	beam(id, p + u * r, p + z * r, vv, k, x:Cross(y), c, c, w, if flat then w else 0.28 * w, col, alpha, not flat)
end
local function star(id, p, d, r, s, t, col, alpha)
	local face = CFrame.fromMatrix(p, r, up, -d) * rot(0, t * 0.37, t)
	for i = 1, 4 do
		local axis = face * rot(0, 0, i * math.pi / 2)
		local len = if i % 2 == 0 then s else 0.68 * s
		facet(id .. i, axis * cf(0, len * 0.4, 0), v(0.36 * s, len, 0.43 * s), if i % 2 == 0 then col else white, alpha)
	end
end
local function twin(key, i, orb, mark, age, phase, d, r, low)
	local sign = if i == 1 then -1 else 1
	local col = if i == 1 then gold else cyan
	local split = ease((phase - 0.14) / 0.45)
	local high = mark + up * (if i == 1 then 16 else 21)
	local start = orb + (r * sign * 14 - up * 14) * split
	local mid = start:Lerp(high, ease((phase - 0.53) / 0.34)) + up * (2 * sin(split * math.pi))
	local fall = ease((age + 0.19) / 0.19)
	local pos = mid:Lerp(mark + up * 4, fall)
	local scale = (0.2 + 0.8 * split) * (1 - 0.22 * fall)
	local alpha = ease(phase / 0.24)
	local id = key .. "t" .. i
	sprite(1, pos, 21 * scale, 21 * scale, (phase * 3 + i * 0.43) % 1, alpha, sign * phase * 118, col)
	sprite(4, pos + up * 4, 12 * scale, 25 * scale, (phase * 5 + i * 0.34) % 1, 0.78 * alpha, sign * 9)
	star(id, pos, d, r, 6.6 * scale, sign * phase * 1.9, col, alpha)
	if phase < 0.93 then
		beam(id .. "u", orb, pos, up + r * sign, d - up, d, 12, 9, 2.1, 0.2, col, 0.88 * alpha, true)
	end
	for j = 1, if low then 1 else 3 do
		local a = sign * (j * 2.1 + phase * 10)
		local q = pos + (r * cos(a) + d * sin(a)) * 5 + up * (6 + fall * 22)
		beam(id .. "tail" .. j, pos, q, up + d, up - r * sign, d, 6, 5, 1.2, 0.08, col, alpha, true)
	end
end
function Sky.wind(cast, parts, orb, p, d, low, f, b)
	if not parts or not parts[1] then
		return
	end
	local before = os.clock()
	facet, beam = f, b
	local mode = modes[cast.move]
	local key = "se" .. cast.key
	local r = v(-d.Z, 0, d.X)
	p = math.max(cast.skyLoad or 0, p)
	cast.skyLoad = p
	local t = p * tau
	local alpha = ease(p / 0.19)
	local scale = (0.15 + 0.85 * ease(p / 0.44)) * (1 - 0.24 * ease((p - 0.82) / 0.18))
	local power = if mode == 1 then cyan elseif mode == 2 then rose else gold
	local time = (p * 3.4) % 1
	local rig = cast.model
	local pole = rig and rig:FindFirstChild("StaffPole")
	local base = if pole then pole.Position - pole.CFrame.UpVector * pole.Size.Y * 0.49 else orb - up * 16
	local shoulder = rig and rig:FindFirstChild("UpperTorso")
	local center = if shoulder then shoulder.Position else orb
	-- Rising currents stay on the welded staff and converge on the actual CastSocket.
	for i = 1, if low then 2 else 4 do
		local a = t * 1.6 + i * math.pi * 0.5
		local off = r * cos(a) + d * sin(a)
		local q = base:Lerp(orb, (p * 2.7 + i * 0.25) % 1)
		sprite(2, q + off * 2, 14 * scale, 11 * scale, (time + 0.18 * i) % 1, 0.88 * alpha, 75 + i * 8)
		beam(
			key .. "feed" .. i,
			base,
			orb,
			up + off * 2,
			up + off * 2,
			d,
			13 * scale,
			12 * scale,
			0.15,
			1.34,
			power,
			0.89 * alpha,
			true
		)
	end
	local size = if mode == 1 then 39 elseif mode == 2 then 25 else 28
	if mode == 3 then
		for i = -1, 1, 2 do
			local q = center + r * i * 10 + up * math.sin(p * 12 + i) * 5
			sprite(4, q, 17 * scale, 26 * scale, (time + 0.21 * i) % 1, 0.79 * alpha, i * 28)
			arc(
				key .. "moon" .. i,
				center,
				r,
				up,
				12 * scale,
				math.pi * i * 0.5 + t * 0.5,
				2.34,
				1.4,
				if i < 0 then gold else cyan,
				alpha
			)
		end
	end
	sprite(1, orb, size * scale, size * scale, time, alpha, -p * 89)
	sprite(3, orb, 19 * scale, 19 * scale, 0.12 + 0.14 * sin(t * 2.4), alpha, p * 136, power)
	if mode == 1 then
		-- Oblique plane of the chart, crossed by a contrary inner ecliptic.
		local x = (r + up * 0.37).Unit
		local y = (up - r * 0.37 + d * 0.43).Unit
		for i = 1, if low then 5 else 9 do
			local a = t * 0.84 + i * tau / (if low then 5 else 9)
			local u = x * cos(a) + y * sin(a)
			local radius = scale * (13.8 + sin(a * 3 + t) * 1.2)
			local pos = orb + u * radius
			arc(key .. "lat" .. i, orb, x, y, radius, a, 0.82, 0.76, cyan, alpha)
			arc(key .. "inner" .. i, orb, x, y, 9 * scale, -a, 0.59, 0.35, gold, alpha)
			facet(
				key .. "pr" .. i,
				cf(pos) * rot(0, math.atan2(-d.X, -d.Z), a),
				v(1.3, 3.8, 1.6) * scale,
				if i % 2 == 0 then blue else gold,
				alpha
			)
			sprite(2, pos, 18 * scale, 10 * scale, (time + i * 0.13) % 1, 0.9 * alpha, -math.deg(a))
			beam(key .. "map" .. i, pos - u * 2, orb, u:Cross(d), -u, d, 12, 6, 0.4, 0.13, white, 0.7 * alpha, true)
		end
	elseif mode == 2 then
		for i = 1, if low then 9 else 15 do
			local a = i * tau / (if low then 9 else 15)
			local h = sin(a * 2 + t) * 6
			local spin = if i % 2 == 0 then t else -t
			local u = d * cos(a + spin) + r * sin(a + spin)
			local pos = center + u * scale * (18 + 0.14 * h) + up * h
			sprite(2, pos, 25 * scale, 16 * scale, (time + 0.22 * i) % 1, alpha, h * 4)
			arc(
				key .. "coil" .. i,
				center + up * h,
				d,
				r,
				18 * scale,
				a + spin,
				1.6,
				1.8,
				if i % 2 == 0 then gold else cyan,
				alpha
			)
			if i % 3 == 0 then
				star(key .. "sign" .. i, pos, d, r, 3.3 * scale, a + spin, gold, alpha)
			end
		end
	else
		for i, fp in parts do
			if fp.due then
				if i == 2 then
					cast.secondSky = fp.origin
				end
				twin(key, i, orb, fp.origin, workspace:GetServerTimeNow() - fp.due, p, d, r, low)
			end
		end
	end
	elapsed += os.clock() - before
end
local function lane(fx, t, low, alpha)
	local k, d, r, o = fx.id, fx.d, fx.r, fx.c
	local dest = o + d * fx.l + up * 2
	local root = fx.socket
	local burst = 1 - ease(t / 0.76)
	local w = fx.w
	-- The entire locked lane lights at once. The prism only carries the wake.
	line(k .. "plate", o, dest - up * 2, w * 0.99, night, 0.67 * alpha, true)
	line(k .. "light", o + up * 0.045, dest - up * 1.955, w * 0.91, cyan, 0.48 * alpha, true)
	for i = -2, 2 do
		local delta = r * (i * w * 0.235)
		line(k .. "r" .. i, o + delta + up * 0.09, dest + delta - up * 1.91, 0.42, white, 0.92 * alpha, true)
	end
	line(k .. "umbra", root, dest, w * 0.49, night, 0.68 * alpha)
	line(k .. "jet", root, dest, w * 0.31, cyan, 0.82 * alpha)
	line(k .. "hot", root, dest, w * (0.066 + 0.067 * burst), white, alpha)
	local u = ease(t / 0.68)
	local cur = root:Lerp(dest, u)
	local trail = fx.lastFront or root
	fx.lastFront = cur
	line(k .. "wake", trail, cur, 3.6, white, 0.83 * alpha, false, 0.4)
	local center = cur:Lerp(o + d * fx.l * u + up * 7, ease(t / 0.24))
	for i = 1, if low then 6 else 10 do
		local s = (i - 0.5) / (if low then 6 else 10)
		local p = root:Lerp(dest, s)
		sprite(2, p, w * 1.16, w * 0.71, (3 * t + s) % 1, 0.95 * alpha, i % 2 * 30 - 15)
		local y = sin(s * math.pi)
		sprite(4, o + d * s * fx.l + up * (8 + 5 * y), w * 0.69, 22 + 11 * y, (s + 2 * t) % 1, 0.74 * alpha, -23)
		if s < u then
			arc(
				k .. "echo" .. i,
				o + d * s * fx.l + up * 4,
				r,
				up,
				w * 0.42,
				0,
				math.pi,
				0.81,
				cyan,
				alpha * (1 - u + s)
			)
		end
	end
	local frame = CFrame.fromMatrix(center, r, up, -d)
	for i = -2, 2 do
		facet(
			k .. "blade" .. i,
			frame * cf(i * w * 0.147, 0, 0) * rot(-0.48, 0, -0.26 * i),
			v(w * 0.13, w * (0.91 - 0.16 * math.abs(i)), 3.9),
			if i == 0 then white elseif i % 2 == 0 then blue else cyan,
			alpha
		)
	end
	sprite(3, cur, 34, 34, sat(t / 0.97), alpha, 35 * t)
	sprite(3, dest, 29, 32, sat(t / 0.97), alpha, -68 * t, cyan)
	sprite(1, root, 25, 25, (2 * t) % 1, alpha, 180 * t)
end
local function orbit(fx, t, low, alpha)
	local k, d, r, o = fx.id, fx.d, fx.r, fx.c
	local width = fx.outer - fx.inner
	local radius = fx.inner + width * 0.5
	local n = if low then 12 else 20
	local span = tau / n
	local samples = fx.previous or {}
	fx.previous = samples
	for i = 1, n do
		local a = span * i + 1.68 * t
		local u = d * cos(a) + r * sin(a)
		local pos = o + u * radius
		local id = k .. "sky" .. i .. "/"
		-- All ground strokes and trailing dots are concentric. No chords across the refuge.
		arc(id .. "ink", o, d, r, radius, a, span * 1.06, width * 0.93, night, 0.84 * alpha, true)
		arc(id .. "gold", o + up * 0.05, d, r, radius, a, span * 1.03, width * 0.62, rose, 0.75 * alpha, true)
		arc(id .. "rim", o + up * 0.09, d, r, fx.inner + 0.9, a, span, 0.54, gold, 0.96 * alpha, true)
		arc(id .. "outer", o + up * 0.09, d, r, fx.outer - 0.9, a, span, 0.6, cyan, 0.94 * alpha, true)
		if i % 4 ~= 0 then
			local h = 11 + 17 * (0.5 + 0.5 * sin(i * 13.1 - 5 * t)) + 7 * sin(math.min(t * 4, math.pi))
			local p = pos + up * h
			local size = math.min(width * 0.84, 14)
			local tint = if i % 3 == 0 then gold else cyan
			local fade = sat((pos - workspace.CurrentCamera.CFrame.Position).Magnitude / 24 - 0.28)
			local frame = CFrame.fromMatrix(pos, u:Cross(up), up, u)
			facet(id .. "tower", frame * cf(0, h * 0.52, 0), v(size * 0.44, h, size * 0.27), blue, 0.72 * alpha * fade)
			sprite(4, pos + up * h * 0.56, size, h * 1.33, (i * 0.17 + t * 2) % 1, alpha * fade, 0)
			sprite(3, p, size, size, sat(t / 1.25), alpha, t * 61, tint)
			star(id .. "pin", p, u, u:Cross(up), math.min(3.8, width * 0.28), t, tint, alpha)
			local previous = samples[i] or p
			samples[i] = p
			if (previous - p).Magnitude < width * 0.9 then
				line(id .. "trail", previous, p, 0.6, white, 0.82 * alpha)
			end
			arc(id .. "wake", o + up * h, d, r, radius, a - 0.37, 0.37, 1.05, tint, 0.86 * alpha)
			if i % 4 ~= 3 then
				local nextHeight = 11
					+ 17 * (0.5 + 0.5 * sin((i + 1) * 13.1 - 5 * t))
					+ 7 * sin(math.min(t * 4, math.pi))
				local q = o + (d * cos(a + span) + r * sin(a + span)) * radius + up * nextHeight
				line(id .. "join", p, q, 0.47, white, 0.85 * alpha)
			end
		end
	end
end
local function marker(fx, t, low, alpha)
	local k, o, d, r, R = fx.id, fx.c, fx.d, fx.r, fx.outer
	local first = fx.index == 1
	local tint = if first then gold else cyan
	local pending = first and not fx.cast.released[0.3] and t < 0.31
	if pending and fx.cast.secondSky then
		twin(k, 2, fx.socket, fx.cast.secondSky, t - 0.3, 1, d, r, low)
	end
	local h = if first then 43 else 51
	local a = sat(t / 0.97)
	local front = o + up * (4 + ease(t / 0.64) * h * 0.66)
	local prior = fx.lastFront or o + up * 3
	fx.lastFront = front
	local thin = if pending then 0.66 else 1
	for i = 1, 12 do
		local b = tau * i / 12
		arc(k .. "rim" .. i, o, d, r, R - 0.42, b, tau / 12, 0.66, tint, alpha, true)
		local u = d * cos(b) + r * sin(b)
		-- Keep the other tell visible in the overlap. Fill only accepted spokes.
		local extent = R - 0.57
		if pending and fx.cast.secondSky then
			local offset = fx.cast.secondSky - o
			local along = offset:Dot(u)
			local h2 = offset:Dot(offset) - along * along
			local avoid = R + 1.8
			if along > 0 and h2 < avoid * avoid then
				extent = math.clamp(along - math.sqrt(avoid * avoid - h2), 0, extent)
			end
		end
		line(k .. "tile" .. i, o, o + u * extent, 0.15, tint, 0.37 * alpha, true, extent * 0.522)
		line(
			k .. "floor" .. i,
			o + up * 0.04,
			o + up * 0.04 + u * extent,
			0.24,
			white,
			0.74 * alpha,
			true,
			math.min(2.9, extent * 0.35)
		)
		if i % 2 == 0 then
			local q = o + (d * cos(b + t * 2) + r * sin(b + t * 2)) * R * 0.53 * thin
			local z = q + up * (8 + 11 * ease(t / 0.38))
			facet(k .. "split" .. i, cf(z), v(2.8, 14, 2.8), tint, 0.68 * alpha)
			beam(k .. "wind" .. i, q, z + up * 13, u + up, up - u, d, 9, 11, 1.5, 0.15, tint, alpha, true)
		end
	end
	line(k .. "dark", o, o + up * h, R * 0.83 * thin, night, 0.69 * alpha)
	line(k .. "peak", o, o + up * h, R * 0.22 * thin, white, 0.98 * alpha)
	line(k .. "wake", prior, front, 2.2, tint, alpha)
	for j = -1, 1 do
		sprite(
			4,
			o + up * (h * 0.5) + r * (j * 4 * thin),
			R * 1.8 * thin,
			h * 1.28,
			(j * 0.33 + t * 1.6) % 1,
			alpha,
			j * 13,
			tint
		)
	end
	star(k .. "crown", front, d, r, 9 * thin, t * 2, tint, alpha)
	sprite(3, o + up * 7, R * 2.12 * thin, R * 2.12 * thin, a, alpha, -t * 42, tint)
	sprite(3, front, R * 2.5 * thin, R * 2.5 * thin, a, alpha, t * 73)
end
function Sky.release(fx, t, low, f, b)
	local before = os.clock()
	facet, beam = f, b
	local alpha = 1 - ease((t / fx.duration - 0.28) / 0.68)
	if fx.kind == "lane" then
		lane(fx, t, low, alpha)
	elseif fx.kind == "ring" then
		orbit(fx, t, low, alpha)
	else
		marker(fx, t, low, alpha)
	end
	elapsed += os.clock() - before
end
return Sky
