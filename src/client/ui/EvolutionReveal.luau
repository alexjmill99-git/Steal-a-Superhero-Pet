-- Display an already-committed receipt. Skipping, inspecting cards and
-- returning after a disconnect must never submit an opening.
local RS = game:GetService("ReplicatedStorage")
local Stage = require(script.Parent.EvolutionStage)
local Input = game:GetService("UserInputService")
local React = require(RS.Packages.React)
local Catalog = require(RS.Shared.Pets.PackCatalog)
local Starters = require(RS.Shared.Pets.Starters)
local ui = script.Parent
local K = require(ui.HudKit)
local M = require(ui.MenuKit)
local C = require(ui.PetCollection)
local Card = require(ui.PetCard)
local Pen = require(ui.PenIncome)
local Icons = require(ui.PetAbilityIcons).BySpecies
local Prints = require(ui.PackOpeningCards)
local Settings = require(ui.Parent.feedback.Settings)
local e, rgb, offset = React.createElement, Color3.fromHex, UDim2.fromOffset
local center = Vector2.new(0.5, 0.5)
local left = Enum.TextXAlignment.Left
local gold, pale, white = rgb("FFE071"), rgb("CBEAFF"), rgb("FFFFFF")

local function label(value, x, y, w, h, size, color, align)
	return e("TextLabel", {
		Text = value,
		Position = offset(x, y),
		Size = offset(w, h),
		TextScaled = true,
		TextColor3 = color,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		ZIndex = 5,
	}, {
		Ceiling = e("UITextSizeConstraint", { MaxTextSize = math.max(10, math.floor(size)) }),
		Stroke = e("UIStroke", { Thickness = if size >= 30 then 2.6 else 1.5, Color = rgb("0A1027") }),
	})
end

-- Post-opening inspection uses the same static print as the evolution portrait.
local function Print(p)
	local row = p.row
	local h, w = p.h, p.h * Card.packAspect
	local printRow = table.clone(row)
	printRow.name = C.species[row.id].name
	local rim = rgb(C.rims[row.rarity] or "FFC671")
	return K.frame(p.x, p.y, w, h, {
		Print = K.frame(0, 0, 504, 756, {
			Scale = e("UIScale", { Scale = w / 504 }),
			Card = Prints.face(printRow, true),
			Border = K.frame(0, 0, 504, 756, {
				Round = K.corner(32),
				Edge = K.stroke(rim, 9),
				Inset = K.frame(7, 7, 490, 742, {
					Round = K.corner(28),
					Edge = K.stroke(rim:Lerp(white, 0.6), 3),
				}),
			}, { ZIndex = 6 }),
		}, { ZIndex = 4 }),
	}, { AnchorPoint = center, ZIndex = 5 })
end

local function ability(row, key, device, x, y, w, h)
	local slot = if key == "R" then 4 else 5
	local icon = Icons[row.species] and Icons[row.species][slot]
	local moves = Starters.Moves(row.species)
	local name = if moves and moves[slot] then moves[slot].name else key
	local glyph = if device == Enum.PreferredInput.Gamepad then K.moveGlyph(slot) else nil
	local touch = device == Enum.PreferredInput.Touch
	-- HudGroups labels the touch buttons with the icon's short name or
	-- the full move name. A numeric keyboard shortcut is not shown there.
	local control = if touch
		then (if icon and icon.label then "Tap " .. icon.label else "Tap")
		else K.moveLabel(slot, device)
	local pad = math.floor(h * 0.09)
	local keyW = if touch then math.min(w * 0.34, h * 2.6) else h * 0.82
	local labelW = game:GetService("TextService")
		:GetTextSize(name, math.ceil(h * 0.49), Enum.Font.GothamBlack, Vector2.new(2000, h)).X
	w = math.min(w, h + keyW + 4 * pad + labelW)
	return K.frame(x, y, w, h, {
		Zoom = e("UIScale", { Scale = 1 }),
		Icon = if icon
			then e("ImageLabel", {
				Image = icon.image,
				ImageRectOffset = icon.offset,
				ImageRectSize = icon.rectSize,
				Size = offset(h - 2 * pad, h - 2 * pad),
				Position = offset(pad, pad),
				BackgroundTransparency = 1,
			})
			else nil,
		Move = label(name, h + pad, h * 0.08, w - h - keyW - 4 * pad, h * 0.84, h * 0.49, white, left),
		Key = if glyph
			then e("ImageLabel", {
				Image = glyph,
				Size = offset(h - 2 * pad, h - 2 * pad),
				Position = offset(w - h + pad, pad),
				BackgroundTransparency = 1,
			})
			else label(control, w - keyW - pad, h * 0.08, keyW, h * 0.84, h * 0.57, gold),
	}, { AnchorPoint = center, Visible = false, ZIndex = 6 })
end

