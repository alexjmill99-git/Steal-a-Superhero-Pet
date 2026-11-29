--!nonstrict

-- Feedback store (build/phases/15a §7): a signal hub the HUD subscribes to, plus counter
-- settlement so HUD numbers always land on the server's latest value.
--
-- Counters: Cash, Power, XP, Level, read from LocalPlayer BatCash, BatPower, BatXP and
-- BatPlayerLevel. Each keeps `target` (latest server value), `held` (granted value still
-- travelling as loot) and `shown`. The HUD shows `shown`, which tweens over 0.25 s toward
-- target − held. A Hold auto-clears 2.0 s after it is placed at most. A decrease snaps.
-- Pen income (BatCash rising without a receipt) simply rolls: no punch, no flight.
--
-- Channels (Store.On(channel, fn)):
--   counter (name, shown, target)  every frame a shown value moves
--   punch   (name, amount)         each Release step: punch the label 6 % over 0.1 s
--   level   (receipt)              Level receipt
--   badge   (name, count, delta)   "Packs" after a Banked receipt
--   flight  (...)                  free-form, for Flights/HUD handshakes
--   banner  (...)                  free-form, boss intro and similar
--   hp      (health, maxHealth)    local avatar Humanoid health

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Flags = require(script.Parent.Flags)
local Sound = require(script.Parent.Sound)

local Store = {}

local REBIRTH_COUNTDOWN = 0.4 -- W6 burst: Power counts down to the reset value instead of snapping
local REBIRTH_ACCENT_DELAY = 0.35 -- W6: the reference has an accent this long after the receipt

Store.Channels = table.freeze({ "counter", "punch", "level", "badge", "flight", "banner", "hp" })
Store.Tween = 0.25
Store.HoldMax = 2.0
Store.Punch = table.freeze({ scale = 0.06, duration = 0.1 })

local ATTRIBUTES = { Cash = "BatCash", Power = "BatPower", XP = "BatXP", Level = "BatPlayerLevel" }

local listeners = {} -- [channel] = { fn }
local counters = {} -- [name] = { target, shown, from, goal, t0, held = { { amount, deadline } } }
local started = false

-- ── Signals ────────────────────────────────────────────────────────────────────────────────────

-- Returns a connection with :Disconnect().
function Store.On(channel: string, fn: (...any) -> ())
	local list = listeners[channel]
	if not list then
		list = {}
		listeners[channel] = list
	end
	table.insert(list, fn)
	local connection = { Connected = true }
	function connection.Disconnect()
		connection.Connected = false
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
	return connection
end

function Store.Fire(channel: string, ...)
	local list = listeners[channel]
	if not list then
		return
	end
	for _, fn in table.clone(list) do
		local ok, err = pcall(fn, ...)
		if not ok then
			warn(("[Feedback.Store] %s listener failed: %s"):format(channel, tostring(err)))
		end
	end
end

-- ── Counters ───────────────────────────────────────────────────────────────────────────────────

local function counter(name: string)
	local c = counters[name]
	if not c then
		local attribute = ATTRIBUTES[name]
		local value = attribute and Players.LocalPlayer:GetAttribute(attribute)
		value = if type(value) == "number" then value else 0
		c = { target = value, shown = value, from = value, goal = value, t0 = 0, held = {} }
		counters[name] = c
	end
	return c
end

local function heldTotal(c, clock: number): number
	local total = 0
	for index = #c.held, 1, -1 do
		local hold = c.held[index]
		if hold.deadline <= clock or hold.amount <= 0 then
			table.remove(c.held, index)
		else
			total += hold.amount
		end
	end
	return total
end

local function settle(name: string, c, clock: number)
	local goal = math.max(0, c.target - heldTotal(c, clock))
	if goal ~= c.goal then
		c.goal = goal
		if goal < c.shown and c.softUntil and clock <= c.softUntil then
			-- One-shot override (rebirth burst): this decrease counts down instead of snapping.
			c.softUntil = nil
			c.dur = REBIRTH_COUNTDOWN
			c.from = c.shown
			c.t0 = clock
		elseif goal < c.shown then
			-- Spends and newly placed holds snap; only rises tween.
			c.shown = goal
			c.from = goal
			Store.Fire("counter", name, c.shown, c.target)
		else
			c.from = c.shown
			c.t0 = clock
		end
	end
	if c.shown ~= c.goal then
		local alpha = math.clamp((clock - c.t0) / (c.dur or Store.Tween), 0, 1)
		local eased = 1 - (1 - alpha) ^ 3
		c.shown = if alpha >= 1 then c.goal else c.from + (c.goal - c.from) * eased
		if alpha >= 1 then
			c.dur = nil
		end
		Store.Fire("counter", name, c.shown, c.target)
	end
end

