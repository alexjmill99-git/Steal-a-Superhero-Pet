-- Model artwork for S04–S08. Dimensions are staged world studs, with -Z forward.
local function parts(g)
	local function block(group, name, pos, size, paint, rotation, material)
		return g.block(name, pos, size, paint, { group = group, rotation = rotation, material = material })
	end
	local function brick(group, name, pos, size, paint, rotation)
		return g.brick(name, pos, size, paint, { group = group, rotation = rotation })
	end
	local function stud(group, name, pos, width, height, paint)
		return g.stud(name, pos, width, height, paint, { group = group })
	end
	return block, brick, stud
end

local function twins(layers, shape, x, y, w, h, color, radius)
	for _, left in { x, 1000 - x - w } do
		if shape == "round" then
			table.insert(layers, { shape, left, y, w, h, radius, color })
		else
			table.insert(layers, { shape, left, y, w, h, color })
		end
	end
end

local function mirroredPolygon(layers, points, color)
	table.insert(layers, { "poly", points, color })
	local right = table.clone(points)
	for i = 1, #right, 2 do
		right[i] = 1000 - right[i]
	end
	table.insert(layers, { "poly", right, color })
end

local function hare(g)
	local b, brick, stud = parts(g)
	local sand, oat, sienna, cream = "BC895D", "DBAB77", "925E43", "F4D8AB"
	local ink, slate, mint = "333340", "515D6D", "8CE6C9"
	brick("Body", "Rising saddle", { 0, 1.88, 0.35 }, { 2.02, 1.65, 2.62 }, sand, { -14, 0, 0 })
	b("Body", "Tapered chest", { 0, 2.15, -0.75 }, { 1.51, 1.68, 1.34 }, sand, { -17, 0, 0 })
	b("Body", "Belly bib", { 0, 1.96, -1.35 }, { 1.21, 1.10, 0.22 }, cream, { -17, 0, 0 })
	brick("Hips", "Paired haunch bridge", { 0, 1.48, 1.15 }, { 2.17, 1.49, 1.42 }, sienna)
	brick("Tail", "White tail flag", { 0, 1.96, 1.96 }, { 0.62, 0.51, 0.62 }, cream, { -22, 0, 0 })
	b("Tail", "Flag tip", { 0, 2.15, 2.19 }, { 0.40, 0.28, 0.30 }, oat, { -28, 0, 0 })
	brick("Head", "Square crown", { 0, 3.18, -0.95 }, { 2.23, 1.51, 1.85 }, oat)
	b("Head", "Front brow", { 0, 3.82, -1.80 }, { 1.92, 0.19, 0.27 }, sand)
	b("Head", "Muzzle cheek step", { 0, 2.82, -1.77 }, { 1.85, 0.54, 0.48 }, cream)
	b("Head", "Snout bridge", { 0, 2.80, -2.09 }, { 0.80, 0.40, 0.40 }, cream)
	b("Head", "Square saddle nose", { 0, 2.96, -2.30 }, { 0.31, 0.18, 0.09 }, ink)
	b("Head", "Lower split incisors", { 0, 2.60, -2.13 }, { 0.36, 0.19, 0.19 }, "FFF0D5")
	b("Head", "Incisor seam", { 0, 2.62, -2.23 }, { 0.025, 0.15, 0.025 }, "A78067")
	for _, side in { -1, 1 } do
		local suffix = side == -1 and "L" or "R"
		local ear, thigh, heel, fore = "Ear" .. suffix, "Haunch" .. suffix, "Hock" .. suffix, "Forefoot" .. suffix
		local lift = side == 1 and 0.34 or 0
		b(ear, "Low ear hinge", { side * 0.66, 4.00, -0.76 }, { 0.65, 0.68, 0.64 }, sienna, { 13, 0, -side * 10 })
		brick(ear, "Swept paddle ear", { side * 0.90, 4.78 + lift / 2, -0.52 }, { 0.74, 1.42 + lift, 0.47 }, oat, { 13, 0, -side * 13 })
		b(ear, "Paddle inner fur", { side * 0.93, 4.84 + lift / 2, -0.78 }, { 0.40, 1.10 + lift, 0.10 }, "B76B62", { 13, 0, -side * 13 })
		b(ear, "Distal ear seam", { side * 1.05, 5.40 + lift, -0.65 }, { 0.64, 0.20, 0.20 }, cream, { 13, 0, -side * 13 })
		brick(ear, "Dark stepped ear tip", { side * 1.14, 5.68 + lift, -0.24 }, { 0.56, 0.64, 0.44 }, ink, { 13, 0, -side * 13 })
		b(ear, "Paddle tip bevel", { side * 1.21, 6.02 + lift, -0.16 }, { 0.34, 0.17, 0.35 }, slate, { 13, 0, -side * 13 })
		brick(thigh, "Broad rear haunch", { side * 1.02, 1.48, 1.02 }, { 0.94, 1.61, 1.36 }, oat, { 15, 0, -side * 4 })
		local rearZ = 1.40 + side * 0.14
		b(heel, "Hock joint", { side * 1.13, 0.68, rearZ + 0.12 }, { 0.67, 0.93, 0.85 }, sienna)
		brick(heel, "Long slate heel guard", { side * 1.24, 0.27, rearZ - 0.14 }, { 0.80, 0.42, 1.72 }, slate, { 0, side * 9, 0 })
		b(heel, "Momentum piping", { side * 1.63, 0.29, rearZ - 0.17 }, { 0.10, 0.19, 1.23 }, mint, { 0, side * 9, 0 })
		b(heel, "Rear sole", { side * 1.24, 0.073, rearZ - 0.17 }, { 0.85, 0.146, 1.63 }, ink, { 0, side * 9, 0 })
		b(heel, "Pale rear toe", { side * 1.16, 0.27, rearZ - 1.04 }, { 0.53, 0.27, 0.36 }, cream, { 0, side * 9, 0 })
		for _, offset in { -0.70, -0.38, -0.06 } do
			stud(heel, "Mint heel stud", { side * 1.39, 0.515, rearZ + offset }, 0.145, 0.09, mint)
		end
		local frontZ = -1.07 + side * 0.18
		b(fore, "Slender foreleg", { side * 0.62, 0.90, frontZ }, { 0.44, 1.42, 0.45 }, sand, { -13, 0, 0 })
		brick(fore, "Splayed front paw", { side * 0.69, 0.17, frontZ - 0.22 }, { 0.60, 0.34, 0.76 }, cream, { 0, side * 12, 0 })
		for _, x in { -0.14, 0.14 } do
			b(fore, "Fore toe cap", { side * 0.69 + x, 0.13, frontZ - 0.64 }, { 0.15, 0.20, 0.15 }, oat)
		end
	end
	local face = {}
	mirroredPolygon(face, { 66, 450, 86, 270, 171, 187, 285, 224, 402, 365, 407, 495, 355, 621, 238, 673, 122, 611 }, "352C34")
	mirroredPolygon(face, { 102, 443, 118, 307, 195, 230, 271, 258, 367, 377, 371, 482, 326, 583, 229, 623, 145, 575 }, "FFF2CF")
	mirroredPolygon(face, { 172, 378, 221, 285, 272, 279, 332, 372, 333, 502, 278, 592, 215, 588, 177, 526 }, "58BDAA")
	mirroredPolygon(face, { 228, 364, 274, 326, 306, 382, 307, 486, 268, 550, 221, 494 }, "2A3341")
	twins(face, "round", 233, 357, 43, 68, "FFF3DB", 14)
	twins(face, "rect", 269, 484, 22, 28, "AFEFDD")
	mirroredPolygon(face, { 86, 238, 135, 164, 219, 120, 305, 156, 331, 204, 239, 182, 158, 188 }, "875543")
	twins(face, "round", 116, 677, 118, 41, "D9927C", 16)
	twins(face, "rect", 141, 725, 60, 20, "BF765F")
	g.face("Windrunner expression", { 0, 3.22, -1.888 }, { 2.16, 1.41 }, face, { group = "Head" })
	g.socket("CastOrigin", { 1.63, 0.31, 1.48 }, { group = "HockR" })
	g.socket("PortraitAim", { 0, 3.62, -1.58 }, { group = "Head" })
