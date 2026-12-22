-- Ops/fold.luau: hook op "fold" (S42 Meridart, batch 3). init calls cross() and run() at their old places in accept().
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Geometry, Hooks, Movement, PET_MOVE_RADIUS, Targeting, flat, setHook

local function bind(ctx)
	Geometry, Hooks, Movement, PET_MOVE_RADIUS, Targeting, flat, setHook = ctx.Geometry, ctx.Hooks, ctx.Movement, ctx.PET_MOVE_RADIUS, ctx.Targeting, ctx.flat, ctx.setHook
end

-- Hook op "fold" (S42 Meridart, Folded distance; batch 3 registry, owner S42, approved by the batch lead 1 Dec).
-- Additive and inert unless a kit names it. A gold meridian line drawn through the field can be crossed from any point
-- on it to any other at once.
--   { op = "fold", plant = true, lifetime = 8, max = 3, kind = "Meridian", part = n? }
--     At acceptance each damaging part (or MULTI part n) plants its spine as a Hooks object of `kind` with
--     { a, b, liveAt = the part's first damaging time, zone }: a lane's (clipped) centreline, a disc's or ring's
--     diameter along its aim, a fan's centre radius, a path's first to last point. It lives `lifetime` s after liveAt.
--     At most `max` live per caster (an object budget, not a hit cap): the oldest leaves. A meridian deals no damage.
--   { op = "fold", cross = true, snap = 8, gap = 3, duration = 0.05, kind = "Meridian" }
--     At acceptance, when the caster's floor point lies within `snap` of a live meridian of this caster in its current
--     zone (liveAt <= now), the cast folds: its target is the pet's target, or else the zone enemy nearest that line,
--     within the row's reach of the line; the fold point P is the line point nearest the target (no enemy: the line end
--     farthest along the aim). The crossing is a Blink planned through Movement.Plan (CasterMovement's own wall, floor
--     and zone validation) and is used only when the plan is ok and lands within `gap` of P; otherwise the cast runs
--     exactly as its row states. A folded cast places its footprint from P, aimed at its target. Damage, verbs and zone
--     scope are unchanged, no hit or target cap, and every strike comes from the cast's own parts.
-- Clients: abilityKit.hook.fold = { lines = { { id, a, b, liveAt, expiresAt } } (planted by this cast), removed = { id }?,
--   live = { ... every live meridian of this caster in its zone }, cross = { line, from, to, a, b, target? }? }.
local FOLD_SNAP, FOLD_GAP, FOLD_LIFETIME, FOLD_MAX = 8, 3, 8, 3

local function foldNearest(line, point)
	local a, b = line.a, line.b
	local ab = flat(b - a)
	local span = ab:Dot(ab)
	local t = if span > 1e-6 then math.clamp(flat(point - a):Dot(ab) / span, 0, 1) else 0
	return a:Lerp(b, t)
end

local function foldOp(ops, field)
	for _, op in ops or {} do
		if op.op == "fold" and op[field] then
			return op
		end
	end
	return nil
end

-- The crossing for a cast whose row names `cross`, or nil (the cast then runs as its row states).
local function foldCross(spec, player, casterKey, casterFloor, petTarget, enemies, zone, reach, direction, params, fromPet, now)
	local op = foldOp(spec.hookOps, "cross")
	if not op or not casterFloor then
		return nil
	end
	local line, best = nil, op.snap or FOLD_SNAP
	for _, object in Hooks.Planted(Hooks.For(player, casterKey), op.kind or "Meridian", now) do
		if object.zone == zone and (object.liveAt or 0) <= now then
			local d = flat(foldNearest(object, casterFloor) - casterFloor).Magnitude
			if d <= best then
				line, best = object, d
			end
		end
	end
	if not line then
		return nil
	end
	local function fromLine(enemy)
		local point = foldNearest(line, enemy.hull.Position)
		return Targeting.Distance(point, enemy.hull.CFrame, enemy.hull.Size), point
	end
	local target, landing
	if petTarget and petTarget.hp > 0 and not petTarget.respawnAt then
		local d, point = fromLine(petTarget)
		if d <= reach then
			target, landing = petTarget, point
		end
	end
	if not target then
		local bestDistance = reach
		for _, enemy in enemies do
			if enemy.hp > 0 and not enemy.respawnAt then
				local d, point = fromLine(enemy)
				if d < bestDistance or (target and d == bestDistance and enemy.id < target.id) then
					target, landing, bestDistance = enemy, point, d
				end
			end
		end
	end
	if not target then
		local da = flat(line.a - casterFloor):Dot(direction)
		local db = flat(line.b - casterFloor):Dot(direction)
		landing = if db >= da then line.b else line.a
	end
	local offset = flat(landing - casterFloor)
	if offset.Magnitude < Movement.MIN_TRAVEL then
		return nil
	end
	local planned = Movement.Plan({ kind = "Blink", distance = offset.Magnitude, behind = 0, duration = op.duration or 0.05 }, {
		from = casterFloor,
		direction = offset.Unit,
		target = nil,
		params = params,
		radius = if fromPet then PET_MOVE_RADIUS else Movement.AVATAR_RADIUS,
	})
	if not planned.ok or flat(planned.to - landing).Magnitude > (op.gap or FOLD_GAP) then
		return nil
	end
	local aim = if target then target.hull.Position - planned.to else offset
	return { move = planned, target = target, direction = Geometry.Facing(aim, offset.Unit), line = line, from = casterFloor }
