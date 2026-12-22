--!strict
-- Plot interactions and the live lift upgrade board on every plot.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local inputs = game:GetService("UserInputService")
local promptsService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrainingHud = require(script.Parent:WaitForChild("Client"):WaitForChild("ui"):WaitForChild("TrainingHud"))
local Progression = require(Shared:WaitForChild("Progression"))
local controllers = script.Parent:WaitForChild("Client"):WaitForChild("controllers")
local Roles = require(controllers:WaitForChild("PetRoleController"))
local tag = "WorldReviewPlotFixture"
local range = 9
-- WorldUI handles plot signs and controls using the viewer's body position.
local PLAQUE_CUTOFF = 38
local INK = Color3.fromHex("101529")
local AFFORDABLE = Color3.fromHex("32DB83")
local SHORT = Color3.fromHex("FF526D")
local GOLD = Color3.fromHex("FFCE43")
local cashSize = UDim2.fromScale(0.545, 0.305)
local cashPosition = UDim2.fromScale(0.05, 0.635)

-- Match the HUD's square studs and heavy lettering on the fixed 60 px/stud face.
local function lettering(label: TextLabel | TextButton, color: Color3)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 1
	local edge = Instance.new("UIStroke")
	edge.Color = INK
	edge.Thickness = 3
	edge.Parent = label
end

local function finishPrice(label: TextLabel | TextButton)
	lettering(label, Color3.new(1, 1, 1))
	label.AnchorPoint = Vector2.zero
	local rim = (label:FindFirstChild("Rim") :: UIStroke?) or Instance.new("UIStroke")
	rim.Name = "Rim"
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = INK
	rim.Thickness = 4
	rim.Parent = label
	local light = Instance.new("UIGradient")
	light.Rotation = 90
	light.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("CEC6EC"))
	light.Parent = label
end

local function stylePanel(panel: Frame, level: TextLabel, cash: TextButton, robux: TextLabel?)
	panel.Position = UDim2.fromScale(0.025, 0.035)
	panel.AnchorPoint = Vector2.zero
	panel.Size = UDim2.fromScale(0.95, 0.93)
	panel.BackgroundColor3 = Color3.fromHex("253966")
	local studs = Instance.new("ImageLabel")
	studs.Name = "Studs"
	studs.BackgroundTransparency = 1
	studs.Size = UDim2.fromScale(1, 1)
	studs.Image = "rbxassetid://16425024141"
	studs.ImageTransparency = 0.6
	studs.ScaleType = Enum.ScaleType.Tile
	studs.TileSize = UDim2.fromOffset(36, 36)
	studs.ZIndex = 0
	studs.Parent = panel
	local title = panel:FindFirstChild("Title") :: TextLabel
	lettering(title, Color3.new(1, 1, 1))
	title.Text = "Lift Upgrade"
	title.AnchorPoint = Vector2.zero
	title.Position = UDim2.fromScale(0.035, 0.035)
	title.Size = UDim2.fromScale(0.93, 0.28)
	lettering(level, Color3.fromHex("8FFFE1"))
	level.AnchorPoint = Vector2.zero
	level.Position = UDim2.fromScale(0.035, 0.325)
	level.Size = UDim2.fromScale(0.93, 0.24)
	finishPrice(cash)
	if robux then
		finishPrice(robux)
		robux.Position = UDim2.fromScale(0.625, 0.635)
		robux.Size = UDim2.fromScale(0.325, 0.305)
		robux.BackgroundColor3 = Color3.fromHex("B266FF")
	end
