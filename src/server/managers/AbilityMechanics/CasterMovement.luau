-- Real caster movement for migrated casts: Dash, Blink, Leap and Dive move the avatar on a manual cast
-- and the pet on an autonomous cast. The server plans and validates the end point against walls and
-- zone bounds before the cast is accepted, then drives the move on its own clock.
-- Design: pet-ability-overhaul.md ("Mechanics": caster movement is real).
--
-- Avatar: the server anchors the HumanoidRootPart for the move, writes its CFrame along the validated
-- path each Heartbeat and releases it at the end, so no client cooperation is needed. Pet: the server
-- pet record (CompanionMotion) is driven directly and PetFrame<id> republished; companion steering
-- resumes from the end point.
local Workspace = game:GetService("Workspace")

local Geometry = require(script.Parent.Parent.BatCombatGeometry)
local Enemies = require(script.Parent.Parent.EnemyService)

local Movement = {}

local UP = Vector3.yAxis
Movement.MIN_TRAVEL = 2 -- proposal: a move shorter than this after validation is rejected
Movement.AVATAR_RADIUS = 1.4 -- proposal: avatar sweep radius (5-stud R15/R6 shoulders)
Movement.CHEST = 2.5 -- proposal: sweep height above the floor
Movement.STEP = 0.5 -- studs, back-off step when the end point leaves the floor or zone
Movement.MAX_RISE = 6 -- proposal: the landing floor may sit at most this far above or below the start
Movement.DEFAULT_HEIGHT = { Leap = 12, Dive = 10 } -- proposal: apex height when a row states none
Movement.DEFAULT_DURATION = { Dash = 0.22, Blink = 0.05, Leap = 0.55, Dive = 0.6 }

local active = {} -- key -> record (key = "avatar:<userId>" or "pet:<userId>:<species>")

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function floorAt(point, params)
	local hit = Workspace:Raycast(point + UP * 4, -UP * 14, params)
	return hit and hit.Position or nil
end

local function overlapping(point, radius, params)
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.RespectCanCollide = true
	for _, part in Workspace:GetPartBoundsInRadius(point, radius, overlap) do
		if part.CanCollide and (Geometry.NearestPoint(part, point) - point).Magnitude < radius - 1e-4 then
			return part
		end
	end
	return nil
end

-- Validate a planned move. Returns a result table:
--   { ok, reason?, from, to, requested, legal, clipped, height, wall? }
-- from/to are floor points. The end is the farthest legal point along the requested line that keeps the
-- caster's sweep clear of walls, stays on floor within MAX_RISE of the start and, when the caster is in
-- a combat zone, stays inside that zone's field or court.
function Movement.Validate(kind, fromFloor, desiredFloor, radius, params, height)
	local requested = flat(desiredFloor - fromFloor).Magnitude
	local result = { ok = false, from = fromFloor, to = fromFloor, requested = requested, legal = 0, clipped = false, height = height or 0 }
	if requested < 1e-3 then
		result.reason = "noTravel"
		return result
	end
	local direction = flat(desiredFloor - fromFloor).Unit
	local chest = fromFloor + UP * Movement.CHEST
	if overlapping(chest, radius, params) then
		result.reason = "startBlocked"
		return result
	end
	local legal = requested
	local wall = Workspace:Spherecast(chest, radius, direction * requested, params)
	if wall then
		legal = math.max(0, wall.Distance - 0.1)
		result.wall = { position = wall.Position, normal = wall.Normal, instance = wall.Instance:GetFullName() }
	end
	if kind == "Leap" or kind == "Dive" then
		-- Ceiling clearance at both ends lowers the arc instead of rejecting the move.
		local apex = height or Movement.DEFAULT_HEIGHT[kind]
		local ceiling = Workspace:Raycast(chest, UP * apex, params)
		if ceiling then
			apex = math.max(1, ceiling.Distance - 1)
		end
		result.height = apex
	end
	local zone = Enemies.ZoneAt(fromFloor + UP * 2)
	local distance = legal
	local landing
	while distance >= 0 do
		local candidate = fromFloor + direction * distance
		local floor = floorAt(candidate, params)
		if floor and math.abs(floor.Y - fromFloor.Y) <= Movement.MAX_RISE
			and (not zone or Enemies.ZoneAt(floor + UP * 2) == zone)
			and not overlapping(floor + UP * Movement.CHEST, radius, params)
		then
			landing = floor
			break
		end
		distance -= Movement.STEP
	end
	if not landing then
		result.reason = "noFloor"
		return result
	end
	result.legal = distance
	result.to = landing
	result.zone = zone
	result.clipped = distance < requested - 0.05
	if distance < Movement.MIN_TRAVEL and requested >= Movement.MIN_TRAVEL then
		result.reason = "blocked"
		return result
	end
	result.ok = true
	return result
end

