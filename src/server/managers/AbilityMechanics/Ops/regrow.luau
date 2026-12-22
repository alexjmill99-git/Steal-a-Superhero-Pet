-- Hook op "regrow" (S46 Mendgill, Regrowth; batch 6 registry, lead-approved 3 Dec). Ops loader module (package 2,
-- coordinator ruling #3751): shared code only through ctx.
--
-- Regrowth: "It heals itself and nearby pets a little with every move." Row or beat entry
--   { op = "regrow", heal = h, radius = r [, partHeal = p, part = n] }
-- * accept seam (every cast): heals h x max health to the caster (the casting pet through ctx.PetRoles.HealPet on an
--   autonomous cast, the owner's Humanoid on a manual cast), to every combat-team pet whose PetFrame<id> lies within r
--   (flat) of cast.origin, and to the owner's Humanoid when it is alive and within r. A downed pet stays down (HealPet).
-- * part seam (only entries with partHeal, on MULTI part n when `part` is set): heals p x max health to every team pet
--   and the owner's avatar standing inside that part's footprint (Tokens.Contains), E "heals the team inside" and Q's
--   petals.
-- Zone scope (lead condition 1): nothing is healed unless the owner's current zone is the cast's zone.
-- One HealPet call (or one Humanoid write) per target per cast or part (condition 3): targets are de-duplicated, so
-- regrow beside L05 drain, L08 rebirth and S08 absorb on one team never double-writes a body in one seam.
-- Growth ("anything it loses grows back bigger") is baseline only: kit hook.taken { counter = "Growth" } and a per-part
-- gain on M1 beat 3; this op only reports the counter. Client state: setHook(cast, "regrow", { heal, radius, partHeal,
-- growth, max, healed = { avatar = amount?, pets = { [id] = amount } } }) at acceptance (abilityKit.hook.regrow).
-- The op deals no damage and strikes nothing: no footprints (H4 n/a), no caps.
-- Studio fixture: RegrowFixture (Workspace or player attribute, number) pins the Growth counter at every acceptance.
-- Inert for every kit without the op: every seam returns at once for ops whose name is not "regrow".

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local isStudio = RunService:IsStudio()

local Regrow = { name = "regrow" }

local DEFAULT_HEAL = 0.02 -- proposal: S46 batch 6
local DEFAULT_RADIUS = 24 -- proposal
local COUNTER = "Growth"

Regrow.Log = {}
Regrow.Stats = { accepts = 0, parts = 0, petHeals = 0, avatarHeals = 0, zoneSkips = 0 }

local function log(entry)
	if not isStudio then
		return
	end
	table.insert(Regrow.Log, entry)
	if #Regrow.Log > 64 then
		table.remove(Regrow.Log, 1)
	end
end

local function humanoidOf(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid"), character
end

local function flatDistance(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function fixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("RegrowFixture")
	if value == nil then
		value = Workspace:GetAttribute("RegrowFixture")
	end
	return tonumber(value)
end

local function sameZone(ctx, cast, player)
	local zone = ctx.ZoneOf and ctx.ZoneOf(player)
	local castZone = cast.info and cast.info.zone
	return zone == nil or castZone == nil or zone == castZone
end

-- Heals every target `inside(position)` accepts once; `casterFirst` adds the caster whatever its position.
local function heal(ctx, cast, fraction, inside, casterFirst)
	local player = cast.owner
	local healed = { pets = {} }
	if not player or not player.Parent or fraction <= 0 then
		return healed
	end
	if not sameZone(ctx, cast, player) then
		Regrow.Stats.zoneSkips += 1
		healed.skipped = "zone"
		return healed
	end
	local seen = {}
	local team = (ctx.teamOf and ctx.teamOf(player)) or {}
	local casterPet = if cast.fromPet then cast.casterKey else nil
	local function healPet(id)
		local maxPet = player:GetAttribute("PetMaxHP" .. id) or ctx.MaxHealth or 100
		if seen[id] or not (ctx.PetRoles and ctx.PetRoles.HealPet) then
			return
		end
		seen[id] = true
		if player:GetAttribute("PetDown" .. id) == true then
			return
		end
		local before = player:GetAttribute("PetHP" .. id)
		if ctx.PetRoles.HealPet(player, id, fraction * maxPet) then
			local after = player:GetAttribute("PetHP" .. id)
			healed.pets[id] = if type(before) == "number" and type(after) == "number" then after - before else fraction * maxPet
			Regrow.Stats.petHeals += 1
		end
	end
	if casterFirst and casterPet then
		healPet(casterPet)
	end
	for _, id in team do
		local frame = player:GetAttribute("PetFrame" .. id)
		if typeof(frame) == "CFrame" and inside(frame.Position) then
			healPet(id)
		end
	end
	local humanoid, character = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		local root = character and (character.PrimaryPart or character:FindFirstChild("HumanoidRootPart"))
		local isCaster = casterFirst and not cast.fromPet
		if isCaster or (root and inside(root.Position)) then
			local max = math.max(1, humanoid.MaxHealth)
			local before = humanoid.Health
			humanoid.Health = math.min(max, before + fraction * max)
			healed.avatar = humanoid.Health - before
			Regrow.Stats.avatarHeals += 1
		end
	end
	return healed
end

function Regrow.accept(ctx, cast, op, now, _tailUntil)
	if op.op ~= "regrow" then
		return nil
	end
	local player = cast.owner
	if not player then
		return nil
	end
	Regrow.Stats.accepts += 1
	local hooks = cast.hooks or ctx.Hooks.For(player, cast.casterKey)
	local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
	local fixed = fixture(player)
	if fixed then
		hooks.counters[COUNTER] = nil
		ctx.Hooks.Add(hooks, COUNTER, fixed, rules[COUNTER], now)
	end
	local growth = ctx.Hooks.Value(hooks, COUNTER, now)
	local radius = op.radius or DEFAULT_RADIUS
	local origin = cast.origin
	local fraction = op.heal or DEFAULT_HEAL
	local healed = heal(ctx, cast, fraction, function(position)
		return typeof(origin) == "Vector3" and flatDistance(position, origin) <= radius
	end, true)
	ctx.setHook(cast, "regrow", {
		heal = fraction,
		radius = radius,
		partHeal = op.partHeal,
		part = op.part,
		growth = growth,
		max = rules[COUNTER] and rules[COUNTER].max or nil,
		healed = healed,
		fixed = fixed,
	})
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "regrow", seam = "accept", growth = growth, healed = healed })
	log({ kind = "Accept", castId = cast.info and cast.info.castId, growth = growth, healed = healed, at = now })
	return nil
end

function Regrow.part(ctx, cast, part, op, _partResults, now, _params)
	if op.op ~= "regrow" or not op.partHeal then
		return false
	end
	if op.part ~= nil and op.part ~= part.index then
		return false
	end
	Regrow.Stats.parts += 1
	local fp = part.footprint
	local healed = heal(ctx, cast, op.partHeal, function(position)
		return fp ~= nil and ctx.Tokens.Contains(fp, position, 0)
	end, false)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "regrow", seam = "part", part = part.index, healed = healed })
	log({ kind = "Part", castId = cast.info and cast.info.castId, part = part.index, healed = healed, at = now })
	return false
end

-- Studio probe (execute_luau requires its own module copy, so the live log is read through this bindable).
if isStudio then
	local ServerStorage = game:GetService("ServerStorage")
	local probe = ServerStorage:FindFirstChild("RegrowStudioProbe") or Instance.new("BindableFunction")
	probe.Name = "RegrowStudioProbe"
	probe.OnInvoke = function(command)
		if command == "reset" then
			for k in Regrow.Stats do
				Regrow.Stats[k] = 0
			end
			table.clear(Regrow.Log)
			return true
		end
		return { stats = Regrow.Stats, log = Regrow.Log }
	end
	probe.Parent = ServerStorage
end

return Regrow
