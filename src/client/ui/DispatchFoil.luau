-- Transparent artwork for the opening. tools/refit_pack_foil.py stretches the seal to the full
-- wrapper width and registers each curl pose to the same 256-wide wrapper.
local assets = require(script.Parent.WorldOnePackAssets)
-- Atlas page, atlas X, Y, width, height, then the top-left in 256-wide wrapper coordinates.
-- poses:begin (written by tools/refit_pack_foil.py)
local poses = {
	{ 2, 2, 857, 256, 48, 0, 0 },
	{ 2, 262, 857, 257, 48, -1, 0 },
	{ 2, 523, 857, 258, 48, -2, 0 },
	{ 2, 2, 909, 259, 48, -3, 0 },
	{ 2, 265, 909, 260, 48, -4, 0 },
	{ 2, 535, 803, 262, 49, -6, -1 },
	{ 2, 2, 803, 262, 50, -6, -2 },
	{ 2, 268, 803, 263, 50, -7, -2 },
	{ 2, 540, 745, 264, 51, -8, -3 },
	{ 2, 271, 745, 265, 52, -9, -4 },
	{ 2, 2, 745, 265, 54, -9, -6 },
	{ 2, 271, 683, 266, 55, -10, -7 },
	{ 2, 541, 683, 266, 55, -10, -7 },
	{ 2, 2, 683, 265, 58, -9, -10 },
	{ 2, 540, 616, 266, 59, -10, -11 },
	{ 2, 271, 616, 265, 61, -9, -13 },
	{ 2, 2, 616, 265, 63, -9, -15 },
	{ 2, 535, 542, 264, 65, -8, -17 },
	{ 2, 268, 542, 263, 68, -7, -20 },
	{ 2, 2, 542, 262, 70, -6, -22 },
	{ 2, 526, 460, 260, 73, -4, -25 },
	{ 2, 263, 460, 259, 76, -3, -28 },
	{ 2, 2, 460, 257, 78, -1, -30 },
	{ 2, 512, 369, 255, 81, 1, -33 },
	{ 2, 256, 369, 252, 84, 4, -36 },
	{ 2, 2, 369, 250, 87, 6, -39 },
	{ 2, 734, 262, 246, 91, 10, -43 },
	{ 2, 487, 262, 243, 95, 13, -47 },
	{ 2, 243, 262, 240, 99, 16, -51 },
	{ 2, 2, 262, 237, 103, 19, -55 },
	{ 2, 697, 140, 234, 107, 22, -59 },
	{ 2, 462, 140, 231, 111, 25, -63 },
	{ 2, 230, 140, 228, 115, 28, -67 },
	{ 2, 2, 140, 224, 118, 32, -70 },
	{ 2, 659, 2, 221, 123, 35, -75 },
	{ 2, 437, 2, 218, 126, 38, -78 },
	{ 2, 218, 2, 215, 130, 41, -82 },
	{ 2, 2, 2, 212, 134, 44, -86 },
	{ 1, 620, 825, 208, 138, 48, -90 },
	{ 1, 411, 825, 205, 142, 51, -94 },
	{ 1, 205, 825, 202, 146, 54, -98 },
	{ 1, 2, 825, 199, 150, 57, -102 },
	{ 1, 769, 652, 196, 154, 60, -106 },
	{ 1, 572, 652, 193, 158, 63, -110 },
	{ 1, 379, 652, 189, 162, 67, -114 },
	{ 1, 189, 652, 186, 165, 70, -117 },
	{ 1, 2, 652, 183, 169, 73, -121 },
	{ 1, 706, 459, 180, 173, 76, -125 },
	{ 1, 525, 459, 177, 177, 79, -129 },
	{ 1, 347, 459, 174, 181, 82, -133 },
	{ 1, 173, 459, 170, 185, 86, -137 },
	{ 1, 2, 459, 167, 189, 89, -141 },
	{ 1, 795, 244, 164, 193, 92, -145 },
	{ 1, 630, 244, 161, 197, 95, -149 },
	{ 1, 468, 244, 158, 201, 98, -153 },
	{ 1, 309, 244, 155, 205, 101, -157 },
	{ 1, 154, 244, 151, 207, 105, -160 },
	{ 1, 2, 244, 148, 211, 108, -164 },
	{ 1, 831, 2, 145, 215, 111, -168 },
	{ 1, 685, 2, 142, 219, 114, -172 },
	{ 1, 542, 2, 139, 223, 117, -176 },
	{ 1, 402, 2, 136, 227, 120, -180 },
	{ 1, 265, 2, 133, 231, 123, -184 },
	{ 1, 132, 2, 129, 234, 127, -188 },
	{ 1, 2, 2, 126, 238, 130, -192 },
}
-- poses:end
local Foil = {
	body = assets.SealedMystery,
	seal = assets.DispatchSeal,
	curl = assets.DispatchCurl,
	-- One atlas per ImageLabel, so scrubbing never swaps an image mid-peel.
	curls = { assets.DispatchCurl, assets.DispatchCurl2 },
	aspect = 640 / 944,
	sealHeight = 120 / 944,
}
Foil.lastPage = poses[#poses][1]

-- Places one pose. `fly` carries the freed strip away after the last corner lets go.
function Foil.place(sprite, pose, direction, fly, fade)
	local _, ax, ay, w, h, x, y = table.unpack(pose)
	local mirrored = direction < 0
	sprite.ImageRectOffset = Vector2.new(if mirrored then ax + w else ax, ay)
	sprite.ImageRectSize = Vector2.new(if mirrored then -w else w, h)
	local origin = if mirrored then 256 - x - w else x
	sprite.Size = UDim2.fromScale(w / 256, h / 256 * Foil.aspect)
	sprite.Position = UDim2.fromScale(
		origin / 256 + direction * (2.3 * fly + 1.2 * fly ^ 2),
		y / 256 * Foil.aspect - 1.5 * fly + 2.3 * fly ^ 2
	)
	sprite.Rotation = direction * 150 * fly
	sprite.ImageTransparency = fade
end

-- An ImageLabel's texture is only made ready once it is drawn. A label that is not showing a
-- pose stays in the draw list as a near-invisible speck, so the peel never waits on an atlas
-- when it crosses from one page to the other.
local function park(sprite)
	sprite.Visible = true
	sprite.Size = UDim2.fromOffset(2, 2)
	sprite.Position = UDim2.fromScale(0.5, 0.5)
	sprite.Rotation = 0
	sprite.ImageRectOffset = Vector2.new(0, 0)
	sprite.ImageRectSize = Vector2.new(2, 2)
	sprite.ImageTransparency = 0.98
end

-- Shows the pose for `fraction` on whichever of node.Curl1 / node.Curl2 holds its atlas.
function Foil.pose(node, fraction, direction, fly, fade)
	local pose = poses[math.round(math.clamp(fraction, 0, 1) * (#poses - 1)) + 1]
	for page = 1, #Foil.curls do
		local sprite = node["Curl" .. page]
		if page == pose[1] then
			sprite.Visible = true
			Foil.place(sprite, pose, direction, fly, fade)
		else
			park(sprite)
		end
	end
end

-- A fading copy of the freed strip a little earlier on its path.
function Foil.ghost(sprite, direction, fly, fade)
	sprite.Visible = fly > 0 and fade < 1
	if sprite.Visible then
		Foil.place(sprite, poses[#poses], direction, fly, fade)
	end
end

-- `gone` once the strip has flown off; before that both atlases stay warm.
function Foil.hide(node, gone)
	for page = 1, #Foil.curls do
		if gone then
			node["Curl" .. page].Visible = false
		else
			park(node["Curl" .. page])
		end
	end
end

return Foil
