-- Vendor accents and the community board stay independent of the clock entrance.
local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Settings = require(script.Parent:WaitForChild("feedback"):WaitForChild("Settings"))

local player = Players.LocalPlayer
local hub = workspace:WaitForChild("WorldReview"):WaitForChild("Hub")
local circuit = hub:WaitForChild("SkyCircuit")
local group = Instance.new("Model")
group.Name = "AcademyHub"

local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local rgb = Color3.fromHex
local ink, navy, blue, sky, white = "061947", "0D2871", "114CC4", "0AB6F3", "F8FCFF"
local glacier, orange, gold = "BDEAFF", "CF5805", "FFD12A"

-- Studio readback of the pennant export and the restricted group images in world/art/HubAcademy.
local pennantId = 114417248904709
local enamel = "rbxassetid://109616679433813"
local sheets = {
	Nova = "rbxassetid://121619036379159",
	Lantern = "rbxassetid://108540965850359",
	Dash = "rbxassetid://116144734400376",
	Satellite = "rbxassetid://88116432237973",
	Fizz = "rbxassetid://101229852698456",
}
local function dress(p, name, frame)
	p.Name, p.CFrame = name, frame
	p.Anchored, p.CastShadow = true, false
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Parent = group
	return p
end

local function block(name, frame, w, h, d, color, finish)
	local p = Instance.new("Part")
	p.Size, p.Color = V(w, h, d), rgb(color)
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if finish == "stud" then
		p.TopSurface, p.FrontSurface, p.BackSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Studs, Enum.SurfaceType.Studs
	elseif finish == "beam" then
		p.Material = Enum.Material.Neon
	elseif finish == "pin" then
		p.Shape = Enum.PartType.Cylinder
	end
	return dress(p, name, frame)
end

local carrier = block("Illumination", C(0, 16, 187), 0.1, 0.1, 0.1, ink)
carrier.Transparency = 1
local function pin(pos, axis)
	local a = Instance.new("Attachment")
	a.Position = pos - carrier.Position
	if axis then
		a.Axis = axis
	end
	a.Parent = carrier
	return a
end

local loops, shops, lamps = {}, {}, {}
local function light(at, key, size, opacity, speed, range, accent)
	local anchor = pin(at)
	local e = Instance.new("ParticleEmitter")
	e.Name, e.Texture = "NS_" .. key, sheets[key]
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
	e.FlipbookFramerate = NumberRange.new(speed)
	e.FlipbookStartRandom = true
	e.LightEmission, e.LightInfluence = if key == "Nova" then 0.4 else 0.21, 0
	e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	e.Enabled, e.LockedToPart = false, true
	e.Size, e.Transparency = NumberSequence.new(size), NumberSequence.new(1 - opacity)
	e.Speed, e.Lifetime = NumberRange.new(0), NumberRange.new(19.8)
	e.Parent = anchor
	local row = { emitter = e, at = at, range = range, accent = accent, expires = 0 }
	loops[anchor] = row
	return anchor
end

local function removeLight(anchor)
	loops[anchor] = nil
	anchor:Destroy()
end

