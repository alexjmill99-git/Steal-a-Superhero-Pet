local winterTrim = require(script.Parent.WinterTrim)
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local F = require(script.Parent.HudFixtures)
local AbilityIcons = require(script.Parent.PetAbilityIcons)
local RosterSheets = require(game.ReplicatedStorage.Shared.Pets.RosterNiagaraSheets)
local rosterIcons = {}
local iconGutter = 2
for action, sheet in RosterSheets do
	-- The end of contact has a strong silhouette in the approved Niagara bake.
	local frame = sheet.phases.contact[2]
	rosterIcons[action] = {
		image = sheet.texture,
		offset = Vector2.new(
			(sheet.offsetX or 0) + frame % sheet.columns * sheet.cellWidth + iconGutter,
			(sheet.offsetY or 0) + math.floor(frame / sheet.columns) * sheet.cellHeight + iconGutter
		),
		rectSize = Vector2.new(sheet.cellWidth - 2 * iconGutter, sheet.cellHeight - 2 * iconGutter),
	}
end
local c = K.colors
local short = F.short
local G = {}
local Products = require(game.ReplicatedStorage.Shared.Products)
local offers = Products.Shop
local StarterPackOffer = require(script.Parent.StarterPackOffer)
G.quickOffers = {
	["Starter cache"] = "starter",
	["+15K Power"] = "power/40", ["+60K Power"] = "power/150", ["+250K Power"] = "power/600",
}

for sku, item in offers do
	if item.factor and not item.gift then
		local label = if item.boost == "power" then "Power" else "Cash"
		G.quickOffers[item.factor .. "× " .. label] = sku
	end
end

function G.boostRoute(kind)
	local sku = Products.NextBoost(game.Players.LocalPlayer, string.lower(kind), false)
	return if sku then offers[sku].factor .. "× " .. kind else nil
end

function G.powerAmount(route)
	local offer = offers[G.quickOffers[route]]
	if not offer or not offer.pct then return nil end
	local power = game.Players.LocalPlayer:GetAttribute("BatPower") or 0
	return math.max(offer.min, math.floor(power * offer.pct / 100))
end

function G.powerLabel(route)
	local amount = G.powerAmount(route)
	return if amount then "+" .. short(amount) else nil
end

function G.offerState()
	local player = game.Players.LocalPlayer
	return {
		["Starter cache"] = not player:GetAttribute("StarterCacheOwned") and player:GetAttribute("PaidLuckEligible") ~= false,
		["2× Power"] = G.boostRoute("Power") ~= nil,
		["2× Cash"] = G.boostRoute("Cash") ~= nil,
	}
end

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local e = React.createElement
local feedbackFolder = script.Parent.Parent.feedback
local Store = require(feedbackFolder.Store)
local Flags = require(feedbackFolder.Flags)
local Settings = require(feedbackFolder.Settings)
local Sound = require(feedbackFolder.Sound)
local Motion = require(script.Parent.UiMotion)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local Toasts = require(feedbackFolder.Toasts)
local FC = require(game.ReplicatedStorage.Shared.Net.FeedbackContract).Colors
local bat = require(game.ReplicatedStorage.Shared.Pets.Echowing)

-- ── Feedback helpers (build/phases/15a §7, catalog H1-H3, H5, H8, F5) ─────────────────────────────

-- Runs step(alpha) every frame for `duration` seconds; returns a cancel function.
local function animate(duration, step, finish)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.clamp((os.clock() - start) / duration, 0, 1)
		step(alpha)
		if alpha >= 1 then
			connection:Disconnect()
			if finish then
				finish()
			end
		end
	end)
	return function()
		if connection.Connected then
			connection:Disconnect()
		end
	end
end

local function whole(n)
	return short(math.floor((tonumber(n) or 0) + 1e-6))
end

-- Text label whose text, scale, transparency and position can be bindings. ax/ay anchor the
-- label (and its UIScale) so a punch grows from the left edge or the centre.
local function blabel(p)
	local ax, ay = p.ax or 0, p.ay or 0
	local children = {
		Outline = e("UIStroke", {
			Color = p.strokeColor or K.ink,
			Thickness = p.stroke or (if p.size >= 18 then 2 else 1.3),
			LineJoinMode = Enum.LineJoinMode.Round,
			Transparency = p.transparency,
		}),
		Scale = if p.scale then e("UIScale", { Scale = p.scale }) else nil,
		Gradient = p.gradient and e("UIGradient", { Color = p.gradient, Rotation = 90 }),
	}
	return e("TextLabel", {
		Text = p.text,
		AnchorPoint = Vector2.new(ax, ay),
		Position = p.position or UDim2.fromOffset(p.x + ax * p.w, p.y + ay * p.h),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = p.size,
		TextColor3 = p.color or Color3.new(1, 1, 1),
		TextXAlignment = p.align or Enum.TextXAlignment.Center,
		TextTransparency = p.transparency,
		BorderSizePixel = 0,
		ZIndex = p.z or 5,
	}, children)
end

-- Scale binding that punches (1 → 1+amount → 1) when Store fires `punch` for `name`, and, with
-- withRise, whenever the server target rises. Reduced effects keep the label and drop the scale.
local function usePunch(name, amount, withRise, live)
	local scale, setScale = React.useBinding(1)
	React.useEffect(function()
		if not live then
			return
		end
		local cancel
		local function pulse()
			if Settings.Reduced() then
				return
			end
			if cancel then
				cancel()
			end
			cancel = animate(Store.Punch.duration * 1.2, function(alpha)
				setScale(1 + amount * math.sin(math.pi * alpha))
			end, function()
				setScale(1)
			end)
		end
		local lastTarget = Store.Target(name)
		local punch = Store.On("punch", function(counterName)
			if counterName == name then
				pulse()
			end
		end)
		local rise = if withRise
			then Store.On("counter", function(counterName, _, target)
				if counterName == name then
					if target > lastTarget then
						pulse()
					end
					lastTarget = target
				end
			end)
			else nil
		return function()
			punch.Disconnect()
			if rise then
				rise.Disconnect()
			end
			if cancel then
				cancel()
			end
		end
	end, { live })
	return scale
end

-- Text binding that follows Store.Shown(name) when live, otherwise the fixture value.
local function useCounterText(name, fallback, live, format)
	local text, setText = React.useBinding(format(if live then Store.Shown(name) else fallback))
	React.useEffect(function()
		if not live then
			setText(format(fallback))
			return
		end
		setText(format(Store.Shown(name)))
		local connection = Store.On("counter", function(counterName, shown)
			if counterName == name then
				setText(format(shown))
			end
		end)
		return function()
			connection.Disconnect()
		end
	end, { live, fallback })
	return text
end

local function Wallet(p)
	local text = useCounterText("Cash", p.fallback, p.live, function(n)
		return "$" .. whole(n)
	end)
	local scale = usePunch("Cash", Store.Punch.scale, false, p.live)
	return blabel({
		text = if p.beforePayout then "$" .. whole(p.beforePayout) else text,
		x = p.x,
		y = p.y,
		w = p.w,
		h = p.h,
		size = p.size,
		ax = 0,
		ay = 0.5,
		align = Enum.TextXAlignment.Left,
		scale = scale,
	})
end

