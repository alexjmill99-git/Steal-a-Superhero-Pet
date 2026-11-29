-- Local U1 review inventory. The mature lineup reproduces A 08:06–08:15.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local moves = require(script.Parent.PetMoveNames)
local Collection = { species = {}, order = {}, bands = {}, packOrder = table.clone(Catalog.PackOrder) }
Collection.rims = {
	Common = "D7DDE8", Uncommon = "67E29D", Rare = "6ACBFF", Epic = "BC96FF", Legendary = "FFDC85",
	Mythic = "FF9AAA", God = "FFECA2", Secret = "CF91E5", Cosmic = "89BBFF", Ancient = "E9AC78",
	Exclusive = "FFADD6", Sovereign = "DCA6FF", Apex = "FDB188", Clan = "9AE4AE", Limited = "FF98BC",
	Creator = "A6E3F4", Developer = "B7B7FF", Admin = "FC928F", Exotic = "78E8D6",
}
for _, id in Catalog.Order do
	local pet = Catalog.Pets[id]
	local key = Catalog.ViewKey(id)
	local color = Collection.rims[pet.rarity]
	local names = moves[id]
	local kit = Starters.ById[id]
	-- The featured shop design has its own display names while its new kit is in production.
	if kit and id ~= "F01" then
		names = { kit.Moves[1].name, kit.Moves[2].name }
	end
	Collection.species[key] = { id = id, name = pet.name, rarity = pet.rarity, color = color, accent = color,
		rate = pet.penCashPerSecond, power = pet.baseCoefficient, moves = names }
	table.insert(Collection.order, key)
end
for _, name in Catalog.BandNames do
	local keys = {}
	for _, id in Catalog.Bands[name] do
		table.insert(keys, Catalog.ViewKey(id))
	end
	table.insert(Collection.bands, keys)
end
for _, name in { "Mystery", "Yard", "Guardian" } do
	table.insert(Collection.packOrder, name)
end

-- U1 deterministic preview outcomes. A 03:16 shows two copies of one species
-- and a second discovery. Fresh 23:19 and 29:44 show four draws in a high-tier pack.
local threeDraws = { "Bat", "Bat", "Ram" }
local fourDraws = { "Quill", "Fox", "Fox", "Quill" }
function Collection.previewDraws(pack)
	return if pack == "Horizon" then fourDraws else threeDraws
end

function Collection.new(s)
	local data = { pets = {}, primary = nil, packs = {}, items = {}, claimed = {}, bonus = 0, order = Collection.order }
	if s.mature then
		local copies = { Bat = 6, Quill = 2, Fox = 1, Skunk = 2, Pangolin = 1, Hare = 3, Ram = 1 }
		for id in copies do
			data.pets[id] =
				{ count = copies[id], level = if id == "Bat" then math.max(1, s.petLevel) else 1, pen = id ~= "Bat" }
		end
		data.primary = if s.petLevel > 0 then "Bat" else nil
		data.packs.Apprentice = 2
		if s.horizonPacks then
			data.packs.Horizon = s.horizonPacks
		end
		data.items["Power tonic"] = 1
	else
		data.primary = "Pangolin"
		data.pets.Pangolin = { count = 1, level = 1, pen = false }
	end
	return data
end

function Collection.rate(id, level)
	return math.floor(Collection.species[id].rate * (1 + 0.5 * (level - 1)) + 0.5)
end

function Collection.power(id, level)
	return Collection.species[id].power * (1 + 0.25 * (level - 1))
end

function Collection.income(data)
	local total = 0
	for id, row in data.pets do
		if row.pen then
			total += Collection.rate(id, row.level)
		end
	end
	return total * (1 + (data.bonus or 0) / 100)
end

function Collection.equip(data, id)
	local nextData = table.clone(data)
	nextData.primary = id
	local order = {}
	if id then
		table.insert(order, id)
	end
	for _, other in data.order do
		if other ~= id and other ~= data.primary then
			table.insert(order, other)
		end
	end
	if data.primary and data.primary ~= id then
		table.insert(order, data.primary)
	end
	nextData.order = order
	if id then
		nextData.pets = table.clone(data.pets)
		nextData.pets[id] = table.clone(data.pets[id])
		nextData.pets[id].pen = false
	end
	return nextData
end

function Collection.best(data)
	local owned = {}
	for key, row in data.pets do
		owned[row.species or Collection.species[key].id] = row
	end
	local best = Starters.Best(owned)
	return if best then Catalog.ViewKey(best) else nil
end

function Collection.evolve(data, which)
	local result = table.clone(data)
	result.pets = table.clone(data.pets)
	for id, row in data.pets do
		if (which == "All" or which == id) and row.count >= 5 and row.level < 5 then
			result.pets[id] = { level = row.level + 1, count = row.count - 4, pen = row.pen }
		end
	end
	return result
end
return Collection
