--!nonstrict
-- Hook op "drones" (S58 Dronecrown, Wing-suit and drones; batch 6 registry, lead-approved 3 Dec). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept and part seams only, no init edit.
--
--   { op = "drones" } on every row and M1 beat of the kit; the numbers live in kit.hook.drones:
--   { max = 6, lifetime = 10, share = 0.08, radius = 6, stagger = 0.04 }
--
-- Flock (per player + casterKey): one drone per enemy, at most `max` live. The flock is the kit's own content (six drones),
-- not a target cap: every shot strikes every zone enemy inside its disc.
-- accept: drones whose enemy is gone or outside the caster's current zone are freed (they fire nothing). The drones live at
--   this moment are snapshotted, each locking its aim at its enemy's position now. setHook(cast, "drones", { drones =
--   { { slot, enemyId, pos, expiresAt } }, shots = { { slot, enemyId, pos, at } }, footprints = { Tokens.Describe of each
--   shot's D-S disc } }) rides to clients as abilityKit.hook.drones (H4: op-appended strikes, J10). `at` is an estimate
--   (contactAt + stagger x k); the shots land on the cast's first damaging part.
-- part: on the first damaging part (part.index == 1) the snapshotted shots strike in seat order: a D-S disc of `radius` at
--   each locked point, `share` x cast.fullDamage to every enemy of the caster's zone inside (no cap; an enemy under two
--   discs takes both), results appended to partResults (tag "drones"), one Mark CastVerb with a target { phase =
--   "strike", drone = slot, footprint } per shot and { phase = "detonate", drone = slot, damage } per hit. Then, on every
--   damaging part, each enemy the part's own hits (not the drone shots) reached gets a drone if it has none and the flock
--   has a free slot; an enemy that already has one refreshes its lifetime.
-- Studio fixture DronesFixture (player or Workspace attribute): a number n seats n drones on the zone enemies nearest the
--   cast origin at acceptance (before the snapshot, so this cast fires them); "off" makes the op do nothing at all.
-- Studio: Drones.Log keeps the last 64 events. Inert for every kit whose rows do not name the op.

local Workspace = game:GetService("Workspace")

local FIXTURE = "DronesFixture"

local Drones = { name = "drones" }
Drones.Log = {}

local flocks = setmetatable({}, { __mode = "k" }) -- player -> { [casterKey] = { [slot] = { enemyId, expiresAt } } }

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Drones.Log, entry)
	if #Drones.Log > 64 then
		table.remove(Drones.Log, 1)
	end
end

local function rule(kit)
	return (kit and kit.hook and kit.hook.drones) or {}
end

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or nil
	if value == nil then
		value = Workspace:GetAttribute(FIXTURE)
	end
	if value == "off" then
		return "off"
	end
	return if type(value) == "number" then value else nil
end

local function flockOf(player, key)
	local byKey = flocks[player]
	if not byKey then
		byKey = {}
		flocks[player] = byKey
	end
	local flock = byKey[key]
	if not flock then
		flock = {}
		byKey[key] = flock
	end
	return flock
end

local function liveCount(flock)
	local n = 0
	for _ in flock do
		n += 1
	end
	return n
end

local function slotOf(flock, enemyId)
	for slot, drone in flock do
		if drone.enemyId == enemyId then
			return slot
		end
	end
	return nil
end

local function freeSlot(flock, max)
	for slot = 1, max do
		if not flock[slot] then
			return slot
		end
	end
	return nil
end

-- Frees drones that expired or whose enemy is not a live enemy of the caster's current zone; returns id -> enemy.
local function prune(ctx, cast, flock, now)
	local byId = {}
	for _, enemy in ctx.candidates(cast) do
		byId[enemy.id] = enemy
	end
	for slot, drone in flock do
		local enemy = byId[drone.enemyId]
		if now >= drone.expiresAt or not enemy or not enemy.root then
			flock[slot] = nil
			log(ctx, { kind = "free", slot = slot, enemyId = drone.enemyId, expired = now >= drone.expiresAt, at = now })
		end
	end
	return byId
end

local function seat(flock, enemyId, now, r)
	local max = r.max or 6
	local slot = slotOf(flock, enemyId)
	if slot then
		flock[slot].expiresAt = now + (r.lifetime or 10)
		return slot, false
	end
	slot = freeSlot(flock, max)
	if slot then
		flock[slot] = { enemyId = enemyId, expiresAt = now + (r.lifetime or 10) }
		return slot, true
	end
	return nil, false
end

local function shotFootprint(ctx, cast, pos, r)
	local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = pos, target = pos, moveEnd = pos }, cast.direction)
	fp.radius = r.radius or 6
	return fp
end

