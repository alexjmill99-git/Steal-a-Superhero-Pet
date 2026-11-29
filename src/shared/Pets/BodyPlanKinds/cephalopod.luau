-- BodyPlanPose motion kind 'cephalopod': function(p, state, input, add). Owner: claude-pilot-cephalopod-1129 (S28).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local smooth = Core.smooth
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Bone names follow bodyplans/cephalopod.json: Body (crown, head and mantle), Arm1..4{S} (inner
-- half) and ArmTip1..4{S} (outer half to the curl), plus species region bones (S28: Siphon).
-- L = -X (anatomical left), front -Z. Pair 1 is the front pair.
--
-- Bones are model-aligned (convert_rig writes positions only), so each arm moves about its own
-- axes, taken from its rest azimuth (profile arms[n].azimuth_deg: 0 = straight forward, 90 = out
-- to the side, 180 = straight back), measured from the rig and authored for L; R mirrors in x.
--   lift  : rotation about dir x up   (+ raises the arm)
--   sweep : rotation about Y           (+ swings the arm back toward +Z on both sides)
--   curl  : ArmTip rotation about the same lift axis (+ curls the tip up and over)
--
-- Travel is the v185 benchmark's jet and glide: the first jet.frac of each cycle is a pulse in
-- which every arm sweeps back and lifts together while Body surges forward and pitches nose-down;
-- the glide eases the arms open while the tips trail (softer ArmTip springs give the lag).
-- Idle: a hood breath (Body rise and pitch) while each arm explores on its own phase.
-- Turn: inside arms gather, outside arms reach, Body leans in, the rear pairs trail.

local UP = Vector3.yAxis

local function armDir(azimuthDeg, side)
	local a = rad(azimuthDeg)
	local x = -math.sin(a) -- L arms point toward -X
	if side == "R" then
		x = -x
	end
	return Vector3.new(x, 0, -math.cos(a))
end

-- Jet pulse over one travel cycle: a quick rise and fall in the first jetFrac, zero in the glide.
local function jetPulse(phase, jetFrac)
	local u = (phase / tau) % 1
	if u >= jetFrac then
		return 0, (u - jetFrac) / (1 - jetFrac)
	end
	return math.sin(math.pi * u / jetFrac), 0
end

local function cephalopod(p, state, input, add)
	local m = p.mantle or {}
	local j = p.jet or {}
	local e = p.explore or {}
	local tn = p.turn or {}
	local f, load, release, now = input.travel, input.load, input.release, input.now
	local cast = input.cast
	local plant = 1 - math.max(load, release)
	local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 3.0))
	local turn = math.clamp(state.turn / (tn.full_rate or 3), -1, 1)
	local quiet = f < 0.15 and not cast
	local acc = accent(p, state, now, quiet)

	local pulse, glide = jetPulse(state.phase, j.frac or 0.3)
	local jet = pulse * f * plant
	local idle = (1 - f) * plant

	-- Body: hood breath at rest, surge and nose-down pitch on each jet, lean into turns.
	local surge = j.surge or 0.18
	local rise = ((p.breath and p.breath.amp) or 0.04) * listen * idle + surge * jet
	local body = offset({ 0, rise, -surge * 0.6 * jet }) * castBody(cast, load, release)
	local pitch = (m.breath_pitch_deg or 3) * listen * idle + (j.pitch_deg or -10) * jet
	add("Body", body * CFrame.Angles(rad(pitch), 0, rad(-(tn.lean_deg or 8) * turn)))

	local gather, reach = tn.gather_deg or 16, tn.reach_deg or 12
	for n = 1, 4 do
		local arm = (p.arms and p.arms[n]) or { azimuth_deg = 22.5 + (n - 1) * 45 }
		local gain = arm.gain or 1
		for _, side in { "L", "R" } do
			local mir = if side == "L" then 1 else -1
			local dir = armDir(arm.azimuth_deg, side)
			local liftAxis = dir:Cross(UP).Unit

			-- Idle exploration: each arm on its own phase so no two move together.
			local ph = now * tau / (e.period_s or 3.0) + n * 1.7 + (if side == "R" then 0.9 else 0)
			local lift = (e.lift_deg or 7) * math.sin(ph) * idle
			local sweep = (e.sweep_deg or 6) * math.sin(ph * 0.73 + 0.4) * idle
			local curl = (e.tip_deg or 12) * math.sin(ph - 0.8) * idle

			-- Jet: all arms sweep back and lift together, tips flatten. Glide: arms trail slightly
			-- back and the tips curl after them as they ease open (a bump peaking mid-glide).
			local g = smooth(glide)
			lift += (j.lift_deg or 14) * jet * gain
			sweep += (j.sweep_deg or 28) * jet * gain + (j.trail_deg or 10) * f * (1 - glide) * plant
			curl += (j.tip_deg or -18) * jet + (j.glide_tip_deg or 16) * f * g * (1 - g) * 4 * plant

			-- Turn (turn > 0 = left turn): L arms are inside and gather, R arms outside and reach.
			-- Rear pairs trail the turn a little more (they sweep against it).
			local inside = turn * mir
			if inside > 0 then
				lift += gather * inside
				sweep -= gather * 0.5 * inside
				curl += 10 * inside
			else
				lift += reach * inside -- inside < 0 lowers the outside arms
				sweep += reach * 0.5 * inside
			end
			if n >= 3 then
				sweep += (tn.rear_trail_deg or 8) * turn * mir
			end

			add(
				"Arm" .. n .. side,
				CFrame.fromAxisAngle(UP, rad(sweep * mir)) * CFrame.fromAxisAngle(liftAxis, rad(lift))
			)
			add("ArmTip" .. n .. side, CFrame.fromAxisAngle(liftAxis, rad(curl)))
		end
	end

	-- Siphon: a slow aim drift at rest, and it trails back against each jet.
	local s = p.siphon
	if s then
		add(
			"Siphon",
			CFrame.Angles(
				rad((s.idle_pitch_deg or 6) * math.sin(now * 0.9) * idle + (s.jet_pitch_deg or -12) * jet),
				rad((s.idle_yaw_deg or 8) * math.sin(now * 0.6 + 1) * idle + (s.turn_yaw_deg or 12) * turn),
				0
			)
		)
	end

	finish(p, add, { listen = listen * plant, step = pulse, travel = f, idle = 1 - f, accent = acc })
end

return cephalopod
