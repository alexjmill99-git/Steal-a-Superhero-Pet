-- World 1 encounter service: ten zones of dressed R6 actors, guardians, casts, HP and rewards.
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

local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Shapes = require(ReplicatedStorage.Shared.Enemies.Shapes)
local Geometry = require(script.Parent.BatCombatGeometry)
local Warnings = require(script.Parent.EnemyWarnings)
local PetRoles = require(script.Parent.PetRoleManager)

local Service = {}
local isStudio = RunService:IsStudio()
local instanceId = HttpService:GenerateGUID(false)
local rewards
local enemies, byId = {}, {}
local zones = {} -- runtime zone records keyed by zone key
local zoneList = {}
local actorRoot, warningRoot, fxRemote, templateFolder
local rigs
local castLog = {}
local phantoms = {} -- Studio-only fixture avatars: key -> {model, handle}
local phantomSerial = 0

local ENEMY_GROUP, AVATAR_GROUP = "EnemyRig", "PlayerAvatar"
local KO_TIME = 1.25 -- grounded K.O. before the costume hides
local FX_AUDIENCE = 220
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
	for item, base in enemy.appearance do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.Transparency = if visible then base else 1
		end
	end
	enemy.hull.CanQuery = visible and enemy.hp > 0
end

local function audience(position)
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = Service.Character(player)
		local character = player.Character
		local at = root and root.Position or (character and character:GetPivot().Position)
		if at and (at - position).Magnitude <= FX_AUDIENCE then
			table.insert(list, player)
		end
	end
	return list
end

local function broadcast(enemy, kind, payload)
	for _, player in audience(enemy.root.Position) do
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
	if cast.visual then
		cast.visual.folder:Destroy()
	end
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

-- ── Life cycle ─────────────────────────────────────────────────────────────────────────────────

local function reset(enemy, newLife, now)
	cancelCast(enemy, "reset")
	clearStatus(enemy)
	now = now or Workspace:GetServerTimeNow()
	enemy.target = nil
	enemy.model:SetAttribute("EnemyTargetUserId", nil)
	enemy.readyAt = 0
	enemy.castCount = 0
	enemy.contributors = {}
	enemy.returnStartedAt = nil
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
		enemy.generation += 1
		enemy.model:SetAttribute("EnemyGeneration", enemy.generation)
	end
	setVisible(enemy, true)
	setState(enemy, "Idle", now)
	if enemy.challenge then
		enemy.challenge.Enabled = false
	end
	setAnchored(enemy, not enemy.zone.awake)
end

