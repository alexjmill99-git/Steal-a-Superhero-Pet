-- S16 Verdigris (crested newt), pet ability overhaul Phase 4 batch 3. Its presence migrates S16.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S16 Verdigris"):
--   Tier 2 · Standard · copper orange and patina green · Power: Transmutation · Hook: Patina.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: S16 batch 3" for the owner's batch review.
--
-- Hook "Patina" (server op `stage`, batch 3 registry, owner S16, lead approved 1 Dec): every damaging hit of M1, E and F
-- coats the enemy one stage of green crust (three stages, 6 s each, refreshed by every hit). At stage three the enemy
-- is a copper statue: Freeze 2 s and a Mark. R's polish strips every coated enemy in its fan, and each bursts in a ring
-- of green flakes (a D-S disc of 8 for 0.6 x the unit damage x stage/3, no cap). Q coats the whole field to statues as
-- its patina creeps out, then the bell strikes and every statue shatters (the same strip and burst).
-- Lead decisions (1 Dec): `stage` semantics as proposed; graded per-stage slow out of scope.
-- Built differently from the roster line (proposal, step-1 kit read):
--   M1 beats differ in token and archetype (batch 2 G6): spit volley down a short lane (BARRAGE L-S), a fan splash
--     that pops crystals across the fan (ERUPT F-S), a lobbed glob that lands on the target (METEOR D-S, finisher).
--   E's tide climbs to 22 as the roster says; its curling front crest is the 26-tall hero (E minimum 24).
--   F's film is flat; a ring of crystal fronds 13 tall erupts at its rim as the hero (F minimum 12).
--   Q's 45+ hero is a 48-tall copper statue of the newt itself, crest raised, grown from the patina behind the field.
--
-- Rig (cloud): VerdigrisRig, skinned body-plan (BodyPlanPose profile "sprawler"), bones Body, Chest, Front{L,R},
-- FrontLower{L,R}, FrontPaw{L,R}, Head, Gill{L,R}, Jaw, CastOrigin, PortraitAim, Hind{L,R}, HindLower{L,R},
-- HindPaw{L,R}, Tail1-4, Label, GroundFX.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STAGE_NEED = 3 -- roster: three stages
local STAGE_LIFE = 6 -- proposal: a stage clears 6 s after the last hit that coated it
local STATUE_FREEZE = 2.0 -- roster "Freeze"; design range 1.2-2 s
local STATUE_MARK = 6 -- proposal: the statue's Mark (and its held stage) lasts 6 s

-- Patina: one stage per hit; at three the enemy becomes a copper statue (Freeze + Mark).
local function coat(amount, part)
	return {
		op = "stage",
		key = "Patina",
		need = STAGE_NEED,
		amount = amount or 1,
		lifetime = STAGE_LIFE,
		verb = "Freeze",
		duration = STATUE_FREEZE,
		mark = true,
		markLifetime = STATUE_MARK,
		part = part,
	}
end

-- Strip: every coated enemy in the part's footprint loses its patina and bursts in a ring of flakes.
local function strip(share, radius, part, clip)
	return { op = "stage", key = "Patina", need = STAGE_NEED, strip = true, scope = "part", burst = { radius = radius or 8, share = share }, clip = clip, part = part }
end

