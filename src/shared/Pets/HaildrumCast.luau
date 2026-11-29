--!strict
-- S13 Haildrum cast performances (pet ability overhaul, Phase 2 pilot). One distinct performance per move for
-- the pet (autonomous casts) and for the avatar carrying the kit (manual casts), driven by the server cast clock.
--
-- Pure data and maths: no instances. HaildrumEffects applies the result each frame.
--   HaildrumCast.Pet(slot, beat, info, t)    -> { [group] = CFrame }, extras { blur, crest, brace }
--   HaildrumCast.Avatar(slot, beat, info, t) -> { [joint] = CFrame }
-- info = { windupAt, releaseAt, contactAt, tailUntil, parts = { { at, endsAt } } } (server clock); t = the cast's
-- effect clock (CastDirector.Clock: server time less hit-stop).
--
-- Pet channels are keyed by the CURRENT cloud rig's group names (native NextTenPets "S13 Haildrum Woodpecker",
-- NativePetRig): Body, Head, Crest, WingL, WingR, Tail, FootL, FootR. Each CFrame is a delta in model space about
-- the group's own pivot (NativePetRig.Pose convention; Body may also translate, in studs at scale 1).
-- Retarget to the planned HaildrumRig (claude-pilot-bird-1129) by name: Body->Body, Head->Head (NeckMid takes
-- 35% of the Head pitch when present), Crest->Crest, WingL/R->WingL/R (Wrist inherits), Tail->TailFan,
-- FootL/R->the leg roots. Beak tip socket: CastOrigin today, BeakTip on HaildrumRig.
-- Axes (model space, beak along -Z): +X pitch lifts the beak / the front of the body; -X pecks down.
-- Tail points +Z, so +X on Tail presses the tail fan down (the brace on every peck).
-- Avatar channels are R15 Motor6D names; +X on a shoulder raises the arm forward.

local HaildrumCast = {}

local rad = math.rad
local clamp = math.clamp
local sin = math.sin
local identity = CFrame.identity

local function smooth(x: number): number
	local u = clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

