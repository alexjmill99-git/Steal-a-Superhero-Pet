local React = require(game.ReplicatedStorage.Packages.React)
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local C = require(script.Parent.PetCollection)
local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)
local Team = require(game.ReplicatedStorage.Shared.Pets.Team)
local short = require(script.Parent.HudFixtures).short
local B = require(game.ReplicatedStorage.Shared.Pets.Echowing)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Card = require(script.Parent.PetCard)
local Portrait = require(script.Parent.PetPortrait)
local Reveal = require(script.Parent.PackReveal)
local e, c = React.createElement, K.colors
local rgb = Color3.fromHex
local feedback = script.Parent.Parent:FindFirstChild("feedback")
local function optional(name)
	local module = feedback and feedback:FindFirstChild(name)
	if not module then
		return nil
	end
	local loaded, result = pcall(require, module)
	return if loaded then result else nil
end
local Toasts, Settings, Store = optional("Toasts"), optional("Settings"), optional("Store")

local function reducedEffects()
	return Settings ~= nil and Settings.Reduced()
end

-- Server replies reach the player as Notice receipts, so the binder keeps no top-centre message of
-- its own. Local fixture-mode messages and failures that never reached the server use the toast lane.
local function toast(tone, text, code)
	if Toasts and text and text ~= "" then
		pcall(Toasts.Push, tone, text, { code = code })
	end
end

-- P6: the prompt dims the panel behind it over 0.2 s while the dialog scales from 70 % to full.
-- Reduced effects show it at full size at once.
local PROMPT_TIME = 0.2
local function PromptLayer(props)
	local reduced = reducedEffects()
	local progress, setProgress = React.useBinding(if reduced then 1 else 0)
	React.useEffect(function()
		if reduced then
			return nil
		end
		local startedAt = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / PROMPT_TIME, 1)
			setProgress(1 - (1 - t) ^ 3)
			if t >= 1 then
				connection:Disconnect()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return e("TextButton", {
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = K.ink,
		BackgroundTransparency = progress:map(function(v)
			return 1 - 0.76 * v
		end),
		ZIndex = 10,
		AutoButtonColor = false,
		Selectable = false,
	}, {
		Dialog = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(props.w / 2, props.h / 2),
			Size = UDim2.fromOffset(props.pw, props.ph),
			BackgroundTransparency = 1,
		}, {
			Scale = e("UIScale", {
				Scale = progress:map(function(v)
					return 0.7 + 0.3 * v
				end),
			}),
			Window = props.window,
		}),
	})
end

-- P9/P10: the evolved tile blinks grey for 0.3 s while its art refills in place. With the
-- EvolveBurst option (Store "banner") a 0.4 s ring swaps the portrait instead.
local function TileBlink(props)
	local burst = props.burst == true and not reducedEffects()
	local durationRef = React.useRef(0.3)
	durationRef.current = if burst then 0.4 else 0.3
	local progress, setProgress = React.useBinding(0)
	React.useEffect(function()
		local startedAt = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / durationRef.current, 1)
			setProgress(t)
			if t >= 1 then
				connection:Disconnect()
				props.done()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return e("Frame", {
		Position = UDim2.fromOffset(props.x, props.y),
		Size = UDim2.fromOffset(props.w, props.h),
		BackgroundColor3 = Color3.fromRGB(120, 124, 132),
		BackgroundTransparency = progress:map(function(t)
			return 1 - 0.62 * math.sin(t * math.pi)
		end),
		BorderSizePixel = 0,
		Interactable = false,
		ZIndex = 20,
	}, {
		Round = K.corner(8),
		Ring = if burst
			then e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = progress:map(function(t)
					local scale = 0.6 + 0.55 * t
					return UDim2.fromScale(scale, scale)
				end),
				BackgroundTransparency = 1,
				ZIndex = 21,
			}, {
				Round = K.corner(8),
				Edge = e("UIStroke", {
					Color = K.colors.Cash,
					Thickness = 3,
					Transparency = progress,
				}),
			})
			else nil,
	})
end
local tabs = { "Packs", "Pets", "Index", "Items" }
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PackCatalog)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local Art = require(game.ReplicatedStorage.Shared.CosmeticArt)
local rarityNames = Catalog.BandNames
local function potionByName(name)
	for _, row in Progression.Potions do
		if row.name == name then
			return row
		end
	end
	return nil
