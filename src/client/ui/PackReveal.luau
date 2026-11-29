local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local C = require(script.Parent.PetCollection)
local Art = require(script.Parent.PackRevealArt)
local Card = require(script.Parent.PetCard)
local Fx = require(script.Parent.PackRevealFx)
local Motion = require(script.Parent.PackRevealMotion)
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
local Sound, Flags, Store, Flights = optional("Sound"), optional("Flags"), optional("Store"), optional("Flights")
local center = Vector2.new(0.5, 0.5)
local full = UDim2.fromScale(1, 1)
local REVEAL_CARD_ASPECT = Card.packAspect
local rarityOrder = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6,
	God = 7, Secret = 8, Cosmic = 9, Ancient = 10, Sovereign = 11, Apex = 11, Clan = 11, Limited = 11,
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

-- Pack sounds ride the UI bus. Each maps to a feedback cue (catalog P2/P3/P4); when that cue has
-- no asset the original pack WAV below plays instead.
local FEEDBACK_CUE = { Foil = "PackRip", Deal = "CardDeal", Turn = "LegendaryFlip" }
-- LegendaryFlip volume by tier: Common is near-silent, Legendary and above at full weight.
local TIER_VOLUME = { Common = 0.12, Uncommon = 0.3, Rare = 0.5, Epic = 0.7, Legendary = 1, Mythic = 1, Secret = 1 }

local function audioParts()
	local sounds = {}
	-- These original WAVs live in Studio's local content folder (tools/install_pack_sounds.py).
	if RunService:IsStudio() then
		local group = Sound and Sound.Group("UI")
		for name, volume in { Foil = 0.55, Deal = 0.36, Turn = 0.53, Collect = 0.48 } do
			sounds[name] = e("Sound", {
				SoundId = "rbxasset://sounds/SuperheroPetPacks/" .. name .. ".wav",
				Volume = volume,
				SoundGroup = group,
			})
		end
	end
	return e("Folder", nil, sounds)
end

local function cue(root, name, speed, volume)
	local feedbackCue = FEEDBACK_CUE[name]
	if feedbackCue and Sound and Sound.Asset(feedbackCue) then
		Sound.Play(feedbackCue, { pitch = speed, volume = volume })
		return
	end
	local sound = root and root.Audio:FindFirstChild(name)
	if sound then
		sound.PlaybackSpeed = speed or 1
		if name == "Collect" then
			-- The local playback copy can finish after the receipt unmounts.
			SoundService:PlayLocalSound(sound)
		else
			if sound.IsPlaying then
				sound:Stop()
			end
			sound.TimePosition = 0
			sound:Play()
		end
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

