-- Client-only R15. Times below 1 are normalized anticipation. After 1 they
-- are seconds from the accepted beat, scaled to the published recovery.
local Drive = {}
local v, rot, cf = Vector3.new, CFrame.Angles, CFrame.new
local pi = math.pi
local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
-- Drop, travel, spine, turn, cant, gaze, lead pitch/spread/twist/fold,
-- free arm pitch/spread/fold, hip twist, shaft pitch/roll, butt contact.
local guard =
	{ -0.16, 0.05, 0.10, 0.13, -0.015, 0.11, 0.34, 0.25, 0.04, 0.62, 0.46, 0.30, 0.85, 0.03, 0.22, 0.21, 0.45 }
local level = {
	{ 0, guard },
	{ 0.19, { -0.34, -0.12, 0.21, -0.11, -0.07, 0.25, 0.25, 0.28, 0.04, 1.03, 0.92, 0.39, 0.60, -0.29, 0.46, 0.23, 0 } },
	{ 0.54, { -0.50, -0.26, 0.04, -0.72, -0.16, 0.32, -0.06, 0.46, 0.44, 1.95, 1.39, 0.25, 0.28, -0.28, 1.04, 0.12, 0 } },
	{ 0.862, { -0.48, -0.12, 0.07, -0.78, -0.14, 0.31, 0.21, 0.38, 0.61, 2.13, 1.51, 0.13, 0.18, 0.25, 1.36, 0.04, 0 } },
	{ 0.971, { -0.36, 0.34, 0.36, 0.83, 0.06, -0.06, 1.23, 0.24, -0.71, 0.41, -0.58, 0.86, 0.52, 0.32, pi / 2, 0, 0 } },
	{ 1.07, { -0.42, 0.43, 0.39, 1.01, 0.08, -0.09, 1.36, 0.21, -0.97, 0.15, -0.89, 1.03, 0.27, 0.31, pi / 2, 0, 0 } },
	{ 1.20, { -0.37, 0.13, 0.10, 0.65, 0.16, 0.08, 1.43, 0.31, -0.61, 1.1, -0.3, 0.69, 0.61, 0.03, 1.84, 0.05, 0 } },
	{ 1.42, { -0.26, -0.08, 0.14, 0.24, -0.08, 0.15, 0.63, 0.53, 0.01, 1.34, 0.59, 0.35, 0.82, -0.08, 0.68, 0.36, 0 } },
	{ 1.60, guard },
}
local dial = {
	{ 0, guard },
	{ 0.23, { -0.39, -0.13, 0.28, -0.30, -0.12, 0.3, 0.07, 0.65, 0.37, 0.84, 0.95, 0.28, 0.51, -0.21, 0.56, 0.28, 0 } },
	{ 0.55, { -0.14, -0.05, -0.13, -0.54, 0.23, 0.06, 1.22, 0.6, 0.42, 1.24, 1.34, 0.31, 0.26, 0.02, 0.02, 0.04, 0 } },
	{ 0.73, { -0.24, 0.01, -0.14, -0.33, 0.28, 0.24, 1.50, 0.54, 0.17, 0.94, 1.53, 0.13, 0.44, 0.2, -0.04, 0, 0 } },
	{ 0.907, { -0.49, 0.16, 0.08, 0.07, 0.06, 0.14, 1.03, 0.46, -0.14, 0.75, 0.97, 0.66, 0.5, 0.29, 0.04, 0, 0.08 } },
	{ 0.985, { -0.67, 0.34, 0.53, 0.57, -0.29, -0.01, 0.49, 0.44, -0.42, 0.4, -0.46, 1.08, 0.26, 0.24, 0, 0, 1 } },
	{ 1.10, { -0.71, 0.33, 0.58, 0.66, -0.31, -0.05, 0.49, 0.45, -0.51, 0.49, -0.77, 1.14, 0.19, 0.21, 0, 0, 1 } },
	{ 1.30, { -0.50, 0.2, 0.26, 0.51, -0.10, 0.04, 0.56, 0.4, -0.32, 0.8, -0.04, 0.83, 0.72, 0.15, 0.03, 0, 1 } },
	{ 1.57, { -0.47, 0.18, 0.35, 0.4, -0.16, 0.21, 0.34, 0.45, -0.24, 0.71, 0.17, 0.61, 1, 0.13, 0.09, 0.05, 1 } },
	{ 1.81, { -0.14, -0.04, 0.02, -0.12, 0.07, 0.15, 0.54, 0.40, 0.24, 0.85, 0.71, 0.42, 0.97, -0.04, 0.36, 0.26, 0 } },
	{ 2, guard },
}
local lifts = {
	{ 0, guard },
	{ 0.23, { -0.44, -0.10, 0.33, 0.33, -0.14, 0.21, 0.18, 0.52, -0.13, 0.92, 0.69, 0.44, 1.44, 0.34, 0.36, 0.57, 0 } },
	{ 0.50, { -0.20, -0.18, -0.12, -0.53, 0.12, 0.26, 0.42, 1.04, 0.29, 1.28, 0.16, 1.39, 0.25, -0.16, 1.58, 0.027, 0 } },
	{ 0.885, { -0.29, -0.11, -0.23, -0.75, 0.21, 0.37, 0.73, 0.88, 0.65, 1.28, 0.17, 1.14, 0.34, 0.18, 1.63, 0.018, 0 } },
	{ 0.98, { -0.55, 0.32, 0.45, 0.55, -0.18, 0.14, 1.25, 0.41, -0.67, 0.28, 0.86, 0.43, 0.32, 0.32, 1.13, 0.16, 0 } },
	{ 1.12, { -0.59, 0.39, 0.51, 0.66, -0.13, 0.04, 1.26, 0.35, -0.68, 0.43, 1.12, 0.25, 0.43, 0.25, 1.11, 0.14, 0 } },
	{ 1.41, { -0.44, 0.28, 0.33, 0.53, -0.08, -0.06, 1.16, 0.37, -0.48, 0.62, 1.41, 0.34, 0.31, 0.13, 1.24, 0.09, 0 } },
	{ 1.62, { -0.34, 0.13, 0.16, 0.20, 0.09, 0.02, 0.90, 0.67, -0.13, 1, 1.62, 0.59, 0.39, -0.07, 1.43, 0.24, 0 } },
	{ 1.94, { -0.29, -0.12, 0.05, -0.32, 0.08, 0.17, 0.27, 0.67, 0.29, 1.14, 0.4, 0.96, 0.52, -0.16, 0.79, 0.56, 0 } },
	{ 2.26, { -0.23, 0.12, 0.18, 0.09, -0.07, 0.24, 0.59, 0.56, -0.15, 0.42, 0.26, 0.55, 0.66, 0.07, 0.12, 0.35, 0.9 } },
	{ 2.56, guard },
}
local tracks = {
	["SunwellRegent.StaffSightline"] = level,
	["SunwellRegent.DialStrike"] = dial,
	["SunwellRegent.ThreeEruptions"] = lifts,
}
local states = setmetatable({}, { __mode = "k" })
local function mix(t, a, b, u)
	u = ease(u)
	for i = 1, #a do
		t[i] = a[i] + (b[i] - a[i]) * u
	end
