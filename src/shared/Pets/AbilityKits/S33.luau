-- S33 Cairnshell: giant tortoise, Tier 3, Heavy tempo, weathered stone and moss teal. Power: telekinesis.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S33 Cairnshell").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: S33 batch 3" unless tagged; damage sums follow the legacy S33 rows
-- (ExtendedRosterCombatMoves S33: M1 1.02, E 3.65, F 1.9, R 3 x 0.7667, Q 3 x 1.55) so damage per minute holds.
--
-- Hook, Balance: boulders float in a stack above the shell, up to five. Moves throw them and catch them, and a full
-- stack grants Guard. Server op `balance` (batch 3, lead approved 1 Dec): counter `out` counts the boulders off the
-- stack (stack = 5 - out, so a fresh caster starts full), and 6 s after the last throw every stone drifts home. A cast
-- accepted from a full stack, or a catch that fills it again, gives the caster and team pets within 12 studs the
-- encounter's Guard for 2 s, at most once every 4 s per caster.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local GUARD = { duration = 2, radius = 12, every = 4 } -- proposal: "a full stack grants Guard"

local function balance(throw, catch, part)
	return { op = "balance", counter = "out", throw = throw, catch = catch, part = part, guard = GUARD }
end

-- Q: five boulders fall one by one in an inward spiral around the target point, each a 16-radius crater (D-S),
-- clockwise from straight ahead; the last, the size of a house, crashes in the middle across the whole D-XL field.
local SPIRAL = { 24, 20, 15, 10, 5 } -- studs from the target point (outer reach 24 + 16 = 40, the D-XL edge)
local FALL = 0.32 -- seconds between the spiral's falls
local qParts = {}
for k, radius in SPIRAL do
	local angle = math.rad((k - 1) * 75)
	table.insert(qParts, {
		token = "D-S",
		anchor = "target",
		forward = math.round(radius * math.cos(angle) * 100) / 100,
		side = math.round(radius * math.sin(angle) * 100) / 100,
		at = (k - 1) * FALL,
		damage = 0.09,
	})
end
table.insert(qParts, {
	token = "D-XL",
	anchor = "target",
	at = 5 * FALL + 0.27,
	damage = 0.55,
	verbs = { { verb = "Launch", height = 14, duration = 0.9 } }, -- the house-sized boulder throws the field up
})

return {
	id = "S33",
	name = "Cairnshell",
	tempo = "Heavy", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3
	residue = "sand",
	palette = {
		core = c(246, 240, 214), -- sunlit stone white (telekinetic flash, crater cores)
		-- The Director's rings and aura take `saturated`: olive moss keeps teal to the thin telekinetic threads (the
		-- batch 3 Q hue ruling: teal is taken five times; this kit's Q family is olive moss and warm sandstone).
		saturated = c(92, 108, 40), -- deep olive moss (a brighter olive glowed yellow on the floor rings)
		dark = c(66, 46, 30), -- umber (dust, outline shells, the Q dust layer)
		complement = c(70, 182, 160), -- moss teal (the telekinetic threads only)
	},
	hook = {
		name = "Balance",
		description = "Boulders float in a stack above the shell, up to five. Moves throw them and catch them; a full stack grants Guard to the tortoise and nearby pets (2 s, once every 4 s). Thrown stones drift home 6 s after the last throw.",
		counters = { out = { max = 5, lifetime = 6 } },
	},
	rows = {
		M1 = {
			id = "S33ScuteDrive",
			name = "Scute drive",
			archetype = "BARRAGE",
			reach = 28, -- design: M1 reach 22-30
			-- Three slow head thrusts. Each flings a boulder from the stack, and it comes home along a teal arc.
			beats = {
				-- 1: the boulder skims straight down a short lane and is hauled back high on a teal arc (both ways hit).
				{
					archetype = "RETURN",
					footprint = { token = "L-S", scale = 0.9, sweep = { duration = 0.25, passes = 2 } },
					windup = 0.16,
					travel = 0.06,
					tail = 0.35,
					damage = 0.9,
					cooldown = 0.5,
					hookOps = { balance(1, 1) },
				},
				-- 2: the boulder bursts in the air into a volley of chunks across the fan; the chunks re-gather and fly home.
				{
					archetype = "BARRAGE",
					footprint = { token = "F-S" },
					windup = 0.16,
					travel = 0.08,
					tail = 0.35,
					damage = 0.9,
					cooldown = 0.5,
					hookOps = { balance(1, 1) },
				},
				-- 3 (finisher): the boulder is hurled up, swells to 9 across and slams the target; it bounces home.
				{
					archetype = "METEOR",
					footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.24,
					travel = 0.12,
					tail = 0.6,
					damage = 1.4,
					cooldown = 0.7,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { balance(1, 1) },
				},
			},
		},
		E = {
			id = "S33CairnCircle",
			name = "Cairn circle",
			archetype = "ORBIT",
			-- Five standing stones rise around the tortoise and orbit it like a stone circle at a 22-stud radius,
			-- rising and falling 20 studs and crushing the ring on each of three low passes.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", at = 0, damage = 0.3 },
					{ token = "D-M", at = 0.45, damage = 0.3 },
					{ token = "D-M", at = 0.9, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 22,
			windup = 0.45,
			travel = 0.1,
			tail = 0.8,
			damage = 3.65,
			cooldown = 18,
			hookOps = { balance(5, 5, 3) }, -- all five stones leave the stack and come home after the last pass
		},
		F = {
			id = "S33Counterweight",
			name = "Counterweight",
			archetype = "STAMP",
			-- One huge boulder drops on the near end of a stone plank laid down the lane; the far end flips up like a
			-- seesaw and launches everything along it.
			footprint = { token = "L-M", sweep = { duration = 0.3 } },
			windup = 0.35,
			travel = 0.12,
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Launch", height = 14, duration = 0.9 } },
		},
		R = {
			id = "S33StackCollapse",
			name = "Stack collapse",
			archetype = "METEOR",
			-- A cairn of five stones, 30 tall, builds itself on the target and topples across the field.
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.55,
			travel = 0.35,
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 1.5 } },
			hookOps = { balance(5, 0) },
		},
		Q = {
			id = "S33UnbalancedOrbit",
			name = "Unbalanced orbit",
			archetype = "METEOR",
			-- Every stone on the field and five boulders 14 across rise and orbit overhead at 40 studs in a perfect
			-- ring joined by teal light. The tortoise blinks. The ring wobbles, tilts and fails, and the boulders fall
			-- one by one in a spiral of 16-radius craters; the last is the size of a house.
			footprint = { token = "MULTI", parts = qParts },
			reach = 45, -- the spiral lands around the target pack, ahead of the caster (follow-camera readable)
			windup = 1.45,
			travel = 0.1,
			tail = 1.5,
			damage = 4.65,
			cooldown = 30,
			hookOps = { balance(5, 0) },
		},
	},
	variants = {},
}
