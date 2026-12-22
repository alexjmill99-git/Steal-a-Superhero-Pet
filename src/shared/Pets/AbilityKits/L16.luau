-- L16 Foilwing: green darner dragonfly, Tier 2, Rapid tempo, foil gold and iridescent green. Power: strobe flashes.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("L16 Foilwing").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids and names keep the legacy L16 moves (ExtendedRosterCombatMoves L16 and PetMoveNames already carry the roster
-- names), so no B-moves patch ships with this kit.
-- Times are seconds; the Rapid class multiplies cooldown and damage by 0.7 (AbilityMechanics/Tempo).
-- Numbers are "proposal: L16" unless tagged; damage sums follow the legacy L16 rows (ExtendedRosterCombatMoves L16:
-- M1 1.02 per beat, E 1.825 x 2 = 3.65, F 1.9, R 1.15 x 2 = 2.3, Q 4.65) so damage per minute holds at today's values.
--
-- Hook, Strobe (visual, no server op; lead registry row "none expected"): its four wings beat out of phase and it
-- attacks in flashes. Enemies see it only on the flash, so each flash is a new angle. Every M1 beat is a Blink: the
-- server lands it `behind` studs past the target on the caster-target line (CasterMovement.Plan), so the four beats
-- land alternately on the far and near side at four distances; each beat's footprint is anchored at the landing and
-- turned 180 degrees so it opens back through the target. Built differently (lead ruling 2 Dec 09:55): the kit says
-- "a new spot round the target"; the server Blink lands on the caster-target line.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- One Blink per M1 beat: distance + behind >= the M1 reach (26), so a target in reach is always crossed.
local function blink(behind)
	return { kind = "Blink", distance = 22, behind = behind, duration = 0.05, start = 0 }
end

-- Q corners: the dragonfly is caught at the four corners of a square 42 across standing over the target and leaning back
-- (the exposure frame faces the follow camera; the client leans it 28-58 degrees so its top stays in the follow camera's
-- frame where it can). Each flash strikes the floor under its corner: the bottom pair over forward -3, the top pair over
-- forward +24 (the plan position at the nominal 41 degree lean), sides +-21.
local H = 21
local function corner(at, forward, side)
	return { token = "D-S", anchor = "target", forward = forward, side = side, at = at, damage = 0.1 }
end

