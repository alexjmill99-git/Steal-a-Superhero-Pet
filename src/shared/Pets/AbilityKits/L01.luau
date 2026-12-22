-- L01 Stormray: spotted eagle ray, Tier 5, Heavy tempo, thundercloud blue and white gold. Power: living lightning.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("L01 Stormray").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves L01, whose names already match the kit) so the hotbar,
-- cooldown display and PetMoveNames still match.
-- Times are seconds before the Heavy class adds 0.15 s of wind-up and multiplies cooldown and damage by 1.4.
-- Numbers are "proposal: L01" unless tagged; damage sums follow the legacy L01 rows (1.02 / 3.65 / 1.9 / 2.3 / 4.65)
-- so damage per minute holds at today's values before the hook's discharges.
--
-- Hook, Banked charge (reuse of baseline ops, no new op): the moves that bank and turn lay static in the wing wake as
-- a glowing trail of "Static" objects (E: six along the dive route, plant at="path"; F: eight on a ring as the bank
-- flips, plant at="ring"; Q: twelve on the storm ring, part 1). Moves discharge along it: the M1 finisher strikes
-- every standing node without spending it (detonate keep), R's chain jumps through every node and spends them
-- (detonate, the CHAIN's 10-radius node blasts), Q's trunk flash discharges them all (part 4). No hit cap; every
-- detonation queries only the caster's current zone. Each planting and discharge goes out as a ground Mark CastVerb
-- (echo id), which the client draws as the trail and its discharges.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STATIC_LIFE = 10 -- proposal: a banked trail holds its charge 10 s
local STATIC_RADIUS = 8 -- proposal: a node's default discharge radius
local Q_FWD = 60 -- proposal: the field centre ahead of the caster (follow-camera framing for the 46-tall trunk)

local function bank(at, count, extra)
	local op = { op = "plant", kind = "Static", at = at, count = count, lifetime = STATIC_LIFE, radius = STATIC_RADIUS }
	for key, value in extra or {} do
		op[key] = value
	end
	return op
end

return {
	id = "L01",
	name = "Stormray",
	power = "Living lightning",
	tempo = "Heavy", -- roster-3
	rarityTier = 5, -- roster-3: Tier 5 (Q 5-6 s in three phases, idle body trails between casts)
	residue = "electric",
	palette = {
		core = c(255, 251, 232), -- white-hot bolt core
		saturated = c(255, 204, 72), -- lightning gold (bolt glow, the gilded sheet)
		dark = c(46, 56, 74), -- gunmetal (alpha haze behind bolts, lifted bricks, cloud bodies); not near-black
		complement = c(58, 112, 224), -- storm blue (the Director's dim tint, cloud glow, the Q's lit floor)
	},
	hook = {
		name = "Banked charge",
		description = "Every turn it makes banks static in its wing wake as a glowing trail. Its moves discharge along the trail.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "L01SpineZap",
			name = "Spine zap",
			archetype = "WAVE",
			reach = 28, -- design: M1 reach 22-30
			-- Three tail lashes. Each cracks like a whip and throws a forked bolt 14 tall (roster); every beat its own token.
			beats = {
				-- 1: the tail lashes right; the forked bolt rides a crackle crescent out across the narrow fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.1 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45 },
				-- 2: the tail lashes left across the wider fan.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.95 }, windup = 0.12, travel = 0.05, tail = 0.38, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): the tail cracks forward; a twin forked bolt 18 tall races down a short lane, and every banked
				-- node of the trail sparks (strike without spending).
				{
					archetype = "WAVE",
					footprint = { token = "L-S", sweep = { duration = 0.35 } },
					windup = 0.20,
					travel = 0.04,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { { op = "detonate", planted = "Static", keep = true, radius = 6, damage = 0.15 } },
				},
			},
		},
		E = {
			id = "L01GildedTempest",
			name = "Gilded tempest",
			archetype = "DIVE",
			-- It banks over the lane on one wingtip. A sheet of gold lightning 24 tall hangs from that wingtip to the floor
			-- the whole way (roster). The dive runs exactly the server sweep, so the sheet rides the damage front.
			movement = { kind = "Dive", distance = 85, height = 22, duration = 0.5, start = 0, immune = true },
			footprint = { token = "L-L", scale = 0.9, sweep = { duration = 0.5 } },
			reach = 85,
			windup = 0.55,
			travel = 0.05,
			tail = 0.9,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Stun", duration = 1.2 } },
			hookOps = { bank("path", 6) }, -- the bank's wake along the validated dive route
		},
		F = {
			id = "L01BankReversal",
			name = "Bank reversal",
			archetype = "SPIN",
			-- It flips its bank. The trail behind it whips round as a ring (roster).
			footprint = { token = "D-M" },
			reach = 22,
			windup = 0.30,
			travel = 0.03,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Push", distance = 10 } },
			hookOps = { bank("ring", 8, { ringRadius = 14, phase = 22.5 }) },
		},
		R = {
			id = "L01SpineRelay",
			name = "Spine relay",
			archetype = "CHAIN",
			-- The tail spine fires. The bolt jumps along every piece of its trail and through every enemy near it (roster):
			-- the F-M fan from the tail, then a 10-radius blast at every banked node, spending the trail.
			footprint = { token = "F-M" },
			-- Tier 4+ "R gains an impact frame": the row tier plays the Heavy stack (S50 precedent).
			tier = "Heavy",
			windup = 0.40,
			travel = 0.05,
			tail = 0.9,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Stun", duration = 0.8 } },
			hookOps = { { op = "detonate", planted = "Static", radius = 10, damage = 0.35 } },
		},
		Q = {
			id = "L01StormInversion",
			name = "Storm inversion",
			archetype = "ERUPT",
			-- The ray flies one great loop over the field and thundercloud follows its wake until a ring of storm hangs
			-- above. It rolls onto its back. The world inverts. For 2 s lightning strikes upward, dozens of bolts from the
			-- ground into the air, each lifting enemies and bricks with it. Launch. One trunk bolt 12 across rises from the
			-- centre to the ray, and it rights itself in the flash. 6 s in three phases (roster).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", forward = Q_FWD, at = 0, damage = 0.25, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "D-XL", forward = Q_FWD, at = 0.65, damage = 0.2, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					{ token = "D-XL", forward = Q_FWD, at = 1.3, damage = 0.2, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
					-- The trunk: 12 across (radius 12 blast round it), the K.O. launch.
					{ token = "D-S", scale = 0.75, forward = Q_FWD, at = 2.1, damage = 0.35, verbs = { { verb = "Launch", height = 18, duration = 1.0 } } },
				},
			},
			reach = Q_FWD + 40,
			windup = 1.9,
			travel = 0.1,
			tail = 3.85, -- 1.9 + 0.15 + 0.1 + 3.85 = 6.0 s in three phases (Tier 5)
			damage = 4.65,
			cooldown = 30,
			hookOps = {
				bank("ring", 12, { ringRadius = 30, part = 1 }), -- the storm ring's static, under the cloud ring
				{ op = "detonate", planted = "Static", radius = STATIC_RADIUS, damage = 0.15, part = 4 }, -- 30 + 8 stays inside D-XL 40
			},
		},
	},
	variants = {},
}
