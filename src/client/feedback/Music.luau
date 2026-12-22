--!nonstrict

-- Zone titles supply field entries. The hub has no ZoneEntered receipt, so returning on foot
-- uses the same campus bounds as EncounterRewards. Home plots keep the hub music.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Floors = require(ReplicatedStorage.Shared.FloorProgression)
local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)

local Music = {}
local locationChanged = Instance.new("BindableEvent")
local location = "Hub"
local started = false

local CROSSFADE = 2.5
local START_DRUMS = 0.5
local DRUM_LINGER = 3
local SAMPLE_INTERVAL = 0.2
local RETRY_DELAY = 2
-- Christmas Fare rings out by 114.5s, followed by a near-silent tail to 116.91s.
local WINTER_RECORDING = "rbxassetid://1839855129"
local WINTER_LOOP_END = 114.5
local DRUM_GAIN = 0.68
-- Source 385984 is 128 beats in 60.952381 s. Match the pulse of steady zone
-- arrangements. Free-time sections keep the recorded groove at its own speed.
local DRUM_BPM = 126
local ZONE_PULSE =
	{ [1] = 140, [2] = 130, [3] = 96, [4] = 104, [5] = 99, [6] = 100, [7] = 133.333, [9] = 120, [10] = 145 }

local function contains(floor, position)
	if not (floor and floor:IsA("BasePart")) then
		return false
	end
	local point = floor.CFrame:PointToObjectSpace(position)
	local half = floor.Size * 0.5
	return math.abs(point.X) <= half.X and math.abs(point.Z) <= half.Z and point.Y > -8 and point.Y < 60
end

local function isGuardian(enemy)
	return enemy:GetAttribute("EnemyGuardian") == true
		or tostring(enemy:GetAttribute("EnemyId")):match("%.Guardian$") ~= nil
end

local function publishLocation(key)
	if location ~= key then
		location = key
		locationChanged:Fire(key)
	end
end

-- The first callback gives Ambience the location when it starts after Music.
function Music.ObserveLocation(callback)
	local connection = locationChanged.Event:Connect(callback)
	callback(location)
	return connection
end

local function playing(handle)
	return handle and not handle.stopped and handle.sound.Parent and handle.sound.IsPlaying
end

-- A replacement loads at zero volume beside the current track. Reentering during a fade
-- restores the outgoing handle and preserves its position without starting another copy.
function Music.CreateCrossfade(sound)
	local current, outgoing, loading
	local revision = 0
	return function(cue, volume, pitch, seconds, onReady)
		if loading then
			loading.Stop()
			loading = nil
		end
		-- An interrupted voice can still have a handle with the requested cue.
		if current and not playing(current) then
			current.Stop()
			current = nil
		end
		if outgoing and not playing(outgoing) then
			outgoing.Stop()
			outgoing = nil
		end
		if current and current.cue == cue then
			current.SetVolume(volume, seconds)
			if onReady then
				onReady(current)
			end
			return
		end

		revision += 1
		local move = revision
		local nextTrack = if outgoing and outgoing.cue == cue then outgoing else nil
		if outgoing and not nextTrack then
			outgoing.Stop()
		end
		outgoing = nil
		if not nextTrack and cue then
			nextTrack = sound.StartLoop(cue, { volume = 0, pitch = pitch })
		end

		local function beginFade()
			if revision ~= move then
				return
			end
			loading = nil
			outgoing, current = current, nextTrack
			if current then
				current.SetVolume(volume, seconds)
			end
			if onReady then
				onReady(current)
			end
			if outgoing then
				outgoing.SetVolume(0, seconds)
				task.delay(seconds, function()
					if revision == move and outgoing then
						outgoing.Stop()
						outgoing = nil
					end
				end)
			end
		end

		if nextTrack and not nextTrack.sound.IsLoaded then
			loading = nextTrack
			-- Readiness is client-local. The pending handle is canceled by the next request
			-- and is destroyed rather than leaving a failed asset parked forever.
			task.spawn(function()
				local deadline = os.clock() + 8
				while revision == move and loading == nextTrack and not nextTrack.sound.IsLoaded do
					if os.clock() >= deadline then
						loading = nil
						nextTrack.Stop()
						if onReady then
							onReady(current)
						end
						return
					end
					task.wait(0.07)
				end
				if loading == nextTrack then
					beginFade()
				end
			end)
		else
			beginFade()
		end
	end
