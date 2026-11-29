-- Per-caster hook state: counters, marks and planted objects with lifetimes. Each species' kit uses it
-- for its one linking rule (pet-ability-overhaul.md, "Kit hook"). A caster is the avatar or one team pet
-- of one player; each keeps its own state. The Mark verb stores its tags here (at most one per target per
-- caster) and Burn fields are planted objects that tick.
local HttpService = game:GetService("HttpService")

local Hooks = {}

local states = {} -- [player] = { [casterKey] = state }

local function new(player, casterKey)
	return { player = player, key = casterKey, counters = {}, marks = {}, ground = nil, planted = {}, serial = 0 }
end

function Hooks.For(player, casterKey)
	local byPlayer = states[player]
	if not byPlayer then
		byPlayer = {}
		states[player] = byPlayer
	end
	local state = byPlayer[casterKey]
	if not state then
		state = new(player, casterKey)
		byPlayer[casterKey] = state
	end
	return state
end

function Hooks.Clear(player)
	states[player] = nil
end

-- ── Counters ─────────────────────────────────────────────────────────────────────────────────────
-- rule: { max?, lifetime? } from the kit's hook.counters; lifetime empties the counter that long after
-- its last gain.
function Hooks.Value(state, name, now)
	local counter = state.counters[name]
	if not counter then
		return 0
	end
	if counter.expiresAt and now >= counter.expiresAt then
		state.counters[name] = nil
		return 0
	end
	return counter.value
end

function Hooks.Add(state, name, amount, rule, now)
	local value = Hooks.Value(state, name, now) + amount
	if rule and rule.max then
		value = math.min(value, rule.max)
	end
	value = math.max(0, value)
	state.counters[name] = { value = value, expiresAt = if rule and rule.lifetime then now + rule.lifetime else nil }
	return value
end

function Hooks.Take(state, name, now)
	local value = Hooks.Value(state, name, now)
	state.counters[name] = nil
	return value
end

-- ── Marks on enemies (at most one per target) and one ground mark ─────────────────────────────────
function Hooks.Mark(state, enemy, generation, data, lifetime, now)
	local replaced = state.marks[enemy.id] ~= nil
	state.marks[enemy.id] = { enemy = enemy, generation = generation, data = data, placedAt = now, expiresAt = now + lifetime }
	return replaced
end

local function liveMark(mark, now)
	local enemy = mark.enemy
	return now < mark.expiresAt and enemy.hp > 0 and enemy.generation == mark.generation and not enemy.respawnAt
end

function Hooks.Marks(state, now)
	local list = {}
	for id, mark in state.marks do
		if liveMark(mark, now) then
			table.insert(list, mark)
		else
			state.marks[id] = nil
		end
	end
	table.sort(list, function(a, b)
		return a.enemy.id < b.enemy.id
	end)
	return list
end

-- Removes and returns the live marks the predicate accepts.
function Hooks.TakeMarks(state, predicate, now)
	local taken = {}
	for _, mark in Hooks.Marks(state, now) do
		if not predicate or predicate(mark) then
			state.marks[mark.enemy.id] = nil
			table.insert(taken, mark)
		end
	end
	return taken
end

function Hooks.MarkGround(state, position, radius, data, lifetime, now)
	local replaced = state.ground ~= nil and now < state.ground.expiresAt
	state.ground = { position = position, radius = radius, data = data, placedAt = now, expiresAt = now + lifetime }
	return replaced
end

function Hooks.TakeGround(state, now)
	local ground = state.ground
	state.ground = nil
	if ground and now < ground.expiresAt then
		return ground
	end
	return nil
end

-- ── Planted objects ──────────────────────────────────────────────────────────────────────────────
-- object: { kind, position, footprint?, lifetime, tick?, data? }. Returns it with id, plantedAt, expiresAt
-- and nextTickAt. A ticking object is stepped by the mechanics service until it expires.
function Hooks.Plant(state, object, now)
	state.serial += 1
	object.id = state.key .. ":" .. state.serial
	object.plantedAt = now
	object.expiresAt = now + object.lifetime
	if object.tick then
		object.nextTickAt = now + object.tick
	end
	table.insert(state.planted, object)
	return object
end

function Hooks.Planted(state, kind, now)
	local list = {}
	for index = #state.planted, 1, -1 do
		local object = state.planted[index]
		if now >= object.expiresAt then
			table.remove(state.planted, index)
		elseif not kind or object.kind == kind then
			table.insert(list, 1, object)
		end
	end
	return list
end

function Hooks.Remove(state, object)
	local index = table.find(state.planted, object)
	if index then
		table.remove(state.planted, index)
	end
end

-- Calls fn(state, object) for every live ticking object whose next tick is due, once per due tick.
function Hooks.StepTicks(now, fn)
	for _, byPlayer in states do
		for _, state in byPlayer do
			for _, object in Hooks.Planted(state, nil, now) do
				while object.tick and object.nextTickAt and object.nextTickAt <= now and object.nextTickAt <= object.expiresAt + 1e-6 do
					local at = object.nextTickAt
					object.nextTickAt += object.tick
					fn(state, object, at)
				end
			end
		end
	end
end

-- Client-readable summary, published on the player as AbilityHook<casterKey>.
function Hooks.Snapshot(state, now)
	local counters = {}
	for name in state.counters do
		counters[name] = Hooks.Value(state, name, now)
	end
	local planted = {}
	for _, object in Hooks.Planted(state, nil, now) do
		planted[object.kind] = (planted[object.kind] or 0) + 1
	end
	return {
		counters = counters,
		marks = #Hooks.Marks(state, now),
		ground = state.ground ~= nil and now < state.ground.expiresAt,
		planted = planted,
	}
end

function Hooks.Publish(state, now)
	local player = state.player
	if typeof(player) == "Instance" and player.Parent then
		player:SetAttribute("AbilityHook" .. state.key, HttpService:JSONEncode(Hooks.Snapshot(state, now)))
	end
end

return Hooks
