-- S28 Inkwake (common octopus), pet ability overhaul Phase 4 batch 6. Its presence migrates S28.
-- Design: reference-analysis/build/production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md ("S28 Inkwake"):
-- Tier 3 · Standard · ink black and bioluminescent cyan · Power: Living ink symbiote · Hook: Ink pools.
-- Schema: AbilityKits/T00.luau header (package 2). Times in seconds, distances in studs.
-- Provenance: the move pictures, archetypes and tokens are the roster line (owner-approved design); every number not
-- written there is "proposal: S28 batch 6" for the owner's review. Damage values are the legacy S28 rows' (held).
-- M1's three siphon jets are three beats with different shapes (ruling G6): a lobbed blob onto a D-S disc, a jet down
-- the short lane, and the finisher, an ERUPT D-S where a 14-tall tentacle bursts out of the splat.
-- Q is a MULTI: the D-XL ink sea, eight L-S tentacle slams from the rim toward the centre, and the eye (D-M Pull).
-- Decisions: D:\Roblox\SuperheroPets\ability\S28\PROGRESS.md ("Decisions").
--
-- Hook "Ink pools" (server op `ink`, AbilityMechanics/Ops/ink.luau, lead-approved 3 Dec): every move but R leaves pools
-- of black ink (Hooks planted objects of kind "Ink", radius 8, 6 s). At acceptance a cast snapshots this caster's live
-- pools within reach; on its first damaging part each of those pools whips a tentacle once (a D-S disc of the pool's
-- radius, extra damage, no cap), so pools extend Inkwake's reach. R drains every pool toward the caster: enemies in a
-- pool take damage, are Pulled toward the caster and Slowed, and the pool is gone. Clients read abilityKit.hook.ink
-- (pools, footprints) and the ground Mark apply / detonate events (echo = pool id).
--
-- Rig (checkout + batch 6 baseline, 3 Dec): InkwakeRig, skinned body-plan kind `cephalopod`, 24 bones; sockets are
-- bones (CastOrigin, Siphon, GroundFX, Label).

