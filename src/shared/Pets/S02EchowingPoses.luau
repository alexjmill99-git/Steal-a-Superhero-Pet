-- S02 Echowing cast performances for the reworked kit (pet ability overhaul, Phase 2 pilot).
-- Kit: src/shared/Pets/AbilityKits/S02.luau. Kit7Poses' echowing() asks For(move) first and falls back to its
-- legacy bat.* performances, so the un-migrated path (AbilityOverhaul off) is untouched. A performance is used
-- only for a cast the S02 client module registered (S02Cast calls Register at CastAccepted).
-- Conventions are Kit7Poses': degrees in the follower pivot frame (facing -Z; +X pitches the front up, +Y yaws
-- left, +Z rolls the top left), translations in studs; Wing/Wrist/Ear L sit at rig -X. t is seconds after
-- release (negative during the wind-up); wind runs 0..1 over the wind-up. Each returns its length after release.
-- Joints chosen from the bat's anatomy: the wings carry every sonic release (crescents leave the wing tips, the
-- clap closes them), the head and ears aim the scream, and the body pitches and rolls to brace the recoil.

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

-- side "L" or "R": lift raises the wing (roll), sweep swings it forward (yaw), fold closes the wrist.
local function wing(p, side, lift, sweep, fold, w)
	local s = if side == "L" then -1 else 1
	add(p, "Wing" .. side, 0, -s * sweep, s * lift, 0, 0, 0, w)
	add(p, "Wrist" .. side, 0, -s * fold, -s * lift * 0.22, 0, 0, 0, w)
end

local function wings(p, lift, sweep, fold, w)
	wing(p, "L", lift, sweep, fold, w)
	wing(p, "R", lift, sweep, fold, w)
end

local function ears(p, back, w)
	add(p, "EarL", back, 0, 0, 0, 0, 0, w)
	add(p, "EarR", back, 0, 0, 0, 0, 0, w)
end

local perf = {}

-- M1 beat 1: the left wing cocks high and back, then cuts forward across the body; the body rolls into it.
perf.Sweep1 = function(p, t, wind)
	local cock = if t < 0 then wind else max(0, 1 - t / 0.06)
	wing(p, "L", 34, -30, 14, cock)
	add(p, "Body", 0, -12, -10, 0, 0, 0, cock)
	add(p, "Head", 6, -10, 0, 0, 0, 0, cock)
	local cut = window(t, 0, 0.04, 0.12, 0.16)
	wing(p, "L", -16, 58, -10, cut)
	wing(p, "R", 10, -8, 12, cut)
	add(p, "Body", -6, 16, 14, 0, 0, -0.15, cut)
	add(p, "Head", -6, 14, 0, 0, 0, 0, cut)
	ears(p, 14, cut)
	return 0.45
end

-- M1 beat 2: the mirror cut with the right wing, reaching wider (the 140° fan) with a lean.
perf.Sweep2 = function(p, t, wind)
	local cock = if t < 0 then wind else max(0, 1 - t / 0.06)
	wing(p, "R", 36, -34, 14, cock)
	add(p, "Body", 0, 14, 12, 0, 0, 0, cock)
	add(p, "Head", 6, 10, 0, 0, 0, 0, cock)
	local cut = window(t, 0, 0.04, 0.12, 0.16)
	wing(p, "R", -18, 64, -10, cut)
	wing(p, "L", 10, -8, 12, cut)
	add(p, "Body", -8, -18, -16, 0, 0, -0.2, cut)
	add(p, "Head", -6, -14, 0, 0, 0, 0, cut)
	ears(p, 14, cut)
	return 0.45
end

-- M1 finisher: both wings fling up and back, the chest opens, then the wings clap shut in front of the
-- mouth and the whole body snaps forward behind the ring cone.
perf.Clap = function(p, t, wind)
	local open = if t < 0 then wind else max(0, 1 - t / 0.05)
	wings(p, 48, -36, -18, open)
	add(p, "Body", 14, 0, 0, 0, 0.35, 0.2, open)
	add(p, "Head", 16, 0, 0, 0, 0, 0, open)
	ears(p, -12, open)
	local clap = window(t, 0, 0.035, 0.16, 0.24)
	wings(p, -4, 70, 26, clap)
	add(p, "Body", -20, 0, 0, 0, -0.1, -0.45, clap)
	add(p, "Head", -18, 0, 0, 0, 0, -0.1, clap)
	ears(p, 36, clap)
	return 0.62
end

-- E Resonant burst: climbs with big downstrokes, then hangs at the top inhaling: wings flung wide and
-- high, head thrown back, ears pinned, chest swelling (Body rises and pitches up) in three pulses that
-- match the three charge tiers. At release it folds and plunges head-first, screaming straight down;
-- at contact the wings snap open over the burst and it recovers.
perf.Burst = function(p, t, wind, now)
	if t < 0 then
		local climb = window(wind, 0, 0.1, 0.25, 0.12)
		local beat = sin(now * 26)
		wings(p, 30 * beat, 8, 18 * max(0, -beat), climb)
		local hang = smooth((wind - 0.18) / 0.2)
		local pulse = 0.5 + 0.5 * sin(math.min(1, wind) * math.pi * 6 - math.pi / 2) -- three swells
		wings(p, 52, -14, -20, hang)
		add(p, "Body", 22 + 6 * pulse, 0, 0, 0, 0.25 + 0.2 * pulse, 0.25, hang)
		add(p, "Head", 34 + 4 * pulse, 0, 0, 0, 0, 0, hang)
		ears(p, -18, hang)
		return 1.6
	end
	local plunge = window(t, 0, 0.05, 0.16, 0.08)
	wings(p, 40, -50, 30, plunge)
	add(p, "Body", -52, 0, 0, 0, 0, -0.2, plunge)
	add(p, "Head", -40, 0, 0, 0, 0, 0, plunge)
	ears(p, 42, plunge)
	local burst = window(t, 0.18, 0.04, 0.42, 0.4)
	wings(p, 26, -20, -24, burst)
	add(p, "Body", -18, 0, 0, 0, 0.2, 0, burst)
	add(p, "Head", -30, 0, 0, 0, 0, 0, burst)
	ears(p, 30, burst)
	add(p, "Body", 0, 0, 2.5 * sin(now * 70) * window(t, 0.18, 0.02, 0.32, 0.12), 0, 0, 0)
	return 1.6
