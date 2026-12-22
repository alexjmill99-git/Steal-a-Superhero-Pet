-- Species animation for kit-7 continuous-skin rigs (pet-forge step 4/5).
-- PetController calls Kit7Poses.Animate only for templates that carry a StringValue
-- PoseSet = "Kit7", so block-art rigs keep their existing poses.
-- Angles are degrees in the follower's pivot frame (facing -Z): +X pitches the front up and
-- swings a leg forward, +Y yaws left, +Z rolls the top to the left. Translations are studs.
-- Every bone eases toward its target through a damped spring, so tails, ears and wingtips
-- lag and overshoot. Cast performances key off the server cast clock (start/release).
-- The spring integrator and stiffness table live in BodyPlanPose (merged 29 Nov 2026), so
-- the hand-authored kit-7 species and the batch body plans ease identically. New pets use
-- BodyPlanPose profiles; this module keeps only the two hand-authored kit-7 species.

local BodyPlanPose = require(script.Parent.BodyPlanPose)
local S02Poses = require(script.Parent.S02EchowingPoses) -- ability overhaul: migrated S02 casts only
local S01Poses = require(script.Parent.S01SpringbackPoses) -- ability overhaul: migrated S01 casts only

local Kit7Poses = {}

local rad, sin, cos, clamp, max, min = math.rad, math.sin, math.cos, math.clamp, math.max, math.min
local tau = 2 * math.pi

local function smooth(x)
	local t = clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Window: rises over [a, a+r], holds, falls over [b, b+f].
local function window(t, a, r, b, f)
	return smooth((t - a) / r) * (1 - smooth((t - b) / f))
end

local function pose()
	return setmetatable({}, { __index = function(t, k)
		local v = { 0, 0, 0, 0, 0, 0 }
		rawset(t, k, v)
		return v
	end })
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

-- Locomotion signals measured from the follower frame, so the gait and turns follow real motion.
local function measure(state, frame, dt)
	local look = frame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local pos = Vector3.new(frame.X, 0, frame.Z)
	if state.yaw and dt > 0 then
		local d = (yaw - state.yaw + math.pi) % tau - math.pi
		local omega = clamp(d / dt, -12, 12)
		local speed = min((pos - state.pos).Magnitude / dt, 40)
		local k = 1 - math.exp(-dt * 7)
		state.omega += (omega - state.omega) * k
		state.speed += (speed - state.speed) * (1 - math.exp(-dt * 5))
	end
	state.yaw, state.pos = yaw, pos
end

-- Keep a performance running past the gameplay tail so recovery reads on screen.
local function performance(state, phase, now)
	if phase and (not state.perf or state.perf.start ~= phase.start) then
		state.perf = { start = phase.start, release = phase.release, action = phase.action, slot = phase.slot, beats = phase.beats }
	end
	local perf = state.perf
	if perf and now > perf.release + (perf.length or 1.6) then
		state.perf = nil
		return nil
	end
	return perf
end

---------------------------------------------------------------- Springback (pangolin, kinetic spring)

local spring = {}

-- Three tail jabs over the head; each jab fires from a short draw.
spring.SpringJab = function(p, t, wind)
	local draw = if t < 0 then wind else max(0, 1 - t / 0.05)
	add(p, "TailBase", 14, 0, 0, 0, 0, 0, draw)
	add(p, "TailArc", 18, 0, 0, 0, 0, 0, draw)
	add(p, "TailTip", 20, 0, 0, 0, 0, 0, draw)
	add(p, "Body", 0, 0, 0, 0, 0, 0.18, draw)
	local jab = 0
	for _, at in { 0, 0.16, 0.32 } do
		jab = max(jab, window(t, at, 0.05, at + 0.07, 0.07) * (if at == 0.32 then 1.25 else 1))
	end
	add(p, "TailBase", -30, 0, 0, 0, 0, 0, jab)
	add(p, "TailArc", -24, 0, 0, 0, 0, 0, jab)
	add(p, "TailTip", 36, 0, 0, 0, 0, 0, jab)
	add(p, "Body", -3, 0, 0, 0, 0, -0.28, jab)
	add(p, "Head", -10, 0, 0, 0, 0, 0, jab)
	add(p, "FrontL", 12, 0, 0, 0, 0, 0, jab)
	add(p, "FrontR", 12, 0, 0, 0, 0, 0, jab)
	add(p, "HindL", -10, 0, 0, 0, 0, 0, jab)
	add(p, "HindR", -10, 0, 0, 0, 0, 0, jab)
	return 0.75
end

