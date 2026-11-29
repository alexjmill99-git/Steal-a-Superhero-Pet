-- The design JSON mounted by Rojo is the shared source for drops, receipts and displayed odds.
local balance = require(game:GetService("ReplicatedStorage").WorldOneBalance)
local Catalog = {
	Version = balance.version,
	Pets = {}, Order = {}, Packs = {}, PackOrder = {}, Bands = {}, Sources = {},
	BandNames = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "God", "Secret", "Cosmic", "Ancient", "Exclusive" },
	Bonuses = balance.indexBonusPercent,
	ClaimPacks = { Common = "Relay", Uncommon = "Field", Rare = "Warden", Epic = "Meridian", Legendary = "Horizon" },
	Chests = balance.bossChests,
	Mystery = balance.mysteryWrapperPercent,
}

for _, band in Catalog.BandNames do
	Catalog.Bands[band] = {}
end

local function registerPet(pet, band)
	Catalog.Pets[pet.id] = pet
	Catalog.Sources[pet.id] = {}
	table.insert(Catalog.Order, pet.id)
	table.insert(Catalog.Bands[band], pet.id)
end

local function registerPack(key, name, draws, odds, stars)
	local pack = { key = key, name = name, draws = draws, odds = odds, starredMass = 0 }
	for _, outcome in odds do
		outcome.starred = table.find(stars, outcome.id) ~= nil
		if outcome.starred then
			pack.starredMass += outcome.chance
		end
		table.insert(Catalog.Sources[outcome.id], { key = key, outcome = outcome })
	end
	Catalog.Packs[key] = pack
	table.insert(Catalog.PackOrder, key)
end

for _, pet in balance.ordinaryPets do
	registerPet(pet, pet.rarity)
end
for _, raw in balance.standardPacks do
	local odds = {}
	for _, group in raw.groups do
		for _, id in group.ids do
			table.insert(odds, { id = id, chance = group.weightEach / raw.weightTotal })
		end
	end
	registerPack(raw.key, raw.key .. " Hero Pack", raw.draws, odds, raw.starredIds)
end
for _, raw in balance.exclusivePacks do
	local odds = {}
	for _, pet in raw.outcomes do
		registerPet(pet, "Exclusive")
		table.insert(odds, { id = pet.id, chance = pet.weight / 100 })
	end
	registerPack(raw.name, raw.name, raw.draws, odds, raw.starredIds)
end
registerPet(balance.featured, "Exclusive")

local viewKeys = { "Pangolin", "Bat", "Ram", "Hare", "Skunk", "Fennec", "Gecko", "Badger", "Fox", "Quill", "Frog", "Turtle" }
function Catalog.ViewKey(id)
	return if string.sub(id, 1, 1) == "S" then viewKeys[tonumber(string.sub(id, 2))] or id else id
end

function Catalog.Luck(player)
	-- Server-owned entitlement/effect attributes. These default to base odds on a fresh profile.
	if player:GetAttribute("PersonalLuck") == 2 or workspace:GetAttribute("ServerLuck") == 2 then
		return 2
	end
	return if (player:GetAttribute("LuckPotionUntil") or 0) > workspace:GetServerTimeNow() then 1.5 else 1
end

function Catalog.Chance(pack, outcome, luck)
	if outcome.starred then
		return outcome.chance * luck
	end
	return outcome.chance * (1 - luck * pack.starredMass) / (1 - pack.starredMass)
end

function Catalog.Roll(pack, luck, random)
	local ticket = random:NextNumber()
	for _, outcome in pack.odds do
		ticket -= Catalog.Chance(pack, outcome, luck)
		if ticket < 0 then
			return outcome.id
		end
	end
	return pack.odds[#pack.odds].id
end

function Catalog.RollTier(weights, random)
	local ticket = random:NextInteger(1, 100)
	for _, key in Catalog.PackOrder do
		ticket -= weights[key] or 0
		if ticket <= 0 then
			return key
		end
	end
	error("Wrapper weights must total 100")
end

function Catalog.Bonus(claimed)
	local percent = 0
	for band in claimed or {} do
		percent += Catalog.Bonuses[band] or 0
	end
	return percent
end

function Catalog.Rate(id, level)
	return math.floor(Catalog.Pets[id].penCashPerSecond * (1 + 0.5 * (level - 1)) + 0.5)
end

return Catalog
