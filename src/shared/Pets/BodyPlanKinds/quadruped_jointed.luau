-- BodyPlanPose motion kind 'quadruped_jointed': function(p, state, input, add). Owner: claude-pilot-quadruped_jointed-1129 (S04).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose. cycle.foot_plant (opt-in, b06-1210) adds
-- the shared planted-foot IK layer below (footPlant); profiles without it run jointedLayers unchanged.

local Core = require(script.Parent.Parent.BodyPlanCore)
local rad = Core.rad
local finish = Core.finish
local quadrupedCore = Core.quadrupedCore

-- Tripo quadruped limbs carry three game segments (Front, FrontLower, FrontPaw; same for
-- Hind). The upper segment strides like the v1 quadruped. While a foot swings forward the
-- lower segment folds and the paw curls, then both straighten for the plant; at the end
-- of stance the paw rolls off the toe. Signs are profile numbers, authored for L.
-- Fallbacks match the template's measured defaults (bodyplans/quadruped_jointed.json, batch b03,
-- 29 Nov): swinging paws clear the floor on both S01's jointed rig and S04's rig.
local function jointedLayers(p, state, input, add)
	local signals, plant = quadrupedCore(p, state, input, add)
	local g = p.gait
	local f = input.travel
	local c = math.cos(state.phase)
	local s = math.sin(state.phase)
	local bound = g.pattern == "bound"
	for _, side in { "L", "R" } do
		local sgn = if bound or side == "L" then 1 else -1
		local weight = f * plant
		-- Front of a side swings forward while cos(phase)*sgn > 0; its hind leg is in antiphase.
		local frontLift = math.max(0, c * sgn) * weight
		local hindLift = math.max(0, -c * sgn) * weight
		local frontPush = math.max(0, -s * sgn) * math.max(0, -c * sgn) * weight
		local hindPush = math.max(0, s * sgn) * math.max(0, c * sgn) * weight
		-- Stance: rotating a long, angled limb from the hip drives the planted foot into the
		-- floor. *_stance_comp counter-flexes the lower segment against the upper swing, and
		-- paw_flat keeps the paw at its rest pitch, while the foot is down (S04 pilot, 29 Nov).
		local frontUpper = g.front_swing_deg * s * sgn * weight
		local hindUpper = -g.hind_swing_deg * s * sgn * weight
		local frontStance = 1 - math.max(0, c * sgn)
		local hindStance = 1 - math.max(0, -c * sgn)
		local flat = g.paw_flat or 1
		local frontLower = (g.front_lower_flex_deg or 28) * frontLift
			- (g.front_stance_comp or 1.6) * frontUpper * frontStance
		local hindLower = (g.hind_lower_flex_deg or -42) * hindLift
			- (g.hind_stance_comp or 1.6) * hindUpper * hindStance
		add("FrontLower" .. side, CFrame.Angles(rad(frontLower), 0, 0))
		add(
			"FrontPaw" .. side,
			CFrame.Angles(
				rad(
					(g.front_paw_flex_deg or -8) * frontLift
						+ (g.front_toe_off_deg or -8) * frontPush
						- flat * (frontUpper + frontLower) * frontStance
				),
				0,
				0
			)
		)
		add("HindLower" .. side, CFrame.Angles(rad(hindLower), 0, 0))
		add(
			"HindPaw" .. side,
			CFrame.Angles(
				rad(
					(g.hind_paw_flex_deg or 16) * hindLift
						+ (g.hind_toe_off_deg or -8) * hindPush
						- flat * (hindUpper + hindLower) * hindStance
				),
				0,
				0
			)
		)
	end
	finish(p, add, signals)
end

