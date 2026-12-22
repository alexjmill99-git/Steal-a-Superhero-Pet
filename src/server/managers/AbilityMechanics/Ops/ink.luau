-- Hook op "ink" (S28 Inkwake, "Ink pools"; batch 6 registry, lead approved 3 Dec with the once-per-cast strike rule).
-- Additive: only a kit whose hookOps name `ink` reaches this module. No hit or target cap; zone-scoped.
--   { op = "ink", damage = 0.3, reach = 36, strike = true?, plant = "centre" | "lane" | "ring" | "moveEnd"?,
--     count?, ringRadius?, phase?, radius = 8, lifetime = 6, part = n? }
--   { op = "ink", drain = true, reach = 70, damage = 0.35, pull = 14, slow = 3, part = n? }
-- Pools are Hooks planted objects of kind "Ink" (radius, lifetime 6), planted through init's plantMany, so each one is
-- announced to clients as a ground Mark apply (echo = id, radius).
-- accept: once per cast, snapshot this caster's live Ink pools in the caster's zone: within `reach` of the cast
--   footprint's centre (strike), or within `reach` of the caster's floor (drain). The snapshot rides to clients as
--   abilityKit.hook.ink = { pools = { { id, position, radius, expiresAt } }, footprints = { D-S disc per pool },
--   drain, reach } (H4: the gate measures the drawn edge and the outside mob against these footprints too).
-- part (strike): ONCE per cast, on the first damaging part that reaches an entry with strike ~= false (or on part
--   `part` when the entry names it), every snapshot pool still live and in the caster's zone whips a tentacle: every
--   enemy of the zone inside the pool's disc takes cast.unit * damage (tag "ink"), CastVerb Mark phase = "strike".
--   A pool planted in another zone is skipped (no damage). Then the entry's `plant` plants this part's pools, so a
--   cast never strikes from pools it planted itself.
-- part (drain, R): ONCE per cast, every snapshot pool is removed (drained toward the caster): enemies of the zone
--   inside it take cast.unit * damage, then Pull toward the caster's floor (`pull`, Verbs clamp 14) and Slow (`slow`).
--   CastVerb Mark phase = "detonate" (ground, echo = id) clears the pool on clients; one in another zone is removed
--   with skipped = true and no damage, as detonatePlanted does.
local KIND = "Ink"

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function centreOf(fp)
	if type(fp) ~= "table" then
		return nil
	end
	if fp.kind == "multi" and type(fp.parts) == "table" and fp.parts[1] then
		return centreOf(fp.parts[1])
	end
	local o = fp.origin
	if typeof(o) ~= "Vector3" then
		return nil
	end
	local d = typeof(fp.direction) == "Vector3" and flat(fp.direction) or Vector3.zero
	d = if d.Magnitude > 1e-4 then d.Unit else Vector3.zero
	if fp.kind == "lane" or fp.kind == "path" then
		return o + d * ((fp.length or 0) * 0.5)
	elseif fp.kind == "fan" then
		return o + d * ((fp.radius or 0) * 0.55)
	end
	return o
end

local function discAt(ctx, cast, position, radius)
	local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = position }, cast.direction)
	fp.radius = radius
	return fp
end

local function snapshot(ctx, cast, op, now)
	if cast.ink then
		return cast.ink
	end
	local drain = op.drain == true
	local reach = op.reach or (if drain then 70 else 36)
	local from = if drain then (cast.casterFloor or cast.origin) else (centreOf(cast.footprint) or cast.casterFloor or cast.origin)
	local pools, footprints, live = {}, {}, {}
	for _, object in ctx.Hooks.Planted(cast.hooks, KIND, now) do
		if typeof(object.position) == "Vector3" and typeof(from) == "Vector3"
			and flat(object.position - from).Magnitude <= reach
		then
			table.insert(live, object)
			if object.zone == cast.info.zone then
				local radius = object.radius or 8
				table.insert(pools, { id = object.id, position = object.position, radius = radius, expiresAt = object.expiresAt })
				table.insert(footprints, discAt(ctx, cast, object.position, radius))
			end
		end
	end
	cast.ink = { objects = live, struck = false, drained = false, drain = drain }
	ctx.setHook(cast, "ink", { pools = pools, footprints = footprints, drain = drain, reach = reach })
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "ink", snapshot = #live, inZone = #pools, drain = drain })
	return cast.ink
