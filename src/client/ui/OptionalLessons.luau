-- Owner: Version B. These hints never take input focus or open a menu.
local R = game:GetService("ReplicatedStorage")
local React = require(R.Packages.React)
local P = require(R.Shared.Progression)
local T = require(R.Shared.Tutorial)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Toasts = require(script.Parent.Parent.feedback.Toasts)
local Waypoint = require(script.Parent.Parent.tutorial.Waypoint)
local winterTrim = require(script.Parent.WinterTrim)
local player = game.Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local plate = Color3.fromHex("122749")

-- Only one post-tutorial pointer may own the area below the health bar.
-- Reserve it during the receipt delay so the next goal does not briefly flash.
local function reserve(active)
	if pg:GetAttribute("OptionalLessonVisible") ~= active then
		pg:SetAttribute("OptionalLessonVisible", active)
	end
end
local Run = game:GetService("RunService")
local Gui = game:GetService("GuiService")
local e, c = React.createElement, K.colors
local themes = {
	Pen = { "Cash", c.Cash, "Your pet pen", "Tap Assign Best" },
	Trail = { "Roll", c.Trails, "Trails shop", P.Trails[2].name },
	Aura = { "Power", c.Auras, "Auras shop", P.Auras[2].name },
}

local function message(key, state, guiding)
	if guiding then return themes[key][3], themes[key][4] end
	if key == "Pen" then
		return "Spare pets", ("Pen income +$%g/s"):format(player:GetAttribute("LessonGain") or 0)
	end
	local trail = key == "Trail"
	local item = if trail then P.Trails[2] else P.Auras[2]
	local price = tostring(item.price):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	local title = (if trail then "Faster trail" else "Stronger aura") .. "  $" .. price
	local change = if trail then ("Speed  %g → %g"):format(P.WalkSpeed(state), P.BaseWalkSpeed + item.speed)
		else ("HP & Power  %g× → %g×"):format(P.AuraMultiplier(state), item.multiplier)
	return title, change
end

local function send(name, key)
	R.EchowingNet.TripVisibility:FireServer("Lesson" .. name, key)
end

return function(p)
	local card, setCard = React.useState(nil)
	React.useEffect(function()
		if not p.enabled then
			reserve(false)
			setCard(nil)
			return
		end
		local since, candidate, shown, deadline, pointer, check
		local function show(value)
			if value == shown then return end
			shown = value
			setCard(value)
		end
		local function guide(key)
			if key == pointer then return end
			pointer = key
			Waypoint.Set(if key == "Pen" then { kind = "world", path = "Plot.Enclosure.GatePier1" }
				elseif key then T.Steps[T.Index[key]].pointer else nil)
			if key then Waypoint.SetScreenHidden(false) end
		end
		local connection = Run.Heartbeat:Connect(function()
			local now = os.clock()
			if check and now < check then return end
			check = now + 0.1
			local active = player:GetAttribute("LessonGuide")
			local key = active or player:GetAttribute("LessonOffer")
			local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if not themes[key] or pg:GetAttribute("ProgressGoalGuiding") or pg:GetAttribute("RecoveryVisible")
				or not player:GetAttribute("AtHome") or not player:GetAttribute("TipsReady")
				or player:GetAttribute("BatTraining") or player:GetAttribute("PackRecovery") or Gui.MenuIsOpen
				or player:GetAttribute("BatCombatZone") ~= "Practice" or not human or human.Health <= 0 then
				guide(nil)
				reserve(false)
				show(nil)
				candidate, since, deadline = nil, nil, nil
				return
			end
			reserve(true)
			guide(active)
			-- Tree gifts, boss notices and other receipts have priority over the hint.
			if next(Toasts.DebugState().lines) then
				show(nil)
				since = nil
				return
			end
			if active then
				show("Go" .. active)
				return
			end
			if candidate ~= key or not since then
				candidate, since, deadline = key, now, nil
				show(nil)
			elseif not deadline and now - since >= 1.2 then -- proposal: let receipt animations finish
				deadline = now + 12 -- proposal: dismiss unattended offers for this visit
				send("Seen", key)
				show(key)
			elseif deadline and now >= deadline then
				send("Dismiss", key)
				deadline = math.huge
				show(nil)
			end
		end)
		return function()
			connection:Disconnect()
			guide(nil)
			reserve(false)
		end
	end, { p.enabled })
	if not p.enabled or not card then return nil end
	local guiding = card:sub(1,2) == "Go"
	local key = if guiding then card:sub(3) else card
	local theme = themes[key]
	local title, detail = message(key, p.snapshot, guiding)
	local u = math.min(p.w / 550, p.h / 360, if p.phone then 1.32 else 1.18)
	local w = if guiding then 254 else 354
	local function tap(name)
		return function()
			send(name, key)
			setCard(nil)
		end
	end
	local y = if p.phone then 72 * p.unit else (if p.compact then 47 else 66)
	local align = Enum.TextXAlignment.Left
	-- Only one frame is painted. The snow crest and bottom rim sit outside the
	-- content row, including the button shadows. Keep hit targets fixed when the event ends.
	local plain = K.frame(0, 0, w, 58, {
		Round = K.corner(12), Edge = K.stroke(theme[2], 2),
	}, { BackgroundColor3 = plate, BackgroundTransparency = 0.04 })
	local closeX = w - 53
	local actionX = closeX - 96
	local textWidth = (if guiding then closeX else actionX) - 52 - 8
	local small = game:GetService("UserInputService").TouchEnabled
	local inset = if small then 4 else 0
	local h = 38 - 2 * inset
	local wideInset = if small then 6 else 0
	return K.frame((p.w - w*u)/2, y, w, 58, {
		Scale = e("UIScale", { Scale = u }),
		Trim = K.frame(0, 0, w, 58, {
			Snow = React.cloneElement(winterTrim(w, 68, "cap"), { color = plate, y = -9, fallback = plain }),
		}, { ZIndex = 0 }),
		Icon = K.icon(theme[1], 14, 14, 32, 32),
		Title = K.label(title, 52, 11, textWidth, 18, 16,
			{ TextXAlignment = align, TextColor3 = theme[2], TextScaled = #title > 18 }),
		Detail = K.label(detail, 52, 31, textWidth, 17, 14,
			{ TextXAlignment = align, TextScaled = #detail > 18 }),
		ShowMe = if not guiding then M.button("Show me", actionX + wideInset, 11 + inset, 86 - 2 * wideInset, h,
			c.Upgrades, tap("Start"), if small then 13 else 15, { hitPadding = Vector2.new(wideInset, inset) }) else nil,
		DismissLesson = M.button("×", closeX + inset, 11 + inset, h, h, c.Health,
			tap("Dismiss"), if small then 19 else 23, { hitPadding = Vector2.new(inset, inset) }),
	}, { ZIndex = 14 })
end
