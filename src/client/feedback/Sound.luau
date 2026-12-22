--!nonstrict

-- Feedback sound buses and cues (build/phases/15a §10, catalog "Sound cue sheet").
--
-- Buses: SoundService.Music, UI, WorldSFX, CastSFX, Ambience and Cinematic (SoundGroups).
-- SettingMusic mutes Music; SettingSoundEffects mutes the rest.
--
-- Sound.Play(cue, { pitch?, volume?, origin? | at?, cast? }) enforces each cue family's minGap.
-- Shared pet layers set cast = true to duck with avatar casts while a warning is visible. A UI cue
-- (or a world cue without an origin) plays 2D through its bus; a world or ambience cue with an
-- origin plays from a pooled attachment there. A cue may have several takes; each play picks one
-- at random without repeating the last, and a cue row's pitch range varies the speed per play.
--
-- Sound.StartLoop(cue, { origin?, parent?, volume?, pitch?, fadeIn? }) returns a handle with
--   SetVolume(scale, fade?), SetSpeed(speed), SetPosition(position), Stop(fade?) and .sound.
-- Sound.PlayLayers({ { cue, at?, pitch?, volume?, origin? }, ... }) starts several cues on one clock
--   and returns a cancel function.
-- Sound.Duck(bus, depth, attack?, hold?, release?) dips a bus to depth (0-1) and lets it recover.
-- Sound.HoldDuck(bus, depth, attack?) dips it until the returned function is called with a release time.
--
-- The uploaded bank owns each cue's complete take list. An unbound cue can use FeedbackNet's
-- Sound<Cue> attribute to select one or more recordings from the bank. In Studio, enabling
-- SoundLocalLibrary also permits named previews from SuperheroPetLibrary. Missing cues are silent.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)

local Sound = {}

local isStudio = RunService:IsStudio()
local BUS_VOLUME = { Music = 0.5, UI = 1, WorldSFX = 1, CastSFX = 1, Ambience = 0.35, Cinematic = 1 }
local POOL = { Music = 4, UI = 14, WorldSFX = 12, CastSFX = 12, Ambience = 6, Cinematic = 8 }
local MAX_WORLD_VOICES = 20
local ROLLOFF = { min = 8, max = 90 }
local POSITIONAL = { WorldSFX = true, CastSFX = true, Ambience = true }
local AVATAR_CAST = { AvatarM1 = true, AvatarE = true, AvatarF = true, AvatarR = true, AvatarQ = true }
local WARNING_CUE = { EnemyTell = true, EnemyWindup = true, GuardianChallenge = true, GuardianRoar = true }
local WARNING_TAG = "EchowingCombatWarning"
local WARNING_CAST_VOLUME = 0.64
local random = Random.new()

-- Per-cue extras on top of the contract row. family shares one minGap; flag gates the cue;
-- streak raises pitch per play and resets after `idle` seconds without a play.
local EXTRA = {
	Pickup = { flag = "PickupSounds", streak = { step = 0.04, idle = 0.6, max = 1.6 } },
	BankArrival = { streak = { step = 0.06, idle = 1.0, max = 1.5 } },
	CardDeal = { streak = { step = 0.02, idle = 0.6, max = 1.2 } },
}

local cues = {} -- [name] = { bus, volume, minGap, family, flag, streak, pitch, loop, library }
local lastAt = {} -- [family] = os.clock()
local streaks = {} -- [name] = { count, at }
local silenced = {} -- [name] = true after a failed preload
local groups = {}
local pools = {} -- [bus] = { sounds, next }
local world = { items = {}, next = 1 }
local ready = false
local initialized = false
local warningVisible = false
local lastTake = {} -- [name] = asset id played last
local playCount = 0
local playbackBySound = {} -- a pool slot may be playing the same asset for a different cast
local worldVoices = {} -- [Sound] = { order, warning? } for active world one-shots and loops
local activeFades = {}
local ducks = {} -- [bus] = { { startedAt, depth, attack, hold, release, releasedAt? } }
local duckFactor = {} -- [bus] = current multiplier, 1 when no duck is active
local duckStep: RBXScriptConnection? = nil
local loops = {} -- [handle] = true while a loop is alive
local library = nil -- Shared.SoundAssets, false if the module failed to load
local bankIds = {} -- normalized recording IDs permitted in FeedbackNet cue aliases

