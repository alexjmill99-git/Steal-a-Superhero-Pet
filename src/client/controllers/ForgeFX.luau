-- Cast-owned art for Cinder Works. Four UE 5.8 Niagara sheets.
local Forge = {}
local function own(move)
	return if type(move) == "string"
		then ({ FurnaceLane = 1, VentBurst = 2, SlagFall = 3 })[move:match("^FurnaceWarden%.(%w+)$")]
		else nil
end
Forge.owns = own
local Settings = require(script.Parent.Parent.feedback.Settings)
local v, cf, rot, up, tau = Vector3.new, CFrame.new, CFrame.Angles, Vector3.yAxis, math.pi * 2
local white, hot, gold, red, coal =
	Color3.new(1, 1, 1),
	Color3.fromHex("FFFFBE"),
	Color3.fromHex("FFB400"),
	Color3.fromHex("FF3907"),
	Color3.fromHex("29101D")
local function sat(t)
	return math.clamp(t, 0, 1)
end
local function ease(t)
	t = sat(t)
	return t * t * (3 - 2 * t)
end
local folder = Instance.new("Folder")
folder.Name = "ForgeStorm"
folder.Parent = workspace
local images = {}
local template
local service = game:GetService("AssetService")
local pivots = {}
local pool = {}
local used = 0

-- One asymmetric, five-sided chunk of scoria. Separate caps break the silhouette.
local function clinker()
	local mesh = assert(service:CreateEditableMesh())
	local levels = {}
	for k, ring in { { -0.46, 0.32, 0.1 }, { -0.12, 0.55, 0 }, { 0.29, 0.39, 0.27 }, { 0.51, 0.14, 0.43 } } do
		levels[k] = {}
		for i = 1, 5 do
			local a = tau * i / 5 + ring[3]
			local r = ring[2] * (1 + 0.13 * math.sin(i * 11 + k))
			levels[k][i] = mesh:AddVertex(
				v(math.cos(a) * r + 0.15 * ring[1], ring[1] + 0.065 * math.sin(i * 3 + k), math.sin(a) * r)
			)
		end
	end
	for k = 1, 3 do
		local x, y = levels[k], levels[k + 1]
		for i = 1, 5 do
			local j = i % 5 + 1
			mesh:AddTriangle(x[i], y[i], y[j])
			mesh:AddTriangle(x[i], y[j], x[j])
		end
	end
	for i = 2, 4 do
		mesh:AddTriangle(levels[1][1], levels[1][i], levels[1][i + 1])
		mesh:AddTriangle(levels[4][1], levels[4][i + 1], levels[4][i])
	end
	-- Only transforms change after construction. Release the growable mesh
	-- so the pack rig can still allocate both hands with the tower loaded.
	local fixed = service:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	mesh:Destroy()
	assert(fixed, "No mesh budget")
	local part = service:CreateMeshPartAsync(Content.fromObject(fixed))
	part.Name = "Clinker"
	part.Anchored = true
	part.CastShadow = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	template = part
end
local published = require(script.Parent:WaitForChild("EnemyCastFxSheets"))
local fallback =
	{ published.slagDrop.crest, published.flameSeam.crest, published.pressureFront.crest, published.slagDrop.impact }
local function warm()
	task.spawn(function()
		local ok, err = pcall(clinker)
		folder:SetAttribute("Clinker", if ok then true else tostring(err))
	end)
	local enc = game:GetService("EncodingService")
	for i, key in { "Coil", "Fire", "Ash", "Crown" } do
		local loaded, msg = pcall(function()
			local encoded = require(script.Parent:WaitForChild("Forge" .. key))
			local palette =
				enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(encoded)), Enum.CompressionAlgorithm.Zstd)
			local raw = buffer.create(384 * 384 * 4)
			for j = 0, 384 * 384 - 1 do
				buffer.writeu32(raw, j * 4, buffer.readu32(palette, buffer.readu8(palette, 1024 + j) * 4))
			end
			local img = assert(service:CreateEditableImage({ Size = Vector2.new(384, 384) }))
			img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
			images[i] = img
		end)
		folder:SetAttribute(key, if loaded then true else tostring(msg))
	end
