-- Christmas art is behind the original icon, price and badge layers.
-- The atlas is authored at 1254px and served at 1024px by Roblox.
local React = require(game.ReplicatedStorage.Packages.React)
local e = React.createElement
local offset = UDim2.fromOffset
local function pixel(n)
	return math.round(n * 1024 / 1254)
end

local function sprite(x, y, w, h, u, v, right, bottom, alpha, depth)
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Active = false,
		Selectable = false,
		Position = offset(x, y),
		Size = offset(w, h),
		ZIndex = depth or 2,
		Image = "rbxassetid://92371051854848",
		ImageRectOffset = Vector2.new(pixel(u), pixel(v)),
		ImageRectSize = Vector2.new(pixel(right) - pixel(u), pixel(bottom) - pixel(v)),
		ImageTransparency = alpha or 0,
	})
end

local function paint(p, color)
	local w, h = p.w, p.h
	local art = {}
	local side, top, bottom, radius
	if p.style == "tile" or p.style == "wallet" then
		-- Slightly embossed ice crystals let the base plate colour show through.
		local d = math.min(w * 0.58, h * 0.65)
		art.Crystal = sprite(w - d - 3, 3, d, d, 684, 720, 1170, 1245, 0.73)
		art.Frost = sprite(3, h - d * 0.76 - 3, d * 0.7, d * 0.76, 684, 720, 1170, 1245, 0.78)
		local a = math.min(w * 0.29, h * 0.36)
		local fade = 0
		side = a * 0.145
		top, bottom = h * 0.042, h * 0.054
		radius = math.min(a * 0.41, h * 0.23)
		art.Left = sprite(-1, -1, a, h + 2, 693, 39, 834, 516, fade)
		art.Right = sprite(w - a + 1, -1, a, h + 2, 1044, 39, 1185, 516, fade)
		-- Adjacent ImageLabels round position and size separately. One unit
		-- of overlap keeps the rim continuous while UIScale animates.
		art.Center = sprite(a - 2, -1, w - 2 * a + 4, h + 2, 834, 39, 1044, 516, fade)
		-- A single snowy corner per control leaves the badge corner and gaps clear.
		local cap = math.min(w * 0.34, h * 0.5)
		art.Snowcap = sprite(-cap * 0.12, -cap * 0.17, cap, cap * 0.77, 606, 534, 758, 651, 0, 3)
	else
		-- Keep a single pair of snow-covered corners at any bar width.
		local edge = math.min(w * 0.42, h * 0.92)
		local over = if p.style == "bar" then math.min(h * 0.28, 16) else math.min(h * 0.2, 4)
		local hi = h + over + 3
		side = edge * 0.112
		top = hi * 0.28 - over
		bottom = math.max(1, hi * 0.108 - 3)
		radius = hi * 0.17
		art.Left = sprite(-edge * 0.14, -over, edge, hi, 606, 534, 758, 709)
		art.Middle = sprite(edge * 0.86 - 1, -over, w - 1.72 * edge + 2, hi, 758, 534, 1100, 709)
		art.Right = sprite(w - edge * 0.86, -over, edge, hi, 1100, 534, 1254, 709)
		if w > h * 4 then
			art.Frost = sprite(w * 0.31, h * 0.11, h * 0.72, h * 0.78, 684, 720, 1170, 1245, 0.76)
		end
	end
	local track = p.fraction ~= nil
	local rounded = UDim.new(0, radius)
	local fill = {}
	if track then
		local function reveal(value)
			if value <= 0 then
				return NumberSequence.new(1)
			end
			if value >= 1 then
				return NumberSequence.new(0)
			end
			return NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(math.clamp(value, 0.0001, 0.9998), 0),
				NumberSequenceKeypoint.new(math.clamp(value + 0.0001, 0.0002, 0.9999), 1),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
		fill.Fill = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 1,
		}, {
			Round = e("UICorner", { CornerRadius = rounded }),
			Mask = e(
				"UIGradient",
				{ Transparency = if type(p.fraction) == "number" then reveal(p.fraction) else p.fraction:map(reveal) }
			),
		})
	end
	fill.Shade = if track
		then e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromHex("2C163D"),
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 2,
		}, {
			Round = e("UICorner", { CornerRadius = rounded }),
			Light = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.9),
					NumberSequenceKeypoint.new(0.38, 1),
					NumberSequenceKeypoint.new(1, 0.62),
				}),
			}),
		})
		else nil
	fill.Round = e("UICorner", { CornerRadius = rounded })
	fill.Light = e("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.54, Color3.fromRGB(243, 247, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(155, 159, 194)),
		}),
	})
	-- The only coloured surface ends halfway through the opaque part of the
	-- painted frame. The fill, background and highlight share a silhouette.
	art.Inset = e("Frame", {
		Position = UDim2.fromScale(side / w, top / h),
		Size = UDim2.fromScale(1 - 2 * side / w, 1 - (top + bottom) / h),
		BackgroundColor3 = if track then Color3.fromHex("28364D") else color,
		BorderSizePixel = 0,
		Active = false,
		Selectable = false,
		ZIndex = 1,
	}, fill)
	return e("Frame", {
		Position = offset(p.x or 0, p.y or 0),
		Size = offset(w, h),
		BackgroundTransparency = 1,
		Active = false,
		Selectable = false,
		ZIndex = 3,
	}, art)
