local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local F = require(script.Parent.HudFixtures)
local G = require(script.Parent.HudGroups)
local Review = require(script.Parent.HudReview)
local Collection = require(script.Parent.PetCollection)
local AbilityIcons = require(script.Parent.PetAbilityIcons)
local Foil = require(script.Parent.DispatchFoil)
local Holo = require(script.Parent.PetHolo)
local Ability = require(script.Parent.PetCardAbility)
local packTextures = require(script.Parent.PackRevealTextures)
local wrapperTextures = require(script.Parent.WorldOnePackAssets)
local Binder = require(script.Parent.PetBinder)
local Destinations = require(script.Parent.HudDestinations)
local Roles = require(script.Parent.Parent.controllers.PetRoleController)
local Combat = require(script.Parent.Parent.controllers.BatCombatController)
local RolePanel = require(script.Parent.PetRolePanel)
local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)
local Tuning = require(game.ReplicatedStorage.Shared.CompanionTuning)
local bat = require(game.ReplicatedStorage.Shared.Pets.Echowing)
local Progression = require(game.ReplicatedStorage.Shared.Progression)
local e = React.createElement
local c = K.colors

local Pointer = require(script.Parent.HudPointer)
local Store = require(script.Parent.Parent.feedback.Store)

-- Toasts is written by another slice; resolve it lazily and fall back to the local label.
local toastsModule
local function resolveToasts()
	if toastsModule then
		return toastsModule
	end
	local folder = script.Parent.Parent:FindFirstChild("feedback")
	local module = folder and folder:FindFirstChild("Toasts")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" and type(result.Push) == "function" then
			toastsModule = result
		end
	end
	return toastsModule
end

