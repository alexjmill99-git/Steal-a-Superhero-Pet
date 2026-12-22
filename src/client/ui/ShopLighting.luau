-- A 01:13–01:15 and 01:28–01:38: steady catalog type, moving foil and light.
-- This clock drives only visible printed surfaces. It stops on the last unmount.
local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local Settings = require(script.Parent.Parent.feedback.Settings)
local PaidArt = require(script.Parent.PaidShopArt)
local Art = require(script.Parent.ShopFinishArt)
local Bakes = require(script.Parent.PackRevealTextures)
local K = require(script.Parent.HudKit)
local e = React.createElement
local scale = UDim2.fromScale
local rgb = Color3.fromHex
local white = Color3.new(1, 1, 1)
local center = Vector2.new(0.5, 0.5)
local Lighting = {}

local palette = {
	P01 = { "AD43C1", "FFCFFF", "613AC7", 2.2 },
	P02 = { "168ACD", "A2F9FF", "2450BE", 3.5 },
	Starter = { "04899C", "8AFFDB", "334FC4", 1.3 },
	Featured = { "FF9C18", "FFF39B", "650B48", 0.15 },
	["Three Tempests"] = { "105DF1", "48FAFF", "A40AD8", 1.2 },
	["Bell Tower Court"] = { "B7143B", "FFE76A", "500F30", 2.4 },
	["Polar Soundings"] = { "078ED6", "92FFFF", "267DEE", 3.3 },
	["Sunfoil Guild"] = { "FFB20D", "FFF389", "A0390D", 4.8 },
	Editions = { "089DA5", "AEFAFF", "327CEA", 1.6 },
	Ladder = { "A03DE3", "F3B7FF", "6B56D7", 2.1 },
}

local entries = {}
local connection
local expiry = 0
local nextVisibility = 0
local sweepAlpha = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.24, 0.98),
	NumberSequenceKeypoint.new(0.49, 0.36),
	NumberSequenceKeypoint.new(0.67, 0.76),
	NumberSequenceKeypoint.new(1, 1),
})

local function isVisible(root)
	if not root.Parent then
		return false
	end
	local p, size = root.AbsolutePosition, root.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return false
	end
	local ancestor = root
	while ancestor do
		if ancestor:IsA("GuiObject") then
			if not ancestor.Visible then
				return false
			end
			if ancestor.ClipsDescendants then
				local ap, as = ancestor.AbsolutePosition, ancestor.AbsoluteSize
				if p.X + size.X <= ap.X or p.X >= ap.X + as.X or p.Y + size.Y <= ap.Y or p.Y >= ap.Y + as.Y then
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

local function tickLighting()
	local now = os.clock()
	if now < expiry then
		return
	end
	expiry = now + 1 / 30
	local check = now >= nextVisibility
	if check then
		nextVisibility = now + 0.12
	end
	local quiet = Settings.Quality() == 1 or Settings.Reduced()
	for root, entry in entries do
		if check or entry.visible == nil then
			local visible = isVisible(root)
			if visible and not entry.visible then
				entry.entered = now
				entry.resting = false
			end
			entry.visible = visible
		end
		if entry.visible and (not quiet or not entry.resting) then
			entry.pose(now, now - entry.entered, quiet)
			entry.resting = quiet
		end
	end
end

local function animate(root, pose)
	entries[root] = { pose = pose, entered = os.clock() }
	if not connection then
		connection = RunService.Heartbeat:Connect(tickLighting)
	end
	return function()
		entries[root] = nil
		if not next(entries) and connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

-- Index uses the same visibility and reduced-motion clock as the shop prints.
Lighting.animatePrint = animate