-- H3: red count on the Pets binder button, driven by the snapshot pack count. Pops on increment
-- and when a pack flight arrives (Store `flight` {phase = "arrive", target = "Pets"}).
function G.PackBadge(p)
	local count, setCount = React.useState(p.count or 0)
	local scale, setScale = React.useBinding(1)
	local previous = React.useRef(count)
	local pop = React.useRef(nil)
	pop.current = function()
		if Settings.Reduced() then
			return
		end
		animate(0.2, function(alpha)
			setScale(1.35 - 0.35 * (1 - (1 - alpha) ^ 3))
		end, function()
			setScale(1)
		end)
	end
	React.useEffect(function()
		setCount(p.count or 0)
	end, { p.count or 0 })
	React.useEffect(function()
		if count > previous.current then
			pop.current()
		end
		previous.current = count
	end, { count })
	React.useEffect(function()
		if not p.live then
			return
		end
		local badge = Store.On("badge", function(name, total)
			if name == "Packs" and type(total) == "number" then
				setCount(total)
			end
		end)
		local flight = Store.On("flight", function(first, second)
			local phase = if type(first) == "table" then first.phase else first
			local target = if type(first) == "table" then first.target else second
			if phase == "arrive" and target == "Pets" then
				pop.current()
			end
		end)
		return function()
			badge.Disconnect()
			flight.Disconnect()
		end
	end, { p.live })
	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = FC.Rust,
		BorderSizePixel = 0,
		Visible = count > 0,
		ZIndex = 8,
	}, {
		Round = K.corner(12),
		Rim = e("UIStroke", { Color = FC.Parchment, Thickness = 1.6 }),
		Scale = e("UIScale", { Scale = scale:map(function(value)
			return value * (p.baseScale or 1)
		end) }),
		Count = e("TextLabel", {
			Text = if count > 99 then "99+" else tostring(count),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBlack,
			TextSize = if count > 9 then 12 else 15,
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 9,
		}, { Outline = e("UIStroke", { Color = K.ink, Thickness = 1.2 }) }),
	})
end

-- H5 ready flash (flag MoveReadyFlash): 0.15 s white rim when the cooldown ends.
local function ReadyRim(p)
	local alpha, setAlpha = React.useBinding(1)
	local was = React.useRef(p.active)
	React.useEffect(function()
		local cancel
		if was.current and not p.active then
			if p.slot > 1 then
				Sound.Play("CooldownReady", { pitch = 2 ^ ((p.slot - 2) / 12) })
			end
			cancel = animate(0.15, setAlpha, function()
				setAlpha(1)
			end)
		end
		was.current = p.active
		return function()
			if cancel then
				cancel()
			end
		end
	end, { p.active })
	return e("Frame", {
		Size = UDim2.fromOffset(p.size, p.size),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Round = K.corner(40),
		Rim = e("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Transparency = alpha }),
	})
end

-- XP/boss style track whose fill is a binding (K.track takes a plain number).
local function bar(x, y, w, h, fraction, color, extra)
	local function fill(f)
		return UDim2.fromScale(math.clamp(f, 0, 1), 1)
	end
	local size = if type(fraction) == "number" then fill(fraction) else fraction:map(fill)
	local visible = if type(fraction) == "number"
		then fraction > 0
		else fraction:map(function(f)
			return f > 0
		end)
	local children = {
		Round = K.corner(4),
		Edge = K.stroke(K.ink, 2),
		Studs = if h >= 18
			then e("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = K.studs,
				ImageTransparency = 0.88,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(30, 30),
			}, { Round = K.corner(4) })
			else nil,
		Fill = e(
			"Frame",
			{ Size = size, Visible = visible, BorderSizePixel = 0, BackgroundColor3 = color, ZIndex = 2 },
			{ Round = K.corner(3), Face = K.plate(color, 3, true) }
		),
	}
	for key, value in extra or {} do
		children[key] = value
	end
	return K.frame(
		x,
		y,
		w,
		h,
		children,
		{ BackgroundColor3 = Color3.fromHex("29384A"), BackgroundTransparency = 0.06, ZIndex = 3 }
	)
end

local function RebirthReady(p)
	local wasReady = React.useRef(p.ready)
	React.useEffect(function()
		if p.live and p.ready and not wasReady.current and Players.LocalPlayer:GetAttribute("TipsReady") then
			Toasts.Push(
				"milestone",
				("Ready to rebirth! Cash & Power ×%g"):format(Progression.RebirthMultiplier(p.rebirth + 1)),
				{ key = "RebirthReady", sound = "RebirthReady" }
			)
		end
		wasReady.current = p.ready
	end, { p.live, p.ready, p.rebirth })
	return nil
end

local function alertBadge(x, size)
	return K.frame(x, -5, size, size, {
		Round = K.corner(size / 2),
		Edge = K.stroke(K.ink, 2),
		Mark = K.label("!", 0, -1, size, size, size - 3),
	}, { BackgroundTransparency = 0, BackgroundColor3 = K.colors.Health, ZIndex = 10 })
end

function G.navigation(s, x, y, compact, open, live, packCount, freeReady, paused, scale)
	local w = if compact then 116 else 178
	local row = if compact then 33 elseif scale then 45 else 40
	local counterSize = if compact then 17 else 22
	local tailWidth = 55
	local parts = { RebirthReady = e(RebirthReady, { live = live, ready = s.percent >= 100, rebirth = s.rebirth }) }
	local function counter(name, top, color, icon, value, tail)
		parts[name] = K.button(name, 0, top, w, row, color, {
			Snow = winterTrim(w, row, "wallet"),
			Icon = K.icon(icon, 2, -1, row + 3, row + 3),
			Value = if name == "Wallet"
				then e(Wallet, {
					x = row + 4,
					y = 0,
					w = w - row - 10,
					h = row,
					size = counterSize,
					fallback = s.cash,
					beforePayout = s.beforePayout,
					live = live,
				})
				else K.label(
					value,
					row + 4,
					0,
					w - row - 10 - tailWidth,
					row,
					counterSize,
					{ TextXAlignment = Enum.TextXAlignment.Left }
				),
			Tail = tail and K.label(tail, w - tailWidth - 6, 0, tailWidth, row, if scale then counterSize - 2 else 19, { TextXAlignment = Enum.TextXAlignment.Right }),
		}, function()
			open(name)
		end)
	end
	if compact then
		counter("Wallet", 0, c.Cash, "Cash", "$" .. short(s.cash))
		for i, name in F.routes do
			if name == "Rewards" and not s.mature then continue end
			local layers = {
				Art = K.icon(name, 9, 0, 36, 34),
				Title = K.label(if name == "Rebirth" then s.percent .. "%" else name, -2, 28, 58, 16, 12),
			}
			if (name == "Rebirth" and s.percent >= 100) or (name == "Upgrades" and s.upgradeReady) then
				layers.Badge = alertBadge(37, 21)
			elseif name == "Pets" then
				layers.Evolve = if (s.evolutions or 0) > 0 then K.label("↑" .. s.evolutions, -4, -6, 32, 22, 16, { TextColor3 = c.Upgrades }) else nil
				layers.Badge = e(G.PackBadge, { x = 48, y = 4, count = packCount, live = live })
			elseif name == "Rewards" and freeReady then
				layers.Badge = K.label("!", 39, -6, 20, 22, 20, { TextColor3 = c.Cash })
			end
			layers.Snow = winterTrim(54, 44, "tile")
			parts[name] = K.button(name, (i - 1) % 2 * 60, 40 + math.floor((i - 1) / 2) * 50,
				54, 44, c[name], layers, function()
					open(name)
				end)
		end
		return K.frame(x, y, w, 188, parts, { Visible = not paused })
	end
	counter(
		"Rebirth progress",
		0,
		if s.percent >= 100 then c.Upgrades else c.Rewards,
		"Rebirth",
		tostring(s.rebirth),
		s.percent .. "%"
	)
	counter("Wallet", row + 7, c.Cash, "Cash", "$" .. short(s.cash))
	local tileW = (w - 8) / 2
	local captionSize = math.clamp(math.floor(tileW / 4.3), 19, 29)
	for i, name in F.routes do
		if name ~= "Rewards" or s.mature then
			local layers = {
				Art = K.icon(name, (tileW - 76) / 2, -2, 76, 73),
				Title = K.label(name, -3, 78 - captionSize, tileW + 5, captionSize + 6, captionSize),
			}
			if name == "Rewards" then
				-- I23–I25: while a reward is claimable the tile reads FREE! over a sunburst, its caption
				-- scrolls a rainbow and a big "!" wobbles out of the corner. Otherwise it goes quiet.
				layers = { Free = e(G.FreeTile, { w = tileW, h = 82, captionSize = captionSize, ready = freeReady ~= false, paused = paused, live = live }) }
			elseif (name == "Rebirth" and s.percent >= 100) or (name == "Upgrades" and s.upgradeReady) then
				layers.Badge = alertBadge(tileW - 22, 27)
			elseif name == "Pets" then
				layers.Evolve = if (s.evolutions or 0) > 0 then K.label("↑" .. s.evolutions, -4, -6, 32, 22, 16, { TextColor3 = c.Upgrades }) else nil
				layers.Badge = e(G.PackBadge, {
					x = tileW - captionSize * 0.7, y = captionSize * 0.42,
					baseScale = if scale then math.max(1, 0.55 / scale) else 1,
					count = if live then packCount else 0, live = live,
				})
			end
			layers.Snow = winterTrim(tileW, 82, "tile")
			parts[name] = K.button(
				name,
				(i - 1) % 2 * (tileW + 8),
				row * 2 + (if scale then 17 else 19) + math.floor((i - 1) / 2) * 91,
				tileW,
				82,
				c[name],
				layers,
				function()
					open(name)
				end
			)
		end
	end
	if scale then
		parts.Scale = e("UIScale", { Scale = scale })
	end
	return K.frame(x, y, w, row * 2 + (if scale then 282 else 284), parts, { Visible = not paused })
