--!nonstrict

-- Toast presenter: T1 information, T2 refusal, T3 milestone, T5 hint, T7 zone title, L5 capacity
-- warning text, P12 removed-for-combat text, C6 death text (build/phases/15a §3, catalog T-rows).
--
-- API
--   Toasts.Present(receipt)           FeedbackDirector entry: Notice, ZoneEntered, GateOpened, Death.
--   Toasts.Push(tone, text, opts?)    tone "info" | "error" | "milestone" | "warning" | "hint".
--                                     opts { code?, hold?, count?, accent?: "power", tag?, key?, watch? }.
--                                     Callable from HUD and pet panels for local refusals.
--   Toasts.Zone(title, zoneKey?)      T7 region title, typed in at ~25 characters per second.
--   Toasts.DebugState()               live lines, lane mode, metrics, zone title state.
--
-- Presentation only: nothing here calls a remote that grants. The server has already applied the
-- result a receipt describes.
--
-- Modes (Flags "ToastLanes"):
--   off (reference): one stack just under the HP bar. Information, milestone, warning and hint lines
--     overprint at the same spot (and the objective pill below); every repeated refusal adds a line
--     about 3 % of viewport height lower, up to three; a second milestone sits one line below.
--   on (authored): three lanes in fixed order milestone -> information/error/warning -> hint, three
--     lines per lane at most, in a band under the objective card. An identical repeated refusal
--     refreshes the top line with "x2", "x3"...
--
-- Open: T5 hint has no data source yet. TODO: a server value for "copies left to the next evolve"
-- (species, copies owned, copies needed for the next level). Until then nothing calls
-- Toasts.Push("hint", ...). Zone stinger audio (T7) has no asset and stays silent.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)
local Sound = require(script.Parent.Sound)

local Toasts = {}

local COLORS = Contract.Colors
local FONT = Enum.Font.GothamBlack -- HudKit display face
local FADE_IN = 0.2
local FADE_OUT = 0.3
local MOVE_RATE = 14 -- exponential smoothing of lane layout moves
local HOLD = { info = 2, error = 1.75, milestone = 2.2, warning = 3.5, hint = 4 }
local TONE_COLOR = {
	info = COLORS.Info,
	error = COLORS.Error,
	milestone = COLORS.Milestone,
	warning = COLORS.Warning,
	hint = COLORS.Brass,
}
local ACCENT_COLOR = { power = COLORS.Power } -- second, rarer milestone
local STROKE_COLOR = { hint = COLORS.Navy } -- brass hint reads on a dark stroke
local STACK_MAX = { error = 3, milestone = 2 } -- reference mode: lines that stack downward
local LANE_OF = { milestone = 1, info = 2, error = 2, warning = 2, hint = 3 }
local LANE_MAX = 3
local LINE_CAP = 6 -- reference mode total
local SKIP_CODES = { OpenYardPack = true, OpenGuardianPack = true, StopTraining = true }
local TYPE_RATE = 25 -- zone title characters per second
local ZONE_HOLD = 2.5
local ZONE_FADE = 0.5
local ZONE_Y = 0.3 -- of viewport height

