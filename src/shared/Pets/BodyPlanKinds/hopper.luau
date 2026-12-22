-- BodyPlanPose motion kind 'hopper': function(p, state, input, add). Owner: claude-pilot-hopper-1129 (S11).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Hopper (claude-pilot-hopper-1129, S11 Fogglass). One cycle = one hop, h = phase / tau:
-- crouch 0-0.30, push 0.16-0.46 (thigh, shank, long foot unfold in sequence), air 0.30-0.74,
-- forelimb catch 0.62-0.90, settle to crouch. Numbers come from the profile `hop` block.
-- Adds signals `air` and `land` for secondary layers; drives Throat only if `throat` is set.
local function hopWindow(h, a, b)
	if h <= a or h >= b then
		return 0
	end
	return math.sin(math.pi * (h - a) / (b - a))
end
local function hopper(p, state, input, add)
	local g = p.hop or {}
	local hl = g.hind or {}
	local fl = g.front or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local h = state.phase / tau
	local plant = 1 - math.max(load, release)
	local amp = f * plant
	local listen = math.sin(now * tau / (p.breath.period_s or 2.4))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	local crouch = hopWindow(h, 0.0, 0.30)
	local push = hopWindow(h, 0.16, 0.40)
	local air = hopWindow(h, 0.30, 0.74)
	local catch = hopWindow(h, 0.62, 0.90)

	-- Body: arc over the air window, sink in the crouch and the catch; nose up on the push,
	-- nose down into the catch. Turns yaw the body into the turn mid-air (pivot hop).
	-- push_lift (default 0) raises the body as the legs extend, so long-footed species stay on
	-- the floor until the hop leaves it (S26).
	local rise = (g.height or 0.45) * air
		- (g.crouch_drop or 0.10) * (crouch + 0.8 * catch)
		+ (g.push_lift or 0) * push
	local pitch = (g.launch_pitch_deg or 12) * push + (g.land_pitch_deg or -10) * catch
	local body = offset({ 0, p.breath.amp * listen * (1 - f) * plant + rise * amp, 0 })
	body *= castBody(cast, load, release)
	local yawLead = (g.turn_yaw_deg or 8) * turn * air * f
	local lean = -(p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f)
	add("Body", body * CFrame.Angles(rad(pitch * amp), rad(yawLead), rad(lean)))

	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1 -- yaw and roll mirror; pitch does not
		local trail = (hl.trail_deg or -20) * air
		-- *_catch_deg (default 0) folds the legs again under the landing drop (S26).
		local thigh = (hl.thigh_fold_deg or 14) * crouch
			+ (hl.thigh_push_deg or -38) * hopWindow(h, 0.16, 0.38)
			+ (hl.thigh_catch_deg or 0) * catch
		local shank = (hl.shank_fold_deg or -12) * crouch
			+ (hl.shank_push_deg or 46) * hopWindow(h, 0.19, 0.42)
			+ (hl.shank_catch_deg or 0) * catch
		local foot = (hl.foot_fold_deg or 8) * crouch
			+ (hl.foot_push_deg or -40) * hopWindow(h, 0.22, 0.46)
			+ (hl.foot_catch_deg or 0) * catch
		local splay = (hl.splay_deg or 6) * push
		add("Hind" .. side, CFrame.Angles(rad((thigh + trail) * amp), 0, rad(m * splay * amp)))
		add("HindLower" .. side, CFrame.Angles(rad(shank * amp), 0, 0))
		add("HindPaw" .. side, CFrame.Angles(rad((foot - 0.6 * trail) * amp), 0, 0))

		local reach = (fl.reach_deg or 30) * hopWindow(h, 0.40, 0.72)
		local absorb = (fl.absorb_deg or -28) * catch
		local spread = (fl.catch_paw_deg or 18) * catch
		add("Front" .. side, CFrame.Angles(rad((reach + (fl.push_deg or -10) * push) * amp), 0, 0))
		add("FrontLower" .. side, CFrame.Angles(rad((absorb - 0.5 * reach) * amp), 0, 0))
		add("FrontPaw" .. side, CFrame.Angles(rad((spread - 0.4 * reach) * amp), 0, 0))
	end

	-- Head counters part of the body pitch so the eyes stay level, and leads turns.
	add("Head", CFrame.Angles(rad(-(g.head_level or 0.6) * pitch * amp), rad((p.turn.head_lead_deg or 0) * turn), 0))
	-- Throat pulse at rest (expression rule), only when the species adds a Throat region bone.
	if p.throat then
		local pulse = math.max(0, math.sin(now * tau / (p.throat.period_s or 1.1)))
		add("Throat", offset({ 0, -(p.throat.drop or 0.03) * pulse * (1 - f), 0 }))
	end
	finish(p, add, {
		listen = listen * plant,
		step = math.sin(state.phase),
		travel = f,
		idle = 1 - f,
		accent = acc,
		air = air * f,
		land = catch * f,
		-- push and turn are read only by profiles whose secondary layers name them (S26's tail
		-- counterweight); a profile without such a layer moves exactly as before.
		push = push * f,
		turn = turn,
	})
end

return hopper
