-- Yard Custodian, client renderer. Only accepted server impacts release the storm.
local Raid = {}
local modes = { GaugeLane = 1, ArmStrike = 2, PlateShockwave = 3 }
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local tau = 2 * math.pi
local up = Vector3.yAxis
local function hex(n)
	return Color3.fromHex(n)
end
local ice, amber, hot, red, ink = hex("36DAFF"), hex("FFB522"), hex("FFF5B8"), hex("FF5027"), hex("8E1632")
local colors = { ice, red, amber }
local folder = Instance.new("Folder")
folder.Name = "YardStorm"
folder.Parent = workspace
local images = {}
local template
local service = game:GetService("AssetService")
local pivots = {}
local pool = {}
local used = 0
local function own(mode)
	return if type(mode) == "string" then modes[mode:match("^YardCustodian%.(%w+)$")] else nil
end
Raid.owns = own
-- Both palettes use the same
-- Niagara take. The hot variant maps blue shadows to copper and keeps white cores.
-- Reserve the small gear before the shared mesh budget fills up.
task.spawn(function()
	local ok, err = pcall(function()
		local geom = require(script.Parent.RaidTooth)
		local mesh = assert(service:CreateEditableMesh())
		local ids = {}
		for i, a in geom[1] do
			ids[i] = mesh:AddVertex(a)
		end
		for _, f in geom[2] do
			mesh:AddTriangle(ids[f[1]], ids[f[2]], ids[f[3]])
		end
		-- Only transforms change after construction. Release the growable mesh
		-- so the pack rig can still allocate both hands with the tower loaded.
		local fixed = service:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
		mesh:Destroy()
		assert(fixed, "No mesh budget")
		local part = service:CreateMeshPartAsync(Content.fromObject(fixed))
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		pcall(function()
			part.DoubleSided = true
		end)
		part.Material = Enum.Material.Neon
		part.Name = "Flywheel"
		template = part
		folder:SetAttribute("Tooth", true)
	end)
	if not ok then
		folder:SetAttribute("Tooth", tostring(err))
	end
end)
local loading = false
local function warm()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local atlas = {
			require(script.Parent:WaitForChild("RaidDynamo")),
			require(script.Parent:WaitForChild("RaidBreakout")),
			require(script.Parent:WaitForChild("RaidJet")),
		}
		local enc = game:GetService("EncodingService")
		for n, data in atlas do
			local ok, err = pcall(function()
				local pixels =
					enc:DecompressBuffer(enc:Base64Decode(buffer.fromstring(data)), Enum.CompressionAlgorithm.Zstd)
				local raw = buffer.create(384 * 384 * 4)
				for variant = 0, 1 do
					if variant == 1 then
						for i = 0, 255 do
							local k = i * 4
							local r, g, b =
								buffer.readu8(pixels, k), buffer.readu8(pixels, k + 1), buffer.readu8(pixels, k + 2)
							buffer.writeu8(pixels, k, b)
							buffer.writeu8(pixels, k + 1, math.floor(0.4 * g + 0.6 * r))
							buffer.writeu8(pixels, k + 2, math.floor(r * r / 255))
						end
					end
					for i = 0, 384 * 384 - 1 do
						local index = buffer.readu8(pixels, 1024 + i)
						buffer.writeu32(raw, i * 4, buffer.readu32(pixels, index * 4))
					end
					local img = assert(service:CreateEditableImage({ Size = Vector2.new(384, 384) }))
					img:WritePixelsBuffer(Vector2.zero, img.Size, raw)
					images[n + 3 * variant] = img
				end
			end)
			folder:SetAttribute("Sheet" .. n, if ok then true else tostring(err))
		end
	end)
end

local player = game.Players.LocalPlayer
-- Preload the six small sheets alongside the other combat resources. Fall back
-- to published Niagara art when the device denies an EditableImage allocation.
local published = require(script.Parent:WaitForChild("EnemyCastFxSheets"))
local fallback = {
	published.gaugeBeam.crest,
	published.gaugeBeam.impact,
	published.frostLine.crest,
	published.amberCore.crest,
	published.shockRing.impact,
	published.flameSeam.crest,
}
warm()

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

