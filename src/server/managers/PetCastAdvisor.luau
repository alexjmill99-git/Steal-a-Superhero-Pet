-- Difficulty-aware autonomous pet ability selection.
-- Prevents equipped pets from dumping long-cooldown specials/ultimates onto weak or nearly-dead
-- enemies by estimating each move's damage against the target's remaining HP (minus already in-flight
-- pet damage) and the active team's basic-attack output on that target.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Tempo = require(script.Parent.AbilityMechanics.Tempo)

local Advisor = {}
local isStudio = RunService:IsStudio()

-- Tuning constants:
-- BASIC_COOLDOWN_MAX: abilities at or below this effective cooldown (M1) are always allowed.
-- SWINGS_PER_COOLDOWN_SEC: minimum team M1 swings an enemy must survive per second of cooldown
--   before a pet commits that cooldown (F ~7.8s -> 2.5 swings, R ~11.8s -> 3.5, E ~18s -> 5.4,
--   Q ~30-42s -> 9.0-12.6 swings).
local BASIC_COOLDOWN_MAX = 2.0
local MIN_SPECIAL_SWINGS = 2.5
local SWINGS_PER_COOLDOWN_SEC = 0.30
local HEAVY_COOLDOWN_MIN = 15.0
local ULT_COOLDOWN_MIN = 22.0

-- In-flight pet casts targeting an enemy: castId -> { enemyId, generation, damage, expiresAt }.
local pending = {}
local lastDecisions = {} -- Studio-only diagnostic snapshot keyed by petId

local function prunePending(now)
	for castId, entry in pending do
		if now >= entry.expiresAt or entry.damage <= 0 then
			pending[castId] = nil
		end
	end
end

function Advisor.TrackCast(castId, enemy, damage, expiresAt)
	if not castId or not enemy or type(damage) ~= "number" or damage <= 0 then
		return
	end
	pending[castId] = {
		enemyId = enemy.id,
		generation = enemy.generation,
		damage = damage,
		expiresAt = expiresAt,
	}
end

function Advisor.RecordHit(castId, enemy, damage)
	local entry = pending[castId]
	if not entry or not enemy then
		return
	end
	if entry.enemyId == enemy.id and entry.generation == enemy.generation then
		entry.damage = math.max(0, entry.damage - (damage or 0))
		if entry.damage <= 0 then
			pending[castId] = nil
		end
	end
end

function Advisor.ClearCast(castId)
	if castId then
		pending[castId] = nil
	end
end

function Advisor.PendingDamage(enemy, now)
	if not enemy then
		return 0
	end
	prunePending(now)
	local total = 0
	for _, entry in pending do
		if entry.enemyId == enemy.id and entry.generation == enemy.generation then
			total += entry.damage
		end
	end
	return total
end

function Advisor.PetUnitDamage(player, speciesId)
	local level = player:GetAttribute("PetLevel" .. speciesId) or 1
	local power = player:GetAttribute("BatPower") or 0
	local coefficient = if Starters.ById[speciesId] then Starters.Coefficient(speciesId, level) else 1
	local mult = player:GetAttribute("BatDamageMultiplier") or 1
	return (3 + power / 90) * coefficient * mult
end

function Advisor.LegacyMoveDamage(player, speciesId, move)
	local single = Advisor.PetUnitDamage(player, speciesId) * (move.damage or 1)
	if type(move.beats) == "table" and #move.beats > 0 then
		return single * #move.beats
	end
	if type(move.sweeps) == "table" and #move.sweeps > 0 then
		local distinct, count = {}, 0
		for index, sweep in move.sweeps do
			local key = sweep.beat or index
			if not distinct[key] then
				distinct[key] = true
				count += 1
			end
		end
		return single * math.max(1, count)
	end
	return single
end

