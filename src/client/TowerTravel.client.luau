-- Same-place tower trips. Keep the old camera and cover until the streamed
-- socket, room art, avatar and replicated companion frames all agree.
local Storage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local player = Players.LocalPlayer
local remote = Storage:WaitForChild("TowerTravel", 30)
if not remote then
	return
end
local Floors = require(Storage.Shared.FloorProgression)
local Readiness = require(Storage.Shared.BossReadiness)
local Roster = require(Storage.Shared.Enemies.Roster)
local Door = require(script.Parent.TowerDoor)
local Settings = require(script.Parent.feedback.Settings)
local Tunnel = require(script.Parent.PortalTunnel)
local rooms = workspace:WaitForChild("Tower"):WaitForChild("Interiors")
local gui = Instance.new("ScreenGui")
gui.Name = "TowerTransfer"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 500
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local wash = Instance.new("Frame")
wash.Size = UDim2.fromScale(1, 1)
wash.BorderSizePixel = 0
wash.Active = true
wash.Parent = gui
-- Only shown when the tunnel art has not loaded; PortalTunnel carries its own name.
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(0.86, 0.08)
label.Position = UDim2.fromScale(0.07, 0.46)
label.BackgroundTransparency = 1
label.TextScaled = true
label.Font = Enum.Font.GothamBlack
label.TextColor3 = Color3.new(1, 1, 1)
label.Parent = wash
local size = Instance.new("UITextSizeConstraint")
size.MaxTextSize = 32
size.Parent = label

local function body()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 then ch:FindFirstChild("HumanoidRootPart") else nil
end

local function roomName(floor)
	local zone = Floors.Zone(floor)
	return if zone then (if floor == zone.mobFloor then zone.mobRoom else zone.courtRoom) else nil
end

local function slab(floor)
	local room = rooms:FindFirstChild(roomName(floor))
	return room and room:FindFirstChild("Floor")
end

local function stream(position)
	task.spawn(function()
		pcall(player.RequestStreamAroundAsync, player, position, 6)
	end)
end

local fight = Storage:WaitForChild("TowerFight")
local RED = Color3.fromHex("FF3246")
local HOME = Color3.fromHex("3294E9")
local COVER, NAMED, HOLD = 0.15, 0.42, 0.12
local LOSS_PULL, RESPAWN = 0.18, 3
local serial, trip = 0, nil
local message, untilTime
local updateDoor, cleanup, lose
-- Movement never forfeits cargo. Check the current red arch on each
-- scan and again when the player deliberately activates the prompt.
local function nearExit(root, floor)
	local zone = Floors.Zone(floor)
	if root.Anchored or not zone or zone.bossFloor ~= floor then
		return false
	end
	local art = workspace:FindFirstChild(zone.key .. "Art")
	local room = art and art:FindFirstChild(zone.courtRoom)
	local exit = room and room:FindFirstChild("Surrender")
	if not exit then
		return false
	end
	local d = root.Position - exit:GetPivot().Position
	return d.X * d.X + d.Z * d.Z <= 12 * 12 and d.Y >= -1 and d.Y <= 12
end

local function start(action, state)
	local root = body()
	if trip or not root then
		return
	end
	if action == "Surrender" then
		local stage = player:GetAttribute("TowerStage")
		if (stage == "Waking" or stage == "Fighting")
			and not player:GetAttribute("TowerTraveling") and not player:GetAttribute("TowerSettling")
			and state.floor == player:GetAttribute("TowerFloor")
			and state.attempt and state.attempt == player:GetAttribute("TowerAttempt")
			and nearExit(root, state.floor) then
			lose(root, state)
		end
		return
	end
	if action == "Steal" then
		if not player:GetAttribute("TowerTraveling") and state.floor == player:GetAttribute("TowerFloor")
			and state.visit and state.visit == player:GetAttribute("TowerVisit") then
			message = nil
			fight:FireServer("Steal", state.floor, state.visit)
		end
		return
	end
	serial += 1
	message = nil
	trip = { id = serial, root = root, started = os.clock(), portal = Door.Target({ action = action, floor = state.floor }) }
	updateDoor(nil)
	remote:FireServer("Begin", serial, action)
