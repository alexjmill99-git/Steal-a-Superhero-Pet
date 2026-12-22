-- Bulwark Span. The caller owns sound, cast lifetime and the accepted footprint.
-- All charge geometry is sampled from the posed body. Only Impact creates a moving head.
local Span = {}
local modes = {
	["ButtressColossus.ButtressDrive"] = 1,
	["ButtressColossus.Counterweight"] = 2,
	["ButtressColossus.TwinPress"] = 3,
}
function Span.owns(key)
	return modes[key]
end
local v, cf, rot, up = Vector3.new, CFrame.new, CFrame.Angles, Vector3.yAxis
local tau = 2 * math.pi
local function sat(t)
	return math.clamp(t, 0, 1)
end
local function ease(t)
	t = sat(t)
	return t * t * (3 - 2 * t)
end
local hex = Color3.fromHex
local amber, ice, hot, iron, patina = hex("FF9524"), hex("38E2FF"), hex("FFF7C6"), hex("39274F"), hex("285F88")
local Settings = require(script.Parent.Parent.feedback.Settings)
local service = game:GetService("AssetService")
local player = game.Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "SpanQuarry"
folder.Parent = workspace
local late = require(script.Parent:WaitForChild("EnemyCastLateSheets"))
local fallback =
	{ late.twinPress.impact1, late.buttressDrive.impact1, late.counterweight.impact1, late.twinPress.impact2 }
local images, template = {}, nil
local loading = false
local function warm()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local slots = {}
		for i = 1, 8 do
			slots[i] = service:CreateEditableImage({ Size = Vector2.new(384, 384) })
		end
		local enc = game:GetService("EncodingService")
		for n, key in { "SpanGyre", "SpanBastion", "SpanShale", "SpanRift" } do
			local ok, err = pcall(function()
				local data = require(script.Parent:WaitForChild(key))
				local px =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
				local size = 384
				local raw = buffer.create(size * size * 4)
				for variant = 0, 1 do
					if variant == 1 then
						for i = 0, 255 do
							local k = i * 4
							local r, g, b = buffer.readu8(px, k), buffer.readu8(px, k + 1), buffer.readu8(px, k + 2)
							buffer.writeu8(px, k, math.floor(0.8 * b + 0.2 * g))
							buffer.writeu8(px, k + 1, math.floor(0.53 * g + 0.47 * r))
							buffer.writeu8(px, k + 2, r)
						end
					end
					for i = 0, size * size - 1 do
						buffer.writeu32(raw, 4 * i, buffer.readu32(px, buffer.readu8(px, 1024 + i) * 4))
					end
					local img = assert(slots[n + variant * 4], "Atlas budget")
					img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
					images[n + variant * 4] = img
					task.wait()
				end
			end)
			folder:SetAttribute(key, if ok then true else tostring(err))
		end
	end)
end
-- Reserve the small atlas budget alongside the other guardian resources.
warm()
-- Reserve a tiny ridged kite shield before the room spends the mesh budget.
local outline = {
	{ -0.5, 0.29 },
	{ -0.34, 0.47 },
	{ 0, 0.5 },
	{ 0.34, 0.47 },
	{ 0.5, 0.29 },
	{ 0.46, -0.27 },
	{ 0, -0.5 },
	{
		-0.46,
		-0.27,
	},
}
task.spawn(function()
	local ok, err = pcall(function()
		local m = assert(service:CreateEditableMesh())
		local edge, bevel, back = {}, {}, {}
		for i, p in outline do
			edge[i] = m:AddVertex(v(p[1], p[2], -0.10))
			bevel[i] = m:AddVertex(v(p[1] * 0.82, p[2] * 0.86, -0.32))
			back[i] = m:AddVertex(v(p[1] * 0.91, p[2] * 0.92, 0.5))
		end
		local front = m:AddVertex(v(0, 0.05, -0.5))
		local tail = m:AddVertex(v(0, 0, 0.5))
		for i = 1, 8 do
			local j = i % 8 + 1
			m:AddTriangle(front, bevel[i], bevel[j])
			m:AddTriangle(bevel[i], edge[i], edge[j])
			m:AddTriangle(bevel[i], edge[j], bevel[j])
			m:AddTriangle(edge[i], back[i], back[j])
			m:AddTriangle(edge[i], back[j], edge[j])
			m:AddTriangle(tail, back[j], back[i])
		end
		-- Only transforms change after construction. Release the growable mesh
		-- so the pack rig can still allocate both hands with the tower loaded.
		local fixed = service:CreateEditableMeshAsync(Content.fromObject(m), { FixedSize = true })
		m:Destroy()
		assert(fixed, "No mesh budget")
		local x = service:CreateMeshPartAsync(Content.fromObject(fixed))
		x.Anchored = true
		x.CastShadow = false
		x.CanCollide = false
		x.CanTouch = false
		x.CanQuery = false
		x.Name = "Keystone"
		template = x
	end)
	folder:SetAttribute("Shield", if ok then true else tostring(err))
end)
local pools = {}
local count = 0
local flash = 1
function Span.begin()
	count = 0
	for _, l in pools do
		l.n = 0
	end
	flash = if Settings.ReduceFlashes() then 0.64 else 1
