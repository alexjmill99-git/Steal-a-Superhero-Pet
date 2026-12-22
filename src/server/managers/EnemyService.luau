-- World 1 encounter service: ten zones of dressed R15 actors, guardians, casts, HP and rewards.
-- Replaces the Yard-only YardEncounters while preserving its contracts with PetCombatManager
-- (Candidates / Damage / ZoneAt / Character) and BatTargeting (BatEnemy tag, EnemyQueryHull).
-- Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Journey = require(script.Parent.JourneyMetrics)
local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Floors = require(ReplicatedStorage.Shared.FloorProgression)
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local Shapes = require(ReplicatedStorage.Shared.Enemies.Shapes)
local Geometry = require(script.Parent.BatCombatGeometry)
local PetRoles = require(script.Parent.PetRoleManager)

local Service = {}
local isStudio = RunService:IsStudio()
local instanceId = HttpService:GenerateGUID(false)
local rewards
-- One field simulation per occupied region. Only guardians belong to a player.
local sessions = {}
local zoneList = {}
local towerRooms = nil -- when present, legacy courts are never admission or combat surfaces
local ENRAGE_SECONDS = 30 -- owner: playable combat on boss floors 4–20 only
local ENRAGE_DAMAGE = 2 -- Owner approved for Floors 4 and 6, after base guardian and pet health scaling, before guard
local ENRAGE_SIZE = 1.25 -- Owner approved for Floors 4 and 6, lane width, disc radius and outer ring radius per new cast
local COURT_SCALE = 1.65 -- Keep the size of each staged sleeper through combat
local fields = { zones = {}, byId = {}, sequences = {}, deadlines = {} }
local actorRoot, looks, fxRemote, templateFolder
local carriers = {}
local lifeSerial = 0
local PRELOAD_MARGIN = 90 -- proposal: prepare the next field before entering it
local RETAIN_MARGIN = 120 -- proposal: hysteresis around the preload boundary
local rigs
local castLog = {}
local phantoms = {} -- Studio-only fixture avatars: key -> {model, handle}
local phantomSerial = 0

local ENEMY_GROUP, AVATAR_GROUP = "EnemyRig", "PlayerAvatar"
local KO_TIME = 1.25 -- grounded K.O. before the costume hides
local RETURN_TIMEOUT = 8
local DASH_LEAD, DASH_TIME = 0.08, 0.32
local GUARDIAN_EDGE = 10
local RESPAWN_CLEARANCE = 10
-- Pursuit (reference: mobs run straight in at about the player's speed, swarm to melee range and
-- attack every 2-3 s; A 02:12-02:33, 05:16-05:25). Owner direction 2026-11-28: quick, smooth, aggressive.
local LEAD_TIME, LEAD_MAX = 0.25, 8 -- aim ahead of a moving target
local SETTLE_FIELD, SETTLE_GUARDIAN = 0.3, 0.25 -- planted time after the last beat before moving again
local STRAFE_SCALE, STRAFE_FLIP = 0.45, 1.3 -- side-step speed fraction and direction period while waiting
local TURN_RATE = 14 -- rad/s while turning in place
local FIELD_CAST_CAP = 0.5 -- field mobs close to this fraction of a long reach (min 7 studs) before casting
local GUARDIAN_HOLD = 9
-- Owner, 22 Dec 2026: idle mobs pace their own patch of a tower mob floor.
local PACE_SPEED = 6.5 -- studs/s, an unhurried walk under every field's chase speed
local PACE_DEPTH, PACE_HALF = 16, 9.5 -- the marked pad: outward from the pack anchor, and either side of it
local PACE_LEG = 6 -- shortest stroll worth taking
local PACE_ROOM = 4.5 -- shoulder room between packmates

-- ── Zone geometry ──────────────────────────────────────────────────────────────────────────────

local function contains(floor, pos, margin)
	if not floor then
		return false
	end
	local p = floor.CFrame:PointToObjectSpace(pos)
	local half = floor.Size * 0.5 - Vector3.one * (margin or 0)
	return math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and p.Y > -8 and p.Y < 44
end

function Service.ZoneAt(position)
	for _, zone in zoneList do
		if contains(zone.fieldFloor, position) or contains(zone.courtFloor, position) then
			return zone.key
		end
	end
	return nil
end

function Service.IsInZone(position)
	return Service.ZoneAt(position) ~= nil
end

function Service.Character(player)
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

-- Both manual and pet casts share the same presentation audience. Only the
-- caster receives private cooldown data and owns the server-side cast.
function Service.CastAudience(player, zone)
	local audience = { player }
	for _, other in Players:GetPlayers() do
		if other ~= player and zone and other:GetAttribute("BatCombatZone") == zone
			and (not towerRooms or player:GetAttribute("TowerFloor") == other:GetAttribute("TowerFloor")) then
			table.insert(audience, other)
		end
	end
	return audience
end

-- Every private guardian has the same slot name. Preserve the cast's world
-- coordinates, but never route an observer's hit reactions to their own boss.
function Service.ObserverPayload(payload, ownerId)
	local function label(id)
		return if type(id) == "string" and id:sub(-9) == ".Guardian" then id .. "@" .. ownerId else id
	end
	local copy = payload
	if label(payload.targetId) ~= payload.targetId or label(payload.enemyId) ~= payload.enemyId then
		copy = table.clone(payload)
		copy.targetId, copy.enemyId = label(payload.targetId), label(payload.enemyId)
	end
	for i, hit in payload.targets or {} do
		if type(hit) == "table" and (label(hit.enemyId) ~= hit.enemyId or label(hit.id) ~= hit.id) then
			if copy == payload then
				copy = table.clone(payload)
			end
			if copy.targets == payload.targets then
				copy.targets = table.clone(payload.targets)
			end
			local row = table.clone(hit)
			row.enemyId, row.id = label(hit.enemyId), label(hit.id)
			copy.targets[i] = row
		end
	end
	return copy
end

local function eligibleFloor(enemy)
	return if enemy.guardian then enemy.zone.courtFloor else enemy.zone.fieldFloor
end

local function eligible(enemy, pos)
	return contains(eligibleFloor(enemy), pos)
end

