-- Portal trips look like travel: the portal swallows the avatar and its pet, the camera rushes down
-- a tunnel in the destination's colour for as long as the room needs, and a ring opens onto it.
-- Presentation only. TowerTravel owns the handshake, the timings that gate it and the destination.
--
--   local trip = PortalTunnel.Open({ color, title, portal = Vector3?, root, reduced, pull = 0.25 })
--   trip:Covered()              the old room is hidden, so the avatar may move
--   trip:Burst(root?)           open onto the avatar where it now stands. Give the player's camera
--                               back first; the opening only leans on it
--   trip:Cancel()               drop everything at once
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Content = game:GetService("ContentProvider")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Art = require(Shared:WaitForChild("Vfx"):WaitForChild("PortalTravel"))
local Meshes = require(script.Parent:WaitForChild("controllers"):WaitForChild("VfxMeshPool"))
local Sound = require(script.Parent:WaitForChild("feedback"):WaitForChild("Sound"))

local PULL, BURST = 0.25, 0.35
local WALLS = 4 -- nested copies keep the far end of the tunnel sharp
local STEP = "PortalTunnel"
local WHITE = Color3.new(1, 1, 1)
local player = Players.LocalPlayer

local Tunnel = { PULL = PULL, BURST = BURST }
local Trip = {}
Trip.__index = Trip
local current
local ready = false

local gui = Instance.new("ScreenGui")
gui.Name = "PortalTunnel"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 501 -- directly above TowerTransfer, which keeps blocking taps
gui.ResetOnSpawn = false
gui.Enabled = false

local function image(id, z)
	local v = Instance.new("ImageLabel")
	v.BackgroundTransparency = 1
	v.AnchorPoint = Vector2.new(0.5, 0.5)
	v.Image = id
	v.ZIndex = z
	v.Visible = false
	v.Parent = gui
	return v
end

local base = Instance.new("Frame")
base.Size = UDim2.fromScale(1, 1)
base.BorderSizePixel = 0
base.BackgroundTransparency = 1
base.Parent = gui
local walls = {}
for i = 1, WALLS do
	walls[i] = image(Art.Swirl, 1 + i)
end
local iris = image(Art.Iris, 7)
local streaks = { image(Art.Streaks, 8), image(Art.Streaks, 9) }
local rim = image(Art.Rim, 10)
local inrush = image(Art.Inrush.id, 11)
inrush.ImageRectSize = Vector2.new(Art.CELL, Art.CELL)
local core = image(Art.Core, 12)
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.75)
label.Size = UDim2.fromScale(0.8, 0.09)
label.BackgroundTransparency = 1
label.TextScaled = true
label.Font = Enum.Font.GothamBlack
label.TextColor3 = WHITE
label.ZIndex = 13
label.Parent = gui
local limit = Instance.new("UITextSizeConstraint")
limit.MaxTextSize = 44
limit.Parent = label
local ink = Instance.new("UIStroke")
ink.Thickness = 4
ink.Color = Color3.fromHex("0B1A33")
ink.Parent = label
local pop = Instance.new("UIScale")
pop.Parent = label

