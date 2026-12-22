-- S02 Echowing · bat · Tier 1 · Standard · violet. Power: sonic scream.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S02 Echowing").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S02 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers: src/client/controllers/S02Cast.luau. Cast performances: src/shared/Pets/S02EchowingPoses.luau.
--
-- Hook "Echoes", built as written (coordinator seam decision, 29 Nov): every M1, E, F and Q hit plants a ringing
-- echo on the floor under the hit for 6 s (AbilityMechanics plant at="hits", no live cap since batch 1); F also
-- plants three along its lane (at="lane", count=3). R's blades pass home at the end of its RETURN sweep and every
-- live echo bursts as a 10-radius ring pillar (detonate planted="Echo" radius=10, a D-S disc at each echo).
-- Each planting and burst goes out as a ground Mark CastVerb, which the client draws.
--
-- Numbers: windup/travel/tail are seconds (T00 header). Cooldowns and damage keep Echowing's own legacy values
-- (src/shared/BatMoves.luau: M1 1.15, E 4 / 25 s, F 2 / 7 s, R 2 / 9 s, Q 4.6 / 30 s) under the Standard class.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local ECHO = { op = "plant", kind = "Echo", at = "hits", lifetime = 6, radius = 10 } -- the hook: every hit rings
local LANE_ECHOES = { op = "plant", kind = "Echo", at = "lane", count = 3, lifetime = 6, radius = 10 }

local kit = {
	id = "S02",
	name = "Echowing",
	power = "Sonic scream",
	tempo = "Standard",
	residue = "energy",
	-- core white-hot, saturated violet, dark violet-black (alpha smoke and outline shells). `complement` is the
	-- Director's world-dim and sky tint; the roster line asks for the sky to dim violet, so it is a deep violet.
	palette = { core = c(250, 244, 255), saturated = c(128, 64, 255), dark = c(30, 14, 54), complement = c(92, 40, 176) },
	accent = c(236, 132, 255), -- second hue (Tier 1: two hues plus the dark accent): ring rims and blade edges
	hook = {
		name = "Echoes",
		description = "Every hit leaves a ringing echo for 6 s. R detonates all of them when its blades pass home.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S02.EchoSweep",
			name = "Echo sweep",
			archetype = "WAVE",
			reach = 27,
			beats = {
				-- Left wing crescent, 9 tall with a dark trailing edge, sweeps the left of a 120° fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 1.0, cooldown = 0.40, hookOps = { ECHO } },
				-- Right wing crescent, 9 tall, reaches a wider 140° fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.12, travel = 0.04, tail = 0.32, damage = 1.0, cooldown = 0.40, hookOps = { ECHO } },
				-- Finisher: two-wing clap throws a cone of stacked rings 12 tall that travels out the fan.
				{
					archetype = "BARRAGE",
					footprint = { token = "F-S", scale = 1.1, sweep = { duration = 0.18 } },
					windup = 0.20,
					travel = 0.04,
					tail = 0.45,
					damage = 1.45,
					cooldown = 0.55,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { ECHO },
				},
			},
		},
		E = {
			id = "S02.ResonantBurst",
			name = "Resonant burst",
			archetype = "CHARGE",
			-- Rises 12 studs (Dive: climb the first fifth, hold while the ring shells implode into the mouth,
			-- plunge the last fifth screaming straight down). The 26-tall sphere of shells bursts at the floor.
			movement = { kind = "Dive", distance = 3, height = 12, duration = 1.0, start = -0.85, immune = true },
			footprint = { token = "D-M", anchor = "moveEnd" },
			reach = 22,
			windup = 0.85, -- three visible charge tiers at 0.28 s each over the fixed wind-up (no hold input)
			travel = 0.05,
			tail = 1.25,
			damage = 4.0,
			cooldown = 25,
			verbs = { { verb = "Launch", height = 14, duration = 0.8 } },
			hookOps = { ECHO },
		},
		F = {
			id = "S02.NeedleNote",
			name = "Needle note",
			archetype = "BEAM",
			-- A hair-thin white line snaps out at release; 0.08 s later it swells into a tunnel of rings 10 wide,
			-- held 0.8 s. The lane pierces everything in it.
			footprint = { token = "L-M" },
			windup = 0.30,
			travel = 0.08,
			tail = 0.95,
			damage = 2.0,
			cooldown = 7,
			hookOps = { ECHO, LANE_ECHOES },
		},
		R = {
			id = "S02.EchoFan",
			name = "Echo fan",
			archetype = "RETURN",
			-- Five 16-tall sound blades fly out across a 140° half circle and curve back; each pass hits once.
			-- When they pass home every live echo bursts as a 10-radius ring pillar.
			footprint = { token = "F-M", sweep = { duration = 0.45, passes = 2 } },
			windup = 0.35,
			travel = 0.05,
			tail = 0.95,
			damage = 2.0,
			cooldown = 9,
			hookOps = { { op = "detonate", planted = "Echo", radius = 10, damage = 1.0 } },
		},
		Q = {
			id = "S02.OverdriveChorus",
			name = "Overdrive chorus",
			archetype = "COLOSSUS",
			-- The sky dims violet; a spectral bat with a 45-stud wingspan unfolds behind the caster and screams
			-- three times. Each scream rolls a 20-tall ring wall across the D-XL field; the third launches.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", at = 0, damage = 0.25, sweep = { duration = 0.5 } },
					{ token = "D-XL", at = 0.6, damage = 0.3, sweep = { duration = 0.5 } },
					{ token = "D-XL", at = 1.2, damage = 0.45, sweep = { duration = 0.5 }, verbs = { { verb = "Launch", height = 16, duration = 0.9 } } },
				},
			},
			reach = 40,
			windup = 0.95,
			travel = 0.05,
			tail = 1.05,
			damage = 4.6,
			cooldown = 30,
			hookOps = { ECHO },
		},
	},
	variants = {},
}

return kit
