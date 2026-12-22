local React = require(game.ReplicatedStorage.Packages.React)

local e = React.createElement
local rgb = Color3.fromHex
local PaidArt = require(script.Parent.PaidShopArt)
local PackTextures = require(script.Parent.PackTextures)
local EditionArt = require(script.Parent.PaidEditionArt)
local PassArt = require(script.Parent.PaidPassArt)
local Lighting = require(script.Parent.ShopLighting)
local Holo = { aspect = 4 / 5, packAspect = 2 / 3 }

-- Pages follow the bake order: S01–S58, L01–L18, F01, then the shared back.
local pages = require(script.Parent.PetHoloTextures)
local frontSize = Vector2.new(252, 316)
local tallSize = Vector2.new(210, 316)
local tallInset = Vector2.new((frontSize.X - tallSize.X) / 2, 0)
local backSize = Vector2.new(252, 376)
local aliases = {
	Pangolin = "S01",
	Bat = "S02",
	Ram = "S03",
	Hare = "S04",
	Skunk = "S05",
	Fennec = "S06",
	Gecko = "S07",
	Badger = "S08",
	Fox = "S09",
	Quill = "S10",
	Frog = "S11",
	Turtle = "S12",
}
local ranges = {
	S = { first = 0, count = 58 },
	L = { first = 58, count = 18 },
	F = { first = 76, count = 1 },
}

local function tile(index)
	local slot = index % 12
	return pages[math.floor(index / 12) + 1], Vector2.new(slot % 4 * 256 + 2, math.floor(slot / 4) * 320 + 2)
end

local backImage, backOffset = tile(77)
local backHD = "rbxassetid://91993034910871"
-- Two centered 2:3 crops per page, with four pixels of edge bleed.
-- The binder atlas remains the fallback while a reveal page streams in.
local revealPages = {
	{ "rbxassetid://105008836470975", "S01", "S02" },
	{ "rbxassetid://76788914995308", "S03", "S04" },
	{ "rbxassetid://98441467576982", "S05", "S06" },
	{ "rbxassetid://79440658972743", "S07", "S08" },
	{ "rbxassetid://79245195019654", "S09", "S10" },
	{ "rbxassetid://70753148912283", "S11", "S12" },
	{ "rbxassetid://105806134199457", "S13", "S14" },
	{ "rbxassetid://109010471498502", "S15", "S16" },
	{ "rbxassetid://84336148001242", "S17", "S18" },
	{ "rbxassetid://131648175730449", "S19", "S20" },
	{ "rbxassetid://80916032125953", "S21", "S22" },
	{ "rbxassetid://108275214209279", "S23", "S24" },
	{ "rbxassetid://132630639096837", "S25", "S27" },
	{ "rbxassetid://95805062573657", "S28", "S29" },
	{ "rbxassetid://100613015916399", "S32" },
	{ "rbxassetid://117648236865386", "S37", "S41" },
	{ "rbxassetid://101995944909529", "S46", "S47" },
	{ "rbxassetid://91559579889038", "S48", "S49" },
	{ "rbxassetid://111150226939002", "S53", "S58" },
}
local reveal = {}
for _, page in revealPages do
	reveal[page[2]] = { page[1], Vector2.new(4, 4) }
	if page[3] then
		reveal[page[3]] = { page[1], Vector2.new(516, 4) }
	end
end

function Holo.initialImages()
	local wrapper = PackTextures.wrapper("Three Tempests")
	local opening = { wrapper }
	for _, id in { "F01", "L01", "L02", "L03" } do
		local portrait = PaidArt.front(id)
		table.insert(opening, portrait)
	end
	local images = { pages[1], backImage, backHD }
	-- PreloadAsync resolves each image in UI texture context. Only the preload call holds these labels.
	for _, uri in opening do
		local image = Instance.new("ImageLabel")
		image.Image = uri
		table.insert(images, image)
	end
	return images
end

function Holo.index(id)
	if type(id) ~= "string" then
		return nil
	end
	local kind, digits = string.match(aliases[id] or id, "^([SLF])(%d%d)$")
	local range = ranges[kind]
	local number = tonumber(digits)
	if not range or not number or number < 1 or number > range.count then
		return nil
	end
	return range.first + number - 1
end

function Holo.front(id, tall)
	local image, artOffset, artSize = PaidArt.front(id, tall)
	if image then
		return image, artOffset, artSize, true
	end
	image, artOffset, artSize = EditionArt.front(id, tall)
	if image then
		return image, artOffset, artSize, true
	end
	local pass = PassArt[id]
	if pass then
		if tall then
			-- Both full-bleed pass paintings are 768 by 960.
			return pass.image, Vector2.new(64, 0), Vector2.new(640, 960), true
		end
		return pass.image, pass.offset, pass.size, true
	end
	local printTile = tall and reveal[aliases[id] or id]
	if printTile then
		return printTile[1], printTile[2], Vector2.new(504, 756), true
	end
	return Holo.atlasFront(id, tall)
end

-- Every standard/limited species also has its own original scenic trading-card tile.
function Holo.atlasFront(id, tall)
	local index = Holo.index(id)
	if index == nil then
		return nil
	end
	local uri, offset = tile(index)
	if tall then
		return uri, offset + tallInset, tallSize
	end
	return uri, offset, frontSize
end

function Holo.hasBack()
	return backImage ~= nil
end

local function corner(radius)
	return e("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function Sheen(p)
	local root = React.useRef(nil)
	React.useEffect(function()
		if not p.sweep then return nil end
		local face = root.current
		local gradient = face.Spectrum
		return Lighting.animatePrint(face, function(now, _, quiet)
			-- Sweep the artwork, then leave a rest so the collector can read the print.
			local t = ((now + p.sweep * 0.13) % 4.1) / 1.15
			gradient.Offset = if quiet then Vector2.new(0.28, 0) else Vector2.new(-1.25 + math.min(t, 1) * 2.5, 0)
		end)
	end, { p.sweep })
	return e("Frame", {
		ref = root,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = p.transparency or 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, {
		Corner = corner(p.radius),
		Spectrum = e("UIGradient", {
			Rotation = -27,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb("B9B4D4")),
				ColorSequenceKeypoint.new(0.43, rgb("C5DEEA")),
				ColorSequenceKeypoint.new(0.51, rgb("FFFDF6")),
				ColorSequenceKeypoint.new(0.60, rgb("F1DCB4")),
				ColorSequenceKeypoint.new(1, rgb("DBBFCE")),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.29, 1),
				NumberSequenceKeypoint.new(0.49, 0.57),
				NumberSequenceKeypoint.new(0.53, 0.37),
				NumberSequenceKeypoint.new(0.59, 0.75),
				NumberSequenceKeypoint.new(0.74, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

function Holo.sheen(radius, transparency, sweep)
	return e(Sheen, { radius = radius, transparency = transparency, sweep = sweep })
end

function Holo.back()
	return e("ImageLabel", {
		Image = backImage,
		ImageRectOffset = backOffset,
		ImageRectSize = backSize,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = rgb("142844"),
		BorderSizePixel = 0,
	}, {
		Corner = corner(9),
		FullResolution = e("ImageLabel", {
			Image = backHD,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		}, { Corner = corner(9) }),
		Sheen = Holo.sheen(9),
	})
end

return Holo