end
-- Preload alongside RaidEffects before the court spends the editable asset budget.
task.spawn(warm)
local function get(kind)
	local list = pool[kind]
	if not list then
		list = { n = 0 }
		pool[kind] = list
	end
	list.n += 1
	local item = list[list.n]
	if not item then
		if kind == 0 then
			item = template:Clone()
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
			pivot.Name = "ForgePivot"
			pivot.Parent = workspace.Terrain
			pivots[item] = pivot
			item.Adornee = pivot
		end
		list[list.n] = item
	end
	if kind ~= 0 and images[kind] and item.Sheet.ImageRectSize.X ~= 96 then
		item.Sheet.ImageContent = Content.fromObject(images[kind])
		item.Sheet.ImageRectSize = Vector2.new(96, 96)
	end
	item.Parent = folder
	used += 1
	return item
end

-- Keep a short reach legible even when the boss straddles its footprint.

local lit
local function light(point, color, radius, power)
	if not lit then
		lit = Instance.new("Attachment")
		lit.Name = "ForgeLight"
		Instance.new("PointLight", lit).Shadows = false
	end
	lit.Parent = workspace.Terrain
	lit.WorldPosition = point
	local src = lit.PointLight
	src.Color = color
	src.Range = radius
	src.Brightness = power * (if Settings.ReduceFlashes() then 0.43 else 1)
	src.Enabled = true
end
function Forge.begin()
	used = 0
	if lit then
		lit.PointLight.Enabled = false
	end
	for _, list in pool do
		list.n = 0
	end
end
function Forge.finish()
	if lit and not lit.PointLight.Enabled then
		lit.Parent = nil
	end
	for kind, list in pool do
		for i = list.n + 1, list.last or 0 do
			local o = list[i]
			o.Parent = nil
			if kind ~= 0 then
				o.Adornee = nil
				pivots[o].Parent = nil
			end
		end
		list.last = list.n
	end
	if used ~= folder:GetAttribute("Active") then
		folder:SetAttribute("Active", used)
	end
end
local function sprite(index, pos, width, height, u, opacity, angle, tint)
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

local function rock(facet, id, frame, size, color, alpha, litRock)
	if alpha < 0.018 then
		return
	end
	if not template then
		facet(id, frame, size, color, alpha)
		return
	end
	local part = get(0)
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Transparency = 1 - sat(alpha)
	part.Material = if litRock then Enum.Material.Neon else Enum.Material.Slate
end
local function seam(draw, key, a, b, width, color, alpha, ground)
	local d = b - a
	if d.Magnitude < 0.025 then
		return
	end
	draw(key, a, b, d.Unit, d.Unit, up, 0, 0, width, width * 0.84, color, alpha, not ground)
end
local function particle(draw, k, a, b, r, heat, opacity)
	seam(draw, k, a, b, r, red, opacity * 0.75)
	seam(draw, k .. "h", a, b, r * 0.28, heat, opacity)
end
local function whirl(draw, key, base, r, height, spin, turns, alpha, low)
	local prev
	local steps = if low then 9 else 15
	for i = 0, steps do
		local t = i / steps
		local a = spin + turns * t * tau
		local pos = base * v(math.cos(a) * r * (1 - 0.37 * t), height * (t - 0.45), math.sin(a) * r * (1 - 0.37 * t))
		if prev then
			particle(
				draw,
				key .. i,
				prev,
				pos,
				(0.17 + 1.54 * t) * math.min(1, r / 8),
				gold:Lerp(hot, t),
				alpha * (0.25 + 0.75 * t)
			)
		end
		prev = pos
	end
