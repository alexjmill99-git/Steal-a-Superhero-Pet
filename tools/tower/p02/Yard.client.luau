-- Room dressing and local scenes follow the server visit. EnemyService owns live actors.
local systems = script.Parent
local tower = systems.Parent.Parent
local player = game:GetService("Players").LocalPlayer
local floors = require(game:GetService("ReplicatedStorage").Shared.FloorProgression)
local atmosphere = require(systems:WaitForChild("YardAtmosphere"))
local yardGuardian = require(systems:WaitForChild("YardGuardian"))
local performances = require(systems:WaitForChild("Performances"))
local rooms = require(systems:WaitForChild("Rooms"))
local guardian, currentPlan
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local navy, brass, steel = "172F53", "E2A344", "375272"
local kit, stats = require(systems:WaitForChild("CrownKit"))()
local root = Instance.new("Folder")
root.Name = "CalibrationYardArt"
root.Parent = workspace
local roots, plans = {}, {}
for _, plan in floors.Zones do
	if plan.ready then
		local folder = if plan.index == 1 then root else Instance.new("Folder")
		folder.Name = plan.key .. "Art"
		folder.Parent = workspace
		roots[plan.key] = folder
		plans[plan.mobRoom], plans[plan.courtRoom] = plan, plan
	end
end
local function group(parent, n)
	local m = Instance.new("Model")
	m.Name = n
	m.Parent = parent
	return m
end
local function place(parent, key, frame, scale)
	local m = kit[key]:Clone()
	if scale then
		m:ScaleTo(scale)
	end
	m:PivotTo(frame)
	m.Parent = parent
	return m
end
local function piece(parent, name, size, f, tint, lit)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = f
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = Color3.fromHex(tint)
	p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end
local function hideOriginal(m, names)
	local function hide(item)
		if item:IsA("BasePart") and names[item.Name] then
			item.LocalTransparencyModifier = 1
		end
	end
	for _, p in m:GetChildren() do
		hide(p)
	end
	return m.ChildAdded:Connect(hide)
end
local facade = place(root, "Crown", C(0, 0, 274) * A(0, pi, 0))
facade:SetAttribute("KitTriangles", stats.tri)
local seam = hideOriginal(
	tower:WaitForChild("Exterior"):WaitForChild("CalibrationYard"),
	{ Pier = true, Buttress = true, Foot = true, Header = true, Bezel = true, Face = true, Needle = true }
)
-- The travel surfaces are invisible, non-queryable mounts. All visible pixels
-- are UI and the shipped Unreal NS_PortalSwirl take-04, RiftSwirl and arc layers.
local feedback = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("feedback")
local settings = require(feedback:WaitForChild("Settings"))
local swirl = require(feedback:WaitForChild("FeedbackVfxSheets")).PortalSwirl
local packages = game.ReplicatedStorage:WaitForChild("Packages")
local e = require(packages.React).createElement
local render = require(packages.ReactRoblox)
-- Preview the stakes before the explicit TowerDoor action comes into range.
local function surrenderMark()
	local function line(text, y, width, height, ink, plate)
		return e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromScale(width, height),
			BackgroundColor3 = Color3.fromHex(plate),
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBlack,
			Text = text,
			TextScaled = true,
			TextColor3 = Color3.fromHex(ink),
			ZIndex = 12,
		}, {
			e("UICorner", { CornerRadius = UDim.new(0.16, 0) }),
			e("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.fromHex("FF6252"), Thickness = 4 }),
			e("UIPadding", { PaddingLeft = UDim.new(0.038, 0), PaddingRight = UDim.new(0.038, 0), PaddingTop = UDim.new(0.06, 0), PaddingBottom = UDim.new(0.06, 0) }),
		})
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Title = line("SURRENDER", 0.305, 0.64, 0.14, "FFFFFF", "A10E25"),
		Warning = line("LOSE ALL\nCARRIED PACKS", 0.54, 0.68, 0.22, "FFDF83", "360D1B"),
		Exit = line("USE PROMPT", 0.742, 0.61, 0.09, "FFFFFF", "6D0D23"),
	})
end
local function glyph(name, tint, floor)
	if name == "Surrender" then
		return surrenderMark()
	end
	local home = name == "Home"
	local nodes = {}
	local function stroke(x, y, w, h, angle, col, z)
		table.insert(
			nodes,
			e("Frame", {
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, y),
				Size = UDim2.fromScale(w, h),
				BackgroundColor3 = col,
				Rotation = angle,
				ZIndex = z,
			})
		)
	end
	local white = Color3.new(1, 1, 1)
	local dark = Color3.fromHex("081F42")
	for pass = 1, 2 do
		local extra = if pass == 1 then 0.022 else 0
		local fill = if pass == 1 then dark else white
		local z = pass * 2 + 4
		if home then
			stroke(0.5, 0.467, 0.222 + extra, 0.16 + extra, 0, fill, z)
			stroke(0.5, 0.40, 0.147 + extra, 0.147 + extra, 45, fill, z)
			for _, s in { -1, 1 } do
				stroke(0.5 + s * 0.079, 0.376, 0.215 + extra, 0.049 + extra, s * 38, fill, z)
			end
		else
			for _, y in { 0.372, 0.49 } do
				for _, s in { -1, 1 } do
					stroke(
						0.5 + s * 0.065,
						y,
						0.19 + extra,
						0.056 + extra,
						s * (if name == "Previous" then -34 else 34),
						fill,
						z
					)
				end
			end
		end
	end
	if home then
		stroke(0.5, 0.507, 0.063, 0.085, 0, tint, 10)
	end
	table.insert(
		nodes,
		e("TextLabel", {
			Text = ({
				Home = "HOME",
				Guardian = "FLOOR " .. tostring(floor),
				Previous = "FLOOR " .. tostring(floor),
				Continue = "CONTINUE",
				Entrance = "TOWER",
			})[name],
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			TextColor3 = white,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.775),
			Size = UDim2.fromScale(0.65, 0.158),
			BackgroundColor3 = dark,
			BorderSizePixel = 0,
			ZIndex = 12,
		}, {
			e("UICorner", { CornerRadius = UDim.new(0.28, 0) }),
			e("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = tint, Thickness = 5 }),
			e("UIPadding", {
				PaddingTop = UDim.new(0.07, 0),
				PaddingBottom = UDim.new(0.07, 0),
				PaddingLeft = UDim.new(0.05, 0),
				PaddingRight = UDim.new(0.05, 0),
			}),
		})
	)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, nodes)
