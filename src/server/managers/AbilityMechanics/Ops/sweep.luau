--!nonstrict
-- Hook op "sweep" (S36 Sirocco, "Sand"; batch 4 registry op, owner S36, approved by the batch 4 lead 2 Dec 09:40;
-- numbers are proposals). A child of AbilityMechanics/Ops (package 2's loader, coordinator ruling #3751). Inert unless a
-- kit row (or M1 beat) names it:
--   { op = "sweep", kind = "SandField", distance = 12, duration?, around?, part = n?, path? }
-- The caster's sand is batch 2's `field` op (verb Slow) planted with kind = `kind`. While this cast's move passes
-- through a live object of that kind that the SAME caster (cast.hooks, so the same casterKey) planted in an EARLIER cast
-- in the cast's current zone, every enemy of that zone standing in it is pushed along the move's path:
--   * part mode (every move): a field is passed when any point of it (sampled on a 3-stud grid) lies inside one of the
--     cast's placed part footprints and that part has reached it: a plain part at its time, a sweeping part (part.sweep)
--     once its travelling front (Tokens.Arrival on the same clock as the server's stepSweep) has arrived there. With
--     `part = n` only MULTI part n counts.
--   * path mode (only when the move moves the caster, cast.move; off with path = false): a field is passed when the
--     caster's travelled segment (cast.move.from -> CasterMovement.Sample(cast.moveRecord, now)) comes within 2 studs
--     of a field point.
--   Direction: path mode, the caster's move direction; part mode, Footprints.PushDirection for a lane or PATH part (the
--   lane's direction, the nearest PATH segment), the tangent round the part's centre with `around = true` (the Q lap:
--   (-r.Z, 0, r.X) for the unit radial r), else the cast's aim.
--   The push is Enemies.Displace kind "Push" (server-validated: wall clip, the enemy's own eligible floor so it never
--   leaves its zone, dead, stale and guardian enemies refused) to from + direction x distance, distance and duration
--   through Verbs.Clamp("Push"). An enemy is pushed at most once per part (or once for the path) per cast, however many
--   passed fields it stands in; a field is passed once per part (or path). No target or hit cap; zone-scoped; no damage
--   (the sweep is control: damage is held on the cast's own parts).
-- Clock: at acceptance the op plants one ticking "SandSweep" object (Hooks.Plant, tick 0.1 s) on the caster's hooks that
-- lives until the last counted front or move ends, so the push lands when the bird or the front actually reaches the
-- sand, not at the part's resolve. A canceled cast stops it.
-- Events: one CastVerb "Push" per tick that pushed (targets phase = "sweep", field = the field id), with extra
-- sweep = { mode, fields }. At acceptance setHook(cast, "sweep", { fields = { { id, kind, footprint, expiresAt } },
-- distance, around }) lists the caster's live sand in the zone, so clients draw the sand stream (abilityKit.hook.sweep).
-- It strikes nothing, so it publishes no footprints for the gate (H4). Studio log "SweepPush".

local Workspace = game:GetService("Workspace")

local GRID = 3 -- studs between field sample points
local PATH_PAD = 2 -- studs: the caster's body around its travelled segment
local TICK = 0.1

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Bounding square (centre, half-size) of a footprint, horizontally.
local function bounds(fp)
	if fp.kind == "multi" then
		return nil
	elseif fp.kind == "lane" then
		local centre = fp.origin + fp.direction * (fp.length * 0.5)
		return centre, math.sqrt((fp.length * 0.5) ^ 2 + (fp.width * 0.5) ^ 2)
	elseif fp.kind == "disc" or fp.kind == "fan" then
		return fp.origin, fp.radius
	elseif fp.kind == "ring" then
		return fp.origin, fp.outer
	elseif fp.kind == "path" then
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, p in fp.points or {} do
			lo, hi = lo:Min(p), hi:Max(p)
		end
		if lo.X == math.huge then
			return fp.origin, fp.width or 8
		end
		return (lo + hi) * 0.5, (hi - lo).Magnitude * 0.5 + (fp.width or 16) * 0.5
	end
	return fp.origin, 16
end

-- Floor points inside a footprint on a GRID lattice (cached on the field object).
local function samples(ctx, fp, out)
	out = out or {}
	if fp.kind == "multi" then
		for _, part in fp.parts or {} do
			samples(ctx, part, out)
		end
		return out
	end
	local centre, half = bounds(fp)
	local y = fp.origin.Y
	local n = math.ceil(half / GRID)
	for i = -n, n do
		for j = -n, n do
			local p = Vector3.new(centre.X + i * GRID, y, centre.Z + j * GRID)
			if ctx.Tokens.Contains(fp, p) then
				table.insert(out, p)
			end
		end
	end
	if #out == 0 then
		table.insert(out, Vector3.new(fp.origin.X, y, fp.origin.Z))
	end
	return out
end

local function fieldSamples(ctx, object)
	object.sweepSamples = object.sweepSamples or samples(ctx, object.footprint)
	return object.sweepSamples
end

-- The caster's live sand of `kind` in the cast's zone, planted by earlier casts.
local function liveSand(ctx, cast, op, now)
	local list = {}
	for _, object in ctx.Hooks.Planted(cast.hooks, op.kind or "SandField", now) do
		if object.slowField and object.zone == cast.info.zone and object.castId ~= cast.info.castId and object.footprint then
			table.insert(list, object)
		end
	end
	return list
end

-- Has `part` reached floor point p by `now`? (part mode)
local function partReached(ctx, part, p, now)
	local fp = part.footprint
	if not fp or now < part.at then
		return false
	end
	local q = Vector3.new(p.X, fp.origin.Y, p.Z)
	if not ctx.Tokens.Contains(fp, q) then
		return false
	end
	local sweep = part.sweep
	if not sweep then
		return true
	end
	local length = ctx.Tokens.SweepLength(fp)
	local passes = sweep.passes or 1
	for pass = 1, passes do
		local start = part.at + (pass - 1) * sweep.duration
		if now >= start then
			local front = length * math.clamp((now - start) / sweep.duration, 0, 1)
			if ctx.Tokens.Arrival(fp, CFrame.new(q), Vector3.new(1, 1, 1), pass) <= front + 1e-3 then
				return true
			end
		end
	end
	return false
end

-- Has the caster's travelled segment come within PATH_PAD of floor point p? (path mode)
local function pathReached(a, b, p)
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-6 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude <= PATH_PAD
end

local function tangent(centre, position)
	local radial = flat(position - centre)
	if radial.Magnitude < 0.05 then
		return nil
	end
	local r = radial.Unit
	return Vector3.new(-r.Z, 0, r.X) -- the lap's sense; the client draws the same tangent
end

local function pushDirection(ctx, cast, op, part, position)
	if part == "path" then
		local move = cast.move
		local d = move and flat(move.to - move.from)
		if d and d.Magnitude > 0.05 then
			return d.Unit
		end
		return flat(cast.direction).Unit
	end
	local fp = part.footprint
	if op.around then
		return tangent(fp.origin, position) or flat(cast.direction).Unit
	end
	if fp.kind == "lane" or fp.kind == "path" then
		return ctx.Footprints.PushDirection(fp, position)
	end
	return flat(cast.direction).Unit
end

local function counted(cast, op)
	local list = {}
	for index, part in cast.parts or {} do
		if op.part == nil or op.part == (part.index or index) then
			table.insert(list, part)
		end
	end
	return list
end

-- Push every enemy standing in `object` (once per `key` per cast). Returns the VerbTargets.
local function pushField(ctx, cast, op, object, _key, part, now, params, pushed, targets)
	local Verbs = ctx.Verbs
	local distance = Verbs.Clamp("Push", "distance", op.distance or 12)
	local duration = Verbs.Clamp("Push", "duration", op.duration)
	for _, hit in ctx.Footprints.Query(object.footprint, ctx.candidates(cast), params) do
		local enemy = hit.enemy
		if not pushed[enemy.id] and not enemy.guardian then
			pushed[enemy.id] = true
			local from = ctx.Floor(enemy.root.Position, params) or enemy.root.Position
			local direction = pushDirection(ctx, cast, op, part, from)
			local r = ctx.Enemies.Displace(enemy, cast.generations[enemy.id], {
				kind = "Push",
				to = from + direction * distance,
				duration = duration,
			}, now)
			if r then
				table.insert(targets, ctx.Events.VerbTarget(enemy.id, false, r.from, r.to, 0, r.duration, {
					phase = "sweep",
					field = object.id,
					clipped = r.clipped,
				}))
			end
		end
	end
end

local function tickSweep(ctx, state, object, _at)
	local cast = object.sweepCast
	local op = object.sweepOp
	if not cast or cast.canceled then
		ctx.Hooks.Remove(state, object)
		return
	end
	local now = Workspace:GetServerTimeNow()
	local fields = liveSand(ctx, cast, op, now)
	if #fields == 0 then
		return
	end
	local params = ctx.SolidParams()
	local targets, passed = {}, {}
	local modes = {}
	-- path mode: the caster's travelled segment so far
	if object.sweepPath and cast.move and cast.moveRecord then
		local a = cast.move.from
		local b = ctx.Movement.Sample(cast.moveRecord, now)
		b = Vector3.new(b.X, a.Y, b.Z)
		for _, field in fields do
			local done = object.sweepDone.path
			if not done[field.id] then
				for _, p in fieldSamples(ctx, field) do
					if pathReached(a, b, p) then
						done[field.id] = true
						pushField(ctx, cast, op, field, "path", "path", now, params, object.sweepPushed.path, targets)
						table.insert(passed, field.id)
						modes.path = true
						break
					end
				end
			end
		end
	end
	-- part mode: each counted part's footprint (and front)
	for _, part in object.sweepParts do
		local key = part.index or 0
		local done = object.sweepDone[key]
		for _, field in fields do
			if not done[field.id] then
				for _, p in fieldSamples(ctx, field) do
					if partReached(ctx, part, p, now) then
						done[field.id] = true
						pushField(ctx, cast, op, field, key, part, now, params, object.sweepPushed[key], targets)
						table.insert(passed, field.id)
						modes.part = true
						break
					end
				end
			end
		end
	end
	if #passed == 0 then
		return
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "sweep", fields = passed, pushed = #targets, path = modes.path, part = modes.part })
	if #targets > 0 then
		ctx.emitVerb(cast, "Push", targets, object.position, now, nil, {
			sweep = { mode = if modes.path and modes.part then "both" elseif modes.path then "path" else "part", fields = passed },
		})
	end
	if ctx.isStudio then
		ctx.record(ctx.studioLog, {
			kind = "SweepPush",
			castId = cast.info.castId,
			at = now,
			fields = passed,
			pushed = #targets,
			path = modes.path == true,
			part = modes.part == true,
		}, 400)
	end
end

local function accept(ctx, cast, op, now, _tailUntil)
	local parts = counted(cast, op)
	-- The sweeper lives until the last counted front, and the caster's move, have ended.
	local untilAt = now
	for _, part in parts do
		untilAt = math.max(untilAt, part.endsAt or part.at)
	end
	-- cast.move and cast.moveRecord are set after this seam (they exist by the first tick); the planned move ends by
	-- release + start + duration (init: moveStart = max(now, releaseAt + startOffset)).
	local movement = cast.spec and cast.spec.movement
	local usePath = op.path ~= false and movement ~= nil
	if usePath then
		untilAt = math.max(untilAt, math.max(now, cast.releaseAt + (movement.start or 0)) + (movement.duration or 0.5))
	end
	local done, pushed = { path = {} }, { path = {} }
	for _, part in parts do
		local key = part.index or 0
		done[key], pushed[key] = {}, {}
	end
	ctx.Hooks.Plant(cast.hooks, {
		kind = "SandSweep",
		position = cast.origin or (cast.footprint and cast.footprint.origin) or Vector3.zero,
		lifetime = math.max(TICK, untilAt - now + TICK),
		tick = TICK,
		sweepCast = cast,
		sweepOp = op,
		sweepParts = parts,
		sweepPath = usePath,
		sweepDone = done,
		sweepPushed = pushed,
		zone = cast.info.zone,
		castId = cast.info.castId,
	}, now)
	-- Clients: the caster's live sand in this zone, so the sand stream can be drawn from it.
	local fields = {}
	for _, object in liveSand(ctx, cast, op, now) do
		table.insert(fields, {
			id = object.id,
			kind = object.kind,
			footprint = ctx.Tokens.Describe(object.footprint),
			expiresAt = object.expiresAt,
		})
	end
	ctx.setHook(cast, "sweep", { fields = fields, distance = op.distance or 12, around = op.around == true })
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "sweep", phase = "accept", fields = #fields, untilAt = untilAt, path = usePath })
	return nil
end

return {
	name = "sweep",
	accept = accept,
	tick = { SandSweep = tickSweep },
}
