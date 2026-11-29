-- BodyPlanPose motion kind 'bird': function(p, state, input, add). Owner: claude-pilot-bird-1129 (S13).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local smooth = Core.smooth
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Bird (claude-pilot-bird-1129, S13 Haildrum). Draft for BodyPlanPose KINDS.bird.
-- PetController's travel is a smoothed moving/stopped flag with no speed, so the kind keeps a
-- timer: a short move walks with a bird head-bob; after `walk.takeoff_after_s` of travel the bird
-- takes off into the avian flap (legs tucked, tail as rudder); when it stops it glides down and
-- lands over `walk.land_s`. Every Haildrum cast is a peck, so a cast forces the ground pose.
-- Profile blocks: walk {}, flap {} (as avian), tail {}, perch {}, idle_tap {} (all optional
-- except flap). Signs: positive pitch lifts a forward-pointing part (beak up) and swings a
-- downward part forward (leg); for TailFan, which points back, positive pitch lowers the tip.
-- Drives Crest only when the template maps it (optional bone; missing bones are ignored by set).
-- Adds signals `air` (flight weight), `step` and `tap` for secondary layers.
local function bird(p, state, input, add)
	local g = p.walk or {}
	local w = p.flap
	local tl = p.tail or {}
	local f, load, release, now, dt =
		input.travel, input.load, input.release, input.now, math.clamp(input.dt or 0, 0, 0.1)
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / (p.breath.period_s or 2.4))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	-- Flight weight: rises after sustained travel, falls on stop or cast (land to peck).
	-- PetMoving flickers off for ~0.1 s during a follow (measured in Play), so the take-off timer
	-- decays at twice the rate instead of resetting on a dropout.
	state.moveT = if f > 0.3 then (state.moveT or 0) + dt else math.max(0, (state.moveT or 0) - 2 * dt)
	local want = if state.moveT > (g.takeoff_after_s or 0.9) and not cast then 1 else 0
	local fl = state.fly or 0
	local rate = if want > fl then (g.takeoff_s or 0.35) else (g.land_s or 0.5)
	fl += (want - fl) * math.min(1, dt / rate)
	state.fly = fl
	local air = smooth(fl)
	local walk = f * (1 - air) * plant

	local s = math.sin(state.phase)
	local c = math.cos(state.phase)

	-- Body: breath on the ground, a step bob while walking, lift and flap bob in the air,
	-- forward pitch in flight, lean into turns.
	local beat = s
	local stepBob = (p.bob.travel or 0.08) * math.abs(s) * walk
	local flapBob = -(p.bob.idle or 0.1) * beat * air
	local lift = (g.hover_height or 1.2) * air
	local body = offset({ 0, p.breath.amp * listen * (1 - f) * plant + stepBob + flapBob + lift, 0 })
	body *= castBody(cast, load, release)
	local pitch = (w.travel_pitch_deg or -14) * air + (g.walk_pitch_deg or -4) * walk
	add("Body", body * CFrame.Angles(rad(pitch), 0, rad(-(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f))))

	-- Head-bob: within each step the head holds still in space (NeckMid pitches back as the body
	-- moves forward) and snaps forward at the step change. One snap per footfall (2 per cycle).
	local saw = (state.phase * 2 / tau) % 1
	local hold = (saw < 0.8) and (saw / 0.8) or (1 - (saw - 0.8) / 0.2)
	local bobDeg = (g.head_bob_deg or 9) * (hold - 0.5) * walk
	add("NeckMid", CFrame.Angles(rad(bobDeg), rad((p.turn.head_lead_deg or 0) * 0.4 * turn), 0))

	-- Idle test-tap: every idle_tap.period_s a quiet bird taps the ground twice (species habit;
	-- reads as listening for the hollow beneath). Off while moving or casting.
	local it = p.idle_tap or {}
	local tap = 0
	if quiet and air < 0.05 then
		state.tapAt = state.tapAt or (now + (it.delay_s or 3))
		local t = now - state.tapAt
		if t > (it.duration_s or 0.5) then
			state.tapAt = now + (it.period_s or 7)
		elseif t >= 0 then
			local d = it.duration_s or 0.5
			tap = math.max(0, math.sin(math.pi * 2 * t / d)) -- two quick pecks
		end
	else
		state.tapAt = nil
	end
	add(
		"Head",
		CFrame.Angles(
			rad(-bobDeg * 0.8 + (it.peck_deg or -28) * tap + 3 * beat * air),
			rad(5 * listen * (1 - f) + (p.turn.head_lead_deg or 0) * 0.6 * turn),
			0
		)
	)
	if p.crest then
		-- Crest lifts with attention: on the idle accent, on take-off, and on each tap.
		add("Crest", CFrame.Angles(rad((p.crest.lift_deg or -14) * math.max(acc, tap * 0.6, air * 0.4)), 0, 0))
	end

	-- Wings: folded perch pose on the ground (with a small flutter on each step), avian flap in
	-- the air, banking into turns. L yaw +, roll -; R mirrors.
	local wristBeat = math.sin(state.phase - (w.wrist_lag or 0.88))
	local perch = p.perch or {}
	local open = 1 - release
	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1
		local liftA = (w.lift_deg - 3 + (w.lift_amp_deg - 5) * beat) * air
		local sweep = (w.sweep_deg - 5 + w.sweep_amp_deg * wristBeat) * open * air
		local fold = (w.wrist_fold_deg - 7 + (w.wrist_amp_deg + 2) * wristBeat) * open * air
		liftA += (p.turn.wing_bank_deg or 0) * turn * m * air
		local pw = perch.wing or { 0, 8, 6 }
		local pr = perch.wrist or { 0, 10, 0 }
		local flutter = (perch.flutter_deg or 4) * math.abs(s) * walk
		local ground = 1 - air
		add(
			"Wing" .. side,
			CFrame.Angles(
				rad(pw[1] * ground),
				rad(m * (sweep + pw[2] * ground)),
				rad(-m * (liftA + (pw[3] + flutter) * ground))
			)
		)
		add("Wrist" .. side, CFrame.Angles(0, rad(m * (fold + pr[2] * ground)), rad(m * liftA * 0.22)))

		-- Legs: alternating stride on the ground (L leads at s > 0), foot keeps the toes flat in
		-- stance and curls on the swing; tucked back with curled toes in the air.
		local sg = if side == "L" then 1 else -1
		local swing = s * sg
		local liftPhase = math.max(0, c * sg) -- foot is off the ground while swinging forward
		local stride = (g.stride_deg or 28) * swing * walk
		local foot = -(g.foot_counter or 0.8) * stride + (g.foot_curl_deg or -25) * liftPhase * walk
		add("Leg" .. side, CFrame.Angles(rad(stride + (g.tuck_leg_deg or -45) * air), 0, 0))
		add("Foot" .. side, CFrame.Angles(rad(foot + (g.tuck_foot_deg or -40) * air), 0, 0))
	end

	-- Tail fan: braces down on the ground (more on each tap), lifts and steers as a rudder in
	-- flight, sways with the step.
	local brace = (tl.brace_deg or 12) * (1 - air) * (1 - 0.6 * walk) + (tl.tap_brace_deg or 8) * tap
	local rudder = -(tl.flight_lift_deg or 10) * air
	add("TailFan", CFrame.Angles(rad(brace + rudder), rad(-(tl.steer_deg or 10) * turn + 3 * s * walk), 0))

	finish(p, add, {
		listen = listen * plant * (1 - air),
		step = s * walk,
		travel = f,
		idle = 1 - f,
		accent = acc,
		air = air,
		tap = tap,
	})
end

return bird