end
-- Owner P10. The stonework belongs to the room. Travel glyphs retain their
-- destination colours. Cool and warm practicals stay out of the fighting lane.
local finishes = {
	-- plinth, trim, lamp glass, crown, ribs, blade, trim material
	{ "23385B", "EBAB46", "FFE5A2", "Gauge",  9, 1.2, Enum.Material.Metal },
	{ "24483D", "AE723C", "B2FFAC", "Frond",  7, 2.3, Enum.Material.Wood },
	{ "0E7075", "F3B64B", "FFF1A0", "Sun",   11, 2.3, Enum.Material.Sandstone },
	{ "345089", "BED9F3", "7CF5FF", "Frost",  7, 3.3, Enum.Material.Ice },
	{ "481E2C", "BD6937", "FF8A38", "Kiln",   5, 1.7, Enum.Material.DiamondPlate },
	{ "14584D", "C3924B", "8BFFD0", "Spring", 7, 1.5, Enum.Material.Marble },
	{ "362545", "DB855E", "FC99FF", "Coil",   9, 2.7, Enum.Material.Metal },
	{ "233556", "9FAEC3", "91D8FF", "Keep",   5, 2.0, Enum.Material.Slate },
	{ "34265E", "D7AC64", "C7B5FF", "Orbit",  9, 1.6, Enum.Material.Metal },
	{ "664055", "FFCC70", "C1FFE7", "Seal",  11, 3.0, Enum.Material.Marble },
}
local runes = require(feedback:WaitForChild("FeedbackVfxSheets")).GateRunes

local function threshold(m, gate, f, scale, plan)
	local row = finishes[plan.index]
	local base, trim, glass, theme, ribs, blade, surface = table.unpack(row)
	if m.Name == "Surrender" then
		base, trim, glass = "641331", "D82A34", "FF5548"
	end
	local frame = group(m, theme .. "Frame")
	local function build(host, key, pivot, size, color, material)
		local cf = f * (C(pivot.Position * scale) * pivot.Rotation)
		local p = piece(host, key, size * scale, cf, color)
		p.Material = material
		p.Reflectance = if material == Enum.Material.Metal then 0.09 else 0
		return p
	end
	-- Two separate feet hold the arc on either side of the opening.
	for _, side in { -1, 1 } do
		local foot = C(side * 9.95, 0, -0.65)
		build(frame, "Foot", foot * C(0, 0.63, 0), V(3.6, 1.26, 3.3), base, surface)
		build(frame, "Sock", foot * C(0, 1.56, 0), V(3.15, 0.6, 2.95), trim, Enum.Material.Metal)
		build(frame, "Jamb", foot * C(0, 6.58, 0), V(2.2, 9.44, 2.12), base, surface)
		build(frame, "Cap", foot * C(0, 11.65, 0), V(2.76, 0.7, 2.64), trim, Enum.Material.Metal)
		build(frame, "Fillet", foot * C(0, 6.6, 1.22), V(1.18, 7.85, 0.32), trim, Enum.Material.Metal)
		local light = build(frame, "Beacon", foot * C(0, 6.6, 1.51), V(0.6, 7, 0.26), glass, Enum.Material.Neon)
		local glow = Instance.new("PointLight")
		glow.Color = light.Color
		glow.Range = 14 * scale
		glow.Brightness = if m.Name == "Guardian" then 1.8 else 0.98
		glow.Parent = light
	end
	-- Separate angled voussoirs with clear radial joints, set behind the
	-- portal plane. Short and long outer keys give each floor its own crest.
	local centre = C(0, 12, -0.65)
	local step = pi / ribs
	local width = 17.64 * math.tan(step / 2)
	for i = 1, ribs do
		local d = i - (ribs + 1) / 2
		local spoke = centre * A(0, 0, d * step)
		build(frame, "Arch", spoke * C(0, 9.94, 0), V(width, 2.12, 1.76), base, surface)
		build(frame, "Lip", spoke * C(0, 9.95, 1.04), V(width * 0.9, 1.16, 0.32), trim, Enum.Material.Metal)
		local length = if d == 0 then blade + 0.76 elseif d % 2 == 0 then blade else blade * 0.54
		local thin = theme == "Sun" or theme == "Coil" or theme == "Seal"
		local accent = build(frame, "Finial", spoke * C(0, 11 + length / 2, 0),
			V(if thin then 0.84 else width * 0.48, length, 1.04), trim, Enum.Material.Metal)
		if theme == "Frost" or theme == "Frond" or theme == "Sun" then
			accent.Shape = Enum.PartType.Wedge
			accent.CFrame *= A(0, if d < 0 then pi / 2 else -pi / 2, 0)
		end
		local stud = build(frame, "Cabochon", spoke * C(0, 9.95, 1.43) * A(0, pi / 2, 0),
			V(0.46, 0.75, 0.75), glass, Enum.Material.Neon)
		stud.Shape = if theme == "Orbit" or theme == "Spring" then Enum.PartType.Ball else Enum.PartType.Cylinder
	end
	if gate then
		-- An inset boss and split metal straps replace the blank shutter.
		for _, side in { -1, 1 } do
			build(gate, "Strap", C(side * 4.8, 8, 0.43), V(4.8, 0.72, 0.26), trim, Enum.Material.Metal)
		end
		local hub = C(0, 8, 0.55) * A(0, pi / 2, 0)
		local disk = build(gate, "Medallion", hub, V(0.5, 5.2, 5.2), trim, Enum.Material.Metal)
		disk.Shape = Enum.PartType.Cylinder
		local seal = build(gate, "Shield", C(0, 8, 1.05) * A(0, 0, pi / 4), V(3, 3, 0.5), base, surface)
		seal.CastShadow = true
	end
	return frame
