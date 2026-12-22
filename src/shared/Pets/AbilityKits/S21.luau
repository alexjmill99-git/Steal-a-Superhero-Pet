-- S21 Cragfist (wombat), pet ability overhaul Phase 4 batch 2. Its presence migrates S21.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S21 Cragfist"):
--   Tier 2 · Heavy · basalt grey and magma orange · Power: Rock-skinned strength · Hook: Stored stress.
-- Schema: AbilityKits/T00.luau header (package 2). Times are seconds before the Heavy class adds 0.15 s of wind-up and
-- multiplies cooldown and damage by 1.4; distances in studs. Row ids keep the legacy move ids (ExtendedRosterCombatMoves
-- S21), so the hotbar, cooldown display and PetMoveNames still match (the names are unchanged: S21 is not re-themed).
-- Provenance: the move pictures, archetypes, tokens and sizes named in the roster line are the owner-approved design;
-- every other number is "proposal: S21 batch 2" for the owner's review. Damage sums follow the legacy rows (M1 1.02 a
-- beat, E 3.65, F 1.9, R 2 x 1.15, Q 3 x 1.55), so damage per minute holds at today's values.
--
-- Hook "Stored stress": glowing cracks spread over its body as it fights (every damaging part that hits gains one
-- `stress`, the existing `gain onHit`). At full (6) its next move is a magma version with Burn: batch 2's `spend` +
-- `verb` op (S09 owns it; AbilityMechanics/init.luau hunk): at acceptance, when `stress` holds `need`, the cast takes it
-- and every damaging part of that cast also leaves a real Burn field (Verbs Burn, the S50 casterSide path) where it
-- lands. The state rides to clients as abilityKit.hook.empowered = { verb, counter, stacks, need } on the spending cast
-- and abilityKit.hook.charge = { counter, before, need } on every cast with the op; the body cracks between casts read the
-- owner's AbilityHook<caster> attribute. Studio gate runs pin the counter with the player or Workspace attribute
-- StressFixture = n (0 = never magma, 6 = always).
--
-- Body (cloud, read 30 Nov 06:45): the atlas wombat (AtlasPetRig.Build "S21", recipe wombat, source "fore": CastOrigin on
-- the right forepaw). Performances: AbilitySpecies/S21.luau, keyed by anatomical channel through one map.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook. One counter; it fills in about two M1 strings (proposal) and cools 20 s after the last hit (proposal).
local STRESS_GAIN = { op = "gain", counter = "stress", amount = 1, onHit = true }
local STRESS_SPEND = {
	op = "spend",
	counter = "stress",
	need = 6,
	-- Tier 2: ground residue lasts 4 s. One magma field under each damaging part (tick clamps at 1 s, Verbs LIMITS).
	verb = { verb = "Burn", duration = 4, tick = 1, damage = 0.12, footprint = { token = "D-S", scale = 0.85 } },
	fixture = "StressFixture",
}
local STRESS = { STRESS_SPEND, STRESS_GAIN } -- spend runs at acceptance, gains on each damaging part afterwards