local kit = {
	id = "S16",
	name = "Verdigris",
	power = "Transmutation",
	tempo = "Standard",
	residue = "ice", -- patina crystal growths left on the floor (package 5 residue style: upright crystal wedges)
	rarityTier = 2,
	-- core: warm white-hot; saturated: chalky verdigris sage (patina); dark: deep bronze-brown (alpha haze, outline
	-- shells); complement: copper orange (statues, polish, the Director's dim tint). accent: bright polished copper.
	palette = { core = c(255, 244, 226), saturated = c(132, 170, 140), dark = c(58, 36, 22), complement = c(214, 116, 56), accent = c(240, 160, 92) },
	hook = {
		name = "Patina",
		description = "Hits coat enemies in green crust in three stages. At stage three the enemy becomes a copper statue: frozen for 2 s and marked. Tarnish reversal strips the crust and every coated enemy bursts in a ring of flakes; Copper winter turns the field to statues and shatters them.",
		counters = {},
		stageKey = "Patina",
		need = STAGE_NEED,
		stageLifetime = STAGE_LIFE,
	},
	rows = {
		M1 = {
			name = "Gill spit",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three spits from the gills. Each splash spreads a bloom of patina on the floor with crystal growths 8 tall
			-- (9 on beat 2, 13 on the finisher). Every beat has its own token and archetype (Combos rule, batch 2 G6).
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.17, travel = 0.08, tail = 0.36, damage = 1.0, cooldown = 0.44, hookOps = { coat(1) } },
				{ archetype = "ERUPT", footprint = { token = "F-S", scale = 0.9 }, windup = 0.17, travel = 0.06, tail = 0.38, damage = 1.0, cooldown = 0.44, hookOps = { coat(1) } },
				{
					archetype = "METEOR",
					footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.28,
					travel = 0.06,
					tail = 0.5,
					damage = 1.6,
					cooldown = 0.62,
					verbs = { { verb = "Push", distance = 6 } },
					hookOps = { coat(1) },
				},
			},
		},
		E = {
			name = "Patina tide",
			archetype = "FISSURE",
			-- A tide of green crystal growth races down the lane, climbing to 22 tall under a curling 26-tall crest, and
			-- turns the floor bricks to weathered copper plates behind it (the Tier 2 second set piece).
			footprint = { token = "L-L", sweep = { duration = 0.75 } },
			reach = 95,
			windup = 0.95,
			travel = 0.05,
			tail = 1.5,
			damage = 4.0,
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			hookOps = { coat(1) },
		},
		F = {
			name = "Verdant film",
			archetype = "NOVA",
			-- A thin skin of green spreads from the caster across floor and enemies; a ring of crystal fronds 13 tall erupts
			-- at its rim as it runs out. Slow.
			footprint = { token = "D-S", sweep = { duration = 0.35 } },
			windup = 0.48,
			travel = 0.03,
			tail = 0.85,
			damage = 1.6,
			verbs = { { verb = "Slow" } },
			hookOps = { coat(1) },
		},
		R = {
			name = "Tarnish reversal",
			archetype = "WAVE",
			-- A wave of bright polish 18 tall sweeps the fan and strips the patina off it. Each coated enemy bursts in a ring
			-- of green flakes.
			footprint = { token = "F-M", sweep = { duration = 0.45 } },
			windup = 0.65,
			travel = 0.04,
			tail = 1.2,
			damage = 1.8,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = { strip(0.6, 8) },
		},
		Q = {
			name = "Copper winter",
			archetype = "TIME",
			-- The newt raises its crest. Patina creeps outward from it over the whole field in the last 1.0 s of the wind-up; at
			-- release the whole field turns at once (part 1 coats every enemy to a statue) under a muted green
			-- sky, beside a 48-tall copper statue of the newt. A second later a single clear bell strikes and every statue
			-- shatters outward (part 2, strip and burst).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", at = 0, damage = 0.35 },
					{ token = "D-L", at = 1.0, damage = 0.65 },
				},
			},
			reach = 30,
			windup = 2.15, -- the crest rises (1.15 s), then the patina creeps over the field (1.0 s); release = the garden turns
			travel = 0.05,
			tail = 1.3,
			damage = 4.6,
			hookOps = { coat(STAGE_NEED, 1), strip(0.5, 8, 2, true) }, -- the shatter is clipped to the field (law 10)
		},
	},
	variants = {},
}

kit.qCreep = 1.0 -- client: the patina creep, the last 1.0 s of the wind-up
kit.qBell = 1.0 -- client: the bell strike, after the first damaging frame
kit.qMonument = { forward = 34, height = 48 } -- client: the copper statue of the newt, behind the field

return kit