end

local function winterTrack(x, y, w, h, fraction, color, normal)
	return React.cloneElement(winterTrim(w, h, "bar"), {
		x = x, y = y, fraction = fraction, color = color, fallback = normal,
	})
end

local function winterReading(label, adjusted)
	return React.cloneElement(winterTrim(0, 0, "reading"), {
		reading = React.cloneElement(label, adjusted), fallback = label,
	})
end

function G.top(s, x, y, width, compact, step, feedback, unit)
	local h = if unit then 34 * unit elseif compact then 22 else 34
	local parts = {
		Health = winterTrack(11, 2, width - 14, h, s.hp / s.maxHp, c.Health,
			K.track(11, 2, width - 14, h, s.hp / s.maxHp, c.Health)),
		Heart = K.icon("Health", -10, -4, h + 18, h + 15),
		Reading = winterReading(
			K.label(short(s.hp) .. " / " .. short(s.maxHp), 30, 0, width - 42, h + 3, if unit then 24 * unit elseif compact then 17 else 27),
			{ TextSize = math.max(10, math.floor(h * 0.65)), Position = UDim2.fromOffset(30, 1) }
		),
	}
	-- The tutorial objective sits under this row in its own layer (client/tutorial/ObjectivePanel);
	-- while one shows, the fallback toast and the cargo line start below it.
	local nextY = h + 13 + (if step > 0 then (if compact then 40 else 55) else 0)
	if feedback then
		parts.Toast = K.label(feedback, -35, nextY, width + 70, 28, if compact then 15 else 19, { TextColor3 = c.Sand })
	elseif s.cargo > 0 then
		parts.Cargo =
			K.label("Guardian pack  ·  " .. s.cargo .. "/5", 0, nextY, width, 26, 18, { TextColor3 = c.Cash })
	end
	return K.frame(x, y, width, nextY + 32, parts)
end

G.padLabel = K.padLabel

-- Native automatic scrolling places a selected action flush against a card edge.
-- Leave space for its outline on every scrollable ancestor.
function G.revealTarget(root, target)
	local node = target.Parent
	while node and node ~= root do
		if node:IsA("ScrollingFrame") then
			local delta = target.AbsolutePosition - node.AbsolutePosition
			local window = node.AbsoluteWindowSize
			local size = target.AbsoluteSize
			local function gap(at, length, span)
				if span <= 0 or length <= 0 or length > span then
					return 0
				end
				local inset = math.min(6, (span - length) / 2)
				return at - math.clamp(at, inset, math.max(inset, span - length - inset))
			end
			local direction = node.ScrollingDirection
			local x = if direction == Enum.ScrollingDirection.Y then 0 else gap(delta.X, size.X, window.X)
			local y = if direction == Enum.ScrollingDirection.X then 0 else gap(delta.Y, size.Y, window.Y)
			if math.abs(x) > 1 or math.abs(y) > 1 then
				local desired = node.CanvasPosition + Vector2.new(x, y)
				local maximum = node.AbsoluteCanvasSize - window
				local nextPosition = Vector2.new(math.clamp(desired.X, 0, math.max(0, maximum.X)),
					math.clamp(desired.Y, 0, math.max(0, maximum.Y)))
				if (nextPosition - node.CanvasPosition).Magnitude > 1 then
					node.CanvasPosition = nextPosition
				end
			end
		end
		node = node.Parent
	end
end

