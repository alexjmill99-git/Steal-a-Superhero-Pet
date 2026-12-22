--!nonstrict
-- Hook op "wet" (S20 Rainlope, Rain follows; batch 5 registry, lead-approved 2 Dec 17:25). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept and tick seams only, no init edit.
--
--   { op = "wet", radius = 11, lag = 0.7, lifetime = 8, wetFor = 3, tick = 0.2, soak = bool? }
--
-- On every row (and M1 beat) of the kit. Each caster (cast.hooks = Hooks.For(player, casterKey): the avatar and each
-- team pet separately) owns at most ONE Hooks object of kind "RainCloud".
--   accept: a live cloud is refreshed (expiresAt = now + lifetime); otherwise one is planted at the caster's floor.
--     With `soak`, every enemy of the caster's zone inside the cast's own placed footprint (Footprints.Query of
--     cast.footprint, every part of a MULTI) is Marked wet now, so the cast's own hits already find it wet.
--   tick (every `tick` s): the cloud's centre eases toward the caster's CURRENT floor point (the avatar's root, or
--     PetFrame<pet> for a pet; S52 orbit's pattern) with time constant `lag` s, so it trails the caster. Every enemy of
--     the cloud's zone whose hull lies within `radius` (flat distance from the centre to the hull) is Marked
--     { kit = cast.kitId, wet = true } for `wetFor` s; a longer live Mark it already carries is kept.
--   The cloud leaves (Hooks.Remove, a CastPulse with wetEnd = true) when its caster changes zone or life, or its pet
--   goes down or leaves the team.
-- The op deals no damage and has no target cap. Wet enemies take the kit's kicks as Launches through S37's markBonus
-- `verb` (factor 1) on the kick rows; a Mark is one per target per caster state (Hooks.Mark), and markBonus reads it.
-- Clients and the gate read abilityKit.hook.wet = { cloud = { id, radius, lag, from, to, castId }, soaked = { ids },
-- wet = { ids wet now } }. A tick that wets a new enemy sends CastPulse { beat = "wet", wet = true, fieldId = cloud id,
-- point = centre, targets = {}, wetIds = { ids } }; a departure adds wetEnd = true. No footprints (it never strikes).
-- Studio fixture: player or Workspace attribute WetFixture = "on" (every enemy of the caster's zone is wet at each
-- acceptance) or "off" (the op does nothing: no cloud, no soak). Inert for every kit whose rows do not name the op.
-- Wet.Stats: ticks, tickMicros, tickMaxMicros, marks, soaked (per server).

local Workspace = game:GetService("Workspace")

local FIXTURE = "WetFixture"
local KIND = "RainCloud"
local Stats = { ticks = 0, tickMicros = 0, tickMaxMicros = 0, marks = 0, soaked = 0, clouds = 0 }

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or Workspace:GetAttribute(FIXTURE)
	return if value == "on" or value == "off" then value else nil
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Mark one enemy wet on `hooks` for `wetFor` s unless it carries a longer live Mark. Returns true when it was not wet.
local function wetOne(ctx, hooks, enemy, data, wetFor, now)
	local existing = hooks.marks[enemy.id]
	local live = existing and existing.generation == enemy.generation and now < existing.expiresAt
	if live and existing.expiresAt >= now + wetFor then
		return false
	end
	ctx.Hooks.Mark(hooks, enemy, enemy.generation, data, wetFor, now)
	Stats.marks += 1
	return not live
end

local function cloudCentre(ctx, c)
	local player = c.owner
	if typeof(player) ~= "Instance" or not player.Parent then
		return nil
	end
	if c.pet then
		local frame = player:GetAttribute("PetFrame" .. c.pet)
		return if typeof(frame) == "CFrame" then frame.Position else nil
	end
	local root = ctx.Enemies.Character(player)
	return if root and root.Parent then root.Position else nil
end

local function liveCloud(ctx, hooks, now)
	local list = ctx.Hooks.Planted(hooks, KIND, now)
	return list[#list]
end

local function wetIds(hooks, kitId, now)
	local ids = {}
	for id, mark in hooks.marks do
		if now < mark.expiresAt and type(mark.data) == "table" and mark.data.wet and mark.data.kit == kitId then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

local function cloudTick(ctx, state, object, at)
	local started = os.clock()
	local c = object.wet
	local cast = object.cast
	local player = c.owner
	local session = ctx.host.sessions[player]
	local gone = not session or session.zoneGeneration ~= c.zoneGeneration or session.lifeGeneration ~= c.lifeGeneration
	if not gone and c.pet then
		gone = player:GetAttribute("PetDown" .. c.pet) == true or (player:GetAttribute("PetTeamSlot" .. c.pet) or 0) == 0
	end
	local now = Workspace:GetServerTimeNow()
	if gone then
		ctx.Hooks.Remove(state, object)
		object.tick = nil -- stops StepTicks' catch-up loop for this cloud
		ctx.send(cast, "CastPulse", { castId = cast.info.castId, action = cast.info.action, ownerId = cast.info.ownerId, kit = cast.info.kit,
			point = object.position, impactAt = now, targets = {}, beat = "wet", wet = true, wetEnd = true, fieldId = object.id, migrated = true })
		return
	end
	local target = cloudCentre(ctx, c)
	if target then
		local params = ctx.Geometry.SolidParams()
		local floor = ctx.Geometry.Floor(target + ctx.UP * 0.5, params)
		if (target - floor).Magnitude > 12 then
			floor = target - ctx.UP * 3
		end
		local k = 1 - math.exp(-(object.tick or 0.2) / math.max(0.05, c.lag))
		object.position = object.position:Lerp(floor, k)
	end
	local centre = object.position
	local fresh = {}
	for _, enemy in ctx.Enemies.Candidates(cast.owner, object.zone) do
		if enemy.hp > 0 then
			local half = math.max(enemy.hull.Size.X, enemy.hull.Size.Z) / 2
			if flat(enemy.hull.Position - centre).Magnitude - half <= c.radius then
				if wetOne(ctx, state, enemy, { kit = c.kitId, wet = true, castId = object.castId }, c.wetFor, now) then
					table.insert(fresh, enemy.id)
				end
			end
		end
	end
	object.ticks = (object.ticks or 0) + 1
	if #fresh > 0 then
		ctx.send(cast, "CastPulse", { castId = cast.info.castId, action = cast.info.action, ownerId = cast.info.ownerId, kit = cast.info.kit,
			point = centre, impactAt = now, targets = {}, beat = "wet", wet = true, fieldId = object.id, wetIds = fresh, migrated = true })
		ctx.Hooks.Publish(state, now)
		if ctx.isStudio then
			ctx.record(ctx.studioLog, { kind = "WetTick", castId = cast.info.castId, cloud = object.id, tick = object.ticks, at = at, wet = fresh }, 400)
		end
	end
	local micros = (os.clock() - started) * 1e6
	Stats.ticks += 1
	Stats.tickMicros += micros
	Stats.tickMaxMicros = math.max(Stats.tickMaxMicros, micros)
	if ctx.isStudio and Stats.ticks % 10 == 0 then
		-- Studio only (rework r1): Wet.Stats published for the tick-cost proof (execute_luau has its own module copies).
		Workspace:SetAttribute("WetStats", string.format("ticks=%d avgMicros=%.1f maxMicros=%.1f marks=%d soaked=%d clouds=%d",
			Stats.ticks, Stats.tickMicros / Stats.ticks, Stats.tickMaxMicros, Stats.marks, Stats.soaked, Stats.clouds))
	end
end

return {
	name = "wet",
	Stats = Stats,
	accept = function(ctx, cast, op, now, _tailUntil)
		local fixture = fixtureOf(ctx, cast.owner)
		if fixture == "off" then
			return nil
		end
		local hooks = cast.hooks
		local lifetime = op.lifetime or 8
		local cloud = liveCloud(ctx, hooks, now)
		if cloud then
			cloud.expiresAt = math.max(cloud.expiresAt, now + lifetime)
			cloud.cast = cast -- later pulses ride this caster's newest cast
		else
			cloud = ctx.Hooks.Plant(hooks, {
				kind = KIND,
				position = cast.casterFloor,
				lifetime = lifetime,
				tick = op.tick or 0.2,
				castId = cast.info.castId,
				zone = cast.info.zone,
				cast = cast,
				wet = {
					owner = cast.owner,
					pet = if cast.fromPet then cast.casterKey else nil,
					kitId = cast.kitId,
					radius = op.radius or 11,
					lag = op.lag or 0.7,
					wetFor = op.wetFor or 3,
					zoneGeneration = cast.info.zoneGeneration,
					lifeGeneration = cast.info.lifeGeneration,
				},
			}, now)
			Stats.clouds += 1
		end
		local soaked = {}
		local data = { kit = cast.kitId, wet = true, castId = cast.info.castId, soak = true }
		if fixture == "on" then
			for _, enemy in ctx.candidates(cast) do
				if enemy.hp > 0 then
					wetOne(ctx, hooks, enemy, data, op.wetFor or 3, now)
					table.insert(soaked, enemy.id)
				end
			end
		elseif op.soak and type(cast.footprint) == "table" then
			local params = ctx.Geometry.SolidParams()
			local seen = {}
			local shapes = if cast.footprint.kind == "multi" and type(cast.footprint.parts) == "table" then cast.footprint.parts else { cast.footprint }
			local candidates = ctx.candidates(cast)
			for _, fp in shapes do
				for _, hit in ctx.Footprints.Query(fp, candidates, params) do
					local enemy = hit.enemy
					if not seen[enemy.id] and enemy.hp > 0 then
						seen[enemy.id] = true
						wetOne(ctx, hooks, enemy, data, op.wetFor or 3, now)
						table.insert(soaked, enemy.id)
					end
				end
			end
		end
		Stats.soaked += #soaked
		ctx.setHook(cast, "wet", {
			cloud = { id = cloud.id, radius = cloud.wet.radius, lag = cloud.wet.lag, from = cloud.plantedAt, to = cloud.expiresAt, castId = cloud.castId },
			soaked = soaked,
			wet = wetIds(hooks, cast.kitId, now),
		})
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "wet", cloud = cloud.id, soaked = #soaked, fixture = fixture })
		ctx.Hooks.Publish(hooks, now)
		return nil
	end,
	tick = {
		[KIND] = cloudTick,
	},
}
