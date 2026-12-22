--!nonstrict
-- Dry sandstone steps behind the blue channel. The arcade and the roofed
-- lookout use the same templates as the hall and its exterior.
local C, A = CFrame.new, CFrame.Angles
return function(m, f, kit, r, side, depth, part, place)
	local u = depth / 87
	local compact = depth < 40
	local rng = Random.new(r * 11 + side * 259)
	local function block(name, x, y, z, w, h, d, hex)
		local p = part(m, name, f * C(x, y, -z * u), w, h, d * u, hex)
		p.CastShadow = false
		return p
	end
	local function palm(x, y, z, s)
		place(m, kit.Palm, f * C(x, y, -z * u) * A(0, rng:NextNumber(-2, 2), 0), s * (if compact then 0.52 else 1))
	end
	local n = math.ceil((r + depth) / 47)
	for i = -n, n do
		local x = i * 47 + rng:NextNumber(-4, 4)
		local y = rng:NextNumber(13, 25)
		local z = if i % 2 == 0 then 59 else 63
		block("Sandstone", x, y / 2 - 10, z, 53, y + 20, 8, if i % 2 == 0 then "E5995E" else "FFC981")
		block("Ochre", x, y - 4, z - 0.5, 54, 2.9, 9.5, "CF7D4D")
		block("Shelf", x, y, z, 55, 3, 11, "FFDF9D")
		block("Buttress", x - 11, y / 2 - 9, z - 5, 17, y + 10, 9, "F5B371")
		if i % 3 ~= 1 then
			local h = rng:NextNumber(8, 14)
			block("Mesa", x + 3, y + h / 2, z, 27, h + 1, 7, "E8935A")
			block("Stratum", x + 3, y + h - 2, z, 28, 1.6, 8, "FFC880")
			block("Rim", x + 3, y + h, z, 31, 2.8, 9, "FFE09A")
			block("SunFace", x - 4, y + h * 0.45, z - 4.5, 7, h * 0.88, 4, "FFC072")
			block("SunFace", x + 12, y + h * 0.28, z - 4.7, 5, h * 0.65, 3, "CF7141")
			palm(x + 11, y + h + 0.7, z, 0.52)
			palm(x - 6, y + h + 0.7, z, 0.8)
		end
		palm(x + 18, y + 1, z, 0.48)
	end

	local center = if r == 112 then -26 elseif side == 1 then -17 else 20
	local size = if compact then 0.48 else 0.64
	local y = if r == 112 then 19.5 else 20
	local count = if compact then 7 else 9
	local step = 32 * size
	local length = count * step
	for i = 1, count do
		local x = center + (i - (count + 1) / 2) * step
		place(m, kit.Arch, f * C(x, y - 37.6 * size, -35 * u), size)
	end
	block("Aqueduct", center, y + 0.7, 35, length + 3, 2, 12, "F5BA65")
	block("Channel", center, y + 1.8, 35, length + 3, 1.5, 12.5, "118DA8")
	block("ChannelCap", center, y + 2.8, 35, length + 3, 1.2, 13, "77F7FF")
	for _, s in { -1, 1 } do
		local x = center + length * s / 2
		block("TowerPlinth", x, y / 2 - 4, 36, 20, y + 11, 22, "FFE2A4")
		block("TowerBand", x, y - 3, 36, 21, 2.5, 23, "DC8848")
		local k = if compact then 0.25 else 0.39
		local pivot = f * C(x, y + 1, -36 * u) * A(0, -s * 0.2, 0)
		place(m, kit.Watchtower, pivot * C(0, -5 * k, -83 * k), k)
	end
	local offset = if side == 1 then -1 else 1
	local lookout = center + offset * 5
	block("Island", lookout, 6, 52, 36, 40, 18, "FFB65B")
	block("IslandCap", lookout, 25, 52, 37, 3.5, 19, "FFE3A4")
	local k = if compact then 0.27 else 0.365
	place(m, kit.Watchtower, f * C(lookout, 25, -52 * u) * C(0, -5 * k, -83 * k), k)
	palm(lookout - 14, 26, 48, 0.78)
	palm(lookout + 14, 26, 49, 0.66)
	-- The blue sluices and their gold rims echo the channel at the player's feet.
	for _, s in { -1, 1 } do
		local x = center + s * step * 2.5
		block("Spout", x, y + 1, 27, 9, 4.2, 7, "115769")
		block("Brass", x, y + 2.6, 26, 9.8, 1.1, 7.7, "FFD669")
		block("Spillway", x, y + 3.2, 26, 6.4, 0.9, 8.6, "84F8FF")
		block("Spill", x, y * 0.5, 21.7, 6.5, y + 7, 1.7, "46CBE8")
		block("Foam", x - 2.1, y * 0.5, 20.8, 0.9, y + 7, 0.6, "C4FFFF")
		local ledge = center + s * step * 1.68
		block("Gallery", ledge, y + 6.5, 51, 18, 11, 13, "FFD587")
		block("Top", ledge, y + 12, 51, 20, 1.4, 14, "FAAC4D")
		block("Awning", ledge, y + 13, 51, 20.5, 1.4, 15, "078987")
		for j = -1, 1 do
			block("Opening", ledge + j * 5, y + 7, 44, 2.7, 5.8, 1.6, "195C7A")
		end
	end
	for i = -n, n do
		local x = i * 47 - 12
		block("LowTerrace", x, -4, 32, 49, 20, 12, "E6A452")
		block("Pool", x, 6, 32, 49, 1.5, 13, "4ADBE9")
		palm(x + 5, 6, 24, rng:NextNumber(0.58, 0.93))
	end
end
