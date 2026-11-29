-- Shop presentation; prices are the filmed storefront's Robux amounts (A 01:18–01:58).
-- Previewing offers is available before their server products and pet assets ship.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Card = require(script.Parent.PetCard)
local PassivePreview = require(script.Parent.PetPassivePreview)
local PassiveCatalog = require(game.ReplicatedStorage.Shared.Pets.PetPassiveCatalog)
local Collection = require(script.Parent.PetCollection)
local Portrait = require(script.Parent.PetPortrait)
local PaidArt = require(script.Parent.PaidShopArt)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Lighting = require(script.Parent.ShopLighting)
local RewardArt = require(script.Parent.ShopRewardArt)
local Toasts = require(script.Parent.Parent.feedback.Toasts)

local e, c = React.createElement, K.colors
local player = Players.LocalPlayer
local rgb = Color3.fromHex
local left = Enum.TextXAlignment.Left
local limited = {
	{ key = "Three Tempests", prices = { 299, 599, 1099 }, ink = rgb("7543AA") },
	{ key = "Bell Tower Court", prices = { 149, 299, 749 }, ink = rgb("8B3D48") },
	{ key = "Polar Soundings", prices = { 129, 249, 649 }, ink = rgb("246888") },
	{ key = "Sunfoil Guild", prices = { 79, 159, 399 }, ink = rgb("946027") },
}
-- Direct, guaranteed level-10 alternatives shown in the reference publisher's product catalog.
local levelTen = { 599, 909, 1759, 299, 599, 989, 2129, 4969, 259, 519, 859, 1839, 4299, 159, 319, 529, 1579, 1579 }
local cardSignatures = {
	L01 = "Gilded spines volley from a ring of gates.",
	L02 = "A marked bill carves a crimson cleave.",
	L03 = "Blue and red charges meet in a violet sphere.",
	L04 = "Cheek rings breathe fire into a lava channel.",
	L05 = "A throat bell sends a purple shock wave through the wings.",
	L06 = "Twin gilt tusks punch through a cloud of gold dust.",
	L07 = "A hooded leap leaves a crescent reaper cut.",
	L08 = "Gold wing edges scatter a volley of dawn light.",
	L09 = "A broad frost blade crosses its armored chest.",
	L10 = "One raised paw shapes a glacial orb.",
	L11 = "A cyan command flash leaps between crown loops.",
	L12 = "Cold breath summons a translucent ice wyrm.",
	L13 = "Suspended ice claws rise around a crystal mantle.",
	L14 = "A plated shoulder punch opens a ring of gold.",
	L15 = "One foreleg draws a curved golden blade.",
	L16 = "Four wing roots discharge forked lightning.",
	L17 = "An armored titan charge shatters the ground.",
	L18 = "Clock-veined wings freeze fragments in midair.",
}
-- Recorded once-only HUD offer, with contents verified against the publisher product description.
local starterBundle = { title = "Starter cache", key = "Relay", qty = 3, price = 25, bundle = true }
local standard = {
	{ "Apprentice", 16 },
	{ "Relay", 49 },
	{ "Field", 69 },
	{ "Warden", 89 },
	{ "Horizon", 99 },
	{ "Meridian", 129 },
	{ "Zenith", 149 },
	{ "Nightwatch", 249 },
	{ "Orbit", 399 },
	{ "Crown", 599 },
}
local petPasses = {
	{ id = "P01", name = "Quasar Red Panda", move = "Quasar Core", price = 799, color = rgb("59427D") },
	{ id = "P02", name = "Spearwing Gyrfalcon", move = "Gilded Spearfall", price = 649, color = rgb("89602E") },
}
local boosts = {
	{
		name = "Double Damage",
		description = "2× damage on every hit",
		price = 189,
		icon = "Jab",
		color = rgb("924853"),
	},
	{
		name = "Double Luck",
		description = "2× odds for starred pets",
		price = 49,
		icon = "Pets",
		color = rgb("24755F"),
	},
	{
		name = "Double Boss Loot",
		description = "2× packs from each boss",
		price = 199,
		icon = "Rewards",
		color = rgb("937036"),
	},
	{
		name = "Server Luck",
		description = "2× luck for this server · 15 min",
		price = 199,
		icon = "Worlds",
		color = rgb("32667E"),
	},
}
local money = { { "+$25K", 49 }, { "+$150K", 199 }, { "+$1M", 699 } }
local rewards = {
	{ title = "+5K Power", price = 0, icon = "Power" },
	{ title = "+$15K", price = 9, icon = "Cash" },
	{ title = Catalog.Pets.S14.name, price = 19, id = Catalog.ViewKey("S14") },
	{ title = "Mystery Pack", price = 39, pack = "Mystery" },
	{ title = "+5K Power", price = 0, icon = "Power" },
}

