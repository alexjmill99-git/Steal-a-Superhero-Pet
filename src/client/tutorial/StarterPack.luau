-- Owner 14 Dec: a preview is never a grant. Only a fresh Choose input commits.
-- Owner 22 Dec: one pet at a time over the player's own base. Powers are tapped.
local R = game:GetService("ReplicatedStorage")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local React = require(R.Packages.React)
local Starters = require(R.Shared.Pets.Starters)
local Catalog = require(R.Shared.Pets.PackCatalog)
local Collection = require(script.Parent.Parent.ui.PetCollection)
local Kits = require(R.Shared.Pets.AbilityKits)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Controller = require(script.Parent.TutorialController)
local ui = script.Parent.Parent.ui
local Card = require(ui.PetCard)
local Icons = require(ui.PetAbilityIcons).BySpecies
local K = require(ui.HudKit)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Sound = require(script.Parent.Parent.feedback.Sound)
local e, offset, rgb = React.createElement, UDim2.fromOffset, Color3.fromHex
local mint, deep = rgb("98FFEA"), rgb("10213F")
local FIRST = 2
local SWIPE = 42 -- pixels of travel that count as a swipe

local function text(value, x, y, w, h, size, extra)
	local props = { TextScaled = true, ZIndex = 12 }
	for key, item in extra or {} do props[key] = item end
	return K.label(value, x, y, w, h, size, props)
end

