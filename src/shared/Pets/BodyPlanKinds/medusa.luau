-- BodyPlanPose motion kind 'medusa': function(p, state, input, add). Owner: claude-pilot-medusa-1129 (S53).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Medusa (claude-pilot-medusa-1129, S53 Clearbell; v2 29 Nov: four oral arms). A floating
-- bell swims by pulsing: a quick contraction (the first `contract_share` of each cycle)
-- curls the four rim quadrants in and thrusts the body up, then a slow relaxation lets the
-- rim flare a little past rest while the body sinks. The four oral arms (front and back
-- pair, on the 45-degree diagonals) answer the pulse late: each segment down a chain lags
-- `arm_lag` radians more, so a wave runs Arm > ArmMid > ArmTip, and each arm adds its own
-- `arm_phase` so the curtains never move as one plate. On the squeeze the arms draw toward
-- the centre line; on the flare they drift outward. Travel shortens the cycle
-- (cycle.travel_s), tips the bell forward into the direction of travel and trails all four
-- arms behind. Turns bank the bell and swing every arm out of the turn.
-- Bones (bodyplans/medusa.json v2, L = -X): Body (bell and manubrium), Arm{F,B}{S} >
-- Arm{F,B}Mid{S} > Arm{F,B}Tip{S}, Rim{S} (left/right radial control), RimFront, RimBack.
-- Bone frames share one orientation (R is not mirrored), so R yaw and roll are written with
-- the sign flipped. Measured signs on S53: Rim{S} +roll curls the L rim down (contract);
-- RimFront -pitch and RimBack +pitch curl the front and back rim down; +pitch swings any
-- arm back; -roll swings an L arm outward. Toward the centre line is +pitch for a front arm,
-- -pitch for a back arm, +roll for L and -roll for R.
-- Signals added for secondary layers: `pulse` (contraction 0..1) and `flare` (0..1).

-- Contraction weight over one cycle (u in [0, 1)): a fast squeeze, then a slow release.
local function contraction(u, share)
	if u < share then
		return math.sin(0.5 * math.pi * u / share)
	end
	return math.cos(0.5 * math.pi * (u - share) / (1 - share))
end

-- Flare weight: the rim opens past rest during the second half of the release.
local function flareOf(u, share)
	local a = share + 0.5 * (1 - share) * 0.4
	if u <= a then
		return 0
	end
	return math.sin(math.pi * (u - a) / (1 - a))
end

-- The four arms: name prefix, front (+1) or back (-1), side and its roll sign, phase slot.
local ARMS = {
	{ "ArmF", 1, "L", 1, 1 },
	{ "ArmF", 1, "R", -1, 2 },
	{ "ArmB", -1, "L", 1, 3 },
	{ "ArmB", -1, "R", -1, 4 },
}

local function medusa(p, state, input, add)
	local w = p.pulse or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local share = w.contract_share or 0.35
	local u = (state.phase % tau) / tau
	local lag = w.arm_lag or 0.6
	local phases = w.arm_phase or { 0, 0.35, 0.2, 0.55 }
	local function c(shift)
		return contraction(((u - shift / tau) % 1), share)
	end
	local function fl(shift)
		return flareOf(((u - shift / tau) % 1), share)
	end
	local pulse = c(0) * plant
	local flare = fl(0) * plant
	local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 3.4))
	local turn = math.clamp(state.turn / ((p.turn and p.turn.full_rate) or 2.5), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	-- Body: thrust up on the squeeze, sink on the release; tip forward into travel.
	local rise = ((w.rise or 0.12) + ((w.rise_travel or 0.18) - (w.rise or 0.12)) * f)
	local lift = rise * (pulse - 0.5 * flare) + ((p.breath and p.breath.amp) or 0.02) * listen * (1 - f) * plant
	local body = offset({ 0, lift, 0 }) * castBody(cast, load, release)
	local tilt = -(w.travel_tilt_deg or 12) * f + (w.tilt_pulse_deg or 3) * (pulse - 0.5) * f
	local bank = -((p.turn and p.turn.lean_deg) or 12) * turn * (0.5 + 0.5 * f)
	add("Body", body * CFrame.Angles(rad(tilt), 0, rad(bank)))

	-- Rim: all four quadrants curl down together on the squeeze and open on the flare.
	local rim = (w.contract_deg or 18) * pulse - (w.flare_deg or 7) * flare
	local fb = rim * (w.front_back_scale or 1)
	add("RimL", CFrame.Angles(0, 0, rad(rim)))
	add("RimR", CFrame.Angles(0, 0, rad(-rim)))
	add("RimFront", CFrame.Angles(rad(-fb), 0, 0))
	add("RimBack", CFrame.Angles(rad(fb), 0, 0))

	-- Arms: trail and pulse-swing (pitch, all arms the same way), radial draw-in on the
	-- squeeze and drift-out on the flare (along each arm's diagonal), and the turn swing.
	local swingTurn = ((p.turn and p.turn.arm_swing_deg) or 16) * turn
	local yawTurn = ((p.turn and p.turn.arm_yaw_deg) or 10) * turn
	local trail = (w.arm_trail_deg or 6) + ((w.arm_trail_travel_deg or 20) - (w.arm_trail_deg or 6)) * f
	local swing = (w.arm_swing_deg or 12) * plant
	local inDeg, outDeg = w.arm_in_deg or 6, w.arm_out_deg or 5
	local scales = { 1, w.mid_scale or 0.85, w.tip_scale or 1.1 }
	local segs = { "", "Mid", "Tip" }
	for _, a in ARMS do
		local prefix, front, side, m, slot = a[1], a[2], a[3], a[4], a[5]
		local ph = phases[slot] or 0
		for k = 1, 3 do
			local shift = k * lag + ph
			local pitch = scales[k] * (trail + swing * (c(shift) - 0.4))
			local radial = (inDeg * c(shift) - outDeg * fl(shift)) * plant * (if k == 1 then 1 else 0.5)
			pitch += front * radial
			local roll = m * radial
			local yaw = 0
			if k == 1 then
				roll += swingTurn
				yaw = -yawTurn
			end
			add(prefix .. segs[k] .. side, CFrame.Angles(rad(pitch), rad(yaw), rad(roll)))
		end
	end

	finish(p, add, {
		listen = listen * plant,
		step = pulse * 2 - 1,
		pulse = pulse,
		flare = flare,
		travel = f,
		idle = 1 - f,
		accent = acc,
	})
end

return medusa
