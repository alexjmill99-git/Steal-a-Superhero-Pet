-- BodyPlanPose motion kind 'hollowhoof': function(p, state, input, add). Owner: claude-batch-b06-1210-e01-rig2-1210 (E01);
-- planted-hoof trot by claude-batch-b06-1210-e01-gait-1210.
-- E01 Hollowhoof is a jointed quadruped whose jack-o'-lantern floats as a detached part above an
-- empty collar. Body, head, tail, turns, idle accent and secondary layers come from the shared
-- quadruped_jointed kind (its own leg swing is zeroed in the profile, gait.*_deg = 0); this module
-- adds the lantern's float clock and its own planted-hoof trot.
--
-- p.float = { bone, rise, sway, period_s, travel_rise } (studs and seconds). The lantern bone bobs
-- on its own clock and never drops below its seat, so the gap above the collar cannot close; a
-- trot lifts it a little higher on each stride.
--
-- p.hoof: the travel cycle runs on the shared fixed clock (cycle.travel_s, no speed input), so
-- each hoof sweeps back through its stance at exactly hoof.speed studs/s (E01: 30, the avatar's base
-- walk speed): stride = speed * travel_s, stance = duty of the cycle. Each leg is solved per frame:
-- the hoof sole point (front/hind .F) is placed on its target, the cannon (paw bone) leans by .follow
-- of the hip-to-hoof angle (or, with .extend, pivots to hold the upper pair at that fraction of its
-- length), the hoof rolls on heel then toe (.half), and the shoulder/hip-elbow/stifle-carpus/hock
-- pair is solved as a two-bone chain bending the species' way (bend -1 forearm forward, +1 stifle
-- forward). Swing lifts the hoof (lift) and folds the cannon (tuck_deg) for the high-kneed trot.
-- The upper bones cancel the Body's roll and pitch so the barrel can roll over the planted diagonal
-- without dragging the hooves. Keep the profile's Body and leg springs at 0: a spring would smear
-- the solve back into slip.
-- Diagonal pairs: FrontL+HindR plant around phase pi, FrontR+HindL around 0.
--
-- Anchored hooves (distance clock only, cycle.stride_studs; hoof.anchor = false turns it off). Each hoof keeps
-- one world spot while it is down: every frame its pet-space point undoes the root's advance, side-slip and yaw
-- (rootMotion), so stride changes, speed surges and turns no longer drag it. The lateral part is a hip roll,
-- the forward part feeds the sagittal solve. Two layers share that anchor:
-- * trot (weight travel): the phase lands each hoof (x0 + d) and lifts it at the end of its stance; a hoof
--   pushed past hoof.lat_max across or hoof.slack beyond its sweep steps through the rest of its stance in the
--   air (hoof.restep x lift) instead of skating; swing carries it from where it lifted to the next landing.
-- * stand (weight 1 - travel): a planted hoof holds while the pet pivots, settles or starts; once it is
--   hoof.turn_reach studs from its rest spot it steps back to rest in hoof.turn_step_s, at most two hooves and
--   never both of a pair at once. It adds only the change from the rest solve, so a standing pet is unchanged.

local Core = require(script.Parent.Parent.BodyPlanCore)
local quadrupedJointed = require(script.Parent.quadruped_jointed)
local offset = Core.offset
local tau = Core.tau
local identity = Core.identity

local sin, cos, atan2, sqrt, rad = math.sin, math.cos, math.atan2, math.sqrt, math.rad

local CENTRE = { FrontL = math.pi, HindR = math.pi, FrontR = 0, HindL = 0 }
local PARTNER = { FrontL = "FrontR", FrontR = "FrontL", HindL = "HindR", HindR = "HindL" }

-- Angle of a (fwd, up) vector measured from straight down, positive forward (CFrame.Angles pitch).
local function ang(f, u)
	return atan2(f, -u)
end

