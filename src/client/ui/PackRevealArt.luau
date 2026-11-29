local React = require(game.ReplicatedStorage.Packages.React)
local Kit = require(script.Parent.HudKit)
local Collection = require(script.Parent.PetCollection)
local Card = require(script.Parent.PetCard)
local Holo = require(script.Parent.PetHolo)
local Foil = require(script.Parent.DispatchFoil)
local Textures = require(script.Parent.PackTextures)
local Fx = require(script.Parent.PackRevealFx)

local Art = {}
local e = React.createElement
local rgb = Color3.fromHex
local center = Vector2.new(0.5, 0.5)
local unit = UDim2.fromScale
local white = Color3.new(1, 1, 1)
local navy = rgb("101C37")
local mint = rgb("84FFEF")
local gold = rgb("FFDC85")

local function gradient(first, last, rotation)
	return e("UIGradient", { Color = ColorSequence.new(first, last), Rotation = rotation })
end

local function plate(x, y, w, h, color, z, children, props)
	local base = {
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}
	for k, v in props or {} do
		base[k] = v
	end
	return e("Frame", base, children)
end

local function label(value, x, y, w, h, color, maxSize, extra)
	local props = {
		Text = value,
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundTransparency = 1,
		TextColor3 = color,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		ZIndex = 5,
	}
	for k, v in extra or {} do
		props[k] = v
	end
	return e("TextLabel", props, {
		Limit = e("UITextSizeConstraint", { MaxTextSize = math.max(10, math.round(maxSize)), MinTextSize = 5 }),
		Ink = e("UIStroke", { Color = navy, Thickness = 1.35 }),
	})
end

local function texture(file, x, y, w, h, color, opacity, z)
	return e("ImageLabel", {
		AnchorPoint = center,
		Position = unit(x, y),
		Size = unit(w, h),
		BackgroundTransparency = 1,
		Image = "rbxasset://textures/" .. file,
		ImageColor3 = color,
		ImageTransparency = 1 - opacity,
		ZIndex = z,
	})
end

function Art.backdrop(w, h)
	local radius = math.sqrt(w * w + h * h) * 0.59
	local rays = {}
	for i = 1, 12 do
		local angle = i * 30 + 7
		local rad = math.rad(angle)
		rays[i] = e("ImageLabel", {
			AnchorPoint = center,
			Position = UDim2.fromOffset(-math.sin(rad) * radius / 2, math.cos(rad) * radius / 2),
			Size = UDim2.fromOffset(radius * 0.245, radius + 2),
			Rotation = angle,
			BackgroundTransparency = 1,
			Image = "rbxasset://textures/triangle.png",
			ImageColor3 = white,
		}, { Fade = gradient(rgb("266076"), rgb("14213F"), 90) })
	end
	local parts = {
		Sky = gradient(rgb("152E49"), rgb("0C1027"), 75),
		Rays = plate(0.5, 0.52, 0, 0, navy, 1, rays, { BackgroundTransparency = 1 }),
		Light = texture("glow.png", 0.5, 0.52, h * 1.65 / w, 1.65, rgb("47BABA"), 0.36, 2),
	}
	for i = 1, 24 do
		local x, y = (i * 0.618034) % 1, (i * i * 0.141421) % 1
		local size = h * (if i % 4 == 0 then 0.016 else 0.008)
		parts["Star" .. i] = texture("sparkle.png", x, y, size / w, size / h, mint, 0.48, 3)
	end
	return plate(0, 0, 1, 1, white, 1, parts)
end

local function foil(image, height, z, visible, offset, rect)
	return e("ImageLabel", {
		Size = unit(1, height),
		BackgroundTransparency = 1,
		Image = image,
		ImageRectOffset = offset,
		ImageRectSize = rect,
		BorderSizePixel = 0,
		ZIndex = z,
		Visible = visible,
	})
end

function Art.wrapper(key)
	local uri, offset, rect = Textures.wrapper(key)
	return {
		Body = foil(uri, 1, 3, true, offset, rect),
		Seal = foil(Foil.seal, Foil.sealHeight, 4, true),
		Curl = foil(Foil.curl, Foil.sealHeight, 5, false),
		SeamLight = Fx.seamSprite(),
		Flare = plate(0, 0.116, 0.026, 0.018, gold, 6, nil, {
			AnchorPoint = center,
			Rotation = 45,
			BackgroundTransparency = 1,
		}),
	}
end