-- Native directional navigation handles neighbors. Bumpers also give a complete,
-- wrapping traversal of irregular grids and buttons outside a scroll viewport.
function G.padTarget(root, current, delta, guide)
	local dialog = root:FindFirstChild("Dialog", true)
	for _, name in { "GiftPicker", "Confirm", "Prompt", "Gift", "Editions" } do
		local layer = dialog and dialog:FindFirstChild(name)
		if layer and layer.Visible and (layer:IsA("Frame") or (layer:IsA("TextButton") and not layer.Selectable)) then
			root = layer
			break
		end
	end
	local function usable(node)
		if not node or not node:IsDescendantOf(root) or not node.Selectable or node.Size.X == UDim.new(0, 0) or node.Size.Y == UDim.new(0, 0) then
			return false
		end
		if not (node:IsA("GuiButton") or node:IsA("TextBox")) or not node.Active then
			return false
		end
		local target = node
		while node and node ~= root do
			-- Offscreen cards are valid if the scroller can reveal them. Reject
			-- controls stranded outside the fixed axis of a one-way scroller.
			if node:IsA("ScrollingFrame") then
				local offset, size = target.AbsolutePosition - node.AbsolutePosition, target.AbsoluteSize
				if node.ScrollingDirection == Enum.ScrollingDirection.X and
					(offset.Y + size.Y <= 0 or offset.Y >= node.AbsoluteSize.Y) then
					return false
				elseif node.ScrollingDirection == Enum.ScrollingDirection.Y and
					(offset.X + size.X <= 0 or offset.X >= node.AbsoluteSize.X) then
					return false
				end
			end
			if node:IsA("GuiObject") and (not node.Visible or not node.Interactable) then
				return false
			end
			node = node.Parent
		end
		return true
	end
	if delta == 0 and usable(current) then
		return current
	end
	-- A tab can move native selection to its ScrollingFrame while mounting.
	-- Recover to the guided action before falling back to Close.
	if delta == 0 and usable(guide) then
		return guide
	end
	local options = {}
	local preferred
	for _, node in root:GetDescendants() do
		if node:IsA("GuiObject") and usable(node) then
			table.insert(options, node)
			if node.Name == "Back" or node.Name == "Close" or (not dialog and node.Name == "Pets") then
				preferred = node
			end
		end
	end
	if #options == 0 then
		return nil
	end
	-- Sort siblings in their authored coordinate system. Hover scales change
	-- AbsolutePosition and scrolling changes it again between button presses.
	local paths = {}
	for _, button in options do
		local path = {}
		local node = button
		while node ~= root do
			table.insert(path, 1, node)
			node = node.Parent
		end
		paths[button] = path
	end
	table.sort(options, function(a, b)
		for i, left in paths[a] do
			local right = paths[b][i]
			if not right then
				return false
			end
			if left ~= right then
				if left:IsA("GuiObject") and right:IsA("GuiObject") then
					local pa, pb = left.Position, right.Position
					if pa.Y.Scale ~= pb.Y.Scale then
						return pa.Y.Scale < pb.Y.Scale
					elseif pa.Y.Offset ~= pb.Y.Offset then
						return pa.Y.Offset < pb.Y.Offset
					elseif pa.X.Scale ~= pb.X.Scale then
						return pa.X.Scale < pb.X.Scale
					elseif pa.X.Offset ~= pb.X.Offset then
						return pa.X.Offset < pb.X.Offset
					end
				end
				return left.Name < right.Name
			end
		end
		return #paths[a] < #paths[b]
	end)
	local index = table.find(options, current)
	return if index then options[(index - 1 + delta) % #options + 1] else preferred or options[1]
end

local keys = { "M1", "E", "F", "R", "Q" }
local fixtureNames = { "Jab", "Wave", "Dash", "Surge", "Quill" }

function G.actions(s, layout, cast, remaining, alternate, liveMoves, holdBasic)
	local parts = {}
	local compact = layout.compact
	local size = if layout.moveScale then 80 elseif compact then 48 else 45
	for i, move in liveMoves or F.moves do
		local icon = liveMoves and (AbilityIcons.Moves[move.id] or rosterIcons[move.id])
		local key = if liveMoves then keys[i] else move.key
		local name = (icon and icon.label) or (if liveMoves then move.name else fixtureNames[i])
		local locked = s.petLevel < move.level
		local cd = remaining[i] or 0
		local buttonSize = if layout.moveScale then size elseif compact and i == 1 then 64 else size
		local x, y
		if layout.moveScale then
			-- Keep the first three moves around Jump and later unlocks in the outer column.
			local centers = { { -102, 0 }, { -92, -92 }, { 0, -106 }, { -193, 0 }, { -193, -92 } }
			x, y = centers[i][1] - size / 2, centers[i][2] - size / 2
		elseif compact then
			local positions = { { 0, 52 }, { -57, 38 }, { -46, -18 }, { 10, -28 }, { 64, -17 } }
			x, y = positions[i][1], positions[i][2]
		else
			x, y = (i - 1) * 61, 0
		end
		local text = if locked then "Pet Lv " .. move.level
			elseif layout.pad then K.moveLabel(i, Enum.PreferredInput.Gamepad)
			elseif game:GetService("UserInputService").PreferredInput == Enum.PreferredInput.Touch then name
			else key
		local layers = {
			Art = if locked
				then K.icon("Lock", 3, 1, buttonSize - 6, buttonSize - 6)
				elseif icon then React.createElement("ImageLabel", {
					Image = icon.image or AbilityIcons.Image,
					ImageRectOffset = icon.offset,
					ImageRectSize = icon.rectSize or AbilityIcons.RectSize,
					Position = UDim2.fromOffset(2, 2),
					Size = UDim2.fromOffset(buttonSize - 4, buttonSize - 4),
					BackgroundTransparency = 1,
					ZIndex = 3,
				}, { Round = K.corner(40) })
				elseif not liveMoves then K.icon(move.icon, 3, 1, buttonSize - 6, buttonSize - 6)
				else nil,
			Key = if layout.moveScale
				then K.label(text, -1, buttonSize - 15, buttonSize + 2, 17, 13, { TextScaled = true })
				else K.label(text, -8, buttonSize - 8, buttonSize + 16, 17, if locked then 13 else 14, {
					TextScaled = #text > 8,
				}),
		}
		if cd > 0 then
			layers.Veil = K.frame(
				1,
				1,
				buttonSize - 2,
				buttonSize - 2,
				{ Round = K.corner(40) },
				{ BackgroundColor3 = K.ink, BackgroundTransparency = 0.22, ZIndex = 4 }
			)
			-- Whole seconds above 1 s, then tenths (1.0, 0.7, 0.4, 0.1) down to ready.
			local readout = if cd > 1 then tostring(math.ceil(cd)) else string.format("%.1f", math.ceil(cd * 10) / 10)
			layers.Time = K.label(readout, 0, 0, buttonSize, buttonSize, 17)
		end
		if Flags.Get("MoveReadyFlash") and not locked then
			layers.Ready = e(ReadyRim, { active = cd > 0, size = buttonSize, slot = i, key = move.id or key })
		end
		parts[key] = K.button(key, x, y, buttonSize, buttonSize, if locked then K.ink else c.Deep, layers, function()
			cast(i)
		end, 40, if i == 1 and not locked then holdBasic else nil, if text == name then nil else name)
	end
	if not compact and s.petLevel > 0 and (not liveMoves or s.paired) then
		parts.Primary = K.frame(
			-47,
			7,
			33,
			33,
			{ Face = K.plate(if alternate then c.Cash else c.Teal, 18, false), Pet = K.icon("Pets", 0, 0, 33, 33) }
		)
	end
	if layout.moveScale then
		parts.Scale = e("UIScale", { Scale = layout.moveScale })
	end
	return K.frame(layout.x, layout.y, if layout.moveScale then 0 else 270, if layout.moveScale then 0 else 60, parts)
end

-- Values the XP group shows. Live reads the Store (shown values tween; a recent Level receipt
-- wraps the bar and changes level and maximum in the same frame), otherwise the fixture.
local function progressValues(s, live, override)
	if not live then
		return s.power, s.xp, s.goal, s.level
	end
	local level = Store.Target("Level")
	if level <= 0 then
		level = s.level
	end
	local xp = Store.Shown("XP")
	if override and os.clock() - override.at < 1.5 and override.to > level then
		level, xp = override.to, 0
	end
	return Store.Shown("Power"), xp, bat.LevelCost(level), level
end

-- H2 + F5 screen label. Power and XP follow the Store; level receipts swell the star and pop
-- "LEVEL N!" above the Power total; XP gains ride a "+N" tag on the bar's left edge.
local function BoostChips(p)
	local player = Players.LocalPlayer
	local _, refresh = React.useState(0)
	React.useEffect(function()
		local active = {}
		local connections = {}
		local function read(row)
			return (player:GetAttribute(row.effect .. "PotionUntil") or 0) > workspace:GetServerTimeNow()
		end
		local function sync(row)
			local on = read(row)
			if active[row.effect] ~= on then
				active[row.effect] = on
				Sound.Play(if on then "BuffStart" else "BuffEnd")
			end
		end
		for _, row in Progression.Potions do
			active[row.effect] = read(row)
			table.insert(connections, player:GetAttributeChangedSignal(row.effect .. "PotionUntil"):Connect(function()
				sync(row)
			end))
		end
		local elapsed = 0
		local con = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 1 then
				elapsed %= 1
				for _, row in Progression.Potions do
					sync(row)
				end
				refresh(function(t)
					return t + 1
				end)
			end
		end)
		return function()
			con:Disconnect()
			for _, connection in connections do
				connection:Disconnect()
			end
		end
	end, {})
	local now = workspace:GetServerTimeNow()
	local chips = {}
	for _, row in Progression.Potions do
		local expires = player:GetAttribute(row.effect .. "PotionUntil") or 0
		local left = math.ceil(expires - now)
		if left > 0 then
			table.insert(
				chips,
				{
					label = ("×%g %s %d:%02d"):format(row.multiplier, row.effect, left // 60, left % 60),
					color = row.colors[2],
				}
			)
		end
	end
	local width = if p.compact then math.min(88, p.width / math.max(1, #chips)) else 115
	local labels = {}
	for i, chip in chips do
		local x = if p.compact
			then (p.width - width * #chips) / 2 + (i - 1) * width
			-- Desktop chips stack to the right of the bar only: the left belongs to the pet team strip.
			else p.width + 4 + math.floor((i - 1) / 2) * width
		local y = if p.phone and #chips > 1 then (if p.solo then -90 else -72)
			elseif p.compact then -44 else (i - 1) % 2 * 20
		labels[i] = K.frame(x, y, width - 2, 18, {
			Round = K.corner(5),
			Text = K.label(chip.label, 0, 0, width - 2, 18, if p.compact then 10 else 13),
		}, { BackgroundColor3 = chip.color, BackgroundTransparency = 0.08 })
	end
	return e(React.Fragment, nil, labels)
end

function G.Progress(p)
	local s, w, h, compact, live = p.s, p.w, p.h, p.compact, p.live
	local override = React.useRef(nil)
	local refreshRef = React.useRef(nil)
	local power0, xp0, goal0, level0 = progressValues(s, live, nil)
	local powerText, setPowerText = React.useBinding(whole(power0) .. " Power")
	local fraction, setFraction = React.useBinding(if goal0 > 0 then xp0 / goal0 else 0)
	local xpText, setXpText = React.useBinding(whole(xp0) .. " / " .. whole(goal0))
	local levelText, setLevelText = React.useBinding("Level " .. level0)
	local starScale, setStarScale = React.useBinding(1)
	local tagText, setTagText = React.useBinding("")
	local tagFade, setTagFade = React.useBinding(1)
	local tagRise, setTagRise = React.useBinding(0)
	local bannerText, setBannerText = React.useBinding("")
	local bannerFade, setBannerFade = React.useBinding(1)
	local bannerScale, setBannerScale = React.useBinding(1)
	local bannerRise, setBannerRise = React.useBinding(0)
	local powerScale = usePunch("Power", 0.1, true, live)

	local function refresh()
		local power, xp, goal, level = progressValues(s, live, override.current)
		setPowerText(whole(power) .. " Power")
		setFraction(if goal > 0 then xp / goal else 0)
		setXpText(whole(xp) .. " / " .. whole(goal))
		setLevelText("Level " .. level)
	end
	refreshRef.current = refresh
	React.useEffect(refresh, { live, s.power, s.xp, s.goal, s.level })

	React.useEffect(function()
		if not live then
			return
		end
		local cancels = {}
		local lastXp = Store.Target("XP")
		local function run(slot, duration, step, finish)
			if cancels[slot] then
				cancels[slot]()
			end
			cancels[slot] = animate(duration, step, finish)
		end
		local connections = {}
		table.insert(
			connections,
			Store.On("counter", function(name, _, target)
				if name == "XP" then
					local gained = target - lastXp
					lastXp = target
					if gained > 0 then
						setTagText("+" .. whole(gained))
						run("tag", 0.9, function(alpha)
							setTagFade(math.clamp((alpha - 0.45) / 0.55, 0, 1))
							setTagRise(-10 * alpha)
						end, function()
							setTagFade(1)
						end)
					end
				end
				if name == "Power" or name == "XP" or name == "Level" then
					refreshRef.current()
				end
			end)
		)
		table.insert(
			connections,
			Store.On("level", function(receipt)
				override.current = { to = tonumber(receipt.to) or 0, at = os.clock() }
				refreshRef.current()
				task.delay(1.6, function()
					refreshRef.current()
				end)
				local reduced = Settings.Reduced()
				if not reduced then
					run("star", 0.45, function(alpha)
						setStarScale(1 + 0.5 * math.sin(math.pi * alpha))
					end, function()
						setStarScale(1)
					end)
				end
				-- Pop 1.3 → 1.0 in 0.2 s, hold, then rise slightly and fade. Chained levels re-pop.
				setBannerText("LEVEL " .. tostring(receipt.to) .. "!")
				run("banner", 1.9, function(alpha)
					local t = alpha * 1.9
					setBannerScale(if reduced or t >= 0.2 then 1 else 1.3 - 0.3 * (1 - (1 - t / 0.2) ^ 3))
					setBannerFade(if t < 1.4 then 0 else (t - 1.4) / 0.5)
					setBannerRise(-14 * alpha)
				end, function()
					setBannerFade(1)
				end)
			end)
		)
		return function()
			for _, connection in connections do
				connection.Disconnect()
			end
			for _, cancel in cancels do
				cancel()
			end
		end
	end, { live })

	local starSize = if p.phone then 62 * p.unit else h + 15
	local parts = {
		Boosts = if live then e(BoostChips, {
			width = w,
			compact = compact,
			phone = p.phone,
			solo = s.petStatus or s.petLevel == 0 or s.paired == false,
		}) else nil,
		Power = blabel({
			text = powerText,
			x = 0,
			y = if p.phone then -39 * p.unit elseif compact then -26 else -48,
			w = w,
			h = if p.phone then 34 * p.unit elseif compact then 23 else 45,
			size = if p.phone then 26 * p.unit elseif compact then 19 else 39,
			ax = 0.5,
			ay = 0.5,
			color = Color3.fromHex("D5AEFF"),
			scale = powerScale,
		}),
		LevelUp = blabel({
			text = bannerText,
			position = bannerRise:map(function(rise)
				-- Above the move row (moves span xpY-109..xpY-61), ≈72 % of picture height as at
				-- A 02:15.2; never behind the move buttons.
				return UDim2.fromOffset(w / 2, (if compact then -88 else -153) + rise)
			end),
			w = w,
			h = if compact then 26 else 50,
			size = if compact then 20 else 42,
			ax = 0.5,
			ay = 0.5,
			stroke = if compact then 3 else 4.5,
			transparency = bannerFade,
			scale = bannerScale,
			gradient = ColorSequence.new(FC.Brass, FC.Parchment),
			z = 6,
		}),
		Track = winterTrack(12, 0, w - 12, h, fraction, c.Power, bar(12, 0, w - 12, h, fraction, c.Power)),
		Badge = K.icon("Power", 0, 0, starSize, starSize, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(-13 + starSize / 2, -7 + starSize / 2),
			Size = starScale:map(function(scale)
				return UDim2.fromOffset(starSize * scale, starSize * scale)
			end),
		}),
		Gain = blabel({
			text = tagText,
			position = tagRise:map(function(rise)
				return UDim2.fromOffset(-16, h / 2 + rise)
			end),
			w = 90,
			h = 22,
			size = if compact then 13 else 18,
			ax = 1,
			ay = 0.5,
			align = Enum.TextXAlignment.Right,
			color = Color3.fromHex("D5AEFF"),
			transparency = tagFade,
		}),
		Level = blabel({
			text = levelText,
			x = h + 7,
			y = 0,
			w = w * 0.39,
			h = h,
			size = if p.phone then 24 * p.unit elseif compact then 14 else math.floor(h * 0.53),
			align = Enum.TextXAlignment.Left,
		}),
		XP = blabel({
			text = xpText,
			x = w * 0.43,
			y = 0,
			w = w * 0.57 - 10,
			h = h,
			size = if p.phone then 24 * p.unit elseif compact then 13 else math.floor(h * 0.53),
			align = Enum.TextXAlignment.Right,
		}),
	}
	parts.XP = winterReading(parts.XP, {
		Size = UDim2.fromOffset(w * 0.57 - math.max(10, h * 0.36), h),
	})
	return G.progressExtras(s, p.x, p.y, w, h, compact, p.open, parts, p.phone, p.unit)
end

function G.progressExtras(s, x, y, w, h, compact, open, parts, phone, unit)
	if s.petStatus or s.petLevel == 0 or s.paired == false then
		parts.Solo = K.label(s.petStatus or "No primary · 75% damage", 0, if compact then -67 else -64, w, if compact then 19 else 16, 15, { TextColor3 = c.Sand, TextScaled = true })
	end
	if s.mature and (phone or not compact) then
		local gap = if phone then 8 * unit else 8
		local gw = if phone then (w - 84 * unit) / 3 else math.min(132, (w - 62) / 3)
		local quickHeight = if phone then 50 * unit else 36
		local start = (w - gw * 3 - 3 * gap - quickHeight) / 2
		for i, amount in { "+15K", "+60K", "+250K" } do
			local caption = G.powerLabel(amount .. " Power")
			local inset = if phone and gw < 70 then 3 elseif phone then 18 else 26
			parts[amount] = K.button(
				amount,
				start + (i - 1) * (gw + gap),
				h + (if phone then 11 * unit else 8),
				gw,
				quickHeight,
				({ c.Cash, c.Health, c.Power })[i],
				{
					Snow = winterTrim(gw, quickHeight, "wallet"),
					Icon = if inset > 3 then K.icon("Power", 3, 1, inset - 1, quickHeight - 2) else nil,
					Value = K.label(caption, inset, 4, gw - inset - 3, quickHeight - 8, 15, { TextScaled = true }),
				},
				function()
					open(amount .. " Power")
				end
			)
		end
		parts.More = K.button(
			"More boosts",
			start + 3 * (gw + gap),
			h + (if phone then 11 * unit else 8),
			quickHeight,
			quickHeight,
			c.Teal,
			{ Arrow = K.label("›", 0, -2, quickHeight, quickHeight, 25) },
			function()
				open("Boosts")
			end
		)
	end
	return K.frame(x, y, w, h, parts)
end

-- H8: guardian intro banner and the top-centre boss bar with its lag segment. A guardian model
-- (EnemyGuardian attribute, or an EnemyId ending ".Guardian", as EnemyPlates reads it) whose
-- EnemyTargetUserId is the local player triggers one banner per engagement. The crown is a
-- placeholder built from frames until the owner supplies art (Open).
local BOSS_TAG = "BatEnemy"
local REARM = 3 -- seconds without the guardian targeting us before a new engagement counts
local BANNER_POP, BANNER_HOLD, BANNER_COLLAPSE = 0.15, 0.75, 1.0

local function isGuardian(model)
	return model:GetAttribute("EnemyGuardian") == true
		or string.match(tostring(model:GetAttribute("EnemyId") or ""), "%.Guardian$") ~= nil
end

local function guardianAlive(model)
	return model:IsDescendantOf(workspace)
		and model:GetAttribute("EnemyDefeated") ~= true
		and (tonumber(model:GetAttribute("EnemyHP")) or 0) > 0
end

local function crown(width, height)
	local brass = FC.Brass
	local function piece(x, y, w, h, rotation)
		return e("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = rotation or 0,
			BackgroundColor3 = brass,
			BorderSizePixel = 0,
		}, { Round = K.corner(2), Rim = K.stroke(K.ink, 1.6) })
	end
	local unit = width / 30
	return K.frame(0, 0, width, height, {
		Left = piece(2 * unit, 3 * unit, 9 * unit, 9 * unit, 45),
		Mid = piece(10.5 * unit, 0, 9 * unit, 9 * unit, 45),
		Right = piece(19 * unit, 3 * unit, 9 * unit, 9 * unit, 45),
		Band = e("Frame", {
			Position = UDim2.fromOffset(0, 11 * unit),
			Size = UDim2.fromOffset(width, 8 * unit),
			BackgroundColor3 = brass,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, { Round = K.corner(3), Rim = K.stroke(K.ink, 1.8) }),
	})
end

-- The tutorial is a separate ScreenGui. Its animated height and subtitle follow the
-- camera, while the boss meter uses the scaled HUD canvas.
local BOSS_BAR_HEIGHT = 38
local function guardianTop(meter, preferred)
	if not (meter and meter.Parent and meter.AbsoluteSize.Y > 0) then
		return preferred
	end
	local gui = meter:FindFirstAncestorOfClass("PlayerGui")
	local objective = gui and gui:FindFirstChild("TutorialObjective")
	local holder = objective and objective.Enabled and objective:FindFirstChild("Holder")
	if not holder or not holder.Visible then
		return preferred
	end
	local sub = holder:FindFirstChild("Sub")
	local last = if sub and sub.Visible then sub else holder
	local bottom = last.AbsolutePosition.Y + last.AbsoluteSize.Y
	local scale = meter.AbsoluteSize.Y / BOSS_BAR_HEIGHT
	return math.max(preferred, math.ceil((bottom - meter.Parent.AbsolutePosition.Y) / scale) + 6)
end

function G.BossHud(p)
	local meterRef = React.useRef(nil)
	local meterPosition, setMeterPosition = React.useBinding(UDim2.fromOffset(p.w / 2, p.barY))
	local nameText, setName = React.useBinding("")
	local hpText, setHp = React.useBinding("")
	local bannerFade, setBannerFade = React.useBinding(1)
	local bannerScale, setBannerScale = React.useBinding(1)
	local bannerY, setBannerY = React.useBinding(p.bannerY)
	local barFade, setBarFade = React.useBinding(1)
	local fill, setFill = React.useBinding(1)
	local lag, setLag = React.useBinding(1)
	local propsRef = React.useRef(p)
	propsRef.current = p
	React.useEffect(function()
		if not p.live then
			return
		end
		local userId = Players.LocalPlayer.UserId
		local lastTargeted = setmetatable({}, { __mode = "k" })
		local boss, lagValue, lagHold
		local scanAt = 0
		local cancelOut
		local function begin(model, now)
			if cancelOut then
				cancelOut()
				cancelOut = nil
			end
			local level = model:GetAttribute("EnemyLevel")
			local label = tostring(model:GetAttribute("EnemyDisplayName") or "Guardian")
			boss = { model = model, t0 = now }
			-- Reserve the phone HUD space during the intro, before the first
			-- partially visible meter frame.
			if meterRef.current then
				meterRef.current:SetAttribute("BossActive", true)
			end
			lagValue, lagHold = 1, 0
			setName(if level then label .. " Lv." .. tostring(level) else label)
			setBannerFade(1)
			setBarFade(1)
			pcall(Sound.Play, "BossIntro")
		end
		local function finish()
			boss = nil
			if meterRef.current then
				meterRef.current:SetAttribute("BossActive", nil)
			end
			cancelOut = animate(0.3, function(alpha)
				setBarFade(alpha)
				setBannerFade(1)
			end)
		end
		local connection = RunService.RenderStepped:Connect(function(dt)
			local now = os.clock()
			if now >= scanAt then
				scanAt = now + 0.2
				for _, model in CollectionService:GetTagged(BOSS_TAG) do
					if
						isGuardian(model)
						and guardianAlive(model)
						and model:GetAttribute("EnemyTargetUserId") == userId
					then
						local last = lastTargeted[model]
						lastTargeted[model] = now
						if not boss and (last == nil or now - last > REARM) then
							begin(model, now)
						end
					end
				end
				if boss and (not guardianAlive(boss.model) or now - (lastTargeted[boss.model] or 0) > REARM) then
					finish()
				end
			end
			if not boss then
				return
			end
			local model = boss.model
			local hp = tonumber(model:GetAttribute("EnemyHP")) or 0
			local maxHp = math.max(tonumber(model:GetAttribute("EnemyMaxHP")) or hp, 1)
			local fraction = math.clamp(hp / maxHp, 0, 1)
			setFill(fraction)
			setHp(whole(hp) .. "/" .. whole(maxHp))
			if fraction >= lagValue then
				lagValue, lagHold = fraction, 0
			else
				lagHold += dt
				if lagHold > 0.35 then
					lagValue = math.max(fraction, lagValue - dt * 0.5)
				end
			end
			setLag(lagValue)
			local reduced = Settings.Reduced()
			local t = now - boss.t0
			local at = propsRef.current
			local meter = meterRef.current
			local top = guardianTop(meter, at.barY)
			local position = UDim2.fromOffset(at.w / 2, top)
			if meter and meter.Position ~= position then
				setMeterPosition(position)
			end
			if t < BANNER_POP then
				local ease = 1 - (1 - t / BANNER_POP) ^ 3
				setBannerFade(1 - ease)
				setBannerScale(if reduced then 1 else 1.25 - 0.25 * ease)
				setBannerY(at.bannerY)
			elseif t < BANNER_HOLD then
				setBannerFade(0)
				setBannerScale(1)
			elseif t < BANNER_COLLAPSE then
				local u = (t - BANNER_HOLD) / (BANNER_COLLAPSE - BANNER_HOLD)
				setBannerFade(u)
				setBannerScale(if reduced then 1 else 1 - 0.3 * u)
				setBannerY(if reduced then at.bannerY else at.bannerY + (top - at.bannerY) * u)
				setBarFade(1 - u)
			else
				setBannerFade(1)
				setBarFade(0)
			end
		end)
		return function()
			connection:Disconnect()
			if cancelOut then
				cancelOut()
			end
		end
	end, { p.live })

	local k = if p.compact then 0.7 else 1
	local crownW = 46
	return e(React.Fragment, nil, {
		Banner = e("CanvasGroup", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = bannerY:map(function(y)
				return UDim2.fromOffset(p.w / 2, y)
			end),
			Size = UDim2.fromOffset(640, 118),
			BackgroundTransparency = 1,
			GroupTransparency = bannerFade,
			ZIndex = 7,
		}, {
			Scale = e("UIScale", {
				Scale = bannerScale:map(function(scale)
					return scale * k
				end),
			}),
			Crown = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromOffset(320, 4),
				Size = UDim2.fromOffset(crownW, 30),
				BackgroundTransparency = 1,
			}, { Crown = crown(crownW, 30) }),
			Name = blabel({
				text = nameText,
				x = 0,
				y = 34,
				w = 640,
				h = 50,
				size = 42,
				color = FC.Brass,
				stroke = 5,
			}),
			Hp = blabel({
				text = hpText,
				x = 0,
				y = 86,
				w = 640,
				h = 26,
				size = 22,
				color = FC.Parchment,
				stroke = 3,
			}),
		}),
		Bar = e("CanvasGroup", {
			AnchorPoint = Vector2.new(0.5, 0),
			ref = meterRef,
			Position = meterPosition,
			Size = UDim2.fromOffset(p.barW, BOSS_BAR_HEIGHT),
			BackgroundTransparency = 1,
			GroupTransparency = barFade,
			ZIndex = 7,
		}, {
			Name = blabel({
				text = nameText,
				x = 0,
				y = 0,
				w = p.barW,
				h = 18,
				size = 14,
				color = FC.Parchment,
				align = Enum.TextXAlignment.Left,
			}),
			Track = bar(0, 19, p.barW, 17, fill, c.Health, {
				Lag = e("Frame", {
					Size = lag:map(function(f)
						return UDim2.fromScale(math.clamp(f, 0, 1), 1)
					end),
					BackgroundColor3 = FC.Parchment,
					BackgroundTransparency = 0.25,
					BorderSizePixel = 0,
					ZIndex = 1,
				}, { Round = K.corner(3) }),
				Reading = blabel({
					text = hpText,
					x = 0,
					y = 0,
					w = p.barW,
					h = 17,
					size = 12,
					stroke = 1.3,
					z = 6,
				}),
			}),
		}),
	})
