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
local function leg(base, s, j, i, ground, plant, width)
	local sign = if i == 0 then 1 else -1
	local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
	local top = base * hip.C0
	local l1 = (knee.C0.Position - hip.C1.Position).Magnitude
	local l2 = (ankle.C0.Position - knee.C1.Position).Magnitude
	local sole = ankle.Part1.Size.Y * 0.5
	local boot = CFrame.new(sign * s * width, ground + sole, sign * s * 0.16) * CFrame.Angles(0, -sign * 0.12, 0)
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
-- Purge Overseer. Normalized server wind-up and recovery, in separate intervals.
local function frame(t, y, z, lean, turn, roll, mask, arm, spread, bend, wrist, left, out, elbow, twist)
	local p = pose(y, z, lean, turn, roll, mask, arm, spread, bend, left, out, elbow, 0.72, twist)
	p[20] = wrist
	p[21] = -0.22
	return { t, p }
end
local rest = frame(0, -0.17, 0.04, 0.22, -0.16, -0.08, 0.1, 0.38, 0.3, 0.83, 0.05, 0.37, 0.38, 0.86, 0.16)
local last = { 2, rest[2] }
local jet = {
	rest,
	frame(0.29, -0.38, -0.19, 0.07, -0.6, -0.21, -0.19, 0.16, 0.75, 1.51, -0.24, 1.19, -0.11, 1.21, 0.44),
	frame(0.63, -0.39, -0.25, -0.24, -0.82, -0.32, 0.37, 0.4, 0.54, 1.84, -0.54, 1.52, -0.33, 0.92, 0.37),
	frame(0.86, -0.46, -0.3, -0.31, -0.9, -0.24, 0.42, 0.52, 0.45, 1.95, -0.47, 1.56, -0.42, 0.78, 0.17),
	frame(1, -0.45, 0.42, 0.4, 0.38, 0.14, -0.22, 1.33, 0.12, 0.18, 0.02, 1.13, -0.48, 0.52, 0.04),
	frame(1.21, -0.49, -0.39, -0.23, 0.12, -0.17, 0.26, 1.83, 0.16, 0.46, -0.17, 1.25, -0.31, 0.6, 0.19),
	frame(1.51, -0.31, -0.16, -0.06, 0.15, -0.07, 0.18, 1.59, 0.11, 0.48, -0.18, 1.28, -0.36, 0.44, 0.07),
	last,
}
local storm = {
	rest,
	frame(0.31, -0.38, 0.18, 0.39, -0.4, 0.22, 0.21, 0.76, 0.72, 1.24, -0.62, 0.31, 0.69, 1.38, 0.59),
	frame(0.56, -0.14, 0, -0.19, -0.61, 0.33, -0.37, 2.29, 0.67, 0.65, -0.92, -0.45, 0.75, 0.91, 0.64),
	frame(0.85, -0.07, -0.15, -0.24, -0.74, 0.42, -0.24, 2.66, 0.47, 0.44, 1.21, -0.59, 0.63, 1.07, -0.52),
	frame(1, -0.56, 0.49, 0.66, 0.49, -0.48, -0.18, 0.36, 0.26, 1.43, 0.82, -0.65, 1.05, 0.34, -0.36),
	frame(1.18, -0.62, 0.45, 0.79, 0.7, -0.47, -0.34, -0.34, 0.38, 1.02, 0.37, 0.48, 1.14, 0.32, -0.23),
	frame(1.55, -0.29, 0.09, 0.16, 0.01, 0.21, -0.18, 0.82, 0.41, 1.16, -0.49, 0.34, 0.35, 0.98, 0.46),
	last,
}
local shell = {
	rest,
	frame(0.29, -0.48, 0.19, 0.56, 0.42, -0.44, 0.3, 0.54, 1.12, 1.58, 0.42, 0.21, 0.75, 1.61, 0.45),
	frame(0.62, -0.51, 0.06, 0.59, 0.27, -0.34, 0.18, 0.81, 1.58, 1.67, 0.2, 0.75, 1.48, 1.52, 0.39),
	frame(0.87, -0.61, -0.14, 0.88, -0.26, -0.17, 0.25, 1.07, 0.81, 1.95, -0.48, 1.08, 0.81, 1.96, 0.21),
	frame(1, -0.48, -0.37, -0.42, 0.12, 0.01, -0.34, 0.14, 1.71, 0.17, 0.02, 0.14, 1.71, 0.17, -0.26),
	frame(1.19, -0.31, -0.31, -0.62, 0.21, 0.15, -0.39, 0.38, 1.93, 0.21, 0.31, 0.35, 1.91, 0.24, -0.35),
	frame(1.56, -0.52, 0.15, 0.46, -0.1, -0.11, 0.24, 0.33, 0.74, 0.41, -0.13, 0.38, 0.64, 0.61, 0.25),
	last,
}
local tracks = {
	["PurgeOverseer.FilterPurge"] = jet,
	["PurgeOverseer.SettlingCloud"] = storm,
	["PurgeOverseer.PressureDome"] = shell,
}
local function perform(rec, now)
	local m, c = rec.model, rec.cast
	if not c or not tracks[c.key] or m:GetAttribute("EnemyTowerFloor") ~= 12 or m:GetAttribute("EnemyDefeated") then
		return false
	end
	local keys = tracks[c.key]
	local t = if now < c.impact
		then (now - c.lock) / math.max(0.01, c.impact - c.lock)
		else 1 + (now - c.impact) / math.max(0.1, c.recover)
	t = math.max(c.pressurePhase or 0, t)
	c.pressurePhase = t
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			local u = smooth((t - a[1]) / (b[1] - a[1]))
			local p = rec.target
			for j = 1, 26 do
				p[j] = a[2][j] + (b[2][j] - a[2][j]) * u
			end
			local breath = math.sin(t * math.pi * 6) * math.sin(math.pi * math.min(t, 1)) ^ 2
			p[1] += 0.063 * breath
			p[3] -= 0.105 * breath
			p[6] += 0.16 * breath
			p[18] += 0.14 * breath
			return true, if t > 0.86 and t < 1.23 then 46 else 15
		end
	end
	return false
end
local function solve(rec)
	local j, c = rec.joints, rec.cast
	if not c or not j[7] then
		return
	end
	local foot = rec.root:FindFirstChild("GroundFX")
	local ground = if foot then foot.Position.Y else -rec.scale * 3
	local width = 0.69
	if tracks[c.key] == shell then
		width += 0.41 * math.sin(math.pi * math.min(1, c.pressurePhase / 2)) ^ 2
	end
	local root = j[1]
	local base = root.C0 * root.Transform * root.C1:Inverse()
	local s = rec.scale
	local drop = 0
	for i = 0, 1 do
		local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
		local a = (base * hip.C0).Position
		local sign = 1 - 2 * i
		local b = Vector3.new(sign * s * width, ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y, sign * s * 0.16)
		local reach = (knee.C0.Position - hip.C1.Position).Magnitude
			+ (ankle.C0.Position - knee.C1.Position).Magnitude
			- 0.012
		local d = b - a
		drop = math.max(drop, -d.Y - math.sqrt(math.max(0.1, reach ^ 2 - d.X ^ 2 - d.Z ^ 2)))
	end
	root.Transform -= up * drop
	for i = 0, 1 do
		leg(base - up * drop, s, j, i, ground, 1, width)
	end
end
return { pose = perform, solve = solve }
