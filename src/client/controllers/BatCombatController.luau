local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Moves = require(ReplicatedStorage.Shared.BatMoves)
local Targeting = require(ReplicatedStorage.Shared.BatTargeting)
local AbilityKits = require(ReplicatedStorage.Shared.Pets.AbilityKits)
local Sound = require(script.Parent.Parent.feedback.Sound)
local player = Players.LocalPlayer
local changed = Instance.new("BindableEvent")
local predicted = Instance.new("BindableEvent")
local predictionCanceled = Instance.new("BindableEvent")
local targetChanged = Instance.new("BindableEvent")
-- Predicted fires (prediction) for a locally legal press: wind-up pose and anticipation only.
-- PredictionCanceled fires (sequence) when the server rejects it. Damage, enemy reactions and
-- impact layers always wait for CastResolved.
local Controller = {
	Changed = changed.Event,
	Predicted = predicted.Event,
	PredictionCanceled = predictionCanceled.Event,
	TargetChanged = targetChanged.Event,
}
local requestRemote, castFX
local sequence, menuOpen, held = 0, false, false
local heldInput
local focusedPrompts = {}
local deadlines = {}
local sharedLock = 0
local pendingBasic, lastBasicSend = nil, 0
local RETURN_PROMPT_TAG = "BatYardReturnPrompt"
-- Personal court state from EncounterRewards: chest/return prompts and their art follow the
-- player's ReturnZones; a forward-gate barrier opens locally for the zones in OpenGates.
local REWARD_ART_TAG = "EncounterRewardArt"
local GATE_BARRIER_TAG = "EncounterGateBarrier"
local artDefaults = setmetatable({}, { __mode = "k" })
local current -- { id, generation, model, hull }
local hitLag, hitStopUntil, hitStopRate = 0, 0, 1

local keyboard = {
	[Enum.KeyCode.E] = 2,
	[Enum.KeyCode.F] = 3,
	[Enum.KeyCode.R] = 4,
	[Enum.KeyCode.Q] = 5,
	[Enum.KeyCode.ButtonL1] = 2,
	[Enum.KeyCode.ButtonR1] = 3,
	[Enum.KeyCode.DPadLeft] = 4,
	[Enum.KeyCode.DPadRight] = 5,
}

local function liveRoot()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function enemyHull(model)
	if
		not model:IsDescendantOf(Workspace)
		or (model:GetAttribute("EnemyHP") or 0) <= 0
		or model:GetAttribute("EnemyDefeated")
	then
		return nil
	end
	local hull = model:FindFirstChild("EnemyQueryHull")
	return if hull and hull:IsA("BasePart") and hull.CanQuery then hull else nil
end

