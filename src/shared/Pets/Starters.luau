local Echowing = require(script.Parent.Echowing)
local Names = require(script.Parent.Names)
local echoMoves = require(script.Parent.Parent.BatMoves)
local Catalog = require(script.Parent.PackCatalog)
local rosterMoves = require(script.Parent.RosterCombatMoves)
local extendedMoves = require(script.Parent.ExtendedRosterCombatMoves)

-- Owner: pet-atlas S01/S03 supplies names, unlocks, areas and attack sequences.
-- Proposal: factors and cooldowns from build/02 Puncher/Brawler; delays, speeds and pulse spacing
-- are authored for the quadrupeds. Hit factors below are per beat, not per casting partner.
-- Proposal: distance is each move's aiming/travel limit. Fresh 01:10–01:11 and 05:37–05:40
-- show the brawling kits closing on their targets. The late beam kit fights across a gap.
local spring = {
	{ id = "SpringJab", name = "Spring jab", cooldown = 0.48, delay = 0.09, damage = 1, sector = 150, distance = 16 },
	-- Derived: Fresh 01:10.4 E is ready, 01:10.7 displays 18, 01:11.7 displays 17.
	{
		id = "PressureWave",
		name = "Pressure wave",
		cooldown = 18,
		delay = 0.42,
		damage = 4.2,
		lane = 24,
		distance = 24,
		speed = 62,
	},
	{
		id = "RatchetReturn",
		name = "Ratchet return",
		cooldown = 6,
		delay = 0.18,
		damage = 1.8,
		lane = 18,
		distance = 22,
		speed = 76,
		returning = true,
	},
	{
		id = "DoubleWind",
		distance = 18,
		name = "Double wind",
		cooldown = 12,
		delay = 0.23,
		damage = 1,
		disc = 14,
		beats = { 0, 0.42 },
		beatSide = { -9, 9 },
	},
	{
		id = "Unstrung",
		distance = 24,
		name = "Unstrung",
		cooldown = 30,
		delay = 0.44,
		damage = 1.6,
		disc = 23,
		beats = { 0, 0.48, 0.83 },
		beatForward = { 6, 20, 37 },
		beatRadius = { 13, 17, 23 },
	},
}
local prism = {
	{ id = "PrismRam", name = "Prism ram", cooldown = 0.58, delay = 0.12, damage = 1.2, sector = 120, distance = 14 },
	{ id = "SplitBarrier", name = "Split barrier", cooldown = 20, delay = 0.40, damage = 4.4, disc = 17, distance = 18 },
	{
		id = "FacetHinge",
		name = "Facet hinge",
		cooldown = 8,
		delay = 1.2,
		damage = 1.25,
		lane = 16,
		distance = 22,
		speed = 80,
		guard = 1.2,
	},
	{ id = "BevelLock", name = "Bevel lock", cooldown = 12, delay = 0.38, damage = 2.1, disc = 16, distance = 16 },
	{ id = "VaultOfFacets", name = "Vault of facets", cooldown = 30, delay = 0.68, damage = 4.3, disc = 21, distance = 20, guard = 1 },
}
local starters = {
	S01 = {
		Id = "S01",
		Name = Names.S01,
		Key = "Pangolin",
		Rig = "SpringbackRig",
		Moves = spring,
		BaseRate = 5,
		Power = "Stored recoil",
	},
	S02 = {
		Id = "S02",
		Name = Echowing.Name,
		Key = "Bat",
		Rig = "EchowingRig",
		Moves = echoMoves,
		BaseRate = 5,
		Power = "Sonic pressure",
	},
	S03 = {
		Id = "S03",
		Name = Names.S03,
		Key = "Ram",
		Rig = "PrismhornRig",
		Moves = prism,
		BaseRate = 6,
		Power = "Hard light",
	},
}
-- Only these three IDs are tutorial choices and legacy wrapper outcomes.
local tutorialOrder = table.freeze({ "S01", "S02", "S03" })
local combatOrder = table.clone(tutorialOrder)
for _, id in Catalog.Order do
	local kit, row = rosterMoves[id] or extendedMoves[id], Catalog.Pets[id]
	if kit then
		starters[id] = {
			Id = id,
			Name = row.name,
			Key = Catalog.ViewKey(id),
			Rig = id,
			Moves = kit.Moves,
			BaseRate = row.penCashPerSecond,
			Power = kit.Power,
			Priority = kit.Priority,
		}
		table.insert(combatOrder, id)
	end
end

local levels = { 1, 1, 1, 3, 5 }
local byAction = {}
for id, pet in starters do
	local row = Catalog.Pets[id]
	pet.Rarity = row.rarity
	pet.BaseCoefficient = row.baseCoefficient
	for slot, move in pet.Moves do
		pet.maxReach = math.max(pet.maxReach or 0, move.distance)
		if id ~= "S02" then
			move.slot = slot
			move.level = levels[slot]
		end
		if rosterMoves[id] or extendedMoves[id] then
			move.roster = true
		end
		assert(not byAction[move.id], "Duplicate combat action " .. move.id)
		byAction[move.id] = pet
	end
end
local Starters = { ById = starters, ByAction = byAction, Order = tutorialOrder, CombatOrder = table.freeze(combatOrder) }

function Starters.Rate(id, level)
	-- Derived: same level curve as the collection binder, base rates from build/production/05.
	return math.floor(starters[id].BaseRate * (1 + 0.5 * (level - 1)) + 0.5)
end

function Starters.Get(id)
	return starters[id] or starters.S02
end

function Starters.Coefficient(id, level)
	-- Derived from Common Lv1–3 and Magnetron Lv1→2, build/04. Higher ranks are proposed.
	return starters[id].BaseCoefficient * (1 + 0.25 * (level - 1))
end

function Starters.Best(owned)
	local best, factor, priority = nil, -math.huge, math.huge
	for _, id in combatOrder do
		local row = owned[id]
		if row then
			local score = Starters.Coefficient(id, row.level)
			-- Proposal: prefer control on a tied coefficient (build/production/05).
			local tie = starters[id].Priority or ({ S01 = 7, S02 = 6, S03 = 3 })[id]
			if score > factor or (score == factor and (tie < priority or (tie == priority and id < best))) then
				best, factor, priority = id, score, tie
			end
		end
	end
	return best
end

return Starters
