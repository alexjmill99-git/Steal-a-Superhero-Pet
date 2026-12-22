-- Display templates only. Never use the active enemy container or create combat state.
local server = game:GetService("ServerScriptService"):WaitForChild("Server")
local rigs = require(server:WaitForChild("enemies"):WaitForChild("EnemyRigs"))
local templates = Instance.new("Folder")
templates.Name = "YardDisplays"
templates.Parent = game:GetService("ReplicatedStorage")
for _, name in { "YardCustodian", "RelayMarshal", "SunwellRegent", "RimeAstronomer", "FurnaceWarden", "PurgeOverseer", "GildedConductor", "ButtressColossus", "MeridianSeer", "SpireSealkeeper", "Pusher", "Sweeper", "Charger" } do
	task.spawn(function()
		local model = rigs.Build(name)
		model.Name = name
		model.PrimaryPart = model.HumanoidRootPart
		for _, child in model:GetDescendants() do
			if child:IsA("BasePart") then
				child.CanCollide = false
				child.CanQuery = false
				child.CanTouch = false
				child.Anchored = true
			elseif child:IsA("Humanoid") then
				child.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				child.EvaluateStateMachine = false
			end
		end
		model.Parent = templates
	end)
end
