-- Furnace Warden. Use the same R15 joint order and two-link math as RaidDrive.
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

local ready = pose(-0.13, 0.04, 0.19, -0.18, -0.025, 0.12, 0.53, 0.36, 1.1, 0.68, 0.27, 0.83, 0.52, 0.14)
-- The pelvis arrives first, followed by the forging shoulder. Last column is
-- the pelvis counterturn. Times 0..1 are the lock, 1..2 are the recovery.
local tracks = {
	["FurnaceWarden.FurnaceLane"] = {
		{ 0, ready },
		{ 0.22, pose(-0.28, 0.1, 0.26, -0.32, -0.11, 0.13, 0.3, 0.35, 1.29, 1.06, 0.24, 0.9, 0.6, 0.1) },
		{ 0.54, pose(-0.4, -0.13, 0.14, -0.86, -0.08, 0.21, -0.08, 0.29, 1.87, 1.29, 0.16, 0.54, 1, 0.26) },
		{ 0.87, pose(-0.43, -0.18, 0.16, -0.99, -0.14, 0.09, -0.19, 0.24, 1.96, 1.4, 0.12, 0.38, 1, 0.27) },
		{ 0.949, pose(-0.52, 0.07, 0.33, -0.48, 0.07, 0.14, 0.64, 0.22, 1.49, 0.72, 0.39, 0.69, 1.1, 0.23) },
		{ 1, pose(-0.39, 0.61, 0.47, 0.71, 0.17, -0.16, 1.85, 0.04, 0.09, -0.72, 0.36, 0.71, 0.92, 0.08) },
		{ 1.11, pose(-0.5, 0.64, 0.51, 0.82, 0.13, -0.24, 1.71, 0.09, 0.21, -0.82, 0.21, 0.33, 1, 0.1) },
		{ 1.32, pose(-0.28, 0.24, 0.31, 0.32, -0.05, 0.27, 1.29, 0.34, 0.75, 0.01, 0.35, 0.63, 0.62, 0.1) },
		{ 1.64, pose(-0.27, 0.19, 0.34, -0.05, 0.08, 0.14, 0.57, 0.28, 1.09, 0.22, 0.14, 0.5, 0.77, 0.1) },
		{ 2, ready },
	},
	["FurnaceWarden.VentBurst"] = {
		{ 0, ready },
		{ 0.29, pose(-0.69, 0.27, 0.48, 0.01, 0.02, 0.31, 0.17, 0.85, 0.52, 0.17, 0.85, 0.52, 1.48, 0.34) },
		{ 0.53, pose(-0.44, 0.12, 0.21, -0.19, 0.15, -0.03, 0.53, 1.23, 0.64, 0.59, 1.18, 0.41, 1.2, 0.42) },
		{ 0.87, pose(-0.32, -0.05, -0.13, -0.32, 0.19, -0.17, 0.94, 1.54, 0.74, 0.73, 1.48, 0.82, 0.9, 0.34) },
		{ 0.958, pose(-0.42, 0.05, 0.2, -0.03, 0.04, 0.24, 0.63, 1.13, 0.4, 0.59, 1.21, 0.3, 1.18, 0.24) },
		{ 1, pose(-0.88, 0.44, 0.78, 0.18, -0.18, 0.31, 0.6, 0.25, 0.12, 0.62, 0.25, 0.13, 1.78, 0.03) },
		{ 1.105, pose(-0.95, 0.47, 0.84, 0.24, -0.14, 0.19, 0.37, 0.29, 0.31, 0.38, 0.29, 0.22, 1.89, 0.08) },
		{ 1.41, pose(-0.57, 0.26, 0.52, 0.09, -0.02, 0.17, 0.16, 0.56, 0.43, 0.18, 0.52, 0.32, 1.25, 0.18) },
		{ 1.76, pose(-0.16, 0.02, 0.05, -0.17, 0.02, 0.14, 0.45, 0.5, 0.83, 0.47, 0.45, 0.64, 0.64, 0.16) },
		{ 2, ready },
	},
	["FurnaceWarden.SlagFall"] = {
		{ 0, ready },
		{ 0.21, pose(-0.59, 0.32, 0.49, -0.51, -0.33, 0.2, 0.36, 0.53, 0.75, 0.49, 0.3, 1.14, 1.2, 0.1) },
		{ 0.48, pose(-0.29, -0.05, 0.01, -0.53, -0.27, -0.34, 1.49, 1.18, 1.33, 1.16, 0.15, 0.49, 0.86, 0.33) },
		{ 0.81, pose(-0.35, -0.12, -0.22, -0.72, -0.28, -0.24, 1.86, 1.26, 1.07, 1.44, 0.18, 0.43, 0.72, 0.31) },
		{ 0.9, pose(-0.22, 0.13, 0.07, -0.06, -0.07, 0.11, 2.38, 0.67, 0.54, 0.7, 0.43, 0.73, 0.75, 0.32) },
		{ 0.971, pose(-0.57, 0.48, 0.64, 0.73, 0.21, 0.21, 1.62, 0.36, 0.14, -0.29, 0.62, 0.62, 1.26, 0.25) },
		{ 1, pose(-0.89, 0.59, 0.95, 0.87, 0.33, 0.19, 0.79, 0.24, 0.12, -0.68, 0.46, 0.17, 1.64, 0.16) },
		{ 1.18, pose(-0.8, 0.51, 0.89, 0.94, 0.29, 0.14, 0.6, 0.26, 0.38, -0.78, 0.38, 0.37, 1.48, 0.13) },
		{ 1.48, pose(-0.46, 0.24, 0.62, 0.53, 0.17, 0.31, 0.16, 0.41, 0.68, -0.2, 0.38, 0.61, 1.14, 0.21) },
		{ 1.78, pose(-0.28, 0.14, 0.32, -0.11, -0.04, 0.24, 0.28, 0.37, 0.94, 0.34, 0.39, 0.65, 0.71, 0.23) },
		{ 2, ready },
	},
}
local function blend(out, a, b, u)
	u = math.clamp(u, 0, 1)
	u = u * u * (3 - 2 * u)
	for j = 1, 26 do
		out[j] = a[j] + (b[j] - a[j]) * u
	end