end

local function skunk(g)
	local b, brick, stud = parts(g)
	local ink, charcoal, ash, snow = "242531", "363441", "535263", "EAE6CF"
	local jade, lightJade = "4F9A83", "83C7A5"
	brick("Body", "Long charcoal rib cage", { 0, 1.39, 0.44 }, { 2.67, 2.07, 3.78 }, charcoal)
	b("Body", "Deep belly skirt", { 0, 0.90, 0.38 }, { 2.31, 1.15, 3.42 }, ink)
	b("Body", "Front shoulder step", { 0, 1.43, -1.05 }, { 2.48, 1.72, 1.12 }, ink)
	brick("Body", "Rear saddle", { 0, 1.55, 1.76 }, { 2.54, 1.78, 1.43 }, charcoal, { 8, 0, 0 })
	for _, s in { -1, 1 } do
		b("Body", "Forked back stripe", { s * 0.53, 2.48, 0.43 }, { 0.38, 0.17, 3.37 }, snow, { 0, -s * 8, 0 })
		for _, z in { -0.63, 0.07, 0.81, 1.45 } do
			stud("Body", "Dorsal fur stud", { s * 0.91, 2.48, z }, 0.23, 0.12, ash)
		end
	end
	brick("Head", "Low charcoal mask", { 0, 1.98, -1.61 }, { 2.58, 1.52, 1.72 }, ink)
	b("Head", "Overhanging brow", { 0, 2.68, -2.04 }, { 2.32, 0.25, 1.01 }, charcoal)
	b("Head", "Narrow head blaze", { 0, 2.81, -1.62 }, { 0.42, 0.12, 1.65 }, snow)
	b("Head", "Pale muzzle", { 0, 1.59, -2.53 }, { 1.06, 0.41, 0.56 }, "CFBFB7")
	b("Head", "Soft muzzle tip", { 0, 1.60, -2.82 }, { 0.69, 0.23, 0.26 }, "A59BA6")
	b("Head", "Burgundy nose", { 0, 1.75, -2.95 }, { 0.30, 0.18, 0.13 }, "503943")
	b("Head", "Wry mouth seam", { 0.05, 1.50, -2.96 }, { 0.44, 0.045, 0.035 }, "583B50", { 0, 0, 6 })
	b("Head", "Raised mouth corner", { 0.29, 1.55, -2.96 }, { 0.13, 0.039, 0.035 }, "583B50", { 0, 0, 28 })
	brick("TailBase", "Tail rising from rump", { 0, 2.37, 2.37 }, { 1.31, 1.42, 1.22 }, ink, { 19, 0, 0 })
	brick("TailBase", "Tail fan heel", { 0, 3.12, 2.75 }, { 1.62, 1.37, 1.07 }, charcoal, { 19, 0, 0 })
	for _, s in { -1, 1 } do
		local suffix = s == -1 and "L" or "R"
		local tail = "TailFan" .. suffix
		brick("Head", "Round stepped ear", { s * 1.06, 2.73, -1.58 }, { 0.61, 0.58, 0.53 }, charcoal, { 0, 0, s * -15 })
		b("Head", "Ear pink inset", { s * 1.10, 2.77, -1.86 }, { 0.32, 0.34, 0.075 }, "AA7587", { 0, 0, s * -15 })
		b("Head", "Side whisker planes", { s * 1.15, 1.62, -2.10 }, { 0.33, 0.49, 0.67 }, charcoal, { 0, s * 12, 0 })
		brick(tail, "Fork lower step", { s * 0.65, 3.77, 2.92 }, { 1.28, 1.39, 1.06 }, ink, { 10, -s * 8, -s * 22 })
		brick(tail, "Fork upper step", { s * 1.04, 4.43, 3.00 }, { 1.23, 1.42, 0.94 }, charcoal, { 10, -s * 8, -s * 25 })
		b(tail, "Ivory outside stripe", { s * 1.25, 4.36, 3.49 }, { 0.50, 1.32, 0.16 }, snow, { 6, -s * 8, -s * 25 })
		b(tail, "Ivory front stripe", { s * 1.00, 4.26, 2.46 }, { 0.37, 1.20, 0.15 }, snow, { 6, -s * 8, -s * 25 })
		brick(tail, "Jade outlet tips", { s * 1.32, 5.12, 3.02 }, { 0.91, 0.55, 0.77 }, jade, { 6, -s * 8, -s * 25 })
		b(tail, "Vapor lobe cap", { s * 1.45, 5.38, 3.00 }, { 0.58, 0.25, 0.62 }, lightJade, { 6, -s * 8, -s * 25 })
		for i, z in { -1.03 + s * 0.10, 1.36 - s * 0.08 } do
			local leg = (i == 1 and "Forefoot" or "Hindfoot") .. suffix
			b(leg, "Short skunk leg", { s * 0.98, 0.60, z }, { 0.60, 1.07, 0.69 }, ink)
			brick(leg, "Flat walking paw", { s * 1.03, 0.18, z - 0.23 }, { 0.77, 0.36, 0.99 }, charcoal, { 0, s * 6, 0 })
			for _, x in { -0.20, 0, 0.20 } do
				b(leg, "Small pale claw", { s * 1.03 + x, 0.12, z - 0.75 }, { 0.12, 0.16, 0.17 }, snow)
			end
		end
	end
	local face = {
		{ "poly", { 386, 5, 614, 5, 567, 223, 550, 457, 507, 586, 459, 457, 446, 223 }, "EEE5D6" },
		{ "poly", { 444, 5, 557, 5, 542, 222, 525, 366, 494, 410, 479, 269 }, "FFF1DA" },
		{ "poly", { 93, 311, 167, 242, 270, 236, 391, 331, 399, 451, 362, 568, 258, 599, 148, 567, 98, 488 }, "161720" },
		{ "poly", { 594, 376, 664, 286, 755, 255, 855, 277, 917, 336, 907, 461, 857, 558, 755, 592, 651, 566 }, "15161E" },
		{ "poly", { 117, 338, 182, 282, 268, 285, 369, 354, 374, 442, 342, 533, 249, 566, 167, 538, 125, 475 }, "ECE2DA" },
		{ "poly", { 618, 383, 674, 324, 755, 304, 842, 320, 889, 360, 883, 453, 842, 529, 751, 564, 671, 535 }, "ECE2DA" },
		{ "round", 201, 318, 128, 229, 53, "C99AAE" },
		{ "round", 696, 331, 130, 218, 52, "C99AAE" },
		{ "round", 237, 332, 60, 189, 28, "342531" },
		{ "round", 729, 343, 60, 184, 28, "342531" },
		{ "round", 237, 353, 37, 47, 12, "FFF2E0" },
		{ "round", 730, 365, 37, 47, 12, "FFF2E0" },
		{ "poly", { 98, 322, 173, 238, 282, 243, 361, 295, 291, 298, 194, 273 }, "6E6276" },
		{ "poly", { 622, 321, 684, 240, 788, 206, 870, 224, 913, 280, 839, 259, 752, 267 }, "6E6276" },
		{ "round", 144, 610, 122, 38, 16, "A76280" },
		{ "round", 750, 599, 122, 38, 16, "A76280" },
		{ "poly", { 328, 684, 423, 721, 507, 733, 598, 713, 663, 665, 653, 720, 575, 766, 475, 781, 379, 752 }, "866679" },
	}
	g.face("Mistcloak's crooked smile", { 0, 1.99, -2.478 }, { 2.46, 1.42 }, face, { group = "Head" })
	g.socket("CastOrigin", { 0, 5.34, 2.59 }, { group = "TailBase" })
	g.socket("VaporOutletL", { -1.45, 5.42, 2.64 }, { group = "TailFanL" })
	g.socket("VaporOutletR", { 1.45, 5.42, 2.64 }, { group = "TailFanR" })
	g.socket("PortraitAim", { 0, 2.80, -2.45 }, { group = "Head" })
