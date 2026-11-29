-- BodyPlanPose motion kind 'hexapod': function(p, state, input, add). Owner: claude-pilot-insect-1129 (S18).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local smooth = Core.smooth
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Hexapod (claude-pilot-insect-1129, S18 Glassbolt; template bodyplans/insect.json, L = -X).
-- Alternating tripod: legs ArmL, MidR, HindL step together, then ArmR, MidL, HindR, half a
-- cycle apart. Each leg has a stance (foot planted, sweeping back) and a swing (foot lifted,
-- carried forward). With `raptorial` the Arm pair leaves the gait and holds its sculpted
-- fold (a mantis walks on four legs), so the walking pairs become MidR+HindL / MidL+HindR.
-- Angles are in the model-pivot basis, authored for L; R mirrors yaw and roll:
--   leg yaw  < 0 carries an L foot forward (toward -Z); roll < 0 lifts it.
-- The upper segment yaws (protraction) and rolls (lift); the lower segment counter-folds so
-- the knee rises over the foot. Numbers come from the profile `tripod` block. The idle rock
-- (body sways side to side while the head stays level) is the mantis's resting tell.
-- Signals added for secondary layers: `stance` (0..1, how many feet are planted) and `rock`.
local function stepCurve(u, duty)
	-- u in [0,1). Returns pos (+1 front .. -1 back) and lift (0..1).
	if u < duty then
		return 1 - 2 * (u / duty), 0
	end
	local s = (u - duty) / (1 - duty)
	return -1 + 2 * smooth(s), math.sin(math.pi * s)
end
local TRIPOD_A = { ArmL = true, MidR = true, HindL = true }
local function hexapod(p, state, input, add)
	local g = p.tripod or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 2.4))
	local turn = math.clamp(state.turn / ((p.turn and p.turn.full_rate) or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	local phase = state.phase
	local duty = g.duty or 0.5
	-- Turning on the spot still steps: legs walk while travelling or while yawing.
	local walk = math.clamp(math.max(f, math.abs(turn) * (g.turn_step or 0.7)), 0, 1) * plant

	-- Body: a bob on every tripod plant, a roll toward the planted tripod, the idle rock.
	local rockT = math.sin(now * tau / (g.rock_period_s or 2.8))
	local rock = rockT * (1 - f) * plant
	local bob = (g.bob or ((p.bob and p.bob.travel) or 0.03)) * (0.5 - 0.5 * math.cos(2 * phase)) * walk
	local sway = (g.stride_roll_deg or 3) * math.sin(phase) * walk + (g.rock_roll_deg or 5) * rock
	local body = offset({
		(g.rock_shift or 0.06) * rock,
		((p.breath and p.breath.amp) or 0.02) * listen * plant * (1 - f) - bob,
		0,
	})
	body *= castBody(cast, load, release)
	local lean = -((p.turn and p.turn.lean_deg) or 0) * turn * (0.4 + 0.6 * f)
	add("Body", body * CFrame.Angles(rad((g.travel_pitch_deg or -4) * f), 0, rad(sway + lean)))

	-- Head: stays level against the sway (insect gaze stabilisation), leads turns hard.
	local level = g.head_level or 0.8
	add(
		"Head",
		CFrame.Angles(
			0,
			rad(((p.turn and p.turn.head_lead_deg) or 0) * turn + (g.rock_head_yaw_deg or 4) * rock),
			rad(-level * sway)
		)
	)

	-- Abdomen: lags the bob, pumps with the breath (visible respiration), counters turns.
	local pump = (g.abdomen_pump_deg or 3) * listen * (1 - f)
	local lag = (g.abdomen_bob_deg or 4) * math.cos(2 * phase) * walk
	local counter = -(g.abdomen_counter_deg or 8) * turn
	add("Abdomen", CFrame.Angles(rad(pump + lag), rad(counter), rad(-0.5 * sway)))
	if table.find(p.drives, "AbdomenTip") then -- optional (S18 has none)
		add("AbdomenTip", CFrame.Angles(rad(0.6 * (pump + lag)), rad(0.5 * counter), 0))
	end

	-- Legs.
	local swing = g.leg_swing_deg or 22
	local lift = g.leg_lift_deg or 18
	local fold = g.lower_counter or 0.6
	local outside = g.turn_stride or 0.35
	local raptorial = g.raptorial ~= false
	for _, base in { "Arm", "Mid", "Hind" } do
		if base == "Arm" and raptorial then
			continue
		end
		local scale = (g.swing_scale and g.swing_scale[base]) or 1
		for _, side in { "L", "R" } do
			local m = if side == "L" then 1 else -1
			local bone = base .. side
			local u = (phase / tau + (if TRIPOD_A[bone] then 0 else 0.5)) % 1
			local pos, up = stepCurve(u, duty)
			-- The outside legs of a turn take longer strides (turn > 0 yaws left).
			local stride = scale * (1 + outside * turn * m) * walk
			local yaw = -swing * pos * stride
			local roll = -lift * up * walk
			add(bone, CFrame.Angles(0, rad(m * yaw), rad(m * roll)))
			local lower = if base == "Arm" then "Forearm" .. side else base .. "Lower" .. side
			add(lower, CFrame.Angles(0, 0, rad(-m * fold * roll)))
		end
	end

	-- Raptorial forearms: hold the sculpted fold, ride the step a little, twitch at rest.
	if raptorial then
		local ride = (g.arm_ride_deg or 3) * math.sin(2 * phase) * walk
		local twitch = (g.arm_twitch_deg or 4)
			* math.max(0, math.sin(now * tau / (g.twitch_period_s or 3.7))) ^ 6
			* (1 - f)
		for _, side in { "L", "R" } do
			local m = if side == "L" then 1 else -1
			add("Arm" .. side, CFrame.Angles(rad(ride), 0, rad(m * 0.4 * sway)))
			add("Blade" .. side, CFrame.Angles(rad(-twitch), 0, 0))
		end
	end

	-- Optional wing pairs (L16 hovers with 4): buzz while travelling or when `hover` is set.
	if g.wings then
		local w = g.wings
		local on = math.max(f, if w.hover then 1 else 0) * plant
		local buzz = math.sin(now * tau * (w.buzz_hz or 9))
		for _, base in { "Wing", "HindWing" } do
			local lagged = if base == "HindWing"
				then math.sin(now * tau * (w.buzz_hz or 9) - (w.pair_lag or 0.6))
				else buzz
			local open = (w.open_deg or 0) * on
			add(base .. "L", CFrame.Angles(0, rad(open), rad(-(w.beat_deg or 30) * lagged * on)))
			add(base .. "R", CFrame.Angles(0, rad(-open), rad((w.beat_deg or 30) * lagged * on)))
		end
	end

	finish(p, add, {
		listen = listen * plant,
		step = math.sin(phase),
		travel = f,
		idle = 1 - f,
		accent = acc,
		stance = 1 - 0.5 * math.abs(math.sin(phase)) * walk,
		rock = rock,
	})
end

return hexapod