local function measureRig(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local ground = root and root:FindFirstChild("GroundFX")
	if ground and ground:IsA("Attachment") then
		return -ground.Position.Y
	end
	-- Fallback: R6 hips sit 3 studs over the soles at scale 1.
	local _, size = model:GetBoundingBox()
	return size.Y * 0.6
end

local function template(key)
	local cached = templateFolder:FindFirstChild(key)
	if cached then
		return cached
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

local function spawnActor(zone, slot)
	local t = Roster.Templates[slot.templateKey]
	assert(t, "unknown enemy template " .. tostring(slot.templateKey))
	local model = template(slot.templateKey):Clone()
	model.Name = t.displayName
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hull = model:FindFirstChild("EnemyQueryHull", true)
	assert(root and humanoid and hull, slot.templateKey .. " rig is missing HRP/Humanoid/EnemyQueryHull")
	model.PrimaryPart = root
	prepareCollision(model)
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
	local appearance = {}
	for _, item in model:GetDescendants() do
		if (item:IsA("BasePart") and item ~= hull) or item:IsA("Decal") then
			appearance[item] = item:GetAttribute("EnemyBaseTransparency") or item.Transparency
		end
	end
	hull.Transparency = 1
	local pocket = slot.pocket and zone.def.field.pockets[slot.pocket]
	local enemy = {
		id = slot.id,
		zone = zone,
		zoneKey = zone.key,
		def = t,
		model = model,
		root = root,
		humanoid = humanoid,
		hull = hull,
		appearance = appearance,
		pocket = slot.pocket,
		slotIndex = slot.index,
		guardian = t.guardian,
		home = slot.cframe,
		anchors = slot.anchors,
		rootHeight = measureRig(model),
		level = if t.guardian then zone.def.guardian.level else pocket.level,
		maxHp = if t.guardian then zone.def.guardian.hp else pocket.hp,
		speed = if t.guardian then zone.def.guardian.speed else zone.def.field.speed,
		aggro = if t.guardian then math.max(42, zone.def.guardian.markRange + 8) else zone.def.field.aggro,
		leash = zone.def.field.leash,
		respawnDelay = if t.guardian then zone.def.guardian.respawn else zone.def.field.respawn,
		markRange = if t.guardian then zone.def.guardian.markRange else math.min(zone.def.field.markRange, zone.def.field.aggro),
		generation = 0,
		seq = 0,
		castCount = 0,
		-- Fan pocket-mates around the target instead of stacking on one approach line.
		spread = math.rad(((((slot.index or 1) * 137) % 100) - 50) * 1.1),
		strafeSign = if (slot.index or 1) % 2 == 0 then 1 else -1,
		contributors = {},
		state = nil,
	}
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
	model.Parent = zone.actorFolder
	reset(enemy, true)
	CollectionService:AddTag(model, "BatEnemy")
	table.insert(enemies, enemy)
	byId[enemy.id] = enemy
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
		enemies = {},
		awake = false,
		fieldVacantAt = nil,
		courtVacantAt = nil,
	}
	zone.actorFolder = Instance.new("Folder")
	zone.actorFolder.Name = def.key
	zone.actorFolder.Parent = actorRoot
	court:SetAttribute("BatLiveEncounter", true)
	zones[def.key] = zone
	table.insert(zoneList, zone)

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
			for _, slot in pocketSlots(zone, index, pocket) do
				spawnActor(zone, slot)
			end
		end
	end

	local preview = court:FindFirstChild("EncounterPreview")
	local mark = court:FindFirstChild("GuardianMark")
	local markPosition = if mark then mark:GetPivot().Position else courtFloor.Position
	if preview then
		preview:Destroy()
	end
	local guardian = spawnActor(zone, {
		id = Roster.SlotId(def.key),
		index = 1,
		templateKey = def.guardian.template,
		-- Face −Z, toward the court entrance.
		cframe = floorCFrame(markPosition, Vector3.new(0, 0, -1)),
		anchors = {},
	})
	zone.guardian = guardian
	local challenge = Instance.new("ProximityPrompt")
	challenge.ActionText = "Challenge"
	challenge.ObjectText = guardian.def.displayName
	challenge.MaxActivationDistance = 12
	challenge.RequiresLineOfSight = false
	challenge.Enabled = false
	local anchor = Instance.new("Part")
	anchor.Name = "ChallengeAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(markPosition + Vector3.yAxis * 3)
	anchor.Parent = zone.actorFolder
	challenge.Parent = anchor
	guardian.challenge = challenge
	challenge.Triggered:Connect(function(player)
		local root = Service.Character(player)
		if
			guardian.hp <= 0
			and challenge.Enabled
			and root
			and eligible(guardian, root.Position)
			and (root.Position - anchor.Position).Magnitude <= challenge.MaxActivationDistance + 2
			and not (guardian.lastContributors and guardian.lastContributors[player])
		then
			reset(guardian, true)
		end
	end)
	return zone
end

-- ── Damage from players and pets ───────────────────────────────────────────────────────────────

