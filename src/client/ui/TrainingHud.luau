-- One quote and one purchase queue for the physical board and mounted controls.
local R = game:GetService("ReplicatedStorage")
local React = require(R.Packages.React)
local P = require(R.Shared.Progression)
local K = require(script.Parent.HudKit)
local Motion = require(script.Parent.UiMotion)
local player = game.Players.LocalPlayer
local e, rgb, c = React.createElement, Color3.fromHex, K.colors
local Hud = {}
local changed = Instance.new("BindableEvent")
local actions, quote

function Hud.Update(owner, state)
	if not state and owner ~= actions then
		return
	end
	actions, quote = if state then owner else nil, state
	changed:Fire()
end

local function training()
	return player:GetAttribute("BatTraining") == true
end

function Hud.useVisible(live)
	local visible, set = React.useState(training())
	local closing, exit = React.useState(false)
	React.useEffect(function()
		local timer
		local function sync()
			if timer then
				task.cancel(timer)
				timer = nil
			end
			local active = training()
			exit(not active)
			if active or Motion.reduced() then
				set(active)
			else
				timer = task.delay(0.16, function()
					timer = nil
					set(false)
				end)
			end
		end
		local conn = player:GetAttributeChangedSignal("BatTraining"):Connect(sync)
		sync()
		return function()
			if timer then
				task.cancel(timer)
			end
			conn:Disconnect()
		end
	end, {})
	return live and visible, closing
end

local function rate(tier, clears)
	return P.Short(
		math.round(P.StationGain(tier, clears) * (player:GetAttribute("PowerMultiplier") or 1) / P.Station.Interval)
	)
end

local function dumbbell()
	local function part(x, y, w, h, color)
		return K.frame(x, y, w, h, { Round = K.corner(4), Edge = K.stroke(K.ink, 2) }, {
			BackgroundTransparency = 0,
			BackgroundColor3 = rgb(color),
			ZIndex = 4,
		})
	end
	return K.frame(0, 0, 64, 64, {
		Bar = part(1, 28, 62, 9, "E1F5FF"),
		Left = part(10, 11, 12, 42, "429DFF"),
		Right = part(42, 11, 12, 42, "429DFF"),
		CapL = part(3, 18, 8, 28, "90EBFF"),
		CapR = part(53, 18, 8, 28, "90EBFF"),
	}, { Rotation = -30 })
end

local function weight(x, y, size)
	return K.frame(x, y, 64, 64, {
		Scale = e("UIScale", { Scale = size / 64 }),
		Art = dumbbell(),
	}, { ZIndex = 6 })
end

function Hud.prompt(key, clears, activate)
	return K.button("Deadlift", 6, 5, 200, 51, c.Power, {
		Weight = weight(6, 8, 34),
		Name = K.label("Deadlift", 43, 1, 105, 25, 20),
		Key = K.frame(152, 6, 39, 21, {
			Plate = K.plate(c.Teal, 6, false),
			Label = K.label(key, 0, 0, 39, 21, 14),
		}, { ZIndex = 6 }),
		Rate = K.label(
			"+" .. rate(player:GetAttribute("StationTier") or 1, clears) .. " Power/s",
			36,
			26,
			162,
			21,
			15,
			{ TextColor3 = rgb("AEFFDA") }
		),
	}, activate)
end

