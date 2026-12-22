-- Meridian's robe follows the gaze. The hat and eye orbit ride the neck.
local Drive = {}
local v, cf = Vector3.new, CFrame.new
local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function lift(t, a, b)
	return ease((t - a) / (b - a))
end
local poses =
	{ ["MeridianSeer.MeridianSight"] = 1, ["MeridianSeer.SteppedOrbit"] = 2, ["MeridianSeer.FallingMarkers"] = 3 }
function Drive.pose(rec, now)
	local c = rec.cast
	local mode = c and poses[c.key]
	if not mode then
		return false
	end
	local elapsed = now - c.impact
	local t = math.max(c.phaseSeer or 0, math.clamp((now - c.start) / math.max(0.05, c.impact - c.start), 0, 1))
	c.phaseSeer = t
	local settle = 1 - lift(now - c.ending, 0.16, c.recover)
	local weight = lift(t, 0, 0.32) * settle
	local press = lift(t, 0.72, 0.994)
	local head = lift(t, 0.02, 0.25)
	local torso = lift(t, 0.15, 0.51)
	local hip = lift(t, 0.32, 0.71)
	local arc = math.sin(math.pi * t)
	local snap = math.sin(math.pi * lift(elapsed, -0.1, 0.36))
	local q = rec.target
	local function set(n, x)
		q[n] += (x - q[n]) * weight
	end
	set(1, -0.39 - 0.41 * arc - 0.19 * press - 0.2 * snap)
	set(2, -0.14 * hip + 0.47 * press)
	set(3, 0.18 - 0.3 * arc + 0.32 * press + 0.1 * snap)
	set(4, -0.53 * torso + 0.92 * press)
	set(5, -0.21 * arc + 0.19 * press)
	set(6, 0.23 * arc - 0.14 * press)
	set(7, 0.59 * head - 0.91 * press)
	set(26, -0.22 * hip + 0.42 * lift(t, 0.67, 0.92))
	set(22, 0.63 + 0.33 * snap)
	set(23, 0.71 + 0.23 * snap)
	set(11, 1.15 * head - 0.95 * press)
	set(12, 0.57 + 0.32 * arc)
	set(19, 0.64 - 0.42 * press)
	if mode == 2 then
		set(4, -0.83 * torso + 1.32 * press)
		set(5, 0.18 * arc - 0.28 * press)
		set(6, -0.35 * arc + 0.36 * press)
		set(11, 0.23 + 1.15 * arc - 0.72 * press)
		set(12, 0.4 + 1.45 * torso - 0.87 * press)
		set(19, 0.49 - 0.33 * arc)
		set(3, 0.08 - 0.33 * arc + 0.53 * press)
	elseif mode == 3 then
		local nod = math.sin(math.pi * lift(elapsed, -0.22, 0.12)) + math.sin(math.pi * lift(elapsed, 0.12, 0.51))
		set(6, -0.37 * torso + 0.8 * nod + 0.19 * press)
		set(3, -0.17 * arc + 0.24 * nod)
		set(7, 0.55 * head - 0.72 * lift(t, 0.49, 0.72) + 0.34 * lift(elapsed, 0.02, 0.25))
		set(11, 0.6 + 1.61 * torso - 1.4 * press)
		set(12, 0.99 + 0.24 * arc)
		set(19, 0.75 - 0.51 * press)
	end
	c.seerWeight = weight
	return true, if t > 0.8 then 58 else 24
end
-- Adapted from RaidDrive. Use the measured joint lengths on this rig.
local forward = -Vector3.zAxis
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
local function leg(base, s, j, i, ground, plant, step, plantForward)
	local sign = if i == 0 then 1 else -1
	local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
	local top = base * hip.C0
	local l1 = (knee.C0.Position - hip.C1.Position).Magnitude
	local l2 = (ankle.C0.Position - knee.C1.Position).Magnitude
	local sole = ankle.Part1.Size.Y * 0.5
	local boot = CFrame.new(
		sign * s * 0.66,
		ground + sole + (if i == 0 then step * s * 0.5 else 0),
		sign * s * 0.16 - (if i == 0 then plantForward * s * 0.75 else 0)
	) * CFrame.Angles(0, -sign * 0.12, 0)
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
	local cross = a:Cross(b)
	if cross.Magnitude < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(cross.Unit, math.atan2(cross.Magnitude, a:Dot(b)))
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

