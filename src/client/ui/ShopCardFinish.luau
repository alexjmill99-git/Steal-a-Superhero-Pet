-- Moving ink, window foil and edge stamping for the paid-shop prints.
-- A 01:17–01:20 shows a descending bar through both lines of type on the featured card.
-- A 01:29–01:32 shows a separate diagonal reflection and pointer lean on the outcome cards.
local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local Settings = require(script.Parent.Parent.feedback.Settings)
local K = require(script.Parent.HudKit)
local Art = require(script.Parent.ShopFinishArt)

local e = React.createElement
local rgb = Color3.fromHex
local white = Color3.new(1, 1, 1)
local center = Vector2.new(0.5, 0.5)
local dark = rgb("101326")

local function printStyle(ink, outline, shoulder, reflection)
	local pigment = rgb(ink)
	local edge = rgb(outline)
	local highlight = rgb(reflection)
	return {
		ink = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pigment),
			ColorSequenceKeypoint.new(0.39, pigment),
			ColorSequenceKeypoint.new(0.45, highlight),
			ColorSequenceKeypoint.new(0.53, white),
			ColorSequenceKeypoint.new(0.56, highlight),
			ColorSequenceKeypoint.new(0.64, pigment),
			ColorSequenceKeypoint.new(1, pigment),
		}),
		outline = edge,
		rim = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(shoulder)),
			ColorSequenceKeypoint.new(0.23, edge),
			ColorSequenceKeypoint.new(0.40, highlight),
			ColorSequenceKeypoint.new(0.46, white),
			ColorSequenceKeypoint.new(0.57, rgb(shoulder)),
			ColorSequenceKeypoint.new(0.81, pigment),
			ColorSequenceKeypoint.new(1, rgb(shoulder)),
		}),
	}
end
local goldInk = printStyle("211829", "FFC961", "925129", "FFD984")
local silverInk = printStyle("21172D", "EFFBFF", "91A4BD", "BBE8FA")
-- The negative stamp inverts both the ink and its outline along the same narrow stripe.
for _, style in { goldInk, silverInk } do
	style.die = ColorSequence.new({
		ColorSequenceKeypoint.new(0, style.outline),
		ColorSequenceKeypoint.new(0.41, style.outline),
		ColorSequenceKeypoint.new(0.46, dark),
		ColorSequenceKeypoint.new(0.55, dark),
		ColorSequenceKeypoint.new(0.62, style.outline),
		ColorSequenceKeypoint.new(1, style.outline),
	})
end
local gold = printStyle("FFD77D", "452341", "F58754", "FFF7BC")
local ember = printStyle("FFC0C2", "4E1733", "E84F69", "FFF1C6")
local violet = printStyle("E0C7FF", "332150", "AF79F0", "D0F8FF")
local azure = printStyle("BEECFF", "183555", "57BBFA", "EDFFFF")
local jade = printStyle("D4FFBB", "0C3E36", "74DD85", "ECFFF4")
local prism = printStyle("FDE7B4", "5A365D", "54DDD7", "ECA8FF")
local byId = {
	F01 = gold,
	P01 = prism,
	P02 = goldInk,
	L01 = gold,
	L02 = ember,
	L03 = prism,
	L04 = gold,
	L05 = violet,
	L06 = prism,
	L07 = silverInk,
	L08 = goldInk,
	L09 = azure,
	L10 = ember,
	L11 = prism,
	L12 = silverInk,
	L13 = violet,
	L14 = violet,
	L15 = gold,
	L16 = ember,
	L17 = prism,
	L18 = silverInk,
	E01 = silverInk,
	E02 = gold,
	E03 = goldInk,
	E04 = ember,
	E05 = silverInk,
	E06 = ember,
	S39 = jade,
	S40 = jade,
	S34 = jade,
	S38 = jade,
	S50 = prism,
	S26 = jade,
	S36 = ember,
	S30 = gold,
	S31 = violet,
	S54 = goldInk,
	S42 = ember,
	S45 = gold,
	S43 = gold,
	S44 = azure,
	S56 = goldInk,
}

