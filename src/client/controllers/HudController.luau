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
end

return HudController
