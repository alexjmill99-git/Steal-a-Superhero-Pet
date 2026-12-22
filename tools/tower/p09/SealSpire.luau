--!nonstrict
-- P09 · Seal Spire. Local +Z follows the route. The gate, pack,
-- encounter and invisible movement limits belong to the shared Yard.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, navy, slate, bronze = "EBAC32", "C8ACA1", "DAC7BE", "AD6728"
local sides = { -1, 1 }
local Room = {}
local inlay = require(script.Parent:WaitForChild("FloorInlay"))
local function part(m, name, f, w, h, d, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = V(w, h, d)
	p.CFrame = f
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = Color3.fromHex(color)
	p.Material = if color == gold or color == bronze then Enum.Material.Metal else Enum.Material.SmoothPlastic
	p.Parent = m
	return p
end

local function prop(m, kit, key, f, scale)
	local p = kit[key]:Clone()
	p:ScaleTo(scale)
	p:PivotTo(f)
	p.Parent = m
	return p
end

-- Only the sky gradient is flat. The clouds, temples, island shelves
-- and inside of each window have independent depth.
local function horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local sky =
		part(m, "Sky", f * C(0, h / 2, -51), 2 * (r + 51) + (if front then 0.5 else -0.5), h + 35, 0.5, "85D1FD")
	sky.Material = Enum.Material.Neon
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.LightInfluence = 0
	gui.ZOffset = -2000 -- backdrop: sort behind the portals, signs and packs in front of it
	gui.CanvasSize = Vector2.new(64, 128)
	gui.Parent = sky
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromHex("307BF2"), Color3.fromHex("FFE8D2"))
	gradient.Parent = frame
	for j = -n, n do
		local a = (j * 13 + 29) % 7
		local g = f * C(j * span * 0.49, 0, -45 + 1.22 * a)
		local y = 5 + 1.9 * a + (if front then 0.57 else 0)
		part(m, "Cloud", g * C(0, y, 0), 33, 8, 7, "FFDAC4")
		part(m, "Cloud", g * C(3, y + 5, 0), 19, 5, 6, "FFFAEA")
		if j % 2 == 0 then
			local t = g * C(0, y + 6, 0)
			part(m, "Crag", t * C(0, 4, 0), 12, 17, 6.7, "9DADDD")
			part(m, "Shelf", t * C(0, 12, 0), 19, 4, 11, "DFDEFF")
			part(m, "Spire", t * C(0, 19, 0), 6, 12, 7, "FFF7E5")
			part(m, "Tip", t * C(0, 27, 0), 1.3, 5, 1.3, "FFDA8D")
		end
		end
	for j = 1, n do
		local g = f * C((j - (n + 1) / 2) * span, 0, -19)
		local x = if j % 2 == 1 then -1 else 1
		prop(m, kit, "Temple", g * C(6 * x, 20 + 4 * x, 0) * A(0, -x * 0.61, 0), 0.86 + j * 0.026)
	end
end

local function gallery(m, kit, f, r, h, n, front)
	horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local width = 2 * r + (if front then 7 else -7)
	part(m, "Sill", f * C(0, 4, 0), width, 8, 7, navy)
	part(m, "Coping", f * C(0, 8.6, 0), width, 1.2, 7, gold)
	part(m, "Wall", f * C(0, (h + 63) / 2, 0), width, h - 63, 7, slate)
	part(m, "StringCourse", f * C(0, 62, 0), width, 2, 7, gold)
	for i = 1, n do
		prop(m, kit, "Arcade", f * C((i - (n + 1) / 2) * span, 9.2, 0), if i == 1 or i == n then 0.92 else 0.99)
		if i < n then
			local at = f * C(span * i - r, 0, 0)
			part(m, "Pier", at * C(0, 35, 0), 10, 52, 8, slate)
			for _, y in { 14, 58 } do
				part(m, "Cap", at * C(0, y, 0), 11, 2.8, 10, gold)
			end
			part(m, "Bracket", at * C(0, 53.5, 7), 2, 2, 7, bronze)
			prop(m, kit, "Pennon", at * C(0, 39.3, 10), 1.42)
		end
	end
end