for name, row in Contract.Cues do
	local extra = EXTRA[name] or {}
	cues[name] = {
		bus = row.bus,
		volume = row.volume,
		minGap = row.minGap,
		family = extra.family or name,
		flag = extra.flag,
		streak = extra.streak or row.streak,
		pitch = row.pitch,
		loop = row.loop,
		library = row.library,
	}
end

local function net()
	return ReplicatedStorage:FindFirstChild(Contract.Folder)
end

local function applyBusVolume(bus: string)
	local setting = if bus == "Music" then "SettingMusic" else "SettingSoundEffects"
	local warningFactor = if bus == "CastSFX" and warningVisible then WARNING_CAST_VOLUME else 1
	groups[bus].Volume = if Settings.Get(setting)
		then BUS_VOLUME[bus] * math.min(duckFactor[bus] or 1, warningFactor)
		else 0
end

local function applyVolumes()
	for bus in groups do
		applyBusVolume(bus)
	end
end

local function refreshWarning()
	local visible = #CollectionService:GetTagged(WARNING_TAG) > 0
	if warningVisible ~= visible then
		warningVisible = visible
		applyBusVolume("CastSFX")
	end
end

local function normalize(id): string?
	if type(id) == "number" then
		return if id > 0 and id % 1 == 0 then "rbxassetid://" .. string.format("%.0f", id) else nil
	end
	if type(id) == "string" then
		local clean = string.match(id, "^%s*(.-)%s*$")
		if string.match(clean, "^%d+$") then
			return if tonumber(clean) > 0 then "rbxassetid://" .. clean else nil
		end
		return if clean ~= "" then clean else nil
	end
	return nil
end

-- Both uploads of the three-note air horn are shared across cue names.
-- Filter the recordings, so replacement takes can still play.
local retiredTakes = {
	["rbxassetid://126019964376900"] = true,
	["rbxassetid://103017432832621"] = true,
}

local function addTake(list: { string }, value)
	local id = normalize(value)
	if id and not retiredTakes[id] and not table.find(list, id) then
		table.insert(list, id)
	end
end

local function currentLibrary()
	if library == nil then
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local module = shared and shared:FindFirstChild("SoundAssets")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			library = if ok and type(result) == "table" then result else false
			if library then
				for _, row in library do
					for _, value in if type(row) == "table" then row else { row } do
						local id = normalize(value)
						if id then
							bankIds[id] = true
						end
					end
				end
			end
		end
	end
	return library
end

-- Every take bound to a cue, or nil when silent.
local function takes(name: string): { string }?
	local bank = currentLibrary()
	local row = bank and bank[name]
	local list = {}
	if row then
		for _, value in if type(row) == "table" then row else { row } do
			addTake(list, value)
		end
		if #list > 0 then
			return list
		end
	end

	local folder = net()
	local bound = folder and folder:GetAttribute("Sound" .. name)
	if type(bound) == "string" or type(bound) == "number" then
		for part in string.gmatch(tostring(bound), "[^,%s]+") do
			local id = normalize(part)
			if id and bankIds[id] then
				addTake(list, id)
			end
		end
		if #list > 0 then
			return list
		end
	end

	local cue = cues[name]
	if isStudio and not row and cue and cue.library and not silenced[name] and folder and folder:GetAttribute("SoundLocalLibrary") == true then
		return { "rbxasset://sounds/SuperheroPetLibrary/" .. name .. ".ogg" }
	end
	return nil
end