-- Keep a short reach legible even when the boss straddles its footprint.
local marks = {}
local function bracket(key, base, w, l, p)
	local item = marks[key]
	if not item then
		local plane = Instance.new("Part")
		plane.Name = "PressLimit"
		plane.Anchored = true
		plane.Transparency = 1
		plane.CanCollide = false
		plane.CanTouch = false
		plane.CanQuery = false
		plane.CastShadow = false
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(320, 280)
		gui.Parent = plane
		local function line(x, y, a, b, tint, alpha)
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.Position = UDim2.fromScale(x, y)
			f.Size = UDim2.fromScale(a, b)
			f.BackgroundColor3 = tint
			f.BackgroundTransparency = alpha
			f.Parent = gui
			return f
		end
		line(0, 0, 1, 1, ink, 0.84)
		for _, s in { 0, 1 } do
			line(0, s * 0.957, 1, 0.043, red, 0.16)
			line(s * 0.962, 0, 0.038, 1, red, 0.16)
			for _, t in { 0, 1 } do
				line(t * 0.78, s * 0.94, 0.22, 0.06, hot, 0.04)
				line(t * 0.95, s * 0.78, 0.05, 0.22, hot, 0.04)
			end
		end
		local bars = {}
		for i = 1, 5 do
			bars[i] = line(0.225 + (i - 1) * 0.115, 0.465, 0.083, 0.07, amber, 0.48)
		end
		plane.Parent = folder
		item = { plane = plane, bars = bars }
		marks[key] = item
	end
	item.seen = true
	item.plane.Size = v(w, 0.02, l)
	item.plane.CFrame = base * cf(0, 0.07, -l * 0.5 - 0.26)
	for i, f in item.bars do
		f.BackgroundTransparency = if p * 5 >= i - 0.5 then 0.08 else 0.62
		f.BackgroundColor3 = if p > 0.82 then hot else amber
	end
end

local function sat(x)
	return math.clamp(x, 0, 1)
end
local Settings = require(script.Parent.Parent.feedback.Settings)
function Raid.retired(m)
	if not m.Parent or m:GetAttribute("EnemyDefeated") then
		return true
	end
	if m:GetAttribute("EnemyTargetUserId") ~= player.UserId then
		return false
	end
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return not h or h.Health <= 0 or not player:GetAttribute("TowerAttempt")
end
local oldCamera, clean, last
local push = Vector3.zero
local maxPush = 0
local function undo()
	if oldCamera and oldCamera == workspace.CurrentCamera and oldCamera.CFrame == last then
		oldCamera.CFrame = clean
	end
	oldCamera = nil
end
game:GetService("RunService"):BindToRenderStep("YardStabilize", Enum.RenderPriority.Camera.Value - 1, undo)
local function recoil(fx, t, n)
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local m = fx.cast.model
	if
		not m
		or not m.Parent
		or not root
		or not cam
		or Settings.Reduced()
		or Settings.Get("SettingCameraShake") == false
		or game:GetService("VRService").VREnabled
	then
		return
	end
	if
		cam.CameraType ~= Enum.CameraType.Custom and not (game.PlaceId == 0 and workspace:GetAttribute("EnemyFxCamera"))
	then
		return
	end
	if m:GetAttribute("EnemyTargetUserId") ~= player.UserId then
		return
	end
	local span = math.min(fx.duration - 0.08, if n == 3 then 0.63 else 0.39)
	if t >= span then
		return
	end
	local a = sat((48 - (root.Position - fx.c).Magnitude) / 29) * (if n == 3 then 1 elseif n == 2 then 0.68 else 0.84)
	if Settings.ReduceFlashes() then
		a *= 0.45
	end
	local k = math.exp(-7 * t)
	local tail = (1 - t / span) ^ 2
	local jolt = v(0.32 * math.sin(t * 54), -0.76 * math.sin(t * 39 + 0.32), 1.08 * math.cos(t * 24)) * k
	local tremor = v(0.165 * math.sin(t * 78), 0.27 * math.sin(t * 62), 0.34 * math.sin(t * 38)) * tail
	local vec = (jolt + tremor) * a
	do
		local away = if n == 3 then (root.Position - fx.c) * v(1, 0, 1) else fx.d
		if away.Magnitude < 0.1 then
			away = fx.d
		end
		local axis = cam.CFrame:VectorToObjectSpace(away.Unit)
		vec = vec * v(0.54, 1, 0.4) + axis * vec.Z * 0.74
	end
	if vec.Magnitude > push.Magnitude then
		push = vec
	end
end
local function shift()
	local cam = workspace.CurrentCamera
	if cam and push.Magnitude > 0.001 then
		oldCamera = cam
		clean = cam.CFrame
		cam.CFrame = clean * cf(push) * rot(-push.Y * 0.019, push.X * 0.009, push.X * 0.024)
		last = cam.CFrame
		if push.Magnitude > maxPush then
			maxPush = push.Magnitude
			folder:SetAttribute("PeakShake", maxPush)
		end
	end
	push = Vector3.zero
end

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
local function visibility(center, point)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local dot = (point - center):Dot(cam.CFrame.LookVector)
	return 0.24 + 0.76 * sat((dot + 6) / 6)
end
-- Only this local post effect changes. Never modify the room's lighting controller.
local atmosphere = Instance.new("ColorCorrectionEffect")
atmosphere.Name = "YardPressure"
local pressure = 0
local function grade(p, col)
	if p <= pressure or Settings.ReduceFlashes() or Settings.Reduced() then
		return
	end
	pressure = p
	atmosphere.Contrast = 0.18 * p
	atmosphere.Brightness = -0.11 * p
	atmosphere.TintColor = Color3.new(1, 1, 1):Lerp(col, 0.21 * p)