end
function Drive.reset(rec)
	local data = states[rec]
	if data then
		if data.grip then
			data.grip.C0 = data.home
		end
		if data.clasp then
			data.clasp.C1 = data.pin
		end
		states[rec] = nil
	end
end
local function init(rec)
	local s = { pose = {}, cur = table.clone(guard), turn = 0.13, lean = 0.1 }
	if rec.model:GetAttribute("EnemyState") == "Notice" then
		s.cur[15], s.cur[16], s.cur[17] = 0, 0, 1
	end
	local staff = rec.model:FindFirstChild("Staff")
	local grip = staff and staff:FindFirstChild("CostumeWeld")
	if grip then
		s.grip = grip
		s.home = grip.C0
		s.staff = staff
	end
	for _, o in rec.model:GetDescendants() do
		if o:IsA("Weld") and o.Name == "AccessoryWeld" and o.Part1 == rec.model.UpperTorso then
			s.clasp = o
			s.pin = o.C1
			break
		end
	end
	states[rec] = s
	return s
end

function Drive.pose(rec, now, dt, reduced)
	local m, c, p = rec.model, rec.cast, rec.target
	local s = states[rec] or init(rec)
	local a = s.pose
	local track = c and tracks[c.key]
	local state = m:GetAttribute("EnemyState")
	local age = now - (m:GetAttribute("EnemyStateAt") or now)
	local rate = 21
	local step = 0
	s.press = nil
	table.move(guard, 1, #guard, 1, a)
	if track then
		local untilAt = m:GetAttribute("EnemyCastRecoverUntil")
		if untilAt and untilAt > c.ending then
			s.recover = untilAt - c.ending
		end
		local t = now - c.impact
		if track == dial and t >= -0.018 and t < 0.37 then
			s.press = t
		end
		local q = 1 + t / math.max(0.01, c.impact - (m:GetAttribute("EnemyCastLockAt") or c.start))
		-- An extended tell can hold the current draw. Never run it backwards.
		if s.seq ~= c.seq then
			s.seq = c.seq
			s.progress = 0
		end
		q = math.max(s.progress, q)
		s.progress = math.min(q, 1)
		local last = track[#track][1]
		local duration = c.ending - c.impact + (s.recover or last - 1 - (track == lifts and 0.36 or 0))
		-- Keep the short snap and all three wrist kicks in real seconds.
		-- Stretch the braced part of the recovery, not the contact.
		if t >= 0 then
			local snap = if track == lifts then 0.38 else 0.13
			q = 1 + math.min(t, snap) + math.max(0, t - snap) * (last - 1 - snap) / math.max(0.01, duration - snap)
		end
		if t > duration then
			rec.cast = nil
		else
			for i = 2, #track do
				local b = track[i]
				if q <= b[1] then
					local x = track[i - 1]
					mix(a, x[2], b[2], (q - x[1]) / (b[1] - x[1]))
					break
				end
			end
			if track == lifts then
				-- One shoulder pitch. Only surviving beats can kick the wrist.
				for _, offset in c.beats do
					local u = (t - offset) / 0.172
					if u >= 0 and u < 1 and offset <= c.ending - c.impact + 0.005 then
						local kick = math.sin(pi * u) * (1 - 0.95 * offset) * (reduced and 0.64 or 1)
						a[15] += 0.23 * kick
						a[10] += 0.28 * kick
						a[7] += 0.08 * kick
					end
				end
			end
			rate = if q > 0.78 and t < 0.46 then 78 else 38
		end
	elseif state == "Notice" then
		local u = ease(age / 0.24)
		a[1] -= 0.12 * math.sin(u * pi)
		a[6] += 0.22 * u
		a[11] += 0.26 * u
		a[15] *= u
		a[16] *= u
		a[17] = 1 - 0.55 * u
	elseif rec.speed > 1.1 * rec.scale then
		step = math.clamp(rec.speed / (3.5 * rec.scale), 0, 1)
		local swing = math.sin(rec.phase) * step
		a[1] -= 0.10 * math.abs(swing)
		a[2] += 0.11 * step
		a[3] += 0.14 * step
		a[4] -= swing * 0.34
		a[5] = 0.075 * swing
		a[7] -= 0.31 * swing
		a[11] += 0.67 * swing
		a[15] = 0.68 + 0.2 * swing
		a[17] = 0
	else
		local breath = math.sin(now * 2.9 + rec.seed)
		a[1] += 0.025 * breath
		a[10] += 0.10 * breath
		a[12] -= 0.06 * breath
	end
	-- Pick the feet up again when the server walks during recovery.
	if state == "Recover" and rec.speed > rec.scale and age > 0.20 then
		step = math.clamp(rec.speed / (3.5 * rec.scale), 0, 1)
	end
	s.step = step
	for i = 1, #a do
		s.cur[i] += (a[i] - s.cur[i]) * (1 - math.exp(-rate * dt))
	end
	table.clear(p)
	for i = 1, 26 do
		p[i] = 0
	end
	p[1], p[2], p[3], p[4], p[5], p[6], p[7] = a[1], a[2], a[3], a[4], a[5], a[6], -a[4] * 0.91
	p[8], p[9], p[10], p[18] = a[7], a[8], a[9], a[10]
	p[11], p[12], p[13], p[19] = a[11], a[12], -0.14, a[13]
	p[20], p[21], p[26] = 0.33 * (a[15] - a[7]), -0.17, a[14] - 0.24 * a[4]
	return rate
end
local function fk(base, j)
	return base * j.C0 * j.Transform * j.C1:Inverse()
end
local function axis(up, right)
	return CFrame.fromMatrix(Vector3.zero, right, up, right:Cross(up))
end
-- Two-link solve in root space. The ankle goal is fixed through the stroke,
-- even during hip translation, waist counterrotation and reaction overlays.
local function leg(rec, s, lower, i)
	local j = rec.joints
	local hip, knee, ankle = j[5 + i], j[12 + i], j[14 + i]
	local sign = if i == 0 then 1 else -1
	local start = (lower * hip.C0).Position
	local a = (knee.C0.Position - hip.C1.Position).Magnitude
	local b = (ankle.C0.Position - knee.C1.Position).Magnitude
	local unit = rec.scale
	local toe = rot(0, -sign * 0.16, 0)
	local floor = rec.root.GroundFX.Position.Y
	local lift = math.max(0, -math.cos(rec.phase) * sign) * s.step
	local goal = v(
		sign * 0.73 * unit,
		floor + ankle.Part1.Size.Y * 0.5 + lift * 0.34 * unit,
		-sign * (0.25 + math.sin(rec.phase) * s.step * 0.62) * unit
	) + toe * ankle.C1.Position
	local delta = goal - start
	local length = math.clamp(delta.Magnitude, math.abs(a - b) + 0.01, a + b - 0.001)
	local down = delta.Unit
	local right = down:Cross(v(sign * 0.29, 0, -1)).Unit
	local along = (length ^ 2 + a * a - b * b) / (2 * length)
	local top = down * along + right:Cross(down) * math.sqrt(math.max(0, a * a - along * along))
	local thigh = axis(-top.Unit, right)
	local shin = axis((top - down * length).Unit, right)
	hip.Transform = (lower * hip.C0).Rotation:Inverse() * thigh * hip.C1.Rotation
	knee.Transform = (thigh * knee.C0.Rotation):Inverse() * shin * knee.C1.Rotation
	ankle.Transform = (shin * ankle.C0.Rotation):Inverse() * toe * ankle.C1.Rotation
end
function Drive.finish(rec, dt)
	local s = states[rec]
	if not s then
		return
	end
	local j, p = rec.joints, rec.cur
	local lower = fk(CFrame.identity, j[1])
	leg(rec, s, lower, 0)
	leg(rec, s, lower, 1)
	local chest = fk(lower, j[7])
	local w = s.clasp
	if w and w.Parent then
		local lag = 1 - math.exp(-dt * 9)
		s.turn += (p[4] - s.turn) * lag
		s.lean += (p[3] - s.lean) * lag
		w.C1 = s.pin * rot(
			math.clamp((p[3] - s.lean) * 0.56, -0.19, 0.29),
			math.clamp((s.turn - p[4]) * 0.44, -0.35, 0.35),
			-0.21 * p[5]
		)
	end
	if not s.grip or not s.grip.Parent then
		return
	end
	local hand = fk(fk(fk(chest, j[3]), j[8]), j[10])
	local grip = hand.Position + v(0.09, 0.015, -0.46) * rec.scale
	local h = grip.Y - rec.root.GroundFX.Position.Y
	local half = s.staff.Size.Y * 0.5
	local a = s.cur
	local pole = rot(a[15], 0, a[16])
	local vertical = pole.UpVector.Y
	local clearance = 0.04 + s.staff.Size.X * 0.5 * math.sqrt(math.max(0, 1 - vertical ^ 2))
	local slide = 0
	if vertical > 0.16 then
		local toGround = half - (h - clearance) / vertical
		slide = math.clamp(math.max(toGround, a[17] * toGround), -0.77 * half, 0.80 * half)
	elseif vertical < -0.16 then
		slide = math.min(0, (h - clearance) / -vertical - half)
	end
	local desired = cf(grip) * pole * cf(0, slide, 0)
	if s.press then
		-- Hold the butt fixed while the palm slides down the upright shaft.
		local tip = desired * v(0, -half, 0)
		s.mark = s.mark or v(tip.X, rec.root.GroundFX.Position.Y + 0.04, tip.Z)
		local t = ease((s.press - 0.12) / 0.25)
		local endPoint = s.mark:Lerp(tip, t)
		local up = (grip - endPoint).Unit
		local side = up:Cross(Vector3.zAxis).Unit
		desired = CFrame.fromMatrix(endPoint + up * half, side, up, side:Cross(up))
	else
		s.mark = nil
	end
	s.grip.C0 = hand:ToObjectSpace(desired)
end
return Drive
