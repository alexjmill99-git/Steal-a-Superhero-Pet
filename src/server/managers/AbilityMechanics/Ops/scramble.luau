-- Ops/scramble.luau: hook op "scramble" (L11 Icewire, Interference; Phase 4 batch 6, owner claude-ability-l11-1203,
-- approved by the batch 6 lead 3 Dec). A child of AbilityMechanics/Ops behind package 2's loader (README at the end of
-- init.luau); init is not edited. Inert for every kit whose rows do not name the op.
--
--   { op = "scramble", delay = 0.8, lifetime = 5, arc = { share = 0.25, radius = 5 }? }   (rows and M1 beats)
--
-- Scramble (part seam): every enemy a damaging part of the cast hit (its results, the caster's zone only) that is not
-- already scrambled is scrambled now:
--   * a field mob's NEXT wind-up starts `delay` s later: enemy.readyAt = max(enemy.readyAt, now) + delay. readyAt is the
--     gate EnemyService checks before it begins a cast (and the field its own Stagger pushes outside a wind-up). It is
--     only ever pushed later, never shortened or cleared; a wind-up already in progress finishes as planned. No other
--     enemy field is written (lead terms, 3 Dec: "delay written to enemy.readyAt").
--   * a guardian (boss) takes only Enemies.Stagger, the owner's boss rule (0.3 s, at most once per 8 s), sent as a
--     Stagger CastVerb so EnemyReaction draws it.
--   One delay per scramble: an enemy is not scrambled again until it has begun a new cast after this one (its
--   enemy.cast changed), or `lifetime` s have passed, or it died or respawned. Those records are cleared lazily on
--   every query and at each acceptance (init dispatches no generic op step).
-- Arcs (accept + part seams, Open channel "its next move also arcs to each"): with `arc`, at acceptance the op takes
--   (consumes) every live Mark this caster's L11 casts placed (the F row's Mark verb, kept in the caster's Hooks state),
--   once per move. At the move's first damaging part each marked enemy still alive in the caster's zone is struck by
--   a disc of radius `arc.radius` at its feet: every enemy inside takes `arc.share` x the cast's damage (no cap;
--   overlapping discs each hit), the results join the part's results (so they scramble too) and go out as a CastPulse
--   with scramble = { arc = true, targetId, footprint }. Marked enemies outside the zone are dropped without damage.
--   H4: the arc discs at the marked enemies' positions at acceptance ride to clients and the gate as
--   abilityKit.hook.scramble.arcs = { at, part, ids, footprints }.
-- Hook state at acceptance: abilityKit.hook.scramble = { delay, lifetime, enemies = { { id, untilAt } }, arcs? }
--   (the enemies of the caster's zone currently scrambled, for the static the client keeps on them).
-- Studio: every scramble and arc is recorded in the mechanics Studio log (kind "Scramble"/"ScrambleArc").
-- No hit or target cap anywhere; damage is held (arcs add strikes, they never scale the move).

local scrambled = {} -- [enemy] = { generation, castRef, at, untilAt, castId, delay }

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function positionOf(enemy)
	local hull = enemy and enemy.hull
	if hull and hull.Parent then
		return hull.Position
	end
	local root = enemy and enemy.root
	return if root then root.Position else nil
end

local function live(enemy, generation)
	return enemy and enemy.hp > 0 and not enemy.respawnAt and not enemy.koAt and (generation == nil or enemy.generation == generation)
end

local function isScrambled(enemy, now)
	local s = scrambled[enemy]
	if not s then
		return false
	end
	if enemy.generation ~= s.generation or not live(enemy) or now >= s.untilAt or (enemy.cast ~= nil and enemy.cast ~= s.castRef) then
		scrambled[enemy] = nil
		return false
	end
	return true
end

local function firstPart(cast)
	local first
	for _, part in cast.parts do
		if not first or part.at < first.at or (part.at == first.at and part.index < first.index) then
			first = part
		end
	end
	return first
end

local function arcDisc(ctx, cast, point, floorY, radius)
	local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = Vector3.new(point.X, floorY, point.Z) }, cast.direction)
	fp.radius = radius
	return fp
end

