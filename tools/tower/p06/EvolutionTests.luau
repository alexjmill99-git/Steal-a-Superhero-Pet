-- Run in a cloud-derived private Studio with all evolution switches enabled.
-- Uses only local draft tables. No network, storage, prompts, players or live grants.
local pets = game.ReplicatedStorage.Shared.Pets
local E = require(pets.Evolution)
local Catalog = require(pets.PackCatalog)
local Kits = require(pets.AbilityKits)
local Scale = require(pets.EvolutionScale)
local Wallet = require(game.ServerScriptService.Server.managers.EvolutionWallet)
assert(
	Catalog.Rules.operations and Catalog.Rules.active and Catalog.Rules.version == E.Version,
	"Evolution flags and rules version"
)

local function draft()
	local state = { owned = {}, discovered = {}, evolution = Wallet.New() }
	state.evolution.balance = 123
	return state
end

local function add(draws, id, n, paid)
	for _ = 1, n do
		table.insert(draws, { species = id, paid = paid })
	end
end

local function checkStats(id, level, stats)
	assert(stats.damage == Catalog.Coefficient(id, level), id)
	assert(stats.hp == Catalog.Health(level), id)
	assert(stats.income == Catalog.Rate(id, level), id)
	assert(stats.scale == Scale.ForLevel(level), id)
end

