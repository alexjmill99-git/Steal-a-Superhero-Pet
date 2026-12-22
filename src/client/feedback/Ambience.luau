--!nonstrict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Music = require(script.Parent.Music)

local Ambience = {}
local started = false
local FADE = 2
local EMITTER_TAG = "AmbienceEmitter"

local function sourcePosition(source)
	if source:IsA("Attachment") then
		return source.WorldPosition
	elseif source:IsA("BasePart") then
		return source.Position
	end
end

-- Match stable part names in the streamed world. The placement tool uses this
-- same table, so rebuilding a region needs no saved world edits or coordinates.
local landmarks = {
	Hub = { InteractionRing = "HubStalls", Category = "HubBoards" },
	CalibrationYard = { Axle = true },
	RelayGrove = { SignalPearl = true, Current = "loop" },
	SunwellBasin = { SunTalus = true },
	RimeArray = { GlacialQuartz = true },
	CinderWorks = { VentHousingGlow = "both" },
	ReclaimYard = { FilterTankGlow = "both" },
	ConductorTerrace = { MastCollision = "both" },
	BulwarkSpan = { Coals = "loop", BrazierCoals = "loop", Banner = true, WallBanner = true },
	MeridianReach = { OrreryRingInner = "clock" },
	SealSpire = { SealSpireLandmark = true },
}

function Ambience.Place(part)
	if not part:IsA("BasePart") then
		return
	end
	local field = part:FindFirstAncestor("Field") or part:FindFirstAncestor("Court")
	local vendor = not field and part:FindFirstAncestor("VendorCourt")
	local region = (field or vendor) and (field or vendor).Parent
	local key = region and region.Name
	local map = landmarks[key]
	if not map then
		return
	end
	local role = map[(part.Name:gsub("[-_%d]+$", ""))]
	if not role then
		return
	end
	local function attach(cue, loop, near, far, gain)
		local name = "Source_" .. cue
		if part:FindFirstChild(name) then
			return
		end
		local source = Instance.new("Attachment")
		source.Name = name
		source:SetAttribute("AmbienceZone", key)
		source:SetAttribute("AmbienceCue", cue)
		source:SetAttribute("AmbienceLoop", loop)
		source:SetAttribute("AmbienceMinDistance", near)
		source:SetAttribute("AmbienceMaxDistance", far)
		source:SetAttribute("AmbienceVolume", gain)
		source:SetAttribute("AmbiencePitch", if key == "SealSpire" then 1.1 else 1)
		source.Parent = part
		CollectionService:AddTag(source, EMITTER_TAG)
	end
	if vendor then
		attach("AmbienceSpot" .. role, false, 10, 38, 0.35)
		return
	end
	local index = Roster.ZoneByKey[key].index
	if role == "clock" then
		attach("AmbienceSpotZone9", true, 35, 125, 0.8)
		return
	end
	if role == "loop" or role == "both" then
		attach("AmbienceEmitterZone" .. index, true, 14, 72, 0.75)
	end
	if role ~= "loop" then
		attach("AmbienceSpotZone" .. index, false, 22, if index == 10 then 155 else 100, 0.8)
	end
end

function Ambience.Start(sound)
	local player = Players.LocalPlayer
	if not player or started then
		return
	end
	started = true

	local random = Random.new()
	local location
	local fadeBed = Music.CreateCrossfade(sound)
	local spotRevision = 0
	local emitters = {}

	local function updateBed()
		local def = Roster.ZoneByKey[location]
		-- Leave space for music and player actions at the hub and home plots.
		if not def then
			fadeBed(nil, 0, 1, FADE)
			return
		end
		fadeBed("AmbienceBedZone" .. def.index, 1, 1, FADE)
	end

	local function bindEmitter(source)
		if emitters[source] or not sourcePosition(source) then
			return
		end
		local cue = source:GetAttribute("AmbienceCue")
		if type(cue) ~= "string" then
			return
		end
		if not sound.Cues()[cue] then
			sound.Register(cue, { bus = "Ambience", volume = 0.6, minGap = 1, library = true })
		end
		emitters[source] = true
	end

	CollectionService:GetInstanceAddedSignal(EMITTER_TAG):Connect(bindEmitter)
	CollectionService:GetInstanceRemovedSignal(EMITTER_TAG):Connect(function(source)
		emitters[source] = nil
	end)
	for _, source in CollectionService:GetTagged(EMITTER_TAG) do
		bindEmitter(source)
	end
	task.spawn(function()
		local world = workspace:WaitForChild("WorldReview")
		world.DescendantAdded:Connect(Ambience.Place)
		for _, part in world:GetDescendants() do
			Ambience.Place(part)
		end
	end)

	-- Many vents share one recording. Track the nearest audible fixture per
	-- cue, retaining its loop and playhead as the avatar moves down the field.
	local active = {}
	local function nearby(loop)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local nearest = {}
		if not root then
			return nearest
		end
		for source in emitters do
			if
				source:GetAttribute("AmbienceZone") ~= location
				or (source:GetAttribute("AmbienceLoop") == true) ~= loop
				or not source:IsDescendantOf(workspace)
			then
				continue
			end
			local origin = sourcePosition(source)
			local distance = (root.Position - origin).Magnitude
			local far = math.max(1, tonumber(source:GetAttribute("AmbienceMaxDistance")) or 70)
			local cue = source:GetAttribute("AmbienceCue")
			if distance <= far and type(cue) == "string" and (not nearest[cue] or distance < nearest[cue].distance) then
				nearest[cue] = {
					cue = cue,
					distance = distance,
					origin = origin,
					volume = tonumber(source:GetAttribute("AmbienceVolume")) or 1,
					pitch = tonumber(source:GetAttribute("AmbiencePitch")) or 1,
					rollOffMin = math.clamp(tonumber(source:GetAttribute("AmbienceMinDistance")) or 10, 0, far),
					rollOffMax = far,
				}
			end
		end
		return nearest
	end

	local function updateLoops()
		local nearest = nearby(true)
		for cue, handle in active do
			if not nearest[cue] or handle.stopped then
				handle.Stop(0.4)
				active[cue] = nil
			end
		end
		for cue, point in nearest do
			local handle = active[cue]
			if handle then
				handle.SetPosition(point.origin)
			else
				point.fadeIn = 0.4
				active[cue] = sound.StartLoop(cue, point)
			end
		end
	end

	local function playSpot()
		-- Vendor rings and leaderboard signs are closer together than their
		-- rolloff ranges. Sound the nearer landmark even in the overlap.
		local closest
		for cue, point in nearby(false) do
			if (not closest or point.distance < closest.distance) and sound.Asset(cue) then
				closest = point
			end
		end
		if closest then
			sound.Play(closest.cue, closest)
		end
	end

	task.spawn(function()
		while started do
			task.wait(0.35)
			updateLoops()
		end
	end)

	local function scheduleSpot(revision)
		if location == "HomePlot" then
			return
		end
		local delaySeconds = if location == "Hub" then random:NextNumber(35, 60) else random:NextNumber(8, 20)
		task.delay(delaySeconds, function()
			if spotRevision == revision then
				playSpot()
				scheduleSpot(revision)
			end
		end)
	end

	Music.ObserveLocation(function(key)
		location = key
		updateBed()
		updateLoops()
		spotRevision += 1
		scheduleSpot(spotRevision)
	end)

	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild(Contract.Folder)
		net.AttributeChanged:Connect(function(name)
			if name:sub(1, #"SoundAmbienceBed") == "SoundAmbienceBed" then
				updateBed()
			end
		end)
	end)
end

return Ambience
