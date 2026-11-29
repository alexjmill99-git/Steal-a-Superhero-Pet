-- BodyPlanPose motion kind 'octopod': function(p, state, input, add). Owner: claude-pilot-arachnid-1129 (S25).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Octopod (claude-pilot-arachnid-1129, S25 Stormnet, merged 29 Nov) for src/shared/Pets/BodyPlanPose.luau, KINDS.octopod.
-- Bone names follow bodyplans/arachnid.json: Body, Head, Abdomen, Leg1..4{S} (upper: coxa+femur)
-- and Leg1..4Tip{S} (lower: patella..tarsus). L = -X (anatomical left). Pair 1 is the front pair.
--
-- Alternating tetrapod: group A = L1 R2 L3 R4, group B = R1 L2 R3 L4, half a cycle apart.
-- Inside a group each pair trails the one in front by g.wave_lag radians, so the four feet of a
-- group do not land on one frame (a real spider's metachronal ripple).
-- For an L leg pointing out along -X: yaw + swings the foot back, roll - lifts it (R mirrors).
-- A leg in swing lifts (upper roll) and tucks its tip (tip roll); in stance it pushes back.
-- Turning lengthens the outside stride and shortens the inside one; the abdomen trails the turn.
local function octopod(p, state, input, add)
	local g = p.gait
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 2.4))
	local turn = math.clamp(state.turn / ((p.turn and p.turn.full_rate) or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	-- Two bob peaks per cycle: the body dips each time a group plants.
	local bob = (p.bob.travel or 0) * f * math.abs(math.sin(state.phase))
	local body = offset({ 0, p.breath.amp * listen * plant * (1 - f) + bob, 0 })
	body *= castBody(cast, load, release)
	local sway = (g.body_sway_deg or 0) * math.sin(state.phase) * f * plant
	add("Body", body * CFrame.Angles(0, rad(sway), rad(-(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f))))
	add("Head", CFrame.Angles(0, rad((p.turn.head_lead_deg or 0) * turn - sway * 0.5), 0))
	-- Abdomen: pumps with the breath at rest, trails the turn and counter-sways in the walk.
	add(
		"Abdomen",
		CFrame.Angles(
			rad((g.abdomen_pump_deg or 0) * listen * (1 - f) * plant),
			rad(-(p.turn.abdomen_trail_deg or 0) * turn - sway * 0.8),
			0
		)
	)
	local weight = f * plant
	local phase = state.phase
	-- Cast scuttle (S25 Canopy snare: "the spider runs them"): while the rear-up is held the legs
	-- run the gait in place on their own fast clock, fading out at release.
	local sc = cast and cast.scuttle
	if sc then
		local w = (sc.amp or 0.8) * load * (1 - release)
		if w > weight then
			weight = w
			phase = (now * tau * (sc.hz or 5)) % tau
		end
	end
	local stride = g.stride_deg or 18
	for pair = 1, 4 do
		for _, side in { "L", "R" } do
			local mir = if side == "L" then 1 else -1 -- R mirrors yaw and roll
			-- Group A: L on odd pairs, R on even pairs.
			local groupA = (side == "L") == (pair % 2 == 1)
			local phi = phase + (if groupA then 0 else math.pi) - (pair - 1) * (g.wave_lag or 0.35)
			local s, c = math.sin(phi), math.cos(phi)
			-- turn > 0 is a left turn (yaw increasing), so the R legs are outside and stride longer.
			local reach = 1 - (g.turn_stride_gain or 0.45) * turn * mir
			-- Each pair's neutral fan stays; only the swing is added. Front pairs reach more.
			local pairGain = (g.pair_gain and g.pair_gain[pair]) or 1
			local swing = -stride * pairGain * reach * s * weight -- s > 0: foot forward (yaw -)
			local lift = math.max(0, c) * weight -- c > 0: this leg is in swing
			add("Leg" .. pair .. side, CFrame.Angles(0, rad(mir * swing), rad(-mir * (g.lift_deg or 16) * lift)))
			add("Leg" .. pair .. "Tip" .. side, CFrame.Angles(0, 0, rad(mir * (g.tip_tuck_deg or 22) * lift)))
		end
	end
	finish(p, add, { listen = listen * plant, step = math.sin(state.phase), travel = f, idle = 1 - f, accent = acc })
end

return octopod
