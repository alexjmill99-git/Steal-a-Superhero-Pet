--!nonstrict
-- Avatar cast animator: the player's universal cast animation for each ability key.
--
-- The clips are authored in Blender (tools/avatar_cast/AvatarCasts.blend), baked to R15 joint
-- transforms and uploaded as group Animation assets; AvatarCastClips lists their ids and marker
-- times. Every pet plays the same clip for a key, so the gestures are generic casting motions that
-- release with the right hand (the avatar's Hand effect socket) aimed straight ahead.
--
-- Step drives the LOCAL avatar only. Animator playback on your own character replicates, so other
-- players see the same clip with no extra traffic. Aim runs on every client for every caster: a
-- small waist and neck yaw toward that cast's target, layered over the animation in PreSimulation.
--
-- Timing: the wind-up plays at whatever rate lands the clip's Release frame on the move's server
-- release (phase.release), then the clip runs at normal speed. Playback follows the cast clock, so
-- owner hit-stop (which slows that clock) briefly holds the pose. Standing casts play the
-- full-body clip; moving casts cross-fade to the upper-body variant so the legs keep their gait.
-- Each clip has two track instances that alternate, so back-to-back casts cross-fade (MB1's A/B
-- strokes chain this way) instead of restarting one track.

local Clips = require(script.Parent.AvatarCastClips)

local AvatarCast = {}

local clamp, abs, max, exp, atan2, rad = math.clamp, math.abs, math.max, math.exp, math.atan2, math.rad

local FADE_IN = 0.07 -- seconds: blend from locomotion into the cast pose
local CANCEL_FADE = 0.12 -- seconds: a rejected or cancelled cast blends out
local INTERRUPT_FADE = 0.1 -- seconds: the previous cast hands over to the next
local SPEED_EPSILON = 0.04 -- skip AdjustSpeed calls smaller than this (they replicate)
local WEIGHT_EPSILON = 0.05

local function smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- ── Track playback (local avatar) ────────────────────────────────────────────────────────────────
local function stateOf(record)
	local state = record.avatarCast
	if not state then
		state = { tracks = {}, flip = {}, moving = 0 }
		record.avatarCast = state
	end
	return state
end

local function animatorOf(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator and humanoid.Health > 0 then
		return animator, humanoid
	end
	return nil
end

local function loadPair(state, clip)
	-- Two instances per clip so a recast cross-fades from the old instance into the new one.
	local pairs_ = state.tracks[clip]
	if not pairs_ then
		pairs_ = {}
		for i = 1, 2 do
			local pair = {}
			for _, variant in { "full", "upper" } do
				local animation = Instance.new("Animation")
				animation.AnimationId = clip[variant]
				local track = state.animator:LoadAnimation(animation)
				track.Priority = Enum.AnimationPriority.Action
				track.Looped = false
				pair[variant] = track
			end
			pairs_[i] = pair
		end
		state.tracks[clip] = pairs_
	end
	state.flip[clip] = 3 - (state.flip[clip] or 2)
	return pairs_[state.flip[clip]]
end

local function stopCast(state, fade)
	local cast = state.cast
	if cast then
		if not cast.ending then
			cast.full:Stop(fade)
			cast.upper:Stop(fade)
		end
		state.cast = nil
	end
end

local function segmentFor(record, clip, phase)
	local segments = clip.segments
	if not segments.A then
		return segments[1]
	end
	-- MB1: alternate strokes while pressed again inside the combo window; a pause restarts on A.
	local combo = record.avatarCombo or { at = -math.huge, stroke = "B" }
	local chained = phase.start - combo.at < Clips.ComboWindow
	combo.stroke = if chained and combo.stroke == "A" then "B" else "A"
	combo.at = phase.start
	record.avatarCombo = combo
	return segments[combo.stroke]
end

local function begin(record, state, phase)
	local clip = Clips.BySlot[phase.slot or 0] or Clips.F
	local segment = segmentFor(record, clip, phase)
	stopCast(state, INTERRUPT_FADE)
	local pair = loadPair(state, clip)
	local standing = 1 - state.moving
	local wFull, wUpper = max(0.01, standing), max(0.01, 1 - standing)
	pair.full:Play(FADE_IN, wFull, 1)
	pair.upper:Play(FADE_IN, wUpper, 1)
	pair.full.TimePosition = segment.start
	pair.upper.TimePosition = segment.start
	local cast = {
		phase = phase,
		segment = segment,
		full = pair.full,
		upper = pair.upper,
		speed = 1,
		wFull = wFull,
		wUpper = wUpper,
		lastNow = nil,
		lastClock = nil,
		rate = 1,
	}
	state.cast = cast
	return cast
end

local function movingTarget(character, humanoid)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return 0
	end
	local v = root.AssemblyLinearVelocity
	if humanoid.FloorMaterial == Enum.Material.Air or abs(v.Y) > 8 then
		return 1
	end
	return smooth((Vector2.new(v.X, v.Z).Magnitude - 1.5) / 6)
end

-- Advance the local avatar's cast. `now` is the cast clock (server time less owner hit-stop).
-- Returns false once `phase` has played out, so the caller can clear it.
function AvatarCast.Step(record, character, phase, now)
	local state = stateOf(record)
	local animator, humanoid = animatorOf(character)
	if state.animator ~= animator then
		-- New character or death: old tracks belong to a gone Animator.
		state.cast = nil
		state.animator = animator
		table.clear(state.tracks)
		table.clear(state.flip)
	end
	if not animator then
		return false
	end
	local clock = os.clock()
	local dt = clamp(clock - (state.clock or clock), 0, 0.1)
	state.clock = clock
	state.moving += (movingTarget(character, humanoid) - state.moving) * (1 - exp(-8 * dt))

	local cast = state.cast
	if phase and (not cast or cast.phase ~= phase) then
		cast = begin(record, state, phase)
	elseif not phase then
		stopCast(state, CANCEL_FADE)
		return true
	end
	if not cast then
		return false
	end

	local segment = cast.segment
	local windup = max(0.03, phase.release - phase.start)
	local before = now < phase.release
	local desired = if before
		then segment.start + clamp((now - phase.start) / windup, 0, 1) * (segment.release - segment.start)
		else segment.release + (now - phase.release)

	-- Rate of the cast clock against real time: about 1, near 0 during the owner's hit-stop.
	if cast.lastNow and dt > 0 then
		local rate = clamp((now - cast.lastNow) / dt, 0, 2)
		cast.rate += (rate - cast.rate) * (1 - exp(-25 * dt))
	end
	cast.lastNow = now

	if cast.ending then
		if clock >= cast.endsAt then
			state.cast = nil
			return false
		end
		return true
	end
	if desired >= segment.fade or now > phase.release + 6 then
		-- Blend back to locomotion from the clip's last held pose.
		local fade = max(0.08, segment.stop - segment.fade)
		cast.full:Stop(fade)
		cast.upper:Stop(fade)
		cast.ending, cast.endsAt = true, clock + fade
		return true
	end

	-- Speed: the nominal warp, scaled by the cast clock, plus a correction toward the clock.
	local nominal = if before then (segment.release - segment.start) / windup else 1
	local speed = clamp(nominal * cast.rate + (desired - cast.full.TimePosition) * 8, 0, 4)
	if abs(speed - cast.speed) > SPEED_EPSILON or (speed == 0) ~= (cast.speed == 0) then
		cast.full:AdjustSpeed(speed)
		cast.upper:AdjustSpeed(speed)
		cast.speed = speed
	end

	-- Weights: full body while standing, upper body (legs keep the gait) while moving.
	local wFull, wUpper = max(0.01, 1 - state.moving), max(0.01, state.moving)
	if abs(wFull - cast.wFull) > WEIGHT_EPSILON or (wFull <= 0.011) ~= (cast.wFull <= 0.011) then
		cast.full:AdjustWeight(wFull, 0.1)
		cast.upper:AdjustWeight(wUpper, 0.1)
		cast.wFull, cast.wUpper = wFull, wUpper
	end
	return true
end

-- ── Aim layer (every caster, every client) ───────────────────────────────────────────────────────
local function jointIn(character, partName, jointName)
	local part = character:FindFirstChild(partName)
	local joint = part and part:FindFirstChild(jointName)
	if joint and (joint:IsA("Motor6D") or (joint:IsA("AnimationConstraint") and joint.Attachment0)) then
		return joint
	end
	return nil
end

local function restOf(joint)
	return (if joint:IsA("Motor6D") then joint.C0 else joint.Attachment0.CFrame).Rotation
end

local function aimEnvelope(phase, now)
	local windup = max(0.03, phase.release - phase.start)
	return smooth((now - phase.start) / max(0.06, 0.6 * windup)) * (1 - smooth((now - phase.release - 0.35) / 0.4))
end

-- Turn the upper body toward the cast's live target (waist 60%, neck 40%, at most 70 degrees),
-- composed onto whatever the Animator wrote this frame.
function AvatarCast.Aim(record, character, phase, now, aimPoint)
	local state = record.avatarAim
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local yawTarget = 0
	if phase and root and aimPoint then
		local flat = root.CFrame:VectorToObjectSpace(aimPoint - root.Position)
		if Vector2.new(flat.X, flat.Z).Magnitude > 0.5 then
			yawTarget = clamp(atan2(-flat.X, -flat.Z), -rad(70), rad(70)) * aimEnvelope(phase, now)
		end
	end
	if not state then
		if yawTarget == 0 or not root then
			return
		end
		state = { character = character, yaw = 0, velocity = 0, joints = {} }
		for share, path in { [0.6] = { "UpperTorso", "Waist" }, [0.4] = { "Head", "Neck" } } do
			local joint = jointIn(character, path[1], path[2])
				or (path[2] == "Neck" and jointIn(character, "Torso", "Neck"))
			if joint then
				local rest = restOf(joint)
				table.insert(state.joints, { joint = joint, share = share, rest = rest, restInv = rest:Inverse() })
			end
		end
		record.avatarAim = state
	end
	local clock = os.clock()
	local dt = clamp(clock - (state.clock or clock), 0, 0.05)
	state.clock = clock
	local w = math.pi * 2 * 5
	state.velocity += ((yawTarget - state.yaw) * w * w - state.velocity * 2 * w) * dt
	state.yaw += state.velocity * dt
	local done = state.character ~= character or (not phase and abs(state.yaw) < 1e-3 and abs(state.velocity) < 1e-2)
	for _, entry in state.joints do
		local joint = entry.joint
		if joint.Parent then
			-- The Animator rewrites Transform each frame it drives the joint; when it did not,
			-- reuse last frame's base so the offset never compounds.
			local current = joint.Transform
			local base = if entry.written and current:FuzzyEq(entry.written, 1e-5) then entry.base else current
			if done then
				joint.Transform = base
			else
				local value = entry.restInv * CFrame.Angles(0, state.yaw * entry.share, 0) * entry.rest * base
				joint.Transform = value
				entry.base, entry.written = base, value
			end
		end
	end
	if done then
		record.avatarAim = nil
	end
end

return AvatarCast
