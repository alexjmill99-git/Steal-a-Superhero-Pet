-- Creature movement follows the pose sampled by PetController on this frame.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sound = require(script.Parent.Parent.feedback.Sound)
local BodyPlanPose = require(ReplicatedStorage.Shared.Pets.BodyPlanPose)

local Music = require(script.Parent.Parent.feedback.Music)

local Audio = {}
local home = true
local tau = 2 * math.pi
local radius = 50
local random = Random.new()
local hoof = { S03 = true, S20 = true, S34 = true, S50 = true, L06 = true, E01 = true }
local heavy = { S47 = true, S49 = true, L17 = true }
local hover = { serpent = true, cephalopod = true, medusa = true }
local steps = {
	hexapod = "PetStepBug", octopod = "PetStepBug", sprawler = "PetStepBug",
	hopper = "PetHop", pinniped = "PetStepHeavy", swimmer = "PetSwim",
	avian = "PetFlap", ray = "PetFlap", hollowhoof = "PetStepHoof",
}

local function onTeam(r)
	return r.role == "Primary" or r.role == "Support"
end

local function audible(r)
	if not r.frame or r.role == "Recovery" then
		return false
	end
	if onTeam(r) and r.owner == Players.LocalPlayer then
		return true
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and (root.Position - r.frame.Position).Magnitude <= radius
end

local function bind(r, now)
	local profile = BodyPlanPose.Get(r.species)
	local kind = if profile then profile.kind elseif r.species == "S02" then "avian" else "quadruped"
	local size = math.max(r.body.BarHeight, r.body.BodyRadius * 1.5)
	local cue = steps[kind]
	if not cue and not hover[kind] then
		cue = if hoof[r.species] then "PetStepHoof"
			elseif heavy[r.species] or size >= 10 then "PetStepHeavy" else "PetStepPaw"
	end
	local state = {
		kind = kind,
		cue = cue,
		pitch = math.clamp((6 / math.max(1, size)) ^ 0.32, 0.72, 1.22),
		callAt = now + random:NextNumber(20, 40),
		feet = {},
	}
	r.creatureAudio = state
	return state
end

local function play(r, cue, volume)
	Sound.Play(cue, {
		origin = r.frame.Position,
		pitch = r.creatureAudio.pitch,
		volume = volume,
		rollOffMax = radius,
	})
end

local function stopHover(s)
	if s.hover then
		s.hover.Stop()
		s.hover = nil
	end
end

local function stopVocal(s)
	if s.stopVocal then
		s.stopVocal()
		s.stopVocal = nil
	end
	s.castId = nil
end

-- Attribute refresh also runs on pen changes and recovery. Only a new team slot
-- earns a chirp, not a respawn, a change of rank, or walking into earshot.
function Audio.Team(r, team)
	if not team then
		r.audioJoined = nil
	elseif r.audioTeam == false then
		r.audioJoined = true
	end
	r.audioTeam = team
end

function Audio.Hide(r)
	local s = r.creatureAudio
	if s then
		stopHover(s)
		stopVocal(s)
		r.creatureAudio = nil
	end
end

-- The old effects and CastDirector have different pose paths. Both receive this
-- accepted cast with kit = the equipped body, even for a borrowed move set.
function Audio.Cast(records, event, p)
	if (event ~= "CastAccepted" and event ~= "CastResolved") or p.replay or not p.castId then
		return
	end
	local owner = records[p.ownerId]
	local r = owner and owner.residents[p.kit]
	local s = r and r.creatureAudio
	if not s then
		return
	end
	if event == "CastResolved" then
		if p.outcome == "canceled" and s.castId == p.castId then
			stopVocal(s)
		end
		return
	end
	if p.actor == "Player" or (p.slot ~= 2 and p.slot ~= 5) or not onTeam(r)
		or not audible(r) or s.castId == p.castId then
		return
	end
	stopVocal(s)
	s.castId = p.castId
	s.stopVocal = Sound.PlayLayers({ {
		cue = "PetCastVocal", origin = r.frame.Position, pitch = s.pitch, volume = 0.36, rollOffMax = radius,
	} })
end

function Audio.Start(records)
	Music.ObserveLocation(function(location)
		home = location == "Hub" or location == "HomePlot"
	end)
	local fx = ReplicatedStorage:WaitForChild("EchowingNet"):WaitForChild("CastFX")
	fx.OnClientEvent:Connect(function(event, payload)
		Audio.Cast(records, event, payload)
	end)
end

