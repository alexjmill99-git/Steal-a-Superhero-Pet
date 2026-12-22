-- Hook op "drain" (L05 Duskfang, Vampiric drain; batch 5 registry, lead-approved 2 Dec 17:45). Ops loader module
-- (package 2, coordinator ruling #3751): shared code only through ctx.
--
-- Drain: every hit pulls a life mote back. Row or beat entry { op = "drain", perMote = p }. After each damaging part
-- (part seam), one mote per result in partResults (each enemy hit; an enemy under two overlapping parts gives two;
-- no cap). partResults only holds enemies of the caster's current zone (contact queries Enemies.Candidates(zone)),
-- so motes are zone-scoped. heal = motes x perMote x max health, applied to
--   * the owner's L05 team pet through ctx.PetRoles.HealPet (a downed pet stays down), and
--   * the owner's Humanoid (alive only),
-- on manual and autonomous casts alike. Overfill (the part of a heal past full health, either body) is added, as a
-- fraction of that body's max health, to ONE shield pool per owner (kit hook.drain.shieldMax, default 0.5: a counter
-- maximum, not a target cap). The pool is lost `lifetime` s (default 8) after its last fill.
-- While an owner's pool is above 0, the op watches that owner's Humanoid.HealthChanged and the PetHPL05 attribute.
-- Each drop (any damage source) is refunded at once from the pool and only from the pool, never past full health.
-- A drop to 0 (dead avatar, or PetDownL05) is not refunded: HealPet cannot revive. L08's rebirth fall guard keeps
-- its pet at full health inside DamagePet, so the attribute rises, no drop is seen, and the two never race. The
-- watchers connect when a pool goes above 0 and disconnect when it empties or expires.
--
-- Client state: setHook(cast, "drain", { perMote, shield, shieldMax }) at acceptance (abilityKit.hook.drain). After each
-- part that hit something, one owner attribute write AbilityDrainL05 = JSON { castId, part, motes = { {id, x, y, z} },
-- heal, healed = { pet, avatar }, shield, at }. Pool changes (fill, refund, expiry) write the number attribute
-- AbilityDrainShieldL05 (fraction of max health) for the shield cue.
-- The op deals no damage and strikes nothing, so it publishes no footprints (H4 not needed).
-- Studio fixture: DrainShieldFixture (Workspace or player attribute, 0..shieldMax) pins the owner's pool at every
-- acceptance. Drain.Log keeps the last 64 events in Studio; Drain.Stats counts watcher work.
--
-- Inert for every kit without the op: every seam returns at once for ops whose name is not "drain".

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local isStudio = RunService:IsStudio()

local Drain = { name = "drain" }

local SPECIES = "L05"
local DEFAULT_PER_MOTE = 0.02 -- proposal: L05 batch 5
local DEFAULT_SHIELD_MAX = 0.5 -- proposal
local DEFAULT_LIFETIME = 8 -- proposal

local pools = setmetatable({}, { __mode = "k" }) -- player -> { shield, max, untilAt, conns, lastHealth, refunding }
local ctxRef = nil

Drain.Log = {}
Drain.Stats = { refunds = 0, refunded = 0, watchEvents = 0, watchMicros = 0, writes = 0, lastWriteBytes = 0, maxWriteBytes = 0 }

local function log(entry)
	if not isStudio then
		return
	end
	table.insert(Drain.Log, entry)
	if #Drain.Log > 64 then
		table.remove(Drain.Log, 1)
	end
end

local function rule(kit)
	return (kit and kit.hook and kit.hook.drain) or {}
end

local function petMax(ctx)
	return (ctx and ctx.MaxHealth) or 100
end

