-- The design JSON mounted by Rojo is the shared source for drops, receipts and displayed odds.
local balance = require(game:GetService("ReplicatedStorage").WorldOneBalance)
local Evolution = require(script.Parent.Evolution)
local maxHP = require(script.Parent.Parent.CompanionTuning).MaxHealth
local storage = game:GetService("ReplicatedStorage")
-- Pin once per server. Drain the old writers before enabling the new policy.
local function enabled(key)
	return storage:GetAttribute("Evolution" .. key) == true
end
local active = enabled("V2")
local Catalog = {
	Rules = table.freeze({
		active = active, version = if active then Evolution.Version else 1,
		operations = active and enabled("Operations"), sources = active and enabled("Sources"),
		presentation = active and enabled("Presentation"), rating = active and enabled("Rating"),
	}),
	Policies = {}, Standard = {},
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
	Catalog.Policies[pet.id] = Evolution.Policy(band)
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
	Catalog.Standard[raw.key] = true
	local odds = {}
	for _, group in raw.groups do
		for _, id in group.ids do
			table.insert(odds, { id = id, chance = group.weightEach / raw.weightTotal })
		end
	end
	registerPack(raw.key, raw.key .. " Hero Pack", raw.draws, odds, raw.starredIds)
end
-- Owner P05: one stolen signature and two preceding signatures, Yard repeats.
-- Keep the seasonal chest weights and the odds inside each pack independent.
local signatures = table.freeze({
	"Apprentice", "Relay", "Field", "Warden", "Horizon",
	"Meridian", "Zenith", "Nightwatch", "Orbit", "Crown",
})
for index, tier in signatures do
	assert(Catalog.PackOrder[index] == tier and Catalog.Standard[tier], "Guardian tier order changed")
end

function Catalog.GuardianAward(zoneIndex)
	local tier = assert(signatures[zoneIndex], "Unknown guardian zone")
	local bonus = signatures[zoneIndex - 1] or tier
	return { tier, bonus, bonus }
end

-- Owner, Dec 14 2026. Retire S35 from every catalog consumer and preserve relative odds.
local retired = { S35 = true }
for _, raw in balance.exclusivePacks do
	local odds = {}
	local total = 0
	for _, pet in raw.outcomes do
		if not retired[pet.id] then
			total += pet.weight
		end
	end
	assert(total > 0, "No active outcomes for " .. raw.name)
	for _, pet in raw.outcomes do
		if not retired[pet.id] then
			registerPet(pet, "Exclusive")
			table.insert(odds, { id = pet.id, chance = pet.weight / total })
		end
	end
	registerPack(raw.name, raw.name, raw.draws, odds, raw.starredIds)
end
registerPet(balance.featured, "Exclusive")
-- Direct editions and pass pets (owner release, 11 Dec 2026): Exotic, filed under the Exclusive band like the featured
-- F01. Rate and coefficient scale F01 ($130,000/s, x70 at R$999) by each pet's Robux price in Products (rate to the
-- nearest $1,000, coefficient to the nearest whole number). No pack draws them.
for _, pet in {
	{ id = "E01", name = "Hollowhoof", rarity = "Exotic", penCashPerSecond = 65000, baseCoefficient = 35, source = "Limited edition direct grant" }, -- R$499
	{ id = "E02", name = "Brickwright Beaver", rarity = "Exotic", penCashPerSecond = 117000, baseCoefficient = 63, source = "Limited edition direct grant" }, -- R$899
	{ id = "E03", name = "Fission Newt", rarity = "Exotic", penCashPerSecond = 91000, baseCoefficient = 49, source = "Limited edition direct grant" }, -- R$699
	{ id = "E04", name = "Fracture Hound", rarity = "Exotic", penCashPerSecond = 97000, baseCoefficient = 52, source = "Limited edition direct grant" }, -- R$749
	{ id = "E05", name = "Nullcrow", rarity = "Exotic", penCashPerSecond = 87000, baseCoefficient = 47, source = "Limited edition direct grant" }, -- R$666
	{ id = "E06", name = "Cindermimic", rarity = "Exotic", penCashPerSecond = 78000, baseCoefficient = 42, source = "Limited edition direct grant" }, -- R$599
	{ id = "P01", name = "Quasar Red Panda", rarity = "Exotic", penCashPerSecond = 104000, baseCoefficient = 56, source = "Pass grant" }, -- R$799
	{ id = "P02", name = "Spearwing Gyrfalcon", rarity = "Exotic", penCashPerSecond = 84000, baseCoefficient = 45, source = "Pass grant" }, -- R$649
} do
	registerPet(pet, "Exclusive")
