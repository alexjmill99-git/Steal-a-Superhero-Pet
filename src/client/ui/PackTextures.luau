local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local assets = require(script.Parent.WorldOnePackAssets)

local Textures = {}
local indexByKey = {}
-- The registered print-order receipt follows the same balance order as PackCatalog.
local keys = table.clone(Catalog.PackOrder)
table.insert(keys, "Mystery")
table.insert(keys, "Yard")
table.insert(keys, "Guardian")
for index, key in keys do
	indexByKey[key] = index
end

function Textures.wrapper(key)
	-- These bodies have a transparent tear edge to fit the separate foil strip.
	local index = indexByKey[key or "Mystery"] or indexByKey.Mystery
	local page = math.ceil(index / 2)
	return assets["Prints" .. page], Vector2.new((index - 1) % 2 * 512 + 4, 4), Vector2.new(504, 744)
end

-- The original six-up sheets contain the same pack-specific creature and foil die.
function Textures.previousWrapper(key)
	local index = indexByKey[key or "Mystery"] or indexByKey.Mystery
	local slot = (index - 1) % 6
	return assets["Wrappers" .. math.ceil(index / 6)],
		Vector2.new(slot % 3 * 336 + 2, math.floor(slot / 3) * 496 + 2), Vector2.new(332, 492)
end

function Textures.silhouette(index)
	return assets.Silhouettes, Vector2.new(index % 10 * 100, math.floor(index / 10) * 124), Vector2.new(100, 124)
end

return Textures
