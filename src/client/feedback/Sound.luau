--!nonstrict

-- Feedback sound buses and cues (build/phases/15a §10, catalog "Sound cue sheet").
--
-- Buses: SoundService.Music, SoundService.UI and SoundService.WorldSFX (SoundGroups, created if
-- absent). Settings SettingMusic / SettingSoundEffects mute them. No backing-loop asset exists,
-- so Music stays silent (Open) but the group and its single Backing Sound exist.
--
-- Sound.Play(cue, { pitch?, volume?, origin? | at? }) enforces each cue family's minGap. A UI cue
-- (or a world cue without an origin) plays 2D through its bus; a world cue with an origin plays
-- from a pooled attachment there. Assets resolve in this order:
--   1. ReplicatedStorage.FeedbackNet attribute Sound<Cue> (asset id number or "rbxassetid://…")
--   2. In Studio, rbxasset://sounds/SuperheroPetFeedback/<Cue>.wav (tools/install_feedback_sounds.py);
--      a file that fails to preload is silenced for the session instead of warning on every play
--   3. Otherwise silent; every result still reads from the picture (mute test).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Flags = require(script.Parent.Flags)
local Settings = require(script.Parent.Settings)

local Sound = {}

local isStudio = RunService:IsStudio()
local BUS_VOLUME = { Music = 0.5, UI = 1, WorldSFX = 1 }
local POOL_PER_BUS = 10
local WORLD_POOL = 12
local ROLLOFF = { min = 8, max = 90 }

-- Per-cue extras on top of the contract row. family shares one minGap; flag gates the cue;
-- streak raises pitch per play and resets after `idle` seconds without a play.
local EXTRA = {
	Pickup = { flag = "PickupSounds", streak = { step = 0.04, idle = 0.6, max = 1.6 } },
	BankArrival = { streak = { step = 0.06, idle = 1.0, max = 1.5 } },
	CardDeal = { streak = { step = 0.02, idle = 0.6, max = 1.2 } },
}

local cues = {} -- [name] = { bus, volume, minGap, family, flag, streak }
local lastAt = {} -- [family] = os.clock()
local streaks = {} -- [name] = { count, at }
local silenced = {} -- [name] = true after a failed preload
-- Cues tools/install_feedback_sounds.py deliberately skips: SignatureCast belongs to each move's own
-- audio, ZoneStinger waits on music (Open).
local NO_LOCAL_FILE = { SignatureCast = true, ZoneStinger = true }
local groups = {}
local pools = {} -- [bus] = { sounds, next }
local world = { items = {}, next = 1 }
local backing
local ready = false

for name, row in Contract.Cues do
	local extra = EXTRA[name] or {}
	cues[name] = {
		bus = row.bus,
		volume = row.volume,
		minGap = row.minGap,
		family = extra.family or name,
		flag = extra.flag,
		streak = extra.streak,
	}
end

local function net()
	return ReplicatedStorage:FindFirstChild(Contract.Folder)
end

local function applyVolumes()
	for bus, group in groups do
		local on = if bus == "Music" then Settings.Get("SettingMusic") else Settings.Get("SettingSoundEffects")
		group.Volume = if on then BUS_VOLUME[bus] else 0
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
		for index = 1, POOL_PER_BUS do
			local s = Instance.new("Sound")
			s.Name = "FeedbackCue" .. index
			s.SoundGroup = group
			s.Parent = group
			table.insert(pool.sounds, s)
		end
		pools[bus] = pool
	end
	-- One continuous backing loop, started once and never restarted per screen. No asset yet.
	backing = groups.Music:FindFirstChild("Backing")
	if not backing then
		backing = Instance.new("Sound")
		backing.Name = "Backing"
		backing.Looped = true
		backing.SoundGroup = groups.Music
		backing.Parent = groups.Music
	end
	for index = 1, WORLD_POOL do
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
	applyVolumes()
	Settings.Changed:Connect(function(name)
		if name == "SettingMusic" or name == "SettingSoundEffects" then
			applyVolumes()
		end
	end)
end

-- Resolved asset id for a cue, or nil when silent.
function Sound.Asset(name: string): string?
	local folder = net()
	local id = folder and folder:GetAttribute("Sound" .. name)
	if type(id) == "number" and id > 0 then
		return "rbxassetid://" .. tostring(id)
	elseif type(id) == "string" and id ~= "" then
		return if string.match(id, "^%d+$") then "rbxassetid://" .. id else id
	end
	if isStudio and not silenced[name] then
		return "rbxasset://sounds/SuperheroPetFeedback/" .. name .. ".wav"
	end
	return nil
end

function Sound.Group(name: string): SoundGroup?
	ensure()
	return groups[name]
end

-- Add or override a cue: { bus, volume, minGap, family?, flag?, streak? }.
function Sound.Register(name: string, row)
	cues[name] = {
		bus = row.bus or "UI",
		volume = row.volume or 0.5,
		minGap = row.minGap or 0.1,
		family = row.family or name,
		flag = row.flag,
		streak = row.streak,
	}
end

function Sound.Cues()
	return cues
end

local function nextSound(bus: string)
	local pool = pools[bus]
	local s = pool.sounds[pool.next]
	pool.next = pool.next % #pool.sounds + 1
	return s
end

local function nextWorld()
	local item = world.items[world.next]
	world.next = world.next % #world.items + 1
	return item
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
	local id = Sound.Asset(name)
	if not id then
		return nil
	end
	lastAt[cue.family] = clock
	options = options or {}
	local pitch = options.pitch or 1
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
	local origin = options.origin or options.at
	local s
	if cue.bus == "WorldSFX" and typeof(origin) == "Vector3" then
		local item = nextWorld()
		item.attachment.WorldPosition = origin
		s = item.sound
	else
		s = nextSound(cue.bus)
	end
	s:Stop()
	s.SoundId = id
	s.Volume = cue.volume * (options.volume or 1)
	s.PlaybackSpeed = pitch
	s.TimePosition = 0
	s:Play()
	return s
end

-- Silence Studio-local cues whose file is not installed, so a missing file warns once at most.
function Sound.Init()
	ensure()
	if not isStudio then
		return
	end
	task.spawn(function()
		local ids, names = {}, {}
		for name in cues do
			local folder = net()
			if NO_LOCAL_FILE[name] then
				silenced[name] = true -- no Studio file by design; don't log a load error for it
			elseif not (folder and folder:GetAttribute("Sound" .. name)) then
				local id = Sound.Asset(name)
				if id then
					table.insert(ids, id)
					names[id] = name
				end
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
	return {
		silenced = muted,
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