return {
	id = "S21",
	name = "Cragfist",
	power = "Rock-skinned strength",
	tempo = "Heavy", -- roster-1
	rarityTier = 2, -- roster-1: Tier 2 (a second set piece on E, residue 4 s)
	residue = "sand", -- rock dust and cracks (package 5 residue style)
	-- core: white-hot magma; saturated: magma orange; dark: basalt charcoal (alpha-blended dust, outline shells, the
	-- mountain's dark faces; not near-black); complement: a cold slate, the Director's dim tint. stone: the basalt grey of
	-- the summoned rock (brick heroes take the palette, never the floor colour).
	palette = { core = c(255, 238, 206), saturated = c(255, 108, 24), dark = c(46, 44, 52), complement = c(76, 92, 120), stone = c(96, 96, 106) },
	hook = {
		name = "Stored stress",
		description = "Glowing cracks spread over its body as it fights. At full it turns its next move into a magma version with Burn.",
		counters = { stress = { max = 6, lifetime = 20 } },
	},
	rows = {
		M1 = {
			id = "S21BasaltJab",
			name = "Basalt jab",
			archetype = "FISSURE",
			reach = 28, -- design: M1 reach 22-30
			hookOps = STRESS,
			-- Three shoulder shoves into the ground; each raises a row of basalt columns 11 tall like a struck organ.
			-- The roster gives one token (F-M), so the beats differ by archetype (Combos rule: token:archetype unique):
			beats = {
				-- 1: left shoulder. A row of columns runs across the fan at 0.6 r, rising left to right, 7 to 11 tall.
				{ archetype = "FISSURE", footprint = { token = "F-M", scale = 0.88, sweep = { duration = 0.16 } }, windup = 0.12, travel = 0.05, tail = 0.36, damage = 0.95, cooldown = 0.45 },
				-- 2: right shoulder. The row pops column by column across the fan at 0.78 r, right to left, 7 to 11 tall.
				{ archetype = "ERUPT", footprint = { token = "F-M", scale = 0.95, sweep = { duration = 0.16 } }, windup = 0.12, travel = 0.05, tail = 0.36, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): both shoulders. The organ wall: a full arc of columns, 9 tall at the ends and 14 in the
				-- middle, rises from the centre outward.
				{
					archetype = "WALL",
					footprint = { token = "F-M", sweep = { duration = 0.2 } },
					windup = 0.2,
					travel = 0.05,
					tail = 0.52,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S21CragPress",
			name = "Crag press",
			archetype = "STAMP",
			-- A stone fist 24 tall, built of hexagonal columns, punches up at the near end (release) and slams flat along
			-- the lane (travel 0.5: it holds at the top of the punch, then topples onto the lane). The slam drives a wave of basalt columns down the rest of
			-- the lane (sweep 0.35) that ends in an 18-tall burst at the far end (Tier 2: the second set piece).
			footprint = { token = "L-L", sweep = { duration = 0.35 } },
			windup = 0.6,
			travel = 0.5, -- review (1 Dec): the punch holds at its top (past the Director release flash) before the slam
			tail = 1.3,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.2 } }, -- pressed flat (proposal)
			hookOps = STRESS,
		},
		F = {
			id = "S21LoadPoint",
			name = "Load point",
			archetype = "CHARGE",
			-- It presses one paw down. Cracks crawl out for 0.6 s (the wind-up, in three tiers). The disc pops up as one
			-- slab on a heave of columns 13 tall and drops. Launch.
			footprint = { token = "D-S", anchor = "target" },
			reach = 26,
			windup = 0.45,
			travel = 0.05,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 14, duration = 0.8 } },
			hookOps = STRESS,
		},
		R = {
			id = "S21ShearBed",
			name = "Shear bed",
			archetype = "WALL",
			-- The lane splits lengthwise. The left half slides forward 20 studs and the right half back, grinding: the
			-- two sheared fault walls (16-18 tall) rise along the split and grind past each other. Part 1 is the forward
			-- slide (its front runs out the lane; Push 18 carries enemies forward); part 2 is the grinding back slide (its
			-- front runs back from the far end; Slow). No half-lane token exists, so both parts query the whole lane
			-- (G14: nearest token); recorded as built differently.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.6, sweep = { duration = 0.35 }, verbs = { { verb = "Push", distance = 18 } } },
					{ token = "L-M", turn = 180, forward = -70, at = 0.4, damage = 0.4, sweep = { duration = 0.4 }, verbs = { { verb = "Slow", duration = 3 } } },
				},
			},
			windup = 0.55,
			travel = 0.05,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			hookOps = STRESS,
		},
		Q = {
			id = "S21MountainRelease",
			name = "Mountain release",
			archetype = "PILLAR",
			-- It digs in and the cracks on its body go white; the field bulges (the wind-up). A mountain peak 65 tall
			-- erupts under the enemies, strata visible, lifting them to the summit (part 1, Launch). It stands against the
			-- sky for a beat, magma lines race up it and it comes apart in a landslide to every side (part 2, Push).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "target", at = 0, damage = 0.6, verbs = { { verb = "Launch", height = 20, duration = 1.0 } } },
					{ token = "D-L", scale = 1.12, anchor = "target", at = 1.3, damage = 0.4, sweep = { duration = 0.5 }, verbs = { { verb = "Push", distance = 14 } } },
				},
			},
			reach = 42, -- the peak rises around the target pack, ahead of the caster (follow-camera readable)
			windup = 1.6,
			travel = 0.1,
			tail = 2.0,
			damage = 4.65,
			cooldown = 30,
			hookOps = STRESS,
		},
	},
	variants = {},
}