end

-- The spine a part plants: two floor-level points.
local function foldSpine(fp, aim)
	local dir = flat(fp.direction or aim or -Vector3.zAxis)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
	if fp.kind == "lane" then
		return fp.origin, fp.origin + dir * (fp.length or 0)
	elseif fp.kind == "path" and fp.points and #fp.points >= 2 then
		return fp.points[1], fp.points[#fp.points]
	elseif fp.kind == "fan" then
		return fp.origin, fp.origin + dir * (fp.radius or 0)
	elseif fp.kind == "disc" or fp.kind == "ring" then
		local r = fp.radius or fp.outer or 0
		return fp.origin - dir * r, fp.origin + dir * r
	end
	return nil, nil
end

local function foldLine(object)
	return { id = object.id, a = object.a, b = object.b, liveAt = object.liveAt, expiresAt = object.expiresAt }
end

-- Plants this cast's meridians and publishes abilityKit.hook.fold. Nothing for a kit without the op.
local function runFold(cast, ops, fold, now)
	local plantOp, crossOp = foldOp(ops, "plant"), foldOp(ops, "cross")
	if not plantOp and not crossOp then
		return
	end
	local hooks = cast.hooks
	local kind = (plantOp or crossOp).kind or "Meridian"
	local info = { lines = {} }
	cast.hookLog = cast.hookLog or {}
	if plantOp then
		for _, part in cast.parts do
			if plantOp.part == nil or plantOp.part == part.index then
				local a, b = foldSpine(part.footprint, cast.direction)
				if a and flat(b - a).Magnitude > 1e-3 then
					local object = Hooks.Plant(hooks, {
						kind = kind,
						position = a:Lerp(b, 0.5),
						a = a,
						b = b,
						liveAt = part.at,
						lifetime = math.max(0, part.at - now) + (plantOp.lifetime or FOLD_LIFETIME),
						castId = cast.info.castId,
						zone = cast.info.zone,
					}, now)
					table.insert(info.lines, foldLine(object))
					table.insert(cast.hookLog, { op = "fold", plant = object.id, a = a, b = b, liveAt = part.at, zone = cast.info.zone })
				end
			end
		end
		local live = Hooks.Planted(hooks, kind, now)
		while #live > (plantOp.max or FOLD_MAX) do
			local oldest = table.remove(live, 1)
			Hooks.Remove(hooks, oldest)
			info.removed = info.removed or {}
			table.insert(info.removed, oldest.id)
		end
	end
	info.live = {}
	for _, object in Hooks.Planted(hooks, kind, now) do
		if object.zone == cast.info.zone then
			table.insert(info.live, foldLine(object))
		end
	end
	if fold then
		info.cross = { line = fold.line.id, from = fold.from, to = fold.move.to, a = fold.line.a, b = fold.line.b, target = fold.target and fold.target.id }
		table.insert(cast.hookLog, { op = "fold", cross = fold.line.id, from = fold.from, to = fold.move.to, travel = flat(fold.move.to - fold.from).Magnitude })
	end
	setHook(cast, "fold", info) -- rides to clients as abilityKit.hook.fold
	Hooks.Publish(hooks, now)
end

return {
	name = "fold",
	bind = bind,
	cross = foldCross, -- accept(): the meridian crossing, before the footprint is placed
	run = runFold, -- accept(): after partsInfo, before Events.Kit
}
