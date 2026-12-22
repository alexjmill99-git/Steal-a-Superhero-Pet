-- L04 Ashbell: American toad, Tier 2, Heavy tempo, ash grey and ember red. Power: magma.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("L04 Ashbell").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids and names (no re-theme), so the hotbar, cooldown display and PetMoveNames match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: L04 batch 6" unless tagged; damage sums follow the legacy L04 rows
-- (ExtendedRosterCombatMoves L04: 1.02 / 3.65 / 1.9 / 1.15 x 2 / 1.55 x 3) so damage per minute holds at today's values.
--
-- Hook, Pressure (existing ops only; lead pre-ruling and approval 3 Dec, batch 6 registry "none (gain + spend)"): S01's
-- pattern. Every move swells the throat sac once (gain at = "accept", one per cast and per M1 beat). At five the next
-- move vents: `spend` + `scale` takes the five and every placed footprint part of that cast is scaled x1.35 (damage
-- held), drawn as an eruption column from the throat with every hero x1.35. The venting cast does not swell. Clients
-- read abilityKit.hook.wind = { counter, before, count, need, spent, scale } for the sac size and the vent. Studio
-- fixture: WindFixture = n (player or Workspace attribute) pins the counter before the spend (gate runs: 0 and 5).
-- Built differently from the roster's "the vented move is a free eruption": the eruption is the vent's x1.35 footprint
-- and the throat column, not an extra damaging part (lead ruling 3 Dec; the owner sees it at the batch review).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local VENT = { op = "spend", counter = "Pressure", need = 5, scale = 1.35 } -- proposal: five swells, x1.35 vent
local SWELL = { op = "gain", counter = "Pressure", amount = 1, at = "accept", unlessSpent = true }
local PRESSURE = { VENT, SWELL } -- spend first (at full the cast vents), then swell unless it vented

return {
	id = "L04",
	name = "Ashbell",
	tempo = "Heavy", -- roster-4
	rarityTier = 2, -- roster-4: Tier 2 (a second set piece on E, ground residue lasts 4 s)
	residue = "fire",
	palette = {
		core = c(255, 232, 204), -- ember white-hot (the hot cores inside the ash)
		saturated = c(112, 28, 22), -- deep ember red: reads dark on the floor (J8: the Director's disc and glow use it; 190,42,28 read as a bright red disc and tinted the ash pink, Studio phase 3 Dec)
		dark = c(50, 46, 50), -- soot: alpha-blended smoke, the bank's body, the column core; not near-black
		complement = c(134, 138, 142), -- ash grey (a cool step so it stays neutral under the ember glow)
	},
	hook = {
		name = "Pressure",
		description = "Its throat sac swells with every move. At full it must vent, and the vented move erupts at a bigger size.",
		counters = { Pressure = { max = 5, lifetime = 25 } }, -- proposal: the sac slowly settles 25 s after the last swell
	},
	rows = {
		M1 = {
			id = "L04AshPouch",
			name = "Ash pouch",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three belches. Each lobs foaming ash that bursts in a grey billow with embers inside (roster: 10 tall).
			beats = {
				-- 1: the head jerks right; two balls lob across the narrow fan and burst in two billows 9 tall.
				{ archetype = "BARRAGE", footprint = { token = "F-S" }, windup = 0.12, travel = 0.14, tail = 0.36, damage = 0.95, cooldown = 0.45, hookOps = PRESSURE },
				-- 2: the head jerks left; three balls lob across the wider fan and burst in three billows 10 tall.
				{ archetype = "BARRAGE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.12, travel = 0.14, tail = 0.36, damage = 0.95, cooldown = 0.45, hookOps = PRESSURE },
				-- 3 (finisher): the sac swells and one big ball arcs high and drops ahead: a mushroom billow 14 tall with an
				-- ember core and an ember ring running out across the disc.
				{
					archetype = "METEOR",
					footprint = { token = "D-S", forward = 14 },
					windup = 0.20,
					travel = 0.18,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = PRESSURE,
				},
			},
		},
		E = {
			id = "L04BellowsBank",
			name = "Bellows bank",
			archetype = "WALL",
			-- It inflates to twice its size and exhales. A pyroclastic bank 24 tall rolls down the lane, dark with a red glow
			-- in its folds (roster): the wall front rides the server sweep. Tier 2 second set piece: at the lane's end the
			-- bank rears into a breaking crest 32 tall and collapses. Burn: the lane it rolled over smoulders 4 s.
			footprint = { token = "L-L", sweep = { duration = 0.9 } },
			reach = 95,
			windup = 0.7,
			travel = 0.05,
			tail = 1.0,
			damage = 3.01, -- 3.01 + 8 ticks x 0.08 = 3.65 (legacy)
			cooldown = 18,
			verbs = { { verb = "Burn", duration = 4, tick = 0.5, damage = 0.08, footprint = { token = "L-L" } } }, -- roster: Burn; Tier 2 residue 4 s
			hookOps = PRESSURE,
		},
		F = {
			id = "L04CinderRaft",
			name = "Cinder raft",
			archetype = "LEAP",
			-- It rides a geyser of ash 25 studs up and comes down on a slab of hot pumice (roster). The slam is the D-S disc
			-- at the landing.
			movement = { kind = "Leap", distance = 24, height = 25, duration = 0.6, start = -0.6, immune = true },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 24,
			windup = 0.6,
			travel = 0.03,
			tail = 0.8,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = PRESSURE,
		},
		R = {
			id = "L04AshLift",
			name = "Ash lift",
			archetype = "ERUPT",
			-- Vents open across the fan; columns of foam ash 18 tall lift enemies (roster). Two waves (legacy riseDouble):
			-- the inner vents, then the outer vents. Launch.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.45, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
					{ token = "F-M", at = 0.36, damage = 0.55, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 32,
			windup = 0.5,
			travel = 0.05,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = PRESSURE,
		},
		Q = {
			id = "L04CalderaFoam",
			name = "Caldera foam",
			archetype = "PILLAR",
			-- The floor ahead cracks and sinks into a glowing caldera; a giant ash toad swells in it to 15 across (wind-up),
			-- then bursts upward into an eruption column 70 tall, pale pumice foam over a soot core with crimson lightning
			-- inside (part 1, Launch). Pumice bombs fall across the field for 1.5 s, each a small crater (parts 2-4). Grey
			-- foam floods outward and sets (part 5, sweep, Slow).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", forward = 30, at = 0, damage = 0.35, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- design: Ultimate K.O. launch
					{ token = "D-L", forward = 30, at = 0.5, damage = 0.12 },
					{ token = "D-L", forward = 30, at = 1.0, damage = 0.12 },
					{ token = "D-L", forward = 30, at = 1.5, damage = 0.12 },
					{ token = "D-L", forward = 30, at = 2.0, damage = 0.29, sweep = { duration = 0.6 }, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			reach = 60, -- the caldera centre 30 ahead of the caster (follow-camera framing for the 70-tall column)
			windup = 1.6,
			travel = 0.1,
			tail = 3.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = PRESSURE,
		},
	},
	variants = {},
}