end

local viewKeys = { "Pangolin", "Bat", "Ram", "Hare", "Skunk", "Fennec", "Gecko", "Badger", "Fox", "Quill", "Frog", "Turtle" }
function Catalog.ViewKey(id)
	return if string.sub(id, 1, 1) == "S" then viewKeys[tonumber(string.sub(id, 2))] or id else id
end

function Catalog.Luck(player)
	-- Server-owned entitlement/effect attributes. These default to base odds on a fresh profile.
	if player:GetAttribute("PaidLuckEligible") == true and (player:GetAttribute("PersonalLuck") == 2 or (workspace:GetAttribute("ServerLuckUntil") or 0) > workspace:GetServerTimeNow()) then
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

function Catalog.Health(level)
	return if active then Evolution.Health(maxHP, level) else maxHP
end

function Catalog.Preview(owned, shards, action, species, quantity, moves)
	local row, reason = Evolution.Quote(Catalog.Pets[species], Catalog.Policies[species], owned[species],
		shards, action, quantity, maxHP, moves and moves(species))
	return if row then { rows = {row}, key = row.key } else nil, reason
end

-- Legacy read policy during the compatible writer rollout only.
-- Proposal: fractions of the gap closed, with the largest step on the R unlock.
local progress = { 0, 0.25, 0.55, 0.75, 0.90 }
local ceilings = {}
for rank, band in Catalog.BandNames do
	local nextBand = Catalog.BandNames[rank + 1]
	-- Exclusive is a shop grouping, not the next step above Ancient.
	if nextBand and nextBand ~= "Exclusive" and #Catalog.Bands[nextBand] > 0 then
		local power, rate = math.huge, math.huge
		for _, id in Catalog.Bands[nextBand] do
			local pet = Catalog.Pets[id]
			power = math.min(power, pet.baseCoefficient)
			rate = math.min(rate, pet.penCashPerSecond)
		end
		local cap = { power = power, rate = rate }
		for _, id in Catalog.Bands[band] do
			ceilings[id] = cap
		end
	end
end

local function approach(base, ceiling, level, precision)
	local fraction = progress[math.clamp(level, 1, #progress)]
	local value = base + (ceiling - base) * fraction
	return math.min(math.round(value * precision), math.round(ceiling * precision) - 1) / precision
end

function Catalog.Coefficient(id, level)
	local pet = Catalog.Pets[id]
	if active then return Evolution.Coefficient(pet.baseCoefficient, math.clamp(level or 1, 1, Evolution.MaxLevel)) end
	local cap = ceilings[id]
	if cap then
		return approach(pet.baseCoefficient, cap.power, level, 100)
	end
	return pet.baseCoefficient * (1 + 0.25 * (level - 1))
end

function Catalog.Rate(id, level)
	local pet = Catalog.Pets[id]
	if active then return Evolution.Rate(pet.penCashPerSecond, math.clamp(level or 1, 1, Evolution.MaxLevel)) end
	local cap = ceilings[id]
	if cap then
		return approach(pet.penCashPerSecond, cap.rate, level, 1)
	end
	return math.round(pet.penCashPerSecond * (1 + 0.5 * (level - 1)))
end

return Catalog
