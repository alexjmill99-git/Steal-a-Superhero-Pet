--!strict

local Players = game:GetService("Players")

local PLOT_COUNT = 6
-- Assigns home plots, spawns and name boards. Pens are dressed by PenSkins.
local BaseColorManager = {}

type Resident = { number: number?, spawnConnection: RBXScriptConnection? }
type Plot = {
	model: Model,
	arrival: BasePart,
	spawn: SpawnLocation,
	labels: { [TextLabel]: string },
}

local plots: { [number]: Plot } = {}
local owners: { [number]: Player } = {}
local residents: { [Player]: Resident } = {}

local function useDefaultSpawn(player: Player)
	local fallback = workspace:FindFirstChild("DevelopmentSpawn")
	player.RespawnLocation = if fallback and fallback:IsA("SpawnLocation") then fallback else nil
end

local function placeCharacter(player: Player, character: Model)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		local home = player:GetAttribute("HomeCFrame")
		if root and player.Character == character and residents[player] and typeof(home) == "CFrame" then
			character:PivotTo(home)
		end
	end)
end

local function displayOwner(number: number)
	local plot, player = plots[number], owners[number]
	if not plot then
		return
	end
	plot.model:SetAttribute("OwnerUserId", if player then player.UserId else nil)
	plot.spawn.Enabled = player ~= nil
	for label, original in plot.labels do
		label.Text = if player then player.DisplayName else original
	end
	if player then
		player.RespawnLocation = plot.spawn
		player:SetAttribute("HomeCFrame", plot.arrival.CFrame + Vector3.new(0, 4, 0))
		if player.Character then
			placeCharacter(player, player.Character)
		end
	end
end

local function assignWaiting()
	for _, player in Players:GetPlayers() do
		local resident = residents[player]
		if resident and not resident.number then
			for number = 1, PLOT_COUNT do
				if plots[number] and not owners[number] then
					owners[number] = player
					resident.number = number
					player:SetAttribute("PlotNumber", number)
					displayOwner(number)
					break
				end
			end
		end
	end
end

local function preparePlot(model: Model): Plot?
	local arrival = model:FindFirstChild("PlayerArrival")
	if not arrival or not arrival:IsA("BasePart") then
		return nil
	end
	local labels: { [TextLabel]: string } = {}
	for _, name in { "PenGatePlate", "BayNumber" } do
		local board = model:FindFirstChild(name, true)
		if board then
			for _, label in board:GetDescendants() do
				if label:IsA("TextLabel") then
					labels[label] = label.Text
				end
			end
		end
	end
	-- Roblox positions a newly built rig at RespawnLocation after CharacterAdded.
	local existingSpawn = model:FindFirstChild("OwnerSpawn")
	local spawnPoint = if existingSpawn and existingSpawn:IsA("SpawnLocation") then existingSpawn else Instance.new("SpawnLocation")
	spawnPoint.Name = "OwnerSpawn"
	spawnPoint.Enabled = false
	spawnPoint.Neutral = true
	spawnPoint.Duration = 0
	spawnPoint.AllowTeamChangeOnTouch = false
	spawnPoint.Anchored = true
	spawnPoint.CanCollide = false
	spawnPoint.CanQuery = false
	spawnPoint.CanTouch = false
	spawnPoint.Transparency = 1
	spawnPoint.Size = Vector3.new(0.2, 0.2, 0.2)
	spawnPoint.CFrame = arrival.CFrame
	spawnPoint.Parent = model
	return { model = model, arrival = arrival, spawn = spawnPoint, labels = labels }
end

local function refreshPlots()
	local world = workspace:FindFirstChild("WorldReview")
	local hub = if world then world:FindFirstChild("Hub") else nil
	local folder = if hub then hub:FindFirstChild("Plots") else nil
	for number = 1, PLOT_COUNT do
		local candidate = if folder then folder:FindFirstChild(string.format("Plot%02d", number)) else nil
		local old = plots[number]
		if old and old.model ~= candidate then
			old.model:SetAttribute("OwnerUserId", nil)
			for label, original in old.labels do
				label.Text = original
			end
			plots[number] = nil
			local owner = owners[number]
			if owner then
				useDefaultSpawn(owner)
				owner:SetAttribute("HomeCFrame", nil)
			end
			old.spawn:Destroy()
		end
		if not plots[number] and candidate and candidate:IsA("Model") then
			plots[number] = preparePlot(candidate)
			displayOwner(number)
		end
	end
	assignWaiting()
end

local function joined(player: Player)
	if residents[player] or player.Parent ~= Players then
		return
	end
	local resident: Resident = {}
	residents[player] = resident
	useDefaultSpawn(player)
	resident.spawnConnection = player.CharacterAdded:Connect(function(character)
		placeCharacter(player, character)
	end)
	assignWaiting()
end

local function leaving(player: Player)
	local resident = residents[player]
	if not resident then
		return
	end
	residents[player] = nil
	if resident.spawnConnection then
		resident.spawnConnection:Disconnect()
	end
	local number = resident.number
	if number then
		owners[number] = nil
		useDefaultSpawn(player)
		player:SetAttribute("PlotNumber", nil)
		player:SetAttribute("HomeCFrame", nil)
		displayOwner(number)
		assignWaiting()
	end
end

function BaseColorManager.Init() end

function BaseColorManager.Start()
	local queued = false
	local function worldChanged(item: Instance)
		local name = item.Name
		if queued or not (name == "WorldReview" or name == "Hub" or name == "Plots"
			or name == "PlayerArrival" or name:match("^Plot0[1-6]$")) then
			return
		end
		queued = true
		task.defer(function()
			queued = false
			refreshPlots()
		end)
	end
	workspace.DescendantAdded:Connect(worldChanged)
	workspace.DescendantRemoving:Connect(worldChanged)
	Players.PlayerAdded:Connect(joined)
	Players.PlayerRemoving:Connect(leaving)
	refreshPlots()
	for _, player in Players:GetPlayers() do
		joined(player)
	end
end

return BaseColorManager
