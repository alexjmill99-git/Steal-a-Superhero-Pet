local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local RatchetPath = require(ReplicatedStorage.Shared.Pets.RatchetPath)
local AreaFlight = require(ReplicatedStorage.Shared.Pets.AreaFlight)
local BodyProfiles = require(ReplicatedStorage.Shared.Pets.StarterBodyProfile)
local EvolutionScale = require(ReplicatedStorage.Shared.Pets.EvolutionScale)
local Targeting = require(ReplicatedStorage.Shared.BatTargeting)
local Geometry = require(script.Parent.BatCombatGeometry)
local RequestLimiter = require(script.Parent.RequestLimiter)
local RosterLane = require(script.Parent.RosterLaneCombat)
local Motion = require(script.Parent.CompanionMotion)
local Tuning = require(ReplicatedStorage.Shared.CompanionTuning)
local Enemies = require(script.Parent.EnemyService)
local CastAdvisor = require(script.Parent.PetCastAdvisor)
local Lane = require(script.Parent.TeamCastLane)
-- Pet ability overhaul: migrated kits only, behind ReplicatedStorage.AbilityOverhaul (package 2).
local Mechanics = require(script.Parent.AbilityMechanics)

local Combat = {}
local roles, rewards, requestRemote, fxRemote
local sessions, active = {}, {}
local castSerial = 0
local castPrefix = HttpService:GenerateGUID(false)
local cosmeticRandom, criticalRandom = Random.new(), Random.new()
local isStudio = RunService:IsStudio()
local ledger = {}

local SHARED_LOCK = 0.22 -- proposal: echowing/combat.md
local SOLO_DAMAGE = 0.75 -- owner: 14-superhero-pets.md
local CRIT_CHANCE, CRIT_MULTIPLIER = 0.10, 2 -- proposal: echowing/combat.md
local HAND_OFFSET = Vector3.new(0.85, 0.3, -0.8) -- proposal: echowing/combat.md
local REQUEST_WINDOW, REQUEST_BURST, REQUEST_PER_SECOND = 32, 16, 12

local function remote(folder, name)
	local existing = folder:FindFirstChild(name)
	if existing then
		assert(existing:IsA("RemoteEvent"), name .. " must be a RemoteEvent")
		return existing
	end
	local instance = Instance.new("RemoteEvent")
	instance.Name = name
	instance.Parent = folder
	return instance
end

local function finite(value)
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function finiteAim(aim)
	return typeof(aim) == "Vector3" and finite(aim.X) and finite(aim.Y) and finite(aim.Z)
end

local function zoneAt(position)
	return Enemies.ZoneAt(position) or "Practice"
end

local function updateLife(player, state)
	local root = Enemies.Character(player)
	local character = player.Character
	if state.character ~= character or state.live ~= (root ~= nil) then
		state.focus = nil
		state.character = character
		state.live = root ~= nil
		state.lifeGeneration += 1
		player:SetAttribute("BatLifeGeneration", state.lifeGeneration)
	end
	local zone = if root then zoneAt(root.Position) else nil
	if state.zone ~= zone then
		state.focus = nil
		state.zone = zone
		player:SetAttribute("BatCombatZone", zone)
		state.zoneGeneration += 1
		player:SetAttribute("BatZoneGeneration", state.zoneGeneration)
	end
	return root
end

local function loadClocks(player, state)
	if not player:GetAttribute("BatProfileReady") then
		return
	end
	local saved = roles.GetCooldowns(player)
	if saved then
		local pet = Starters.Get(player:GetAttribute("BatKit"))
		for slot, move in pet.Moves do
			-- Pre-roster saves use numeric slots for Echowing.
			local legacy = if pet.Id == "S02" then saved[slot] else nil
			state.deadlines[slot] = math.max(saved[move.id] or 0, legacy or 0)
			player:SetAttribute("BatCooldown" .. slot, state.deadlines[slot])
		end
		for key, deadline in saved do
			if type(key) == "string" and type(deadline) == "number" and string.sub(key, 1, 4) == "pet:" then
				local action = string.sub(key, 5)
				state.petDeadlines[action] = math.max(state.petDeadlines[action] or 0, deadline)
			end
		end
		state.lockUntil = math.max(state.lockUntil, saved.lockUntil or 0)
		player:SetAttribute("BatSharedLock", state.lockUntil)
	end
end

local function setupPlayer(player)
	if sessions[player] then
		return
	end
	local state = {
		token = HttpService:GenerateGUID(false),
		sequence = 0,
		verdicts = {},
		deadlines = {},
		requestTokens = REQUEST_BURST,
		requestAt = Workspace:GetServerTimeNow(),
		lockUntil = 0,
		lifeGeneration = 0,
		zoneGeneration = 0,
		petDeadlines = {},
		pets = {},
	}
	sessions[player] = state
	player:SetAttribute("BatCombatSession", state.token)
	state.readyConnection = player:GetAttributeChangedSignal("BatProfileReady"):Connect(function()
		loadClocks(player, state)
	end)
	state.kitConnection = player:GetAttributeChangedSignal("BatKit"):Connect(function()
		loadClocks(player, state)
	end)
	if isStudio then
		state.fixtureConnection = player:GetAttributeChangedSignal("BatCombatFixtureRevision"):Connect(function()
			state.token = HttpService:GenerateGUID(false)
			state.sequence, state.lockUntil = 0, 0
			state.focus = nil
			for _, pet in state.pets do
				pet.readyAt = 0
			end
			table.clear(state.petDeadlines)
			table.clear(state.deadlines)
			table.clear(state.verdicts)
			loadClocks(player, state)
			player:SetAttribute("BatCombatSession", state.token)
		end)
	end
	loadClocks(player, state)
	updateLife(player, state)
end

