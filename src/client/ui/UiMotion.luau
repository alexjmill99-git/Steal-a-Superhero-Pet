--!nonstrict
-- Shared UI motion (build/phases/15b, rows I1–I30): one RenderStepped driver for every spring,
-- clock, cascade and coin flip on the HUD, so a full grid or offer rail costs one connection.
--
--   useSpring(target, opts)  binding that springs toward `target` (under-damped: overshoots once)
--   useClock()               binding of os.clock(), frozen while Reduced Effects is on
--   useAppear(index)         0 → 1 entrance for the index-th item of a cascade (I13)
--   Pop                      hover-grow / press-squash / cascade wrapper for a w×h child (I6, I13)
--   CoinSpin                 grows and turns its child one full turn about the vertical axis (I1, I28)
--   PackArt                  a pack wrapper that fills its parent (for CoinSpin)
--   rainbow(t, shift)        ColorSequence for the scrolling FREE! / ONLY gradient (I24, I26)
--   hue(t, period)           a cycling colour (I26 Robux glyph)
local RunService = game:GetService("RunService")
local React = require(game.ReplicatedStorage.Packages.React)
local e = React.createElement

local feedback = script.Parent.Parent:FindFirstChild("feedback")
local Settings = feedback and feedback:FindFirstChild("Settings") and require(feedback.Settings)

local Sound = feedback and feedback:FindFirstChild("Sound") and require(feedback.Sound)
local inputService = game:GetService("UserInputService")
local Motion = {}

function Motion.mousePreferred(): boolean
	return inputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end
local reduced = Settings ~= nil and Settings.Reduced()
if Settings then
	Settings.Start()
	Settings.Changed:Connect(function(name)
		if name == "ReducedEffects" or name == "ReducedMotionEnabled" then
			reduced = Settings.Reduced()
		end
	end)
end

function Motion.reduced(): boolean
	return reduced
end

-- One driver. Each subscriber is a function(dt, now) returning true while it still needs frames.
local subscribers = {}
local connection
local function drive(dt)
	local now = os.clock()
	local any = false
	for fn in subscribers do
		local ok, keep = pcall(fn, dt, now)
		if ok and keep ~= false then
			any = true
		else
			subscribers[fn] = nil
		end
	end
	if not any and connection then
		connection:Disconnect()
		connection = nil
	end
end
local function subscribe(fn)
	subscribers[fn] = true
	if not connection then
		connection = RunService.RenderStepped:Connect(drive)
	end
	return function()
		subscribers[fn] = nil
	end
end
Motion.subscribe = subscribe

-- Spring toward `target`. `speed` is the natural frequency in Hz, `damping` < 1 overshoots.
-- The default (5 Hz, 0.42) overshoots about 20 % of the step and settles in about 0.15 s,
-- matching the rail button's release (Fresh 30:41.8–30:42.0).
function Motion.useSpring(target: number, opts)
	opts = opts or {}
	local initial = if opts.initial ~= nil then opts.initial else target
	local binding, setBinding = React.useBinding(initial)
	local state = React.useRef(nil)
	if state.current == nil then
		state.current = { x = initial, v = 0, target = target, running = false }
	end
	local s = state.current
	s.target = target
	s.speed = opts.speed or 5
	s.damping = opts.damping or 0.42
	React.useEffect(function()
		if Motion.reduced() or opts.instant then
			s.x, s.v = s.target, 0
			setBinding(s.x)
			return
		end
		if s.running or (math.abs(s.x - s.target) < 1e-3 and math.abs(s.v) < 1e-3) then
			return
		end
		s.running = true
		s.unsubscribe = subscribe(function(dt)
			if Motion.reduced() then
				s.x, s.v, s.running = s.target, 0, false
				setBinding(s.x)
				return false
			end
			local w = 2 * math.pi * s.speed
			dt = math.min(dt, 1 / 30)
			-- Semi-implicit Euler in two half steps: stable at 30 fps for these frequencies.
			for _ = 1, 2 do
				local h = dt / 2
				local a = -w * w * (s.x - s.target) - 2 * s.damping * w * s.v
				s.v += a * h
				s.x += s.v * h
			end
			setBinding(s.x)
			if math.abs(s.x - s.target) < 5e-4 and math.abs(s.v) < 5e-3 then
				s.x, s.v = s.target, 0
				setBinding(s.x)
				s.running = false
				return false
			end
			return true
		end)
		return nil
	end, { target })
	React.useEffect(function()
		return function()
			s.running = false
			if s.unsubscribe then
				s.unsubscribe()
			end
		end
	end, {})
	return binding
end

