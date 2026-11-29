-- BodyPlanPose motion kind 'avian': function(p, state, input, add). Owner: measured template (S02).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

local function avian(p, state, input, add)
	local w = p.flap
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local beat = math.sin(state.phase)
	local wristBeat = math.sin(state.phase - (w.wrist_lag or 0.88))
	local listen = math.sin(now * tau / (p.breath.period_s or 2.4))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	local wave = -((p.bob.idle or 0.12) - ((p.bob.idle or 0.12) - (p.bob.travel or 0.10)) * f) * beat
	local body = offset({ 0, wave, 0 }) * CFrame.Angles(rad((w.travel_pitch_deg or -12) * f), 0, 0)
	body *= castBody(cast, load, release)
	add("Body", body * CFrame.Angles(0, 0, rad(-(p.turn.lean_deg or 0) * turn)))
	add("Head", CFrame.Angles(rad(3 * beat), rad(5 * listen * (1 - f) + (p.turn.head_lead_deg or 0) * turn), 0))
	local open = 1 - release
	for _, side in { "L", "R" } do
		-- L: yaw +, roll -; R mirrors (measured template: WingL at -X).
		local m = if side == "L" then 1 else -1
		local lift = w.lift_deg - 3 * f + (w.lift_amp_deg - 5 * f) * beat
		local sweep = (w.sweep_deg - 5 * f + w.sweep_amp_deg * wristBeat) * open
		local fold = (w.wrist_fold_deg - 7 * f + (w.wrist_amp_deg + 2 * f) * wristBeat) * open
		-- Bank into the turn: the outside wing lifts and the inside one tucks.
		lift += (p.turn.wing_bank_deg or 0) * turn * m
		add("Wing" .. side, CFrame.Angles(0, rad(m * sweep), rad(-m * lift)))
		add("Wrist" .. side, CFrame.Angles(0, rad(m * fold), rad(m * lift * 0.22)))
	end
	finish(p, add, { listen = listen * (1 - f), step = beat, travel = f, idle = 1 - f, accent = acc })
end

return avian
