--!nonstrict
-- Hook op "ambush" (S53 Clearbell, Invisible; batch 6 registry, lead-approved 3 Dec). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept seam only, no init edit.
--
--   { op = "ambush", after = 2.5 }
--
-- On every row and M1 beat of the kit. Each caster (the avatar and each team pet, by player and casterKey) keeps one
-- idle clock: `lastEnd`, the last damaging instant (the latest part.endsAt) of its previous cast that named this op.
--   accept: the cast is an ambush when the caster has no live clock or now - lastEnd >= after (it has faded from view).
--     Then lastEnd = this cast's own last damaging instant. An ambush tags the cast's FIRST damaging part (cast.parts[1],
--     already sorted by `at`) fromAbove = true and sets cast.critAbove = true, so init's existing crit path (S30's
--     `crit fromAbove` seam in applyDamage) gives every enemy that part hits a guaranteed critical. Later parts roll as
--     usual. runCrit only ever sets critAbove (and only for a kit naming `crit`), so it never undoes this.
--   The clock resets (the caster starts unseen again, as on its first equip) when the caster's zone generation or life
--     generation changes (zone change, owner death) or, for a pet, when its pet record changes (unequip/re-equip).
-- Clients read abilityKit.hook.ambush = { ambush, after, part, idleFor } (idleFor -1 = fresh clock): the species module
-- fades the pet over `after` s from tailUntil (fully faded = armed) and draws the ambush flash on the first part.
-- No damage scaling, no hit or target cap; the crit covers the part's own zone-scoped query. No footprints (it never
-- strikes from anywhere but the cast's own parts). Inert for every kit whose rows do not name the op.
-- Studio fixture: Workspace or player attribute AmbushFixture = "on" (every cast is an ambush) or "off" (never).
-- Ambush.Stats: casts, ambushes (per server).

local Workspace = game:GetService("Workspace")

local FIXTURE = "AmbushFixture"
local Stats = { casts = 0, ambushes = 0, resets = 0 }
local clocks = setmetatable({}, { __mode = "k" }) -- player -> { [casterKey] = clock }

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or Workspace:GetAttribute(FIXTURE)
	return if value == "on" or value == "off" then value else nil
end

return {
	name = "ambush",
	Stats = Stats,
	accept = function(ctx, cast, op, now, _tailUntil)
		local player = cast.owner
		if typeof(player) ~= "Instance" then
			return nil
		end
		local byKey = clocks[player]
		if not byKey then
			byKey = {}
			clocks[player] = byKey
		end
		local key = tostring(cast.casterKey or "avatar")
		local clock = byKey[key]
		local info = cast.info or {}
		if clock and (clock.zoneGeneration ~= info.zoneGeneration or clock.lifeGeneration ~= info.lifeGeneration
			or clock.pet ~= cast.pet) then
			clock = nil -- zone change, owner death or pet re-equip: a fresh clock (the caster starts unseen)
			Stats.resets += 1
		end
		local after = tonumber(op.after) or 2.5
		local idleFor = if clock then now - clock.lastEnd else -1
		local ambush = clock == nil or idleFor >= after
		local fixture = fixtureOf(ctx, player)
		if fixture == "on" then
			ambush = true
		elseif fixture == "off" then
			ambush = false
		end
		local lastEnd = cast.contactAt or now
		for _, part in cast.parts or {} do
			lastEnd = math.max(lastEnd, part.endsAt or part.at or lastEnd)
		end
		byKey[key] = { lastEnd = lastEnd, zoneGeneration = info.zoneGeneration, lifeGeneration = info.lifeGeneration, pet = cast.pet }
		Stats.casts += 1
		local first = cast.parts and cast.parts[1]
		if ambush and first then
			first.fromAbove = true
			cast.critAbove = true
			Stats.ambushes += 1
		end
		ctx.setHook(cast, "ambush", { ambush = ambush and first ~= nil, after = after, part = first and first.index or nil, idleFor = idleFor })
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "ambush", ambush = ambush, idleFor = idleFor, part = first and first.index or nil })
		if ctx.isStudio then
			Workspace:SetAttribute("AmbushStats", string.format("casts=%d ambushes=%d resets=%d", Stats.casts, Stats.ambushes, Stats.resets))
		end
		return nil
	end,
}
