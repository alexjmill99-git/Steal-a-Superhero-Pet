--!strict

-- Owner flags and minor authored options (build/phases/15a §8). Every default is false, which
-- reproduces the reference; owner approval of the six flags is open. In Studio only, the
-- ReplicatedStorage.FeedbackNet attribute Flag<Name> (boolean) overrides the default for
-- before/after captures. Production always uses the defaults until the owner decides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)

local Flags = {}

local isStudio = RunService:IsStudio()
local defaults: { [string]: boolean } = {}
for _, name in Contract.Flags do
	defaults[name] = false
end
for _, name in Contract.Options do
	defaults[name] = false
end

local changed = Instance.new("BindableEvent")
-- Fires (name: string, value: boolean) when a Studio override changes.
Flags.Changed = changed.Event

local net: Instance? = nil
local watching = false

local function folder(): Instance?
	if net and net.Parent then
		return net
	end
	net = ReplicatedStorage:FindFirstChild(Contract.Folder)
	return net
end

function Flags.Get(name: string): boolean
	if isStudio then
		local f = folder()
		local value = f and f:GetAttribute("Flag" .. name)
		if type(value) == "boolean" then
			return value
		end
	end
	return defaults[name] == true
end

function Flags.Names(): { string }
	local names = {}
	for name in defaults do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- { [name] = value } for Debug.State and review logs.
function Flags.All(): { [string]: boolean }
	local result = {}
	for name in defaults do
		result[name] = Flags.Get(name)
	end
	return result
end

-- Studio overrides arrive as attributes once the server has created FeedbackNet.
function Flags.Start()
	if watching or not isStudio then
		return
	end
	watching = true
	task.spawn(function()
		local f = ReplicatedStorage:WaitForChild(Contract.Folder)
		net = f
		f.AttributeChanged:Connect(function(attribute)
			local name = string.match(attribute, "^Flag(.+)$")
			if name and defaults[name] ~= nil then
				changed:Fire(name, Flags.Get(name))
			end
		end)
	end)
end

return Flags
