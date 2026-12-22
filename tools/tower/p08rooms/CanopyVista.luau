--!nonstrict
-- The grove on the other side of the glass uses the same bridge, roof tiles,
-- broadleaf trees and wooden supports as the walk through Bridge Village.
local C, A = CFrame.new, CFrame.Angles
return function(m, f, kit, r, side, depth, part, place)
	local u = depth / 87
	local compact = depth < 40
	local rng = Random.new(r * 7 + side * 392)
	local function block(name, x, y, z, w, h, d, hex)
		local p = part(m, name, f * C(x, y, -z * u), w, h, d * u, hex)
		p.CastShadow = false
		return p
	end
	local function tree(x, y, z, scale)
		local k = scale * (if compact then 0.56 else 1)
		place(m, kit.Broadleaf, f * C(x, y, -z * u) * A(0, rng:NextNumber(-0.65, 0.65), 0), k)
	end
	-- Interlocking columns of basalt with turf overhangs and a treeline
	-- at two elevations. All depths compress in the gap behind the portal.
	local n = math.ceil((r + depth * 0.72) / 37)
	for j = -n, n do
		local x = 37 * j + rng:NextNumber(-3, 3)
		local y = rng:NextNumber(21, 36)
		local z = if j % 2 == 0 then 61 else 64
		block("Bluff", x, y / 2 - 7, z, 42, y + 14, 7, if j % 2 == 0 then "51857E" else "548F8A")
		block("Outcrop", x - 8, y / 2 - 9, z - 4, 17, y + 9, 4, "458173")
		block("Moss", x, y - 1, z - 0.3, 43, 4, 9, "399258")
		block("Turf", x, y + 1.2, z, 44, 2.2, 10, "93D952")
		for k = -1, 1, 2 do
			tree(x + k * 10, y + 1, z, rng:NextNumber(0.53, 0.93))
		end
	end
	local center = if r == 112 then 9 elseif side == 1 then -28 else -8
	local endX = if compact then 40 else 46
	local bridgeScale = endX / 72
	local level = if side == 2 then 24 else 28
	-- A spillway opens in the middle shelf just beyond the hanging bridge.
	for _, x in { center - 118, center + 15, center + 133 } do
		local y = if x == center + 15 then 41 else 33
		block("FallsShelf", x, y / 2 - 6, 57, 42, y + 12, 6, "478880")
		block("Grass", x, y - 0.4, 57, 44, 2.8, 7, "76C952")
		block("Pool", x, y + 1.2, 56, 19, 1.4, 7, "63EBF3")
		block("Falls", x, y / 2 - 2, 52, 17, y + 7, 2.5, "45CFED")
		block("Chute", x - 2.2, y / 2 - 2, 51, 7.6, y + 7, 1.3, "91F8FC")
		block("Crest", x, y + 1.5, 52.5, 18, 1.6, 3.5, "DBFFFF")
		for _, s in { -1, 1 } do
			block("Rill", x + s * 7, y * 0.5, 50.7, 1.5, y + 2, 1.4, "D3FCFF")
			block("Ledge", x + s * 15, y / 2 - 6, 53, 10, y + 11, 10, "487067")
			block("Fern", x + s * 15, y, 53, 11, 3, 10.5, "76CC49")
			block("Rock", x + s * 18, y * 0.51, 47, 8, y * 0.68, 6, "56877C")
			block("Moss", x + s * 18, y * 0.85, 47, 9, 2.8, 7, "559F4E")
			block("Saplings", x + s * 18, y * 0.85 + 1.8, 47, 7.5, 1.3, 6.8, "ADE25E")
			tree(x + s * 14, y + 0.7, 55, 0.52)
			block("Glint", x + s * 4.4, y * (if s > 0 then 0.76 else 0.28), 50.2, 1.25, 9, 0.9, "E0FFFF")
		end
	end
	local station = f * C(center, level, -39 * u)
	place(m, kit.Bridge, station, bridgeScale)
	for _, s in { -1, 1 } do
		local x = center + s * endX
		local scale = if compact then 0.35 else 0.61
		local deck = f * C(x, level, -39 * u)
		block("Bark", x, level / 2 - 8, 40, 10, level + 16, 17, "75452E")
		block("Deck", x, level - 1, 39, scale * 48, 2.4, 29, "9D5E30")
		block("Gilt", x, level - 0.3, 24, scale * 47, 0.8, 1.5, "F9C254")
		place(m, kit.House, deck * A(0, -s * 0.22, 0), scale)
		tree(x + s * 11, level - 4, 48, 1.28)
		tree(x - s * 12, level - 5, 51, 0.86)
	end
	-- A lower course of treetops breaks up the base of the cliff.
	for j = -n, n do
		local x = j * 37 + 12
		local y = rng:NextNumber(-12, -4)
		block("LowBank", x, y - 7, 38, 39, 21, 12, "458B55")
		tree(x, y, 38, rng:NextNumber(0.7, 1.06))
		if j % 2 == 0 then
			tree(x + 17, y - 2, 34, rng:NextNumber(0.62, 0.9))
		end
	end
end
