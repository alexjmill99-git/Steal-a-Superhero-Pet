--!nonstrict
-- Section-local scenery. This script owns no gameplay parts or replicated state.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bellId = require(shared:WaitForChild("SoundAssets")).AmbienceSpotZone10
local fx = script.Parent:WaitForChild("feedback")
local landmarks = require(fx:WaitForChild("ZoneLandmarks"))
local atmosphere = require(fx:WaitForChild("ZoneAtmosphere"))
-- Mirrors tools/build_review_world.py. Court lengths are deliberately excluded.
local fields = {
	{ 65, 260 },
	{ 260, 470 },
	{ 578, 864 },
	{ 989, 1397 },
	{ 1605, 2021 },
	{ 2237, 2657 },
	{ 2873, 3297 },
	{ 3517, 3945 },
	{ 4165, 4597 },
	{ 4821, 5253 },
	{ 5477, 5913 },
}
local sections = {}
local bellAt = -100
local mobile = UserInputService.TouchEnabled
local function dispose(index)
	local row = sections[index]
	if row then
		for _, connection in row.listeners do
			connection:Disconnect()
		end
		row.model:Destroy()
		sections[index] = nil
	end
end
local function bindBell(row)
	-- Use the mixer's existing nearest-source selection, cadence and mute settings.
	local marker = row.model:FindFirstChild("Clapper", true):FindFirstChildWhichIsA("BasePart")
	marker:SetAttribute("AmbienceZone", "SealSpire")
	marker:SetAttribute("AmbienceCue", "AmbienceSpotZone10")
	marker:SetAttribute("AmbienceMaxDistance", 212)
	marker:SetAttribute("AmbienceMinDistance", 36)
	marker:SetAttribute("AmbienceVolume", 0.58)
	marker:SetAttribute("AmbiencePitch", 1.1)
	marker:AddTag("AmbienceEmitter")
	local function listen(sound)
		if sound:IsA("Sound") and sound.Parent and sound.Parent.Name:match("^FeedbackCueSource") then
			table.insert(
				row.listeners,
				sound.Played:Connect(function()
					if sound.SoundId == bellId then
						bellAt = os.clock()
					end
				end)
			)
		end
	end
	for _, node in workspace.Terrain:GetDescendants() do
		listen(node)
	end
	table.insert(row.listeners, workspace.Terrain.DescendantAdded:Connect(listen))
end
local function enter(index)
	local model = Instance.new("Model")
	model.Name = "ZoneLife" .. index
	local motion = landmarks(index, model)
	local effects = Instance.new("Folder")
	effects.Name = "Atmosphere"
	effects.Parent = model
	local update = atmosphere(index, effects)
	local row = { model = model, move = motion, update = update, listeners = {}, opacity = -1, parts = {} }
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency == 0 then
			table.insert(row.parts, part)
		end
	end
	sections[index] = row
	model.Parent = workspace
	if index == 10 then
		bindBell(row)
	end
	return row
end

-- New scenery is deliberately excluded from gameplay raycasts. Test the camera
-- segment against expanded part bounds locally, including a camera inside a prop.
local function visibility(row, opacity, eye, avatar)
	local nearRim = math.max(math.abs(eye.X), math.abs(avatar.X)) > 58 or math.min(eye.Z, avatar.Z) < 84
	if row.opacity == opacity and not nearRim and not row.nearRim then
		return
	end
	local segment = avatar - eye
	local radius = segment.Magnitude + 4
	for _, part in row.parts do
		local visible = opacity
		if nearRim and (part.Position - eye).Magnitude < radius + part.Size.Magnitude * 0.5 then
			local frame = part.CFrame
			local extent = part.Size * 0.5 + Vector3.new(2, 3, 2)
			local start = frame:PointToObjectSpace(eye) / extent
			local delta = frame:VectorToObjectSpace(segment) / extent
			local t = math.clamp(-start:Dot(delta) / math.max(1e-6, delta:Dot(delta)), 0, 1)
			local nearest = start + delta * t
			-- A circumscribed sphere in scaled space conservatively includes the corners.
			visible *= math.clamp((nearest.Magnitude - math.sqrt(3)) * 2, 0, 1)
		end
		if part.LocalTransparencyModifier ~= 1 - visible then
			part.LocalTransparencyModifier = 1 - visible
		end
	end
	row.opacity = opacity
	row.nearRim = nearRim
end
local elapsed, accumulated = 0, 0
local motionTime = 0
local paused = false
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local pos = camera.CFrame.Position
	if elapsed >= 0.15 then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local p = root and root.Position
		local reduced = player:GetAttribute("ReducedEffects") == true or player:GetAttribute("EffectsQuality") == "Low"
		local warning = #CollectionService:GetTagged("EchowingCombatWarning") > 0
		paused = reduced or warning
		local muted = not p
			or math.abs(p.X) > 208
			or math.abs(p.Y) > 135
			or Lighting:FindFirstChild("CinematicSky") ~= nil
		local quality = if warning then 0 elseif reduced then 0.28 elseif mobile then 0.64 else 1
		for n, field in fields do
			local index = n - 1
			local distance = if muted or index == 0 then math.huge else math.max(field[1] - p.Z, p.Z - field[2], 0)
			if distance < 48 then
				local row = sections[index] or enter(index)
				local opacity = math.clamp(1 - distance / 48, 0, 1)
				visibility(row, opacity, pos, p)
				row.update(pos, elapsed, if distance == 0 then quality else 0)
			elseif distance >= 60 then
				dispose(index)
			elseif sections[index] then
				-- Retain briefly at the fringe to avoid churn if a player reverses.
				local row = sections[index]
				if row.opacity ~= 0 then
					for _, part in row.parts do
						part.LocalTransparencyModifier = 1
					end
					row.opacity = 0
					row.update(pos, elapsed, 0)
				end
			end
		end
		elapsed = 0
	end
	if paused then
		return
	end
	-- Resume at the same pose after warnings and Reduced Effects.
	accumulated += dt
	if accumulated >= 1 / (if mobile then 18 else 30) then
		motionTime += accumulated
		for _, row in sections do
			if row.opacity > 0 then
				row.move(motionTime, pos, os.clock() - bellAt)
			end
		end
		accumulated = 0
	end
end)
script.Destroying:Connect(function()
	heartbeat:Disconnect()
	for i in sections do
		dispose(i)
	end
end)
