--!nonstrict
-- One recipe per tower zone, shared by its mob hall and guardian court. Every recipe
-- anchors to the parts the room builder already placed, so a moved fixture keeps its
-- effect. See TowerAmbience (parent) for layers and units.
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local sides = { -1, 1 }
local up = Vector3.yAxis
local Floors = {}

-- ── Shared phrases ──────────────────────────────────────────────────────────────────

-- Fine motes through the playable air, thin enough to read warnings and names through.
local function motes(k, tint, o)
	for _, band in { { 6, 10 }, { 22, 20 } } do
		k:air("Motes", o.sheet or "glow", V(0, band[1], 0), V(k.W * 2 - 6, band[2], k.D * 2 - 6), o.drift or V(0.3, 0.5, 0.2), {
			w = (o.w or 0.7) * 1.3, life = o.life or 7, rate = (o.rate or 6) * (if k.boss then 0.9 else 1.6), tint = tint, tint2 = o.tint2,
			alpha = o.alpha or 0.9, glow = o.glow or 0.7, spread = o.spread or 70, spin = o.spin, blink = o.blink, turn = o.turn,
		})
	end
end

-- Tall light through the two window walls, landing in the margin beside the slab.
local function shafts(k, tint, o)
	o = o or {}
	for _, s in sides do
		for j = -1, 1 do
			local z = j * k.r * 0.55
			k:ray("WindowLight", V(s * (k.r - 5), k.h - 22, z + 14), V(s * (k.W + 13), 1, z - 12), {
				w0 = 20, w1 = 44, tint = tint, alpha = (o.alpha or 0.15) * 2.7, breathe = 0.4, glow = 0.45, tail = 0.12, head = 0.3,
			})
			k:air("ShaftDust", "glow", V(s * (k.r + k.W) / 2, k.h * 0.36, z), V(k.r - k.W - 8, k.h * 0.6, 20), V(0, -0.5, 0.3), {
				w = 0.8, life = 8, rate = 3, tint = tint, alpha = 0.95, glow = 0.8, spread = 60, layer = "wall",
			})
		end
	end
end

-- The guardian sleeps and the pack waits on its pedestal. Both draw the zone's energy in.
local function shrine(k, tint, o)
	if not k.boss then
		return
	end
	o = o or {}
	local pedestal = k.slab:FindFirstChild("Pedestal")
	local sleeper = k.slab:FindFirstChild("Sleeper")
	if pedestal then
		local p = k.o:PointToObjectSpace(pedestal.WorldPosition)
		k:air("PackRise", o.sheet or "glow", p + V(0, 3.5, 0), V(12, 1, 12), V(0, 3.2, 0), {
			w = o.w or 0.7, life = 2.6, rate = 9, tint = tint, glow = 0.9, spread = 8,
		})
		k:air("PackGlint", "sparkle", p + V(0, 8, 0), V(11, 9, 11), up * 0.3, {
			w = 2.2, life = 1.1, rate = 1.6, tint = "FFFFFF", glow = 1, turn = true,
		})
	end
	if sleeper then
		local p = k.o:PointToObjectSpace(sleeper.WorldPosition)
		k:air("SleepBreath", "smoke", p + V(0, 9, -4), V(3, 1, 2), V(0, 1.6, -2.4), {
			w = 7, life = 3, every = { 3.2, 3.8 }, count = 3, tint = o.breath or "E9F4FF", alpha = 0.32, spread = 14, grow = true,
		})
		k:air("SleepAura", o.sheet or "glow", p + V(0, 5, 0), V(20, 9, 16), V(0, 1.4, 0), {
			w = o.w or 0.7, life = 4, rate = 5, tint = tint, glow = 0.9, spread = 40,
		})
	end
end

-- Falling water laid over an existing static sheet of it, with spray where it lands.
local function falls(k, part, tint, layer, o)
	o = o or {}
	local p = k:at(part)
	local size = part.Size
	local h, w = math.max(size.Y, 6), math.max(size.X, size.Z)
	local speed = o.speed or 17
	-- Nudge toward the room centre so the streaks sit in front of the sheet.
	local face = k.o:VectorToObjectSpace(part.CFrame.LookVector)
	local thin = if size.X < size.Z then k.o:VectorToObjectSpace(part.CFrame.RightVector) else face
	thin = V(thin.X, 0, thin.Z)
	thin = if thin.Magnitude > 0.1 then thin.Unit else V(1, 0, 0)
	if thin:Dot(V(-p.X, 0, -p.Z)) < 0 then
		thin = -thin
	end
	local across = thin:Cross(up)
	local front = p + thin * (math.min(size.X, size.Z) / 2 + 0.7)
	local span = V(math.abs(across.X), 0, math.abs(across.Z)) * w * 0.86 + V(0.2, 0.4, 0.2)
	k:air("Fall", "Comet", front + up * h * 0.46, span, V(0, -speed, 0), {
		w = o.w or math.clamp(h * 0.34, 2.4, 8), life = h / speed, rate = (o.rate or 0.55) * w, tint = tint, alpha = 0.75,
		glow = 0.55, streak = true, layer = layer, detail = o.detail,
	})
	k:air("Spray", "smoke", front - up * (h * 0.46 - 1), span + V(2, 0.6, 2), V(0, 2.6, 0) + thin * 1.5, {
		w = o.spray or math.clamp(w * 0.8, 5, 13), life = 1.9, rate = 2.6, tint = o.mist or "EAFFFF", alpha = 0.34, spread = 32,
		grow = true, layer = layer,
	})
end

-- Slow banks of vapor outside the glass.
local function clouds(k, tint, y, o)
	o = o or {}
	for _, s in sides do
		k:air("CloudDrift", "Shade", V(s * (k.r + (o.out or 26)), y, 0), V(4, o.tall or 16, k.r * 1.8), V(0, 0, s * 2.2), {
			w = o.w or 34, life = 20, rate = 0.28, tint = tint, alpha = o.alpha or 0.42, glow = 0.1, layer = "sky", z = -4,
		})
	end
end

-- A loose flight along both window walls, crossing behind the end walls out of sight.
local function flyby(k, count, y, o)
	local out = k.r + (o.out or 24)
	local long = (k.r + 10) / 0.745 -- already past the end wall when it turns for the far side
	local phase = k.random:NextNumber(0, 6)
	k:flock(o.name or "Flight", count, function(t, i)
		local a = t * (o.pace or 0.11) * 0.75 + phase - (i % 2) * 0.05 - i * 0.035
		return V(
			math.clamp(math.cos(a) * 1.5, -1, 1) * out + math.sin(i * 2.4) * 2.4,
			y + math.sin(t * 0.55 + i * 1.7) * 2.4 + i % 3 * 1.8,
			math.clamp(math.sin(a) * long, -k.r - 8, k.r + 8) -- between the end wall and the scenery hung close behind it
		)
	end, o)
end

