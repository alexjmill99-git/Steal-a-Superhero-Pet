--!strict
-- The W1 walkthrough has two local art poses at the same floor mark.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local function frameArrival()
	local player = Players.LocalPlayer
	local character = player.Character or player.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- Establish the opening player-to-world scale, then give zoom back to Roblox.
	local minimumZoom = player.CameraMinZoomDistance
	player.CameraMinZoomDistance = math.max(minimumZoom, 26)
	camera.CFrame = CFrame.lookAt(root.Position - root.CFrame.LookVector * 24 + Vector3.yAxis * 11,
		root.Position + Vector3.yAxis * 2)
	for _ = 1, 3 do
		RunService.RenderStepped:Wait()
	end
	player.CameraMinZoomDistance = minimumZoom
end

local function prompt(part: BasePart, action: string, subject: string, distance: number): ProximityPrompt
	local control = Instance.new("ProximityPrompt")
	control.ActionText = action
	control.ObjectText = subject
	control.MaxActivationDistance = distance
	control.RequiresLineOfSight = false
	control.HoldDuration = 0.2
	control.Parent = part
	return control
end

local function showReward(model: Instance, visible: boolean)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if visible then 0 else 1
		elseif item:IsA("SurfaceGui") or item:IsA("Light") then
			item.Enabled = visible
		end
	end
end

local active: { [Instance]: { ProximityPrompt } } = {}

local function forget(court: Instance)
	local controls = active[court]
	active[court] = nil
	if controls then
		for _, control in controls do
			control:Destroy()
		end
	end
end

local function prepare(court: Instance)
	if active[court] or court:GetAttribute("BatLiveEncounter") or not court:IsDescendantOf(workspace) then
		return
	end
	local controls: { ProximityPrompt } = {}
	active[court] = controls
	local case = court:WaitForChild("PostKOChestPreview", 5)
	local portal = court:WaitForChild("ReturnBeacon", 5)
	local guardian = court:WaitForChild("EncounterPreview", 5)
	if active[court] ~= controls or court:GetAttribute("BatLiveEncounter") then
		return
	end
	if not (case and portal and guardian) then
		forget(court)
		return
	end
	local figure = guardian:FindFirstChildOfClass("Model")
	local coffer = case:FindFirstChild("Coffer")
	local pool = portal:FindFirstChild("TransitPool")
	if not (figure and coffer and coffer:IsA("BasePart") and pool and pool:IsA("BasePart")) then
		forget(court)
		return
	end
	local view = prompt(coffer, "View cleared court", figure.Name, 13)
	local travel = prompt(pool, "Return to plaza", "Home beacon", 7)
	table.insert(controls, view)
	table.insert(controls, travel)
	local cleared = false
	local function setPose(showCase: boolean)
		cleared = showCase
		for _, item in figure:GetDescendants() do
			if item:IsA("MeshPart") then
				item.Transparency = if showCase then 1 else 0
			elseif item:IsA("BillboardGui") then
				item.Enabled = not showCase
			end
		end
		showReward(case, showCase)
		showReward(portal, showCase)
		travel.Enabled = showCase
		view.ActionText = if showCase then "View guardian" else "View cleared court"
	end
	setPose(false)
	view.Triggered:Connect(function()
		setPose(not cleared)
	end)
	travel.Triggered:Connect(function()
		local player = Players.LocalPlayer
		local character = player.Character
		if not character then
			return
		end
		local home = player:GetAttribute("HomeCFrame")
		if typeof(home) == "CFrame" then
			character:PivotTo(home)
			return
		end
		local spawnPoint = workspace:FindFirstChild("DevelopmentSpawn")
		if spawnPoint and spawnPoint:IsA("SpawnLocation") then
			character:PivotTo(spawnPoint.CFrame + Vector3.new(0, 4, 0))
		end
	end)
end

CollectionService:GetInstanceAddedSignal("WorldReviewCourt"):Connect(prepare)
CollectionService:GetInstanceRemovedSignal("WorldReviewCourt"):Connect(forget)
for _, court in CollectionService:GetTagged("WorldReviewCourt") do
	task.spawn(prepare, court)
end
if workspace:WaitForChild("WorldReview", 5) then
	task.spawn(frameArrival)
end
