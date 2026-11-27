--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local contract = require(shared:WaitForChild("Net"):WaitForChild("RuntimeContract"))

local RuntimeManager = {}
local state: Instance

function RuntimeManager.Init(context: { Shared: Instance })
	state = context.Shared
	state:SetAttribute(contract.ServerReady, false)
end

function RuntimeManager.Start()
	state:SetAttribute(contract.ServerReady, true)
end

return RuntimeManager
