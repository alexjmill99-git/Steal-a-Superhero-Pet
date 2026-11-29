local React = require(game.ReplicatedStorage.Packages.React)
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)
local B = require(game.ReplicatedStorage.Shared.Pets.Echowing)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Card = require(script.Parent.PetCard)
local e, c = React.createElement, K.colors
local feedback = script.Parent.Parent:FindFirstChild("feedback")
local function optional(name)
	local module = feedback and feedback:FindFirstChild(name)
	if not module then
		return nil
	end
	local loaded, result = pcall(require, module)
	return if loaded then result else nil
end
local Toasts, Settings = optional("Toasts"), optional("Settings")

-- P7 picker: pops from 80 % to full over 0.3 s (no overshoot) and shrinks and fades over 0.3 s once
-- a pick is committed. Reduced effects keep the fade and drop the scale.
local POP_TIME = 0.3
local function Pop(props)
	local reduced = Settings ~= nil and Settings.Reduced()
	local progress, setProgress = React.useBinding(if reduced and not props.closing then 1 else 0)
	local closing = props.closing == true
	React.useEffect(function()
		local startedAt = os.clock()
		local from = progress:getValue()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / POP_TIME, 1)
			local eased = 1 - (1 - t) ^ 3
			setProgress(if closing then from * (1 - eased) else from + (1 - from) * eased)
			if t >= 1 then
				connection:Disconnect()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { closing })
	return e("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(props.x + props.w / 2, props.y + props.h / 2),
		Size = UDim2.fromOffset(props.w, props.h),
		BackgroundTransparency = 1,
		GroupTransparency = progress:map(function(v)
			return 1 - v
		end),
	}, {
		Scale = e("UIScale", {
			Scale = progress:map(function(v)
				return if reduced then 1 else 0.8 + 0.2 * v
			end),
		}),
		Content = props.children,
	})
end

local function roleLabel(s)
	return if s.role == "Primary"
		then "Primary"
		elseif s.role == "Support" then "Support"
		elseif s.role == "Pen" then string.format("Place %02d", s.slot)
		else "Available"
end

local function petCard(x, y, w, h, s, onClick, selected, pet)
	pet = pet or Starters.Get(s.species)
	return Card.compact({
		id = pet.Key,
		x = x,
		y = y,
		w = w,
		h = h,
		level = if s.owned then s.level else 1,
		title = pet.Name,
		left = if s.owned then "Lv " .. s.level else nil,
		right = if s.owned then "×" .. s.count else nil,
		role = if s.owned then roleLabel(s) else nil,
		caption = if not s.owned then pet.Power else nil,
		onClick = onClick,
		selected = selected,
	})
end

-- Server replies reach the player as Notice receipts (PetRoleManager.onRequest), so the panel keeps
-- no reply text of its own. Only failures that never reached the server (no snapshot in the
-- result) have no Notice; those go to the toast lane.
local function useRequest(view)
	local waiting, setWaiting = React.useState(false)
	local running = React.useRef(false)
	local function request(action, slot, species)
		if running.current then
			return false
		end
		running.current = true
		setWaiting(true)
		local ok, result = Roles.Request(action, slot, view, species)
		running.current = false
		setWaiting(false)
		if not ok and result.snapshot == nil and Toasts and result.message and result.message ~= "" then
			pcall(Toasts.Push, "error", result.message, { code = action })
		end
		return ok
	end
	return request, waiting
end

local function Starter(p)
	local s = p.roleSnapshot
	local request, waiting = useRequest(s)
	local chooseRef = React.useRef(nil)
	local function focusChoose()
		local frame = chooseRef.current
		if frame then
			GuiService.SelectedObject = frame:FindFirstChildWhichIsA("GuiButton")
		end
	end
	local gamepadFocused = React.useRef(false)
	React.useEffect(function()
		if s.ready and not waiting and UserInputService:GetLastInputType().Name:match("^Gamepad") then
			gamepadFocused.current = true
			task.defer(focusChoose)
		end
	end, { s.ready, waiting })
	-- The shell mounts its body late, so the effect above can miss the Choose button.
	local latest = React.useRef(nil)
	latest.current = function()
		if s.ready and not waiting and (gamepadFocused.current or UserInputService.GamepadEnabled) then
			focusChoose()
		end
	end
	local w, h = M.bounds(p)
	local top = if p.compact then 56 else math.floor(h * 0.137) + 13
	local selected, selectStarter = React.useState("S01")
	local gap = if p.compact then 6 else 12
	local cardW, cardH = Card.fit(math.min((w - 36 - gap * 2) / 3, 210), h - top - 88)
	local left = (w - 3 * cardW - 2 * gap) / 2
	local pet = Starters.Get(selected)
	local labels = {}
	for index, id in Starters.Order do
		labels[id] = petCard(left + (index - 1) * (cardW + gap), top, cardW, cardH, s, function()
			if not waiting then
				selectStarter(id)
			end
		end, selected == id, Starters.ById[id])
	end
	local chooseW = math.min(w - 24, 285)
	labels.Choose = K.frame((w - chooseW) / 2, h - 54, chooseW, 44, {
		Commit = M.button(
			"Choose " .. pet.Name,
			0,
			0,
			chooseW,
			44,
			c.Upgrades,
			if not waiting and s.ready
				then function()
					if request("ChooseStarter", nil, selected) then
						p.back()
					end
				end
				else nil
		),
	}, { ref = chooseRef })
	labels.Status = K.label(
		if waiting
			then "Choosing…"
			elseif not s.ready then s.status
			else pet.Moves[1].name .. "  ·  " .. pet.Moves[2].name,
		8,
		h - 84,
		w - 16,
		26,
		16,
		{ TextColor3 = c.Sand }
	)
	return M.shell(p, "Choose a starter", w, h, labels, nil, "Pets", function()
		latest.current()
	end)
