-- Split pen. The server owns the roster, places, rates and every transfer.
local React = require(game.ReplicatedStorage.Packages.React)
local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)
local PlaceCount = require(game.ReplicatedStorage.Shared.Pets.Echowing).PlaceCount
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Toasts = require(script.Parent.Parent.feedback.Toasts)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Motion = require(script.Parent.UiMotion)
local Card = require(script.Parent.PetCard)
local PenIncome = require(script.Parent.PenIncome)

local e, c = React.createElement, K.colors
local rgb = Color3.fromHex
local WHITE, GOLD, MINT, PALE = rgb("FFFFFF"), rgb("FFE063"), rgb("86FFAF"), rgb("C7E7FF")
local LEFT = Enum.TextXAlignment.Left
local W, H, PAGE = 1080, 660, 6
local TABS = { "Available", "In Pen", "Team" }

local function number(i)
	return string.format("%02d", i)
end

local function cash(value)
	return "$" .. PenIncome.format(math.max(value, 0)) .. "/s"
end

local function label(text, x, y, w, h, size, color, align)
	return K.label(text, x, y, w, h, size, {
		TextColor3 = color or WHITE,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		TextWrapped = true,
	})
end

local function box(x, y, w, h, color, radius, children)
	children.Round = K.corner(radius)
	return K.frame(x, y, w, h, children, {
		BackgroundColor3 = color, BackgroundTransparency = 0, ZIndex = 2,
	})
end

local function chrome(used, rate, inspecting)
	return {
		Case = K.frame(1, 1, W - 2, H - 2, {
			Round = K.corner(21),
			Plate = K.plate(rgb("204D7A"), 21, true),
			Edge = K.stroke(K.ink, 5),
		}, { ZIndex = 0 }),
		Header = M.tile(4, 4, W - 8, 85, rgb("10C5C6"), {
			Pet = K.icon("Pets", 13, 1, 84, 84, { Rotation = -9 }),
			Title = label(if inspecting then "Manage pet" else "Manage pen", 110, 0, 430, 85, 46, nil, LEFT),
			Count = label(used .. " / " .. PlaceCount .. " places", 544, 0, 190, 85, 24),
			Income = box(746, 13, 250, 59, rgb("15517A"), 16, {
				Edge = K.stroke(rgb("123B63"), 2),
				Coins = K.icon("Cash", 7, 2, 55, 55),
				Rate = label(cash(rate), 61, 0, 181, 59, 29, GOLD),
			}),
		}),
	}
end

-- A species occupies exactly one role, even with multiple copies.
local function roster(s)
	local slots, rates, groups = {}, {}, { {}, {}, {} }
	local first, used = nil, 0
	for i = 1, PlaceCount do
		local id = s.places[tostring(i)]
		if id then
			slots[id] = i
			used += 1
		elseif first == nil then
			first = i
		end
	end
	for _, id in Starters.CombatOrder do
		local row = s.roster[id]
		if row then
			rates[id] = PenIncome.rate(id, row.level, s.penCashMultiplier)
			local group = if slots[id] then 2 elseif s.primary == id or s.supportSlots[id] then 3 else 1
			table.insert(groups[group], id)
		end
	end
	for _, group in groups do
		table.sort(group, function(a, b)
			if rates[a] == rates[b] then
				return a < b
			end
			return rates[a] > rates[b]
		end)
	end
	return groups, rates, slots, first, used
end

