-- S01 Springback · pangolin · Tier 1 · Standard · copper and hot orange. Power: kinetic charge.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S01 Springback").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S01 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers: src/client/controllers/AbilitySpecies/S01.luau. Cast performances: src/shared/Pets/S01SpringbackPoses.luau.
--
-- Hook "Wound up", built as written (Phase 4 batch 1, op `spend` + `scale` in AbilityMechanics/init.luau): every move
-- winds the spring on its tail once (gain at = "accept", one wind per cast; the M1 string winds on its finisher). At
-- three winds the next move spends them and is released at double size: every placed footprint part is scaled x2 and
-- the client draws every hero x2. Damage is held (owner, 29 Nov). The cast that spends does not wind. The wind count
-- rides to clients as abilityKit.hook.wind = { before, count, need, spent, scale } and the tail spring shows it.
--
-- Numbers: windup/travel/tail are seconds (T00 header). Cooldowns and damage keep Springback's legacy values
-- (src/shared/Pets/Starters.luau spring: M1 0.48, E 4.2 / 18 s, F 1.8 / 6 s, R 2 x 1.0 / 12 s, Q 3 x 1.6 / 30 s) under
-- the Standard class. Every number the roster line doesn't state is "proposal".

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- The hook (lead, 30 Nov: no wind lifetime, the spring stays wound until it is spent; doubled moves keep their movement).
local SPEND = { op = "spend", counter = "Wind", need = 3, scale = 2 }
local WIND = { op = "gain", counter = "Wind", amount = 1, at = "accept", unlessSpent = true }

local kit = {
	id = "S01",
	name = "Springback",
	power = "Kinetic charge",
	tempo = "Standard",
	residue = "energy",
	-- core white-hot (warm), saturated hot orange, dark deep copper brown (alpha haze and outline shells, never
	-- near-black). `complement` is the Director's world-dim tint: a deep teal, the complement of copper.
	palette = { core = c(255, 244, 226), saturated = c(255, 110, 26), dark = c(66, 30, 14), complement = c(28, 112, 124) },
	accent = c(214, 124, 66), -- second hue (Tier 1: two hues plus the dark accent): copper armour, coils and brick
	hook = {
		name = "Wound up",
		description = "Every move winds the spring on its tail. At three winds the next move is released at double size.",
		counters = { Wind = { max = 3 } },
	},
	rows = {
		M1 = {
			id = "S01.SpringJab",
			name = "Spring jab",
			archetype = "WAVE",
			reach = 26,
			beats = {
				-- Tail jab left of the aim: a coiled shock cone 9 tall with ring ribs fires across a 120° fan.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.9 }, windup = 0.12, travel = 0.04, tail = 0.3, damage = 1.0, cooldown = 0.40, hookOps = { SPEND } },
				-- Tail jab right of the aim, a wider 140° fan, the same coiled cone.
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.12, travel = 0.04, tail = 0.3, damage = 1.0, cooldown = 0.40, hookOps = { SPEND } },
				-- Finisher: the spring uncoils fully down a 30-stud lane and its head slams a shock cone at the far end.
				-- No lane token is that short (L-S at -15% is 13.6 x 42.5), so the hit test is clipped to 30 (lead's
				-- decision 30 Nov, S35 ruling G14): `clip` caps a placed lane's length (AbilityMechanics S01 hunk).
				{
					archetype = "WAVE",
					footprint = { token = "L-S", scale = 0.85, clip = 30, sweep = { duration = 0.12 } },
					windup = 0.22,
					travel = 0.04,
					tail = 0.45,
					damage = 1.45,
					cooldown = 0.55,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { SPEND, WIND },
				},
			},
		},
		E = {
			id = "S01.PressureWave",
			name = "Pressure wave",
			archetype = "FISSURE",
			-- Curls into an armoured ball during the last 0.4 s of the wind-up and rolls 30 studs down the lane; at
			-- release the pressure front runs the whole L-L lane behind the rolling ball, throwing up chevron slabs
			-- 24 tall with orange light between them.
			movement = { kind = "Dash", distance = 30, duration = 0.4, start = -0.4, immune = true },
			footprint = { token = "L-L", sweep = { duration = 0.55 } },
			reach = 95,
			windup = 0.75,
			travel = 0.04,
			tail = 1.3,
			damage = 4.2,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 16 } },
			hookOps = { SPEND, WIND },
		},
		F = {
			id = "S01.RatchetReturn",
			name = "Ratchet return",
			archetype = "RETURN",
			-- The tail fires out as a segmented cable with an open hook; it bites at the far end and reels back,
			-- dragging a shock ridge 12 tall (out over the first pass, home over the second).
			footprint = { token = "L-M", sweep = { duration = 0.28, passes = 2 } },
			windup = 0.45,
			travel = 0.06,
			tail = 0.62,
			damage = 1.8,
			cooldown = 6,
			verbs = { { verb = "Pull", distance = 14, duration = 0.4 } },
			hookOps = { SPEND, WIND },
		},
		R = {
			id = "S01.DoubleWind",
			name = "Double wind",
			archetype = "ERUPT",
			-- Slams its tail into the floor; two coiled spring columns 20 tall punch up 9 studs left and right, each
			-- from a 16-radius crater, and whip outward as they unwind. The disc holds both craters (D-M +15%).
			footprint = { token = "D-M", scale = 1.15 },
			windup = 0.5,
			travel = 0.05,
			tail = 1.2,
			damage = 2.0,
			cooldown = 12,
			verbs = { { verb = "Launch", height = 14, duration = 0.8 } },
			hookOps = { SPEND, WIND },
		},
		Q = {
			id = "S01.Unstrung",
			name = "Unstrung",
			archetype = "LEAP",
			-- Coils tight for 1 s while the floor under it cracks and glows, then fires itself as a cannonball onto the
			-- first crater (r16). One caster arc per cast, so (lead's decision 30 Nov, proposal A) its spectral
			-- armoured cannonball ricochets on to the second (r22) and third (r30) craters: three distinct impacts, each
			-- eruption taller than the last, the last 50 tall, and a released spring 40 long whips out of the last crater.
			movement = { kind = "Leap", distance = 18, height = 12, duration = 0.42, immune = true },
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "moveEnd", at = 0, damage = 0.25, verbs = { { verb = "Push", distance = 10 } } },
					{ token = "D-M", anchor = "moveEnd", forward = 20, at = 0.32, damage = 0.3, verbs = { { verb = "Launch", height = 10, duration = 0.7 } } },
					{ token = "D-L", anchor = "moveEnd", forward = 46, at = 0.64, damage = 0.45, verbs = { { verb = "Launch", height = 18, duration = 0.9 } } },
				},
			},
			reach = 40,
			windup = 1.0,
			travel = 0,
			tail = 1.6,
			damage = 4.8,
			cooldown = 30,
			hookOps = { SPEND, WIND },
		},
	},
	variants = {},
}

return kit
