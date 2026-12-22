local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Geometry = require(script.Parent.RosterPetGeometry)
local Pets = require(script.Parent.PetController)
local CastDirector = require(script.Parent.CastDirector) -- migrated casts only (AbilityOverhaul gate)

local CastAudio = require(game.ReplicatedStorage.Shared.Pets.CastSoundPalettes)
local Sound = require(script.Parent.Parent.feedback.Sound)
CastAudio.Register(Sound)

local Effects = {}
local active, predictions = {}, {}
local localPlayer = Players.LocalPlayer
local playNiagara
local container

local tails = { 0.18, 0.75, 0.68, 1.30, 2.20 }

local function castFolder(payload)
	if not container then
		container = Instance.new("Folder")
		container.Name = "RosterPetCasts"
		container.Parent = Workspace
	end
	local folder = Instance.new("Folder")
	folder.Name = payload.action
	folder:SetAttribute("CastId", payload.castId)
	folder:SetAttribute("Caster", payload.actor)
	folder:SetAttribute("OwnerUserId", payload.ownerId)
	folder.Parent = container
	return folder
end

local function getSocket(state, name)
	local p = state.accept
	if p.actor == "Player" then
		return Pets.GetSocket(p.ownerId, "Hand")
	end
	return Pets.GetSocket(p.ownerId, name or "CastOrigin", state.pet.Id)
end

local function castSound(state, phase, position)
	CastAudio.Phase(Sound, state, phase, position)
end

local function pose(p)
	Pets.Pose(p.ownerId, p.action, p.acceptedAt, p.releaseAt, p.actor, p.aim, p.solo, p.targetId)
end

local function finish(key)
	local state = active[key]
	if not state then
		return
	end
	active[key] = nil
	if not state.resolved then
		CastAudio.Stop(state.castVoices)
	end
	for _, stop in ipairs(state.cleanup) do
		stop()
	end
	Geometry.Cleanup(state)
	state.folder:Destroy()
end

local function start(key, payload, pet)
	local camera = Workspace.CurrentCamera
	local state = {
		accept = payload,
		pet = pet,
		move = pet.Moves[payload.slot],
		folder = castFolder(payload),
		reduced = localPlayer:GetAttribute("ReducedEffects") == true
			or (camera and (camera.CFrame.Position - payload.origin).Magnitude > 90)
			or false,
		expires = payload.releaseAt + 1.8,
		cleanup = {},
		chargeVoices = {},
		castVoices = {},
		contacted = {},
	}
	state.socket = function(name)
		return getSocket(state, name)
	end
	Geometry.Prepare(state)
	active[key] = state
	return state
end

local function cue(state, stage, frame, at, duration, scale, follow)
	if not playNiagara then
		return
	end
	local stop = playNiagara({
		action = state.move.id,
		petId = state.pet.Id,
		slot = state.move.slot,
		stage = stage,
		frame = frame,
		at = at,
		duration = duration,
		scale = scale,
		follow = follow,
		reduced = state.reduced,
		folder = state.folder,
	})
	if type(stop) == "function" then
		table.insert(state.cleanup, stop)
	end
end

local function measureRelease(payload)
	local stopAt = payload.impactAt or payload.releaseAt
	for _, at in ipairs(payload.beatTimes or {}) do
		stopAt = math.max(stopAt, at)
	end
	for _, sweep in ipairs(payload.laneSweeps or {}) do
		stopAt = math.max(stopAt, sweep.endsAt)
	end
	return stopAt
end

local function plantedLaneContact(state, sweep)
	if state.contacted[sweep.beat] then
		return true
	end
	local span = sweep.finish - sweep.start
	if sweep.width <= 0.015 or Vector3.new(span.X, 0, span.Z).Magnitude <= 0.015 then
		return false
	end
	state.contacted[sweep.beat] = true
	castSound(state, "Thump", sweep.start:Lerp(sweep.finish, 0.5))
	local stations = if state.reduced then 3 else 5
	local scale = math.clamp(sweep.width * 0.44, 4.4, 9.6)
	for station = 1, stations do
		local point = sweep.start:Lerp(sweep.finish, (station - 0.5) / stations)
		cue(state, "contact", Geometry.ContactFrame(state, point), sweep.startsAt, 0.30, scale)
	end
	return true
end

local function contact(state, p, resolved)
	if not p.point then
		return
	end
	local beat = p.beat or 1
	for _, sweep in ipairs(state.release and state.release.laneSweeps or {}) do
		if sweep.instant and sweep.beat == beat and plantedLaneContact(state, sweep) then
			return
		end
	end
	-- Individual targets may be met over many heartbeat intervals while a lane
	-- head travels. Keep sparks on its visible edge and accent each beat once.
	if not state.contacted[beat] or (resolved and p.outcome == "wall") then
		state.contacted[beat] = true
		castSound(state, "Thump", p.point)
		local at = p.impactAt or p.resolvedAt or Workspace:GetServerTimeNow()
		local ready = Geometry.ContactFrame(state, p.point)
		cue(state, "contact", ready, at, if state.move.slot == 1 then 0.16 else 0.28, if state.move.slot == 1 then 3.4 else 5.4)
	end
end

