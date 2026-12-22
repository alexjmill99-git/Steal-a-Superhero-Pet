--!nonstrict
-- Rime Array · A. Client dressing only. Local +Z is the route.
local Run = game:GetService("RunService")
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, blue, slate, silver, snow, night = "E5AD47", "264984", "708CB4", "ABC3E1", "E5F6FF", "203965"
local sides = { -1, 1 }
local Room = {}
local inlay = require(script.Parent:WaitForChild("FloorInlay"))
local function part(m, n, f, w, h, d, c, kind)
	local p = Instance.new(kind or "Part")
	p.Name = n
	p.Size = V(w, h, d)
	p.CFrame = f
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = Color3.fromHex(c)
	p.Material = if c == gold then Enum.Material.Metal else Enum.Material.SmoothPlastic
	p.Parent = m
	return p
end
local function prop(m, kit, key, f, k)
	local p = kit[key]:Clone()
	-- The low-memory pennant has four crossed bars. End the spokes at a
	-- central boss, and stagger the vault voussoirs in depth like the ribs.
	if key == "Pennant" or key == "Vault" then
		if key == "Pennant" and p:FindFirstChildWhichIsA("Part") then
			part(p, "Badge", C(), 2.8, 2.8, 1.8, gold)
		end
		local step = false
		for _, block in p:GetChildren() do
			if not block:IsA("Part") then
				continue
			end
			if key == "Pennant" and block.Size.Y == 8 then
				block.Size = V(1, 2.5, 1.5)
				local other = block:Clone()
				other.CFrame = block.CFrame * C(0, -2.75, 0)
				other.Parent = p
				block.CFrame *= C(0, 2.75, 0)
			elseif key == "Vault" and block.Size.Y == 36 then
				block.Size += V(0, 0, 2)
			elseif key == "Vault" and block.Size.Y == 4 then
				step = not step
				if step then
					block.Size += V(0, 0, 1)
				end
			end
		end
	end
	p:ScaleTo(k)
	p:PivotTo(f)
	p.Parent = m
end
local function needle(m, f, w, h, c)
	for _, s in sides do
		part(m, "Slope", f * C(w * s / 4, 0, 0) * A(0, s * pi / 2, 0), 3, h, w / 2, c, "WedgePart")
	end
end
local assets = {
	BlockFir = { 70818318945678, 92880045852475 },
	IceBattlement = { 78750565731298, 92880045852475 },
	GlacialQuartz = { 97519953011888, 78884374788459 },
}
local function rock(m, key, f, k)
	local row = assets[key]
	local p = part(m, key, f, 1, 1, 1, snow)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://" .. row[1]
	mesh.TextureId = "rbxassetid://" .. row[2]
	mesh.Scale = V(k, k, k)
	mesh.Parent = p
end
-- Sill to sky. The room separation along Z is 32 studs. The moving
-- billows are anchored shapes in front of the ridge on the two X walls.
local function vista(m, o, kit, r, h, n, sign, clouds)
	local f = o * A(0, -sign * pi / 2, 0) * C(0, 0, -r)
	local span = 2 * r / n
	local sky = part(m, "PolarSky", f * C(0, h * 0.5, -43), 2 * r + 110, h + 18, 1, "8FCCFA")
	sky.Material = Enum.Material.Neon
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(64, 128)
	gui.LightInfluence = 0
	gui.ZOffset = -2000 -- backdrop: sort behind the portals, signs and packs in front of it
	gui.Parent = sky
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromHex("4178D5"), Color3.fromHex("E1F8FF"))
	gradient.Parent = frame
	for i = -n - 1, n + 1 do
		local t = math.abs((i * 7 + 13 * sign) % 11)
		local y = 27 + 2.3 * t
		local peak = f * C(i * span * 0.54, 0, -37 - (i % 2) * 1.6)
		needle(m, peak * C(0, y / 2, 0), 53, y, "809DD8")
		needle(m, peak * C(0, y * 0.84, 0.4), 17, y * 0.32, snow)
		needle(m, peak * C(15, 12 + t, 5), 43, 25 + t * 1.4, "657FBE")
		local cl = Instance.new("Model")
		cl.Name = "CloudBank"
		local at = f * C(i * span * 0.57, 21 + t * 1.73, -26 - (i % 2) * 2.7)
		cl.WorldPivot = at
		for j = -1, 1 do
			local p = part(
				cl,
				"Billow",
				at * C(j * 9, if j == 0 then 3 else 0, j),
				if j == 0 then 14 else 17,
				if j == 0 then 6 else 4,
				if j == 0 then 7 else 8,
				if j == 0 then "E5F2FF" else "B7CBEB"
			)
			p.Material = Enum.Material.SmoothPlastic
		end
		cl.Parent = m
		table.insert(clouds, { cl, at, i * 0.41 + sign })
	end
	part(m, "BlueShelf", f * C(0, 2, -15), 2 * r + 45, 14, 26, "639ACB")
	for j = 1, n do
		local bay = f * C((j - (n + 1) / 2) * span, 0, 0)
		local jamb = if j == 1 then 2 elseif j == n then -2 else 0
		local frameAt = bay * C(jamb, 0, 0)
		local run = span - 2 * math.abs(jamb)
		prop(m, kit, "Vault", bay * C(0, 8, 0), span / 62.5)
		part(m, "Fanlight", frameAt * C(0, (h + 57) / 2, 0), run, h - 57, 3.6, blue)
		for _, s in sides do
			part(m, "Mullion", bay * C(13 * s, 20.25, -2), 1, 20.5, 1, slate)
			part(m, "Mullion", bay * C(13 * s, 39.5, -2), 1, 16, 1, slate)
		end
		part(m, "Transom", bay * C(0, 31, -2), 51, 1, 1, slate)
		local step = if j % 2 == 0 then 0 else -2
		rock(m, "IceBattlement", bay * C(2, -3 + step, -17), 1.36)
		part(m, "Rime", bay * C(1, 13 + step, -16), 30, 2.5, 14, snow)
		if j % 2 == 0 then
			prop(m, kit, "Refractor", bay * C(2, 14 + step, -17) * A(0, -0.36, 0), 0.68)
		else
			rock(m, "BlockFir", bay * C(-12, 20, -14), 1.08)
			rock(m, "BlockFir", bay * C(-1, 17, -13), 0.69)
		end
		rock(m, "GlacialQuartz", bay * C(15, 14, -6), 1.75)
		part(m, "Sill", frameAt * C(0, 4.65, 0), run, 9.3, 10, slate)
		part(m, "SnowCap", frameAt * C(0, 10, 0), run, 1.4, 11, snow)
	end
