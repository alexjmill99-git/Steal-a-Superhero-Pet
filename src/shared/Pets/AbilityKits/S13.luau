-- S13 Haildrum (pileated woodpecker), pet ability overhaul Phase 2 pilot. Its presence migrates S13.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S13 Haildrum"):
--   Tier 2 · Rapid · navy and coral · Power: Shockwaves · Hook: Rhythm.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the
-- Rapid tempo class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design);
-- every number not written there is "proposal: S13 pilot" for the owner's pilot review.
--
-- Hook "Rhythm": every M1 peck gains one Beat (max 4, empties 2.5 s after the last peck). An E, F, R or Q cast
-- while Beat is 4 takes the four beats and repeats every damaging part once as an echo, `delay` s later, for
-- half its damage (`echo` hook op). Until package 2 ships the `echo` op the server ignores it and the move
-- plays without its echo; the gain op already runs.
--
-- Rig (cloud, 29 Nov): native NextTenPets "S13 Haildrum Woodpecker" with joints Body, Head, Crest, WingL, WingR,
-- Tail, FootL, FootR; sockets Head.CastOrigin (chisel-bill tip, used as BeakTip) and Root.GroundFX.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local BEAT = { op = "gain", counter = "Beat", amount = 1 }

local kit = {
	id = "S13",
	name = "Haildrum",
	power = "Shockwaves",
	tempo = "Rapid",
	residue = "sand", -- dust and rubble left by the shockwaves (package 5 residue style)
	rarityTier = 2,
	-- core: warm white-hot; saturated: the crest coral; dark: the mantle navy; complement: teal (coral's opposite).
	-- accent: the frost-blue bill ridge, used only for thin secondary lines.
	palette = { core = c(255, 243, 230), saturated = c(239, 109, 100), dark = c(40, 58, 98), complement = c(62, 200, 192), accent = c(184, 225, 235) },
	hook = {
		name = "Rhythm",
		description = "Every peck of the M1 string adds a Beat (up to 4; the count empties 2.5 s after the last peck). An E, F, R or Q cast on the fourth beat spends the four beats and repeats once as an echo for half damage.",
		counters = { Beat = { max = 4, lifetime = 2.5 } },
	},
	rows = {
		M1 = {
			name = "Chisel tap",
			archetype = "FISSURE",
			reach = 26, -- design: M1 reach 22–30
			-- Four fast pecks. Each sends a zigzag crack with splinter spikes 9 tall; the fourth lifts a fan of slabs.
			-- Every beat has its own token or archetype (Combos rule): left fan, target burst, straight seam, slab fan.
			beats = {
				{ archetype = "FISSURE", footprint = { token = "F-S", scale = 0.9, turn = -18 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 1.0, cooldown = 0.42, hookOps = { BEAT } },
				{ archetype = "ERUPT", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.11, travel = 0.08, tail = 0.32, damage = 1.0, cooldown = 0.42, hookOps = { BEAT } },
				{ archetype = "FISSURE", footprint = { token = "PATH", width = 14 }, windup = 0.11, travel = 0.04, tail = 0.32, damage = 1.05, cooldown = 0.42, hookOps = { BEAT } },
				{
					archetype = "FISSURE",
					footprint = { token = "F-M", scale = 0.85 },
					windup = 0.2,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					hookOps = { BEAT },
				},
			},
		},
		E = {
			name = "Hollow roll",
			archetype = "FISSURE",
			-- A drum roll of twelve pecks (8 in the wind-up, 4 after release). Three ridges of heaved ground 22 tall
			-- race down the lane, the fastest last, and pile up at the end (Tier 2 second set piece: the pile bursts).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.25, sweep = { duration = 0.95 }, verbs = { { verb = "Push", distance = 8 } } },
					{ token = "L-L", at = 0.13, damage = 0.25, sweep = { duration = 0.82 }, verbs = { { verb = "Push", distance = 8 } } },
					{ token = "L-L", at = 0.26, damage = 0.25, sweep = { duration = 0.66 }, verbs = { { verb = "Push", distance = 8 } } },
					{ token = "D-S", scale = 0.85, forward = 80, at = 1.0, damage = 0.25, verbs = { { verb = "Launch", height = 14, duration = 0.85 } } },
				},
			},
			reach = 95,
			windup = 0.5,
			travel = 0.0,
			tail = 0.9,
			damage = 4.0,
			hookOps = { { op = "echo", counter = "Beat", need = 4, delay = 0.7, share = 0.5 } },
		},
		F = {
			name = "Sounding bore",
			archetype = "VORTEX",
			-- One deep peck. A ring appears on the floor; the echo returns and the ring drops into a pit that pulls
			-- enemies in, then spits them out on a column of rubble 20 tall.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "target", at = 0, damage = 0.25 },
					{ token = "D-S", anchor = "target", at = 0.35, damage = 0.3, verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } },
					{ token = "D-S", scale = 0.85, anchor = "target", at = 0.8, damage = 0.45, verbs = { { verb = "Launch", height = 16, duration = 0.9 } } },
				},
			},
			reach = 36,
			windup = 0.25,
			travel = 0.06,
			tail = 0.55,
			damage = 1.6,
			hookOps = { { op = "echo", counter = "Beat", need = 4, delay = 0.5, share = 0.5 } },
		},
		R = {
			name = "Heartwood beat",
			archetype = "ERUPT",
			-- Two sets of ridges lift at right angles and drop, turning the disc into a grid of standing blocks 16 tall.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.35 },
					{ token = "D-M", anchor = "target", at = 0.3, damage = 0.3 },
					{ token = "D-M", anchor = "target", at = 0.62, damage = 0.35, verbs = { { verb = "Stun", duration = 1.6 } } },
				},
			},
			reach = 40,
			windup = 0.4,
			travel = 0.08,
			tail = 0.85,
			damage = 1.7,
			hookOps = { { op = "echo", counter = "Beat", need = 4, delay = 0.55, share = 0.5 } },
		},
		Q = {
			name = "Fault drum",
			archetype = "WALL",
			-- The head blurs, the floor under the caster glows coral, the lane lifts into rolling corrugations 30 tall,
			-- door-sized brick slabs flip end over end like dominoes, each wave throws enemies to the next, and the last
			-- wave breaks like surf at the far end.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", at = 0, damage = 0.22, sweep = { duration = 1.3 }, verbs = { { verb = "Push", distance = 16 } } },
					{ token = "L-XL", at = 0.45, damage = 0.22, sweep = { duration = 1.3 }, verbs = { { verb = "Push", distance = 16 } } },
					{ token = "L-XL", at = 0.9, damage = 0.22, sweep = { duration = 1.3 }, verbs = { { verb = "Push", distance = 16 } } },
					{ token = "D-M", forward = 62, at = 2.25, damage = 0.34, verbs = { { verb = "Launch", height = 20, duration = 1.0 } } },
				},
			},
			reach = 130,
			windup = 1.0,
			travel = 0.1,
			tail = 1.4,
			damage = 4.4,
			hookOps = { { op = "echo", counter = "Beat", need = 4, delay = 0.8, share = 0.5 } },
		},
	},
	variants = {},
}

return kit