return function(p)
	local w, h = p.width, p.height
	local u = math.min(w / 1000, h / 562)
	local reduced = Settings.Reduced()
	local selected, setSelected = React.useState(FIRST)
	local move, setMove = React.useState(nil)
	local device, setDevice = React.useState(p.device.Name)
	local shade, setShade = React.useState(1)
	local exit, setExit = React.useState(0)
	local busy, setBusy = React.useState(false)
	local plain, setPlain = React.useState(false)
	local active, pending = React.useRef(FIRST), React.useRef(false)
	local stage, alive = React.useRef(nil), React.useRef(true)
	local last = React.useRef(2)
	local pet = Starters.ById[Starters.Order[selected]]
	local kit = Kits.Get(pet.Id)

	local function focus(i)
		if pending.current or i == active.current then return end
		active.current = i
		last.current = 2
		setSelected(i)
		Sound.Play("UIPackTileSpin")
		if stage.current then stage.current:Select(i) end
	end
	local function shift(step) focus((active.current - 1 + step) % 3 + 1) end
	local function cast(slot)
		if pending.current then return end
		last.current = slot
		setMove(slot)
		if stage.current then stage.current:Cast(slot) end
	end
	local function finish()
		stage.current = nil
		Controller.PackDone()
	end
	local function commit()
		if pending.current or Roles.Snapshot().starter then return end
		pending.current = true
		Controller.Mark("Selected")
		local id = Starters.Order[active.current]
		setBusy(true)
		task.spawn(function()
			local ok, answer = Roles.Request("ChooseStarter", nil, nil, id)
			if not alive.current then return end
			if not ok and not Roles.Snapshot().starter then
				pending.current = false
				setBusy(false)
				require(script.Parent.Parent.feedback.Toasts).Push("error", answer.message or "Try choosing again")
				return
			end
			Controller.Mark("Granted")
			if stage.current then
				stage.current:Leave(finish)
			end
			local start, length = os.clock(), if reduced then 0.1 else 0.24
			repeat
				Run.RenderStepped:Wait()
				if not alive.current then return end
				setExit(math.min(1, (os.clock() - start) / length))
			until os.clock() - start >= length
			if not stage.current then finish() end
		end)
	end
	-- One listener serves the whole visit. It reads the current handlers.
	local actions = React.useRef({})
	actions.current = { shift = shift, cast = cast, commit = commit }

	React.useEffect(function()
		alive.current = true
		-- The movement stick and jump button sit over this screen's controls.
		local pads = game:GetService("GuiService")
		local touch = pads.TouchControlsEnabled
		pads.TouchControlsEnabled = false
		Controller.Mark("Picker")
		R.EchowingNet.TripVisibility:FireServer("Picker")
		-- A lost reply may be followed by a committed snapshot. Release the
		-- picker even if the original animation never got its reply.
		local synced = Roles.Changed:Connect(function(snapshot)
			if alive.current and snapshot.starter and not pending.current then
				Controller.PackDone()
			end
		end)
		task.spawn(function()
			local images = {}
			for _, id in Starters.Order do table.insert(images, Icons[id][1].image) end
			pcall(function() game:GetService("ContentProvider"):PreloadAsync(images) end)
		end)
		task.spawn(function()
			-- The plot is assigned with the profile. Wait briefly for a late one.
			local limit, made = os.clock() + 5, nil
			repeat
				local ok, result = pcall(function()
					return require(script.Parent.PreviewStage).new(Starters.Order, FIRST, function(slot)
						if alive.current then
							if slot then last.current = slot end
							setMove(slot)
						end
					end)
				end)
				if not ok then warn("Starter stage", result) break end
				made = result
				if not made then task.wait(0.1) end
			until made or not alive.current or os.clock() > limit
			if not alive.current then
				if made then made:Stop() end
				return
			end
			if made then
				stage.current = made
				-- A choice made while the plot was loading still wins.
				if active.current ~= FIRST then made:Select(active.current) end
			else
				setPlain(true)
			end
			local start = os.clock()
			repeat
				Run.RenderStepped:Wait()
				if not alive.current then return end
				setShade(1 - math.min(1, (os.clock() - start) / 0.3))
			until os.clock() - start >= 0.3
		end)
		local stick = false
		local keys = { One = 1, Two = 2, Three = 3, Four = 4, Five = 5 }
		local function input(event)
			if game.GuiService.MenuIsOpen or Input:GetFocusedTextBox() then return end
			local key, act = event.KeyCode, actions.current
			if event.UserInputType == Enum.UserInputType.Keyboard then setDevice("Keyboard")
			elseif event.UserInputType.Name:find("Gamepad") then setDevice("Gamepad")
			elseif event.UserInputType == Enum.UserInputType.Touch or event.UserInputType == Enum.UserInputType.MouseButton1 then setDevice("Pointer") end
			if key == Enum.KeyCode.Left or key == Enum.KeyCode.A or key == Enum.KeyCode.DPadLeft then act.shift(-1)
			elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.D or key == Enum.KeyCode.DPadRight then act.shift(1)
			elseif key == Enum.KeyCode.ButtonL1 then act.cast((last.current - 2) % 5 + 1)
			elseif key == Enum.KeyCode.ButtonR1 then act.cast(last.current % 5 + 1)
			elseif keys[key.Name] then act.cast(keys[key.Name])
			elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then act.commit() end
		end
		local began = Input.InputBegan:Connect(input)
		-- Some gamepads go straight from a deflection to InputEnded, skipping
		-- the centered InputChanged event. Rearm once for each new push.
		local released = Input.InputEnded:Connect(function(event)
			if event.KeyCode == Enum.KeyCode.Thumbstick1 then stick = false end
		end)
		local analog = Input.InputChanged:Connect(function(event)
			if event.KeyCode ~= Enum.KeyCode.Thumbstick1 or game.GuiService.MenuIsOpen then return end
			if math.abs(event.Position.X) < 0.35 then stick = false end
			if not stick and math.abs(event.Position.X) >= 0.72 then
				stick = true
				setDevice("Gamepad")
				actions.current.shift(math.sign(event.Position.X))
			end
		end)
		return function()
			alive.current = false
			pads.TouchControlsEnabled = touch
			synced:Disconnect()
			began:Disconnect()
			analog:Disconnect()
			released:Disconnect()
			if stage.current then
				stage.current:Stop()
				stage.current = nil
			end
		end
	end, {})

	local pad = device == "Gamepad"
	-- The Roblox menu and chat tray are visible on-device but are
	-- excluded from Studio's game-only recording. Reserve their actual
	-- top-bar space on phones without shrinking the title.
	local titleX, titleW = w / 2, 640 * u
	if Input.TouchEnabled then
		local safe = game.GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
		if safe.Height <= 430 and safe.Width > 0 then
			local bar = game.GuiService:GetInsetArea(Enum.ScreenInsets.TopbarSafeInsets)
			local x1 = math.clamp((bar.Min.X - safe.Min.X + 8) * w / safe.Width, 0, w * 0.45)
			local x2 = math.clamp((bar.Max.X - safe.Min.X - 8) * w / safe.Width, w * 0.55, w)
			titleW = math.min(titleW, x2 - x1)
			titleX = math.clamp(titleX, x1 + titleW / 2, math.max(x1 + titleW / 2, x2 - titleW / 2))
		end
	end

	-- Dragging anywhere outside the controls swipes. A plain tap on a
	-- neighbour brings it forward.
	local drag = React.useRef(nil)
	local function press(_, event)
		if event.UserInputType == Enum.UserInputType.Touch or event.UserInputType == Enum.UserInputType.MouseButton1 then
			drag.current = { event = event, x = event.Position.X }
		end
	end
	local function lift(node, event)
		local from = drag.current
		if not from or event.UserInputType ~= from.event.UserInputType then return end
		drag.current = nil
		local travel = event.Position.X - from.x
		if math.abs(travel) >= SWIPE then
			shift(if travel < 0 then 1 else -1)
		elseif math.abs(travel) < 12 then
			local k = (event.Position.X - node.AbsolutePosition.X) / math.max(1, node.AbsoluteSize.X)
			if k < 0.36 then shift(-1) elseif k > 0.64 then shift(1) end
		end
	end

	local slide = exit * exit
	local lower = slide * 300 * u
	local mid = h / 2
	local children = {
		Swipe = e("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = true, ZIndex = 2,
			[React.Event.InputBegan] = press, [React.Event.InputEnded] = lift,
		}),
		Heading = text("Choose your starter", titleX - titleW / 2, math.max(6, mid - 272 * u) - slide * 130 * u, titleW, 46 * u, 42),
		Sub = text("You can collect all three as you play", titleX - titleW / 2, math.max(6, mid - 272 * u) + (48 - slide * 130) * u, titleW, 21 * u, 19,
			{ TextColor3 = rgb("DAF6FF") }),
	}

	-- Chevrons name the neighbour they bring forward.
	for _, side in { -1, 1 } do
		local other = Starters.ById[Starters.Order[(selected - 1 + side) % 3 + 1]]
		local bw, bh = 150 * u, 52 * u
		local x = if side < 0 then 26 * u else w - 26 * u - bw
		children[if side < 0 then "Previous" else "Next"] = e("TextButton", {
			Text = "", AutoButtonColor = false, Selectable = false, BackgroundTransparency = 1, ZIndex = 12,
			Position = offset(x + side * slide * 240 * u, mid - 34 * u), Size = offset(bw, bh),
			[React.Event.Activated] = function() shift(side) end,
		}, {
			Plate = K.plate(rgb("436EAA"), 11 * u, true),
			Arrow = text(if side < 0 then "‹" else "›", if side < 0 then 6 * u else bw - 36 * u, -6 * u, 30 * u, 56 * u, 40),
			Name = text(other.Name, if side < 0 then 38 * u else 10 * u, 12 * u, bw - 48 * u, 28 * u, 20),
		})
	end

	local y = mid + 56 * u + lower
	-- Bright ground and daylight sit under these labels. Shade only their band.
	children.Floor = e("Frame", {
		Position = offset(-w / 2, mid + 20 * u), Size = offset(w * 2, h), BorderSizePixel = 0,
		BackgroundColor3 = deep, BackgroundTransparency = 0.1 + 0.9 * exit, ZIndex = 3,
	}, {
		Fade = e("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.22, 0.45), NumberSequenceKeypoint.new(1, 0.15),
		}) }),
	})
	children.Name = text(pet.Name, w / 2 - 240 * u, y, 480 * u, 44 * u, 40, { TextColor3 = mint })
	children.Rarity = text(string.upper(pet.Rarity), w / 2 - 120 * u, y + 43 * u, 240 * u, 19 * u, 17,
		{ TextColor3 = rgb(Collection.rims[pet.Rarity]) })

	-- Five powers, then the name and unlock level of the one being shown.
	local shown = move or last.current
	local size, gap = 56 * u, 8 * u
	local infoW = 216 * u
	local rowW = 5 * size + 4 * gap + 12 * u + infoW
	local strip = {}
	for n, item in kit.bySlot do
		local icon = Icons[pet.Id][n]
		strip["Move" .. n] = e("TextButton", {
			Text = "", AutoButtonColor = false, Selectable = false, BackgroundTransparency = 0.12, BackgroundColor3 = deep,
			Position = offset(10 * u + (n - 1) * (size + gap), 8 * u), Size = offset(size, size), ZIndex = 8,
			[React.Event.Activated] = function() cast(n) end,
		}, {
			Art = e("ImageLabel", {
				Image = icon.image, ImageRectOffset = icon.offset, ImageRectSize = icon.rectSize,
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 8,
			}, { Round = K.corner(9 * u) }),
			Edge = K.stroke(if move == n then mint else rgb("4C7DB8"), if move == n then 3 else 1.5),
			Round = K.corner(9 * u),
			Level = if item.level > 1 then text("Lv " .. item.level, 0, size - 19 * u, size, 20 * u, 15, { TextColor3 = rgb("FFDE76") }) else nil,
			Key = if device == "Keyboard" then text(tostring(n), 3 * u, 1 * u, 16 * u, 18 * u, 14, { TextXAlignment = Enum.TextXAlignment.Left }) else nil,
		})
	end
	local row = Kits.Row(kit, shown)
	local infoX = 10 * u + 5 * size + 4 * gap + 12 * u
	strip.Name = text(row.name, infoX, 9 * u, infoW - 18 * u, 28 * u, 23, { TextXAlignment = Enum.TextXAlignment.Left })
	strip.Unlock = text(
		if shown == 5 then "Ultimate · Pet Lv " .. row.level elseif row.level > 1 then "Unlocks at Pet Lv " .. row.level else "Ready from the start",
		infoX, 39 * u, infoW - 18 * u, 21 * u, 17, { TextColor3 = mint, TextXAlignment = Enum.TextXAlignment.Left })
	strip.Round = K.corner(13 * u)
	strip.Edge = K.stroke(rgb("152239"), 2)
	children.Powers = K.frame((w - rowW) / 2, y + 68 * u, rowW, size + 16 * u, strip, {
		BackgroundTransparency = 0.18, BackgroundColor3 = deep, ZIndex = 7, Active = true,
	})
	children.Hint = if pad then text(K.padLabel("ButtonL1") .. " " .. K.padLabel("ButtonR1") .. "  Powers",
		(w + rowW) / 2 + 12 * u, y + 92 * u, 130 * u, 24 * u, 17) else nil

	children.Choose = e("TextButton", {
		Position = offset(w / 2 - 193 * u, y + 150 * u), Size = offset(386 * u, 64 * u),
		Selectable = false, Text = "", BackgroundTransparency = 1, ZIndex = 12,
		[React.Event.Activated] = commit,
	}, {
		Plate = K.plate(if busy then K.colors.Disabled else rgb("64DB58"), 12 * u, true),
		Title = text((if pad then K.padLabel("ButtonA") .. "   " else "") .. "Choose " .. pet.Name, 12 * u, 10 * u, 362 * u, 42 * u, 34),
	})
	if plain then
		-- No plot or rig on this device: the printed card keeps the choice usable.
		local cardH = 262 * u
		children.Card = K.frame(w / 2 - cardH * 0.4, mid - 212 * u, cardH * 0.8, cardH, {
			Print = Card.face({ id = Catalog.ViewKey(pet.Id), w = cardH * 0.8, h = cardH, x = 0, y = 0, selected = true, level = 1, animateAbility = not reduced }, {}),
		}, { ZIndex = 5 })
	end
	if shade > 0 or plain then
		-- Extend under the cutout and home indicator so nothing shows around it.
		local g = math.max(w, h)
		children.Shade = K.frame(-g, -g, w + 2 * g, h + 2 * g, nil, {
			BackgroundColor3 = rgb("101D34"), BackgroundTransparency = if plain then 0 else 1 - shade, ZIndex = if plain then 1 else 40,
		})
	end
	return K.frame(0, 0, w, h, children, { ZIndex = 22 })
end
