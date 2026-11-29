-- Oversized neutral-pose studies for S09–S13. All dimensions are in studs.
local function frostveil(g)
	local shadow, blue, coat, ice, cream = "374C65", "597895", "88A9C5", "BCEAFF", "F6F0DF"
	g.brick("Long torso", { 0, 2.38, 0.25 }, { 2.55, 1.73, 3.34 }, blue, { group = "Body" })
	g.brick("Raised winter back", { 0, 3.09, 0.33 }, { 2.17, 0.53, 2.64 }, coat, { group = "Body" })
	g.block("Soft underside", { 0, 1.68, 0.10 }, { 1.81, 0.44, 2.66 }, cream, { group = "Body" })
	g.brick("Neck", { 0, 3.13, -1.20 }, { 1.67, 1.83, 1.38 }, blue, { rotation = { -15, 0, 0 }, group = "Body" })
	g.brick("Ivory throat", { 0, 3.06, -1.91 }, { 1.34, 1.59, 0.49 }, cream, { rotation = { -17, 0, 0 }, group = "Body" })
	g.brick("Head", { 0, 4.24, -1.81 }, { 2.22, 1.28, 1.61 }, coat, { group = "Head" })
	g.brick("Upper jaw", { 0, 3.86, -2.61 }, { 1.43, 0.44, 1.24 }, cream, { group = "Head", studs = false })
	g.block("Lower jaw", { 0, 3.60, -2.60 }, { 0.90, 0.22, 0.89 }, shadow, { group = "Head" })
	g.block("Black nose", { 0, 3.96, -3.24 }, { 0.53, 0.28, 0.20 }, "1A2A3F", { group = "Head" })
	for _, s in { -1, 1 } do
		local side = if s == -1 then "L" else "R"
		local ear = "Ear" .. side
		g.brick(
			"Outer ear",
			{ 0.75 * s, 5.14, -1.58 },
			{ 0.64, 1.28, 0.54 },
			shadow,
			{ rotation = { -7, 0, -s * 22 }, group = ear }
		)
		g.brick(
			"Tall ear taper",
			{ 0.94 * s, 5.66, -1.57 },
			{ 0.41, 0.59, 0.47 },
			coat,
			{ rotation = { -7, 0, -s * 22 }, group = ear }
		)
		g.block(
			"Frosted ear tip",
			{ 1.04 * s, 5.92, -1.56 },
			{ 0.24, 0.31, 0.36 },
			ice,
			{ rotation = { -7, 0, -s * 22 }, group = ear }
		)
		g.block(
			"White inner ear",
			{ 0.77 * s, 5.14, -1.88 },
			{ 0.34, 0.82, 0.10 },
			cream,
			{ rotation = { -7, 0, -s * 22 }, group = ear }
		)
		for i = 0, 2 do
			g.brick(
				"Pointed ruff tuft",
				{ (0.84 + 0.14 * i) * s, 3.68 - 0.22 * i, -1.65 + 0.31 * i },
				{ 0.48, 0.26, 0.80 },
				if i < 2 then cream else coat,
				{
					rotation = { 12, -s * (21 + 5 * i), -s * 18 },
					group = "Body",
				}
			)
		end
		for _, leg in { { "Fore", 0.85, -0.99, 2.01 }, { "Hind", 0.96, 1.33, 1.86 } } do
			local group = leg[1] .. side
			local x, z, y = leg[2] * s, leg[3], leg[4]
			g.brick(
				"Shoulder or haunch",
				{ x, y, z },
				{ 0.76, 1.13, 0.85 },
				coat,
				{ rotation = { if leg[1] == "Fore" then -10 else 25, 0, 0 }, group = group }
			)
			g.brick("Dark shank", { x, 0.91, z + 0.18 }, { 0.54, 1.14, 0.56 }, shadow, { rotation = { -7, 0, 0 }, group = group })
			g.brick("White paw", { x, 0.25, z - 0.01 }, { 0.70, 0.50, 0.94 }, cream, { group = group })
			for toe = -1, 1 do
				g.block(
					"Paw digit",
					{ x + toe * 0.18, 0.18, z - 0.46 },
					{ 0.16, 0.28, 0.19 },
					if toe == 0 then "FFF9EF" else cream,
					{ group = group }
				)
			end
		end
	end
	local brush = {
		{ { 0.06, 2.66, 1.87 }, { 1.05, 0.93, 1.10 }, blue, { -13, 10, 0 } },
		{ { 0.24, 2.30, 2.60 }, { 1.59, 1.14, 1.35 }, blue, { -20, 14, 0 } },
		{ { 0.60, 1.82, 3.54 }, { 1.96, 1.38, 1.59 }, coat, { -22, 22, 0 } },
		{ { 0.95, 1.28, 4.35 }, { 1.68, 1.11, 1.28 }, cream, { -15, 25, 0 } },
		{ { 1.24, 1.05, 4.89 }, { 1.07, 0.76, 0.76 }, cream, { -15, 27, 0 } },
		{ { 1.48, 0.94, 5.17 }, { 0.57, 0.48, 0.48 }, ice, { -15, 28, 0 } },
	}
	for index, tuft in brush do
		g.brick("Brush tier " .. index, tuft[1], tuft[2], tuft[3], { rotation = tuft[4], group = "Brush" .. math.ceil(index / 2) })
	end
	for i = -1, 1 do
		g.block(
			"Brush frost streak",
			{ 0.60 + i * 0.40, 2.38, 3.72 + i * 0.15 },
			{ 0.16, 0.11, 0.88 },
			ice,
			{ rotation = { -22, 22, 0 }, group = "Brush2" }
		)
	end
	g.face("Frostveil frost-mask", { 0, 4.34, -2.625 }, { 2.15, 1.06 }, {
		{ "poly", { 15, 400, 145, 286, 273, 165, 382, 239, 455, 363, 400, 608, 290, 742, 158, 700, 30, 785, 83, 626 }, cream },
		{ "poly", { 985, 400, 855, 286, 727, 165, 618, 239, 545, 363, 600, 608, 710, 742, 842, 700, 970, 785, 917, 626 }, cream },
		{ "poly", { 111, 348, 211, 322, 414, 383, 451, 521, 373, 709, 256, 721, 157, 593 }, "13243A" },
		{ "poly", { 889, 348, 789, 322, 586, 383, 549, 521, 627, 709, 744, 721, 843, 593 }, "13243A" },
		{ "poly", { 164, 404, 232, 391, 391, 451, 402, 561, 338, 651, 247, 648, 181, 555 }, "DAFBFF" },
		{ "poly", { 836, 404, 768, 391, 609, 451, 598, 561, 662, 651, 753, 648, 819, 555 }, "DAFBFF" },
		{ "ellipse", 243, 405, 119, 252, "4AD9EF" },
		{ "ellipse", 638, 405, 119, 252, "4AD9EF" },
		{ "ellipse", 270, 422, 58, 216, "101D36" },
		{ "ellipse", 672, 422, 58, 216, "101D36" },
		{ "ellipse", 275, 445, 24, 59, "FFFFFF" },
		{ "ellipse", 681, 445, 24, 59, "FFFFFF" },
		{ "poly", { 483, 110, 500, 49, 523, 110, 501, 189 }, ice },
		{ "poly", { 98, 706, 179, 749, 125, 801, 67, 784 }, ice },
		{ "poly", { 902, 706, 821, 749, 875, 801, 933, 784 }, ice },
	}, { group = "Head" })
	g.socket("CastOrigin", { 0, 3.91, -3.38 }, { group = "Head" })
	g.socket("PortraitAim", { 0, 4.38, -2.64 }, { group = "Head" })
