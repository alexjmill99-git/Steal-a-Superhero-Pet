--!nonstrict
-- Only the Relay Marshal. Poses use bind-size studs relative to the hip pivot.
-- Pelvis drop, drive, pitch/yaw/bank, gaze, lateral shift, heel rise, pelvis yaw.
-- Each wrist line is outward, height, reach, inward pole angle, forward rake, face twist.
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local rad, clamp = math.rad, math.clamp
local ready = { -0.16, 0.04, 6, -9, -2, 10, 9, 0, 0, -4, 1.88, 0.46, 0.94, 6, 4, 0, 1.72, 0.5, 0.99, 6, 6, 0 }
local lane = {
	{ 0, ready },
	{
		0.20,
		{ -0.35, -0.14, 11, -17, -5, 10, 19, 0.17, 0, -14, 2.01, 0.54, 0.86, -28, 2, 7, 1.88, 0.68, 1.02, -24, 7, 6 },
	},
	{ 0.49, { -0.44, -0.26, 5, -30, -8, 9, 32, 0.24, 0, -19, 1.13, 1.77, 1.39, 42, 4, 7, 1.12, 1.99, 1.77, 48, 6, 5 } },
	{
		0.70,
		{ -0.42, -0.25, 1, -28, -9, 12, 33, 0.22, 0, -9, 0.90, 1.94, 1.47, 57, 9, 8, 0.83, 2.11, 1.94, 59, 12, 6 },
	},
	{ 0.81, { -0.32, 0.10, 9, -4, 0, 6, 3, -0.04, 0, 12, 1.26, 1.98, 1.77, 29, 35, 9, 1.59, 1.93, 1.72, 5, 14, 4 } },
	{
		1,
		{ -0.33, 0.44, 22, 33, 7, -12, -33, -0.17, 0, 16, 0.13, 1.24, 2.62, 12, 109, -4, 2.36, 1.1, 0.29, -57, 0, 6 },
	},
	{
		1.10,
		{ -0.43, 0.50, 27, 38, 10, -16, -39, -0.17, 0, 17, 0.09, 1.02, 2.68, 9, 115, -5, 2.39, 0.96, 0.18, -64, -6, 12 },
	},
	{
		1.31,
		{ -0.26, 0.28, 15, 21, 4, -4, -24, -0.12, 0, 8, 0.85, 1.47, 2.36, 14, 83, -7, 2.31, 0.98, 0.38, -48, 5, 5 },
	},
	{ 1.67, { -0.22, 0.07, 7, -2, -2, 7, 1, 0, 0, -3, 1.79, 0.57, 1.29, -17, 23, 4, 1.95, 0.63, 0.85, -1, 8, 0 } },
	{ 2, ready },
}
local shut = {
	{ 0, ready },
	{
		0.27,
		{ -0.34, -0.05, 14, -8, 2, 1, 6, -0.04, 0, 3, 2.04, 0.87, 1.24, -18, 15, 4, 1.97, 0.87, 1.21, -18, 15, 4 },
	},
	{
		0.62,
		{ -0.20, -0.18, -8, 2, 1, 21, -2, 0.04, 0, 0, 2.57, 1.73, 0.68, -28, 19, 9, 2.57, 1.73, 0.68, -28, 19, 9 },
	},
	{ 0.77, { -0.29, 0.02, 4, 0, 0, 10, 0, 0, 0, 0, 2.39, 1.72, 1.03, 3, 34, 0, 2.39, 1.72, 1.03, 3, 34, 0 } },
	{ 0.965, { -0.46, 0.28, 16, 0, 0, -6, 0, 0, 0, 0, 2.11, 1.39, 1.29, 85, 18, 0, 2.34, 1.38, 1.28, 86, 18, 0 } },
	{ 1.13, { -0.48, 0.31, 20, 0, 0, -9, 0, 0, 0, 0, 2.11, 1.32, 1.34, 86, 18, 0, 2.34, 1.31, 1.32, 87, 18, 0 } },
	{ 1.32, { -0.19, -0.13, -8, 0, 2, 17, 0, 0, 0, 0, 2.18, 1.74, 0.89, 43, 18, -4, 2.2, 1.68, 0.84, 42, 19, -3 } },
	{ 1.65, { -0.25, -0.03, 9, -6, -3, 7, 6, 0, 0, -6, 2.05, 0.68, 1.15, -18, 8, 0, 1.89, 0.6, 1.18, -14, 7, 0 } },
	{ 2, ready },
}
local rally = {
	{ 0, ready },
	{ 0.22, { -0.54, 0.06, 23, -4, 3, -2, 7, 0, 0, -2, 1.19, 0.56, 1.24, 18, 22, 0, 1.11, 0.52, 1.35, 11, 19, 0 } },
	{ 0.50, { -0.15, 0, -6, 6, 5, 11, -7, 0, 0, 3, 2.74, 1.55, 0.39, -69, 7, 4, 2.77, 1.85, 0.54, -68, 4, 7 } },
	{ 0.73, { 0.067, 0, -14, 1, -1, -12, -1, 0, 21, 0, 2.12, 2.87, 0.06, -37, 5, 5, 2.09, 2.86, 0.12, -38, 7, 5 } },
	{ 0.80, { -0.07, 0.03, -8, 0, 0, 18, 0, 0, 6, 0, 2.06, 2.96, 0.38, -28, 21, 8, 2.04, 2.95, 0.37, -29, 21, 8 } },
	{ 0.92, { -0.39, 0.24, 20, 0, 0, -5, 0, 0, 0, 0, 1.99, 1.59, 1.74, -31, 80, 0, 1.99, 1.59, 1.74, -31, 80, 0 } },
	{ 1, { -0.64, 0.35, 40, 0, 0, -23, 0, 0, 0, 0, 1.59, 0.48, 1.79, -36, 128, 0, 1.59, 0.48, 1.79, -36, 126, 0 } },
	{ 1.095, { -0.72, 0.38, 46, 0, 0, -19, 0, 0, 0, 0, 1.69, 0.40, 1.63, -51, 137, 0, 1.69, 0.40, 1.63, -51, 133, 0 } },
	{ 1.31, { -0.46, 0.22, 24, 0, -3, -14, 0, 0, 0, 0, 2.18, 0.83, 1.52, -70, 88, 0, 2.15, 0.84, 1.54, -70, 85, 0 } },
	{
		1.72,
		{ -0.13, -0.02, -3, -12, 3, 16, 10, 0.05, 0, -7, 2.14, 0.86, 0.9, -27, -7, 6, 2.0, 0.72, 1.04, -25, -3, 4 },
	},
	{ 2, ready },
}
local tracks =
	{ ["RelayMarshal.SemaphoreLane"] = lane, ["RelayMarshal.ShutterFlash"] = shut, ["RelayMarshal.RallyDisc"] = rally }
