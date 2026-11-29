local React = require(game.ReplicatedStorage.Packages.React)
local e = React.createElement
local offset = UDim2.fromOffset
local rgb = Color3.fromHex
local white = Color3.new(1, 1, 1)
local ink = rgb("152239")

local Kit = {}
Kit.ink = ink
Kit.atlas = "rbxassetid://105106962115486"
Kit.studs = "rbxassetid://16425024141"
Kit.colors = {
	Rebirth = rgb("31CBCA"),
	Shop = rgb("F5AB37"),
	Upgrades = rgb("55D578"),
	Pets = rgb("A470ED"),
	Worlds = rgb("50AEEC"),
	Rewards = rgb("F05F79"),
	Cash = rgb("F5C451"),
	Health = rgb("EA596F"),
	Power = rgb("A57AEB"),
	Deep = rgb("253F55"),
	Teal = rgb("258B89"),
	Sand = rgb("F6E7C7"),
	Trails = rgb("31CBCA"), -- vendor header: Trails counter (teal ribbon)
	Auras = rgb("F5AB37"), -- vendor header: Auras counter (warm orbit)
	Potions = rgb("8E5BE8"), -- vendor header: Supply counter (violet flask)
}
Kit.icons = {
	Rebirth = 0,
	Shop = 1,
	Upgrades = 2,
	Pets = 3,
	Worlds = 4,
	Rewards = 5,
	Cash = 6,
	Health = 7,
	Power = 8,
	Jab = 9,
	Wave = 10,
	Spikes = 11,
	Roll = 12,
	Lock = 13,
	Settings = 14,
	Codes = 15,
}

function Kit.corner(radius)
	return e("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function Kit.stroke(color, thickness)
	return e("UIStroke", { Color = color, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function Kit.frame(x, y, w, h, children, extra)
	local props = { Position = offset(x, y), Size = offset(w, h), BackgroundTransparency = 1, BorderSizePixel = 0 }
	for key, value in extra or {} do
		props[key] = value
	end
	return e("Frame", props, children)
end

function Kit.label(value, x, y, w, h, size, extra)
	local props = {
		Text = value,
		Position = offset(x, y),
		Size = offset(w, h),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = size,
		TextColor3 = white,
		BorderSizePixel = 0,
		ZIndex = 5,
	}
	for key, v in extra or {} do
		props[key] = v
	end
	return e("TextLabel", props, {
		Outline = e("UIStroke", {
			Color = ink,
			Thickness = if size >= 18 then 2 else 1.3,
			LineJoinMode = Enum.LineJoinMode.Round,
		}),
	})
end

function Kit.icon(name, x, y, w, h, extra)
	local index = Kit.icons[name]
	local props = {
		BackgroundTransparency = 1,
		Position = offset(x, y),
		Size = offset(w, h),
		Image = Kit.atlas,
		ImageRectOffset = Vector2.new(index % 4 * 256, math.floor(index / 4) * 256),
		ImageRectSize = Vector2.new(256, 256),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
	}
	for key, value in extra or {} do
		props[key] = value
	end
	return e("ImageLabel", props)
end

-- The rim, stud relief and silhouette each have their own contrast at play size.
-- Studs tile in local pixels so wide counters don't stretch a square into a stripe.
function Kit.plate(color, radius, textured)
	local children = {
		Round = Kit.corner(radius),
		Rim = Kit.stroke(color:Lerp(ink, 0.67), if radius == 8 and textured then 2.6 else 1.8),
		Light = e("UIGradient", {
			Rotation = 78,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, white),
				ColorSequenceKeypoint.new(0.55, Color3.fromRGB(239, 247, 252)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 202, 218)),
			}),
		}),
		Bead = e(
			"Frame",
			{ Position = offset(2, 2), Size = UDim2.new(1, -4, 1, -5), BackgroundTransparency = 1, ZIndex = 3 },
			{
				Round = Kit.corner(math.max(1, radius - 2)),
				Rim = e("UIStroke", { Color = white, Transparency = 0.57, Thickness = 1.2 }),
			}
		),
	}
	if textured then
		children.Studs = e("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Kit.studs,
			ImageTransparency = 0.62,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = offset(30, 30),
			ZIndex = 2,
		}, { Round = Kit.corner(radius) })
	end
	return e(
		"Frame",
		{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 1 },
		children
	)
end

function Kit.Button(p)
	local pressed, setPressed = React.useState(false)
	local hover, setHover = React.useState(false)
	local pressInput = React.useRef(nil)
	local radius = p.radius or 8
	local color = if hover then p.color:Lerp(white, 0.10) else p.color
	local face = table.clone(p.layers or {})
	face.Plate = Kit.plate(color, radius, p.textured ~= false)
	return e("TextButton", {
		Text = "",
		Position = offset(p.x, p.y),
		Size = offset(p.w, p.h),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		ZIndex = 4,
		Selectable = not p.disabled,
		Active = not p.disabled,
		Interactable = not p.disabled,
		SelectionOrder = p.order or 0,
		[React.Event.InputBegan] = function(_, input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				if pressInput.current then
					return
				end
				pressInput.current = input
				setPressed(true)
				if p.hold then
					p.hold(true, input)
				end
			end
		end,
		[React.Event.InputEnded] = function(_, input)
			if input == pressInput.current then
				pressInput.current = nil
				setPressed(false)
				if p.hold then
					p.hold(false, input)
				end
			end
		end,
		[React.Event.MouseEnter] = function()
			setHover(true)
		end,
		[React.Event.MouseLeave] = function()
			setHover(false)
			local input = pressInput.current
			if input and input.UserInputType == Enum.UserInputType.MouseButton1 then
				pressInput.current = nil
				setPressed(false)
				if p.hold then
					p.hold(false, input)
				end
			end
		end,
		[React.Event.Activated] = if p.hold
			then function(_, input)
				if input and input.UserInputType.Name:match("Gamepad") then
					p.activate()
				end
			end
			else p.activate,
	}, {
		Base = Kit.frame(
			0,
			3,
			p.w,
			p.h,
			{ Round = Kit.corner(radius), Edge = Kit.stroke(ink, 1.5) },
			{ BackgroundTransparency = 0, BackgroundColor3 = color:Lerp(ink, 0.70) }
		),
		Face = Kit.frame(0, if pressed then 2 else 0, p.w, p.h, face, { ZIndex = 2 }),
	})
end

function Kit.button(name, x, y, w, h, color, layers, activate, radius, hold)
	return e(Kit.Button, {
		name = name,
		x = x,
		y = y,
		w = w,
		h = h,
		color = color,
		layers = layers,
		activate = activate,
		radius = radius,
		hold = hold,
	})
end

function Kit.track(x, y, w, h, fraction, color)
	local fill = math.clamp(fraction, 0, 1)
	return Kit.frame(x, y, w, h, {
		Round = Kit.corner(4),
		Edge = Kit.stroke(ink, 2),
		Studs = if h >= 18
			then e("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = Kit.studs,
				ImageTransparency = 0.88,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = offset(30, 30),
			}, { Round = Kit.corner(4) })
			else nil,
		Fill = if fill > 0
			then e(
				"Frame",
				{ Size = UDim2.fromScale(fill, 1), BorderSizePixel = 0, BackgroundColor3 = color, ZIndex = 2 },
				{ Round = Kit.corner(3), Face = Kit.plate(color, 3, true) }
			)
			else nil,
	}, { BackgroundColor3 = rgb("29384A"), BackgroundTransparency = 0.06, ZIndex = 3 })
end

return Kit