end
updateDoor, cleanup = Door.Mount(start)
local denial = fight.OnClientEvent:Connect(function(event, reason)
	if event == "Denied" and type(reason) == "string" then
		message, untilTime = reason, os.clock() + 3
	end
end)

local function fade(t, amount)
	if t.fade then
		t.fade:Cancel()
	end
	if t.reduced then
		wash.BackgroundTransparency = amount
	else
		t.fade = Tween:Create(wash, TweenInfo.new(0.15), { BackgroundTransparency = amount })
		t.fade:Play()
	end
end

-- Put the camera behind the avatar at the player's own distance.
local function settle(t, camera)
	local look = t.target.LookVector
	local focus = t.root.Position + Vector3.yAxis * 2
	camera.Focus = CFrame.new(focus)
	camera.CFrame = CFrame.lookAt(focus + (Vector3.yAxis * 0.27 - look).Unit * t.distance, focus)
end

local function finish(t, reason)
	if trip ~= t or t.ending then
		return
	end
	t.ending = true
	if reason and not t.loss then
		message = if reason == "BankPending" then "Checking bank receipt…"
			elseif reason == "Bank" then "Bank failed · Try Home again"
			else "Trip interrupted · Try again"
		untilTime = os.clock() + 4
	end
	if t.art then
		t.art:SetAttribute("Preparing", nil)
	end
	if t.held and t.held.Parent then
		t.held.Anchored = false
	end
	local moved = not reason and body() == t.root
	local camera = t.camera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		if moved then
			-- A respawn under the cover leaves the camera on the body that fell.
			camera.CameraSubject = t.root.Parent:FindFirstChildOfClass("Humanoid")
			settle(t, camera)
		end
		-- Always the player's own camera. Handing back a scripted one would strand them.
		camera.CameraType = if t.previous == Enum.CameraType.Scriptable then Enum.CameraType.Custom else t.previous
	end
	if t.tunnel then
		t.tunnel:Burst(if moved then t.root else nil)
		wash.BackgroundTransparency = 1
	elseif camera then
		label.Visible = false
		fade(t, 1)
	end
	-- Controls come back while the ring is still opening.
	task.delay(if t.tunnel then HOLD elseif t.camera and not t.reduced then 0.15 else 0, function()
		if trip ~= t then
			return
		end
		gui.Enabled = false
		if not t.loss then
			remote:FireServer(if t.arrived then "Shown" else "Cancel", t.id)
		end
		trip = nil
	end)
end

local function cover(t, color, title, pull)
	t.reduced = Settings.Reduced() or Settings.ReduceFlashes()
	t.camera = workspace.CurrentCamera
	t.previous = t.camera.CameraType
	t.distance = math.clamp((t.camera.Focus.Position - t.camera.CFrame.Position).Magnitude, 0.5, 60)
	t.camera.CameraType = Enum.CameraType.Scriptable
	-- The server holds this character through Shown. The full-screen active
	-- frame consumes taps without enabling/disabling other UI owners' controls.
	local base = Color3.fromHex("102543")
	wash.BackgroundColor3 = if t.reduced then base else base:Lerp(color, 0.37)
	wash.BackgroundTransparency = 1
	label.Text = title
	label.Visible = false
	gui.Enabled = true
	t.cover = os.clock()
	if Tunnel.Ready() then
		t.pull = pull
		t.tunnel = Tunnel.Open({
			color = color,
			title = title,
			portal = t.portal and t.portal + Vector3.yAxis * 7,
			reduced = t.reduced,
			pull = pull,
		})
	else
		t.pull = COVER
		fade(t, 0)
	end
end

local function prepare(t, floor, target)
	t.floor, t.target = floor, target
	local zone = Floors.Zone(floor)
	stream(target.Position)
	cover(t, if zone then zone.color else HOME, if zone then ("Floor %d  ·  %s"):format(floor, zone.title) else "Home", Tunnel.PULL)
end

local function covered(t)
	return if t.tunnel then t.tunnel:Covered() else os.clock() - t.cover >= t.pull
end

