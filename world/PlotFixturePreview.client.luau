--!strict
-- Plot interactions and the live lift upgrade board on every plot.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local B = require(Shared:WaitForChild("Pets"):WaitForChild("Echowing"))
local Progression = require(Shared:WaitForChild("Progression"))
local controllers = script.Parent:WaitForChild("Client"):WaitForChild("controllers")
local Roles = require(controllers:WaitForChild("PetRoleController"))
local tag = "WorldReviewPlotFixture"
local range = 9
-- Station plaque camera cutoff in studs (03 world UI table: 38 for the plaque).
-- The PlayerGui copy keeps the authored face, density and cutoff; MaxDistance is
-- restated here so an older template cannot leave the clone uncapped.
local PLAQUE_CUTOFF = 38
local AFFORDABLE = Color3.fromRGB(46, 123, 83)
local PLATE_BANDS = {
	{ 10, Color3.fromHex("B87333") }, -- bronze
	{ 20, Color3.fromHex("C9D3DE") }, -- silver
	{ 30, Color3.fromHex("F5C451") }, -- gold
}
local active: { [Instance]: () -> () } = {}

-- The board quotes the server's next lift step: current → next level, cash price and the Robux
-- shortcut (Shared.Progression). Every plot shows its owner's tier; only the owner can buy.
local function prepareLift(fixture: Instance, plot: Instance)
	local case = fixture:FindFirstChild("Case") :: BasePart
	local template = case:FindFirstChild("LiftUpgrade") :: SurfaceGui
	-- The authored face is visible in Edit. PlayerGui receives its interactive copy in Play.
	local surface = template:Clone()
	surface.Name = plot.Name .. "LiftUpgrade"
	surface.Adornee = case
	surface.ResetOnSpawn = false
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.MaxDistance = PLAQUE_CUTOFF
	local panel = surface:FindFirstChild("Panel") :: Frame
	local tierLabel = panel:FindFirstChild("Level") :: TextLabel
	local cash = panel:FindFirstChild("Cash") :: TextButton
	local robux = panel:FindFirstChild("Robux") :: TextLabel?
	local shortColor = cash.BackgroundColor3
	cash.Selectable = false
	-- The Robux quote is a button too: one lift level through the band's developer product.
	local robuxButton: TextButton? = nil
	if robux then
		local overlay = Instance.new("TextButton")
		overlay.Name = "RobuxPress"
		overlay.Text = ""
		overlay.BackgroundTransparency = 1
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.ZIndex = robux.ZIndex + 1
		overlay.Selectable = false
		overlay.Parent = robux
		robuxButton = overlay
	end

	local plates: { [BasePart]: number } = {}
	local plateColors: { [BasePart]: Color3 } = {}
	for _, part in fixture:GetChildren() do
		local tier = tonumber(string.match(part.Name, "^Tier(%d+)Plate"))
		if tier and part:IsA("BasePart") then
			plates[part] = tier
			plateColors[part] = part.Color
		end
	end

	local anchor = Instance.new("Attachment")
	anchor.Position = Vector3.new(0, -case.Size.Y / 2, -case.Size.Z / 2)
	anchor.Parent = case
	local prompt = Instance.new("ProximityPrompt")
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = range
	prompt.UIOffset = Vector2.new(0, 43)
	prompt.ObjectText = "Lift"
	prompt.Parent = anchor

	local function currentTier(): (number, boolean)
		local owner = plot:GetAttribute("OwnerUserId")
		local mine = owner == player.UserId
		if mine then
			local view = Roles.Snapshot()
			return (view.stationTier :: number?) or player:GetAttribute("StationTier") or 1, true
		end
		return if owner then plot:GetAttribute("StationTier") or 1 else 1, false
	end

	local function render()
		local tier, mine = currentTier()
		local maxed = tier >= Progression.Station.MaxTier
		local price = Progression.StationPrice(tier)
		local wallet = (Roles.Snapshot().cash :: number?) or 0
		tierLabel.Text = if maxed then string.format("Level %d · Top", tier) else string.format("Level %d → %d", tier, tier + 1)
		cash.Text = if maxed then "Max" else "$" .. Progression.Short(price)
		cash.BackgroundColor3 = if mine and not maxed and wallet >= price then AFFORDABLE else shortColor
		if robux then
			robux.Text = "R$ " .. Progression.StationRobux(tier)
			robux.Visible = not maxed
		end
		cash.Interactable = mine and not maxed
		if robuxButton then
			robuxButton.Interactable = mine and not maxed
		end
		surface.Active = mine
		prompt.Enabled = mine and not maxed
		prompt.ObjectText = string.format("Lift level %d", tier)
		prompt.ActionText = "Upgrade · $" .. Progression.Short(price)
		-- proposal: plates take a metal band as the lift climbs (Fresh 32:36 shows gold plates at tier 30).
		local band = nil
		for _, step in PLATE_BANDS do
			if tier >= step[1] then
				band = step[2]
			end
		end
		for plate, firstTier in plates do
			plate.Transparency = if tier >= firstTier then 0 else 1
			plate.Color = band or plateColors[plate]
		end
	end

	local buying = false
	local function activate()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local tier, mine = currentTier()
		if
			buying
			or not mine
			or not root
			or not root:IsA("BasePart")
			or (root.Position - anchor.WorldPosition).Magnitude > Progression.Station.Reach
		then
			return
		end
		buying = true
		task.spawn(function()
			Roles.Request("BuyStation", nil, nil, nil, { rank = tier })
			buying = false
			render()
		end)
	end

	local connections = {
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(render),
		plot:GetAttributeChangedSignal("StationTier"):Connect(render),
		player:GetAttributeChangedSignal("BatCash"):Connect(render),
		Roles.Changed:Connect(render),
		prompt.Triggered:Connect(activate),
		cash.Activated:Connect(activate),
	}
	if robuxButton then
		table.insert(
			connections,
			robuxButton.Activated:Connect(function()
				local _, mine = currentTier()
				if mine then
					task.spawn(Roles.Buy, { kind = "lift" })
				end
			end)
		)
	end
	render()
	template.Enabled = false
	surface.Parent = playerGui
	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		surface:Destroy()
		anchor:Destroy()
		template.Enabled = true
		for plate in plates do
			plate.Transparency = 1
			plate.Color = plateColors[plate]
		end
	end
