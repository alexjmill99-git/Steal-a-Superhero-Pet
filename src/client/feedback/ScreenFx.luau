--!nonstrict

-- Screen FX presenter (build/phases/15a §3, §4, §9; catalog W1, C6, H6).
--
--   W1 Teleport   white wash over the whole frame, HUD included (FeedbackWash, DisplayOrder 40,
--                 IgnoreGuiInset so it covers the inset too): 85% in ~0.12 s, hold 0.08 s, clear 0.3 s.
--                 Reduced effects: 50% peak. The receipt arrives just before the server PivotTo, so the
--                 rise starts on arrival and the peak lands on the teleport.
--   C6 Death      the reference has no full-screen flash, so this only clears any lingering wash.
--   H6 low HP     owner flag LowHpPulse (default off): rust screen-edge pulse below 25% HP on the
--                 FeedbackScreenFx layer (DisplayOrder 4). Off with reduced effects.
--
-- Presenter only: Present(receipt), DebugState(), Wash(peak, rise, hold, clear), Start().
-- The director loads a presenter on its first receipt, so the low-HP monitor starts then (or from
-- an explicit ScreenFx.Start()).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local feedback = script.Parent
local Flags = require(feedback:WaitForChild("Flags"))
local Settings = require(feedback:WaitForChild("Settings"))

local player = Players.LocalPlayer

local ScreenFx = {}

local WASH_PEAK = 0.85
local WASH_PEAK_REDUCED = 0.5
local WASH_RISE, WASH_HOLD, WASH_CLEAR = 0.12, 0.08, 0.3
local LOW_HP_RATIO = 0.25
local PULSE_PERIOD = 1.1 -- seconds per low-HP pulse

local washGui, washFrame
local washToken = 0
local washState = { active = false, peak = 0 }

local fxGui, edge -- low-HP pulse
local started = false
local lowHpOn = false
local pulseConnection
local lastRatio = 1

local function newGui(name, order)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.DisplayOrder = order
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function ensureWash()
	if washGui and washGui.Parent then
		return washFrame
	end
	washGui = newGui("FeedbackWash", Contract.Layers.FeedbackWash)
	-- Covers the full frame, including the top inset, so the HUD is washed too (W1).
	washGui.IgnoreGuiInset = true
	washFrame = Instance.new("Frame")
	washFrame.Name = "Wash"
	washFrame.BackgroundColor3 = Color3.new(1, 1, 1)
	washFrame.BackgroundTransparency = 1
	washFrame.BorderSizePixel = 0
	washFrame.Size = UDim2.fromScale(1, 1)
	washFrame.Active = false
	washFrame.Visible = false
	washFrame.Parent = washGui
	return washFrame
end

-- peak 0..1 opacity. Rise, hold and clear in seconds. A newer wash replaces an older one.
-- os.clock() time the current wash finishes clearing (0 when none). Flights waits on it so bank
-- arrivals play after the whiteout, as at Fresh 21:52.6–21:53.3.
local washEndsAt = 0
function ScreenFx.WashEndsAt(): number
	return washEndsAt
end

function ScreenFx.Wash(peak: number, rise: number?, hold: number?, clear: number?)
	local frame = ensureWash()
	rise, hold, clear = rise or WASH_RISE, hold or WASH_HOLD, clear or WASH_CLEAR
	washEndsAt = os.clock() + rise + hold + clear
	washToken += 1
	local token = washToken
	washState.active, washState.peak = true, peak
	frame.Visible = true
	frame.BackgroundTransparency = 1
	local up = TweenService:Create(
		frame,
		TweenInfo.new(rise, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 - peak }
	)
	up:Play()
	task.delay(rise + hold, function()
		if token ~= washToken then
			return
		end
		local down = TweenService:Create(
			frame,
			TweenInfo.new(clear, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 1 }
		)
		down:Play()
		task.delay(clear, function()
			if token == washToken then
				frame.Visible = false
				washState.active = false
			end
		end)
	end)
end

local function clearWash()
	if washFrame and washFrame.Parent then
		washToken += 1
		washFrame.Visible = false
		washFrame.BackgroundTransparency = 1
	end
	washState.active = false
end

-- ── H6 low-HP edge pulse (flag LowHpPulse, off with reduced effects) ───────────────────────────────