-- Rolls into an armoured ball and drives down the lane.
spring.PressureWave = function(p, t, wind)
	local curl = if t < 0 then wind else 1 - smooth((t - 0.38) / 0.3)
	add(p, "Head", -40, 0, 0, 0, 0, 0, curl)
	add(p, "Body", -12, 0, 0, 0, -0.5, 0, curl)
	add(p, "TailBase", -30, 0, 0, 0, 0, 0, curl)
	add(p, "TailArc", -40, 0, 0, 0, 0, 0, curl)
	add(p, "TailTip", -48, 0, 0, 0, 0, 0, curl)
	add(p, "FrontL", -34, 0, 0, 0, 0, 0, curl)
	add(p, "FrontR", -34, 0, 0, 0, 0, 0, curl)
	add(p, "HindL", 32, 0, 0, 0, 0, 0, curl)
	add(p, "HindR", 32, 0, 0, 0, 0, 0, curl)
	local drive = window(t, 0, 0.08, 0.3, 0.3)
	add(p, "Body", -28, 0, 0, 0, 0.1, -1.3, drive)
	return 1.1
end

-- Tail fires out over the head like a cable, bites, and reels back.
spring.RatchetReturn = function(p, t, wind)
	local coil = if t < 0 then wind else max(0, 1 - t / 0.06)
	add(p, "TailBase", 18, 0, 0, 0, 0, 0, coil)
	add(p, "TailArc", -22, 0, 0, 0, 0, 0, coil)
	add(p, "TailTip", -32, 0, 0, 0, 0, 0, coil)
	add(p, "FrontL", 10, 0, 0, 0, 0, 0, coil)
	add(p, "FrontR", 10, 0, 0, 0, 0, 0, coil)
	add(p, "Body", 0, 0, 0, 0, -0.1, 0.15, coil)
	local out = window(t, 0, 0.06, 0.22, 0.12)
	add(p, "TailBase", -44, 0, 0, 0, 0, 0, out)
	add(p, "TailArc", 40, 0, 0, 0, 0, 0, out)
	add(p, "TailTip", 54, 0, 0, 0, 0, 0, out)
	add(p, "Head", -14, 0, 0, 0, 0, 0, out)
	add(p, "Body", -4, 0, 0, 0, 0, -0.18, out)
	local reel = window(t, 0.28, 0.08, 0.5, 0.25)
	add(p, "Body", 6, 0, 0, 0, 0, 0.32, reel)
	add(p, "HindL", -16, 0, 0, 0, 0, 0, reel)
	add(p, "HindR", -16, 0, 0, 0, 0, 0, reel)
	add(p, "TailBase", 10, 0, 0, 0, 0, 0, reel)
	add(p, "TailTip", -20, 0, 0, 0, 0, 0, reel)
	return 1.0
end

-- Rears up and slams the tail into the floor twice.
spring.DoubleWind = function(p, t, wind)
	local rear = if t < 0 then wind else max(window(t, 0.12, 0.12, 0.26, 0.08) * 0.8, 1 - smooth(t / 0.06))
	add(p, "Body", 12, 0, 0, 0, 0.25, 0, rear)
	add(p, "FrontL", 24, 0, 0, 0, 0, 0, rear)
	add(p, "FrontR", 24, 0, 0, 0, 0, 0, rear)
	add(p, "TailBase", -12, 0, 0, 0, 0, 0, rear)
	add(p, "TailArc", -14, 0, 0, 0, 0, 0, rear)
	add(p, "TailTip", 12, 0, 0, 0, 0, 0, rear)
	local slam = max(window(t, 0, 0.05, 0.1, 0.12), window(t, 0.42, 0.05, 0.52, 0.2))
	add(p, "TailBase", 50, 0, 0, 0, 0, 0, slam)
	add(p, "TailArc", 32, 0, 0, 0, 0, 0, slam)
	add(p, "TailTip", 22, 0, 0, 0, 0, 0, slam)
	add(p, "Body", -7, 0, 0, 0, -0.22, 0, slam)
	add(p, "Head", -10, 0, 0, 0, 0, 0, slam)
	add(p, "FrontL", -10, 0, 0, 0, 0, 0, slam)
	add(p, "FrontR", -10, 0, 0, 0, 0, 0, slam)
	return 1.3
end

