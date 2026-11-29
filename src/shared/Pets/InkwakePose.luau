-- Angles are in the resting model's axes, matching NativePetRig.Pose.
local InkwakePose = {}
local rad = math.rad
local identity = CFrame.identity

local function rotation(pitch, yaw, roll)
	return CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
end

local function stroke(groupPoses, load, reach, motion)
	for group, keys in groupPoses do
		motion[group] = (motion[group] or identity) * identity:Lerp(keys[1], load) * identity:Lerp(keys[2], reach)
	end
end

-- Both keyed poses use the accepted move's load / follow-through envelope,
-- including its later beats. The visible funnel and its socket share Emitter.
local casts = {
	S28SiphonDrop = {
		Body = { CFrame.new(0, -0.06, 0.12) * rotation(-3, 0, 0), CFrame.new(0, 0.09, -0.25) * rotation(5, 0, 0) },
		Mantle = { CFrame.new(0, -0.10, 0.02) * rotation(-9, 0, 0), rotation(8, 0, 0) },
		Head = { rotation(-6, -4, 0), rotation(5, 7, 0) },
		FaceJaw = { rotation(13, -16, -9), rotation(-15, 22, 11) },
		Emitter = { rotation(8, -10, 0), rotation(-8, 12, 0) },
	},
	S28BrineCurtain = {
		Body = { CFrame.new(-0.08, 0.08, 0) * rotation(0, -9, 4), CFrame.new(0.11, 0.11, 0) * rotation(0, 11, -5) },
		Mantle = { rotation(-2, -5, -10), rotation(2, 7, 12) },
		Head = { rotation(0, -11, 4), rotation(0, 13, -4) },
		FaceJaw = { rotation(-3, -22, 2), rotation(3, 28, -3) },
		Emitter = { rotation(-4, -8, 0), rotation(4, 8, 0) },
	},
	S28Undertint = {
		Body = { CFrame.new(0, 0.17, 0), CFrame.new(0, 0.03, -0.05) },
		Mantle = { CFrame.new(0, 0.05, 0) * rotation(6, 0, 0), CFrame.new(0, -0.10, 0) * rotation(-10, 0, 0) },
		Head = { rotation(7, 4, 0), rotation(-10, -3, 0) },
		FaceJaw = { rotation(9, 6, 10), rotation(-23, -11, -16) },
		Emitter = { rotation(4, 5, 0), rotation(-12, -6, 3) },
	},
	S28NegativeTide = {
		Body = { CFrame.new(0, 0.12, -0.19) * rotation(6, -4, 0), CFrame.new(0, 0.19, 0.34) * rotation(-8, 5, 0) },
		Mantle = { rotation(9, 3, 1), rotation(-13, -4, -3) },
		Head = { rotation(5, 9, 1), rotation(-8, -11, -2) },
		FaceJaw = { rotation(-12, 18, 9), rotation(18, -20, -13) },
		Emitter = { rotation(-8, 13, 0), rotation(10, -16, 0) },
	},
	S28MidnightMantle = {
		Body = { CFrame.new(0, 0.33, 0.06), CFrame.new(0, 0.08, -0.07) },
		Mantle = { CFrame.new(0, 0.13, 0) * rotation(-8, 2, 0), CFrame.new(0, -0.07, 0) * rotation(10, -2, 0) },
		Head = { rotation(9, 0, -3), rotation(-11, 0, 4) },
		FaceJaw = { rotation(17, -4, 4), rotation(-25, 6, -6) },
		Emitter = { rotation(9, 0, 0), rotation(-13, 0, 0) },
	},
}

-- Root lift/yaw, elbow lift/yaw and wrist lift/yaw. Yaw is mirrored by the
-- arm side when applied. The three stages bend around the arm's own axis.
local function armCast(action, arm, load, reach)
	local front, side = arm.front, arm.side
	if action == "S28SiphonDrop" then
		-- The front pair braces the cheek; the rear arms cushion the spit.
		return (3 + 3 * front) * load,
			front * (7 * load - 9 * reach),
			(4 - 2 * front) * reach,
			3 * load - 4 * reach,
			8 * (1 - front) * reach,
			front * 9 * load
	elseif action == "S28BrineCurtain" then
		-- The left bank lifts first; the right bank carries the sweep out.
		local sweep = (1 - side) * 0.5 * load + (1 + side) * 0.5 * reach
		return 10 * sweep,
			9 * load - (9 + 4 * front) * reach,
			11 * sweep,
			(4 + 4 * front) * load - 10 * reach,
			7 * sweep,
			12 * load - 13 * reach
	elseif action == "S28Undertint" then
		-- Open all eight arms, then roll their distal thirds under the crown.
		return 4 * load + 10 * reach,
			-6 * load + 8 * reach,
			2 * load + 20 * reach,
			-8 * load + 17 * reach,
			26 * reach,
			-9 * load + 24 * reach
	elseif action == "S28NegativeTide" then
		-- The anterior arms pull back as the rear arms catch the recoil.
		local rear = 1 - front
		return 3 * load + (3 + 8 * rear) * reach,
			front * (-9 * load + 13 * reach),
			(2 + 6 * front) * load + (4 + 9 * rear) * reach,
			7 * load - (8 + 8 * rear) * reach,
			9 * load + 6 * reach,
			(6 + 6 * front) * load - 17 * reach
	elseif action == "S28MidnightMantle" then
		-- Gather overhead; open the rim outward while the body descends.
		return (14 + 5 * (1 - front)) * load + 4 * reach,
			5 * load - 12 * reach,
			15 * load + 2 * reach,
			12 * load - 13 * reach,
			19 * load + 3 * reach,
			17 * load - 18 * reach
	end
	return 0, 0, 0, 0, 0, 0
