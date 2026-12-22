-- S04 Zipjack (jackrabbit), pet ability overhaul Phase 4 batch 1. Its presence migrates S04.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S04 Zipjack"):
--   Tier 1 · Rapid · mint and electric yellow · Power: Super speed · Hook: Afterimages.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Rapid tempo
-- class (x0.7 cooldown and damage) is applied by AbilityMechanics/Tempo. Cooldowns not written here use Tempo.Today.
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs are the roster line (owner-approved design);
-- every other number is "proposal: S04 batch 1" for the owner's batch review.
--
-- Hook "Afterimages", built with the existing ops (no new server op): every dash leaves a frozen copy of the rabbit
-- for 4 s. E's dash plants one copy at the middle of its lane (plant at="lane" count=1); R's two running rabbits plant
-- one each where they cross (one plant per lane part, so two copies back to back). Each planting goes out as a ground
-- Mark CastVerb that the client draws as a frozen posed copy. Q's thirty-kick strike detonates every live copy of the
-- caster as a 10-radius kick (detonate planted="Afterimage" radius=10, a D-S disc at each copy, no cap, zone scoped).
-- Proposal (recorded): Q's own thirty rim afterimages are its set piece (drawn by the client); its damage is the D-L
-- field they kick into. The moveEnd plant form is not used: it records no zone, so `detonate planted` would skip it.
--
-- Rig (cloud v223): ZipjackRig, skinned body-plan (quadruped_jointed, BodyPlanPose profile S04), 24 bones incl.
-- CastOrigin, GroundFX, Label sockets. Performances: AbilitySpecies/S04.luau (multiplied onto profile.drives).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook. One frozen copy per dash; lifetime 4 s (roster); radius 10 is each copy's kick when Q strikes (proposal).
local AFTERIMAGE = { op = "plant", kind = "Afterimage", at = "lane", count = 1, lifetime = 4, radius = 10 }

local kit = {
	id = "S04",
	name = "Zipjack",
	power = "Super speed",
	tempo = "Rapid",
	residue = "energy", -- mint wind streaks and scuffs (package 5 residue style)
	rarityTier = 1,
	-- core: warm white-hot; saturated: the mint coat glow; dark: deep teal (alpha dust and haze, never near-black);
	-- complement: the Director's dim tint, a deep teal-blue. accent: electric yellow, the second hue (Tier 1: two
	-- hues plus the dark), used for streak heads, sparks and the track's inner line.
	palette = { core = c(255, 253, 236), saturated = c(62, 240, 170), dark = c(14, 58, 52), complement = c(24, 76, 92), accent = c(255, 226, 40) },
	hook = {
		name = "Afterimages",
		description = "Every dash leaves a frozen copy of the rabbit for 4 s. Last lap makes every copy kick.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S04.WindKick",
			name = "Wind kick",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22–30
			-- Four kicks in under a second (beat cooldowns 0.33 x Rapid 0.7 = 0.23 s). Each throws a thin air blade 9
			-- tall; the finisher is a backflip kick with a crescent 14 tall. Every beat has its own token (Combos rule):
			-- left hind kick (left-turned fan), right hind kick (wider fan), axe kick (blade slams onto the target),
			-- backflip crescent (flies down a short lane).
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9, turn = -18, sweep = { duration = 0.1 } }, windup = 0.16, travel = 0.04, tail = 0.28, damage = 1.0, cooldown = 0.33 },
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, turn = 14, sweep = { duration = 0.12 } }, windup = 0.16, travel = 0.04, tail = 0.28, damage = 1.0, cooldown = 0.33 },
				{ archetype = "WAVE", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.17, travel = 0.06, tail = 0.3, damage = 1.05, cooldown = 0.33 },
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.18 } },
					windup = 0.26,
					travel = 0.05,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.5,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S04.SlipstreamDash",
			name = "Slipstream dash",
			archetype = "RUSH",
			-- The rabbit is at the far end before the eye follows (Dash 86 studs in 0.16 s, immune). A split wake of four
			-- mint streaks arrives a beat later as a wall of wind 20 tall and hits as it catches up (the lane sweeps from
			-- the start to the far end over 0.42 s). Where the wake catches the rabbit it stands up into a crest 28 tall
			-- (hero element, slot minimum 24). Push.
			movement = { kind = "Dash", distance = 86, duration = 0.16, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.42 } },
			reach = 86,
			windup = 0.6,
			travel = 0.12,
			tail = 1.0,
			damage = 4.0,
			verbs = { { verb = "Push", distance = 14 } },
			hookOps = { AFTERIMAGE },
		},
		F = {
			id = "S04.Turnstile",
			name = "Turnstile",
			archetype = "SPIN",
			-- It plants one heel and spins. A flat ring of wind 32 across whips round three times (three D-S parts);
			-- three upright wind vanes 14 tall ride the ring like a turnstile's arms (hero element, slot minimum 12).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", at = 0, damage = 0.33 },
					{ token = "D-S", at = 0.16, damage = 0.33 },
					{ token = "D-S", at = 0.32, damage = 0.34 },
				},
			},
			reach = 16,
			windup = 0.32,
			travel = 0.04,
			tail = 0.5,
			damage = 1.6,
		},
		R = {
			id = "S04.Overtake",
			name = "Overtake",
			archetype = "CLONES",
			-- Two rabbits start at opposite ends of the lane and run at each other (two L-M sweeps, one from each end, on
			-- the same clock). They cross in the middle with a sonic clap 22 tall. Stun on every hit.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.5, sweep = { duration = 0.36 }, verbs = { { verb = "Stun", duration = 1.4 } } },
					{ token = "L-M", turn = 180, forward = -70, at = 0, damage = 0.5, sweep = { duration = 0.36 }, verbs = { { verb = "Stun", duration = 1.4 } } },
				},
			},
			reach = 70,
			windup = 0.5,
			travel = 0.06,
			tail = 1.0,
			damage = 1.8,
			hookOps = { AFTERIMAGE },
		},
		Q = {
			id = "S04.LastLap",
			name = "Last lap",
			archetype = "CLONES",
			-- It runs the rim of the field so fast the track becomes a solid ring of light with a dust wall 25 tall
			-- (the 1.5 s wind-up). Afterimages peel off every few studs until thirty stand around the ring. The real
			-- rabbit skids to the centre and taps its foot (travel). All thirty kick inward at once (D-L, Pull toward
			-- the centre) and every planted copy kicks too (the hook). A vertical sonic boom cone 50 tall marks the
			-- centre (D-S, Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "target", at = 0, damage = 0.55, verbs = { { verb = "Pull", distance = 10, duration = 0.4 } } },
					{ token = "D-S", scale = 0.85, anchor = "target", at = 0.3, damage = 0.45, verbs = { { verb = "Launch", height = 18, duration = 1.0 } } },
				},
			},
			reach = 40,
			windup = 1.5,
			travel = 0.25,
			tail = 1.6,
			damage = 4.4,
			hookOps = { { op = "detonate", planted = "Afterimage", radius = 10, damage = 1.0 } },
		},
	},
	variants = {},
}

return kit