end
-- Keep the bottom of the flame above the telegraph while the player can dodge.
local function charge(_c, k, f, alpha, phase, r, low, facet, draw)
	local pos = f.Position
	local spin = tau * phase
	sprite(3, pos - f.LookVector * 3, r * 2.9, r * 2.55, phase % 1, 0.81 * alpha, spin * 9)
	sprite(1, pos, r * 3.3, r * 3.3, (phase * 1.25) % 1, alpha, spin * -23)
	sprite(1, pos + f.LookVector * 1.5, r * 1.9, r * 2.1, -phase % 1, 0.85 * alpha, spin * 36)
	local count = if low then 5 else 8
	for j = 1, count do
		local a = tau * j / count + spin * 0.37
		local b = f * rot(0, 0, a) * cf(r * 0.67, 0, math.sin(2 * a) * r * 0.35) * rot(0, phase * 5, -0.74)
		rock(facet, k .. "split" .. j, b, v(0.24, 0.68, 0.36) * r, coal, alpha, false)
		rock(facet, k .. "hot" .. j, b * cf(0, r * 0.06, -r * 0.08), v(0.13, 0.69, 0.26) * r, gold, alpha * 0.91, true)
	end
	whirl(draw, k .. "spin", f * rot(1.16, 0, 0.4), r * 1.4, r * 0.95, -spin * 0.66, 1.2, alpha, low)
	light(pos, red, 33, alpha * 2.85)