end

local function liftAxis(segment)
	-- Rotate around the horizontal tangent so opposite arms both lift toward +Y.
	local axis = segment:Cross(Vector3.yAxis)
	return if axis.Magnitude > 0.001 then axis.Unit else Vector3.xAxis
end

function InkwakePose.Bind(model)
	local pivots = model.Articulation
	local rest = model:GetPivot()
	local arms = {}
	for i = 1, 8 do
		local name = "Tendril" .. i
		local base = pivots:FindFirstChild(name)
		local mid = pivots:FindFirstChild(name .. "Mid")
		local tip = pivots:FindFirstChild(name .. "Tip")
		if not (base and mid and tip) then
			return nil
		end
		local shoulder = rest:PointToObjectSpace(base.Position)
		local elbow = rest:PointToObjectSpace(mid.Position)
		local wrist = rest:PointToObjectSpace(tip.Position)
		local side = if shoulder.X < 0 then -1 else 1
		local pair = math.floor((i - 1) / 2)
		arms[i] = {
			root = name,
			mid = mid.Name,
			tip = tip.Name,
			rootAxis = liftAxis(elbow - shoulder),
			midAxis = liftAxis(wrist - elbow),
			side = side,
			-- Adjacent pairs alternate support. The opposite side follows half a beat later.
			offset = pair * 1.94 + (if side > 0 then math.pi else 0),
			front = 1 - pair / 3,
		}
	end
	return { arms = arms, turn = 0 }
end

-- Measure the presented root after follower interpolation. A transfer/snap clears
-- angular velocity, so appearing in a pen does not trigger a steering stroke.
function InkwakePose.Steer(state, heading, dt, snap)
	local previous = state.heading
	state.heading = heading
	if not previous or snap or dt <= 0 then
		state.turn = 0
		return
	end
	local yaw =
		math.atan2(previous.Z * heading.X - previous.X * heading.Z, previous.X * heading.X + previous.Z * heading.Z)
	local desired = math.clamp(yaw / (rad(130) * dt), -1, 1)
	state.turn += (desired - state.turn) * (1 - math.exp(-dt * 8))
end

function InkwakePose.Apply(state, motion, phase, stride, load, reach, action, seconds, resting)
	local free = 1 - math.max(load, reach)
	local breath = math.sin(seconds * 2.1)
	local turn = state.turn * free
	local jet = math.max(0, math.sin(phase)) ^ 3 * stride * free
	if resting then
		-- Lie low with the eyes pitched down; only a slow mantle breath remains.
		breath = math.sin(seconds * 1.55)
		motion.Body = CFrame.new(0, -0.09 + 0.013 * breath, 0)
		motion.Mantle = CFrame.new(0, -0.075, 0) * rotation(-9 + 1.5 * breath, 0, 4)
		motion.Head = rotation(-12, -4, 3)
		motion.FaceJaw = rotation(8, -8, 0)
		motion.Emitter = rotation(-5, 0, 0)
	else
		-- Breathing raises the hood. A short siphon pulse rocks the mantle and
		-- pushes the crown forward, then both settle as the arms trail behind.
		motion.Body = CFrame.new(0, (0.022 * breath + 0.09 * jet) * free, -0.13 * jet)
			* rotation(3.5 * jet, 0, -4.5 * turn)
		motion.Mantle = CFrame.new(0, 0.055 * breath * free, 0)
			* rotation((2.5 * breath - 6 * jet) * free, -2.5 * turn, -4 * turn)
		motion.Head = rotation(1.8 * breath * free, (1 - stride) * 3 * math.sin(seconds * 0.81) * free + 6 * turn, 0)
		motion.FaceJaw = rotation(-2 * breath * free + 4.5 * jet, 0, 0)
		motion.Emitter = rotation(-2 * breath * free, 0, 0)
		if casts[action] then
			stroke(casts[action], load, reach, motion)
		end
	end
	for _, arm in state.arms do
		local beat = phase + arm.offset
		local explore = math.sin(seconds * 1.33 + arm.offset)
		local swing = math.sin(beat)
		local bend = math.sin(beat - 0.64)
		local probe = (0.5 + 0.5 * explore) * (1 - stride)
		local inside = math.max(0, -turn * arm.side)
		local outside = math.max(0, turn * arm.side)
		local lift, yaw, midLift, midYaw, tipLift, tipYaw = armCast(action, arm, load, reach)
		if resting then
			lift, yaw, midLift, midYaw, tipLift, tipYaw = 1.5, 2.5, 4, 4.5, 7 + breath * 0.8, 7
		else
			lift += free * (2.3 * probe + 9 * math.max(0, swing) * stride) + 3.8 * inside
			yaw += free * (1.7 * explore + 5 * swing * stride) + 7 * inside - 6 * outside
			midLift += free * (4.5 * probe + 11 * math.max(0, bend) * stride) + 3 * outside
			midYaw += free * (4.5 * explore + 6 * bend * stride) + 7 * inside - 3 * outside
			tipLift += free * (7 * probe + 4 * stride)
			tipYaw += free * (7.5 * explore + 12 * math.sin(beat - 1.2) * stride) + 5 * inside
		end
		motion[arm.root] = CFrame.fromAxisAngle(arm.rootAxis, rad(lift)) * rotation(0, arm.side * yaw, 0)
		motion[arm.mid] = CFrame.fromAxisAngle(arm.midAxis, rad(midLift)) * rotation(0, arm.side * midYaw, 0)
		motion[arm.tip] = CFrame.fromAxisAngle(arm.midAxis, rad(tipLift)) * rotation(0, arm.side * tipYaw, 0)
	end
end

return table.freeze(InkwakePose)
