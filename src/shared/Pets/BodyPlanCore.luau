-- Shared helpers for BodyPlanPose and its per-kind motion modules (BodyPlanKinds/<kind>.luau).
-- Split out of BodyPlanPose on 29 Nov 2026 so each pilot owns its own kind module and the
-- coordinator no longer merges motion code by hand. Angles are degrees {pitch, yaw, roll}
-- authored for L; R mirrors yaw and roll. Pose keys may name both sides as "Name{S}".

local Core = {}

local tau, rad = math.pi * 2, math.rad
local identity = CFrame.identity

local function smooth(value)
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

local function angles(a, scale, mirror)
	if not a then
		return identity
	end
	local s = scale or 1
	local m = if mirror then -1 else 1
	return CFrame.Angles(rad((a[1] or 0) * s), rad((a[2] or 0) * s * m), rad((a[3] or 0) * s * m))
end

local function offset(p, scale)
	if not p then
		return identity
	end
	local s = scale or 1
	return CFrame.new((p[1] or 0) * s, (p[2] or 0) * s, (p[3] or 0) * s)
end

local function sided(name)
	local base, side = name:match("^(.-)([LR])$")
	if base and base ~= "" then
		return base, side
	end
	return name, nil
end

-- Expands a pose key: "Front{S}" -> FrontL (as authored) and FrontR (mirrored).
local function eachSide(key, fn)
	local base = key:match("^(.-){S}$")
	if base then
		fn(base .. "L", false)
		fn(base .. "R", true)
	else
		fn(key, key:match("R$") ~= nil)
	end
end

local function addPose(add, pose, weight)
	for key, a in pose do
		eachSide(key, function(bone, mirror)
			add(bone, angles(a, weight, mirror))
		end)
	end
end

local function accent(profile, state, now, quiet)
	local a = profile.idle_accent
	if not a then
		return 0
	end
	if not quiet then
		state.accentAt = nil
		return 0
	end
	state.accentAt = state.accentAt or (now + (a.delay_s or a.period_s or 6))
	local t = now - state.accentAt
	if t > (a.duration_s or 0.8) then
		state.accentAt = now + (a.period_s or 6)
		return 0
	end
	if t < 0 then
		return 0
	end
	local d = a.duration_s or 0.8
	return smooth(t / (d * 0.35)) * (1 - smooth((t - d * 0.55) / (d * 0.45)))
end

local function secondary(profile, add, signals)
	for _, s in profile.secondary or {} do
		local v = signals[s.source or "listen"] or 0
		eachSide(s.bone, function(bone, mirror)
			add(bone, angles(s.angles, v, mirror and s.mirror ~= false))
		end)
	end
end

-- Secondary motion and the idle accent, shared by every kind.
local function finish(p, add, signals)
	secondary(p, add, signals)
	if p.idle_accent and signals.accent > 0 then
		addPose(add, p.idle_accent.pose, signals.accent)
	end
end

local function castBody(cast, load, release)
	if cast and cast.body then
		return offset(cast.body.windup, load) * offset(cast.body.follow, release)
	end
	return identity
end

local function quadrupedCore(p, state, input, add)
	local g = p.gait
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local step = math.sin(state.phase)
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / (p.breath.period_s or 2.4))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)
	-- gait.pattern "bound" (hares, rabbits): both fronts together, both hinds together, half a
	-- cycle apart; one body lift per cycle and a nose-down/rump-up rock. Default "trot" keeps the
	-- diagonal pairs (FrontL with HindR).
	local bound = g.pattern == "bound"
	local lift = if bound then math.max(0, -math.cos(state.phase)) else math.abs(step)
	local body = offset({ 0, p.breath.amp * listen * plant + (p.bob.travel or 0) * f * lift, 0 })
	body *= castBody(cast, load, release)
	local rock = if bound then CFrame.Angles(rad((g.bound_pitch_deg or 0) * step * f * plant), 0, 0) else identity
	add("Body", body * rock * CFrame.Angles(0, 0, rad(-(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f))))
	for _, side in { "L", "R" } do
		local stride = step * (if bound or side == "L" then 1 else -1) * f * plant
		add("Front" .. side, CFrame.Angles(rad(g.front_swing_deg * stride), 0, 0))
		add("Hind" .. side, CFrame.Angles(rad(-g.hind_swing_deg * stride), 0, 0))
	end
	add("Head", CFrame.Angles(0, rad((p.turn.head_lead_deg or 0) * turn), 0))
	if p.turn.tail_counter_deg then
		add("TailBase", CFrame.Angles(0, rad(-p.turn.tail_counter_deg * turn), 0))
	end
	return {
		listen = listen * plant,
		-- secondary "step" follows the walk only: at rest the phase keeps turning at idle_s, so an ungated
		-- step sway rocked standing pets at walk tempo (owner 11 Dec)
		step = step * f,
		stride = step * f,
		travel_listen = listen * plant * f,
		travel = f,
		idle = 1 - f,
		accent = acc,
		turn = turn,
	}, plant
end

Core.tau = tau
Core.rad = rad
Core.identity = identity
Core.smooth = smooth
Core.angles = angles
Core.offset = offset
Core.sided = sided
Core.eachSide = eachSide
Core.addPose = addPose
Core.accent = accent
Core.secondary = secondary
Core.finish = finish
Core.castBody = castBody
Core.quadrupedCore = quadrupedCore

return Core