-- Planted feet (opt-in, b06-1210): cycle.foot_plant = true with a motion.foot block, on top of the distance
-- clock (cycle.stride_studs). Generic piece of E01's planted-hoof trot, shared so any jointed quadruped can
-- keep its own species gait without borrowing another species' kind. Profiles without cycle.foot_plant run
-- jointedLayers alone, unchanged. Zero the gait.*_deg leg swing and the Body and leg springs in the profile:
-- this layer owns the legs, and a spring would smear the solve back into slip.
--
-- p.foot = { duty, speed (time-clock fallback, studs/s), drop, bob, body_origin, front = leg, hind = leg,
--   anchor, lat_max, slack, restep, turn_reach, turn_step_s, swing_match, roll }
-- leg = { S, E, C, F (shoulder/hip, elbow/stifle, carpus/hock, sole point; rig coords of the L side), bend
--   (-1 forearm forward, +1 stifle forward), reach, lift, tuck_deg, and per roll style:
--   roll "hoof" (default): follow or extend (cannon lean), half (hoof rolls heel then toe over its half-sole);
--   roll "plantigrade": the paw stays at its rest pitch through the stance, strikes heel first (toe up
--   strike_deg, pivoting on the heel `heel` studs behind F for the first heel_s of the stance) and peels off
--   the toes (heel up toe_off_deg, pivoting on the toe `toe` studs ahead of F for the last toe_s) }
-- Each leg is solved per frame: the sole point F is placed on its target and the upper pair is solved as a
-- two-bone chain bending the species' way; the upper bones cancel the Body's roll and pitch so the barrel can
-- roll over the planted feet without dragging them. Diagonal pairs: FrontL+HindR plant around phase pi,
-- FrontR+HindL around 0.
-- Anchored feet (distance clock with input.moved; foot.anchor = false turns it off): a planted foot keeps one
-- world spot, undoing the root's advance, side-slip and yaw each frame. Trot (weight travel): a foot pushed
-- past lat_max across or slack beyond its sweep re-steps through the rest of its stance in the air instead of
-- skating; swing carries it from where it lifted to the next landing (swing_match 0..1: it leaves and meets
-- the ground at that fraction of the stance's sweep velocity). Stand (weight 1 - travel): a planted foot holds
-- while the pet pivots or settles and steps back to rest once turn_reach studs away, at most two feet and
-- never both of a pair; it adds only the change from the rest solve, so a standing pet is unchanged.
-- Stop (stop-step fix, b06-1210): a foot caught in the air lands at rest and counts as stepping; a planted
-- foot keeps its spot (trot's clamp range, so the hand-over cannot pop) and eases its heel/toe roll flat in
-- place; while the root still moves faster than halt_speed (studs/s, 1) it steps only past slack, after the
-- halt at turn_reach or once its leg cannot reach it flat. A step leaves from its world spot and lifts before
-- it travels (no lateral motion in its first and last fifth). The rest solve that the stand subtracts ignores this layer's drop and bob, so a slowing pet does
-- not press its planted feet into the floor.
-- Start and stop (start/stop fix, b06-1210): a swing lifts from where the foot is and runs the rest of its phase
-- as one whole arc (a swing that starts late lifts lower); a planted foot whose phase is already past mid-swing
-- when the trot takes over waits flat for its stance; a stand step still in the air finishes as a re-step. Every
-- swing and re-step also runs on time (at most 1.1 swings at the live phase rate, or turn_step_s), so a slowing
-- pet cannot hang a foot: one that is down before its stance plants there, eases flat and waits. Below travel 0.5
-- the trot keeps the legs until every airborne foot is down and lifts no planted foot, so the stand takes over
-- with all feet on the floor. The sole height changes at most 1.6 swing-peak speeds per frame. The root's
-- side-slip takes the side that keeps its travel heading continuous when the slip is clear (a stop turn swings
-- the facing past a straight path, so the root slides away from that turn).
-- Turn-stop (b06-1210): planted feet undo the root's yaw about the model pivot of the rig template (profile `rig`),
-- where PetController turns the follower, not about the rig origin, and the root's side-slip keeps a straight piece
-- of the path or else slides toward the turn. A planted foot's clamp range never shrinks while
-- it stays down. A trot re-step fits in the rest of the stance (at most turn_step_s, at least half), leaves from its
-- carried world spot, lifts before it travels and stops travelling before it sets down; too late for one, a foot the
-- leg still reaches holds its spot to the end of the stance. A swing that does not leave from a stance's end leaves
-- from a carried world spot.

local tau = Core.tau
local identity = Core.identity
local sin, cos, atan2, sqrt = math.sin, math.cos, math.atan2, math.sqrt

local CENTRE = { FrontL = math.pi, HindR = math.pi, FrontR = 0, HindL = 0 }
local PARTNER = { FrontL = "FrontR", FrontR = "FrontL", HindL = "HindR", HindR = "HindL" }

-- Angle of a (fwd, up) vector measured from straight down, positive forward (CFrame.Angles pitch).
local function ang(f, u)
	return atan2(f, -u)
end

local function ease(k)
	return (1 - cos(math.pi * k)) / 2
end

-- Per-leg geometry and solver for one frame: the shoulder after the Body's pose, segment lengths, the paw
-- pitch rule and a two-bone solve from a sole target (x forward, height y, paw tilt phi, lateral dz).
local function legRig(leg, side, body, bodyOrigin, roll)
	local mx = if side == "L" then 1 else -1
	local S0, E0, C0, F0 = leg.S, leg.E, leg.C, leg.F
	local sw = bodyOrigin + body:PointToWorldSpace(Vector3.new(S0[1] * mx, S0[2], S0[3]) - bodyOrigin)
	local sf, su = -sw.Z, sw.Y
	local lu = sqrt((E0[3] - S0[3]) ^ 2 + (E0[2] - S0[2]) ^ 2)
	local ll = sqrt((C0[3] - E0[3]) ^ 2 + (C0[2] - E0[2]) ^ 2)
	local lp = sqrt((F0[3] - C0[3]) ^ 2 + (F0[2] - C0[2]) ^ 2)
	local au0 = ang(-(E0[3] - S0[3]), E0[2] - S0[2])
	local al0 = ang(-(C0[3] - E0[3]), C0[2] - E0[2])
	local ap0 = ang(-(F0[3] - C0[3]), F0[2] - C0[2])
	local plant = (leg.roll or roll) == "plantigrade"
	local rig = { mx = mx, F0 = F0, rest = -F0[3], lat0 = F0[1] * mx, plant = plant }
	local chain = (leg.extend or 0.98) * (lu + ll)
	function rig.lean(x, y)
		if plant then
			return 0 -- a plantigrade paw keeps its rest pitch; the roll is added by the stance and swing
		end
		if not leg.extend then
			return (leg.follow or 0.3) * atan2(x + S0[3], S0[2])
		end
		local df, du = sf - x, su - y
		local dd = sqrt(df * df + du * du)
		local cf, cu
		if dd >= lp + chain or dd <= math.abs(chain - lp) then
			cf, cu = x + df / dd * lp, y + du / dd * lp
		else
			local a = (lp * lp - chain * chain + dd * dd) / (2 * dd)
			local hh = sqrt(math.max(0, lp * lp - a * a))
			local pf, pu = x + a * df / dd, y + a * du / dd
			local c1 = ang(x - (pf - hh * du / dd), y - (pu + hh * df / dd)) - ap0
			local c2 = ang(x - (pf + hh * du / dd), y - (pu - hh * df / dd)) - ap0
			return if math.abs(c1) < math.abs(c2) then c1 else c2
		end
		return ang(x - cf, y - cu) - ap0
	end
	function rig.solve(xF, yF, phi, dz)
		-- A lateral offset rolls the whole leg about the shoulder/hip's forward axis, reaching the depth that,
		-- rolled, keeps the foot at the same height.
		local lroll = 0
		if dz ~= 0 then
			local a = (F0[1] - S0[1]) * mx
			local hy = su - yF
			local depth = sqrt(math.max(1e-6, (a + dz) ^ 2 + hy * hy - a * a))
			lroll = atan2(a + dz, hy) - atan2(a, depth)
			yF = su - depth
		end
		local ap = ap0 + phi
		local cf, cu = xF - lp * sin(ap), yF + lp * cos(ap)
		local dx, dy = cf - sf, cu - su
		local r = sqrt(dx * dx + dy * dy)
		r = math.clamp(r, math.abs(lu - ll) + 1e-3, (lu + ll) * 0.9995)
		local beta = ang(dx, dy)
		local delta = math.acos(math.clamp((lu * lu + r * r - ll * ll) / (2 * lu * r), -1, 1))
		local au = beta + (leg.bend or 1) * delta
		local ef, eu = sf + lu * sin(au), su - lu * cos(au)
		local al = ang(cf - ef, cu - eu)
		local tu = au - au0
		local tl = al - al0 - tu
		return tu, tl, phi - tu - tl, lroll
	end
	-- Sole change (forward, up) between subtracting k and kl of the rest solve (a0, b0, c0) from the angles (a, b, c):
	-- how far a change in travel moves a planted sole off the spot it held at kl.
	function rig.drift(a, b, c, a0, b0, c0, k, kl)
		local function fk(tu, tl, tp)
			local au, al, ap = au0 + tu, al0 + tu + tl, ap0 + tu + tl + tp
			return lu * sin(au) + ll * sin(al) + lp * sin(ap), -lu * cos(au) - ll * cos(al) - lp * cos(ap)
		end
		local x1, y1 = fk(a - kl * a0, b - kl * b0, c - kl * c0)
		local x2, y2 = fk(a - k * a0, b - k * b0, c - k * c0)
		return x1 - x2, y1 - y2
	end
	-- True when the upper pair cannot reach a sole target (the solve would hang the foot in the air): past full
	-- reach, or past the rest pose's own reach on a rig that stands at full extension.
	function rig.short(xF, yF, phi)
		local function need(x, y, ph)
			local ap = ap0 + ph
			return sqrt((x - lp * sin(ap) - sf) ^ 2 + (y + lp * cos(ap) - su) ^ 2)
		end
		local rx, ry = -F0[3], F0[2]
		return need(xF, yF, phi) > math.max((lu + ll) * 0.999, need(rx, ry, rig.lean(rx, ry)) + 0.02)
	end
	function rig.stand(x, dz, hop)
		local y = F0[2] + hop
		return rig.solve(x, y, rig.lean(x, y), dz)
	end
	return rig
end

-- Undo the root's motion this frame on a planted foot's pet-space point. The follower yaws about its model pivot
-- (mv.pl lateral, mv.pf forward in rig coordinates), not about the rig origin.
local function carry(track, rig, mv)
	-- turn first, then take off the step: PetController measures advance (and so the slip) along the new facing
	local px, pz = rig.lat0 + track.z - mv.pl, track.x - mv.pf
	local c, sn = cos(mv.yaw), sin(mv.yaw)
	px, pz = px * c + pz * sn - mv.lat, -px * sn + pz * c - mv.adv
	track.x, track.z = pz + mv.pf, px + mv.pl - rig.lat0
end

-- Clamp half-range of a planted foot's sweep: it never shrinks while the foot stays down (a slowing pet's stride
-- shortens, and a shrinking clamp would drag the planted foot along the floor).
local function holdSpan(track, d)
	if track.on then
		track.dm = math.max(track.dm or d, d)
		return track.dm
	end
	track.dm = nil
	return d
end

-- Plantigrade sole at stance fraction s with its flat (heel and toe down) sole point at xc: heel strike rolls
-- about the heel, toe-off about the toe, the middle of the stance is flat.
local function plantRoll(leg, xc, y0, s)
	local hs, ts = leg.heel_s or 0.3, leg.toe_s or 0.35
	if s < hs then
		local ph = rad(leg.strike_deg or 12) * (1 - ease(s / hs))
		local heel = leg.heel or 0.3
		return xc - heel + heel * cos(ph), y0 + heel * sin(ph), ph
	elseif s > 1 - ts then
		local ph = -rad(leg.toe_off_deg or 30) * ease((s - (1 - ts)) / ts)
		local toe = leg.toe or 0.15
		return xc + toe - toe * cos(ph), y0 - toe * sin(ph), ph
	end
	return xc, y0, 0
end

-- Planted pose of a sole whose flat spot is xc, without roll: flat for a plantigrade paw, the half-sole lean for a
-- hoof or digitigrade pad.
local function flatPose(rig, leg, xc)
	local F0 = rig.F0
	if rig.plant then
		return xc, F0[2], 0
	end
	local tilt = rig.lean(xc, F0[2])
	local hl = leg.half or 0
	local xF = xc - math.sign(tilt) * hl * (1 - cos(tilt))
	local yF = F0[2] + hl * math.abs(sin(tilt))
	return xF, yF, rig.lean(xF, yF)
end

-- A foot that is down before its stance (or kept down while the stop holds the trot) plants at track.x and
-- eases its roll (offsets from its flat pose) out in half turn_step_s, then waits flat for its stance.
local function startWait(track, now, ox, oy, ophi)
	track.early, track.flat = true, true
	track.wt, track.wox, track.woy, track.wophi = now, ox, oy, ophi
end

-- Trot pose of one leg. With `track` (anchored) the stance holds the world spot; `own` lets this layer change
-- the leg's state (landing, re-step, lift-off), otherwise it only reads it. clk (anchored only, footClock): now,
-- swing (time budget of a whole swing), step (of a re-step), hold (the stop holds the trot: no new lift-off).
local function trotPose(rig, leg, centre, phase, h, travelS, stride, track, own, clk)
	local duty = h.duty or 0.4
	local d = if stride then stride * duty / 2 else (h.speed or 14) * travelS * duty / 2
	local F0 = rig.F0
	local x0 = rig.rest + (leg.reach or 0)
	local lean = rig.lean
	local u = ((phase - centre + math.pi) % tau) / tau - 0.5 -- 0 at mid-stance
	local xF, yF, phi
	local dz = 0
	local lm, sl = h.lat_max or 1.2, h.slack or 0.8
	local dd = if track then holdSpan(track, d) else d
	if math.abs(u) <= duty / 2 then
		local s = u / duty + 0.5
		local xc = x0 + d - 2 * d * s
		local hop = 0
		local stepping = false
		if track then
			track.sw, track.early, track.sc = nil, nil, nil
			-- (a swing is cut short when more than 1.5 frames of its progress were left)
			local short = (track.sp or 1) + 1.5 * (track.sinc or 0) < 1
			track.sp, track.sinc = nil, nil
			if own and (track.ist or not track.on and not track.step and short) then
				-- a stand step still in the air when the trot takes over, or a swing its phase cut short, lands where
				-- it is: planted there, its height and roll eased out in half turn_step_s
				local x = track.cx or xc
				local bx, by, bphi = flatPose(rig, leg, x)
				track.ist, track.on, track.x, track.z = nil, true, x, track.cz or 0
				startWait(track, clk.now, 0, F0[2] + (track.cy or 0) - by, (track.cphi or bphi) - bphi)
				track.early = nil
			end
			if track.step then
				-- a re-step runs on its own time (turn_step_s) from the world spot it left (footPlant carries bx/bz)
				-- to the stance's live spot: it lifts before it travels and stops travelling before it sets down, so
				-- no grounded foot moves sideways; a stance that ends first hands it to the swing in the air
				local k = math.clamp((s - track.bs) / math.max(1e-3, 1 - track.bs), 0, 1)
				if clk and track.bt then
					k = math.clamp((clk.now - track.bt) / (track.bd or clk.step), 0, 1)
				end
				local e2 = ease(k)
				local em = ease(math.clamp((k - 0.2) / 0.6, 0, 1))
				xc, dz = track.bx + (xc - track.bx) * em, track.bz * (1 - em)
				hop = (track.by or 0) * (1 - e2) + (h.restep or 0.5) * (leg.lift or 0.8) * sin(math.pi * k)
				stepping = true
				if own then
					track.lx, track.lz = xc, dz
					if k >= 1 then
						-- down before its stance ended: it holds this spot, flat, for the rest of the stance
						track.step, track.on, track.x, track.z, track.flat = nil, true, xc, dz, true
					end
				end
			elseif track.on then
				local x, z = math.clamp(track.x, x0 - dd - sl, x0 + dd + sl), math.clamp(track.z, -lm, lm)
				if own and (x ~= track.x or z ~= track.z) then
					-- past the clamp: a re-step that fits in the rest of the stance (at most turn_step_s, at least half
					-- of it); too late for one, a foot the leg still reaches holds its world spot to the end of the stance
					local rem = (1 - s) * duty / (1 - duty) * clk.live
					if rem < 0.5 * clk.step and math.abs(track.z) <= 1.5 * lm
						and not rig.short(track.x, F0[2], lean(track.x, F0[2])) then
						track.hold, x, z = true, track.x, track.z
					else
						-- (from its world spot, where it was drawn last frame)
						x, z = track.x, track.z
						track.on, track.ist, track.flat, track.wt, track.hold = false, nil, nil, nil, nil
						track.step, track.bs, track.bx, track.bz, track.by, track.bt = true, s, x, z, 0, clk.now
						track.bd = math.clamp(rem, 0.5 * clk.step, clk.step)
						track.lx, track.lz = x, z
					end
				elseif own then
					track.hold = nil
				end
				xc, dz = x, z
			elseif own then
				track.on, track.x, track.z, track.ist = true, xc, 0, nil
			end
		end
		if rig.plant then
			if stepping or (track and track.flat) then
				xF, yF, phi = xc, F0[2] + hop, 0
			else
				xF, yF, phi = plantRoll(leg, xc, F0[2], s)
			end
		else
			local tilt = lean(xc, F0[2])
			local hl = leg.half or 0
			xF = xc - math.sign(tilt) * hl * (1 - cos(tilt))
			yF = F0[2] + hl * math.abs(sin(tilt)) + hop
			phi = lean(xF, yF)
		end
		if track and track.wt then
			-- a foot that landed early or cut its swing short eases its height and roll out in place
			local f = 1 - ease(math.clamp((clk.now - track.wt) / clk.land, 0, 1))
			xF, yF, phi = xF + track.wox * f, yF + track.woy * f, phi + track.wophi * f
			if f <= 0 and own then
				track.wt = nil
			end
		end
		if track and own then
			-- roll offset of a planted foot from its flat spot, eased out in place if the pet stops now
			track.ro = if track.on
				then { xF - xc, yF - F0[2], phi - (if rig.plant then 0 else lean(xc, F0[2])) }
				else nil
		end
	else
		local q = ((u - duty / 2) % 1) / (1 - duty)
		local x1 = x0 - d
		local xL = x0 + d
		local y1, yL, phi0, phiL
		if rig.plant then
			x1, y1, phi0 = plantRoll(leg, x1, F0[2], 1)
			xL, yL, phiL = plantRoll(leg, xL, F0[2], 0)
		end
		local amp, ly, waiting = 1, 0, false
		if track then
			if own then
				local inRange = track.on
					and math.abs(track.z) <= lm
					and track.x >= x0 - dd - sl
					and track.x <= x0 + dd + sl
					and not rig.short(track.x, rig.F0[2], rig.lean(track.x, rig.F0[2]))
				local behind = false
				if track.early and not inRange then
					-- left behind while it waited: it swings now
					track.early, track.sw, behind = nil, nil, true
				end
				-- latch where the paw leaves the ground (end of a stance, a re-step or the stand)
				if not track.sw then
					track.sw = true
					if inRange and (q > 0.5 or clk.hold) then
						-- planted late in its swing phase (a start) or while the stop holds the trot: it waits
						-- (a hoof's stance pose is its flat pose; a plantigrade paw eases its heel/toe roll out)
						local ro = if rig.plant and track.ro then track.ro else { 0, 0, 0 }
						startWait(track, clk.now, ro[1], ro[2], ro[3])
					else
						if rig.plant then
							if track.on then
								-- from a planted stance: its toe-off (or flat) pose at the spot carried this frame (held
								-- within the clamp the stance and the stand show it at)
								local xs = if track.hold or behind then track.x else math.clamp(track.x, x0 - dd - sl, x0 + dd + sl)
								local x, y, ph = xs, F0[2], 0
								if not track.flat then
									x, y, ph = plantRoll(leg, xs, F0[2], 1)
								end
								track.lx, track.ly, track.lphi, track.lz =
									x, y - F0[2], ph, if track.hold or behind then track.z else math.clamp(track.z, -lm, lm)
							else
								track.lx, track.ly, track.lphi = track.cx or x1, track.cy or 0, track.cphi or phi0
								track.lz = track.cz or track.lz
							end
						elseif track.on then
							track.lx, track.lz, track.ly = math.clamp(track.x, x0 - dd - sl, x0 + dd + sl), math.clamp(track.z, -lm, lm), 0
							if track.hold or behind then
								track.lx, track.lz = track.x, track.z
							end
						else
							-- from the air (a stand step): from the height it has now
							local hl = leg.half or 0
							track.ly = (track.cy or 0) - hl * math.abs(sin(lean(track.lx or x1, F0[2])))
						end
						-- a swing that does not leave from a stance's end (a re-step or stand step in the air, a waiting foot
						-- left behind) leaves from a world spot: footPlant carries its start point (lx, lz)
						track.sc = behind or not track.on
						track.flat, track.hold = nil, nil
						track.sq0, track.st0, track.sT = q, clk.now, math.max(0.4, 1 - q) * clk.swing
						track.sp, track.sinc, track.wt = nil, nil, nil
					end
				end
				waiting = track.early == true
				if not waiting then
					track.on, track.step, track.ist, track.ro = false, nil, nil, nil
				end
			end
			if not waiting then
				x1 = track.lx or x1
				-- the rest of the phase as one whole arc from the lift point, and never slower than its time budget
				local q0 = track.sq0 or 0
				local qr = math.clamp((q - q0) / math.max(0.4, 1 - q0), 0, 1)
				if clk and track.st0 then
					qr = math.max(qr, math.clamp((clk.now - track.st0) / math.max(1e-3, track.sT), 0, 1))
				end
				q, amp, ly = qr, math.min(1, math.max(0.4, 1 - q0) / 0.7), track.ly or 0
				track.sinc, track.sp = q - (track.sp or q), q
				if rig.plant then
					y1, phi0 = F0[2] + ly, track.lphi or phi0
				end
			end
		end
		if waiting then
			local bx, by, bphi = flatPose(rig, leg, track.x)
			local f = 1 - ease(math.clamp((clk.now - track.wt) / clk.land, 0, 1))
			xF, yF, phi, dz = bx + track.wox * f, by + track.woy * f, bphi + track.wophi * f, track.z
			track.ro = { xF - track.x, yF - F0[2], phi - (if rig.plant then 0 else lean(track.x, F0[2])) }
		else
			local e = ease(q)
			local arc = sin(math.pi * q) * amp
			if track then
				dz = (track.lz or 0) * (1 - e)
			end
			local km = h.swing_match or 0
			if km > 0 then
				local m = -2 * d * (1 - duty) / duty * km
				local q2, q3 = q * q, q * q * q
				local m0 = if track and track.sc then 0 else m
				xF = (2 * q3 - 3 * q2 + 1) * x1 + (q3 - 2 * q2 + q) * m0 + (3 * q2 - 2 * q3) * xL + (q3 - q2) * m
			else
				xF = x1 + (xL - x1) * e
			end
			if rig.plant then
				yF = y1 + (yL - y1) * e + (leg.lift or 0.8) * arc
				phi = phi0 + (phiL - phi0) * e + rad(leg.tuck_deg or 0) * arc
			else
				local lift0, land = lean(x1, F0[2]), lean(xL, F0[2])
				local hl = leg.half or 0
				yF = F0[2] + (leg.lift or 0.8) * arc + hl * ((1 - e) * math.abs(sin(lift0)) + e * math.abs(sin(land)))
				yF += ly * (1 - e)
				phi = lift0 + (land - lift0) * e + rad(leg.tuck_deg or 0) * arc
			end
			if track and own and q >= 1 then
				-- down before the phase reached its stance (a slowing pet): it plants here and waits for it
				track.on, track.x, track.z = true, x0 + d, 0
				local bx, by, bphi = flatPose(rig, leg, x0 + d)
				startWait(track, clk.now, xF - bx, yF - by, phi - bphi)
			end
		end
	end
	if track and own then
		track.cx, track.cz, track.cy, track.cphi = xF, dz, yF - F0[2], phi
	end
	return xF, yF, phi, dz
end

-- Standing target of one leg: a planted foot holds its world spot while the pet pivots, settles or starts;
-- once it is turn_reach studs from its rest spot it steps back there (at most two feet, never both of a pair).
local function standPose(rig, leg, h, track, now, stepping, name, halted, sweep)
	local rx = rig.rest
	local x, z, hop, tilt = rx, 0, 0, 0
	local dur = h.turn_step_s or 0.22
	if not track.stand then
		-- hand-over from the trot: a planted foot keeps its roll offset and eases it out in place
		track.stand = true
		track.so, track.sw, track.early, track.flat = nil, nil, nil, true
		if track.on and track.ro then
			track.so, track.sox, track.soy, track.sophi = now, track.ro[1], track.ro[2], track.ro[3]
		end
		track.ro = nil
	end
	if not track.on and not track.ist then
		-- caught in the air: land at rest from where it is; it counts as a stepping foot
		track.ist, track.step, track.sw, track.sc, track.hold = now, nil, nil, nil, nil
		track.isx, track.isz, track.isy = track.cx or track.lx or rx, track.cz or track.lz or 0, track.cy or 0
		track.isg = track.isy < 0.05
		track.isphi = if rig.plant then track.cphi or 0 else 0
		if not stepping[name] then
			stepping.n += 1
			stepping[name] = true
		end
	end
	if track.ist then
		local k = math.clamp((now - track.ist) / dur, 0, 1)
		local e = ease(k)
		-- a step from the ground lifts before it travels; every step stops travelling before it sets down
		local em = ease(math.clamp(if track.isg then (k - 0.2) / 0.6 else k / 0.8, 0, 1))
		x, z = track.isx + (rx - track.isx) * em, track.isz * (1 - em)
		-- (a foot caught high in the air only comes down: no second lift on top of the height it has)
		local up = (h.restep or 0.5) * (leg.lift or 0.8)
		local amp = if track.isg then 1 else math.clamp(1 - track.isy / math.max(1e-3, up), 0, 1)
		hop = track.isy * (1 - e) + up * amp * sin(math.pi * k)
		tilt = (track.isphi or 0) * (1 - e)
		track.lx, track.lz = x, z
		if k >= 1 then
			track.ist, track.on, track.x, track.z = nil, true, rx, 0
		end
	else
		local lm, sl = h.lat_max or 1.2, h.slack or 0.8
		local x0 = rx + (leg.reach or 0)
		local sw = holdSpan(track, sweep)
		local kx, kz = math.clamp(track.x, x0 - sw - sl, x0 + sw + sl), math.clamp(track.z, -lm, lm)
		-- a planted foot shows its world spot while the leg reaches it (else the clamp, where it would slide); one
		-- past the clamp is pinned: it may step as a third foot, never with its partner
		local pinned = kx ~= track.x or kz ~= track.z
		x, z = track.x, math.clamp(track.z, -1.5 * lm, 1.5 * lm)
		if pinned and rig.short(x, rig.F0[2], rig.lean(x, rig.F0[2])) then
			x, z = kx, kz
		end
		if track.so then
			local f = 1 - ease(math.clamp((now - track.so) / dur, 0, 1))
			x += track.sox * f
			hop, tilt = track.soy * f, track.sophi * f
			if f <= 0 then
				track.so = nil
			end
		end
		local reach = if halted then h.turn_reach or 0.5 else math.max(h.turn_reach or 0.5, sl)
		local far = math.max(math.abs(track.x - rx), math.abs(track.z)) > reach
			or halted and rig.short(x, rig.F0[2] + hop, rig.lean(x, rig.F0[2] + hop) + tilt)
		if far and (stepping.n < 2 or pinned) and not stepping[PARTNER[name]] then
			track.on, track.ist, track.isx, track.isz, track.isy, track.isphi, track.hold = false, now, x, z, hop, tilt, nil
			track.lx, track.lz = x, z -- (a trot that takes it back next frame swings from here)
			track.isg, track.so = true, nil
			stepping.n += 1
			stepping[name] = true
		end
	end
	local y = rig.F0[2] + hop
	local phi = rig.lean(x, y) + tilt
	track.cx, track.cz, track.cy, track.cphi = x, z, hop, phi
	return x, y, phi, z
end

-- Root motion this frame in pet space. PetController gives the travel (moved) and its signed part along the
-- facing (advance) but not the side-slip's sign: a follower's root slides toward the side it is turning to,
-- so the slip takes the turn's side and keeps the last side while the yaw rate is small.
local function rootMotion(state, input, piv)
	local look = input.look
	local yaw = if look then atan2(-look.X, -look.Z) else 0
	local dyaw = if state.fpYaw then (yaw - state.fpYaw + math.pi) % tau - math.pi else 0
	state.fpYaw = yaw
	local moved, adv = input.moved or 0, input.advance or input.moved or 0
	local dt = input.dt or 0
	if dt > 0 and math.abs(dyaw) / dt > 0.3 then
		state.fpSide = if dyaw > 0 then -1 else 1
	end
	local slip = sqrt(math.max(0, moved * moved - adv * adv))
	-- The follower's path runs in straight pieces: once the slip is clear (> ~2 degrees), its side is the one that
	-- keeps the heading within 5 degrees of last frame's (a stop turn swings the facing past a straight path, so
	-- there the root slides away from the turn). Where the path bends (neither side keeps it), the root slides
	-- toward the side the facing turns to.
	if look and moved > 1e-4 then
		local a = atan2(slip, adv)
		local hv = state.fpHead
		if hv and slip > 0.035 * moved then
			local dl = math.abs((yaw + a - hv + math.pi) % tau - math.pi)
			local dr = math.abs((yaw - a - hv + math.pi) % tau - math.pi)
			if math.min(dl, dr) < math.min(0.087, 0.5 * math.max(dl, dr)) then
				state.fpSide = if dl < dr then -1 else 1
			end
		end
		state.fpHead = yaw + (if (state.fpSide or 0) < 0 then a else -a)
	end
	local lat = (state.fpSide or 0) * slip
	return { adv = adv, lat = lat, yaw = dyaw, pl = piv and piv[1] or 0, pf = piv and piv[2] or 0 }
