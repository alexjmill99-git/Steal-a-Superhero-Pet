--!nonstrict
-- Relay Marshal only. In-memory 4x4 UE Niagara takes. The shared enemy
-- renderer still owns the accepted clock, mesh pools, ribbons and hit sounds.
local M = {}
local V, A, C = Vector3.new, CFrame.Angles, CFrame.new
local U, tau = Vector3.yAxis, math.pi * 2
local rgb = Color3.fromHex
local red, ivory, brass, dark, hot = rgb("FF3224"), rgb("FFF7CB"), rgb("FFAE22"), rgb("81142C"), rgb("FFEE82")
local modes = { ["RelayMarshal.SemaphoreLane"] = 1, ["RelayMarshal.ShutterFlash"] = 2, ["RelayMarshal.RallyDisc"] = 3 }
function M.Kind(cast)
	return cast.guardian and modes[cast.move]
end
local function sat(v)
	return math.clamp(v, 0, 1)
end
local function curve(t)
	t = sat(t)
	return t * t * (3 - 2 * t)
end
local function roll(t)
	return 1 - (1 - sat(t)) ^ 2
end
local function blend(t, a, b)
	return curve((t - a) / (b - a))
end
local function cell(t)
	return math.clamp(math.floor(16 * t), 0, 15)
end
local folder = Instance.new("Folder")
folder.Name = "MarshalStorm"
folder.Parent = workspace
local published = require(script.Parent.EnemyCastFxSheets)
local fallback = {
	published.signalBeam.crest,
	published.lampFlash.crest,
	published.brassRipple.crest,
	published.brassRipple.impact,
	published.signalBeam.crest,
}
local images, lists = {}, {}
local run = game:GetService("RunService")
local forceFallback = false
local ready = false
local function warm()
	if ready then
		return
	end
	ready = true
	task.spawn(function()
		local service = game:GetService("AssetService")
		local enc = game:GetService("EncodingService")
		for i, name in { "Pennant", "Gate", "Dial", "Burst", "Pennant" } do
			local ok, err = pcall(function()
				local payload = require(script.Parent:WaitForChild("Signal" .. name))
				local bytes =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(payload)), Enum.CompressionAlgorithm.Zstd)
				assert(buffer.len(bytes) == 1024 + 384 * 384, "Malformed signal take")
				if i == 5 then
					-- Ivory reverse winding for the left paddle.
					for j = 0, 255 do
						local z = j * 4
						local r, g = buffer.readu8(bytes, z), buffer.readu8(bytes, z + 1)
						buffer.writeu8(bytes, z + 1, math.floor(0.87 * r + 0.13 * g))
						buffer.writeu8(bytes, z + 2, math.floor(0.56 * r + 0.42 * g))
					end
				end
				local rgba = buffer.create(384 * 384 * 4)
				for j = 0, 384 * 384 - 1 do
					buffer.writeu32(rgba, 4 * j, buffer.readu32(bytes, 4 * buffer.readu8(bytes, 1024 + j)))
				end
				local sheet = assert(service:CreateEditableImage({ Size = Vector2.new(384, 384) }))
				sheet:WritePixelsBuffer(Vector2.zero, sheet.Size, rgba)
				images[i] = sheet
			end)
			folder:SetAttribute("Sheet" .. i, if ok then true else tostring(err))
			run.Heartbeat:Wait()
		end
	end)
end

-- Upload one page per frame on arrival, ahead of the pack opening.
local player = game.Players.LocalPlayer
if player then
	local function onFloor()
		if player:GetAttribute("TowerFloor") == 4 then
			warm()
		end
	end
	player:GetAttributeChangedSignal("TowerFloor"):Connect(onFloor)
	onFloor()
end

local active, loaded, charging = 0, 0, 0
local lights = {}
function M.Reset()
	active, loaded, charging = 0, 0, 0
	for _, list in lists do
		list.n = 0
	end
	for _, a in lights do
		a.PointLight.Enabled = false
	end
