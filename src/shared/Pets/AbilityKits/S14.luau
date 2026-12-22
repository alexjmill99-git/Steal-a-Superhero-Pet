-- S14 Skyrush (polecat), pet ability overhaul Phase 4 batch 2. Its presence migrates S14.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-1-might-and-motion.md ("S14 Skyrush"):
--   Tier 2 · Standard · silver and sky blue · Power: Elastic body · Hook: Stretch.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs (Standard tempo: today's values).
-- Provenance: the move pictures, archetypes, tokens, sizes and verbs are the roster line (owner-approved design);
-- every other number is "proposal: S14 batch 2" for the owner's batch review.
--
-- Hook "Stretch" (op `stretch` in AbilityMechanics/init.luau, batch 2, lead-approved 30 Nov): the longer a move's
-- wind-up is held, up to 1 s, the further and wider it reaches. At acceptance the server takes the held time h (0..1)
-- and scales every placed footprint part by 1 + (max - 1) * h (radius, width, length; lanes re-clip at walls) through
-- S01's scaleFootprint. Damage is held. No hit or target cap.
--   from = "hold"   (mode A, default): h = the manual RequestCast's `hold` field (BatCombatController sends it when
--                   the key is released, or at 1 s); autonomous pet casts use `pet`; Studio StretchFixture pins h.
--   from = "target" (mode B, fallback if the owner declines the client file): h grows with the chosen target's
--                   distance, 0 at half reach and 1 at full reach ("it stretches to reach its quarry").
-- Clients read abilityKit.hook.stretch = { hold, scale, from }: hero sizes multiply by `scale` and the pet's spine
-- stretches by `hold`. Roster sizes are h = 0; full hold is x1.3 (proposal). M1 stays a tap string (no stretch).
-- To switch the whole kit to mode B, change the one line `local STRETCH_FROM = "hold"` below to "target".
--
-- Rig (cloud, 30 Nov): SkyrushRig, skinned body-plan (BodyPlanPose profile S14), 23 bones incl. CastOrigin, GroundFX,
-- Label sockets. Performances: AbilitySpecies/S14.luau through its channel map (multiplied onto profile.drives).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local STRETCH_FROM = "hold" -- mode A; "target" = mode B (owner fallback)
local STRETCH = { op = "stretch", from = STRETCH_FROM, hold = 1, max = 1.3, pet = 0.6 }