local function label(value, x, y, w, h, size, color, align)
	return K.label(value, x, y, w, h, size, {
		TextXAlignment = align or Enum.TextXAlignment.Center,
		TextWrapped = true,
		TextColor3 = color or Color3.new(1, 1, 1),
	})
end

local function panel(x, y, w, h, color, children)
	children.Round = K.corner(10)
	children.Rim = K.stroke(color:Lerp(c.Sand, 0.43), 2)
	children.Shade = e("UIGradient", { Rotation = 18, Color = ColorSequence.new(Color3.new(1, 1, 1), rgb("8E9BB2")) })
	children.Pattern = if children.Lighting
		then nil
		else e("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = K.studs,
			ImageTransparency = 0.88,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(28, 28),
		}, { Round = K.corner(10) })
	return K.frame(x, y, w, h, children, { BackgroundColor3 = color, BackgroundTransparency = 0, ZIndex = 2 })
end

local function petCard(id, x, y, w, h, title, caption, click)
	return Card.compact({
		shopFinish = true,
		id = id,
		rarity = if Collection.species[id] then nil else "Exclusive",
		x = x,
		y = y,
		w = w,
		h = h,
		title = title,
		caption = caption,
		level = 1,
		onClick = click,
	})
end

local function wrapper(key, x, y, w, h)
	local image = PaidArt.wrapper(key)
	if image then
		return e("ImageLabel", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
		})
	end
	return e(Portrait, { id = "Pack", pack = key, x = x, y = y, w = w, h = h })
end

local function packDisplay(key, x, y, w, h, onClick)
	local imageH = math.min(h, w * 1.5)
	local imageW = imageH / 1.5
	return e(Lighting.Wrapper, {
		x = x + (w - imageW) / 2,
		y = y + (h - imageH) / 2,
		w = imageW,
		h = imageH,
		phase = #key * 0.71,
		onClick = onClick,
		art = wrapper(key, 0, 0, imageW, imageH),
	})
end

local function percent(value)
	return (string.format("%.4f", value * 100):gsub("0+$", ""):gsub("%.$", "")) .. "%"
end

local function cashPrice(amount)
	return "R$ " .. (tostring(amount):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse())
end

local function purchaseUnavailable()
	Toasts.Push("info", "This offer isn't on sale yet.", { key = "ShopOfferUnavailable" })
end

local function offerButton(key, caption, price, x, y, w, h, gift)
	local giftW = if gift then math.clamp(math.floor(w * 0.27), 32, 49) else 0
	local priceW = if gift then w - giftW - 4 else w
	return K.frame(x, y, w, h, {
		Price = e(K.Button, {
			x = 0,
			y = 0,
			w = priceW,
			h = h,
			color = c.Upgrades,
			activate = purchaseUnavailable,
			layers = {
				Cost = label(
					cashPrice(price),
					0,
					0,
					priceW,
					if caption then h * 0.64 else h,
					if priceW < 72 then 15 else 19
				),
				Quantity = if caption then label(caption, 0, h * 0.58, priceW, h * 0.41, 11) else nil,
			},
		}),
		Gift = if gift
			then e(K.Button, {
				x = priceW + 4,
				y = 0,
				w = giftW,
				h = h,
				color = c.Worlds,
				activate = gift,
				layers = {
					Art = K.icon("Rewards", 1, 0, giftW - 2, h * 0.70),
					Text = label("Gift", 0, h * 0.64, giftW, h * 0.36, 10),
				},
			})
			else nil,
	}, { Name = key, ZIndex = 4 })
end

