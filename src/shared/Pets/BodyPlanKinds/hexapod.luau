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

-- Planted feet (opt-in, b06-1210 L18): cycle.foot_plant = true with a tripod.plant block, on the distance clock
-- (cycle.stride_studs). Profiles without cycle.foot_plant run the tripod below unchanged. Each walking leg is a
-- two-bone chain (Arm/Mid/Hind, then Forearm/MidLower/HindLower) solved every frame so its sole point sits on a
-- pet-space target; the upper bone cancels the Body's pose, so the thorax bobs and sways over planted feet (zero
-- the leg and Body springs: a spring smears the solve back into slip). A planted foot keeps one world spot: the
-- root's advance, side-slip (toward the turn's side) and yaw this frame are undone. Travel (weight >= 0.5) steps
-- the tripods on the clock: a foot lifts where it stood and lands stride * duty / 2 ahead of its stance centre,
-- leaving its world spot and landing at the touchdown point; past slack from its stance path it
-- re-steps in the air. Stand steps a foot home in the air once it is reach studs from rest, one tripod at a time,
-- so stops and turns on the spot never drag a planted foot. Casts fade the layer out with the plant weight.
-- Stop (stop-step fix of quadruped_jointed, b06-1210 hexfp): a foot caught in the air finishes its step to rest
-- from where it is, height included (it never drops to the floor first), and stops travelling before it sets
-- down; a planted foot keeps its spot, and while the root still moves faster than halt_speed (studs/s, 1) it
-- steps only past slack, after the halt at reach, or at once when its leg can no longer reach it (then even
-- beside a swinging tripod). A step from the ground lifts before it travels (no lateral motion in its first and
-- last fifth). Spots reset to rest only when the root jumps over lost studs (3) in one frame (a snapped follower),
-- never by distance from rest, so a fast, accelerating, slowing or turning tripod never pops a foot back to rest.
-- A clock step's touchdown stays within the leg's reach from the hip (a braking root never leaves a foot hanging).
-- tripod.plant = { body_origin {x,y,z}, legs = { Arm|Mid|Hind = { S, E, F, centre } } (rig coords of the L side,
--   L = -X: hip, knee, sole point; centre = stance centre's forward shift from F, studs, + forward), drop (Body
--   drop while travelling), lift, stand_lift, reach, slack, step_s, halt_speed, lost }
local LOWER = { Arm = "Forearm", Mid = "MidLower", Hind = "HindLower" }

local function chainFrame(u, n)
	return CFrame.fromMatrix(Vector3.zero, u, n, u:Cross(n))
end

-- Two-bone solve: rest chain S0-E0-F0, hip now at S, sole target T. Rotations (pivot basis) of both segments.
local function solveLeg(S0, E0, F0, S, T)
	local lu, ll = (E0 - S0).Magnitude, (F0 - E0).Magnitude
	local a0 = (F0 - S0).Unit
	local n0 = a0:Cross(E0 - S0).Unit
	local side = if (E0 - S0):Dot(n0:Cross(a0)) >= 0 then 1 else -1
	local d = T - S
	local D = math.clamp(d.Magnitude, math.abs(lu - ll) + 1e-3, (lu + ll) * 0.999)
	local a = if d.Magnitude > 1e-4 then d.Unit else a0
	local n = n0 - a * n0:Dot(a)
	n = if n.Magnitude > 1e-4 then n.Unit else n0
	local ca = math.clamp((lu * lu + D * D - ll * ll) / (2 * lu * D), -1, 1)
	local E = S + lu * (a * ca + n:Cross(a) * side * math.sqrt(1 - ca * ca))
	local up = chainFrame((E - S).Unit, n) * chainFrame((E0 - S0).Unit, n0):Inverse()
	local lo = chainFrame((S + a * D - E).Unit, n) * chainFrame((F0 - E0).Unit, n0):Inverse()
	return up, lo
end

-- Root motion this frame in pet space (studs / scale): advance along the facing, side-slip toward the turn's
-- side (PetController gives its size, not its sign), yaw.
local function rootMotion(state, input, scale)
	local look = input.look
	local yaw = if look then math.atan2(-look.X, -look.Z) else 0
	local dyaw = if state.fpYaw then (yaw - state.fpYaw + math.pi) % tau - math.pi else 0
	state.fpYaw = yaw
	local moved, adv = input.moved or 0, input.advance or input.moved or 0
	if (input.dt or 0) > 0 and math.abs(dyaw) / input.dt > 0.3 then
		state.fpSide = if dyaw > 0 then -1 else 1
	end
	local lat = (state.fpSide or 0) * math.sqrt(math.max(0, moved * moved - adv * adv))
	return adv / scale, lat / scale, dyaw
end

