-- The authored idle platform is one MeshPart. During a lift, separate the standing mat
-- from the bar so the shaft and its tier plates travel with the animated hands.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Plots = require(game:GetService("ReplicatedStorage").Shared.Pets.Echowing)

local Sound = require(script.Parent.Parent.feedback.Sound)

local Weights = {}
local lifting = {}
local driver

local function part(parent, name, size, color, frame, cylinder)
	local object = Instance.new("Part")
	object.Name = name
	object.Anchored = true
	object.CanCollide = false
	object.CanTouch = false
	object.CanQuery = false
	object.Shape = if cylinder then Enum.PartType.Cylinder else Enum.PartType.Block
	object.Size = size
	object.Material = if cylinder then Enum.Material.Metal else Enum.Material.SmoothPlastic
	object.Color = Color3.fromHex(color)
	object.CFrame = frame
	object.Parent = parent
	return object
end

local function display(deck, left, right)
	local station = deck.Parent
	local idle = station:FindFirstChild("DeadliftPlatform")
	if not idle or not idle:IsA("BasePart") then
		return nil
	end
	local visuals = Instance.new("Model")
	visuals.Name = "WorkingDeadlift"
	local floor = deck.CFrame * CFrame.new(0, -deck.Size.Y / 2, 0)
	-- A dressed pen keeps its own platform. Only its bar leaves the ground.
	local skin = station:FindFirstChild("PenSkinBar")
	local skinned = {}
	if not skin then
	part(visuals, "Rubber sole", Vector3.new(9.7, 0.182, 6), "2C3334", floor * CFrame.new(0, 0.091, 0))
	part(visuals, "Standing mat", Vector3.new(9.52, 0.08, 5.84), "3E4745", floor * CFrame.new(0, 0.213, 0))
	end
	local bar = if skin then skin:Clone() else Instance.new("Model")
	bar.Name = "Loaded bar"
	local rest = floor * CFrame.new(0, 1.362, -0.13)
	if skin then
		bar:PivotTo(rest)
		for _, item in skin:GetDescendants() do
			if item:IsA("BasePart") then
				skinned[item] = item.LocalTransparencyModifier
				item.LocalTransparencyModifier = 1
			end
		end
	else
	bar.PrimaryPart = part(bar, "Shaft", Vector3.new(8.62, 0.26, 0.26), "A4ADAA", rest, true)
	for _, side in { -1, 1 } do
		part(
			visuals,
			"Impact pad",
			Vector3.new(2.44, 0.057, 4.84),
			"383D40",
			floor * CFrame.new(side * 3.22, 0.2715, 0)
		)
		part(bar, "Sleeve", Vector3.new(1.68, 0.37, 0.37), "C7CFCB", rest * CFrame.new(side * 3.44, 0, 0), true)
		for _, spec in { { 2.88, 2.15, 0.292 }, { 3.23, 2.15, 0.292 }, { 3.57, 1.82, 0.258 } } do
			part(
				bar,
				"Iron plate",
				Vector3.new(spec[3], spec[2], spec[2]),
				"383D40",
				rest * CFrame.new(side * spec[1], 0, 0),
				true
			)
		end
	end
	end
	bar.Parent = visuals
	local plates = {}
	local stand = station:FindFirstChild("UpgradeStand")
	if stand then
		for _, plate in stand:GetChildren() do
			if plate:IsA("BasePart") and plate.Name:match("^Tier%d+Plate") then
				local copy = plate:Clone()
				copy.LocalTransparencyModifier = 0
				copy.CanCollide = false
				copy.CanTouch = false
				copy.CanQuery = false
				copy.Parent = bar
				plates[plate] = { copy = copy, hidden = plate.LocalTransparencyModifier }
				plate.LocalTransparencyModifier = 1
			end
		end
	end
	idle.LocalTransparencyModifier = 1
	visuals.Parent = station
	return {
		deck = deck,
		idle = idle,
		visuals = visuals,
		bar = bar,
		rest = rest,
		plates = plates,
		skinned = skinned,
		skin = skin,
		left = left,
		right = right,
	}
end

-- Follow hand travel relative to the lifter, since the lowest grip depends
-- on avatar proportions. The initial reach only establishes the low point.
-- These local-only cues use the effects bus without camera attenuation.
local function soundBar(view, center)
	local root = view.left.Parent:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local y = center.Y - root.Position.Y
	if not view.raised then
		view.low = math.min(view.low or y, y)
		if y - view.low >= 0.16 then
			view.raised = true
			view.peak = y
			view.stopLift = Sound.PlayLayers({ { cue = "TrainingLift" } })
		end
	else
		view.peak = math.max(view.peak, y)
		if y - view.low <= 0.12 then
			if view.peak - view.low >= 0.45 then
				view.stopContact = Sound.PlayLayers({ { cue = "TrainingSetDown" } })
			end
			view.raised = false
			view.low = y
		end
	end
