-- S47 Sunorbit: bison, Tier 3, Heavy tempo, burnt orange and solar yellow. Power: solar fire.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S47 Sunorbit").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids and names (no re-theme), so the hotbar, cooldown display and PetMoveNames match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S47" unless tagged; damage sums follow the legacy S47 rows
-- (ExtendedRosterCombatMoves S47: 1.02 / 3.65 / 1.9 / 2.3 / 1.55 x 3) so damage per minute holds at today's values.
--
-- Hook, Orbit (existing ops only, batch 4 registry "reuse"): small suns circle its mane, up to three. Every damaging
-- part that hits banks one sun (baseline `gain` onHit); E, F, R and Q spend every banked sun at acceptance for extra
-- blasts (baseline `spend` damagePerStack: +10% damage per sun on every part of that cast), drawn as the spent suns
-- flying with the cast and bursting at its contact. The M1 finisher throws the banked suns out and back (visual only;
-- they stay banked). Clients read the count from the owner attribute AbilityHook<key> (counters.Sun).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SUN_GAIN = { op = "gain", counter = "Sun", amount = 1, onHit = true }
local SUN_SPEND = { op = "spend", counter = "Sun", damagePerStack = 0.10 } -- proposal: +10% per sun, +30% at three
local BANK = { SUN_GAIN }
local SPEND_BANK = { SUN_SPEND, SUN_GAIN } -- spend runs at acceptance, gains on each damaging part afterwards

return {
	id = "S47",
	name = "Sunorbit",
	tempo = "Heavy", -- roster-3
	rarityTier = 3, -- roster-3: Tier 3 (third accent hue, world dim on E as well as Q, Q gains a second phase)
	residue = "fire",
	palette = {
		core = c(255, 250, 222), -- incandescent white-yellow (the suns' cores)
		saturated = c(232, 104, 26), -- burnt orange
		dark = c(74, 30, 26), -- maroon-umber (alpha-blended smoke and haze); not near-black
		complement = c(255, 208, 48), -- solar yellow
		accent = c(178, 58, 34), -- Tier 3 third accent: rust red (the Q's reddened sky, the outer ring bands)
	},
	hook = {
		name = "Orbit",
		description = "Small suns circle its mane, up to three. Its hits bank new suns, and its E, F, R and Q spend every banked sun for extra blasts.",
		counters = { Sun = { max = 3, lifetime = 20 } }, -- proposal: the suns fade 20 s after the last bank
	},
	rows = {
		M1 = {
			id = "S47BrowJab",
			name = "Brow jab",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three headbutts. Each throws a sun-coloured shock disc 10 tall (roster); every beat its own shape and token.
			beats = {
				-- 1: the head drives up and right; a tilted shock disc 10 tall flies across the narrow fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = BANK },
				-- 2: the head drives up and left; the disc (11 tall, tilted the other way) flies across the wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.9 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = BANK },
				-- 3 (finisher): rear and slam; a double-rim disc 14 tall runs down a short lane, and every orbiting sun flies
				-- out ahead of it and comes back (roster).
				{
					archetype = "WAVE",
					footprint = { token = "L-S", sweep = { duration = 0.35 } },
					windup = 0.20,
					travel = 0.04,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = BANK,
				},
			},
		},
		E = {
			id = "S47PerihelionSurge",
			name = "Perihelion surge",
			archetype = "RUSH",
			-- It charges with a comet shell of fire 22 tall around its head; the suns spiral around the lane like a drill
			-- (roster). The drill tip rides the server sweep front; the caster dashes 60 of the lane's 95. The furrow
			-- erupts behind it as a cut line of flame (visual tail).
			movement = { kind = "Dash", distance = 60, duration = 0.45, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.5 } },
			reach = 95,
			windup = 0.55,
			travel = 0.05,
			tail = 0.9,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 12 } },
			hookOps = SPEND_BANK,
		},
		F = {
			id = "S47AphelionBrake",
			name = "Aphelion brake",
			archetype = "VORTEX",
			-- It skids to a halt. A sun flung wide swings back on its orbit and drags enemies inward (part 1, Pull), then
			-- crashes into the centre (part 2, the detonation) (roster).
			movement = { kind = "Dash", distance = 12, duration = 0.25, start = 0 },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "moveEnd", at = 0, damage = 0.45, verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } },
					{ token = "D-S", anchor = "moveEnd", scale = 0.85, at = 0.45, damage = 0.55 }, -- tokens scale by at most 15% (design)
				},
			},
			reach = 16,
			windup = 0.40, -- proposal: S47 (0.30 gave a 0.225 anticipation share; the gate asks 0.25+)
			travel = 0.1,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = SPEND_BANK,
		},
		R = {
			id = "S47SlingshotBrow",
			name = "Slingshot brow",
			archetype = "ORBIT",
			-- A sun whips once around the caster on a 30-stud orbit, flattening into a blade of fire 16 tall (roster).
			-- The blade crosses the fan in the last 0.15 s of the wind-up and leaves the fan edge burning at release
			-- (fan sweeps are radial on the server, so no sweep).
			footprint = { token = "F-M" },
			windup = 0.45,
			travel = 0.05,
			tail = 0.8,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = SPEND_BANK,
		},
		Q = {
			id = "S47ThreeBodyPass",
			name = "Three-body pass",
			archetype = "ORBIT",
			-- Three suns 14 across lift off the mane and orbit the field at different heights, speeding up until they blur
			-- into rings; the sky reddens (phase 1). The orbits decay and the suns spiral into the centre one after another;
			-- each impact is a fire column 45 tall, and the third leaves a slow fireball rising (phase 2). Each impact's
			-- fire ring runs out across the field (sweep).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "target", at = 0, damage = 0.3, sweep = { duration = 0.3 } },
					{ token = "D-XL", anchor = "target", at = 0.4, damage = 0.3, sweep = { duration = 0.3 } },
					{
						token = "D-XL",
						anchor = "target",
						at = 0.8,
						damage = 0.4,
						sweep = { duration = 0.3 },
						verbs = { { verb = "Launch", height = 14, duration = 0.9 } }, -- design: Ultimate K.O. launch; bosses flinch
					},
				},
			},
			reach = 40, -- the field centre sits on the target pack ahead of the caster (follow-camera readable)
			windup = 1.8,
			travel = 0.3, -- the first sun's spiral into the centre
			tail = 2.4,
			damage = 4.65,
			cooldown = 30,
			hookOps = SPEND_BANK,
		},
	},
	variants = {},
}
