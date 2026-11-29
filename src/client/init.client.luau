--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bootstrap = require(shared:WaitForChild("Bootstrap"))
local controllers = script:WaitForChild("controllers")

local orderedControllers = {
	require(controllers:WaitForChild("PetRoleController")),
	require(controllers:WaitForChild("PetController")),
	require(controllers:WaitForChild("BatCombatController")),
	require(controllers:WaitForChild("EchowingEffects")),
	require(controllers:WaitForChild("HudController")),
	require(controllers:WaitForChild("FeedbackDirector")),
	require(controllers:WaitForChild("VendorController")),
	require(controllers:WaitForChild("SpawnOfferController")),
	require(controllers:WaitForChild("EnemyAnimator")),
	require(controllers:WaitForChild("EnemyPlates")),
	require(controllers:WaitForChild("EnemyCastFx")),
	require(controllers:WaitForChild("AscensionGateController")),
	require(controllers:WaitForChild("OrreryController")),
	-- Keep RuntimeController last so ClientReady includes every controller's Start.
	require(controllers:WaitForChild("RuntimeController")),
}

bootstrap(orderedControllers, { Shared = shared, ClientScript = script })
