-- Pure rules. Owner direction and proposed tuning, evolution-implementation-plan.md §1–2.
-- Owner P06: automatic copy upgrades. Invalidate pre-P06 quotes, keep the wallet schema.
local Evolution = { Version = 3, Schema = 1, Limit = 9007199254740991 }
Evolution.Rows = {
	{ level = 1, cost = 0, damage = 1, hp = 1, income = 1, scale = 1 },
	{ level = 2, cost = 1, damage = 1.2, hp = 1.2, income = 1.3, scale = 1.2 },
	{ level = 3, cost = 2, damage = 1.6, hp = 1.4, income = 1.8, scale = 1.5 },
	{ level = 4, cost = 3, damage = 1.9, hp = 1.65, income = 2.4, scale = 2.1 },
	{ level = 5, cost = 5, damage = 2.5, hp = 2, income = 3.5, scale = 3 },
}
for _, row in Evolution.Rows do
	table.freeze(row)
end
table.freeze(Evolution.Rows)
Evolution.MaxLevel = #Evolution.Rows
Evolution.Unlocks = table.freeze({ 1, 1, 1, 3, 5 }) -- owner
Evolution.Grants = table.freeze({ guardian = 3, region = 5, daily = 5, intro = 5, repeatWin = 5, goal = 3 }) -- proposal
-- Proposal per missing duplicate and voluntary max-level return. Keys are source bands.
local prices = {
	Common = { 10, 1 },
	Uncommon = { 15, 2 },
	Rare = { 25, 3 },
	Epic = { 40, 5 },
	Legendary = { 70, 8 },
	Mythic = { 110, 12 },
	God = { 175, 20 },
	Secret = { 275, 30 },
	Cosmic = { 425, 45 },
	Ancient = { 650, 65 },
	Exclusive = { 1000, 0 },
}
function Evolution.Policy(band)
	local pair = prices[band]
	return if pair then table.freeze({ price = pair[1], refund = pair[2], band = band }) else nil
end

function Evolution.Integer(n)
	return type(n) == "number" and n >= 0 and n <= Evolution.Limit and n % 1 == 0
end

function Evolution.Valid(row)
	return type(row) == "table"
		and Evolution.Integer(row.count)
		and row.count > 0
		and (row.protected == nil or (Evolution.Integer(row.protected) and row.protected < row.count))
		and Evolution.Integer(row.level)
		and Evolution.Rows[row.level] ~= nil
end

function Evolution.Cost(level)
	local nextRow = Evolution.Rows[level + 1]
	return if nextRow then nextRow.cost else 0
end

-- count includes the retained pet. Paid spares are never available to spend.
function Evolution.Spares(row)
	return row.count - 1 - (row.protected or 0)
end

function Evolution.Ready(row)
	return Evolution.Valid(row)
		and row.level < Evolution.MaxLevel
		and Evolution.Spares(row) >= Evolution.Cost(row.level)
end

function Evolution.Health(base, level)
	return math.round(base * Evolution.Rows[level].hp)
end

function Evolution.Coefficient(base, level)
	return math.round(base * Evolution.Rows[level].damage * 100) / 100
end

function Evolution.Rate(base, level)
	return math.round(base * Evolution.Rows[level].income)
end

local function stats(pet, level, hp)
	return {
		damage = Evolution.Coefficient(pet.baseCoefficient, level),
		income = Evolution.Rate(pet.penCashPerSecond, level),
		hp = Evolution.Health(hp, level),
		scale = Evolution.Rows[level].scale,
	}
end

export type Preview = {
	species: string,
	level: number,
	nextLevel: number,
	spares: number,
	used: number,
	deficit: number,
	spend: number,
	gain: number,
	remaining: number,
	balance: number,
	after: number,
	beforeStats: { [string]: number },
	stats: { [string]: number },
	moves: { string },
	reason: string?,
	key: string,
	action: string,
}

function Evolution.Quote(pet, policy, row, balance, action, quantity, hp, moves): (Preview?, string?)
	if not pet or not policy then
		return nil, "Evolution unavailable"
	end
	if not Evolution.Valid(row) then
		return nil, "Own this pet first"
	end
	if not Evolution.Integer(balance) then
		return nil, "Invalid shard balance"
	end
	local level, spare = row.level, Evolution.Spares(row)
	local target = level + 1
	local used, missing, spend, gain = 0, 0, 0, 0
	local reason
	if action == "Recycle" then
		if not Evolution.Integer(quantity) or quantity < 1 then
			return nil, "Choose a whole quantity"
		end
		target, used = level, quantity
		gain = policy.refund * quantity
		if level ~= Evolution.MaxLevel then
			reason = "Reach max level first"
		elseif policy.refund == 0 then
			reason = "Special editions cannot be recycled"
		elseif used > spare then
			reason = "Not enough spare copies"
		elseif gain > Evolution.Limit - balance then
			reason = "Wallet full"
		end
	elseif action == "EvolveShards" or action == "Paid" then
		if level == Evolution.MaxLevel then
			return nil, "Already at max level"
		end
		if action == "EvolveShards" then
			local cost = Evolution.Cost(level)
			used = math.min(spare, cost)
			missing = cost - used
			if missing == 0 then
				return nil, "This pet has enough copies to evolve automatically"
			end
			spend = missing * policy.price
			if balance < spend then
				reason = "Need "
					.. (spend - balance)
					.. (if spend - balance == 1 then " more shard" else " more shards")
			end
		end
	else
		return nil, "Unknown evolution action"
	end
	local unlocks = {}
	for slot, required in Evolution.Unlocks do
		if required > level and required <= target then
			table.insert(unlocks, if moves and moves[slot] then moves[slot].name else "Move " .. slot)
		end
	end
	local key = table.concat({
		Evolution.Version,
		action,
		pet.id,
		level,
		row.count,
		spare,
		used,
		spend,
		gain,
		if gain ~= 0 or spend ~= 0 then balance else 0,
	}, ":")
	return {
		species = pet.id,
		level = level,
		nextLevel = target,
		spares = spare,
		used = used,
		deficit = missing,
		spend = spend,
		gain = gain,
		remaining = row.count - used,
		balance = balance,
		after = balance - spend + gain,
		action = action,
		beforeStats = stats(pet, level, hp),
		stats = stats(pet, target, hp),
		moves = unlocks,
		reason = reason,
		key = key,
	},
		reason
end

return table.freeze(Evolution)