end
function M.Finish()
	for _, list in lists do
		for i = list.n + 1, list.prior do
			list[i].gui.Parent = nil
			list[i].pivot.Parent = nil
		end
		list.prior = list.n
	end
	for k, a in lights do
		if not a.PointLight.Enabled then
			a:Destroy()
			lights[k] = nil
		end
	end
	if folder:GetAttribute("Active") ~= active then
		folder:SetAttribute("Active", active)
	end
	if folder:GetAttribute("Loaded") ~= loaded then
		folder:SetAttribute("Loaded", loaded)
	end
	if folder:GetAttribute("Mode") ~= charging then
		folder:SetAttribute("Mode", charging)
	end
end
local function light(key, point, tint, power, quiet)
	if quiet or power < 0.03 then
		return
	end
	local a = lights[key]
	if not a then
		a = Instance.new("Attachment")
		a.Name = "SignalLight"
		local lamp = Instance.new("PointLight")
		lamp.Range = 28
		lamp.Shadows = false
		lamp.Parent = a
		a.Parent = workspace.Terrain
		lights[key] = a
	end
	a.WorldPosition = point
	a.PointLight.Color = tint
	a.PointLight.Brightness = power
	a.PointLight.Enabled = true
end
local function sheet(index, point, w, h, phase, strength, angle, quiet)
	if strength <= 0.018 then
		return
	end
	local eye = workspace.CurrentCamera
	if not eye then
		return
	end
	local depth = (point - eye.CFrame.Position):Dot(eye.CFrame.LookVector)
	local fade = sat((depth / math.max(w, h) - 0.18) * 2.8)
	if fade < 0.018 then
		return
	end
	local list = lists[index]
	if not list then
		list = { n = 0, prior = 0 }
		lists[index] = list
	end
	list.n += 1
	local s = list[list.n]
	if not s then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Air" .. index
		gui.LightInfluence = 0
		gui.AlwaysOnTop = false
		local label = Instance.new("ImageLabel")
		label.Name = "Niagara"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Parent = gui
		local pivot = Instance.new("Attachment")
		pivot.Name = "SignalPivot"
		gui.Adornee = pivot
		s = { gui = gui, label = label, pivot = pivot }
		list[list.n] = s
	end
	local data = if forceFallback then nil else images[index]
	local tile = if data then 96 else 256
	local label = s.label
	if s.tile ~= tile then
		if data then
			label.ImageContent = Content.fromObject(data)
		else
			label.Image = fallback[index]
		end
		s.tile = tile
		label.ImageRectSize = Vector2.new(tile, tile)
	end
	if not s.pivot.Parent then
		s.pivot.Parent = workspace.Terrain
		s.gui.Parent = folder
	end
	s.pivot.WorldPosition = point
	s.gui.Size = UDim2.fromScale(w, h)
	local frame = cell(phase)
	label.ImageRectOffset = Vector2.new((frame % 4) * tile, math.floor(frame / 4) * tile)
	label.ImageTransparency = 1 - sat(strength * fade * (if quiet then 0.72 else 1))
	label.Rotation = angle
	active += 1
	if label.IsLoaded then
		loaded += 1
	end
end
-- Cubic strokes have broad trailing vanes and a fine bright hem.
local function braid(draw, key, p, q, ta, tb, bend, w, color, f)
	draw(key, p, q, ta, tb, U, bend, bend, w * 0.12, w, color, f, true)
	draw(key .. "edge", p, q, ta, tb, U, bend, bend, 0.035, 0.19 * w, ivory, 0.91 * f, true)
end
local function band(draw, key, frame, r, angle, arc, rise, w, color, f)
	local function point(t)
		local c, s = math.cos(t), math.sin(t)
		return frame.Position + (frame.RightVector * c + frame.UpVector * s) * r,
			(frame.UpVector * c - frame.RightVector * s) * math.sign(arc)
	end
	local p, a = point(angle)
	local q, b = point(angle + arc)
	braid(draw, key, p, q + frame.LookVector * rise, a, b, r * 4 / 3 * math.tan(math.abs(arc) / 4), w, color, f)
end
local function beam(draw, key, p, q, w, col, f)
	local d = q - p
	if d.Magnitude < 0.03 then
		return
	end
	draw(key, p, q, d, d, U, 0, 0, w, 0.92 * w, col, f, true)
end
local function edgeMesh(mesh, key, frame, span, color, fade)
	mesh(key, frame, V(0.11 * span, 0.82 * span, 0.19 * span), dark, fade, Enum.Material.SmoothPlastic)
	mesh(key .. "g", frame * C(0, 0.11 * span, 0), V(0.083 * span, 0.83 * span, 0.14 * span), color, fade)
