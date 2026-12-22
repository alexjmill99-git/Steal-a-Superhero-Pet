-- Cues are normalized within the existing cast. Positive pitch brings the glove forward.
local function pose(y, f, bend, turn, roll, head, r, ro, re, l, lo, le, knee, twist)
	return {
		y,
		f,
		bend,
		turn,
		roll,
		head,
		-turn * 0.66,
		r,
		ro,
		twist,
		l,
		lo,
		-twist,
		0.06,
		0.14,
		-0.08,
		0.16,
		re,
		le,
		-0.14,
		-0.08,
		knee,
		knee * 0.85,
		knee * 0.4,
		knee * 0.4,
		turn * 0.16,
	}
end
-- Measured in units of the real warning and recovery. Pitch, spread, elbow in radians.
local ready = pose(-0.09, 0.02, 0.08, -0.1, 0, 0.07, 0.54, 0.32, 0.97, 0.75, 0.32, 0.79, 0.35, 0.08)
local tracks = {
	["GildedConductor.GroundBolt"] = {
		{ 0, ready },
		{ 0.16, pose(-0.28, 0.12, 0.24, -0.39, -0.16, 0.02, 0.46, 0.62, 1.55, 1.15, 0.23, 0.59, 0.83, 0.28) },
		{ 0.4, pose(-0.07, -0.08, -0.15, -0.57, 0.29, -0.27, 2.61, 0.51, 0.74, 0.64, 0.62, 0.91, 0.27, 0.31) },
		{ 0.78, pose(-0.11, -0.15, -0.23, -0.72, 0.38, -0.05, 2.88, 0.44, 0.36, 0.32, 0.87, 0.56, 0.39, 0.33) },
		{ 0.89, pose(-0.15, -0.17, -0.19, -0.61, 0.32, 0.14, 2.86, 0.34, 0.54, 0.25, 0.92, 0.55, 0.42, 0.29) },
		{ 1, pose(-0.49, 0.39, 0.52, 0.59, -0.34, -0.16, 0.94, 0.12, 0.19, -0.41, 0.82, 0.35, 1.04, -0.19) },
		{ 1.1, pose(-0.59, 0.42, 0.63, 0.67, -0.3, -0.23, 0.59, 0.23, 0.2, -0.59, 0.71, 0.42, 1.18, -0.16) },
		{ 1.45, pose(-0.31, 0.23, 0.25, 0.28, -0.15, 0.07, 1.06, 0.45, 0.74, 0.3, 0.61, 0.66, 0.68, 0.13) },
		{ 2, ready },
	},
	["GildedConductor.ConductorLane"] = {
		{ 0, ready },
		{ 0.23, pose(-0.21, 0.06, 0.19, -0.46, 0.14, 0.02, 1.34, 0.31, 0.94, 1.46, 0.44, 0.88, 0.66, 0.23) },
		{ 0.55, pose(-0.42, -0.02, 0.19, -0.98, -0.22, -0.06, 0.42, 1.28, 0.77, 1.63, 0.65, 0.47, 1.06, 0.43) },
		{ 0.83, pose(-0.48, -0.16, 0.08, -1.17, -0.28, 0.06, 0.2, 1.14, 1.47, 1.45, 0.29, 1.24, 1.1, 0.47) },
		{ 1, pose(-0.34, 0.52, 0.2, 0.51, 0.18, -0.07, 1.54, -0.19, 0.08, -0.04, 1.28, 0.44, 0.82, -0.35) },
		{ 1.15, pose(-0.4, 0.37, 0.3, 0.98, 0.26, -0.09, 1.31, -0.65, 0.39, -0.32, 1.12, 0.41, 0.9, -0.42) },
		{ 1.56, pose(-0.19, 0.14, 0.17, 0.43, 0.11, 0.01, 0.85, 0.1, 1.19, 0.08, 0.84, 0.33, 0.53, 0.19) },
		{ 2, ready },
	},
	["GildedConductor.CrownDischarge"] = {
		{ 0, ready },
		{ 0.18, pose(-0.48, 0.18, 0.4, 0.04, 0, 0.17, 0.96, -0.39, 1.46, 1.02, -0.4, 1.45, 1.16, 0.12) },
		{ 0.42, pose(-0.13, 0.01, -0.09, -0.06, 0, -0.19, 0.41, 1.68, 0.43, 0.44, 1.66, 0.4, 0.49, 0.15) },
		{ 0.72, pose(0.04, -0.1, -0.26, 0.08, 0.02, -0.36, 2.73, 0.89, 0.38, 2.66, 0.96, 0.34, 0.11, 0.19) },
		{ 0.88, pose(0.09, -0.09, -0.3, 0.05, 0, -0.24, 2.89, 0.81, 0.41, 2.88, 0.8, 0.42, 0.13, 0.2) },
		{ 1, pose(-0.61, 0.26, 0.48, 0, 0, -0.13, 0.67, 1.11, 0.18, 0.64, 1.15, 0.19, 1.14, -0.16) },
		{ 1.09, pose(-0.69, 0.37, 0.58, 0, 0, -0.26, 0.29, 0.93, 0.11, 0.24, 0.97, 0.19, 1.24, -0.21) },
		{ 1.46, pose(-0.36, 0.09, 0.19, 0, 0, 0.11, 0.24, 1.29, 0.36, 0.23, 1.25, 0.41, 0.77, -0.04) },
		{ 1.8, pose(-0.1, 0, 0.05, -0.05, 0, 0.02, 0.21, 0.48, 0.46, 0.22, 0.45, 0.56, 0.39, 0.13) },
		{ 2, ready },
	},
}
local function owns(rec)
	return rec.guardian
		and rec.model:GetAttribute("EnemyTemplate") == "GildedConductor"
		and rec.cast
		and tracks[rec.cast.key] ~= nil
end
local function conduct(rec, now)
	local c = rec.cast
	local track = tracks[c.key]
	local m = rec.model
	local lock = m:GetAttribute("EnemyCastLockAt") or c.start
	local t = if now < c.impact
		then (now - lock) / math.max(0.01, c.impact - lock)
		else 1 + (now - c.impact) / (c.recover + 0.115)
	t = math.clamp(math.max(t, c.conductPhase or 0), 0, 2)
	c.conductPhase = t
	for i = 2, #track do
		local a, b = track[i - 1], track[i]
		if t <= b[1] then
			local u = (t - a[1]) / (b[1] - a[1])
			u = u * u * (3 - 2 * u)
			local p = rec.target
			for j = 1, 26 do
				p[j] = a[2][j] + (b[2][j] - a[2][j]) * u
			end
			local flick = math.sin(math.pi * math.clamp((t - 0.83) / 0.26, 0, 1))
			local settle = math.sin(math.pi * math.clamp((t - 1.13) / 0.77, 0, 1))
			p[20] += 0.44 * math.sin(math.pi * math.min(t, 1)) - 0.68 * flick + 0.36 * settle
			p[21] += 0.31 * settle - 0.48 * flick
			p[6] += 0.11 * flick
			return true, if math.abs(t - 1) < 0.15 then 48 else 21
		end
	end
	return false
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
local function solve(rec, _now)
	local j = rec.joints
	if not j[7] then
		return
	end
	local foot = rec.root:FindFirstChild("GroundFX")
	local ground = if foot then foot.Position.Y else -rec.scale * 3
	local plant = smooth(rec.plant)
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
		for i = 0, 1 do
			leg(base, s, j, i, ground, plant)
		end
	end
end
return { pose = conduct, solve = solve, owns = owns }
