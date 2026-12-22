-- Ops/mirror.luau: hook op "mirror" (L13 Silverglass, batch 3). init calls exitFor() (and reads GAP) while planning the
-- movement and run() at its old place in accept(); reflections go through the part seam.
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Enemies, Events, Footprints, Geometry, Hooks, Movement, Tokens, UP, applyDamage, emitVerb, flat, plantMany, setHook

local function bind(ctx)
	Enemies, Events, Footprints, Geometry, Hooks, Movement, Tokens, UP, applyDamage, emitVerb, flat, plantMany, setHook = ctx.Enemies, ctx.Events, ctx.Footprints, ctx.Geometry, ctx.Hooks, ctx.Movement, ctx.Tokens, ctx.UP, ctx.applyDamage, ctx.emitVerb, ctx.flat, ctx.plantMany, ctx.setHook
end

-- Hook op "mirror" (L13 Silverglass, Mirrors; batch 3 registry, owner L13, approved by the batch lead 1 Dec). Additive
-- and inert unless a kit names it. Extends S07's paired-door relay and S19's lens: no footprint has to cover a mirror.
--   { op = "mirror", kind = "Mirror", share = 0.15, from = "all" | "nearest", range = 60, own?, token?, exit?,
--     plant = "move"?, lifetime = 8, radius = 8, part = n? }
-- Mirrors are Hooks planted objects of `kind` (the baseline `plant at = "ring"` plants them, or this op's
-- `plant = "move"`: one at the caster's move start and one at its end, skipping a spot within 3 studs of a live
-- mirror). Reflect (unless share = 0): after each damaging part, every live mirror of this caster in its current zone
-- (planted by an earlier cast unless `own`; `from = "nearest"`: only the one nearest the part's centre within `range`)
-- re-casts the part from the mirror: a lane, fan or path (or the op's `token` spec) is placed with the mirror as its
-- caster anchor, aimed at the part's centre; a disc or ring lands where the part landed. Damage = part damage x
-- `share`, every enemy inside, no hit or target cap, damage only (no verbs), one hop (a reflection never reflects).
-- Exit (`exit = true`, a Blink row): at acceptance, when a live in-zone mirror lies within the blink's distance, the
-- blink is planned through Movement.Plan's own validation (walls, floor, zone) to the one whose blink line passes
-- nearest the target; the cast's aim turns toward it. A blocked or short-clipped plan falls back to the row's own blink.
-- Events (Mark CastVerb): per reflection a target { phase = "strike", mirror = id, footprint = Tokens.Describe } (no
-- `ground`), per enemy hit { phase = "detonate", mirror = id, damage }; plants as `plant at = "hits"` (ground apply,
-- echo = id). Acceptance: abilityKit.hook.mirror = { live = { { id, at, expiresAt } }, exit = id?,
-- reflect = { { mirror = id, part = index, footprint } } } (the reflections predicted from mirrors live at acceptance).
local MIRROR_RANGE, MIRROR_GAP = 60, 3

local function mirrorCentre(fp)
	local dir = flat(fp.direction or -Vector3.zAxis)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
	if fp.kind == "fan" then
		return fp.origin + dir * ((fp.radius or 24) * 0.55)
	elseif fp.kind == "lane" then
		return fp.origin + dir * ((fp.length or 0) * 0.5)
	elseif fp.kind == "path" and fp.points and #fp.points >= 2 then
		return fp.points[1]:Lerp(fp.points[#fp.points], 0.5)
	end
	return fp.origin
end

local function mirrorPartSpec(spec, part)
	local fpSpec = spec.footprint
	if fpSpec.token == "MULTI" then
		return fpSpec.parts[part.index]
	end
	return fpSpec
end

-- The live mirrors that reflect `part` (op rules above), in plant order.
local function reflectingMirrors(hooks, op, zone, castId, centre, now, atTime)
	local chosen = {}
	for _, mirror in Hooks.Planted(hooks, op.kind or "Mirror", now) do
		if mirror.zone == zone and (op.own or mirror.castId ~= castId) and mirror.expiresAt > (atTime or now) then
			table.insert(chosen, mirror)
		end
	end
	if op.from == "nearest" then
		local best, bestDistance = nil, op.range or MIRROR_RANGE
		for _, mirror in chosen do
			local d = flat(mirror.position - centre).Magnitude
			if d <= bestDistance then
				best, bestDistance = mirror, d
			end
		end
		return if best then { best } else {}
	end
	return chosen
end

-- Where a mirror's reflection of `part` lands (a footprint for Footprints.Query and Tokens.Describe).
local function reflectFootprint(cast, part, op, mirror, params)
	local placed = part.footprint
	local base = op.token or mirrorPartSpec(cast.spec, part)
	local def = Tokens.Get(base.token)
	if not def then
		return nil
	end
	if not op.token and (def.kind == "disc" or def.kind == "ring") then
		local fp = table.clone(placed)
		fp.sweep = nil
		return fp
	end
	local centre = mirrorCentre(placed)
	local aim = flat(centre - mirror.position)
	aim = if aim.Magnitude > 1e-3 then aim.Unit else flat(cast.direction).Unit
	local spec = { token = base.token, scale = base.scale, width = base.width, inner = base.inner, outer = base.outer, anchor = "caster" }
	local route = nil
	if def.kind == "path" then
		route = { mirror.position, Geometry.Floor(centre + UP * 3, params) or centre }
	elseif def.kind == "multi" then
		return nil
	end
	return Footprints.Place(spec, { caster = mirror.position }, aim, route, params)
end

-- Exit (Blink rows): the live mirror the blink steps out of, or nil.
local function mirrorExitFor(spec, player, casterKey, casterFloor, target, zone, now)
	if not spec.movement or spec.movement.kind ~= "Blink" then
		return nil, nil
	end
	for _, op in spec.hookOps or {} do
		if op.op == "mirror" and op.exit then
			local reach = (spec.movement.distance or 20) + (spec.movement.behind or 0)
			local from = flat(casterFloor)
			local goal = if target then flat(target.hull.Position) else nil
			local best, bestScore = nil, math.huge
			for _, mirror in Hooks.Planted(Hooks.For(player, casterKey), op.kind or "Mirror", now) do
				local d = flat(mirror.position - casterFloor).Magnitude
				if mirror.zone == zone and d >= Movement.MIN_TRAVEL and d <= reach then
					-- the mirror whose blink line passes nearest the target (so the move crosses the pack), else the nearest
					local score = d * 0.01
					if goal then
						local m = flat(mirror.position)
						local u = math.clamp((goal - from):Dot(m - from) / math.max(1e-3, (m - from):Dot(m - from)), 0, 1)
						score += (from + (m - from) * u - goal).Magnitude
					end
					if score < bestScore then
						best, bestScore = mirror, score
					end
				end
			end
			return best, op
		end
	end
	return nil, nil
end

local function runMirrorAccept(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "mirror" then
			local info = { live = {}, reflect = {} }
			for _, mirror in Hooks.Planted(cast.hooks, op.kind or "Mirror", now) do
				if mirror.zone == cast.info.zone then
					table.insert(info.live, { id = mirror.id, at = mirror.position, expiresAt = mirror.expiresAt })
				end
			end
			if cast.mirrorExit then
				info.exit = cast.mirrorExit.id
			end
			for _, mop in ops do
				if mop.op == "mirror" and (mop.share or 0.15) > 0 then
					for _, part in cast.parts do
						if mop.part == nil or mop.part == part.index then
							local centre = mirrorCentre(part.footprint)
							for _, mirror in reflectingMirrors(cast.hooks, mop, cast.info.zone, cast.info.castId, centre, now, part.at) do
								local ok, fp = pcall(reflectFootprint, cast, part, mop, mirror, cast.params)
								if ok and fp then
									table.insert(info.reflect, { mirror = mirror.id, part = part.index, footprint = Tokens.Describe(fp) })
								end
							end
						end
					end
				end
			end
			setHook(cast, "mirror", info) -- rides to clients as abilityKit.hook.mirror
			return
		end
	end
end

-- Hook op "mirror" (L13): reflections after a damaging part, then `plant = "move"` (comment block at mirrorCentre).
local function runMirror(cast, part, op, partResults, now, params)
	local hooks = cast.hooks
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	local share = op.share or 0.15
	if share > 0 then
		local centre = mirrorCentre(part.footprint)
		local candidates
		local damage = cast.fullDamage * part.share * share
		for _, mirror in reflectingMirrors(hooks, op, cast.info.zone, cast.info.castId, centre, now) do
			local fp = reflectFootprint(cast, part, op, mirror, params)
			if fp then
				table.insert(targets, Events.VerbTarget(nil, false, mirror.position, centre, 0, 0, {
					phase = "strike",
					mirror = mirror.id,
					footprint = Tokens.Describe(fp),
				}))
				candidates = candidates or Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
				local hits = 0
				for _, hit in Footprints.Query(fp, candidates, params) do
					local result = applyDamage(cast, now, hit.enemy, hit.point, damage, "reflected")
					if result then
						hits += 1
						table.insert(partResults, result)
						table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, mirror.position, hit.point, 0, 0, {
							phase = "detonate",
							mirror = mirror.id,
							damage = result.damage,
						}))
					end
				end
				table.insert(cast.hookLog, { op = "mirror", mirror = mirror.id, part = part.index, token = fp.token, hits = hits })
			end
		end
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	local planted = false
	if op.plant == "move" and cast.move and not cast.mirrorPlanted then
		cast.mirrorPlanted = true
		local live = Hooks.Planted(hooks, op.kind or "Mirror", now)
		local points = {}
		for _, spot in { cast.move.from, cast.move.to } do
			local free = true
			for _, mirror in live do
				if flat(mirror.position - spot).Magnitude < MIRROR_GAP then
					free = false
					break
				end
			end
			if free then
				table.insert(points, spot)
			end
		end
		planted = plantMany(cast, part, { kind = op.kind or "Mirror", lifetime = op.lifetime or 8, radius = op.radius or 8 }, points, now, params)
	end
	return #targets > 0 or planted
end

return {
	name = "mirror",
	bind = bind,
	GAP = MIRROR_GAP, -- accept(): the exit blink must land within GAP of the mirror
	exitFor = mirrorExitFor, -- accept(): the exit mirror
	run = runMirrorAccept, -- accept(): abilityKit.hook.mirror
	part = function(_ctx, cast, part, op, partResults, now, params)
		return runMirror(cast, part, op, partResults, now, params)
	end,
}
