local Shared = game:GetService("ReplicatedStorage").Shared
local Tuning = require(Shared.CompanionTuning)
local Shapes = require(Shared.Enemies.Shapes)
local Targeting = require(Shared.BatTargeting)
local Geometry = require(script.Parent.BatCombatGeometry)
local BodyProfiles = require(Shared.Pets.StarterBodyProfile)
local EvolutionScale = require(Shared.Pets.EvolutionScale)
local steer = require(script.Parent.CompanionSteering)

local Motion = {}
local UP = Vector3.yAxis

function Motion.SelectEnemy(player, root, candidates, focus, held)
	if not root then
		return nil
	end
	local list = {}
	for _, enemy in candidates do
		local floor = if enemy.guardian then enemy.zone.courtFloor else enemy.zone.fieldFloor
		local localPos = floor.CFrame:PointToObjectSpace(root.Position)
		if math.abs(localPos.X) <= floor.Size.X / 2 and math.abs(localPos.Z) <= floor.Size.Z / 2
			and enemy.state ~= "Return" then
			if focus and focus.enemy == enemy and focus.generation == enemy.generation
				and Targeting.Distance(root.Position, enemy.hull.CFrame, enemy.hull.Size) <= Tuning.FocusLeash then
				return enemy
			end
			if enemy.target == player then
				table.insert(list, { id = enemy.id, generation = enemy.generation, cframe = enemy.hull.CFrame,
					size = enemy.hull.Size, enemy = enemy })
			end
		end
	end
	local chosen = Targeting.Select(root.Position, list, held, Tuning.EngageRange)
	return chosen and chosen.enemy
end

local function escapeDirection(footprint, pos, fallback)
	local offset = Geometry.Horizontal(pos - footprint.origin)
	if footprint.kind == "lane" then
		local right = Shapes.Right(footprint.direction)
		return if right:Dot(offset) < 0 then -right else right
	end
	local away = Geometry.Facing(offset, fallback)
	if footprint.kind == "ring" and offset.Magnitude < (footprint.inner + footprint.outer) / 2 then
		return -away
	end
	return away
end

local function dodgeGoal(pet, candidates, now)
	if now < pet.dodgeUntil then
		return pet.dodgeGoal
	end
	if now >= pet.dodgeReady then
		for _, enemy in candidates do
			local cast = enemy.cast
			if cast then
				for _, footprint in cast.footprints do
					if cast.impactAt + footprint.beat >= now and Shapes.Contains(footprint, pet.Position) then
						local dir = escapeDirection(footprint, pet.Position, pet.CFrame.RightVector)
						pet.dodgeGoal = pet.Position + dir * Tuning.DodgeDistance
						pet.dodgeUntil = math.max(now + Tuning.DodgeDistance / Tuning.DodgeSpeed, cast.impactAt + footprint.beat + 0.05)
						pet.dodgeReady = now + Tuning.DodgeCooldown
						return pet.dodgeGoal
					end
				end
			end
		end
	end
	return nil
end

local function ground(point, params)
	local hit = workspace:Raycast(point + UP * 3, -UP * 25, params)
	return if hit then Vector3.new(point.X, hit.Position.Y + Tuning.PivotHeight, point.Z) else nil
end

-- Walking surface under a follower that passes through walls (owner 11 Dec 2026: pets never collide with or
-- stick on walls). Probe from above both the pet and its owner, so a pet inside a wall or below a ledge the
-- owner climbed lands on the owner's level; a ray that starts inside a wall never reports that wall. Over a
-- gap it keeps its height and floats across instead of stopping at the edge.
local function standOn(point, params, ownerY, currentY)
	local top = math.max(currentY, ownerY) + 4
	local hit = workspace:Raycast(Vector3.new(point.X, top, point.Z), -UP * (top - math.min(currentY, ownerY) + 30), params)
	return Vector3.new(point.X, if hit then hit.Position.Y + Tuning.PivotHeight else currentY, point.Z)
end

-- Keep about 90 studs of the owner's walked route. The follow slot sits on it.
local TRAIL_SPACING = 0.75
local TRAIL_POINTS = 120

