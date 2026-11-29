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

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local e = React.createElement
local feedbackFolder = script.Parent.Parent.feedback
local Store = require(feedbackFolder.Store)
local Flags = require(feedbackFolder.Flags)
local Settings = require(feedbackFolder.Settings)
local Sound = require(feedbackFolder.Sound)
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
		text = text,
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
		Scale = e("UIScale", { Scale = scale }),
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

function G.navigation(s, x, y, compact, open, live, packCount)
	local w = if compact then 116 else 178
	local row = if compact then 33 else 40
	local parts = {}
	local function counter(name, top, color, icon, value, tail)
		parts[name] = K.button(name, 0, top, w, row, color, {
			Icon = K.icon(icon, 2, -1, row + 3, row + 3),
			Value = if name == "Wallet"
				then e(Wallet, {
					x = row + 4,
					y = 0,
					w = w - row - 10,
					h = row,
					size = if compact then 17 else 22,
					fallback = s.cash,
					live = live,
				})
				else K.label(
					value,
					row + 4,
					0,
					w - row - 10,
					row,
					if compact then 17 else 22,
					{ TextXAlignment = Enum.TextXAlignment.Left }
				),
			Tail = tail and K.label(tail, w - 61, 0, 55, row, 19, { TextXAlignment = Enum.TextXAlignment.Right }),
		}, function()
			open(name)
		end)
	end
	if compact then
		counter("Wallet", 0, c.Cash, "Cash", "$" .. short(s.cash))
		parts.Menu = K.button("Menu", 0, 40, w, 46, c.Teal, {
			Art = K.icon("Worlds", 4, 3, 39, 39),
			Title = K.label("Menu", 42, 0, w - 46, 46, 19),
		}, function()
			open("Menu")
		end)
		return K.frame(x, y, w, 88, parts)
	end
	counter(
		"Rebirth progress",
		0,
		if s.percent >= 100 then c.Upgrades else c.Rewards,
		"Rebirth",
		tostring(s.rebirth),
		s.percent .. "%"
	)
	counter("Wallet", 47, c.Cash, "Cash", "$" .. short(s.cash))
	for i, name in F.routes do
		if name ~= "Rewards" or s.mature then
			local layers = { Art = K.icon(name, 4, -2, 76, 73), Title = K.label(name, -3, 59, 90, 25, 19) }
			if name == "Rebirth" then
				layers.Badge = K.label(s.percent .. "%", -4, -8, 44, 18, 14, { TextColor3 = Color3.fromHex("ACFFC2") })
			elseif name == "Rewards" then
				layers.Badge = K.label("!", 68, -8, 20, 22, 21, { TextColor3 = c.Cash })
			elseif name == "Pets" then
				layers.Badge = e(G.PackBadge, { x = 72, y = 6, count = if live then packCount else 0, live = live })
			end
			parts[name] = K.button(
				name,
				(i - 1) % 2 * 93,
				99 + math.floor((i - 1) / 2) * 91,
				85,
				82,
				c[name],
				layers,
				function()
					open(name)
				end
			)
		end
	end
	return K.frame(x, y, w, 364, parts)
end