end
local function arch(m, f, r, h, kit)
	-- Barrel vault with the keystone over the route. Keep the lower
	-- ribs outside the playable slab, including the follower extra space.
	for j = 0, 11 do
		local a, b = j * pi / 12, (j + 1) * pi / 12
		local x, y = r * math.cos(a), 34 + (h - 37) * math.sin(a)
		local dx, dy = r * math.cos(b) - x, 34 + (h - 37) * math.sin(b) - y
		local at = f * C(x + dx / 2, y + dy / 2, 0) * A(0, 0, math.atan2(dy, dx))
		local length = math.sqrt(dx ^ 2 + dy ^ 2) + 0.8
		part(m, "Rib", at, length, 5, if j % 2 == 0 then 5 else 5.8, slate)
		part(m, "Fillet", at * C(0, 2.7, 0), length - 0.45, 0.7, if j % 2 == 0 then 3 else 3.6, gold)
	end
	for _, s in sides do
		local endPost = f * C(r * s, 0, 0)
		part(m, "Pier", endPost * C(0, 17, 0), 7, 35, 7, silver)
		part(m, "Foot", endPost * C(0, 4, 0), 10, 8, 10, slate)
		part(m, "Abacus", endPost * C(0, 31, 0), 9, 2, 9, gold)
		prop(m, kit, "Pennant", f * C(s * r * 0.56, h - 20, 0) * A(0, pi, 0), 1.18)
		local lamp = f * C(s * r * 0.84, 33, 0)
		part(m, "Cord", lamp * C(0, 10, 0), 0.75, 19, 0.75, gold)
		part(m, "Burner", lamp, 4, 6, 4, "FFDE8E").Material = Enum.Material.Neon
		for _, y in sides do
			part(m, "Hood", lamp * C(0, y * 3.1, 0), 5.4, 1, 5.4, gold)
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromHex("FFBB54")
		light.Brightness = 1.32
		light.Range = 30
		light.Parent = part(m, "Wick", lamp, 0.2, 0.2, 0.2, gold)
	end
end
local function plinth(m, f, kit, key, k)
	part(m, "Base", f * C(0, 3, 0), 19, 6, 17, slate)
	part(m, "Inlay", f * C(0, 6, 0), 19.4, 1, 17.5, gold)
	part(m, "Snow", f * C(0, 7, 0), 20, 1.25, 18, snow)
	prop(m, kit, key, f * C(0, 7.6, 0), k)
end
local function tile(m, at, r)
	for j = 0, 7 do
		local f = at * A(0, pi * j / 4, 0)
		part(m, "Compass", f * C(0, 0.05, r), r * 0.77, 0.1, 0.47, gold)
		part(m, "Point", f * C(0, 0.05, r * 0.48) * A(0, pi / 4, 0), r * 0.25, 0.1, r * 0.25, blue)
	end
