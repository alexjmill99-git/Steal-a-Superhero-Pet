--!nonstrict

-- Floating-text presenters over WorldText (build/phases/15a §3, catalog F1, F2, F4, F5).
--
--   F1 TrainingTick  "+N" with the Power star, ringed around the avatar, max 10 alive.
--   F2 KillReward    "+$N" over "+N Power", one floater: a value within 0.3 s merges, later replaces.
--   F4 streak        italic "Nx" + drain bar + "+N% MULT", driven by the KillStreak* attributes.
--   F5 Level         "LEVEL UP" ghost over the head with two trailing copies and the ring burst.
--
-- Floaters.Present(receipt) is routed by FeedbackDirector (KillReward, Level, TrainingTick).
-- Presentation only: nothing here calls a remote that grants. Every label is a stud-sized
-- WorldText root with an explicit MaxDistance (AGENTS.md world-space UI rule).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)
local Sound = require(script.Parent.Sound)
local Store = require(script.Parent.Store)
local WorldText = require(script.Parent.WorldText)

local Floaters = {}

local player = Players.LocalPlayer
local Colors = Contract.Colors

local MAX_TRAINING = 10
local MERGE_WINDOW = 0.3
local STREAK_MIN = 2

-- Number abbreviation shared with the HUD (K/M/B/T).
local function abbreviate(value)
	local ok, Fixtures = pcall(function()
		return require(script.Parent.Parent.ui.HudFixtures)
	end)
	local n = math.floor((tonumber(value) or 0) + 1e-6)
	if ok and type(Fixtures.short) == "function" then
		return Fixtures.short(n)
	end
	return tostring(n)
end

-- Power star from the HUD icon atlas (HudKit.icons.Power).
local starIcon, starOffset, starSize = "rbxassetid://105106962115486", Vector2.new(0, 512), Vector2.new(256, 256)
do
	local ok, Kit = pcall(function()
		return require(script.Parent.Parent.ui.HudKit)
	end)
	if ok and Kit.icons and Kit.icons.Power then
		local index = Kit.icons.Power
		starIcon = Kit.atlas
		starOffset = Vector2.new(index % 4 * 256, math.floor(index / 4) * 256)
	end
end

local function root()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function target(receipt)
	local part = root()
	if part then
		return part
	end
	return if typeof(receipt.origin) == "Vector3" then receipt.origin else nil
end

-- ── F1 · training ticks ────────────────────────────────────────────────────────────────────────

local ringAngle = math.random() * 2 * math.pi

local function presentTraining(receipt)
	local power = tonumber(receipt.power) or 0
	if power <= 0 then
		return
	end
	local anchor = target(receipt)
	if not anchor then
		return
	end
	local live = WorldText.Live("Training")
	while #live >= MAX_TRAINING do
		table.remove(live, 1):Release()
	end
	-- Golden-angle steps keep neighbouring ticks apart on the ring around the avatar.
	ringAngle += 2.4
	-- Reference (A 00:15–00:18, Fresh 00:57): ticks scatter wide around the lifter, from the
	-- floor up to above the head, about a quarter of the picture across.
	local radius = 4 + math.random() * 3.5
	local direction = Vector3.new(math.cos(ringAngle), 0, math.sin(ringAngle))
	local levelOne = Store.Target("Level") <= 1
	local reduced = Settings.Reduced()
	local handle = WorldText.Spawn("Training", anchor, {
		{ text = "+" .. abbreviate(power), color = if levelOne then Colors.Parchment else Colors.Brass },
		{ icon = starIcon },
	}, {
		offset = direction * radius + Vector3.new(0, -1.5 + math.random() * 5, 0),
		drift = if reduced then Vector3.zero else direction * 1.4,
		rise = if reduced then 0.8 else 1.4,
		life = 1.0,
		fadeFrom = 0.45,
		pop = not reduced,
	})
	if handle then
		local icon = handle:Label(2)
		if icon and icon:IsA("ImageLabel") then
			icon.ImageRectOffset = starOffset
			icon.ImageRectSize = starSize
		end
	end
	Sound.Play("TrainingRep")
end

-- ── F2 · kill reward ───────────────────────────────────────────────────────────────────────────

local reward = { at = -1, cash = 0, power = 0 }

local function rewardSegments()
	local segments = {}
	local line = 1
	-- One label per line: split equal-width segments drifted apart at close range ("+$    17").
	-- The whole label re-pops when the value changes, which is how F2 reads in the reference.
	if reward.cash > 0 then
		table.insert(segments, { text = "+$" .. abbreviate(reward.cash), color = Colors.Cash, line = line })
		line += 1
	end
	if reward.power > 0 then
		table.insert(
			segments,
			{ text = "+" .. abbreviate(reward.power) .. " Power", color = Colors.Power, line = line }
		)
	end
	return segments
end

