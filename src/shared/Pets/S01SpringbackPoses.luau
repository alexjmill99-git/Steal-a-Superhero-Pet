-- S01 Springback cast performances for the reworked kit (pet ability overhaul, Phase 4 batch 1).
-- Kit: src/shared/Pets/AbilityKits/S01.luau. Kit7Poses' springback() asks For(move) first and falls back to its
-- legacy spring.* performances, so the un-migrated path (AbilityOverhaul off) is untouched. A performance is used
-- only for a cast the S01 client module registered (AbilitySpecies/S01 calls Register at CastAccepted).
-- Conventions are Kit7Poses': degrees in the follower pivot frame (facing -Z; +X pitches the front up and swings a
-- leg forward, +Y yaws left, +Z rolls the top left), translations in studs. t is seconds after release (negative
-- during the wind-up); wind runs 0..1 over the wind-up. Each returns its length after release.
-- Joints chosen from the pangolin's anatomy and its kinetic spring: the tail stores and fires every release (it
-- cocks, coils and jabs; it is the cable of F and the hammer of R), the armoured body curls into the ball of E and Q,
-- and the forelimbs and hind limbs brace each recoil.

local Poses = {}

local sin, max, clamp = math.sin, math.max, math.clamp

local function smooth(x)
	local t = clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rises over [a, a+r], holds, falls over [b, b+f].
local function window(t, a, r, b, f)
	return smooth((t - a) / r) * (1 - smooth((t - b) / f))
end

local function add(p, bone, x, y, z, tx, ty, tz, w)
	w = w or 1
	local v = p[bone]
	v[1] += (x or 0) * w
	v[2] += (y or 0) * w
	v[3] += (z or 0) * w
	v[4] += (tx or 0) * w
	v[5] += (ty or 0) * w
	v[6] += (tz or 0) * w
end

-- tail(p, base, arc, tip, yaw, w): pitch of each tail segment (+ lifts it over the back) and a yaw for the whole tail.
local function tail(p, base, arc, tip, yaw, w)
	add(p, "TailBase", base, yaw or 0, 0, 0, 0, 0, w)
	add(p, "TailArc", arc, (yaw or 0) * 0.6, 0, 0, 0, 0, w)
	add(p, "TailTip", tip, (yaw or 0) * 0.4, 0, 0, 0, 0, w)
end

local function legs(p, front, hind, w)
	add(p, "FrontL", front, 0, 0, 0, 0, 0, w)
	add(p, "FrontR", front, 0, 0, 0, 0, 0, w)
	add(p, "HindL", hind, 0, 0, 0, 0, 0, w)
	add(p, "HindR", hind, 0, 0, 0, 0, 0, w)
end

-- The armoured ball: head tucked under, tail wrapped over it, every limb folded in, body lowered.
local function ball(p, w)
	add(p, "Head", -58, 0, 0, 0, 0, 0, w)
	add(p, "Body", -16, 0, 0, 0, -0.55, 0, w)
	tail(p, -40, -58, -66, 0, w)
	legs(p, -48, 46, w)
end

local perf = {}

-- M1 beats 1 and 2: the tail cocks high over the back and to one side, then stabs forward over the head on that side
-- (the coiled cone leaves the tail tip); the body rolls into the jab and the far forelimb braces.
local function jab(p, t, wind, side)
	local cock = if t < 0 then wind else max(0, 1 - t / 0.05)
	tail(p, 26, 30, 24, 28 * side, cock)
	add(p, "Body", 4, 10 * side, 8 * side, 0, 0, 0.12, cock)
	add(p, "Head", 6, -8 * side, 0, 0, 0, 0, cock)
	local stab = window(t, 0, 0.04, 0.12, 0.16)
	tail(p, -34, -20, 46, -22 * side, stab)
	add(p, "Body", -6, -14 * side, -10 * side, 0, 0, -0.3, stab)
	add(p, "Head", -10, 12 * side, 0, 0, 0, 0, stab)
	add(p, if side > 0 then "FrontR" else "FrontL", 18, 0, 0, 0, 0, 0, stab)
	add(p, if side > 0 then "FrontL" else "FrontR", -10, 0, 0, 0, 0, 0, stab)
	return 0.45
end
perf.JabL = function(p, t, wind)
	return jab(p, t, wind, 1)
end
perf.JabR = function(p, t, wind)
	return jab(p, t, wind, -1)
end