-- Hold the original two-hand silhouettes under tension and give the last
-- fraction of a second to the crossing wrists. The server phase stays linear.
local function chargePhase(keys, t)
 if t >= 1 then return t end
 local hold = if keys == lane then 0.70 elseif keys == shut then 0.62 else 0.73
 local free = if keys == lane then 0.855 elseif keys == shut then 0.848 else 0.862
 if t < 0.62 then return t / 0.62 * (hold - 0.044) end
 if t < free then return hold - 0.044 + (t - 0.62) / (free - 0.62) * 0.044 end
 return hold + (1 - hold) * (t - free) / (1 - free)
end

local function sample(keys, t, out)
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			local u = clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			u = u * u * (3 - 2 * u)
			for k, v in a[2] do
				out[k] = v + (b[2][k] - v) * u
			end
			return
		end
	end
	table.move(ready, 1, #ready, 1, out)
end
local Drive = {}
local function pivots(j)
	if j:IsA("AnimationConstraint") then
		return j.Attachment0.CFrame, j.Attachment1.CFrame
	end
	return j.C0, j.C1
end
-- Match the actual theatre pose on the server handoff, including interrupted
-- sleep loops. The personal rig owns the short settle during Notice.
local function transition(rec)
	if
		rec.model:GetAttribute("EnemyState") ~= "Notice"
		or rec.model:GetAttribute("EnemyId") ~= "RelayGrove.Guardian"
	then
		return
	end
	local tower = workspace:FindFirstChild("Tower")
	local stage = tower and tower:FindFirstChild("Performances", true)
	if not stage then
		return
	end
	local poses = require(stage).MarshalHandoff()
	if not poses then
		return
	end
	local from = {}
	for i, joint in rec.joints do
		local a, b = pivots(joint)
		local origin = if i == 1 then rec.root.CFrame else poses[joint.Part0.Name]
		local target = poses[joint.Part1.Name]
		if origin and target then
			from[i] = (origin * a):ToObjectSpace(target * b)
		end
	end
	return from, poses
end
local function chain(j, a, b, c)
	local h0, h1 = pivots(j[a])
	local m0, m1 = pivots(j[b])
	local e0, e1 = pivots(j[c])
	local upper = h1:Inverse() * m0
	local lower = m1:Inverse() * e0
	return {
		origin = h0,
		up = upper.Position,
		lo = lower.Position,
		upLen = upper.Position.Magnitude,
		loLen = lower.Position.Magnitude,
		rest = upper.Position + lower.Position,
		sole = e1.Position.Y + j[c].Part1.Size.Y * 0.5,
		depth = j[c].Part1.Size.Z * 0.5,
	}
end

-- The sleeper turns the two poles about the bottom 11% of each shaft. Move the
-- grip to that same point once, then let the wrist carry both welds and CastSocket.
local function prepare(rec)
	local j = rec.joints
	local a, b = pivots(j[1])
	local w0, w1 = pivots(j[7])
	local q = {
		goals = table.clone(ready),
		pose = table.clone(ready),
		arms = {},
		legs = {},
		faces = {},
		root = a,
		hip = b:Inverse(),
		waist = b:Inverse() * w0,
		chest = w1:Inverse(),
		stride = 0,
	}
	for i, side in { "Right", "Left" } do
		q.arms[i] = chain(j, 2 + i, 7 + i, 9 + i)
		q.legs[i] = chain(j, 4 + i, 11 + i, 13 + i)
		local shaft = rec.model:FindFirstChild("PaddlePole" .. side)
		local face = rec.model:FindFirstChild("Paddle" .. side)
		if shaft and face then
			local pole, disc = shaft.CostumeWeld, face.CostumeWeld
			local grip = pole.C0:PointToWorldSpace(V(0, -shaft.Size.Y * 0.39, 0))
			local adjust = C(V(0, 0, -j[9 + i].Part1.Size.Z * 0.25) - grip)
			-- Keep the pole behind the face rather than running it through the colour.
			local stem = adjust * pole.C0
			local top = (adjust * disc.C0).Position.Y
			local trim = math.max(0, stem.Position.Y + shaft.Size.Y * 0.5 - top)
			pole.C0 = stem * C(0, -trim * 0.5, 0)
			shaft.Size -= V(0, trim, 0)
			disc.C0 = adjust * disc.C0
			q.faces[i] = { joint = disc, base = disc.C0, pole = pole, stem = pole.C0 }
		end
	end
	local wake, poses = transition(rec)
	q.wake = wake
	if poses then
		for i, side in { "Right", "Left" } do
			local face = q.faces[i]
			local paddle = poses["Paddle" .. side]
			if face and paddle then
				face.from = poses[side .. "Hand"]:ToObjectSpace(paddle) * face.base:Inverse()
			end
		end
	end
	q.elapsed = 0
	local floor = rec.root:FindFirstChild("GroundFX")
	q.floor = if floor then floor.Position.Y - a.Position.Y else nil
	rec.marshal = q
	return q
end
local function solve(j, a, b, c, base, limb, goal, pole, finish)
	local socket = base * limb.origin
	local v = goal - socket.Position
	local d = clamp(v.Magnitude, math.abs(limb.upLen - limb.loLen) + 0.001, limb.upLen + limb.loLen - 0.001)
	local axis = if v.Magnitude > 0.001 then v.Unit else -Vector3.yAxis
	local u = (d * d + limb.upLen ^ 2 - limb.loLen ^ 2) / (2 * d)
	local bend = pole - axis * axis:Dot(pole)
	if bend.Magnitude < 0.001 then
		bend = axis:Cross(Vector3.yAxis)
	end
	local upper = axis * u + bend.Unit * math.sqrt(math.max(0, limb.upLen ^ 2 - u * u))
	local lower = axis * d - upper
	local r1 = CFrame.fromRotationBetweenVectors(limb.up, upper)
	local r2 = CFrame.fromRotationBetweenVectors(limb.lo, lower)
	j[a].Transform = socket.Rotation:Inverse() * r1
	j[b].Transform = r1:Inverse() * r2
	j[c].Transform = r2:Inverse() * finish
end
function Drive.Target(rec, now, dt, reduced)
	local q = rec.marshal or prepare(rec)
	local state = rec.model:GetAttribute("EnemyState")
	local cast = rec.cast
	local keys = cast and tracks[cast.key]
	local t, brace = 0, 0
	if keys then
		local lock = rec.model:GetAttribute("EnemyCastLockAt") or cast.start
		t = if now < cast.impact
			then (now - lock) / math.max(0.01, cast.impact - lock)
			else 1 + (now - cast.impact) / math.max(0.01, cast.ending - cast.impact + cast.recover)
		-- Stagger can arrive as late as the release frame. Continue from the
		-- pose already on screen. Keep the original lock and new impact time.
		if cast.seenDeadline and cast.impact > cast.seenDeadline and now < cast.impact then
			cast.pauseAt = now
			cast.pausedPhase = math.min(1, cast.shownPhase)
		end
		if cast.pauseAt and now < cast.impact then
			local u = clamp((now - cast.pauseAt) / (cast.impact - cast.pauseAt), 0, 1)
			t = cast.pausedPhase + (1 - cast.pausedPhase) * u * u * (3 - 2 * u)
			brace = math.sin(math.pi * u) ^ 2
		end
		cast.seenDeadline, cast.shownPhase = cast.impact, t
		if t >= 2 then
			rec.cast = nil
			keys = nil
		end
	end
	local g = q.goals
	if keys then
		sample(keys, chargePhase(keys, t), g)
		if t < 1 then
			local strain = math.sin(math.pi * clamp((t - .45) / .46, 0, 1))
			g[1] -= .038 * strain
			g[7] += 2.5 * strain
			g[12] += .055 * strain
			g[18] += .072 * strain
		end
		if brace > 0 then
			-- Catch the load low and let the elbows give before the final push.
			g[1] -= 0.11 * brace
			g[2] -= 0.12 * brace
			g[3] -= 5 * brace
			g[6] += 4 * brace
			g[13] -= 0.16 * brace
			g[19] -= 0.13 * brace
		end
	else
		table.move(ready, 1, 22, 1, g)
	end
	local down = state == "KO" or state == "Dead" or rec.model:GetAttribute("EnemyDefeated")
	local walking = not keys and not down and rec.speed > 1.2
	local stride = if walking then clamp(rec.speed / (rec.scale * 3.2), 0, 1) else 0
	q.stride += (stride - q.stride) * (1 - math.exp(-dt * 19))
	q.phase = (q.phase or 0) + dt * rec.speed / (rec.scale * 2.35) * math.pi * 2
	if down then
		rec.cast = nil
		g[1], g[2], g[3], g[4], g[5], g[6] = -0.98, 0.17, 54, 12, 11, 24
		g[14], g[20], g[15], g[21] = -81, -87, 104, 102
	elseif not keys then
		local breath = math.sin(now * 3.2) * (if reduced then 0.3 else 1)
		g[1] += 0.025 * breath - 0.1 * q.stride
		g[3] += 8 * q.stride
		g[12] += 0.06 * breath
		g[18] -= 0.04 * breath
		g[14] += math.sin(q.phase) * 13 * q.stride
		g[20] -= math.sin(q.phase) * 13 * q.stride
	end
	local p = rec.target
	for i = 1, 26 do
		p[i] = 0
	end
	p[1], p[2] = g[1], g[2]
	for i = 3, 7 do
		p[i] = rad(g[i])
	end
	p[26] = rad(g[10]) - p[4] * 0.24
	local age = os.clock() - rec.flinchAt
	if age < 0.23 and not down then
		local nod = math.sin(age * math.pi / 0.23) * (if reduced then 0.04 else 0.12)
		p[6] -= nod
		p[5] += nod * 0.4
	end
	q.rate = if not q.started then 1000 elseif keys and t > 0.72 and t < 1.19 then 110 elseif down then 10 else 39
	q.started = true
	return true, q.rate
end

function Drive.Apply(rec, dt, hold)
	local q, j, s = rec.marshal, rec.joints, rec.scale
	local a = q.pose
	if not hold then
		local f = 1 - math.exp(-dt * q.rate)
		for i, v in q.goals do
			a[i] += (v - a[i]) * f
		end
	end
	local root = C(a[8] * s, 0, 0) * j[1].Transform
	j[1].Transform = root
	local chest = root * q.waist * j[7].Transform * q.chest
	for i = 1, 2 do
		local sign = if i == 1 then 1 else -1
		local m = 11 + (i - 1) * 6
		local grip = A(0, 0, sign * rad(a[m + 3])) * A(-rad(a[m + 4]), 0, 0) * A(0, sign * rad(a[m + 5]), 0)
		local face = q.faces[i]
		if face then
			-- The brass pivot levels the face as the shaft points forward. Keep
			-- some inclination so the drop is still legible from the side.
			local rake = rad(a[m + 4])
			local swivel = clamp(rake * 0.55, -0.42, 1.18)
			face.joint.C0 = C(face.base.Position) * A(swivel, 0, 0) * face.base.Rotation
		end
		local hand = root.Position + V(sign * a[m], a[m + 1], -a[m + 2]) * s
		solve(j, 2 + i, 7 + i, 9 + i, chest, q.arms[i], hand, V(sign, -0.45, 0.28), grip)
		local leg = q.legs[i]
		local swing = math.sin(q.phase) * sign * q.stride
		local lift = math.max(0, math.cos(q.phase) * sign) * q.stride
		local tip = rad(a[9])
		local pitch = A(-tip, 0, 0)
		local toe = V(0, -leg.sole, -leg.depth)
		local bind = (q.hip * leg.origin).Position + leg.rest
		local floorY = if q.floor then q.floor + leg.sole else bind.Y
		local ankle = V(bind.X, floorY, bind.Z)
			+ V(sign * 0.245, lift * 0.29, sign * 0.245 - swing * 0.56) * s
			+ toe
			- pitch * toe
		solve(j, 4 + i, 11 + i, 13 + i, root * q.hip, leg, ankle, V(sign * 0.31, 0, -1), A(0, -sign * 0.16, 0) * pitch)
	end
	if q.wake then
		local u = clamp(q.elapsed / 0.21, 0, 1)
		for _, face in q.faces do
			if face.from then
				local offset = face.from:Lerp(CFrame.identity, u * u * (3 - 2 * u))
				face.joint.C0 = offset * face.joint.C0
				face.pole.C0 = offset * face.stem
			end
		end
		for i, before in q.wake do
			j[i].Transform = before:Lerp(j[i].Transform, u * u * (3 - 2 * u))
		end
		q.elapsed += dt
		if u >= 1 then
			q.wake = nil
		end
	end
end
return Drive
