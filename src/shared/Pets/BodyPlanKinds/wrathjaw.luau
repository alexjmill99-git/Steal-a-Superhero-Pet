-- S49's short, broad feet can stay planted while the barrel passes over them.
-- Rest landmarks below are in the same model-pivot frame used by PetController.
local Core = require(script.Parent.Parent.BodyPlanCore)
local rad, tau = math.rad, math.pi * 2
local bodyPivot = Vector3.new(-0.013, 4.182, 0.465)
local v = Vector3.new
local legs = {
	{ "Front", "L", 0.21, v(-1.353, 3.695, -0.387), v(-1.840, 2.173, -0.783), v(-2.144, 1.291, -0.752), v(-2.481, 0.024, -1.498) },
	{ "Front", "R", 0.71, v(1.326, 3.695, -0.387), v(1.752, 2.173, -0.783), v(2.209, 1.291, -0.752), v(2.485, 0.024, -1.507) },
	{ "Hind", "L", 0.00, v(-0.835, 2.843, 2.018), v(-2.083, 1.078, 2.170), v(-2.205, 0.591, 2.352), v(-2.393, 0.024, 1.863) },
	{ "Hind", "R", 0.50, v(0.808, 2.843, 2.018), v(2.087, 1.078, 2.170), v(2.239, 0.591, 2.352), v(2.407, 0.023, 1.870) },
}

-- The toe advances briefly and spends most of the cycle bearing weight.
-- Cosine eases both contact transitions with zero velocity at the endpoints.
local function step(phase, swing)
	local u = phase % 1
	if u < swing then
		local t = u / swing
		local lift = math.sin(math.pi * t) ^ 2
		return -math.cos(math.pi * t), lift, math.sin(tau * t) * lift
	end
	local t = (u - swing) / (1 - swing)
	return math.cos(math.pi * t), 0, 0
end

local function steer(p, state, dt)
	local signed = math.clamp(state.turn / p.turn.full_rate, -1, 1)
	local side = state.stepSide or 0
	if math.abs(signed) > 0.19 and (side == 0 or signed * side < 0) then
		side = math.sign(signed)
		state.stepTime = 0
	elseif math.abs(signed) < 0.07 then
		side = 0
	end
	state.stepSide = side
	state.stepTime = (state.stepTime or 0) + dt
	local desired = if side ~= 0 then math.abs(signed) else 0
	local approach = 1 - math.exp(-dt * 9)
	state.stepBlend = (state.stepBlend or 0) + (desired - (state.stepBlend or 0)) * approach
	state.muzzleTurn = (state.muzzleTurn or 0) + (signed - (state.muzzleTurn or 0)) * (1 - math.exp(-dt * 3.2))
	if side ~= 0 then
		state.lastStepSide = side
	end
	return state.lastStepSide or 1, state.stepBlend, state.muzzleTurn
end

local function poseLeg(p, add, leg, body, travel, phase, side, steerWeight, turnTime, free)
	local chain, suffix, start, hip, knee, ankle, sole = table.unpack(leg)
	local isFront = chain == "Front"
	local forward, lift, toe = step(phase - start, 0.33)
	local straight = travel * (1 - steerWeight)
	local inside = (suffix == "L") == (side > 0)
	-- The inside forefoot initiates each change of heading, then the opposite hind
	-- walks around the barrel. A new turn starts with the other feet bearing weight.
	local onset = if isFront then (if inside then 0 else 0.50) else (if inside then 0.73 else 0.23)
	local t = turnTime / p.turn.cycle_s - onset
	local arcForward, arcLift, arcToe = 0, 0, 0
	if t >= 0 then
		arcForward, arcLift, arcToe = step(t, 0.31)
		arcForward *= Core.smooth(t / 0.15)
	end
	local gait = p.gait
	local reach = (forward * straight + arcForward * steerWeight * (if inside then 0.44 else 0.80)) * free
	local fold = (lift * straight + arcLift * steerWeight) * free
	local tip = (toe * straight + arcToe * steerWeight) * free
	local upper = (if isFront then gait.front_pitch else gait.hind_pitch) * reach
		+ (if isFront then 15 else 11) * fold
	local lower = -(if isFront then gait.front_fold else gait.hind_fold) * fold
	local upperCF = CFrame.Angles(rad(upper), 0, 0)
	local lowerCF = CFrame.Angles(rad(lower), 0, 0)
	local footWorld = CFrame.Angles(rad(-4 * tip), 0, 0)
	local pawCF = (body.Rotation * upperCF * lowerCF):Inverse() * footWorld
	local arcX = -side * (if isFront then 0.25 else -0.27) * arcLift * steerWeight * free
	local footGoal = sole + v(arcX, fold * (if isFront then gait.front_clearance else gait.hind_clearance), -reach * gait.stride)
	local soleFromHip = upperCF:VectorToWorldSpace(knee - hip
		+ lowerCF:VectorToWorldSpace(ankle - knee + pawCF:VectorToWorldSpace(sole - ankle)))
	local predicted = bodyPivot + body:PointToWorldSpace(hip - bodyPivot + soleFromHip)
	local slide = body:VectorToObjectSpace(footGoal - predicted)
	add(chain .. suffix, CFrame.new(slide) * upperCF)
	add(chain .. "Lower" .. suffix, lowerCF)
	add(chain .. "Paw" .. suffix, pawCF)
end

return function(p, state, input, add)
	local dt = math.clamp(input.dt, 0, 0.1)
	local sign, steerWeight, muzzleTurn = steer(p, state, dt)
	local f = input.travel
	local free = 1 - math.max(input.load, input.release)
	local phase = state.phase / tau
	local breath = math.sin(input.now * tau / p.breath.period_s)
	local walk = math.cos(tau * (phase - 0.22)) * f * (1 - steerWeight) * free
	local quiet = (1 - f) * (1 - steerWeight) * free
	local accent = Core.accent(p, state, input.now, f < 0.15 and steerWeight < 0.15 and not input.cast)
	local body = CFrame.new(p.gait.side_shift * walk, p.breath.amp * breath * quiet - 0.032 * walk * walk, 0)
		* CFrame.Angles(rad(-0.70 * quiet + 0.37 * breath * quiet), rad(0.95 * walk), rad(-2 * walk - 0.7 * steerWeight * sign * free))
	add("Body", body * Core.castBody(input.cast, input.load, input.release))
	for _, leg in legs do
		poseLeg(p, add, leg, body, f, phase, sign, steerWeight, state.stepTime, free)
	end
	add("Head", CFrame.Angles(rad(2.3 * breath * quiet + 1.2 * walk + 3 * accent),
		rad(p.turn.head_lead_deg * muzzleTurn * free + 4.2 * accent), rad(1.3 * walk)))
	local close = (p.jaw.idle - p.jaw.breath * (0.5 + 0.5 * breath) * quiet - 3.2 * accent) * free
	add("Jaw", CFrame.new(0, 0, p.jaw.slide * close / p.jaw.rest) * CFrame.Angles(rad(close), 0, 0))
	add("TailBase", CFrame.Angles(0, rad(-7.0 * walk - 7 * muzzleTurn * free + 2.5 * breath * quiet), 0))
	add("TailArc", CFrame.Angles(0, rad(-3.0 * walk), 0))
	add("TailTip", CFrame.Angles(0, rad(-2.0 * walk), 0))
end

