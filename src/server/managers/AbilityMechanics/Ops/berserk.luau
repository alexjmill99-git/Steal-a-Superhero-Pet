--!nonstrict
-- Hook op "berserk" (F01 Razorlynx, Berserker; batch 5 registry, lead-approved 2 Dec 17:40). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept seam only, no init edit.
--
--   { op = "berserk" } on every row and M1 beat of the kit; the numbers live in kit.hook.berserk:
--   { below = 0.5, deep = 0.25, extra = 2, deepExtra = 3, share = 0.3, spacing = 0.08, regen = 0.04, regenFor = 20 }
--
-- At acceptance:
--   * h = the caster's health fraction: a pet cast reads the owner attribute PetHP<casterKey> / MaxHealth; a manual
--     (avatar) cast reads the Humanoid. Studio fixture BerserkFixture (player or Workspace attribute): a number 0..1
--     replaces h; "off" makes the op do nothing at all (no extra slashes, no regeneration).
--   * h < below: the cast gains `extra` damaging parts (`deepExtra` when h < deep). Each is a copy of the move's last
--     original part's placed footprint (latest end; a sweep is dropped, so the whole shape strikes at once), landing
--     last.endsAt + spacing x k, for `share` of the cast's damage, no verbs, flagged berserk = true. They are struck
--     through the normal part query (caster's current zone, every enemy inside, no cap). The tail moves to the last
--     extra slash + 0.3 s when that is later.
--   * Fast healing: the caster (team pet or avatar) is armed for `regenFor` s. One server loop (started on the first
--     arming, stopped when no caster is armed or the switch is off) heals every armed caster `regen` x max health once
--     a second: a pet through PetRoles.HealPet (downed pets stay down), the avatar's Humanoid only while alive.
-- Clients and the gate read abilityKit.hook.berserk = { active, health, extra, share, slashes = { { index, at } },
-- footprints = { Tokens.Describe of each extra slash } } (H4: op-appended parts, J10).
-- Studio: Berserk.Log keeps the last 64 events; Berserk.Stats = { ticks, healed, loopMicros, loops }.
-- Inert for every kit whose rows do not name the op.

local Workspace = game:GetService("Workspace")

local FIXTURE = "BerserkFixture"

local Berserk = { name = "berserk" }
Berserk.Log = {}
Berserk.Stats = { ticks = 0, healed = 0, loopMicros = 0, loops = 0 }

local armed = {} -- player -> { [casterKey] = untilTime }
local looping = false

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Berserk.Log, entry)
	if #Berserk.Log > 64 then
		table.remove(Berserk.Log, 1)
	end
end

local function rule(kit)
	return (kit and kit.hook and kit.hook.berserk) or {}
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
	local n = tonumber(value)
	return if n then math.clamp(n, 0, 1) else nil
end

local function humanoidOf(player)
	local character = player and player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function healthOf(ctx, cast)
	local player = cast.owner
	if cast.fromPet and cast.casterKey and cast.casterKey ~= "avatar" then
		local hp = player:GetAttribute("PetHP" .. tostring(cast.casterKey))
		local max = player:GetAttribute("PetMaxHP" .. tostring(cast.casterKey)) or ctx.MaxHealth or 100
		return if type(hp) == "number" and max > 0 then math.clamp(hp / max, 0, 1) else 1
	end
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.MaxHealth > 0 then
		return math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
	end
	return 1
end

local function regenTick(ctx)
	local now = Workspace:GetServerTimeNow()
	for player, keys in armed do
		if not player.Parent then
			armed[player] = nil
			continue
		end
		for key, entry in keys do
			if now > entry.untilAt then
				keys[key] = nil
				continue
			end
			local amount = (player:GetAttribute("PetMaxHP" .. key) or ctx.MaxHealth or 100) * entry.regen
			if key == "avatar" then
				local humanoid = humanoidOf(player)
				if humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * entry.regen)
					Berserk.Stats.healed += 1
				end
			elseif ctx.PetRoles and ctx.PetRoles.HealPet then
				if ctx.PetRoles.HealPet(player, key, amount) then
					Berserk.Stats.healed += 1
				end
			end
		end
		if next(keys) == nil then
			armed[player] = nil
		end
	end