local function carryPoint(v, adv, lat, dyaw)
	local x, z = v.X - lat, v.Z + adv
	local c, s = math.cos(dyaw), math.sin(dyaw)
	return Vector3.new(x * c - z * s, v.Y, x * s + z * c)
end

local function plantLegs(g, state, input, add, bodyCF, plant)
	local pl = g.plant
	local scale = input.scale or 1
	local now = input.now
	local duty = g.duty or 0.5
	local travel = input.travel >= 0.5 and input.moved ~= nil
	-- The tripods step on their own clock: smoothed ground speed (state.groundSpeed, 0.15 s) over the stride, so
	-- the follower root's frame-to-frame surges (0.2-1.4 studs a frame at 30) cannot skip a swing; planted feet
	-- hold their world spots whatever the root does. fpAcc is the same clock unwrapped (swing progress).
	if travel and state.stride then
		local d = tau * (input.dt or 0) * (state.groundSpeed or 0) / state.stride
		state.fpPhase = ((state.fpPhase or state.phase) + d) % tau
		state.fpAcc = (state.fpAcc or 0) + d
	end
	local phase = state.fpPhase or state.phase
	local acc = state.fpAcc or 0
	local stride = (state.stride or 0) / scale
	local adv, lat, dyaw = rootMotion(state, input, scale)
	local half = stride * duty / 2
	local warp = math.sqrt(adv * adv + lat * lat) > (pl.lost or 3)
	local origin = Vector3.new(table.unpack(pl.body_origin))
	local bodyRot = bodyCF.Rotation
	local tracks = state.fpTrack or {}
	state.fpTrack = tracks
	local swingingA, swingingB = false, false
	for _, tr in tracks do
		if tr.swing then
			if tr.a then
				swingingA = true
			else
				swingingB = true
			end
		end
	end
	for _, base in { "Arm", "Mid", "Hind" } do
		local leg = pl.legs[base]
		if not leg then -- a pair left out of plant.legs (raptorial arms) is not driven here
			continue
		end
		for _, side in { "L", "R" } do
			local m = if side == "L" then 1 else -1
			local name = base .. side
			local S0 = Vector3.new(leg.S[1] * m, leg.S[2], leg.S[3])
			local E0 = Vector3.new(leg.E[1] * m, leg.E[2], leg.E[3])
			local F0 = Vector3.new(leg.F[1] * m, leg.F[2], leg.F[3])
			local centre = F0 - Vector3.new(0, 0, leg.centre or 0)
			local isA = TRIPOD_A[name] == true
			local u = (phase / tau + (if isA then 0 else 0.5)) % 1
			local tr = tracks[name]
			if not tr then
				tr = { a = isA, pos = F0 }
				tracks[name] = tr
			end
			local land = centre - Vector3.new(0, 0, half)
			-- Only a snapped or warped follower (root jump over lost studs in one frame) drops spots back to rest. No
			-- distance test: a step's lift-off spot recedes and its touchdown can land far off when the root
			-- accelerates, slows or yaws against the clock, and a planted foot past slack (trot) or out of reach (stand)
			-- re-steps from where it is, the IK holding it at full reach meanwhile, instead of popping to rest.
			local S = origin + bodyCF.Position + bodyRot * (S0 - origin)
			if not tr.swing then
				tr.pos = carryPoint(tr.pos, adv, lat, dyaw)
				if warp then
					tr.pos = F0
				end
				local other = if isA then swingingB else swingingA
				if travel then
					-- Lift at the end of the stance, or re-step at once past slack from the stance path; either
					-- way the step lands at the tripod's next touchdown on the clock.
					local track = centre + Vector3.new(0, 0, half * (2 * u / duty - 1))
					if u >= duty or (tr.pos - track).Magnitude > (pl.slack or 0.5) then
						tr.swing = {
							fresh = true,
							p0 = tr.pos,
							acc0 = acc,
							accEnd = acc + (1 - u) * tau,
							to = land - Vector3.new(0, 0, (1 - u) * stride),
						}
					end
				else
					-- decelerating: hold until slack; halted: step home at reach; out of reach: step now
					local reach = pl.reach or 0.25
					if (state.groundSpeed or 0) > (pl.halt_speed or 1) then
						reach = math.max(reach, pl.slack or 0.5)
					end
					-- the solve's own clamp (a front leg may rest near full reach), never for a foot already home
					local pinned = (tr.pos - F0).Magnitude > 0.05
						and (tr.pos - S).Magnitude > 0.999 * ((E0 - S0).Magnitude + (F0 - E0).Magnitude)
					if (not other or pinned) and (pinned or (tr.pos - F0).Magnitude > reach) then
						tr.swing = { fresh = true, p0 = tr.pos, t0 = now, dur = pl.step_s or 0.16 }
					end
				end
				if tr.swing then
					if isA then
						swingingA = true
					else
						swingingB = true
					end
				end
			end
			local sw = tr.swing
			local target = tr.pos
			if sw then
				-- Both ends of a step are world spots carried with the root: the lift-off spot, and the touchdown
				-- point moved ahead by the root travel the clock still has to run, so the sole leaves and meets the
				-- floor at zero world speed however the follower root surges between frames.
				if sw.fresh then -- started this frame from a point already carried
					sw.fresh = nil
				else
					sw.p0 = carryPoint(sw.p0, adv, lat, dyaw)
					if sw.accEnd then
						sw.to = carryPoint(sw.to, adv, lat, dyaw)
					end
					if warp then
						sw.p0, sw.to = F0, if sw.to then land else nil
					end
				end
				if sw.accEnd and not travel then
					-- stopping mid-swing: finish the step to rest on the time clock from the foot's place and height
					sw.accEnd, sw.t0, sw.p0, sw.to = nil, now, sw.at or sw.p0, nil
					sw.air = sw.p0.Y
					sw.dur = (pl.step_s or 0.16) * math.max(0.3, 1 - (sw.q or 0))
				end
				local q, to, lift
				if sw.accEnd then
					q = math.clamp((acc - sw.acc0) / math.max(1e-6, sw.accEnd - sw.acc0), 0, 1)
					-- touchdown within the leg's reach from the hip now: when the root brakes harder than the clock
					-- predicted, the planned spot would stay ahead of the body and the foot would hang reaching for it
					local rmax = 0.999 * ((E0 - S0).Magnitude + (F0 - E0).Magnitude)
					local flat = Vector3.new(sw.to.X - S.X, 0, sw.to.Z - S.Z)
					local r = math.sqrt(math.max(0, rmax * rmax - S.Y * S.Y))
					to = if flat.Magnitude > r then Vector3.new(S.X, 0, S.Z) + flat.Unit * r else sw.to
					lift = pl.lift or 0.3
				else
					q = math.clamp((now - sw.t0) / sw.dur, 0, 1)
					to, lift = sw.to or F0, pl.stand_lift or 0.2
				end
				if q >= 1 then
					tr.pos, tr.swing = Vector3.new(to.X, 0, to.Z), nil
					target = tr.pos
				else
					local function ease(x)
						return x * x * x * (x * (6 * x - 15) + 10)
					end
					local k, y = ease(q), lift * math.sin(math.pi * q)
					if not sw.accEnd then
						-- time-clock step: from the ground it lifts before it travels; caught in the air it eases
						-- down from its height; either way it stops travelling before it sets down
						local air = sw.air or 0
						k = ease(math.clamp(if air > 0.05 then q / 0.8 else (q - 0.2) / 0.6, 0, 1))
						y += air * (1 - ease(q))
					end
					target = sw.p0:Lerp(to, k)
					target = Vector3.new(target.X, y, target.Z)
					sw.q, sw.at = q, target
				end
			end
			local up, lo = solveLeg(S0, E0, F0, S, target)
			local du = bodyRot:Inverse() * up
			local dl = up:Inverse() * lo
			add(name, CFrame.new():Lerp(du, plant))
			add(LOWER[base] .. side, CFrame.new():Lerp(dl, plant))
		end
	end
