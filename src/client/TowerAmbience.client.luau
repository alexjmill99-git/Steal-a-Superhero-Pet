--!nonstrict
-- Living air for the twenty tower rooms. The Yard script builds one local room at a
-- time and marks it Ready; this script dresses that model and leaves with it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local feedback = script.Parent:WaitForChild("feedback")
local settings = require(feedback:WaitForChild("Settings"))
local module = feedback:WaitForChild("TowerAmbience")
local Kit = require(module)
local recipes = require(module:WaitForChild("Floors"))
local floors = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FloorProgression"))
local interiors = workspace:WaitForChild("Tower"):WaitForChild("Interiors")

local WARNING = "EchowingCombatWarning"
local CLEAR_HOLD = 1 -- keep the arena clear briefly after the last warning
local mobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local current -- { kit, room }

local function leave(room)
	if current and (not room or current.room == room) then
		current.kit:stop()
		current = nil
	end
end

local function enter(plan, room)
	if not room.Parent or (current and current.room == room) then
		return
	end
	leave()
	local boss = room.Name == plan.courtRoom
	local slab = interiors:WaitForChild(room.Name):WaitForChild("Floor")
	local kit = Kit.new(room, CFrame.new(slab.Position.X, 0, slab.Position.Z), boss, {
		mobile = mobile, flashes = not settings.ReduceFlashes(), slab = slab,
	})
	current = { kit = kit, room = room, clear = 0 }
	local ok, err = pcall(recipes[plan.key], kit)
	if not ok then
		warn("Tower ambience skipped for " .. room.Name .. ": " .. tostring(err))
		return leave(room)
	end
	kit:balance()
	kit.folder:SetAttribute("Peak", kit:peak())
	kit.folder.Parent = room
	room.Destroying:Once(function()
		leave(room)
	end)
end

local function watch(plan, art)
	local function consider(room)
		if room.Name ~= plan.mobRoom and room.Name ~= plan.courtRoom then
			return
		end
		if room:GetAttribute("Ready") then
			enter(plan, room)
		else
			room:GetAttributeChangedSignal("Ready"):Once(function()
				enter(plan, room)
			end)
		end
	end
	art.ChildAdded:Connect(consider)
	art.ChildRemoved:Connect(leave)
	for _, room in art:GetChildren() do
		consider(room)
	end
end
for _, plan in floors.Zones do
	if plan.ready and recipes[plan.key] then
		task.spawn(function()
			watch(plan, workspace:WaitForChild(plan.key .. "Art"))
		end)
	end
end

local slow, soft, motion, clock = 0, 0, 0, 0
local heartbeat = RunService.Heartbeat:Connect(function(dt)
	local active, camera = current, workspace.CurrentCamera
	if not active or not camera then
		return
	end
	local kit = active.kit
	slow += dt
	if slow >= 0.2 then
		local tier = settings.Quality()
		kit.quality = (if tier == 1 then 0.35 elseif tier == 2 then 0.65 else 1) * (if mobile then 0.62 else 1)
		kit.still = tier == 1
		kit.flashes = not settings.ReduceFlashes()
		local scene = active.room:GetAttribute("Scene")
		local fight = scene == "Wake" or scene == "Fighting"
		if fight or #CollectionService:GetTagged(WARNING) > 0 then
			active.clear = CLEAR_HOLD
		else
			active.clear = math.max(0, active.clear - slow)
		end
		kit.goals.arena = if active.clear > 0 then 0 else 1
		kit.goals.wall = if fight then 0.55 else 1
		kit.goals.sky = if fight then 0.7 else 1
		kit:update(slow, camera.CFrame.Position)
		slow = 0
	end
	-- Reduced Effects holds every moving piece at its current pose.
	if not kit.still then
		motion += dt
		if motion >= 1 / (if mobile then 24 else 45) then
			clock += motion
			kit:step(clock, motion)
			motion = 0
		end
	end
	soft += dt
	if soft >= 0.1 then
		soft = 0
		kit:glow(clock)
	end
end)
script.Destroying:Connect(function()
	heartbeat:Disconnect()
	leave()
end)
