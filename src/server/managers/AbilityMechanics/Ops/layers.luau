--!nonstrict
-- Hook op "layers" (S54 Typhoon, Layers; batch 6 registry, lead-approved 3 Dec). Ops/ child module behind package 2's
-- loader (README at the end of AbilityMechanics/init): accept and part seams only, no init edit.
--
--   { op = "layers", layer = "floor" | "body" | "sky", part = n? } on a row or M1 beat (a MULTI part may carry two
--   entries, one per layer). The numbers live in kit.hook.layers = { window = 6, radius = 8, share = 1.2 }.
--
-- Per caster (cast.hooks = the avatar's or one team pet's Hooks state), every enemy keeps a time stamp per layer:
--   part: every enemy the part damaged (partResults, excluding this op's own strike results) stamps `layer` = now
--     (generation-checked). Stamps of enemies that died, respawned, changed generation or are no longer among the
--     caster's current-zone candidates are dropped first; a stamp older than `window` s no longer counts.
--     When an enemy holds floor, body and sky all within `window` AND at least one of the three was stamped by an
--     EARLIER cast of this caster (lead ruling r1, 3 Dec: hold damage; the hook is a combo across moves, so a cast's own
--     stamps never complete a set alone and a Q that stamps all three layers strikes nothing by itself), its stamps are
--     cleared and lightning strikes it:
--     a D-S disc of `radius` at its floor point; every enemy of the caster's zone inside takes cast.unit x share
--     (held damage; no cap: every enemy completing its layers on one part gets its own strike, and overlapping strikes
--     all land). Strike results are tagged `layersStrike`, appended to partResults and never stamp a layer.
--   accept: abilityKit.hook.layers = { window, radius, enemies = { [id] = { floor, body, sky } } (bools: live stamps),
--     footprints = {} } (strikes are only known at part time, see below).
-- Events per part that stamped anything: a CastPulse { beat = "layers", layers = { part, layer, stamps = { [id] =
--   { floor, body, sky, at = Vector3 } }, strikes = { { source = id, at = Vector3, radius, hits } }, footprints =
--   { Tokens.Describe(disc) per strike } } } (H4 at part time: J10 hand-run edge trial), and per strike a Mark
--   CastVerb with targets { phase = "strike", source = id, radius } (enemy-less) and { phase = "detonate", stage =
--   "layers", source = id, damage } per hit (stage's convention for EnemyReaction).
-- Studio fixture LayersFixture (player or Workspace attribute): "off" = the op does nothing (no stamps, no strikes; the
-- gate board runs this way so footprint trials stay deterministic); "all" = every damaging part stamps all three
-- layers, so every enemy it hits is struck at once (strike proof; the earlier-cast rule is waived). Unset = the real
-- rule. Per layer the entry keeps the stamping cast (by) and the latest stamp of that layer by another cast (prior), so
-- a cast restamping a layer an earlier cast already held still counts that earlier stamp.
-- Inert for every kit whose rows do not name the op. Zone-scoped through ctx.candidates; no hit or target cap.
-- Layers.Stats: stamps, strikes, strikeHits, dropped, ownOnly (sets completed by one cast alone, not struck) per server.

local Workspace = game:GetService("Workspace")

local FIXTURE = "LayersFixture"
local LAYERS = { "floor", "body", "sky" }

local Layers = { name = "layers" }
Layers.Stats = { stamps = 0, strikes = 0, strikeHits = 0, dropped = 0, ownOnly = 0 }

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or nil
	if value == nil then
		value = Workspace:GetAttribute(FIXTURE)
	end
	return if value == "off" or value == "all" then value else nil
end

local function rule(cast)
	local hook = cast.kit and cast.kit.hook
	local r = type(hook) == "table" and hook.layers or nil
	r = type(r) == "table" and r or {}
	return r.window or 6, r.radius or 8, r.share or 1.2
end

local function liveFlags(entry, now, window)
	local flags = {}
	for _, name in LAYERS do
		local t = entry[name]
		flags[name] = (t ~= nil and now - t <= window) or nil
	end
	return flags
end

-- Drops stamps of enemies that are gone or outside the caster's current zone. Returns the zone set.
local function prune(ctx, cast, list, now, window)
	local inZone = {}
	local candidates = ctx.candidates(cast)
	for _, enemy in candidates do
		inZone[enemy.id] = enemy
	end
	for id, entry in list do
		local enemy = entry.enemy
		local stale = true
		for _, name in LAYERS do
			if entry[name] and now - entry[name] <= window then
				stale = false
			end
		end
		if stale or not inZone[id] or enemy.hp <= 0 or enemy.generation ~= entry.generation or enemy.respawnAt then
			list[id] = nil
			Layers.Stats.dropped += 1
		end
	end
	return inZone, candidates
end

function Layers.accept(ctx, cast, op, now, _tailUntil)
	if fixtureOf(ctx, cast.owner) == "off" then
		return nil
	end
	local window, radius = rule(cast)
	local enemies = {}
	local list = cast.hooks.layers
	if list then
		prune(ctx, cast, list, now, window)
		for id, entry in list do
			enemies[tostring(id)] = liveFlags(entry, now, window)
		end
	end
	ctx.setHook(cast, "layers", { window = window, radius = radius, enemies = enemies, footprints = {} })
	return nil
end

function Layers.part(ctx, cast, part, op, partResults, now, params)
	local fixture = fixtureOf(ctx, cast.owner)
	if fixture == "off" then
		return false
	end
	local layer = op.layer
	if fixture ~= "all" and layer ~= "floor" and layer ~= "body" and layer ~= "sky" then
		return false
	end
	local window, radius, share = rule(cast)
	local hooks = cast.hooks
	hooks.layers = hooks.layers or {}
	local list = hooks.layers
	local inZone, candidates = prune(ctx, cast, list, now, window)

	-- 1. Stamp every enemy this part damaged (once per enemy per part).
	local stamped, order = {}, {}
	for _, result in partResults do
		local id = result.enemyId
		if id == nil or result.layersStrike or stamped[id] then
			continue
		end
		local enemy = inZone[id]
		if not enemy or enemy.hp <= 0 or enemy.respawnAt or enemy.generation ~= cast.generations[id] then
			continue
		end
		local entry = list[id]
		if not entry or entry.generation ~= enemy.generation then
			entry = { enemy = enemy, generation = enemy.generation }
			list[id] = entry
		end
		local castKey = cast.info.castId
		entry.by = entry.by or {}
		entry.prior = entry.prior or {}
		local function put(name)
			if entry[name] and entry.by[name] ~= castKey then
				entry.prior[name] = math.max(entry.prior[name] or entry[name], entry[name])
			end
			entry[name] = now
			entry.by[name] = castKey
		end
		if fixture == "all" then
			for _, name in LAYERS do
				put(name)
			end
		else
			put(layer)
		end
		stamped[id] = true
		table.insert(order, id)
		Layers.Stats.stamps += 1
	end
	if #order == 0 then
		return false
	end
	table.sort(order, function(a, b)
		return tostring(a) < tostring(b)
	end)

	-- 2. Every stamped enemy holding all three layers within the window is struck (its stamps clear first).
	local stamps, strikes, footprints = {}, {}, {}
	local verbTargets = {}
	cast.hookLog = cast.hookLog or {}
	for _, id in order do
		local entry = list[id]
		local flags = liveFlags(entry, now, window)
		local at = entry.enemy.root.Position
		stamps[tostring(id)] = { floor = flags.floor, body = flags.body, sky = flags.sky, at = at }
		if not (flags.floor and flags.body and flags.sky) then
			continue
		end
		if fixture ~= "all" then
			-- the earlier-cast rule: one live layer must come from another (earlier) cast of this caster
			local castKey = cast.info.castId
			local earlier = false
			for _, name in LAYERS do
				local p = entry.prior and entry.prior[name]
				if (entry.by and entry.by[name] ~= castKey) or (p and now - p <= window) then
					earlier = true
					break
				end
			end
			if not earlier then
				stamps[tostring(id)].ownOnly = true
				Layers.Stats.ownOnly = (Layers.Stats.ownOnly or 0) + 1
				continue
			end
		end
		list[id] = nil
		local floor = Vector3.new(at.X, part.footprint.origin.Y, at.Z)
		local disc = ctx.Tokens.Place({ token = "D-S" }, { caster = floor }, cast.direction)
		disc.radius = radius
		local hits = 0
		for _, hit in ctx.Footprints.Query(disc, candidates, params) do
			local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, cast.unit * share, "layersStrike")
			if result then
				hits += 1
				table.insert(partResults, result)
				table.insert(verbTargets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, floor, hit.point, 0, 0, {
					phase = "detonate",
					stage = "layers",
					source = id,
					damage = result.damage,
				}))
			end
		end
		table.insert(verbTargets, ctx.Events.VerbTarget(nil, false, floor, floor, 0, 0, { phase = "strike", source = id, radius = radius }))
		table.insert(strikes, { source = id, at = floor, radius = radius, hits = hits })
		table.insert(footprints, ctx.Tokens.Describe(disc))
		stamps[tostring(id)].struck = true
		Layers.Stats.strikes += 1
		Layers.Stats.strikeHits += hits
		table.insert(cast.hookLog, { op = "layers", strike = id, part = part.index, hits = hits })
	end
	table.insert(cast.hookLog, { op = "layers", part = part.index, layer = if fixture == "all" then "all" else layer, stamped = #order, strikes = #strikes })

	if #verbTargets > 0 then
		ctx.emitVerb(cast, "Mark", verbTargets, part.footprint.origin, now, part.index)
	end
	ctx.send(cast, "CastPulse", {
		castId = cast.info.castId,
		action = cast.info.action,
		ownerId = cast.info.ownerId,
		kit = cast.info.kit,
		point = part.footprint.origin,
		impactAt = now,
		targets = {},
		beat = "layers",
		migrated = true,
		layers = { part = part.index, layer = if fixture == "all" then "all" else layer, window = window, stamps = stamps, strikes = strikes, footprints = footprints },
	})
	if ctx.isStudio and #strikes > 0 then
		ctx.record(ctx.studioLog, { kind = "LayersStrike", castId = cast.info.castId, part = part.index, strikes = #strikes, at = now }, 400)
	end
	return true
end

return Layers
