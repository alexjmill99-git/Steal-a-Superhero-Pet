--!strict

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local PLOT_COUNT = 6
local SWATCH_COUNT = 15
local REACH = 16
local SAVE_DELAY = 5
local BaseColorManager = {}

type Choice = { index: number, time: number, server: string }
type Resident = { number: number?, choice: Choice?, edited: boolean, spawnConnection: RBXScriptConnection? }
type Plot = {
	model: Model,
	arrival: BasePart,
	spawn: SpawnLocation,
	palette: Folder,
	swatches: { BasePart },
	accents: { [BasePart]: Color3 },
	labels: { [TextLabel]: string },
	detectors: { ClickDetector },
}

local plots: { [number]: Plot } = {}
local owners: { [number]: Player } = {}
local residents: { [Player]: Resident } = {}
local store: GlobalDataStore? = nil
local studioChoices: { [number]: Choice } = {}
local pending: { [number]: Choice } = {}
local writing: { [number]: boolean } = {}
local closing = false

local function useDefaultSpawn(player: Player)
	local fallback = workspace:FindFirstChild("DevelopmentSpawn")
	player.RespawnLocation = if fallback and fallback:IsA("SpawnLocation") then fallback else nil
end

local function validChoice(value: any): boolean
	return typeof(value) == "table" and type(value.index) == "number"
		and value.index % 1 == 0 and value.index >= 1 and value.index <= SWATCH_COUNT
		and type(value.time) == "number" and type(value.server) == "string"
end

local function isNewer(a: Choice, b: Choice): boolean
	return a.time > b.time or (a.time == b.time and a.server > b.server)
end

local function save(userId: number)
	local choice = pending[userId]
	local dataStore = store
	if not choice or writing[userId] or not dataStore then
		return
	end
	writing[userId] = true
	local ok, message = pcall(function()
		dataStore:UpdateAsync(tostring(userId), function(previous)
			if validChoice(previous) and not isNewer(choice, previous) then
				return nil
			end
			return choice
		end)
	end)
	writing[userId] = nil
	if ok and pending[userId] == choice then
		pending[userId] = nil
	elseif not ok then
		warn("Failed to save plot color for", userId, message)
	end
	if pending[userId] and not closing then
		task.delay(if ok then SAVE_DELAY else 12, save, userId)
	end
end

local function applyTint(plot: Plot, choice: Choice?)
	local swatch = if choice then plot.swatches[choice.index] else nil
	for part, original in plot.accents do
		part.Color = if swatch then swatch.Color else original
	end
end

function BaseColorManager.SelectColor(player: Player, swatch: Instance): boolean
	local resident = residents[player]
	local number = if resident then resident.number else nil
	if not number or not resident or owners[number] ~= player or player.Parent ~= Players then
		return false
	end
	local plot = plots[number]
	if not plot or not plot.model:IsDescendantOf(workspace) or plot.palette.Parent ~= plot.model
		or not swatch:IsA("BasePart") or not swatch.CanQuery or swatch.Parent ~= plot.palette then
		return false
	end
	local index = table.find(plot.swatches, swatch)
	local root = if player.Character then player.Character:FindFirstChild("HumanoidRootPart") else nil
	if not index or not root or not root:IsA("BasePart") or (root.Position - swatch.Position).Magnitude > REACH then
		return false
	end
	if resident.choice and resident.choice.index == index then
		return true
	end
	local stamp = math.floor(workspace:GetServerTimeNow() * 1000)
	if resident.choice then
		stamp = math.max(stamp, resident.choice.time + 1)
	end
	local choice = { index = index, time = stamp, server = game.JobId }
	resident.choice = choice
	resident.edited = true
	applyTint(plot, choice)
	local userId = player.UserId
	if store then
		local first = pending[userId] == nil
		pending[userId] = choice
		if first then
			task.delay(SAVE_DELAY, save, userId)
		end
	else
		studioChoices[userId] = choice
	end
	return true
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
	local resident = if player then residents[player] else nil
	plot.model:SetAttribute("OwnerUserId", if player then player.UserId else nil)
	plot.spawn.Enabled = player ~= nil
	for label, original in plot.labels do
		label.Text = if player then player.DisplayName else original
	end
	applyTint(plot, if resident then resident.choice else nil)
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
	local palette = model:FindFirstChild("BasePalette")
	local accentFolder = model:FindFirstChild("AccentParts")
	if not arrival or not arrival:IsA("BasePart") or not palette or not palette:IsA("Folder")
		or not accentFolder or not accentFolder:IsA("Folder") then
		return nil
	end
	local swatches: { BasePart } = {}
	for index = 1, SWATCH_COUNT do
		local swatch = palette:FindFirstChild(string.format("Swatch%02d", index))
		if not swatch or not swatch:IsA("BasePart") or not swatch.CanQuery then
			return nil
		end
		swatches[index] = swatch
	end
	local accents: { [BasePart]: Color3 } = {}
	for _, part in accentFolder:GetChildren() do
		if part:IsA("BasePart") then
			accents[part] = part.Color
		end
	end
	if not next(accents) then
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
	local detectors: { ClickDetector } = {}
	for _, swatch in swatches do
		local existing = swatch:FindFirstChild("SelectBaseColor")
		local detector = if existing and existing:IsA("ClickDetector") then existing else Instance.new("ClickDetector")
		detector.Name = "SelectBaseColor"
		detector.MaxActivationDistance = REACH
		detector.MouseClick:Connect(function(player)
			BaseColorManager.SelectColor(player, swatch)
		end)
		detector.Parent = swatch
		table.insert(detectors, detector)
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
	return { model = model, arrival = arrival, spawn = spawnPoint, palette = palette, swatches = swatches,
		accents = accents, labels = labels, detectors = detectors }