end

local function fennec(g)
	local b, brick, stud = parts(g)
	local fawn, pale, ermine, cocoa = "C38A55", "E3AD76", "F5DEC2", "664135"
	local copper, paleCopper, steelBlue, cool = "B36949", "F0AE77", "597C91", "93C9D4"
	brick("Body", "Small oval flank", { 0, 1.68, 0.38 }, { 1.91, 1.63, 2.90 }, fawn)
	b("Body", "Slender belly", { 0, 1.29, 0.16 }, { 1.50, 1.01, 2.51 }, pale)
	b("Neck", "Upward neck", { 0, 2.00, -0.94 }, { 1.40, 1.48, 1.06 }, fawn, { -14, 0, 0 })
	brick("Neck", "Three-tier collar", { 0, 2.02, -1.28 }, { 1.56, 0.65, 0.57 }, ermine, { -14, 0, 0 })
	b("Neck", "Tapered throat", { 0, 1.64, -1.37 }, { 1.02, 0.49, 0.26 }, ermine, { -14, 0, 0 })
	brick("Head", "Fox head", { 0, 2.99, -0.91 }, { 2.27, 1.46, 1.73 }, pale)
	b("Head", "Forehead fur slab", { 0, 3.59, -1.44 }, { 1.90, 0.30, 0.59 }, fawn)
	b("Head", "Pointed muzzle bridge", { 0, 2.57, -1.79 }, { 1.31, 0.52, 0.79 }, ermine)
	b("Head", "Square pale snout", { 0, 2.43, -2.17 }, { 0.69, 0.32, 0.41 }, ermine)
	b("Head", "Small velvet nose", { 0, 2.55, -2.40 }, { 0.27, 0.145, 0.08 }, "3C292A")
	b("Head", "Fox mouth seam", { 0.09, 2.31, -2.37 }, { 0.31, 0.050, 0.052 }, cocoa, { 0, 0, 7 })
	brick("TailBase", "Raised narrow brush root", { -0.13, 1.57, 1.89 }, { 0.74, 0.69, 0.99 }, fawn, { -18, -10, 0 })
	brick("TailBrush", "Tapered fennec brush", { -0.38, 1.63, 2.56 }, { 0.81, 0.67, 1.17 }, pale, { 5, -22, 0 })
	b("TailBrush", "Cocoa brush step", { -0.71, 1.51, 3.12 }, { 0.60, 0.48, 0.56 }, cocoa, { 11, -27, 0 })
	b("TailBrush", "Dark brush tip", { -0.90, 1.44, 3.33 }, { 0.35, 0.31, 0.37 }, "41313B", { 11, -27, 0 })
	for _, s in { -1, 1 } do
		local suffix = s == -1 and "L" or "R"
		local ear = "TuningEar" .. suffix
		brick(ear, "Wide pivot under ear", { s * 0.94, 3.73, -0.72 }, { 0.80, 0.70, 0.78 }, copper, { 0, 0, -s * 21 })
		b(ear, "Kite lower ear", { s * 1.16, 4.24, -0.72 }, { 1.43, 0.98, 0.53 }, fawn, { 0, -s * 12, -s * 18 })
		b(ear, "Kite broad lip", { s * 1.44, 4.88, -0.72 }, { 1.54, 0.89, 0.42 }, pale, { 0, -s * 12, -s * 18 })
		b(ear, "Soft blue ear interior", { s * 1.48, 4.89, -1.00 }, { 1.02, 1.07, 0.13 }, steelBlue, { 0, -s * 12, -s * 18 })
		b(ear, "Notched fork base outline", { s * 1.39, 4.69, -1.13 }, { 1.14, 0.28, 0.17 }, copper, { 0, -s * 12, -s * 18 })
		b(ear, "Long outside tuning tine", { s * 1.98, 5.43, -0.89 }, { 0.37, 1.46, 0.50 }, copper, { 0, -s * 12, -s * 21 }, "Metal")
		b(ear, "Short inside tuning tine", { s * 1.30, 5.63, -1.02 }, { 0.35, 1.13, 0.47 }, copper, { 0, -s * 12, -s * 21 }, "Metal")
		b(ear, "Tall copper tine tip", { s * 2.23, 6.13, -0.90 }, { 0.37, 0.24, 0.44 }, paleCopper, { 0, -s * 12, -s * 21 }, "Metal")
		b(ear, "Inner tip inset", { s * 1.50, 6.20, -1.09 }, { 0.22, 0.20, 0.30 }, cool, { 0, -s * 12, -s * 21 })
		b(ear, "Resonator bead", { s * 1.64, 5.43, -1.13 }, { 0.25, 0.24, 0.27 }, cool, { 0, 0, 28 })
		stud(ear, "Copper hinge pin", { s * 1.11, 4.08, -0.91 }, 0.22, 0.14, paleCopper)
		b("Head", "Long pale cheek", { s * 0.98, 2.73, -1.49 }, { 0.39, 0.52, 0.62 }, ermine, { 0, s * 12, s * 11 })
		for i, z in { -0.86 - s * 0.11, 1.19 + s * 0.10 } do
			local leg = (i == 1 and "Foreleg" or "Hindleg") .. suffix
			b(leg, "Pale slender leg", { s * 0.65, 0.88, z }, { 0.45, 1.55, 0.47 }, pale, { i == 1 and -4 or 15, 0, 0 })
			b(leg, "Cocoa stocking", { s * 0.66, 0.43, z - 0.03 }, { 0.44, 0.60, 0.48 }, cocoa)
			brick(leg, "Pointing cocoa paw", { s * 0.69, 0.15, z - 0.21 }, { 0.58, 0.30, 0.69 }, cocoa, { 0, s * 7, 0 })
			for _, x in { -0.11, 0.11 } do
				b(leg, "Fox toe", { s * 0.69 + x, 0.105, z - 0.59 }, { 0.12, 0.13, 0.16 }, pale)
			end
		end
	end
	local face = {}
	mirroredPolygon(face, { 63, 414, 126, 312, 222, 285, 315, 324, 415, 436, 385, 521, 306, 577, 193, 566, 103, 493 }, "59373A")
	mirroredPolygon(face, { 102, 416, 152, 345, 225, 325, 302, 357, 376, 441, 350, 492, 287, 541, 204, 527, 140, 483 }, "FFF0DA")
	mirroredPolygon(face, { 179, 356, 239, 340, 296, 370, 314, 413, 297, 492, 258, 540, 196, 515, 164, 460 }, "70A8CD")
	twins(face, "round", 224, 366, 61, 156, "2A2735", 25)
	twins(face, "round", 222, 373, 42, 41, "FFFAE7", 10)
	twins(face, "rect", 260, 482, 18, 20, "C8F4EC")
	mirroredPolygon(face, { 88, 279, 183, 216, 262, 221, 363, 287, 281, 269, 192, 264 }, "8B574D")
	mirroredPolygon(face, { 124, 573, 210, 585, 298, 636, 172, 631 }, "CD806E")
	twins(face, "rect", 102, 642, 56, 28, "F7D8B5")
	table.insert(face, { "poly", { 480, 182, 523, 182, 548, 215, 504, 263, 455, 215 }, "F6D9B3" })
	g.face("Alert tuning fox expression", { 0, 3.00, -1.790 }, { 2.18, 1.39 }, face, { group = "Head" })
	g.socket("CastOrigin", { 0, 5.80, -1.06 }, { group = "Head" })
	g.socket("TuningTipL", { -2.23, 6.29, -1.11 }, { group = "TuningEarL" })
	g.socket("TuningTipR", { 2.23, 6.29, -1.11 }, { group = "TuningEarR" })
	g.socket("PortraitAim", { 0, 3.73, -1.66 }, { group = "Head" })
