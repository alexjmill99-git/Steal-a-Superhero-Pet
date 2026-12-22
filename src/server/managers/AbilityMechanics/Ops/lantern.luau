--!nonstrict
-- Hook op "lantern" (E01 Hollowhoof, "Two bodies"; batch 7 registry, lead-approved 10 Dec with the hold-damage
-- condition: the corridor's extra damage is budgeted inside each row's part shares, see the E01 kit header).
-- Ops/ child module behind package 2's loader (README at the end of AbilityMechanics/init): accept and part seams only,
-- no init edit. Additive: only a kit whose rows or M1 beats name `lantern` reaches this module. Zone-scoped (every
-- query goes through ctx.candidates, the caster's current zone); no hit or target cap; damage held.
--
--   { op = "lantern", at = { forward = 20, side = 8, height = 6 }, parts = { 2 }, aim = "middle" | "caster",
--     width = 10, share = 0.5, slow = 3, corridor = true }
--
-- The lantern (the horse's floating jack-o'-lantern head) is a second body. Its point for this cast is
--   L = casterFloor + right * side + aim * forward   (cast.direction frame), dropped to the floor;
-- `height` is where clients float it above L (visual only). Each row states its own offset; nothing persists between
-- casts.
-- ACCEPT: every listed part (MULTI part index, or 1 for a single-shape row) is re-anchored IN PLACE, so the cast's
--   kit footprint, the Director's ring and the server query all follow it: a disc or ring is centred on L; a lane, fan
--   or path starts at L and turns to face the original's middle (aim = "caster": the caster's floor). The part is
--   moved, not copied: its damage share and verbs are unchanged. Such parts carry part.lantern = true.
-- PART (lantern parts only): the foxfire corridor, a lane from the horse's floor (cast.move.to when the row moved the
--   caster, else the cast's caster floor) to L, `width` wide (skipped under 4 studs long, or with corridor = false).
--   Every enemy of the caster's zone inside it takes cast.fullDamage x part share x `share` (tag "foxfire": the enemy
--   between the bodies takes the other body's hit too) and is Slowed for `slow` s (Verbs.OnHits). One Mark CastVerb
--   per part: a target { phase = "strike", lantern = true, footprint } and per enemy hit { phase = "detonate",
--   lantern = true, damage }.
-- Clients: abilityKit.hook.lantern = { point, height, parts = { { index, footprint } }, corridor = footprint?,
--   footprints = { the re-anchored parts and the corridor } } (H4: the gate measures the drawn edge and the outside mob
--   against these too). The corridor sent at acceptance is predicted from the row's planned movement distance.
-- Studio: Lantern.Log keeps the last 64 entries.

local Lantern = { name = "lantern" }
Lantern.Log = {}

local MIN_CORRIDOR = 4

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unit(v, fallback)
	local f = flat(v)
	return if f.Magnitude > 1e-4 then f.Unit else fallback
end

local function log(entry)
	table.insert(Lantern.Log, entry)
	if #Lantern.Log > 64 then
		table.remove(Lantern.Log, 1)
	end
end

