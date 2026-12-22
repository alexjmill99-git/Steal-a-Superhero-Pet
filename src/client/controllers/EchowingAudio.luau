local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sound = require(script.Parent.Parent.feedback.Sound)
local CastAudio = require(ReplicatedStorage.Shared.Pets.CastSoundPalettes)
CastAudio.Register(Sound)
local AudioSlots = { "M1", "E", "F", "R", "Q" }

local Audio = {}

-- Keep each authored Echowing beat while sourcing its sonic pressure, chirp
-- and echo layers from the replacement bank, including during Studio Play.
local cues = {
	Sweep = { 0.12, 0.34, "Crack" }, Charge = { 0.54, 0.24, "Riser" },
	BurstLaunch = { 0.15, 0.29, "Crack" }, BurstContact = { 0.22, 0.60, "Thump" },
	Needle = { 0.08, 0.30, "Crack" }, NeedleContact = { 0.08, 0.19, "Thump" },
	Fan = { 0.27, 0.47, "Crack" }, FanEcho = { 0.22, 0.24, "Tail" },
	ChorusCharge = { 0.48, 0.31, "Riser" }, ChorusLaunch = { 0.18, 0.33, "Crack" },
	ChorusContact = { 0.36, 0.67, "Thump" }, Sting = { 0.6, 0.55, "Sting" },
}

local function play(s, name, position, elapsed, follow)
	if s.sounded[name] then return end
	s.sounded[name] = true
	local row = cues[name]
	local charge = row[3] == "Riser"
	if not charge and elapsed > math.min(row[1] * 0.55, 0.13) then return end
	local slot = AudioSlots[s.accept.slot]
	local _, speed = CastAudio.Timing("S02", slot)
	local overlapped = #CollectionService:GetTagged("EchowingCombatWarning") > 0
	local scale = row[2] * (if overlapped and (name == "ChorusContact" or name == "BurstContact") then 0.64 else 1)
	for _, key in CastAudio.Resolve("S02", slot, row[3], s.localOwner) do
		local voice = CastAudio.StartVoice(Sound, key, {
			origin = position, duration = if charge then s.accept.releaseAt - workspace:GetServerTimeNow() else row[1] - elapsed, pitch = speed,
			volume = scale, offset = elapsed, alignEnd = row[3] == "Riser",
			rollOffMin = 10, rollOffMax = 90,
		})
		if voice then
			table.insert(s.audio, { voice = voice, follow = follow })
		end
	end
end

function Audio.Update(s, now, _dt)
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
		if action == 5 and s.localOwner then
			play(s, "Sting", nil, age)
		end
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
		if item.voice.stopped then
			table.remove(s.audio, index)
		elseif item.follow then
			item.voice.SetPosition(s:socket(item.follow).Position)
		end
	end
end

function Audio.Clear(s)
	for _, item in s.audio do
		item.voice.Stop()
	end
	table.clear(s.audio)
end

function Audio.Preload()
	task.spawn(function()
		local names = {}
		for _, slot in AudioSlots do
			for _, row in cues do
				for _, key in CastAudio.Resolve("S02", slot, row[3], true) do
					table.insert(names, key)
				end
			end
		end
		Sound.Preload(names)
	end)
end

return Audio