-- M1 finisher: crouches and winds the tail into a tight coil over its back, then uncoils it straight forward over the
-- head in one shot while the body lunges after it; the forelimbs slap down on the recoil.
perf.Uncoil = function(p, t, wind, now)
	local coil = if t < 0 then wind else max(0, 1 - t / 0.05)
	tail(p, 34, 46, 54, 0, coil)
	add(p, "Body", -8, 0, 1.2 * sin(now * 50) * coil, 0, -0.25, 0.35, coil)
	add(p, "Head", -8, 0, 0, 0, 0, 0, coil)
	legs(p, -14, 16, coil)
	local shot = window(t, 0, 0.035, 0.18, 0.25)
	tail(p, -52, 10, 22, 0, shot)
	add(p, "Body", -10, 0, 0, 0, 0.1, -0.7, shot)
	add(p, "Head", -16, 0, 0, 0, 0, 0, shot)
	legs(p, 22, -18, shot)
	local slap = window(t, 0.2, 0.05, 0.3, 0.22)
	legs(p, -10, 6, slap)
	add(p, "Body", 4, 0, 0, 0, -0.12, 0, slap)
	return 0.7
end

-- E Pressure wave: braces low and tucks its head, then curls into the armoured ball for the last 0.4 s of the wind-up
-- and spins forward through the roll (the server dash moves it); at release it bursts half open on the lane, rocks
-- back on its haunches and shakes the plates out.
perf.Roll = function(p, t, wind, now)
	local brace = if t < 0 then smooth(wind / 0.45) else max(0, 1 - t / 0.08)
	add(p, "Body", -6, 0, 0, 0, -0.2, 0, brace)
	add(p, "Head", -22, 0, 0, 0, 0, 0, brace)
	legs(p, -12, 14, brace)
	local curl = if t < 0 then smooth((wind - 0.4) / 0.15) else 1 - smooth((t - 0.04) / 0.18)
	ball(p, curl)
	local spin = if t < 0 then smooth((wind - 0.45) / 0.55) else 1 + 0.25 * smooth(t / 0.2)
	add(p, "Body", -560 * spin, 0, 0, 0, 0, 0, curl)
	local burst = window(t, 0.04, 0.06, 0.45, 0.4)
	add(p, "Body", 16, 0, 0, 0, 0.25, 0.2, burst)
	add(p, "Head", 18, 0, 0, 0, 0, 0, burst)
	tail(p, 20, 18, 26, 0, burst)
	legs(p, 24, -10, burst)
	add(p, "Body", 0, 0, 4 * sin(now * 44) * window(t, 0.25, 0.04, 0.6, 0.2), 0, 0, 0)
	return 1.4
end

-- F Ratchet return: draws the tail back low along the floor, then fires it straight out over the head (the cable leaves
-- the tail tip) and holds it out; on the bite it digs in its hind feet and hauls back in three ratchet clicks.
perf.Ratchet = function(p, t, wind)
	local draw = if t < 0 then wind else max(0, 1 - t / 0.05)
	tail(p, -10, -24, -30, 0, draw)
	add(p, "Body", 6, 0, 0, 0, 0, 0.25, draw)
	legs(p, 10, -6, draw)
	local fire = window(t, 0, 0.04, 0.28, 0.08)
	tail(p, -48, 24, 30, 0, fire)
	add(p, "Head", -12, 0, 0, 0, 0, 0, fire)
	add(p, "Body", -6, 0, 0, 0, 0, -0.3, fire)
	local haul = window(t, 0.32, 0.05, 0.62, 0.3)
	add(p, "Body", 12, 0, 0, 0, 0.05, 0.45, haul)
	legs(p, 18, -24, haul)
	tail(p, -30, 8, 12, 0, haul)
	for _, at in { 0.36, 0.46, 0.56 } do
		local click = window(t, at, 0.02, at + 0.04, 0.04)
		add(p, "Body", 4, 0, 0, 0, 0, 0.15, click)
		add(p, "TailArc", 14, 0, 0, 0, 0, 0, click)
	end
	return 1.05
end

