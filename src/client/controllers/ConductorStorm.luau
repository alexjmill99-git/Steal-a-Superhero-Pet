-- Terrace. The four sheets are offline UE Niagara captures. Only server impacts detach a strike.
local Storm = {}
local modes = {
	["GildedConductor.GroundBolt"] = 1,
	["GildedConductor.ConductorLane"] = 2,
	["GildedConductor.CrownDischarge"] = 3,
}
function Storm.owns(key)
	return modes[key]
end
local settings = require(script.Parent.Parent.feedback.Settings)
local fallback = require(script.Parent.EnemyCastFxSheets)
local alt =
	{ fallback.boltDown.crest, fallback.boltDown.impact, fallback.sparkBeam.crest, fallback.crownDischarge.impact }
local names = { "GildAnvil", "GildFork", "GildStave", "GildCorona" }
local folder = Instance.new("Folder")
folder.Name = "GildedStorm"
folder.Parent = workspace
local images, lists = {}, {}
local busy = false
local u = Vector3.yAxis
local v = Vector3.new
local tau = 2 * math.pi
local sin, cos = math.sin, math.cos
local honey, fire, white, ink, blue =
	Color3.fromHex("FFC328"),
	Color3.fromHex("FF7D27"),
	Color3.fromHex("FFFCE1"),
	Color3.fromHex("542065"),
	Color3.fromHex("8DDFFF")
local function sat(x)
	return math.clamp(x, 0, 1)
end
local function warm()
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local enc = game:GetService("EncodingService")
		for i, name in names do
			local ok, err = pcall(function()
				local data = require(script.Parent:WaitForChild(name))
				local palette =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
				local raw = buffer.create(384 * 384 * 4)
				for j = 0, 384 * 384 - 1 do
					local index = buffer.readu8(palette, 1024 + j)
					buffer.writeu32(raw, j * 4, buffer.readu32(palette, index * 4))
				end
				local img =
					assert(game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(384, 384) }))
				img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
				images[i] = img
			end)
			folder:SetAttribute(name, if ok then true else tostring(err))
			task.wait()
		end
	end)
end
-- Prepare the four small atlases alongside RaidEffects, before the shared mesh budget fills.
warm()
local used = 0
local flashes = false
function Storm.begin()
	used = 0
	for _, list in lists do
		list.n = 0
	end
end
function Storm.finish()
	for _, list in lists do
		for i = list.n + 1, list.prev do
			local entry = list[i]
			entry.gui.Parent = nil
			entry.pivot.Parent = nil
		end
		list.prev = list.n
	end
	if folder:GetAttribute("Drawn") ~= used then
		folder:SetAttribute("Drawn", used)
	end
end
local function sprite(id, pos, w, h, t, alpha, angle, tint)
	if alpha < 0.02 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local depth = (pos - cam.CFrame.Position):Dot(cam.CFrame.LookVector)
	alpha *= sat((depth / math.max(12, w) - 0.12) * 2.1)
	if alpha < 0.02 then
		return
	end
	local list = lists[id]
	if not list then
		list = { n = 0, prev = 0 }
		lists[id] = list
	end
	list.n += 1
	used += 1
	local item = list[list.n]
	if not item then
		local g = Instance.new("BillboardGui")
		g.Name = names[id]
		g.LightInfluence = 0
		g.AlwaysOnTop = false
		g.ClipsDescendants = false
		local sheet = Instance.new("ImageLabel")
		sheet.Size = UDim2.fromScale(1, 1)
		sheet.Name = "Sheet"
		sheet.BackgroundTransparency = 1
		sheet.Parent = g
		local pivot = Instance.new("Attachment")
		pivot.Name = "GildPivot"
		g.Adornee = pivot
		item = { gui = g, pivot = pivot, sheet = sheet }
		list[list.n] = item
	end
	local sheet = item.sheet
	if item.image ~= images[id] or not item.tile then
		item.image = images[id]
		item.tile = if item.image then 96 else 256
		if item.image then
			sheet.ImageContent = Content.fromObject(item.image)
		else
			sheet.Image = alt[id]
		end
		sheet.ImageRectSize = Vector2.new(item.tile, item.tile)
	end
	item.pivot.Parent = workspace.Terrain
	item.pivot.WorldPosition = pos
	item.gui.Size = UDim2.fromScale(w, h)
	item.gui.Parent = folder
	local cell = math.clamp(math.floor(t * 16), 0, 15)
	sheet.ImageRectOffset = Vector2.new(cell % 4, math.floor(cell / 4)) * item.tile
	sheet.ImageTransparency = 1 - sat(alpha * (if flashes then 0.73 else 1))
	sheet.ImageColor3 = tint or Color3.new(1, 1, 1)
	sheet.Rotation = angle or 0