-- A broad colored wash slides behind the printed product instead of crossing prices.
-- Shop price colors carry the same meaning in the gallery and the catalog.
function Lighting.priceColor(offer)
	if not offer then
		return K.colors.Worlds
	end
	if offer.n == 10 then
		return K.colors.Robux
	end -- HudKit's foil spectrum
	if offer.starter or offer.n == 3 or offer.level == 10 then
		return rgb("FFAD19")
	end
	if offer.stock or offer.boost then
		return rgb("FF4687")
	end
	if offer.cash then
		return rgb("38E58B")
	end
	if offer.gamePass then
		return rgb("B167FF")
	end
	return rgb("12CEFC")
end

function Lighting.Prize(p)
	local root = React.useRef(nil)
	React.useEffect(function()
		local frame = root.current
		local gradient = frame.Spectrum
		return animate(frame, function(now, _, quiet)
			gradient.Rotation = if quiet then 24 else now * 70 % 360
		end)
	end, {})
	return K.frame(p.x, p.y, p.w, p.h, {
		Round = K.corner(12),
		Spectrum = e("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb("FF62BA")),
				ColorSequenceKeypoint.new(0.32, rgb("FFF146")),
				ColorSequenceKeypoint.new(0.62, rgb("63FFFF")),
				ColorSequenceKeypoint.new(1, rgb("D563FF")),
			}),
		}),
	}, { ref = root, BackgroundColor3 = white, BackgroundTransparency = 0, ZIndex = 1 })
end

