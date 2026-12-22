-- BodyPlanPose motion kind 'sprawler': function(p, state, input, add). Owner: claude-pilot-sprawler-1129 (S07).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Sprawler (claude-pilot-sprawler-1129, S07 Switchstep). Sprawling diagonal trot with a
-- lateral spine wave. Drop-in for KINDS.sprawler in src/shared/Pets/BodyPlanPose.luau
-- (uses the file's locals: tau, rad, offset, accent, castBody, finish).
--
-- Phase: FrontL and HindR are fully forward at sin(phase) = 1 and swing forward while
-- cos(phase) > 0; FrontR and HindL run in antiphase.
-- Limbs stick out sideways, so fore-aft swing is yaw and foot lift is roll. For an L limb
-- (at -X) negative yaw moves the foot forward and negative roll lifts it; R mirrors yaw
-- and roll (m = -1), as everywhere in this file.
-- Spine: Body (pelvis) and Chest (shoulder girdle) yaw in opposition, so the trunk bends
-- in a C whose convex side is the side whose forelimb reaches forward. Head counter-yaws
-- by head_hold of the chest's world yaw so the gaze stays on the heading. Tail1..Tail4
-- carry a travelling wave lagging the pelvis by tail_lag_rad per segment.
-- Profile block `sprawl` (all optional; defaults below = sprawler.json pose.defaults).
-- Emits signals `step`, `wave` (pelvis wave, -1..1) and `tail` (tail-tip wave) for secondaries.
local function sprawler(p, state, input, add)
	local g = p.sprawl or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local amp = f * plant
	local s, c = math.sin(state.phase), math.cos(state.phase)
	local listen = math.sin(now * tau / (p.breath.period_s or 2.8))
	local turn = math.clamp(state.turn / (p.turn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	-- Trunk: C bend, slight roll toward the planted diagonal, small bob at each footfall.
	local pelvis = (g.pelvis_yaw_deg or 9) * s * amp
	local chestWorld = -(g.chest_yaw_deg or 11) * s * amp + (p.turn.chest_lead_deg or 10) * turn
	local roll = (g.trunk_roll_deg or 3) * c * amp
	local bob = (p.bob.travel or 0.03) * math.abs(c) * amp
	local body = offset({ 0, p.breath.amp * listen * plant - bob, 0 }) * castBody(cast, load, release)
	add("Body", body * CFrame.Angles(0, rad(pelvis), rad(roll - (p.turn.lean_deg or 0) * turn * (0.4 + 0.6 * f))))
	add("Chest", CFrame.Angles(0, rad(chestWorld - pelvis), rad(-roll * 0.6)))
	local hold = g.head_hold or 0.7
	local cock = (g.idle_head_cock_deg or 6) * math.sin(now * tau / (g.idle_head_period_s or 3.7)) * (1 - f)
	add("Head", CFrame.Angles(0, rad(-hold * chestWorld + (p.turn.head_lead_deg or 14) * turn), rad(cock)))

	-- Limbs: yaw swing, roll lift, lower segment tucks in the swing, hand stays level,
	-- toe-off at the end of stance.
	local level = g.paw_level or 0.8
	for _, side in { "L", "R" } do
		local m = if side == "L" then 1 else -1
		local fwdF = s * m -- FrontL forward at +1; FrontR antiphase
		local swingF = math.max(0, c * m) -- moving forward
		local fwdH = -s * m -- HindL antiphase with FrontL (HindR pairs with FrontL)
		local swingH = math.max(0, -c * m)
		local function limb(prefix, fwd, swing, swingDeg, liftDeg, tuckDeg)
			local yaw = -swingDeg * fwd * amp
			local lift = -liftDeg * swing * amp
			local tuck = tuckDeg * swing * amp
			local push = math.max(0, -fwd) * (1 - swing) * amp -- late stance: foot behind, planted
			add(prefix .. side, CFrame.Angles(0, rad(m * yaw), rad(m * lift)))
			add(prefix .. "Lower" .. side, CFrame.Angles(0, 0, rad(m * tuck)))
			-- Keep the palm flat: undo most of the upper+lower roll; roll the toes off in late stance.
			add(
				prefix .. "Paw" .. side,
				CFrame.Angles(rad(-(g.toe_off_deg or 14) * push), rad(-m * yaw * 0.5), rad(-m * level * (lift + tuck)))
			)
		end
		limb("Front", fwdF, swingF, g.front_swing_deg or 34, g.front_lift_deg or 22, g.front_lower_tuck_deg or 18)
		limb("Hind", fwdH, swingH, g.hind_swing_deg or 30, g.hind_lift_deg or 18, g.hind_lower_tuck_deg or 16)
	end

	-- Tail: travelling wave behind the pelvis while moving, slow sway at rest, counter-swing in turns.
	local tailYaw = g.tail_yaw_deg or { 10, 14, 18, 22 }
	local lag = g.tail_lag_rad or 0.7
	local idleSway = (g.tail_idle_yaw_deg or 6) * (1 - f)
	local counter = (p.turn.tail_counter_deg or 12) * turn
	local tip = 0
	for i = 1, 4 do
		local w = math.sin(state.phase - i * lag)
		local idle = math.sin(now * tau / (g.tail_idle_period_s or 4.2) - i * 0.5)
		local yaw = (tailYaw[i] or 0) * w * amp + idleSway * idle * (i / 4) - counter * (if i <= 2 then 0.6 else 0.25)
		add("Tail" .. i, CFrame.Angles(0, rad(yaw), 0))
		tip = w
	end

	-- Gill fans and jaw (claude-batch-b03-sprawler-1129, S16 Verdigris). Optional region bones
	-- GillL/GillR and Jaw, driven only when the profile has `sprawl.gill` / `sprawl.jaw`.
	-- Idle: the two fans lift one after the other (right lags left by `stagger` of a period) and
	-- tuck back on the exhale. Travel: they sweep back and flutter behind the pelvis wave. Turn:
	-- the inside fan tilts up so its blades clear the forefoot reaching forward. The blades point
	-- back from a root at the front, so pitch < 0 lifts their tips (roll < 0 on L helps lift) and
	-- yaw > 0 folds an L fan in. Jaw pitch < 0 opens the mouth.
	local gill = g.gill
	if gill and gill.branches then
		-- Branched external gills (claude-batch-stuck4-1210-s46, S46 Mendgill): three bones per cheek, listed in
		-- `branches` with `spread` (-1 upper, 0 middle, 1 lower). Idle: the fan opens and closes, the branches ripple
		-- one after the other and the cheeks run half a stagger apart. Travel: they sweep back and flutter. Turn: the
		-- inside fan flares toward the new heading. For an L branch roll < 0 lifts a sideways stalk and yaw > 0 folds it back.
		local period = gill.period_s or 3.2
		for _, side in { "L", "R" } do
			local m = if side == "L" then 1 else -1
			local base = now * tau / period - (if side == "L" then 0 else (gill.stagger or 0.2) * tau)
			local inside = math.max(0, turn * m)
			for i, branch in gill.branches do
				local wave = math.sin(base - (i - 1) * (gill.branch_lag_rad or 0.9))
				local open = (0.5 + 0.5 * math.sin(base)) * (1 - f)
				local flutter = math.sin(state.phase - (gill.travel_lag_rad or 1.1) - (i - 1) * 0.8 - (if side == "L" then 0 else math.pi))
				local roll = branch.spread * (gill.idle_splay_deg or 8) * open + (gill.idle_wave_deg or 4) * wave * (1 - f)
				local yaw = -(gill.idle_flare_deg or 6) * open
					+ ((gill.travel_sweep_deg or 12) + (gill.travel_flutter_deg or 6) * flutter) * amp
					- (gill.turn_flare_deg or 12) * inside
				local pitch = (gill.travel_flutter_deg or 6) * 0.5 * flutter * amp
				add(branch.bone .. side, CFrame.Angles(rad(pitch), rad(m * yaw), rad(m * roll)))
			end
		end
	elseif gill then
		local period = gill.period_s or 3.2
		for _, side in { "L", "R" } do
			local m = if side == "L" then 1 else -1
			local at = now * tau / period - (if side == "L" then 0 else (gill.stagger or 0.3) * tau)
			local rise = math.max(0, math.sin(at)) * (1 - f)
			local exhale = math.max(0, -listen) * (1 - f)
			local flutter = math.sin(state.phase - (gill.travel_lag_rad or 1.1) * 1 + (if side == "L" then 0 else math.pi))
			local lift = -(gill.idle_lift_deg or 10) * rise - (gill.turn_lift_deg or 14) * math.max(0, turn * m)
			local fold = (gill.idle_tuck_deg or 8) * exhale
				+ ((gill.travel_sweep_deg or 10) + (gill.travel_flutter_deg or 6) * flutter) * amp
			add("Gill" .. side, CFrame.Angles(rad(lift), rad(m * fold), rad(m * lift * 0.5)))
		end
	end
	local jaw = g.jaw
	if jaw then
		local open = (jaw.idle_open_deg or 4) * math.max(0, listen) * (1 - f) + (jaw.travel_open_deg or 2) * math.abs(s) * amp
		add("Jaw", CFrame.Angles(rad(-open), 0, 0))
	end

	finish(p, add, {
		listen = listen * plant,
		step = s,
		travel = f,
		idle = 1 - f,
		accent = acc,
		wave = s * amp,
		tail = tip * amp,
	})
end

return sprawler
