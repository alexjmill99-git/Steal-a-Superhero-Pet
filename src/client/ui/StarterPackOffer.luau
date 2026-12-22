-- HUD "Starter Pack" offer (owner, 22 Dec 2026): one compact row, the height of a 2x boost bar. Small pack fan,
-- name and price. The whole row is one HudKit button, so every pixel opens the native purchase prompt directly.
-- Sprites are the project's Niagara bakes (PetAuraArt, PackRevealTextures).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local Motion = require(script.Parent.UiMotion)
local PackFx = require(script.Parent.PackRevealTextures)
local Art = require(ReplicatedStorage.Shared.PetAuraArt)
local Offer = require(ReplicatedStorage.Shared.Products).Shop.starter
local e = React.createElement
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local BEAT = 5 -- seconds between attention hops

local function seq(...)
	local keys = {}
	for _, row in { ... } do
		table.insert(keys, NumberSequenceKeypoint.new(row[1], row[2]))
	end
	return NumberSequence.new(keys)
end

-- One baked sheet played on the shared clock. `pick(t)` returns progress 0-1, or nil to hide.
local function Sheet(p)
	local cells = p.grid * p.grid
	local cell = 1024 / p.grid
	return e("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.size, p.size),
		BackgroundTransparency = 1,
		Image = p.image,
		ImageColor3 = p.color or WHITE,
		ImageRectSize = Vector2.new(cell, cell),
		ImageRectOffset = p.clock:map(function(t)
			local at = p.pick(t) or 0
			local n = math.clamp(math.floor(at * cells), 0, cells - 1)
			return Vector2.new(n % p.grid * cell, math.floor(n / p.grid) * cell)
		end),
		ImageTransparency = p.clock:map(function(t)
			return if p.pick(t) then p.alpha or 0 else 1
		end),
		Rotation = p.rotation or 0,
		ZIndex = p.z,
	})
end

local function StarterPackOffer(p)
	local w, h = p.w, p.h
	local u = h / 46 -- authored against the desktop boost row
	local fan = 54 * u
	local cx, cy = fan / 2, h / 2
	local clock = Motion.useClock(p.paused)
	local turn, setTurn = React.useState(0)
	React.useEffect(function()
		if p.paused or Motion.reduced() then
			return nil
		end
		local alive = true
		task.spawn(function()
			while alive do
				task.wait(1.6)
				if alive then
					setTurn(function(n)
						return n + 1
					end)
				end
			end
		end)
		return function()
			alive = false
		end
	end, { p.paused == true })

	local function beat(t)
		return t % BEAT
	end
	local face = {
		Plate = e("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2,
		}, {
			Round = K.corner(9),
			Fill = e("UIGradient", { Rotation = 90, Color = ColorSequence.new(hex("2F7BFF"), hex("1B2A9E")) }),
			Edge = e("UIStroke", {
				Thickness = 2.5, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				LineJoinMode = Enum.LineJoinMode.Round,
			}, {
				Rainbow = e(Motion.RainbowGradient, { period = 3, rotation = 45, saturation = 0.9, paused = p.paused }),
			}),
		}),
		Shine = e("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3,
		}, {
			Round = K.corner(9),
			Sweep = e("UIGradient", {
				Rotation = 18,
				Offset = clock:map(function(t)
					return Vector2.new(math.clamp(t % 2.5 / 0.8, 0, 1) * 2 - 1, 0)
				end),
				Transparency = seq({ 0, 1 }, { 0.42, 1 }, { 0.5, 0.35 }, { 0.58, 1 }, { 1, 1 }),
			}),
		}),
		Burst = e(Sheet, {
			clock = clock, image = PackFx.LegendaryLight, grid = 4, x = cx, y = cy, size = 84 * u, z = 4, alpha = 0.1,
			pick = function(t)
				local at = (beat(t) - 0.2) / 0.9
				return if at >= 0 and at < 1 then at else nil
			end,
		}),
	}
	local ph = 40 * u
	local pw = ph * Motion.packAspect()
	local slots = { { -12, -13, 5, 2 }, { 0, 0, 6, 0 }, { 12, 13, 5, 2 } }
	local order = { 3, 1, 2 }
	local flipping = order[(turn - 1) % 3 + 1]
	for i, slot in slots do
		face["Pack" .. i] = e(Motion.CoinSpin, {
			x = cx + slot[1] * u - pw / 2,
			y = cy - ph / 2 + slot[4] * u,
			w = pw,
			h = ph,
			rotation = slot[2],
			spin = if turn > 0 and flipping == i then turn else nil,
			turn = 0.34,
			active = p.hover,
			grow = 1.08,
			zIndex = slot[3],
		}, {
			Wrapper = e(Motion.PackArt, { pack = Offer.pack, zIndex = slot[3] }),
			Outline = e("Frame", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = slot[3] + 1,
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(0, 3) }),
				Stroke = e("UIStroke", {
					Thickness = 1.4, Color = hex("FFE27A"), ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					LineJoinMode = Enum.LineJoinMode.Round,
				}),
			}),
		})
	end
	for i, s in { { 0.12, 0.2, 40 }, { 0.92, 0.3, 34 }, { 0.6, 0.86, 30 } } do
		face["Star" .. i] = e(Sheet, {
			clock = clock, image = Art.Flipbook.StarMote, grid = 8, x = s[1] * fan, y = s[2] * h, size = s[3] * u, z = 9,
			color = hex("FFF3A6"),
			pick = function(t)
				local at = (t + i * 0.7) % 2.1 / 0.95
				return if at < 1 then at else nil
			end,
		})
	end
	local tw = w - fan - 8 * u
	face.Title = e("TextLabel", {
		Text = "STARTER PACK",
		Position = UDim2.fromOffset(fan + 1, 4 * u),
		Size = UDim2.fromOffset(tw, 19 * u),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		ZIndex = 9,
	}, {
		Outline = e("UIStroke", { Color = K.ink, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Round }),
		Gold = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, hex("FFFBD0")),
				ColorSequenceKeypoint.new(0.45, hex("FFE04A")),
				ColorSequenceKeypoint.new(1, hex("FFAE2B")),
			}),
		}),
	})
	-- One size and one colour across the whole price (owner, 1 Dec 2026).
	face.Price = K.label("ONLY R$ " .. tostring(Offer.price), fan + 1, 23 * u, tw, 18 * u, 15 * u, {
		TextColor3 = hex("8DFF5C"), ZIndex = 9,
	})
	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		-- Every few seconds the row gives one small hop with the light opening behind the packs.
		Rotation = clock:map(function(t)
			local b = beat(t)
			return if b < 0.8 then 2 * math.sin(b * 22) * (1 - b / 0.8) else 0
		end),
		ZIndex = 4,
	}, {
		Hop = e("UIScale", {
			Scale = clock:map(function(t)
				local b = beat(t)
				return if b < 0.9 then 1 + 0.06 * math.exp(-4.5 * b) * math.sin(b * 11) else 1
			end),
		}),
		Face = e(React.Fragment, nil, face),
	})
end

return StarterPackOffer