end

local function voltquill(g)
	local dark, hide, umber, graphite, plate, band, tip = "2D222C", "4F3438", "69464A", "414158", "63677F", "FFF0B7", "ECAF32"
	g.brick("Barrel body", { 0, 2.07, 0.27 }, { 3.44, 2.58, 3.80 }, hide, { group = "Body" })
	g.brick("Rounded shoulder core", { 0, 2.63, -0.81 }, { 2.91, 1.55, 1.97 }, umber, { group = "Body" })
	g.brick("Low brow", { 0, 2.58, -1.65 }, { 2.37, 1.34, 1.46 }, umber, { group = "Head" })
	g.brick(
		"Wedge muzzle",
		{ 0, 2.18, -2.28 },
		{ 1.66, 0.78, 1.22 },
		hide,
		{ rotation = { -8, 0, 0 }, studs = false, group = "Head" }
	)
	g.block("Dark little snout", { 0, 2.26, -2.93 }, { 0.64, 0.34, 0.26 }, dark, { group = "Head" })
	g.block("Nose shine", { -0.12, 2.36, -3.061 }, { 0.16, 0.051, 0.020 }, "CA9F91", { group = "Head" })
	for _, s in { -1, 1 } do
		local side = if s == -1 then "L" else "R"
		g.brick(
			"Pocket ear",
			{ 1.06 * s, 3.19, -1.55 },
			{ 0.58, 0.53, 0.59 },
			dark,
			{ rotation = { 0, s * 16, -s * 20 }, group = "Head" }
		)
		g.block("Ear leather", { 1.11 * s, 3.25, -1.855 }, { 0.26, 0.27, 0.055 }, "975E5E", { group = "Head" })
		g.brick(
			"Ivory cheek fork",
			{ 1.13 * s, 2.46, -2.01 },
			{ 0.31, 0.21, 0.68 },
			"E4C990",
			{ rotation = { 0, s * 12, -s * 24 }, group = "Head" }
		)
		g.brick(
			"Forward squat leg",
			{ 1.08 * s, 0.87, -0.98 },
			{ 0.78, 1.44, 0.82 },
			hide,
			{ rotation = { -12, 0, 0 }, group = "Fore" .. side }
		)
		g.brick(
			"Rear squat leg",
			{ 1.23 * s, 0.90, 1.46 },
			{ 0.87, 1.47, 0.88 },
			hide,
			{ rotation = { 12, 0, 0 }, group = "Hind" .. side }
		)
		for index, z in { -1.27, 1.36 } do
			local x = (if index == 1 then 1.08 else 1.23) * s
			local group = (if index == 1 then "Fore" else "Hind") .. side
			g.brick("Wide foot", { x, 0.23, z }, { 0.89, 0.46, 1.02 }, dark, { group = group })
			for claw = -1, 1 do
				g.block(
					"Cream claw",
					{ x + claw * 0.235, 0.15, z - 0.51 },
					{ 0.15, 0.22, 0.27 },
					band,
					{ rotation = { -10, 0, 0 }, group = group }
				)
			end
		end
	end
	-- Short outboard banks frame longer center blades. Staggered tips leave openings between rows.
	for row = -2, 2 do
		local bank = if row < 0 then "QuillBankL" elseif row > 0 then "QuillBankR" else "QuillBankCore"
		local x = row * 0.60
		local tilt = -row * 17
		for column = 0, 2 do
			local length = 2.58 + (2 - math.abs(row)) * 0.24 - column * 0.20
			local pitch = 27 + column * 17
			local z = -0.68 + column * 1.02
			local y = 3.23 - math.abs(row) * 0.22 - column * 0.19
			local pose = { pitch, 0, tilt }
			local spread = row * 0.19
			g.brick("Quill base", { x, y, z }, { 0.81, 0.76, 0.76 }, graphite, { rotation = pose, group = bank })
			g.brick(
				"Ridged conductor",
				{ x + spread, y + length * 0.34, z + 0.48 },
				{ 0.55, length * 0.67, 0.49 },
				plate,
				{ rotation = pose, group = bank }
			)
			g.block(
				"Pale insulating band",
				{ x + 1.7 * spread, y + length * 0.60, z + 0.95 + column * 0.049 },
				{ 0.51, 0.33, 0.48 },
				band,
				{ rotation = pose, group = bank }
			)
			g.brick(
				"Gold bevel tip",
				{ x + 2.0 * spread, y + length * 0.74, z + 1.12 + column * 0.060 },
				{ 0.41, 0.62, 0.37 },
				tip,
				{ rotation = pose, studs = false, group = bank }
			)
		end
	end
	g.brick("Forehead crown", { 0, 3.21, -1.77 }, { 0.76, 0.26, 0.85 }, band, { rotation = { -15, 0, 0 }, group = "Head" })
	g.face("Voltquill conductor stripes", { 0, 2.75, -2.39 }, { 2.28, 0.97 }, {
		{ "poly", { 17, 187, 256, 241, 462, 485, 433, 682, 289, 824, 132, 727, 51, 532 }, dark },
		{ "poly", { 983, 187, 744, 241, 538, 485, 567, 682, 711, 824, 868, 727, 949, 532 }, dark },
		{ "poly", { 83, 312, 220, 344, 396, 511, 373, 641, 260, 733, 149, 654, 93, 481 }, band },
		{ "poly", { 917, 312, 780, 344, 604, 511, 627, 641, 740, 733, 851, 654, 907, 481 }, band },
		{ "ellipse", 168, 383, 169, 296, tip },
		{ "ellipse", 663, 383, 169, 296, tip },
		{ "ellipse", 228, 435, 70, 217, "241A2B" },
		{ "ellipse", 702, 435, 70, 217, "241A2B" },
		{ "ellipse", 223, 444, 39, 71, "FFF8DD" },
		{ "ellipse", 697, 444, 39, 71, "FFF8DD" },
		{ "poly", { 410, 33, 544, 35, 505, 217, 568, 205, 452, 449, 471, 264, 428, 276 }, band },
		{ "poly", { 10, 597, 140, 735, 37, 801, 96, 839, 16, 902 }, "D5AC6D" },
		{ "poly", { 990, 597, 860, 735, 963, 801, 904, 839, 984, 902 }, "D5AC6D" },
	}, { group = "Head" })
	g.socket("CastOrigin", { 0, 3.57, -1.05 }, { group = "QuillBankCore" })
	g.socket("CastOriginL", { -1.80, 4.65, 0.81 }, { group = "QuillBankL" })
	g.socket("CastOriginR", { 1.80, 4.65, 0.81 }, { group = "QuillBankR" })
	g.socket("PortraitAim", { 0, 2.84, -2.41 }, { group = "Head" })