local function spark(at, size, range)
	light(at, "Nova", size, 0.9, 10 + #carrier:GetChildren() % 6, range or 192, true)
end

local function pennant(side, z)
	local frame = if z < 150 then C(side*77,0,74)*A(0,side*.72,0)
 else C(side*87,0,151)*A(0,-side*.3,0)*C(0,0,z-179)*A(0,side*.28,0)
	local function post(name, w, h, d, y, color, finish)
		block(name, frame * C(0, y, 0), w, h, d, color, finish)
	end
	post("Skirt", 3.15, 0.48, 3.15, 0.24, ink, "stud")
	post("Foot", 2.7, 0.56, 2.7, 0.76, blue, "stud")
	post("Gilding", 2.5, 0.32, 2.5, 1.2, gold)
	post("Socket", 1.83, 3.44, 1.83, 2.97, navy, "stud")
	post("Cuff", 2.18, 0.45, 2.18, 4.76, glacier, "stud")
	-- Hang the bottom point above the shop sightline along the promenade.
	post("Pole", 0.78, 22.8, 0.78, 15.6, ink, "stud")
	post("Finial", 1.24, 0.5, 1.24, 27.04, gold)
	post("Rail", 8.21, 0.57, 0.74, 26.18, ink)
	post("Shine", 8.53, 0.21, 0.81, 26.25, gold)
	for _, h in { 5.31, 6.15, 25.63 } do
		post("Collar", 1.1, 0.33, 1.1, h, sky, "beam")
	end
	local top = frame * C(0, 28.18, 0) * A(0, 0, math.pi/4)
	block("Marker", top, 1.61, 1.61, 0.89, orange)
	block("Glow", top * C(0, 0, -0.13), 1.45, 1.45, 0.88, gold)
	block("Glint", top * C(0, 0, -0.23), 0.95, 0.95, 0.85, "FFF091", "beam")
	spark((top * C(0, 0, -0.8)).Position, 2.16, 86)
	return frame * C(0, 25.98, -0.53)
end

local hangers = {}
for _, side in { -1, 1 } do
	for _, z in { 125, 179.5 } do
		table.insert(hangers, pennant(side, z))
	end
end

-- Mount the likes display on the Trails side, opposite the limited offer.
local function communityBoard()
	local storage = game:GetService("ReplicatedStorage")
	local frame = C(49, 25, 250) * A(0, 0.22, 0)
	for _, side in { -1, 1 } do
		local arm = frame * C(side * 11, 0, 0)
		block("Wall bracket", arm * C(0, 0, 9), 1.35, 4, 18, navy)
		for _, y in { -6.3, 6.3 } do
			local mount = arm * C(0, y, -0.58) * A(0, 0, math.pi / 4)
			block("Clasp", mount, 1.55, 1.55, 0.8, navy)
			block("Rivet", mount * C(0, 0, -0.45), 0.87, 0.87, 0.2, gold)
		end
	end
	block("Like goal", frame, 28.6, 12.5, 1, ink)
	block("Gold edge", frame * C(0, 0, -0.5), 28.2, 12.1, 0.2, gold)
	local face = block("Community", frame * C(0, 0, -0.62), 27.6, 11.5, 0.16, navy)
	local gui = Instance.new("SurfaceGui")
	gui.MaxDistance = 330
	gui.Name, gui.CanvasSize = "LikeGoal", Vector2.new(1200, 500)
	gui.SizingMode, gui.LightInfluence = Enum.SurfaceGuiSizingMode.FixedSize, 0
	gui.Face, gui.Parent = Enum.NormalId.Front, face
	local function label(y, height, color)
		local t = Instance.new("TextLabel")
		t.Size, t.Position = UDim2.fromOffset(1160, height), UDim2.fromOffset(20, y)
		t.BackgroundTransparency, t.TextScaled = 1, true
		t.Font, t.TextColor3 = Enum.Font.GothamBlack, rgb(color)
		t.TextStrokeColor3, t.TextStrokeTransparency = rgb(ink), 0
		t.Parent = gui
		return t
	end
	local title = label(2, 96, gold)
	local track = Instance.new("Frame")
	track.BackgroundColor3, track.BorderSizePixel = rgb(ink), 0
	track.Position, track.Size = UDim2.fromOffset(45, 101), UDim2.fromOffset(1110, 28)
	track.Parent = gui
	local fill = track:Clone()
	fill.BackgroundColor3, fill.Position, fill.Parent = rgb("38EFBA"), UDim2.new(), track
	for _, part in { track, fill } do
		Instance.new("UICorner", part).CornerRadius = UDim.new(0.5, 0)
	end
	label(132, 78, white).Text = "FREE NIGHT SKY PACK"
	local cards = Instance.new("Frame")
	cards.BackgroundTransparency, cards.Size, cards.Parent = 1, UDim2.fromScale(1, 1), gui
	local React = require(storage.Packages.React)
	local Card = require(script.Parent.ui.PetCard)
	local catalog = require(storage.Shared.Pets.PackCatalog)
	local pack = catalog.Packs["Night Sky"]
	local children = {}
	for i, outcome in pack.odds do
		local pet = catalog.Pets[outcome.id]
		local x = 66 + (i - 1) * 220 + (if i > 3 then 24 else 0)
		children[outcome.id] = Card.compact({
			id = outcome.id, title = pet.name, rarity = pet.rarity, level = 1,
			x = x, y = 216, w = 168, h = 210, shopFinish = true,
			caption = ("Base %d%%"):format(math.round(100 * outcome.chance)),
		})
	end
	local root = require(storage.Packages.ReactRoblox).createRoot(cards)
	root:render(React.createElement(React.Fragment, nil, children))
	gui.Destroying:Once(function()
		root:unmount()
	end)
	local function rarity(text, x, width, color)
		local t = label(431, 64, color)
		t.Text, t.Size, t.Position = text, UDim2.fromOffset(width, 64), UDim2.fromOffset(x, 431)
	end
	rarity("DEVELOPER", 40, 660, "CEB6FF")
	rarity("CREATOR", 724, 440, "65F4FF")
	local function update()
		local likes = storage:GetAttribute("CommunityLikes")
		local won = likes and likes >= 100
		title.Text = if won then "👍 100 LIKES REACHED!" elseif likes then ("👍 %d / 100 LIKES"):format(likes)
			else "👍 GOAL: 100 LIKES"
		fill.Size = UDim2.fromScale(math.clamp((likes or 0) / 100, 0, 1), 1)
	end
	storage:GetAttributeChangedSignal("CommunityLikes"):Connect(update)
	update()
end
communityBoard()
group.Parent = workspace

-- Mesh requests are independent of the gate collision and storefronts.
local function mount(name, id, size, center, frames)
	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromAssetId(id), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if not ok then
		warn("Academy mesh unavailable", name, part)
		return
	end
	part.Size, part.TextureID = size, enamel
	part.Color, part.Material = Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
	if group.Parent then
		for _, frame in frames do
			dress(part:Clone(), name, frame * C(center) * A(0, math.pi, 0))
		end
	end
	part:Destroy()
end
task.spawn(mount, "Pennant", pennantId, V(7, 12.4, 1.60402), V(0, -6.2, -0.52201), hangers)

-- Follow the actual beacons and counters, including when they stream out and return.
local function addLamp(p)
	if p.Name ~= "Beacon" or not p:IsA("BasePart") or lamps[p] then
		return
	end
	local a = light(p.Position, "Lantern", 3.95, 0.7, 6 + math.abs(p.Position.Z) % 3, 64, true)
	-- Let the halo peek through the existing bright glass without washing out the post.
	loops[a].emitter.ZOffset = 0.83
	local pool = Instance.new("PointLight")
	pool.Name = "Footlight"
	pool.Color, pool.Range, pool.Brightness = rgb("38CBFF"), 6, 0.64
	pool.Enabled, pool.Shadows = false, false
	pool.Parent = a
	loops[a].pool = pool
	local rim = p.Position + V(-math.sign(p.Position.X) * 0.48, 0.79, 0)
	local glint = light(rim, "Nova", 0.98, 0.72, 8, 23, true)
	loops[glint].emitter.ZOffset = 0.76
	lamps[p] = { halo = a, glint = glint }
end

local function removeLamp(p)
	if lamps[p] then
		removeLight(lamps[p].halo)
		removeLight(lamps[p].glint)
		lamps[p] = nil
	end
end

local counters = {
	TrailCounter = { "Dash", "FF77CC", 2.46, 12 },
	AuraCounter = { "Satellite", "29EBFB", 2.07, 9 },
	SupplyCounter = { "Fizz", "C38DFF", 1.97, 8 },
}

local function refreshVendors()
	local court = hub:FindFirstChild("VendorCourt")
	for name, style in counters do
		local stall = court and court:FindFirstChild(name)
		local hull = stall and stall:FindFirstChild("CounterHull")
		local shop = shops[name]
		if shop and (not hull or hull ~= shop.hull or hull.CFrame ~= shop.frame) then
			for _, a in shop.lights do
				removeLight(a)
			end
			for _, p in shop.parts do
				p:Destroy()
			end
			shops[name] = nil
		end
		if hull and not shops[name] then
			local row = { hull = hull, frame = hull.CFrame, lights = {}, parts = {} }
			shops[name] = row
			-- Twin inlaid projectors at the ends of the counter, away from the keeper and stock sign.
			for _, side in { -1, 1 } do
				local f = hull.CFrame * C(side * 5.73, hull.Size.Y/2 + 0.12, -0.55)
				table.insert(row.parts, block("Projector", f, 2.21, 0.24, 1.35, ink, "stud"))
				table.insert(row.parts, block("Lens", f * C(0, 0.16, 0), 1.84, 0.12, 0.89, style[2], "beam"))
				local a = light((f * C(0, 1.74, 0)).Position, style[1], style[3], 0.95, style[4], 62)
				table.insert(row.lights, a)
				local e = loops[a].emitter
				if name == "TrailCounter" then
					e.Rotation = NumberRange.new(24)
				end
				table.insert(row.lights, light((f * C(0, 0.38, -0.08)).Position, "Nova", 0.79, 0.64, 9, 43, true))
			end
		end
	end
end

local added = circuit.ChildAdded:Connect(addLamp)
local removed = circuit.ChildRemoved:Connect(removeLamp)
for _, p in circuit:GetChildren() do
	addLamp(p)
end
refreshVendors()

-- Request images by type. Raw asset IDs can fail to preload before any Beam has referenced them.
task.spawn(function()
	local wanted = {}
	local function request(uri)
		local image = Instance.new("ImageLabel")
		image.Image = uri
		table.insert(wanted, image)
	end
	for _, uri in sheets do
		request(uri)
	end
	request(enamel)
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(wanted)
	end)
	for _, image in wanted do
		image:Destroy()
	end
	if not ok then
		warn("Academy preload", err)
	end
end)

local function illuminate(origin, now, reduced)
	for _, row in loops do
		local active = origin and (origin - row.at).Magnitude < row.range and not (row.accent and reduced)
		if row.pool then
			row.pool.Enabled = active and (origin - row.at).Magnitude < 30 or false
		end
		if active then
			-- One stationary sprite per socket. Refresh within the 20 second particle lifetime.
			if now >= row.expires then
				row.emitter:Clear()
				row.emitter:Emit(1)
				row.expires = now + 19
			end
		elseif row.expires > 0 then
			row.emitter:Clear()
			row.expires = 0
		end
	end
end

local check, vendors = 1, 0
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	check += dt
	vendors += dt
	if check >= 0.16 then
		check = 0
		if vendors >= 0.75 then
			vendors = 0
			refreshVendors()
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local p = root and root.Position
		local active = p ~= nil and p.Z > -40 and p.Z < 315 and math.abs(p.X) < 172 and math.abs(p.Y) < 95
		local reduced = Settings.Quality() == 1 or Settings.ReduceFlashes()
		illuminate(if active then p else nil, time(), reduced)
	end
end)

script.Destroying:Connect(function()
	heartbeat:Disconnect()
	added:Disconnect()
	removed:Disconnect()
	group:Destroy()
end)
