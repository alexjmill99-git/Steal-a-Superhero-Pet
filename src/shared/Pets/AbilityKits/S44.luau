-- S44 Zenith: common loon, Tier 3, Standard tempo, primary red, blue and gold. Power: the paragon (flight, strength,
-- heat vision, freeze breath).
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S44 Zenith").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes").
-- Row ids keep the legacy move ids so the hotbar, cooldown display and PetMoveNames (B-moves patch) still match.
-- Numbers are "proposal: S44 batch 2" unless the roster line states them. Damage sums follow the legacy S44 rows
-- (ExtendedRosterCombatMoves S44, beats summed: E 3.65, F 1.9, R 2.3, Q 4.65) so damage per minute holds (owner: hold
-- damage); the hook only grows the footprint and holds damage.
--
-- Hook, the paragon (lead ruling 30 Nov, option 1, the smallest version): a chest emblem fills one third for every
-- E, F, R or Q cast (gain at="accept", unlessSpent). A cast that starts with the emblem full (3) spends it and fires
-- paragon-charged: every placed footprint part x1.2, damage held (S01's spend + scale, AbilityMechanics runWound). The
-- state reaches clients as abilityKit.hook.wind = { counter, before, count, need, spent, scale }; the module draws the
-- emblem filling and the charged version (gold rim, emblem flare). No new server op.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local EMBLEM = {
	{ op = "spend", counter = "Emblem", scale = 1.2 }, -- full emblem: this cast fires charged (need = the counter max, 3)
	{ op = "gain", counter = "Emblem", amount = 1, at = "accept", unlessSpent = true }, -- each power used charges the next
}

return {
	id = "S44",
	name = "Zenith",
	tempo = "Standard", -- roster-1
	rarityTier = 3, -- roster-1: Tier 3 (third accent hue, world dim on E, Q gains a second phase)
	residue = "energy",
	palette = {
		core = c(255, 248, 236), -- white-hot (eye-beam core, impact stars, re-entry point)
		saturated = c(226, 30, 42), -- primary red (heat vision, the re-entry, the fists)
		dark = c(14, 24, 62), -- navy (alpha-blended haze, outline shells, smoke); the palette's dark, not near-black
		complement = c(255, 192, 48), -- gold (emblem, crater rim, star rims)
	},
	accent = c(36, 96, 236), -- Tier 3 third hue, primary blue (freeze breath, the Q shock ring, the cape of water)
	hook = {
		name = "The paragon",
		description = "Flight, strength, heat vision and freezing breath. Each power used charges the others: a chest emblem fills a third with every E, F, R or Q, and the cast that starts with it full fires charged, its footprint 20% larger.",
		counters = { Emblem = { max = 3, lifetime = 20 } },
	},
	rows = {
		M1 = {
			id = "S44WaterlineCall",
			name = "One-two",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Three flying punches; each lands with a comic-book impact star 10 tall. The finisher is an uppercut that
			-- carries the target 15 studs up (lead ruling: "it" = the target; the loon rears up).
			-- Every beat has its own shape (schema): token and archetype differ per beat.
			beats = {
				-- 1: the jab, a red energy fist flies straight down a short lane and bursts in a star 10 tall
				-- (L-S 0.85 clipped to the M1 reach, S01's `clip`).
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, clip = 26 }, windup = 0.14, travel = 0.07, tail = 0.33, damage = 0.95, cooldown = 0.45 },
				-- 2: the cross, the other fist hooks across the front and its stars land along a fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 1.05 }, windup = 0.14, travel = 0.07, tail = 0.33, damage = 0.95, cooldown = 0.45 },
				-- 3 (finisher): the uppercut, a giant fist erupts from the floor under the target, star 16 tall on top.
				{
					archetype = "ERUPT",
					footprint = { token = "D-S", scale = 0.9, anchor = "target" },
					reach = 26,
					windup = 0.22,
					travel = 0.06,
					tail = 0.5,
					damage = 1.35,
					cooldown = 0.6,
					verbs = { { verb = "Launch", height = 15, duration = 0.9 } }, -- roster: "carries it 15 studs up"
				},
			},
		},
		E = {
			id = "S44ZenithSounding",
			name = "Heat vision",
			archetype = "BEAM",
			residue = "fire", -- the scorched beam lines and the eruption print
			-- Twin red beams from its eyes sweep the lane from near to far. The floor behind them glows, then erupts in a
			-- line 20 tall (rising to 28 at the far end so the hero meets the E minimum of 24).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.55, sweep = { duration = 0.6 } }, -- the beams' contact sweeps near to far
					{ token = "L-L", at = 0.2, damage = 0.45, sweep = { duration = 0.6 }, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } }, -- the eruption follows 0.2 s behind the beams (lead review 1 Dec: the held frame shows both; 0.12 broke the release-burst rule)
				},
			},
			windup = 0.65, -- the eyes charge (anticipation >= 25% of the cast: 0.65 / 2.4)
			travel = 0.05,
			tail = 0.9,
			damage = 3.65,
			cooldown = 18,
			hookOps = EMBLEM,
		},
		F = {
			id = "S44ShoreReply",
			name = "Freeze breath",
			archetype = "WAVE",
			residue = "ice", -- the frosted fan
			-- A cone of white breath 18 tall. Enemies frost over. Freeze.
			footprint = { token = "F-M", sweep = { duration = 0.35 } },
			windup = 0.35,
			travel = 0.05,
			tail = 0.6,
			damage = 1.9,
			cooldown = 7.8,
			verbs = { { verb = "Freeze", duration = 1.6 } },
			hookOps = EMBLEM,
		},
		R = {
			id = "S44SplitHorizon",
			name = "Lift and throw",
			archetype = "STAMP",
			-- It rips a chunk of floor 20 across out of the ground, flies up with it and throws it down (the chunk lands
			-- edge-first and stays standing in the floor at an angle through the tail).
			footprint = { token = "D-M", anchor = "target" },
			reach = 40,
			windup = 0.75, -- the rip and the lift
			travel = 0.25, -- the throw down
			tail = 1.1,
			damage = 2.3,
			cooldown = 11.8,
			verbs = { { verb = "Push", distance = 8 }, { verb = "Stun", duration = 1.2 } },
			hookOps = EMBLEM,
		},
		Q = {
			id = "S44StillwaterAnswer",
			name = "From orbit",
			archetype = "DIVE",
			-- It shoots straight up and is gone; the follow camera rides with it (a real Dive, lead ruling). A point of
			-- light, red-hot, re-entry flames around it, comes down fist first at meteor speed. White impact frame (the
			-- Director's Ultimate tier). Crater radius 32 (footprint 34, D-XL 0.85), then the second phase: a shock ring
			-- 30 tall runs out to the rim. The loon stands in the middle, its cape of water still settling.
			movement = { kind = "Dive", distance = 30, height = 34, duration = 1.2, start = 0, immune = true }, -- 34: the zone volume ends 44 above the field floor (EnemyService contains), a higher Dive cancels the cast
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", scale = 0.85, anchor = "moveEnd", at = 0, damage = 0.6, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } }, -- Ultimate K.O. launch
					{ token = "RING", inner = 16, outer = 34, anchor = "moveEnd", at = 0.3, damage = 0.4, verbs = { { verb = "Push", distance = 14 } } }, -- Tier 3 second phase
				},
			},
			reach = 34,
			windup = 1.3,
			travel = 0,
			tail = 2.3,
			damage = 4.65,
			cooldown = 30,
			hookOps = EMBLEM,
		},
	},
	variants = {},
}