-- Coils tight and trembling, then fires itself as a cannonball in three ricochets.
spring.Unstrung = function(p, t, wind, now)
	local coil = if t < 0 then wind else max(0, 1 - t / 0.05)
	add(p, "Body", -6, 0, 3 * sin(now * 47) * coil, 0, -0.55, 0, coil)
	add(p, "Head", -28, 0, 0, 0, 0, 0, coil)
	add(p, "TailBase", -26, 0, 0, 0, 0, 0, coil)
	add(p, "TailArc", -34, 0, 0, 0, 0, 0, coil)
	add(p, "TailTip", -42, 0, 0, 0, 0, 0, coil)
	add(p, "FrontL", -26, 0, 0, 0, 0, 0, coil)
	add(p, "FrontR", -26, 0, 0, 0, 0, 0, coil)
	add(p, "HindL", 28, 0, 0, 0, 0, 0, coil)
	add(p, "HindR", 28, 0, 0, 0, 0, 0, coil)
	for i, at in { 0, 0.48, 0.83 } do
		local hop = window(t, at, 0.06, at + 0.16, 0.14) * (0.75 + 0.15 * i)
		add(p, "Body", -18, 0, 0, 0, 1.15, -0.9, hop)
		add(p, "Head", 10, 0, 0, 0, 0, 0, hop)
		add(p, "FrontL", 38, 0, 0, 0, 0, 0, hop)
		add(p, "FrontR", 38, 0, 0, 0, 0, 0, hop)
		add(p, "HindL", -40, 0, 0, 0, 0, 0, hop)
		add(p, "HindR", -40, 0, 0, 0, 0, 0, hop)
		add(p, "TailBase", 30, 0, 0, 0, 0, 0, hop)
		add(p, "TailArc", 24, 0, 0, 0, 0, 0, hop)
		add(p, "TailTip", 30, 0, 0, 0, 0, 0, hop)
		local land = window(t, at + 0.2, 0.04, at + 0.26, 0.1)
		add(p, "Body", 4, 0, 0, 0, -0.3, 0, land)
	end
	return 1.6
end

local function springback(r, state, p, now, dt, move)
	local scale = r.body.Scale
	local f = r.flight
	local speed = state.speed
	state.gait = (state.gait + dt * tau * clamp(0.7 + speed * 0.085, 0.7, 2.5) * max(f, 0.15)) % tau
	local s = sin(state.gait)
	local a = f * clamp(0.55 + speed * 0.03, 0.55, 1.15)
	local breath = sin(now * tau / 3.2)
	local tn = clamp(state.omega / 3, -1, 1)
	if r.role == "Recovery" then
		add(p, "Body", 0, 0, 0, 0, -0.38 + 0.025 * breath, 0)
		add(p, "Head", -24 + 2 * breath, 0, 0)
		add(p, "TailBase", -18)
		add(p, "TailArc", -24)
		add(p, "TailTip", -30 + 3 * breath)
		add(p, "FrontL", -22)
		add(p, "FrontR", -22)
		add(p, "HindL", 18)
		add(p, "HindR", 18)
		return
	end
	local busy = if move then 1 - 0.85 * smooth((now - move.start) / 0.08) else 1
	local still = (1 - f)
	-- Idle: breath, head scanning and a slow wave winding up the tail.
	add(p, "Body", 0, 0, 0, 0, 0.03 * breath * still, 0)
	add(p, "Head", (4 * max(0, sin(now * 2.1)) ^ 4 + 2 * breath) * still * busy, (10 * sin(now * 0.55) + 4 * sin(now * 1.37)) * still * busy, 0)
	add(p, "TailBase", 3 * sin(now * 1.2) * busy, 4 * sin(now * 0.7) * busy, 0)
	add(p, "TailArc", 4 * sin(now * 1.2 - 0.7) * busy, 0, 0)
	add(p, "TailTip", 6 * sin(now * 1.2 - 1.4) * busy, 0, 0)
	-- Diagonal walk: FrontL with HindR. Body bobs twice per stride and rolls over the planted pair.
	local A = 26 * a * busy
	add(p, "FrontL", A * s)
	add(p, "HindR", 0.85 * A * s)
	add(p, "FrontR", -A * s)
	add(p, "HindL", -0.85 * A * s)
	add(p, "Body", 0, 0, 3 * a * s * busy, 0, 0.06 * a * cos(2 * state.gait) * busy, 0)
	add(p, "Head", -2.5 * a * cos(2 * state.gait), 0, -2 * a * s)
	add(p, "TailBase", 0, -6 * a * s * busy, 0)
	add(p, "TailTip", 5 * a * cos(2 * state.gait) * busy, 0, 0)
	-- Turns: the head leads, the body leans in and the tail swings out.
	add(p, "Head", 0, 22 * tn, 6 * tn)
	add(p, "Body", 0, 6 * tn, 6 * tn)
	add(p, "TailBase", 0, 14 * tn, 0)
	add(p, "TailArc", 0, 8 * tn, 0)
	if move then
		local fn = S01Poses.For(move) or spring[move.action]
		if fn then
			local t = now - move.release
			local wind = smooth((now - move.start) / max(0.05, move.release - move.start))
			move.length = fn(p, t, wind, now)
		end
	end
	-- setBone scales translations by the profile Scale; express them in studs.
	for _, v in p do
		v[4] /= scale
		v[5] /= scale
		v[6] /= scale
	end
