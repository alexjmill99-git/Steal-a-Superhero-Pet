-- Hook op "delay" (S31 Blueflash, Delay; batch 4 registry op, approved by the batch 4 lead 2 Dec 03:45).
-- Loaded by package 2's Ops loader (coordinator ruling #3751). Inert for every kit whose row or beat does not name
-- { op = "delay" }: every seam below runs only for such a cast.
--
--   { op = "delay", perLight = 0.1, wait = 6, flashes = { { at, scope = "own" | "here" | "all", along = { a, b }? } } }
--
-- Nothing hits at once. At acceptance every damaging part of the cast is HELD (`part.held = true`, the generic flag
-- package 2's contact() honours: a held part skips its own query, damage and verbs and still reaches the part seam),
-- and one share-0 FLASH part is inserted per `flashes` entry, `at` seconds after the first damaging frame (the MULTI
-- `at` convention), on the footprint of the cast's latest damaging part at or before that time. With no `flashes`, one
-- flash lands 0.5 s after the last damaging part, scope "own". tailUntil = last flash + the row's `tail`.
--
-- Landing (a held part with share > 0): every enemy of the caster's current zone in the part's footprint takes one
-- LIGHT (no cap; overlapping parts give it several) holding fullDamage x share. Event: one Mark CastVerb, per enemy
-- { phase = "apply", delay = true, light = id, lights = count on it } (enemyId set, no `ground`).
-- Flash (a flash part): the lights it takes are
--   own  = this cast's lights;  here = every light of this caster on enemies whose hull overlaps the flash footprint
--   (`along` clips a lane or path to that fraction of its length);  all = every live light of this caster.
-- The cast's last flash also takes its own leftovers. Each enemy holding n flashing lights takes ONE hit of
-- sum(held) x (1 + perLight x (n - 1)) through applyDamage (tag "flashed"; crits and markBonus as any hit). No cap.
-- Zone scope: a flashing light whose enemy is not alive in the caster's CURRENT zone (ctx.ZoneOf) with the light's generation is
-- dropped without damage. A light not flashed within `wait` s (only after a canceled cast) is dropped.
-- Events: one Mark CastVerb, per enemy { phase = "detonate", delay = true, lights = n, ids = { ... }, damage } or
-- { phase = "detonate", delay = true, skipped = true, ids } for dropped lights.
-- Clients: abilityKit.hook.delay = { perLight, wait, flashes = { { part, at, scope, along? } } } (server clock `at`).
-- Lights live on the caster's Hooks state (cast.hooks.delayLights), so Hooks.Clear on PlayerRemoving drops them.
-- The op strikes only enemies the cast's own parts lit, so it publishes no footprints (H4).

local DEFAULT_WAIT = 6
local DEFAULT_PER_LIGHT = 0.1
local DEFAULT_HOLD = 0.5

-- ctx helpers by name (package 2's ctx table, README at the Ops loader in init). Resolved per call so a renamed
-- field fails loudly in Studio.
local function need(ctx, ...)
	for _, name in { ... } do
		local fn = ctx[name]
		if fn ~= nil then
			return fn
		end
	end
	error("[delay] ctx is missing " .. table.concat({ ... }, " / "))
end

local function sortParts(ctx, parts)
	local rephase = ctx.rephase or ctx.Rephase
	if rephase then
		rephase(parts)
		return
	end
	table.sort(parts, function(a, b)
		return if a.at == b.at then a.index < b.index else a.at < b.at
	end)
	for ordinal, part in parts do
		part.phase = if ordinal > 1 and parts[ordinal - 1].at < part.at then ordinal else nil
	end
end

local function log(cast, entry)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, entry)
end

-- The caster's light book: { [enemyId] = { enemy, generation, list = { light } } }.
local function book(hooks)
	hooks.delayLights = hooks.delayLights or {}
	return hooks.delayLights
end

local function nextId(hooks)
	hooks.delaySerial = (hooks.delaySerial or 0) + 1
	return tostring(hooks.key or "c") .. ":L" .. hooks.delaySerial
end

local function prune(rec, now)
	local dropped = 0
	for i = #rec.list, 1, -1 do
		if now >= rec.list[i].expiresAt then
			table.remove(rec.list, i)
			dropped += 1
		end
	end
	return dropped
end

-- A lane or path clipped to the fraction `along` = { a, b } of its length (G14: clip in the hit test).
local function clipped(fp, along)
	if not along or (fp.kind ~= "lane" and fp.kind ~= "path") or not fp.length then
		return fp
	end
	local a, b = math.clamp(along[1] or 0, 0, 1), math.clamp(along[2] or 1, 0, 1)
	local copy = table.clone(fp)
	copy.origin = fp.origin + fp.direction * (fp.length * a)
	copy.length = fp.length * math.max(0, b - a)
	copy.kind = "lane"
	copy.points = nil
	return copy
end

local Op = { name = "delay" }

function Op.accept(ctx, cast, op, now, tailUntil)
	if cast.delay then
		return tailUntil -- one delay op per cast
	end
	local landing = {}
	for _, part in cast.parts do
		part.held = true
		table.insert(landing, part)
	end
	if #landing == 0 then
		return tailUntil
	end
	table.sort(landing, function(a, b)
		return a.at < b.at
	end)
	local flashes = op.flashes
	if not flashes or #flashes == 0 then
		flashes = { { at = landing[#landing].at - cast.contactAt + (op.hold or DEFAULT_HOLD), scope = op.holdScope or "own" } }
	end
	local info = { perLight = op.perLight or DEFAULT_PER_LIGHT, wait = op.wait or DEFAULT_WAIT, flashes = {} }
	local lastAt = -math.huge
	local flashParts = {}
	for i, f in flashes do
		local at = cast.contactAt + (f.at or DEFAULT_HOLD)
		local base = landing[1]
		for _, part in landing do
			if part.at <= at + 1e-6 then
				base = part
			end
		end
		local part = {
			index = #cast.parts + 1,
			footprint = base.footprint,
			at = at,
			endsAt = at,
			share = 0,
			verbs = {},
			held = true,
			delayFlash = { scope = f.scope or "own", along = f.along, ordinal = i },
		}
		table.insert(cast.parts, part)
		table.insert(flashParts, part)
		table.insert(info.flashes, { part = part.index, at = at, scope = part.delayFlash.scope, along = f.along })
		lastAt = math.max(lastAt, at)
	end
	-- The cast's last flash (latest time) also takes its own leftovers.
	local last = flashParts[1]
	for _, part in flashParts do
		if part.at >= last.at then
			last = part
		end
	end
	last.delayFlash.last = true
	sortParts(ctx, cast.parts)
	tailUntil = math.max(tailUntil, lastAt + ((cast.spec and cast.spec.tail) or 0.5))
	cast.tailUntil = tailUntil
	cast.delay = { op = op, perLight = info.perLight, wait = info.wait }
	need(ctx, "setHook", "SetHook")(cast, "delay", info) -- rides to clients as abilityKit.hook.delay
	log(cast, { op = "delay", phase = "accept", held = #landing, flashes = #flashParts, lastFlashAt = lastAt, tailUntil = tailUntil })
	return tailUntil
end

local function land(ctx, cast, part, now, params, partResults)
	local Enemies, Footprints = ctx.Enemies, ctx.Footprints
	local hooks = cast.hooks
	local lights = book(hooks)
	local wait = cast.delay.wait
	local Events = ctx.Events
	local held = (cast.fullDamage or cast.damage or 0) * part.share
	local targets = {}
	local count = 0
	for _, hit in Footprints.Query(part.footprint, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
		local enemy = hit.enemy
		local rec = lights[enemy.id]
		if rec and (rec.enemy ~= enemy or rec.generation ~= enemy.generation) then
			rec = nil -- respawned: its old lights died with it
		end
		if not rec then
			rec = { enemy = enemy, generation = enemy.generation, list = {} }
			lights[enemy.id] = rec
		end
		prune(rec, now)
		local light = { id = nextId(hooks), held = held, castId = cast.info.castId, landedAt = now, expiresAt = now + wait }
		table.insert(rec.list, light)
		count += 1
		table.insert(targets, Events.VerbTarget(enemy.id, enemy.guardian, hit.point, hit.point, 0, wait, {
			phase = "apply",
			delay = true,
			light = light.id,
			lights = #rec.list,
		}))
	end
	if #targets > 0 then
		need(ctx, "emitVerb", "EmitVerb")(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	log(cast, { op = "delay", phase = "land", part = part.index, lights = count, held = held })
	return count > 0
end

local function flash(ctx, cast, part, now, params, partResults)
	local Enemies, Tokens, Events = ctx.Enemies, ctx.Tokens, ctx.Events
	local applyDamage = need(ctx, "applyDamage", "ApplyDamage")
	local spec = part.delayFlash
	local hooks = cast.hooks
	local lights = book(hooks)
	local castId = cast.info.castId
	-- The caster's CURRENT zone (ZoneOf; the acceptance zone when no session is known).
	local zone = cast.info.zone
	if ctx.ZoneOf and cast.owner then
		local current = ctx.ZoneOf(cast.owner)
		if current ~= nil then
			zone = current
		end
	end
	local zoneSet = {}
	for _, enemy in Enemies.Candidates(cast.owner, zone) do
		zoneSet[enemy] = true
	end
	local fp = if spec.scope == "here" then clipped(part.footprint, spec.along) else nil
	local targets = {}
	local struck, dropped, flashed = 0, 0, 0
	for enemyId, rec in lights do
		local expired = prune(rec, now)
		dropped += expired
		local take = {}
		local enemy = rec.enemy
		local here = false
		if fp and enemy.hull and enemy.hull.Parent ~= nil then
			here = Tokens.OverlapsBox(fp, enemy.hull.CFrame, enemy.hull.Size)
		end
		for i = #rec.list, 1, -1 do
			local light = rec.list[i]
			local own = light.castId == castId
			if spec.scope == "all" or (spec.scope == "own" and own) or (spec.scope == "here" and here) or (spec.last and own) then
				table.insert(take, 1, light)
				table.remove(rec.list, i)
			end
		end
		if #rec.list == 0 then
			lights[enemyId] = nil
		end
		if #take == 0 then
			continue
		end
		local ids = {}
		local sum = 0
		for _, light in take do
			table.insert(ids, light.id)
			sum += light.held
		end
		local alive = zoneSet[enemy] == true and enemy.generation == rec.generation and enemy.hp > 0
		if not alive then
			dropped += #take
			table.insert(targets, Events.VerbTarget(enemyId, enemy.guardian, enemy.root and enemy.root.Position or part.footprint.origin, nil, 0, 0, {
				phase = "detonate",
				delay = true,
				skipped = true,
				ids = ids,
			}))
			continue
		end
		local n = #take
		local damage = sum * (1 + cast.delay.perLight * (n - 1))
		if cast.generations[enemy.id] == nil then
			cast.generations[enemy.id] = rec.generation -- lit by a later cast of this caster: let this cast strike it
		end
		local point = enemy.root.Position
		local result = applyDamage(cast, now, enemy, point, damage, "flashed")
		flashed += n
		if result then
			struck += 1
			table.insert(partResults, result)
		end
		table.insert(targets, Events.VerbTarget(enemy.id, enemy.guardian, point, point, 0, 0, {
			phase = "detonate",
			delay = true,
			lights = n,
			ids = ids,
			damage = result and result.damage or 0,
		}))
	end
	if #targets > 0 then
		need(ctx, "emitVerb", "EmitVerb")(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	log(cast, { op = "delay", phase = "flash", part = part.index, scope = spec.scope, last = spec.last == true, lights = flashed, struck = struck, dropped = dropped })
	return #targets > 0
end

function Op.part(ctx, cast, part, op, partResults, now, params)
	if not cast.delay or not part.held then
		return false
	end
	local changed = false
	if (part.share or 0) > 0 then
		changed = land(ctx, cast, part, now, params, partResults) or changed
	end
	if part.delayFlash then
		changed = flash(ctx, cast, part, now, params, partResults) or changed
	end
	return changed
end

return Op
