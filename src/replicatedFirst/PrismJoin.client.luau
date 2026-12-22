--!strict
-- One per connection. Nothing in this first paint depends on ReplicatedStorage.
local first = game:GetService("ReplicatedFirst")
local players = game:GetService("Players")
local run = game:GetService("RunService")
local starter = game:GetService("StarterGui")
local gui = Instance.new("ScreenGui")
gui.Name = "PrismJoin"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ClipToDeviceSafeArea = false
gui.DisplayOrder = 10000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function frame(parent: Instance, name: string, color: Color3, size: UDim2)
	local object = Instance.new("Frame")
	object.Name = name
	object.BorderSizePixel = 0
	object.BackgroundColor3 = color
	object.Size = size
	object.Parent = parent
	return object
end

local function round(object: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = object
end

local navy = Color3.fromRGB(10, 12, 43)
local backdrop = frame(gui, "Backdrop", Color3.fromRGB(27, 20, 79), UDim2.fromScale(1, 1))
backdrop.Active = true
local fallback = Instance.new("TextLabel")
fallback.Name = "Title"
fallback.BackgroundTransparency = 1
fallback.Size = UDim2.fromScale(0.36, 0.36)
fallback.Position = UDim2.fromScale(0.07, 0.31)
fallback.Font = Enum.Font.Bangers
fallback.TextColor3 = Color3.fromRGB(255, 222, 70)
fallback.TextScaled = true
fallback.Text = "STEAL A\nSUPERHERO PET"
fallback.Parent = backdrop

-- Approved option 3 artwork, with the track removed. Preserve the face and title
-- on wide screens and extend the indigo background on taller displays.
local art = Instance.new("ImageLabel")
art.Name = "Prismhorn"
art.BackgroundTransparency = 1
art.AnchorPoint = Vector2.new(0.5, 0.5)
art.Position = UDim2.fromScale(0.5, 0.5)
art.Size = UDim2.fromScale(1, 1)
art.Image = "rbxassetid://123827947372610"
art.ScaleType = Enum.ScaleType.Crop
art.Parent = backdrop
art.ClipsDescendants = true

-- Keep the single-image first paint underneath as the four sections resolve.
local canvas = frame(art, "FullResolution", navy, UDim2.fromScale(1, 1))
canvas.BackgroundTransparency = 1
canvas.AnchorPoint = Vector2.new(0.5, 0.5)
canvas.Position = UDim2.fromScale(0.5, 0.5)
local tiles: { ImageLabel } = {}
for i, id in { "71964508285845", "131784283709379", "102428242798890", "93059117055198" } do
	local tile = Instance.new("ImageLabel")
	tile.BackgroundTransparency = 1
	tile.Size = UDim2.fromScale(0.5, 0.5)
	tile.Position = UDim2.fromScale((i - 1) % 2 / 2, math.floor((i - 1) / 2) / 2)
	tile.Image = "rbxassetid://" .. id
	tile.Parent = canvas
	table.insert(tiles, tile)
end

local track = frame(backdrop, "Track", navy, UDim2.fromScale(0.35, 0.041))
track.AnchorPoint = Vector2.new(0.5, 0.5)
track.Position = UDim2.fromScale(0.25, 0.79)
round(track)
local inset = frame(track, "Inset", Color3.fromRGB(37, 33, 76), UDim2.fromScale(0.984, 0.76))
inset.Position = UDim2.fromScale(0.008, 0.12)
round(inset)
local bar = frame(inset, "Fill", Color3.new(1, 1, 1), UDim2.fromScale(0.04, 1))
round(bar)
local gradient = Instance.new("UIGradient")
gradient.Rotation = 90
gradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(249, 244, 255)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(191, 133, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(124, 59, 252)),
})
gradient.Parent = bar
local glint = frame(bar, "Glint", Color3.new(1, 1, 1), UDim2.fromScale(1, 1))
round(glint)
local sweep = Instance.new("UIGradient")
sweep.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.37, 1),
	NumberSequenceKeypoint.new(0.5, 0.23),
	NumberSequenceKeypoint.new(0.63, 1),
	NumberSequenceKeypoint.new(1, 1),
})
sweep.Parent = glint
local gem = frame(bar, "Crystal", navy, UDim2.fromScale(1, 1.45))
gem.AnchorPoint = Vector2.new(0.5, 0.5)
gem.Position = UDim2.fromScale(1, 0.5)
gem.Rotation = 45
local facet = frame(gem, "Facet", Color3.new(1, 1, 1), UDim2.fromScale(0.72, 0.72))
facet.Position = UDim2.fromScale(0.14, 0.14)
local shine = Instance.new("UIGradient")
shine.Color = ColorSequence.new(Color3.fromRGB(196, 255, 255), Color3.fromRGB(0, 175, 255))
shine.Parent = facet

