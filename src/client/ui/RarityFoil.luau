-- One finish per physical print. The opening owns the clock and all instances.
-- The 4x4 sheets contain only the perimeter, never the species or its abilities.
local make = require(script.Parent.PackOpeningView).make
local H = Color3.fromHex
local white = H("FFFFFF")
local Foil = { crest = "rbxassetid://131194884747755" }

local function tones(...)
	local colors = { ... }
	local points = {}
	for i, color in colors do
		points[i] = ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color)
	end
	return ColorSequence.new(points)
end

local function style(index, sheet, ink, shade, highlight, duration, rays, turn)
	local color, dark, light = H(ink), H(shade), H(highlight)
	local glints = {}
	for i = 0, rays * 2 do
		local value = if i % 2 == 0 then 1 else 0.12
		glints[i + 1] = NumberSequenceKeypoint.new(i / (rays * 2), value)
	end
	return {
		index = index,
		texture = "rbxassetid://" .. sheet,
		color = color,
		letter = color:Lerp(white, 0.25),
		period = duration,
		turn = turn,
		shine = NumberSequence.new(glints),
		frame = tones(color, dark, color, light, color, dark, light, color),
		edge = tones(dark, color, light, color, dark),
		key = tones(light, color, dark, color, light),
	}
end

-- Crest cell, Niagara sheet, base, shadow, reflection, loop seconds, glints, direction.
local styles = {
	Common = style(0, "80484779080226", "B2BFD2", "8994A4", "EBF2FF", 9, 1, 1),
	Uncommon = style(1, "108969034568515", "41F776", "12914A", "AEFFC1", 6.9, 2, -1),
	Rare = style(2, "83119792988250", "1EC4FF", "046CEF", "BEFFFF", 5, 3, 1),
	Epic = style(3, "100633704409001", "C064FF", "8726E8", "FFCAFF", 4.4, 4, -1),
	Legendary = style(4, "111386514190441", "FFC321", "FF8E0F", "FFF69C", 3.9, 5, 1),
	Mythic = style(5, "132159519848425", "FF244C", "BC0739", "FF9E63", 3.1, 6, -1),
	God = style(6, "113221907443598", "FFF3B9", "E89F3A", "FFFFFF", 4, 4, 1),
	Secret = style(7, "79431150838101", "68F9EB", "281354", "FF9CF6", 3.3, 7, -1),
	Cosmic = style(8, "108233578361203", "978AFF", "4636DD", "FF8BFE", 3.7, 6, 1),
	Ancient = style(9, "123461335261725", "F29246", "A63B14", "FFDF92", 3.2, 8, -1),
	Sovereign = style(10, "135383859039423", "C68BFF", "8D3CCC", "FFE28D", 3.5, 5, 1),
	Apex = style(11, "137091617562746", "FF961E", "D43911", "FFDA55", 2.8, 3, -1),
	Clan = style(12, "74528645608644", "46FFB0", "00A36C", "D3FFF2", 4, 4, 1),
	Limited = style(13, "129243560492817", "FF67AC", "D5217C", "FFD8EA", 4, 2, -1),
	Creator = style(14, "101655727486228", "52DBFF", "1073BD", "FFE396", 3, 5, 1),
	Developer = style(15, "127969081227396", "CBB8FF", "7375DA", "FFFFFF", 3.6, 8, -1),
	Admin = style(16, "101695629636739", "FF4238", "B20B1C", "FFA996", 3.1, 4, 1),
	Exotic = style(17, "105225007225279", "24FFDE", "009D98", "FFD663", 3.2, 3, -1),
}
styles.Secret.frame = tones(H("FF4CA1"), H("FFCA57"), H("4AFFDA"), H("35AEFF"), H("BF5FFF"), H("FF4CA1"))
styles.Secret.edge = styles.Secret.frame
Foil.styles = styles

