-- P03. Server owns location, access and the bank. The client can acknowledge
-- a covered, streamed destination, but cannot choose its coordinates or floor.
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Floors = require(Storage.Shared.FloorProgression)
local Rewards = require(script.Parent.EncounterRewards)
local Http = game:GetService("HttpService")
local Enemies = require(script.Parent.EnemyService)
local Tower = {}
local fightRemote
local visits, theftThrottle = {}, {}
local WAKE_SECONDS = 1.9 -- derived: P02 YardGuardian.Duration.Wake
local REACH = 16 -- proposal: same tolerance as the neighboring portals
local trips, throttle = {}, {}
local interior, remote, door
local TIMEOUT = 9 -- proposal: stream deadline, independent of a submitted bank
local function publish(p, key, value)
	if p:GetAttribute(key) ~= value then
		p:SetAttribute(key, value)
	end
end

local function endVisit(p)
	local visit = visits[p]
	if visit and visit.prompt and visit.prompt == p:GetAttribute("BossVisit") then
		publish(p, "BossVisit", nil)
	end
	visits[p] = nil
end

local function snapshot(p)
	local state = Rewards.TowerState(p)
	local theft = Rewards.TowerAttempt(p)
	local floor = p:GetAttribute("TowerFloor") or 0
	local zone = Floors.Zone(floor)
	local court = zone and zone.bossFloor == floor and zone.ready
	if court and (not visits[p] or visits[p].floor ~= floor) then
		local id = Http:GenerateGUID(false)
		-- Reuse the readiness panel on each arrival until this guardian's saved
		-- clear. OK only dismisses the comparison. Stealing the pack still starts
		-- the encounter.
		local known = theft or state.won or state.clears[zone.guardianId]
		local prompt = if known then nil else zone.key .. ":" .. id
		visits[p] = { floor = floor, id = id, prompt = prompt }
		publish(p, "BossVisit", prompt)
	elseif not court and visits[p] then
		endVisit(p)
	end
	publish(p, "TowerVisit", visits[p] and visits[p].id)
	publish(p, "TowerReadyAt", if court then Enemies.TowerReadyAt(p, floor) else nil)
	publish(p, "TowerAttempt", theft and theft.id)
	publish(p, "TowerPending", theft and theft.pending)
	publish(p, "TowerWakeAt", theft and theft.wakeAt)
	publish(p, "TowerEnrageAt", theft and theft.enrageAt)
	publish(p, "TowerSettling", state.settling or nil)
	local stage = if theft then theft.phase
		elseif state.settling then "Fighting"
		elseif state.firstWin
		then "FirstWin"
		elseif state.won then "Victory"
		elseif state.locked then "Fighting"
		else "Sleep"
	publish(p, "TowerStage", stage)
	publish(p, "TowerLocked", state.locked or not state.ready)
	-- A missed first bank replays the Yard without erasing the earned clear.
	publish(p, "TowerCheckpoint", if floor == 0 and state.needsBank then 1 else Floors.Checkpoint(state.clears))
	publish(p, "TowerClears", Floors.Count(state.clears))
	publish(p, "TowerSlots", state.slots)
	return state, stage
end

local function socket(floor, key)
	local zone = Floors.Zone(floor)
	if not zone or not zone.ready then
		return
	end
	local room = interior:FindFirstChild(if floor == zone.mobFloor then zone.mobRoom else zone.courtRoom)
	local slab = room and room:FindFirstChild("Floor")
	local point = slab and slab:FindFirstChild(key)
	return if point and point:IsA("Attachment") then point.WorldCFrame else nil
end

local function live(p)
	local ch = p.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 and not hum.Sit then ch:FindFirstChild("HumanoidRootPart") else nil
end