function G.top(s, x, y, width, compact, step, feedback)
	local h = if compact then 22 else 34
	local title = F.steps[step]
	if step == 4 then
		title = "Reach Level 10  ·  " .. s.level .. "/10"
	end
	local parts = {
		Health = K.track(11, 2, width - 14, h, s.hp / s.maxHp, c.Health),
		Heart = K.icon("Health", -10, -4, h + 18, h + 15),
		Reading = K.label(short(s.hp) .. " / " .. short(s.maxHp), 30, 0, width - 42, h + 3, if compact then 17 else 27),
	}
	local nextY = h + 13
	if title then
		local oh = if compact then 32 else 47
		parts.Objective = K.frame(0, nextY, width, oh, {
			Plate = K.plate(c.Teal, 8, false),
			Text = K.label(title, 3, 0, width - 6, oh - 8, if compact then 13 else (if #title > 23 then 17 else 22)),
			Progress = K.track(9, oh - 10, width - 18, 5, s.progress, Color3.fromHex("90F1CF")),
		})
		nextY += oh + 8
	end
	if feedback then
		parts.Toast = K.label(feedback, -35, nextY, width + 70, 28, if compact then 15 else 19, { TextColor3 = c.Sand })
	elseif s.cargo > 0 then
		parts.Cargo =
			K.label("Guardian pack  ·  " .. s.cargo .. "/5", 0, nextY, width, 26, 18, { TextColor3 = c.Cash })
	end
	return K.frame(x, y, width, nextY + 32, parts)
end

local keys = { "M1", "E", "F", "R", "Q" }
local fixtureNames = { "Jab", "Wave", "Dash", "Surge", "Quill" }

function G.actions(s, layout, cast, remaining, alternate, liveMoves, holdBasic)
	local parts = {}
	local compact = layout.compact
	local size = if compact then 48 else 45
	for i, move in liveMoves or F.moves do
		local icon = liveMoves and (AbilityIcons.Moves[move.id] or rosterIcons[move.id])
		local key = if liveMoves then keys[i] else move.key
		local name = (icon and icon.label) or (if liveMoves then move.name else fixtureNames[i])
		local locked = s.petLevel < move.level
		local cd = remaining[i] or 0
		local buttonSize = if compact and i == 1 then 64 else size
		local x, y
		if compact then
			local positions = { { 0, 52 }, { -57, 38 }, { -46, -18 }, { 10, -28 }, { 64, -17 } }
			x, y = positions[i][1], positions[i][2]
		else
			x, y = (i - 1) * 61, 0
		end
		local text = if locked
				and i == 5
				and s.petLevel > 0
			then (move.level - s.petLevel) .. " evo"
			elseif locked then "Lv " .. move.level
			elseif compact then name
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
			Key = K.label(text, -8, buttonSize - 8, buttonSize + 16, 17, if locked then 13 else 14),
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
			layers.Ready = e(ReadyRim, { active = cd > 0, size = buttonSize })
		end
		parts[key] = K.button(key, x, y, buttonSize, buttonSize, if locked then K.ink else c.Deep, layers, function()
			cast(i)
		end, 40, if i == 1 and not locked then holdBasic else nil)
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
	return K.frame(layout.x, layout.y, 270, 60, parts)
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

	local starSize = h + 15
	local parts = {
		Power = blabel({
			text = powerText,
			x = 0,
			y = if compact then -26 else -48,
			w = w,
			h = if compact then 23 else 45,
			size = if compact then 19 else 39,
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
				return UDim2.fromOffset(w / 2, (if compact then -52 + 13 else -138) + rise)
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
		Track = bar(12, 0, w - 12, h, fraction, c.Power),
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
			size = if compact then 14 else math.floor(h * 0.53),
			align = Enum.TextXAlignment.Left,
		}),
		XP = blabel({
			text = xpText,
			x = w * 0.43,
			y = 0,
			w = w * 0.57 - 10,
			h = h,
			size = if compact then 13 else math.floor(h * 0.53),
			align = Enum.TextXAlignment.Right,
		}),
	}
	return G.progressExtras(s, p.x, p.y, w, h, compact, p.open, parts)
end

function G.progressExtras(s, x, y, w, h, compact, open, parts)
	if s.petStatus or s.petLevel == 0 or s.paired == false then
		parts.Solo = K.label(s.petStatus or "No primary · 75% damage", 0, -65, w, 20, 15, { TextColor3 = c.Sand })
	end
	if s.mature and not compact then
		local gw = math.min(132, (w - 62) / 3)
		local start = (w - gw * 3 - 54) / 2
		for i, amount in { "+15K", "+60K", "+250K" } do
			parts[amount] = K.button(
				amount,
				start + (i - 1) * (gw + 8),
				h + 8,
				gw,
				29,
				({ c.Cash, c.Health, c.Power })[i],
				{ Icon = K.icon("Power", 3, 1, 27, 27), Value = K.label(amount, 26, 0, gw - 30, 29, 19) },
				function()
					open(amount .. " Power")
				end
			)
		end
		parts.More = K.button(
			"More boosts",
			start + 3 * (gw + 8),
			h + 8,
			30,
			29,
			c.Teal,
			{ Arrow = K.label("›", 0, -2, 30, 29, 25) },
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

function G.BossHud(p)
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
			lagValue, lagHold = 1, 0
			setName(if level then label .. " Lv." .. tostring(level) else label)
			setBannerFade(1)
			setBarFade(1)
			pcall(Sound.Play, "BossIntro")
		end
		local function finish()
			boss = nil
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
				setBannerY(if reduced then at.bannerY else at.bannerY + (at.barY - at.bannerY) * u)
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
			Position = UDim2.fromOffset(p.w / 2, p.barY),
			Size = UDim2.fromOffset(p.barW, 38),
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

function G.offers(x, y, open, timeLeft)
	local w = 138
	local parts = {
		Offer = K.button("Starter cache", 0, 0, w, 84, c.Shop, {
			Art = K.icon("Rewards", -3, 15, 69, 69),
			Pet = K.icon("Pets", 44, 10, 77, 71),
			Time = K.label(timeLeft, w - 62, -10, 64, 23, 15, { TextColor3 = c.Sand }),
			Title = K.label("Starter cache", -3, 61, w + 6, 24, 19),
		}, function()
			open("Starter cache")
		end),
		CachePrice = K.label("R$ 25", 0, 86, w, 17, 15, { TextColor3 = c.Sand }),
	}
	for i, kind in { "Power", "Cash" } do
		local top = 112 + (i - 1) * 78
		parts[kind] = K.button("Double " .. kind, 0, top, w, 49, c[kind], {
			Art = K.icon(kind, 2, 0, 47, 46),
			Title = K.label("2× " .. kind, 37, 0, w - 40, 49, 19),
		}, function()
			open("2× " .. kind)
		end)
		parts[kind .. "Price"] = K.label("R$ 3", 0, top + 50, w, 21, 15, { TextColor3 = c.Sand })
		parts["Gift" .. kind] = K.button("Gift " .. kind, -42, top + 6, 34, 35, c.Shop, {
			Art = K.icon("Rewards", 1, 1, 32, 32),
		}, function()
			open("Gift " .. kind)
		end)
	end
	return K.frame(x, y, w, 262, parts)
end

return G