local function pickTake(name: string): string?
	local list = takes(name)
	if not list then
		return nil
	end
	local lastIndex = if #list > 1 then table.find(list, lastTake[name]) else nil
	local index = random:NextInteger(1, #list - (if lastIndex then 1 else 0))
	if lastIndex and index >= lastIndex then
		index += 1
	end
	local id = list[index]
	lastTake[name] = id
	return id
end

local function fade(sound: Sound, volume: number, seconds: number?)
	local previous = activeFades[sound]
	if previous then
		previous:Cancel()
		activeFades[sound] = nil
	end
	if seconds and seconds > 0 then
		local tween = TweenService:Create(sound, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = volume })
		activeFades[sound] = tween
		tween.Completed:Once(function()
			if activeFades[sound] == tween then
				activeFades[sound] = nil
			end
		end)
		tween:Play()
	else
		sound.Volume = volume
	end
end

local function ensure()
	if ready then
		return
	end
	ready = true
	for _, bus in Contract.Buses do
		local group = SoundService:FindFirstChild(bus)
		if not (group and group:IsA("SoundGroup")) then
			group = Instance.new("SoundGroup")
			group.Name = bus
			group.Volume = BUS_VOLUME[bus]
			group.Parent = SoundService
		end
		groups[bus] = group
		local pool = { sounds = {}, next = 1 }
		for index = 1, POOL[bus] or 8 do
			local s = Instance.new("Sound")
			s.Name = "FeedbackCue" .. index
			s.SoundGroup = group
			s.Parent = group
			table.insert(pool.sounds, s)
		end
		pools[bus] = pool
	end
	for index = 1, MAX_WORLD_VOICES do
		local attachment = Instance.new("Attachment")
		attachment.Name = "FeedbackCueSource" .. index
		local s = Instance.new("Sound")
		s.SoundGroup = groups.WorldSFX
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = ROLLOFF.min
		s.RollOffMaxDistance = ROLLOFF.max
		s.Parent = attachment
		attachment.Parent = workspace.Terrain
		table.insert(world.items, { attachment = attachment, sound = s })
	end
	CollectionService:GetInstanceAddedSignal(WARNING_TAG):Connect(refreshWarning)
	CollectionService:GetInstanceRemovedSignal(WARNING_TAG):Connect(refreshWarning)
	refreshWarning()
	applyVolumes()
	Settings.Changed:Connect(function(name)
		if name == "SettingMusic" or name == "SettingSoundEffects" then
			applyVolumes()
		end
	end)
end

-- Music owns the zone and hub player. Kept for callers that finish a crossfade with no bound track.
function Sound.SetBackingEnabled(_enabled: boolean)
end

-- Resolved asset id for a cue (its first take), or nil when silent.
function Sound.Asset(name: string): string?
	local list = takes(name)
	return list and list[1]
end

-- Raw content IDs preload as images. Use silent, unattached Sound instances for
-- audio, including in a batch shared with textures or rigs. Never consume a voice.
function Sound.Preload(names, extraAssets: { any }?): boolean
	local assets = if extraAssets then table.clone(extraAssets) else {}
	local voices = {}
	for _, cue in names do
		local id = Sound.Asset(cue)
		if id and not voices[id] then
			local voice = Instance.new("Sound")
			voice.Volume = 0
			voice.SoundId = id
			voices[id] = voice
			table.insert(assets, voice)
		end
	end
	local loaded = true
	local ok = pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(assets, function(_, status)
			if status ~= Enum.AssetFetchStatus.Success then
				loaded = false
			end
		end)
	end)
	for _, voice in voices do
		voice:Destroy()
	end
	return ok and loaded
end

-- Every take bound to a cue, or nil when silent.
function Sound.Takes(name: string): { string }?
	return takes(name)
end

function Sound.Group(name: string): SoundGroup?
	ensure()
	return groups[name]
end

-- Add or override a cue: { bus, volume, minGap, family?, flag?, streak?, pitch?, loop? }.
function Sound.Register(name: string, row)
	cues[name] = {
		bus = row.bus or "UI",
		volume = row.volume or 0.5,
		minGap = row.minGap or 0.1,
		family = row.family or name,
		flag = row.flag,
		streak = row.streak,
		pitch = row.pitch,
		loop = row.loop,
		library = row.library,
	}
end

function Sound.Cues()
	return cues
end