function Drones.accept(ctx, cast, op, now, _tailUntil)
	local player = cast.owner
	if not player or fixtureOf(ctx, player) == "off" then
		return nil
	end
	local r = rule(cast.kit)
	local flock = flockOf(player, cast.casterKey or "avatar")
	local byId = prune(ctx, cast, flock, now)
	local fixture = fixtureOf(ctx, player)
	if type(fixture) == "number" and fixture > 0 then
		local origin = cast.origin or (cast.footprint and cast.footprint.origin) or Vector3.zero
		local list = {}
		for _, enemy in byId do
			if enemy.root then
				table.insert(list, enemy)
			end
		end
		table.sort(list, function(a, b)
			return (a.root.Position - origin).Magnitude < (b.root.Position - origin).Magnitude
		end)
		for i = 1, math.min(fixture, #list) do
			seat(flock, list[i].id, now, r)
		end
	end
	local drones, shots, footprints = {}, {}, {}
	local snapshot = {}
	local slots = {}
	for slot in flock do
		table.insert(slots, slot)
	end
	table.sort(slots)
	local stagger = r.stagger or 0.04
	for k, slot in slots do
		local drone = flock[slot]
		local enemy = byId[drone.enemyId]
		local pos = enemy.root.Position
		local floor = ctx.Floor and ctx.Floor(pos, ctx.SolidParams()) or nil
		local at = Vector3.new(pos.X, (typeof(floor) == "Vector3" and floor.Y) or (pos.Y - 1.5), pos.Z)
		local fp = shotFootprint(ctx, cast, at, r)
		table.insert(snapshot, { slot = slot, enemyId = drone.enemyId, pos = at, fp = fp })
		table.insert(drones, { slot = slot, enemyId = drone.enemyId, pos = pos, expiresAt = drone.expiresAt })
		table.insert(shots, { slot = slot, enemyId = drone.enemyId, pos = at, at = (cast.contactAt or now) + stagger * (k - 1) })
		table.insert(footprints, ctx.Tokens.Describe(fp))
	end
	cast.dronesShots = snapshot
	ctx.setHook(cast, "drones", { drones = drones, shots = shots, footprints = footprints, max = r.max or 6, share = r.share or 0.08 })
	log(ctx, { kind = "accept", castId = cast.info.castId, casterKey = cast.casterKey, live = #snapshot, at = now })
	return nil
end

function Drones.part(ctx, cast, part, op, partResults, now, params)
	local player = cast.owner
	if not player or fixtureOf(ctx, player) == "off" then
		return false
	end
	local r = rule(cast.kit)
	local own = #partResults -- this part's own hits; the drone shots appended below do not seat drones
	if part.index == 1 and cast.dronesShots and not cast.dronesFired then
		cast.dronesFired = true
		local candidates = ctx.candidates(cast)
		local inZone = {}
		for _, enemy in candidates do
			inZone[enemy.id] = true
		end
		local damage = cast.fullDamage * (r.share or 0.08)
		local targets = {}
		local fired, hits = 0, 0
		for _, shot in cast.dronesShots do
			if inZone[shot.enemyId] then -- an enemy that left the zone since acceptance: its drone fires nothing
				fired += 1
				table.insert(targets, ctx.Events.VerbTarget(nil, false, shot.pos, shot.pos, 0, 0, {
					phase = "strike",
					drone = shot.slot,
					footprint = ctx.Tokens.Describe(shot.fp),
				}))
				for _, hit in ctx.Footprints.Query(shot.fp, candidates, params) do
					local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, damage, "drones")
					if result then
						hits += 1
						table.insert(partResults, result)
						table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, shot.pos, hit.point, 0, 0, {
							phase = "detonate",
							drone = shot.slot,
							damage = result.damage,
						}))
					end
				end
			end
		end
		if #targets > 0 then
			ctx.emitVerb(cast, "Mark", targets, part.footprint and part.footprint.origin or cast.origin, now, part.index, { drones = true })
		end
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "drones", phase = "shots", part = part.index, fired = fired, hits = hits })
		log(ctx, { kind = "shots", castId = cast.info.castId, fired = fired, hits = hits, at = now })
	end
	local flock = flockOf(player, cast.casterKey or "avatar")
	local seated, refreshed = 0, 0
	for i = 1, own do
		local res = partResults[i]
		local id = res and res.enemyId
		if id ~= nil then
			local slot, new = seat(flock, id, now, r)
			if slot and new then
				seated += 1
			elseif slot then
				refreshed += 1
			end
		end
	end
	if seated > 0 or refreshed > 0 then
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "drones", phase = "seat", part = part.index, seated = seated, refreshed = refreshed, live = liveCount(flock) })
		log(ctx, { kind = "seat", castId = cast.info.castId, seated = seated, refreshed = refreshed, live = liveCount(flock), at = now })
	end
	return false
end

-- Studio: the live flock of a player's caster key ({ slot = { enemyId, expiresAt } }).
function Drones.Flock(player, key)
	local byKey = flocks[player]
	return byKey and byKey[key or "avatar"] or nil
end

return Drones
