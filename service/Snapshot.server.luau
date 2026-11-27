--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local toolbar = plugin:CreateToolbar("Superhero Pet")
local button = toolbar:CreateButton("Snapshot", "Export the place hierarchy to the local snapshot receiver", "", "Snapshot")
local roots = { workspace, ReplicatedStorage, game:GetService("ServerStorage"), game:GetService("StarterGui"), game:GetService("StarterPack") }
local exporting = false

type Node = { name: string, className: string, children: {Node}? }

local function capture(object: Instance): Node
	local objects = object:GetChildren()
	table.sort(objects, function(a, b)
		if a.Name == b.Name then
			return a.ClassName < b.ClassName
		end
		return a.Name < b.Name
	end)
	local children = {}
	for _, child in objects do
		local repoOwned = object == ReplicatedStorage and (child.Name == "Packages" or child.Name == "Shared")
		if not repoOwned and not child:IsA("Terrain") and not child:IsA("Camera") then
			table.insert(children, capture(child))
		end
	end
	return {
		name = object.Name,
		className = object.ClassName,
		children = if #children > 0 then children else nil,
	}
end

button.Click:Connect(function()
	if exporting then
		return
	end
	local marker = ReplicatedStorage:FindFirstChild("SuperheroPetProject")
	if not RunService:IsEdit() or not marker or not marker:IsA("Folder") then
		warn("Open the synced Steal a Superhero Pet place in Edit mode to export its hierarchy.")
		return
	end
	exporting = true
	local ok, message = pcall(function()
		local tree = {}
		for _, root in roots do
			table.insert(tree, capture(root))
		end
		local payload = HttpService:JSONEncode({
			placeName = game.Name,
			placeId = game.PlaceId,
			generatedAt = DateTime.now():ToIsoDate(),
			tree = tree,
		})
		HttpService:PostAsync("http://127.0.0.1:7791/superhero-pet/snapshot", payload, Enum.HttpContentType.ApplicationJson)
	end)
	exporting = false
	if ok then
		print("Saved the Superhero Pet hierarchy to build/datamodel.snapshot.json.")
	else
		warn("Superhero Pet snapshot failed: " .. tostring(message))
	end
end)