local function nextSlot(pool, items, warning)
	local start = pool.next
	local replacement
	for offset = 0, #items - 1 do
		local index = (start + offset - 1) % #items + 1
		local item = items[index]
		local sound = if typeof(item) == "Instance" then item else item.sound
		if not sound.IsPlaying then
			pool.next = index % #items + 1
			return item
		end
		local active = worldVoices[sound]
		if not replacement and (warning or not active or not active.warning) then
			replacement = index
		end
	end
	if replacement then
		pool.next = replacement % #items + 1
		return items[replacement]
	end
	return nil
end

local function reserveWorldVoice(sound: Sound, warning): boolean
	local count, oldest, oldestOrder = 0, nil, math.huge
	for current, active in worldVoices do
		if current == sound or not current.Parent or not current.IsPlaying then
			worldVoices[current] = nil
		else
			count += 1
			if not current.Looped and (warning or not active.warning) and active.order < oldestOrder then
				oldest, oldestOrder = current, active.order
			end
		end
	end
	if count >= MAX_WORLD_VOICES then
		if not oldest then
			return false
		end
		oldest:Stop()
		worldVoices[oldest] = nil
	end
	playCount += 1
	worldVoices[sound] = { order = playCount, warning = warning }
	return true
end

local function cueBus(name: string, cue, options): string
	if cue.bus == "WorldSFX" and (AVATAR_CAST[name] or options.cast == true) then
		return "CastSFX"
	end
	return cue.bus
end

-- Returns the playing Sound, or nil when gated, rate-limited or silent.
function Sound.Play(name: string, options)
	ensure()
	local cue = cues[name]
	if not cue then
		return nil
	end
	if cue.flag and not Flags.Get(cue.flag) then
		return nil
	end
	local clock = os.clock()
	local last = lastAt[cue.family]
	if last and clock - last < cue.minGap then
		return nil
	end
	local id = pickTake(name)
	if not id then
		return nil
	end
	options = options or {}
	local bus = cueBus(name, cue, options)
	local pool = pools[bus]
	if not pool then
		return nil
	end
	local origin = options.origin or options.at
	local positional = POSITIONAL[bus] and typeof(origin) == "Vector3"
	local warning = WARNING_CUE[name]
	local item = if positional then nextSlot(world, world.items, warning) else nil
	local s = if positional then (item and item.sound) else nextSlot(pool, pool.sounds, warning)
	if not s then
		return nil
	end
	if (positional or bus == "WorldSFX" or bus == "CastSFX") and not reserveWorldVoice(s, warning) then
		return nil
	end
	if item then
		item.attachment.WorldPosition = origin
		s.RollOffMinDistance = options.rollOffMin or ROLLOFF.min
		s.RollOffMaxDistance = options.rollOffMax or ROLLOFF.max
	end
	s.SoundGroup = groups[bus]
	lastAt[cue.family] = clock
	local pitch = options.pitch or 1
	if cue.pitch then
		pitch *= random:NextNumber(cue.pitch[1], cue.pitch[2])
	end
	if cue.streak then
		local state = streaks[name]
		if not state or clock - state.at > cue.streak.idle then
			state = { count = 0, at = clock }
			streaks[name] = state
		else
			state.count += 1
		end
		state.at = clock
		pitch *= math.min(cue.streak.max, 1 + cue.streak.step * state.count)
	end
	playCount += 1
	playbackBySound[s] = playCount
	s:Stop()
	s.SoundId = id
	s.Looped = false
	s.Volume = cue.volume * (options.volume or 1)
	s.PlaybackSpeed = pitch
	s.TimePosition = 0
	s:Play()
	return s
end