end

local function prepare(fixture: Instance)
	if fixture.Name ~= "UpgradeStand" or active[fixture] or not fixture:IsDescendantOf(workspace) then
		return
	end
	local parent = fixture.Parent
	local plot = parent and parent.Parent
	if plot then
		active[fixture] = prepareLift(fixture, plot)
	end
end

CollectionService:GetInstanceAddedSignal(tag):Connect(prepare)
CollectionService:GetInstanceRemovedSignal(tag):Connect(function(fixture)
	local cleanup = active[fixture]
	if cleanup then
		active[fixture] = nil
		cleanup()
	end
end)
for _, fixture in CollectionService:GetTagged(tag) do
	prepare(fixture)
end

local prompts: { ProximityPrompt } = {}
local ownerConnection: RBXScriptConnection? = nil
local activePlot: Instance? = nil
local trainingPrompt: ProximityPrompt? = nil

local function updatePrompts()
	local plot = activePlot
	local profile = Roles.Snapshot()
	local enabled = plot ~= nil
		and plot:GetAttribute("OwnerUserId") == player.UserId
		and profile.ready
		and profile.owned
	for _, prompt in prompts do
		prompt.Enabled = enabled
	end
	if trainingPrompt then
		trainingPrompt.ActionText = if player:GetAttribute("BatTraining") then "Stop training" else "Train"
	end
end

local function setupPrompt(target: Instance?, name: string, objectText: string, actionText: string, action: () -> ())
	if not target or not target:IsA("BasePart") then
		return nil
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = B.PenReach
	prompt.ObjectText = objectText
	prompt.ActionText = actionText
	prompt.Enabled = false
	prompt.Triggered:Connect(function()
		if prompt.Enabled then
			action()
		end
	end)
	prompt.Parent = target
	table.insert(prompts, prompt)
	return prompt
end

local function openPen()
	Roles.Request("OpenPen")
end

local queued = false
local function refresh()
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		if ownerConnection then
			ownerConnection:Disconnect()
			ownerConnection = nil
		end
		for _, prompt in prompts do
			prompt:Destroy()
		end
		table.clear(prompts)
		trainingPrompt = nil
		local plot = B.Plot(player:GetAttribute("PlotNumber"))
		activePlot = plot
		if not plot then
			return
		end
		ownerConnection = plot:GetAttributeChangedSignal("OwnerUserId"):Connect(updatePrompts)
		setupPrompt(B.Gate(plot), "EchowingManagePen", "Pet Pen", "Manage Pets", openPen)
		setupPrompt(B.Dispatch(plot), "EchowingPenDispatch", "Pet Pen", "Manage Pets", openPen)
		trainingPrompt = setupPrompt(B.TrainingDeck(plot), "EchowingDeadlift", "Deadlift", "Train", function()
			Roles.Request(if player:GetAttribute("BatTraining") then "StopTraining" else "StartTraining")
		end)
		updatePrompts()
	end)
end

local function worldChanged(instance: Instance)
	if
		instance.Name == "GatePier1"
		or instance.Name == "Key"
		or instance.Name == "TrainingDeckHull"
		or instance.Name:match("^Plot%d%d$")
	then
		refresh()
	end
end

workspace.DescendantAdded:Connect(worldChanged)
workspace.DescendantRemoving:Connect(worldChanged)
player:GetAttributeChangedSignal("PlotNumber"):Connect(refresh)
player:GetAttributeChangedSignal("BatTraining"):Connect(updatePrompts)
Roles.Changed:Connect(updatePrompts)
refresh()