end

local function Pen(p)
	local s = p.roleSnapshot
	local place, setPlace = React.useState(0)
	local selected, setSelected = React.useState(nil)
	local request, waiting = useRequest(s)
	local closing, setClosing = React.useState(false)
	local function back()
		if waiting then
			return
		end
		if place > 0 then
			setPlace(0)
			setSelected(nil)
		else
			p.back()
		end
	end
	React.useEffect(function()
		p.backHandler.current = back
		Roles.markViewed(if place > 0 then place else nil)
		return function()
			p.backHandler.current = nil
			Roles.markViewed(nil)
		end
	end)
	local w, h = M.bounds(p)
	local head = if p.compact then 46 else math.floor(h * 0.137)
	local x, gap = 14, 8
	local width = w - x * 2
	local top = head + 8
	local summary = 46
	local footer = h - 57
	local start = top + summary + 9
	local bodyH = math.max(42, footer - start - 10)
	local gridW = if p.compact then width else math.floor(width * 0.63)
	local side = x + gridW + gap
	local sideW = width - gridW - gap
	local placeText = string.format("Place %02d", place)
	local resident = s.places[tostring(place)]
	local pet = Starters.Get(resident or selected or s.species)
	local row = (s.roster and s.roster[pet.Id]) or s
	local rate = Starters.Rate(pet.Id, math.max(row.level, 1))
	local slotsUsed, existingSlot = 0, 0
	for spot, id in s.places do
		slotsUsed += 1
		if id == pet.Id then
			existingSlot = tonumber(spot)
		end
	end
	local activeCount = if s.primary then 1 else 0
	for _ in s.supportSlots do
		activeCount += 1
	end
	local incomeAfter = s.rate + (if existingSlot == 0 then rate else 0)
	local rightText = string.format("Team %d/%d   ·   Pen +$%d/s", activeCount, s.teamCapacity, s.rate)
	local labels = {
		Summary = M.tile(x, top, width, summary, c.Deep, {
			Places = K.label(
				if place > 0 then placeText else string.format("%d / %d places", slotsUsed, B.PlaceCount),
				10,
				0,
				width * 0.32,
				summary,
				if p.compact then 16 else 20,
				{ TextXAlignment = Enum.TextXAlignment.Left }
			),
			Totals = K.label(
				rightText,
				width * 0.34,
				0,
				width * 0.66 - 10,
				summary,
				if p.compact then 14 else 19,
				{ TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = c.Cash }
			),
		}),
	}
	local usable = s.ready and not waiting
	local footerMessage = if not s.ready then s.status elseif waiting then "Saving…" else ""
	if place == 0 then
		local columns = if p.compact then 3 else 5
		local tileW = math.floor((gridW - (columns - 1) * gap - 5) / columns)
		local tileH = if p.compact then 60 else math.min(tileW + 24, math.max(64, (bodyH - gap - 7) / 2))
		local cardW, cardH = Card.fit(tileW - 4, tileH - 4)
		local tiles = {}
		for slot = 1, B.PlaceCount do
			local occupant = s.places[tostring(slot)]
			local locX = (slot - 1) % columns * (tileW + gap)
			local locY = math.floor((slot - 1) / columns) * (tileH + gap)
			local function inspect()
				setPlace(slot)
				setSelected(nil)
			end
			if occupant then
				tiles["Place" .. slot] = Card.compact({
					id = Starters.Get(occupant).Key,
					x = locX + (tileW - cardW) / 2,
					y = locY + (tileH - cardH) / 2,
					w = cardW,
					h = cardH,
					level = s.roster[occupant].level,
					title = string.format("%02d", slot),
					caption = "+$" .. Starters.Rate(occupant, s.roster[occupant].level) .. "/s",
					captionColor = c.Cash,
					onClick = if usable then inspect else nil,
				})
			else
				tiles["Place" .. slot] = M.button(
					string.format("%02d\nEmpty", slot),
					locX,
					locY,
					tileW,
					tileH,
					c.Teal:Lerp(c.Deep, 0.68),
					if usable then inspect else nil,
					16
				)
			end
		end
		labels.Places = M.scroll(x, start, gridW, bodyH, math.ceil(B.PlaceCount / columns) * (tileH + gap), tiles)
		if not p.compact and s.owned and bodyH > 110 then
			local previewW, previewH = Card.fit(sideW - 16, bodyH - 16)
			labels.Current = Card.compact({
				id = pet.Key,
				x = side + (sideW - previewW) / 2,
				y = start + (bodyH - previewH) / 2,
				w = previewW,
				h = previewH,
				level = row.level,
				animateAbility = true,
				title = pet.Name,
				left = "Lv " .. row.level,
				right = "×" .. row.count,
				role = roleLabel(s),
			})
		end
		labels.Best = M.button(
			"Assign best pets",
			w - 182,
			footer,
			166,
			44,
			c.Upgrades,
			if usable and s.owned
				then function()
					request("AssignBest")
				end
				else nil,
			16
		)
		labels.Feedback = K.label(
			footerMessage,
			x,
			footer,
			math.max(20, w - 204),
			44,
			15,
			{ TextWrapped = true, TextColor3 = c.Sand, TextXAlignment = Enum.TextXAlignment.Left }
		)
	else
		local artW = math.min(gridW * (if p.compact then 0.40 else 0.58), math.max(82, bodyH * 0.90))
		local detailX = x + artW + 12
		local detailW = w - detailX - x
		local choices = {}
		for _, id in Starters.CombatOrder do
			if s.roster[id] and (not resident or id == resident) then
				table.insert(choices, id)
			end
		end
		local tiles = {}
		local columns = 2
		local cardW, cardH = Card.fit((artW - 14) / columns, bodyH - 8)
		for i, id in choices do
			local owned = s.roster[id]
			local data = {
				owned = true,
				level = owned.level,
				count = owned.count,
				role = if s.primary == id then "Primary" elseif s.supportSlots[id] then "Support" else "Unassigned",
			}
			tiles[id] = petCard(
				2 + (i - 1) % columns * (cardW + gap),
				2 + math.floor((i - 1) / columns) * (cardH + gap),
				cardW,
				cardH,
				data,
				if usable
					then function()
						setSelected(id)
					end
					else nil,
				pet.Id == id and (selected ~= nil or resident ~= nil),
				Starters.ById[id]
			)
		end
		labels.Residents = e(Pop, { x = x, y = start, w = artW, h = bodyH, closing = closing }, {
			Scroll = M.scroll(0, 0, artW, bodyH, math.ceil(#choices / columns) * (cardH + gap) + 2, tiles),
		})
		local info = if resident == pet.Id
			then string.format("%s\nLv %d · ×%d copies\nEarning +$%d/s", pet.Name, row.level, row.count, rate)
			elseif resident then "Remove the current resident before assigning another pet."
			elseif selected then string.format(
				"%s → %s\nTeam %d/%d · Pen +$%d/s after assignment",
				pet.Name,
				placeText,
				activeCount - (if s.primary == pet.Id or s.supportSlots[pet.Id] then 1 else 0),
				s.teamCapacity,
				incomeAfter
			)
			elseif s.owned then "Select " .. pet.Name .. " to preview the transfer."
			else "Choose a starter to assign a pet."
		labels.Detail = M.tile(detailX, start, detailW, bodyH, c.Deep, {
			Body = K.label(
				info,
				9,
				3,
				detailW - 18,
				math.max(35, bodyH - (if footerMessage == "" then 6 else 36)),
				if p.compact then 15 else 21,
				{ TextWrapped = true }
			),
		})
		labels.Back = M.button("Places", x, footer, 70, 44, c.Worlds, if not waiting then back else nil, 14)
		local actionW = math.min(180, (width - 88) / 2)
		if resident == pet.Id then
			labels.Remove = M.button(
				"Remove",
				w - x - 2 * actionW - gap,
				footer,
				actionW,
				44,
				c.Health,
				if usable
					then function()
						if request("Remove", place, pet.Id) then
							setPlace(0)
						end
					end
					else nil,
				15
			)
			labels.Equip = M.button(
				"Primary · −$" .. rate .. "/s",
				w - x - actionW,
				footer,
				actionW,
				44,
				c.Upgrades,
				if usable
					then function()
						if request("PenEquip", place, pet.Id) then
							setPlace(0)
						end
					end
					else nil,
				15
			)
		else
			labels.Assign = M.button(
				"Assign to " .. string.lower(placeText),
				w - x - actionW,
				footer,
				actionW,
				44,
				c.Upgrades,
				if usable
						and selected
						and not resident
					then function()
						if request("Assign", place, pet.Id) then
							-- P7: the picker shrinks and fades for 0.3 s, then the places grid returns.
							setClosing(true)
							task.delay(POP_TIME, function()
								setPlace(0)
								setSelected(nil)
								setClosing(false)
							end)
						end
					end
					else nil,
				15
			)
		end
		if footerMessage ~= "" then
			labels.Status = K.label(
				footerMessage,
				detailX + 3,
				start + bodyH - 33,
				detailW - 6,
				31,
				14,
				{ TextWrapped = true, TextColor3 = c.Cash }
			)
		end
	end
	return M.shell(p, "Manage pen", w, h, labels, back, "Pets")
end

return function(p)
	return e(if p.route == "Starter" then Starter else Pen, p)
end
