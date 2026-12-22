-- S11 Fogglass (gray treefrog), pet ability overhaul Phase 4 batch 1. Its presence migrates S11.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S11 Fogglass"):
--   Tier 1 · Standard · sea green and soft pink · Power: Illusions · Hook: Illusions.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs.
-- Provenance: the move pictures, archetypes, tokens and the hook are the roster line (owner-approved design); every
-- number the roster line does not state is "proposal: S11 batch 1".
--
-- Hook "Illusions" (server op `markBonus`, S06's registry op, reused): some of what Fogglass shows is false. Every move
-- has false parts that land first and real parts that land last.
--   False: the M1's first three beats (the bubbles' magnified view), E's fog bank, F's two glass copies, R's two ghost
--   images of the field and Q's six giant eyes and their beams. A false part Marks every enemy it hits (Mark verb,
--   4 s, one per target) and deals a light hit (E, F, R, Q: 4-8% of the move; the M1 beats are ordinary hits).
--   Real: the M1 finisher's bubble, E's five lens beams, F's real copy's tongue, R's snap and Q's white bloom. Each
--   carries { op = "markBonus", factor = 2, consume = true, shared = true }: a hit on an enemy carrying this caster's
--   live Mark (or, `shared`, the Fogglass pet's / the avatar's) does double damage and spends the Mark.
-- A false part that lands on an enemy still Marked from an earlier cast also doubles its light hit and then re-Marks it
-- (the op covers every hit of a cast that carries it); the real hit that follows still doubles.
-- Damage hold (owner: hold damage): each row's multiplier is the legacy S11 row (RosterCombatMoves S11) divided by the
-- expected per-enemy share of the row, counting the doubled real hit, so a typical enemy in the footprint takes the
-- legacy damage per cast: E 3.4 / 0.55, F 1.8 / 1.92, R 2.2 / 1.92, Q 4.55 / 1.87 (shares worked in the comments). The
-- M1 finisher is 0.85, doubled to 1.7 on an enemy the combo Marked.
--
-- Rig (cloud): FogglassRig, skinned body-plan (hopper kind). Bones Body, FrontL/R, FrontLowerL/R, FrontPawL/R, Head,
-- CheekL (CastOrigin), CheekR (CastOriginR), Jaw, Mouth, PortraitAim, Eyes, HindL/R, HindLowerL/R, HindPawL/R, Label,
-- GroundFX. The species module poses it; the row ids stay "S11.<slot>" so BodyPlanPose's draft cast poses stay idle.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local ILLUSION = { op = "markBonus", factor = 2, consume = true, shared = true } -- the real hit does double to Marked
local FALSE_MARK = { verb = "Mark", lifetime = 4 } -- an enemy hit by a false image is Marked

-- E: the fog bank rolls the whole lane in 2.5 s (front 38 studs/s); each of the five lenses flashes its beam 0.12 s
-- after the front passes its spot, so the bank's Mark always lands first. Five D-S discs at 18-stud spacing on the
-- centreline cover the 26-wide lane (half-chord 9.3 at the lane edge). Per enemy: fog 0.06 + first beam 2 x 0.188 +
-- 0.6 more beams on average x 0.188 = 0.55 of the row.
local E_SPEED = 95 / 2.5
local eParts = {
	{ token = "L-L", at = 0, damage = 0.06, sweep = { duration = 2.5 }, verbs = { FALSE_MARK, { verb = "Slow", duration = 3 } } },
}
for _, forward in { 9, 27, 45, 63, 81 } do
	table.insert(eParts, { token = "D-S", forward = forward, at = math.round((forward / E_SPEED + 0.12) * 100) / 100, damage = 0.188 })
end

-- Q: the hall stands 28 studs ahead of the caster along the aim (anchor caster, forward 28), so the whole hall, its
-- eyes and the bloom stand in front of the follow camera instead of round it (smoke run: a target-centred field put the
-- camera inside the hexagon). Six lens walls stand on a hexagon of radius 30 round the field, at 30 + 60k degrees off the
-- aim (no wall on the camera side). Wall k fires across the field to wall k + 3: an L-M lane at 0.85 (17 x 59.5) from
-- the wall through the centre; its placement is the hall centre written in the beam's own turned frame. Eyes open at
-- contact (false, the whole field), beams one at a time 0.35 s apart (false), the bloom 0.35 s after the sixth (real).
-- Per enemy: 0.04 + ~1.3 beams x 0.01 + 2 x 0.9 = 1.86 of the row.
local Q_AHEAD = 28
local function r2(x)
	return math.round(x * 100) / 100
end
local qParts = {
	{ token = "D-L", forward = Q_AHEAD, at = 0, damage = 0.04, verbs = { FALSE_MARK } },
}
for k = 0, 5 do
	local theta = 30 + 60 * k + 180 -- the beam runs from wall k toward the centre
	local a = math.rad(theta)
	table.insert(qParts, {
		token = "L-M",
		scale = 0.85,
		turn = theta,
		forward = r2(Q_AHEAD * math.cos(a) - 29.75),
		side = r2(-Q_AHEAD * math.sin(a)),
		at = r2(0.3 + 0.35 * k),
		damage = 0.01,
		verbs = { FALSE_MARK },
	})
