local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local F = require(script.Parent.HudFixtures)
local PaidShop = require(script.Parent.PaidShop)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local Contract = require(game.ReplicatedStorage.Shared.Net.FeedbackContract)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Art = require(game.ReplicatedStorage.Shared.CosmeticArt)
local e, c = React.createElement, K.colors
local MUTED = Color3.fromHex("6B7A8C") -- quoted price the wallet cannot cover yet (still pressable for the shortfall)
local RARITY = {
	God = Color3.fromHex("FFE58A"),
	Cosmic = Color3.fromHex("FF8CF0"),
}
local function rarityColor(name)
	return Contract.RarityColors[name] or RARITY[name] or c.Sand
end
local guardians = { "Yard Custodian", "Relay Marshal", "Sunwell Regent", "Rime Astronomer" }
local rewards = {
	"Relay Hero Pack",
	"Mystery Hero Pack",
	"2 Field Hero Packs",
	"Gold Rush",
	"Horizon Hero Pack",
	"Meridian Hero Pack",
	"Crown Hero Pack",
}
local colors = { c.Upgrades, c.Worlds, c.Pets, c.Shop }
local D = {
	routes = {
		Trails = true,
		Auras = true,
		Potions = true,
		Shop = true,
		["Starter cache"] = true,
		Upgrades = true,
		Worlds = true,
		Rewards = true,
		Rebirth = true,
		["Rebirth progress"] = true,
		Wallet = true,
	},
}
-- Rendered card art (Unreal capture of the item's Niagara effect on the figure; Shared.CosmeticArt).
local function cardArt(id, x, y, w, h)
	return e("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Image = Art.Card[id] or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
	})
end

