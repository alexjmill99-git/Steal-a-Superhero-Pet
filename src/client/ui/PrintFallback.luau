-- Keep the printed object legible while Roblox resolves its image.
local React = require(game.ReplicatedStorage.Packages.React)
local RunService = game:GetService("RunService")
local Textures = require(script.Parent.PackTextures)
local Foil = require(script.Parent.DispatchFoil)
local Aura = require(script.Parent.PackAura)
local e = React.createElement
local unit = UDim2.fromScale
local white = Color3.new(1, 1, 1)
local ink = Color3.fromHex("253044")
local gold = Color3.fromHex("E1AC52")
local Print = {}

-- IsLoaded can change without a property signal. Share one periodic check among
-- pending prints and disconnect as soon as the last print loads or unmounts.
local pending = {}
local connection
local function stopIfIdle()
	if connection and next(pending) == nil then
		connection:Disconnect()
		connection = nil
	end
end

local function watch(image, uri, setLoaded)
	local function ready()
		return image.Image == uri and image.IsLoaded
	end
	if uri == "" then
		setLoaded(false)
		return nil
	end
	if ready() then
		setLoaded(uri)
		return nil
	end
	setLoaded(false)
	pending[image] = function()
		if ready() then
			pending[image] = nil
			setLoaded(uri)
		end
	end
	if not connection then
		local elapsed = 0
		connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.15 then
				elapsed = 0
				for _, check in pending do
					check()
				end
				stopIfIdle()
			end
		end)
	end
	return function()
		pending[image] = nil
		stopIfIdle()
	end
end

function Print.Image(p)
	local ref = React.useRef(nil)
	local loaded, setLoaded = React.useState(false)
	React.useLayoutEffect(function()
		return watch(ref.current, p.imageProps.Image, setLoaded)
	end, { p.imageProps.Image })
	local props = table.clone(p.imageProps)
	props.ref = ref
	local children = table.clone(p.children or {})
	if loaded ~= props.Image then
		if p.fades then
			-- The tear changes the native image's opacity directly frame by frame.
			props[React.Change.ImageTransparency] = function(image)
				local reserve = image:FindFirstChild("Fallback")
				if reserve then
					reserve.GroupTransparency = image.ImageTransparency
				end
			end
		end
		children.Fallback = e(if p.fades then "CanvasGroup" else "Frame", {
			Size = unit(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1,
			GroupTransparency = if p.fades and ref.current then ref.current.ImageTransparency else nil,
		}, p.fallback)
	end
	return e("ImageLabel", props, children)
end

local function foilEdge()
	return e("UIGradient", { Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, gold),
		ColorSequenceKeypoint.new(0.22, white),
		ColorSequenceKeypoint.new(0.45, gold),
		ColorSequenceKeypoint.new(0.75, Color3.fromHex("86622D")),
		ColorSequenceKeypoint.new(1, gold),
	}) })
end

local pigments = {
	Apprentice = "CE751E", Relay = "1A96B8", Field = "8AB835", Warden = "4A799B",
	Horizon = "358CB8", Meridian = "399189", Zenith = "24969B", Nightwatch = "64528E",
	Orbit = "C66942", Crown = "D39C44", ["Three Tempests"] = "239880",
	["Bell Tower Court"] = "B26C29", ["Polar Soundings"] = "4494AE", ["Sunfoil Guild"] = "CD9333",
	Weatherfront = "62889C", Tideglass = "AA6398", ["Canopy Signal"] = "369678",
	["Night Sky"] = "7257A6", ["Crown Vault"] = "789D38", Mystery = "AC617D", Yard = "49917A", Guardian = "78669A",
}

function Print.Body(p)
	local key = p.pack or "Mystery"
	local image, offset, rect = Textures.wrapper(key)
	local previous, oldOffset, oldRect = Textures.previousWrapper(key)
	local pigment = Color3.fromHex(pigments[key] or pigments.Mystery)
	-- The ink, stamped title and crimp need no downloadable assets. The registered
	-- older illustration covers them as soon as its own smaller atlas is available.
	local fallback = {
		Ink = e("Frame", { Position = unit(0.01, 0.115), Size = unit(0.98, 0.87),
			BorderSizePixel = 0, BackgroundColor3 = white, ZIndex = 1 }, {
			Wash = e("UIGradient", { Rotation = 62, Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, ink), ColorSequenceKeypoint.new(0.33, pigment),
				ColorSequenceKeypoint.new(0.68, pigment:Lerp(ink, 0.48)), ColorSequenceKeypoint.new(1, ink),
			}) }),
			Stamp = e("TextLabel", { Position = unit(0.07, 0.32), Size = unit(0.86, 0.38),
				BackgroundTransparency = 1, Text = key, Font = Enum.Font.GothamBlack,
				TextScaled = true, TextWrapped = true, TextColor3 = white, TextStrokeTransparency = 0.13,
				TextStrokeColor3 = ink, ZIndex = 2 }),
			Crimp = e("Frame", { Position = unit(0, 0.94), Size = unit(1, 0.06),
				BackgroundColor3 = white, BorderSizePixel = 0 }, { Foil = foilEdge() }),
		}),
		Previous = e("ImageLabel", { Size = unit(1, 1), BackgroundTransparency = 1, Image = previous,
			ImageRectOffset = oldOffset, ImageRectSize = oldRect, ZIndex = 3 }),
	}
	return e(Print.Image, { imageProps = { Size = unit(1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, Image = image, ImageRectOffset = offset, ImageRectSize = rect, ZIndex = p.z },
		fallback = fallback, fades = p.fades })
end

-- Only mount the native die while the real seal is unavailable. It lives
-- inside the existing fade group so it also leaves with a classic peel.
local function ReserveSeal(p)
	local ref = React.useRef(nil)
	React.useLayoutEffect(function()
		local strip = Aura.reserve(ref.current, p.pack)
		return function()
			strip:Destroy()
		end
	end, { p.pack })
	return e("Frame", { ref = ref, Size = unit(1, 1), BackgroundTransparency = 1 })
end

function Print.Seal(p)
	return e(Print.Image, { imageProps = { Size = unit(1, Foil.sealHeight), BackgroundTransparency = 1,
		BorderSizePixel = 0, Image = Aura.seal(p.pack), ZIndex = p.z }, fades = p.fades, fallback = {
		Reserve = e(ReserveSeal, { pack = p.pack }),
	} })
end

return Print
