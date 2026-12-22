-- Locomotion sounds are placed at the avatar. Hurt, respawn and aura belong to the local player.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Sound = require(script.Parent.Parent.feedback.Sound)
local Settings = require(script.Parent.Parent.feedback.Settings)

local AvatarFootsteps = {}
local M = Enum.Material
local surfaces = {
	[M.Grass] = "FootGrass", [M.LeafyGrass] = "FootGrass", [M.Ground] = "FootGrass",
	[M.Sand] = "FootSand", [M.Mud] = "FootSand", [M.Sandstone] = "FootStone",
	[M.Snow] = "FootSnow", [M.Glacier] = "FootSnow", [M.Ice] = "FootSnow",
	[M.Salt] = "FootSnow", [M.Metal] = "FootMetal", [M.CorrodedMetal] = "FootMetal",
	[M.DiamondPlate] = "FootMetal", [M.Foil] = "FootMetal",
}
-- These children of the character root are owned by Roblox’s stock character-sounds script.
local defaultNames = {
	Climbing = true, Died = true, FreeFalling = true, GettingUp = true, Jumping = true,
	Landing = true, Running = true, Splash = true, Swimming = true,
}
local stateType = Enum.HumanoidStateType

local function muteDefault(object)
	if not defaultNames[object.Name] or not (object:IsA("Sound") or object:IsA("AudioPlayer")) then
		return
	end
	-- RbxCharacterSounds updates Running.Volume during play.
	object.Volume = 0
	object:GetPropertyChangedSignal("Volume"):Connect(function()
		if object.Volume ~= 0 then
			object.Volume = 0
		end
	end)
end

local function stopLoops(slot)
	if slot.trail then slot.trail.Stop(0.1) end
	if slot.aura then slot.aura.Stop(0.1) end
	slot.trail, slot.aura = nil, nil
end

local function nearby(owner, root)
	local camera = workspace.CurrentCamera
	return owner == Players.LocalPlayer or (camera and (camera.CFrame.Position - root.Position).Magnitude <= 80)
end

function AvatarFootsteps.Start()
	local active = {}
	local localDied = false
	local function unbind(owner)
		local slot = active[owner]
		if slot then
			for _, connection in slot.connections do connection:Disconnect() end
			stopLoops(slot)
			active[owner] = nil
		end
	end
	local function bind(owner, character)
		unbind(owner)
		local humanoid = character:WaitForChild("Humanoid", 10)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if owner.Character ~= character or not humanoid or not root or active[owner] then return end
		local slot = { root = root, humanoid = humanoid, distance = 0, position = root.Position, connections = {} }
		active[owner] = slot
		for _, object in root:GetChildren() do muteDefault(object) end
		table.insert(slot.connections, root.ChildAdded:Connect(muteDefault))
		table.insert(slot.connections, humanoid.StateChanged:Connect(function(_, current)
			if humanoid.Health > 0 and nearby(owner, root) then
				if current == stateType.Jumping then
					Sound.Play("Jump", { origin = root.Position })
				elseif current == stateType.Landed then
					Sound.Play("Land", { origin = root.Position })
				end
			end
		end))
		if owner == Players.LocalPlayer then
			local health = humanoid.Health
			if localDied and health > 0 then Sound.Play("Respawn") end
			localDied = health <= 0
			table.insert(slot.connections, humanoid.HealthChanged:Connect(function(value)
				if value < health then Sound.Play("PlayerHurt") end
				localDied = value <= 0
				health = value
			end))
		end
	end
	local function watch(owner)
		owner.CharacterAdded:Connect(function(character) bind(owner, character) end)
		owner.CharacterRemoving:Connect(function() unbind(owner) end)
		if owner.Character then task.spawn(bind, owner, owner.Character) end
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(unbind)
	for _, owner in Players:GetPlayers() do watch(owner) end
	RunService.Heartbeat:Connect(function(dt)
		for owner, slot in active do
			local root, humanoid = slot.root, slot.humanoid
			local pos = root.Position
			local diff = pos - slot.position
			slot.position = pos
			if humanoid.Health <= 0 or not root:IsDescendantOf(workspace) or not nearby(owner, root) then
				stopLoops(slot)
				slot.distance = 0
				continue
			end
			local travel = Vector3.new(diff.X, 0, diff.Z).Magnitude
			local speed = travel / math.max(dt, 1 / 240)
			local running = humanoid:GetState() == stateType.Running and humanoid.FloorMaterial ~= M.Air
			local moving = running and speed > 1.5 and speed < math.max(45, humanoid.WalkSpeed * 2)
			if owner == Players.LocalPlayer and humanoid.MoveDirection.Magnitude < 0.1 then moving = false end
			if moving then
				slot.distance += travel
				if slot.distance >= 5.2 then
					slot.distance %= 5.2
					local ownStep = owner == Players.LocalPlayer
					if ownStep or (workspace.CurrentCamera.CFrame.Position - pos).Magnitude <= 32 then
						Sound.Play(surfaces[humanoid.FloorMaterial] or "FootStone", {
							origin = pos,
							volume = if ownStep then 1 else 0.25,
							rollOffMin = if ownStep then 8 else 5,
							rollOffMax = if ownStep then 90 else 32,
						})
					end
				end
			else
				slot.distance = 0
			end
			local movingTrail = moving and owner:GetAttribute("TrailEquipped")
				and (owner == Players.LocalPlayer or Settings.Get("SettingOthersCosmetics") ~= false)
			local aura = owner == Players.LocalPlayer and owner:GetAttribute("AuraEquipped")
			-- Throttle retries when the shared voice budget is full or the cue is unbound.
			local now = os.clock()
			if movingTrail then
				if slot.trail and not slot.trail.stopped then
					slot.trail.SetSpeed(math.clamp(humanoid.WalkSpeed / 16, 0.7, 1.7))
				elseif now >= (slot.nextTrail or 0) then
					slot.nextTrail = now + 0.4
					slot.trail = Sound.StartLoop("TrailLoop", { parent = root, fadeIn = 0.1, pitch = math.clamp(humanoid.WalkSpeed / 16, 0.7, 1.7) })
				end
			elseif slot.trail then
				slot.trail.Stop(0.12)
				slot.trail = nil
			end
			if aura then
				if (not slot.aura or slot.aura.stopped) and now >= (slot.nextAura or 0) then
					slot.nextAura = now + 0.4
					slot.aura = Sound.StartLoop("AuraLoop", { parent = root, fadeIn = 0.2 })
				end
			elseif slot.aura then
				slot.aura.Stop(0.15)
				slot.aura = nil
			end
		end
	end)
end

return AvatarFootsteps