-- Start a looping cue. Returns a handle, or nil when the cue is unknown, gated or silent.
-- options: origin (Vector3) or parent (BasePart or Attachment) make it positional; volume scales the
-- cue's volume; pitch sets the speed; fadeIn is in seconds.
function Sound.StartLoop(name: string, options)
	ensure()
	local cue = cues[name]
	if not cue or (cue.flag and not Flags.Get(cue.flag)) then
		return nil
	end
	local id = pickTake(name)
	if not id then
		return nil
	end
	options = options or {}
	local bus = cueBus(name, cue, options)
	local group = groups[bus]
	if not group then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "FeedbackLoop" .. name
	s.SoundGroup = group
	s.SoundId = id
	s.Looped = true
	local pitch = options.pitch or 1
	if cue.pitch then
		pitch *= random:NextNumber(cue.pitch[1], cue.pitch[2])
	end
	s.PlaybackSpeed = pitch
	local holder: Attachment? = nil
	local parent = options.parent
	local origin = options.origin or options.at
	local validParent = typeof(parent) == "Instance" and (parent:IsA("BasePart") or parent:IsA("Attachment"))
	local positional = validParent or (POSITIONAL[bus] and typeof(origin) == "Vector3")
	if (positional or bus == "WorldSFX" or bus == "CastSFX") and not reserveWorldVoice(s, WARNING_CUE[name]) then
		s:Destroy()
		return nil
	end
	if validParent then
		s.Parent = parent
	elseif positional then
		holder = Instance.new("Attachment")
		holder.Name = "FeedbackLoopSource" .. name
		holder.Parent = workspace.Terrain
		holder.WorldPosition = origin
		s.Parent = holder
	else
		s.Parent = group
	end
	if positional then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = options.rollOffMin or ROLLOFF.min
		s.RollOffMaxDistance = options.rollOffMax or ROLLOFF.max
	end
	local scale = options.volume or 1
	s.Volume = if options.fadeIn and options.fadeIn > 0 then 0 else cue.volume * scale
	s:Play()
	fade(s, cue.volume * scale, options.fadeIn)

	local handle = { sound = s, cue = name, stopped = false }
	loops[handle] = true
	s.Destroying:Connect(function()
		handle.stopped = true
		loops[handle] = nil
		worldVoices[s] = nil
		local tween = activeFades[s]
		if tween then
			tween:Cancel()
			activeFades[s] = nil
		end
	end)
	function handle.SetVolume(newScale: number, seconds: number?)
		if not handle.stopped then
			scale = newScale
			fade(s, cue.volume * scale, seconds)
		end
	end
	function handle.SetSpeed(speed: number)
		if not handle.stopped then
			s.PlaybackSpeed = speed
		end
	end
	function handle.SetPosition(position: Vector3)
		if holder and not handle.stopped then
			holder.WorldPosition = position
		end
	end
	function handle.Stop(seconds: number?)
		if handle.stopped then
			return
		end
		handle.stopped = true
		loops[handle] = nil
		local function remove()
			worldVoices[s] = nil
			s:Stop()
			s:Destroy()
			if holder then
				holder:Destroy()
			end
		end
		if seconds and seconds > 0 then
			fade(s, 0, seconds)
			task.delay(seconds, remove)
		else
			remove()
		end
	end
	return handle
end

-- Start several cues on one clock. Each layer is { cue, at?, pitch?, volume?, origin? }, with `at`
-- in seconds from now. Returns a function that cancels layers not yet started and stops those playing.
function Sound.PlayLayers(layers)
	local cancelled = false
	local started = {}
	local startedAt = os.clock()
	for _, layer in layers do
		local function start()
			if cancelled then
				return
			end
			local s = Sound.Play(layer.cue or layer[1], layer)
			if s then
				started[s] = playbackBySound[s]
			end
		end
		local delay = startedAt + (layer.at or 0) - os.clock()
		if delay > 0 then
			task.delay(delay, start)
		else
			start()
		end
	end
	return function()
		cancelled = true
		for sound, playback in started do
			-- A later cast can reuse the same pool slot and the same asset.
			if playbackBySound[sound] == playback then
				sound:Stop()
			end
		end
		table.clear(started)
	end
end

local function duckValue(entry, clock: number): number?
	local t = clock - entry.startedAt
	if entry.releasedAt then
		local out = clock - entry.releasedAt
		if out >= entry.release then
			return nil
		end
		return entry.releasedFrom + (1 - entry.releasedFrom) * (out / math.max(entry.release, 1e-3))
	end
	if t < entry.attack then
		return 1 + (entry.depth - 1) * (t / math.max(entry.attack, 1e-3))
	elseif t < entry.attack + entry.hold then
		return entry.depth
	end
	entry.releasedAt = entry.startedAt + entry.attack + entry.hold
	entry.releasedFrom = entry.depth
	return duckValue(entry, clock)
