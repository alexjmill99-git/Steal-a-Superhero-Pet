-- Oversized neutral-pose envelopes, in studs. Shapes, materials and emitters are based on
-- the species atlas. Catalog IDs stay stable when a display name changes.
local rows = {
	S14 = { "weasel", 3.91, 4.73, 6.5, "tail", "B8A99A", "40383E", "54C2C1", "mask", "vane" }, -- size rule 30 Nov: SkyrushRig 3.91 x 4.73 x 6.5 studs (was 4.1 x 4.2 x 8.8)
	S15 = { "bird", 6.24, 7.1, 4.82, "crest", "F1E8D4", "252A3C", "D49456", "arch", "coil" }, -- size rule 30 Nov: CoilcrestRig 6.24 x 7.1 x 4.82 studs (was 5.5 x 7.1 x 5.8)
	S16 = { "newt", 4.95, 5.09, 8.3, "gills", "398E87", "1C5058", "CE845F", "slit", "sail" }, -- size rule 30 Nov: VerdigrisRig 4.95 x 5.09 x 8.3 studs (was 4.8 x 4.0 x 8.3)
	S17 = { "walrus", 10.95, 9.43, 11.99, "tusks", "7F696D", "524B58", "62B9A9", "hooded", "ivory" }, -- owner size rule 29 Nov: large walrus (BreakwaterRig 10.95 x 9.43 x 11.99 studs; was 6.9 x 5.9 x 8.0)
	S18 = { "mantis", 5.4, 7.0, 6.2, "claws", "479678", "1B5143", "C9D9B3", "facet", "scythes" },
	S19 = { "owl", 7.34, 6.5, 4.69, "eyes", "DFEAF1", "3A4F6A", "81CCF8", "owl", "stoneLens" }, -- size rule 30 Nov: SnowlensRig 7.34 x 6.5 x 4.69 studs, wings half spread (was 5.6 x 6.5 x 4.9)
	S20 = { "gazelle", 3.7, 8.0, 6.5, "horns", "BD905D", "264963", "AFC4CA", "almond", "rainMane" },
	S21 = { "wombat", 6.34, 5.05, 7.2, "fore", "AD7744", "3B424C", "D8AF79", "brow", "basalt" },
	S22 = { "cricket", 4.74, 5.79, 7.2, "back", "31584D", "192D38", "BA8654", "oval", "dials" }, -- size rule 1 Dec: ClocktideRig 4.74 x 5.79 x 7.2 studs (was 5.0 x 5.8 x 7.2)
	S23 = { "newt", 5.0, 4.8, 8.1, "gills", "8881A5", "4A526A", "C8DF83", "glint", "pods" },
	S24 = { "puffin", 7.16, 5.9, 4.75, "wings", "313849", "EEF3F7", "9CDFEF", "mask", "shelves" },
	S25 = { "spider", 7.4, 4.9, 6.8, "claws", "253651", "152439", "D1A05B", "cluster", "net" },
	S26 = { "hare", 3.6, 7.2, 6.8, "heel", "CD9B78", "705048", "56B8A6", "glint", "tassel" },
	S27 = { "whale", 11.2, 14.4, 20.0, "blowhole", "354C84", "263252", "D4AA70", "calm", "bellTail", true }, -- owner 29 Nov: huge whale (DeepcallRig 11.16 x 14.39 x 19.99 studs)
	-- These three paint swatches reproduce the original face decal. SculptInkwake owns the shell and arm colors.
	S28 = { "octopus", 8.53, 6.1, 7.66, "jaw", "4E365D", "285E66", "94D8BE", "hooded", "suckers", true },
	S29 = { "lynx", 4.6, 6.9, 6.9, "fore", "A9BECF", "36465B", "8CD6F2", "almond", "ruff" },
	S30 = { "raptor", 8.33, 6.0, 5.73, "wings", "55708E", "27364D", "C99A54", "raptor", "fingered", true },
	S31 = { "beetle", 5.11, 5.32, 7.1, "lantern", "2B3D68", "172743", "8FD6FE", "glint", "lightPod" }, -- size rule 1 Dec: BlueflashRig 5.11 x 5.32 x 7.1 studs (was 4.8 x 4.8 x 7.1)
	S32 = { "mole", 6.43, 5.31, 7.2, "fore", "805B56", "4C5967", "F2A759", "small", "shovels" },
	S33 = { "tortoise", 5.95, 6.31, 7.7, "shell", "889173", "526477", "D5C6A6", "hooded", "cairn" }, -- size rule 1 Dec: CairnshellRig 5.95 x 6.31 x 7.7 studs (was 6.8 x 6.0 x 7.7)
	S34 = { "gazelle", 2.88, 8.1, 6.24, "horns", "95614C", "342939", "77D5CC", "almond", "beacons" }, -- size rule 1 Dec: BowhornRig 2.88 x 8.1 x 6.24 studs (was 4.8 x 8.1 x 7.2)
	S36 = { "runner", 4.07, 6.5, 6.45, "heel", "CDA571", "654633", "59CDE4", "raptor", "heelSpur" }, -- size rule 1 Dec: SiroccoRig 4.07 x 6.5 x 6.45 studs (was 5.6 x 6.5 x 8.1)
	S37 = { "beetle", 5.29, 4.49, 7.3, "horns", "987E57", "384B4E", "CFBD80", "facet", "spade" }, -- size rule 1 Dec: AtlasbackRig 5.29 x 4.49 x 7.3 studs (was 6.3 x 5.2 x 7.3)
	S38 = { "crane", 5.76, 8.3, 4.62, "jaw", "DDDECF", "56606D", "BC795A", "almond", "pendants" }, -- size rule 1 Dec: ChimecrestRig 5.76 x 8.3 x 4.62 studs (was 5.0 x 8.3 x 6.3)
	S39 = { "crane", 6.86, 8.0, 5.25, "head", "91A39C", "485D57", "CC9F65", "small", "reeds" }, -- size rule 1 Dec: JadestanceRig 6.86 x 8.0 x 5.25 studs (was 4.8 x 8.0 x 6.8)
	S40 = { "weasel", 3.03, 5.19, 7.2, "tail", "9F745B", "3F3944", "5AAFAF", "small", "broadVane" }, -- size rule 1 Dec: ShifttailRig 3.03 x 5.19 x 7.2 studs (was 4.3 x 4.4 x 8.0)
	S41 = { "ray", 8.8, 3.5, 8.6, "nose", "35466E", "1F3957", "98DBD4", "calm", "crescent", true },
	S42 = { "raptor", 7.09, 5.1, 6.45, "tail", "4169A1", "283B63", "DABD74", "mask", "fork", true }, -- size rule 1 Dec: MeridartRig 7.09 x 5.1 x 6.45 studs (was 9.0 x 5.1 x 6.7)
	S43 = { "lynx", 2.85, 6.1, 6.12, "fore", "394457", "293343", "B7D1E6", "almond", "eclipse" }, -- size rule 1 Dec: EclipsaRig 2.85 x 6.1 x 6.12 studs (was 4.8 x 6.1 x 7.9)
	S44 = { "loon", 4.7, 5.9, 7.2, "head", "343E58", "152C44", "B4D7DE", "calm", "throatRings", true },
	S45 = { "eel", 4.6, 4.1, 10.4, "jaw", "66547E", "3A3159", "EBDB91", "slit", "nodes", true },
	S46 = { "newt", 2.9, 2.4, 3.4, "gills", "DBAF9D", "845E77", "85D9E5", "smile", "prismGills" },
	S47 = { "bison", 6.9, 9.9, 11.0, "horns", "93624D", "533B35", "DAAF68", "brow", "sunHump" },
	S48 = { "weasel", 1.46, 2.11, 3.6, "fore", "424A58", "27394D", "B5E3FA", "mask", "brush" },
	S49 = { "hippo", 6.8, 5.8, 7.9, "jaw", "81788E", "454C70", "C6CCF1", "smile", "backShield" },
	S50 = { "gazelle", 7.2, 11.0, 10.1, "horns", "8F6355", "472E38", "D7AE70", "calm", "sevenBells" },
	S51 = { "cobra", 5.8, 7.3, 7.9, "jaw", "62A38B", "22383D", "BA8153", "slit", "crownHood" },
	S52 = { "narwhal", 5.2, 5.0, 10.0, "tusks", "7292AA", "475C7E", "D7BF86", "small", "orbit", true },
	S53 = { "jelly", 6.2, 6.4, 6.4, "underbell", "B5DBEB", "4A6688", "A997EF", "calm", "bell", true },
	S54 = { "raptor", 10.4, 5.6, 6.7, "wings", "D4CCAF", "395777", "D6A664", "raptor", "primaryCurl", true },
	S55 = { "ape", 7.0, 7.1, 7.2, "fore", "555C68", "303640", "C49360", "brow", "star" },
	S56 = { "lynx", 5.0, 6.5, 8.3, "fore", "57485F", "272642", "B5A4C9", "almond", "rosettes" },
	S57 = { "gazelleCat", 4.7, 7.0, 8.2, "fore", "D8A45B", "735141", "F2DA9A", "mask", "sunDiscs" },
	S58 = { "raptor", 9.7, 6.1, 6.5, "wings", "5E8990", "2D4863", "D4AB62", "raptor", "tripleCrown", true },
	L01 = { "ray", 9.5, 3.3, 9.6, "back", "285965", "23334A", "E2B667", "facet", "spines", true },
	L02 = { "sailfish", 4.6, 6.0, 10.2, "nose", "9EB0C2", "424B79", "93D0EE", "small", "tallSail", true },
	L03 = { "raptor", 10.1, 5.9, 6.7, "wings", "C7CED3", "374451", "8FC7EC", "raptor", "frozenCollar", true },
	L04 = { "toad", 6.4, 4.2, 6.4, "gills", "514D52", "6F795A", "B4835F", "frog", "ashPouches" },
	L05 = { "bat", 9.9, 5.5, 4.4, "jaw", "A37158", "463456", "D49B63", "bat", "throatBell", true },
	L06 = { "boar", 5.7, 5.5, 7.8, "tusks", "795E53", "3B363B", "C89E5C", "brow", "shoulderSaddle" },
	L07 = { "hare", 4.3, 7.4, 6.0, "heel", "A99A8B", "5B514B", "D0A460", "glint", "wheat" },
	L08 = { "bird", 7.6, 7.6, 7.0, "crest", "995750", "394564", "DAB062", "arch", "sickleFeathers" }, -- size rule 11 Dec: DawnpyreRig 7.59 x 7.6 x 7.0 studs, wings half open (was 5.6 x 7.6 x 6.8)
	L09 = { "seal", 5.25, 4.6, 6.98, "breast", "60778B", "3E5974", "A5E2F0", "calm", "glacierPlate" }, -- size rule 10 Dec: BigtopRig 5.25 x 4.6 x 6.98 studs (was 4.9 x 4.2 x 7.8)
	L10 = { "marmot", 3.95, 5.7, 5.56, "fore", "8895A9", "455873", "80D8E8", "small", "slats" }, -- size rule 10 Dec: SteelcoatRig 3.95 x 5.7 x 5.56 studs (was 4.7 x 5.7 x 5.6)
	L11 = { "bird", 5.05, 5.2, 3.65, "crest", "B6C8D6", "283C5D", "65DFFF", "glint", "wireLoops" }, -- size rule 10 Dec: IcewireRig 5.05 x 5.2 x 3.65 studs (was 7.0 x 5.2 x 4.7)
	L12 = { "whale", 4.67, 4.82, 10.1, "head", "DFE7ED", "687C99", "A8D9F3", "small", "melon", true }, -- size rule 10 Dec: MelonmindRig 4.67 x 4.82 x 10.1 studs (was 4.7 x 4.3 x 10.1)
	L13 = { "owl", 7.01, 6.2, 4.55, "eyes", "E0EAF5", "303F65", "A9D7F3", "owl", "crystal", true }, -- size rule 11 Dec: SilverglassRig 7.01 x 6.2 x 4.55 studs, wings half spread (was 10.0 x 6.2 x 5.0); flying flag kept
	L14 = { "tortoise", 4.82, 4.3, 6.8, "shell", "B48055", "5C4637", "EBC780", "small", "bands" }, -- size rule 10 Dec: FoilrollRig 4.82 x 4.3 x 6.8 studs (was 4.8 x 4.3 x 7.8)
	L15 = { "lynx", 3.36, 6.6, 7.34, "fore", "C59268", "4A363A", "E3B661", "almond", "earTassels" }, -- size rule 11 Dec: SunstreakRig 3.36 x 6.6 x 7.34 studs (was 4.2 x 6.6 x 7.7)
	L16 = { "dragonfly", 10.41, 5.19, 10.33, "wings", "38686A", "23464D", "D7B570", "facet", "goldWings", true }, -- size rule 10 Dec: FoilwingRig 10.41 x 5.19 x 10.33 studs (was 10.4 x 3.0 x 8.3)
	L17 = { "rhino", 7.42, 8.37, 11.99, "horns", "728493", "425365", "DDB87A", "brow", "collar" }, -- size rule 11 Dec: SunbastionRig 7.42 x 8.37 x 11.99 studs (was 5.4 x 5.5 x 8.5)
	L18 = { "cicada", 4.57, 3.82, 6.1, "back", "9B7256", "474751", "DFB568", "oval", "amberRoof", true }, -- size rule 11 Dec: GoldchirrRig 4.57 x 3.82 x 6.1 studs (was 8.8 x 3.7 x 6.1)
	F01 = { "lynx", 4.29, 6.8, 6.39, "fore", "9CABB1", "424958", "80CBBF", "almond", "wristCoils" }, -- size rule 10 Dec: RazorlynxRig 4.29 x 6.8 x 6.39 studs (was 4.8 x 6.8 x 7.1)
	E01 = { "gazelle", 4.0, 10.99, 9.64, "head", "36352F", "2C3A1E", "8EE028", "glint", "collar" }, -- size rule 11 Dec: HollowhoofRig 4.0 x 10.99 x 9.64 studs (new row, b06-1210 release; colours coat black, tail green, foxfire green)
	E02 = { "wombat", 3.74, 4.88, 7.0, "fore", "8A4A24", "4A2A18", "F4C514", "smile", "slats" }, -- size rule 11 Dec: BrickwrightBeaverRig 3.74 x 4.88 x 7.0 studs (new row, b06-1210 release; colours fur brown, tail chocolate, hat yellow)
	E03 = { "newt", 4.42, 2.94, 7.4, "gills", "F0C601", "ED5807", "F9D486", "smile", "pods" }, -- size rule 11 Dec: FissionNewtRig 4.42 x 2.94 x 7.4 studs (new row, b06-1210 release; colours lemon, orange, cream)
	E04 = { "lynx", 3.01, 5.4, 5.38, "fore", "F2C12E", "1E1418", "E0122A", "almond", "ruff" }, -- size rule 11 Dec: FractureHoundRig 3.01 x 5.4 x 5.38 studs (new row, b06-1210 release; colours coat gold, fracture black, fracture crimson)
	E05 = { "bird", 4.8, 4.5, 4.32, "claws", "3A3B42", "1C1C20", "F4F4FA", "glint", "fingered" }, -- size rule 11 Dec: NullcrowRig 4.8 x 4.5 x 4.32 studs (new row, b06-1210 release; colours body, marks, eyes; ground percher like L11, no flying flag)
	E06 = { "ape", 3.35, 4.8, 5.45, "fore", "D61F1F", "8E1010", "F0B48C", "brow", "ruff" }, -- size rule 11 Dec: CindermimicRig 3.35 x 4.8 x 5.45 studs (new row, b06-1210 release; colours scarlet, crimson seam, peach face)
	P01 = { "weasel", 2.29, 3.4, 3.98, "fore", "C24A18", "3A2C36", "E044C8", "mask", "brush" }, -- size rule 11 Dec: QuasarPandaRig 2.29 x 3.4 x 3.98 studs (new row, b06-1210 release; colours fur orange, paw charcoal, spiral magenta)
	P02 = { "raptor", 6.91, 5.7, 6.23, "wings", "E8E6EA", "464A66", "E8A820", "raptor", "fingered" }, -- size rule 11 Dec: SpearwingRig 6.91 x 5.7 x 6.23 studs (new row, b06-1210 release; colours body, marks, armour gold; ground percher like L11, no flying flag)
}