end
function M.Cue(cast, k, right, aim, p, mesh, low, quiet, now, draw)
	warm()
	local model = cast.model
	if not model or not model.PrimaryPart then
		return
	end
	local paddle = model:FindFirstChild("PaddleLeft")
	local left = if paddle then paddle.Position else right
	local middle = (left + right) * 0.5
	local root = model.PrimaryPart.Position
	local x = V(-aim.Z, 0, aim.X)
	local dt = math.abs(now - cast.impactAt)
	if cast.sampleAt ~= cast.impactAt or dt < cast.error then
		cast.sampleAt = cast.impactAt
		cast.error = dt
		cast.tip = if k == 2 then middle else right
	end
	p = math.max(cast.signalPhase or 0, p)
	cast.signalPhase = p
	local time = now - (cast.lockAt or now)
	local grow = 0.08 + 0.92 * blend(p, 0, 0.43)
	local fire = blend(p, 0.849, 0.995)
	local power = grow * (0.76 + 0.24 * p)
	local base = "sema" .. cast.key
	local function wind(s)
		return (time * s) % 1
	end
	charging = k
	if k == 1 then
		-- Helical pennants counter-rotate around the chest, then collapse to the
		-- tip of the red baton. Both ends stay attached during the cross.
		local hub = (root + U * 4):Lerp(right, fire)
		local radius = (8 + 15 * grow) * (1 - 0.78 * fire)
		for _, sign in { -1, 1 } do
			local lead = sign == 1
			local focus = if lead then right else left
			local color = if lead then red else ivory
			local key = base .. sign
			local phase = sign * time * (3.7 + 0.23 * p) + sign * 1.6 - math.pi * 0.5
			local frame = CFrame.lookAlong(hub, aim) * A(math.pi * 0.26, 0, sign * 0.57)
			local rim = frame * C(radius * math.cos(phase), radius * math.sin(phase), 0)
			band(draw, key .. "b", frame, radius, phase - sign * 2.22, sign * 2.22, 0, 3.45 * grow, color, power)
			band(
				draw,
				key .. "c",
				frame,
				radius * 0.82,
				phase + sign * 1.28,
				sign * 1.7,
				-2,
				1.1 * grow,
				color,
				power * 0.7
			)
			braid(
				draw,
				key .. "d",
				rim.Position,
				focus:Lerp(right, fire),
				(frame.UpVector * math.cos(phase) - frame.RightVector * math.sin(phase)) * sign,
				aim,
				7,
				1.4 * grow,
				color,
				power
			)
			local pos = focus:Lerp(right, fire)
			sheet(
				if lead then 1 else 5,
				pos - aim * 2,
				21 * grow,
				21 * grow,
				wind(0.68 * sign),
				power * 0.59,
				phase * 28,
				quiet
			)
			sheet(
				if lead then 1 else 5,
				rim.Position,
				25 * grow,
				19 * grow,
				wind(1.1 * sign),
				power * 0.89,
				phase * 53,
				quiet
			)
			local whirl = hub + x * sign * radius * 0.58 - aim * 4.5
			sheet(
				if lead then 1 else 5,
				whirl,
				36 * grow,
				31 * grow,
				wind(0.74 * sign),
				power * 0.94,
				sign * time * 114,
				quiet
			)
			if not low then
				sheet(
					if lead then 1 else 5,
					hub - aim * 7,
					55 * grow,
					40 * grow,
					wind(0.6 * sign),
					0.56 * power,
					phase * 37,
					quiet
				)
				for j = 1, 4 do
					local a = phase - 0.35 * j * sign
					local flag = frame * A(0, 0, a) * C(radius, 0, 0)
					mesh(key .. j, flag, V(0.65, 3 + 0.37 * j, 0.8), color, power * (1 - 0.14 * j))
				end
			end
		end
		local source = right - aim * 1.1
		sheet(5, source, 10 + 8 * fire, 10 + 8 * fire, wind(-1.38), power * (0.43 + 0.54 * fire), -210 * time, quiet)
		light(1, right, red, 2.3 * power, low or quiet)
	elseif k == 2 then
		-- Two slatted planes track the forearms. Their light closes into a slit.
		local lock = blend(p, 0.915, 0.998)
		for _, sign in { -1, 1 } do
			local limb = model:FindFirstChild(if sign == 1 then "RightLowerArm" else "LeftLowerArm")
			local tool = if sign == 1 then right else left
			local wrist = if limb then limb.Position else tool
			local frame = CFrame.lookAlong(
				(wrist:Lerp(tool, 0.37) - aim * 1.3 + x * sign * 3):Lerp(middle + x * sign * 1.3, lock),
				aim
			)
			local id = base .. sign
			local w = (10 + 6 * power) * (1 - 0.75 * lock)
			local h = 30 * grow
			local face = frame.Position
			local color = if sign == 1 then red else ivory
			local phase = wind(0.91 * sign)
			sheet(2, face, w * 1.45, h, phase, 0.9 * power, sign * (7 - 7 * lock), quiet)
			sheet(
				if sign == 1 then 1 else 5,
				face - aim * 4,
				w * 1.35,
				h * 1.25,
				wind(0.61 * sign),
				0.59 * power,
				-135 * time * sign,
				quiet
			)
			for i = -2, 2 do
				local y = h * 0.17 * i
				local z = math.sin(time * 5 + i) * 1.25
				local axis = frame * C(0, y, z) * A(0, sign * 0.2, sign * math.pi / 2)
				local id2 = id .. "/" .. i
				mesh(id2, axis, V(1.6, w * 0.82, 0.9), if i == 0 then ivory else color, power * 0.67)
				beam(
					draw,
					id2 .. "s",
					(axis * C(0, -w * 0.43, 0)).Position,
					(axis * C(0, w * 0.46, 0)).Position,
					0.19 + grow * 0.19,
					hot,
					power
				)
				if i % 2 == 0 and not low then
					sheet(2, axis.Position, w * 0.65, h * 0.58, (phase + i * 0.14) % 1, power * 0.67, sign * 88, quiet)
				end
			end
			for side = -1, 1, 2 do
				local f = frame * C(w * 0.41 * side, 0, 0)
				edgeMesh(mesh, id .. "edge" .. side, f, h * 0.99, brass, power * 0.59)
			end
			braid(draw, id .. "arc", wrist, tool, -aim + U, aim + U, 6, 1.8, color, power)
			light(sign, face, color, 1.4 * power, quiet or low)
		end
	else
		-- The dial sits behind the collar. The paddles independently wind its two halves.
		local pos = root - aim * 6.2 + U * (2 + 5 * grow - 4 * fire)
		local frame = CFrame.lookAlong(pos, aim)
		local r = 18.8 * grow * (1 - 0.22 * fire)
		sheet(3, pos, 2.6 * r, 2.6 * r, wind(0.64), power, -time * 43, quiet)
		sheet(5, pos - aim * 4, 2.9 * r, 2.8 * r, wind(-0.51), power * 0.57, time * 47, quiet)
		for sign = -1, 1, 2 do
			local hand = if sign == 1 then right else left
			local id = base .. sign
			local a = 1.38 * time + (if sign == 1 then 0 else math.pi)
			local grip = (frame * C(math.cos(a) * r, math.sin(a) * r, 0)).Position
			band(draw, id .. "rim", frame, r, a - 2.65, 2.65, 0.25, 1.44, brass, power)
			band(draw, id .. "rim2", frame, r * 0.69, -a + 2.2, -2.2, 1, 0.72, ivory, power)
			braid(draw, id .. "link", hand, grip, x * sign + U, x * sign - U, r * 0.85, 2.38, brass, power)
			sheet(3, hand - aim * 1.6, 15 * grow, 15 * grow, wind(0.95), 0.77 * power, sign * time * 156, quiet)
			sheet(5, grip, 19 * grow, 17 * grow, wind(-0.91), 0.84 * power, -time * 57, quiet)
		end
		local count = if low then 10 else 16
		for j = 1, count do
			local at = frame * A(0, 0, tau * j / count + time * 0.84) * C(0, r, 0)
			mesh(
				base .. "tick" .. j,
				at,
				V(1.06, if j % 2 == 0 then 5.8 else 3.5, 1.8),
				if j % 2 == 0 then ivory else brass,
				power
			)
		end
		light(1, root + U * 7, brass, 2.9 * power, quiet or low)
	end