local function stockText()
	local leftCount, total = workspace:GetAttribute("FeaturedCopiesLeft"), workspace:GetAttribute("FeaturedCopiesTotal")
	if type(leftCount) == "number" and type(total) == "number" then
		return ("%d / %d remaining"):format(math.max(0, leftCount), total)
	end
	return "1,499-copy edition"
end

local function featured(width, height, stock, inspect)
	local artW = math.clamp(width * 0.27, 80, 180)
	local narrow = width < 490
	local tx = artW + 14
	local detailsW = width - tx - 12
	local moves = Collection.species.F01.moves
	-- The featured pet's display name follows the catalogue (Razorlynx since the 28 November recast).
	local featuredName = Collection.species.F01.name
	local function open(gift)
		inspect({
			title = featuredName,
			id = "F01",
			price = 999,
			gift = gift,
			description = "Guaranteed featured pet  ·  " .. stock,
			signature = table.concat(moves, "  /  "),
		})
	end
	local function gift()
		open(true)
	end
	if not narrow then
		local moveW = math.floor(detailsW * 0.47)
		local rightX, rightW = tx + moveW + 6, detailsW - moveW - 6
		return panel(2, 0, width, height, rgb("645244"), {
			Lighting = e(Lighting.Shelf, { kind = "Featured" }),
			Card = petCard("F01", 5, 7, artW, height - 14, featuredName, "Limited", function()
				open(false)
			end),
			Basic = label("Basic attack", tx, 24, moveW, 24, 15, c.Sand),
			BasicName = K.label(moves[1], tx, 46, moveW, 35, 21, { TextScaled = true, TextWrapped = true }),
			Special = label("Special", tx, 92, moveW, 24, 15, c.Sand),
			SpecialName = K.label(moves[2], tx, 116, moveW, 38, 21, { TextScaled = true, TextWrapped = true }),
			Edition = label("LIMITED", rightX, 11, rightW, 35, 28, c.Cash),
			Name = label(featuredName, rightX, 48, rightW, 32, 23),
			Stock = label(stock, rightX, 83, rightW, 31, 16, c.Sand),
			Actions = offerButton("Featured", nil, 999, rightX, height - 54, rightW, 43, gift),
		})
	end
	return panel(2, 0, width, height, rgb("665140"), {
		Lighting = e(Lighting.Shelf, { kind = "Featured" }),
		Card = petCard("F01", 7, 7, artW, height - 14, featuredName, "Limited", function()
			open(false)
		end),
		Edition = label("LIMITED EDITION", tx, 9, detailsW, 19, 13, c.Cash, left),
		Name = label(featuredName, tx, 29, detailsW, 38, if narrow then 26 else 35, nil, left),
		Moves = label(table.concat(moves, "  /  "), tx, 70, detailsW, 28, if narrow then 15 else 19, c.Sand, left),
		Stock = label(stock, tx, 99, detailsW, 22, 14, nil, left),
		Actions = offerButton("Featured", nil, 999, tx, height - 51, math.min(232, detailsW), 41, gift),
	})
end

