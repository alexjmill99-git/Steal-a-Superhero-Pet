--!nonstrict
-- Hook op "web" (S25 Stormnet, Web; batch 7 registry, lead-approved 10 Dec). Ops/ child module behind package 2's loader
-- (README at the end of AbilityMechanics/init): accept, part and tick seams only, no init edit. Inert for every kit whose
-- rows do not name the op.
--
--   { op = "web", lifetime = 6, string = "hits" | "zigzag" | "spokes"?, count?, shock = share?, haul = share?, part = n? }
--
-- Threads are Hooks planted objects of kind "WebThread" (one Hooks state per caster: the avatar and each team pet keep
-- their own): a straight segment { a, b } on the floor plane of the cast, `lifetime` s (default 6), tagged with the
-- caster's zone. There is NO cap on live threads (owner rule: no hit or target caps); a thread is planted art the client
-- draws newest first within its Beam budget, and the server keeps every thread.
--
-- STRING (after the part's contact):
--   hits    the part's hit points (one per enemy, result.hitPoint) sorted left to right across the aim and linked in a
--           chain; the first links to this caster's last anchor (the last hit point strung, under `lifetime` s old, same
--           zone, within 40 studs) or, without one, to the caster's floor. The last point becomes the new anchor.
--   zigzag  `count` threads zigzag between the part's lane edges (1.5 in from each), from 6% to 96% of its length.
--   spokes  `count` threads from the part's disc centre to 0.95 of its rim, on the 22.5 + k x 360/count bearings.
--   Event: one ground Mark CastVerb per part: per thread { phase = "apply", ground, thread = id, a, b, web, duration }.
-- TOUCH (tick 0.5 s per thread): every enemy of the thread's zone within 2 studs of the segment is Slowed (Verbs.OnHits,
--   3 s, re-applied while it touches). A Slow CastVerb is sent once per enemy per thread per 2.5 s. A caster that left
--   the thread's zone ends the thread (no effect).
-- SHOCK (`shock = share`, once per cast, on its part): every thread that was live when the cast was ACCEPTED (snapshot; a
--   cast never shocks threads it strings itself) strikes a lane 6 wide along it: cast.fullDamage x share to every enemy
--   of the caster's zone inside (no cap; an enemy on two threads takes both). A thread in another zone is skipped.
-- HAUL (`haul = share`, once per cast, on its part): the same strike on every snapshot thread, then every enemy hit is
--   Pulled (14) toward the part's footprint centre and the thread is removed (reeled in: ground Mark detonate, echo = id).
-- Events per shock/haul part: one Mark CastVerb: per thread { phase = "strike", thread = id, a, b, shock | haul } and per
--   enemy hit { phase = "detonate", thread = id, damage }.
-- ACCEPT: abilityKit.hook.web = { threads = { { id, a, b, expiresAt } } (live in the caster's zone at acceptance),
--   footprints = { lane per thread } on shock or haul rows only (H4: those strikes come from the threads, not from the
--   cast's own parts), shock = bool, haul = bool, width = 6 }.
-- Studio: Web.Log keeps the last 64 entries; Web.stats counts ticks and their cost.

local Workspace = game:GetService("Workspace")

local Web = { name = "web" }
Web.Log = {}
Web.stats = { ticks = 0, micros = 0, maxMicros = 0, maxLive = 0, planted = 0 }

local KIND = "WebThread"
local LIFETIME = 6
local STRIKE_WIDTH = 6 -- the shock / haul lane along a thread
local TOUCH_WIDTH = 4 -- within 2 studs of the segment
local TICK = 0.5
local SLOW_EVERY = 2.5 -- one Slow event per enemy per thread per 2.5 s (the Slow itself is re-applied every tick)
local ANCHOR_REACH = 40
local MIN_LEN = 1.5

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Web.Log, entry)
	if #Web.Log > 64 then
		table.remove(Web.Log, 1)
	end
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function aimOf(cast)
	local d = flat(cast.direction or -Vector3.zAxis)
	return if d.Magnitude > 1e-4 then d.Unit else -Vector3.zAxis
end

local function rightOf(d)
	return Vector3.new(-d.Z, 0, d.X)
end

-- A lane footprint along a -> b (origin a, length |b - a|), or nil for a degenerate thread.
local function laneAlong(ctx, a, b, width)
	local d = flat(b - a)
	if d.Magnitude < 0.5 then
		return nil
	end
	local lane = ctx.Tokens.Place({ token = "L-S" }, { caster = a }, d.Unit)
	lane.width = width
	lane.length = d.Magnitude
	return lane
end

local function liveThreads(ctx, cast, now)
	return ctx.Hooks.Planted(cast.hooks, KIND, now)
end

-- Once per cast: the threads live at acceptance in the caster's zone (shock and haul act on these only).
local function snapshot(ctx, cast, now)
	if cast.web then
		return cast.web
	end
	local objects, threads = {}, {}
	for _, object in liveThreads(ctx, cast, now) do
		if object.zone == cast.info.zone then
			table.insert(objects, object)
			table.insert(threads, { id = object.id, a = object.a, b = object.b, expiresAt = object.expiresAt })
		end
	end
	cast.web = { objects = objects, threads = threads, struck = false, striking = false }
	return cast.web
end

local function publish(ctx, cast)
	local state = cast.web
	local footprints = {}
	if state.striking then
		for _, object in state.objects do
			local lane = laneAlong(ctx, object.a, object.b, STRIKE_WIDTH)
			if lane then
				table.insert(footprints, lane)
			end
		end
	end
	ctx.setHook(cast, "web", {
		threads = state.threads,
		footprints = footprints,
		shock = state.shock == true,
		haul = state.haul == true,
		width = STRIKE_WIDTH,
	})
end

function Web.accept(ctx, cast, op, now, tailUntil)
	local state = snapshot(ctx, cast, now)
	if op.shock then
		state.striking, state.shock = true, true
	end
	if op.haul then
		state.striking, state.haul = true, true
	end
	publish(ctx, cast)
	return nil
end

-- ── Stringing ──────────────────────────────────────────────────────────────────────────────────────
local function floorY(cast, part)
	local o = part.footprint and part.footprint.origin
	if typeof(o) == "Vector3" then
		return o.Y
	end
	return (cast.casterFloor or cast.origin).Y
end

local function onFloor(p, y)
	return Vector3.new(p.X, y, p.Z)
end

local function hitPoints(cast, part, partResults, y)
	local seen, points = {}, {}
	for _, r in partResults do
		if r.enemyId and not seen[r.enemyId] and typeof(r.hitPoint) == "Vector3" then
			seen[r.enemyId] = true
			table.insert(points, onFloor(r.hitPoint, y))
		end
	end
	local aim = aimOf(cast)
	local right = rightOf(aim)
	table.sort(points, function(p, q)
		return p:Dot(right) < q:Dot(right)
	end)
	return points
end

-- Pairs { a, b } for this part's threads.
local function segmentsFor(ctx, cast, part, op, partResults, now)
	local y = floorY(cast, part)
	local fp = part.footprint
	local pairs_ = {}
	if op.string == "hits" then
		local points = hitPoints(cast, part, partResults, y)
		if #points == 0 then
			return pairs_
		end
		local anchor = cast.hooks.webAnchor
		local from
		if anchor and now - anchor.at < (op.lifetime or LIFETIME) and anchor.zone == cast.info.zone then
			from = onFloor(anchor.position, y)
		else
			from = onFloor(cast.casterFloor or cast.origin, y)
		end
		if flat(points[1] - from).Magnitude <= ANCHOR_REACH then
			table.insert(pairs_, { from, points[1] })
		end
		for i = 2, #points do
			table.insert(pairs_, { points[i - 1], points[i] })
		end
		cast.hooks.webAnchor = { position = points[#points], at = now, zone = cast.info.zone }
	elseif op.string == "zigzag" and fp and fp.kind == "lane" then
		local d = flat(fp.direction or aimOf(cast))
		d = if d.Magnitude > 1e-4 then d.Unit else aimOf(cast)
		local r = rightOf(d)
		local n = math.max(1, op.count or 7)
		local half = math.max(0.5, (fp.width or 26) * 0.5 - 1.5)
		local last
		for i = 0, n do
			local along = (fp.length or 95) * (0.06 + 0.9 * i / n)
			local p = onFloor(fp.origin + d * along + r * (if i % 2 == 0 then -half else half), y)
			if last then
				table.insert(pairs_, { last, p })
			end
			last = p
		end
	elseif op.string == "spokes" and fp and fp.kind == "disc" then
		local d = flat(fp.direction or aimOf(cast))
		d = if d.Magnitude > 1e-4 then d.Unit else aimOf(cast)
		local r = rightOf(d)
		local n = math.max(1, op.count or 8)
		local hub = onFloor(fp.origin, y)
		for k = 0, n - 1 do
			local a = math.rad(22.5 + k * 360 / n)
			local rim = hub + (d * math.cos(a) + r * math.sin(a)) * ((fp.radius or 40) * 0.95)
			table.insert(pairs_, { hub, rim })
		end
	end
	return pairs_
end

local function string_(ctx, cast, part, op, partResults, now)
	local segments = segmentsFor(ctx, cast, part, op, partResults, now)
	local targets = {}
	local lifetime = math.clamp(op.lifetime or LIFETIME, 1, 12)
	for _, seg in segments do
		local a, b = seg[1], seg[2]
		if flat(b - a).Magnitude >= MIN_LEN then
			local object = ctx.Hooks.Plant(cast.hooks, {
				kind = KIND,
				position = a:Lerp(b, 0.5),
				a = a,
				b = b,
				lifetime = lifetime,
				tick = TICK,
				zone = cast.info.zone,
				cast = cast,
				owner = cast.owner,
				slowedAt = {},
			}, now)
			Web.stats.planted += 1
			table.insert(targets, ctx.Events.VerbTarget(nil, false, a, b, 0, lifetime, {
				phase = "apply", ground = true, thread = object.id, a = a, b = b, web = true,
			}))
		end
	end
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint and part.footprint.origin or targets[1].from, now, part.index, { web = true })
		local live = #liveThreads(ctx, cast, now)
		Web.stats.maxLive = math.max(Web.stats.maxLive, live)
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "web", string = op.string, part = part.index, threads = #targets, live = live })
		log(ctx, { kind = "string", castId = cast.info.castId, mode = op.string, part = part.index, threads = #targets, live = live })
		return true
	end
	return false
end

-- ── Shock and haul ─────────────────────────────────────────────────────────────────────────────────
local function strike(ctx, cast, part, op, partResults, now, params, state, haul)
	state.struck = true
	local share = if haul then op.haul else op.shock
	local unit = cast.fullDamage or cast.damage or cast.unit or 0
	local targets, struck, seen, hits = {}, {}, {}, 0
	local candidates = ctx.candidates(cast)
	local threads = 0
	for _, object in state.objects do
		if now < object.expiresAt and table.find(cast.hooks.planted, object) then
			if object.zone ~= cast.info.zone then
				if haul then
					ctx.Hooks.Remove(cast.hooks, object)
				end
				table.insert(targets, ctx.Events.VerbTarget(nil, false, object.a, object.b, 0, 0, {
					phase = "detonate", ground = true, echo = object.id, thread = object.id, skipped = true,
				}))
				continue
			end
			threads += 1
			table.insert(targets, ctx.Events.VerbTarget(nil, false, object.a, object.b, 0, 0, {
				phase = "strike", thread = object.id, a = object.a, b = object.b, shock = (not haul) or nil, haul = haul or nil,
			}))
			local lane = laneAlong(ctx, object.a, object.b, STRIKE_WIDTH)
			if lane then
				for _, hit in ctx.Footprints.Query(lane, candidates, params) do
					local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, unit * (share or 0.2), "web")
					if result then
						hits += 1
						table.insert(partResults, result)
						table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.a, hit.point, 0, 0, {
							phase = "detonate", thread = object.id, damage = result.damage,
						}))
						if haul and not seen[hit.enemy] then
							seen[hit.enemy] = true
							table.insert(struck, { enemy = hit.enemy })
						end
					end
				end
			end
			if haul then
				ctx.Hooks.Remove(cast.hooks, object)
				table.insert(targets, ctx.Events.VerbTarget(nil, false, object.a, object.b, 0, 0, {
					phase = "detonate", ground = true, echo = object.id, thread = object.id, haul = true,
				}))
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "web", shock = not haul, haul = haul, part = part.index, threads = threads, hits = hits })
	log(ctx, { kind = if haul then "haul" else "shock", castId = cast.info.castId, part = part.index, threads = threads, hits = hits })
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint and part.footprint.origin or Vector3.zero, now, part.index, { web = true })
	end
	if haul and #struck > 0 then
		for _, group in ctx.Verbs.OnHits({
			generations = cast.generations,
			footprint = part.footprint,
			hooks = cast.hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Pull", distance = 14, duration = 0.4 } }, struck, now) do
			ctx.emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index, { web = true })
		end
	end
	return threads > 0 or #targets > 0
end

function Web.part(ctx, cast, part, op, partResults, now, params)
	local state = cast.web or snapshot(ctx, cast, now)
	local changed = false
	if (op.shock or op.haul) and not state.struck then
		changed = strike(ctx, cast, part, op, partResults, now, params, state, op.haul ~= nil) or changed
	end
	if op.string then
		changed = string_(ctx, cast, part, op, partResults, now) or changed
	end
	return changed
end

-- ── Touch: Slow while touching ─────────────────────────────────────────────────────────────────────
local function tick(ctx, _state, object, at)
	local t0 = os.clock()
	local cast = object.cast
	local now = Workspace:GetServerTimeNow()
	local zone = if cast and cast.owner then ctx.ZoneOf(cast.owner) else nil
	if zone ~= nil and zone ~= object.zone then
		object.expiresAt = now -- the caster left this thread's zone: it ends
		return
	end
	local lane = laneAlong(ctx, object.a, object.b, TOUCH_WIDTH)
	if not lane then
		return
	end
	local candidates = ctx.Enemies.Candidates(cast.owner, object.zone)
	local generations = {}
	for _, enemy in candidates do
		generations[enemy.id] = enemy.generation
	end
	local touching = {}
	for _, hit in ctx.Footprints.Query(lane, candidates, ctx.SolidParams()) do
		table.insert(touching, { enemy = hit.enemy })
	end
	if #touching > 0 then
		local fresh = {}
		for _, group in ctx.Verbs.OnHits({
			generations = generations,
			footprint = lane,
			hooks = cast.hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Slow", duration = 3 } }, touching, now) do
			for _, target in group.targets do
				local id = target.enemyId
				if id and now - (object.slowedAt[id] or -math.huge) >= SLOW_EVERY then
					object.slowedAt[id] = now
					table.insert(fresh, target)
				end
			end
		end
		if #fresh > 0 then
			ctx.emitVerb(cast, "Slow", fresh, object.position, now, nil, { web = true, thread = object.id })
		end
	end
	local micros = (os.clock() - t0) * 1e6
	Web.stats.ticks += 1
	Web.stats.micros += micros
	Web.stats.maxMicros = math.max(Web.stats.maxMicros, micros)
end

Web.tick = { [KIND] = tick }

return Web
