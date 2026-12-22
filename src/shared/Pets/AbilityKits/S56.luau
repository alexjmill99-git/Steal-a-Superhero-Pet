-- S56 Longnight: leopard, Tier 4, Heavy tempo, night indigo and star silver. Power: living shadow.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S56 Longnight").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S56 batch 3" unless tagged.
--
-- Hook, its shadow is alive: the leopard's shadow stands apart from it and repeats every move a beat later from
-- where it stands (the `shadow` op, AbilityMechanics/init, batch 3, lead-approved 1 Dec). Every row names the op
-- with its own shadow point (side/forward in the cast's aim frame) and placement. Damage budget per slot (lead,
-- 1 Dec): leopard + shadow = the legacy slot budget (ExtendedRosterCombatMoves S56, the same sums as S50), so each
-- base damage is budget / 1.5 with the shadow at share 0.5:
--   M1 0.95 / 0.95 / 1.5 -> 0.63 / 0.63 / 1.0;  E 3.6 -> 2.4;  F 1.9 -> 1.27;  R 2.3 -> 1.53;  Q 4.65 -> 3.1.
-- Stolen outline Marks what it tears; every other row carries markBonus (factor 2, consume): a Marked enemy takes
-- the next hit twice (S06's baseline op). The F carries no markBonus, so its own shadow pass never spends a Mark.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local BONUS = { op = "markBonus", factor = 2, consume = true } -- roster: "Marked enemies take the next hit twice"

local function shadow(side, forward, delay, aim)
	return { op = "shadow", side = side, forward = forward, delay = delay, share = 0.5, aim = aim }
end

return {
	id = "S56",
	name = "Longnight",
	tempo = "Heavy", -- roster-2
	rarityTier = 4, -- roster-2: Tier 4 (Q changes the sky, R gains an impact frame)
	residue = "ink",
	palette = {
		core = c(238, 242, 255), -- star silver, white-hot
		saturated = c(112, 104, 232), -- night indigo (moves); the Q's sky is dusk amber (complement)
		dark = c(22, 18, 48), -- night (alpha-blended haze and smoke; the shadow body is near-black with a silver rim)
		complement = c(255, 168, 72), -- dusk amber
	},
	hook = {
		name = "Its shadow is alive",
		description = "The leopard's shadow moves apart from it and repeats each move half a second later from where the shadow stands: a black cut from another angle, a second fall, a second tear down the lane. Night double is the exception: leopard and shadow pounce from opposite sides at the same instant.",
	},
	rows = {
		M1 = {
			id = "S56FrostClaw",
			name = "Frost claw",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three heavy swipes. The leopard's cut is a silver crescent; the shadow's black crescent follows half a
			-- second later from the other side (roster: "from another angle").
			beats = {
				-- 1: right forepaw rakes right to left, a low silver crescent across the front fan.
				{
					archetype = "WAVE",
					footprint = { token = "F-S", scale = 1.1 },
					windup = 0.14, travel = 0.04, tail = 0.30, damage = 0.63, cooldown = 0.45,
					hookOps = { shadow(-9, 6, 0.5, "toward"), BONUS },
				},
				-- 2: left forepaw backhand, a wider crescent; the shadow answers from the right.
				{
					archetype = "WAVE",
					footprint = { token = "F-M" },
					windup = 0.14, travel = 0.04, tail = 0.30, damage = 0.63, cooldown = 0.45,
					hookOps = { shadow(9, 6, 0.5, "toward"), BONUS },
				},
				-- 3 (finisher): both forepaws rear and drive down; a tall vertical four-claw crescent runs a short lane.
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.3 } },
					windup = 0.32, travel = 0.04, tail = 0.45, damage = 1.0, cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { shadow(-10, 8, 0.5, "toward"), BONUS },
				},
			},
		},
		E = {
			id = "S56LongnightFall",
			name = "Longnight fall",
			archetype = "STAMP",
			-- The shadow peels off the floor beside the leopard, climbs a wall that is not there to 30 tall, stands
			-- over the pack as a giant leopard silhouette and falls on it. A beat later it drags itself back over the
			-- same ground (the shadow's repeat, "stay").
			footprint = { token = "D-M", anchor = "target" },
			reach = 34,
			windup = 0.60,
			travel = 0.10,
			tail = 1.0,
			damage = 2.4,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { shadow(-9, -2, 0.5, "stay"), BONUS },
		},
		F = {
			id = "S56StolenOutline",
			name = "Stolen outline",
			archetype = "MARK",
			-- The shadow runs the lane as a running leopard silhouette and tears each enemy's own shadow off it
			-- (Mark). Half a second later it runs the lane again carrying the torn outlines ("stay").
			footprint = { token = "L-L", sweep = { duration = 0.6 } },
			windup = 0.40,
			travel = 0.05,
			tail = 0.45,
			damage = 1.27,
			cooldown = 7.8,
			verbs = { { verb = "Mark", lifetime = 6 } },
			hookOps = { shadow(-6, 0, 0.5, "stay") },
		},
		R = {
			id = "S56NightDouble",
			name = "Night double",
			archetype = "CLONES",
			-- Leopard and shadow pounce from opposite sides at the same instant: the leopard's silver cut comes in
			-- from the left, the shadow's black cut from the right (shadow delay 0, "toward"). Stun.
			footprint = { token = "F-M", side = -8, turn = 30 },
			-- Tier 4 "R gains an impact frame": the per-slot juice override (as S50).
			tier = "Heavy",
			windup = 0.45,
			travel = 0.06,
			tail = 0.9,
			damage = 1.53,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { shadow(12, 4, 0, "toward"), BONUS },
		},
		Q = {
			id = "S56LongEclipse",
			name = "Long eclipse",
			archetype = "COLOSSUS",
			-- Dusk drops; every shadow on the field stretches toward one point, pours together and stands up as a
			-- leopard of solid night 55 tall with stars inside its body and two silver moons for eyes. It prowls a
			-- half circle round the field, opens its jaws over the centre and bites down through the floor. The jaws
			-- close below ground and the field's light returns in a ring (the shadow's repeat, "stay").
			footprint = { token = "D-XL", anchor = "target" },
			reach = 40,
			windup = 2.0,
			travel = 0.12,
			tail = 1.5,
			damage = 3.1,
			cooldown = 30,
			verbs = { { verb = "Launch", height = 12, duration = 0.9 } }, -- design: Ultimate K.O. launch
			hookOps = { shadow(0, 0, 1.0, "stay"), BONUS }, -- after the K.O. launch lands (0.9 s), so the light ring reaches the pack
		},
	},
	variants = {},
}