local foilMask = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.32, 1),
	NumberSequenceKeypoint.new(0.42, 0.87),
	NumberSequenceKeypoint.new(0.49, 0.48),
	NumberSequenceKeypoint.new(0.53, 0.78),
	NumberSequenceKeypoint.new(0.64, 1),
	NumberSequenceKeypoint.new(1, 1),
})
local foilColor = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb("C8BDFF")),
	ColorSequenceKeypoint.new(0.39, rgb("8DEBE9")),
	ColorSequenceKeypoint.new(0.49, white),
	ColorSequenceKeypoint.new(0.63, rgb("F8CF8F")),
	ColorSequenceKeypoint.new(1, rgb("EDB8FF")),
})

local function lettering(text, y, maxSize, style, embossed)
	return e("TextLabel", {
		Position = UDim2.fromScale(0.045, y),
		Size = UDim2.fromScale(0.91, 0.19),
		BackgroundTransparency = 1,
		Text = text,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = white,
		TextWrapped = true,
		ZIndex = 6,
	}, {
		SizeCap = e("UITextSizeConstraint", { MinTextSize = 5, MaxTextSize = maxSize }),
		Ink = e("UIGradient", { Rotation = 90, Color = style.ink, Offset = Vector2.new(0, -1) }),
		Die = e(
			"UIStroke",
			{
				ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
				Color = if embossed then white else style.outline,
				Thickness = math.clamp(maxSize * (if embossed then 0.145 else 0.095), 1, 3.15),
				LineJoinMode = Enum.LineJoinMode.Round,
			},
			if embossed
				then {
					Knockout = e("UIGradient", { Rotation = 90, Color = style.die, Offset = Vector2.new(0, -1) }),
				}
				else nil
		),
	})
end

-- All mounted shop prints share one 30 Hz clock. Only visible rows receive property writes.
local prints = {}
local clock
local function inView(node)
	local top = node.AbsolutePosition.Y
	local bottom = top + node.AbsoluteSize.Y
	local ancestor = node
	while ancestor do
		if ancestor:IsA("GuiObject") then
			if not ancestor.Visible then
				return false
			end
			if ancestor.ClipsDescendants then
				local y = ancestor.AbsolutePosition.Y
				if y > bottom or y + ancestor.AbsoluteSize.Y < top then
					return false
				end
			end
		elseif ancestor:IsA("LayerCollector") then
			return ancestor.Enabled
		end
		ancestor = ancestor.Parent
	end
	return false
end

local function register(root, draw)
	prints[root] = draw
	if not clock then
		local elapsed = 0
		clock = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 1 / 30 then
				return
			end
			local reduced = Settings.Quality() == 1
			local now = os.clock()
			for node, update in prints do
				if inView(node) then
					update(now, elapsed, reduced)
				end
			end
			elapsed = 0
		end)
	end
	return function()
		prints[root] = nil
		if not next(prints) and clock then
			clock:Disconnect()
			clock = nil
		end
	end
end

