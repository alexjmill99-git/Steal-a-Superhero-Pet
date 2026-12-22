-- Sealed packs only. The rank follows the catalogue, independent of the rolled cards.
-- UE 5.8.4 /Game/WrapperAuras/NS_<key>, SealLight. 4x4 cells, 496x648 over 320x472.
local Run = game:GetService("RunService")
local React = require(game.ReplicatedStorage.Packages.React)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Foil = require(script.Parent.DispatchFoil)
local Aura = {}
local styles = {
	-- Apprentice shares Field's Niagara take, tinted to its copper crimp.
	Apprentice = { seal = "rbxassetid://133762349606334", tint = Color3.fromHex("FFA36D") },
	Relay = { seal = "rbxassetid://98128770755237", sheet = "rbxassetid://74360120504744", period = 3 },
	Field = { seal = "rbxassetid://98070178736542", sheet = "rbxassetid://94597117015926", period = 2.5 },
	Warden = { seal = "rbxassetid://80960042812079", sheet = "rbxassetid://115222679172969", period = 2.3 },
	Horizon = { seal = "rbxassetid://102953488899195", sheet = "rbxassetid://105082319498166", period = 2.1 },
	Meridian = { seal = "rbxassetid://88698420826186", sheet = "rbxassetid://125824171950453", period = 3.15 },
	Zenith = { seal = "rbxassetid://127613414784555", sheet = "rbxassetid://76913869560544", period = 1.8 },
	Nightwatch = { seal = "rbxassetid://113010213155836", sheet = "rbxassetid://137981456607761", period = 1.65 },
	Orbit = { seal = "rbxassetid://119610430282530", sheet = "rbxassetid://92464521982641", period = 3.2 },
	Crown = { seal = "rbxassetid://129161933796087", sheet = "rbxassetid://140319330976169", period = 2.8 },
}
styles.Apprentice.sheet = styles.Field.sheet
styles.Apprentice.period = styles.Field.period

-- Match the wrapper die in tools/niagara/wrapper_art.cjs. A print and its
-- crimp are separate downloads, including when the print is already cached.
local metals = {
	Apprentice = "CE7638", Relay = "BDD3F6", Field = "FFBB10", Warden = "00DFFF",
	Horizon = "BD42FF", Meridian = "FF73CE", Zenith = "FF5905", Nightwatch = "9427FF",
	Orbit = "009AFF", Crown = "FFBB0D",
}
local unit = UDim2.fromScale
local white = Color3.new(1, 1, 1)
local ink = Color3.fromHex("101426")
Aura.teeth = 18

-- Only the small top strips need warming. Keep the large animated sheets
-- demand-loaded, and never block a pack interaction on the network.
if Run:IsClient() then
	task.defer(function()
		local strips = {}
		for _, style in styles do
			local strip = Instance.new("ImageLabel")
			strip.Image = style.seal
			table.insert(strips, strip)
		end
		local provider = game:GetService("ContentProvider")
		pcall(provider.PreloadAsync, provider, strips)
		for _, strip in strips do
			strip:Destroy()
		end
	end)
end

-- Native foil stays readable even when *no* image can load. In the low
-- memory opening each physical panel carries one tooth of the same strip.
function Aura.reserve(parent, key, tooth)
	local tone = Color3.fromHex(metals[key] or "FFBB10")
	local low, high = tone:Lerp(ink, 0.57), tone:Lerp(white, 0.45)
	local function panel(name, x, y, w, h, color, z, angle)
		local part = Instance.new("Frame")
		part.Name = name
		part.AnchorPoint = Vector2.new(0.5, 0.5)
		part.Position = unit(x, y)
		part.Size = unit(w, h)
		part.Rotation = angle or 0
		part.BackgroundColor3 = color
		part.BorderSizePixel = 0
		part.ZIndex = z
		return part
	end
	local strip = panel("Crimp", 0.5, 0.5, 1, 1, white, 1)
	strip.BackgroundTransparency = 1
	local count = Aura.teeth
	for i = tooth or 1, tooth or count do
		local x = (i - 0.5) / count
		local shine = 0.23 + 0.18 * math.cos(8 * math.pi * x)
		panel("Tooth", x, 0.182, 0.708 / count, 0.21, tone:Lerp(white, shine), 1, 45).Parent = strip
	end
	local band = panel("Ribs", 0.5, 0.568, 1, 0.78, white, 2)
	local ribs = Instance.new("UIGradient")
	ribs.Rotation = 90
	local stops = { ColorSequenceKeypoint.new(0, tone) }
	for i = 0, 3 do
		table.insert(stops, ColorSequenceKeypoint.new(0.045 + i * 0.234, high))
		table.insert(stops, ColorSequenceKeypoint.new(0.137 + i * 0.234, low))
		table.insert(stops, ColorSequenceKeypoint.new(0.212 + i * 0.234, tone))
	end
	table.insert(stops, ColorSequenceKeypoint.new(1, low))
	ribs.Color = ColorSequence.new(stops)
	ribs.Parent = band
	band.Parent = strip
	-- Pick out the same four bright folds as the foil at the pack's foot.
	local gleam = panel("Highlights", 0.5, 0.568, 1, 0.78, white, 3)
	local gradient = Instance.new("UIGradient")
	local glints = { NumberSequenceKeypoint.new(0, 1) }
	for _, x in { 0.15, 0.29, 0.62, 0.87 } do
		table.insert(glints, NumberSequenceKeypoint.new(x - 0.066, 1))
		table.insert(glints, NumberSequenceKeypoint.new(x, 0.54))
		table.insert(glints, NumberSequenceKeypoint.new(x + 0.066, 1))
	end
	table.insert(glints, NumberSequenceKeypoint.new(1, 1))
	gradient.Transparency = NumberSequence.new(glints)
	gradient.Parent = gleam
	gleam.Parent = strip
	if metals[key] and (not tooth or math.abs(tooth - (count + 1) / 2) < 2) then
		local badge = panel("Badge", 0.5, 0.54, 0.126, 0.49, ink, 4)
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.33, 0)
		round.Parent = badge
		badge.Parent = strip
		for _, side in { -1, 1 } do
			local eye = panel("Mask", 0.5 + 0.021 * side, 0.52, 0.042, 0.165, tone, 5, -18 * side)
			round:Clone().Parent = eye
			eye.Parent = strip
		end
	end
	strip.Parent = parent
	return strip