end

-- A bevelled physical conductor in the leading edge, using the shared noncolliding mesh pool.
local function tine(facet, k, a, b, w, color, p)
	local delta = b - a
	if delta.Magnitude < 0.08 or p < 0.02 then
		return
	end
	local frame = CFrame.lookAlong((a + b) * 0.5, delta, if math.abs(delta.Unit.Y) > 0.95 then Vector3.zAxis else u)
	facet(k, frame * CFrame.Angles(math.pi / 2, 0, 0), v(w, delta.Magnitude * 1.14, w * 0.67), color, p)
end
local function line(draw, k, a, b, w, col, p, tip)
	local d = b - a
	if d.Magnitude > 0.02 then
		draw(k, a, b, d, d, u, 0, 0, w, tip or w, col, p, true)
	end
end
local function spark(draw, k, a, b, x, t, w, col, p, n)
	local last = a
	for i = 1, n do
		local f = i / n
		local pt = a:Lerp(b, f) + x * (sin(i * 17 + t * 11) * sin(f * math.pi))
		line(draw, k .. i, last, pt, w * (1 - 0.48 * f), col, p)
		last = pt
	end
end
local function ring(draw, k, o, d, x, r, y, t, w, col, p, n, lift)
	local last
	for i = 0, n do
		local a = t + tau * i / n
		local pt = o + (d * cos(a) + x * sin(a)) * r + u * (y + (lift or 0) * sin(4 * a + t))
		if last then
			line(draw, k .. i, last, pt, w, col, p)
		end
		last = pt
	end
end
local function bow(draw, k, a, b, bulge, t, w, col, p)
	local last = a
	for i = 1, 12 do
		local f = i / 12
		local pt = a:Lerp(b, f) + bulge * (sin(f * math.pi) * (1 + 0.085 * sin(f * 27 + t)))
		line(draw, k .. i, last, pt, w, col, p)
		last = pt
	end