end

local function packName(key)
	local definition = Catalog.Packs[key]
	return if definition then definition.name else key .. " Hero Pack"
end

local function oddsText(chance)
	return (string.format("%.4f", chance * 100):gsub("0+$", ""):gsub("%.$", "")) .. "%"
end


local function card(id, row, primary, selected, x, y, w, h, onClick, index, unlock, discovered)
	local pet = C.species[id]
	local role
	if row and not index then
		role = if primary == id then "Primary" elseif row.support then "Support" elseif row.pen then "Pen" else nil
		if role == "Pen" and row.slot then
			role = string.format("%02d", row.slot)
		end
	end
	return Card.compact({
		id = id,
		x = x,
		y = y,
		w = w,
		h = h,
		level = row and row.level,
		title = if row or discovered then pet.name else "???",
		left = if index then pet.rarity elseif row then "Lv " .. row.level else nil,
		right = if row and not index then "×" .. row.count else nil,
		role = role,
		roleColor = if primary == id then c.Upgrades else nil,
		locked = row == nil and not discovered,
		selected = selected,
		onClick = onClick,
		unlock = unlock,
	})
end

local function abilityUnlocks(before, after, which)
	local unlocked, names = {}, {}
	local started = os.clock()
	for _, species in Starters.CombatOrder do
		local pet = Starters.ById[species]
		local key = Catalog.ViewKey(species)
		local old, new = before[key], after[key]
		if old and new and (which == "All" or which == key) then
			for _, move in pet.Moves do
				if old.level < move.level and new.level >= move.level then
					unlocked[key] = { started = started, move = move }
					table.insert(names, move.name)
				end
			end
		end
	end
	return unlocked, names
end

