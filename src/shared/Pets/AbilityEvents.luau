-- Event shapes for migrated ability casts on EchowingNet.CastFX (server -> client).
-- Seam: reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md, "Package 2 publishes".
-- Un-migrated casts keep today's payloads. Migrated casts send:
--   CastAccepted  today's fields plus `abilityKit` (the table below) and `migrated = true`
--   CasterMove    once at acceptance when the move relocates its caster (end point already validated)
--   CastVerb      whenever a verb lands (mechanic result, one event per verb per damaging part)
--   CastPulse     per damaging part of a multi-part move and per Burn tick (today's pulse fields)
--   CastResolved  today's fields plus `hits` and `migrated = true`
-- `kit` stays the species ID string on every kind, migrated or not (BatCombatController compares it
-- to the BatKit attribute). The migrated data rides in a separate field named by Events.KIT_FIELD.
-- All times are on the server clock (Workspace:GetServerTimeNow()).
--
-- ── Final field list (29 Nov). Packages 1 and 5 read these; change none without telling the coordinator. ──
-- CastAccepted  castId, ownerId, zone, zoneGeneration, lifeGeneration, kit (species string), level, action, slot,
--               solo, actor ("Player" or the pet's key), acceptedAt, releaseAt, aim, targetId, targetGeneration,
--               origin, migrated = true; owner copy adds sequence, token, expiresAt, lockExpiresAt.
--   abilityKit  version = 1, speciesId (the casting body's species: BatKit for the avatar, the pet's ID for a
--               pet), kitId (the kit module: equals speciesId except the Studio fixture "T00"), slot ("M1".."Q"),
--               beat, beats, finisher, name, tier ("Light"|"Medium"|"Heavy"|"Ultimate"), residue ("energy"|"fire"|
--               "electric"|"ice"|"ink"|"sand"), archetype, token, footprint (placed, FootprintTokens.Describe),
--               tempo, windupAt, releaseAt, contactAt, tailUntil, parts = { { index, at, endsAt, token, share,
--               sweep = { duration, passes }?, chain = { jumps, range, radius, delay }? } }, palette = { core,
--               saturated, dark, complement }, movement (the CasterMove payload or nil), caster = { kind
--               ("avatar"|"pet"), userId, teamSlot, species }.
-- CastReleased  (at releaseAt) castId, ownerId, kit, slot, action, solo, actor, releaseAt, impactAt (= contactAt),
--               origin, direction, endpoint (first damaging part's origin), migrated = true.
--   Package 1 (Cast Director) reads abilityKit (incl. tier, finisher, name, palette, footprint and the clock),
--   CastReleased, CastPulse (point, targets, beat, phase), CastResolved (point, hits, outcome "canceled") and
--   CastRejected; it ignores CastVerb and CasterMove. Package 5 reads CastVerb and abilityKit.tier/residue.
-- CastVerb      castId, ownerId, verb, at, origin, part, targets = { { enemyId, boss, from, to, height, duration,
--               + per verb: Mark phase ("apply"|"detonate"), replaced, ground, radius, damage (detonate);
--               Push/Pull clipped; Slow stretched; Flinch cause; Stagger delayed, nextAt;
--               Guard ally ("avatar" or species), userId (enemyId nil) } }.
--               Burn adds field = { id, footprint, duration, tick, expiresAt, route? = { from, to }, residue }
--               with targets = {}. Guard adds factor.
-- CasterMove    castId, ownerId, actor ("avatar"|"pet"), species, kind ("Dash"|"Blink"|"Leap"|"Dive"), from, to
--               (validated), start, finish, height, immuneUntil (nil = no immunity), clipped.
-- CastPulse     castId, action, ownerId, kit, point, impactAt, targets (legacy target rows), beat (part index or
--               "burn"), migrated = true; phase (2, 3, ... on each later-timed MULTI part, nil otherwise);
--               + sweep = { pass, front, length } | chain = { node, from, to, footprint }
--               | hazard = { id, footprint, duration, tick, expiresAt, route } (planting) | burn/hazard, fieldId (ticks).
-- CastResolved  today's fields (castId, ownerId, kit, slot, action, solo, actor, resolvedAt, outcome, point, normal,
--               blastCenter, origin, direction, targets) plus migrated = true, hits = { { enemyId, position, damage,
--               crit } }, beat, hitsAlreadyShown; a canceled cast has outcome "canceled", reason, hits = {}.
-- CastRejected  today's fields plus migrated = true and, for a blocked caster move, reason "moveBlocked" and
--               move = { kind, requested, legal, reason, wall }.

local Events = {}

Events.VERSION = 1
Events.KIT_FIELD = "abilityKit" -- interfaces page, 29 Nov: CastAccepted.abilityKit; `kit` stays the species string

Events.Kinds = table.freeze({
	CastAccepted = "CastAccepted",
	CastReleased = "CastReleased",
	CastVerb = "CastVerb",
	CasterMove = "CasterMove",
	CastPulse = "CastPulse",
	CastResolved = "CastResolved",
	CastRejected = "CastRejected",
})

-- Every verb a CastVerb may carry. Bosses and guardians never receive the displacement verbs, Freeze or
-- Stun: they receive Flinch on each of those, and at most one Stagger per 8 s.
Events.Verbs = table.freeze({
	Launch = true,
	Pull = true,
	Push = true,
	Slow = true,
	Freeze = true,
	Stun = true,
	Mark = true,
	Burn = true,
	Guard = true,
	Stagger = true,
	Flinch = true,
})
Events.Displacement = table.freeze({ Launch = true, Pull = true, Push = true })
Events.BossImmune = table.freeze({ Launch = true, Pull = true, Push = true, Freeze = true, Stun = true })

Events.MoveKinds = table.freeze({ Dash = true, Blink = true, Leap = true, Dive = true })

-- Field lists, in payload order, for client readers and tests.
Events.Fields = table.freeze({
	Kit = table.freeze({
		"version", "speciesId", "kitId", "slot", "beat", "beats", "finisher", "name", "tier", "residue", "archetype",
		"token", "footprint", "tempo", "windupAt", "releaseAt", "contactAt", "tailUntil", "parts",
		"palette", "movement", "caster",
	}),
	Residues = table.freeze({ "energy", "fire", "electric", "ice", "ink", "sand" }),
	Caster = table.freeze({ "kind", "userId", "teamSlot", "species" }),
	CastVerb = table.freeze({ "castId", "ownerId", "verb", "at", "origin", "targets", "part" }),
	VerbTarget = table.freeze({ "enemyId", "boss", "from", "to", "height", "duration" }),
	CasterMove = table.freeze({ "castId", "ownerId", "actor", "species", "kind", "from", "to", "start", "finish", "height", "immuneUntil", "clipped" }),
	Hit = table.freeze({ "enemyId", "position", "damage", "crit" }),
})

-- caster: { kind = "avatar" | "pet", userId, teamSlot (0 for the avatar), species }
function Events.Caster(kind, userId, teamSlot, species)
	return { kind = kind, userId = userId, teamSlot = teamSlot or 0, species = species }
end

-- The `abilityKit` field of a migrated CastAccepted. `parts` lists each damaging part's time and footprint so
-- the client stages every beat on the same clock as the server query.
function Events.Kit(fields)
	return {
		version = Events.VERSION,
		speciesId = fields.speciesId,
		kitId = fields.kitId,
		slot = fields.slot,
		beat = fields.beat,
		beats = fields.beats,
		finisher = fields.finisher == true,
		name = fields.name,
		tier = fields.tier,
		residue = fields.residue or "energy", -- ground residue style for package 5
		archetype = fields.archetype,
		token = fields.token,
		footprint = fields.footprint,
		tempo = fields.tempo,
		windupAt = fields.windupAt,
		releaseAt = fields.releaseAt,
		contactAt = fields.contactAt,
		tailUntil = fields.tailUntil,
		parts = fields.parts,
		palette = fields.palette,
		movement = fields.movement,
		caster = fields.caster,
	}
end

-- One affected enemy. Displacement fills from/to/height/duration. A status fills duration. Mark adds
-- `phase` ("apply" or "detonate"); Guard targets name an ally instead of an enemy (`ally`).
function Events.VerbTarget(enemyId, boss, from, to, height, duration, extra)
	local target = {
		enemyId = enemyId,
		boss = boss == true,
		from = from,
		to = to,
		height = height or 0,
		duration = duration or 0,
	}
	for key, value in extra or {} do
		target[key] = value
	end
	return target
end

function Events.Verb(castId, ownerId, verb, at, origin, targets, part)
	assert(Events.Verbs[verb], "unknown verb " .. tostring(verb))
	return { castId = castId, ownerId = ownerId, verb = verb, at = at, origin = origin, targets = targets, part = part }
end

function Events.CasterMove(fields)
	assert(Events.MoveKinds[fields.kind], "unknown caster movement " .. tostring(fields.kind))
	return {
		castId = fields.castId,
		ownerId = fields.ownerId,
		actor = fields.actor, -- "avatar" or "pet"
		species = fields.species,
		kind = fields.kind,
		from = fields.from,
		to = fields.to,
		start = fields.start,
		finish = fields.finish,
		height = fields.height or 0,
		immuneUntil = fields.immuneUntil, -- nil when the move states no immunity
		clipped = fields.clipped == true, -- the requested end point was shortened by a wall or zone edge
	}
end

function Events.Hit(enemyId, position, damage, crit)
	return { enemyId = enemyId, position = position, damage = damage, crit = crit == true }
end

-- Shallow shape check used by the Studio fixtures.
function Events.Check(kind, payload)
	local list = if kind == "CastVerb" then Events.Fields.CastVerb
		elseif kind == "CasterMove" then Events.Fields.CasterMove
		else nil
	if type(payload) ~= "table" then
		return false, "payload is not a table"
	end
	if kind == "CastAccepted" then
		local kit = payload[Events.KIT_FIELD]
		if type(kit) ~= "table" or kit.version ~= Events.VERSION then
			return false, "CastAccepted.abilityKit missing or wrong version"
		end
		if type(payload.kit) ~= "string" then
			return false, "CastAccepted.kit must stay the species string"
		end
		if type(kit.finisher) ~= "boolean" then
			return false, "CastAccepted.abilityKit.finisher must be a boolean"
		end
		for _, key in { "speciesId", "kitId", "slot", "name", "tier", "residue", "palette", "archetype", "token", "footprint", "tempo", "windupAt", "releaseAt", "contactAt", "tailUntil", "caster" } do
			if kit[key] == nil then
				return false, "CastAccepted.abilityKit." .. key .. " missing"
			end
		end
		return true
	elseif kind == "CastResolved" then
		if type(payload.hits) ~= "table" then
			return false, "CastResolved.hits missing"
		end
		if payload.migrated ~= true then
			return false, "CastResolved.migrated must be true"
		end
		return true
	elseif kind == "CastReleased" then
		for _, key in { "castId", "ownerId", "kit", "slot", "releaseAt", "impactAt", "origin", "direction" } do
			if payload[key] == nil then
				return false, "CastReleased." .. key .. " missing"
			end
		end
		if payload.migrated ~= true then
			return false, "CastReleased.migrated must be true"
		end
		return true
	end
	for _, key in list or {} do
		if payload[key] == nil and key ~= "immuneUntil" and key ~= "part" and key ~= "ownerId" and key ~= "species" then
			return false, kind .. "." .. key .. " missing"
		end
	end
	if kind == "CastVerb" and not Events.Verbs[payload.verb] then
		return false, "unknown verb"
	end
	if kind == "CastVerb" then
		-- The fields package 5 builds on (coordinator, 29 Nov).
		for _, target in payload.targets do
			for _, key in { "boss", "height", "duration" } do
				if target[key] == nil then
					return false, "CastVerb target." .. key .. " missing"
				end
			end
			if payload.verb == "Mark" and target.phase ~= "apply" and target.phase ~= "detonate" then
				return false, "Mark target.phase must be apply or detonate"
			end
			if payload.verb == "Guard" and (target.ally == nil or target.userId == nil) then
				return false, "Guard target.ally/userId missing"
			end
			if payload.verb ~= "Guard" and not target.ground and target.enemyId == nil then
				return false, "CastVerb target.enemyId missing"
			end
		end
		if payload.verb == "Burn" then
			local field = payload.field
			if type(field) ~= "table" or field.footprint == nil or field.duration == nil or field.expiresAt == nil or #payload.targets ~= 0 then
				return false, "Burn needs field.{footprint, duration, expiresAt} and targets = {}"
			end
		end
	end
	return true
end

return table.freeze(Events)
