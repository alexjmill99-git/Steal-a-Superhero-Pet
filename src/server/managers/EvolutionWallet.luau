-- No asynchronous writes. Every mutation below belongs to the enclosing profile draft.
local Shared = game:GetService("ReplicatedStorage").Shared
local Evolution = require(Shared.Pets.Evolution)
local Kits = require(Shared.Pets.AbilityKits)
local Catalog = require(Shared.Pets.PackCatalog)
local Roster = require(Shared.Enemies.Roster)
local Wallet = {}
local grants = Evolution.Grants
local lifetime = 120 -- proposal: seconds, longer than EnemyService's credit retries
local regions = {}
for _, def in Roster.Zones do
	regions[def.guardianId] = def.key
end

function Wallet.New(clears)
	local awarded = {}
	for id in clears or {} do
		if regions[id] then
			awarded[regions[id]] = true
		end
	end
	return {
		schema = Evolution.Schema,
		balance = 0,
		regions = awarded,
		intro = 0,
		day = 0,
		wins = 0,
		recent = {},
		history = {},
	}
end

function Wallet.Valid(state)
	local w = state.evolution
	if
		type(w) ~= "table"
		or w.schema ~= Evolution.Schema
		or type(w.regions) ~= "table"
		or type(w.recent) ~= "table"
		or type(w.history) ~= "table"
		or not Evolution.Integer(w.balance)
		or not Evolution.Integer(w.intro)
		or w.intro > grants.goal
		or not Evolution.Integer(w.day)
		or not Evolution.Integer(w.wins)
		or w.wins > grants.goal
	then
		return false
	end
	for region, value in w.regions do
		if type(region) ~= "string" or value ~= true then
			return false
		end
	end
	for id, at in w.recent do
		if type(id) ~= "string" or not Evolution.Integer(at) then
			return false
		end
	end
	for id, row in state.owned do
		if not Catalog.Policies[id] or not Evolution.Valid(row) then
			return false
		end
	end
	return true
end

function Wallet.Copy(w)
	local copy = table.clone(w)
	copy.regions, copy.recent = table.clone(w.regions), table.clone(w.recent)
	copy.history = table.clone(w.history) -- immutable operation entries
	return copy
end

function Wallet.Display(w, now)
	local day = math.floor(now / 86400)
	return {
		balance = w.balance,
		intro = w.intro,
		wins = if day == w.day then w.wins else 0,
		reset = (day + 1) * 86400,
		rules = Catalog.Rules.version,
	}
end

function Wallet.Event(guardian, at, now)
	if not regions[guardian] or not Evolution.Integer(at) or now < at or now - at > lifetime then
		return nil
	end
	return table.freeze({ region = regions[guardian], at = at, day = math.floor(at / 86400) })
end

local function credit(w, source, amount)
	if not Evolution.Integer(w.balance) or amount > Evolution.Limit - w.balance then
		w.balance = -1 -- reject the entire draft at validation, including the source
		return
	end
	w.balance += amount
	w.changes = w.changes or {}
	w.changes[source] = (w.changes[source] or 0) + amount
end

function Wallet.Guardian(w, id, event)
	if w.recent[id] then
		return
	end
	w.recent[id] = event.at
	if Catalog.Rules.sources then
		credit(w, "Guardian", grants.guardian)
		if not w.regions[event.region] then
			credit(w, "Region", grants.region)
		end
		if event.day > w.day then
			w.day, w.wins = event.day, 0
		end
		if w.day == event.day and w.wins < grants.goal then
			w.wins += 1
			if w.wins == grants.goal then
				credit(w, "DailyWins", grants.repeatWin)
			end
		end
	end
	w.regions[event.region] = true
end

function Wallet.Open(w, lot)
	if not Catalog.Rules.sources or lot.earned ~= true or lot.paidDraws or not Catalog.Standard[lot.tier] then
		return
	end
	if w.intro < grants.goal then
		w.intro += 1
		if w.intro == grants.goal then
			credit(w, "FirstPacks", grants.intro)
		end
	end
end

function Wallet.Daily(w, amount)
	if amount and amount > 0 then
		credit(w, "Calendar", amount)
	end
end

-- Match the binder's base stats. Player buffs and temporary boosts are separate.
local function stats(id, level)
	return {
		damage = Catalog.Coefficient(id, level),
		hp = Catalog.Health(level),
		income = Catalog.Rate(id, level),
		scale = Evolution.Rows[level].scale,
	}