end

-- ── Reward entry and paid offers (build/phases/15b I23–I28) ─────────────────────────────────────

local function rays(w, h, count, color, transparency, z)
	local bars = {}
	local length = math.sqrt(w * w + h * h)
	for i = 1, count do
		bars["Ray" .. i] = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(length, math.max(4, w * 0.09)),
			Rotation = (i - 1) * 180 / count,
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Taper = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	return bars
end

-- Text with a dark stroke whose fill scrolls the shared rainbow (FREE!, ONLY).
local function rainbowText(text, x, y, w, h, size, extra, paused)
	local props = {
		Text = text,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = size,
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = 7,
	}
	for key, value in extra or {} do
		props[key] = value
	end
	return e("TextLabel", props, {
		Outline = e("UIStroke", {
			Color = K.ink,
			Thickness = if size >= 18 then 2.2 else 1.5,
			LineJoinMode = Enum.LineJoinMode.Round,
		}),
		Rainbow = e(Motion.RainbowGradient, { period = 6, paused = paused }),
	})
end

function G.FreeTile(props)
	local last = React.useRef(props.ready)
	React.useEffect(function()
		if props.live and not props.paused and props.ready and last.current == false then
			Sound.Play("FreeReady")
		end
		last.current = props.ready
	end, { props.live == true, props.paused == true, props.ready == true })
	local w, h = props.w, props.h
	local clock = Motion.useClock(props.paused)
	local captionSize = props.captionSize or 19
	local lift = if props.painted then 8 else 0
	if not props.ready then
		return e(React.Fragment, nil, {
			Art = K.icon("Rewards", 4 + lift, -2 + lift, w - 9 - 2 * lift, h - 9 - 2 * lift),
			Title = K.label("Rewards", -3, h - captionSize - 4, w + 5, captionSize + 6, captionSize,
				if props.painted then { Position = UDim2.fromScale(0.066, 0.685), Size = UDim2.fromScale(0.868, 0.21), TextScaled = true } else nil),
		})
	end
	return e(React.Fragment, nil, {
		Rays = e("CanvasGroup", {
			Position = UDim2.fromOffset(lift, lift),
			Size = UDim2.new(1, -2 * lift, 1, -2 * lift),
			BackgroundTransparency = 1,
			ZIndex = 3,
		}, {
			Round = K.corner(8),
			Bars = e(React.Fragment, nil, rays(w, h, 8, Color3.new(1, 1, 1), 0.55, 3)),
		}),
		Art = e("ImageLabel", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(w / 2 - 2, h * 0.42),
			Size = UDim2.fromOffset(w - 18 - lift, h - 22 - lift),
			Image = K.atlas,
			ImageRectOffset = Vector2.new(K.icons.Rewards % 4 * 256, math.floor(K.icons.Rewards / 4) * 256),
			ImageRectSize = Vector2.new(256, 256),
			ScaleType = Enum.ScaleType.Fit,
			Rotation = clock:map(function(t)
				return 3 * math.sin(t * 2.1)
			end),
			ZIndex = 4,
		}),
		Bang = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(w - 8, 10),
			Size = UDim2.fromOffset(28, 40),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBlack,
			Text = "!",
			TextSize = 38,
			TextColor3 = Color3.fromHex("FF3D5A"),
			Rotation = clock:map(function(t)
				return 14 + 7 * math.sin(t * 3.3)
			end),
			ZIndex = 8,
		}, {
			Outline = e("UIStroke", {
				Color = Color3.new(1, 1, 1),
				Thickness = 2.6,
				LineJoinMode = Enum.LineJoinMode.Round,
			}),
			Pulse = e("UIScale", {
				Scale = clock:map(function(t)
					return 1 + 0.06 * math.sin(t * 4.2)
				end),
			}),
		}),
		Title = rainbowText("FREE!", -3, h - captionSize - 5 - lift, w + 5, captionSize + 7, captionSize + 2, nil, props.paused),
	})
