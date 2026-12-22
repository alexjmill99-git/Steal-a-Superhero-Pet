-- S10 Voltquill · porcupine · Tier 1 · Standard · yellow and magnet violet. Power: quill launcher.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S10 Voltquill").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S10 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client layers and the pet performance: src/client/controllers/AbilitySpecies/S10.luau (NextTen native body,
-- rigid groups re-posed at Character+2). Species Niagara: src/shared/Vfx/S10VoltquillNiagara.luau.
--
-- Hook "Lightning rods", built as written (batch 1 registry op, owner S10, approved by the lead 30 Nov): quills the
-- kit plants stay in the floor for 6 s (plant, kind "Quill"), and every move arcs to every live planted quill:
-- a 5-radius strike at each rod that leaves it standing (detonate planted="Quill" keep=true). No cap: an enemy
-- beside three rods takes three strikes. Rods planted in another zone are left untouched.
--   M1 plants a star of five per beat (plant at="ring"), E plants six along its lane (at="lane") as its third fan
--   lands, Q plants its ring of forty (at="ring", radius 23, inside D-L). `part = n` keeps an op to one MULTI part.
-- Nearest versions accepted by the lead (30 Nov): R's two banks are full-length opposing L-M sweeps that cross at
-- the middle (stun disc there) and carry on dimmer to the far ends; E adds 28-tall sky bolts onto its planted
-- quills (its sheets are 20 tall per the kit); Q's ring of 40 sits at radius 23 so rod strikes stay inside D-L.
--
-- Numbers: windup/travel/tail are seconds (T00 header). Cooldowns and damage keep the legacy S10 values
-- (RosterCombatMoves S10: M1 0.56 / 1.0, E 18 / 3.35, F 8 / 1.9, R 12 / 2.35, Q 30 / 2.35) under the Standard class.
-- Every other number (timings, verbs, part shares, rod radius and strike damage) is "proposal: S10 batch 1".

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STRIKE = { op = "detonate", planted = "Quill", keep = true, radius = 5, damage = 0.15 } -- the hook: arc to every rod
local function star(ringRadius)
	return { op = "plant", kind = "Quill", at = "ring", count = 5, ringRadius = ringRadius, lifetime = 6, radius = 5 }
end

