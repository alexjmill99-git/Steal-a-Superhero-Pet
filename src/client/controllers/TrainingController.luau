local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Plots = require(game:GetService("ReplicatedStorage").Shared.Pets.Echowing)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Sound = require(script.Parent.Parent.feedback.Sound)
local AvatarFootsteps = require(script.Parent.AvatarFootsteps)
local Weights = require(script.Parent.TrainingWeights)
local player = Players.LocalPlayer
local Kit = require(script.Parent.Parent.ui.HudKit)
local Training = {}
local prompts = game:GetService("ProximityPromptService")

local function framePen(deck)
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local plot = Plots.Plot(player:GetAttribute("PlotNumber"))
	local gate = plot and Plots.Gate(plot)
	local direction = gate and (gate.Position - deck.Position) or -deck.CFrame.LookVector
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	-- One optional reframe. The normal Roblox camera retains orbit, zoom and menu ownership.
	local focus = root.Position + Vector3.yAxis
	camera.CFrame = CFrame.lookAt(focus - flat.Unit * 17 + Vector3.yAxis * 6, focus)
	camera.Focus = CFrame.new(focus)
end

local Hud = require(script.Parent.Parent.ui.TrainingHud)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local function startTrainingAudio()
	local function origin()
		local plot = Plots.Plot(player:GetAttribute("PlotNumber"))
		local deck = plot and Plots.TrainingDeck(plot)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		return if deck then deck.Position elseif root then root.Position else nil
	end
	local tier = player:GetAttribute("StationTier")
	player:GetAttributeChangedSignal("StationTier"):Connect(function()
		local nextTier = player:GetAttribute("StationTier")
		if tier and nextTier and nextTier > tier then
			Sound.Play("TrainingTierUp", { origin = origin() })
		end
		tier = nextTier
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Contract.Folder):WaitForChild(Contract.Remote)
		local lastSeq = -1
		remote.OnClientEvent:Connect(function(receipt)
			if type(receipt) ~= "table" or type(receipt.seq) ~= "number" or receipt.seq <= lastSeq then
				return
			end
			lastSeq = receipt.seq
			if receipt.kind == "Death" and (receipt.lost or 0) > 0 then
				if Sound.Play("PackLoss") then
					Sound.Duck("Music", 0.35, 0.05, 1.55, 0.35)
				end
			end
		end)
	end)
end

