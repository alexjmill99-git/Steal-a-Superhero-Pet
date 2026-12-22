-- Stage existing Niagara takes and mesh-kit heads on the film clock.
local Shots = require(script.Parent.CinematicShots)
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local red, blue, violet, gold =
	Color3.fromHex("FF1844"), Color3.fromHex("189AFF"), Color3.fromHex("A447FF"), Color3.fromHex("FF9231")

local function unit(x)
	return math.clamp(x, 0, 1)
end

local function socket(actor, key)
	local joint = actor.Socket(key)
	return if joint then joint.Position else actor.Model.PrimaryPart.Position
end

local function draw(p, frame, size, alpha, color)
	if p then
		p.CFrame, p.Size, p.Transparency, p.Color = frame, size, unit(alpha), color
	end
end

local function begin(s, beat, mesh, sheet)
	local fin = beat.who == "Rapierfin"
	local wing = beat.who == "Stillwind"
	local captured = beat.move == "Captured"
	local plunge = beat.move == "Plunge"
	local ring = plunge or beat.move == "TidalRing"
	local vortex = beat.move == "L03DeadCalm"
	local lattice = beat.move == "L02BreakingReach"
	local feathers = beat.move == "L03QuietSquall"
	local ultimate = beat.move == "L03ThermalTheft" and beat.size >= 25
	local color = if fin then red elseif feathers or vortex then blue elseif wing then violet else gold
	local parts = {}
	local function shape(name)
		local p = mesh(name)
		if p then
			p.Transparency, p.Parent = 1, s.stage
			table.insert(parts, p)
		end
		return p
	end
	local debris, billows = {}, {}
	if ultimate then
		for i = 1, if s.reduced then 3 else 7 do
			billows[i] = shape("SphereShell")
		end
		for i = 1, if s.reduced then 6 else 18 do
			debris[i] = shape("Shard")
		end
	end
	local streak = shape("StreakSheaf")
	local burst = shape("StarBurst")
	local crosses = {}
	for i = 1, if s.reduced then 1 else 3 do
		crosses[i] = shape("CutLine")
	end
	local head = shape(
		if vortex then "SpiralDisc" elseif fin then "CrescentNested" elseif wing then "SphereShell" else "SigilRing"
	)
	local accents = {}
	if lattice or feathers or ultimate or ring or vortex then
		local kind = if feathers
			then "FeatherBlade"
			elseif lattice then "CutLine"
			elseif ultimate then "RingTorus"
			elseif ring then "WaveCurl"
			else "SpiralDisc"
		for i = 1, if ultimate then 2 elseif vortex then 4 elseif s.reduced then 5 else 9 do
			accents[i] = shape(kind)
		end
	end
	local core = shape(if fin then "CrescentThin" else "SphereShell")
	local wake, wave = shape("RingTorus"), shape("DiscRipple")
	local left, right
	if wing and not feathers and not vortex then
		left, right = shape("SphereShell"), shape("SphereShell")
	end
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Parent = color, 23, head
	local actor, target = s.cast[beat.who], s.cast[beat.target]
	local start, contact, launched, landed
	local size = beat.size
	local last = beat.windup
	local function source()
		local point = socket(actor, "CastOrigin")
		if wing then
			local blend = unit((last - beat.windup) / (beat.release - beat.windup))
			return point:Lerp(socket(actor, "BeakTip") + v(3.2, 0, 1.4), blend)
		end
		return if fin then point + actor.Model:GetPivot().LookVector * 1.55 + v(0, 1.05, 0) else point
	end
	local position = source()
	local function follow()
		return position
	end
	if beat.hit >= s.clockAt then
		sheet("Energy", "ChargeOrb", position, { color = color, size = size * 0.65, follow = follow })
	end
	return function(t)
		last = t
		local load = unit((t - beat.windup) / (beat.release - beat.windup))
		local travel = unit((t - beat.release) / (beat.hit - beat.release))
		local fade = unit((t - beat.hit) / 0.78)
		local aim = contact
			or (
				if plunge
					then s.origin + v(6, 1, 2)
					else socket(target, if beat.target == "Sealkeeper" then "Shield" else "Body")
			)
		start = start or (if t >= beat.release then source() else nil)
		local origin = start or source()
		local pull = unit((t - 10.27) / 0.65)
		if plunge then
			-- The shield travels with the arm until the slam. The wave stays on the water.
			origin = source()
			position = origin:Lerp(aim, travel ^ 4)
		elseif captured then
			-- Brake short of the harrier, then fold into its moving charge.
			local arrest = s.origin + v(-1, 12, -2)
			aim = arrest:Lerp(socket(target, "BeakTip") + v(3.2, 0, 1.4), pull * pull)
			position = origin:Lerp(aim, 1 - (1 - unit((t - beat.release) / 0.44)) ^ 3)
		else
			position = origin:Lerp(aim, travel * (0.55 + 0.45 * travel))
		end
		local direction = aim - origin
		local frame = cf(position)
			* (if direction.Magnitude > 0.01 then CFrame.lookAt(Vector3.zero, direction).Rotation else CFrame.identity)
		local width = math.max(0.1, size * (0.08 + 0.53 * load * load + 0.39 * travel))
		if captured then
			width = math.max(0.1, width * (1 - 0.99 * pull))
		end
		local roll = if beat.move == "L02ReefTack" then -1 else 1
		local slash = frame * rot(0, 0, roll * (0.2 + load * 0.8 + travel * 0.45))
		local disk = frame * rot(math.pi / 2, 0, t * 4)
		if left or right then
			local merge = unit((load - 0.45) / 0.55)
			local r = math.max(0.1, size * (if ultimate then 0.17 else 0.25) * load)
			for i, p in { left, right } do
				local side = if i == 1 then -1 else 1
				local at = socket(actor, if i == 1 then "WristL" else "WristR") + v(1.6, 0.3, side * 1.6)
				draw(
					p,
					cf(at:Lerp(origin, merge) + v(0, side * math.sin(merge * math.pi) * 2.6, 0)),
					v(r, r, r),
					merge ^ 5,
					if i == 1 then blue else red
				)
			end
		end
		local alpha = math.max(
			fade * 3,
			if wing and not vortex and not feathers then unit((0.96 - load) * 4) elseif captured then pull else 0
		)
		-- Different silhouettes and trajectories for the mid-fight attacks.
		for i, p in accents do
			local u = (i - 1) / math.max(1, #accents - 1)
			local side = 2 * u - 1
			if feathers then
				local fan = math.sin(math.pi * travel) * 5 + 3 * load * (1 - travel)
				local blade = frame
					* cf(side * fan * 1.65, (1 - side * side) * fan, 0)
					* rot(0, side * (0.5 - travel), 0)
					* rot(-math.pi / 2, 0, 0)
				draw(
					p,
					blade,
					v(1.4, 6, 0.43) * (0.1 + load),
					1 - load + fade * 5,
					if i % 2 == 0 then blue else Color3.fromHex("AAFCFF")
				)
			elseif lattice then
				local snap = unit((t - beat.hit + 0.09 - u * 0.11) / 0.09)
				local slit = cf(aim) * rot(0, 0, if i % 2 == 0 then 0.78 else -0.78) * cf(0, side * 10, 2 + u)
				draw(
					p,
					slit,
					v(0.2 + snap * size * 2.3, 0.34, 0.26),
					1 - snap + fade * (if beat.size >= 22 then 13 else 1.75),
					if i % 3 == 0 then Color3.fromHex("FFF3EE") else red
				)
			elseif ring then
				local a = math.pi * 2 * i / #accents
				local radius = if plunge then 4 + 42 * (1 - (1 - fade) ^ 2) else 3 + 27 * travel + 16 * fade
				local centre = if plunge then aim else origin
				local surge = cf(centre.X, s.origin.Y + 1.4, centre.Z) * rot(0, a, 0) * cf(0, 0, -radius)
				draw(
					p,
					surge,
					v(radius * 0.75, if plunge then 3.4 else 5, 3),
					if plunge then (if t < beat.hit then 1 else 0.31 + fade * 0.88) else 0.22 + fade * 1.7 + 1 - load,
					if i % 2 == 0 then gold else Color3.fromHex("65DCFF")
				)
			elseif vortex then
				local radius = math.max(0.1, (28 - i * 4) * load * (1 - 0.6 * travel) + fade * 40)
				local whirl = cf(aim.X, s.origin.Y + i * (0.8 + travel * 2), aim.Z) * rot(0, t * 7 + i, 0)
				draw(
					p,
					whirl,
					v(radius, 0.44, radius),
					0.18 + fade + 1 - load,
					if i % 2 == 0 then blue else Color3.fromHex("74F8F8")
				)
			elseif ultimate then
				local r = math.max(0.1, load * (8 + i * 3) * (1 - 0.48 * travel) + fade * 25)
				local orbit = cf(position) * rot(i * 0.74, t * (1 + i * 0.65), i + t)
				draw(
					p,
					orbit,
					v(r, 0.18, r),
					0.55 + fade * 1.3 + 1 - load,
					if i % 2 == 0 then blue:Lerp(violet, load) else red:Lerp(violet, load)
				)
			end
		end
		if feathers or ring then
			draw(core, frame, v(1, 1, 1) * width * 0.12, alpha, color)
		elseif vortex then
			draw(head, disk, v(width, 0.4, width), alpha, color)
		elseif fin then
			draw(head, slash, v(width, 0.65, width * 0.48), alpha, red)
			draw(core, slash * cf(0, 0, -0.26), v(width * 0.94, 0.32, width * 0.44), alpha, Color3.new(1, 0.86, 0.72))
		else
			draw(head, disk, if wing then v(1, 1, 1) * width * 0.55 else v(width, 1, width), alpha + 0.21, color)
			draw(core, frame, v(1, 1, 1) * width * 0.29, alpha, Color3.new(1, 0.94, 1))
		end
		-- The wake stretches back along the actual flight vector. Cut planes
		-- open across the hit instead of lingering as a second projectile.
		local length = math.max(0.1, (position - origin).Magnitude)
		draw(
			streak,
			frame * cf(0, 0, length * 0.46),
			v(width * 0.75, width * 0.37, length),
			if captured then 1 else 1 - travel * 0.85 + fade * 3,
			color
		)
		local elapsed = t - beat.hit
		local spread = unit(elapsed / 0.22)
		local pop = if elapsed < 0
				or captured
				or plunge
				or ultimate
				or (lattice and beat.size >= 22)
			then 1
			else unit(elapsed / 0.32)
		local across = CFrame.lookAt(aim, workspace.CurrentCamera.CFrame.Position)
		draw(
			burst,
			across * rot(0, 0, spread * 0.45),
			v(size * 1.5, size * 1.3, 2) * (0.35 + spread),
			pop + 0.12,
			color
		)
		for i, line in crosses do
			local angle = (if fin then -0.85 else 0.65) + i * 1.16
			draw(
				line,
				across * rot(0, 0, angle) * cf(0, (i - 2) * 1.2, -1),
				v(size * (0.6 + spread * 2), 0.23, 0.19),
				pop,
				if i == 1 then Color3.new(1, 1, 1) else color
			)
		end
		local radius = width * (0.83 + fade)
		if feathers or vortex or ring or lattice or ultimate then
			radius = 0.05
		end
		draw(wake, disk * cf(0, -width * 0.19, 0), v(radius, 0.18, radius), (if fin then 0.78 else 0.43) + fade, color)
		draw(wave, cf(position.X, s.origin.Y + 0.08, position.Z), v(radius, 0.12, radius), 0.48 + fade * 0.55, color)
		light.Brightness = (if s.softLight then 0.75 elseif beat.move == "ClosingSeal" then 1.15 else 1.78)
			* load
			* (1 - fade)
		if plunge then
			if streak then
				streak.Transparency = 1
			end
			if t < beat.hit then
				draw(core, cf(position), v(1, 1, 1) * (0.3 + load * 4), 0.18, gold)
				draw(wake, cf(position) * rot(0, t * 6, 0), v(11, 0.35, 11) * load, 1 - load * 0.76, gold)
			else
				local diameter = 8 + 84 * (1 - (1 - fade) ^ 2)
				draw(wave, cf(aim), v(diameter, 0.25, diameter), 0.43 + fade, Color3.fromHex("A0FFFF"))
			end
		elseif ultimate and elapsed >= 0 then
			-- Plant the expanding shell at contact, independent of the recoiling shield.
			local u = unit((elapsed + 0.014) / 0.34)
			local front = 1 - (1 - u) ^ 3
			local purple = Color3.fromHex("5911EB")
			local diameter = 5 + front * 33
			draw(head, cf(aim), v(diameter, diameter * 0.91, diameter), 0.17 + u * 0.83, purple)
			draw(core, cf(aim), v(1, 1, 1) * (4 + front * 15), 0.08 + u * 1.48, Color3.fromHex("DAADFF"))
			draw(
				wake,
				cf(aim) * rot(0.13, t * 3, 0.14),
				v(10 + front * 65, 0.68, 10 + front * 65),
				0.31 + u ^ 2,
				Color3.fromHex("8B54FF")
			)
			light.Color = purple
			light.Range = 46
			light.Brightness = (if s.softLight then 1 else 4.8) * (1 - u)
			-- Offset the luminous lobes in depth so the fireball breaks up as it expands.
			for i, p in billows do
				local a = i * 2.4
				local lift = math.sin(a) * 0.72 + 0.36
				local offset = v(math.cos(a) * 14, lift * 15, math.sin(a * 2) * 7)
				local w = front * (8 + i % 4 * 3)
				draw(
					p,
					cf(aim + offset * front + v(0, u * u * 5, 0)),
					v(w, w * 1.15, w),
					0.52 + 0.46 * u ^ 2 + fade,
					if i % 2 == 0 then Color3.fromHex("4D09C1") else Color3.fromHex("7322E8")
				)
			end
			for i, p in debris do
				local angle = i * 2.39996
				local dir = v(math.cos(angle), 0.23 + math.sin(angle) * 0.87, math.sin(i * 4.6) * 0.61)
				local speed = 38 + (i * 17) % 55
				local at = aim + dir * (2 + front * 14 + speed * elapsed) - v(0, 56 * elapsed ^ 2, 0)
				draw(
					p,
					CFrame.lookAt(at, at + dir) * rot(-1.57, 0, elapsed * 4),
					v(1.22, (11 + i % 9) * (1 - u) + 4, 1.1) * (1 - fade),
					fade ^ 2,
					if i % 3 == 0 then Color3.fromHex("F1CDFF") else Color3.fromHex("943AFF")
				)
			end
		end
		if start and not launched then
			launched = true
			if beat.release >= s.clockAt then
				sheet(
					if fin then "Rapierfin" elseif wing then "Stillwind" else "Energy",
					if fin then "ShearWake" elseif wing then "CyanTrace" else "RingPulse",
					position,
					{ size = size, color = color, follow = follow }
				)
			end
		end
		if travel >= 1 and not landed then
			landed, contact = true, aim
			if not captured and beat.hit >= s.clockAt and not (lattice and beat.size >= 22) then
				if ultimate then
					sheet("Quasar", "NovaBurst", aim, {
						size = if s.reduced then 61 else 84,
						color = Color3.fromHex("951AFF"),
						coreTint = Color3.fromHex("D484FF"),
						brightness = 2.45,
					})
				end
				if ultimate and not s.reduced then
					sheet(
						"Sea",
						"EyewallCloud",
						aim + v(0, 6, -6),
						{ size = 51, loop = 0.58, color = Color3.fromHex("7830FF"), brightness = 2.25 }
					)
				end
				if ultimate or vortex or ring then
					for i = 1, 8, if s.reduced then 2 else 1 do
						local a = i * math.pi / 4
						sheet(
							"Sea",
							"WakeSpray",
							v(aim.X + 12 * math.sin(a), s.origin.Y + 2, aim.Z + 12 * math.cos(a)),
							{ size = 23, color = Color3.fromHex("A6EBFF") }
						)
					end
				end
				sheet(
					if fin then "Rapierfin" elseif wing then "Stillwind" else "Impact",
					if fin then "LatticeFlash" elseif wing then "StillFrost" else "ImpactFlash",
					aim,
					{ size = size * (if ultimate then 0.9 else 1.45), color = color }
				)
				sheet("Energy", "Starburst", aim, { size = size * 0.88, color = color })
			end
		end
		if fade >= 1 then
			for _, part in parts do
				part:Destroy()
			end
			light:Destroy()
			return true
		end
		return false
	end
end

return function(s, mesh, sheet)
	local active, index = {}, 1
	return function(t)
		while Shots.openingStrikes[index] and Shots.openingStrikes[index].windup <= t do
			local beat = Shots.openingStrikes[index]
			if beat.hit + 0.78 >= s.clockAt then
				table.insert(active, begin(s, beat, mesh, sheet))
			end
			index += 1
		end
		for i = #active, 1, -1 do
			if active[i](t) then
				table.remove(active, i)
			end
		end
	end
end
