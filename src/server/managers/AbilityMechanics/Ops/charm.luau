-- Ops/charm.luau: hook op "charm" (S51 Crownfang, batch 3). init calls run() at its old place in accept() and tickObject()
-- from burnTick (objects with `charm`); the charm hits go through the part seam.
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Workspace = game:GetService("Workspace")
local Enemies, Events, Footprints, Geometry, Hooks, NO_CRIT, Tokens, applyDamage, emitVerb, host, isStudio, pulse, record, send, setHook, studioLog, summarizeHits

local function bind(ctx)
	Enemies, Events, Footprints, Geometry, Hooks, NO_CRIT, Tokens, applyDamage, emitVerb, host, isStudio, pulse, record, send, setHook, studioLog, summarizeHits = ctx.Enemies, ctx.Events, ctx.Footprints, ctx.Geometry, ctx.Hooks, ctx.NO_CRIT, ctx.Tokens, ctx.applyDamage, ctx.emitVerb, ctx.host, ctx.isStudio, ctx.pulse, ctx.record, ctx.send, ctx.setHook, ctx.studioLog, ctx.summarizeHits
end

-- S51 charm (batch 3, H4): the charm's strikes land up to `radius` from a charmed enemy, so beyond the cast's own
-- parts. At acceptance a cast carrying a `charm` op publishes abilityKit.hook.charm = { radius, footprints } (the
-- footprints of the parts the op runs on; a strike can reach `radius` past them), for clients and the gate fixtures.
-- Inert for any kit without the op.
local function runCharmAccept(cast, ops)
	local radius, footprints = 0, {}
	for _, op in ops or {} do
		if op.op == "charm" then
			radius = math.max(radius, op.radius or 10)
			for _, part in cast.parts do
				if op.part == nil or op.part == part.index then
					table.insert(footprints, Tokens.Describe(part.footprint))
				end
			end
		end
	end
	if #footprints > 0 then
		setHook(cast, "charm", { radius = radius, footprints = footprints }) -- rides to clients as abilityKit.hook.charm
	end
end