end
function Span.finish()
	for _, l in pools do
		for i = l.n + 1, l.prev do
			l[i].Parent = nil
		end
		l.prev = l.n
	end
	if folder:GetAttribute("Active") ~= count then
		folder:SetAttribute("Active", count)
	end
end
local function get(index)
	local list = pools[index]
	if not list then
		list = { n = 0, prev = 0 }
		pools[index] = list
	end
	list.n += 1
	count += 1
	local part = list[list.n]
	if not part then
		if index == 0 then
			part = template:Clone()
		else
			-- Oriented, transparent carriers keep the two lane effects in separate volumes even side-on.
			part = Instance.new("Part")
			part.Name = "Niagara" .. index
			part.Transparency = 1
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
			local panel = Instance.new("SurfaceGui")
			panel.Name = "Veil"
			panel.Face = Enum.NormalId.Front
			panel.LightInfluence = 0
			panel.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			panel.CanvasSize = Vector2.new(192, 192)
			panel.Brightness = 1.65
			panel.Parent = part
			local image = Instance.new("ImageLabel")
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Name = "Sheet"
			image.Parent = panel
		end
		list[list.n] = part
	end
	if not part.Parent then
		part.Parent = folder
	end
	return part
end
local function sheet(index, frame, w, h, phase, opacity)
	if opacity < 0.016 or w < 0.1 or h < 0.1 then
		return
	end
	local cam = workspace.CurrentCamera
	local delta = cam.CFrame.Position - frame.Position
	if delta:Dot(frame.LookVector) < 0 then
		frame *= rot(0, math.pi, 0)
	end
	local fade = sat((delta.Magnitude - 2) / math.max(4, w * 0.65))
	local part = get(index)
	part.Size = v(w, h, 0.025)
	part.CFrame = frame
	local image = part.Veil.Sheet
	local atlas = images[index]
	local size = if atlas then 96 else 256
	if image.ImageRectSize.X ~= size then
		if atlas then
			image.ImageContent = Content.fromObject(atlas)
		else
			image.Image = fallback[1 + (index - 1) % 4]
		end
		image.ImageRectSize = Vector2.new(size, size)
	end
	local n = math.floor(sat(phase) * 15.999)
	image.ImageRectOffset = Vector2.new(n % 4 * size, math.floor(n / 4) * size)
	image.ImageTransparency = 1 - sat(opacity * flash * fade)
end
local function rock(frame, w, h, z, col, op, neon, key, facet)
	if op <= 0.015 then
		return
	end
	if not template then
		facet(key, frame, v(w, h, z), col, op)
		return
	end
	local item = get(0)
	item.CFrame = frame
	item.Size = v(w, h, z)
	item.Color = col
	item.Material = if neon then Enum.Material.Neon else Enum.Material.Slate
	item.Transparency = 1 - sat(op * (if neon then flash else 1))
end
local function rim(key, face, w, h, col, alpha, strip, weight)
	for i, a in outline do
		local b = outline[i % 8 + 1]
		strip(
			key .. i,
			face * v(a[1] * w, a[2] * h, 0),
			face * v(b[1] * w, b[2] * h, 0),
			weight,
			weight * 0.77,
			col,
			alpha * flash,
			true
		)
	end
end
local function findFace(cast, sign, socket, d)
	local name = if sign == 1 then "TowerShieldFaceR" else "TowerShieldFaceL"
	local face = cast.model and cast.model:FindFirstChild(name, true)
	if face then
		return face.CFrame * cf(0, 0, -face.Size.Z * 0.67)
	end
	local palm = cast.model and cast.model:FindFirstChild(if sign == 1 then "RightHand" else "LeftHand")
	return CFrame.lookAlong(if palm then palm.Position else socket, d)
