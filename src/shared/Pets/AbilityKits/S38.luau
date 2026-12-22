-- S38 Chimecrest · red-crowned crane · Tier 3 · Standard · vermilion on ink black. Power: living calligraphy.
-- Kit: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S38 Chimecrest").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence migrates S38
-- (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client layers and the crane performance: src/client/controllers/AbilitySpecies/S38.luau. Body: AtlasPetRig "crane".
-- Row ids keep the legacy move ids (ExtendedRosterCombatMoves S38) so the hotbar and PetMoveNames still match (S38 is not
-- re-themed, so no B-moves patch).
--
-- Hook "Brushwork", built from baseline ops only (no new server op; batch 3 registry "reuse plant / detonate planted /
-- markBonus"): every M1 beat, E chime, F stroke and R arc plants its brush stroke as "Stroke" objects (AbilityMechanics
-- `plant`, lifetime 4: one object every ~6-10 studs along the stroke's floor line, `at = "ring"` points about the part's
-- centre, `at = "lane"` along F's lane). The client draws each stroke hanging in the air for those 4 s. Q paints its
-- character on an upright page beyond the field (lead ruling) and its seal detonates every live Stroke of the caster
-- (`detonate planted = "Stroke"`, a D-S disc of the object's radius at each, no cap). R Marks every enemy it touches;
-- Q carries `markBonus factor = 2, consume`: the seal is Q's first damaging hit, so a Marked enemy takes the seal twice
-- and the Mark is spent on it.
--
-- Numbers are "proposal: batch 3 S38" unless the roster line states them. Times are seconds (T00 header). Damage keeps the
-- legacy rows (M1 1.02, E 1.22, F 1.9, R 1.15, Q 4.65) under Standard; Q's seal takes 0.8 of it because the stroke
-- detonations add hits (0.2 unit per live stroke object over an enemy).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STROKE_LIFE = 4 -- roster: strokes hang 4 s
local STROKE_RADIUS = 6 -- detonation disc per stroke object (proposal)

-- One planted stroke point at polar (r, phase degrees from the aim toward the caster's right) about a part's centre
-- (disc/ring: the centre; fan: vertex + 0.55 radius along the aim). count = 2 plants the mirrored pair (phase + 180).
local function point(r, phase, part, count)
	return { op = "plant", kind = "Stroke", at = "ring", count = count or 1, ringRadius = r, phase = phase, lifetime = STROKE_LIFE, radius = STROKE_RADIUS, part = part }
end

-- Q (lead ruling, built differently, recorded): the character is painted on an upright page beyond the field, so Q
-- plants no objects of its own; the seal (Q's damaging part, the D-XL field) detonates every live Stroke of the caster.
local qOps = {
	{ op = "detonate", planted = "Stroke", damage = 0.2 }, -- every live stroke the caster's other moves left hanging
	{ op = "markBonus", factor = 2, consume = true, shared = true }, -- Marked take the seal twice
}

local kit = {
	id = "S38",
	name = "Chimecrest",
	power = "Living calligraphy",
	tempo = "Standard", -- roster-2
	rarityTier = 3, -- roster-2: Tier 3 (third accent hue: chime bronze; world dim on E; Q second phase: the seal)
	residue = "ink",
	-- core warm paper-white (white-hot), saturated vermilion, dark ink black (warm, the kit's dark layer: solid strokes,
	-- alpha ink smoke), complement parchment (the Director's world dim and sky tint toward paper for Q's fade).
	palette = { core = c(255, 248, 234), saturated = c(226, 58, 30), dark = c(26, 18, 22), complement = c(232, 220, 196) },
	accent = c(214, 160, 70), -- Tier 3 third hue: chime bronze (E's bell, the pendant chimes)
	hook = {
		name = "Brushwork",
		description = "Its attacks hang in the air as black-and-red brush strokes for 4 s. Q completes them into one character and its seal detonates every stroke. Marked enemies take the seal twice.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S38PendantTap",
			name = "Pendant tap",
			archetype = "WAVE",
			reach = 26,
			-- Four pecks, each painting a different stroke 10 tall on the air in front of the crane: dot, horizontal,
			-- falling left, falling right (the four strokes of 文). Distinct token and archetype per beat (G6).
			beats = {
				-- 丶 dot: a teardrop 10 tall pecked onto a disc 12 ahead; the ink lands as a splash.
				{ archetype = "STAMP", footprint = { token = "D-S", scale = 0.85, forward = 12 }, windup = 0.12, travel = 0.04, tail = 0.30, damage = 0.95, cooldown = 0.40,
					hookOps = { point(0, 0) } },
				-- 一 horizontal: a bar 22 wide swept across the fan; an ink wave front runs out to the fan edge.
				{ archetype = "WAVE", footprint = { token = "F-S", scale = 0.85, sweep = { duration = 0.14 } }, windup = 0.12, travel = 0.04, tail = 0.30, damage = 0.95, cooldown = 0.40,
					hookOps = { point(4, 90, nil, 2), point(10, 90, nil, 2) } },
				-- 丿 falling left: the stroke sweeps down-left and its flying-white tail flings a spray of ink drops over a
				-- wider fan turned left.
				{ archetype = "BARRAGE", footprint = { token = "F-M", scale = 0.85, turn = -20 }, windup = 0.13, travel = 0.05, tail = 0.30, damage = 0.95, cooldown = 0.42,
					hookOps = { point(3, 90, nil, 2), point(8, 90, nil, 2) } },
				-- ㇏ falling right (finisher, 14 tall): the heavy flared press lands and an ink ring bursts out.
				{
					archetype = "NOVA",
					footprint = { token = "D-M", scale = 0.85, forward = 9 },
					windup = 0.20,
					travel = 0.05,
					tail = 0.45,
					damage = 1.3,
					cooldown = 0.58,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { point(4, 90, nil, 2), point(9, 90, nil, 2) },
				},
			},
		},
		E = {
			id = "S38ThreeChimePeal",
			name = "Three-chime peal",
			archetype = "PILLAR",
			-- A bronze bell hangs 46 up over the target and is struck three times. Each chime unrolls a vertical brush
			-- stroke 40 tall from the bell to the floor like a falling banner (left, centre, right); ink splashes out
			-- along the floor across the whole disc from each landing.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "target", at = 0, damage = 0.3 },
					{ token = "D-M", anchor = "target", at = 0.32, damage = 0.3 },
					{ token = "D-M", anchor = "target", at = 0.64, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 40,
			windup = 0.62,
			travel = 0.1, -- each banner falls in 0.1 s
			tail = 1.0,
			damage = 1.22,
			cooldown = 18,
			hookOps = { point(10, -90, 1), point(0, 0, 2), point(10, 90, 3) },
		},
		F = {
			id = "S38SilentBrush",
			name = "Silent brush",
			archetype = "RUSH",
			-- The crane glides the lane without a sound, wing tip dragging; one long horizontal stroke 70 long hangs along
			-- its path, banked toward the camera. 0.5 s after it begins the stroke is cut: a white cut line runs its length
			-- and ink fins 13 tall burst up along it. The two halves hang on (the planted stroke).
			movement = { kind = "Dash", distance = 44, duration = 0.35, start = 0, immune = true },
			footprint = { token = "L-M" },
			reach = 70,
			windup = 0.42,
			travel = 0.15, -- after the glide: the cut lands 0.5 s after the stroke began
			tail = 0.75,
			damage = 1.9,
			cooldown = 7.8,
			hookOps = { { op = "plant", kind = "Stroke", at = "lane", count = 6, lifetime = STROKE_LIFE, radius = STROKE_RADIUS } },
		},
		R = {
			id = "S38BellCrossing",
			name = "Bell crossing",
			archetype = "SPIN",
			-- The crane pirouettes with both wings out; each wing throws an upright brush arc 18 tall that sweeps out
			-- across the fan, the two crossing in its middle and leaving a raised 乂 behind them. Marks every enemy
			-- touched (the seal's double hit).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "F-M", at = 0, damage = 0.5, sweep = { duration = 0.4 } },
					{ token = "F-M", at = 0.06, damage = 0.5, sweep = { duration = 0.4 } },
				},
			},
			reach = 32,
			windup = 0.48,
			travel = 0.05,
			tail = 0.9,
			damage = 1.15,
			cooldown = 11.8,
			verbs = { { verb = "Mark", lifetime = 10 } },
			hookOps = {
				point(5, 52, 1, 2), point(11, 52, 1, 2), point(17, 52, 1, 2),
				point(5, -52, 2, 2), point(11, -52, 2, 2), point(17, -52, 2, 2),
			},
		},
		Q = {
			id = "S38CalligraphyOfSound",
			name = "Calligraphy of sound",
			archetype = "MARK",
			-- The world fades to paper white (world-space paper over the field, a scroll arc and an upright page 58 ahead).
			-- The crane dances five strokes in 1.5 s, painting 本 in black on the upright page (lead ruling: the strokes are
			-- drawn at 0.46 of the kit's 50 so the whole character fits the follow camera; built differently, recorded). The
			-- character hangs for a beat; a vermilion seal 30 wide slams onto the page beside it and every stroke detonates.
			-- The damage is the D-XL field. Marked enemies take the seal twice.
			footprint = { token = "D-XL", forward = 24 },
			reach = 64,
			windup = 1.3, -- paper fade 0.6 s, the crane rises and loads the brush
			travel = 2.1, -- five strokes 1.5 s (release = the first stroke), hold 0.35 s, seal falls 0.25 s
			tail = 1.6,
			damage = 4.2, -- legacy 4.65 x 0.9: the detonations of other moves' live strokes add 0.2 unit per object over an enemy
			cooldown = 30,
			hookOps = qOps,
		},
	},
	variants = {},
}

return kit