end

-- "ONLY R$ N" as one line: one font size and one scrolling rainbow across the whole line (owner,
-- 1 Dec 2026: the parts of the price must not differ in size or colour).
function G.PriceLine(props)
	local size = props.size or 16
	return rainbowText("ONLY R$ " .. tostring(props.robux), props.x, props.y, props.w, size + 6, size, nil, props.paused)
end

-- I28: three wrappers in a fan over a warm glow; every 1.6 s one of them, in turn, coin-flips.
local FAN_PACK = "Relay" -- the Starter cache holds three Relay packs (PaidShop starterBundle)
function G.OfferFan(props)
	local w, h = props.w, props.h
	local clock = Motion.useClock(props.paused)
	local turn, setTurn = React.useState(0)
	React.useEffect(function()
		if props.paused or Motion.reduced() then
			return nil
		end
		local alive = true
		task.spawn(function()
			while alive do
				task.wait(1.6)
				if alive then
					setTurn(function(n)
						return n + 1
					end)
				end
			end
		end)
		return function()
			alive = false
		end
	end, { props.paused == true })
	local ph = h * 0.9
	local pw = ph * Motion.packAspect()
	local slots = { { -0.27, -12, 2 }, { 0, 0, 3 }, { 0.27, 12, 2 } }
	local order = { 3, 1, 2 } -- right, left, middle (Fresh 30:48.1, 30:49.6, 30:51.2)
	local flipping = order[(turn - 1) % 3 + 1]
	local parts = {
		Glow = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.54),
			Size = UDim2.fromOffset(w * 0.92, h * 0.82),
			BackgroundColor3 = c.Cash,
			BackgroundTransparency = clock:map(function(t)
				return 0.68 + 0.14 * math.sin(t * 2.4)
			end),
			BorderSizePixel = 0,
			ZIndex = 1,
		}, {
			Round = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
	}
	for i, slot in slots do
		parts["Pack" .. i] = e(Motion.CoinSpin, {
			x = w / 2 + slot[1] * w - pw / 2,
			y = (h - ph) / 2 + math.abs(slot[1]) * 10,
			w = pw,
			h = ph,
			rotation = slot[2],
			spin = if turn > 0 and flipping == i then turn else nil,
			turn = 0.3,
			zIndex = slot[3] + 1,
		}, {
			Wrapper = e(Motion.PackArt, { pack = FAN_PACK, zIndex = slot[3] + 1 }),
			-- Owner, 2 Dec 2026: no card behind the packs; a scrolling rainbow stroke hugs each wrapper.
			Outline = e("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = slot[3] + 2,
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(0, 3) }),
				Stroke = e("UIStroke", {
					Thickness = 2.5,
					Color = Color3.new(1, 1, 1),
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					LineJoinMode = Enum.LineJoinMode.Round,
				}, {
					Rainbow = e(
						Motion.RainbowGradient,
						{ period = 3, offset = i * 0.7, rotation = 45, saturation = 0.9, paused = props.paused }
					),
				}),
			}),
		})
	end
	return e("Frame", {
		Position = UDim2.fromOffset(props.x, props.y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, parts)
end

local function starburst(x, y, size, color, z)
	local points = {}
	for i = 0, 1 do
		points["Point" .. i] = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size, size),
			Rotation = i * 45,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = z,
		}, { Edge = e("UIStroke", { Color = K.ink, Thickness = 1.5 }) })
	end
	return e(React.Fragment, nil, points)