-- Decorative motifs stay behind the artwork. Rotations and opacity use the shelf clock.
local function motif(kind)
	local parts = {}
	if kind == "Three Tempests" then
		-- Paired forked bolts spanning the wrapper.
		for side = -1, 1, 2 do
			local points =
				{ { 0.124, 0.43 }, { 0.158, 0.33 }, { 0.155, 0.47 }, { 0.19, 0.36 }, { 0.184, 0.5 }, { 0.248, 0.28 } }
			for i = 2, #points do
				local a, b = points[i - 1], points[i]
				local dx, dy = (b[1] - a[1]) * side, b[2] - a[2]
				for j = 1, 2 do
					parts[side .. "_" .. i .. "_" .. j] = e("Frame", {
						AnchorPoint = center,
						Position = scale(0.125 + side * ((a[1] + b[1]) / 2 - 0.125), (a[2] + b[2]) / 2),
						Size = UDim2.new(math.sqrt(dx * dx + (dy * 0.24) ^ 2), 2, 0, if j == 1 then 8 else 2),
						Rotation = math.deg(math.atan2(dy * 0.24, dx)),
						BorderSizePixel = 0,
						BackgroundColor3 = if j == 1 then rgb("35E9FF") else white,
						BackgroundTransparency = if j == 1 then 0.45 else 0,
						ZIndex = j,
					})
				end
			end
		end
	elseif kind == "Bell Tower Court" then
		for _, y in { 0.06, 0.94 } do
			parts[tostring(y)] = e("ImageLabel", {
				AnchorPoint = center,
				Position = scale(0.5, y),
				Size = scale(1, 0.09),
				Image = Art.Marquee,
				ImageColor3 = rgb("FFCD55"),
				BackgroundTransparency = 1,
			})
		end
	elseif kind == "Polar Soundings" or kind == "Sunfoil Guild" then
		for i = 1, 14 do
			local ice = kind == "Polar Soundings"
			parts[tostring(i)] = e("ImageLabel", {
				AnchorPoint = center,
				Position = scale(i / 15, (i * 0.618) % 1),
				Size = UDim2.fromOffset(12 + i % 4 * 6, 12 + i % 4 * 6),
				Image = Art.Glints,
				ImageColor3 = if ice then rgb("C1FCFF") else rgb("FFF682"),
				LayoutOrder = i,
				BackgroundTransparency = 1,
			})
		end
	else
		return nil
	end
	return e("Frame", { Size = scale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, parts)
end

function Lighting.Shelf(p)
	local root = React.useRef(nil)
	local colors = palette[p.kind] or palette.Editions
	local featured = p.kind == "Featured"
	local tempests = p.kind == "Three Tempests"
	React.useEffect(function()
		local face = root.current
		local wash = face.Wash.Gradient
		local ornament = face:FindFirstChild("Motif")
		local pieces = if ornament then ornament:GetChildren() else {}
		local echo = face:FindFirstChild("Echo")
		local fan, rim, sparks = face.Fan, face.Border.Edge.RimLight, face:FindFirstChild("Sparks")
		return animate(face, function(now, age, quiet)
			local wave = if quiet then 0.15 else math.sin((now + colors[4]) * 1.12)
			local entrance = if quiet then 0 else math.max(0, 1 - age / 0.56)
			wash.Offset = Vector2.new(wave * 0.65 - entrance * 0.34, 0)
			rim.Offset = Vector2.new(wave * 0.85, 0)
			if echo then
				echo.Position = scale(0.81 + wave * 0.025, 0.52 + wave * 0.025)
			end
			if sparks then
				-- /Game/PackOpeningPreview/NS_LegendaryImpact, isolated EdgeSparks bake.
				local beat = age % (2.85 + colors[4] * 0.16)
				sparks.Visible = quiet or beat < 1.12
				if sparks.Visible then
					local cell = if quiet then 5 else math.min(15, math.floor(beat * 16 / 1.12))
					sparks.ImageRectOffset = Vector2.new(cell % 4 * 256, math.floor(cell / 4) * 256)
					sparks.ImageTransparency = if quiet then 0.74 else 0.16
				end
			end
			if tempests and ornament then
				for _, part in pieces do
					local pulse = if quiet then 0 else 0.5 + 0.5 * math.sin(age * 4)
					part.BackgroundTransparency = if part.ZIndex == 1 then 0.49 + pulse * 0.38 else 0.03 + pulse * 0.61
				end
			elseif p.kind == "Polar Soundings" or p.kind == "Sunfoil Guild" then
				for _, flake in pieces do
					local i = flake.LayoutOrder
					local t = if quiet then i * 0.618 else age * 0.135 + i * 0.618
					flake.Position = scale(
						i / 15 + 0.014 * math.sin(t * 6),
						if p.kind == "Polar Soundings" then t % 1 else (i * 0.618) % 1
					)
					flake.ImageTransparency = 0.42 + 0.35 * math.sin(t * 12)
					flake.Rotation = t * 120 % 360
				end
			end
			fan.Rotation = if quiet then -4 elseif p.kind == "Sunfoil Guild" then now * 17 % 360 else -4 + 12 * wave
			fan.ImageTransparency = (if featured then 0.63 elseif tempests then 0.47 else 0.59) + (wave + 1) * 0.035
		end)
	end, { p.kind })
	return e("Frame", {
		Size = scale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 0,
		ref = root,
	}, {
		Motif = motif(p.kind),
		Bed = e("Frame", { Size = scale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0 }, {
			Round = K.corner(10),
			Ink = e("UIGradient", {
				Rotation = -16,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(colors[1])),
					ColorSequenceKeypoint.new(
						0.48,
						if tempests then rgb("5321C3") else rgb(colors[1]):Lerp(rgb(colors[3]), 0.50)
					),
					ColorSequenceKeypoint.new(1, rgb(colors[3]):Lerp(K.ink, 0.10)),
				}),
			}),
		}),
		Wash = e("Frame", {
			Size = scale(1, 1),
			BackgroundColor3 = rgb(colors[2]),
			BackgroundTransparency = if tempests then 0.62 else 0.48,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, {
			Round = K.corner(10),
			Gradient = e("UIGradient", { Rotation = 13, Transparency = sweepAlpha }),
		}),
		Echo = if featured
			then e("ImageLabel", {
				Image = PaidArt.front("F01"),
				BackgroundTransparency = 1,
				ImageTransparency = 0.78,
				AnchorPoint = center,
				Position = scale(0.68, 0.45),
				Size = scale(0.48, 1.8),
				ScaleType = Enum.ScaleType.Crop,
				ZIndex = 2,
			}, {
				Mask = e("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.4, 0),
						NumberSequenceKeypoint.new(0.75, 0),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			})
			else nil,
		Studs = e("ImageLabel", {
			Size = scale(1, 1),
			BackgroundTransparency = 1,
			Image = K.studs,
			ImageTransparency = 0.77,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(26, 26),
			ZIndex = 3,
		}, { Round = K.corner(10) }),
		Border = e("Frame", {
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 1, -4),
			BackgroundTransparency = 1,
			ZIndex = 4,
		}, {
			Corner = K.corner(8),
			Edge = e("UIStroke", { Thickness = 1.5, Transparency = 0.18, Color = white }, {
				RimLight = e("UIGradient", {
					Rotation = 17,
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, rgb(colors[1])),
						ColorSequenceKeypoint.new(0.3, rgb(colors[3])),
						ColorSequenceKeypoint.new(0.5, white),
						ColorSequenceKeypoint.new(0.64, rgb(colors[2])),
						ColorSequenceKeypoint.new(1, rgb(colors[1])),
					}),
				}),
			}),
		}),
		Sparks = if p.kind ~= "Ladder"
			then e("ImageLabel", {
				AnchorPoint = center,
				Position = scale(0.16, 0.49),
				Size = scale(0.56, 1.45),
				BackgroundTransparency = 1,
				Image = Bakes.LegendarySparks,
				ImageRectSize = Vector2.new(256, 256),
				ScaleType = Enum.ScaleType.Fit,
				ImageColor3 = rgb(colors[2]),
				ImageTransparency = 0.32,
				ZIndex = 4,
			})
			else nil,
		Fan = e("ImageLabel", {
			AnchorPoint = center,
			Position = scale(if p.kind == "Ladder" or p.kind == "Starter" then 0.5 else 0.14, 0.55),
			Size = scale(if p.kind == "Ladder" then 1.3 else 0.79, 1.95),
			BackgroundTransparency = 1,
			Image = Art.Fan,
			ImageColor3 = rgb(colors[2]),
			ImageTransparency = 0.80,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 3,
		}),
	})
