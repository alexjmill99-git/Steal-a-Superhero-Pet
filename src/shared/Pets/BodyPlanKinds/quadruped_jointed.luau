-- BodyPlanPose motion kind 'quadruped_jointed': function(p, state, input, add). Owner: claude-pilot-quadruped_jointed-1129 (S04).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local rad = Core.rad
local finish = Core.finish
local quadrupedCore = Core.quadrupedCore

-- Tripo quadruped limbs carry three game segments (Front, FrontLower, FrontPaw; same for
-- Hind). The upper segment strides like the v1 quadruped. While a foot swings forward the
-- lower segment folds and the paw curls, then both straighten for the plant; at the end
-- of stance the paw rolls off the toe. Signs are profile numbers, authored for L.
local function quadrupedJointed(p, state, input, add)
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
		local flat = g.paw_flat or 0
		local frontLower = (g.front_lower_flex_deg or -38) * frontLift
			- (g.front_stance_comp or 0) * frontUpper * frontStance
		local hindLower = (g.hind_lower_flex_deg or 34) * hindLift - (g.hind_stance_comp or 0) * hindUpper * hindStance
		add("FrontLower" .. side, CFrame.Angles(rad(frontLower), 0, 0))
		add(
			"FrontPaw" .. side,
			CFrame.Angles(
				rad(
					(g.front_paw_flex_deg or -30) * frontLift
						+ (g.front_toe_off_deg or 14) * frontPush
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
					(g.hind_paw_flex_deg or -26) * hindLift
						+ (g.hind_toe_off_deg or 16) * hindPush
						- flat * (hindUpper + hindLower) * hindStance
				),
				0,
				0
			)
		)
	end
	finish(p, add, signals)
end

return quadrupedJointed
