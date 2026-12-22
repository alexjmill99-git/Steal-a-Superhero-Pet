-- P01 B. Apply once via AgentBridge. Includes local camera clearance. Travel and encounters follow later.
assert(not workspace:FindFirstChild("Tower"), "Existing Tower requires review")
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end
local root = model(nil, "Tower")
root:SetAttribute("Revision", "P01B-v3")
local ext = model(root, "Exterior")
ext.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
local rooms = model(root, "Interiors")
local systems = Instance.new("Folder")
systems.Name = "Systems"
systems.Parent = root
local navy, cream, brass, ice, lamp = "23385B", "EADDC5", "D9983B", "BCD6EA", "FFF19D"
local function part(m, n, size, cf, color, solid, lit)
	local p = Instance.new("Part")
	p.Name = n
	p.Anchored = true
	p.CanCollide = solid == true
	p.CanQuery = p.CanCollide
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = Color3.fromHex(color)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end
local function disc(m, n, cf, d, h, color, lit)
	local p = part(m, n, V(h, d, d), cf * A(0, 0, pi / 2), color, false, lit)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local tiers = {
	{ "CalibrationYard", 192, cream, navy },
	{ "RelayGrove", 190, "956046", "458553" },
	{ "SunwellBasin", 188, "DEA55D", "AF602C" },
	{ "RimeArray", 184, "B9E6FA", "479CCD" },
	{ "CinderWorks", 180, "485068", "B45533" },
	{ "ReclaimYard", 188, "72B9A7", "247768" },
	{ "ConductorTerrace", 186, "B87B33", "F6B442" },
	{ "BulwarkSpan", 192, "697C9E", "384969" },
	{ "MeridianReach", 180, "665397", "322760" },
	{ "SealSpire", 184, cream, brass },
}
-- A continuous support above the legacy walkway. Ground detail stays behind the gate.
for i, row in tiers do
	local name, d, wall, trim = table.unpack(row)
	local m = model(ext, name)
	local o = C(0, (i - 1) * 120, 356)
	m:SetAttribute("Zone", i)
	m:SetAttribute("FirstFloor", 2 * i - 1)
	m:SetAttribute("Width", d)
	m.WorldPivot = o
	local bottom = if i == 1 then 68 else 0
	if i < 10 then
		disc(m, "Drum", o * C(0, (114 + bottom) / 2, 0), 156, 114 - bottom, wall)
	end
	disc(m, "Collar", o * C(0, 117, 0), if i == 10 then 156 else d, 6, trim)
	disc(m, "Seat", o * C(0, 110, 0), if i == 10 then d else d - 10, 8, wall)
	disc(m, "Reveal", o * C(0, 104, 0), d - 18, 4, trim)
	for j = 0, 7 do
		local f = o * A(0, j * pi / 4, 0)
		if i > 1 then
			part(m, "Rib", V(11, 102, 10), f * C(0, 51, -77), trim)
			local w = f * A(0, pi / 8, 0)
			if i < 10 then
				part(m, "Bay", V(22, 44, 5), w * C(0, 49, -77), navy)
				part(m, "Window", V(13, 34, 2), w * C(0, 49, -80), if i == 5 then "FF9340" else lamp, false, true)
			end
		end
		if i == 2 then
			part(m, "House", V(29, 26, 16), f * C(0, 30, -81), "BB7943")
			part(m, "Roof", V(35, 7, 19), f * C(0, 46, -82), navy)
			part(m, "Lantern", V(9, 12, 3), f * C(0, 30, -90), lamp, false, true)
			part(m, "Canopy", V(37, 21, 23), f * C(0, 80 - (j % 3) * 7, -81), if j % 2 == 0 then "69AD46" else trim)
		elseif i == 4 then
			part(m, "Fin", V(10, 58, 12), f * C(0, 57, -82) * A(0, 0, math.rad(19)), "71DFF3")
		elseif i == 5 then
			disc(m, "Stack", f * C(0, 42, -81), 15, 80 - j % 3 * 10, trim)
			disc(m, "Rim", f * C(0, 81 - j % 3 * 5, -81), 17, 4, "FF8D33", true)
		elseif i == 6 then
			part(m, "Spillway", V(15, 74, 4), f * C(0, 41, -85), "56CDE5")
			part(m, "Garden", V(35, 13, 16), f * C(0, 84, -82), "478451")
		elseif i == 7 then
			for k = 1, 3 do
				disc(m, "Coil", f * C(0, 43 + k * 14, -82), 21, 7, "FFD869")
			end
		elseif i == 8 then
			part(m, "Keep", V(24, 62, 16), f * C(0, 65, -84), trim)
			for k = -1, 1 do
				part(m, "Merlon", V(5, 11, 13), f * C(k * 9, 97, -84), ice)
			end
		elseif i == 10 then
			part(m, "Column", V(15, 94, 14), f * C(0, 49, -77), cream)
			part(m, "Capital", V(24, 10, 20), f * C(0, 95, -77), brass)
		end
	end
	if i == 1 then
		for s = -1, 1, 2 do
			part(m, "Pier", V(21, 81, 21), o * C(s * 61, 40.5, -80), cream)
			part(m, "Buttress", V(12, 87, 10), o * C(s * 60, 44, -90) * A(0, 0, s * 0.15), navy)
			part(m, "Foot", V(28, 10, 30), o * C(s * 61, 5, -81), brass)
			part(m, "Header", V(36, 33, 12), o * C(s * 34, 85, -87), cream)
		end
	end
	if i == 1 or i == 3 then
		local f = o * C(0, if i == 1 then 85 else 54, -87) * A(pi / 2, 0, 0)
		disc(m, "Bezel", f, if i == 1 then 34 else 51, 8, brass)
		disc(m, "Face", f * C(0, -5, 0), if i == 1 then 27 else 42, 3, lamp, true)
		if i == 1 then
			part(m, "Needle", V(3, 15, 3), o * C(3, 89, -94.5) * A(0, 0, -0.68), navy)
		end
	elseif i == 9 then
		for j = 0, 23 do
			part(
				m,
				"Orbit",
				V(23, 5, 5),
				o * C(0, 55, 0) * A(0, 0, 0.45) * A(0, j * pi / 12, 0) * C(0, 0, -87),
				"E4B971"
			)
		end
	elseif i == 10 then
		part(m, "Seal", V(38, 38, 38), o * C(0, 53, 0) * A(0, pi / 4, 0.7854), lamp, false, true)
	end