end

-- A printed horizontal rail sits in the free band of the title bar.
function Lighting.Marquee(p)
	local root = React.useRef(nil)
	React.useEffect(function()
		local face = root.current
		local light, glint = face.Reflection.Beam, face.Glint
		return animate(face, function(now, _, quiet)
			local t = if quiet then 0.75 else (now / 3.6) % 1
			light.Offset = Vector2.new(t * 2 - 1, 0)
			glint.Position = scale(t, 0.5)
			glint.ImageTransparency = 1 - math.sin(t * math.pi) * 0.95
			glint.Rotation = t * 180
		end)
	end, {})
	local print = {
		Size = scale(1, 1),
		BackgroundTransparency = 1,
		Image = Art.Marquee,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(156, 28, 868, 36),
		SliceScale = p.h / 64,
		ImageColor3 = rgb("CA9C6B"),
	}
	local reflection = table.clone(print)
	reflection.ImageColor3 = white
	reflection.ZIndex = 2
	return e("Frame", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		ZIndex = 3,
		ref = root,
	}, {
		Fitting = e("ImageLabel", print),
		Glint = e("ImageLabel", {
			AnchorPoint = center,
			Size = UDim2.fromOffset(p.h * 1.6, p.h * 1.6),
			BackgroundTransparency = 1,
			Image = Art.Glints,
			ZIndex = 3,
		}),
		Reflection = e("ImageLabel", reflection, {
			Beam = e("UIGradient", { Transparency = sweepAlpha, Rotation = 10 }),
		}),
	})
end