local function limitedRow(spec, width, luck, inspect)
	local key = spec.key
	local pack = Catalog.Packs[key]
	local n = #pack.odds
	local small = width < 440
	local columns = if small then math.min(3, n) else n
	local wrapW = if small then math.min(83, width * 0.20) else math.min(width * 0.24, 157)
	local available = width - wrapW - 26
	local tileW = math.min(128, (available - (columns - 1) * 5) / columns)
	local cardH = tileW * 1.25
	local rowCount = math.ceil(n / columns)
	local artH = math.max(102, rowCount * (cardH + 6) + 3)
	local height = 47 + artH + (if small then 61 else 63)
	local function detail(qty, price, gift, pet)
		inspect({ title = key, key = key, qty = qty, price = price, gift = gift, pet = pet })
	end
	local kids = {
		Name = label(key, 12, 4, width * 0.61, 34, if small then 19 else 26, nil, left),
		Draw = label("1 pet per pack", width * 0.61, 8, width * 0.38 - 7, 25, if small then 12 else 16, c.Sand),
		Lighting = e(Lighting.Shelf, { kind = key }),
		Wrapper = packDisplay(key, 8, 38, wrapW, artH, function()
			detail(1, spec.prices[1], false)
		end),
	}
	for i, outcome in pack.odds do
		local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
		local num = math.min(columns, n - row * columns)
		local groupW = num * tileW + (num - 1) * 5
		local px = width - 10 - groupW + col * (tileW + 5)
		-- The last outcome rises above its neighbours as in the source's stacked cards.
		local py = 41 + row * (cardH + 6) + (if i == n then 0 else 5)
		kids[outcome.id] = petCard(
			outcome.id,
			px,
			py,
			tileW,
			cardH,
			Catalog.Pets[outcome.id].name,
			percent(Catalog.Chance(pack, outcome, luck)),
			function()
				detail(1, spec.prices[1], false, outcome.id)
			end
		)
	end
	local gap = 6
	local groupW = (width - 20 - 2 * gap) / 3
	for i, qty in { 10, 3, 1 } do
		local price = spec.prices[4 - i]
		kids["Bundle" .. qty] = offerButton(
			"Bundle" .. qty,
			if qty == 1 then "1 pack" else qty .. " packs",
			price,
			10 + (i - 1) * (groupW + gap),
			height - 52,
			groupW,
			43,
			function()
				detail(qty, price, true)
			end
		)
	end
	return panel(2, 0, width, height, spec.ink, kids), height
end

local function petPassRow(width, inspect)
	local gap = 8
	local small = width < 520
	local cw = if small then width else (width - gap) / 2
	local ch = 151
	local rows = {}
	for i, pass in petPasses do
		local artW = math.min(cw * 0.36, 104)
		local tx, tw = artW + 12, cw - artW - 19
		local function open(gift)
			inspect({
				title = pass.name,
				gift = gift == true,
				id = pass.id,
				price = pass.price,
				description = "Permanent pet pass",
				signature = pass.move,
			})
		end
		rows[pass.id] = panel(
			if small then 2 else 2 + (i - 1) * (cw + gap),
			if small then (i - 1) * (ch + gap) else 0,
			cw,
			ch,
			pass.color,
			{
				Art = petCard(pass.id, 6, 5, artW, ch - 10, nil, nil, open),
				Name = label(pass.name, tx, 6, tw, 43, if cw < 345 then 17 else 20, nil, left),
				Move = label(pass.move, tx, 53, tw, 38, 15, c.Sand, left),
				Price = offerButton("Pass", nil, pass.price, tx, ch - 50, tw, 39, function()
					open(true)
				end),
			}
		)
	end
	local height = if small then 2 * ch + gap else ch
	return K.frame(0, 0, width + 4, height, rows), height
end