end
local function socketSpark(socket, d, u)
	sheet(1, CFrame.lookAlong(socket, d), 4.8, 4.8, u, 0.85)
end
function Span.wind(cast, fps, socket, p, d, low, strip, facet)
	local mode = modes[cast.move]
	local u = math.max(p, cast.quarryLoad or 0)
	cast.quarryLoad = u
	local clock = workspace:GetServerTimeNow() - (cast.lockAt or 0)
	local turn = clock * 0.76
	local power = ease(u / 0.42)
	local size = 0.15 + 0.85 * power
	local key = "span" .. cast.key
	local right = v(-d.Z, 0, d.X)
	local root = cast.model and cast.model.PrimaryPart
	if not root then
		return
	end
	local origin = root.Position
	local base = root:FindFirstChild("GroundFX")
	local floor = if base then base.WorldPosition.Y else origin.Y - 12
	if mode ~= 3 then
		socketSpark(socket, d, turn % 1)
	end
	for sign = -1, 1, 2 do
		local face = findFace(cast, sign, socket, d)
		local id = key .. sign
		local center = face.Position
		local index = if sign < 0 then 1 else 2
		local phase = (turn + index * 0.31) % 1
		if mode == 1 then
			if sign < 0 then
				sheet(2, face, 10 * size, 16 * size, phase, 0.62)
				continue
			end
			local w, h = 31 * size, 35 * size
			local at = face + up * math.max(0, floor + 2 + 0.5 * h - center.Y)
			local moving = at * cf(0, 0, -2.1)
			rim(id .. "bevel", moving, w * 0.98, h, amber, 0.97 * size, strip, 0.8)
			sheet(2, moving, w, h, turn % 1, 0.64)
			for k = 1, (if low then 1 else 2) do
				local age = (phase + 0.5 * k) % 1
				local lip = moving * cf(0, 0, age * 8)
				sheet(1, lip * rot(0, 0, age * 3), w * 1.27, h * 1.11, age, 0.48 * (1 - age))
			end
			for k = 0, (if low then 1 else 2) do
				local q = (turn * 1.34 + k / 3) % 1
				local scale = 1 - 0.31 * q
				local back = at * cf(0, 0, 7 * q - 1)
				sheet(2, back, w * scale, h * scale, phase, 0.95 - 0.56 * q)
				rim(
					id .. "c" .. k,
					back,
					w * 0.85 * scale,
					h * 0.87 * scale,
					if k == 0 then hot else amber,
					(1 - q) * size,
					strip,
					0.39 + 0.19 * u
				)
			end
			sheet(1, at * cf(0, 0, -1.6) * rot(0, 0, -turn * 3), w * 0.79, w * 0.79, phase, 0.91)
			for k = -1, 1, 2 do
				local dust = at * cf(k * w * 0.34, 0, 2 + phase * 7) * rot(0, k * 0.64, 0)
				sheet(3, dust, 16 * size, 26 * size, phase, 0.91)
			end
		elseif mode == 2 then
			if sign == 1 and fps and fps[1] and u > 0.79 then
				local q = ease((u - 0.79) / 0.21)
				local mark = fps[1].origin
				local above = mark + up * (52 - 28 * q)
				local column = CFrame.lookAlong(above, d)
				sheet(6, column, 14, 31, q, 0.84 * q)
				sheet(7, column * rot(0, 0, math.pi), 24, 34, 0.12 + 0.53 * q, 0.75 * q)
				rock(column, 8, 25, 6, patina, q * 0.78, false, id .. "weight", facet)
			end
			local side = center + right * sign * 3 + d * 2
			local c = CFrame.lookAlong(side, d)
			sheet(5, c * rot(0, 0, sign * turn * 3), 25 * size, 25 * size, phase, 0.96)
			for k = 1, (if low then 2 else 3) do
				local q = (phase + k / 3) % 1
				local pos = side + right * sign * (2 + q * 6) + up * (4 * q - 3)
				sheet(
					7,
					CFrame.lookAlong(pos, d) * rot(0, sign * 0.37, 0),
					18 * size,
					math.min(34 * size, 2 * math.max(1, pos.Y - floor - 3)),
					q,
					0.99
				)
			end
			for k = 1, (if low then 4 else 7) do
				local a = k * 2.4 + sign * turn * 1.6
				local pos = side + right * math.cos(a) * 9 * size + up * (math.sin(a) * 6 + 1) + d * math.sin(2 * a) * 3
				rock(
					CFrame.lookAlong(pos, d) * rot(0.4 * a, 0, a),
					1.3,
					2 + k % 3,
					0.8,
					if k % 3 == 0 then ice else patina,
					size * 0.95,
					k % 3 == 0,
					id .. "q" .. k,
					facet
				)
			end
		else
			local fp = fps and fps[index]
			if not fp then
				continue
			end
			-- Match the actual face height and depth while constraining the inner tangent.
			local width = math.min(18, fp.width - 0.65) * size
			local out = right * sign
			local inner = fp.origin - out * (fp.width * 0.5)
			local away = math.clamp((center - inner):Dot(out), width * 0.5 + 0.31, fp.width - width * 0.5 - 0.31)
			local pos = center + out * (away - (center - inner):Dot(out))
			local plane = CFrame.lookAlong(pos + d * 1.4, d)
			local h = math.min(25 * size, 2 * math.max(1, pos.Y - floor - 2))
			local j = if sign > 0 then 0 else 4
			sheet(j + 2, plane, width, h, phase, 0.97)
			local halo = plane + out * width * 0.39 + up * 3 * size
			sheet(j + 1, halo, width * 1.68, math.min(31 * size, h * 1.34), phase, 0.87)
			sheet(j + 3, halo + out * width * 0.38, width * 1.1, h * 1.29, (phase + 0.3) % 1, 0.82)
			sheet(j + 1, plane * cf(0, 0, -0.7) * rot(0, 0, sign * turn * 4), width * 0.70, width * 0.70, phase, 0.99)
			sheet(
				j + 1,
				plane * cf(0, 0, -1.2) * rot(0, 0, -sign * turn * 6),
				width * 0.66,
				width * 0.66,
				1 - phase,
				0.94
			)
			rim(id, plane, width * 0.9, h * 0.96, if sign > 0 then amber else ice, size, strip, 0.46)
			for k = 1, (if low then 1 else 2) do
				local q = (phase + k * 0.5) % 1
				sheet(j + 3, plane + out * width * (0.31 + q * 0.28) + up * q * 6, width * 0.79, h * 1.2, q, 0.82)
			end
		end
	end
