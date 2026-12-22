-- Rime Astronomer only. New sheets stay local, with published Niagara art as the memory fallback.
local Rime = {}
local modes =
	{ ["RimeAstronomer.LensPulse"] = 1, ["RimeAstronomer.OrbitLane"] = 2, ["RimeAstronomer.OrbitCollapse"] = 3 }
local function own(key)
	return modes[key]
end
Rime.owns = own
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local up, tau = Vector3.yAxis, math.pi * 2
local hex = Color3.fromHex
local ink, blue, ice, sea, light = hex("071943"), hex("1756D1"), hex("58CEFF"), hex("50FFBF"), hex("E3FCFF")
local plum = hex("482290")
local Settings = require(script.Parent.Parent.feedback.Settings)
local service = game:GetService("AssetService")
local player = game.Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "RimeOptics"
folder.Parent = workspace
local function sat(x)
	return math.clamp(x, 0, 1)
end
local function smooth(t)
	t = sat(t)
	return t * t * (3 - 2 * t)
end
local images, templates, pool, pivots = {}, {}, {}, {}
local used = 0
local published = require(script.Parent:WaitForChild("EnemyCastFxSheets"))
local fallback = {
	published.whitePulse.crest,
	published.orbitStrike.crest,
	published.orbitCollapse.crest,
	published.frostLine.impact,
}

