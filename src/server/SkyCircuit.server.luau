local hub = workspace:WaitForChild("WorldReview"):WaitForChild("Hub")
if hub:FindFirstChild("SkyCircuit") then
	return
end
local model = Instance.new("Model")
model.Name = "SkyCircuit"
-- Place all gameplay models before the managers read their anchors.
local function buildCourt(campus, circuit)
	local o, shops = campus.SpawnOffers, campus.VendorCourt
	local ground = Instance.new("Model")
	ground.Name = "RadialCourt"
	local seasonal = {}
	local winterOnly = {}
	-- Hub palette. One color stays all year. A second one replaces it during Christmas, where
	-- white is snow resting on an edge. The lawn stays green and the paving stays warm.
	local SNOW = "F4FAFF"
	local roles = {
		Lawn = { "55C53A" },
		LawnDark = { "46B02F" },
		Grout = { "AE563C" },
		PaveA = { "EE9068" },
		PaveB = { "E27A5A" },
		PaveC = { "D4694F" },
		PaveD = { "F4A67A" },
		Curb = { "1B3FD0", "F7F9FF" },
		CurbRing = { "1B3FD0", "E3203F" },
		Inlay = { "22C4FF" },
		RockA = { "B9683A" },
		RockB = { "C97A45" },
		RockC = { "D98A4E" },
		RockD = { "A9592F" },
		RockViolet = { "8A5CC0" },
		CliffLip = { "2FA83A" },
		CliffCapA = { "4FD63C", SNOW },
		CliffCapB = { "62DF45", SNOW },
		CliffCapC = { "7BF04C", SNOW },
		LeafCap = { "9CF25A", SNOW },
		LeafSide = { "1F9A44" },
		Stone = { "FFCB94" },
		Kerbstone = { "FFE3B8" },
		Lamp = { "FFD25A" },
	}
	-- Tone and accent choices draw from their own stream, so the layout stream below is unchanged.
	local T = Random.new(2212)
	local function tone(list)
		return list[T:NextInteger(1, #list)]
	end
	local function tint(p, normal, winter)
		table.insert(seasonal, { p, normal, Color3.fromHex(winter) })
	end
	local C, V, A = CFrame.new, Vector3.new, CFrame.Angles
	local rad = math.rad
	local function move(m, x, z, X, Z, turn)
		m:PivotTo(C(X, 0, Z) * A(0, rad(turn or 0), 0) * C(-x, 0, -z) * m:GetPivot())
	end
	local mode = "Trim"
	local SIDES = { "FrontSurface", "BackSurface", "LeftSurface", "RightSurface" }
	local studs = Enum.SurfaceType.Studs
	local function box(cf, x, y, z, col, stud)
		local p = Instance.new("Part")
		p.Anchored = true
		p.Name = mode
		p.CanCollide = (mode == "Ground" or mode == "Cliff" or mode == "Structure" or mode == "Bench")
		p.CanTouch = false
		p.Size = V(x, y, z)
		p.CFrame = cf
		local role = roles[col]
		p.Color = Color3.fromHex(if role then role[1] else col)
		if role and role[2] then
			tint(p, p.Color, role[2])
		end
		-- SmoothPlastic never draws studs. Ground, rock and foliage are studded; metal, signs and
		-- the pavilion keep a smooth finish.
		local studded = stud and mode ~= "Structure"
		p.Material = if studded then Enum.Material.Plastic else Enum.Material.SmoothPlastic
		p.TopSurface = if studded then studs else Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if studded and y >= 1 then
			for _, side in SIDES do
				p[side] = studs
			end
		end
		-- Paving, inlays and other thin trim lie flush. Their shadows cost a pass and never show.
		p.CastShadow = math.min(x, y, z) > 0.45
		p.Parent = ground
		return p
	end
	local function bar(a, b, width, y, col, over)
		box(
			CFrame.lookAt((a + b) / 2 + V(0, y - 0.1, 0), b + V(0, y - 0.1, 0)),
			width,
			0.2,
			(b - a).Magnitude + over,
			col,
			false
		)
	end
	local navy, blue, white, gold = "153483", "Inlay", "F5F8FF", "FFD021"
	local groundTop, pathTop = -0.012, 0.102
	-- The curb, inlay and grout of every path lie on shared levels. Each path's pavers get a level of
	-- their own, so one path always covers another cleanly where they cross.
	local rounds = { { 0, -5, 11.5 } }
	local paved = {}
	local PAVE = { "PaveA", "PaveA", "PaveB", "PaveB", "PaveC", "PaveD" }
	local function covered(x, z, level)
		for _, q in rounds do
			if (x - q[1]) ^ 2 + (z - q[2]) ^ 2 < q[3] ^ 2 then
				return true
			end
		end
		for _, q in paved do
			if q.level > level then
				local d = V(x - q.a.X, 0, z - q.a.Z)
				local along = d:Dot(q.dir)
				if along > 0 and along < q.length and math.abs(d:Dot(q.side)) < q.half then
					return true
				end
			end
		end
		return false
	end
	local homes = {}
	local function path(a, b, width, level, from, to)
		local dir = (b - a).Unit
		local side = dir:Cross(V(0, 1, 0))
		bar(a, b, width + 2.2, 0.045, "Curb", 0.45)
		bar(a, b, width + 0.8, 0.056, blue, 0.35)
		bar(a, b, width, 0.066, "Grout", 0.25)
		table.insert(paved, {
			a = a,
			dir = dir,
			side = side,
			length = (b - a).Magnitude,
			half = width / 2,
			level = level,
			from = from or 0,
			to = to or (b - a).Magnitude,
			width = width,
		})
	end
	-- Darker squares turn the lawn into a soft checker. They follow the stud grid of the strips below.
	-- Skip any square that a pen or the paving hides, or that lies behind the rock wall.
	local function mow()
		mode = "Trim"
		for row = 0, 24 do
			for col = -13, 12 do
				local x, z = col * 12 + 6, -31.5 + row * 12
				local seen = (row + col) % 2 == 0 and x ^ 2 + (z - 123) ^ 2 < 156 ^ 2
				if seen then
					local open = false
					for _, u in { -5.9, 0, 5.9 } do
						for _, v in { -5.9, 0, 5.9 } do
							local spot = V(x + u, 0, z + v)
							local penned = covered(spot.X, spot.Z, 0) or math.abs((spot - V(0, 0, 123)).Magnitude - 46) < 9
							for _, h in homes do
								local d = C(h[1], 0, h[2]) * A(0, rad(h[3]), 0)
								local q = d:PointToObjectSpace(spot)
								penned = penned or (math.abs(q.X) < 21 and q.Z > -1 and q.Z < 61)
							end
							open = open or not penned
						end
					end
					if open then
						local trim = if row == 0 then 0.1 else 0
						box(C(x, groundTop + 0.014 - 0.05, z + trim / 2), 12, 0.1, 12 - trim, "LawnDark", true)
					end
				end
			end
		end
	end
	-- Lay pavers last, when every path and round pad is known. Skip a stone that another surface hides.
	local function pave()
		mode = "Trim"
		for _, q in paved do
			local rows = math.max(1, math.round((q.to - q.from) / 5.4))
			local deep = (q.to - q.from) / rows
			local n = math.max(2, math.round(q.width / 5.4))
			local wide = q.width / n
			for i = 1, rows do
				local z = q.from + (i - 0.5) * deep
				local x = -q.width / 2
				while x < q.width / 2 - 0.01 do
					local w = if i % 2 == 0 and (x < -q.width / 2 + 0.01 or x > q.width / 2 - wide * 0.75)
						then wide / 2
						else wide
					local mid = q.a + q.dir * z + q.side * (x + w / 2)
					local hidden = 0
					for _, u in { -1, 1 } do
						for _, v in { -1, 1 } do
							local p = mid + q.dir * (u * deep / 2) + q.side * (v * w / 2)
							hidden += if covered(p.X, p.Z, q.level) then 1 else 0
						end
					end
					if hidden < 4 then
						local top = V(0, q.level - 0.05, 0)
						box(CFrame.lookAt(mid + top, mid + top + q.dir), w - 0.16, 0.1, deep - 0.16, tone(PAVE), true)
					end
					x += w
				end
			end
			-- Candy stripes for the curb, stored away outside Christmas.
			local count = math.floor((q.to - q.from) / 6)
			for _, k in { -1, 1 } do
				for i = 1, count do
					local mid = q.a + q.dir * (q.from + (i - 0.5) * (q.to - q.from) / count) + q.side * (k * (q.width / 2 + 0.75))
					-- Stop short of the ring and of any crossing path, so no stripe shares another curb.
					local clear = (mid - V(0, 0, 123)).Magnitude > 57
					for _, u in { -1.5, 1.5 } do
						local tip = mid + q.dir * u
						for _, other in paved do
							local d = tip - other.a
							local along = d:Dot(other.dir)
							clear = clear
								and (other == q
									or along < -0.3
									or along > other.length + 0.3
									or math.abs(d:Dot(other.side)) > other.half + 1.45)
						end
						clear = clear and not covered(tip.X, tip.Z, 0)
					end
					if clear then
						local stripe = box(CFrame.lookAt(mid, mid + q.dir), 0.68, 0.104, 3, "E3203F", false)
						table.insert(winterOnly, stripe)
					end
				end
			end
		end
	end
	-- Low snow drifts on the lawn corners, stored away with the stripes outside Christmas.
	local function drifts()
		mode = "Trim"
		local function pile(x, z, s)
			if covered(x, z, 0) then
				return
			end
			local turn = T:NextNumber(0, 6.28)
			for _, v in {
				{ 0, 0, 3.1, 0.34, "D3E6F8" }, { 2.2, 0.7, 2.2, 0.62, "E4F1FC" }, { -1.4, 1.1, 2.1, 0.9, "E9F4FD" },
				{ 0.5, 0.3, 1.7, 1.25, SNOW }, { -1.6, 1, 1.1, 1.45, SNOW },
			} do
				local f = C(x, 0, z) * A(0, turn, 0) * C(v[1] * s, v[4] * s / 2 - 0.05, v[2] * s)
				local p = box(f * A(0, 0, math.pi / 2), v[4] * s, v[3] * 2 * s, v[3] * 2 * s, v[5], false)
				p.Shape = Enum.PartType.Cylinder
				p.CastShadow = false
				table.insert(winterOnly, p)
			end
		end
		for _, k in { -1, 1 } do
			for _, v in {
				{ 16.4, -6, 1 }, { 16.2, 54.3, 0.75 }, { 16.8, 66, 1.05 }, { 19, 176.5, 0.95 }, { 16.9, 200.5, 0.8 },
				{ 41, 62, 0.95 }, { 63, 106, 0.9 }, { 36, 177, 0.85 }, { 42, 231, 0.9 },
				{ 27, 60, 0.7 }, { 74, 146.5, 0.8 }, { 99.5, 232.5, 0.85 },
			} do
				pile(k * (v[1] + T:NextNumber(-0.6, 0.6)), v[2] + T:NextNumber(-0.8, 0.8), v[3])
			end
		end
	end
	local function disc(x, z, r, y, color)
		local p = box(C(x, y - 0.11, z) * A(0, 0, math.pi / 2), 0.22, r * 2, r * 2, color, false)
		p.Shape = Enum.PartType.Cylinder
	end
	local function circle(x, z, r)
		disc(x, z, r + 1, 0.104, "CurbRing")
		disc(x, z, r + 0.4, 0.112, blue)
		disc(x, z, r, 0.12, "PaveB")
		table.insert(rounds, { x, z, r + 1 })
	end
	-- Keep the rectangular bounds for music and reward checks. The strips own collision.
	local floor = campus.CampusFloor
	floor.Size = V(332, floor.Size.Y, 297)
	floor.Position = V(0, floor.Position.Y, 111)
	floor.Transparency = 1
	floor.CanCollide = false
	floor.CanTouch = false
	floor.CanQuery = false
	if campus:FindFirstChild("MeadowBluffs") then
		campus.MeadowBluffs:Destroy()
	end
	for _, gui in o:GetDescendants() do
		if gui:IsA("SurfaceGui") and not gui.Name:find("Rays") then
			gui.MaxDistance = 315
		end
	end
	-- Keep the grounds studded while stepping around the circular perimeter.
	mode = "Ground"
	for z = -36, 258, 3 do
		local r = math.max(0, math.sqrt(166 ^ 2 - (z - 123) ^ 2))
		if z >= 198 then
			r = math.max(116, r)
		end
		if z < -21 then
			r = math.max(r, 42)
		end
		box(C(0, groundTop - 3, z), 2 * math.ceil(r), 6, 3, "Lawn", true)
	end
	mode = "Trim"
	local function point(x, z)
		return V(x, 0, z)
	end
	local packs = {}
	local rx, rz
	local function polar(angle, r)
		return point(r * math.sin(rad(angle)), 123 + r * math.cos(rad(angle)))
	end
	for _, d in { 145, 105, 55 } do
		for _, s in { -1, 1 } do
			local v = polar(d * s, 83)
			table.insert(homes, { v.X, v.Z, s * d })
			-- The pen gate stands at the outer end and the ring covers the inner one.
			path(polar(s * d, 83), polar(s * d, 40), 14, 0.074, 0, 29)
		end
	end
	-- The ring is one band of 64 slabs. Each slab spans its outer edge, so no gap opens between them.
	for j = 1, 64 do
		local f = C(polar(j * 360 / 64, 46)) * A(0, rad(j * 360 / 64), 0)
		local outer = 2 * math.tan(math.pi / 64)
		-- Neighbours overlap at the inner edge, so the two colors sit on separate levels.
		box(f * C(0, if j % 2 == 0 then -0.07 else -0.06, 0), 55.1 * outer, 0.2, 18.2, if j % 2 == 0 then "CurbRing" else "Curb", false)
		box(f * C(0, -0.044, 0), 54.4 * outer, 0.2, 16.8, blue, false)
		box(f * C(0, -0.034, 0), 54 * outer, 0.2, 16, "Grout", false)
		for k = 0, 2 do
			local inner = 38 + k * 16 / 3
			local g = C(polar((j + (k % 2) / 2) * 360 / 64, inner + 8 / 3)) * A(0, rad((j + (k % 2) / 2) * 360 / 64), 0)
			-- Run under the edge of the main path, so no bare wedge shows beside it.
			if math.abs(g.X) > 7.3 then
				box(g * C(0, 0.031, 0), inner * outer - 0.1, 0.1, 16 / 3 - 0.16, tone(PAVE), true)
			end
		end
	end
	for _, d in { 126, 80 } do
		for _, s in { -1, 1 } do
			local p = polar(s * d, 63)
			table.insert(packs, { p.X, p.Z, s * (if d == 80 then 34 else 52) })
		end
	end
	-- Keep both tall pack displays outside the plots' sightlines to the
	-- portal. Move their pads and prompts together, clear of the crossing.
	packs[3] = { -56, 199, -30 }
	packs[4] = { 56, 199, 30 }
	rx, rz = -17.5, 195
	path(point(0, -10), point(0, 259), 22, 0.096)
	circle(0, 123, 31)
	-- Close the wedges between the glass panels, where the lawn used to show through.
	disc(0, 123, 38, 0.018, navy)
	disc(0, 123, 23, 0.13, blue)
	-- Each palette straddles a path edge. Keep the face above the paving
	-- and extend the underside of the mat down to the lower ground.
	local function seatPalette(plot)
		local palette = plot:FindFirstChild("BasePalette")
		local mat = palette and palette:FindFirstChild("PaletteMat")
		if not mat then
			return
		end
		local lift = V(0, pathTop, 0)
		for _, piece in palette:GetChildren() do
			if piece:IsA("BasePart") then
				piece.Position += lift
			end
		end
		local extension = V(0, pathTop - groundTop, 0)
		mat.Size += extension
		mat.Position -= extension / 2
	end
	for i, v in homes do
		local side = if i % 2 == 1 then -1 else 1
		local plot = campus.Plots["Plot0" .. i]
		move(plot, side * 39, 89 + 56 * math.floor((i - 1) / 2), v[1], v[2], v[3] - side * 90)
		seatPalette(plot)
		local arrival = plot.PlayerArrival
		local pos = arrival.Position
		arrival.CFrame = CFrame.lookAt(pos, V(0, pos.Y, 252))
	end
	local function place(m, x, z, angle)
		local base = m.Plinth
		m:PivotTo(C(x, base.Position.Y, z) * A(0, rad(angle), 0) * base.CFrame:ToObjectSpace(m:GetPivot()))
	end
	for i, m in { o.BellTowerShowcase, o.SunfoilShowcase, o.PolarShowcase, o.TempestShowcase } do
		local v = packs[i]
		place(m, v[1], v[2], v[3])
		circle(v[1], v[2], 10)
	end
	place(o.FeaturedStand, rx, rz, -15)
	circle(rx, rz, 8)
	path(point(-94, 220), point(92, 220), 14, 0.088)
	circle(-94, 220, 7)
	circle(92, 220, 7)
	for _, stall in { shops.SupplyCounter, shops.AuraCounter, shops.TrailCounter } do
		local base = stall.Foundation
		stall:PivotTo(C(base.Position.X, base.Position.Y, 243.14) * base.CFrame:ToObjectSpace(stall:GetPivot()))
	end
	move(shops.SupplyCounter, -68, 237, -84, 240, -9)
	move(shops.AuraCounter, -38, 237, -49, 240, -5)
	move(shops.TrailCounter, 37, 237, 65, 240, 8)
	for _, x in { -84, -49, 65 } do
		path(point(x, 220), point(x, 239), 17, 0.096)
	end
	mow()
	pave()
	drifts()
	-- Start past the plaza curb, so no chevron straddles it.
	for z = 160, 235, 25 do
		for _, s in { -1, 1 } do
			local f = C(2.1 * s, 0.18, z) * A(0, -s * 0.5, 0)
			box(f, 5.3, 0.09, 1.9, navy)
			box(f * C(0, 0.05, 0), 5, 0.1, 1.5, gold)
		end
	end

	local R = Random.new(14682)
	local function rn(a, b)
		return R:NextNumber(a, b)
	end
	local function pick(t)
		return t[R:NextInteger(1, #t)]
	end
	local function frame(d, r)
		return C(polar(d, r)) * A(0, rad(d), 0)
	end
	local moss = { "CliffCapA", "CliffCapB", "CliffCapB", "CliffCapC" }
	local rock = { "RockA", "RockB", "RockC", "RockD" }
	local bloom = { "FF5FAE", "FF3D6E", "A65BFF", "FFFFFF", "FF8A1F", "FFD021" }
	local dark = "0B2D5D"
	local function block(f, x, y, z, w, h, d, c, stud)
		return box(f * C(x, y, z), w, h, d, c, stud)
	end
	local function plate(f, r, h, c)
		local p = box(f * A(0, 0, math.pi / 2), h, r * 2, r * 2, c, false)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local function sprig(f, s, color)
		local last = mode
		mode = "Holly"
		local top = pick({ "35BF4A", "27A644", "4CD455" })
		local petal = color and tone(bloom)
		for j = -1, 1 do
			local a = f * C(j * 1.5 * s, 0, 0) * A(0, rn(-0.45, 0.45), 0)
			local ht = (j == 0 and 2.45 or rn(1.3, 2.3)) * s
			block(a, 0, ht / 2, 0, 2 * s, ht, 2 * s, j == 0 and top or "LeafSide", true)
			if color and j ~= 1 then
				local head = block(a, 0, ht + 0.35 * s, 0, 0.98 * s, 0.76 * s, 0.98 * s, petal, false)
				tint(head, head.Color, color)
				block(a, 0, ht + 0.78 * s, 0, 0.44 * s, 0.2 * s, 0.44 * s, "FFE485", false)
			end
		end
		mode = last
	end
	local function conifer(f, s)
		local greens = pick({
			{ "1C9A47", "27B04C", "3CC650", "66DC4E" },
			{ "148F55", "1DA85C", "32BE62", "5AD766" },
			{ "2FA338", "46B93C", "66CF42", "93E64C" },
		})
		local a = f * A(0, rn(-0.5, 0.5), 0)
		block(a, 0, 4 * s, 0, 2.3 * s, 8 * s, 2.3 * s, "9A5228", true).CanCollide = true
		for j = 1, 4 do
			local t = a * A(0, j * 0.2, 0)
			local w = (12.25 - 2.15 * j) * s
			block(t, 0, (3.65 + 2.55 * j) * s, 0, w, 3.6 * s, w, greens[j], true)
			local cap = block(t, 0, (5.39 + 2.55 * j) * s, 0, w + 0.32 * s, 0.65 * s, w + 0.32 * s, greens[math.min(j + 1, 4)], true)
			tint(cap, cap.Color, SNOW)
		end
	end
	local function oak(f, s, blossom)
		local t = f * A(0, rn(-0.6, 0.6), 0)
		local g = if not blossom
			then { "2BA33A", "45C143", "72DB49", "A4F058" }
			elseif T:NextNumber() < 0.62 then { "F0609A", "FF7FAE", "FF98BE", "FFB9D2" }
			else { "F0701F", "FF8A2B", "FF9F3F", "FFBE58" }
		local function crown(x, y, z, w, h, d, i, frame)
			local cap = block(frame, x, y, z, w, h, d, g[i], true)
			tint(cap, cap.Color, SNOW)
		end
		block(t, 0, 4 * s, 0, 2.7 * s, 8 * s, 2.7 * s, "8A4A26", true).CanCollide = true
		for j = -1, 1 do
			local a = t * C(4 * j * s, (8.7 + j * 1.4) * s, j * 1.5 * s) * A(0, j * 0.22, 0)
			if j ~= 0 then
				box(a * C(-2 * j * s, -2 * s, 0) * A(0, 0, -j * 0.8), 1.6 * s, 6 * s, 1.6 * s, "9A5228", true)
			end
			block(a, 0, 0, 0, 7 * s, 5.3 * s, 8 * s, g[j + 2], true)
			crown(0, 2.55 * s, 0, 6.2 * s, 1.4 * s, 7 * s, j + 3, a)
		end
		block(t, -0.75 * s, 13 * s, 0, 7.5 * s, 4 * s, 7.5 * s, g[3], true)
		crown(-0.75 * s, 15.2 * s, 0, 6 * s, 1 * s, 5.8 * s, 4, t)
	end
	local function cliff(f, width, depth, y)
		local prior = mode
		mode = "Cliff"
		-- Courses of large blocks fill the same footprint and height as the old single wall.
		local base = pick(rock)
		local low, top = -7, y - 1
		local courses = math.max(1, math.round(top / 6.5))
		for i = 1, courses do
			local a = if i == 1 then low else top * (i - 1) / courses
			local b = top * i / courses
			local split = if width < 14 then 0 elseif i % 2 == 0 then -width / 6 else width / 6
			for _, k in if split == 0 then { 0 } else { -1, 1 } do
				local left = if k == 1 then split else -width / 2
				local right = if k == -1 then split else width / 2
				local shade = if i == 1 and T:NextNumber() < 0.3
					then "RockViolet"
					elseif T:NextNumber() < 0.35 then base
					else tone(rock)
				block(f, (left + right) / 2, (a + b) / 2, 0, right - left, b - a, depth, shade, true)
			end
		end
		block(f, 0, y - 1.35, 0, width + 0.3, 1.35, depth + 0.25, "CliffLip", true)
		block(f, 0, y - 0.38, 0, width + 0.8, 0.98, depth + 0.7, pick(moss), true)
		mode = prior
	end
	-- Irregular layered crown, clipped into the field entrance.
	for i = 0, 40 do
		local d = 40 + i * 7
		local ridge =
			frame(d, rn(166, 170) + (if i == 0 or i == 40 then 11 else 0) + (if math.abs(d - 180) < 12 then 10 else 0))
		local H = rn(15, 25) + 6 * math.sin(rad(d * 8)) ^ 2
		if math.abs(d - 180) < 12 then
			H = 32 + (i - 20) * 0.4
		end
		cliff(ridge, 24, 25, H)
		local f = ridge * C(rn(-6, 5), H, 2)
		if i % 4 == 1 then
			oak(f, rn(0.78, 1.12), i % 12 == 1)
		else
			conifer(f, rn(0.8, 1.65))
		end
		if i % 2 == 0 then
			conifer(ridge * C(7, H, -6), rn(0.58, 0.88))
		end
		if i % 3 ~= 0 then
			sprig(ridge * C(-6, H, -8), 1)
		end
		if i % 3 == 1 and math.abs(d - 180) > 20 then
			local t = ridge * C(0, 0, 13)
			cliff(t, 17, 11, H + rn(6, 19))
		end
		local gap = math.min(math.abs(d - 126), math.abs(d - 230), math.abs(d - 80), math.abs(d - 280))
		local depth = if gap < 8 then 12 else 8
		if math.abs(d - 180) > 10 and i > 0 and i < 40 then
			local ledge = frame(d, 157 - depth / 2)
			local h1 = rn(3.5, 9)
			cliff(ledge, 21, depth + 1, h1)
			if gap > 10 then
				sprig(ledge * C(rn(-6, 6), h1, 0), rn(0.7, 1.55), pick({ "FFCF51", "DD2342", "FFFAD9" }))
			end
		end
		if i % 13 == 0 then
			task.wait()
		end
	end
	for _, s in { -1, 1 } do
		cliff(C(s * 124, 0, 248), 15, 25, 25)
		conifer(C(s * 124, 25, 246), 1.3)
	end

	local function pool(f, a, b, r)
		for j, c in { "A7D6E9", "FFFFFF", "9DF8EB", "78D5F1", "9AE5FB" } do
			plate(f * C(a, 0.04 + j * 0.035, b), r * (1 - (j - 1) * 0.069), 0.15, c)
		end
		for j = 1, 9 do
			local t = f * C(a, 0, b) * A(0, j * 2.399, 0) * C(r * rn(0.18, 0.77), 0.25, 0)
			block(t, 0, 0, 0, rn(0.7, 2.3), 0.058, 0.22, "BDFFFA")
		end
	end
	local function runnel(d)
		local f = frame(d, 120)
		pool(f, 0, 0, 16.7)
		pool(f, 0, -12, 9.2)
		for j = -1, 1 do
			local x = j * 7.8
			local ht = if j == 0 then 36 else rn(20, 27)
			cliff(f * C(x, 0, 38), 9.5, 23, ht)
			if j == 0 then
				for k = -1, 1 do
					conifer(f * C(5 * k, ht, 40), 1.1 + k * 0.07)
				end
			else
				conifer(f * C(x, ht, 37), 0.8)
			end
			for k = -1, 1 do
				local H = ht - 0.7 * math.abs(k)
				-- Panels meet edge to edge. Overlapping ones would flicker where two colors share a face.
				block(f, x + 2.6 * k, H / 2, 25, 2.6, H, 5, ({ "5ABEE8", "53EDFF", "B5FFFC" })[(j + k) % 3 + 1])
				block(f, x + 2.6 * k, H - 0.1, 29, 2.8, 0.9, 10, "44E3FC")
				for _ = 1, 3 do
					block(f, x + 2.6 * k + rn(-1, 1), rn(0.16, 0.82) * H, 22.46, rn(0.2, 0.5), rn(2, 5), 0.12, "DEFFF8")
				end
			end
		end
		for j = -4, 4 do
			local a = f * C(j * 2.6, 0, 0)
			local ht = 7 + math.cos(j * 0.6)
			block(a, 0, ht / 2, 17.7, 2.6, ht, 9.4, if j % 2 == 0 then "35C4ED" else "76F5FE")
			block(a, 0, ht - 0.35, 20, 2.8, 0.9, 10, "76F2FF")
			block(a, 0, ht / 2, 12.97, 0.4, ht * 0.88, 0.11, "BFFFFF")
			for _ = 1, 3 do
				local r = rn(1.05, 3)
				box(
					a * C(rn(-1.4, 1.4), rn(0.1, 1.5), rn(10.6, 12.5)) * A(rn(-0.6, 0.6), rn(-0.7, 0.7), 0.4),
					r,
					r,
					r,
					pick({ "F6FFFF", "BBFBFF", "EBFFFF" })
				)
			end
		end
		for _, side in { -1, 1 } do
			for j = 0, 6 do
				local q = f * A(0, side * (0.65 + j * 0.32), 0) * C(0, 0, 16)
				local r = rn(2, 5)
				box(q * A(0.18, 0.2, -0.21), r * 1.2, r, r * 0.8, pick({ "7B91AE", "9BAEC0", "60778E" }), true)
				if j % 2 == 0 then
					sprig(q * C(1, 0, 2), rn(0.75, 1.3), pick({ "DD2342", "FFE234", "DD2342" }))
				end
			end
			oak(f * C(14.8 * side, 0, rn(4, 8)), rn(0.86, 1.18), side == 1)
			conifer(f * C(side * 13, 0, 16), rn(0.65, 1.1))
			for j = 1, 3 do
				local t = f * C(side * rn(4, 10), 0.25, rn(-9, -1))
				plate(t, 1.35, 0.12, "F6FFFF")
				if j == 1 then
					for k = 1, 5 do
						block(t * A(0, k * 1.257, 0), 0, 0.43, 0.55, 0.65, 0.6, 0.7, "C91E3C")
					end
					block(t, 0, 0.7, 0, 0.7, 0.5, 0.7, gold)
				end
			end
		end
		task.wait()
	end
	for _, d in { 125, -125 } do
		runnel(d)
	end

	-- Flush gold paw medal, matching the arch crest. No solid objects on the circle.
	disc(0, 123, 22, 0.147, navy)
	disc(0, 123, 20.9, 0.16, gold)
	disc(0, 123, 20.25, 0.176, "1548A9")
	disc(0, 123, 18.55, 0.195, dark)
	local function paw(f, s)
		for k = 0, 1 do
			local col = if k == 0 then "AE590A" else "FFD043"
			for i, v in
				{ { -10, 4, 3.1 }, { -4, 9, 3.25 }, { 4, 9, 3.25 }, { 10, 4, 3.1 }, { 0, -2, 5.6 }, { 4, -5.9, 4.5 }, {
					-4,
					-5.9,
					4.5,
				}, {
					0,
					-5,
					4.4,
				} }
			do
				plate(f * C(v[1] * s, (0.05 * k + 0.001 * i) * s, v[2] * s), v[3] * s, 0.08 * s, col)
			end
		end
	end
	local inlay = Instance.new("Model")
	inlay.Name = "PawInlay"
	local court = ground
	ground = inlay
	paw(C(0, 0.237, 123), 1.15)
	ground = court
	for i = 0, 11 do
		local f = frame(i * 30, 25.8)
		block(f * A(0, math.pi / 4, 0), 0, 0.156, 0, 1.65, 0.064, 1.65, blue)
	end
	for _, s in { -1, 1 } do
		for j = 0, 8 do
			local f = frame(s * (27 + j * 15.75), 34.65)
			block(f, 0, 0.09, 0, 8.72, 0.19, 5.32, navy)
			block(f, 0, 0.21, 0, 8.6, 0.15, 5.04, pick({ "53D9FE", "31B7EE", "71E0FF" }))
			block(f, 0, 0.31, 0, 7.1, 0.07, 3.8, "6AE6FD")
		end
	end

	local function light(f)
		block(f, 0, 0.42, 0, 2.6, 0.84, 2.6, navy)
		block(f, 0, 0.96, 0, 2.45, 0.35, 2.45, gold)
		block(f, 0, 1.91, 0, 1.9, 1.8, 1.9, "1772C4", true)
		local lamp = block(f, 0, 3.25, 0, 2.08, 1.2, 2.08, "Lamp")
		lamp.Material = Enum.Material.Neon
		lamp.Name = "Beacon"
		lamp:SetAttribute("SnowCourtLamp", true)
		lamp.Parent = circuit
		block(f, 0, 4, 0, 2.2, 0.4, 2.2, navy)
		block(f, 0, 4.31, 0, 1.65, 0.36, 1.65, gold, true)
	end
	local function flowerbed(f, n)
		block(f, 0, 0.45, 0, n * 4 + 0.5, 0.98, 4.1, navy)
		block(f, 0, 1.04, 0, n * 4 + 0.8, 0.45, 4.35, "Kerbstone", false)
		block(f, 0, 1.27, 0, n * 4, 0.3, 3.8, "2FA83A", true)
		for j = 1, n do
			sprig(
				f * C((j - (n + 1) / 2) * 4, 1.32, 0),
				rn(0.69, 0.8),
				pick({ "DD2342", "FFD029", "DD2342", "FFF3C8" })
			)
		end
	end
	local function bench(f)
		local prev = mode
		mode = "Bench"
		for _, s in { -1, 1 } do
			block(f, s * 4, 1.2, 0, 0.8, 2.45, 3, navy)
			block(f, s * 4, 3, 1.36, 0.8, 3.2, 0.77, navy)
		end
		for j = -1, 1 do
			block(f, 0, 2, j * 1.1, 10.5, 0.55, 1, "D88B46", true)
		end
		for j = 1, 2 do
			block(f, 0, 2.05 + 1.06 * j, 1.37, 10.5, 0.92, 0.4, "F6A84E", true)
		end
		mode = prev
	end
	local function parasol(f, alt)
		local c = if alt then "FF4F6E" else "12B8C8"
		plate(f * C(0, 0.3, 0), 1.6, 0.6, navy)
		plate(f * C(0, 4.5, 0), 0.23, 9, "A8682D").CanCollide = true
		for j = 0, 11 do
			local t = f * A(0, j * math.pi / 6, 0)
			local col = if j % 2 == 0 then c else "FFF4DD"
			for k = 1, 3 do
				local r = k * 2.25
				box(t * C(0, 10 - r * 0.38, r - 1.05) * A(0.36, 0, 0), r * 0.54, 0.5, 2.55, col)
			end
			block(t, 0, 7.2, 6.55, 3.52, 0.87, 0.32, col)
		end
		plate(f * C(0, 10.03, 0), 0.6, 0.7, gold)
	end
	local function kioskPark(d)
		local f = frame(d, 115)
		for _, v in
			{ { 22, 0.09, "CurbRing" }, { 21.35, 0.15, "Inlay" }, { 19.8, 0.2, "PaveC" }, { 17, 0.24, "PaveA" } }
		do
			plate(f * C(0, v[2] - 0.1, 0), v[1], 0.2, v[3])
		end
		for _, s in { -1, 1 } do
			local cf = f * C(11 * s, 0.2, 1) * A(0, 1.25 * s, 0)
			parasol(cf * C(0, 0, 2), s * math.sign(d) == 1)
			bench(cf * C(0, 0, -1))
			sprig(cf * C(-6.6, 0, 0), 0.96, "FFEF97")
			sprig(cf * C(6.6, 0, 0), 0.96, "DD2342")
		end
		oak(f * C(0, 0, 14), 1.45, d < 0)
		for j = 0, 4 do
			sprig(f * C(j * 4 - 8, 0, 11.6), 1.04, pick({ "DD2342", "FFE455", "FFF9DB" }))
		end
		for j = 0, 9 do
			local t = f * C((j % 2 - 0.5) * 2, 0, -23 - j * 4)
			block(t, 0, 0.15, 0, 5.7, 0.32, 3.15, "Stone", true)
		end
		for _, s in { -1, 1 } do
			conifer(f * C(s * 17, 0, 17), 1.09)
			oak(f * C(s * 14, 0, -17), 0.76, s == 1)
			for j = 0, 3 do
				sprig(f * C(s * rn(17, 21), 0, -11 + j * 6), rn(0.9, 1.4), pick({ "FFDD31", "DD2342", "FFCACA" }))
			end
			light(f * C(s * 6, 0, -21))
		end
	end
	for _, s in { -1, 1 } do
		kioskPark(s * 80)
		local f = frame(s * 125, 92)
		-- The banner pole stands behind the bench. Keep the seat and the shrubs clear of it.
		bench(f * C(0, 0, -5.2))
		light(f * C(-7.6, 0, -2))
		light(f * C(7.6, 0, -2))
		for j = 1, 3 do
			sprig(f * C(({ -8.3, 0.2, 4.6 })[j], 0, 1), 0.88, pick({ "FFB823", "DD2342" }))
		end
		local g = frame(s * 80, 74)
		flowerbed(g * C(10, 0, -7), 2)
		flowerbed(g * C(-10, 0, -7), 2)
		for j = -1, 1, 2 do
			sprig(g * C(j * 9, 0, -3), rn(0.9, 1.2), "DD2342")
		end
		oak(g * C(11 * s, 0, 2), 0.78, s == -1)
		for _, d in { 65, 93, 116, 135 } do
			local q = frame(s * d, if d > 100 then 70 else 62)
			sprig(q, 1.1, if d == 143 then "DD2342" else "DD2342")
		end
		flowerbed(C(s * 15.1, 0, 24) * A(0, 1.57, 0), 5)
		for _, z in { 10, 38, 185, 209, 231 } do
			if z ~= 185 or s == 1 then
				light(C(s * 14, 0, z))
			end
		end
		for _, z in { -12, 0, 14 } do
			local x = if z < 0 then 33 else 24
			if z ~= 0 then
				oak(C(s * x, 0, z), if z < 0 then 1.16 else 0.74, s * z > 0)
			else
				conifer(C(s * 23, 0, z), 1.1)
			end
			sprig(C(s * (x - 4), 0, z + 3), 1, "FFCB32")
		end
		flowerbed(C(s * 29, 0, 231), 3)
		for _, x in (if s == 1 then { 30, 90 } else { 30 }) do
			conifer(C(s * x, 0, 246), 1.04)
		end
		oak(C(s * 101, 0, 226), 0.8, s == 1)
		for _, x in { 46, 67, 86 } do
			local z = if x == 46 then 207 else 211
			if x == 67 or (x == 46 and s == -1) then
				flowerbed(C(s * x, 0, z), 3)
			end
		end
		task.wait()
	end

	-- Terraced pavilion that supports the rear scoreboards.
	mode = "Structure"
	local r = C(0, 0, -28)
	block(r, 0, 11.7, 0, 45, 24, 13, "506890", true)
	block(r, 0, 23, 0, 48, 3.7, 16, navy, true)
	block(r, 0, 25, 0, 49, 1, 17, gold)
	block(r, 0, 25.8, 0, 50, 0.52, 18, white)
	block(r, 0, 50.35, 0, 49, 0.85, 17, gold)
	block(r, 0, 51.35, 0, 51, 1.2, 19, "134C93", true)
	for _, s in { -1, 1 } do
		local f = r * C(s * 12, 0, 0)
		block(f, 0, 52.45, 0, 21, 0.95, 16, "1277C3", true)
		block(f, 0, 53.14, 0, 19, 0.7, 14, "1499D8", true)
		block(f, 0, 53.7, 0, 17, 0.55, 12, "1ACAE5", true)
		for j = -1, 1 do
			block(f, 0, 54, j * 4, 18, 0.45, 0.82, "114997")
		end
		block(f, 0, 38, -8.25, 21.85, 23, 0.58, navy, true)
		local badge = f * C(0, 38, -8.58) * A(-math.pi / 2, 0, 0)
		plate(badge, 9, 0.3, gold)
		plate(badge * C(0, 0.18, 0), 8.2, 0.4, "154FBD")
		paw(badge * C(0, 0.45, 0), 0.52)
		for j = -1, 1 do
			local q = f * C(j * 10.8, 0, 0)
			block(q, 0, 12, 6.85, 2.8, 24, 2.4, "DFEAF9", true)
			block(q, 0, 12, 8.1, 1.4, 22, 0.5, "2AC7FA")
			block(q, 0, 12, -7.75, 2, 24, 1.5, navy, true)
			block(q, 0, 38, -8.8, 1, 24, 0.75, gold)
			for k = 1, 3 do
				block(q, 0, k * 7, 8, 3.4, 0.8, 1.3, gold)
			end
		end
		block(f, 0, 10, 6.9, 17, 20, 0.5, "244B86", true)
		for j = -1, 1 do
			block(f, j * 5.2, 10, 7.25, 3.7, 17, 0.6, "1086B3", true)
		end
		for j = 0, 3 do
			block(f, 0, 4 + j * 4, 7.6, 16.5, 0.6, 0.6, "123363")
		end
		flowerbed(f * C(0, 0, 10), 4)
		sprig(f * C(0, 0, 14), 1.4, "DD2342")
	end
	mode = "Trim"
	circle(0, -5, 10.5)
	for _, s in { -1, 1 } do
		-- Additional low plantings along plot gaps well clear of the pedestrian spokes.
		for _, d in { 72, 89, 121, 129 } do
			local f = frame(d * s, 131)
			for j = 1, 3 do
				sprig(f * C(0, 0, j * 4), 0.82, pick({ "DD2342", "E97891", "FFFEF3" }))
			end
		end
		for _, d in { 117, 133 } do
			local f = frame(d * s, 81)
			sprig(f, 1.2, if s > 0 then "FFBD2C" else "DD2342")
		end
	end

	for _, part in ground:GetChildren() do
		if not part.CanCollide then
			part.CanQuery = false
		end
	end
	for _, p in campus.GateEmbankments:GetDescendants() do
		if
			p:IsA("BasePart")
			and p.Transparency < 0.1
			and p.Color.G > p.Color.R * 1.1
			and p.Color.G > p.Color.B * 1.1
		then
			tint(p, p.Color, "DCF5FF")
		elseif p:IsA("BasePart") and p.Name:match("^Bedrock") then
			p.Color = Color3.fromHex(roles.RockB[1])
		elseif p:IsA("BasePart") and p.Name:match("^Topsoil") then
			p.Color = Color3.fromHex(roles.RockC[1])
		elseif p:IsA("BasePart") and p.Name:match("^DarkSoil") then
			p.Color = Color3.fromHex(roles.RockA[1])
		elseif p:IsA("MeshPart") and p.Name:match("^Shoulder") then
			-- The gate shoulders carry a baked gray skin. Show their carved blocks in the hub's rock.
			p.TextureID = ""
			p.Material = Enum.Material.Plastic
			p.Color = Color3.fromHex(roles.RockB[1])
		end
	end
	local trunk = Instance.new("Part")
	trunk.Name = "TreeFootprint"
	trunk.Anchored = true
	trunk.Transparency = 1
	trunk.CanTouch = false
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = V(4, 22.8, 22.8)
	trunk.CFrame = C(0, 2.21, 123) * A(0, 0, math.pi / 2)
	local function season()
		local winter = workspace:GetAttribute("ChristmasActive") == true
		for _, row in seasonal do
			row[1].Color = if winter then row[3] else row[2]
		end
		for _, stripe in winterOnly do
			stripe.Parent = if winter then ground else nil
		end
		trunk.Parent = if winter then ground else nil
		inlay.Parent = if winter then nil else ground
	end
	workspace:GetAttributeChangedSignal("ChristmasActive"):Connect(season)
	season()
	ground.Parent = campus
end
buildCourt(hub, model)
-- Preserve the outer treetops beyond the Crown. Their snowy caps follow
-- these named parts in Christmas. The old center viaduct is retired.
local v, cf, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local function brick(name, color, size, frame, lit, wedge)
	local p = if wedge then Instance.new("WedgePart") else Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.Size, p.CFrame, p.Color = size, frame, color
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = if lit then Enum.Material.Neon else Enum.Material.Plastic
	if not lit then
		p.TopSurface = Enum.SurfaceType.Studs
		if size.Y >= 1 then
			p.FrontSurface, p.BackSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Studs
			p.LeftSurface, p.RightSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Studs
		end
	end
	p.CastShadow = size.Y > 1 and not lit
	p.Parent = model
	return p
end

local function pine(x, y, z, h)
	local root = if y > 0 then 0.5 else 0
	brick("Trunk", rgb(112, 69, 43), v(h * 0.15, h * 0.38 + root, h * 0.15), cf(x, y + h * 0.19 - root / 2, z))
	for i, c in { rgb(28, 154, 71), rgb(39, 176, 76), rgb(60, 198, 80), rgb(102, 220, 78) } do
		local w = h * (0.74 - i * 0.133)
		brick("Bough", c, v(w, h * 0.19, w), cf(x, y + h * (0.15 + i * 0.185), z))
	end
end

-- Tall stone stacks in courses, so they match the banded cliffs beside them.
local stone = { rgb(201, 122, 69), rgb(185, 104, 58), rgb(217, 138, 78), rgb(169, 89, 47) }
local function stack(name, x, z, width, height, first)
	local courses = math.round(height / 9)
	for i = 1, courses do
		local h = height / courses
		brick(name, stone[(first + i * 3) % #stone + 1], v(width, h, width), cf(x, h * (i - 0.5), z))
	end
end

for _, s in { -1, 1 } do
	-- The viaduct used to hide the missing stone below these caps.
	stack("Terrace", s * 94, 259, 15, 47.5, 1 + s)
	brick("Ledge", rgb(98, 223, 69), v(15.3, 0.6, 15.3), cf(s * 94, 47.8, 259))
	pine(s * 94, 48.1, 260, 18)
	stack("Outcrop", s * 108, 240, 12, 53, 2 - s)
	brick("GrassCap", rgb(98, 223, 69), v(12.25, 0.65, 12.25), cf(s * 108, 53.32, 240))
	pine(s * 108, 53.65, 240, 16)
end
model.Parent = hub