local profiles = {}
for id, row in rows do
	local form, w, h, l, source, base, dark, accent, face, trim, flying = table.unpack(row)
	local tallBird = form == "crane" or form == "bird" or form == "runner" or form == "raptor" or form == "owl" or form == "puffin"
	local low = form == "newt" or form == "toad" or form == "mole" or form == "ray" or form == "eel"
	local headHeight = h * (if tallBird then 0.74 elseif low then 0.54 else 0.68)
	local head = Vector3.new(0, headHeight, -l * (if form == "crane" then 0.20 else 0.30))
	local cast = head + Vector3.new(0, 0, -l * 0.19)
	local paired = 0.15 * w
	if source == "claws" or source == "fore" or source == "heel" then
		cast = Vector3.new(w * 0.31, h * (if source == "claws" then 0.45 else 0.29), -l * 0.34)
		paired = w * 0.31
	elseif source == "gills" then
		cast = Vector3.new(0, head.Y, -l * 0.30)
		paired = w * 0.37
	elseif source == "wings" then
		cast = Vector3.new(w * 0.37, h * 0.65, -l * 0.06)
		paired = w * 0.37
	elseif source == "tail" or source == "lantern" then
		cast = Vector3.new(w * 0.17, h * 0.64, l * 0.43)
		paired = w * 0.18
	elseif source == "crest" or source == "horns" then
		cast = head + Vector3.new(0, h * 0.20, -l * 0.04)
	elseif source == "tusks" then
		cast = head + Vector3.new(0, -h * 0.10, -l * 0.24)
	elseif source == "underbell" then
		cast = Vector3.new(0, h * 0.43, -l * 0.16)
	elseif source == "blowhole" or source == "back" or source == "shell" then
		cast = Vector3.new(0, h * 0.79, -l * 0.15)
	elseif source == "breast" then
		cast = Vector3.new(0, h * 0.48, -l * 0.40)
	end
	local left, right = Vector3.new(-paired, cast.Y, cast.Z), Vector3.new(paired, cast.Y, cast.Z)
	if id == "S28" then
		-- Neutral mouth of the off-centre funnel. Live releases use the posed Emitter.
		cast = Vector3.new(1.29993, 2.55599, -1.58584)
		left, right = Vector3.new(1.17993, 2.55599, -1.63584), Vector3.new(1.41993, 2.55599, -1.53584)
	end
	profiles[id] = table.freeze({
		width = w, height = h, length = l, form = form, source = source, face = face, trim = trim,
		base = base, dark = dark, accent = accent, flying = flying == true, head = head, castOrigin = cast,
		castLeft = left, castRight = right,
	})
end

return table.freeze(profiles)
