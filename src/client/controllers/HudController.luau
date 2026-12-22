local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local HudApp = require(script.Parent.Parent.ui.HudApp)

local HudController = {}
local root

function HudController.Init()
	root = ReactRoblox.createRoot(Instance.new("Folder"))
end

function HudController.Start()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	root:render(ReactRoblox.createPortal(React.createElement(HudApp), gui))
	-- The opening film owns its own handoff. For every other route, allow the
	-- first playable HUD (or the starter pack fallback) to render underneath.
	local splash = gui:FindFirstChild("PrismJoin")
	if splash then
		task.spawn(function()
			local tutorial = require(script.Parent.Parent.tutorial.TutorialController)
			while splash.Parent and not splash:GetAttribute("Destination") do
				local phase = tutorial.Phase()
				local character = Players.LocalPlayer.Character
				if phase == "Pack" or ((phase == "Done" or phase == "Steps")
					and character and character:FindFirstChild("HumanoidRootPart") and workspace.CurrentCamera) then
					game:GetService("RunService").PreRender:Wait()
					splash:SetAttribute("Destination", phase)
					return
				end
				task.wait()
			end
		end)
	end
end

return HudController
