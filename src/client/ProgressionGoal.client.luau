--!nonstrict
-- The tutorial owns guidance until both the profile and the local presentation have finished.
local player = game:GetService("Players").LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local client = script.Parent
local tutorial = client:WaitForChild("tutorial")
local steps = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tutorial"))
local controller = require(tutorial:WaitForChild("TutorialController"))
local roles = require(client:WaitForChild("controllers"):WaitForChild("PetRoleController"))
local goal = require(tutorial:WaitForChild("ProgressGoal"))
local readyAt

goal.Start(function()
	if controller.Phase() ~= "Done" or not steps.Done(player:GetAttribute("TutorialStep") or 0) then
		readyAt = nil
		return nil, true
	end
	-- The final step replicates before the server has evaluated the first optional lesson.
	-- Allow the home HUD to settle once. A missed response must never hide the goal indefinitely.
	if not readyAt then
		readyAt = os.clock() + 0.65
	end
	if os.clock() < readyAt then
		return nil, true
	end
	local panel = pg:FindFirstChild("TutorialObjective")
	return roles.Snapshot(), pg:GetAttribute("OptionalLessonVisible") == true or (panel and panel.Enabled)
end)
