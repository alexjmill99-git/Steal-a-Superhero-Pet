-- Presentation of a committed server receipt. The binder owns purchases, reward
-- state, navigation and the follow-up request. Each mount owns just one shot.
local ui = script.Parent
local RS = game:GetService("ReplicatedStorage")
local View = require(ui.PackOpeningView)
local Hands = require(ui.PackHands)
local Focus = require(ui.PackOpeningFocus)
local C, V, U, H = CFrame.new, Vector3.new, UDim2.fromScale, Color3.fromHex
local sin, pi = math.sin, math.pi
local A = View.A
local pose = View.pose
local sat = View.sat
local ramp = View.ramp
local E = View.E
local arc = View.arc
local off = View.off
local make = View.make
local optical = View.optical
local lensFrame = View.lensFrame
local part = View.part
local surface = View.surface
local label = View.label
local foilMesh = View.foilMesh
local crinkle = View.crinkle
local dusk = View.dusk
local lipY = View.lipY
local splitX = View.splitX
local foilPoint = View.foilPoint
local crimp = View.crimp
local foldedPanels = View.foldedPanels
local zipper = View.zipper

local Run = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local light = game:GetService("Lighting")
local Players = game:GetService("Players")
local renderer = require(RS.Packages.ReactRoblox)
local Holo = require(ui.PetHolo)
local Textures = require(ui.PackTextures)
local Aura = require(ui.PackAura)
local Cards = require(ui.PackOpeningCards)
local Art = require(ui.PackOpeningArt)
local Settings = require(ui.Parent.feedback.Settings)
local Bus = require(ui.Parent.feedback.Sound)
local sequence = Cards.sequence
local Opening = {}
local Sounds = require(RS.Shared.SoundAssets)

-- Fetch the gloves as the HUD loads and keep one pair between shots.
local readyRig, building, disposed
local missing
local function warmHands()
	if readyRig or building or disposed then
		return
	end
	building = true
	for attempt = 1, 3 do
		local ok, pair, reason = pcall(Hands.build)
		if ok and pair then
			if disposed then
				pair.model:Destroy()
			else
				readyRig = pair
			end
			break
		end
		missing = if ok then reason else "Error"
		if disposed then
			break
		elseif attempt == 3 then
			warn("Could not prepare pack gloves", if ok then reason else pair)
		else
			task.wait(attempt)
		end
	end
	building = false
end
task.defer(warmHands)

-- Tells the server once per session whether an opening had its hands.
local told = {}
local function report(signal)
	local net = RS:FindFirstChild("EchowingNet")
	local remote = net and net:FindFirstChild("TripVisibility")
	if remote and not told[signal] then
		told[signal] = true
		remote:FireServer(signal)
	end
end

script.Destroying:Once(function()
	disposed = true
	if readyRig then
		readyRig.model:Destroy()
		readyRig = nil
	end
end)