end

---------------------------------------------------------------- Echowing (bat, sonic scream)

local bat = {}

local function wings(p, lift, sweep, fold, w)
	for _, side in { "L", "R" } do
		local s = if side == "L" then -1 else 1
		add(p, "Wing" .. side, 0, -s * sweep, s * lift, 0, 0, 0, w)
		add(p, "Wrist" .. side, 0, -s * fold, -s * lift * 0.22, 0, 0, 0, w)
	end
end

local function wing(p, side, lift, sweep, fold, w)
	local s = if side == "L" then -1 else 1
	add(p, "Wing" .. side, 0, -s * sweep, s * lift, 0, 0, 0, w)
	add(p, "Wrist" .. side, 0, -s * fold, -s * lift * 0.22, 0, 0, 0, w)
end

local function ears(p, back, w)
	add(p, "EarL", back, 0, 0, 0, 0, 0, w)
	add(p, "EarR", back, 0, 0, 0, 0, 0, w)
end

-- Left crescent, right crescent, then a two-wing clap.
bat.EchoSweep = function(p, t, wind)
	local raise = if t < 0 then wind else max(0, 1 - t / 0.08)
	wings(p, 28, 22, 10, raise)
	add(p, "Head", 8, 0, 0, 0, 0, 0, raise)
	wing(p, "L", -12, -42, -8, window(t, 0, 0.05, 0.1, 0.08))
	wing(p, "R", -12, -42, -8, window(t, 0.12, 0.05, 0.22, 0.08))
	local clap = window(t, 0.26, 0.06, 0.38, 0.18)
	wings(p, 6, -56, -12, clap)
	add(p, "Body", -12, 0, 0, 0, 0, -0.2, clap)
	add(p, "Head", -8, 0, 0, 0, 0, 0, clap)
	return 0.8
end

-- Rises and inhales with wings flung wide, then screams straight down.
bat.ResonantBurst = function(p, t, wind)
	local inhale = if t < 0 then wind else max(0, 1 - t / 0.06)
	add(p, "Body", 8, 0, 0, 0, 1.2, 0, inhale)
	add(p, "Head", 26, 0, 0, 0, 0, 0, inhale)
	wings(p, 46, -6, -16, inhale)
	ears(p, 24, inhale)
	local scream = window(t, 0, 0.05, 0.35, 0.3)
	add(p, "Head", -42, 0, 0, 0, 0, 0, scream)
	add(p, "Body", -22, 0, 0, 0, 0.9, 0, scream)
	wings(p, -36, 4, 6, scream)
	ears(p, 36, scream)
	add(p, "Body", 0, 0, 0, 0, 0.25 * window(t, 0, 0.03, 0.06, 0.12), 0)
	return 1.2
end

-- A thin beam held for most of a second: head thrust out, wings braced wide, ears flat.
bat.NeedleNote = function(p, t, wind, now)
	local aim = if t < 0 then wind else 0
	add(p, "Head", -6, 0, 0, 0, 0, 0, aim)
	ears(p, -10, aim)
	local beam = window(t, 0, 0.05, 0.8, 0.2)
	add(p, "Head", -10 + 1.6 * sin(now * 61), 0, 0, 0, 0, -0.3, beam)
	add(p, "Body", -10, 0, 0, 0, 0, 0, beam)
	wings(p, 16, 0, -6, beam)
	ears(p, 32, beam)
	return 1.15
end

-- Folds tight, then flings five blades out in a half circle with a spin of the body.
bat.EchoFan = function(p, t, wind)
	local tuck = if t < 0 then wind else max(0, 1 - t / 0.06)
	wings(p, -10, 40, 50, tuck)
	add(p, "Body", 0, -26, 0, 0, 0, 0, tuck)
	local fling = window(t, 0, 0.07, 0.25, 0.3)
	wings(p, 22, -46, -16, fling)
	add(p, "Body", 0, 32, 0, 0, 0, 0, fling)
	ears(p, 18, fling)
	return 1.0
end

