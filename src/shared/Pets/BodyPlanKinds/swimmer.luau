-- BodyPlanPose motion kind 'swimmer': function(p, state, input, add). Owner: claude-pilot-swimmer-1129 (S27).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Swimmer motion kind for src/shared/Pets/BodyPlanPose.luau (claude-pilot-swimmer-1129, S27 Deepcall).
-- Drop-in for KINDS.swimmer; uses the module's local helpers (accent, offset, castBody, finish, rad, tau).
--
-- A travelling wave runs from the tail stock to the fluke on the species' tail axis
-- ("pitch" for whales: the fluke beats up and down; "yaw" for fish such as L02, whose
-- optional Sail bone then counter-sways). The body heaves against the tail so the
-- pivot reads as floating, the head nods with the stroke (S27 card: the blowhole tilts
-- forward with the head's nod) and the pectorals scull a quarter beat ahead of the tail.
-- In a turn the body banks, the head leads, the tail counters on yaw and the inside
-- flipper tucks while the outside one opens. Idle keeps a slow, small stroke so a
-- floating pet never freezes. Casts plant the stroke (1 - max(load, release)).
--
-- Profile block "swim" (degrees, L-authored; R mirrors):
--   tail_axis      "pitch" | "yaw"
--   chain          tail bones root -> tip, e.g. {"TailStock", "TailMid", "Fluke"}
--   tail_amp_deg   per chain bone at full travel, e.g. {7, 12, 20}
--   tail_lag       phase lag per chain bone in radians (wave travels to the tip)
--   idle_scale     stroke amplitude multiplier at rest (0..1)
--   heave          body rise and fall in studs at full travel (idle uses idle_scale)
--   body_pitch_deg body counter-pitch against the stroke (pitch axis) or counter-yaw (yaw axis)
--   head_nod_deg   head pitch with the stroke
--   pec_roll_deg, pec_roll_amp_deg, pec_sweep_deg, pec_sweep_amp_deg, pec_lead
--   travel_pitch_deg  nose-down trim while swimming
--   sail_counter_deg  optional Sail bone counter-sway (yaw swimmers)
local function swimmer(p, state, input, add)
	local s = p.swim
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / (p.breath.period_s or 3.2))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 2.5), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	local amp = ((s.idle_scale or 0.35) + (1 - (s.idle_scale or 0.35)) * f) * plant
	local stroke = math.sin(state.phase)
	local pitchAxis = (s.tail_axis or "pitch") == "pitch"

	-- Body: heave against the tail, nose trim while travelling, bank into the turn.
	local heave = (s.heave or 0.08) * amp * math.sin(state.phase + math.pi * 0.5)
	local body = offset({ 0, p.breath.amp * listen * plant + heave, 0 }) * castBody(cast, load, release)
	local counter = -(s.body_pitch_deg or 3) * amp * stroke
	local bodyRot = if pitchAxis
		then CFrame.Angles(rad(counter + (s.travel_pitch_deg or -4) * f), 0, 0)
		else CFrame.Angles(rad((s.travel_pitch_deg or -4) * f), rad(counter), 0)
	add("Body", body * bodyRot * CFrame.Angles(0, 0, rad(-(p.turn.lean_deg or 0) * turn * (0.5 + 0.5 * f))))

	-- Head: nod with the stroke and lead the turn.
	local nod = (s.head_nod_deg or 3) * amp * math.sin(state.phase + 0.4)
	add("Head", CFrame.Angles(rad(nod + 2 * listen * (1 - f)), rad((p.turn.head_lead_deg or 0) * turn), 0))

	-- Tail: travelling wave root -> tip on the species axis; yaw swimmers also counter the turn.
	local chain, amps = s.chain or {}, s.tail_amp_deg or {}
	for i, bone in chain do
		local a = (amps[i] or 0) * amp * math.sin(state.phase - (i - 1) * (s.tail_lag or 0.7))
		if pitchAxis then
			local counterTurn = if i == 1 then -(p.turn.tail_counter_deg or 0) * turn else 0
			add(bone, CFrame.Angles(rad(a), rad(counterTurn), 0))
		else
			local counterTurn = -(p.turn.tail_counter_deg or 0) * turn * (if i == 1 then 1 else 0.5)
			add(bone, CFrame.Angles(0, rad(a + counterTurn), 0))
		end
	end
	if s.sail_counter_deg then
		add("Sail", CFrame.Angles(0, 0, rad(-s.sail_counter_deg * amp * stroke)))
	end

	-- Pectorals: scull a quarter beat ahead of the tail; outside flipper opens in a turn.
	local scull = math.sin(state.phase + (s.pec_lead or 1.57))
	local open = 1 - release
	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1
		local roll = (s.pec_roll_deg or 4) + (s.pec_roll_amp_deg or 9) * scull * amp
		roll += (p.turn.wing_bank_deg or 0) * turn * m
		local sweep = ((s.pec_sweep_deg or 6) + (s.pec_sweep_amp_deg or 6) * scull * amp) * open
		add("Pectoral" .. side, CFrame.Angles(0, rad(m * sweep), rad(-m * roll)))
	end

	finish(p, add, { listen = listen * plant, step = stroke * amp, travel = f, idle = 1 - f, accent = acc })
end

return swimmer