function Training.Start(roles)
	Weights.Start()
	AvatarFootsteps.Start()
	startTrainingAudio()
	local deck, plot, focused, ownerChanged
	local candidates = {}
	local gui, renderer
	local function hide()
		if renderer then
			renderer:unmount()
		end
		if gui then
			gui:Destroy()
		end
		gui, renderer = nil, nil
	end

	local function render()
		if not renderer or not focused then
			return
		end
		local profile = roles.Snapshot()
		renderer:render(Hud.prompt(Kit.promptLabel(focused), profile.clears, function()
			if focused and focused.Enabled and focused.Parent == deck and not player:GetAttribute("BatTraining") then
				focused:InputHoldBegin()
				focused:InputHoldEnd()
			end
		end))
	end

	local function choose()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil
		end
		local profile = roles.Snapshot()
		if not profile.ready or not profile.owned then
			return nil
		end
		local training = player:GetAttribute("BatTraining")
		local best, score = nil, math.huge
		for _, candidate in candidates do
			local target = candidate.Parent
			if not target then
				continue
			end
			local distance = (root.Position - target.Position).Magnitude
			if distance > Plots.PenReach then
				continue
			end
			if training then
				if target == deck then
					return candidate
				end
				continue
			end
			if target == deck then
				local pos = deck.CFrame:PointToObjectSpace(root.Position)
				if math.abs(pos.X) <= deck.Size.X / 2 and math.abs(pos.Z) <= deck.Size.Z / 2 then
					return candidate
				end
			end
			-- A small dead band keeps a stationary player from alternating targets.
			local rank = distance - (if candidate == focused then 0.85 else 0)
			if rank < score then
				best, score = candidate, rank
			end
		end
		return best
	end

	local function update()
		local nextPrompt = choose()
		if nextPrompt == focused then
			return
		end
		if focused then
			focused.Enabled = false
		end
		hide()
		focused = nextPrompt
		if focused then
			focused.Enabled = true
		end
	end

	local function add(target, name, lifting)
		if not target or not target:IsA("BasePart") then
			return
		end
		local training = lifting and player:GetAttribute("BatTraining") == true
		local prompt = Instance.new("ProximityPrompt")
		prompt.Enabled = false
		prompt.Name = name
		prompt.ObjectText = if lifting then "Deadlift" else "Pet Pen"
		prompt.ActionText = if training then "Leave" elseif lifting then "Deadlift" else "Manage Pets"
		prompt.KeyboardKeyCode = if training then Enum.KeyCode.Q else Enum.KeyCode.E
		prompt.GamepadKeyCode = if training then Enum.KeyCode.ButtonY else Enum.KeyCode.ButtonX
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = Plots.PenReach
		if lifting then
			prompt.Style = Enum.ProximityPromptStyle.Custom
			if not training then
				prompt.PromptShown:Connect(function()
					if focused ~= prompt then
						return
					end
					hide()
					gui = Instance.new("BillboardGui")
					gui.Name = "TrainingControls"
					gui.Active = true
					gui.MaxDistance = 38
					gui.LightInfluence = 0
					gui.Adornee = target
					gui.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
					gui.Size = UDim2.fromOffset(212, 62)
					gui.Parent = player:WaitForChild("PlayerGui")
					renderer = ReactRoblox.createRoot(gui)
					render()
				end)
				prompt.PromptHidden:Connect(function()
					if focused == prompt then
						hide()
					end
				end)
			end
		end
		prompt.Triggered:Connect(function()
			if
				not prompts.Enabled
				or focused ~= prompt
				or choose() ~= prompt
				or (player:GetAttribute("BatTraining") == true) ~= training
			then
				return
			end
			roles.Request(if training then "StopTraining" elseif lifting then "StartTraining" else "OpenPen")
		end)
		prompt.Parent = target
		table.insert(candidates, prompt)
	end

	local function attach()
		hide()
		focused = nil
		if ownerChanged then
			ownerChanged:Disconnect()
		end
		for _, candidate in candidates do
			candidate:Destroy()
		end
		table.clear(candidates)
		plot = Plots.Plot(player:GetAttribute("PlotNumber"))
		deck = plot and Plots.TrainingDeck(plot)
		if not plot then
			return
		end
		add(deck, "EchowingDeadlift", true)
		add(Plots.Gate(plot), "EchowingManagePen", false)
		add(Plots.Dispatch(plot), "EchowingPenDispatch", false)
		ownerChanged = plot:GetAttributeChangedSignal("OwnerUserId"):Connect(update)
		update()
	end
	local pending = false
	local function streamed(instance)
		if
			not pending
			and (
				instance.Name == "TrainingDeckHull"
				or instance.Name == "GatePier1"
				or instance.Name == "Key"
				or instance.Name:match("^Plot%d%d$")
			)
		then
			pending = true
			task.defer(function()
				pending = false
				attach()
			end)
		end
	end
	workspace.DescendantAdded:Connect(streamed)
	workspace.DescendantRemoving:Connect(streamed)
	player:GetAttributeChangedSignal("PlotNumber"):Connect(attach)
	player:GetAttributeChangedSignal("BatTraining"):Connect(attach)
	player:GetAttributeChangedSignal("StationTier"):Connect(render)
	player:GetAttributeChangedSignal("PowerMultiplier"):Connect(render)
	roles.Changed:Connect(render)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(render)
	game:GetService("RunService").Heartbeat:Connect(update)
	Hud.penView = function()
		if deck then
			framePen(deck)
		end
	end
	Hud.leave = function()
		roles.Request("StopTraining")
	end
	local stopping = false
	UserInputService.JumpRequest:Connect(function()
		if
			prompts.Enabled
			and player:GetAttribute("BatTraining")
			and not stopping
			and not game:GetService("GuiService").SelectedObject
		then
			stopping = true
			roles.Request("StopTraining")
			stopping = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if
			not processed
			and prompts.Enabled
			and not game:GetService("GuiService").SelectedObject
			and deck
			and player:GetAttribute("BatTraining")
			and (input.KeyCode == Enum.KeyCode.V or input.KeyCode == Enum.KeyCode.DPadDown)
		then
			framePen(deck)
		end
	end)
	attach()
end

return Training