local function sheet(view, info, elapsed)
	local frame = math.floor(elapsed / info.length * info.frames)
	view.Visible = frame >= 0 and frame < info.frames
	view.ImageRectOffset = Vector2.new(frame % 4, frame // 4 % 4) * Art.CELL
	return view.Visible
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function place(view, center, side, turn)
	view.Position = UDim2.fromOffset(center.X, center.Y)
	view.Size = UDim2.fromOffset(side, side)
	view.Rotation = turn or 0
end

-- A pale destination still needs a tunnel with colour in it.
local function rich(color)
	local h, s = color:ToHSV()
	return Color3.fromHSV(h, math.clamp(s * 1.25, 0.5, 0.92), 1)
end

local function travellers()
	local list = {}
	local character = player.Character
	if character then
		table.insert(list, character)
	end
	local pets = workspace:FindFirstChild("EchowingCompanions")
	for _, model in if pets then pets:GetChildren() else {} do
		if model:GetAttribute("OwnerUserId") == player.UserId then
			table.insert(list, model)
		end
	end
	return list
end

-- The body turns to light: one highlight each, then the parts go out as the streak carries it off.
function Trip:_glow()
	for _, model in travellers() do
		local light = Instance.new("Highlight")
		light.FillColor = self.color:Lerp(WHITE, 0.7)
		light.OutlineColor = self.color
		light.FillTransparency = 1
		light.OutlineTransparency = 1
		light.DepthMode = Enum.HighlightDepthMode.Occluded
		light.Adornee = model
		light.Parent = gui
		table.insert(self.lights, { light = light, model = model })
	end
end

function Trip:_darken()
	for _, row in self.lights do
		row.light:Destroy()
	end
	table.clear(self.lights)
end

function Trip:_veil(amount)
	for _, row in self.lights do
		if not row.parts then
			row.parts = {}
			for _, item in row.model:GetDescendants() do
				if item:IsA("BasePart") or item:IsA("Decal") then
					row.parts[item] = item.LocalTransparencyModifier
				end
			end
		end
		for item, before in row.parts do
			item.LocalTransparencyModifier = math.max(before, amount)
			self.veiled[item] = before
		end
	end
end

function Trip:_unveil()
	for item, before in self.veiled do
		item.LocalTransparencyModifier = before
	end
	table.clear(self.veiled)
end

function Trip:_mesh(name, size, frame, color, transparency)
	local h = Meshes.Acquire(name, {
		material = Enum.Material.Neon,
		color = color,
		transparency = transparency,
		outline = false,
		castId = self,
		size = size,
		cframe = frame,
		lifetime = 4,
	})
	return h
end

function Trip:Covered()
	return self.phase ~= "Pull"
end

function Trip:_pull(t, screen)
	local p = math.clamp(t / self.pull, 0, 1)
	local view = self.camera
	local center = screen / 2
	local cover = screen.Magnitude / 2
	local start, size = center, cover * 0.12
	if self.portal then
		local point, front = view:WorldToViewportPoint(self.portal)
		if front then
			start = Vector2.new(math.clamp(point.X, 0, screen.X), math.clamp(point.Y, 0, screen.Y))
			size = 7 * screen.Y / (2 * math.max(point.Z, 6) * math.tan(math.rad(view.FieldOfView / 2)))
		end
	end
	if self.reduced then
		size = 0
	else
		-- Lean into the portal, then let it take the camera.
		local push = p * p
		if self.portal and self.shot then
			local from = self.shot.Position
			local way = self.portal - from
			local reach = math.min(way.Magnitude * 0.42, math.max(0, way.Magnitude - 9))
			local at = from + way.Unit * reach * push
			local aim = self.shot:Lerp(CFrame.lookAt(from, self.portal), smooth(p) * 0.85)
			view.CFrame = CFrame.new(at) * aim.Rotation
		end
		view.FieldOfView = self.fov + 20 * push
		for _, row in self.lights do
			row.light.FillTransparency = 1 - smooth(p / 0.38)
			row.light.OutlineTransparency = row.light.FillTransparency
		end
		if p > 0.42 then
			self:_veil(smooth((p - 0.42) / 0.3))
		end
		for _, row in self.streams do
			local q = math.clamp((p - row.delay) / 0.62, 0, 1)
			local head, tail = 1 - (1 - q) ^ 2.2, math.max(0, q * 1.5 - 0.5) ^ 1.6
			local way = row.to - row.from
			local length = math.max(0.4, way.Magnitude * (head - tail))
			row.mesh:SetSize(Vector3.new(row.width, row.width * 0.8, length))
			row.mesh:PivotTo(CFrame.lookAt(row.from + way * (head + tail) / 2, row.to))
			row.mesh:SetTransparency(if q <= 0 or q >= 1 then 1 else 0.1)
		end
		if self.portal then
			inrush.ImageColor3 = self.color:Lerp(WHITE, 0.25)
			sheet(inrush, Art.Inrush, p * Art.Inrush.length * 0.86)
			place(inrush, start, math.min(size * 5.2, cover * 1.1), 0)
		end
	end
	-- The mouth of the tunnel grows out of the portal until it covers the frame.
	local grow = math.clamp((p - (if self.reduced then 0 else 0.34)) / (if self.reduced then 1 else 0.66), 0, 1)
	local bite = if self.reduced then smooth(grow) else grow ^ 2.4
	local radius = size * math.min(1, grow * 5) * (1 - bite) + cover * 1.04 * bite
	local middle = start:Lerp(center, smooth(grow))
	self:_walls(radius / Art.EDGE * 2, middle, grow > 0)
	rim.Visible = grow > 0
	place(rim, middle, radius / Art.LIP * 2, -self.turn * 1.6)
	if p >= 1 then
		self.phase, self.level = "Tunnel", 0
		self.covered = os.clock()
		rim.Visible, inrush.Visible = false, false
		base.BackgroundTransparency = 0
		if self.shot then
			view.CFrame = self.shot
		end
		view.FieldOfView = self.fov
		Meshes.ReleaseCast(self)
		table.clear(self.streams)
		self:_darken()
	end
end

-- Identical nested copies line up at every octave, so the loop never shows a seam.
function Trip:_walls(side, center, visible)
	for i, wall in walls do
		wall.Visible = visible
		place(wall, center, side / 2 ^ (i - 1), self.turn)
	end
end

function Trip:_travel(dt, screen)
	local center = screen / 2
	local cover = screen.Magnitude / 2
	local side = cover / Art.EDGE * 2.02
	local since = if self.covered then os.clock() - self.covered else 0
	self:_walls(side * 2 ^ self.level, center, self.phase == "Tunnel")
	local flow = if self.reduced then 0 else smooth(since / 0.12) * (1 - self.open)
	for i, view in streaks do
		self.rush[i] = (self.rush[i] + dt * (if i == 1 then 3.4 else 2.3)) % 1
		view.Visible = flow > 0.02
		view.ImageTransparency = 1 - flow * (if i == 1 then 1 else 0.7)
		-- The rim of a one-octave loop fades in and out rather than popping.
		place(view, center, side * (1.15 + 0.15 * i) * 2 ^ self.rush[i], self.turn * (if i == 1 then 0.6 else -0.35) + i * 71)
	end
	local beat = if self.reduced then 1 else 1 + 0.07 * math.sin(os.clock() * 21)
	core.Visible = true
	core.ImageTransparency = if self.reduced then 0.55 else 0
	place(core, center, cover * 0.95 * beat, -self.turn * 0.5)
	label.Visible = true
	pop.Scale = if self.reduced then 1 else 1 + 0.28 * (1 - smooth(since / 0.16))
end

function Trip:_burst(t, dt, screen)
	local p = math.clamp(t / BURST, 0, 1)
	local center = screen / 2
	local cover = screen.Magnitude / 2
	self.open = smooth(p * 2.2)
	self:_travel(dt, screen)
	base.BackgroundTransparency = 1
	local side = cover / Art.EDGE * 2.02 * 2 ^ self.shut
	local wide = cover * 1.12 / (Art.DOOR * side / 2)
	local e = if self.reduced then smooth(p) else 1 - (1 - p) ^ 1.9
	iris.Visible = p < 1
	place(iris, center, side * wide ^ e, self.turn)
	iris.ImageTransparency = smooth((p - 0.82) / 0.18)
	local flash = if self.reduced then 1 else math.clamp(p / 0.42, 0, 1)
	core.Visible = flash < 1
	core.ImageTransparency = flash ^ 1.4
	place(core, center, cover * (0.95 + 1.5 * flash), -self.turn * 0.5)
	label.TextTransparency = smooth((p - 0.35) / 0.55)
	ink.Transparency = label.TextTransparency
	if self.arrived and not self.reduced then
		-- The player's own camera is live again. Come out close and wide along its line of sight,
		-- dip with the landing, then settle exactly onto it.
		local q = 1 - (1 - p) ^ 3
		local dip = math.sin(math.clamp((p - 0.12) / 0.5, 0, 1) * math.pi) * 0.35
		local view, focus = self.camera.CFrame, self.camera.Focus.Position
		self.camera.CFrame = view + (focus - view.Position) * 0.3 * (1 - q) - Vector3.yAxis * dip
		self.camera.FieldOfView = self.fov + 16 * (1 - q)
	end
	for _, row in self.lights do
		row.light.FillTransparency = smooth(p / 0.85)
		row.light.OutlineTransparency = row.light.FillTransparency
	end
	if p >= 1 then
		self.phase = "Tail"
		for _, view in { iris, core, rim, streaks[1], streaks[2] } do
			view.Visible = false
		end
		label.Visible = false
		self:_darken()
		self.camera.FieldOfView = self.fov
	end
end

-- A flat Niagara ripple under both travellers, with a solid ring riding its front.
function Trip:_ground(t)
	local info = Art.Landing
	local q = math.clamp(t / info.length, 0, 1)
	for _, row in self.prints do
		if row.view then
			sheet(row.view, info, t)
		end
		local k = 1 - (1 - q) ^ 3.1
		row.ring:SetSize(Vector3.new(row.size * (0.12 + 0.76 * k), row.size * 0.05 * (1 - q * 0.8), row.size * (0.12 + 0.76 * k)))
		row.ring:SetTransparency(0.1 + 0.9 * smooth((q - 0.15) / 0.7))
	end
	if q >= 1 then
		self:Cancel()
	end
end

function Trip:_land(root)
	for i, model in travellers() do
		local at = if model == player.Character then root.Position else model:GetPivot().Position
		if (at - root.Position).Magnitude > 45 then
			continue
		end
		local filter = RaycastParams.new()
		filter.FilterDescendantsInstances = travellers()
		local hit = workspace:Raycast(at + Vector3.yAxis * 2, Vector3.yAxis * -24, filter)
		local floor = if hit then hit.Position else at - Vector3.yAxis * 3
		local size = if model == player.Character then 17 else 22
		local ring = self:_mesh("ShockDisc", Vector3.new(size * 0.12, 0.6, size * 0.12), CFrame.new(floor + Vector3.yAxis * 0.12), self.color:Lerp(WHITE, 0.35), 0.1)
		if not ring then
			continue
		end
		local view
		if not self.reduced then
			local plate = Instance.new("Part")
			plate.Name = "PortalLanding"
			plate.Anchored, plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.CastShadow = true, false, false, false, false
			plate.Transparency = 1
			plate.Size = Vector3.new(size, 0.05, size)
			plate.CFrame = CFrame.new(floor + Vector3.yAxis * (0.1 + i * 0.02))
			local face = Instance.new("SurfaceGui")
			face.Face = Enum.NormalId.Top
			face.LightInfluence = 0
			face.Brightness = 1.6
			face.CanvasSize = Vector2.new(256, 256)
			face.Parent = plate
			view = Instance.new("ImageLabel")
			view.BackgroundTransparency = 1
			view.Size = UDim2.fromScale(1, 1)
			view.Image = Art.Landing.id
			view.ImageRectSize = Vector2.new(Art.CELL, Art.CELL)
			view.ImageColor3 = self.color:Lerp(WHITE, 0.2)
			view.Parent = face
			plate.Parent = workspace
			table.insert(self.plates, plate)
		end
		table.insert(self.prints, { view = view, ring = ring, size = size })
	end
end

function Trip:Burst(root)
	if self.phase == "Burst" or self.phase == "Tail" or self.phase == "Done" then
		return
	end
	self.phase, self.opened, self.shut, self.arrived = "Burst", os.clock(), self.level, root ~= nil
	self:_darken()
	self:_unveil()
	if root then
		if not self.reduced then
			self:_glow()
		end
		self:_land(root)
		Sound.Play("PortalWhoosh", { origin = root.Position, volume = 0.6, pitch = 1.3 })
	end
end

function Trip:_step(dt)
	local now = os.clock()
	local screen = gui.AbsoluteSize
	if self.phase ~= "Pull" then
		self.level = (self.level + dt * (if self.reduced then 0.3 else 1.75)) % 1
	end
	self.turn += dt * (if self.reduced then 5 else 46)
	if self.phase == "Pull" then
		self:_pull(now - self.started, screen)
	elseif self.phase == "Tunnel" then
		self:_travel(dt, screen)
	else
		if self.phase == "Burst" then
			self:_burst(now - self.opened, dt, screen)
		end
		if self.phase ~= "Done" then
			self:_ground(now - self.opened)
		end
	end
end

function Trip:Cancel()
	if self.phase == "Done" then
		return
	end
	local early = self.phase ~= "Tail"
	self.phase = "Done"
	Run:UnbindFromRenderStep(STEP)
	gui.Enabled = false
	Meshes.ReleaseCast(self)
	for _, plate in self.plates do
		plate:Destroy()
	end
	self:_darken()
	self:_unveil()
	if early then
		self.camera.FieldOfView = self.fov
	end
	if current == self then
		current = nil
	end
end

function Tunnel.Open(options)
	if current then
		current:Cancel()
	end
	local color = rich(options.color)
	local self = setmetatable({
		phase = "Pull",
		started = os.clock(),
		pull = options.pull or PULL,
		reduced = options.reduced == true,
		color = color,
		portal = options.portal,
		camera = workspace.CurrentCamera,
		shot = workspace.CurrentCamera.CFrame,
		fov = workspace.CurrentCamera.FieldOfView,
		level = 0,
		turn = 0,
		open = 0,
		rush = { 0, 0.5 },
		lights = {},
		veiled = {},
		streams = {},
		prints = {},
		plates = {},
	}, Trip)
	current = self
	base.BackgroundColor3 = Color3.fromHex("0B1A33"):Lerp(color, 0.22)
	base.BackgroundTransparency = 1
	for _, view in walls do
		view.ImageColor3 = color
	end
	iris.ImageColor3, iris.ImageTransparency, iris.Visible = color, 0, false
	rim.ImageColor3 = color:Lerp(WHITE, 0.3)
	core.ImageColor3 = color:Lerp(WHITE, 0.72)
	for _, view in streaks do
		view.ImageColor3 = color:Lerp(WHITE, 0.6)
		view.Visible = false
	end
	core.Visible, inrush.Visible = false, false
	label.Text = options.title or ""
	label.TextTransparency, ink.Transparency = 0, 0
	label.Visible = false
	gui.Parent = player:WaitForChild("PlayerGui")
	gui.Enabled = true
	if not self.reduced then
		self:_glow()
		if self.portal then
			for i, row in self.lights do
				local from = row.model:GetPivot().Position
				local mesh = self:_mesh("StreakSheaf", Vector3.new(2, 1.6, 0.4), CFrame.lookAt(from, self.portal), color:Lerp(WHITE, 0.45), 1)
				if mesh then
					table.insert(self.streams, { mesh = mesh, from = from, to = self.portal, delay = 0.16 + 0.06 * i, width = if i == 1 then 3.4 else 5 })
				end
			end
		end
	end
	Sound.Play("PortalWhoosh", { origin = self.portal or self.shot.Position })
	Run:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value - 1, function(dt)
		self:_step(dt)
	end)
	return self
end

-- The art must already be in memory: a trip never waits for its own tunnel.
function Tunnel.Ready()
	return ready
end

task.spawn(function()
	gui.Parent = player:WaitForChild("PlayerGui")
	local landing = Instance.new("ImageLabel")
	landing.Image = Art.Landing.id
	local views = { walls[1], iris, streaks[1], rim, core, inrush, landing }
	Meshes.Prewarm({ "StreakSheaf", "ShockDisc" }, 2)
	-- Until every page is in memory the trips keep their plain cover.
	for wait = 1, 8 do
		local failed = false
		pcall(Content.PreloadAsync, Content, views)
		for _, view in views do
			failed = failed or Content:GetAssetFetchStatus(view.Image) ~= Enum.AssetFetchStatus.Success
		end
		if not failed then
			ready = true
			return
		end
		task.wait(wait * 10)
	end
end)

return Tunnel