-- A clock binding for idle loops. Reduced Effects or `paused` (e.g. when a full menu covers the
-- HUD rail) freezes it so hidden gradients and wobbles don't run behind panels.
function Motion.useClock(paused: boolean?)
	local binding, setBinding = React.useBinding(os.clock())
	React.useEffect(function()
		local stop
		local function sync()
			if paused or (Settings and Settings.Reduced()) then
				if stop then
					stop()
					stop = nil
				end
			elseif not stop then
				stop = subscribe(function(_, now)
					setBinding(now)
					return true
				end)
			end
		end
		sync()
		local change = Settings and Settings.Changed:Connect(function(name)
			if name == "ReducedEffects" or name == "ReducedMotionEnabled" then
				sync()
			end
		end)
		return function()
			if stop then
				stop()
			end
			if change then
				change:Disconnect()
			end
		end
	end, { paused == true })
	return binding
end

-- I13: tiles pop in left to right, about 0.045 s apart, the whole grid within about 0.35 s.
-- Starts at scale 0 (invisible) until its beat fires so pre-cascade tiles never sit at 20% size.
local STAGGER, STAGGER_CAP = 0.045, 0.35
function Motion.useAppear(index: number?, tileCascade: boolean?)
	local shown, setShown = React.useState(index == nil or Motion.reduced())
	React.useEffect(function()
		if shown then
			return nil
		end
		local delay = math.min((index or 0) * STAGGER, STAGGER_CAP)
		local function reveal()
			setShown(true)
			if Sound and tileCascade and index and index >= 2 and index < 10 and not Motion.reduced() then
				Sound.Play("UIGridCascade")
			end
		end
		if delay <= 0 then
			reveal()
			return nil
		end
		local thread = task.delay(delay, reveal)
		return function()
			pcall(task.cancel, thread)
		end
	end, {})
	return Motion.useSpring(
		if shown then 1 else 0,
		{ initial = if shown then 1 else 0, speed = 4.6, damping = 0.56 }
	)
end

-- Wraps a child laid out in a w×h box at (0, 0). Grows on hover, squashes on press, springs back
-- with an overshoot, and pops in as part of a cascade when `index` is given.
function Motion.Pop(props)
	local hover, setHover = React.useState(false)
	local pressed, setPressed = React.useState(false)
	local body = React.useRef(nil)
	local target = if pressed then (props.pressScale or 0.92) elseif hover then (props.hoverScale or 1.05) else 1
	if props.still then
		target = 1
	end
	local feel = Motion.useSpring(target)
	local appear = Motion.useAppear(props.index, true)
	-- The child button covers this frame and takes the pointer, so listen on the button itself.
	React.useEffect(function()
		local frame = body.current
		if not frame then
			return nil
		end
		local connections = {}
		local bound
		local pressedAt = 0
		local function isPress(input)
			return input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
		end
		local function bind(button)
			if bound or not button:IsA("GuiButton") then
				return
			end
			bound = button
			table.insert(
				connections,
				button.MouseEnter:Connect(function()
					setHover(true)
				end)
			)
			table.insert(
				connections,
				button.MouseLeave:Connect(function()
					setHover(false)
					setPressed(false)
				end)
			)
			table.insert(
				connections,
				button.SelectionGained:Connect(function()
					setHover(true)
				end)
			)
			table.insert(
				connections,
				button.SelectionLost:Connect(function()
					setHover(false)
				end)
			)
			table.insert(
				connections,
				button.InputBegan:Connect(function(input)
					if isPress(input) then
						pressedAt = os.clock()
						setPressed(true)
					end
				end)
			)
			table.insert(
				connections,
				button.InputEnded:Connect(function(input)
					if isPress(input) then
						-- Hold the squash long enough to read on a quick click.
						local held = os.clock() - pressedAt
						task.delay(math.max(0, 0.08 - held), setPressed, false)
					end
				end)
			)
		end
		local first = frame:FindFirstChildWhichIsA("GuiButton", true)
		if first then
			bind(first)
		end
		table.insert(connections, frame.DescendantAdded:Connect(bind))
		return function()
			for _, link in connections do
				link:Disconnect()
			end
		end
	end, {})
	local w, h = props.w, props.h
	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(props.x + w / 2, props.y + h / 2),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = if hover then (props.zIndex or 2) + 1 else (props.zIndex or 2),
		[React.Event.MouseEnter] = function()
			setHover(true)
		end,
		[React.Event.MouseLeave] = function()
			setHover(false)
			setPressed(false)
		end,
	}, {
		Scale = e("UIScale", {
			Scale = React.joinBindings({ feel, appear }):map(function(v)
				return v[1] * v[2]
			end),
		}),
		Body = e("Frame", {
			ref = body,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, props.children),
	})
end