end

local function gecko(g)
	local b, brick, stud = parts(g)
	local olive, oliveLit, moss = "587255", "829868", "3B5548"
	local teal, mint, chalk, saffron = "35938C", "72C8A9", "D9D9AB", "DAA049"
	brick("Body", "Low plated gecko trunk", { 0, 1.20, 0.24 }, { 2.87, 1.41, 4.21 }, olive)
	brick("Body", "Spinal terrace", { 0, 1.86, 0.42 }, { 2.13, 0.45, 3.86 }, oliveLit)
	b("Body", "Pale belly keel", { 0, 0.70, -0.03 }, { 2.35, 0.46, 3.77 }, "A9A478")
	brick("Head", "Wide low gecko head", { 0, 1.68, -1.95 }, { 3.53, 1.55, 1.87 }, olive)
	b("Head", "Saddle crown step", { 0, 2.44, -1.76 }, { 2.62, 0.45, 1.71 }, oliveLit)
	b("Head", "Broad jaw slab", { 0, 1.02, -2.16 }, { 3.17, 0.41, 1.70 }, "A49C70")
	b("Head", "Angled chin point", { 0, 0.96, -3.02 }, { 2.48, 0.27, 0.37 }, chalk)
	b("Head", "Dry nose scale", { 0, 1.27, -2.95 }, { 1.07, 0.26, 0.32 }, moss)
	for _, s in { -1, 1 } do
		local suffix = s == -1 and "L" or "R"
		brick("Head", "Eye turret", { s * 1.34, 2.22, -2.08 }, { 0.81, 0.65, 0.97 }, oliveLit, { 0, s * 12, s * -8 })
		b("Head", "Stepped jaw frill", { s * 1.77, 1.31, -2.15 }, { 0.24, 0.44, 1.10 }, moss, { 0, s * 12, 0 })
		for j, z in { -1.18, -0.46, 0.28, 1.03, 1.70 } do
			stud("Body", "Mottled dorsal scale", { s * (0.54 + 0.13 * (j % 2)), 2.14, z }, 0.23, 0.11, j % 2 == 0 and saffron or chalk)
		end
		for _, z in { -0.72, 0.09, 0.91, 1.65 } do
			b("Body", "Square flank scale", { s * 1.43, 1.43, z }, { 0.20, 0.26, 0.31 }, moss, { 0, s * 12, 0 })
		end
		for i, z in { -1.20 + s * 0.10, 1.40 + s * 0.12 } do
			local limb = (i == 1 and "Forelimb" or "Hindlimb") .. suffix
			local hand = (i == 1 and "Forepad" or "Hindpad") .. suffix
			local height = s == 1 and i == 1 and 0.60 or 0.23
			local handZ = z + (i == 1 and -0.59 or 0.24)
			b(limb, "Side-set shoulder", { s * 1.50, 1.18, z }, { 0.77, 0.71, 0.88 }, oliveLit, { 0, s * 18, 0 })
			b(limb, "Splayed thigh or forearm", { s * 2.04, 0.81, z + 0.04 }, { 1.14, 0.52, 0.54 }, olive, { 0, s * (i == 1 and -16 or 24), -s * 14 })
			b(hand, "Wrist bend", { s * 2.46, 0.53 + height * 0.5, z - 0.16 }, { 0.62, 0.41, 0.62 }, moss, { 0, s * 15, 0 })
			brick(hand, "Broad palm", { s * 2.67, height, handZ }, { 0.71, 0.33, 0.72 }, oliveLit, { 0, s * 19, 0 })
			for toe = -1, 1 do
				local tx = s * (2.80 + toe * 0.30)
				local tz = handZ - 0.45 + math.abs(toe) * 0.14
				b(hand, "Jointed toe", { tx, height - 0.02, tz + 0.19 }, { 0.18, 0.20, 0.50 }, olive, { 0, s * (12 - toe * 19), 0 })
				b(hand, "Chalk-edged climbing pad", { tx, height - 0.01, tz - 0.10 }, { 0.29, 0.20, 0.30 }, chalk, { 0, s * (12 - toe * 19), 0 })
				b(hand, "Teal transfer print", { tx, height + 0.12, tz - 0.10 }, { 0.22, 0.10, 0.23 }, teal, { 0, s * (12 - toe * 19), 0 })
				stud(hand, "Fine toe gripper", { tx, height + 0.20, tz - 0.10 }, 0.115, 0.07, mint)
			end
		end
	end
	local tail = {
		{ 0.10, 1.28, 2.58, 1.52, 0.81, 1.30, 11 },
		{ 0.59, 1.19, 3.33, 1.10, 0.68, 1.40, 41 },
		{ 0.78, 1.09, 4.25, 0.80, 0.62, 1.45, -32 },
		{ 0.46, 1.00, 5.15, 0.56, 0.47, 1.45, -13 },
		{ 0.42, 1.10, 6.07, 0.37, 0.35, 1.04, 12 },
		{ 0.57, 1.29, 6.59, 0.23, 0.24, 0.60, 19 },
	}
	for i, q in tail do
		local x, y, z, width, h, length, yaw = table.unpack(q)
		local group = "Tail" .. i
		brick(group, "Articulated zigzag tail segment", { x, y, z }, { width, h, length }, i % 2 == 0 and moss or olive, { 0, yaw, 0 })
		b(group, "Saffron chevron segment", { x, y + h / 2 + 0.04, z }, { width * 0.86, 0.10, 0.25 }, saffron, { 0, yaw + (i % 2 == 0 and 17 or -17), 0 })
	end
	local face = {}
	mirroredPolygon(face, { 44, 362, 93, 216, 213, 174, 318, 231, 400, 384, 394, 531, 322, 635, 208, 644, 83, 561 }, "27372B")
	mirroredPolygon(face, { 67, 362, 113, 251, 211, 213, 294, 258, 366, 389, 354, 526, 287, 594, 199, 603, 100, 536 }, "DC9B45")
	mirroredPolygon(face, { 118, 347, 178, 258, 229, 252, 295, 312, 328, 396, 302, 515, 251, 579, 160, 552, 122, 488 }, "F9C66C")
	mirroredPolygon(face, { 217, 253, 239, 331, 246, 415, 222, 541, 205, 572, 188, 507, 193, 416 }, "282834")
	twins(face, "round", 155, 325, 65, 60, "FFF2CD", 17)
	twins(face, "rect", 265, 498, 37, 32, "FEDE8B")
	mirroredPolygon(face, { 53, 306, 102, 207, 174, 178, 258, 177, 336, 240, 364, 281, 253, 226, 165, 226, 109, 252 }, "8C9F6A")
	for _, mark in { { 66, 665 }, { 108, 702 }, { 162, 676 }, { 226, 711 } } do
		twins(face, "round", mark[1], mark[2], 37, 25, chalk, 8)
	end
	table.insert(face, { "poly", { 183, 768, 323, 813, 520, 824, 701, 803, 826, 758, 792, 813, 650, 858, 486, 876, 314, 855 }, "364C3A" })
	g.face("Gecko golden slit-eye expression", { 0, 1.68, -2.896 }, { 3.45, 1.52 }, face, { group = "Head" })
	g.socket("CastOrigin", { 2.81, 0.76, -2.37 }, { group = "ForepadR" })
	g.socket("TransferPadL", { -2.79, 0.39, -2.54 }, { group = "ForepadL" })
	g.socket("PortraitAim", { 0, 1.85, -2.85 }, { group = "Head" })
