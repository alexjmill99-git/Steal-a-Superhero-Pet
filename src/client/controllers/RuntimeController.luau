--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local contract = require(shared:WaitForChild("Net"):WaitForChild("RuntimeContract"))

local RuntimeController = {}
local state: Instance
local clientScript: Instance

function RuntimeController.Init(context: { Shared: Instance, ClientScript: Instance })
	state = context.Shared
	clientScript = context.ClientScript
	clientScript:SetAttribute(contract.ClientReady, false)
end

function RuntimeController.Start()
	local function updateReadiness()
		clientScript:SetAttribute(contract.ClientReady, state:GetAttribute(contract.ServerReady) == true)
	end

	state:GetAttributeChangedSignal(contract.ServerReady):Connect(updateReadiness)
	updateReadiness()
end

return RuntimeController