end

function Aura.seal(key)
	local s = styles[key]
	return if s then s.seal else Foil.seal
end

function Aura.sheet(key)
	local s = styles[key]
	return s and s.sheet
end

function Aura.period(key)
	local s = styles[key]
	return s and s.period
end

function Aura.tint(key)
	return styles[key].tint or white
end

local offsets = {}
for n = 0, 15 do
	offsets[n] = Vector2.new(n % 4 * 256, math.floor(n / 4) * 256)
end

-- The opening supplies its own clock and opacity, including a partial drag back to rest.
function Aura.mount(parent, key, z)
	local s = styles[key]
	if not s or not s.sheet then
		return nil
	end
	local a = Instance.new("ImageLabel")
	a.Name = "SeamLight"
	a.AnchorPoint = Vector2.new(0.5, 0.5)
	a.Position = UDim2.fromScale(0.5, 0.5)
	a.Size = UDim2.fromScale(496 / 320, 648 / 472)
	a.BackgroundTransparency = 1
	a.Image = s.sheet
	a.ImageColor3 = Aura.tint(key)
	a.ImageRectSize = Vector2.new(256, 256)
	a.ImageTransparency = 1
	a.ZIndex = z
	local b = a:Clone()
	b.Name = "NextLight"
	b.ZIndex = z + 1
	a.Parent = parent
	b.Parent = parent
	local last
	local function paint(now, strength, reduced)
		local f = if reduced then 5 else now % s.period / s.period * 16
		local cell = math.floor(f)
		if cell ~= last then
			a.ImageRectOffset = offsets[cell]
			b.ImageRectOffset = offsets[(cell + 1) % 16]
			last = cell
		end
		local mix = f - cell
		local opacity = strength * (if reduced then 0.62 elseif key == "Apprentice" then 0.82 else 1)
		a.ImageTransparency = 1 - opacity * (1 - mix)
		b.ImageTransparency = 1 - opacity * mix
	end
	return paint, a, b
end

local playing = {}
local driver
local function step()
	local now = os.clock()
	local reduced = Settings.Reduced() or Settings.ReduceFlashes() or Settings.Quality() == 1
	for a, entry in playing do
		if not a.Parent then
			playing[a] = nil
			continue
		end
		local scroll = entry.scroll
		if scroll then
			local y = a.AbsolutePosition.Y - scroll.AbsolutePosition.Y
			if y > scroll.AbsoluteSize.Y or y < -a.AbsoluteSize.Y then
				continue
			end
		end
		if not reduced or not entry.still then
			entry.paint(now, 1, reduced)
			entry.still = reduced
		end
	end
	if not next(playing) then
		driver:Disconnect()
		driver = nil
	end
end

function Aura.watch(parent, key, z)
	local paint, a, b = Aura.mount(parent, key, z)
	if not paint then
		return nil
	end
	playing[a] = { paint = paint, scroll = parent:FindFirstAncestorWhichIsA("ScrollingFrame") }
	driver = driver or Run.Heartbeat:Connect(step)
	return function()
		playing[a] = nil
		a:Destroy()
		b:Destroy()
	end
end

function Aura.Layer(p)
	local ref = React.useRef(nil)
	React.useLayoutEffect(function()
		if ref.current then
			return Aura.watch(ref.current, p.pack, p.z)
		end
		return nil
	end, { p.pack, p.z })
	if not Aura.sheet(p.pack) then
		return nil
	end
	return React.createElement("Frame", {
		ref = ref,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = p.z,
	})
end

return Aura
