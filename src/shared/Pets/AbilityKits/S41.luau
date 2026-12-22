-- S41 Moonphase (manta ray), pet ability overhaul Phase 4 batch 6. Its presence migrates S41.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md ("S41 Moonphase"):
-- Tier 4 · Heavy · ghost silver and moonlit blue · Power: Intangibility · Hook: Intangible.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs, both before the Heavy tempo
-- class (x1.4 cooldown and damage, +0.15 s wind-up) is applied by AbilityMechanics/Tempo.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S41 batch 6" for the owner's review. Cooldowns are the legacy S41 rows'. M1 beats 1-2 use
-- PATH and L-S (both RUSH glides) because the kit loader needs a different token or archetype per beat (ruling G6); the
-- roster's RUSH F-M is the finisher.
-- Decisions: D:\Roblox\SuperheroPets\ability\S41\PROGRESS.md ("Decisions").
--
-- Hook "Intangible" (lead pre-ruling 3 Dec, batch 6 ops registry: no op, kit rows express it): passing through an enemy
-- chills it = the parts where the mist-silver body passes through carry Slow (M1 glides, E's rising ghosts, F's wall,
-- R's reaching wingtip, Q's swim); turning solid inside its space = a heavier second part on the same footprint (E's
-- ghosts turning solid, R's drag under, Q's snap back) or the heavier finisher (M1's after-images turning solid). The
-- glides and the Q are intangible (movement `immune`).
--
-- Rig: MoonphaseRig, skinned body-plan kind `ray`, 20 bones; sockets are bones (CastOrigin, GroundFX, Label). The pet
-- performs every move itself; avatar casts send a ghost manta from the hand. Clients read no hook state (no op).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local CHILL = { verb = "Slow", duration = 3 } -- the hook: passing through chills (design Slow: 40% for 3 s)

local kit = {
	id = "S41",
	name = "Moonphase",
	power = "Intangibility",
	tempo = "Heavy", -- roster-2
	residue = "ice", -- the chill: a pale frost residue clings to the feet (Slow's visual)
	rarityTier = 4, -- roster-2: Tier 4 (the Q changes the sky; R gains an impact frame)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated and dark read dark on the floor. The species art (white-hot core, ghost silver body,
	-- moonlit blue edge, cobalt, deep navy) is AbilitySpecies/S41.luau ART.
	palette = { core = c(214, 230, 255), saturated = c(40, 78, 170), dark = c(22, 32, 74), complement = c(160, 172, 198) },
	hook = {
		name = "Intangible",
		description = "Moonphase turns to mist-silver and passes through anything. Every enemy it passes through is chilled (Slow). Turning solid inside an enemy's space is the heavy hit: Ghost glide's finisher, Solid again's surfacing, Reach through's drag under and The other side's snap back.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Ghost glide",
			archetype = "RUSH",
			reach = 28, -- design: M1 reach 22-30
			-- Three slow glides straight through the pack, intangible. Each glide leaves a silver after-image (a ghost manta)
			-- on its path that solidifies into a crescent blade 12 tall standing across the path. Beat 1 glides the PATH
			-- (blade upright), beat 2 glides the short lane with a barrel roll (blade canted 40 deg), the finisher glides and
			-- all three after-images turn solid at once across the F-M fan (three blades 14 tall): the heavy hit.
			beats = {
				{
					archetype = "RUSH",
					footprint = { token = "PATH", width = 14 },
					movement = { kind = "Dash", distance = 10, duration = 0.26, start = 0, immune = true },
					windup = 0.2, -- +0.15 Heavy: anticipation >= 25% of the beat
					travel = 0.04,
					tail = 0.42,
					damage = 1.0,
					cooldown = 0.48,
					verbs = { CHILL },
				},
				{
					archetype = "RUSH",
					footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.2 } },
					movement = { kind = "Dash", distance = 10, duration = 0.26, start = 0, immune = true },
					windup = 0.2,
					travel = 0.04,
					tail = 0.42,
					damage = 1.0,
					cooldown = 0.48,
					verbs = { CHILL },
				},
				{
					archetype = "RUSH",
					finisher = true,
					footprint = { token = "F-M", scale = 0.9, anchor = "moveEnd" },
					movement = { kind = "Dash", distance = 8, duration = 0.24, start = 0, immune = true },
					windup = 0.3,
					travel = 0.05,
					tail = 0.55,
					damage = 1.6,
					cooldown = 0.67, -- legacy S41LobePress
				},
			},
		},
		E = {
			name = "Solid again",
			archetype = "ERUPT",
			-- It sinks through the floor. Five ghost mantas (wingspan 20, the centre one 24) rise nose-up through the
			-- enemies from below (part 1: passing through chills), then turn solid at once 0.3 s later with a white flash
			-- (part 2: the heavy hit, Launch), tops 26-30 studs, and roll back down into mist. The pet resurfaces at the tail.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-M", anchor = "caster", forward = 16, at = 0, damage = 0.3, verbs = { CHILL } },
					{ token = "D-M", anchor = "caster", forward = 16, at = 0.3, damage = 0.7,
						verbs = { { verb = "Launch", height = 14, duration = 0.8 } } },
				},
			},
			reach = 38,
			windup = 0.65, -- +0.15 Heavy = 0.8: anticipation 0.8 / 2.15 = 0.37
			travel = 0.05,
			tail = 1.3,
			damage = 3.65, -- legacy S41MoontideBulwark
			cooldown = 18,
		},
		F = {
			name = "Phase wall",
			archetype = "WALL",
			-- A sheet of silver mist 20 tall (a pleated wall of faceted ghost-silver panes with moonlit blue edges, its top
			-- edge rippling like a manta's fin) slides down the L-L lane. Everything it touches flickers transparent, then
			-- snaps back with a jolt (Stun); passing through chills.
			footprint = { token = "L-L", sweep = { duration = 0.9 } },
			reach = 95,
			windup = 0.4, -- +0.15 Heavy = 0.55: anticipation 0.55 / 1.8 = 0.31
			travel = 0.05,
			tail = 1.2,
			damage = 1.9, -- legacy S41NeapPull
			cooldown = 7.8,
			verbs = { { verb = "Stun", duration = 1.3 }, CHILL },
		},
		R = {
			name = "Reach through",
			archetype = "VORTEX",
			-- A giant ghostly wingtip (a curved pectoral fin tip 22 tall) reaches up through the floor at the far side of the
			-- D-S, curls over and closes on the pack (part 1: Pull to the centre, passing through chills), then drags it
			-- under to the waist (part 2: the heavy hit, a second Pull) into a moonlit navy pool.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-S", anchor = "caster", forward = 18, at = 0, damage = 0.45,
						verbs = { { verb = "Pull", distance = 10, duration = 0.4 }, CHILL } },
					{ token = "D-S", anchor = "caster", forward = 18, at = 0.45, damage = 0.55,
						verbs = { { verb = "Pull", distance = 4, duration = 0.3 } } },
				},
			},
			reach = 34,
			windup = 0.45, -- +0.15 Heavy = 0.6: anticipation 0.6 / 2.0 = 0.30
			travel = 0.1,
			tail = 1.3,
			damage = 2.3, -- legacy S41TiltedTide
			cooldown = 11.8,
		},
		Q = {
			name = "The other side",
			archetype = "TIME",
			-- A huge full moon rises low over the field; the sky goes deep navy and the D-XL fades to moonlit cobalt glass,
			-- enemies see-through, outlines only. A ghost-silver manta 46 across swims through them (part 1: passing
			-- through chills), each one it crosses turning more solid white; it dives into the glass and surfaces through
			-- the moon's reflection, banking across the moon (the identity frame). The world snaps back to solid and
			-- everything it touched shatters outward in pale-blue glass (part 2: the stored hits land together, Push).
			-- The field is centred 20 ahead so the follow camera (22 behind) stays outside it.
			footprint = {
				token = "MULTI",
				parts = {
					{ token = "D-XL", anchor = "caster", forward = 20, at = 0, damage = 0.3, verbs = { CHILL } },
					{ token = "D-XL", anchor = "caster", forward = 20, at = 2.0, damage = 0.7,
						verbs = { { verb = "Push", distance = 14 } } },
				},
			},
			reach = 60,
			windup = 1.35, -- +0.15 Heavy = 1.5: anticipation 1.5 / 5.1 = 0.29
			travel = 0.1,
			tail = 3.5, -- the swim (2.0), the snap and shatter, the manta dissolving
			damage = 4.65, -- legacy S41SpringTide
			cooldown = 30,
		},
	},
	variants = {},
}

return kit