end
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
	surface.LightInfluence = 0
	stylePanel(panel, tierLabel, cash, robux)
	cash.Selectable = false
	-- The Robux quote is a button too: one lift level through the band's developer product.
	local robuxButton: TextButton? = nil
	if robux then
		local overlay = Instance.new("TextButton")
		overlay.Name = "RobuxPress"
		overlay.Text = ""
		overlay.BackgroundTransparency = 1
		-- Share the label's parent and rectangle. Its UIPadding is for the text only.
		overlay.AnchorPoint = robux.AnchorPoint
		overlay.Position = robux.Position
		overlay.Size = robux.Size
		overlay.ZIndex = robux.ZIndex + 1
		overlay.Selectable = false
		overlay.Parent = panel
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
	-- The cash control already lives on the sign. Keep its shortcut there too,
	-- independent of the lift's E / ButtonX prompt on the neighbouring mat.
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Enum.KeyCode.U
	prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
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

	local queuedTiers: {number} = {}
	local buying = false
	local shortcut = ""
	local nearby = false
	local padNearby = false
	local padOffer = ""
	local requestingOffer = false
	local quotedTier = 1
	local actions = {}
	local disposed = false
	local function render()
		if disposed then return end
		local tier, mine = currentTier()
		-- Display the next quoted tier while earlier presses await their receipts.
		quotedTier = math.max(tier, (queuedTiers[#queuedTiers] or (tier - 1)) + 1)
		local maxed = quotedTier >= Progression.Station.MaxTier
		local price = Progression.StationPrice(quotedTier)
		local wallet = (Roles.Snapshot().cash :: number?) or 0
		for _, rank in queuedTiers do
			if rank >= tier then
				wallet -= Progression.StationPrice(rank)
			end
		end
		tierLabel.Text = if maxed then "Level " .. quotedTier else string.format("Level %d → %d", quotedTier, quotedTier + 1)
		TrainingHud.Update(actions, if mine then {
			tier = tier, quote = quotedTier, affordable = wallet >= price,
			busy = buying or requestingOffer, requesting = requestingOffer,
			shortcut = shortcut, padOffer = padOffer,
		} else nil)
		cash.Position = cashPosition
		cash.Size = if maxed then UDim2.fromScale(0.90, 0.305) else cashSize
		cash.Text = if maxed then "MAX LEVEL" else shortcut .. "$" .. Progression.Short(price)
		cash.BackgroundColor3 = if maxed then GOLD elseif mine and wallet >= price then AFFORDABLE else SHORT
		if robux then
			robux.Text = padOffer .. "R$ " .. Progression.StationRobux(quotedTier)
			robux.Visible = not maxed
		end
		cash.Interactable = mine and not maxed
		if robuxButton then
			robuxButton.Visible = not maxed
			robuxButton.Interactable = mine and not maxed and not buying and not requestingOffer
		end
		surface.Active = mine
		prompt.Enabled = mine and not maxed
		prompt.ObjectText = string.format("Lift level %d", quotedTier)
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

	local function activate()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local _, mine = currentTier()
		if
			not promptsService.Enabled or requestingOffer or not mine or quotedTier >= Progression.Station.MaxTier
			or not root
			or not root:IsA("BasePart")
			or (root.Position - anchor.WorldPosition).Magnitude > Progression.Station.Reach
		then
			return
		end
		table.insert(queuedTiers, quotedTier)
		if buying then
			render()
			return
		end
		buying = true
		render()
		task.spawn(function()
			while #queuedTiers > 0 do
				local ok = Roles.Request("BuyStation", nil, nil, nil, { rank = queuedTiers[1] })
				table.remove(queuedTiers, 1)
				if not ok then
					table.clear(queuedTiers)
				end
				render()
			end
			buying = false
			render()
		end)
	end

	actions.cash = activate
	local function refreshShortcut()
		local input = inputs.PreferredInput
		padNearby = nearby and input == Enum.PreferredInput.Gamepad
		shortcut, padOffer = "", ""
		if padNearby then
			local accept = inputs:GetStringForKeyCode(Enum.KeyCode.ButtonA)
			shortcut = "↑  "
			padOffer = if accept == "ButtonCross" or accept == "Cross" then "L3  " else "LS  "
		elseif nearby and input == Enum.PreferredInput.KeyboardAndMouse then
			local key = inputs:GetStringForKeyCode(prompt.KeyboardKeyCode)
			shortcut = (if key ~= "" then key else prompt.KeyboardKeyCode.Name) .. "  "
		end
		render()
	end

	local connections = {
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(render),
		plot:GetAttributeChangedSignal("StationTier"):Connect(render),
		player:GetAttributeChangedSignal("BatCash"):Connect(render),
		Roles.Changed:Connect(render),
		prompt.PromptShown:Connect(function()
			nearby = true
			refreshShortcut()
		end),
		prompt.PromptHidden:Connect(function()
			nearby = false
			refreshShortcut()
		end),
		inputs:GetPropertyChangedSignal("PreferredInput"):Connect(refreshShortcut),
		prompt.Triggered:Connect(activate),
		cash.Activated:Connect(activate),
	}
	if robuxButton then
		local function offer()
			local tier, mine = currentTier()
			if not promptsService.Enabled or not mine or buying or requestingOffer or tier >= Progression.Station.MaxTier then
				return
			end
			requestingOffer = true
			render()
			local ok, message = Roles.Buy({ kind = "lift" })
			requestingOffer = false
			if surface.Parent then
				render()
				if not ok and (message == "Store is loading" or message == "No reply from the store. Try again.") then
					require(controllers.Parent.feedback.Toasts).Push("warning", message)
				end
			end
		end
		actions.offer = offer
		table.insert(connections, robuxButton.Activated:Connect(offer))
		table.insert(connections, inputs.InputBegan:Connect(function(input, processed)
			if padNearby and not processed and input.KeyCode == Enum.KeyCode.ButtonL3
				and promptsService.Enabled and prompt.Enabled then
				offer()
			end
		end))
	end
	render()
	template.Enabled = false
	surface.Parent = playerGui
	return function()
		disposed = true
		TrainingHud.Update(actions, nil)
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