end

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
	local torsoSway = sway * (g.torso_sway_scale or 1)
	local body = offset({
		(g.rock_shift or 0.06) * rock,
		((p.breath and p.breath.amp) or 0.02) * listen * plant * (1 - f) - bob,
		0,
	})
	body *= castBody(cast, load, release)
	local lean = -((p.turn and p.turn.lean_deg) or 0) * turn * (0.4 + 0.6 * f)
	local planted = p.cycle.foot_plant and g.plant
	if planted then
		body = CFrame.new(0, -(g.plant.drop or 0) * f, 0) * body
	end
	local bodyCF = body * CFrame.Angles(rad((g.travel_pitch_deg or -4) * f), 0, rad(torsoSway + lean))
	add("Body", bodyCF)

	-- Head: stays level against the sway (insect gaze stabilisation), leads turns hard.
	local level = g.head_level or 0.8
	add(
		"Head",
		CFrame.Angles(
			0,
			rad(((p.turn and p.turn.head_lead_deg) or 0) * turn + (g.rock_head_yaw_deg or 4) * rock),
			rad(-level * torsoSway)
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
	if planted then
		plantLegs(g, state, input, add, bodyCF, plant)
	end
	local swing = g.leg_swing_deg or 22
	local lift = g.leg_lift_deg or 18
	local fold = g.lower_counter or 0.6
	local outside = g.turn_stride or 0.35
	local raptorial = g.raptorial ~= false
	for _, base in { "Arm", "Mid", "Hind" } do
		if (base == "Arm" and raptorial) or planted then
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
