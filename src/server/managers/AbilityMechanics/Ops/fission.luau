--!nonstrict
-- Hook op "fission" (E03 Fission Newt, "Chain reaction"; batch 7 registry, owner E03, claude-ability-e03-1210). Ops/ child
-- module behind package 2's loader (README at the end of AbilityMechanics/init): accept and part seams only, no init edit.
--
--   { op = "fission", share = 0.5, radius = 10, lifetime = 6, part = n? }          every row and M1 beat of the E03 kit
--   { op = "fission", detonate = "zone", share = 0.5, radius = 10, lifetime = 6, part = n }   the Q's ring part
--
-- Charges are kept on the caster's Hooks state (one per caster: the avatar and each team pet keep their own), keyed by
-- enemy id: { enemy, generation, expiresAt, zone, armedAt }. A charge dies with its enemy (hp, generation, respawn) or at
-- expiresAt.
-- PART (after each damaging part's contact): every distinct enemy this part hit (results tagged `fission` excluded)
--   - holding a live charge armed before this part -> bursts;
--   - otherwise gains a charge for `lifetime` s (re-charging refreshes it).
--   With `detonate = "zone"`, every live armed charge of the caster's current zone bursts as well, wherever it is.
-- BURST: a D-S disc of `radius` at the enemy's feet strikes every enemy of the caster's current zone inside it (the source
--   included) for cast.fullDamage x part.share x `share` (held damage, no hit or target cap; results tagged `fission`
--   join partResults). Every enemy a burst hits that holds an armed charge and has not burst in this cast bursts in turn
--   (breadth-first chain, no cap); every other enemy it hits gains a charge. An enemy bursts at most once per cast, and a
--   charge placed during a part arms only at that part's end, so one part never chains through a crowd it just charged.
--   Charges die when the caster leaves their zone (dropped at its next cast elsewhere; lead approval 10 Dec).
-- Events: one Mark CastVerb per part: enemy-less targets (inert to EnemyReaction, S10/S16 convention)
--   { phase = "fission", key = "Fission", chargeOf = id, expiresAt } per new charge,
--   { phase = "fission", key = "Fission", burstOf = id, radius, depth } per burst (depth 0 = hit directly / zone, n = chain
--   step), and per burst hit { phase = "detonate", fission = source id, damage }.
-- ACCEPT: abilityKit.hook.fission = { radius, lifetime, charged = { [tostring(id)] = expiresAt } (armed charges in the
--   caster's zone), footprints = { D-S discs } } (H4: predicted bursts at every armed charge inside a part's footprint,
--   or in the zone for a detonate part; chain steps are not predicted).
-- Studio: Fission.Log keeps the last 64 entries. Inert for every kit whose rows do not name the op.

local Fission = { name = "fission" }
Fission.Log = {}

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Fission.Log, entry)
	if #Fission.Log > 64 then
		table.remove(Fission.Log, 1)
	end
end

-- The caster's charges. Charges planted in another zone die the moment the caster casts outside it (lead condition 2,
-- 10 Dec: they are dropped, not only skipped).
local function chargesOf(cast)
	local hooks = cast.hooks
	hooks.fission = hooks.fission or {}
	local list = hooks.fission
	local zone = cast.info.zone
	for id, entry in list do
		if entry.zone ~= zone then
			list[id] = nil
		end
	end
	return list
end

-- A live charge (or nil, dropping a dead one).
local function live(list, id, now)
	local entry = list[id]
	if not entry then
		return nil
	end
	local enemy = entry.enemy
	if now >= entry.expiresAt or not enemy or enemy.hp <= 0 or enemy.generation ~= entry.generation or enemy.respawnAt then
		list[id] = nil
		return nil
	end
	return entry
end

local function armed(entry, partKey)
	return entry ~= nil and entry.armedAt ~= partKey
end

local function feet(enemy, y)
	local p = enemy.root.Position
	return Vector3.new(p.X, y or p.Y, p.Z)
end

local function burstFootprint(ctx, cast, at, radius)
	local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = at }, cast.direction)
	fp.radius = radius
	return fp
end

function Fission.accept(ctx, cast, op, now, _tailUntil)
	if cast.fissionAccepted then
		return nil -- one hook summary per cast (a row may carry two entries: charge and detonate)
	end
	cast.fissionAccepted = true
	local list = chargesOf(cast)
	local zone = cast.info.zone
	local radius = op.radius or 10
	local info = { radius = radius, lifetime = op.lifetime or 6, charged = {}, footprints = {} }
	local inZone = {}
	for _, enemy in ctx.candidates(cast) do
		inZone[enemy] = true
	end
	local zoneDetonate = {}
	for _, entry in cast.spec.hookOps or {} do
		if entry.op == "fission" and entry.detonate == "zone" then
			zoneDetonate[entry.part or 0] = true
		end
	end
	local ids = {}
	for id in list do
		table.insert(ids, id)
	end
	for _, id in ids do
		local entry = live(list, id, now)
		if entry and entry.zone == zone and inZone[entry.enemy] then
			info.charged[tostring(id)] = entry.expiresAt
			local at = feet(entry.enemy, cast.casterFloor and cast.casterFloor.Y or nil)
			local predicted = false
			for _, part in cast.parts or {} do
				predicted = zoneDetonate[0] or zoneDetonate[part.index]
					or (part.footprint ~= nil and ctx.Tokens.OverlapsBox(part.footprint, entry.enemy.hull.CFrame, entry.enemy.hull.Size))
				if predicted then
					break
				end
			end
			if predicted then
				table.insert(info.footprints, ctx.Tokens.Describe(burstFootprint(ctx, cast, at, radius)))
			end
		end
	end
	ctx.setHook(cast, "fission", info) -- rides to clients as abilityKit.hook.fission
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "fission", phase = "accept", footprints = #info.footprints })
	return nil