-- One hue per zone, from the token set (not the reference's biome colours).
local ZONE_COLORS = {
	CalibrationYard = Color3.fromHex("F6E7C7"),
	RelayGrove = Color3.fromHex("55D578"),
	SunwellBasin = Color3.fromHex("F5AB37"),
	RimeArray = Color3.fromHex("B6E7E4"),
	CinderWorks = Color3.fromHex("EA596F"),
	ReclaimYard = Color3.fromHex("D98A66"),
	ConductorTerrace = Color3.fromHex("A470ED"),
	BulwarkSpan = Color3.fromHex("31CBCA"),
	MeridianReach = Color3.fromHex("50AEEC"),
	SealSpire = Color3.fromHex("90F1CF"),
}

local gui, root, canvas, uiScale
local lines = {} -- { label, stroke, tone, lane, text, key, count, born, hold, y, targetY, watch, tag }
local zone = nil -- { label, stroke, band, text, color, start, total, pop }
local driver = nil
local metrics = { w = 1280, h = 720, scale = 1, compact = false }
local trainingGrace = 1

local function reduced()
	return Settings.Reduced()
end

local function laneMode()
	return Flags.Get("ToastLanes")
end

-- Same formulas as HudApp so a toast keeps its place under the HP bar at the HUD's apparent size.
local function measure()
	if not root then
		return
	end
	local bounds = root.AbsoluteSize
	if bounds.X < 1 or bounds.Y < 1 then
		return
	end
	local compact = bounds.X < 700 or (bounds.Y < 560 and (UserInputService.TouchEnabled or bounds.X < 950))
	local scale = if compact then math.clamp(bounds.X / 640, 0.82, 1) else math.clamp(bounds.Y / 720, 0.67, 2.8)
	metrics.compact = compact
	metrics.scale = scale
	metrics.w, metrics.h = bounds.X / scale, bounds.Y / scale
	if uiScale.Scale ~= scale then
		uiScale.Scale = scale
	end
	canvas.Size = UDim2.fromOffset(metrics.w, metrics.h)
end

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "FeedbackToasts"
	gui.DisplayOrder = Contract.Layers.FeedbackToasts
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Active = false
	root.Parent = gui
	canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.Active = false
	canvas.Parent = root
	uiScale = Instance.new("UIScale")
	uiScale.Parent = canvas
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	measure()
end

local function textSize()
	-- Measured on Fresh 16:31 and 24:27.8: cap height ≈ 3.7–4.2 % of picture height.
	return math.clamp(math.floor(metrics.h * 0.055), 22, 60)
end

local function pitch()
	return metrics.h * 0.056 -- repeat lines step ≈ 5.6 % of picture height (Fresh 24:27.8)
end

-- Top of the first toast line, in HUD units. Reference: just under the HP bar. Lanes: below the
-- objective card (HudGroups.top: HP 22/34, gap 13, objective 32/47, gap 8).
local function baseY()
	if metrics.compact then
		return if laneMode() then 81 else 41
	end
	return if laneMode() then 115 else 60
end

local function lineWidth()
	-- Reference lines run to ~42 % of the frame at 4 % cap height; leave room for long notices.
	return metrics.w * 0.94
end

local function makeLabel(name, size, tone, accent)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextSize = size
	label.TextWrapped = false -- one line per toast, never a hidden wrapped tail
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextColor3 = ACCENT_COLOR[accent] or TONE_COLOR[tone] or COLORS.Info
	label.Active = false
	local stroke = Instance.new("UIStroke")
	stroke.Color = STROKE_COLOR[tone] or COLORS.Ink
	stroke.Thickness = math.max(2.5, size * 0.17)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	return label, stroke
end

local function setAlpha(line, alpha)
	local t = 1 - alpha
	line.label.TextTransparency = t
	line.stroke.Transparency = t
	if line.tag then
		line.tag.BackgroundTransparency = 0.1 + 0.9 * t
		line.tag.TextTransparency = t
		line.tagStroke.Transparency = t
	end
end

local function removeLine(line)
	local index = table.find(lines, line)
	if index then
		table.remove(lines, index)
	end
	line.label:Destroy()
end

-- Target y of every live line for the current mode. Reference lines pin to the stack; lanes
-- pack milestone, main, hint top to bottom by their real line counts.
local function layout()
	local pitchY = pitch()
	local y0 = baseY()
	if laneMode() then
		local cursor = { y0, y0, y0 }
		local counts = { 0, 0, 0 }
		for _, line in lines do
			counts[line.lane] += 1
		end
		cursor[2] = y0 + counts[1] * pitchY
		cursor[3] = cursor[2] + counts[2] * pitchY
		local used = { 0, 0, 0 }
		for _, line in lines do
			line.targetY = cursor[line.lane] + used[line.lane] * pitchY
			used[line.lane] += 1
		end
	else
		local slot = {}
		for _, line in lines do
			if STACK_MAX[line.tone] then
				slot[line.tone] = (slot[line.tone] or 0) + 1
				line.targetY = y0 + (slot[line.tone] - 1) * pitchY
			else
				line.targetY = y0
			end
		end
	end
end

local function placeTag(line)
	if not line.tag then
		return
	end
	local width = line.label.TextBounds.X
	line.tag.Position = UDim2.new(0.5, width / 2 + 8, 0, line.label.AbsoluteSize.Y / metrics.scale * 0.5)
end

local function stepZone(now)
	if not zone then
		return
	end
	local age = now - zone.start
	local typed = math.min(zone.total, math.floor(age * TYPE_RATE) + 1)
	zone.label.MaxVisibleGraphemes = typed
	local doneAt = zone.total / TYPE_RATE
	local fadeStart = doneAt + ZONE_HOLD
	local alpha = math.clamp(age / FADE_IN, 0, 1)
	if age > fadeStart then
		alpha = 1 - math.clamp((age - fadeStart) / ZONE_FADE, 0, 1)
	end
	zone.label.TextTransparency = 1 - alpha
	zone.stroke.Transparency = 1 - alpha
	zone.band.BackgroundTransparency = 1 - 0.55 * alpha
	if zone.pop then
		local p = math.clamp(age / 0.18, 0, 1)
		zone.pop.Scale = 1.12 - 0.12 * p
	end
	if age > fadeStart + ZONE_FADE then
		zone.band:Destroy()
		zone = nil
	end
end

local function step(dt)
	local now = os.clock()
	measure()
	local player = Players.LocalPlayer
	for i = #lines, 1, -1 do
		local line = lines[i]
		local age = now - line.born
		if line.watch and age > trainingGrace and line.hold == math.huge and not player:GetAttribute(line.watch) then
			line.hold = math.max(0, age - FADE_IN)
		end
		local alpha = math.clamp(age / FADE_IN, 0, 1)
		local outAt = FADE_IN + line.hold
		if age > outAt then
			alpha = 1 - math.clamp((age - outAt) / FADE_OUT, 0, 1)
		end
		if age > outAt + FADE_OUT then
			removeLine(line)
		else
			setAlpha(line, alpha)
		end
	end
	layout()
	local follow = 1 - math.exp(-MOVE_RATE * dt)
	for _, line in lines do
		line.y += (line.targetY - line.y) * follow
		line.label.Position = UDim2.fromOffset(metrics.w / 2, line.y)
		line.label.Size = UDim2.fromOffset(lineWidth(), textSize() + 6)
		line.label.TextSize = textSize()
		placeTag(line)
	end
	stepZone(now)
	if #lines == 0 and not zone and driver then
		driver:Disconnect()
		driver = nil
	end
end

local function wake()
	ensureGui()
	if not driver then
		driver = RunService.RenderStepped:Connect(step)
	end
end

local function laneCount(lane)
	local n = 0
	for _, line in lines do
		if line.lane == lane then
			n += 1
		end
	end
	return n
end

local function dropOldest(predicate)
	for _, line in lines do
		if predicate(line) then
			removeLine(line)
			return
		end
	end
end

function Toasts.Push(tone, text, opts)
	if type(text) ~= "string" or text == "" then
		return
	end
	tone = if TONE_COLOR[tone] then tone else "info"
	opts = opts or {}
	wake()
	measure()
	local lanes = laneMode()
	local lane = LANE_OF[tone]
	local key = opts.key or (tone .. "|" .. text)

	if tone == "error" and Flags.Get("ErrorBlip") then
		Sound.Play("ErrorBlip")
	end

	-- A keyed line (the training line) is replaced in place.
	if opts.key then
		for _, line in lines do
			if line.key == key then
				line.born = os.clock()
				line.hold = opts.hold or HOLD[tone]
				if opts.watch then
					line.hold = math.huge
				end
				if line.text ~= text then
					line.text = text
					line.label.Text = text
				end
				return
			end
		end
	end

	-- Lanes: an identical refusal refreshes its line with a count.
	if lanes and tone == "error" then
		for _, line in lines do
			if line.key == key and line.lane == lane then
				line.count += 1
				line.born = os.clock()
				line.hold = opts.hold or HOLD[tone]
				line.label.Text = ("%s \u{00D7}%d"):format(line.text, line.count)
				return
			end
		end
	end

	-- Make room: three lines per lane, or the reference stack caps.
	if lanes then
		while laneCount(lane) >= LANE_MAX do
			dropOldest(function(line)
				return line.lane == lane
			end)
		end
	else
		local cap = STACK_MAX[tone]
		if cap then
			while #lines > 0 do
				local same = 0
				for _, line in lines do
					if line.tone == tone then
						same += 1
					end
				end
				if same < cap then
					break
				end
				dropOldest(function(line)
					return line.tone == tone
				end)
			end
		end
		while #lines >= LINE_CAP do
			table.remove(lines, 1).label:Destroy()
		end
	end

	local label, stroke = makeLabel("Toast_" .. tone, textSize(), tone, opts.accent)
	label.Text = if (opts.count or 1) > 1 then ("%s \u{00D7}%d"):format(text, opts.count) else text
	label.Size = UDim2.fromOffset(lineWidth(), textSize() + 6)
	label.TextTransparency = 1
	stroke.Transparency = 1
	label.Parent = canvas
	local line = {
		label = label,
		stroke = stroke,
		tone = tone,
		lane = lane,
		text = text,
		key = key,
		count = opts.count or 1,
		born = os.clock(),
		hold = if opts.watch then math.huge else (opts.hold or HOLD[tone]),
		watch = opts.watch,
		code = opts.code,
		y = baseY(),
		targetY = baseY(),
	}
	if opts.tag then
		local tag = Instance.new("TextLabel")
		tag.Name = "Tag"
		tag.AnchorPoint = Vector2.new(0, 0.5)
		tag.Size = UDim2.fromOffset(46, 18)
		tag.BackgroundColor3 = COLORS.Rust
		tag.BackgroundTransparency = 1
		tag.Font = FONT
		tag.Text = opts.tag
		tag.TextSize = 12
		tag.TextColor3 = COLORS.Info
		tag.TextTransparency = 1
		tag.Active = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = tag
		local tagStroke = Instance.new("UIStroke")
		tagStroke.Color = COLORS.Ink
		tagStroke.Thickness = 1.5
		tagStroke.Transparency = 1
		tagStroke.Parent = tag
		tag.Parent = label
		line.tag, line.tagStroke = tag, tagStroke
	end
	table.insert(lines, line)
	-- A new line starts at its slot so it does not slide in from the stack head.
	layout()
	line.y = line.targetY
	label.Position = UDim2.fromOffset(metrics.w / 2, line.y)
end

function Toasts.Zone(title, zoneKey)
	if type(title) ~= "string" or title == "" then
		return
	end
	-- T7 titles read over the world while walking; never band across an open HUD panel.
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("ExpeditionHUD")
	local overlay = hud and hud:FindFirstChild("Overlay", true)
	if overlay and overlay:FindFirstChildWhichIsA("GuiObject") then
		return
	end
	wake()
	measure()
	if zone then
		zone.band:Destroy()
		zone = nil
	end
	local size = math.clamp(math.floor(metrics.h * 0.075), 28, 64)
	local band = Instance.new("Frame")
	band.Name = "ZoneTitle"
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromOffset(metrics.w / 2, metrics.h * ZONE_Y)
	band.Size = UDim2.fromOffset(metrics.w, size * 1.7)
	band.BackgroundColor3 = COLORS.Navy
	band.BackgroundTransparency = 1
	band.BorderSizePixel = 0
	band.Active = false
	local fade = Instance.new("UIGradient") -- soft edges left and right
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0),
		NumberSequenceKeypoint.new(0.75, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = band
	local label, stroke = makeLabel("Title", size, "info")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = false
	label.TextColor3 = ZONE_COLORS[zoneKey] or COLORS.Info
	label.Text = title
	label.MaxVisibleGraphemes = 1
	label.TextTransparency = 1
	stroke.Thickness = math.max(4, size * 0.12)
	stroke.Transparency = 1
	label.Parent = band
	local pop
	if not reduced() then
		pop = Instance.new("UIScale")
		pop.Scale = 1.12
		pop.Parent = label
	end
	band.Parent = canvas
	zone = {
		label = label,
		stroke = stroke,
		band = band,
		start = os.clock(),
		total = utf8.len(title) or #title,
		pop = pop,
		text = title,
		key = zoneKey,
	}
	Sound.Play("ZoneStinger") -- no asset yet: silent (Open)
end

local function zoneTitle(zoneKey)
	local z = zoneKey and Roster.ZoneByKey[zoneKey]
	return z and z.title or nil
end

local function onNotice(receipt)
	local code, tone, text = receipt.code, receipt.tone, receipt.text
	if type(text) ~= "string" or text == "" then
		return
	end
	if code == "StartTraining" and tone ~= "error" then
		-- W3: the reference shows a held line while lifting; ours holds until BatTraining clears.
		Toasts.Push(
			"info",
			"Auto-training! Step off the deck to stop",
			{ key = "training", watch = "BatTraining", code = code }
		)
		return
	end
	if SKIP_CODES[code] and tone ~= "error" then
		return
	end
	Toasts.Push(tone, text, { code = code })
end

local function onGate(receipt)
	-- zoneKey is the cleared court; the gate leads to the next zone in Roster order.
	local nextKey
	for index, def in Roster.Zones do
		if def.key == receipt.zoneKey then
			local after = Roster.Zones[index + 1]
			nextKey = after and after.key
			break
		end
	end
	local title = zoneTitle(nextKey)
	local text = if title then ("The way to %s is open!"):format(title) else "The way forward is open!"
	Toasts.Push("milestone", text, { code = "GateOpened" })
	Sound.Play("GateOpen", { origin = receipt.origin })
end

local function onDeath(receipt)
	local lost = receipt.lost
	if type(lost) ~= "number" or lost <= 0 then
		return
	end
	local text = if lost == 1 then "You fell and lost 1 pack!" else ("You fell and lost %d packs!"):format(lost)
	Toasts.Push("error", text, { code = "Death", tag = "LOST", hold = 2.5 })
end

-- F6 upgrade rank lines. Held purchases arrive every 0.15-0.25 s: the first three lines each get a
-- slot, then the last slot is refreshed in place (the reference cascade). A pause restarts the run.
local UPGRADE_NAMES = {
	station = "Station Power",
	cash = "Cash Multiplier",
	health = "Max Health",
	carry = "Carry Capacity",
	crit = "Crit Chance",
	cooldown = "Cooldown Speed",
	streak = "Streak Bonus",
}
local UPGRADE_SLOTS = 3
local UPGRADE_RESET = 1.0
local upgradeRun = { n = 0, last = -math.huge }

local function onUpgraded(receipt)
	local rank = receipt.toRank
	if type(rank) ~= "number" then
		return
	end
	local clock = os.clock()
	if clock - upgradeRun.last > UPGRADE_RESET then
		upgradeRun.n = 0
	end
	upgradeRun.last = clock
	upgradeRun.n += 1
	local name = UPGRADE_NAMES[receipt.key] or tostring(receipt.key or "Upgrade")
	local slot = math.min(upgradeRun.n, UPGRADE_SLOTS)
	Toasts.Push("info", ("%s rank %d"):format(name, rank), { key = "upgrade" .. slot, code = "Upgraded" })
end

local progressionModule
local function gearName(slot, id)
	if type(id) ~= "string" then
		return "Gear"
	end
	if progressionModule == nil then
		local ok, module = pcall(function()
			return require(ReplicatedStorage.Shared.Progression)
		end)
		progressionModule = if ok and type(module) == "table" then module else false
	end
	if progressionModule then
		local byId = if slot == "Aura" then progressionModule.AuraById else progressionModule.TrailById
		local row = byId and byId[id]
		if row and row.name then
			return row.name
		end
	end
	return id
end

local function onGearChanged(receipt)
	if receipt.unlocked ~= true then
		return
	end
	local slot = receipt.slot
	Toasts.Push("milestone", ("%s unlocked!"):format(gearName(slot, receipt.item)), { code = "GearChanged", hold = 4 })
	if slot == "Aura" then
		Sound.Play("AuraUnlock")
	elseif slot == "Trail" then
		Sound.Play("TrailUnlock")
	end
end

local function compact(value)
	if type(value) ~= "number" then
		return "?"
	end
	if value == math.floor(value) then
		return tostring(value)
	end
	return (("%.2f"):format(value):gsub("0+$", ""):gsub("%.$", ""))
end

local function onReborn(receipt)
	-- W6: the reference is a hard cut with no banner. The line is behind the RebirthBurst owner flag.
	if not Flags.Get("RebirthBurst") then
		return
	end
	local text = ("Rebirth %s \u{00B7} Cash & Power x%s"):format(compact(receipt.count), compact(receipt.multiplier))
	Toasts.Push("milestone", text, { code = "Reborn" })
end

function Toasts.Present(receipt)
	local kind = receipt.kind
	if kind == "Upgraded" then
		onUpgraded(receipt)
	elseif kind == "GearChanged" then
		onGearChanged(receipt)
	elseif kind == "Reborn" then
		onReborn(receipt)
	elseif kind == "Notice" then
		onNotice(receipt)
	elseif kind == "ZoneEntered" then
		Toasts.Zone(receipt.title or zoneTitle(receipt.zoneKey), receipt.zoneKey)
	elseif kind == "GateOpened" then
		onGate(receipt)
	elseif kind == "Death" then
		onDeath(receipt)
	end
end

function Toasts.DebugState()
	local live = {}
	for _, line in lines do
		table.insert(live, {
			tone = line.tone,
			lane = line.lane,
			text = line.label.Text,
			count = line.count,
			age = os.clock() - line.born,
			y = line.targetY,
		})
	end
	return {
		lanes = laneMode(),
		lines = live,
		metrics = table.clone(metrics),
		zone = zone and { text = zone.text, key = zone.key, age = os.clock() - zone.start } or nil,
		reduced = reduced(),
	}
end

return Toasts
