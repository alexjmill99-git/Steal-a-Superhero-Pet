-- BodyPlanPose motion kind 'primate': function(p, state, input, add). Owner: claude-pilot-primate-1129 (S55).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Knuckle-walk on Tripo's two-legged rig. Lateral-sequence walk, as gorillas use it:
-- each hind foot steps and the same-side fist follows `fore_lag` radians later (LH, LF, RH, RF).
-- The pelvis yaws and rolls with the hind steps; the chest counter-rolls with the arm
-- swing so the shoulders roll over the planted fist. While a fist swings forward the elbow
-- flexes slightly, the arm circles outward to clear the leg and the hand curls; at the end
-- of stance the fist rolls off the knuckles. While a foot swings the knee folds and the foot
-- flexes, then the toes push off. The torso pitches further forward with speed and bobs
-- twice per cycle. Signs and sizes are profile numbers authored for L; pitch > 0 swings a
-- hanging limb forward (toward -Z), flexes the elbow and rolls the hand forward over its
-- knuckles; pitch < 0 curls the hand back toward the palm and flexes the knee (checked in
-- posed renders of the S55 game rig). Hand{S} is a settings region bone (Tripo's biped wrist
-- does not separate a fist); Jaw is optional. Idle shifts weight between the fists and rolls
-- the shoulders on the breath.
local function primate(p, state, input, add)
	local g = p.gait
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / (p.breath.period_s or 2.6))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	local ph = state.phase
	local weight = f * plant
	local lag = g.fore_lag or 1.35

	-- Pelvis: breath, double bob, forward pitch with speed, sway and yaw with the hind steps, turn lean.
	local bob = (p.bob.travel or 0.07) * f * (0.5 - 0.5 * math.cos(2 * ph))
	local body = offset({ 0, p.breath.amp * listen * plant - bob, 0 }) * castBody(cast, load, release)
	add(
		"Body",
		body
			* CFrame.Angles(
				rad((g.travel_pitch_deg or -6) * f),
				rad((g.pelvis_yaw_deg or 5) * math.sin(ph) * weight),
				rad((g.pelvis_roll_deg or 4) * math.sin(ph) * weight - (p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f))
			)
	)
	-- Chest: counter-roll with the fore steps (shoulder roll), idle shoulder roll on the breath,
	-- lead into turns. The head counters most of the chest roll so the gaze stays level.
	local shoulder = math.sin(ph - lag) * weight
	local idleShift = math.sin(now * tau / (g.idle_shift_s or 5.2)) * (1 - f) * plant
	local chestRoll = (g.shoulder_roll_deg or 6) * shoulder + (g.idle_roll_deg or 2.5) * idleShift
	add(
		"Chest",
		CFrame.Angles(
			rad((g.chest_breath_deg or 1.5) * listen * plant),
			rad(-(g.shoulder_yaw_deg or 5) * shoulder + (p.turn.chest_lead_deg or 0) * turn),
			rad(chestRoll)
		)
	)
	add(
		"Head",
		CFrame.Angles(
			rad((g.head_nod_deg or 2) * math.cos(2 * ph) * weight),
			rad((p.turn.head_lead_deg or 0) * turn),
			rad(-(g.head_level or 0.7) * chestRoll)
		)
	)

	for _, side in { "L", "R" } do
		local h = ph + (if side == "L" then 0 else math.pi) -- hind phase; fist follows by lag
		local a = h - lag
		local legFwd, legLift = math.sin(h), math.max(0, math.cos(h))
		local armFwd, armLift = math.sin(a), math.max(0, math.cos(a))
		local legPush = math.max(0, -legFwd) * math.max(0, -math.cos(h))
		local armPush = math.max(0, -armFwd) * math.max(0, -math.cos(a))
		-- Idle: weight shifts onto one fist then the other (L leans when idleShift > 0).
		local lean = idleShift * (if side == "L" then 1 else -1)

		add(
			"Arm" .. side,
			CFrame.Angles(
				rad((g.arm_swing_deg or 18) * armFwd * weight),
				0,
				rad((g.arm_out_deg or -7) * armLift * weight + (g.idle_arm_lean_deg or 2) * lean)
			)
		)
		add("Forearm" .. side, CFrame.Angles(rad((g.elbow_flex_deg or 16) * armLift * weight), 0, 0))
		add(
			"Hand" .. side,
			CFrame.Angles(
				rad(((g.hand_curl_deg or -28) * armLift + (g.knuckle_roll_deg or 18) * armPush) * weight),
				0,
				0
			)
		)
		add("Leg" .. side, CFrame.Angles(rad((g.leg_swing_deg or 20) * legFwd * weight), 0, 0))
		add("Shin" .. side, CFrame.Angles(rad((g.knee_flex_deg or -30) * legLift * weight), 0, 0))
		add(
			"Foot" .. side,
			CFrame.Angles(rad(((g.foot_flex_deg or 18) * legLift + (g.toe_off_deg or -14) * legPush) * weight), 0, 0)
		)
	end
	finish(p, add, { listen = listen * plant, step = math.sin(ph), travel = f, idle = 1 - f, accent = acc })
end

return primate