end

local function stepDucks()
	local clock = os.clock()
	local active = false
	for bus, list in ducks do
		local factor = 1
		for index = #list, 1, -1 do
			local value = duckValue(list[index], clock)
			if value == nil then
				table.remove(list, index)
			else
				factor = math.min(factor, value)
			end
		end
		duckFactor[bus] = factor
		if #list > 0 then
			active = true
		else
			ducks[bus] = nil
			duckFactor[bus] = nil
		end
		applyBusVolume(bus)
	end
	if not active and duckStep then
		duckStep:Disconnect()
		duckStep = nil
	end
end

local function addDuck(bus: string, depth: number, attack: number?, hold: number, release: number?)
	ensure()
	if not groups[bus] then
		return nil
	end
	local entry = {
		startedAt = os.clock(),
		depth = math.clamp(depth, 0, 1),
		attack = math.max(0, attack or 0.08),
		hold = math.max(0, hold),
		release = math.max(0, release or 0.4),
	}
	ducks[bus] = ducks[bus] or {}
	table.insert(ducks[bus], entry)
	if not duckStep then
		duckStep = RunService.Heartbeat:Connect(stepDucks)
	end
	return entry
end

-- Dip a bus to `depth` (0 silent, 1 unchanged) for `hold` seconds, then recover. Overlapping ducks
-- on one bus take the deepest. Timings default to attack 0.08, hold 0.5, release 0.4.
function Sound.Duck(bus: string, depth: number, attack: number?, hold: number?, release: number?)
	addDuck(bus, depth, attack, hold or 0.5, release)
end

-- Dip a bus until the returned function is called; it takes the release time in seconds.
function Sound.HoldDuck(bus: string, depth: number, attack: number?)
	local entry = addDuck(bus, depth, attack, math.huge, 0.4)
	return function(release: number?)
		if entry and not entry.releasedAt then
			local clock = os.clock()
			entry.releasedFrom = duckValue(entry, clock) or entry.depth
			entry.release = math.max(0, release or 0.4)
			entry.releasedAt = clock
		end
	end
end

-- Silence Studio-local cues whose file is not installed, so a missing file warns once at most.
function Sound.Init()
	ensure()
	if initialized then
		return
	end
	initialized = true
	for _, name in { "Music", "Ambience" } do
		local module = script.Parent:FindFirstChild(name)
		if module and module:IsA("ModuleScript") then
			task.defer(function()
				require(module).Start(Sound)
			end)
		end
	end
	if not isStudio then
		return
	end
	task.spawn(function()
		local ids, names = {}, {}
		for name in cues do
			local id = Sound.Asset(name)
			if id and string.sub(id, 1, 11) == "rbxasset://" then
				table.insert(ids, id)
				names[id] = name
			end
		end
		-- PreloadAsync reports Failure for raw rbxasset:// strings even when the file plays, which
		-- silenced every Studio-local cue. Probe each file with a parked Sound instead and silence
		-- only the ones that never load.
		for _, id in ids do
			task.spawn(function()
				local probe = Instance.new("Sound")
				probe.SoundId = id
				probe.Volume = 0
				probe.Parent = SoundService
				local started = os.clock()
				while not probe.IsLoaded and os.clock() - started < 4 do
					task.wait(0.1)
				end
				if not probe.IsLoaded then
					silenced[names[id]] = true
				end
				probe:Destroy()
			end)
		end
	end)
end

function Sound.State()
	local muted = {}
	for name in silenced do
		table.insert(muted, name)
	end
	local playing = {}
	for handle in loops do
		table.insert(playing, handle.cue)
	end
	return {
		silenced = muted,
		loops = playing,
		ducks = table.clone(duckFactor),
		ducking = duckStep ~= nil,
		groups = (function()
			local volumes = {}
			for bus, group in groups do
				volumes[bus] = group.Volume
			end
			return volumes
		end)(),
	}
end

return Sound
