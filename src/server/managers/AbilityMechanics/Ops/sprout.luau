--!nonstrict
-- Hook op "sprout" (S23 Cloudseed, "Growth"; batch 4 registry row `field` + `grow`, owner S23, approved by the batch 4
-- lead 2 Dec 09:50). The registry's working name was `grow`, but init already handles `grow` (S49's acceptance op), so
-- this module is named `sprout`. Numbers are proposals: S23 batch 4.
--
-- Kit line: "Its seeds sprout wherever they land and keep growing for 6 s. Bigger plants hit harder."
--   { op = "sprout", at = "origin" | "lane" | "ring" | "fan", count = n, ringRadius?, arc? (fan, degrees), reach? (fan, 0..1),
--     radius = 6, lifetime = 6, every = 0.5, share = 0.04, from = 0.25, to = 1.0, part = n? }
-- accept: for every part of the cast (or only MULTI part `part`), the sprout points are computed from the part's placed
--   footprint: "origin" = the footprint origin (a disc's centre), "lane" = `count` points evenly along the lane or path
--   spine, "ring" = `count` points on a circle of `ringRadius` round the footprint centre, "fan" = `count` points on an
--   arc across the fan at `reach` x its radius. Each point is floor-snapped. The plan rides to clients on CastAccepted as
--   abilityKit.hook.sprout = { lifetime, every, from, to, plants = { { part, position, radius, key } }, footprints =
--   { Tokens.Describe(disc) per sprout } } (H4: the gate sees every disc a sprout strikes from).
-- part: at that part's contact every planned sprout of the part is planted as its own object (kind "Sprout",
--   Hooks.Plant, tick = every, lifetime), with the cast's zone and enemy generations; one CastPulse beat = "sprout",
--   sprouts = { { id, key, position, radius, plantedAt, expiresAt } } tells clients the exact planting time.
-- tick ("Sprout"): every `every` s each sprout strikes every enemy of its zone inside its disc (no target or hit cap;
--   overlapping sprouts each strike) for cast.unit * share * g, where g = from + (to - from) * age / lifetime: the
--   plant grows for its whole life, so an older (bigger) plant hits harder. A CastPulse beat = "sprout" carries the
--   growth and the hits. When the caster has left the sprout's zone, the sprout strikes nothing and expires at once.
-- Live budget (lead condition 2, S52's moon budget precedent; not a hit cap): at most MAX_LIVE sprouts per caster
--   (casterKey); planting past it expires the oldest first (their clients get the expiry in the next pulse).
-- Inert unless a row names the op: no init edit, no tail, no taken.

local Workspace = game:GetService("Workspace")

local MAX_LIVE = 30 -- proposal: per caster; an M1 string at ~0.7 s per beat keeps about 9 alive, a full rotation about 30
local KIND = "Sprout"

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

-- The sprout points of one placed part footprint.
local function pointsOf(op, fp)
	local points = {}
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local at = op.at or "origin"
	local count = math.max(1, op.count or 1)
	if at == "lane" then
		local length = fp.length or 0
		for i = 1, count do
			table.insert(points, fp.origin + dir * (length * (i - 0.5) / count))
		end
	elseif at == "ring" then
		local centre = fp.origin
		if fp.kind == "lane" or fp.kind == "path" then
			centre = fp.origin + dir * ((fp.length or 0) * 0.5)
		end
		local r = op.ringRadius or ((fp.radius or fp.outer or 16) * 0.5)
		local start = math.rad(op.phase or 0)
		for i = 0, count - 1 do
			local a = start + i * 2 * math.pi / count
			table.insert(points, centre + (dir * math.cos(a) + side * math.sin(a)) * r)
		end
	elseif at == "fan" then
		local radius = (fp.radius or 24) * (op.reach or 0.8)
		local arc = math.rad(op.arc or ((fp.angle or 120) * 0.8))
		for i = 1, count do
			local a = if count == 1 then 0 else -arc / 2 + arc * (i - 1) / (count - 1)
			table.insert(points, fp.origin + (dir * math.cos(a) + side * math.sin(a)) * radius)
		end
	else -- "origin"
		table.insert(points, fp.origin)
	end
	return points
end

local function partsOf(cast, op)
	local list = {}
	for _, part in cast.parts or {} do
		if (op.part == nil or op.part == part.index) and part.footprint then
			table.insert(list, part)
		end
	end
	return list
end

local function sproutState(cast)
	local hooks = cast.hooks
	hooks.sprouts = hooks.sprouts or {}
	return hooks.sprouts
end

local M = { name = "sprout", MAX_LIVE = MAX_LIVE }

function M.accept(ctx, cast, op, _now, _tailUntil)
	local params = ctx.SolidParams()
	local plan = cast.sproutPlan or {}
	cast.sproutPlan = plan
	local radius = op.radius or 6
	local published = (cast.hook and cast.hook.sprout and cast.hook.sprout.plants) and cast.hook.sprout or {
		lifetime = op.lifetime or 6,
		every = op.every or 0.5,
		from = op.from or 0.25,
		to = op.to or 1.0,
		plants = {},
		footprints = {},
	}
	for _, part in partsOf(cast, op) do
		for _, point in pointsOf(op, part.footprint) do
			local floor = ctx.Floor(point + ctx.UP * 3, params) or Vector3.new(point.X, part.footprint.origin.Y, point.Z)
			local key = #published.plants + 1
			local disc = ctx.Tokens.Place({ token = "D-S" }, { caster = floor }, cast.direction)
			disc.radius = radius
			table.insert(plan, { part = part.index, position = floor, radius = radius, key = key, op = op, footprint = disc })
			table.insert(published.plants, { part = part.index, position = floor, radius = radius, key = key })
			table.insert(published.footprints, ctx.Tokens.Describe(disc))
		end
	end
	if #published.plants > 0 then
		ctx.setHook(cast, "sprout", published) -- rides to clients as abilityKit.hook.sprout
	end
	return nil
end

function M.part(ctx, cast, part, op, _partResults, now, _params)
	local plan = cast.sproutPlan
	if not plan then
		return false
	end
	local live = sproutState(cast)
	local generations = {}
	for _, enemy in ctx.Enemies.Candidates(cast.owner, cast.info.zone) do
		generations[enemy.id] = enemy.generation
	end
	local planted, expired = {}, {}
	for _, entry in plan do
		if entry.part == part.index and not entry.object then
			local lifetime = math.clamp(op.lifetime or 6, 1, 8)
			local object = ctx.Hooks.Plant(cast.hooks, {
				kind = KIND,
				position = entry.position,
				footprint = entry.footprint,
				radius = entry.radius,
				lifetime = lifetime,
				tick = math.clamp(op.every or 0.5, 0.25, 1),
				unitDamage = cast.unit * (op.share or 0.04),
				from = op.from or 0.25,
				to = op.to or 1.0,
				cast = cast,
				generations = generations,
				zone = cast.info.zone,
				castId = cast.info.castId,
				key = entry.key,
			}, now)
			entry.object = object
			table.insert(live, object)
			table.insert(planted, { id = object.id, key = entry.key, position = entry.position, radius = entry.radius,
				plantedAt = now, expiresAt = object.expiresAt })
		end
	end
	-- Live budget: oldest first (not a hit cap; condition 2).
	for index = #live, 1, -1 do
		if now >= live[index].expiresAt then
			table.remove(live, index)
		end
	end
	M.stats.maxLive = math.max(M.stats.maxLive, #live)
	while #live > MAX_LIVE do
		local oldest = table.remove(live, 1)
		oldest.expiresAt = now
		ctx.Hooks.Remove(cast.hooks, oldest)
		table.insert(expired, oldest.id)
	end
	if #planted > 0 then
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "sprout", part = part.index, planted = #planted, expired = #expired, live = #live })
		ctx.send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			kitId = "S23",
			point = part.footprint.origin,
			impactAt = now,
			targets = {},
			beat = "sprout",
			sprouts = planted,
			expired = if #expired > 0 then expired else nil,
			migrated = true,
		})
	end
	return false -- no counter changed
