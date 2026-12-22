-- Seal Spire. Source follows the live hand and wing tips. Only the two server
-- Impact events can detach ClosingSeal. No local delay schedules an attack.
local Seal = {}
local wings = require(workspace.Tower.Systems.YardProduction.SealWings)
local settings = require(script.Parent.Parent.feedback.Settings)
local assets = game:GetService("AssetService")
local folder = Instance.new("Folder")
folder.Name = "SealChoir"
folder.Parent = workspace
local tau, up, V, C, A = 2 * math.pi, Vector3.yAxis, Vector3.new, CFrame.new, CFrame.Angles
local sat = function(x)
	return math.clamp(x, 0, 1)
end
local function ease(x)
	x = sat(x)
	return x * x * (3 - 2 * x)
end
local gold, hot, lilac, ink, ice =
	Color3.fromHex("FFA629"),
	Color3.fromHex("FFFAAD"),
	Color3.fromHex("E56DFF"),
	Color3.fromHex("50148F"),
	Color3.fromHex("62FFE7")
local modes =
	{ ["SpireSealkeeper.SealCleave"] = 1, ["SpireSealkeeper.RecedingCrown"] = 2, ["SpireSealkeeper.ClosingSeal"] = 3 }
function Seal.owns(k)
	return modes[k]
end
local sheets = {}
local late = require(script.Parent:WaitForChild("EnemyCastLateSheets"))
local fallback = { late.closingSeal.impact1, late.sealCleave.impact1, late.recedingCrown.impact1 }
local loading = false
local function warm()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local enc = game:GetService("EncodingService")
		for i, name in { "SealScript", "SealPlume", "SealBurst" } do
			local ok, err = pcall(function()
				local src = require(script.Parent:WaitForChild(name))
				local pal =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(src)), Enum.CompressionAlgorithm.Zstd)
				for variant = 0, 1 do
					local raw = buffer.create(384 * 384 * 4)
					if variant == 1 then
						for j = 0, 255 do
							local k = j * 4
							local r, g, b = buffer.readu8(pal, k), buffer.readu8(pal, k + 1), buffer.readu8(pal, k + 2)
							buffer.writeu8(pal, k, math.floor(0.55 * b + 0.45 * g))
							buffer.writeu8(pal, k + 1, math.floor(0.6 * r + 0.4 * g))
							buffer.writeu8(pal, k + 2, math.max(b, r))
						end
					end
					for k = 0, 384 * 384 - 1 do
						buffer.writeu32(raw, k * 4, buffer.readu32(pal, 4 * buffer.readu8(pal, 1024 + k)))
					end
					local img = assert(assets:CreateEditableImage({ Size = Vector2.new(384, 384) }))
					img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
					sheets[i + variant * 3] = img
				end
			end)
			folder:SetAttribute(name, if ok then true else tostring(err))
		end
	end)
end
-- Allocate with RaidEffects while the desktop still has an editable image budget.
warm()
local pools = {}
local pivots = {}
local function get(k)
	local pool = pools[k]
	if not pool then
		pool = { used = 0, last = 0 }
		pools[k] = pool
	end
	local j = pool.used + 1
	local o = pool[j]
	if not o then
		if k == 0 then
			o = wings.clone()
			if not o then
				return
			end
			o.Material = Enum.Material.Neon
		else
			o = Instance.new("BillboardGui")
			o.Name = "Scripture" .. k
			o.LightInfluence = 0
			o.AlwaysOnTop = false
			local a = Instance.new("Attachment")
			a.Name = "SealPivot"
			a.Parent = workspace.Terrain
			pivots[o] = a
			o.Adornee = a
			local im = Instance.new("ImageLabel")
			im.Name = "Sheet"
			im.Size = UDim2.fromScale(1, 1)
			im.BackgroundTransparency = 1
			if sheets[k] then
				im.ImageContent = Content.fromObject(sheets[k])
				im.ImageRectSize = Vector2.new(96, 96)
			else
				im.Image = fallback[(k - 1) % 3 + 1]
				im.ImageRectSize = Vector2.new(256, 256)
			end
			im.Parent = o
		end
		pool[j] = o
	end
	if not o.Parent then
		o.Parent = folder
	end
	pool.used = j
	return o
