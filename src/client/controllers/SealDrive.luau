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

-- Poses are in radians and rig scales. After t=1 keys use seconds from the actual downbeat.
local ready = pose(-0.09, 0.03, 0.09, -0.14, 0, 0.1, 0.42, 0.36, 0.54, 0.81, 0.42, 0.44, 0.32, 0.14)
local cleave = {
	{ 0, ready },
	{ 0.24, pose(-0.35, -0.08, 0.19, -0.53, -0.12, 0.16, -0.46, 1.14, 0.83, 1.0, 0.37, 0.5, 0.68, 0.28) },
	{ 0.51, pose(-0.25, -0.15, -0.06, -0.69, 0.12, 0.09, 2.33, 0.53, 0.95, 1.17, 0.29, 0.25, 0.57, 0.15) },
	{ 0.84, pose(-0.26, -0.22, -0.13, -0.78, 0.18, 0.1, 2.76, 0.32, 0.58, 1.25, 0.3, 0.16, 0.54, 0.15) },
	{ 0.94, pose(-0.18, 0.09, 0.02, -0.38, 0.12, 0.13, 2.52, 0.31, 0.52, 1.04, 0.5, 0.21, 0.6, 0.16) },
	{ 1, pose(-0.56, 0.43, 0.68, 0.48, -0.25, -0.21, 0.53, 0.17, 0.16, 0.34, 0.86, 0.37, 1.16, -0.13) },
	{ 1.14, pose(-0.63, 0.51, 0.72, 0.69, -0.28, -0.18, 0.12, 0.29, 0.19, 0.12, 0.9, 0.32, 1.2, -0.24) },
	{ 1.51, pose(-0.43, 0.28, 0.45, 0.5, -0.12, -0.17, 0.3, 0.31, 0.44, 0.41, 0.64, 0.31, 0.87, -0.09) },
	{ 2.39, ready },
}
local crown = {
	{ 0, ready },
	{ 0.25, pose(-0.42, -0.05, 0.35, 0, 0, 0.35, 0.62, 0.64, 1.24, 0.6, 0.64, 1.15, 0.94, 0.49) },
	{ 0.55, pose(-0.1, 0, -0.14, 0.06, 0, -0.21, 1.74, 1.24, 0.56, 1.66, 1.24, 0.46, 0.3, 0.31) },
	{ 0.88, pose(-0.01, -0.12, -0.23, 0, 0, -0.33, 2.66, 0.58, 0.34, 2.62, 0.58, 0.34, 0.19, 0.11) },
	{ 1, pose(-0.32, 0.18, 0.3, 0, 0, -0.21, 0.88, 1.53, 0.15, 0.8, 1.53, 0.15, 0.84, 0) },
	{ 1.26, pose(-0.5, 0.23, 0.51, 0, 0, -0.17, 0.24, 1.11, 0.13, 0.17, 1.1, 0.22, 1.1, 0) },
	{ 1.77, pose(-0.26, 0.21, 0.14, 0, 0, -0.27, 1.07, 0.44, 1.4, 1.03, 0.52, 1.35, 0.53, 0.27) },
	{ 2.59, ready },
}
local close = {
	{ 0, ready },
	{ 0.33, pose(-0.4, -0.12, 0.23, 0.47, -0.23, 0.1, -0.53, 0.79, 0.81, 1.13, 0.73, 0.42, 0.86, 0.41) },
	{ 0.69, pose(-0.18, -0.16, -0.18, 0.64, -0.32, 0.04, 0.22, 1.44, 0.84, 2.29, 0.65, 0.35, 0.5, 0.16) },
	{ 0.92, pose(-0.21, -0.21, -0.13, 0.59, -0.25, 0.03, 0.77, 1.59, 0.78, 2.48, 0.57, 0.33, 0.58, 0.1) },
	{ 1, pose(-0.58, 0.39, 0.71, -0.32, 0.24, -0.24, 1.74, 1.13, 0.8, 0.19, 0.31, 0.1, 1.23, 0.19) },
	{ 1.23, pose(-0.39, 0.1, 0.3, -0.59, 0.22, -0.12, 1.82, 0.93, 1.45, 0.45, 0.52, 0.22, 0.84, 0.25) },
	{ 1.4, pose(-0.47, 0.55, 0.48, 0.49, -0.18, -0.2, 1.34, 0.12, 0.07, 0.37, 0.92, 0.21, 0.96, -0.13) },
	{ 1.64, pose(-0.37, 0.06, 0.07, 0.6, -0.23, -0.15, 1.67, 0.57, 0.65, 0.29, 0.87, 0.37, 0.78, -0.24) },
	{ 2.18, pose(-0.43, -0.12, 0.28, 0.14, 0.07, 0.22, 0.38, 0.37, 1.22, 0.67, 0.32, 0.54, 0.97, 0.12) },
	{ 3.04, ready },
}
local tracks = {
	["SpireSealkeeper.SealCleave"] = cleave,
	["SpireSealkeeper.RecedingCrown"] = crown,
	["SpireSealkeeper.ClosingSeal"] = close,
}
local function blend(out, a, b, u)
	u = math.clamp(u, 0, 1)
	u = u * u * (3 - 2 * u)
	for j = 1, 26 do
		out[j] = a[j] + (b[j] - a[j]) * u
	end
end

local wings = require(workspace.Tower.Systems.YardProduction.SealWings)
local function perform(rec, now)
	local m = rec.model
	if not rec.guardian or m:GetAttribute("EnemyTemplate") ~= "SpireSealkeeper" then
		return false
	end
	local c = rec.cast
	local keys = c and tracks[c.key]
	if not keys then
		wings.update(m, now)
		return false
	end
	local age = now - c.impact
	local t = if age < 0 then math.clamp((now - c.start) / math.max(0.01, c.impact - c.start), 0, 1) else 1 + age
	t = math.max(t, c.sealTime or 0)
	c.sealTime = t
	wings.update(m, now, c.key, t, age)
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			local p = rec.target
			blend(p, a[2], b[2], (t - a[1]) / (b[1] - a[1]))
			local hold = math.sin(math.pi * math.min(1, t))
			p[1] -= 0.09 * hold
			p[6] += 0.09 * hold
			p[18] += 0.04 * math.sin(now * 10) * hold
			return true, if t > 0.89 then 48 else 14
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
	local boot = CFrame.new(sign * s * 0.66, ground + sole, sign * s * 0.31) * CFrame.Angles(0, -sign * 0.12, 0)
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
	if not j[7] or rec.model:GetAttribute("EnemyTemplate") ~= "SpireSealkeeper" then
		return
	end
	local c = rec.cast
	local t = c and c.sealTime
	local foot = rec.root:FindFirstChild("GroundFX")
	local ground = if foot then foot.Position.Y else -rec.scale * 3
	local plant = if t then 1 else smooth(rec.plant)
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
			local b = Vector3.new(sign * s * 0.66, ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y, sign * s * 0.31)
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
return { pose = perform, solve = solve }