local results = { checks = 0, ledger = {}, starters = {}, version = E.Version }
-- Owner P06: cumulative spare thresholds 1, 3, 6, 11. Check every starting
-- level and exact boundary, not just the single best-case Lv 1 to Lv 5 jump.
local cost = { 1, 2, 3, 5, 0 }
for _, id in Catalog.Order do
	for level = 1, 5 do
		assert(E.Cost(level) == cost[level], "Next copy cost")
		for spares = 1, 13 do
			local state, draws = draft(), {}
			local prior = { level = level, count = 1, tag = "retain" }
			state.owned[id] = prior
			state.discovered[id] = true
			add(draws, id, spares)
			local changes = Wallet.GrantCards(state, draws)
			local row = state.owned[id]
			local target, spare = level, spares
			while target < 5 and spare >= cost[target] do
				spare -= cost[target]
				target += 1
			end
			assert(row.count == 1 + spare and row.level == target and not E.Ready(row), id)
			assert(prior.level == level and prior.count == 1 and row.tag == prior.tag, id)
			assert(Wallet.Valid(state) and state.evolution.balance == 123 and not state.evolution.changes, id)
			for _, draw in draws do
				assert(not draw.new and draw.level == target, id)
			end
			if level == target then
				assert(#changes == 0 and not state.evolution.outcomes, id)
			else
				local receipt, outcome = changes[1], state.evolution.outcomes[1]
				assert(
					#changes == 1 and receipt.species == id and receipt.fromLevel == level and receipt.toLevel == target,
					id
				)
				assert(#receipt.steps == target - level and outcome.automatic and outcome.used == spares - spare, id)
				for step, reached in receipt.steps do
					assert(reached == level + step, id)
				end
				local moves = (if level < 3 and target >= 3 then "R" else "") .. (if target == 5 then "Q" else "")
				assert(table.concat(receipt.moves) == moves, id)
				checkStats(id, level, receipt.before)
				checkStats(id, target, receipt.after)
				if level == 1 and spares == 11 then
					table.insert(results.ledger, { id, prior.count, spares, outcome.used, row.count, row.level, moves })
				end
			end
			results.checks += 1
		end
	end
end
assert(#results.ledger == #Catalog.Order, "One cap receipt for every species")
for i, move in { "Double wind", "Echo fan", "Bevel lock" } do
	local state, draws = draft(), {}
	local starter = "S0" .. i
	state.owned[starter] = { level = 1, count = 1 }
	state.discovered[starter] = true
	add(draws, starter, 3)
	add(draws, "S04", 4)
	add(draws, "S05", 2)
	local changes = Wallet.GrantCards(state, draws, starter)
	assert(#draws == 9 and #changes == 3 and changes[1].species == starter, "Three simultaneous evolutions")
	assert(table.concat(changes[1].steps) == "23" and table.concat(changes[1].moves) == "R", "Starter levels and R")
	assert(
		changes[1].after.hp == 140 and changes[1].after.damage == 1.6 and changes[1].after.income == 11,
		"Starter level three stats"
	)
	assert(draws[4].new and not draws[5].new and draws[8].new and not draws[9].new, "Discovery order")
	assert(state.discovered.S04 and state.discovered.S05, "Discovered species")
	local kit = assert(Kits.Get(starter), starter)
	local r = Kits.Row(kit, "R")
	assert(r.level == 3 and r.name == move and Kits.Row(kit, "Q").level == 5, starter)
	table.insert(results.starters, { changes[1], r.name })
end

local state, draws = draft(), {}
state.owned.S03 = { count = 1, level = 1 }
state.discovered.S03 = true
state.owned.S05 = { count = 12, level = 1 }
add(draws, "S01", 12)
add(draws, "S02", 4)
add(draws, "S03", 14)
results.simultaneous = Wallet.GrantCards(state, draws, "S03")
local rows = state.owned
assert(
	#results.simultaneous == 3 and results.simultaneous[1].species == "S03",
	"Starter first regardless of draw order"
)
assert(
	rows.S03.count == 4 and rows.S03.level == 5 and rows.S05.count == 12 and rows.S05.level == 1,
	"Surplus and unrelated ownership"
)
assert(
	rows.S01.count == 1 and rows.S01.level == 5 and rows.S02.count == 1 and rows.S02.level == 3,
	"Two other evolutions"
)
assert(state.evolution.balance == 123 and #draws == 30, "Large batch shard isolation")
Wallet.Seal(state.evolution, "private:30", 86400)
Wallet.Seal(state.evolution, "private:30", 86400)
results.journal = state.evolution.history
assert(#results.journal == 1 and #results.journal[1].outcomes == 3, "Duplicate seal")

state, draws = draft(), {}
add(draws, "S01", 4, true)
assert(#Wallet.GrantCards(state, draws) == 0, "Paid draws alone cannot evolve")
assert(state.owned.S01.protected == 3 and E.Spares(state.owned.S01) == 0, "Retained paid copy")
assert(draws[1].new and not draws[2].new, "Paid discovery")
draws = {}
add(draws, "S01", 2)
add(draws, "S01", 1, true)
Wallet.GrantCards(state, draws)
local owned = state.owned.S01
assert(
	owned.level == 2 and owned.protected == 4 and owned.count == 6 and E.Spares(owned) == 1,
	"Mixed paid and ordinary batch"
)
local function quote(action, quantity)
	return Catalog.Preview(state.owned, state.evolution.balance, action, "S01", quantity)
end
local function apply(action, key, quantity)
	return Wallet.Apply(state, { action = action, species = "S01", quantity = quantity, quote = key })
end
for _, action in { "Evolve", "EvolveAll" } do
	assert(not quote(action) and not apply(action, "stale"), "Retired manual action")
end
local shards = quote("EvolveShards")
assert(shards.rows[1].spend == 10 and shards.rows[1].spares == 1, "Deficit-only quote")
assert(not apply("EvolveShards", "stale") and state.evolution.balance == 123, "Stale quote rejected")
assert(apply("EvolveShards", shards.key) and not apply("EvolveShards", shards.key), "Spend exactly once")
assert(
	state.evolution.balance == 113 and state.owned.S01.count == 5 and state.owned.S01.protected == 4,
	"Shard spend preserves paid spares"
)
assert(apply("Paid") and state.evolution.balance == 113 and state.owned.S01.count == 5, "Paid level keeps every copy")
assert(state.owned.S01.level == 4 and state.owned.S01.protected == 4, "Paid level preserves paid spares")
draws = {}
add(draws, "S01", 7)
Wallet.GrantCards(state, draws)
assert(
	state.owned.S01.level == 5 and state.owned.S01.count == 7 and state.evolution.balance == 113,
	"Only earned surplus spendable"
)
assert(not apply("Recycle", quote("Recycle", 3).key, 3), "Cannot recycle protected spares")
assert(apply("Recycle", quote("Recycle", 2).key, 2), "Deliberate recycle")
assert(
	state.owned.S01.count == 5 and state.evolution.balance == 115 and state.owned.S01.protected == 4,
	"Recycling retains paid spares"
)
assert(not apply("Paid") and Wallet.Valid(state), "Paid level blocked at cap")
for _, invalid in { -1, 0.5, math.huge, 5, "1" } do
	assert(not E.Valid({ count = 5, level = 1, protected = invalid }), "Invalid protected count")
end
results.protected = { row = state.owned.S01, balance = state.evolution.balance }
results.result = "PASS"
return results
