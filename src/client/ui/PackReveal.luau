local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ContentProvider = game:GetService("ContentProvider")
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local C = require(script.Parent.PetCollection)
local exclusivePacks = {}
for _, pack in require(game.ReplicatedStorage.WorldOneBalance).exclusivePacks do
	exclusivePacks[pack.name] = true
end
local Art = require(script.Parent.PackRevealArt)
local Holo = require(script.Parent.PetHolo)
local Card = require(script.Parent.PetCard)
local Fx = require(script.Parent.PackRevealFx)
local Motion = require(script.Parent.PackRevealMotion)
local Settings = require(script.Parent.Parent.feedback.Settings)
local Foil = require(script.Parent.DispatchFoil)
local Contract = require(game.ReplicatedStorage.Shared.Net.FeedbackContract)
local e = React.createElement
local offset = UDim2.fromOffset
local feedback = script.Parent.Parent:FindFirstChild("feedback")
local function optional(name)
	local module = feedback and feedback:FindFirstChild(name)
	if not module then
		return nil
	end
	local loaded, result = pcall(require, module)
	return if loaded then result else nil
end
local Sound = require(script.Parent.Parent.feedback.Sound)
local Flags, Store, Flights = optional("Flags"), optional("Store"), optional("Flights")
local center = Vector2.new(0.5, 0.5)
local full = UDim2.fromScale(1, 1)
local REVEAL_CARD_ASPECT = Card.packAspect
local rarityOrder = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6,
	Exclusive = 11, God = 7, Secret = 8, Cosmic = 9, Ancient = 10, Sovereign = 11, Apex = 11, Clan = 11, Limited = 11,
	Creator = 11, Developer = 11, Admin = 11, Exotic = 11 }

local function reviewResults(pack, quantity, pets)
	local results, seen = {}, {}
	for _ = 1, quantity do
		for _, id in C.previewDraws(pack) do
			local row = pets[id]
			table.insert(results, {
				id = id,
				rarity = C.species[id].rarity,
				new = not row and not seen[id],
				level = if row then row.level else 1,
			})
			seen[id] = true
		end
	end
	return results
end

-- One-shot cancellation is generation-checked by Sound.PlayLayers, even if the UI
-- pool reuses a voice between a card turn and a later skip.
local function play(s, name, volume, pitch)
	table.insert(s.voices, Sound.PlayLayers({ { cue = name, volume = volume, pitch = pitch } }))
end

-- Pack-only pool on the UI bus. BagSnap mixes the CC0 recordings by
-- Soundburst (Freesound 632768) and lmbubec (118808).
local samples = {
	BagSnap = "rbxassetid://115359313213148",
	Clack = "rbxassetid://111710728997323",
	Gilt = "rbxassetid://99402852114617",
	Crown = "rbxassetid://85630773852114",
}

-- Each special label has its own performance even when it shares the top rank.
-- Epic is Freesound CC0 (studentsimf 769850). Legendary and above use Qwen3-TTS.
-- Keep all voices at their recorded pitch and tempo.
local calls = {
	Epic = "rbxassetid://117715844241316",
	Legendary = "rbxassetid://105446212387365",
	Mythic = "rbxassetid://82874695582351",
	God = "rbxassetid://123694542371437",
	Secret = "rbxassetid://111013462880304",
	Cosmic = "rbxassetid://127064554062456",
	Ancient = "rbxassetid://111121434299649",
	Exclusive = "rbxassetid://128493961068398",
	Sovereign = "rbxassetid://109542898887982",
	Apex = "rbxassetid://92835742777139",
	Clan = "rbxassetid://102136233850087",
	Limited = "rbxassetid://124474345484462",
	Creator = "rbxassetid://78973780314999",
	Developer = "rbxassetid://98662601213842",
	Admin = "rbxassetid://89031649273298",
	Exotic = "rbxassetid://90799571735578",
}

local chimePitch = { 0.75, 1, 1.26, 1.5 }
local launchPitch = { 0.5, 0.63, 0.75, 1 }

local function accent(s, name, gain, pitch)
	local pool = s.accents and s.accents[name]
	if not pool then return end
	pool.cursor = pool.cursor % #pool + 1
	local voice = pool[pool.cursor]
	voice.Volume, voice.PlaybackSpeed = gain, pitch or 1
	voice.TimePosition = if name == "BagSnap" then math.max(0, 0.264 - s.releaseAt * voice.PlaybackSpeed) else 0
	voice:Play()
end

local function announce(s, rarity, rank)
	local voice = s.calls and s.calls[rarity]
	if not voice then return end
	-- Manual flips can land together. Give the higher tier the line.
	if s.speaker and s.speaker.IsPlaying then
		if s.speakerRank > rank then return end
		s.speaker:Stop()
	end
	s.speaker, s.speakerRank = voice, rank
	-- Masters share a level. Leave extra space for the Epic chime and Legendary brass.
	voice.Volume = if rank == 4 then 1.04 elseif rank == 5 then 1.12 else 1.18
	voice.TimePosition = 0
	voice:Play()
end

local function stopPeel(s)
	if s.peel then
		s.peel.Stop(0.04)
		s.peel = nil
	end
end

local function stopSequence(s)
	stopPeel(s)
	if s.speaker then
		s.speaker:Stop()
		s.speaker = nil
	end
	for _, pool in s.accents or {} do
		for i = 1, #pool do
			pool[i]:Stop()
		end
	end
	for _, cancel in s.voices do
		cancel()
	end
	table.clear(s.voices)
	if s.releaseMusic then
		s.releaseMusic(0.12)
		s.releaseMusic = nil
	end
end

local function beginTurn(s, i, now)
	s.flips[i] = now
	s.lastFlip = now
	local tier = Motion.tier(s.draws[i].rarity)
	-- A dry pickup on touch. Leave the last tenth of the heavy turn silent.
	accent(s, "Clack", 0.43, 1.12)
	play(s, "CardDeal", 0.57, 1.35)
	if tier == 3 then
		play(s, "LegendaryTell", 0.91, 0.72)
	elseif s.draws[i].rarity == "Epic" then
		play(s, "LegendaryTell", 0.59, 1.12)
	elseif tier == 2 then
		play(s, "PackRibbon", 0.42, 1.12)
	end
end

local function soundFace(s, rarity, now)
	local rank = rarityOrder[rarity] or 1
	-- Give each face one dominant voice. Mythic already includes the low hit and choir.
	play(s, "CardFlipCommon", if rank == 1 then 0.74 else 0.92, if rank == 2 then 1.12 else 1)
	if rank < 5 then
		accent(s, "Gilt", 0.20 + rank * 0.055, chimePitch[rank])
	else
		accent(s, "Crown", if rank > 5 then 0.32 else 0.41)
	end
	if rank == 2 then
		play(s, "PackMouthLight", 0.32, 1.25)
	elseif rank == 3 or rank == 4 then
		play(s, "CardFlipRare", if rank == 4 then 1 else 0.85, if rank == 4 then 1.12 else 1)
		if rank == 4 then
			announce(s, rarity, rank)
		end
	elseif rank >= 5 then
		announce(s, rarity, rank)
		if rank > 5 then
			play(s, "MythicFlip", 0.28)
		else
			play(s, "LegendaryFlip", 0.45)
		end
		if not s.releaseMusic then
			s.releaseMusic = Sound.HoldDuck("Music", 0.5012 - 0.02 * (rank - 5), 0.06)
		end
		s.musicUntil = now + (if rank > 5 then 4 else 2.5)
	end