end

function Raid.begin()
	pressure = 0
	for _, a in lamps do
		a.PointLight.Enabled = false
	end
	folder:SetAttribute("Charging", false)
	for _, m in marks do
		m.seen = false
	end
	used = 0
	for _, list in pool do
		list.n = 0
	end
end
function Raid.finish()
	for k, a in lamps do
		if not a.PointLight.Enabled then
			a:Destroy()
			lamps[k] = nil
		end
	end
	atmosphere.Parent = if pressure > 0 then workspace.CurrentCamera else nil
	shift()
	for k, m in marks do
		if not m.seen then
			m.plane:Destroy()
			marks[k] = nil
		end
	end
	for kind, list in pool do
		for i = #list, list.n + 1, -1 do
			local obj = list[i]
			obj.Parent = nil
			if kind ~= 0 then
				obj.Adornee = nil
				pivots[obj].Parent = nil
			end
		end
	end
	folder:SetAttribute("Active", used)
	folder:SetAttribute("ShakeActive", oldCamera ~= nil)
end

local white = Color3.new(1, 1, 1)
local function sprite(n, kind, pos, width, height, u, opacity, angle, tint)
	local index = kind + (if n == 1 then 0 else 3)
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

local function dial(n, pos, size, u, opacity)
	sprite(n, 2, pos, size, size, u, opacity)
end
local function tooth(cframe, size, color, opacity)
	if not template or opacity <= 0.01 then
		return
	end
	local part = get(0)
	part.CFrame = cframe
	part.Size = size
	part.Color = color
	part.Transparency = 1 - math.clamp(opacity, 0, 1)
end

-- Anchored visual debris only. Every point is sampled from this cast's frozen geometry.
local shale = hex("212035")
local basalt = hex("423F55")
local function rupture(fx, t, n, low, solid)
	local radial = n == 3
	local duration = fx.duration
	local decay = sat((duration - t) / (0.56 * duration))
	if decay <= 0 then
		return
	end
	local key = fx.id .. "bed"
	local color = colors[n]
	local ground = CFrame.lookAlong(fx.c + up * 0.13, fx.d)
	local stations = if radial then (if low then 8 else 12) elseif n == 1 then (if low then 8 else 12) else 8
	local heat = if Settings.ReduceFlashes() or low then 0.45 else 0.85
	local occluded = folder:GetAttribute("Charging")
	if occluded then
		decay *= 0.22
	end
	for i = 1, stations do
		local id = key .. i .. "/"
		local sign = if i % 2 == 0 then 1 else -1
		local u = if radial then (i - 1) / stations else (math.ceil(i / 2) - 0.5) * 2 / stations
		local edge = if radial then fx.outer - 0.84 else fx.w * 0.5 - 0.58
		local frame = if radial
			then ground * rot(0, tau * u, 0)
			else ground * cf(0, 0, -fx.l * u) * rot(0, -sign * math.pi / 2, 0)
		local seed = (i * 0.61803) % 1
		local age = t - (if radial then seed * 0.055 else u * 0.17)
		local r = edge * (0.73 + 0.125 * seed)
		local width = if radial then 2.9 else math.min(2.65, fx.l * 1.82 / stations)
		if age > 0 then
			local travel = sat(age / 0.15)
			local front = 1 - (1 - travel) ^ 3
			local lift = math.sin(math.pi * sat(age / 0.79)) ^ 0.72
			local h = if radial then 3.9 elseif n == 1 then 2.35 else 3.1
			local center = frame * cf(0, 0, -r)
			local slab = center
				* cf(0, (lift * h * 0.42 - 0.22) * decay, 0)
				* rot(0.14 + lift * 0.53, seed * 0.27, sign * 0.19)
			solid(
				id .. "rock",
				"Block",
				slab,
				v(width, 0.89 + lift * h * 0.56, 1.65),
				if i % 3 == 0 then basalt else shale,
				0.97 * decay,
				Enum.Material.Slate
			)
			solid(
				id .. "lip",
				"Block",
				slab * cf(0, 0.46 + lift * h * 0.28, 0),
				v(width * 0.9, 0.07, 1.27),
				color,
				0.62 * heat * decay
			)
			for j = 1, 2 do
				local d = (j - 0.5) / 2
				local kink = math.sin(i * 15 + j * 4)
				local floor = frame * cf(kink * 0.28, 0.03, -r * d) * rot(0, kink * 0.36, 0)
				local len = r * 0.56
				solid(
					id .. "char" .. j,
					"Block",
					floor,
					v(0.68, 0.04, len + 0.21),
					shale,
					0.85 * decay,
					Enum.Material.SmoothPlastic
				)
				solid(
					id .. "seam" .. j,
					"Block",
					floor * cf(0, 0.043, 0),
					v(0.17 + lift * 0.23, 0.04, len),
					if age < 0.2 then hot else color,
					decay * heat
				)
			end
			local rise = front * (1 - sat((age - 0.20) / 0.63)) ^ 2
			if rise > 0.015 then
				local openness = if radial then visibility(fx.c, center.Position) else 1
				local height = 0.63
					* openness
					* rise
					* (if radial then 13 + seed * 12 elseif n == 1 then 8 + seed * 9 else 12 + seed * 6)
				local pillar = frame * cf(0, height * 0.49, -r) * rot(0.05, 0, sign * 0.09)
				tooth(
					pillar,
					v(width * 1.15, height + 0.16, 1.95),
					if radial and i % 3 == 0 then red else color,
					openness * heat * 0.83 * decay
				)
				tooth(
					pillar * cf(0, -height * 0.08, 0.68),
					v(width * 0.44, height * 0.83 + 0.1, 1.12),
					hot,
					heat * decay
				)
				if not low and i % 2 == 0 then
					dial(n, pillar.Position, width * 3.5, age / 0.77, heat * rise * 0.8)
				end
			end
			for j = 1, if low then 1 else 3 do
				local q = sat((age - 0.055 * j) / (0.59 + 0.21 * j + seed * 0.18))
				if q > 0 and q < 1 then
					local y = 4 * q * (1 - q) * (3.3 + seed * 6 + j * 1.39)
					local size = if j == 1 then 0.97 + seed * 0.6 else 0.37 + seed * 0.32
					local chip = frame
						* cf(math.sin(i * j) * q, y, -r * (0.31 + 0.64 * q))
						* rot(8 * q, seed + q * j * 3, sign * 6 * q)
					solid(
						id .. "chip" .. j,
						"Block",
						chip,
						v(size, size * 0.77, size * 0.85),
						if j == 1 then basalt else color,
						decay * sat((1 - q) * 7),
						if j == 1 then Enum.Material.Concrete else Enum.Material.Neon
					)
				end
			end
		end
	end
	if radial then
		for j = 1, 2 do
			local phase = (t - (j - 1) * 0.19) / 0.37
			if phase > 0 and phase < 1 then
				local radius = (fx.outer - 0.75) * (1 - (1 - phase) ^ 2)
				local steps = if low then 18 else 30
				for i = 1, steps do
					solid(
						key .. "ring" .. j .. "/" .. i,
						"Block",
						ground * rot(0, tau * i / steps, 0) * cf(0, 0.31 + (j - 1) * 0.32, -radius),
						v(radius * tau / steps * 1.08, 0.20, 0.72),
						if j == 1 then hot else amber,
						(1 - phase ^ 0.9) * decay * heat
					)
				end
			end
		end
	end