local function humanoidOf(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function publishShield(player, pool)
	if player.Parent then
		player:SetAttribute("AbilityDrainShieldL05", if pool then math.floor(pool.shield * 1000 + 0.5) / 1000 else 0)
	end
end

local function disconnect(pool)
	for _, c in pool.conns do
		c:Disconnect()
	end
	table.clear(pool.conns)
end

local function clear(player)
	local pool = pools[player]
	if pool then
		disconnect(pool)
		pools[player] = nil
	end
	publishShield(player, nil)
end

-- Spend the pool on a drop of `drop` (in that body's max-health fraction); returns the refunded fraction.
local function spend(pool, drop)
	local refund = math.min(drop, pool.shield)
	pool.shield -= refund
	return refund
end

local function watch(player, pool)
	if #pool.conns > 0 then
		return
	end
	local humanoid = humanoidOf(player)
	if humanoid then
		pool.lastHealth = humanoid.Health
		table.insert(pool.conns, humanoid.HealthChanged:Connect(function(health)
			local t0 = os.clock()
			Drain.Stats.watchEvents += 1
			local before = pool.lastHealth or health
			pool.lastHealth = health
			if pool.refunding or health >= before or health <= 0 or pool.shield <= 0 then
				Drain.Stats.watchMicros += (os.clock() - t0) * 1e6
				return
			end
			local max = math.max(1, humanoid.MaxHealth)
			local refund = spend(pool, (before - health) / max) * max
			if refund > 0 then
				pool.refunding = true
				humanoid.Health = math.min(humanoid.MaxHealth, health + refund)
				pool.lastHealth = humanoid.Health
				pool.refunding = false
				Drain.Stats.refunds += 1
				Drain.Stats.refunded += refund / max
				log({ kind = "Refund", body = "avatar", drop = before - health, refund = refund, shield = pool.shield, at = Workspace:GetServerTimeNow() })
				publishShield(player, pool)
			end
			if pool.shield <= 0 then
				clear(player)
			end
			Drain.Stats.watchMicros += (os.clock() - t0) * 1e6
		end))
	end
	pool.lastPet = player:GetAttribute("PetHP" .. SPECIES)
	table.insert(pool.conns, player:GetAttributeChangedSignal("PetHP" .. SPECIES):Connect(function()
		local t0 = os.clock()
		Drain.Stats.watchEvents += 1
		local hp = player:GetAttribute("PetHP" .. SPECIES)
		local before = pool.lastPet
		pool.lastPet = hp
		if pool.refunding or type(hp) ~= "number" or type(before) ~= "number" or hp >= before or hp <= 0
			or player:GetAttribute("PetDown" .. SPECIES) == true or pool.shield <= 0 then
			Drain.Stats.watchMicros += (os.clock() - t0) * 1e6
			return
		end
		local max = player:GetAttribute("PetMaxHP" .. SPECIES) or petMax(ctxRef)
		local refund = spend(pool, (before - hp) / max) * max
		if refund > 0 and ctxRef and ctxRef.PetRoles and ctxRef.PetRoles.HealPet then
			pool.refunding = true
			ctxRef.PetRoles.HealPet(player, SPECIES, refund)
			pool.lastPet = player:GetAttribute("PetHP" .. SPECIES)
			pool.refunding = false
			Drain.Stats.refunds += 1
			Drain.Stats.refunded += refund / max
			log({ kind = "Refund", body = "pet", drop = before - hp, refund = refund, shield = pool.shield, at = Workspace:GetServerTimeNow() })
			publishShield(player, pool)
		end
		if pool.shield <= 0 then
			clear(player)
		end
		Drain.Stats.watchMicros += (os.clock() - t0) * 1e6
	end))
end

local function expireLater(player, pool)
	local untilAt = pool.untilAt
	task.delay(math.max(0, untilAt - Workspace:GetServerTimeNow()) + 0.05, function()
		if pools[player] == pool and pool.untilAt == untilAt then
			log({ kind = "Expire", shield = pool.shield, at = Workspace:GetServerTimeNow() })
			clear(player)
		end
	end)
end

local function fill(player, kit, amount, now)
	if amount <= 0 then
		return pools[player]
	end
	local r = rule(kit)
	local pool = pools[player]
	if not pool then
		pool = { shield = 0, conns = {} }
		pools[player] = pool
	end
	pool.max = r.shieldMax or DEFAULT_SHIELD_MAX
	pool.shield = math.min(pool.max, pool.shield + amount)
	pool.untilAt = now + (r.lifetime or DEFAULT_LIFETIME)
	watch(player, pool)
	expireLater(player, pool)
	publishShield(player, pool)
	return pool
end

local function fixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("DrainShieldFixture")
	if value == nil then
		value = Workspace:GetAttribute("DrainShieldFixture")
	end
	return tonumber(value)
end

function Drain.bind(ctx)
	ctxRef = ctx
end

-- At acceptance: the fixture pin and the client's view of the pool.
function Drain.accept(ctx, cast, op, now, _tailUntil)
	if op.op ~= "drain" then
		return nil
	end
	ctxRef = ctxRef or ctx
	local player = cast.owner
	if not player then
		return nil
	end
	local fixed = fixture(player)
	if fixed then
		local r = rule(cast.kit)
		local max = r.shieldMax or DEFAULT_SHIELD_MAX
		local pool = pools[player]
		if not pool then
			pool = { shield = 0, conns = {} }
			pools[player] = pool
		end
		pool.max = max
		pool.shield = math.clamp(fixed, 0, max)
		pool.untilAt = now + (r.lifetime or DEFAULT_LIFETIME)
		if pool.shield > 0 then
			watch(player, pool)
			expireLater(player, pool)
		end
		publishShield(player, pool)
	end
	local pool = pools[player]
	local r = rule(cast.kit)
	ctx.setHook(cast, "drain", {
		perMote = op.perMote or DEFAULT_PER_MOTE,
		shield = pool and pool.shield or 0,
		shieldMax = r.shieldMax or DEFAULT_SHIELD_MAX,
		fixed = fixed,
	})
	return nil
end

-- After each damaging part: motes, heals, overfill, one attribute write when the part hit something.
function Drain.part(ctx, cast, part, op, partResults, now, _params)
	if op.op ~= "drain" then
		return false
	end
	ctxRef = ctxRef or ctx
	local player = cast.owner
	if not player or #partResults == 0 then
		return false
	end
	local motes = {}
	for _, r in partResults do
		local p = r.hitPoint
		if typeof(p) == "Vector3" then
			table.insert(motes, { r.enemyId, math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10 })
		else
			table.insert(motes, { r.enemyId })
		end
	end
	local share = #motes * (op.perMote or DEFAULT_PER_MOTE)
	local overfill = 0
	local healed = {}
	-- The pet.
	local maxPet = player:GetAttribute("PetMaxHP" .. SPECIES) or petMax(ctx)
	if ctx.PetRoles and ctx.PetRoles.HealPet and player:GetAttribute("PetDown" .. SPECIES) ~= true then
		local before = player:GetAttribute("PetHP" .. SPECIES)
		before = if type(before) == "number" then before else maxPet
		local amount = share * maxPet
		local pool = pools[player]
		if pool then
			pool.refunding = true
		end
		if ctx.PetRoles.HealPet(player, SPECIES, amount) then
			healed.pet = math.min(maxPet, before + amount) - before
			overfill += math.max(0, before + amount - maxPet) / maxPet
		end
		if pool then
			pool.lastPet = player:GetAttribute("PetHP" .. SPECIES)
			pool.refunding = false
		end
	end
	-- The owner.
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		local max = math.max(1, humanoid.MaxHealth)
		local before = humanoid.Health
		local amount = share * max
		local pool = pools[player]
		if pool then
			pool.refunding = true
		end
		humanoid.Health = math.min(max, before + amount)
		if pool then
			pool.lastHealth = humanoid.Health
			pool.refunding = false
		end
		healed.avatar = math.min(max, before + amount) - before
		overfill += math.max(0, before + amount - max) / max
	end
	local pool = fill(player, cast.kit, overfill, now)
	local data = {
		castId = cast.info.castId,
		part = part.index,
		motes = motes,
		heal = share,
		healed = healed,
		shield = pool and pool.shield or 0,
		at = now,
	}
	local json = HttpService:JSONEncode(data)
	if player.Parent then
		player:SetAttribute("AbilityDrainL05", json)
	end
	Drain.Stats.writes += 1
	Drain.Stats.lastWriteBytes = #json
	Drain.Stats.maxWriteBytes = math.max(Drain.Stats.maxWriteBytes, #json)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "drain", part = part.index, motes = #motes, heal = share, overfill = overfill, shield = data.shield })
	log({ kind = "Drain", castId = cast.info.castId, part = part.index, motes = #motes, heal = share, healed = healed, overfill = overfill, shield = data.shield, at = now })
	return false
end

-- Studio probe: the pools.
function Drain.Pools()
	local out = {}
	for player, pool in pools do
		out[player.Name] = { shield = pool.shield, max = pool.max, untilAt = pool.untilAt, watching = #pool.conns }
	end
	return out
end

-- Studio probe (execute_luau requires its own module copy, so the live stats are read through this bindable).
if isStudio then
	local ServerStorage = game:GetService("ServerStorage")
	local probe = ServerStorage:FindFirstChild("DrainStudioProbe") or Instance.new("BindableFunction")
	probe.Name = "DrainStudioProbe"
	probe.OnInvoke = function(command, args)
		args = type(args) == "table" and args or {}
		local Players = game:GetService("Players")
		local player = Players:GetPlayers()[1]
		local roles = ctxRef and ctxRef.PetRoles
		local function vitals(id)
			return { hp = player and player:GetAttribute("PetHP" .. id), down = player and player:GetAttribute("PetDown" .. id) }
		end
		-- Lead condition 1 (team with L08 and S08): Studio-only team, fill and damage seams on the live modules.
		if command == "team" then
			local ok = roles and roles.StudioSupports and roles.StudioSupports(player, args.supports or {}) or false
			return { ok = ok, team = roles and roles.GetCombatTeam and roles.GetCombatTeam(player) or nil }
		elseif command == "fill" then
			local pool = fill(player, nil, args.amount or 0.5, Workspace:GetServerTimeNow())
			return { shield = pool and pool.shield, watching = pool and #pool.conns }
		elseif command == "damagePet" then
			local before = vitals(args.id)
			local applied = roles and roles.DamagePet and roles.DamagePet(player, args.id, args.amount or 10)
			task.wait(0.1)
			return { applied = applied, before = before, after = vitals(args.id), pools = Drain.Pools(), refunds = Drain.Stats.refunds }
		elseif command == "healPet" then
			return roles and roles.HealPet and roles.HealPet(player, args.id, args.amount or 1000)
		elseif command == "vitals" then
			local out = {}
			for _, id in args.ids or {} do
				out[id] = vitals(id)
			end
			return out
		elseif command == "reset" then
			for k in Drain.Stats do
				Drain.Stats[k] = 0
			end
			table.clear(Drain.Log)
			return true
		end
		return { stats = Drain.Stats, log = Drain.Log, pools = Drain.Pools() }
	end
	probe.Parent = ServerStorage
end

return Drain