end
-- Static distant cloud bank at the joint, behind the silhouette.
local clouds = model(ext, "CloudLine")
for i = -5, 5 do
	local f = C(i * 54, 600 + (i % 2) * 7, 515 + 10 * (i % 3))
	disc(clouds, "Shelf", f, 104, 19, "DEEAF8")
	local p = part(clouds, "Bank", V(1, 1, 1), f * C(0, 7, 0), "F1FAFF")
	local puff = Instance.new("SpecialMesh")
	puff.MeshType = Enum.MeshType.Sphere
	puff.Scale = V(106, 32 + 14 * (i % 3), 75)
	puff.Parent = p
end
-- The court walls sit beyond the playable edge so the largest followers can turn.
local function room(name, z, w, d, h)
	local m = model(rooms, name)
	local o = C(1200, 0, z)
	m.WorldPivot = o
	-- The outermost mob at Z 69 needs 80 additional studs for its orbit.
	local faceOffset = if name == "Mob" then 156 else 112
	local xoff, zoff = faceOffset, faceOffset
	m:SetAttribute("BackdropOffset", faceOffset)
	part(m, "Floor", V(w, 2, d), o * C(0, -1, 0), "ABB9CB", true)
	part(m, "Ceiling", V(2 * xoff, 2, 2 * zoff), o * C(0, h + 1, 0), ice, true)
	for s = -1, 1, 2 do
		for _, side in { true, false } do
			local span = if side then d else w + 2
			local f = o * A(0, if side then math.pi / 2 else 0, 0)
			local edge = if side then w / 2 else d / 2
			local face = if side then xoff else zoff
			local rail = part(m, "Boundary", V(span, h, 1), f * C(0, h / 2, s * (edge + 0.5)), navy, true)
			rail.Transparency = 1
			part(m, "Edge", V(span, 0.08, 1), f * C(0, 0, s * (edge - 0.5)), navy)
			part(m, "Backdrop", V(2 * (if side then zoff else xoff), h, 2), f * C(0, h / 2, s * (face + 1)), ice)
			if face > edge then
				part(
					m,
					"Apron",
					V(2 * (if side then zoff else w / 2), 1, face - edge),
					f * C(0, -1, s * (edge + face) / 2),
					"596882"
				)
			end
		end
	end
	local function mark(n, x, zLocal, angle, color)
		local f = o * C(x, 0, zLocal) * A(0, math.rad(angle), 0)
		local a = Instance.new("Attachment")
		a.Name = n
		a.Parent = m.Floor
		a.WorldCFrame = f
		if color then
			part(m, n .. "Pad", V(16, 0.08, 5), f * C(0, 0.025, 0), color)
			for _, sign in { -1, 1 } do
				part(m, n .. "Post", V(2, 15, 2), f * C(7 * sign, 7.5, 0), color)
			end
		end
	end
	mark("Arrival", 0, -d / 2 + 11, 180)
	if name == "Mob" then
		mark("Guardian", 0, 99, 0, "279D78")
		mark("Home", 67, -99, 180, "2977D4")
		for i, p in { { 46, -64, 22 }, { -52, -35, -38 }, { 59, 0, 68 }, { -42, 34, 12 }, { 36, 69, -56 } } do
			mark("Pack" .. i, table.unpack(p))
			local f = m.Floor["Pack" .. i].WorldCFrame
			for k = -1, 1 do
				disc(m, "LayoutDot", f * C(k * 9, 0.02, math.abs(k) * 5), 4, 0.06, "D38D47")
			end
		end
	else
		mark("Home", 54, -24, 90, "2977D4")
		mark("Previous", 36, 48, 0, "DD9337")
		mark("Continue", -36, 48, 0, "279D78")
		mark("Pedestal", 0, -8, 0)
		mark("Sleeper", 0, 12, 0)
	end