end

-- The seal and its shutter move only on the first earned opening. The
-- two authoritatively replicated values (stage and checkpoint) can arrive
-- in either order. No delayed tasks survive an interrupted reveal.
local function unlock(gate, surround, loops, f, scale)
	local pulse = require(feedback.FeedbackVfxSheets).GateOpenPulse
	local shield, disk, panel = gate.Shield, gate.Medallion, gate.Shutter
	local face = shield.CFrame
	local bars, keys, pages, casing = {}, {}, {}, {}
	for _, part in gate.Portal:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(casing, part)
		end
	end
	for _, part in gate:GetChildren() do
		if part.Name == "Strap" then
			table.insert(bars, { part, part.CFrame, part.Size })
		end
	end
	for _, part in surround:GetChildren() do
		if part.Name == "Arch" or part.Name == "Lip" or part.Name == "Cabochon" or part.Name == "Finial" then
			local p = f:PointToObjectSpace(part.Position) / scale
			local order = math.atan2(p.Y - 12, math.abs(p.X)) / (pi / 2)
			table.insert(keys, { part, part.CFrame, order })
		end
	end
	-- Reuse both Niagara take-05 sheets on the existing court-aligned
	-- mounts, underneath the fixed-size destination caption.
	for i, layer in pulse.layers do
		local plane = loops[i].plane
		local binding = { layer, table.unpack(layer.chain) }
		for page, asset in binding do
			local image = Instance.new("ImageLabel")
			image.Name = asset.file
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Image = asset.id
			image.ImageRectSize = Vector2.new(256, 256)
			image.ImageTransparency = 1
			image.ZIndex = 4
			image.Parent = plane.Parent
			table.insert(pages, { image, page })
		end
	end
	local function ease(x)
		x = math.clamp(x, 0, 1)
		return x * x * (3 - 2 * x)
	end
	local function pose(t, reduced)
		local turn = ease(t / 0.4)
		local retract = ease((t - 0.23) / 0.32)
		local lift = if reduced then 1 else ease((t - 0.4) / 0.42)
		shield.CFrame = face * C(0, 0, turn * scale * 0.8) * A(0, 0, turn * pi * 0.75)
		shield.Color = panel.Color:Lerp(Color3.fromHex("89FFB6"), turn)
		shield.Transparency = retract
		disk.Transparency = retract
		for _, bar in bars do
			local part, cf, size = table.unpack(bar)
			local side = math.sign(f:PointToObjectSpace(cf.Position).X)
			local width = size.X * (1 - 0.99 * retract)
			part.CFrame = cf * C(side * (size.X - width) / 2, 0, 0)
			part.Size = V(width, size.Y, size.Z)
			part.Transparency = retract
		end
		for _, part in casing do
			part.LocalTransparencyModifier = if t >= 0.48 or reduced then 1 else 0
		end
		local height = (14 - 13.98 * lift) * scale
		panel.Size = V(15 * scale, height, 0.6 * scale)
		panel.CFrame = f * C(0, 14 * scale - height / 2, 0)
		if lift >= 1 then
			gate.Parent = nil
		end
		for _, key in keys do
			local part, cf, order = table.unpack(key)
			local u = if reduced then 1 else math.clamp((t - 0.45 - order * 0.33) / 0.42, 0, 1)
			part.LocalTransparencyModifier = 1 - ease(u * 2.5)
			local offset = if u == 1 then 0 else 1.6 * (1 - u) ^ 2 - 0.35 * math.sin(u * pi)
			part.CFrame = cf + (cf.Position - (f * V(0, 12 * scale, -0.65 * scale))).Unit * offset * scale
		end
		local frame = math.floor(t * pulse.fps)
		for _, pair in pages do
			local img, page = table.unpack(pair)
			if t > 0 and frame < pulse.frames and page == 1 + math.floor(frame / 16) then
				img.ImageRectOffset = Vector2.new(frame % 4 * 256, math.floor(frame / 4) % 4 * 256)
				img.ImageTransparency = if reduced or settings.ReduceFlashes() then 0.84 else 0.12
			else
				img.ImageTransparency = 1
			end
		end
	end
	return function(t, reduced)
		-- A cancelled opening also needs a fully formed arch on re-entry.
		pose(t, reduced)
		if t == 0 then
			for _, key in keys do
				key[1].CFrame = key[2]
				key[1].LocalTransparencyModifier = 0
			end
		end
	end
end

