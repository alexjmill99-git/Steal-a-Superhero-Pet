-- L02 Rapierfin (was Squallfin): sailfish, Tier 5, Rapid tempo, storm blue and rapier silver.
-- Power: master duelist.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("L02 Rapierfin").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match (B-moves patch
-- p7-recast/v2/patch/split/B-moves/L02.patch renames them).
-- Times are seconds before the Rapid class multiplies cooldown and damage by 0.7.
-- Numbers are "proposal: L02" unless tagged; damage sums follow the legacy L02 rows
-- (ExtendedRosterCombatMoves L02: 1.02 / 3.65 / 1.9 / 0.7667 x 3 / 4.65) so damage per minute holds at today's values.
--
-- Hook, The duelist (server op "riposte", AbilityMechanics/Ops/riposte.luau, batch 5, lead-approved 2 Dec 17:30):
-- every damaging part of the caster that hits at least one enemy adds one Form (max 2). A cast accepted with Form 2
-- opens with a riposte: its first damaging part cannot miss (if it misses its target, a disc of radius 8 strikes the
-- target where it stands, in the caster's zone, for that part's own damage) and Form empties. A perfect string (M1
-- beats 1-3 all hit) adds the flourish to the finisher: one more part, a D-S x0.85 whirl around the caster for 0.6 of
-- the finisher's damage, with a push.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local RIPOSTE = { op = "riposte", counter = "Form", need = 3, radius = 8 }
local FLOURISH = {
	op = "riposte",
	counter = "Form",
	need = 3,
	radius = 8,
	flourish = { token = "D-S", scale = 0.85, share = 0.6, delay = 0.18, verbs = { { verb = "Push", distance = 8 } } },
}

return {
	id = "L02",
	name = "Rapierfin",
	tempo = "Rapid", -- roster-1
	rarityTier = 5, -- roster-1: Tier 5 (Q 5-6 s in three phases with banner and sting; R impact frame; idle trails)
	residue = "energy",
	palette = {
		core = c(240, 248, 255), -- white-hot steel (the cut's edge)
		saturated = c(28, 64, 128), -- deep storm blue (floor-safe: the Director's caster rings read dark on the floor, J8)
		dark = c(30, 40, 66), -- slate navy (alpha-blended haze behind every silver line, storm bank); not near-black
		complement = c(200, 212, 226), -- rapier silver (the lines, the rings, the letter, the lattice)
	},
	hook = {
		name = "The duelist",
		description = "Its bill is a rapier. Every third hit is a riposte that cannot miss, and a perfect string ends in a flourish.",
		counters = { Form = { max = 2, lifetime = 6 } }, -- proposal: the form breaks 6 s after the last hit
	},
	rows = {
		M1 = {
			id = "L02BillSweep",
			name = "En garde",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Lunge, parry, cut, flourish (roster). Each stroke leaves a hair-thin silver line 24 long that hangs (travel)
			-- and then slices (contact). Every beat its own shape and token (G6).
			beats = {
				-- 1 lunge: a thrust straight down the short lane; the line rises from the bill tip 24 long (9 tall).
				{ archetype = "RUSH", footprint = { token = "L-S", scale = 0.85 }, windup = 0.15, travel = 0.08, tail = 0.36, damage = 0.9, cooldown = 0.45, hookOps = { RIPOSTE } },
				-- 2 parry: a rising backhand across the 120 degree fan; the line stands diagonal 24 long (15 tall).
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.15, travel = 0.08, tail = 0.36, damage = 0.9, cooldown = 0.45, hookOps = { RIPOSTE } },
				-- 3 cut: a high forehand cut across the 140 degree fan; the line falls steep, 24 long (18 tall).
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.15, travel = 0.08, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { RIPOSTE } },
				-- 4 flourish (finisher): the bill writes an X 17 tall that flies down the short lane and slices.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.3 } },
					windup = 0.3, -- 0.22 -> 0.3: anticipation 0.25 of the finisher (gate stages)
					travel = 0.08,
					tail = 0.5,
					damage = 1.4,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { FLOURISH },
				},
			},
		},
		E = {
			id = "L02SquallSpindle",
			name = "Flèche",
			archetype = "RUSH",
			-- One running lunge down the lane: a silver streak. A row of piercing rings 24 across hangs along its path
			-- and bursts as the streak passes (roster).
			movement = { kind = "Dash", distance = 60, duration = 0.35, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.35 } },
			reach = 95,
			windup = 0.6,
			travel = 0.05,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = { RIPOSTE },
		},
		F = {
			id = "L02ReefTack",
			name = "Riposte",
			archetype = "BLINK",
			-- It steps aside from nothing, appears behind the pack and delivers one cut (roster).
			movement = { kind = "Blink", distance = 24, behind = 6, duration = 0.05, start = 0, immune = true, immuneFor = 0.35 },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 30,
			windup = 0.32,
			travel = 0.04,
			tail = 0.62,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Stun", duration = 1.2 } },
			hookOps = { RIPOSTE },
		},
		R = {
			id = "L02FullSail",
			name = "Signature",
			archetype = "MARK",
			-- Three strokes carve its initial (R) into the air 20 tall. The letter flies forward and brands every enemy.
			-- Marks (roster). The strokes are the wind-up; the letter flies over travel and its brand front reaches the
			-- fan edge at contact.
			footprint = { token = "F-M" },
			-- Tier 4+ "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			reach = 32,
			windup = 0.75,
			travel = 0.25,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Mark", lifetime = 6 } },
			hookOps = { RIPOSTE },
		},
		Q = {
			id = "L02BreakingReach",
			name = "A thousand cuts",
			archetype = "BLINK",
			-- It salutes. The sky darkens to storm blue. It vanishes into a flurry: five passes criss-cross the lane, then
			-- ten, then too many to count, the lane filling with a lattice of silver lines 35 tall. It reappears at the
			-- start, back turned, and slowly sheathes its bill. On the click every line cuts at once. 5.5 s in three
			-- phases (roster). Each phase of passes cuts as it lands (parts 1-3); the click is part 4. No server movement:
			-- the caster reappears where it started (the pet's body hides through the flurry).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", at = 0, damage = 0.18 }, -- phase 1: five passes
					{ token = "L-XL", at = 0.9, damage = 0.18 }, -- phase 2: ten passes
					{ token = "L-XL", at = 1.7, damage = 0.16 }, -- phase 3: too many to count
					{ token = "L-XL", at = 2.95, damage = 0.48, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } }, -- the click
				},
			},
			reach = 130,
			windup = 1.4,
			travel = 0.05,
			tail = 1.1, -- the server adds the last part's offset (2.95): cast ends at 1.4 + 0.05 + 2.95 + 1.1 = 5.5 s
			damage = 4.65,
			cooldown = 30,
			hookOps = { RIPOSTE },
		},
	},
	variants = {},
}