local function horizontal(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Ability statuses (pet ability overhaul, package 2). Only migrated casts set them, through the API in
-- "Ability mechanics" below; with none set every factor is 1 and the encounter runs exactly as before.
local SLOW_MOVE = 0.6 -- owner: Slow makes movement 40% slower
local SLOW_WINDUP = 1.4 -- proposal: "40% slower wind-ups" read as 40% longer (pet-ability-overhaul.md Mechanics)

local function slowFactor(enemy, now)
	local untilAt = enemy.slowUntil
	return if untilAt and (now or Workspace:GetServerTimeNow()) < untilAt then SLOW_MOVE else 1
end

local function windupFactor(enemy, now)
	local untilAt = enemy.slowUntil
	return if untilAt and now < untilAt then SLOW_WINDUP else 1
end

local function clearStatus(enemy)
	enemy.displace = nil
	enemy.stunUntil = nil
	enemy.slowUntil = nil
	enemy.staggerAt = nil
	local model = enemy.model
	if model:GetAttribute("EnemyStatus") ~= nil or model:GetAttribute("EnemySlowUntil") ~= nil then
		model:SetAttribute("EnemyStatus", nil)
		model:SetAttribute("EnemyStatusUntil", nil)
		model:SetAttribute("EnemySlowUntil", nil)
	end
end

-- ── Presentation helpers ───────────────────────────────────────────────────────────────────────

local function setState(enemy, state, now)
	if enemy.state ~= state then
		enemy.state = state
		enemy.model:SetAttribute("EnemyState", state)
		enemy.model:SetAttribute("EnemyStateAt", now or Workspace:GetServerTimeNow())
	end
end

local function setHealth(enemy, hp)
	enemy.hp = hp
	enemy.model:SetAttribute("EnemyHP", hp)
	enemy.model:SetAttribute("EnemyDefeated", hp <= 0)
end

local function setVisible(enemy, visible)
	enemy.model:SetAttribute("EnemyVisible", visible)
	enemy.hull.CanQuery = visible and enemy.hp > 0
end

local function broadcast(enemy, kind, payload)
	if not enemy.guardian then
		for viewer in enemy.zone.viewers do
			if typeof(viewer) == "Instance" and viewer.Parent == Players then
				fxRemote:FireClient(viewer, kind, payload)
			end
		end
		return
	end
	local player = enemy.owner
	if typeof(player) == "Instance" and player.Parent == Players then
		fxRemote:FireClient(player, kind, payload)
	end
end

local function clearCastAttributes(enemy)
	local model = enemy.model
	model:SetAttribute("EnemyCastMove", nil)
	model:SetAttribute("EnemyCastLockAt", nil)
	model:SetAttribute("EnemyCastImpactAt", nil)
	model:SetAttribute("EnemyCastEndAt", nil)
	model:SetAttribute("EnemyCastAim", nil)
end

local function cancelCast(enemy, reason)
	local cast = enemy.cast
	if not cast then
		return
	end
	enemy.cast = nil
	clearCastAttributes(enemy)
	if not cast.resolved then
		broadcast(enemy, "Canceled", { enemyId = enemy.id, generation = cast.generation, seq = cast.seq, reason = reason })
	end
end

-- ── Movement (one owner: the Humanoid, driven from the server tick) ─────────────────────────────

local function setAnchored(enemy, anchored)
	if enemy.root.Anchored ~= anchored then
		enemy.root.Anchored = anchored
		if not anchored and enemy.model:IsDescendantOf(Workspace) then
			pcall(enemy.root.SetNetworkOwner, enemy.root, nil)
		end
	end
end

local function stop(enemy)
	enemy.humanoid:Move(Vector3.zero)
end

local function faceToward(enemy, direction)
	local flat = horizontal(direction)
	if flat.Magnitude < 1e-3 then
		return
	end
	local root = enemy.root
	root.CFrame = CFrame.lookAlong(root.Position, flat.Unit)
end

-- Rate-limited turn for in-place facing so idle-in-range actors never snap.
local function turnToward(enemy, direction, dt)
	local flat = horizontal(direction)
	if flat.Magnitude < 1e-3 then
		return
	end
	local root = enemy.root
	local look = horizontal(root.CFrame.LookVector)
	enemy.humanoid.AutoRotate = false
	if look.Magnitude < 1e-3 then
		faceToward(enemy, flat)
		return
	end
	look, flat = look.Unit, flat.Unit
	local angle = math.atan2(look:Cross(flat).Y, look:Dot(flat))
	local stepAngle = math.clamp(angle, -TURN_RATE * dt, TURN_RATE * dt)
	root.CFrame = CFrame.lookAlong(root.Position, CFrame.Angles(0, stepAngle, 0):VectorToWorldSpace(look))
end

local function clampToCourt(enemy, point)
	if not enemy.guardian then
		return point
	end
	local floor = enemy.zone.courtFloor
	local relative = floor.CFrame:PointToObjectSpace(point)
	local edge = floor.Size * 0.5 - Vector3.one * GUARDIAN_EDGE
	return floor.CFrame:PointToWorldSpace(
		Vector3.new(math.clamp(relative.X, -edge.X, edge.X), relative.Y, math.clamp(relative.Z, -edge.Z, edge.Z))
	)
end

local function walk(enemy, toward, scale)
	toward = clampToCourt(enemy, toward)
	local offset = horizontal(toward - enemy.root.Position)
	if offset.Magnitude < 0.6 then
		stop(enemy)
		return false
	end
	enemy.humanoid.AutoRotate = true
	enemy.humanoid.WalkSpeed = enemy.speed * (scale or 1) * slowFactor(enemy)
	enemy.humanoid:Move(offset.Unit)
	return true
end

local function homeRootCFrame(enemy, floorCFrame)
	return floorCFrame * CFrame.new(0, enemy.rootHeight, 0)
end

local strolls = Random.new()

-- Distance from a point to a stroll, on the floor plane.
local function besideLeg(from, to, point)
	local leg = horizontal(to - from)
	local along = math.clamp(horizontal(point - from):Dot(leg) / math.max(leg:Dot(leg), 1e-3), 0, 1)
	return horizontal(from + leg * along - point).Magnitude
end

-- True when a stroll would meet a packmate where it stands or along the leg it is already walking.
local function meets(from, goal, other)
	local at = other.root.Position
	local near = horizontal(at - from)
	if near.Magnitude < PACE_ROOM then
		if near:Dot(goal - from) > 0 then
			return true -- already shoulder to shoulder, so only step away
		end
	elseif besideLeg(from, goal, at) < PACE_ROOM then
		return true
	end
	local bound = other.pace and other.pace.goal
	for step = 1, if bound then 4 else 0 do
		if besideLeg(from, goal, at:Lerp(bound, step / 4)) < PACE_ROOM then
			return true
		end
	end
	return false
end

local function strollGoal(enemy)
	local patch, here = enemy.patch, enemy.root.Position
	for _ = 1, 8 do
		-- Never nearer the central route than the authored anchor, so a passer-by meets the same pull range.
		local goal = patch.frame:PointToWorldSpace(Vector3.new(
			patch.side * strolls:NextNumber(0, PACE_DEPTH), 0, strolls:NextNumber(-PACE_HALF, PACE_HALF)
		))
		local open = horizontal(goal - here).Magnitude >= PACE_LEG
		for _, other in if open then enemy.zone.enemies else {} do
			if other ~= enemy and other.pocket == enemy.pocket and not other.respawnAt and meets(here, goal, other) then
				open = false
				break
			end
		end
		if open then
			return goal
		end
	end
	return nil
end

-- Walk a leg, stop, glance at a packmate or the route, then set off again. The state stays Idle:
-- noticing, group pulls, leashes and respawns behave exactly as they do for a standing mob.
local function pace(enemy, now, dt)
	local beat = enemy.pace
	if not beat then
		beat = { restUntil = now + strolls:NextNumber(0.2, 3) } -- a group never sets off in step
		enemy.pace = beat
	end
	if beat.goal then
		if now < beat.giveUpAt and walk(enemy, beat.goal, PACE_SPEED / enemy.speed) then
			return
		end
		beat.goal = nil
		beat.restUntil = now + strolls:NextNumber(1, 3.4)
		beat.look = nil
		local choice = strolls:NextNumber()
		if choice < 0.45 then
			local nearest = math.huge
			for _, other in enemy.zone.enemies do
				local offset = horizontal(other.root.Position - enemy.root.Position)
				if other ~= enemy and other.pocket == enemy.pocket and not other.respawnAt and offset.Magnitude < nearest then
					nearest, beat.look = offset.Magnitude, offset
				end
			end
		elseif choice < 0.8 then
			beat.look = enemy.patch.frame:VectorToWorldSpace(Vector3.new(-enemy.patch.side, 0, strolls:NextNumber(-0.7, 0.7)))
		end
	end
	stop(enemy)
	if now < beat.restUntil then
		if beat.look then
			turnToward(enemy, beat.look, (dt or 1 / 60) * 0.3)
		end
		return
	end
	beat.goal = strollGoal(enemy)
	if beat.goal then
		beat.giveUpAt = now + horizontal(beat.goal - enemy.root.Position).Magnitude / PACE_SPEED * 1.6 + 0.5
	else
		beat.restUntil = now + 0.7
	end
end

-- ── Life cycle ─────────────────────────────────────────────────────────────────────────────────

local function reset(enemy, newLife, now)
	Journey.EndEncounter(enemy, nil)
	cancelCast(enemy, "reset")
	clearStatus(enemy)
	now = now or Workspace:GetServerTimeNow()
	enemy.target = nil
	enemy.model:SetAttribute("EnemyTargetUserId", nil)
	enemy.readyAt = 0
	enemy.castCount = 0
	enemy.contributors = {}
	enemy.returnStartedAt = nil
	enemy.pace = nil
	enemy.koAt = nil
	enemy.respawnAt = nil
	enemy.model:SetAttribute("EnemyRespawnAt", nil)
	enemy.humanoid.AutoRotate = true
	enemy.humanoid.WalkSpeed = enemy.speed
	stop(enemy)
	enemy.root.AssemblyLinearVelocity = Vector3.zero
	enemy.model:PivotTo(homeRootCFrame(enemy, enemy.home))
	setHealth(enemy, enemy.maxHp)
	if newLife then
		lifeSerial += 1
		enemy.generation = lifeSerial
		enemy.model:SetAttribute("EnemyGeneration", enemy.generation)
	end
	setVisible(enemy, true)
	setState(enemy, "Idle", now)
	if enemy.guardian and typeof(enemy.owner) == "Instance" then
		enemy.owner:SetAttribute("GuardianDownUntil_" .. enemy.zoneKey, nil)
	end
	setAnchored(enemy, not enemy.zone.awake)
end

local function measureRig(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local ground = root and root:FindFirstChild("GroundFX")
	if ground and ground:IsA("Attachment") then
		return -ground.Position.Y
	end
	-- Fallback: block rig hips sit 3 studs over the soles at scale 1.
	local _, size = model:GetBoundingBox()
	return size.Y * 0.6
end

local function template(key)
	local cached = templateFolder:FindFirstChild(key)
	if cached then
		if cached:FindFirstChild("UpperTorso") and cached:FindFirstChild("RightHand") then
			return cached
		end
		cached:Destroy() -- rebuild any legacy six-part cache on this server
	end
	local model = rigs.Build(key)
	model.Name = key
	model.Parent = templateFolder
	return model
end

local function prepareCollision(model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CollisionGroup = ENEMY_GROUP
			if item.Name == "EnemyQueryHull" then
				item.CanQuery = true
				item.CanCollide = false
				item.CanTouch = false
			elseif item:GetAttribute("EnemyCostume") then
				item.CanQuery = false
				item.CanTouch = false
				item.CanCollide = false
				item.Massless = true
			else
				item.CanQuery = false
				item.CanTouch = false
			end
		end
	end
end

-- Replicate a dressed template once per species. Server physics needs only the
-- invisible R15 body and its query hull. Clients dress shared mobs and their own guardian.
local function prepareTemplate(key)
	if carriers[key] then
		return
	end
	local source = template(key)
	local look = source:Clone()
	look.Name = key
	look.Parent = looks
	local body = source:Clone()
	for _, item in body:GetDescendants() do
		if item:IsA("Accessory") or item:IsA("Decal") or item:IsA("Clothing") or item:IsA("CharacterMesh")
			or item:IsA("ParticleEmitter") or item:IsA("Light") or item:IsA("Trail") or item:IsA("Beam")
			or (item:IsA("BasePart") and item:GetAttribute("EnemyCostume")) then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Transparency = 1
			item.CastShadow = false
		end
	end
	prepareCollision(body)
	carriers[key] = body
end

local function spawnActor(zone, slot, now)
	local t = Roster.Templates[slot.templateKey]
	assert(t, "unknown enemy template " .. tostring(slot.templateKey))
	local model = carriers[slot.templateKey]:Clone()
	model.Name = t.displayName
	if zone.towerFloor then
		model:SetAttribute("EnemyTowerFloor", zone.towerFloor)
		if t.key == "YardCustodian" or t.key == "RelayMarshal" or t.key == "SunwellRegent" or t.key == "RimeAstronomer" or t.key == "FurnaceWarden" or t.key == "PurgeOverseer" or t.key == "GildedConductor" or t.key == "ButtressColossus" or t.key == "MeridianSeer" or t.key == "SpireSealkeeper" then
			model:ScaleTo(model:GetScale() * COURT_SCALE)
			model:SetAttribute("EnemyScale", COURT_SCALE)
			for _, key in { "EnemyHeight", "EnemyBodyWidth", "EnemyShoulderWidth", "EnemyRigScale" } do
				local value = model:GetAttribute(key)
				if value then
					model:SetAttribute(key, value * COURT_SCALE)
				end
			end
		end
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hull = model:FindFirstChild("EnemyQueryHull", true)
	assert(root and humanoid and hull, slot.templateKey .. " rig is missing HRP/Humanoid/EnemyQueryHull")
	model.PrimaryPart = root
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	hull.Transparency = 1
	local pocket = slot.pocket and zone.def.field.pockets[slot.tier or slot.pocket]
	local enemy = {
		id = slot.id,
		zone = zone,
		zoneKey = zone.key,
		def = t,
		model = model,
		root = root,
		humanoid = humanoid,
		hull = hull,
		owner = zone.owner,
		pocket = slot.pocket,
		tier = slot.tier or slot.pocket,
		slotIndex = slot.index,
		guardian = t.guardian,
		home = slot.cframe,
		anchors = slot.anchors,
		patch = slot.patch,
		rootHeight = measureRig(model),
		level = if t.guardian then zone.def.guardian.level else pocket.level,
		maxHp = if t.guardian then zone.def.guardian.hp else pocket.hp,
		speed = if t.guardian then zone.def.guardian.speed else zone.def.field.speed,
		aggro = if t.guardian then math.max(42, zone.def.guardian.markRange + 8) else zone.def.field.aggro,
		leash = zone.def.field.leash,
		respawnDelay = if t.guardian then zone.def.guardian.respawn else zone.def.field.respawn,
		markRange = if t.guardian then zone.def.guardian.markRange else math.min(zone.def.field.markRange, zone.def.field.aggro),
		generation = 0,
		seq = zone.session.sequences[slot.id] or 0,
		castCount = 0,
		-- Fan pocket-mates around the target instead of stacking on one approach line.
		spread = math.rad(((((slot.index or 1) * 137) % 100) - 50) * 1.1),
		strafeSign = if (slot.index or 1) % 2 == 0 then 1 else -1,
		contributors = {},
		state = nil,
	}
	model:SetAttribute("EncounterOwner", if zone.owner then zone.owner.UserId else 0)
	model:SetAttribute("EnemyId", enemy.id)
	model:SetAttribute("EnemyZone", zone.key)
	model:SetAttribute("EnemyTemplate", t.key)
	model:SetAttribute("EnemyGuardian", t.guardian)
	model:SetAttribute("EnemyDisplayName", t.displayName)
	model:SetAttribute("EnemyLevel", enemy.level)
	model:SetAttribute("EnemyMaxHP", enemy.maxHp)
	model:SetAttribute("EnemyPlateWidth", t.plate.width)
	model:SetAttribute("EnemyPlateHeight", t.plate.height)
	model:SetAttribute("EnemyPlateCutoff", t.plate.cutoff)
	model:SetAttribute("EnemyPocket", slot.pocket)
	model:SetAttribute("EnemySource", t.source)
	if t.guardian then
		model:SetAttribute("EnemyCourtMark", slot.cframe.Position)
	end
	model:PivotTo(homeRootCFrame(enemy, enemy.home))
	reset(enemy, true, now)
	local untilAt = zone.session.deadlines[enemy.id]
	if untilAt and untilAt > now then
		enemy.respawnAt = untilAt
		model:SetAttribute("EnemyRespawnAt", untilAt)
		setHealth(enemy, 0)
		setVisible(enemy, false)
		setState(enemy, "Dead", now)
		if enemy.guardian and typeof(enemy.owner) == "Instance" then
			enemy.owner:SetAttribute("GuardianDownUntil_" .. enemy.zoneKey, untilAt)
		end
	end
	zone.session.deadlines[enemy.id] = nil
	CollectionService:AddTag(model, "PersonalEnemyBody")
	model.Parent = zone.actorFolder
	zone.session.byId[enemy.id] = enemy
	table.insert(zone.enemies, enemy)
	return enemy
end

-- ── World slots ────────────────────────────────────────────────────────────────────────────────

local function floorCFrame(position, look)
	local params = Geometry.SolidParams()
	local floorPoint = Geometry.Floor(position + Vector3.yAxis * 4, params)
	local flat = horizontal(look)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	return CFrame.lookAlong(floorPoint, flat)
end

local function pocketSlots(zone, pocketIndex, pocketModel)
	local def = zone.def.field.pockets[pocketIndex]
	local slots = {}
	local markers = pocketModel:FindFirstChild("SpawnMarkers")
	if markers then
		local list = {}
		for _, marker in markers:GetChildren() do
			if marker:IsA("BasePart") then
				table.insert(list, marker)
			end
		end
		table.sort(list, function(a, b)
			return (a:GetAttribute("SlotIndex") or 0) < (b:GetAttribute("SlotIndex") or 0)
		end)
		for i, marker in list do
			table.insert(slots, {
				cframe = floorCFrame(marker.Position, marker.CFrame.LookVector),
				templateKey = marker:GetAttribute("EnemyTemplate") or Roster.SlotTemplate(zone.def, pocketIndex, i),
			})
		end
	end
	local population = pocketModel:FindFirstChild("EncounterPopulation")
	if #slots == 0 and population then
		-- Legacy art figures: keep their floor point and facing, then remove the static figure.
		for i, figure in population:GetChildren() do
			if figure:IsA("Model") then
				local pivot = figure:GetPivot()
				table.insert(slots, {
					cframe = floorCFrame(pivot.Position, pivot.LookVector),
					templateKey = Roster.SlotTemplate(zone.def, pocketIndex, i),
				})
			end
		end
	end
	if population then
		population:Destroy()
	end
	-- Fill to the roster count around the pocket centre (later zones before their markers exist).
	local center = if #slots > 0 then slots[1].cframe.Position else pocketModel:GetPivot().Position
	local offsets = { Vector3.new(-4.4, 0, -3.5), Vector3.new(4.6, 0, -1.3), Vector3.new(-0.7, 0, 4.8), Vector3.new(5.8, 0, 5.7), Vector3.new(-6.3, 0, 3.2) }
	while #slots < def.count do
		local i = #slots + 1
		table.insert(slots, {
			cframe = floorCFrame(center + offsets[(i - 1) % #offsets + 1], Vector3.new(0, 0, -1)),
			templateKey = Roster.SlotTemplate(zone.def, pocketIndex, i),
		})
	end
	while #slots > def.count do
		table.remove(slots)
	end
	local anchors = {}
	for i, slot in slots do
		slot.index = i
		slot.pocket = pocketIndex
		slot.id = Roster.SlotId(zone.key, pocketIndex, i)
		slot.anchors = anchors
		table.insert(anchors, slot.cframe)
	end
	return slots
end

-- Owner: four shared groups per field. Mirror only the entrance group
-- across the travel lane. Keep each group's own pull, windup and spawn anchors
-- while inheriting the source group's health, damage and reward tier.
local function extraPocket(zone, slots, index)
	local floor = zone.fieldFloor
	local anchors = {}
	local params = Geometry.SolidParams()
	local offsets = { Vector3.zero, Vector3.xAxis * 9, -Vector3.xAxis * 9,
		Vector3.zAxis * 10, -Vector3.zAxis * 10, Vector3.zAxis * 20, -Vector3.zAxis * 20 }
	local best, clearance = nil, -1
	for _, offset in offsets do
		local points, score = {}, math.huge
		for i, slot in slots do
			local p = floor.CFrame:PointToObjectSpace(slot.cframe.Position)
			local point = floor.CFrame:PointToWorldSpace(Vector3.new(-p.X, floor.Size.Y / 2, p.Z) + offset)
			local hit = Workspace:Raycast(point + Vector3.yAxis * 9, -Vector3.yAxis * 12, params)
			if not hit or math.abs(hit.Position.Y - point.Y) > 1 or not contains(floor, point, 10) then
				score = -1
				break
			end
			points[i] = CFrame.lookAlong(hit.Position, slot.cframe.LookVector)
			for _, other in zone.slots do
				score = math.min(score, (other.cframe.Position - point).Magnitude)
			end
		end
		if score > clearance then
			best, clearance = points, score
		end
	end
	assert(best, "No clear extra pack in " .. zone.key)
	for i, source in slots do
		local slot = table.clone(source)
		slot.id, slot.pocket, slot.tier = Roster.SlotId(zone.key, index, i), index, source.pocket
		slot.cframe, slot.anchors = best[i], anchors
		table.insert(anchors, slot.cframe)
		table.insert(zone.slots, slot)
	end
end

local function setupZone(def, regions)
	local region = regions and regions:FindFirstChild(def.key)
	local field = region and region:FindFirstChild("Field")
	local court = region and region:FindFirstChild("Court")
	local fieldFloor = field and field:FindFirstChild("Floor")
	local courtFloor = court and court:FindFirstChild("Floor")
	if not (fieldFloor and courtFloor) then
		return nil
	end
	local zone = {
		key = def.key,
		def = def,
		region = region,
		fieldFloor = fieldFloor,
		courtFloor = courtFloor,
		slots = {},
	}
	court:SetAttribute("BatLiveEncounter", true)
	local pockets = field:FindFirstChild("Pockets")
	local pocketModels = {}
	for _, pocket in (if pockets then pockets:GetChildren() else {}) do
		local index = tonumber(pocket.Name:match("(%d+)$"))
		if index and def.field.pockets[index] then
			pocketModels[index] = pocket
		end
	end
	for index in def.field.pockets do
		local pocket = pocketModels[index]
		if pocket then
			local slots = pocketSlots(zone, index, pocket)
			for _, slot in slots do
				table.insert(zone.slots, slot)
			end
			if index == 1 then
				extraPocket(zone, slots, #def.field.pockets + 1)
			end
		end
	end

	local preview = court:FindFirstChild("EncounterPreview")
	local mark = court:FindFirstChild("GuardianMark")
	local markPosition = if mark then mark:GetPivot().Position else courtFloor.Position
	if preview then
		preview:Destroy()
	end
	table.insert(zone.slots, {
		id = Roster.SlotId(def.key),
		index = 1,
		templateKey = def.guardian.template,
		-- Face −Z, toward the court entrance.
		cframe = floorCFrame(markPosition, Vector3.new(0, 0, -1)),
		anchors = {},
	})
	-- Building a template may yield. Publish geometry only after all slots are ready.
	for _, slot in zone.slots do
		prepareTemplate(slot.templateKey)
	end
	table.insert(zoneList, zone)
	return zone
end

-- P02's five physical formations. Pocket 1 is mirrored, pocket 3 splits
-- in two. Keep the original tier, population, payment and independent pulls.
local function setupTower(def, interiors)
	local plan = Floors.Zones[def.index]
	if not plan.ready then
		return
	end
	local hall = interiors:FindFirstChild(plan.mobRoom)
	local court = interiors:FindFirstChild(plan.courtRoom)
	local fieldFloor = hall and hall:FindFirstChild("Floor")
	local courtFloor = court and court:FindFirstChild("Floor")
	local sleeper = courtFloor and courtFloor:FindFirstChild("Sleeper")
	if not fieldFloor or not sleeper then
		return
	end
	local zone = {
		key = def.key, def = def, fieldFloor = fieldFloor, courtFloor = courtFloor,
		slots = {}, towerFloor = plan.mobFloor,
		guardianSlot = {
			id = Roster.SlotId(def.key), index = 1, templateKey = plan.guardian,
			cframe = sleeper.WorldCFrame, anchors = {},
		},
	}
	prepareTemplate(plan.guardian)
	for i, tier in { 1, 1, 2, 3, 3 } do
		local mark = fieldFloor:FindFirstChild("Pack" .. i)
		assert(mark, "Missing tower pack anchor " .. i)
		local pocket = def.field.pockets[tier]
		local offset = if i == 5 then math.ceil(pocket.count / 2) else 0
		local count = if i == 4 then math.ceil(pocket.count / 2) else pocket.count - offset
		local sign = math.sign(fieldFloor.CFrame:PointToObjectSpace(mark.WorldPosition).X)
		local anchors = {}
		local patch = { frame = fieldFloor.CFrame.Rotation + mark.WorldPosition, side = sign }
		for j = 1, count do
			local key = Roster.SlotTemplate(def, tier, j + offset)
			prepareTemplate(key)
			-- Derived from P02 Yard.populate, relative to the authored socket.
			local dx = ({ 0, 7, 8, 14, 15 })[j] * sign
			local dz = if count == 2 and j == 2 then 4 else ({ 0, -4, 5, 1, -7 })[j]
			local cf = mark.WorldCFrame + fieldFloor.CFrame:VectorToWorldSpace(Vector3.new(dx, 0, dz))
			table.insert(anchors, cf)
			table.insert(zone.slots, {
				id = Roster.SlotId(def.key, i, j), index = j, pocket = i, tier = tier,
				templateKey = key, cframe = cf, anchors = anchors, patch = patch,
			})
		end
	end
	-- Publish only once every template has finished loading. Theft never yields.
	table.insert(zoneList, zone)
	towerRooms[plan.mobFloor] = zone
	towerRooms[plan.bossFloor] = zone
end

local function openZone(session, layout, now, attempt)
	local zone = table.clone(layout)
	zone.enemies = {}
	zone.awake = false
	zone.owner = session.owner
	zone.session = session
	zone.actorFolder = Instance.new("Folder")
	zone.actorFolder.Name = layout.key
	if session == fields then
		zone.viewers, zone.avatars = {}, {}
	elseif attempt then
		-- No field subscription and no targetable body until the wake ends.
		zone.towerFloor = layout.def.index * 2
		zone.attempt = attempt
	else
		local field = fields.zones[layout.key] or openZone(fields, layout, now)
		zone.field = field
		field.viewers[session.owner] = true
		for _, mob in field.enemies do
			session.byId[mob.id] = mob
		end
	end
	for _, slot in layout.slots do
		if (slot.pocket ~= nil) == (session == fields) then
			spawnActor(zone, slot, now)
		end
	end
	session.zones[layout.key] = zone
	if zone.towerFloor and session ~= fields then
		session.towerZone = zone
	end
	zone.actorFolder.Parent = session.folder
	return zone
end

local function closeZone(zone, now)
	local session = zone.session
	session.zones[zone.key] = nil
	if session.towerZone == zone then
		session.towerZone = nil
	end
	local field = zone.field
	if field then
		field.viewers[session.owner] = nil
		field.avatars[session.owner] = nil
		for _, mob in field.enemies do
			-- This viewer has changed floors. Leave a shared wind-up running
			-- for the other players, but clear its old warning for this one.
			if zone.towerFloor and mob.cast and session.owner.Parent == Players then
				fxRemote:FireClient(session.owner, "Canceled", {
					enemyId = mob.id, generation = mob.generation, seq = mob.cast.seq, reason = "left floor",
				})
			end
			session.byId[mob.id] = nil
			mob.contributors[session.owner] = nil
		end
		if not next(field.viewers) then
			closeZone(field, now)
		end
	end
	for _, enemy in zone.enemies do
		session.byId[enemy.id] = nil
		session.sequences[enemy.id] = enemy.seq
		if enemy.respawnAt and enemy.respawnAt > now then
			session.deadlines[enemy.id] = enemy.respawnAt
		end
		enemy.retired = true
		cancelCast(enemy, "unloaded")
		Journey.EndEncounter(enemy, nil)
	end
	zone.actorFolder:Destroy()
end

-- CreditKill is idempotent per (player, rewardId) and returns false while a profile is loading
-- or saving, so retry briefly instead of dropping the kill.
local function creditWithRetry(player, grant)
	for _ = 1, 6 do
		if player.Parent ~= Players then
			if grant.guardian then
				Journey.Reward(player, grant.zoneIndex, "Failed")
			end
			return
		end
		local ok, credited = pcall(rewards.CreditKill, player, grant)
		if ok and credited then
			return
		end
		task.wait(1.5)
	end
	if grant.guardian then
		Journey.Reward(player, grant.zoneIndex, "Failed")
	end
	if grant.towerAttempt and player.Parent == Players then
		local session = sessions[player]
		local key = "GuardianDownUntil_" .. grant.zoneKey
		-- A failed credit must not strand a player with neither exits nor a
		-- reward. Compare the deadline to avoid clearing a newer victory.
		if session and session.deadlines[grant.enemyId] == grant.towerDownUntil then
			session.deadlines[grant.enemyId] = nil
		end
		if player:GetAttribute(key) == grant.towerDownUntil then
			player:SetAttribute(key, nil)
		end
		rewards.CancelTower(player, grant.towerAttempt)
	end
	warn(("[EnemyService] reward %s not credited for %s"):format(grant.rewardId, player.Name))
end

local function defeat(enemy, generation, now)
	cancelCast(enemy, "defeated")
	stop(enemy)
	enemy.hull.CanQuery = false
	enemy.koAt = now
	enemy.respawnAt = now + enemy.respawnDelay
	enemy.model:SetAttribute("EnemyRespawnAt", enemy.respawnAt)
	if enemy.guardian and typeof(enemy.owner) == "Instance" then
		enemy.owner:SetAttribute("GuardianDownUntil_" .. enemy.zoneKey, enemy.respawnAt)
	end
	enemy.model:SetAttribute("EnemyTargetUserId", nil)
	enemy.target = nil
	setState(enemy, "KO", now)
	broadcast(enemy, "Defeated", {
		enemyId = enemy.id,
		generation = generation,
		guardian = enemy.guardian,
		respawnAt = enemy.respawnAt,
		courtMark = if enemy.guardian then enemy.home.Position else nil,
		displayName = enemy.def.displayName,
	})
	local rewardId = ("%s:%s:%d"):format(instanceId, enemy.id, generation)
	local credited = {}
	for player, contribution in enemy.contributors do
		if enemy.guardian and player ~= enemy.owner then
			continue
		end
		local root = Service.Character(player)
		if
			root
			and player.Parent == Players
			and eligible(enemy, root.Position)
			and (
				enemy.guardian
				or (
					now - contribution.lastAt <= Roster.FIELD_CONTRIBUTION_AGE
					and (root.Position - enemy.root.Position).Magnitude <= Roster.FIELD_CONTRIBUTION_RANGE
				)
			)
		then
			credited[player] = true
			if enemy.guardian and not rewards then
				Journey.Reward(player, enemy.zone.def.index, "Failed")
			end
			if rewards then
				task.spawn(creditWithRetry, player, {
					rewardId = rewardId,
					ownerId = player.UserId,
					defeatedAt = os.time(),
					zoneKey = enemy.zoneKey,
					zoneIndex = enemy.zone.def.index,
					pocket = enemy.tier,
					guardian = enemy.guardian,
					guardianId = if enemy.guardian then enemy.zone.def.guardianId else nil,
					towerAttempt = enemy.towerAttempt,
					towerStartedAt = enemy.towerStartedAt,
					towerDownUntil = enemy.respawnAt,
					level = enemy.level,
					maxHp = enemy.maxHp,
					enemyId = enemy.id,
					generation = generation,
					-- Feedback receipt origin (KillReward loot burst); presentation only.
					origin = enemy.root.Position,
				})
			end
		end
	end
	Journey.EndEncounter(enemy, credited)
	if isStudio then
		table.insert(castLog, { kind = "Defeated", enemyId = enemy.id, generation = generation, at = now, credited = (function()
			local ids = {}
			for player in credited do
				table.insert(ids, player.UserId)
			end
			return ids
		end)() })
	end
	enemy.contributors = {}
end

local function admitted(owner, zone)
	if isStudio and typeof(owner) ~= "Instance" then
		return true -- Studio dummy, never eligible for any reward
	end
	return owner.Parent == Players and rewards and rewards.CanFight and rewards.CanFight(owner, zone.def.index)
end

-- An uncleared guardian cannot be chipped from the field, including by a
-- companion or a projectile that was already travelling at arena entry.
local function waiting(enemy)
	if enemy.towerAttempt then
		return enemy.zone.attempt ~= enemy.towerAttempt or enemy.owner.Character ~= enemy.character
	end
	if not enemy.guardian or typeof(enemy.owner) ~= "Instance" then return false end
	local zone = enemy.zone
	return zone.prompt ~= nil or (not zone.visitor and not rewards.HasClear(enemy.owner, zone.def.guardianId))
end

local function inRoom(owner, zone)
	if not zone.towerFloor then
		return true
	end
	local root = Service.Character(owner)
	local slab = if zone.towerFloor % 2 == 0 then zone.courtFloor else zone.fieldFloor
	return root ~= nil and owner:GetAttribute("TowerFloor") == zone.towerFloor and contains(slab, root.Position)
end

function Service.Damage(enemy, generation, owner, amount, now, info)
	if not enemy or not owner or not sessions[owner] or (enemy.guardian and enemy.owner ~= owner) or sessions[owner].byId[enemy.id] ~= enemy
		or enemy.generation ~= generation or enemy.hp <= 0 or enemy.respawnAt
		or type(amount) ~= "number" or not (amount > 0 and amount < math.huge)
		or not admitted(owner, enemy.zone) or not inRoom(owner, enemy.zone) or waiting(enemy) then
		return 0
	end
	local removed = math.min(enemy.hp, amount)
	Journey.Engage(enemy, owner)
	Journey.Hit(enemy, owner, info, removed)
	local record = enemy.contributors[owner]
	enemy.contributors[owner] = { lastAt = now, damage = (if record then record.damage else 0) + removed }
	setHealth(enemy, enemy.hp - removed)
	if enemy.hp <= 0 then
		defeat(enemy, generation, now)
	end
	return removed
end

function Service.Candidates(owner, zone, generations)
	local candidates = {}
	local session = sessions[owner]
	local record = session and session.zones[zone]
	if record and admitted(owner, record) and inRoom(owner, record) then
		for _, enemy in session.byId do
			if
				enemy.zoneKey == zone and enemy.hp > 0
				and not enemy.respawnAt
				and enemy.model.Parent
				and not waiting(enemy)
				and (not generations or generations[enemy.id] == enemy.generation)
			then
				table.insert(candidates, enemy)
			end
		end
	end
	return candidates
end

-- ── Casting ────────────────────────────────────────────────────────────────────────────────────

local function countWindups(enemy)
	local count = 0
	for _, other in enemy.zone.enemies do
		if other.cast and not other.cast.resolved and other.pocket == enemy.pocket and not other.guardian then
			count += 1
		end
	end
	return count
end

local function reach(enemy, move)
	local best = 0
	for _, part in move.parts do
		local r
		if part.anchor == "target" then
			r = enemy.markRange
		elseif part.kind == "lane" then
			r = (part.start or 0) + (part.length or 0)
		elseif part.kind == "ring" then
			r = part.outer or 0
		else
			r = part.radius or 0
		end
		best = math.max(best, r)
	end
	return best
end

local function laneClip(enemy, floorPoint, direction, length, params)
	-- Clip a lane's reach against solid geometry at chest height and against the zone floor edge.
	local hit = Workspace:Raycast(floorPoint + Vector3.yAxis * 2.5, direction * length, params)
	local clipped = if hit then math.max(2, (hit.Position - floorPoint).Magnitude - 0.5) else length
	local floor = eligibleFloor(enemy)
	local step = 1
	local d = 0
	while d + step <= clipped and contains(floor, floorPoint + direction * (d + step), 0.5) do
		d += step
	end
	return math.min(clipped, math.max(d, 2))
end

local function fits(enemy, footprints)
	local floor = eligibleFloor(enemy)
	for _, f in footprints do
		for _, point in Shapes.Samples(f) do
			if not contains(floor, point, 0.25) then
				return false
			end
		end
	end
	return true
end

-- Proposal: sample horizontal velocity once. Never steer a live warning.
-- Limit the lead for dashes and close crossovers, and keep the whole mark on the court.
local function yardAim(enemy, move, root)
	local pos = root.Position
	local delta = horizontal(pos - enemy.root.Position)
	local disc = move.parts[1].kind == "disc"
	local leadTime = if disc then 0.62 elseif move.key == "YardCustodian.GaugeLane" then 0.48 else 0.32
	local ahead = horizontal(root.AssemblyLinearVelocity) * leadTime
	local cap = if disc then 14 else math.min(12, delta.Magnitude * 0.8)
	if ahead.Magnitude > cap then
		ahead = ahead.Unit * cap
	end
	pos += ahead
	if disc then
		local floor = eligibleFloor(enemy)
		local half = floor.Size * 0.5 - Vector3.one * (move.parts[1].radius + 0.5)
		local p = floor.CFrame:PointToObjectSpace(pos)
		pos = floor.CFrame:PointToWorldSpace(Vector3.new(
			math.clamp(p.X, -half.X, half.X), p.Y, math.clamp(p.Z, -half.Z, half.Z)
		))
	end
	return pos
end

-- Clip both outside rails as well as the centreline. A full-width diagonal
-- otherwise fails the final floor test even when the player is in reach.
local function fitYardLane(floor, fp)
	local o = floor.CFrame:PointToObjectSpace(fp.origin)
	local d = floor.CFrame:VectorToObjectSpace(fp.direction)
	local r = floor.CFrame:VectorToObjectSpace(Shapes.Right(fp.direction))
	for _, axis in { "X", "Z" } do
		local half = floor.Size[axis] * 0.5 - 0.3
		if math.abs(r[axis]) > 0.001 then
			fp.width = math.min(fp.width, math.max(0, half - math.abs(o[axis])) * 2 / math.abs(r[axis]))
		end
	end
	for _, axis in { "X", "Z" } do
		if math.abs(d[axis]) > 0.001 then
			local half = floor.Size[axis] * 0.5 - 0.3 - math.abs(r[axis]) * fp.width * 0.5
			fp.length = math.min(fp.length, (half - math.sign(d[axis]) * o[axis]) / math.abs(d[axis]))
		end
	end
end

-- proposal: lead once on lock. The close strike should not spin past a crossing player.
local relayLead = {
	["RelayMarshal.SemaphoreLane"] = 0.52,
	["RelayMarshal.ShutterFlash"] = 0.34,
	["RelayMarshal.RallyDisc"] = 0.64,
}
local function marshalAim(enemy, move, root, enraged)
	local pos = root.Position
	local dir = horizontal(root.AssemblyLinearVelocity)
	local delta = horizontal(pos - enemy.root.Position)
	local mark = move.parts[1].radius
	local limit = if mark then 14 else math.min(12, delta.Magnitude * 0.80)
	local lead = dir * relayLead[move.key]
	if lead.Magnitude > limit then lead = lead.Unit * limit end
	pos += lead
	if mark then
		local floor = eligibleFloor(enemy)
		local margin = mark * (if enraged then ENRAGE_SIZE else 1) + 0.55
		local adapter = floor.CFrame
		local half = floor.Size * 0.5 - Vector3.one * margin
		local p = adapter:PointToObjectSpace(pos)
		pos = adapter:PointToWorldSpace(Vector3.new(
			math.clamp(p.X, -half.X, half.X), p.Y, math.clamp(p.Z, -half.Z, half.Z)
		))
	end
	return pos
end

-- Sunwell only. Proposal based on the approved Yard v694 lock. Sample once
-- before building the warning. A turn, late stun or sprint cannot steer it.
local function solarAim(enemy, move, root, enraged)
	local part = move.parts[1]
	local pos = root.Position
	local distance = horizontal(pos - enemy.root.Position).Magnitude
	local mark = part.anchor == "target"
	local seconds = if mark then 0.64 elseif #move.parts > 1 then 0.56 else 0.52
	local lead = horizontal(root.AssemblyLinearVelocity) * seconds
	local limit = if mark then 14 else math.min(12, distance * 0.8)
	if lead.Magnitude > limit then
		lead = lead.Unit * limit
	end
	pos += lead
	if mark then
		local floor = eligibleFloor(enemy)
		local radius = part.radius * (if enraged then ENRAGE_SIZE else 1)
		local inset = floor.Size * 0.5 - Vector3.one * (radius + 0.5)
		local relative = floor.CFrame:PointToObjectSpace(pos)
		pos = floor.CFrame:PointToWorldSpace(Vector3.new(
			math.clamp(relative.X, -inset.X, inset.X), relative.Y,
			math.clamp(relative.Z, -inset.Z, inset.Z)))
	end
	return pos
end

-- Clip a single corridor along its centre and both rails. Split it once,
-- walking the actual length so no later beat can skip past an obstruction.
local function solarCorridor(enemy, sections, params, enraged)
	local first = sections[1]
	local floor = eligibleFloor(enemy)
	local axis = first.direction
	local width = first.width * (if enraged then ENRAGE_SIZE else 1)
	local span = 0
	for _, section in sections do
		span += section.length
	end
	local shaft = { origin=first.origin, direction=axis, length=span, width=width }
	fitYardLane(floor, shaft)
	if shaft.width < 2 or shaft.length < 0.5 then return nil end
	local lateral = Shapes.Right(axis) * (shaft.width * 0.5)
	for _, sign in {0, 1, -1} do
		local start = shaft.origin + lateral * sign + Vector3.yAxis * 2.5
		local hit = Workspace:Raycast(start, axis * shaft.length, params)
		if hit then
			shaft.length = math.max(0, hit.Distance - 0.5)
			if shaft.length < 0.5 then return nil end
		end
	end
	local accepted = {}
	local cursor = 0
	for _, part in sections do
		local extent = math.min(part.length, shaft.length - cursor)
		if extent <= 0.5 then break end
		part.origin = shaft.origin + axis * cursor
		part.length, part.width = extent, shaft.width
		cursor += extent
		table.insert(accepted, table.freeze(part))
	end
	if #accepted == 0 then return nil end
	return table.freeze(accepted), axis, first.origin
end

-- Rime proposal: one horizontal sample at lock. Fit the scaled, enraged mark
-- before resolving. A target reversing from a sprint can escape the committed aim.
local function rimeAim(enemy, move, root, enraged)
	local pos = root.Position
	local part = move.parts[1]
	local mark = part.anchor == "target"
	if not mark and part.kind ~= "lane" then return pos end
	local dt = if mark then 0.61 elseif move.key == "RimeAstronomer.OrbitLane" then 0.50 else 0.38
	local ahead = horizontal(root.AssemblyLinearVelocity) * dt
	local limit = if mark then 14 else math.min(12, horizontal(pos - enemy.root.Position).Magnitude * 0.8)
	if ahead.Magnitude > limit then
		ahead = ahead.Unit * limit
	end
	pos += ahead
	if mark then
		local floor = eligibleFloor(enemy)
		local margin = part.radius * (if enraged then ENRAGE_SIZE else 1) + 0.5
		local half = floor.Size * 0.5 - Vector3.one * margin
		local at = floor.CFrame:PointToObjectSpace(pos)
		pos = floor.CFrame:PointToWorldSpace(Vector3.new(
			math.clamp(at.X, -half.X, half.X), at.Y, math.clamp(at.Z, -half.Z, half.Z)
		))
	end
	return pos
end

local function fitRimeLane(enemy, fp, params)
	-- Same rectangular floor math as Yard, then test both outside rails against solids.
	fitYardLane(eligibleFloor(enemy), fp)
	local edge = Shapes.Right(fp.direction) * (fp.width * 0.5)
	if fp.length < 1 then return end
	for _, sign in { -1, 1 } do
		local start = fp.origin + edge * sign + Vector3.yAxis * 2.5
		local hit = Workspace:Raycast(start, fp.direction * fp.length, params)
		if hit then
			fp.length = math.max(0, hit.Distance - 0.5)
		end
		if fp.length < 1 then return end
	end
end

-- Proposal: aim once, before building the immutable warning. A stamp never
-- follows the target. Account for enrage before clamping a distant drop.
local function furnaceAim(enemy, move, root, enraged)
	local part = move.parts[1]
	local pos = root.Position
	if part.kind == "disc" and part.anchor ~= "target" then
		return pos
	end
	local separation = horizontal(pos - enemy.root.Position).Magnitude
	local mark = part.anchor == "target"
	local lead = horizontal(root.AssemblyLinearVelocity) * (if mark then 0.64 else 0.50)
	local cap = math.min(if mark then 14 else 12, separation * 0.78)
	if lead.Magnitude > cap then
		lead = lead.Unit * cap
	end
	pos += lead
	if mark then
		local floor = eligibleFloor(enemy)
		local radius = part.radius * (if enraged then ENRAGE_SIZE else 1)
		local half = floor.Size * 0.5 - Vector3.one * (radius + 0.5)
		local p = floor.CFrame:PointToObjectSpace(pos)
		pos = floor.CFrame:PointToWorldSpace(Vector3.new(
			math.clamp(p.X, -half.X, half.X), p.Y, math.clamp(p.Z, -half.Z, half.Z)
		))
	end
	return pos
end

-- Proposal: one horizontal sample per Purge lock. Clamp the mark using
-- its final radius, including the enrage multiplier. No lead on the tank burst.
local function purgeAim(enemy, move, root, enraged)
	local part = move.parts[1]
	local pos = root.Position
	if part.kind == "disc" and part.anchor == "caster" then
		return pos
	end
	local cloud = part.anchor == "target"
	local lead = horizontal(root.AssemblyLinearVelocity) * (if cloud then 0.61 else 0.47)
	local cap = if cloud then 14 else math.min(12, horizontal(pos - enemy.root.Position).Magnitude * 0.78)
	if lead.Magnitude > cap then
		lead = lead.Unit * cap
	end
	pos += lead
	if cloud then
		local floor = eligibleFloor(enemy)
		local half = floor.Size * 0.5 - Vector3.one * (part.radius * (if enraged then ENRAGE_SIZE else 1) + 0.5)
		local p = floor.CFrame:PointToObjectSpace(pos)
		return floor.CFrame:PointToWorldSpace(Vector3.new(math.clamp(p.X,-half.X,half.X), p.Y, math.clamp(p.Z,-half.Z,half.Z)))
	end
	return pos
end

local ConductorLock = require(script.Parent.ConductorLock)

-- proposal: one horizontal sample at commitment. Clamp the enraged disc, not just its centre.
local function spanAim(enemy, move, root, enraged)
 local pos, velocity = root.Position, horizontal(root.AssemblyLinearVelocity)
 local part = move.parts[1]
 local disc = part.anchor == "target"
 local ahead = velocity * (if disc then 0.61 elseif part.side then 0.41 else 0.51)
 local limit = if disc then 14 else math.min(12, 0.72 * horizontal(pos - enemy.root.Position).Magnitude)
 if ahead.Magnitude > limit then ahead = ahead.Unit * limit end
 pos += ahead
 if disc then
  local floor = eligibleFloor(enemy)
  local half = floor.Size * 0.5 - Vector3.one * (part.radius * (if enraged then ENRAGE_SIZE else 1) + 0.6)
  local p = floor.CFrame:PointToObjectSpace(pos)
  pos = floor.CFrame:PointToWorldSpace(Vector3.new(math.clamp(p.X,-half.X,half.X),p.Y,math.clamp(p.Z,-half.Z,half.Z)))
 end
 return pos
end

-- For split lanes keep the inside edge fixed. Trim the outside at the caster first,
-- then the far cap at the nearer of the two rails. Lengths can differ at a corner.
local function spanLane(enemy, fp, part, params)
 local floor = eligibleFloor(enemy)
 local right = Shapes.Right(fp.direction)
 if part.side then
  local outward = right * math.sign(part.side)
  local inner = fp.origin - outward * (fp.width * 0.5)
  if not contains(floor, inner, 0.5) then return false end
  local a = floor.CFrame:PointToObjectSpace(inner)
  local b = floor.CFrame:VectorToObjectSpace(outward)
  for _, k in {"X","Z"} do
   if math.abs(b[k]) > 1e-5 then
    fp.width = math.min(fp.width, (floor.Size[k]*0.5-0.52-math.sign(b[k])*a[k])/math.abs(b[k]))
   end
  end
  if fp.width < 3 then return false end
  fp.origin = inner + outward * (fp.width * 0.5)
 end
 fitYardLane(floor, fp)
 if fp.width < 3 or fp.length < 3 then return false end
 for _, sign in {-1,0,1} do
  local base = fp.origin + right * (sign * fp.width * 0.5)
  local hit = Workspace:Raycast(base + Vector3.yAxis*2.5, fp.direction * fp.length, params)
  if hit then fp.length = math.min(fp.length, hit.Distance - 0.5) end
  if fp.length < 3 then return false end
 end
 return true
end

-- Proposal: Meridian has one snapshot for the whole cast. Preserve the exact
-- scaled displacement by translating both marks as a rigid pair after enrage.
local function seerAim(enemy, move, root)
 local pos = root.Position
 local kind = move.parts[1].kind
 if kind == "ring" then return pos end
 local velocity = horizontal(root.AssemblyLinearVelocity)
 local ahead = velocity * (if kind == "lane" then 0.51 else 0.58)
 local cap = math.min(if kind == "lane" then 12 else 14, horizontal(pos-enemy.root.Position).Magnitude * 0.76)
 return pos + (if ahead.Magnitude > cap then ahead.Unit * cap else ahead)
end

local function seerRoom(floor, pos)
 local p = floor.CFrame:PointToObjectSpace(pos)
 return math.min(floor.Size.X/2-math.abs(p.X), floor.Size.Z/2-math.abs(p.Z))
end

local function fitSeer(floor, parts)
 local first, second = parts[1], parts[2]
 if first.kind == "ring" then
  -- The centre never moves. Keep the outer rail inside the floor near walls.
  first.outer = math.min(first.outer, seerRoom(floor,first.origin)-0.6)
  return first.outer >= first.inner+4
 end
 if first.kind ~= "disc" then return true end
 local a = floor.CFrame:PointToObjectSpace(first.origin)
 local offset = floor.CFrame:VectorToObjectSpace(second.origin-first.origin)
 -- Proposal: retain a walkable strip behind the far rim even at a corner.
 local bound = floor.Size*0.5 - Vector3.one*(first.radius+4)
 local function adjust(x,d,h)
  return math.clamp(x,-h-math.min(0,d),h-math.max(0,d))-x
 end
 local shift = floor.CFrame:VectorToWorldSpace(Vector3.new(adjust(a.X,offset.X,bound.X),floor.Size.Y*.5+.16-a.Y,adjust(a.Z,offset.Z,bound.Z)))
 first.origin += shift
 second.origin += shift
 return true
end

-- Floor 20 proposal. A single bounded projection drives both ClosingSeal beats.
-- Move the disc inside the walls without bending the lane back toward the caster.
local function sealAim(enemy, move, root)
 local pos = root.Position
 if move.parts[1].kind == "ring" then return pos end
 local compound = move.parts[1].kind == "disc"
 local extra = horizontal(root.AssemblyLinearVelocity) * (if compound then 0.61 else 0.53)
 local cap = math.min(if compound then 14 else 12, horizontal(pos - enemy.root.Position).Magnitude * 0.8)
 if extra.Magnitude > cap then
  extra = extra.Unit * cap
 end
 return pos + extra
end

local function fitSeal(enemy, f, params)
 local floor = eligibleFloor(enemy)
 local p = floor.CFrame:PointToObjectSpace(f.origin)
 local half = floor.Size * 0.5 - Vector3.one * 0.5
 if f.kind == "ring" then
  f.outer = math.min(f.outer, half.X - math.abs(p.X), half.Z - math.abs(p.Z))
  return f.outer >= f.inner + 5
 elseif f.kind == "disc" then
  local x,z = half.X - f.radius, half.Z - f.radius
  local pos = floor.CFrame:PointToWorldSpace(Vector3.new(math.clamp(p.X,-x,x),0,math.clamp(p.Z,-z,z)))
  f.origin = Geometry.Floor(pos + Vector3.yAxis * 4, params) + Vector3.yAxis * 0.16
  return true
 end
 fitYardLane(floor, f)
 if f.width < 4 or f.length < 3 then return false end
 local side = Shapes.Right(f.direction) * f.width * 0.5
 for _,offset in {side,-side} do
  local hit = Workspace:Raycast(f.origin + offset + Vector3.yAxis * 2.5, f.direction * f.length, params)
  if hit then
   f.length = math.min(f.length, hit.Distance - 0.5)
  end
 end
 return f.length >= 3
end

-- The accepted shape is shared by the warning, all recipients and each release.
-- Per-guardian tuning from the approved Yard standard. Field actors keep the original path.
local function terraceAim(enemy, move, root, enraged)
	local aim = ConductorLock.aim(move.key, enemy.root.Position, root.Position, root.AssemblyLinearVelocity)
	if move.parts[1].anchor == "target" then
		local mark = {origin = aim, radius = move.parts[1].radius * (if enraged then ENRAGE_SIZE else 1)}
		ConductorLock.fit(eligibleFloor(enemy), move.key, mark)
		return mark.origin
	end
	return aim
end

local guardianAim = {
	RelayMarshal = marshalAim, SunwellRegent = solarAim, RimeAstronomer = rimeAim,
	FurnaceWarden = furnaceAim, PurgeOverseer = purgeAim, GildedConductor = terraceAim,
	ButtressColossus = spanAim, MeridianSeer = seerAim, SpireSealkeeper = sealAim,
}
local settleFactor = {
	YardCustodian = 0.78, SunwellRegent = 0.78, RimeAstronomer = 0.84,
	FurnaceWarden = 1, PurgeOverseer = 0.87, GildedConductor = 0.84,
	ButtressColossus = 1, MeridianSeer = 0.78, SpireSealkeeper = 0.94,
}

local function fitGuardianRail(enemy, fp, params, origin, key)
	if key == "RimeAstronomer" then
		fitRimeLane(enemy, fp, params)
		return fp.width >= 2 and fp.length >= 1
	end
	fitYardLane(eligibleFloor(enemy), fp)
	if fp.width < 2 or fp.length <= 0.5 then return false end
	local edge = Shapes.Right(fp.direction) * (fp.width * 0.5)
	for _, rail in {origin + edge, origin - edge} do
		if key == "FurnaceWarden" or key == "MeridianSeer" then
			fp.length = math.min(fp.length, laneClip(enemy, rail, fp.direction, fp.length, params))
		else
			local buffer = if key == "PurgeOverseer" then 0.3 else 0.5
			local hit = Workspace:Raycast(rail + Vector3.yAxis * 2.5, fp.direction * fp.length, params)
			if hit then fp.length = math.min(fp.length, hit.Distance - buffer) end
		end
		if fp.length <= 0.5 then return false end
	end
	return key ~= "RelayMarshal" or fp.length >= 2
end
local function buildFootprints(enemy, move, targetPos, params, enraged)
	local casterFloor = Geometry.Floor(enemy.root.Position, params) + Vector3.yAxis * 0.16
	local targetFloor = Geometry.Floor(targetPos, params) + Vector3.yAxis * 0.16
	local direction = Geometry.Facing(targetPos - enemy.root.Position, enemy.root.CFrame.LookVector)
	local resolved = Shapes.Resolve(move.parts, casterFloor, targetFloor, direction)
	local key = enemy.def.key
	if key == "SunwellRegent" and resolved[1].kind == "lane" then
		return solarCorridor(enemy, resolved, params, enraged)
	end
	-- Keep the original part index if clipping removes an earlier section of the cast.
	local clipped = table.create(#resolved)
	for _, footprint in resolved do
		local part = move.parts[footprint.index]
		-- Resolve creates fresh geometry. Freeze its size with the cast, including
		-- every later beat. The roster, wind-up and already visible warnings stay intact.
		if enraged then
			if footprint.width then
				local added = footprint.width * (ENRAGE_SIZE - 1)
				footprint.width += added
				if part.side then
					-- Expand away from the escape strip between parallel lanes.
					footprint.origin += Shapes.Right(direction) * (math.sign(part.side) * added / 2)
				end
			elseif footprint.radius then
				footprint.radius *= ENRAGE_SIZE
			elseif footprint.outer then
				footprint.outer *= ENRAGE_SIZE -- preserve the safe centre
			end
		end
		if key == "ButtressColossus" and part.kind == "lane" then
			if not spanLane(enemy, footprint, part, params) then return nil end
			table.insert(clipped, footprint)
		elseif part.kind == "lane" and part.anchor ~= "target" then
			local start = part.start or 0
			local origin = footprint.origin - direction * start
			local available = laneClip(enemy, origin, direction, start + part.length, params)
			footprint.length = math.clamp(available - start, 0, part.length)
			if enemy.def.key == "YardCustodian" then
				fitYardLane(eligibleFloor(enemy), footprint)
			elseif key == "RelayMarshal" or key == "RimeAstronomer" or key == "FurnaceWarden"
				or key == "PurgeOverseer" or key == "MeridianSeer" then
				if not fitGuardianRail(enemy, footprint, params, origin, key) then return nil end
			end
			if footprint.length > 0.5 and (enemy.def.key ~= "YardCustodian" or footprint.width >= 2) then
				table.insert(clipped, footprint)
			end
		else
			if (key == "FurnaceWarden" or key == "PurgeOverseer") and part.anchor == "caster" then
				local floor = eligibleFloor(enemy)
				local p = floor.CFrame:PointToObjectSpace(footprint.origin)
				local room = math.min(floor.Size.X * 0.5 - math.abs(p.X), floor.Size.Z * 0.5 - math.abs(p.Z))
				footprint.radius = math.min(footprint.radius, room - 0.5)
				if footprint.radius < (if key == "PurgeOverseer" then 8 else 2) then return nil end
			end
			table.insert(clipped, footprint)
		end
	end
	if #clipped == 0 then
		return nil
	end
	if key == "MeridianSeer" then
		if not fitSeer(eligibleFloor(enemy), clipped) then return nil end
	elseif key == "SpireSealkeeper" then
		for _, fp in clipped do
			if not fitSeal(enemy, fp, params) then return nil end
		end
	elseif key == "GildedConductor" then
		for _, fp in clipped do
			if not ConductorLock.fit(eligibleFloor(enemy), move.key, fp) then return nil end
		end
	end
	return clipped, direction, casterFloor
end

local function chooseMove(enemy)
	if enemy.forcedMove then
		return Roster.Moves[enemy.forcedMove], true
	end
	return (Roster.NextMove(enemy.def, enemy.castCount)), false
end

local function lead(enemy)
	-- The lane fallback used when a short strike or a mark would leave the floor.
	local first = Roster.Moves[enemy.def.moves[1]]
	return if first.parts[1].kind == "lane" then first else nil
end

local function beginCast(enemy, move, target, now, params, forced)
	local enraged = enemy.enrageAt ~= nil and now >= enemy.enrageAt
	local yard = enemy.def.key == "YardCustodian"
	local predict = guardianAim[enemy.def.key]
	local aim = if predict then predict(enemy, move, target.root, enraged)
		elseif yard then yardAim(enemy, move, target.root) else target.root.Position
	local footprints, direction, casterFloor = buildFootprints(enemy, move, aim, params, enraged)
	if not footprints then
		return false
	end
	if predict then
		-- Reposition and retry this move if the complete pattern cannot fit.
		if enemy.def.key == "ButtressColossus" and #footprints ~= #move.parts then return false end
		if not fits(enemy, footprints) then return false end
		if not table.isfrozen(footprints) then
			for _, fp in footprints do
				if not table.isfrozen(fp) then table.freeze(fp) end
			end
			table.freeze(footprints)
		end
	elseif not fits(enemy, footprints) then
		local fallback = lead(enemy)
		if fallback and fallback ~= move then
			move = fallback
			footprints, direction, casterFloor = buildFootprints(enemy, move, target.root.Position, params, enraged)
		end
		if not footprints or not fits(enemy, footprints) then
			return false
		end
	end
	stop(enemy)
	enemy.humanoid.AutoRotate = false
	faceToward(enemy, direction)
	enemy.seq += 1
	local impactAt = now + move.windup * windupFactor(enemy, now)
	local beats = Shapes.Beats(footprints)
	local endAt = impactAt + beats[#beats]
	local cast = {
		move = move,
		enraged = enraged,
		seq = enemy.seq,
		generation = enemy.generation,
		footprints = footprints,
		beats = beats,
		nextBeat = 1,
		lockAt = now,
		impactAt = impactAt,
		endAt = endAt,
		direction = direction,
		origin = casterFloor,
		hit = {},
		petHit = {},
		targetUserId = target.player.UserId,
		forced = forced,
		log = isStudio and {
			kind = "Cast",
			enemyId = enemy.id,
			enraged = enraged,
			towerAttempt = enemy.towerAttempt,
			towerStartedAt = enemy.towerStartedAt,
			generation = enemy.generation,
			seq = enemy.seq,
			move = move.key,
			lockAt = now,
			impactAt = impactAt,
			endAt = endAt,
			forced = forced,
			footprints = footprints,
			hits = {},
			targetUserId = target.player.UserId,
		} or nil,
	}
	broadcast(enemy, "Warning", {
		enraged = enraged,
		footprints = footprints,
		impactAt = impactAt,
		endAt = endAt,
		enemyId = enemy.id,
		generation = enemy.generation,
		seq = enemy.seq,
		move = move.key,
	})
	enemy.cast = cast
	enemy.forcedMove = nil
	if not forced then
		enemy.castCount += 1
	end
	enemy.readyAt = endAt + move.recover
	-- Keep the Custodian braced while the leading wave separates.
	local factor = settleFactor[enemy.def.key]
	enemy.settleUntil = endAt + (if factor then move.recover * factor elseif enemy.guardian then SETTLE_GUARDIAN else SETTLE_FIELD)
	local model = enemy.model
	model:SetAttribute("EnemyCastMove", move.key)
	model:SetAttribute("EnemyCastSeq", enemy.seq)
	model:SetAttribute("EnemyCastLockAt", now)
	model:SetAttribute("EnemyCastImpactAt", impactAt)
	model:SetAttribute("EnemyCastEndAt", endAt)
	model:SetAttribute("EnemyCastAim", direction)
	model:SetAttribute("EnemyCastRecoverUntil", enemy.readyAt)
	setState(enemy, "Windup", now)
	return true
end

-- A migrated caster movement that states immunity publishes AbilityImmuneUntil on the character
-- (or PetImmuneUntil<species> on the owner) for exactly its window. Logged on Studio cast records.
local function abilityImmune(holder, key, now, cast, who)
	local untilAt = holder and holder:GetAttribute(key)
	if type(untilAt) == "number" and now < untilAt then
		if cast.log then
			cast.log.immune = cast.log.immune or {}
			table.insert(cast.log.immune, { who = who, at = now, untilAt = untilAt })
		end
		return true
	end
	return false
end

local function contactDamage(enemy, cast, player, pet)
	local raw = cast.move.damage[enemy.tier or 1] or cast.move.damage[1]
	if not enemy.guardian then
		return raw
	end
	local basis = PetRoles.GuardianHealthBasis(player, enemy.level)
	local base = Roster.GuardianDamage(enemy.zone.def.index, raw, basis, pet)
	return if cast.enraged then base * ENRAGE_DAMAGE else base
end

local function hitCompanions(enemy, cast, player, footprint, now)
	local hit = cast.petHit[player]
	for _, species in PetRoles.GetCombatTeam(player) do
		local frame = player:GetAttribute("PetFrame" .. species)
		if frame and not (hit and hit[species]) and eligible(enemy, frame.Position) and Shapes.Contains(footprint, frame.Position)
			and not abilityImmune(player, "PetImmuneUntil" .. species, now, cast, species)
		then
			local damage = contactDamage(enemy, cast, player, true)
			if now < (player:GetAttribute("PetGuardUntil" .. species) or 0) then
				damage *= 0.70
			end
			if PetRoles.DamagePet(player, species, damage) then
				hit = hit or {}
				cast.petHit[player] = hit
				hit[species] = true
				if cast.log then
					cast.log.petHits = cast.log.petHits or {}
					table.insert(cast.log.petHits, { userId = player.UserId, species = species, damage = damage, beat = footprint.beat })
				end
			end
		end
	end
end

local function resolveBeat(enemy, avatars, now)
	local cast = enemy.cast
	local beat = cast.beats[cast.nextBeat]
	local hits = {}
	local beatFootprints = {}
	for _, footprint in cast.footprints do
		if footprint.beat == beat then
			table.insert(beatFootprints, footprint)
			for player, avatar in avatars do
				if enemy.guardian and player ~= enemy.owner then
					continue
				end
				local position = avatar.root.Position
				if typeof(player) == "Instance" then
					hitCompanions(enemy, cast, player, footprint, now)
				end
				if
					not cast.hit[player]
					and avatar.humanoid.Health > 0
					and eligible(enemy, position)
					and Shapes.Contains(footprint, position)
					and not abilityImmune(avatar.root.Parent, "AbilityImmuneUntil", now, cast, player.UserId)
				then
					Journey.Engage(enemy, player)
					cast.hit[player] = true
					local before = avatar.humanoid.Health
					local damage = contactDamage(enemy, cast, player, false)
					if now < (avatar.root.Parent:GetAttribute("PrismGuardUntil") or 0) then
						damage *= 0.70 -- proposal: build/02 Pressure Diver, 30% avatar guard
					end
					avatar.humanoid:TakeDamage(damage)
					table.insert(hits, { userId = player.UserId, damage = damage })
					if cast.log then
						table.insert(cast.log.hits, {
							userId = player.UserId,
							name = player.Name,
							beat = beat,
							footprint = footprint.index,
							configured = damage,
							before = before,
							after = avatar.humanoid.Health,
						})
					end
				end
			end
		end
	end
	broadcast(enemy, "Impact", {
		enemyId = enemy.id,
		generation = cast.generation,
		seq = cast.seq,
		move = cast.move.key,
		beat = beat,
		beatAt = cast.impactAt + beat,
		footprints = beatFootprints,
		hits = hits,
	})
	cast.nextBeat += 1
	if cast.nextBeat > #cast.beats then
		cast.resolved = true
		if cast.log then
			cast.log.resolvedAt = now
			table.insert(castLog, cast.log)
			if #castLog > 400 then
				table.remove(castLog, 1)
			end
		end
		clearCastAttributes(enemy)
		enemy.cast = nil
		setState(enemy, "Recover", now)
	end
end

local function stepDash(enemy, now)
	local cast = enemy.cast
	if not cast or not cast.move.dash then
		return
	end
	local start = cast.impactAt - DASH_LEAD
	if now >= start and now <= start + DASH_TIME then
		local lane = cast.footprints[1]
		local goal = lane.origin + lane.direction * math.max(0, lane.length - 2)
		local remaining = horizontal(goal - enemy.root.Position)
		if remaining.Magnitude > 1 and remaining:Dot(lane.direction) > 0 then
			enemy.humanoid.WalkSpeed = math.max(enemy.speed, lane.length / DASH_TIME)
			enemy.humanoid:Move(lane.direction)
		else
			stop(enemy)
		end
		if cast.nextBeat == 1 and now < cast.impactAt then
			setState(enemy, "Release", now)
		end
	elseif now > start + DASH_TIME then
		stop(enemy)
		enemy.humanoid.WalkSpeed = enemy.speed
	end
end

-- ── AI ─────────────────────────────────────────────────────────────────────────────────────────

local function selectTarget(enemy, avatars, params)
	local best, closest
	for player, avatar in avatars do
		if enemy.guardian and player ~= enemy.owner then
			continue
		end
		local range = horizontal(avatar.root.Position - enemy.root.Position).Magnitude
		if
			eligible(enemy, avatar.root.Position)
			and range <= enemy.aggro
			and (not closest or range < closest)
			and Geometry.Visible(enemy.root.Position, avatar.root.Position, params)
		then
			best, closest = player, range
		end
	end
	return best
end

local function startReturn(enemy, now)
	cancelCast(enemy, "leash")
	enemy.target = nil
	enemy.model:SetAttribute("EnemyTargetUserId", nil)
	enemy.contributors = {}
	enemy.returnStartedAt = now
	setState(enemy, "Return", now)
end

local function respawnSpot(enemy, avatars)
	local function clear(cframe)
		for _, avatar in avatars do
			if horizontal(avatar.root.Position - cframe.Position).Magnitude < RESPAWN_CLEARANCE then
				return false
			end
		end
		for _, other in enemy.zone.enemies do
			if other ~= enemy and not other.respawnAt and horizontal(other.root.Position - cframe.Position).Magnitude < 2.5 then
				return false
			end
		end
		return true
	end
	if clear(enemy.home) then
		return enemy.home
	end
	for _, anchor in enemy.anchors or {} do
		if clear(anchor) then
			return anchor
		end
	end
	return nil
end

-- A noticing mob pulls idle pocket-mates onto the same avatar with a short stagger, so the group
-- converges together (reference A 05:16-05:18, Fresh 01:09-01:11).
local function pullPocket(enemy, player, avatar, now)
	if enemy.guardian then
		return
	end
	for _, other in enemy.zone.enemies do
		if
			other ~= enemy
			and not other.guardian
			and not other.target
			and not other.cast
			and other.hp > 0
			and not other.respawnAt
			and not other.koAt
			and other.state == "Idle"
			and (other.pocket == enemy.pocket or horizontal(other.root.Position - enemy.root.Position).Magnitude <= Roster.GROUP_PULL)
			and horizontal(avatar.root.Position - other.home.Position).Magnitude <= other.leash
		then
			other.target = player
			other.model:SetAttribute("EnemyTargetUserId", player.UserId)
			other.noticeUntil = now + Roster.NOTICE_TIME + 0.06 * ((other.slotIndex or 1) % 4)
			other.model:SetAttribute("EnemyNoticeUntil", other.noticeUntil)
			faceToward(other, avatar.root.Position - other.root.Position)
			setState(other, "Notice", now)
		end
	end
end

local function tickEnemy(enemy, avatars, now, params, dt)
	if enemy.koAt then
		if now - enemy.koAt >= KO_TIME then
			enemy.koAt = nil
			setVisible(enemy, false)
			setState(enemy, "Dead", now)
			setAnchored(enemy, true)
		end
		return
	end
	if enemy.respawnAt then
		if now >= enemy.respawnAt then
			local spot = if enemy.guardian then enemy.home else respawnSpot(enemy, avatars)
			if spot then
				local home = enemy.home
				enemy.home = spot
				reset(enemy, true, now)
				enemy.home = home
			else
				enemy.respawnAt = now + 1 -- retry when a vacant anchor opens
			end
		end
		return
	end

	-- Safety: a rig knocked off the floor returns home.
	if enemy.root.Position.Y < enemy.home.Position.Y - 20 then
		if enemy.towerAttempt then
			-- Relocate only. An escaped rig cannot mint a fresh life, HP or timer.
			cancelCast(enemy, "out of bounds")
			stop(enemy)
			enemy.root.AssemblyLinearVelocity = Vector3.zero
			enemy.model:PivotTo(homeRootCFrame(enemy, enemy.home))
			setState(enemy, "Chase", now)
			return
		end
		reset(enemy, true, now)
		return
	end

	if enemy.state == "Return" then
		local home = enemy.home.Position
		if horizontal(enemy.root.Position - home).Magnitude < 1.5 or now - enemy.returnStartedAt > RETURN_TIMEOUT then
			reset(enemy, true, now)
		else
			walk(enemy, home)
		end
		return
	end

	local target = enemy.target and avatars[enemy.target]
	if
		enemy.target
		and (
			not target
			or not eligible(enemy, target.root.Position)
			or (not enemy.guardian and horizontal(target.root.Position - enemy.home.Position).Magnitude > enemy.leash)
		)
	then
		if enemy.guardian then
			-- A tower boundary correction can briefly remove the avatar.
			-- Retain the thief for pursuit even beyond normal aggro range.
			if not enemy.towerAttempt then
				enemy.target = nil
				enemy.model:SetAttribute("EnemyTargetUserId", nil)
			end
			target = nil
		else
			-- Keep fighting a nearby teammate when the original target leaves.
			local replacement = selectTarget(enemy, avatars, params)
			if not replacement or horizontal(avatars[replacement].root.Position - enemy.home.Position).Magnitude > enemy.leash then
				startReturn(enemy, now)
				return
			end
			enemy.target = replacement
			enemy.model:SetAttribute("EnemyTargetUserId", replacement.UserId)
			target = avatars[replacement]
		end
	end

	if enemy.cast then
		stepDash(enemy, now)
		local cast = enemy.cast
		while cast and enemy.cast == cast and cast.nextBeat <= #cast.beats and now >= cast.impactAt + cast.beats[cast.nextBeat] do
			if cast.nextBeat == 1 then
				setState(enemy, "Release", now)
			end
			resolveBeat(enemy, avatars, now)
		end
		return
	end

	if enemy.state == "Recover" and now >= enemy.readyAt then
		enemy.humanoid.AutoRotate = true
		enemy.humanoid.WalkSpeed = enemy.speed
		setState(enemy, if target then "Chase" else "Idle", now)
	end

	if not target then
		if not enemy.guardian and enemy.state ~= "Idle" and enemy.state ~= "Recover" then
			startReturn(enemy, now)
			return
		end
		local found = selectTarget(enemy, avatars, params)
		if not found then
			if enemy.guardian and horizontal(enemy.root.Position - enemy.home.Position).Magnitude > 3 and enemy.state ~= "Recover" then
				-- Walk back to the mark without resetting the encounter (the court-vacancy timer does that).
				walk(enemy, enemy.home.Position)
				setState(enemy, "Idle", now)
			elseif enemy.patch and enemy.state == "Idle" then
				pace(enemy, now, dt)
			else
				stop(enemy)
				if enemy.state ~= "Recover" then
					setState(enemy, "Idle", now)
				end
			end
			return
		end
		Journey.Engage(enemy, found)
		enemy.target = found
		enemy.model:SetAttribute("EnemyTargetUserId", found.UserId)
		enemy.noticeUntil = now + Roster.NOTICE_TIME
		enemy.model:SetAttribute("EnemyNoticeUntil", enemy.noticeUntil)
		target = avatars[found]
		stop(enemy)
		faceToward(enemy, target.root.Position - enemy.root.Position)
		setState(enemy, "Notice", now)
		pullPocket(enemy, found, target, now)
		return
	end
	if now < (enemy.noticeUntil or 0) then
		stop(enemy)
		return
	end
	local recovering = enemy.state == "Recover"
	if recovering and now < (enemy.settleUntil or 0) then
		stop(enemy)
		return
	end
	if not recovering and enemy.state ~= "Chase" then
		setState(enemy, "Chase", now)
	end

	local move, forced = chooseMove(enemy)
	local position = target.root.Position
	local range = horizontal(position - enemy.root.Position).Magnitude
	if enemy.guardian and not forced and move.parts[1].kind == "lane" and (move.parts[1].length or 0) <= 6 then
		-- Custodian edge fallback: a short strike near the court edge becomes the long lane.
		if not contains(enemy.zone.courtFloor, position, 6) then
			move = lead(enemy) or move
		end
	end
	local attackRange = reach(enemy, move)
	local castRange = attackRange - 0.25
	local key = enemy.def.key
	if key == "YardCustodian" then
		-- Proposal: close before winding up, even though the beam continues far past the target.
		castRange = math.min(castRange, if move.key == "YardCustodian.ArmStrike" then 12 else 27)
	elseif key == "RelayMarshal" and relayLead[move.key] then
		castRange = math.min(castRange, if move.key == "RelayMarshal.ShutterFlash" then 16 else 31)
	elseif (key == "SunwellRegent" and not forced) or (key == "PurgeOverseer" and move.parts[1].kind == "lane") then
		castRange = math.min(castRange, 32)
	elseif key == "RimeAstronomer" then
		castRange = math.min(castRange, if move.key == "RimeAstronomer.LensPulse" then 31 else 38)
	elseif key == "FurnaceWarden" then
		castRange = math.min(castRange, if move.parts[1].kind == "lane" then 31 else 44)
	elseif key == "GildedConductor" then
		castRange = math.min(castRange, if move.parts[1].kind == "lane" then 39 else 35)
	elseif key == "ButtressColossus" then
		castRange = math.min(castRange, if move.parts[1].anchor == "target" then 40 else 33)
	elseif key == "MeridianSeer" then
		if move.parts[1].kind == "lane" then
			castRange = math.min(castRange, 38)
		elseif move.parts[1].kind == "ring" and seerRoom(eligibleFloor(enemy), enemy.root.Position) < 18 then
			walk(enemy, enemy.zone.courtFloor.Position)
			return
		end
	elseif key == "SpireSealkeeper" then
		castRange = math.min(castRange, if move.parts[1].kind == "lane" then 34 else 30)
	end
	if not enemy.guardian then
		-- Field mobs swarm to near-melee before committing, as in the footage.
		castRange = math.min(castRange, math.max(7, attackRange * FIELD_CAST_CAP))
	end
	if
		not recovering
		and range <= castRange
		and now >= enemy.readyAt
		and (enemy.guardian or countWindups(enemy) < Roster.MAX_POCKET_WINDUPS)
		and Geometry.Visible(enemy.root.Position, position, params)
	then
		if beginCast(enemy, move, { root = target.root, player = enemy.target }, now, params, forced) then
			return
		end
		-- The footprint could not fit: step toward a clear casting position and reassess.
		walk(enemy, if enemy.guardian then enemy.zone.courtFloor.Position else enemy.home.Position)
		return
	end
	-- Pursue a point slightly ahead of a moving target; field mobs approach on a fanned bearing.
	local velocity = horizontal(target.root.AssemblyLinearVelocity) * LEAD_TIME
	if velocity.Magnitude > LEAD_MAX then
		velocity = velocity.Unit * LEAD_MAX
	end
	local predicted = position + velocity
	local away = horizontal(enemy.root.Position - predicted)
	local hold = if enemy.def.key == "RimeAstronomer" then 20
		elseif enemy.guardian then math.min(GUARDIAN_HOLD, attackRange - 0.4) else math.min(3.5, castRange - 0.4)
	-- The scaled Custodian can stop just beyond the short strike's cast
	-- range. Never let steering tolerance leave a tower guardian parked there.
	if range > hold + 0.5 or (enemy.towerAttempt and range > castRange) then
		local goal = predicted
		if not enemy.guardian and away.Magnitude > 1e-3 then
			-- Fan out as the mob closes: full spread inside ~4 studs, straight run from 18+ away.
			local fan = enemy.spread * math.clamp(1 - (range - 4) / 14, 0, 1)
			goal = predicted + CFrame.Angles(0, fan, 0):VectorToWorldSpace(away.Unit) * hold
		end
		walk(enemy, goal, if enemy.guardian and range <= attackRange then 0.45 else 1)
	elseif not enemy.guardian then
		-- In range but waiting (recovering or the pocket's wind-up cap): side-step around the target.
		if now >= (enemy.strafeFlipAt or 0) then
			enemy.strafeFlipAt = now + STRAFE_FLIP + 0.3 * ((enemy.slotIndex or 1) % 3)
			enemy.strafeSign = -(enemy.strafeSign or 1)
		end
		local toTarget = horizontal(position - enemy.root.Position)
		if toTarget.Magnitude > 1e-3 then
			local side = toTarget.Unit:Cross(Vector3.yAxis) * enemy.strafeSign
			local inward = if range > hold then toTarget.Unit * 0.4 else -toTarget.Unit * 0.25
			enemy.humanoid.WalkSpeed = enemy.speed * STRAFE_SCALE * slowFactor(enemy, now)
			enemy.humanoid:Move((side + inward).Unit)
		end
		turnToward(enemy, toTarget, dt or 1 / 60)
	else
		stop(enemy)
		turnToward(enemy, position - enemy.root.Position, dt or 1 / 60)
	end
end

-- ── Ability mechanics (pet ability overhaul, package 2) ──────────────────────────────────────────
-- Additive API for migrated casts only (AbilityMechanics). Bosses and guardians never take displacement,
-- Freeze or Stun: Displace and Stun refuse them, and Stagger enforces one 0.3 s wind-up delay per 8 s.
-- An interrupted wind-up is canceled through the normal path (warning parts removed, EnemyFX Canceled
-- with reason "interrupted"), so the runtime contract holds.
local STAGGER_DELAY = 0.3 -- owner: boss Stagger delays the wind-up 0.3 s
local STAGGER_INTERVAL = 8 -- owner: at most once per 8 s
Service.STAGGER_DELAY, Service.STAGGER_INTERVAL = STAGGER_DELAY, STAGGER_INTERVAL

local function liveFor(enemy, generation)
	return enemy and not enemy.retired and enemy.generation == generation and enemy.hp > 0 and not enemy.respawnAt and not enemy.koAt
end

-- Stop acting until `untilAt`: cancel an unresolved cast and hold in Recover.
local function interrupt(enemy, untilAt, now)
	if enemy.cast and not enemy.cast.resolved then
		cancelCast(enemy, "interrupted")
	end
	stop(enemy)
	enemy.readyAt = math.max(enemy.readyAt or 0, untilAt)
	enemy.settleUntil = math.max(enemy.settleUntil or 0, untilAt + SETTLE_FIELD)
	setState(enemy, "Recover", now)
end

-- Destination on the enemy's own floor, short of any wall between it and the goal.
local function clipGoal(enemy, fromFloor, goal, params)
	local delta = horizontal(goal - fromFloor)
	if delta.Magnitude < 0.05 then
		return fromFloor, false
	end
	local direction, length = delta.Unit, delta.Magnitude
	local wall = Workspace:Raycast(fromFloor + Vector3.yAxis * 2.5, direction * length, params)
	local clipped = false
	if wall then
		length = math.max(0, wall.Distance - 1.2)
		clipped = true
	end
	local floor = eligibleFloor(enemy)
	while length > 0 and not contains(floor, fromFloor + direction * length, 1) do
		length = math.max(0, length - 0.5)
		clipped = true
	end
	return Geometry.Floor(fromFloor + direction * length + Vector3.yAxis * 3, params), clipped
end

local function delayWindup(enemy, seconds, now)
	local cast = enemy.cast
	if not cast or cast.resolved or cast.nextBeat ~= 1 or now >= cast.impactAt or seconds <= 0 then
		return 0
	end
	cast.impactAt += seconds
	cast.endAt += seconds
	enemy.readyAt = (enemy.readyAt or 0) + seconds
	enemy.settleUntil = (enemy.settleUntil or 0) + seconds
	local model = enemy.model
	model:SetAttribute("EnemyCastImpactAt", cast.impactAt)
	model:SetAttribute("EnemyCastEndAt", cast.endAt)
	model:SetAttribute("EnemyCastRecoverUntil", enemy.readyAt)
	broadcast(enemy, "WarningDelay", {
		enemyId = enemy.id, generation = cast.generation, seq = cast.seq,
		seconds = seconds, endAt = cast.endAt,
	})
	if cast.log then
		cast.log.impactAt = cast.impactAt
		cast.log.endAt = cast.endAt
		cast.log.delayed = (cast.log.delayed or 0) + seconds
	end
	return seconds
end

function Service.ById(owner, id)
	local session = sessions[owner]
	return session and session.byId[id]
end

-- spec = { kind = "Launch" | "Pull" | "Push", to = desired floor point, height, duration }.
-- Returns { from, to, height, duration, start, finish, clipped } or nil (dead, stale or a guardian).
function Service.Displace(enemy, generation, spec, now)
	if not liveFor(enemy, generation) or enemy.guardian then
		return nil
	end
	local params = Geometry.SolidParams()
	local fromFloor = Geometry.Floor(enemy.root.Position, params)
	local to, clipped = clipGoal(enemy, fromFloor, spec.to or fromFloor, params)
	local duration = math.max(0.05, spec.duration or 0.35)
	local look = horizontal(enemy.root.CFrame.LookVector)
	enemy.displace = {
		kind = spec.kind,
		from = fromFloor,
		to = to,
		height = spec.height or 0,
		start = now,
		finish = now + duration,
		look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1),
	}
	interrupt(enemy, now + duration, now)
	setAnchored(enemy, true)
	enemy.model:SetAttribute("EnemyStatus", spec.kind)
	enemy.model:SetAttribute("EnemyStatusUntil", now + duration)
	return { from = fromFloor, to = to, height = spec.height or 0, duration = duration, start = now, finish = now + duration, clipped = clipped }
end

-- Freeze and Stun: stop acting for `duration` seconds. Returns { untilAt } or nil.
function Service.Stun(enemy, generation, duration, now, kind)
	if not liveFor(enemy, generation) or enemy.guardian then
		return nil
	end
	local untilAt = math.max(enemy.stunUntil or 0, now + duration)
	enemy.stunUntil = untilAt
	interrupt(enemy, untilAt, now)
	enemy.model:SetAttribute("EnemyStatus", kind or "Stun")
	enemy.model:SetAttribute("EnemyStatusUntil", untilAt)
	return { untilAt = untilAt }
end

-- Slow: movement and wind-ups slowed until now + duration. An unreleased wind-up in progress is
-- stretched once when the slow first lands. Returns { untilAt, stretched }.
function Service.Slow(enemy, generation, duration, now)
	if not liveFor(enemy, generation) then
		return nil
	end
	local wasSlowed = enemy.slowUntil and now < enemy.slowUntil
	enemy.slowUntil = math.max(enemy.slowUntil or 0, now + duration)
	local stretched = 0
	if not wasSlowed and enemy.cast then
		stretched = delayWindup(enemy, math.max(0, enemy.cast.impactAt - now) * (SLOW_WINDUP - 1), now)
	end
	enemy.model:SetAttribute("EnemySlowUntil", enemy.slowUntil)
	return { untilAt = enemy.slowUntil, stretched = stretched }
end

-- Boss rule: delay the wind-up 0.3 s, at most once per 8 s per enemy. Outside a wind-up the next cast
-- may start 0.3 s later. Returns { delayed, at, nextAt } or nil inside the 8 s window.
function Service.Stagger(enemy, generation, now)
	if not liveFor(enemy, generation) then
		return nil
	end
	if enemy.staggerAt and now - enemy.staggerAt < STAGGER_INTERVAL then
		return nil
	end
	enemy.staggerAt = now
	local delayed = delayWindup(enemy, STAGGER_DELAY, now)
	if delayed == 0 then
		enemy.readyAt = math.max(enemy.readyAt or 0, now) + STAGGER_DELAY
	end
	enemy.model:SetAttribute("EnemyStaggerAt", now)
	return { delayed = delayed, at = now, nextAt = now + STAGGER_INTERVAL }
end

function Service.StatusOf(enemy, now)
	now = now or Workspace:GetServerTimeNow()
	return {
		displace = enemy.displace and enemy.displace.kind,
		displaceUntil = enemy.displace and enemy.displace.finish,
		stunUntil = enemy.stunUntil and now < enemy.stunUntil and enemy.stunUntil or nil,
		slowUntil = enemy.slowUntil and now < enemy.slowUntil and enemy.slowUntil or nil,
		staggerAt = enemy.staggerAt,
		walkSpeed = enemy.humanoid.WalkSpeed,
		castImpactAt = enemy.cast and enemy.cast.impactAt,
		castMove = enemy.cast and enemy.cast.move.key,
		state = enemy.state,
	}
end

local function finishDisplace(enemy, landed)
	local d = enemy.displace
	enemy.displace = nil
	if landed then
		enemy.root.CFrame = CFrame.lookAlong(d.to + Vector3.yAxis * enemy.rootHeight, d.look)
		enemy.root.AssemblyLinearVelocity = Vector3.zero
	end
	setAnchored(enemy, not enemy.zone.awake or enemy.respawnAt ~= nil)
	if not enemy.stunUntil then
		enemy.model:SetAttribute("EnemyStatus", nil)
		enemy.model:SetAttribute("EnemyStatusUntil", nil)
	end
end

-- Returns true when an ability status owns this enemy's tick.
local function stepStatus(enemy, now)
	local d = enemy.displace
	if d then
		if enemy.koAt or enemy.respawnAt or enemy.hp <= 0 then
			finishDisplace(enemy, true)
			return false
		end
		local t = math.clamp((now - d.start) / math.max(1e-3, d.finish - d.start), 0, 1)
		local k = if d.kind == "Launch" then t else 1 - (1 - t) ^ 2
		local lift = if d.height > 0 then 4 * d.height * t * (1 - t) else 0
		local position = d.from:Lerp(d.to, k) + Vector3.yAxis * (enemy.rootHeight + lift)
		enemy.root.CFrame = CFrame.lookAlong(position, d.look)
		if t >= 1 then
			finishDisplace(enemy, true)
		end
		return true
	end
	if enemy.stunUntil then
		if now < enemy.stunUntil and not enemy.koAt and not enemy.respawnAt then
			stop(enemy)
			return true
		end
		enemy.stunUntil = nil
		enemy.model:SetAttribute("EnemyStatus", nil)
		enemy.model:SetAttribute("EnemyStatusUntil", nil)
	end
	return false
end

-- The service owns its tick (see Init) so a yield or error in another manager's Heartbeat work
-- cannot stall enemy AI, K.O. or respawn. External callers' Step is a no-op once that loop runs.
local ownLoop = false
local stepEnemies

function Service.Step(now, dt, params)
	if ownLoop then
		return
	end
	stepEnemies(now, dt, params)
end

-- Keep only unexpired cooldowns across a same-server reconnect, never Player
-- references or rigs. A new session cannot continue old casts or collect old drops.
local pending = {}
local function removeSession(player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	local now = Workspace:GetServerTimeNow()
	for _, zone in session.zones do
		closeZone(zone, now)
	end
	session.folder:Destroy()
	local latest = now
	for _, untilAt in session.deadlines do
		latest = math.max(latest, untilAt)
	end
	if latest > now and typeof(player) == "Instance" then
		local id, deadlines = player.UserId, session.deadlines
		pending[id] = deadlines
		task.delay(latest - now, function()
			if pending[id] == deadlines then
				pending[id] = nil
			end
		end)
	end
end

local function newSession(player)
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = actorRoot
	local deadlines = pending[player.UserId] or {}
	pending[player.UserId] = nil
	local session = { owner = player, folder = folder, zones = {}, byId = {}, sequences = {}, deadlines = deadlines }
	sessions[player] = session
	for _, def in Roster.Zones do
		local deadline = deadlines[Roster.SlotId(def.key)]
		if deadline and typeof(player) == "Instance" then
			player:SetAttribute("GuardianDownUntil_" .. def.key, deadline)
		end
	end
	return session
end

-- One player owns at most one tower room. The deadline survives leaving
-- a won court and a same-server reconnect. A failed attempt leaves no deadline.
function Service.TowerReadyAt(player, floor)
	local layout = towerRooms and towerRooms[floor]
	if not layout or floor ~= layout.def.index * 2 then
		return nil
	end
	local untilAt = player:GetAttribute("GuardianDownUntil_" .. layout.key)
	local deadlines = if sessions[player] then sessions[player].deadlines else pending[player.UserId]
	untilAt = untilAt or (deadlines and deadlines[layout.guardianSlot.id])
	return if untilAt and untilAt > Workspace:GetServerTimeNow() then untilAt else nil
end

function Service.TowerReady(player, floor)
	local layout = towerRooms and towerRooms[floor]
	if not layout or floor ~= layout.def.index * 2
		or player:GetAttribute("TowerFloor") ~= floor or Service.TowerReadyAt(player, floor)
		or not admitted(player, layout) then
		return false
	end
	local zone = sessions[player] and sessions[player].towerZone
	local root = Service.Character(player)
	return not (zone and zone.attempt) and root ~= nil and contains(layout.courtFloor, root.Position)
end

function Service.StartTower(player, floor, attempt)
	if type(attempt) ~= "string" or attempt == "" or not Service.TowerReady(player, floor) then
		return nil
	end
	local now = Workspace:GetServerTimeNow()
	local session = sessions[player] or newSession(player)
	if session.towerZone then
		closeZone(session.towerZone, now)
	end
	local zone = openZone(session, towerRooms[floor], now, attempt)
	local enemy = spawnActor(zone, zone.guardianSlot, now)
	enemy.character = player.Character
	enemy.towerAttempt = attempt
	enemy.towerStartedAt = now
	enemy.enrageAt = if floor >= 4 then now + ENRAGE_SECONDS else nil
	enemy.target = player
	enemy.noticeUntil = now + Roster.NOTICE_TIME
	enemy.model:SetAttribute("EnemyTargetUserId", player.UserId)
	enemy.model:SetAttribute("EnemyNoticeUntil", enemy.noticeUntil)
	enemy.model:SetAttribute("EnemyEnrageAt", enemy.enrageAt)
	setState(enemy, "Notice", now)
	Journey.Engage(enemy, player)
	return enemy
end

function Service.EndTower(player, attempt)
	local zone = sessions[player] and sessions[player].towerZone
	if not attempt or not zone or zone.attempt ~= attempt then
		return false
	end
	closeZone(zone, Workspace:GetServerTimeNow())
	return true
end

local function stepZone(zone, avatars, now, dt, params)
	local fieldAsleep = zone.fieldVacantAt and now - zone.fieldVacantAt >= Roster.EMPTY_FIELD_RESET
	if next(avatars) and not zone.awake then
		zone.awake = true
		for _, enemy in zone.enemies do
			if not enemy.respawnAt then
				setAnchored(enemy, false)
			end
		end
	elseif fieldAsleep and zone.awake then
		zone.awake = false
	end
	for _, enemy in zone.enemies do
		local vacantAt = if enemy.guardian then zone.courtVacantAt else zone.fieldVacantAt
		local delay = if enemy.guardian then Roster.EMPTY_COURT_RESET else Roster.EMPTY_FIELD_RESET
		if vacantAt and now - vacantAt >= delay and enemy.hp > 0 and not enemy.respawnAt and not enemy.koAt then
			if enemy.target or enemy.cast or enemy.hp < enemy.maxHp or enemy.state ~= "Idle" or enemy.castCount ~= 0 then
				reset(enemy, true, now)
			elseif not zone.awake then
				setAnchored(enemy, true)
			end
		elseif (enemy.displace or enemy.stunUntil) and stepStatus(enemy, now) then
			continue -- an ability status (migrated casts only) owns this tick
		elseif enemy.frozen or (zone.prompt and enemy.guardian and not enemy.respawnAt and not enemy.koAt) then
			stop(enemy)
		elseif zone.awake or enemy.respawnAt or enemy.koAt then
			tickEnemy(enemy, avatars, now, params, dt)
		end
	end
end

-- Owner: the tutorial's level goals are the only advice for its boss fights.
-- Use the guided courts so retries and early arrivals follow the same rule.
local tutorialCourts = {}
for _, step in Tutorial.Steps do
	local pointer = step.pointer
	if pointer and pointer.kind == "guardian" and pointer.zone then
		tutorialCourts[pointer.zone] = true
	end
end

local function visitCourt(zone, player, root, now)
	if zone.visitor == root then return end
	zone.visitor = root
	if zone.prompt and player:GetAttribute("BossVisit") == zone.prompt then
		player:SetAttribute("BossVisit", nil)
	end
	zone.prompt = nil
	if not root or tutorialCourts[zone.key] or rewards.HasClear(player, zone.def.guardianId) then return end
	-- Quick reentry may catch an old windup. Clear its remaining beats
	-- without healing the boss or resetting the encounter's cast sequence.
	for _, enemy in zone.enemies do
		if enemy.guardian and enemy.hp > 0 and not enemy.respawnAt then
			cancelCast(enemy, "court entry")
			enemy.target = nil
			enemy.model:SetAttribute("EnemyTargetUserId", nil)
			enemy.humanoid.AutoRotate = true
			enemy.humanoid.WalkSpeed = enemy.speed
			setState(enemy, "Idle", now)
			zone.prompt = zone.key .. ":" .. HttpService:GenerateGUID(false)
			player:SetAttribute("BossVisit", zone.prompt)
		end
	end
end

local function stepTower(session, player, root, humanoid, now, dt, params)
	local floor = player:GetAttribute("TowerFloor")
	local layout = towerRooms[floor]
	local zone = session.towerZone
	if zone and zone.towerFloor ~= floor then
		closeZone(zone, now)
		zone = nil
	end
	if not layout then
		return
	end
	if floor == layout.towerFloor then
		if root and contains(layout.fieldFloor, root.Position) and admitted(player, layout) then
			zone = zone or openZone(session, layout, now)
			zone.field.avatars[player] = { root = root, humanoid = humanoid, player = player }
		end
		return
	end
	if not zone then
		return -- asleep or already won
	end
	local enemy = zone.enemies[1]
	if enemy.respawnAt and (not enemy.koAt or now - enemy.koAt >= KO_TIME) then
		closeZone(zone, now)
		return
	end
	-- No proximity reset. Only a terminal event ends an accepted attempt,
	-- even while the owner is being returned to the legal arena.
	local avatars = {}
	if root and player.Character == enemy.character and contains(zone.courtFloor, root.Position) then
		avatars[player] = { root = root, humanoid = humanoid, player = player }
	end
	stepZone(zone, avatars, now, dt, params)
end

local function stepOwner(player, root, humanoid, now, dt, params)
	local session = sessions[player] or newSession(player)
	if towerRooms then
		if typeof(player) == "Instance" then
			stepTower(session, player, root, humanoid, now, dt, params)
		end
		return
	end
	local pos = root and root.Position
	for _, layout in zoneList do
		local zone = session.zones[layout.key]
		local inField = pos and contains(layout.fieldFloor, pos)
		local inCourt = pos and contains(layout.courtFloor, pos)
		if pos and typeof(player) == "Instance" then
			Journey.Position(player, layout.def.index, inCourt)
		end
		local margin = if zone then RETAIN_MARGIN else PRELOAD_MARGIN
		local near = pos and (contains(layout.fieldFloor, pos, -margin) or contains(layout.courtFloor, pos, -margin))
		if not zone then
			if not near then
				continue
			end
			zone = openZone(session, layout, now)
		end
		local occupied = (inField or inCourt) and admitted(player, zone)
		if typeof(player) == "Instance" then
			visitCourt(zone, player, if inCourt and occupied then root else nil, now)
		end
		zone.fieldVacantAt = if occupied then nil else zone.fieldVacantAt or now
		zone.courtVacantAt = if inCourt and occupied then nil else zone.courtVacantAt or now
		if not near and zone.fieldVacantAt and now - zone.fieldVacantAt >= Roster.EMPTY_FIELD_RESET then
			closeZone(zone, now)
			continue
		end
		local avatars = {}
		if occupied then
			local avatar = { root = root, humanoid = humanoid, player = player }
			avatars[player] = avatar
			if inField then
				zone.field.avatars[player] = avatar
			end
		end
		stepZone(zone, avatars, now, dt, params)
	end
end

local function stepPlayer(player, now, dt, params)
	local root, humanoid = Service.Character(player)
	stepOwner(player, root, humanoid, now, dt, params)
end

stepEnemies = function(now, dt, params)
	for _, field in fields.zones do
		table.clear(field.avatars)
	end
	for _, player in Players:GetPlayers() do
		local ok, err = pcall(stepPlayer, player, now, dt, params)
		if not ok then
			warn("[EnemyService] player step failed: " .. tostring(err))
		end
	end
	if isStudio then
		for key, phantom in phantoms do
			if phantom.model.Parent then
				stepPlayer(phantom.handle, now, dt, params)
			else
				removeSession(phantom.handle)
				phantoms[key] = nil
			end
		end
	end
	-- Resolve pursuit, hits and respawns once, after gathering every admitted avatar.
	for _, field in fields.zones do
		field.fieldVacantAt = if next(field.avatars) then nil else field.fieldVacantAt or now
		stepZone(field, field.avatars, now, dt, params)
	end
end

local function registerCollision()
	for _, group in { ENEMY_GROUP, AVATAR_GROUP } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(ENEMY_GROUP, ENEMY_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(ENEMY_GROUP, AVATAR_GROUP, false)
	local function tagCharacter(character)
		local function apply(item)
			if item:IsA("BasePart") then
				item.CollisionGroup = AVATAR_GROUP
			end
		end
		for _, item in character:GetDescendants() do
			apply(item)
		end
		character.DescendantAdded:Connect(apply)
	end
	local function watch(player)
		if player.Character then
			tagCharacter(player.Character)
		end
		player.CharacterAdded:Connect(tagCharacter)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

function Service.Init(rewardModule)
	rewards = rewardModule
	rigs = require(script.Parent.Parent.enemies.EnemyRigs)
	registerCollision()
	local net = ReplicatedStorage:FindFirstChild("EnemyNet") or Instance.new("Folder")
	net.Name = "EnemyNet"
	net.Parent = ReplicatedStorage
	fxRemote = net:FindFirstChild("EnemyFX") or Instance.new("RemoteEvent")
	fxRemote.Name = "EnemyFX"
	fxRemote.Parent = net
	local accept = Instance.new("RemoteEvent")
	accept.Name = "AcceptBossVisit"
	accept.OnServerEvent:Connect(function(player, token)
		local session = sessions[player]
		if not session or type(token) ~= "string" or token ~= player:GetAttribute("BossVisit") then return end
		local zone = session.zones[token:match("^[^:]+")]
		if zone and zone.prompt == token and zone.visitor == Service.Character(player) then
			zone.prompt = nil
			player:SetAttribute("BossVisit", nil)
		end
	end)
	accept.Parent = net
	templateFolder = ServerStorage:FindFirstChild("EnemyTemplates") or Instance.new("Folder")
	templateFolder.Name = "EnemyTemplates"
	templateFolder.Parent = ServerStorage
	actorRoot = Workspace:FindFirstChild("EnemyActors") or Instance.new("Folder")
	actorRoot.Name = "EnemyActors"
	actorRoot.Parent = Workspace
	fields.folder = Instance.new("Folder")
	fields.folder.Name = "SharedFields"
	fields.folder.Parent = actorRoot
	looks = Instance.new("Folder")
	looks.Name = "Looks"
	looks.Parent = net
	script.Parent.EnemyWarnings:Clone().Parent = net
	Players.PlayerRemoving:Connect(removeSession)

	ownLoop = true
	local stepAt, accumulated = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		local now = Workspace:GetServerTimeNow()
		if now < stepAt then
			return
		end
		stepAt = now + 1 / 30 -- 30 Hz keeps pursuit steering and in-place turns smooth
		local elapsed = math.min(accumulated, 0.15)
		accumulated = 0
		local ok, err = pcall(stepEnemies, now, elapsed, Geometry.SolidParams())
		if not ok then
			warn("[EnemyService] step failed: " .. tostring(err))
		end
	end)

	local world = Workspace:FindFirstChild("WorldReview")
	local regions = world and world:FindFirstChild("Regions")
	local tower = Workspace:FindFirstChild("Tower")
	local interiors = tower and tower:FindFirstChild("Interiors")
	towerRooms = if interiors then {} else nil
	for _, def in Roster.Zones do
		local ok, err = pcall(if interiors then setupTower else setupZone, def, interiors or regions)
		if not ok then
			warn(("[EnemyService] zone %s failed: %s"):format(def.key, tostring(err)))
		end
	end
end

-- ── Studio fixtures (never in a live server) ───────────────────────────────────────────────────

function Service.StudioSetHealth(id, hp)
	if not isStudio then
		return false
	end
	local enemy = Service.ById(Players:GetPlayers()[1], id)
	if enemy and enemy.hp > 0 then
		enemy.maxHp = hp
		enemy.model:SetAttribute("EnemyMaxHP", hp)
		setHealth(enemy, hp)
		return true
	end
	return false
end

function Service.Studio(command, ...)
	if not isStudio then
		return nil
	end
	local args = { ... }
	local owner = if command == "defeat" then args[2] else Players:GetPlayers()[1]
	local session = sessions[owner]
	local byId = if session then session.byId else {}
	if command == "isolation" then
		-- Exercise the real lookup and damage paths against a separate Studio avatar.
		local player, key, zoneKey = args[1], args[2], args[3]
		local other = assert(phantoms[key], "Missing second actor").handle
		local checked = 0
		local now = Workspace:GetServerTimeNow()
		for _, enemy in Service.Candidates(other, zoneKey) do
			local own = assert(Service.ById(player, enemy.id), "Missing corresponding actor")
			if not enemy.guardian then
				assert(own == enemy and not enemy.owner, "Field actors must be shared")
				assert(Service.Damage(enemy, enemy.generation - 1, player, 1, now) == 0, "Stale field hit")
				checked += 1
				continue
			end
			assert(own ~= enemy and own.owner == player and enemy.owner == other, "Shared guardian")
			assert(own.generation ~= enemy.generation, "Shared generation")
			assert(#Service.Candidates(player, zoneKey, { [enemy.id] = enemy.generation }) == 0, "Stale candidate")
			local hp = enemy.hp
			assert(Service.Damage(enemy, enemy.generation, player, hp, now) == 0, "Wrong owner")
			assert(Service.Damage(enemy, own.generation, other, hp, now) == 0, "Stale hit")
			for _, amount in { -1, 0, 0 / 0, math.huge, "1" } do
				assert(Service.Damage(enemy, enemy.generation, other, amount, now) == 0, "Invalid amount")
			end
			assert(enemy.hp == hp, "Unexpected damage")
			checked += 1
		end
		return checked
	elseif command == "force" then
		-- Force only the choice of the next move; the cast still runs through the normal path.
		local enemy = byId[args[1]]
		if enemy and Roster.Moves[args[2]] then
			enemy.forcedMove = args[2]
			enemy.readyAt = 0
			return true
		end
		return false
	elseif command == "phantom" then
		-- ("phantom", key, model | nil): register or remove a dummy avatar for hit/target fixtures.
		local key, model = args[1], args[2]
		if model then
			local existing = phantoms[key]
			phantomSerial += if existing then 0 else 1
			local handle = if existing then existing.handle else { UserId = -(1000 + phantomSerial), Name = key, Phantom = true }
			handle.Character = model
			phantoms[key] = { model = model, handle = handle }
			return handle.UserId
		elseif phantoms[key] then
			removeSession(phantoms[key].handle)
			phantoms[key] = nil
		end
		return true
	elseif command == "freeze" then
		-- ("freeze", id, bool): park an actor in place so a fixture can isolate one caster.
		local enemy = byId[args[1]]
		if enemy then
			enemy.frozen = args[2] == true or nil
			if enemy.frozen then
				reset(enemy, false)
			end
			return true
		end
		return false
	elseif command == "log" then
		return castLog
	elseif command == "clearLog" then
		table.clear(castLog)
		return true
	elseif command == "list" then
		local out = {}
		for _, enemy in byId do
			table.insert(out, {
				id = enemy.id,
				generation = enemy.generation,
				template = enemy.def.key,
				hp = enemy.hp,
				maxHp = enemy.maxHp,
				state = enemy.state,
				position = enemy.root.Position,
				castCount = enemy.castCount,
			})
		end
		return out
	elseif command == "zones" then
		local out = {}
		for _, zone in (if session then session.zones else {}) do
			out[zone.key] = { awake = zone.awake, actors = #zone.enemies + (if zone.field then #zone.field.enemies else 0) }
		end
		return out
	elseif command == "defeat" then
		local enemy = byId[args[1]]
		if enemy and enemy.hp > 0 then
			return Service.Damage(enemy, enemy.generation, args[2], enemy.hp, Workspace:GetServerTimeNow())
		end
	elseif command == "respawnNow" then
		local enemy = byId[args[1]]
		if enemy and enemy.respawnAt then
			enemy.koAt = nil
			enemy.respawnAt = Workspace:GetServerTimeNow()
			return true
		end
	elseif command == "reset" then
		local enemy = byId[args[1]]
		if enemy then
			reset(enemy, true)
			return true
		end
	elseif command == "place" then
		-- ("place", id, floorPoint, look?): park an actor on an exact floor point for footprint edge fixtures.
		local enemy = byId[args[1]]
		if enemy and typeof(args[2]) == "Vector3" then
			local floor = Geometry.Floor(args[2] + Vector3.yAxis * 3, Geometry.SolidParams())
			local look = horizontal(if typeof(args[3]) == "Vector3" then args[3] else enemy.root.CFrame.LookVector)
			look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
			enemy.root.CFrame = CFrame.lookAlong(floor + Vector3.yAxis * enemy.rootHeight, look)
			enemy.root.AssemblyLinearVelocity = Vector3.zero
			return enemy.root.Position
		end
		return nil
	elseif command == "status" then
		local enemy = byId[args[1]]
		return enemy and Service.StatusOf(enemy)
	elseif command == "enemy" then
		local enemy = byId[args[1]]
		return enemy
			and {
				id = enemy.id,
				generation = enemy.generation,
				hp = enemy.hp,
				state = enemy.state,
				seq = enemy.seq,
				cast = enemy.cast and enemy.cast.move.key,
				castCount = enemy.castCount,
				readyAt = enemy.readyAt,
			}
	end
	return nil
end

return Service