local function presentReward(receipt)
	local cash = math.floor(tonumber(receipt.cash) or 0)
	local power = math.floor(tonumber(receipt.power) or 0)
	if cash <= 0 and power <= 0 then
		return
	end
	local anchor = target(receipt)
	if not anchor then
		return
	end
	local now = os.clock()
	local handle = WorldText.Get("KillReward")
	local reduced = Settings.Reduced()
	if handle and now - reward.at <= MERGE_WINDOW then
		-- A second kill inside the window adds into the live floater and pops again.
		reward.cash += cash
		reward.power += power
		reward.at = now
		handle:Update(rewardSegments(), { pop = not reduced })
		return
	end
	-- Outside the window the new value replaces the old floater: it never stacks.
	reward.cash, reward.power, reward.at = cash, power, now
	WorldText.Spawn("KillReward", anchor, rewardSegments(), {
		replaceKey = "KillReward",
		-- Stack order from A 02:15.2 (top→bottom): LEVEL UP, +$N, +N Power at chest height.
		offset = Vector3.new(0, 2.7, 0),
		rise = if reduced then 0.4 else 0.8,
		life = 0.9,
		fadeFrom = 0.55,
		pop = not reduced,
	})
end

-- ── F4 · streak ────────────────────────────────────────────────────────────────────────────────

local streak = { handle = nil, count = 0, window = 5, fill = nil, loop = nil, hint = nil, checkedAt = 0 }
local STREAK_RECHECK = 0.2

local function streakColor(count)
	local t = math.clamp((count - STREAK_MIN) / 20, 0, 1)
	if t < 0.5 then
		return Colors.Parchment:Lerp(Colors.Brass, t * 2)
	end
	return Colors.Brass:Lerp(Colors.Rust, (t - 0.5) * 2)
end

local function streakValues()
	local count = tonumber(player:GetAttribute("KillStreak")) or 0
	local bonus = tonumber(player:GetAttribute("KillStreakBonus")) or 0
	local endsAt = tonumber(player:GetAttribute("KillStreakEndsAt"))
	local hint = streak.hint
	-- The receipt can land a frame before the attributes; prefer it only while it is fresh.
	if hint and os.clock() - hint.at < 0.5 and hint.count > count then
		count, bonus, endsAt = hint.count, hint.bonus, hint.endsAt or endsAt
	end
	return count, bonus, endsAt
end

-- Rows: numeral, drain bar slot, caption. Shaped after every WorldText rebuild.
local function shapeStreak(handle, count)
	local numeral, slot, caption = handle:Label(1), handle:Label(2), handle:Label(3)
	if not (numeral and slot and caption) then
		return
	end
	pcall(function()
		numeral.FontFace =
			Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
	end)
	numeral.TextColor3 = streakColor(count)
	caption.TextColor3 = Colors.PaleIce
	for index, scale in { 0.5, 0.1, 0.26 } do
		local row = handle:Label(index).Parent
		row.Size = UDim2.fromScale(1, scale)
	end
	local track = Instance.new("Frame")
	track.Name = "Drain"
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Size = UDim2.fromScale(0.8, 0.7)
	track.BackgroundColor3 = Colors.Navy
	track.BorderSizePixel = 0
	track.Parent = slot
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Colors.Error
	fill.BorderSizePixel = 0
	fill.Parent = track
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	streak.fill = fill
end

local function hideStreak()
	if streak.handle then
		streak.handle:Release()
	end
	streak.handle, streak.fill, streak.count, streak.anchor = nil, nil, 0, nil
end

local STREAK_REACH = 30

-- Nearest live BatEnemy root within reach of the avatar, with a label height above its plate.
local function streakAnchor()
	local avatar = root()
	if not avatar then
		return nil, 0
	end
	local best, bestDistance, bestHeight = nil, STREAK_REACH, 0
	for _, model in CollectionService:GetTagged("BatEnemy") do
		if model:IsA("Model") and model:GetAttribute("EnemyDefeated") ~= true then
			local part = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
			if part and part:IsA("BasePart") then
				local distance = (part.Position - avatar.Position).Magnitude
				if distance < bestDistance then
					local size = model:GetExtentsSize()
					best, bestDistance = part, distance
					bestHeight = (model:GetPivot().Position.Y - part.Position.Y) + size.Y * 0.5 + 3.2
				end
			end
		end
	end
	if best then
		return best, bestHeight
	end
	return avatar, 8.4 -- above the kill-reward text when no enemy is in reach
end

local function showStreak(count, bonus, endsAt)
	local percent = math.floor(bonus * 100 + 0.5)
	local segments = {
		{ text = count .. "x", color = streakColor(count), line = 1 },
		{ text = " ", line = 2, weight = 1 },
		{ text = ("+%d%% MULT"):format(percent), color = Colors.PaleIce, line = 3 },
	}
	local pop = not Settings.Reduced()
	-- Reference A 02:24: the "12x" chip rides over the enemy being fought, beside its plate,
	-- not over the avatar. Use the nearest live enemy; fall back to the avatar.
	local anchor, height = streakAnchor()
	if not anchor then
		return
	end
	local handle = streak.handle
	if handle and handle:Alive() and streak.anchor == anchor then
		handle:Update(segments, { pop = pop })
	else
		if handle and handle:Alive() then
			handle:Release()
		end
		handle = WorldText.Spawn("Streak", anchor, segments, {
			hold = true,
			pop = pop,
			offset = Vector3.new(0, height, 0),
		})
		streak.handle, streak.anchor = handle, anchor
	end
	if handle then
		shapeStreak(handle, count)
	end
	streak.count = count
	streak.window = math.max(1, (endsAt or 0) - workspace:GetServerTimeNow())
