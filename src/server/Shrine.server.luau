--!strict
-- Fresh 07:12: the shrine is reachable in the hub before the fifth clear.
local CollectionService = game:GetService("CollectionService")
local world = workspace:WaitForChild("WorldReview")
local hub = world:WaitForChild("Hub")
local field = world:WaitForChild("Regions"):WaitForChild("SealSpire"):WaitForChild("Field")
local shrines = field:WaitForChild("Shrines")

local function mount(shrine: Instance)
	local dais = shrine:FindFirstChild("Dais")
	if not dais or not dais:IsA("BasePart") then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "ShrineApproach"
	attachment.Position = Vector3.new(0, 3.3, -dais.Size.Z / 2)
	attachment.Parent = dais
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShrinePrompt"
	prompt.ActionText = "Inspect"
	prompt.ObjectText = "Pet Shrine"
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.MaxActivationDistance = 12 -- proposal: reachable from the front step.
	CollectionService:AddTag(prompt, "PetShrinePrompt")
	prompt.Parent = attachment
end

local original = shrines:WaitForChild("Shrine2") :: Model
local home = original:Clone()
home.Name = "PetShrine"
local dais = home:WaitForChild("Dais") :: BasePart
-- Center the shrine below the rear leaderboards, facing the spawn aisle.
local floor = hub:WaitForChild("CampusFloor") :: BasePart
local center = Vector3.new(0, floor.Position.Y + floor.Size.Y / 2 + dais.Size.Y / 2, -5)
-- Turn the shrine's front step toward the central lane.
local placement = CFrame.lookAt(center, center + Vector3.new(0, 0, 1))
home:PivotTo(placement * dais.CFrame:ToObjectSpace(home:GetPivot()))
home.Parent = hub
mount(home)
for _, shrine in shrines:GetChildren() do
	mount(shrine)
end