-- Scramble every enemy in `results` (Events.Hit list) that is not already scrambled. Returns the count.
local function scrambleResults(ctx, cast, op, results, now, partIndex)
	if #results == 0 then
		return 0
	end
	local byId = {}
	for _, enemy in ctx.candidates(cast) do
		byId[enemy.id] = enemy
	end
	local delay = math.max(0, op.delay or 0.8)
	local lifetime = math.max(delay, op.lifetime or 5)
	local count = 0
	local staggers = {}
	local seen = {}
	for _, r in results do
		local enemy = byId[r.enemyId]
		if enemy and not seen[enemy] and live(enemy) and not isScrambled(enemy, now) then
			seen[enemy] = true
			local generation = cast.generations[enemy.id] or enemy.generation
			local record = { generation = enemy.generation, castRef = enemy.cast, at = now, untilAt = now + lifetime,
				castId = cast.info.castId, delay = delay }
			if enemy.guardian then
				-- Boss rule: Stagger only (0.3 s, once per 8 s; Enemies.Stagger enforces it and returns nil inside it).
				local stagger = ctx.Enemies.Stagger(enemy, generation, now)
				if stagger then
					local from = positionOf(enemy) or cast.origin
					table.insert(staggers, ctx.Events.VerbTarget(enemy.id, true, from, from, 0, ctx.Enemies.STAGGER_DELAY or 0.3, {
						delayed = stagger.delayed,
						nextAt = stagger.nextAt,
						scramble = true,
					}))
				end
				record.guardian = true
			else
				-- Field mob: the next wind-up starts `delay` later (only ever later).
				local before = enemy.readyAt or 0
				enemy.readyAt = math.max(before, now) + delay
				record.readyBefore, record.readyAfter = before, enemy.readyAt
			end
			scrambled[enemy] = record
			count += 1
			if ctx.isStudio then
				ctx.record(ctx.studioLog, { kind = "Scramble", castId = cast.info.castId, kit = cast.kitId, enemy = enemy.id,
					guardian = enemy.guardian == true, at = now, part = partIndex, readyBefore = record.readyBefore,
					readyAfter = record.readyAfter, inWindup = enemy.cast ~= nil and not enemy.cast.resolved,
					impactAt = enemy.cast and enemy.cast.impactAt or nil }, 400)
			end
		end
	end
	if #staggers > 0 then
		ctx.emitVerb(cast, "Stagger", staggers, cast.origin, now, partIndex)
	end
	return count
end

local function step(now)
	if next(scrambled) == nil then
		return
	end
	for enemy in scrambled do
		isScrambled(enemy, now)
	end
end

return {
	name = "scramble",
	accept = function(ctx, cast, op, now, _tailUntil)
		step(now)
		local info = { delay = op.delay or 0.8, lifetime = op.lifetime or 5, enemies = {} }
		local candidates = ctx.candidates(cast)
		for _, enemy in candidates do
			if isScrambled(enemy, now) then
				table.insert(info.enemies, { id = enemy.id, untilAt = scrambled[enemy].untilAt })
			end
		end
		if type(op.arc) == "table" and cast.hooks then
			local kitId = cast.kitId
			local taken = ctx.Hooks.TakeMarks(cast.hooks, function(mark)
				return type(mark.data) == "table" and mark.data.kit == kitId
			end, now)
			if #taken > 0 then
				local part = firstPart(cast)
				local inZone = {}
				for _, enemy in candidates do
					inZone[enemy] = true
				end
				local marks, ids, footprints = {}, {}, {}
				local radius = op.arc.radius or 5
				local floorY = (part and part.footprint and part.footprint.origin and part.footprint.origin.Y) or cast.origin.Y
				for _, mark in taken do
					local enemy = mark.enemy
					local pos = positionOf(enemy)
					if part and inZone[enemy] and pos and live(enemy, mark.generation) then
						table.insert(marks, { enemy = enemy, generation = mark.generation })
						table.insert(ids, enemy.id)
						table.insert(footprints, ctx.Tokens.Describe(arcDisc(ctx, cast, pos, floorY, radius)))
					end
				end
				if part then
					cast.scrambleArcs = { part = part.index, marks = marks, share = op.arc.share or 0.25, radius = radius, floorY = floorY }
				end
				info.arcs = { at = part and part.at or nil, part = part and part.index or nil, ids = ids, footprints = footprints,
					taken = #taken }
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "scramble", phase = "arcs", taken = #taken, arcs = #ids })
				ctx.Hooks.Publish(cast.hooks, now)
			end
		end
		ctx.setHook(cast, "scramble", info)
		return nil
	end,
	part = function(ctx, cast, part, op, partResults, now, params)
		local arcs = cast.scrambleArcs
		if arcs and arcs.part == part.index and not arcs.done then
			arcs.done = true
			local candidates = ctx.candidates(cast)
			local damage = cast.fullDamage * arcs.share
			local total = 0
			for _, m in arcs.marks do
				local enemy = m.enemy
				local pos = positionOf(enemy)
				if pos and live(enemy, m.generation) then
					local fp = arcDisc(ctx, cast, pos, arcs.floorY, arcs.radius)
					local struck = {}
					for _, f in ctx.Footprints.Query(fp, candidates, params) do
						local r = ctx.applyDamage(cast, now, f.enemy, f.point, damage, "scrambleArc")
						if r then
							table.insert(partResults, r)
							table.insert(struck, r)
						end
					end
					total += #struck
					ctx.pulse(cast, part, now, pos, struck, { scramble = { arc = true, targetId = enemy.id, footprint = ctx.Tokens.Describe(fp) } })
					if ctx.isStudio then
						ctx.record(ctx.studioLog, { kind = "ScrambleArc", castId = cast.info.castId, kit = cast.kitId,
							target = enemy.id, struck = #struck, at = now, part = part.index }, 400)
					end
				end
			end
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "scramble", phase = "arcStrike", part = part.index, arcs = #arcs.marks, hits = total })
		end
		local count = scrambleResults(ctx, cast, op, partResults, now, part.index)
		if count > 0 then
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "scramble", part = part.index, scrambled = count })
		end
		return false
	end,
}