end

-- A player streaming in mid-lift can miss the server's original Play.
-- Use the replicated animation whenever available. Only the observer owns
-- the recovery track, and it never drives rewards or changes the character root.
local lift = Instance.new("Animation")
lift.AnimationId = "rbxassetid://84953819292231"
local interval = require(game.ReplicatedStorage.Shared.Progression).Station.Interval

local function clearRecovery(view)
	if view.recovery then
		view.recovery:Stop(0)
		view.recovery:Destroy()
		view.recovery = nil
	end
end

local function followLift(owner, view)
	local now = workspace:GetServerTimeNow()
	if now < (view.nextCheck or 0) then
		return
	end
	view.nextCheck = now + 0.25
	local start = owner:GetAttribute("LiftStartedAt")
	local human = owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
	local animator = human and human:FindFirstChildOfClass("Animator")
	if not start or not animator or now - start < 0.25 then
		return
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		if
			track ~= view.recovery
			and track.Animation
			and track.Animation.AnimationId == lift.AnimationId
			and track.IsPlaying
			and track.Speed > 0
			and track.WeightTarget > 0
		then
			clearRecovery(view)
			return
		end
	end
	if not view.recovery or view.animator ~= animator then
		clearRecovery(view)
		view.animator = animator
		local ok, track = pcall(animator.LoadAnimation, animator, lift)
		if not ok then
			view.nextCheck = now + 3
			return
		end
		view.recovery = track
		track.Priority = Enum.AnimationPriority.Action3
		track.Looped = true
	end
	local track = view.recovery
	local speed = 1 / (4 * interval)
	if not track.IsPlaying then
		track:Play(0.08, 1, speed)
		view.synced = false
	end
	if not view.synced and track.Length > 0 then
		track.TimePosition = ((now - start) * speed) % track.Length
		view.synced = true
	end
end

local function restore(view)
	if not view then
		return
	end
	clearRecovery(view)
	if view.stopLift then
		view.stopLift()
	end
	if view.stopContact then
		view.stopContact()
	end
	if view.idle.Parent then
		-- A pen skin can arrive or leave during the lift, so ask who hides the platform now.
		view.idle.LocalTransparencyModifier = if view.idle:GetAttribute("SkinHidden") then 1 else 0
	end
	for plate, entry in view.plates do
		if plate.Parent then
			plate.LocalTransparencyModifier = if plate:GetAttribute("SkinHidden") then 1 else entry.hidden
		end
	end
	for item, value in view.skinned do
		if item.Parent then
			item.LocalTransparencyModifier = value
		end
	end
	view.visuals:Destroy()
end

local function render()
	for owner, slot in lifting do
		local view = slot.view
		if
			view
			and (
				not view.deck:IsDescendantOf(workspace)
				or view.left.Parent ~= owner.Character
				or not view.idle:IsDescendantOf(workspace)
				or not view.left:IsDescendantOf(workspace)
				or not view.right:IsDescendantOf(workspace)
				-- The pen changed its look mid-lift, so pick up the bar that belongs to it now.
				or view.skin ~= view.deck.Parent:FindFirstChild("PenSkinBar")
			)
		then
			restore(view)
			slot.view = nil
			view = nil
		end
		if not view then
			local plot = Plots.Plot(owner:GetAttribute("PlotNumber"))
			local deck = plot and Plots.TrainingDeck(plot)
			local character = owner.Character
			local left = character and character:FindFirstChild("LeftHand")
			local right = character and character:FindFirstChild("RightHand")
			if deck and left and right then
				view = display(deck, left, right)
				slot.view = view
			end
		end
		if view then
			if owner ~= Players.LocalPlayer then
				followLift(owner, view)
			end
			local center = (view.left.Position + view.right.Position) / 2
			view.bar:PivotTo(CFrame.new(center) * view.rest.Rotation)
			if owner == Players.LocalPlayer then
				soundBar(view, center)
			end
			for original, entry in view.plates do
				entry.copy.Transparency = original.Transparency
				entry.copy.Color = original.Color
			end
		end
	end
end

function Weights.Start()
	local function stop(owner)
		local slot = lifting[owner]
		if slot then
			restore(slot.view)
			lifting[owner] = nil
		end
		if driver and not next(lifting) then
			driver:Disconnect()
			driver = nil
		end
	end
	local function watch(owner)
		local function update()
			if owner:GetAttribute("BatTraining") then
				lifting[owner] = lifting[owner] or {}
				driver = driver or RunService.PreRender:Connect(render)
			else
				stop(owner)
			end
		end
		owner:GetAttributeChangedSignal("BatTraining"):Connect(update)
		update()
	end
	Players.PlayerRemoving:Connect(stop)
	Players.PlayerAdded:Connect(watch)
	for _, owner in Players:GetPlayers() do
		watch(owner)
	end
end

return Weights
