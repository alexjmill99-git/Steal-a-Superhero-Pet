-- Rime only. Pose coordinates use rig scale. IK lengths come from the live R15 joints.
local modes =
	{ ["RimeAstronomer.LensPulse"] = 1, ["RimeAstronomer.OrbitLane"] = 2, ["RimeAstronomer.OrbitCollapse"] = 3 }
local function owns(k)
	return modes[k]
end
-- Two-link solve in root space. Use the attachment lengths on the actual catalog rig.
local up = Vector3.yAxis
local forward = -Vector3.zAxis
local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function axis(a, b)
	local y = (a - b).Unit
	local x = forward:Cross(y)
	if x.Magnitude < 0.01 then
		x = Vector3.xAxis
	else
		x = x.Unit
	end
	return CFrame.fromMatrix(a, x, y, x:Cross(y))
end
local function leg(base, s, j, i, ground, plant)
	local sign = if i == 0 then 1 else -1
	local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
	local top = base * hip.C0
	local l1 = (knee.C0.Position - hip.C1.Position).Magnitude
	local l2 = (ankle.C0.Position - knee.C1.Position).Magnitude
	local sole = ankle.Part1.Size.Y * 0.5
	local boot = CFrame.new(sign * s * 0.66, ground + sole, sign * s * 0.16) * CFrame.Angles(0, -sign * 0.12, 0)
	local goal = boot * ankle.C1
	local delta = goal.Position - top.Position
	local d = math.clamp(delta.Magnitude, 0.1, l1 + l2 - 0.001)
	local along = (l1 * l1 + d * d - l2 * l2) / (2 * d)
	local dir = delta.Unit
	local pole = Vector3.new(0.21 * sign, 0, -1)
	local joint = top.Position
		+ dir * along
		+ (pole - dir * pole:Dot(dir)).Unit * math.sqrt(math.max(0, l1 * l1 - along * along))
	local thigh = axis(top.Position, joint)
	local shin = axis(joint, top.Position + dir * d)
	local upper = thigh * hip.C1:Inverse()
	local lower = shin * knee.C1:Inverse()
	hip.Transform = hip.Transform:Lerp(top:ToObjectSpace(thigh), plant)
	knee.Transform = knee.Transform:Lerp((upper * knee.C0):ToObjectSpace(shin), plant)
	ankle.Transform = ankle.Transform:Lerp((lower * ankle.C0):ToObjectSpace(goal).Rotation, plant)
end
-- Solve at the glove, not the point on the avatar. A whiff keeps its locked mark.
local function rotate(a, b)
	local v = a:Cross(b)
	if v.Magnitude < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(v.Unit, math.atan2(v.Magnitude, a:Dot(b)))
end
local function glove(_rec, j, chest, i, goal, weight)
	local shoulder, elbow, wrist = j[3 + i], j[8 + i], j[10 + i]
	local top = chest * shoulder.C0
	local a = (shoulder.C1:Inverse() * elbow.C0).Position
	local b = (elbow.C1:Inverse() * wrist.C0).Position
	local delta = (goal * wrist.C1).Position - top.Position
	local d = math.clamp(delta.Magnitude, 0.8, a.Magnitude + b.Magnitude - 0.012)
	local along = (a.Magnitude ^ 2 + d * d - b.Magnitude ^ 2) / (2 * d)
	local dir = delta.Unit
	local pole = Vector3.new(1 - 2 * i, 0, 0.68)
	local target = dir * along + (pole - dir * pole:Dot(dir)).Unit * math.sqrt(math.max(0, a.Magnitude ^ 2 - along ^ 2))
	local upper = rotate(a, target)
	local lower = rotate(b, dir * d - target)
	local offset = (top.Rotation:Inverse() * upper)
	shoulder.Transform = shoulder.Transform:Lerp(offset, weight)
	elbow.Transform = elbow.Transform:Lerp(upper:Inverse() * lower, weight)
	wrist.Transform = wrist.Transform:Lerp(lower:Inverse() * goal.Rotation, weight)
end

-- Pelvis loads before the hands, then catches their snap on the back heel.
local function phase(c, now)
	local t = if now < c.impact
		then (now - c.start) / math.max(0.01, c.impact - c.start)
		else 1 + (now - c.impact) / c.recover
	c.rimeTime = math.max(c.rimeTime or 0, t)
	return c.rimeTime
