--!strict

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bootstrap = require(shared:WaitForChild("Bootstrap"))
local controllers = script:WaitForChild("controllers")

local orderedControllers = {
	-- Keep RuntimeController last so ClientReady includes every controller's Start.
	require(controllers:WaitForChild("RuntimeController")),
}

bootstrap(orderedControllers, { Shared = shared, ClientScript = script })