-- The hit target stays fixed as the illustrated wrapper lifts and settles within it.
function Lighting.Wrapper(p)
	local root = React.useRef(nil)
	local hovered, focused = React.useRef(false), React.useRef(false)
	React.useEffect(function()
		local hit = root.current
		local mount, glint = hit.Print, hit.Print.Glint
		local stripe = mount.Lustre.Sweep
		local hover = 0
		return animate(hit, function(now, age, quiet)
			local hot = hovered.current or focused.current
			hover = if quiet then 0 else hover + ((if hot then 1 else 0) - hover) * 0.23
			local intro = if quiet then 0 else (1 - math.min(1, age / 0.45)) ^ 2
			local wave = if quiet then 0 else math.sin(now * 2.1 + p.phase)
			mount.Position = UDim2.new(0.5, 0, 0.5, 5 * intro - 4 * hover + 3.6 * wave)
			mount.Rotation = wave * 3.6 + 3.2 * intro - 3 * hover
			-- A corner jewel catches the light once each sweep.
			local cycle = if quiet then 0.21 else (now / 2.65 + p.phase * 0.21) % 1
			stripe.Offset = Vector2.new(if quiet then -1.3 else math.min(cycle * 2.4, 1) * 2.6 - 1.3, 0)
			local flare = math.max(0, 1 - math.abs(cycle - 0.21) / 0.14)
			glint.ImageTransparency = if quiet then 0.52 else 1 - flare * 0.88
			glint.Rotation = -12 + flare * 24
			glint.Size = UDim2.fromScale(0.24 + 0.12 * flare, 0.19 + 0.08 * flare)
		end)
	end, { p.phase })
	local props = {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		ZIndex = 3,
		ref = root,
	}
	if p.onClick then
		props.Text = ""
		props.AutoButtonColor = false
		props[React.Event.MouseEnter] = function()
			hovered.current = true
		end
		props[React.Event.MouseLeave] = function()
			hovered.current = false
		end
		props[React.Event.SelectionGained] = function()
			focused.current = true
		end
		props[React.Event.SelectionLost] = function()
			focused.current = false
		end
		props[React.Event.Activated] = p.onClick
	end
	return e(if p.onClick then "TextButton" else "Frame", props, {
		Print = e(
			"Frame",
			{ AnchorPoint = center, Position = scale(0.5, 0.5), Size = scale(1, 1), BackgroundTransparency = 1 },
			{
				Art = p.art,
				Lustre = e("Frame", {
					Position = scale(0.02, 0.035),
					Size = scale(0.96, 0.93),
					BackgroundColor3 = white,
					BorderSizePixel = 0,
					ZIndex = 5,
				}, {
					Sweep = e("UIGradient", {
						Rotation = 23,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(0.34, 1),
							NumberSequenceKeypoint.new(0.46, 0.76),
							NumberSequenceKeypoint.new(0.5, 0.94),
							NumberSequenceKeypoint.new(0.53, 0.69),
							NumberSequenceKeypoint.new(0.62, 1),
							NumberSequenceKeypoint.new(1, 1),
						}),
					}),
				}),
				Glint = e("ImageLabel", {
					Image = Art.Glints,
					Position = scale(0.81, 0.18),
					AnchorPoint = center,
					Size = scale(0.29, 0.22),
					BackgroundTransparency = 1,
					ImageTransparency = 0.5,
					ScaleType = Enum.ScaleType.Fit,
					ZIndex = 6,
				}),
			}
		),
	})
end

-- Keep decoration inside the available strip, outside the wrapper and the first drop.
function Lighting.Trail(p)
	local root = React.useRef(nil)
	local count = math.clamp(math.floor(p.w / 30), 1, 5)
	local size = math.min(32, p.w / count * 0.8)
	React.useEffect(function()
		local face = root.current
		local arrows = face:GetChildren()
		return animate(face, function(_, age, quiet)
			for _, arrow in arrows do
				local index = arrow.LayoutOrder
				local t = if quiet then 0.5 else (age / 1.9 - index * 0.10) % 1
				local peak = math.max(0, 1 - math.abs(t - 0.36) * 3)
				arrow.TextTransparency = 0.62 - peak * 0.60
				arrow.Position = UDim2.new((index - 0.5) / count, 4 * peak, 0.5, 0)
			end
		end)
	end, { count })
	local marks = {}
	for i = 1, count do
		marks[tostring(i)] = e("TextLabel", {
			AnchorPoint = center,
			Position = scale((i - 0.5) / count, 0.5),
			Size = UDim2.fromOffset(size, size),
			Font = Enum.Font.GothamBlack,
			LayoutOrder = i,
			Text = ">",
			TextSize = size,
			BackgroundTransparency = 1,
			TextColor3 = rgb(palette[p.kind][2]):Lerp(white, 0.65),
		})
	end
	return e("Frame", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		ref = root,
		ZIndex = 2,
	}, marks)
