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

-- Heavy braced stance. The pitch at the elbow is solved separately so that
-- forearm-mounted shields remain upright as each shoulder extends.
local ready = pose(-0.13, 0.04, 0.12, -0.12, 0.01, 0.08, 0.36, 0.31, 0.24, 0.46, 0.29, 0.22, 0.43, 0.08)
local drive = {
	{ 0, ready },
	{ 0.18, pose(-0.24, -0.11, 0.25, -0.30, -0.06, 0.14, 0.57, 0.28, 0.34, 0.17, 0.36, 0.23, 0.62, 0.02) },
	{ 0.56, pose(-0.49, -0.29, 0.41, -0.56, -0.14, 0.12, 0.56, 0.48, 0.45, -0.24, 0.54, 0.2, 1, 0.16) },
	{ 0.87, pose(-0.54, -0.34, 0.37, -0.67, -0.11, 0.06, 0.62, 0.47, 0.47, -0.34, 0.6, 0.2, 1.06, 0.21) },
	{ 1, pose(-0.36, 0.47, 0.42, 0.54, 0.08, -0.13, 1.85, 0.14, 0.2, -0.5, 0.66, 0.33, 0.74, -0.08) },
	{ 1.10, pose(-0.43, 0.56, 0.45, 0.65, 0.12, -0.17, 1.94, 0.14, 0.23, -0.61, 0.69, 0.42, 0.78, -0.11) },
	{ 1.48, pose(-0.26, 0.2, 0.26, 0.24, 0.03, 0.09, 0.96, 0.24, 0.14, 0.34, 0.31, 0.25, 0.56, 0.06) },
	{ 2, ready },
}
local hammer = {
	{ 0, ready },
	{ 0.19, pose(-0.45, 0.17, 0.42, 0.03, 0.11, 0.27, 0.37, 0.56, 0.4, 0.08, 0.39, 0.32, 1, 0.13) },
	{ 0.53, pose(-0.08, -0.06, -0.16, 0.12, 0.09, -0.26, 1.91, 0.81, 0.16, 1.74, 0.87, 0.21, 0.35, 0.08) },
	{ 0.84, pose(0, -0.12, -0.31, -0.06, -0.07, -0.41, 2.38, 0.63, 0.3, 2.49, 0.57, 0.34, 0.12, 0.06) },
	{ 0.90, pose(-0.04, 0.05, -0.16, 0.01, 0.04, -0.26, 2.36, 0.62, 0.29, 2.25, 0.55, 0.24, 0.27, 0.02) },
	{ 1, pose(-0.72, 0.44, 0.73, 0.12, 0.09, -0.16, 0.69, 0.62, 0.1, 0.81, 0.56, 0.15, 1.35, 0.04) },
	{ 1.09, pose(-0.79, 0.35, 0.76, 0.05, -0.01, -0.13, 0.52, 0.5, 0.14, 0.58, 0.51, 0.19, 1.46, 0.05) },
	{ 1.45, pose(-0.46, 0.14, 0.43, -0.16, -0.09, 0.07, 0.22, 0.39, 0.39, 0.56, 0.3, 0.17, 0.94, 0.05) },
	{ 2, ready },
}
local split = {
	{ 0, ready },
	{ 0.26, pose(-0.37, 0.02, 0.32, -0.06, 0.09, 0.08, 0.68, 1.01, 0.22, 0.57, 0.82, 0.26, 0.94, 0.16) },
	{ 0.63, pose(-0.21, -0.29, -0.15, 0.11, -0.06, -0.04, 0.04, 1.32, 0.32, 0.18, 1.38, 0.3, 0.65, 0.16) },
	{ 0.88, pose(-0.36, -0.35, -0.08, -0.05, 0.05, 0.04, -0.32, 1.26, 0.32, -0.18, 1.23, 0.32, 0.88, 0.12) },
	{ 1, pose(-0.51, 0.52, 0.52, 0.01, 0.02, -0.16, 1.71, 0.92, 0.12, 1.71, 0.92, 0.12, 1.04, -0.14) },
	{ 1.08, pose(-0.55, 0.54, 0.57, 0, -0.02, -0.21, 1.82, 0.94, 0.11, 1.86, 0.94, 0.11, 1.1, -0.18) },
	{ 1.44, pose(-0.32, 0.13, 0.28, 0.12, 0.02, 0.05, 0.77, 0.75, 0.42, 0.98, 0.68, 0.4, 0.75, 0.06) },
	{ 2, ready },
}
local tracks = {
	["ButtressColossus.ButtressDrive"] = drive,
	["ButtressColossus.Counterweight"] = hammer,
	["ButtressColossus.TwinPress"] = split,
}
local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function poseCast(rec, now)
	local c = rec.cast
	local keys = c and tracks[c.key]
	if not keys then
		return false
	end
	local dt = now - c.impact
	local t = if dt < 0 then (now - c.lock) / math.max(0.01, c.impact - c.lock) else 1 + dt / c.recover
	-- Delays can extend the held pose but never unload a shoulder.
	t = math.max(t, c.spanTime or 0)
	c.spanTime = t
	local p = rec.target
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] or i == #keys then
			local u = ease((t - a[1]) / (b[1] - a[1]))
			for k = 1, 26 do
				p[k] = a[2][k] + u * (b[2][k] - a[2][k])
			end
			break
		end
	end
	local shock = math.sin(math.pi * math.clamp(dt / 0.22, 0, 1))
	p[1] -= 0.15 * shock
	p[3] += 0.09 * shock
	p[6] -= 0.12 * shock
	for i = 0, 1 do
		local lag = math.max(0, dt - 0.045 - 0.074 * i)
		local recoil = math.sin(lag * 22) * math.exp(-lag * 5.6)
		p[8 + i * 3] -= 0.17 * recoil
		p[9 + i * 3] += 0.08 * recoil
		p[18 + i] += 0.18 * recoil
	end
	return true, if dt > -0.39 and dt < 0.32 then 48 else 15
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
	local boot = CFrame.new(sign * s * 0.78, ground + sole, sign * s * 0.38) * CFrame.Angles(0, -sign * 0.12, 0)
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
local function solve(rec, now)
	local j = rec.joints
	if not j[7] or rec.model:GetAttribute("EnemyTowerFloor") ~= 16 then
		return
	end
	local c = rec.cast
	local t = c and c.spanTime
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
			local b = Vector3.new(sign * s * 0.78, ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y, sign * s * 0.38)
			local reach = (knee.C0.Position - hip.C1.Position).Magnitude
				+ (ankle.C0.Position - knee.C1.Position).Magnitude
				- 0.012
			local delta = b - a
			drop = math.max(drop, -delta.Y - math.sqrt(math.max(0.1, reach ^ 2 - delta.X ^ 2 - delta.Z ^ 2)))
		end
		root.Transform -= up * drop * plant
		base -= up * drop * plant

		local chest = base * j[7].C0 * j[7].Transform * j[7].C1:Inverse()
		local key = tracks[c.key]
		local brace = ease(t / 0.29) * (1 - ease((t - 1.52) / 0.46))
		local release = ease((t - 0.88) / 0.12) * (1 - ease((t - 1.17) / 0.48))
		for i = 0, 1 do
			leg(base, s, j, i, ground, plant)
			local sign = 1 - 2 * i
			local shoulder, elbow = j[3 + i], j[8 + i]
			local upper = chest * shoulder.C0 * shoulder.Transform * shoulder.C1:Inverse()
			local lag = math.max(0, now - c.impact - 0.075 - 0.072 * i)
			local pitch = 0.13 * math.sin(21 * lag) * math.exp(-lag * 5)
			local cant = if key == split then 0.31 * (1 - release) elseif key == hammer then 0.23 else 0.08
			local dip = if key == hammer
				then -0.17 * release + 0.32 * math.sin(math.pi * math.min(1, t))
				else -0.09 * release
			local forearm = CFrame.Angles(pitch + dip, sign * (0.3 - cant), sign * (0.12 - 0.09 * release))
			elbow.Transform =
				elbow.Transform:Lerp((upper * elbow.C0).Rotation:Inverse() * forearm * elbow.C1.Rotation, brace)
		end
	end
end
return { pose = poseCast, solve = solve }
