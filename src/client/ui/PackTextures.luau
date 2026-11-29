local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local assets = require(script.Parent.WorldOnePackAssets)

local Textures = {}
local keys = table.clone(Catalog.PackOrder)
table.insert(keys, "Mystery")
table.insert(keys, "Yard")
table.insert(keys, "Guardian")

function Textures.wrapper(key)
	-- These bodies have a transparent tear edge to fit the separate foil strip.
	local index = table.find(keys, key or "Mystery") or table.find(keys, "Mystery")
	local slot = (index - 1) % 6
	local page = math.floor((index - 1) / 6) + 1
	return assets["Wrappers" .. page], Vector2.new(slot % 3 * 336 + 2, math.floor(slot / 3) * 496 + 2), Vector2.new(332, 492)
end

function Textures.silhouette(index)
	return assets.Silhouettes, Vector2.new(index % 10 * 100, math.floor(index / 10) * 124), Vector2.new(100, 124)
end

return Textures
