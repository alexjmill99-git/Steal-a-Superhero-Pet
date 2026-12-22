-- S03 Prismhorn · bighorn sheep · Tier 1 · Heavy · cyan and prism rainbow edge. Power: hard-light constructs.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S03 Prismhorn").
-- Schema: AbilityKits/T00.luau and foundation-interfaces.md ("Package 2 publishes"). This module's presence
-- migrates S03 (AbilityKits.IsMigrated); every path stays gated on ReplicatedStorage.AbilityOverhaul.
-- Client hero layers: src/client/controllers/AbilitySpecies/S03.luau. Cast performances: src/shared/Pets/
-- S03PrismhornPoses.luau, composed by the species module at Character+2 (PrismhornRig has no PoseSet, so
-- PetController's legacy starter branch poses it; lead check 30 Nov).
--
-- Hook "Constructs", built as written (op `cover`, batch 1 registry, lead approved 30 Nov): F's door pane and R's
-- six crushed prisms stay standing as real cover for 3 s. The owner's avatar and team pets standing behind a pane
-- (relative to the nearest enemy) hold the encounter's 30% Guard. E shatters every standing pane as an extra hit
-- (detonate planted="Pane" radius=9, a D-S disc at each pane, no cap).
--
-- Numbers: windup/travel/tail are seconds (T00 header); Heavy adds 0.15 s of wind-up and x1.4 cooldown and damage
-- (AbilityMechanics/Tempo). Cooldowns and damage keep Prismhorn's legacy base values (src/shared/Pets/Starters.luau
-- `prism`: M1 0.58 / 1.2, E 20 / 4.4, F 8 / 1.25, R 12 / 2.1, Q 30 / 4.3). Every number the roster line does not
-- state is a proposal (design-step1.md).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- F: the door pane stands at the hinge, 4 studs ahead of the caster, facing the aim.
local DOOR_PANE = { op = "cover", kind = "Pane", at = "front", offset = 4, width = 16, height = 20, depth = 8, lifetime = 3, radius = 9 }
-- R: the six crushed prisms stand on a 6-stud ring round the cage centre.
local CAGE_PANES = { op = "cover", kind = "Pane", at = "ring", count = 6, ringRadius = 6, width = 4, height = 18, depth = 8, lifetime = 3, radius = 9 }

local kit = {
	id = "S03",
	name = "Prismhorn",
	power = "Hard-light constructs",
	tempo = "Heavy",
	residue = "energy",
	-- core white-hot cyan-white, saturated cyan, dark deep teal-navy (alpha haze and outline shells, not black).
	-- `complement` is the Director's world-dim and sky tint: a violet that sets off the cyan.
	palette = { core = c(236, 255, 255), saturated = c(0, 210, 255), dark = c(8, 42, 66), complement = c(120, 60, 220) },
	accent = c(255, 120, 230), -- second hue (Tier 1): the prism rainbow edge reads magenta-first on facet rims
	hook = {
		name = "Constructs",
		description = "Panes stay as real cover for 3 s. Standing behind one grants Guard. E shatters all standing panes as extra hits.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S03.PrismRam",
			name = "Prism ram",
			archetype = "WAVE",
			reach = 24,
			beats = {
				-- Headbutt: a faceted ram-skull of light 10 tall slams forward 20 studs through a 120° fan.
				{ archetype = "WAVE", footprint = { token = "F-S" }, windup = 0.14, travel = 0.06, tail = 0.40, damage = 1.2, cooldown = 0.42 },
				-- Second headbutt from the other horn, a wider 140° fan (scaled 0.85).
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85 }, windup = 0.14, travel = 0.06, tail = 0.40, damage = 1.2, cooldown = 0.42 },
				-- Finisher: a two-step charge (Dash 6) behind a 14-tall skull that bursts down a short lane.
				{
					archetype = "RUSH",
					footprint = { token = "L-S", scale = 0.85 },
					movement = { kind = "Dash", distance = 6, duration = 0.18 },
					windup = 0.20,
					travel = 0.05,
					tail = 0.65, -- tail >= wind-up + dash + travel (0.58 s)
					damage = 1.7,
					cooldown = 0.58,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S03.SplitBarrier",
			name = "Split barrier",
			archetype = "NOVA",
			-- Release: a hexagonal shield dome 26 tall snaps up round the caster and holds 0.5 s with Guard (travel
			-- 0.55 is the hold); then every panel fires outward as a spinning blade (disc sweep 0.22 s). Every standing
			-- pane shatters at the same time as extra hits.
			footprint = { token = "D-M", sweep = { duration = 0.22 } },
			reach = 22,
			windup = 0.60,
			travel = 0.55,
			tail = 1.40,
			damage = 4.4,
			cooldown = 20,
			verbs = { { verb = "Guard", duration = 0.6, radius = 22 } },
			hookOps = { { op = "detonate", planted = "Pane", radius = 9, damage = 1.0 } },
		},
		F = {
			id = "S03.FacetHinge",
			name = "Facet hinge",
			archetype = "WALL",
			-- A pane 20 tall and 16 wide swings 90° on a hinge at the caster's side and slams shut across the lane; the
			-- slam drives a facet wall 20 tall down the lane (sweep 0.35 s). Push. The pane stays at the hinge 3 s.
			footprint = { token = "L-M", scale = 0.85, sweep = { duration = 0.35 } },
			windup = 0.30,
			travel = 0.08,
			tail = 0.70,
			damage = 1.25,
			cooldown = 8,
			verbs = { { verb = "Push", distance = 18 } },
			hookOps = { DOOR_PANE },
		},
		R = {
			id = "S03.BevelLock",
			name = "Bevel lock",
			archetype = "CAGE",
			-- Six prisms 22 tall rise round the target area and lean in until their tips meet; a rainbow beam ring joins
			-- the tips (release) and the cage crushes inward (contact). Stun. The crushed prisms stand 3 s as cover.
			footprint = { token = "D-S", anchor = "target" },
			reach = 40,
			windup = 0.40,
			travel = 0.25,
			tail = 0.90,
			damage = 2.1,
			cooldown = 12,
			verbs = { { verb = "Stun", duration = 1.6 } },
			hookOps = { CAGE_PANES },
		},
		Q = {
			id = "S03.VaultOfFacets",
			name = "Vault of facets",
			archetype = "DOMAIN",
			-- A crystal cathedral 55 tall assembles pane by pane over the field during the 1.15 s wind-up. Light
			-- entering the top splits into seven coloured searchlight beams that sweep the inside for 1.5 s (three
			-- passes); the vault implodes into a single white point (Pull) and bursts (Launch).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-L", anchor = "target", at = 0, damage = 0.14 },
					{ token = "D-L", anchor = "target", at = 0.5, damage = 0.14 },
					{ token = "D-L", anchor = "target", at = 1.0, damage = 0.14 },
					{ token = "D-L", anchor = "target", at = 1.5, damage = 0.16, verbs = { { verb = "Pull", distance = 12, duration = 0.3 } } },
					{ token = "D-L", anchor = "target", at = 1.8, damage = 0.42, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 26,
			windup = 1.00,
			travel = 0.10,
			tail = 1.40,
			damage = 4.3,
			cooldown = 30,
		},
	},
	variants = {},
}

return kit