local function middleOf(fp)
	local d = unit(fp.direction or -Vector3.zAxis, -Vector3.zAxis)
	if fp.kind == "lane" then
		return fp.origin + d * ((fp.length or 0) * 0.5)
	elseif fp.kind == "fan" then
		return fp.origin + d * ((fp.radius or 0) * 0.5)
	elseif fp.kind == "path" and fp.points and #fp.points >= 2 then
		return fp.points[1]:Lerp(fp.points[#fp.points], 0.5)
	end
	return fp.origin
end

local function lanternPoint(ctx, cast, op)
	local at = op.at or {}
	local aim = unit(cast.direction, -Vector3.zAxis)
	local right = ctx.Tokens.Right(aim)
	local base = cast.casterFloor or cast.origin
	local point = base + aim * (at.forward or 20) + right * (at.side or 0)
	local ok, floor = pcall(ctx.Floor, point + ctx.UP * 4, ctx.SolidParams())
	if ok and typeof(floor) == "Vector3" and math.abs(floor.Y - base.Y) < 12 then
		point = floor
	else
		point = Vector3.new(point.X, base.Y, point.Z)
	end
	return point, at.height or 6
end

-- Re-anchor `fp` at the lantern point, in place (the same table the cast footprint and the part hold).
local function reanchor(fp, point, op, casterFloor)
	local start = Vector3.new(point.X, fp.origin.Y, point.Z)
	local moved = table.clone(fp)
	if fp.kind == "disc" or fp.kind == "ring" then
		moved.origin = start
	elseif fp.kind == "lane" or fp.kind == "fan" or fp.kind == "path" then
		local toward = if op.aim == "caster" then casterFloor else middleOf(fp)
		local dir = unit(toward - start, unit(fp.direction or -Vector3.zAxis, -Vector3.zAxis))
		if fp.kind == "path" and fp.points then
			local offset = start - fp.origin
			local points = table.create(#fp.points)
			for i, p in fp.points do
				points[i] = p + offset
			end
			moved.points = points
		end
		moved.origin = start
		moved.direction = dir
	else
		return false
	end
	for key in fp do
		fp[key] = nil
	end
	for key, value in moved do
		fp[key] = value
	end
	return true
end

local function corridorFrom(cast)
	if cast.move and typeof(cast.move.to) == "Vector3" then
		local base = cast.casterFloor or cast.origin
		return Vector3.new(cast.move.to.X, base.Y, cast.move.to.Z)
	end
	return cast.casterFloor or cast.origin
end

local function corridorFootprint(ctx, cast, from, point, op)
	local along = flat(point - from)
	if op.corridor == false or along.Magnitude < MIN_CORRIDOR then
		return nil
	end
	local fp = ctx.Tokens.Place({ token = "L-S" }, { caster = Vector3.new(from.X, (cast.casterFloor or from).Y, from.Z) }, along.Unit)
	fp.width = op.width or 10
	fp.length = along.Magnitude
	return fp
end

function Lantern.accept(ctx, cast, op, now, tailUntil)
	local point, height = lanternPoint(ctx, cast, op)
	cast.lantern = cast.lantern or {}
	local state = { point = point, height = height, op = op }
	table.insert(cast.lantern, state)
	local wanted = {}
	for _, index in op.parts or { 1 } do
		wanted[index] = true
	end
	local described, footprints = {}, {}
	local base = cast.casterFloor or cast.origin
	for _, part in cast.parts do
		if wanted[part.index] and not (part.echo or part.shadow or part.luckRepeat) and type(part.footprint) == "table" then
			if reanchor(part.footprint, point, op, base) then
				part.sweep = part.footprint.sweep
				part.lantern = state
				local d = ctx.Tokens.Describe(part.footprint)
				table.insert(described, { index = part.index, footprint = d })
				table.insert(footprints, d)
			end
		end
	end
	-- The corridor clients see at acceptance: from the planned movement end (a forward dash or leap) or the caster floor.
	local from = base
	local move = cast.spec and cast.spec.movement
	if type(move) == "table" and type(move.distance) == "number" and move.kind ~= "Blink" then
		from = base + unit(cast.direction, -Vector3.zAxis) * move.distance
	end
	local corridor = corridorFootprint(ctx, cast, from, point, op)
	if corridor then
		table.insert(footprints, ctx.Tokens.Describe(corridor))
	end
	ctx.setHook(cast, "lantern", {
		point = point,
		height = height,
		parts = described,
		corridor = corridor and ctx.Tokens.Describe(corridor) or nil,
		footprints = footprints,
		width = op.width or 10,
	})
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "lantern", moved = #described, corridor = corridor ~= nil })
	log({ at = now, castId = cast.info and cast.info.castId, kit = cast.kitId, moved = #described, point = point })
	return nil
end

function Lantern.part(ctx, cast, part, op, partResults, now, params)
	local state = part.lantern
	if type(state) ~= "table" or state.op ~= op then
		return false
	end
	local from = corridorFrom(cast)
	local fp = corridorFootprint(ctx, cast, from, state.point, op)
	if not fp then
		return false
	end
	local targets, struck, hits = {}, {}, 0
	table.insert(targets, ctx.Events.VerbTarget(nil, false, from, state.point, 0, 0, {
		phase = "strike", lantern = true, footprint = ctx.Tokens.Describe(fp),
	}))
	local damage = (cast.fullDamage or cast.damage or 0) * (part.share or 0) * (op.share or 0.5)
	for _, hit in ctx.Footprints.Query(fp, ctx.candidates(cast), params) do
		local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, damage, "foxfire")
		if result then
			hits += 1
			table.insert(partResults, result)
			table.insert(struck, { enemy = hit.enemy })
			table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, state.point, hit.point, 0, 0, {
				phase = "detonate", lantern = true, damage = result.damage,
			}))
		end
	end
	ctx.emitVerb(cast, "Mark", targets, from, now, part.index)
	if #struck > 0 and (op.slow or 3) > 0 then
		for _, group in ctx.Verbs.OnHits({
			generations = cast.generations,
			footprint = fp,
			hooks = cast.hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Slow", duration = op.slow or 3 } }, struck, now) do
			ctx.emitVerb(cast, group.verb, group.targets, from, now, part.index, { lantern = true })
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "lantern", part = part.index, corridor = fp.length, hits = hits })
	log({ at = now, castId = cast.info and cast.info.castId, part = part.index, corridor = fp.length, hits = hits })
	return false
end

return Lantern
