-- Floor 12. Baked Niagara sprites and pooled mesh segments with curved meridians.
local Vapor = {}
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local up, tau = Vector3.yAxis, 2 * math.pi
local player = game.Players.LocalPlayer
local service = game:GetService("AssetService")
local Settings = require(script.Parent.Parent.feedback.Settings)
local published = require(script.Parent:WaitForChild("EnemyCastFxSheets"))
local fallback =
	{ published.greenJet.crest, published.cloudSettle.crest, published.greenJet.impact, published.spikeCrown.impact }
local folder = Instance.new("Folder")
folder.Name = "PurgeVapor"
folder.Parent = workspace
local images, pivots, pool = {}, {}, {}
local used, loading = 0, false
local function sat(x)
	return math.clamp(x, 0, 1)
end
local white = Color3.new(1, 1, 1)
local lime, aqua, gold, ink =
	Color3.fromHex("A9FF17"), Color3.fromHex("34FFD3"), Color3.fromHex("FFC728"), Color3.fromHex("102A43")
local modes =
	{ ["PurgeOverseer.FilterPurge"] = 1, ["PurgeOverseer.SettlingCloud"] = 2, ["PurgeOverseer.PressureDome"] = 3 }
function Vapor.owns(key)
	return modes[key]
end
function Vapor.retired(cast)
	if cast.enemyId == "Preview" then
		return false
	end
	local m = cast.model
	if
		m
		and (
			not m.Parent
			or m:GetAttribute("EnemyDefeated")
			or (cast.generation and m:GetAttribute("EnemyGeneration") ~= cast.generation)
		)
	then
		return true
	end
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return not h or h.Health <= 0 or not player:GetAttribute("TowerAttempt")
end

local function warm()
	if loading then
		return
	end
	loading = true

	task.spawn(function()
		local enc = game:GetService("EncodingService")
		local image = service:CreateEditableImage({ Size = Vector2.new(768, 768) })
		for n, name in { "PurgeCoil", "PurgeBillow", "PurgeRain", "PurgeSurge" } do
			local ok, err = pcall(function()
				local data = require(script.Parent:WaitForChild(name))
				local pixels =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
				local raw = buffer.create(384 * 384 * 4)
				for i = 0, 384 * 384 - 1 do
					local index = buffer.readu8(pixels, 1024 + i)
					buffer.writeu32(raw, i * 4, buffer.readu32(pixels, index * 4))
				end
				assert(image, "Purge atlas budget")
				image:WritePixelsBuffer(
					Vector2.new((n - 1) % 2 * 384, math.floor((n - 1) / 2) * 384),
					Vector2.new(384, 384),
					raw
				)
				images[n] = image
			end)
			folder:SetAttribute("Sheet" .. n, if ok then true else tostring(err))
		end
	end)
end
-- Reserve the four takes in one image alongside the other combat sheets before room lighting allocates.
warm()
local light
local function illuminate(pos, color, energy, range)
	if Settings.ReduceFlashes() or energy <= 0.02 then
		return
	end
	if not light then
		light = Instance.new("Attachment")
		light.Name = "VaporGlow"
		local lamp = Instance.new("PointLight")
		lamp.Shadows = false
		lamp.Parent = light
	end
	light.Parent = workspace.Terrain
	light.WorldPosition = pos
	local lamp = light.PointLight
	lamp.Color = color
	lamp.Range = range
	lamp.Brightness = energy * (if Settings.Reduced() then 0.46 else 1)
end
function Vapor.begin()
	if light then
		light.Parent = nil
	end
	used = 0
	for _, list in pool do
		list.n = 0
	end