-- Per-leg geometry and solver for one frame: the shoulder after the Body's pose, segment lengths, the cannon
-- lean rule and a two-bone solve from a hoof target (x forward, hoof height y, cannon tilt phi, lateral dz).
local function legRig(leg, side, body, bodyOrigin)
	local mx = if side == "L" then 1 else -1
	local S0, E0, C0, F0 = leg.S, leg.E, leg.C, leg.F
	-- Shoulder after the Body bone's pose (Body rotates about its own head), in pet space.
	local sw = bodyOrigin + body:PointToWorldSpace(Vector3.new(S0[1] * mx, S0[2], S0[3]) - bodyOrigin)
	local sf, su = -sw.Z, sw.Y
	local lu = sqrt((E0[3] - S0[3]) ^ 2 + (E0[2] - S0[2]) ^ 2)
	local ll = sqrt((C0[3] - E0[3]) ^ 2 + (C0[2] - E0[2]) ^ 2)
	local lp = sqrt((F0[3] - C0[3]) ^ 2 + (F0[2] - C0[2]) ^ 2)
	local au0 = ang(-(E0[3] - S0[3]), E0[2] - S0[2])
	local al0 = ang(-(C0[3] - E0[3]), C0[2] - E0[2])
	local ap0 = ang(-(F0[3] - C0[3]), F0[2] - C0[2])
	local rig = { mx = mx, F0 = F0, rest = -F0[3], lat0 = F0[1] * mx }
	-- Cannon pitch (from rest) that keeps the upper pair at leg.extend of its length: the cannon
	-- pivots about the planted sole, choosing the carpus/hock position nearest the rest pitch.
	-- Without .extend the cannon leans by .follow of the hip-to-hoof angle instead.
	local chain = (leg.extend or 0.98) * (lu + ll)
	function rig.lean(x, y)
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
		-- A lateral offset rolls the whole leg about the shoulder/hip's forward axis. The hoof sits `a` studs
		-- right of that axis at rest (front hooves stand inward of the shoulder), so the sagittal solve reaches
		-- the depth that, rolled, puts the hoof at (a + dz) across and the same height: no dip into the floor.
		local roll = 0
		if dz ~= 0 then
			local a = (F0[1] - S0[1]) * mx
			local hy = su - yF
			local depth = sqrt(math.max(1e-6, (a + dz) ^ 2 + hy * hy - a * a))
			roll = atan2(a + dz, hy) - atan2(a, depth)
			yF = su - depth
		end
		-- Cannon (paw bone) from the sole point, then the two-bone chain to the carpus/hock.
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
		return tu, tl, phi - tu - tl, roll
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
	-- True when the upper pair cannot reach a sole target (the solve would hang the hoof in the air): past full
	-- reach, or past the rest pose's own reach on a rig that stands at full extension.
	function rig.short(xF, yF, phi)
		local function need(x, y, ph)
			local ap = ap0 + ph
			return sqrt((x - lp * sin(ap) - sf) ^ 2 + (y + lp * cos(ap) - su) ^ 2)
		end
		local rx, ry = -F0[3], F0[2]
		return need(xF, yF, phi) > math.max((lu + ll) * 0.999, need(rx, ry, rig.lean(rx, ry)) + 0.02)
	end
	-- A hoof standing flat at (x, dz) with an optional lift: the cannon leans as in the stance.
	function rig.stand(x, dz, hop)
		local y = F0[2] + hop
		return rig.solve(x, y, rig.lean(x, y), dz)
	end
	return rig
end

-- Undo the root's motion this frame on a planted hoof's pet-space point.
local function carry(track, rig, mv)
	-- turn first, then take off the step: PetController measures advance (and so the slip) along the new facing
	local px, pz = rig.lat0 + track.z, track.x
	local c, sn = cos(mv.yaw), sin(mv.yaw)
	px, pz = px * c + pz * sn - mv.lat, -px * sn + pz * c - mv.adv
	track.x, track.z = pz, px - rig.lat0
end

local function ease(k)
	return (1 - cos(math.pi * k)) / 2
end

-- Planted pose of a hoof whose flat spot is xc: the half-sole lean of its stance.
local function flatPose(rig, leg, xc)
	local F0 = rig.F0
	local tilt = rig.lean(xc, F0[2])
	local hl = leg.half or 0
	local xF = xc - math.sign(tilt) * hl * (1 - cos(tilt))
	local yF = F0[2] + hl * math.abs(sin(tilt))
	return xF, yF, rig.lean(xF, yF)
end

-- A hoof that is down before its stance (or kept down while the stop holds the trot) plants at track.x and eases
-- its offsets from the flat pose out in half turn_step_s, then waits for its stance.
local function startWait(track, now, ox, oy, ophi)
	track.early = true
	track.wt, track.wox, track.woy, track.wophi = now, ox, oy, ophi
end