end
function Storm.wind(cast, hand, p, d, low, facet, draw)
	warm()
	flashes = settings.ReduceFlashes()
	local k = "G" .. cast.key
	local mode = modes[cast.move]
	local model = cast.model
	local helmet = model and model:FindFirstChild("Head")
	local left = model and model:FindFirstChild("LeftHand")
	local head = if helmet then helmet.Position else hand - d * 3
	local x = d:Cross(u)
	local l = if left then left.Position else head - x * 7
	p = math.max(p, cast.gildPhase or 0)
	cast.gildPhase = p
	local power = sat(p * 3.6) * (0.68 + 0.32 * p)
	local snap = sat((p - 0.83) / 0.17)
	local t = p * (1.7 + 0.8 * p)
	local loop = t % 1
	local pulse = 1 + 0.07 * sin(t * tau)
	local size = power * pulse * (1 - 0.29 * snap)
	local hot = if mode == 2 then blue else honey
	local apex = if mode == 1 then hand + u * (3.4 - 2 * snap) elseif mode == 3 then head + u * (3 - 4 * snap) else hand
	-- The two fins rotate with the posed head. The main current always lands at the right palm.
	for i = -1, 1, 2 do
		local fin = if helmet
			then helmet.CFrame:PointToWorldSpace(helmet.Size * v(i * 0.52, 0.91, -0.22))
			else head + x * 2 * i
		local target = if mode == 3 then apex + x * i * (6 * size) elseif mode == 2 and i < 0 then l else apex
		spark(draw, k .. "fin" .. i, fin, target, x * (1.7 * size), t + i, 0.86 * power, hot, power, 7)
		sprite(2, fin + u, 10 * size, 14 * size, (loop + 0.13 * i) % 1, power * 0.9, i * 24)
	end
	if mode == 1 then
		-- Pull current up the posed forearm from the chest. Lower tendrils remain visible
		-- even if the top of the charge passes the close player's field of view.
		local forearm = model and model:FindFirstChild("RightLowerArm")
		local joint = if forearm then forearm.Position else head:Lerp(hand, 0.68)
		local root = head - u * 9 + x * 3
		local elbow = joint:Lerp(root, 0.48)
		for side = -1, 1, 2 do
			local bend = (x * side * 10 + d * 6) * size
			local shoulder = elbow + bend
			local q = (loop + side * 0.17) % 1
			bow(draw, k .. "arc" .. side, root, hand, bend, t * 7, 1.64 * size, honey, power)
			bow(draw, k .. "glint" .. side, root, hand, bend, t * 7, 0.62 * size, white, power)
			sprite(2, shoulder, 18 * size, 29 * size, q, power, side * 31)
			sprite(3, shoulder:Lerp(hand, q), 19 * size, 9 * size, q, power, side * 46)
			spark(draw, k .. "stem" .. side, root, shoulder, d * 3, t, 0.74 * size, white, power, 8)
		end
		sprite(1, joint, 27 * size, 21 * size, loop, power, -t * 91)
		ring(draw, k .. "pull", elbow, d, x, 11 * size, 0, -t * 4, 0.67 * size, honey, power, 18, 3)
		-- Counter-rotating dark anvil lobes close over a single dazzling palm.
		for i = -1, 1, 2 do
			local a = i + t * 3
			local cloud = apex + (x * cos(a) + d * sin(a)) * 9 * size * i + u * (2 + 1.5 * cos(a))
			sprite(1, cloud, 33 * size, 23 * size, (loop + 0.2 * i) % 1, power * 0.91, 14 * i)
			spark(draw, k .. "charge" .. i, cloud, hand, d * (3 * size), t, 1.05 * size, white, power, 7)
		end
		sprite(1, apex, 39 * size, 33 * size, loop, power, -t * 31)
		sprite(2, hand + u * 1.5, 18 * size, 23 * size, (1 - loop), power, 14 * sin(t))
		for i = 1, 2 do
			ring(
				draw,
				k .. "v" .. i,
				apex,
				d,
				x,
				(7 + 4 * i) * size,
				-2 * i + 1,
				t * (if i == 1 then 3 else -2),
				0.64 * size,
				if i == 1 then white else honey,
				power,
				16,
				2
			)
		end
		for i = 1, if low then 4 else 8 do
			local a = t * 3 + tau * i / 8
			local pos = apex + (x * cos(a) + d * sin(a)) * size * 8
			tine(facet, k .. "spark" .. i, pos + u * 3, pos - u * 4 + x * size, 1.18 * size, honey, power)
		end
	elseif mode == 2 then
		local center = l:Lerp(hand, 0.5 + 0.44 * snap)
		local radius = 1 - 0.8 * snap
		for i = -1, 1, 2 do
			local bend = (u * (i * 9) + d * (6 + 2 * i)) * size * radius
			local a = l:Lerp(hand, 0.7 * snap)
			bow(draw, k .. "shadow" .. i, a, hand, bend, t * 8, 2.8 * size, ink, power * 0.68)
			bow(draw, k .. "string" .. i, a, hand, bend, t * 8, 1.34 * size, honey, power)
			bow(draw, k .. "core" .. i, a, hand, bend, t * 8, 0.42 * size, white, power)
			for j = 1, if low then 2 else 4 do
				local q = (j / 4 + t * i * 0.47) % 1
				local pos = a:Lerp(hand, q) + bend * sin(q * math.pi)
				sprite(3, pos, 21 * size, 12 * size, (loop + i * j * 0.11) % 1, power, 26 * i * cos(q * math.pi))
				tine(facet, k .. "key" .. i .. j, pos - x * 3, pos + x * 3, 1.2 * size, white, power)
			end
		end
		sprite(3, center, 37 * size, 22 * size, loop, power, 9 * cos(t * 4))
		sprite(1, hand, 19 * size, 17 * size, 1 - loop, power, 90 * t)
	else
		for i = -1, 1, 2 do
			local palm = if i == 1 then hand else l
			local shoulder = head + x * i * 17 * size - u * 4
			bow(draw, k .. "lift" .. i, palm, apex, x * i * 8 * size + u * 6, t * 6, 1.2 * size, honey, power)
			local foot = shoulder - u * 11 + x * i * 2
			local rib = shoulder + x * i * 4
			local top = apex + x * i * 6
			spark(draw, k .. "spireBase" .. i, foot, rib, d * 3, t, 1.34 * size, honey, power, 9)
			spark(draw, k .. "spireArc" .. i, rib, top, u * 3, t, 1.19 * size, white, power, 9)
			sprite(2, shoulder, 24 * size, 39 * size, (loop + 0.23 * i) % 1, power, 14 * i)
			sprite(2, shoulder - x * i * 7, 17 * size, 26 * size, 1 - loop, power, -33 * i)
			sprite(1, rib, 24 * size, 22 * size, loop, power * 0.88, i * t * 48)
			bow(draw, k .. "column" .. i, foot, apex, x * i * 6 + u * 11, t * 9, 1.4 * size, honey, power)
			bow(draw, k .. "streak" .. i, foot, apex, x * i * 6 + u * 11, t * 9, 0.5 * size, white, power)
			tine(facet, k .. "rib" .. i, foot, rib, 1.76 * size, honey, power)
			spark(draw, k .. "roots" .. i, palm, shoulder, d * 2, t, 0.72 * size, white, power, 7)
		end
		for i = 0, 6 do
			local offset = (i - 3) / 3
			local base = head + x * offset * 4 + u * 2
			local peak = apex + x * offset * 21 * size + u * size * (11 - 7 * math.abs(offset)) + d * (4 * sin(i + t))
			spark(draw, k .. "spire" .. i, base, peak, x * 2, t + i, 1.14 * size, honey, power, 7)
			sprite(2, peak:Lerp(base, 0.3), 16 * size, 26 * size, (loop + i / 7) % 1, power, offset * 47)
			tine(facet, k .. "point" .. i, peak - u * 6, peak + u * 3, 1.52 * size, white, power)
		end
		ring(draw, k .. "band", apex, d, x, 20 * size, -8, t * 3, 0.76 * size, white, power, 24, 3)
		sprite(3, apex, 35 * size, 24 * size, 1 - loop, power)
	end