end

local function floorTell(fp, p, mode, key, solid, low)
	local o = fp.origin + up * 0.105
	local d = fp.direction
	local face = CFrame.lookAlong(o, d)
	local surge = p * p
	local function stripe(i, c, w, h, color, opacity)
		solid(key .. i, "Block", c, v(w, 0.025, h), color, opacity, Enum.Material.Neon)
	end
	if fp.kind == "lane" then
		local w, l = fp.width, fp.length
		if l > 1.4 then
			bracket(key, face, w - 0.52, l - 0.52, p)
		end
		for _, side in { -1, 1 } do
			local rail = face * cf(side * (w / 2 - 0.68), 0, -l * 0.5)
			stripe("r" .. side, rail, 0.22, l - 1.3, red, 0.88)
			stripe(
				"p" .. side,
				face * cf(side * (w / 2 - 0.68), 0.025, -0.65 - (l - 1.3) * p / 2),
				0.12,
				(l - 1.3) * p + 0.01,
				hot,
				0.98
			)
		end
		local count = if mode == 1 then 6 else 3
		for i = 1, count do
			local f = (i - 0.5) / count
			for _, side in { -1, 1 } do
				stripe(
					"arrow" .. i .. "/" .. side,
					face * cf(side * w * 0.125, 0.038, -l * f) * rot(0, side * -0.46, 0),
					w * 0.294,
					0.41 + surge * 0.25,
					if p >= f then hot else amber,
					if p >= f then 0.92 else 0.48
				)
			end
		end
		stripe("read", face * cf(0, 0.06, -0.65 - (l - 1.3) * p), w - 1.6, 0.81, hot, 0.94)
	else
		local radius = fp.radius - 0.70
		local count = if low then 24 else 36
		for i = 1, count do
			local a = i * tau / count
			local frame = cf(o) * rot(0, a, 0)
			local fill = if i / count <= p then hot else red
			stripe("rim" .. i, frame * cf(0, 0, -radius), radius * tau / count * 0.91, 0.62, fill, 0.95)
			if i % 2 == 0 then
				stripe(
					"meter" .. i,
					frame * cf(0, 0.03, -radius + 1.1),
					0.18,
					if i % 4 == 0 then 1.6 else 0.82,
					fill,
					0.78
				)
			end
			local r = radius * (1 - 0.79 * surge)
			stripe("close" .. i, frame * cf(0, 0.06, -r), r * tau / count, 0.43, amber, 0.84)
		end
	end