local portals = {}
local function portal(parent, name, f, scale, kind)
	local m = group(parent, name)
	m.WorldPivot = f
	local plan = plans[parent.Name]
	local gate
	if kind == "Closed" then
		local shutter = finishes[plan.index][1]
		gate = group(m, "Recess")
		-- Closed wall recess only. No destination cue until the exit is available.
		place(gate, "Portal", f, scale)
		piece(gate, "Shutter", V(15, 14, 0.6) * scale, f * C(0, 7 * scale, 0), shutter)
		if plan.key == "ReclaimYard" or plan.key == "ConductorTerrace" or plan.key == "BulwarkSpan" or plan.key == "MeridianReach" or plan.key == "SealSpire" then
			-- The open sky shows through the two shoulders above the
			-- rectangular shutter. Fit flush returns under the sloped jambs.
			piece(gate, "Lintel", V(9, 4.5, 0.6) * scale, f * C(0, 16.25 * scale, 0), shutter)
			for _, side in { -1, 1 } do
				local cheek = piece(gate, "Shoulder", V(0.6, 3.6, 3) * scale,
					f * C(side * 6 * scale, 15.8 * scale, 0) * A(0, -side * pi / 2, 0), shutter)
				cheek.Shape = Enum.PartType.Wedge
			end
		else
			piece(gate, "Lintel", V(9, 4.6, 0.6) * scale, f * C(0, 16.25 * scale, 0), shutter)
		end
	end
	local surround = if plan then threshold(m, gate, f, scale, plan) else nil
	local escape = name == "Surrender"
	local back = name == "Previous"
	local home = kind == "Home"
	local tint = Color3.fromHex(if escape then "FF2437" elseif home then "209CFF" elseif back then "FFB42F" else "36FD96")
	local dark = Color3.fromHex(if escape then "660518" elseif home then "052463" elseif back then "613205" else "035638")
	local loops, inscriptions = {}, {}
	local active = nil
	local reactRoot, animate, bodyGui, groundGui
	for _, layer in swirl.layers do
		local body = layer.key == "Body"
		local size = if body then V(25, 25, 0.05) else V(20, 0.05, 20)
		local cf = if body then C(0, 10, 0) else C(0, 0.18, 1)
		local p = piece(m, layer.key, size * scale, f * C(cf.Position * scale), navy)
		p.Transparency = 1
		local gui = Instance.new("SurfaceGui")
		gui.Face = if body then Enum.NormalId.Back else Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(640, 640)
		gui.MaxDistance = if escape then 145 elseif plan and parent.Name == plan.courtRoom then 110 else 260
		gui.LightInfluence = 0
		gui.Brightness = 1.45
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
		gui.Active = false
		local plane = Instance.new("Frame")
		plane.Name = "Signal"
		plane.Visible = not gate and not escape
		local center = Vector2.new(0.5, if body then 0.43 else 0.5)
		plane.AnchorPoint = center
		plane.Position = UDim2.fromScale(center.X, center.Y)
		plane.Size = UDim2.fromScale(1, 1)
		plane.BackgroundTransparency = 1
		plane.Parent = gui
		if body then
			local fill = Instance.new("Frame")
			fill.Name = "Iris"
			fill.Size = UDim2.fromScale(0.69, 0.69)
			fill.Position = UDim2.fromScale(0.155, 0.086)
			fill.BorderSizePixel = 0
			fill.BackgroundColor3 = dark
			fill.Parent = plane
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = fill
			local rim = Instance.new("UIStroke")
			rim.Color = tint
			rim.Thickness = 8
			rim.Parent = fill
			animate = atmosphere.Vortex(plane, tint)
			if plan then
				-- Existing Unreal NS_GateRunes take 05. Reuse the authored body
				-- loop at the rim, below the arrows and the native caption.
				local binding = runes.layers[2]
				for _, asset in { binding, table.unpack(binding.chain) } do
					local img = Instance.new("ImageLabel")
					img.Name = asset.file
					img.Size = UDim2.fromScale(0.96, 0.96)
					img.Position = UDim2.fromScale(0.02, -0.048)
					img.BackgroundTransparency = 1
					img.Image = asset.id
					img.ImageColor3 = Color3.fromHex(if escape then "FF7569" else finishes[plan.index][3])
					img.ImageRectSize = Vector2.new(256, 256)
					img.ImageTransparency = 0.999
					img.ZIndex = 4
					img.Parent = plane
					table.insert(inscriptions, img)
				end
				m:SetAttribute("GateRunes", runes.niagara)
			end
			local overlay = Instance.new("Frame")
			overlay.Name = "Mark"
			overlay.Size = UDim2.fromScale(1, 1)
			overlay.BackgroundTransparency = 1
			overlay.ZIndex = 5
			overlay.Parent = plane
			reactRoot = render.createRoot(overlay)
			-- WorldUI inspects SurfaceGui descendants at insertion. Wait for the
			-- React label before exposing the completed surface to Workspace.
			bodyGui = gui
			local function attach()
				if p.Parent and not gui.Parent and gui:FindFirstChildWhichIsA("TextLabel", true) then
					gui.Parent = p
				end
			end
			gui.DescendantAdded:Connect(function(child)
				if child:IsA("TextLabel") then
					task.defer(attach)
				end
			end)
			-- Up and down signs name the floor they lead to.
			local floor = plan and plan.bossFloor
			if floor and back then
				floor = if parent.Name == plan.mobRoom then plan.mobFloor - 1 else plan.mobFloor
			end
			reactRoot:render(glyph(name, dark, floor))
		else
			groundGui = gui
			gui.MaxDistance = 1000000
			gui.Parent = p
		end
		local sheets = {}
		for i, asset in { layer, layer.chain[1], layer.chain[2] } do
			local img = Instance.new("ImageLabel")
			img.Name = asset.file
			img.BackgroundTransparency = 1
			img.Size = UDim2.fromScale(1, 1)
			img.Image = asset.id
			if body then
				img.Position = UDim2.fromScale(0, -0.135)
			end
			img.ImageColor3 = Color3.fromHex(if escape then "FF303A" elseif home then "78D7FF" elseif back then "FFAE2E" else "58FF86")
			img.ImageRectSize = Vector2.new(256, 256)
			img.ImageTransparency = if body then 0.06 else 0.18
			img.ZIndex = 3
			if i ~= 1 then
				img.ImageTransparency = 0.999
			end
			img.Parent = plane
			table.insert(sheets, img)
		end
		table.insert(loops, { plane = plane, sheets = sheets, alpha = if body then 0.06 else 0.18 })
	end
	groundGui.Enabled = bodyGui.Enabled
	bodyGui:GetPropertyChangedSignal("Enabled"):Connect(function()
		groundGui.Enabled = bodyGui.Enabled
	end)
	m:SetAttribute("Niagara", swirl.niagara)
	m:SetAttribute("Take", swirl.take)
	local reveal = if name == "Continue" then unlock(gate, surround, loops, f, scale) else nil
	local started, closed
	local function aperture(factor, visible, occluded)
		for _, layer in loops do
			local plane = layer.plane
			plane.Visible = visible
			if plane:FindFirstChild("Mark") then
				plane.Mark.Visible = not occluded
			end
			plane.Size = UDim2.fromScale(factor, factor)
		end
	end
	local function setOpen(on, fighting)
		if not fighting then
			local earned = reveal and closed and on
			closed = not on
			if earned then
				started = os.clock()
			end
		end
		if active == on then
			return
		end
		active = on
		if not on then
			started = nil
			if reveal then
				reveal(0, false)
			end
		end
		if gate then
			gate.Parent = if on and not started then nil else m
		end
		if surround then
			surround.Parent = if on and not started then m else nil
		end
		aperture(1, on and not started)
	end
	local prior = -1
	local entranceLabel
	local connection = game:GetService("RunService").Heartbeat:Connect(function()
		if not active then
			return
		end
		if started then
			local reduced = settings.Reduced()
			local t = os.clock() - started
			reveal(t, reduced)
			if reduced or t >= 0.48 then
				surround.Parent = m
				local u = math.clamp((t - 0.48) / 0.72, 0, 1)
				local factor = if reduced or u >= 1 then 1 else 1 + 2.35 * (u - 1) ^ 3 + 1.35 * (u - 1) ^ 2
				aperture(math.max(0.02, factor), true, gate.Parent ~= nil)
			end
			if t >= 1.91 then
				started = nil
			end
		end
		local frame = math.floor(workspace:GetServerTimeNow() * swirl.fps) % swirl.frames
		if settings.Reduced() then
			frame -= frame % 3
		end
		if prior == frame then
			return
		end
		prior = frame
		if name == "Entrance" then
			-- The action prompt takes the place of the TOWER caption at the threshold.
			entranceLabel = entranceLabel or bodyGui:FindFirstChildWhichIsA("TextLabel", true)
			local prompt = player.PlayerGui:FindFirstChild("TowerDoor")
			if entranceLabel then
				entranceLabel.Visible = not (prompt and prompt.Enabled)
			end
		end
		animate(workspace:GetServerTimeNow(), settings.Reduced())
		if surround then
			local rune = math.floor(workspace:GetServerTimeNow() * runes.fps) % runes.frames
			local page = 1 + math.floor(rune / 16)
			for i, img in inscriptions do
				if i == page and img.IsLoaded then
					img.ImageRectOffset = Vector2.new((rune % 4) * 256, (math.floor(rune / 4) % 4) * 256)
					img.ImageTransparency = if settings.Reduced() then 0.78 else 0.42
				else
					img.ImageTransparency = 0.999
				end
			end
		end
		local page = 1 + math.floor(frame / 16)
		for _, layer in loops do
			local sheet = layer.sheets[page]
			sheet.ImageRectOffset = Vector2.new((frame % 4) * 256, (math.floor(frame / 4) % 4) * 256)
			if sheet.IsLoaded then
				for i, v in layer.sheets do
					v.Visible = i == page or not v.IsLoaded
					v.ImageTransparency = if i == page then layer.alpha else 0.999
				end
			end
		end
	end)
	portals[m] = {
		enable = setOpen,
		stop = function()
			connection:Disconnect()
			if surround then
				surround:Destroy()
			end
			if gate then
				gate:Destroy()
			end
			reactRoot:unmount()
			bodyGui:Destroy()
		end,
	}
	setOpen(not gate and not escape, true)
	return m