end
local reducedFlash = false
function Seal.begin()
	reducedFlash = settings.ReduceFlashes()
	for _, pool in pools do
		pool.used = 0
	end
end
function Seal.finish()
	for k, pool in pools do
		for i = pool.used + 1, pool.last do
			local o = pool[i]
			if k > 0 then
				o.Adornee = nil
				pivots[o].Parent = nil
			end
			o.Parent = nil
		end
		pool.last = pool.used
	end
end
local function sprite(k, pos, w, h, t, alpha, rot)
	local cam = workspace.CurrentCamera
	if not cam or w < 0.05 then
		return
	end
	local depth = (pos - cam.CFrame.Position):Dot(cam.CFrame.LookVector)
	alpha *= sat((depth / w - 0.38) * 1.83) * (if reducedFlash then 0.72 else 1)
	if alpha < 0.02 then
		return
	end
	local o = get(k)
	local a = pivots[o]
	if not a.Parent then
		a.Parent = workspace.Terrain
	end
	o.Adornee = a
	a.WorldPosition = pos
	o.Size = UDim2.fromScale(w, h)
	local im = o.Sheet
	if sheets[k] and im.ImageRectSize.X ~= 96 then
		im.ImageContent = Content.fromObject(sheets[k])
		im.ImageRectSize = Vector2.new(96, 96)
	end
	local tile = im.ImageRectSize.X
	local cell = math.clamp(math.floor(t * 16), 0, 15)
	im.ImageRectOffset = Vector2.new(cell % 4 * tile, math.floor(cell / 4) * tile)
	im.ImageTransparency = 1 - sat(alpha)
	im.Rotation = rot or 0
end
local function feather(facet, key, from, to, w, col, alpha)
	local d = to - from
	if d.Magnitude < 0.1 or w <= 0.01 or alpha < 0.02 then
		return
	end
	local q = get(0)
	local axis = d.Unit
	local y = if math.abs(axis.Y) > 0.94 then Vector3.xAxis else (up - axis * axis.Y).Unit
	local cf = CFrame.fromMatrix((from + to) * 0.5, axis, y)
	if not q then
		facet(key, cf * A(0, 0, -math.pi * 0.5), V(w, d.Magnitude, w * 0.5), col, alpha)
		return
	end
	q.CFrame = cf
	q.Size = V(d.Magnitude, w, w * 0.43)
	q.Color = col
	q.Transparency = 1 - sat(alpha)
end
local function line(draw, k, a, b, w, col, alpha, normal)
	local d = b - a
	if d.Magnitude < 0.02 then
		return
	end
	draw(k, a, b, d, d, normal or up, 0, 0, w, w, col, alpha, not normal)
end
local function circle(draw, key, c, r, w, tilt, tint, alpha, phase, flat)
	if r < 0.1 or alpha < 0.015 then
		return
	end
	local n = 8
	for j = 1, n do
		local a = phase + (j - 1) * tau / n
		local b = a + tau / n
		local function pt(t)
			return c + V(math.cos(t) * r, math.sin(t) * tilt, math.sin(t) * r)
		end
		local function tan(t)
			return V(-math.sin(t) * r, math.cos(t) * tilt, math.cos(t) * r)
		end
		local u = 4 / 3 * math.tan(tau / n / 4) * r
		draw(key .. j, pt(a), pt(b), tan(a), tan(b), V(math.cos(a), 0, math.sin(a)), u, u, w, w, tint, alpha, not flat)
	end
end
local function spoke(r, d, a)
	return r * math.cos(a) + d * math.sin(a)
end
local function roots(m)
	local torso = m and m:FindFirstChild("UpperTorso")
	return torso and torso.Position + torso.CFrame.UpVector * 2.8 - torso.CFrame.LookVector * 4.6