end

local function perform(rec, now)
	local c = rec.cast
	local keys = c and tracks[c.key]
	if not keys then
		return false
	end
	local lock = rec.model:GetAttribute("EnemyCastLockAt") or c.start
	local t = if now < c.impact
		then (now - lock) / math.max(0.05, c.impact - lock)
		else 1 + (now - c.impact) / c.recover
	t = math.max(t, c.forgePhase or 0)
	c.forgePhase = t
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			local p = rec.target
			blend(p, a[2], b[2], (t - a[1]) / (b[1] - a[1]))
			local wind = math.sin(math.pi * math.min(1, t))
			local recoil = math.max(0, now - c.impact)
			p[6] += 0.032 * wind * math.sin(now * 6) + 0.18 * math.exp(-7 * recoil) * math.sin(24 * recoil)
			p[26] += 0.31 * math.sin(math.pi * math.clamp((t - 0.78) / 0.34, 0, 1))
			return true, if t > 0.86 and t < 1.18 then 76 else 24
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
local function leg(base, s, j, i, ground, plant, lift, stride)
	local sign = if i == 0 then 1 else -1
	local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
	local top = base * hip.C0
	local l1 = (knee.C0.Position - hip.C1.Position).Magnitude
	local l2 = (ankle.C0.Position - knee.C1.Position).Magnitude
	local sole = ankle.Part1.Size.Y * 0.5
	local boot = CFrame.new(sign * s * 0.66, ground + sole + lift, sign * s * stride - lift * 0.48)
		* CFrame.Angles(0, -sign * 0.12, 0)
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
	local j, c = rec.joints, rec.cast
	if not j[7] or not c then
		return
	end
	local t = c.forgePhase
	local stamp = c.key == "FurnaceWarden.VentBurst"
	local lift = if stamp then smooth((t - 0.26) / 0.42) * (1 - smooth((t - 0.905) / 0.085)) else 0
	local step = smooth(t / 0.29) * (1 - smooth((t - 1.54) / 0.46))
	local stride = 0.16 + step * (if stamp then -0.54 else 0.29)
	local foot = rec.root:FindFirstChild("GroundFX")
	local ground = if foot then foot.Position.Y else -rec.scale * 3
	local s = rec.scale
	local root = j[1]
	local base = root.C0 * root.Transform * root.C1:Inverse()
	local drop = 0
	for i = 0, 1 do
		local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
		local sign = 1 - 2 * i
		local raise = if i == 0 then lift * s * 1.34 else 0
		local delta = Vector3.new(
			sign * s * 0.66,
			ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y + raise,
			sign * s * stride - raise * 0.48
		) - (base * hip.C0).Position
		local reach = (knee.C0.Position - hip.C1.Position).Magnitude
			+ (ankle.C0.Position - knee.C1.Position).Magnitude
			- 0.012
		drop = math.max(drop, -delta.Y - math.sqrt(math.max(0.1, reach ^ 2 - delta.X ^ 2 - delta.Z ^ 2)))
	end
	root.Transform -= up * drop
	base -= up * drop
	for i = 0, 1 do
		leg(base, s, j, i, ground, 1, if i == 0 then lift * s * 1.34 else 0, stride)
	end
end
-- The cape is a rigid back accessory. Filter the world rotation, retaining
-- the original clasp and C0 even through sharp turns. Bound the trailing arc.
local function cape(rec, dt)
	if not rec.forgeCape then
		local a = rec.model:FindFirstChild("Accessory (Cape)")
		local weld = a and a:FindFirstChild("AccessoryWeld", true)
		if not weld or not weld.Part1 then
			return
		end
		rec.forgeCape = { w = weld, rest = weld.C1, last = weld.Part1.CFrame.Rotation }
	end
	local data = rec.forgeCape
	local w = data.w
	if not w.Parent or not w.Part1 then
		rec.forgeCape = nil
		return
	end
	local live = w.Part1.CFrame.Rotation
	data.last = data.last:Lerp(live, 1 - math.exp(-8.5 * dt))
	local x, y, z = live:ToObjectSpace(data.last):ToOrientation()
	w.C1 = data.rest
		* CFrame.fromOrientation(math.clamp(x, -0.14, 0.34), math.clamp(y, -0.48, 0.48), math.clamp(z, -0.25, 0.25))
end
return { pose = perform, solve = solve, cape = cape }