-- Rears up with wings at full span, then three screams.
bat.OverdriveChorus = function(p, t, wind)
	local rise = if t < 0 then wind else 1 - smooth((t - 0.9) / 0.4)
	add(p, "Body", 20, 0, 0, 0, 0.6, 0, rise)
	add(p, "Head", 20, 0, 0, 0, 0, 0, rise)
	wings(p, 52, -10, -20, rise)
	ears(p, -10, rise)
	for _, at in { 0, 0.35, 0.7 } do
		local scream = window(t, at, 0.04, at + 0.12, 0.14)
		add(p, "Head", -32, 0, 0, 0, 0, -0.15, scream)
		add(p, "Body", -10, 0, 0, 0, 0, -0.3, scream)
		wings(p, -26, 0, 0, scream)
		ears(p, 30, scream)
	end
	return 1.7
end

local function echowing(r, state, p, now, dt, move)
	local scale = r.body.Scale
	local f = r.flight
	local tn = clamp(state.omega / 3, -1, 1)
	if r.role == "Recovery" then
		local breath = sin(now * tau / 2.5)
		add(p, "Body", 0, 0, 0, 0, -0.16 + 0.022 * breath, 0)
		add(p, "Head", -16 + 2 * breath)
		wings(p, 7, 32, 58)
		ears(p, 20 + 3 * breath)
	else
		local busy = if move then 1 - 0.6 * smooth((now - move.start) / 0.1) else 1
		state.beat = (state.beat + dt * tau * (1.45 + 0.65 * f + (if move then 0.5 else 0))) % tau
		local b, rising = sin(state.beat), max(0, cos(state.beat))
		local lift = (9 + 38 * b) * (1 - f) + (5 + 33 * b) * f
		local sweep = 9 + 6 * sin(state.beat - 0.9) + 8 * f
		local fold = 10 + 22 * rising
		wings(p, lift * busy, sweep * busy, fold * busy)
		-- Inside wing tucks and the outside wing reaches through a bank.
		for _, side in { "L", "R" } do
			local s = if side == "L" then -1 else 1
			wing(p, side, 12 * tn * s, 0, 15 * tn * -s)
		end
		add(p, "Body", -14 * f + 3 * b, 8 * tn, 18 * tn, 0, -0.10 * b, 0)
		add(p, "Head", 10 * f + 3 * sin(now * 1.1), 20 * tn + 8 * sin(now * 0.6) * (1 - f) * busy, 0)
		local swivel = 12 * sin(now * 0.9) * (1 - f) * busy
		add(p, "EarL", 18 * f, -swivel + 16 * tn, 0)
		add(p, "EarR", 18 * f, 12 * sin(now * 0.9 + 1.7) * (1 - f) * busy + 16 * tn, 0)
		if move then
			local fn = S02Poses.For(move) or bat[move.action]
			if fn then
				local t = now - move.release
				local wind = smooth((now - move.start) / max(0.05, move.release - move.start))
				move.length = fn(p, t, wind, now)
			end
		end
	end
	for _, v in p do
		v[4] /= scale
		v[5] /= scale
		v[6] /= scale
	end
end

---------------------------------------------------------------- driver

-- Hand-authored kit-7 species. Anything else is an error, never another species' motion.
local SPECIES = { S01 = springback, S02 = echowing }

function Kit7Poses.Animate(r, now, dt, setBone)
	local state = r.kit7State
	if not state then
		state = { omega = 0, speed = 0, gait = 0, beat = r.wingPhase or 0, springs = {} }
		r.kit7State = state
	end
	dt = clamp(dt, 0, 0.1)
	measure(state, r.frame, dt)
	local phase = r.cast
	if phase and now >= phase.release + phase.tail then
		r.cast = nil
		phase = nil
	end
	local move = performance(state, phase, now)
	local p = pose()
	local animate = SPECIES[r.species]
	if not animate then
		error(("Kit7Poses: no kit-7 animation for species '%s'; give it a BodyPlanPose profile"):format(tostring(r.species)))
	end
	animate(r, state, p, now, dt, move)
	local boost = if move then 1.45 else 1
	for name in r.bones do
		local target = rawget(p, name) or { 0, 0, 0, 0, 0, 0 }
		local sp = state.springs[name]
		if not sp then
			sp = { x = table.clone(target), v = { 0, 0, 0, 0, 0, 0 } }
			state.springs[name] = sp
		end
		BodyPlanPose.SpringStep(sp, target, BodyPlanPose.Stiffness(nil, name) * boost, 0.72, dt)
		local x = sp.x
		setBone(r, name, CFrame.new(x[4], x[5], x[6]) * CFrame.Angles(rad(x[1]), rad(x[2]), rad(x[3])))
	end
end

return Kit7Poses