end
local function get(kind)
	local list = pool[kind]
	if not list then
		list = { n = 0 }
		pool[kind] = list
	end
	list.n += 1
	local item = list[list.n]
	if item and kind ~= 0 and images[kind] and item.Sheet.ImageRectSize.X ~= 96 then
		item.Sheet.ImageContent = Content.fromObject(images[kind])
		item.Sheet.ImageRectSize = Vector2.new(96, 96)
	end
	if not item then
		do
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
	item.Parent = folder
	used += 1
	return item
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
	local sheetIndex = if tile == 96 then index - 1 else 0
	sheet.ImageRectOffset = Vector2.new(
		sheetIndex % 2 * 384 + cell % 4 * tile,
		math.floor(sheetIndex / 2) * 384 + math.floor(cell / 4) * tile
	)
	sheet.Rotation = angle or 0
	sheet.ImageColor3 = tint or white
	sheet.ImageTransparency = 1 - sat(opacity * nearFade * (if Settings.ReduceFlashes() then 0.66 else 1))
end

local function curl(draw, key, frame, radius, turn, rise, width, color, alpha)
	local function point(a, h)
		local f = frame * rot(0, a, 0)
		return f.Position + f.LookVector * radius + frame.UpVector * h, -f.RightVector
	end
	local p, t = point(turn, 0)
	local q, u = point(turn + 2.22, rise)
	local k = radius * 0.832
	draw(key, p, q, t, u, frame.UpVector, k, k, width * 0.035, width, color, alpha, true)
	draw(key .. "gold", p, q, t, u, frame.UpVector, k, k, 0.03, width * 0.23, white, alpha * 0.89, true)
end

local function ray(draw, key, start, finish, width, color, alpha)
	local d = finish - start
	if d.Magnitude < 0.05 then
		return
	end
	draw(key, start, finish, d, d, up, 0, 0, width, 0.04, color, alpha, true)
end

-- Assemble curved ribs from the existing authored mesh stock. No new EditableMesh allocation.
local function vane(facet, key, frame, size, color, alpha)
	if alpha < 0.012 then
		return
	end
	facet(key, frame, size, color, alpha)
end
local function shield(facet, key, frame, r, h, spin, alpha, col)
	local segments = if Settings.Reduced() then 3 else 4
	for j = 1, 8 do
		local base = frame * rot(0, j * tau / 8 + spin, 0)
		for i = 1, segments do
			local a = math.pi * 0.5 * (i - 0.5) / segments
			local radius = r * math.cos(a)
			local at = base * cf(0, h * math.sin(a), -radius) * rot(a, 0, 0.085)
			local width = radius * (if j % 2 == 0 then 0.72 else 0.93)
			local tall = math.pi * 0.5 * h / segments
			vane(
				facet,
				key .. j .. "_" .. i,
				at,
				v(width, tall * 1.54, r * 0.116),
				if j % 2 == 1 then col else white,
				alpha * 1.28
			)
		end
	end
end
local function hose(draw, k, tank, mask, hand, p, alpha)
	local axis = hand - tank
	local slack = axis.Magnitude * 0.52
	local side = axis:Cross(up)
	if side.Magnitude < 0.01 then
		return
	end
	side = side.Unit
	draw(
		k .. "hose",
		tank,
		hand,
		side + up * 0.18,
		-side + up * 0.5,
		up,
		slack,
		slack,
		0.71,
		0.55,
		ink,
		0.91 * alpha,
		true
	)
	draw(k .. "hose2", tank, hand, side + up * 0.18, -side + up * 0.5, up, slack, slack, 0.21, 0.15, lime, alpha, true)
	draw(k .. "mask", tank, mask, side + up, -side - up * 0.2, up, 6, 5, 0.27, 0.41, aqua, 0.9 * alpha, true)
	local t = p % 1
	local u = 1 - t
	local pos = tank * u ^ 3
		+ (tank + (side + up * 0.18).Unit * slack) * 3 * t * u ^ 2
		+ (hand - (-side + up * 0.5).Unit * slack) * 3 * u * t * t
		+ hand * t ^ 3
	sprite(2, pos, 4.6, 4.6, t, alpha * 0.86, 270 * t)