end
-- The door uses the approved Yard Niagara take, with its own lifetime.
local entrance = game:GetService("ReplicatedStorage"):WaitForChild("TowerTravel", 60):GetAttribute("Entrance")
-- The Niagara surface clears the bezel. Keep the travel origin at the door.
local gate = portal(root, "Entrance", C(entrance - V(0, 0, 3.55)) * A(0, pi, 0), 1.86, "Up")
local spill = Instance.new("PointLight")
spill.Name = "PortalSpill"
spill.Color = Color3.fromHex("44FFAD")
spill.Brightness = 1.65
spill.Range = 22
spill.Parent = gate.Ground
local gateControl = portals[gate]
portals[gate] = nil
-- Layered window views outside the apron. Lightweight distant stand-ins avoid
-- duplicating the live hub's scripts, plot state, UI and collisions.
local function view(m, f, scale, side)
	local function box(n, x, y, z, w, h, d, c)
		return piece(m, n, V(w, h, d) * scale, f * C(x * scale, y * scale, z * scale), c)
	end
	for i = -4, 4 do
		local h = 19 + (3 * i + side) % 5 * 6
		box("Cliff", i * 46, h / 2 - 5, -67, 47, h + 10, 32, "8997A7")
		box("Grass", i * 46, h, -67, 47, 1.7, 33, "74B947")
		box("Trunk", i * 46 + 6, h + 5, -66, 3, 10, 3, "775238")
		box("Leaves", i * 46 + 6, h + 11, -66, 14, 10, 14, "359156")
	end
	-- Frame the plaza between mullions.
	f = f * C(32 * scale, 6 * scale, 0)
	local ring = f * C(0, 5 * scale, -39 * scale)
	for i = 1, 16 do
		local a = ring * A(0, i * pi / 8, 0) * C(0, 0, 27 * scale)
		piece(m, "HubRing", V(11, 4, 6) * scale, a, navy)
		piece(m, "RingLight", V(11, 0.8, 6.1) * scale, a * C(0, 2 * scale, 0), "61DDFF")
	end
	box("Hub", 0, 1, -39, 64, 7, 64, "D5E6F1")
	for i = -1, 1, 2 do
		box("Stand", i * 21, 10, -42, 13, 11, 10, "F7E2B8")
		box("Canopy", i * 21, 16, -42, 16, 2.5, 13, "4588DB")
	end
	for i = 1, 4 do
		box("Fir", 0, i * 6 + 7, -38, 26 - 4 * i, 7, 26 - 4 * i, "197759")
		box("Snow", 0, i * 6 + 10, -38, 26 - 4 * i, 1.6, 26 - 4 * i, "E0F2FA")
	end
