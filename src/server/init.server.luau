--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bootstrap = require(shared:WaitForChild("Bootstrap"))
local managers = script:WaitForChild("managers")

local orderedManagers = {
	-- Keep RuntimeManager last so readiness includes every manager's Start.
	require(managers:WaitForChild("RuntimeManager")),
}

bootstrap(orderedManagers, { Shared = shared })