end
local function gather(m, k, src, draw, low, t, load, cold)
	local tips = wings.tips(m)
	if not tips then
		return
	end
	for i, tip in tips do
		local sign = if i % 2 == 1 then -1 else 1
		local lift = up * (4 + 2 * math.sin(t * 5 + i))
		local a, b = tip + lift, src - lift * 1.5
		draw(
			k .. i,
			tip,
			src,
			a - tip,
			src - b,
			Vector3.xAxis,
			10,
			12,
			0.23,
			1.05,
			if cold then ice else gold,
			0.82 * load,
			true
		)
		for j = 1, (if low then 1 else 2) do
			local f = (t * 1.45 + i * 0.15 + j * 0.48) % 1
			local pos = tip:Lerp(src, f) + lift * (math.sin(f * tau) * 1.34)
			sprite(
				if cold then 5 else 2,
				pos,
				6,
				11,
				(f + 0.15 * i) % 1,
				load * (0.26 + 0.58 * math.sin(f * math.pi)),
				sign * 45
			)
		end
	end
end
local function scriptCage(draw, k, center, right, d, t, charge, low)
	for band = -1, 1, 2 do
		local r = 20 + 3 * band + 1.5 * math.sin(t * 6)
		local spin = t * band * 1.65
		local c = center + up * (2 + band * 6)
		circle(
			draw,
			k .. "c" .. band,
			c,
			r,
			0.93,
			band * 5,
			if band == 1 then lilac else hot,
			0.88 * charge,
			spin,
			false
		)
		local n = if low then 5 else 8
		for i = 1, n do
			local a = i * tau / n + spin
			local v = spoke(right, d, a)
			local pos = c + v * r + up * (4 * math.sin(a) * band)
			sprite(
				if band == 1 then 4 else 1,
				pos,
				16,
				18,
				(t * 0.75 + i * 0.21) % 1,
				charge * (if v:Dot(d) > 0.39 then 0.77 else 0.98),
				-band * t * 93
			)
			line(
				draw,
				k .. "bar" .. band .. i,
				pos - up * 5,
				pos + up * 10,
				0.61,
				if band == 1 then ice else gold,
				0.74 * charge
			)
		end
	end
end
local function second(cast, key, draw, t, load, low)
	local m = cast.model
	local at = roots(m)
	if not at then
		return
	end
	gather(m, key, at, draw, low, t, load, true)
	local right = m.UpperTorso.CFrame.RightVector
	for _, s in { -1, 1 } do
		local pos = at + right * (s * 17) + m.UpperTorso.CFrame.LookVector * 8 - up * 2
		line(draw, key .. "feed" .. s, at, pos, 1.48, ice, 0.85 * load)
		sprite(4, pos, 26, 26, (t * 1.12) % 1, 0.93 * load, -t * 105 * s)
		sprite(5, pos + up * 4, 14, 26, (t * 1.45) % 1, 0.85 * load, s * 36)
	end
	circle(draw, key .. "coil", at, 17 - 3 * load, 1.1, 6 * math.cos(t * 5), ice, load * 0.85, t, false)
