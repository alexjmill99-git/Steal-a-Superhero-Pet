local Shared = game:GetService("ReplicatedStorage").Shared
local Tuning = require(Shared.CompanionTuning)
local Geometry = require(script.Parent.BatCombatGeometry)

-- Signed offsets in preferred order, so equally good detours pick a consistent side.
local bearings = {}
for _, degrees in { 0, 22.5, -22.5, 45, -45, 67.5, -67.5, 90, -90, 112.5, -112.5, 135, -135, 157.5, -157.5, 180 } do
	table.insert(bearings, Vector2.new(math.cos(math.rad(degrees)), math.sin(math.rad(degrees))))
end

local function nearbyBodies(position, candidates, reach, horizon, bodyRadius)
	local bodies = {}
	for _, enemy in candidates do
		local hull = enemy.hull
		local offset = Geometry.Horizontal(position - hull.Position)
		local travel = Geometry.Horizontal(hull.AssemblyLinearVelocity) * horizon
		local radius = bodyRadius + Tuning.BodyGap + Vector2.new(hull.Size.X, hull.Size.Z).Magnitude * 0.5
		if offset.Magnitude <= radius + reach + travel.Magnitude then
			table.insert(bodies, { offset = offset, travel = travel, radius = radius })
		end
	end
	return bodies
end

-- Sweep both bodies over the same interval. If a mob is already on top of the pet,
-- prefer an escape that reduces penetration, including when standing still is unsafe.
local function risk(displacement, bodies, tickFraction)
	local worstSweep, worstNext, worstEnd = 0, 0, 0
	for _, body in bodies do
		local relative = displacement - body.travel
		local t = math.clamp(-body.offset:Dot(relative) / math.max(relative:Dot(relative), 1e-6), 0, 1)
		worstSweep = math.max(worstSweep, body.radius - (body.offset + relative * t).Magnitude)
		worstNext = math.max(worstNext, body.radius - (body.offset + relative * tickFraction).Magnitude)
		worstEnd = math.max(worstEnd, body.radius - (body.offset + relative).Magnitude)
	end
	return worstSweep + worstNext + worstEnd
end

local function steer(pet, candidates, delta, speed, dt, params, bodyRadius, dodging)
	local horizon = math.max(dt, Tuning.SteeringLookahead)
	if dodging and delta.Magnitude > 0.001 then
		horizon = math.clamp(delta.Magnitude / speed, dt, horizon)
	end
	local reach = speed * horizon
	local forward = Geometry.Facing(delta, pet.CFrame.LookVector)
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local bodies = nearbyBodies(pet.Position, candidates, reach, horizon, bodyRadius)
	if #bodies == 0 and not pet.target and not dodging then
		return nil
	end
	local tickFraction = dt / horizon
	local bestRisk = risk(Vector3.zero, bodies, tickFraction)
	local bestCost = delta.Magnitude
	local bestStep = Vector3.zero
	local function consider(path)
		local danger = risk(path, bodies, tickFraction)
		local cost = (delta - path).Magnitude
		if pet.steerDir and pet.steerDir:Dot(path.Unit) < 0 then
			cost += 0.4 * (1 - pet.steerDir:Dot(path.Unit))
		end
		if danger > bestRisk or (danger == bestRisk and cost >= bestCost) then
			return false
		end
		local step = path * tickFraction
		-- Pets pass through walls (owner 11 Dec 2026): detours only avoid enemy bodies, never walls.
		bestRisk, bestCost, bestStep = danger, cost, step
		return danger == 0
	end
	-- A short orbit step or a hold can be safe while another mob is crossing.
	-- Full-speed alternatives let an approaching pack force a strafe or retreat.
	local preferred = forward * math.min(delta.Magnitude, reach)
	if preferred.Magnitude <= 0.001 or not consider(preferred) then
		for _, bearing in bearings do
			local heading = forward * bearing.X + right * bearing.Y
			if preferred.Magnitude > 0.001 and preferred.Magnitude < reach then
				consider(heading * preferred.Magnitude)
			end
			consider(heading * reach)
		end
	end
	if bestStep.Magnitude > 0.015 then
		pet.steerDir = bestStep.Unit
	end
	return bestStep
end

return steer
