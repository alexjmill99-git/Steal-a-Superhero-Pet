-- Hook op "rebirth" (L08 Dawnpyre, Rebirth; batch 4 registry, lead-approved 2 Dec 03:40). Ops loader module
-- (package 2, coordinator ruling #3751): shared code only through ctx.
--
-- Rebirth: when an L08 team pet falls (PetRoleManager.DamagePet would take its HP to 0), once per fight it does not go
-- down: it burns to ash where it stands and rises `delay` s later with a blast. "Once per fight" = once per zone visit
-- (the owner's combat zone and zone generation at the fall). The pet must be armed: any L08 pet cast with the op
-- (every L08 row carries { op = "rebirth" }) stores its pet record and damage unit. The fall guard (installed with
-- ctx.PetRoles.SetFallGuard; PetRoleManager hunk, batch 4) returns true, so DamagePet restores the pet to full health
-- and leaves PetDown false in the same call: the client never snaps it to its pen bed. While ash (fall .. fall + delay)
-- a CasterMovement record of kind "Rebirth" holds it in place (from = to, no arc), sets PetImmuneUntil<id> to the rise
-- (no enemy hits) and blocks its autonomous casts (TryPet skips a pet with a live move). At the rise (the movement's
-- onFinish, not aborted): a D-M disc (kit hook.rebirth.radius, default 22) around the risen pet strikes every enemy of
-- the owner's current zone inside it once, damage = the arming cast's unit x hook.rebirth.share (default 3.0), plus
-- hook.rebirth.verbs (Launch). No hit or target cap; zone-scoped through Enemies.Candidates. An aborted hold (pet
-- record rebuilt, teleport, role change) still leaves the pet alive at full health but deals no blast.
--
-- Q heal ({ op = "rebirth", heal = true, part = n }): after part n of the cast resolves, the owner's Humanoid and every
-- living team pet are healed by hook.rebirth.heal x max health (default 1.0) through ctx.PetRoles.HealPet. Downed pets
-- stay down (lead ruling 2 Dec 03:40).
--
-- Client and gate state: every armed cast carries abilityKit.hook.rebirth = { armed, used, delay, radius } (setHook).
-- The fall publishes the owner attribute PetRebirth<id> = JSON { fallAt, riseAt, point, radius, zone, footprints,
-- blastAt?, hits? } (H4: footprints are the blast's Tokens.Describe for the gate's law 10 drawn edge and edge trial).
-- Studio fixtures: PyreHeatFixture (player or Workspace attribute, 0-10) refills the Heat counter after every L08 cast,
-- so the next cast spends exactly that many stacks. Rebirth.Log keeps the last 64 events.
--
-- Inert for every kit without the op: the guard returns false unless this exact pet was armed by an L08 cast, and the
-- seams return at once for ops whose name is not "rebirth".

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local isStudio = RunService:IsStudio()

local Rebirth = { name = "rebirth" }

local DEFAULT_DELAY = 1.6
local DEFAULT_RADIUS = 22 -- D-M
local DEFAULT_SHARE = 3.0
local UP = Vector3.yAxis

local armed = setmetatable({}, { __mode = "k" }) -- player -> { [species] = arm }
local used = setmetatable({}, { __mode = "k" }) -- player -> { [species] = zoneKey }
local installed = false
local ctxRef = nil

Rebirth.Log = {}

local function log(entry)
	if not isStudio then
		return
	end
	table.insert(Rebirth.Log, entry)
	if #Rebirth.Log > 64 then
		table.remove(Rebirth.Log, 1)
	end
end

local function zoneKeyOf(zone, generation)
	return tostring(zone) .. ":" .. tostring(generation or 0)
end

-- The owner's zone now: ctx.ZoneOf(player) -> zone, generation when package 2 provides it, else the arming cast's.
local function currentZone(ctx, player, arm)
	if ctx.ZoneOf then
		local ok, zone, generation = pcall(ctx.ZoneOf, player)
		if ok and zone ~= nil then
			return zone, generation
		end
	end
	return arm.zone, arm.zoneGeneration
end

local function rule(kit)
	return (kit and kit.hook and kit.hook.rebirth) or {}
end

-- JSON-safe copy for the owner attribute: HttpService cannot encode Vector3 or CFrame, so they become arrays
-- ({x, y, z}; a CFrame becomes its position and look vector). The gate tool revives 3-number arrays as Vector3.
local function jsonSafe(value)
	local t = typeof(value)
	if t == "Vector3" then
		return { value.X, value.Y, value.Z }
	elseif t == "CFrame" then
		return { position = jsonSafe(value.Position), look = jsonSafe(value.LookVector) }
	elseif t == "table" then
		local out = {}
		for key, item in value do
			out[key] = jsonSafe(item)
		end
		return out
	elseif t == "number" or t == "string" or t == "boolean" then
		return value
	end
	return nil
end

local function publish(player, species, data)
	if player.Parent then
		player:SetAttribute("PetRebirth" .. species, HttpService:JSONEncode(data))
	end
end

local function heatFixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("PyreHeatFixture")
	if value == nil then
		value = Workspace:GetAttribute("PyreHeatFixture")
	end
	return tonumber(value)
end

-- The blast at the rise: every enemy of the owner's current zone inside the disc, once, no cap.
local function blast(ctx, player, species, arm, point, zone, generationOfZone, data)
	local r = rule(arm.kit)
	local now = Workspace:GetServerTimeNow()
	local Footprints, Enemies = ctx.Footprints, ctx.Enemies
	local fp = Footprints.Place({ token = "D-M" }, { caster = point }, arm.direction, nil, nil)
	fp.radius = r.radius or DEFAULT_RADIUS
	local generations = {}
	local candidates = Enemies.Candidates(player, zone)
	for _, enemy in candidates do
		generations[enemy.id] = enemy.generation
	end
	local cast = arm.cast
	local blastCast = {
		info = cast.info,
		owner = player,
		fromPet = true,
		pet = arm.pet,
		casterKey = species,
		kit = arm.kit,
		kitId = arm.kit and arm.kit.id,
		target = nil,
		serial = cast.serial,
		origin = point,
		beat = "rebirth",
		releaseAt = now,
		damage = arm.unit * (r.share or DEFAULT_SHARE),
		generations = generations,
		applications = {},
		criticals = {},
		results = {},
		hits = {},
		verbLog = {},
		hookLog = {},
		audience = cast.audience,
		hooks = cast.hooks,
		hook = {},
	}
	local params = ctx.SolidParams and ctx.SolidParams() or nil
	local hits = Footprints.Query(fp, candidates, params)
	local struck = {}
	for _, hit in hits do
		local result = ctx.applyDamage(blastCast, now, hit.enemy, hit.point, blastCast.damage, "rebirth")
		if result then
			table.insert(struck, hit)
		end
	end
	if #struck > 0 and r.verbs and ctx.Verbs and ctx.Verbs.OnHits then
		local ok, groups = pcall(ctx.Verbs.OnHits, { generations = generations, owner = player, cast = blastCast }, r.verbs, struck, now)
		if ok and ctx.emitVerb then
			for _, group in groups or {} do
				pcall(ctx.emitVerb, blastCast, group.verb, group.targets, point, now, nil, nil)
			end
		end
	end
	data.blastAt = now
	data.hits = #struck
	publish(player, species, data)
	log({ kind = "RebirthBlast", species = species, at = now, zone = zone, zoneGeneration = generationOfZone, hits = #struck, damage = blastCast.damage })
end

-- PetRoleManager fall guard: true keeps the pet up at full health (DamagePet restores it in the same call).
local function fallGuard(player, species)
	local ctx = ctxRef
	local arms = armed[player]
	local arm = arms and arms[species]
	if not ctx or not arm or not arm.pet then
		return false
	end
	if ctx.Enabled and not ctx.Enabled() then
		return false
	end
	local zone, generation = currentZone(ctx, player, arm)
	local key = zoneKeyOf(zone, generation)
	used[player] = used[player] or {}
	if used[player][species] == key then
		log({ kind = "RebirthSpent", species = species, zone = zone })
		return false -- once per fight: this zone visit already had its rebirth; the pet goes down normally
	end
	used[player][species] = key
	local r = rule(arm.kit)
	local now = Workspace:GetServerTimeNow()
	local delay = r.delay or DEFAULT_DELAY
	local pet = arm.pet
	local params = ctx.SolidParams and ctx.SolidParams() or nil
	local position = pet.Position
	local floor = (ctx.Floor and ctx.Floor(position, params)) or (position - UP * (ctx.PivotHeight or 1.45))
	local direction = arm.direction
	if pet.CFrame then
		local look = pet.CFrame.LookVector
		if Vector3.new(look.X, 0, look.Z).Magnitude > 1e-3 then
			direction = Vector3.new(look.X, 0, look.Z).Unit
		end
	end
	local fp = ctx.Footprints.Place({ token = "D-M" }, { caster = floor }, direction, nil, nil)
	fp.radius = r.radius or DEFAULT_RADIUS
	local data = {
		fallAt = now,
		riseAt = now + delay,
		point = { floor.X, floor.Y, floor.Z },
		radius = fp.radius,
		zone = zone,
		footprints = { jsonSafe(ctx.Tokens and ctx.Tokens.Describe and ctx.Tokens.Describe(fp) or { kind = "disc", radius = fp.radius, origin = floor }) },
	}
	publish(player, species, data)
	log({ kind = "RebirthFall", species = species, at = now, zone = zone, zoneGeneration = generation, riseAt = now + delay })
	ctx.Movement.Begin({
		key = "pet:" .. player.UserId .. ":" .. species,
		actor = "pet",
		kind = "Rebirth", -- no arc, no ease: an in-place hold (CasterMovement.arc/ease fall through)
		from = floor,
		to = floor,
		start = now,
		finish = now + delay,
		height = 0,
		direction = direction,
		lift = ctx.PivotHeight or 1.45,
		pet = pet,
		player = player,
		species = species,
		immuneUntil = now + delay + 0.1,
		immuneKey = "PetImmuneUntil" .. species,
		onFinish = function(_record, aborted)
			if aborted then
				log({ kind = "RebirthAborted", species = species })
				return
			end
			local ok, err = pcall(blast, ctx, player, species, arm, floor, zone, generation, data)
			if not ok then
				warn("[rebirth] blast failed: " .. tostring(err))
			end
		end,
	})
	return true
end

local function install(ctx)
	ctxRef = ctx
	if installed or not ctx.PetRoles or not ctx.PetRoles.SetFallGuard then
		return
	end
	installed = true
	ctx.PetRoles.SetFallGuard(fallGuard)
end

-- At acceptance: arm the caster pet (pet casts only) and refresh the Studio heat fixture.
function Rebirth.accept(ctx, cast, op, now, _tailUntil)
	if op.op ~= "rebirth" then
		return
	end
	install(ctx)
	local player = cast.owner
	local species = cast.casterKey
	local fixture = heatFixture(player)
	if fixture and cast.hooks and ctx.Hooks then
		local counters = cast.kit and cast.kit.hook and cast.kit.hook.counters
		local heat = ctx.Hooks.Value(cast.hooks, "Heat", now)
		ctx.Hooks.Add(cast.hooks, "Heat", math.clamp(fixture, 0, 10) - heat, counters and counters.Heat, now)
		ctx.Hooks.Publish(cast.hooks, now)
	end
	if not cast.fromPet or not cast.pet or species == "avatar" then
		if ctx.setHook then
			ctx.setHook(cast, "rebirth", { armed = false })
		end
		return
	end
	armed[player] = armed[player] or {}
	local arm = armed[player][species]
	if not arm or arm.pet ~= cast.pet then
		arm = {}
		armed[player][species] = arm
	end
	arm.pet = cast.pet
	arm.cast = cast
	arm.kit = cast.kit
	arm.unit = cast.unit or 0
	arm.zone = cast.info.zone
	arm.zoneGeneration = cast.info.zoneGeneration
	arm.direction = cast.direction
	local r = rule(cast.kit)
	local spent = used[player] and used[player][species] == zoneKeyOf(arm.zone, arm.zoneGeneration)
	if ctx.setHook then
		ctx.setHook(cast, "rebirth", { armed = true, used = spent == true, delay = r.delay or DEFAULT_DELAY, radius = r.radius or DEFAULT_RADIUS })
	end
end

-- After each damaging part: the Q's heal on its stated part.
function Rebirth.part(ctx, cast, part, op, _partResults, now, _params)
	if op.op ~= "rebirth" or not op.heal then
		return
	end
	if op.part and part.index ~= op.part then
		return
	end
	local player = cast.owner
	local share = rule(cast.kit).heal or 1
	local healed = {}
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * share)
		table.insert(healed, "avatar")
	end
	if ctx.PetRoles and ctx.PetRoles.HealPet and ctx.PetRoles.GetCombatTeam then
		for _, species in ctx.PetRoles.GetCombatTeam(player) do
			if ctx.PetRoles.HealPet(player, species, (player:GetAttribute("PetMaxHP" .. species) or ctx.MaxHealth or 100) * share) then
				table.insert(healed, species)
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "rebirth", heal = share, healed = healed, at = now })
	log({ kind = "RebirthHeal", castId = cast.info.castId, healed = healed, at = now })
end

-- Studio only (gate tool and A/B): forget this player's spent rebirths so the next fall in the same zone visit rises.
function Rebirth.StudioReset(player)
	if not isStudio then
		return false
	end
	if player then
		used[player] = nil
	else
		table.clear(used)
	end
	return true
end

return Rebirth