end
function Seal.wind(cast, fps, socket, p, d, low, facet, draw)
	local m = cast.model
	if not m or not m.Parent then
		return
	end
	p = math.max(cast.sealPeak or 0, p)
	cast.sealPeak = p
	local mode = modes[cast.move]
	local key = "seal" .. cast.key .. "/"
	local right = V(-d.Z, 0, d.X)
	local t = p * 3.2
	local load = 0.24 + 0.76 * ease(p / 0.43)
	local root = roots(m) or socket
	local head = m:FindFirstChild("Head")
	local halo = head and head.Position + up * 4 or root + up * 7
	local a = (t * 1.14) % 1
	if mode == 1 then
		local top = socket + (up * 16 + right * 4 + d * 3) * load
		local at = socket:Lerp(top, 0.22)
		gather(m, key, at, draw, low, t, load, false)
		feather(facet, key .. "blade", socket, top, 7.5 * load, ink, 0.86)
		feather(facet, key .. "edge", socket + d * 0.55, top + d * 1.5, 4 * load, hot, 1)
		sprite(3, socket, 29 * load, 29 * load, 0.35 + 0.06 * math.sin(t * 7), 0.86 * load, -t * 90)
		sprite(1, at, 30 * load, 30 * load, a, 0.95, t * 72)
		sprite(2, top - up * 4, 16 * load, 33 * load, a, 0.96, -19)
		circle(draw, key .. "orbit", socket, 12 * load, 1, 4 * math.sin(t * 5), hot, 0.94 * load, t, false)
		circle(draw, key .. "counter", at, 14 * load, 0.67, -6 * math.sin(t * 5), gold, 0.83 * load, -t, false)
	elseif mode == 2 then
		scriptCage(draw, key, root, right, d, t, load, low)
		sprite(6, root, 39 * load, 39 * load, 0.38 + 0.05 * math.cos(t * 7), 0.88 * load, t * 70)
		sprite(4, halo, 32 * load, 32 * load, a, 0.92, -t * 79)
		sprite(1, halo + up * 3, 17 * load, 17 * load, a, 0.87, t * 120)
		line(draw, key .. "tether", socket, halo, 1.05, ice, 0.83 * load)
		for i = 1, 6 do
			local axis = spoke(right, d, i * tau / 6 - t * 1.5)
			local pos = root + axis * 16
			feather(facet, key .. "rib" .. i, pos - up * 5, pos + up * 17 + axis * 5, 2.3, ice, 0.65 * load)
		end
	else
		local shield = m:FindFirstChild("SealShieldBoss", true)
		local at = if shield then shield.Position + up * 7 + d * 6 else socket
		local fp = fps and fps[1]
		local descent = ease((p - 0.88) / 0.12)
		if fp and fp.radius then
			local goal = fp.origin + up * 1.5
			at = at:Lerp(goal, descent)
			if descent > 0 then
				circle(draw, key .. "fall", at, fp.radius * 0.94, 1.25, 0, gold, 0.93 * descent, t, false)
			end
		end
		sprite(1, at, 28 * load, 28 * load, a, load * (1 - descent * 0.82), t * 102)
		sprite(3, at, 18 * load, 18 * load, 0.13 + 0.06 * math.sin(t * 8), 0.62 * load * (1 - descent), -t * 151)
		circle(draw, key .. "seal", at, 13 * load, 0.82, math.sin(t * 5) * 4, hot, 0.84 * load, t, false)
		second(cast, key .. "roots", draw, t, load, low)
	end
end
-- Retain sampled fronts on the actual path. A delayed Impact arrives at elapsed age.
local function drawLane(fx, t, low, facet, draw, trail)
	local k, c, d, r, w, l = fx.id, fx.c, fx.d, fx.r, fx.w, fx.l
	local wave = fx.index == 2
	local col = if wave then ice else gold
	local body = if wave then 5 else 2
	local a = 1 - ease((t - 0.32) / 0.93)
	local flash = 1 - ease(t / 0.43)
	local f = 1 - (1 - sat(t / 0.59)) ^ 2
	local bottom = c + up * 0.22
	local tip = bottom + d * (l * f)
	local top = tip + up * (if wave then 14 else 22)
	local first = fx.socket
	line(draw, k .. "plate", bottom, bottom + d * l, w, if wave then ink else gold, 0.38 * flash, r)
	for _, s in { -1, 1 } do
		local edge = bottom + r * s * (w * 0.5 - 0.23)
		line(draw, k .. "rail" .. s, edge, edge + d * l, 0.46, hot, 0.95 * a, r)
	end
	if not wave then
		line(draw, k .. "slash", first, tip, 4.8, ink, flash * 0.85)
		line(draw, k .. "strike", first, tip, 2.15, hot, flash)
		feather(facet, k .. "cut", tip, top - d * 5, 6.4, hot, a)
		sprite(2, top - up * 8, 16, 33, t % 1, a, -14)
	else
		sprite(4, tip + up * 9, w * 1.32, w * 1.32, (t * 1.4) % 1, a, -t * 210)
	end
	local head = tip + up * 4
	trail(fx, t, head, w, col)
	for _, s in { -1, 1 } do
		local q = tip + r * (s * w * 0.47) + up * (if wave then 10 else 5)
		feather(facet, k .. "fan" .. s, tip + up * 1.3, q, 4.2, col, 0.94 * a)
		draw(k .. "bow" .. s, tip, q, d + r * s, up - d, up, 4, 6, 2.35, 0.48, hot, a, true)
		sprite(body, q, 10, 19, (t * 1.3) % 1, a, s * 37)
	end
	local n = if low then 5 else 9
	for j = 1, n do
		local u = (j - 0.5) / n
		local at = c + d * (u * l)
		local age = t - u * 0.41
		sprite(if wave then 6 else 3, at + up * 2, w, w * 0.58, sat(t * 1.3), 0.65 * flash, 0)
		if age > 0 then
			local rise = ease(age / 0.55)
			for _, s in { -1, 1 } do
				local pos = at + r * (s * w * (0.09 + 0.33 * rise)) + up * (3 + (if wave then 12 else 19) * rise)
				local intensity = sat(1 - age / 0.95)
				sprite(body, pos, 11, 21, (t * 1.8 + u) % 1, intensity, s * (14 + rise * 42))
				if not low then
					feather(
						facet,
						k .. "drift" .. s .. "/" .. j,
						pos,
						pos + up * 6 + r * s * 4,
						1.26,
						col,
						intensity * 0.8
					)
				end
			end
		end
	end
	sprite(if wave then 6 else 3, first, 28, 28, sat(t / 0.62), flash, 0)