end
local function shell(m, o, boss)
	local radius, h, count = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local span = radius * 2 / count
	local k = span / 52
	local w, d = if boss then 120 else 184, if boss then 108 else 210
	for side = 0, 3 do
		local a = o * A(0, side * pi / 2, 0) * C(0, 0, -radius)
		local window = side % 2 == 1
		if window then
			view(m, a, k, side)
		end
		for j = 1, count do
			local f = a * C((j - (count + 1) / 2) * span, 0, 0)
			place(m, "Bay", f, k)
			if not window or (not boss and (j == 2 or j == 5)) then
				place(m, "Shutter", f, k)
				if window or j == 1 or j == count then
					place(m, "Dial", f, k)
				end
			end
		end
		if boss then
			piece(m, "Frieze", V(224, 8, 4), a * C(0, 90, -2), navy)
		end
	end
	for i = 1, count - 1 do
		place(m, "Rib", o * C(0, h, -radius + i * span), radius / 156)
	end
	piece(m, "Lantern", V(16, 1, 2 * radius), o * C(0, h - 0.6, 0), "82D9FF", true)
	for _, s in { -1, 1 } do
		piece(m, "Cornice", V(3, 1, 2 * radius), o * C(10 * s, h - 0.8, 0), brass)
		piece(m, "Border", V(1, 0.06, d), o * C((w / 2 - 2) * s, 0.025, 0), brass)
		if not boss then
			piece(m, "Lane", V(0.65, 0.05, d), o * C(s * 15, 0.035, 0), brass)
			piece(m, "LaneTrim", V(1.6, 0.045, d), o * C(s * 16.15, 0.03, 0), steel)
		end
	end
	for x = -math.floor(w / 24), math.floor(w / 24) do
		piece(m, "Joint", V(0.071, 0.018, d), o * C(x * 12, 0.01, 0), "798DA4")
	end
	for z = -math.floor(d / 24), math.floor(d / 24) do
		piece(m, "Joint", V(w, 0.016, 0.071), o * C(0, 0.01, z * 12), "798DA4")
	end
	if boss then
		piece(m, "Recess", V(134, 54, 2), o * C(0, 27, 100), navy)
		for _, s in { -1, 1 } do
			piece(m, "Trim", V(1.4, 54, 1), o * C(66 * s, 27, 98), brass)
			piece(m, "Chamfer", V(18, 1.5, 1), o * C(60 * s, 47, 98) * A(0, 0, -s * pi / 4), brass)
			piece(m, "Reveal", V(1.8, 35, 1), o * C(s * 34, 17.5, 98), steel)
			piece(m, "Sconce", V(4, 10, 2), o * C(34 * s, 36, 97), brass)
			piece(m, "Bulb", V(2.6, 8, 1.5), o * C(34 * s, 36, 95.8), "FFDA73", true)
		end
		piece(m, "Header", V(133, 1.5, 1), o * C(0, 54, 98), brass)
	end
end
local function exits(m, o, boss, slab)
	if boss then
		-- The escape lane lines up with the sleeping guardian, 6 studs
		-- inside the back edge. Its sister exits only exist outside combat.
		portal(m, "Surrender", o * C(slab.Sleeper.Position.X, 0, 48) * A(0, pi, 0), 0.86, "Escape")
		portal(m, "Previous", o * C(36, 0, 48) * A(0, pi, 0), 1, "Closed")
		if slab:FindFirstChild("Continue") then
			portal(m, "Continue", o * C(-36, 0, 48) * A(0, pi, 0), 1, "Closed")
		end
		portal(m, "Home", slab.Home.WorldCFrame * A(0, pi, 0), 1, "Home")
	else
		portal(m, "Guardian", o * C(0, 0, 99) * A(0, pi, 0), 1.6, "Up")
		portal(m, "Home", o * C(67, 0, -99), 1, "Home")
		-- One floor down, mirrored across the arrival. Floor 1 has nothing below it.
		if slab:FindFirstChild("Previous") then
			portal(m, "Previous", o * C(-67, 0, -99), 1, "Down")
		end
	end
end
local masks = { Backdrop = true, LayoutDot = true }
for _, k in { "Home", "Previous", "Continue", "Guardian" } do
	masks[k .. "Post"] = true
	masks[k .. "Pad"] = true
