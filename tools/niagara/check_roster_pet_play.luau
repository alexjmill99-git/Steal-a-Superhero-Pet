-- Studio Play client fixture. Seed an owned, equipped Lv5 kit through EchowingStudioBridge first.
-- Use the same RequestCast packet as the normal input controller. Listen to the real FX remote,
-- then verify that the attached source, temporary geometry and approved image all rendered.
return function(species, reduced, aim)
	local RunService = game:GetService("RunService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HttpService = game:GetService("HttpService")
	local ContentProvider = game:GetService("ContentProvider")
	local player = game:GetService("Players").LocalPlayer
	assert(RunService:IsStudio() and RunService:IsClient() and player, "Run on the Studio Play client")
	assert(player:GetAttribute("BatKit") == species, "Seed the requested pet first")
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local roster = require(ReplicatedStorage.Shared.Pets.Starters)
	local sheets = require(ReplicatedStorage.Shared.Pets.RosterNiagaraSheets)
	local kit = roster.ById[species]
	assert(kit and #kit.Moves == 5, "The selected kit needs five registered moves")
	local token = player:GetAttribute("BatCombatSession")
	local result = { species = species, reduced = reduced, stages = {}, loadFailures = {}, char = {}, pet = {}, rejects = {} }
	local images = {}
	local live = workspace:WaitForChild("EchowingCompanions", 4)
	if live then
		local id = species .. "_" .. player.UserId
		local rig = live:WaitForChild(id, 3)
		local decal = rig and rig:FindFirstChildWhichIsA("Decal", true)
		result.rig = rig ~= nil and rig:FindFirstChild("CastOrigin", true) ~= nil
		result.rigFace = decal ~= nil and decal.Texture ~= ""
		if decal then
			table.insert(images, decal)
		end
	end
	for _, move in kit.Moves do
		local sheet = assert(sheets[move.id], "Missing approved bake for " .. move.id)
		local test = Instance.new("ImageLabel")
		test.Image = sheet.texture
		table.insert(images, test)
	end
	ContentProvider:PreloadAsync(images, function(asset, status)
		if status ~= Enum.AssetFetchStatus.Success then
			table.insert(result.loadFailures, asset .. ": " .. status.Name)
		end
	end)
	for _, test in images do
		if test:IsA("ImageLabel") then
			test:Destroy()
		end
	end
	local old = player:GetAttribute("ReducedEffects")
	player:SetAttribute("ReducedEffects", reduced)
	local events = net.CastFX.OnClientEvent:Connect(function(kind, data)
		if data.ownerId ~= player.UserId and data.token ~= token then
			return
		end
		if kind == "CastRejected" and data.action then
			result.rejects[data.action] = data.reason
		elseif data.kit == species and (kind == "CastReleased" or kind == "CastResolved") then
			local seen = if data.actor == "Player" then result.char else result.pet
			local entry = seen[data.action] or {}
			seen[data.action] = entry
			if kind == "CastReleased" then
				entry.released = true
			elseif not entry.outcome or data.outcome == "enemy" then
				entry.outcome = data.outcome
			end
		end
	end)
	local sample = RunService.RenderStepped:Connect(function()
		local container = workspace:FindFirstChild("RosterPetCasts")
		for _, cast in if container then container:GetChildren() else {} do
			if cast:GetAttribute("OwnerUserId") ~= player.UserId or not roster.ByAction[cast.Name]
				or roster.ByAction[cast.Name].Id ~= species
			then
				continue
			end
			local actor = if cast:GetAttribute("Caster") == "Player" then "char" else "pet"
			local action = cast.Name .. ":" .. actor
			local stages = result.stages[action] or {}
			result.stages[action] = stages
			for _, p in cast:GetDescendants() do
				if not p:IsA("BasePart") then
					continue
				end
				if p.Name == "NiagaraBake" then
					local image = p:FindFirstChild("NiagaraFrame", true)
					local stage = p:GetAttribute("BakedStage")
					if stage and image and image.IsLoaded then
						stages[stage] = true
					end
				elseif p.Transparency < 0.88 then
					stages.geometry = true
				end
			end
		end
	end)
	local ok, err = pcall(function()
		for slot in kit.Moves do
			assert(token == player:GetAttribute("BatCombatSession"), "Combat session changed during the test")
			net.RequestCast:FireServer({
				token = token, sequence = slot, slot = slot, aim = aim,
				revision = player:GetAttribute("BatRevision"),
				lifeGeneration = player:GetAttribute("BatLifeGeneration"),
				zoneGeneration = player:GetAttribute("BatZoneGeneration"),
			})
			task.wait(0.60)
		end
		local deadline = os.clock() + 5.4
		repeat
			RunService.Heartbeat:Wait()
			local complete = true
			for _, move in kit.Moves do
				for _, actor in { "char", "pet" } do
					local outcome = result[actor][move.id]
					local frames = result.stages[move.id .. ":" .. actor]
					complete = complete and outcome and outcome.outcome and frames and frames.decay
				end
			end
			if complete then
				break
			end
		until os.clock() >= deadline
	end)
	events:Disconnect()
	sample:Disconnect()
	player:SetAttribute("ReducedEffects", old)
	assert(ok, tostring(err))
	return HttpService:JSONEncode(result)
end
