-- S19 Snowlens (boreal owl), pet ability overhaul Phase 4 batch 2. Its presence migrates S19.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-3-energy-and-blasts.md ("S19 Snowlens"):
--   Tier 2 · Heavy · moon white and indigo · Power: Optic beams · Hook: Focus.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Heavy tempo
-- class (x1.4 cooldown and damage, +0.15 s wind-up) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes, tokens and verbs are the roster line (owner-approved design); every number
-- not written there is "proposal: S19 batch 2" for the owner's batch review.
--
-- Hook "Focus": an ice lens floats above the field wherever Snowlens last attacked. A later part whose footprint
-- holds the lens adds a focused beam strike under it (`lens` hook op, batch 2 registry, owner S19, lead approved
-- 30 Nov): a disc of `radius` at the lens for `share` of that part's damage, one strike per part, no cap. The M1
-- finisher, E, F, R and Q move the lens to their last part; the first two M1 flicks only strike, so the lens does not
-- hop on every flick.
--
-- Rig (cloud, 30 Nov): SnowlensRig, skinned body-plan bird (BodyPlanProfiles S19). Bones Body, NeckMid, Head,
-- WingL/R, WristL/R, LegL/R, FootL/R, TailFan; sockets are bones: CastOrigin, BeakTip, EyeL/EyeR (beam sockets).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local LENS_STRIKE = { op = "lens", kind = "Lens", radius = 10, share = 0.35, lifetime = 10, plant = false } -- proposal
local LENS = { op = "lens", kind = "Lens", radius = 10, share = 0.35, lifetime = 10 } -- proposal: strike, then move the lens

local kit = {
	id = "S19",
	name = "Snowlens",
	power = "Optic beams",
	tempo = "Heavy", -- roster-3
	residue = "ice", -- frost left where the beams touch (package 5 residue style)
	rarityTier = 2, -- roster-3: Tier 2 (a second set piece on E, residue lasts 4 s)
	-- core: arc white; saturated: moonlit periwinkle (the Director's rings and aura read pale, so the white beam dominates);
	-- dark: night indigo (alpha haze, outline shells), never near-black;
	-- complement: moon gold (the moon's warm rim, thin accents only).
	palette = { core = c(250, 252, 255), saturated = c(168, 176, 255), dark = c(30, 26, 78), complement = c(255, 214, 140), accent = c(206, 214, 255) },
	hook = {
		name = "Focus",
		description = "An ice lens floats above the field wherever Snowlens last attacked. Moves cast under the lens gain a focused beam strike.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Lens shard",
			archetype = "BARRAGE",
			reach = 26, -- design: M1 reach 22-30
			-- Three wing flicks. Each throws a disc of ice that hovers, catches the light and fires a short cold ray down,
			-- 12 tall. Beats: left wing (one disc, BARRAGE D-S), right wing (one disc whose ray stands as a pillar, PILLAR D-S:
			-- the Combos rule wants a different token:archetype per beat), both wings (the big disc, its ray 14 tall, BARRAGE
			-- D-M at 0.85 = radius 18.7).
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, anchor = "target" }, windup = 0.14, travel = 0.12, tail = 0.42, damage = 1.0, cooldown = 0.5, hookOps = { LENS_STRIKE } },
				{ archetype = "PILLAR", footprint = { token = "D-S", scale = 0.85, anchor = "target", side = 4 }, windup = 0.14, travel = 0.12, tail = 0.42, damage = 1.0, cooldown = 0.5, hookOps = { LENS_STRIKE } },
				{
					archetype = "BARRAGE",
					footprint = { token = "D-M", scale = 0.85, anchor = "target" },
					windup = 0.22,
					travel = 0.14,
					tail = 0.52,
					damage = 1.5,
					cooldown = 0.7,
					hookOps = { LENS },
				},
			},
		},
		E = {
			name = "Snow focus",
			archetype = "PILLAR",
			-- A lens 20 across forms 50 studs up. A cone of pale light narrows through it to a point on the floor. The point
			-- flash-freezes into an ice star 30 across. Freeze. Tier 2 second set piece: the star shatters (part 3).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", scale = 0.85, anchor = "target", at = 0, damage = 0.3 }, -- the focused point burns
					{ token = "D-M", scale = 0.85, anchor = "target", at = 0.18, damage = 0.5, verbs = { { verb = "Freeze", duration = 1.6 } } },
					{ token = "D-M", scale = 0.85, anchor = "target", at = 0.62, damage = 0.2, verbs = { { verb = "Launch", height = 10, duration = 0.75 } } },
				},
			},
			reach = 40,
			windup = 0.6,
			travel = 0.15,
			tail = 0.95,
			damage = 4.0,
			hookOps = { LENS },
		},
		F = {
			name = "Defocus",
			archetype = "NOVA",
			-- The lens tips and the beam spreads into a soft blinding fan. Slow.
			footprint = { token = "F-M", sweep = { duration = 0.3 } },
			windup = 0.3,
			travel = 0.05,
			tail = 0.6,
			damage = 1.7,
			verbs = { { verb = "Slow", duration = 3 } },
			hookOps = { LENS },
		},
		R = {
			name = "Parallax frost",
			archetype = "WALL",
			-- Two offset ghost images of an ice wall 20 tall slide down the lane and merge into one solid wall at the end.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "L-M", at = 0, damage = 0.3, sweep = { duration = 0.7 }, verbs = { { verb = "Push", distance = 8 } } },
					{ token = "L-M", at = 0.08, damage = 0.3, sweep = { duration = 0.65 }, verbs = { { verb = "Push", distance = 8 } } },
					{ token = "D-S", scale = 0.85, forward = 62, at = 0.78, damage = 0.4, verbs = { { verb = "Stun", duration = 1.4 } } },
				},
			},
			reach = 70,
			windup = 0.4,
			travel = 0.05,
			tail = 0.65,
			damage = 1.8,
			hookOps = { LENS },
		},
		Q = {
			name = "Diopter field",
			archetype = "BEAM",
			-- Night falls and a full moon stands over the field. Three ice lenses, each bigger than the last, stack between
			-- the moon and the ground. The moonlight narrows to a beam 6 wide and white as a welding arc. The owl turns its
			-- head and the beam draws a slow spiral across the whole field for 2 s, the floor freezing (part 1, the spiral
			-- front reaching each radius on the server clock) and bursting behind it (part 2, 0.35 s behind).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", forward = 30, at = 0, damage = 0.6, sweep = { duration = 2.0 }, verbs = { { verb = "Freeze", duration = 1.2 } } },
					{ token = "D-XL", forward = 30, at = 0.35, damage = 0.4, sweep = { duration = 2.0 }, verbs = { { verb = "Launch", height = 10, duration = 0.8 } } },
				},
			},
			reach = 70, -- the field is centred 30 ahead, so the spiral stays in front of the follow camera (law 1)
			windup = 1.2,
			travel = 0.1,
			tail = 1.4,
			damage = 4.6,
			hookOps = { LENS },
		},
	},
	variants = {},
}

return kit