end

local function fogglass(g)
	local dark, skin, pale, light, lens, jade = "394C46", "687868", "9CA68B", "DDDDB4", "B0D99C", "E1FAD0"
	g.brick("Squat rear body", { 0, 1.32, 0.31 }, { 3.73, 1.90, 3.53 }, skin, { group = "Body" })
	g.brick("Wide back", { 0, 2.06, 0.38 }, { 3.42, 0.68, 2.88 }, pale, { group = "Body" })
	g.block("Ivory belly", { 0, 0.81, -0.05 }, { 2.80, 0.86, 3.15 }, light, { group = "Body" })
	g.brick("Shallow broad head", { 0, 2.75, -1.09 }, { 3.37, 1.08, 1.95 }, skin, { group = "Head" })
	g.brick("Forward upper lip", { 0, 2.69, -2.10 }, { 2.57, 0.25, 0.73 }, pale, { studs = false, group = "Head" })
	g.brick("Lower throat fold", { 0, 2.14, -1.94 }, { 2.27, 0.44, 0.87 }, light, { studs = false, group = "Head" })
	g.block("Open smile", { -0.04, 2.39, -2.32 }, { 1.95, 0.31, 0.18 }, dark, { rotation = { 0, 0, 4 }, group = "Head" })
	g.block("Tongue", { 0.21, 2.31, -2.411 }, { 0.58, 0.12, 0.035 }, "BE756B", { rotation = { 0, 0, 7 }, group = "Head" })
	g.block("Raised smile corner", { 0.96, 2.49, -2.40 }, { 0.28, 0.16, 0.06 }, dark, { rotation = { 0, 0, 26 }, group = "Head" })
	for _, s in { -1, 1 } do
		local side = if s == -1 then "L" else "R"
		g.brick("Raised eye turret", { 0.99 * s, 3.38, -1.40 }, { 1.14, 0.92, 1.35 }, skin, { group = "Head" })
		g.brick(
			"Turret crown",
			{ 0.99 * s, 3.78, -1.43 },
			{ 0.86, 0.28, 0.92 },
			pale,
			{ group = "Head", rotation = { 0, s * 12, 0 } }
		)
		-- Translucent, flat-stepped lenses stay legible around the eyes.
		g.brick(
			"Cheek lens rim",
			{ 1.65 * s, 2.42, -1.92 },
			{ 1.29, 1.24, 0.70 },
			dark,
			{ rotation = { 0, s * 16, 0 }, group = "Cheek" .. side }
		)
		g.brick(
			"Mist-filled cheek",
			{ 1.67 * s, 2.43, -2.20 },
			{ 1.02, 0.98, 0.47 },
			lens,
			{ rotation = { 0, s * 16, 0 }, studs = false, group = "Cheek" .. side }
		)
		g.block(
			"Convex lens plate",
			{ 1.67 * s, 2.43, -2.43 },
			{ 0.75, 0.73, 0.090 },
			jade,
			{ rotation = { 0, s * 16, 0 }, material = "Glass", transparency = 0.24, group = "Cheek" .. side }
		)
		g.block(
			"Cheek glint",
			{ 1.60 * s, 2.65, -2.49 },
			{ 0.39, 0.11, 0.044 },
			"F8FFDC",
			{ rotation = { 0, s * 16, 19 }, group = "Cheek" .. side }
		)
		g.brick(
			"Folded hind thigh",
			{ 1.76 * s, 1.31, 0.75 },
			{ 1.33, 1.45, 1.76 },
			skin,
			{ rotation = { 18, -s * 23, -s * 20 }, group = "Hind" .. side }
		)
		g.brick(
			"Hind shin fold",
			{ 2.10 * s, 0.63, 1.34 },
			{ 0.88, 0.61, 1.58 },
			dark,
			{ rotation = { 5, s * 22, 0 }, group = "Hind" .. side }
		)
		g.brick(
			"Rear web",
			{ 2.25 * s, 0.19, 1.76 },
			{ 1.04, 0.38, 0.74 },
			pale,
			{ rotation = { 0, s * 20, 0 }, group = "Hind" .. side }
		)
		g.brick(
			"Bent forearm",
			{ 1.16 * s, 1.18, -1.45 },
			{ 0.65, 1.37, 0.64 },
			skin,
			{ rotation = { 25, 0, s * 20 }, group = "Fore" .. side }
		)
		g.brick("Front hand", { 1.42 * s, 0.19, -2.16 }, { 0.84, 0.38, 0.73 }, pale, { group = "Fore" .. side })
		for toe = -1, 1 do
			g.block(
				"Front toe bone",
				{ 1.42 * s + toe * 0.34, 0.14, -2.56 + 0.10 * math.abs(toe) },
				{ 0.18, 0.26, 0.56 },
				pale,
				{ rotation = { 0, toe * -22, 0 }, group = "Fore" .. side }
			)
			g.stud(
				"Front sucker pad",
				{ 1.42 * s + toe * 0.43, 0.14, -2.83 + 0.16 * math.abs(toe) },
				0.36,
				0.25,
				jade,
				{ group = "Fore" .. side }
			)
			g.block(
				"Rear toe bone",
				{ (2.25 + toe * 0.27) * s, 0.14, 2.17 + 0.16 * math.abs(toe) },
				{ 0.17, 0.26, 0.66 },
				pale,
				{ rotation = { 0, toe * s * 19, 0 }, group = "Hind" .. side }
			)
			g.stud(
				"Rear sucker pad",
				{ (2.25 + toe * 0.36) * s, 0.14, 2.50 + 0.11 * math.abs(toe) },
				0.31,
				0.25,
				lens,
				{ group = "Hind" .. side }
			)
		end
	end
	for _, mark in { { -1.08, -0.38, 0.64 }, { 0.22, 0.01, 0.72 }, { 0.94, 0.76, 0.55 }, { -0.66, 1.15, 0.86 } } do
		g.brick(
			"Treefrog mottling",
			{ mark[1], 2.45, mark[2] },
			{ mark[3], 0.18, 0.48 },
			dark,
			{ rotation = { 0, 35, 0 }, group = "Body" }
		)
	end
	g.face("Fogglass lantern eyes", { 0, 3.44, -2.104 }, { 3.09, 0.80 }, {
		{ "round", 24, 95, 338, 790, 125, dark },
		{ "round", 638, 95, 338, 790, 125, dark },
		{ "ellipse", 48, 150, 286, 669, "E7A441" },
		{ "ellipse", 666, 150, 286, 669, "E7A441" },
		{ "ellipse", 80, 189, 223, 574, "FFD576" },
		{ "ellipse", 697, 189, 223, 574, "FFD576" },
		{ "round", 84, 392, 226, 250, 96, "24282B" },
		{ "round", 690, 392, 226, 250, 96, "24282B" },
		{ "ellipse", 115, 236, 68, 139, "FFFCE1" },
		{ "ellipse", 707, 236, 68, 139, "FFFCE1" },
		{ "ellipse", 230, 598, 38, 83, "CA762D" },
		{ "ellipse", 818, 598, 38, 83, "CA762D" },
		{ "poly", { 38, 273, 108, 59, 238, 30, 352, 142, 331, 240, 238, 149, 111, 188 }, dark },
		{ "poly", { 962, 273, 892, 59, 762, 30, 648, 142, 669, 240, 762, 149, 889, 188 }, dark },
		{ "ellipse", 400, 741, 39, 88, dark },
		{ "ellipse", 561, 741, 39, 88, dark },
	}, { group = "Head" })
	g.socket("CastOrigin", { 0, 2.49, -2.55 }, { group = "Head" })
	g.socket("CastOriginL", { -1.68, 2.45, -2.53 }, { group = "CheekL" })
	g.socket("CastOriginR", { 1.68, 2.45, -2.53 }, { group = "CheekR" })
	g.socket("PortraitAim", { 0, 2.98, -2.28 }, { group = "Head" })