local kit = {
	id = "S14",
	name = "Skyrush",
	power = "Elastic body",
	tempo = "Standard",
	residue = "energy", -- silver wind streaks and scuffs (package 5 residue style)
	rarityTier = 2,
	-- core: cold white; saturated: polished silver with a blue cast (the coat); dark: deep steel blue (alpha haze, sail
	-- seams, cloud bodies; never near-black); complement: warm amber, the Director's dim tint. accent: sky blue, thin
	-- lines only (no cyan or teal anywhere: lead's look ruling).
	palette = { core = c(250, 252, 255), saturated = c(188, 204, 228), dark = c(30, 46, 82), complement = c(236, 170, 92), accent = c(118, 176, 242) },
	hook = {
		name = "Stretch",
		description = "Its body is elastic. The longer a move's wind-up is held, up to 1 s, the further and wider it reaches.",
		counters = {},
	},
	rows = {
		M1 = {
			id = "S14.VaneCut",
			name = "Vane cut",
			archetype = "WAVE",
			reach = 26, -- design: M1 reach 22-30
			-- Its forelegs stretch into long thin wings. Three whip cuts, each an arc 10 tall that bends in flight (left
			-- fan, wider right fan, an overhead cut down a short lane). The finisher's arc wraps round the target and hits
			-- from behind (13 tall, finisher minimum 12). Every beat has its own token.
			beats = {
				{ archetype = "WAVE", footprint = { token = "F-S", turn = -18, sweep = { duration = 0.12 } }, windup = 0.17, travel = 0.06, tail = 0.3, damage = 1.0, cooldown = 0.42 },
				{ archetype = "WAVE", footprint = { token = "F-M", scale = 0.85, turn = 16, sweep = { duration = 0.12 } }, windup = 0.17, travel = 0.06, tail = 0.3, damage = 1.0, cooldown = 0.42 },
				{ archetype = "WAVE", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.14 } }, windup = 0.17, travel = 0.06, tail = 0.3, damage = 1.05, cooldown = 0.42 },
				{
					archetype = "WAVE",
					footprint = { token = "D-S", scale = 0.85, anchor = "target" },
					windup = 0.26,
					travel = 0.12,
					tail = 0.45,
					damage = 1.5,
					cooldown = 0.6,
					verbs = { { verb = "Push", distance = 8 } },
				},
			},
		},
		E = {
			id = "S14.SilverSlipstream",
			name = "Silver slipstream",
			archetype = "DIVE",
			-- It flattens into a ribbon, rides up 25 studs (Dive apex, the hero arch: slot minimum 24) and streams down the
			-- lane as a silver current that lifts everything it passes (the lane sweeps from the start over 0.4 s after the
			-- dive lands). The dive is 36 studs (proposal) so the follow camera stays behind the current and watches it
			-- run away down the lane. Roster width 20: L-L at the token's -15% limit is 22.1 wide (recorded). Launch.
			movement = { kind = "Dive", distance = 36, height = 25, duration = 0.4, start = 0, immune = true },
			footprint = { token = "L-L", scale = 0.85, sweep = { duration = 0.4 } },
			reach = 81,
			windup = 0.7,
			travel = 0.0,
			tail = 1.0,
			damage = 4.0,
			verbs = { { verb = "Launch", height = 14, duration = 0.9 } },
			hookOps = { STRETCH },
		},
		F = {
			id = "S14.SlingLoop",
			name = "Sling loop",
			archetype = "RETURN",
			-- It anchors its tail and flings its body round in a full loop on a 16-stud tether (D-S, the loop flies during
			-- travel and the whole ring lands at contact; the loop band stands 13 tall, slot minimum 12), then snaps back to
			-- the anchor (the second, smaller disc, Pull). Out and back, it hits both ways.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", at = 0, damage = 0.55 },
					{ token = "D-S", scale = 0.85, at = 0.3, damage = 0.45, verbs = { { verb = "Pull", distance = 8, duration = 0.3 } } },
				},
			},
			reach = 16,
			windup = 0.34,
			travel = 0.22,
			tail = 0.5,
			damage = 1.6,
			hookOps = { STRETCH },
		},
		R = {
			id = "S14.ElasticTurn",
			name = "Elastic turn",
			archetype = "WALL",
			-- It stretches into a band across the whole fan, 30 wide and 18 tall (slot minimum 16), pulls back like a
			-- bowstring (the wind-up) and lets go: the band sweeps the fan outward on the server clock. Push.
			footprint = { token = "F-M", sweep = { duration = 0.32 } },
			reach = 32,
			windup = 0.55,
			travel = 0.05,
			tail = 0.9,
			damage = 1.75,
			verbs = { { verb = "Push", distance = 16 } },
			hookOps = { STRETCH },
		},
		Q = {
			id = "S14.SnapSail",
			name = "Snap sail",
			archetype = "WAVE",
			-- Its body stretches between two points 40 studs apart and bellies out into a sail 45 tall, straining and
			-- rippling, with wind streaming into it for 1.2 s (inside the 1.6 s wind-up). It snaps. One air blade 34 wide
			-- and 45 tall crosses the whole lane (the L-XL sweep, 0.75 s) and parts the clouds above it in a line.
			-- Push 12 is a proposal (law 7: the Q moves the enemy; the roster names no verb).
			footprint = { token = "L-XL", sweep = { duration = 0.75 } },
			reach = 130,
			windup = 1.6,
			travel = 0.05,
			tail = 1.8,
			damage = 4.4,
			verbs = { { verb = "Push", distance = 12 } },
			hookOps = { STRETCH },
		},
	},
	variants = {},
}

return kit
