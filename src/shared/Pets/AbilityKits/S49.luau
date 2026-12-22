-- S49 Wrathjaw (was Highwater): common hippopotamus, Tier 4, Heavy tempo, storm purple and rage red. Power: rage that
-- grows the body.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S49 Wrathjaw").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S49 batch 2" unless tagged; damage and cooldowns follow the legacy S49 rows
-- (ExtendedRosterCombatMoves S49: press 1.02 / 0.72, line 3.65 / 18, spillway 1.9 / 7.8, mark 1.15 / 11.8, breach
-- 4.65 / 30) so damage per minute holds at today's values (owner: hold damage). Rage grows footprints, never damage.
--
-- Hook, Rage (server op "grow" with hook.taken, AbilityMechanics, batch 2): a rage meter, 0-100, fills from damage
-- the caster takes (hook.taken: perHealth x damage / max health per hit, the avatar's Humanoid or the pet's PetHP)
-- and from damage it deals (per-part `gain onHit`). It empties 12 s after the last gain. Every move reads the meter
-- at acceptance: its footprint and its art scale by 1 + value/100 (normal size up to twice as large), and the
-- hippo's own body grows by the same factor while it casts. The meter rides to clients as abilityKit.hook.rage.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local GROW = { op = "grow", counter = "Rage", max = 2 } -- roster: "from its normal size up to twice as large"
local function hit(amount)
	return { op = "gain", counter = "Rage", amount = amount, onHit = true } -- roster: "fills as it ... deals damage"
end

-- Q: three smashes over the whole field, each bigger (roster: "A second smash follows, then a third, each bigger").
-- Every brick lifts and falls in a wave from the centre to the rim: each smash is a D-XL front sweeping outward.
local qParts = {
	{ token = "D-XL", anchor = "target", scale = 0.85, at = 0, damage = 0.25, sweep = { duration = 0.4 }, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } }, -- roster: "every brick lifts 10 studs"
	{ token = "D-XL", anchor = "target", scale = 1.0, at = 0.85, damage = 0.3, sweep = { duration = 0.45 }, verbs = { { verb = "Launch", height = 13, duration = 0.85 } } },
	{ token = "D-XL", anchor = "target", scale = 1.15, at = 1.75, damage = 0.45, sweep = { duration = 0.5 }, verbs = { { verb = "Launch", height = 16, duration = 0.95 } } }, -- design: Ultimate K.O. launch
}