end

-- The model pivot of the species' rig template (profile `rig`) in rig coordinates, { lateral, forward }, or false:
-- PetController yaws the follower about it. Cached per rig name.
local pivots = {}
local function rigPivot(p)
	local name = p.rig
	if type(name) ~= "string" then
		return false
	end
	local v = pivots[name]
	if v == nil then
		v = false
		local rig = game:GetService("ReplicatedStorage"):FindFirstChild(name)
		local pp = rig and rig:IsA("Model") and rig.PrimaryPart
		if pp then
			local o = pp.CFrame:PointToObjectSpace(rig:GetPivot().Position)
			v = { o.X, -o.Z }
		end
		pivots[name] = v
	end
	return v
end

-- Swing clock of the anchored layer: the live swing time from the phase rate (smoothed, at most the profile's
-- travel_s swing), so a swing may take at most 1.1 of it in time and a re-step turn_step_s, and the stop's hold.
local function footClock(state, h, travelS, phase, dt, now, hold)
	local duty = h.duty or 0.4
	local tmax = travelS * (1 - duty)
	local dph = if state.fpPh then (phase - state.fpPh) % tau else 0
	state.fpPh = phase
	local live = tmax
	if dt > 0 and dph > 1e-4 and dph < math.pi then
		live = math.min(tmax, (1 - duty) * tau * dt / dph)
	end
	local sw = state.fpSwT or live
	sw += (live - sw) * math.min(1, math.max(0, dt) / 0.1)
	state.fpSwT = sw
	local step = h.turn_step_s or 0.22
	return { now = now or 0, swing = 1.1 * sw, live = sw, step = step, land = 0.5 * step, hold = hold }
