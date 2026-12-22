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
-- Optional species keys (batch b03: S15 Coilcrest, S19 Snowlens); a profile without them is unchanged:
--   walk.hop, walk.hop_height   two-footed hop (legs in phase, body leaves the ground once per cycle)
--   walk.waddle_deg             body roll over the planted foot, legs counter-rolled
--   turn.neck_share             share of the head lead carried by NeckMid (default 0.4)
--   crest.tip_lift_deg          CrestTip uncoils with the crest on attention
--   crest.trill {amp_deg, hz}   the crest shivers during the idle accent and every cast wind-up
--   swivel {yaw_deg, head_yaw_deg, roll_deg}  the face swivels on the idle accent, alternating sides
-- Optional species keys (batch b04: S24 Starglide); a profile without them is unchanged:
--   walk.airborne               the bird never touches the ground: it stays in the flight pose at
--                               idle, travel and casts (Recovery, handled by BodyPlanPose, still rests)
--   walk.glide_amp              airborne only: share of the wing beat and flap bob kept at full travel
--                               (1 = keep flapping, 0.3 = a low glide); the forward pitch also builds
--                               with travel instead of holding at idle
--   walk.paddle_deg             airborne only: the hanging feet paddle in turn with the wing beat; the leg
--                               tuck also builds with travel (45% at idle, full in the glide)
-- Optional species keys (batch b06-1210, planted talons on the shared distance clock); a profile without
-- them is unchanged:
--   cycle.stride_studs (+ stride_speed_exp ...)  BodyPlanPose's opt-in distance clock: the gait phase advances
--                               by ground distance over a stride that grows with speed. With it the wing beat
--                               keeps the time clock (state.timePhase), so flight is unchanged.
--   walk.leg_len                with the clock: each foot is planted (it holds its world spot while the body
--                               passes over it) and steps on the clock's beat. Hip (Leg bone) to ankle (Foot bone)
--                               in studs, measured on the rig (rig_legs.py); without it the legs keep the swing.
--   walk.leg_rest_deg           forward lean of that segment at rest, degrees (default 0)
--   walk.foot_lateral           sideways distance of the ankle from the pivot (studs), so a turn keeps it planted
--   walk.stride_reach_deg       leg sweep each side of walk.stride_center_deg (default 38, center 0 = under the hip)
--   walk.walk_duty, run_duty    stance share of the cycle, at most 0.55 and at least 0.2 (span / stride between);
--                               a longer stride at speed lengthens the flight between plants (a run or bound)
--   walk.lift_studs             swing-foot lift (default 0.45 x leg_len); walk.settle_s step time when stopping (0.18)
--   walk.fly_above_speed        gait change: above this ground speed (studs/s, the shared clock's groundSpeed) the
--                               bird takes off, below 60% of it it may land; set it where a stance would last under
--                               ~4 frames (about 15 x leg span), since short legs cannot plant at follow speed 30
--   Pair it with springs "Leg{S}" = 0, "Foot{S}" = 0 and Body = 0 so the stance sweep and the stance drop
--   are not smoothed into a slide.
-- Optional flight keys (b06-1210 low-speed flight fix); a profile without them is unchanged:
--   flap.beat_s                 the wings keep their own beat clock (seconds per beat) whenever airborne, so a
--                               slow or hovering flight beats as fully and as fast as follow-speed flight
--   flap.open_lead              the wings open (and keep beating) at this multiple of the flight weight, so they
--                               spread before the body lifts and beat down to the touchdown (3 = full at 1/3)
--   flap.launch_phase_deg       with beat_s: on each take-off the beat clock restarts here (90 = top of the
--                               upstroke), so the lift-off rides a full downstroke
local function strideGait(g, state, input, dt, ready, stride)
	local Lg = g.leg_len
	local scale = input.scale or 1
	local G = state.gait
	local phi0 = rad(g.leg_rest_deg or 0)
	local rest = Lg * math.sin(phi0)
	if not G then
		G = {
			off = 0,
			v = 0,
			still = 1,
			run = false,
			feet = {
				L = { stance = true, u = rest, u0 = rest, b = 0, settle = false },
				R = { stance = true, u = rest, u0 = rest, b = 0, settle = false },
			},
		}
		state.gait = G
	end
	local hop = g.hop == true
	local centre = rad(g.stride_center_deg or 0)
	local reach = rad(g.stride_reach_deg or 38)
	local uf = Lg * math.sin(centre + reach)
	local ub = Lg * math.sin(centre - reach)
	local ubMax = Lg * math.sin(centre - reach - rad(12))
	local ufMax = Lg * math.sin(centre + reach + rad(12))
	local span = uf - ub

	-- Ground travel along the facing since the last frame (PetController's input.advance, signed; input.moved
	-- is its capped magnitude, so the cap marks a snap or warp, which resets the stride). A planted foot also
	-- swings round the pivot when the body yaws, by its sideways offset (walk.foot_lateral) times the turn.
	local dD = input.advance or input.moved
	local flat = if input.look then Vector3.new(input.look.X, 0, input.look.Z) else Vector3.zero
	local dYaw = 0
	if flat.Magnitude > 1e-3 then
		flat = flat.Unit
		if G.look then
			dYaw = math.atan2(G.look:Cross(flat).Y, G.look:Dot(flat))
		end
		G.look = flat
	end
	local lat = g.foot_lateral or 0
	local function slide(side)
		return dD + (if side == "L" then -lat else lat) * dYaw
	end
	if input.moved >= (g.teleport_studs or 3.99) then
		dD, dYaw = 0, 0
		G.run = false
		for _, ft in G.feet do
			ft.stance, ft.u, ft.settle = true, rest, false
		end
	end
	if dt > 0 then
		G.v += (dD / dt - G.v) * math.min(1, dt / 0.1)
	end
	local moving = math.abs(G.v) > 0.5 and ready
	G.still = if moving then 0 else G.still + dt
	if not ready then -- airborne or casting: the legs tuck or brace, restart from the rest stance
		G.run = false
		for _, ft in G.feet do
			ft.stance, ft.u, ft.settle = true, rest, false
		end
	end

	local walkDuty, runDuty = g.walk_duty or 0.55, g.run_duty or 0.2
	local duty = math.clamp(span / math.max(1e-3, stride), runDuty, walkDuty)
	local order = { "L", "R" }
	if moving then
		if not G.run then -- first step: L lifts now, R stays planted and carries the body
			G.run = true
			G.off = duty * tau - state.phase
		end
		local gp = (state.phase + G.off) % tau
		for i, side in order do
			local ft = G.feet[side]
			local q = (gp + (if hop or i == 1 then 0 else math.pi)) % tau
			local wantStance = q < duty * tau
			if ft.stance then
				ft.u -= slide(side)
				if (not wantStance and ft.u < uf - 0.25 * span) or ft.u < ubMax or ft.u > ufMax then
					ft.stance, ft.u0, ft.b, ft.settle = false, ft.u, 0, false
					ft.back = ft.u > ufMax -- backing up: step back
				end
			end
			if not ft.stance then
				local b
				if not wantStance then
					b = (q - duty * tau) / ((1 - duty) * tau)
				elseif ft.b > 0.5 then
					b = 1 -- the cycle reached this foot's plant
				else
					-- a forced early step (the stance ran out of reach) swings over the cycle's swing distance
					b = ft.b + math.abs(dD) / math.max(0.05, (1 - duty) * stride)
				end
				ft.b = math.clamp(math.max(ft.b, b), 0, 1)
				ft.u = ft.u0 + ((if ft.back then ub else uf) - ft.u0) * smooth(ft.b)
				if ft.b >= 1 then
					ft.stance = true
				end
			end
		end
	elseif G.still > 0.08 then
		-- Stopped: finish any step in time, then step each foot (both for a hop) back under the hip.
		G.run = false
		local busy = false
		for _, side in order do
			local ft = G.feet[side]
			if ft.stance then
				ft.u -= slide(side)
			end
			if not ft.stance then
				ft.b = math.min(1, ft.b + dt / (g.settle_s or 0.18))
				local target = if ft.settle then rest else uf
				ft.u = ft.u0 + (target - ft.u0) * smooth(ft.b)
				if ft.b >= 1 then
					ft.stance = true
				end
				busy = true
			end
		end
		if not busy then
			for _, side in order do
				local ft = G.feet[side]
				if math.abs(ft.u - rest) > 0.03 then
					ft.stance, ft.u0, ft.b, ft.settle = false, ft.u, 0, true
					if not hop then
						break
					end
				end
			end
		end
	else
		for _, side in order do
			local ft = G.feet[side]
			if ft.stance then
				ft.u -= slide(side)
			end
		end
	end

	-- Leg angles from the foot offsets, the stance drop that keeps the planted ankle on the floor,
	-- and the swing lift (studs, converted to profile units for offsets).
	local out = { lift = {}, alpha = {}, drop = 0, hopArc = 0 }
	local liftStuds = g.lift_studs or 0.45 * Lg
	local anyStance = false
	for _, side in order do
		local ft = G.feet[side]
		local a = math.asin(math.clamp(ft.u / Lg, -0.98, 0.98))
		out.alpha[side] = a
		if ft.stance then
			anyStance = true
			out.drop = math.max(out.drop, Lg * (math.cos(phi0) - math.cos(a)))
			out.lift[side] = 0
		else
			out.lift[side] = math.sin(math.pi * ft.b)
		end
	end
	if hop and not anyStance then
		out.hopArc = out.lift.L
	end
	out.drop /= scale
	out.liftStuds = liftStuds / scale
	out.phi0 = phi0
	-- Feature phase: L leads (s = 1) as it lands, as in the time gait.
	out.phase = state.phase + G.off + math.pi / 2
	return out
end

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
	local aloft = g.airborne == true
	local want = if aloft or (state.moveT > (g.takeoff_after_s or 0.9) and not cast) then 1 else 0
	local flyAbove = g.fly_above_speed
	if flyAbove then
		-- Gait change: above the speed its legs can plant at, the bird takes off; it lands again below 60%.
		local gs = state.groundSpeed or 0
		state.fastFly = if state.fastFly then gs > 0.6 * flyAbove else gs > flyAbove
		if state.fastFly and not cast then
			want = 1
		end
	end
	local fl = state.fly or 0
	local launch = false
	if w.launch_phase_deg then
		launch = want == 1 and (state.wantFly or 0) == 0 and fl < 0.5
		state.wantFly = want
	end
	local rate = if want > fl then (g.takeoff_s or 0.35) else (g.land_s or 0.5)
	fl += (want - fl) * math.min(1, dt / rate)
	state.fly = fl
	local air = smooth(fl)
	local walk = f * (1 - air) * plant
	local beatAmp = if aloft then 1 - (1 - (g.glide_amp or 1)) * f else 1
	local leanIn = if aloft then f else 1

	local s = math.sin(state.phase)
	local c = math.cos(state.phase)
	local hop = g.hop == true
	-- On the shared distance clock (cycle.stride_studs) state.phase follows the ground; the wings keep time.
	local wingPhase = if p.cycle.stride_studs and state.timePhase then state.timePhase else nil
	local gait = if wingPhase
			and g.leg_len
			and input.moved
		then strideGait(g, state, input, dt, air < 0.5 and plant > 0.5, state.stride or p.cycle.stride_studs)
		else nil
	if w.beat_s then
		state.wingClock = ((state.wingClock or state.phase) + dt * tau / w.beat_s) % tau
		if launch then
			state.wingClock = rad(w.launch_phase_deg)
		end
		wingPhase = state.wingClock
	end
	local beat = if wingPhase then math.sin(wingPhase) else s
	if gait then
		s = math.sin(gait.phase)
		c = math.cos(gait.phase)
	end

	-- Body: breath on the ground, a step bob while walking, lift and flap bob in the air,
	-- forward pitch in flight, lean into turns.
	local stepBob = (p.bob.travel or 0.08) * math.abs(s) * walk
	if hop then
		stepBob += (g.hop_height or 0.4) * math.max(0, s) * walk
	end
	if gait then -- the stance leg sets the body height; a hop flies between plants
		stepBob = (-gait.drop + (if hop then (g.hop_height or 0.4) * gait.hopArc else 0)) * (1 - air) * plant
	end
	local flapBob = -(p.bob.idle or 0.1) * beat * air * beatAmp
	local lift = (g.hover_height or 1.2) * air
	local body = offset({ 0, p.breath.amp * listen * (1 - f) * plant + stepBob + flapBob + lift, 0 })
	body *= castBody(cast, load, release)
	local pitch = (w.travel_pitch_deg or -14) * air * leanIn + (g.walk_pitch_deg or -4) * walk
	local waddle = (g.waddle_deg or 0) * s * walk
	add("Body", body * CFrame.Angles(rad(pitch), 0, rad(-(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f) + waddle)))

	-- Head-bob: within each step the head holds still in space (NeckMid pitches back as the body
	-- moves forward) and snaps forward at the step change. One snap per footfall (2 per cycle).
	local saw = ((if gait then gait.phase else state.phase) * 2 / tau) % 1
	local hold = (saw < 0.8) and (saw / 0.8) or (1 - (saw - 0.8) / 0.2)
	local bobDeg = (g.head_bob_deg or 9) * (hold - 0.5) * walk
	local neckShare = p.turn.neck_share or 0.4
	add("NeckMid", CFrame.Angles(rad(bobDeg), rad((p.turn.head_lead_deg or 0) * neckShare * turn), rad(-waddle * 0.6)))
	local sw = p.swivel
	if sw then
		if acc > 0 and (state.lastAccent or 0) <= 0 then
			state.swivelSide = -(state.swivelSide or -1)
		end
		state.lastAccent = acc
		local side = acc * (state.swivelSide or 1)
		add("NeckMid", CFrame.Angles(0, rad((sw.yaw_deg or 28) * side), rad((sw.roll_deg or 0) * 0.5 * side)))
		add("Head", CFrame.Angles(0, rad((sw.head_yaw_deg or 0) * side), rad((sw.roll_deg or 0) * side)))
	end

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
			rad(5 * listen * (1 - f) + (p.turn.head_lead_deg or 0) * (1 - neckShare) * turn),
			0
		)
	)
	if p.crest then
		-- Crest lifts with attention: on the idle accent, on take-off, and on each tap.
		local attention = math.max(acc, tap * 0.6, air * 0.4)
		local trill = p.crest.trill
		local shiver = 0
		if trill then
			local voice = math.max(acc, if cast then load * (1 - release) else 0)
			shiver = (trill.amp_deg or 4) * math.sin(now * tau * (trill.hz or 9)) * voice
		end
		add("Crest", CFrame.Angles(rad((p.crest.lift_deg or -14) * attention + shiver), 0, 0))
		if p.crest.tip_lift_deg then
			add("CrestTip", CFrame.Angles(rad(p.crest.tip_lift_deg * attention + 1.5 * shiver), 0, 0))
		end
	end

	-- Wings: folded perch pose on the ground (with a small flutter on each step), avian flap in
	-- the air, banking into turns. L yaw +, roll -; R mirrors.
	local wristBeat = math.sin((wingPhase or state.phase) - (w.wrist_lag or 0.88))
	local perch = p.perch or {}
	local open = 1 - release
	local tuck = if aloft then air * (0.45 + 0.55 * f) else air
	local wAir = if w.open_lead then math.min(1, air * w.open_lead) else air
	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1
		local liftA = (w.lift_deg - 3 + (w.lift_amp_deg - 5) * beat * beatAmp) * wAir
		local sweep = (w.sweep_deg - 5 + w.sweep_amp_deg * wristBeat * beatAmp) * open * wAir
		local fold = (w.wrist_fold_deg - 7 + (w.wrist_amp_deg + 2) * wristBeat * beatAmp) * open * wAir
		liftA += (p.turn.wing_bank_deg or 0) * turn * m * wAir
		local pw = perch.wing or { 0, 8, 6 }
		local pr = perch.wrist or { 0, 10, 0 }
		local flutter = (perch.flutter_deg or 4) * math.abs(s) * walk
		local ground = 1 - wAir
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
		local sg = if hop or side == "L" then 1 else -1
		local swing = s * sg
		-- foot is off the ground while swinging forward (a hop lifts both feet in the body's airborne half)
		local liftPhase = if hop then math.max(0, s) else math.max(0, c * sg)
		local stride = (g.stride_deg or 28) * swing * walk
		local foot = -(g.foot_counter or 0.8) * stride + (g.foot_curl_deg or -25) * liftPhase * walk
		local paddle = if aloft then (g.paddle_deg or 0) * m * beat else 0
		local legLift = nil
		if gait then
			-- Distance stride: the hip angle puts the ankle at the foot's ground offset (body pitch
			-- removed) and the foot stays level; the swing lifts the leg and curls the toes.
			local gw = (1 - air) * plant
			stride = math.deg(gait.alpha[side] - gait.phi0 - rad(pitch)) * gw
			foot = (-(stride + pitch * gw) + (g.foot_curl_deg or -25) * gait.lift[side]) * gw
			legLift = CFrame.new(0, gait.liftStuds * gait.lift[side] * gw, 0)
		end
		local legCF = CFrame.Angles(rad(stride + (g.tuck_leg_deg or -45) * tuck + paddle), 0, rad(-waddle))
		add("Leg" .. side, if legLift then legLift * legCF else legCF)
		add("Foot" .. side, CFrame.Angles(rad(foot + (g.tuck_foot_deg or -40) * tuck - 0.6 * paddle), 0, 0))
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
