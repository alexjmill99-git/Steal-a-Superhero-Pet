local CollectionService = game:GetService("CollectionService")
local Settings = require(script.Parent.Parent.feedback.Settings)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VRService = game:GetService("VRService")

local G = require(script.Parent.EchowingGeometry)
local Score = require(script.Parent.EchowingScore)
local Audio = require(script.Parent.EchowingAudio)
local Pets = require(script.Parent.PetController)
local Combat = require(script.Parent.BatCombatController)
local Vfx = require(script.Parent.VfxPlayer)
local Targeting = require(ReplicatedStorage.Shared.BatTargeting)

local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local GroundEffects = require(script.Parent.GroundStarterEffects)
local RosterEffects = require(script.Parent.RosterPetEffects)
local RosterNiagara = require(script.Parent.RosterNiagaraPlayer)
-- Pet ability overhaul: the shared spectacle stack for migrated casts only (AbilityOverhaul gate).
local CastDirector = require(script.Parent.CastDirector)
local Effects = {}
local State = {}
State.__index = State
local active = {}
local predictions = {} -- request sequence -> predicted state (owner only)
local flashes = {} -- enemy model -> { highlight, start, crit }
local started = false
local FLASH_TIME = 0.10
local UP = Vector3.yAxis
local lifetime = { 0.52, 0.95, 0.7, 2.75, 1.15 } -- tails shown off longer (owner): R rain to ~2.6s
local releaseDelay = { 0.10, 0.60, 0.10, 0.30, 0.52 }
local fallbackOffsets = {
	Hand = CFrame.new(0.85, 0.30, -0.80),
	CastOrigin = CFrame.new(-1.95, 0.98, 0.12),
	ReceiverL = CFrame.new(-2.16, 1.42, 0.15),
	ReceiverR = CFrame.new(-1.63, 1.42, 0.15),
}