end
table.insert(qParts, {
	token = "D-L",
	forward = Q_AHEAD,
	at = 2.4,
	damage = 0.9,
	verbs = { { verb = "Launch", height = 14, duration = 0.9 } },
})

local kit = {
	id = "S11",
	name = "Fogglass",
	power = "Illusions",
	tempo = "Standard", -- roster-2
	rarityTier = 1, -- roster-2: Tier 1 (the floor: two hues plus the dark accent)
	residue = "energy",
	-- core: cool white-hot; saturated: sea green (the frog's lenses and fog); dark: deep sea green (fog, haze and the
	-- ghost shells' alpha layer, never near-black); complement: soft pink (the throat, tongue and the second exposure).
	palette = { core = c(244, 255, 250), saturated = c(46, 214, 170), dark = c(18, 74, 66), complement = c(255, 158, 196) },
	hook = {
		name = "Illusions",
		description = "Some of what it shows is false. Enemies hit by a false image are Marked, and the real hit does double to Marked targets.",
	},
	rows = {
		M1 = {
			name = "Cheek pop",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Each beat spits three glass bubbles 6 across that magnify whatever is behind them, then pop into shard
			-- rings 9 tall. The finisher is one bubble 14 across. Every beat has its own token (Combos rule): a front
			-- fan, a straight lane, a wide fan, the lobbed finisher on the target.
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "F-S" }, windup = 0.14, travel = 0.08, tail = 0.3, damage = 0.95, cooldown = 0.45, verbs = { FALSE_MARK } },
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.85 }, windup = 0.14, travel = 0.08, tail = 0.3, damage = 0.95, cooldown = 0.45, verbs = { FALSE_MARK } },
				{ archetype = "BARRAGE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.14, travel = 0.08, tail = 0.3, damage = 0.95, cooldown = 0.45, verbs = { FALSE_MARK } },
				{
					archetype = "BARRAGE",
					footprint = { token = "D-S", scale = 0.9, anchor = "target" },
					reach = 26,
					windup = 0.2,
					travel = 0.08,
					tail = 0.45,
					damage = 0.85,
					cooldown = 0.62,
					hookOps = { ILLUSION },
				},
			},
		},
		E = {
			name = "Fogbank roll",
			archetype = "ROAMER",
			-- A bank of fog 20 tall rolls down the lane with five giant lenses turning inside it (a wheel 28 across). Each
			-- lens flashes a focused beam down as it passes. Travels for 2.5 s.
			footprint = { token = "MULTI", parts = eParts },
			reach = 95,
			windup = 1.2,
			travel = 0.05,
			tail = 0.85,
			damage = 6.2, -- legacy 3.4 / 0.55 (see eParts)
			hookOps = { ILLUSION },
		},
		F = {
			name = "False shore",
			archetype = "CLONES",
			-- Three copies of the caster (frog copies 13 tall) hop out in a fan and tongue-lash. Two are glass and
			-- shatter. The real one's hit lands last. Marks. The glass copies each lash an F-M turned 25 degrees to their
			-- side, so together they Mark the whole fan; the real tongue sweeps the full F-M and pulls.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", turn = -25, at = 0, damage = 0.05, verbs = { FALSE_MARK } },
					{ token = "F-M", turn = 25, at = 0.12, damage = 0.05, verbs = { FALSE_MARK } },
					{ token = "F-M", at = 0.36, damage = 0.9, verbs = { { verb = "Pull", distance = 8, duration = 0.4 } } },
				},
			},
			reach = 32,
			windup = 0.36,
			travel = 0.08,
			tail = 0.6,
			damage = 0.94, -- legacy 1.8 / 1.92
			hookOps = { ILLUSION },
		},
		R = {
			name = "Double exposure",
			archetype = "TIME",
			-- The field splits into two offset ghost images of itself, pink and green. They slide apart for 0.6 s, then
			-- snap back together. The snap is the hit. Stun.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.08, verbs = { FALSE_MARK } },
					{ token = "D-M", anchor = "target", at = 0.6, damage = 0.92, verbs = { { verb = "Stun", duration = 1.6 } } },
				},
			},
			reach = 40,
			windup = 0.5,
			travel = 0.05,
			tail = 0.8,
			damage = 1.15, -- legacy 2.2 / 1.92
			hookOps = { ILLUSION },
		},
		Q = {
			name = "Hall of dew",
			archetype = "BEAM",
			-- Six lens walls 40 tall rise around the field and start to turn. Each shows a giant frog's eye. The lenses
			-- align one at a time and each fires a beam across the field to its opposite. When all six cross at the
			-- centre the crossing point blooms into a white sphere 40 across (centred 14 up, where the beams cross, so it reads at the default camera). The walls stand on 6-stud glass plinths
			-- (tops 46): the walls are the hero height, the bloom is the payout and reads in frame.
			footprint = { token = "MULTI", parts = qParts },
			reach = 58, -- the hall's far edge (28 + 30)
			windup = 1.5,
			travel = 0.1,
			tail = 1.4,
			damage = 2.43, -- legacy 4.55 / 1.87
			hookOps = { ILLUSION },
		},
	},
	variants = {},
}

return kit