end

-- F Needle note: draws the head back with the ears pricked, then thrusts the head forward on the hairline;
-- the wings brace wide and forward and the body slides back on the recoil, trembling for the 0.8 s hold.
perf.Needle = function(p, t, wind, now)
	local draw = if t < 0 then wind else max(0, 1 - t / 0.05)
	add(p, "Head", 18, 0, 0, 0, 0, 0.15, draw)
	add(p, "Body", 8, 0, 0, 0, 0, 0.12, draw)
	wings(p, 18, -10, 10, draw)
	ears(p, -14, draw)
	local hold = window(t, 0, 0.04, 0.86, 0.22)
	local tremble = sin(now * 63)
	add(p, "Head", -14 + 1.8 * tremble, 0, 0, 0, 0, -0.35, hold)
	add(p, "Body", -12, 0, 0.8 * tremble, 0, 0, 0.55, hold)
	wings(p, 22, 26, -14, hold)
	ears(p, 34, hold)
	return 1.25
end

-- R Echo fan: folds tight and coils the body a quarter turn away, then unwinds through a full spin as the
-- five blades leave, wings at full stretch; it brakes facing forward to catch them on their way home.
perf.Fan = function(p, t, wind)
	local coil = if t < 0 then wind else max(0, 1 - t / 0.05)
	wings(p, -12, 44, 52, coil)
	add(p, "Body", 6, -70, 0, 0, -0.1, 0, coil)
	add(p, "Head", 0, -20, 0, 0, 0, 0, coil)
	local spin = smooth(t / 0.32)
	local unwind = if t < 0 then 0 else (1 - smooth((t - 0.32) / 0.2))
	add(p, "Body", 0, -70 + 430 * spin, -10 * unwind, 0, 0.3 * unwind, 0, if t < 0 then 0 else 1)
	wings(p, 24, -40, -18, window(t, 0, 0.05, 0.4, 0.25))
	local catch = window(t, 0.85, 0.06, 1.0, 0.25)
	wings(p, 14, 40, 20, catch)
	add(p, "Body", 10, 0, 0, 0, 0, 0.2, catch)
	ears(p, 26, window(t, 0, 0.04, 1.0, 0.2))
	return 1.35
end

-- Q Overdrive chorus: rears up with wings at full span, chest high, while the colossus unfolds behind;
-- then three screams (one per ring wall) at 0.05, 0.65 and 1.25 s, the last the biggest.
perf.Chorus = function(p, t, wind)
	local rear = if t < 0 then wind else 1 - smooth((t - 1.55) / 0.45)
	add(p, "Body", 26, 0, 0, 0, 0.7, 0.2, rear)
	add(p, "Head", 22, 0, 0, 0, 0, 0, rear)
	wings(p, 56, -12, -22, rear)
	ears(p, -12, rear)
	for i, at in { 0.05, 0.65, 1.25 } do
		local k = if i == 3 then 1.35 else 1
		local scream = window(t, at, 0.035, at + 0.14, 0.18) * k
		add(p, "Head", -34, 0, 0, 0, 0, -0.15, scream)
		add(p, "Body", -12, 0, 0, 0, -0.1, -0.35, scream)
		wings(p, -22, 8, 0, scream)
		ears(p, 32, scream)
	end
	return 2.3
end

-- Which performance a slot and beat use.
local BY_SLOT = { E = perf.Burst, F = perf.Needle, R = perf.Fan, Q = perf.Chorus }
local BEATS = { perf.Sweep1, perf.Sweep2, perf.Clap }

local registered = {} -- [start (server time)] = { fn, expires }

-- Called by the client module at CastAccepted for a migrated S02 cast. start is abilityKit.windupAt
-- (= CastAccepted.acceptedAt), the same value PetController.Pose stores as phase.start.
function Poses.Register(start, slot, beat)
	if type(start) ~= "number" then
		return
	end
	local fn = if slot == "M1" then BEATS[math.clamp(beat or 1, 1, #BEATS)] else BY_SLOT[slot]
	if fn then
		registered[start] = { fn = fn, expires = start + 8 }
	end
	-- Drop stale entries (casts end within 6 s).
	for key, entry in registered do
		if entry.expires < start then
			registered[key] = nil
		end
	end
end

-- Kit7Poses: `local fn = S02Poses.For(move) or bat[move.action]`.
function Poses.For(move)
	local entry = move and registered[move.start]
	return entry and entry.fn or nil
end

Poses.Performances = perf -- Studio review

return Poses
