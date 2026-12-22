local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local K = require(script.Parent.HudKit)
local Flags = require(script.Parent.Parent.feedback.Flags)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)
local e = React.createElement
local M = {}
local c = K.colors
-- `extra` passes Kit.Button options through (appear, enterTilt, hoverScale, pressScale, silent).
function M.button(text, x, y, w, h, color, action, size, extra)
	if not action then
		color = if extra and extra.disabledColor then extra.disabledColor else c.Disabled
	end
	local primary = text == "Equip Best" or text:match("^Open%f[%A]") or text:match("^Collect%f[%A]") or text:match("^Claim%f[%A]")
	local props = {
		pressCue = if primary then "UIClickPrimary" else nil,
		tileCascade = false,
		x = x,
		y = y,
		w = w,
		h = h,
		color = color,
		activate = action,
		disabled = not action,
		layers = { Text = K.label(text, 4, 0, w - 8, h, size or 17, { TextWrapped = true }) },
	}
	for key, value in extra or {} do
		props[key] = value
	end
	return e(K.Button, props)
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
	-- Sibling order for equal ZIndex depends on insertion. A late plate
	-- must never cover a list, icon or input that uses the default layer.
	children.Face = React.cloneElement(K.plate(color, 8, true), { ZIndex = 0 })
	return K.frame(x, y, w, h, children, { ZIndex = 2 })
end
-- M1: scale 0.85 -> 1.0 with fade over OPEN_TIME and a ~2% overshoot. Reduced effects: fade only.
-- The body children render BODY_DELAY late unless the MenuFirstFrame flag is on (reference shows
-- the dark empty body first). The Shop rises from below instead of growing (I11, Fresh 07:44.3–44.8).
-- I12 close (C 00:13.6–00:14.0): one frame of swell, then shrink to 0.8 with a fade over
-- CLOSE_TIME, then the caller's `back` unmounts the shell. Every exit path (X, Backspace /
-- ButtonB through M.requestClose) runs the same motion.
local OPEN_TIME = 0.25
local BODY_DELAY = 0.12
local SCALE_FROM = 0.85
local OVERSHOOT = 0.8
local CLOSE_TIME = 0.2
local RISE = 70

local function easeOutBack(t)
	local u = t - 1
	return 1 + (OVERSHOOT + 1) * u * u * u + OVERSHOOT * u * u
end

-- Mounted shells, newest last. M.requestClose animates the newest one out.
local open = {}
function M.requestClose(fallback)
	local top = open[#open]
	if top then
		top()
	elseif fallback then
		fallback()
	end
end

-- Fit the finished dialog in overlay units, preserving the artwork and hit areas.
function M.mobileFit(width, height, inset, w, h)
	local edge = math.min(width, height) * 0.012
	local usable = math.max(1, height - inset)
	local fit = math.min((width - 2 * edge) / w, math.max(1, usable - 2 * edge) / h)
	return fit, inset + (usable - h * fit) / 2
end

local function Shell(props)
	local p, w, h = props.p, props.w, props.h
	local reduced = Settings.Reduced()
	local first = React.useRef(nil)
	if first.current == nil then
		first.current = reduced or (Flags.Get("MenuFirstFrame") and p.route == "StarterPack")
	end
	local progress, setProgress = React.useBinding(0)
	local out, setOut = React.useBinding(0)
	local ready, setReady = React.useState(first.current)
	local onBodyReady = React.useRef(props.onBodyReady)
	onBodyReady.current = props.onBodyReady
	local backRef = React.useRef(props.back)
	backRef.current = props.back
	local closing = React.useRef(false)
	local mounted = React.useRef(true)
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

	local handoff = React.useRef(nil)
	handoff.current = if props.body.Prompt or props.body.Confirm or props.body.GiftPicker or props.body.Gift
		then nil else p.onClosing
	local closeRef = React.useRef(nil)
	if closeRef.current == nil then
		closeRef.current = function()
			if closing.current or not backRef.current then
				return
			end
			closing.current = true
			Sound.Play("UIPanelClose")
			if Settings.Reduced() then
				backRef.current()
				-- Inner views can consume Back while the same shell remains mounted.
				task.defer(function()
					if mounted.current then
						closing.current = false
					end
				end)
				return
			end
			local startedAt = os.clock()
			local conn
			local returning = false
			local onClosing = handoff.current
			conn = RunService.RenderStepped:Connect(function()
				local t = math.min((os.clock() - startedAt) / CLOSE_TIME, 1)
				if not mounted.current then
					conn:Disconnect()
					return
				end
				if not returning and t >= 0.4 and onClosing then
					returning = true
					onClosing(true)
				end
				setOut(t)
				if t >= 1 then
					conn:Disconnect()
					local back = backRef.current
					if back then
						back()
					end
					-- A `back` that only pops an inner view keeps this shell mounted: show it again.
					task.defer(function()
						if mounted.current then
							closing.current = false
							if returning then
								onClosing(false)
							end
							setOut(0)
						end
					end)
				end
			end)
		end
	end
	local animatedBack = if props.back then closeRef.current else nil

	React.useEffect(function()
		local closer = closeRef.current
		table.insert(open, closer)
		if not p.silentEntry then
			Sound.Play(if props.rise then "UIShopRise" else "UIPanelOpen")
		end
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
			mounted.current = false
			local index = table.find(open, closer)
			if index then
				table.remove(open, index)
			end
			conn:Disconnect()
			if delayed then
				pcall(task.cancel, delayed)
			end
		end
	end, {})

	local dialogVisible = ready and (props.body.Prompt ~= nil or props.body.Confirm ~= nil
		or props.body.GiftPicker ~= nil or props.body.Gift ~= nil)
	React.useEffect(function()
		if dialogVisible then
			Sound.Play("UIDialog")
		end
	end, { dialogVisible })

	local children = table.clone(props.chrome)
	if props.back then
		local inset = if props.smallGearClose then 5 else 0
		children.Close = M.button(
			"×",
			w - 56 + inset,
			math.max(0, (props.header - 44) / 2) + inset,
			46 - 2 * inset,
			44 - 2 * inset,
			c.Health,
			animatedBack,
			if props.smallGearClose then 24 else 30,
			{ enterTilt = if reduced then 0 else -20, silent = true, hitPadding = Vector2.new(inset, inset) }
		)
	end
	if ready then
		for key, child in props.body do
			children[key] = child
		end
	end
	local rise = props.rise and not reduced
	local motion = React.joinBindings({ progress, out })
	local top = (p.height - h) / 2 + (if p.compact then 19 else 0)
	-- DeviceSafeInsets can still contain the Roblox controls at the top left.
	-- Fit the complete dialog below them, keeping the scrim full-screen.
	top = math.max(top, p.menuInset or 0)
	local fit = if p.menuInset then math.clamp((p.height - top - 6) / h, 0.8, 1) else 1
	if p.mobileFocus then
		fit, top = M.mobileFit(p.width, p.height, p.menuInset or 0, w, h)
	end
	local dim = if p.mobileFocus then 0.36 else 0.20
	return K.frame(0, 0, p.width, p.height, {
		Scrim = e("Frame", {
			Active = true,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = K.ink,
			BackgroundTransparency = out:map(function(t)
				return 1 - dim * (1 - t)
			end),
			BorderSizePixel = 0,
		}),
		Nav = if p.menuNav and not dialogVisible then p.menuNav((p.width - w * fit) / 2) else nil,
		Dialog = e("CanvasGroup", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = progress:map(function(t)
				local lift = if rise then RISE * (1 - easeOutBack(t)) else 0
				return UDim2.fromOffset(p.width / 2, top + h * fit / 2 + lift)
			end),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 2,
			Active = true,
			SelectionGroup = true,
			GroupTransparency = motion:map(function(v)
				local opening = 1 - math.min(v[1] * 1.6, 1)
				local closingT = math.clamp((v[2] - 0.2) / 0.8, 0, 1)
				return math.max(opening, closingT)
			end),
		}, {
			Scale = e("UIScale", {
				Scale = motion:map(function(v)
					if reduced then
						return fit
					end
					local opened = if rise then 1 else SCALE_FROM + (1 - SCALE_FROM) * easeOutBack(v[1])
					local t = v[2]
					-- A one-frame swell (to 1.03 by t = 0.15), then down to 0.8.
					local closed = if t <= 0
						then 1
						elseif t < 0.15 then 1 + 0.03 * (t / 0.15)
						else 1.03 - 0.23 * ((t - 0.15) / 0.85)
					return fit * opened * closed
				end),
			}),
			Parts = React.createElement(React.Fragment, nil, children),
		}),
	}, { ZIndex = 20 })