end
local originals = tower:WaitForChild("Interiors")
local displays = game:GetService("ReplicatedStorage"):WaitForChild("YardDisplays")
local stages = { "Sleep", "Wake", "Fighting", "Victory", "Replay" }
local bossChest = require(feedback:WaitForChild("BossChest"))
local actors, stopPose, cradle, chest, court
local function sleeping(head)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SleepBillboard"
	gui.Size = UDim2.fromOffset(102, 94)
	gui.StudsOffsetWorldSpace = V(0, head.Size.Y * 1.48, 0)
	gui.Adornee = head
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	local marks = {}
	for i = 1, 3 do
		local z = Instance.new("TextLabel")
		z.Name = "Drift" .. i
		z.Text = "Z"
		z.TextColor3 = Color3.fromHex("D7FCFF")
		z.Font = Enum.Font.GothamBlack
		z.BackgroundTransparency = 1
		z.Size = UDim2.fromOffset(44, 44)
		z.AnchorPoint = Vector2.new(0.5, 0.5)
		local out = Instance.new("UIStroke")
		out.Color = Color3.fromHex("092050")
		out.Thickness = 2.5
		out.Parent = z
		z.Parent = gui
		marks[i] = z
	end
	gui.Parent = head
	local function drift()
		local t = if settings.Reduced() then 0.16 else os.clock() * 0.38
		for i, z in marks do
			local u = (t + i / 3) % 1
			z.Position = UDim2.fromScale(0.34 + 0.61 * u - 0.09 * math.sin(u * 6.28), 0.93 - 0.89 * u)
			z.Rotation = 15 * math.cos(u * 5)
			z.TextSize = 20 + 20 * u
			z.TextTransparency = 1 - math.clamp(math.min(u, 1 - u) * 14, 0, 1)
			z.UIStroke.Transparency = z.TextTransparency
		end
	end
	drift()
	local conn = game:GetService("RunService").Heartbeat:Connect(drift)
	return function()
		conn:Disconnect()
		gui:Destroy()
	end
end
-- Cache only the room builder's local floor dressing. Combat targets, the
-- collidable slab, scenery beyond the arena and telegraphs have other owners.
local surfaceArt = {}
local function rememberFloor(m, slab)
	local bounds = slab.Size / 2
	for _, part in m:GetDescendants() do
		if part:IsA("BasePart") then
			local p = slab.CFrame:PointToObjectSpace(part.Position)
			if math.abs(p.X) <= bounds.X and math.abs(p.Z) <= bounds.Z
				and p.Y >= bounds.Y - 0.1 and p.Y <= bounds.Y + 18 then
				surfaceArt[part] = part.LocalTransparencyModifier
			end
		end
	end
end
-- Keep the pack clear on both faces. Each band ends at the next band's
-- underside, and the inset lamps sit outside the narrow drum.
local function pedestal(m, f, plan)
	local deck = group(m, "Cradle")
	deck.WorldPivot = f
	local base, metal, light = table.unpack(finishes[plan.index], 1, 3)
	local function band(name, y, height, width, color, material)
		local part = piece(deck, name, V(height, width, width), f * C(0, y + height / 2, 0) * A(0, 0, pi / 2), color)
		part.Shape = Enum.PartType.Cylinder
		part.Material = material
		if material == Enum.Material.Metal then
			part.Reflectance = 0.085
		end
		return part
	end
	band("Foot", 0, 0.48, 15.2, base, Enum.Material.Metal)
	band("Step", 0.48, 0.34, 14.6, metal, Enum.Material.Metal)
	band("Shadow", 0.82, 0.25, 13.6, navy, Enum.Material.Metal)
	band("Drum", 1.07, 1.15, 12.6, base, Enum.Material.Metal)
	for i = 1, 16 do
		local socket = f * A(0, i * pi / 8, 0) * C(0, 1.65, 6.32)
		local cap = piece(deck, "Plate", V(1.92, 0.86, 0.34), socket, metal)
		cap.Material = Enum.Material.Metal
		piece(deck, "Inlay", V(if i % 4 == 0 then 1.42 else 0.74, 0.22, 0.08), socket * C(0, 0, 0.206), light, true)
	end
	band("Lip", 2.22, 0.37, 13.8, metal, Enum.Material.Metal)
	band("Light", 2.59, 0.16, 13.28, light, Enum.Material.Neon)
	band("Landing", 2.75, 0.25, 12.4, base, Enum.Material.Metal)
	return deck
end
local function show(stage)
	if not actors or not table.find(stages, stage) then
		return
	end
	if stopPose then
		stopPose()
		stopPose = nil
	end
	local win = stage == "Victory" or stage == "Replay"
	local combat = stage == "Fighting"
	local focus = stage == "Wake" or combat
	local up = floors.CanAdvance(currentPlan.bossFloor, player:GetAttribute("TowerCheckpoint"))
	for model, record in portals do
		local available = model.Name == "Home" or model.Name == "Previous" or (model.Name == "Continue" and up)
		local escape = model.Name == "Surrender"
		local visible = if escape then focus else not focus
		record.enable(visible and (escape or available == true), focus)
		-- Remove closed shutters too. Keep the controls for a win or retry.
		model.Parent = if visible then court else nil
	end
	for part, original in surfaceArt do
		part.LocalTransparencyModifier = if focus then 1 else original
	end
	-- Hand off to the attackable personal rig. Never leave an extra sleeper in its place.
	actors.Parent = if win or combat then nil else court
	cradle.Parent = if stage == "Sleep" then court else nil
	chest.Rest(win, court)
	if not win and not combat then
		local began = if stage == "Wake" then player:GetAttribute("TowerWakeAt") else nil
		local stop = guardian.Play(actors, stage, began)
		local stopZ = if stage == "Sleep" then sleeping(actors.Head) else nil
		stopPose = function()
			if stopZ then
				stopZ()
			end
			stop()
		end
	end
	atmosphere.SetStage(if win then "Victory" elseif combat then "Wake" else stage)
	court:SetAttribute("Scene", stage)
end
local function liveScene()
	return ({ Waking = "Wake", Fighting = "Fighting", FirstWin = "Victory", Victory = "Replay" })[player:GetAttribute(
		"TowerStage"
	)] or "Sleep"
