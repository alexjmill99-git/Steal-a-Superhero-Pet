--!nonstrict

-- World presenter (build/phases/15a §3, §5, §6; catalog W1, W2, W3, T3, C6; stage plans
-- D:\Roblox\SuperheroPets\feedback\stage-plans\progress-travel.md and combat.md).
--
-- Every effect here pairs a Niagara-bound template (VfxPlayer, FeedbackVFX library) with temporary
-- noncolliding geometry that expires with its cast:
--   W1 beacon     looping FB_Travel_PortalSwirl at every return beacon the player can use, plus a
--                 bouncing arrow (stud-sized BillboardGui, MaxDistance 36, interaction-prompt role).
--                 Where RewardProps presents the beacon (model attribute LocalPresenter) the loop and
--                 arrow wait for its PortalShown attribute, set when the portal has grown in.
--   W1 Teleport   FB_Travel_TeleportCore and a ring at the departure point and PortalWhoosh. The
--                 avatar is left alone: A 02:49.9-02:50.9 shows it standing unchanged at the portal
--                 until the wash. The ScreenFx slice draws the white wash on the same receipt.
--   W2 gate       looping FB_Travel_GateRunes on each open forward gate barrier.
--   T3 GateOpened FB_Travel_GateOpenPulse plus a brass-to-parchment ring and a light column.
--   W3 training   FB_Station_RepPuff per rep (at most one per 0.25 s) and an ice ring at the feet;
--                 FB_Station_DismountShock plus two shock rings when BatTraining goes true to false.
--   C6 Death      FB_Combat_DeathBurst, a pale Highlight on the avatar, a double ring shell.
--
-- Ring shells are hollow (a circle of thin Neon segments), so they never tint a ground warning
-- they cross. All geometry is anchored, CanCollide / CanQuery / CanTouch false.
--
-- Presenter only: Present(receipt), DebugState(), plus RingShell and GroundPoint for other
-- feedback code (EnemyPlates uses them for the guardian K.O. ring).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local feedback = script.Parent
local Flags = require(feedback:WaitForChild("Flags"))
local Settings = require(feedback:WaitForChild("Settings"))
local Sound = require(feedback:WaitForChild("Sound"))
local VfxTemplates = require(feedback:WaitForChild("VfxTemplates"))
local VfxPlayer = require(feedback.Parent:WaitForChild("controllers"):WaitForChild("VfxPlayer"))

local player = Players.LocalPlayer
local C = Contract.Colors

local World = {}

local RETURN_TAG = "BatYardReturnPrompt"
local BARRIER_TAG = "EncounterGateBarrier"
local LOOP_RANGE = 120 -- studs from the avatar within which loops run
local ARROW_MAX_DISTANCE = 36 -- interaction prompt visual role (phases/03 world UI table)
local ARROW_STUDS = Vector2.new(1.6, 2.3)
local REP_GAP = 0.25
local MAX_SHELLS = 24

local started = false
local worldFolder
local beacons = {} -- [prompt] = { part, zone, handle, quality, arrow, arrowBase }
local gates = {} -- [barrier] = { zone, handle, quality }
local lastTrainOrigin
local lastRepAt = -math.huge
local wasTraining = false
local counts = { teleports = 0, deaths = 0, gateOpened = 0, reps = 0, dismounts = 0 }

-- ── Helpers ────────────────────────────────────────────────────────────────────────────────────────

local function folder()
	if worldFolder and worldFolder.Parent then
		return worldFolder
	end
	worldFolder = Workspace:FindFirstChild("FeedbackWorld")
	if not worldFolder then
		worldFolder = Instance.new("Folder")
		worldFolder.Name = "FeedbackWorld"
		worldFolder.Parent = Workspace
	end
	return worldFolder
end

local function listed(attribute: string, zone): boolean
	local list = player:GetAttribute(attribute)
	return type(list) == "string"
		and type(zone) == "string"
		and string.find("," .. list .. ",", "," .. zone .. ",", 1, true) ~= nil
end

local function rootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function quality(): number
	return Settings.Quality()
end

local function play(name: string, cframe: CFrame, options)
	options = options or {}
	options.quality = options.quality or quality()
	return VfxPlayer.Play(name, cframe, options)