local function ensureEdge()
	if fxGui and fxGui.Parent then
		return edge
	end
	fxGui = newGui("FeedbackScreenFx", Contract.Layers.FeedbackScreenFx)
	fxGui.IgnoreGuiInset = true
	edge = Instance.new("Frame")
	edge.Name = "LowHpEdge"
	edge.BackgroundTransparency = 1
	edge.BorderSizePixel = 0
	edge.Size = UDim2.fromScale(1, 1)
	edge.Visible = false
	edge.Parent = fxGui
	-- Four edge bands fading inward; they never cover the middle of the frame.
	local rust = Contract.Colors.Rust:Lerp(Color3.new(1, 0.2, 0.2), 0.25)
	for _, side in { "Top", "Bottom", "Left", "Right" } do
		local band = Instance.new("Frame")
		band.Name = side
		band.BorderSizePixel = 0
		band.BackgroundColor3 = rust
		band.BackgroundTransparency = 0
		local horizontal = side == "Top" or side == "Bottom"
		band.Size = if horizontal then UDim2.fromScale(1, 0.16) else UDim2.fromScale(0.1, 1)
		band.AnchorPoint = Vector2.new(if side == "Right" then 1 else 0, if side == "Bottom" then 1 else 0)
		band.Position = UDim2.fromScale(if side == "Right" then 1 else 0, if side == "Bottom" then 1 else 0)
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(0.35, 1)
		gradient.Rotation = if side == "Top"
			then 90
			elseif side == "Bottom" then 270
			elseif side == "Left" then 0
			else 180
		gradient.Parent = band
		band.Parent = edge
	end
	return edge
end

local function lowHpActive(): boolean
	return Flags.Get("LowHpPulse") and not Settings.Reduced()
end

local function setPulse(on: boolean)
	if on == lowHpOn then
		return
	end
	lowHpOn = on
	if on then
		local frame = ensureEdge()
		frame.Visible = true
		pulseConnection = RunService.RenderStepped:Connect(function()
			local phase = (os.clock() % PULSE_PERIOD) / PULSE_PERIOD
			local pulse = 0.5 - 0.5 * math.cos(phase * math.pi * 2)
			for _, band in frame:GetChildren() do
				band.BackgroundTransparency = 0.45 + 0.4 * (1 - pulse)
			end
		end)
	else
		if pulseConnection then
			pulseConnection:Disconnect()
			pulseConnection = nil
		end
		if edge and edge.Parent then
			edge.Visible = false
		end
	end
end

local function refreshPulse()
	setPulse(lowHpActive() and lastRatio > 0 and lastRatio < LOW_HP_RATIO)
end

local function watchCharacter(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local function update()
		lastRatio = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
		refreshPulse()
	end
	humanoid.HealthChanged:Connect(update)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update)
	update()
end

function ScreenFx.Start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	Flags.Changed:Connect(refreshPulse)
	Settings.Changed:Connect(refreshPulse)
end

-- ── Presenter ──────────────────────────────────────────────────────────────────────────────────────

function ScreenFx.Present(receipt)
	ScreenFx.Start()
	if receipt.kind == "Teleport" then
		ScreenFx.Wash(if Settings.Reduced() then WASH_PEAK_REDUCED else WASH_PEAK, WASH_RISE, WASH_HOLD, WASH_CLEAR)
	elseif receipt.kind == "Death" then
		-- C6: no full-screen flash in the reference; make sure nothing lingers over the respawn.
		clearWash()
	elseif receipt.kind == "Reborn" and Flags.Get("RebirthBurst") then
		-- W6: hard cut by default; with the owner flag, a ~0.2 s white wash.
		ScreenFx.Wash(if Settings.Reduced() then WASH_PEAK_REDUCED else WASH_PEAK, 0.06, 0.04, 0.1)
	end
end

function ScreenFx.DebugState()
	return {
		wash = {
			active = washState.active,
			peak = washState.peak,
			displayOrder = washGui and washGui.DisplayOrder,
			ignoreGuiInset = washGui and washGui.IgnoreGuiInset,
			transparency = washFrame and washFrame.BackgroundTransparency,
		},
		lowHp = {
			flag = Flags.Get("LowHpPulse"),
			reduced = Settings.Reduced(),
			ratio = lastRatio,
			pulsing = lowHpOn,
			displayOrder = fxGui and fxGui.DisplayOrder,
		},
	}
end

return ScreenFx