end

function G.offers(x, y, open, available, paused, scale, phone)
	-- Share the pack fan, pricing and actions on every platform.
	local w = if phone then 158 else 138
	local giftSize = if phone then 46 else 34
	local rowH = if phone then 63 else 46
	local parts = {
		-- The card and its displayed price share one purchase target.
		Offer = e(K.Button, {
			-- One boost-height row above 2x Power, spanning the gift button and the bar.
			x = -giftSize - (if phone then 6 else 8),
			y = (if phone then 153 else 146) - rowH - 10,
			w = w + giftSize + (if phone then 6 else 8),
			h = rowH,
			color = c.Shop,
			plain = true,
			silent = true,
			silentHover = true,
			activate = function()
				open("Starter cache", true)
			end,
			layers = function(state)
				return { Pack = e(StarterPackOffer, {
					w = w + giftSize + (if phone then 6 else 8), h = rowH, paused = paused, hover = state.hover,
				}) }
			end,
		}),
	}
	if not available["Starter cache"] then
		parts.Offer = nil
	end
	for i, kind in { "Power", "Cash" } do
		local top = (if phone then 153 else 146) + (i - 1) * (if phone then 100 else 74)
		local route = G.boostRoute(kind)
		local face = {
			Snow = winterTrim(w, rowH, "bar"),
			Burst = starburst(
				w * 0.62,
				rowH / 2,
				30,
				if kind == "Power" then Color3.fromHex("E640C8") else Color3.fromHex("4FD06A"),
				3
			),
			Art = K.icon(kind, 2, (rowH - 44) / 2, 44, 44),
			Title = K.label(route or "128× " .. kind, 40, rowH / 2 - 12, w - 44, 24, if phone then 23 else 20,
				{ TextScaled = true, TextWrapped = false }),
		}
		if route then
			local function buy()
				open(route)
			end
			parts[kind] = K.button(route, 0, top, w, rowH, c[kind], face, buy)
			parts[kind .. "Price"] = G.PriceLine({
				x = 0, y = top + rowH + 1, w = w, robux = offers[G.quickOffers[route]].price,
				size = if phone then 20 else 15, paused = paused,
			})
			parts[kind .. "PriceHit"] = e("TextButton", {
				Position = UDim2.fromOffset(0, top + rowH),
				Size = UDim2.fromOffset(w, if phone then 29 else 24),
				BackgroundTransparency = 1, Text = "", Selectable = false, ZIndex = 9,
				[React.Event.Activated] = buy,
			})
		else
			-- At the catalog ceiling only gifting remains actionable.
			face.Snow = React.cloneElement(face.Snow, {
				color = c[kind],
				fallback = e(React.Fragment, nil, { Plate = K.plate(c[kind], 8, true), Burst = face.Burst }),
			})
			face.Burst = nil
			parts[kind] = K.frame(0, top, w, rowH, face, { ZIndex = 4 })
			parts[kind .. "Max"] = K.label("MAX", 0, top + rowH + 1, w,
				if phone then 28 else 23, if phone then 20 else 15, { TextColor3 = c.Upgrades })
		end
		parts["Gift" .. kind] = K.button("Gift " .. kind, -giftSize - (if phone then 6 else 8),
			top + (rowH - giftSize) / 2, giftSize, giftSize, c.Shop, {
			Art = K.icon("Rewards", 1, 1, giftSize - 2, giftSize - 2),
		}, function()
			open("Gift " .. kind)
		end)
	end
	parts.Scale = e("UIScale", { Scale = scale })
	return K.frame(x, y, w, if phone then 350 else 290, parts)
end

return G