function Hud.Panel(p)
	-- On a short touchscreen the bar at the bottom of a rep otherwise falls
	-- behind the buttons. Let Roblox retain orbit, zoom and camera ownership.
	React.useEffect(function()
		local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not p.phone or not p.touch or p.closing or not human then
			return
		end
		local previous = human.CameraOffset
		local framed = previous - Vector3.yAxis * 2
		human.CameraOffset = framed
		return function()
			if human.Parent and human.CameraOffset == framed then
				human.CameraOffset = previous
			end
		end
	end, { p.phone, p.touch, p.closing })
	local _, refresh = React.useReducer(function(n)
		return n + 1
	end, 0)
	local offset, move = React.useBinding(0)
	local glow, light = React.useBinding(0)
	local state = quote
	local tier = if state then state.tier else player:GetAttribute("StationTier") or 1
	local last = React.useRef(tier)
	React.useEffect(function()
		local a = changed.Event:Connect(refresh)
		local b = player:GetAttributeChangedSignal("PowerMultiplier"):Connect(refresh)
		refresh()
		return function()
			a:Disconnect()
			b:Disconnect()
		end
	end, {})
	React.useLayoutEffect(function()
		local upgrade = not p.closing and tier > last.current
		last.current = tier
		if Motion.reduced() then
			move(0)
			light(0)
			return
		end
		local start = os.clock()
		local function animate()
			local t = math.min(1, (os.clock() - start) / (if p.closing then 0.16 elseif upgrade then 0.55 else 0.2))
			move(if p.closing then 182 * t ^ 2 elseif upgrade then 0 else 182 * (1 - t) ^ 3)
			light(if upgrade then 1 - t else 0)
			return t >= 1
		end
		animate()
		local conn
		conn = game:GetService("RunService").RenderStepped:Connect(function()
			if animate() then
				conn:Disconnect()
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, { tier, p.closing })
	local rank = if state then state.quote else tier
	local maxed = rank >= P.Station.MaxTier
	local short = p.phone or p.height < 580
	local buttonY = if short then 68 else 98
	local height = buttonY + 60
	local function button(name, x, w, color, label, callback, disabled, size)
		return e(K.Button, {
			name = name,
			x = x,
			y = buttonY,
			w = w,
			h = 51,
			color = if disabled then c.Disabled else color,
			disabled = disabled,
			layers = { Label = K.label(label, 2, 0, w - 4, 51, size or 18) },
			activate = function()
				if training() and game:GetService("ProximityPromptService").Enabled and callback then
					callback()
				end
			end,
		})
	end
	local factor = math.min(if p.phone then 1 else 1.05, p.width * 0.55 / 446, p.height * 0.33 / height)
	local function hint(key, pad)
		return if p.pad then pad .. "  " elseif p.touch then "" else key .. "  "
	end
	local body = {
		Scale = e("UIScale", { Scale = factor }),
		Base = K.plate(c.Shell, 12, false),
		Header = K.frame(5, 5, 436, 41, {
			Plate = K.plate(c.Power, 9, true),
			Weight = weight(6, 3, 35),
			Title = K.label("Deadlifting", 43, 0, 145, 41, 22),
			Bolt = K.icon("Power", 193, 2, 37, 37),
			Rate = K.label(
				"+" .. rate(tier, p.clears) .. " Power/s",
				230,
				1,
				202,
				39,
				if #rate(tier, p.clears) > 6 then 18 else 20,
				{
					TextColor3 = glow:map(function(t)
						return Color3.new(1, 1, 1):Lerp(c.Upgrades, t)
					end),
				}
			),
		}, { ZIndex = 3 }),
		Upgrade = K.label("Upgrade Lifting", 8, 47, 172, 26, 19, { TextColor3 = c.Cash }),
		Level = K.label(if maxed then "Lv. " .. tier else "Lv. " .. rank .. " → " .. (rank + 1), 8, 71, 172, 21, 16),
		Next = K.label(
			if not state then "Loading…" elseif maxed then "" else "Next  +" .. rate(rank + 1, p.clears) .. " Power/s",
			182,
			47,
			258,
			26,
			18,
			{ TextColor3 = rgb("A2FFCB") }
		),
		Note = K.label(
			if not state or maxed
				then ""
				elseif state.busy then "Upgrading…"
				elseif not state.affordable then "Not enough cash"
				else "Choose cash or Robux",
			182,
			72,
			258,
			19,
			14,
			{ TextColor3 = if state and not state.affordable then rgb("FFABAD") else Color3.new(1, 1, 1) }
		),
		Pen = button("PenView", 268, 89, c.Worlds, hint("V", "↓") .. "Pen view", Hud.penView, false, 14),
		Leave = button("Leave", 365, 73, c.Health, hint("Q", K.padLabel("ButtonY")) .. "Leave", Hud.leave, false, 14),
	}
	if short then
		body.Upgrade = K.label("Upgrade Lifting", 6, 45, 137, 23, 15, { TextColor3 = c.Cash })
		body.Level =
			K.label(if maxed then "Lv. " .. tier else "Lv. " .. rank .. " → " .. (rank + 1), 143, 45, 107, 23, 14)
		body.Next = K.label(
			if not state or maxed then "" else "Next +" .. rate(rank + 1, p.clears) .. " Power/s",
			250,
			45,
			190,
			23,
			15,
			{ TextColor3 = rgb("A2FFCB") }
		)
		body.Note = nil
	end
	if state and not maxed then
		body.Cash = button(
			"LiftCash",
			8,
			140,
			c.Upgrades,
			(if short and not state.affordable then "Need " else state.shortcut) .. "$" .. P.Short(P.StationPrice(rank)),
			actions.cash,
			state.requesting or not state.affordable,
			if short and not state.affordable then 14 else 17
		)
		body.Robux = button(
			"LiftRobux",
			156,
			104,
			c.Robux,
			state.padOffer .. "R$ " .. P.StationRobux(rank),
			actions.offer,
			state.busy or not actions.offer,
			16
		)
	else
		body.Limit = K.label(
			if not state then "Loading…" elseif state.busy then "Upgrading…" else "MAX LEVEL",
			8,
			buttonY,
			252,
			51,
			23,
			{ TextColor3 = c.Cash }
		)
	end
	return K.frame(0, 0, 446, height, body, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = offset:map(function(dy)
			return UDim2.fromOffset(p.width / 2, p.height - 8 + dy)
		end),
		ZIndex = 9,
	})
end
return Hud
