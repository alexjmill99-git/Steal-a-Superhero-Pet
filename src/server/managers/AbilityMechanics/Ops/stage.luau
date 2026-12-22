-- Ops/stage.luau: hook op "stage" (S16 Verdigris, batch 3). init calls run() at its old place in accept(); the per-part
-- stages go through the part seam.
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Enemies, Events, Footprints, Hooks, Tokens, Verbs, applyDamage, emitVerb, setHook

local function bind(ctx)
	Enemies, Events, Footprints, Hooks, Tokens, Verbs, applyDamage, emitVerb, setHook = ctx.Enemies, ctx.Events, ctx.Footprints, ctx.Hooks, ctx.Tokens, ctx.Verbs, ctx.applyDamage, ctx.emitVerb, ctx.setHook
end

-- Hook op "stage" (S16 Verdigris "Patina"; batch 3 registry, owner S16, approved by the batch 3 lead 1 Dec; reused by
-- L18 Goldchirr's gilding and L03's stasis steps). Per-enemy stages kept on the caster's Hooks state, by `key`:
--   { op = "stage", key, need = 3, amount = 1, lifetime = 6, verb = "Freeze" | "Stun", duration?, mark = true,
--     markLifetime?, slow = bool?, part = n? }
--     After each damaging part, every enemy that part damaged gains `amount` stages (generation-checked; the lifetime
--     refreshes; the value is clamped at `need`, which counts stages, not targets). Below `need` with `slow`, each step
--     applies the existing Slow verb. Reaching `need` applies `verb` for `duration` through Verbs.OnHits (bosses and
--     guardians Flinch and Stagger as for every Freeze/Stun) and, with `mark`, a Hooks Mark { kit, stage = key } for
--     `markLifetime`. The enemy holds at `need` until that Mark is consumed (baseline `markBonus` with `factor` and
--     `consume = true` reads it, which is how a kit adds a bonus on the next hit) or expires; it then resets to 0.
--   { op = "stage", key, strip = true, scope = "part" | "zone", burst = { radius = 8, share = 0.5 }, clip = bool?, part = n? }
--     Every enemy of the caster's current zone carrying a live stage of `key` (inside the part's footprint, or anywhere
--     in the zone with scope = "zone") loses its stages and its stage Mark and bursts: a D-S disc of `radius` at it,
--     every enemy inside takes cast.unit x share x stage/need (held damage; no cap: overlapping bursts all land).
--     With `clip`, a burst hits only enemies inside the stripping part's footprint (a field-wide set piece whose
--     picture ends at the field edge).
-- Events (one Mark CastVerb per part): enemy-less targets { phase = "stage", stageOf = id, key, stage, need, statue?,
-- stripped?, radius? } (inert to EnemyReaction, S10's `strike` convention), a Mark apply target per new statue, and per
-- burst hit { phase = "detonate", stage = key, source = id, damage }. At acceptance the caster's live stages of every
-- key its row names ride to clients as abilityKit.hook.stage = { [key] = { need, enemies = { [id] = stage } } }.
-- Inert for any kit whose rows name no stage op. Zone-scoped through the part queries; no hit or target cap.
local function stageLive(hooks, key, id, now)
	local list = hooks.stages and hooks.stages[key]
	local entry = list and list[id]
	if not entry then
		return nil
	end
	local enemy = entry.enemy
	local dead = now >= entry.expiresAt or enemy.hp <= 0 or enemy.generation ~= entry.generation or enemy.respawnAt
	if not dead and entry.mark and hooks.marks[id] ~= entry.mark then
		dead = true -- the statue's Mark was consumed (markBonus) or replaced: the stage resets
	end
	if dead then
		list[id] = nil
		return nil
	end
	return entry
end

local function runStageHook(cast, ops, now)
	local out
	for _, op in ops or {} do
		if op.op == "stage" and op.key then
			out = out or {}
			if not out[op.key] then
				local enemies = {}
				for id in (cast.hooks.stages and cast.hooks.stages[op.key]) or {} do
					local entry = stageLive(cast.hooks, op.key, id, now)
					if entry then
						enemies[tostring(id)] = entry.stage
					end
				end
				out[op.key] = { need = op.need or 3, enemies = enemies }
			end
		end
	end
	if out then
		setHook(cast, "stage", out) -- rides to clients as abilityKit.hook.stage
	end
end

-- Hook op "stage" per part (see runStageHook above for the semantics). Returns true when anything changed.
local function stageGain(cast, part, op, partResults, now)
	local hooks = cast.hooks
	local key, need = op.key, op.need or 3
	hooks.stages = hooks.stages or {}
	local list = hooks.stages[key]
	if not list then
		list = {}
		hooks.stages[key] = list
	end
	local targets, statues, slowed, seen = {}, {}, {}, {}
	cast.hookLog = cast.hookLog or {}
	for _, result in partResults do
		local id = result.enemyId
		if id == nil or result.stageBurst then
			continue
		end
		local enemy = Enemies.ById(cast.owner, id)
		if not enemy or enemy.hp <= 0 or enemy.generation ~= cast.generations[id] or enemy.respawnAt then
			continue
		end
		local entry = stageLive(hooks, key, id, now)
		if entry and entry.stage >= need then
			continue -- a statue holds until its Mark goes
		end
		local before = entry and entry.stage or 0
		local stage = math.min(need, before + (op.amount or 1))
		entry = entry or { enemy = enemy, generation = enemy.generation }
		entry.stage = stage
		entry.expiresAt = now + (op.lifetime or 6)
		list[id] = entry
		local statue = stage >= need
		if statue then
			table.insert(statues, { enemy = enemy })
			if op.mark ~= false then
				local lifetime = Verbs.Clamp("Mark", "lifetime", op.markLifetime or op.lifetime or 6)
				Hooks.Mark(hooks, enemy, enemy.generation, { castId = cast.info.castId, kit = cast.kitId, stage = key }, lifetime, now)
				entry.mark = hooks.marks[id]
				entry.expiresAt = now + lifetime
				local from = enemy.root.Position
				table.insert(targets, Events.VerbTarget(id, enemy.guardian, from, from, 0, lifetime, { phase = "apply", stage = key }))
			end
		elseif op.slow and not seen[id] then
			table.insert(slowed, { enemy = enemy })
		end
		seen[id] = true
		local at = enemy.root.Position
		table.insert(targets, Events.VerbTarget(nil, false, at, at, 0, 0, {
			phase = "stage",
			stageOf = id,
			key = key,
			stage = stage,
			need = need,
			statue = statue or nil,
		}))
		table.insert(cast.hookLog, { op = "stage", key = key, enemy = id, stage = stage, statue = statue })
	end
	if #targets == 0 then
		return false
	end
	emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	if #statues > 0 and op.verb then
		for _, group in Verbs.OnHits({
			generations = cast.generations,
			footprint = part.footprint,
			hooks = hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = op.verb, duration = op.duration } }, statues, now) do
			emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index)
		end
	end
	if #slowed > 0 then
		for _, group in Verbs.OnHits({
			generations = cast.generations,
			footprint = part.footprint,
			hooks = hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Slow" } }, slowed, now) do
			emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index)
		end
	end
	return true
end

local function stageStrip(cast, part, op, partResults, now, params)
	local hooks = cast.hooks
	local key, need = op.key, op.need or 3
	local list = hooks.stages and hooks.stages[key]
	if not list then
		return false
	end
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	local inZone = {}
	for _, enemy in candidates do
		inZone[enemy] = true
	end
	local fp = part.footprint
	local burst = op.burst or {}
	local radius = burst.radius or 8
	local share = burst.share or 0.5
	local ids = {}
	for id in list do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	for _, id in ids do
		local entry = stageLive(hooks, key, id, now)
		local source = entry and entry.enemy
		if not source or not inZone[source] then
			continue -- outside the caster's current zone: left as it is
		end
		if op.scope ~= "zone" and not Tokens.OverlapsBox(fp, source.hull.CFrame, source.hull.Size) then
			continue
		end
		list[id] = nil
		if entry.mark and hooks.marks[id] == entry.mark then
			hooks.marks[id] = nil
		end
		local centre = source.root.Position
		local floor = Vector3.new(centre.X, fp.origin.Y, centre.Z)
		table.insert(targets, Events.VerbTarget(nil, false, floor, floor, 0, 0, {
			phase = "stage",
			stageOf = id,
			key = key,
			stage = 0,
			need = need,
			stripped = entry.stage,
			radius = radius,
		}))
		local burstFp = Tokens.Place({ token = "D-S" }, { caster = floor }, cast.direction)
		burstFp.radius = radius
		local damage = cast.unit * share * (entry.stage / need)
		local hits = 0
		for _, hit in Footprints.Query(burstFp, candidates, params) do
			if op.clip and not Tokens.OverlapsBox(fp, hit.enemy.hull.CFrame, hit.enemy.hull.Size) then
				continue -- `clip`: a burst never reaches past the stripping part's own footprint
			end
			local result = applyDamage(cast, now, hit.enemy, hit.point, damage, "stageBurst")
			if result then
				hits += 1
				table.insert(partResults, result)
				table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, floor, hit.point, 0, 0, {
					phase = "detonate",
					stage = key,
					source = id,
					damage = result.damage,
				}))
			end
		end
		table.insert(cast.hookLog, { op = "stage", key = key, strip = id, stage = entry.stage, hits = hits })
	end
	if #targets == 0 then
		return false
	end
	emitVerb(cast, "Mark", targets, fp.origin, now, part.index)
	return true
end

return {
	name = "stage",
	bind = bind,
	run = runStageHook, -- accept(): abilityKit.hook.stage
	part = function(_ctx, cast, part, op, partResults, now, params)
		if not op.key then
			return nil
		end
		if op.strip then
			return stageStrip(cast, part, op, partResults, now, params)
		end
		return stageGain(cast, part, op, partResults, now)
	end,
}