local function render()
	local now = Workspace:GetServerTimeNow()
	for key, state in pairs(active) do
		if now >= state.expires then
			local pending = state.accept.sequence
			if pending and predictions[pending] == key then
				predictions[pending] = nil
			end
			finish(key)
			continue
		end

		local release = state.release
		local source = if release then nil else state.socket()
		Geometry.Draw(state, now, source)
		if source then
			for _, voice in state.chargeVoices do
				voice.SetPosition(source.Position)
			end
		end
		if not release then
			if source and not state.sourceCued and now < state.accept.releaseAt then
				state.sourceCued = true
				cue(
					state,
					"source",
					source,
					state.accept.acceptedAt,
					math.max(0.08, state.accept.releaseAt - state.accept.acceptedAt),
					2.1,
					function()
						return if not state.release then state.socket() else nil
					end
				)
			end
		else
			if not state.releaseCued then
				state.releaseCued = true
				cue(state, "release", state.launchFrame, release.releaseAt, 0.17, if state.move.slot == 1 then 2.8 else 4.2)
				if state.headFrame then
					cue(
						state,
						"travel",
						state.headFrame,
						release.releaseAt,
						math.max(0.10, state.motionEndsAt - release.releaseAt),
						if state.move.slot == 1 then 3.0 else 5.0,
						function()
							return state.headFrame
						end
					)
				end
			end
			for _, sweep in ipairs(release.laneSweeps or {}) do
				if sweep.instant and now >= sweep.startsAt then
					plantedLaneContact(state, sweep)
				end
			end
		end
	end
end

function Effects.SetNiagara(callback)
	playNiagara = callback
end

function Effects.Predict(payload, pet)
	if not Geometry.Has(payload.action) then
		return
	end
	local key = "RosterPrediction" .. payload.sequence
	predictions[payload.sequence] = key
	pose(payload)
	start(key, payload, pet)
end

function Effects.CancelPrediction(sequence)
	local key = predictions[sequence]
	local state = key and active[key]
	predictions[sequence] = nil
	if state then
		Pets.CancelPose(state.accept.ownerId, state.accept.acceptedAt)
		finish(key)
	end
end

function Effects.Event(kind, payload, pet)
	-- Pet ability overhaul: events of a migrated cast go to the Cast Director only (no legacy draw).
	if CastDirector.IsMigrated(payload) then
		CastDirector.Event(kind, payload, { speciesId = pet.Id })
		return
	end
	if not Geometry.Has(payload.action) then
		return
	end
	local key = payload.castId
	if kind == "CastAccepted" then
		if payload.replay or active[key] then
			return
		end
		local isManualOwner = payload.ownerId == localPlayer.UserId and payload.actor == "Player"
		local predicted = if isManualOwner then predictions[payload.sequence] else nil
		local state = predicted and active[predicted]
		if state and state.accept.token == payload.token and state.accept.action == payload.action then
			Pets.AdoptPose(
				payload.ownerId,
				state.accept.acceptedAt,
				payload.acceptedAt,
				payload.releaseAt,
				payload.aim,
				payload.targetId
			)
			predictions[payload.sequence], active[predicted] = nil, nil
			state.accept = payload
			state.expires = payload.releaseAt + 1.8
			state.folder:SetAttribute("CastId", key)
			active[key] = state
		else
			pose(payload)
			state = start(key, payload, pet)
		end
		local source = state.socket()
		castSound(state, "Riser", if source then source.Position else payload.origin)
		return
	end

	local state = key and active[key]
	if not state then
		return
	end
	if kind == "CastReleased" then
		local launch = state.socket()
		state.launchFrame = launch or CFrame.lookAlong(payload.launchOrigin or payload.origin, payload.direction)
		state.release = payload
		CastAudio.Stop(state.chargeVoices)
		castSound(state, "Crack", state.launchFrame.Position)
		castSound(state, "Sting", state.launchFrame.Position)
		Pets.SyncRelease(
			state.accept.ownerId,
			state.accept.acceptedAt,
			payload.releaseAt,
			payload.beatTimes,
			if state.accept.actor == "Player" then nil else state.pet.Id
		)
		state.motionEndsAt = measureRelease(payload)
		state.expires = state.motionEndsAt + tails[state.move.slot] + 0.35
		Geometry.Release(state)
	elseif kind == "CastPulse" or kind == "CastResolved" then
		if payload.outcome == "canceled" then
			local p = state.accept
			Pets.CancelPose(p.ownerId, p.acceptedAt, if p.actor == "Player" then nil else state.pet.Id)
			finish(key)
			return
		end
		local resolved = kind == "CastResolved"
		contact(state, payload, resolved)
		if resolved then
			local at = payload.resolvedAt or Workspace:GetServerTimeNow()
			state.resolved = payload
			state.expires = at + tails[state.move.slot]
			if payload.point then
				castSound(state, "Tail", payload.point)
				cue(
					state,
					"decay",
					Geometry.ContactFrame(state, payload.point),
					at,
					tails[state.move.slot],
					if state.move.slot >= 4 then 5.1 else 3.1
				)
			end
		end
	end
end

RunService:BindToRenderStep("RosterPetCastGeometry", Enum.RenderPriority.Character.Value + 3, render)

return Effects