end
room("Mob", 0, 184, 210, 80)
room("Court", 300, 120, 108, 94)
local camera = Instance.new("Script")
camera.Name = "CompanionVisibility"
camera.RunContext = Enum.RunContext.Client
camera.Source = [==[
-- Preserve the combat strip when a large companion passes between camera and player.
local RunService = game:GetService("RunService")
local player = game:GetService("Players").LocalPlayer
local interiors = script.Parent.Parent:WaitForChild("Interiors")
local function inside(pos)
	for _, room in interiors:GetChildren() do
		local floor = room:FindFirstChild("Floor")
		if floor then
			local p = floor.CFrame:PointToObjectSpace(pos)
			if math.abs(p.X) <= floor.Size.X / 2 and math.abs(p.Z) <= floor.Size.Z / 2 and p.Y >= 0 and p.Y <= 100 then
				return true
			end
		end
	end
	return false
end

local function crosses(part, eye, goal)
	local a = part.CFrame:PointToObjectSpace(eye)
	local delta = part.CFrame:VectorToObjectSpace(goal - eye)
	local h = part.Size / 2
	local low, high = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local v = delta[axis]
		if math.abs(v) < 1e-5 then
			if math.abs(a[axis]) > h[axis] then
				return false
			end
		else
			local near, far = (-h[axis] - a[axis]) / v, (h[axis] - a[axis]) / v
			low = math.max(low, math.min(near, far))
			high = math.min(high, math.max(near, far))
			if low > high then
				return false
			end
		end
	end
	return true
end
local saved = {}
local auras = {}
local hidden = NumberSequence.new(1)
local function restore()
	for obj, value in saved do
		if obj.Parent and math.abs(obj.LocalTransparencyModifier - 0.94) < 0.001 then
			obj.LocalTransparencyModifier = value
		end
	end
	table.clear(saved)
	for emitter, value in auras do
		if emitter.Parent and emitter.Transparency == hidden then
			emitter.Transparency = value
		end
	end
	table.clear(auras)
end
local key = "TowerCompanionVisibility"
RunService:BindToRenderStep(key, Enum.RenderPriority.Character.Value + 2, function()
	restore()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not root or not cam or not inside(root.Position) then
		return
	end
	local folder = workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return
	end
	local eye = cam.CFrame.Position
	local foot = root.Position - Vector3.yAxis * 2.8
	local side = cam.CFrame.RightVector * 6
	for _, m in folder:GetChildren() do
		local body = m:IsA("Model") and m.PrimaryPart
		if
			body and (
				crosses(body, eye, root.Position)
				or crosses(body, eye, foot + side)
				or crosses(body, eye, foot - side)
			)
		then
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.LocalTransparencyModifier < 0.94 then
					saved[p] = p.LocalTransparencyModifier
					p.LocalTransparencyModifier = 0.94
				elseif p:IsA("ParticleEmitter") and p.Name:sub(1, 4) == "Aura" then
					auras[p] = p.Transparency
					p.Transparency = hidden
				end
			end
		end
	end
end)
script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep(key)
	restore()
end)
]==]
camera.Parent = systems
root.Parent = workspace
