-- Shared field mobs, personal guardians and same-zone spectator ghosts.
-- The server simulates physical bodies, chooses the
-- victim and resolves every beat. No target, position or hit is sent upstream.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PersonalEnemies = {}
local BODY = "PersonalEnemyBody"
local views = {}
local started = false

local function remove(body)
	local rec = views[body]
	if rec then
		views[body] = nil
		rec.connection:Disconnect()
		rec.model:Destroy()
	end
end

local function attach(body, template, parent, ghost)
	if views[body]
		or not body:IsDescendantOf(Workspace) or not body.PrimaryPart then
		return
	end
	local model = template:Clone()
	local scale = body:GetAttribute("EnemyScale")
	if scale then
		model:ScaleTo(model:GetScale() * scale)
	end
	local floor = body:GetAttribute("EnemyTowerFloor")
	if floor == 1 or floor == 2 then
		local wardrobe = require(Workspace.Tower.Systems.YardProduction.YardGuardian)
		wardrobe.Dress(model, template.Name, template.Parent:FindFirstChild("YardCustodian"))
	end
	model.Name = body.Name
	local root = model:FindFirstChild("HumanoidRootPart")
	local hull = model:FindFirstChild("EnemyQueryHull")
	model.PrimaryPart = root
	root.Anchored = true
	local appearance = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Humanoid") then
			-- The presentation rig follows the server body. A running state
			-- machine restores torso/limb collisions even after a defeat.
			item.EvaluateStateMachine = false
		elseif item:IsA("BasePart") then
			item.CollisionGroup = "EnemyRig" -- EnemyService excludes PlayerAvatar
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			if ghost then
				item.CastShadow = false
			end
		end
		if item:IsA("BasePart") or item:IsA("Decal") then
			appearance[item] = item:GetAttribute("EnemyBaseTransparency") or item.Transparency
		end
	end
	local function visibility()
		local shown = body:GetAttribute("EnemyVisible") ~= false
		for part, base in appearance do
			part.Transparency = if not shown then 1 elseif ghost then 0.6 + base * 0.4 else base
		end
		hull.CanQuery = not ghost and shown and body:GetAttribute("EnemyDefeated") ~= true
	end
	for key, value in body:GetAttributes() do
		model:SetAttribute(key, value)
	end
	if ghost then
		model:SetAttribute("EnemyId", body:GetAttribute("EnemyId") .. "@" .. body:GetAttribute("EncounterOwner"))
	end
	visibility()
	local rec = { model = model, root = root }
	rec.connection = body.AttributeChanged:Connect(function(key)
		model:SetAttribute(key, body:GetAttribute(key))
		if key == "EnemyVisible" or key == "EnemyDefeated" then
			visibility()
		end
	end)
	views[body] = rec
	model:PivotTo(body.PrimaryPart.CFrame)
	if not ghost and floor==2 and template.Name=="YardCustodian" then
		require(Workspace.Tower.Systems.YardProduction.YardGuardian).Receive(model)
	end
	model.Parent = parent
	-- Parenting a humanoid can flip its torso back to collidable once.
	for item in appearance do
		if item:IsA("BasePart") and item.CanCollide then
			item.CanCollide = false
		end
	end
	-- Spectators animate but never register with targeting, warnings or health plates.
	CollectionService:AddTag(model, if ghost then "SpectatorGuardian" else "BatEnemy")
end