end

local function startLoop(ctx)
	if looping then
		return
	end
	looping = true
	Berserk.Stats.loops += 1
	task.spawn(function()
		while next(armed) ~= nil and (not ctx.Enabled or ctx.Enabled()) do
			task.wait(1)
			local t0 = os.clock()
			local ok, err = pcall(regenTick, ctx)
			Berserk.Stats.loopMicros += (os.clock() - t0) * 1e6
			Berserk.Stats.ticks += 1
			if ctx.isStudio then
				-- Studio only: a readable copy of the stats (MCP-run code gets its own module copies).
				local s = Berserk.Stats
				game:GetService("ServerStorage"):SetAttribute("BerserkStats", string.format("ticks=%d healed=%d loopMicros=%.1f loops=%d", s.ticks, s.healed, s.loopMicros, s.loops))
			end
			if not ok then
				warn("[berserk] regen failed: " .. tostring(err))
			end
		end
		table.clear(armed)
		looping = false
	end)
end

local function appendSlashes(ctx, cast, r, count, tailUntil)
	local last
	for _, part in cast.parts do
		if not part.berserk and (not last or part.endsAt > last.endsAt or (part.endsAt == last.endsAt and part.index > last.index)) then
			last = part
		end
	end
	if not last or not last.footprint then
		return tailUntil, {}
	end
	local index = 0
	for _, part in cast.parts do
		index = math.max(index, part.index)
	end
	local spacing = math.max(0.02, r.spacing or 0.08)
	local added = {}
	for k = 1, count do
		local at = last.endsAt + spacing * k
		local part = {
			index = index + k,
			footprint = table.clone(last.footprint),
			at = at,
			endsAt = at,
			share = r.share or 0.3,
			verbs = {},
			berserk = true,
		}
		table.insert(cast.parts, part)
		table.insert(added, part)
	end
	ctx.rephase(cast.parts)
	local lastAt = added[#added].endsAt
	return math.max(tailUntil, lastAt + 0.3), added
end

function Berserk.accept(ctx, cast, op, now, tailUntil)
	if op.op ~= "berserk" then
		return nil
	end
	local fixture = fixtureOf(ctx, cast.owner)
	if fixture == "off" then
		return nil
	end
	local r = rule(cast.kit)
	local health = if type(fixture) == "number" then fixture else healthOf(ctx, cast)
	local below = r.below or 0.5
	local count = 0
	if health < below then
		count = if health < (r.deep or 0.25) then (r.deepExtra or 3) else (r.extra or 2)
	end
	local newTail, added = tailUntil, {}
	if count > 0 then
		newTail, added = appendSlashes(ctx, cast, r, count, tailUntil)
	end
	-- Fast healing: arm this caster for regenFor seconds.
	local key = if cast.fromPet and cast.casterKey and cast.casterKey ~= "avatar" then tostring(cast.casterKey) else "avatar"
	local player = cast.owner
	if typeof(player) == "Instance" and player:IsA("Player") then
		armed[player] = armed[player] or {}
		armed[player][key] = { untilAt = now + (r.regenFor or 20), regen = r.regen or 0.04 }
		startLoop(ctx)
	end
	local slashes, footprints = {}, {}
	for _, part in added do
		table.insert(slashes, { index = part.index, at = part.at })
		table.insert(footprints, ctx.Tokens.Describe(part.footprint))
	end
	ctx.setHook(cast, "berserk", {
		active = count > 0,
		health = health,
		extra = count,
		share = r.share or 0.3,
		slashes = slashes,
		footprints = footprints,
	})
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "berserk", health = health, extra = count })
	log(ctx, { kind = "BerserkAccept", castId = cast.info and cast.info.castId, key = key, health = health, extra = count, at = now })
	return if count > 0 then newTail else nil
end

-- Studio: forget every armed caster (the loop stops on its next tick).
function Berserk.StudioReset()
	table.clear(armed)
	return true
end

return Berserk
