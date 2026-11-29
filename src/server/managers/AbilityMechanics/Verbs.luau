-- The eight verbs for migrated casts, plus the boss rule. Design: pet-ability-overhaul.md "Mechanics"
-- (owner-approved 28 Nov; numbers are starting values for tuning).
--   Launch  rise 8–20 studs, fall in 0.6–1.0 s          Pull  slide up to 14 studs to a point over 0.4 s
--   Push    slide up to 18 studs along the hit direction  Slow  40% slower movement and wind-ups for 3 s
--   Freeze / Stun  stop acting 1.2–2 s                    Mark  a tag a later move detonates, one per target
--   Burn    a field ticking for 3–5 s                     Guard caster and nearby pets take reduced damage
-- Bosses and guardians ignore displacement, Freeze and Stun; they Flinch, and Stagger (wind-up delayed
-- 0.3 s) at most once per 8 s.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Events = require(ReplicatedStorage.Shared.Pets.AbilityEvents)
local Geometry = require(script.Parent.Parent.BatCombatGeometry)
local Enemies = require(script.Parent.Parent.EnemyService)
local Footprints = require(script.Parent.Footprints)
local Hooks = require(script.Parent.Hooks)

local Verbs = {}

-- Clamp ranges. owner: the design ranges; proposal where tagged.
Verbs.LIMITS = table.freeze({
	Launch = { height = { 8, 20 }, duration = { 0.6, 1.0 } },
	Pull = { distance = { 0, 14 }, duration = { 0.4, 0.4 } },
	Push = { distance = { 0, 18 }, duration = { 0.35, 0.35 } }, -- proposal: 0.35 s slide
	Slow = { duration = { 3, 3 } },
	Freeze = { duration = { 1.2, 2 } },
	Stun = { duration = { 1.2, 2 } },
	Mark = { lifetime = { 1, 12 } }, -- proposal
	Burn = { duration = { 3, 5 }, tick = { 0.25, 1 } }, -- proposal: tick interval
	Guard = { duration = { 0.5, 3 }, radius = { 0, 30 } }, -- proposal: "briefly"
})
Verbs.PULL_STOP = 2.5 -- proposal: pulled enemies stop this far from the point
Verbs.FLINCH = 0.25 -- proposal: presentation length of a boss flinch
-- derived: Guard reuses the encounter's existing 30% guard (EnemyService PrismGuardUntil/PetGuardUntil).
Verbs.GUARD_FACTOR = 0.70
-- CHAIN delivery (pet-ability-overhaul.md "Delivery archetypes": arcs jump between enemies, with a
-- 10-radius blast at each node). design: radius 10; proposal: jump range and the delay per jump.
Verbs.CHAIN_RADIUS = 10
Verbs.CHAIN_RANGE = 20
Verbs.CHAIN_DELAY = 0.12

function Verbs.Clamp(verb, key, value)
	local limits = Verbs.LIMITS[verb]
	local range = limits and limits[key]
	if not range then
		return value
	end
	if value == nil then
		return range[2]
	end
	return math.clamp(value, range[1], range[2])
end

-- Verbs that act on the caster side or the ground rather than on each enemy hit.
function Verbs.IsCasterSide(spec)
	return spec.verb == "Guard" or spec.verb == "Burn" or (spec.verb == "Mark" and spec.ground == true)
end

local function floorOf(enemy)
	return Geometry.Floor(enemy.root.Position, Geometry.SolidParams())
end

