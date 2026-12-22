-- S17 Breakwater · walrus · Tier 2 · Heavy · sea glass blue and ivory. Power: force fields.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S17 Breakwater").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S17 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers and the pet performance (BreakwaterRig, skinned body-plan, channel map):
-- src/client/controllers/AbilitySpecies/S17.luau. Species Niagara: src/shared/Vfx/S17BreakwaterNiagara.luau.
--
-- Hook "Force fields", built as written with S03's op `cover` (batch 2 registry "reuse cover"; no new op): the M1
-- finisher's centre pane stays standing 4 s as a real barrier. The owner's avatar and team pets standing behind it
-- (relative to the nearest enemy) hold the encounter's 30% Guard: the baseline's expression of "blocks enemy shots for
-- the team" (no projectile-block seam exists).
--
-- Look (batch 2 lead): force is hexagonal hard-light panes with ivory edges over a deep sea-glass dark; spheres and
-- domes are faceted constructs, never a translucent hero shell.
--
-- Numbers: windup/travel/tail are seconds (T00 header); Heavy adds 0.15 s of wind-up and x1.4 cooldown and damage
-- (AbilityMechanics/Tempo). Cooldowns and damage keep Breakwater's legacy base values (ExtendedRosterCombatMoves S17:
-- M1 0.69 / 1.02, E 18 / 3.65, F 7.8 / 1.9, R 11.8 / 2.3, Q 30 / 4.65). Every number the roster line does not state is
-- "proposal: S17 worker" (D:\Roblox\SuperheroPets\ability\S17\design-step1.md).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- M1 finisher: the centre pane stops 8 studs ahead of the caster and stands 4 s.
local STANDING_PANE = { op = "cover", kind = "Pane", at = "front", offset = 8, width = 14, height = 14, depth = 10, lifetime = 4, radius = 9 }

local kit = {
	id = "S17",
	name = "Breakwater",
	power = "Force fields",
	tempo = "Heavy",
	residue = "energy",
	rarityTier = 2,
	-- core ivory white-hot; saturated deep sea-glass blue (hue 212, value 49%: lead review 30 Nov, the first value
	-- (84, 140, 182) rendered cyan in the Director's Neon rings and crown); dark deep sea-glass (the alpha haze and the
	-- pane fill, never black); complement amber (the Director's world dim); accent warm ivory (pane edges and frames).
	palette = { core = c(255, 251, 238), saturated = c(50, 84, 124), dark = c(16, 40, 62), complement = c(236, 170, 92), accent = c(255, 240, 205) },
	hook = {
		name = "Force fields",
		description = "The third shove of Tusk brace leaves its pane standing for 4 s as a barrier. Allies behind it are guarded from enemy attacks.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S17.TuskBrace",
			name = "Tusk brace",
			archetype = "WALL",
			reach = 36,
			beats = {
				-- The loader needs a different token per beat, so the roster's F-M fan widens through the string: F-S, F-M, F-L.
				-- Shove 1 (left tusk): a folding screen of force panes 12 tall slides out across a 120° fan and shatters.
				{ archetype = "WALL", footprint = { token = "F-S", scale = 1.1, turn = -12, sweep = { duration = 0.16 } }, windup = 0.14, travel = 0.05, tail = 0.36, damage = 1.0, cooldown = 0.48 },
				-- Shove 2 (right tusk): the screen thrown to the right across a 140° fan (the roster's F-M).
				{ archetype = "WALL", footprint = { token = "F-M", scale = 0.85, turn = 12, sweep = { duration = 0.16 } }, windup = 0.14, travel = 0.05, tail = 0.36, damage = 1.0, cooldown = 0.48 },
				-- Shove 3 (both tusks and the chest): a seven-pane screen 14 tall across a 160° fan; the centre pane stays as a
				-- barrier.
				{
					archetype = "WALL",
					footprint = { token = "F-L", scale = 0.85, sweep = { duration = 0.18 } },
					windup = 0.20,
					travel = 0.05,
					tail = 0.50,
					damage = 1.4,
					cooldown = 0.69,
					verbs = { { verb = "Push", distance = 8 } },
					hookOps = { STANDING_PANE },
				},
			},
		},
		E = {
			id = "S17.BubbleBurst",
			name = "Bubble burst",
			archetype = "NOVA",
			-- A hex force bubble forms small at the caster's chest during the wind-up and, at release, expands to 28 tall
			-- (radius 22, centred 6 above the floor) with the disc sweep, pushing everything out with it; it pops with a ring.
			footprint = { token = "D-M", sweep = { duration = 0.35 } },
			reach = 22,
			windup = 0.45,
			travel = 0.05,
			tail = 1.0,
			damage = 3.65,
			cooldown = 18,
			verbs = { { verb = "Push", distance = 18 } },
		},
		F = {
			id = "S17.BatteringPane",
			name = "Battering pane",
			archetype = "STAMP",
			-- A slab of force 20 wide hangs over the lane and hammers down three times: far, middle, near. The L-L lane is
			-- built as three D-S 0.9 pads on the lane line (5.6-90.4 studs along it), one per hammer (design-step1.md).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", scale = 0.9, forward = 76, at = 0, damage = 0.33 },
					{ token = "D-S", scale = 0.9, forward = 48, at = 0.25, damage = 0.33 },
					{ token = "D-S", scale = 0.9, forward = 20, at = 0.5, damage = 0.34 },
				},
			},
			reach = 95,
			windup = 0.30,
			travel = 0.05,
			tail = 0.55,
			damage = 1.9,
			cooldown = 7.8,
		},
		R = {
			id = "S17.Containment",
			name = "Containment",
			archetype = "CAGE",
			-- A sphere of force closes round the pack (contact) and lifts it 10 studs; Stun. The sphere squeezes and drops
			-- them (second part, as they land).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "target", at = 0, damage = 0.45, verbs = { { verb = "Launch", height = 10, duration = 0.85 }, { verb = "Stun", duration = 1.8 } } },
					{ token = "D-S", scale = 0.85, anchor = "target", at = 0.85, damage = 0.55 },
				},
			},
			reach = 40,
			windup = 0.40,
			travel = 0.10,
			tail = 0.70,
			damage = 2.3,
			cooldown = 11.8,
		},
		Q = {
			id = "S17.PressureDome",
			name = "Pressure dome",
			archetype = "DOMAIN",
			-- A dome of force 50 tall closes over the field during the wind-up (light bending on hex facets). Inside it a
			-- second dome grows from the centre (disc sweep 1.6 s, Push outward); everything between the two is pressed
			-- against the outer wall (ring crush, Stun) while floor bricks peel up into a ring wall; the inner dome touches
			-- the outer and both shatter into falling panes (Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", at = 0, damage = 0.18 },
					{ token = "D-XL", at = 0.25, damage = 0.30, sweep = { duration = 1.6 }, verbs = { { verb = "Push", distance = 18 } } },
					{ token = "RING", inner = 28, outer = 40, at = 1.9, damage = 0.22, verbs = { { verb = "Stun", duration = 1.2 } } },
					{ token = "D-XL", at = 2.3, damage = 0.30, verbs = { { verb = "Launch", height = 12, duration = 0.9 } } },
				},
			},
			reach = 40,
			windup = 1.15,
			travel = 0.10,
			tail = 1.40,
			damage = 4.65,
			cooldown = 30,
		},
	},
	variants = {},
}

return kit