local function socketProxy(root, move, params, fromPet)
	local position = root.Position
	local offset = HAND_OFFSET
	if (move.roster or move.returning) and not fromPet then
		local hand = root.Parent:FindFirstChild("RightHand") or root.Parent:FindFirstChild("Right Arm")
		if hand and hand:IsA("BasePart") then
			local wrist = hand.CFrame:PointToWorldSpace(Vector3.new(0, -hand.Size.Y * 0.40, 0))
			return Geometry.LegalOrigin(position, wrist, 0, params)
		end
	end
	if fromPet then
		-- Evolution size: CompanionMotion stamps the follower's body scale on its record.
		local body = EvolutionScale.Profile(BodyProfiles[root.id], root.evoScale or 1)
		local base = if body.Flying then 0 else body.GroundLift - Tuning.PivotHeight
		offset = body.CastOrigin + Vector3.yAxis * base
		-- Pets pass through walls (owner 11 Dec 2026), so a pet standing in a wall still casts from its own
		-- cast socket instead of fizzling on that wall; the cast's own sweep still stops at walls further on.
		return root.CFrame:PointToWorldSpace(offset), false
	end
	return Geometry.LegalOrigin(position, root.CFrame:PointToWorldSpace(offset), move.probe or 0, params)
end

local function proxy(root, move, params, fromPet)
	if not move.returning and (move.sector or move.lane or move.disc) then
		return root.Position, false
	end
	return socketProxy(root, move, params, fromPet)
end

local function lookFacing(root)
	return Geometry.Facing(root.CFrame.LookVector, -Vector3.zAxis)
end