end
local hardware = setmetatable({}, { __mode = "k" })
local function fittings(m, hand, aim)
	local head = m and m:FindFirstChild("Head")
	local torso = m and m:FindFirstChild("UpperTorso")
	local tank = if torso
		then torso.CFrame:PointToWorldSpace(v(torso.Size.X * 0.32, torso.Size.Y * 0.49, torso.Size.Z * 1.04))
		else hand - aim * 7
	local mask = if head
		then head.CFrame:PointToWorldSpace(v(0, -head.Size.Y * 0.15, -head.Size.Z * 1.06))
		else hand + up * 4
	if m then
		local fit = hardware[m]
		if not fit then
			fit = {}
			for _, accessory in m:GetChildren() do
				if accessory:IsA("Accessory") then
					local body = accessory:FindFirstChild("Handle")
					if body and body:FindFirstChild("BodyBackAttachment") then
						fit.tank = body
					end
				end
			end
			hardware[m] = fit
		end
		if fit.tank and fit.tank.Parent then
			local body = fit.tank
			tank = body.CFrame:PointToWorldSpace(v(body.Size.X * 0.32, body.Size.Y * 0.35, 0))
		end
	end
	return tank, mask
end
local function intake(k, tank, mask, hand, t, a, draw)
	hose(draw, k, tank, mask, hand, t, a)
	sprite(1, tank, 7, 7, t % 1, a * 0.88, -t * 120)
	local phase = t % 1
	local width = 1.5 + 5.5 * (1 - phase)
	sprite(2, mask + up * 1.3 * (1 - phase), width, width, phase, math.sin(phase * math.pi) * a * 0.89, phase * 92)
end
function Vapor.finish(now, _low, draw)
	if player:GetAttribute("TowerFloor") == 12 then
		for _, m in game.CollectionService:GetTagged("PurgeSleeper") do
			if
				m:IsDescendantOf(workspace)
				and (player:GetAttribute("TowerStage") == "Sleep" or player:GetAttribute("TowerStage") == "Waking")
			then
				local h = m:FindFirstChild("RightHand")
				if h and h.Transparency < 0.9 then
					local elapsed = now - (m:GetAttribute("PressureStart") or now)
					local waking = m:GetAttribute("PressureWake")
					local tank, mask = fittings(m, h.Position, h.CFrame.LookVector)
					intake(
						"sleep",
						tank,
						mask,
						h.Position,
						elapsed * (if waking then 1.58 else 0.455),
						if waking then 1 else 0.58,
						draw
					)
				end
			end
		end
	end
	for kind, list in pool do
		for i = #list, list.n + 1, -1 do
			local obj = list[i]
			if obj.Parent then
				obj.Parent = nil
				if kind ~= 0 then
					obj.Adornee = nil
					pivots[obj].Parent = nil
				end
			end
		end
	end
	if folder:GetAttribute("Active") ~= used then
		folder:SetAttribute("Active", used)
	end
end

local function puff(p, w, h, t, a, angle, tint)
	sprite(2, p, w, h, t % 1, a, angle, tint)
end
local function flow(draw, k, a, b, w, col, alpha)
	local d = b - a
	if d.Magnitude < 0.05 then
		return
	end
	draw(k, a, b, d, d, up, 0, 0, w, w * 0.83, col, alpha, true)
end
local function crown(draw, k, p, r, turn, height, w, col, a, count)
	for i = 1, count do
		curl(draw, k .. i, cf(p), r, turn + tau * i / count, height, w, col, a)
	end
end
local function perimeter(draw, k, p, r, t, col, alpha)
	for j = 1, 8 do
		local a = (j - 1) * tau / 8
		local b = j * tau / 8
		local s = p + v(math.sin(a), 0, math.cos(a)) * r
		local e = p + v(math.sin(b), 0, math.cos(b)) * r
		local m, n = v(math.cos(a), 0, -math.sin(a)), v(math.cos(b), 0, -math.sin(b))
		draw(k .. j, s, e, m, n, up, 0.265 * r, 0.265 * r, t, t, col, alpha, true)
	end