local function bindWarnings(net)
	local active = {}
	local folder = Instance.new("Folder")
	folder.Name = "EnemyWarnings"
	folder.Parent = Workspace
	local warnings = require(net:WaitForChild("EnemyWarnings"))
	local function clear(id)
		local rec = active[id]
		if rec then
			rec.folder:Destroy()
			active[id] = nil
		end
	end
	net:WaitForChild("EnemyFX").OnClientEvent:Connect(function(kind, data)
		local id = data.enemyId
		local rec = active[id]
		if kind == "Warning" then
			clear(id)
			local now = Workspace:GetServerTimeNow()
			if now >= data.endAt then
				return
			end
			rec = warnings.Add(folder, data.footprints, now, data.impactAt, data)
			rec.generation, rec.seq, rec.endAt = data.generation, data.seq, data.endAt
			-- A late Stagger packet can follow the first estimated deadline.
			-- Keep the original red plate until the matching Impact or cancel.
			-- The grace is only a lost-message cleanup bound, never a new beat.
			if id == "RelayGrove.Guardian" and (
				data.move == "RelayMarshal.SemaphoreLane"
				or data.move == "RelayMarshal.ShutterFlash"
				or data.move == "RelayMarshal.RallyDisc"
			) then
				rec.deliveryGrace = 0.20
			end
			active[id] = rec
		elseif rec and data.generation == rec.generation and data.seq == rec.seq then
			if kind == "Impact" then
				for _, sub in rec.byBeat[data.beat] or {} do
					sub:Destroy()
				end
				rec.byBeat[data.beat] = nil
				if not next(rec.byBeat) then
					clear(id)
				end
			elseif kind == "Canceled" then
				clear(id)
			elseif kind == "WarningDelay" then
				rec.endAt = data.endAt
				for _, part in rec.folder:GetDescendants() do
					local endsAt = part:GetAttribute("WarningEndsAt")
					if endsAt then
						part:SetAttribute("WarningEndsAt", endsAt + data.seconds)
					end
				end
			end
		elseif kind == "Defeated" and rec and rec.generation == data.generation then
			clear(id)
		end
	end)
	RunService.Heartbeat:Connect(function()
		local now = Workspace:GetServerTimeNow()
		for id, rec in active do
			if now >= rec.endAt + (rec.deliveryGrace or 0) then
				clear(id)
			end
		end
	end)
end

function PersonalEnemies.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EnemyNet")
	task.spawn(bindWarnings, net)
	local looks = net:WaitForChild("Looks")
	local actors = Workspace:WaitForChild("EnemyActors")
	local localFolder = Instance.new("Folder")
	localFolder.Name = "LocalEnemies"
	localFolder.Parent = actors
	local player = Players.LocalPlayer
	local watched = {}
	local function refresh(body)
		local owner = body:GetAttribute("EncounterOwner")
		local ghost = owner ~= 0 and owner ~= player.UserId
		if ghost and not (body:GetAttribute("EnemyGuardian")
			and body:GetAttribute("EnemyZone") == player:GetAttribute("BatCombatZone")
			and (not body:GetAttribute("EnemyTowerFloor")
				or body:GetAttribute("EnemyTowerFloor") == player:GetAttribute("TowerFloor"))
			and body:GetAttribute("EnemyTargetUserId") == owner
			and not body:GetAttribute("EnemyDefeated")) then
			remove(body)
			return
		end
		local key = body:GetAttribute("EnemyTemplate")
		local template = key and looks:FindFirstChild(key)
		if template then
			attach(body, template, localFolder, ghost)
		end
	end
	local function add(body)
		if not watched[body] and body:GetAttribute("EnemyGuardian") then
			watched[body] = body.AttributeChanged:Connect(function(key)
				if key == "EnemyTargetUserId" or key == "EnemyDefeated" then
					refresh(body)
				end
			end)
		end
		refresh(body)
	end
	CollectionService:GetInstanceAddedSignal(BODY):Connect(add)
	CollectionService:GetInstanceRemovedSignal(BODY):Connect(function(body)
		if watched[body] then
			watched[body]:Disconnect()
			watched[body] = nil
		end
		remove(body)
	end)
	local function refreshGuardians()
		for body in watched do
			refresh(body)
		end
	end
	player:GetAttributeChangedSignal("BatCombatZone"):Connect(refreshGuardians)
	player:GetAttributeChangedSignal("TowerFloor"):Connect(refreshGuardians)
	looks.ChildAdded:Connect(function(template)
		for _, body in CollectionService:GetTagged(BODY) do
			if body:GetAttribute("EnemyTemplate") == template.Name then
				add(body)
			end
		end
	end)
	for _, body in CollectionService:GetTagged(BODY) do
		add(body)
	end
	RunService.PreSimulation:Connect(function()
		for body, rec in views do
			if body.PrimaryPart then
				rec.root.CFrame = body.PrimaryPart.CFrame
			else
				remove(body)
			end
		end
	end)
end

return PersonalEnemies