end

-- Each impact owns a separate sample history, including the two parallel strokes.
local function oldHead(fx, now, point)
	local list = fx.quarryPath
	if not list then
		list = {}
		fx.quarryPath = list
	end
	table.insert(list, { now, point })
	while #list > 1 and list[2][1] < now - 0.115 do
		table.remove(list, 1)
	end
	return list[1][2]
end
-- Fade only the near wall in the local sightline, without moving the camera.
local function passage(point, d, r, w)
	local avatar = player.Character and player.Character.PrimaryPart
	if not avatar then
		return 1
	end
	local line = workspace.CurrentCamera.CFrame.Position - avatar.Position
	local depth = line:Dot(d)
	if math.abs(depth) < 0.05 then
		return 1
	end
	local u = (point - avatar.Position):Dot(d) / depth
	if u <= 0 or u > 1.1 then
		return 1
	end
	local off = math.abs((point - avatar.Position - line * u):Dot(r))
	return 1 - 0.95 * ease((w * 0.5 + 4 - off) / 4) * ease(u * 4)
end
local function lane(fx, t, low, strip, facet)
	local split = modes[fx.cast.move] == 3
	local sign = if fx.index == 1 then -1 else 1
	local side = if split then sign else 1
	local w, l, d, r, o = fx.w, fx.l, fx.d, fx.r, fx.c
	local j = if split and sign == -1 then 4 else 0
	local hue = if j == 4 then ice else amber
	local key = fx.id .. "quarry"
	local fade = 1 - ease((t - 0.46) / (fx.duration - 0.54))
	local shock = 1 - ease(t / 0.54)
	local travel = sat(t / (if split then 0.62 else 0.52))
	local headT = 1 - (1 - travel) ^ 1.8
	local thick = math.min(3, l * 0.26)
	local head = o + d * (thick * 0.5 + (l - thick - 0.65) * headT)
	local old = oldHead(fx, t, head)
	local height = (if split then 31 else 28)
		* (0.84 + 0.16 * math.sin(math.pi * travel))
		* (1 - 0.4 * ease((t - 0.69) / 0.52))
	local face = CFrame.lookAlong(head + up * (height * 0.5 + 0.45), d)
	local u = t / fx.duration
	-- Ground contact spans 100% of the committed length and width on the single beat.
	local pad = math.min(0.28, w * 0.09, l * 0.09)
	local floorFrame = CFrame.lookAlong(o + d * (l * 0.5) + up * 0.04, d) * rot(math.pi / 2, 0, 0)
	-- The front of a Roblox part faces local -Z. Flip so the sheet faces up.
	sheet(j + 4, floorFrame, w, l, sat(0.19 + t * 0.84), 0.91 * fade)
	for rail = -1, 1, 2 do
		local a = o + r * rail * (w * 0.5 - pad) + up * 0.21
		strip(key .. "rail" .. rail, a, a + d * l, pad * 1.72, pad * 1.72, hue, 0.86 * fade, true)
	end
	for i = 0, 1 do
		local endPos = o + d * l * i + up * 0.21
		strip(key .. "cap" .. i, endPos - r * (w * 0.5), endPos + r * (w * 0.5), 0.32, 0.32, hot, 0.8 * fade, true)
	end
	for k = -1, 1 do
		local p = o + r * k * w * 0.24 + up * 0.15
		strip(key .. "bed" .. k, p, p + d * l, w * 0.25, w * 0.24, hue, 0.4 * shock, false)
	end
	-- The detached stone mass sits behind the bright rim, with a second hot ridge on the bevel.
	local mainFade = fade
	if split then
		fade *= passage(head, d, r, w)
	else
		-- A head which reaches the eye dissipates before its back faces fill the frame.
		fade *= ease((math.abs((workspace.CurrentCamera.CFrame.Position - head):Dot(d)) - 3) / 12)
	end
	local front = face * cf(0, 0, -thick * 0.5)
	if split then
		for pillar = -1, 1, 2 do
			local post = face * cf(w * 0.36 * pillar, 0, 0)
			rock(post, w * 0.18, height * 1.07, thick, hue, fade * 0.9, true, key .. "pier" .. pillar, facet)
			strip(
				key .. "seam" .. pillar,
				post.Position - up * height * 0.48 + d * thick * 0.5,
				post.Position + up * height * 0.48 + d * thick * 0.5,
				0.48,
				0.28,
				hot,
				fade,
				true
			)
		end
	end
	rock(face, w * 0.92, height, thick, if j == 4 then patina else iron, 0.75 * fade, false, key .. "slab", facet)
	rock(front, w * 0.73, height * 0.86, 0.23, hue, 0.36 * fade, true, key .. "flash", facet)
	rim(key .. "a", front, w * 0.92, height, hue, fade, strip, math.min(0.94, w * 0.13))
	rim(key .. "b", front * cf(0, 0, -0.18), w * 0.74, height * 0.84, hot, fade, strip, 0.37)
	sheet(j + 2, front * cf(0, 0, -0.25), w * 0.98, height * 1.06, (t * 2.1) % 1, fade)
	sheet(j + 1, front * cf(0, 0, -0.39), w * 0.96, w * 0.98, (t * 1.7) % 1, fade)
	sheet(j + 4, front * cf(0, 0, -0.62), w, height, sat(0.2 + t * 1.12), fade)
	if not split then
		local start = fx.socket
		if start then
			strip(key .. "release", start, head + up * height * 0.5, 2.3, 0.65, hot, shock * 0.94, true)
			sheet(4, CFrame.lookAlong(start, d), 21, 21, sat(t * 1.8), shock)
		end
	end
	-- Wake crosses the earlier position of this particular head, and rolls outward.
	fade = mainFade
	local back = old + up * height * 0.42
	sheet(
		j + 3,
		CFrame.lookAlong(back, d),
		w * 0.94,
		height * 0.81,
		sat(0.06 + u * 0.9),
		fade * (if split then passage(old, d, r, w) else 1)
	)
	for _, sgn in (if split then { side } else { -1, 1 }) do
		local out = r * sgn
		local a = old + out * w * 0.34 + up * 5
		strip(key .. "wake" .. sgn, a, head + out * w * 0.34 + up * 8, 0.23, 1.2, hue, fade, true)
		local n = if low then 4 else 7
		for k = 1, n do
			local x = (k - 0.5) / n
			local dt = t - x * 0.31
			local rise = ease(dt / 0.47)
			local fall = 1 - ease((dt - 0.53) / 0.76)
			local y = (22 + 8 * math.sin(k * 2.41)) * rise + 3
			local pos = o + d * l * x + out * w * (0.07 + 0.11 * rise)
			if split then
				fall *= passage(pos, d, r, w * 0.78)
			end
			local plane = CFrame.lookAlong(pos + up * y * 0.54, d) * rot(0, sgn * 0.44, 0)
			sheet(j + 3, plane, math.min(w * 0.59, l / n * 2), y, (dt + 0.17) * 0.89, fall * fade)
			if k % 2 == 1 then
				local flank = CFrame.lookAlong(pos + up * (y * 0.5) + out * w * 0.06, out)
				sheet(j + 3, flank, l / n * 0.96, y, 0.11 + dt * 0.76, 0.77 * fall * fade)
			end
			local b = pos + out * w * 0.08 + up * (2 + rise * (6 + k % 3 * 2) - 6 * ease((dt - 0.52) / 0.6))
			local wd = math.min(2.7, w * 0.2, l / n * 0.77)
			rock(
				CFrame.lookAlong(b, d) * rot(0, 0, -sgn * 0.31 * rise),
				wd,
				wd * 2.05,
				wd * 0.58,
				if k % 3 == 0 then hue else iron,
				fall * fade,
				k % 3 == 0,
				key .. sgn .. "s" .. k,
				facet
			)
		end
	end