-- Trot pose of one leg. With `track` (anchored) the stance holds the world spot; `own` lets this layer change the
-- leg's state (landing, re-step, lift-off), otherwise it only reads it. clk (anchored only, footClock): now, swing
-- (time budget of a whole swing), step (of a re-step), hold (the stop holds the trot: no new lift-off).
local function trotPose(rig, leg, centre, phase, h, travelS, stride, track, own, clk)
	local duty = h.duty or 0.4
	-- On BodyPlanPose's distance clock (cycle.stride_studs) the stance spans its share of the live stride,
	-- so the hoof holds still at any speed; on the time clock it assumes h.speed.
	local d = if stride then stride * duty / 2 else (h.speed or 14) * travelS * duty / 2
	local F0 = rig.F0
	local x0 = rig.rest + (leg.reach or 0)
	local lean = rig.lean
	local u = ((phase - centre + math.pi) % tau) / tau - 0.5 -- 0 at mid-stance
	local xF, yF, phi
	local dz = 0 -- hoof lateral offset from the leg's own plane (studs, pet right +)
	local lm, sl = h.lat_max or 1.2, h.slack or 0.8
	if math.abs(u) <= duty / 2 then
		-- The hoof rolls on its heel while the cannon leans forward and on its toe after
		-- (.half = half the sole length), so the edge on the ground stays put.
		local s = u / duty + 0.5
		local xc = x0 + d - 2 * d * s
		local hop = 0
		if track then
			track.sw, track.early = nil, nil
			-- (a swing is cut short when more than 1.5 frames of its progress were left)
			local short = (track.sp or 1) + 1.5 * (track.sinc or 0) < 1
			track.sp, track.sinc = nil, nil
			if own and (track.ist or not track.on and not track.step and short) then
				-- a stand step still in the air when the trot takes over, or a swing its phase cut short, lands where
				-- it is: planted there, its height eased out in half turn_step_s
				local x = track.lx or xc
				local _, by = flatPose(rig, leg, x)
				track.ist, track.on, track.x, track.z = nil, true, x, track.cz or 0
				startWait(track, clk.now, 0, F0[2] + (track.cy or 0) - by, 0)
				track.early = nil
			end
			if track.step then
				-- Re-step: the hoof could not hold its spot, so it finishes the stance in the air at the
				-- spot where the stance would have ended (and never slower than turn_step_s).
				local k = math.clamp((s - track.bs) / math.max(1e-3, 1 - track.bs), 0, 1)
				if clk and track.bt then
					k = math.max(k, math.clamp((clk.now - track.bt) / clk.step, 0, 1))
				end
				local e2 = ease(k)
				xc, dz = track.bx + (x0 - d - track.bx) * e2, track.bz * (1 - e2)
				-- a re-step that starts late in the stance lifts lower, so it never pops up in a frame or two
				local amp = math.min(1, (1 - track.bs) / 0.5)
				hop = (track.by or 0) * (1 - e2) + (h.restep or 0.5) * (leg.lift or 0.8) * amp * sin(math.pi * k)
				if own then
					track.lx, track.lz = xc, dz
					if k >= 1 then
						-- down before its stance ended: it holds this spot for the rest of the stance
						track.step, track.on, track.x, track.z = nil, true, xc, dz
					end
				end
			elseif track.on then
				local x, z = math.clamp(track.x, x0 - d - sl, x0 + d + sl), math.clamp(track.z, -lm, lm)
				if own and (x ~= track.x or z ~= track.z) then
					track.on, track.ist, track.wt = false, nil, nil
					track.step, track.bs, track.bx, track.bz, track.by, track.bt = true, s, x, z, 0, clk.now
					track.lx, track.lz = x, z
				end
				xc, dz = x, z
			elseif own then
				track.on, track.x, track.z, track.ist = true, xc, 0, nil
			end
		end
		local tilt = lean(xc, F0[2])
		local hl = leg.half or 0
		xF = xc - math.sign(tilt) * hl * (1 - cos(tilt))
		yF = F0[2] + hl * math.abs(sin(tilt)) + hop
		phi = lean(xF, yF)
		if track and track.wt then
			-- a hoof that landed early or cut its swing short eases its height out in place
			local f = 1 - ease(math.clamp((clk.now - track.wt) / clk.land, 0, 1))
			xF, yF, phi = xF + track.wox * f, yF + track.woy * f, phi + track.wophi * f
			if f <= 0 and own then
				track.wt = nil
			end
		end
		if track and own then
			-- roll offset of a planted hoof from its flat spot, eased out in place if the pet stops now
			track.ro = if track.on then { xF - xc, yF - F0[2], phi - tilt } else nil
		end
	else
		local q = ((u - duty / 2) % 1) / (1 - duty)
		local x1 = x0 - d
		local amp, ly, waiting = 1, 0, false
		if track then
			if own then
				local inRange = track.on
					and math.abs(track.z) <= lm
					and track.x >= x0 - d - sl
					and track.x <= x0 + d + sl
					and not rig.short(track.x, rig.F0[2], rig.lean(track.x, rig.F0[2]))
				if track.early and not inRange then
					-- left behind while it waited: it swings now
					track.early, track.sw = nil, nil
				end
				-- latch where the hoof leaves the ground (end of a stance, a re-step or the stand)
				if not track.sw then
					track.sw = true
					if inRange and (q > 0.5 or clk.hold) then
						-- planted late in its swing phase (a start) or while the stop holds the trot: it waits
						startWait(track, clk.now, 0, 0, 0)
					else
						if track.on then
							-- (held within the clamp the stance and the stand show it at)
							track.lx, track.lz, track.ly =
								math.clamp(track.x, x0 - d - sl, x0 + d + sl), math.clamp(track.z, -lm, lm), 0
						else
							-- from the air (a stand step): from the height it has now
							local hl = leg.half or 0
							track.ly = (track.cy or 0) - hl * math.abs(sin(lean(track.lx or x1, F0[2])))
						end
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
			end
		end
		if waiting then
			local bx, by, bphi = flatPose(rig, leg, track.x)
			local f = 1 - ease(math.clamp((clk.now - track.wt) / clk.land, 0, 1))
			xF, yF, phi, dz = bx + track.wox * f, by + track.woy * f, bphi + track.wophi * f, track.z
			track.ro = { xF - track.x, yF - F0[2], phi - lean(track.x, F0[2]) }
		else
			local e = ease(q)
			local arc = sin(math.pi * q) * amp
			if track then
				dz = (track.lz or 0) * (1 - e)
			end
			xF = x1 + (x0 + d - x1) * e
			local lift0, land = lean(x1, F0[2]), lean(x0 + d, F0[2])
			local hl = leg.half or 0
			yF = F0[2] + (leg.lift or 0.8) * arc + hl * ((1 - e) * math.abs(sin(lift0)) + e * math.abs(sin(land)))
			yF += ly * (1 - e)
			phi = lift0 + (land - lift0) * e + rad(leg.tuck_deg or 0) * arc
			if track and own and q >= 1 then
				-- down before the phase reached its stance (a slowing pet): it plants here and waits for it
				track.on, track.x, track.z = true, x0 + d, 0
				local bx, by, bphi = flatPose(rig, leg, x0 + d)
				startWait(track, clk.now, xF - bx, yF - by, phi - bphi)
			end
		end
	end
	if track and own then
		-- where the hoof is now, so the stand can take a lifted hoof over without a jump
		track.cx, track.cz, track.cy = xF, dz, yF - F0[2]
	end
	return xF, yF, phi, dz