local function pick(k, list)
	return list[k.random:NextInteger(1, #list)]
end

-- ── 1. Calibration Yard: machines that keep testing themselves ──────────────────────

local function drones(k, count, x, y, reach)
	local q = 1.5 -- overall scale
	for i = 1, count do
		local shell = k:solid("DroneShell", V(1.7, 4.6, 4.6) * q, "24568F", { shape = Enum.PartType.Cylinder, metal = true })
		local rim = k:solid("DroneRim", V(0.55, 5.2, 5.2) * q, "7DE3F9", { shape = Enum.PartType.Cylinder, lit = true })
		local cap = k:solid("DroneCap", V(0.7, 2.6, 2.6) * q, "E5A337", { shape = Enum.PartType.Cylinder, metal = true })
		local eye = k:solid("DroneEye", V(1.1, 1.5, 1.5) * q, "FFDA73", { shape = Enum.PartType.Cylinder, lit = true })
		local arm = k:solid("DroneArm", V(9.4, 0.36, 0.7) * q, "102751")
		local blades = {}
		for j = 1, 2 do
			blades[j] = k:solid("DroneBlade", V(4, 0.1, 0.42) * q, "CDE8F6", { clear = 0.25 })
		end
		local scan = k:solid("DroneScan", V(0.1, 0.1, 0.1), "FFFFFF", { clear = 1 })
		k:ray("ScanCone", V(0, -1, 0), V(0, -(y - 1), 0), {
			w0 = 2, w1 = 20, tint = "7DE3F9", alpha = 0.45, breathe = 0.35, carrier = scan, tail = 0.04, head = 0.3,
		})
		k:ray("ScanEdge", V(0, -1, 0), V(0, -(y - 1), 0), {
			w0 = 0.6, w1 = 2.2, tint = "DFFBFF", alpha = 0.55, carrier = scan, tail = 0.04, head = 0.2,
		})
		local s = sides[i % 2 + 1]
		k:move(function(t)
			local u = t * 0.16 + i * 1.9
			-- Linger over each station, then hurry to the next.
			local z = reach * math.sin(u + 0.22 * math.sin(u * 6))
			local f = C(s * (x + 3 * math.sin(u * 2.3)), y + 1.2 * math.sin(t * 1.3 + i), z)
				* A(0, s * -pi / 2 + 0.3 * math.sin(u * 3), 0)
				* A(0.07 * math.sin(t * 0.9 + i), 0, 0.1 * math.cos(u) * s)
			k:place(shell, f * A(0, 0, pi / 2))
			k:place(rim, f * C(0, -0.15 * q, 0) * A(0, 0, pi / 2))
			k:place(cap, f * C(0, 1.05 * q, 0) * A(0, 0, pi / 2))
			k:place(eye, f * C(0, -0.2 * q, -2.35 * q) * A(0, pi / 2, 0))
			k:place(arm, f * C(0, 0.75 * q, 0))
			for j, blade in blades do
				k:place(blade, f * C(sides[j] * 4.7 * q, 1.05 * q, 0) * A(0, t * 21 * sides[j], 0))
			end
			k:place(scan, C(f.Position) * A(0.16 * math.sin(t * 1.7 + i), 0, 0.13 * math.cos(t * 1.1 + i)))
		end)
	end
end

local function testers(k, folder)
	local groups = {}
	for _, column in folder:GetChildren() do
		if column.Name == "Column" then
			table.insert(groups, { face = k.o:ToObjectSpace(column.CFrame) * C(0, -17, 2), segments = {}, ram = {} })
		end
	end
	local moving = { Ram = true, Rim = true, Cushion = true, Target = true, Bull = true }
	for _, part in folder:GetChildren() do
		if not (moving[part.Name] or part.Name == "Segment" or part.Name == "GaugeNeedle") then
			continue
		end
		local p, best, near = k:at(part), nil, 16
		for _, group in groups do
			local flat = (group.face.Position - p) * V(1, 0, 1)
			if flat.Magnitude < near then
				best, near = group, flat.Magnitude
			end
		end
		if best then
			if moving[part.Name] then
				table.insert(best.ram, part)
			elseif part.Name == "Segment" then
				table.insert(best.segments, part)
			else
				best.needle = part
			end
		end
	end
	local puff = k:air("RamSteam", "smoke", V(0, 6, 0), V(5, 2, 3), V(0, 4, 0), {
		w = 8, life = 1.3, tint = "F2FAFF", alpha = 0.5, spread = 55, grow = true, layer = "wall", manual = true, count = 6, drag = 2,
	})
	local chime = k:air("RamGlint", "sparkle", V(0, 12, 0), V(8, 8, 2), up * 0.4, {
		w = 4, life = 0.7, tint = "FFE6AE", glow = 1, layer = "wall", manual = true, count = 5, turn = true, flash = true,
	})
	for i, group in groups do
		table.sort(group.segments, function(a, b)
			return a.Position.Y < b.Position.Y
		end)
		local base = 0
		for _, part in group.segments do
			base += if part.Color.B > 0.85 then 1 else 0
		end
		local setRam = k:rig(group.ram, group.face)
		local setNeedle = group.needle and k:rig({ group.needle }, group.face * C(0, 31, 2))
		local shown, struck, settled = base, true, false
		k:move(function(t)
			local u = (t + i * 1.63) % 8.2
			if u < 0.4 and struck then
				struck = false
				k:fire(puff, (group.face * C(0, 5, 9)).Position)
				k:fire(chime, (group.face * C(0, 11, 11)).Position)
			elseif u > 1 then
				struck = true
			end
			if u < 1.6 then
				settled = false
				local push = if u < 0.09 then u / 0.09 else math.exp(-(u - 0.09) * 3.6) * math.cos((u - 0.09) * 13)
				setRam(group.face * C(0, 0, -2 * push))
			elseif not settled then
				settled = true
				setRam(group.face)
			end
			local force = if u < 0.35 then u / 0.35 else math.clamp(1 - (u - 1.1) / 3.4, 0, 1)
			local lit = base + math.floor((5 - base) * force + 0.5)
			if lit ~= shown then
				shown = lit
				for j, part in group.segments do
					part.Color = Color3.fromHex(if j > lit then "486487" elseif j > 4 then "FFC04A" else "7DE3F9")
				end
			end
			if setNeedle then
				-- The rig already carries its resting tilt; swing past it and quiver back.
				setNeedle(group.face * C(0, 31, 2) * A(0, 0, -(1.25 * force) - 0.05 * math.sin(t * 7 + i)))
			end
		end)
	end
end

function Floors.CalibrationYard(k)
	motes(k, "DDF4FF", { rate = 6 })
	shafts(k, "D6F1FF")
	clouds(k, "FFFFFF", k.h * 0.86, { out = 30, alpha = 0.6 })
	flyby(k, 5, k.h * 0.62, { tint = "F4F7FA", wing = "C9D8E6", out = 26, size = 1.15 })
	for _, s in sides do
		k:runner("PowerRail", { V(s * 8.4, k.h - 2.6, -k.r + 6), V(s * 8.4, k.h - 2.6, k.r - 6) }, {
			tint = "8FEBFF", w = 1.5, speed = 120, tail = 0.5, gap = { 2.5, 5 }, first = 1 + s,
		})
	end
	if k.boss then
		drones(k, 2, 84, 42, 72)
		-- A diagnostic projection idles on the navy recess behind the Custodian.
		k:halo("DiagnosticRing", C(0, 28, 95) * A(0, pi, 0), 13, 25, 20, {
			w0 = 2.4, w1 = 5, tint = "68DDF9", alpha = 0.6, glow = 1, turn = 0.16, tail = 0.05, head = 0.3,
		})
		k:halo("DiagnosticCore", C(0, 28, 94.6) * A(0, pi, 0), 5, 11, 8, {
			w0 = 1.6, w1 = 3, tint = "FFE28A", alpha = 0.6, glow = 1, turn = -0.3, tail = 0.05, head = 0.3,
		})
		for _, s in sides do
			k:halo("DiagnosticDial", C(s * 45, 28, 95) * A(0, pi, 0), 6, 14, 12, {
				w0 = 1.4, w1 = 3.4, tint = "8CEBFF", alpha = 0.5, glow = 1, turn = s * 0.24, tail = 0.05, head = 0.3,
			})
		end
		k:runner("DiagnosticScan", { V(-58, 8, 95), V(58, 8, 95), V(58, 46, 95), V(-58, 46, 95), V(-58, 8, 95) }, {
			tint = "7DE3F9", w = 1.1, speed = 46, tail = 0.7, gap = { 1, 1 }, loop = true,
		})
		shrine(k, "8CEBFF")
	else
		drones(k, 4, 113, 44, 92)
		-- Floor vents along the walls exhale between the testing machines.
		for i, at in { V(-120, 1, -8), V(120, 1, -34), V(-120, 1, 62), V(120, 1, 34) } do
			k:air("VentSteam", "smoke", at, V(5, 1, 5), V(0, 10, 0), {
				w = 15, life = 2.6, every = { 3.5 + i * 0.4, 8 }, count = 7, tint = "EAF6FF", alpha = 0.32, spread = 9, grow = true, drag = 0.6, layer = "wall",
			})
		end
		k:late("TrainingStations", function(folder)
			testers(k, folder)
		end)
	end
end

-- ── 2. Relay Grove: the signal posts talk to each other through the canopy ───────────

function Floors.RelayGrove(k)
	motes(k, "E2FF86", { rate = 5, w = 0.95, life = 6, spread = 180, drift = V(0.5, 0.7, 0.2), blink = true, glow = 1 })
	k:air("CanopyLeaves", "Leaf", V(0, k.h * 0.6, 0), V(k.W * 1.8, 8, k.D * 1.8), V(0.8, -3.4, 0.5), {
		w = 2, life = k.h * 0.6 / 3.2, rate = 2.6, tint = "9FDE57", tint2 = "F0C65A", spin = 80, spread = 14, glow = 0.05,
	})
	for _, s in sides do
		k:air("MarginLeaves", "Leaf", V(s * (k.r + k.W) / 2, k.h * 0.62, 0), V(k.r - k.W - 14, 10, k.r * 1.7), V(-s * 0.9, -3.2, 0.7), {
			w = 2.2, life = k.h * 0.6 / 3, rate = 2.4, tint = "7ECB4B", tint2 = "FFD166", spin = 90, spread = 16, glow = 0.05, layer = "wall",
		})
		for _, z in sides do
			k:air("Butterflies", "Butterfly", V(s * (k.W + 16), 8, z * k.D * 0.62), V(14, 7, 30), V(-s * 0.8, 0.7, z), {
				w = 1.9, life = 7, rate = 0.4, tint = if z == s then "FFE07A" else "9BE8FF", spread = 70, tilt = s * 14, layer = "wall", detail = true,
			})
		end
	end
	shafts(k, "E8FFB8", { alpha = 0.17 })
	flyby(k, 6, k.h * 0.55, { tint = "2FAE6B", wing = "F2C94C", out = 22, size = 0.95, flap = 12, pace = 0.13 })
	for i, part in k:named("Falls", false) do
		if i <= 6 or not k.mobile then
			falls(k, part, "E9FFFF", "sky", { detail = i > 4, rate = 0.42 })
		end
	end

	if k.boss then
		-- Sap light climbs the split trunk and gathers over the Marshal.
		k:air("SapRise", "glow", V(0, 16, 80), V(52, 4, 5), V(0, 5, -0.5), {
			w = 1.1, life = 7, rate = 6, tint = "CEF666", tint2 = "FFE27A", glow = 1, spread = 14, layer = "wall",
		})
		k:air("HeartGlow", "glow", V(0, 47, 81), V(8, 8, 1), Vector3.zero, {
			w = 26, life = 4, rate = 0.6, tint = "B9F25C", alpha = 0.3, glow = 1, layer = "wall",
		})
		local loop = {}
		for i = 0, 28 do
			local a = i / 28 * 2 * pi
			table.insert(loop, V(math.cos(a) * 84, 47 + 4 * math.sin(a * 3), math.sin(a) * 76))
		end
		for i = 1, 2 do
			k:runner("RelayLap", loop, { tint = if i == 1 then "D8FF72" else "FFD977", w = 1.5, speed = 52, tail = 1, gap = { 1, 1 }, loop = true, first = i * 4.5 })
		end
		shrine(k, "D8FF72")
		return
	end

	-- A message runs post to post down the hall. Each keeper swings its arms to pass it on.
	local posts, route = {}, {}
	for i = 1, 5 do
		local model = k.room:FindFirstChild("SignalPost" .. i, true)
		local beacon = model and model:FindFirstChild("Beacon")
		local gear = model and model:FindFirstChild("RelayGear")
		if beacon and gear then
			local arms = {}
			for _, part in model:GetChildren() do
				if part.Name == "SignalArm" or part.Name == "SignalRim" or part.Name == "ArmStripe" then
					table.insert(arms, part)
				end
			end
			local pivot = k.o:ToObjectSpace(gear.CFrame) * A(0, -pi / 2, 0)
			table.insert(posts, { beacon = beacon, at = k:at(beacon), pivot = pivot, set = k:rig(arms, pivot), heat = 0 })
		end
	end
	if #posts < 2 then
		return
	end
	local stops = {}
	for i, post in posts do
		if i > 1 then
			local a, b = posts[i - 1].at, post.at
			for j = 1, 7 do
				local u = j / 8
				table.insert(route, a:Lerp(b, u) + up * 14 * math.sin(u * pi))
			end
		end
		table.insert(route, post.at + up * 1)
		stops[#route] = post
	end
	local flash = k:air("BeaconFlash", "sparkle", V(0, 34, 0), V(5, 5, 5), up * 0.4, {
		w = 7, life = 0.7, tint = "E9FF9B", glow = 1, layer = "wall", manual = true, count = 4, flash = true, turn = true,
	})
	local ready = {}
	for i, post in posts do
		ready[i] = post.beacon
	end
	k:runner("RelayMessage", route, {
		tint = "D8FF72", w = 1.9, speed = 74, tail = 0.9, gap = { 2, 3.5 },
		arrive = function(leg)
			local post = stops[leg]
			if post then
				post.heat = 1
				k:fire(flash, post.at)
			end
		end,
	})
	k:move(function(t, dt)
		for i, post in posts do
			post.heat = math.max(0, post.heat - dt / 2.6)
			local wave = post.heat * post.heat
			post.set(post.pivot * A(0, 0, 0.9 * wave * math.sin(t * 9) + 0.035 * math.sin(t * 0.8 + i)))
		end
	end)
	k:lamps(ready, "A9D940", "F6FFC0", function(i, t)
		return math.max(posts[i].heat, 0.25 + 0.2 * math.sin(t * 2 + i))
	end)
end

-- ── 3. Sunwell Basin: working water, turning wheels and a breathing sun ──────────────

function Floors.SunwellBasin(k)
	motes(k, "FFE9A0", { rate = 6, w = 0.6, drift = V(0.4, 0.8, 0.2) })
	shafts(k, "FFE3A0", { alpha = 0.19 })
	clouds(k, "FFF3D8", k.h * 0.88, { out = 40, alpha = 0.5 })
	flyby(k, 5, k.h * 0.58, { tint = "FFF4DE", wing = "F2B76A", out = 20, size = 1.25, flap = 6.5, pace = 0.09 })

	local x, run = if k.boss then 73 else 101, if k.boss then 180 else 270
	for _, s in sides do
		k:air("ChannelRings", "Ripple", V(s * x, 1.12, 0), V(9, 0.1, run - 12), Vector3.zero, {
			w = 7, life = 2.8, rate = 3, tint = "D9FFFF", alpha = 0.9, glow = 0.6, flat = true, layer = "wall",
		})
		k:air("ChannelFlow", "Comet", V(s * x, 1.2, 0), V(9, 0.2, run - 30), V(0, 0, 13), {
			w = 6, life = 2, rate = 5, tint = "E4FFFF", alpha = 0.6, glow = 0.6, streak = true, layer = "wall",
		})
		k:air("ChannelGlints", "sparkle", V(s * x, 1.8, 0), V(11, 0.6, run - 12), up * 0.2, {
			w = 2.4, life = 1, rate = 3, tint = "FFFFFF", glow = 1, turn = true, layer = "wall",
		})
		-- Heat lifts off the sunlit stone between the water and the windows.
		k:air("StoneHeat", "Heat", V(s * (k.r - 16), 9, 0), V(10, 3, k.r * 1.5), V(0, 2, 0), {
			w = 15, life = 4, rate = 1, tint = "FFE7B8", alpha = 0.22, layer = "wall", detail = true,
		})
	end
	for _, part in k:named("Cascade", true) do
		falls(k, part, "F0FFFF", "wall", { speed = 13, rate = 0.8, spray = 7, w = 3.6 })
	end
	for i, part in k:named("Spill", false) do
		falls(k, part, "F0FFFF", "sky", { detail = i > 3 })
	end

	local splash = {}
	for i = 1, 5 do
		local lift = k.room:FindFirstChild("CanalLift" .. i, true)
		local wheel = lift and lift:FindFirstChild("Wheel")
		if not wheel then
			continue
		end
		local parts = {}
		for _, part in lift:GetChildren() do
			if ({ Wheel = 1, Recess = 1, Spoke = 1, Paddle = 1, PaddleInset = 1, Hub = 1, Axle = 1 })[part.Name] then
				table.insert(parts, part)
			end
		end
		local center = C(k:at(wheel))
		local axis = k.o:VectorToObjectSpace(wheel.CFrame.RightVector)
		local set = k:rig(parts, center)
		local way = if k:at(wheel).X > 0 then 1 else -1
		k:move(function(t)
			set(center * CFrame.fromAxisAngle(axis, way * (t * 0.42 + 0.06 * math.sin(t * 1.7 + i))))
		end)
		local foot = center.Position - up * 13
		k:air("WheelSpray", "smoke", foot + V(0, 1, 0), V(9, 1, 9), V(0, 4, 0), {
			w = 7, life = 1.6, rate = 3, tint = "EFFFFF", alpha = 0.42, spread = 35, grow = true, layer = "wall",
		})
		splash[i] = k:air("WheelDrops", "glow", foot + V(0, 3, 0), V(11, 2, 7), V(0, 12, 0), {
			w = 0.55, life = 1.1, rate = 9, tint = "D4FBFF", glow = 0.8, spread = 32, fall = V(0, -24, 0), layer = "wall",
		})
	end

	-- The great disk behind the route gives off slow turning rays.
	local z = if k.boss then 82 else 134
	k:halo("SunRays", C(0, if k.boss then 42 else 39, z) * A(0, pi, 0), 17, if k.boss then 48 else 38, 14, {
		w0 = 4, w1 = 13, tint = "FFE48C", alpha = 0.5, glow = 1, bright = 1.6, turn = 0.07, breathe = 0.3, tail = 0.08, head = 0.6,
	})
	k:air("SunBreath", "glow", V(0, if k.boss then 42 else 39, z - 2), V(4, 4, 1), Vector3.zero, {
		w = 62, life = 5, rate = 0.6, tint = "FFD568", alpha = 0.26, glow = 1, layer = "wall",
	})

	-- A dust devil wanders the valley outside, one window wall at a time.
	local whirl = {}
	for j = 0, 2 do
		whirl[j + 1] = k:air("DustDevil", "smoke", V(k.r + 25, 6 + j * 10, 0), V(3 + j * 3, 5, 3 + j * 3), V(0, 9, 0), {
			w = 8 + j * 5, life = 1.6, rate = 5, tint = "F2B873", alpha = 0.55, spin = 200, spread = 18, layer = "sky",
		})
	end
	k:move(function(t)
		local u = t * 0.055
		local s = if math.floor(u) % 2 == 0 then 1 else -1
		local along = (u % 1 * 2 - 1) * k.r * s
		for j, row in whirl do
			k:place(row.part, C(s * (k.r + 25) + math.sin(t * 5 + j) * j * 0.8, 4 + j * 9, along + math.cos(t * 5 + j) * j * 0.8))
		end
	end)
	k:event(6, 11, 18, function()
		-- Sun flare: the rays swell and gold runs down the channels.
		for _, row in k.beams do
			if row.beam.Name == "SunRays" then
				k:tween(2.8, function(u)
					row.gain = 1 + 1.3 * math.sin(u * pi)
				end)
			end
		end
	end)
	shrine(k, "FFE27A")
end

-- ── 4. Rime Array: snow in the air, aurora in the vault, prisms on the instruments ───

function Floors.RimeArray(k)
	k:air("HallSnow", "Snow", V(0, k.h * 0.55, 0), V(k.W * 2, 10, k.D * 2), V(0.7, -3.5, 0.4), {
		w = 1.15, life = k.h * 0.55 / 3.3, rate = if k.boss then 4 else 7, tint = "F3FBFF", spin = 70, spread = 12, glow = 0.6,
	})
	motes(k, "CFEFFF", { rate = 2.5, w = 0.45, drift = V(0.8, 0.2, 0.3) })
	for _, s in sides do
		k:air("MarginSnow", "Snow", V(s * (k.r + k.W) / 2, k.h * 0.68, 0), V(k.r - k.W - 14, 8, k.r * 1.8), V(-s * 1.1, -4, 0.8), {
			w = 1.25, life = k.h * 0.68 / 3.8, rate = 3.4, tint = "FFFFFF", spin = 80, spread = 12, glow = 0.55, layer = "wall",
		})
		k:air("FrostMist", "smoke", V(s * (k.r + k.W) / 2, 2.4, 0), V(k.r - k.W - 20, 1, k.r * 1.8), V(0, 0.15, 1.6), {
			w = 28, life = 9, rate = 1, tint = "D9EDFF", alpha = 0.24, layer = "wall",
		})
		k:air("Blizzard", "BlizzardSheet", V(s * (k.r + 18), k.h * 0.5, 0), V(6, 22, k.r * 1.8), V(0, -7, s * 9), {
			w = 58, life = 3.2, rate = 1.1, tint = "FFFFFF", alpha = 0.75, glow = 0.4, layer = "sky",
		})
		-- Aurora outside the glass and folded under the vault.
		for i, tint in { "6DF5C8", "8FA6FF" } do
			k:air("SkyAurora", "Ribbon", V(s * (k.r + 33), k.h * 0.74 + i * 5, 0), V(3, 6, k.r * 1.5), V(0, 0, s * 2.5), {
				w = 74, life = 12, rate = 0.16, tint = tint, alpha = 0.6, glow = 1, layer = "sky",
			})
		end
		k:air("VaultAurora", "Ribbon", V(s * k.r * 0.34, k.h - 15, 0), V(20, 3, k.r * 1.3), V(0.8 * s, 0, 2), {
			w = 62, life = 11, rate = 0.24, tint = if s == 1 then "7CF7D2" else "B59CFF", alpha = 0.42, glow = 1, layer = "wall",
		})
	end
	shafts(k, "CFE6FF", { alpha = 0.11 })

	-- Refracted beams sweep the vault from every lens inside the room.
	local spectrum = { "FF9EC7", "FFF2A6", "8FF1FF" }
	for i, row in k:models("Refractor", true) do
		if i > 4 then
			break
		end
		local s = math.sign(row.at.X)
		local carrier = k:solid("PrismMount", V(0.1, 0.1, 0.1), "FFFFFF", { clear = 1 })
		for j, tint in spectrum do
			local spread = (j - 2) * 0.075
			local aim = V(math.sin(spread), 0, -math.cos(spread))
			k:ray("PrismRay", aim * 5, aim * 88, {
				w0 = 0.7, w1 = 7, tint = tint, alpha = 0.42, breathe = 0.3, carrier = carrier, tail = 0.04, head = 0.55,
			})
		end
		k:move(function(t)
			local yaw = s * pi / 2 + 0.6 * math.sin(t * 0.23 + i * 1.7)
			k:place(carrier, C(row.at + up * row.size.Y * 0.18) * A(0, yaw, 0) * A(0.52 + 0.1 * math.sin(t * 0.31 + i), 0, 0))
		end)
	end
	for i, row in k:models("Globe", true) do
		local radius = math.min(row.size.X, row.size.Z) * 0.62
		local orbit = {}
		for j = 0, 24 do
			local a = j / 24 * 2 * pi
			table.insert(orbit, row.at + (A(0.4, 0, 0.35 * (i % 2 * 2 - 1)) * V(math.cos(a) * radius, 0, math.sin(a) * radius)))
		end
		k:runner("GlobeOrbit", orbit, { tint = "BDF3FF", w = 0.9, speed = 20 + i, tail = 0.9, gap = { 1, 1 }, loop = true })
	end
	local quartz = k:named("GlacialQuartz", true)
	local glint = k:air("QuartzGlint", "sparkle", V(0, 10, 0), V(7, 9, 7), up * 0.2, {
		w = 5, life = 1, tint = "E9FCFF", glow = 1, manual = true, count = 2, layer = "wall", turn = true, flash = true,
	})
	if #quartz > 0 then
		k:event(1, 0.5, 1.3, function()
			k:fire(glint, k:at(pick(k, quartz)) + up * 2)
		end)
	end
	for i, row in k:models("Pennant", true) do
		local set = {}
		for _, part in row.model:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(set, part)
			end
		end
		local face = row.pivot.Rotation
		local top = C(row.at + up * row.size.Y / 2) * face
		local pose = k:rig(set, top)
		k:move(function(t)
			pose(top * A(0.035 * math.sin(t * 0.9 + i), 0, 0.03 * math.sin(t * 0.63 + i * 2)))
		end)
	end

	-- A gust crosses the gallery and lifts snow off the sills.
	local gusts, lifts = {}, {}
	for i, s in sides do
		gusts[i] = k:air("SnowGust", "Gust", V(s * (k.r + k.W) / 2, 14, -k.r * 0.5), V(k.r - k.W - 20, 20, k.r * 0.7), V(0, 0.4, 34), {
			w = 22, life = 1.8, tint = "F2FAFF", alpha = 0.8, manual = true, count = 6, layer = "wall",
		})
		lifts[i] = k:air("SnowLift", "Snow", V(s * (k.r - 9), 13, 0), V(6, 2, k.r * 1.6), V(-s * 7, 3, 9), {
			w = 1.1, life = 3, tint = "FFFFFF", manual = true, count = 26, layer = "wall", fall = V(0, -4, 0), spread = 25, spin = 120,
		})
	end
	k:event(5, 9, 16, function()
		for i in sides do
			k:fire(gusts[i])
			k:fire(lifts[i])
		end
	end)
	if k.boss then
		k:halo("IrisRays", C(0, 45, 88) * A(0, pi, 0), 12, 42, 12, {
			w0 = 1.4, w1 = 8, tint = "9DEBFF", tint2 = "B9A6FF", alpha = 0.26, turn = -0.08, breathe = 0.4, tail = 0.06, head = 0.6,
		})
		shrine(k, "C6F4FF", { sheet = "Snow", w = 1.2, breath = "F2FBFF" })
	end
end

-- ── 5. Cinder Works: live hearths, a travelling ladle and a restless caldera ─────────

local function ladles(k)
	local top = k.h - 11
	for i, s in sides do
		local x = s * 24
		k:solid("LadleRail", V(1.6, 1.8, 2 * k.r - 14), "486170", { metal = true, at = C(x, top - 1.05, 0) })
		local trolley = k:solid("LadleTrolley", V(5, 1.7, 6.4), "8E3B2E")
		local band = k:solid("LadleBand", V(5.3, 0.6, 6.7), "EBA83E", { metal = true })
		local cables = {}
		for j = 1, 2 do
			cables[j] = k:solid("LadleCable", V(0.35, 5, 0.35), "2D2A35")
		end
		local pot = k:solid("LadlePot", V(4.6, 6.4, 6.4), "443B48", { shape = Enum.PartType.Cylinder })
		local lip = k:solid("LadleLip", V(0.8, 7.1, 7.1), "EBA83E", { shape = Enum.PartType.Cylinder, metal = true })
		local melt = k:solid("LadleMelt", V(0.5, 5.6, 5.6), "FFB347", { shape = Enum.PartType.Cylinder, lit = true })
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = Color3.fromHex("FF9A3D"), 26, 1.1
		light.Parent = melt
		local drip = k:air("LadleSparks", "glow", V(x, top - 12, 0), V(4, 1, 4), V(0, -3, 0), {
			w = 1.1, life = 1.7, rate = 9, tint = "FFD27A", tint2 = "FF7A2E", glow = 1, spread = 35, fall = V(0, -10, 0),
		})
		local smoke = k:air("LadleFume", "smoke", V(x, top - 6, 0), V(3, 1, 3), V(0, 2.4, 0), {
			w = 6, life = 1.6, rate = 1.6, tint = "FFB98A", alpha = 0.3, grow = true, spread = 20, layer = "wall",
		})
		local reach = k.r - 24
		k:move(function(t)
			local u = t * 0.1 + i * 2.2
			local z = reach * math.sin(u)
			local swing = -0.1 * math.cos(u * 1) * math.sin(t * 1.4)
			local head = C(x, top - 2.9, z)
			local hang = head * A(swing, 0, 0)
			k:place(trolley, head)
			k:place(band, head * C(0, -0.4, 0))
			for j, cable in cables do
				k:place(cable, hang * C(0, -3, sides[j] * 2.7))
			end
			local flat = A(0, 0, pi / 2)
			k:place(pot, hang * C(0, -7.4, 0) * flat)
			k:place(lip, hang * C(0, -5.5, 0) * flat)
			k:place(melt, hang * C(0, -5.05, 0) * flat)
			k:place(drip.part, hang * C(0, -9.8, 0) * A(pi, 0, 0))
			k:place(smoke.part, hang * C(0, -4.2, 0))
		end)
	end
end

function Floors.CinderWorks(k)
	motes(k, "FFB25E", { rate = 9, w = 0.8, life = 6, drift = V(0.4, 1.5, 0.3), tint2 = "FF6A2E", glow = 1 })
	shafts(k, "FFC58F", { alpha = 0.13 })
	for _, s in sides do
		k:air("FloorHaze", "smoke", V(s * (k.r + k.W) / 2, 3, 0), V(k.r - k.W - 20, 1, k.r * 1.8), V(0, 0.2, 1.3), {
			w = 26, life = 8, rate = 0.8, tint = "C98A78", alpha = 0.16, layer = "wall",
		})
	end

	-- Hearths burn. Hanging cages only smoulder.
	local hearths, lights = {}, {}
	for _, part in k:named("Firebox", true) do
		local p, size = k:at(part), part.Size
		local light = part:FindFirstChildWhichIsA("PointLight")
		if light then
			table.insert(lights, { light = light, base = light.Brightness, seed = k.random:NextNumber(0, 20) })
		end
		if size.X >= 9 and size.Y < 2.5 then
			local inward = k.o:VectorToObjectSpace(part.CFrame.LookVector) * -1
			table.insert(hearths, p)
			local wide = V(math.max(1, math.abs(inward.Z) * size.X * 0.7), 0.4, math.max(1, math.abs(inward.X) * size.X * 0.7))
			k:air("HearthFlame", "Flame", p + up * 1.8, wide, V(0, 2.6, 0), {
				w = 4.6, life = 0.75, rate = 8, tint = "FFFFFF", tint2 = "FF9A4A", glow = 0.85, spread = 10, layer = "wall", tilt = 0,
			})
			k:air("HearthLick", "FlameLick", p + up * 3.4, V(1.5, 0.5, 1.5), V(0, 1.2, 0), {
				w = size.X * 1.5, life = 0.8, rate = 2.4, tint = "FFA443", alpha = 0.75, glow = 1, layer = "wall",
			})
			k:air("HearthEmbers", "glow", p + up * 3, wide, V(0, 7.5, 0) + inward * 1.6, {
				w = 1.1, life = 2.8, rate = 7, tint = "FFD48A", tint2 = "FF6A2E", glow = 1, spread = 24, layer = "wall",
			})
			k:air("HearthHeat", "Heat", p + up * 9, wide, V(0, 4, 0), {
				w = 11, life = 2, rate = 0.8, tint = "FFD9B0", alpha = 0.22, layer = "wall", detail = true,
			})
		elseif size.Y >= 6 and size.Y < 9 then
			k:air("CageEmber", "glow", p - up * 3.6, V(3, 0.4, 3), V(0, -1.4, 0), {
				w = 0.9, life = 3.4, rate = 1.4, tint = "FFC171", tint2 = "FF6A2E", glow = 1, spread = 50, layer = "wall", detail = true,
			})
		end
	end
	local tick = 0
	k:move(function(t, dt)
		tick += dt
		if tick < 0.09 then
			return
		end
		tick = 0
		for _, row in lights do
			row.light.Brightness = row.base * (0.94 + 0.2 * math.noise(t * 2.6, row.seed))
		end
	end)

	local calderas = k:named("Caldera", false)
	k:lamps(k:named("Lava", false), "E8542E", "FFC06A", function(i, t)
		return 0.5 + 0.5 * math.sin(t * 1.1 + i * 1.9)
	end)
	for i, part in calderas do
		local p = k:at(part)
		k:air("CalderaPlume", "smoke", p + up * 3, V(4, 1, 4), V(0, 5, 1.2), {
			w = 17, life = 4.5, rate = 1, tint = "A2707A", tint2 = "6D5878", alpha = 0.6, grow = true, spread = 12, layer = "sky", detail = i % 2 == 0,
		})
		k:air("CalderaSpit", "glow", p + up * 1.5, V(4, 0.6, 3), V(0, 13, 0), {
			w = 0.9, life = 1.7, rate = 3, tint = "FFD27A", tint2 = "FF5A28", glow = 1, spread = 26, fall = V(0, -15, 0), layer = "sky",
		})
	end
	if #calderas > 0 then
		local jet = k:air("EruptionJet", "Comet", V(0, 34, 0), V(4, 1, 3), V(0, 34, 0), {
			w = 5, life = 1.7, tint = "FFE1A0", tint2 = "FF5A28", glow = 1, streak = true, spread = 30, fall = V(0, -34, 0), manual = true, count = 26, layer = "sky",
		})
		local bloom = k:air("EruptionBloom", "glow", V(0, 34, 0), V(1, 1, 1), Vector3.zero, {
			w = 46, life = 1.4, tint = "FF9A4A", alpha = 0.6, glow = 1, manual = true, count = 1, layer = "sky",
		})
		k:event(4, 6, 12, function()
			local p = k:at(pick(k, calderas))
			k:fire(jet, p + up * 2)
			if k.flashes then
				k:fire(bloom, p + up * 3)
			end
			k:tween(0.35, function() end, function()
				k:fire(jet, p + up * 2, 14)
			end)
		end)
	end
	if #hearths > 0 then
		local shower = k:air("ForgeShower", "Comet", V(0, 8, 0), V(5, 1, 5), V(0, 17, 0), {
			w = 3.6, life = 1.2, tint = "FFF0B8", tint2 = "FF8A35", glow = 1, streak = true, spread = 48, fall = V(0, -38, 0), manual = true, count = 24, layer = "wall",
		})
		k:event(2, 2.4, 5, function()
			k:fire(shower, pick(k, hearths) + up * 3)
		end)
	end
	ladles(k)
	shrine(k, "FFB45A", { breath = "FFB98A" })
end

-- ── 6. Reclamation Yard: falling springs, lantern boats and pollen ───────────────────

function Floors.ReclaimYard(k)
	motes(k, "C9FFD8", { rate = 4, w = 0.65, spread = 120, tint2 = "F6FFB8" })
	k:air("Pollen", "Seed", V(0, 16, 0), V(k.W * 1.8, 22, k.D * 1.8), V(0.8, 0.3, 0.6), {
		w = 1.15, life = 9, rate = if k.boss then 0.9 else 1.6, tint = "FBFFEA", spin = 26, spread = 60, glow = 0.3,
	})
	shafts(k, "DFFFE9", { alpha = 0.16 })
	flyby(k, 5, k.h * 0.64, { tint = "FFFFFF", wing = "BFE8F2", out = 18, size = 1.1, flap = 7, pace = 0.1 })
	for i, part in k:named("Spring", false) do
		falls(k, part, "F2FFFF", "sky", { detail = i > 8, rate = 0.8, spray = 10 })
	end
	for _, row in k:models("Spill", true) do
		k:air("CourtSpillMist", "smoke", V(row.at.X, 3, row.at.Z - math.sign(row.at.Z) * row.size.Z * 0.4), V(row.size.X * 0.7, 1, 3), V(0, 3, 0), {
			w = 13, life = 2.4, rate = 5, tint = "EDFFFF", alpha = 0.38, grow = true, spread = 30, layer = "wall",
		})
		k:air("CourtSpillFall", "Comet", V(row.at.X, row.size.Y * 0.62, row.at.Z - math.sign(row.at.Z) * row.size.Z * 0.42), V(row.size.X * 0.42, 1, 0.5), V(0, -17, 0), {
			w = 7, life = row.size.Y * 0.58 / 17, rate = 11, tint = "F2FFFF", alpha = 0.7, glow = 0.6, streak = true, layer = "wall",
		})
	end
	for _, row in k:models("Cistern", true) do
		k:air("CisternBubbles", "bubble", row.at + up * (row.size.Y * 0.5 + 0.6), V(row.size.X * 0.42, 0.6, row.size.Z * 0.42), V(0, 2.2, 0), {
			w = 1.7, life = 3, rate = 1.7, tint = "B8FFF2", glow = 0.6, spread = 18, layer = "wall",
		})
	end
	for _, s in sides do
		k:air("PoolRings", "Ripple", V(s * (k.r + k.W) / 2, 0.05, 0), V(k.r - k.W - 22, 0.1, k.r * 1.8), Vector3.zero, {
			w = 17, life = 3.4, rate = 3.4, tint = "F2FFFF", glow = 0.8, flat = true, layer = "wall",
		})
		k:air("PoolGlints", "sparkle", V(s * (k.r + k.W) / 2, 0.8, 0), V(k.r - k.W - 22, 0.5, k.r * 1.8), up * 0.2, {
			w = 3, life = 1.1, rate = 5, tint = "EFFFFF", glow = 1, turn = true, layer = "wall",
		})
		k:air("PoolMist", "smoke", V(s * (k.r + k.W) / 2, 2.6, 0), V(k.r - k.W - 24, 1, k.r * 1.7), V(0, 0.2, 1.2), {
			w = 24, life = 8, rate = 0.8, tint = "CFF7F2", alpha = 0.16, layer = "wall", detail = true,
		})
		for _, z in sides do
			k:air("Dragonflies", "Butterfly", V(s * (k.W + 14), 6, z * k.D * 0.6), V(12, 5, 34), V(-s, 0.4, z * 1.6), {
				w = 1.7, life = 6, rate = 0.35, tint = if z == 1 then "8CF3FF" else "C8FF8A", spread = 75, layer = "wall", detail = true, fps = 30,
			})
		end
	end

	-- Paper lantern boats circle the reservoir behind the stations.
	local lane = if k.boss then 88 else 137
	local ends = if k.boss then 68 else 121
	local perimeter = 4 * (lane + ends)
	local function along(d)
		d %= perimeter
		if d < 2 * ends then
			return V(lane, 0, -ends + d), 0
		elseif d < 2 * ends + 2 * lane then
			return V(lane - (d - 2 * ends), 0, ends), 1
		elseif d < 4 * ends + 2 * lane then
			return V(-lane, 0, ends - (d - 2 * ends - 2 * lane)), 2
		end
		return V(-lane + (d - 4 * ends - 2 * lane), 0, -ends), 3
	end
	local count = if k.boss then 6 else 10
	local lit = {}
	for i = 1, count do
		local hull = k:solid("BoatHull", V(4.4, 0.7, 6.4), "8C5A35")
		local rim = k:solid("BoatRim", V(5, 0.35, 7), "EBA83E", { metal = true })
		local prow = k:solid("BoatProw", V(3.6, 0.7, 2.2), "8C5A35", { wedge = true })
		local paper = k:solid("BoatLantern", V(2.7, 3.3, 2.7), "FFD98A", { lit = true })
		local cap = k:solid("BoatCap", V(3.2, 0.4, 3.2), "147A74")
		table.insert(lit, paper)
		local wake = k:air("BoatWake", "Ripple", V(0, 0.1, 0), V(1, 0.1, 1), Vector3.zero, {
			w = 9, life = 2.2, rate = 0.9, tint = "D9FFFF", alpha = 0.8, glow = 0.6, flat = true, layer = "wall",
		})
		k:move(function(t)
			local d = t * 4.2 + (i - 1) / count * perimeter
			local a, b = along(d), along(d + 5)
			local f = CFrame.lookAt(a, b) * C(1.4 * math.sin(t * 0.4 + i * 2), 0.18 + 0.14 * math.sin(t * 1.5 + i), 0)
				* A(0.04 * math.sin(t * 1.3 + i), 0, 0.06 * math.sin(t * 1.1 + i * 2))
			k:place(hull, f)
			k:place(rim, f * C(0, 0.42, 0))
			k:place(prow, f * C(0, 0, -4.3) * A(0, 0, 0))
			k:place(paper, f * C(0, 2.3, 0.4))
			k:place(cap, f * C(0, 4.1, 0.4))
			k:place(wake.part, C(a.X, -0.05, a.Z))
		end)
	end
	k:lamps(lit, "FFC766", "FFF0C2", function(i, t)
		return 0.5 + 0.5 * math.noise(t * 1.4, i * 7)
	end)

	-- Sky islands breathe up and down behind the aqueduct.
	local islands = {}
	for _, part in k:named("Island", false) do
		table.insert(islands, { center = k:at(part), parts = { part } })
	end
	for _, name in { "Meadow", "Crag", "Trunk", "Crown" } do
		for _, part in k:named(name, false) do
			local p = k:at(part)
			for _, island in islands do
				if (island.center - p).Magnitude < 20 and p.Y > island.center.Y - 9 and p.Y < island.center.Y + 24 then
					table.insert(island.parts, part)
					break
				end
			end
		end
	end
	for i, island in islands do
		if k.mobile and i % 2 == 0 then
			continue
		end
		local base = C(island.center)
		local set = k:rig(island.parts, base)
		k:move(function(t)
			set(base * C(0, 1.5 * math.sin(t * 0.5 + i * 1.9), 0) * A(0, 0.03 * math.sin(t * 0.31 + i), 0))
		end)
	end

	-- Now and then a drip falls from the vault and rings the pool.
	local drop = k:air("VaultDrip", "Comet", V(0, k.h - 14, 0), V(0.2, 0.2, 0.2), V(0, -46, 0), {
		w = 3, life = (k.h - 14) / 46, tint = "DFFFFF", glow = 0.8, streak = true, manual = true, count = 1, layer = "wall", flash = true,
	})
	local ring = k:air("DripRing", "Ripple", V(0, 0.08, 0), V(0.2, 0.1, 0.2), Vector3.zero, {
		w = 13, life = 1.6, tint = "EFFFFF", glow = 0.9, flat = true, manual = true, count = 1, layer = "wall",
	})
	k:event(2, 1.6, 4, function()
		local s = pick(k, sides)
		local p = V(s * k.random:NextNumber(k.W + 12, k.r - 22), 0.08, k.random:NextNumber(-k.r * 0.7, k.r * 0.7))
		k:fire(drop, p + up * (k.h - 14))
		k:tween((k.h - 14) / 46, function() end, function()
			k:fire(ring, p)
		end)
	end)
	shrine(k, "A9FFD9", { sheet = "bubble", w = 1.5 })
end

-- ── 7. Conductor Terrace: current that never sits still ──────────────────────────────

function Floors.ConductorTerrace(k)
	motes(k, "FFE6A6", { rate = 4, w = 0.55, life = 4, drift = V(0.3, 1.8, 0.2), tint2 = "D9A6FF", glow = 1, blink = true })
	clouds(k, "EBD9FF", k.h * 0.8, { out = 24, alpha = 0.5 })
	shafts(k, "FFE9F6", { alpha = 0.12 })

	-- Discharge between the dynamos, chosen at random along the walls.
	local dynamos = k:models("Dynamo", true)
	for _, row in dynamos do
		local x, z = math.abs(row.at.X), math.abs(row.at.Z)
		local out = row.size.X / 2 + 9
		row.face = row.at - (if x > z then V(math.sign(row.at.X) * out, 0, 0) else V(0, 0, math.sign(row.at.Z) * out))
	end
	local arc = k:air("DynamoArc", "Arc", V(0, 20, 0), V(5, 5, 5), up * 0.2, {
		w = 27, life = 0.75, fps = 14, tint = "F3DCFF", glow = 1, bright = 1, manual = true, count = 2, layer = "wall", turn = true, flash = true, z = 6,
	})
	local spark = k:air("DynamoSpark", "Comet", V(0, 20, 0), V(3, 3, 3), V(0, 11, 0), {
		w = 1.8, life = 0.7, tint = "FFF1B0", tint2 = "D08BFF", glow = 1, streak = true, spread = 80, fall = V(0, -26, 0), manual = true, count = 9, layer = "wall",
	})
	for _, row in dynamos do
		k:air("CoilCharge", "glow", row.face + up * row.size.Y * 0.05, V(row.size.X * 0.7, row.size.Y * 0.5, row.size.Z * 0.7), V(0, 4, 0), {
			w = 1, life = 1.6, rate = 2.2, tint = "E3B0FF", tint2 = "FFE39C", glow = 1, spread = 25, layer = "wall", detail = true,
		})
	end
	if #dynamos > 0 then
		k:event(1, 0.3, 1, function()
			local row = pick(k, dynamos)
			local p = row.face + up * row.size.Y * k.random:NextNumber(-0.2, 0.22)
			if k.flashes then
				k:fire(arc, p)
			end
			k:fire(spark, p)
		end)
	end

	-- Neighbouring coils bridge the gap between them with a live, writhing strand.
	local links = {}
	table.sort(dynamos, function(a, b)
		return a.at.Z < b.at.Z
	end)
	for i, a in dynamos do
		for j = i + 1, #dynamos do
			local b = dynamos[j]
			if math.abs(a.at.X - b.at.X) < 6 and b.at.Z - a.at.Z < 75 and math.abs(a.face.X - a.at.X) > 1 then
				local y = a.at.Y + a.size.Y * 0.1
				for n = 1, 2 do
					local row = k:ray("CoilStrand", V(a.face.X, y, a.at.Z), V(b.face.X, y, b.at.Z), {
						w0 = 5.2 - n * 2.2, w1 = 5.2 - n * 2.2, tint = if n == 1 then "B45CFF" else "FFF3C8", alpha = if n == 1 then 0.3 else 0.75, solid = true,
						glow = 0.6, segments = 18, tail = 0.03, head = 0.03,
					})
					row.gain = 0
					links[#links + 1] = row
				end
				break
			end
		end
	end
	if #links > 0 then
		k:event(1.2, 0.35, 1.2, function()
			local first = k.random:NextInteger(1, #links / 2) * 2 - 1
			local jump = 0
			local a, b = links[first].beam.Attachment0, links[first].beam.Attachment1
			if k.flashes then
				k:fire(arc, (a.Position + b.Position) / 2, 3)
			end
			k:tween(0.95, function(u, dt)
				jump -= dt
				for n = first, first + 1 do
					local row = links[n]
					row.gain = if k.flashes and k.random:NextNumber() < 0.2 then 0.35 else 1 - u * u
					if jump <= 0 then
						row.beam.CurveSize0 = k.random:NextNumber(-24, 24)
						row.beam.CurveSize1 = k.random:NextNumber(-24, 24)
					end
				end
				jump = if jump <= 0 then 0.07 else jump
			end, function()
				links[first].gain, links[first + 1].gain = 0, 0
			end)
		end)
	end

	-- Charge runs the length of both festoon lines, over the hanging lamps.
	local x, span, count = if k.boss then 33 else 40, if k.boss then 80 else 84, if k.boss then 2 else 3
	for _, s in sides do
		local line = {}
		for i = 0, count * 8 do
			local u = i % 8 / 8
			local z = (i / 8 - count / 2) * span
			table.insert(line, V(s * x, 58.4 - 4.2 * math.sin(u * pi), z))
		end
		for i = 1, 2 do
			k:runner("LineCharge", line, {
				tint = if i == 1 then "FFE28A" else "D9A2FF", w = 1.7, speed = 78, tail = 0.55, gap = { 0.8, 2.6 }, first = i * 1.4 + s,
			})
		end
	end
	for i = 1, 5 do
		local board = k.room:FindFirstChild("Switchboard" .. i, true)
		if board then
			local bulbs = {}
			for _, part in board:GetChildren() do
				if part.Name == "Bulb" then
					table.insert(bulbs, part)
				end
			end
			k:lamps(bulbs, "B9803C", "FFF3C4", function(j, t)
				local head = (t * 2.6 + i) % (#bulbs + 2)
				return 1 - math.min(1, math.abs(head - j) * 0.8)
			end)
		end
	end
	for i, row in k:models("Diadem", true) do
		if row.size.X > 24 and math.abs(row.at.X) < 5 then
			local s = math.sign(row.at.Z)
			k:halo("CrownRays", C(row.at + V(0, row.size.Y * 0.1, -s * 3)) * A(0, if s == 1 then pi else 0, 0), 9, 27, 12, {
				w0 = 0.8, w1 = 5, tint = "FFE28A", tint2 = "C98BFF", alpha = 0.32, turn = 0.2 * s, breathe = 0.5, tail = 0.05, head = 0.6,
			})
			k:air("CrownCharge", "sparkle", row.at, V(row.size.X * 0.8, row.size.Y * 0.8, 5), up * 0.6, {
				w = 3.2, life = 0.8, rate = 3, tint = if i % 2 == 0 then "FFF0B8" else "EBC4FF", glow = 1, turn = true, layer = "wall",
			})
		end
	end

	-- A storm walks along the skyline.
	local stem = k:air("StormBolt", "bolt", V(0, 34, 0), V(1, 1, 1), Vector3.zero, {
		w = 40, life = 0.42, tint = "FFF6D6", glow = 1, bright = 2.5, manual = true, count = 1, layer = "sky", flash = true,
	})
	local sheet = k:air("StormSheet", "glow", V(0, 40, 0), V(1, 1, 1), Vector3.zero, {
		w = 90, life = 0.6, tint = "E6C6FF", alpha = 0.55, glow = 1, manual = true, count = 1, layer = "sky", flash = true,
	})
	for _, s in sides do
		k:air("StormBank", "smoke", V(s * (k.r + 31), k.h * 0.74, 0), V(5, 10, k.r * 1.8), V(0, 0, s * 2), {
			w = 40, life = 12, rate = 0.8, tint = "8D74B8", alpha = 0.4, layer = "sky",
		})
	end
	k:event(3, 4, 9, function()
		local s = pick(k, sides)
		local p = V(s * (k.r + 29), k.h * 0.52, k.random:NextNumber(-k.r * 0.8, k.r * 0.8))
		if k.flashes then
			k:fire(sheet, p + V(s * 3, 12, 0))
			k:fire(stem, p)
			k:tween(0.16, function() end, function()
				k:fire(stem, p + V(0, 0, k.random:NextNumber(-14, 14)))
			end)
		end
	end)
	shrine(k, "FFE28A", { breath = "EFD9FF" })
end

-- ── 8. Bulwark Span: fire overhead, wind on the walls, an airship on patrol ──────────

local function airship(k)
	local out, y = k.r + 30, k.h * 0.86
	local parts = {}
	local function add(name, size, tint, at, o)
		table.insert(parts, { k:solid(name, size, tint, o), at })
	end
	local hull = k:solid("AirshipHull", V(1, 1, 1), "2E5C95")
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = V(9, 8.4, 27)
	mesh.Parent = hull
	table.insert(parts, { hull, C() })
	for _, z in { -7, 0, 7 } do
		local w = 9.3 * math.sqrt(1 - (z / 13.5) ^ 2)
		add("AirshipBand", V(0.9, w * 0.96, w), "EBA83E", C(0, 0, z) * A(0, pi / 2, 0), { shape = Enum.PartType.Cylinder, metal = true })
	end
	add("AirshipKeel", V(1.4, 1, 15), "173A60", C(0, -4.5, 0))
	add("AirshipCabin", V(3.2, 2.6, 9), "8C5A35", C(0, -6.2, -0.5))
	add("AirshipGlow", V(3.5, 0.9, 7), "FFDA8E", C(0, -6, -0.5), { lit = true })
	add("AirshipDeck", V(4, 0.5, 10), "EBA83E", C(0, -7.6, -0.5), { metal = true })
	for i = 0, 3 do
		add("AirshipFin", V(0.5, 5.4, 5), "097E80", C(0, 0, 11.4) * A(0, 0, i * pi / 2 + pi / 4) * C(0, 3.6, 0), { wedge = true })
	end
	local fans = {}
	for i, s in sides do
		add("AirshipPod", V(1.2, 1.2, 3), "173A60", C(s * 3.4, -6, 3))
		fans[i] = { k:solid("AirshipFan", V(0.35, 5, 0.35), "FFE9C0"), C(s * 3.4, -6, 4.8) }
	end
	local wake = k:air("AirshipTrail", "smoke", V(0, y, 0), V(1, 1, 1), V(0, 0.4, 0), {
		w = 6, life = 5, rate = 2.4, tint = "FFFFFF", alpha = 0.4, grow = true, layer = "sky", spread = 30,
	})
	local side = 2 * out
	local function path(d)
		d %= 4 * side
		local leg, u = math.floor(d / side), d % side - out
		return if leg == 0 then V(out, y, u) elseif leg == 1 then V(-u, y, out) elseif leg == 2 then V(-out, y, -u) else V(u, y, -out)
	end
	k:move(function(t)
		local d = t * 11 + side * 0.6
		-- Average ahead and behind so the hull eases round each corner.
		local p = (path(d - 9) + path(d) + path(d + 9)) / 3
		local q = (path(d + 1) + path(d + 10) + path(d + 19)) / 3
		local f = CFrame.lookAt(p, q) * C(0, 1.3 * math.sin(t * 0.6), 0) * A(0.025 * math.sin(t * 0.47), 0, 0.03 * math.sin(t * 0.7))
		for _, row in parts do
			k:place(row[1], f * row[2])
		end
		for _, row in fans do
			k:place(row[1], f * row[2] * A(0, 0, t * 15))
		end
		k:place(wake.part, f * C(0, 0, 14))
	end)
end

function Floors.BulwarkSpan(k)
	motes(k, "FFE9BE", { rate = 4, w = 0.5, drift = V(1.6, 0.3, 0.5), spread = 25 })
	shafts(k, "E4F1FF", { alpha = 0.14 })
	clouds(k, "FFFFFF", k.h * 0.6, { out = 15, alpha = 0.5, tall = 26, w = 40 })
	airship(k)

	local function brazier(p, width, layer)
		k:air("BeaconFlame", "Flame", p, V(width, 0.5, width), V(0, 4, 0), {
			w = width * 2, life = 1, rate = 11, tint = "FFFFFF", tint2 = "FF9440", glow = 0.85, spread = 10, layer = layer,
		})
		k:air("BeaconLick", "FlameLick", p + up * width * 0.45, V(1, 0.4, 1), V(0, 1.6, 0), {
			w = width * 4.6, life = 0.9, rate = 3.4, tint = "FFA443", alpha = 0.85, glow = 0.6, layer = layer,
		})
		k:air("BeaconEmbers", "glow", p + up * 2, V(width, 0.5, width), V(0.8, 6, 0.5), {
			w = 1.1, life = 2.8, rate = 8, tint = "FFE2A0", tint2 = "FF6A2E", glow = 1, spread = 24, layer = layer,
		})
	end
	if k.boss then
		for _, s in sides do
			brazier(V(47 * s, 71.5, 80), 8, "wall")
			local coal = k:solid("BastionCoals", V(9, 1.6, 9), "FF9A45", { lit = true, at = C(47 * s, 66.4, 80) })
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = Color3.fromHex("FFAE5A"), 48, 1.5
			light.Parent = coal
		end
	else
		-- The hanging cressets burn right round their cages and shed sparks on the route.
		for i, part in k:named("Wick", true) do
			local at = k:at(part)
			k:air("CressetFire", "FlameLick", at + up * 4, V(3, 1, 3), V(0, 1.4, 0), {
				w = 25, life = 0.9, rate = 3.4, tint = "FF9E3D", alpha = 0.85, glow = 0.45, bright = 1.2, layer = "wall", z = 5,
			})
			k:air("CressetFlame", "Flame", at + up * 1, V(9, 1, 9), V(0, 6, 0), {
				w = 7, life = 0.9, rate = 8, tint = "FFFFFF", tint2 = "FF9440", glow = 0.9, spread = 12, layer = "wall", z = 4,
			})
			k:air("CressetFall", "glow", at - up * 3, V(6, 0.5, 6), V(0, -2.2, 0), {
				w = 0.8, life = 4, rate = 2, tint = "FFC872", tint2 = "FF6A2E", glow = 1, spread = 45, detail = i % 2 == 0,
			})
		end
	end
	for i, part in k:named("Standard_Lamp", true) do
		k:air("SconceFire", "FlameLick", k:at(part) + up * part.Size.Y * 0.35, V(0.6, 0.4, 0.6), V(0, 1, 0), {
			w = math.clamp(part.Size.X * 2.4, 6, 11), life = 0.8, rate = 2.2, tint = "FF9E3D", alpha = 0.85, glow = 0.45, bright = 1.2, layer = "wall", z = 2, detail = i % 2 == 0,
		})
	end
	for _, s in sides do
		k:air("WallWind", "Gust", V(s * (k.r + k.W) / 2, 15, 0), V(k.r - k.W - 24, 24, k.r * 1.4), V(0, 0.2, 15), {
			w = 16, life = 2.2, rate = 0.7, tint = "F4FAFF", alpha = 0.55, layer = "wall",
		})
		k:air("OuterWind", "Gust", V(s * (k.r + 12), k.h * 0.52, 0), V(6, 26, k.r * 1.5), V(0, 0, 24), {
			w = 26, life = 1.9, rate = 0.9, tint = "FFFFFF", alpha = 0.7, layer = "sky",
		})
		k:air("BannerDust", "glow", V(s * (k.r - 14), 26, 0), V(8, 40, k.r * 1.7), V(0, -0.8, 2), {
			w = 0.6, life = 8, rate = 2.5, tint = "FFF2D2", spread = 40, layer = "wall",
		})
	end

	-- The alarm drill: each far watchtower lights in turn, right around the wall.
	local towers = {}
	for _, part in k:named("Watch", false) do
		table.insert(towers, k:at(part))
	end
	table.sort(towers, function(a, b)
		return math.atan2(a.Z, a.X) < math.atan2(b.Z, b.X)
	end)
	local blaze = k:air("WatchBlaze", "Flame", V(0, 50, 0), V(3, 1, 3), V(0, 4, 0), {
		w = 13, life = 1.7, tint = "FFFFFF", tint2 = "FF9440", glow = 1, manual = true, count = 3, layer = "sky", spread = 10,
	})
	local halo = k:air("WatchGlow", "glow", V(0, 50, 0), V(0.5, 0.5, 0.5), Vector3.zero, {
		w = 34, life = 1.9, tint = "FFC46B", alpha = 0.6, glow = 1, manual = true, count = 1, layer = "sky",
	})
	if #towers > 2 then
		k:event(5, 9, 15, function()
			local start, lit = k.random:NextInteger(1, #towers), 0
			k:tween(#towers * 0.24, function(u)
				while lit < u * #towers do
					local p = towers[(start + lit) % #towers + 1] + up * 9
					k:fire(blaze, p)
					k:fire(halo, p)
					lit += 1
				end
			end)
		end)
	end
	shrine(k, "FFD98A")
end

-- ── 9. Meridian Reach: constellations that draw themselves ───────────────────────────

-- Points in a 2D plate, then the order the light joins them. Paw, crown, comet, lion.
local figures = {
	{ { -9, -4 }, { -4, 1 }, { 4, 1 }, { 9, -4 }, { 5, -11 }, { -5, -11 }, { -9, -4 }, { -11, 6 }, { -4, 11 }, { 4, 11 }, { 11, 6 }, { 9, -4 } },
	{ { -14, -8 }, { -16, 8 }, { -7, 0 }, { 0, 13 }, { 7, 0 }, { 16, 8 }, { 14, -8 }, { -14, -8 } },
	{ { -18, 9 }, { -8, 5 }, { 0, 0 }, { 9, -7 }, { 14, -4 }, { 15, -11 }, { 8, -13 }, { 9, -7 } },
	{ { 14, 9 }, { 8, 13 }, { 4, 8 }, { 7, 2 }, { -9, 1 }, { -16, -8 }, { -7, -5 }, { 9, -8 }, { 7, 2 } },
}

local function constellations(k)
	local plates = {}
	for i, at in if k.boss
		then { C(-46, 76, 30), C(46, 76, 30), C(0, 78, -44) }
		else { C(-58, 63, -62), C(58, 63, -20), C(-58, 63, 26), C(58, 63, 76) }
	do
		plates[i] = at * A(0, pi, 0) * A(-1.15, 0, 0) -- tipped flat enough to hang under the roof
	end
	local slots = {}
	local lights = k:air("StarSet", "sparkle", V(0, 60, 0), V(0.1, 0.1, 0.1), Vector3.zero, {
		w = 9, life = 1.6, tint = "FFF3C9", glow = 1, manual = true, count = 1, layer = "wall",
	})
	for i, plate in plates do
		local figure = figures[(i - 1) % #figures + 1]
		local points, links, stars, placed = {}, {}, {}, {}
		for j, p in figure do
			points[j] = (plate * C(p[1] * 1.6, p[2] * 1.45, 0)).Position
			-- A figure can close on an earlier point; both visits share its star.
			local spot = p[1] .. "," .. p[2]
			placed[spot] = placed[spot] or k:solid("FigureStar", V(2.1, 2.1, 2.1), "FFF6DA", {
				shape = Enum.PartType.Ball, lit = true, clear = 1, at = C(points[j]),
			})
			stars[j] = placed[spot]
		end
		for j = 2, #points do
			local row = k:ray("StarLine", points[j - 1], points[j], {
				w0 = 1, w1 = 1, tint = "FFE9A8", alpha = 0.9, solid = true, glow = 0.7, tail = 0.02, head = 0.02,
			})
			row.gain = 0
			links[j - 1] = row
		end
		slots[i] = { points = points, links = links, stars = stars }
	end
	local turn = 0
	local function draw()
		turn = turn % #slots + 1
		local slot, reached = slots[turn], 0
		local n = #slot.points
		k:tween(n * 0.34, function(u)
			local head = u * (n - 1) + 1
			while reached < head do
				reached += 1
				if slot.points[reached] then
					k:fire(lights, slot.points[reached])
					slot.stars[reached].Transparency = 0
				end
			end
			for j, row in slot.links do
				local v = math.clamp(head - j, 0, 1)
				row.gain = if v > 0 then 1 else 0
				row.beam.Attachment1.Position = slot.points[j]:Lerp(slot.points[j + 1], v)
			end
		end, function()
			k:tween(4.2, function(u)
				for _, row in slot.links do
					row.gain = 1 - math.clamp(u * 1.6 - 0.6, 0, 1)
				end
				for _, star in slot.stars do
					star.Transparency = math.clamp(u * 1.6 - 0.6, 0, 1)
				end
			end)
		end)
	end
	k:event(1.5, 5, 7.5, draw)
end

function Floors.MeridianReach(k)
	motes(k, "FFF0C4", { rate = 5, w = 0.6, life = 7, spread = 180, drift = V(0.2, 0.3, 0.1), blink = true, tint2 = "CDB8FF", glow = 1 })
	k:air("StarGlints", "sparkle", V(0, 20, 0), V(k.W * 2, 34, k.D * 2), up * 0.1, {
		w = 1.7, life = 1.6, rate = if k.boss then 2 else 3.4, tint = "FFFFFF", glow = 1, turn = true,
	})
	shafts(k, "DCCBFF", { alpha = 0.14 })
	constellations(k)

	-- Each orrery already turns. Give its planets trails and let star dust sift down.
	for i, row in k:models("Orrery", true) do
		local radius = math.max(row.size.X, row.size.Z) * 0.5 + 3
		for j, tint in { "FFE39A", "B9A2FF" } do
			local orbit = {}
			local tilt = A(0.32 * (j * 2 - 3), 0, 0.22 * (j * 2 - 3))
			for a = 0, 30 do
				local u = a / 30 * 2 * pi * (j * 2 - 3)
				table.insert(orbit, row.at + tilt * V(math.cos(u) * (radius + j * 2.5), 0, math.sin(u) * (radius + j * 2.5)))
			end
			k:runner("OrreryTrail", orbit, { tint = tint, w = 1.3, speed = 27 + 5 * j, tail = 1.3, gap = { 1, 1 }, loop = true, first = i * 0.4 + j })
		end
		k:air("OrreryDust", "sparkle", row.at - up * row.size.Y * 0.3, V(radius, 3, radius), V(0, -2.6, 0), {
			w = 1.3, life = 6, rate = 3, tint = "FFEFC2", tint2 = "C9B4FF", glow = 1, spread = 30, turn = true, layer = "wall",
		})
		k:air("OrreryHeart", "glow", row.at, V(1, 1, 1), Vector3.zero, {
			w = 24, life = 4, rate = 0.7, tint = "FFDF95", alpha = 0.24, glow = 1, layer = "wall",
		})
	end

	for _, s in sides do
		for i, tint in { "FF9FE0", "8F9BFF" } do
			k:air("Nebula", "Ribbon", V(s * (k.r + 36), k.h * 0.6 + i * 7, 0), V(3, 8, k.r * 1.5), V(0, 0, s * 1.8), {
				w = 70, life = 14, rate = 0.14, tint = tint, alpha = 0.55, glow = 1, layer = "sky",
			})
		end
	end
	for _, moon in k:named("Moon", false) do
		local p = k:at(moon)
		k:air("MoonHalo", "glow", p * V(0.985, 1, 0.985), V(0.5, 0.5, 0.5), Vector3.zero, {
			w = 46, life = 6, rate = 0.5, tint = "FFD9F6", alpha = 0.4, glow = 1, layer = "sky",
		})
	end
	local stars, clock = k:named("Star", false), 0
	k:move(function(_, dt)
		clock += dt
		if clock < 0.12 or #stars == 0 then
			return
		end
		clock = 0
		for _ = 1, 5 do
			local star = pick(k, stars)
			star.Transparency = if star.Transparency > 0 then 0 else 0.75
		end
	end)
	for i = 1, 2 do
		local points = { V(0, 0, 0), V(0, -1, 1) }
		-- The two ends move before each pass, so no two falls share a line.
		k:runner("ShootingStar", points, {
			tint = if i == 1 then "FFFFFF" else "FFDFA3", w = 1.8, speed = 95, tail = 0.5, gap = { 2.5, 6 }, layer = "sky", first = i * 2,
			ready = function()
				local s = pick(k, sides)
				local z = k.random:NextNumber(-k.r * 0.7, k.r * 0.7)
				local dir = pick(k, sides)
				points[1] = V(s * (k.r + 34), k.h * 0.82, z)
				points[2] = V(s * (k.r + 34), k.h * 0.45, z + dir * 74)
				return true
			end,
		})
	end
	shrine(k, "FFE9A8", { sheet = "sparkle", w = 1.9, breath = "E2D6FF" })
end

-- ── 10. Seal Spire: feathers, doves and a bell of light ──────────────────────────────

function Floors.SealSpire(k)
	motes(k, "FFE7AE", { rate = 6, w = 0.65, life = 8, drift = V(0.2, 0.6, 0.1), glow = 1 })
	k:air("FallingFeathers", "Feather", V(0, k.h * 0.6, 0), V(k.W * 1.8, 8, k.D * 1.8), V(0.5, -2.5, 0.3), {
		w = 2.4, life = k.h * 0.6 / 2.3, rate = if k.boss then 0.9 else 1.3, tint = "FFFDF2", spin = 45, spread = 22, glow = 0.15,
	})
	shafts(k, "FFEBC0", { alpha = 0.22 })
	clouds(k, "FFF3E2", k.h * 0.7, { out = 22, alpha = 0.55 })
	for _, s in sides do
		k:air("MarginFeathers", "Feather", V(s * (k.r + k.W) / 2, k.h * 0.64, 0), V(k.r - k.W - 14, 8, k.r * 1.7), V(-s * 0.6, -2.6, 0.4), {
			w = 2.5, life = k.h * 0.64 / 2.4, rate = 1, tint = "FFF8E6", spin = 50, spread = 22, glow = 0.15, layer = "wall",
		})
	end
	-- Doves circle high under the roof.
	k:flock("Dove", if k.mobile then 4 else 7, function(t, i)
		local a = t * 0.19 + i * 0.27 + (i % 3) * 0.5
		return V(math.cos(a) * (k.W + 16 + i % 3 * 5), k.h - 24 + 4 * math.sin(t * 0.4 + i * 1.3), math.sin(a) * (k.D + 6 + i % 2 * 9))
	end, { tint = "FFFFFF", wing = "F3EEE2", size = 1.15, flap = 8 })

	local lamps = k:models("Lamp", true)
	for i, row in lamps do
		k:air("LampIncense", "wisp", row.at + up * (row.size.Y * 0.5 + 0.6), V(1, 0.4, 1), V(0, 2.6, 0), {
			w = 5, life = 3.2, rate = 0.8, tint = "FFE9BC", alpha = 0.5, glow = 0.8, spread = 8, layer = "wall", detail = i % 2 == 0,
		})
	end

	-- The seal: a slow sun of rays in the court, the emerald keystone in the hall.
	local seat = if k.boss then C(0, 36, 74) * A(0, pi, 0) else nil
	local gem = k:models("EmeraldStone", true)[1]
	if seat then
		k:halo("SealRays", seat, 15, 46, 16, {
			w0 = 2, w1 = 9, tint = "FFE8A6", alpha = 0.26, turn = 0.06, breathe = 0.4, tail = 0.08, head = 0.6,
		})
	elseif gem then
		seat = C(gem.at - V(0, 0, 4)) * A(0, pi, 0)
		k:halo("EmeraldRays", seat, 6, 30, 12, {
			w0 = 1.2, w1 = 7, tint = "9CFFC6", tint2 = "FFE8A6", alpha = 0.3, turn = 0.1, breathe = 0.4, tail = 0.06, head = 0.6,
		})
		k:air("EmeraldGlint", "sparkle", gem.at - V(0, 0, 3), V(gem.size.X * 0.7, gem.size.Y * 0.7, 2), up * 0.2, {
			w = 5, life = 1.2, rate = 1.4, tint = "D2FFE4", glow = 1, turn = true, layer = "wall",
		})
	end

	-- The bell tolls without a sound: light rolls from the seal down every lamp.
	table.sort(lamps, function(a, b)
		return a.at.Z > b.at.Z
	end)
	local toll = k:air("BellLight", "glow", V(0, 14, 0), V(0.5, 0.5, 0.5), Vector3.zero, {
		w = 24, life = 1.5, tint = "FFE3A0", alpha = 0.7, glow = 1, manual = true, count = 1, layer = "wall",
	})
	local rise = k:air("BellSpark", "sparkle", V(0, 14, 0), V(3, 2, 3), V(0, 5, 0), {
		w = 2.4, life = 1.5, tint = "FFF6D8", glow = 1, manual = true, count = 5, layer = "wall", spread = 30, turn = true,
	})
	local wave = seat and k:air("BellWave", "Ripple", seat * C(0, 0, 3), V(0.2, 0.2, 0.2), Vector3.zero, {
		w = 110, life = 2.4, tint = if k.boss then "FFF0C0" else "C6FFDD", alpha = 0.8, glow = 1, flat = true, face = V(0, 0, 1),
		manual = true, count = 1, layer = "wall", grow = true,
	})
	k:event(4, 9, 14, function()
		if wave then
			k:fire(wave)
		end
		local rung = 0
		k:tween(2.6, function(u)
			while rung < #lamps * u do
				rung += 1
				local row = lamps[rung]
				k:fire(toll, row.at + up * row.size.Y * 0.36)
				k:fire(rise, row.at + up * row.size.Y * 0.45)
			end
		end)
	end)
	shrine(k, "FFE8A6", { breath = "FFF3DA" })
end

return Floors