end

-- Thin the near layer so the arm and the dark mask stay visible under the cloud.
local function facing(center, point)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	return 0.23 + 0.77 * sat(((point - center):Dot(cam.CFrame.LookVector) + 5) * 0.18)
end
function Vapor.wind(cast, fp, hand, p, aim, low, facet, draw)
	local n = modes[cast.move]
	local k = cast.key .. "v"
	local t = math.max(cast.draft or 0, p)
	cast.draft = t
	local a = sat(t * 4)
	local load = math.sin(math.min(1, t * 1.87) * math.pi * 0.5)
	local tank, mask = fittings(cast.model, hand, aim)
	local pulse = 0.5 - 0.5 * math.cos(t * tau * 3)
	local origin = fp and fp.origin or hand + aim * 12 - up * 11
	local q = sat((t - 0.84) / 0.16)
	local r = fp and fp.radius or 18
	intake(k, tank, mask, hand, t * 3, a, draw)
	if n == 1 then
		-- Counter-rotating helices wrap the loaded arm, then cinch onto the nozzle.
		local radius = (3 + 11 * load + pulse * 1.65) * (1 - 0.44 * q)
		local axis = CFrame.lookAlong(hand, aim) * rot(-math.pi * 0.5, 0, 0)
		illuminate(hand, lime, 2.15 + 2.36 * pulse, 28)
		sprite(1, hand, radius * 2.34, radius * 2.34, (t * 2) % 1, 0.92 * a, 480 * t)
		sprite(1, mask, 8 + pulse * 6, 8 + pulse * 6, (t * 3) % 1, 0.71 * a, -320 * t)
		for i = 1, if low then 5 else 9 do
			local f = axis * rot(0, 6 * math.pi * t + i * 2.34, 0)
			local offset = f.LookVector * (radius * (0.56 + 0.055 * i))
			local center = tank:Lerp(hand, 0.24 + i * 0.081)
			puff(
				center + offset,
				6 + load * 5,
				6 + load * 4,
				t * 2 + i * 0.29,
				a * 0.57 * facing(center, center + offset),
				24 * i + 200 * t,
				lime
			)
			if i <= 4 then
				curl(
					draw,
					k .. "wrap" .. i,
					f + center - hand,
					radius * (0.58 + i * 0.08),
					-t * 24 + i * 0.64,
					7.5,
					2.52,
					lime,
					a * 0.95
				)
			end
		end
		crown(draw, k .. "turbine", hand - up * 1.5, radius * 0.89, -t * 14, 5, 1.62, white, a * 0.94, 3)
		for i = 1, 4 do
			local b = axis * rot(0, -t * 7 + i * tau / 4, 0)
			vane(
				facet,
				k .. "c" .. i,
				b * cf(0, 0, -radius * 0.81),
				v(radius * 0.65, 5 + 3 * load, 2.4),
				lime,
				a * 0.54
			)
		end
	elseif n == 2 then
		-- A feed from the backpack to the turned palm, with an elevated, planted canopy.
		local top = origin + up * (23 + 5 * load - 11 * q)
		local size = (8 + 13 * load) * (1 - 0.23 * q)
		local pivot = hand + up * 1.4
		illuminate(hand, aqua, 3.6 * a, 32)
		crown(draw, k .. "palm", pivot - up * 4, size * 0.52, -t * 11, 6, 2.25, aqua, a, 3)
		sprite(1, pivot, size * 1.21, size * 1.21, (t * 2) % 1, 0.91 * a, -t * 288, aqua)
		for i = 1, if low then 4 else 7 do
			local b = tau * i / 7 - t * 6
			puff(
				pivot + v(math.cos(b) * 6, math.sin(b * 2) * 3, math.sin(b) * 6),
				size * 0.8,
				size * 0.56,
				t * 2 + i * 0.16,
				a * 0.55,
				31 * i - 88 * t
			)
		end
		for i = 1, 4 do
			local side = rot(0, t * 8 + i * tau / 4, 0).LookVector
			draw(
				k .. "feed" .. i,
				hand,
				top,
				side + up * 0.84,
				side - up * 0.15,
				up,
				11,
				9,
				1.38,
				0.25,
				aqua,
				a * 0.86,
				true
			)
			puff(hand:Lerp(top, (t * 2 + i * 0.25) % 1) + side * 2, 8, 7, t + i * 0.16, a * 0.5, 50 * i, aqua)
		end
		local gain = sat((t - 0.23) * 3)
		local width = r * (0.24 + 0.65 * gain)
		for i = 1, if low then 6 else 10 do
			local b = tau * i / (if low then 6 else 10) + t * 3
			local x = top + v(math.cos(b) * width * 0.68, math.sin(3 * b) * 2, math.sin(b) * width * 0.68)
			puff(x, width * 1.34, width * 0.82, t * 1.5 + i * 0.29, 0.87 * gain * facing(top, x), 22 * math.sin(b))
		end
		crown(draw, k .. "cloud", top - up * 3, width, t * -7, 3, 1.95, aqua, gain * 0.92, 3)
		sprite(3, top - up * (2 + 5 * q), width * 1.5, 4 + 10 * q, t % 1, 0.6 * gain)
	else
		local radius = (7 + 13 * load) * (1 - 0.29 * q)
		local center = tank - up * (radius * 0.51)
		illuminate(hand, gold, 3.2 * a, 34)
		shield(facet, k, cf(center), radius, radius * 1.15, t * 2, a * 0.205, gold)
		sprite(1, tank, radius * 1.62, radius * 1.62, (t * 2) % 1, a * 0.78, -240 * t, gold)
		crown(draw, k .. "outer", center + up * 3, radius, -t * 7, 6, 2.54, gold, 0.86 * a, 4)
		crown(draw, k .. "inner", tank, radius * 0.74, t * 9, 3, 1.41, lime, 0.87 * a, 3)
		for i = 1, if low then 7 else 12 do
			local b = tau * i / (if low then 7 else 12) + t * 3.5
			local at = tank + v(math.cos(b) * radius * 0.8, math.sin(b * 3) * 4, math.sin(b) * radius * 0.8)
			puff(at, 14, 11, t * 1.73 + i * 0.13, 0.57 * a * facing(tank, at), math.deg(b), gold)
			if i <= 4 then
				local dst = tank + up * (radius * 0.56)
				draw(
					k .. "loop" .. i,
					at,
					dst,
					up,
					dst - at,
					aim,
					radius * 0.71,
					radius * 0.5,
					1.6,
					0.15,
					gold,
					a * 0.93,
					true
				)
			end
		end
		flow(draw, k .. "hand", hand, tank, 1.85, gold, a)
	end
