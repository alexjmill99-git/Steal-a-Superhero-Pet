local React = require(game.ReplicatedStorage.Packages.React)
local ContentProvider = game:GetService("ContentProvider")
local textures = require(script.Parent.PackRevealTextures)
local Contract = require(game.ReplicatedStorage.Shared.Net.FeedbackContract)

local Fx = {}
local CELL = 256
local GRID = 4
local BAKED_SCALE = CELL / (CELL - 6)
local FLIP_CURVE = 1 / 1.65
local center = Vector2.new(0.5, 0.5)
local looks = {
	Common = { light = "CommonLight", sparks = "CommonSparks", duration = 0.64, lead = 0.03 },
	Uncommon = {
		light = "CommonLight",
		sparks = "CommonSparks",
		duration = 0.64,
		lead = 0.03,
		tint = Color3.fromRGB(149, 255, 179),
	},
	Rare = { light = "RareLight", sparks = "RareSparks", duration = 0.86, lead = 0.055 },
	Legendary = { light = "LegendaryLight", sparks = "LegendarySparks", duration = 1.12, lead = 0.18 },
}
-- P4: Epic, Mythic and Secret reuse the approved Niagara sheets with their ring colour (a lighter
-- tone of the contract's rarity colour so the multiplied sheet stays bright). Legendary keeps its own.
local function tinted(base, rarity)
	local look = table.clone(base)
	look.tint = Contract.RarityColors[rarity]:Lerp(Color3.new(1, 1, 1), 0.45)
	return look
end
looks.Epic = tinted({ light = "RareLight", sparks = "RareSparks", duration = 0.98, lead = 0.09 }, "Epic")
looks.Mythic = tinted(looks.Legendary, "Mythic")
looks.Secret = tinted(looks.Legendary, "Secret")

local function sprite(name, position, size, z, tint)
	return React.createElement("ImageLabel", {
		AnchorPoint = center,
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		Image = textures[name] or "",
		ImageColor3 = tint,
		ImageRectSize = Vector2.new(CELL, CELL),
		Visible = false,
		ZIndex = z,
	})
end

local function show(label, progress, power, alpha, mirrored)
	local active = progress ~= nil and progress >= 0 and progress < 1
	local assigned = label.Image ~= ""
	-- Studio can defer ImageLabel loading until the label first enters the draw list.
	label.Visible = active and assigned
	if label.Visible then
		local frame = math.min(GRID * GRID - 1, math.floor(progress ^ power * GRID * GRID))
		local column = frame % GRID
		label.ImageTransparency = alpha
		label.ImageRectOffset =
			Vector2.new((column + (if mirrored then 1 else 0)) * CELL, math.floor(frame / GRID) * CELL)
		label.ImageRectSize = Vector2.new(if mirrored then -CELL else CELL, CELL)
	end
	if label.Visible and not label.IsLoaded then
		local status = ContentProvider:GetAssetFetchStatus(label.Image)
		return status ~= Enum.AssetFetchStatus.Failure and status ~= Enum.AssetFetchStatus.TimedOut
	end
	return assigned
end

function Fx.seamSprite()
	local width = 201 / 184 * BAKED_SCALE
	return sprite("FoilTension", UDim2.fromScale(0.5, 0.115), UDim2.fromScale(width, width * 640 / 944), 7)
end

function Fx.seam(label, progress, direction, reduced)
	local pose = if progress > 0.015 and progress < 1 then progress else nil
	return show(label, pose, 1, if reduced then 0.65 else 0, direction < 0)
end

function Fx.mouthSprites(x, y, width, height)
	local diameter = math.min(height * 0.92, width * 450 / 184 * BAKED_SCALE)
	local position = UDim2.fromOffset(x, y)
	local size = UDim2.fromOffset(diameter, diameter)
	return sprite("FoilFlash", position, size, 2), sprite("FoilFlecks", position, size, 5)
end

function Fx.mouth(light, sparks, age, direction, reduced)
	local progress = if age then age / 0.94 else nil
	local loaded
	if reduced then
		local still = if age and age >= 0 and age < 0.2 then 0.16 else nil
		loaded = show(light, still, FLIP_CURVE, if still then 0.6 + 0.4 * age / 0.2 else 1, false)
	else
		loaded = show(light, progress, FLIP_CURVE, 0, false)
	end
	show(sparks, if reduced then nil else progress, FLIP_CURVE, 0, direction < 0)
	return loaded
end

function Fx.cardSprites(rarity, x, y, height)
	local look = looks[rarity] or looks.Common
	local diameter = height * 435 / 252 * BAKED_SCALE
	local position = UDim2.fromOffset(x, y)
	local size = UDim2.fromOffset(diameter, diameter)
	return sprite(look.light, position, size, 3, look.tint), sprite(look.sparks, position, size, 5, look.tint)
end

function Fx.card(light, sparks, rarity, impactAge, reduced)
	local look = looks[rarity] or looks.Common
	local progress = if impactAge then (impactAge + look.lead) / look.duration else nil
	local loaded
	if reduced then
		local still = if impactAge
				and impactAge >= 0
				and impactAge < 0.24
			then (look.lead + 0.14) / look.duration
			else nil
		loaded = show(light, still, FLIP_CURVE, if still then 0.62 + 0.38 * impactAge / 0.24 else 1, false)
	else
		loaded = show(light, progress, FLIP_CURVE, 0, false)
	end
	show(sparks, if reduced then nil else progress, FLIP_CURVE, 0, false)
	return loaded
end

return Fx
