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
	require(controllers:WaitForChild("ShrineController")),
	require(controllers:WaitForChild("SpawnOfferController")),
	require(controllers:WaitForChild("FreeRewardsStandController")),
	require(controllers:WaitForChild("EnemyAnimator")),
	require(controllers:WaitForChild("EnemyPlates")),
	require(controllers:WaitForChild("EnemyCastFx")),
	require(controllers:WaitForChild("EnemyEffectOutline")),
	require(controllers:WaitForChild("AscensionGateController")),
	require(controllers:WaitForChild("OrreryController")),
	-- Keep RuntimeController last so ClientReady includes every controller's Start.
	require(controllers:WaitForChild("RuntimeController")),
}

bootstrap(orderedControllers, { Shared = shared, ClientScript = script })

-- Startup alone is too early. Wait through the cinematic, reveal and handoff.
task.spawn(function()
	local player = game:GetService("Players").LocalPlayer
	local tutorial = require(script:WaitForChild("tutorial"):WaitForChild("TutorialController"))
	local remote = game:GetService("ReplicatedStorage"):WaitForChild("EchowingNet"):WaitForChild("TripVisibility") :: RemoteEvent
	local module = player:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
	local controls: any = nil
	if module and module:IsA("ModuleScript") then
		pcall(function()
			controls = require(module):GetControls()
		end)
	end
	while script.Parent do
		local phase = tutorial.Phase()
		local camera = workspace.CurrentCamera
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if (phase == "Steps" or phase == "Done") and script:GetAttribute("ClientReady")
			and humanoid and humanoid.Health > 0 and camera and camera.CameraSubject == humanoid
			and camera.CameraType == Enum.CameraType.Custom and humanoid.WalkSpeed > 0
			and humanoid.RootPart and not humanoid.RootPart.Anchored and not humanoid.PlatformStand
			and (not controls or (controls.controlsEnabled ~= false and controls.activeController
				and controls.activeController.enabled ~= false)) then
			remote:FireServer("Control")
			return
		end
		task.wait(0.1)
	end
end)
