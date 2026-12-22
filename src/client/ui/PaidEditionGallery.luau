-- Browse additional publisher editions. The film establishes prices and odds only for the main four-pack shop.
local React = require(game.ReplicatedStorage.Packages.React)
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local Offers = require(game.ReplicatedStorage.Shared.Products).Shop
local Card = require(script.Parent.PetCard)
local PassivePreview = require(script.Parent.PetPassivePreview)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Portrait = require(script.Parent.PetPortrait)
local Lighting = require(script.Parent.ShopLighting)
local e = React.createElement

local editions = {
	{ key = "Crown Vault", color = "2F548D" },
	{ key = "Canopy Signal", color = "28613F" },
	{ key = "Weatherfront", color = "744794" },
	{ key = "Night Sky", color = "3C437D" },
	{ key = "Limited pets", color = "8C493D" },
}
local singles = {
	{ id = "E01", name = "Hollowhoof", run = "999", power = "Lantern Stampede" },
	{ id = "E02", name = "Brickwright Beaver", run = "999", power = "Brickfall" },
	{ id = "E03", name = "Fission Newt", run = "1,499", power = "Twin Suns" },
	{ id = "E04", name = "Fracture Hound", run = "999", power = "Fracture Claw" },
	{ id = "E05", name = "Nullcrow", run = "666", power = "Shadow Talons" },
	{ id = "E06", name = "Cindermimic", run = "999", power = "Glitch Echo" },
}
local function label(value, x, y, w, h, size, color, center)
	return K.label(value, x, y, w, h, size, {
		TextWrapped = true,
		TextColor3 = color or Color3.new(1, 1, 1),
		TextXAlignment = if center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
	})
end
local function printArt(key, x, y, w, h)
	return e(Portrait, { id = "Pack", pack = key, x = x, y = y, w = w, h = h })
end
return function(p)
	local index, setIndex = React.useState(1)
	local selected, setSelected = p.preview, p.onPreview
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
		for _, outcome in pack.odds do
			local pet = Catalog.Pets[outcome.id]
			table.insert(items, { id = outcome.id, name = pet.name })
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
			level = 1,
		})
		rows.Name = label(selected.name, sx, 4, sw, 54, if sw < 185 then 19 else 24, K.colors.Sand)
		rows.Kind = label(
			if pack then edition.key .. " • Pack preview" else selected.run .. "-copy edition",
			sx,
			62,
			sw,
			42,
			16
		)
		if selected.power then
			rows.Power = label(selected.power, sx, 108, sw, 42, 17)
		end
		y = math.max(cardH, 150) + 8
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
				{ x = 3, y = 0, w = 68, h = 102, phase = index, art = printArt(edition.key, 0, 0, 68, 102),
					onClick = if p.unavailable("pack/" .. edition.key .. "/1") then nil else function()
						p.onOffer("pack/" .. edition.key .. "/1")
					end }
			)
			rows.Title = label(edition.key, 82, 2, contentW - 88, 36, 24, K.colors.Sand)
			local bw = (contentW - 92) / 3
			for i, quantity in { 1, 3, 10 } do
				local sku = "pack/" .. edition.key .. "/" .. quantity
				local status = p.unavailable(sku)
				rows["Offer" .. quantity] = M.button(status or quantity .. "× · R$ " .. Offers[sku].price, 82 + (i - 1) * bw, 39, bw - 3, 41, Lighting.priceColor(Offers[sku]),
					if status then nil else function()
						p.onOffer(sku)
					end, 13, { purchaseSpectrum = quantity == 10 })
			end
			y = 110
		end
		local cols = if contentW >= 640 then 5 elseif contentW >= 410 then 3 else 2
		local cellW = (contentW - 8 * (cols - 1)) / cols
		local cardW = math.min(cellW - 4, 150)
		local cardH = cardW / 0.8
		local cellH = cardH + (if pack then 46 else 79)
		for i, item in items do
			local x = ((i - 1) % cols) * (cellW + 8)
			local rowY = y + math.floor((i - 1) / cols) * cellH
			local sku = "edition/" .. item.id
			local status = if pack then nil else p.unavailable(sku)
			local function preview()
				setSelected(item)
			end
			local function buy()
				p.onOffer(sku)
			end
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
				caption = if pack then (("%.4f"):format(100 * Catalog.Chance(pack, pack.odds[i], p.luck)):gsub("0+$", ""):gsub("%.$", "")) .. "%" else nil,
				onClick = if pack then preview elseif status then nil else buy,
			})
			-- Only the named, finite-run editions are sold individually.
			-- Pack outcomes are odds previews with no separate purchase action.
			if not pack then
				rows[item.id .. "Price"] = M.button(status or "R$ " .. Offers[sku].price,
					x, rowY + cardH + 3, cellW, 32, Lighting.priceColor(Offers[sku]),
					if status then nil else buy, 15)
			end
			rows[item.id .. "Preview"] = M.button("Preview", x, rowY + cardH + (if pack then 3 else 39),
				cellW, 32, K.colors.Worlds, preview, 14)
		end
		y += math.ceil(#items / cols) * cellH
	end
	return K.frame(0, 0, w, h, {
		Corner = K.corner(10),
		Rail = if railW > 90 then e(Lighting.Marquee, { x = margin + 220, y = 12, w = railW, h = 18 }) else nil,
		Title = label("Collector editions", margin, 2, bodyW - 95, 40, 23, K.colors.Sand),
		Back = M.button(if selected then "Back" else "Shop", w - margin - 74, 5, 74, 32, K.colors.Worlds, p.onClose, 15),
		Tabs = K.frame(margin, header, bodyW, tabHeight, tabs),
		Catalog = M.scroll(margin, top, bodyW, h - top - 6, y + 5, rows),
	}, { Active = true, BackgroundTransparency = 0, BackgroundColor3 = K.colors.Shell, ZIndex = 12 })
end