end
-- Circular Bezier sweeps with a tapering wake. Use the shared beam pool.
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

-- Keep both ends attached as the return stroke bends between the wrist and floor.
local function bolt(draw, key, a, b, side, col, t, energy, thick)
	if energy < 0.025 then
		return
	end
	local d = b - a
	local cross = side:Cross(d)
	if cross.Magnitude < 0.01 then
		return
	end
	cross = cross.Unit
	local prev = a
	for i = 1, 8 do
		local f = i / 8
		local point = a
			+ d * f
			+ (side * (math.sin(13 * i + t) + 0.6 * math.cos(3 * i + t * 2.7)) + cross * math.sin(7 * i + t * 1.7))
				* math.sin(math.pi * f)
				* 2.25
		local axis = point - prev
		local k = key .. "/" .. i
		draw(k, prev, point, axis, axis, up, 0, 0, thick * 2.65, thick * 2.55, col, energy * 0.45, true)
		draw(k .. "hot", prev, point, axis, axis, up, 0, 0, thick * 0.63, thick * 0.4, white, energy, true)
		prev = point
	end
end

local function burstLines(draw, key, frame, radius, u, col, low)
	for i = 1, if low then 11 else 24 do
		local seed = (i * 0.618034) % 1
		local f = frame * rot(0, i * 2.4, 0)
		local t = sat((u - seed * 0.14) / (0.6 + 0.38 * seed))
		local dist = radius * (0.52 + 0.55 * seed)
		local function arc(x)
			return f.Position + f.LookVector * (x * dist) + up * (0.9 + 4 * x * (1 - x) * (5 + seed * 16))
		end
		ray(
			draw,
			key .. "shower" .. i,
			arc(t),
			arc(math.max(0, t - 0.22)),
			0.09 + seed * 0.29,
			if i % 3 == 0 then white else col,
			1 - t * t
		)
	end
end