end

-- Ground point under `position`, ignoring the avatar and feedback geometry.
function World.GroundPoint(position: Vector3, fallbackDrop: number?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder() }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local live = Workspace:FindFirstChild("EchowingVFXLive")
	if live then
		table.insert(ignore, live)
	end
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), params)
	if result then
		return result.Position
	end
	return position - Vector3.new(0, fallbackDrop or 3, 0)
end

-- ── Temporary geometry (one Heartbeat while any is alive) ──────────────────────────────────────────

local active = {} -- { parts, start, delay, life, update, hidden }
local stepConnection

local function destroyFx(fx)
	for _, item in fx.parts do
		item:Destroy()
	end
end

local function step()
	local clock = os.clock()
	for index = #active, 1, -1 do
		local fx = active[index]
		local t = (clock - fx.start - fx.delay) / fx.life
		if t >= 1 or not fx.parts[1].Parent then
			destroyFx(fx)
			table.remove(active, index)
		elseif t >= 0 then
			fx.update(t, fx.parts)
		end
	end
	if #active == 0 and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

local function spawnFx(parts, delay: number, life: number, update)
	if #active >= MAX_SHELLS then
		destroyFx(active[1])
		table.remove(active, 1)
	end
	table.insert(active, { parts = parts, start = os.clock(), delay = delay, life = life, update = update })
	if not stepConnection then
		stepConnection = RunService.Heartbeat:Connect(step)
	end
end

local function newPart(shape: Enum.PartType, color: Color3)
	local part = Instance.new("Part")
	part.Name = "FeedbackShell"
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Parent = folder()
	return part
end

local function ease(t: number): number
	return 1 - (1 - t) ^ 2
end

-- Hollow expanding ring shell lying flat at `center`. o: { r0, r1, life, color, color2?, delay?,
-- alpha0?, thickness?, height?, segments? }. Transparency runs alpha0 -> 1 over the life.
function World.RingShell(center: Vector3, o)
	local segments = o.segments or (if Settings.Reduced() then 10 else 14)
	local thickness, height = o.thickness or 0.18, o.height or 0.15
	local alpha0 = o.alpha0 or 0.1
	local parts = {}
	for index = 1, segments do
		parts[index] = newPart(Enum.PartType.Block, o.color)
	end
	spawnFx(parts, o.delay or 0, o.life, function(t, items)
		local r = o.r0 + (o.r1 - o.r0) * ease(t)
		local chord = 2 * r * math.sin(math.pi / segments) * 1.12 + 0.05
		local transparency = alpha0 + (1 - alpha0) * t ^ 1.4
		local color = if o.color2 then o.color:Lerp(o.color2, t) else o.color
		for index, item in items do
			local angle = (index - 1) / segments * math.pi * 2
			local position = center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			item.Size = Vector3.new(chord, height, thickness)
			item.CFrame = CFrame.fromMatrix(position, tangent, Vector3.yAxis)
			item.Transparency = transparency
			item.Color = color
		end
	end)
end