return function(p)
	local data = p.collection
	local live = p.roleSnapshot ~= nil
	local starter = Starters.Get(live and p.roleSnapshot.species)
	local tab, setTab = React.useState(p.binderTab.current)
	local selected, selectPet = React.useState(data.primary or (live and Catalog.ViewKey(starter.Id)) or "Bat")
	local detail, setDetail = React.useState(false)
	local prompt, setPrompt = React.useState("")
	local pack, setPack = React.useState("Apprentice")
	local blinks, setBlinks = React.useState({}) -- [tile key] = { at, burst }; one entry per evolved tile
	local unlocks, setUnlocks = React.useState({})
	local waiting, setWaiting = React.useState(false)
	local packReceipt, setPackReceipt = React.useState("")
	local packDraws, setPackDraws = React.useState(nil)
	local sending = React.useRef(false)
	React.useEffect(Card.preloadUnlocks, {})
	React.useEffect(function()
		if not Store then
			return nil
		end
		-- Evolved receipts arrive as Store events from Flights; the snapshot already holds the new
		-- level, so the tile only needs the blink.
		local flight = Store.On("flight", function(info)
			if type(info) == "table" and info.phase == "evolve" then
				local evolved = Catalog.Pets[info.species]
				if evolved then
					setBlinks(function(old)
						local nextBlinks = table.clone(old)
						nextBlinks[Catalog.ViewKey(evolved.id)] = { at = os.clock(), burst = false }
						return nextBlinks
					end)
				end
			end
		end)
		local banner = Store.On("banner", function(info)
			if type(info) == "table" and info.kind == "EvolveBurst" then
				local evolved = Catalog.Pets[info.species]
				setBlinks(function(old)
					local key = evolved and Catalog.ViewKey(evolved.id)
					if key and old[key] then
						local nextBlinks = table.clone(old)
						nextBlinks[key] = { at = old[key].at, burst = true }
						return nextBlinks
					end
					return old
				end)
			end
		end)
		return function()
			flight.Disconnect()
			banner.Disconnect()
		end
	end, {})
	local quantity, setQuantity = React.useState(1)
	local gridRef = React.useRef(nil)
	local revealBack = React.useRef(nil)
	local function back()
		if sending.current then
			return
		end
		if prompt == "Reveal" then
			if revealBack.current then
				revealBack.current()
			end
		elseif prompt ~= "" then
			setPrompt("")
		elseif detail then
			setDetail(false)
			if GuiService.SelectedObject and gridRef.current then
				task.defer(function()
					local tile = gridRef.current and gridRef.current:FindFirstChild(selected, true)
					if tile and tile:IsA("GuiButton") then
						GuiService.SelectedObject = tile
					end
				end)
			end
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
	local head = if p.compact then 46 else math.floor(h * 0.137)
	local tabsY = head + 8
	local tabH = if p.compact then 44 else math.floor(h * 0.103)
	local y = tabsY + tabH + 12
	local pad = if p.compact then 12 else math.floor(w * 0.028)
	local width = w - 2 * pad
	local bodyH = h - y - 12
	local footer = if p.compact then 46 else 42
	local gridW = if p.compact then width else math.floor(w * 0.62)
	local sideW = width - gridW - 14
	local tileW, tileH = Card.fit(math.floor((gridW - 36) / 4), if p.compact then bodyH - footer - 18 else bodyH)
	local parts = {}
	local function setPage(name)
		setTab(name)
		p.binderTab.current = name
		if name == "Pets" and not data.pets[selected] then
			selectPet(data.primary or (live and Catalog.ViewKey(starter.Id)) or "Bat")
		end
		setDetail(false)
		setPrompt("")
	end
	local function inspect(id)
		selectPet(id)
		setDetail(p.compact)
	end
	parts.Tabs = M.tabs(tabs, tab, pad, tabsY, width, tabH, { c.Upgrades, c.Worlds, c.Cash, c.Pets }, setPage)
	local row = data.pets[selected]
	local pet = C.species[selected]
	local function apply(f)
		p.setCollection(f)
	end
	local function request(action, onSuccess, slot, options)
		if sending.current then
			return
		end
		sending.current = true
		setWaiting(true)
		local ok, result = Roles.Request(action, slot, p.roleSnapshot, row and row.species, options)
		sending.current = false
		setWaiting(false)
		if ok and onSuccess then
			onSuccess(result.message, result)
		elseif not ok and result.snapshot == nil then
			-- Never reached the server, so there is no Notice receipt for it.
			toast("error", result.message, action)
		end
	end
	local usable = not waiting and (not live or p.roleSnapshot.ready)
	local function changeRole()
		if live then
			request(if data.primary == selected then "Unequip" else "Equip")
			return
		end
		if row.pen then
			toast("info", pet.name .. " left the pen to join you", "Equip")
		end
		apply(function(old)
			return C.equip(old, if old.primary == selected then nil else selected)
		end)
	end
	local function advance(which)
		local function finish(after, message)
			local unlocked, names = abilityUnlocks(data.pets, after, which)
			setUnlocks(unlocked)
			-- Live evolutions already carry the server Notice; the tile shows the unlock itself.
			if not live then
				if #names > 0 then
					toast("milestone", "Unlocked " .. table.concat(names, " · "), "Evolve")
				elseif message then
					toast("info", message, "Evolve")
				end
			end
			setPrompt("")
		end
		if live then
			request(if which == "All" then "EvolveAll" else "Evolve", function(message, result)
				finish(Roles.Collection(result.snapshot).pets, message)
			end)
			return
		end
		finish(C.evolve(data, which).pets)
		apply(function(old)
			return C.evolve(old, which)
		end)
	end
	local function presentDetail()
		local mobile = p.compact
		local dw = if mobile then width else sideW
		local dh = bodyH
		local artSpace = if mobile then math.floor(dw * 0.38) else dw - 14
		local index = tab == "Index"
		local actions = if index then 55 elseif live then 88 elseif mobile then 47 else 84
		local artW, artH = Card.fit(artSpace, if mobile then dh - 10 else dh - actions - 96)
		local right = if mobile then artSpace + 12 else 7
		local infoW = if mobile then dw - right - 8 else dw - 14
		local compactTeamDetail = mobile and live and not index and row
		local textX = if compactTeamDetail then 0 else right
		local textW = if compactTeamDetail then infoW - 5 else infoW
		local isPrimary = data.primary == selected
		local known = row ~= nil or (data.discovered and data.discovered[selected])
		local rigged = pet and Starters.ById[pet.id] ~= nil
		local showSupport = live and rigged and not isPrimary and data.primary ~= nil
		local ready = row and row.count >= B.EvolutionCopies and row.level < B.MaxLevel
		local info = {
			Art = Card.compact({
				id = selected,
				x = if mobile then 6 + (artSpace - artW) / 2 else (dw - artW) / 2,
				y = 5,
				w = artW,
				h = artH,
				level = row and row.level,
				animateAbility = true,
				locked = not known,
				title = if known then pet.name else "Undiscovered",
				left = if row then "Lv " .. row.level else nil,
				right = if row and not index then "×" .. row.count else nil,
				unlock = if not index then unlocks[selected] else nil,
			}),
		}
		local infoY = if mobile then 4 else artH + 9
		local moveH = if live then 46 else 38
		local band = pet.rarity
		if known then
			local moveText = if live
					and row
					and rigged
				then string.format(
					"%s\n%s\n%s · %s · %s",
					Starters.Get(row.species).Moves[1].name,
					Starters.Get(row.species).Moves[2].name,
					"F",
					if row.level >= 3 then "R" else "R · Lv 3",
					if row.level >= 5 then "Q" else "Q · Lv 5"
				)
				else table.concat(pet.moves, "\n")
			info.Moves = K.label(
				moveText,
				textX,
				infoY,
				textW,
				moveH,
				if live then 14 elseif mobile then 15 else 18,
				{ TextWrapped = true }
			)
			info.Stats = K.label(
				string.format(
					"$%d/s   ·   ×%g",
					C.rate(selected, row and row.level or 1),
					C.power(selected, row and row.level or 1)
				),
				textX,
				infoY + moveH,
				textW,
				21,
				16,
				{ TextColor3 = c.Cash }
			)
		end
		local badge = if live
				and row
				and not index
			then if data.primary == selected
				then "Primary · Player moves"
				elseif row.support then "Support · Slot " .. row.support
				elseif row.pen then string.format("Place %02d", row.slot)
				else "Available"
			else band
		info.Rarity = K.label(badge, textX, infoY + moveH + 20, textW, 20, 14, { TextColor3 = rgb(C.rims[band]) })
		if index then
			local lines, eligible = {}, {}
			for _, source in Catalog.Sources[pet.id] do
				eligible[source.key] = true
				local definition = Catalog.Packs[source.key]
				table.insert(lines, definition.name .. " · " .. oddsText(Catalog.Chance(definition, source.outcome, data.luck or 1)))
			end
			for _, chest in Catalog.Chests do
				for key in chest.wrapperPercent do
					if eligible[key] then
						table.insert(lines, chest.boss .. " · Z" .. chest.zone)
						break
					end
				end
			end
			if #lines == 0 then
				table.insert(lines, "Featured direct grant · 100%")
			end
			local text = {}
			for i, line in lines do
				text[i] = K.label(line, 0, (i - 1) * 21, infoW - 10, 21, 13)
			end
			info.Source = M.scroll(right, dh - 49, infoW, 45, #lines * 21, text)
		elseif row then
			local bh = if mobile then 44 else 32
			local bw = if mobile then (if live then (infoW - 7) / 2 else (infoW - 14) / 3) else (infoW - 7) / 2
			local ay = if mobile then dh - bh - 5 - (if showSupport then bh + 4 else 0) else dh - 78
			if compactTeamDetail then
				info.Description = M.scroll(right, 0, infoW, math.max(0, ay - 2), infoY + moveH + 42, {
					Moves = info.Moves,
					Stats = info.Stats,
					Role = info.Rarity,
				})
				info.Moves, info.Stats, info.Rarity = nil, nil, nil
			end
			info.Evolve = M.button(
				if row.level >= B.MaxLevel
					then "Max level"
					else "Evolve " .. math.min(B.EvolutionCopies, row.count) .. "/5",
				right,
				ay,
				bw,
				bh,
				c.Upgrades,
				if ready and usable
					then function()
						setPrompt("Evolve")
					end
					else nil,
				14
			)
			info.Level = if live
				then nil
				else M.button(
					"+1 level",
					right + bw + 7,
					ay,
					bw,
					bh,
					c.Pets,
					if row.level < 5
						then function()
							setPrompt("Level")
						end
						else nil,
					14
				)
			info.Equip = M.button(
				if live and not rigged then "Collection only" elseif isPrimary then "Unequip" elseif live then "Make primary" else "Equip",
				if mobile then right + (bw + 7) * (if live then 1 else 2) elseif live then right + bw + 7 else right,
				if mobile or live then ay else dh - 39,
				if mobile or live then bw else infoW,
				bh,
				if isPrimary then c.Health else c.Upgrades,
				if usable and (not live or rigged) then changeRole else nil,
				15
			)
			if showSupport then
				local hasSpace = data.teamCount < data.teamCapacity
				info.Support = M.button(
					if row.support then "Remove support" elseif hasSpace then "Add support" else "Team full",
					right,
					if mobile then ay + bh + 5 else dh - 39,
					infoW,
					bh,
					if row.support then c.Health else c.Pets,
					if usable and (row.support or hasSpace)
						then function()
							request(if row.support then "Unequip" else "AddSupport")
						end
						else nil,
					15
				)
			end
		end
		return M.tile(if mobile then pad else pad + gridW + 14, y, dw, dh, c.Deep, info)
	end
	if tab == "Pets" or tab == "Index" then
		local index = tab == "Index"
		local cards = {}
		local pos = 4
		if index then
			local found = 0
			for _ in data.discovered or data.pets do
				found += 1
			end
			cards.Bonus = K.label(
				"+" .. data.bonus .. "% Cash & Power     " .. found .. " / " .. #Catalog.Order .. " found",
				3,
				pos,
				gridW - 8,
				30,
				17,
				{ TextColor3 = c.Cash }
			)
			pos += 36
			for i, band in C.bands do
				local n = 0
				for _, id in band do
					if (data.discovered or data.pets)[id] then
						n += 1
					end
				end
				local name = rarityNames[i]
				local bonus = Catalog.Bonuses[name]
				local ready = bonus ~= nil and n == #band and not data.claimed[name]
				cards[name] = M.button(
					name
						.. "   "
						.. n
						.. "/" .. #band
						.. (if ready then "    Claim +" .. bonus .. "%" elseif data.claimed[name] then "    ✓" elseif bonus then "    +" .. bonus .. "%" else ""),
					3,
					pos,
					gridW - 10,
					30,
					rgb(C.rims[name]),
					if ready
						then function()
							if live then
								request("ClaimIndex", nil, nil, { band = name })
								return
							end
							apply(function(old)
								if old.claimed[name] then
									return old
								end
								local result = table.clone(old)
								result.claimed = table.clone(old.claimed)
								result.claimed[name] = true
								result.bonus += bonus
								result.packs = table.clone(old.packs)
								local award = Catalog.ClaimPacks[name]
								if award then
									result.packs[award] = (result.packs[award] or 0) + 1
								end
								return result
							end)
						end
						else nil,
					16
				)
				pos += 40
				for j, id in band do
					cards[id] = card(
						id,
						data.pets[id],
						data.primary,
						id == selected,
						5 + ((j - 1) % 4) * (tileW + 7),
						pos + math.floor((j - 1) / 4) * (tileH + 13),
						tileW,
						tileH,
						function()
							inspect(id)
						end,
						true, nil, (data.discovered or data.pets)[id] ~= nil
					)
				end
				pos += math.ceil(#band / 4) * (tileH + 13)
			end
		else
			local n = 0
			for _, id in data.order do
				if data.pets[id] then
					cards[id] = card(
						id,
						data.pets[id],
						data.primary,
						id == selected,
						5 + (n % 4) * (tileW + 7),
						5 + math.floor(n / 4) * (tileH + 12),
						tileW,
						tileH,
						function()
							inspect(id)
						end,
						false,
						if id ~= selected or (p.compact and not detail) then unlocks[id] else nil
					)
					local blink = blinks[id]
					if blink then
						cards["Blink" .. id] = e(TileBlink, {
							key = tostring(blink.at),
							x = 5 + (n % 4) * (tileW + 7),
							y = 5 + math.floor(n / 4) * (tileH + 12),
							w = tileW,
							h = tileH,
							burst = blink.burst,
							done = function()
								setBlinks(function(old)
									if old[id] == nil or old[id].at ~= blink.at then
										return old
									end
									local nextBlinks = table.clone(old)
									nextBlinks[id] = nil
									return nextBlinks
								end)
							end,
						})
					end
					n += 1
				end
			end
			pos = 8 + math.ceil(n / 4) * (tileH + 12)
		end
		local showGrid = not p.compact or not detail
		parts.Browse = K.frame(
			pad,
			y,
			gridW,
			bodyH,
			{ Grid = M.scroll(0, 0, gridW, if index then bodyH else bodyH - footer - 8, pos, cards) },
			{ Visible = showGrid, ref = gridRef }
		)
		if not p.compact or detail then
			parts.Inspector = presentDetail()
		end
		if showGrid and not index then
			local bw = math.floor(gridW * 0.28)
			local fy = h - footer - 10
			local best = C.best(data)
			parts.Best = M.button(
				"Equip Best",
				pad,
				fy,
				bw,
				footer,
				c.Upgrades,
				if usable and best
					then function()
						if live then
							request("EquipBest")
							return
						end
						if best and data.pets[best].pen then
							toast("info", C.species[best].name .. " left the pen to join you", "EquipBest")
						end
						apply(function(old)
							return C.equip(old, C.best(old))
						end)
					end
					else nil
			)
			local any = false
			for _, r in data.pets do
				if r.count >= 5 and r.level < 5 then
					any = true
				end
			end
			parts.Bulk = M.button(
				"Evolve All",
				pad + bw + 8,
				fy,
				bw,
				footer,
				c.Pets,
				if any and usable
					then function()
						setPrompt("All")
					end
					else nil
			)
			local teamText = if live
				then string.format("Team %d/%d", data.teamCount, data.teamCapacity)
				else "Primary " .. (if data.primary then "1" else "0") .. "/1"
			local summary = teamText .. "\nPen +$" .. C.income(data) .. "/s"
			parts.Totals = if live
				then M.button(
					summary,
					pad + 2 * bw + 16,
					fy,
					gridW - 2 * bw - 16,
					footer,
					c.Worlds,
					if usable
						then function()
							setPrompt("Team")
						end
						else nil,
					15
				)
				else K.label(
					summary,
					pad + 2 * bw + 16,
					fy,
					gridW - 2 * bw - 16,
					footer,
					15,
					{ TextWrapped = true }
				)
		end
	else
		local packs = tab == "Packs"
		local entries = if packs then data.packs else data.items
		local i = 0
		local columns = math.max(2, math.floor(width / 155))
		local tw = math.floor((width - 12 - (columns - 1) * 8) / columns)
		local th = math.min(205, bodyH - 8)
		local tileFooter = if packs then 46 else 30
		local captionX = if packs then 45 else 3
		local tiles = {}
		local itemNames = { "Power tonic" }
		if live then
			itemNames = {}
			for _, potion in Progression.Potions do
				table.insert(itemNames, potion.name)
			end
		end
		for _, name in (if packs then C.packOrder else itemNames) do
			if (entries[name] or 0) > 0 then
				local xTile, yTile = (i % columns) * (tw + 8), math.floor(i / columns) * (th + 8)
				local layers = {
					Art = if packs
						then e(Portrait, { id = "Pack", pack = name, x = 2, y = 2, w = tw - 4, h = th - tileFooter })
						elseif live and potionByName(name)
						then e("ImageLabel", {
							Position = UDim2.fromOffset(4, 6),
							Size = UDim2.fromOffset(tw - 8, th - 40),
							BackgroundTransparency = 1,
							Image = Art.Card[potionByName(name).id] or "",
							ScaleType = Enum.ScaleType.Fit,
							ZIndex = 4,
						})
						else K.icon("Power", 4, 14, tw - 8, th - 48),
					Text = K.label(
						if packs then packName(name) else name,
						captionX,
						th - tileFooter + 2,
						tw - captionX - 29,
						tileFooter - 4,
						13,
						{ TextWrapped = true }
					),
					Count = K.label(
						"×" .. entries[name],
						6,
						th - tileFooter,
						tw - 12,
						tileFooter - 4,
						18,
						{ TextXAlignment = Enum.TextXAlignment.Right }
					),
				}
				tiles[name] = K.button(
					name,
					xTile,
					yTile,
					tw,
					th,
					if packs then c.Shop else c.Pets,
					layers,
					if usable
						then function()
							setPack(name)
							setQuantity(1)
							setPrompt(if live and packs then "LivePack" elseif packs then "Pack" else "Item")
						end
						else nil
				)
				if packs then
					tiles[name .. "Odds"] = K.frame(xTile + 3, yTile + th - tileFooter + 3, 40, 40, {
						Button = M.button("?", 0, 0, 40, 40, c.Worlds, function()
							setPack(name)
							setPrompt("Odds")
						end),
					}, { ZIndex = 7 })
				end
				i += 1
			end
		end
		parts.Shelf = M.scroll(pad, y, width, bodyH, math.ceil(i / columns) * (th + 8), tiles)
		if i == 0 then
			parts.Empty = K.label(
				if live and packs
					then "Open a guardian chest and return to the hub to bank its pack."
					elseif packs then "Bank a guardian pack to open it here."
					else "Your expedition items appear here.",
				pad,
				y,
				width,
				bodyH - 48,
				21,
				{ TextWrapped = true }
			)
			if packs then
				parts.Shop = M.button("Visit shop", (w - 152) / 2, h - 61, 152, 44, c.Shop, function()
					p.open("Shop")
				end)
			end
		end
	end
	if prompt == "Reveal" then
		return e(Reveal, {
			returnPanel = M.shell(p, "Pets", w, h, parts, back),
			width = p.width,
			height = p.height,
			compact = p.compact,
			collection = data,
			setCollection = p.setCollection,
			pack = pack,
			quantity = quantity,
			draws = packDraws,
			backHandler = revealBack,
			dismiss = function()
				setPackDraws(nil)
				setPrompt("")
			end,
		})
	end
	if prompt == "Team" then
		local pw = math.min(w - 28, 390)
		local ph = math.min(h - 12, 300)
		local listH = ph - 103
		local occupants = { [1] = data.primary }
		for key, owned in data.pets do
			if owned.support then
				occupants[owned.support] = key
			end
		end
		local slots = {}
		for slot = 1, Team.MaxSlots do
			local occupant = occupants[slot]
			local price = Team.SlotPrices[slot]
			local unlocked = slot <= data.teamCapacity
			local nextSlot = slot == data.teamCapacity + 1
			local affordable = price ~= nil and p.roleSnapshot.cash >= price
			local role = if slot == 1 then "Primary" else "Support " .. slot
			local text = if unlocked
				then role .. " · " .. (if occupant then C.species[occupant].name else "Empty")
				elseif nextSlot and affordable then "Unlock " .. string.lower(role) .. " · $" .. short(price)
				else role .. " · $" .. short(price) .. (if nextSlot then " · Need cash" else " · Locked")
			slots[role] = M.button(
				text,
				0,
				(slot - 1) * 41,
				pw - 28,
				37,
				if unlocked then c.Pets else c.Cash,
				if usable
						and nextSlot
						and affordable
					then function()
						request("BuyTeamSlot", nil, slot)
					end
					else nil,
				16
			)
		end
		parts.Prompt = e(PromptLayer, {
			w = w,
			h = h,
			pw = pw,
			ph = ph,
			window = M.tile(0, 0, pw, ph, c.Deep, {
				Title = K.label("Pet team · " .. data.teamCount .. "/" .. data.teamCapacity, 12, 4, pw - 24, 28, 21),
				Cash = K.label(
					"Cash $" .. short(p.roleSnapshot.cash),
					12,
					31,
					pw - 24,
					20,
					16,
					{ TextColor3 = c.Cash }
				),
				Slots = M.scroll(12, 52, pw - 24, listH, Team.MaxSlots * 41, slots),
				Close = M.button("Close", 12, ph - 46, pw - 24, 39, c.Worlds, if not waiting then back else nil),
			}),
		})
	elseif prompt == "Odds" then
		local pw, ph = math.min(w - 28, 430), math.min(h - 20, 420)
		local lines = {}
		local function line(label)
			local index = #lines
			table.insert(lines, K.label(label, 4, index * 26, pw - 42, 25, 15))
		end
		local definition = Catalog.Packs[pack]
		if definition then
			for _, outcome in definition.odds do
				line(Catalog.Pets[outcome.id].name .. "   " .. oddsText(Catalog.Chance(definition, outcome, data.luck or 1)))
			end
		elseif pack == "Mystery" then
			for _, key in Catalog.PackOrder do
				if Catalog.Mystery[key] then
					line(packName(key) .. "   " .. Catalog.Mystery[key] .. "%")
				end
			end
		else
			for _, id in Starters.Order do
				line(Catalog.Pets[id].name .. "   " .. oddsText(1 / #Starters.Order))
			end
		end
		parts.Prompt = e(PromptLayer, { w = w, h = h, pw = pw, ph = ph, window = M.tile(0, 0, pw, ph, c.Deep, {
			Title = K.label(packName(pack), 8, 4, pw - 16, 31, 20),
			Unit = K.label(if pack == "Mystery" then "Chance per wrapper" else "Chance per draw", 8, 34, pw - 16, 22, 15),
			List = M.scroll(10, 62, pw - 20, ph - 122, #lines * 26, lines),
			Close = M.button("Back", 12, ph - 48, pw - 24, 38, c.Worlds, back),
		}) })
	elseif prompt ~= "" then
		local pw = math.min(w - 28, 390)
		local ph = if (prompt == "Pack" or prompt == "LivePack") and (data.packs[pack] or 0) > 1 then 209 else 162
		local message, action, label
		if prompt == "All" or prompt == "Evolve" then
			message = if prompt == "All"
				then "Evolve every eligible species once?"
				else pet.name .. "  →  Lv " .. (row.level + 1) .. "\n" .. (row.count - 4) .. " copies left"
			label = "Evolve"
			action = function()
				advance(if prompt == "All" then "All" else selected)
			end
		elseif prompt == "LivePack" then
			message = packName(pack) .. "\n" .. (data.packs[pack] or 0) .. " owned"
			label = if waiting then "Opening…" else "Open pack"
			action = if usable
				then function()
					request("OpenPack", function(receipt, result)
						local draws = {}
						for _, reward in result.packDraws or {} do
							local rewardedPet = Catalog.Pets[reward.species]
							if rewardedPet then
								local id = Catalog.ViewKey(reward.species)
								table.insert(draws, {
									id = id,
									rarity = C.species[id].rarity,
									level = reward.level,
									new = reward.new,
								})
							end
						end
						if #draws > 0 and #draws == #result.packDraws then
							setPackDraws(draws)
							setPrompt("Reveal")
						else
							setPackReceipt(receipt)
							setPrompt("PackGranted")
						end
					end, nil, { pack = pack, quantity = quantity })
				end
				else nil
		elseif prompt == "PackGranted" then
			message = packReceipt
			label = "Done"
			action = function()
				setPrompt("")
			end
		elseif prompt == "Pack" then
			message = packName(pack) .. "\n" .. data.packs[pack] .. " owned"
			label = "Open " .. quantity
			action = function()
				setPrompt("Reveal")
			end
		elseif prompt == "Item" and live and potionByName(pack) then
			local potion = potionByName(pack)
			message = string.format(
				"%s\n×%g %s for five minutes  ·  %d in bag",
				potion.name,
				potion.multiplier,
				potion.effect,
				data.items[pack] or 0
			)
			label = "Use tonic"
			action = function()
				setPrompt("")
				task.spawn(Roles.Request, "UsePotion", nil, nil, nil, { item = potion.id })
			end
		elseif prompt == "Item" then
			message = "Power tonic\n×1.5 Power for five minutes"
			label = "Use tonic"
			action = function()
				apply(function(old)
					local r = table.clone(old)
					r.items = table.clone(old.items)
					r.items["Power tonic"] -= 1
					r.powerUntil = math.max(
						os.clock(),
						old.powerUntil or (if p.fixture == "High Power" then os.clock() + 300 else 0)
					) + 300
					return r
				end)
				setPrompt("")
			end
		else
			message = "One evolution level\nPurchase preview"
			label = "Back"
			action = function()
				setPrompt("")
			end
		end
		parts.Prompt = e(PromptLayer, {
			w = w,
			h = h,
			pw = pw,
			ph = ph,
			window = M.tile(0, 0, pw, ph, c.Deep, {
				Text = K.label(message, 12, 10, pw - 24, 85, 19, { TextWrapped = true }),
				Quantity = if ph > 162
					then M.button("Quantity  ×" .. quantity, 12, 91, pw - 24, 42, c.Worlds, function()
						setQuantity(quantity % math.max(1, math.min(10, data.packs[pack] or 0)) + 1)
					end)
					else nil,
				Back = M.button("Close", 12, ph - 59, (pw - 32) / 2, 44, c.Health, if not waiting then back else nil),
				Accept = M.button(label, pw / 2 + 4, ph - 59, (pw - 32) / 2, 44, c.Upgrades, action),
			}),
		})
	end
	return M.shell(p, "Pets", w, h, parts, back)
end