end
-- Only called for a server Impact. The first flash spans the complete accepted shape.
-- The moving head and the sampled wake are visual follow-through.
function Vapor.release(fx, t, low, facet, draw, live)
	local n = modes[fx.cast.move]
	local k = fx.id .. "purge"
	local c, d, r = fx.c, fx.d, fx.outer
	local u = sat(t / fx.duration)
	local decay = 1 - sat((u - 0.31) / 0.64)
	local flash = 1 - sat(t / 0.23)
	local hand = fx.socket
	if n == 1 then
		local nozzle = live or hand
		illuminate(nozzle, lime, 4.5 * decay, 32)
		local endPos = c + d * fx.l + up * 4.8
		local w = fx.w
		local g = 1 - (1 - sat(t / 0.65)) ^ 2
		local head = hand:Lerp(endPos, g)
		local frame = CFrame.lookAlong(head, d) * rot(-math.pi / 2, 0, 0)
		local fade = decay * decay
		flow(draw, k .. "jet", nozzle, endPos, w * 0.63, lime, 0.47 * fade)
		flow(draw, k .. "hot", nozzle, endPos, w * 0.3, white, fade)
		-- Low momentary contact, both rails and a transverse end stroke.
		for j = -1, 1 do
			local a = c + up * 0.6 + fx.r * ((w * 0.5 - 0.25) * j)
			flow(
				draw,
				k .. "rail" .. j,
				a,
				a + d * fx.l,
				if j == 0 then w * 0.86 else 0.47,
				lime,
				flash * (if j == 0 then 0.23 else 0.93)
			)
		end
		local far = c + d * fx.l + up * 0.51
		flow(draw, k .. "cap", far - fx.r * w * 0.5, far + fx.r * w * 0.5, 0.56, white, flash)
		sprite(1, nozzle, w * 0.87, w * 0.87, (t * 3) % 1, 0.84 * fade, t * 270)
		local steps = if low then 7 else 12
		for i = 1, steps do
			local j = (i - 0.5) / steps
			local a = nozzle:Lerp(endPos, j)
			local spin = t * 14 - j * 11
			puff(
				a + fx.r * math.cos(spin) * w * 0.26 + up * math.sin(spin) * 2,
				w * 0.84,
				w * 0.57,
				t * 2 - j,
				0.57 * fade,
				math.deg(spin)
			)
			if not low or i % 2 == 0 then
				puff(
					a - fx.r * math.cos(spin) * w * 0.25,
					w * 0.79,
					w * 0.83,
					t * 1.7 + j,
					0.38 * fade,
					-math.deg(spin),
					lime
				)
			end
		end
		local rr = w * 0.48
		sprite(4, head, w * 1.72, w * 1.72, sat(t / 0.92), decay, 155 * t)
		for i = 1, 6 do
			local b = frame * rot(0, t * 5 + i * tau / 6, 0)
			vane(
				facet,
				k .. i,
				b * cf(0, 0, -rr * 0.86),
				v(rr * 0.71, rr * 0.74, rr * 0.48),
				if i % 2 == 1 then lime else white,
				0.7 * decay
			)
			if i <= 3 then
				curl(draw, k .. "front" .. i, frame, rr, t * 8 + i * tau / 3, -5, 2.55, lime, 0.96 * decay)
			end
		end
		local old = fx.purgeHead or hand
		fx.purgeHead = head
		puff(old + up * 2, w * 1.25, w, t * 2, decay * 0.59, -t * 195)
		for i = 1, if low then 3 else 6 do
			local sign = if i % 2 == 0 then 1 else -1
			local at = old + fx.r * (rr * sign * 0.76) + up * (i * 1.72)
			ray(
				draw,
				k .. "tear" .. i,
				at,
				at - d * (5 + 1.28 * i) + up * (math.sin(i + t * 6) * 5),
				1.3,
				lime,
				decay * 0.91
			)
		end
	elseif n == 2 then
		-- The rain cuts off after the impulse. Spent vapour is pulled upwards.
		local drop = 1 - sat(t / 0.32)
		illuminate(c + up * 9, aqua, 3.85 * drop, 32)
		local lift = sat((t - 0.03) / 0.99)
		local high = c + up * (16 + lift * 18)
		local jmax = if low then 7 else 11
		perimeter(draw, k .. "hit", c + up * 0.35, r, 0.57, aqua, flash)
		sprite(4, c + up * 3, r * 2.1, r * 0.72, t / 0.42, drop, 0, aqua)
		for j = 1, jmax do
			local b = tau * j / jmax
			local side = v(math.cos(b), 0, math.sin(b))
			local point = c + side * (r * 0.7)
			local stream = point + up * (8 + 10 * lift)
			sprite(3, stream, r * 0.87, 17 + 3 * drop, (t * 2.8 + j * 0.14) % 1, drop * 0.72 * facing(c, point), 0)
			local lip = c + side * (r * 0.88) + up * (3 + lift * 19)
			vane(
				facet,
				k .. j,
				CFrame.lookAlong(lip, -side) * rot(math.pi, 0, 0),
				v(r * 0.34, 5 + 7 * drop, 3.4),
				if j % 2 == 0 then white else aqua,
				drop * 0.64
			)
			flow(draw, k .. "down" .. j, high + side * r * 0.42, point + up * 0.32, 1.22, aqua, drop)
			local pull = point:Lerp(high, lift)
				+ side * math.sin(lift * math.pi) * 4
				+ up * (3 + 3 * math.sin(j * 4 + 2 * t))
			puff(
				pull,
				r * 0.78,
				r * (0.5 + lift),
				j * 0.23 + t,
				decay * 0.63 * facing(c, point),
				j * 38 - 210 * lift,
				aqua
			)
			if lift > 0 then
				draw(
					k .. "up" .. j,
					pull,
					high,
					up + side * 0.65,
					-side,
					up,
					9,
					4,
					0.86,
					0.14,
					aqua,
					0.72 * decay,
					true
				)
			end
		end
		sprite(3, c + up * 8, r * 0.87, 17, t * 2, 0.92 * drop)
		puff(high, r * 1.62, r, t, 0.89 * decay, t * 66)
		crown(draw, k .. "updraft", high, r * (0.75 - 0.54 * lift), t * 7, 4, 1.77, aqua, decay, 3)
		sprite(4, hand, 17, 17, t / 0.45, drop, 0, aqua)
	else
		-- The transient footprint arrives first. A hollow shell spreads, rolls up and opens.
		local g = 1 - (1 - sat(t / 0.73)) ^ 2
		illuminate(c + up * 9, gold, 3.9 * decay, 37)
		local rise = sat((t - 0.58) / 0.93)
		local radius = (0.26 + 0.74 * g) * r
		local at = c + up * (0.62 + rise ^ 2 * 24)
		local h = radius * 0.97
		local front = radius * (1 - 0.38 * rise)
		local previous = fx.prevRadius or radius * 0.76
		fx.prevRadius = front
		perimeter(draw, k .. "pulse", c + up * 0.48, r, 0.93, gold, flash)
		perimeter(draw, k .. "rim", at, front, 1.58, gold, decay)
		perimeter(draw, k .. "hot", at + up * 0.86, front * 0.991, 0.33, white, decay)
		shield(facet, k, cf(at), front, h, t * 1.69, 0.235 * decay, gold)
		for j = 1, if low then 8 else 12 do
			local b = tau * j / (if low then 8 else 12) + t * 0.73
			local side = v(math.cos(b), 0, math.sin(b))
			local pos = at + side * front
			local apex = at + up * h
			draw(
				k .. "arch" .. j,
				pos,
				apex,
				up,
				-side,
				side:Cross(up),
				h * 0.53,
				front * 0.58,
				1.28,
				0.12,
				gold,
				0.92 * decay,
				true
			)
			local wake = at + side * (previous * 0.87) + up * (4 + 3 * math.sin(b * 3 + t * 6) + rise * 5)
			puff(wake, r * 0.73, r * 0.66, j * 0.18 + t * 1.6, 0.72 * decay * facing(c, wake), t * 285 + j * 17, gold)
			if not low or j % 2 == 1 then
				sprite(4, pos + up * 2, r * 0.68, r * 0.86, sat(t / 0.94), 0.94 * decay, t * 125)
			end
		end
		crown(draw, k .. "curl", at + up * 3, front * 0.91, -t * 5, 7, 2.07, lime, decay, 4)
		sprite(4, at + up * h * 0.78, r * 1.57, r * 1.64, sat(t / 1.43), decay)
		puff(at + up * h, r * 0.95, r * 0.86, t * 1.1, decay * 0.84, t * -163, gold)
	end
end
return Vapor