end

local function badger(g)
	local b, brick, stud = parts(g)
	local ink, graphite, ash, ivory = "262834", "3A3C48", "535867", "E8DFC9"
	local steel, trim, brass = "75818D", "414B59", "CF9653"
	brick("Body", "Front-heavy rib wedge", { 0, 1.58, 0.38 }, { 3.13, 2.09, 3.45 }, graphite)
	brick("Body", "Stepped spine", { 0, 2.58, 0.15 }, { 2.72, 0.70, 2.70 }, ash)
	b("Body", "Tapered rump", { 0, 1.47, 1.95 }, { 2.66, 1.96, 1.35 }, graphite, { 8, 0, 0 })
	b("Body", "Dark underskirt", { 0, 0.96, 0.39 }, { 2.96, 0.71, 3.57 }, ink)
	brick("Tail", "Short badger tail", { 0, 1.49, 2.78 }, { 0.76, 0.60, 0.81 }, ash, { -25, 0, 0 })
	b("Tail", "Blunt tail tip", { 0, 1.60, 3.22 }, { 0.53, 0.36, 0.36 }, graphite, { -25, 0, 0 })
	brick("Head", "Short strong head", { 0, 2.13, -1.34 }, { 2.71, 1.52, 1.62 }, graphite)
	b("Head", "Pale wedge forehead", { 0, 2.85, -1.61 }, { 2.00, 0.38, 1.31 }, ivory, { -5, 0, 0 })
	b("Head", "Broad muzzle step", { 0, 1.70, -2.14 }, { 1.85, 0.64, 0.81 }, ivory)
	b("Head", "Forward badger snout", { 0, 1.60, -2.61 }, { 1.24, 0.44, 0.54 }, "BFB3A1")
	b("Head", "Hammer-black nose", { 0, 1.71, -2.92 }, { 0.61, 0.25, 0.14 }, "232430")
	b("Head", "Plaintive mouth line", { 0.08, 1.429, -2.865 }, { 0.55, 0.046, 0.085 }, graphite, { 0, 0, -6 })
	for _, s in { -1, 1 } do
		local suffix = s == -1 and "L" or "R"
		local shell, paw = "ShoulderShell" .. suffix, "Foreplate" .. suffix
		b("Head", "Squat dark ear", { s * 1.13, 2.83, -1.04 }, { 0.62, 0.62, 0.59 }, ink, { 0, 0, -s * 14 })
		b("Head", "Pale ear fringe", { s * 1.17, 2.94, -1.36 }, { 0.36, 0.38, 0.095 }, "B7A799", { 0, 0, -s * 14 })
		b("Head", "Dark cheek stripe continuation", { s * 1.26, 2.28, -1.85 }, { 0.34, 0.66, 0.63 }, ink, { 0, s * 16, 0 })
		b(shell, "Heavy shoulder strap", { s * 1.60, 2.14, -0.38 }, { 0.44, 1.29, 1.76 }, trim, { 0, 0, s * 9 })
		brick(shell, "Riveted pewter pauldron", { s * 1.70, 2.67, -0.44 }, { 1.21, 0.70, 1.95 }, steel, { 7, s * 9, -s * 19 })
		b(shell, "Outer shoulder second leaf", { s * 2.06, 2.36, -0.34 }, { 0.86, 0.66, 1.57 }, trim, { 6, s * 9, -s * 31 }, "Metal")
		b(shell, "Armor rolled rim", { s * 2.43, 2.32, -0.31 }, { 0.21, 0.30, 1.49 }, steel, { 6, s * 9, -s * 31 }, "Metal")
		b(shell, "Brass leading band", { s * 1.79, 2.73, -1.44 }, { 1.09, 0.24, 0.17 }, brass, { 7, s * 9, -s * 19 }, "Metal")
		for _, z in { -1.04, -0.49, 0.08 } do
			stud(shell, "Recoil rivet", { s * 1.68, 3.02 + (z + 0.49) * 0.12, z }, 0.23, 0.14, brass)
		end
		local z = -1.15 + s * 0.18
		b(paw, "Burly arm under the plate", { s * 1.20, 0.95, z }, { 0.89, 1.56, 0.94 }, graphite)
		b(paw, "Stacked forearm guard", { s * 1.31, 0.66, z - 0.40 }, { 1.08, 0.99, 0.47 }, trim, { -11, 0, 0 }, "Metal")
		brick(paw, "Riveted impact pad", { s * 1.37, 0.33, z - 0.55 }, { 1.11, 0.53, 1.14 }, steel)
		for _, dx in { -0.31, 0, 0.31 } do
			stud(paw, "Rivet on impact pad", { s * 1.37 + dx, 0.61, z - 0.63 }, 0.17, 0.10, brass)
			b(paw, "Ivory digging claw", { s * 1.37 + dx, 0.17, z - 1.26 }, { 0.19, 0.25, 0.41 }, ivory, { -11, 0, 0 })
		end
		local rear = "Hindleg" .. suffix
		b(rear, "Smaller rear support", { s * 0.97, 0.70, 1.64 - s * 0.15 }, { 0.63, 1.24, 0.79 }, ink)
		brick(rear, "Small back foot", { s * 1.00, 0.16, 1.46 - s * 0.15 }, { 0.77, 0.32, 0.92 }, graphite)
		for _, dx in { -0.19, 0.19 } do
			b(rear, "Rear claw", { s * 1.00 + dx, 0.12, 0.97 - s * 0.15 }, { 0.15, 0.18, 0.23 }, ivory)
		end
	end
	local face = {
		{ "poly", { 14, 68, 211, 34, 486, 136, 742, 35, 984, 49, 1000, 435, 887, 771, 695, 895, 327, 895, 104, 761, 0, 500 }, "E8DFC9" },
		{ "poly", { 412, 100, 515, 138, 599, 107, 557, 389, 536, 570, 490, 620, 447, 564, 438, 391 }, "FBEDD4" },
	}
	mirroredPolygon(face, { 5, 140, 117, 85, 243, 147, 345, 284, 429, 526, 376, 655, 237, 668, 127, 581, 42, 384 }, "262633")
	mirroredPolygon(face, { 65, 198, 158, 158, 238, 188, 331, 305, 378, 412, 300, 361, 190, 275, 102, 252 }, "494757")
	mirroredPolygon(face, { 107, 354, 196, 342, 278, 377, 370, 466, 342, 530, 252, 537, 172, 479 }, "151722")
	mirroredPolygon(face, { 148, 371, 209, 369, 283, 409, 340, 471, 308, 499, 246, 505, 190, 458 }, "F8DAB0")
	mirroredPolygon(face, { 214, 376, 266, 394, 302, 434, 287, 488, 253, 503, 213, 472, 197, 424 }, "D48B43")
	twins(face, "round", 224, 404, 50, 81, "302733", 16)
	twins(face, "rect", 227, 413, 24, 20, "FFF3D0")
	twins(face, "rect", 261, 462, 13, 15, "E7AA66")
	mirroredPolygon(face, { 125, 300, 185, 277, 274, 317, 365, 399, 367, 431, 254, 371, 176, 346, 133, 349 }, "777181")
	mirroredPolygon(face, { 131, 672, 222, 700, 290, 692, 241, 729, 163, 721 }, "BB927C")
	g.face("Badger braced expression", { 0, 2.13, -2.167 }, { 2.63, 1.46 }, face, { group = "Head" })
	g.socket("CastOrigin", { 1.37, 0.65, -2.25 }, { group = "ForeplateR" })
	g.socket("ShoulderRecoilL", { -1.72, 2.91, -1.46 }, { group = "ShoulderShellL" })
	g.socket("ShoulderRecoilR", { 1.72, 2.91, -1.46 }, { group = "ShoulderShellR" })
	g.socket("PortraitAim", { 0, 2.41, -2.37 }, { group = "Head" })
end

return function(api)
	api.pet("S04", hare)
	api.pet("S05", skunk)
	api.pet("S06", fennec)
	api.pet("S07", gecko)
	api.pet("S08", badger)
end
