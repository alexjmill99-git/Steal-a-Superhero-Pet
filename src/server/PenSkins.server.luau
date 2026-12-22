--!strict
-- Publishes each plot's skin and badges. A win earned on this visit waits until its owner is home,
-- so they always see their own pen change.
local Players = game:GetService("Players")
local PenSkins = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PenSkins"))
local Roles = require(script.Parent:WaitForChild("managers"):WaitForChild("PetRoleManager"))

local HOME = Vector3.new(34, 40, 48) -- half extents around the pen, including the lift and arrival pad
local WARM = 2.5 -- seconds for clients to build the next skin before it is shown
local shown: { [Model]: { owner: number, mask: number, next: number?, wonAt: number } } = {}

local function plotFolder(): Instance?
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	return hub and hub:FindFirstChild("Plots")
end

local function isHome(plot: Model, player: Player): boolean
	local floor = plot:FindFirstChild("PenFloor")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not floor or not floor:IsA("BasePart") or not root or not root:IsA("BasePart") then
		return false
	end
	local offset = floor.CFrame:PointToObjectSpace(root.Position)
	return math.abs(offset.X) < HOME.X and math.abs(offset.Y) < HOME.Y and math.abs(offset.Z) < HOME.Z
end

local function publish(plot: Model, mask: number, celebrate: boolean)
	local best = PenSkins.Best(mask)
	local kit = best and best.kit
	local changed = plot:GetAttribute("PenSkin") ~= kit
	plot:SetAttribute("PenSkinAt", if celebrate and changed and kit then workspace:GetServerTimeNow() + 0.6 else nil)
	plot:SetAttribute("PenSkinNext", nil)
	plot:SetAttribute("PenClears", mask)
	plot:SetAttribute("PenSkin", kit)
end

local function refresh(plot: Model)
	local owner = plot:GetAttribute("OwnerUserId")
	local player = if type(owner) == "number" then Players:GetPlayerByUserId(owner) else nil
	local state = shown[plot]
	if not player then
		if state then
			shown[plot] = nil
			publish(plot, 0, false)
		end
		return
	end
	if state and state.owner ~= player.UserId then
		shown[plot] = nil
		state = nil
		publish(plot, 0, false)
	end
	-- TowerProfile is nil until the saved profile has loaded.
	if not Roles.TowerProfile(player) then
		return
	end
	local mask = PenSkins.Mask(function(id)
		return Roles.HasClear(player, id)
	end)
	if not state then
		shown[plot] = { owner = player.UserId, mask = mask, wonAt = 0 }
		publish(plot, mask, false)
	elseif state.mask ~= mask then
		if state.next ~= mask then
			local best = PenSkins.Best(mask)
			state.next, state.wonAt = mask, os.clock()
			plot:SetAttribute("PenSkinNext", best and best.kit)
		end
		if mask < state.mask or (os.clock() - state.wonAt > WARM and isHome(plot, player)) then
			state.mask, state.next = mask, nil
			publish(plot, mask, true)
		end
	end
end

while true do
	local folder = plotFolder()
	if folder then
		for _, plot in folder:GetChildren() do
			if plot:IsA("Model") then
				refresh(plot)
			end
		end
	end
	task.wait(0.5)
end
