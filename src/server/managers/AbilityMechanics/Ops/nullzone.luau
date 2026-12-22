--!nonstrict
-- Hook op "nullzone" (E05 Nullcrow, "Null zones"; Phase 4 batch 7, owner claude-ability-e05-1210, approved by the batch 7
-- lead 10 Dec). A child of AbilityMechanics/Ops behind package 2's loader (README at the end of init.luau); init is not
-- edited. Inert for every kit whose rows and beats do not name the op. Numbers are proposals: E05 batch 7.
--
-- Kit line: "Its moves leave grey zones for 5 s where colour is gone. Enemies inside a zone cannot use special attacks
-- and their wind-ups are slowed."
--   { op = "nullzone", lifetime = 5, delay = 0.6, every = 0.25, part = n? }   (rows and M1 beats)
-- accept: publishes abilityKit.hook.nullzone = { lifetime, delay, every, zones = { { id, footprint, plantedAt, expiresAt } } }
--   (this caster's live zones in the caster's current zone), so clients redraw zones an earlier cast planted.
-- part: at each damaging part's contact (or only MULTI part `part`) ONE grey zone is planted over that part's own placed
--   footprint (fan, lane, disc: the drawn front), kind "NullZone" through Hooks.Plant (tick = every, lifetime), with
--   the caster's zone and the enemy generations of that zone. One CastPulse beat = "nullzone",
--   zones = { { id, footprint (Tokens.Describe), plantedAt, expiresAt } } tells clients the planting time. No damage.
-- tick ("NullZone"): every `every` s each zone queries every enemy of its planted zone and generation inside its
--   footprint (Footprints.Query, no target or hit cap). An enemy not already nulled this cast cycle is nulled now:
--   * a field mob's NEXT wind-up starts `delay` s later: enemy.readyAt = max(enemy.readyAt, now) + delay (scramble's
--     pattern: only ever later, never cleared; a wind-up already in progress finishes as planned);
--   * a guardian (boss) takes only Enemies.Stagger (the owner's boss rule, 0.3 s at most once per 8 s), sent as a
--     Stagger CastVerb so EnemyReaction draws it.
--   One delay per enemy per enemy cast cycle, shared by every live zone of every caster, so overlapping zones never
--   stack into suppression: the record re-arms only when the enemy has begun a NEW cast since it was nulled (its
--   enemy.cast changed to a cast other than the one it held then), or it died or respawned. A CastPulse beat =
--   "nullzone" with nulled = { ids } goes out per tick that nulled anyone.
--   "Cannot use special attacks" is NOT built: suppressing enemy specials outright is a shared enemy seam, ruled out
--   of scope for batch 7 by the lead (10 Dec) and recorded as an owner-open deviation.
-- Area scope (owner, 29 Nov): when the caster has left the zone's area the zone expires at once and nulls nothing.
-- Live budget: at most MAX_LIVE zones per caster (casterKey); planting past it expires the oldest first. This is a
--   count of ZONES, never a cap on the enemies a zone queries or nulls (lead condition 1, 10 Dec).
-- Studio: every null is recorded in the mechanics Studio log (kind "NullZone"), with readyAt before and after.
-- No hit or target cap anywhere; damage is held (the op adds no damage and scales none).

local Workspace = game:GetService("Workspace")

local KIND = "NullZone"
local MAX_LIVE = 24 -- proposal: zones per caster (an M1 string plants one per beat; a full rotation about 8)

local M = { name = "nullzone" }

local nulled = {} -- [enemy] = { generation, castRef, at, zoneId }
local liveByCaster = {} -- [casterKey] = { zone objects, oldest first }

local function live(enemy)
	return enemy and enemy.hp > 0 and not enemy.respawnAt and not enemy.koAt
end

local function isNulled(enemy)
	local s = nulled[enemy]
	if not s then
		return false
	end
	if enemy.generation ~= s.generation or not live(enemy) or (enemy.cast ~= nil and enemy.cast ~= s.castRef) then
		nulled[enemy] = nil
		return false
	end
	return true
end

local function liveZones(key, now)
	local list = liveByCaster[key]
	if not list then
		return {}
	end
	for index = #list, 1, -1 do
		if now >= list[index].expiresAt then
			table.remove(list, index)
		end
	end
	if #list == 0 then
		liveByCaster[key] = nil
		return {}
	end
	return list
end

local function describe(ctx, object)
	return { id = object.id, footprint = ctx.Tokens.Describe(object.footprint), plantedAt = object.plantedAt,
		expiresAt = object.expiresAt }
end

local function pulse(ctx, cast, point, now, extra)
	local payload = {
		castId = cast.info.castId,
		action = cast.info.action,
		ownerId = cast.info.ownerId,
		kit = cast.info.kit,
		kitId = cast.kitId,
		point = point,
		impactAt = now,
		targets = {},
		beat = "nullzone",
		migrated = true,
	}
	for k, v in extra do
		payload[k] = v
	end
	ctx.send(cast, "CastPulse", payload)
end

function M.accept(ctx, cast, op, now, _tailUntil)
	local info = { lifetime = op.lifetime or 5, delay = op.delay or 0.6, every = op.every or 0.25, zones = {} }
	for _, object in liveZones(cast.casterKey, now) do
		if object.zone == cast.info.zone then
			table.insert(info.zones, describe(ctx, object))
		end
	end
	ctx.setHook(cast, "nullzone", info) -- rides to clients as abilityKit.hook.nullzone
	return nil
end

function M.part(ctx, cast, part, op, _partResults, now, _params)
	local fp = part.footprint
	if type(fp) ~= "table" then
		return false
	end
	local generations = {}
	for _, enemy in ctx.Enemies.Candidates(cast.owner, cast.info.zone) do
		generations[enemy.id] = enemy.generation
	end
	local lifetime = math.clamp(op.lifetime or 5, 1, 8)
	local object = ctx.Hooks.Plant(cast.hooks, {
		kind = KIND,
		position = fp.origin,
		footprint = fp,
		lifetime = lifetime,
		tick = math.clamp(op.every or 0.25, 0.1, 1),
		delay = math.max(0, op.delay or 0.6),
		cast = cast,
		generations = generations,
		zone = cast.info.zone,
		castId = cast.info.castId,
	}, now)
	local key = cast.casterKey
	local list = liveZones(key, now)
	liveByCaster[key] = list
	table.insert(list, object)
	local expired = {}
	while #list > MAX_LIVE do -- zone count only (lead condition 1): never a cap on enemies
		local oldest = table.remove(list, 1)
		oldest.expiresAt = now
		ctx.Hooks.Remove(cast.hooks, oldest)
		table.insert(expired, oldest.id)
	end
	M.stats.maxLive = math.max(M.stats.maxLive, #list)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "nullzone", part = part.index, zone = object.id, live = #list, expired = #expired })
	pulse(ctx, cast, fp.origin, now, {
		zones = { describe(ctx, object) },
		expired = if #expired > 0 then expired else nil,
	})
	return false -- no counter changed
end

M.stats = { ticks = 0, nulls = 0, staggers = 0, micros = 0, maxMicros = 0, maxLive = 0 }
local IS_STUDIO = game:GetService("RunService"):IsStudio()

local function tick(ctx, _state, object, at)
	local t0 = os.clock()
	local cast = object.cast
	local now = Workspace:GetServerTimeNow()
	local zone = ctx.ZoneOf(cast.owner)
	if zone ~= nil and zone ~= object.zone then
		object.expiresAt = now -- the caster left this zone's area: it nulls nothing more
		return
	end
	local ids, staggers = {}, {}
	local params = ctx.SolidParams()
	for _, hit in ctx.Footprints.Query(object.footprint, ctx.Enemies.Candidates(cast.owner, object.zone, object.generations), params) do
		local enemy = hit.enemy
		if live(enemy) and not isNulled(enemy) then
			local record = { generation = enemy.generation, castRef = enemy.cast, at = now, zoneId = object.id }
			if enemy.guardian then
				-- Boss rule: Stagger only (0.3 s, once per 8 s; Enemies.Stagger enforces it and returns nil inside it).
				local stagger = ctx.Enemies.Stagger(enemy, object.generations[enemy.id] or enemy.generation, now)
				if stagger then
					local from = hit.point or object.position
					table.insert(staggers, ctx.Events.VerbTarget(enemy.id, true, from, from, 0, ctx.Enemies.STAGGER_DELAY or 0.3, {
						delayed = stagger.delayed,
						nextAt = stagger.nextAt,
						nullzone = true,
					}))
					M.stats.staggers += 1
				end
				record.guardian = true
			else
				-- Field mob: the next wind-up starts `delay` later (only ever later).
				local before = enemy.readyAt or 0
				enemy.readyAt = math.max(before, now) + object.delay
				record.readyBefore, record.readyAfter = before, enemy.readyAt
			end
			nulled[enemy] = record
			table.insert(ids, enemy.id)
			M.stats.nulls += 1
			if ctx.isStudio then
				ctx.record(ctx.studioLog, { kind = "NullZone", castId = object.castId, kit = cast.kitId, zone = object.id,
					enemy = enemy.id, guardian = enemy.guardian == true, at = now, readyBefore = record.readyBefore,
					readyAfter = record.readyAfter, inWindup = enemy.cast ~= nil and not enemy.cast.resolved }, 400)
			end
		end
	end
	if #staggers > 0 then
		pcall(ctx.emitVerb, cast, "Stagger", staggers, object.position, now, 1)
	end
	if #ids > 0 then
		pulse(ctx, cast, object.position, now, { zoneId = object.id, nulled = ids })
	end
	object.ticks = (object.ticks or 0) + 1
	local micros = (os.clock() - t0) * 1e6
	M.stats.ticks += 1
	M.stats.micros += micros
	M.stats.maxMicros = math.max(M.stats.maxMicros, micros)
	if IS_STUDIO and M.stats.ticks % 20 == 0 then
		-- Studio-only measurement: tick count, nulls, mean and max server cost, the most live zones of one caster.
		Workspace:SetAttribute("NullZoneOpStats", string.format("ticks=%d nulls=%d staggers=%d avgUs=%.1f maxUs=%.1f maxLive=%d",
			M.stats.ticks, M.stats.nulls, M.stats.staggers, M.stats.micros / M.stats.ticks, M.stats.maxMicros, M.stats.maxLive))
	end
end

M.tick = { [KIND] = tick }

return M