end
function M.Begin(fx, k, origin)
	fx.signal = k
	if k ~= 3 then
		fx.socket = origin or fx.socket
		fx.trail = { { 0, fx.socket } }
	end
	fx.duration = if k == 1 then 1.24 elseif k == 2 then 1.05 else 1.47
	fx.crestTime = if k == 1 then 0.58 elseif k == 2 then 0.39 else 0.8
	fx.printTime = fx.duration - 0.04
	fx.printStep = 0
end
-- Every occupied tile is struck on the accepted beat. The flying wave is visual.
local function channel(fx, t, mesh, trail, draw, quiet, low)
	local key = fx.id
	local o, d, x = fx.c, fx.d, fx.r
	local l, w = fx.l, fx.w
	local shutter = fx.signal == 2
	local time = t / fx.duration
	local u = sat(t / fx.crestTime)
	local fade = 1 - blend(time, 0.47, 0.97)
	local core = 1 - blend(time, 0.22, 0.71)
	local span = math.min(0.91 * w, 1.1 * l)
	local endPos = o + d * (l - 0.04) + U * 4.3
	local mid = o + d * l * 0.5
	local tint = if shutter then hot else red
	local height = span * (0.24 + 0.19 * math.sin(u * math.pi))
	local z = (0.18 + 0.64 * roll(u)) * span * 0.5 + (l - span * 0.83) * roll(u)
	local inset = math.min(0.32 * span, 0.4 * l)
	local front = o + d * math.clamp(z, inset, l - inset) + U * height
	local point = fx.socket:Lerp(front, roll(u / 0.48))
	local wave = CFrame.lookAlong(point, d)
	local start = fx.socket
	-- Tapered spear below two swept brass vanes. Keep their silhouette even
	-- when seen end-on down the lane.
	local upright = wave * A(-1.02, 0, 0)
	local nose = 1 - blend(time, 0.37, 0.88)
	mesh(
		key .. "head",
		upright,
		V(span * 0.28, span * 0.54, span * 0.15),
		dark,
		nose * 0.95,
		Enum.Material.SmoothPlastic
	)
	mesh(key .. "lip", upright * C(0, 0.12 * span, 0), V(span * 0.155, span * 0.49, span * 0.087), brass, 0.88 * nose)
	for sign = -1, 1, 2 do
		local rail = wave * C(sign * span * 0.16, 0, 0) * A(0.12, sign * 0.38, sign * 1.02)
		mesh(key .. "fin" .. sign, rail, V(span * 0.112, span * 0.48, span * 0.075), ivory, 0.87 * fade)
	end
	trail(fx, t, point, span, tint)
	local lines = if shutter then 3 else 5
	for j = 1, lines do
		local center = o + d * (l * ((j - 0.5) / lines))
		local frame = CFrame.lookAlong(center, d)
		local a = cell(time) / 16
		local mark = math.min(w * 0.97, l / lines * 2.25)
		sheet(4, center + U * 2.8, mark, mark * 0.76, a, 0.88 * fade, 0, quiet)
		for side = -1, 1, 2 do
			local chevron = frame
				* C(0.21 * w * side, 0.61, 0)
				* A(0, side * (if shutter then 0.04 else 0.53), 0)
				* A(0, 0, 1.571)
			mesh(
				key .. "floor" .. j .. "/" .. side,
				chevron,
				V(0.42, 0.51 * w, math.min(1.25, l / lines * 0.65)),
				if side == 1 then brass else ivory,
				core * 0.97
			)
		end
	end
	-- A brass edge on each side of the accepted lane. Never extends the width.
	for sign = -1, 1, 2 do
		local id = key .. "wing" .. sign
		local corner = o + x * (w * 0.48 * sign) + U * 0.43
		beam(draw, id .. "rail", corner, corner + d * l, 0.42, brass, core)
		local color = if sign == 1 then red else ivory
		local pos = wave
			* C(sign * span * 0.24, 0, 0.05 * span)
			* A(0, sign * (if shutter then 0.11 else 0.67), 0)
			* A(0, 0, math.pi * 0.5)
		edgeMesh(mesh, id, pos, span * 0.65, brass, fade)
		local yaw = if shutter then 1.17 else 0.39
		local blade = wave * C(sign * span * 0.34, 1.3, 0) * A(0, 0, -sign * yaw)
		mesh(id .. "flag", blade, V(span * 0.18, span * 0.7, span * 0.17), color, fade * 0.88)
		local shoulder = point + x * sign * span * 0.32
		sheet(
			if shutter then 2 elseif sign == 1 then 1 else 5,
			shoulder,
			span * 1.16,
			span * 1.33,
			(time * 1.2) % 1,
			0.96 * fade,
			sign * (44 + time * 113),
			quiet
		)
		local turns = if low then 2 else 4
		for j = 1, turns do
			local tail = sat((t - 0.035 * j) / 0.84)
			local f = 1 - blend(tail, 0.36, 1)
			local side = sign * (0.17 + 0.25 * tail) * w
			local distance = math.clamp((point - o):Dot(d) - j * 2.8, 0, l)
			local b = o
				+ x * side
				+ d * distance
				+ U * (3 + tail * (if shutter then 17 else 12) + math.sin(j + t * 6) * 2)
			local socket = shoulder:Lerp(b, 0.14 + 0.8 * tail)
			braid(
				draw,
				id .. "curl" .. j,
				shoulder,
				socket,
				x * sign + U * 0.42,
				-x * sign + U,
				span * (0.42 + 0.11 * j),
				2.15 / j,
				color,
				f * 0.88
			)
			if not low or j == 1 then
				sheet(
					if sign == 1 then 1 else 5,
					b,
					span * 0.79,
					span * (if shutter then 1.04 else 0.53),
					(time * 1.2 + 0.13 * j) % 1,
					0.61 * f,
					sign * (122 * t + 31 * j),
					quiet
				)
			end
		end
	end
	if shutter then
		-- A flat luminous slit down the entire short lane, then two reversing sails.
		for j = -1, 1 do
			local a = start + x * j * 0.65 + U * (j * 0.7)
			local b = endPos + x * j * 0.32 * w
			beam(draw, key .. "bar" .. j, a, b, 4.4, if j == 0 then ivory else red, 0.8 * core)
			sheet(
				2,
				mid + x * j * 0.27 * w + U * (4 + time * 12),
				w * 0.72,
				w * 1.05,
				time,
				0.86 * fade,
				90 + j * 95 * time,
				quiet
			)
		end
		for sign = -1, 1, 2 do
			local at = wave * C(sign * span * 0.23, span * 0.29, 0)
			band(
				draw,
				key .. "hinge" .. sign,
				at,
				span * 0.27,
				sign * (math.pi + time * 5),
				sign * 2.78,
				4,
				2.82,
				hot,
				fade
			)
		end
	else
		beam(draw, key .. "base", start, endPos, span * 0.48, dark, core * 0.75)
		beam(draw, key .. "beam", start, endPos, span * 0.29, red, 0.93 * core)
		beam(draw, key .. "core", start, endPos, span * 0.197, ivory, core)
		for sign = -1, 1, 2 do
			local offset = x * sign * span * 0.34
			beam(
				draw,
				key .. "flare" .. sign,
				start + offset * 0.2,
				endPos + offset,
				1.13,
				if sign == 1 then red else ivory,
				0.94 * core
			)
		end
		for j = 1, if low then 3 else 6 do
			local v = (j / (if low then 3 else 6) + time * 0.8) % 1
			local at = start:Lerp(endPos, v)
			local frame = CFrame.lookAlong(at, d)
			band(
				draw,
				key .. "helix" .. j,
				frame,
				span * 0.26,
				t * 10 + j * 1.58,
				2.46,
				l * 0.09,
				0.99,
				if j % 2 == 0 then ivory else red,
				core * 0.92
			)
			sheet(
				if j % 2 == 0 then 5 else 1,
				at,
				span * 0.9,
				span * 0.73,
				(time * 1.7 + j * 0.3) % 1,
				core * 0.48,
				230 * v,
				quiet
			)
		end
	end
	sheet(4, point, span * 1.51, span * 1.51, time, 0.78 * fade, 45 * time, quiet)
	light(2, point, tint, 4.2 * core, quiet or low)
	return point