end
local function crown(fx, t, low, facet, draw)
	local c, k = fx.c, fx.id
	local n = if low then 14 else 20
	local u = ease(t / 0.77)
	local a = 1 - ease((t - 0.65) / 0.8)
	local lift = 20 * ease((t - 0.74) / 0.62)
	local r = fx.outer - (fx.outer - fx.inner) * u
	local old = fx.lastR or r
	fx.lastR = r
	local wake = math.min(fx.outer, old + 2.8)
	local center = c + up * (0.18 + lift)
	for j = 1, n do
		local angle = tau * j / n
		local d = spoke(fx.r, fx.d, angle)
		local nextDir = spoke(fx.r, fx.d, angle + tau / n)
		local foot = center + d * r
		local height = 14 + 4 * math.cos(angle * 6 + t * 5)
		local tip = foot + up * height + d * 4
		local q = c + up * 0.14
		line(draw, k .. "floor" .. j, q + d * fx.inner, q + d * fx.outer, 1.2, ice, 0.65 * (1 - ease(t / 0.56)))
		line(draw, k .. "wall" .. j, foot + up * 4, center + nextDir * r + up * 4, 7, lilac, 0.58 * a)
		feather(facet, k .. "arch" .. j, foot, tip, 2.8, ice, a * 0.84)
		sprite(
			5,
			foot + up * (height * 0.68),
			math.min(14, r * 0.72),
			height * 1.4,
			(t * 1.25 + j * 0.23) % 1,
			a * 0.88,
			14
		)
		sprite(6, center + d * wake + up * 6, 12, 14, sat(t / 1.4), a * 0.72, 0)
	end
	for i, radius in { fx.outer - 0.24, fx.inner + 0.24 } do
		circle(draw, k .. "rim" .. i, c + up * 0.24, radius, 0.47, 0, hot, 1 - ease((t - 0.5) / 0.56), 0, true)
	end
	circle(draw, k .. "wake", center + up * 3, wake, 1.1, 1, lilac, 0.69 * a, 0, false)
	circle(draw, k .. "front", center + up * 0.38, r + 0.12, 1.5, 0, ice, a, 0, false)
end
local function press(fx, t, low, facet, draw)
	local c, k = fx.c + up * 0.23, fx.id
	local r = fx.outer
	local a = 1 - ease((t - 0.25) / 0.95)
	local u = ease(t / 0.56)
	local height = 1 + 14 * ease((t - 0.24) / 0.74)
	local ang = t * 2.6
	-- The two hottest banks stand outside the delayed red rails.
	local pending = not fx.cast.released[0.4]
	if pending then
		second(fx.cast, k .. "held", draw, 3.2 + t, 1, low)
	end
	for _, s in { -1, 1 } do
		local pos = c + fx.r * s * r * 0.78
		sprite(3, pos + up * 6, r * 0.94, r * 1.12, sat(t / 0.94), a, -s * t * 120)
		sprite(2, pos + up * (8 + u * 9), r * 0.69, r * 1.6, (t * 1.45) % 1, a, -s * 21)
	end
	for i = 1, 12 do
		local dir = spoke(fx.r, fx.d, i * tau / 12 + ang)
		local tip = c + dir * (r - 0.43) + up * height
		local alpha = if pending and math.abs(dir:Dot(fx.r)) < 0.72 then 0.19 else 0.89
		feather(
			facet,
			k .. "stamp" .. i,
			c + dir * (r * 0.36) + up * (height * 0.5),
			tip,
			2.8,
			if i % 2 == 0 then gold else hot,
			alpha * a
		)
		if not low or i % 2 == 0 then
			sprite(2, tip + up * (2 + u * 5), 7, 16, (t + i / 12) % 1, a * alpha, -55 * dir:Dot(fx.r))
		end
	end
	circle(draw, k .. "press", c, r - 0.26, 0.51, 0, gold, 0.98 * a, ang, true)
	circle(draw, k .. "wash", c + up * 0.05, r * 0.5, r, 0, gold, 0.14 * (1 - ease(t / 0.29)), 0, true)
	circle(draw, k .. "rise", c + up * height, r * 0.85, 1.3, 0, hot, 0.72 * a, ang, false)
	circle(draw, k .. "stamp", c + up * (height * 0.6), r * 0.58, 0.71, 0, ink, 0.7 * a, -ang, false)
	sprite(1, c + up * (1 + height), r * 1.7, r * 0.51, sat(t / 0.94), a * (if pending then 0.28 else 0.72), 0)