-- Leave the stage open. One quiet comparison line and the moves sit under each pet.
local function evolution(row, device, x, y, w, h)
	local id = Catalog.ViewKey(row.species)
	local pet = C.species[id]
	local printHeight = math.min(0.44 * h, w * 0.95)
	local portrait = e(
		Print,
		{ x = 0, y = 0, h = printHeight, row = { id = id, rarity = pet.rarity, level = row.fromLevel } }
	)
	local from, to = row.before, row.after
	local stats = "×"
		.. from.damage
		.. " → ×"
		.. to.damage
		.. "    "
		.. from.hp
		.. " → "
		.. to.hp
		.. " HP    $"
		.. Pen.format(from.income)
		.. " → $"
		.. Pen.format(to.income)
		.. "/s"
	local details = {
		Level = React.cloneElement(
			label(pet.name, w * 0.02, h * 0.669, w * 0.96, h * 0.058, h * 0.048, white),
			{ RichText = true }
		),
		Stats = label(stats, w * 0.015, h * 0.727, w * 0.97, h * 0.04, h * 0.031, pale),
	}
	local two = #row.moves > 1
	for i, key in row.moves do
		local height = if two then h * 0.059 else h * 0.078
		details["Unlock" .. key] =
			ability(row, key, device, w / 2, if two then h * (0.8 + 0.061 * (i - 1)) else h * 0.826, w * 0.97, height)
	end
	local hero, lights = Stage.hero(w, h, portrait, row, x, y)
	return K.frame(x, y, w, h, {
		Hero = hero,
		Details = K.frame(0, 0, w, h, details, { ZIndex = 4, Visible = false }),
	}, { ZIndex = 2 }),
		lights
end