return function(p)
	local root = React.useRef(nil)
	local session = React.useRef(nil)
	local stage, setStage = React.useState("Sealed")
	local page, setPage = React.useState(1)
	if not session.current then
		session.current = {
			phase = "Sealed",
			since = os.clock(),
			pull = 0,
			direction = 1,
			flips = {},
			sounded = {},
			draws = p.draws or reviewResults(p.pack, p.quantity, p.collection.pets),
		}
	end
	local s = session.current
	local w, h = p.width, p.height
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

	local function transition(nextStage)
		s.phase = nextStage
		s.since = os.clock()
		setStage(nextStage)
	end
	local function tear()
		if s.phase ~= "Sealed" then
			return
		end
		s.drag = nil
		s.releaseAt = Motion.tear * (1 - s.pull)
		transition("Deal")
	end
	local function flip(i)
		if s.phase == "Choose" and not s.flips[i] then
			s.flips[i] = os.clock()
			s.lastFlip = s.flips[i]
		end
	end
	local function revealAll()
		if s.phase == "Auto" then
			for i = 1, #s.draws do
				s.flips[i] = os.clock() - 3
				s.sounded[i] = true
			end
			transition("Receipt")
		elseif s.phase == "Choose" then
			transition("Auto")
			s.nextFlip = os.clock()
			s.cursor = 1
		end
	end
	local function collect()
		if s.phase ~= "Receipt" then
			return
		end
		transition("Return")
		cue(root.current, "Collect")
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
			if s.phase == "Sealed" then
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
			if math.abs(dx) < 4 then
				return
			end
			if s.pull == 0 then
				s.direction = if dx < 0 then -1 else 1
			end
			s.cancelTap = true
			s.pull = math.clamp(math.max(s.pull, drag.start + s.direction * dx / drag.distance), 0, 1)
			if s.pull >= 1 then
				tear()
			end
		end
		local moved = Input.InputChanged:Connect(move)
		local ended = Input.InputEnded:Connect(function(input)
			if s.drag and input == s.drag.input then
				s.drag = nil
			end
		end)
		return function()
			moved:Disconnect()
			ended:Disconnect()
		end
	end, {})
	React.useEffect(function()
		local node = root.current
		local button = if stage == "Sealed"
			then node.WrapperHit
			elseif stage == "Choose" then node:FindFirstChild("Hit1")
			else node:FindFirstChild("Action")
		if button and (Input.GamepadEnabled or GuiService.SelectedObject) then
			GuiService.SelectedObject = button
		end
	end, { stage, shownPage })

	React.useEffect(function()
		local node = root.current
		local restingPhase
		local restingFlip
		local connection = RunService.RenderStepped:Connect(function()
			local now = os.clock()
			local phase = s.phase
			local elapsed = now - s.since
			local reduced = GuiService.ReducedMotionEnabled
			if phase == "Return" then
				-- P5: faces shrink and fly to the Pets binder button in 0.6 s, cross-fading into it.
				-- Reduced effects keep the flight but drop the spin.
				local t = math.clamp(elapsed / 0.6, 0, 1)
				local k = t * t * (3 - 2 * t)
				local hud = Flights and Flights.ControlCenter("Pets")
				-- hud and AbsolutePosition are screen pixels; slot offsets are HUD units under a UIScale.
				local unit = if w > 0 and node.AbsoluteSize.X > 0 then node.AbsoluteSize.X / w else 1
				local goal = if hud then (hud - node.AbsolutePosition) / unit else nil
				node.Tint.Visible = false
				for j = 1, perPage do
					local slot = node:FindFirstChild("Draw" .. (start + j))
					if slot then
						slot.Visible = t < 1
						slot.Burst.Visible = false
						node["RevealLight" .. (start + j)].Visible = false
						node["RevealSparks" .. (start + j)].Visible = false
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
				local fade = math.clamp((elapsed - 0.45) / 0.70, 0, 1)
				node.Curtain.Visible = fade > 0
				node.Curtain.BackgroundTransparency = 1 - math.sin(fade * math.pi)
				node.Backdrop.Visible = fade < 0.5
				node.BackgroundTransparency = if fade < 0.5 then 0 else 1
				node.Heading.Visible = t < 0.85
				if node:FindFirstChild("Action") then
					node.Action.Visible = t < 0.95
				end
				if elapsed >= 1.15 then
					s.phase = "Collected"
					p.dismiss()
				end
				return
			end
			local age = if phase == "Deal" then elapsed - s.releaseAt else 0
			local rayTime = age - 0.10
			local hasMouthLight =
				Fx.mouth(node.MouthFlash, node.MouthSparks, if phase == "Deal" then age else nil, s.direction, reduced)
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
			local bannerAge = if phase == "Sealed" then elapsed - 0.94 else elapsed
			do
				-- P4: a Mythic or Secret face turned on this page washes the background in its colour.
				local strongest, since = 0, nil
				for j = 1, perPage do
					local draw, at = s.draws[start + j], s.flips[start + j]
					local weight = draw and rarityOrder[draw.rarity] or 0
					if at and weight >= 6 and weight > strongest then
						strongest, since = weight, at
						node.Tint.BackgroundColor3 = Contract.RarityColors[draw.rarity] or Color3.fromHex(C.rims[draw.rarity])
					end
				end
				local ramp = if since then (if reduced then 1 else math.clamp((now - since) / 0.4, 0, 1)) else 0
				node.Tint.Visible = ramp > 0
				node.Tint.BackgroundTransparency = 1 - 0.2 * ramp
			end
			node.Heading.Visible = if phase == "Deal" then age < 0.29 else bannerAge >= 0 or reduced
			node.Heading.Rotation = if reduced
				then 0
				elseif phase == "Deal" then math.max(0, age) * 36
				else math.sin(bannerAge * 9) * math.exp(-math.max(0, bannerAge) * 2.9) * 15
			-- P1: the black bumper clears in 0.42 s (reference 0.3-1.5 s, load dependent); the
			-- ShortBumper option caps it at 0.3 s.
			local bumper = if Flags and Flags.Get("ShortBumper") then 0.3 else 0.42
			node.Curtain.Visible = phase == "Sealed" and elapsed < bumper
			if node.Curtain.Visible then
				node.Curtain.BackgroundTransparency = math.clamp((elapsed - bumper * 0.238) / (bumper * 0.762), 0, 1)
			end
			-- P2: the pack lands as the bumper starts to clear.
			if phase == "Sealed" and not s.arrived and elapsed >= bumper * 0.238 then
				s.arrived = true
				if Sound and Sound.Asset("PackArrival") then
					Sound.Play("PackArrival")
				end
			end
			if phase == restingPhase and s.lastFlip == restingFlip then
				return
			end
			if phase == "Sealed" or phase == "Deal" then
				Motion.wrapper(
					node.Wrapper,
					node.Hint,
					elapsed,
					s.pull,
					phase == "Deal",
					reduced,
					x,
					y,
					packWidth,
					packHeight,
					s.direction
				)
				if phase == "Sealed" then
					node.Hint.Visible = node.Hint.Visible and (bannerAge >= 0 or reduced)
					return
				end
				if not s.snapped and age >= 0 then
					s.snapped = true
					cue(node, "Foil")
				end
				if not s.dealt and age >= Motion.launch then
					s.dealt = true
					if Sound and Sound.Asset("CardDeal") then
						-- P3: one tick per card, 0.2 s apart (the deal's own stagger).
						for card = 1, math.min(perPage, #s.draws) do
							task.delay((card - 1) * 0.2, function()
								Sound.Play("CardDeal")
							end)
						end
					else
						cue(node, "Deal")
					end
				end
				if age >= Motion.deal + 0.46 + math.max(0, perPage - 2) * Motion.stagger then
					transition("Choose")
				end
			else
				node.Wrapper.Visible = false
				node.Hint.Visible = false
			end
			if phase == "Auto" and now >= s.nextFlip then
				while s.cursor <= #s.draws and s.flips[s.cursor] do
					s.cursor += 1
				end
				if s.cursor <= #s.draws then
					setPage(math.ceil(s.cursor / perPage))
					s.flips[s.cursor] = now
					s.lastFlip = now
					s.cursor += 1
					s.nextFlip = now + 0.36
				end
			end
			local done = true
			local firstHidden
			for i = 1, #s.draws do
				local at = s.flips[i]
				if at and not s.sounded[i] and now - at >= Motion.flip * 0.5 then
					s.sounded[i] = true
					cue(node, "Turn", 1 + ((i - 1) % 4) * 0.055, TIER_VOLUME[s.draws[i].rarity] or 0.5)
					local priority = rarityOrder[s.draws[i].rarity] or 1
					local caption = s.caption
					if
						not caption
						or now >= caption.expires
						or caption.pageStart ~= start
						or priority >= caption.priority
					then
						s.caption = {
							index = i,
							expires = at + Motion.flip * 0.5 + Motion.letterDuration,
							pageStart = start,
							priority = priority,
						}
					end
				end
				if not at or now - at < Motion.flip then
					done = false
				end
			end
			for j = 1, perPage do
				local i = start + j
				local slot = node:FindFirstChild("Draw" .. i)
				if slot then
					local flipAge = if s.flips[i] then now - s.flips[i] else nil
					local hasNiagara = Fx.card(
						node["RevealLight" .. i],
						node["RevealSparks" .. i],
						s.draws[i].rarity,
						if flipAge then flipAge - Motion.flip * 0.5 else nil,
						reduced
					)
					Motion.card(
						slot,
						flipAge,
						if phase == "Deal" then age else nil,
						reduced,
						x,
						y,
						columnX(j),
						cw,
						ch,
						j,
						columnX(1),
						if phase == "Choose"
								and s.hover == i
								and not s.flips[i]
							then math.clamp((now - s.hoverAt) / 0.11, 0, 1)
							else 0,
						hasNiagara,
						s.draws[i].level
					)
					if not firstHidden and not s.flips[i] then
						firstHidden = j
					end
					local titleAge = if s.caption and s.caption.index == i then flipAge else nil
					Motion.letters(node["Letters" .. i], s.draws[i].rarity, titleAge, reduced, x, y, columnX(j), ch)
				end
			end
			node.NextCard.Visible = phase == "Choose" and firstHidden ~= nil
			if node.NextCard.Visible then
				node.NextCard.Position = offset(
					columnX(firstHidden),
					y - ch * 0.54 - (if reduced then 0 else (1 + math.sin(elapsed * 6)) * ch * 0.018)
				)
			end
			if done and (phase == "Auto" or phase == "Choose") then
				transition("Receipt")
			end
			if phase == "Receipt" and elapsed > 2.35 and now - (s.lastFlip or 0) > 2.35 then
				restingPhase = phase
				restingFlip = s.lastFlip
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { w, h, start, perPage })

	local mouthY = y - packHeight * 0.385
	local mouthFlash, mouthSparks = Fx.mouthSprites(x, mouthY, packWidth, h)
	local parts = {
		ReturningBinder = if stage == "Return"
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
		Backdrop = Art.backdrop(w, h),
		Tint = K.frame(0, 0, w, h, nil, {
			BackgroundColor3 = Contract.RarityColors.Mythic,
			BackgroundTransparency = 1,
			Visible = false,
			Interactable = false,
			ZIndex = 2,
		}),
		Audio = audioParts(),
		MouthFlash = mouthFlash,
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
			0,
			0,
			w,
			h,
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
	if stage ~= "Sealed" then
		for j = 1, perPage do
			local i = start + j
			local draw = s.draws[i]
			if not draw then
				break
			end
			local light, sparks = Fx.cardSprites(draw.rarity, columnX(j), y, ch)
			parts["RevealLight" .. i] = light
			parts["RevealSparks" .. i] = sparks
			parts["Draw" .. i] = K.frame(columnX(j), y, cw, ch, {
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
				Veil = e(
					"Frame",
					{ Size = full, BackgroundColor3 = K.ink, BorderSizePixel = 0, ZIndex = 6, Visible = false },
					{ Corner = K.corner(8) }
				),
			}, { AnchorPoint = center, Visible = false, ZIndex = 4 })
			parts["Letters" .. i] = K.frame(0, 0, w, h, Art.rarityLetters(draw, ch), { Visible = false, ZIndex = 9 })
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
			})
		end
	end
	local sealed = stage == "Sealed"
	local heading = if sealed or stage == "Deal"
		then "Pull across the seal"
		elseif stage == "Receipt" or stage == "Return" then "Added to your pets"
		else "Turn your pet cards"
	local hw, hh = math.min(w * 0.61, h * 1.04), math.clamp(h * 0.082, 28, 58)
	parts.Heading = K.frame(x - hw / 2, h * 0.065, hw, hh, {
		Face = K.plate(K.colors.Teal, 8, true),
		Text = K.label(heading, 4, 0, hw - 8, hh, hh * 0.56),
	}, { ZIndex = 7 })
	-- U1 desktop fixture is 240×52; A 03:16 gives Collect more weight on ultrawide.
	local wide = math.clamp((w / h - 16 / 9) / 0.61, 0, 1)
	local bw = if p.compact then math.min(216, w * 0.35) else math.min(w * 0.4, (240 + 68 * wide) * h / 720)
	local bh = if p.compact then 44 else (52 + 24 * wide) * h / 720
	local footerY = math.min(h - bh - 6, y + ch * 0.5 + math.max(9, h * 0.026))
	local receipt = stage == "Receipt" or stage == "Return"
	if stage == "Choose" or stage == "Auto" or receipt then
		parts.Action = M.button(
			if receipt then "Collect" elseif stage == "Auto" then "Skip reveal" else "Reveal all",
			x - bw / 2,
			footerY,
			bw,
			bh,
			if receipt then K.colors.Upgrades else K.colors.Pets,
			if receipt then collect else revealAll,
			bh * 0.48
		)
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
		ClipsDescendants = true,
		ZIndex = 30,
	})
end
