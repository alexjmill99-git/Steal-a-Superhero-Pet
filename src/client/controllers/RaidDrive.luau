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
local ready = pose(-0.10, 0.08, 0.13, -0.23, -0.06, 0.12, 0.55, 0.33, 1.2, 0.91, 0.24, 0.76, 0.46, 0.14)
local rail = {
	{ 0, ready },
	{ 0.31, pose(-0.32, -0.1, 0.24, -0.72, -0.19, 0.03, -0.5, 1.18, 0.72, 1.48, 0.42, 0.14, 0.86, 0.45) },
	{ 0.74, pose(-0.42, -0.19, 0.06, -0.97, -0.25, 0.08, -0.81, 0.87, 1.92, 1.65, 0.10, 0.22, 1.03, 0.44) },
	{ 0.98, pose(-0.24, 0.47, 0.37, 0.61, 0.15, -0.25, 1.43, 0.14, 0.06, -0.72, 0.89, 0.32, 0.70, -0.18) },
	{ 1.12, pose(-0.34, 0.58, 0.46, 0.83, 0.23, -0.18, 1.16, 0.23, 0.04, -1, 0.73, 0.42, 0.82, -0.22) },
	{ 1.6, ready },
}
local press = {
	{ 0, ready },
	{ 0.42, pose(0.0, -0.05, -0.19, -0.68, 0.34, -0.09, 2.48, 0.79, 0.86, 0.10, 0.49, 1.2, 0.21, 0.57) },
	{ 0.68, pose(-0.14, 0.01, -0.06, -0.9, 0.45, 0.12, 2.79, 0.52, 0.43, 0.34, 0.31, 1.4, 0.56, 0.45) },
	{ 1, pose(-0.56, 0.42, 0.68, 0.72, -0.37, -0.15, 0.28, 0.12, 0.18, -0.53, 1.06, 0.18, 1.12, -0.2) },
	{ 1.13, pose(-0.62, 0.54, 0.72, 0.89, -0.43, -0.12, 0.10, 0.19, 0.16, -0.51, 1.14, 0.12, 1.14, -0.13) },
	{ 1.66, ready },
}
local crown = {
	{ 0, ready },
	{ 0.24, pose(-0.48, 0, 0.44, 0.04, 0.07, 0.36, 0.67, -0.37, 1.39, 0.72, -0.32, 1.4, 1.02, 0.52) },
	{ 0.52, pose(0.01, 0, -0.16, 0.15, 0, -0.33, 0.11, 1.67, 0.24, 0.08, 1.67, 0.29, 0.11, 0.26) },
	{ 0.78, pose(0.06, -0.12, -0.32, -0.06, 0, -0.54, 2.73, 0.64, 0.49, 2.73, 0.64, 0.49, 0.12, -0.35) },
	{ 1, pose(-0.68, 0.47, 0.77, 0, 0, -0.3, 0.32, 0.58, 0.06, 0.32, 0.58, 0.06, 1.25, 0.09) },
	{ 1.18, pose(-0.55, 0.31, 0.46, 0, 0, -0.17, 0.21, 1.09, 0.14, 0.21, 1.09, 0.14, 1.12, 0.17) },
	{ 1.76, ready },
}
local tracks = {
	["YardCustodian.GaugeLane"] = rail,
	["YardCustodian.ArmStrike"] = press,
	["YardCustodian.PlateShockwave"] = crown,
}
local function blend(out, a, b, u)
	u = math.clamp(u, 0, 1)
	u = u * u * (3 - 2 * u)
	for j = 1, 26 do
		out[j] = a[j] + (b[j] - a[j]) * u
	end