-- The server creates the visit and attempt independently. The client can
-- echo those tokens, but cannot choose the thief, pack, deadline or target.
local function terminal(p, a, result)
	if result ~= "Win" then
		Enemies.EndTower(p, a.id)
	end
	if result == "Surrender" then
		local home = p:GetAttribute("HomeCFrame")
		if typeof(home) == "CFrame" and p.Character == a.root.Parent then
			a.root.AssemblyLinearVelocity = Vector3.zero
			a.root.AssemblyAngularVelocity = Vector3.zero
			p.Character:PivotTo(home)
		elseif a.root.Parent then
			a.root.Parent:FindFirstChildOfClass("Humanoid").Health = 0
		end
	end
	if result ~= "Win" then
		endVisit(p)
		if result ~= "Canceled" then
			publish(p, "TowerFloor", 0)
		end
	end
	if p.Parent == Players and result ~= "Disconnect" then
		snapshot(p)
	end
end

-- Crossing a court edge never resets an attempt, starts a bank or restarts
-- the enrage clock. Return the same living avatar to the entry socket.
local function contain(p, a)
	local root = Enemies.Character(p)
	if root ~= a.root then
		return false
	end
	local zone = Floors.Zone(a.floor)
	local slab = interior[zone.courtRoom].Floor
	local pos = slab.CFrame:PointToObjectSpace(root.Position)
	if math.abs(pos.X) > slab.Size.X / 2 or math.abs(pos.Z) > slab.Size.Z / 2 or pos.Y < -4 or pos.Y >= 44 then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		p.Character:PivotTo(slab.Arrival.WorldCFrame + Vector3.yAxis * 3)
	end
	return true
end

local function wake(p, a)
	if a.removed or Rewards.TowerAttempt(p) ~= a or p.Parent ~= Players or not contain(p, a) then
		return
	end
	local ok, enemy = pcall(Enemies.StartTower, p, a.floor, a.id)
	if not ok or not enemy then
		Rewards.CancelTower(p, a.id)
		if not ok then
			warn("Tower wake failed", enemy)
		end
		fightRemote:FireClient(p, "Denied", "Guardian unavailable · Try again")
		return
	end
	a.phase = "Fighting"
	a.enrageAt = enemy.enrageAt
	snapshot(p)
end

-- Owner P10. The red exit stays behind the guardian. Check the current
-- character against the server's court, never a client-supplied position.
local function atSurrenderPortal(p, id)
	local a = Rewards.TowerAttempt(p)
	if not a or a.id ~= id or a.rewardId or a.removed or trips[p]
		or (a.phase ~= "Waking" and a.phase ~= "Fighting")
		or p:GetAttribute("TowerFloor") ~= a.floor or p:GetAttribute("TowerStage") ~= a.phase then
		return false
	end
	local root = live(p)
	if not root or root ~= a.root or root.Anchored then
		return false
	end
	local zone = Floors.Zone(a.floor)
	local room = zone and zone.bossFloor == a.floor and interior:FindFirstChild(zone.courtRoom)
	local slab = room and room:FindFirstChild("Floor")
	if not slab or not slab:IsA("BasePart") then
		return false
	end
	-- Both sides of the red arch are reachable. Allow two studs of
	-- replication tolerance beyond the client's 12-stud action radius.
	local center = slab.Position + Vector3.new(slab.Sleeper.Position.X, slab.Size.Y / 2, 48)
	local d = root.Position - center
	return d.X * d.X + d.Z * d.Z <= 14 * 14 and d.Y >= -2 and d.Y <= 14
end

local function fight(p, action, value, visit)
	-- Reject the former walk-through request, even from a stale client.
	if action == "ConfirmSurrender" then
		if type(value) == "string" and atSurrenderPortal(p, value) then
			Rewards.ForfeitTower(p, value, "Surrender")
		end
		return
	end
	if action ~= "Steal" or trips[p] or Rewards.TowerAttempt(p)
		or (theftThrottle[p] or 0) > os.clock() then
		return
	end
	theftThrottle[p] = os.clock() + 0.2 -- proposal: debounce repeated input
	local current = visits[p]
	if not current or current.prompt or current.id ~= visit or current.floor ~= value or p:GetAttribute("TowerFloor") ~= value then
		return
	end
	local root = live(p)
	local point = socket(value, "Pedestal")
	if not point or not root or root.Anchored or (root.Position - point.Position).Magnitude > REACH then
		fightRemote:FireClient(p, "Denied", "Move closer to the pack")
		return
	end
	local state = Rewards.TowerState(p)
	if not state.ready or state.locked or state.won or not Floors.CanEnter(value, state.clears)
		or not Enemies.TowerReady(p, value) then
		fightRemote:FireClient(p, "Denied", "Guardian unavailable")
		return
	end
	local a = Rewards.BeginTower(p, value, root, terminal)
	if a then
		snapshot(p)
		task.delay(WAKE_SECONDS, wake, p, a)
	end
