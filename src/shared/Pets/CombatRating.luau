-- Proposal: stationary single-target, unbuffed 30-second estimate. One guaranteed
-- contact per special. Conditional contacts, victims, procs and utility remain unpriced.
local Kits = require(script.Parent.AbilityKits)
local Tempo = require(script.Parent.AbilityTempo)
local recovery = require(script.Parent.Parent.CompanionTuning).PetRecovery
local Rating = {}
local cache = {}
local horizon = 30

function Rating.Moves(id)
	local kit = Kits.Enabled() and Kits.Get(id)
	return if kit then kit.bySlot else nil
end

local function timing(row, beat, migrated, auto)
	local spec = if migrated and row.beats then row.beats[beat] else row
	local resolved = if migrated
		then Tempo.Resolve(spec, row.slot, row.tempo)
		else {
			cooldown = row.cooldown,
			damage = row.damage,
			windup = row.delay or 0,
		}
	local move = spec.movement or row.movement
	local windup = resolved.windup
	local occupied = math.max(windup, if move then windup + (move.start or 0) + (move.duration or 0) else 0)
	local lock = if auto then occupied + recovery else math.max(0.22, occupied)
	return { value = resolved.damage, interval = resolved.cooldown, lock = lock, impact = windup + (spec.travel or 0) }
end

local function rotation(rows, level, migrated, auto)
	local basics, specials, ready = {}, {}, {}
	local n = if migrated and rows[1].beats then #rows[1].beats else 1
	local cycle, damage = 0, 0
	for i = 1, n do
		local basic = timing(rows[1], i, migrated, auto)
		basics[i] = basic
		cycle += math.max(basic.lock, basic.interval)
		damage += basic.value
	end
	for i, row in rows do
		if i > 1 and row.level <= level then
			specials[i] = timing(row, nil, migrated, auto)
			ready[i] = 0
		end
	end
	local t, basicAt, beat, total = 0, 0, 1, 0
	while t < horizon do
		local best, advantage = nil, 0
		for i = 2, 5 do
			local cast = specials[i]
			if cast and ready[i] <= t and t + cast.impact <= horizon then
				local gain = cast.value - math.max(0, t + cast.lock - math.max(t, basicAt)) * damage / cycle
				if gain > advantage then
					best, advantage = i, gain
				end
			end
		end
		if best then
			local cast = specials[best]
			total += cast.value
			ready[best] = t + cast.interval
			t += cast.lock
		elseif t < basicAt then
			t = basicAt
		else
			local basic = basics[beat]
			if t + basic.impact <= horizon then
				total += basic.value
			end
			basicAt = t + basic.interval
			t += basic.lock
			beat = beat % n + 1
		end
	end
	return total / horizon
end

function Rating.Score(pet, level, role, coefficient, version)
	local migrated = Rating.Moves(pet.Id)
	local key = table.concat({ version, pet.Id, level, role, if migrated then 1 else 0 }, "/")
	if not cache[key] then
		local rows = migrated or pet.Moves
		local score = rotation(rows, level, migrated ~= nil, true)
		if role == "Primary" then
			score += rotation(rows, level, migrated ~= nil, false)
		end
		cache[key] = score
	end
	return cache[key] * coefficient
end

return Rating