local kit = {
	id = "S10",
	name = "Voltquill",
	power = "Quill launcher",
	tempo = "Standard",
	rarityTier = 1,
	residue = "electric",
	-- core warm white-hot; saturated volt yellow; dark deep magnet violet (alpha haze, outline shells); complement magnet
	-- violet (the Director's world dim and sky tint, and the second hue on rims and current sheets).
	palette = { core = c(255, 252, 228), saturated = c(255, 210, 36), dark = c(38, 16, 66), complement = c(136, 70, 232) },
	accent = c(168, 104, 255),
	hook = {
		name = "Lightning rods",
		description = "Its quills stay planted for 6 s. Every move arcs to every planted quill: each rod strikes the ground around it and stays standing.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Static quill",
			archetype = "BARRAGE",
			reach = 28, -- design: M1 reach 22-30 (blind casts land the star clear of the camera-to-caster line)
			-- Three back-arches. Each fires five quills that plant in a star and arc to each other; the third is bigger.
			-- Every beat has its own token or archetype (Combos rule): target star, fan star, wide finisher star.
			beats = {
				-- 1: five quills 10 tall plant in a star on the target and arc tip to tip.
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.05, tail = 0.34, damage = 1.0, cooldown = 0.56, hookOps = { STRIKE, star(6.5) } },
				-- 2: the star is thrown wide across a 120 degree fan ahead of the caster.
				{ archetype = "BARRAGE", footprint = { token = "F-S" }, windup = 0.14, travel = 0.05, tail = 0.34, damage = 1.0, cooldown = 0.56, hookOps = { STRIKE, star(5.5) } },
				-- 3 (finisher): a full arch fires five quills 13 tall in a wider star with a 15-tall bolt in the middle.
				{
					archetype = "BARRAGE",
					footprint = { token = "D-M", scale = 0.85, anchor = "target" },
					windup = 0.22,
					travel = 0.05,
					tail = 0.5,
					damage = 1.45,
					cooldown = 0.7,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { STRIKE, star(8) },
				},
			},
		},
		E = {
			name = "Arc volley",
			archetype = "BARRAGE",
			-- Three staggered fans of seven quills fly the lane; sheets of current 20 tall hang between neighbouring
			-- quills in flight. The third fan plants six quills along the lane and a bolt 28 tall drops onto each rod.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.3, sweep = { duration = 0.6 } },
					{ token = "L-L", at = 0.15, damage = 0.3, sweep = { duration = 0.6 } },
					{ token = "L-L", at = 0.3, damage = 0.4, sweep = { duration = 0.6 }, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			windup = 0.65,
			travel = 0.05,
			tail = 0.85, -- after the last fan's sweep ends (contact + 0.9): anticipation 27% of the 2.45 s cast
			damage = 3.35,
			cooldown = 18,
			hookOps = {
				{ op = "plant", kind = "Quill", at = "lane", count = 6, lifetime = 6, radius = 5, part = 3 },
				{ op = "detonate", planted = "Quill", keep = true, radius = 5, damage = 0.15, part = 3 },
			},
		},
		F = {
			name = "Induction bed",
			archetype = "ERUPT",
			-- Iron filings rise off the floor into standing spikes 14 tall along the field lines and sweep round once;
			-- the second pulse launches.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.45 },
					{ token = "D-M", anchor = "target", at = 0.5, damage = 0.55, verbs = { { verb = "Launch", height = 12, duration = 0.8 } } },
				},
			},
			reach = 46, -- a blind cast centres the bed 24 ahead, so the spikes stay off the camera-to-caster line
			windup = 0.42,
			travel = 0.06,
			tail = 0.6, -- after the launch pulse (contact + 0.5): a 1.58 s cast, anticipation 27%
			damage = 1.9,
			cooldown = 8,
			hookOps = { { op = "detonate", planted = "Quill", keep = true, radius = 5, damage = 0.15, part = 1 } },
		},
		R = {
			name = "Opposed poles",
			archetype = "WALL",
			-- Two banks of sparks 18 tall start at the lane's ends and rush together; where they meet the poles
			-- slam (stun disc), then each bank carries on, dimmer, to the far end (the server fronts run full length).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.35, sweep = { duration = 0.5 } },
					{ token = "L-M", forward = -70, turn = 180, at = 0, damage = 0.35, sweep = { duration = 0.5 } },
					{ token = "D-S", scale = 0.85, forward = 35, at = 0.25, damage = 0.3, verbs = { { verb = "Stun", duration = 1.6 } } },
				},
			},
			windup = 0.5,
			travel = 0.06,
			tail = 0.7, -- after the sweeps end (contact + 0.5): a 1.76 s cast, anticipation 28%
			damage = 2.35,
			cooldown = 12,
			hookOps = { { op = "detonate", planted = "Quill", keep = true, radius = 5, damage = 0.15, part = 3 } },
		},
		Q = {
			name = "Faraday fan",
			archetype = "CAGE",
			-- It curls and fires every quill straight up; they fall as a ring of forty spikes 20 tall round the field.
			-- One bolt drops onto the first quill and runs the whole ring; bars of lightning close overhead into a cage
			-- 45 tall; current washes across the inside twice, floor to roof; the quills burn out one by one.
			footprint = {
				token = "MULTI",
				parts = {
					-- The cage stands 21 studs ahead of the caster (the field ahead), so its ring of 20-tall spikes never closes
					-- round the follow camera, even with an enemy at the caster's feet (law 8; S35's G17 precedent); the near
					-- rods by the caster fade through the camera-cone rule.
					{ token = "RING", inner = 18, outer = 28, forward = 21, at = 0, damage = 0.25 },
					{ token = "RING", inner = 18, outer = 28, forward = 21, at = 0.35, damage = 0.15 },
					{ token = "D-L", forward = 21, at = 1.4, damage = 0.25, verbs = { { verb = "Stun", duration = 1.2 } } },
					{ token = "D-L", forward = 21, at = 2.0, damage = 0.35, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 51, -- the cage is caster-anchored 21 ahead (reach = 21 + 30)
			windup = 1.2,
			travel = 0.05, -- the forty land 0.05 s after release (burst within 0.1 s)
			tail = 1.0, -- after the second wash (contact + 2.0): a 4.25 s cast, anticipation 28%
			damage = 2.35,
			cooldown = 30,
			hookOps = {
				{ op = "plant", kind = "Quill", at = "ring", count = 40, ringRadius = 23, lifetime = 6, radius = 5, part = 1 },
				{ op = "detonate", planted = "Quill", keep = true, radius = 5, damage = 0.15, part = 2 },
			},
		},
	},
	variants = {},
}

return kit