end

local function route(p, root, action)
	local source = p:GetAttribute("TowerFloor")
	local state, stage = snapshot(p)
	if not state.ready or state.locked then
		return
	end
	if source == 0 and action == "Continue" and state.needsBank then
		action = "Start"
	end
	local floor = Floors.Route(source, action, state.clears, stage)
	if not floor then
		return
	end
	local from = if source == 0 then CFrame.new(remote:GetAttribute("Entrance")) else socket(source, action)
	if not from or (root.Position - from.Position).Magnitude > (if source == 0 then 25 else 16) then
		return
	end
	local target = if floor == 0 then p:GetAttribute("HomeCFrame") else socket(floor, "Arrival")
	if typeof(target) ~= "CFrame" then
		return
	end
	if floor ~= 0 then
		local hum = root.Parent:FindFirstChildOfClass("Humanoid")
		target += Vector3.yAxis * (root.Size.Y / 2 + hum.HipHeight + 0.1)
	end
	return floor, target
end

local function finish(p, t, reason)
	if trips[p] ~= t then
		return
	end
	trips[p] = nil
	if t.root.Parent then
		t.root.Anchored = false
	end
	publish(p, "TowerTraveling", nil)
	if reason and p.Parent then
		remote:FireClient(p, "Failed", t.id, reason)
	end
end

local function begin(p, id, action)
	if trips[p] then
		if trips[p].id ~= id then
			remote:FireClient(p, "Failed", id, "Unavailable")
		end
		return
	end
	if (throttle[p] or 0) > os.clock() then
		remote:FireClient(p, "Failed", id, "Unavailable")
		return
	end
	throttle[p] = os.clock() + 0.25
	local root = live(p)
	if not root or root.Anchored or type(action) ~= "string" or #action > 12 then
		remote:FireClient(p, "Failed", id, "Unavailable")
		return
	end
	local floor, target = route(p, root, action)
	if not floor then
		remote:FireClient(p, "Failed", id, "Unavailable")
		return
	end
	local t = { id = id, root = root, floor = floor, target = target, action = action, phase = "Loading" }
	trips[p] = t
	publish(p, "TowerTraveling", true)
	root.Anchored = true
	remote:FireClient(p, "Prepare", id, floor, target)
	task.delay(TIMEOUT, function()
		if trips[p] == t and t.phase ~= "Arrived" then
			-- A submitted bank owns its receipt. A late write may never
			-- teleport a player who has already recovered their controls.
			finish(p, t, "Timeout")
		end
	end)
end

local function transfer(p, t)
	if live(p) ~= t.root then
		return finish(p, t, "Interrupted")
	end
	local floor, target = route(p, t.root, t.action)
	if floor ~= t.floor or target ~= t.target then
		return finish(p, t, "Unavailable")
	end
	t.phase = "Committing"
	if floor == 0 then
		local saved, pending = Rewards.TowerHome(p)
		if not saved then
			return finish(p, t, if pending then "BankPending" else "Bank")
		end
	end
	if trips[p] ~= t or live(p) ~= t.root then
		return finish(p, t, "Interrupted")
	end
	t.phase = "Arrived"
	t.root.AssemblyLinearVelocity = Vector3.zero
	t.root.AssemblyAngularVelocity = Vector3.zero
	p.Character:PivotTo(target)
	publish(p, "TowerFloor", floor)
	snapshot(p)
	remote:FireClient(p, "Arrived", t.id)
	task.delay(3, function()
		finish(p, t)
	end)