local function loaded(t)
	if t.floor == 0 then
		local world = workspace:FindFirstChild("WorldReview")
		local hub = world and world:FindFirstChild("Hub")
		local plots = hub and hub:FindFirstChild("Plots")
		local plot = plots and plots:FindFirstChild(("Plot%02d"):format(player:GetAttribute("PlotNumber") or 0))
		return plot and plot:FindFirstChild("PlotApron") ~= nil
	end
	local floor = slab(t.floor)
	if not floor or not floor:FindFirstChild("Arrival") then
		return false
	end
	local zone = Floors.Zone(t.floor)
	local art = workspace:FindFirstChild(zone.key .. "Art")
	if not art then
		return false
	end
	local key = roomName(t.floor)
	t.art = art
	art:SetAttribute("Preparing", key)
	local model = art:FindFirstChild(key)
	return model and model:GetAttribute("Ready")
end

local function together(t)
	if player:GetAttribute("TowerFloor") ~= t.floor or (t.root.Position - t.target.Position).Magnitude > 6 then
		return false
	end
	for key, value in player:GetAttributes() do
		if
			key:match("^PetFrame")
			and typeof(value) == "CFrame"
			and (value.Position - t.target.Position).Magnitude > 65
		then
			return false
		end
	end
	return true
end

remote.OnClientEvent:Connect(function(event, id, a, b)
	local t = trip
	if not t or t.id ~= id or t.ending then
		return
	end
	if event == "Prepare" then
		prepare(t, a, b)
	elseif event == "Arrived" then
		t.arrived = os.clock()
	elseif event == "Failed" then
		finish(t, a)
	end
end)

local function advance(t)
	if t.ending then
		return
	end
	local now = os.clock()
	if body() ~= t.root or now - t.started > 12 then
		return finish(t, "Timeout")
	end
	if not t.cover then
		return
	end
	local elapsed = now - t.cover
	label.Visible = not t.tunnel and elapsed > 0.65
	if not t.ready and covered(t) and loaded(t) then
		t.ready = true
		remote:FireServer("Ready", t.id)
	end
	if t.arrived and elapsed >= (if t.tunnel then NAMED else 0.32) and together(t) and loaded(t) then
		finish(t)
	end
end

-- A surrender or a defeat goes home on the server's word alone, so these trips only watch.
-- They cover the frame in red, wait for the avatar to stand at its pen and open again.
local function losing(t)
	if t.ending then
		return
	end
	local now = os.clock()
	if now - t.started > 7 or (t.attempt and t.sent and now - t.sent > 1.5 and player:GetAttribute("TowerFloor") ~= 0) then
		return finish(t, "Stayed")
	end
	if not covered(t) then
		return
	end
	if t.attempt and not t.sent then
		t.sent = now
		fight:FireServer("ConfirmSurrender", t.attempt)
	end
	local root, home = body(), player:GetAttribute("HomeCFrame")
	if not root or typeof(home) ~= "CFrame" or player:GetAttribute("TowerFloor") ~= 0
		or (root.Position - home.Position).Magnitude > 14 then
		return
	end
	t.root, t.target, t.floor = root, home, 0
	if now - t.cover >= t.pull + 0.12 and loaded(t) then
		finish(t)
	end
end

function lose(root, state)
	serial += 1
	message = nil
	local t = {
		id = serial,
		loss = true,
		root = root,
		started = os.clock(),
		attempt = state and state.attempt,
		portal = state and Door.Target({ action = "Surrender", floor = state.floor }),
	}
	trip = t
	updateDoor(nil)
	if state then
		-- Stand still for the pull; the server still measures the real position.
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		t.held = root
	end
	local home = player:GetAttribute("HomeCFrame")
	if typeof(home) == "CFrame" then
		stream(home.Position)
	end
	cover(t, RED, if state then "Surrendered" else "Defeated", LOSS_PULL)
end

-- A guardian's last blow clears the floor before this client hears of the death.
local leftAt = -math.huge
local left = player:GetAttributeChangedSignal("TowerFloor"):Connect(function()
	if player:GetAttribute("TowerFloor") == 0 then
		leftAt = os.clock()
	end
end)

local function watch(character)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	hum.Died:Once(function()
		if (player:GetAttribute("TowerFloor") or 0) == 0 and os.clock() - leftAt > 1 then
			return
		end
		task.wait(RESPAWN - LOSS_PULL - 0.1)
		if player.Character == character and not trip then
			lose(character:FindFirstChild("HumanoidRootPart"))
		end
	end)