-- A bevelled aperture and a single swept ice sabre. Ring lies in local XY.
local function form(blade)
	local mesh = assert(service:CreateEditableMesh())
	local prev
	for i = 0, 48 do
		local a = i / 48 * tau
		local s = i / 24 - 1
		local side = math.sin(a)
		local row = {}
		for k, pair in { { 1, 0 }, { 0.915, -0.5 }, { 0.85, 0 }, { 0.915, 0.5 } } do
			local r, z = pair[1], pair[2]
			local point
			if blade then
				local breadth = 0.018 + (1 - s * s) * (0.84 + 0.13 * math.cos(s * 11))
				point = v(z * breadth, s * 2, (r - 0.92) * breadth * 7 + s * s * 0.95)
			else
				local flute = if k == 1 then 0.035 * math.cos(12 * a) else 0
				point = v((r + flute) * math.cos(a), (r + flute) * side, z)
			end
			row[k] = mesh:AddVertex(point)
		end
		if prev then
			for j = 1, 4 do
				local k = j % 4 + 1
				mesh:AddTriangle(prev[j], row[j], row[k])
				mesh:AddTriangle(prev[j], row[k], prev[k])
			end
		end
		prev = row
	end
	local fixed = service:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	mesh:Destroy()
	local part =
		service:CreateMeshPartAsync(Content.fromObject(fixed), { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.Name = if blade then "Perihelion" else "Aperture"
	part.Anchored = true
	part.CanQuery = false
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
	pcall(function()
		part.DoubleSided = true
	end)
	return part
end
-- Retain only compact fixed topology, before the tower loads its facade kits.
task.spawn(function()
	for _, key in { "Aperture", "Blade" } do
		local ok, part = pcall(form, key == "Blade")
		if ok then
			templates[key] = part
		end
		folder:SetAttribute(key, if ok then true else tostring(part))
	end
end)
local loading = false
local function visit()
	if loading or player:GetAttribute("TowerFloor") ~= 8 then
		return
	end
	loading = true
	task.spawn(function()
		local enc = game:GetService("EncodingService")
		for n, name in { "Focus", "Veil", "Luna", "Hoar" } do
			local ok, err = pcall(function()
				local data = require(script.Parent:WaitForChild("Rime" .. name))
				local pixels =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
				local raw = buffer.create(384 * 384 * 4)
				for i = 0, 384 * 384 - 1 do
					buffer.writeu32(raw, i * 4, buffer.readu32(pixels, 4 * buffer.readu8(pixels, 1024 + i)))
				end
				local img = assert(service:CreateEditableImage({ Size = Vector2.new(384, 384) }))
				img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
				images[n] = img
			end)
			folder:SetAttribute("Sheet" .. n, if ok then true else tostring(err))
			task.wait()
		end
	end)
end
player:GetAttributeChangedSignal("TowerFloor"):Connect(visit)
visit()
local function get(kind)
	local list = pool[kind]
	if not list then
		list = { n = 0 }
		pool[kind] = list
	end
	list.n += 1
	local item = list[list.n]
	if not item then
		if templates[kind] then
			item = templates[kind]:Clone()
		else
			item = Instance.new("BillboardGui")
			item.Name = "Niagara" .. kind
			item.LightInfluence = 0
			item.AlwaysOnTop = false
			local label = Instance.new("ImageLabel")
			label.Name = "Sheet"
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			if images[kind] then
				label.ImageContent = Content.fromObject(images[kind])
				label.ImageRectSize = Vector2.new(96, 96)
			else
				label.Image = fallback[kind]
				label.ImageRectSize = Vector2.new(256, 256)
			end
			label.Parent = item
			local pivot = Instance.new("Attachment")
			pivot.Name = "DialPivot"
			pivot.Parent = workspace.Terrain
			pivots[item] = pivot
			item.Adornee = pivot
		end
		list[list.n] = item
	end
	if images[kind] and item.Sheet.ImageRectSize.X ~= 96 then
		item.Sheet.ImageContent = Content.fromObject(images[kind])
		item.Sheet.ImageRectSize = Vector2.new(96, 96)
	end
	item.Parent = folder
	used += 1
	return item
end

-- Keep a short reach legible even when the boss straddles its footprint.

local lamps = {}
local function wash(key, pos, col, range, brightness)
	if brightness < 0.025 or Settings.ReduceFlashes() or Settings.Reduced() then
		return
	end
	local a = lamps[key]
	if not a then
		a = Instance.new("Attachment")
		a.Name = "LocalAfterglow"
		local source = Instance.new("PointLight")
		source.Shadows = false
		source.Parent = a
		a.Parent = workspace.Terrain
		lamps[key] = a
	end
	a.WorldPosition = pos
	a.PointLight.Enabled = true
	a.PointLight.Color = col
	a.PointLight.Range = range
	a.PointLight.Brightness = brightness
end

local active = false
function Rime.begin()
	if not active then
		return
	end
	used = 0
	for _, a in lamps do
		a.PointLight.Enabled = false
	end
	for _, list in pool do
		list.n = 0
	end
end
function Rime.finish()
	if not active then
		return
	end
	for k, a in lamps do
		if not a.PointLight.Enabled then
			a:Destroy()
			lamps[k] = nil
		end
	end
	for _, list in pool do
		for i = list.n + 1, list.prev or 0 do
			local o = list[i]
			o.Parent = nil
			if pivots[o] then
				o.Adornee = nil
				pivots[o].Parent = nil
			end
		end
		list.prev = list.n
	end
	if used == 0 then
		active = false
	end
	folder:SetAttribute("Active", used)
end
local white = Color3.new(1, 1, 1)
local function sprite(kind, pos, width, height, u, opacity, angle, tint)
	local index = kind
	if opacity <= 0.012 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local depth = (pos - cam.CFrame.Position):Dot(cam.CFrame.LookVector)
	local nearFade = sat((depth / width - 0.26) * 2.6)
	if nearFade < 0.03 then
		return
	end
	local board = get(index)
	local pivot = pivots[board]
	pivot.Parent = workspace.Terrain
	pivot.WorldPosition = pos
	board.Adornee = pivot
	board.Size = UDim2.fromScale(width, height)
	local cell = math.clamp(math.floor(u * 16), 0, 15)
	local sheet = board.Sheet
	local tile = sheet.ImageRectSize.X
	sheet.ImageRectOffset = Vector2.new(cell % 4 * tile, math.floor(cell / 4) * tile)
	sheet.Rotation = angle or 0
	sheet.ImageColor3 = tint or white
	sheet.ImageTransparency = 1 - sat(opacity * nearFade * (if Settings.ReduceFlashes() then 0.66 else 1))
end

local function glass(key, frame, size, c, a, lit)
	if not templates[key] or a <= 0.015 then
		return
	end
	local obj = get(key)
	obj.Size = size
	obj.CFrame = frame
	obj.Color = c
	obj.Transparency = 1 - sat(a)
	obj.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
end
local function stroke(draw, k, a, b, size, col, alpha, flat)
	local d = b - a
	if d.Magnitude > 0.02 then
		draw(k, a, b, d, d, up, 0, 0, size, size, col, alpha, not flat)
	end
end
local function arc(draw, k, frame, r, a, span, width, col, alpha, flat)
	local function pt(b)
		local t = frame * rot(0, 0, b)
		return t.Position + t.RightVector * r, t.UpVector
	end
	local p, x = pt(a)
	local q, y = pt(a + span)
	local c = 4 * r / 3 * math.tan(span / 4)
	draw(k, p, q, x, y, frame.LookVector, c, c, if flat then width else 0.035, width, col, alpha, not flat)
end
local function band(draw, k, frame, r, w, col, a)
	for i = 1, 4 do
		arc(draw, k .. i, frame, r, i * tau / 4, tau / 4, w, col, a, true)
	end
end
local function ring(draw, k, f, r, a, t, col)
	glass("Aperture", f, v(r * 2, r * 2, r * 0.18), ink, a * 0.95)
	glass("Aperture", f, v(r * 1.77, r * 1.77, r * 0.21), col, a * 0.85, true)
	for i = 1, 3 do
		arc(draw, k .. i, f, r * 1.02, t + tau * i / 3, 1.79, 0.041 * r + 0.16, light, a)
	end
end
local function shard(facet, k, pos, axis, len, w, col, a)
	local dir = axis.Unit
	local x = if math.abs(dir.Y) < 0.98 then dir:Cross(up).Unit else Vector3.xAxis
	facet(k, CFrame.fromMatrix(pos, x, dir), v(w, len, w * 0.73), col, a)
end

-- Every emitter below is tied to the visible actor until an accepted Impact.
function Rime.wind(cast, socket, p, aim, low, facet, draw)
	active = true
	local n = own(cast.move)
	local key = "sky" .. cast.key
	local model = cast.model
	local function at(name)
		local part = model and model:FindFirstChild(name)
		return if part then part.Position else socket
	end
	local left = at("LeftHand")
	local collar = at("Head"):Lerp(at("UpperTorso"), 0.46)
	local f = CFrame.lookAlong(socket, aim)
	local x = f.RightVector
	p = math.max(cast.rimePhase or 0, p)
	cast.rimePhase = p
	local t = p * (1.02 + 0.91 * p)
	local grow = smooth(p / 0.39)
	local a = sat(p * 6)
	local blast = smooth((p - 0.891) / 0.109)
	local center, plane, radius, col
	if n == 1 then
		center = socket
		plane = f
		radius = (4.5 + 8.3 * grow) * (1 - 0.44 * blast)
		col = ice
		-- Three focus planes pull toward the eye and contract on the jab.
		for i = 0, 2 do
			local q = i * 0.5
			local origin = collar:Lerp(center, q) + aim * (q - 0.5) * 3.7
			local size = radius * (1.12 - q * 0.65)
			local sign = if i == 1 then -1 else 1
			local axis = CFrame.lookAlong(origin, aim) * rot(0, 0, sign * t * 2)
			ring(
				draw,
				key .. "lens" .. i,
				axis,
				size,
				a * (0.53 + 0.21 * i),
				sign * t * 3,
				if i == 1 then blue else ice
			)
			sprite(1, origin, size * 2.78, size * 2.78, (t + q * 0.32) % 1, a * (0.52 + q * 0.41), sign * t * 121)
		end
		sprite(4, center, 9, 9, 0.02 + p * 0.24, a * 0.95)
		stroke(draw, key .. "pin", collar, center, 1.2, light, a * 0.76)
	elseif n == 2 then
		center = socket:Lerp(left, 0.5) + aim * 0.65
		local tilt = 0.27 + 0.24 * grow + 1.11 * smooth((p - 0.59) / 0.35)
		plane = CFrame.lookAlong(center, aim) * rot(0, 0, tilt) * rot(1.23, 0, 0)
		radius = 4.9 + 9.65 * grow
		col = sea
		ring(draw, key .. "orbit", plane * rot(0, 0, -t * 2), radius, a, t * 6, sea)
		ring(draw, key .. "node", plane, radius * 0.71, a * 0.86, -t * 6, plum)
		sprite(1, center, radius * 2.9, radius * 0.98, t % 1, a * 0.96, -math.deg(tilt), sea)
		local back = CFrame.lookAlong(collar - aim * 3, aim) * rot(1.14, 0, -0.33) * rot(0, 0.53, 0)
		for i = 1, 3 do
			arc(draw, key .. "back" .. i, back, radius * 0.91, i * tau / 3 - t * 5, 1.91, 0.78, ice, a * 0.88)
		end
		for i = 1, (if low then 6 else 11) do
			local r = (back * rot(0, 0, tau * i / 11 - t * 5)).RightVector
			local q = collar - aim * 3 + r * radius * 0.91
			shard(facet, key .. "star" .. i, q, r, 1.55, 0.83, sea, a)
			sprite(4, q, 4.4, 4.4, 0.09, a * 0.86)
		end
		for i = -2, 2 do
			local q = center + plane.RightVector * i * radius * 0.33
			sprite(2, q, 9, 12, (p * 1.5 + i * 0.13) % 0.72, a * 0.76, -math.deg(tilt) + 8, sea)
		end
	else
		-- The moon rises from the open hands. Carry its last position into the slam.
		-- Bias the high arc toward the leading palm so the hood never eclipses the orb.
		local lift = grow * (1 - blast)
		center = socket:Lerp(left, 0.5 - 0.37 * lift)
			+ up * (1.42 + grow * 2.83)
			+ aim * (5.7 * lift)
			+ x * (2.95 * lift)
		plane = CFrame.lookAlong(center, aim) * rot(1.29, 0, 0.32)
		radius = 5 + 10 * grow
		col = ice
		sprite(3, center, radius * 1.78, radius * 1.78, t % 1, a, -34 * t)
		for i = 0, (if low then 5 else 7) do
			local q = i / 8
			local angle = q * tau + t * 4
			local outer = collar + (x * math.cos(angle) + aim * math.sin(angle)) * (radius * 0.86)
			local inner = center + (x * math.cos(angle + 1.2) + aim * math.sin(angle + 1.2)) * radius * 0.57
			draw(
				key .. "gather" .. i,
				outer - up * 10,
				inner,
				up + x,
				up - x,
				up,
				14,
				8,
				0.11,
				1.14,
				ice,
				a * 0.8,
				true
			)
			sprite(2, outer - up * 3, 8, 18, (p + q) % 0.72, 0.63 * a, 18)
		end
		for i = 0, 2 do
			local f1 = plane * rot(i * 0.26 - 0.33, 0, t + i)
			for j = 1, 3 do
				arc(
					draw,
					key .. "swirl" .. i .. j,
					f1,
					radius * (0.8 + 0.13 * i),
					tau * j / 3 + 5 * t,
					2,
					0.8,
					if i == 1 then white else ice,
					a
				)
			end
		end
		for _, hand in { socket, left } do
			sprite(1, hand, 10, 10, t % 1, a * 0.81, 90 * t)
		end
	end
	cast.rimeCenter = center
	wash(key, center, col, 24, 1.75 * a)
	local count = if low then 9 else 15
	for i = 1, count do
		local phase = (i * 0.617 + t * 0.9) % 1
		local radial = (plane * rot(0, 0, i * 2.4 + t * 4)).RightVector
		local reach = if n == 1 then radius * (1.4 - phase) else radius * (0.85 + 0.26 * phase)
		local pos = center + radial * reach
		if n == 1 then
			pos += (collar - center) * (1 - phase)
		elseif n == 3 then
			pos += up * (phase - 0.68) * radius
		end
		local dir = plane.LookVector:Cross(radial)
		local opacity = a * math.sin(math.pi * phase)
		shard(
			facet,
			key .. "tick" .. i,
			pos,
			if n == 3 then up + dir else dir,
			1 + phase * 3,
			0.32 + phase * 0.51,
			col,
			opacity
		)
		sprite(
			if n == 2 then 2 else 4,
			pos,
			6 + phase * 4,
			if n == 2 then 13 else 7,
			phase * 0.68,
			opacity * 0.86,
			t * 142 + i * 32
		)
		stroke(draw, key .. "ray" .. i, pos, pos - dir * 4, 0.17, light, opacity)
	end
end
-- The contact print spans the accepted shape immediately, including on a miss.
-- Travel is a visual afterimage. The head and wall are independent of the moving caster.
function Rime.release(fx, t, low, facet, trail, draw)
	active = true
	local n = own(fx.cast.move)
	local k = fx.id .. "rime"
	local u = sat(t / fx.duration)
	local fade = 1 - smooth((u - 0.44) / 0.51)
	local hot = 1 - smooth(t / 0.58)
	local c = fx.c + up * 0.09
	local start = fx.cast.rimeCenter or fx.socket
	local d, x = fx.d, fx.r
	local base = CFrame.lookAlong(c, d)
	local col = if n == 2 then sea else ice
	fx.crestTime = fx.duration * 0.77
	sprite(4, start, 23, 23, sat(t / 0.59), hot)
	wash(k, c + up * 6, col, 32, 2.6 * fade)
	if n ~= 3 then
		local l, w = fx.l, fx.w
		local far = c + d * l
		local p = 1 - (1 - sat(t / (if n == 1 then 0.67 else 0.88))) ^ 2
		local width = math.max(0.5, w - 0.6)
		stroke(draw, k .. "print", c, far, width, blue, 0.46 * fade, true)
		stroke(draw, k .. "vein", c + up * 0.09, far + up * 0.09, width * 0.18, light, 0.86 * fade, true)
		for _, sign in { -1, 1 } do
			local offset = x * (width * 0.49) * sign
			stroke(draw, k .. "edge" .. sign, c + offset, far + offset, 0.28, col, fade, true)
		end
		local goal = far + up * 4
		local pos = start:Lerp(goal, p) + up * (math.sin(p * math.pi) * 2.5)
		trail(fx, t, pos, w * 0.73, col)
		local head = CFrame.lookAlong(pos, d)
		local last = fx.rimeLast or start
		fx.rimeLast = pos
		if n == 1 then
			local size = width * (0.65 + 0.29 * p)
			ring(draw, k .. "front", head * rot(0, 0, t * 7), size * 0.49, fade, t * 7, blue)
			sprite(1, pos, size * 1.51, size * 1.51, (t * 1.63) % 1, fade, t * 104)
			sprite(4, pos + d * 0.72, size * 1.13, size, math.min(0.54, t * 0.99), fade * 0.76)
			glass("Aperture", head, v(size * 0.93, size * 0.93, 3.2), ink, 0.95 * fade)
			glass("Aperture", head, v(size * 0.82, size * 0.82, 3.7), white, 0.97 * fade, true)
			stroke(draw, k .. "body", start, goal, 6.7, blue, 0.59 * hot)
			stroke(draw, k .. "beam", start, goal, 3.05, white, 0.88 * hot)
			for i = 1, (if low then 5 else 9) do
				local s = (head * rot(0, 0, tau * i / 9 + t * 2)).RightVector
				local b = last + s * size * 0.36
				local a = start:Lerp(last, 0.58) + s * size * 0.15
				draw(k .. "curl" .. i, a, b, d + s, d - s, up, 6, 5, 0.08, 1.3, ice, fade * 0.81, true)
				sprite(4, b, 11, 12, sat(0.18 + u * 0.7), fade * 0.43, t * 84 + i * 72)
			end
			for i = 1, 7 do
				local q = i / 8
				local at = start:Lerp(goal, q)
				local ash = sat((t - q * 0.28 + 0.14) / 0.8)
				sprite(4, at, 14, 14, ash, fade * 0.47)
				shard(facet, k .. "lance" .. i, at + x * math.sin(6 * i + t * 5) * 2, d, 11, 0.91, ice, fade * 0.85)
			end
		else
			-- A single edge cuts between the two independently rising curtains.
			local blade = head * rot(0, 0, 0.47 - 0.94 * p)
			local length = math.min(30, width * 1.24)
			glass("Blade", blade, v(4, length, 9), plum, fade)
			glass("Blade", blade * cf(0, 0, -1), v(2.3, length * 1.04, 8), sea, fade, true)
			glass("Blade", blade * cf(0, 0, -2), v(0.92, length * 0.98, 7), white, fade, true)
			if not templates.Blade then
				shard(facet, k .. "edge", pos, blade.UpVector, length, 3, light, fade)
			end
			stroke(draw, k .. "cut", start, goal, 1.73, light, fade)
			sprite(1, pos, 10, 32, u, fade, -t * 32, sea)
			local count = if low then 5 else 8
			for i = 1, count do
				local frac = (i - 0.5) / count
				local age = sat((t - frac * 0.36 + 0.14) / 1.12)
				local height = (10 + 19 * math.sin(math.pi * age)) * (0.93 + 0.14 * math.cos(13 * frac))
				for _, sign in { -1, 1 } do
					local tag = k .. "aurora" .. i .. "/" .. sign
					local out = x * sign
					local foot = c + d * l * frac + out * w * 0.24
					local top = foot + up * height + out * w * (0.10 + 0.15 * age)
					local mid = foot:Lerp(top, 0.5)
					local tint = if sign == 1 then sea else ice
					sprite(2, mid, 12, height * 1.37, age, fade * 0.78, sign * 17, tint)
					shard(
						facet,
						tag,
						mid,
						top - foot,
						height * 0.89,
						1.54,
						if i % 2 == 0 then plum else blue,
						fade * 0.66
					)
					draw(
						tag .. "lip",
						foot,
						top,
						up + out * 0.15,
						up + out * 0.72,
						up,
						5,
						6,
						0.98,
						0.05,
						tint,
						fade * 0.84,
						true
					)
				end
			end
		end
		sprite(4, goal, w * 1.25, w * 1.25, sat(u + 0.04), fade * 0.88)
	else
		local r = fx.outer
		local ground = base * rot(math.pi / 2, 0, 0)
		band(draw, k .. "rim", ground, r - 0.48, 0.84, ice, fade)
		for i = 1, 5 do
			local step = (r - 0.9) / 5
			band(draw, k .. "inside" .. i, ground, (i - 0.5) * step, step, if i == 5 then ice else blue, 0.44 * fade)
		end
		local p = 1 - (1 - sat(t / 0.64)) ^ 3
		local center = c + up * (1 + (1 - p) * 4)
		local pos = start:Lerp(center, sat(t / 0.19))
		trail(fx, t, pos, 12, ice)
		sprite(3, pos, 18 * (1 - 0.6 * p), 18 * (1 - 0.6 * p), p, hot)
		sprite(4, center, r * 1.74, r * 1.74, sat(u * 1.25), fade)
		local count = if low then 10 else 16
		local height = 3 + 21 * math.sin(math.pi * sat(t / 1.22))
		for i = 1, count do
			local angle = tau * i / count
			local radial = (base * rot(0, angle, 0)).LookVector
			local begin = start + radial * 12
			local tip = begin:Lerp(center, sat(t / 0.25))
			local tag = k .. "crush" .. i
			draw(tag, begin, center, -up + radial, -radial - up, up, 9, 7, 0.05, 0.84, ice, hot, true)
			shard(facet, tag .. "tip", tip, center - begin, 7, 0.94, light, hot)
			local foot = c + radial * (r - 0.77)
			local ridge = height * (0.79 + 0.17 * math.sin(i * 5))
			local top = foot + up * ridge - radial * (1 - p) * 6
			local mid = foot:Lerp(top, 0.5)
			local tint = if i % 2 == 0 then blue else ice
			shard(facet, tag .. "wall", mid, top - foot, ridge, 3.73, tint, fade * 0.89)
			sprite(2, mid, 12, ridge * 1.52, sat(u + 0.09 * math.cos(i)), fade * 0.87, math.sin(i) * 12, ice)
			sprite(4, foot + up * 3, 13, 13, sat(0.13 + u), fade * 0.81)
			local dust = top + radial * math.sin(i + t * 4) * 0.48 + up * math.sin(i * 7) * 2
			stroke(draw, tag .. "spark", dust, dust + up * 2, 0.19, white, fade * 0.86)
			sprite(1, dust, 5, 5, u, fade * 0.54)
		end
		ring(draw, k .. "wall", ground + up * (height * 0.63), r - 0.9, fade, t * 3, ice)
		band(draw, k .. "shock", ground + up * 0.12, (r - 0.76) * (0.08 + 0.92 * p), 1.05, white, fade)
	end
end
return Rime