end
local function trim(p)
	local function enabled()
		return workspace:GetAttribute("ChristmasActive") == true
	end
	local active, setActive = React.useState(enabled)
	React.useEffect(function()
		local function sync()
			setActive(enabled())
		end
		local connection = workspace:GetAttributeChangedSignal("ChristmasActive"):Connect(sync)
		sync()
		return function()
			connection:Disconnect()
		end
	end, {})
	if p.control then
		local props = table.clone(p.buttonProps)
		local layers = table.clone(props.layers)
		layers.Snow = nil
		if active then
			props.plain = true
			layers.Burst = nil
			-- Keep icon, caption and text stroke inside the bezel. Badges
			-- keep their original anchor, as does the input rectangle.
			if p.style == "tile" and layers.Title and layers.Art then
				local d = math.min(p.h * 0.64, p.w * 0.72)
				layers.Art = React.cloneElement(
					layers.Art,
					{ Position = offset((p.w - d) / 2, p.h * 0.075), Size = offset(d, d) }
				)
				layers.Title = React.cloneElement(
					layers.Title,
					{ Position = UDim2.fromScale(0.066, 0.665), Size = UDim2.fromScale(0.868, 0.21), TextScaled = true }
				)
			elseif p.style == "bar" and layers.Art then
				layers.Art = React.cloneElement(
					layers.Art,
					{ Position = UDim2.fromScale(0.063, 0.185), Size = UDim2.fromScale(0.205, 0.65) }
				)
				layers.Title = React.cloneElement(
					layers.Title,
					{ Position = UDim2.fromScale(0.29, 0.18), Size = UDim2.fromScale(0.63, 0.64) }
				)
			elseif p.style == "wallet" and layers.Icon and (layers.Tail or props.name == "Wallet") then
				if layers.Tail then
					layers.Tail = React.cloneElement(layers.Tail, { Position = offset(p.w - 66, 0) })
				end
				layers.Icon = React.cloneElement(layers.Icon, {
					Position = offset(p.h * 0.15, p.h * 0.09),
					Size = offset(p.h * 0.82, p.h * 0.82),
				})
			elseif p.style == "cap" then
				if layers.Title then
					layers.Title = React.cloneElement(layers.Title, {
						Position = UDim2.fromScale(0.12, 0.22),
						Size = UDim2.fromScale(0.76, 0.56),
						TextScaled = true,
					})
				elseif layers.Icon then
					local d = p.h * 0.59
					layers.Icon = React.cloneElement(layers.Icon, {
						Position = offset((p.w - d) / 2, (p.h - d) / 2),
						Size = offset(d, d),
					})
				end
			end
			if layers.Free then
				layers.Free = React.cloneElement(layers.Free, { painted = true })
			end
			layers.Snow = paint(p, props.color)
		end
		props.layers = layers
		return e(p.control, props)
	end
	if not active then
		return p.fallback
	end
	if p.reading then
		return p.reading
	end
	return paint(p, p.color)
end
local Trim = React.memo(trim)
return function(w, h, style)
	return e(Trim, { w = w, h = h, style = style })
end