function Foil.mount(front, frame, rim, key, grating, flash, reduced)
	local function decal(name, z)
		return make("ImageLabel", front, {
			Name = name,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = z,
		})
	end
	local aura = decal("RarityAura", 22)
	aura.Position = UDim2.fromScale(0.5, 0.5)
	aura.Size = UDim2.fromScale(458 / 362, 660 / 543)
	aura.ImageRectSize = Vector2.new(256, 256)
	-- The same texture supplies both samples, including the 15 -> 0 seam.
	-- Interpolate on the render clock so even the slowest glows move smoothly.
	local nextAura = aura:Clone()
	nextAura.Name = "RarityAuraNext"
	nextAura.Parent = front
	local badge = decal("RarityCrest", 26)
	badge.Image = Foil.crest
	badge.ImageRectSize = Vector2.new(192, 96)
	badge.Position = UDim2.fromScale(0.5, 0.006)
	local neutral = { frame.Color, rim.Color, key.Color, grating.Color, grating.Transparency }
	local active, lastCell
	local function selectStyle(s)
		active, lastCell = s, nil
		frame.Color = if s then s.frame else neutral[1]
		rim.Color = if s then s.edge else neutral[2]
		key.Color = if s then s.key else neutral[3]
		grating.Color = if s then s.key else neutral[4]
		grating.Transparency = if s then s.shine else neutral[5]
		aura.Visible = s ~= nil
		nextAura.Visible = s ~= nil
		badge.Visible = s ~= nil and s.index ~= 0
		if s then
			aura.Image = s.texture
			nextAura.Image = s.texture
			badge.ImageRectOffset = Vector2.new((s.index % 5) * 200 + 4, math.floor(s.index / 5) * 104 + 4)
		end
	end

	return function(s, now, phase, tilt, dim)
		if active ~= s then
			selectStyle(s)
		end
		if not s then
			return
		end
		local u = (now * (if reduced then 0.28 else 1) / s.period + phase) % 1
		local angle = u * 2 * math.pi
		local wave = math.sin(angle)
		local pulse = 0.5 - 0.5 * math.cos(angle)
		local rotation = s.turn * 360 * u + tilt
		frame.Rotation = rotation
		rim.Rotation = 68 - rotation
		key.Rotation = rotation + 105
		grating.Rotation = 30 + 58 * wave * s.turn
		grating.Offset = Vector2.new(0.115 * math.sin(angle * 2), 0.065 * wave)
		flash.Rotation = 35 + tilt + 32 * wave
		flash.Offset = Vector2.new(0.66 * wave * s.turn, 0.11 * math.sin(2 * angle))
		local cell = math.floor(u * 16)
		if lastCell ~= cell then
			lastCell = cell
			aura.ImageRectOffset = Vector2.new((cell % 4) * 256, math.floor(cell / 4) * 256)
			local following = (cell + 1) % 16
			nextAura.ImageRectOffset = Vector2.new((following % 4) * 256, math.floor(following / 4) * 256)
		end
		local alpha = (1 - dim) * (if reduced then 0.45 else 0.98)
		local blend = u * 16 - cell
		aura.ImageTransparency = 1 - alpha * (1 - blend)
		nextAura.ImageTransparency = 1 - alpha * blend
		badge.ImageTransparency = dim
		local width = if s == styles.God then 0.37 else 0.34
		local height = width / 3
		local roll = 0
		if not reduced then
			if s == styles.Secret then
				height *= 1 - 0.74 * pulse ^ 20
			elseif s == styles.Epic then
				width *= 1 - 0.34 * wave ^ 2
			elseif s == styles.Limited then
				roll = 180 * (u * 2 - math.sin(2 * angle) / (2 * math.pi))
			elseif s == styles.Mythic or s == styles.Cosmic or s == styles.Creator then
				roll = 10 * wave
			end
			local scale = 1 + 0.09 * pulse
			width *= scale
			height *= scale
		end
		badge.Rotation = roll
		badge.Size = UDim2.fromScale(width, height)
	end
end

return Foil
