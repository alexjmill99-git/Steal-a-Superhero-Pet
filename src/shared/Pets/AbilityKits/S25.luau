-- S25 Stormnet (garden spider), pet ability overhaul Phase 4 batch 7. Its presence migrates S25.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S25 Stormnet"):
-- Tier 3 · Standard · silk white and storm yellow · Power: Web-slinger · Hook: Web.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S25 batch 7" for the owner's review. Damage and cooldowns are the legacy S25 rows' (held):
-- M1 1.02 / 0.59 (beats 1.0, 1.0, 1.6 as every migrated M1), E 3.65 / 18, F 1.9 / 7.8, R 2.3 / 11.8, Q 3 x 1.55 = 4.65 / 30.
-- M1's three flicks are three CHAIN beats with different shapes (ruling G6): a fan flick, a lane flick, and the finisher's
-- disc burst on the target, whose pulse is a shock that runs every thread.
-- Decisions: D:\Roblox\SuperheroPets\ability\S25\PROGRESS.md ("Decisions").
--
-- Hook "Web" (server op `web`, AbilityMechanics/Ops/web.luau): threads stay strung between Stormnet's hits for 6 s
-- (Hooks planted objects of kind "WebThread", one segment a -> b each). An enemy touching a live thread is Slowed. A part
-- with `shock` strikes along every thread that was live when the cast was accepted (a 6-wide lane per thread, no cap);
-- R's `haul` strikes and Pulls along every thread, then reels it in. Clients read abilityKit.hook.web and the ground
-- Mark apply / detonate events (thread = id, a, b).
--
-- Rig (checkout and batch-7 baseline, 10 Dec): StormnetRig, skinned body-plan kind `octopod` (Body, Head, Abdomen,
-- Leg1-4 L/R and their Tips); sockets CastOrigin, ForeTipL/R, GroundFX.

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function WEB(extra)
	local op = { op = "web", lifetime = 6 }
	for key, value in extra or {} do
		op[key] = value
	end
	return op
end

-- E: the lattice drops over a D-M 26 ahead (near edge 4 ahead of the caster, so the follow camera stands outside it).
local E_CENTRE = 26
-- Q: the canopy's D-XL 56 ahead (near edge 16 ahead of the caster); the cocoon cinches at its centre.
local Q_CENTRE = 56
-- R: the knot the threads are hauled into, 22 ahead.
local R_CENTRE = 22