-- Live enemy model by EnemyId, for effects and the pet (any owner's cast).
function Controller.FindEnemy(id)
	if not id then
		return nil
	end
	for _, model in CollectionService:GetTagged(Targeting.TAG) do
		if model:GetAttribute("EnemyId") == id then
			return model, enemyHull(model)
		end
	end
	return nil
end

local function selectTarget()
	local root = liveRoot()
	local chosen
	if root and player:GetAttribute("BatOwned") then
		local candidates = {}
		for _, model in CollectionService:GetTagged(Targeting.TAG) do
			local hull = enemyHull(model)
			local id = model:GetAttribute("EnemyId")
			if hull and id and model:GetAttribute("EnemyZone") == player:GetAttribute("BatCombatZone") then
				table.insert(candidates, {
					id = id,
					generation = model:GetAttribute("EnemyGeneration") or 0,
					cframe = hull.CFrame,
					size = hull.Size,
					model = model,
					hull = hull,
				})
			end
		end
		local pet = Starters.Get(player:GetAttribute("BatKit"))
		chosen = Targeting.Select(root.Position, candidates, nil, pet.maxReach)
	end
	if
		(chosen and chosen.id) ~= (current and current.id)
		or (chosen and chosen.generation) ~= (current and current.generation)
	then
		current = chosen
		targetChanged:Fire(current)
		if RunService:IsStudio() then
			-- Studio-only probe for the target-flicker check (acceptance.md).
			player:SetAttribute("BatDebugTarget", current and current.id)
			player:SetAttribute("BatDebugTargetSwitches", (player:GetAttribute("BatDebugTargetSwitches") or 0) + 1)
		end
	else
		current = chosen
	end
end

-- The current auto-target: { id, generation, model, hull } or nil. No marker is drawn on it.
function Controller.GetTarget()
	return current
end

-- With a target the aim point is its hull centre; otherwise 100 studs along the avatar's
-- horizontal look. The cursor never affects attack direction on any input type.
local function aimPoint(move)
	local root = liveRoot()
	if not root then
		return nil
	end
	if current and current.hull and current.hull.Parent
		and Targeting.Distance(root.Position, current.hull.CFrame, current.hull.Size) <= move.distance then
		return current.hull.Position, current
	end
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	look = if look.Magnitude > 0.001 then look.Unit else -Vector3.zAxis
	return root.Position + look * 100
end

-- Owner-only hit-stop: the cast pose and active effect clock run at `rate` for `duration`,
-- then catch up. Movement and input are never paused.
function Controller.HitStop(duration, rate)
	if GuiService.ReducedMotionEnabled then
		return
	end
	if duration > 0 and os.clock() >= hitStopUntil then
		Sound.Play("HitStop")
	end
	hitStopUntil = math.max(hitStopUntil, os.clock() + duration)
	hitStopRate = rate
end

function Controller.GetHitLag()
	return hitLag
end

local function interactionConsumesSpecial()
	for prompt in focusedPrompts do
		if prompt.Parent and prompt.Enabled then
			return true
		end
	end
	return false
end

function Controller.GetDeadline(slot)
	return math.max(player:GetAttribute("BatCooldown" .. slot) or 0, deadlines[slot] or 0)
end

function Controller.GetSharedLock()
	return math.max(player:GetAttribute("BatSharedLock") or 0, sharedLock)
end

-- `hold` (optional): seconds the key was held before release, sent only for a migrated row with a `stretch` op
-- (S14 Stretch). Every other cast leaves it nil, so its request is unchanged.
function Controller.Cast(slot, hold)
	local pet = Starters.Get(player:GetAttribute("BatKit"))
	local move = pet.Moves[slot]
	local token = player:GetAttribute("BatCombatSession")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if
		not requestRemote
		or not move
		or not token
		or not humanoid
		or humanoid.Health <= 0
		or menuOpen
		or GuiService.MenuIsOpen
		or UserInputService:GetFocusedTextBox()
		or not player:GetAttribute("BatProfileReady")
		or not player:GetAttribute("BatOwned")
		or (slot == 2 and interactionConsumesSpecial())
	then
		return false
	end
	local aim, target = aimPoint(move)
	if not aim then
		return false
	end
	local now = Workspace:GetServerTimeNow()
	local legal = now >= Controller.GetDeadline(slot)
		and now >= Controller.GetSharedLock()
		and (player:GetAttribute("BatLevel") or 1) >= move.level
	sequence += 1
	if slot == 1 then
		pendingBasic = sequence
		lastBasicSend = os.clock()
	end
	requestRemote:FireServer({
		token = token,
		sequence = sequence,
		slot = slot,
		aim = aim,
		revision = player:GetAttribute("BatRevision") or 0,
		lifeGeneration = player:GetAttribute("BatLifeGeneration"),
		zoneGeneration = player:GetAttribute("BatZoneGeneration"),
		hold = hold,
	})
	if legal then
		predicted:Fire({
			sequence = sequence,
			token = player:GetAttribute("BatCombatSession"),
			ownerId = player.UserId,
			slot = slot,
			action = move.id,
			solo = true,
			actor = "Player",
			acceptedAt = now,
			releaseAt = now + move.delay,
			aim = aim,
			targetId = target and target.id,
			targetGeneration = target and target.generation,
			origin = liveRoot().Position,
			seed = sequence,
			predicted = true,
		})
		-- Locally reserve the lock so a second press in the same frame does not predict twice.
		sharedLock = math.max(sharedLock, now + 0.22)
	end
	return true
end

-- Hold-to-stretch (S14 Stretch, batch 2; owner decision pending). A manual E/F/R/Q whose migrated kit row carries a
-- `stretch` op with from = "hold" starts a hold on press instead of casting, when the press would be legal now. It
-- casts on release, or when the op's `hold` seconds run out, with `hold` = seconds held; the server clamps it. Losing
-- focus or the character releases at once; a menu opening cancels. While a hold runs the local player carries the
-- attribute StretchHold = "<slot>:<server start time>" so the species module can draw the stretch. Rows without the op
-- cast on press exactly as before.
local holds = {} -- [slot] = { input, started (os.clock), cap }

local function manualKitId()
	if RunService:IsStudio() then
		local fixture = player:GetAttribute("AbilityFixtureKit")
		if type(fixture) == "string" and fixture ~= "" then
			return fixture
		end
	end
	return player:GetAttribute("BatKit")
end

local function stretchCap(slot)
	if slot == 1 or not AbilityKits.Enabled() then
		return nil
	end
	local ok, kit = pcall(AbilityKits.Get, manualKitId())
	local row = ok and kit and AbilityKits.Row(kit, slot)
	for _, op in (row and row.hookOps) or {} do
		if op.op == "stretch" and op.from ~= "target" then
			return math.max(0.05, tonumber(op.hold) or 1)
		end
	end
	return nil
end

local function publishHold()
	local slot, record = next(holds)
	player:SetAttribute("StretchHold", if record then string.format("%d:%.3f", slot, record.serverStart) else nil)
end

local function beginHold(slot, input)
	if holds[slot] then
		return true
	end
	local cap = stretchCap(slot)
	if not cap then
		return false
	end
	local now = Workspace:GetServerTimeNow()
	if now < Controller.GetDeadline(slot) or now < Controller.GetSharedLock() then
		return false -- not castable yet: press behaves as before (the server answers)
	end
	holds[slot] = { input = input, started = os.clock(), serverStart = now, cap = cap }
	publishHold()
	return true
end

local function releaseHold(slot, send)
	local record = holds[slot]
	if not record then
		return
	end
	holds[slot] = nil
	publishHold()
	if send then
		Controller.Cast(slot, math.clamp(os.clock() - record.started, 0, record.cap))
	end
end

local function releaseHolds(send)
	for slot in table.clone(holds) do
		releaseHold(slot, send)
	end
end

local function clearHeld()
	held = false
	heldInput = nil
end

function Controller.SetBasicHeld(value, sourceInput)
	if not value then
		if sourceInput == nil or sourceInput == heldInput then
			clearHeld()
		end
	elseif not held and Controller.Cast(1) then
		held = true
		heldInput = sourceInput
	end
end

function Controller.SetMenuOpen(value)
	menuOpen = value == true
	if menuOpen then
		clearHeld()
		releaseHolds(false)
	end
end

local function isBasicInput(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
end

local function listed(attribute, zone)
	local list = player:GetAttribute(attribute)
	return type(list) == "string"
		and type(zone) == "string"
		and string.find("," .. list .. ",", "," .. zone .. ",", 1, true) ~= nil
end

local portalWatch = setmetatable({}, { __mode = "k" }) -- [prompt] = PortalShown connection

local function updateReturnPrompt(prompt)
	if prompt:IsA("ProximityPrompt") then
		local zone = prompt:GetAttribute("RewardZone")
		local enabled = if zone then listed("ReturnZones", zone) else player:GetAttribute("BatYardReturnReady") == true
		-- The home beacon arrives once that court's chest has opened itself (EncounterRewards.publish).
		if enabled and zone and CollectionService:HasTag(prompt, RETURN_PROMPT_TAG) then
			enabled = not listed("ChestPendingZones", zone)
			-- RewardProps grows the portal 0.4 s after the open and marks the art; no prompt before it.
			local art = prompt.Parent and prompt.Parent.Parent
			if art and art:GetAttribute("LocalPresenter") then
				enabled = enabled and art:GetAttribute("PortalShown") == true
				if not portalWatch[prompt] then
					portalWatch[prompt] = art:GetAttributeChangedSignal("PortalShown"):Connect(function()
						updateReturnPrompt(prompt)
					end)
				end
			end
		end
		prompt.Enabled = enabled
	end
end

local function showArtItem(item, shown)
	if item:IsA("BasePart") then
		if artDefaults[item] == nil then
			artDefaults[item] = item.CanCollide
		end
		item.LocalTransparencyModifier = if shown then 0 else 1
		item.CanCollide = shown and artDefaults[item]
	elseif item:IsA("Light") or item:IsA("SurfaceGui") then
		if artDefaults[item] == nil then
			artDefaults[item] = item.Enabled
		end
		item.Enabled = shown and artDefaults[item]
	end
end

local function updateRewardArt(model)
	-- RewardProps (feedback) replaces the chest and beacon art with animated local doubles.
	if model:GetAttribute("LocalPresenter") then
		return
	end
	local shown = listed("ReturnZones", model:GetAttribute("RewardZone"))
	for _, item in model:GetDescendants() do
		showArtItem(item, shown)
	end
end

local function bindRewardArt(model)
	updateRewardArt(model)
	-- Streamed-in pieces adopt the current personal visibility.
	model.DescendantAdded:Connect(function(item)
		if model:GetAttribute("LocalPresenter") then
			return
		end
		showArtItem(item, listed("ReturnZones", model:GetAttribute("RewardZone")))
	end)
end

local function updateGateBarrier(barrier)
	if barrier:IsA("BasePart") then
		local open = listed("OpenGates", barrier:GetAttribute("RewardZone"))
		barrier.CanCollide = not open
		barrier.LocalTransparencyModifier = if open then 1 else 0
	end
end

function Controller.Init()
	task.spawn(require(script.Parent.PersonalEnemies).Start)
	local folder = ReplicatedStorage:WaitForChild("EchowingNet")
	requestRemote = folder:WaitForChild("RequestCast")
	castFX = folder:WaitForChild("CastFX")
end

local avatarCues = { "AvatarM1", "AvatarE", "AvatarF", "AvatarR", "AvatarQ" }
local chargeSounds = {}
local pendingHit, pendingCrit = false, false

local function hitFeedback(targets)
	local hit = false
	for _, target in targets or {} do
		if (target.damage or 0) > 0 then
			hit = true
			pendingCrit = pendingCrit or target.crit == true
		end
	end
	if not hit or pendingHit then
		return
	end
	pendingHit = true
	RunService.Heartbeat:Once(function()
		local crit = pendingCrit
		pendingHit, pendingCrit = false, false
		Sound.Play("HitConfirm")
		if crit then
			Sound.Play("CritHit")
		end
	end)
end

local function combatSound(kind, payload)
	local castId = payload.castId
	if not castId or payload.replay then
		return
	end
	local slot = payload.slot
	if kind == "CastAccepted" and payload.actor == "Player" and (slot == 2 or slot == 5) then
		-- E and Q have their charge and release in a single take. Align the authored
		-- release with this move's actual wind-up, including longer evolved casts.
		if not chargeSounds[castId] then
			local delay = math.max(0, payload.releaseAt - Workspace:GetServerTimeNow() - 0.45)
			chargeSounds[castId] = Sound.PlayLayers({ { cue = avatarCues[slot], origin = payload.origin, at = delay } })
		end
	elseif kind == "CastReleased" and payload.actor == "Player" and (slot == 1 or slot == 3 or slot == 4) then
		Sound.Play(avatarCues[slot], { origin = payload.origin })
	elseif kind == "CastPulse" and payload.ownerId == player.UserId then
		hitFeedback(payload.targets)
	elseif kind == "CastResolved" then
		local stop = chargeSounds[castId]
		chargeSounds[castId] = nil
		if payload.outcome == "canceled" then
			if stop then
				stop()
			end
		elseif payload.ownerId == player.UserId and not payload.hitsAlreadyShown then
			hitFeedback(payload.targets)
		end
	end
end

local function watchCombatState()
	local pets = require(script.Parent.PetController)
	local downs = {}
	for key, down in player:GetAttributes() do
		local species = string.match(key, "^PetDown(.+)$")
		if species then
			downs[species] = down
		end
	end
	player.AttributeChanged:Connect(function(key)
		local species = string.match(key, "^PetDown(.+)$")
		if not species then
			return
		end
		local before, down = downs[species], player:GetAttribute(key)
		downs[species] = down
		if before == nil or down == nil or before == down or (player:GetAttribute("PetTeamSlot" .. species) or 0) < 1 then
			return
		end
		local socket = pets.GetSocket(player.UserId, "CastOrigin", species)
		local root = liveRoot()
		Sound.Play(if down then "PetDowned" else "PetHealed", { origin = if socket then socket.Position else root and root.Position })
	end)

	local function streakWindow(playTick)
		local count = player:GetAttribute("KillStreak") or 0
		local endsAt = player:GetAttribute("KillStreakEndsAt")
		if count < 2 or not endsAt then
			return
		end
		local remaining = endsAt - Workspace:GetServerTimeNow()
		if remaining <= 0 then
			return
		end
		if playTick then
			local voice = Sound.Play("StreakTick")
			if voice then
				voice.PlaybackSpeed = 2 ^ (math.min(count - 1, 12) / 12)
			end
		end
		task.delay(remaining, function()
			if player:GetAttribute("KillStreakEndsAt") == endsAt and player:GetAttribute("KillStreak") == count then
				Sound.Play("StreakLost")
			end
		end)
	end
	streakWindow(false)
	player:GetAttributeChangedSignal("KillStreakEndsAt"):Connect(function()
		streakWindow(true)
	end)
end

function Controller.Start()
	watchCombatState()
	for slot in Moves do
		player:GetAttributeChangedSignal("BatCooldown" .. slot):Connect(function()
			changed:Fire(slot)
		end)
	end
	player:GetAttributeChangedSignal("BatSharedLock"):Connect(function()
		changed:Fire()
	end)
	player:GetAttributeChangedSignal("BatKit"):Connect(function()
		table.clear(deadlines)
		clearHeld()
		changed:Fire()
	end)
	player:GetAttributeChangedSignal("BatCombatSession"):Connect(function()
		sequence = 0
		table.clear(deadlines)
		sharedLock = 0
		pendingBasic = nil
		clearHeld()
		changed:Fire()
	end)
	castFX.OnClientEvent:Connect(function(kind, payload)
		combatSound(kind, payload)
		if not payload.sequence or (kind ~= "CastAccepted" and kind ~= "CastRejected") then
			return
		end
		if payload.token ~= player:GetAttribute("BatCombatSession") then
			return
		end
		if payload.sequence == pendingBasic then
			pendingBasic = nil
		end
		if kind == "CastRejected" then
			if not payload.replay then
				Sound.Play("CastRejected")
			end
			predictionCanceled:Fire(payload.sequence)
			sharedLock = math.min(sharedLock, payload.lockExpiresAt or 0)
		end
		if payload.lastSequence and payload.sequence == sequence then
			sequence = payload.lastSequence
		end
		if payload.slot and payload.expiresAt and (not payload.kit or payload.kit == player:GetAttribute("BatKit")) then
			deadlines[payload.slot] = math.max(deadlines[payload.slot] or 0, payload.expiresAt)
		end
		if payload.lockExpiresAt then
			sharedLock = math.max(sharedLock, payload.lockExpiresAt)
		end
		changed:Fire(payload.slot)
	end)
	ProximityPromptService.PromptShown:Connect(function(prompt)
		focusedPrompts[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		focusedPrompts[prompt] = nil
	end)
	CollectionService:GetInstanceAddedSignal(RETURN_PROMPT_TAG):Connect(updateReturnPrompt)
	local function updateReturnAccess()
		for _, prompt in CollectionService:GetTagged(RETURN_PROMPT_TAG) do
			updateReturnPrompt(prompt)
		end
	end
	player:GetAttributeChangedSignal("BatYardReturnReady"):Connect(updateReturnAccess)
	player:GetAttributeChangedSignal("ChestPendingZones"):Connect(updateReturnAccess)
	CollectionService:GetInstanceAddedSignal(REWARD_ART_TAG):Connect(bindRewardArt)
	CollectionService:GetInstanceAddedSignal(GATE_BARRIER_TAG):Connect(updateGateBarrier)
	player:GetAttributeChangedSignal("ReturnZones"):Connect(function()
		updateReturnAccess()
		for _, model in CollectionService:GetTagged(REWARD_ART_TAG) do
			updateRewardArt(model)
		end
	end)
	player:GetAttributeChangedSignal("OpenGates"):Connect(function()
		for _, barrier in CollectionService:GetTagged(GATE_BARRIER_TAG) do
			updateGateBarrier(barrier)
		end
	end)
	updateReturnAccess()
	for _, model in CollectionService:GetTagged(REWARD_ART_TAG) do
		bindRewardArt(model)
	end
	for _, barrier in CollectionService:GetTagged(GATE_BARRIER_TAG) do
		updateGateBarrier(barrier)
	end
	UserInputService.InputBegan:Connect(function(input, captured)
		if captured or menuOpen or GuiService.SelectedObject or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
			return
		end
		if isBasicInput(input) then
			Controller.SetBasicHeld(true, input)
		elseif keyboard[input.KeyCode] then
			local slot = keyboard[input.KeyCode]
			if not beginHold(slot, input) then
				Controller.Cast(slot)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		for slot, record in holds do
			if record.input == input or record.input.KeyCode == input.KeyCode then
				releaseHold(slot, true)
				break
			end
		end
		if
			input == heldInput
			or (not heldInput and (isBasicInput(input) or input.UserInputType == Enum.UserInputType.Touch))
		then
			clearHeld()
		end
	end)
	UserInputService.GamepadDisconnected:Connect(function()
		clearHeld()
		releaseHolds(false)
	end)
	UserInputService.WindowFocusReleased:Connect(clearHeld)
	UserInputService.TextBoxFocused:Connect(clearHeld)
	GuiService.MenuOpened:Connect(clearHeld)
	player.CharacterRemoving:Connect(clearHeld)
	UserInputService.WindowFocusReleased:Connect(function()
		releaseHolds(true)
	end)
	UserInputService.TextBoxFocused:Connect(function()
		releaseHolds(false)
	end)
	GuiService.MenuOpened:Connect(function()
		releaseHolds(false)
	end)
	player.CharacterRemoving:Connect(function()
		releaseHolds(false)
	end)
	RunService:BindToRenderStep("BatAutoTarget", Enum.RenderPriority.Input.Value + 1, function(dt)
		selectTarget()
		if os.clock() < hitStopUntil then
			hitLag += dt * (1 - hitStopRate)
		elseif hitLag > 0 then
			hitLag = math.max(0, hitLag - dt * 0.6)
		end
	end)
	RunService.Heartbeat:Connect(function()
		for slot, record in holds do
			if os.clock() - record.started >= record.cap then
				releaseHold(slot, true) -- the stretch is full: let go
			end
		end
		if not held or (pendingBasic and os.clock() - lastBasicSend < 0.4) then
			return
		end
		local now = Workspace:GetServerTimeNow()
		if
			now >= math.max(Controller.GetDeadline(1), Controller.GetSharedLock())
			and os.clock() - lastBasicSend > 0.08
		then
			Controller.Cast(1)
		end
	end)
end

return Controller