return {
	id = "S49",
	name = "Wrathjaw",
	tempo = "Heavy", -- roster-1
	rarityTier = 4, -- roster-1: Tier 4 (Q changes the sky, R gains an impact frame)
	residue = "sand", -- cracked floor and brick dust (the Director's ground mark)
	palette = {
		core = c(255, 238, 240), -- white-hot rage core
		saturated = c(232, 36, 52), -- rage red
		dark = c(34, 16, 48), -- deep purple-black haze (alpha-blended smoke, outline shells); not near-black
		complement = c(124, 70, 228), -- storm purple (veins, the brick limbs)
	},
	hook = {
		name = "Rage",
		description = "A rage meter fills as it takes and deals damage. It grows with the meter, from its normal size up to twice as large, and its moves grow with it.",
		counters = { Rage = { max = 100, lifetime = 12 } }, -- proposal: the rage cools 12 s after the last gain
		taken = { counter = "Rage", perHealth = 150 }, -- proposal: two thirds of a health bar fills the meter
	},
	rows = {
		M1 = {
			id = "S49JawPress",
			name = "Smash",
			archetype = "STAMP",
			reach = 28, -- design: M1 reach 22-30
			-- Three double-fisted ground smashes. A pair of giant studded brick forefeet comes down; each smash cracks the
			-- floor in a red star 20 across with shards thrust up 9 tall and throws bricks 12 high, and a dust front rolls
			-- out across the fan (the damage front). Every beat has its own shape: left foot, right foot, both feet.
			-- Beat damage/cooldown keep the legacy 1.02 / 0.72 rate (0.88+0.88+1.45 over 0.65+0.65+0.95 s).
			beats = {
				-- The schema needs a different token or archetype per beat, so the three smashes take the three fan tokens at
				-- about the same reach (F-S 1.15 = 120 deg r27.6, F-M 0.9 = 140 deg r28.8, F-L 0.85 = 160 deg r35.7), widening
				-- with each smash; the roster's F-M is the middle one (logged as built differently).
				-- 1: the left forefoot smashes left of centre; the star opens there and the front rolls out.
				{ archetype = "STAMP", footprint = { token = "F-S", scale = 1.15, sweep = { duration = 0.2 } }, windup = 0.16, travel = 0.05, tail = 0.4, damage = 0.88, cooldown = 0.65, hookOps = { GROW, hit(4) } },
				-- 2: the right forefoot smashes right of centre.
				{ archetype = "STAMP", footprint = { token = "F-M", scale = 0.9, sweep = { duration = 0.2 } }, windup = 0.16, travel = 0.05, tail = 0.4, damage = 0.88, cooldown = 0.65, hookOps = { GROW, hit(4) } },
				-- 3 (finisher): both forefeet together; a star 26 across, shards 14 tall and a white-hot core.
				{
					archetype = "STAMP",
					footprint = { token = "F-L", scale = 0.85, sweep = { duration = 0.24 } },
					windup = 0.26,
					travel = 0.05,
					tail = 0.55,
					damage = 1.45,
					cooldown = 0.95,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { GROW, hit(6) },
				},
			},
		},
		E = {
			id = "S49HighwaterLine",
			name = "Thunderclap",
			archetype = "WAVE",
			-- It claps its front feet together. A shock front 28 tall, a curved wall of compressed air built from faceted
			-- storm-purple panes with a white-hot lip, rolls out across the wide fan and shoves everything it reaches.
			footprint = { token = "F-L", sweep = { duration = 0.55 } },
			windup = 0.6, -- the hippo rears and spreads its forefeet (anticipation >= 25% of the cast)
			travel = 0.05,
			tail = 1.05,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 18 } }, -- roster: "Push"
			hookOps = { GROW, hit(10) },
		},
		F = {
			id = "S49Spillway",
			name = "Leap",
			archetype = "LEAP",
			-- It jumps 40 studs, far too high for its size, and lands; the crater, radius 22, heaves a rim of slabs 13 tall
			-- and a red impact column. Launch.
			footprint = { token = "D-M", anchor = "moveEnd" }, -- roster: "Crater radius 22"
			movement = { kind = "Leap", distance = 30, height = 40, duration = 0.75, immune = true }, -- roster: "jumps 40 studs" (apex)
			windup = 0.7, -- the crouch: anticipation >= 25% of the cast (gate 1: 0.21 at 0.42)
			travel = 0.0,
			tail = 1.65, -- tail >= anticipation + release (gate 2)
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 14, duration = 0.8 } }, -- roster: "Launch"
			hookOps = { GROW, hit(8) },
		},
		R = {
			id = "S49FloodMark",
			name = "Hurl",
			archetype = "METEOR",
			-- It tears a slab of floor 18 across out of the ground and throws it in a high arc; the slab comes down edge first
			-- and stands 18 tall in its crater before it breaks apart.
			footprint = { token = "D-S", anchor = "target" },
			reach = 60,
			-- Tier 4 "R gains an impact frame": the row's juice tier is Heavy (S50 precedent).
			tier = "Heavy",
			windup = 0.55, -- anticipation >= 25% (gate 2: 0.24)
			travel = 0.6, -- the slab's flight
			tail = 1.35, -- tail >= anticipation + release (gate 1: 1.15 < 1.2)
			damage = 1.15,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.2 } }, -- proposal: the slab's landing stuns
			hookOps = { GROW, hit(8) },
		},
		Q = {
			id = "S49ReservoirBreach",
			name = "Strongest there is",
			archetype = "CHARGE",
			-- It roars and swells to 30 tall, purple veins of light across its hide, the floor sinking under its weight. It
			-- raises both forefeet as high as they go and the sky above darkens to red. It brings them down: the whole field
			-- jumps, every brick lifting 10 studs and falling in a wave from the centre to the rim. A second smash follows,
			-- then a third, each bigger.
			footprint = { token = "MULTI", parts = qParts },
			reach = 45, -- the field centre lands ahead of the caster, so the 30-tall hippo stands clear of the follow camera
			windup = 1.6,
			travel = 0.1,
			tail = 1.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = { GROW },
		},
	},
	variants = {},
}