end
function Forge.wind(c, fp, socket, p, aim, low, facet, draw)
	local n = own(c.move)
	local m = c.model
	if not m or not fp then
		return
	end
	local upper = m:FindFirstChild("UpperTorso")
	local head = m:FindFirstChild("Head")
	if not upper or not head then
		return
	end
	local k = "w" .. c.key
	local dir = fp.direction or aim
	local side = dir:Cross(up)
	local a = ease(p / 0.37)
	local t = math.max(c.forgeTime or 0, p)
	c.forgeTime = t
	local phase = t * 3
	local function view(q)
		return CFrame.lookAlong(q, dir)
	end
	local f = view(socket)
	if n == 1 then
		local shoulder = m.RightUpperArm.Position
		local elbow = m.RightLowerArm.Position
		local cape = upper.Position - dir * 8
		local count = if low then 5 else 9
		for i = 1, count do
			local u = (phase + i / count) % 1
			local s = if i % 2 == 0 then 1 else -1
			local from = cape
				+ side * (s * (9 + 6 * math.sin(i * 7.3)))
				- dir * (18 * (1 - u))
				+ up * (8 * math.cos(i * 4.6))
			local q = from:Lerp(shoulder, u * u) + side * s * math.sin(u * math.pi) * 7
			local w = math.sin(u * math.pi) * a
			particle(draw, k .. "in" .. i, q, q - dir * (3 + u * 7) + up * 2, 0.63, hot, w)
			sprite(2, q, 10, 15, (u + i * 0.3) % 1, w * 0.84, s * 64)
		end
		for j = -1, 1, 2 do
			local p0 = shoulder + side * j * 3
			local p1 = elbow + side * j * 2.6
			particle(draw, k .. "a" .. j, p0, p1, 1.6, hot, a)
			particle(draw, k .. "b" .. j, p1, socket, 1.25, hot, a)
			sprite(2, p0 + up * 5, 16, 22, (phase + j * 0.15) % 1, a * 0.84, j * 21)
		end
		charge(c, k, f, a, phase, 3 + 10.5 * a - 2 * ease((t - 0.76) / 0.2), low, facet, draw)
		c.forgeSource = socket
	elseif n == 2 then
		local foot = m:FindFirstChild("RightFoot")
		if not foot then
			return
		end
		local sole = foot.CFrame * v(0, -foot.Size.Y * 0.5, -foot.Size.Z * 0.22)
		local b = sole + up * 3
		c.forgeSource = sole
		for j = -1, 1, 2 do
			local horn = head.Position + side * j * 11 - dir * 5
			local count = if low then 3 else 5
			for i = 1, count do
				local u = (phase * 0.74 + i / count) % 1
				local q = horn + up * (-4 + u * 24 * a) + side * j * (2 + 6 * u + math.sin(u * 7) * 2)
				local w = math.sin(u * math.pi) * a
				sprite(3, q, 21 + u * 7, 22 + u * 10, u, w * 0.91, j * u * 58)
				if i % 2 == 1 then
					sprite(2, q + dir * 2, 13, 20, u, a * (1 - u) * 0.87, j * 12)
				end
			end
			sprite(2, horn + up * 5, 18, 29, phase % 1, a * 0.91, -j * 13)
		end
		local pressure = a * (1 - ease((t - 0.94) / 0.06))
		whirl(draw, k .. "boot", view(b), 12 * a, 9 + math.sin(phase * tau) * 2, phase * tau * 0.66, 1.9, pressure, low)
		sprite(1, b, 28, 17, phase % 1, pressure, -phase * 92)
		light(b, gold, 31, pressure * 3)
		for i = 1, 8 do
			local base = view(b) * rot(0, tau * i / 8 + phase * 0.67, 0) * cf(0, 1, -8 * a) * rot(-0.45, 0, 0)
			rock(facet, k .. "flue" .. i, base, v(2.8, 6, 2.5), coal, pressure, false)
			sprite(2, base.Position + up * 5, 9, 18, (phase + i * 0.15) % 1, pressure * 0.8)
		end
	else
		local from = socket + up * 1.5 + side * 1.8
		local transfer = ease((t - 0.826) / 0.129)
		local descent = ease((t - 0.947) / 0.053)
		local pos = from:Lerp(fp.origin + up * (28 - 22 * descent), transfer) + up * (math.sin(transfer * math.pi) * 4)
		local r = (3 + 10 * a) * (1 - 0.45 * descent)
		c.forgeSource = pos
		charge(c, k, view(pos), a, phase * 0.74, r, low, facet, draw)
		rock(facet, k .. "heart", view(pos) * rot(t * 7, t * 4, 0.4), v(1.27, 1.4, 1.3) * r, coal, a, false)
		whirl(draw, k .. "rope", view(pos) * rot(0.45, 0, -0.45), r * 1.63, 13, phase * 4, -1.34, a, low)
		for i = 1, if low then 5 else 9 do
			local u = (t * 2 + i * 0.37) % 1
			local a0 = phase * 3 + tau * i / 9
			local q = pos + v(math.sin(a0) * r, -u * math.min(16, math.max(0, pos.Y - 6)), math.cos(a0) * r)
			particle(draw, k .. "leak" .. i, q, q + up * (1.4 + u * 4), 1.25, hot, (1 - u) * a)
			sprite(2, q, 8, 14, u, a * (1 - u), 180)
		end
		if transfer > 0 then
			sprite(2, pos + up * 9, r * 2, 29, phase % 1, a * transfer, 180)
		end
	end
end
-- All floor contact appears together on Impact. Delay only the airborne front.
local function printEdge(fx, u, draw)
	local c, r, d, k = fx.c + up * 0.12, fx.r, fx.d, fx.id
	local alpha = 1 - ease(u / 0.62)
	if fx.kind == "lane" then
		local q = c
		for i = 1, 10 do
			local b = c + d * (fx.l * i / 10) + r * (math.sin(i * 4) * fx.w * 0.053)
			seam(draw, k .. "fault" .. i, q, b, math.min(5, fx.w * 0.31), red, alpha * 0.74, true)
			seam(draw, k .. "split" .. i, q + up * 0.03, b + up * 0.03, math.min(1.9, fx.w * 0.18), hot, alpha, true)
			q = b
		end
		for i = -1, 1, 2 do
			local a = c + r * i * (fx.w * 0.5 - 0.38)
			seam(draw, k .. "rail" .. i, a, a + d * fx.l, 0.72, gold, alpha, true)
			if i == 1 then
				seam(draw, k .. "cap" .. i, a, a - r * i * (fx.w - 0.76), 0.61, gold, alpha, true)
				seam(draw, k .. "end", a + d * fx.l, a + d * fx.l - r * (fx.w - 0.76), 0.65, gold, alpha, true)
			end
		end
	else
		local rad = fx.outer - 0.54
		local prev = c + d * rad
		for i = 1, 32 do
			local a = tau * i / 32
			local q = c + (d * math.cos(a) + r * math.sin(a)) * rad
			seam(draw, k .. "rim" .. i, prev, q, 0.92, gold, alpha, true)
			if i % 4 == 0 then
				seam(draw, k .. "fork" .. i, c, q, 1.24, red, alpha * 0.72, true)
			end
			prev = q
		end
	end
