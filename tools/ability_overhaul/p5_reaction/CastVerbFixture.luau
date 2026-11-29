--!nonstrict
-- Studio-only fixture adapter for the pet ability overhaul, package 5 (ground and enemy reaction).
-- Package 2 builds the server side of CastVerb in parallel; until it lands, this module stands in
-- for it in a private duplicate. It fires `CastVerb`, `CastAccepted` (`kit` = species string plus the
-- migrated `abilityKit` table) and `CastResolved` (`migrated = true`, `hits`) on the real
-- EchowingNet.CastFX remote, in the shape fixed by
-- reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md, against real
-- World 1 actors, and moves parked actors along `from -> to` the way package 2's displacement hook
-- is expected to. It is never mapped by Rojo: tools/agent_bridge or execute_luau inserts it into
-- ServerStorage.P5CastVerbFixture in a private place only. It refuses to run outside Studio.
--
--   local F = require(game.ServerStorage.P5CastVerbFixture)
--   F.Park("CalibrationYard", true)                         -- stop the zone's actors acting
--   F.Verb("Push", { zone = "CalibrationYard", count = 3, origin = Vector3, tier = "Heavy" })
--   F.Verb("Stagger", { ids = { "CalibrationYard.Guardian" } })
--   F.Resolved({ castId, tier = "Ultimate", hits = { { enemyId, damage, crit, defeated } } })
--   F.Legacy(enemyId)                                       -- today's un-migrated CastResolved shape
--
-- Payload fields emitted. Interfaces page minimum: castId, verb, at, origin, targets = { { enemyId,
-- boss, from, to, height, duration } }. Package 2's actual extras (AbilityEvents / AbilityMechanics):
-- ownerId, part; Mark targets `phase` = "apply" | "detonate" and ground marks (`ground`, `radius`, no
-- enemyId); Burn `targets = {}` with `field = { id, footprint, duration, tick, expiresAt }`; Guard
-- targets are allies (`ally` = "avatar" | species, `userId`). Fixture-only extras EnemyReaction also
-- accepts: generation, damage, tier, palette, residue, threat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

assert(RunService:IsStudio(), "P5CastVerbFixture is Studio-only")

local Fixture = {}

local serial = 0
local PALETTES = {
	T00 = { core = Color3.fromRGB(255, 252, 236), saturated = Color3.fromRGB(80, 196, 255), dark = Color3.fromRGB(22, 34, 66) },
	fire = { core = Color3.fromRGB(255, 244, 214), saturated = Color3.fromRGB(255, 120, 36), dark = Color3.fromRGB(56, 20, 14) },
	ink = { core = Color3.fromRGB(230, 222, 255), saturated = Color3.fromRGB(140, 90, 255), dark = Color3.fromRGB(18, 12, 30) },
	gold = { core = Color3.fromRGB(255, 250, 225), saturated = Color3.fromRGB(255, 198, 60), dark = Color3.fromRGB(60, 40, 16) },
}
Fixture.Palettes = PALETTES

local function remote()
	return ReplicatedStorage:WaitForChild("EchowingNet"):WaitForChild("CastFX")
end

local function bridge(...)
	local b = ServerStorage:FindFirstChild("EchowingStudioBridge")
	if b then
		return b:Invoke(...)
	end
	return nil
end

local function now()
	return Workspace:GetServerTimeNow()
end

local function castId()
	serial += 1
	return ("T00:p5fixture:%d"):format(serial)
end

-- Live actors in a zone (or all), nearest first to `near`.
function Fixture.Enemies(zone, near)
	local out = {}
	local actors = Workspace:FindFirstChild("EnemyActors")
	if not actors then
		return out
	end
	for _, folder in actors:GetChildren() do
		if not zone or folder.Name == zone then
			for _, model in folder:GetChildren() do
				local root = model:FindFirstChild("HumanoidRootPart")
				if root and model:GetAttribute("EnemyDefeated") ~= true and model:GetAttribute("EnemyState") ~= "Dead" then
					table.insert(out, {
						id = model:GetAttribute("EnemyId"),
						generation = model:GetAttribute("EnemyGeneration"),
						guardian = model:GetAttribute("EnemyGuardian") == true,
						model = model,
						root = root,
						position = root.Position,
					})
				end
			end
		end
	end
	if typeof(near) == "Vector3" then
		table.sort(out, function(a, b)
			return (a.position - near).Magnitude < (b.position - near).Magnitude
		end)
	end
	return out