end

-- The perimeter and interior light together. Motion after that instant is entirely cosmetic.
function Storm.release(fx, t, low, facet, draw)
	flashes = settings.ReduceFlashes()
	local k = fx.id .. "g"
	local mode = modes[fx.cast.move]
	local q = sat(t / fx.duration)
	local fade = (1 - q) ^ 1.18
	local impact = 1 - sat(t / 0.38)
	local o = fx.c + u * 0.23
	local d, x = fx.d, fx.r
	local r = fx.outer - 0.55
	local socket = fx.socket
	if mode == 2 then
		local w = math.max(0.55, fx.w * 0.5 - 0.42)
		local len = math.max(0.8, fx.l - 0.36)
		local last = o + d * len
		for i = -1, 1, 2 do
			line(draw, k .. "rail" .. i, o + x * i * w, last + x * i * w, 0.65, honey, fade)
		end
		line(draw, k .. "strike", o, last, 2 * w, honey, impact * 0.64)
		line(draw, k .. "cap", last - x * w, last + x * w, 0.64, white, fade)
		local function plane(at)
			local f = 1 - (1 - sat(at / 0.86)) ^ 2
			return o + d * (len * f) + u * (6 + 2 * sin(f * math.pi))
		end
		local front = plane(t)
		local old = plane(t - 0.13)
		local wall = 1 - sat((t - 0.61) / 0.58)
		line(draw, k .. "start", socket, front, 5.4, white, impact)
		sprite(3, front, w * 3.2, 32, t / 0.91, wall)
		for i = -1, 1, 2 do
			local edge = front + x * i * w
			line(draw, k .. "spine" .. i, socket, edge, 2.1, honey, impact)
			sprite(1, edge + u * 4, 20, 23, sat(t / 0.86), wall, 25 * i)
		end
		sprite(3, old, w * 2.7, 18, 1 - sat(t / 0.87), wall * 0.84, -6)
		for i = -1, 1, 2 do
			local a = front + x * i * w
			local b = front - x * i * w
			tine(facet, k .. "blade" .. i, a + u * i * 2, b + u * i * 2, 2.4, if i == 1 then white else honey, wall)
			spark(draw, k .. "zip" .. i, a, b, u * 2, t * 3, 1.1, white, wall, 9)
			local prev = front
			for j = 1, 10 do
				local f = j / 10
				local pt = plane(t - 0.58 * f) + x * (w * i * f * cos(9 * f - 6 * t)) + u * (i * 4 * sin(9 * f - 6 * t))
				line(draw, k .. "braid" .. i .. "/" .. j, prev, pt, 1.23 - f, if i == 1 then honey else blue, fade)
				prev = pt
			end
		end
		for i = -2, 2 do
			local tip = front + x * (w * i * 0.43)
			tine(facet, k .. "tooth" .. i, tip - u * 4, tip + u * (9 + 2 * cos(i)), 1.7, honey, wall)
			if not low or i % 2 == 0 then
				sprite(2, tip + u * 2, 16, 31, (t * 0.96 + i * 0.23) % 1, wall, 13 * i)
			end
		end
		for i = 1, if low then 4 else 7 do
			local f = i / (if low then 4 else 7)
			local pos = o + d * len * f + u * (3 + 6 * q)
			sprite(3, pos, w * 2.24, 13, sat(q + 0.23 * f), fade * 0.86, 4 * sin(11 * f))
			if not low then
				sprite(4, pos, 14, 16, sat(q * 1.4), fade * 0.69)
			end
		end
		return
	end
	ring(draw, k .. "print", o, d, x, r, 0.1, 0, 0.56, honey, fade, 32)
	for i = 1, 16 do
		local a = tau * i / 16
		line(draw, k .. "fill" .. i, o, o + (x * sin(a) + d * cos(a)) * r, 0.36 * r, honey, impact * 0.5, 0.1 * r)
	end
	if mode == 1 then
		-- Exactly one connected shaft. No renewed peak, flicker loop, pulse or vertical return.
		local intensity = 1 - sat(t / 0.57) ^ 1.22
		local v0 = o + u * 39
		local mid = o + u * 20 + x * 2
		local kink = o + u * 16 - x * 1.7
		local core = o + u * 0.4
		line(draw, k .. "trigger", socket, mid, 1.88, white, intensity)
		sprite(2, o + u * 18, 43, 54, sat(t / 0.57), intensity)
		for side = -1, 1, 2 do
			local branch = mid + x * side * 7 + u * 6
			local endpt = kink + x * side * 5 - u * 6
			sprite(2, branch, 22, 31, sat(t / 0.57), intensity, side * 26)
			sprite(2, endpt, 20, 24, sat(t / 0.57), intensity, -side * 31)
			spark(draw, k .. "flare" .. side, branch, mid, d * 4, 0, 1.42, white, intensity, 6)
			spark(draw, k .. "barb" .. side, mid, endpt, x * 3, 0, 1.36, honey, intensity, 7)
			spark(draw, k .. "fuse" .. side, endpt, core, d * 2, 0, 0.88, white, intensity, 6)
		end
		sprite(1, v0 - u * 4, 31, 20, sat(t / 0.54), intensity)
		local last = v0
		for i, b in { mid, kink, core } do
			tine(facet, k .. "bolt" .. i, last, b, 6.7 * intensity + 0.1, honey, intensity)
			line(draw, k .. "shaft" .. i, last, b, 3.27 * intensity, white, intensity)
			last = b
		end
		sprite(4, o + u * 5, 38, 28, sat(t / 0.91), 1 - q)
		local reach = r * (1 - sat(t / 0.84) ^ 1.3)
		for i = 1, if low then 7 else 12 do
			local a = tau * i / (if low then 7 else 12)
			local vec = x * cos(a) + d * sin(a)
			local tip = o + vec * reach + u * 0.39
			local branch = o + vec * reach * 0.52 + u * (3 * fade)
			spark(draw, k .. "root" .. i, core, tip, vec:Cross(u) * 1.67, 0, 1.32 * fade, honey, fade, 6)
			tine(facet, k .. "cut" .. i, branch, tip, 1.6 * fade, white, fade)
			if not low or i % 2 == 0 then
				sprite(4, tip + u * (1 + 5 * q), 12, 10, sat(0.14 + t / 0.86), fade * 0.84)
			end
		end
	else
		local bloom = 1 - (1 - sat(t / 0.57)) ^ 2
		local radius = r * (0.24 + 0.76 * bloom)
		local spin = t * 1.92
		local height = fade * (10 + 15 * bloom)
		local n = if low then 8 else 12
		ring(draw, k .. "tiara", o, d, x, radius, height * 0.5, spin, 1.14, honey, fade, 32, 2 * fade)
		ring(draw, k .. "wake", o, d, x, radius * 0.84, height * 0.37, -spin, 0.65, white, fade, 24, 1.7 * fade)
		sprite(4, o + u * 10, 47, 36, sat(q * 1.37), fade)
		ring(draw, k .. "sash", o, d, x, radius, height * 0.78, -spin, 1.15, white, fade, 28, 3 * fade)
		for i = 1, n do
			local a = spin + tau * i / n
			local v1 = d * cos(a) + x * sin(a)
			local v2 = d * cos(a + 0.28) + x * sin(a + 0.28)
			local heel = o + v1 * radius
			local tip = o + v2 * radius + u * (height * (if i % 2 == 0 then 1.52 else 0.96) + 2 * q)
			local prev = math.max(0, t - 0.12)
			local b = prev * 1.92 + tau * i / n
			local prior = o + (d * cos(b) + x * sin(b)) * r * (1 - 0.76 * (1 - sat(prev / 0.57)) ^ 2)
			tine(facet, k .. "prong" .. i, heel, tip, 3.12 * fade, honey, fade)
			spark(draw, k .. "arc" .. i, heel, tip, v1:Cross(u) * 2, t * 2, 1.36 * fade, white, fade, 7)
			line(draw, k .. "after" .. i, heel + u * 3, prior + u * 3, 0.92, fire, fade)
			line(draw, k .. "drop" .. i, o + u * 2, heel, 0.69, white, impact)
			sprite(2, heel:Lerp(tip, 0.57), 22, math.max(5, height * 1.85), sat(q * 1.46), fade, 15 * sin(a))
			if i % 2 == 0 then
				sprite(3, heel + u * 4, 27, 13, sat(q * 1.36), fade * 0.91, -8)
			end
			sprite(4, tip + u * 8 * q, 15, 19, sat(0.28 + q * 0.72), fade)
		end
	end
	for i = 1, if low then 6 else 12 do
		local a = i * 2.4
		local pt = o + (d * cos(a) + x * sin(a)) * r * (0.25 + 0.68 * (i % 4) / 3) + u * (1 + q * (5 + i % 5))
		tine(facet, k .. "ash" .. i, pt, pt + u * 0.67 + x * 0.28, 0.27, fire, fade)
	end
end
return Storm
