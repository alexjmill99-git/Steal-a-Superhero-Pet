--!nonstrict
-- Individual tree lights are read from the owner's saved bank receipt state.
local RunService = game:GetService("RunService")
-- Reuse the generated shape templates, including the low-memory wedge renderer.
local shape
local function runSeason()
	local player = game:GetService("Players").LocalPlayer
	local Settings = require(script.Parent.feedback.Settings)
	local atmosphere = require(script.Parent.feedback.ZoneAtmosphere)
	local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
	local rgb = Color3.fromHex
	local neon = Enum.Material.Neon
	local smooth = Enum.Material.SmoothPlastic
	local pi = math.pi
	local tau = pi * 2
	local snow = "EDF8FF"
	local gold = "FFB82F"
	local fir = "086354"
	local scene = Instance.new("Folder")
	scene.Name = "ChristmasPlaza"
	local function part(parent, name, cf, size, color, material, custom)
		local p = custom or Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = material or smooth
		p.Color = rgb(color)
		p.Size = size
		p.CFrame = cf
		p.Parent = parent
		return p
	end
	local function ball(parent, name, f, size, tint, mat)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		-- Native balls render at their smallest diameter. Keep flattened mask,
		-- ribbon and holly silhouettes without adding meshes to every bulb.
		if math.max(size.X, size.Y, size.Z) > 1.6 * math.min(size.X, size.Y, size.Z) then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		return part(parent, name, f, size, tint, mat, p)
	end
	local function disc(parent, f, r, h, tint, mat)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		return part(parent, "Roundel", f * A(0, 0, pi / 2), V(h, 2 * r, 2 * r), tint, mat, p)
	end
	local function wire(parent, a, b, r, tint, mat)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		local f = CFrame.lookAt(a:Lerp(b, 0.5), b) * A(0, pi / 2, 0)
		return part(parent, "Tinsel", f, V((b - a).Magnitude + 0.04, r, r), tint, mat, p)
	end
	local function gift(parent, f, s, wrap, bow)
		local function box(name, y, x, h, z, tint)
			part(parent, name, f * C(0, y * s, 0), V(x, h, z) * s, tint)
		end
		box("Present", 0.45, 1, 0.9, 1, wrap)
		box("Lid", 0.84, 1.06, 0.19, 1.06, wrap)
		box("Ribbon", 0.48, 0.16, 0.95, 1.08, bow)
		box("Ribbon", 0.48, 1.08, 0.955, 0.16, bow)
		for _, k in { -1, 1 } do
			ball(parent, "Loop", f * C(k * 0.16 * s, 1.05 * s, 0) * A(0, 0, k * 0.48), V(0.43, 0.18, 0.24) * s, bow)
		end
		ball(parent, "Knot", f * C(0, 1.04 * s, 0), V(0.21, 0.19, 0.25) * s, bow)
	end
	local function chain(parent, start, finish, sag, n)
		local previous = start
		for i = 1, n do
			local t = i / n
			local pos = start:Lerp(finish, t) - V(0, 4 * t * (1 - t) * sag, 0)
			wire(parent, previous, pos, 0.23, fir)
			ball(
				parent,
				"FairyLight",
				C(pos - V(0, 0.19, 0)),
				V(0.36, 0.52, 0.36),
				({ "FFE491", "FF4946", "FFE5A0", "49F4D4" })[i % 4 + 1],
				neon
			)
			previous = pos
		end
	end
	local snowFolder = Instance.new("Folder")
	snowFolder.Name = "WinterWeather"
	snowFolder.Parent = workspace
	local weather = atmosphere(-26, snowFolder)
	local count = 0
	local previousCount = -1
	local giftTier = player:GetAttribute("ChristmasGift")
	local active = false
	local refreshDisplay
	local lastStamp = player:GetAttribute("ChristmasDelivery")
	local function readCount()
		local stamp = player:GetAttribute("ChristmasDelivery") or 0
		return if math.floor(stamp / 10) == math.floor(workspace:GetServerTimeNow() / 86400) then stamp % 10 else 0
	end
	local function update()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local world = workspace:FindFirstChild("WorldReview")
		local hub = world and world:FindFirstChild("Hub")
		local floor = hub and hub:FindFirstChild("CampusFloor")
		local inside = false
		if root and floor and workspace:GetAttribute("ChristmasActive") == true then
			local p = root.Position
			inside = p.Y > -8
				and p.Y < 60
				and p.Z < 260
				and p.Z > -38
				and (p.X ^ 2 + (p.Z - 123) ^ 2 < 166 ^ 2 or (p.Z > 198 and math.abs(p.X) < 116))
		end
		if active ~= inside then
			active = inside
			player:SetAttribute("WinterCampus", inside)
			scene.Parent = if inside then workspace else nil
		end
		weather(
			if root then root.Position else Vector3.zero,
			0.1,
			if inside then ({ 0.28, 0.62, 1 })[Settings.Quality()] else 0
		)
		count = readCount()
		local received = player:GetAttribute("ChristmasGift")
		if refreshDisplay and (previousCount ~= count or received ~= giftTier) then
			giftTier = received
			refreshDisplay(count)
			if lastStamp ~= nil and previousCount >= 0 and count > previousCount then
				local toasts = require(script.Parent.feedback.Toasts)
				toasts.Push(
					"milestone",
					if count == 3 then "Christmas star lit!" else "Light Up the Tree  •  " .. count .. "/3",
					{
						code = "ChristmasDelivery",
						key = "winterTrip",
						detail = if count == 3
							then (giftTier or "Boss") .. " pack sent to Pets!"
							else "Bank a boss pack on each trip home",
					}
				)
			end
			previousCount = count
		end
		lastStamp = player:GetAttribute("ChristmasDelivery")
	end
	local dt = 0
	local heartbeat = RunService.Heartbeat:Connect(function(t)
		dt += t
		if dt >= 0.1 then
			dt = 0
			update()
		end
	end)
	update()

	shape = shape or require(script.Parent.WinterShapes)(part)
	local function tree(parent, base, s, hero)
		disc(parent, base * C(0, 1.9 * s, 0), 0.96 * s, 3.8 * s, "74412B")
		local bands = if hero then 6 else 3
		for index = 1, bands do
			local scale = if hero then 1 else 2
			local k = (index - 1) * scale
			local r = (10.3 - 1.34 * k) * s
			local h = (if hero then 10.6 - 0.45 * k else 14.2) * s
			local start = base * C(0, (2.95 + 4.25 * k) * s, 0) * A(0, k * 0.68, 0)
			shape("Fir", start, V(r, h, r), ({ "075849", "087460", "059078" })[index % 3 + 1], parent)
			shape("Mantle", start, V(r * 1.046, h * 1.015, r * 1.046), snow, parent)
		end
	end
	local base = C(0, 0.21, 123)
	local hero = Instance.new("Model")
	hero.Name = "LightUpTheTree"
	hero.Parent = scene
	disc(hero, base * C(0, 0.11, 0), 11.55, 0.22, "87BAD4")
	disc(hero, base * C(0, 0.24, 0), 11.3, 0.14, snow)
	disc(hero, base * C(0, 0.59, 0), 4.6, 0.75, "A32B3B")
	disc(hero, base * C(0, 1, 0), 4.7, 0.18, gold)
	tree(hero, base, 1, true)
	local sections = { {}, {}, {} }
	local function bind(k, p, tint, off)
		table.insert(sections[k], { p, tint, off })
	end
	local jewels = { "F92F46", "FFB72C", "E11D44", "29CAD3", "FC4861", "FFD76F" }
	for i = 0, 5 do
		local r = 10.3 - 1.34 * i
		local n = 24 - 2 * i
		local k = 1 + math.floor(i / 2)
		local function point(j)
			local a = tau * j / n
			local y = 4.71 + 4.25 * i + 0.53 * math.cos(4 * a + 0.25 * i)
			local radius = r * (1.047 - 0.048 * math.cos(4 * a + 0.25 * i))
			return base * A(0, a, 0) * C(0, y, radius)
		end
		for j = 1, n do
			local pos = point(j)
			local strand = wire(hero, point(j - 1).Position, pos.Position, 0.135, gold)
			bind(k, strand, "FBA028", "AA792F")
			local bulb = ball(hero, "Bulb", pos * C(0, -0.16, 0.035), V(0.65, 0.8, 0.65), gold)
			bind(k, bulb, "FFCF59", "E28B26")
			if j % 2 == 0 then
				local bauble = point(j + 0.5) * C(0, -1.02, 0.04)
				wire(hero, point(j + 0.5).Position, bauble.Position, 0.083, gold)
				local size = 1.62 - i * 0.074
				ball(hero, "Bauble", bauble, V(1, 1, 1) * size, jewels[(j / 2 + i) % 6 + 1])
				disc(hero, bauble * C(0, 0.52 * size, 0), 0.19, 0.27, gold)
				ball(
					hero,
					"Glint",
					bauble * C(-0.17 * size, 0.24 * size, 0.39 * size),
					V(0.17, 0.21, 0.14) * size,
					"FFFAD1",
					neon
				)
			end
		end
	end
	local starFrame = base * C(0, 35.95, 0) * A(0, 0, 0)
	disc(hero, base * C(0, 32.66, 0), 0.24, 4.2, gold)
	shape("Star", starFrame, V(4.12, 4.12, 4.12), "BC6420", hero)
	for _, side in { -1, 1 } do
		local face = shape("Star", starFrame * C(0, 0, 0.26 * side), V(3.87, 3.87, 3.87), gold, hero)
		for _, piece in if type(face) == "table" then face else { face } do
			bind(3, piece, "FFC746", "FFBB37")
		end
	end
	local lamp = Instance.new("PointLight")
	lamp.Color = rgb("FFD780")
	lamp.Range = 19
	lamp.Brightness = 0
	lamp.Parent = part(hero, "StarLight", starFrame, V(0.1, 0.1, 0.1), gold)
	for i = 1, 11 do
		local f = base * A(0, tau * i / 11, 0) * C(0, 0.34, if i % 2 == 1 then 8.84 else 9.86) * A(0, i * 0.73, 0)
		gift(
			hero,
			f,
			1.45 + (i % 3) * 0.53,
			({ "C42742", "0D9492", "295FBB", "FFB12F" })[i % 4 + 1],
			if i % 2 == 1 then "FFE794" else "FFFAEF"
		)
	end
	local board = base * A(0, -math.pi, 0) * C(0, 4.05, 12.4)
	for _, x in { -5.3, 5.3 } do
		disc(hero, board * C(x, -3.9, 0), 0.59, 0.28, gold)
		for j = 0, 4 do
			disc(hero, board * C(x, -3.62 + 0.32 * j, 0), 0.31, 0.32, if j % 2 == 0 then "C51435" else snow)
		end
	end
	part(hero, "CherryFrame", board, V(13.26, 5.47, 0.49), "B51A35")
	part(hero, "Gilt", board, V(12.89, 5.08, 0.55), gold)
	part(hero, "Cap", board * C(0, 2.8, 0), V(13.56, 0.32, 0.88), snow)
	-- Three sockets can be read from spawn, even when the lettering is small.
	for k = 1, 3 do
		local socket = board * C((k - 2) * 1.62, 2.92, 0)
		ball(hero, "Brass", socket, V(1.49, 1.49, 0.92), gold)
		for _, side in { -1, 1 } do
			local lens = ball(hero, "TripLight", socket * C(0, 0, side * 0.31), V(1.21, 1.21, 0.72), fir)
			bind(k, lens, "FFE77C", "15465A")
			ball(hero, "Glint", socket * C(-0.19, 0.22, side * 0.62), V(0.23, 0.23, 0.1), snow)
		end
	end
	for _, side in { -1, 1 } do
		for _, x in { -6, 6 } do
			local knot = board * C(x, 2.54, side * 0.48)
			for _, dir in { -1, 1 } do
				ball(hero, "Holly", knot * C(dir * 0.64, 0.22, 0) * A(0, 0, dir * 0.45), V(1.78, 0.8, 0.5), "078253")
			end
			for _, offset in { V(-0.35, 0.06, 0), V(0.35, 0.06, 0), V(0, -0.43, 0) } do
				ball(hero, "Berry", knot * C(offset + V(0, 0, 0.22 * side)), V(0.78, 0.78, 0.7), "EE2244")
			end
		end
	end
	local function label(gui, y, h, str, color)
		local l = Instance.new("TextLabel")
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = rgb(color)
		l.Position = UDim2.fromScale(0.025, y)
		l.Size = UDim2.fromScale(0.95, h)
		l.Text = str
		l.TextScaled = true
		l.BackgroundTransparency = 1
		l.Parent = gui
		return l
	end
	local lines = {}
	for _, s in { -1, 1 } do
		local face = part(
			hero,
			"Enamel",
			board * C(0, 0, s * 0.29) * A(0, if s == 1 then pi else 0, 0),
			V(12.51, 4.72, 0.13),
			"063D40"
		)
		local sign = Instance.new("SurfaceGui")
		sign.Face = Enum.NormalId.Front
		sign.CanvasSize = Vector2.new(988, 373)
		sign.LightInfluence = 0
		sign.MaxDistance = 85
		sign.Active = false
		label(sign, 0.053, 0.31, "LIGHT UP THE TREE", "FFE187")
		table.insert(lines, label(sign, 0.388, 0.24, "", "FFFFFF"))
		table.insert(lines, label(sign, 0.691, 0.24, "", "72FFD1"))
		sign.Parent = face
	end
	refreshDisplay = function(n)
		for k, section in sections do
			for _, row in section do
				row[1].Material = if k <= n then neon else smooth
				row[1].Color = rgb(if k <= n then row[2] else row[3])
			end
		end
		lamp.Brightness = if n >= 3 then 0.88 else 0
		for i, l in lines do
			l.Text = if i % 2 == 1
				then (if n == 3 then "3/3   •   Star lit!" else "Bring a boss pack home")
				else (if n == 3
					then (giftTier or "Boss") .. " pack sent to Pets!"
					else n .. "/3 trips   •   Daily zone pack")
		end
		hero:SetAttribute("Lights", n)
	end
	refreshDisplay(count)
	previousCount = count

	-- A masked snow hero waves from the gap between the two western stalls.
	-- Keep the figure behind the shopping path and away from vendor triggers.
	local function snowHero(frame)
		local model = Instance.new("Model")
		model.Name = "SnowPatrol"
		local red, ink, cream = "E42040", "112C59", "FFF6E6"
		local function puff(name, offset, size, tint)
			return ball(model, name, frame * offset, size, tint)
		end
		disc(model, frame * C(0, 0.09, 0), 2.66, 0.26, "CCEBF9")
		puff("Drift", C(0, 0.2, 0), V(5.4, 1.14, 4.8), snow)
		puff("Base", C(0, 1.67, 0), V(4.37, 3.88, 4.37), snow)
		puff("Coat", C(0, 3.86, 0), V(3.49, 3.48, 3.49), snow)
		for i = 1, 3 do
			puff("Coal", C(0, 4.16 - (i - 1) * 0.56, if i == 3 then -1.54 else -1.72), V(0.35, 0.34, 0.2), ink)
		end
		disc(model, frame * C(0, 5.01, 0), 1.63, 0.65, red)
		disc(model, frame * C(0, 4.82, 0), 1.65, 0.1, gold)
		local tail = frame * C(1.04, 4.92, -1.37) * A(0, 0, 0.24)
		part(model, "Scarf", tail * C(0, -0.94, 0), V(0.69, 1.96, 0.26), red)
		for _, y in { -1.43, -1.68 } do
			part(model, "Stripe", tail * C(0, y, 0), V(0.71, 0.1, 0.28), gold)
		end
		local head = C(0, 6.42, 0) * A(0, 0, -0.14)
		puff("Head", head, V(3.54, 3.31, 3.54), snow)
		puff("Visor", head * C(0, 0.08, -1.39), V(3.38, 1.13, 0.95), ink)
		for _, side in { -1, 1 } do
			local eye = head * C(side * 0.74, 0.14, -1.81) * A(0, -side * 0.23, side * 0.19)
			puff("Eye", eye, V(0.82, 0.41, 0.13), "88E8FF")
			puff("Reflection", eye * C(-0.05, 0.05, -0.05), V(0.58, 0.22, 0.12), "FFFFFF")
			local from = V(side * 1.31, 4, 0)
			local elbow = V(side * 2.32, 4.34, 0)
			local hand = V(side * 2.91, if side == 1 then 5.68 else 3.68, -0.33)
			wire(model, frame * from, frame * elbow, 0.24, "743827")
			wire(model, frame * elbow, frame * hand, 0.21, "743827")
			local mitten = C(hand) * A(0, 0, if side == 1 then -0.45 else 0.67)
			puff("Mitten", mitten, V(0.86, 1.12, 0.84), red)
			puff("Thumb", mitten * C(-0.42, 0, -0.06), V(0.44, 0.58, 0.45), red)
			disc(model, frame * mitten * C(0, if side == 1 then -0.42 else 0.42, 0), 0.49, 0.32, cream)
		end
		puff("Carrot", head * C(0, -0.21, -1.98) * A(0, 0.36, 0), V(0.44, 0.44, 1.17), "FF8526")
		for i = -2, 2 do
			puff("Smile", head * C(i * 0.28, -0.75 + i * i * 0.056, -1.55), V(0.145, 0.145, 0.15), ink)
		end
		local hat = head * C(0, 1.08, 0)
		puff("Beanie", hat * C(0, 0.45, 0), V(3.36, 2.15, 3.36), red)
		disc(model, frame * hat, 1.84, 0.48, cream)
		disc(model, frame * hat * C(0, 0.52, 0), 1.71, 0.18, gold)
		puff("Pompom", hat * C(0, 1.63, 0), V(1.15, 1.15, 1.15), cream)
		model.Parent = scene
	end
	snowHero(C(-66, 0, 235) * A(0, -0.13, 0))

	-- Match each streamed prop's local axes. No edits to the original floor, vendor, or plot.
	-- Snow is trim: it caps trees, ledges, roofs and rails. Lawns, paving and pen floors keep their color.
	local function dress(p)
		if not p:IsA("BasePart") or not p:FindFirstAncestor("Hub") then
			return
		end
		local name = p.Name
		local top = (
			name == "Bough"
			or name == "GrassCap"
			or name == "Ledge"
			or name:match("^GrassyShoulder")
		)
		if
			not top
			and name ~= "LodgeRoof"
			and name ~= "Foundation"
			and name ~= "PenRail"
		then
			return
		end
		if name == "Foundation" and not p:FindFirstAncestor("VendorCourt") then
			return
		end
		local f = p.CFrame
		local group = Instance.new("Folder")
		group.Name = "Winter" .. name
		if top then
			local bough = name == "Bough"
			local cap = part(
				group,
				"SnowLedge",
				f * C(0, p.Size.Y * 0.5 + 0.027, 0),
				V(p.Size.X * 0.995, if bough then 0.32 else 0.17, p.Size.Z * 0.996),
				snow
			)
			cap.TopSurface = Enum.SurfaceType.Studs
		elseif name == "LodgeRoof" and p:IsA("MeshPart") then
			local cap = p:Clone()
			cap:ClearAllChildren()
			cap.TextureID = ""
			part(group, "Snowcap", f + V(0, 0.32, 0), p.Size * V(1.025, 0.96, 1.025), snow, smooth, cap)
			local plot = p:FindFirstAncestorWhichIsA("Model")
			while plot and not plot.Name:match("^Plot%d") do
				plot = plot:FindFirstAncestorWhichIsA("Model")
			end
			local outward = (plot.PlayerArrival.Position - p.Position) * V(1, 0, 1)
			local axis = outward.Unit:Cross(V(0, 1, 0))
			local pos = p.Position + outward.Unit * 5.92 - V(0, 1.92, 0)
			chain(group, pos - axis * 10, pos + axis * 10, 1.08, 15)
		elseif name == "Foundation" then
			local awning = f * C(0, 9.49, -6.57)
			chain(group, (awning * C(-8.64, 0, -0.5)).Position, (awning * C(8.64, 0, -0.5)).Position, 0.49, 17)
			part(group, "AwningSnow", awning * C(0, 0.21, 0), V(18.55, 0.44, 1.81), snow)
			for i = -4, 4 do
				local h = 0.46 + 0.42 * math.cos(i * 4.2)
				ball(group, "Drip", awning * C(i * 1.92, -h * 0.27, -0.32), V(0.47, h + 0.32, 0.48), snow)
			end
			for _, k in { -1, 1 } do
				local bow = awning * C(8.55 * k, -0.41, -0.91)
				for _, dir in { -1, 1 } do
					ball(
						group,
						"VelvetLoop",
						bow * C(dir * 0.45, 0.16, 0) * A(0, 0, dir * 0.34),
						V(1.1, 0.75, 0.42),
						"D72643"
					)
					part(
						group,
						"RibbonTail",
						bow * C(0.28 * dir, -0.49, 0.06) * A(0, 0, dir * 0.39),
						V(0.46, 1.25, 0.16),
						"B31E39"
					)
				end
				ball(group, "GoldenBell", bow * C(0, 0, -0.18), V(0.55, 0.56, 0.56), gold)
				gift(group, f * C(9.42 * k, 0.22, -5.58) * A(0, k * 0.34, 0), 1.6, if k < 0 then "B51F3D" else fir, gold)
			end
		elseif name == "PenRail" then
			part(group, "RailCap", f * C(0, p.Size.Y * 0.5 + 0.04, 0), V(p.Size.X - 0.12, 0.14, math.min(0.69, p.Size.Z)), snow)
		end
		local function seat()
			group.Parent = if p:GetAttribute("SkinHidden") then nil else scene
		end
		seat()
		local skin = p:GetAttributeChangedSignal("SkinHidden"):Connect(seat)
		local ancestry = p.AncestryChanged:Connect(function()
			if not p:IsDescendantOf(workspace) then
				group:Destroy()
			end
		end)
		group.Destroying:Once(function()
			ancestry:Disconnect()
			skin:Disconnect()
		end)
	end
	local function peppermint(cf)
		for j = 0, 9 do
			disc(scene, cf * C(0, 0.41 + 0.8 * j, 0), 0.66, 0.81, if j % 2 == 0 then snow else "D71D3C")
		end
		for j = 0, 10 do
			local q = cf * C(1.6, 8, 0) * A(0, 0, -pi * j / 10) * C(-1.6, 0, 0)
			ball(scene, "Candy", q, V(1.34, 1.34, 1.34), if math.floor(j / 2) % 2 == 0 then snow else "DE1741")
		end
		disc(scene, cf * C(0, 0.25, 0), 1.2, 0.5, gold)
		ball(scene, "Bell", cf * C(3.2, 7.32, 0), V(1.4, 1.5, 1.4), gold)
	end
	for _, s in { -1, 1 } do
		for _, d in { 80, 125 } do
			local f = C(0, 0, 123) * A(0, math.rad(s * d), 0)
			if d == 80 then
				for _, k in { -1, 1 } do
					peppermint(f * C(k * 8, 0, 88) * A(0, if k < 0 then pi else 0, 0))
				end
			end
		end
		peppermint(C(s * 16, 0, 60) * A(0, if s < 0 then pi else 0, 0))
		peppermint(C(s * 18, 0, 215) * A(0, if s < 0 then pi else 0, 0))
	end
	local function wreath(f, r)
		for i = 1, 16 do
			local t = f * A(0, 0, i * pi / 8) * C(0, r, 0)
			ball(scene, "FirWreath", t, V(0.68, 0.47, 0.33) * r, if i % 2 == 0 then "065747" else "097851")
			ball(scene, "Ornament", t * C(0, 0, -r * 0.19), V(0.16, 0.16, 0.16) * r, if i % 2 == 0 then "F52938" else gold)
		end
		for _, s in { -1, 1 } do
			ball(scene, "Velvet", f * C(s * r * 0.35, r, -r * 0.24) * A(0, 0, s * 0.4), V(0.8, 0.54, 0.27) * r, "D71937")
			part(
				scene,
				"Bow",
				f * C(s * r * 0.27, r * 0.66, -r * 0.24) * A(0, 0, s * 0.34),
				V(0.29, 0.7, 0.19) * r,
				"BF0F2C"
			)
		end
		ball(scene, "Bell", f * C(0, r, -r * 0.4), V(0.34, 0.34, 0.34) * r, gold)
	end
	local function gifts(f)
		for i, q in
			{ { -2.25, 0, 2.5, "B61838" }, { 0.65, 0, 3.2, "087159" }, { 2.96, -1.26, 1.63, "E72A47" }, {
				-1,
				-2,
				1.42,
				"216ADD",
			} }
		do
			gift(scene, f * C(q[1], 0, q[2]) * A(0, 0.19 * i, 0), q[3], q[4], if i % 2 == 0 then "FFF5DF" else gold)
		end
	end
	for _, s in { -1, 1 } do
		-- Hang in front of the gold pilaster bands.
		local f = C(12 * s, 12, -18.7) * A(0, pi, 0)
		wreath(f, 4.3)
		chain(scene, V(s * 23, 23, -19), V(0, 23, -19), 3.5, 21)
		gifts(C(s * 21, 0.06, 48) * A(0, s * 0.38, 0))
		gifts(C(s * 32, 0.02, 201))
		local a = C(0, 0, 123) * A(0, math.rad(s * 80), 0)
		gifts(a * C(0, 0.23, 121))
		local h = C(0, 0, 123) * A(0, math.rad(s * 125), 0)
		for _, side in { -1, 1 } do
			local t = h * C(side * 7.6, 4.64, 90)
			for j = 0, 6 do
				disc(scene, t * C(0, 0.29 * j, 0), 0.44, 0.29, if j % 2 == 0 then "CF1542" else snow)
			end
			ball(scene, "Lantern", t * C(0, 2.25, 0), V(1.55, 1.55, 1.55), "FFCB59", neon)
		end
		chain(scene, (h * C(-7.6, 6.5, 90)).Position, (h * C(7.6, 6.5, 90)).Position, 1.1, 17)
	end
	for i = 1, 36 do
		local f = base * A(0, i * pi / 18, 0) * C(0, 0.041, 19.3)
		part(hero, "CandyStripe", f * A(0, 0.25, 0), V(3.13, 0.04, 1.46), if i % 2 == 0 then "DD2242" else "FFFAEA")
	end
	for i = 1, 8 do
		local f = base * A(0, i * pi / 4, 0) * C(0, 0.023, 16.38)
		for k = 1, 3 do
			part(hero, "StarInlay", f * A(0, k * pi / 3, 0), V(0.27, 0.03, 2.54), gold)
		end
	end
	-- Keep the winter display visible on approach. When the camera passes
	-- through it or behind it, clear the view to the avatar on this client.
	-- The plinth and its collision footprint stay in place.
	local obscured = false
	local function blocksView()
		local camera = workspace.CurrentCamera
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not active or not camera or not root then
			return false
		end
		local eye = camera.CFrame.Position
		local offset = base.Position - eye
		local ray = root.Position + V(0, 1.5, 0) - eye
		local flat = V(ray.X, 0, ray.Z)
		local t = math.clamp(offset:Dot(flat) / math.max(flat:Dot(flat), 0.001), 0, 1)
		if t == 1 then
			return false
		end
		local nearest = eye + ray * t - base.Position
		-- The sign projects 13 studs at the foot. The canopy tapers to
		-- the four-stud star. A one-stud margin avoids toggling at the edge.
		local radius = math.clamp(16 - nearest.Y * 0.33, 5, 13.5) + (if obscured then 1 else 0)
		return nearest.Y < 41 and nearest.X ^ 2 + nearest.Z ^ 2 < radius ^ 2
	end
	local visibility = RunService.PreRender:Connect(function()
		local blocked = blocksView()
		if blocked == obscured then
			return
		end
		obscured = blocked
		for _, item in hero:GetDescendants() do
			if item:IsA("BasePart") and item.Position.Y > 0.5 then
				item.LocalTransparencyModifier = if blocked then 1 else 0
			elseif item:IsA("SurfaceGui") or item:IsA("Light") then
				item.Enabled = not blocked
			end
		end
	end)

	local world = workspace:WaitForChild("WorldReview")
	local streamed = world.DescendantAdded:Connect(dress)
	for _, obj in world:GetDescendants() do
		dress(obj)
	end

	while workspace:GetAttribute("ChristmasActive") == true do
		workspace:GetAttributeChangedSignal("ChristmasActive"):Wait()
	end
	heartbeat:Disconnect()
	visibility:Disconnect()
	streamed:Disconnect()
	player:SetAttribute("WinterCampus", false)
	snowFolder:Destroy()
	scene:Destroy()
end

-- Each activation owns its scene, weather, and stream connections.
local changed = workspace:GetAttributeChangedSignal("ChristmasActive")
while true do
	while workspace:GetAttribute("ChristmasActive") ~= true do
		changed:Wait()
	end
	runSeason()
end
