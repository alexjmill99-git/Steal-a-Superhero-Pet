local Shared = game:GetService("ReplicatedStorage").Shared
local Tuning = require(Shared.CompanionTuning)
local Shapes = require(Shared.Enemies.Shapes)
local Targeting = require(Shared.BatTargeting)
local Geometry = require(script.Parent.BatCombatGeometry)
local BodyProfiles = require(Shared.Pets.StarterBodyProfile)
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

-- Walk the owner's recent route backwards by the follow gap. Turning the camera while
-- stationary leaves the companion parked, and a reversing avatar can run past the pet.
local function trailGoal(pet, ownerPos, gap)
	local trail = pet.trail
	if Geometry.Horizontal(ownerPos - trail[#trail]).Magnitude >= 0.75 then
		table.insert(trail, ownerPos)
	end
	local point, remaining = ownerPos, gap
	for index = #trail, 1, -1 do
		local leg = Geometry.Horizontal(trail[index] - point)
		if leg.Magnitude >= remaining then
			local goal = point + leg.Unit * remaining
			if index > 1 then
				table.remove(trail, 1)
			end
			return goal
		end
		remaining -= leg.Magnitude
		point = trail[index]
	end
	return point - pet.followDir * remaining
end

function Motion.Clear(player, species)
	player:SetAttribute("PetFrame" .. species, nil)
	player:SetAttribute("PetMoving" .. species, nil)
	player:SetAttribute("PetEnemy" .. species, nil)
	player:SetAttribute("PetGuardUntil" .. species, nil)
end

function Motion.Step(player, pet, species, index, count, root, enemy, candidates, now, dt, params)
	local ownerPos = root.Position
	local forward = Geometry.Facing(root.CFrame.LookVector, -Vector3.zAxis)
	if not pet or pet.id ~= species or pet.root ~= root or (pet.ownerPos - ownerPos).Magnitude > 55 then
		local initial = ground(ownerPos, params) or ownerPos
		pet = { id = species, root = root, Position = initial, CFrame = CFrame.lookAlong(initial, forward),
			ownerPos = ownerPos, followDir = forward, angle = 0, dodgeUntil = 0, dodgeReady = 0,
			trail = { ownerPos - forward * Tuning.FollowGap, ownerPos } }
	end
	local travel = Geometry.Horizontal(ownerPos - pet.ownerPos)
	if travel.Magnitude > 0.05 then
		pet.followDir = travel.Unit
	end
	pet.ownerPos = ownerPos
	local row = math.floor((index - 1) / 2)
	-- Leave shoulder and horn clearance for the oversized starter bodies in adjacent slots.
	local right = if index == count and count % 2 == 1 then 0 elseif index % 2 == 1 then -4.2 else 4.2
	-- Giant species (owner rule 29 Nov 2026: large animals are large pets) swim alongside the player,
	-- never trailing between the chase camera and the avatar (S27 pilot: camera line blocked 0/10).
	local profile = BodyProfiles[species]
	local bodyRadius = if profile then profile.BodyRadius else 0
	if bodyRadius > 5 then
		right = (if right < 0 then -1 else 1) * math.max(math.abs(right), bodyRadius * 0.9)
	end
	local goal = trailGoal(pet, ownerPos, Tuning.FollowGap + row * 8.8) + Shapes.Right(pet.followDir) * right
	if enemy then
		local center = enemy.hull.Position
		if pet.target ~= enemy or pet.index ~= index or pet.count ~= count then
			local offset = ownerPos - center
			pet.angle = math.atan2(offset.Z, offset.X) + (index - 1) * math.pi * 2 / count
		end
		pet.angle = (pet.angle + Tuning.OrbitRate * dt) % (math.pi * 2)
		local spacing = math.max(Tuning.OrbitRadius, BodyProfiles[species].BodyRadius + Tuning.BodyGap + 0.5)
		local radius = spacing + Vector2.new(enemy.hull.Size.X, enemy.hull.Size.Z).Magnitude / 2
		local ahead = pet.angle + Tuning.OrbitRate * Tuning.SteeringLookahead
		goal = center + Geometry.Horizontal(enemy.hull.AssemblyLinearVelocity) * Tuning.SteeringLookahead
			+ Vector3.new(math.cos(ahead), 0, math.sin(ahead)) * radius
	end
	pet.target, pet.index, pet.count = enemy, index, count
	local dodge = dodgeGoal(pet, candidates, now)
	local delta = Geometry.Horizontal((dodge or goal) - pet.Position)
	local speed = if dodge then Tuning.DodgeSpeed else Tuning.TravelSpeed
	local previousPosition = pet.Position
	local steered = if #candidates > 0 then
		steer(pet, candidates, delta, speed, dt, params, BodyProfiles[species].BodyRadius, dodge ~= nil) else nil
	local step = steered or delta * math.min(1, dt * speed / math.max(0.001, delta.Magnitude))
	if not steered then
		pet.steerDir = nil
	end
	if step.Magnitude > 0.015 then
		local wall = if not steered then workspace:Spherecast(pet.Position, 0.55, step, params) else nil
		if wall then
			local safe = step.Unit * math.max(0, wall.Distance - 0.05)
			local remainder = step - safe
			local slide = Geometry.Horizontal(remainder - wall.Normal * remainder:Dot(wall.Normal))
			if slide.Magnitude > 0.05 and not workspace:Spherecast(pet.Position + safe, 0.55, slide, params) then
				safe += slide
			end
			step = safe
		end
		local nextPos = ground(pet.Position + step, params)
		if nextPos then
			pet.Position = nextPos
		end
	end
	step = pet.Position - previousPosition
	local facing = if enemy then enemy.hull.Position - pet.Position elseif step.Magnitude > 0.1 then step else pet.followDir
	local direction = Geometry.Facing(facing, forward)
	pet.CFrame = CFrame.lookAlong(pet.Position, direction)
	player:SetAttribute("PetFrame" .. species, pet.CFrame)
	player:SetAttribute("PetMoving" .. species, step.Magnitude > 0.08)
	player:SetAttribute("PetEnemy" .. species, enemy and enemy.id)
	return pet
end

return Motion