end
local function tower(fx, t, mesh, trail, draw, quiet, low)
	local id = fx.id
	local center = fx.c
	local time = t / fx.duration
	local u = sat(t / fx.crestTime)
	local radius = fx.outer
	local floor = CFrame.lookAlong(center, fx.d)
	local fade = 1 - blend(time, 0.49, 0.985)
	local core = 1 - blend(time, 0.26, 0.7)
	local r = radius * (0.11 + 0.74 * roll(u))
	local rise = math.sin(u * math.pi)
	local height = radius * (0.21 + 0.52 * rise)
	local top = center + U * radius * 2.05
	beam(draw, id .. "drop", top, center, 11.7, brass, 0.76 * core)
	beam(draw, id .. "light", top, center, 5.7, ivory, core)
	for j = 0, if low then 2 else 4 do
		local a = (0.08 + j * (if low then 0.33 else 0.19) + 1 - time * 0.82) % 1
		sheet(2, center:Lerp(top, a), 24, 38, (time * 1.47 + j * 0.31) % 1, 0.78 * core, 180 + j * 8, quiet)
	end
	sheet(3, center + U * 7, radius * 1.86, radius * 1.86, (time * 1.5) % 1, 0.9 * core, t * 175, quiet)
	local count = if low then 10 else 16
	local first
	for i = 1, count do
		local a = tau * i / count + u * 1.07
		local at = floor * A(0, a, 0)
		local head = at * C(0, 0.51 * height, -r) * A(-0.39, 0, 0)
		local label = if i == 1 then id .. "head" else id .. "tooth" .. i
		mesh(label, head, V(3.2, height, 2.88), dark, fade * 0.83, Enum.Material.SmoothPlastic)
		mesh(label .. "brass", head * C(0, height * 0.13, -0.68), V(2.35, height * 0.96, 2.27), brass, 0.95 * fade)
		if i == 1 then
			first = head.Position
			trail(fx, t, first, height, brass)
		end
		if i % 2 == 0 or not low then
			local edge = (at * C(0, 1.22, -radius * 0.93)).Position
			sheet(4, edge, 9.2, 13.8, time, fade * 0.83, a * 57, quiet)
			local pos = head.Position + U * (1.8 + 3 * rise)
			sheet(
				if i % 2 == 0 then 5 else 3,
				pos,
				16,
				14 + height,
				(time * 1.5 + i * 0.13) % 1,
				fade * 0.83,
				a * 43 + t * 104,
				quiet
			)
			braid(
				draw,
				id .. "spire" .. i,
				head.Position,
				edge + U * (height + 2),
				at.LookVector + U,
				U - at.LookVector,
				height * 0.48,
				1.86,
				ivory,
				0.95 * fade
			)
		end
	end
	for i = 1, if low then 4 else 7 do
		local frame = floor * C(0, 1.15 + rise * i * 1.78, 0) * A(math.pi / 2, 0, 0)
		band(
			draw,
			id .. "arc" .. i,
			frame,
			r * (1 - 0.048 * i),
			t * 5.18 + i * 1.54,
			2.38,
			3.2,
			1.36,
			if i % 2 == 0 then ivory else brass,
			fade
		)
	end
	light(1, center + U * 6, brass, 5 * core, quiet or low)
	return first
end
function M.Draw(fx, age, mesh, board, trail, printArt, quiet, draw, low)
	if fx.print then
		printArt(fx, age, fx.print)
	end
	local point
	if fx.signal == 3 then
		point = tower(fx, age, mesh, trail, draw, quiet, low)
	else
		point = channel(fx, age, mesh, trail, draw, quiet, low)
	end
	local u = age / fx.duration
	local w = if fx.signal == 3 then fx.outer else math.min(fx.w, fx.l * 0.83)
	-- The footprint family supplies the inner wake and the cooling ground print.
	if fx.crest then
		board(
			fx.id .. "crest",
			point,
			w * 0.83,
			fx.crest,
			8 + math.floor(8 * sat(u * 0.999)),
			0.38 + 0.62 * u,
			4,
			ivory
		)
	end
	if fx.impact then
		local pos = if fx.signal == 3 then fx.c else fx.c + fx.d * fx.l * 0.5
		board(fx.id .. "impact1", pos + U * 3.5, w, fx.impact, cell(u), 0.31 + 0.69 * u, 4, hot)
	end
end
if run:IsStudio() then
	function M.TestFallback(v)
		forceFallback = v
	end
end
return M
