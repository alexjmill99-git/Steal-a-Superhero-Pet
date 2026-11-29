-- Transparent artwork for the opening. tools/bake_pack_foil.js registers each
-- curl pose to the same 256-wide wrapper instead of centering its trimmed bounds.
local assets = require(script.Parent.WorldOnePackAssets)
local Foil = {
	body = assets.SealedMystery,
	seal = assets.DispatchSeal,
	curl = assets.DispatchCurl,
	aspect = 640 / 944,
	sealHeight = 120 / 944,
}

-- Atlas X, Y, width, height, followed by the top-left in wrapper coordinates.
local poses = {
	{ 527, 901, 255, 45, 0, 1 },
	{ 2, 951, 256, 45, -1, 1 },
	{ 2, 901, 258, 46, -3, 0 },
	{ 264, 901, 259, 46, -4, 0 },
	{ 533, 844, 261, 48, -6, -2 },
	{ 268, 844, 261, 50, -6, -4 },
	{ 2, 844, 262, 53, -7, -7 },
	{ 530, 776, 261, 56, -6, -10 },
	{ 265, 776, 261, 59, -6, -13 },
	{ 2, 776, 259, 64, -4, -18 },
	{ 512, 691, 256, 69, -1, -23 },
	{ 255, 691, 253, 75, 2, -29 },
	{ 2, 691, 249, 81, 6, -35 },
	{ 705, 575, 243, 88, 12, -42 },
	{ 464, 575, 237, 96, 18, -50 },
	{ 230, 575, 230, 104, 25, -58 },
	{ 2, 575, 224, 112, 31, -66 },
	{ 629, 428, 218, 119, 37, -73 },
	{ 414, 428, 211, 127, 44, -81 },
	{ 205, 428, 205, 135, 50, -89 },
	{ 2, 428, 199, 143, 56, -97 },
	{ 724, 242, 192, 150, 63, -104 },
	{ 534, 242, 186, 158, 69, -112 },
	{ 350, 242, 180, 166, 75, -120 },
	{ 173, 242, 173, 174, 82, -128 },
	{ 2, 242, 167, 182, 88, -136 },
	{ 856, 2, 161, 190, 94, -144 },
	{ 698, 2, 154, 197, 101, -151 },
	{ 546, 2, 148, 204, 107, -159 },
	{ 400, 2, 142, 212, 113, -167 },
	{ 261, 2, 135, 220, 120, -175 },
	{ 128, 2, 129, 228, 126, -183 },
	{ 2, 2, 122, 236, 133, -191 },
}

function Foil.pose(sprite, fraction, direction, fly, fade)
	local pose = poses[math.round(math.clamp(fraction, 0, 1) * (#poses - 1)) + 1]
	local ax, ay, w, h, x, y = table.unpack(pose)
	local mirrored = direction < 0
	sprite.ImageRectOffset = Vector2.new(if mirrored then ax + w else ax, ay)
	sprite.ImageRectSize = Vector2.new(if mirrored then -w else w, h)
	local origin = if mirrored then 256 - x - w else x
	sprite.Size = UDim2.fromScale(w / 256, h / 256 * Foil.aspect)
	sprite.Position = UDim2.fromScale(
		origin / 256 + direction * (2 * fly + 1.35 * fly ^ 2),
		y / 256 * Foil.aspect - 1.35 * fly + 2.20 * fly ^ 2
	)
	sprite.Rotation = direction * 112 * fly
	sprite.ImageTransparency = fade
end

return Foil