end

-- Menus with a custom header still share the scrim, close animation and focus group.
M.Shell = Shell

function M.shell(p, title, w, h, parts, back, icon, onBodyReady)
	local header = if p.compact then 46 else math.floor(h * 0.137)
	local color = c[title] or c.Pets
	parts.Case = K.frame(0, 0, w, h, { Corner = K.corner(15), Edge = K.stroke(K.ink, 4) }, {
		BackgroundColor3 = c.Shell,
		BackgroundTransparency = 0.09,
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
	parts.Close = nil
	local chrome = { Case = parts.Case, Header = parts.Header, OpenSpark = parts.OpenSpark, Marquee = parts.Marquee }
	local body = {}
	for key, child in parts do
		if chrome[key] == nil then
			body[key] = child
		end
	end
	return e(Shell, {
		p = p,
		w = w,
		h = h,
		header = header,
		smallGearClose = (title == "Trails" or title == "Auras") and game:GetService("UserInputService").TouchEnabled,
		chrome = chrome,
		body = body,
		back = back,
		rise = title == "Shop",
		onBodyReady = onBodyReady,
	})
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
	local height = if current then h else h - 6
	local typeSize = if h >= 48 then math.floor(h * (if current then 0.57 else 0.49)) else (if current then 22 else 18)
	return e(K.Button, {
		x = props.x,
		y = if current then 0 else 3,
		w = props.w,
		h = height,
		color = props.color:Lerp(c.Shell, 0.24 * (1 - shade)),
		activate = function()
			if not current then
				props.change(props.name)
			end
		end,
		pressCue = "UITab",
		silent = current,
		tileCascade = false,
		appear = (props.index - 1) * 0.5,
		textured = true,
		layers = {
			Text = K.label(props.name, 3, 0, props.w - 6, height, typeSize, { TextWrapped = true }),
			SelectedMark = if current then K.frame(props.w * 0.35, h - 6, props.w * 0.30, 3,
				{ Round = K.corner(2) }, { BackgroundColor3 = K.ink, BackgroundTransparency = 0.08, ZIndex = 5 }) else nil,
		},
	})
end

function M.tabs(names, active, x, y, w, h, palette, change)
	local tabs = {}
	local gap = 8
	local bw = (w - gap * (#names - 1)) / #names
	for i, name in names do
		-- Keyed "<Name>Tab" so a tab pill never shares an instance name with a HUD nav button.
		tabs[name .. "Tab"] = e(TabPill, {
			name = name,
			current = name == active,
			index = i,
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
