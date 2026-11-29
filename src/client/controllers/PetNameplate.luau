local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Tuning = require(ReplicatedStorage.Shared.CompanionTuning)
local Collection = require(script.Parent.Parent.ui.PetCollection)

local e = React.createElement
local scale = UDim2.fromScale
local ink = Color3.fromHex("152239")
local healthy = Color3.fromHex("78E3EB")
local critical = Color3.fromHex("FF887C")
local recovery = Color3.fromHex("B1B8FF")
local sheen = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 197, 210))

local PetNameplate = {}

local function caption(value, color, y, height, x, width)
	return e("TextLabel", {
		Position = scale(x or 0, y),
		Size = scale(width or 1, height),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		Text = value,
		TextScaled = true,
		TextColor3 = color,
		TextStrokeColor3 = ink,
		TextStrokeTransparency = 0,
	})
end

local function pill()
	return e("UICorner", { CornerRadius = UDim.new(0.5, 0) })
end

local function meter(fraction, color, x, y, width, height)
	return e("Frame", {
		Position = scale(x, y),
		Size = scale(width, height),
		BackgroundColor3 = ink,
		BorderSizePixel = 0,
	}, {
		Corner = pill(),
		Well = e("Frame", {
			Position = scale(0.026, 0.19),
			Size = scale(0.948, 0.62),
			BackgroundColor3 = Color3.fromHex("304659"),
			BorderSizePixel = 0,
		}, {
			Corner = pill(),
			Fill = e("Frame", {
				Size = scale(fraction, 1),
				Visible = fraction > 0,
				BackgroundColor3 = color,
				BorderSizePixel = 0,
			}, {
				Corner = pill(),
				Sheen = e("UIGradient", { Color = sheen, Rotation = 90 }),
			}),
		}),
	})
end

-- Pet 00:03 and Pet 2 01:46: name over a short allied-health track.
-- Pet 2 01:28: a separate sleep badge.
local function content(view, role, hp, healing)
	local fraction = math.clamp(hp / Tuning.MaxHealth, 0, 1)
	local children = {}
	if role == "Recovery" then
		children.Species = caption(view.pet.Name, view.nameColor, 0.03, 0.39)
		children.Recovery = e("Frame", {
			Position = scale(0.16, 0.44),
			Size = scale(0.68, 0.56),
			BorderSizePixel = 0,
			BackgroundColor3 = ink,
		}, {
			Corner = pill(),
			Sleep = caption("Zz", Color3.fromHex("AEDCEA"), 0.10, 0.50, 0.05, 0.18),
			Status = caption(
				string.format("%s  %d%%", if healing then "Healing" else "Resting", math.floor(fraction * 100)),
				recovery,
				0.05,
				0.58,
				0.24,
				0.69
			),
			Progress = meter(fraction, recovery, 0.12, 0.66, 0.76, 0.25),
		})
	else
		children.Species = caption(view.pet.Name, view.nameColor, 0.30, 0.44)
		children.Health = meter(fraction, if fraction <= 0.30 then critical else healthy, 0.15, 0.76, 0.70, 0.24)
	end
	return e(React.Fragment, nil, children)
end

function PetNameplate.mount(model, pet, offset)
	local plate = Instance.new("BillboardGui")
	plate.Name = "PetNameplate"
	plate.Adornee = model.PrimaryPart
	plate.Size = scale(6.6, 1.95)
	-- Anchor the bottom of each layout above the species' rig, including horns and ears.
	plate.StudsOffsetWorldSpace = offset
	plate.SizeOffset = Vector2.new(0, 0.5)
	plate.MaxDistance = Tuning.HealthBarDistance
	plate.AlwaysOnTop = false
	plate.LightInfluence = 0
	plate.Enabled = false
	plate.Parent = model

	local style = Collection.species[pet.Key]
	local white = Color3.new(1, 1, 1)
	return {
		plate = plate,
		root = ReactRoblox.createRoot(plate),
		pet = pet,
		nameColor = if style then Color3.fromHex(style.accent):Lerp(white, 0.60) else white,
	}
end

function PetNameplate.update(view, role, hp, healing)
	if view.role == role and view.hp == hp and view.healing == healing then
		return
	end
	view.role, view.hp, view.healing = role, hp, healing
	view.plate.Enabled = role ~= "Pen"
	if view.plate.Enabled then
		view.root:render(content(view, role, hp, healing))
	end
end

function PetNameplate.unmount(view)
	view.root:unmount()
end

return PetNameplate