end
local function column(fx, t, low, strip, facet, arc)
	local r, d, o, R, id = fx.r, fx.d, fx.c, fx.outer, fx.id
	local fade = 1 - ease((t - 0.52) / 0.94)
	local heat = 1 - ease((t - 0.23) / 0.71)
	local u = sat(t / 1.38)
	local lift = ease(t / 0.54)
	local root = CFrame.lookAlong(o, d)
	local center = o + up * 0.17
	sheet(8, root * rot(math.pi / 2, 0, 0), 2 * R, 2 * R, 0.17 + 0.78 * u, fade)
	arc(id .. "rim", center, r, d, up, R - 0.31, 0, tau, 16, 0.54, 0.54, ice, fade)
	arc(
		id .. "wake",
		center + up * (0.13 + lift * 1.4),
		r,
		d,
		up,
		R * (0.18 + 0.71 * lift),
		0,
		tau,
		12,
		0.92,
		0.52,
		hot,
		heat
	)
	local h = 49 - 18 * lift
	local face = root + up * (h * 0.5)
	rock(face, 12, h, 10, patina, 0.86 * heat, false, id .. "heart", facet)
	rock(face * rot(0, 0.68, 0), 8, h, 9, ice, 0.79 * heat, true, id .. "drop", facet)
	sheet(6, face * cf(0, 0, -5), 17, h, 0.28 + u * 0.7, heat)
	sheet(8, root + up * 9, R * 1.6, 26, 0.1 + u * 1.45, fade)
	for k = 0, 3 do
		local a = k * tau / 4
		local pos = center + (r * math.cos(a) + d * math.sin(a)) * 5.6
		strip(id .. "down" .. k, pos + up * h, pos, 2.3, 1.3, hot, heat, true)
		sheet(7, CFrame.lookAlong(pos + up * 17, d) * rot(0, a, 0), 19, 37, 0.1 + u, heat)
	end
	local n = if low then 9 else 15
	for i = 1, n do
		local a = tau * i / n
		local outward = r * math.cos(a) + d * math.sin(a)
		local q = ease(t / (0.33 + 0.08 * (i % 4)))
		local b = center + outward * (R * (0.22 + 0.48 * q))
		local h2 = (8 + 6 * (i % 3)) * q
		local slab = CFrame.lookAlong(b + up * (h2 * 0.4), outward) * rot(-0.28 - 0.35 * q, 0, 0.12 * math.cos(i * 7))
		rock(slab, 3.3, h2 + 0.5, 2.1, patina, fade, false, id .. "split" .. i, facet)
		rock(slab * cf(0, 0, -1.1), 0.58, h2 + 0.65, 0.33, ice, fade, true, id .. "fissure" .. i, facet)
		local y = 8 + q * (24 + math.sin(3 * i) * 8)
		local plume = CFrame.lookAlong(b + up * y * 0.46, outward)
		sheet(7, plume, 15, y, 0.08 + u * 0.9, 0.95 * fade)
		strip(id .. "vein" .. i, center, center + outward * (R - 0.53), 1.8, 0.22, ice, fade * 0.79, false)
	end
end
function Span.release(fx, t, low, strip, facet, arc)
	if fx.kind == "lane" then
		lane(fx, t, low, strip, facet)
	else
		column(fx, t, low, strip, facet, arc)
	end
end
return Span