-- spec: the row's movement table. ctx: { from (caster floor), direction, target (enemy?), params, radius }
-- Returns the validation result plus kind, duration, immunity and the desired point.
function Movement.Plan(spec, ctx)
	local kind = spec.kind
	local distance = spec.distance or 20
	local desired = ctx.from + ctx.direction * distance
	if ctx.target and (kind == "Blink" or kind == "Leap") then
		local hull = ctx.target.hull
		local toTarget = flat(hull.Position - ctx.from)
		if toTarget.Magnitude <= distance + (spec.behind or 0) then
			-- Blink lands just past the target; Leap lands on it.
			local beyond = if kind == "Blink" then (spec.behind or 4) else 0
			local landing = flat(hull.Position) + ctx.direction * beyond
			desired = Vector3.new(landing.X, ctx.from.Y, landing.Z)
		end
	end
	local result = Movement.Validate(kind, ctx.from, desired, ctx.radius, ctx.params, spec.height)
	result.kind = kind
	result.desired = desired
	result.duration = spec.duration or Movement.DEFAULT_DURATION[kind]
	result.immune = spec.immune == true
	result.immuneFor = spec.immuneFor
	result.startOffset = spec.start or 0
	return result
end

local function arc(kind, t, height)
	if kind == "Leap" then
		return 4 * height * t * (1 - t)
	elseif kind == "Dive" then
		-- Climb over the first fifth, strafe level, drop over the last fifth.
		if t < 0.2 then
			return height * math.sin(t / 0.2 * math.pi * 0.5)
		elseif t > 0.8 then
			return height * math.sin((1 - t) / 0.2 * math.pi * 0.5)
		end
		return height
	end
	return 0
end

local function ease(kind, t)
	if kind == "Dash" then
		return 1 - (1 - t) ^ 2
	elseif kind == "Blink" then
		return if t >= 1 then 1 else 0
	end
	return t
end

-- Position of the move at time `now` (floor-relative, without the actor's own lift).
function Movement.Sample(record, now)
	local span = math.max(1e-3, record.finish - record.start)
	local t = math.clamp((now - record.start) / span, 0, 1)
	local k = ease(record.kind, t)
	local base = record.from:Lerp(record.to, k)
	return base + UP * arc(record.kind, t, record.height), t
end

-- record: { key, actor = "avatar" | "pet", kind, from, to, start, finish, height, direction, lift,
--   root (avatar HRP) | pet (record), player, species, castId }
function Movement.Begin(record)
	local previous = active[record.key]
	if previous then
		Movement.Finish(previous, true)
	end
	active[record.key] = record
	return record
end

function Movement.Get(key)
	return active[key]
end

function Movement.IsMoving(key, now)
	local record = active[key]
	return record ~= nil and now >= record.start - 1e-3
end

local function placeAvatar(record, position)
	local root = record.root
	root.CFrame = CFrame.lookAlong(position + UP * record.lift, record.direction)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function placePet(record, position)
	local pet = record.pet
	pet.Position = position + UP * record.lift
	pet.CFrame = CFrame.lookAlong(pet.Position, record.direction)
	if record.player and record.player.Parent then
		record.player:SetAttribute("PetFrame" .. record.species, pet.CFrame)
		record.player:SetAttribute("PetMoving" .. record.species, true)
	end
end

-- Ends a move. aborted = true leaves the actor where it is (cancel, death or a newer move).
function Movement.Finish(record, aborted)
	if active[record.key] == record then
		active[record.key] = nil
	end
	record.done = true
	if record.actor == "avatar" then
		local root = record.root
		if root and root.Parent then
			if not aborted then
				placeAvatar(record, record.to)
			end
			if record.anchored then
				root.Anchored = false
				record.anchored = false
			end
		end
	elseif record.pet and not aborted then
		placePet(record, record.to)
	end
	if record.onFinish then
		record.onFinish(record, aborted)
	end
end

-- Steps every avatar move. Pet moves are stepped from the team tick through StepPet.
function Movement.Step(now)
	for _, record in active do
		if record.actor == "avatar" and now >= record.start then
			local root = record.root
			local humanoid = record.humanoid
			if not root or not root.Parent or (humanoid and humanoid.Health <= 0) then
				Movement.Finish(record, true)
			else
				if not record.anchored then
					root.Anchored = true
					record.anchored = true
					record.startedAt = now
				end
				if record.immuneUntil and not record.immuneSet then
					-- Immunity begins with the move, not at acceptance, and ends where the row states.
					root.Parent:SetAttribute(record.immuneKey, record.immuneUntil)
					record.immuneSet = true
				end
				local position, t = Movement.Sample(record, now)
				placeAvatar(record, position)
				record.samples = (record.samples or 0) + 1
				if t >= 1 then
					Movement.Finish(record, false)
				end
			end
		end
	end
end

-- Returns the pet record when an ability move owns this pet's position on this tick.
function Movement.StepPet(key, pet, now)
	local record = active[key]
	if not record or now < record.start then
		return nil
	end
	if record.pet ~= pet then
		-- The pet record was rebuilt (teleport, role change): drop the move.
		Movement.Finish(record, true)
		return nil
	end
	if record.immuneUntil and not record.immuneSet and record.player and record.player.Parent then
		record.player:SetAttribute(record.immuneKey, record.immuneUntil)
		record.immuneSet = true
	end
	record.startedAt = record.startedAt or now
	local position, t = Movement.Sample(record, now)
	placePet(record, position)
	record.samples = (record.samples or 0) + 1
	if t >= 1 then
		Movement.Finish(record, false)
	end
	return pet
end

function Movement.Cancel(key)
	local record = active[key]
	if record then
		Movement.Finish(record, true)
	end
end

function Movement.Active()
	return active
end

return Movement