function Art.rays(color)
	local rays = {}
	for i = 1, 12 do
		local angle = i * math.pi / 6
		rays[i] = e("ImageLabel", {
			AnchorPoint = center,
			Position = unit(0.5 - math.sin(angle) * 0.25, 0.5 + math.cos(angle) * 0.25),
			Size = unit(0.15, 0.51),
			Rotation = math.deg(angle),
			BackgroundTransparency = 1,
			Image = "rbxasset://textures/triangle.png",
			ImageColor3 = color,
		}, { Fade = e("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.12, 1) }) })
	end
	return rays
end

function Art.rarityLetters(draw, ch)
	local word = string.upper(draw.rarity) .. "!"
	local rim = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	local letters = {}
	for i = 1, #word do
		letters["Letter" .. i] = label(string.sub(word, i, i), 0, 0, 1, 1, rim, ch * 0.13, {
			AnchorPoint = center,
			Size = UDim2.fromOffset(ch * 0.14, ch * 0.16),
		})
	end
	return letters
end

function Art.back(cw, ch)
	if Holo.hasBack() then
		return plate(0, 0, 1, 1, navy, 3, { Artwork = Holo.back() }, { BackgroundTransparency = 1 })
	end
	return plate(0, 0, 1, 1, white, 3, {
		Corner = Kit.corner(9),
		Edge = Kit.stroke(rgb("9BCCCD"), 2),
		Blue = gradient(rgb("205469"), rgb("17213D"), 67),
		Grain = e("ImageLabel", {
			Size = unit(1, 1),
			BackgroundTransparency = 1,
			Image = Kit.studs,
			ImageTransparency = 0.88,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(21, 21),
		}, { Corner = Kit.corner(9) }),
		Inset = plate(0.035, 0.027, 0.93, 0.946, navy, 2, {
			Round = Kit.corner(6),
			Line = Kit.stroke(rgb("4C929B"), 1.5),
		}, { BackgroundTransparency = 1 }),
		Crest = Kit.icon("Pets", 0, 0, cw * 0.52, ch * 0.40, {
			AnchorPoint = center,
			Position = unit(0.5, 0.48),
			Size = unit(0.76, 0.62),
			ImageColor3 = rgb("11192C"),
		}),
		Top = texture("sparkle.png", 0.5, 0.13, 0.14, 0.10, gold, 1, 3),
		Base = plate(0.49, 0.85, 0.022, 0.016, gold, 3, nil, { Rotation = 45 }),
		LeftLine = plate(0.28, 0.857, 0.16, 0.003, mint, 3),
		RightLine = plate(0.56, 0.857, 0.16, 0.003, mint, 3),
	})
end

function Art.front(draw, cw, ch)
	local pet = Collection.species[draw.id]
	local rarityColor = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	local stats =
		string.format("$%d/s  ·  ×%g", Collection.rate(draw.id, draw.level), Collection.power(draw.id, draw.level))
	return Card.face({
		id = draw.id,
		rarity = draw.rarity,
		level = draw.level,
		w = cw,
		h = ch,
		pack = true,
	}, {
		TextShadow = plate(0, 0, 1, 1, rgb("070D1D"), 4, {
			Corner = Kit.corner(7),
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.12),
					NumberSequenceKeypoint.new(0.16, 0.90),
					NumberSequenceKeypoint.new(0.24, 1),
					NumberSequenceKeypoint.new(0.68, 1),
					NumberSequenceKeypoint.new(0.84, 0.36),
					NumberSequenceKeypoint.new(1, 0.08),
				}),
			}),
		}),
		Name = label(pet.name, 0.05, 0.028, 0.90, 0.09, white, ch * 0.065),
		Level = if draw.level > 1 then label("Lv " .. draw.level, 0.08, 0.108, 0.84, 0.045, gold, ch * 0.037) else nil,
		Rarity = label(string.upper(draw.rarity), 0.07, 0.824, 0.86, 0.067, rarityColor, ch * 0.054),
		Stats = label(stats, 0.07, 0.894, 0.86, 0.065, white, ch * 0.045),
		New = if draw.new
			then plate(0.76, -0.032, 0.24, 0.075, rgb("E44667"), 7, {
				Round = Kit.corner(4),
				Edge = Kit.stroke(navy, 2),
				Word = label("NEW", 0.04, 0.02, 0.92, 0.96, white, ch * 0.047),
			}, { Rotation = 10 })
			else nil,
	})
end

function Art.burst(draw)
	local color = rgb(Collection.rims[draw.rarity] or Collection.rims.Common)
	local sparks = {
		Ring = e("Frame", {
			AnchorPoint = center,
			Position = unit(0.5, 0.5),
			Size = unit(1, 1),
			BackgroundTransparency = 1,
		}, { Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }), Edge = Kit.stroke(color, 3) }),
	}
	if draw.rarity ~= "Common" then
		sparks.Halo = plate(0.5, 0.5, 1.9, 1.9, color, 1, Art.rays(color), {
			AnchorPoint = center,
			BackgroundTransparency = 1,
		})
	end
	for i = 1, 9 do
		local angle = math.rad(i * 40 + 12)
		local size = if i % 3 == 0 then 0.16 else 0.08
		sparks["Spark" .. i] = texture(
			"sparkle.png",
			0.5 + 0.55 * math.cos(angle),
			0.5 + 0.55 * math.sin(angle),
			size,
			size,
			if i % 2 == 0 then gold else color,
			1,
			2
		)
	end
	return sparks
end

return Art