end

-- The icon and its rotating rays share one clock. Prices and input stay on the parent.
function Lighting.Spotlight(p)
	local root = React.useRef(nil)
	React.useEffect(function()
		local face = root.current
		local rays, jewel, icon = face.Rays, face.Jewel, face:FindFirstChild("Icon")
		return animate(face, function(now, _, quiet)
			local phase = p.phase or 0
			local wave = if quiet then 0 else math.sin(now * 2.8 + phase)
			rays.Rotation = if quiet then 12 else 12 * wave
			rays.ImageTransparency = 0.46 - wave * 0.12
			jewel.ImageTransparency = 0.65 - wave * 0.35
			jewel.Rotation = 25 * wave
			if icon then
				icon.Position = UDim2.new(0.5, 0, 0.5, -2.6 * wave)
				icon.Rotation = wave * 6
			end
		end)
	end, { p.phase })
	return e("Frame", {
		Position = UDim2.fromOffset(p.x, p.y),
		Size = UDim2.fromOffset(p.w, p.h),
		BackgroundTransparency = 1,
		ref = root,
		ZIndex = p.art and 3 or 1,
	}, {
		Rays = e("ImageLabel", {
			AnchorPoint = center,
			Position = scale(0.5, 0.5),
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(p.d, math.min(p.d, p.h * 1.1)),
			Image = Art.Fan,
			ImageColor3 = p.color,
		}),
		Jewel = e("ImageLabel", {
			AnchorPoint = center,
			Position = scale(0.84, 0.32),
			BackgroundTransparency = 1,
			Size = scale(0.24, 0.45),
			Image = Art.Glints,
			ScaleType = Enum.ScaleType.Fit,
		}),
		Icon = if p.art
			then e("Frame", {
				AnchorPoint = center,
				Position = scale(0.5, 0.5),
				Size = scale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 2,
			}, { Art = p.art })
			else nil,
	})
end

-- A continuous illustrated backdrop in the unused end of the boost grid.
function Lighting.Panorama()
	local root = React.useRef(nil)
	React.useEffect(function()
		local face = root.current
		local panes = face:GetChildren()
		return animate(face, function(now, _, quiet)
			for _, pane in panes do
				local phase = pane.LayoutOrder * 2.1
				local wave = if quiet then 0 else math.sin(now * 0.96 + phase)
				pane.Position = scale(0.5 + (pane.LayoutOrder - 2) * 0.31, 0.58 + wave * 0.055)
				pane.ImageTransparency = 0.19 - wave * 0.11
			end
		end)
	end, {})
	local panes = {}
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.26, 0),
		NumberSequenceKeypoint.new(0.74, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	for i, id in { "L01", "F01", "L03" } do
		panes[id] = e("ImageLabel", {
			LayoutOrder = i,
			AnchorPoint = center,
			Position = scale(0.5 + (i - 2) * 0.31, 0.5),
			Size = scale(0.48, 1.48),
			BackgroundTransparency = 1,
			Image = PaidArt.front(id),
			ImageTransparency = 0.25,
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = if i == 2 then 2 else 1,
		}, { Fade = e("UIGradient", { Rotation = 12, Transparency = fade }) })
	end
	return e("Frame", {
		ref = root,
		BackgroundTransparency = 1,
		Size = scale(1, 1),
		ClipsDescendants = true,
	}, panes)
end

return Lighting
