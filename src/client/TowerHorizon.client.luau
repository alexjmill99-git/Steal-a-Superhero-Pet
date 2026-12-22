-- Ground-view detail for the lowest manual graphics setting, where the
-- renderer clips the tower above Rime even with every zone loaded.
local RunService = game:GetService("RunService")
local settings = UserSettings():GetService("UserGameSettings")
local model = Instance.new("Folder")
model.Name = "TowerHorizon"

local parts, frames, bases, weights = {}, {}, {}, {}
local function build()
	local function slab(y, r, color, x, z, angle, w, d)
		-- Compress each horizontal section toward the eye on its own rays.
		-- At eye Y=0 the stack occupies Y=419..456 above the Rime parapet.
		-- Its layers retain their depth order and the same projected outlines.
		local k = (418 + 0.047 * (y - 418)) / y
		local p = Instance.new("Part")
		p.Anchored = true
		p.CastShadow = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Color = Color3.fromHex(color)
		p.Material = Enum.Material.SmoothPlastic
		local cf = CFrame.new(0, y, 356) * CFrame.Angles(0, angle or 0, 0) * CFrame.new(x or 0, 0, z or 0)
		if w then
			p.Size = Vector3.new(k * w, 0.05, k * d)
		else
			p.Size = Vector3.new(0.05, 2 * k * r, 2 * k * r)
			p.Shape = Enum.PartType.Cylinder
			cf *= CFrame.Angles(0, 0, math.pi / 2)
		end
		p.Parent = model
		table.insert(parts, p)
		table.insert(bases, cf + (cf.Position * (k - 1)))
		table.insert(weights, 1 - k)
	end
	local function disc(y, r, color)
		slab(y, r, color)
	end
	local function ring(y, r, width, depth, count, color)
		for i = 1, count do
			slab(y, 0, color, 0, r, i * math.pi * 2 / count, width, depth)
		end
	end
	-- Rim and lintels above Rime's refractors
	disc(438, 67, "7794b4")
	for i = 1, 8 do
		local a = i * math.pi / 4
		for x = -22, 22, 44 do
			slab(442, 0, "1c3564", x, 82, a, 10, 20)
		end
	end
	ring(451, 85, 62, 18, 8, "8ce6ff")
	ring(459, 85, 61, 17, 8, "cbf4ff")
	disc(464, 88, "81def8")
	disc(475, 91, "489ebb")
	-- Cinder crucibles and ember-lit underside
	disc(483, 85, "62304a")
	ring(489, 88, 64, 15, 8, "d89a25")
	ring(496, 88, 61, 18, 8, "e4a038")
	ring(501, 92, 8, 18, 8, "661e24")
	ring(506, 88, 61, 18, 8, "dc9130")
	disc(511, 93, "833c25")
	disc(517, 83, "6e2422")
	for i = 1, 8 do
		local a = i * math.pi / 4
		slab(523, 14, "ff6314", 0, 96, a)
		slab(527, 15, "ffae2e", 0, 96, a)
		slab(537, 19, "aa4023", 0, 96, a)
		slab(544, 20, "973825", 0, 96, a)
		for x = -22, 22, 44 do
			slab(540, 0, "a95a2d", x, 90, a, 14, 11)
		end
	end
	disc(554, 82, "361d29")
	disc(565, 80, "ffa92d")
	disc(576, 86, "4b2a36")
	disc(586, 89, "6d2831")
	disc(597, 93.5, "7e3433")
	-- Reclamation galleries and aqueducts
	disc(603, 78, "216f69")
	ring(608, 80, 52, 13, 8, "68aa96")
	disc(614, 80, "37a082")
	for i = 1, 4 do
		local a = (i + 0.5) * math.pi / 2
		for j = 0, 4 do
			slab(620 + 9 * j, 0, if j % 2 == 0 then "dfc7aa" else "fce7ca", 0, 88 + j * 10, a, 20, 23)
		end
		slab(662, 12, "156e58", 0, 142, a)
		slab(689, 0, "289771", 0, 136, a, 30, 17)
		slab(668, 14, "18b3bc", 0, 142, a)
		slab(676, 14, "49dcf6", 0, 142, a)
		slab(683, 13, "168c92", 0, 136, a)
		for x = -25, 25, 50 do
			slab(633, 6, "61b444", x, 84, a + math.pi / 4)
			slab(640, 8, "228651", x - 0.12 * x, 86, a + math.pi / 4)
			slab(647, 6, "62ad34", x - 0.3 * x, 92, a + math.pi / 4)
		end
	end
	disc(642, 79, "ffe4b5")
	ring(650, 83, 25, 18, 4, "7d4924")
	ring(654, 90, 19, 16, 4, "ffeb93")
	ring(658, 88, 30, 18, 4, "ffdf78")
	ring(665, 88, 26, 18, 4, "70442e")
	disc(673, 81, "37a082")
	disc(686, 80, "2a8d68")
	disc(694, 83, "e9c792")
	disc(701, 87, "327760")
	disc(708, 90, "78c4ac")
	disc(717, 97.5, "188475")
	-- Balconies and pipe mouths on Conductor Terrace.
	disc(735, 77, "9b4e1c")
	disc(754, 80, "b76212")
	disc(773, 80, "fff0cd")
	for i = 1, 12 do
		local a = i * math.pi / 6
		slab(766, 11, "aa652d", 0, 82, a)
		slab(784, 12, "fcc24c", 0, 82, a)
		slab(793, 10, "703672", 0, 82, a)
	end

	disc(800, 82, "913963")
	disc(813, 85, "bf7119")
	disc(825, 88, "e5a333")
	disc(836, 96.5, "ffdf6d")
	-- Four square keeps and a cantilevered walk above the arch.
	disc(840, 85, "223359")
	for i = 1, 4 do
		local a = i * math.pi / 2
		slab(851, 0, "283657", 79, 79, a, 34, 34)
		slab(872, 0, "435276", 79, 79, a, 31, 31)
		slab(892, 0, "243257", 79, 79, a, 34, 34)
		slab(906, 0, "edab42", 79, 79, a, 34, 34)
		slab(912, 0, "29365a", 79, 79, a, 31, 31)
		for x = -55, 55, 55 do
			slab(844, 0, "253456", x, 92, a, 10, 33)
			slab(856, 0, "e89e34", x, 92, a, 11, 34)
			slab(861, 0, "29375a", x, 92, a, 11, 34)
		end
		for x = -30, 30, 60 do
			slab(886, 0, "108b8a", x, 111, a, 12, 6)
		end
	end
	ring(865, 87, 123, 45, 4, "233458")
	ring(879, 87, 124, 47, 4, "3b4e73")
	ring(898, 87, 124, 48, 4, "f4ac42")
	ring(918, 87, 119, 44, 4, "283659")
	ring(929, 83, 40, 24, 4, "162348")
	disc(942, 89, "132249")
	disc(953, 92, "dfa846")
	disc(959, 96, "253964")
	-- Meridian's orbital rails.
	disc(968, 85, "50338d")
	disc(982, 96, "553891")
	disc(998, 98, "d49143")
	disc(1008, 99, "ffbf54")
	disc(1020, 93, "513477")
	disc(1033, 92, "7850ae")
	slab(987, 0, "8765bf", 35, -102, 0, 9, 17)
	slab(992, 5, "ffaf23", 35, -108, 0)
	slab(1015, 0, "623291", 0, -100, 0, 25, 12)
	slab(1025, 0, "9966e1", 0, -106, 0, 29, 11)
	slab(1038, 0, "eca637", 0, -111, 0, 19, 10)
	disc(1044, 92, "583790")
	disc(1054, 89, "ffec92")
	disc(1064, 90, "66389f")
	disc(1077, 90, "392568")
	-- Seal Spire and its four outlying temples.
	disc(1082, 95, "d39529")
	disc(1097, 92, "faeaaf")
	disc(1110, 88, "e7a427")
	disc(1126, 80, "414483")
	disc(1153, 72, "ffcd42")
	disc(1187, 88, "ad6a27")
	disc(1198, 90, "ffc646")
	ring(1204, 81, 20, 20, 4, "24e7c9")
	ring(1213, 68, 16, 28, 12, "fef0a1")
	ring(1228, 69, 11, 30, 4, "46ffcd")
	for i = 1, 4 do
		local angle = (i + 0.5) * math.pi / 2
		slab(1141, 14, "7143ac", 0, 142, angle)
		slab(1149, 18, "8c5fcd", 0, 142, angle)
		slab(1158, 21, "9163d4", 0, 142, angle)
		slab(1167, 22, "b7e4ff", 0, 142, angle)
		slab(1176, 23, "60e5d3", 0, 142, angle)
		slab(1181, 21, "ffc347", 0, 142, angle)
	end