end

-- At most v (rig units/s) of sole height change per frame, so no hand-over can pop a foot up or drop it.
local function liftCap(track, yF, y0, dt, v)
	local py = track.py
	if py and dt > 0 and dt < 0.1 then
		yF = math.clamp(yF, py - v * dt, py + v * dt)
	end
	track.py, track.cy = yF, yF - y0
	return yF
end

local function footPlant(p, state, input, add)
	local h = p.foot
	-- Collect the jointed layers so the legs can be composed on top of the final Body.
	local got = {}
	jointedLayers(p, state, input, function(bone, cf)
		got[bone] = (got[bone] or identity) * cf
	end)
	local plant = 1 - math.max(input.load or 0, input.release or 0)
	local w = input.travel * plant
	local phase = state.phase
	local base = got.Body or identity
	local body = CFrame.new(0, w * (-(h.drop or 0) - (h.bob or 0) * cos(phase * 2)), 0) * base
	got.Body = nil
	add("Body", body)
	local counter = body.Rotation:Inverse()
	local origin = Vector3.new(table.unpack(h.body_origin))
	local stride = if p.cycle.stride_studs and input.moved then state.stride else nil
	local anchored = stride ~= nil and h.anchor ~= false
	local tracks = state.fpTrack or {}
	state.fpTrack = tracks
	local mv = rootMotion(state, input, rigPivot(p))
	local stepping = { n = 0 }
	for name, track in tracks do
		if track.ist then
			stepping.n += 1
			stepping[name] = true
		end
	end
	local dt = input.dt or 0
	-- below travel 0.5 the trot keeps the legs until every airborne foot is down (the stop's hold)
	local air = 0
	for _, track in tracks do
		if not track.on then
			air += 1
		end
	end
	local trotOwns = input.travel >= 0.5 or (state.fpTrot == true and air > 0)
	state.fpTrot = trotOwns
	local clk = footClock(state, h, p.cycle.travel_s, phase, dt, input.now, trotOwns and input.travel < 0.5)
	local halted = dt <= 0 or sqrt(mv.adv * mv.adv + mv.lat * mv.lat) / dt < (h.halt_speed or 1)
	local sweep = (stride or (h.speed or 14) * p.cycle.travel_s) * (h.duty or 0.4) / 2
	for _, kind in { "Front", "Hind" } do
		local leg = h[if kind == "Front" then "front" else "hind"]
		for _, side in { "L", "R" } do
			local name = kind .. side
			local tu, tl, tp, roll = 0, 0, 0, 0
			local rig = legRig(leg, side, body, origin, h.roll)
			if anchored then
				local track = tracks[name] or { on = true, x = rig.rest, z = 0 }
				tracks[name] = track
				if track.on then
					carry(track, rig, mv)
				elseif track.ist then
					-- a stand step leaves from a world spot: its start point rides the root motion back
					local hx, hz = track.x, track.z
					track.x, track.z = track.isx, track.isz
					carry(track, rig, mv)
					track.isx, track.isz, track.x, track.z = track.x, track.z, hx, hz
				elseif track.step then
					-- so does a trot re-step's
					local hx, hz = track.x, track.z
					track.x, track.z = track.bx, track.bz
					carry(track, rig, mv)
					track.bx, track.bz, track.x, track.z = track.x, track.z, hx, hz
				elseif track.sc and track.lx then
					-- and a swing that left from a world spot
					local hx, hz = track.x, track.z
					track.x, track.z = track.lx, track.lz or 0
					carry(track, rig, mv)
					track.lx, track.lz, track.x, track.z = track.x, track.z, hx, hz
				end
				if not track.on and track.cx then
					-- last frame's drawn spot of a foot off the ground, in this frame's pet space: a hand-over (the trot
					-- landing a stand step where it is, the stand catching a foot in the air) picks it up there
					local hx, hz = track.x, track.z
					track.x, track.z = track.cx, track.cz or 0
					carry(track, rig, mv)
					track.cx, track.cz, track.x, track.z = track.x, track.z, hx, hz
				end
				local xF, yF, phi, dz
				if trotOwns then
					track.stand = nil
					xF, yF, phi, dz =
						trotPose(rig, leg, CENTRE[name], phase, h, p.cycle.travel_s, stride, track, true, clk)
				else
					xF, yF, phi, dz = standPose(rig, leg, h, track, input.now, stepping, name, halted, sweep)
				end
				local vcap = 1.6 * math.pi * (leg.lift or 0.8) / math.min(clk.live, 2 * clk.step)
				yF = liftCap(track, yF, rig.F0[2], dt, vcap)
				local a, b, c, r = rig.solve(xF, yF, phi, dz)
				-- rest solve without this layer's drop and bob (a slowing pet keeps its feet on the floor)
				local rig0 = if w > 0 then legRig(leg, side, base, origin, h.roll) else rig
				local a0, b0, c0 = rig0.stand(rig0.rest, 0, 0)
				local k = 1 - input.travel
				-- a planted foot holds its world spot while travel, and with it the rest-solve subtraction, changes
				track.kl = if track.on then track.kl or k else nil
				local dk = k - (track.kl or k)
				if dk ~= 0 then
					local ex, ey = 0, 0
					for _ = 1, 2 do
						local fx, fy = rig.drift(a, b, c, a0, b0, c0, k, track.kl)
						ex, ey = fx, fy
						a, b, c, r = rig.solve(xF + ex, yF + ey, phi, dz)
					end
				end
				tu, tl, tp, roll = (a - k * a0) * plant, (b - k * b0) * plant, (c - k * c0) * plant, r * plant
			else
				tracks[name] = nil
				if w > 0.001 then
					local a, b, c, r = rig.solve(trotPose(rig, leg, CENTRE[name], phase, h, p.cycle.travel_s, stride))
					tu, tl, tp, roll = a * w, b * w, c * w, r * w
				end
			end
			local upper, lower, paw = name, kind .. "Lower" .. side, kind .. "Paw" .. side
			add(upper, counter * CFrame.Angles(0, 0, roll) * CFrame.Angles(tu, 0, 0) * (got[upper] or identity))
			add(lower, CFrame.Angles(tl, 0, 0) * (got[lower] or identity))
			add(paw, CFrame.Angles(tp, 0, 0) * (got[paw] or identity))
			got[upper], got[lower], got[paw] = nil, nil, nil
		end
	end
	for bone, cf in got do
		add(bone, cf)
	end
end

local function quadrupedJointed(p, state, input, add)
	if p.cycle.foot_plant and p.foot then
		footPlant(p, state, input, add)
	else
		jointedLayers(p, state, input, add)
	end
end

return quadrupedJointed