end
local function perform(rec, now)
	local c = rec.cast
	local n = c and owns(c.key)
	if not n or not rec.joints[7] then
		return false
	end
	local t = phase(c, now)
	local load = smooth(t / 0.53)
	local drive = smooth((t - (if n == 1 then 0.917 else 0.87)) / (if n == 1 then 0.081 else 0.123))
	local brace = math.sin(math.pi * math.clamp((t - 0.985) / 0.33, 0, 1))
	local w = smooth(t / 0.16) * (1 - smooth((t - 1.25) / 0.71))
	local coil = load - drive
	local settle = math.sin(t * math.pi * 1.65) * 0.04
	local p = rec.target
	local turn = if n == 1
		then -0.46 * coil + 0.38 * drive
		elseif n == 2 then -0.88 * coil + 0.83 * drive
		else 0.13 * coil
	local lean = if n == 3 then 0.33 - 0.40 * load + 0.63 * drive else 0.11 + 0.22 * drive - 0.08 * coil
	local down = if n == 3 then 0.72 + 0.13 * load + 0.24 * drive else 0.16 + 0.27 * load - 0.18 * drive
	local function put(i, v)
		p[i] += (v - p[i]) * w
	end
	put(1, -down - 0.23 * brace + settle)
	put(2, -0.15 * coil + 0.31 * drive)
	put(3, lean + 0.11 * brace)
	put(4, turn)
	put(5, if n == 2 then 0.33 * coil - 0.21 * drive else -0.06 * coil)
	-- Restrict chin tuck and counterturn. The collar stays on the chest.
	put(6, math.clamp(-lean * 0.71 + settle, -0.25, 0.08))
	put(7, math.clamp(-turn * 0.66, -0.34, 0.34))
	put(26, turn * 0.09)
	return true
end

local function hands(rec, c, j, base, t)
	local n = owns(c.key)
	local s = rec.scale
	local chest = base * j[7].C0 * j[7].Transform * j[7].C1:Inverse()
	local head = chest * j[2].C0 * j[2].Transform * j[2].C1:Inverse()
	local factor = smooth(t / 0.25) * (1 - smooth((t - 1.17) / 0.69))
	local load = smooth(t / 0.57)
	local snap = smooth((t - (if n == 1 then 0.922 else 0.879)) / (if n == 1 then 0.071 else 0.112))
	local wobble = 0.045 * math.sin(t * 9)
	for i = 0, 1 do
		local sign = 1 - 2 * i
		local from = chest.Position + Vector3.new(1.26 * sign, -0.52, -0.85) * s
		local aim, finish, tilt
		if n == 1 then
			aim = if i == 0
				then head.Position + Vector3.new(0.49, -0.07 + wobble, -1.02) * s
				else chest.Position + Vector3.new(-1.11, -0.1, -1.18) * s
			finish = chest.Position
				+ Vector3.new(
						if i == 0 then 0.34 else -1.17,
						if i == 0 then 0.28 else -0.57,
						if i == 0 then -2.52 else -0.32
					)
					* s
			tilt = if i == 0 then 2.38 - 1.04 * snap else 0.83
		elseif n == 2 then
			local roll = 0.51 + 0.5 * smooth((t - 0.53) / 0.35)
			aim = chest.Position
				+ Vector3.new(sign * 1.46 * math.cos(roll), 0.38 + sign * 1.42 * math.sin(roll), -1.11) * s
			finish = chest.Position + Vector3.new(-1.28 + sign * 0.53, -sign * 0.44, -1.51 + sign * 0.38) * s
			tilt = 1.43 + sign * 0.58
		else
			aim = chest.Position
				+ Vector3.new(sign * (1.37 + 0.35 * smooth((t - 0.57) / 0.27)), 1.86 + wobble, -0.23) * s
			finish = chest.Position + Vector3.new(sign * 0.54, -0.62, -1.44) * s
			tilt = 2.86 - 2.34 * snap
		end
		local target = from:Lerp(aim, load):Lerp(finish, snap)
		glove(rec, j, chest, i, CFrame.new(target) * CFrame.Angles(tilt, -sign * 0.16, sign * 0.16), factor)
	end
end
local function solve(rec, _now)
	local j = rec.joints
	if not j[7] or not rec.cast then
		return
	end
	local c = rec.cast
	local t = c and c.rimeTime
	local foot = rec.root:FindFirstChild("GroundFX")
	local ground = if foot then foot.Position.Y else -rec.scale * 3
	local plant = smooth(t / 0.16) * (1 - smooth((t - 1.62) / 0.36))
	if plant > 0.001 and not rec.model:GetAttribute("EnemyDefeated") then
		local root = j[1]
		local base = root.C0 * root.Transform * root.C1:Inverse()
		-- Absorb extension in the pelvis before straight legs start lifting the boots.
		local s = rec.scale
		local drop = 0
		for i = 0, 1 do
			local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
			local a = (base * hip.C0).Position
			local sign = 1 - 2 * i
			local b = Vector3.new(sign * s * 0.66, ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y, sign * s * 0.16)
			local reach = (knee.C0.Position - hip.C1.Position).Magnitude
				+ (ankle.C0.Position - knee.C1.Position).Magnitude
				- 0.012
			local delta = b - a
			drop = math.max(drop, -delta.Y - math.sqrt(math.max(0.1, reach ^ 2 - delta.X ^ 2 - delta.Z ^ 2)))
		end
		root.Transform -= up * drop * plant
		base -= up * drop * plant

		hands(rec, c, j, base, t)
		for i = 0, 1 do
			leg(base, s, j, i, ground, plant)
		end
	end
end
return { pose = perform, solve = solve, owns = owns }