-- CreditKill is idempotent per (player, rewardId) and returns false while a profile is loading
-- or saving, so retry briefly instead of dropping the kill.
local function creditWithRetry(player, grant)
	for _ = 1, 6 do
		if player.Parent ~= Players then
			return
		end
		local ok, credited = pcall(rewards.CreditKill, player, grant)
		if ok and credited then
			return
		end
		task.wait(1.5)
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
			if rewards then
				task.spawn(creditWithRetry, player, {
					rewardId = rewardId,
					zoneKey = enemy.zoneKey,
					zoneIndex = enemy.zone.def.index,
					pocket = enemy.pocket,
					guardian = enemy.guardian,
					guardianId = if enemy.guardian then enemy.zone.def.guardianId else nil,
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
	if isStudio then
		table.insert(castLog, { kind = "Defeated", enemyId = enemy.id, generation = generation, at = now, credited = (function()
			local ids = {}
			for player in credited do
				table.insert(ids, player.UserId)
			end
			return ids
		end)() })
	end
	enemy.lastContributors = credited
	enemy.contributors = {}
end

function Service.Damage(enemy, generation, owner, amount, now)
	if enemy.generation ~= generation or enemy.hp <= 0 or enemy.respawnAt then
		return 0
	end
	local removed = math.min(enemy.hp, amount)
	if removed <= 0 then
		return 0
	end
	if owner then
		local record = enemy.contributors[owner]
		enemy.contributors[owner] = { lastAt = now, damage = (if record then record.damage else 0) + removed }
	end
	setHealth(enemy, enemy.hp - removed)
	if enemy.hp <= 0 then
		defeat(enemy, generation, now)
	end
	return removed
end

function Service.Candidates(zone, generations)
	local candidates = {}
	local record = zone and zones[zone]
	if record then
		for _, enemy in record.enemies do
			if
				enemy.hp > 0
				and not enemy.respawnAt
				and enemy.model.Parent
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

local function buildFootprints(enemy, move, targetPos, params)
	local casterFloor = Geometry.Floor(enemy.root.Position, params) + Vector3.yAxis * 0.16
	local targetFloor = Geometry.Floor(targetPos, params) + Vector3.yAxis * 0.16
	local direction = Geometry.Facing(targetPos - enemy.root.Position, enemy.root.CFrame.LookVector)
	local resolved = Shapes.Resolve(move.parts, casterFloor, targetFloor, direction)
	-- Keep the original part index if clipping removes an earlier section of the cast.
	local clipped = table.create(#resolved)
	for _, footprint in resolved do
		local part = move.parts[footprint.index]
		if part.kind == "lane" and part.anchor ~= "target" then
			local start = part.start or 0
			local origin = footprint.origin - direction * start
			local available = laneClip(enemy, origin, direction, start + part.length, params)
			footprint.length = math.clamp(available - start, 0, part.length)
			if footprint.length > 0.5 then
				table.insert(clipped, footprint)
			end
		else
			table.insert(clipped, footprint)
		end
	end
	if #clipped == 0 then
		return nil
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
	local footprints, direction, casterFloor = buildFootprints(enemy, move, target.root.Position, params)
	if not footprints then
		return false
	end
	if not fits(enemy, footprints) then
		local fallback = lead(enemy)
		if fallback and fallback ~= move then
			move = fallback
			footprints, direction, casterFloor = buildFootprints(enemy, move, target.root.Position, params)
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
	cast.visual = Warnings.Add(warningRoot, footprints, now, impactAt, {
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
	enemy.settleUntil = endAt + (if enemy.guardian then SETTLE_GUARDIAN else SETTLE_FIELD)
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

local function hitCompanions(enemy, cast, player, footprint, now)
	local hit = cast.petHit[player]
	for _, species in PetRoles.GetCombatTeam(player) do
		local frame = player:GetAttribute("PetFrame" .. species)
		if frame and not (hit and hit[species]) and eligible(enemy, frame.Position) and Shapes.Contains(footprint, frame.Position)
			and not abilityImmune(player, "PetImmuneUntil" .. species, now, cast, species)
		then
			local damage = cast.move.damage[enemy.pocket or 1] or cast.move.damage[1]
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
					cast.hit[player] = true
					local before = avatar.humanoid.Health
					local damage = cast.move.damage[enemy.pocket or 1] or cast.move.damage[1]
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
	local done = cast.visual and cast.visual.byBeat[beat]
	for _, folder in done or {} do
		folder:Destroy()
	end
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
		if cast.visual then
			cast.visual.folder:Destroy()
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
		elseif enemy.challenge and not enemy.challenge.Enabled and now - (enemy.respawnAt - enemy.respawnDelay) >= Roster.CHALLENGE_AFTER then
			enemy.challenge.Enabled = true
		end
		return
	end

	-- Safety: a rig knocked off the floor returns home.
	if enemy.root.Position.Y < enemy.home.Position.Y - 20 then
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
			enemy.target = nil
			enemy.model:SetAttribute("EnemyTargetUserId", nil)
			target = nil
		else
			-- Leash cancels unresolved beats (phases/11 cast contract item 4), then the actor returns.
			startReturn(enemy, now)
			return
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
			else
				stop(enemy)
				if enemy.state ~= "Recover" then
					setState(enemy, "Idle", now)
				end
			end
			return
		end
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
	local hold = if enemy.guardian then math.min(GUARDIAN_HOLD, attackRange - 0.4) else math.min(3.5, castRange - 0.4)
	if range > hold + 0.5 then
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
	return enemy and enemy.generation == generation and enemy.hp > 0 and not enemy.respawnAt and not enemy.koAt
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
	if cast.visual then
		for _, part in cast.visual.folder:GetDescendants() do
			local endsAt = part:GetAttribute("WarningEndsAt")
			if type(endsAt) == "number" then
				part:SetAttribute("WarningEndsAt", endsAt + seconds)
			end
		end
	end
	if cast.log then
		cast.log.impactAt = cast.impactAt
		cast.log.endAt = cast.endAt
		cast.log.delayed = (cast.log.delayed or 0) + seconds
	end
	return seconds
end

function Service.ById(id)
	return byId[id]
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

stepEnemies = function(now, dt, params)
	if #enemies == 0 then
		return
	end
	local avatars = {}
	local occupancy = {}
	for _, player in Players:GetPlayers() do
		local root, humanoid = Service.Character(player)
		if root then
			avatars[player] = { root = root, humanoid = humanoid, player = player }
			for _, zone in zoneList do
				local inField = contains(zone.fieldFloor, root.Position)
				local inCourt = contains(zone.courtFloor, root.Position)
				if inField or inCourt then
					local o = occupancy[zone] or {}
					o.field = o.field or inField
					o.court = o.court or inCourt
					occupancy[zone] = o
				end
			end
		end
	end
	if isStudio then
		-- Studio fixture avatars (dummy rigs) take part in targeting and hit tests like players.
		for key, phantom in phantoms do
			local root = phantom.model:FindFirstChild("HumanoidRootPart")
			local humanoid = phantom.model:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 and phantom.model.Parent then
				avatars[phantom.handle] = { root = root, humanoid = humanoid, player = phantom.handle }
				for _, zone in zoneList do
					if contains(zone.fieldFloor, root.Position) or contains(zone.courtFloor, root.Position) then
						local o = occupancy[zone] or {}
						o.field = o.field or contains(zone.fieldFloor, root.Position)
						o.court = o.court or contains(zone.courtFloor, root.Position)
						occupancy[zone] = o
					end
				end
			elseif not phantom.model.Parent then
				phantoms[key] = nil
			end
		end
	end
	for _, zone in zoneList do
		local o = occupancy[zone]
		local occupied = o ~= nil
		zone.fieldVacantAt = if occupied then nil else zone.fieldVacantAt or now
		zone.courtVacantAt = if o and o.court then nil else zone.courtVacantAt or now
		local fieldAsleep = zone.fieldVacantAt and now - zone.fieldVacantAt >= Roster.EMPTY_FIELD_RESET
		if occupied and not zone.awake then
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
			elseif enemy.frozen then
				stop(enemy)
			elseif zone.awake or enemy.respawnAt or enemy.koAt then
				tickEnemy(enemy, avatars, now, params, dt)
			end
		end
	end
end

-- ── Init ───────────────────────────────────────────────────────────────────────────────────────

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
	templateFolder = ServerStorage:FindFirstChild("EnemyTemplates") or Instance.new("Folder")
	templateFolder.Name = "EnemyTemplates"
	templateFolder.Parent = ServerStorage
	actorRoot = Workspace:FindFirstChild("EnemyActors") or Instance.new("Folder")
	actorRoot.Name = "EnemyActors"
	actorRoot.Parent = Workspace
	warningRoot = Workspace:FindFirstChild("EnemyWarnings") or Instance.new("Folder")
	warningRoot.Name = "EnemyWarnings"
	warningRoot.Parent = Workspace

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
	for _, def in Roster.Zones do
		local ok, err = pcall(setupZone, def, regions)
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
	local enemy = byId[id]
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
	if command == "force" then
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
			phantoms[key] = { model = model, handle = handle }
			return handle.UserId
		else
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
		for _, enemy in enemies do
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
		for _, zone in zoneList do
			out[zone.key] = { awake = zone.awake, actors = #zone.enemies }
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
