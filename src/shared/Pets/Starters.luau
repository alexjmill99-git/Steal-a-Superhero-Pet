local Echowing = require(script.Parent.Echowing)
local Names = require(script.Parent.Names)
local echoMoves = require(script.Parent.Parent.BatMoves)
local Catalog = require(script.Parent.PackCatalog)
local rosterMoves = require(script.Parent.RosterCombatMoves)
local extendedMoves = require(script.Parent.ExtendedRosterCombatMoves)
local editionMoves = require(script.Parent.EditionCombatMoves)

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
		BaseRate = Catalog.Pets.S01.penCashPerSecond,
		Power = "Stored recoil",
	},
	S02 = {
		Id = "S02",
		Name = Echowing.Name,
		Key = "Bat",
		Rig = "EchowingRig",
		Moves = echoMoves,
		BaseRate = Catalog.Pets.S02.penCashPerSecond,
		Power = "Sonic pressure",
	},
	S03 = {
		Id = "S03",
		Name = Names.S03,
		Key = "Ram",
		Rig = "PrismhornRig",
		Moves = prism,
		BaseRate = Catalog.Pets.S03.penCashPerSecond,
		Power = "Hard light",
	},
}
-- Only these three IDs are tutorial choices and legacy wrapper outcomes.
local tutorialOrder = table.freeze({ "S01", "S02", "S03" })
local combatOrder = table.clone(tutorialOrder)
-- Release placeholders (owner, 11 Dec 2026): catalog pets with a world rig but no combat kit yet. They join the roster
-- with no moves, so they can be granted, equipped and follow, never cast, and EquipBest skips them. A kit row in
-- RosterCombatMoves or ExtendedRosterCombatMoves takes precedence automatically; delete the id here when it ships.
-- 12 Dec 2026: the roster-5 pets (P01 P02 E01-E06) shipped with EditionCombatMoves, so none is a placeholder now.
local placeholders = {}
for _, id in Catalog.Order do
	local kit, row = rosterMoves[id] or extendedMoves[id] or editionMoves[id], Catalog.Pets[id]
	if not kit and placeholders[id] then
		kit = { Moves = {}, Placeholder = true }
	end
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
			Placeholder = kit.Placeholder,
		}
		table.insert(combatOrder, id)
	end
end

local levels = require(script.Parent.Evolution).Unlocks
local Rating = require(script.Parent.CombatRating)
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
		if rosterMoves[id] or extendedMoves[id] or editionMoves[id] then
			move.roster = true
		end
		assert(not byAction[move.id], "Duplicate combat action " .. move.id)
		byAction[move.id] = pet
	end
	pet.maxReach = pet.maxReach or 0
end
local Starters = { ById = starters, ByAction = byAction, Order = tutorialOrder, CombatOrder = table.freeze(combatOrder) }

function Starters.Rate(id, level)
	return Catalog.Rate(id, level)
end

function Starters.Get(id)
	return starters[id] or starters.S02
end

function Starters.Coefficient(id, level)
	return Catalog.Coefficient(id, level)
end

function Starters.Moves(id)
	return Rating.Moves(id) or (starters[id] and starters[id].Moves)
end

function Starters.Score(id, level, role)
	local pet = starters[id]
	if not pet or pet.Placeholder or not pet.Moves[1] then
		return nil
	end
	local coefficient = Catalog.Coefficient(id, level)
	if not Catalog.Rules.rating then
		return coefficient
	end
	return Rating.Score(pet, level, role or "Primary", coefficient, Catalog.Version)
end

-- Check the same sources used by the follower without constructing an atlas model.
function Starters.Available(id)
	local pet = starters[id]
	if not pet or pet.Placeholder then
		return false
	end
	local storage = game:GetService("ReplicatedStorage")
	local source = require(script.Parent.BodyPlanPose).RigFor(id)
	if id == "L05" then
		source = source or storage:FindFirstChild("DuskbellRig")
	end
	if not source then
		local natives = storage:FindFirstChild("NextTenPets")
		if natives then
			for _, model in natives:GetChildren() do
				if model:IsA("Model") and model:GetAttribute("SpeciesId") == id then
					return model.PrimaryPart ~= nil
				end
			end
		end
		if require(script.Parent.AtlasBodyRecipes)[id] then
			return true
		end
		source = storage:FindFirstChild(pet.Rig)
	end
	local root = source and source:IsA("Model") and source.PrimaryPart
	return root ~= nil and root ~= false and (id == "S02" or (root:IsA("MeshPart") and root.MeshId ~= ""))
end

function Starters.Best(owned, current, places, vitality, available, role)
	if Catalog.Rules.rating then
		available = available or Starters.Available
	end
	local scores, costs, top = {}, {}, 0
	for _, id in combatOrder do
		local row = owned[id]
		local down = vitality and vitality[id] and vitality[id].down
		if row and not down and (not available or available(id)) then
			local score = Starters.Score(id, row.level, role)
			if score then
				scores[id], costs[id] = score, 0
				top = math.max(top, score)
			end
		end
	end
	for _, id in places or {} do
		if scores[id] then
			costs[id] = Catalog.Rate(id, owned[id].level)
		end
	end
	local best
	for id, score in scores do
		if score >= top * (if Catalog.Rules.rating then 0.98 else 1) then -- proposal: stable within 2% of the global best
			if id == current then
				return id
			end
			if not best or costs[id] < costs[best] or (costs[id] == costs[best] and id < best) then
				best = id
			end
		end
	end
	return best
end

-- A secondary contributes autonomous moves only. Each species can occupy one slot.
function Starters.BestTeam(owned, current, places, vitality, capacity, supports, available)
	local remaining = table.clone(owned)
	local team, previous = {}, {}
	for id, slot in supports or {} do
		previous[slot] = id
	end
	for slot = 1, capacity do
		local incumbent = if slot == 1 then current else previous[slot]
		local role = if slot == 1 then "Primary" else "Support"
		local id = Starters.Best(remaining, incumbent, places, vitality, available or Starters.Available, role)
		if not id then
			break
		end
		team[slot] = id
		remaining[id] = nil
	end
	return team
end

return Starters