end
function Seal.release(fx, t, low, facet, draw, trail)
	if fx.kind == "lane" then
		drawLane(fx, t, low, facet, draw, trail)
	elseif fx.kind == "ring" then
		crown(fx, t, low, facet, draw)
	else
		press(fx, t, low, facet, draw)
	end
end
-- The high contrast rim belongs to the same beat folder as the stock warning.
-- It goes away on the matching Impact even if the renderer cannot allocate an image.
function Seal.rim(part)
	local attrs = part:GetAttributes()
	if not modes[attrs.WarningMove] or not attrs.WarningOrigin or part:FindFirstChild("SealBounds") then
		return
	end
	local lane = attrs.WarningShape == "Lane"
	if
		lane and not (attrs.WarningWidth and attrs.WarningLength and attrs.WarningDirection)
		or not lane and not attrs.WarningRadius
	then
		return
	end
	local w = if lane then attrs.WarningWidth else 2 * attrs.WarningRadius
	local l = if lane then attrs.WarningLength else w
	local p = Instance.new("Part")
	p.Name = "SealBounds"
	p.Anchored = true
	p.CanQuery = false
	p.CanCollide = false
	p.CanTouch = false
	p.Transparency = 1
	p.CastShadow = false
	p.Size = V(w, 0.02, l)
	p.CFrame = if lane
		then CFrame.lookAlong(attrs.WarningOrigin + attrs.WarningDirection * l * 0.5, attrs.WarningDirection)
		else C(attrs.WarningOrigin)
	-- Keep both rails visible through the raised feathers at +0.00.
	local function strip(cf, size, color, order)
		local edge = Instance.new("Part")
		edge.Anchored = true
		edge.CanTouch = false
		edge.CanCollide = false
		edge.CanQuery = false
		edge.CastShadow = false
		edge.Material = Enum.Material.SmoothPlastic
		edge.Name = "RedEdge"
		edge.Color = color
		edge.CFrame = p.CFrame * cf + up * (0.08 + 0.055 * order)
		edge.Size = size
		edge.Parent = p
	end
	local dark, light = Color3.fromHex("951331"), Color3.fromHex("FF0D22")
	if lane then
		for _, s in { -1, 1 } do
			local rail = C((w * 0.5 - 0.53) * s, 0, 0)
			strip(rail, V(1.06, 0.065, l), dark, 1)
			strip(rail, V(0.67, 0.055, l), light, 2)
			strip(C(0, 0, (l * 0.5 - 0.29) * s), V(w - 1.04, 0.08, 0.58), light, 2)
		end
	else
		local function border(radius, sign)
			local n = 48
			local r = radius + sign * 0.36
			for i = 1, n do
				strip(A(0, tau * i / n, 0) * C(0, 0, r), V(2 * r * math.tan(math.pi / n) + 0.03, 0.1, 0.7), light, 1)
			end
		end
		border(attrs.WarningRadius, -1)
		if attrs.WarningInner then
			border(attrs.WarningInner, 1)
		end
	end
	p.Parent = part
end

return Seal
