-- Post-onboarding only. The server nominates the most recent affordable topic.
-- No focus or movement ownership until the player deliberately opens Upgrades.
local R = game:GetService("ReplicatedStorage")
local React = require(R.Packages.React)
local Progression = require(R.Shared.Progression)
local Toasts = require(script.Parent.Parent.feedback.Toasts)
local K = require(script.Parent.HudKit)
local Settings = require(script.Parent.Parent.feedback.Settings)
local player = game.Players.LocalPlayer
local Run = game:GetService("RunService")
local Gui = game:GetService("GuiService")
local Tip = {}

local function quiet()
	local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return player:GetAttribute("AtHome") and player:GetAttribute("TipsReady")
		and not player.PlayerGui:GetAttribute("ProgressGoalGuiding")
		and not player:GetAttribute("LessonOffer") and not player:GetAttribute("LessonGuide")
		and human and human.Health > 0 and human.WalkSpeed > 0 and not player:GetAttribute("BatTraining")
		and player:GetAttribute("BatCombatZone") == "Practice" and not player:GetAttribute("PackRecovery")
		and not Gui.MenuIsOpen and not next(Toasts.DebugState().lines)
end

function Tip.Card(p)
	local tip, setTip = React.useState(nil)
	local spent = React.useRef(false)
	React.useEffect(function()
		if not p.enabled then
			setTip(nil)
			p.reference.current = nil
			return
		end
		local since, candidate, untilTime, nextCheck
		local connection = Run.Heartbeat:Connect(function()
			local now = os.clock()
			if nextCheck and now < nextCheck then return end
			nextCheck = now + 0.08
			if untilTime then
				if now > untilTime or not quiet() then
					p.reference.current = nil
					setTip(nil)
					untilTime = nil
				end
				return
			end
			if spent.current then return end
			local key = player:GetAttribute("UpgradeSuggestion")
			local nav = p.root.current
			local tile = nav and nav:FindFirstChild("Upgrades", true)
			if not key or not tile or not quiet() then
				since = nil
				return
			end
			if candidate ~= key or not since then
				candidate, since = key, now
			elseif now - since >= 1 then
				local scale = nav.AbsoluteSize.X / p.width
				local group = nav:FindFirstChild("Nav") or tile
				local edge = group.AbsolutePosition.X + group.AbsoluteSize.X
				local center = tile.AbsolutePosition.Y + tile.AbsoluteSize.Y * 0.5
				local pos = (Vector2.new(edge, center) - nav.AbsolutePosition) / scale
				p.reference.current, spent.current, untilTime = key, true, now + 4
				setTip({ key = key, pos = pos })
				R.EchowingNet.TripVisibility:FireServer("Displayed", key)
			end
		end)
		return function() connection:Disconnect() end
	end, { p.enabled, p.width })
	if not p.enabled or not tip then return nil end
	local key = tip.key
	local rank = Progression.Rank(p.snapshot, key)
	local cost = Progression.UpgradePrice(key, rank)
	if not cost then return nil end
	local benefit = Progression.UpgradeText(key, rank, player) .. " → " .. Progression.UpgradeText(key, rank + 1, player)
	if key == "cash" then
		local income = p.snapshot.rate
		benefit = ("$%g/s → $%g/s"):format(income, income / Progression.CashRankMultiplier(rank) * Progression.CashRankMultiplier(rank + 1))
	end
	local price = tostring(cost):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	local u = math.clamp(math.min(p.height / 730, p.width / 1300), 0.46, 1.12)
	local compact = p.height < 500
	local x, y = tip.pos.X + 12*u, math.clamp(tip.pos.Y-47*u, 10, p.height-104*u)
	return React.createElement("TextButton", {
		Position = UDim2.fromOffset(x,y), Size = UDim2.fromOffset(264*u,94*u), Text = "",
		BackgroundColor3 = Color3.fromHex("152746"), Selectable = false, ZIndex = 15,
		[React.Event.Activated] = function() p.open("Upgrades") end,
	}, {
		Round = K.corner(12*u), Edge = K.stroke(Color3.fromHex("7DFFE3"), 2),
		Icon = not compact and K.icon(Progression.UpgradeByKey[key].icon, 6*u, 15*u, 52*u, 52*u),
		Name = K.label(Progression.UpgradeByKey[key].name, (if compact then 4 else 58)*u, 6*u, (if compact then 256 else 199)*u, 24*u, 21*u),
		Benefit = K.label(benefit, (if compact then 4 else 55)*u, 32*u, (if compact then 256 else 203)*u, 24*u, 19*u, { TextScaled = true, TextColor3 = K.colors.Sand }),
		Cost = K.label("$"..price, (if compact then 8 else 49)*u, 61*u, (if compact then 139 else 114)*u, 24*u, 19*u, { TextColor3 = K.colors.Cash }),
		View = K.label("View ›", 160*u, 60*u, 96*u, 26*u, 21*u),
	})
end

function Tip.Reveal(root, key)
	-- Wait for the menu's scale animation, then center the entire row. Clamping
	-- preserves the first/last row. Give the scroll back after this single move.
	local elapsed, revealed = 0, nil
	local reduced = Settings.Snapshot().ReducedMotionEnabled
	local connection
	connection = Run.RenderStepped:Connect(function(dt)
		elapsed += dt
		if not root or not root.Parent or elapsed > 2.6 then
			connection:Disconnect()
			return
		end
		if elapsed < 0.26 then return end
		local rows = root:FindFirstChild("Rows", true)
		local row = rows and rows:FindFirstChild(key)
		local mark = row and row:FindFirstChild("Suggested")
		if not mark or not rows:IsA("ScrollingFrame") or row.AbsoluteSize.Y < 1 then return end
		if not revealed then
			local window = rows.AbsoluteWindowSize.Y
			local center = row.AbsolutePosition.Y - rows.AbsolutePosition.Y + row.AbsoluteSize.Y / 2
			local y = math.clamp(rows.CanvasPosition.Y + center - window / 2, 0,
				math.max(0, rows.AbsoluteCanvasSize.Y - window))
			rows.CanvasPosition = Vector2.new(rows.CanvasPosition.X, y)
			if center < row.AbsoluteSize.Y / 2 - 1 or center > window - row.AbsoluteSize.Y / 2 + 1 then return end
			revealed = elapsed
			mark.Visible = true
			R.EchowingNet.TripVisibility:FireServer("Viewed", key)
		end
		local age = elapsed - revealed
		if reduced or age >= 1.6 then
			mark.Outline.Thickness = 3
			connection:Disconnect()
		else
			mark.Outline.Thickness = 3 + 2 * math.sin(math.pi * age / 0.8) ^ 2
		end
	end)
	return function() connection:Disconnect() end
end
return Tip