local function layout()
	local size = backdrop.AbsoluteSize
	local ratio = size.X / math.max(1, size.Y)
	local height = math.clamp(ratio / (16 / 9), 0.01, 1.46)
	art.Size = UDim2.fromScale(1, height)
	-- Match ScaleType.Crop even when the ultrawide height cap is active.
	local scale = math.max(size.X / 1920, size.Y * height / 1080)
	canvas.Size = UDim2.fromOffset(2 * math.ceil(960 * scale), 2 * math.ceil(540 * scale))
	track.Position = UDim2.fromScale(0.25, 0.5 + 0.29 * height)
	track.Size = UDim2.fromScale(0.35, 0.041 * math.min(height, 1))
	local side = math.round(0.045 * math.min(size.Y, size.X * 9 / 16))
	gem.Size = UDim2.fromOffset(side, side)
end
backdrop:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
gui.Parent = players.LocalPlayer:WaitForChild("PlayerGui")
layout()
first:RemoveDefaultLoadingScreen()
local hidden = {}
for _, kind in Enum.CoreGuiType:GetEnumItems() do
	if kind ~= Enum.CoreGuiType.All then
		pcall(function()
			if starter:GetCoreGuiEnabled(kind) then
				starter:SetCoreGuiEnabled(kind, false)
				table.insert(hidden, kind)
			end
		end)
	end
end

-- Start the visual clock on a rendered frame, not during initial replication.
run.PreRender:Wait()
local started = os.clock()
local progress = 0.04
repeat
	run.PreRender:Wait()
	local elapsed = os.clock() - started
	progress = 0.04 + 0.94 * elapsed / (elapsed + 1.1)
	sweep.Offset = Vector2.new((elapsed % 1.35) - 0.675, 0)
	bar.Size = UDim2.fromScale(progress, 1)
	local complete = true
	for _, tile in tiles do
		complete = complete and tile.IsLoaded
	end
	fallback.Visible = not (art.IsLoaded or complete)
until gui:GetAttribute("Destination") ~= nil or elapsed >= 25

glint.Visible = false
-- As soon as the first interactive frame is mounted, expose it without a timed hold.
local finish = os.clock()
repeat
	run.PreRender:Wait()
	local t = math.min(1, (os.clock() - finish) / 0.08)
	bar.Size = UDim2.fromScale(1 - (1 - progress) * (1 - t) ^ 2, 1)
until t == 1
track.Visible = false
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
local fade = os.clock()
local full = true
for _, tile in tiles do
	full = full and tile.IsLoaded
end
canvas.Visible = full or not art.IsLoaded
repeat
	run.PreRender:Wait()
	local t = math.min(1, (os.clock() - fade) / 0.16)
	fallback.TextTransparency = t
	art.ImageTransparency = if full then 1 else t
	for _, tile in tiles do
		tile.ImageTransparency = t
	end
	backdrop.BackgroundTransparency = t
until t == 1
for _, kind in hidden do
	pcall(starter.SetCoreGuiEnabled, starter, kind, true)
end
gui:Destroy()