local function recordTrail(pet, ownerPos)
	local trail = pet.trail
	if Geometry.Horizontal(ownerPos - trail[#trail]).Magnitude >= TRAIL_SPACING then
		table.insert(trail, ownerPos)
		if #trail > TRAIL_POINTS then
			table.remove(trail, 1)
		end
	end
end

-- Walk the owner's recent route backwards by the follow gap. Turning the camera while
-- stationary leaves the companion parked, and a reversing avatar can run past the pet.
local function trailGoal(pet, ownerPos, gap)
	local trail = pet.trail
	local point, remaining = ownerPos, gap
	for index = #trail, 1, -1 do
		local leg = Geometry.Horizontal(trail[index] - point)
		if leg.Magnitude >= remaining then
			return point + leg.Unit * remaining, index
		end
		remaining -= leg.Magnitude
		point = trail[index]
	end
	return point - pet.followDir * remaining, 0
end

local function yawOf(direction)
	return math.atan2(-direction.X, -direction.Z)
end

-- Turn toward the wanted heading at a limited rate, easing in over the last part of the turn.
local function turn(current, wanted, rate, dt)
	local from, to = yawOf(current), yawOf(wanted)
	local diff = (to - from + math.pi) % (2 * math.pi) - math.pi
	local limit = rate * dt
	local yaw = from + math.clamp(diff * math.min(1, dt * 14), -limit, limit)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function Motion.Clear(player, species)
	player:SetAttribute("PetFrame" .. species, nil)
	player:SetAttribute("PetMoving" .. species, nil)
	player:SetAttribute("PetEnemy" .. species, nil)
	player:SetAttribute("PetGuardUntil" .. species, nil)
	player:SetAttribute("PetWarp" .. species, nil)
end

-- Reappear on the owner's route behind them. The client fades the pet in on a PetWarp change.
local function warp(player, pet, species, onTrail, ownerPos, params)
	pet.Position = ground(onTrail, params) or ground(ownerPos, params) or pet.Position
	pet.speed, pet.stuck, pet.steerDir = 0, 0, nil
	pet.warps = (pet.warps or 0) + 1
	player:SetAttribute("PetWarp" .. species, pet.warps)
end

-- Owner 12 Dec: space and range grow together for large bodies. Proposal: keep the
-- original orbit through a five-stud radius, then add 1.3 studs per extra stud.
function Motion.CombatSpacing(bodyRadius, scale)
	local base = math.max(Tuning.OrbitRadius, bodyRadius + Tuning.BodyGap + 0.5)
	local grown = bodyRadius * scale
	local spacing = math.max(Tuning.OrbitRadius, grown + Tuning.BodyGap + 0.5 + 0.3 * math.max(0, grown - 5))
	return spacing, spacing - base
end

-- Keep the whole formation on one clock. Reserve speed for following a moving
-- target so the outermost swimmer can keep up without cutting across the ring.
function Motion.TeamRate(player, team, enemy)
	local largest = Tuning.OrbitRadius
	for _, id in team do
		local profile = BodyProfiles[id]
		if profile then
			local spacing = Motion.CombatSpacing(profile.BodyRadius, EvolutionScale.ForPlayer(player, id))
			largest = math.max(largest, spacing)
		end
	end
	local hull = enemy.hull.Size
	return math.min(Tuning.OrbitRate, Tuning.TravelSpeed * 0.7 / (largest + Vector2.new(hull.X, hull.Z).Magnitude / 2))
end

function Motion.Step(player, pet, species, index, count, root, enemy, candidates, now, dt, params, teamRate)
	local ownerPos = root.Position
	local forward = Geometry.Facing(root.CFrame.LookVector, -Vector3.zAxis)
	if not pet or pet.id ~= species or pet.root ~= root or (pet.ownerPos - ownerPos).Magnitude > 55 then
		local initial = ground(ownerPos, params) or ownerPos
		pet = { id = species, root = root, Position = initial, CFrame = CFrame.lookAlong(initial, forward),
			ownerPos = ownerPos, followDir = forward, angle = 0, dodgeUntil = 0, dodgeReady = 0,
			trail = { ownerPos - forward * Tuning.FollowGap, ownerPos }, warps = pet and pet.warps }
	end
	pet.speed, pet.stuck, pet.ownerSpeed = pet.speed or 0, pet.stuck or 0, pet.ownerSpeed or 0
	local travel = Geometry.Horizontal(ownerPos - pet.ownerPos)
	if travel.Magnitude > 0.05 then
		pet.followDir = travel.Unit
	end
	local pace = travel.Magnitude / math.max(dt, 1e-3)
	pet.ownerSpeed += (pace - pet.ownerSpeed) * math.min(1, dt * 8)
	pet.ownerPos = ownerPos
	recordTrail(pet, ownerPos)
	local row = math.floor((index - 1) / 2)
	-- Leave shoulder and horn clearance for the oversized starter bodies in adjacent slots.
	local right = if index == count and count % 2 == 1 then 0 elseif index % 2 == 1 then -4.2 else 4.2
	-- Giant species (owner rule 29 Nov 2026: large animals are large pets) swim alongside the player,
	-- never trailing between the chase camera and the avatar (S27 pilot: camera line blocked 0/10).
	local profile = BodyProfiles[species]
	pet.evoScale = EvolutionScale.ForPlayer(player, species)
	local bodyRadius = if profile then profile.BodyRadius else 0
	local followRadius = bodyRadius * pet.evoScale
	local spacing, bonus = Motion.CombatSpacing(bodyRadius, pet.evoScale)
	pet.reachBonus = bonus
	if followRadius > 5 then
		-- An evolved (grown) body keeps its whole radius plus BodyGap clear of the owner's line.
		local clearance = if pet.evoScale > 1 then followRadius + Tuning.BodyGap else followRadius * 0.9
		right = (if right < 0 then -1 else 1) * math.max(math.abs(right), clearance)
	end
	local onTrail = trailGoal(pet, ownerPos, Tuning.FollowGap + row * 8.8)
	local goal = onTrail + Shapes.Right(pet.followDir) * right
	if enemy then
		local center = enemy.hull.Position
		if pet.target ~= enemy or pet.index ~= index or pet.count ~= count then
			local offset = ownerPos - center
			pet.angle = math.atan2(offset.Z, offset.X) + (index - 1) * math.pi * 2 / count
		end
		local rate = teamRate or Tuning.OrbitRate
		pet.angle = (pet.angle + rate * dt) % (math.pi * 2)
		local radius = spacing + Vector2.new(enemy.hull.Size.X, enemy.hull.Size.Z).Magnitude / 2
		local ahead = pet.angle + rate * Tuning.SteeringLookahead
		goal = center + Geometry.Horizontal(enemy.hull.AssemblyLinearVelocity) * Tuning.SteeringLookahead
			+ Vector3.new(math.cos(ahead), 0, math.sin(ahead)) * radius
	end
	pet.target, pet.index, pet.count = enemy, index, count
	local dodge = dodgeGoal(pet, candidates, now)
	local following = not enemy and not dodge
	local lag = Geometry.Horizontal(goal - pet.Position).Magnitude
	if following and Geometry.Horizontal(ownerPos - pet.Position).Magnitude > Tuning.WarpDistance + followRadius then
		warp(player, pet, species, onTrail, ownerPos, params)
		lag = 0
	end
	local waypoint = dodge or goal
	local speed = if dodge then Tuning.DodgeSpeed else Tuning.TravelSpeed
	if following then
		-- Pets pass through walls (owner 11 Dec 2026), so the follow slot itself is always the waypoint:
		-- no detour along the owner's route and no fallback onto the owner's line beside a wall.
		-- Match the owner's pace and close the remaining gap, easing into the slot instead of
		-- running flat out and stopping dead.
		local ceiling = math.max(Tuning.TravelSpeed, pet.ownerSpeed * 1.5)
		local wanted = if lag < 0.35 then 0 else math.min(ceiling, pet.ownerSpeed + lag * Tuning.FollowGain)
		local rate = if wanted > pet.speed then Tuning.FollowAccel else Tuning.FollowDecel
		pet.speed += math.clamp(wanted - pet.speed, -rate * dt, rate * dt)
		-- Match this tick's horizontal travel immediately, even on a sudden boost.
		-- Keep acceleration smoothing for extra catch-up speed and cap steps at the slot.
		speed = if wanted > 0 then math.max(pace, pet.speed) else 0
	end
	local delta = Geometry.Horizontal(waypoint - pet.Position)
	local previousPosition = pet.Position
	local steered = if #candidates > 0 then
		steer(pet, candidates, delta, if following then math.max(speed, Tuning.TravelSpeed * 0.4) else speed,
			dt, params, if enemy then followRadius else bodyRadius, dodge ~= nil) else nil
	local step = steered or delta * math.min(1, dt * speed / math.max(0.001, delta.Magnitude))
	if not steered then
		pet.steerDir = nil
	end
	if step.Magnitude > 0.015 then
		-- No wall sweep: the pet moves straight through walls and only follows the walking surface.
		pet.Position = standOn(pet.Position + step, params, ownerPos.Y, pet.Position.Y)
	end
	step = pet.Position - previousPosition
	local moved = Geometry.Horizontal(step)
	if following then
		-- A pet that cannot close on a distant slot (cornered behind a wall, or cut off by a
		-- ledge the owner jumped) reappears on the owner's route instead of waiting there.
		local before = Geometry.Horizontal(waypoint - previousPosition).Magnitude
		local closing = before - Geometry.Horizontal(waypoint - pet.Position).Magnitude
		if lag > 8 and before > 1 and closing < dt * 3 then
			pet.stuck += dt
		else
			pet.stuck = math.max(0, pet.stuck - dt * 2)
		end
		if pet.stuck > Tuning.StuckSeconds then
			warp(player, pet, species, onTrail, ownerPos, params)
			moved = Vector3.zero
		end
	else
		pet.speed, pet.stuck = moved.Magnitude / math.max(dt, 1e-3), 0
	end
	-- Face the travel direction only while really travelling; settling, small corrections and
	-- backing up keep facing where the owner faces, so the pet never spins on the spot.
	local velocity = moved.Magnitude / math.max(dt, 1e-3)
	local wanted
	if enemy then
		wanted = enemy.hull.Position - pet.Position
	elseif dodge then
		wanted = pet.CFrame.LookVector
	elseif velocity > 3 and (velocity > 9 or moved.Unit:Dot(forward) > -0.3) then
		wanted = moved
	else
		wanted = forward
	end
	local current = Geometry.Facing(pet.CFrame.LookVector, forward)
	local direction = turn(current, Geometry.Facing(wanted, forward),
		if enemy then Tuning.CombatTurnRate else Tuning.FollowTurnRate, dt)
	pet.CFrame = CFrame.lookAlong(pet.Position, direction)
	player:SetAttribute("PetFrame" .. species, pet.CFrame)
	player:SetAttribute("PetMoving" .. species, velocity > 1.6)
	player:SetAttribute("PetEnemy" .. species, enemy and enemy.id)
	return pet
end

return Motion