end
player:GetAttributeChangedSignal("TowerStage"):Connect(function()
	if court and actors then
		show(liveScene())
	end
end)
-- The clear and the visit can replicate in either order. Update just the
-- shutter, without restarting the guardian pose or the reward animation.
player:GetAttributeChangedSignal("TowerCheckpoint"):Connect(function()
	if court and currentPlan then
		local exit = court:FindFirstChild("Continue")
		if exit and portals[exit] then
			portals[exit].enable(floors.CanAdvance(currentPlan.bossFloor, player:GetAttribute("TowerCheckpoint")))
		end
	end
end)
local function scene(m, slab)
	court = m
	local f = slab.Pedestal.WorldCFrame * A(0, pi, 0)
	cradle = pedestal(m, f, currentPlan)
	chest = bossChest.Build(currentPlan.index, slab.Pedestal.WorldCFrame, finishes[currentPlan.index])
	chest.court = m
	local rig = displays:WaitForChild(currentPlan.guardian):Clone()
	rig:ScaleTo(rig:GetScale() * 1.65)
	actors = guardian.Stage(rig, slab.Sleeper.WorldCFrame, m)
	show(liveScene())
end
local terrace = require(systems:WaitForChild("TerraceKit"))()
terrace.install(tower, root)
local rime = require(systems:WaitForChild("RimeArray"))
local polar = require(systems:WaitForChild("RimeKit"))()
polar.install(tower, root)
atmosphere.PrepareReflection()
local foundry = require(systems:WaitForChild("CinderWorks"))
local ironworks = require(systems:WaitForChild("CinderKit"))()
ironworks.install(tower, root)
local reservoir = require(systems:WaitForChild("ReclaimYard"))
local jade = require(systems:WaitForChild("ReclaimKit"))()
jade.install(tower, root)
local conductor = require(systems:WaitForChild("ConductorTerrace"))
local coils = require(systems:WaitForChild("ConductorKit"))()
coils.install(tower, root)
local bulwark = require(systems:WaitForChild("BulwarkSpan"))
local ramparts = require(systems:WaitForChild("BulwarkKit"))()
ramparts.install(tower, root)
local meridian = require(systems:WaitForChild("MeridianReach"))
local observatory = require(systems:WaitForChild("MeridianKit"))()
observatory.install(tower, root)
local summit = require(systems:WaitForChild("SealSpire"))
local sanctum = require(systems:WaitForChild("SealKit"))()
sanctum.install(tower, root)
local stopAudio = atmosphere.Start()
local current, mask, zone
local function clear()
	table.clear(surfaceArt)
	for model, record in portals do
		record.stop()
		model:Destroy()
	end
	table.clear(portals)
	if mask then
		mask:Disconnect()
		mask = nil
	end
	if stopPose then
		stopPose()
		stopPose = nil
	end
	for _, obj in { actors, cradle } do
		if obj then
			obj:Destroy()
		end
	end
	if chest then
		chest.Destroy()
	end
	actors, cradle, chest, court = nil, nil, nil, nil
	if current then
		current:Destroy()
		current = nil
	end
	atmosphere.SetStage("Sleep")
end
local busy = false
local function update()
	local ch = player.Character
	local hr = ch and ch:FindFirstChild("HumanoidRootPart")
	local p = hr and hr.Position
	local key
	for _, folder in roots do
		key = folder:GetAttribute("Preparing")
		if key then
			break
		end
	end
	if not key and p then
		for name in plans do
			local original = originals:FindFirstChild(name)
			local slab = original and original:FindFirstChild("Floor")
			if slab and math.abs(p.X - slab.Position.X) < 175 and math.abs(p.Z - slab.Position.Z) < 145 then
				key = name
				break
			end
		end
	end
	if busy or key == zone then
		return
	end
	local original = key and originals:FindFirstChild(key)
	if
		key
		and (
			not original
			or not original:FindFirstChild("Floor")
			or (
				key == plans[key].courtRoom
				and (
					not original.Floor:FindFirstChild("Sleeper")
					or not original.Floor:FindFirstChild("Home")
					or not original.Floor:FindFirstChild("Pedestal")
				)
			)
		)
	then
		return
	end
	busy = true
	clear()
	zone = key
	if key then
		currentPlan = plans[key]
		guardian = if currentPlan.index == 1 then yardGuardian else performances
		local boss = key == currentPlan.courtRoom
		local slab = original.Floor
		local o = C(slab.Position.X, 0, slab.Position.Z)
		local m = group(roots[currentPlan.key], key)
		current = m
		mask = hideOriginal(original, masks)
		if currentPlan.index == 1 then
			shell(m, o, boss)
		elseif currentPlan.key == "RimeArray" then
			rime.Build(m, o, boss, polar, slab)
		elseif currentPlan.key == "CinderWorks" then
			foundry.Build(m, o, boss, ironworks, slab)
		elseif currentPlan.key == "ReclaimYard" then
			reservoir.Build(m, o, boss, jade, slab)
		elseif currentPlan.key == "ConductorTerrace" then
			conductor.Build(m, o, boss, coils, slab)
		elseif currentPlan.key == "BulwarkSpan" then
			bulwark.Build(m, o, boss, ramparts, slab)
		elseif currentPlan.key == "MeridianReach" then
			meridian.Build(m, o, boss, observatory, slab)
		elseif currentPlan.key == "SealSpire" then
			summit.Build(m, o, boss, sanctum, slab)
		else
			rooms.Build(m, o, boss, currentPlan.key, terrace, slab)
		end
		if boss then
			rememberFloor(m, slab)
		end
		exits(m, o, boss, slab)
		if boss then
			scene(m, slab)
		end
		m:SetAttribute("Finish", finishes[currentPlan.index][4])
		m:SetAttribute("Ready", true)
	end
	busy = false
end
for _, folder in roots do
	folder:GetAttributeChangedSignal("Preparing"):Connect(update)
end
local tickTime = 0
local link = game:GetService("RunService").Heartbeat:Connect(function(dt)
	tickTime += dt
	if tickTime > 0.1 then
		tickTime = 0
		update()
	end
end)
script.Destroying:Connect(function()
	link:Disconnect()
	gateControl.stop()
	seam:Disconnect()
	facade:Destroy()
	clear()
	stopAudio()
	for _, folder in roots do
		folder:Destroy()
	end
end)