end

-- The zone kits parent complete client facades. Cover only the three
-- whose real ledges could still be drawn through the distant version.
local masks = {}
for _, name in { "CinderWorksFacade", "ReclaimYardFacade", "ConductorTerraceFacade" } do
	table.insert(masks, { name = name, saved = {} })
end

local function cover(mask, facade)
	if mask.facade == facade then
		return
	end
	for part, value in mask.saved do
		if part.Parent and part.LocalTransparencyModifier == 1 then
			part.LocalTransparencyModifier = value
		end
	end
	table.clear(mask.saved)
	mask.facade = facade
	if facade then
		for _, part in facade:GetDescendants() do
			if part:IsA("BasePart") and part.LocalTransparencyModifier < 1 then
				mask.saved[part] = part.LocalTransparencyModifier
				part.LocalTransparencyModifier = 1
			end
		end
	end
end

local previous
local function hide()
	if previous then
		model.Parent = nil
		previous = nil
		for _, mask in masks do
			cover(mask, nil)
		end
	end
end

local function update()
	local camera = workspace.CurrentCamera
	if not camera then
		hide()
		return
	end
	local eye = camera.CFrame.Position
	-- Restrict the distant representation to hub cameras.
	-- At room height and on survey flights use the real architecture.
	if eye.Y < -15 or eye.Y > 100 or math.abs(eye.X) > 275 or eye.Z < -100 or eye.Z > 290 then
		hide()
		return
	end
	for _, mask in masks do
		if not mask.facade or not mask.facade.Parent then
			local art = workspace:FindFirstChild("CalibrationYardArt")
			cover(mask, art and art:FindFirstChild(mask.name))
		end
	end
	if eye == previous then
		return
	end
	if not parts[1] then
		build()
	end
	for i, base in bases do
		frames[i] = base + eye * weights[i]
	end
	if not previous then
		for i, p in parts do
			p.CFrame = frames[i]
		end
		model.Parent = workspace
	else
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	previous = eye
end

local function refresh()
	RunService:UnbindFromRenderStep("TowerHorizon")
	if settings.SavedQualityLevel == Enum.SavedQualitySetting.QualityLevel1 then
		RunService:BindToRenderStep("TowerHorizon", Enum.RenderPriority.Camera.Value + 5, update)
	else
		hide()
	end
end
settings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(refresh)
refresh()