-- I1 / I28 / I30: one full turn about the vertical axis in `turn` seconds (two edge-on frames),
-- then hold. While `active` it also grows to `grow`. A changing `spin` key turns it again without
-- growing (the offer fan flips one wrapper in turn). Children must fill the frame by scale.
function Motion.CoinSpin(props)
	local grow = Motion.useSpring(if props.active then (props.grow or 1.25) else 1, { speed = 4.5, damping = 0.6 })
	local width, setWidth = React.useBinding(1)
	local backside, setBackside = React.useBinding(false)
	local turn = props.turn or 0.4
	local wasActive = React.useRef(false)
	local trigger = if props.active then "hover" .. tostring(props.spin or "") else tostring(props.spin or "")
	React.useEffect(function()
		local entered = props.active and not wasActive.current
		wasActive.current = props.active == true
		if entered and Sound and Motion.mousePreferred() and not Motion.reduced() then
			Sound.Play("UIPackTileSpin")
		end
		if (not props.active and props.spin == nil) or Motion.reduced() then
			setWidth(1)
			setBackside(false)
			return nil
		end
		local started = os.clock()
		return subscribe(function(_, now)
			local t = (now - started) / turn
			if t >= 1 or Motion.reduced() then
				setWidth(1)
				setBackside(false)
				return false
			end
			-- |cos| of one full turn: face, edge, back, edge, face. Never collapse to zero width.
			setWidth(math.max(0.04, math.abs(math.cos(t * 2 * math.pi))))
			setBackside(t > 0.25 and t < 0.75)
			return true
		end)
	end, { trigger })
	local turnChildren = table.clone(props.children or {})
	turnChildren.BackSheen = e("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromHex("1A2440"),
		BackgroundTransparency = 0.22,
		BorderSizePixel = 0,
		Visible = backside,
		ZIndex = (props.zIndex or 3) + 3,
	}, {
		Round = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		Sheen = e("UIGradient", {
			Rotation = 35,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("39588A")),
				ColorSequenceKeypoint.new(0.5, Color3.fromHex("D7E8FF")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("26395E")),
			}),
		}),
	})
	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(props.x + props.w / 2, props.y + props.h / 2),
		Size = UDim2.fromOffset(props.w, props.h),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Rotation = props.rotation or 0,
		ZIndex = props.zIndex or 3,
	}, {
		Scale = e("UIScale", { Scale = grow }),
		Turn = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = width:map(function(v)
				return UDim2.fromScale(v, 1)
			end),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, turnChildren),
	})
end

-- A pack wrapper (body and foil seal) filling its parent. Size the parent to Motion.packAspect.
local Foil, Print
function Motion.PackArt(props)
	Print = Print or require(script.Parent.PrintFallback)
	return e(React.Fragment, nil, {
		Body = e(Print.Body, { pack = props.pack, z = props.zIndex or 3 }),
		Seal = e(Print.Seal, { pack = props.pack, z = (props.zIndex or 3) + 1 }),
		Finish = e(require(script.Parent.PackAura).Layer, { pack = props.pack, z = (props.zIndex or 3) + 2 }),
	})
end
function Motion.packAspect(): number
	Foil = Foil or require(script.Parent.DispatchFoil)
	return Foil.aspect
end
-- Largest pack rectangle centred in a w×h box: x, y, w, h.
function Motion.packRect(x, y, w, h)
	local aspect = Motion.packAspect()
	local ph = math.min(h, w / aspect)
	local pw = ph * aspect
	return x + (w - pw) / 2, y + (h - ph) / 2, pw, ph
end

-- I24 / I26: a hue wheel that scrolls through the text. One full cycle every `period` seconds.
local RAINBOW_STOPS = 7
function Motion.rainbow(t: number, period: number?, saturation: number?)
	local phase = (t / (period or 6)) % 1
	local keys = {}
	for i = 0, RAINBOW_STOPS - 1 do
		local at = i / (RAINBOW_STOPS - 1)
		-- Hue descends with time so colours travel left to right across the word.
		local h = (at * 0.55 - phase) % 1
		table.insert(keys, ColorSequenceKeypoint.new(at, Color3.fromHSV(h, saturation or 0.78, 1)))
	end
	return ColorSequence.new(keys)
end

function Motion.hue(t: number, period: number?, offset: number?)
	return Color3.fromHSV((t / (period or 5.6) + (offset or 0)) % 1, 0.8, 1)
end

-- A UIGradient child whose rainbow scrolls with the shared clock. Text keeps a white base colour.
function Motion.RainbowGradient(props)
	local clock = Motion.useClock(props.paused)
	return e("UIGradient", {
		Color = clock:map(function(t)
			return Motion.rainbow(t + (props.offset or 0), props.period, props.saturation)
		end),
		Rotation = props.rotation or 0,
	})
end

return Motion