end

-- One set of thresholds and outcomes for card grants and returning collections.
-- The input rows are private copies. Never change the source profile in UpdateAsync.
local function evolve(state, changed, order)
	local evolutions, outcomes = {}, {}
	for _, id in order do
		local row = changed[id]
		local from, count = row.level, row.count
		local steps = {}
		while Catalog.Rules.operations and Evolution.Ready(row) do
			row.count -= Evolution.Cost(row.level)
			row.level += 1
			table.insert(steps, row.level)
		end
		state.owned[id] = row
		if row.level > from then
			local moves = {}
			for slot, required in Evolution.Unlocks do
				if from < required and required <= row.level then
					table.insert(moves, Kits.SLOTS[slot])
				end
			end
			table.insert(evolutions, {
				species = id,
				fromLevel = from,
				toLevel = row.level,
				steps = steps,
				moves = moves,
				before = stats(id, from),
				after = stats(id, row.level),
			})
			table.insert(outcomes, {
				species = id,
				from = from,
				level = row.level,
				count = row.count,
				used = count - row.count,
				spend = 0,
				gain = 0,
				automatic = true,
			})
		end
	end
	if #outcomes > 0 then
		state.evolution.outcomes = outcomes
	end
	return evolutions
end

function Wallet.CatchUp(state)
	local changed, order = {}, {}
	for _, id in Catalog.Order do
		local row = state.owned[id]
		if row and Evolution.Ready(row) then
			changed[id] = table.clone(row)
			if id == state.starter then
				table.insert(order, 1, id)
			else
				table.insert(order, id)
			end
		end
	end
	return evolve(state, changed, order)
end

-- Owner P06: consume every earned threshold in one card receipt. The caller owns
-- replay checks and persistence. Only touch the draft, never its original rows.
function Wallet.GrantCards(state, draws, starter)
	local changed, order = {}, {}
	for _, draw in draws do
		local id = draw.species
		local row = changed[id]
		if not row then
			local prior = state.owned[id]
			row = if prior then table.clone(prior) else { count = 0, level = 1 }
			changed[id] = row
			if id == starter then
				table.insert(order, 1, id)
			else
				table.insert(order, id)
			end
		end
		draw.new = not state.discovered[id]
		state.discovered[id] = true
		-- A first paid copy is already protected by the retained-pet rule.
		if draw.paid and row.count > 0 then
			row.protected = (row.protected or 0) + 1
		end
		row.count += 1
	end

	local evolutions = evolve(state, changed, order)
	for _, draw in draws do
		draw.level = changed[draw.species].level
	end
	return evolutions
end

function Wallet.Apply(state, command, moves)
	local paid = command.action == "Paid"
	if not paid and not Catalog.Rules.operations then
		return false, "Evolution is paused"
	end
	local w = state.evolution
	local preview, reason =
		Catalog.Preview(state.owned, w.balance, command.action, command.species, command.quantity, moves)
	if not preview or reason then
		return false, reason
	end
	if not paid and command.quote ~= preview.key then
		return false, "Pets or shards changed. Review the new cost."
	end
	local outcomes = {}
	for _, q in preview.rows do
		local row = table.clone(state.owned[q.species])
		row.count, row.level = q.remaining, q.nextLevel
		state.owned[q.species] = row
		if q.gain > 0 then
			credit(w, "Recycle", q.gain)
		end
		if q.spend > 0 then
			credit(w, "Substitution", -q.spend)
		end
		table.insert(outcomes, {
			species = q.species,
			level = row.level,
			from = q.level,
			count = row.count,
			used = q.used,
			spend = q.spend,
			gain = q.gain,
		})
	end
	w.outcomes = outcomes
	return true, if command.action == "Recycle" then "Recycled spares" else "Evolution complete", true
end

function Wallet.Seal(w, operation, now)
	for id, at in w.recent do
		if now - at > lifetime then
			w.recent[id] = nil
		end
	end
	if not w.changes and not w.outcomes then
		return
	end
	table.insert(w.history, {
		id = operation,
		at = now,
		balance = w.balance,
		changes = w.changes,
		outcomes = w.outcomes,
		version = Catalog.Rules.version,
	})
	w.changes, w.outcomes = nil, nil
	if #w.history > 64 then
		table.remove(w.history, 1)
	end -- proposal: bounded reconciliation journal
end

return Wallet