end

local function receive(p, event, id, action)
	if type(id) ~= "number" or id % 1 ~= 0 then
		return
	end
	if event == "Begin" then
		return begin(p, id, action)
	end
	local t = trips[p]
	if not t or t.id ~= id then
		return
	end
	if event == "Ready" and t.phase == "Loading" then
		local ok, err = pcall(transfer, p, t)
		if not ok then
			warn("Tower transfer failed", err)
			finish(p, t, "Interrupted")
		end
	elseif event == "Cancel" and t.phase ~= "Arrived" then
		finish(p, t, "Timeout")
	elseif event == "Shown" and t.phase == "Arrived" then
		finish(p, t)
	end
end

local function reset(p)
	if trips[p] then
		finish(p, trips[p], "Interrupted")
	end
	throttle[p] = nil
	endVisit(p)
	theftThrottle[p] = nil
	publish(p, "TowerFloor", 0)
end

local function join(p)
	reset(p)
	p.CharacterRemoving:Connect(function(character)
		local a = Rewards.TowerAttempt(p)
		if a and a.root.Parent == character then
			-- Roblox may remove the avatar before PlayerRemoving. Stop casts
			-- now but keep the claim until we know which event followed.
			a.removed = true
			Enemies.EndTower(p, a.id)
			return
		end
		reset(p)
	end)
	p.CharacterAdded:Connect(function()
		local a = Rewards.TowerAttempt(p)
		if a and a.removed then
			Rewards.ForfeitTower(p, a.id, "Reset")
			reset(p)
		end
	end)
end

function Tower.Init()
	local tower = workspace:FindFirstChild("Tower")
	interior = tower and tower:FindFirstChild("Interiors")
	if not interior then
		return
	end -- code-only builds have no P02 import
	local entrance = workspace.WorldReview.Hub.FieldEntrance.BrickYardEntrance
	-- Owner P01 gate. Fit the opening between the existing two pylons.
	door = Instance.new("Part")
	door.Name = "TowerDoor"
	door.Size = Vector3.new(38, 33, 1)
	door.CFrame = CFrame.new(entrance.Position.X, 16.5, entrance.Position.Z)
	door.Anchored = true
	door.Color = Color3.fromHex("122C50")
	door.Material = Enum.Material.Metal
	door.CanTouch = false
	door.Parent = tower
	remote = Instance.new("RemoteEvent")
	remote.Name = "TowerTravel"
	remote:SetAttribute("Entrance", door.Position * Vector3.new(1, 0, 1))
	for _, zone in Floors.Zones do
		local entry = socket(zone.mobFloor, "Arrival")
		if entry then
			remote:SetAttribute("Arrival" .. zone.mobFloor, entry.Position)
		end
	end
	remote.Parent = Storage
	fightRemote = Instance.new("RemoteEvent")
	fightRemote.Name = "TowerFight"
	fightRemote.Parent = Storage
end

function Tower.Start()
	if not remote then
		return
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(reset)
	for _, p in Players:GetPlayers() do
		join(p)
	end
	remote.OnServerEvent:Connect(receive)
	fightRemote.OnServerEvent:Connect(fight)
	Storage.EnemyNet.AcceptBossVisit.OnServerEvent:Connect(function(p, token)
		local visit = visits[p]
		if visit and visit.prompt and visit.prompt == token and p:GetAttribute("BossVisit") == token then
			visit.prompt = nil
			publish(p, "BossVisit", nil)
		end
	end)
	local elapsed = 0
	Run.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.15 then
			return
		end
		elapsed = 0
		for _, p in Players:GetPlayers() do
			local a = Rewards.TowerAttempt(p)
			if a then
				contain(p, a)
			end
			snapshot(p)
			local t = trips[p]
			if t and live(p) ~= t.root then
				finish(p, t, "Interrupted")
			end
		end
	end)
end
return Tower