-- Distance-driven feet may replant before the nominal phase on a turn.
-- Fold simultaneous diagonal or tripod contacts into one sound.
local function planted(s, tracks, field)
	local landed = false
	for name, track in tracks do
		local down = if field == "swing" then not track.swing else track[field] == true
		if down and s.feet[name] == false then
			landed = true
		end
		s.feet[name] = down
	end
	return landed
end

local function contact(r, s)
	local body = r.bodyPlan
	local kit = r.kit7State
	local phase = if body then body.phase elseif kit then kit.gait else r.wingPhase
	local kind, cue = s.kind, s.cue
	local offset, count = 0.25, 2 -- diagonal stance begins at the two extrema of sin(phase)
	if kind == "bird" then
		if body and (body.fly or 0) > 0.5 then
			cue = "PetFlap"
			phase = body.wingClock or body.timePhase or phase
		elseif body and body.gait then
			return "PetStepPaw", planted(s, body.gait.feet, "stance")
		else
			cue = "PetStepPaw"
		end
	elseif kind == "hexapod" then
		if body and body.fpTrack and next(body.fpTrack) then
			return cue, planted(s, body.fpTrack, "swing")
		end
		phase = if body then body.fpPhase or phase else phase
		offset = 0
	elseif body and (body.fpTrack or body.hhTrack) then
		local tracks = body.fpTrack or body.hhTrack
		if next(tracks) then
			return cue, planted(s, tracks, "on")
		end
	end
	if cue == "PetFlap" then
		phase = if kit then kit.beat else phase
		offset, count = 0.5, 1 -- halfway through the downstroke
	elseif kind == "hopper" then
		offset, count = 0.16, 1 -- spring at push-off, the take includes the landing
	elseif kind == "wrathjaw" then
		offset = 0.33 -- hind-foot landing at the end of the authored swing
	elseif kind == "pinniped" then
		offset, count = 0.5, 1
	elseif kind == "swimmer" or hover[kind] then
		offset, count = 0, 1
	end
	local cycle = (phase / tau - offset) % 1
	local last = s.cycle
	s.cycle = cycle
	local hit = last and s.lastCue == cue and (cycle < last or math.floor(cycle * count) > math.floor(last * count))
	s.lastCue = cue
	return cue, hit
end

function Audio.Step(r, now, snap)
	local s = r.creatureAudio or bind(r, now)
	local team = onTeam(r)
	local warped = team and s.team and r.warp and r.warp ~= s.warp
	local joined = team and r.audioJoined
	r.audioJoined = nil
	s.team, s.warp = team, r.warp
	if (home and not team) or not audible(r) then
		stopHover(s)
		s.hoverAttempted = nil
		stopVocal(s)
		s.cycle = nil
		table.clear(s.feet)
		return
	end
	if not team then
		stopVocal(s)
	end
	if joined and r.owner == Players.LocalPlayer then
		play(r, "PetEquipCall", 0.28)
	elseif warped then
		play(r, "PetWarp", 0.32)
	end

	local cue, hit = contact(r, s)
	local moving = r.flight > 0.3
	local idle = not moving and not r.cast
	-- The plaza and home plots have no idle chorus. In the field, only the
	-- local primary can sustain a resting loop or call while the player waits.
	local solo = not home and r.owner == Players.LocalPlayer and r.role == "Primary"
	local floating = (hover[s.kind] and moving) or (idle and solo and (hover[s.kind] or cue == "PetFlap"))
	if floating then
		if not s.hover and (not s.hoverAttempted or hit) then
			s.hoverAttempted = true
			s.hover = Sound.StartLoop("PetHover", {
				parent = r.model.PrimaryPart, pitch = s.pitch, volume = 0.15, rollOffMax = radius, fadeIn = 0.15,
			})
		end
		if s.hover then
			local phase = if r.bodyPlan then r.bodyPlan.wingClock or r.bodyPlan.timePhase or r.bodyPlan.phase
				elseif r.kit7State then r.kit7State.beat else r.wingPhase
			s.hover.SetVolume(0.15 + 0.10 * math.max(0, math.sin(phase)))
		end
	else
		stopHover(s)
		s.hoverAttempted = nil
		if moving and not snap and hit and cue and not r.cast then
			play(r, cue, if r.role == "Primary" then 0.14 else 0.07)
		end
	end
	if solo and idle and now >= s.callAt then
		s.callAt = now + random:NextNumber(20, 40)
		play(r, "PetCall", 0.3)
	end
end

return Audio
