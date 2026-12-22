-- S27 Deepcall (was Hollowbell): humpback whale, pet ability overhaul Phase 4 batch 7. Its presence migrates S27.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S27 Deepcall"):
-- Tier 3 · Heavy · deep blue and trident gold · Power: Sea-beast summoner · Hook: King of the deep.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, before the Heavy tempo class
-- (x1.4 cooldown and damage, +0.15 s wind-up) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S27 batch 7". Damage sums follow the legacy S27 rows (ExtendedRosterCombatMoves S27:
-- 1.02 / 3.65 / 1.9 / 1.15 x 2 / 1.55 x 3). Row ids keep the legacy move ids (hotbar, cooldowns, PetMoveNames and the
-- BodyPlanProfiles interim cast poses); the B-moves patch renames them.
-- Decisions: D:\Roblox\SuperheroPets\ability\S27\PROGRESS.md ("Decisions").
--
-- Hook "King of the deep" (no server op; batch 7 lead ruling 10 Dec): each call (swordfish, crab claw, fluke, sharks,
-- kelp, kraken and whale) is a MULTI pair on the SAME footprint: part A lands when the creature breaches, part B when it
-- dives back. Shares sum to the row's damage (damage held, no cap, zone-scoped by package 2's contact). M1 beats are
-- MULTI too; their shape keys stay distinct by archetype (MULTI:WAVE, MULTI:CAGE, MULTI:STAMP). F's whirlpool is not
-- a creature: its part B is the vortex's centre collapse. Q is the kit's "two hits": the tentacle slam and the whale's
-- landing on the kraken.
--
-- Rig: DeepcallRig, skinned body-plan kind `swimmer` (20 studs long, hovers 2.5). The pet performs every move itself.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local kit = {
	id = "S27",
	name = "Deepcall",
	power = "Sea-beast summoner",
	tempo = "Heavy", -- roster-4
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue, world dim on E, the Q gains a second phase)
	residue = "ink", -- dark standing water: the floor the calls rise out of
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe: saturated and dark read dark on the floor. Species art: AbilitySpecies/S27.luau ART.
	palette = { core = c(236, 196, 110), saturated = c(22, 58, 140), dark = c(20, 32, 70), complement = c(214, 164, 52) },
	hook = {
		name = "King of the deep",
		description = "Deepcall calls sea creatures out of the floor as if it were ocean. Each call hits when it breaches and hits again when it dives back.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S27BellNote",
			name = "Tide call",
			archetype = "STAMP",
			reach = 32, -- the finisher's F-M
			-- Three calls (roster): a spectral swordfish spears through the lane and dives back; a giant crab claw 12 tall
			-- bursts up, snaps shut and drags back under; the whale's fluke rises, slaps across the fan and slides back down.
			beats = {
				{
					archetype = "WAVE",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "L-S", scale = 0.9, at = 0, damage = 0.6, sweep = { duration = 0.14 } },
							{ token = "L-S", scale = 0.9, at = 0.45, damage = 0.4 },
						},
					},
					windup = 0.18,
					travel = 0.04,
					tail = 0.85, -- covers the dive-back (0.45) and its spray
					damage = 1.0,
					cooldown = 0.45,
				},
				{
					archetype = "CAGE",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "D-S", scale = 0.75, forward = 15, at = 0, damage = 0.6 },
							{ token = "D-S", scale = 0.75, forward = 15, at = 0.5, damage = 0.4, verbs = { { verb = "Pull", distance = 4, duration = 0.2 } } },
						},
					},
					windup = 0.2,
					travel = 0.04,
					tail = 0.9,
					damage = 1.05,
					cooldown = 0.47,
				},
				{
					archetype = "STAMP",
					footprint = {
						token = "MULTI",
						parts = {
							{ token = "F-M", at = 0, damage = 0.6 },
							{ token = "F-M", at = 0.55, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.7 } } },
						},
					},
					windup = 0.3, -- stage law: anticipation >= 25% of the beat (0.45 with Heavy's +0.15)
					travel = 0.05,
					tail = 1.0,
					damage = 1.5,
					cooldown = 0.62,
				},
			},
		},
		E = {
			id = "S27SoundingBell",
			name = "Shark run",
			archetype = "RUSH",
			-- Six spectral sharks 14 long breach along the lane in a line, jaws open, each arcing 20 studs out of the floor
			-- (part A, the breach front sweeps the lane) and back in 14 further on (part B, the dive-back front 0.6 s later).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-L", at = 0, damage = 0.6, sweep = { duration = 0.7 } },
					{ token = "L-L", at = 0.6, damage = 0.4, sweep = { duration = 0.7 }, verbs = { { verb = "Launch", height = 12, duration = 0.8 } } },
				},
			},
			reach = 95,
			windup = 0.6,
			travel = 0.05,
			tail = 1.6,
			damage = 3.65,
			cooldown = 18, -- legacy S27SoundingBell
		},
		F = {
			id = "S27BottomEcho",
			name = "Whirlpool",
			archetype = "VORTEX",
			-- The floor turns to dark water and spins (part A: Slow); the vortex collapses at its centre in a geyser (part B,
			-- same D-M footprint, Launch). Lead 10 Dec: displacement only on the last contact of each row (DPM held). Centred 24 ahead so the rim's near edge is 2 ahead of the caster (the 20-stud whale's body is culled).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", forward = 24, at = 0, damage = 0.6, verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-M", forward = 24, at = 0.7, damage = 0.4, verbs = { { verb = "Launch", height = 10, duration = 0.7 } } },
				},
			},
			reach = 46,
			windup = 0.45,
			travel = 0.05,
			tail = 1.3,
			damage = 1.9,
			cooldown = 7.8, -- legacy S27BottomEcho
		},
		R = {
			id = "S27DepthInterval",
			name = "Sea wall",
			archetype = "ERUPT",
			-- A ring of giant kelp and coral 26 tall bursts up at radius 14 to 24 around the caster and sways (part A, Guard
			-- inside), then sinks back into the floor (part B, the dive-back).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "RING", inner = 14, outer = 24, anchor = "caster", at = 0, damage = 0.6 },
					{ token = "RING", inner = 14, outer = 24, anchor = "caster", at = 0.75, damage = 0.4, verbs = { { verb = "Slow", duration = 2 } } },
				},
			},
			reach = 24,
			windup = 0.5,
			travel = 0.05,
			tail = 1.6,
			damage = 2.3,
			cooldown = 11.8, -- legacy S27DepthInterval
			verbs = { { verb = "Guard", duration = 3, radius = 14 } },
		},
		Q = {
			id = "S27OceanFloor",
			name = "Release the deep",
			archetype = "COLOSSUS",
			-- The field becomes open sea under a dimmed sky; a shadow bigger than the field passes beneath; eight tentacles
			-- 50 tall rise round the rim and the kraken's head breaks the surface at the centre (the wind-up). Phase 1: the
			-- tentacles slam inward (part A, Stun). Phase 2: the humpback breaches over all of it and lands on the kraken
			-- (part B, K.O. launch). About 5 s. Centred 46 ahead: the D-XL's near edge is 6 ahead of the caster.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", forward = 46, at = 0, damage = 0.45, verbs = { { verb = "Stun", duration = 1.5 } } },
					{ token = "D-XL", forward = 46, at = 1.1, damage = 0.55, verbs = { { verb = "Launch", height = 14, duration = 0.9 } } },
				},
			},
			reach = 86,
			windup = 1.5,
			travel = 0.1,
			tail = 3.1,
			damage = 4.65,
			cooldown = 30, -- legacy S27OceanFloor
		},
	},
	variants = {},
}

return kit