local function candidateList(enemies)
	local list = table.create(#enemies)
	for _, enemy in enemies do
		table.insert(list, {
			id = enemy.id,
			generation = enemy.generation,
			cframe = enemy.hull.CFrame,
			size = enemy.hull.Size,
			enemy = enemy,
		})
	end
	return list
end

local function chooseTarget(root, enemies, range)
	local chosen = Targeting.Select(root.Position, candidateList(enemies), nil, range)
	return chosen and chosen.enemy
end

local function liveTarget(cast)
	local target = cast.target
	if target and target.hp > 0 and target.model.Parent and target.generation == cast.generations[target.id] then
		return target
	end
	return nil
end

-- An enemy passes the angle test if its centre bearing, its nearest hull point or any corner of
-- its horizontal footprint lies inside the half-angle.
local function inSector(vertex, facing, hull, threshold, surface)
	local function bearing(point)
		local flat = Geometry.Horizontal(point - vertex)
		return flat.Magnitude < 1e-4 or flat.Unit:Dot(facing) >= threshold - 1e-5
	end
	if bearing(hull.Position) or bearing(surface) then
		return true
	end
	local half = hull.Size * 0.5
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		if bearing(hull.CFrame:PointToWorldSpace(corner * half)) then
			return true
		end
	end
	return false
end

local studioEvents = {}

local function share(cast, kind, payload)
	if isStudio then
		table.insert(studioEvents, { kind = kind, at = Workspace:GetServerTimeNow(), payload = payload })
		if #studioEvents > 256 then
			table.remove(studioEvents, 1)
		end
	end
	local spectator
	for _, observer in cast.audience do
		if observer.Parent == Players then
			if observer ~= cast.owner then
				spectator = spectator or Enemies.ObserverPayload(payload, cast.info.ownerId)
			end
			fxRemote:FireClient(observer, kind, if observer == cast.owner then payload else spectator)
		end
	end
end

local function resolve(cast, now, outcome, point, normal, center, targets)
	local info = cast.info
	share(cast, "CastResolved", {
		castId = info.castId,
		ownerId = info.ownerId,
		kit = info.kit,
		slot = info.slot,
		action = info.action,
		solo = info.solo,
		actor = info.actor,
		resolvedAt = now,
		outcome = outcome,
		point = point,
		normal = normal,
		blastCenter = center,
		origin = cast.origin or info.origin,
		direction = cast.direction or Vector3.zero,
		targets = targets,
		beat = cast.beat,
		hitsAlreadyShown = cast.move.lane ~= nil,
	})
	active[info.castId] = nil
	CastAdvisor.ClearCast(info.castId)
end

local function apply(cast, now, enemy, hitPoint)
	local generation = cast.generations[enemy.id]
	if not generation or cast.applications[enemy.id] or enemy.generation ~= generation or enemy.hp <= 0 then
		return nil
	end
	cast.applications[enemy.id] = generation
	local fixtureCrit = if isStudio then Workspace:GetAttribute("BatTestCrit") else nil
	local crit = cast.criticals[enemy.id]
	if crit == nil then
		-- Critical chance comes from the owner's Critical chance rank (Shared.Progression, published by PetRoleManager).
		local chance = cast.owner and cast.owner:GetAttribute("CritChance") or CRIT_CHANCE
		crit = if type(fixtureCrit) == "boolean" then fixtureCrit else criticalRandom:NextNumber() < chance
	end
	cast.criticals[enemy.id] = crit
	local before = enemy.hp
	local damage = math.max(1, math.floor(cast.damage * (if crit then CRIT_MULTIPLIER else 1) + 0.5))
	damage = Enemies.Damage(enemy, generation, cast.owner, damage, now, cast.info)
	if damage == 0 then
		return nil
	end
	CastAdvisor.RecordHit(cast.info.castId, enemy, damage)
	-- A landed avatar hit directs the team. A miss or an autonomous attack leaves focus alone.
	-- With multiple enemies in one AoE prefer the aimed enemy, then the nearest living hit.
	local state = sessions[cast.owner]
	if state and not cast.fromPet and enemy.hp > 0 then
		local focus = state.focus
		local priority = if enemy == cast.target then -1 else (hitPoint - cast.origin).Magnitude
		if not focus or cast.serial > focus.serial or (cast.serial == focus.serial and priority < focus.priority) then
			state.focus = { enemy = enemy, generation = enemy.generation, serial = cast.serial, priority = priority }
		end
	end
	if isStudio then
		table.insert(ledger, {
			castId = cast.info.castId,
			actor = cast.info.actor,
			kit = cast.info.kit,
			beat = cast.beat,
			slot = cast.info.slot,
			target = enemy.id,
			targetGeneration = generation,
			contributor = cast.owner.UserId,
			acceptedAt = cast.info.acceptedAt,
			releasedAt = cast.releaseAt or cast.info.releaseAt,
			impactAt = now,
			before = before,
			after = enemy.hp,
		})
		if #ledger > 128 then
			table.remove(ledger, 1)
		end
	end
	return {
		enemyId = enemy.id,
		generation = generation,
		damage = damage,
		crit = crit,
		hp = enemy.hp,
		defeated = enemy.hp == 0,
		hitPoint = hitPoint,
	}
end

local function areaHits(cast, now, center, candidates, direct, directPoint, params)
	local results, sorted = {}, {}
	if direct then
		local result = apply(cast, now, direct, directPoint)
		if result then
			table.insert(results, result)
		end
	end
	local move = cast.move
	local threshold = if move.sector then math.cos(math.rad(move.sector * 0.5)) else nil
	local chest = center + Vector3.yAxis * 1.5
	for _, enemy in candidates do
		if enemy ~= direct then
			local hull = enemy.hull
			if move.sector then
				-- Vertex at the avatar root. Range to the nearest hull point, horizontally.
				local surface = Targeting.SurfacePoint(center, hull.CFrame, hull.Size)
				local distance = Geometry.Horizontal(surface - center).Magnitude
				local locked = enemy == cast.target
				local within = distance <= move.distance + 1e-5 and math.abs(hull.Position.Y - center.Y) <= 6
				if within then
					within = inSector(center, cast.direction, hull, threshold, surface)
				end
				local nearest = Targeting.NearestPoint(hull.CFrame, hull.Size, chest)
				-- Visible when either the hull centre or the nearest hull point is clear from chest height.
				if
					within
					and (Geometry.Visible(chest, hull.Position, params) or Geometry.Visible(chest, nearest, params))
				then
					table.insert(sorted, { enemy = enemy, distance = distance, hitPoint = nearest, locked = locked })
				end
			else
				local nearest = Geometry.NearestPoint(hull, center)
				local delta = nearest - center
				local radius = if move.beatRadius then move.beatRadius[cast.beat] else move.disc or move.blast
				local distance = if move.disc then Geometry.Horizontal(delta).Magnitude else delta.Magnitude
				if
					(not move.disc or math.abs(delta.Y) <= 6)
					and distance <= radius + 1e-5
					and Geometry.Visible(center, nearest, params)
				then
					table.insert(sorted, { enemy = enemy, distance = distance, hitPoint = nearest })
				end
			end
		end
	end
	table.sort(sorted, function(a, b)
		if a.locked ~= b.locked then
			return a.locked == true
		end
		if a.distance == b.distance then
			return a.enemy.id < b.enemy.id
		end
		return a.distance < b.distance
	end)
	for _, target in sorted do
		-- Owner: every eligible enemy gets the beat, independent of the aimed target.
		local result = apply(cast, now, target.enemy, target.hitPoint)
		if result then
			table.insert(results, result)
		end
	end
	return results
end

local function finishProjectile(cast, now, outcome, point, normal, direct, candidates, params)
	local center = if outcome == "wall" then point + normal * 0.05 else point
	local targets = {}
	if cast.move.blast and outcome ~= "air" then
		targets = areaHits(cast, now, center, candidates, direct, point, params)
	elseif direct then
		local result = apply(cast, now, direct, point)
		if result then
			table.insert(targets, result)
		end
	end
	resolve(cast, now, outcome, point, normal, center, targets)
end

local function clipPath(start, endpoint, params)
	local span = endpoint - start
	if span.Magnitude < 0.001 then
		return start
	end
	local hit = Workspace:Raycast(start, span, params)
	return if hit then start + span.Unit * math.max(0, hit.Distance - 0.25) else endpoint
end

local function planArea(move, origin, direction, reach, params)
	if move.roster and (move.sector or move.fixedCenter) then
		local center = if move.sector then origin else Geometry.Floor(origin, params) + Vector3.yAxis * 1.5
		return table.create(if move.beats then #move.beats else 1, center)
	end
	local points = {}
	local right = direction:Cross(Vector3.yAxis)
	local previous = origin
	for i = 1, if move.beats then #move.beats else 1 do
		local forward = if move.beatForward then reach * move.beatForward[i] / move.beatForward[#move.beatForward] else reach
		local side = if move.beatSide then move.beatSide[i] else 0
		local offset = direction * forward + right * side
		if offset.Magnitude > move.distance then
			offset = offset.Unit * move.distance
		end
		local point = clipPath(origin, origin + offset, params)
		point = Geometry.Floor(point, params) + Vector3.yAxis * 1.5
		previous = clipPath(previous, point, params)
		points[i] = previous
	end
	return points
end

local function release(cast, root, now, params)
	local info, move = cast.info, cast.move
	-- A player can move or pass another enemy during wind-up. Commit to the nearest at release.
	local target = liveTarget(cast)
	if not cast.fromPet or not target or Targeting.Distance(root.Position, target.hull.CFrame, target.hull.Size) > move.distance then
		target = chooseTarget(root, Enemies.Candidates(cast.owner, info.zone, cast.generations), move.distance)
	end
	cast.target = target
	local origin, blocked = proxy(root, move, params, cast.fromPet)
	local facing = lookFacing(root)
	local direction
	if move.sector or move.lane or move.disc then
		direction = if target then Geometry.Facing(target.hull.Position - origin, facing) else facing
	else
		-- With a target, aim at its hull centre. Without one, fly straight and level.
		local toward = if target then target.hull.Position - origin else Vector3.zero
		direction = if toward.Magnitude > 0.001 then toward.Unit else facing
	end
	local maxDistance = move.distance
	local areaOrigin = origin
	local speed = move.speed
	local reach = if target then math.min(maxDistance, Geometry.Horizontal(target.hull.Position - origin).Magnitude)
		else maxDistance
	if not target and move.disc then
		-- A blind ground cast unfolds close to the caster. Its splash should not
		-- silently buy a second full cast of reach against an isolated distant mob.
		reach = math.max(0, maxDistance - move.disc)
	end
	if speed and target then
		local surface = (Geometry.NearestPoint(target.hull, origin) - origin).Magnitude
		-- Proposal: keep the front visible on short shots. Piercing lanes keep travelling past contact.
		speed = math.min(speed, math.max(14, (surface - (move.probe or 0)) / 0.22))
		if move.returning then
			maxDistance = math.max(0.1, reach)
		end
	elseif not speed and not move.sweeps then
		cast.centers = planArea(move, origin, direction, reach, params)
		areaOrigin = if move.sector then origin else cast.centers[1]
		local flight = AreaFlight.Duration((cast.centers[1] - origin).Magnitude, move.slot == 1)
		cast.impactAt = now + math.max(flight, move.plantDelay or 0)
	end
	if move.lane then
		local elevation = if move.returning then 0 else 1.5
		local barrier = Workspace:Raycast(origin + Vector3.yAxis * elevation, direction * maxDistance, params)
		if barrier then
			maxDistance = barrier.Distance
			cast.laneWall = barrier
		end
	end
	local endpoint = origin + direction * maxDistance
	cast.origin = origin
	cast.areaOrigin = areaOrigin
	cast.direction = direction
	cast.position = origin
	cast.endpoint = endpoint
	cast.maxDistance = maxDistance
	cast.speed = speed
	cast.traveled = 0
	-- Stamp the actual release tick so a delayed heartbeat cannot skip the flight.
	cast.releaseAt = now
	local ground = if move.sector or move.lane or move.disc then Geometry.Floor(areaOrigin, params) else nil
	cast.laneResults = if move.lane then {} else nil
	local beatTimes, plantGround
	if move.roster then
		if move.sweeps then
			local sweeps, wall = RosterLane.Plan(origin, endpoint, direction, maxDistance, move, now, params)
			cast.laneSweeps = sweeps
			cast.laneWall = cast.laneWall or wall
			cast.sweepProgress = {}
			cast.laneApplications = {}
			local firstImpact = math.huge
			for _, sweep in cast.laneSweeps do
				firstImpact = math.min(firstImpact, sweep.startsAt)
			end
			cast.impactAt = firstImpact
		elseif cast.centers then
			beatTimes, plantGround = {}, {}
			for index, center in cast.centers do
				beatTimes[index] = cast.impactAt + (if move.beats then move.beats[index] else 0)
				plantGround[index] = Geometry.Floor(center, params)
			end
		end
	end
	share(cast, "CastReleased", {
		castId = info.castId,
		ownerId = info.ownerId,
		kit = info.kit,
		slot = info.slot,
		action = info.action,
		solo = info.solo,
		actor = info.actor,
		releaseAt = now,
		impactAt = cast.impactAt,
		origin = origin,
		launchOrigin = if move.roster then socketProxy(root, move, params, cast.fromPet) else nil,
		direction = direction,
		maxDistance = maxDistance,
		endpoint = endpoint,
		speed = speed or 0,
		areaOrigin = areaOrigin,
		groundOrigin = ground,
		strikeCenters = cast.centers,
		beatTimes = beatTimes,
		plantGround = plantGround,
		lane = move.lane,
		laneSweeps = cast.laneSweeps,
		sector = move.sector,
		radius = move.disc or (move.sector and move.distance),
		targetId = if target then target.id else nil,
		targetGeneration = if target then target.generation else nil,
	})
	if blocked then
		local wall
		if move.probe then
			local _, contact = Geometry.ProjectileContact(origin, direction * 0.001, move.probe, {}, params)
			wall = contact
		end
		if wall then
			finishProjectile(
				cast,
				now,
				"wall",
				wall.Position,
				wall.Normal,
				nil,
				Enemies.Candidates(cast.owner, info.zone, cast.generations),
				params
			)
		else
			resolve(cast, now, "air", origin, Vector3.zero, origin, {})
		end
	elseif cast.centers then
		cast.beat = 1
	end
end

local function stepBeats(cast, now, params)
	local move, info = cast.move, cast.info
	while now >= cast.impactAt + (if move.beats then move.beats[cast.beat] else 0) do
		table.clear(cast.applications)
		local point = cast.centers[cast.beat]
		local center = if move.sector then cast.areaOrigin else point
		local hits = areaHits(cast, now, center, Enemies.Candidates(cast.owner, info.zone, cast.generations), nil, nil, params)
		local ground = Geometry.Floor(point, params)
		if cast.beat == #cast.centers then
			resolve(cast, now, if #hits > 0 then "enemy" else "air", ground, Vector3.yAxis, ground, hits)
			return
		end
		share(cast, "CastPulse", {
			castId = info.castId,
			action = info.action,
			ownerId = info.ownerId,
			kit = info.kit,
			point = ground,
			impactAt = now,
			targets = hits,
			beat = cast.beat,
		})
		cast.beat += 1
	end
end

local function stepRosterLane(cast, now, params)
	local info = cast.info
	local done = true
	local candidates
	for index, sweep in cast.laneSweeps do
		local elapsed = now - sweep.startsAt
		local previous = cast.sweepProgress[index]
		if elapsed < (sweep.endsAt - sweep.startsAt) then
			done = false
		end
		if elapsed >= 0 and previous ~= 1 then
			local progress = if sweep.instant then 1 else math.clamp(elapsed / (sweep.endsAt - sweep.startsAt), 0, 1)
			local applications = cast.laneApplications[sweep.beat]
			if not applications then
				applications = {}
				cast.laneApplications[sweep.beat] = applications
			end
			cast.applications = applications
			cast.beat = sweep.beat
			candidates = candidates or Enemies.Candidates(cast.owner, info.zone, cast.generations)
			local newHits = {}
			for _, hit in RosterLane.Query(sweep, previous or 0, progress, candidates, applications, params) do
				local result = apply(cast, now, hit.enemy, hit.point)
				if result then
					table.insert(cast.laneResults, result)
					table.insert(newHits, result)
				end
			end
			cast.sweepProgress[index] = progress
			cast.position = sweep.start:Lerp(sweep.finish, progress)
			if #newHits > 0 then
				share(cast, "CastPulse", {
					castId = info.castId, action = info.action, ownerId = info.ownerId, kit = info.kit,
					point = cast.position, impactAt = now, targets = newHits, beat = sweep.beat, sweepIndex = index,
				})
			end
		end
	end
	if done then
		local wall = cast.laneWall
		local outcome = if #cast.laneResults > 0 then "enemy" elseif wall then "wall" else "air"
		local point = if wall and outcome == "wall" then wall.Position else cast.position
		resolve(cast, now, outcome, point, if wall then wall.Normal else Vector3.zero, point, cast.laneResults)
	end
end

-- Ordinary lanes commit their reach at release. Only the ratchet's returning head
-- sweeps damage between its previous position and the live caster on this tick.
local function stepLane(cast, now, params, root)
	local move = cast.move
	local age = now - cast.releaseAt
	local direction = cast.direction
	local base = cast.origin + Vector3.yAxis * 1.5
	local total = math.min(cast.maxDistance, age * cast.speed)
	local head = base + direction * total
	local wall, done
	if move.returning then
		local socket = proxy(root, move, params, cast.fromPet)
		-- Match the companion motion reset for a teleport within the same zone.
		if (socket - (cast.lastSocket or cast.origin)).Magnitude > 55 then
			resolve(cast, now, "canceled", cast.position, Vector3.zero, cast.position, cast.laneResults)
			return
		end
		cast.lastSocket = socket
		local back
		head, back, done = RatchetPath.Sample(cast, socket, age)
		local span = head - socket
		local obstruction = if span.Magnitude > 0.12 then Workspace:Raycast(socket, span, params) else nil
		if obstruction and obstruction.Distance < span.Magnitude - 0.1 then
			local point = obstruction.Position
			resolve(cast, now, "wall", point, obstruction.Normal, point, cast.laneResults)
			return
		end
		if not back then
			return
		end
		base = cast.lastReturn or cast.endpoint
		local delta = head - base
		if delta.Magnitude > 1e-5 then
			wall = Workspace:Raycast(base, delta, params)
			if wall then
				head = wall.Position
			end
		end
		cast.lastReturn = head
		local horizontal = Geometry.Horizontal(head - base)
		total = horizontal.Magnitude
		direction = Geometry.Facing(horizontal, -cast.direction)
	else
		if total > cast.traveled + 1e-5 then
			local start = base + direction * cast.traveled
			wall = Workspace:Raycast(start, direction * (total - cast.traveled), params)
			if wall then
				total = cast.traveled + wall.Distance
				head = wall.Position
			end
		end
		done = total >= cast.maxDistance - 1e-5
	end
	local right = direction:Cross(Vector3.yAxis).Unit
	local half = move.lane * 0.5
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	local newHits = {}
	for _, enemy in candidates do
		if not cast.applications[enemy.id] then
			local hull = enemy.hull
			local offset = Geometry.Horizontal(hull.Position - base)
			local along = math.clamp(offset:Dot(direction), 0, total)
			local probe = if total > 1e-5 then base:Lerp(head, along / total) else head
			local nearest = Targeting.NearestPoint(hull.CFrame, hull.Size, probe)
			local local_ = Geometry.Horizontal(nearest - base)
			local nearAlong = local_:Dot(direction)
			local lateral = math.abs(local_:Dot(right))
			local height = if move.returning then probe.Y else cast.origin.Y
			if
				nearAlong >= -1e-5
				and nearAlong <= total + 1e-5
				and lateral <= half + 1e-5
				and math.abs(hull.Position.Y - height) <= 6
				and (Geometry.Visible(probe, nearest, params) or Geometry.Visible(probe, hull.Position, params))
			then
				local result = apply(cast, now, enemy, nearest)
				if result then
					table.insert(cast.laneResults, result)
					table.insert(newHits, result)
				end
			end
		end
	end
	cast.traveled = total
	cast.position = head
	if #newHits > 0 then
		share(cast, "CastPulse", {
			castId = cast.info.castId,
			action = move.id,
			ownerId = cast.info.ownerId,
			point = cast.position,
			impactAt = now,
			targets = newHits,
		})
	end
	if done or wall then
		wall = wall or (not move.returning and cast.laneWall)
		local outcome = if #cast.laneResults > 0 then "enemy" elseif wall then "wall" else "air"
		local point = if wall then wall.Position else cast.position
		resolve(cast, now, outcome, point, if wall then wall.Normal else Vector3.zero, point, cast.laneResults)
	end
end

local function stepProjectile(cast, now, params, root)
	local move = cast.move
	if move.lane then
		return stepLane(cast, now, params, root)
	end
	local total = math.min(cast.maxDistance, (now - cast.releaseAt) * cast.speed)
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	-- Home on the locked target's current hull centre, turning at most Targeting.HomingTurn.
	-- Long ticks are split into 1/30 s pieces so the swept solid test and the curve stay accurate.
	local piece = cast.speed / 30
	while cast.traveled < total - 1e-5 do
		local target = liveTarget(cast)
		local length = math.min(piece, total - cast.traveled)
		local from = cast.position
		local nextPosition, direction = Targeting.HomingStep(
			from,
			cast.direction,
			if target then target.hull.Position else nil,
			length,
			length / cast.speed
		)
		local enemy, hit, blocked, overlapPoint =
			Geometry.ProjectileContact(from, nextPosition - from, move.probe, candidates, params)
		cast.direction = direction
		if hit then
			return finishProjectile(
				cast,
				now,
				if enemy then "enemy" else "wall",
				hit.Position,
				hit.Normal,
				enemy,
				candidates,
				params
			)
		elseif enemy then
			return finishProjectile(cast, now, "enemy", overlapPoint, Vector3.zero, enemy, candidates, params)
		elseif blocked then
			return resolve(cast, now, "air", from, Vector3.zero, from, {})
		end
		cast.position = nextPosition
		cast.traveled += length
	end
	if cast.traveled >= cast.maxDistance - 1e-5 then
		finishProjectile(
			cast,
			now,
			if move.endpoint then "endpoint" else "air",
			cast.position,
			Vector3.zero,
			nil,
			candidates,
			params
		)
	end
end

local function validate(player, state, request, move, root, now)
	if request.revision ~= (player:GetAttribute("BatRevision") or 0) then
		return "stale"
	end
	if not player:GetAttribute("BatProfileReady") or not player:GetAttribute("BatOwned") then
		return "noKit"
	end
	if not root then
		return "noAvatar"
	end
	if not move or not finiteAim(request.aim) or (request.aim - root.Position).Magnitude > 512 then
		return "invalid"
	end
	if request.lifeGeneration ~= state.lifeGeneration or request.zoneGeneration ~= state.zoneGeneration then
		return "changedZone"
	end
	if (player:GetAttribute("BatLevel") or 1) < move.level then
		return "locked"
	end
	if now < (state.deadlines[move.slot] or 0) then
		return "cooldown"
	end
	if now < state.lockUntil then
		return "sharedLock"
	end
	return nil
end

local function accept(player, state, request, move, root, now, petTarget)
	local equipRevision = player:GetAttribute("BatEquipRevision")
	local fromPet = petTarget ~= nil
	-- Only the follower gets the extra travel. Never modify the shared avatar move.
	if fromPet and (root.reachBonus or 0) > 0 then
		move = table.clone(move)
		move.distance += root.reachBonus
		if move.fixedCenter and move.disc then
			move.disc += root.reachBonus
		end
	end
	local pet = Starters.Get(if fromPet then root.id else player:GetAttribute("BatKit"))
	local soloPlayer = player:GetAttribute("BatRole") ~= "Primary" or player:GetAttribute("PetDown" .. pet.Id)
	local actor = if fromPet then pet.Key else "Player"
	local modifier = if move.slot == 1 then 1 else math.max(0.35, player:GetAttribute("BatCooldownMultiplier") or 1)
	local expiry = now + move.cooldown * modifier
	if fromPet then
		state.petDeadlines[move.id] = expiry
		root.readyAt = now + move.delay + Tuning.PetRecovery
		roles.SetCooldown(player, "pet:" .. move.id, expiry)
	else
		state.deadlines[move.slot] = expiry
		state.lockUntil = now + SHARED_LOCK
		Lane.PlayerCast(state, now)
		roles.SetCooldown(player, move.id, expiry, state.lockUntil)
		player:SetAttribute("BatCooldown" .. move.slot, expiry)
		player:SetAttribute("BatSharedLock", state.lockUntil)
	end

	if move.guard then
		if fromPet then
			player:SetAttribute("PetGuardUntil" .. pet.Id, now + move.guard)
		else
			root.Parent:SetAttribute("PrismGuardUntil", now + move.guard)
		end
	end
	castSerial += 1
	local level = player:GetAttribute(if fromPet then "PetLevel" .. pet.Id else "BatLevel") or 1
	local power = player:GetAttribute("BatPower") or 0
	local damage = (3 + power / 90) * Starters.Coefficient(pet.Id, level) -- proposal: build/02, pet combat
	damage *= move.damage * (player:GetAttribute("BatDamageMultiplier") or 1) * (if soloPlayer and not fromPet then SOLO_DAMAGE else 1)
	local params = Geometry.SolidParams()
	local origin = proxy(root, move, params, fromPet)
	local generations = {}
	local enemies = Enemies.Candidates(player, state.zone)
	for _, enemy in enemies do
		generations[enemy.id] = enemy.generation
	end
	local target = petTarget or chooseTarget(root, enemies, move.distance)
	if not fromPet then
		state.lastTarget = if target then { id = target.id, generation = target.generation } else nil
	end
	-- The aim point means the target's hull centre, or 100 studs along the avatar's horizontal look.
	local aim = if target then target.hull.Position else root.Position + lookFacing(root) * 100
	local audience = Enemies.CastAudience(player, state.zone)
	local info = {
		castId = castPrefix .. ":" .. castSerial,
		ownerId = player.UserId,
		zone = state.zone,
		zoneGeneration = state.zoneGeneration,
		lifeGeneration = state.lifeGeneration,
		kit = pet.Id,
		level = level,
		action = move.id,
		slot = move.slot,
		solo = true, -- Existing single-emitter playback. Each acceptance has exactly one caster.
		actor = actor,
		acceptedAt = now,
		releaseAt = now + move.delay,
		aim = aim,
		targetId = if target then target.id else nil,
		targetGeneration = if target then target.generation else nil,
		origin = origin,
		launchOrigin = if move.roster then socketProxy(root, move, params, fromPet) else nil,
		seed = cosmeticRandom:NextInteger(1, 2 ^ 30),
	}
	active[info.castId] = {
		info = info,
		owner = player,
		token = state.token,
		move = move,
		equipRevision = equipRevision,
		fromPet = fromPet,
		serial = castSerial,
		pet = if fromPet then root else nil,
		damage = damage,
		generations = generations,
		audience = audience,
		applications = {},
		criticals = {},
		target = target,
	}
	if fromPet and target then
		CastAdvisor.TrackCast(info.castId, target, CastAdvisor.LegacyMoveDamage(player, pet.Id, move), now + math.max((move.delay or 0) + 1.5, 2.5))
	end
	local ownerInfo = table.clone(info)
	ownerInfo.sequence = request and request.sequence
	ownerInfo.token = state.token
	ownerInfo.expiresAt = expiry
	ownerInfo.lockExpiresAt = state.lockUntil
	local spectator = if #audience > 1 then Enemies.ObserverPayload(info, player.UserId) else nil
	for _, observer in audience do
		fxRemote:FireClient(observer, "CastAccepted", if observer == player then ownerInfo else spectator)
	end
	if isStudio then
		table.insert(studioEvents, { kind = "CastAccepted", at = now, payload = ownerInfo })
		if #studioEvents > 256 then
			table.remove(studioEvents, 1)
		end
	end
	return { kind = "CastAccepted", payload = ownerInfo }
end

local function tryPetCast(player, state, pet, now)
	if Mechanics.TryPet(player, state, pet, now) then
		return
	end
	local target = pet.target
	if not target or target.hp <= 0 or now < (pet.readyAt or 0) or player:GetAttribute("PetDown" .. pet.id) then
		return
	end
	local distance = Targeting.Distance(pet.Position, target.hull.CFrame, target.hull.Size)
	local moves = Starters.Get(pet.id).Moves
	local level = player:GetAttribute("PetLevel" .. pet.id) or 1
	local cdMod = math.max(0.35, player:GetAttribute("BatCooldownMultiplier") or 1)
	local candidates = {}
	for slot = 1, #moves do
		local move = moves[slot]
		if level >= move.level then
			local modifier = if slot == 1 then 1 else cdMod
			table.insert(candidates, {
				item = move,
				slot = slot,
				damage = CastAdvisor.LegacyMoveDamage(player, pet.id, move),
				cooldown = (move.cooldown or 1) * modifier,
				ready = now >= (state.petDeadlines[move.id] or 0),
				inRange = distance <= move.distance + (pet.reachBonus or 0),
			})
		end
	end
	local ownM1 = CastAdvisor.PetM1Damage(player, pet.id, nil)
	local teamM1 = CastAdvisor.TeamM1Damage(player, state, target, Mechanics.PetKit)
	-- Team cast lane (TeamCastLane): a special the lane holds back is dropped for this tick and the
	-- advisor picks again, so the pet keeps its basics going while it waits.
	while #candidates > 0 do
		local chosen = CastAdvisor.Select({
			petId = pet.id,
			target = target,
			now = now,
			ownM1Damage = ownM1,
			teamM1Damage = teamM1,
			moves = candidates,
		})
		if not chosen then
			return
		end
		if Lane.Allow(player, state, pet.id, chosen.slot, now) then
			accept(player, state, nil, chosen, pet, now, target)
			local waited = Lane.Commit(player, state, pet.id, chosen.slot, now, now + (chosen.delay or 0))
			if waited > 0 then
				state.petDeadlines[chosen.id] -= waited
				roles.SetCooldown(player, "pet:" .. chosen.id, state.petDeadlines[chosen.id])
			end
			return
		end
		for i = #candidates, 1, -1 do
			if candidates[i].item == chosen then
				table.remove(candidates, i)
				break
			end
		end
	end
end

local function stepTeam(player, state, root, now, elapsed, params)
	local team, present = {}, {}
	if root and player:GetAttribute("BatProfileReady") then
		for _, id in roles.GetCombatTeam(player) do
			if not player:GetAttribute("PetDown" .. id) then
				table.insert(team, id)
				present[id] = true
			end
		end
	end
	for id in state.pets do
		if not present[id] then
			Motion.Clear(player, id)
			state.pets[id] = nil
		end
	end
	local candidates = Enemies.Candidates(player, state.zone)
	local target = Motion.SelectEnemy(player, root, candidates, state.focus, state.teamTarget)
	if state.focus and (target ~= state.focus.enemy or target.generation ~= state.focus.generation) then
		state.focus = nil
	end
	state.teamTarget = target
	local rate = target and Motion.TeamRate(player, team, target)
	for index, id in team do
		state.pets[id] = Mechanics.StepPetMotion(player, state.pets[id], id, now)
			or Motion.Step(player, state.pets[id], id, index, #team, root, target, candidates, now, elapsed, params, rate)
	end
end

local function onRequest(player, request)
	if not RequestLimiter.Allow(player, "Combat") then
		return
	end
	local state = sessions[player]
	if not state or type(request) ~= "table" or request.token ~= state.token then
		return
	end
	local sequence = request.sequence
	if not finite(sequence) or sequence < 1 or sequence % 1 ~= 0 then
		return
	end
	local now = Workspace:GetServerTimeNow()
	state.requestTokens = math.min(REQUEST_BURST, state.requestTokens + (now - state.requestAt) * REQUEST_PER_SECOND)
	state.requestAt = now
	if state.requestTokens < 1 then
		return
	end
	state.requestTokens -= 1

	local replay = state.verdicts[sequence]
	if replay then
		local payload = table.clone(replay.payload)
		payload.replay = true
		fxRemote:FireClient(player, replay.kind, payload)
		return
	end

	local slot = request.slot
	local move = if finite(slot)
		then Mechanics.ManualMove(player, slot) or Starters.Get(player:GetAttribute("BatKit")).Moves[slot]
		else nil
	local root = updateLife(player, state)
	local reason = if sequence <= state.sequence or sequence > state.sequence + REQUEST_WINDOW
		then "sequence"
		else validate(player, state, request, move, root, now)
	roles.Attempt(player, move, reason)
	if reason then
		local payload = {
			sequence = sequence,
			token = state.token,
			reason = reason,
			kit = player:GetAttribute("BatKit"),
			lastSequence = if reason == "sequence" then state.sequence else nil,
			revision = player:GetAttribute("BatRevision") or 0,
			slot = if move then slot else nil,
			expiresAt = if move then state.deadlines[slot] or 0 else nil,
			lockExpiresAt = state.lockUntil,
		}
		fxRemote:FireClient(player, "CastRejected", payload)
		if isStudio then
			table.insert(studioEvents, { kind = "CastRejected", at = now, payload = payload })
		end
		if reason == "sequence" then
			return
		end
		state.verdicts[sequence] = { kind = "CastRejected", payload = payload }
	elseif move.mechanics then
		state.verdicts[sequence] = Mechanics.Accept(player, state, request, move, root, now)
	else
		state.verdicts[sequence] = accept(player, state, request, move, root, now)
	end
	state.sequence = sequence
	for prior in state.verdicts do
		if prior <= sequence - REQUEST_WINDOW then
			state.verdicts[prior] = nil
		end
	end
end

function Combat.Init()
	roles = require(script.Parent.PetRoleManager)
	local folder = ReplicatedStorage:FindFirstChild("EchowingNet")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "EchowingNet"
		folder.Parent = ReplicatedStorage
	end
	requestRemote = remote(folder, "RequestCast")
	fxRemote = remote(folder, "CastFX")
	-- Rewards initialise before the encounter service (contract: build/phases/12).
	local rewardModule = script.Parent:FindFirstChild("EncounterRewards")
	if rewardModule then
		rewards = require(rewardModule)
		rewards.Init()
	else
		rewards = {
			CreditKill = function(player, grant)
				return roles.AwardYardPack(player, grant.rewardId, grant.guardian)
			end,
			HasClear = function()
				return false
			end,
		}
	end
	Enemies.Init(rewards)
end

function Combat.Start()
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local state = sessions[player]
		if state then
			state.readyConnection:Disconnect()
			state.kitConnection:Disconnect()
			if state.fixtureConnection then
				state.fixtureConnection:Disconnect()
			end
			sessions[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	requestRemote.OnServerEvent:Connect(onRequest)
	Mechanics.Bind({
		sessions = sessions,
		roles = roles,
		fxRemote = fxRemote,
		apply = apply,
		share = share,
		nextCastId = function()
			castSerial += 1
			return castPrefix .. ":" .. castSerial, castSerial
		end,
		record = function(kind, at, payload)
			if isStudio then
				table.insert(studioEvents, { kind = kind, at = at, payload = payload })
				if #studioEvents > 256 then
					table.remove(studioEvents, 1)
				end
			end
		end,
	})
	if isStudio then
		-- Studio-only test seam: command-bar code runs in a separate VM, so verification
		-- reaches the live managers through this function. Never created in a live server.
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "EchowingStudioBridge"
		bridge.OnInvoke = function(command, ...)
			if command == "ledger" then
				return Combat.GetCastLedger()
			elseif command == "clearLedger" then
				table.clear(ledger)
				table.clear(studioEvents)
				return true
			elseif command == "events" then
				return table.clone(studioEvents)
			elseif command == "setHealth" then
				return Enemies.StudioSetHealth(...)
			elseif command == "enemy" then
				return Enemies.Studio(...)
			elseif command == "rewards" then
				return rewards.Studio and rewards.Studio(...)
			elseif command == "seed" then
				return roles.SeedStudio(...)
			elseif command == "target" then
				local player = ...
				local state = sessions[player]
				return state and state.lastTarget
			elseif command == "castAdvisor" then
				return CastAdvisor.Debug(...)
			end
			return nil
		end
		bridge.Parent = game:GetService("ServerStorage")
	end
	local enemyStepAt = 0
	local enemyDt = 0
	RunService.Heartbeat:Connect(function(dt)
		local now = Workspace:GetServerTimeNow()
		local roots = {}
		for player, state in sessions do
			roots[player] = updateLife(player, state)
		end
		local params = Geometry.SolidParams()
		enemyDt += dt
		if now >= enemyStepAt then
			local elapsed = math.min(enemyDt, 0.15)
			for player, state in sessions do
				local root = roots[player]
				if now >= (state.healAt or 0) then
					roles.HealAtPlot(player, root, math.min(now - (state.lastHealAt or now), 0.5))
					state.lastHealAt, state.healAt = now, now + 0.2
				end
				stepTeam(player, state, root, now, elapsed, params)
			end
			Enemies.Step(now, elapsed, params)
			for player, state in sessions do
				if Enemies.Character(player) then
					for _, pet in state.pets do
						tryPetCast(player, state, pet, now)
					end
				end
			end
			enemyStepAt = now + 0.05
			enemyDt = 0
		end
		for id, cast in active do
			local state, root = sessions[cast.owner], roots[cast.owner]
			local info = cast.info
			-- Roster fronts detach at release. A pet whose role changed no longer
			-- supplies an attached wind-up, but its released sweep can finish.
			local petRequired = cast.fromPet and (not cast.move.roster or not cast.origin)
			if
				not state
				or not root
				or state.token ~= cast.token
				or not Enemies.Character(cast.owner)
				or state.lifeGeneration ~= info.lifeGeneration
				or state.zoneGeneration ~= info.zoneGeneration
				or (petRequired and (state.pets[info.kit] ~= cast.pet or cast.owner:GetAttribute("PetDown" .. info.kit)
					or (cast.owner:GetAttribute("PetTeamSlot" .. info.kit) or 0) == 0
					or (not cast.move.roster and not cast.origin and cast.pet.target ~= cast.target)))
				or (not cast.fromPet and not cast.move.roster and info.kit ~= "S02"
					and cast.owner:GetAttribute("BatEquipRevision") ~= cast.equipRevision)
			then
				resolve(cast, now, "canceled", cast.origin or info.origin, Vector3.zero, cast.origin or info.origin, {})
			elseif now >= info.releaseAt then
				if not cast.origin then
					release(cast, if cast.fromPet then cast.pet else root, now, params)
				end
				if active[id] and cast.laneSweeps then
					stepRosterLane(cast, now, params)
				elseif active[id] and cast.beat then
					stepBeats(cast, now, params)
				elseif active[id] and cast.move.speed then
					stepProjectile(cast, now, params, if cast.fromPet then cast.pet else root)
				end
			end
		end
		Mechanics.Step(now, roots)
	end)
end

function Combat.GetCastLedger()
	return table.clone(ledger)
end

return Combat