-- Upright light column from `base`. o: { width0, width1, height, life, color, delay?, alpha0? }.
local function pillarShell(base: Vector3, o)
	local part = newPart(Enum.PartType.Cylinder, o.color)
	spawnFx({ part }, o.delay or 0, o.life, function(t, items)
		local width = o.width0 + (o.width1 - o.width0) * t
		items[1].Size = Vector3.new(o.height, width, width)
		items[1].CFrame = CFrame.new(base + Vector3.new(0, o.height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		items[1].Transparency = (o.alpha0 or 0.2) + (1 - (o.alpha0 or 0.2)) * t ^ 1.6
	end)
end

-- Small Neon ball that holds its size, then shrinks to nothing.
local function ballShell(center: Vector3, o)
	local part = newPart(Enum.PartType.Ball, o.color)
	spawnFx({ part }, o.delay or 0, o.life, function(t, items)
		local size = if t < o.holdAt
			then o.size0 + (o.size1 - o.size0) * (t / o.holdAt)
			else o.size1 * (1 - (t - o.holdAt) / (1 - o.holdAt))
		items[1].Size = Vector3.one * math.max(size, 0.05)
		items[1].CFrame = CFrame.new(center)
		items[1].Transparency = if t < o.holdAt then 0.05 else (t - o.holdAt) / (1 - o.holdAt)
	end)
end

-- Fade a character's parts with LocalTransparencyModifier. a(t) returns 0..1.
local function fadeCharacter(character: Model, delay: number, life: number, alphaAt, keepHidden: boolean?)
	local parts = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			table.insert(parts, item)
		end
	end
	local probe = Instance.new("Folder")
	probe.Name = "FeedbackFade"
	probe.Parent = folder()
	spawnFx({ probe }, delay, life, function(t)
		local alpha = alphaAt(t)
		for _, item in parts do
			if item.Parent then
				item.LocalTransparencyModifier = alpha
			end
		end
	end)
	task.delay(delay + life + 0.05, function()
		for _, item in parts do
			if not keepHidden and item.Parent and character.Parent then
				item.LocalTransparencyModifier = 0
			end
		end
	end)
end

-- ── W1 beacons and W2 gates (looping templates) ────────────────────────────────────────────────────

local function stopLoop(entry)
	if entry.handle then
		VfxTemplates.SetLooping(entry.handle, false)
		entry.handle:Stop()
		entry.handle = nil
	end
end

local function startLoop(entry, name: string, cframe: CFrame, scale: number)
	local q = quality()
	local handle = VfxPlayer.Play(name, cframe, { manual = true, quality = q, scale = scale })
	if handle then
		VfxTemplates.SetLooping(handle, true, q)
		entry.handle, entry.quality = handle, q
	end
end

local function buildArrow(part: BasePart, guiName: string?)
	-- Downward arrow: a shaft and a diamond head, each an ink rim under a brass face, all proportional.
	local gui = Instance.new("BillboardGui")
	gui.Name = guiName or "ReturnArrow"
	gui.Size = UDim2.fromScale(ARROW_STUDS.X, ARROW_STUDS.Y)
	gui.MaxDistance = ARROW_MAX_DISTANCE
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.Adornee = part
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 4, 0)
	local function piece(name, x, y, w, h, color, rotation, z, square)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(x, y)
		frame.Size = UDim2.fromScale(w, h)
		frame.Rotation = rotation
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.ZIndex = z
		if square then
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.AspectRatio = 1
			aspect.Parent = frame
		end
		frame.Parent = gui
	end
	piece("ShaftRim", 0.5, 0.3, 0.46, 0.5, C.Ink, 0, 1, false)
	piece("Shaft", 0.5, 0.3, 0.32, 0.42, C.Brass, 0, 2, false)
	piece("HeadRim", 0.5, 0.7, 0.9, 0.9, C.Ink, 45, 1, true)
	piece("Head", 0.5, 0.7, 0.62, 0.62, C.Brass, 45, 3, true)
	gui.Parent = part
	return gui
end

local function bodyPosition(): Vector3?
	local root = rootPart()
	return root and root.Position
end

-- Audio follows the listener separately from the longer visual draw range.
local function loopAudio(entry, cue: string, audible: boolean, distance: number)
	if entry.audio and (not audible or entry.audio.stopped) then
		entry.audio.Stop(0.1)
		entry.audio = nil
	end
	if audible and not entry.audio then
		entry.audio = Sound.StartLoop(cue, { parent = entry.part, rollOffMax = distance, fadeIn = 0.15 })
	end
end

local function refreshBeacons(eye: Vector3?)
	for _, prompt in CollectionService:GetTagged(RETURN_TAG) do
		local part = prompt.Parent
		if prompt:IsA("ProximityPrompt") and part and part:IsA("BasePart") and not beacons[prompt] then
			beacons[prompt] = { part = part, prompt = prompt }
		end
	end
	for prompt, entry in beacons do
		local part = entry.part
		if not (prompt.Parent and part.Parent and CollectionService:HasTag(prompt, RETURN_TAG)) then
			stopLoop(entry)
			if entry.arrow then
				entry.arrow:Destroy()
			end
			loopAudio(entry, "PortalLoop", false, 60)
			beacons[prompt] = nil
		else
			local zone = prompt:GetAttribute("RewardZone")
			local art = part.Parent
			local available = if zone
				then listed("ReturnZones", zone)
				else player:GetAttribute("BatYardReturnReady") == true
			if available and art and art:GetAttribute("LocalPresenter") then
				available = art:GetAttribute("PortalShown") == true
			end
			local near = eye ~= nil and (eye - part.Position).Magnitude <= LOOP_RANGE
			loopAudio(entry, "PortalLoop", available and eye ~= nil and (eye - part.Position).Magnitude <= 60, 60)
			if available and near then
				if entry.handle and entry.quality ~= quality() then
					stopLoop(entry)
				end
				if not entry.handle then
					startLoop(
						entry,
						"FB_Travel_PortalSwirl",
						CFrame.new(part.Position + Vector3.new(0, part.Size.Y / 2 + 0.2, 0)),
						1
					)
				end
				if not entry.arrow then
					entry.arrow = buildArrow(part)
					-- Clear the beacon's roof: the reference arrow bobs above the whole device (A 02:47-02:50).
					if art and art:IsA("Model") then
						local box, extent = art:GetBoundingBox()
						entry.arrowLift = box.Position.Y + extent.Y / 2 - part.Position.Y + 1.2
					end
				end
				entry.arrow.Enabled = true
			else
				stopLoop(entry)
				if entry.arrow then
					entry.arrow.Enabled = false
				end
			end
		end
	end
end

local function refreshGates(eye: Vector3?)
	for _, barrier in CollectionService:GetTagged(BARRIER_TAG) do
		if barrier:IsA("BasePart") and not gates[barrier] then
			gates[barrier] = { part = barrier }
		end
	end
	for barrier, entry in gates do
		if not (barrier.Parent and CollectionService:HasTag(barrier, BARRIER_TAG)) then
			stopLoop(entry)
			loopAudio(entry, "GateRuneLoop", false, 40)
			gates[barrier] = nil
		else
			local open = listed("OpenGates", barrier:GetAttribute("RewardZone"))
			local near = eye ~= nil and (eye - barrier.Position).Magnitude <= LOOP_RANGE
			loopAudio(entry, "GateRuneLoop", open and eye ~= nil and (eye - barrier.Position).Magnitude <= 40, 40)
			if open and near then
				if entry.handle and entry.quality ~= quality() then
					stopLoop(entry)
				end
				if not entry.handle then
					local base = barrier.CFrame * CFrame.new(0, -barrier.Size.Y / 2 + 0.3, 0)
					startLoop(entry, "FB_Travel_GateRunes", base, math.clamp(barrier.Size.X / 12, 0.5, 2))
				end
			else
				stopLoop(entry)
			end
		end
	end
end

local function bounceArrows()
	local wave = math.abs(math.sin(os.clock() * 3.2))
	for _, entry in beacons do
		if entry.arrow and entry.arrow.Enabled then
			local lift = entry.arrowLift or (entry.part.Size.Y / 2 + 3.6)
			entry.arrow.StudsOffsetWorldSpace = Vector3.new(0, lift + wave * 0.9, 0)
		end
	end
end

-- ── Receipt presenters ─────────────────────────────────────────────────────────────────────────────

local function presentTeleport(receipt)
	counts.teleports += 1
	local root = rootPart()
	local from = if typeof(receipt.from) == "Vector3" then receipt.from elseif root then root.Position else nil
	local arrival = if typeof(receipt.to) == "CFrame" then receipt.to.Position else from
	-- Reference A 02:49.9 prompt shown, 02:51.0 wash; the avatar does not change before the wash.
	-- The server teleports at once, so the departure burst is only seen by the wash's first frame.
	if from then
		play("FB_Travel_TeleportCore", CFrame.new(from))
		World.RingShell(from - Vector3.new(0, 2.6, 0), {
			r0 = 1,
			r1 = 5,
			life = 0.4,
			delay = 0.3,
			color = C.PaleIce,
			color2 = Color3.new(1, 1, 1),
			alpha0 = 0.1,
		})
	end
	Sound.Play("PortalWhoosh", { origin = arrival })
end

local function presentDeath(receipt)
	counts.deaths += 1
	local character = player.Character
	local root = rootPart()
	local origin = if typeof(receipt.origin) == "Vector3" then receipt.origin elseif root then root.Position else nil
	if not origin then
		return
	end
	local ground = World.GroundPoint(origin, 3) + Vector3.new(0, 0.12, 0)
	play("FB_Combat_DeathBurst", CFrame.new(ground + Vector3.new(0, 1, 0)))
	World.RingShell(
		ground,
		{ r0 = 1.2, r1 = 6, life = 0.7, delay = 0.05, color = C.Parchment, alpha0 = 0.1, thickness = 0.15 }
	)
	World.RingShell(
		ground,
		{ r0 = 1.2, r1 = 4.5, life = 0.6, delay = 0.17, color = C.PaleIce, alpha0 = 0.2, thickness = 0.12 }
	)
	if character and character.Parent then
		-- Pale wash: parchment fill with an ice outline for ~0.5 s, then the avatar is gone. Roblox
		-- respawn owns the character, so nothing here waits on it.
		local highlight = Instance.new("Highlight")
		highlight.Name = "DeathPale"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = C.Parchment
		highlight.OutlineColor = C.PaleIce
		highlight.FillTransparency = 0.35
		highlight.OutlineTransparency = 0.1
		highlight.Adornee = character
		highlight.Parent = folder()
		spawnFx({ highlight }, 0, 0.5, function(t, items)
			items[1].FillTransparency = 0.35 + 0.65 * t ^ 2
			items[1].OutlineTransparency = 0.1 + 0.9 * t ^ 2
		end)
		fadeCharacter(character, 0.3, 0.2, function(t)
			return t
		end, true)
	end
end

local function presentGateOpened(receipt)
	counts.gateOpened += 1
	local origin = receipt.origin
	local scale = 1
	if typeof(origin) ~= "Vector3" then
		for barrier in gates do
			if barrier:GetAttribute("RewardZone") == receipt.zoneKey then
				origin = barrier.Position - Vector3.new(0, barrier.Size.Y / 2, 0)
				scale = math.clamp(barrier.Size.X / 14, 0.6, 1.8)
			end
		end
	end
	if typeof(origin) ~= "Vector3" then
		local root = rootPart()
		origin = root and root.Position - Vector3.new(0, 3, 0)
	end
	if typeof(origin) ~= "Vector3" then
		return
	end
	play("FB_Travel_GateOpenPulse", CFrame.new(origin), { scale = scale })
	local ground = World.GroundPoint(origin + Vector3.new(0, 2, 0), 0) + Vector3.new(0, 0.12, 0)
	World.RingShell(
		ground,
		{ r0 = 1.5 * scale, r1 = 7 * scale, life = 0.9, color = C.Brass, color2 = C.Parchment, alpha0 = 0.15 }
	)
	-- Column peak 1.0-1.3 s into the pulse, thinning out as the motes rise.
	pillarShell(ground, {
		width0 = 2 * scale,
		width1 = 0.5 * scale,
		height = 12 * scale,
		life = 0.9,
		delay = 0.9,
		color = C.Parchment,
		alpha0 = 0.25,
	})
	Sound.Play("GateOpen", { origin = origin })
end

local function presentTraining(receipt)
	local origin = receipt.origin
	if typeof(origin) ~= "Vector3" then
		local root = rootPart()
		origin = root and root.Position - Vector3.new(0, 2.8, 0)
	end
	if typeof(origin) ~= "Vector3" then
		return
	end
	lastTrainOrigin = origin
	local clock = os.clock()
	if clock - lastRepAt < REP_GAP then
		return
	end
	lastRepAt = clock
	counts.reps += 1
	play("FB_Station_RepPuff", CFrame.new(origin + Vector3.new(0, 0.5, 0)))
	World.RingShell(origin + Vector3.new(0, 0.12, 0), {
		r0 = 0.8,
		r1 = 2.5,
		life = 0.35,
		delay = 0.15,
		color = C.PaleIce,
		alpha0 = 0.25,
		thickness = 0.12,
		segments = 10,
	})
end

local function presentDismount()
	local origin = lastTrainOrigin
	if not origin then
		local root = rootPart()
		origin = root and root.Position - Vector3.new(0, 2.8, 0)
	end
	if typeof(origin) ~= "Vector3" then
		return
	end
	counts.dismounts += 1
	play("FB_Station_DismountShock", CFrame.new(origin + Vector3.new(0, 1, 0)))
	ballShell(
		origin + Vector3.new(0, 1.5, 0),
		{ size0 = 2, size1 = 3, holdAt = 0.2, life = 0.25, delay = 0.08, color = Color3.new(1, 1, 1) }
	)
	World.RingShell(
		origin + Vector3.new(0, 0.12, 0),
		{ r0 = 3, r1 = 7, life = 0.5, delay = 0.1, color = Color3.new(1, 1, 1), color2 = C.PaleIce, alpha0 = 0.1 }
	)
	World.RingShell(
		origin + Vector3.new(0, 2, 0),
		{ r0 = 3, r1 = 6.5, life = 0.45, delay = 0.14, color = C.PaleIce, alpha0 = 0.2 }
	)
end

World.BuildArrow = buildArrow

function World.RefreshBeacons()
	refreshBeacons(bodyPosition())
end

function World.Start()
	if started then
		return
	end
	started = true
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, who)
		if who == player and CollectionService:HasTag(prompt, RETURN_TAG) then
			Sound.Play("HomeBeacon")
		end
	end)
	wasTraining = player:GetAttribute("BatTraining") == true
	player:GetAttributeChangedSignal("BatTraining"):Connect(function()
		local now = player:GetAttribute("BatTraining") == true
		if wasTraining and not now then
			presentDismount()
		end
		wasTraining = now
	end)
	RunService.Heartbeat:Connect(bounceArrows)
	local function refresh()
		local eye = bodyPosition()
		refreshBeacons(eye)
		refreshGates(eye)
	end
	player:GetAttributeChangedSignal("ReturnZones"):Connect(refresh)
	player:GetAttributeChangedSignal("OpenGates"):Connect(refresh)
	Settings.Changed:Connect(refresh)
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

