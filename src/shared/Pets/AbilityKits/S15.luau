-- S15 Coilcrest (sulphur-crested cockatoo), pet ability overhaul Phase 4 batch 2. Its presence migrates S15.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S15 Coilcrest"):
--   Tier 2 · Rapid · yellow and stage magenta · Power: Light show · Hook: Showtime.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S15 batch 2" for the owner's batch review. Cooldowns keep the legacy S15 rows
-- (ExtendedRosterCombatMoves: E 18, F 7.8, R 11.8, Q 30); damage multipliers follow S13 (the other Tier 2 Rapid kit).
--
-- Hook "Showtime": every damaging part that hits raises the crest by one (Crest, max 8, empties 6 s after the last
-- gain). A cast accepted at full crest takes the eight and opens a 5 s show: that cast and every cast this caster makes
-- while the show runs fire a second beam (each damaging part repeats once 0.3 s later for half damage), and the field
-- around the caster becomes a lit dance floor. The crest does not refill during the show (server op `echo` with
-- `window`, batch 2 registry; `gain` with `notInWindow`).
--
-- Kit line built differently (lead decision requested 30 Nov): Q's lasers are 50 long but leave the crest rising at
-- about 40 degrees, so their floor reach stays within 10% of the D-L x1.15 edge (law 10); the mirror ball hangs at
-- about 52 studs on a light shaft from the floor (the 45+ hero).
--
-- Rig (cloud, 30 Nov): CoilcrestRig, skinned body-plan (BodyPlanPose profile S15), bones Root, Body, LegL/R,
-- FootL/R, NeckMid, Head, Crest, CrestTip, CastOrigin, BeakTip, PortraitAim, Bead, TailFan, WingL/R, WristL/R, Label,
-- GroundFX, Feet. The crest bones carry the hook.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local GAIN = { op = "gain", counter = "Crest", amount = 1, onHit = true, notInWindow = true }
local SHOW = { op = "echo", counter = "Crest", need = 8, window = 5, delay = 0.3, share = 0.5 }

local kit = {
	id = "S15",
	name = "Coilcrest",
	power = "Light show",
	tempo = "Rapid",
	residue = "energy",
	rarityTier = 2,
	-- core: warm stage white; saturated: stage magenta; dark: deep plum (the dark stage, alpha hazes); complement:
	-- stage violet (the Director's world dim and sky tint: night over the stage); accent: the sulphur-yellow crest,
	-- the kit's second hue. Lasers and gels are shades of these two hues, never a rainbow (S03 owns the rainbow).
	palette = { core = c(255, 250, 236), saturated = c(255, 46, 170), dark = c(58, 16, 66), complement = c(118, 66, 255), accent = c(255, 214, 40) },
	hook = {
		name = "Showtime",
		description = "Every hit raises the crest (up to 8; it settles 6 s after the last hit). A move cast at full crest starts a 5 s show: the floor lights up and every move fires a second beam for half damage.",
		counters = { Crest = { max = 8, lifetime = 6 } },
	},
	rows = {
		M1 = {
			name = "Crest spark",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22–30
			-- Four head bobs. Each throws a starburst of light rays 10 tall (finisher 14), a different colour every beat:
			-- a left-leaning fan of rays, a spray down a short lane, a burst at the target, a wide finisher fan.
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "F-S", scale = 0.9, turn = -15 }, windup = 0.13, travel = 0.04, tail = 0.33, damage = 1.0, cooldown = 0.42, hookOps = { GAIN, SHOW } },
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.12, travel = 0.05, tail = 0.31, damage = 1.0, cooldown = 0.42, hookOps = { GAIN, SHOW } },
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.8, anchor = "target" }, windup = 0.12, travel = 0.07, tail = 0.3, damage = 1.05, cooldown = 0.42, hookOps = { GAIN, SHOW } },
				{
					archetype = "BARRAGE",
					footprint = { token = "F-M", scale = 0.85 },
					windup = 0.2,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { GAIN, SHOW },
				},
			},
		},
		E = {
			name = "Coil discharge",
			archetype = "BEAM",
			-- The crest fans fully. A coiled beam 25 across, magenta and yellow strands wound round a white-hot core,
			-- fires the lane for 1 s (three ticks). Tier 2 second set piece: the far end blooms into a spotlight star.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.33 },
					{ token = "L-L", at = 0.33, damage = 0.33 },
					{ token = "L-L", at = 0.66, damage = 0.34, verbs = { { verb = "Push", distance = 10 } } },
				},
			},
			reach = 95,
			windup = 0.6,
			travel = 0.06,
			tail = 0.9,
			damage = 4.0,
			cooldown = 18,
			hookOps = { GAIN, SHOW },
		},
		F = {
			name = "Pitch prism",
			archetype = "NOVA",
			-- A screech becomes a prism 18 tall that splits one white flash into a ring of seven coloured blades,
			-- thrown out across the disc.
			footprint = { token = "D-S" },
			windup = 0.32,
			travel = 0.05,
			tail = 0.75,
			damage = 1.6,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { GAIN, SHOW },
		},
		R = {
			name = "Daybreak chord",
			archetype = "WAVE",
			-- Three stacked arcs of light, high (yellow), middle (white) and low (magenta), 21 tall together, sweep the
			-- fan as one front. The light dazzles: everything it crosses is slowed.
			footprint = { token = "F-M", sweep = { duration = 0.45 } },
			windup = 0.5,
			travel = 0.05,
			tail = 0.95,
			damage = 1.8,
			cooldown = 11.8,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { GAIN, SHOW },
		},
		Q = {
			name = "Aftertone",
			archetype = "SPIN",
			-- The world dims to a dark stage and the floor lights up in coloured tiles. The crest spreads and eight
			-- lasers, each a different shade of magenta or yellow, 50 long, fan up from it and sweep the field in a turning
			-- pattern for 2 s, crossing and uncrossing (four ticks). A mirror ball forms overhead; the final beat throws a
			-- thousand spots across the field at once and stuns.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", scale = 1.15, at = 0, damage = 0.17 },
					{ token = "D-L", scale = 1.15, at = 0.5, damage = 0.17 },
					{ token = "D-L", scale = 1.15, at = 1.0, damage = 0.17 },
					{ token = "D-L", scale = 1.15, at = 1.5, damage = 0.17 },
					{ token = "D-L", scale = 1.15, at = 2.05, damage = 0.32, verbs = { { verb = "Stun", duration = 1.4 } } },
				},
			},
			reach = 35,
			windup = 1.2,
			travel = 0.1,
			tail = 1.3,
			damage = 4.4,
			cooldown = 30,
			hookOps = { GAIN, SHOW },
		},
	},
	variants = {},
}

return kit