end

-- Standing target of one leg: a planted hoof holds its world spot while the pet pivots, settles or starts; once
-- it is turn_reach studs from its rest spot it steps back there (at most two hooves, never both of a pair).
-- Stop (stop-step fix, b06-1210): a hoof caught in the air lands at rest and counts as stepping; a planted hoof
-- keeps its spot (the trot's clamp range, so the hand-over cannot pop) and eases its heel/toe roll flat in place;
-- while the root still moves faster than halt_speed (studs/s, 1) it steps only past slack, after the halt at
-- turn_reach or once its leg cannot reach it flat. A step leaves from its world spot and lifts before it travels
-- (no lateral motion in its first and last fifth).
-- Start and stop (start/stop fix, b06-1210, as in quadruped_jointed): a swing lifts from where the hoof is and runs
-- the rest of its phase as one whole arc (a swing that starts late lifts lower); a planted hoof whose phase is past
-- mid-swing when the trot takes over waits for its stance; a stand step still in the air finishes as a re-step.
-- Every swing and re-step also runs on time (at most 1.1 swings at the live phase rate, or turn_step_s), so a
-- slowing pet cannot hang a hoof: one that is down before its stance plants there and waits. Below travel 0.5 the
-- trot keeps the legs until every airborne hoof is down and lifts no planted hoof, so the stand takes over with all
-- four on the floor. The hoof height changes at most 1.6 swing-peak speeds per frame. The root's side-slip takes
-- the side that keeps its travel heading continuous when the slip is clear (a stop turn swings the facing past a
-- straight path, so the root slides away from that turn).
local function standPose(rig, leg, h, track, now, stepping, name, halted, sweep)
	local rx = rig.rest
	local x, z, hop, tilt = rx, 0, 0, 0
	local dur = h.turn_step_s or 0.22
	if not track.stand then
		track.stand = true
		track.so, track.sw, track.early = nil, nil, nil
		if track.on and track.ro then
			track.so, track.sox, track.soy, track.sophi = now, track.ro[1], track.ro[2], track.ro[3]
		end
		track.ro = nil
	end
	if not track.on and not track.ist then
		-- Lifted by the trot (swing or re-step) when the stand took over: carry it from where it is to rest.
		track.ist, track.step = now, nil
		track.isx, track.isz, track.isy = track.cx or track.lx or rx, track.cz or track.lz or 0, track.cy or 0
		track.isphi, track.isg = 0, track.isy < 0.05
		if not stepping[name] then
			stepping.n += 1
			stepping[name] = true
		end
	end
	if track.ist then
		local k = math.clamp((now - track.ist) / dur, 0, 1)
		local e = (1 - cos(math.pi * k)) / 2
		-- a step from the ground lifts before it travels; every step stops travelling before it sets down
		local em = (1 - cos(math.pi * math.clamp(if track.isg then (k - 0.2) / 0.6 else k / 0.8, 0, 1))) / 2
		x, z = track.isx + (rx - track.isx) * em, track.isz * (1 - em)
		-- (a hoof caught high in the air only comes down: no second lift on top of the height it has)
		local up = (h.restep or 0.5) * (leg.lift or 0.8)
		local amp = if track.isg then 1 else math.clamp(1 - track.isy / math.max(1e-3, up), 0, 1)
		hop = track.isy * (1 - e) + up * amp * sin(math.pi * k)
		tilt = (track.isphi or 0) * (1 - e)
		track.lx, track.lz = x, z
		if k >= 1 then
			track.ist, track.on, track.x, track.z = nil, true, rx, 0
		end
	else
		-- (bounded for the solve at the trot's own range while a hoof waits for its partner to finish stepping)
		local lm, sl = h.lat_max or 1.2, h.slack or 0.8
		local x0 = rx + (leg.reach or 0)
		x, z = math.clamp(track.x, x0 - sweep - sl, x0 + sweep + sl), math.clamp(track.z, -lm, lm)
		-- a foot pinned at the clamp (it would slide) may step as a third foot, never with its partner
		local pinned = x ~= track.x or z ~= track.z
		if track.so then
			local f = 1 - (1 - cos(math.pi * math.clamp((now - track.so) / dur, 0, 1))) / 2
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
			track.on, track.ist, track.isx, track.isz, track.isy, track.isphi = false, now, x, z, hop, tilt
			track.isg, track.so = true, nil
			stepping.n += 1
			stepping[name] = true
		end
	end
	local y = rig.F0[2] + hop
	track.cx, track.cz, track.cy = x, z, hop
	return x, y, rig.lean(x, y) + tilt, z
end

-- Root motion this frame in pet space for the anchored hooves. PetController gives the travel (moved) and its
-- signed part along the facing (advance) but not the side-slip's sign: a follower's root slides toward the side it
-- is turning to (E01 private Play, 194 of 194 frames with slip > 3 studs/s), so the slip takes the turn's side and
-- keeps the last side while the yaw rate is small.
local function rootMotion(state, input)
	local look = input.look
	local yaw = if look then atan2(-look.X, -look.Z) else 0
	local dyaw = if state.hhYaw then (yaw - state.hhYaw + math.pi) % tau - math.pi else 0
	state.hhYaw = yaw
	local moved, adv = input.moved or 0, input.advance or input.moved or 0
	local dt = input.dt or 0
	if dt > 0 and math.abs(dyaw) / dt > 0.3 then
		state.hhSide = if dyaw > 0 then -1 else 1
	end
	local slip = sqrt(math.max(0, moved * moved - adv * adv))
	-- The travel heading turns smoothly: once the slip is clear (> ~2 degrees), its side is the one that keeps
	-- the heading nearest last frame's. A stop turn swings the facing past a straight path, so there the root
	-- slides away from the turn (E01 stop, b06-1210: heading held 160 deg while the facing turned to 179).
	if look and moved > 1e-4 then
		local a = atan2(slip, adv)
		local hv = state.hhHead
		if hv and slip > 0.035 * moved then
			local dl = math.abs((yaw + a - hv + math.pi) % tau - math.pi)
			local dr = math.abs((yaw - a - hv + math.pi) % tau - math.pi)
			if math.min(dl, dr) < 0.5 * math.max(dl, dr) then
				state.hhSide = if dl < dr then -1 else 1
			end
		end
		state.hhHead = yaw + (if (state.hhSide or 0) < 0 then a else -a)
	end
	local lat = (state.hhSide or 0) * slip
	return { adv = adv, lat = lat, yaw = dyaw }
end

-- Swing clock of the anchored hooves: the live swing time from the phase rate (smoothed, at most the profile's
-- travel_s swing), so a swing may take at most 1.1 of it in time and a re-step turn_step_s, and the stop's hold.
local function footClock(state, h, travelS, phase, dt, now, hold)
	local duty = h.duty or 0.4
	local tmax = travelS * (1 - duty)
	local dph = if state.hhPh then (phase - state.hhPh) % tau else 0
	state.hhPh = phase
	local live = tmax
	if dt > 0 and dph > 1e-4 and dph < math.pi then
		live = math.min(tmax, (1 - duty) * tau * dt / dph)
	end
	local sw = state.hhSwT or live
	sw += (live - sw) * math.min(1, math.max(0, dt) / 0.1)
	state.hhSwT = sw
	local step = h.turn_step_s or 0.22
	return { now = now or 0, swing = 1.1 * sw, live = sw, step = step, land = 0.5 * step, hold = hold }
end

-- At most v (rig units/s) of hoof height change per frame, so no hand-over can pop a hoof up or drop it.
local function liftCap(track, yF, y0, dt, v)
	local py = track.py
	if py and dt > 0 and dt < 0.1 then
		yF = math.clamp(yF, py - v * dt, py + v * dt)
	end
	track.py, track.cy = yF, yF - y0
	return yF
end

local function hollowhoof(p, state, input, add)
	local h = p.hoof
	if not h then
		quadrupedJointed(p, state, input, add)
	else
		-- Collect the shared kind's layers so the legs can be composed on top of the final Body.
		local got = {}
		quadrupedJointed(p, state, input, function(bone, cf)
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
		local tracks = state.hhTrack or {}
		state.hhTrack = tracks
		local mv = rootMotion(state, input)
		local stepping = { n = 0 }
		for name, track in tracks do
			if track.ist then
				stepping.n += 1
				stepping[name] = true
			end
		end
		-- One hoof target per leg from its owner (trot while travel >= 0.5, else stand); the standing pose is the
		-- bind pose, so the rest solve's own offset fades in with travel and a standing pet is unchanged.
		local dt = input.dt or 0
		-- below travel 0.5 the trot keeps the legs until every airborne hoof is down (the stop's hold)
		local air = 0
		for _, track in tracks do
			if not track.on then
				air += 1
			end
		end
		local trotOwns = input.travel >= 0.5 or (state.hhTrot == true and air > 0)
		state.hhTrot = trotOwns
		local clk = footClock(state, h, p.cycle.travel_s, phase, dt, input.now, trotOwns and input.travel < 0.5)
		local halted = dt <= 0 or sqrt(mv.adv * mv.adv + mv.lat * mv.lat) / dt < (h.halt_speed or 1)
		local sweep = (stride or (h.speed or 14) * p.cycle.travel_s) * (h.duty or 0.4) / 2
		for _, kind in { "Front", "Hind" } do
			local leg = h[if kind == "Front" then "front" else "hind"]
			for _, side in { "L", "R" } do
				local name = kind .. side
				local tu, tl, tp, roll = 0, 0, 0, 0
				local rig = legRig(leg, side, body, origin)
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
					-- rest solve without this layer's drop and bob (a slowing pet keeps its hooves on the floor)
					local rig0 = if w > 0 then legRig(leg, side, base, origin) else rig
					local a0, b0, c0 = rig0.stand(rig0.rest, 0, 0)
					local k = 1 - input.travel
					-- a planted hoof holds its world spot while travel, and with it the rest-solve subtraction, changes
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
						local a, b, c, r =
							rig.solve(trotPose(rig, leg, CENTRE[name], phase, h, p.cycle.travel_s, stride))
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
	local float = p.float
	if not float then
		return
	end
	local plant = 1 - math.max(input.load or 0, input.release or 0)
	local f = input.travel
	local t = input.now * tau / (float.period_s or 2.6)
	local rise = (float.rise or 0.2) * (0.5 + 0.5 * math.sin(t))
		+ (float.travel_rise or 0) * f * (0.5 + 0.5 * math.cos(state.phase * 2))
	add(float.bone or "Head", offset({ (float.sway or 0) * math.sin(t * 0.5), rise * plant, 0 }))
end

return hollowhoof