function World.Present(receipt)
	World.Start()
	local kind = receipt.kind
	if kind == "Teleport" then
		presentTeleport(receipt)
	elseif kind == "Death" then
		presentDeath(receipt)
	elseif kind == "GateOpened" then
		presentGateOpened(receipt)
	elseif kind == "TrainingTick" then
		presentTraining(receipt)
	elseif kind == "Upgraded" then
		-- F6: only the station upgrade gets a small confirmation glint at the lift deck.
		if receipt.key == "station" and typeof(receipt.origin) == "Vector3" then
			play("FB_Station_RepPuff", CFrame.new(receipt.origin))
		end
	elseif kind == "Reborn" then
		-- W6: hard cut in the reference; the burst is behind the RebirthBurst owner flag.
		local root = rootPart()
		if Flags.Get("RebirthBurst") and root then
			play("FB_Progress_RebirthBurst", root.CFrame * CFrame.new(0, -3, 0), { quality = quality() })
		end
	end
end

local function loopCount(list)
	local n = 0
	for _, entry in list do
		if entry.handle then
			n += 1
		end
	end
	return n
end

function World.DebugState()
	local arrows = {}
	for _, entry in beacons do
		local gui = entry.arrow
		if gui then
			table.insert(arrows, {
				sizeStuds = { gui.Size.X.Scale, gui.Size.Y.Scale },
				sizeOffsetPixels = { gui.Size.X.Offset, gui.Size.Y.Offset },
				maxDistance = gui.MaxDistance,
				alwaysOnTop = gui.AlwaysOnTop,
				enabled = gui.Enabled,
			})
		end
	end
	return {
		started = started,
		beacons = { tracked = #(CollectionService:GetTagged(RETURN_TAG)), loops = loopCount(beacons), arrows = arrows },
		gates = { loops = loopCount(gates) },
		shells = #active,
		lastTrainOrigin = lastTrainOrigin,
		training = wasTraining,
		counts = table.clone(counts),
		quality = quality(),
	}
end

return World