local function c(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- proposal: pools radius 8, 6 s (roster: 6 s); a strike from each pool is 0.3 of the cast's damage unit (M1 0.25).
local function INK(damage, reach, plant, extra)
	local op = { op = "ink", damage = damage, reach = reach, plant = plant, radius = 8, lifetime = 6 }
	for key, value in extra or {} do
		op[key] = value
	end
	return op
end

-- Q's eight tentacles stand on a rim of radius 32 round the sea's centre (46 ahead; Studio 3 Dec: at 40 the near pair filled the follow camera's frame, at 52 the ring fell under the Q cover band), on the 22.5 deg offsets so none
-- stands on the caster-camera line, and each slams an L-S (x0.85: 13.6 x 42.5) lane from the rim through the centre.
-- FootprintTokens turns the aim before `forward`/`side`, so each lane's offsets are in its own turned frame:
-- forward = -C cos a - Rr, side = C sin a, turn = a + 180 (a measured from the aim toward the right).
local Q_CENTRE, Q_RIM = 50, 32
-- Rework r1 (3 Dec): the eight stand on the far three quarters of the rim, 33.75 deg apart, the near quarter open, so
-- the follow camera sees the whole ring from outside (at 22.5 + 45k the near pair stood either side of the camera).
local Q_SLAM_ORDER = { 16.875, -16.875, 50.625, -50.625, 84.375, -84.375, 118.125, -118.125 } -- far pair first, near pair last
local qParts = {
	{ token = "D-XL", scale = 0.9, anchor = "caster", forward = Q_CENTRE, at = 0, damage = 0.2,
		verbs = { { verb = "Slow", duration = 3 } } },
}
for i, a in Q_SLAM_ORDER do
	local r = math.rad(a)
	table.insert(qParts, {
		token = "L-S",
		scale = 0.85,
		anchor = "caster",
		turn = a + 180,
		forward = -Q_CENTRE * math.cos(r) - Q_RIM,
		side = Q_CENTRE * math.sin(r),
		at = 0.85 + (i - 1) * 0.12,
		damage = 0.07,
		verbs = { { verb = "Push", distance = 6 } },
	})
end
table.insert(qParts, { token = "D-M", scale = 0.8, anchor = "caster", forward = Q_CENTRE, at = 2.0, damage = 0.24,
	verbs = { { verb = "Pull", distance = 12, duration = 0.4 } } })

local kit = {
	id = "S28",
	name = "Inkwake",
	power = "Living ink symbiote",
	tempo = "Standard", -- roster-4
	residue = "ink", -- the pools themselves
	rarityTier = 3, -- roster-4: Tier 3 (third accent hue: wine plum; world dim on E; Q second phase: the eye)
	-- Kit palette roles feed the shared layers (Director cast light, aura and impact rings, ground mark, reaction tints).
	-- Floor-safe (J8): saturated (deep sea cyan) and dark (violet ink) read dark on the floor. Species art is
	-- AbilitySpecies/S28.luau ART (glossy ink, bioluminescent cyan rings and suckers, wine-plum eye).
	palette = { core = c(196, 252, 246), saturated = c(0, 78, 88), dark = c(24, 18, 38), complement = c(118, 26, 78) },
	hook = {
		name = "Ink pools",
		description = "Inkwake's moves leave pools of black ink for 6 s. Each cast whips a tentacle out of every pool within reach, and Negative tide drains every pool toward Inkwake, dragging and slowing whatever stands in it.",
		counters = {},
	},
	rows = {
		M1 = {
			name = "Siphon drop",
			archetype = "BARRAGE",
			reach = 30,
			-- Three siphon jets. Each lobs a blob of ink that splats into a pool, and a tentacle whips up out of the splat
			-- (10 tall; the finisher's 14). Every beat plants its pool at the splat.
			beats = {
				{ archetype = "BARRAGE", footprint = { token = "D-S", scale = 0.85, forward = 16 }, windup = 0.18, travel = 0.12, tail = 0.4, damage = 1.0, cooldown = 0.45,
					hookOps = { INK(0.25, 30, "centre") } },
				{ archetype = "BARRAGE", footprint = { token = "L-S", scale = 0.85, sweep = { duration = 0.14 } }, windup = 0.18, travel = 0.08, tail = 0.42, damage = 1.0, cooldown = 0.45,
					hookOps = { INK(0.25, 30, "centre") } },
				{ archetype = "ERUPT", footprint = { token = "D-S", scale = 1.0, forward = 20 }, windup = 0.28, travel = 0.12, tail = 0.55, damage = 1.6, cooldown = 0.65,
					verbs = { { verb = "Launch", height = 10, duration = 0.7 } },
					hookOps = { INK(0.25, 30, "centre") } },
			},
		},
		E = {
			name = "Brine curtain",
			archetype = "WALL",
			-- A curtain of ink 26 tall pours down from nothing and sweeps the L-L lane (1.0 s); cyan rings pulse through it.
			-- It leaves three pools along the lane.
			footprint = { token = "L-L", anchor = "caster", sweep = { duration = 1.0 } },
			verbs = { { verb = "Push", distance = 10 } },
			reach = 95,
			windup = 0.75,
			travel = 0.05,
			tail = 1.3,
			damage = 1.825, -- legacy S28BrineCurtain
			cooldown = 18, -- legacy
			hookOps = { INK(0.3, 50, "lane", { count = 3 }) },
		},
		F = {
			name = "Undertint",
			archetype = "BLINK",
			-- It sinks into its own shadow, travels 28 as a stain across the floor and erupts under the pack with all
			-- eight arms spread (a crown of eight ink arms 14 tall); the stain leaves a pool where it surfaces.
			movement = { kind = "Blink", distance = 28, duration = 0.4, start = -0.4, immune = true },
			footprint = { token = "D-M", anchor = "moveEnd" },
			verbs = { { verb = "Launch", height = 10, duration = 0.8 } },
			reach = 50,
			windup = 0.6,
			travel = 0.1,
			tail = 1.1,
			damage = 1.9, -- legacy S28Undertint
			cooldown = 7.8, -- legacy
			hookOps = { INK(0.3, 40, "moveEnd") },
		},
		R = {
			name = "Negative tide",
			archetype = "VORTEX",
			-- Every pool on the field drains toward the caster (op `ink` drain: damage, Pull, Slow, pool removed), and an
			-- ink whirlpool 18 tall winds up in front of it; the F-M fan pulls and slows what stands in it.
			footprint = { token = "F-M", anchor = "caster" },
			verbs = { { verb = "Pull", distance = 10, duration = 0.4 }, { verb = "Slow", duration = 3 } },
			reach = 70,
			windup = 0.55,
			travel = 0.08,
			tail = 1.3,
			damage = 2.3, -- legacy S28NegativeTide
			cooldown = 11.8, -- legacy
			hookOps = { { op = "ink", drain = true, reach = 70, damage = 0.35, pull = 14, slow = 3 } },
		},
		Q = {
			name = "Midnight mantle",
			archetype = "STAMP",
			-- Ink wells up until the field is a flat black sea under a darkened sky; cyan rings pulse outward across it.
			-- Eight tentacles 50 tall rise round the rim, stand for a beat and slam toward the centre one after another;
			-- a wine-plum eye opens in the ink under the survivors and the sea drains into it (Pull). The tentacles leave
			-- eight pools on the rim.
			footprint = { token = "MULTI", parts = qParts },
			reach = 92,
			windup = 1.4,
			travel = 0.1,
			tail = 1.9,
			damage = 4.65, -- legacy S28MidnightMantle
			cooldown = 30, -- legacy
			hookOps = {
				INK(0.3, 60, nil, { part = 1 }),
				INK(0, 0, "ring", { strike = false, count = 8, ringRadius = 24, phase = 22.5, part = 10 }),
			},
		},
	},
	variants = {},
}

return kit