function Advisor.MigratedRowDamage(player, speciesId, row, spec)
	local unit = Advisor.PetUnitDamage(player, speciesId)
	if row.slot == "M1" and not spec and type(row.beats) == "table" and #row.beats > 0 then
		local sum = 0
		for _, beat in row.beats do
			sum += Tempo.Resolve(beat, "M1", row.tempo).damage
		end
		return unit * (sum / #row.beats)
	end
	local resolved = Tempo.Resolve(spec or row, row.slot, row.tempo)
	return unit * resolved.damage
end

function Advisor.PetM1Damage(player, speciesId, kit)
	if kit and kit.bySlot and kit.bySlot[1] then
		return Advisor.MigratedRowDamage(player, speciesId, kit.bySlot[1], nil)
	end
	local starter = Starters.Get(speciesId)
	local move = starter and starter.Moves and starter.Moves[1]
	return if move then Advisor.LegacyMoveDamage(player, speciesId, move) else Advisor.PetUnitDamage(player, speciesId)
end

-- Combined single-swing M1 damage of all active pets currently targeting `target`.
function Advisor.TeamM1Damage(player, state, target, kitForSpecies)
	if not state or not state.pets or not target then
		return 0
	end
	local total = 0
	for id, other in state.pets do
		if other.target == target and not player:GetAttribute("PetDown" .. id) then
			local kit = if kitForSpecies then kitForSpecies(player, id) else nil
			total += Advisor.PetM1Damage(player, id, kit)
		end
	end
	return total
end

local function isBasic(entry)
	return entry.slot == 1 or entry.cooldown <= BASIC_COOLDOWN_MAX
end

-- Selects the strongest move justified by the target's remaining HP and difficulty, or nil.
-- opts = { petId, target, now, ownM1Damage, teamM1Damage, moves = { { item, slot, damage, cooldown, ready, inRange } } }
function Advisor.Select(opts)
	local target = opts.target
	if not target or target.hp <= 0 then
		return nil
	end
	local now = opts.now
	local pendingDmg = Advisor.PendingDamage(target, now)
	local remainingHp = math.max(0, target.hp - pendingDmg)
	local ownM1 = math.max(1, opts.ownM1Damage or 1)
	local teamM1 = math.max(ownM1, opts.teamM1Damage or ownM1)

	local sorted = table.clone(opts.moves)
	table.sort(sorted, function(a, b)
		if a.cooldown ~= b.cooldown then
			return a.cooldown < b.cooldown
		end
		if a.damage ~= b.damage then
			return a.damage < b.damage
		end
		return a.slot < b.slot
	end)

	local cheaperUnlockedDmg = 0
	local cheaperReadyDmg = 0
	local chosen = nil
	local debugEntries = if isStudio then {} else nil

	for _, entry in sorted do
		local basic = isBasic(entry)
		local eligible = false
		local reason = "ok"

		if not entry.ready then
			reason = "cooldown"
		elseif not entry.inRange then
			reason = "range"
		elseif basic then
			eligible = true
		elseif remainingHp <= 0 then
			reason = "lethalPending"
		else
			local minSwings = math.max(MIN_SPECIAL_SWINGS, entry.cooldown * SWINGS_PER_COOLDOWN_SEC)
			local swingHpNeeded = teamM1 * minSwings
			if remainingHp <= swingHpNeeded then
				reason = "lowHpForCooldown"
			elseif cheaperReadyDmg > 0 and cheaperReadyDmg + teamM1 >= remainingHp then
				reason = "cheaperReadySufficient"
			elseif entry.slot == 5 or entry.cooldown >= ULT_COOLDOWN_MIN then
				-- Ultimates require an enemy that genuinely survives the pet's cheaper rotation.
				if remainingHp <= cheaperUnlockedDmg + teamM1 * 3 then
					reason = "noFullRotationNeeded"
				elseif remainingHp <= entry.damage * 1.25 then
					reason = "ultOverkill"
				else
					eligible = true
				end
			elseif entry.cooldown >= HEAVY_COOLDOWN_MIN then
				if remainingHp <= cheaperUnlockedDmg + teamM1 * 2 then
					reason = "cheaperKitSufficient"
				elseif remainingHp <= entry.damage * 0.85 then
					reason = "heavyOverkill"
				else
					eligible = true
				end
			else
				if remainingHp <= entry.damage * 0.65 then
					reason = "specialOverkill"
				else
					eligible = true
				end
			end
		end

		if eligible then
			if not chosen or entry.damage > chosen.damage or (entry.damage == chosen.damage and entry.cooldown > chosen.cooldown) then
				chosen = entry
			end
		end

		if debugEntries then
			table.insert(debugEntries, {
				slot = entry.slot,
				damage = math.floor(entry.damage * 10 + 0.5) / 10,
				cooldown = math.floor(entry.cooldown * 10 + 0.5) / 10,
				eligible = eligible,
				reason = reason,
			})
		end

		if not basic then
			cheaperUnlockedDmg += entry.damage
			if entry.ready and entry.inRange then
				cheaperReadyDmg += entry.damage
			end
		end
	end

	if debugEntries and opts.petId then
		lastDecisions[opts.petId] = {
			at = now,
			enemyId = target.id,
			hp = target.hp,
			pending = math.floor(pendingDmg * 10 + 0.5) / 10,
			remainingHp = math.floor(remainingHp * 10 + 0.5) / 10,
			ownM1 = math.floor(ownM1 * 10 + 0.5) / 10,
			teamM1 = math.floor(teamM1 * 10 + 0.5) / 10,
			chosenSlot = chosen and chosen.slot or nil,
			entries = debugEntries,
		}
	end

	return chosen and chosen.item or nil
end

function Advisor.Debug(petId)
	if petId then
		return lastDecisions[petId]
	end
	return table.clone(lastDecisions)
end

return Advisor
