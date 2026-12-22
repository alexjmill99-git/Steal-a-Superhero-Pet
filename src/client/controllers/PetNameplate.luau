local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Tuning = require(ReplicatedStorage.Shared.CompanionTuning)
local Collection = require(script.Parent.Parent.ui.PetCollection)
local RarityText = require(script.Parent.Parent.ui.RarityText)
local PenIncome = require(script.Parent.Parent.ui.PenIncome)
local HudKit = require(script.Parent.Parent.ui.HudKit)

local e = React.createElement
local scale = UDim2.fromScale
local ink = Color3.fromHex("152239")
local healthy = Color3.fromHex("78E3EB")
local critical = Color3.fromHex("FF887C")
local recovery = Color3.fromHex("B1B8FF")
local sheen = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 197, 210))

local PetNameplate = {}

local FAN_INTERVAL = 1.4
local ICON_LIFETIME = 1.19
local RELEASE_GAP = 0.12
-- Keep the original 2.7-stud label at the bottom of the larger drawing surface.
local LABEL_FRACTION = 2.7 / 7.85
local LABEL_TOP = 1 - LABEL_FRACTION

local function updateRarity(view, role)
	local label = view.rarity
	if not label then
		return
	end
	local pen = role == "Pen"
	local gui = if pen then view.sign else view.plate
	if view.role ~= role then
		label.Parent = gui
		label.Position = scale(0, if pen then LABEL_TOP - 0.75 / 7.85 else 0)
		label.Size = scale(1, if pen then 0.75 / 7.85 elseif role == "Recovery" then 0.7 / 2.65 else 1.08 / 2.65)
	end
	if not view.sweep or not gui or not gui.Enabled then
		return
	end
	RarityText.update(view, os.clock(), Players.LocalPlayer:GetAttribute("ReducedEffects"))
end

local function makeCashFan(sign)
	local fan = Instance.new("Frame")
	fan.Name = "CashFan"
	fan.BackgroundTransparency = 1
	fan.Position = scale(0, LABEL_TOP - 0.75 / 7.85)
	fan.Size = scale(1, LABEL_FRACTION)
	fan.Parent = sign
	local icons = {}
	for _, kind in { "Banknote", "Coins", "CashStack" } do
		local icon
		if kind == "Banknote" then
			icon = Instance.new("TextLabel")
			icon.Text = "$"
			icon.Font = Enum.Font.GothamBlack
			icon.TextScaled = true
			icon.TextColor3 = Color3.fromHex("166849")
			icon.BackgroundColor3 = Color3.fromHex("A7F1AA")
			icon.BorderSizePixel = 0
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.15, 0)
			corner.Parent = icon
			local rim = Instance.new("UIStroke")
			rim.Name = "Rim"
			rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			rim.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
			rim.Thickness = 0.095
			rim.Color = Color3.fromHex("276C46")
			rim.Parent = icon
		else
			icon = Instance.new("ImageLabel")
			icon.BackgroundTransparency = 1
			icon.ScaleType = Enum.ScaleType.Fit
			icon.ImageRectSize = Vector2.new(256, 256)
			if kind == "Coins" then
				icon.Image = HudKit.atlas
				icon.ImageRectOffset = Vector2.new(512, 256)
			else
				icon.Image = "rbxassetid://82918406093399"
				icon.ImageRectOffset = Vector2.new(256, 0)
			end
		end
		icon.Name = kind
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Visible = false
		icon.Parent = fan
		table.insert(icons, icon)
	end
	return fan, icons
end