end

local function keelback(g)
	local navy, scute, teal, line, brass, cream = "1C3B49", "2F6269", "478084", "6A9D98", "D3A85E", "F0D79D"
	g.brick("Long stern hull", { 0, 1.54, 0.54 }, { 4.85, 0.95, 5.43 }, navy, { group = "Body" })
	g.brick("Plastron", { 0, 1.09, 0.36 }, { 3.97, 0.54, 5.12 }, cream, { group = "Body", studs = false })
	g.brick("Keel runner", { 0, 0.85, 0.47 }, { 1.18, 0.48, 4.42 }, navy, { group = "Body" })
	g.brick("Dome base", { 0, 2.12, 0.60 }, { 4.69, 0.93, 5.17 }, scute, { group = "Body" })
	g.brick("Stepped shell shoulder", { 0, 2.66, 0.67 }, { 3.90, 0.73, 4.51 }, scute, { group = "Body" })
	g.brick("Shell ridge", { 0, 3.10, 0.77 }, { 2.69, 0.56, 3.78 }, teal, { group = "Body" })
	for i = -1, 1 do
		g.brick(
			"Central scute",
			{ 0, 3.45, 0.75 + i * 1.12 },
			{ 1.37, 0.24, 1.02 },
			navy,
			{ rotation = { 6 * i, 0, 0 }, group = "Body" }
		)
		g.brick(
			"Raised line inlay",
			{ 0, 3.59, 0.75 + i * 1.12 },
			{ 0.73, 0.15, 0.61 },
			line,
			{ rotation = { 6 * i, 0, 0 }, group = "Body" }
		)
	end
	g.brick("Shell prow", { 0, 1.77, -2.17 }, { 2.00, 0.66, 0.77 }, brass, { rotation = { -12, 0, 0 }, group = "Body" })
	g.brick("Prow keel blade", { 0, 1.42, -2.36 }, { 0.52, 0.88, 0.66 }, brass, { rotation = { -17, 0, 0 }, group = "Body" })
	g.brick("Prow inlay", { 0, 1.77, -2.60 }, { 0.32, 0.24, 0.09 }, "E5F1C9", { group = "Body" })
	g.brick("Sturdy neck", { 0, 2.27, -2.22 }, { 1.20, 1.42, 1.40 }, teal, { rotation = { -26, 0, 0 }, group = "Neck" })
	g.brick("Pale neck bib", { 0, 2.31, -2.76 }, { 1.03, 1.05, 0.46 }, cream, { rotation = { -28, 0, 0 }, group = "Neck" })
	g.brick("Terrapin head", { 0, 3.02, -2.81 }, { 1.93, 1.14, 1.52 }, "B7BE99", { group = "Head" })
	g.brick(
		"Hammered upper beak",
		{ 0, 2.82, -3.64 },
		{ 1.60, 0.36, 0.69 },
		cream,
		{ rotation = { -9, 0, 0 }, studs = false, group = "Head" }
	)
	g.block("Mouth gap", { 0, 2.68, -3.75 }, { 1.35, 0.092, 0.39 }, "523B37", { group = "Head" })
	g.brick("Lower beak", { 0, 2.54, -3.54 }, { 1.23, 0.25, 0.72 }, "BB9566", { studs = false, group = "Head" })
	g.brick("Short paddle tail", { 0.15, 1.02, 3.21 }, { 0.72, 0.45, 1.24 }, teal, { rotation = { 17, 18, 0 }, group = "Tail" })
	g.brick("Paddle tip", { 0.37, 1.22, 3.74 }, { 0.40, 0.27, 0.73 }, line, { rotation = { 18, 18, 0 }, group = "Tail" })
	for _, s in { -1, 1 } do
		local side = if s == -1 then "L" else "R"
		for i = -1, 1 do
			g.brick(
				"Brass hull band",
				{ (2.25 - 0.16 * math.abs(i)) * s, 1.66, 0.53 + i * 1.57 },
				{ 0.48, 0.31, 1.68 },
				brass,
				{ rotation = { 0, -i * s * 12, s * 6 }, group = "Body" }
			)
			g.brick(
				"Sloped shell scute",
				{ (1.75 - 0.10 * math.abs(i)) * s, 2.78, 0.72 + i * 1.27 },
				{ 1.16, 0.24, 1.16 },
				if i == 0 then teal else line,
				{ rotation = { i * 12, 0, -s * 24 }, group = "Body" }
			)
			g.brick(
				"Outer shell scute",
				{ (2.11 - 0.16 * math.abs(i)) * s, 2.42, 0.65 + i * 1.48 },
				{ 0.78, 0.30, 1.28 },
				if i == 0 then navy else teal,
				{ rotation = { i * 4, -i * s * 10, -s * 32 }, group = "Body" }
			)
		end
		for index, z in { -1.21, 2.04 } do
			local group = (if index == 1 then "Fore" else "Hind") .. side
			g.brick(
				"Splayed shoulder",
				{ 1.95 * s, 0.96, z },
				{ 1.36, 0.81, 0.95 },
				teal,
				{ rotation = { 0, s * (if index == 1 then 27 else -23), -s * 13 }, group = group }
			)
			g.brick(
				"Flattened web",
				{ 2.54 * s, 0.29, z - 0.13 },
				{ 1.16, 0.58, 1.18 },
				line,
				{ rotation = { 0, s * 24, 0 }, group = group }
			)
			for toe = -1, 1 do
				g.block(
					"Horn toe",
					{ (2.54 + toe * 0.31) * s, 0.13, z - 0.71 + 0.09 * math.abs(toe) },
					{ 0.21, 0.25, 0.35 },
					cream,
					{ rotation = { 0, s * (24 - toe * 13), 0 }, group = group }
				)
			end
		end
	end
	g.face("Keelback terrapin freckles", { 0, 3.20, -3.583 }, { 1.88, 0.73 }, {
		{ "poly", { 12, 269, 124, 124, 341, 173, 456, 360, 418, 567, 290, 745, 123, 721, 26, 533 }, navy },
		{ "poly", { 988, 269, 876, 124, 659, 173, 544, 360, 582, 567, 710, 745, 877, 721, 974, 533 }, navy },
		{ "poly", { 55, 322, 147, 207, 317, 240, 400, 385, 363, 562, 272, 680, 137, 643, 65, 515 }, "FFF5D3" },
		{ "poly", { 945, 322, 853, 207, 683, 240, 600, 385, 637, 562, 728, 680, 863, 643, 935, 515 }, "FFF5D3" },
		{ "ellipse", 151, 230, 177, 443, "DCA74D" },
		{ "ellipse", 672, 230, 177, 443, "DCA74D" },
		{ "ellipse", 205, 273, 77, 343, "28332F" },
		{ "ellipse", 718, 273, 77, 343, "28332F" },
		{ "ellipse", 213, 317, 40, 86, "FFFFFF" },
		{ "ellipse", 727, 317, 40, 86, "FFFFFF" },
		{ "ellipse", 445, 115, 68, 122, scute },
		{ "ellipse", 541, 175, 39, 94, scute },
		{ "ellipse", 72, 781, 55, 95, scute },
		{ "ellipse", 158, 836, 42, 71, scute },
		{ "ellipse", 231, 795, 49, 87, scute },
		{ "ellipse", 872, 781, 55, 95, scute },
		{ "ellipse", 798, 836, 42, 71, scute },
		{ "ellipse", 720, 795, 49, 87, scute },
	}, { group = "Head" })
	g.socket("CastOrigin", { 0, 1.76, -2.69 }, { group = "Body" })
	g.socket("PortraitAim", { 0, 3.16, -3.59 }, { group = "Head" })
