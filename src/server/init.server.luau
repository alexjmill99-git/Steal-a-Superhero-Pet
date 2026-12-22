--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bootstrap = require(shared:WaitForChild("Bootstrap"))
local managers = script:WaitForChild("managers")

-- Resolve plot arrivals and shop anchors only after the hub has been laid out.
local world = workspace:FindFirstChild("WorldReview")
if world and world:FindFirstChild("Hub") then
	world.Hub:WaitForChild("SkyCircuit", 15)
end

local orderedManagers = {
	require(managers:WaitForChild("BaseColorManager")),
	-- Before PetRoleManager so receipts can be emitted from the first commit.
	require(managers:WaitForChild("FeedbackReceipts")),
	require(managers:WaitForChild("PetRoleManager")),
	require(managers:WaitForChild("PetCombatManager")),
	require(managers:WaitForChild("TowerService")),
	-- Robux prompts, receipts and gifts; after PetRoleManager, whose grants it calls.
	require(managers:WaitForChild("CommerceManager")),
	-- Keep RuntimeManager last so readiness includes every manager's Start.
	require(managers:WaitForChild("RuntimeManager")),
}

bootstrap(orderedManagers, { Shared = shared })