end

local function targetButton(x, y, w, h, active, action, events)
	local props = {
		AnchorPoint = center,
		Position = offset(x, y),
		Size = offset(w, h),
		Text = "",
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Visible = active,
		[React.Event.Activated] = action,
		ZIndex = 8,
	}
	for k, v in events or {} do
		props[k] = v
	end
	return e("TextButton", props)
end

local function Classic(p)
	local root = React.useRef(nil)
	local session = React.useRef(nil)
	local stage, setStage = React.useState("Sealed")
	local page, setPage = React.useState(1)
	if not session.current then
		session.current = {
			phase = "Sealed",
			since = os.clock(),
			born = os.clock(),
			pull = 0,
			-- `shown` trails `pull` so pointer steps never reach the foil.
			shown = 0,
			velocity = 0,
			lift = {},
			direction = 1,
			flips = {},
			sounded = {}, edged = {}, tagged = {}, voices = {}, ejected = 0, dealtCards = 0,
			draws = p.draws or reviewResults(p.pack, p.quantity, p.collection.pets),
		}
	end
	local s = session.current
	local w, h = p.width, p.height
	-- The observatory and full-screen washes extend behind hardware cutouts.
	-- Card positions, hitboxes and return-flight calculations stay in safe space.
	local screen = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local safe = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
	local unitX, unitY = w / math.max(1, safe.Width), h / math.max(1, safe.Height)
	local safeOrigin = safe.Min - screen.Min
	-- Cover half of the strongest shake plus fractional UIScale rounding.
	local overscan = math.ceil(6 * h / 720 + 2 * math.max(unitX, unitY))
	local bx = -math.ceil(safeOrigin.X * unitX) - overscan
	local by = -math.ceil(safeOrigin.Y * unitY) - overscan
	local washWidth = math.ceil(screen.Width * unitX) + 2 * overscan
	local washHeight = math.ceil(screen.Height * unitY) + 2 * overscan
	React.useLayoutEffect(function()
		local screenGui = root.current and root.current:FindFirstAncestorWhichIsA("ScreenGui")
		if not screenGui then
			return
		end
		local clipped = screenGui.ClipToDeviceSafeArea
		screenGui.ClipToDeviceSafeArea = false
		return function()
			if screenGui.Parent then
				screenGui.ClipToDeviceSafeArea = clipped
			end
		end
	end, {})
	local perPage = if p.compact then 1 elseif p.draws then math.min(#s.draws, 4) else #C.previewDraws(p.pack)
	local pages = math.ceil(#s.draws / perPage)
	local shownPage = math.min(page, pages)
	local start = (shownPage - 1) * perPage
	local gap = math.max(9, h * 0.017)
	-- Reserve the side gutters from the four-card reference so the outer bursts have room.
	local rowWidth = if perPage == 4 then w * 0.76 else w - 34
	local cw, ch = Card.fit(
		(rowWidth - (perPage - 1) * gap) / perPage,
		h * (if p.compact then 0.55 else 0.585),
		REVEAL_CARD_ASPECT
	)
	local packHeight = math.min(h * 0.62, h - 88, (w - 32) / Foil.aspect)
	local packWidth = packHeight * Foil.aspect
	local x, y = w / 2, h * 0.524
	local group = perPage * cw + (perPage - 1) * gap
	local function columnX(j)
		return (w - group + cw) / 2 + (j - 1) * (cw + gap)
	end

	local hw, hh = math.min(w * 0.61, h * 1.04), math.clamp(h * 0.093, 28, 85)
	local shownCount = math.max(1, math.min(perPage, #s.draws - start))

	local function transition(nextStage)
		s.phase = nextStage
		s.since = os.clock()
		setStage(nextStage)
		if nextStage == "Receipt" then
			play(s, "PackReceipt")
		end
	end
	-- The starter pack stays sealed until its grant has committed. Kept on the session because the
	-- drag handler below is bound once and would otherwise read the first render's props.
	s.locked = p.locked == true
	local function tear()
		if s.phase ~= "Sealed" then
			return
		end
		if s.locked then
			-- Remember one opening gesture, never a grant or a purchase request.
			s.waitingToOpen = true
			return
		end
		s.waitingToOpen = nil
		stopPeel(s)
		s.drag = nil
		s.torn = s.shown
		s.releaseAt = Motion.tear * (1 - s.shown)
		-- The recorded seam breaks 264 ms into the sample. A drag can finish sooner.
		accent(s, "BagSnap", 0.86, math.clamp(0.264 / math.max(s.releaseAt, 0.01), 1, 1.24))
		transition("Deal")
		if (p.quantity or 1) >= 10 or exclusivePacks[p.pack] then
			play(s, "PackDrumroll")
		end
	end
	React.useEffect(function()
		if not s.locked and s.waitingToOpen then
			tear()
		end
	end, { s.locked })
	local function flip(i)
		if s.phase == "Choose" and not s.flips[i] then
			beginTurn(s, i, os.clock())
		end
	end
	local function revealAll(skipToReceipt)
		if skipToReceipt == true or s.phase == "Auto" then
			stopPeel(s)
			s.drag = nil
			stopSequence(s)
			s.caption = nil
			play(s, "SkipOpening")
			for i = 1, #s.draws do
				s.flips[i] = os.clock() - Motion.encoreDuration - 2
				s.sounded[i] = true
				s.tagged[i] = true
			end
			transition("Receipt")
		elseif s.phase == "Choose" then
			stopSequence(s)
			play(s, "RevealAll")
			-- Each page turns from its lowest rarity up, so the best card lands last.
			local order = {}
			for i = 1, #s.draws do
				if not s.flips[i] then
					table.insert(order, i)
				end
			end
			table.sort(order, function(a, b)
				local pageA, pageB = math.ceil(a / perPage), math.ceil(b / perPage)
				if pageA ~= pageB then
					return pageA < pageB
				end
				local rankA, rankB = rarityOrder[s.draws[a].rarity] or 1, rarityOrder[s.draws[b].rarity] or 1
				if rankA ~= rankB then
					return rankA < rankB
				end
				return a < b
			end)
			s.auto = order
			transition("Auto")
			s.nextFlip = os.clock()
			s.cursor = 1
		end
	end
	-- Receipt → the next pack of the same kind. The request runs while the cards fly to the binder.
	local function openNext()
		if s.phase ~= "Receipt" then
			return
		end
		s.next = true
		transition("Return")
		stopSequence(s)
		play(s, "Collect")
		if p.onCollect then
			p.onCollect()
		end
		task.spawn(p.onNext, function(draws, evolutions)
			s.nextEvolutions = evolutions
			s.nextDraws = draws or false
		end)
	end
	local function collect()
		if s.phase ~= "Receipt" then
			return
		end
		transition("Return")
		stopSequence(s)
		play(s, "Collect")
		if p.onCollect then
			p.onCollect()
		end
		if p.draws then
			-- Live packs have already been granted in the committed server receipt.
			return
		end
		p.setCollection(function(old)
			if (old.packs[p.pack] or 0) < p.quantity then
				return old
			end
			local result = table.clone(old)
			result.packs = table.clone(old.packs)
			result.packs[p.pack] -= p.quantity
			result.pets = table.clone(old.pets)
			for _, draw in s.draws do
				local row = table.clone(result.pets[draw.id] or { level = 1, count = 0, pen = false })
				row.count += 1
				result.pets[draw.id] = row
			end
			return result
		end)
	end

	React.useEffect(function()
		p.backHandler.current = function()
			if not p.starter and p.draws and (s.phase == "Sealed" or s.phase == "Deal" or s.phase == "Choose") then
				-- OpenPack already consumed the wrapper. Back skips to the granted cards.
				revealAll(true)
			elseif s.phase == "Sealed" and not p.starter then
				p.dismiss()
			elseif s.phase == "Receipt" then
				collect()
			elseif s.phase == "Auto" then
				revealAll()
			end
		end
		return function()
			p.backHandler.current = nil
		end
	end)
	React.useEffect(function()
		local function move(input)
			local drag = s.drag
			if
				not drag
				or (
					input ~= drag.input and not (drag.mouse and input.UserInputType == Enum.UserInputType.MouseMovement)
				)
			then
				return
			end
			local dx = input.Position.X - drag.x
			if s.locked or math.abs(dx) < 4 then
				return
			end
			if s.pull == 0 then
				s.direction = if dx < 0 then -1 else 1
			end
			s.cancelTap = true
			if not s.peel and not drag.peelStarted then
				drag.peelStarted = true
				s.peel = Sound.StartLoop("PackPeel", { volume = 0.5, fadeIn = 0.035 })
			end
			s.pull = math.clamp(math.max(s.pull, drag.start + s.direction * dx / drag.distance), 0, 1)
			if s.pull >= 1 then
				tear()
			end
		end
		local moved = Input.InputChanged:Connect(move)
		local ended = Input.InputEnded:Connect(function(input)
			if s.drag and input == s.drag.input then
				stopPeel(s)
				s.drag = nil
			end
		end)
		return function()
			moved:Disconnect()
			ended:Disconnect()
			stopSequence(s)
		end
	end, {})
	React.useEffect(function()
		local node = root.current
		local button = if stage == "Sealed"
			then node.WrapperHit
			elseif stage == "Choose" then node:FindFirstChild("Hit1")
			else node:FindFirstChild("Action") and node.Action:FindFirstChild("Button")
		if button and button.Visible and button.Selectable and button.Active and button:IsDescendantOf(game)
			and not game.Players.LocalPlayer.PlayerGui:GetAttribute("RecoveryVisible")
			and (Input.PreferredInput == Enum.PreferredInput.Gamepad or GuiService.SelectedObject) then
			GuiService.SelectedObject = button
		end
	end, { stage, shownPage })

	React.useEffect(function()
		-- Warm the peel and reveal sheets behind the opening curtain.
		-- Warm only this screen's audio. The first flick and the last landing are just
		-- a few frames apart within each run, too short to fetch a cold sound on demand.
		local audio = {}
		local holder = Instance.new("Folder")
		holder.Name, holder.Parent = "PackScore", root.current
		-- Load a single copy per spoken rarity in this opening, including later pages.
		s.calls = {}
		for _, draw in s.draws do
			local rarity = draw.rarity
			local uri = calls[rarity]
			if uri and not s.calls[rarity] then
				local voice = Instance.new("Sound")
				voice.Name = rarity .. "Call"
				voice.SoundId, voice.SoundGroup = uri, Sound.Group("UI")
				voice.Parent = holder
				s.calls[rarity] = voice
				table.insert(audio, voice)
			end
		end
		s.accents = {}
		for key, uri in samples do
			local pool = { cursor = 0 }
			for _ = 1, if key == "Clack" or key == "Gilt" then 4 else 1 do
				local voice = Instance.new("Sound")
				voice.Name, voice.SoundId, voice.SoundGroup = key, uri, Sound.Group("UI")
				voice.Parent = holder
				table.insert(pool, voice)
				table.insert(audio, voice)
			end
			s.accents[key] = pool
		end
		for _, cue in {
			"PackArrival", "PackRibbon", "PackPeel", "PackRip", "PackMouthLight",
			"PackEject", "PackWrapperDrop", "CardDeal", "CardFlipCommon", "CardFlipRare", "LegendaryTell",
			"LegendaryFlip", "MythicFlip", "CardNewTag", "RevealAll", "SkipOpening", "PackReceipt", "Collect",
			"PackDrumroll",
		} do
			for _, id in Sound.Takes(cue) or {} do
				-- Preload in audio context. Bare asset IDs may resolve as images.
				local sound = Instance.new("Sound")
				sound.Name, sound.SoundId = cue, id
				table.insert(audio, sound)
			end
		end
		task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, audio)
		local images = Fx.images()
		table.move(Foil.curls, 1, #Foil.curls, #images + 1, images)
		table.insert(images, Foil.seal)
		task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, images)
		-- Resolve the new prints in UI texture context, including later pages.
		local prints = {}
		local function warm(uri)
			if uri and not prints[uri] then
				local label = Instance.new("ImageLabel")
				label.Image = uri
				prints[uri] = label
			end
		end
		warm(Art.observatory)
		for _, uri in Art.sections do
			warm(uri)
		end
		for _, draw in s.draws do
			warm(Holo.front(draw.id, true))
		end
		task.spawn(function()
			local labels = {}
			for _, label in prints do
				table.insert(labels, label)
			end
			pcall(ContentProvider.PreloadAsync, ContentProvider, labels)
			for _, label in labels do
				label:Destroy()
			end
		end)
		return function()
			s.calls, s.speaker = nil, nil
			s.accents = nil
			holder:Destroy()
		end
	end, {})
	-- Disconnect during unmount, before another frame can touch a removed Backdrop.
	React.useLayoutEffect(function()
		local node = root.current
		local actor, featured
		local function clearActor()
			if actor then
				Fx.clearTheme(actor.theme)
				actor.world:Destroy()
				actor = nil
			end
			node.Showcase.Visible = false
		end
		local restingPhase
		local restingFlip
		local connection = RunService.RenderStepped:Connect(function(dt)
			local now = os.clock()
			local phase = s.phase
			if s.releaseMusic and now >= s.musicUntil then
				s.releaseMusic(0.35)
				s.releaseMusic = nil
			end
			local elapsed = now - s.since
			local clock = now - s.born
			local reduced = Settings.Quality() == 1
			-- Impacts shake the stage a few pixels and wash it white for a moment.
			local shakeX, shakeY, flash = 0, 0, 0
			if not reduced then
				local since = if s.shakeAt then now - s.shakeAt else -1
				local reach = if since >= 0 then s.shakeAmp * h / 720 * math.exp(-since / 0.13) else 0
				if reach > 0.3 and Settings.Get("SettingCameraShake") then
					shakeX, shakeY = math.sin(since * 83) * reach, math.cos(since * 67) * reach * 0.8
				end
				if s.flashAt and now >= s.flashAt and not Settings.ReduceFlashes() then
					flash = s.flashAmp * math.exp(-(now - s.flashAt) / 0.07)
				end
			end
			node.Backdrop.Position = offset(bx + shakeX * 0.5, by + shakeY * 0.5)
			node.Flash.Visible = flash > 0.01
			node.Flash.BackgroundTransparency = 1 - flash
			local sx, sy = x + shakeX, y + shakeY
			local head = node.Heading
			if phase == "Return" then
				if actor then
					clearActor()
				end
				-- P5: faces shrink and fly to the Pets binder button in 0.6 s, cross-fading into it.
				-- Reduced effects keep the flight but drop the spin.
				local t = math.clamp(elapsed / 0.6, 0, 1)
				local k = t * t * (3 - 2 * t)
				local hud = Flights and Flights.ControlCenter("Pets")
				-- hud and AbsolutePosition are screen pixels; slot offsets are HUD units under a UIScale.
				local unit = if w > 0 and node.AbsoluteSize.X > 0 then node.AbsoluteSize.X / w else 1
				local goal = if hud then (hud - node.AbsolutePosition) / unit else nil
				node.Tint.Visible = false
				node.Dim.Visible = false
				for j = 1, perPage do
					local slot = node:FindFirstChild("Draw" .. (start + j))
					if slot then
						slot.Visible = t < 1
						slot.Burst.Visible = false
						slot.Glow.Visible = false
						slot.Shadow.Visible = false
						node["RevealLight" .. (start + j)].Visible = false
						node["RevealSparks" .. (start + j)].Visible = false
						for _, name in { "Charge", "Aura", "Tell" } do
							local layer = node:FindFirstChild(name .. (start + j))
							if layer then
								layer.Visible = false
							end
						end
						local spread = j - (perPage + 1) / 2
						if goal then
							local arc = ch * 0.18 * math.sin(t * math.pi) * (1 - k)
							slot.Size = offset(cw * (1 - k * 0.92), ch * (1 - k * 0.92))
							slot.Position = offset(columnX(j) + (goal.X - columnX(j)) * k, y + (goal.Y - y) * k - arc)
							slot.Rotation = if reduced then 0 else spread * k * 16
							slot.Veil.Visible = true
							slot.Veil.BackgroundTransparency = 1 - math.clamp((t - 0.55) / 0.45, 0, 1)
						else
							local shrink = 1 - t * 0.78
							slot.Size = offset(cw * shrink, ch * shrink)
							slot.Position =
								offset(columnX(j) + spread * cw * 0.9 * t, y - ch * 0.18 * math.sin(t * math.pi))
							slot.Rotation = if reduced then 0 else spread * t * 16
						end
						node["Letters" .. (start + j)].Visible = false
					end
				end
				if t >= 1 and not s.landed then
					s.landed = true
					-- Live packs only: the fixture grant must not emit feedback on the live route.
					if p.draws and Store then
						Store.Fire(
							"flight",
							{ phase = "arrive", target = "Pets", index = 1, total = #s.draws, source = "collect" }
						)
					end
				end
				head.Visible = t < 0.85
				for _, name in { "Action", "Second" } do
					local button = node:FindFirstChild(name)
					if button then
						button.Visible = t < 0.95
					end
				end
				if s.next then
					-- The stage stays lit; the next wrapper lands as soon as its draws are in.
					if elapsed >= 0.62 and s.nextDraws ~= nil then
						s.phase = "Collected"
						if s.nextDraws then
							p.restart(s.nextDraws, s.nextEvolutions)
						else
							p.dismiss()
						end
					elseif elapsed >= 8 then
						s.phase = "Collected"
						p.dismiss()
					end
					return
				end
				local fade = math.clamp((elapsed - 0.45) / 0.70, 0, 1)
				node.Curtain.Visible = fade > 0
				node.Curtain.BackgroundTransparency = 1 - math.sin(fade * math.pi)
				node.Backdrop.Visible = fade < 0.5
				node.BackgroundTransparency = if fade < 0.5 then 0 else 1
				if elapsed >= 1.15 then
					s.phase = "Collected"
					p.dismiss()
				end
				return
			end
			-- snapAge reaches 0 when the last corner lets go; age starts after the held frames.
			local snapAge = if phase == "Deal" then elapsed - s.releaseAt else nil
			local age = if snapAge then snapAge - Motion.hitStop else 0
			local rayTime = age - 0.10
			local hasMouthLight =
				Fx.mouth(node.MouthFlash, node.MouthSparks, if phase == "Deal" then age else nil, s.direction, reduced)
			Fx.snap(node.SnapRing, if phase == "Deal" then age else nil, reduced)
			node.MouthLight.Visible = phase == "Deal"
				and rayTime > 0
				and rayTime < 1.60
				and not reduced
				and not hasMouthLight
			if node.MouthLight.Visible then
				local size = ch * (1.5 + 0.65 * math.min(rayTime / 0.2, 1)) * math.clamp((1.60 - rayTime) / 0.33, 0, 1)
				node.MouthLight.Size = offset(size, size)
				node.MouthLight.Rotation = rayTime * 26
			end
			do
				-- P4: a Mythic or Secret face turned on this page washes the background in its colour.
				-- A Legendary or better dims the room while it charges and lifts as the face lands.
				local strongest, since, dim = 0, nil, 0
				local tension = if phase == "Sealed" then s.shown
					elseif snapAge and snapAge < 0 then s.torn + (1 - s.torn) * Motion.smooth(elapsed / s.releaseAt)
					else 0
				local pulse = if snapAge and age >= 0 then math.exp(-age * 3.5) else 0
				local focus = 0.5
				local color = if pulse > 0.02 then Color3.fromRGB(255, 215, 128) else Color3.fromRGB(113, 235, 255)
				for j = 1, perPage do
					local draw, at = s.draws[start + j], s.flips[start + j]
					local weight = draw and rarityOrder[draw.rarity] or 0
					if at then
						local impact = now - at - Motion.faceAt(draw.rarity)
						local tier = Motion.tier(draw.rarity)
						local strength = if impact >= 0 then (0.25 + 0.25 * tier) * math.exp(-impact * (7 - tier)) else 0
						if strength > math.max(0.015, pulse) then
							pulse, focus = strength, columnX(j) / w
							color = Contract.RarityColors[draw.rarity] or color
						end
					end
					if at and weight >= 6 and weight > strongest then
						strongest, since = weight, at
						node.Tint.BackgroundColor3 = Contract.RarityColors[draw.rarity] or Color3.fromHex(C.rims[draw.rarity])
					end
					if at and Motion.tier(draw.rarity) == 3 then
						local turned = now - at
						dim = math.max(
							dim,
							0.55
								* Motion.smooth(turned / 0.3)
								* (1 - Motion.smooth((turned - Motion.faceAt(draw.rarity) + 0.08) / 0.24))
						)
					end
				end
				Art.illuminate(node.Backdrop.Scene, clock, tension, pulse, focus, color, reduced)
				-- Coalesce missed notches on slow frames. A held or reversed drag stays quiet.
				local notch = math.floor(tension * 9)
				if notch > (s.notch or 0) then
					s.notch = notch
					accent(s, "Clack", 0.28 + tension * 0.29, 0.9 + tension * 0.63)
				end
				local ramp = if since then (if reduced then 1 else math.clamp((now - since) / 0.4, 0, 1)) else 0
				node.Tint.Visible = ramp > 0
				node.Tint.BackgroundTransparency = 1 - 0.2 * ramp
				node.Dim.Visible = dim > 0.01
				node.Dim.BackgroundTransparency = 1 - dim
			end
			-- The heading drops in with a small wobble and slides away; it never pops.
			local headAge = if phase == "Sealed" then elapsed - (if p.quick then 0.3 else 0.94) else elapsed
			local leave = if snapAge then math.clamp(math.max(0, snapAge) / 0.22, 0, 1) else 0
			local arrive = if reduced or phase == "Deal" then 1 else Motion.eased(headAge / 0.3)
			-- The heading steps aside while a rarity word holds its place above the row.
			local word, held = 0, s.caption
			if held and Motion.tier(s.draws[held.index].rarity) > 1 then
				word = math.min(
					Motion.smooth((now - held.expires + Motion.captionDuration(s.draws[held.index].rarity)) / 0.2),
					Motion.smooth((held.expires - 0.45 - now) / 0.25)
				)
			end
			local showingPet = held and Motion.tier(s.draws[held.index].rarity) == 3 and now < held.expires - 0.2
			head.Visible = phase ~= "Auto" and not showingPet and leave < 1
				and (headAge >= 0 or reduced or phase == "Deal") and (not reduced or word == 0)
			if head.Visible then
				local inset = head.Print.TextBounds.X * 0.5 + hh * 0.36
				head.Left.Position = UDim2.new(0.5, -inset, 0.5, 0)
				head.Right.Position = UDim2.new(0.5, inset, 0.5, 0)
			end
			head.Position =
				offset(x - hw / 2, h * 0.049 - (1 - arrive) * hh * 1.7 - leave ^ 2 * hh * 3 - word * hh * 2.6)
			head.Rotation = if reduced
				then 0
				elseif phase == "Deal" then leave * 10
				else math.sin(headAge * 9) * math.exp(-math.max(0, headAge) * 3.2) * 9
			-- P1: the black bumper clears in 0.42 s (reference 0.3-1.5 s, load dependent); the
			-- ShortBumper option caps it at 0.3 s. A chained pack arrives on a lit stage.
			local bumper = if p.quick then 0 elseif Flags and Flags.Get("ShortBumper") then 0.3 else 0.42
			node.Curtain.Visible = phase == "Sealed" and elapsed < bumper
			if node.Curtain.Visible then
				node.Curtain.BackgroundTransparency = math.clamp((elapsed - bumper * 0.238) / (bumper * 0.762), 0, 1)
			end
			-- P2: the pack lands as the bumper starts to clear.
			if phase == "Sealed" and not s.arrived and elapsed >= bumper * 0.238 then
				s.arrived = true
				play(s, "PackArrival")
			end
			if phase == "Sealed" and not s.ribbon and (headAge >= 0 or reduced) then
				s.ribbon = true
				play(s, "PackRibbon")
			end
			for _, name in { "Action", "Second" } do
				-- Footer buttons bounce in a beat after their stage starts.
				local button = node:FindFirstChild(name)
				if button then
					local since = elapsed - (if phase == "Receipt" then 0.3 else 0) - (if name == "Second" then 0.08 else 0)
					button.Visible = since >= 0 or phase == "Auto" or reduced
					button.Pop.Scale = if reduced or phase == "Auto"
						then 1
						else math.max(0.01, Motion.back(since / 0.3, 2.2))
				end
			end
			if phase == restingPhase and s.lastFlip == restingFlip then
				return
			end
			if phase == "Sealed" or phase == "Deal" then
				local pull, wrapperTime = s.torn or 0, elapsed
				if phase == "Sealed" then
					local before = s.shown
					s.shown += (s.pull - s.shown) * (1 - math.exp(-dt / 0.045))
					s.velocity += ((s.shown - before) / math.max(dt, 1 / 240) - s.velocity) * math.min(1, dt * 20)
					pull = s.shown
					if s.peel then
						s.peel.SetSpeed(math.clamp(0.72 + s.velocity * 0.23, 0.72, 1.65))
						s.peel.SetVolume(math.clamp(s.velocity * 0.45, 0, 1))
					end
					if p.quick then
						-- A chained pack lands in 0.35 s.
						wrapperTime = if elapsed < 0.354 then 0.12 + elapsed * 2.4 else 0.97 + elapsed - 0.354
					end
				end
				Motion.wrapper(
					node.Wrapper,
					node.Hint,
					wrapperTime,
					pull,
					phase == "Deal",
					reduced,
					sx,
					sy,
					packWidth,
					packHeight,
					s.direction,
					if phase == "Sealed" then s.velocity else 0,
					clock
				)
				if phase == "Sealed" then
					node.Hint.Visible = not s.locked and Input.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
						and node.Hint.Visible and (headAge >= 0 or reduced)
					return
				end
				if not s.snapped and snapAge >= 0 then
					s.snapped = true
					if not s.accents or not s.accents.BagSnap[1].IsLoaded then
						play(s, "PackRip", 0.86, 1.23)
					end
					s.shakeAt, s.shakeAmp = now - age, 9
					s.flashAt, s.flashAmp = now - age, 0.24
				end
				if not s.mouth and age >= 0 then
					s.mouth = true
					play(s, "PackMouthLight", 0.82, 0.94)
					play(s, "PackArrival", 0.42, 0.69)
				end
				while s.ejected < shownCount and age >= Motion.launch + s.ejected * Motion.launchGap do
					s.ejected += 1
					play(s, "PackEject")
					accent(s, "Gilt", 0.29, launchPitch[s.ejected] or 1)
				end
				if not s.dropped and age >= Motion.drop then
					s.dropped = true
					play(s, "PackWrapperDrop", 0.62)
				end
				while s.dealtCards < shownCount and age >= Motion.slide(s.dealtCards + 1) do
					s.dealtCards += 1
					play(s, "CardDeal", 1, 0.94 + (s.dealtCards - 1) * 0.07)
				end
				-- The backs bounce 330 ms into each slide. Resolve the run on the last bounce.
				local landed = s.landed or 0
				while landed < shownCount and age >= Motion.slide(landed + 1) + Motion.landing do
					landed += 1
				end
				if landed > (s.landed or 0) then
					s.landed = landed
					accent(s, "Clack", 0.56, 1.42 - 0.14 * landed)
					if landed == shownCount then
						play(s, "CardFlipCommon", 0.82, 0.78)
					end
				end
				if age >= Motion.dealt(shownCount) then
					transition("Choose")
				end
			else
				node.Wrapper.Visible = false
				node.Hint.Visible = false
			end
			if phase == "Auto" and now >= s.nextFlip then
				local i = s.auto[s.cursor]
				if i then
					setPage(math.ceil(i / perPage))
					beginTurn(s, i, now)
					s.cursor += 1
					local following = s.auto[s.cursor]
					local rarity = s.draws[i].rarity
					-- Quick cards keep the run brisk; a heavy card gets room before and after.
					local wait = if Motion.tier(rarity) == 1 then 0.41 else Motion.flipEnd(rarity) + (if rarity == "Epic" then 0.61 else 0.36)
					if Motion.tier(rarity) == 3 then
						wait = Motion.faceAt(rarity) + Motion.encoreDuration + 0.05
					end
					if following and math.ceil(following / perPage) ~= math.ceil(i / perPage) then
						wait = math.max(wait, Motion.flipEnd(rarity) + 0.9)
					elseif following and Motion.tier(s.draws[following].rarity) == 3 then
						wait += 0.3
					end
					s.nextFlip = now + wait
				end
			end
			local feature, latest
			for j = 1, shownCount do
				local i = start + j
				local at = s.flips[i]
				local draw = s.draws[i]
				if draw and at and Motion.tier(draw.rarity) == 3 and now - at < Motion.faceAt(draw.rarity) + Motion.encoreDuration
					and (not latest or at > latest) then
					feature, latest = i, at
				end
			end
			if feature ~= featured then
				clearActor()
				featured = feature
				if feature then
					local key = s.draws[feature].id
					local title = node.Showcase.Title
					title.Print.Text = string.upper(C.species[key].name)
					title.Depth.Text = title.Print.Text
					actor = Art.encore(node.Showcase.Pet, key)
				end
			end
			if actor then
				local rarity = s.draws[feature].rarity
				local since = now - latest - Motion.faceAt(rarity)
				if since >= 0 then
					Motion.encore(node.Showcase, actor, since, columnX(feature - start), x, y, h,
						Contract.RarityColors[rarity] or Color3.fromHex(C.rims[rarity] or "FFDC85"), reduced, dt)
				end
			end
			local done = true
			local firstHidden
			for i = 1, #s.draws do
				local at = s.flips[i]
				local rarity = s.draws[i].rarity
				local faceAt = Motion.faceAt(rarity)
				if at and not s.edged[i] and now - at < faceAt then
					local edge = Motion.edgeAt(rarity)
					if edge and now - at >= edge then
						s.edged[i] = true
						accent(s, "Clack", 0.61, if Motion.tier(rarity) == 3 then 0.62 else 0.86)
					end
				end
				if at and not s.sounded[i] and now - at >= faceAt then
					s.sounded[i] = true
					soundFace(s, rarity, now)
					local tier = Motion.tier(rarity)
					if tier > 1 and now - at < faceAt + 0.2 then
						s.shakeAt, s.shakeAmp = now, if tier == 3 then 11 else 3.5
						if tier == 3 then
							s.flashAt, s.flashAmp = now, 0.25
						end
					end
					local priority = rarityOrder[rarity] or 1
					local caption = s.caption
					if
						not caption
						or now >= caption.expires
						or caption.pageStart ~= start
						or priority >= caption.priority
					then
						s.caption = {
							index = i,
							expires = at + faceAt + Motion.captionDuration(rarity),
							pageStart = start,
							priority = priority,
						}
					end
				end
				if at and s.draws[i].new and not s.tagged[i] and now - at >= faceAt + (if reduced then 0 else Motion.newStamp) then
					s.tagged[i] = true
					play(s, "CardNewTag")
				end
				if not at or now - at < Motion.flipEnd(rarity) + (if Motion.tier(rarity) == 3 then Motion.encoreDuration else 0.3) then
					done = false
				end
			end
			local pointer = Input:GetMouseLocation()
			local scale = if w > 0 and node.AbsoluteSize.X > 0 then node.AbsoluteSize.X / w else 1
			local pointerX = (pointer.X - node.AbsolutePosition.X) / scale
			for j = 1, perPage do
				local i = start + j
				local slot = node:FindFirstChild("Draw" .. i)
				if slot then
					local rarity = s.draws[i].rarity
					local flipAge = if s.flips[i] then now - s.flips[i] else nil
					local impactAge = if flipAge then flipAge - Motion.faceAt(rarity) else nil
					local hasNiagara = Fx.card(node["RevealLight" .. i], node["RevealSparks" .. i], rarity, impactAge, reduced)
					-- The hover lift is sprung, so leaving mid-rise or clicking never snaps the card.
					local wanted = if phase == "Choose" and s.hover == i and not s.flips[i] then 1 else 0
					local lift = s.lift[i] or 0
					lift += (wanted - lift) * (1 - math.exp(-dt / 0.05))
					s.lift[i] = if lift < 0.002 then 0 else lift
					Motion.card(
						slot,
						{ node["GhostA" .. i], node["GhostB" .. i] },
						flipAge,
						if phase == "Deal" then age else nil,
						reduced,
						sx,
						sy,
						columnX(j) + shakeX,
						cw,
						ch,
						j,
						shownCount,
						s.lift[i],
						math.clamp((pointerX - columnX(j)) / cw, -0.5, 0.5),
						hasNiagara,
						s.draws[i],
						clock
					)
					local charge = node:FindFirstChild("Charge" .. i)
					if charge then
						Fx.heavy(charge, node["Aura" .. i], node["Tell" .. i], flipAge, impactAge, s.lift[i], clock, reduced)
					end
					if phase == "Receipt" and not reduced then
						-- A glint runs along the row as the receipt lands.
						local wave = (elapsed - 0.12 * (j - 1)) / 0.5
						if wave > 0 and wave < 1 then
							Motion.sheen(slot.Front.Face, 0.55 * math.sin(wave * math.pi), wave)
						end
					end
					if not firstHidden and not s.flips[i] then
						firstHidden = j
					end
					-- Quick cards turn without a word; Rare and better announce themselves.
					local titleAge = if s.caption and s.caption.index == i and Motion.tier(rarity) > 1
						then impactAge
						else nil
					Motion.letters(node["Letters" .. i], rarity, titleAge, reduced, x, y, columnX(j), ch)
				end
			end
			node.NextCard.Visible = phase == "Choose" and firstHidden ~= nil and elapsed > 0.3
			if node.NextCard.Visible then
				node.NextCard.Position = offset(
					columnX(firstHidden),
					y - ch * 0.56 - (if reduced then 0 else (1 + math.sin(elapsed * 6)) * ch * 0.018)
				)
			end
			if done and (phase == "Auto" or phase == "Choose") then
				transition("Receipt")
			end
			if phase == "Receipt" and elapsed > 2.35 and now - (s.lastFlip or 0) > 4 then
				restingPhase = phase
				restingFlip = s.lastFlip
			end
		end)
		return function()
			connection:Disconnect()
			if actor then
				Fx.clearTheme(actor.theme)
				actor.world:Destroy()
			end
		end
	end, { w, h, start, perPage, bx, by })

	local mouthY = y - packHeight * 0.385
	local mouthFlash, mouthSparks = Fx.mouthSprites(x, mouthY, packWidth, h)
	local parts = {
		ReturningBinder = if stage == "Return" and not s.next
			then K.frame(0, 0, w, h, { Binder = p.returnPanel }, { Interactable = false, ZIndex = 10 })
			else nil,
		NextCard = K.label(
			"▼",
			0,
			0,
			ch * 0.13,
			ch * 0.13,
			ch * 0.11,
			{ AnchorPoint = center, Visible = false, ZIndex = 7 }
		),
		Backdrop = K.frame(bx, by, washWidth, washHeight, {
			Scene = Art.backdrop(washWidth, washHeight),
		}, { ZIndex = 1, Active = true }),
		Showcase = Art.showcase(h),
		Tint = K.frame(bx, by, washWidth, washHeight, nil, {
			BackgroundColor3 = Contract.RarityColors.Mythic,
			BackgroundTransparency = 1,
			Visible = false,
			Interactable = false,
			ZIndex = 2,
		}),
		-- Dims everything but a Legendary or better while it turns.
		Dim = K.frame(bx, by, washWidth, washHeight, nil, {
			BackgroundColor3 = Color3.new(),
			BackgroundTransparency = 1,
			Visible = false,
			Interactable = false,
			ZIndex = 5,
		}),
		Flash = K.frame(bx, by, washWidth, washHeight, nil, {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Interactable = false,
			ZIndex = 11,
		}),
		MouthFlash = mouthFlash,
		SnapRing = Fx.snapSprite(x, mouthY, packWidth),
		MouthSparks = mouthSparks,
		MouthLight = K.frame(
			x,
			mouthY,
			0,
			0,
			Art.rays(Color3.fromHex("FFEACB")),
			{ AnchorPoint = center, ZIndex = 2, Visible = false }
		),
		Wrapper = K.frame(x, y, packWidth, packHeight, Art.wrapper(p.pack), { AnchorPoint = center, ZIndex = 3 }),
		Curtain = K.frame(
			bx,
			by,
			washWidth,
			washHeight,
			nil,
			{ BackgroundColor3 = Color3.new(), BackgroundTransparency = 0, ZIndex = 12 }
		),
		Hint = e("ImageLabel", {
			AnchorPoint = center,
			Position = offset(x, y - ch * 0.465),
			Size = offset(ch * 0.22, ch * 0.22),
			BackgroundTransparency = 1,
			Image = "rbxasset://textures/Cursors/KeyboardMouse/ArrowCursor.png",
			ZIndex = 9,
		}),
		WrapperHit = targetButton(x, y, packWidth, packHeight, stage == "Sealed", function(_, input)
			if not s.cancelTap or (input and input.KeyCode == Enum.KeyCode.ButtonA) then
				tear()
			end
		end, {
			[React.Event.InputBegan] = function(button, input)
				local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
				if
					s.phase == "Sealed"
					and not s.drag
					and (mouse or input.UserInputType == Enum.UserInputType.Touch)
				then
					s.cancelTap = false
					s.drag = {
						input = input,
						mouse = mouse,
						x = input.Position.X,
						start = s.pull,
						distance = button.AbsoluteSize.X * 0.84,
					}
				end
			end,
		}),
	}
	-- Cards mount behind the opening curtain, so the tear frame does no setup work.
	for j = 1, perPage do
		local i = start + j
		local draw = s.draws[i]
		if not draw then
			break
		end
		local heavy = Motion.tier(draw.rarity) == 3
		local light, sparks = Fx.cardSprites(draw.rarity, columnX(j), y, ch)
		-- A Legendary's burst sits above the dimmed room.
		parts["RevealLight" .. i] = if heavy then React.cloneElement(light, { ZIndex = 6 }) else light
		parts["RevealSparks" .. i] = if heavy then React.cloneElement(sparks, { ZIndex = 8 }) else sparks
		if heavy then
			parts["Charge" .. i], parts["Aura" .. i], parts["Tell" .. i] = Fx.heavySprites(draw.rarity, columnX(j), y, ch)
		end
		parts["Draw" .. i] = K.frame(columnX(j), y, cw, ch, {
			Shadow = Art.shadow(9),
			Glow = Art.glow(Color3.fromHex(C.rims[draw.rarity] or C.rims.Common), ch),
			Burst = K.frame(
				0,
				0,
				ch,
				ch,
				Art.burst(draw),
				{ Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = center, Visible = false }
			),
			Back = Art.back(cw, ch),
			Front = e(
				"Frame",
				{ Size = full, BackgroundTransparency = 1, ZIndex = 4, Visible = false },
				{ Face = Art.front(draw, cw, ch) }
			),
			Slit = Art.slit(),
			Veil = e(
				"Frame",
				{ Size = full, BackgroundColor3 = K.ink, BorderSizePixel = 0, ZIndex = 6, Visible = false },
				{ Corner = K.corner(8) }
			),
		}, { AnchorPoint = center, Visible = false, ZIndex = 4 })
		for name, fade in { GhostA = 0.7, GhostB = 0.84 } do
			-- Fading copies that trail a dealt card along its path.
			parts[name .. i] = e("CanvasGroup", {
				AnchorPoint = center,
				Size = offset(cw, ch),
				BackgroundTransparency = 1,
				GroupTransparency = fade,
				Visible = false,
				ZIndex = 2,
			}, { Back = Art.back(cw, ch) })
		end
		parts["Letters" .. i] = K.frame(x, h * 0.1, math.min(w * 0.86, h * 1.25), h * 0.125,
			Art.rarityLetters(draw, ch), { AnchorPoint = center, Visible = false, ZIndex = 9 })
		parts["Hit" .. j] = targetButton(columnX(j), y, cw, ch, stage == "Choose", function()
			flip(i)
		end, {
			[React.Event.MouseEnter] = function()
				s.hover, s.hoverAt = i, os.clock()
			end,
			[React.Event.MouseLeave] = function()
				if s.hover == i then
					s.hover = nil
				end
			end,
			-- Touch has no hover: the rarity rim shows while the finger is down.
			[React.Event.InputBegan] = function(_, input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.hover, s.hoverAt = i, os.clock()
				end
			end,
		})
	end
	local sealed = stage == "Sealed"
	local completed = stage == "Receipt" or stage == "Return"
	local instruction = if s.locked then (if p.retrying then "RETRYING..." else "LOADING PACK...")
		elseif Input.PreferredInput == Enum.PreferredInput.Touch then "TAP TO OPEN!"
		elseif Input.PreferredInput == Enum.PreferredInput.Gamepad then "PRESS " .. K.padLabel("ButtonA") .. " TO OPEN!"
		else "PULL TO TEAR!"
	local heading = if sealed or stage == "Deal" then instruction
		elseif completed then "ADDED TO YOUR PETS!"
		else "FLIP YOUR CARDS!"
	parts.Heading = K.frame(x - hw / 2, h * 0.049, hw, hh,
		Art.heading(heading, hh, completed), { ZIndex = 7 })
	-- U1 desktop fixture is 240×52; A 03:16 gives Collect more weight on ultrawide.
	local wide = math.clamp((w / h - 16 / 9) / 0.61, 0, 1)
	local bw = if p.compact then math.min(216, w * 0.35) else math.min(w * 0.4, (240 + 68 * wide) * h / 720)
	local bh = if p.compact then 44 else (52 + 24 * wide) * h / 720
	local footerY = math.min(h - bh - 6, y + ch * 0.5 + math.max(9, h * 0.026))
	local receipt = stage == "Receipt" or stage == "Return"
	-- The reference's starter pack shows no skip control (Fresh 00:42–00:45).
	if (stage == "Choose" or stage == "Auto" or receipt) and not (p.starter and stage == "Auto") then
		-- One tap from the receipt into the next pack of this kind, when the caller can open one.
		local chain = receipt and p.onNext ~= nil and (p.remaining or 0) > 0 and pages == 1
		local secondW = if chain then bw * 0.62 else 0
		local firstX = x - (secondW + (if chain then 12 else 0)) / 2
		local function popButton(element, cx, width, height)
			return K.frame(cx, footerY + bh / 2, width, height, {
				Button = element,
				Pop = e("UIScale", { Scale = 1 }),
			}, { AnchorPoint = center, ZIndex = if stage == "Auto" then 10 else 4 })
		end
		parts.Action = popButton(
			M.button(
				if chain
					then "Open next  ·  " .. p.remaining .. " left"
					elseif receipt then "Collect"
					elseif stage == "Auto" then "Skip reveal"
					else "Reveal all!",
				0,
				0,
				bw,
				bh,
				if receipt then K.colors.Upgrades else K.colors.Pets,
				if chain then openNext elseif receipt then collect else revealAll,
				bh * (if chain then 0.44 else 0.48),
				{ silent = true }
			),
			firstX,
			bw,
			bh
		)
		if chain then
			parts.Second = popButton(
				M.button("Collect", 0, 0, secondW, bh * 0.86, K.colors.Worlds, collect, bh * 0.38, { silent = true }),
				firstX + bw / 2 + 12 + secondW / 2,
				secondW,
				bh * 0.86
			)
		end
		if pages > 1 then
			parts.Prev = M.button(
				"‹",
				x - bw / 2 - 56,
				footerY + (bh - 44) / 2,
				44,
				44,
				K.colors.Worlds,
				if shownPage > 1 and stage ~= "Auto"
					then function()
						setPage(shownPage - 1)
					end
					else nil,
				28
			)
			parts.Next = M.button(
				"›",
				x + bw / 2 + 12,
				footerY + (bh - 44) / 2,
				44,
				44,
				K.colors.Worlds,
				if shownPage < pages and stage ~= "Auto"
					then function()
						setPage(shownPage + 1)
					end
					else nil,
				28
			)
			parts.Page = K.label(shownPage .. " / " .. pages, x + hw / 2 - 66, h * 0.065, 56, hh, 16, { ZIndex = 8 })
		end
	end
	return K.frame(0, 0, w, h, parts, {
		ref = root,
		BackgroundColor3 = K.ink,
		BackgroundTransparency = 0,
		Active = true,
		SelectionGroup = true,
		ClipsDescendants = false,
		ZIndex = 30,
	})
end

-- The same committed results back both presentations. Do not submit a request
-- when mounting, skipping, paging, inspecting, collecting or recovering.
local function optionalOpening()
	local module = script.Parent:FindFirstChild("PackOpening")
	if module then
		local ok, engine = pcall(require, module)
		if ok then return engine end
		warn("Pack opening unavailable", engine)
	end
	return nil
end

-- HudApp loads this module at startup. Prepare one real pair while the
-- tower is still streaming instead of competing for a mesh on the first tap.
task.defer(optionalOpening)

local function Opening(p)
	local latest = React.useRef(p)
	latest.current = p
	local fallback, setFallback = React.useState(false)
	local pending, setPending = React.useState(false)
	React.useEffect(function()
		if fallback then return end
		local alive = true
		local landed, returned, nextDraws = false, false, nil
		local nextEvolutions
		local settled = false
		local function finishNext()
			if not alive or settled or not landed or not returned then return end
			settled = true
			if nextDraws then
				latest.current.restart(nextDraws, nextEvolutions)
			else
				latest.current.dismiss()
			end
		end
		local function requestNext()
			if not alive then return end
			local ok = pcall(latest.current.onNext, function(result, evolutions)
				if alive and not returned then
					nextEvolutions = evolutions
					returned, nextDraws = true, result
					finishNext()
				end
			end)
			if not ok and not returned then
				returned = true
				finishNext()
			end
		end
		local function done(reason, wantsNext)
			if not alive or landed then return end
			landed = true
			if reason == "fallback" and not wantsNext then
				setFallback(true)
				return
			end
			if reason == "collect" then
				if p.onCollect then
					p.onCollect()
				end
				if Store then
					Store.Fire("flight", { phase = "arrive", target = "Pets", index = 1, total = #p.draws, source = "collect" })
				end
			end
			if wantsNext then
				if not returned then
					setPending(true)
					task.delay(10, function()
						if alive and not returned then
							returned = true
							finishNext()
						end
					end)
				end
				finishNext()
			else
				latest.current.dismiss()
			end
		end
		local engine = optionalOpening()
		if not engine then
			setFallback(true)
			return
		end
		local shot = engine.start({
			evolutionFocus = p.evolutionFocus,
			pack = p.pack, quantity = p.quantity, draws = p.draws, remaining = p.remaining, done = done, calls = calls,
			next = if p.onNext then requestNext else nil,
		})
		local function back()
			if shot.back then
				shot.back()
			end
		end
		p.backHandler.current = back
		return function()
			alive = false
			if p.backHandler.current == back then
				p.backHandler.current = nil
			end
			shot.cancel()
		end
	end, { fallback })
	if fallback then
		if p.pack ~= "Mystery" then return e(Classic, p) end
		local names = {}
		for _, row in p.draws do
			table.insert(names, row.wrapper)
		end
		return K.frame(0, 0, p.width, p.height, {
			Title = K.label("Packs received", p.width * .1, p.height * .26, p.width * .8, p.height * .12, 30),
			Wraps = K.label(table.concat(names, " · "), p.width * .1, p.height * .4, p.width * .8, p.height * .23, 22, { TextWrapped = true }),
			Collect = M.button("Collect", p.width * .5 - 100, p.height * .72, 200, 48, K.colors.Upgrades, p.dismiss),
		}, { BackgroundColor3 = K.ink, BackgroundTransparency = 0, Active = true, ZIndex = 32 })
	end
	-- Keep the receiving panel mounted and covered while the view model warms.
	return K.frame(0, 0, p.width, p.height, {
		Loading = if pending then K.label("Opening…", 0, p.height * .44, p.width, 48, 24) else nil,
	}, { BackgroundTransparency = 1, Active = true, ZIndex = 32 })
end

local EvolutionReveal = require(script.Parent.EvolutionReveal)

return function(p)
	if p.evolutions and #p.evolutions > 0 then
		-- Preserve the first-person opening and inspection of single or large
		-- batches. The combined receipt owns the only follow-up action.
		local props = table.clone(p)
		props.opening = Opening
		return e(EvolutionReveal, props)
	end
	if not p.draws or #p.draws == 0 then return e(Classic, p) end
	return e(Opening, p)
end