local kit = {
	id = "S25",
	name = "Stormnet",
	power = "Web-slinger",
	tempo = "Standard", -- roster-4
	residue = "electric", -- proposal: the crackle left where the lit threads touch the floor
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue: garden-spider copper; world dim on E; Q second phase: the cocoon)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated (deep storm amber) and dark (graphite storm cloud) read dark on the floor; core is a warm
	-- storm gold, not white (E02 lesson: the Director's release light is palette.core). Species art is
	-- AbilitySpecies/S25.luau ART (ivory-gold silk, storm-yellow lit threads and arcs, graphite cloud, copper markings).
	palette = { core = c(255, 214, 110), saturated = c(168, 118, 8), dark = c(42, 44, 56), complement = c(226, 208, 160) },
	hook = {
		name = "Web",
		description = "Stormnet's hits leave threads strung between them for 6 s. Enemies touching a thread are Slowed, and any shock (the Thread zap finisher, Storm lattice and Canopy snare) runs every thread. Slack line hauls every thread in at once.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Thread zap",
			archetype = "CHAIN",
			reach = 28,
			-- Three flicks. Each casts a thread to the target and sends a pulse of light down it that bursts 10 tall (the
			-- finisher's 14). Every beat strings its hits; the finisher's burst is a shock.
			beats = {
				{ archetype = "CHAIN", footprint = { token = "F-S", scale = 0.9, chain = { jumps = 2 } }, windup = 0.18, travel = 0.06, tail = 0.4, damage = 1.0, cooldown = 0.45,
					hookOps = { WEB({ string = "hits" }) } },
				{ archetype = "CHAIN", footprint = { token = "L-S", scale = 0.85, chain = { jumps = 2 } }, windup = 0.18, travel = 0.06, tail = 0.42, damage = 1.0, cooldown = 0.45,
					hookOps = { WEB({ string = "hits" }) } },
				{ archetype = "CHAIN", footprint = { token = "D-S", scale = 0.9, forward = 14, chain = { jumps = 3 } }, windup = 0.28, travel = 0.06, tail = 0.55, damage = 1.6, cooldown = 0.65,
					verbs = { { verb = "Launch", height = 8, duration = 0.6 } },
					hookOps = { WEB({ string = "hits", shock = 0.005 }) } },
			},
		},
		E = {
			name = "Storm lattice",
			archetype = "CAGE",
			-- A web 44 across is spun over the disc in half a second, flat at head height, under a tent of ten anchor bars
			-- 26 tall (the cage). It drops (part 1: Slow, strings the hits) and lights (part 2: Stun, the shock runs every
			-- thread live at acceptance).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = E_CENTRE, at = 0, damage = 0.55,
						verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-M", anchor = "caster", forward = E_CENTRE, at = 0.4, damage = 0.45,
						verbs = { { verb = "Stun", duration = 1.2 } } },
				},
			},
			reach = 50,
			windup = 0.7,
			travel = 0.12,
			tail = 1.4,
			damage = 3.65, -- legacy S25StormLattice
			cooldown = 18, -- legacy
			hookOps = { WEB({ string = "hits", part = 1 }), WEB({ shock = 0.005, part = 2 }) },
		},
		F = {
			name = "Trip mesh",
			archetype = "FISSURE",
			-- Silk anchor stakes 14 tall burst up along both edges of the lane as the front runs; threads snap taut between
			-- them at ankle height in a zigzag and crackle. The zigzag stays strung (op `web` zigzag, 7 threads).
			footprint = { token = "L-L", anchor = "caster", sweep = { duration = 0.5 } },
			verbs = { { verb = "Launch", height = 8, duration = 0.6 } },
			reach = 95,
			windup = 0.35,
			travel = 0.05,
			tail = 0.75,
			damage = 1.9, -- legacy S25TripMesh
			cooldown = 7.8, -- legacy
			hookOps = { WEB({ string = "zigzag", count = 7 }) },
		},
		R = {
			name = "Slack line",
			archetype = "VORTEX",
			-- It hauls on every thread at once (op `web` haul: each thread strikes along itself, Pulls what it touches
			-- toward the knot and is reeled in) while its own haul lines whip in over the D-M; the threads wind into a silk
			-- spindle 20 tall at the centre, which snaps (part 2, D-S).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = R_CENTRE, at = 0, damage = 0.6,
						verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-S", anchor = "caster", forward = R_CENTRE, scale = 0.85, at = 0.45, damage = 0.4 },
				},
			},
			reach = 44,
			windup = 0.5,
			travel = 0.1,
			tail = 1.1,
			damage = 2.1, -- legacy S25SlackLine 2.3, lowered 10 Dec (held-damage ruling: the web haul Pull gathers mobs into the snap)
			cooldown = 11.8, -- legacy
			hookOps = { WEB({ haul = 0.002, part = 1 }) },
		},
		Q = {
			name = "Canopy snare",
			archetype = "CAGE",
			-- Eight anchor lines fire into the sky and the floor; the spider runs them; an orb web 80 across forms in rings,
			-- tilted toward the field, with a graphite stormcloud gathering above. It drops over the field (part 1, Slow;
			-- its eight spokes stay strung), cinches into a cocoon at the centre (part 2, Pull), and lightning hits the top
			-- anchor: the cocoon becomes a white ball (part 3, Stun; the shock runs every thread live at acceptance).
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = Q_CENTRE, at = 0, damage = 0.3,
						verbs = { { verb = "Slow", duration = 3 } } },
					{ token = "D-M", anchor = "caster", forward = Q_CENTRE, at = 0.7, damage = 0.3,
						verbs = { { verb = "Pull", distance = 14, duration = 0.4 } } },
					{ token = "D-M", anchor = "caster", forward = Q_CENTRE, scale = 0.8, at = 1.3, damage = 0.4,
						verbs = { { verb = "Stun", duration = 1.5 } } },
				},
			},
			reach = 96,
			windup = 1.6,
			travel = 0.15,
			tail = 2.4,
			damage = 4.65, -- legacy S25CanopySnare (three beats of 1.55)
			cooldown = 30, -- legacy
			hookOps = { WEB({ string = "spokes", count = 8, part = 1 }), WEB({ shock = 0.004, part = 3 }) },
		},
	},
	variants = {},
}

return kit