local function cards(draws, w, h)
	local cols = if #draws <= 4 then #draws else math.min(6, math.ceil(#draws / 2))
	local lines = math.ceil(#draws / cols)
	local height = math.min(h * (if lines == 1 then 0.92 else 0.465), (w * 0.90 / (cols + 0.25)) / Card.packAspect)
	local pitch = height * Card.packAspect * 1.11
	local nodes = {}
	for i, row in draws do
		local j = (i - 1) % cols
		local line = math.floor((i - 1) / cols)
		local total = math.min(cols, #draws - line * cols)
		nodes["Draw" .. i] = e(Print, {
			row = row,
			x = w / 2 + (j - (total - 1) / 2) * pitch,
			y = if lines <= 2 then h / 2 + (line - (lines - 1) / 2) * height * 1.1 else (line + 0.55) * height * 1.1,
			h = height,
		})
	end
	return if lines > 2 then { All = M.scroll(0, 0, w, h, height * 1.1 * lines, nodes) } else nodes
end

local function results(rows, device, w, h)
	local count = #rows
	local cols = math.min(count, math.max(2, math.floor(w / (h * 0.52))))
	local width = math.min(w * 0.96 / cols, h * (if count == 1 then 1.14 else 0.737))
	local multiple = count > cols
	local nodes = {}
	for i, row in rows do
		local line = math.floor((i - 1) / cols)
		local j = (i - 1) % cols
		local total = math.min(cols, count - line * cols)
		local x = w / 2 + (j - total / 2) * width
		nodes[row.species], nodes["FX" .. row.species] = evolution(row, device, x, line * h, width, h)
	end
	if multiple then
		return { All = M.scroll(0, 0, w, h * 0.899, h * (math.ceil(count / cols) - 0.10), nodes) }
	end
	return nodes
end

return function(p)
	local rows = p.evolutions
	local drawCount = if p.draws then #p.draws else 0
	local reduced = Settings.Reduced() or Settings.ReduceFlashes() or Settings.Quality() == 1
	local maximum = false
	local exposure = React.useRef(nil)
	for _, row in rows do
		maximum = maximum or row.toLevel == 5
	end
	local restore = p.receiptOnly or drawCount == 0
	-- One live receipt always enters the original hand shot, including batches
	-- and reduced effects. Only a recovered or cardless receipt starts here.
	local stage, setStage = React.useState(if restore then "Evolution" else "Shot")
	local done, setDone = React.useState(reduced or restore)
	local device, setDevice = React.useState(Input.PreferredInput)
	local waiting, setWaiting = React.useState(false)
	local busy = React.useRef(false)
	local root = React.useRef(nil)
	local release = React.useRef(nil)

	local showing = stage == "Cards"
	local showDraws = drawCount > 0
	local skipped, setSkipped = React.useState(restore or reduced)
	local function advance()
		if busy.current then
			return
		end
		if showing or not done then
			setSkipped(true)
			setStage("Evolution")
			setDone(true)
		else
			busy.current = true
			if p.dismiss() == false then
				busy.current = false
			end
		end
	end
	React.useLayoutEffect(function()
		if stage == "Shot" then
			return
		end
		setDevice(Input.PreferredInput)
		p.backHandler.current = advance
		local connection = Input:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			setDevice(Input.PreferredInput)
		end)
		return function()
			if p.backHandler.current == advance then
				p.backHandler.current = nil
			end
			connection:Disconnect()
		end
	end, { stage, done })
	React.useLayoutEffect(function()
		if stage ~= "Shot" and not release.current then
			release.current = Stage.focus(root.current, reduced, exposure)
		end
	end, { stage == "Shot" })
	React.useLayoutEffect(function()
		return function()
			if release.current then
				release.current()
				release.current = nil
			end
		end
	end, {})

	React.useEffect(function()
		if not skipped then
			Stage.warm()
		end
	end, {})
	React.useLayoutEffect(function()
		if stage == "Evolution" then
			return Stage.start(root.current, rows, skipped or reduced or done, exposure, function()
				setDone(true)
			end)
		end
	end, { stage, skipped, reduced, p.width, p.height })
	if stage == "Shot" then
		local opening = table.clone(p)
		opening.remaining = 0
		opening.onNext = nil
		opening.evolutionFocus = function()
			-- The pack has just restored its camera. Take over before React builds
			-- the 3D stage so the avatar and raw scene can't flash between shots.
			if root.current and not release.current then
				release.current = Stage.focus(root.current, true, exposure)
			end
		end
		opening.dismiss = function()
			setStage("Evolution")
		end
		return K.frame(0, 0, p.width, p.height, { Opening = e(p.opening, opening) }, { ref = root, ZIndex = 32 })
	end
	local w, h = p.width, p.height
	local bh = math.min(64, h * (if device == Enum.PreferredInput.Touch then 0.081 else 0.071))
	local bw = math.min(w * 0.20, bh * 3.30)
	local body = h * 0.71
	local title = (p.quantity or 1)
		.. (if p.quantity == 1 then " pack" else " packs")
		.. "   ·   "
		.. drawCount
		.. " cards"
	local canChain = not restore and p.onNext and (p.remaining or 0) > 0
	local function openNext()
		if busy.current then
			return
		end
		busy.current = true
		setWaiting(true)
		p.onNext(function(draws, evolutions)
			if not root.current then
				return
			end
			if draws then
				p.restart(draws, evolutions)
			else
				p.dismiss()
			end
		end)
	end
	local secondary = if not showing and done
		then (if canChain then "Open next" elseif showDraws then "View cards" else nil)
		else nil
	local x = if secondary then w / 2 + bh * 0.14 else w / 2 - bw / 2
	local y = h * 0.905
	local parts = {
		Rays = if not showing then Stage.rays(w, h) else nil,
		-- Only the returning-player receipt sets this flag. Pack reveals
		-- pass the pet collection table here and need room for View cards.
		Collection = if p.collection == true
			then label("Saved copies  ·  " .. #rows .. (if #rows == 1 then " pet" else " pets"),
				w * 0.02, y, x - w * 0.04, bh, bh * 0.39, pale)
			else nil,
		Title = if showing
			then label(title, w * 0.17, h * 0.012, w * 0.66, h * 0.115, h * 0.066, white)
			else Stage.title(w, h, maximum),
		Body = if showing
			then K.frame(0, h * 0.132, w, body, cards(p.draws, w, body), { ZIndex = 3 })
			else K.frame(0, 0, w, h, results(rows, device, w, h), { ZIndex = 3 }),
		Advance = if not done and not waiting
			then e("TextButton", {
				Text = "Skip  ›",
				Position = offset(w - bw, h * 0.894),
				Size = offset(bw, h * 0.095),
				BackgroundTransparency = 1,
				TextColor3 = white,
				TextSize = bh * 0.47,
				Font = Enum.Font.GothamBold,
				ZIndex = 10,
				[React.Event.Activated] = advance,
			}, { Stroke = e("UIStroke", { Color = K.ink, Thickness = 1.75 }) })
			else M.button(
				if waiting
					then "Opening…"
					elseif stage == "Cards" then "Evolutions"
					else "Done",
				x,
				y,
				bw,
				bh,
				K.colors.Upgrades,
				if waiting then nil else advance,
				bh * 0.47,
				{ order = 1 }
			),
	}
	if secondary then
		parts.Inspect = M.button(
			secondary,
			x - bw - bh * 0.28,
			y,
			bw,
			bh,
			K.colors.Worlds,
			if waiting
				then nil
				elseif canChain then openNext
				else function()
					setStage("Cards")
				end,
			bh * 0.41,
			{ order = 2 }
		)
	end
	return K.frame(0, 0, w, h, parts, {
		ref = root,
		Active = true,
		SelectionGroup = true,
		BackgroundTransparency = 1,
		ZIndex = 32,
	})
end