return function()
	local bounds, setBounds = React.useState(Vector2.new(1280, 720))
	local fixture, setFixture = React.useState("Live")
	local reviewCollection, setCollection = React.useState(function()
		return Collection.new(F.read("First plot"))
	end)
	local snapshot, setSnapshot = React.useState(Roles.Snapshot)
	local liveMoves = Starters.Get(snapshot.species).Moves
	local live = fixture == "Live"
	local collection = if live then Roles.Collection(snapshot) else reviewCollection
	local account, setAccount = React.useState({})
	local backHandler = React.useRef(nil)
	local binderTab = React.useRef("Pets")
	React.useEffect(function()
		task.spawn(function()
			local content = { AbilityIcons.Image, Foil.body, Foil.seal, Foil.curl }
			for _, uri in Holo.initialImages() do
				table.insert(content, uri)
			end
			for _, uri in Ability.initialImages() do
				table.insert(content, uri)
			end
			-- Shop card art, so a counter's panel never opens on blank cards.
			local cosmetic = require(game.ReplicatedStorage.Shared.CosmeticArt)
			for _, uri in cosmetic.Card do
				table.insert(content, uri)
			end
			local atlases = {}
			for _, textures in { packTextures, wrapperTextures } do
				for _, uri in textures do
					local image = Instance.new("ImageLabel")
					image.Image = uri
					table.insert(atlases, image)
					table.insert(content, image)
				end
			end
			local provider = game:GetService("ContentProvider")
			pcall(provider.PreloadAsync, provider, content)
			for _, image in atlases do
				image:Destroy()
			end
		end)
	end, {})
	local stepOverride, setStep = React.useState(0)
	local routes, setRoutes = React.useState({})
	local feedback, setFeedback = React.useState("")
	local times, setTimes = React.useState({})
	local now, setNow = React.useState(os.clock())
	local alternate, setAlternate = React.useState(false)
	local streakEnd, setStreakEnd = React.useState(0)
	local focusBefore = React.useRef(nil)
	local overlayRoot = React.useRef(nil)
	local expiry = React.useRef(0)
	local offerStart = React.useRef(os.clock())
	local s = F.read(fixture)
	for key, value in account.stats or {} do
		s[key] = value
	end
	s.petLevel = if collection.primary then collection.pets[collection.primary].level else 0
	local route = if live and snapshot.ready and not snapshot.owned then "Starter" else routes[#routes]
	local step = if live then 0 elseif stepOverride > 0 then stepOverride else s.step
	if live then
		s.petLevel = if snapshot.owned then snapshot.level else 0
		s.paired = snapshot.role == "Primary"
		local player = game.Players.LocalPlayer
		local downCount, firstDown = 0, nil
		for _, id in Starters.CombatOrder do
			if (player:GetAttribute("PetTeamSlot" .. id) or 0) > 0 and player:GetAttribute("PetDown" .. id) then
				downCount += 1
				firstDown = firstDown or id
				if id == snapshot.species then
					s.paired = false
				end
			end
		end
		if firstDown then
			local subject = if downCount > 1 then string.format("%d pets", downCount) else Starters.Get(firstDown).Name
			if player:GetAttribute("PetHealingAtHome") then
				local hp = player:GetAttribute("PetHP" .. firstDown) or 0
				s.petStatus = if downCount == 1
					then string.format("%s healing  ·  %d%%", subject, math.floor(hp * 100 / Tuning.MaxHealth))
					else subject .. " healing at home"
			else
				s.petStatus = subject .. " down  ·  Return to your plot"
			end
		end
		s.power, s.cash = snapshot.power or 0, snapshot.cash or 0
		s.level, s.xp = snapshot.playerLevel or 1, snapshot.xp or 0
		s.goal = bat.LevelCost(s.level)
		-- Rebirth tile: completed rebirths and progress toward the next required level.
		s.rebirth = snapshot.rebirths or 0
		s.percent = math.min(100, math.floor(100 * s.level / Progression.RebirthLevel(s.rebirth)))
		local character = game.Players.LocalPlayer.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		if human then
			s.hp, s.maxHp = math.ceil(human.Health), human.MaxHealth
		end
	end
	local compact = bounds.X < 700 or (bounds.Y < 560 and (UIS.TouchEnabled or bounds.X < 950))
	local scale = if compact then math.clamp(bounds.X / 640, 0.82, 1) else math.clamp(bounds.Y / 720, 0.67, 2.8)
	local w, h = bounds.X / scale, bounds.Y / scale

	local function open(name)
		if name == "Pets" then
			binderTab.current = "Pets"
		end
		if #routes == 0 then
			focusBefore.current = GuiService.SelectedObject
		end
		local nextRoutes = table.clone(routes)
		table.insert(nextRoutes, name)
		setRoutes(nextRoutes)
	end
	local function back()
		local nextRoutes = table.clone(routes)
		table.remove(nextRoutes)
		setRoutes(nextRoutes)
	end
	local function closeAll()
		setRoutes({})
	end
	local function toast(message)
		local Toasts = resolveToasts()
		if Toasts then
			Toasts.Push("error", message, { code = "Local" })
			return
		end
		expiry.current = os.clock() + 1.55
		setFeedback(message)
	end
	local function cast(i)
		if route then
			return
		end
		if live then
			if s.petLevel < liveMoves[i].level then
				toast("Unlocks at species Lv " .. liveMoves[i].level)
			else
				Combat.Cast(i)
			end
			return
		end
		local move = F.moves[i]
		if s.petLevel < move.level then
			toast(if s.petLevel == 0 then "Equip a primary pet" else "Unlocks at species Lv " .. move.level)
			return
		end
		local at = os.clock()
		if (times[i] or 0) > at then
			return
		end
		local newTimes = table.clone(times)
		newTimes[i] = at + move.seconds
		setTimes(newTimes)
		if fixture == "Field" or fixture == "Guardian" then
			setStreakEnd(at + 4)
		end
		setNow(at)
		if i == 1 and s.petLevel > 0 then
			setAlternate(not alternate)
			toast(if alternate then Collection.species[collection.primary].moves[1] else "Trainer strike")
		elseif i == 2 and collection.primary then
			toast(Collection.species[collection.primary].moves[2])
		else
			toast(move.name)
		end
	end
	local function changeFixture(name)
		setFixture(name)
		setCollection(Collection.new(F.read(name)))
		setAccount({})
		setStep(0)
		setTimes({})
		setFeedback("")
		setAlternate(false)
		setStreakEnd(0)
		offerStart.current = os.clock()
		setNow(os.clock())
		closeAll()
	end
	React.useEffect(function()
		local changed = Roles.Changed:Connect(function()
			setSnapshot(Roles.Snapshot())
		end)
		local opened = Roles.Opened:Connect(function(name)
			setFixture("Live")
			setRoutes({ name })
		end)
		setSnapshot(Roles.Snapshot())
		return function()
			changed:Disconnect()
			opened:Disconnect()
		end
	end, {})
	local _, bumpHealth = React.useState(0)
	React.useEffect(function()
		-- Humanoid health lands in chunks; redraw the numerals the frame it changes, not on the next tick.
		local connection = Store.On("hp", function()
			bumpHealth(function(n)
				return n + 1
			end)
		end)
		return function()
			connection.Disconnect()
		end
	end, {})
	React.useEffect(function()
		Combat.SetMenuOpen(not live or route ~= nil or not snapshot.owned)
	end, { live, route or false, snapshot.owned })
	React.useEffect(function()
		if route and overlayRoot.current and (focusBefore.current or UIS.GamepadEnabled) then
			local close = overlayRoot.current:FindFirstChild("Close", true)
			if close then
				GuiService.SelectedObject = close
			end
		elseif not route and focusBefore.current then
			if focusBefore.current.Parent then
				GuiService.SelectedObject = focusBefore.current
			end
			focusBefore.current = nil
		end
	end, { route or false })
	React.useEffect(function()
		if not (live or s.mature or feedback ~= "" or next(times) or streakEnd > 0) then
			return
		end
		local active = true
		task.spawn(function()
			while active do
				local at = os.clock()
				setNow(at)
				if streakEnd > 0 and at >= streakEnd then
					setStreakEnd(0)
				end
				if feedback ~= "" and at >= expiry.current then
					setFeedback("")
				end
				local remaining = false
				for _, deadline in times do
					remaining = remaining or deadline > at
				end
				if not remaining and next(times) then
					setTimes({})
				end
				task.wait(if live or remaining or streakEnd > at then 0.1 else 0.5)
			end
		end)
		return function()
			active = false
		end
	end, { live, s.mature, feedback, times, streakEnd })
	React.useEffect(function()
		local conn = UIS.InputBegan:Connect(function(input, handled)
			if route then
				if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Backspace then
					if backHandler.current then
						backHandler.current()
					else
						back()
					end
				end
				return
			end
			if live or handled or UIS:GetFocusedTextBox() then
				return
			end
			local map =
				{ E = 2, F = 3, R = 4, T = 5, ButtonR2 = 1, ButtonL1 = 2, ButtonR1 = 3, DPadLeft = 4, DPadRight = 5 }
			local i = if input.UserInputType == Enum.UserInputType.MouseButton1 then 1 else map[input.KeyCode.Name]
			if i then
				cast(i)
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, { routes, times, alternate, fixture, collection })

	local remaining = {}
	if live then
		for i in liveMoves do
			remaining[i] = math.max(0, Combat.GetDeadline(i) - workspace:GetServerTimeNow())
		end
	end
	for i, deadline in times do
		remaining[i] = math.max(0, deadline - now)
	end
	local hpWidth = if compact then math.min(205, w * 0.42) else math.clamp(w * 0.188, 233, 345)
	local xpWidth = if compact then math.min(256, w * 0.48) else math.clamp(w * 0.465, 465, 940)
	local xpHeight = if compact then 19 elseif w / h > 2.1 then 62 else 48
	local xpY = h - xpHeight - (if compact then 4 elseif s.mature then 48 else 10)
	local bottomX = if compact then w - 179 else (w - 289) / 2
	local bottomY = if compact then h - 189 else xpY - 109
	local leftX = if compact then 10 else math.clamp(w * 0.024, 16, 44)
	local controls = {
		Guide = if step > 0 and not route then e(Pointer, { step = step, key = tostring(step) }) else nil,
		Nav = G.navigation(
			s,
			leftX,
			if compact then 56 else (h - 364) / 2 + 8,
			compact,
			open,
			live,
			snapshot.packCount or 0
		),
		Top = G.top(
			s,
			(w - hpWidth) / 2,
			if compact then 6 else 13,
			hpWidth,
			compact,
			step,
			if not resolveToasts() and feedback ~= "" then feedback else nil
		),
		Moves = G.actions(
			s,
			{ compact = compact, x = bottomX, y = bottomY },
			cast,
			remaining,
			alternate,
			if live then liveMoves else nil,
			if live then Combat.SetBasicHeld else nil
		),
		Progress = e(G.Progress, {
			s = s,
			x = (w - xpWidth) / 2,
			y = xpY,
			w = xpWidth,
			h = xpHeight,
			compact = compact,
			open = open,
			live = live,
		}),
	}
	if live then
		controls.Boss = e(G.BossHud, {
			live = true,
			w = w,
			compact = compact,
			barW = math.min(w * 0.6, hpWidth + 80),
			barY = if compact then 72 else 96,
			bannerY = h * (if compact then 0.5 else 0.58),
		})
	end
	-- The kill-streak counter now lives in the world over the avatar (feedback/Floaters, F4).
	if fixture == "High Power" or collection.powerUntil then
		local elapsed = math.max(0, math.floor(now - offerStart.current))
		for i, kind in { "Power", "Health" } do
			local seconds = if i == 1 and collection.powerUntil
				then math.ceil(collection.powerUntil - now)
				else (if fixture == "High Power" then ({ 300, 216 })[i] - elapsed else 0)
			if seconds > 0 then
				local left = if compact then w / 2 - 87 else w / 2 + 165
				local top = if compact then xpY - 58 else bottomY + 8
				controls[kind .. "Buff"] = K.frame(left + (i - 1) * 84, top, 79, 25, {
					Face = K.plate(c.Deep, 8, false),
					Icon = K.icon(kind, 0, 1, 23, 23),
					Time = K.label(string.format("%d:%02d", math.floor(seconds / 60), seconds % 60), 24, 0, 51, 25, 14),
				})
			end
		end
	end
	if live then
		-- Active tonic timers (server deadlines published by PetRoleManager), beside the action row.
		local player = game.Players.LocalPlayer
		local serverTime = workspace:GetServerTimeNow()
		local shown = 0
		for _, potion in Progression.Potions do
			local deadline = player:GetAttribute(string.upper(string.sub(potion.id, 1, 1)) .. string.sub(potion.id, 2) .. "PotionUntil")
			local seconds = if type(deadline) == "number" then math.ceil(deadline - serverTime) else 0
			if seconds > 0 then
				local left = if compact then w / 2 - 128 else w / 2 + 165
				local top = if compact then xpY - 58 else bottomY + 8
				controls[potion.id .. "Tonic"] = K.frame(left + shown * 86, top, 82, 25, {
					Face = K.plate(potion.colors[2]:Lerp(K.ink, 0.45), 8, false),
					Icon = K.icon(if potion.effect == "Luck" then "Rewards" else potion.effect, 0, 1, 23, 23),
					Time = K.label(string.format("%d:%02d", seconds // 60, seconds % 60), 24, 0, 54, 25, 14),
				})
				shown += 1
			end
		end
	end
	for i, name in { "Settings", "Codes" } do
		local bw = if compact then 44 else 82
		local bh = if compact then 44 else 30
		controls[name] = K.button(name, w - 12 - (3 - i) * (bw + 6), if compact then 4 else 8, bw, bh, c.Deep, {
			Icon = K.icon(
				name,
				if compact then 7 else 4,
				if compact then 7 else 2,
				if compact then 30 else 26,
				if compact then 30 else 26
			),
			Title = if compact then nil else K.label(name, 29, 0, bw - 31, bh, 13),
		}, function()
			open(name)
		end, 12)
	end
	if s.mature then
		if compact then
			controls.Boosts = K.button(
				"Boosts",
				w - 91,
				58,
				76,
				44,
				c.Shop,
				{ Title = K.label("Boosts", 0, 0, 76, 44, 16) },
				function()
					open("Boosts")
				end
			)
		else
			local seconds = math.max(0, 1628 - math.floor(now - offerStart.current))
			controls.Offers =
				G.offers(w - 155, (h - 262) / 2, open, string.format("%d:%02d", math.floor(seconds / 60), seconds % 60))
		end
	end
	local layers = {
		Scale = e("UIScale", { Scale = scale }),
		Controls = K.frame(0, 0, w, h, controls, { Interactable = not route, SelectionGroup = true }),
		Overlay = e(
			"Frame",
			{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 20, ref = overlayRoot },
			{
				Route = if route
					then e(
						if route == "Pen" or route == "Starter"
							then RolePanel
							elseif route == "Pets" then Binder
							elseif Destinations.routes[route] then Destinations.View
							else Review,
						{
							key = route,
							route = route,
							compact = compact,
							collection = collection,
							roleSnapshot = if live then snapshot else nil,
							setCollection = setCollection,
							account = account,
							setAccount = setAccount,
							backHandler = backHandler,
							binderTab = binderTab,
							width = w,
							height = h,
							state = s,
							fixture = fixture,
							open = open,
							back = back,
							nextFixture = changeFixture,
							nextStep = function()
								setStep(step % #F.steps + 1)
								closeAll()
							end,
						}
					)
					else nil,
			}
		),
	}
	return e(React.Fragment, nil, {
		ExpeditionHUD = e("ScreenGui", {
			ResetOnSpawn = false,
			DisplayOrder = 5,
			ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		}, {
			SafeArea = e("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				[React.Change.AbsoluteSize] = function(node)
					setBounds(node.AbsoluteSize)
				end,
			}, {
				Canvas = K.frame(0, 0, w, h, layers),
			}),
		}),
	})
end
