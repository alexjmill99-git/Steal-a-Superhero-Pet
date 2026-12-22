-- BodyPlanPose motion kind 'pinniped': function(p, state, input, add). Owner: claude-pilot-pinniped-1129 (S17).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Pinniped (claude-pilot-pinniped-1129, S17 Breakwater, measured 29 Nov on its Tripo quadruped rig).
-- For BodyPlanPose KINDS.pinniped. Bones: Body, Neck, Head, Jaw, Front/FrontLower/FrontFlipper{S},
-- Hind/HindLower/HindFlipper{S}, TailBase (bodyplans/pinniped.json).
--
-- Galumph on land, one cycle = one lunge, s = sin(phase):
--   s > 0  push: the hind flippers plant and push, the chest rises nose-up and both
--          foreflippers lift and reach forward together (fore pair and hind pair move as units).
--   s < 0  lunge: both foreflippers plant, the chest rocks forward and down over them, the hind
--          flippers lift and draw forward under the hips.
-- Pitch convention: positive pitch lifts the nose and swings a hanging limb forward.
-- Body pivots on the spine root above the hips, so pitching nose-down would sink the
-- foreflippers into the floor. The upper limbs counter-rotate by the body pitch so each limb
-- keeps its world angle, and `galumph.contacts` gives each limb root's offset from the Body
-- joint (studs, {dz, dy}; measured shoulder {-2.47, 0.11} and hip {0.35, -0.49} on S17). The
-- body lifts by the deeper root's drop: the planted pair stays on the floor and the other pair
-- rises, which is the galumph. Neck and Head counter part of the pitch to keep the eyes
-- and tusks level. Turns pivot on the inside foreflipper. The jaw breathes open slightly at
-- rest and barks open on the idle accent (profile `idle_accent.pose.Jaw`).
local function contactLift(contacts, pitchRad)
	local lift = 0
	local c, s = math.cos(pitchRad), math.sin(pitchRad)
	for _, k in contacts do
		local dz, dy = k[1], k[2]
		-- y after rotating (dy, dz) about X by pitch: c*dy - s*dz; drop = dy - that.
		lift = math.max(lift, dy - (c * dy - s * dz))
	end
	return lift
end
local function pinniped(p, state, input, add)
	local g = p.galumph or {}
	local fore = g.fore or {}
	local hind = g.hind or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local s = math.sin(state.phase)
	local c = math.cos(state.phase)
	local plant = 1 - math.max(load, release)
	local amp = f * plant
	local listen = math.sin(now * tau / (p.breath.period_s or 2.8))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	local rise = math.max(0, s)
	local lunge = math.max(0, -s)
	local foreLift = math.max(0, c) -- foreflippers in the air while they swing forward
	local hindLift = math.max(0, -c)

	-- Body: nose up on the push, nose down on the lunge, a forward surge on the plant, a chest
	-- swell at rest. Lift keeps the planted pair on the floor through the pitch.
	local pitchDeg = (g.body_wave_deg or 6) * s * amp
	local lift = contactLift(g.contacts or { { -2.47, 0.11 }, { 0.35, -0.49 } }, rad(pitchDeg))
	local surge = -(g.surge or 0.25) * lunge * amp -- studs, -Z is forward
	local breath = p.breath.amp * listen * plant * (1 - f)
	local body = offset({ 0, breath + lift + (p.bob.travel or 0) * rise * amp, surge })
	body *= castBody(cast, load, release)
	local lean = -(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f)
	add("Body", body * CFrame.Angles(rad(pitchDeg), 0, rad(lean)))

	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1
		-- Inside foreflipper in a turn plants and yaws in; outside one reaches wider.
		local inside = math.max(0, turn * m)
		local pivot = (g.pivot_yaw_deg or 12) * turn * m * f
		local foreSwing = (fore.swing_deg or 22) * s * amp * (1 - 0.6 * inside)
		local foreFold = (fore.lower_flex_deg or -24) * foreLift * amp
		local foreCurl = (fore.flipper_flex_deg or -18) * foreLift * amp + (fore.press_deg or 10) * lunge * amp
		local foreSplay = (fore.splay_deg or 6) * lunge * amp
		add("Front" .. side, CFrame.Angles(rad(foreSwing - pitchDeg), rad(m * pivot), rad(-m * foreSplay)))
		add("FrontLower" .. side, CFrame.Angles(rad(foreFold), 0, 0))
		add("FrontFlipper" .. side, CFrame.Angles(rad(foreCurl), 0, 0))

		local hindSwing = -(hind.swing_deg or 14) * s * amp
		local hindFold = (hind.lower_flex_deg or 18) * hindLift * amp
		local hindCurl = (hind.flipper_flex_deg or -14) * hindLift * amp + (hind.push_deg or 12) * rise * amp
		add("Hind" .. side, CFrame.Angles(rad(hindSwing - pitchDeg), 0, 0))
		add("HindLower" .. side, CFrame.Angles(rad(hindFold), 0, 0))
		add("HindFlipper" .. side, CFrame.Angles(rad(hindCurl), 0, 0))
	end

	-- Neck carries most of the counter-pitch and the turn lead; Head finishes both.
	local level = g.head_level or 0.7
	local counter = -level * pitchDeg
	local lead = (p.turn.head_lead_deg or 0) * turn
	add(
		"Neck",
		CFrame.Angles(rad(0.6 * counter + (g.neck_breath_deg or 1.5) * listen * (1 - f) * plant), rad(0.6 * lead), 0)
	)
	add("Head", CFrame.Angles(rad(0.4 * counter), rad(0.4 * lead), 0))
	-- Jaw: a slight open on each breath out at rest.
	add("Jaw", CFrame.Angles(rad(-(g.jaw_breath_deg or 3) * math.max(0, -listen) * (1 - f) * plant), 0, 0))
	if p.turn.tail_counter_deg then
		add("TailBase", CFrame.Angles(0, rad(-p.turn.tail_counter_deg * turn), 0))
	end
	finish(p, add, {
		listen = listen * plant,
		step = s * f, -- the walk sway stops at rest (owner 11 Dec)
		travel = f,
		idle = 1 - f,
		accent = acc,
		rise = rise * amp,
		lunge = lunge * amp,
	})
end

return pinniped