local function station(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "HonorGuard" .. i
	local f = o * C(s * 104, 0, p.Z) * A(0, -s * pi / 2, 0)
	prop(bay, kit, "Armory", f, 1.11)
	for t = 1, i do
		local at = f * C((t - (i + 1) / 2) * 6.5, 0, -13)
		local h = 16 + 2.6 * t
		part(bay, "Pointer", at * C(0, h / 2, 0), 1.5, h, 1.5, bronze)
		part(bay, "Point", at * C(0, h + 1.5, 0) * A(0, 0, pi / 4), 3, 3, 1.6, gold)
	end
	reserve(p.X + s * 2, p.Z, 19, 13)
	local pad = o * C(p.X, 0, p.Z)
	for _, a in sides do
		part(bay, "Line", pad * C(0, 0.05, a * 12), 32, 0.1, 0.8, slate)
		for _, b in sides do
			part(bay, "Badge", pad * C(15 * b, 0.05, 9 * a), 2, 0.1, 5.2, gold)
		end
	end
	for j = 1, i do
		part(bay, "Rivet", pad * C(s * 19, 0.07, (j - (i + 1) / 2) * 3.8), 2, 0.14, 2, gold)
	end
	bay.Parent = m
end

-- The back wall is a relief, with no collision, travel mount or prompt.
-- Each blade moves out on its own radius, uncovering the central lens.
local function sunburst(parent, m, kit, o)
	local wall = o * C(0, 0, 86) * A(0, pi, 0)
	part(m, "Sanctum", wall * C(0, 38, 0), 62, 76, 6, navy)
	for _, s in sides do
		prop(m, kit, "Column", wall * C(40 * s, 0, 1), 1.2)
		prop(m, kit, "Lamp", wall * C(s * 23, 0, 13), 1)
	end
	local disc = wall * C(0, 36, 5.5)
	prop(m, kit, "SunLock", disc, 1)
	local leaves = {}
	for i = 1, 12 do
		leaves[i] = prop(m, kit, "Petal", disc * A(0, 0, i * pi / 6) * C(0, 0, 8), 1)
	end
	local mount = part(m, "Completion", disc * C(0, -4, 12), 43, 14, 0.5, gold)
	mount.Transparency = 1
	local plaque = Instance.new("SurfaceGui")
	plaque.Name = "Summit"
	plaque.Face = Enum.NormalId.Back
	plaque.LightInfluence = 0
	plaque.CanvasSize = Vector2.new(336, 110)
	plaque.MaxDistance = 165 -- WorldUI measures from the body, including the opposite corners.
	plaque.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	plaque.Active = false
	plaque.Enabled = false
	local count = Instance.new("TextLabel")
	count.Size = UDim2.fromScale(1, 1)
	count.BackgroundTransparency = 1
	count.Font = Enum.Font.FredokaOne
	count.TextScaled = true
	count.TextColor3 = Color3.fromHex("FFDD59")
	count.Text = "10/10"
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromHex("703415")
	outline.Thickness = 6
	outline.Parent = count
	count.Parent = plaque
	plaque.Parent = mount
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromHex("FFDD87")
	glow.Range = 35
	glow.Brightness = 0
	glow.Parent = mount
	local motion
	local function position(v)
		for i, leaf in leaves do
			leaf:PivotTo(disc * A(0, 0, i * pi / 6 + v * pi / 12) * C(0, 6 * v, 8))
		end
		glow.Brightness = 2 * v
		mount:SetAttribute("Open", v == 1)
	end
	local function stop()
		if motion then
			motion:Disconnect()
			motion = nil
		end
	end
	local function change()
		local scene = parent:GetAttribute("Scene")
		local won = scene == "Replay" or scene == "Victory"
		stop()
		count.Visible = won
		plaque.Enabled = won
		if not won then
			position(0)
		elseif game.Players.LocalPlayer:GetAttribute("ReducedEffects") then
			position(1)
		else
			local t = 0
			motion = game:GetService("RunService").Heartbeat:Connect(function(dt)
				t = math.min(1, t + dt / 0.85)
				position(t * t * (3 - 2 * t))
				if t == 1 then
					stop()
				end
			end)
		end
	end
	parent:GetAttributeChangedSignal("Scene"):Connect(change)
	parent.Destroying:Once(stop)
	change()
end

function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "SanctumCourt" else "SunlitApproach"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 12, 0.1, "AF9787")
	for _, s in sides do
		gallery(m, kit, o * A(0, -s * pi / 2, 0) * C(0, 0, -r), r, h, n, false)
		gallery(m, kit, o * C(0, 0, s * r) * A(0, if s == 1 then pi else 0, 0), r, h, n, true)
		part(m, "Skirt", o * C(s * (r + w / 2) / 2, -0.56, 0), r - w / 2, 0.7, 2 * r, navy)
		part(m, "Skirt", o * C(0, -0.56, s * (r + d / 2) / 2), w, 0.7, r - d / 2, navy)
		if boss then
			for j = -2, 2 do
				prop(m, kit, "Lamp", o * C(s * 75, 0, j * 31), 0.95)
			end
		else
			reserve(s * 14, 0, 1.6, 99)
			part(m, "Runner", o * C(s * 14, 0.05, 0), 2.8, 0.1, 198, "AD7560")
			for j = -14, 14 do
				part(m, "Stud", o * C(s * 14, 0.2, 7 * j), 1.7, 0.2, 1.7, gold)
			end
			for j = -4, 4 do
				local f = o * C(s * 94.8, 0, j * 23)
				prop(m, kit, "Lamp", f, 0.83)
				if j < 4 then
					part(m, "Fence", f * C(0, 4.8, 11.5), 1.2, 1.6, 19, gold)
				end
			end
		end
	end
	if boss then
		sunburst(parent, m, kit, o)
		reserve(0, 0, 42, 42)
		for i = 1, 64 do
			local f = o * A(0, i * pi / 32, 0) * C(0, 0, 40)
			part(m, "Ring", f * C(0, 0.055, 0), 3.7, 0.11, 2, bronze)
			part(m, "Stud", f * C(0, 0.2, 0), 1.35, 0.18, 1.35, gold)
		end
	else
		for i = 1, 5 do
			station(m, kit, o, slab["Pack" .. i], i, reserve)
		end
		local gate = o * C(0, 0, 124) * A(0, pi, 0)
		prop(m, kit, "Arcade", gate, 1.17)
		prop(m, kit, "EmeraldStone", gate * C(0, 69, 0), 0.46)
		for _, s in sides do
			prop(m, kit, "Column", gate * C(s * 36, 0, -1), 1)
			prop(m, kit, "Pennon", gate * C(s * 36, 41, 6), 1.14)
		end
	end
	finish()
	m.Parent = parent
end
return Room