-- Hook op "charm" (S51 Crownfang, Hypnosis; batch 3 registry, approved by the batch 3 lead 1 Dec; numbers proposal):
--   { op = "charm", part = n?, duration, every?, radius?, share?, burst? }
-- On the part it runs on (every damaging part, or MULTI part n), every non-guardian enemy the part hit is Charmed:
-- a Mark on the caster's hook state (data { castId, kit, charm = true }, lifetime `duration`), the same Mark that
-- markBonus reads, and held still by Enemies.Stun (re-applied on each tick; without `every`, held for `duration`).
-- With `every`, one ticking "Charm" object (lifetime `duration`, the caster's zone recorded at planting) makes every
-- live charm of this cast strike every other enemy of that zone within `radius` (default 10) of it, once each
-- `every` s, for fullDamage x `share` (no cap: an enemy beside three charmed enemies takes three strikes). With
-- `burst`, every live charm of this cast strikes once, now, and no charm is placed. Strikes bypass markBonus, so a
-- charmed enemy struck by another keeps its charm. Breaking: a kit carrying { op = "markBonus", factor = 2,
-- consume = true } doubles its next hit on a charmed enemy and consumes the Mark, which ends that enemy's strikes
-- (logged as { op = "charm", broken }). Guardians are never charmed (the part's own verbs give them Flinch). Events:
-- the charm is a Mark CastVerb (phase "apply", charm = true); each strike round is a CastPulse beat "charm" with
-- `strikes` = { { source, from, hits = { ids } } }. Inert for any kit without the op.
local CHARM_RADIUS = 10 -- proposal: the jinx radius (S35)

local function charmMarks(state, castId, now)
	local list = {}
	for _, mark in Hooks.Marks(state, now) do
		if type(mark.data) == "table" and mark.data.charm and mark.data.castId == castId then
			table.insert(list, mark)
		end
	end
	return list
end

-- One strike round: each live charm in `zoneSet` hits every other candidate within `radius` of it.
-- apply(enemy, point) deals the damage and returns the result. Returns results, strikes.
local function charmStrikes(marks, candidates, zoneSet, radius, y, direction, params, apply)
	local results, strikes = {}, {}
	for _, mark in marks do
		local source = mark.enemy
		if zoneSet[source] then
			local centre = source.root.Position
			local fp = Tokens.Place({ token = "D-S" }, { caster = Vector3.new(centre.X, y, centre.Z) }, direction)
			fp.radius = radius
			local hit = {}
			for _, found in Footprints.Query(fp, candidates, params) do
				if found.enemy ~= source then
					local result = apply(found.enemy, found.point)
					if result then
						result.charmed = true
						table.insert(results, result)
						table.insert(hit, found.enemy.id)
					end
				end
			end
			table.insert(strikes, { source = source.id, from = centre, hits = hit })
		end
	end
	return results, strikes
end

local function charmHits(cast, part, op, partResults, now, params)
	local castId = cast.info.castId
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	local zoneSet = {}
	for _, enemy in candidates do
		zoneSet[enemy] = true
	end
	cast.hookLog = cast.hookLog or {}
	local radius = op.radius or CHARM_RADIUS
	if op.burst then
		local marks = charmMarks(cast.hooks, castId, now)
		local saved = cast.markBonus
		cast.markBonus = nil -- strikes never break a charm
		local results, strikes = charmStrikes(marks, candidates, zoneSet, radius, part.footprint.origin.Y, cast.direction, params, function(enemy, point)
			return applyDamage(cast, now, enemy, point, cast.fullDamage * (op.share or 0.2), "charmed")
		end)
		cast.markBonus = saved
		for _, result in results do
			table.insert(partResults, result)
		end
		table.insert(cast.hookLog, { op = "charm", burst = #marks, hits = #results })
		if #marks > 0 then
			pulse(cast, part, now, part.footprint.origin, results, { charm = true, strikes = strikes })
		end
		return #marks > 0
	end
	local byId = {}
	for _, enemy in candidates do
		byId[enemy.id] = enemy
	end
	local duration = op.duration or 3
	local hold = if op.every then op.every + 0.15 else duration
	local targets, seen, count = {}, {}, 0
	for _, result in partResults do
		local enemy = byId[result.enemyId]
		if enemy and not seen[enemy] and not enemy.guardian and enemy.hp > 0 then
			seen[enemy] = true
			local generation = cast.generations[enemy.id] or enemy.generation
			local replaced = Hooks.Mark(cast.hooks, enemy, generation, { castId = castId, kit = cast.kitId, charm = true }, duration, now)
			Enemies.Stun(enemy, generation, hold, now, "Stun")
			count += 1
			local at = enemy.root.Position
			table.insert(targets, Events.VerbTarget(enemy.id, false, at, at, 0, duration, { phase = "apply", charm = true, replaced = replaced }))
		end
	end
	if count == 0 then
		return false
	end
	emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	local object
	if op.every then
		local generations = {}
		for _, enemy in candidates do
			generations[enemy.id] = enemy.generation
		end
		object = Hooks.Plant(cast.hooks, {
			kind = "Charm",
			position = part.footprint.origin,
			lifetime = duration,
			tick = op.every,
			cast = cast,
			zone = cast.info.zone,
			generations = generations,
			charm = { castId = castId, radius = radius, every = op.every, damage = cast.fullDamage * (op.share or 0.2) },
		}, now)
	end
	table.insert(cast.hookLog, { op = "charm", charmed = count, duration = duration, field = object and object.id })
	return true
end

-- A charm field's tick (op "charm" with `every`): every live charm of its cast strikes its neighbours once.
local function charmTick(state, object, at)
	local cast = object.cast
	local charm = object.charm
	local now = Workspace:GetServerTimeNow()
	local marks = charmMarks(state, charm.castId, now)
	if #marks == 0 then
		object.expiresAt = math.min(object.expiresAt, at) -- every charm broken or gone: the field ends
		return
	end
	local candidates = Enemies.Candidates(cast.owner, object.zone, object.generations) -- the zone recorded at planting
	local zoneSet = {}
	for _, enemy in candidates do
		zoneSet[enemy] = true
	end
	for _, mark in marks do
		if zoneSet[mark.enemy] then
			Enemies.Stun(mark.enemy, mark.generation, charm.every + 0.15, now, "Stun")
		end
	end
	local tickCast = {
		info = cast.info,
		owner = cast.owner,
		fromPet = cast.fromPet,
		target = nil,
		serial = cast.serial,
		origin = object.position,
		beat = "charm",
		releaseAt = object.plantedAt,
		damage = charm.damage,
		generations = object.generations,
		applications = {},
		criticals = NO_CRIT,
	}
	local results, strikes = charmStrikes(marks, candidates, zoneSet, charm.radius, object.position.Y, cast.direction, Geometry.SolidParams(), function(enemy, point)
		return host.apply(tickCast, now, enemy, point)
	end)
	object.ticks = (object.ticks or 0) + 1
	send(cast, "CastPulse", {
		castId = cast.info.castId,
		action = cast.info.action,
		ownerId = cast.info.ownerId,
		kit = cast.info.kit,
		point = object.position,
		impactAt = now,
		targets = results,
		beat = "charm",
		charm = true,
		strikes = strikes,
		fieldId = object.id,
		migrated = true,
	})
	if isStudio then
		record(studioLog, { kind = "CharmTick", castId = cast.info.castId, field = object.id, tick = object.ticks, at = at, sources = #marks, hits = summarizeHits(results) }, 400)
	end
end

return {
	name = "charm",
	bind = bind,
	run = runCharmAccept, -- accept(): abilityKit.hook.charm
	tickObject = charmTick, -- burnTick: a charm field's tick
	part = function(_ctx, cast, part, op, partResults, now, params)
		return charmHits(cast, part, op, partResults, now, params)
	end,
}
