-- S30 Macewing (was Downburst): peregrine falcon, Tier 3, Heavy tempo, storm grey and mace gold. Power: winged
-- warrior with a mace. Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md
-- ("S30 Macewing"). Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch).
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S30 batch 2" unless tagged; damage sums follow the legacy S30 rows
-- (ExtendedRosterCombatMoves S30: basic 1.02, E 3.65, F 1.9, R 2.3, Q 1.55 x 3) so damage per minute holds.
--
-- Hook, winged warrior: hits from above crit. Every move ends higher than it started, and the hit it ends on comes
-- down from above: the overhead chop, the stoop, the mace turning end over end, the wing downstroke and the meteor.
-- A damaging part tagged `fromAbove = true` deals a guaranteed critical through the `crit` op (AbilityMechanics,
-- batch 2 registry, owner S30). The side swings of the M1 string and the Q's rolling shock ring roll crits as usual.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local CRIT = { op = "crit", fromAbove = true }

return {
	id = "S30",
	name = "Macewing",
	power = "Winged warrior with a mace",
	tempo = "Heavy", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 250, 238), -- near-white gold (the Director's release light takes it; warmer read as a cream wash on lime)
		saturated = c(255, 196, 46), -- mace gold
		dark = c(52, 58, 70), -- storm grey (alpha-blended cloud, dust and haze; not near-black)
		complement = c(58, 70, 98), -- deep storm blue-grey (the Director's wind-up dim tints toward it: darker, never yellow)
		-- Tier 3 third accent (species art only): copper ember c(222, 112, 42) on the meteor's leading edge.
	},
	hook = {
		name = "Winged warrior",
		description = "It fights with a gold mace carried in its talons. Hits from above crit, so every move ends higher than it started: the overhead chop, the stoop, the mace turning end over end, the wing downstroke and the meteor all land as guaranteed criticals.",
	},
	rows = {
		M1 = {
			id = "S30ElbowBrace",
			name = "Mace swing",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three heavy swings: left, right, overhead. Each trails a gold arc 12 tall and lands with a dented shock plate.
			beats = {
				-- 1: swing from the left, a gold arc fanned low across the front.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1 }, windup = 0.13, travel = 0.05, tail = 0.42, damage = 0.95, cooldown = 0.45 },
				-- 2: swing from the right, a wider arc.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.13, travel = 0.05, tail = 0.42, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): overhead chop from above (crit); a vertical arc 16 tall comes down on a dented shock plate.
				{
					archetype = "STAMP",
					footprint = { token = "D-S", scale = 0.9, anchor = "target", fromAbove = true },
					reach = 26,
					windup = 0.22,
					travel = 0.05,
					tail = 0.5,
					damage = 1.25,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { CRIT },
				},
			},
		},
		E = {
			id = "S30DownburstPress",
			name = "Stoop",
			archetype = "DIVE",
			-- It climbs out of view in the wind-up and comes down the lane wings folded, mace forward, a sonic cone
			-- trailing. The server Dive carries the caster 76 studs down the L-L lane (climb, strafe low, drop); the
			-- lane sweeps behind it from 0.15 s after release (its front trails the caster), a trench of flattened floor
			-- following it. From above: crit.
			movement = { kind = "Dive", distance = 76, height = 10, duration = 0.55, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", anchor = "caster", at = -0.45, damage = 1, sweep = { duration = 0.55 }, fromAbove = true,
						verbs = { { verb = "Launch", height = 8, duration = 0.7 } } }, -- proposal: the sonic boom tosses them (law 7 moves the enemy)
				},
			},
			reach = 76,
			windup = 0.75,
			travel = 0.05,
			tail = 1.6,
			damage = 3.65,
			cooldown = 18,
			hookOps = { CRIT },
		},
		F = {
			id = "S30CeilingDrop",
			name = "Mace throw",
			archetype = "RETURN",
			-- The mace flies end over end down the lane and back to the talons, each turn a gold ring. Every turn
			-- brings the head down from above: crit, both ways.
			footprint = { token = "L-M", sweep = { duration = 0.42, passes = 2 }, fromAbove = true },
			windup = 0.40,
			travel = 0.04,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { CRIT },
		},
		R = {
			id = "S30PressureReversal",
			name = "Wing buffet",
			archetype = "NOVA",
			-- Wings snap open to 24 across; the downstroke drives a wall of wind and feathers 18 tall out over the fan
			-- and throws it back. Push. From above (the wall curls down off the wingbeat): crit.
			footprint = { token = "F-M", sweep = { duration = 0.35 }, fromAbove = true },
			windup = 0.42,
			travel = 0.04,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 16 } },
			hookOps = { CRIT },
		},
		Q = {
			id = "S30CollapsedSky",
			name = "Hammer of the sky",
			archetype = "STAMP",
			-- It flies straight up through the clouds, which part in a ring. The mace grows as it falls back: 10 long,
			-- 20, 40, glowing gold-white, a meteor trail behind it, the falcon riding it down. Phase 1: the impact
			-- crater, radius 30 (from above: crit, K.O. launch). Phase 2 (Tier 3): a ring of gold shock 25 tall rolls
			-- to the D-XL edge (radius 40). Feathers fall for seconds after.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "target", at = 0, damage = 0.62, fromAbove = true,
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- design: Ultimate K.O. launch; bosses flinch
					{ token = "D-XL", anchor = "target", at = 0.12, damage = 0.38, sweep = { duration = 0.6 },
						verbs = { { verb = "Push", distance = 14 } } },
				},
			},
			reach = 45, -- the crater lands on the target pack, ahead of the caster (follow-camera readable)
			windup = 1.35,
			travel = 0.05,
			tail = 2.0,
			damage = 4.65,
			cooldown = 30,
			hookOps = { CRIT },
		},
	},
	variants = {},
}