-- 0 -> 1 over [a, b]
local function ramp(t: number, a: number, b: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	return smooth((t - a) / (b - a))
end

-- One peck struck at `at`: the head draws back over `back` s, snaps down in 0.035 s, rebounds over `rebound` s.
-- Returns draw (0..1 before the strike) and hit (1 at the strike, decaying).
local function peck(t: number, at: number, back: number, rebound: number): (number, number)
	local draw = ramp(t, at - back, at - 0.035) * (1 - ramp(t, at - 0.035, at))
	local hit = ramp(t, at - 0.035, at) * (1 - ramp(t, at + 0.02, at + rebound))
	return draw, hit
end

-- Strongest peck among several strike times.
local function pecks(t: number, times: { number }, back: number, rebound: number): (number, number)
	local d, h = 0, 0
	for _, at in times do
		local pd, ph = peck(t, at, back, rebound)
		d, h = math.max(d, pd), math.max(h, ph)
	end
	return d, h
end

-- Envelope: in over the wind-up, held, out over `out` s after `hold`.
local function envelope(t: number, info, hold: number, out: number): number
	return ramp(t, info.windupAt, info.releaseAt) * (1 - ramp(t, hold, hold + out))
end

-- Strike times (server clock) used by the effects too, so pecks and fronts land on the same beat.
function HaildrumCast.Strikes(slot: string, beat: number?, info): { number }
	local r = info.releaseAt
	if slot == "E" then
		-- Twelve pecks: eight accelerating through the wind-up, four after release (ridges leave on 8, 10, 12).
		local w = r - info.windupAt
		local list = {}
		for i = 1, 8 do
			local u = (i / 8) ^ 0.72
			table.insert(list, info.windupAt + w * u)
		end
		for i = 1, 4 do
			table.insert(list, r + i * 0.065)
		end
		return list
	elseif slot == "Q" then
		-- The hammering accelerates from 6 to 26 pecks a second through the wind-up and holds while the waves run.
		local list = {}
		local at = info.windupAt + 0.12
		local stop = (info.parts and info.parts[#info.parts] and info.parts[#info.parts].at) or (r + 2.3)
		while at < stop do
			table.insert(list, at)
			local u = clamp((at - info.windupAt) / math.max(0.1, r - info.windupAt), 0, 1)
			at += 1 / (6 + 20 * u)
		end
		table.insert(list, stop) -- the final strike lands with the surf
		return list
	elseif slot == "R" then
		local parts = info.parts or {}
		return { parts[1] and parts[1].at or r, parts[2] and parts[2].at or r + 0.3, parts[3] and parts[3].at or r + 0.62 }
	elseif slot == "F" then
		return { r }
	end
	return { r }
end

local PET_ZERO = table.freeze({})

-- Pet performance. Returns deltas for the groups that move and extras.
function HaildrumCast.Pet(slot: string, beat: number?, info, t: number): ({ [string]: CFrame }, { [string]: number })
	local r = info.releaseAt
	local tail = info.tailUntil
	local out: { [string]: CFrame } = {}
	local extras = { blur = 0, crest = 0, brace = 0 }
	if t < info.windupAt - 0.05 or t > tail + 0.25 then
		return PET_ZERO :: any, extras
	end
	local settle = 1 - ramp(t, tail - 0.25, tail + 0.2)

	if slot == "M1" then
		local b = beat or 1
		local finisher = b == 4
		local draw, hit = peck(t, r, r - info.windupAt, if finisher then 0.32 else 0.2)
		local yaw = if b == 1 then 16 elseif b == 2 then -6 elseif b == 3 then 0 else 0
		local depth = if finisher then 1.25 else 1
		local hop = if finisher then ramp(t, info.windupAt, r - 0.05) * (1 - ramp(t, r - 0.05, r)) else 0
		out.Body = CFrame.new(0, 0.55 * hop - 0.18 * hit, 0.12 * draw - 0.32 * hit * depth)
			* CFrame.Angles(rad(8 * draw - 16 * hit * depth), rad(yaw * (draw + hit)), 0)
		out.Head = CFrame.Angles(rad(26 * draw - 52 * hit * depth), 0, 0)
		out.Tail = CFrame.Angles(rad(-6 * draw + 26 * hit), 0, 0)
		extras.brace = hit
		if finisher then
			local flare = ramp(t, info.windupAt, r) * (1 - ramp(t, r + 0.2, tail))
			out.Crest = CFrame.Angles(rad(24 * flare), 0, 0)
			out.WingL = CFrame.Angles(0, 0, rad(38 * flare))
			out.WingR = CFrame.Angles(0, 0, rad(-38 * flare))
			extras.crest = flare
		end
	elseif slot == "E" then
		local strikes = HaildrumCast.Strikes("E", beat, info)
		local draw, hit = pecks(t, strikes, 0.05, 0.07)
		local stance = envelope(t, info, (info.parts and info.parts[3] and info.parts[3].at or r + 0.3) + 0.15, 0.35)
		out.Body = CFrame.new(0, -0.22 * stance, -0.25 * stance - 0.1 * hit) * CFrame.Angles(rad(-14 * stance - 6 * hit), 0, 0)
		out.Head = CFrame.Angles(rad(18 * draw - 38 * hit - 6 * stance), 0, 0)
		out.Tail = CFrame.Angles(rad(30 * stance + 8 * hit), 0, 0)
		out.Crest = CFrame.Angles(rad(28 * stance), 0, 0)
		local shake = sin(t * 70) * 6 * stance
		out.WingL = CFrame.Angles(0, rad(-10 * stance), rad(26 * stance + shake))
		out.WingR = CFrame.Angles(0, rad(10 * stance), rad(-26 * stance - shake))
		out.FootL = CFrame.Angles(rad(-8 * stance), 0, 0)
		out.FootR = CFrame.Angles(rad(-8 * stance), 0, 0)
		extras.brace, extras.crest = stance, stance
	elseif slot == "F" then
		-- Rear up, one deep peck, then cock the head to listen for the echo (part 2) and hop as the pit spits (part 3).
		local w = r - info.windupAt
		local rear = ramp(t, info.windupAt, r - 0.04) * (1 - ramp(t, r - 0.04, r))
		local _, hit = peck(t, r, w, 0.42)
		local parts = info.parts or {}
		local echoAt = parts[2] and parts[2].at or r + 0.4
		local spitAt = parts[3] and parts[3].at or r + 0.85
		local listen = ramp(t, r + 0.12, echoAt - 0.05) * (1 - ramp(t, echoAt, echoAt + 0.18))
		local hop = ramp(t, spitAt - 0.1, spitAt) * (1 - ramp(t, spitAt, spitAt + 0.3))
		out.Body = CFrame.new(0, 0.45 * rear + 0.5 * hop - 0.3 * hit, 0.25 * rear - 0.45 * hit)
			* CFrame.Angles(rad(22 * rear - 26 * hit), 0, rad(6 * listen))
		out.Head = CFrame.Angles(rad(42 * rear - 72 * hit + 8 * listen), rad(12 * listen), rad(24 * listen))
		out.Tail = CFrame.Angles(rad(-12 * rear + 34 * hit + 10 * hop), 0, 0)
		out.Crest = CFrame.Angles(rad(30 * rear + 12 * listen), 0, 0)
		out.WingL = CFrame.Angles(0, 0, rad(30 * rear + 22 * hop))
		out.WingR = CFrame.Angles(0, 0, rad(-30 * rear - 22 * hop))
		extras.brace, extras.crest = hit, rear
	elseif slot == "R" then
		-- Two pecks at right angles (the body twists a quarter between them), then a flared double tap for the grid.
		local strikes = HaildrumCast.Strikes("R", beat, info)
		local d1, h1 = peck(t, strikes[1], strikes[1] - info.windupAt, 0.2)
		local d2, h2 = peck(t, strikes[2], 0.2, 0.2)
		local d3, h3 = peck(t, strikes[3], 0.2, 0.34)
		local twist = ramp(t, strikes[1] + 0.05, strikes[2] - 0.05) * (1 - ramp(t, strikes[2] + 0.1, strikes[3] - 0.04))
		local flare = ramp(t, strikes[2] + 0.1, strikes[3]) * (1 - ramp(t, strikes[3] + 0.2, tail))
		local draw, hit = math.max(d1, d2, d3), math.max(h1, h2, h3)
		out.Body = CFrame.new(0, -0.2 * hit + 0.4 * flare * (1 - h3), -0.3 * hit) * CFrame.Angles(rad(8 * draw - 18 * hit), rad(-34 * twist), 0)
		out.Head = CFrame.Angles(rad(24 * draw - 56 * hit), rad(-20 * twist), 0)
		out.Tail = CFrame.Angles(rad(28 * hit), rad(20 * twist), 0)
		out.Crest = CFrame.Angles(rad(30 * flare), 0, 0)
		out.WingL = CFrame.Angles(0, 0, rad(46 * flare))
		out.WingR = CFrame.Angles(0, 0, rad(-46 * flare))
		extras.brace, extras.crest = hit, flare
	elseif slot == "Q" then
		-- Hunker, spread the wings, brace the tail and hammer until the head is a blur; the floor glows under it.
		local strikes = HaildrumCast.Strikes("Q", beat, info)
		local draw, hit = pecks(t, strikes, 0.03, 0.04)
		local parts = info.parts or {}
		local last = parts[#parts] and parts[#parts].at or (r + 2.25)
		local stance = ramp(t, info.windupAt, info.windupAt + 0.35) * (1 - ramp(t, last + 0.15, last + 0.6))
		local speed = ramp(t, info.windupAt + 0.2, r) * (1 - ramp(t, last - 0.1, last))
		local final = ramp(t, last - 0.18, last - 0.03) * (1 - ramp(t, last, last + 0.4))
		local amp = 30 * (1 - 0.35 * speed)
		out.Body = CFrame.new(0, -0.35 * stance + 0.35 * final, -0.3 * stance) * CFrame.Angles(rad(-18 * stance + 14 * final), 0, 0)
		out.Head = CFrame.Angles(rad(amp * (draw * 0.7 - hit) + 40 * final - 30 * final * hit), 0, 0)
		out.Tail = CFrame.Angles(rad(36 * stance), 0, 0)
		out.Crest = CFrame.Angles(rad(34 * stance), 0, 0)
		local quiver = sin(t * 95) * 5 * stance
		out.WingL = CFrame.Angles(0, rad(-20 * stance), rad(58 * stance + quiver))
		out.WingR = CFrame.Angles(0, rad(20 * stance), rad(-58 * stance - quiver))
		out.FootL = CFrame.Angles(rad(-12 * stance), 0, 0)
		out.FootR = CFrame.Angles(rad(-12 * stance), 0, 0)
		extras.blur = speed * stance
		extras.brace, extras.crest = stance, stance
	end

	if settle < 1 then
		for name, cf in out do
			out[name] = identity:Lerp(cf, settle)
		end
	end
	return out, extras
end

local AVATAR_ZERO = table.freeze({})

-- Avatar performance (manual cast). The avatar carries the woodpecker's rhythm in its fists: knuckle raps for the
-- string, a two-fist drum roll for E, an overhead hammer for F, two crossing raps for R and a blurring double drum
-- for Q. R15 joints only; R6 avatars keep their idle.
function HaildrumCast.Avatar(slot: string, beat: number?, info, t: number): { [string]: CFrame }
	local r = info.releaseAt
	local tail = info.tailUntil
	if t < info.windupAt - 0.05 or t > tail + 0.2 then
		return AVATAR_ZERO :: any
	end
	local out: { [string]: CFrame } = {}
	local settle = 1 - ramp(t, tail - 0.25, tail + 0.15)
	if slot == "M1" then
		local b = beat or 1
		local draw, hit = peck(t, r, r - info.windupAt, if b == 4 then 0.3 else 0.2)
		local left = b == 2
		local arm = (if b == 4 then 150 else 120) * draw + 28 * hit
		local shoulder = if left then "LeftShoulder" else "RightShoulder"
		local elbow = if left then "LeftElbow" else "RightElbow"
		out[shoulder] = CFrame.Angles(rad(arm), 0, rad((if left then -1 else 1) * 10 * draw))
		out[elbow] = CFrame.Angles(rad(70 * draw + 10 * hit), 0, 0)
		out.Waist = CFrame.Angles(rad(8 * draw - 24 * hit), rad((if left then -1 else 1) * (if b == 1 then 18 else 6) * (draw + hit)), 0)
		if b == 4 then
			out.LeftShoulder = CFrame.Angles(rad(150 * draw + 28 * hit), 0, 0)
			out.LeftElbow = CFrame.Angles(rad(70 * draw + 10 * hit), 0, 0)
		end
	elseif slot == "E" then
		local strikes = HaildrumCast.Strikes("E", beat, info)
		local stance = envelope(t, info, (info.parts and info.parts[3] and info.parts[3].at or r + 0.3) + 0.15, 0.35)
		local odd, even = {}, {}
		for i, at in strikes do
			table.insert(if i % 2 == 1 then odd else even, at)
		end
		local dR, hR = pecks(t, odd, 0.06, 0.07)
		local dL, hL = pecks(t, even, 0.06, 0.07)
		out.RightShoulder = CFrame.Angles(rad(stance * (40 + 50 * dR - 20 * hR)), 0, 0)
		out.LeftShoulder = CFrame.Angles(rad(stance * (40 + 50 * dL - 20 * hL)), 0, 0)
		out.RightElbow = CFrame.Angles(rad(stance * (60 * dR + 20)), 0, 0)
		out.LeftElbow = CFrame.Angles(rad(stance * (60 * dL + 20)), 0, 0)
		out.Waist = CFrame.Angles(rad(-30 * stance), 0, 0)
		out.Neck = CFrame.Angles(rad(-10 * stance), 0, 0)
	elseif slot == "F" then
		local w = r - info.windupAt
		local draw, hit = peck(t, r, w, 0.4)
		local parts = info.parts or {}
		local echoAt = parts[2] and parts[2].at or r + 0.4
		local listen = ramp(t, r + 0.12, echoAt - 0.05) * (1 - ramp(t, echoAt, echoAt + 0.18))
		for _, side in { "Right", "Left" } do
			out[side .. "Shoulder"] = CFrame.Angles(rad(165 * draw + 20 * hit), 0, 0)
			out[side .. "Elbow"] = CFrame.Angles(rad(40 * draw), 0, 0)
		end
		out.Waist = CFrame.Angles(rad(12 * draw - 34 * hit), 0, 0)
		out.Neck = CFrame.Angles(rad(-8 * hit), 0, rad(22 * listen))
	elseif slot == "R" then
		local strikes = HaildrumCast.Strikes("R", beat, info)
		local d1, h1 = peck(t, strikes[1], strikes[1] - info.windupAt, 0.2)
		local d2, h2 = peck(t, strikes[2], 0.2, 0.2)
		local d3, h3 = peck(t, strikes[3], 0.2, 0.32)
		out.RightShoulder = CFrame.Angles(rad(130 * math.max(d1, d3) + 25 * math.max(h1, h3)), 0, rad(20 * d1))
		out.LeftShoulder = CFrame.Angles(rad(130 * math.max(d2, d3) + 25 * math.max(h2, h3)), 0, rad(-20 * d2))
		out.RightElbow = CFrame.Angles(rad(60 * math.max(d1, d3)), 0, 0)
		out.LeftElbow = CFrame.Angles(rad(60 * math.max(d2, d3)), 0, 0)
		out.Waist = CFrame.Angles(rad(-22 * math.max(h1, h2, h3)), rad(24 * d1 - 24 * d2), 0)
	elseif slot == "Q" then
		local strikes = HaildrumCast.Strikes("Q", beat, info)
		local parts = info.parts or {}
		local last = parts[#parts] and parts[#parts].at or (r + 2.25)
		local stance = ramp(t, info.windupAt, info.windupAt + 0.35) * (1 - ramp(t, last + 0.15, last + 0.6))
		local odd, even = {}, {}
		for i, at in strikes do
			table.insert(if i % 2 == 1 then odd else even, at)
		end
		local dR, hR = pecks(t, odd, 0.03, 0.04)
		local dL, hL = pecks(t, even, 0.03, 0.04)
		local final = ramp(t, last - 0.25, last - 0.03) * (1 - ramp(t, last, last + 0.4))
		out.RightShoulder = CFrame.Angles(rad(stance * (35 + 40 * dR - 15 * hR) + 120 * final), 0, 0)
		out.LeftShoulder = CFrame.Angles(rad(stance * (35 + 40 * dL - 15 * hL) + 120 * final), 0, 0)
		out.RightElbow = CFrame.Angles(rad(stance * (45 * dR + 25)), 0, 0)
		out.LeftElbow = CFrame.Angles(rad(stance * (45 * dL + 25)), 0, 0)
		out.Waist = CFrame.Angles(rad(-42 * stance + 20 * final), 0, 0)
		out.Neck = CFrame.Angles(rad(-14 * stance), 0, 0)
	end
	if settle < 1 then
		for name, cf in out do
			out[name] = identity:Lerp(cf, settle)
		end
	end
	return out
end

return HaildrumCast
