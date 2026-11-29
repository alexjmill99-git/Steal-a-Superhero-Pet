local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local K = require(script.Parent.HudKit)
local Flags = require(script.Parent.Parent.feedback.Flags)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)
local e = React.createElement
local M = {}
local c = K.colors
function M.button(text, x, y, w, h, color, action, size)
	if not action then
		color = Color3.fromHex("526072")
	end
	return e(K.Button, {
		x = x,
		y = y,
		w = w,
		h = h,
		color = color,
		activate = action,
		disabled = not action,
		layers = { Text = K.label(text, 4, 0, w - 8, h, size or 17, { TextWrapped = true }) },
	})
end
function M.scroll(x, y, w, h, canvas, children, visible)
	return e("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		CanvasSize = UDim2.fromOffset(0, canvas),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = c.Sand,
		Visible = visible ~= false,
		ClipsDescendants = true,
	}, children)
end
function M.tile(x, y, w, h, color, children)
	children.Face = K.plate(color, 8, true)
	return K.frame(x, y, w, h, children, { ZIndex = 2 })
end
-- M1: scale 0.85 -> 1.0 with fade over OPEN_TIME and a ~2% overshoot. Reduced effects: fade only.
-- The body children render BODY_DELAY late unless the MenuFirstFrame flag is on (reference shows
-- the dark empty body first). Close motion needs the caller to keep the shell mounted; callers
-- currently unmount instantly, so only the open motion plays (Open: close needs caller changes).
local OPEN_TIME = 0.25
local BODY_DELAY = 0.25
local SCALE_FROM = 0.85
local OVERSHOOT = 0.8

local function easeOutBack(t)
	local u = t - 1
	return 1 + (OVERSHOOT + 1) * u * u * u + OVERSHOOT * u * u
end

local function Shell(props)
	local p, w, h = props.p, props.w, props.h
	local reduced = Settings.Reduced()
	local first = React.useRef(nil)
	if first.current == nil then
		first.current = Flags.Get("MenuFirstFrame")
	end
	local progress, setProgress = React.useBinding(0)
	local ready, setReady = React.useState(first.current)
	local onBodyReady = React.useRef(props.onBodyReady)
	onBodyReady.current = props.onBodyReady
	local notified = React.useRef(false)
	-- Fires once after the body children have mounted (they exist in the tree on the next frame).
	React.useEffect(function()
		if ready and not notified.current then
			notified.current = true
			if onBodyReady.current then
				task.defer(onBodyReady.current)
			end
		end
	end, { ready })

	React.useEffect(function()
		local startedAt = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / OPEN_TIME, 1)
			setProgress(t)
			if t >= 1 then
				conn:Disconnect()
			end
		end)
		local delayed
		if not first.current then
			delayed = task.delay(BODY_DELAY, function()
				setReady(true)
			end)
		end
		return function()
			conn:Disconnect()
			if delayed then
				pcall(task.cancel, delayed)
			end
		end
	end, {})

	local children = table.clone(props.chrome)
	if ready then
		for key, child in props.body do
			children[key] = child
		end
	end
	return K.frame(0, 0, p.width, p.height, {
		Scrim = e("TextButton", {
			Text = "",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = K.ink,
			BackgroundTransparency = 0.79,
			Selectable = false,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			[React.Event.Activated] = props.back,
		}),
		Dialog = e("CanvasGroup", {
			Position = UDim2.fromOffset((p.width - w) / 2, (p.height - h) / 2 + (if p.compact then 19 else 0)),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 2,
			Active = true,
			SelectionGroup = true,
			GroupTransparency = progress:map(function(t)
				return 1 - math.min(t * 1.6, 1)
			end),
		}, {
			Scale = e("UIScale", {
				Scale = progress:map(function(t)
					if reduced then
						return 1
					end
					return SCALE_FROM + (1 - SCALE_FROM) * easeOutBack(t)
				end),
			}),
			Parts = React.createElement(React.Fragment, nil, children),
		}),
	}, { ZIndex = 20 })
end

function M.shell(p, title, w, h, parts, back, icon, onBodyReady)
	local header = if p.compact then 46 else math.floor(h * 0.137)
	local color = c[title] or c.Pets
	parts.Case = K.frame(0, 0, w, h, { Corner = K.corner(15), Edge = K.stroke(K.ink, 4) }, {
		BackgroundColor3 = Color3.fromHex("29394A"),
		BackgroundTransparency = 0.18,
		ZIndex = 0,
	})
	parts.Header = M.tile(0, 0, w, header, color, {
		Art = K.icon(icon or title, 8, 0, header, header),
		Title = K.label(
			title,
			header + 10,
			0,
			w - header - 90,
			header,
			if p.compact then 28 else math.floor(header * 0.68),
			{ TextXAlignment = Enum.TextXAlignment.Left }
		),
	})
	if back then
		parts.Close = M.button("×", w - 56, math.max(0, (header - 44) / 2), 46, 44, c.Health, back, 30)
	end
	local chrome = { Case = parts.Case, Header = parts.Header, Close = parts.Close }
	local body = {}
	for key, child in parts do
		if chrome[key] == nil then
			body[key] = child
		end
	end
	return e(Shell, { p = p, w = w, h = h, chrome = chrome, body = body, back = back, onBodyReady = onBodyReady })
end
function M.bounds(p)
	if p.compact then
		return p.width - 24, p.height - 62
	end
	local t = math.clamp((p.width / p.height - 1.78) / 0.61, 0, 1)
	return math.floor(p.width * (0.62 - 0.10 * t)), math.floor(p.height * (0.76 + 0.06 * t))
end
-- M2: pill color eases over TAB_FADE (state steps only while easing); click cue on press.
local TAB_FADE = 0.1

local function TabPill(props)
	local current = props.current
	local target = if current then 1 else 0
	local shade, setShade = React.useState(target)
	local shadeRef = React.useRef(target)
	React.useEffect(function()
		if shadeRef.current == target then
			return nil
		end
		local from, startedAt = shadeRef.current, os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local t = math.min((os.clock() - startedAt) / TAB_FADE, 1)
			shadeRef.current = from + (target - from) * t
			setShade(shadeRef.current)
			if t >= 1 then
				conn:Disconnect()
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, { target })
	local h = props.h
	return M.button(
		props.name,
		props.x,
		if current then 0 else 3,
		props.w,
		if current then h else h - 6,
		props.color:Lerp(K.ink, 0.25 * (1 - shade)),
		function()
			Sound.Play("UIClick")
			props.change(props.name)
		end,
		if h >= 48 then math.floor(h * (if current then 0.57 else 0.49)) else (if current then 22 else 18)
	)
end

function M.tabs(names, active, x, y, w, h, palette, change)
	local tabs = {}
	local gap = 8
	local bw = (w - gap * (#names - 1)) / #names
	for i, name in names do
		tabs[name] = e(TabPill, {
			name = name,
			current = name == active,
			x = (i - 1) * (bw + gap),
			w = bw,
			h = h,
			color = palette[i],
			change = change,
		})
	end
	return K.frame(x, y, w, h, tabs)
end
return M