-- The halo follows the posed wrist until contact. Counter-rotating wakes wind
-- around the boss, while the ground marks stay at the server's original aim.
function Raid.wind(cast, fp, pos, p, aim, low, solid, facet, draw)
	warm()
	local n = own(cast.move)
	local k = "y" .. cast.key
	local col = colors[n]
	local model = cast.model
	local root = model and model.PrimaryPart
	local at = if root then root.Position else pos
	local base = CFrame.lookAlong(at, aim)
	local face = CFrame.lookAlong(pos, aim)
	local x = base.RightVector
	folder:SetAttribute("Charging", true)
	-- A slow effect can extend the warning but must never reverse the spin.
	p = math.max(p, cast.stormPhase or 0)
	cast.stormPhase = p
	local grow = sat(p * 4)
	local power = grow * (0.49 + 0.51 * p)
	local coil = 1 - sat((p - 0.84) / 0.16)
	local t = p * (1.35 + 0.69 * p)
	local size = 7 + power * (if n == 3 then 25 elseif n == 2 then 20 else 23)
	local axis = face * rot(math.pi / 2, 0, 0)
	grade(power, if n == 1 then hex("2264BA") else hex("AF452D"))
	wash(k, pos, col, 25, 1.1 + 3 * power)
	if fp then
		floorTell(fp, p, n, k, solid, low)
	end
	local radius = if n == 3 then 19 elseif n == 2 then 13 else 16
	for i = 1, if low then 3 else 6 do
		local a = (i - 1) * tau / 3 + t * tau * (if i <= 3 then 1 else -0.74)
		local f = base * cf(0, (if i <= 3 then -5 else 1) + p * 3, 0) * rot(0.22 * math.sin(a), 0, 0.16 * math.cos(a))
		curl(
			draw,
			k .. "wrap" .. i,
			f,
			radius * (0.69 + 0.31 * coil),
			a,
			5 + 4 * p,
			(if i <= 3 then 2.65 else 1.32) * (0.5 + power),
			col,
			power * 0.98 * coil
		)
	end
	for i = 1, if low then 5 else 10 do
		local a = i * 2.4 + t * 3
		local s = (i * 0.618 + p * 2.45) % 1
		local origin = at
			+ (x * math.cos(a) + aim * math.sin(a)) * radius * (1.37 - 0.27 * s)
			+ up * (math.sin(i * 7) * 7 + 5)
		local v0 = (pos - origin)
		local along = v0 + x * (math.sin(i) * 18)
		local alongEnd = v0 - up * (6 + 5 * math.cos(i))
		draw(
			k .. "draw" .. i,
			origin:Lerp(pos, s * 0.55),
			pos,
			along,
			alongEnd,
			up,
			7,
			5,
			0.04,
			0.18 + 0.38 * s,
			col,
			power * (1 - s * s),
			true
		)
		local seed = origin:Lerp(pos, s)
		ray(draw, k .. "grain" .. i, seed, seed - v0 * 0.14, 0.18 + 0.18 * s, hot, math.sin(s * math.pi) * grow)
	end
	for i = 1, 3 do
		curl(
			draw,
			k .. "vortex" .. i,
			axis,
			size * (0.34 + i * 0.043),
			i * 2.094 + t * 8,
			1.1,
			1.36 * power + 0.36,
			col,
			0.95 * grow
		)
	end
	for i = 1, if n == 2 then 4 else 8 do
		local theta = t * 4 + i * tau / (if n == 2 then 4 else 8)
		local claw = face * rot(0, 0, theta) * cf(0, size * 0.32, 0) * rot(-0.7 + p, 0, 0)
		tooth(claw, v(1.5, 2 + power * 3, 1.15), col, 0.9 * grow)
		facet(k .. "spine" .. i, claw * cf(0, 0.9, -0.44), v(0.42, 2 + power * 2, 0.44), hot, 0.98 * grow)
	end
	local focal = pos + aim * 2
	if fp then
		local surge = sat((p - 0.23) * 2.3)
		for i = 1, if low then 2 else 4 do
			local sign = if i % 2 == 0 then 1 else -1
			local endPoint = if n == 3
				then fp.origin + (x * math.cos(i * 2.4) + aim * math.sin(i * 2.4)) * fp.radius * 0.81
				else fp.origin + x * sign * fp.width * 0.39 + aim * fp.length * (if i <= 2 then 0.37 else 0.82)
			bolt(
				draw,
				k .. "spark" .. i,
				focal,
				endPoint,
				x,
				col,
				i + t * 6,
				surge * (0.6 + 0.34 * math.sin(t * 7 + i)),
				0.63
			)
			sprite(n, 3, endPoint + up * 3, 7, 12, (i * 0.22 + p * 1.5) % 1, surge * 0.78, sign * 13)
		end
	end
	sprite(n, 1, focal + aim * 0.16, size * 0.74, size * 0.74, (p * 3) % 1, 0.97 * grow, -160 * t)
	for j = 1, if low then 3 else 6 do
		local a = j * 2.4 + t * 3
		local v0 = (x * math.cos(a) + up * math.sin(a))
		local r = power * (8 + 4 * math.sin(j * 4 + t * 7))
		ray(
			draw,
			k .. "flash" .. j,
			focal + v0 * 2,
			focal + v0 * r * 1.8,
			1.22,
			if j % 2 == 0 then white else col,
			power * 0.94
		)
	end
	sprite(n, 1, focal, size, size, (p * 3) % 1, 0.97 * grow, 160 * t)
	sprite(n, 2, focal, size * 1.35, size * 1.35, 0.26 + 0.18 * math.sin(10 * p), power * 0.88, -95 * t)
	ray(draw, k .. "flare", focal - x * size * 0.75, focal + x * size * 0.75, 0.23 + power * 0.65, white, power)
	if n == 1 then
		-- Coaxial rings align down the barrel before the pulse goes through.
		if fp then
			for j = 1, 3 do
				local frame = CFrame.lookAlong(fp.origin + aim * math.min(fp.length * 0.76, 7 + j * 4) + up * 6, aim)
					* rot(math.pi / 2, 0, 0)
				for side = 1, 2 do
					curl(
						draw,
						k .. "bore" .. j .. side,
						frame,
						(0.22 + 0.054 * j) * fp.width,
						t * 6 + side * math.pi,
						0,
						0.72,
						ice,
						sat((p - 0.17 * j) * 3) * 0.8
					)
				end
			end
		end
	elseif n == 2 then
		-- A molten downstroke charges from the fist toward the ceiling.
		local q = power * (0.43 + 0.57 * coil)
		sprite(n, 3, pos + up * 6 * q, 19, 31, (p * 2) % 1, 0.83 * q, 0, hex("FF963A"))
		for side = -1, 1, 2 do
			local a = pos + x * side * 1.7
			ray(draw, k .. "plasma" .. side, a, a + up * 21 * q + x * side * 4, 1.65, red, 0.9 * q)
		end
	else
		-- The overhead pressure reservoir blooms above the helmet, then folds into both wrists.
		local apex = at + up * 13
		local globe = pos:Lerp(apex, math.sin(math.pi * p) ^ 0.64)
		local height = sat((p - 0.13) * 3.5)
		sprite(3, 1, globe, 27, 27, (p * 2) % 1, height * 0.93, -t * 150, hex("FFED92"))
		for j = 1, 3 do
			curl(
				draw,
				k .. "orbit" .. j,
				cf(globe) * rot(0.4 * j, 0, 0.9 * j),
				11.5 * height,
				t * 7 + j * 2,
				0,
				1.65,
				amber,
				height
			)
		end
		if fp then
			local q = sat((p - 0.48) * 2.5)
			for i = 1, if low then 5 else 9 do
				local f = cf(fp.origin) * rot(0, i * tau / (if low then 5 else 9), 0) * cf(0, 0.2, -fp.radius * 0.89)
				sprite(3, 3, f.Position + up * 3, 6, 11, (p * 2 + i * 0.26) % 1, q * 0.68, 0, hot)
				ray(draw, k .. "cage" .. i, f.Position, f.Position + up * (q * 12), 0.49, amber, q * 0.85)
			end
		end
	end
