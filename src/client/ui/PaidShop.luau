-- Shop presentation; prices are the filmed storefront's Robux amounts (A 01:18–01:58).
-- Previewing offers is available before their server products and pet assets ship.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local Products = require(ReplicatedStorage.Shared.Products)
local Offers = Products.Shop
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Card = require(script.Parent.PetCard)
local PassivePreview = require(script.Parent.PetPassivePreview)
local PassiveCatalog = require(game.ReplicatedStorage.Shared.Pets.PetPassiveCatalog)
local Collection = require(script.Parent.PetCollection)
local Portrait = require(script.Parent.PetPortrait)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Lighting = require(script.Parent.ShopLighting)
local RewardArt = require(script.Parent.ShopRewardArt)
local Sound = require(script.Parent.Parent.feedback.Sound)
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
local starterBundle = { title = "Starter pack", key = "Relay", qty = 3, price = 25, bundle = true, sku = "starter" }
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
	{ id = "P01", name = "Quasar Red Panda", move = "Quasar Core", price = 799, color = rgb("9951C6") },
	{ id = "P02", name = "Spearwing Gyrfalcon", move = "Gilded Spearfall", price = 649, color = rgb("D89236") },
}
local boosts = {
	{
		name = "Double Damage",
		description = "2× damage on every hit",
		price = 189,
		icon = "Jab",
		color = rgb("CE5374"),
	},
	{
		name = "Double Luck",
		description = "2× odds for starred pets",
		price = 49,
		icon = "Pets",
		color = rgb("159E76"),
	},
	{
		name = Offers["pass/boss"].name,
		description = Offers["pass/boss"].description,
		price = Offers["pass/boss"].price,
		icon = "Rewards",
		color = rgb("C68C25"),
	},
	{
		name = "Server Luck",
		description = "2× luck for this server · 15 min",
		price = 199,
		icon = "Worlds",
		color = rgb("267FBD"),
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
	children.Rim = children.Rim or K.stroke(K.ink, 2)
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

local luckTonic = require(ReplicatedStorage.Shared.Progression).PotionById.luck
local hudGifts = { ["Gift Power"] = "giftboost/power", ["Gift Cash"] = "giftboost/cash" }

local function unavailable(offer, target)
	if not offer or offer.blocked then
		return "Coming soon"
	end
	if offer.offSale then
		return "Off sale"
	end
	if offer.stock and offer.pet and workspace:GetAttribute("EditionCopiesLeft_" .. offer.pet) == 0 then
		return "Sold out"
	end
	if offer.step and (player:GetAttribute("SupplyStep") or 1) ~= offer.step then
		return "Locked"
	end
	if offer.starter and player:GetAttribute("StarterCacheOwned") then
		return "Already claimed"
	end
	if target and offer.factor and offer.factor ~= (target:GetAttribute("PaidBoost_" .. offer.boost .. "Tier") or 1) * 2 then
		return "Tier changed"
	end
	if offer.benefit == "boss" and (player:GetAttribute("PaidLuckEligible") ~= true
		or (target and target:GetAttribute("PaidLuckEligible") ~= true)) then
		return "Unavailable"
	end
	if target and offer.benefit and target:GetAttribute("OwnsPass_" .. offer.benefit) then
		return "Owned"
	end
	if
		(offer.chance or offer.benefit == "luck" or offer.luckFactor)
		and (
			player:GetAttribute("PaidLuckEligible") == false
			or (target and target:GetAttribute("PaidLuckEligible") == false)
		)
	then
		return "Unavailable"
	end
	return nil
end

-- Sample actual mounted price rectangles. Hidden ancestors and scrolled-out cards don't count.
local mounted = setmetatable({}, { __mode = "k" })
local function viewMarker(sku, x, y, w, h, recipient)
	return K.frame(x, y, w, h, {}, {
		ref = function(frame)
			if frame then
				mounted[frame] = { key = sku, recipient = recipient }
			end
		end,
	})
end

local function visiblePrice(frame)
	local point = frame.AbsolutePosition + frame.AbsoluteSize / 2
	if frame.AbsoluteSize.X <= 0 or frame.AbsoluteSize.Y <= 0 then
		return false
	end
	local node = frame
	while node do
		if node:IsA("ScreenGui") then
			return node.Enabled
		end
		if node:IsA("GuiObject") then
			if not node.Visible or not node.Interactable then
				return false
			end
			if node.ClipsDescendants or node:IsA("ScrollingFrame") then
				local offset = point - node.AbsolutePosition
				if
					offset.X < 0
					or offset.Y < 0
					or offset.X >= node.AbsoluteSize.X
					or offset.Y >= node.AbsoluteSize.Y
				then
					return false
				end
			end
		end
		node = node.Parent
	end
	return false
end

local function offerButton(key, caption, sku, x, y, w, h, checkout, giftSku, spectrum)
	local offer = Offers[sku]
	local status = unavailable(offer, player)
	local gift = giftSku and not unavailable(Offers[giftSku], nil)
	local giftW = if gift then math.clamp(math.floor(w * 0.27), 32, 49) else 0
	local priceW = if gift then w - giftW - 4 else w
	local costH = if caption then h * 0.60 else h
	local costSize = if priceW < 72 then 15 elseif priceW > 176 then 24 else 19
	return K.frame(x, y, w, h, {
		View = if not status then viewMarker(sku, 0, 0, priceW, h) else nil,
		Price = e(K.Button, {
			x = 0,
			y = 0,
			w = priceW,
			h = h,
			color = if status then c.Disabled else Lighting.priceColor(offer),
			purchaseSpectrum = spectrum,
			disabled = status ~= nil,
			activate = if status
				then nil
				else function()
					checkout(sku)
				end,
			layers = {
				Cost = label(
					status or cashPrice(offer.price),
					0,
					0,
					priceW,
					costH,
					math.min(costSize, math.floor(costH * 0.82)),
					if status then c.Sand else nil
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
				color = c.Pets,
				activate = function()
					checkout(giftSku)
				end,
				layers = {
					Art = K.icon("Rewards", 3, 2, giftW - 6, math.floor(h * 0.56)),
					Text = label("Gift", 0, math.floor(h * 0.59), giftW, math.ceil(h * 0.39), 10),
				},
			})
			else nil,
	}, { Name = key, ZIndex = 4 })
end

-- The price remains the sole gamepad selection for this offer. The art
-- accepts taps and clicks without adding another stop to the focus order.
local function artHit(sku, x, y, w, h, checkout)
	if unavailable(Offers[sku], player) then
		return nil
	end
	return e("TextButton", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
		Selectable = false, ZIndex = 6,
		[React.Event.Activated] = function()
			checkout(sku)
		end,
	})
end

local function stockText()
	local leftCount, total = workspace:GetAttribute("FeaturedCopiesLeft"), workspace:GetAttribute("FeaturedCopiesTotal")
	if type(leftCount) == "number" and type(total) == "number" then
		return ("%d / %d remaining"):format(math.max(0, leftCount), total)
	end
	return "1,499-copy edition"
end

local abilityArt = require(script.Parent.PetAbilityIcons).BySpecies.F01

local function fitted(text, x, y, w, h, color, align)
	return K.label(text, x, y, w, h, math.floor(h * 0.8), {
		TextScaled = true,
		TextWrapped = false,
		TextColor3 = color or Color3.new(1, 1, 1),
		TextXAlignment = align or Enum.TextXAlignment.Center,
	})
end

local function featured(width, height, stock, checkout)
	local artW = math.min(width * 0.35, height * 0.72)
	local tx = artW + 26
	local dw = width - tx - 14
	local moves = Collection.species.F01.moves
	local kids = {
		Lighting = e(Lighting.Shelf, { kind = "Featured" }),
		Card = K.frame(12, 10, artW, height - 20, {
			Face = petCard("F01", 0, 0, artW, height - 20, nil, nil, function()
				checkout("edition/F01")
			end),
		}, { Rotation = -5, ZIndex = 3 }),
		Badge = K.frame(tx, 10, dw * 0.44, height * 0.11, {
			Plate = K.plate(c.Cash, 6, true),
			Text = fitted("LIMITED EDITION", 4, 2, dw * 0.44 - 8, height * 0.11 - 4, K.ink),
		}, { Rotation = -3, ZIndex = 4 }),
		Stock = fitted(stock, tx + dw * 0.46, 10, dw * 0.54, height * 0.095, c.Sand),
		Name = fitted(
			string.upper(Collection.species.F01.name),
			tx,
			height * 0.18,
			dw,
			height * 0.218,
			rgb("FFF4CE"),
			left
		),
		Income = fitted(
			("$%gK/sec in your pen"):format(Catalog.Pets.F01.penCashPerSecond / 1000),
			tx,
			height * 0.408,
			dw,
			height * 0.099,
			c.Cash,
			left
		),
		Actions = offerButton(
			"Featured",
			nil,
			"edition/F01",
			tx,
			height * 0.725,
			dw,
			height * 0.215,
			checkout,
			"giftedition/F01"
		),
	}
	for i = 1, 2 do
		local pic = abilityArt[i]
		local x = tx + (i - 1) * dw * 0.49
		local d = math.min(dw * 0.115, height * 0.16)
		kids["Skill" .. i] = e("ImageLabel", {
			Image = pic.image,
			ImageRectSize = pic.rectSize,
			ImageRectOffset = pic.offset,
			Position = UDim2.fromOffset(x, height * 0.607 - d / 2),
			Size = UDim2.fromOffset(d, d),
			ZIndex = 4,
			BackgroundColor3 = K.ink,
		}, { Round = K.corner(50), Rim = K.stroke(c.Sand, 1.5) })
		kids["Move" .. i] = fitted(moves[i], x + d + 5, height * 0.554, dw * 0.49 - d - 10, height * 0.106, nil, left)
	end
	return panel(2, 0, width, height, c.Shop, kids)
end

local function starterTile(width, h, inspect, checkout, minAction)
	local fh = h * 0.35
	local fw = fh * 2 / 3
	local oddsH = math.max(26, minAction)
	local oddsW = math.max(52, oddsH)
	local kids = {
		Lighting = e(Lighting.Shelf, { kind = "Starter" }),
		ArtHit = artHit("starter", 0, 0, width - oddsW - 10, h * 0.76, checkout),
		Name = fitted("STARTER PACK", 9, h * 0.03, width - 18, h * 0.14),
		Copy = fitted("3 Relay Packs + $50K", 6, h * 0.545, width - 12, h * 0.098),
		Buff = fitted("Permanent 2× Power", 6, h * 0.654, width - 12, h * 0.084, rgb("FFF775")),
		Price = offerButton("Starter", "One time", "starter", 9, h * 0.766, width - 18, h * 0.19, checkout),
		Odds = M.button("Odds", width - oddsW - 7, h * 0.36 - oddsH / 2, oddsW, oddsH, c.Pets, function()
			inspect(starterBundle)
		end, 13),
	}
	for i = -1, 1 do
		kids["Relay" .. i] = K.frame((width - fw) / 2 + i * fw * 0.47, h * 0.179 + math.abs(i) * 4, fw, fh, {
			Cover = wrapper("Relay", 0, 0, fw, fh),
		}, { Rotation = i * 19, ZIndex = if i == 0 then 3 else 2 })
	end
	return panel(2, 0, width, h, c.Teal, kids)
end

local function limitedRow(spec, width, luck, checkout)
	local key = spec.key
	local pack = Catalog.Packs[key]
	local n = #pack.odds
	local small = width < 440
	local columns = if small then math.min(3, n) else n
	local wrapW = if small then math.min(83, width * 0.20) else math.min(width * 0.24, 157)
	local available = width - wrapW - 26
	local tileW = math.min(169, (available - (columns - 1) * 5 - math.max(0, width - 650) * 0.11) / columns)
	local cardH = tileW * 1.25
	local rowCount = math.ceil(n / columns)
	local artH = math.max(102, rowCount * (cardH + 6) + 3)
	local height = 47 + artH + (if small then 61 else 63)
	local function buyOne()
		checkout("pack/" .. key .. "/1")
	end
	-- Wide three-outcome spreads keep quantity choices beside the cards at all times.
	if width >= 700 and n == 3 then
		local h = math.clamp(math.floor(width * 0.225), 184, 242)
		local wrap = math.floor(width * 0.236)
		local prices = math.floor(width * 0.236)
		local area = width - wrap - prices - 24
		local kids = {
			Lighting = e(Lighting.Shelf, { kind = key }),
			Name = fitted(string.upper(key), 10, 9, wrap - 12, h * 0.115, c.Sand),
			Wrapper = packDisplay(key, 8, h * 0.2, wrap - 10, h * 0.63, buyOne),
			Draw = fitted("1 random pet per pack", 10, h * 0.862, wrap - 12, h * 0.087),
		}
		for i, outcome in pack.odds do
			local slot = area / 3
			local outcomeH = math.min((slot - 10) * 1.25, h * (if i == 3 then 0.84 else 0.76))
			local cardW = outcomeH * 0.8
			local cx = wrap + 5 + (i - 0.5) * slot
			local top = (h - outcomeH) / 2
			if i == 3 then
				kids.Prize = e(Lighting.Prize, { x = cx - cardW / 2 - 4, y = top - 4, w = cardW + 8, h = outcomeH + 8 })
			end
			kids[outcome.id] = petCard(
				outcome.id,
				cx - cardW / 2,
				top,
				cardW,
				outcomeH,
				Catalog.Pets[outcome.id].name,
				percent(Catalog.Chance(pack, outcome, luck)),
				buyOne
			)
		end
		for i, qty in { 1, 3, 10 } do
			local suffix = key .. "/" .. qty
			kids["Bundle" .. qty] = offerButton(
				"Bundle" .. qty,
				if qty == 1 then "1 pack" else qty .. " packs",
				"pack/" .. suffix,
				width - prices - 11,
				h * 0.065 + (i - 1) * h * 0.307,
				prices,
				h * 0.252,
				checkout,
				"giftpack/" .. suffix,
				qty == 10
			)
		end
		return panel(2, 0, width, h, spec.ink, kids), h
	end
	local gapWidth = width - 10 - columns * (tileW + 5) + 5 - (8 + wrapW)
	local kids = {
		Trail = if gapWidth >= 34
			then e(Lighting.Trail, {
				x = 8 + wrapW,
				y = 38,
				w = gapWidth,
				h = artH,
				kind = key,
			})
			else nil,
		Name = label(key, 12, 4, width * 0.61, 34, if small then 19 else 26, nil, left),
		Draw = label("1 pet per pack", width * 0.61, 8, width * 0.38 - 7, 25, if small then 12 else 16, c.Sand),
		Lighting = e(Lighting.Shelf, { kind = key }),
		Wrapper = packDisplay(key, 8, 38, wrapW, artH, buyOne),
	}
	for i, outcome in pack.odds do
		local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
		local num = math.min(columns, n - row * columns)
		local groupW = num * tileW + (num - 1) * 5
		local px = width - 10 - groupW + col * (tileW + 5)
		-- The last outcome rises above its neighbours as in the source's stacked cards.
		local py = 41 + row * (cardH + 6) + (if i == n then 0 else 5)
		if i == n then
			kids.Prize = e(Lighting.Prize, { x = px - 3, y = py - 3, w = tileW + 6, h = cardH + 6 })
		end
		kids[outcome.id] = petCard(
			outcome.id,
			px,
			py,
			tileW,
			cardH,
			Catalog.Pets[outcome.id].name,
			percent(Catalog.Chance(pack, outcome, luck)),
			buyOne
		)
	end
	local gap = 6
	local groupW = (width - 20 - 2 * gap) / 3
	for i, qty in { 1, 3, 10 } do
		local suffix = key .. "/" .. qty
		kids["Bundle" .. qty] = offerButton(
			"Bundle" .. qty,
			if qty == 1 then "1 pack" else qty .. " packs",
			"pack/" .. suffix,
			10 + (i - 1) * (groupW + gap),
			height - 52,
			groupW,
			43,
			checkout,
			"giftpack/" .. suffix,
			qty == 10
		)
	end
	return panel(2, 0, width, height, spec.ink, kids), height
end

local function petPassRow(width, checkout)
	local gap = 8
	local small = width < 520
	local cw = if small then width else (width - gap) / 2
	local ch = 151
	local rows = {}
	for i, pass in petPasses do
		local artW = math.min(cw * 0.36, 104)
		local tx, tw = artW + 12, cw - artW - 19
		rows[pass.id] = panel(
			if small then 2 else 2 + (i - 1) * (cw + gap),
			if small then (i - 1) * (ch + gap) else 0,
			cw,
			ch,
			pass.color,
			{
				Lighting = e(Lighting.Shelf, { kind = pass.id }),
				Art = petCard(pass.id, 6, 5, artW, ch - 10, nil, nil, function()
					checkout("pass/" .. pass.id)
				end),
				Name = label(pass.name, tx, 6, tw, 43, if cw < 345 then 17 else 20, nil, left),
				Move = label(pass.move, tx, 53, tw, 38, 15, c.Sand, left),
				Price = offerButton("Pass", nil, "pass/" .. pass.id, tx, ch - 50, tw, 39, checkout, "gift/" .. pass.id),
			}
		)
	end
	local height = if small then 2 * ch + gap else ch
	return K.frame(0, 0, width + 4, height, rows), height
end

local function boostGrid(width, inspect, checkout, minAction)
	local cols = if width < 450 then 2 else 3
	local cw = (width - (cols - 1) * 7) / cols
	local detailsH, priceH = math.max(24, minAction), math.max(36, minAction)
	local ch = 114 + detailsH + priceH
	local kids = {}
	for i, offer in boosts do
		local benefit = ({ "damage", "luck", "boss" })[i]
		local function open(gift)
			inspect({
				title = offer.name,
				icon = offer.icon,
				price = offer.price,
				gift = gift,
				sku = if benefit then (if gift then "gift/" else "pass/") .. benefit else "server",
				description = offer.description,
			})
		end
		kids[offer.name] =
			panel(2 + ((i - 1) % cols) * (cw + 7), math.floor((i - 1) / cols) * (ch + 7), cw, ch, offer.color, {
				Icon = e(Lighting.Spotlight, {
					x = (cw - 45) / 2,
					y = 4,
					w = 45,
					h = 42,
					d = 88,
					phase = i * 1.6,
					color = c.Sand,
					art = K.icon(offer.icon, 0, 0, 45, 42),
				}),
				ArtHit = artHit(if benefit then "pass/" .. benefit else "server", 0, 0, cw, 102, checkout),
				Name = label(offer.name, 4, 45, cw - 8, 29, 17),
				Copy = label(offer.description, 6, 74, cw - 12, 33, 13, c.Sand),
				Details = M.button("Details", 8, 104, cw - 16, detailsH, c.Worlds, function()
					open(false)
				end, 13),
				Price = offerButton(
					"Price",
					nil,
					if benefit then "pass/" .. benefit else "server",
					8,
					ch - priceH - 7,
					cw - 16,
					priceH,
					checkout,
					if benefit then "gift/" .. benefit else nil
				),
			})
	end
	local h = math.ceil(#boosts / cols) * (ch + 7) - 7
	if #boosts % cols == 1 and cols == 3 then
		kids.Panorama = K.frame(2 + cw + 7, h - ch, width - cw - 7, ch, {
			Art = e(Lighting.Panorama),
		})
	end
	return K.frame(0, 0, width + 4, h, kids), h
end

local packColors =
	{ "FF9044", "40EDFF", "D2FF69", "FFAD57", "A4EDFF", "56FFEC", "FFCC5E", "93ACFF", "FF674F", "FFEB79" }

local function standardGrid(width, inspect, checkout, minAction)
	local oddsH = math.max(31, minAction)
	local cols = if width < 500 then 3 else 5
	local cw = (width - (cols - 1) * 6) / cols
	local ch = math.min(222, cw * 1.42 + 78)
	local kids = {}
	for i, def in standard do
		local key, price = def[1], def[2]
		local function open()
			inspect({ title = key .. " Hero Pack", key = key, price = price, qty = 1, sku = "pack/" .. key .. "/1" })
		end
		kids[key] = K.frame(2 + (i - 1) % cols * (cw + 6), math.floor((i - 1) / cols) * (ch + 6), cw, ch, {
			Spot = e(Lighting.Spotlight, {
				x = 2,
				y = 2,
				w = cw - 4,
				h = ch - 67,
				d = math.min(cw, ch - 67),
				phase = i * 1.7,
				color = rgb(packColors[i] or "FFD776"),
			}),
			Wrapper = packDisplay(key, 2, oddsH + 5, cw - 4, ch - 70 - oddsH, function()
				checkout("pack/" .. key .. "/1")
			end),
			Name = label(
				key,
				2,
				ch - 66,
				cw - 4,
				24,
				if cw < 115 then 14 else 17,
				rgb(packColors[i] or "FFD776"):Lerp(Color3.new(1, 1, 1), 0.38)
			),
			Details = M.button("Odds", (cw - 65) / 2, 1, 65, oddsH, c.Worlds, open, 16),
			Price = offerButton("Price", nil, "pack/" .. key .. "/1", 1, ch - 37, cw - 2, 34, checkout),
		})
	end
	local h = math.ceil(#standard / cols) * (ch + 6) - 6
	return K.frame(0, 0, width + 4, h, kids), h
end

local function bundleRow(width, inspect, checkout)
	local h = 145
	local artW = math.min(width * 0.30, 154)
	local tx, tw = artW + 15, width - artW - 26
	local cards = {}
	for i = 1, 3 do
		local spread = (i - 1) * artW * 0.13
		cards["Pack" .. i] = e(Lighting.Wrapper, {
			x = spread,
			y = 10 + (3 - i) * 4,
			w = artW * 0.72,
			h = h - 20,
			phase = i * 1.4,
			art = wrapper("Relay", 0, 0, artW * 0.72, h - 20),
		})
	end
	return panel(2, 0, width, h, rgb("577CC8"), {
		Lighting = e(Lighting.Shelf, { kind = "Starter" }),
		Packs = e(K.Button, {
			x = 5,
			y = 0,
			w = artW,
			h = h,
			plain = true,
			color = c.Shop,
			layers = cards,
			activate = function()
				checkout("starter")
			end,
		}),
		Name = label("Starter pack", tx, 5, tw, 33, 24, nil, left),
		Copy = label("3 Relay Hero Packs", tx, 40, tw, 23, 16, c.Sand, left),
		Bonus = label("+$50K cash and permanent 2× Power", tx, 65, tw, 31, 15, nil, left),
		Price = offerButton("StarterBundle", "One time", "starter", tx, h - 45, tw * 0.58, 39, checkout),
		Details = M.button("Odds", tx + tw * 0.58 + 5, h - 45, tw * 0.42 - 5, 39, c.Worlds, function()
			inspect(starterBundle)
		end, 14),
	}),
		h
end

local function cashGrid(width, checkout)
	local cw = (width - 12) / 3
	local ch = 114
	local kids = {}
	for i, v in money do
		local amount = v[1]
		kids[amount] = panel(2 + (i - 1) * (cw + 6), 0, cw, ch, rgb("26986E"), {
			Icon = e(Lighting.Spotlight, {
				x = (cw - 45) / 2,
				y = 1,
				w = 45,
				h = 41,
				d = 82,
				phase = i * 1.8,
				color = c.Sand,
				art = RewardArt.icon("Cash", 0, 0, 45, 41),
			}),
			ArtHit = artHit("cash/" .. ({ 25000, 150000, 1000000 })[i], 0, 0, cw, 72, checkout),
			Name = label(amount, 3, 41, cw - 6, 29, 18),
			Price = offerButton("Price", nil, "cash/" .. ({ 25000, 150000, 1000000 })[i], 6, 74, cw - 12, 34, checkout),
		})
	end
	return K.frame(0, 0, width + 4, ch, kids), ch
end

local function ladder(width, height, inspect, checkout)
	local rowH = math.clamp((height - 58) / 4.3, 66, 99)
	local rows = {}
	for i, step in rewards do
		local y = (i - 1) * (rowH + 9) + 2
		local aw = math.min(56, width * 0.32)
		local sku = "ladder/" .. i
		local status = unavailable(Offers[sku], player)
		local price = if i < (player:GetAttribute("SupplyStep") or 1)
			then "Claimed"
			elseif status == "Locked" then "Locked · " .. (if step.price == 0
				then "Free"
				else cashPrice(step.price))
			else status or (if step.price == 0 then "Free" else cashPrice(Offers[sku].price))
		local function open()
			inspect({
				title = step.title,
				sku = "ladder/" .. i,
				id = step.id,
				key = step.pack,
				icon = step.icon,
				price = step.price,
				description = if i == 1 then "First supply reward." else "Unlocked after the previous supply reward.",
			})
		end
		local ink = if step.icon == "Power"
			then rgb("B051E7")
			elseif step.icon == "Cash" then rgb("23B67A")
			elseif step.pack then rgb("5C81DE")
			else rgb("269FCA")
		rows["Reward" .. i] = panel(3, y, width - 14, rowH, ink, {
			ArtHit = artHit(sku, 3, if step.pack then 37 else 5, aw, rowH - (if step.pack then 42 else 10), checkout),
			Reward = if step.id
				then petCard(step.id, 4, 7, aw, rowH - 14)
				elseif step.pack then wrapper(step.pack, 3, 5, aw, rowH - 10)
				else e(Lighting.Spotlight, {
					x = 3,
					y = 8,
					w = aw,
					h = rowH - 16,
					d = aw,
					color = c.Sand,
					phase = i,
					art = RewardArt.icon(step.icon, 0, 0, aw, rowH - 16),
				}),
			Name = label(step.title, aw + 5, 3, width - aw - 24, rowH * 0.50, if width < 145 then 13 else 16),
			Details = if step.pack then M.button("Odds", 4, 4, 52, 32, c.Worlds, open, 13) else nil,
			View = if not status and step.price > 0
				then viewMarker(sku, aw + 5, rowH * 0.53, width - aw - 25, rowH * 0.39)
				else nil,
			Price = M.button(
				price,
				aw + 5,
				rowH * 0.53,
				width - aw - 25,
				rowH * 0.39,
				if step.price == 0 then c.Upgrades else Lighting.priceColor(Offers[sku]),
				if status
					then nil
					else function()
						checkout(sku)
					end,
				13,
				{ free = step.price == 0 and status == nil }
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

local function supplyTrack(width, h, inspect, checkout, minAction)
	local oddsH = math.max(24, minAction)
	local active = player:GetAttribute("SupplyStep") or 1
	local lead = math.floor(width * 0.125)
	local gap = 13
	local cw = (width - lead - 4 * gap - 12) / 5
	local ch = h - 20
	local tiles = {
		Lighting = e(Lighting.Shelf, { kind = "Ladder" }),
		Head = fitted("SUPPLY", 6, h * 0.24, lead - 14, h * 0.23, c.Cash),
		Sub = fitted("LADDER", 6, h * 0.49, lead - 14, h * 0.2),
	}
	for i, step in rewards do
		local sku = "ladder/" .. i
		local status = unavailable(Offers[sku], player)
		local ready = not status
		local done = i < active
		local x = lead + (i - 1) * (cw + gap)
		local color = ({ c.Power, c.Upgrades, c.Worlds, c.Rewards, c.Power })[i]
		local d = math.min(ch - 8, math.max(cw * 0.34, if step.pack then minAction else 0))
		local tx, tw = d + 5, cw - d - 10
		local price = if step.price == 0 then "Free" else cashPrice(step.price)
		local content = {
			Spot = e(Lighting.Spotlight, {
				x = 3,
				y = (ch - d) / 2,
				w = d,
				h = d,
				d = d * 1.5,
				phase = i * 1.7,
				color = c.Sand,
				art = if step.icon then RewardArt.icon(step.icon, 0, 0, d, d) else nil,
			}),
			ArtHit = artHit(sku, 2, if step.pack then oddsH + 3 else 3, d, ch - (if step.pack then oddsH + 6 else 6), checkout),
			Name = fitted(step.title, tx, ch * 0.08, tw, ch * 0.28, c.Sand),
			View = if ready and step.price > 0 then viewMarker(sku, tx, ch * 0.45, tw, ch * 0.44) else nil,
		}
		if step.id then
			content.Pet = petCard(step.id, 2, 4, d, ch - 8)
		elseif step.pack then
			content.Wrapper = wrapper(step.pack, 1, oddsH + 3, d, ch - oddsH - 6)
			content.Odds = M.button("Odds", 1, 1, d, oddsH, c.Worlds, function()
				inspect({ title = step.title, key = step.pack, price = step.price, sku = sku, qty = 1 })
			end, 12)
		end
		if ready then
			content.Claim = M.button(
				price,
				tx,
				ch * 0.43,
				tw,
				ch * 0.44,
				if step.price == 0 then c.Robux else c.Cash,
				function()
					checkout(sku)
				end,
				math.clamp(tw * 0.17, 12, 18),
				{ free = step.price == 0 }
			)
			content.Rim = K.stroke(c.Cash, 3)
		else
			content.State = K.frame(tx, ch * 0.42, tw, ch * 0.47, {
				Round = K.corner(6),
				Lock = if not done then K.icon("Lock", 1, ch * 0.1, tw * 0.25, ch * 0.27) else nil,
				Text = fitted(
					if done then "Claimed" elseif status == "Locked" then price else status,
					if done then 2 else tw * 0.26,
					ch * 0.1,
					if done then tw - 4 else tw * 0.71,
					ch * 0.25
				),
			}, { BackgroundTransparency = 0.22, BackgroundColor3 = K.ink, ZIndex = 4 })
		end
		tiles["Reward" .. i] = panel(x, 9, cw, ch, if ready then color else color:Lerp(K.ink, 0.32), content)
		if i > 1 then
			tiles["Next" .. i] = label("›", x - gap - 2, 0, gap + 4, h, 26, c.Cash)
		end
	end
	return panel(0, 0, width, h, c.Pets, tiles)
end

-- Gift selection is the only step before requesting the native prompt.
local function recipients(sku, width, height, checkout, close)
	local rows, top, others = {}, 0, {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			table.insert(others, other)
		end
	end
	table.sort(others, function(a, b)
		return a.Name < b.Name
	end)
	for _, other in others do
		local boost = Offers[sku].boost
		local key = if boost then Products.NextBoost(other, boost, true) else sku
		local reason = if key then unavailable(Offers[key], other) else "MAX"
		local quote = if boost and key then (" · %d× R$%d"):format(Offers[key].factor, Offers[key].price) else ""
		rows[tostring(other.UserId)] = M.button(
			other.DisplayName .. " (@" .. other.Name .. ")" .. (if reason then " · " .. reason else quote),
			4, top, width - 16, 42, c.Worlds, if reason then nil else function()
				checkout(key, other.UserId)
				close()
			end, 15)
		top += 49
	end
	if top == 0 then
		rows.Empty = label("No other players in this server", 0, 8, width - 7, 44, 16)
	end
	return M.scroll(0, 0, width, height, top, rows)
end

local function detailBody(item, width, height, luck, inspect, checkout, device)
	local sku = item.sku
	local offer = if item.tonic
		then { price = luckTonic.robux, luckFactor = luckTonic.multiplier }
		else sku and Offers[sku]
	local kids = {}
	local y = 8
	local def = item.key and Catalog.Packs[item.key]
	-- The same pet can appear in multiple offers. Keep the original bundle and quantity.
	local function buyPack()
		checkout(sku)
	end
	local id = item.id
	local reward = id and (Collection.species[Catalog.ViewKey(id)] or Catalog.Pets[id])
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
		kids.Art = packDisplay(item.key, 7, y, aw, ah, buyPack)
	else
		kids.Art = K.icon(item.icon or "Shop", 7, y, aw, ah)
	end
	local tx, tw = aw + 20, width - aw - 32
	local title = item.title
	kids.Title = label(title, tx, y + 2, tw, 42, if width < 420 then 22 else 28, nil, left)
	local info = item.description
	if offer and offer.pct then
		local amount = math.max(offer.min, math.floor((player:GetAttribute("BatPower") or 0) * offer.pct / 100))
		info = ("+%d Power at current Power · %d%% · minimum +%d"):format(amount, offer.pct, offer.min)
	elseif offer and offer.serverLuck then
		local remaining = math.max(
			0,
			math.ceil(((workspace:GetAttribute("ServerLuckUntil") or 0) - workspace:GetServerTimeNow()) / 60)
		)
		info = "Adds 15 minutes of 2× starred odds for eligible players in this server · "
			.. remaining
			.. " min active"
	elseif offer and offer.boost and not item.bundle then
		info = "Permanent " .. offer.factor .. "× " .. offer.boost
	end
	if def then
		local qty = item.qty or 1
		info = ("%d %s · %d %s per pack"):format(
			qty,
			if qty == 1 then "pack" else "packs",
			def.draws,
			if def.draws == 1 then "pet" else "pets"
		)
	end
	kids.Description = label(info or "", tx, y + 45, tw, 40, 16, c.Sand, left)
	local signature = if item.bundle then "+$50K cash and permanent 2× Power" else item.signature or cardSignatures[id]
	if signature then
		kids.Move = label(signature, tx, y + 84, tw, 45, 15, c.Sand, left)
	end
	y += math.max(132, ah + 4) + 9
	if id and PassiveCatalog.species[id] then
		local stageHeight = math.clamp(width * 0.36, 120, 190)
		kids.PetStage = e(PassivePreview, { id = id, x = 8, y = y, w = width - 19, h = stageHeight })
		y += stageHeight + 8
	end
	if def then
		local input = game:GetService("UserInputService")
		device = device or input.PreferredInput
		local controller = device == Enum.PreferredInput.Gamepad
		local glyph = if controller then input:GetImageForKeyCode(Enum.KeyCode.ButtonA) else ""
		local verb = if device == Enum.PreferredInput.Touch then "Tap a row"
			elseif controller and glyph ~= "" then "Select a row"
			elseif controller then "Press " .. K.padLabel("ButtonA") .. " on a row"
			else "Click a row"
		local inset = if glyph ~= "" then 28 else 0
		if glyph ~= "" then
			kids.SelectIcon = e("ImageLabel", {
				Position = UDim2.fromOffset(9, y + 2), Size = UDim2.fromOffset(24, 24),
				Image = glyph, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit,
			})
		end
		local product = if item.bundle then "Starter pack" else "the pack"
		kids.Heading = label(verb .. " to buy " .. product, 9 + inset, y, width - 18 - inset, 28, 18, nil, left)
		y += 29
		kids.OddsInfo = label(
			("Random draw · ×%s luck · duplicates possible"):format(tostring(luck)),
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
			kids[outcome.id] = e("TextButton", {
				Position = UDim2.fromOffset(8, y),
				Size = UDim2.fromOffset(width - 19, 44),
				Text = "",
				AutoButtonColor = false,
				BackgroundColor3 = if outcome.starred then rgb("8851AA") else rgb("4274A4"),
				BorderSizePixel = 0,
				[React.Event.Activated] = buyPack,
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
	if offer and offer.benefit == "boss" then
		kids.BossInfo = label(
			"Your best packs fit first. A full bag keeps ties. Gifts and passes share one bonus slot.",
			9,
			y,
			width - 18,
			38,
			15,
			c.Sand,
			left
		)
		y += 42
		for _, chest in Catalog.Chests do
			local packs = Catalog.GuardianAward(chest.zone)
			local text = chest.boss .. " · " .. (if packs[1] == packs[2]
				then "6 " .. packs[1]
				else ("2 %s + 4 %s"):format(packs[1], packs[2]))
			kids["Boss" .. chest.zone] = label(text, 9, y, width - 18, 52, 14, c.Sand, left)
			y += 56
		end
	end
	if offer and (offer.benefit == "luck" or offer.serverLuck or offer.benefit == "boss" or offer.luckFactor) then
		kids.LuckTitle = label(
			if offer.benefit == "boss" then "Pet chances per wrapper draw" else "Starred pet chances with this boost",
			9,
			y,
			width - 18,
			32,
			16,
			c.Sand,
			left
		)
		y += 34
		for _, packKey in Catalog.PackOrder do
			local pack = Catalog.Packs[packKey]
			if pack.starredMass > 0 or offer.benefit == "boss" then
				kids["Odds " .. packKey] = M.button(
					pack.name .. " · Details",
					8,
					y,
					width - 19,
					34,
					c.Worlds,
					function()
						local preview = table.clone(item)
						preview.oddsPack = packKey
						inspect(preview)
					end,
					14
				)
				y += 38
				if item.oddsPack == packKey then
					for _, outcome in pack.odds do
						kids["Luck" .. outcome.id] = label(
							Catalog.Pets[outcome.id].name
								.. "  "
								.. percent(
									Catalog.Chance(
										pack,
										outcome,
										if offer.benefit == "boss" then luck else math.max(luck, offer.luckFactor or 2)
									)
								),
							12,
							y,
							width - 24,
							26,
							14,
							c.Sand,
							left
						)
						y += 26
					end
				end
			end
		end
	end
	if item.key == "Mystery" then
		for _, packKey in Catalog.PackOrder do
			local chance = Catalog.Mystery[packKey]
			if chance and chance > 0 then
				local pack = Catalog.Packs[packKey]
				kids["Tier" .. packKey] = label(
					pack.name .. " · " .. chance .. "% · " .. pack.draws .. " draws",
					9,
					y,
					width - 18,
					28,
					15,
					c.Sand,
					left
				)
				y += 28
				for _, outcome in pack.odds do
					kids[packKey .. outcome.id] = label(
						Catalog.Pets[outcome.id].name
							.. " · "
							.. percent(Catalog.Chance(pack, outcome, luck))
							.. " per draw in this pack",
						13,
						y,
						width - 26,
						26,
						13,
						c.Sand,
						left
					)
					y += 26
				end
			end
		end
	end
	return M.scroll(0, 0, width, height, y, kids)
end

-- CanvasPosition uses viewport pixels while the catalog rows inherit the HUD's UIScale.
local function focusRow(frame, key)
	local row = frame:FindFirstChild(key) or (key == "StarterBundle" and frame:FindFirstChild("F01"))
	if row then
		local y = frame.CanvasPosition.Y + row.AbsolutePosition.Y - frame.AbsolutePosition.Y
		frame.CanvasPosition = Vector2.new(0, math.max(0, y - 4))
	end
end

return function(p)
	local item, setItem = React.useState(if p.route == "Luck odds" then {
		title = luckTonic.name,
		tonic = true,
		price = luckTonic.robux,
		icon = "Pets",
		description = "1.5× starred pet chances for five minutes",
	} else nil)
	local audienceRevision, setAudienceRevision = React.useState(0)
	local gift, setGift = React.useState(nil)
	local sending = React.useRef(false)
	local live = p.roleSnapshot ~= nil
	React.useEffect(function()
		if not live or gift then
			return
		end
		local sent = {}
		local watcher = task.spawn(function()
			while true do
				task.wait(0.5)
				local folder = ReplicatedStorage:FindFirstChild("CommerceNet")
				local remote = folder and folder:FindFirstChild("VisibleOffers")
				if not remote then
					continue
				end
				local batch = {}
				for frame, entry in mounted do
					local key = entry.key
					if not frame.Parent then
						mounted[frame] = nil
					elseif not sent[key] and visiblePrice(frame) then
						local target = if entry.recipient then Players:GetPlayerByUserId(entry.recipient) else player
						local offer = Offers[key]
						if not target or unavailable(offer, target) then
							continue
						end
						if
							(offer.chance or offer.benefit == "luck" or offer.benefit == "boss")
							and (
								player:GetAttribute("PaidLuckEligible") ~= true
								or target:GetAttribute("PaidLuckEligible") ~= true
							)
						then
							continue
						end
						table.insert(batch, entry)
						sent[key] = true
						if #batch == 32 then
							break
						end
					end
				end
				if #batch > 0 then
					remote:FireServer(batch)
				end
			end
		end)
		return function()
			task.cancel(watcher)
		end
	end, { live, gift ~= nil })
	local checkout = React.useCallback(function(sku, recipientId)
		local offer = Offers[sku]
		if not live then
			Toasts.Push("info", "Choose the live profile to purchase.")
			return
		end
		local target = if recipientId then Players:GetPlayerByUserId(recipientId) else player
		if not target then
			Toasts.Push("warning", "That player has left the server.")
			return
		end
		local status = unavailable(offer, if offer and offer.gift and not recipientId then nil else target)
		if status then
			Toasts.Push("info", status)
			return
		end
		if offer.gift and not recipientId then
			setGift(sku)
			return
		end
		if sending.current then
			return
		end
		sending.current = true
		if recipientId and offer.price ~= 0 then
			Sound.Play("UIConfirm")
		end
		task.spawn(function()
			local amount = if offer.pct
				then math.max(offer.min, math.floor((target:GetAttribute("BatPower") or 0) * offer.pct / 100))
				else nil
			local ok, message = Roles.Buy({
				kind = "shop",
				key = sku,
				gift = recipientId,
				luck = Catalog.Luck(target),
				amount = amount,
			})
			sending.current = false
			-- The server emits purchase refusals. These two failures happen before a reply.
			if not ok and (message == "Store is loading" or message == "No reply from the store. Try again.") then
				Toasts.Push("warning", message)
			end
		end)
	end, { live })
	local showLadder, setLadder = React.useState(false)
	local showEditions, setEditions = React.useState(false)
	local editionPreview, setEditionPreview = React.useState(nil)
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
		if hudGifts[p.route] or p.route == "Luck odds" then
			return p.back()
		elseif gift then
			setGift(nil)
		elseif showEditions and editionPreview then
			setEditionPreview(nil)
		elseif showEditions then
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
		local function refreshAudience()
			setAudienceRevision(function(previous)
				return previous + 1
			end)
		end
		local changed = {
			Players.PlayerAdded:Connect(refreshAudience),
			Players.PlayerRemoving:Connect(refreshAudience),
			player.AttributeChanged:Connect(function(name)
				if
					name:sub(1, 9) == "OwnsPass_"
					or name:sub(1, 10) == "PaidBoost_"
					or name == "StarterCacheOwned"
					or name == "SupplyStep"
					or name == "PaidLuckEligible"
				then
					refreshAudience()
				end
				if name == "PaidLuckEligible" then
					updateLuck()
				end
			end),
			workspace:GetAttributeChangedSignal("FeaturedCopiesLeft"):Connect(updateStock),
			workspace:GetAttributeChangedSignal("FeaturedCopiesTotal"):Connect(updateStock),
			workspace:GetAttributeChangedSignal("ServerLuckUntil"):Connect(updateLuck),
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

	local pickingGift = gift ~= nil or hudGifts[p.route] ~= nil
	React.useEffect(function()
		if not pickingGift then
			return
		end
		local watchers = {}
		for _, other in Players:GetPlayers() do
			if other ~= player then
				table.insert(watchers, other.AttributeChanged:Connect(function(name)
					if name:sub(1, 9) == "OwnsPass_" or name:sub(1, 10) == "PaidBoost_" or name == "PaidLuckEligible" then
						setAudienceRevision(function(revision)
							return revision + 1
						end)
					end
				end))
			end
		end
		return function()
			for _, connection in watchers do
				connection:Disconnect()
			end
		end
	end, { pickingGift, audienceRevision })

	local currentTab, setCurrentTab = React.useState(if p.route == "Wallet" then 4 else 1)
	local w, h = M.bounds(p)
	if not p.compact then
		h = math.min(710, math.floor(p.height * 0.92))
		-- Leave a 116-unit compact menu rail and a gutter on wider canvases.
		-- The phone canvas also reaches 1200 virtual units on 4:3 tablets.
		local margins = if p.menuNav and p.width >= 1040 then 256 else 42
		w = math.floor(math.min(p.width - margins, h * 1.65, 1100))
	end
	local head = if p.compact then 46 else math.floor(h * 0.137)
	local x, y = 12, head + 8
	local bw, bh = w - 24, h - y - 10
	local wide = not p.compact and bw >= 756 and bh >= 424
	-- The full-screen shell adjusts again below the Roblox controls.
	local fit = if p.mobileFocus then M.mobileFit(p.width, p.height, p.menuInset or 0, w, h) else 1
	local minAction = math.min(64, math.ceil((p.minAction or 0) / fit))
	local trackH = if wide then math.max(minAction + 62, math.clamp(math.floor(bh * 0.18), 86, 112)) else 0
	local mainW = bw
	local contentW = mainW - 11
	local browseH = if wide then bh - trackH - 10 else bh
	local heroH = if wide
		then math.clamp(browseH - math.clamp(math.floor(contentW * 0.225), 184, 242) - 21, 178, 254)
		else 184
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
		local withStarter = wide and not player:GetAttribute("StarterCacheOwned")
		local sw = math.floor(contentW * 0.316)
		local fw = if withStarter or wide then contentW - sw - 10 else contentW
		block(
			"F01",
			K.frame(0, 0, contentW, heroH, {
				Pet = featured(fw, heroH, stock, checkout),
				More = if wide and not withStarter
					then K.frame(
						fw + 10,
						0,
						sw,
						heroH,
						{
							Art = e(Lighting.Panorama),
							Open = M.button("More editions", 9, heroH - 51, sw - 18, 41, c.Pets, function()
								setEditions(true)
							end, 18),
						},
						{ ClipsDescendants = true }
					)
					else nil,
				StarterBundle = if withStarter
					then K.frame(fw + 10, 0, sw, heroH, {
						Body = starterTile(sw, heroH, setItem, checkout, minAction),
					})
					else nil,
			}),
			heroH
		)
		if not wide and not player:GetAttribute("StarterCacheOwned") then
			block("StarterBundle", bundleRow(contentW, setItem, checkout))
		end
		for _, spec in limited do
			local tile, rh = limitedRow(spec, contentW, luck, checkout)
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
		block("PetPasses", petPassRow(contentW, checkout))
		heading("Passes & boosts")
		block("Boosts", boostGrid(contentW, setItem, checkout, minAction))
		heading("Hero packs")
		block("Standard", standardGrid(contentW, setItem, checkout, minAction))
		heading("Cash")
		block("Cash", cashGrid(contentW, checkout))
		return { cards = cards, height = cy }
	end, { contentW, heroH, wide, luck, stock, audienceRevision, checkout, minAction })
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
			if key and scroll.current and (scroll.current:FindFirstChild(key) or key == "StarterBundle") then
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
	local railX = head + (if p.compact then 82 else math.max(108, head * 1.8))
	local railWidth = w - railX - 66
	React.useEffect(function()
		if wide then
			setLadder(false)
		end
	end, { wide })
	-- A HUD gift needs a recipient only. Selecting a player starts the
	-- native prompt, without opening the store or a second confirmation.
	if hudGifts[p.route] then
		local sku = hudGifts[p.route]
		local width, height = math.min(w, 440), math.min(h, 340)
		return M.shell(p, p.route, width, height, {
			Recipients = K.frame(10, 56, width - 20, height - 66, {
				List = recipients(sku, width - 20, height - 66, checkout, close),
			}),
		}, close, "Rewards")
	end
	local browsing = not item and not showEditions and not showLadder
	local navH = if wide then 0 else 38
	if not wide and not item and not showEditions and not gift then
		parts.LadderButton = M.button(
			if showLadder then "Return to shop" else "Supply ladder",
			x,
			y,
			bw,
			31,
			if showLadder then c.Teal else c.Pets,
			function()
				setLadder(not showLadder)
			end,
			15
		)
	elseif wide and browsing then
		parts.Ladder = K.frame(
			x,
			y + bh - trackH,
			bw,
			trackH,
			{ Panel = supplyTrack(bw, trackH, setItem, checkout, minAction) },
			{ Interactable = not gift }
		)
	end
	if railWidth >= 268 and browsing and not gift then
		local tabs = {
			{ "Featured", "F01", "Shop", c.Rewards },
			{ "Packs", "Three Tempests", "Pets", c.Pets },
			{ "Passes", "Boosts", "Power", c.Worlds },
			{ "Cash", "Cash", "Cash", c.Teal },
		}
		local tw, th = (railWidth - 21) / 4, math.min(52, head - 11)
		local buttons = {}
		for i, tab in tabs do
			local chosen = currentTab == i
			local d = if tw >= 109 then math.min(th - 5, tw * 0.27) else 0
			buttons[tab[1]] = e(K.Button, {
				x = (i - 1) * (tw + 7),
				y = 0,
				w = tw,
				h = th,
				color = if chosen then c.Cash else tab[4],
				textured = true,
				activate = function()
					if scroll.current then
						focusRow(scroll.current, tab[2])
					end
					setCurrentTab(i)
				end,
				layers = {
					Icon = if d > 0 then K.icon(tab[3], 5, (th - d) / 2, d, d) else nil,
					Title = fitted(tab[1], d + 5, th * 0.25, tw - d - 10, th * 0.46),
					Line = if chosen
						then K.frame(
							8,
							th - 6,
							tw - 16,
							3,
							{ Round = K.corner(2) },
							{ BackgroundTransparency = 0, BackgroundColor3 = c.Sand, ZIndex = 5 }
						)
						else nil,
				},
			})
		end
		parts.Tabs = K.frame(railX, (head - th) / 2, railWidth, th, buttons, { ZIndex = 6 })
	end
	parts.Catalog = e("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y + navH),
		Size = UDim2.fromOffset(mainW, browseH - navH),
		CanvasSize = UDim2.fromOffset(0, catalog.height),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = c.Sand,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = browsing,
		Interactable = not gift,
		ref = attach,
		[React.Change.CanvasPosition] = function(frame)
			local packs = frame:FindFirstChild("Three Tempests")
			local passes = frame:FindFirstChild("PetPasses")
			local cash = frame:FindFirstChild("Cash")
			if packs and passes and cash then
				local top = frame.AbsolutePosition.Y + 12
				local bottom = frame.AbsolutePosition.Y + frame.AbsoluteSize.Y
				local active = if cash.AbsolutePosition.Y + cash.AbsoluteSize.Y <= bottom + 12
					then 4
					elseif passes.AbsolutePosition.Y <= top then 3
					elseif packs.AbsolutePosition.Y <= top then 2
					else 1
				if active ~= currentTab then
					setCurrentTab(active)
				end
			end
		end,
	}, catalog.cards)
	if showLadder and not item and not gift then
		parts.MobileLadder = K.frame(x, y + navH, bw, bh - navH, { Panel = ladder(bw, bh - navH, setItem, checkout) })
	end
	if item then
		local iw = mainW
		parts.Details = panel(x, y, iw, bh, rgb("426CA8"), {
			Lighting = e(Lighting.Shelf, { kind = item.key or "Featured", key = item.id or item.title }),
			Bar = label(if item.tonic or item.key then "Pack odds" else "Details", 10, 2, iw - 100, 35, 19, c.Sand, left),
			Back = M.button("Back", iw - 80, 3, 74, 32, c.Worlds, close, 15),
			Body = K.frame(3, 43, iw - 6, bh - 47, {
				[item.title] = detailBody(item, iw - 6, bh - 47, luck, setItem, checkout, p.device),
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
					onOffer = checkout,
					luck = luck,
					unavailable = function(sku)
						return unavailable(Offers[sku], player)
					end,
					preview = editionPreview,
					onPreview = setEditionPreview,
					onClose = close,
				}),
			}
		)
	end
	if gift then
		local gw = math.min(bw, 430)
		local benefit = Offers[gift].description
		local top = if benefit then 78 else 42
		parts.Gift = e("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(bw, bh),
			Active = true,
			BorderSizePixel = 0,
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.28,
			ZIndex = 15,
		}, {
			Picker = panel((bw - gw) / 2, 0, gw, bh, rgb("426CA8"), {
				Title = label(Offers[gift].name .. " · R$ " .. Offers[gift].price, 10, 2, gw - 94, 35, 16, c.Sand, left),
				Close = M.button("Close", gw - 78, 4, 69, 30, c.Worlds, function()
					setGift(nil)
				end, 14),
				Benefit = if benefit then label(benefit, 10, 38, gw - 20, 35, 16, c.Sand, left) else nil,
				Content = K.frame(3, top, gw - 6, bh - top - 3, {
					Body = recipients(gift, gw - 6, bh - top - 3, checkout, close),
				}),
			}),
		})
	end
	return M.shell(p, if p.route == "Luck odds" then "Luck odds" else "Shop", w, h, parts, close, "Shop")
end