end

function Fission.part(ctx, cast, part, op, partResults, now, params)
	local list = chargesOf(cast)
	local zone = cast.info.zone
	local radius = op.radius or 10
	local share = op.share or 0.5
	local lifetime = op.lifetime or 6
	local partKey = tostring(cast.info.castId) .. ":" .. tostring(part.index)
	cast.fissionBurst = cast.fissionBurst or {}
	local burstDone = cast.fissionBurst
	local candidates = ctx.candidates(cast)
	local inZone = {}
	for _, enemy in candidates do
		inZone[enemy] = true
	end
	local floorY = part.footprint and part.footprint.origin and part.footprint.origin.Y or nil
	local targets = {}
	local queue, queued = {}, {}
	cast.hookLog = cast.hookLog or {}

	local function charge(enemy)
		local entry = live(list, enemy.id, now)
		if entry and armed(entry, partKey) then
			return -- armed charges are handled by the burst rule, never refreshed in place
		end
		local fresh = entry == nil
		entry = entry or { enemy = enemy, generation = enemy.generation }
		entry.expiresAt = now + lifetime
		entry.zone = zone
		entry.armedAt = partKey
		list[enemy.id] = entry
		if fresh then
			local at = feet(enemy, floorY)
			table.insert(targets, ctx.Events.VerbTarget(nil, false, at, at, 0, lifetime, {
				phase = "fission", key = "Fission", chargeOf = enemy.id, expiresAt = entry.expiresAt,
			}))
		end
	end

	local function enqueue(enemy, depth)
		if queued[enemy.id] or burstDone[enemy.id] then
			return false
		end
		queued[enemy.id] = true
		table.insert(queue, { enemy = enemy, depth = depth })
		return true
	end

	-- 1. This part's own hits (snapshot first: bursts append to partResults).
	local direct, seen = {}, {}
	for _, result in partResults do
		local id = result.enemyId
		if id ~= nil and not result.fission and not seen[id] then
			seen[id] = true
			local enemy = ctx.Enemies.ById(cast.owner, id)
			if enemy and enemy.hp > 0 and inZone[enemy] and enemy.generation == cast.generations[id] and not enemy.respawnAt then
				table.insert(direct, enemy)
			end
		end
	end
	for _, enemy in direct do
		local entry = live(list, enemy.id, now)
		if armed(entry, partKey) and not burstDone[enemy.id] then
			enqueue(enemy, 0)
		else
			charge(enemy)
		end
	end
	-- 2. A zone detonate: every armed charge of the caster's current zone.
	if op.detonate == "zone" then
		local ids = {}
		for id in list do
			table.insert(ids, id)
		end
		table.sort(ids, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, id in ids do
			local entry = live(list, id, now)
			if entry and armed(entry, partKey) and entry.zone == zone and inZone[entry.enemy] then
				enqueue(entry.enemy, 0)
			end
		end
	end
	-- 3. Bursts, breadth first.
	local head, bursts, hitsTotal = 1, 0, 0
	while head <= #queue do
		local item = queue[head]
		head += 1
		local source = item.enemy
		if burstDone[source.id] or source.hp <= 0 then
			continue
		end
		burstDone[source.id] = true
		list[source.id] = nil -- the charge is spent
		bursts += 1
		local at = feet(source, floorY)
		table.insert(targets, ctx.Events.VerbTarget(nil, false, at, at, 0, 0, {
			phase = "fission", key = "Fission", burstOf = source.id, radius = radius, depth = item.depth,
		}))
		local fp = burstFootprint(ctx, cast, at, radius)
		local damage = cast.fullDamage * (part.share or 1) * share
		local hits = 0
		for _, hit in ctx.Footprints.Query(fp, candidates, params) do
			local enemy = hit.enemy
			local result = ctx.applyDamage(cast, now, enemy, hit.point, damage, "fission")
			if result then
				hits += 1
				table.insert(partResults, result)
				table.insert(targets, ctx.Events.VerbTarget(enemy.id, enemy.guardian, at, hit.point, 0, 0, {
					phase = "detonate", fission = source.id, damage = result.damage,
				}))
			end
			if enemy ~= source and enemy.hp > 0 and not burstDone[enemy.id] then
				local entry = live(list, enemy.id, now)
				if armed(entry, partKey) then
					enqueue(enemy, item.depth + 1)
				elseif not queued[enemy.id] then
					charge(enemy)
				end
			end
		end
		hitsTotal += hits
		table.insert(cast.hookLog, { op = "fission", phase = "burst", enemy = source.id, depth = item.depth, hits = hits })
	end
	if #targets == 0 then
		return false
	end
	local origin = part.footprint and part.footprint.origin or Vector3.zero
	ctx.emitVerb(cast, "Mark", targets, origin, now, part.index)
	log(ctx, { castId = cast.info.castId, part = part.index, direct = #direct, bursts = bursts, hits = hitsTotal, zone = op.detonate == "zone" })
	return true
end

return Fission
