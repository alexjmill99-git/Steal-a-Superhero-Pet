-- The director's track names describe the blocking. The performer supplies the anatomy.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BodyPlanPose = require(ReplicatedStorage.Shared.Pets.BodyPlanPose)
local Shots = require(script.Parent.CinematicShots)

local CinematicPetCast = {}
local tau = 2 * math.pi
local rad = math.rad

local performers = {
	L02 = { role = "Rapierfin" },
	L03 = { role = "Stillwind" },
}

local function smooth(x)
	local u = math.clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

local function ramp(t, a, b)
	return smooth((t - a) / (b - a))
end

-- The gait clock follows distance along the authored track. Integrating it once also gives
-- frame stepping, a cold seek and ordinary playback the same pose on a release marker.
local function gaitTrack(role, profile)
	local track = Shots.actors[role]
	local samples = {}
	local cycles = 0
	for i, row in track do
		local a, b = track[math.max(i - 1, 1)], track[math.min(i + 1, #track)]
		if a[#a] == 2 then
			a = row
		end
		if row[#row] == 2 then
			b = row
		end
		local distance = Vector3.new(b[2] - a[2], b[3] - a[3], b[4] - a[4]).Magnitude
		local travel = smooth(distance / (math.max(b[1] - a[1], 0.001) * 17))
		local frequency = (1 - travel) / profile.cycle.idle_s + travel / profile.cycle.travel_s
		local prev = samples[i - 1]
		if prev then
			cycles += (row[1] - prev.time) * (frequency + prev.frequency) * 0.5
		end
		samples[i] = { time = row[1], travel = travel, frequency = frequency, cycles = cycles }
	end
	return samples
end

local function sampleGait(samples, i, t)
	while i < #samples and samples[i + 1].time <= t do
		i += 1
	end
	while i > 1 and samples[i].time > t do
		i -= 1
	end
	local a, b = samples[i], samples[math.min(i + 1, #samples)]
	local u = math.clamp((t - a.time) / math.max(0.001, b.time - a.time), 0, 1)
	return i, a.travel + (b.travel - a.travel) * u, tau * (a.cycles + (b.cycles - a.cycles) * u)
end

local function castWeights(beat, scene, lag)
	local t = scene - lag
	local lead = math.min(0.15, (beat.release - beat.windup) * 0.42)
	local load = ramp(t, beat.windup, beat.release - lead)
	local through = ramp(t, beat.release - lead, beat.release + 0.075)
	local leave = beat.braceUntil or beat.hit
	return load * (1 - through), through * (1 - ramp(t, leave, leave + 0.36))
end

-- Follow the bill through a lateral cut. The harrier folds the wrists a beat
-- after the wing drives down so the charge peels off the primary feathers.
local function fin(set, load, reach, lag, through, flinch)
	set("Head", 8 * flinch, 13 * load - 16 * reach, 8 * reach)
	set("TailStock", 0, -23 * lag + 28 * through, 0)
	set("Fluke", 0, -14 * lag + 18 * through, 0)
end

local function wing(set, load, reach, lag, through, flinch)
	set("Head", -12 * load + 9 * reach + 14 * flinch, 0, 0)
	set("WingL", 0, 12 * load, 20 * load - 24 * reach)
	set("WingR", 0, -12 * load, -20 * load + 24 * reach)
	set("WristL", 0, 0, 16 * lag - 20 * through)
	set("WristR", 0, 0, -16 * lag + 20 * through)
end

local acting = { L02 = fin, L03 = wing }

function CinematicPetCast.Supports(species)
	return performers[species] ~= nil
end

function CinematicPetCast.new(species, parent, spec)
	local performer = performers[species]
	local profile = BodyPlanPose.Get(species)
	local source = BodyPlanPose.RigFor(species)
	if not (source and source.PrimaryPart and performer and profile) then
		return nil
	end
	local model = source:Clone()
	model.Name = "Stage" .. source.Name
	model:SetAttribute("SpeciesId", species)
	local scale = (spec and spec.scale) or 1
	if scale ~= 1 then
		model:ScaleTo(model:GetScale() * scale)
	end
	local pivot = model:GetPivot()
	-- The authored track is the visual centre. These rigs each have one visible skin plus
	-- transparent reference markers. Those markers must not move the visual centre.
	local offset = pivot:ToObjectSpace(CFrame.new(model.PrimaryPart.Position))
	local bones, bases = {}, {}
	for _, item in model:GetDescendants() do
		if item:IsA("Bone") then
			bones[item.Name] = item
			bases[item.Name] = pivot:ToObjectSpace(item.WorldCFrame).Rotation
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide, item.CanQuery, item.CanTouch = false, false, false
		end
	end
	model.Parent = parent

	local attacks, incoming = {}, {}
	for _, beat in Shots.openingStrikes do
		if beat.who == performer.role then
			table.insert(attacks, beat)
		end
		if beat.target == performer.role and beat.who == "Sealkeeper" and beat.move ~= "Captured" then
			table.insert(incoming, beat)
		end
	end
	local gait = gaitTrack(performer.role, profile)
	local gaitIndex, clock = 1, 0
	local state = BodyPlanPose.State()
	local overlay = {}
	local hidden = false
	local actor = { Model = model, Species = species, SpeciesId = species }

	local function add(name, pitch, yaw, roll)
		overlay[name] = CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
	end

	local function setBone(name, delta)
		local bone, basis = bones[name], bases[name]
		if bone and basis then
			local pose = CFrame.new(delta.Position * scale) * delta.Rotation
			if overlay[name] then
				pose *= overlay[name]
			end
			bone.Transform = basis:Inverse() * pose * basis
		end
	end

	local function perform(frame, scene)
		if hidden then
			return
		end
		clock = scene
		model:PivotTo(frame)
		local travel, phase
		gaitIndex, travel, phase = sampleGait(gait, gaitIndex, clock)
		local beat
		for _, row in attacks do
			if clock >= row.windup and clock <= (row.braceUntil or row.hit) + 0.41 then
				beat = row
			end
		end
		local load, reach, tipLoad, tipReach = 0, 0, 0, 0
		local castName
		if beat and clock >= beat.windup and clock <= (beat.braceUntil or beat.hit) + 0.41 then
			castName = beat.move
			load, reach = castWeights(beat, clock, 0)
			tipLoad, tipReach = castWeights(beat, clock, 0.043)
		end
		local flinch = 0
		for _, hit in incoming do
			local t = hit.hit
			local recoil = ramp(clock, t - 0.025, t + 0.105) * (1 - ramp(clock, t + 0.13, t + 0.49))
			flinch = math.max(flinch, recoil * (hit.accent or 1))
		end
		table.clear(overlay)
		acting[species](add, load, reach, tipLoad, tipReach, flinch)
		state.phase = phase % tau
		state.turn = frame.RightVector.Y * profile.turn.full_rate
		BodyPlanPose.Apply(species, state, {
			now = clock,
			dt = 0,
			travel = travel,
			load = load,
			release = reach,
			castName = castName,
			role = "Primary",
			look = frame.LookVector,
		}, setBone)
	end

	function actor.Step(centre, now, _dt, scene)
		perform(centre * offset:Inverse(), scene or now)
	end

	function actor.Socket(name)
		local joint = bones[name]
		return if joint then joint.TransformedWorldCFrame else nil
	end

	function actor.Hide(value)
		if hidden ~= value then
			hidden = value
			model.Parent = if value then nil else parent
		end
	end

	function actor.Cut()
		state = BodyPlanPose.State()
	end

	function actor.Destroy()
		model:Destroy()
	end
	return actor
end

return CinematicPetCast