local function horizontal(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

local function oriented(position, direction)
	if direction.Magnitude < 0.001 then
		direction = -Vector3.zAxis
	end
	return CFrame.lookAlong(position, direction, if math.abs(direction.Unit.Y) > 0.97 then Vector3.xAxis else UP)
end

local function ownerCharacter(ownerId)
	local player = Players:GetPlayerByUserId(ownerId)
	return player and player.Character
end

local function rayParams()
	local params = RaycastParams.new()
	local ignore = { G.Root() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function newState(payload)
	local random = Random.new(payload.seed or 0)
	local scatter = table.create(24)
	for index = 1, 24 do
		scatter[index] = {
			angle = (index - 1) / 24 * math.pi * 4 + random:NextNumber(-0.20, 0.20),
			speed = random:NextNumber(0.61, 1.22),
			height = random:NextNumber(0.12, 1.04),
			size = random:NextNumber(0.10, 0.26),
			life = random:NextNumber(0.59, 1),
		}
	end
	return setmetatable({
		accept = payload,
		parts = {},
		cache = {},
		sockets = {},
		fallbackSockets = {},
		sounded = {},
		audio = {},
		frame = 0,
		scatter = scatter,
		warnings = {},
		params = rayParams(),
		vfx = {},
		once = {},
	}, State)
end

-- Position and direction along the cast's flight after `travel` studs. With a target the path
-- homes on that enemy's current hull centre at the same turn limit as the server, so the drawn
-- curve matches the server's (BatTargeting.HomingStep). The path is extended incrementally.
function State:launchPoint()
	return (if self.accept.actor == "Bat" then self.launchPet else self.launchHand) or self.release.origin
end

function State:flightFromSocket(travel)
	local pos, heading = self:flight(travel)
	local u = math.clamp(travel / (self.release.speed * 0.13), 0, 1)
	return pos + (self:launchPoint() - self.release.origin) * (1 - u * u * (3 - 2 * u)), heading
end

function State:flight(travel)
	local r = self.release
	local path = self.path
	if not path then
		path = { position = r.origin, direction = r.direction, traveled = 0, points = { { 0, r.origin, r.direction } } }
		self.path = path
	end
	if travel <= path.traveled then
		local points = path.points
		for index = #points, 1, -1 do
			local row = points[index]
			if row[1] <= travel then
				return row[2] + row[3] * (travel - row[1]), row[3]
			end
		end
		return r.origin + r.direction * travel, r.direction
	end
	local piece = math.max(1, (r.speed or 60) / 30)
	-- A corridor (F) travels straight; projectiles home on the locked target.
	local hull = if r.lane then nil else select(2, Combat.FindEnemy(r.targetId))
	while path.traveled < travel - 1e-4 do
		local length = math.min(piece, travel - path.traveled)
		path.position, path.direction = Targeting.HomingStep(
			path.position,
			path.direction,
			if hull then hull.Position else nil,
			length,
			length / math.max(1, r.speed or 60)
		)
		path.traveled += length
		table.insert(path.points, { path.traveled, path.position, path.direction })
	end
	return path.position, path.direction
end

-- Play an authored effect once per key for this cast. Handles are stopped when the cast clears.
function State:play(key, name, cframe, options)
	if self.once[key] then
		return self.vfx[key]
	end
	self.once[key] = true
	options = options or {}
	options.quality = options.quality or self.quality or 3
	local handle = Vfx.Play(name, cframe, options)
	self.vfx[key] = handle
	return handle
end

function State:socket(name)
	if self.accept.solo and self.accept.actor == "Bat" and name == "Hand" then
		name = "CastOrigin"
	end
	local cached = self.sockets[name]
	if cached then
		return cached
	end
	local accepted = self.accept
	local fixed = accepted.socketFrames and accepted.socketFrames[name]
	local posed = fixed or Pets.GetSocket(accepted.ownerId, name, "S02")
	if not posed and name == "Hand" then
		local character = ownerCharacter(accepted.ownerId)
		local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
		if hand and hand:IsA("BasePart") then
			posed = hand.CFrame * CFrame.new(0, -math.min(0.72, hand.Size.Y * 0.42), 0)
		end
	end
	if posed then
		self.fallbackSockets[name] = posed
	end
	local fallback = oriented(accepted.origin, accepted.aim - accepted.origin)
	local originSocket = if accepted.actor == "Bat" then "CastOrigin" else "Hand"
	cached = posed
		or self.fallbackSockets[name]
		or (
			if name == originSocket
				then fallback
				else fallback * fallbackOffsets[originSocket]:Inverse() * fallbackOffsets[name]
		)
	self.sockets[name] = cached
	return cached
end

function State:floor(key, point, forward, depth)
	if self.cache[key] ~= nil then
		return self.cache[key] or nil
	end
	local result = workspace:Raycast(point + UP * 0.38, -UP * (depth + 0.38), self.params)
	local frame
	if result and result.Normal.Y > 0.30 then
		local normal = result.Normal
		local projected = forward - normal * forward:Dot(normal)
		if projected.Magnitude < 0.001 then
			projected = normal:Cross(Vector3.xAxis)
		end
		frame = CFrame.lookAlong(result.Position + 0.06 * normal, projected, normal)
	end
	self.cache[key] = frame or false
	return frame
end

function State:clip(key, frame, range, from, to, count, shift)
	local cached = self.cache[key]
	if cached then
		return cached
	end
	local values = table.create(count + 1)
	local length = to - from
	local safePoint = frame.Position + frame.UpVector * 0.10
	for index = 0, count do
		local a = from + length * (index / count)
		local direction = frame:VectorToWorldSpace(Vector3.new(math.sin(a), 0, -math.cos(a)))
		local result = workspace:Raycast(safePoint, direction * (range + 0.42), self.params)
		values[index + 1] = if result then math.max(0, result.Distance - 0.16 - shift) else range + 0.65
	end
	cached = function(angle)
		if length >= math.pi * 2 - 0.01 then
			angle = (angle - from) % (math.pi * 2) + from
		end
		local sample = math.clamp((angle - from) / length, 0, 1) * count
		local index = math.floor(sample) + 1
		return math.min(values[index], values[index + 1] or math.huge)
	end
	self.cache[key] = cached
	return cached
end

function State:pathLimit(key, start, crest, terminal)
	if self.cache[key] ~= nil then
		return self.cache[key]
	end
	local previous = start
	for index = 1, 10 do
		local t = index / 10
		local nextPoint = start * (1 - t) ^ 2 + crest * (2 * t * (1 - t)) + terminal * t ^ 2
		local result = workspace:Raycast(previous, nextPoint - previous, self.params)
		if result then
			local distance = (nextPoint - previous).Magnitude
			local segment = math.clamp((result.Distance - 0.10) / math.max(0.001, distance), 0, 1)
			local limit = ((index - 1) + segment) / 10
			self.cache[key] = limit
			return limit
		end
		previous = nextPoint
	end
	self.cache[key] = 1
	return 1
end

function State:floorVisible(point, width)
	for _, warning in self.warnings do
		local offset = horizontal(point - warning.origin)
		if math.abs(point.Y - warning.origin.Y) <= 2.7 then
			if warning.radius and offset.Magnitude <= warning.radius + width then
				return false
			end
			if warning.direction and warning.length and warning.width then
				local depth = offset:Dot(warning.direction)
				local side = offset:Dot(warning.direction:Cross(UP))
				if
					depth >= -width
					and depth <= warning.length + width
					and math.abs(side) <= warning.width / 2 + width
				then
					return false
				end
			end
		end
	end
	return true
end

local function warningsAt(now)
	local activeWarnings = {}
	for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
		local endsAt = part:GetAttribute("WarningEndsAt")
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (not endsAt or endsAt >= now) then
			local direction = part:GetAttribute("WarningDirection")
			direction = direction and horizontal(direction)
			table.insert(activeWarnings, {
				origin = part:GetAttribute("WarningOrigin") or part.Position,
				radius = part:GetAttribute("WarningRadius"),
				direction = if direction and direction.Magnitude > 0.001 then direction.Unit else nil,
				length = part:GetAttribute("WarningLength"),
				width = part:GetAttribute("WarningWidth"),
			})
		end
	end
	return activeWarnings
end

local function accept(payload)
	if payload.replay or active[payload.castId] then
		return
	end
	local predicted = payload.sequence and predictions[payload.sequence]
	if predicted and predicted.accept.token == payload.token and predicted.accept.slot == payload.slot then
		-- Adopt the server clock for the rest of a locally predicted wind-up.
		predictions[payload.sequence] = nil
		active[predicted.key] = nil
		predicted.key = payload.castId
		Pets.AdoptPose(payload.ownerId, predicted.accept.acceptedAt, payload.acceptedAt, payload.releaseAt, payload.aim, payload.targetId)
		predicted.accept = payload
		active[payload.castId] = predicted
		return
	end
	local s = newState(payload)
	s.key = payload.castId
	active[payload.castId] = s
	if workspace:GetServerTimeNow() < payload.releaseAt + 0.24 then
		Pets.Pose(
			payload.ownerId,
			payload.action,
			payload.acceptedAt,
			payload.releaseAt,
			payload.actor,
			payload.aim,
			payload.solo,
			payload.targetId
		)
	end
end

-- Owner prediction: start the wind-up pose, hand trail and anticipation layer on input.
-- Damage numbers, enemy reactions and impact layers never start here.
local function predict(prediction)
	local key = "predicted:" .. prediction.sequence
	local s = newState(prediction)
	s.key = key
	active[key] = s
	predictions[prediction.sequence] = s
	Pets.Pose(
		prediction.ownerId,
		prediction.action,
		prediction.acceptedAt,
		prediction.releaseAt,
		prediction.actor,
		prediction.aim,
		prediction.solo,
		prediction.targetId
	)
end

local function setRelease(s, payload)
	s.release = payload
	s.launchHand, s.launchPet = nil, nil
end

local function prepareLaunch(s)
	local payload = s.release
	if not payload or s.launchHand then
		return
	end
	local muzzle = s:socket("Hand").Position
	local pet = if s.accept.solo then muzzle else s:socket("CastOrigin").Position
	local deltas = { muzzle - payload.origin, pet - payload.origin }
	local sockets = { muzzle, pet }
	for index, delta in deltas do
		-- An oversized Echowing's posed emitter can extend beyond the server's body proxy.
		local usePosed = delta.Magnitude <= 5 or workspace:GetServerTimeNow() - payload.releaseAt < 0.14
		local result = if delta.Magnitude > 0.05 and usePosed
			then workspace:Raycast(payload.origin, delta, s.params)
			else nil
		if result then
			sockets[index] = result.Position - delta.Unit * 0.12
		elseif not usePosed then
			sockets[index] = payload.origin
		end
	end
	s.launchHand, s.launchPet = table.unpack(sockets)
end

local function defaultAcceptance(payload, clock)
	local releaseAt = payload.releaseAt or clock
	return {
		castId = payload.castId,
		ownerId = payload.ownerId,
		slot = payload.slot,
		action = payload.action,
		solo = payload.solo,
		actor = payload.actor,
		acceptedAt = releaseAt - releaseDelay[payload.slot],
		releaseAt = releaseAt,
		origin = payload.origin,
		aim = payload.origin + payload.direction * 8,
		seed = math.floor(releaseAt * 1000) % 2147483647,
	}
end

local function release(payload)
	local s = active[payload.castId]
	if not s then
		s = newState(defaultAcceptance(payload, workspace:GetServerTimeNow()))
		active[payload.castId] = s
	end
	setRelease(s, payload)
end

local function clear(s)
	G.Clear(s)
	Audio.Clear(s)
	for _, handle in s.vfx do
		handle:Stop()
	end
	table.clear(s.vfx)
end

local function cancelPrediction(sequence)
	local s = predictions[sequence]
	if not s then
		return
	end
	predictions[sequence] = nil
	active[s.key] = nil
	Pets.CancelPose(s.accept.ownerId, s.accept.acceptedAt)
	clear(s)
end

-- Enemy hit reaction, driven only by CastResolved targets: a Highlight flash on the enemy
-- (white fill at 0.35 transparency, to aqua, to gone over 0.10 s). The enemy's own red AttackTell
-- is never suppressed: while it is enabled the flash is skipped and the sparks carry the hit.
local function flashEnemy(model, crit)
	local tell = model:FindFirstChild("AttackTell")
	if tell and tell:IsA("Highlight") and tell.Enabled then
		return
	end
	local entry = flashes[model]
	if not entry then
		local highlight = Instance.new("Highlight")
		highlight.Name = "BatHitFlash"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineTransparency = 1
		highlight.FillTransparency = 1
		highlight.Enabled = false
		highlight.Adornee = model:FindFirstChildWhichIsA("MeshPart", true) or model
		highlight.Parent = model
		entry = { highlight = highlight }
		flashes[model] = entry
	end
	entry.start = os.clock()
	entry.crit = crit
	entry.highlight.Enabled = true
end

local function updateFlashes()
	local clock = os.clock()
	for model, entry in flashes do
		local highlight = entry.highlight
		if not highlight.Parent or not model.Parent then
			flashes[model] = nil
		elseif highlight.Enabled then
			local tell = model:FindFirstChild("AttackTell")
			local t = (clock - entry.start) / FLASH_TIME
			if t >= 1 or (tell and tell:IsA("Highlight") and tell.Enabled) then
				highlight.Enabled = false
			else
				local tint = if entry.crit then Color3.fromRGB(255, 236, 170) else G.Aqua
				highlight.FillColor = Color3.new(1, 1, 1):Lerp(tint, math.clamp(t * 1.6, 0, 1))
				highlight.FillTransparency = 0.35 + 0.65 * t ^ 1.5
			end
		end
	end
end

local function react(s, localOwner)
	local hit = s.hit
	if s.once.reacted or not hit or hit.outcome == "canceled" or hit.hitsAlreadyShown then
		return
	end
	s.once.reacted = true
	local slot = hit.slot
	-- A confirmed contact can arrive between rendered frames. Play its one-shot
	-- on this frame while the 160 ms contact is current.
	local contactAt = workspace:GetServerTimeNow()
	local contactCurrent = contactAt - hit.resolvedAt < 0.16
	local direction = (s.release and s.release.direction) or hit.direction or -Vector3.zAxis
	for index, target in hit.targets do
		local model = Combat.FindEnemy(target.enemyId)
		if model then
			flashEnemy(model, target.crit)
		end
		-- F draws its own needle impact; the other moves share the HitSpark accent.
		if contactCurrent and slot ~= 3 and target.hitPoint and index <= (if s.quality == 3 then 6 else 3) then
			local facing = if slot == 1 or slot == 4
				then Vector3.new(target.hitPoint.X - hit.origin.X, 0, target.hitPoint.Z - hit.origin.Z)
				else direction
			if facing.Magnitude < 0.01 then
				facing = direction
			end
			s:play("hitSpark" .. index, "HitSpark", CFrame.lookAlong(target.hitPoint, facing.Unit), {
				at = contactAt,
				scale = if slot == 1 then 0.9 else 1.1,
			})
		end
	end
	if localOwner and s.accept.actor == "Player" and #hit.targets > 0 and not s.reduced then
		if slot == 1 or slot == 3 then
			Combat.HitStop(0.05, 0.15)
		elseif slot == 2 or slot == 5 then
			Combat.HitStop(if slot == 5 then 0.065 else 0.045, 0.30)
		end
	end
end

local function lanePulse(payload)
	local s = active[payload.castId]
	if not s or not s.release then
		return
	end
	s.laneContacts = s.laneContacts or {}
	for _, target in payload.targets do
		local model = Combat.FindEnemy(target.enemyId)
		if model and model:GetAttribute("EnemyGeneration") == target.generation then
			flashEnemy(model, target.crit)
		end
	end
	table.insert(s.laneContacts, payload)
	if #s.laneContacts == 1 and s.localOwner and s.accept.actor == "Player" and not s.reduced then
		Combat.HitStop(0.05, 0.15)
	end
end

local function resolve(payload)
	local s = active[payload.castId]
	if payload.outcome == "canceled" then
		if s then
			clear(s)
			active[payload.castId] = nil
		end
		return
	end
	if not s then
		s = newState(defaultAcceptance(payload, (payload.resolvedAt or workspace:GetServerTimeNow()) - 1))
		active[payload.castId] = s
	end
	s.hit = payload
end

local function endAt(s)
	local slot = s.accept.slot
	if not s.release then
		return if s.hit then s.hit.resolvedAt + lifetime[slot] else s.accept.releaseAt + 1.12
	end
	if slot == 1 then
		return (s.release.impactAt or s.release.releaseAt) + lifetime[slot]
	elseif slot == 4 then
		return (s.release.impactAt or s.release.releaseAt) + lifetime[slot]
	end
	return if s.hit then s.hit.resolvedAt + lifetime[slot]
		else s.release.releaseAt + s.release.maxDistance / math.max(1, s.release.speed) + lifetime[slot]
end

local function qualityFor(s, location, localOwner, reduced)
	local distance = (
		location - (if s.hit then s.hit.point elseif s.release then s.release.origin else s.accept.origin)
	).Magnitude
	if not localOwner and distance > 160 then
		return 0, distance
	elseif distance > 95 and not localOwner then
		return 1, distance
	elseif distance > 45 or reduced then
		return 2, distance
	end
	return 3, distance
end

local previousCamera
local previousApplied
local previousOffset = Vector3.zero

local function cameraOffset(camera, movement)
	if camera == previousCamera and camera.CFrame == previousApplied then
		camera.CFrame -= previousOffset
	end
	if movement.Magnitude > 0 then
		camera.CFrame += movement
	end
	previousCamera, previousApplied, previousOffset = camera, camera.CFrame, movement
end

local function render(dt)
	local camera = workspace.CurrentCamera
	local owner = Players.LocalPlayer
	if not camera or not owner then
		return
	end
	updateFlashes()
	local location = camera.CFrame.Position
	local now = workspace:GetServerTimeNow()
	local reduced = Settings.Reduced()
	local qualityLimit = Settings.Quality()
	local graphics = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	local lowGraphics = graphics > 0 and graphics <= 4
	local priorities = {}
	for castId, s in active do
		if now >= endAt(s) then
			clear(s)
			active[castId] = nil
			if s.accept.predicted and predictions[s.accept.sequence] == s then
				predictions[s.accept.sequence] = nil
			end
		else
			local localOwner = s.accept.ownerId == owner.UserId
			local quality, distance = qualityFor(s, location, localOwner, reduced or lowGraphics)
			s.localOwner = localOwner
			if quality > 0 then
				table.insert(
					priorities,
					{ s = s, quality = quality, priority = distance - (if localOwner then 250 else 0) }
				)
			else
				clear(s)
			end
		end
	end
	if #priorities == 0 and previousOffset == Vector3.zero then
		return
	end
	table.sort(priorities, function(a, b)
		return a.priority < b.priority
	end)
	local warnings = warningsAt(now)
	local fullCount = 0
	local lightUsed = false
	local movement = Vector3.zero
	for _, item in priorities do
		local s, quality = item.s, math.min(item.quality, qualityLimit)
		if quality == 3 then
			fullCount += 1
			if fullCount > 2 then
				quality = 2
			end
		end
		local hit = s.hit
		local strongContact = hit
			and (hit.slot == 5 or hit.slot == 2)
			and hit.outcome ~= "air"
			and hit.outcome ~= "canceled"
		local impactAge = if hit then now - hit.resolvedAt else math.huge
		s.quality = quality
		s.secondary = if reduced then 0.50 elseif quality == 2 then 0.72 else 1
		s.reduced = reduced
		s.warnings = warnings
		local chargeTime = s.accept.releaseAt - now
		local charging = not s.release
			and (s.accept.slot == 2 or s.accept.slot == 5)
			and chargeTime > 0
			and chargeTime < 0.18
		s.canLight = not lightUsed
			and not reduced
			and quality == 3
			and s.localOwner
			and s.accept.actor == "Player"
			and ((strongContact and impactAge >= 0 and impactAge < 0.21) or charging)
		lightUsed = lightUsed or s.canLight
		if
			strongContact
			and s.localOwner
			and s.accept.actor == "Player"
			and not reduced
			and Settings.Get("SettingCameraShake")
			and not VRService.VREnabled
		then
			local heavy = hit.slot == 5
			local duration = if heavy then 0.17 else 0.12
			local t = math.clamp(impactAge / duration, 0, 1)
			local distance = (camera.CFrame.Position - hit.point).Magnitude
			local proximity = 1 - math.clamp((distance - 20) / 60, 0, 1)
			-- First lobe pushes away from contact, second lobe settles back into the shot.
			local direction = camera.CFrame.Position - hit.point
			if direction.Magnitude > 0.01 then
				local axis = (direction.Unit + camera.CFrame.UpVector * 0.24).Unit
				movement += axis * (if heavy then 0.27 else 0.17) * proximity * math.sin(t * 2 * math.pi) * (1 - t) ^ 2
			end
		end
		table.clear(s.sockets)
		prepareLaunch(s)
		-- The owner's casts run on the hit-stop clock; observers always see server time.
		local clock = if s.localOwner then now - Combat.GetHitLag() else now
		if hit and clock >= hit.resolvedAt then
			react(s, s.localOwner)
		end
		G.Begin(s)
		Score.Render(s, clock)
		G.Finish(s)
		if item.quality >= 2 then
			Audio.Update(s, now, dt)
		else
			Audio.Clear(s)
		end
	end
	if movement.Magnitude > 0.22 then
		movement = movement.Unit * 0.22
	end
	cameraOffset(camera, movement)
end

function Effects.RenderFixture(accepted, released, resolved, sampleTime, quality)
	local s = newState(accepted)
	if released then
		setRelease(s, released)
		prepareLaunch(s)
	end
	s.hit = resolved
	s.quality = quality or 3
	s.secondary = 1
	s.canLight = s.quality == 3 and s.localOwner and s.accept.actor == "Player"
	s.warnings = warningsAt(sampleTime)
	G.Begin(s)
	Score.Render(s, sampleTime)
	G.Finish(s)
	return function()
		clear(s)
	end
end

function Effects.Init() end

function Effects.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	Audio.Preload()
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("EchowingLocalCues"):Connect(Audio.Preload)
	end
	G.Warm()
	Vfx.Warm()
	RosterEffects.SetNiagara(RosterNiagara.Play)
	local localPlayer = Players.LocalPlayer
	local function warmKit()
		RosterNiagara.Warm(localPlayer:GetAttribute("BatKit"))
	end
	localPlayer:GetAttributeChangedSignal("BatKit"):Connect(warmKit)
	warmKit()
	for _, id in Starters.CombatOrder do
		if not table.find(Starters.Order, id) then
			local attribute = "PetTeamSlot" .. id
			local function warmTeamPet()
				if (localPlayer:GetAttribute(attribute) or 0) > 0 then
					RosterNiagara.Warm(id)
				end
			end
			localPlayer:GetAttributeChangedSignal(attribute):Connect(warmTeamPet)
			warmTeamPet()
		end
	end
	Combat.Predicted:Connect(function(payload)
		-- A manual cast of a migrated kit is drawn by the Cast Director from CastAccepted.
		if CastDirector.SkipsLegacyPrediction(payload) then
			return
		end
		local pet = Starters.ByAction[payload.action]
		if pet and not table.find(Starters.Order, pet.Id) then
			RosterEffects.Predict(payload, pet)
		elseif pet and pet.Id ~= "S02" then
			GroundEffects.Predict(payload)
		else
			predict(payload)
		end
	end)
	Combat.PredictionCanceled:Connect(cancelPrediction)
	Combat.PredictionCanceled:Connect(GroundEffects.CancelPrediction)
	Combat.PredictionCanceled:Connect(RosterEffects.CancelPrediction)
	local events = { CastAccepted = accept, CastReleased = release, CastPulse = lanePulse, CastResolved = resolve }
	remote.OnClientEvent:Connect(function(kind, payload)
		local pet = Starters.ByAction[payload.action]
		-- Pet ability overhaul: an event of a migrated cast (migrated = true or abilityKit) goes to the
		-- Cast Director only, whatever its action name; the roster and ground controllers' own hooks do
		-- the same. Every other event takes the unchanged path below.
		if CastDirector.IsMigrated(payload) then
			if pet and not table.find(Starters.Order, pet.Id) then
				RosterEffects.Event(kind, payload, pet)
			elseif pet and pet.Id ~= "S02" then
				GroundEffects.Event(kind, payload, pet)
			else
				CastDirector.Event(kind, payload, { speciesId = if pet then pet.Id else nil })
			end
			return
		end
		if pet and not table.find(Starters.Order, pet.Id) then
			RosterEffects.Event(kind, payload, pet)
			return
		elseif pet and pet.Id ~= "S02" then
			GroundEffects.Event(kind, payload, pet)
			return
		end
		local handler = events[kind]
		if handler then
			handler(payload)
		end
	end)
	RunService:BindToRenderStep("EchowingEffects", Enum.RenderPriority.Character.Value + 3, render)
end

return Effects
