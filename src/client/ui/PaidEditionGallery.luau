-- Browse additional publisher editions. The film establishes prices and odds only for the main four-pack shop.
local React = require(game.ReplicatedStorage.Packages.React)
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local Card = require(script.Parent.PetCard)
local PassivePreview = require(script.Parent.PetPassivePreview)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Art = require(script.Parent.PaidEditionArt)
local Lighting = require(script.Parent.ShopLighting)
local e = React.createElement

local editions = {
	{ key = "Crown Vault", color = "2F548D", prices = { 179, 349, 899 }, maxPrices = { 359, 719, 1189, 2559, 5969 } },
	{ key = "Canopy Signal", color = "28613F", prices = { 129, 249, 649 }, maxPrices = { 259, 519, 859, 1839, 4299 } },
	{
		key = "Weatherfront",
		color = "744794",
		prices = { 299, 799, 2499 },
		maxPrices = { 749, 1199, 1659, 2499, 5979 },
	},
	{ key = "Night Sky", color = "3C437D", prices = { 299, 799, 2499 }, maxPrices = { 749, 1199, 1659, 2499, 5979 } },
	{ key = "Limited pets", color = "8C493D" },
}
local singles = {
	{ id = "E01", name = "Hollowhoof", price = 499, run = "999", power = "Lantern Stampede" },
	{ id = "E02", name = "Brickwright Beaver", price = 899, run = "999", power = "Brickfall" },
	{ id = "E03", name = "Fission Newt", price = 699, run = "1,499", power = "Twin Suns" },
	{ id = "E04", name = "Fracture Hound", price = 749, run = "999", power = "Fracture Claw" },
	{ id = "E05", name = "Nullcrow", price = 666, run = "666", power = "Shadow Talons" },
	{ id = "E06", name = "Cindermimic", price = 599, run = "999", power = "Glitch Echo" },
}
local function label(value, x, y, w, h, size, color, center)
	return K.label(value, x, y, w, h, size, {
		TextWrapped = true,
		TextColor3 = color or Color3.new(1, 1, 1),
		TextXAlignment = if center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
	})
end
local function printArt(key, x, y, w, h)
	local image, offset, size = Art.wrapper(key)
	return e("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		Image = image,
		ImageRectOffset = offset,
		ImageRectSize = size,
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
	}, { Corner = K.corner(6) })
end
return function(p)
	local index, setIndex = React.useState(1)
	local selected, setSelected = React.useState(nil)
	local w, h = p.width, p.height
	local margin = 12
	local bodyW = w - 2 * margin
	local edition = editions[index]
	local pack = Catalog.Packs[edition.key]
	local header = 44
	local tabHeight = if w < 490 then 45 else 36
	local top = header + tabHeight + 10
	local items = {}
	if pack then
		for i, outcome in pack.odds do
			local pet = Catalog.Pets[outcome.id]
			table.insert(items, { id = outcome.id, name = pet.name, price = edition.maxPrices[i] })
		end
	else
		items = singles
	end
	local tabs = {}
	local tabW = (bodyW - 4 * (#editions - 1)) / #editions
	for i, row in editions do
		tabs[row.key] = M.button(
			row.key,
			(i - 1) * (tabW + 4),
			0,
			tabW,
			tabHeight,
			if i == index then K.colors.Shop else Color3.fromHex(row.color),
			function()
				setSelected(nil)
				setIndex(i)
			end,
			if w < 520 then 12 else 15
		)
	end
	local rows = {}
	local railW = bodyW - 312
	local y = 0
	local contentW = bodyW - 8
	if selected then
		local cardH = math.min(280, math.floor((h - top) * 0.72), math.floor(contentW * 0.52 / 0.8))
		local cardW = cardH * 0.8
		local sx = cardW + 18
		local sw = contentW - sx - 5
		rows.Card = Card.compact({
			shopFinish = true,
			id = selected.id,
			title = selected.name,
			w = cardW,
			h = cardH,
			rarity = "Exclusive",
			level = if pack then 10 else 1,
		})
		rows.Name = label(selected.name, sx, 4, sw, 54, if sw < 185 then 19 else 24, K.colors.Sand)
		rows.Kind = label(
			if pack then edition.key .. " • Guaranteed Lv10" else selected.run .. "-copy edition",
			sx,
			62,
			sw,
			42,
			16
		)
		rows.Price = label("R$ " .. selected.price, sx, 110, sw, 30, 22, K.colors.Upgrades)
		if selected.power then
			rows.Power = label(selected.power, sx, 146, sw, 42, 17)
		end
		y = math.max(cardH, 190) + 8
		local stageHeight = math.clamp(contentW * 0.34, 126, 190)
		rows.PetStage = e(PassivePreview, { id = selected.id, x = 1, y = y, w = contentW - 2, h = stageHeight })
		y += stageHeight + 8
		rows.Return = M.button("All " .. edition.key, 0, y, math.min(220, contentW), 36, K.colors.Worlds, function()
			setSelected(nil)
		end, 15)
		y += 44
	else
		if pack then
			rows.Wrapper = e(
				Lighting.Wrapper,
				{ x = 3, y = 0, w = 68, h = 102, phase = index, art = printArt(edition.key, 0, 0, 68, 102) }
			)
			rows.Title = label(edition.key, 82, 2, contentW - 88, 36, 24, K.colors.Sand)
			rows.Quote = label(
				("1 pack   R$ %d     •     3 packs   R$ %d     •     10 packs   R$ %d"):format(
					table.unpack(edition.prices)
				),
				82,
				37,
				contentW - 88,
				52,
				17
			)
			y = 110
		end
		local cols = if contentW >= 640 then 5 elseif contentW >= 410 then 3 else 2
		local cellW = (contentW - 8 * (cols - 1)) / cols
		local cardW = math.min(cellW - 4, 150)
		local cardH = cardW / 0.8
		local cellH = cardH + 43
		for i, item in items do
			local x = ((i - 1) % cols) * (cellW + 8)
			local rowY = y + math.floor((i - 1) / cols) * cellH
			rows[item.id] = Card.compact({
				shopFinish = true,
				id = item.id,
				x = x + (cellW - cardW) / 2,
				y = rowY,
				w = cardW,
				h = cardH,
				title = item.name,
				rarity = "Exclusive",
				level = 1,
				onClick = function()
					setSelected(item)
				end,
			})
			rows[item.id .. "Price"] = label(
				if pack then "Lv10   R$ " .. item.price else "R$ " .. item.price,
				x,
				rowY + cardH + 3,
				cellW,
				27,
				15,
				K.colors.Sand,
				true
			)
		end
		y += math.ceil(#items / cols) * cellH
	end
	return K.frame(0, 0, w, h, {
		Corner = K.corner(10),
		Rail = if railW > 90 then e(Lighting.Marquee, { x = margin + 220, y = 12, w = railW, h = 18 }) else nil,
		Title = label("Collector editions", margin, 2, bodyW - 95, 40, 23, K.colors.Sand),
		Back = M.button("Shop", w - margin - 74, 5, 74, 32, K.colors.Worlds, p.onClose, 15),
		Tabs = K.frame(margin, header, bodyW, tabHeight, tabs),
		Catalog = M.scroll(margin, top, bodyW, h - top - 6, y + 5, rows),
	}, { Active = true, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromHex("1D2C41"), ZIndex = 12 })
end
