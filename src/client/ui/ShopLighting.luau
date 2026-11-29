-- A 01:13–01:15 and 01:28–01:38: steady catalog type, moving foil and light.
-- This clock drives only visible printed surfaces. It stops on the last unmount.
local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local Settings = require(script.Parent.Parent.feedback.Settings)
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
	Featured = { "854322", "FFDB75", "66CFFF", 0.15 },
	["Three Tempests"] = { "6828A4", "F6A2FF", "FFBE51", 1.2 },
	["Bell Tower Court"] = { "941D2F", "FFC371", "FF5144", 2.4 },
	["Polar Soundings"] = { "244D94", "A4FAFF", "9873FF", 3.3 },
	["Sunfoil Guild"] = { "965114", "FFE892", "FFB255", 4.8 },
	Editions = { "29475C", "89E9E8", "D5BEFF", 1.6 },
	Ladder = { "4C2B73", "D0A2FF", "FFC661", 2.1 },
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
	local quiet = Settings.Quality() == 1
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

-- A broad colored wash slides behind the printed product instead of crossing prices.
function Lighting.Shelf(p)
	local root = React.useRef(nil)
	local colors = palette[p.kind] or palette.Editions
	local featured = p.kind == "Featured"
	React.useEffect(function()
		local face = root.current
		local wash = face.Wash.Gradient
		local fan, rim, sparks = face.Fan, face.Border.Edge.RimLight, face:FindFirstChild("Sparks")
		return animate(face, function(now, age, quiet)
			local wave = if quiet then 0.15 else math.sin((now + colors[4]) * 1.12)
			local entrance = if quiet then 0 else math.max(0, 1 - age / 0.56)
			wash.Offset = Vector2.new(wave * 0.65 - entrance * 0.34, 0)
			rim.Offset = Vector2.new(wave * 0.58, 0)
			if sparks then
				-- /Game/PackOpeningPreview/NS_LegendaryImpact, isolated EdgeSparks bake.
				local beat = age % (5.6 + colors[4] * 0.16)
				sparks.Visible = quiet or beat < 1.12
				if sparks.Visible then
					local cell = if quiet then 5 else math.min(15, math.floor(beat * 16 / 1.12))
					sparks.ImageRectOffset = Vector2.new(cell % 4 * 256, math.floor(cell / 4) * 256)
					sparks.ImageTransparency = if quiet then 0.60 else 0.16
				end
			end
			fan.Rotation = if quiet then -4 else -4 + 4.5 * wave
			fan.ImageTransparency = (if featured then 0.23 else 0.38) + (wave + 1) * 0.045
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
		Bed = e("Frame", { Size = scale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0 }, {
			Round = K.corner(10),
			Ink = e("UIGradient", {
				Rotation = -16,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(colors[1])),
					ColorSequenceKeypoint.new(0.43, rgb(colors[1]):Lerp(K.ink, 0.55)),
					ColorSequenceKeypoint.new(1, rgb(colors[3]):Lerp(K.ink, 0.65)),
				}),
			}),
		}),
		Wash = e("Frame", { Size = scale(1, 1), BackgroundColor3 = rgb(colors[2]), BorderSizePixel = 0, ZIndex = 2 }, {
			Round = K.corner(10),
			Gradient = e("UIGradient", { Rotation = 13, Transparency = sweepAlpha }),
		}),
		Studs = e("ImageLabel", {
			Size = scale(1, 1),
			BackgroundTransparency = 1,
			Image = K.studs,
			ImageTransparency = 0.88,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(26, 26),
			ZIndex = 3,
		}, { Round = K.corner(10) }),
		Border = e(
			"Frame",
			{ Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), BackgroundTransparency = 1, ZIndex = 4 },
			{
				Corner = K.corner(8),
				Edge = e("UIStroke", { Thickness = 2, Color = white }, {
					RimLight = e(
						"UIGradient",
						{
							Rotation = 17,
							Color = ColorSequence.new({
								ColorSequenceKeypoint.new(0, rgb(colors[1])),
								ColorSequenceKeypoint.new(0.3, rgb(colors[3])),
								ColorSequenceKeypoint.new(0.5, white),
								ColorSequenceKeypoint.new(0.64, rgb(colors[2])),
								ColorSequenceKeypoint.new(1, rgb(colors[1])),
							}),
						}
					),
				}),
			}
		),
		Sparks = if p.kind ~= "Ladder"
			then e("ImageLabel", {
				AnchorPoint = center,
				Position = scale(0.16, 0.49),
				Size = scale(0.42, 1.22),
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
			Position = scale(if p.kind == "Ladder" then 0.52 else 0.18, 0.55),
			Size = scale(if p.kind == "Ladder" then 1.3 else 0.65, 1.35),
			BackgroundTransparency = 1,
			Image = Art.Fan,
			ImageColor3 = rgb(colors[2]),
			ImageTransparency = 0.4,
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
		local light = face.Reflection.Beam
		return animate(face, function(now, _, quiet)
			light.Offset = Vector2.new(if quiet then 0.2 else ((now / 3.6) % 1) * 2 - 1, 0)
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
		local hover = 0
		return animate(hit, function(now, age, quiet)
			local hot = hovered.current or focused.current
			hover = if quiet then 0 else hover + ((if hot then 1 else 0) - hover) * 0.23
			local intro = if quiet then 0 else (1 - math.min(1, age / 0.45)) ^ 2
			local wave = if quiet then 0 else math.sin(now * 1.42 + p.phase)
			mount.Position = UDim2.new(0.5, 0, 0.5, 3.2 * intro - 4 * hover)
			mount.Rotation = wave * 1.65 + 3.2 * intro - 3 * hover
			-- A corner jewel catches the light once each sweep.
			local cycle = if quiet then 0.21 else (now / 3.5 + p.phase * 0.21) % 1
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

return Lighting
