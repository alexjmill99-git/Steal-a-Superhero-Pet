-- Oversized neutral-pose envelopes, in studs. Shapes, materials and emitters are based on
-- the species atlas. Catalog IDs stay stable when a display name changes.
local rows = {
	S14 = { "weasel", 4.1, 4.2, 8.8, "tail", "B8A99A", "40383E", "54C2C1", "mask", "vane" },
	S15 = { "bird", 5.5, 7.1, 5.8, "crest", "F1E8D4", "252A3C", "D49456", "arch", "coil" },
	S16 = { "newt", 4.8, 4.0, 8.3, "gills", "398E87", "1C5058", "CE845F", "slit", "sail" },
	S17 = { "walrus", 10.95, 9.43, 11.99, "tusks", "7F696D", "524B58", "62B9A9", "hooded", "ivory" }, -- owner size rule 29 Nov: large walrus (BreakwaterRig 10.95 x 9.43 x 11.99 studs; was 6.9 x 5.9 x 8.0)
	S18 = { "mantis", 5.4, 7.0, 6.2, "claws", "479678", "1B5143", "C9D9B3", "facet", "scythes" },
	S19 = { "owl", 5.6, 6.5, 4.9, "eyes", "DFEAF1", "3A4F6A", "81CCF8", "owl", "stoneLens" },
	S20 = { "gazelle", 4.5, 8.0, 7.2, "horns", "BD905D", "264963", "AFC4CA", "almond", "rainMane" },
	S21 = { "wombat", 6.4, 4.7, 7.2, "fore", "AD7744", "3B424C", "D8AF79", "brow", "basalt" },
	S22 = { "cricket", 5.0, 5.8, 7.2, "back", "31584D", "192D38", "BA8654", "oval", "dials" },
	S23 = { "newt", 5.0, 4.3, 8.1, "gills", "8881A5", "4A526A", "C8DF83", "glint", "pods" },
	S24 = { "puffin", 7.6, 5.9, 5.0, "wings", "313849", "EEF3F7", "9CDFEF", "mask", "shelves" },
	S25 = { "spider", 7.4, 4.9, 6.8, "claws", "253651", "152439", "D1A05B", "cluster", "net" },
	S26 = { "hare", 4.3, 7.3, 7.1, "heel", "CD9B78", "705048", "56B8A6", "glint", "tassel" },
	S27 = { "whale", 11.2, 14.4, 20.0, "blowhole", "354C84", "263252", "D4AA70", "calm", "bellTail", true }, -- owner 29 Nov: huge whale (DeepcallRig 11.16 x 14.39 x 19.99 studs)
	-- These three paint swatches reproduce the original face decal. SculptInkwake owns the shell and arm colors.
	S28 = { "octopus", 8.53, 6.1, 7.66, "jaw", "4E365D", "285E66", "94D8BE", "hooded", "suckers", true },
	S29 = { "lynx", 5.1, 6.9, 7.5, "fore", "A9BECF", "36465B", "8CD6F2", "almond", "ruff" },
	S30 = { "raptor", 9.5, 6.0, 5.9, "wings", "55708E", "27364D", "C99A54", "raptor", "fingered", true },
	S31 = { "beetle", 4.8, 4.8, 7.1, "lantern", "2B3D68", "172743", "8FD6FE", "glint", "lightPod" },
	S32 = { "mole", 5.9, 4.4, 7.2, "fore", "805B56", "4C5967", "F2A759", "small", "shovels" },
	S33 = { "tortoise", 6.8, 6.0, 7.7, "shell", "889173", "526477", "D5C6A6", "hooded", "cairn" },
	S34 = { "gazelle", 4.8, 8.1, 7.2, "horns", "95614C", "342939", "77D5CC", "almond", "beacons" },
	S35 = { "ibex", 5.5, 8.0, 7.3, "horns", "49545F", "253248", "BCD9F4", "brow", "dialHorns" },
	S36 = { "runner", 5.6, 6.5, 8.1, "heel", "CDA571", "654633", "59CDE4", "raptor", "heelSpur" },
	S37 = { "beetle", 6.3, 5.2, 7.3, "horns", "987E57", "384B4E", "CFBD80", "facet", "spade" },
	S38 = { "crane", 5.0, 8.3, 6.3, "jaw", "DDDECF", "56606D", "BC795A", "almond", "pendants" },
	S39 = { "crane", 4.8, 8.0, 6.8, "head", "91A39C", "485D57", "CC9F65", "small", "reeds" },
	S40 = { "weasel", 4.3, 4.4, 8.0, "tail", "9F745B", "3F3944", "5AAFAF", "small", "broadVane" },
	S41 = { "ray", 8.8, 3.5, 8.6, "nose", "35466E", "1F3957", "98DBD4", "calm", "crescent", true },
	S42 = { "raptor", 9.0, 5.1, 6.7, "tail", "4169A1", "283B63", "DABD74", "mask", "fork", true },
	S43 = { "lynx", 4.8, 6.1, 7.9, "fore", "394457", "293343", "B7D1E6", "almond", "eclipse" },
	S44 = { "loon", 4.7, 5.9, 7.2, "head", "343E58", "152C44", "B4D7DE", "calm", "throatRings", true },
	S45 = { "eel", 4.6, 4.1, 10.4, "jaw", "66547E", "3A3159", "EBDB91", "slit", "nodes", true },
	S46 = { "newt", 5.6, 4.3, 8.1, "gills", "DBAF9D", "845E77", "85D9E5", "smile", "prismGills" },
	S47 = { "bison", 6.5, 7.4, 8.1, "horns", "93624D", "533B35", "DAAF68", "brow", "sunHump" },
	S48 = { "weasel", 4.1, 4.7, 8.2, "fore", "424A58", "27394D", "B5E3FA", "mask", "brush" },
	S49 = { "hippo", 6.8, 5.8, 7.9, "jaw", "81788E", "454C70", "C6CCF1", "smile", "backShield" },
	S50 = { "gazelle", 6.3, 8.8, 7.5, "horns", "8F6355", "472E38", "D7AE70", "calm", "sevenBells" },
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
	L08 = { "bird", 5.6, 7.6, 6.8, "crest", "995750", "394564", "DAB062", "arch", "sickleFeathers" },
	L09 = { "seal", 4.9, 4.2, 7.8, "breast", "60778B", "3E5974", "A5E2F0", "calm", "glacierPlate" },
	L10 = { "marmot", 4.7, 5.7, 5.6, "fore", "8895A9", "455873", "80D8E8", "small", "slats" },
	L11 = { "bird", 7.0, 5.2, 4.7, "crest", "B6C8D6", "283C5D", "65DFFF", "glint", "wireLoops" },
	L12 = { "whale", 4.7, 4.3, 10.1, "head", "DFE7ED", "687C99", "A8D9F3", "small", "melon", true },
	L13 = { "owl", 10.0, 6.2, 5.0, "eyes", "E0EAF5", "303F65", "A9D7F3", "owl", "crystal", true },
	L14 = { "tortoise", 4.8, 4.3, 7.8, "shell", "B48055", "5C4637", "EBC780", "small", "bands" },
	L15 = { "lynx", 4.2, 6.6, 7.7, "fore", "C59268", "4A363A", "E3B661", "almond", "earTassels" },
	L16 = { "dragonfly", 10.4, 3.0, 8.3, "wings", "38686A", "23464D", "D7B570", "facet", "goldWings", true },
	L17 = { "rhino", 5.4, 5.5, 8.5, "horns", "728493", "425365", "DDB87A", "brow", "collar" },
	L18 = { "cicada", 8.8, 3.7, 6.1, "back", "9B7256", "474751", "DFB568", "oval", "amberRoof", true },
	F01 = { "lynx", 4.8, 6.8, 7.1, "fore", "9CABB1", "424958", "80CBBF", "almond", "wristCoils" },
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