end
local function surveyPost(m, o, kit, anchor, i, reserve)
	local pos = o:PointToObjectSpace(anchor.WorldPosition)
	local s = math.sign(pos.X)
	local station = Instance.new("Model")
	station.Name = "SurveyPost" .. i
	local cx = pos.X + s * (if i <= 3 then 7 else 3.5)
	reserve(cx, pos.Z, 15, 15)
	tile(station, o * C(cx, 0, pos.Z), 14)
	local f = o * C(s * 109, 0, pos.Z) * A(0, -s * pi / 2, 0)
	plinth(station, f, kit, if i % 2 == 0 then "Refractor" else "Globe", if i % 2 == 0 then 0.84 else 1.11)
	for j = 1, i do
		part(station, "Rank", f * C((j - (i + 1) / 2) * 2.6, 3, 8.55) * A(0, 0, 0.45), 1.3, 3, 0.4, gold)
	end
	for _, d in sides do
		rock(station, "GlacialQuartz", f * C(d * 14, 7, -4), 1.9)
		local box = f * C(d * 13, 3, 3)
		part(station, "LensCase", box, 6, 6, 6, night)
		for _, a in sides do
			part(station, "Clasps", box * C(a * 2, 0, 0), 0.5, 6.2, 6.25, gold)
		end
	end
	station.Parent = m
end
function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "IrisCourt" else "SurveyGallery"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Rail", gold, 12, 0.074, "648EC0")
	local clouds = {}
	for _, s in sides do
		vista(m, o, kit, r, h, n, s, clouds)
		local wall = o * C(0, 0, s * (r - 2)) * A(0, if s == 1 then pi else 0, 0)
		for _, side in sides do
			prop(m, kit, "Vault", wall * C(side * 37, 0, 10), 1.18)
			rock(m, "BlockFir", wall * C(side * 39, 17, 26), 1.93)
			rock(m, "GlacialQuartz", wall * C(side * 52, 10, 25), 2.65)
		end
		part(m, "End", wall * C(0, h / 2, 0), 2 * r, h, 4, slate)
		for j = -3, 3 do
			part(m, "Reveal", wall * C(j * 33, h / 2, 3), 29, h - 12, 3, if j == 0 then night else blue)
			if not boss or j < 3 then
				part(m, "WallPier", wall * C(j * 33 + 16, h / 2, 4), 5, h - 1, 6, silver)
			end
			if j % 2 == 0 and (j ~= 0 or not boss) then
				prop(m, kit, "Pennant", wall * C(j * 33, h - 25, 7), 2.15)
			end
		end
		part(m, "Verge", o * C(s * (r + w / 2) / 2, -0.49, 0), r - w / 2, 0.65, r * 2, slate)
		part(m, "Verge", o * C(0, -0.49, s * (r + d / 2) / 2), w, 0.65, r - d / 2, slate)
		if not boss then
			reserve(s * 16, 0, 2.5, d / 2)
			part(m, "Guide", o * C(s * 18, 0.05, 0), 0.74, 0.1, d - 4, gold)
			for j = -8, 8 do
				local len = if j % 3 == 0 then 4 else 1.8
				part(m, "Tick", o * C(s * (17.63 - len / 2), 0.05, 12 * j), len, 0.1, 0.5, blue)
			end
		end
		for j = -2, 2 do
			local f = o * C(s * (if boss then 91 else 135), 0, j * (if boss then 49 else 62))
			rock(m, "BlockFir", f * C(0, 12, 0), 1.35)
			rock(m, "GlacialQuartz", f * C(-s * 6, 6, 7), 1.65)
		end
	end
	for j = -1, 1 do
		arch(m, o * C(0, 0, j * (if boss then 66 else 94)), if boss then 94 else 126, h, kit)
	end
	if boss then
		prop(m, kit, "Shutter", o * C(0, 45, 96) * A(0, pi, 0), 1.32)
		reserve(0, -8, 17, 17)
		tile(m, o * C(0, 0, -8), 16)
		for _, s in sides do
			for j = -1, 1 do
				plinth(
					m,
					o * C(75 * s, 0, j * 36) * A(0, -s * pi / 2, 0),
					kit,
					if j == 0 then "Globe" else "Refractor",
					if j == 0 then 1.03 else 0.62
				)
			end
		end
	else
		for i = 1, 5 do
			surveyPost(m, o, kit, slab["Pack" .. i], i, reserve)
		end
		for j = -1, 1 do
			reserve(0, j * 67, 12, 12)
			tile(m, o * C(0, 0, j * 67), 11)
		end
	end
	finish()
	m.Parent = parent
	local t = 0
	local link = Run.Heartbeat:Connect(function(dt)
		t += dt
		if t < 0.08 then
			return
		end
		t = 0
		local now = os.clock()
		for _, row in clouds do
			row[1]:PivotTo(row[2] * C(7 * math.sin(now * 0.23 + row[3]), 0, 0))
		end
	end)
	m.Destroying:Once(function()
		link:Disconnect()
	end)
end
return Room