end

local function plantPoints(ctx, cast, part, op, partResults)
	local mode = op.plant
	if mode == "lane" or mode == "ring" then
		return ctx.plantPoints(part, { at = mode, count = op.count, ringRadius = op.ringRadius, phase = op.phase }, partResults)
	elseif mode == "moveEnd" and cast.move and typeof(cast.move.to) == "Vector3" then
		return { cast.move.to }
	end
	local c = centreOf(part.footprint)
	return if c then { c } else {}
end

local function strike(ctx, cast, part, op, partResults, now, params, state)
	state.struck = true
	local targets, hits = {}, 0
	local candidates = ctx.candidates(cast)
	for _, object in state.objects do
		if now < object.expiresAt and table.find(cast.hooks.planted, object) then
			if object.zone ~= cast.info.zone then
				table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
					phase = "strike", ink = object.id, skipped = true,
				}))
				continue
			end
			local radius = object.radius or 8
			table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
				phase = "strike", ink = object.id, radius = radius,
			}))
			for _, hit in ctx.Footprints.Query(discAt(ctx, cast, object.position, radius), candidates, params) do
				local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, cast.unit * (op.damage or 0.3), "ink")
				if result then
					hits += 1
					table.insert(partResults, result)
					table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.position, hit.point, 0, 0, {
						phase = "strike", ink = object.id, damage = result.damage,
					}))
				end
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "ink", strike = true, part = part.index, pools = #state.objects, hits = hits })
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

local function drain(ctx, cast, part, op, partResults, now, params, state)
	state.drained = true
	local targets, struck, hits = {}, {}, 0
	local candidates = ctx.candidates(cast)
	local seen = {}
	for _, object in state.objects do
		if now < object.expiresAt and table.find(cast.hooks.planted, object) then
			ctx.Hooks.Remove(cast.hooks, object)
			local radius = object.radius or 8
			local skipped = object.zone ~= cast.info.zone
			table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
				phase = "detonate", ground = true, radius = radius, echo = object.id, drain = true, skipped = skipped or nil,
			}))
			if not skipped then
				for _, hit in ctx.Footprints.Query(discAt(ctx, cast, object.position, radius), candidates, params) do
					local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, cast.unit * (op.damage or 0.35), "ink")
					if result then
						hits += 1
						table.insert(partResults, result)
						if not seen[hit.enemy] then
							seen[hit.enemy] = true
							table.insert(struck, { enemy = hit.enemy })
						end
					end
				end
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "ink", drain = true, part = part.index, pools = #state.objects, hits = hits })
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	if #struck > 0 then
		local toward = ctx.Tokens.Place({ token = "D-S" }, { caster = cast.casterFloor or cast.origin }, cast.direction)
		for _, group in ctx.Verbs.OnHits({
			generations = cast.generations,
			footprint = toward,
			hooks = cast.hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Pull", distance = op.pull or 14, duration = 0.4 }, { verb = "Slow", duration = op.slow or 3 } }, struck, now) do
			ctx.emitVerb(cast, group.verb, group.targets, toward.origin, now, part.index, { ink = true })
		end
	end
	return #targets > 0
end

return {
	name = "ink",
	accept = function(ctx, cast, op, now, tailUntil)
		snapshot(ctx, cast, op, now)
		return nil
	end,
	part = function(ctx, cast, part, op, partResults, now, params)
		local state = cast.ink or snapshot(ctx, cast, op, now)
		local changed = false
		if op.drain then
			if not state.drained then
				changed = drain(ctx, cast, part, op, partResults, now, params, state) or changed
			end
		elseif op.strike ~= false and not state.struck then
			changed = strike(ctx, cast, part, op, partResults, now, params, state) or changed
		end
		if op.plant then
			local points = plantPoints(ctx, cast, part, op, partResults)
			if #points > 0 then
				ctx.plantMany(cast, part, { kind = KIND, lifetime = op.lifetime or 6, radius = op.radius or 8 }, points, now, params)
				changed = true
			end
		end
		return changed
	end,
}