end

local function streakStep()
	local count, bonus, endsAt = streakValues()
	local now = workspace:GetServerTimeNow()
	local active = count >= STREAK_MIN and (endsAt == nil or endsAt > now)
	if not active then
		if streak.handle then
			hideStreak()
		end
		return
	end
	if count ~= streak.count or not (streak.handle and streak.handle:Alive()) then
		showStreak(count, bonus, endsAt)
	elseif now - streak.checkedAt >= STREAK_RECHECK then
		-- ~5 Hz: if the anchored enemy was defeated or removed, re-anchor (showStreak respawns the chip).
		streak.checkedAt = now
		local anchor = streak.anchor
		local model = anchor and anchor:FindFirstAncestorOfClass("Model")
		if anchor and (not anchor.Parent or (model and model:GetAttribute("EnemyDefeated") == true)) then
			local window = streak.window
			showStreak(count, bonus, endsAt)
			streak.window = window
		end
	end
	if streak.fill and endsAt then
		streak.fill.Size = UDim2.fromScale(math.clamp((endsAt - now) / streak.window, 0, 1), 1)
	end
end

local function ensureStreakLoop()
	if not streak.loop then
		streak.loop = RunService.RenderStepped:Connect(streakStep)
	end
end

-- ── F5 · level ─────────────────────────────────────────────────────────────────────────────────

local function feetCFrame(receipt)
	local part = root()
	if part then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local hip = if humanoid then humanoid.HipHeight else 2
		return CFrame.new(part.Position - Vector3.new(0, part.Size.Y / 2 + hip, 0))
	end
	return if typeof(receipt.origin) == "Vector3" then CFrame.new(receipt.origin) else nil
end

local function levelSound(receipt)
	local to = tonumber(receipt.to) or 0
	if Flags.Get("LevelChimePolicy") then
		-- Authored option: full sting on the first and every 10th level, a soft chime otherwise.
		Sound.Play(if receipt.firstOfSession or (to > 0 and to % 10 == 0) then "FirstLevelUp" else "LevelChime")
	elseif receipt.firstOfSession then
		-- Reference (A 00:19.50): a sting on the first level only; later levels have no accent.
		Sound.Play("FirstLevelUp")
	end
end

local function presentLevel(receipt)
	local anchor = target(receipt)
	local reduced = Settings.Reduced()
	if anchor then
		local copies = if reduced then 1 else 3
		for index = 1, copies do
			local function spawn()
				WorldText.Spawn(
					"LevelGhost",
					anchor,
					{ { text = "LEVEL UP", color = if index == 1 then Colors.Parchment else Colors.Brass } },
					{
						replaceKey = "LevelGhost" .. index,
						offset = Vector3.new(0, 6.3 - (index - 1) * 0.45, 0),
						opacity = ({ 1, 0.45, 0.2 })[index],
						rise = 1.0,
						life = 1.3,
						fadeFrom = 0.55,
						pop = not reduced and index == 1,
					}
				)
			end
			if index == 1 then
				spawn()
			else
				task.delay((index - 1) * 0.07, spawn)
			end
		end
	end
	local cframe = feetCFrame(receipt)
	if cframe then
		local ok, VfxPlayer = pcall(function()
			return require(script.Parent.Parent.controllers.VfxPlayer)
		end)
		if ok then
			pcall(VfxPlayer.Play, "FB_Progress_LevelUpRing", cframe, { quality = Settings.Quality() })
		end
	end
	levelSound(receipt)
end

-- ── Entry ──────────────────────────────────────────────────────────────────────────────────────

local lastLevel

function Floaters.Present(receipt)
	ensureStreakLoop()
	local kind = receipt.kind
	if kind == "TrainingTick" then
		presentTraining(receipt)
	elseif kind == "KillReward" then
		presentReward(receipt)
		local count = tonumber(receipt.streak) or 0
		streak.hint = {
			at = os.clock(),
			count = count,
			bonus = tonumber(receipt.streakBonus) or 0,
			endsAt = tonumber(receipt.streakEndsAt),
		}
		streakStep()
	elseif kind == "Level" then
		lastLevel = { from = receipt.from, to = receipt.to, first = receipt.firstOfSession }
		presentLevel(receipt)
	end
end

function Floaters.DebugState()
	return {
		training = #WorldText.Live("Training"),
		reward = { cash = reward.cash, power = reward.power, alive = WorldText.Get("KillReward") ~= nil },
		streak = { count = streak.count, visible = streak.handle ~= nil and streak.handle:Alive() },
		lastLevel = lastLevel,
	}
end

return Floaters