return {
	id = "L16",
	name = "Foilwing",
	tempo = "Rapid", -- roster-3
	rarityTier = 2, -- roster-3: Tier 2 (a second set piece on E; ground residue lasts 4 s)
	residue = "energy",
	palette = {
		core = c(246, 255, 226), -- white-hot with a green-gold cast
		saturated = c(52, 214, 84), -- iridescent green (the darner's thorax); r1: was 40,222,132, which read cyan/teal
		dark = c(18, 70, 50), -- deep bottle green (alpha haze behind energy, the Q's dark value); not near-black
		complement = c(255, 204, 72), -- foil gold (wing cuts, silhouette line work)
	},
	hook = {
		name = "Strobe",
		description = "Its four wings beat out of phase and it attacks in flashes. Enemies see it only on the flash, so each flash is a new angle.",
	},
	rows = {
		M1 = {
			id = "L16WingSpark",
			name = "Wing spark",
			archetype = "BLINK",
			reach = 26, -- design: M1 reach 22-30
			-- Four flashes. In each it is in a new spot by the target with a thin wing-cut 10 tall (roster). Every beat
			-- its own token (Combos rule): fan, wider fan, short lane back through the target, disc on the target.
			beats = {
				-- 1: far side, a rising diagonal cut across the fan, 10 tall.
				{ archetype = "BLINK", movement = blink(6), footprint = { token = "F-S", anchor = "moveEnd", turn = 180 }, windup = 0.14, travel = 0.03, tail = 0.3, damage = 0.9, cooldown = 0.42 },
				-- 2: near side, the opposite diagonal across the wider fan, 11 tall.
				{ archetype = "BLINK", movement = blink(8), footprint = { token = "F-M", scale = 0.85, anchor = "moveEnd", turn = 180 }, windup = 0.14, travel = 0.03, tail = 0.3, damage = 0.9, cooldown = 0.42 },
				-- 3: far side, a long level wing-cut running back through the target down a short lane, 10 tall.
				{ archetype = "BLINK", movement = blink(5), footprint = { token = "L-S", scale = 0.85, anchor = "moveEnd", turn = 180 }, windup = 0.14, travel = 0.03, tail = 0.3, damage = 0.95, cooldown = 0.44 },
				-- 4 (finisher): near side, all four wings cut at once: a four-blade star 14 tall on the target, and the
				-- three earlier flash silhouettes flare again.
				{
					archetype = "BLINK",
					movement = blink(7),
					footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.18,
					travel = 0.04,
					tail = 0.42, -- gate1: anticipation share 0.229 -> 0.26
					damage = 1.45,
					cooldown = 0.6,
					verbs = { { verb = "Launch", height = 8, duration = 0.6 } },
				},
			},
		},
		E = {
			id = "L16FourWingRelay",
			name = "Four-wing relay",
			archetype = "BARRAGE",
			-- Each of the four wings fires its own flat beam in turn down the lane, overlapping into a moire pattern 20
			-- tall (roster). Each beam is a band of light 20 tall racing down the lane (parts 1-4, one per wing, each
			-- sweeping the lane); Tier 2's second set piece: two gratings lock over the target into a standing moire
			-- rosette 26 tall that bursts (part 5).
			footprint = {
				token = "MULTI",
				parts = {
					-- r1: sweeps 0.3 -> 0.55 so the four blades are in flight down the lane together (the overlap)
					{ token = "L-L", at = 0, damage = 0.19, sweep = { duration = 0.55 } },
					{ token = "L-L", at = 0.12, damage = 0.19, sweep = { duration = 0.55 } },
					{ token = "L-L", at = 0.24, damage = 0.19, sweep = { duration = 0.55 } },
					{ token = "L-L", at = 0.36, damage = 0.19, sweep = { duration = 0.55 } },
					{ token = "D-S", anchor = "target", at = 0.95, damage = 0.24, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 60, -- the lock lands on the target pack inside the 95-stud lane
			windup = 0.75, -- r1: 0.6 -> 0.75 (anticipation 0.22 -> 0.25+ with the longer sweeps and tail)
			travel = 0.05,
			tail = 1.1, -- r1: 0.9 -> 1.1 with the lock at 0.95
			damage = 3.65,
			cooldown = 18,
		},
		F = {
			id = "L16HoverFringe",
			name = "Hover fringe",
			archetype = "TOTEM",
			-- It hovers in place. Interference fringes ripple out along the floor as bright and dark rings for 3 s.
			-- Burn (roster). The dragonfly hovers over the cast point on a thin interference axis 12.5 tall; the
			-- fringes pulse out along the floor on every Burn tick.
			footprint = { token = "D-S" },
			reach = 16,
			windup = 1.05, -- gate1: 0.3 gave anticipation 0.09 of the 3.3 s cast; the column builds over the wind-up
			travel = 0.03,
			tail = 3.0, -- the fringes ripple for the Burn's 3 s (visual only, adds no hits)
			damage = 1.5,
			cooldown = 7.8,
			verbs = {
				{ verb = "Burn", duration = 3, tick = 0.5, damage = 0.07, footprint = { token = "D-S" } }, -- roster: Burn; 1.5 + 6 x 0.07 = 1.92 (legacy 1.9)
			},
		},
		R = {
			id = "L16BeatOffset",
			name = "Beat offset",
			archetype = "WAVE",
			-- Front and hind wings beat against each other. Two waves leave and their beat pattern travels the fan as
			-- pulsing bars (roster). Wave A (front wings, gold) leaves first and slower; wave B (hind wings, green) leaves
			-- 0.1 s later and faster, so the two fronts close on each other across the fan and meet at its edge.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.5, sweep = { duration = 0.45 } },
					{ token = "F-M", at = 0.1, damage = 0.5, sweep = { duration = 0.35 }, verbs = { { verb = "Push", distance = 8 } } },
				},
			},
			reach = 32,
			windup = 0.45,
			travel = 0.05,
			tail = 0.8,
			damage = 2.3,
			cooldown = 11.8,
		},
		Q = {
			id = "L16SunfoilExposure",
			name = "Sunfoil exposure",
			archetype = "TIME",
			-- Four camera flashes, each a full impact frame. In each the dragonfly is caught in a different place over the
			-- field, 25 studs up (the corners of a square whose centre hangs 25 up), wings frozen, and a gold silhouette of
			-- it stays burned on the air (parts 1-4: each flash strikes the ground under its place). After the fourth, the
			-- four silhouettes fire beams to each other, drawing a square, and the square drops as a sheet of light (part 5:
			-- the stored hits land together on the D-L under the square).
			-- Flashes 0.4 s apart: full-screen brightness changes never repeat faster than three per second.
			footprint = {
				token = "MULTI",
				parts = {
					corner(0, -3, -H), -- bottom left
					corner(0.4, 24, H), -- top right
					corner(0.8, 24, -H), -- top left
					corner(1.2, -3, H), -- bottom right
					{
						token = "D-L",
						anchor = "target",
						at = 2.2,
						damage = 0.6,
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 55, -- the square stands over the target pack; a blind cast stands it 7 ahead (55 - the parts' reach 48)
			windup = 1.4,
			travel = 0.05,
			tail = 1.85,
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}