end

M.stats = { ticks = 0, micros = 0, maxMicros = 0, maxLive = 0 }
local IS_STUDIO = game:GetService("RunService"):IsStudio()

local function tick(ctx, _state, object, at)
	local t0 = os.clock()
	local cast = object.cast
	local now = Workspace:GetServerTimeNow()
	local zone = ctx.ZoneOf(cast.owner)
	if zone ~= nil and zone ~= object.zone then
		object.expiresAt = now -- the caster left this sprout's zone: it strikes nothing more
		return
	end
	local age = math.clamp((at - object.plantedAt) / math.max(1e-3, object.lifetime), 0, 1)
	local g = object.from + (object.to - object.from) * age
	local tickCast = {
		info = cast.info,
		owner = cast.owner,
		fromPet = cast.fromPet,
		target = nil,
		serial = cast.serial,
		origin = object.position,
		beat = "sprout",
		releaseAt = object.plantedAt,
		damage = object.unitDamage * g,
		generations = object.generations,
		applications = {},
		criticals = ctx.NO_CRIT,
	}
	local hits = {}
	local params = ctx.SolidParams()
	for _, hit in ctx.Footprints.Query(object.footprint, ctx.Enemies.Candidates(cast.owner, object.zone, object.generations), params) do
		local result = ctx.host.apply(tickCast, now, hit.enemy, hit.point)
		if result then
			result.sprout = true
			table.insert(hits, result)
		end
	end
	object.ticks = (object.ticks or 0) + 1
	if #hits > 0 then
		ctx.send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			kitId = "S23",
			point = object.position,
			impactAt = now,
			targets = hits,
			beat = "sprout",
			fieldId = object.id,
			growth = g,
			migrated = true,
		})
	end
	if ctx.isStudio then
		ctx.record(ctx.studioLog, { kind = "SproutTick", castId = cast.info.castId, field = object.id, tick = object.ticks, at = at,
			growth = g, hits = ctx.summarizeHits(hits) }, 400)
	end
	local micros = (os.clock() - t0) * 1e6
	M.stats.ticks += 1
	M.stats.micros += micros
	M.stats.maxMicros = math.max(M.stats.maxMicros, micros)
	if IS_STUDIO and M.stats.ticks % 10 == 0 then
		-- Studio-only measurement (lead condition 2): tick count, mean and max server cost, the most live sprouts seen.
		Workspace:SetAttribute("SproutOpStats", string.format("ticks=%d avgUs=%.1f maxUs=%.1f maxLive=%d", M.stats.ticks,
			M.stats.micros / M.stats.ticks, M.stats.maxMicros, M.stats.maxLive))
	end
end

M.tick = { [KIND] = tick }

return M