-- Latest server value. Attribute watchers call this; the HUD may feed fresher values too.
function Store.SetTarget(name: string, value: number)
	if type(value) ~= "number" or value ~= value then
		return
	end
	counter(name).target = value
	settle(name, counter(name), os.clock())
end

-- Hold `amount` back from the shown value while loot travels. deadline is an os.clock() time;
-- it defaults to and is capped at now + 2.0 s so the label always lands on the server value.
function Store.Hold(name: string, amount: number, deadline: number?)
	if type(amount) ~= "number" or amount <= 0 then
		return
	end
	local clock = os.clock()
	local limit = clock + Store.HoldMax
	local c = counter(name)
	table.insert(c.held, { amount = amount, deadline = math.min(deadline or limit, limit) })
	settle(name, c, clock)
end

-- Release part of the held value (oldest first), e.g. as each loot piece arrives. Punches.
function Store.Release(name: string, amount: number)
	if type(amount) ~= "number" or amount <= 0 then
		return
	end
	local c = counter(name)
	c.releases = (c.releases or 0) + 1
	local left = amount
	for _, hold in c.held do
		if left <= 0 then
			break
		end
		local take = math.min(hold.amount, left)
		hold.amount -= take
		left -= take
	end
	settle(name, c, os.clock())
	Store.Fire("punch", name, amount)
end

-- Drop every hold now (stream ended early).
function Store.ReleaseAll(name: string)
	local c = counter(name)
	c.releases = (c.releases or 0) + 1
	local total = heldTotal(c, os.clock())
	if total > 0 then
		table.clear(c.held)
		settle(name, c, os.clock())
		Store.Fire("punch", name, total)
	end
end

function Store.Shown(name: string): number
	return counter(name).shown
end

function Store.Target(name: string): number
	return counter(name).target
end

function Store.Held(name: string): number
	return heldTotal(counter(name), os.clock())
end

function Store.State()
	local result = {}
	for name, c in counters do
		result[name] = { target = c.target, shown = c.shown, held = heldTotal(c, os.clock()) }
	end
	return result
end

-- ── Presenter (routed by FeedbackDirector) ─────────────────────────────────────────────────────

function Store.Present(receipt)
	local kind = receipt.kind
	if kind == "KillReward" then
		-- The receipt may land a frame before the attributes; never let a hold dip the label.
		if type(receipt.cashTotal) == "number" then
			Store.SetTarget("Cash", math.max(counter("Cash").target, receipt.cashTotal))
		end
		if type(receipt.powerTotal) == "number" then
			Store.SetTarget("Power", math.max(counter("Power").target, receipt.powerTotal))
		end
		-- Loot releases these holds; without the presenter (or if it errors) they must not linger.
		if script.Parent:FindFirstChild("Loot") then
			Store.Hold("Cash", tonumber(receipt.cash) or 0)
			Store.Hold("Power", tonumber(receipt.power) or 0)
			local cash, power = counter("Cash"), counter("Power")
			local cashMark, powerMark = cash.releases or 0, power.releases or 0
			task.delay(0.6, function()
				if (cash.releases or 0) == cashMark then
					Store.ReleaseAll("Cash")
				end
				if (power.releases or 0) == powerMark then
					Store.ReleaseAll("Power")
				end
			end)
		end
	elseif kind == "Level" then
		Store.Fire("level", receipt)
	elseif kind == "Banked" then
		Store.Fire("badge", "Packs", tonumber(receipt.packCount) or 0, tonumber(receipt.count) or 0)
	elseif kind == "Reborn" then
		-- W6: hard cut by default (the reset value snaps in). With RebirthBurst, arm a one-shot
		-- 0.4 s countdown of Power for the reset that follows this receipt.
		if Flags.Get("RebirthBurst") then
			counter("Power").softUntil = os.clock() + 1.0
		end
		task.delay(REBIRTH_ACCENT_DELAY, function()
			Sound.Play("Rebirth")
		end)
	end
end

-- ── Wiring ─────────────────────────────────────────────────────────────────────────────────────

local function watchHumanoid(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	Store.Fire("hp", humanoid.Health, humanoid.MaxHealth)
	humanoid.HealthChanged:Connect(function(health)
		Store.Fire("hp", health, humanoid.MaxHealth)
	end)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		Store.Fire("hp", humanoid.Health, humanoid.MaxHealth)
	end)
end

function Store.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	for name, attribute in ATTRIBUTES do
		counter(name)
		player:GetAttributeChangedSignal(attribute):Connect(function()
			local value = player:GetAttribute(attribute)
			if type(value) == "number" then
				Store.SetTarget(name, value)
			end
		end)
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(watchHumanoid, character)
	end)
	if player.Character then
		task.spawn(watchHumanoid, player.Character)
	end
	-- RenderStepped keeps settling while menus are open: the stream always completes.
	RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		for name, c in counters do
			if c.shown ~= c.goal or #c.held > 0 then
				settle(name, c, clock)
			end
		end
	end)
end

return Store