end
local added = player.CharacterAdded:Connect(watch)
if player.Character then
	task.spawn(watch, player.Character)
end

local function nearby(root, floor, checkpoint)
	if floor == 0 then
		local d = (root.Position - remote:GetAttribute("Entrance")).Magnitude
		if d < 22 then
			return "Continue", Floors.Zone(checkpoint).ready
		end
		return
	end
	local base = slab(floor)
	if not base then
		return
	end
	local stage = player:GetAttribute("TowerStage")
	local function near(key)
		local a = base:FindFirstChild(key)
		return a and (root.Position - a.WorldPosition).Magnitude <= 14
	end
	if stage == "Sleep" and floor % 2 == 0 and near("Pedestal") and player:GetAttribute("TowerVisit") then
		return "Steal", true
	end
	if near("Home") then
		return "Home", true
	end
	if floor % 2 == 1 then
		if near("Guardian") then
			return "Guardian", true
		end
		-- Floor 1 has no Previous socket. Every later mob floor leads one floor down.
		if near("Previous") then
			return "Previous", true
		end
	end
	if floor % 2 == 0 and (stage == "Sleep" or stage == "FirstWin" or stage == "Victory") then
		if near("Previous") then
			return "Previous", true
		end
		if Floors.CanAdvance(floor, checkpoint) and near("Continue") then
			return "Continue", true
		end
	end
end

local nextScan, nextPreload = 0, 0
local clock = Run.Heartbeat:Connect(function()
	if trip then
		if trip.loss then
			return losing(trip)
		end
		return advance(trip)
	end
	local now = os.clock()
	if now < nextScan then
		return
	end
	nextScan = now + 0.06
	local root = body()
	local floor, cp = player:GetAttribute("TowerFloor"), player:GetAttribute("TowerCheckpoint")
	if not root or not floor or not cp or player:GetAttribute("TowerTraveling") then
		return updateDoor(nil)
	end
	local attempt = player:GetAttribute("TowerAttempt")
	local stage = player:GetAttribute("TowerStage")
	if stage == "Waking" or stage == "Fighting" then
		if attempt then
			local at = player:GetAttribute("TowerEnrageAt")
			local surrender = not player:GetAttribute("TowerSettling") and nearExit(root, floor)
			if surrender or at then
				return updateDoor({
					action = if surrender then "Surrender" else "Enrage",
					floor = floor,
					attempt = attempt,
					seconds = if at then math.max(0, math.ceil(at - workspace:GetServerTimeNow())) else nil,
				})
			end
		end
		return updateDoor(nil)
	end
	if player:GetAttribute("TowerLocked") then
		return updateDoor(nil)
	end
	if now >= nextPreload and floor == 0 and (root.Position - remote:GetAttribute("Entrance")).Magnitude < 75 then
		local arrival = remote:GetAttribute("Arrival" .. cp) or remote:GetAttribute("Arrival1")
		if arrival then
			stream(arrival)
		end
		nextPreload = now + 5
	end
	local action, ready = nearby(root, floor, cp)
	if not action then
		return updateDoor(nil)
	end
	local note = if message and now < untilTime then message else nil
	if action == "Steal" then
		local at = player:GetAttribute("TowerReadyAt")
		local seconds = if at then math.ceil(at - workspace:GetServerTimeNow()) else 0
		local target = floor > 2 and Readiness[Floors.Zone(floor).guardian]
		local full = (player:GetAttribute("CarriedPacks") or 0) >= (player:GetAttribute("PackCapacity") or 5)
		return updateDoor({
			action = action,
			floor = floor,
			visit = player:GetAttribute("TowerVisit"),
			seconds = if seconds > 0 then seconds else nil,
			full = full,
			message = note or (if target then Roster.Short(target.power) .. " Power suggested" else nil),
		})
	end
	updateDoor({
		action = action,
		floor = floor,
		checkpoint = cp,
		ready = ready,
		title = Floors.Zone(cp).title,
		message = note,
	})
end)
script.Destroying:Connect(function()
	clock:Disconnect()
	denial:Disconnect()
	added:Disconnect()
	left:Disconnect()
	if trip then
		finish(trip, "Interrupted")
	end
	cleanup()
	gui:Destroy()
end)