function Drive.solve(rec, now)
	local j, c = rec.joints, rec.cast
	if not c or not j[7] then
		return
	end
	local mode = poses[c.key]
	local t, s = c.phaseSeer, rec.scale
	local w = c.seerWeight
	if not mode or not t or w < 0.001 then
		return
	end
	local orb = rec.model:FindFirstChild("StaffOrb")
	local pole = rec.model:FindFirstChild("StaffPole")
	local foot = rec.root:FindFirstChild("GroundFX")
	if not orb or not pole or not foot then
		return
	end
	local ground = foot.Position.Y
	local root = j[1]
	local base = root.C0 * root.Transform * root.C1:Inverse()
	local chest = base * j[7].C0 * j[7].Transform * j[7].C1:Inverse()
	local skull = chest * j[2].C0 * j[2].Transform * j[2].C1:Inverse()
	local eye = skull.Position + skull.LookVector * (0.92 * s)
	local hand = j[10].Part1
	local tip = hand.CFrame:PointToObjectSpace(orb.CFrame.Position)
	local heel = hand.CFrame:PointToObjectSpace((pole.CFrame * cf(0, -pole.Size.Y * 0.5, 0)).Position)
	local pulse = math.sin(math.pi * lift(now - c.impact, -0.08, 0.45))
	local shoot = lift(t, 0.765, 0.995)
	local arc = math.sin(math.pi * t)
	local held = v(1.65, -0.5, -0.64) * s
	local direction = v(0.21, 0.9, -0.3).Unit
	if mode == 1 then
		-- Fold the staff across the body and align the crystal with the eye.
		local aligned = eye + v(0.58, -0.14, -0.18) * s
		local axisToEye = v(-0.61, 0.54, -0.575).Unit
		held = held:Lerp(aligned - axisToEye * tip.Magnitude, lift(t, 0.12, 0.48))
		direction = direction:Lerp(axisToEye, lift(t, 0.1, 0.42))
		held = held:Lerp(v(0.46, 0.05, -1.38) * s, shoot)
		direction = direction:Lerp(v(-0.18, -0.66 - 0.12 * pulse, -1), shoot)
	elseif mode == 2 then
		local plant = lift(t, 0.78, 0.993)
		held = v(1.7 + 1.12 * arc, -0.82 + 1.35 * arc, -0.5 - 0.48 * arc) * s
		held = held:Lerp(v(1.67 * s, ground - heel.Y, -1.37 * s), plant)
		direction = v(0.56 * arc, 0.91, -0.42 * arc).Unit
		if plant > 0.98 then
			direction = tip.Unit
		end
	else
		held = held:Lerp(v(1.42, 0.59, -1.12) * s, lift(t, 0.12, 0.64))
		held = held:Lerp(v(1.34, -0.29, -1.39) * s, shoot)
		direction = v(0.13, 0.33, -0.72 - 0.51 * shoot - 0.26 * lift(now - c.impact, 0.1, 0.3)).Unit
	end
	local goal = cf(held) * rotate(tip.Unit, direction.Unit)
	glove(rec, j, chest, 0, goal, w)
	local step = if mode == 2 then math.sin(math.pi * lift(t, 0.52, 0.89)) else 0
	for i = 0, 1 do
		leg(
			base,
			s,
			j,
			i,
			ground,
			w,
			step,
			if mode == 2 then lift(t, 0.5, 0.9) * (1 - lift(now - c.impact, 0.35, 1.28)) else 0
		)
	end
end
return Drive