end

function Fixture.Park(zone, on)
	local n = 0
	for _, e in Fixture.Enemies(zone) do
		if bridge("enemy", "freeze", e.id, on ~= false) then
			n += 1
		end
	end
	return n
end

function Fixture.SetHealth(id, hp)
	return bridge("setHealth", id, hp)
end

-- Stand-in for package 2's displacement hook: slide a parked actor from -> to on the server clock
-- with the same ease-out the client draws (Pull/Push), keeping its facing.
function Fixture.Move(model, from, to, duration, at)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local start = at or now()
	local pivot = model:GetPivot()
	local rot = pivot - pivot.Position
	local offset = pivot.Position - root.Position
	local travel = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local base = root.Position
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local u = math.clamp((now() - start) / duration, 0, 1)
		local e = 1 - (1 - u) ^ 2
		if model.Parent then
			model:PivotTo(CFrame.new(base + travel * e + offset) * rot)
		end
		if u >= 1 then
			conn:Disconnect()
		end
	end)
	return true
end

function Fixture.Accept(opts)
	opts = opts or {}
	local id = opts.castId or castId()
	local origin = opts.origin or Vector3.zero
	local t = now()
	local payload = {
		castId = id,
		ownerId = (Players:GetPlayers()[1] or {}).UserId,
		action = "T00.Fixture",
		origin = origin,
		kit = "T00",
		abilityKit = {
			version = 1,
			speciesId = "T00",
			slot = opts.slot or "E",
			beat = 1,
			tier = opts.tier or "Heavy",
			archetype = opts.archetype or "STAMP",
			token = opts.token or "D-M",
			footprint = opts.footprint or { shape = "Disc", radius = 22 },
			tempo = "Standard",
			windupAt = t,
			releaseAt = t + 0.3,
			contactAt = t + 0.35,
			tailUntil = t + 2,
			caster = { kind = "avatar", userId = (Players:GetPlayers()[1] or {}).UserId, teamSlot = 0 },
			palette = opts.palette or PALETTES.T00,
			residue = opts.residue,
		},
	}
	remote():FireAllClients("CastAccepted", payload)
	return id, payload
end