-- Applies enemy-side verbs to the enemies a part hit. Returns { [verb] = targets } in a stable order
-- (an array of { verb, targets }).
function Verbs.OnHits(ctx, specs, hits, now)
	local groups, order = {}, {}
	local function add(verb, target)
		local list = groups[verb]
		if not list then
			list = {}
			groups[verb] = list
			table.insert(order, verb)
		end
		table.insert(list, target)
	end
	local flinched = {}
	for _, spec in specs do
		local verb = spec.verb
		if not Verbs.IsCasterSide(spec) then
			for _, hit in hits do
				local enemy = hit.enemy
				local generation = ctx.generations[enemy.id]
				if enemy.hp > 0 and enemy.generation == generation and not enemy.respawnAt then
					local from = floorOf(enemy)
					if enemy.guardian and Events.BossImmune[verb] then
						if not flinched[enemy] then
							flinched[enemy] = true
							add("Flinch", Events.VerbTarget(enemy.id, true, from, from, 0, Verbs.FLINCH, { cause = verb }))
							local stagger = Enemies.Stagger(enemy, generation, now)
							if stagger then
								add("Stagger", Events.VerbTarget(enemy.id, true, from, from, 0, Enemies.STAGGER_DELAY, {
									delayed = stagger.delayed,
									nextAt = stagger.nextAt,
								}))
							end
						end
					elseif verb == "Launch" then
						local height = Verbs.Clamp("Launch", "height", spec.height)
						local duration = Verbs.Clamp("Launch", "duration", spec.duration)
						local r = Enemies.Displace(enemy, generation, { kind = "Launch", to = from, height = height, duration = duration }, now)
						if r then
							add("Launch", Events.VerbTarget(enemy.id, false, r.from, r.to, r.height, r.duration))
						end
					elseif verb == "Push" then
						local distance = Verbs.Clamp("Push", "distance", spec.distance)
						local direction = Footprints.PushDirection(ctx.footprint, from)
						local r = Enemies.Displace(enemy, generation, {
							kind = "Push",
							to = from + direction * distance,
							duration = Verbs.Clamp("Push", "duration", spec.duration),
						}, now)
						if r then
							add("Push", Events.VerbTarget(enemy.id, false, r.from, r.to, 0, r.duration, { clipped = r.clipped }))
						end
					elseif verb == "Pull" then
						local point = Footprints.PullPoint(ctx.footprint)
						local offset = Vector3.new(point.X - from.X, 0, point.Z - from.Z)
						local distance = math.min(Verbs.Clamp("Pull", "distance", spec.distance), math.max(0, offset.Magnitude - Verbs.PULL_STOP))
						local to = if offset.Magnitude > 1e-3 then from + offset.Unit * distance else from
						local r = Enemies.Displace(enemy, generation, {
							kind = "Pull",
							to = to,
							duration = Verbs.Clamp("Pull", "duration", spec.duration),
						}, now)
						if r then
							add("Pull", Events.VerbTarget(enemy.id, false, r.from, r.to, 0, r.duration, { clipped = r.clipped }))
						end
					elseif verb == "Slow" then
						local r = Enemies.Slow(enemy, generation, Verbs.Clamp("Slow", "duration", spec.duration), now)
						if r then
							add("Slow", Events.VerbTarget(enemy.id, enemy.guardian, from, from, 0, r.untilAt - now, { stretched = r.stretched }))
						end
					elseif verb == "Freeze" or verb == "Stun" then
						local r = Enemies.Stun(enemy, generation, Verbs.Clamp(verb, "duration", spec.duration), now, verb)
						if r then
							add(verb, Events.VerbTarget(enemy.id, false, from, from, 0, r.untilAt - now))
						end
					elseif verb == "Mark" then
						local lifetime = Verbs.Clamp("Mark", "lifetime", spec.lifetime)
						local replaced = Hooks.Mark(ctx.hooks, enemy, generation, { castId = ctx.castId, kit = ctx.kitId }, lifetime, now)
						add("Mark", Events.VerbTarget(enemy.id, enemy.guardian, from, from, 0, lifetime, { phase = "apply", replaced = replaced }))
					end
				end
			end
		end
	end
	local out = {}
	for _, verb in order do
		table.insert(out, { verb = verb, targets = groups[verb] })
	end
	return out
end

-- Guard: the caster and team pets within `radius` of it take the encounter's guard reduction until
-- now + duration. caster = { player, character?, species?, position }. Returns the ally targets.
function Verbs.Guard(spec, caster, team, now)
	local duration = Verbs.Clamp("Guard", "duration", spec.duration)
	local radius = Verbs.Clamp("Guard", "radius", spec.radius)
	local untilAt = now + duration
	local player = caster.player
	local allies = {}
	local function extend(holder, key)
		holder:SetAttribute(key, math.max(holder:GetAttribute(key) or 0, untilAt))
	end
	if caster.character then
		extend(caster.character, "PrismGuardUntil")
		table.insert(allies, Events.VerbTarget(nil, false, caster.position, caster.position, 0, duration, { ally = "avatar", userId = player.UserId }))
	end
	for _, species in team do
		local frame = player:GetAttribute("PetFrame" .. species)
		local isCaster = species == caster.species
		if isCaster or (frame and (Vector3.new(frame.X, 0, frame.Z) - Vector3.new(caster.position.X, 0, caster.position.Z)).Magnitude <= radius) then
			extend(player, "PetGuardUntil" .. species)
			local at = if frame then frame.Position else caster.position
			table.insert(allies, Events.VerbTarget(nil, false, at, at, 0, duration, { ally = species, userId = player.UserId }))
		end
	end
	return allies, untilAt
end

return Verbs