end

local function refreshPlots()
	local world = workspace:FindFirstChild("WorldReview")
	local hub = if world then world:FindFirstChild("Hub") else nil
	local folder = if hub then hub:FindFirstChild("Plots") else nil
	for number = 1, PLOT_COUNT do
		local candidate = if folder then folder:FindFirstChild(string.format("Plot%02d", number)) else nil
		local old = plots[number]
		if old and old.model ~= candidate then
			for _, detector in old.detectors do
				detector:Destroy()
			end
			old.model:SetAttribute("OwnerUserId", nil)
			for label, original in old.labels do
				label.Text = original
			end
			applyTint(old, nil)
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

local function readPreference(player: Player, resident: Resident, dataStore: GlobalDataStore)
	for attempt = 1, 3 do
		local ok, choice = pcall(function()
			local options = Instance.new("DataStoreGetOptions")
			options.UseCache = false
			return dataStore:GetAsync(tostring(player.UserId), options)
		end)
		if residents[player] ~= resident or resident.edited then
			return
		end
		if ok then
			if validChoice(choice) then
				resident.choice = choice
				local plot = if resident.number then plots[resident.number] else nil
				if plot then
					applyTint(plot, choice)
				end
			end
			return
		end
		if attempt < 3 then
			task.wait(2 ^ attempt)
		else
			warn("Failed to read plot color for", player.UserId, choice)
		end
	end
end

local function joined(player: Player)
	if residents[player] or player.Parent ~= Players then
		return
	end
	local cached = pending[player.UserId] or studioChoices[player.UserId]
	local resident: Resident = { choice = cached, edited = false }
	residents[player] = resident
	useDefaultSpawn(player)
	resident.spawnConnection = player.CharacterAdded:Connect(function(character)
		placeCharacter(player, character)
	end)
	assignWaiting()
	local dataStore = store
	if not cached and dataStore then
		task.spawn(readPreference, player, resident, dataStore)
	end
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
	task.spawn(save, player.UserId)
end

function BaseColorManager.Init()
	if not RunService:IsStudio() then
		store = DataStoreService:GetDataStore("BaseSwatch_v1")
	end
end

function BaseColorManager.Start()
	local queued = false
	local function worldChanged(item: Instance)
		local name = item.Name
		if queued or not (name == "WorldReview" or name == "Hub" or name == "Plots" or name == "BasePalette"
			or name == "AccentParts" or name == "PlayerArrival" or name == "Swatch15" or name == "PlotBand"
			or name:match("^Plot0[1-6]$")) then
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
	game:BindToClose(function()
		closing = true
		local deadline = os.clock() + 25
		while next(pending) and os.clock() < deadline do
			for userId in pending do
				task.spawn(save, userId)
			end
			task.wait(1)
		end
	end)
end

return BaseColorManager