end

function Raid.release(fx, t, low, solid, facet, board, trail, draw)
	local n = own(fx.cast.move)
	fx.crestTime = fx.duration * 0.78
	local k = fx.id .. "storm"
	local u = sat(t / fx.duration)
	local fade = 1 - sat((u - 0.33) / 0.67) ^ 1.35
	local hit = 1 - sat(t / 0.62)
	local col = colors[n]
	local origin = fx.c + up * 0.21
	local base = CFrame.lookAlong(origin, fx.d)
	local point = if n == 3 then origin else origin + fx.d * fx.l * 0.53
	local socket = fx.socket
	recoil(fx, t, n)
	grade(hit * 0.86, hex("F7DBAD"))
	wash(k, point + up * 6, col, 37, 4.3 * fade)
	rupture(fx, t, n, low, solid)
	sprite(n, 2, socket, 24, 24, sat(t / 0.68), hit)
	burstLines(draw, k, base + point - origin, if n == 3 then fx.outer else fx.w * 0.83, u, col, low)
	if n == 1 then
		-- A continuous white core fills the locked lane at contact. The outer wave
		-- peels off along it, with the wake sampled from that wave's actual motion.
		local head = 1 - (1 - sat(t / 0.54)) ^ 2
		local endPos = origin + fx.d * fx.l + up * 4
		local tip = socket:Lerp(endPos, head)
		local d = endPos - socket
		if d.Magnitude < 0.05 then
			d = fx.d
		end
		for j = 1, 3 do
			local w = ({ 1, 0.58, 0.23 })[j] * fx.w * fade
			draw(
				k .. "beam" .. j,
				socket,
				endPos,
				d,
				d,
				up,
				0,
				0,
				w * 0.76,
				w,
				if j == 3 then white else ice,
				({ 0.29, 0.68, 0.98 })[j] * fade,
				true
			)
		end
		for i = 1, if low then 3 else 6 do
			local a = t * 10 + i * tau / (if low then 3 else 6)
			local off = (fx.r * math.cos(a) + up * math.sin(a)) * fx.w * 0.32
			draw(
				k .. "braid" .. i,
				socket + off * 0.25,
				endPos + off,
				d + off * 3,
				d + off * 2,
				up,
				fx.l * 0.49,
				fx.l * 0.44,
				1.65,
				0.11,
				if i % 2 == 0 then white else ice,
				fade * 0.89,
				true
			)
		end
		local f = CFrame.lookAlong(tip, fx.d)
		for i = 1, 6 do
			local crest = f * rot(0, 0, t * 5 + i * tau / 6) * cf(0, fx.w * 0.36, 0) * rot(-1, 0, 0)
			tooth(crest, v(2, 7, 1.35), ice, fade)
		end
		trail(fx, t, tip, fx.w * 0.78, col)
		sprite(n, 1, tip, fx.w * 1.25, fx.w * 1.25, (t * 2) % 1, fade * 0.96, t * 140)
		sprite(n, 2, endPos, 35, 35, u, fade, -40 * t)
		for i = 1, if low then 4 else 8 do
			local j = math.ceil(i / 2)
			local pos = origin
				+ fx.d * fx.l * (j - 0.33) / (if low then 2 else 4)
				+ fx.r * fx.w * (if i % 2 == 0 then 0.34 else -0.34)
			sprite(1, 3, pos + up * 5, 14, 22, (u + 0.13 * i) % 1, 0.86 * fade, if i % 2 == 0 then 22 else -22)
		end
	elseif n == 2 then
		-- A vertical hammer blow unzips the floor into two banks of scarlet jets.
		local top = point + up * (37 - 15 * sat(t / 0.78))
		local lift = 1 - (1 - sat(t / 0.46)) ^ 2
		for side = -1, 1, 2 do
			local edge = point + fx.r * side * fx.w * 0.41
			local peak = edge + up * (13 + 15 * lift) + fx.r * side * 11 * lift
			bolt(draw, k .. "impact" .. side, edge, peak, fx.r, red, t * 11, fade, 1.28)
			local cf0 = CFrame.lookAlong(edge + up * 3, fx.d) * rot(0, 0, -side * 0.52)
			for j = 1, 3 do
				curl(
					draw,
					k .. "eruption" .. side .. "r" .. j,
					cf0 * cf(0, 5 * lift * j, 0),
					5.8 + t * 3,
					2.09 * j + t * 8,
					8,
					4.65,
					red,
					fade
				)
			end
			sprite(2, 3, edge + up * 12 * lift, 26, 45, u, fade, side * 26, hex("FF674C"))
			sprite(2, 2, edge + up * 9 * lift, 31, 35, u, fade * 0.92, side * 50 * t)
		end
		sprite(2, 2, point + up * 8, 41, 42, u, fade, -60 * t)
		local tip = point + up * (16 * sat(t / 0.44))
		trail(fx, t, tip, 9, red)
		for i = -1, 1 do
			local a = point + fx.r * i * 5.8
			local finish = top + fx.r * i * 10
			local q = 1 - sat((t - 0.35) / 0.8)
			ray(draw, k .. "press" .. i, a, finish, 8 * q, red, 0.68 * q)
			ray(draw, k .. "hammer" .. i, a, finish, 3.3 * q, hot, q)
			local raised = CFrame.lookAlong(tip + fx.r * i * 6, fx.d)
			tooth(raised * rot(0, 0, -i * 0.23), v(4, 13 * fade + 0.1, 2.45), red, fade * 0.74)
			sprite(n, 3, a + up * (6 + u * 9), 18, 36, u, 0.98 * fade, i * 17, hex("FFAB69"))
			sprite(n, 2, a + up * 3, 22, 24, u, fade * 0.95, 15 * i)
		end
		for j = 1, 4 do
			local f = CFrame.lookAlong(point + up * (2 + lift * 6), fx.d) * rot(0, 0, (j - 2.5) * 0.53)
			curl(draw, k .. "slash" .. j, f, fx.w * 0.77, t * 6 + j, 9, 4.75, red, fade)
		end
	else
		-- The paired strike ignites the entire disc, opening a rotating wall of fire.
		local e = 1 - (1 - sat(t / 0.62)) ^ 2
		local radius = (0.19 + 0.78 * e) * fx.outer
		local ring = base + up * (0.6 + u * 8)
		for i = 1, if low then 3 else 6 do
			local axis = (base * rot(0, t * 1.7 + i * 2.4, 0)).LookVector
			local peak = point + axis * radius
			bolt(draw, k .. "thunder" .. i, point + up * (26 - 12 * u), peak, fx.r, amber, i + t * 6, fade, 0.8)
		end
		local count = if low then 8 else 14
		for i = 1, count do
			local a = i * tau / count
			local f = ring * rot(0, a, 0) * cf(0, 0, -radius)
			local h = (if i % 2 == 0 then 24 else 17) * fade
			local vis = visibility(origin, f.Position)
			local crest = f * cf(0, h * 0.3, 0) * rot(-0.32, 0, 0.1)
			tooth(crest, v(2.84, h * 0.84 + 0.03, 1.7), amber, vis * fade * 0.88)
			facet(k .. "hot" .. i, crest, v(0.52, h + 0.01, 0.65), hot, vis * fade)
			sprite(
				n,
				3,
				f.Position + up * h * 0.41,
				19,
				32,
				sat(u * 0.87 + 0.11 * math.sin(i) ^ 2),
				fade * vis,
				-12 * math.sin(a),
				if i % 2 == 0 then hot else hex("FF8E36")
			)
			if i == 1 then
				trail(fx, t, f.Position, 10, col)
			end
		end
		for j = 1, if low then 4 else 8 do
			local f = ring * cf(0, (j % 3) * 3.7, 0) * rot(0.12 * math.sin(j), 0, 0.14 * math.cos(j))
			curl(
				draw,
				k .. "shock" .. j,
				f,
				radius * (0.79 + 0.07 * (j % 4)),
				j * 2.4 + t * 4.4,
				3,
				2.8,
				if j % 2 == 0 then amber else red,
				fade * 0.93
			)
		end
		sprite(3, 2, point + up * 7, 48, 46, u, fade, 35 * t)
		sprite(3, 3, point + up * 12, 34, 46, u, fade * 0.94, -7, hot)
	end
	-- Existing published Niagara contact remains available if EditableImage allocation fails.
	if fx.impact then
		board(
			k .. "impact",
			point + up * 3,
			if n == 3 then 28 else 19,
			fx.impact,
			math.min(15, math.floor(u * 16)),
			1 - 0.72 * fade,
			4
		)
	end
end
return Raid