-- R Double wind: rears onto its hind legs with the tail swung high over its back, then slams the tail into the floor
-- behind it and thumps down on its forelimbs (the two spring columns punch up beside it); it rocks left then right as
-- the columns whip out.
perf.Slam = function(p, t, wind)
	local rear = if t < 0 then wind else max(0, 1 - t / 0.05)
	add(p, "Body", 22, 0, 0, 0, 0.45, 0.2, rear)
	add(p, "Head", 14, 0, 0, 0, 0, 0, rear)
	legs(p, 30, -8, rear)
	tail(p, 40, 34, 26, 0, rear)
	local slam = window(t, 0, 0.04, 0.16, 0.3)
	tail(p, -46, -34, -18, 0, slam)
	add(p, "Body", -12, 0, 0, 0, -0.3, -0.15, slam)
	add(p, "Head", -16, 0, 0, 0, 0, 0, slam)
	legs(p, -18, 10, slam)
	local rock = window(t, 0.12, 0.08, 0.5, 0.3)
	local side = sin(clamp((t - 0.12) / 0.4, 0, 1) * math.pi * 2)
	add(p, "Body", 0, 10 * side, 12 * side, 0, 0, 0, rock)
	add(p, "Head", 0, -14 * side, 0, 0, 0, 0, rock)
	return 1.3
end

-- Q Unstrung: coils into the ball for the whole second of the wind-up, trembling harder as the floor cracks; fires
-- itself (the server leap) spinning; lands on the first crater half open, looks after its cannonball as it ricochets
-- to the second and third craters, then rears up and flings its tail high as the released spring whips out.
perf.Unstrung = function(p, t, wind, now)
	local coil = if t < 0 then smooth(wind / 0.3) else 1 - smooth((t - 0.42) / 0.12)
	ball(p, coil)
	local tremble = (if t < 0 then wind * wind else 0) * coil
	add(p, "Body", 0, 0, 5 * sin(now * 53) * tremble, 0, 0.3 * sin(now * 37) * tremble * 0.5, 0)
	local spin = if t < 0 then 0 else smooth(t / 0.42)
	add(p, "Body", -720 * spin, 0, 0, 0, 0, 0, coil)
	local land = window(t, 0.42, 0.05, 0.62, 0.2)
	add(p, "Body", -8, 0, 0, 0, -0.25, 0, land)
	legs(p, -16, 14, land)
	local watch = window(t, 0.5, 0.12, 1.0, 0.25)
	add(p, "Head", 14, 0, 0, 0, 0, 0, watch)
	add(p, "Body", 6, 0, 0, 0, 0, 0, watch)
	for _, at in { 0.74, 1.06 } do
		local flinch = window(t, at, 0.03, at + 0.08, 0.12)
		add(p, "Body", 6, 0, 0, 0, 0.1, 0.15, flinch)
		add(p, "Head", 10, 0, 0, 0, 0, 0, flinch)
	end
	local fling = window(t, 1.08, 0.08, 1.6, 0.4)
	add(p, "Body", 24, 0, 0, 0, 0.5, 0.15, fling)
	add(p, "Head", 20, 0, 0, 0, 0, 0, fling)
	tail(p, 52, 30, 34, 0, fling)
	legs(p, 30, -10, fling)
	return 2.4
end

local registered = {} -- [start (server time)] = { fn, expires }

-- Re-pose cost (the S13 convention the gate reads through AbilitySpecies/S01.Stats): time spent composing S01's
-- performances, per pet per frame.
local Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
Poses.Stats = Stats

local function timed(fn)
	return function(p, t, wind, now)
		local c0 = os.clock()
		local length = fn(p, t, wind, now)
		local us = (os.clock() - c0) * 1e6
		Stats.poseMicros += us
		Stats.poseFrames += 1
		if us > Stats.poseMaxMicros then
			Stats.poseMaxMicros = us
		end
		return length
	end
end
for name, fn in perf do
	perf[name] = timed(fn)
end

-- Which performance a slot and beat use.
local BY_SLOT = { E = perf.Roll, F = perf.Ratchet, R = perf.Slam, Q = perf.Unstrung }
local BEATS = { perf.JabL, perf.JabR, perf.Uncoil }

-- Called by the client module at CastAccepted for a migrated S01 cast. start is abilityKit.windupAt
-- (= CastAccepted.acceptedAt), the same value PetController.Pose stores as phase.start.
function Poses.Register(start, slot, beat)
	if type(start) ~= "number" then
		return
	end
	local fn = if slot == "M1" then BEATS[clamp(beat or 1, 1, #BEATS)] else BY_SLOT[slot]
	if fn then
		registered[start] = { fn = fn, expires = start + 8 }
	end
	for key, entry in registered do
		if entry.expires < start then
			registered[key] = nil
		end
	end
end

-- Kit7Poses: `local fn = S01Poses.For(move) or spring[move.action]`.
function Poses.For(move)
	local entry = move and registered[move.start]
	return entry and entry.fn or nil
end

Poses.Performances = perf -- Studio review

return Poses