end
local function peel(fx, i, t, pos, span, fade, low)
	local path = fx.plumeTrack
	local q = path[i]
	if not q or t - q.t > 0.056 then
		path[i] = { t = t, p = pos, prior = q and q.p or pos }
	end
	local b = path[i].prior
	sprite(
		3,
		b + up * (span * 0.48 + 7 * t),
		span,
		span * 1.22,
		(t * 0.91 + i * 0.24) % 1,
		fade * 0.68,
		i * 51 + t * 103
	)
	if not low and i % 2 == 1 then
		sprite(2, b + up * 2, span * 0.9, span * 0.81, (t * 1.6 + i * 0.17) % 1, fade * 0.5, i * 38)
	end
end
local function lane(fx, t, _u, fade, low, facet, draw)
	local c, d, r, w, l, k = fx.c, fx.d, fx.r, fx.w, fx.l, fx.id
	local from = fx.socket
	local point = c + d * l * 0.45 + up * 0.43
	local flow = 1 - (1 - sat(t / 0.84)) ^ 2
	local front = c + d * l * flow
	local punch = 1 - ease(t / 0.49)
	particle(draw, k .. "thrust", from, point, 6, hot, punch)
	sprite(1, from, 28, 28, (t * 2) % 1, punch, t * 187)
	local count = if low then 5 else 9
	for i = 1, count do
		local side = (i - 0.5) / count - 0.5
		local q = front + r * (w * side) + up * (2 + 3 * math.cos(side * 4))
		local b = CFrame.lookAlong(q, d) * rot(-1.26 + flow * 2.5, 0, -side)
		local h = (15 + 9 * math.cos(side * 5) + 2 * math.sin(i * 3 + t * 7)) * fade
		rock(facet, k .. "blade" .. i, b, v(w / count * 0.87, h * 0.66, 3.5), coal, fade, false)
		rock(facet, k .. "lip" .. i, b * cf(0, 0.38, -0.65), v(w / count * 0.64, h * 0.73, 3), gold, fade, true)
		sprite(2, q + up * h * 0.25, w * 0.68, h * 1.6, (t * 1.36 + i * 0.26) % 1, fade * 0.93, side * 51 + flow * 72)
		if i % 2 == 1 then
			peel(fx, i, t, q, w * 0.61, fade, low)
		end
	end
	for i = 1, if low then 4 else 7 do
		local q = c + d * l * (i - 0.5) / (if low then 4 else 7)
		sprite(2, q + up * 5, 16, 18, (t * 2 + i * 0.17) % 1, 0.73 * fade, -15 + 19 * math.sin(i))
	end
	sprite(4, point + up * 7, 36, 29, sat(t / 0.65), fade)
	light(front + up * 6, gold, 36, fade * 3.3)
