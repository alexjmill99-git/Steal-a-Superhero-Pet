-- BodyPlanPose motion kind 'ray': function(p, state, input, add). Owner: claude-pilot-ray-1129 (S41).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Ray (claude-pilot-ray-1129, S41 Moonphase). A floating disc swims on a fin wave:
-- each fin root rolls with the beat, FinOuter follows `outer_lag` radians later with a
-- larger stroke and FinTip `tip_lag` later again, so the wave travels root -> tip (manta flight). The body heaves
-- against the stroke and pitches a little with it. Travel deepens and slows the stroke
-- (cycle.travel_s) and noses the disc down into a glide. Turns bank the disc; the fin on
-- the dipping side curls its outer third up by `tip_guard_deg` so a solid tip never cuts
-- through the floor (designs.json S41 rig note). The 2-bone whip tail trails the turn and
-- carries the heave a beat late. Numbers come from the profile `fin_wave` block.
-- Bones: Body, Head, Fin{S} (root), FinOuter{S} (mid, hinge ~55% out), FinTip{S} (crescent),
-- Tail1, Tail2, optional
-- Lobe{S} region bones driven only through the profile's secondary layer.
-- Signals added for secondary layers: `beat` (root stroke, -1 down .. 1 up) and `glide`.
local function ray(p, state, input, add)
	local w = p.fin_wave or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local beat = math.sin(state.phase)
	local outerBeat = math.sin(state.phase - (w.outer_lag or 0.85))
	local tipBeatFin = math.sin(state.phase - (w.outer_lag or 0.85) - (w.tip_lag or 0.7))
	local tailBeat = math.sin(state.phase - (w.tail_lag or 1.6))
	local tipBeat = math.sin(state.phase - (w.tail_lag or 1.6) - (w.tail_tip_lag or 0.7))
	local listen = math.sin(now * tau / (p.breath.period_s or 2.4))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	-- Stroke grows from the idle float to the travel glide; casts settle the wave.
	local stroke = ((w.root_amp_deg or 10) + ((w.root_amp_travel_deg or 16) - (w.root_amp_deg or 10)) * f) * plant
	local outer = ((w.outer_amp_deg or 14) + ((w.outer_amp_travel_deg or 22) - (w.outer_amp_deg or 14)) * f) * plant
	local tipAmp = ((w.tip_amp_deg or 10) + ((w.tip_amp_travel_deg or 16) - (w.tip_amp_deg or 10)) * f) * plant
	local heave = ((p.bob.idle or 0.10) + ((p.bob.travel or 0.14) - (p.bob.idle or 0.10)) * f) * plant

	local body = offset({ 0, -heave * beat + p.breath.amp * listen * (1 - f) * plant, 0 })
	body *= castBody(cast, load, release)
	local pitch = (w.travel_pitch_deg or -6) * f + (w.pitch_amp_deg or 2.5) * beat * plant
	local bank = -(p.turn.lean_deg or 0) * turn * (0.5 + 0.5 * f)
	add("Body", body * CFrame.Angles(rad(pitch), 0, rad(bank)))
	add("Head", CFrame.Angles(rad(-0.5 * pitch), rad((p.turn.head_lead_deg or 0) * turn), 0))

	for _, side in { "L", "R" } do
		-- L at -X: a negative roll lifts L (same convention as avian Wing{S}); R mirrors.
		local m = if side == "L" then 1 else -1
		local dip = math.max(0, -m * turn) -- this side drops in the bank
		local lift = (w.root_bias_deg or 3) + stroke * beat
		local mid = (w.outer_bias_deg or 4) + outer * outerBeat + (w.tip_guard_deg or 14) * dip
		local tip = tipAmp * tipBeatFin + 0.5 * (w.tip_guard_deg or 14) * dip
		local sweep = (w.sweep_amp_deg or 4) * outerBeat * plant
		add("Fin" .. side, CFrame.Angles(0, rad(m * sweep), rad(-m * lift)))
		add("FinOuter" .. side, CFrame.Angles(0, rad(m * 0.5 * sweep), rad(-m * mid)))
		add("FinTip" .. side, CFrame.Angles(0, 0, rad(-m * tip)))
	end

	-- Whip tail: trails the turn, follows the heave late, tip lags the base.
	local trail = (p.turn.tail_counter_deg or 10) * turn
	local wave = (w.tail_amp_deg or 6) * plant
	add("Tail1", CFrame.Angles(rad(wave * tailBeat), rad(-trail), 0))
	add("Tail2", CFrame.Angles(rad(1.6 * wave * tipBeat), rad(-0.7 * trail), 0))

	finish(p, add, {
		listen = listen * plant,
		step = beat,
		beat = beat * plant,
		travel = f,
		glide = f,
		idle = 1 - f,
		accent = acc,
	})
end

-- primate motion kind for src/shared/Pets/BodyPlanPose.luau (claude-pilot-primate-1129, S55 Lodestar).
-- Replaces `primate = stub("primate")` in KINDS with `primate = primate`. Paste above KINDS.
-- Bones (bodyplans/primate.json, L = -X): Body (pelvis), Chest, Head, optional Jaw,
-- Arm{S} (shoulder) > Forearm{S} (elbow) > Hand{S} (wrist), Leg{S} (hip) > Shin{S} (knee) > Foot{S} (ankle).

return ray
