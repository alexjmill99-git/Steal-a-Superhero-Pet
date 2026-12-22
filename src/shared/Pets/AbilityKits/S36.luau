-- S36 Sirocco: greater roadrunner, Tier 3, Rapid tempo, desert gold and turquoise. Power: sand body.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S36 Sirocco").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (the names are unchanged, so no B-moves patch). Times in seconds and distances in
-- studs, both before the Rapid tempo class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo. Damage sums
-- follow the legacy S36 rows (ExtendedRosterCombatMoves S36: basic 1.02, E 3.65, F 1.9, R 2 x 1.15, Q 4.65), so damage
-- per minute holds. Numbers not written in the roster line are "proposal: S36 batch 4".
--
-- Hook "Sand": its moves leave sand that Slows (batch 2's S48 `field` op, verb Slow, kind "SandField": the M1 finisher's
-- fan, the E wheel's track, the F quicksand disc, the R dune's lane, the Q's spilled hourglass). Enemies standing in that
-- sand when Sirocco runs past are swept along behind it (the `sweep` op, AbilityMechanics/Ops/sweep.luau, batch 4
-- registry, owner S36, approved by the batch 4 lead 2 Dec 09:40): E (the sprint and the rolling wheel), R (the travelling
-- dune) and Q (the lap) push every enemy standing in the caster's earlier sand along their path. The M1 string and F only
-- lay sand (a sweep on every Rapid kick would carry enemies out of the string's own fans).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The sand: a Slow field on the part's placed footprint (lanes narrowed to `width`), ticking every 0.5 s.
local function sand(lifetime, width, part)
	return { op = "field", verb = "Slow", kind = "SandField", lifetime = lifetime, every = 0.5, width = width, part = part }
end
-- The sweep: enemies in this caster's live sand from earlier casts are pushed 12 studs along the move's path.
local SWEEP = { op = "sweep", kind = "SandField", distance = 12 }

return {
	id = "S36",
	name = "Sirocco",
	power = "Sand body",
	tempo = "Rapid", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3
	residue = "sand",
	palette = {
		core = c(255, 248, 228), -- white-hot, warm (blade lips, the wheel's hub, the hourglass neck, the burst)
		saturated = c(226, 160, 60), -- sand ochre / desert gold (every sand hero body, the grains)
		dark = c(110, 52, 24), -- burnt sienna (dust hazes, the shaded sand, the hourglass caps and pillars)
		complement = c(48, 200, 190), -- turquoise (the glass outline, the wheel's hub ring, the sweep streaks)
	},
	hook = {
		name = "Sand",
		description = "Its moves leave sand that Slows. Enemies standing in its sand when it runs past are swept along behind it.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S36SpurKick",
			name = "Spur kick",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Four kicks while running (Rapid). Each heel spur sprays a blade of sand 9 tall; a dust devil forms where the
			-- last blade landed. Every beat has its own archetype and token pair (Combos rule): a right-spur crescent across
			-- a fan, a left-spur blade skimming a short lane, a running kick through its own path, and the finisher, both
			-- spurs at once, a 13-tall scissor crescent across a wider fan that leaves sand.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.95, turn = -15 },
					movement = { kind = "Dash", distance = 6, duration = 0.12, start = 0 },
					windup = 0.2, travel = 0.04, tail = 0.42, damage = 0.95, cooldown = 0.42 },
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.8, sweep = { duration = 0.18 } },
					movement = { kind = "Dash", distance = 6, duration = 0.12, start = 0 },
					windup = 0.2, travel = 0.04, tail = 0.42, damage = 0.95, cooldown = 0.42 },
				{ archetype = "RUSH", footprint = { token = "PATH", width = 14 },
					movement = { kind = "Dash", distance = 10, duration = 0.14, start = 0 },
					windup = 0.2, travel = 0.04, tail = 0.44, damage = 1.0, cooldown = 0.42 },
				{
					archetype = "WAVE",
					finisher = true,
					footprint = { token = "F-M", scale = 0.85, sweep = { duration = 0.2 } },
					windup = 0.3,
					travel = 0.04,
					tail = 0.4,
					damage = 1.5,
					cooldown = 0.6,
					hookOps = { sand(4) },
				},
			},
		},
		E = {
			id = "S36SiroccoWheel",
			name = "Sirocco wheel",
			archetype = "ROAMER",
			-- A sand wheel 22 tall (a squirrel-cage drum of sand vanes, 10 wide) rolls down the L-L lane beside the
			-- sprinting bird and keeps going after it stops: the caster sprints 30 studs (Dash, 0.45 s) on the lane's left
			-- half while the wheel rolls its right half the full 95 (the lane sweeps in 1.2 s). Its track stays as sand
			-- (12 wide). The sweep pushes enemies in older sand that the sprint or the wheel passes through.
			movement = { kind = "Dash", distance = 30, duration = 0.45, start = 0 },
			footprint = { token = "L-L", sweep = { duration = 1.2 } }, -- Studio: 1.6 -> 1.2 (the wheel outruns the sprint; antic share 0.225 -> 0.28)
			reach = 95,
			windup = 0.9, -- stage law: anticipation >= 25% of windup + travel + sweep 1.6 + tail
			travel = 0.05,
			tail = 1.0, -- stage law: tail >= windup + travel
			damage = 3.65,
			cooldown = 18,
			hookOps = { SWEEP, sand(5, 12) },
		},
		F = {
			id = "S36GranularSink",
			name = "Granular sink",
			archetype = "VORTEX",
			-- The disc at the target turns to quicksand over the wind-up and drains toward its centre: the pull lands with
			-- the damage as a sand geyser 14 tall bursts from the funnel's throat. Pull and Slow; the quicksand stays as
			-- sand for 5 s.
			footprint = { token = "D-S", anchor = "target" },
			reach = 40,
			windup = 0.55,
			travel = 0.05,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Pull", distance = 10, duration = 0.4 }, { verb = "Slow" } },
			hookOps = { sand(5) },
		},
		R = {
			id = "S36DuneExchange",
			name = "Dune exchange",
			archetype = "WALL",
			-- A dune 16 tall rises over the lane's near end and travels the L-M lane as a wave (sweep 0.9 s), uncovering
			-- the near end behind it and burying the far end where it settles. Push 10 along the lane; the lane stays sand.
			footprint = { token = "L-M", sweep = { duration = 0.9 } },
			reach = 70,
			windup = 0.7, -- stage law: anticipation >= 25% of windup + travel + sweep 0.9 + tail
			travel = 0.05,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { SWEEP, sand(5, 20) },
		},
		Q = {
			id = "S36HourglassRun",
			name = "Hourglass run",
			archetype = "VORTEX",
			-- The roadrunner's sand double laps the D-L field and a wall of sand rises behind it into an hourglass 60 tall
			-- (glass faintly outlined in turquoise). The top bulb pours through the neck onto the enemies in the bottom
			-- (Pull to the centre), and they sink to the chest (Stun). It jumps on top and the hourglass flips: everything
			-- falls the other way (Launch) and the glass bursts. Five D-L parts on the target anchor (MULTI extent D-L).
			-- The lap sweeps (around the field) and the burst leaves sand for 6 s.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "target", at = 0, damage = 0.12 }, -- the lap: the wall of sand rises
					{ token = "D-L", anchor = "target", at = 0.7, damage = 0.2,
						verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } }, -- the pour
					{ token = "D-L", anchor = "target", at = 1.2, damage = 0.18,
						verbs = { { verb = "Stun", duration = 1.5 } } }, -- sunk to the chest
					{ token = "D-L", anchor = "target", at = 1.9, damage = 0.2,
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- the flip
					{ token = "D-L", anchor = "target", at = 2.4, damage = 0.3 }, -- the glass bursts
				},
			},
			reach = 80,
			windup = 1.5, -- stage law: 1.5 / (1.5 + 0.08 + 2.4 + 1.6) = 0.27
			travel = 0.08,
			tail = 1.6, -- stage law: tail >= windup + travel
			damage = 4.65,
			cooldown = 30,
			hookOps = { { op = "sweep", kind = "SandField", distance = 12, around = true, part = 1 }, sand(6, nil, 5) },
		},
	},
	variants = {},
}