end

local function haildrum(g)
	local navy, blue, feather, cream, red, coral, steel = "1B2946", "2F4263", "4A6084", "F5E8CB", "B43847", "EF6D64", "8BB9D3"
	g.brick("Warm keel chest", { 0, 3.30, -0.10 }, { 2.24, 2.58, 1.82 }, navy, { rotation = { -14, 0, 0 }, group = "Body" })
	g.brick("Pale belly", { 0, 3.25, -0.82 }, { 1.55, 1.96, 0.56 }, cream, { rotation = { -14, 0, 0 }, group = "Body" })
	g.brick("Dark feathers at collar", { 0, 4.38, -0.33 }, { 1.91, 1.09, 1.31 }, blue, { rotation = { -13, 0, 0 }, group = "Body" })
	g.brick("Head", { 0, 5.13, -0.49 }, { 1.91, 1.49, 1.48 }, blue, { group = "Head" })
	g.brick("Ivory lower face", { 0, 4.59, -0.91 }, { 1.59, 0.48, 0.90 }, cream, { group = "Head", studs = false })
	g.brick("Chisel base", { 0, 4.94, -1.40 }, { 0.75, 0.56, 0.55 }, "526681", { rotation = { -9, 0, 0 }, group = "Head" })
	g.brick(
		"Chisel blade",
		{ 0, 4.99, -1.88 },
		{ 0.51, 0.41, 0.82 },
		steel,
		{ rotation = { -9, 0, 0 }, studs = false, group = "Head" }
	)
	g.brick("Chisel tip", { 0, 5.07, -2.36 }, { 0.31, 0.25, 0.40 }, "B8E1EB", { rotation = { -9, 0, 0 }, group = "Head" })
	g.block("Beak underside", { 0, 4.70, -1.73 }, { 0.52, 0.19, 0.63 }, "42506A", { rotation = { -6, 0, 0 }, group = "Head" })
	for index, location in
		{
			{ 0.64, 5.97, -0.61, 0.92, 0.38 },
			{ 0.71, 6.17, -0.16, 1.01, 0.38 },
			{ 0.59, 6.41, 0.24, 1.03, 0.34 },
			{ 0.50, 6.65, 0.61, 0.96, 0.31 },
			{ 0.31, 6.88, 0.97, 0.67, 0.27 },
			{ 0.23, 7.07, 1.24, 0.55, 0.22 },
		}
	do
		g.brick(
			"Crest step " .. index,
			{ 0, location[2], location[3] },
			{ location[1], location[5], location[4] },
			if index % 2 == 0 then coral else red,
			{
				rotation = { -26, 0, 0 },
				group = "Crest",
			}
		)
	end
	for _, s in { -1, 1 } do
		local side = if s == -1 then "L" else "R"
		g.brick(
			"Ivory temple strip",
			{ 0.91 * s, 5.20, -0.58 },
			{ 0.26, 0.47, 0.97 },
			cream,
			{ rotation = { -25, 0, -s * 7 }, group = "Head" }
		)
		g.brick(
			"Long cheek whisker",
			{ 0.82 * s, 4.67, -0.55 },
			{ 0.27, 0.31, 0.94 },
			cream,
			{ rotation = { -32, 0, 0 }, group = "Head" }
		)
		local wing = "Wing" .. side
		g.brick(
			"Folded shoulder wing",
			{ 1.02 * s, 3.68, 0.29 },
			{ 0.91, 1.65, 1.53 },
			blue,
			{ rotation = { -16, s * 7, -s * 14 }, group = wing }
		)
		for index = 0, 3 do
			g.brick(
				"Layered primary",
				{ (1.11 + index * 0.14) * s, 3.33 - index * 0.25, 0.82 + index * 0.16 },
				{ 0.43, 0.37, 1.80 - index * 0.08 },
				if index % 2 == 0 then navy else feather,
				{
					rotation = { -32, s * 16, -s * 14 },
					group = wing,
				}
			)
			g.block(
				"Ivory wing bar",
				{ (1.22 + index * 0.13) * s, 3.51 - index * 0.27, 0.82 + index * 0.17 },
				{ 0.33, 0.14, 0.48 },
				cream,
				{
					rotation = { -32, s * 16, -s * 14 },
					group = wing,
				}
			)
		end
		for index = 0, 2 do
			g.brick(
				"Split tail vane",
				{ (0.21 + index * 0.30) * s, 1.82 - index * 0.11, 1.46 - index * 0.11 },
				{ 0.38, 0.29, 2.42 - index * 0.27 },
				if index % 2 == 0 then navy else feather,
				{
					rotation = { -35, s * (7 + index * 9), 0 },
					group = "Tail",
				}
			)
		end
		local foot = "Foot" .. side
		g.brick(
			"Downy upper thigh",
			{ 0.64 * s, 1.93, -0.15 },
			{ 0.70, 0.72, 0.72 },
			navy,
			{ rotation = { -12, 0, 0 }, group = foot }
		)
		g.brick(
			"Scaled shank",
			{ 0.62 * s, 1.18, -0.17 },
			{ 0.50, 1.25, 0.55 },
			"708294",
			{ rotation = { -14, 0, 0 }, group = foot }
		)
		g.brick("Knuckled ankle", { 0.62 * s, 0.53, -0.24 }, { 0.64, 0.42, 0.71 }, "8899A6", { group = foot })
		for _, toe in { -1, 1 } do
			for _, facing in { -1, 1 } do
				g.block(
					"Gripping toe",
					{ 0.62 * s + toe * 0.23, 0.24, -0.25 + facing * 0.32 },
					{ 0.20, 0.24, 0.60 },
					"708294",
					{ rotation = { 0, toe * facing * 19, 0 }, group = foot }
				)
				g.block(
					"Dark claw",
					{ 0.62 * s + toe * 0.33, 0.14, -0.25 + facing * 0.64 },
					{ 0.17, 0.27, 0.24 },
					navy,
					{ rotation = { facing * 23, toe * facing * 19, 0 }, group = foot }
				)
			end
		end
	end
	g.face("Haildrum woodgrain mask", { 0, 5.34, -1.246 }, { 1.87, 0.93 }, {
		{
			"poly",
			{ 5, 192, 166, 120, 315, 140, 440, 302, 466, 441, 392, 429, 414, 591, 381, 753, 265, 718, 172, 808, 71, 730, 5, 742 },
			cream,
		},
		{
			"poly",
			{
				995,
				192,
				834,
				120,
				685,
				140,
				560,
				302,
				534,
				441,
				608,
				429,
				586,
				591,
				619,
				753,
				735,
				718,
				828,
				808,
				929,
				730,
				995,
				742,
			},
			cream,
		},
		{ "poly", { 62, 344, 147, 199, 278, 215, 411, 364, 388, 571, 280, 736, 175, 681, 94, 528 }, navy },
		{ "poly", { 938, 344, 853, 199, 722, 215, 589, 364, 612, 571, 720, 736, 825, 681, 906, 528 }, navy },
		{ "ellipse", 120, 265, 228, 375, "FFFEF2" },
		{ "ellipse", 652, 265, 228, 375, "FFFEF2" },
		{ "ellipse", 178, 300, 149, 321, "8896B7" },
		{ "ellipse", 673, 300, 149, 321, "8896B7" },
		{ "ellipse", 221, 333, 80, 249, "151C39" },
		{ "ellipse", 699, 333, 80, 249, "151C39" },
		{ "ellipse", 236, 343, 46, 84, "FFFFFF" },
		{ "ellipse", 714, 343, 46, 84, "FFFFFF" },
		{ "poly", { 75, 269, 150, 145, 280, 201, 407, 350, 291, 301, 161, 252 }, navy },
		{ "poly", { 925, 269, 850, 145, 720, 201, 593, 350, 709, 301, 839, 252 }, navy },
		{ "poly", { 425, 0, 525, 0, 555, 113, 507, 179, 466, 134 }, coral },
	}, { group = "Head" })
	g.socket("CastOrigin", { 0, 5.07, -2.60 }, { group = "Head" })
	g.socket("PortraitAim", { 0, 5.36, -1.27 }, { group = "Head" })
end

return function(api)
	api.pet("S09", frostveil)
	api.pet("S10", voltquill)
	api.pet("S11", fogglass)
	api.pet("S12", keelback)
	api.pet("S13", haildrum)
end