return function(p)
	local ref = React.useRef(nil)
	local style = byId[p.id] or gold
	local featured = p.id == "F01"
	React.useEffect(function()
		local plate = ref.current
		local hit = plate.Parent
		local foil = plate.Lacquer.Sweep
		local die = plate.Edge.Burnished
		local sparkle = plate:FindFirstChild("Facet")
		local masks = {}
		for _, key in { "Signature", "Stamp" } do
			local line = plate:FindFirstChild(key)
			if line then
				table.insert(masks, line.Ink)
				local knockout = line.Die:FindFirstChild("Knockout")
				if knockout then
					table.insert(masks, knockout)
				end
			end
		end
		local number = tonumber(string.sub(p.id, 2)) or 0
		local seed = if featured then 0 else (number * 0.381966) % 1
		local hover, pointer, lean, static = false, 0.45, 0, false
		local entered = -100
		local function enter()
			hover = true
			entered = os.clock()
		end
		local function leave()
			hover = false
		end
		local connections = {
			hit.MouseEnter:Connect(enter),
			hit.MouseLeave:Connect(leave),
			hit.SelectionGained:Connect(enter),
			hit.SelectionLost:Connect(leave),
			hit.MouseMoved:Connect(function(x)
				pointer = math.clamp((x - hit.AbsolutePosition.X) / math.max(hit.AbsoluteSize.X, 1) * 2 - 1, -1, 1)
			end),
		}
		local function draw(now, dt, reduced)
			if reduced and static then
				return
			end
			static = reduced
			-- Hold a readable ink field between passes; both featured lines share the same engraving.
			local cycle = if featured then 1.36 else 3.3 + seed * 1.2
			local inkT = if reduced then 0 else (now / cycle + seed) % 1
			local inkOffset = Vector2.new(0, math.min(inkT / 0.53, 1) * 2 - 1)
			for _, mask in masks do
				mask.Offset = inkOffset
			end
			die.Rotation = if reduced then 24 else (now * (if featured then 86 else 34) + seed * 360) % 360
			local hoverAge = now - entered
			local sheenT = if reduced
				then 0.86
				elseif hover and hoverAge < 0.80 then math.clamp(hoverAge / 0.80, 0, 1)
				else math.min(((now / (5.6 + seed) + seed) % 1) / 0.35, 1)
			foil.Offset = Vector2.new(-1.08 + sheenT * 2.16, 0)
			local target = if hover then pointer * 3.5 else 0
			lean = if reduced then 0 else lean + (target - lean) * (1 - math.exp(-13 * dt))
			-- Float the print inside its fixed button. The percentage stays on the button.
			local drift = if reduced or p.h < 78 then 0 else math.sin(now * 1.95 + seed * math.pi * 2)
			plate.Position = UDim2.new(0.5, 0, 0.5, drift * (if featured then 3.5 else 2.25))
			plate.Rotation = lean + drift * (if featured then 2.2 else 1.15)
			if sparkle then
				local light = if reduced then 0.21 else (math.max(0, 1 - math.abs(sheenT - 0.8) * 5))
				sparkle.ImageTransparency = 1 - light * 0.88
			end
		end
		draw(os.clock(), 0, Settings.Quality() == 1)
		local unregister = register(plate, draw)
		return function()
			unregister()
			for _, conn in connections do
				conn:Disconnect()
			end
		end
	end, { p.id, p.title or "", p.stamp or "", p.w >= 65 })

	local visual = table.clone(p.layers)
	visual.Corner = K.corner(8)
	visual.Edge = e("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = white,
		Thickness = if p.w < 70 then 1.8 else 2.7,
	}, { Burnished = e("UIGradient", { Color = style.rim, Rotation = 24 }) })
	visual.Lacquer = e("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = white,
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, { Round = K.corner(8), Sweep = e("UIGradient", { Rotation = 19, Color = foilColor, Transparency = foilMask }) })
	if p.w >= 65 then
		visual.Facet = e("ImageLabel", {
			AnchorPoint = center,
			Position = UDim2.fromScale(0.89, 0.24),
			Size = UDim2.fromScale(0.22, 0.176),
			BackgroundTransparency = 1,
			Image = Art.Glints,
			ImageTransparency = 1,
			ZIndex = 5,
		})
	end
	local maximum = math.clamp(math.floor(p.h * 0.112), 9, 28)
	local embossed = style == goldInk or style == silverInk
	if p.title then
		visual.Signature = lettering(p.title, 0.012, maximum, style, embossed)
	end
	if p.stamp then
		visual.Stamp = lettering(p.stamp, 0.79, maximum, style, embossed)
	end
	return e("Frame", {
		AnchorPoint = center,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = dark,
		BorderSizePixel = 0,
		ZIndex = 3,
		ref = ref,
	}, visual)
end
