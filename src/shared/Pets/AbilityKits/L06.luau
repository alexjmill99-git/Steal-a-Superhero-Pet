-- L06 Belltusk: wild boar, Tier 3, Heavy tempo, polished brass and oxblood. Power: unstoppable momentum.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("L06 Belltusk").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves L06), whose names already match the kit (no B-moves patch).
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: L06 batch 5" unless tagged; damage sums follow the legacy L06 rows (1.02 / 3.65 / 1.9 / 2.3 /
-- 4.65) so damage per minute holds before the hook.
--
-- Hook, Momentum: distance run before a hit adds to it (S24's `travel` op, AbilityMechanics/Ops/travel.luau, reused as
-- is; lead ruling 2 Dec 17:58): +1 Momentum per 10 horizontal studs the caster travels, at most 6, empty 3 s after the
-- last gain. The next E, F, R or Q spends it all for +8% damage per stack (baseline `spend`); M1 only builds it. The
-- brass shoulder plate glows brighter with it (clients read abilityKit.hook.travel and the AbilityHookL06 counter).
-- Q (lead ruling 2 Dec 17:58, built differently: S40 precedent): a 16-stud lunge, then the colossus head charges the
-- L-XL lane on the server sweep front (part 1); part 2 is the same lane turned 180 degrees (origin at the far end),
-- swept far -> near as the broken buttress falls back along it.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local TRAVEL = { op = "travel", counter = "Momentum", studs = 10 }
local SPEND = { op = "spend", counter = "Momentum", damagePerStack = 0.08 }

return {
	id = "L06",
	name = "Belltusk",
	power = "Unstoppable momentum",
	tempo = "Heavy", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (a third accent hue: smoke-grey stone; world dim on E; the Q's second phase)
	residue = "sand",
	palette = {
		core = c(255, 244, 214), -- white-hot brass (tusk tips, edges, the bell rim, the gong boss)
		saturated = c(72, 18, 24), -- oxblood enamel (bands, nose disc; reads dark on the floor for the Director rings)
		dark = c(46, 14, 20), -- oxblood-black (alpha-blended hazes, dust, outline shells); not near-black
		complement = c(214, 158, 52), -- polished brass (crescents, ram, gong, shards, the colossus bricks)
		-- Species accents (art only): smoke-grey stone c(124, 122, 128) for the Q buttress; burnished brass c(150, 104, 40).
	},
	hook = {
		name = "Momentum",
		description = "Distance run before a hit adds to it: every 10 studs it travels adds a Momentum (up to 6; it empties 3 s after it stops gaining). The next E, F, R or Q spends all Momentum for +8% damage per stack. The brass shoulder plate glows brighter the further it has run.",
		counters = { Momentum = { max = 6, lifetime = 3.0 } },
	},
	rows = {
		M1 = {
			id = "L06TuskKnock",
			name = "Tusk knock",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three tusk tosses, each flinging a brass crescent 11 tall upward; the finisher is a shoulder barge that rings
			-- like a gong (a brass bell 13 tall). Every beat has its own token or archetype (Combos rule).
			beats = {
				-- 1: right tusk toss; the crescent sweeps right -> left across the fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.9 }, windup = 0.14, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { TRAVEL } },
				-- 2: left tusk toss; the crescent sweeps left -> right across the narrower, deeper fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.15 }, windup = 0.14, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45, hookOps = { TRAVEL } },
				-- 3: both tusks; a V of two crescents flies down the short lane.
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.2 } }, windup = 0.16, travel = 0.05, tail = 0.4, damage = 1.0, cooldown = 0.45, hookOps = { TRAVEL } },
				-- 4 (finisher): the shoulder barge; a brass bell 13 tall rings over the barge point.
				{
					archetype = "RUSH",
					footprint = { token = "D-S", scale = 0.8, anchor = "moveEnd" },
					movement = { kind = "Dash", distance = 8, duration = 0.16 },
					windup = 0.24,
					travel = 0.04,
					tail = 0.5,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { TRAVEL },
				},
			},
		},
		E = {
			id = "L06GiltRam",
			name = "Gilt ram",
			archetype = "RUSH",
			-- A straight charge. A brass ram's-head construct 22 tall (its curled horns crest at 26) forms ahead of the boar
			-- and ploughs a furrow to the lane end, sweeping the lane; the caster dashes 30 behind it. Push to the end of
			-- the lane (roster).
			movement = { kind = "Dash", distance = 30, duration = 0.4, start = 0, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.55 } },
			reach = 95,
			windup = 0.6,
			travel = 0.05,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 30 } }, -- proposal: "push to the end of the lane"
			hookOps = { SPEND, TRAVEL },
		},
		F = {
			id = "L06ShoulderCheck",
			name = "Shoulder check",
			archetype = "LEAP",
			-- A short hop and a sideways slam; a gong-shaped shock disc 18 tall stands upright at the impact for a moment.
			movement = { kind = "Leap", distance = 10, height = 5, duration = 0.3, start = -0.3, immune = true },
			footprint = { token = "D-S", anchor = "moveEnd" },
			reach = 26,
			windup = 0.32,
			travel = 0.04,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 12 } },
			hookOps = { SPEND, TRAVEL },
		},
		R = {
			id = "L06LoadTransfer",
			name = "Load transfer",
			archetype = "CHARGE",
			-- It digs in and paws the ground three times (three charge tiers) while the plate goes white, then releases a
			-- cone of brass shards 20 tall across the fan.
			footprint = { token = "F-M" },
			windup = 0.75,
			travel = 0.05,
			tail = 1.0,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 8 } },
			hookOps = { SPEND, TRAVEL },
		},
		Q = {
			id = "L06LastButtress",
			name = "Last buttress",
			archetype = "RUSH",
			-- The boar backs up and a runway of light lays itself down the lane. It lunges; a brass colossus head 45 tall,
			-- tusks and all, builds around it brick by brick and charges on down the lane (part 1, the sweep front). At the
			-- lane end it breaks through an invisible wall that appears as a cathedral buttress; the buttress falls back
			-- along the lane as a second hit (part 2: the lane turned 180 degrees, origin at the far end, swept far -> near).
			movement = { kind = "Dash", distance = 16, duration = 0.35, start = 0, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-XL", anchor = "caster", at = 0, damage = 0.62, sweep = { duration = 1.0 },
						verbs = { { verb = "Push", distance = 12 } } },
					{ token = "L-XL", scale = 0.97, anchor = "caster", turn = 180, forward = -126, at = 1.25, damage = 0.38,
						sweep = { duration = 0.6 },
						verbs = { { verb = "Launch", height = 12, duration = 0.9 } } }, -- proposal: the Ultimate K.O. launch
				},
			},
			reach = 130,
			windup = 1.6,
			travel = 0.1,
			tail = 2.6,
			damage = 4.65,
			cooldown = 30,
			hookOps = { SPEND, TRAVEL },
		},
	},
	variants = {},
}