end

function Music.Start(sound)
	local player = Players.LocalPlayer
	if not player or started then
		return
	end
	started = true

	local zone
	local receiptSeenAt
	local guardian
	local guardianAt = -math.huge
	local fieldTargetAt = -math.huge
	local wonCourt
	local dead = false
	local deathReceipt = false

	sound.Register("WinterPlaza", { bus = "Music", volume = 0.52, library = true, loop = true })
	local requestedCue
	local pending = false
	local retryAt
	local zoneCue = "HubBacking"
	local fadeTrack = Music.CreateCrossfade(sound)
	local drums
	local activeTrack
	local drumsWanted = false
	local drumsFadeAt

	local function syncDrums(handle)
		if not handle or handle.stopped or not zone or not activeTrack or activeTrack.cue ~= zoneCue then
			return
		end
		local bpm = ZONE_PULSE[zone.index]
		if bpm then
			handle.SetSpeed(bpm / DRUM_BPM)
			-- Seek the percussion only. The zone bed keeps its playhead through aggro changes.
			handle.sound.TimePosition = (activeTrack.sound.TimePosition * bpm / 60 % 4) * 60 / DRUM_BPM
		else
			handle.SetSpeed(1)
		end
	end

	local function setTrack(cue, seconds, force)
		-- Use the music system's hub/field boundary. The local scenery flag can
		-- flicker when the floor streams or the avatar jumps near the perimeter.
		if cue == "HubBacking" and not zone and workspace:GetAttribute("ChristmasActive") == true then
			cue = "WinterPlaza"
		end
		if cue == requestedCue and not force then
			if not cue or pending or (retryAt and os.clock() < retryAt) or (not retryAt and playing(activeTrack)) then
				return
			end
		end
		requestedCue = cue
		pending = true
		retryAt = nil

		local nextCue
		if cue then
			-- An unbound guardian or tension cue leaves its zone track in place. An unbound
			-- zone falls back to hub. A missing hub remains silent.
			for _, candidate in { cue, zoneCue, "HubBacking" } do
				if sound.Asset(candidate) then
					nextCue = candidate
					break
				end
			end
		end
		fadeTrack(nextCue, 1, 1, seconds, function(track)
			pending = false
			activeTrack = track
			-- A load timeout leaves the previous bed playing. Retry this request
			-- on the regular sample clock unless a newer one takes its place.
			if cue and (not playing(track) or track.cue ~= nextCue) then
				retryAt = os.clock() + RETRY_DELAY
			elseif track and track.cue == "WinterPlaza" and track.sound.SoundId == WINTER_RECORDING then
				-- Enable first so the new region applies to the already-playing voice.
				track.sound.PlaybackRegionsEnabled = true
				track.sound.PlaybackRegion = NumberRange.new(0, WINTER_LOOP_END)
			end
			if drumsWanted then
				syncDrums(drums)
			end
		end)
	end

	local function setDrums(wanted, fade, now, force)
		if wanted ~= drumsWanted then
			drumsWanted = wanted
			if wanted and drums then
				drumsFadeAt = nil
				drums.SetVolume(DRUM_GAIN, START_DRUMS)
			elseif drums then
				drums.SetVolume(0, fade)
				drumsFadeAt = now + fade
			end
			force = true
		end
		if wanted and not drums and force then
			drums = sound.StartLoop("CombatLayer", { fadeIn = START_DRUMS, volume = DRUM_GAIN })
			local handle = drums
			if handle then
				if handle.sound.IsLoaded then
					syncDrums(handle)
				else
					handle.sound.Loaded:Once(function()
						if drums == handle and drumsWanted then
							syncDrums(handle)
						end
					end)
				end
			end
		elseif drumsFadeAt and now >= drumsFadeAt then
			drums.Stop()
			drums, drumsFadeAt = nil, nil
		end
	end

	local upperFloor
	local function selectZone(def, inHomePlot)
		zone = def
		zoneCue = if def then "MusicZone" .. def.index else "HubBacking"
		publishLocation(if def then def.key elseif inHomePlot then "HomePlot" else "Hub")
	end

	local function beginDeath()
		if dead then
			return
		end
		dead = true
		guardian, wonCourt = nil, nil
		guardianAt, fieldTargetAt = -math.huge, -math.huge
		setTrack(nil, 0.12, true)
		setDrums(false, 0.08, os.clock())
	end

	local function respawn(character)
		dead, deathReceipt = false, false
		receiptSeenAt = nil
		selectZone(nil, false)
		setTrack(zoneCue, 0.5)
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 5)
			if humanoid and humanoid:IsA("Humanoid") and player.Character == character then
				humanoid.Died:Once(function()
					if player.Character == character then
						beginDeath()
					end
				end)
				if humanoid.Health <= 0 then
					beginDeath()
				end
			end
		end)
	end

	-- Stings have their own bindings. Never randomize between unrelated events.
	for _, cue in { "MusicFxDiscovery", "MusicFxFailure", "MusicFxMystery" } do
		sound.Register(cue, { bus = "Music", volume = 0.48, minGap = 4, library = true })
	end
	local discovered = {}
	local shrineSeen = false
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if not dead and not shrineSeen and CollectionService:HasTag(prompt, "PetShrinePrompt") then
			shrineSeen = true
			sound.Play("MusicFxMystery")
		end
	end)

	local function onReceipt(receipt)
		if type(receipt) ~= "table" then
			return
		end
		if receipt.kind == "ZoneEntered" and not dead then
			local def = Roster.ZoneByKey[receipt.zoneKey]
			if def then
				if zone ~= def then
					guardian, wonCourt = nil, nil
					guardianAt, fieldTargetAt = -math.huge, -math.huge
					setDrums(false, 0.2, os.clock())
				end
				receiptSeenAt = os.clock()
				selectZone(def, false)
				if not discovered[def.key] then
					discovered[def.key] = true
					if def.index > 1 then
						sound.Play("MusicFxDiscovery")
					end
				end
				if not guardian then
					setTrack(zoneCue, CROSSFADE)
				end
			end
		elseif
			receipt.kind == "Teleport"
			and not dead
			and (receipt.reason == "Beacon" or receipt.reason == "Capacity")
		then
			guardian, wonCourt = nil, nil
			guardianAt, fieldTargetAt = -math.huge, -math.huge
			selectZone(nil, false)
			setTrack(zoneCue, CROSSFADE)
			setDrums(false, 0.2, os.clock())
		elseif receipt.kind == "Death" and not deathReceipt then
			deathReceipt = true
			beginDeath()
			if (tonumber(receipt.lost) or 0) == 0 then
				sound.Play("DefeatSting")
			end -- W4's PackLoss supplies the same phrase if a revealed pack was lost.
		elseif receipt.kind == "Notice" and not dead and receipt.code == "GateLocked" then
			sound.Play("MusicFxFailure")
		elseif receipt.kind == "Reborn" then
			sound.Play("RebirthSting")
		end
	end

	local function inHub(world, position)
		local hub = world:FindFirstChild("Hub")
		if not hub then
			return false, false
		end
		local plots = hub:FindFirstChild("Plots")
		if plots then
			for _, plot in plots:GetChildren() do
				if plot:GetAttribute("OwnerUserId") == player.UserId then
					local atPlot = contains(plot:FindFirstChild("PlotApron"), position)
						or contains(plot:FindFirstChild("PenFloor"), position)
					if atPlot then
						return true, true
					end
					break
				end
			end
		end
		return contains(hub:FindFirstChild("CampusFloor"), position), false
	end

	local function update(now)
		if dead then
			setDrums(false, 0, now)
			return
		end

		-- The Yard stages its own loops. Higher rooms use the replicated floor
		-- even before their interiors stream in or a field receipt arrives.
		local floor = player:GetAttribute("TowerFloor") or 0
		local pair = Floors.Zone(floor)
		if pair and pair.index > 1 then
			local def = Roster.Zones[pair.index]
			if upperFloor ~= floor or zone ~= def then
				upperFloor = floor
				guardian, wonCourt = nil, nil
				guardianAt, fieldTargetAt = -math.huge, -math.huge
				selectZone(def, false)
			end
			local stage = player:GetAttribute("TowerStage")
			local fight = floor == pair.bossFloor and stage ~= "Victory" and stage ~= "FirstWin"
			setDrums(false, 0.2, now)
			setTrack(if fight then "GuardianMusicZone" .. pair.index else pair.music, 0.65)
			return
		elseif upperFloor then
			upperFloor = nil
			selectZone(nil, false)
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local world = workspace:FindFirstChild("WorldReview")
		local inCourt = false
		if world and root and root:IsA("BasePart") then
			local atHub, atPlot = inHub(world, root.Position)
			-- Allow the receipt and character position to arrive on separate replication steps.
			if atHub and (not receiptSeenAt or now - receiptSeenAt > SAMPLE_INTERVAL * 2) then
				fieldTargetAt = -math.huge
				selectZone(nil, atPlot)
			elseif zone then
				local regions = world:FindFirstChild("Regions")
				local region = regions and regions:FindFirstChild(zone.key)
				local court = region and region:FindFirstChild("Court")
				inCourt = court ~= nil and contains(court:FindFirstChild("Floor"), root.Position)
			end
		end

		local targetGuardian
		local fieldTargeted = false
		if zone then
			for _, enemy in CollectionService:GetTagged("BatEnemy") do
				if
					enemy:GetAttribute("EnemyTargetUserId") == player.UserId
					and enemy:GetAttribute("EnemyZone") == zone.key
					and enemy:GetAttribute("EnemyDefeated") ~= true
				then
					if isGuardian(enemy) then
						targetGuardian = enemy
					else
						fieldTargeted = true
					end
				end
			end
		end
		if fieldTargeted then
			fieldTargetAt = now
		end
		if not inCourt then
			wonCourt = nil
		end

		if zone and guardian and guardian:GetAttribute("EnemyDefeated") == true then
			guardian, wonCourt = nil, zone
			fieldTargetAt = -math.huge
			sound.Play("VictorySting")
		elseif not targetGuardian and (not inCourt or now - guardianAt >= DRUM_LINGER) then
			guardian = nil
		end
		if targetGuardian then
			guardianAt = now
			if guardian ~= targetGuardian then
				guardian, wonCourt = targetGuardian, nil
				sound.Duck("Music", 0.45, 0.1, 0.8, 0.5)
			end
		end

		local cue = zoneCue
		if guardian then
			cue = "GuardianMusicZone" .. zone.index
		elseif zone and inCourt and wonCourt ~= zone then
			local actors = workspace:FindFirstChild("EnemyActors")
			local folder = actors and actors:FindFirstChild(zone.key)
			local anchor = folder and folder:FindFirstChild("ChallengeAnchor")
			local challenge = anchor and anchor:FindFirstChildOfClass("ProximityPrompt")
			if challenge and challenge.Enabled then
				cue = "GuardianTension"
			end
		end
		setTrack(cue, if guardian then 0.5 else CROSSFADE)
		local fightLayer = zone ~= nil and cue == zoneCue and now - fieldTargetAt < DRUM_LINGER
		setDrums(fightLayer, if guardian then 0.2 else 0.5, now)
	end

	workspace:GetAttributeChangedSignal("ChristmasActive"):Connect(function()
		if not dead and not zone then
			setTrack(zoneCue, 0.6)
		end
	end)
	player.CharacterAdded:Connect(respawn)
	if player.Character then
		respawn(player.Character)
	else
		setTrack(zoneCue, 0.5)
	end
	local sampleAge = 0
	RunService.Heartbeat:Connect(function(dt)
		sampleAge += dt
		if sampleAge >= SAMPLE_INTERVAL then
			sampleAge = 0
			update(os.clock())
		end
	end)

	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild(Contract.Folder)
		local receipt = net:WaitForChild(Contract.Remote)
		receipt.OnClientEvent:Connect(onReceipt)
		net.AttributeChanged:Connect(function(name)
			if name == "SoundCombatLayer" and drumsWanted then
				setDrums(true, 0, os.clock(), true)
			elseif
				name == "Sound" .. (requestedCue or "")
				or name == "Sound" .. zoneCue
				or name == "SoundHubBacking"
			then
				if not dead then
					setTrack(requestedCue or zoneCue, CROSSFADE, true)
				end
			end
		end)
	end)
end

return Music