local function destination(p)
	local title = if p.route == "Rebirth progress" then "Rebirth" else p.route
	local s, a = p.state, p.account
	-- Live profile when the HUD is on the live route; review fixtures otherwise.
	local live = p.roleSnapshot ~= nil
	local econ = p.roleSnapshot
		or {
			upgrades = a.upgrades or {},
			capacityRanks = (a.upgrades or {}).carry or 0,
			rebirths = s.rebirth or 0,
			trails = { owned = {} },
			auras = { owned = {} },
		}
	local strip = React.useRef(nil)
	local tab, setTab = React.useState("Daily")
	local world, setWorld = React.useState(1)
	local prompt, setPrompt = React.useState(nil)
	local giftFor, setGiftFor = React.useState(nil)
	local function back()
		if giftFor then
			setGiftFor(nil)
		elseif prompt then
			setPrompt(nil)
		else
			p.back()
		end
	end
	React.useEffect(function()
		p.backHandler.current = back
		return function()
			p.backHandler.current = nil
		end
	end)
	local w, h = M.bounds(p)
	if not p.compact then
		if title == "Rewards" then
			w, h = math.min(w, p.width * 0.43), p.height * 0.69
		elseif title == "Rebirth" then
			w, h = math.min(w, p.width * 0.47), p.height * 0.64
		elseif title == "Upgrades" then
			w = math.min(w, p.width * 0.50)
		end
	end
	local parts = {}
	local y = (if p.compact then 46 else math.floor(h * 0.137)) + 12
	local x, bw = 14, w - 28
	local bh = h - y - 14
	local function notice(heading, body, label, apply)
		setPrompt({ heading = heading, body = body, label = label, apply = apply })
	end
	-- Robux shortcut: the server quotes the grant and opens the purchase prompt; its result arrives as a
	-- receipt toast and the next profile snapshot.
	local function buy(purchase)
		if not live then
			notice("Preview", "Robux purchases run on the live profile only.", "Back")
			return
		end
		task.spawn(Roles.Buy, purchase)
	end
	-- Gift: choose another player in this server, then buy the item for them.
	local function gift(kind, key, name)
		if not live then
			notice("Preview", "Gifts run on the live profile only.", "Back")
			return
		end
		setGiftFor({ kind = kind, key = key, name = name })
	end
	-- Server replies arrive as Notice toasts; the panel redraws from the next profile snapshot.
	local function request(action, options)
		if not live then
			notice("Preview", "Purchases run on the live profile only.", "Back")
			return
		end
		task.spawn(Roles.Request, action, nil, nil, nil, options)
	end
	if title == "Upgrades" then
		local rows = {}
		local rh = math.max(90, math.floor(bh * 0.27))
		local palette = { c.Upgrades, c.Health, c.Shop, c.Cash, c.Worlds, c.Pets }
		for i, row in Progression.Upgrades do
			local key = row.key
			local rank = Progression.Rank(econ, key)
			local cost = Progression.UpgradePrice(key, rank)
			local rw = bw - 10
			local buyW = math.floor(rw * 0.27)
			local buyX = rw - buyW - 8
			local robuxPrice = Progression.UpgradeRobux(key, rank)
			local premium = cost ~= nil and cost > 0 and robuxPrice ~= nil
			local price = if cost == nil then "Max" elseif cost == 0 then "Free" else "$" .. F.short(cost)
			local function purchase()
				if live then
					request("BuyUpgrade", { item = key, rank = rank })
					return
				end
				if s.cash < cost then
					notice(row.name, "Need $" .. F.short(cost - s.cash) .. " more", "Back")
					return
				end
				p.setAccount(function(old)
					local r = table.clone(old)
					r.upgrades = table.clone(old.upgrades or {})
					r.upgrades[key] = rank + 1
					r.stats = table.clone(old.stats or {})
					r.stats.cash = s.cash - cost
					if key == "health" then
						r.stats.maxHp = math.round(s.maxHp / (1 + rank * 0.1) * (1 + (rank + 1) * 0.1))
						r.stats.hp = math.min(r.stats.maxHp, s.hp + r.stats.maxHp - s.maxHp)
					end
					return r
				end)
			end
			local value = Progression.UpgradeText(key, rank)
			if cost ~= nil then
				value ..= "  →  " .. Progression.UpgradeText(key, rank + 1)
			end
			rows[key] = M.tile(3, 3 + (i - 1) * (rh + 8), rw, rh, palette[i], {
				Art = K.icon(row.icon, 7, 6, rh - 12, rh - 12),
				Name = K.label(row.name, rh, 4, buyX - rh - 4, 26, 20),
				Value = K.label(value, rh, 31, buyX - rh - 4, 25, 21, { TextColor3 = c.Sand }),
				Rank = K.label("Rank " .. rank .. "/" .. row.cap, rh, rh - 29, buyX - rh - 4, 24, 15),
				Cash = M.button(
					price,
					buyX,
					5,
					buyW,
					if premium then math.floor(rh / 2) - 8 else rh - 12,
					if cost == 0 then c.Cash elseif cost and s.cash >= cost then c.Upgrades else MUTED,
					if cost ~= nil then purchase else nil
				),
				Premium = if premium
					then M.button("R$ " .. robuxPrice, buyX, rh / 2 + 2, buyW, rh / 2 - 10, c.Pets, function()
						buy({ kind = "upgrade", key = key })
					end, 14)
					else nil,
			})
		end
		parts.Rows = M.scroll(x, y, bw, bh, #Progression.Upgrades * (rh + 8) + 4, rows)
	elseif title == "Rebirth" then
		local done = econ.rebirths or 0
		local gate = Progression.RebirthLevel(done)
		local ready = s.level >= gate
		local gap = 16
		local col = (bw - gap) / 2
		local rowH = math.clamp((bh - 144) / 2, 34, 60)
		for i, name in { "Current", "After rebirth" } do
			local left = x + (i - 1) * (col + gap)
			parts[name] = K.label(name, left, y, col, 27, 19)
			for j, stat in { "Cash", "Power" } do
				parts[name .. stat] =
					M.tile(left, y + 31 + (j - 1) * (rowH + 6), col, rowH, if j == 1 then c.Upgrades else c.Shop, {
						Icon = K.icon(stat, 5, 3, rowH - 6, rowH - 6),
						Value = K.label(
							string.format("×%g %s", Progression.RebirthMultiplier(done + i - 1), stat),
							rowH - 2,
							0,
							col - rowH,
							rowH,
							18
						),
					})
			end
		end
		local fy = h - 58
		parts.Reset = K.label(
			"Keep your cash, pets, lift, upgrades and gear. Power and level start again from 1.",
			x,
			fy - 77,
			bw,
			35,
			16,
			{ TextWrapped = true }
		)
		parts.Progress = K.track(x, fy - 35, bw, 24, math.min(1, s.level / gate), c.Pets)
		parts.Reading = K.label("Level " .. s.level .. " / " .. gate, x, fy - 36, bw, 26, 16)
		local function confirm()
			if not ready then
				notice("Rebirth", "Reach level " .. gate .. " to rebirth.", "Back")
				return
			end
			notice(
				"Rebirth",
				string.format("Return to level 1 with zero Power for ×%g Cash & Power?", Progression.RebirthMultiplier(done + 1)),
				"Confirm",
				function()
					if live then
						request("Rebirth", { rank = done })
						return
					end
					p.setAccount(function(old)
						local r = table.clone(old)
						r.stats = table.clone(old.stats or {})
						for k, v in
							{
								level = 1,
								xp = 0,
								goal = 100,
								power = 0,
								cargo = 0,
								rebirth = done + 1,
								hp = s.maxHp,
								percent = math.floor(100 / Progression.RebirthLevel(done + 1)),
							}
						do
							r.stats[k] = v
						end
						return r
					end)
				end
			)
		end
		parts.Rebirth = M.button("Rebirth", x, fy, col, 44, if ready then c.Upgrades else MUTED, confirm)
		local skip = Progression.RebirthSkipPrice(done)
		parts.Skip = M.button("Skip  ·  R$ " .. skip, x + col + gap, fy, col, 44, c.Pets, function()
			notice(
				"Skip rebirth",
				string.format("Rebirth %d now for R$ %d and keep your Power and level.", done + 1, skip),
				"Buy",
				function()
					buy({ kind = "rebirthSkip" })
				end
			)
		end)
	elseif title == "Trails" or title == "Auras" then
		local trail = title == "Trails"
		local list = if trail then Progression.Trails else Progression.Auras
		local slot = (if trail then econ.trails else econ.auras) or { owned = {} }
		local equipped = if trail then Progression.EquippedTrail(econ) else Progression.EquippedAura(econ)
		local owned = 0
		for _ in slot.owned do
			owned += 1
		end
		local summary = if trail
			then string.format("Walk speed %d", Progression.WalkSpeed(econ))
				.. (if equipped then string.format("  ·  +%d from %s", equipped.speed, equipped.name) else "  ·  equip a ribbon to run faster")
			else string.format("Power & health ×%g", Progression.AuraMultiplier(econ))
				.. (if equipped then "  ·  from " .. equipped.name else "  ·  equip an orbit to raise both")
		local fontSize = if p.compact then 15 else 19
		parts.Summary = K.label(summary, x, y, bw * 0.74, 30, fontSize, { TextXAlignment = Enum.TextXAlignment.Left })
		parts.Owned = K.label(
			owned .. " / " .. #list .. " owned",
			x + bw * 0.74,
			y,
			bw * 0.26,
			30,
			fontSize,
			{ TextXAlignment = Enum.TextXAlignment.Right }
		)
		local top = y + 38
		local ch = bh - 38
		local visible = if p.compact then 2.35 else 4.6
		local gap = 8
		local cw = math.floor((bw - gap * math.floor(visible)) / visible)
		local cards = {}
		local kind = if trail then "Trail" else "Aura"
		for i, row in list do
			local isOwned = slot.owned[row.id] == true
			local isEquipped = slot.equipped == row.id
			local label, color, action
			if isEquipped then
				label, color = "Unequip", c.Health
				action = function()
					request("Unequip" .. kind, { item = row.id })
				end
			elseif isOwned then
				label, color = "Equip", c.Upgrades
				action = function()
					request("Equip" .. kind, { item = row.id })
				end
			else
				label = if row.price == 0 then "Free" else "$" .. F.short(row.price)
				color = if row.price == 0 then c.Cash elseif s.cash >= row.price then c.Upgrades else MUTED
				action = function()
					request("Buy" .. kind, { item = row.id })
				end
			end
			local artH = math.floor(ch * 0.44)
			local stat = if trail then "+" .. row.speed .. " speed" else string.format("×%g Power & HP", row.multiplier)
			local buttonH = math.clamp(math.floor(ch * 0.13), 32, 46)
			local premium = not isOwned and row.robux ~= nil
			local statY = 52 + artH + 4
			local buttonY = statY + 32
			cards[row.id] = M.tile((i - 1) * (cw + gap) + 2, 2, cw, ch - 12, row.colors[2]:Lerp(K.ink, 0.28), {
				Name = K.label(row.name, 4, 5, cw - 8, 24, if p.compact then 14 else 17, { TextScaled = cw < 130 }),
				Rarity = K.label(row.rarity, 4, 28, cw - 8, 18, 13, { TextColor3 = rarityColor(row.rarity) }),
				Art = cardArt(row.id, 6, 50, cw - 12, artH),
				Stat = K.frame(8, statY, cw - 16, 28, {
					Face = K.plate(K.ink:Lerp(row.colors[2], 0.2), 7, false),
					Text = K.label(stat, 2, 0, cw - 20, 28, if p.compact then 13 else 15),
				}, { ZIndex = 4 }),
				Action = M.button(label, 8, buttonY, cw - 16, buttonH, color, action, if p.compact then 15 else 18),
				Premium = if premium
					then M.button("R$ " .. row.robux, 8, buttonY + buttonH + 6, cw - 22 - buttonH, buttonH - 6, c.Pets, function()
						buy({ kind = string.lower(kind), key = row.id })
					end, 14)
					elseif isOwned and row.robux
					then M.button("Gift", 8, buttonY + buttonH + 6, cw - 16, buttonH - 6, c.Pets, function()
						gift(string.lower(kind), row.id, row.name)
					end, 14)
					else nil,
				Gift = if premium
					then K.button("Gift" .. row.id, cw - 8 - buttonH, buttonY + buttonH + 6, buttonH, buttonH - 6, c.Pets, {
						Icon = K.icon("Rewards", 3, 1, buttonH - 6, buttonH - 8),
					}, function()
						gift(string.lower(kind), row.id, row.name)
					end)
					else nil,
				Check = if isEquipped
					then K.label("✓", cw - 32, 2, 28, 28, 26, { TextColor3 = c.Upgrades })
					else nil,
			})
		end
		parts.Cards = e("ScrollingFrame", {
			Position = UDim2.fromOffset(x, top),
			Size = UDim2.fromOffset(bw, ch),
			CanvasSize = UDim2.fromOffset(#list * (cw + gap) + 4, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 5,
			ScrollBarImageColor3 = c.Sand,
			ClipsDescendants = true,
			ref = function(frame)
				if frame and not strip.current then
					strip.current = frame
					task.defer(function()
						frame.CanvasPosition = Vector2.new(strip.focus or 0, 0)
					end)
				end
			end,
		}, cards)
		-- Open on the equipped card, or the first one still to buy, with one owned card to its left.
		local focus = 1
		for i, row in list do
			if slot.equipped == row.id or (not slot.equipped and not slot.owned[row.id]) then
				focus = i
				break
			end
		end
		strip.focus = math.max(0, focus - 2) * (cw + gap)
	elseif title == "Potions" then
		local now = workspace:GetServerTimeNow()
		local potions = econ.potions or { stock = {}, restockAt = {}, items = {}, active = {} }
		local fontSize = if p.compact then 15 else 19
		parts.Summary = K.label(
			"Each tonic multiplies one stat ×1.5 for five minutes. Using another adds five more.",
			x,
			y,
			bw,
			30,
			fontSize,
			{ TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }
		)
		local top = y + 38
		local ch = bh - 38
		local gap = 10
		local cw = math.floor((bw - gap * 2) / 3)
		local cards = {}
		for i, row in Progression.Potions do
			local stock = Progression.PotionStock(potions, row.id, now)
			local held = potions.items[row.id] or 0
			local untilTime = potions.active[row.id] or 0
			local left = math.max(0, math.ceil(untilTime - now))
			local soldOut = stock <= 0
			local wait = math.max(0, math.ceil((potions.restockAt[row.id] or now) - now))
			local artH = math.floor(ch * 0.36)
			local buttonH = math.clamp(math.floor(ch * 0.12), 32, 44)
			local stockText = if soldOut
				then string.format("Sold out  ·  restocks in %d:%02d", wait // 60, wait % 60)
				else string.format("%d / %d in stock", stock, row.stock)
			local activeText = if left > 0 then string.format("Active  %d:%02d", left // 60, left % 60) else "Not active"
			local statY = 50 + artH + 4
			cards[row.id] = M.tile((i - 1) * (cw + gap) + 2, 2, cw, ch - 8, row.colors[2]:Lerp(K.ink, 0.3), {
				Name = K.label(row.name, 4, 5, cw - 8, 24, if p.compact then 15 else 18),
				Effect = K.label(string.format("×%g %s  ·  5:00", row.multiplier, row.effect), 4, 28, cw - 8, 18, 14, {
					TextColor3 = row.colors[1],
				}),
				Art = cardArt(row.id, 6, 50, cw - 12, artH),
				Stock = K.label(stockText, 4, statY, cw - 8, 20, 14, { TextColor3 = c.Sand }),
				Active = K.label(activeText, 4, statY + 20, cw - 8, 20, 14),
				Cash = M.button(
					"$" .. F.short(row.price),
					8,
					statY + 46,
					cw - 16,
					buttonH,
					if not soldOut and s.cash >= row.price then c.Upgrades else MUTED,
					function()
						request("BuyPotion", { item = row.id })
					end,
					if p.compact then 15 else 18
				),
				Robux = M.button("R$ " .. row.robux, 8, statY + 52 + buttonH, cw - 22 - buttonH, buttonH - 6, c.Pets, function()
					buy({ kind = "potion", key = row.id })
				end, 14),
				Gift = K.button("Gift" .. row.id, cw - 8 - buttonH, statY + 52 + buttonH, buttonH, buttonH - 6, c.Pets, {
					Icon = K.icon("Rewards", 3, 1, buttonH - 6, buttonH - 8),
				}, function()
					gift("potion", row.id, row.name)
				end),
				Use = M.button(
					if held > 0 then "Use  ·  ×" .. held else "None in bag",
					8,
					statY + 58 + buttonH * 2,
					cw - 16,
					buttonH,
					if held > 0 then c.Cash else MUTED,
					if held > 0
						then function()
							request("UsePotion", { item = row.id })
						end
						else nil,
					if p.compact then 14 else 17
				),
			})
		end
		parts.Cards = M.scroll(x, top, bw, ch, ch, cards)
	elseif title == "Worlds" then
		local lw = math.floor(bw * 0.24)
		local rw = bw - lw - 12
		local rh = math.min(52, (bh - 28) / 4)
		for i = 1, 4 do
			parts["World" .. i] = M.button(
				"World " .. i,
				x,
				y + (i - 1) * (rh + 7),
				lw,
				rh,
				if world == i then colors[i] else colors[i]:Lerp(K.ink, 0.45),
				function()
					setWorld(i)
				end
			)
		end
		local cleared = if world == 1 and s.mature then 2 else 0
		local rec = {
			Title = K.label("World " .. world .. "   ·   Guardians", 8, 5, rw - 16, 31, 21),
			Count = K.label(if world == 1 then cleared .. " / 4 cleared" else "Undiscovered", 8, 38, rw - 16, 23, 16),
		}
		if world == 1 then
			local cw = (rw - 36) / 4
			local ch = math.min(122, bh - 121)
			for i, name in guardians do
				rec[name] = M.tile(9 + (i - 1) * (cw + 6), 72, cw, ch, if i <= cleared then c.Upgrades else c.Deep, {
					Glyph = K.icon(if i <= cleared then "Worlds" else "Lock", 2, 0, cw - 4, ch * 0.62),
					Name = K.label(name, 2, ch * 0.60, cw - 4, ch * 0.38, 13, { TextWrapped = true }),
				})
			end
		end
		rec.Status = K.label(if world == 1 then "Current world" else "Destination locked", 8, bh - 43, rw - 16, 35, 18)
		parts.Record = M.tile(x + lw + 12, y, rw, bh, colors[world]:Lerp(K.ink, 0.33), rec)
	elseif title == "Rewards" then
		parts.Tabs = M.tabs({ "Daily", "Community", "Invite" }, tab, x, y, bw, 44, { c.Worlds, c.Shop, c.Pets }, setTab)
		y += 53
		bh -= 53
		if tab == "Daily" then
			local cols = if p.compact then 2 else 4
			local cw = (bw - 10 - (cols - 1) * 7) / cols
			local ch = if p.compact then 80 else math.floor((bh - 68) / 2)
			local days = {}
			for i, name in rewards do
				local wide = i == 7
				local dw = if wide then cw * 2 + 7 else cw
				days["Day" .. i] = M.tile(
					3 + (i - 1) % cols * (cw + 7),
					3 + math.floor((i - 1) / cols) * (ch + 7),
					dw,
					ch,
					if i == 1 then c.Upgrades elseif i == 7 then c.Cash else c.Deep,
					{
						Day = K.label("Day " .. i, 2, 1, dw - 4, 21, 15),
						Art = K.icon(if i == 1 or wide then "Rewards" else "Lock", dw * 0.26, 19, dw * 0.48, ch - 40),
						Name = K.label(
							if i == 1 and a.daily then "✓ Claimed" else name,
							2,
							ch - 25,
							dw - 4,
							23,
							12,
							{ TextWrapped = true }
						),
					}
				)
			end
			parts.Days = M.scroll(x, y, bw, bh - 54, math.ceil(7 / cols) * (ch + 7) + 4, days)
			parts.Claim = M.button(
				if a.daily then "Day 1 claimed" else "Claim day 1",
				x + bw * 0.2,
				h - 58,
				bw * 0.6,
				44,
				c.Upgrades,
				if a.daily
					then nil
					else function()
						p.setAccount(function(old)
							local r = table.clone(old)
							r.daily = true
							return r
						end)
						p.setCollection(function(old)
							local r = table.clone(old)
							r.packs = table.clone(old.packs)
							r.packs.Relay = (r.packs.Relay or 0) + 1
							return r
						end)
					end
			)
		else
			parts.Gift = K.icon("Rewards", (w - 96) / 2, y + 3, 96, math.min(96, bh * 0.48))
			parts.Condition = K.label(
				if tab == "Invite"
					then "Invite a friend to your expedition"
					else "Join the community to unlock its gift",
				x,
				y + bh * 0.5,
				bw,
				44,
				18,
				{ TextWrapped = true }
			)
			parts.Status = M.button("Reward locked", x + bw * 0.24, h - 58, bw * 0.52, 44, c.Deep, nil)
		end

	end
	if giftFor then
		local others = {}
		for _, other in game.Players:GetPlayers() do
			if other ~= game.Players.LocalPlayer then
				table.insert(others, other)
			end
		end
		table.sort(others, function(left, right)
			return left.DisplayName < right.DisplayName
		end)
		local pw = math.min(380, w - 24)
		local ph = math.min(h - 40, 120 + math.max(1, #others) * 50)
		local rows = {}
		for i, other in others do
			rows["Player" .. other.UserId] = M.button(other.DisplayName, 4, (i - 1) * 50 + 2, pw - 40, 44, c.Worlds, function()
				setGiftFor(nil)
				task.spawn(Roles.Buy, { kind = giftFor.kind, key = giftFor.key, gift = other.UserId })
			end, 17)
		end
		parts.GiftPicker = e("TextButton", {
			Size = UDim2.fromScale(1, 1),
			Text = "",
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.2,
			Selectable = false,
			AutoButtonColor = false,
			ZIndex = 11,
		}, {
			Window = M.tile((w - pw) / 2, (h - ph) / 2, pw, ph, c.Deep, {
				Title = K.label("Gift " .. giftFor.name, 7, 8, pw - 14, 34, 20),
				List = if #others > 0
					then M.scroll(16, 48, pw - 32, ph - 110, #others * 50 + 4, rows)
					else K.label("No other players are in this server.", 12, 48, pw - 24, ph - 110, 17, { TextWrapped = true }),
				Close = M.button("Cancel", 12, ph - 56, pw - 24, 44, c.Health, function()
					setGiftFor(nil)
				end),
			}),
		})
	end
	if prompt then
		local pw = math.min(370, w - 24)
		parts.Confirm = e("TextButton", {
			Size = UDim2.fromScale(1, 1),
			Text = "",
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.2,
			Selectable = false,
			AutoButtonColor = false,
			ZIndex = 10,
		}, {
			Window = M.tile((w - pw) / 2, (h - 172) / 2, pw, 172, c.Deep, {
				Title = K.label(prompt.heading, 7, 9, pw - 14, 38, 21),
				Body = K.label(prompt.body, 10, 50, pw - 20, 54, 17, { TextWrapped = true }),
				Back = if prompt.apply then M.button("Cancel", 12, 114, pw / 2 - 18, 43, c.Health, back) else nil,
				Accept = M.button(
					prompt.label,
					if prompt.apply then pw / 2 + 5 else 12,
					114,
					if prompt.apply then pw / 2 - 18 else pw - 24,
					43,
					c.Upgrades,
					function()
						if prompt.apply then
							prompt.apply()
						end
						setPrompt(nil)
					end
				),
			}),
		})
	end
	return M.shell(
		p,
		title,
		w,
		h,
		parts,
		back,
		if title == "Trails" then "Roll" elseif title == "Auras" then "Power" elseif title == "Potions" then "Health" else nil
	)
end
function D.View(p)
	return e(if p.route == "Shop" or p.route == "Wallet" or p.route == "Starter cache" then PaidShop else destination, p)
end
return D
