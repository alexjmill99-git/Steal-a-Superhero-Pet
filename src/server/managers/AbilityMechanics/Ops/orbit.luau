-- Ops/orbit.luau: hook op "orbit" (S52 Orbithorn, batch 3). init calls run() at its old place in accept() and tickObject()
-- from burnTick (objects with `orbit`); cancel() still removes cast.orbitMoons.
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Workspace = game:GetService("Workspace")
local Enemies, Footprints, Geometry, Hooks, NO_CRIT, Tokens, UP, flat, host, isStudio, record, send, setHook, studioLog, summarizeHits

local function bind(ctx)
	Enemies, Footprints, Geometry, Hooks, NO_CRIT, Tokens, UP, flat, host, isStudio, record, send, setHook, studioLog, summarizeHits = ctx.Enemies, ctx.Footprints, ctx.Geometry, ctx.Hooks, ctx.NO_CRIT, ctx.Tokens, ctx.UP, ctx.flat, ctx.host, ctx.isStudio, ctx.record, ctx.send, ctx.setHook, ctx.studioLog, ctx.summarizeHits
end

-- Hook op "orbit" (S52 Orbithorn "Orbits", batch 3 registry, lead approved 1 Dec). Additive: only a kit whose hookOps
-- name `orbit` reaches it; every other kit never plants a Moon and never sets cast.orbitMoons. No hit or target cap.
--   { op = "orbit", moons = 1, rings = { 13 }, width = 5, period = 2.4, lifetime = 8, damage = 0.06, max = 6, tick = 0.1,
--     moonRadius = 1.5, kind = "Moon" }
-- At acceptance each op plants `moons` Hooks objects on the caster's hook state, starting on the cast's first damaging
-- frame (plantedAt = contactAt). Moon k rides a flat circle of radius rings[(k - 1) % #rings + 1] round the caster's
-- CURRENT floor point (the avatar's root, or PetFrame<species> for a pet), phase = the cast aim + (k - 1) / moons of a
-- turn, one revolution per `period`, alternating direction ring by ring. Every `tick` a moon strikes every enemy of its
-- zone inside the annulus [r - width/2, r + width/2] whose bearing lies in the arc the moon swept since its last tick
-- (padded by the moon and the enemy hull half-width), once per pass per moon, for cast.unit x damage (orbitTick).
-- `max` is the caster's live moon budget (it counts casts, not targets): past it the oldest moon leaves. A moon leaves,
-- without damage, when its caster changes zone or life or its pet goes down, and a moon of a cast canceled before its
-- first damaging frame never rises (cancel). Clients read abilityKit.hook.orbit = { moons = { { id, radius, width,
-- period, dir, phase, from, to, castId } ... }, max, footprints = { RING per moon at the cast's caster floor } } (every
-- live moon of that caster after this cast); a strike is a
-- CastPulse { beat = "orbit", fieldId = moon id, orbit = true, point, targets }, a departure adds orbitEnd = true.
local ORBIT_TICK, ORBIT_MAX = 0.1, 6

local function orbitList(hooks, kind, now)
	local live = Hooks.Planted(hooks, kind, now)
	table.sort(live, function(a, b)
		if a.plantedAt ~= b.plantedAt then
			return a.plantedAt < b.plantedAt
		end
		return a.id < b.id
	end)
	return live
end

local function runOrbit(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "orbit" then
			local hooks = cast.hooks
			local kind = op.kind or "Moon"
			local rings = op.rings or { op.radius or 13 }
			local count = math.max(0, math.floor(op.moons or 1))
			local aim = flat(cast.direction)
			aim = if aim.Magnitude > 1e-4 then aim.Unit else -Vector3.zAxis
			local base = math.atan2(aim.Z, aim.X)
			cast.orbitMoons = cast.orbitMoons or {}
			for k = 1, count do
				local ring = (k - 1) % #rings + 1
				local object = Hooks.Plant(hooks, {
					kind = kind,
					position = cast.casterFloor,
					lifetime = op.lifetime or 8,
					tick = op.tick or ORBIT_TICK,
					castId = cast.info.castId,
					zone = cast.info.zone,
					cast = cast,
					damage = cast.unit * (op.damage or 0.06),
					orbit = {
						owner = cast.owner,
						pet = if cast.fromPet then cast.casterKey else nil,
						radius = rings[ring],
						width = op.width or 5,
						period = op.period or 2.4,
						dir = if ring % 2 == 1 then 1 else -1,
						phase = base + (k - 1) / math.max(1, count) * math.pi * 2,
						moon = op.moonRadius or 1.5,
						zoneGeneration = cast.info.zoneGeneration,
						lifeGeneration = cast.info.lifeGeneration,
						struck = {},
					},
				}, cast.contactAt)
				table.insert(cast.orbitMoons, object)
			end
			local cap = math.max(1, op.max or ORBIT_MAX)
			local live = orbitList(hooks, kind, now)
			while #live > cap do
				Hooks.Remove(hooks, table.remove(live, 1)) -- the oldest moon leaves (clients drop moons missing from the list)
			end
			local list, footprints = {}, {}
			for _, moon in live do
				local o = moon.orbit
				table.insert(list, { id = moon.id, radius = o.radius, width = o.width, period = o.period, dir = o.dir, phase = o.phase,
					from = moon.plantedAt, to = moon.expiresAt, castId = moon.castId })
				-- Each moon's strike band at the caster's floor point this cast (it follows the caster; batch 3 H4: the gate's
				-- law 10 drawn edge and edge trial read these shapes).
				table.insert(footprints, Tokens.Describe(Tokens.Place({ token = "RING", inner = math.max(0.5, o.radius - o.width / 2), outer = o.radius + o.width / 2 },
					{ caster = cast.casterFloor }, aim)))
			end
			setHook(cast, "orbit", { moons = list, max = cap, footprints = footprints }) -- rides to clients as abilityKit.hook.orbit
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "orbit", planted = count, live = #live })
			Hooks.Publish(hooks, now)
		end
	end
end

-- A moon's tick (op "orbit"): strikes what its orbit crossed since the last tick.
local function orbitCentre(o)
	local player = o.owner
	if typeof(player) ~= "Instance" or not player.Parent then
		return nil
	end
	if o.pet then
		local frame = player:GetAttribute("PetFrame" .. o.pet)
		return if typeof(frame) == "CFrame" then frame.Position else nil
	end
	local root = Enemies.Character(player)
	return if root and root.Parent then root.Position else nil
end

-- True when `bearing` lies in the arc swept from `from` by `sweep` radians (signed), padded by `pad` radians.
local function orbitSwept(from, sweep, bearing, pad)
	local tau = math.pi * 2
	local rel = if sweep >= 0 then (bearing - from) % tau else (from - bearing) % tau
	return rel <= math.abs(sweep) + pad or rel >= tau - pad
end

local function orbitTick(state, object, at)
	local o = object.orbit
	local cast = object.cast
	local player = o.owner
	local session = host.sessions[player]
	local gone = not session or session.zoneGeneration ~= o.zoneGeneration or session.lifeGeneration ~= o.lifeGeneration
	if not gone and o.pet then
		gone = player:GetAttribute("PetDown" .. o.pet) == true or (player:GetAttribute("PetTeamSlot" .. o.pet) or 0) == 0
	end
	local centre = if gone then nil else orbitCentre(o)
	local now = Workspace:GetServerTimeNow()
	if gone then
		Hooks.Remove(state, object)
		object.tick = nil -- stops StepTicks' catch-up loop for this moon
		send(cast, "CastPulse", { castId = cast.info.castId, action = cast.info.action, ownerId = cast.info.ownerId, kit = cast.info.kit,
			point = object.position, impactAt = now, targets = {}, beat = "orbit", orbit = true, orbitEnd = true, fieldId = object.id, migrated = true })
		return
	end
	if not centre then
		o.lastAngle = nil
		return
	end
	local params = Geometry.SolidParams()
	local floor = Geometry.Floor(centre + UP * 0.5, params)
	if (centre - floor).Magnitude > 12 then
		floor = centre - UP * 3
	end
	object.position = floor
	local angle = o.phase + o.dir * math.pi * 2 * (at - object.plantedAt) / o.period
	local from = o.lastAngle or (angle - o.dir * math.pi * 2 * object.tick / o.period)
	o.lastAngle = angle
	local candidates = Enemies.Candidates(cast.owner, object.zone)
	local generations = {}
	for _, enemy in candidates do
		generations[enemy.id] = enemy.generation
	end
	local tickCast = {
		info = cast.info,
		owner = cast.owner,
		fromPet = cast.fromPet,
		target = nil,
		serial = cast.serial,
		origin = floor,
		beat = "orbit",
		releaseAt = object.plantedAt,
		damage = object.damage,
		generations = generations,
		applications = {},
		criticals = NO_CRIT,
	}
	local band = Footprints.Place({ token = "RING", inner = math.max(0.5, o.radius - o.width / 2), outer = o.radius + o.width / 2 },
		{ caster = floor }, Vector3.new(math.cos(angle), 0, math.sin(angle)), nil, params)
	local targets = {}
	for _, hit in Footprints.Query(band, candidates, params) do
		local enemy = hit.enemy
		local d = flat(enemy.hull.Position - floor)
		local pad = (o.moon + math.max(enemy.hull.Size.X, enemy.hull.Size.Z) / 2) / math.max(1, o.radius)
		local last = o.struck[enemy.id]
		if orbitSwept(from, angle - from, math.atan2(d.Z, d.X), pad) and (not last or at - last >= o.period * 0.5) then
			o.struck[enemy.id] = at
			local result = host.apply(tickCast, now, enemy, hit.point)
			if result then
				result.orbit = true
				table.insert(targets, result)
			end
		end
	end
	object.ticks = (object.ticks or 0) + 1
	if #targets > 0 then
		send(cast, "CastPulse", { castId = cast.info.castId, action = cast.info.action, ownerId = cast.info.ownerId, kit = cast.info.kit,
			point = floor + Vector3.new(math.cos(angle), 0, math.sin(angle)) * o.radius, impactAt = now, targets = targets,
			beat = "orbit", orbit = true, fieldId = object.id, migrated = true })
	end
	if isStudio and #targets > 0 then
		record(studioLog, { kind = "OrbitTick", castId = cast.info.castId, moon = object.id, tick = object.ticks, at = at, strikes = summarizeHits(targets) }, 400) -- `strikes`, not `hits`: gate logFor picks the first castId entry with hits
	end
end

return {
	name = "orbit",
	bind = bind,
	run = runOrbit, -- accept(): plants the moons
	tickObject = orbitTick, -- burnTick: a moon's tick
}