local function run(handle, options)
	local pl = Players.LocalPlayer
	local gui = pl.PlayerGui
	local cam = assert(workspace.CurrentCamera, "No camera")
	local char = assert(pl.Character, "No character")
	local root = assert(char:FindFirstChild("HumanoidRootPart"), "No body")
	local draws = Cards.order(options.draws, options.pack)
	local total = #draws
	assert(total > 0, "Empty receipt")
	local wrapper = options.pack
	local quantity = math.clamp(math.floor(tonumber(options.quantity) or 1), 1, total)
	local calls = options.calls or {}
	local active, macro = true, false
	local reduced = Settings.Reduced() or Settings.ReduceFlashes() or Settings.Quality() == 1
	local ids, names, hues = {}, {}, {}
	for i, row in draws do
		ids[i], names[i], hues[i] = row.id, row.name, row.tint
	end
	local royal = ids[total] == "S37"
	local pageSize = if total > 4 and total % 3 == 0 and total % 4 ~= 0 then 3 else math.min(4, total)
	local pages = math.ceil(total / pageSize)
	local page = pages
	local first, last = (page - 1) * pageSize + 1, total
	local function midpoint()
		return (first + last) * 0.5
	end
	local function visibleCount()
		return last - first + 1
	end
	local function traySlot(i)
		return i - math.max(0, total - 4)
	end
	local nextSelected = false
	local entered = false
	local orig = cam.CFrame
	local originalFov = cam.FieldOfView
	local originalType = cam.CameraType
	local originalFocus = cam.Focus
	local clock = light.ClockTime
	local screen = make("ScreenGui", gui, {
		Name = "PackOpening",
		DisplayOrder = 5000,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
	})
	make("TextButton", screen, {
		Name = "CatchInput",
		Selectable = false,
		Text = "",
		Modal = true,
		Size = U(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Active = true,
		ZIndex = 1,
	})

	handle.screen = screen
	if handle.closed then
		screen:Destroy()
		return
	end
	screen:SetAttribute("Total", total)
	screen:SetAttribute("PackCount", quantity)
	screen:SetAttribute("Page", page)
	screen:SetAttribute("Pages", pages)
	local library = {}
	local audio = {}
	local announced = {}
	local duck, speaker
	local function bindAudio(key, uri)
		local s = make("Sound", screen, { Name = key .. "Audio", SoundGroup = Bus.Group("UI"), SoundId = uri })
		library[key] = s
		table.insert(audio, s)
	end
	for _, cue in
		{
			"PackRip",
			"PackArrival",
			"PackPeel",
			"PackReceipt",
			"Collect",
			"PackDrumroll",
			"PackRibbon",
			"PackMouthLight",
			"PackEject",
			"PackWrapperDrop",
			"CardFlipCommon",
			"OfferFlip",
			"CardDeal",
			"CardFlipRare",
			"CardNewTag",
			"LegendaryFlip",
			"LegendaryTell",
			"MythicFlip",
		}
	do
		if Sounds[cue] then
			bindAudio(cue, Sounds[cue])
		end
	end
	for _, draw in draws do
		if calls[draw.rarity] and not library[draw.rarity] then
			bindAudio(draw.rarity, calls[draw.rarity])
		end
	end
	if table.find(ids, "S37") or table.find(ids, "S41") or table.find(ids, "S47") then
		for _, cue in
			{
				"PaletteFireExtra",
				"PaletteCosmicRelease",
				"PaletteGoldExtra",
				"PaletteEarthImpactTail",
				"PaletteGoldImpactTail",
			}
		do
			bindAudio(cue, Sounds[cue])
		end
	end
	bindAudio("Crown", "rbxassetid://85630773852114")
	bindAudio("Gilt", "rbxassetid://99402852114617")
	bindAudio("Clack", "rbxassetid://111710728997323")
	bindAudio("BagSnap", "rbxassetid://115359313213148")
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(audio)
		end)
	end)
	local function play(cue, pitch, vol)
		local s = library[cue]
		if not s then
			return
		end
		s.Volume = vol or 0.44
		s.PlaybackSpeed = pitch or 1
		s.TimePosition = 0
		s:Play()
		return s
	end
	local function soundCard(row)
		local rank = row.rank
		if rank <= 4 then
			play("Gilt", ({ 0.75, 1, 1.26, 1.5 })[rank], 0.25 + rank * 0.043)
			if rank >= 3 then
				play("CardFlipRare", if rank == 4 then 1.12 else 1, if rank == 4 then 0.42 else 0.58)
			end
		else
			play("Crown", 1, 0.32)
			play(if rank >= 6 then "MythicFlip" else "LegendaryFlip", 1, 0.36)
		end
		if not row.wrapper and calls[row.rarity] then
			if speaker then
				speaker:Stop()
			end
			if not duck then
				duck = Bus.HoldDuck("Music", 0.42, 0.054)
			end
			speaker = play(row.rarity, 1, if rank == 4 then 1.04 elseif rank == 5 then 1.12 else 1.18)
			announced[row.rarity] = true
			screen:SetAttribute("Call", row.rarity)
			screen:SetAttribute("CallReady", speaker.IsLoaded)
		end
	end
	screen:SetAttribute("Wrapper", wrapper)
	screen:SetAttribute("Reduced", reduced)
	local world = make("Model", workspace, { Name = "Pack opening • first person" })
	local pair

	handle.world = world
	local shades = {}
	for i, r in { { 0, 0.171 }, { 180, 0.171 }, { 90, 0.182 }, { 270, 0.182 } } do
		local horizontal = i < 3
		local mask = make("Frame", screen, {
			Name = "Vignette",
			BorderSizePixel = 0,
			BackgroundColor3 = H("100A25"),
			BackgroundTransparency = 1,
			Size = if horizontal then U(r[2], 1) else U(1, r[2]),
			Position = U(if i == 2 then 1 - r[2] else 0, if i == 4 then 1 - r[2] else 0),
			ZIndex = 2,
		})
		make("UIGradient", mask, {
			Rotation = r[1],
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.46, 0.742),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
		table.insert(shades, mask)
	end
	local lights = {}
	for j, color in { "FFEDDF", "FFAF60", "81BEFF" } do
		local p = part(world, V(0.05, 0.05, 0.05), color)
		p.Transparency = 1
		make("PointLight", p, {
			Color = H(color),
			Brightness = if j == 1 then 1.35 else 5.77,
			Range = (if j == 1 then 8.6 else 5.46) * optical,
		})
		lights[j] = p
	end
	local accent = part(world, V(0.05, 0.05, 0.05), "FFCD92")
	accent.Transparency = 1
	local warmKey = make("PointLight", accent, { Color = H("FFC690"), Range = 3.011 * optical, Brightness = 0 })

	local dof = make(
		"DepthOfFieldEffect",
		cam,
		{ FocusDistance = 4.42, InFocusRadius = 1.916, NearIntensity = 0, FarIntensity = 0 }
	)
	local transitionBlur = make("BlurEffect", cam, { Size = 0 })
	-- Pull focus as the menu clears, including the frames spent assembling
	-- the hands. The camera takes over from this exact blur strength.
	local rackSize = 13.69
	local leadIn = game:GetService("TweenService"):Create(
		transitionBlur,
		TweenInfo.new(0.38, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Size = rackSize * 0.56 }
	)
	leadIn:Play()
	local tint = make("ColorCorrectionEffect", cam, { TintColor = H("FFFFFF") })
	local bloom = make("BloomEffect", cam, { Threshold = 1.3, Size = 26, Intensity = 0 })
	local focusScene = Focus.new()
	local connections, roots = {}, {}
	local function on(sig, cb)
		table.insert(connections, sig:Connect(cb))
	end
	local function mount(parent, el)
		local frame = make(
			"Frame",
			parent,
			{ Name = "Printed face", Size = U(1, 1), BackgroundTransparency = 1, ZIndex = 3 }
		)
		-- Match the larger foil die on all full-bleed layers of the shared print.
		on(frame.DescendantAdded, function(node)
			local layer = node.Parent
			if node:IsA("UICorner") and layer and layer:IsA("GuiObject") and layer.Size == U(1, 1) then
				node.CornerRadius = UDim.new(0, 32)
			end
		end)
		local r = renderer.createRoot(frame)
		table.insert(roots, r)
		if el then
			r:render(el)
		end
		return r
	end

	local function close(mode)
		if not active then
			return
		end
		active = false
		handle.closed = true
		handle.stop = nil
		handle.back = nil
		if entered then
			Run:UnbindFromRenderStep("PackOpeningShot")
		end
		if duck then
			duck(0.3)
			duck = nil
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		game.ContextActionService:UnbindAction("PackOpeningHold")
		focusScene:restore()
		if entered then
			if cam.Parent then
				cam.FieldOfView = originalFov
				cam.CFrame = orig
				cam.Focus = originalFocus
				cam.CameraType = originalType
			end
			light.ClockTime = clock
		end
		leadIn:Cancel()
		for _, effect in { dof, transitionBlur, tint, bloom } do
			effect:Destroy()
		end
		for _, r in roots do
			local ok, err = pcall(function()
				r:unmount()
			end)
			if not ok then
				warn("Card unmount", err)
			end
		end
		screen:Destroy()
		if pair and not readyRig and not disposed and mode ~= "fallback" then
			pair.model.Parent = nil
			for _, piece in pair.model:GetChildren() do
				piece.CFrame = off
			end
			readyRig = pair
		elseif pair then
			pair.model:Destroy()
		end
		world:Destroy()
		View.release(world)
		handle.screen, handle.world = nil, nil
		if mode ~= "cancel" then
			task.defer(options.done, mode or "dismiss", nextSelected)
			if mode == "collect" and options.evolutionFocus then
				-- Transfer the lens in this render tick, before the deferred receipt render.
				options.evolutionFocus()
			end
		end
	end
	handle.stop = close
	on(pl.CharacterRemoving, function()
		close("interrupt")
	end)
	on(script.Destroying, function()
		close("cancel")
	end)
	on(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
		if workspace.CurrentCamera ~= cam then
			close()
		end
	end)
	game.ContextActionService:BindActionAtPriority("PackOpeningHold", function()
		return Enum.ContextActionResult.Sink
	end, false, 5000, unpack(Enum.PlayerActions:GetEnumItems()))
	focusScene:begin(pl, char, world, screen, {
		[dof] = true,
		[transitionBlur] = true,
		[tint] = true,
		[bloom] = true,
	}, on)
	-- Keep a UI texture reference for each distinct print until the shot ends.
	-- Bare IDs don't reliably warm SurfaceGui art for skipped multi-pack pages.
	local function preloadImages(paths)
		local targets = {}
		for _, path in paths do
			if type(path) == "string" and path ~= "" then
				local image = make("ImageLabel", screen, {
					Name = "Texture preload",
					Visible = false,
					Image = path,
					Size = U(0, 0),
				})
				table.insert(targets, image)
			end
		end
		if #targets > 0 then
			task.spawn(function()
				pcall(function()
					game:GetService("ContentProvider"):PreloadAsync(targets)
				end)
			end)
		end
	end
	local uri, ofs = Textures.wrapper(wrapper)
	local prints = { Cards.Foil.crest, uri, Aura.seal(wrapper), "rbxassetid://91993034910871" }
	if Aura.sheet(wrapper) then
		table.insert(prints, Aura.sheet(wrapper))
	end
	local seenPrint = {}
	for _, row in draws do
		local style = Cards.Foil.styles[row.rarity]
		if style and not seenPrint[style.texture] then
			seenPrint[style.texture] = true
			table.insert(prints, style.texture)
		end
		local path = if row.wrapper then Textures.wrapper(row.wrapper) else Holo.front(row.id, true)
		if path and not seenPrint[path] then
			seenPrint[path] = true
			table.insert(prints, path)
		end
	end
	preloadImages(prints)
	while building and active do
		Run.Heartbeat:Wait()
	end
	if not active then
		return
	end
	if not readyRig then
		-- Allow a slow download a moment. The close-up view covers a longer one.
		task.spawn(warmHands)
		local limit = os.clock() + 1.5
		while active and building and not readyRig and os.clock() < limit do
			Run.Heartbeat:Wait()
		end
	end
	if not active then
		return
	end
	pair, readyRig = readyRig, nil
	if pair then
		pair.model.Parent = world
	end
	local sky, haze = pcall(dusk, world)
	if not active then
		return
	end
	if not sky then
		haze = part(world, V(32, 20, 0.01), "251637", Enum.Material.Neon)
	end
	local hazeSize = haze.Size
	local function skipHand() end
	macro = pair == nil
	local L, R = if pair then pair.left else skipHand, if pair then pair.right else skipHand
	screen:SetAttribute("Style", if macro then "Macro" else "Gloves")
	report(if pair then "HandsShown" else "HandsMissing" .. (missing or "Slow"))
	local pocket = if pair and not reduced then pair.pocket else nil
	screen:SetAttribute("Jacket", pocket ~= nil)

	if not active then
		return
	end
	local deckRender, preparePage = Cards.deck(world, screen, draws, reduced, mount)
	if not active then
		return
	end
	local body = part(world, V(1.93, 2.58, 0.061), "BC4B22")
	body.Transparency = 1
	local paper = surface(body, Enum.NormalId.Back, 504, 658)
	local hasFoil, pouch = pcall(foilMesh, world, uri, ofs)
	if not active then
		return
	end
	screen:SetAttribute("FoilMesh", hasFoil)
	if not hasFoil then
		warn(pouch)
		make("ImageLabel", paper, {
			BackgroundTransparency = 1,
			Image = uri,
			ImageRectSize = Vector2.new(504, 658),
			ImageRectOffset = ofs + Vector2.new(0, 86),
			Size = U(1, 1),
		})
	end
	local shine
	if hasFoil then
		local ok, fn = pcall(crinkle, pouch, world)
		if not active then
			return
		end
		if ok then
			shine = fn
		else
			warn(fn)
		end
	end
	screen:SetAttribute("Gloss", shine ~= nil)
	-- A mesh allocation can succeed while its texture is still missing.
	-- The articulated panels carry a native crimp until their images arrive.
	local seal = Aura.seal(wrapper)
	local sealStatus, seam = false, nil
	if seal ~= "" and game:GetService("ContentProvider"):GetAssetFetchStatus(seal) == Enum.AssetFetchStatus.Success then
		sealStatus, seam = pcall(crimp, world, seal)
	end
	if not active then
		return
	end
	if not sealStatus then
		if seam then
			warn(seam)
		end
		seam = foldedPanels(world, seal, wrapper)
	end
	-- Match the projected dimensions of the print at its six-stud rest depth.
	local glowPlane, paintGlow
	if Aura.sheet(wrapper) then
		glowPlane = part(world, V(1.88, 2.82, 0.002), "FFFFFF")
		glowPlane.Name = "Wrapper light"
		glowPlane.Transparency = 1
		paintGlow = Aura.mount(surface(glowPlane, Enum.NormalId.Back, 504, 744), wrapper, 1)
	end
	local unzip = zipper(world, reduced)
	screen:SetAttribute("Crimp", sealStatus)
	local prompt = label(screen, "Drag to tear", 0.5, 0.066, 0.52, 0.062)
	-- Nothing in the gesture guide is shown while the mesh calls yield.
	prompt.Visible = false
	local count = label(screen, "", 0.13, 0.13, 0.078, 0.042)
	local hint = make("Frame", screen, {
		Name = "Swipe guide",
		Visible = false,
		Size = U(0.197, 0.038),
		Position = U(0.5, 0.129),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 11,
	})
	make("UIAspectRatioConstraint", hint, { AspectRatio = 6.1 })
	local function pip(parent, x, y, w, h, ink, z)
		local node = make("Frame", parent, {
			BackgroundColor3 = H(ink),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = U(x, y),
			Size = U(w, h),
			ZIndex = z,
		})
		make("UICorner", node, { CornerRadius = UDim.new(0.5, 0) })
		return node
	end
	local track = pip(hint, 0.5, 0.5, 0.853, 0.109, "8BDEFF", 12)
	make("UIStroke", track, { Color = H("091B40"), Thickness = 1.65, Transparency = 0.131 })
	local luminous = pip(hint, 0.5, 0.5, 0.45, 0.126, "FFFFFF", 13)
	local lightRamp =
		make("UIGradient", luminous, { Transparency = sequence({ { 0, 1 }, { 0.5, 0.653 }, { 1, 0 } }) })
	local pearl = pip(hint, 0.936, 0.5, 0.084, 0.516, "F8FFFF", 14)
	make("UIAspectRatioConstraint", pearl, { AspectRatio = 1 })
	make("UIStroke", pearl, { Color = H("052354"), Thickness = 2.13 })
	local halo = pip(hint, 0.936, 0.5, 0.109, 0.742, "FFFFFF", 13)
	make("UIAspectRatioConstraint", halo, { AspectRatio = 1 })
	local ring = make("UIStroke", halo, { Color = H("6EECFF"), Thickness = 2.27, Transparency = 0.21 })
	halo.BackgroundTransparency = 1
	local marks = {}
	for j = 1, 2 do
		for _, d in { -1, 1 } do
			local wing = pip(hint, 0.934, 0.5 + 0.103 * d, 0.064, 0.134, "BAF7FF", 14)
			make("UIStroke", wing, { Color = H("0B1C39"), Thickness = 1.51 })
			table.insert(marks, { node = wing, j = j, d = d })
		end
	end
	local function gesture(dir, age)
		local enter = if reduced then 1 else E(age, 0, 0.125)
		prompt.TextTransparency = 1 - enter
		prompt.UIStroke.Transparency = 1 - enter
		prompt.Position = U(0.5, 0.066 + 0.011 * (1 - enter))
		hint.Position = U(0.5, 0.129 + 0.011 * (1 - enter))
		local t = if reduced then 0.31 else (age * 0.876) % 1
		local travel = E(t, 0.141, 0.785)
		local slide = if dir > 0 then travel else 1 - travel
		local x = 0.116 + slide * 0.768
		local weight = 0.5 + 0.5 * sin(pi * travel)
		local length = 0.046 + 0.44 * travel
		luminous.Position = U(x - dir * 0.5 * length, 0.5)
		luminous.Size = U(length, 0.131)
		lightRamp.Rotation = if dir > 0 then 0 else 180
		pearl.Position = U(x, 0.5)
		halo.Position = pearl.Position
		halo.Size = U(0.111 + 0.045 * weight, 0.913)
		ring.Transparency = 0.14 + 0.46 * weight
		local alpha = if reduced then 0 else math.max(1 - enter, E(t, 0.792, 0.921) * (1 - E(t, 0.953, 1)))
		track.BackgroundTransparency = 1 - enter
		track.UIStroke.Transparency = 1 - 0.869 * enter
		pearl.BackgroundTransparency = alpha
		pearl.UIStroke.Transparency = alpha
		luminous.BackgroundTransparency = alpha
		ring.Transparency = math.max(alpha, ring.Transparency)
		local offset = 0.43 + 0.053 * travel
		for _, wing in marks do
			local p = wing.node
			p.Position = U(0.5 + dir * (offset + 0.059 * (2 - wing.j)), 0.5 + 0.104 * wing.d)
			p.Rotation = -dir * wing.d * 36
			p.BackgroundTransparency = 1 - enter * (if wing.j == 1 then 0.64 else 1)
			p.UIStroke.Transparency = 1 - enter
		end
	end
	local rarity = label(screen, "", 0.50, 0.938, 0.41, 0.056)
	local function title(node, i, progress, slot, x)
		local row = draws[i]
		-- Pet labels travel with the print, including during inspection.
		if not row.wrapper then
			node.Visible = false
			return
		end
		local ink = H(row.tint)
		local p = math.clamp(progress, 0, 1)
		node.Visible = p > 0.002
		node.Text = string.upper(row.name .. " pack")
		local hi = ink:Lerp(H("FFFFFF"), 0.79)
		local grad = node:FindFirstChildOfClass("UIGradient")
		if not grad then
			grad = make("UIGradient", node, {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, H("FFFFFF")),
					ColorSequenceKeypoint.new(0.33, hi),
					ColorSequenceKeypoint.new(0.53, ink:Lerp(H("FFFFFF"), 0.39)),
					ColorSequenceKeypoint.new(0.57, ink),
					ColorSequenceKeypoint.new(0.89, ink:Lerp(H("FFFFEE"), 0.52)),
					ColorSequenceKeypoint.new(1, ink),
				}),
			})
		end
		if node:GetAttribute("Tone") ~= row.rarity then
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, H("FFFFFF")),
				ColorSequenceKeypoint.new(0.33, hi),
				ColorSequenceKeypoint.new(0.53, ink:Lerp(H("FFFFFF"), 0.39)),
				ColorSequenceKeypoint.new(0.57, ink),
				ColorSequenceKeypoint.new(0.89, ink:Lerp(H("FFFFEE"), 0.62)),
				ColorSequenceKeypoint.new(1, ink),
			})
			node:SetAttribute("Tone", row.rarity)
		end
		node.TextTransparency = 1 - p
		local stroke = node:FindFirstChildOfClass("UIStroke")
		stroke.Transparency = 1 - p
		stroke.Thickness = if slot then 2.8 else 3.8
		node.TextColor3 = H("FFFFFF")
		node.Size = U(
			if slot then math.min(0.224, 0.875 / visibleCount()) else 0.53,
			(if slot then 0.046 else 0.064) * (0.88 + 0.12 * p + 0.21 * sin(pi * p))
		)
		node.Position = U(x or 0.5, (if slot then 0.763 else 0.933) + 0.018 * (1 - p))
	end
	local captions = {}

	for i = 1, pageSize do
		captions[i] = label(screen, "", 0.5, 0.77, 0.18, 0.04)
	end
	local inspectTip = label(screen, "Hold a card to inspect", 0.5, 0.055, 0.52, 0.038, "FFF1C9")
	inspectTip.Visible = false
	inspectTip.TextTransparency = 0.092
	inspectTip:FindFirstChildOfClass("UIStroke").Thickness = 2.67
	local collect = make("TextButton", screen, {
		Name = "Collect",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = H("2B811B"),
		Size = U(0.22, 0.097),
		Position = U(0.5, 0.892),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 13,
		Visible = false,
	})
	make("UISizeConstraint", collect, { MinSize = Vector2.new(133, 41) })
	make("UIAspectRatioConstraint", collect, { AspectRatio = 3.62 })
	make("UICorner", collect, { CornerRadius = UDim.new(0.43, 0) })
	make(
		"UIStroke",
		collect,
		{ Thickness = 3.36, Color = H("13222E"), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
	)
	local push = make("Frame", collect, {
		Name = "Enamel",
		Position = U(0.5, 0.43),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = U(1, 0.916),
		BackgroundColor3 = H("FFFFFF"),
		ZIndex = 14,
	})
	make("UICorner", push, { CornerRadius = UDim.new(0.438, 0) })
	make("UIStroke", push, { Color = H("ECFF83"), Thickness = 2.82 })
	make("UIGradient", push, {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, H("D4FF61")),
			ColorSequenceKeypoint.new(0.38, H("A9F132")),
			ColorSequenceKeypoint.new(0.445, H("9FEA23")),
			ColorSequenceKeypoint.new(0.911, H("52C510")),
			ColorSequenceKeypoint.new(1, H("65C61A")),
		}),
	})
	local txt = label(push, "Collect", 0.5, 0.486, 0.837, 0.792, "FFFFFF")
	txt.ZIndex = 15
	local buttonScale = make("UIScale", collect, { Scale = 0.95 })
	local buttonHover = 0

	-- The secondary controls stay outside the card and the pinch gesture.
	local function smallButton(name, text, x, y, w, color)
		local b = make("TextButton", screen, {
			Name = name,
			Text = "",
			Visible = false,
			AutoButtonColor = true,
			Selectable = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = U(x, y),
			Size = U(w, 0.068),
			BackgroundColor3 = H(color or "182643"),
			BackgroundTransparency = 0.08,
			ZIndex = 16,
		})
		make("UICorner", b, { CornerRadius = UDim.new(0.36, 0) })
		make("UIStroke", b, { Thickness = 2, Color = H("0C1124"), ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
		make("UIGradient", b, { Color = ColorSequence.new(H("FFFFFF"), H("BCBADF")), Rotation = 90 })
		make(
			"UISizeConstraint",
			b,
			{ MinSize = Vector2.new(if w < 0.15 then 87 else 108, 39), MaxSize = Vector2.new(274, 59) }
		)
		local caption = label(b, text, 0.5, 0.5, 0.91, 0.62)
		caption.Name = "Caption"
		caption.ZIndex = 17
		caption.UIStroke.Thickness = 1.78
		return b
	end
	local reveal = smallButton("RevealAll", "Reveal All", 0.135, 0.894, 0.16, "51419B")
	local batch = label(screen, "", 0.14, 0.805, 0.225, 0.034, "FFE8A1")
	batch.Name = "StackSize"
	batch.Visible = false
	batch.Text = if wrapper == "Mystery"
		then string.format("%d packs", quantity)
		else string.format("%d packs  •  %d cards", quantity, total)
	local meter = pip(screen, 0.5, 0.111, 0.219, 0.008, "151E46", 10)
	meter.Name = "StackProgress"
	meter.Visible = false
	make("UIStroke", meter, { Color = H("071229"), Thickness = 1.7 })
	local fill = pip(meter, 0, 0.5, 0, 1, "FFF8CF", 11)
	fill.AnchorPoint = Vector2.new(0, 0.5)
	make("UIGradient", fill, { Color = ColorSequence.new(H("F3A33D"), H("FFF9CF")) })
	count.Name = "CardCount"
	local progress = 0
	local another = smallButton(
		"OpenNext",
		"Open next  ·  " .. tostring(options.remaining or 0),
		0.654,
		0.886,
		0.25,
		"3470B5"
	)
	local previous = smallButton("PreviousPage", "‹  Prev", 0.145, 0.886, 0.122, "313762")
	local forwardPage = smallButton("NextPage", "Next  ›", 0.855, 0.886, 0.122, "313762")
	local chain = (options.remaining or 0) > 0 and options.next ~= nil and pages == 1
	local function over(button, point)
		if not button.Visible then
			return false
		end
		local a, b = button.AbsolutePosition, button.AbsoluteSize
		return point.X >= a.X and point.X <= a.X + b.X and point.Y >= a.Y and point.Y <= a.Y + b.Y
	end
	collect.Selectable = false
	local effects = Art.new(world, screen, draws, ids, hues, reduced)
	if total > 4 and active then
		-- Let the rig and initial print mounts finish before taking the
		-- camera for a large opening.
		Run.Heartbeat:Wait()
	end
	if not active then
		return
	end
	if not effects then
		close("interrupt")
		return
	end
	local line, bake, highlight, showPower = effects.line, effects.draw, effects.highlight, effects.power
	local foilGlitter = Art.glitter
	preloadImages(effects.assets)
	local phase, t, n = "Enter", 0, 0

	local hit, energy = {}, table.create(total, 0)
	local swapAt = nil
	local inspecting, returnAt, inspectAmount = nil, 0, 0
	local aim, look = Vector2.zero, Vector2.zero
	local function inside(point, box)
		return box ~= nil and math.abs(point.X - box[1]) <= box[3] and math.abs(point.Y - box[2]) <= box[4]
	end
	local queued, accelerate = false, false
	local skipped = false
	local pull, goal, drag, auto = 0, 0, nil, false
	local quick, accentBeat, interval = false, false, 0
	local autoAt = 0
	local thumb, dragIntent, fromDrag = 0, 0, 0
	local countTime, heroTime = 0, 0
	local snapAt, snapFrom, resumeAt = nil, 0, nil
	local function announceTier(k)
		local tier = draws[k].rarity
		return calls[tier] ~= nil and tier ~= draws[total].rarity and not announced[tier]
	end
	local function state(s)
		phase = s
		t = 0
		drag = nil
		heroTime = 0
		dragIntent = 0
		thumb = 0
		accelerate = false
		quick = s == "Flip" and auto and n + 1 < total
		accentBeat = false
		aim = Vector2.zero
		snapAt = nil
		resumeAt = nil
		if s == "Enter" or s == "Exit" then
			inspecting = nil
			returnAt = 0
			inspectAmount = 0
			queued = false
		end
		if s ~= "Flip" then
			effects.hide()
		end
		screen:SetAttribute("Phase", phase)
		if s == "Deal" then
			play("PackRip", 1.12)
			play("BagSnap", 1, 0.53)
		elseif s == "Choose" and n == 0 then
			play("CardDeal", 1.06)
		elseif s == "Flip" then
			-- Only the top print changes on each beat. Announce a new tier
			-- once and reserve the highest call for the full final performance.
			if quick then
				accentBeat = announceTier(n + 1)
				interval = if total <= 4
					then 0.761
					elseif total <= 10 then 0.478
					elseif total <= 20 then 0.346
					else 0.274
				if n == 0 then
					interval = math.max(interval, 0.535)
				elseif reduced then
					interval = math.max(interval, 0.416)
				end
				if accentBeat then
					interval = math.max(interval, if total <= 10 then 0.946 else 0.713)
					play("LegendaryTell", 1.1, 0.328)
				elseif n % 4 == 0 then
					play("CardDeal", 1.1 + math.min(n, 12) * 0.016, 0.23)
				elseif n % 2 == 1 then
					play("OfferFlip", 1.13 + (n % 5) * 0.047, 0.223)
				else
					play("CardFlipCommon", 1.02 + (n % 5) * 0.063, 0.263)
				end
				return
			end
			play("CardDeal", 1.09 + 0.06 * math.min(n, 4), 0.48)
			play("Clack", 1.06 + 0.04 * math.min(n, 4), 0.29)
			if draws[n + 1].rank >= 5 then
				play("LegendaryTell", 0.81, 0.68)
			elseif draws[n + 1].rank == 4 then
				play("LegendaryTell", 1.14, 0.45)
			elseif draws[n + 1].rank == 3 then
				play("PackRibbon", 1.13, 0.43)
			end
		elseif s == "Receipt" then
			play("PackReceipt")
		elseif s == "Exit" then
			play("Collect")
		end
	end
	local function press()
		if phase == "Sealed" then
			if goal < 0.15 and not snapAt then
				play("PackPeel", 0.98, 0.37)
			end
			if not snapAt then
				snapAt, snapFrom = t, goal
			end
		elseif phase == "Choose" then
			screen:SetAttribute("Next", names[n + 1])
			fromDrag = thumb
			state("Flip")
			t = 0.387 * fromDrag
			if t > 0.333 then
				play("CardFlipCommon", 0.86 + 0.05 * math.min(n, 4), 0.41)
			end
		elseif phase == "Flip" and not auto and n < total - 1 and t > 0.74 then
			queued = true
			accelerate = true
		elseif phase == "Receipt" and t > 0.687 and not inspecting then
			state("Exit")
		end
	end

	local function skip()
		if phase == "Exit" or phase == "Receipt" or phase == "Gather" then
			return
		end
		n = total
		skipped = true
		state("Gather")
		preparePage(first, last)
		play("CardDeal", 1.16, 0.36)
	end
	local function all()
		if phase == "Exit" or phase == "Receipt" or phase == "Gather" then
			return
		end
		if auto then
			if countTime - autoAt > 0.29 then
				skip()
			end
		else
			auto = true
			autoAt = countTime
			queued, drag, dragIntent = false, nil, 0
			screen:SetAttribute("AutoReveal", true)
			if phase == "Sealed" then
				press()
			elseif phase == "Flip" and n + 1 < total then
				accelerate = true
			end
		end
	end
	local function back()
		if phase == "Receipt" then
			if not inspecting then
				press()
			end
		elseif phase ~= "Exit" then
			skip()
		end
	end
	handle.back = back
	local turning = nil
	local turnDirection = 1
	local function turnPage(delta)
		if phase ~= "Receipt" or inspecting or t < 0.74 or turning then
			return
		end
		local target = math.clamp(page + delta, 1, pages)
		if target == page then
			return
		end
		local startIndex = (target - 1) * pageSize + 1
		local endIndex = math.min(target * pageSize, total)
		turning = { target = target, first = startIndex, last = endIndex, at = countTime }
		preparePage(startIndex, endIndex)
	end
	local function finishTurn()
		local turn = turning
		if not turn then
			return
		end
		-- Wait for the new atlas AND the correct crop. Skip the wait on a
		-- failed asset so the rest of a committed receipt stays navigable.
		if preparePage(turn.first, turn.last) then
			turn.ready = turn.ready or countTime
		else
			turn.ready = nil
		end
		if
			countTime - turn.at < 1.35
			and (not turn.ready or countTime - turn.ready < 0.05 or countTime - turn.at < 0.356)
		then
			return
		end
		turnDirection = turn.target - page
		page, first, last = turn.target, turn.first, turn.last
		turning = nil
		swapAt = countTime
		table.clear(hit)
		table.clear(energy)
		for i = first, last do
			energy[i] = 0
		end
		screen:SetAttribute("Page", page)
		play("CardDeal", 1, 0.38)
	end
	local function openNext()
		if phase ~= "Receipt" or not chain or not another.Visible or inspecting or nextSelected then
			return
		end
		nextSelected = true
		state("Exit")
		task.spawn(options.next)
	end
	on(another.Activated, openNext)
	on(previous.Activated, function()
		turnPage(-1)
	end)
	on(forwardPage.Activated, function()
		turnPage(1)
	end)
	on(reveal.Activated, function()
		if reveal.Visible then
			all()
		end
	end)
	on(collect.Activated, function()
		if phase == "Receipt" and collect.Visible and not inspecting then
			press()
		end
	end)
	on(UIS.InputBegan, function(input)
		if UIS:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.F then
			if phase == "Receipt" and input.KeyCode == Enum.KeyCode.ButtonY then
				openNext()
			elseif reveal.Visible then
				all()
			end
			return
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 or input.KeyCode == Enum.KeyCode.Left then
			turnPage(-1)
			return
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 or input.KeyCode == Enum.KeyCode.Right then
			turnPage(1)
			return
		end
		if auto and phase ~= "Receipt" then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			press()
			return
		end
		if
			over(reveal, input.Position)
			or over(another, input.Position)
			or over(previous, input.Position)
			or over(forwardPage, input.Position)
			or over(collect, input.Position)
		then
			return
		end
		if
			not drag
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			drag = { origin = input.Position, start = goal, input = input, travel = 0 }
			resumeAt = nil
			if phase == "Choose" then
				dragIntent = 0.32
			elseif phase == "Receipt" and t > 0.688 and not inspecting and not turning then
				for j, box in hit do
					if inside(input.Position, box) then
						inspecting = j
						drag.inspect = j
						inspectAmount = 0
						screen:SetAttribute("Inspect", names[j])
						returnAt = countTime + 0.566
						play("CardDeal", 1.217, 0.274)
						break
					end
				end
			end
		end
	end)
	on(UIS.InputChanged, function(input)
		if not drag or (input ~= drag.input and input.UserInputType ~= Enum.UserInputType.MouseMovement) then
			return
		end
		local d = input.Position - drag.origin
		drag.travel = math.max(drag.travel, d.Magnitude)
		local unit = math.min(screen.AbsoluteSize.Y, screen.AbsoluteSize.X)
		if phase == "Sealed" then
			if math.abs(d.X) > 5 and not drag.sounded then
				play("PackPeel", 1, 0.32)
				drag.sounded = true
			end
			goal = math.max(goal, sat(drag.start + math.abs(d.X) / (0.345 * unit)))
		elseif phase == "Choose" then
			local distance = math.max(-d.Y, math.abs(d.X))
			dragIntent = 0.32 + 0.68 * sat(distance / (0.239 * unit))
			if dragIntent > 0.53 and not drag.sounded then
				play("CardDeal", 0.874, 0.158)
				drag.sounded = true
			end
			if dragIntent > 0.998 then
				press()
			end
		elseif phase == "Receipt" and drag.inspect then
			aim = Vector2.new(math.clamp(d.X / (unit * 0.232), -1, 1), math.clamp(d.Y / (unit * 0.243), -1, 1))
		end
	end)
	on(UIS.InputEnded, function(input)
		if not drag or input ~= drag.input then
			return
		end
		local inspect = drag.inspect
		local tap = math.max(drag.travel, (input.Position - drag.origin).Magnitude) < 13
		local commit = phase ~= "Receipt" and (tap or dragIntent > 0.61 or (phase == "Sealed" and goal > 0.65))
		if phase == "Sealed" and not commit then
			resumeAt = t + 0.46
		end
		if inspect then
			aim = Vector2.zero
		end
		dragIntent = 0
		drag = nil
		if commit then
			press()
		end
	end)

	if not active then
		return
	end
	if not screen.Parent or not root.Parent or workspace.CurrentCamera ~= cam then
		close("interrupt")
		return
	end
	leadIn:Cancel()
	local initialRack = transitionBlur.Size / rackSize
	entered = true
	orig, originalFov, originalType, originalFocus = cam.CFrame, cam.FieldOfView, cam.CameraType, cam.Focus
	clock = light.ClockTime
	local start = orig
	local forward = orig.LookVector * V(1, 0, 1)
	if forward.Magnitude < 0.01 then
		forward = Vector3.new(0, 0, -1)
	end
	local eye = root.Position + V(0, 1.66, 0)
	local base = CFrame.lookAt(eye, eye + forward)
	-- The wrapper releases one squared packet. Every new illustration sits
	-- directly below the last. One anchored pinch on the left braces the packet.
	local function socket(bob)
		return pose(
			-0.122 + 0.036 * sin(countTime * 1.89),
			-0.09 + bob,
			-5.009 + 0.056 * sin(countTime * 1.95),
			-5 + 1.85 * sin(countTime * 1.72),
			-6 + 4 * sin(countTime * 1.45),
			4.51 + 1.28 * sin(countTime * 1.8)
		)
	end
	local function pinch(grip, pressure)
		local q = pressure or 0
		return grip * pose(-0.679 + 0.078 * q, -0.52 + 0.062 * q, 0.057 + 0.036 * q, -3, 1, -6 + 4 * q)
	end
	local function catch(grip)
		return grip * pose(0.687, -0.252, 0.054, -5, -4, 10)
	end
	local function rest(grip)
		return grip * pose(0.731, -0.512, 0.057, -2, -7, 5)
	end
	local function layer(depth)
		return pose(0.022 * depth, 0.012 * depth, -0.044 * depth, 0, 0, -0.49 * depth)
	end

	local traySlots = math.min(3, total - 1)
	local function tray(slot)
		local ratio = cam.ViewportSize.X / math.max(1, screen.AbsoluteSize.Y)
		local endX = 2.998 * math.max(1.34, ratio) - 0.62
		return pose(endX + (slot - traySlots) * 0.742, 2.427, -8, 0, 180, 0)
	end
	local function lineupDepth()
		local aspect = math.max(1.34, screen.AbsoluteSize.X / math.max(1, screen.AbsoluteSize.Y))
		local want = if visibleCount() == 4 then 1.975 else 1.52
		return 5.38 * math.max(1, want / aspect)
	end
	local function lineUp(i)
		return pose((i - midpoint()) * 1.99, 0.299, -lineupDepth(), 0, 180, 0)
	end
	-- Anchor the crimp at the opposite shoulder and keep the thumb on the
	-- free end. The roll in the strip grows with the split in the paper.
	local function tearPose(center, u)
		local k = E(u, 0.025, 0.99)
		return center * pose(-0.36 * k, -0.149 * k - 0.112 * sin(pi * u), -0.136 * k, -3.7 * k, 7 * k, -8 * k)
	end

	local function foilPin(center, u)
		local pf = tearPose(center, u)
		return pf * foilPoint(0.821, u) * pose(0.002, -0.078, 0.031, -7, 1, 6)
	end
	local function flyStrip(center, time)
		local from = tearPose(center, 1)
		local v = ramp(time, 0, 0.56)
		-- Briefly accelerate between the fingertips, then fly clear of both hands.
		return (from + V(1.32 * v + 3.41 * v * v, 2.56 * v - 3.35 * v * v, 0.74 * v))
			* C(0, 1.39, 0)
			* A(87 * v * v, 28 * v, 38 * v - 202 * v * v)
			* C(0, -1.39, 0)
	end
	local function animate(dt)
		if not active then
			return
		end
		if not root.Parent or not screen.Parent then
			close()
			return
		end

		if duck and speaker and not speaker.IsPlaying and speaker.IsLoaded then
			duck(0.35)
			duck = nil
		end
		local prev = t
		dt = math.min(dt, 0.085)
		if phase == "Flip" and n == total - 1 and effects.alive and t >= 1.628 and heroTime < 2.39 then
			heroTime += dt * (if royal then 0.873 else 1)
		end
		local charged = phase == "Flip" and not quick and draws[n + 1] and draws[n + 1].rank >= 5
		local speed = if charged then 1 - 0.756 * E(t, 0.219, 0.327) * (1 - E(t, 0.389, 0.462)) else 1
		if quick then
			speed = 1.918 / interval
		elseif phase == "Deal" then
			speed = if auto then 1.18 else 0.81
		elseif phase == "Flip" and t < 0.212 then
			speed = 0.87
		end
		if heroTime > 0 and heroTime < 2.39 then
			speed = 0
		end
		if accelerate then
			speed = if speaker and speaker.IsPlaying then 1.155 else 2.43
		end
		look = look:Lerp(aim, 1 - math.exp(-dt * 13))
		t += dt * speed
		countTime += dt
		local function crossed(time)
			return prev < time and t >= time
		end
		local entering = if phase == "Enter" then E(t, 0, 0.739) else 1
		local intensity = if phase == "Exit" then 1 - E(t, 0.341, 0.968) else entering
		local fly = if phase == "Deal" then E(t, 0.29, 0.78) * (1 - E(t, 0.84, 1.52)) else 0
		local focus = if phase == "Flip" then E(t, 0.16, 0.54) * (1 - E(t, 1.36, 1.86)) else inspectAmount
		if quick then
			focus *= 0.12
		end
		local dip = if phase == "Enter" then E(t, 0.345, 0.844) * (1 - E(t, 0.856, 1.515)) else 0
		local aspect = screen.AbsoluteSize.X / math.max(1, screen.AbsoluteSize.Y)
		cam.CameraType = Enum.CameraType.Scriptable
		local turnIn = E(intensity, 0.419, 1)
		local lens = E(intensity, 0.058, 1)
		local zoom = if macro and (phase == "Enter" or phase == "Sealed" or phase == "Deal")
			then 0.035 * (if phase == "Deal" then 1 - E(t, 0.267, 1.602) else 1)
			else 0
		local motion = if reduced then 0.235 else 1
		local fov = (0.384 - zoom) * math.max(1, 1.34 / aspect)
		cam.FieldOfView = originalFov + (math.deg(2 * math.atan(fov)) - originalFov) * lens + 5.7 * dip * motion
		local approach = intensity * E(intensity, 0, 0.277)
		cam.CFrame = start:Lerp(base, approach)
			* C(0.233 * sin(pi * intensity) * motion, -0.087 * sin(pi * intensity) * motion, 0)
			* A(
				6 * intensity + (-33 * dip + 3.5 * fly + 1.1 * focus) * motion,
				26 * turnIn - 8.4 * dip * motion,
				(-2.36 * dip + 1.21 * fly - 0.65 * focus) * motion
			)
		cam.Focus = cam.CFrame * C(0, 0, -4.85 * optical)
		local evolving = phase == "Exit" and options.evolutionFocus ~= nil
		local rack = if phase == "Enter"
			then (initialRack + (1 - initialRack) * E(t, 0, 0.384)) * (1 - E(t, 0.615, 1.412))
			elseif evolving then E(t, 0.25, 0.547)
			elseif phase == "Exit" then E(t, 0.25, 0.547) * (1 - E(t, 0.555, 0.94))
			else 0
		bloom.Intensity = 0.33 * intensity
		transitionBlur.Size = rackSize * rack + 1.942 * dip
		dof.FarIntensity = E(intensity, 0.015, 0.796)
		dof.FocusDistance = 4.85 * optical
		dof.InFocusRadius = 2.284 * optical - 0.19 * dip
		light.ClockTime = clock + (17.76 - clock) * intensity
		tint.TintColor = H("FFFFFF"):Lerp(H("FFF2F4"), intensity)
		tint.Contrast = 0.042 * intensity
		tint.Saturation = 0.026 * intensity - 0.233 * dip
		tint.Brightness = -0.026 * dip
		local view = cam.CFrame
		accent.CFrame = lensFrame(view * C(-0.476, -0.284, -1.61))
		warmKey.Brightness = 7.04 * dip + 0.29 * focus

		lights[1].CFrame = lensFrame(view * C(-0.77, 1.81, -2.12))
		lights[2].CFrame = lensFrame(view * C(-2.85, 1.08, -6.43))
		lights[3].CFrame = lensFrame(view * C(2.78, 1.04, -6.3))
		-- Keep coverage through the dip, including the lower corners at the
		-- widest field of view. Move the warm lobe above frame with the horizon.
		local tangent = math.tan(math.rad(cam.FieldOfView * 0.5))
		local scroll = 1.924 * dip * motion
		local scaleX = math.max(1, 1.049 * aspect * tangent)
		local scaleY = math.max(1, (9.18 * tangent + scroll + 0.23) / 4.5)
		haze.Size = hazeSize * V(scaleX, scaleY, 1)
		haze.CFrame = lensFrame(
			view * C(0.102 * sin(countTime * 1.38) - 0.121 * focus, scroll - 0.33 * fly - 0.18 * focus, -9.18)
		)
		haze.Transparency = 1 - (0.248 + 0.093 * dip + 0.118 * focus) * E(intensity, 0.175, 0.945)
		for _, band in shades do
			band.BackgroundTransparency = 1 - (0.209 + 0.138 * focus) * intensity
		end

		local fade = if evolving then 1 else intensity
		focusScene:fade(E(fade, 0.048, 0.316), E(fade, 0.002, 0.166))

		effects.begin(view, if quick then math.clamp(interval * 0.92, 0.25, 0.8) else 1)
		local bob = sin(countTime * 2.4) * (if reduced then 0.006 else 0.036)
		local left, right = off, off
		local pack, strip = off, 0

		local positions = { [0] = off }
		local sizes = {}
		local bottom = nil
		local spreadL, spreadR, feedL, feedR, curl = 0.02, 0.04, 0, 0, 0
		local center = pose(
			0.018 * sin(countTime * 1.7),
			-0.24 + bob,
			-6.02,
			1 + 1.5 * sin(countTime * 1.1),
			-3 + 2 * sin(countTime * 1.3),
			1.65 + 1.62 * sin(countTime * 1.85)
		)
		if macro then
			-- Keep the lifted crimp clear of the gesture guide on the close-up.
			center = center * pose(0, -0.072, 0.036, 0.99, 0, 0)
		end
		for _, caption in captions do
			caption.Visible = false
		end
		prompt.Visible = false
		hint.Visible = false
		count.Visible = false
		meter.Visible = false
		batch.Visible = quantity > 1 and phase == "Sealed" and not auto and pull < 0.08
		rarity.Visible = false
		if phase ~= "Receipt" then
			collect.Visible = false
			inspectTip.Visible = false
		end
		if pocket then
			pocket()
		end
		if phase == "Enter" then
			-- The wrist leads into frame before the print. It dips to the hip, closes
			-- on the exposed corner, lifts then settles as the other hand takes weight.
			local lift = E(t, 0.771, 1.511)
			if pocket then
				local viewHip = E(t, 0.268, 0.646) * (1 - E(t, 1.017, 1.416))
				pocket(
					view
						* pose(
							0.074 + 0.135 * lift,
							-2.537 + 1.71 * viewHip - 1.269 * (1 - E(t, 0.189, 0.517)),
							-2.824,
							-7 + 6 * viewHip,
							7,
							-4 + 5 * lift
						)
				)
			end
			local catchAt = E(t, 0.487, 0.827)
			local sweepIn = E(t, 0.228, 0.541)
			local pin = E(t, 1.284, 1.756)
			local tuck = math.exp(-((t - 1.421) ^ 2) / 0.028)
			local hip = pose(0.789, -3.592, -4.616, -18, -24, -21)
			local roll = sin(lift * pi)
			local pickUp = arc(hip, center, lift, V(0.256, 0.176, -0.282))
				* pose(0.047 * tuck, 0.078 * tuck, 0.024 * tuck, 4 * roll, -14.9 * roll, 8 * roll + 2 * tuck)
			pack = if t > 0.575 then pickUp else off
			local reach = arc(
				pose(2.43, -5.219, -4.646, 1, -28, 14),
				pose(0.832, -0.868, -4.125, 20, -17, 24),
				sweepIn,
				V(-0.131, 0.125, 0.141)
			)
			local corner = pickUp * pose(0.793, 0.979, 0.104, -8, -3, 12)
			right = arc(reach, corner, catchAt, V(0.055, 0.012, 0.038)):Lerp(foilPin(pickUp, 0), pin)
			local steady = arc(
				pose(-1.933, -4.187, -3.47, 8, 21, -22),
				pose(-0.912, -0.953, -3.086, 2, 12, -7),
				E(t, 0.444, 0.742),
				V(-0.086, 0.052, 0.134)
			)
			left = arc(steady, pickUp * C(-0.812, -0.85, 0.104), E(t, 0.901, 1.497), V(-0.369, 0.623, 0.29))
			spreadL = 0.311 * (1 - E(t, 1.113, 1.434))
			spreadR = 0.396 * (1 - E(t, 0.547, 0.778)) + 0.037 * sin(pi * pin)
			feedR = -0.354 * (1 - E(t, 0.921, 1.43))
			curl = 0.668 * E(t, 0.509, 0.853) + 0.332 * pin
			if crossed(0.422) then
				play("PackWrapperDrop", 0.87, 0.195)
			end
			if crossed(0.796) then
				play("PackArrival", 1.109, 0.43)
			end
			if t > 1.775 then
				state("Sealed")
			end
		elseif phase == "Sealed" then
			if snapAt then
				goal = math.max(goal, snapFrom + (1 - snapFrom) * E(t - snapAt, 0, 0.56 * (1 - snapFrom) + 0.032))
			elseif auto and t > 0.63 then
				goal = math.max(goal, E(t, 0.63, 1.49))
				if crossed(0.64) then
					play("PackPeel")
				end
			end
			pull += (goal - pull) * (1 - math.exp(-dt * 14))
			strip = pull
			pack = tearPose(center, pull)
			left = pack * pose(-0.812, -0.85 + 0.432 * E(pull, 0, 0.409), 0.104, -2, -2, -7 * E(pull, 0, 0.45))
			right = foilPin(center, pull)
			feedL = 0.49 * sin(pi * pull)
			feedR = -0.234 * E(pull, 0, 0.92)
			curl = 1
			local partial = resumeAt
				and t >= resumeAt
				and goal > 0.034
				and goal < 0.651
				and not snapAt
				and not auto
			prompt.Visible = not auto and (pull < 0.035 or partial == true)
			prompt.Text = if partial then "Finish the tear" else "Drag to tear"
			hint.Visible = prompt.Visible
			if hint.Visible then
				gesture(-1, t)
			end
			if pull > 0.991 then
				state("Deal")
			end
		elseif phase == "Deal" then
			-- The hands oppose one another. The right hand takes the weight first,
			-- the left hand strips the wrapper down, returns and taps the edges square.
			local take = E(t, 0.245, 0.885)
			local pass = E(t, 0.892, 1.569)
			local settle = math.exp(-((t - 1.368) ^ 2) / 0.0057)
			local tearEnd = tearPose(center, 1)
			-- The packet and wrapper share a local axis until the bottom edge clears
			-- the opening. Only then can the two wrists separate sideways.
			local common = arc(tearEnd, pose(-0.044, 0.331, -5.715, 3, -8, -10), take, V(0.034, 0.110, -0.042))
			local travel = 0.339 * E(t, 0.187, 0.406) + 2.486 * E(t, 0.387, 0.794)
			local packet = common * C(0, -travel, 0)
			pack =
				arc(packet, pose(-1.848, -5.21, -6.454, -29, 24, 38), E(t, 0.724, 1.121), V(-0.159, 0.063, 0.071))
			strip = 1
			local grip = arc(
				common * C(0, 0, -0.132),
				pose(0.293, 0.187, -5.69, 6, -12, -11),
				E(t, 0.72, 0.945),
				V(0.048, 0.114, 0)
			)
			grip = arc(grip, socket(bob), pass, V(0.063, -0.184, 0.095)) * A(3 * settle, 0, -3 * settle)
				+ V(0.027 * settle, -0.065 * settle, 0)
			bottom = math.min(3, total)
			for i = 0, bottom do
				local f = 1 - E(t, 1.13, 1.386)
				positions[i] = grip * layer(i) * pose((i % 2) * 0.03 * f, 0.026 * i * f, 0, 0, 0, i * 0.32 * f)
			end
			left = arc(
				pack * pose(-0.812, -0.418, 0.104, -2, -2, -7),
				pinch(grip),
				E(t, 0.881, 1.311),
				V(-0.431, 0.239, 0.163)
			)
			local release = flyStrip(center, math.min(0.127, t))
			local snap = release * foilPoint(0.821, 1) * pose(0.002, -0.078, 0.031, -7, 1, 6)
			local closeOn = grip * pose(0.665, 1.075 - 1.044 * E(t, 0.845, 1.355), 0.058, -4, 1, 9)
			right = arc(snap, closeOn, E(t, 0.117, 0.404), V(0.186, -0.036, 0.16))
			right = arc(right, rest(grip), E(t, 1.301, 1.72), V(0.035, 0.03, 0.012))
			spreadL = 0.244 * E(t, 0.69, 0.897) * (1 - E(t, 1.024, 1.29))
			spreadR = 0.201 * E(t, 0.108, 0.181) * (1 - E(t, 0.228, 0.40)) + 0.061 * E(t, 1.338, 1.606)
			curl = (1 - E(t, 0.051, 0.283)) + 0.339 * E(t, 0.242, 0.397) * (1 - E(t, 0.592, 1.044))
			feedR = -0.234 * (1 - E(t, 0.054, 0.184))
			if crossed(0.237) then
				play("PackMouthLight", 0.98, 0.34)
			end
			if crossed(0.455) then
				play("PackEject", 0.94, 0.34)
			end
			if crossed(0.906) then
				play("PackWrapperDrop", 1, 0.28)
			end
			if crossed(1.344) then
				play("CardDeal", 0.83, 0.38)
			end
			if t >= 1.72 then
				state("Choose")
			end
		elseif phase == "Choose" or phase == "Flip" then
			local moving = phase == "Flip"
			local k = n + 1
			local flicking = quick and n > 0

			-- n is still in the hand. Shift the three cards preceding it
			-- one slot as it lands at the right end of the tray.
			local offset = math.max(0, n - 4)
			local travel = if moving and n >= 4 then E(t, 0.571, 1.059) else 0
			for i = math.max(1, n - 3), n - 1 do
				local index = i - offset - travel
				local scale = if index < 1 then 0.373 * (1 - travel) else 0.373
				if scale > 0.003 then
					positions[i] = tray(index) * A(0, 180, 0)
					sizes[i] = scale
				end
			end
			thumb += (dragIntent - thumb) * (1 - math.exp(-18 * dt))
			local ct = if moving then t else thumb * 0.387
			local grab = E(ct, 0.005, 0.168)
			local pressThumb = E(ct, 0.104, 0.234) * (1 - E(ct, 0.26, 0.404))
			local lift = E(ct, 0.161, 0.551)
			local slip = if flicking then E(ct, 0.088, 0.716) else E(ct, 0.226, 0.681)
			local pop = E(ct, 0.347, 0.73) * (1 - E(ct, 1.269, 1.894))
			local weight = if quick then math.clamp(interval * 0.85, 0.23, 0.71) else 1
			pop *= weight
			pressThumb *= weight
			local settle = math.exp(-((ct - 0.699) ^ 2) / 0.011)
			local direction = if n == 1 then -1 else 1
			local origin = socket(bob)
			local deck = origin
				* pose(
					-0.218 * sin(slip * pi) * weight - 0.067 * pressThumb,
					-0.041 * pressThumb + 0.062 * sin(slip * pi) * weight,
					-0.079 * pressThumb,
					2 * pressThumb,
					4 * pressThumb,
					5 * sin(slip * pi) * weight
				)
			local target = pose(
				0.003,
				0.047 + bob,
				-4.189 + 0.19 * settle + 0.035 * sin(ct * 4.67),
				-4 + 6 * sin((ct - 0.61) * 4.8),
				direction * (8 * sin((ct - 0.76) * 5.1) - 5 * settle),
				direction * (-3.25 + 5.4 * E(ct, 0.72, 1.276))
			)
			deck = deck:Lerp(target, if reduced then pop * 0.433 else pop)
			bottom = math.min(total, k + 2)
			for i = k, bottom do
				positions[i] = deck * layer(i - n - lift)
			end
			left = pinch(deck, pressThumb) * pose(0, -0.109 * pop, 0, 0, -3 * pop, -5 * pop)
			feedL = pressThumb
			local outgoing = origin
				* pose(0.135 * pressThumb - 0.017 * sin(lift * pi), 0.04 * pressThumb, 0, 0, 0, -3 * pressThumb)
			local flick = E(ct, 0.475, 0.804)
			local outEnd = pose(2.25, 0.186, -4.57, 4, -19, -18 - 4 * math.min(n, 4))
			outgoing = arc(outgoing, outEnd, slip, V(-0.016, 0.18, 0.071))
				* C(0.031 * lift, 0.021 * lift, 0.126 * lift)
			right = arc(rest(origin), catch(outgoing), grab, V(0.025, 0.053, 0.021))
			local reach = E(ct, 0.564, 0.996)
			right = arc(right, deck * pose(0.737, -0.666, 0.058, -4, -3, 8), reach, V(0.16, -0.332, -0.123))
			right = right:Lerp(rest(origin), E(ct, 1.369, 1.897))
			spreadR = 0.061 * (1 - grab)
				+ 0.24 * E(ct, 0.523, 0.694) * (1 - E(ct, 0.726, 0.968))
				+ 0.061 * E(ct, 1.369, 1.897)
			feedR = 0.54 * pressThumb - 0.19 * sin(slip * pi)
			if flicking then
				-- Keep the palm on the packet. A short thumb stroke lets go
				-- at the edge, while the departing card continues to the tray.
				local brush = E(ct, 0, 0.383) * (1 - E(ct, 0.433, 1.346))
				right = rest(origin) * pose(0.34 * brush, 0.091 * brush, 0.086 * brush, 0, -11 * brush, -8 * brush)
				spreadR = 0.061 + 0.052 * brush
				feedR = 0.6 * E(ct, 0, 0.173) - 0.86 * E(ct, 0.173, 0.438) + 0.26 * E(ct, 0.51, 1.292)
			end
			if n == 0 then
				positions[0] = arc(outgoing, pose(4.71, -3.55, -5.7, -27, 43, -71), flick, V(0.64, 0.224, 0.159))
			else
				local banked = E(ct, 0.571, 1.059)
				positions[n] = arc(outgoing, tray(math.min(n, 3)) * A(0, 180, 0), banked, V(0.199, 0.327, 0.129))
					* A(0, 0, -7 * sin(pi * banked))
				sizes[n] = 1 - 0.627 * banked
			end

			if not moving then
				if n > 0 then
					title(rarity, n, 1 - E(thumb, 0.014, 0.45), false)
				end
				prompt.Visible = not auto and thumb < 0.14
				prompt.Text = if n > 0 then "Next card" else "Slide to reveal"
				hint.Visible = prompt.Visible
				if hint.Visible then
					gesture(1, t)
				end
				local advance = auto and t >= (if n == 0 then 0.188 elseif k == total then 0.222 else 0)
				-- The finale has its own wind-up. Allow the previous word to
				-- land before starting a second short voiced flip.
				if advance and announceTier(k) and speaker and speaker.IsPlaying and t < 1.25 then
					advance = speaker.TimePosition >= math.min(1.25, speaker.TimeLength - 0.22)
				end
				if (queued or advance) and (preparePage(k, k) or t >= 1.35) then
					queued = false
					press()
				end
			else
				if charged and t > 0.103 and t < 0.571 then
					local f = E(t, 0.119, 0.525)
					local _, _, angle = deck:ToOrientation()
					local glow = if royal then hues[k] else "FFDF92"
					bake("LegendaryCharge", deck, 5.077, f * 0.996, glow, 0.69, -math.deg(angle))
					bake("LegendaryTell", deck, 4.186, f * 0.996, glow, 0.786, -math.deg(angle))
					if crossed(0.108) then
						play("PackDrumroll", 1.18, 0.34)
					end
				end
				if crossed(0.334) and (not quick or accentBeat) then
					play("CardFlipCommon", 0.84 + 0.05 * math.min(k, 4), 0.4)
				end
				if crossed(0.521) and (not quick or accentBeat) then
					soundCard(draws[k])
				end
				if crossed(0.654) and (not quick or accentBeat) then
					local extra = ({
						S47 = "PaletteFireExtra",
						S41 = "PaletteCosmicRelease",
						S37 = "PaletteGoldExtra",
					})[ids[k]]
					if extra then
						play(extra, 1, 0.219)
					end
				end
				if t > 0.22 and t < 0.612 then
					local _, _, roll = outgoing:ToOrientation()
					local time = ramp(t, 0.258, 0.612)
					local edge = outgoing * C(-0.767, 0.629 - 1.032 * time, 0.048)
					bake(
						"FoilFlash",
						edge,
						1.787,
						time,
						hues[k],
						if quick then 0.31 else 0.739,
						-math.deg(roll),
						true
					)
				end
				showPower(k, deck, t - 0.506 + heroTime)
				if heroTime > 0 then
					local r = heroTime
					local tilt = E(r, 0, 0.434) * (1 - E(r, 1.85, 2.37))
					local cf = pose(0.02, -1.085 + 0.042 * sin(r * 4.96), -5.09, -76, 0, 0)
					positions[k] = positions[k]:Lerp(cf, tilt)
					left = left:Lerp(cf * pose(-0.799, -0.55, 0.033, 14, 2, -4), tilt)
					right = right:Lerp(cf * pose(0.799, -0.55, 0.033, 14, -2, 4), tilt)
					spreadR *= 1 - tilt
					local heroStep = dt * (if royal then 0.873 else 1)
					if r >= 0.37 and r - heroStep < 0.37 then
						play("PackMouthLight", 0.71, 0.58)
					end
					if r >= 0.72 and r - heroStep < 0.72 then
						play("Crown", 0.94, 0.57)
					end
					if royal and r >= 0.878 and r - heroStep < 0.878 then
						play("PaletteGoldImpactTail", 0.879, 0.423)
					end
					effects.alive(view, r, dt)
				end
				local show = E(t, 0.487, 0.667)
				if show > 0.001 then
					title(rarity, k, show * (1 - E(heroTime, 0, 0.207) * (1 - E(heroTime, 2.063, 2.364))), false)
				elseif n > 0 then
					title(rarity, n, 1 - E(ct, 0, 0.213), false)
				end
				if t >= 1.918 then
					n += 1
					screen:SetAttribute("Revealed", table.concat(names, ", ", 1, n))
					if n == total then
						state("Receipt")
					else
						state("Choose")
					end
				end
			end
			if (auto or quantity > 1) and phase ~= "Receipt" then
				local shown = if phase == "Flip" and t >= 0.488 then n + 1 else n
				progress += (shown / total - progress) * (1 - math.exp(-dt * 18))
				count.Visible = true
				count.Size = U(0.197, 0.047)
				-- Keep the swipe prompt clear. When auto takes over, the
				-- counter replaces the prompt above the stack.
				count.Position = if auto then U(0.5, 0.063) else U(0.135, 0.763)
				count.Text = shown .. " / " .. total
				meter.Visible = true
				meter.Position = if auto then U(0.5, 0.111) else U(0.135, 0.811)
				meter.Size = U(if auto then 0.219 else 0.145, 0.008)
				fill.Size = U(progress, 1)
			elseif phase == "Choose" and not moving and n > 0 then
				local safeRight = 0.5 + 0.5 * cam.ViewportSize.X / screen.AbsoluteSize.X
				count.Visible = true
				count.Size = U(0.102, 0.042)
				count.Position = U(safeRight - 0.068, if n == 1 then 0.095 else 0.217)
				count.Text = n .. " / " .. total
			end
		elseif phase == "Gather" then
			-- A short cut to the squared packet hides recycled prints as the
			-- renderer brings the last page into residency after Skip.
			local deck = socket(bob)
			local settle = if reduced then 1 else E(t, 0, 0.284)
			local grip = deck
				* pose(-0.117 * (1 - settle), -0.202 * (1 - settle), 0.09, -5 * (1 - settle), 0, 9 * (1 - settle))
			positions[0] = grip
			for i = first, last do
				positions[i] = grip * C(0, 0, -0.11 - 0.066 * (i - first))
				sizes[i] = 0.74
			end
			left, right = pinch(grip), rest(grip)
			if t >= 0.35 and (preparePage(first, last) or t >= 1.35) then
				screen:SetAttribute("Revealed", table.concat(names, ", "))
				state("Receipt")
			end
		elseif phase == "Receipt" or phase == "Exit" then
			local exiting = phase == "Exit"
			if not exiting and turning then
				finishTurn()
			end
			local q = if exiting then 1 else E(t, 0, 0.777)
			if skipped and not exiting and t < 0.313 and not reduced then
				local sweep = E(t, 0, 0.313)
				positions[0] = arc(
					socket(bob) * C(0, 0, 0.09),
					pose(3.17, -3.28, -4.34, -13, 22, -41),
					sweep,
					V(0.46, 0.074, 0.29)
				)
			end
			-- InputObject.Position and AbsolutePosition use the same inset origin.
			-- The projection and the full-bleed labels must use that space too.
			local pointer = UIS:GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
			local touch = UIS:GetLastInputType() == Enum.UserInputType.Touch
			local z = E(inspectAmount, 0, 1)
			if inspecting then
				if (drag and drag.inspect) or countTime < returnAt then
					inspectAmount = math.min(1, inspectAmount + dt / 0.318)
				else
					inspectAmount = math.max(0, inspectAmount - dt / 0.325)
					if inspectAmount <= 0 then
						inspecting = nil
						screen:SetAttribute("Inspect", nil)
					end
				end
			end
			local hovered = nil
			for i = first, last do
				local column = i - first + 1
				local origin = if i == total
					then socket(bob)
					elseif skipped then socket(bob) * layer(last - i)
					else tray(traySlot(i)) * A(0, 180, 0)
				local delay = 0.061 * (column - 1)
				local arrival = if exiting then 1 else E(t, delay, delay + 0.671)
				local bounce = if exiting then 0 else math.exp(-((t - delay - 0.654) ^ 2) / 0.009)
				local c = arc(
					origin,
					lineUp(i) * A(0, 180, 0),
					arrival,
					V(
						if i == total then 0.252 else -0.63,
						if i == total then 0.12 else -0.073,
						if i == total then 0 else -0.862
					)
				)
				local size = if i == total
					then 1
					elseif skipped then 0.886 + 0.114 * arrival
					else 0.373 + 0.627 * arrival
				local at = cam:WorldToScreenPoint((view * lineUp(i)).Position)
				local height = 2.46
					* screen.AbsoluteSize.Y
					/ (2 * lineupDepth() * math.tan(math.rad(cam.FieldOfView * 0.5)))
				hit[i] = { at.X, at.Y, height / 3, height * 0.5 }
				if not touch and inside(pointer, hit[i]) then
					hovered = i
				end
				local hover = not exiting and not inspecting and hovered == i and t > 0.795
				energy[i] += ((if hover then 1 else 0) - energy[i]) * (1 - math.exp(-dt * 13.6))
				c = c
					* C(0, 0.041 * bounce + 0.085 * energy[i], 0.108 * bounce + 0.218 * energy[i])
					* A(0, 3.2 * energy[i], 0.62 * energy[i] * (i - midpoint()))
				if inspecting == i then
					local idle = if reduced then 0 else sin(countTime * 2.08)
					c = arc(
						c,
						pose(
							0.012,
							0.033 + bob,
							-4.158,
							-3 + idle * 3 + look.Y * 13,
							7 * idle + look.X * 20,
							-look.X * 6
						),
						z,
						V(0, 0.083, 0.231)
					)
					if inspectAmount > 0.021 then
						title(rarity, i, z, false)
						bake(foilGlitter, c * C(0, 0.038, 0), 4.692, (countTime * 0.411) % 1, hues[i], 0.892 * z)
					end
				else
					if inspecting then
						local dir = if i < inspecting then -1 else 1
						local stack = math.abs(i - inspecting) - 1
						local other = pose(
							dir * (2.277 + 0.24 * stack),
							0.037 + 0.076 * stack,
							-7.102 - 0.21 * stack,
							0,
							-dir * 16,
							-dir * (3 + stack * 4)
						)
						c = c:Lerp(other, z)
					end
				end
				if exiting then
					local nudge = E(t, 0.02 + delay, 0.146 + delay)
					local drop = E(t, 0.102 + delay, 0.483 + delay)
					local stack = pose(
						-0.204 + (i - midpoint()) * 0.106,
						-0.241,
						-4.159 - column * 0.102,
						-4,
						1,
						6 + (i - midpoint()) * 5
					)
					c = arc(c, stack, nudge, V(0, 0.157, 0.149))
					c = arc(c, pose(0.224, -4.755, -4.219, -46, -13, 12), drop, V(0.119, -0.063, 0.2))
					size = 1 - 0.288 * nudge - 0.529 * drop
				end
				if turning and not exiting and not reduced then
					local glide = (turning.target - page) * E(countTime - turning.at, 0, 0.335)
					c = c * C(-0.164 * glide, 0, -0.111 * math.abs(glide)) * A(0, -6.5 * glide, 1.2 * glide)
				elseif swapAt and not exiting and not reduced then
					local settle = E(countTime - swapAt, 0, 0.196)
					local glide = turnDirection * (1 - settle)
					c = c * C(0.176 * glide, -0.045 * (1 - settle), 0) * A(0, -11 * glide, -1.2 * glide)
					size *= 0.93 + 0.07 * settle
				end
				sizes[i] = size
				positions[i] = c
				local opacity = if exiting
					then 1 - E(t, 0, 0.112)
					else E(t, 0.498 + delay, 0.682 + delay) * (1 - z)
				title(
					captions[column],
					i,
					opacity,
					true,
					(at.X - screen.AbsolutePosition.X) / screen.AbsoluteSize.X
				)
				if not exiting then
					local age = t - 0.509 - 0.086 * column
					if crossed(0.587 + delay) then
						play("CardNewTag", 0.98 + 0.116 * column, 0.149)
					end
					highlight(c, age, hues[i])
					bake(
						foilGlitter,
						c * C(0, 0.31, 0),
						3.584,
						(t * 0.333 + i * 0.317) % 1,
						"FFF398",
						0.968 * q * (1 - z)
					)
				end
			end
			if turning and not exiting then
				for j = turning.first, turning.last do
					local slot = first + ((j - turning.first) % visibleCount())
					positions[j] = positions[slot] + V(0, 0, -0.28 - 0.081 * (j - turning.first))
					sizes[j] = 0.67
				end
			end
			if q < 1 then
				left = arc(
					pinch(socket(bob)),
					pose(-1.77, -3.87, -4.76, 6, -19, -12),
					E(t, 0.053, 0.62),
					V(-0.26, 0.072, 0.09)
				)
				right = arc(
					rest(socket(bob)),
					pose(2.83, -3.69, -4.88, 15, 8, 7),
					E(t, 0, 0.54),
					V(0.19, -0.08, 0.157)
				)
				spreadL = 0.233 * E(t, 0, 0.21)
				spreadR = 0.233 * E(t, 0, 0.23)
			end
			collect.Visible = not exiting and t > 0.68 and z < 0.086
			if collect.Visible then
				local pop = E(t, 0.675, 0.965)
				local hover = inside(pointer, {
					collect.AbsolutePosition.X + collect.AbsoluteSize.X * 0.5,
					collect.AbsolutePosition.Y + collect.AbsoluteSize.Y * 0.5,
					collect.AbsoluteSize.X / 2,
					collect.AbsoluteSize.Y / 2,
				})
				buttonHover += ((if hover and not touch then 1 else 0) - buttonHover) * (1 - math.exp(-dt * 18))
				buttonScale.Scale = (0.682 + 0.318 * pop + 0.127 * sin(pi * pop))
					* (1 + 0.058 * buttonHover - (if drag and hover then 0.094 else 0))

				local y = 0.886 + 0.148 * (1 - pop)
				collect.Position = U(if chain then 0.354 else 0.5, y)
				another.Position = U(0.654, y)
			end
			another.Visible = chain and collect.Visible
			previous.Visible = collect.Visible and page > 1
			forwardPage.Visible = collect.Visible and page < pages
			inspectTip.Text = if pages > 1
				then ("Hold to inspect    •    " .. page .. " / " .. pages)
				else "Hold a card to inspect"
			inspectTip.Visible = not exiting and t > 0.91 and z < 0.093
			if exiting and t > 0.976 then
				close("collect")
				return
			end
		end

		reveal.Visible = phase == "Choose" or phase == "Flip" or phase == "Sealed" or phase == "Deal"
		reveal.Caption.Text = if auto then "Skip to results" else "Reveal All"
		if phase == "Sealed" or (phase == "Enter" and t > 1.19) then
			local shown = math.min(total, 4)
			for i = 1, shown do
				positions[i] = pack * C((i - (shown + 1) / 2) * 0.35, -0.12, -0.46)
				sizes[i] = 0.233
			end
		end
		local function attach(cf)
			return view * cf
		end
		if hint.Visible then
			hint.Position = U(0.5, if phase == "Sealed" then 0.133 else 0.129)
		end
		local filmed = phase == "Sealed" or phase == "Deal"
		if phase == "Deal" and t < 0.568 then
			seam(attach(flyStrip(center, t)), 1, E(t, 0.12, 0.494))
		elseif phase == "Enter" or phase == "Sealed" then
			seam(attach(pack), strip, 0)
		else
			seam(off, 0, 0)
		end
		unzip(attach(pack), strip, countTime, dt, if phase == "Deal" then t else nil, filmed)
		if phase == "Sealed" and strip > 0.002 and strip < 0.995 then
			local edge = attach(pack) * C(splitX(strip), lipY, 0.105)
			local gleam = E(strip, 0, 0.057) * (1 - E(strip, 0.936, 1))
			line(edge * V(-0.022, 0, 0), edge * V(0.032, 0, 0), 0.014 * gleam, "FFDFB4", 0.229)
		end
		body.CFrame = lensFrame(attach(pack))
		if paintGlow then
			local power = if phase == "Sealed" then 1 - E(strip, 0, 0.145)
				elseif phase == "Enter" then E(t, 1.28, 1.74) else 0
			glowPlane.CFrame = if power > 0 then lensFrame(attach(pack) * C(0, 0.15, 0.16)) else off
			if power > 0 then
				paintGlow(countTime, power, reduced)
			end
		end
		if hasFoil then
			pouch.CFrame = lensFrame(attach(pack))
			if shine then
				shine(
					attach(pack),
					if pack == off then 0 else countTime,
					strip,
					if phase == "Deal" then E(t, 0.12, 0.91) else 0
				)
			end
		end

		deckRender(view, positions, sizes, countTime, phase, n + 1, t, inspecting, inspectAmount, bottom, first, last)
		L(view, left, spreadL, 14 + spreadL * 16, dt, feedL)
		R(view, right, spreadR, 10 + spreadR * 16 + focus * 13, dt, feedR, curl)

		effects.finish()
		if screen:GetAttribute("Seen") ~= n then
			screen:SetAttribute("Seen", n)
		end
	end
	if not active or not screen.Parent then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	state("Enter")
	Run:BindToRenderStep("PackOpeningShot", Enum.RenderPriority.Last.Value - 2, function(dt)
		local ok, detail = pcall(animate, dt)
		if not ok then
			close("fallback")
			warn("Pocket opening stopped", detail)
		end
	end)
end

-- All mesh construction runs outside the React commit so unmounting a menu
-- while an asynchronous mesh call yields cannot strand a scriptable camera.
function Opening.start(options)
	local handle = { closed = false }
	function handle.cancel()
		if handle.closed then
			return
		end
		if handle.stop then
			handle.stop("cancel")
		else
			handle.closed = true
		end
	end
	task.defer(function()
		if handle.closed then
			return
		end
		local ok, detail = pcall(run, handle, options)
		if not ok and not handle.closed then
			warn("First-person opening fell back to the receipt", detail)
			if handle.stop then
				handle.stop("fallback")
			else
				handle.closed = true
				if handle.world then
					handle.world:Destroy()
				end
				if handle.screen then
					handle.screen:Destroy()
				end
				options.done("fallback", false)
			end
		end
	end)
	return handle
end
return Opening
