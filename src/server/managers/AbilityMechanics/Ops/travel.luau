--!nonstrict
-- Hook op "travel" (S24 Starglide, The board; batch 4, approved by the batch 4 lead 2 Dec). Module shape: package 2's
-- Ops loader (batch-4\assign\P2-ops-loader.md, coordinator ruling #3751); this file adds no line to init.luau.
--
-- Row op: { op = "travel", counter = "Speed", studs = 8 }. Studs the caster travels fill the kit counter `counter`
-- (max and lifetime from kit.hook.counters; S24: max 5, lifetime 2.5, so the counter empties 2.5 s after it last
-- gained, which is the decay): +1 per `studs` horizontal studs.
-- * accept: registers this caster with the one module sampler (Heartbeat, 10 Hz) and publishes the cast's hook
--   state. The first cast of a caster registers it and gains nothing (as S39's gain at = "idle").
-- * Position source: a pet cast samples the server pet record (cast.pet, CompanionMotion's persistent table, whose
--   .Position the server moves every tick); when that record is stale (rebuilt after a respawn or a >55-stud jump,
--   so its .root is not the owner's current HumanoidRootPart) it falls back to the owner's HumanoidRootPart. An avatar
--   cast samples the HumanoidRootPart. A step over 40 studs (teleport, respawn) resets the reference and adds nothing.
-- * Spend: the row's baseline `spend` (damagePerStack) takes the live counter at acceptance; the accept seam fires
--   just before runSpend, so the value reported here is the value spent. The op never takes or scales anything itself.
-- * abilityKit.hook.travel = { counter, before, spent, factor, max, studs, value } (before = stacks this cast spends,
--   factor = its damage factor, value = the counter left after acceptance).
-- * Studio fixture: the player or Workspace attribute SpeedFixture = n pins the counter at n on every sample (gate runs).
-- * One sampler for every caller; it disconnects when no caller remains (a caller drops 30 s after its last cast or
--   when its player leaves). Its cost per tick is in Travel.Stats (Studio).
-- Damage only: no footprint, no target or hit cap, zone-neutral. Inert for any kit without the op (no sampler starts).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local IS_STUDIO = RunService:IsStudio()
local PERIOD = 0.1 -- seconds between samples (10 Hz)
local JUMP = 40 -- studs: a larger step between samples is a teleport, not travel
local IDLE_DROP = 30 -- seconds after a caller's last cast before the sampler forgets it

local Travel = { name = "travel" }
local Stats = { ticks = 0, samples = 0, gains = 0, micros = 0, maxMicros = 0, callers = 0, connected = false }
Travel.Stats = Stats

local Hooks = nil -- ctx.Hooks, captured at the first accept
local callers = {} -- key -> caller
local connection = nil
local acc = 0

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function fixture(player)
	if not IS_STUDIO then
		return nil
	end
	local value = player:GetAttribute("SpeedFixture")
	if value == nil then
		value = Workspace:GetAttribute("SpeedFixture")
	end
	return tonumber(value)
end

local function ownerRoot(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function positionOf(caller)
	local root = ownerRoot(caller.player)
	local pet = caller.pet
	if pet and type(pet) == "table" and typeof(pet.Position) == "Vector3" and (pet.root == nil or pet.root == root) then
		return pet.Position
	end
	return root and root.Position
end

local function sample(now)
	local t0 = os.clock()
	for key, caller in callers do
		local player = caller.player
		if not player.Parent or now - caller.lastCast > IDLE_DROP then
			callers[key] = nil
			continue
		end
		Stats.samples += 1
		local pinned = fixture(player)
		if pinned then
			Hooks.Take(caller.hooks, caller.counter, now)
			Hooks.Add(caller.hooks, caller.counter, pinned, caller.rule, now)
			caller.last = nil
			continue
		end
		local position = positionOf(caller)
		if not position then
			caller.last = nil
			continue
		end
		local last = caller.last
		caller.last = position
		if not last then
			continue
		end
		local step = flat(position - last).Magnitude
		if step > JUMP then
			caller.carry = 0
			continue
		end
		caller.carry += step
		caller.travelled += step
		if caller.carry >= caller.studs then
			local stacks = math.floor(caller.carry / caller.studs)
			caller.carry -= stacks * caller.studs
			Hooks.Add(caller.hooks, caller.counter, stacks, caller.rule, now)
			Stats.gains += stacks
			if Hooks.Publish then
				Hooks.Publish(caller.hooks, now)
			end
		end
	end
	local micros = (os.clock() - t0) * 1e6
	Stats.ticks += 1
	Stats.micros += micros
	Stats.maxMicros = math.max(Stats.maxMicros, micros)
	if IS_STUDIO and Stats.ticks % 20 == 0 then
		-- Studio only: the live cost for the gate (MCP-run code requires its own module copy, so it reads this instead).
		Workspace:SetAttribute("TravelOpStats", string.format("ticks=%d samples=%d gains=%d avgMicros=%.2f maxMicros=%.1f callers=%d",
			Stats.ticks, Stats.samples, Stats.gains, Stats.micros / Stats.ticks, Stats.maxMicros, Stats.callers))
	end
	local n = 0
	for _ in callers do
		n += 1
	end
	Stats.callers = n
	if n == 0 and connection then
		connection:Disconnect()
		connection = nil
		Stats.connected = false
	end
end

local function ensureSampler()
	if connection then
		return
	end
	acc = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < PERIOD then
			return
		end
		acc = 0
		local ok, err = pcall(sample, Workspace:GetServerTimeNow())
		if not ok then
			Stats.lastError = tostring(err)
		end
	end)
	Stats.connected = true
end

function Travel.accept(ctx, cast, op, now, _tailUntil)
	Hooks = Hooks or ctx.Hooks
	local player = cast.owner
	if not Hooks or not player then
		return
	end
	local counter = op.counter or "Speed"
	local rules = (cast.kit and cast.kit.hook and cast.kit.hook.counters) or {}
	local rule = rules[counter]
	local hooks = cast.hooks or Hooks.For(player, cast.casterKey)
	local key = tostring(player.UserId) .. ":" .. tostring(cast.casterKey)
	local caller = callers[key]
	if not caller then
		caller = { player = player, casterKey = cast.casterKey, counter = counter, carry = 0, travelled = 0 }
		callers[key] = caller
	end
	caller.hooks, caller.rule, caller.studs = hooks, rule, op.studs or 8
	caller.pet = cast.pet -- refreshed every cast (CompanionMotion rebuilds the record after a respawn)
	caller.lastCast = now
	ensureSampler()
	-- Studio fixture: pin the counter at acceptance too, so a cast after an idle gap (the sampler dropped this caller)
	-- still spends the pinned Speed.
	local pinned = fixture(player)
	if pinned then
		Hooks.Take(hooks, counter, now)
		Hooks.Add(hooks, counter, pinned, rule, now)
	end

	-- The spend: package 2's accept seam fires BEFORE runSpend (Ops README, seam 1), and the sampler adds live, so the
	-- row's baseline `spend` (damagePerStack) takes exactly the value read here. This op only reports it; it never takes
	-- the counter or scales cast.damage (lead, 2 Dec).
	local spend = nil
	for _, candidate in (cast.spec and cast.spec.hookOps) or {} do
		if candidate.op == "spend" and candidate.counter == counter and not candidate.scale and not candidate.verb then
			spend = candidate
			break
		end
	end
	local value = Hooks.Value(hooks, counter, now)
	local before = if spend then value else 0
	local state = {
		counter = counter,
		before = before,
		spent = before > 0,
		factor = 1 + before * (if spend then spend.damagePerStack or 0 else 0),
		max = rule and rule.max,
		studs = caller.studs,
		value = if spend then 0 else value,
	}
	local setHook = ctx.setHook or ctx.SetHook
	if setHook then
		setHook(cast, "travel", state) -- rides to clients as abilityKit.hook.travel
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "travel", before = state.before, factor = state.factor, value = state.value, travelled = caller.travelled })
end

-- Studio: the live callers (gate reports and the A/B ledger).
function Travel.Debug()
	local out = {}
	for key, caller in callers do
		out[key] = { carry = caller.carry, travelled = caller.travelled, lastCast = caller.lastCast, pet = caller.pet ~= nil }
	end
	return { stats = Stats, callers = out, players = #Players:GetPlayers() }
end

return Travel