end
local function radial(fx, t, u, fade, low, facet, draw, n)
	local c, r, d, k, rad = fx.c, fx.r, fx.d, fx.id, fx.outer
	local stamp = n == 2
	local flow = 1 - (1 - sat(t / (if stamp then 0.77 else 0.62))) ^ 2
	local size = math.min(1, rad / 18)
	local from = fx.cast.forgeSource or fx.socket
	local count = if low then 9 else 15
	local impact = 1 - ease(t / 0.6)
	sprite(4, c + up * 6, rad * 2.45, rad * 1.76, sat(t / 0.71), fade)
	light(c + up * 7, if stamp then gold else red, 42, fade * 4)
	if stamp then
		particle(draw, k .. "heel", from, c + up * 0.3, 6, hot, impact)
		sprite(1, from + up * 4, 26, 17, t % 1, impact, -180 * t)
	else
		local fall = 1 - ease((t - 0.21) / 0.68)
		for i = -1, 1 do
			local q = c + r * i * rad * 0.19
			local height = (39 - 21 * t) * size
			sprite(
				2,
				q + up * height * 0.46,
				26 * size,
				height * 1.4,
				(-t * 1.35 + i * 0.33) % 1,
				fall * 0.84,
				180 + i * 7
			)
			particle(draw, k .. "river" .. i, q + up * height, q, 4.9, hot, fall)
		end
		rock(
			facet,
			k .. "mass",
			CFrame.lookAlong(c + up * 5, d) * rot(0.9, t * 5, 0),
			v(12, 14, 11) * size,
			coal,
			impact,
			false
		)
		whirl(draw, k .. "rift", CFrame.lookAlong(c + up * 9, d), rad * 0.6, 21, t * 8, 1.46, fall, low)
	end
	for i = 1, count do
		local a = tau * i / count
		local normal = r * math.cos(a) + d * math.sin(a)
		local q = c + normal * (rad * (0.14 + 0.78 * flow))
		local alt = math.sin(i * 5.64)
		local h = (if stamp then 29 + alt * 7 else 11 + alt * 4) * size
		local lift = if stamp then h * (0.72 + 0.28 * math.sin(flow * math.pi)) else h * (0.28 + 0.72 * flow)
		local rise = math.sin(math.pi * sat(t / (0.88 + 0.13 * alt)))
		local chip = q + up * (if stamp then 1.4 + rise * 6 else 1 + rise * (13 + 6 * alt))
		local angle = if stamp then -0.11 - 0.76 * flow else -u * 9 + alt
		local b = CFrame.lookAlong(chip, normal) * rot(angle, i * 0.31, 0)
		local scale = (if stamp then v(4.7, lift * 0.58, 3.5) else v(3.1, 5.6 + 1.4 * alt, 3.7)) * size
		local cool = ease((u - 0.22) / 0.42)
		rock(facet, k .. "ejecta" .. i, b, scale, red:Lerp(coal, cool), fade, false)
		rock(
			facet,
			k .. "edge" .. i,
			b * cf(0, 0.46, -0.52),
			scale * v(0.63, 1.13, 0.82),
			hot:Lerp(red, cool),
			fade * (1 - cool),
			true
		)
		local far = (normal:Dot(workspace.CurrentCamera.CFrame.LookVector) > -0.4)
		local plume = if far then 1 else 0.47
		local base = q + up * (lift * 0.61 + u * 10)
		if stamp then
			sprite(2, base, 22 * size, lift * 1.72, (t * 1.38 + i * 0.12) % 1, fade * plume, 29 * math.cos(a))
			if i % 2 == 1 then
				sprite(1, base, 16, 21, (t + i * 0.17) % 1, fade * 0.42 * plume, i * 18)
			end
		else
			local tail = q - normal * 3 + up * 1.5
			particle(draw, k .. "spit" .. i, tail, chip, 1.6, gold, fade * (1 - cool))
			sprite(2, chip + up * 2, 14, 19, (t * 1.4 + i * 0.31) % 1, fade * plume * (1 - cool), a * 57)
		end
		if i % 2 == 1 then
			peel(fx, i, t, chip, 15 * size, fade * plume, low)
		end
	end
end
function Forge.release(fx, t, low, facet, draw)
	local u = sat(t / fx.duration)
	local fade = 1 - ease((u - 0.24) / 0.71)
	local n = own(fx.cast.move)
	fx.plumeTrack = fx.plumeTrack or {}
	printEdge(fx, u, draw)
	if n == 1 then
		lane(fx, t, u, fade, low, facet, draw)
	else
		radial(fx, t, u, fade, low, facet, draw, n)
	end
end
return Forge