end
local function perform(rec, now)
	local m = rec.model
	if
		not rec.guardian
		or m:GetAttribute("EnemyTemplate") ~= "YardCustodian"
		or m:GetAttribute("EnemyTowerFloor") ~= 2
	then
		return false
	end
	local p = rec.target
	local cast = rec.cast
	local keys = cast and tracks[cast.key]
	if keys then
		local t = if now < cast.impact
			then (now - cast.start) / math.max(0.01, cast.impact - cast.start)
			else 1 + (now - cast.impact) / math.max(0.05, cast.recover + 0.085) * (keys[#keys][1] - 1)

		-- A delayed tell holds tension rather than rewinding the coil.
		t = math.max(cast.yardPhase or 0, t)
		cast.yardPhase = t
		for i = 2, #keys do
			local a, b = keys[i - 1], keys[i]
			if t <= b[1] then
				blend(p, a[2], b[2], (t - a[1]) / (b[1] - a[1]))
				-- The planted body compresses first. The elbows and helmet settle a few frames later.
				local dt = now - cast.impact
				if dt < 0 then
					local torque = math.sin(math.pi * math.clamp(t, 0, 1))
					p[1] -= 0.19 * torque
					p[4] += torque * (if keys == crown then 0.09 else -0.21)
					p[6] += 0.25 * torque
					p[18] += 0.30 * torque
					p[22] += 0.29 * torque
				else
					local weight = if keys == crown then 1 else 0.74
					local pulse = math.sin(math.min(dt / 0.25, 1) * math.pi) * weight
					local rebound = math.sin(dt * 26) * math.exp(-dt * 6) * weight
					p[1] -= 0.42 * pulse
					p[3] += 0.21 * pulse
					p[5] += 0.09 * rebound
					p[6] -= 0.31 * rebound
					p[8] += 0.34 * rebound
					p[18] += 0.38 * pulse
					if keys == crown then
						p[11] += 0.34 * rebound
						p[19] += 0.38 * pulse
					end
					p[22] += 0.34 * pulse
					p[23] += 0.34 * pulse
				end
				do
					local q = math.clamp(t, 0, 1)
					local gather = math.sin(math.pi * q) ^ 2
					local drive = math.sin(math.pi * math.clamp((t - 0.72) / 0.51, 0, 1))
					local settle = math.sin(math.pi * math.clamp((t - 1) / 0.41, 0, 1))
					if keys == rail then
						-- Brace on the rear heel and unwind into the thrust.
						p[4] -= 0.35 * gather
						p[3] += 0.21 * drive
						p[5] += 0.14 * drive
						p[8] += 0.17 * drive
						p[9] -= 0.26 * gather
						p[14] += 0.41 * gather
						p[16] -= 0.31 * gather
						p[22] += 0.3 * drive
						p[23] += 0.27 * gather
					elseif keys == press then
						-- Lift one side clear of the helmet. Drop the wrist through the weight change.
						p[8] += 0.29 * gather
						p[9] += 0.42 * gather
						p[18] -= 0.31 * gather
						p[4] -= 0.18 * gather
						p[5] += 0.21 * gather - 0.19 * drive
						p[11] -= 0.41 * drive
						p[12] += 0.3 * drive
						p[3] += 0.19 * drive
						p[1] -= 0.14 * drive
						p[22] += 0.24 * drive
						p[20] += 0.47 * settle
					else
						-- Squat, sweep both hands out, straighten, then fold over the planted fists.
						local squat = math.sin(math.pi * math.clamp(t / 0.45, 0, 1))
						local lift = math.sin(math.pi * math.clamp((t - 0.44) / 0.46, 0, 1))
						p[1] += 0.26 * lift - 0.23 * squat - 0.14 * drive
						p[3] += 0.24 * drive
						p[6] += 0.22 * squat - 0.24 * settle
						p[8] += 0.18 * lift
						p[11] += 0.18 * lift
						p[9] += 0.18 * lift + 0.28 * drive
						p[12] += 0.18 * lift + 0.28 * drive
						p[18] += 0.34 * settle
						p[19] += 0.34 * settle
						p[22] += 0.28 * squat
						p[23] += 0.28 * squat
					end
				end
				-- Hips lead the drive. Retain the V3 upper-body keys through recoil.
				local start = if keys == press then 0.60 else 0.69
				local weight = math.sin(math.pi * math.clamp((t - start) / 0.39, 0, 1))
				p[26] += (if keys == crown then 0 else 0.22) * weight
				p[7] -= 0.32 * weight
				if keys == crown then
					local fold = math.sin(math.pi * math.clamp((t - 0.79) / 0.46, 0, 1))
					p[3] += 0.33 * fold
					p[6] -= 0.18 * fold
					p[9] -= 0.52 * fold
					p[12] -= 0.52 * fold
					local lift = math.sin(math.pi * math.clamp((t - 0.52) / 0.4, 0, 1))
					p[9] -= 0.43 * lift
					p[12] -= 0.43 * lift
					p[8] += 0.23 * lift
					p[11] += 0.23 * lift
				end
				return true, if t > 0.74 then 65 else 27
			end
		end
	end
	local state = m:GetAttribute("EnemyState")
	local age = now - (m:GetAttribute("EnemyStateAt") or now)
	table.move(ready, 1, 26, 1, p)
	if state == "Dead" or state == "KO" or m:GetAttribute("EnemyDefeated") == true then
		blend(
			p,
			ready,
			pose(-1.05, 0.27, 1.04, 0.31, 0.22, 0.52, -0.6, 0.29, 0.12, 0.12, 0.23, 0.64, 1.65, 0.12),
			if state == "Dead" then 1 else age / 0.39
		)
	elseif state == "Notice" then
		blend(p, ready, crown[3][2], math.sin(math.min(1, age / 0.56) * math.pi))
	elseif rec.speed > 1.2 * rec.scale then
		local a = math.sin(rec.phase)
		p[14] = a * 0.76
		p[16] = -a * 0.76
		p[8] = 0.47 - a * 0.73
		p[11] = 0.52 + a * 0.73
		p[22] = 0.26 + math.max(0, -math.cos(rec.phase)) * 0.9
		p[23] = 0.26 + math.max(0, math.cos(rec.phase)) * 0.9
		p[1] = -0.16 + 0.14 * math.abs(a)
		p[3] = 0.34
		p[4] = -0.31 * a
		p[5] = a * 0.09
	else
		local a = math.sin(now * 3.9)
		p[1] += 0.045 * a
		p[4] += 0.09 * a
		p[18] += 0.17 * a
		p[19] -= 0.21 * a
		p[6] += 0.05 * a
	end
	return true, 21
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
local collection = game:GetService("CollectionService")
local function readMark(rec, c)
	if c.mark then
		return
	end
	for _, part in collection:GetTagged("EchowingCombatWarning") do
		if
			part:GetAttribute("WarningMove") == c.key
			and part:GetAttribute("WarningCastSeq") == c.seq
			and part:GetAttribute("WarningEnemyId") == rec.model:GetAttribute("EnemyId")
			and part:GetAttribute("WarningGeneration") == rec.model:GetAttribute("EnemyGeneration")
		then
			c.mark = part:GetAttribute("WarningOrigin")
			c.length = part:GetAttribute("WarningLength")
			c.direction = part:GetAttribute("WarningDirection")
			break
		end
	end
end
local function fists(rec, c, j, ground, base, now)
	local t = c.yardPhase
	local both = tracks[c.key] == crown
	readMark(rec, c)
	local weight = smooth((t - (if both then 0.778 else 0.695)) / (if both then 0.197 else 0.27))
	weight *= 1 - smooth((now - c.impact - 0.092) / (if both then 0.34 else 0.21))
	if weight <= 0 then
		return base
	end
	local s = rec.scale
	local mid = Vector3.new(0, 0, -1.22 * s)
	if c.mark and c.direction then
		local aim = if both then c.mark else c.mark + c.direction * (c.length or 7) * 0.865
		local p = rec.root.CFrame:PointToObjectSpace(aim)
		mid = Vector3.new(math.clamp(p.X, -0.28 * s, 0.28 * s), 0, math.clamp(p.Z, -1.72 * s, -0.55 * s))
	end
	local goals = {}
	local drop = 0
	local waist = j[7].C0 * j[7].Transform * j[7].C1:Inverse()
	for i = 0, if both then 1 else 0 do
		local shoulder, elbow, wrist = j[3 + i], j[8 + i], j[10 + i]
		local x = if both then (1 - 2 * i) * 0.535 * s else 0.265 * s
		local goal = CFrame.new(mid + Vector3.new(x, ground + wrist.Part1.Size.Y * 0.5 + 0.04, 0))
		goals[i] = goal
		local top = base * waist * shoulder.C0
		local v = top.Position - (goal * wrist.C1).Position
		local reach = (shoulder.C1.Position - elbow.C0.Position).Magnitude
			+ (elbow.C1.Position - wrist.C0.Position).Magnitude
			- 0.08
		drop = math.max(drop, v.Y - math.sqrt(math.max(1, reach ^ 2 - v.X ^ 2 - v.Z ^ 2)))
	end
	-- Let the hips carry the last few inches of reach, keeping the arm lengths fixed.
	local step = up * math.min(drop * weight, math.max(0, base.Y - ground - 0.98 * s), 0.52 * s)
	base -= step
	j[1].Transform -= step
	for i, goal in goals do
		glove(rec, j, base * waist, i, goal, weight)
	end
	return base
end

local wardrobe

-- Shorten the forearm swing only when the server has truncated the lane.
-- Leave an inset for the fist thickness. Release the elbow into recoil before chase.
local function railStop(rec, c, j, ground, base, now)
	readMark(rec, c)
	if not c.length or c.length >= 19 or not c.mark or not c.direction then
		return
	end
	local weight = smooth((c.yardPhase - 0.76) / 0.185) * (1 - smooth((now - c.impact - 0.11) / 0.23))
	if weight <= 0 then
		return
	end
	local s = rec.scale
	local point = c.mark + c.direction * math.max(0.3, c.length - 0.24 * s)
	local pos = rec.root.CFrame:PointToObjectSpace(point)
	local goal = CFrame.new(pos.X + 0.115 * s, ground + 2.47 * s, pos.Z) * CFrame.Angles(math.pi * 0.5, 0, 0)
	local chest = base * j[7].C0 * j[7].Transform * j[7].C1:Inverse()
	glove(rec, j, chest, 0, goal, weight)
end

local function solve(rec, now)
	local j = rec.joints
	if not j[7] or rec.model:GetAttribute("EnemyTowerFloor") ~= 2 then
		return
	end
	local c = rec.cast
	local t = c and c.yardPhase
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
			local b = Vector3.new(sign * s * 0.66, ground + ankle.Part1.Size.Y * 0.5 + ankle.C1.Y, sign * s * 0.16)
			local reach = (knee.C0.Position - hip.C1.Position).Magnitude
				+ (ankle.C0.Position - knee.C1.Position).Magnitude
				- 0.012
			local delta = b - a
			drop = math.max(drop, -delta.Y - math.sqrt(math.max(0.1, reach ^ 2 - delta.X ^ 2 - delta.Z ^ 2)))
		end
		root.Transform -= up * drop * plant
		base -= up * drop * plant
		if t and tracks[c.key] == rail then
			railStop(rec, c, j, ground, base, now)
		end
		if t and tracks[c.key] ~= rail then
			base = fists(rec, c, j, ground, base, now)
		end
		for i = 0, 1 do
			leg(base, s, j, i, ground, plant)
		end
	end
	wardrobe = wardrobe or require(workspace.Tower.Systems.YardProduction.YardGuardian)
	wardrobe.Blend(rec, now)
end

return { pose = perform, solve = solve }