local function boostGrid(width, inspect)
	local cols = if width < 450 then 2 else 3
	local cw = (width - (cols - 1) * 7) / cols
	local ch = 156
	local kids = {}
	for i, offer in boosts do
		local function gift()
			inspect({
				title = offer.name,
				icon = offer.icon,
				price = offer.price,
				gift = true,
				description = offer.description,
			})
		end
		kids[offer.name] =
			panel(2 + ((i - 1) % cols) * (cw + 7), math.floor((i - 1) / cols) * (ch + 7), cw, ch, offer.color, {
				Icon = K.icon(offer.icon, (cw - 45) / 2, 4, 45, 42),
				Name = label(offer.name, 4, 45, cw - 8, 29, 17),
				Copy = label(offer.description, 6, 74, cw - 12, 33, 13, c.Sand),
				Price = offerButton("Price", nil, offer.price, 8, ch - 43, cw - 16, 36, if i < 4 then gift else nil),
			})
	end
	local h = math.ceil(#boosts / cols) * (ch + 7) - 7
	return K.frame(0, 0, width + 4, h, kids), h
end

local function standardGrid(width, inspect)
	local cols = if width < 500 then 3 else 5
	local cw = (width - (cols - 1) * 6) / cols
	local ch = math.min(190, cw * 1.42 + 46)
	local kids = {}
	for i, def in standard do
		local key, price = def[1], def[2]
		local function open()
			inspect({ title = key .. " Hero Pack", key = key, price = price, qty = 1 })
		end
		kids[key] = K.frame(2 + (i - 1) % cols * (cw + 6), math.floor((i - 1) / cols) * (ch + 6), cw, ch, {
			Wrapper = wrapper(key, 2, 2, cw - 4, ch - 43),
			Name = label(key, 2, ch - 66, cw - 4, 24, if cw < 115 then 14 else 17),
			Details = M.button("?", cw - 30, 1, 28, 28, c.Worlds, open, 17),
			Price = offerButton("Price", nil, price, 1, ch - 37, cw - 2, 34),
		})
	end
	local h = math.ceil(#standard / cols) * (ch + 6) - 6
	return K.frame(0, 0, width + 4, h, kids), h
end

local function bundleRow(width)
	local h = 145
	local artW = math.min(width * 0.30, 154)
	local tx, tw = artW + 15, width - artW - 26
	local cards = {}
	for i = 1, 3 do
		local spread = (i - 1) * artW * 0.13
		cards["Pack" .. i] = wrapper("Relay", spread, 10 + (3 - i) * 4, artW * 0.72, h - 20)
	end
	return panel(2, 0, width, h, rgb("476387"), {
		Packs = K.frame(5, 0, artW, h, cards),
		Name = label("Starter cache", tx, 5, tw, 33, 24, nil, left),
		Copy = label("3 Relay Hero Packs", tx, 40, tw, 23, 16, c.Sand, left),
		Bonus = label("+$50K cash and permanent 2× Power", tx, 65, tw, 31, 15, nil, left),
		Price = offerButton("StarterBundle", "One time", 25, tx, h - 45, math.min(tw, 152), 39),
	}),
		h
end

local function cashGrid(width)
	local cw = (width - 12) / 3
	local ch = 114
	local kids = {}
	for i, v in money do
		local amount, price = v[1], v[2]
		kids[amount] = panel(2 + (i - 1) * (cw + 6), 0, cw, ch, rgb("377760"), {
			Icon = K.icon("Cash", (cw - 45) / 2, 1, 45, 41),
			Name = label(amount, 3, 41, cw - 6, 29, 18),
			Price = offerButton("Price", nil, price, 6, 74, cw - 12, 34),
		})
	end
	return K.frame(0, 0, width + 4, ch, kids), ch
end

local function ladder(width, height, inspect)
	local rowH = math.clamp((height - 58) / 4.3, 66, 99)
	local rows = {}
	for i, step in rewards do
		local y = (i - 1) * (rowH + 9) + 2
		local aw = math.min(56, width * 0.32)
		local price = if step.price == 0 then "Free" else cashPrice(step.price)
		local function open()
			inspect({
				title = step.title,
				id = step.id,
				key = step.pack,
				icon = step.icon,
				price = step.price,
				description = if i == 1 then "First supply reward." else "Unlocked after the previous supply reward.",
			})
		end
		local ink = if step.icon == "Power"
			then rgb("764ABC")
			elseif step.icon == "Cash" then rgb("287849")
			elseif step.pack then rgb("303345")
			else rgb("325C94")
		rows["Reward" .. i] = panel(3, y, width - 14, rowH, ink, {
			Reward = if step.id
				then petCard(step.id, 4, 7, aw, rowH - 14)
				elseif step.pack then wrapper(step.pack, 3, 5, aw, rowH - 10)
				else RewardArt.icon(step.icon, 3, 8, aw, rowH - 16),
			Name = label(step.title, aw + 5, 3, width - aw - 24, rowH * 0.50, if width < 145 then 13 else 16),
			Price = M.button(
				price,
				aw + 5,
				rowH * 0.53,
				width - aw - 25,
				rowH * 0.39,
				if i == 1 then c.Upgrades else rgb("54617F"),
				if step.price == 0 then open else purchaseUnavailable,
				13
			),
		})
		if i < #rewards then
			rows["Next" .. i] = K.label("⌄", 3, y + rowH - 5, width - 14, 17, 14)
		end
	end
	return panel(0, 0, width, height, rgb("4F397A"), {
		Lighting = e(Lighting.Shelf, { kind = "Ladder" }),
		Head = label("Supply ladder", 5, 3, width - 10, 34, if width < 145 then 16 else 20, c.Sand),
		Rewards = M.scroll(3, 40, width - 6, height - 44, #rewards * (rowH + 9) + 2, rows),
	})
end

local function detailBody(item, width, height, luck, inspect)
	local kids = {}
	local y = 8
	local def = item.key and Catalog.Packs[item.key]
	local id = item.pet or item.id
	local reward = id and Collection.species[Catalog.ViewKey(id)]
	local aw = math.clamp(width * 0.28, 68, 128)
	local ah = aw * 1.25
	if id then
		kids.Art = petCard(
			Catalog.ViewKey(id),
			7,
			y,
			aw,
			ah,
			if reward then reward.name else item.title,
			if id == "F01" then "Limited" else nil
		)
	elseif item.key then
		kids.Art = packDisplay(item.key, 7, y, aw, ah)
	else
		kids.Art = K.icon(item.icon or "Shop", 7, y, aw, ah)
	end
	local tx, tw = aw + 20, width - aw - 32
	local title = if item.pet and reward then reward.name else item.title
	kids.Title = label(title, tx, y + 2, tw, 42, if width < 420 then 22 else 28, nil, left)
	local info = item.description
	if def then
		local qty = item.qty or 1
		info = ("%d %s · %d %s per pack"):format(
			qty,
			if qty == 1 then "pack" else "packs",
			def.draws,
			if def.draws == 1 then "pet" else "pets"
		)
		if item.pet then
			info = item.key .. "  ·  " .. (reward and reward.rarity or "Limited")
		end
	end
	kids.Description = label(info or "", tx, y + 45, tw, 40, 16, c.Sand, left)
	local signature = (if item.bundle and not item.pet then "+$50K cash and permanent 2× Power" else item.signature)
		or cardSignatures[item.pet or item.id]
		or (item.pet and reward and reward.moves and table.concat(reward.moves, "  /  "))
	if signature then
		kids.Move = label(signature, tx, y + 84, tw, 45, 15, c.Sand, left)
	end
	kids.Price = label(
		(if item.gift then "Gift  ·  " else "") .. (if item.price == 0 then "Free" else cashPrice(item.price)),
		tx,
		y + math.max(132, ah - 27),
		tw,
		29,
		19,
		c.Upgrades,
		left
	)
	y += math.max(161, ah + 4) + 9
	if id and PassiveCatalog.species[id] then
		local stageHeight = math.clamp(width * 0.36, 120, 190)
		kids.PetStage = e(PassivePreview, { id = id, x = 8, y = y, w = width - 19, h = stageHeight })
		y += stageHeight + 8
	end
	local limitedNumber = item.pet and tonumber(string.match(item.pet, "^L(%d%d)$"))
	if limitedNumber and levelTen[limitedNumber] then
		local directPrice = levelTen[limitedNumber]
		kids.Direct = M.button(
			"Guaranteed Lv10 " .. reward.name .. "  ·  " .. cashPrice(directPrice),
			8,
			y,
			width - 19,
			45,
			c.Pets,
			purchaseUnavailable,
			16
		)
		y += 55
	end
	if def then
		kids.Heading = label("Pack contents", 9, y, width - 18, 28, 19, nil, left)
		y += 29
		kids.OddsInfo = label(
			("Per draw · ×%s luck · duplicates possible"):format(tostring(luck)),
			9,
			y,
			width - 18,
			25,
			13,
			c.Sand,
			left
		)
		y += 28
		for _, outcome in def.odds do
			local pet = Catalog.Pets[outcome.id]
			local function viewPet()
				local revised = table.clone(item)
				revised.pet = outcome.id
				inspect(revised)
			end
			kids[outcome.id] = e("TextButton", {
				Position = UDim2.fromOffset(8, y),
				Size = UDim2.fromOffset(width - 19, 44),
				Text = "",
				AutoButtonColor = false,
				BackgroundColor3 = if outcome.starred then rgb("584873") else rgb("344456"),
				BorderSizePixel = 0,
				[React.Event.Activated] = viewPet,
			}, {
				Corner = K.corner(6),
				Pet = petCard(Catalog.ViewKey(outcome.id), 4, 2, 34, 40),
				Name = label(
					pet.name .. (if outcome.starred then " ★" else ""),
					46,
					3,
					width - 160,
					38,
					15,
					nil,
					left
				),
				Chance = label(
					percent(Catalog.Chance(def, outcome, luck)),
					width - 126,
					3,
					96,
					38,
					16,
					c.Sand,
					Enum.TextXAlignment.Right
				),
			})
			y += 48
		end
		kids.Foot = label("Displayed odds are rounded to four decimal places.", 9, y, width - 18, 28, 12, c.Sand, left)
		y += 31
	end
	kids.Status = label(
		if item.gift then "Gift preview · gifting is unavailable" else "Preview only · purchasing is unavailable",
		9,
		y,
		width - 18,
		34,
		14,
		c.Cash,
		left
	)
	return M.scroll(0, 0, width, height, y + 43, kids)
end

-- CanvasPosition uses viewport pixels while the catalog rows inherit the HUD's UIScale.
local function focusRow(frame, key)
	local row = frame:FindFirstChild(key)
	if row then
		local y = frame.CanvasPosition.Y + row.AbsolutePosition.Y - frame.AbsolutePosition.Y
		frame.CanvasPosition = Vector2.new(0, math.max(0, y - 4))
	end
end

return function(p)
	local item, setItem = React.useState(if p.route == "Starter cache" then starterBundle else nil)
	local showLadder, setLadder = React.useState(false)
	local showEditions, setEditions = React.useState(false)
	local stock, setStock = React.useState(stockText)
	local luck, setLuck = React.useState(function()
		return Catalog.Luck(player)
	end)
	local scroll = React.useRef(nil)
	local focus = React.useRef(
		if p.route == "Wallet"
			then "Cash"
			elseif p.route == "Starter cache" then "StarterBundle"
			else player:GetAttribute("ShopFocus")
	)
	local function close()
		if showEditions then
			setEditions(false)
		elseif item then
			setItem(nil)
		elseif showLadder then
			setLadder(false)
		else
			p.back()
		end
	end
	React.useEffect(function()
		p.backHandler.current = close
		return function()
			p.backHandler.current = nil
		end
	end)
	React.useEffect(function()
		local function updateStock()
			setStock(stockText())
		end
		local function updateLuck()
			setLuck(Catalog.Luck(player))
		end
		local changed = {
			workspace:GetAttributeChangedSignal("FeaturedCopiesLeft"):Connect(updateStock),
			workspace:GetAttributeChangedSignal("FeaturedCopiesTotal"):Connect(updateStock),
			workspace:GetAttributeChangedSignal("ServerLuck"):Connect(updateLuck),
			player:GetAttributeChangedSignal("PersonalLuck"):Connect(updateLuck),
			player:GetAttributeChangedSignal("LuckPotionUntil"):Connect(updateLuck),
		}
		-- Re-evaluate when a timed potion expires without a network delta.
		local alive = true
		local clock = task.spawn(function()
			while alive do
				task.wait(1)
				if alive then
					updateLuck()
				end
			end
		end)
		return function()
			alive = false
			task.cancel(clock)
			for _, connection in changed do
				connection:Disconnect()
			end
		end
	end, {})

	local w, h = M.bounds(p)
	if not p.compact then
		w = math.min(p.width - 26, w + math.clamp(w * 0.19, 136, 180))
	end
	local head = if p.compact then 46 else math.floor(h * 0.137)
	local x, y = 12, head + 9
	local bw, bh = w - 24, h - y - 10
	local lw = if p.compact then 0 else math.clamp(bw * 0.205, 132, 185)
	local mainW = bw - (if p.compact then 0 else lw + 10)
	local contentW = mainW - 11
	local catalog = React.useMemo(function()
		local cards = {}
		local cy = 4
		local function block(key, child, rh)
			cards[key] = K.frame(1, cy, contentW + 5, rh, { Content = child })
			cy += rh + 10
		end
		local function heading(title)
			cards["Label" .. title] = label(title, 5, cy, contentW - 8, 25, 15, c.Cash, left)
			cy += 28
		end
		block("F01", featured(contentW, 182, stock, setItem), 182)
		heading("Limited packs")
		for _, spec in limited do
			local tile, rh = limitedRow(spec, contentW, luck, setItem)
			block(spec.key, tile, rh)
		end
		block(
			"Editions",
			M.button("More editions  ›", 2, 0, contentW, 44, c.Pets, function()
				setEditions(true)
			end),
			44
		)
		heading("Exclusive pet passes")
		block("PetPasses", petPassRow(contentW, setItem))
		heading("Passes & boosts")
		block("Boosts", boostGrid(contentW, setItem))
		heading("Hero packs")
		block("Standard", standardGrid(contentW, setItem))
		block("StarterBundle", bundleRow(contentW))
		heading("Cash")
		block("Cash", cashGrid(contentW))
		return { cards = cards, height = cy }
	end, { contentW, luck, stock })
	-- The ref runs when the animated shell actually mounts its body.
	local attach = React.useCallback(function(frame)
		scroll.current = frame
		if frame and focus.current then
			local key = focus.current
			focus.current = nil
			task.defer(function()
				if frame.Parent then
					focusRow(frame, key)
				end
				if player:GetAttribute("ShopFocus") == key then
					player:SetAttribute("ShopFocus", nil)
				end
			end)
		end
	end, {})
	React.useEffect(function()
		local sub = player:GetAttributeChangedSignal("ShopFocus"):Connect(function()
			local key = player:GetAttribute("ShopFocus")
			if key and scroll.current and scroll.current:FindFirstChild(key) then
				setItem(nil)
				setEditions(false)
				setLadder(false)
				focusRow(scroll.current, key)
				player:SetAttribute("ShopFocus", nil)
			end
		end)
		return function()
			sub:Disconnect()
		end
	end, {})
	local parts = {}
	local railX = head + (if p.compact then 84 else math.max(110, head * 1.8))
	local railWidth = w - railX - 68
	if railWidth > 76 then
		local railHeight = math.clamp(railWidth * 0.06, 11, 27)
		parts.Marquee = e(Lighting.Marquee, { x = railX, y = (head - railHeight) / 2, w = railWidth, h = railHeight })
	end
	local navH = if p.compact then 37 else 0
	local browsing = not item and not showEditions and not showLadder
	if p.compact then
		parts.LadderButton = M.button(
			if showLadder then "Return to shop" else "Supply ladder",
			x,
			y,
			bw,
			31,
			c.Pets,
			function()
				setItem(nil)
				setLadder(not showLadder)
			end,
			15
		)
	else
		parts.Ladder = K.frame(
			x + mainW + 10,
			y,
			lw,
			bh,
			{ Panel = ladder(lw, bh, setItem) },
			{ Interactable = browsing }
		)
	end
	parts.Catalog = e("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y + navH),
		Size = UDim2.fromOffset(mainW, bh - navH),
		CanvasSize = UDim2.fromOffset(0, catalog.height),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = c.Sand,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = browsing,
		ref = attach,
	}, catalog.cards)
	if showLadder and not item then
		parts.MobileLadder = K.frame(x, y + navH, bw, bh - navH, { Panel = ladder(bw, bh - navH, setItem) })
	end
	if item then
		local iw = mainW
		parts.Details = panel(x, y, iw, bh, rgb("28384D"), {
			Lighting = e(Lighting.Shelf, { kind = item.key or "Featured", key = item.pet or item.id or item.title }),
			Bar = label(if item.gift then "Gift details" else "Offer details", 10, 2, iw - 100, 35, 19, c.Sand, left),
			Back = M.button("Back", iw - 80, 3, 74, 32, c.Worlds, function()
				setItem(nil)
			end, 15),
			Body = K.frame(3, 43, iw - 6, bh - 47, {
				[item.pet or item.title] = detailBody(item, iw - 6, bh - 47, luck, setItem),
			}),
		})
	end
	if showEditions then
		parts.Editions = e(
			"Frame",
			{ Size = UDim2.fromScale(1, 1), ZIndex = 14, BackgroundColor3 = K.ink, BorderSizePixel = 0, Active = true },
			{
				Gallery = e(require(script.Parent.PaidEditionGallery), {
					width = w,
					height = h,
					compact = p.compact,
					onClose = function()
						setEditions(false)
					end,
				}),
			}
		)
	end
	return M.shell(p, "Shop", w, h, parts, close)
end
