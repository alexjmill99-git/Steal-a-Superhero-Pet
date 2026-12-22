--!nonstrict
-- One client-local section at a time. All measurements are in the WorldReview coordinate system.
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local rad = math.rad
local function build(index, group)
	local frame, k
	local parent = group
	local motions = {}
	local function moving(name, x, y, z, transform)
		local model = Instance.new("Model")
		model.Name = name
		local pivot = frame * cf(x * k, y * k, z * k)
		model.WorldPivot = pivot
		model.Parent = group
		parent = model
		table.insert(motions, { model = model, pivot = pivot, transform = transform })
	end
	local function spin(speed)
		return function(t)
			return rot(0, 0, t * speed)
		end
	end
	local function at(x, z, yaw, y, s)
		frame = cf(x, y or 0, z) * rot(0, rad(yaw), 0)
		k = s or 1
	end
	local function part(t, color, x, y, z, a, b, d, rz, rx, ry)
		local p = Instance.new("Part")
		p.Name = t
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Color = Color3.fromHex(color)
		p.Material = Enum.Material.Plastic
		p.Size = v(a, b, d) * k
		p.CFrame = frame * cf(x * k, y * k, z * k) * rot(rad(rx or 0), rad(ry or 0), rad(rz or 0))
		if t == "stud" then
			p.TopSurface = Enum.SurfaceType.Studs
			p.BackSurface = Enum.SurfaceType.Studs
		end
		if t == "round" then
			p.Shape = Enum.PartType.Ball
		end
		if t == "disc" or t == "column" then
			p.Shape = Enum.PartType.Cylinder
		end
		p.Parent = parent
		return p
	end
	local function b(...)
		return part("brick", ...)
	end
	local function st(...)
		return part("stud", ...)
	end
	local function dot(c, x, y, z, r)
		return part("round", c, x, y, z, r, r, r)
	end
	local function disc(c, x, y, z, r, d)
		return part("disc", c, x, y, z, d, 2 * r, 2 * r, 0, 0, 90)
	end
	local function col(c, x, y, z, r, h)
		return part("column", c, x, y, z, h, 2 * r, 2 * r, 90)
	end
	local function bar(c, x, y, x2, y2, z, h, d)
		local a, e = x2 - x, y2 - y
		b(c, (x + x2) / 2, (y + y2) / 2, z, math.sqrt(a * a + e * e) + 0.12, h, d, math.deg(math.atan2(e, a)))
	end
	local function ring(c, x, y, z, r, h, d, n, offset, arc)
		n = n or 20
		for i = 1, n do
			local a = (offset or 0) + (i - 0.5) * (arc or 360) / n
			b(
				c,
				x + r * math.cos(rad(a)),
				y + r * math.sin(rad(a)),
				z,
				h,
				2 * (r + h / 2) * math.tan(rad((arc or 360) / n / 2)) + 0.05,
				d,
				a
			)
		end
	end
	local gold, pale, navy, sea, wood, brass = "EFAE40", "FFF1C9", "223952", "27B5AC", "815334", "AC692D"
	local function garden(x, y, z, w, h)
		st("688D45", x, y - 1, z, w, 2.5, 7)
		st("96CF45", x, y + 0.3, z, w + 0.5, 1.1, 7.6)
		for i = -1, 1 do
			local u = x + i * w * 0.31
			st(i == 0 and "379447" or "55AF49", u, y + h * 0.31 + 1, z, w * 0.32, h * 0.62, 5)
			st(i == 0 and "54C852" or "82D845", u + 0.5, y + h * 0.69 + 1, z + 0.2, w * 0.29, h * 0.35, 4.6)
			b(i == 0 and "FFE374" or pale, u - 0.8, y + h * 0.55 + 1, z + 2.55, 1.15, 1.15, 0.6, 20)
		end
	end
	local function tree(x, y, z, h)
		st(wood, x, y + h * 0.34, z, 2, h * 0.68, 2)
		st("33834B", x, y + h * 0.66, z, h * 0.68, h * 0.34, h * 0.6)
		st("50B84C", x + 1, y + h * 0.86, z, h * 0.6, h * 0.29, h * 0.53)
		st("83D64D", x - 0.5, y + h, z, h * 0.4, h * 0.19, h * 0.42)
	end
	if index == 0 then
		at(-55, 65, 0)
		for i, x in { -34, -12, 7, 30, 48 } do
			local y = ({ 20, 25, 19, 28, 21 })[i]
			st("956441", x, y - 3, 0, 21, 5, 12)
			garden(x, y, 2, 21, 3)
			tree(x - 3, y + 1, 0, 10 + (i % 3) * 3)
			for j = 1, 3 do
				local h = 3 + (j * i) % 6
				st(j == 2 and "62B440" or "3B9346", x + 3 * j - 1, y - h / 2, 6, 2.3, h, 1.4)
			end
		end
		for _, s in { -1, 1 } do
			for _, z in { 89, 145, 201 } do
				at(s * 105, z, -s * 90)
				for _, x in { -16, 16 } do
					st("916043", x, 8.5, -4, 15, 4, 14)
					for _, a in { -4, 4 } do
						b(wood, x + a, 5, -1, 1.6, 9, 1.6, 0, 42)
					end
					garden(x, 11, 0, 15, 3)
					tree(x, 12, 0, 13)
				end
				for _, x in { -13, 13 } do
					b(wood, x, 11.5, 1, 0.6, 17, 0.6)
					dot(gold, x, 20, 1, 1.3)
				end
				for i = 0, 11 do
					local function dip(j)
						return 19.5 - 2.3 * math.sin(math.pi * j / 12)
					end
					local x = -13 + i * 26 / 12
					bar(wood, x, dip(i), x + 26 / 12, dip(i + 1), 1, 0.19, 0.2)
					if i == 5 then
						moving("Pennant", x + 1.08, dip(i + 0.5), 1, function(t)
							return rot(math.sin(t * 1.7 + z) * 0.24, 0, 0)
						end)
					end
					b(({ sea, pale, gold })[i % 3 + 1], x + 1.08, dip(i + 0.5) - 1, 1, 1.65, 2.1, 0.28)
					parent = group
				end
			end
		end
	elseif index == 1 then
		for i, z in { 305, 349, 398, 447 } do
			for _, side in { -1, 1 } do
				at(72 * side, z, side * 17)
				moving("MeadowGrass", 0, 0, 0, function(t)
					return rot(0, 0, 0.14 * math.sin(1.8 * t + i))
				end)
				for j = -2, 2 do
					b(if j % 2 == 0 then "8EC24E" else "669E46", j * 0.7, 0.75, j % 2, 0.55, 2.5, 0.4, -j * 14)
				end
				parent = group
			end
		end
		for _, P in { { -91, 369, 90, 1 }, { -91, 414, 90, 0.6 }, { 91, 320, -90, 0.65 } } do
			at(P[1], P[2], P[3], 0, P[4])
			local stone = "798F86"
			st(stone, 0, 15, -3, 14, 30, 10)
			st("BDC9A3", 0, 31, -3, 18, 3, 12)
			for _, x in { -6, 6 } do
				st("A6B49A", x, 15, 2, 2.4, 30, 3)
			end
			b(navy, 0, 17, 3, 6, 22, 1)
			b(gold, 0, 19, 3.6, 0.9, 16, 0.3)
			disc(navy, 0, 32, 4, 6, 5)
			disc(gold, 0, 32, 7, 4.6, 2)
			moving("Sails", 0, 32, 8, spin(0.175))
			for j = 0, 3 do
				local a = rad(24 + j * 90)
				local function blade(y, x, w, l, c, d)
					b(
						c,
						x * math.cos(a) - y * math.sin(a),
						32 + x * math.sin(a) + y * math.cos(a),
						d,
						w,
						l,
						1,
						math.deg(a)
					)
				end
				blade(11, 0, 1.4, 22, wood, 8)
				blade(14, 3.3, 5.5, 15, "FBE6A8", 8)
				blade(19, 3.3, 5.5, 3, sea, 8.6)
				blade(11, 3.3, 5.5, 1, gold, 8.6)
			end
			parent = group
			disc(brass, 0, 32, 9, 3, 2)
			disc(pale, 0, 32, 10.2, 1.8, 1)
			for _, s in { -1, 1 } do
				garden(s * 15, 9, -1, 16, 3)
				tree(s * 17, 10, 0, 12)
				garden(s * 28, 3, -1, 12, 4)
			end
		end
	elseif index == 2 then
		at(103, 649, -90)
		for i = 0, 2 do
			local y = 40 - i * 13
			local u = i == 1 and -3 or 0
			st("416B61", u, y / 2, i * 4 - 2, 28 - i * 2, y, 9)
			st("589B59", u, y, i * 4 - 2, 30 - i * 2, 2, 10)
			b("35B9BE", u, y + 0.9, i * 4, 14, 1, 9)
			local h = i == 2 and 15.3 or 13
			b("4ACACA", u, y + 1.3 - h / 2, i * 4 + 4.7, 14, h, 1.8)
			for j = -2, 2 do
				local l = h * (0.5 + (j + 2) % 3 * 0.19)
				b(
					j % 2 == 0 and "91F4E6" or "6EDCD5",
					u + j * 2.9,
					y + 1.35 - l / 2,
					i * 4 + 5.64,
					j % 2 == 0 and 1 or 2,
					l,
					0.25
				)
				b("C8FFF0", u + j * 3, y + 2 - h, i * 4 + 5, 3.3, 1.45 + j % 2, 3)
			end
		end
		for _, s in { -1, 1 } do
			for j = 1, 3 do
				local x = s * (14 + j * 6)
				local h = 32 - j * 6 + 4 * s
				st("446C60", x, h / 2, 0, 11, h, 13)
				garden(x, h, 1, 12, 4)
				if j ~= 2 then
					tree(x, h + 1, 0, j == 1 and 22 or 15)
				end
				for a = 1, 3 do
					st("359445", x - 6 + a * 3, h - 2 * a, 7, 1.6, 5 * a, 2)
				end
			end
		end
	elseif index == 3 then
		at(-99, 1067, 90)
		for i = -2, 2 do
			local x = i * 21
			st("C48550", x, 13, 0, 5, 26, 12)
			st("F1BB73", x, 24, 0, 7, 4, 14)
			st("FFDA8B", x, 4, 0, 7, 8, 14)
			b("9B5130", x, 21, 0, 6, 1.6, 13)
			if i < 2 then
				ring("F9CB88", x + 10.5, 14, 1, 9, 3, 12, 9, 0, 180)
				st("D79956", x + 10.5, 24, 1, 16, 4, 10)
				moving("Cloth", x + 10.5, 25, 6.4, function(t)
					return rot(-0.06 - 0.05 * math.sin(1.2 * t + x), 0, 0)
				end)
				b("34ADBB", x + 10.5, 18, 6.4, 9, 14, 0.6)
				b("1B808D", x + 10.5, 17, 6.9, 6, 12, 0.5)
				b(gold, x + 10.5, 15, 7.4, 4, 4, 0.4, 45)
				parent = group
			end
		end
		st("FFE09D", 0, 27, 0, 91, 2, 15)
		b("9B6436", 0, 29, 0, 91, 2, 14)
		for _, x in { -42, 0, 42 } do
			st("E5AB65", x, 32, 0, 8, 6, 11)
			col("D48737", x, 35, 0, 5, 2)
			dot("FFC557", x, 36, 0, 8)
			b(brass, x, 41, 0, 0.7, 5, 0.7)
		end
		b("59C8C7", 0, 14, 8, 5, 27, 2)
		b("A7F3DC", 1, 15, 9.1, 1, 25, 0.35)
		st("CA925E", 0, 1, 8, 14, 2, 9)
		b("64CDCB", 0, 2, 8, 12, 0.5, 8)
	elseif index == 4 then
		at(102, 1776, -90)
		local cold, ice = "417298", "E5FCFF"
		for _, x in { -72, 70 } do
			st(cold, x, 21, -4, 6, 42, 8)
			st(ice, x, 5, -4, 8, 10, 10)
			st(navy, x, 41, 0, 10, 4, 17)
			st(ice, x, 44, 0, 12, 2, 18)
			for _, s in { -1, 1 } do
				bar(cold, x + s * 12, 39, x, 29, -2, 2, 3)
			end
			b(navy, x, 39, 0, 26, 2, 5)
			disc(gold, x, 39, 6, 2, 2)
		end
		for _, y in { 38, 40 } do
			bar(navy, -72, y, 70, y, 6, 0.42, 0.45)
		end
		for i, x in { -41, 4, 54 } do
			moving("SurveyCar", x, 39, 6, function(t)
				return cf(13 * math.sin(t * 0.085), 0, 0)
			end)
			local c = i == 2 and "F29B38" or "23AEC3"
			b(navy, x, 34, 6, 0.9, 10, 0.9)
			b(cold, x, 39, 6, 5, 2, 2)
			st(navy, x, 25, 6, 11, 10, 8)
			st(c, x, 22, 6, 12, 5, 9)
			st(c, x, 30, 6, 12, 2, 9)
			st(ice, x, 31.6, 6, 13, 1.4, 10)
			for _, s in { -1, 1 } do
				b("79CEDD", x + 2.65 * s, 27, 10.1, 4.5, 4, 0.4)
				b("96E2F6", x + s * 5.55, 27, 6, 0.4, 4, 6)
			end
			b(pale, x, 23.5, 6, 12.2, 0.65, 9.2)
			b(navy, x, 19.2, 6, 10, 1.5, 7)
			disc(pale, x, 21.7, 10.65, 1.1, 0.35)
			parent = group
		end
	elseif index == 5 then
		local coal, iron, fire = "332F36", "665357", "FF8E2A"
		at(-112, 2450, 90)
		for _, x in { -36, 36 } do
			st(coal, x, 23, -1, 8, 46, 10)
			st(iron, x, 7, -1, 11, 14, 12)
			for _, y in { 15, 39 } do
				b(brass, x, y, 0, 9, 2, 12)
				b(fire, x, y + 0.3, 6.2, 9, 0.5, 0.3)
			end
		end
		for _, y in { 43, 52 } do
			st(iron, 0, y, -1, 86, 3, 11)
			b(brass, 0, y, 5, 86, 0.9, 1)
		end
		for i = -4, 3 do
			bar(brass, i * 10, 44 + (i % 2) * 7, (i + 1) * 10, 51 - (i % 2) * 7, 4, 1.5, 1.5)
		end
		for j, x in { -24, 5, 26 } do
			local y = ({ 23, 30, 20 })[j]
			local r = j == 2 and 12 or 7
			st(coal, x, y, -6, 6, 2 * (44 - y), 8)
			disc(coal, x, y, 0, r * 1.13, 5)
			ring(brass, x, y, 3, r, 2.7, 3, 16)
			ring(fire, x, y, 5, r - 0.8, 0.66, 0.7, 16)
			if j == 2 then
				moving("Drive", x, y, 3, spin(0.115))
			end
			for a = 0, 330, 30 do
				b(iron, x + (r + 2) * math.cos(rad(a)), y + (r + 2) * math.sin(rad(a)), 3, 4, 3.2, 4, a)
				if a % 60 == 0 then
					b(brass, x + r * 0.5 * math.cos(rad(a)), y + r * 0.5 * math.sin(rad(a)), 4, r, 1.7, 2, a)
				end
			end
			parent = group
			disc(iron, x, y, 5, r * 0.42, 3)
			disc(fire, x, y, 7, r * 0.22, 2)
		end
	elseif index == 6 then
		at(112, 3123, -90)
		local rust, acid, grey = "A35228", "A4DB45", "748383"
		for i, x in { -37, 0, 37 } do
			local y = i == 2 and 34 or 25
			st(rust, x, y / 2, -4, 32, y, 10)
			st(grey, x, y, -3, 34, 34, 10)
			for _, xx in { -15, 15 } do
				st("48565A", x + xx, y, 2, 3, 31, 2)
			end
			disc(navy, x, y, 2, 14, 3)
			ring("B6BFA2", x, y, 4, 13, 1.3, 2, 16)
			moving("Intake", x, y, 4, spin(0.31 + i * 0.067))
			for a = 0, 300, 60 do
				local theta = rad(a + i * 20)
				b("829895", x + 7 * math.cos(theta), y + 7 * math.sin(theta), 4, 9, 4, 1.5, a + i * 20 + 18)
			end
			parent = group
			disc("3F5052", x, y, 5, 4, 2)
			disc(acid, x, y, 6, 2.25, 1)
			st("35484F", x, y - 15, 4, 27, 3, 2)
			for j = -3, 3 do
				b("F8B737", x + j * 3.5, y - 15, 5.2, 1.6, 3, 0.6, -30)
			end
			for _, s in { -1, 1 } do
				col("526463", x + s * 10, y * 0.5 - 7, 3, 1.8, y - 14)
			end
		end
	elseif index == 7 then
		at(-113, 3685, 90)
		for i, x in { -48, 0, 48 } do
			local y = i == 2 and 31 or 21
			st("354664", x, y / 2, -3, 9, y, 12)
			st(navy, x, y, 0, 14, 6, 14)
			b(gold, x, y + 2, 0, 15, 1, 15)
			for _, s in { -1, 1 } do
				bar(gold, x, y + 3, x + s * 14, y + 14, 2, 3, 5)
				st("BF8B3E", x + s * 14, y + 24, 2, 3, 22, 5)
				for j = 1, 3 do
					b("A7EBFF", x + s * 14, y + 27 + j * 2.4, 2, 5, 1.1, 6)
				end
				dot(pale, x + s * 14, y + 37, 2, 4.8)
				bar("F4D180", x + s * 14, y + 28, x, y + 18, 2, 1.7, 3)
				for j = 1, 4 do
					b("A3DAF1", x + s * j * 2.75, y + 10 + j * 2.1, 2, 0.48, 14, 0.6)
				end
			end
			disc(navy, x, y + 9, 4, 5, 3)
			disc(gold, x, y + 9, 6, 3.5, 1.5)
			b("FFF4BE", x, y + 9, 7, 3, 3, 1, 45)
		end
	elseif index == 8 then
		at(181, 4410, -123, 88)
		moving("Watchship", 0, 0, 0, function(t)
			return cf(0, 1.25 * math.sin(t * 0.36), 0) * rot(0, 0, 0.015 * math.sin(t * 0.28))
		end)
		local blue = "295098"
		for i = -4, 4 do
			local r = 20 * math.sqrt(1 - (i / 4.65) ^ 2)
			part("column", i == 0 and gold or math.abs(i) == 3 and blue or "FFE4A6", 10 * i, 0, 0, 10, 2 * r, 2 * r)
			if i == -1 or i == 1 then
				part("column", brass, 10 * i, 0, 0, 1.5, 2 * r + 0.5, 2 * r + 0.5)
			end
		end
		for _, s in { -1, 1 } do
			part("column", brass, s * 46, 0, 0, 2, 15, 15)
			part("column", navy, s * 49, 0, 0, 4, 8, 8)
			for _, j in { -1, 1 } do
				bar(navy, s * 27, -11, s * 13, -24, j * 5, 0.85, 0.85)
			end
		end
		b(blue, -42, 7, 0, 13, 26, 3, -25)
		b(gold, -47, 18, 0, 12, 3, 3, -25)
		st("754A32", 0, -26, 0, 36, 8, 13)
		st(blue, 0, -24, 0, 38, 4, 14)
		b(gold, 0, -27, 0, 36, 1, 14)
		for i = -2, 2 do
			disc(navy, i * 6, -24, 7, 1.7, 0.65)
			disc(pale, i * 6, -24, 7.5, 1, 0.45)
		end
		b(blue, 0, 0, 20, 14, 14, 1, 45)
		b(gold, 0, 0, 21, 10, 10, 1, 45)
		b(blue, 0, 0, 22, 6, 6, 1, 45)
		for i, x in { -57, -69, -81 } do
			b(i == 2 and gold or blue, x, 1, 0, 13, 5, 1, (-1) ^ i * 13)
		end
	elseif index == 9 then
		at(-184, 5170, 136, 119)
		local lilac = "C5B5FF"
		dot("8F6CE1", 0, 0, 0, 57)
		for _, s in { -1, 1 } do
			col(s == 1 and "BB97F0" or "6D55B9", 0, s * 10, 0, 27.5, 4.8)
		end
		local pivot = frame
		frame = pivot * rot(0, 0, rad(-17)) * rot(rad(73), 0, 0)
		ring("FFDD92", 0, 0, 0, 43, 4, 2, 36)
		ring("C6BDFF", 0, 0, 0, 49, 1, 1, 36)
		frame = pivot
		moving("Orbit", 0, 0, 0, spin(0.019))
		dot(pale, 52, 16, 12, 12)
		dot(lilac, -60, 6, -3, 17)
		parent = group
		for _, pt in { { -78, 25 }, { -40, -27 }, { 64, -12 }, { 36, 38 }, { 80, 18 } } do
			b(pale, pt[1], pt[2], 0, 3.5, 3.5, 3.5, 45, 0, 45)
		end
	elseif index == 10 then
		for i, z in { 5634, 5742, 5846 } do
			at(162, z, -115, 15, i == 2 and 1 or 0.68)
			for _, s in { -1, 1 } do
				local x = s * 19
				st("E5E2F3", x, 22, 0, 8, 49, 8)
				st("FFFAED", x, 22, 4, 4, 49, 2)
				for _, y in { 6, 40, 46 } do
					st("E7B449", x, y, 0, 10, 3, 11)
				end
				st("71619C", x, 29, 6, 6, 18, 1)
				b("FFE588", x, 24, 7, 4, 4, 1, 45)
				b("EABD62", x, 50, 0, 3, 11, 3)
				dot(pale, x, 56, 0, 5)
				for j = 1, 4 do
					local h = 25 - j * 4
					b("FFF8EE", s * (23 + j * 4), 29 + j * 4, -3, 5, h, 4, -s * 32)
					b("EDC56C", s * (23 + j * 4) + s * h * 0.255, 29 + j * 4 + h * 0.42, -3, 5, 2, 4.2, -s * 32)
				end
			end
			ring("FFE5A2", 0, 45, 0, 19, 6, 8, 12, 0, 180)
			ring("D99B43", 0, 45, 4, 16, 1.5, 1.5, 12, 0, 180)
			b(gold, 0, 65, 0, 8, 8, 9, 45)
			b("FFF7D0", 0, 65, 5, 5, 5, 1, 45)
			col(brass, 0, 54, 0, 1.15, 10)
			dot("FFD469", 0, 45, 0, 14)
			col("F2B947", 0, 40, 0, 7, 10)
			col("FFF0B7", 0, 37, 0, 7.6, 1)
			col("CE8531", 0, 34, 0, 8.5, 4)
			col("FFDB7F", 0, 32, 0, 10, 2)
			if i == 2 then
				moving("Clapper", 0, 43, 0, function(_, elapsed)
					return rot(0, 0, math.sin(elapsed * 5) * 0.4 * math.exp(-elapsed * 1.4))
				end)
			end
			dot(brass, 0, 30, 0, 6)
			parent = group
			for _, j in { -1, 0, 1 } do
				st("F9F5FF", j * 15, 2, 0, 19, 9 - j % 2 * 4, 24, 0, 0, 12 * j)
			end
		end
	end
	return function(t, camera, toll)
		for _, motion in motions do
			if (camera - motion.pivot.Position).Magnitude < (if index >= 8 then 570 else 240) then
				motion.model:PivotTo(motion.pivot * motion.transform(t, toll))
			end
		end
	end
end
return build