local function placeButton(i, id, row, rate, active, onClick)
	local x = 14 + (i - 1) % 2 * 209
	local y = 70 + math.floor((i - 1) / 2) * 74
	local layers = {
		Number = label(number(i), 6, 0, 32, 61, 18, if active then GOLD else PALE),
		Highlight = if active then K.frame(-1, -1, 198, 63, {
			Corner = K.corner(12), Rim = K.stroke(GOLD, 4),
		}, { ZIndex = 6 }) else nil,
	}
	if id then
		local pet = Starters.Get(id)
		layers.Art = Card.face({ id = pet.Key, x = 40, y = 7, w = 38, h = 47.5, level = row.level }, {})
		layers.Name = label(pet.Name, 85, 3, 107, 29, if #pet.Name > 11 then 13 else 17, nil, LEFT)
		layers.Rate = label(cash(rate), 85, 30, 107, 25, 16, MINT, LEFT)
	else
		layers.Add = label("+  Add pet", 46, 0, 145, 61, 18, if active then WHITE else PALE, LEFT)
		if not active then
			layers.Vacancy = box(0, 0, 196, 61, rgb("17365E"), 11, {
				Edge = K.stroke(rgb("426899"), 2),
			})
		end
	end
	return e(K.Button, {
		x = x, y = y, w = 196, h = 61, radius = 11, textured = false, layers = layers, plain = not id and not active,
		color = if active then rgb("4678B4") elseif id then rgb("38659B") else rgb("1C4069"),
		activate = onClick, disabled = onClick == nil, hoverScale = 1.025,
	})
end

-- PetCard.face owns the 4:5 art, foil, ability and role rim. Pen cards put income first.
local function tile(s, id, place, rate, x, y, w, selected, onClick)
	local pet, row = Starters.Get(id), s.roster[id]
	local team = if s.primary == id then 1 else s.supportSlots[id]
	local status = if place then "In Pen " .. number(place)
		elseif team == 1 then "Primary"
		elseif team then "Support " .. team
		else "Lv " .. row.level .. " · " .. Card.copyText(row.count)
	local color = if place then MINT elseif team == 1 then GOLD elseif team then PALE else WHITE
	local h = w / Card.aspect
	local size = if w > 150 then 20 else 17
	local labels = {
		Name = label(pet.Name, 4, 6, w - 8, h * 0.18, if #pet.Name > 11 then size - 4 else size),
		Damage = Card.damageLabel(Starters.Coefficient(id, row.level), w, h),
		Role = K.label(status, 3, h * 0.64, w - 6, size, size - 1, { TextScaled = true, TextColor3 = color }),
		Rate = label(cash(rate), 3, h * 0.78, w - 6, h * 0.18, size + 5, MINT),
	}
	if selected then
		labels.Selection = K.frame(-3, -3, w + 6, h + 6, {
			Corner = K.corner(12), Border = K.stroke(GOLD, 5),
			Check = box(w - 21, -9, 36, 36, GOLD, 18, {
				Edge = K.stroke(K.ink, 3),
				Tick = label("✓", 0, -1, 36, 36, 28, K.ink),
			}),
		}, { ZIndex = 7 })
	end
	return Card.face({
		id = pet.Key, x = x, y = y, w = w, h = h, level = row.level,
		teamSlot = team, inPen = place ~= nil, selected = selected, onClick = onClick,
	}, labels)
end

local function footer(title, hint, buttons, leftWidth)
	local w = leftWidth or 615
	buttons.Title = K.label(title, 23, 10, w, 35, 25, { TextXAlignment = LEFT, RichText = true })
	buttons.Hint = label(hint, 23, 44, w, 33, 18, PALE, LEFT)
	return box(4, 566, W - 8, 90, rgb("102446"), 16, buttons)
end

local function Pen(p)
	local s = p.roleSnapshot
	local groups, rates, slots, first, used = roster(s)
	local view, setView = React.useState({})
	local waiting, setWaiting = React.useState(false)
	local running = React.useRef(false)
	local usable = s.ready and not waiting
	local place = view.place or first
	local resident = place and s.places[tostring(place)]
	local moving = view.moving and slots[view.moving] and view.moving
	local tab = view.tab or (if not first then 2 else 1)
	local choices = groups[tab]
	local pages = math.max(1, math.ceil(#choices / PAGE))
	local page = math.min(view.page or 1, pages)
	local selected = if not resident and first and view.selected and table.find(choices, view.selected)
		then view.selected else nil

	local function home()
		setView({})
	end

	local function close()
		if not running.current then
			p.back()
		end
	end
	React.useEffect(function()
		-- B follows the visible Back/Cancel action before exiting the pen.
		p.backHandler.current = function()
			if running.current then return end
			if moving or selected or resident then
				home()
			else
				close()
			end
		end
		return function()
			p.backHandler.current = nil
		end
	end, { p.backHandler, p.back, (moving or selected or resident) ~= nil })
	React.useEffect(function()
		Roles.markViewed(if resident then place else nil)
		return function()
			Roles.markViewed(nil)
		end
	end, { place, resident or false })

	local function request(action, slot, species)
		if running.current or not usable then return end
		running.current = true
		setWaiting(true)
		local ok, result = Roles.Request(action, slot, s, species)
		running.current = false
		setWaiting(false)
		if ok or result.snapshot then
			-- Rebuild from the committed snapshot, including stale-view failures.
			home()
		elseif result.message and result.message ~= "" then
			Toasts.Push("error", result.message, { code = action })
		end
	end

	local function choosePlace(i)
		if moving then
			local index = table.find(groups[2], moving)
			setView({ place = i, tab = 2, selected = moving, page = math.ceil(index / PAGE) })
		else
			setView({ place = i })
		end
	end
	local canAuto = #groups[1] > 0 or used > 0
	local lead = game.Players.LocalPlayer:GetAttribute("LessonGuide") == "Pen" and canAuto
	local side = {
		Guide = if lead then e("ImageLabel", {
			Image = require(script.Parent.Parent.tutorial.TutorialArt).TargetArrow,
			BackgroundTransparency = 1, Rotation = -90, ZIndex = 8, Active = false,
			Position = UDim2.fromOffset(169, 6), Size = UDim2.fromOffset(50, 50),
		}) else nil,
		Title = label("Places", 15, 8, 165, 49, 26, nil, LEFT),
		-- The tutorial only targets an actionable automatic placement.
		[if canAuto then "Best" else "BestUnavailable"] = M.button("Assign Best", 230, 8, 189, 46, c.Upgrades,
			if usable and canAuto then function()
				request("AssignBest")
			end else nil, 20, {
				pressCue = "UIClickPrimary",
				free = lead,
				layers = {
					Star = label("★", 5, 0, 37, 45, 30, GOLD),
					Text = label("Assign Best", 41, 0, 143, 45, 20),
				},
			}),
	}
	for i = 1, PlaceCount do
		local id = s.places[tostring(i)]
		side["Place" .. i] = placeButton(i, id, s.roster[id], rates[id], i == place,
			if usable and not (moving and id) then function()
				choosePlace(i)
			end else nil)
	end
	local body = {
		Places = box(24, 110, 435, 443, rgb("112E55"), 18, side),
	}
	local function cancel()
		return M.button("Cancel", 650, 15, 143, 56, c.Inactive, if usable then home else nil, 23)
	end
	if resident and not moving then
		local name = Starters.Get(resident).Name
		local row, rate = s.roster[resident], rates[resident]
		body.Resident = tile(s, resident, place, rate, 485, 213, 182, false, nil)
		body.Location = label("Place " .. number(place) .. "  ·  Lv " .. row.level .. "  ·  " .. Card.copyText(row.count),
			705, 196, 340, 40, 21, GOLD, LEFT)
		body.Name = label(name, 705, 236, 340, 56, if #name > 11 then 28 else 35, nil, LEFT)
		body.Earnings = label("Earns " .. cash(rate) .. ". Moving keeps your income. Removing or equipping drops it to "
			.. cash(s.rate - rate) .. ".", 705, 292, 328, 105, 20, PALE, LEFT)
		body.Move = M.button("Move", 705, 413, 135, 52, c.Worlds, if usable and first then function()
			setView({ moving = resident, place = place, tab = 2 })
		end else nil, 22)
		body.Remove = M.button("Remove", 854, 413, 165, 52, c.Health, if usable then function()
			request("Remove", place, resident)
		end else nil, 22)
		body.Footer = footer(if s.primary then "Primary  ·  " .. Starters.Get(s.primary).Name else "Primary slot open",
			if s.primary then "Your current Primary will return to Available." else "Equip this pet to lead your team.", {
				Back = M.button("Back", 650, 15, 143, 56, c.Inactive, if usable then home else nil, 23),
				Equip = M.button("Make Primary", 808, 15, 240, 56, c.Shop, if usable then function()
					request("PenEquip", place, resident)
				end else nil, 23),
			})
	else
		body.Target = label(if moving then "Move from " .. number(place)
			elseif place then "Place " .. number(place) else "Pen full", 477, 110, 118, 54, if moving then 17 else 21, GOLD)
		for n, name in TABS do
			local current = n == tab
			local width = if n == 1 then 166 else 132
			local x = if n == 1 then 600 elseif n == 2 then 778 else 922
			body["Tab" .. n] = M.button(name .. " · " .. #groups[n], x, 110, width, 49,
				if current then c.Worlds else c.Deep, if usable then function()
					setView({ place = if moving then first else place, tab = n })
				end else nil, 18)
			if current then
				body.SelectedTab = K.frame(x + width / 4, 156, width / 2, 5, { Round = K.corner(3) },
					{ BackgroundColor3 = WHITE, BackgroundTransparency = 0, ZIndex = 8 })
			end
		end
		local start = (page - 1) * PAGE
		local count = math.min(PAGE, #choices - start)
		local pitch = if pages > 1 then 143 else 159
		local left = if pages > 1 then 552 else 543
		for j = 1, count do
			local id = choices[start + j]
			local x = left + (j - 1) % 3 * pitch
			local y = (if count <= 3 then 280 else 190) + math.floor((j - 1) / 3) * 181
			local card = tile(s, id, slots[id], rates[id], 0, 0, 126, id == (moving or selected),
				if usable and (first or slots[id]) then function()
					if not first or moving then
						setView({ place = slots[id] })
					else
						setView({ place = place, tab = tab, page = page, selected = if id ~= selected then id else nil })
					end
				end else nil)
			body[id] = e(Motion.Pop, {
				x = x, y = y, w = 126, h = 126 / Card.aspect, index = j - 1, hoverScale = 1.035,
			}, { Card = card })
		end
		if pages > 1 then
			local function jump(delta)
				setView({ place = place, tab = tab, page = page + delta, moving = moving })
			end
			body.Prev = M.button("‹", 478, 326, 54, 64, c.Worlds,
				if usable and page > 1 then function()
					jump(-1)
				end else nil, 38)
			body.Next = M.button("›", 1000, 326, 54, 64, c.Worlds,
				if usable and page < pages then function()
					jump(1)
				end else nil, 38)
			body.Page = label(page .. " / " .. pages, 698, 540, 165, 23, 17, PALE)
		elseif count == 0 then
			local empty = if tab == 1 then "No spare pets. Open a pack or choose a team pet."
				elseif tab == 2 then "Your pen is empty." else "No pets on your team."
			body.Empty = label(empty, 521, 260, 490, 90, 24)
			local nextTab = if tab == 1 and #groups[3] > 0 then 3 else 1
			if #groups[nextTab] > 0 then
				body[if canAuto then "Browse" else "PenChoices"] = M.button("See " .. TABS[nextTab], 649, 368, 230, 54, c.Worlds,
					if usable then function()
						setView({ place = place, tab = nextTab })
					end else nil, 21)
			end
		end
		if moving then
			body.Footer = footer("Move " .. Starters.Get(moving).Name .. " from " .. number(place),
				"Choose an empty place on the left. Your income stays the same.", { Cancel = cancel() })
		elseif selected then
			local old = slots[selected]
			local name = Starters.Get(selected).Name
			local rate = rates[selected]
			local title = if old then name .. "  ·  " .. number(old) .. " → " .. number(place)
				else name .. "  ·  " .. cash(s.rate) .. ' → <font color="#86FFAF">' .. cash(s.rate + rate) .. "</font>"
			local hint = if old then "Place " .. number(old) .. " will be empty. Income stays at " .. cash(s.rate) .. "."
				elseif tab == 3 and #groups[3] == 1 then "Your only fighter will leave the team. You’ll fight alone."
				elseif tab == 3 then string.format("%s will leave your team. Team %d/%d → %d/%d.",
					if selected == s.primary then "Primary" else "Support " .. s.supportSlots[selected],
					#groups[3], s.teamCapacity, #groups[3] - 1, s.teamCapacity)
				else "+" .. cash(rate) .. "  ·  Team unchanged"
			body.Footer = footer(title, hint, {
				Cancel = cancel(),
				PenAssign = M.button((if old then "Move to " else "Assign to ") .. number(place), 808, 15, 240, 56,
					if old or tab == 3 then c.Shop else c.Upgrades, if usable then function()
						request("Assign", place, selected)
					end else nil, 24),
			})
		elseif not canAuto then
			body.Footer = footer("No spare pets", "Assign Best keeps your team together. Open a pack or choose a team pet.", {}, 970)
		elseif not first then
			body.Footer = footer("Your pen is full", "Select a resident on the left to free a place.", {})
		else
			local title = if tab == 1 then "Choose a pet for " .. number(place)
				elseif tab == 2 then "Choose a resident to move" else "Choose a team pet"
			local hint = if tab == 1 then "Highest earners first."
				elseif tab == 2 then "Moving leaves the previous place empty."
				else "Assigning a fighter takes it off your team."
			body.Footer = footer(title, hint, {
				PenAssign = M.button("Assign", 808, 15, 240, 56, c.Upgrades, nil, 24),
			})
		end
	end
	if not usable then
		body.Footer = footer(if waiting then "Saving…" else s.status, "", {})
	end

	-- Scale the complete split view once, inside HudApp's safe area.
	local inset = p.menuInset or 0
	local scale = math.max(0.1, math.min((p.width - 20) / W, (p.height - inset - 14) / H, 1))
	local layout = table.clone(p)
	layout.width, layout.height = p.width / scale, p.height / scale
	layout.compact = false
	layout.menuInset = inset / scale
	return K.frame(0, 0, layout.width, layout.height, {
		Scale = e("UIScale", { Scale = scale }),
		Panel = e(M.Shell, {
			p = layout, w = W, h = H, header = 89, chrome = chrome(used, s.rate, resident and not moving),
			body = body, back = close,
		}),
	})
end

return Pen
