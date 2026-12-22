-- A single scroll surface keeps the tutorial, checkout and gift controls on the offer.
local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local Art = require(game.ReplicatedStorage.Shared.GearCardArt)
local Legacy = require(game.ReplicatedStorage.Shared.CosmeticArt)
local Settings = require(script.Parent.Parent.feedback.Settings)
local RarityText = require(script.Parent.RarityText)
local Collection = require(script.Parent.PetCollection)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local F = require(script.Parent.HudFixtures)
local e, c = React.createElement, K.colors

local function illustration(id, x, y, size)
	local cell = Art[id]
	return e("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Image = if cell then cell.image else Legacy.Card[id] or "",
		ImageRectOffset = if cell then cell.offset else Vector2.zero,
		ImageRectSize = if cell then Vector2.new(506, 506) else Vector2.zero,
		ZIndex = 3,
	})
end

local function mountStrip(frame, list, stride, start)
	local labels = {}
	local images = {}
	for i, row in list do
		local view = {}
		RarityText.create(view, row.rarity, Collection.rims[row.rarity])
		view.rarity.ZIndex = 5
		view.rarity.Size = UDim2.fromScale(1, 1)
		view.rarity.Parent = frame[row.id].Subtitle
		labels[i] = view
		table.insert(images, frame[row.id].Art)
	end
	-- Preload the four sheets for this route, including clipped cards, without delaying input.
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, images)
	end)

	-- CanvasPosition is in actual pixels. Preserve the current card during the shell's entrance scale.
	local step = 0
	local function resize()
		local current = if step > 0 then frame.CanvasPosition.X / step else start
		step = stride * frame.AbsoluteSize.X / frame.Size.X.Offset
		frame.CanvasPosition = Vector2.new(current * step, 0)
	end
	resize()
	local resized = frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	-- One clock per open menu. Update only the cards inside the scrolling window.
	local function update()
		if step <= 0 then return end
		local left = frame.CanvasPosition.X
		local first = math.max(1, math.floor(left / step) + 1)
		local last = math.min(#labels, math.ceil((left + frame.AbsoluteSize.X) / step) + 1)
		local now, reduced = os.clock(), Settings.Reduced()
		for i = first, last do
			if labels[i].sweep then
				RarityText.update(labels[i], now, reduced)
			end
		end
	end
	update()
	local clock = RunService.RenderStepped:Connect(update)
	return function()
		clock:Disconnect()
		resized:Disconnect()
		for _, view in labels do
			view.rarity:Destroy()
		end
	end
end

local function GearCards(p)
	local list, slot = p.list, p.slot
	local kind = if p.trail then "Trail" else "Aura"
	local guiding = game.Players.LocalPlayer:GetAttribute("LessonGuide") == kind
	local ref = React.useRef(nil)
	local lastItemTap = React.useRef(nil)
	local height = p.h - 12
	local side = height < 282
	local gap = 9
	local columns = if side then math.clamp(math.floor(p.w / 267), 1, 3)
		else math.clamp(math.floor(p.w / 148), 2, 4)
	local stride = math.floor((p.w - 6 + gap) / columns)
	local width = stride - gap
	local button = if side then math.clamp(math.floor((height - 86) / 2), 26, 42)
		else math.clamp(math.floor(height * 0.14), 32, 48)
	local statH = math.clamp(math.floor(height * 0.073), 20, 30)
	local titleH = if height < 145 then 16 elseif side then 21 else 25
	local subtitleH = if height < 145 then 13 elseif side then 16 else 19
	local compact = side or width < 177
	local priceY = height - 10 - 2 * button - 6
	local statY = priceY - statH - 6
	local artTop = 6 + titleH + subtitleH + 4
	local size = if side then math.min(height - 14, math.floor(width * 0.48))
		else math.min(width - 12, statY - artTop - 6)
	local x = if side then size + 13 else 8
	local w = width - x - 8

	React.useEffect(function()
		local frame = ref.current
		if not frame then return end
		local focus = 1
		for i, row in list do
			if slot.equipped == row.id or (not slot.equipped and not slot.owned[row.id]) then
				focus = i
				break
			end
		end
		-- Preserve the scroll position through purchases and profile refreshes.
		local start = math.clamp(if guiding and columns == 1 then 1 else focus - 1, 0, #list - columns)
		return mountStrip(frame, list, stride, start)
	end, { list, stride, columns })

	local cards = {}
	for i, row in list do
		local isOwned = slot.owned[row.id] == true
		local isEquipped = slot.equipped == row.id
		local label, color, verb
		if isEquipped then
			label, color, verb = "Unequip", c.Health, "Unequip"
		elseif isOwned then
			label, color, verb = "Equip", c.Upgrades, "Equip"
		else
			label = if row.price == 0 then "Free" else "$" .. F.short(row.price)
			color = if row.price == 0 then c.Cash elseif p.cash >= row.price then c.Upgrades else p.muted
			verb = "Buy"
		end

		-- A fast reply replaces Buy or Equip with Unequip under the same finger.
		-- Keep the other cards, premium checkout and gift buttons independent.
		local function action()
			local last, now = lastItemTap.current, os.clock()
			if last and last.id == row.id and now - last.at < 0.42 then
				return
			end
			lastItemTap.current = { id = row.id, at = now }
			p.request(verb .. kind, { item = row.id })
		end

		local premium = not isOwned and row.robux ~= nil
		local stat = if p.trail then "+" .. row.speed .. " Speed" else string.format("×%g Power & HP", row.multiplier)
		local mark = if isEquipped then 21 else 0
		local titleY = if side then math.max(1, math.floor((statY - titleH - subtitleH) / 2)) else 5
		local artX = if side then 7 else (width - size) / 2
		local artY = if side then (height - size) / 2 else artTop + math.floor((statY - 6 - artTop - size) / 2)
		local body = row.colors[2]:Lerp(K.ink, 0.45)
		cards[row.id] = M.tile(3 + (i - 1) * stride, 3, width, height, body, {
			Guide = if guiding and i == 2 and not isOwned and p.cash >= row.price
				then e("ImageLabel", {
					Image = require(script.Parent.Parent.tutorial.TutorialArt).TargetArrow,
					BackgroundTransparency = 1, Rotation = -90, ZIndex = 8, Active = false,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(x + w * 0.15, priceY + button * 0.5),
					Size = UDim2.fromOffset(math.min(w * 0.23, button * 0.82), math.min(w * 0.23, button * 0.82)),
				}) else nil,
			Name = K.label(row.name, x, titleY, w - mark, titleH, if compact then 16 else 19, {
				TextScaled = true,
			}),
			Check = if isEquipped then K.label("✓", x + w - 22, titleY, 22, titleH, 21, { TextColor3 = c.Upgrades }) else nil,
			Subtitle = K.frame(x, titleY + titleH, w, subtitleH, {}, { ZIndex = 4 }),
			Art = illustration(row.id, artX, artY, size),
			Stat = K.frame(x, statY, w, statH, {
				Face = K.plate(K.ink:Lerp(row.colors[2], 0.2), 7, false),
				Text = K.label(stat, 3, 0, w - 6, statH, if compact then 14 else 16, { TextScaled = w < 146 }),
			}, { ZIndex = 4 }),
			[if not isOwned and row.price == 0 then "Free" .. kind else "Action"] = M.button(
				label, x, if row.robux then priceY else priceY + math.floor((button + 6) / 2), w, button, color, action,
				if compact then 15 else 18, { free = not isOwned and (row.price == 0 or (i == 2 and guiding and p.cash >= row.price)) }
			),
			Premium = if premium then M.button("R$ " .. row.robux, x, priceY + button + 6, w - button - 6, button,
				c.Robux, function()
					p.buy({ kind = string.lower(kind), key = row.id })
				end, if compact then 14 else 16)
				elseif isOwned and row.robux then M.button("Gift", x, priceY + button + 6, w, button, c.Pets, function()
					p.gift(string.lower(kind), row.id, row.name)
				end, 15) else nil,
			Gift = if premium then K.button("Gift" .. row.id, x + w - button, priceY + button + 6, button, button, c.Pets, {
				Icon = K.icon("Rewards", 3, 1, button - 6, button - 8),
			}, function()
				p.gift(string.lower(kind), row.id, row.name)
			end) else nil,
		})
	end

	return e("ScrollingFrame", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		CanvasSize = UDim2.fromOffset(#list * stride - gap + 6, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = c.Sand,
		ClipsDescendants = true,
		ref = ref,
	}, cards)
end

return GearCards