-- PetController calls update on its existing frame clock. Reuse three icons and
-- permute the lanes each burst so adjacent residents don't emit in lockstep.
local function animateCashFan(view, earning)
	local sign = view.sign
	if not sign then
		return
	end
	local active = earning and view.rate and view.rate > 0 and sign.Enabled
	if not active then
		if view.fan then
			view.fan.Visible = false
		end
		view.fanStart = nil
		return
	end
	if not view.fan then
		view.fan, view.icons = makeCashFan(sign)
	end
	local now = os.clock()
	view.fanStart = view.fanStart or now
	view.fan.Visible = true
	local elapsed = now - view.fanStart + view.phase
	local reduced = Players.LocalPlayer:GetAttribute("ReducedEffects") == true
	for index, icon in view.icons do
		-- Find the burst this icon belongs to, including staggered tails across a beat.
		local burst = math.floor(elapsed / FAN_INTERVAL)
		local lane = (index - 1 + burst) % 3
		local age = elapsed - burst * FAN_INTERVAL - lane * RELEASE_GAP
		if age < 0 then
			burst -= 1
			lane = (index - 1 + burst) % 3
			age = elapsed - burst * FAN_INTERVAL - lane * RELEASE_GAP
		end
		local t = age / ICON_LIFETIME
		icon.Visible = burst >= 0 and t >= 0 and t < 1 and (not reduced or lane == 1)
		if icon.Visible then
			local side = lane - 1
			local rise = 1 - (1 - t) ^ 1.65
			local pop = math.min(t / 0.14, 1)
			local tail = math.clamp((t - 0.48) / 0.52, 0, 1)
			tail = tail * tail * (3 - 2 * tail)
			local size = (0.12 + 0.88 * pop + 0.12 * math.sin(math.pi * pop)) * (1 - 0.79 * tail)
			local fade = 1 - pop * (1 - tail)
			icon.Position = scale(0.5 + side * 0.32 * rise, -0.12 - (if side == 0 then 1.40 else 1.03) * rise)
			icon.Rotation = side * (8 + 20 * t) + 10 * math.sin(2 * math.pi * t)
			if icon:IsA("TextLabel") then
				icon.Size = scale(0.20 * size, 0.29 * size)
				icon.TextTransparency = fade
				icon.BackgroundTransparency = fade
				icon.Rim.Transparency = fade
			else
				icon.Size = scale(0.22 * size, 0.57 * size)
				icon.ImageTransparency = fade
			end
		end
	end
end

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
	local fraction = math.clamp(hp / (view.maximum or Tuning.MaxHealth), 0, 1)
	local children = {}
	if role == "Recovery" then
		children.Species = caption(view.title or view.pet.Name, view.nameColor, 0.03, 0.39)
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
		children.Species = caption(view.title or view.pet.Name, view.nameColor, 0.30, 0.44)
		children.Health = meter(fraction, if fraction <= 0.30 then critical else healthy, 0.15, 0.76, 0.70, 0.24)
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Position = scale(0, 0.7 / 2.65),
		Size = scale(1, 1.95 / 2.65),
	}, children)
end