-- Builds and fires one CastVerb. opts: zone, ids, count, origin, near, tier, palette, residue,
-- distance, height, duration, serverMove (default true for Pull/Push), lead (s), detonate, damage.
function Fixture.Verb(verb, opts)
	opts = opts or {}
	local list = {}
	if opts.ids then
		for _, id in opts.ids do
			for _, e in Fixture.Enemies(nil) do
				if e.id == id then
					table.insert(list, e)
				end
			end
		end
	else
		local enemies = Fixture.Enemies(opts.zone, opts.near or opts.origin)
		for i = 1, math.min(opts.count or 3, #enemies) do
			if not enemies[i].guardian or opts.includeGuardian then
				table.insert(list, enemies[i])
			end
		end
	end
	local at = now() + (opts.lead or 0.15)
	local origin = opts.origin
	if not origin then
		local sum = Vector3.zero
		for _, e in list do
			sum += e.position
		end
		origin = if #list > 0 then sum / #list + Vector3.new(0, 0, 8) else Vector3.zero
	end
	local id = opts.castId or castId()
	local targets = {}
	for _, e in list do
		local from = e.position
		local to = from
		local height, duration = 0, opts.duration
		local away = Vector3.new(from.X - origin.X, 0, from.Z - origin.Z)
		local dir = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, -1)
		if verb == "Pull" and not e.guardian then
			local d = math.min(opts.distance or 14, math.max(0, away.Magnitude - 3))
			to = from - dir * d
			duration = duration or 0.4
		elseif verb == "Push" and not e.guardian then
			to = from + dir * (opts.distance or 18)
			duration = duration or 0.45
		elseif verb == "Launch" and not e.guardian then
			to = from + dir * (opts.distance or 2)
			height = opts.height or 14
			duration = duration or 0.8
		elseif verb == "Slow" then
			duration = duration or 3
		elseif verb == "Freeze" or verb == "Stun" then
			duration = duration or 1.6
		elseif verb == "Mark" then
			duration = duration or 8
		elseif verb == "Stagger" then
			duration = 0.3
		elseif verb == "Burn" then
			duration = duration or 4
		end
		table.insert(targets, {
			enemyId = e.id,
			generation = e.generation,
			boss = e.guardian,
			from = from,
			to = to,
			height = height,
			duration = duration or 0.5,
			damage = opts.damage,
			phase = if verb == "Mark" then (if opts.detonate then "detonate" else "apply") else nil,
		})
		if (verb == "Pull" or verb == "Push" or verb == "Launch") and not e.guardian and opts.serverMove ~= false and (to - from).Magnitude > 0.05 then
			Fixture.Move(e.model, from, to, duration, at)
		end
	end
	local ownerId = (Players:GetPlayers()[1] or {}).UserId
	local field = nil
	if verb == "Burn" then
		-- Package 2 shape: no enemy targets; the planted field carries its footprint and expiry.
		targets = {}
		local duration = opts.duration or 4
		field = {
			id = serial,
			footprint = opts.footprint or { token = "D-S", kind = "disc", scale = 0.85, origin = origin, direction = Vector3.new(0, 0, -1), radius = 16 * 0.85 },
			duration = duration,
			tick = 0.5,
			expiresAt = at + duration,
		}
	elseif verb == "Guard" then
		-- Package 2 shape: the guarded allies (the avatar and team pets in range).
		targets = {}
		local player = Players:GetPlayers()[1]
		local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local duration = opts.duration or 4
		if root then
			table.insert(targets, { enemyId = nil, boss = false, from = root.Position, to = root.Position, height = 0, duration = duration, ally = "avatar", userId = ownerId })
		end
		for _, species in opts.pets or {} do
			local frame = player and player:GetAttribute("PetFrame" .. species)
			local at2 = if typeof(frame) == "CFrame" then frame.Position else origin
			table.insert(targets, { enemyId = nil, boss = false, from = at2, to = at2, height = 0, duration = duration, ally = species, userId = ownerId })
		end
	elseif verb == "Mark" and opts.ground then
		local duration = opts.duration or 8
		table.insert(targets, { enemyId = nil, boss = false, from = origin, to = origin, height = 0, duration = duration, phase = if opts.detonate then "detonate" else "apply", ground = true, radius = opts.radius or 10 })
	end
	local payload = {
		castId = id,
		ownerId = ownerId,
		verb = verb,
		at = at,
		origin = origin,
		targets = targets,
		part = 1,
		field = field,
		tier = opts.tier,
		palette = opts.palette or PALETTES.T00,
		residue = opts.residue,
		threat = opts.threat,
	}
	remote():FireAllClients("CastVerb", payload)
	return { castId = id, at = at, origin = origin, targets = #targets, payload = payload }
end

-- A migrated CastResolved carrying `hits` (the per-hit tier reaction).
function Fixture.Resolved(opts)
	local id = opts.castId or castId()
	local hits, targets = {}, {}
	for _, h in opts.hits do
		local e = nil
		for _, x in Fixture.Enemies(nil) do
			if x.id == h.enemyId then
				e = x
			end
		end
		table.insert(hits, { enemyId = h.enemyId, position = e and e.position, damage = h.damage or 1250, crit = h.crit == true, defeated = h.defeated })
		table.insert(targets, { enemyId = h.enemyId, generation = e and e.generation, damage = h.damage or 1250, crit = h.crit == true, defeated = h.defeated == true })
	end
	local payload = {
		castId = id,
		ownerId = (Players:GetPlayers()[1] or {}).UserId,
		kit = "T00",
		migrated = true,
		action = "T00.Fixture",
		outcome = "enemy",
		origin = opts.origin,
		targets = targets,
		hits = hits,
		hitsAlreadyShown = true,
	}
	remote():FireAllClients("CastResolved", payload)
	return payload
end

-- Today's un-migrated shape (string kit, no hits): EnemyReaction must ignore it.
function Fixture.Legacy(enemyId)
	local e
	for _, x in Fixture.Enemies(nil) do
		if x.id == enemyId then
			e = x
		end
	end
	local payload = {
		castId = castId(),
		ownerId = (Players:GetPlayers()[1] or {}).UserId,
		kit = "S02",
		action = "S02.Basic",
		outcome = "enemy",
		origin = e and e.position,
		targets = { { enemyId = enemyId, generation = e and e.generation, damage = 12, crit = false, hp = 100, defeated = false } },
	}
	remote():FireAllClients("CastResolved", payload)
	return payload
end

return Fixture
