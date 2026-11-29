local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local G = require(script.Parent.EchowingGeometry)

local Audio = {}

-- The installer renders these original mono cues. A published place can bind its per-cue asset IDs here at runtime.
local cues = {
	Sweep = { 0.12, 0.34, "action_jump.mp3", 0.87 },
	Charge = { 0.54, 0.24, "action_swim.mp3", 1.45 },
	BurstLaunch = { 0.15, 0.29, "action_jump.mp3", 0.77 },
	BurstContact = { 0.22, 0.60, "impact_explosion_03.mp3", 1.48 },
	Needle = { 0.08, 0.30, "action_jump.mp3", 2.35 },
	NeedleContact = { 0.08, 0.19, "action_jump_land.mp3", 1.78 },
	Fan = { 0.27, 0.47, "impact_water.mp3", 0.91 },
	FanEcho = { 0.22, 0.24, "impact_water.mp3", 1.17 },
	ChorusCharge = { 0.48, 0.31, "action_swim.mp3", 1.12 },
	ChorusLaunch = { 0.18, 0.33, "action_jump.mp3", 0.67 },
	ChorusContact = { 0.36, 0.67, "impact_explosion_03.mp3", 1.23 },
}

local function asset(name, row)
	local binding = ReplicatedStorage:FindFirstChild("EchowingNet")
	local id = binding and binding:GetAttribute("Sound" .. name)
	if typeof(id) == "number" and id > 0 then
		return "rbxassetid://" .. id, 1, true
	end
	if RunService:IsStudio() and workspace:GetAttribute("EchowingLocalCues") then
		return "rbxasset://sounds/SuperheroPetEchowing/" .. name .. ".wav", 1, true
	end
	return "rbxasset://sounds/" .. row[3], row[4], false
end

local function play(s, name, position, elapsed, follow)
	if s.sounded[name] then
		return
	end
	s.sounded[name] = true
	local row = cues[name]
	if elapsed > math.min(row[1] * 0.55, 0.13) then
		return
	end
	local source, sound, release = G.AudioSource()
	if not source then
		return
	end
	local id, pitch, original = asset(name, row)
	source.Position = position
	sound.SoundId = id
	sound.PlaybackSpeed = pitch
	local overlapped = #CollectionService:GetTagged("EchowingCombatWarning") > 0
	local volume = row[2] * (if overlapped and (name == "ChorusContact" or name == "BurstContact") then 0.64 else 1)
	sound.Volume = volume
	sound.TimePosition = if sound.IsLoaded then elapsed * pitch else 0
	sound:Play()
	table.insert(s.audio, {
		elapsed = elapsed,
		duration = row[1],
		part = source,
		sound = sound,
		volume = volume,
		follow = follow,
		release = release,
		original = original,
	})
end

function Audio.Update(s, now, dt)
	local accepted, released, hit = s.accept, s.release, s.hit
	local action = accepted.slot
	if action == 2 or action == 5 then
		local age = now - accepted.acceptedAt - 0.04
		if age >= 0 then
			play(s, if action == 2 then "Charge" else "ChorusCharge", s:socket("Hand").Position, age, "Hand")
		end
	end
	if released and now >= released.releaseAt then
		local cue = ({ "Sweep", "BurstLaunch", "Needle", "Fan", "ChorusLaunch" })[action]
		local age = now - released.releaseAt
		local socket = if action == 1 and accepted.actor == "Bat" then s.launchPet else s.launchHand
		play(s, cue, socket, age)
		if action == 4 and age >= 0.12 then
			play(s, "FanEcho", if accepted.solo then released.origin else s.launchPet, age - 0.12)
		end
	end
	if hit and now >= hit.resolvedAt and hit.outcome ~= "air" and hit.outcome ~= "canceled" then
		local cue = if action == 2
			then "BurstContact"
			elseif action == 3 then "NeedleContact"
			elseif action == 5 then "ChorusContact"
			else nil
		if cue then
			play(s, cue, hit.point, now - hit.resolvedAt)
		end
	end
	for index = #s.audio, 1, -1 do
		local item = s.audio[index]
		item.elapsed += dt
		if item.elapsed >= item.duration then
			item.release()
			table.remove(s.audio, index)
		else
			if item.follow then
				item.part.Position = s:socket(item.follow).Position
			end
			if not item.original then
				local age = item.elapsed / item.duration
				item.sound.Volume = item.volume * math.min(1, age * 8, (1 - age) * 2.7)
			end
		end
	end
end

function Audio.Clear(s)
	for _, item in s.audio do
		item.release()
	end
	table.clear(s.audio)
end

function Audio.Preload()
	task.spawn(function()
		local assets = {}
		for name, row in cues do
			local id = asset(name, row)
			if not table.find(assets, id) then
				table.insert(assets, id)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(assets)
		end)
	end)
end

return Audio