function PetNameplate.mount(model, pet, offset, evoScale)
	-- Evolution size: the plate grows by the square root of the body scale and stays visible
	-- proportionally further, so a 9x pet keeps a readable plate without one wider than the screen.
	evoScale = evoScale or 1
	local plate = Instance.new("BillboardGui")
	plate.Name = "PetNameplate"
	plate.Adornee = model.PrimaryPart
	plate.Size = scale(6.6 * math.sqrt(evoScale), 2.65 * math.sqrt(evoScale))
	-- Anchor the bottom of each layout above the species' rig, including horns and ears.
	plate.StudsOffsetWorldSpace = offset
	plate.SizeOffset = Vector2.new(0, 0.5)
	plate.MaxDistance = Tuning.HealthBarDistance * evoScale
	plate.AlwaysOnTop = false
	plate.LightInfluence = 0
	plate.Enabled = false
	plate.Parent = model

	-- React clears its container on first render. Keep the movable rarity label
	-- outside that container so it survives team, recovery and pen transitions.
	local contentHost = Instance.new("Frame")
	contentHost.Name = "Content"
	contentHost.BackgroundTransparency = 1
	contentHost.Size = scale(1, 1)
	contentHost.Parent = plate

	local style = Collection.species[pet.Key]
	local white = Color3.new(1, 1, 1)
	local view = {
		plate = plate,
		cutoff = Tuning.HealthBarDistance * evoScale,
		root = ReactRoblox.createRoot(contentHost),
		pet = pet,
		nameColor = if style then Color3.fromHex(style.accent):Lerp(white, 0.60) else white,
	}
	local sign = model:FindFirstChild("PenRate")
	if style then
		RarityText.create(view, style.rarity, style.color)
	end
	view.sign = sign
	local ownerId = model:GetAttribute("OwnerUserId")
	local owner = if ownerId then Players:GetPlayerByUserId(ownerId) else nil
	if sign and owner then
		-- PetController owns visibility, inspection distance and the rig-specific anchor.
		-- Its base-rate text continues to update separately from this owner's actual earnings.
		local baseRate = sign.Income
		baseRate.Visible = false
		local earnings = baseRate:Clone()
		earnings.Name = "Earnings"
		earnings.Position = scale(0, LABEL_TOP + 0.31 * LABEL_FRACTION)
		earnings.Size = scale(1, 0.69 * LABEL_FRACTION)
		earnings.Font = Enum.Font.GothamBlack
		earnings.TextScaled = true
		earnings.TextColor3 = Color3.fromRGB(151, 255, 174)
		earnings.TextStrokeColor3 = Color3.fromRGB(15, 38, 32)
		earnings.TextStrokeTransparency = 0
		earnings.Visible = true
		earnings.Parent = sign
		local name = sign.PetName
		name.Position = scale(0, LABEL_TOP)
		name.Size = scale(1, 0.31 * LABEL_FRACTION)
		name.TextScaled = true
		name.TextColor3 = view.nameColor
		name.TextStrokeColor3 = ink
		name.TextStrokeTransparency = 0
		-- The pen places are nine studs apart. Keep the whole plate above the rig.
		sign.Size = scale(7, 7.85)
		sign.SizeOffset = Vector2.new(0, 0.5)
		sign.LightInfluence = 0
		sign.ClipsDescendants = false
		view.phase = -Random.new():NextNumber(0, FAN_INTERVAL * 0.7)
		local levelKey = "PetLevel" .. pet.Id
		local function updateIncome()
			local level = owner:GetAttribute(levelKey) or 1
			local multiplier = owner:GetAttribute("CashMultiplier") or 1
			view.title = string.format("%s · Lv %d%s", pet.Name, level, if level > 1 then " " .. string.rep("◆", level - 1) else "")
			view.hp = nil
			name.Text = view.title
			view.rate = PenIncome.rate(pet.Id, level, multiplier)
			earnings.Text = "+$" .. PenIncome.format(view.rate) .. "/s"
		end
		view.levelChanged = owner:GetAttributeChangedSignal(levelKey):Connect(updateIncome)
		view.multiplierChanged = owner:GetAttributeChangedSignal("CashMultiplier"):Connect(updateIncome)
		updateIncome()
	end
	return view
end

function PetNameplate.resize(view, offset, factor)
	view.plate.Size = scale(6.6 * math.sqrt(factor), 2.65 * math.sqrt(factor))
	view.plate.StudsOffsetWorldSpace = offset
	view.cutoff = Tuning.HealthBarDistance * factor
end

function PetNameplate.update(view, role, hp, healing, maximum, viewerDistance)
	view.plate:SetAttribute("BodyRange", view.cutoff)
	view.plate.Enabled = role ~= "Pen" and viewerDistance <= view.cutoff
	updateRarity(view, role)
	animateCashFan(view, role == "Pen")
	if view.maximum == maximum and view.role == role and view.hp == hp and view.healing == healing then
		return
	end
	view.role, view.hp, view.healing, view.maximum = role, hp, healing, maximum
	if role ~= "Pen" then
		view.root:render(content(view, role, hp, healing))
	end
end

function PetNameplate.unmount(view)
	if view.rarity then
		view.rarity:Destroy()
	end
	if view.fan then
		view.fan:Destroy()
	end
	if view.levelChanged then
		view.levelChanged:Disconnect()
		view.multiplierChanged:Disconnect()
	end
	view.root:unmount()
end

return PetNameplate
